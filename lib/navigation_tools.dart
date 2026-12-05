part of 'main.dart';

List<int> studioBenchmarkIndices(int count,int position){
 if(count<=0)return [];
 final center=position.clamp(0,count-1).toInt(),size=count<5?count:5;
 final start=(center-2).clamp(0,count-size).toInt();
 return List<int>.generate(size,(i)=>start+i);
}
double? studioBenchmarkMedian(List<int> samples){
 if(samples.isEmpty)return null;
 final values=List<int>.of(samples)..sort(),mid=samples.length~/2;
 return values.length.isOdd?values[mid].toDouble():(values[mid-1]+values[mid])/2;
}
int commandScore(String title,String author,String query){
 final q=norm(query).toLowerCase().trim(), t=norm(title).toLowerCase(), a=norm(author).toLowerCase();
 if(q.isEmpty)return 1;
 if(t==q)return 100;
 if(t.startsWith(q))return 80;
 if(t.contains(q))return 60;
 if(a==q)return 50;
 if(a.contains(q))return 40;
 final tokens=q.split(RegExp(r'\s+'));
 if(tokens.every((v)=>'$t $a'.contains(v)))return 20;
 return 0;
}

List<Map<String,Object?>> studioReadingHistory(Object? raw,{required Set<int> knownBooks}){
 final result=<Map<String,Object?>>[],seen=<String>{};
 if(raw is! List)return result;
 for(final row in raw.take(1000)){
   if(row is! Map)continue;
   final book=row['book'],page=row['page'],reference=row['reference'],at=row['at'];
   if(book is! int||!knownBooks.contains(book)||page is! int||page<=0||reference is! String||reference.trim().isEmpty||reference.length>4000||at is! String||DateTime.tryParse(at)==null)continue;
   if(seen.add('$book-$page'))result.add({'book':book,'page':page,'reference':reference,'at':at});
   if(result.length==100)break;
 }
 return result;
}
int? studioAdjacentTab(List<int> tabs,int? current,int delta){
 if(tabs.isEmpty)return null;
 final i=tabs.indexOf(current??-1);
 if(i<0)return delta<0?tabs.last:tabs.first;
 return tabs[(i+delta)%tabs.length];
}
extension DesktopNavigation on _LibraryScreenState {
 bool get readingActive=>ready&&!home&&!studioBrowsing&&selected!=null&&!loading&&pages.isNotEmpty;
 Map<ShortcutActivator,VoidCallback> desktopShortcuts()=>{
   const SingleActivator(LogicalKeyboardKey.keyK,control:true):(){if(ready)showCommandPalette();},
   const SingleActivator(LogicalKeyboardKey.keyF,control:true,shift:true):(){if(ready)textSearch();},
   const SingleActivator(LogicalKeyboardKey.keyF,control:true,alt:true):(){if(readingActive&&body.isNotEmpty)findOnPage();},
   const SingleActivator(LogicalKeyboardKey.keyH,control:true,shift:true):(){if(ready)showReadingTrail();},
   const SingleActivator(LogicalKeyboardKey.keyG,control:true,shift:true):(){if(readingActive)jumpPrinted();},
   const SingleActivator(LogicalKeyboardKey.keyB,control:true,shift:true):(){if(readingActive&&body.isNotEmpty)savePage();},
   const SingleActivator(LogicalKeyboardKey.pageDown,alt:true):(){if(readingActive&&pos+1<pages.length)loadPage(pos+1);},
   const SingleActivator(LogicalKeyboardKey.pageUp,alt:true):(){if(readingActive&&pos>0)loadPage(pos-1);},
   const SingleActivator(LogicalKeyboardKey.keyT,control:true,shift:true):(){if(ready)reopenStudioTab();},
   const SingleActivator(LogicalKeyboardKey.tab,control:true):(){if(ready)cycleStudioTabs(1);},
   const SingleActivator(LogicalKeyboardKey.tab,control:true,shift:true):(){if(ready)cycleStudioTabs(-1);},
   const SingleActivator(LogicalKeyboardKey.f11):(){if(ready&&!home&&!studioBrowsing&&selected!=null)refreshState(()=>focus=!focus);},
   const SingleActivator(LogicalKeyboardKey.keyR,control:true,alt:true):(){if(readingActive)showReaderAppearance();},
   const SingleActivator(LogicalKeyboardKey.keyM,control:true,shift:true):(){if(ready)showPageMarks();},
   const SingleActivator(LogicalKeyboardKey.keyW,control:true,alt:true):(){if(ready)showReadingSessions();},
   const SingleActivator(LogicalKeyboardKey.keyP,control:true,alt:true):(){if(ready)showReadingPrograms();},
   const SingleActivator(LogicalKeyboardKey.f1):showShortcutHelp,
 };
 void rememberReading(){
   final id=bookId,page=currentPageId;if(id==null||page==null||selected==null)return;
   readingTrail.removeWhere((r)=>r['book']==id&&r['page']==page);
   readingTrail.insert(0,{'book':id,'page':page,'reference':citation(selected!,pages[pos]),'at':DateTime.now().toIso8601String()});
   if(readingTrail.length>100)readingTrail.removeLast();
 }
 Future<void> showReadingTrail()async{
   String q='';
   final result=await showDialog<Map<String,Object?>>(context:studioContext,builder:(d)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
     final entries=readingTrail.where((r)=>norm(str(r['reference'])).contains(norm(q))).toList();
     return AlertDialog(title:const Text('سجل مواضع القراءة'),content:SizedBox(width:650,height:450,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       const Text('آخر 100 موضع قُرئ متنه بنجاح، محفوظة محليًا بين جلسات التشغيل.'),
       TextField(autofocus:true,decoration:const InputDecoration(hintText:'ابحث في سجل المواضع',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>q=v)),
       const Divider(),
       Expanded(child:entries.isEmpty?const Center(child:Text('لا توجد مواضع مطابقة')):ListView.builder(itemCount:entries.length,itemBuilder:(_,i){
         final entry=entries[i];
         return ListTile(leading:const Icon(Icons.history),title:Text(str(entry['reference'])),subtitle:Text(str(entry['at']).replaceFirst('T',' ').split('.').first),onTap:()=>Navigator.pop(d,entry));
       })),
     ])),actions:[TextButton(onPressed:readingTrail.isEmpty?null:(){setting(()=>readingTrail.clear());change((){});},child:const Text('مسح سجل القراءة')),TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إغلاق'))]);
   })));
   if(!mounted||result==null)return;
   final book=byId[result['book']];if(book!=null)await openBook(book,targetPage:result['page'] as int);
 }
 Future<void> showCommandPalette()async{
   final commands=<({String label,String hint,IconData icon,VoidCallback run})>[
     (label:'مركز الاعتماد النهائي',hint:'اختبارات الإصدار والأداء والبيانات والتوزيع',icon:Icons.verified_outlined,run:showReleaseReadiness),
     (label:'فحص نسخة الباحث قبل الاستعادة',hint:'فحص SQLite وبيانات النسخة دون تغيير الملف الحالي',icon:Icons.storage_outlined,run:inspectFullProfile),
     (label:'فحص المراجع العلمية المستوردة',hint:'إعادة التحقق من بنية المراجع المحلية',icon:Icons.fact_check_outlined,run:showDatasetReadiness),
     (label:'فحص تكامل محرك المكتبة',hint:'اختبار Lucene الفعلي ومطابقة محرك الجلسة مع المسار المستقل',icon:Icons.fact_check_outlined,run:showEngineAcceptance),
     (label:'مجلد المكتبة المحلية',hint:'تحديد مجلد الشاملة للتشغيل القادم',icon:Icons.folder_open_outlined,run:showLibraryLocation),
     (label:'شجرة الأسانيد المستوردة',hint:'مسارات الرواة والطرق من ملف موثق بمعرفات صريحة',icon:Icons.account_tree_outlined,run:()=>showNarratorTree()),
     (label:'مختبر المراجع العلمية',hint:'استيراد الشواهد والتفاسير والروايات والتراجم والتحقق النصي',icon:Icons.fact_check_outlined,run:()=>showSourceLinks()),
     (label:'الجذور والصيغ المستوردة',hint:'المعاجم والاشتقاقات من ملف مرجعي',icon:Icons.translate,run:()=>showLexiconWorkspace()),
     (label:'مقابلة التفاسير',hint:'البحث الموازي في أربعة مصادر',icon:Icons.compare_arrows,run:()=>showParallelSources('quran')),
     (label:'مقابلة روايات الحديث',hint:'المواضع اللفظية في كتب الحديث',icon:Icons.compare_arrows,run:()=>showParallelSources('hadith')),
     (label:'مقابلة المعاجم',hint:'البحث في عدة معاجم ومصادر اللغة',icon:Icons.compare_arrows,run:()=>showParallelSources('language')),
     (label:'دليل البرنامج ومركز البدء',hint:'المساعدة وطريقة الاستخدام',icon:Icons.help_outline,run:showStudioGuide),
     (label:'البحث الممتد',hint:'تصفح كل صفحات نتائج الفهرس المباشر',icon:Icons.manage_search,run:()=>showPagedSearch()),
     (label:'قياس أداء القراءة',hint:'زمن قراءة صفحات الكتاب المفتوح والقراءة المتكررة',icon:Icons.speed,run:showReadingBenchmark),
     (label:'الصفحة الرئيسية',hint:'الرئيسية',icon:Icons.home_outlined,run:goHome),
     (label:'جميع الكتب',hint:'الفهرس',icon:Icons.library_books_outlined,run:()=>browseCollection(null)),
     (label:'أطلس العلوم والأقسام',hint:'فهرس الأقسام بأعدادها',icon:Icons.account_tree_outlined,run:showLibraryAtlas),
     (label:'البحث في نصوص المكتبة',hint:'Ctrl+Shift+F',icon:Icons.manage_search,run:()=>textSearch()),
     (label:'بوابة القرآن والتفسير',hint:'علوم القرآن والقراءات',icon:Icons.menu_book_outlined,run:()=>showScienceHub('quran')),
     (label:'بوابة الحديث وعلومه',hint:'السنة والشروح والتخريج',icon:Icons.auto_stories_outlined,run:()=>showScienceHub('hadith')),
     (label:'بوابة اللغة والمعاجم',hint:'الغريب والنحو والصرف',icon:Icons.translate,run:()=>showScienceHub('language')),
     (label:'المحاضرات المفرغة',hint:'الدروس والشروح',icon:Icons.record_voice_over_outlined,run:()=>browseCollection(_LibraryScreenState.lecturesId)),
     (label:'رفوف الكتب',hint:'الأغلفة',icon:Icons.grid_view,run:showVisualLibrary),
     (label:'الكتب المصورة',hint:'PDF',icon:Icons.picture_as_pdf_outlined,run:showScanLibrary),
     (label:'المفضلة والمحفوظات',hint:'الفوائد',icon:Icons.bookmarks_outlined,run:showSaved),
     (label:'محرر البحوث',hint:'التأليف',icon:Icons.edit_outlined,run:chooseManuscript),
     (label:'Shamela Studio AI — الباحث الذكي',hint:'سؤال علمي وشواهد ومقارنة ومساعد قراءة',icon:Icons.psychology_outlined,run:()=>showStudioAI()),
     (label:'مركز الباحث العلمي',hint:'لوحة المشروعات والفوائد والمراجع',icon:Icons.dashboard_outlined,run:showResearchCenter),
     (label:'مشروعات البحوث',hint:'المشروعات',icon:Icons.folder_special_outlined,run:showProjects),
     (label:'مقارنة كتابين',hint:'المقارنة',icon:Icons.compare_arrows,run:showComparison),
     (label:'سجل مواضع القراءة',hint:'Ctrl+Shift+H',icon:Icons.history,run:showReadingTrail),
     (label:'فهرس المؤلفين',hint:'المشايخ',icon:Icons.people_outline,run:showAuthorIndex),
     (label:'مجموعات الشاملة القديمة',hint:'الأقسام والترتيب الأصلي، بتجميعات موضحة',icon:Icons.account_tree_outlined,run:showLegacyCatalog),
     (label:'مركز سلامة المكتبة',hint:'تدقيق النصوص والصفحات والأقسام',icon:Icons.fact_check_outlined,run:showIntegrityAudit),
     (label:'فحص اكتمال المكتبة',hint:'الكتب المفقودة',icon:Icons.fact_check_outlined,run:showLibraryAudit),
     (label:'نسخة احتياطية',hint:'حفظ البيانات',icon:Icons.backup_outlined,run:backupResearch),
     (label:'نسخة كاملة لقاعدة الباحث',hint:'حفظ كل الجداول والروابط في SQLite',icon:Icons.storage_outlined,run:backupFullProfile),
     (label:'استيراد نسخة احتياطية',hint:'استعادة البيانات',icon:Icons.restore,run:restoreResearchBackup),
     (label:'تخصيص مساحة العمل',hint:'المظهر والألوان وإعدادات القراءة',icon:Icons.settings_outlined,run:showStudioSettings),
     (label:'تشخيص البرنامج',hint:'التقرير الفني',icon:Icons.info_outline,run:showDiagnostics),
     if(readingActive)(label:'تشخيص شجرة الفهرس',hint:'روابط العناوين الأصلية والأب والعمق',icon:Icons.account_tree_outlined,run:showOutlineEvidence),
     if(readingActive)(label:'تشخيص البسملة وتنسيق الصفحة',hint:'Unicode والترميز الخام للمتن والحواشي',icon:Icons.text_fields,run:showPageTypography),
     (label:'قياس سلاسة الواجهة',hint:'إطارات البناء والرسم أثناء القراءة',icon:Icons.speed,run:showFrameDiagnostics),
     (label:'تراخيص الخطوط والمكونات',hint:'OFL · Open source',icon:Icons.info_outline,run:()=>showLicensePage(context:studioContext,applicationName:'Shamela Studio',applicationVersion:'0.99.9')),
     (label:'مظهر القراءة',hint:'Ctrl+Alt+R',icon:Icons.tune,run:showReaderAppearance),
     (label:'إشارات الصفحات والملاحظات',hint:'Ctrl+Shift+M',icon:Icons.bookmark_outline,run:showPageMarks),
     (label:'مجموعات الكتب الشخصية',hint:'تنظيم الكتب والبحث في مجموعة محددة',icon:Icons.collections_bookmark_outlined,run:showPersonalCollections),
     (label:'جلسات القراءة المحفوظة',hint:'Ctrl+Alt+W · حفظ التبويبات ومواضعها',icon:Icons.dashboard_outlined,run:showReadingSessions),
     (label:'برامج القراءة',hint:'Ctrl+Alt+P · متابعة الإنجاز اليدوي',icon:Icons.checklist,run:showReadingPrograms),
     (label:'النشاط العلمي',hint:'إحصاءات السجل المحلي والمحفوظات',icon:Icons.bar_chart,run:showReadingActivity),
     (label:'تخصيص الصفحة الرئيسية',hint:'إظهار وإخفاء أقسام الرئيسية',icon:Icons.dashboard_customize_outlined,run:showHomeSettings),
     (label:'فهرس الآيات القرآنية',hint:'نصوص القرآن الأصلية في الشاملة',icon:Icons.menu_book_rounded,run:showVerseIndex),
     (label:'فهرس الأسانيد',hint:'السند والحديث',icon:Icons.account_tree_outlined,run:showIsnadIndex),
     (label:'فحص الفهارس العلمية',hint:'Lucene aya esnad',icon:Icons.storage_outlined,run:showIndexProbe),
     if(readingActive)(label:'القراءة المتصلة',hint:'تمرير صفحات الكتاب',icon:Icons.view_agenda_outlined,run:showContinuousReader),
     if(readingActive)(label:'فهرس الكتاب المفتوح',hint:'الأبواب',icon:Icons.list_alt,run:showToc),
     if(readingActive)(label:'الانتقال للصفحة المطبوعة',hint:'Ctrl+Shift+G',icon:Icons.numbers,run:jumpPrinted),
   ];
   String q='',mode='all';
   final chosen=await showDialog<VoidCallback>(context:studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
     final actions=mode=='books'?commands.take(0).toList():commands.where((x)=>commandScore(x.label,x.hint,q)>0).toList();
     if(q.trim().isNotEmpty)actions.sort((a,b)=>commandScore(b.label,b.hint,q).compareTo(commandScore(a.label,a.hint,q)));
     final ranked=<({Map<String,Object?> book,int score})>[];
     if(mode!='tools'){
       if(q.trim().isNotEmpty){
         for(final b in books){final score=commandScore(str(b['book_name']),str(b['author_name']),q);if(score>0)ranked.add((book:b,score:score));}
         ranked.sort((a,b)=>b.score.compareTo(a.score));
       }else{
         for(final id in recent.take(8)){final book=byId[id];if(book!=null)ranked.add((book:book,score:1));}
       }
     }
     final visible=ranked.take(40).toList();
     final preferBook=visible.isNotEmpty&&(actions.isEmpty||(q.trim().isNotEmpty&&visible.first.score>=commandScore(actions.first.label,actions.first.hint,q)));
     VoidCallback? first=preferBook?()=>openBook(visible.first.book):actions.isNotEmpty?actions.first.run:null;
     void run(VoidCallback callback)=>Navigator.pop(dialog,callback);
     final actionRows=<Widget>[
       if(actions.isNotEmpty)Padding(padding:const EdgeInsets.fromLTRB(12,10,12,4),child:Text('الأوامر · ${actions.length}',style:TextStyle(color:muted,fontSize:11,fontWeight:FontWeight.w700))),
       for(var i=0;i<actions.length;i++)Material(color:!preferBook&&i==0?active:surface,borderRadius:BorderRadius.circular(7),child:ListTile(dense:true,leading:Icon(actions[i].icon,color:accent,size:19),title:Text(actions[i].label,style:TextStyle(color:ink,fontWeight:FontWeight.w600)),subtitle:Text(actions[i].hint,style:TextStyle(color:muted,fontSize:11)),trailing:!preferBook&&i==0?const Icon(Icons.keyboard_return,size:17):const Icon(Icons.chevron_left,size:16),onTap:()=>run(actions[i].run))),
     ];
     final bookRows=<Widget>[
       if(visible.isNotEmpty)Padding(padding:const EdgeInsets.fromLTRB(12,10,12,4),child:Text(q.trim().isEmpty?'آخر الكتب المفتوحة':'الكتب · ${studioNumber(ranked.length)} نتيجة (أول 40)',style:TextStyle(color:muted,fontSize:11,fontWeight:FontWeight.w700))),
       for(var i=0;i<visible.length;i++)Material(color:preferBook&&i==0?active:surface,borderRadius:BorderRadius.circular(7),child:ListTile(leading:SizedBox(width:30,height:42,child:coverArt(visible[i].book,compact:true)),title:Text(str(visible[i].book['book_name']),maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(color:ink,fontWeight:FontWeight.w600)),subtitle:Text(str(visible[i].book['author_name']),maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:muted,fontSize:11)),trailing:preferBook&&i==0?const Icon(Icons.keyboard_return,size:17):const Icon(Icons.chevron_left,size:16),onTap:()=>run(()=>openBook(visible[i].book)))),
     ];
     final size=MediaQuery.sizeOf(ctx);
     return Dialog(alignment:Alignment.topCenter,insetPadding:const EdgeInsets.symmetric(horizontal:24,vertical:40),backgroundColor:surface,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(15),side:BorderSide(color:line)),clipBehavior:Clip.antiAlias,child:SizedBox(width:710,height:(size.height-80).clamp(250.0,590.0).toDouble(),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       Padding(padding:const EdgeInsets.fromLTRB(16,12,16,10),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
         Row(children:[Icon(Icons.bolt_outlined,color:accent,size:20),const SizedBox(width:6),Expanded(child:Text('الوصول السريع',style:TextStyle(color:ink,fontWeight:FontWeight.w700,fontSize:15))),Text('Ctrl K',style:TextStyle(color:muted,fontSize:11,fontFamily:'Consolas')),IconButton(tooltip:'إغلاق',onPressed:()=>Navigator.pop(dialog),icon:const Icon(Icons.close,size:18))]),
         TextField(autofocus:true,style:const TextStyle(fontSize:17),decoration:const InputDecoration(hintText:'ابحث عن كتاب أو مؤلف أو أمر...',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>q=v),onSubmitted:(_){if(first!=null)run(first);}),
         const SizedBox(height:9),
         Wrap(spacing:6,children:[for(final item in [('all','الكل'),('books','الكتب'),('tools','الأوامر')])ChoiceChip(label:Text(item.$2),selected:mode==item.$1,onSelected:(_)=>change(()=>mode=item.$1))]),
       ])),
       Divider(height:1,color:line),
       Expanded(child:first==null?Center(child:Text(mode=='books'&&q.trim().isEmpty?'اكتب اسم كتاب أو مؤلف':'لا توجد نتائج مطابقة',style:TextStyle(color:muted))):ListView(padding:const EdgeInsets.all(8),children:preferBook?[...bookRows,...actionRows]:[...actionRows,...bookRows])),
       Divider(height:1,color:line),
       Padding(padding:const EdgeInsets.symmetric(horizontal:14,vertical:9),child:Wrap(spacing:14,runSpacing:4,children:[
         Text('Enter  ·  فتح النتيجة المميزة',style:TextStyle(color:muted,fontSize:11)),Text('Esc  ·  إغلاق',style:TextStyle(color:muted,fontSize:11)),
       ])),
     ])));
   })));
   if(mounted&&chosen!=null)chosen();
 }
 Future<void> showShortcutHelp()async{
   const rows=[
     ['Ctrl + K','الوصول السريع إلى الكتب والوظائف'],
     ['Ctrl + Shift + F','البحث النصي'],
     ['Ctrl + Alt + F','البحث داخل الصفحة الحالية'],
     ['Ctrl + Shift + H','سجل مواضع القراءة'],
     ['Ctrl + Shift + G','الانتقال للصفحة المطبوعة'],
     ['Ctrl + Shift + B','حفظ الصفحة الحالية'],
     ['Alt + Page Down','الصفحة التالية'],
     ['Alt + Page Up','الصفحة السابقة'],
     ['Ctrl + Tab','التبويب التالي'],
     ['Ctrl + Shift + Tab','التبويب السابق'],
     ['Ctrl + Shift + T','استعادة تبويب مغلق'],
     ['F11','تبديل وضع القراءة المركزة'],
     ['Ctrl + Alt + R','مظهر القراءة'],
     ['Ctrl + Shift + M','إشارات الصفحات والملاحظات'],
     ['Ctrl + Alt + W','جلسات القراءة المحفوظة'],
     ['Ctrl + Alt + P','برامج القراءة'],
     ['F1','عرض الاختصارات'],
   ];
   await showDialog<void>(context:studioContext,builder:(d)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(title:const Text('اختصارات لوحة المفاتيح'),content:SizedBox(width:600,height:390,child:ListView(children:[
     for(final row in rows)ListTile(title:Text(row[1]),trailing:Text(row[0],textDirection:TextDirection.ltr,style:const TextStyle(fontFamily:'Consolas'))),
     const Padding(padding:EdgeInsets.all(8),child:Text('اختصارات القراءة تعمل في نافذة المكتبة الأساسية، ولا تستبدل اختصارات الكتابة المعتادة.')),
   ])),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إغلاق'))])));
 }
 Future<void> showReadingBenchmark()async{
   final book=selected;
   if(book==null||pages.isEmpty||loading){notice('افتح كتابًا وانتظر اكتمال تحميله أولًا.');return;}
   final bookId=book['book_id'] as int;
   final indices=studioBenchmarkIndices(pages.length,pos);
   final keys=[for(final i in indices)'$bookId-${pages[i]['id']}'];
   String report='';bool busy=false,stop=false,finished=false;
   await showDialog<void>(context:studioContext,barrierDismissible:false,builder:(d)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
     Future<void> run()async{
       if(busy)return;
       change((){busy=true;stop=false;finished=false;report='';});
       final out=StringBuffer('قياس قراءة: ${str(book['book_name'])} • ${keys.length} مواضع\nالأزمنة بالمللي ثانية؛ تشمل الطابور والتخزين المؤقت الموجود. لا تمثل تشغيلًا باردًا أو زمن رسم الواجهة.\n');
       final first=<int>[],repeat=<int>[];
       try{
         for(final key in keys){
           if(stop||!ctx.mounted||!mounted)break;
           final one=Stopwatch()..start();
           try{
             await readPageText(key);one.stop();first.add(one.elapsedMilliseconds);
             if(stop||!ctx.mounted||!mounted)break;
             final two=Stopwatch()..start();await readPageText(key);two.stop();repeat.add(two.elapsedMilliseconds);
             out.writeln('$key: ${one.elapsedMilliseconds} / ${two.elapsedMilliseconds} ms');
           }catch(e){out.writeln('$key: لم تُقرأ كمتن — $e');}
           if(ctx.mounted)change(()=>report=out.toString());
         }
         out.writeln('القراءات الأولى الناجحة: ${first.length}/${keys.length}؛ الوسيط: ${studioBenchmarkMedian(first)??"غير متاح"} ms');
         out.writeln('القراءات المتكررة الناجحة: ${repeat.length}/${keys.length}؛ الوسيط: ${studioBenchmarkMedian(repeat)??"غير متاح"} ms');
         out.writeln('حالة القياس: ${stop?"متوقف بطلب المستخدم":"اكتمل"}');
       }finally{if(ctx.mounted)change((){busy=false;finished=true;report=out.toString();});}
     }
     return PopScope(canPop:!busy,child:AlertDialog(title:const Text('قياس أداء قراءة الكتاب'),content:SizedBox(width:680,height:390,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       Text('${str(book['book_name'])} — ${keys.length} مواضع حول الصفحة الحالية، مرتان لكل موضع. لا يغير موضع القراءة أو ملف الكتاب.'),
       const SizedBox(height:12),if(busy)const LinearProgressIndicator(),
       Expanded(child:SingleChildScrollView(child:SelectableText(report.isEmpty?'اضغط بدء القياس للحصول على أزمنة القراءة الفعلية.':report))),
     ])),actions:[
       if(busy)TextButton(onPressed:stop?null:()=>change(()=>stop=true),child:const Text('إيقاف بعد الطلب الجاري')),
       if(!busy)FilledButton.icon(onPressed:run,icon:const Icon(Icons.speed),label:Text(finished?'إعادة القياس':'بدء القياس')),
       if(!busy&&report.isNotEmpty)TextButton.icon(onPressed:()=>Clipboard.setData(ClipboardData(text:report)),icon:const Icon(Icons.copy),label:const Text('نسخ النتائج')),
       TextButton(onPressed:busy?null:()=>Navigator.pop(d),child:const Text('إغلاق')),
     ]));
   })));
 }
 Future<void> showFrameDiagnostics()async{
   await showDialog<void>(context:studioContext,builder:(dialog)=>StatefulBuilder(builder:(ctx,change)=>AlertDialog(title:const Text('قياس سلاسة الواجهة'),content:SizedBox(width:610,child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Text('وضع التشغيل: $studioBuildMode',style:const TextStyle(fontWeight:FontWeight.bold)),
     const SizedBox(height:8),SelectableText(readerFrameSamples.report),
     const SizedBox(height:10),const Text('آخر 240 إطارًا وصلت أثناء وجود القارئ. P95 هو المئين 95 لمدة البناء أو الرسم، لا زمن فتح كتاب أو استجابة زر. حد 16.67 ms مرجع لشاشة 60 Hz؛ وضع Debug غير صالح للمقارنة النهائية. امسح العينة، أغلق النافذة، تصفح الكتاب ثم افتح القياس مجددًا.'),
   ])),actions:[
     TextButton(onPressed:()=>change(readerFrameSamples.clear),child:const Text('مسح العينات')),
     TextButton(onPressed:()=>change((){}),child:const Text('تحديث')),
     TextButton(onPressed:()=>Clipboard.setData(ClipboardData(text:'$studioBuildMode\n${readerFrameSamples.report}')),child:const Text('نسخ')),
     FilledButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إغلاق')),
   ])));
 }
 Future<void> showDiagnostics()async{
   final report=[
     'Shamela Studio 0.99.9',
     'نظام التشغيل: ${Platform.operatingSystemVersion}',
     'وضع التشغيل: $studioBuildMode',readerFrameSamples.report,
     'مسار المكتبة: $root',
     'تهيئة المكتبة: ${ready?'ناجحة':'غير مكتملة'}',
     for(final entry in startupTimings.entries)'زمن بدء التشغيل — ${entry.key}: ${entry.value} ms',
     'الكتب: ${books.length} • الأقسام: ${categories.length}',
     'الأغلفة المتاحة: ${coverIds.length}',
     'Java: ${java==null?'غير موجود':'موجود'} • Lucene: ${jars==null?'غير موجود':'موجود'}',
     'مساعد البحث: ${researchReady?'جاهز':'غير جاهز'} • متعدد النطاق: ${scopedReady?'جاهز':'غير جاهز'}',
     'التخزين الشخصي: ${profile!=null&&profileWritable?'مفتوح':'غير متاح'}',
     'فهرس التصفح: ${studioCatalogIndex.indexed} سجلًا • إعادة استخدام: ${studioCatalogIndex.hits} • تصفية جديدة: ${studioCatalogIndex.misses} • آخر تصفية: ${studioCatalogIndex.lastMs} ms',
     'ذاكرة نتائج البحث المباشر: ${studioSearchCache.length}/8 • ${studioCacheMiB(studioSearchCache.weight)} MiB تقريبًا / 8 • إعادة استخدام: ${studioSearchCache.hits} • عدم تطابق: ${studioSearchCache.misses}',
     'طلبات البحث من الفهرس: $searchEngineRequests • إلغاء: $searchCancelledRequests • أخطاء: $searchFailedRequests • آخر طلب: ${lastSearchEngineMs??'غير مقاس'} ms',
     'ذاكرة الصفحات: ${pageCache.length} / 60 • ${studioCacheMiB(pageCache.weight)} MiB تقريبًا / 12 • استبعاد: ${pageCache.evictions}',
     'ذاكرة الأغلفة المضغوطة: ${coverCache.length} / 80 • ${studioCacheMiB(coverCache.weight)} MiB / 24 • استبعاد: ${coverCache.evictions}',
     'ذاكرة الحواشي والبدائل: ${studioCacheMiB(footCache.weight+footOnlyCache.weight)} MiB تقريبًا / 8',
     'المواضع المحفوظة في السجل: ${readingTrail.length} / 100',
     'التبويبات: ${tabs.length}/60 • المغلقة في الجلسة: ${closedStudioTabs.length}/20',
     'جلسات القراءة المحفوظة: ${readingSessions.length}/$studioSessionLimit',
     'ذاكرة فهارس الأبواب: ${outlineCache.length}/6 • ${studioCacheMiB(outlineCache.weight)} MiB تقريبًا',
     'ذاكرة مراجع النتائج: ${sourcePageMetadata.length}/240 • روابط العناوين: ${sourceTitlePages.length}/240',
     'ذاكرة فهارس الكتب: ${bookMetadata.length} / 8 • إصابات: $bookMetadataHits',
     'آخر قراءة فهرس كتاب خارج واجهة المستخدم: ${lastMetadataMs??"غير مقاس"} ms',
     'آخر كتابة لبيانات المستخدم: ${lastProfileWriteMs??"غير مقاس"} ms',
     'انتقالات مباشرة إلى صفحة مرئية داخل القارئ: $readerWindowSeeks',
     'ذاكرة الحواشي: ${footCache.length} / 100 • إصابات: $footCacheHits • طلبات جارية: ${pendingFoot.length}',
     'آخر تحميل صفحة (ناجح أو فاشل): ${lastPageMs==null?'غير مقاس':'$lastPageMs ms'}',
     'محرك القراءة المستمر: $liveReaderStatus • قراءات مستمرة: $liveReads',
     'قراءات المحرك: $pageLoads • إصابات ذاكرة الصفحات: $pageCacheHits • طلبات مشتركة: $sharedPageReads • طلبات جارية: ${pendingPages.length}',
     'طابور القراءة: ${pendingPages.queued} • طلبات مباشرة منتظرة: ${pendingPages.foregroundWaiting}',
     'ترقية طلبات استباقية: ${pendingPages.promoted} • طلبات ملغاة قبل التنفيذ: ${pendingPages.discarded}',
     if(startup.isNotEmpty)'خطأ التهيئة: $startup',
     if(researchError.isNotEmpty)'خطأ البحث: $researchError',
     if(scopedError.isNotEmpty)'خطأ البحث المتقدم: $scopedError',
     if(profileError.isNotEmpty)'خطأ التخزين: $profileError',
     if(error.isNotEmpty)'آخر خطأ في القارئ: $error',
     'التقرير قد يحتوي على مسارات محلية وتفاصيل أخطاء؛ راجعه قبل مشاركته.',
     'هذه المؤشرات لا تثبت سلامة كل صفحات Lucene أو نجاح عرض PDF.',
   ].join('\n');
   await showDialog<void>(context:studioContext,builder:(d)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(title:const Text('تشخيص المكتبة'),content:SizedBox(width:650,height:420,child:SingleChildScrollView(child:SelectableText(report))),actions:[
     TextButton.icon(onPressed:(){studioSearchCache.clear();Navigator.pop(d);notice('مُسحت النتائج المؤقتة فقط؛ لم تُحذف بيانات الباحث');},icon:const Icon(Icons.cleaning_services_outlined),label:const Text('مسح ذاكرة البحث')),
     TextButton.icon(onPressed:()async{
       try{final dest=await fs.getSaveLocation(suggestedName:'Shamela-diagnostic-${DateTime.now().millisecondsSinceEpoch}.txt',acceptedTypeGroups:const [fs.XTypeGroup(label:'Text',extensions:['txt'])]);if(dest==null)return;final f=File(dest.path);await f.create(exclusive:true);await f.writeAsString(report,flush:true);notice('حُفظ تقرير التشخيص محليًا');}catch(ex){notice('تعذر حفظ التقرير: $ex');}
     },icon:const Icon(Icons.save_alt),label:const Text('حفظ التقرير')),
     TextButton.icon(onPressed:()async{await Clipboard.setData(ClipboardData(text:report));if(d.mounted)Navigator.pop(d);notice('نُسخ تقرير التشخيص');},icon:const Icon(Icons.copy),label:const Text('نسخ التقرير')),
     TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إغلاق')),
   ])));
 }
}
