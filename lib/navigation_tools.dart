part of 'main.dart';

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

extension DesktopNavigation on _LibraryScreenState {
 bool get readingActive=>ready&&!home&&!studioBrowsing&&selected!=null&&!loading&&pages.isNotEmpty;
 Map<ShortcutActivator,VoidCallback> desktopShortcuts()=>{
   const SingleActivator(LogicalKeyboardKey.keyK,control:true):(){if(ready)showCommandPalette();},
   const SingleActivator(LogicalKeyboardKey.keyF,control:true,shift:true):(){if(ready)textSearch();},
   const SingleActivator(LogicalKeyboardKey.keyH,control:true,shift:true):(){if(ready)showReadingTrail();},
   const SingleActivator(LogicalKeyboardKey.keyG,control:true,shift:true):(){if(readingActive)jumpPrinted();},
   const SingleActivator(LogicalKeyboardKey.keyB,control:true,shift:true):(){if(readingActive&&body.isNotEmpty)savePage();},
   const SingleActivator(LogicalKeyboardKey.pageDown,alt:true):(){if(readingActive&&pos+1<pages.length)loadPage(pos+1);},
   const SingleActivator(LogicalKeyboardKey.pageUp,alt:true):(){if(readingActive&&pos>0)loadPage(pos-1);},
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
       const Text('آخر 100 موضع تمت قراءته بنجاح خلال جلسة التشغيل الحالية.'),
       TextField(autofocus:true,decoration:const InputDecoration(hintText:'ابحث في سجل المواضع',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>q=v)),
       const Divider(),
       Expanded(child:entries.isEmpty?const Center(child:Text('لا توجد مواضع مطابقة')):ListView.builder(itemCount:entries.length,itemBuilder:(_,i){
         final entry=entries[i];
         return ListTile(leading:const Icon(Icons.history),title:Text(str(entry['reference'])),onTap:()=>Navigator.pop(d,entry));
       })),
     ])),actions:[TextButton(onPressed:readingTrail.isEmpty?null:(){refreshState(()=>readingTrail.clear());change((){});},child:const Text('مسح سجل الجلسة')),TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إغلاق'))]);
   })));
   if(!mounted||result==null)return;
   final book=byId[result['book']];if(book!=null)await openBook(book,targetPage:result['page'] as int);
 }
 Future<void> showCommandPalette()async{
   final commands=<({String label,String hint,IconData icon,VoidCallback run})>[
     (label:'الصفحة الرئيسية',hint:'الرئيسية',icon:Icons.home_outlined,run:goHome),
     (label:'جميع الكتب',hint:'الفهرس',icon:Icons.library_books_outlined,run:()=>browseCollection(null)),
     (label:'البحث في نصوص المكتبة',hint:'Ctrl+Shift+F',icon:Icons.manage_search,run:()=>textSearch()),
     (label:'بوابة القرآن والتفسير',hint:'علوم القرآن والقراءات',icon:Icons.menu_book_outlined,run:()=>showScienceHub('quran')),
     (label:'بوابة الحديث وعلومه',hint:'السنة والشروح والتخريج',icon:Icons.auto_stories_outlined,run:()=>showScienceHub('hadith')),
     (label:'بوابة اللغة والمعاجم',hint:'الغريب والنحو والصرف',icon:Icons.translate,run:()=>showScienceHub('language')),
     (label:'المحاضرات المفرغة',hint:'الدروس والشروح',icon:Icons.record_voice_over_outlined,run:()=>browseCollection(_LibraryScreenState.lecturesId)),
     (label:'رفوف الكتب',hint:'الأغلفة',icon:Icons.grid_view,run:showVisualLibrary),
     (label:'الكتب المصورة',hint:'PDF',icon:Icons.picture_as_pdf_outlined,run:showScanLibrary),
     (label:'المفضلة والمحفوظات',hint:'الفوائد',icon:Icons.bookmarks_outlined,run:showSaved),
     (label:'محرر البحوث',hint:'التأليف',icon:Icons.edit_outlined,run:chooseManuscript),
     (label:'مشروعات البحوث',hint:'المشروعات',icon:Icons.folder_special_outlined,run:showProjects),
     (label:'مقارنة كتابين',hint:'المقارنة',icon:Icons.compare_arrows,run:showComparison),
     (label:'سجل مواضع القراءة',hint:'Ctrl+Shift+H',icon:Icons.history,run:showReadingTrail),
     (label:'فهرس المؤلفين',hint:'المشايخ',icon:Icons.people_outline,run:showAuthorIndex),
     (label:'تصنيفات الشاملة القديمة',hint:'الأقسام',icon:Icons.account_tree_outlined,run:showLegacyCatalog),
     (label:'فحص اكتمال المكتبة',hint:'الكتب المفقودة',icon:Icons.fact_check_outlined,run:showLibraryAudit),
     (label:'نسخة احتياطية',hint:'حفظ البيانات',icon:Icons.backup_outlined,run:backupResearch),
     (label:'استيراد نسخة احتياطية',hint:'استعادة البيانات',icon:Icons.restore,run:restoreResearchBackup),
     (label:'تشخيص البرنامج',hint:'التقرير الفني',icon:Icons.info_outline,run:showDiagnostics),
     (label:'فهرس الآيات القرآنية',hint:'نصوص القرآن الأصلية في الشاملة',icon:Icons.menu_book_rounded,run:showVerseIndex),
     (label:'فهرس الأسانيد',hint:'السند والحديث',icon:Icons.account_tree_outlined,run:showIsnadIndex),
     (label:'فحص الفهارس العلمية',hint:'Lucene aya esnad',icon:Icons.storage_outlined,run:showIndexProbe),
     if(readingActive)(label:'فهرس الكتاب المفتوح',hint:'الأبواب',icon:Icons.list_alt,run:showToc),
     if(readingActive)(label:'الانتقال للصفحة المطبوعة',hint:'Ctrl+Shift+G',icon:Icons.numbers,run:jumpPrinted),
   ];
   String q='';
   final chosen=await showDialog<VoidCallback>(context:studioContext,builder:(d)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
     final actions=commands.where((x)=>commandScore(x.label,x.hint,q)>0).toList();
     final ranked=<({Map<String,Object?> book,int score})>[];
     if(q.trim().isNotEmpty){
       for(final b in books){final n=commandScore(str(b['book_name']),str(b['author_name']),q);if(n>0)ranked.add((book:b,score:n));}
       ranked.sort((a,b)=>b.score.compareTo(a.score));
     }else{for(final id in recent.take(8)){final b=byId[id];if(b!=null)ranked.add((book:b,score:1));}}
     final visible=ranked.take(40).toList();
     VoidCallback? first=actions.isNotEmpty?actions.first.run:visible.isNotEmpty?()=>openBook(visible.first.book):null;
     return AlertDialog(title:const Text('الوصول السريع'),content:SizedBox(width:720,height:500,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       TextField(autofocus:true,decoration:const InputDecoration(hintText:'اسم كتاب أو مؤلف أو وظيفة',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>q=v),onSubmitted:(_){if(first!=null)Navigator.pop(d,first);}),
       const SizedBox(height:8),
       Expanded(child:ListView(children:[
         if(actions.isNotEmpty)const Padding(padding:EdgeInsets.all(8),child:Text('الوظائف',style:TextStyle(fontWeight:FontWeight.bold))),
         for(final item in actions)ListTile(dense:true,leading:Icon(item.icon),title:Text(item.label),subtitle:Text(item.hint),onTap:()=>Navigator.pop(d,item.run)),
         if(visible.isNotEmpty)Padding(padding:const EdgeInsets.all(8),child:Text(q.trim().isEmpty?'آخر الكتب':'الكتب • ${ranked.length} نتيجة (أول 40)',style:const TextStyle(fontWeight:FontWeight.bold))),
         for(final item in visible)ListTile(leading:SizedBox(width:30,height:42,child:coverArt(item.book,compact:true)),title:Text(str(item.book['book_name']),maxLines:2,overflow:TextOverflow.ellipsis),subtitle:Text(str(item.book['author_name'])),onTap:()=>Navigator.pop<VoidCallback>(d,()=>openBook(item.book))),
         if(first==null)const Padding(padding:EdgeInsets.all(20),child:Text('لا توجد نتائج')),
       ])),
     ])),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إغلاق'))]);
   })));
   if(mounted&&chosen!=null)chosen();
 }
 Future<void> showShortcutHelp()async{
   const rows=[
     ['Ctrl + K','الوصول السريع إلى الكتب والوظائف'],
     ['Ctrl + Shift + F','البحث النصي'],
     ['Ctrl + Shift + H','سجل مواضع القراءة'],
     ['Ctrl + Shift + G','الانتقال للصفحة المطبوعة'],
     ['Ctrl + Shift + B','حفظ الصفحة الحالية'],
     ['Alt + Page Down','الصفحة التالية'],
     ['Alt + Page Up','الصفحة السابقة'],
     ['F1','عرض الاختصارات'],
   ];
   await showDialog<void>(context:studioContext,builder:(d)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(title:const Text('اختصارات لوحة المفاتيح'),content:SizedBox(width:600,height:390,child:ListView(children:[
     for(final row in rows)ListTile(title:Text(row[1]),trailing:Text(row[0],textDirection:TextDirection.ltr,style:const TextStyle(fontFamily:'Consolas'))),
     const Padding(padding:EdgeInsets.all(8),child:Text('اختصارات القراءة تعمل في نافذة المكتبة الأساسية، ولا تستبدل اختصارات الكتابة المعتادة.')),
   ])),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إغلاق'))])));
 }
 Future<void> showDiagnostics()async{
   final report=[
     'Shamela Studio 0.11.0',
     'نظام التشغيل: ${Platform.operatingSystemVersion}',
     'مسار المكتبة: $root',
     'تهيئة المكتبة: ${ready?'ناجحة':'غير مكتملة'}',
     'الكتب: ${books.length} • الأقسام: ${categories.length}',
     'الأغلفة المتاحة: ${coverIds.length}',
     'Java: ${java==null?'غير موجود':'موجود'} • Lucene: ${jars==null?'غير موجود':'موجود'}',
     'مساعد البحث: ${researchReady?'جاهز':'غير جاهز'} • متعدد النطاق: ${scopedReady?'جاهز':'غير جاهز'}',
     'التخزين الشخصي: ${profile!=null&&profileWritable?'مفتوح':'غير متاح'}',
     'ذاكرة الصفحات: ${pageCache.length} / 60 • ذاكرة الأغلفة: ${coverCache.length} / 80',
     if(startup.isNotEmpty)'خطأ التهيئة: $startup',
     if(researchError.isNotEmpty)'خطأ البحث: $researchError',
     if(scopedError.isNotEmpty)'خطأ البحث المتقدم: $scopedError',
     if(profileError.isNotEmpty)'خطأ التخزين: $profileError',
     if(error.isNotEmpty)'آخر خطأ في القارئ: $error',
     'هذه المؤشرات لا تثبت سلامة كل صفحات Lucene أو نجاح عرض PDF.',
   ].join('\n');
   await showDialog<void>(context:studioContext,builder:(d)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(title:const Text('تشخيص المكتبة'),content:SizedBox(width:650,height:420,child:SingleChildScrollView(child:SelectableText(report))),actions:[
     TextButton.icon(onPressed:()async{await Clipboard.setData(ClipboardData(text:report));if(d.mounted)Navigator.pop(d);notice('نُسخ تقرير التشخيص');},icon:const Icon(Icons.copy),label:const Text('نسخ التقرير')),
     TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إغلاق')),
   ])));
 }
}
