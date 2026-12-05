part of 'main.dart';

const studioCursorPageSize=100;
typedef StudioCursorPage=({int total,String version,String next,List<Map<String,String>> rows});
StudioCursorPage studioDecodeCursorPage(String output,{required String field,required int offset,required String expectedVersion,Set<int>? books}){
 int? total;String? version,next;
 final rows=<Map<String,String>>[],seen=<String>{};
 for(final line in LineSplitter.split(output)){
   final parts=line.split('\t');
   if(parts.length==2&&parts[0]=='TOTAL'){
     if(total!=null)throw const FormatException('Duplicate count');total=int.parse(parts[1]);continue;
   }
   if(parts.length==3&&parts[0]=='CURSOR'){
     if(version!=null)throw const FormatException('Duplicate cursor');version=parts[1];next=parts[2];continue;
   }
   if(version!=null||total==null)throw const FormatException('Invalid cursor response order');
   final hit=studioDecodeFieldHit(line,field),id=hit['id']!;
   if(!seen.add(id)||(field=='body'&&hit['matched_field']!='body')||(books!=null&&!books.contains(studioResultBookId(id))))throw const FormatException('Invalid cursor source');
   rows.add(hit);
   if(rows.length>studioCursorPageSize)throw const FormatException('Too many source documents');
 }
 if(total==null||total<0||offset<0||offset>total||version==null||next==null||!RegExp(r'^[0-9]+$').hasMatch(version)||(expectedVersion.isNotEmpty&&version!=expectedVersion))throw const FormatException('Invalid cursor metadata');
 final remaining=total-offset,expected=remaining<studioCursorPageSize?remaining:studioCursorPageSize;
 if(rows.length!=expected||(rows.isEmpty?next.isNotEmpty:!RegExp(r'^[0-9]+:[0-9a-f]{1,8}$').hasMatch(next)))throw const FormatException('Incomplete cursor response');
 return (total:total,version:version,next:next,rows:rows);
}

extension ReleaseWorkspace on _LibraryScreenState{
 Future<StudioCursorPage> cursorResearch({required String term,required String mode,required String field,required String exclude,required Set<int>? books,required String cursor,required String version,required int offset,required StudioSearchCancellation cancellation,bool titles=false,int slop=4})async{
   cancellation.check();
   if(!researchReady||!scopedReady||java==null||jars==null||bridge==null)throw StateError('محرك البحث غير جاهز');
   if(books!=null&&books.isEmpty)throw const FormatException('حدد نطاقًا غير فارغ');
   final temp=await Directory.systemTemp.createTemp('shamela_cursor_');
   Process? process;
   try{
     for(final helper in [('FieldSearchReader',7929),('CursorReader',8661)]){
       final bytes=gzip.decode(base64Decode((await rootBundle.loadString('bridge/${helper.$1}.class.gz.b64')).trim()));
       if(bytes.length!=helper.$2)throw const FormatException('Invalid cursor helper');
       await File('${temp.path}\\${helper.$1}.class').writeAsBytes(bytes,flush:true);
     }
     String scope='';
     if(books!=null){
       final file=File('${temp.path}\\scope.txt');await file.writeAsString((books.toList()..sort()).join('\n'),flush:true);scope=file.path;
     }
     cancellation.check();
     process=await Process.start(java!,['-Xmx768m','-cp','${temp.path};${bridge!.path};$jars\\*','CursorReader',path(titles?r'database\store\title':r'database\store\page'),mode,scope,term,'$studioCursorPageSize',exclude,field,books==null?'all':'books',cursor,version,'$slop']);
     cancellation.attach(process);
     final data=await Future.wait<Object>([process.stdout.transform(utf8.decoder).join(),process.stderr.transform(utf8.decoder).join(),process.exitCode]).timeout(const Duration(seconds:120));
     cancellation.check();if(data[2]!=0)throw StateError(str(data[1]));
     return studioDecodeCursorPage(data[0] as String,field:field,offset:offset,expectedVersion:version,books:books);
   }catch(_){process?.kill();rethrow;}
   finally{cancellation.release();try{await temp.delete(recursive:true);}catch(_){}}
 }
 Future<void> showPagedSearch({BuildContext? parent,String initialTerm='',String initialMode='phrase',String initialField='body',String initialExclude='',Set<int>? initialBooks,bool initialTitles=false})async{
   String term=initialTerm,mode=initialMode,field=initialField,exclude=initialExclude,error='';
   Set<int>? scope=initialBooks==null?null:Set<int>.of(initialBooks);
   StudioCursorPage? result;int page=-1,slop=4;bool busy=false,titles=initialTitles;
   if(titles)field='body';
   final starts=<String>[''];
   StudioSearchCancellation? active;
   try{
     await showDialog<void>(context:parent??studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
       Future<void> run(int target)async{
         if(busy||term.trim().isEmpty||target<0)return;
         if(scope?.isEmpty==true){change(()=>error='حدد كتابًا واحدًا على الأقل');return;}
         final cursor=target<starts.length?starts[target]:result?.next;
         if(cursor==null||(target>0&&cursor.isEmpty))return;
         final token=StudioSearchCancellation();active=token;
         final version=result?.version??'';
         change((){busy=true;error='';});
         try{
           final response=await cursorResearch(term:term.trim(),mode:mode,field:field,exclude:exclude.trim(),books:scope,cursor:cursor,version:version,offset:target*studioCursorPageSize,cancellation:token,titles:titles,slop:slop);
           if(!ctx.mounted)return;
           if(result!=null&&result!.total!=response.total)throw const FormatException('تغير عدد المطابقات؛ ابدأ بحثًا جديدًا');
           change((){if(target==starts.length)starts.add(cursor);page=target;result=response;});
         }catch(e){if(ctx.mounted)change(()=>error=token.cancelled?'أُلغي الطلب؛ بقيت الصفحة السابقة.':'تعذر البحث: $e');}
         finally{if(identical(active,token))active=null;if(ctx.mounted)change(()=>busy=false);}
       }
       final current=result;
       final hasNext=current!=null&&(page*studioCursorPageSize+current.rows.length)<current.total;
       return Dialog.fullscreen(child:Scaffold(backgroundColor:surface,appBar:AppBar(title:const Text('البحث الممتد · تصفح صفحات النتائج'),leading:IconButton(tooltip:'إغلاق',onPressed:()=>Navigator.pop(dialog),icon:const Icon(Icons.close))),body:Padding(padding:const EdgeInsets.all(20),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
         Text('مئة وثيقة في كل صفحة دون حد 500 في الفهرس المباشر، للمتون والحواشي أو عناوين الأبواب. الصفحات المرتبطة متاحة في البحث المعتاد.',style:TextStyle(color:muted)),
         const SizedBox(height:10),
         if(current==null)...[
           TextFormField(initialValue:term,enabled:!busy,autofocus:true,decoration:const InputDecoration(labelText:'عبارة البحث',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>term=v),onFieldSubmitted:(_)=>run(0)),
           const SizedBox(height:8),
           Wrap(spacing:10,runSpacing:8,crossAxisAlignment:WrapCrossAlignment.center,children:[
             SegmentedButton<String>(segments:const [ButtonSegment(value:'phrase',label:Text('عبارة')),ButtonSegment(value:'all',label:Text('كل الكلمات')),ButtonSegment(value:'any',label:Text('أي كلمة')),ButtonSegment(value:'near',label:Text('تقارب'))],selected:{mode},onSelectionChanged:busy?null:(v)=>change(()=>mode=v.first)),
             if(mode=='near')DropdownButton<int>(value:slop,items:[for(final n in [1,2,4,6,10,15,20])DropdownMenuItem(value:n,child:Text('مسافة Lucene $n'))],onChanged:busy?null:(v){if(v!=null)change(()=>slop=v);}),
             FilterChip(label:const Text('عناوين الأبواب'),selected:titles,onSelected:busy?null:(v)=>change((){titles=v;if(v)field='body';})),
             if(!titles)SegmentedButton<String>(segments:const [ButtonSegment(value:'body',label:Text('المتن')),ButtonSegment(value:'foot',label:Text('الحواشي')),ButtonSegment(value:'both',label:Text('كلاهما'))],selected:{field},onSelectionChanged:busy?null:(v)=>change(()=>field=v.first)),
             OutlinedButton.icon(onPressed:busy?null:()async{final picked=await chooseSearchScope(ctx,scope??<int>{});if(ctx.mounted&&picked!=null)change(()=>scope=picked);},icon:const Icon(Icons.library_books_outlined),label:Text(scope==null?'كل المكتبة':'${scope!.length} كتاب')),
             TextButton(onPressed:busy?null:()=>change(()=>scope=null),child:const Text('كل المكتبة')),
             FilledButton.icon(onPressed:busy||term.trim().isEmpty?null:()=>run(0),icon:const Icon(Icons.search),label:const Text('بحث')),
           ]),
           if(mode=='near')const Text('التقارب هو مسافة مواقع Lucene (Phrase slop)، وليس عدد الكلمات الفاصلة دائمًا؛ قد يسمح بتبديل ترتيب الكلمات.'),
           const SizedBox(height:8),
           TextFormField(initialValue:exclude,enabled:!busy,decoration:const InputDecoration(labelText:'استبعاد كلمات (اختياري)'),onChanged:(v)=>exclude=v),
         ]else...[
           Wrap(spacing:12,runSpacing:8,crossAxisAlignment:WrapCrossAlignment.center,children:[
             Text('$term${mode=='near'?' • تقارب $slop':''} • ${titles?'عناوين الأبواب':studioSearchFieldLabel(field)} • ${scope==null?'كل المكتبة':'${scope!.length} كتاب'}',style:const TextStyle(fontWeight:FontWeight.bold)),
             OutlinedButton.icon(onPressed:busy?null:()=>change((){result=null;page=-1;starts..clear()..add('');error='';}),icon:const Icon(Icons.edit),label:const Text('بحث جديد')),
             IconButton(tooltip:'الصفحة السابقة',onPressed:busy||page<=0?null:()=>run(page-1),icon:const Icon(Icons.chevron_right)),
             Text('${page+1} / ${current.total==0?1:(current.total+studioCursorPageSize-1)~/studioCursorPageSize}'),
             IconButton(tooltip:'الصفحة التالية',onPressed:busy||!hasNext?null:()=>run(page+1),icon:const Icon(Icons.chevron_left)),
             Text('${current.rows.length} من ${current.total} وثيقة'),
             TextButton.icon(onPressed:busy||current.rows.isEmpty?null:()=>Clipboard.setData(ClipboardData(text:['البحث المباشر: $term · صفحة ${page+1} · ${titles?'عناوين الأبواب':studioSearchFieldLabel(field)}',for(final row in current.rows)'${row['id']} · ${str(byId[studioResultBookId(row['id']!)]?['book_name'])}\n${studioSearchHitText(row)}'].join('\n\n'))),icon:const Icon(Icons.copy),label:const Text('نسخ الصفحة')),
           ]),
         ],
         if(busy)Row(children:[const Expanded(child:LinearProgressIndicator()),TextButton(onPressed:active?.cancelled==true?null:(){active?.cancel();change((){});},child:const Text('إلغاء'))]),
         if(error.isNotEmpty)SelectableText(error,style:TextStyle(color:Theme.of(ctx).colorScheme.error)),
         const Divider(),
         Expanded(child:current==null||current.rows.isEmpty?Center(child:Text(current==null?'ابدأ البحث':'لا توجد نتائج مطابقة')):ListView.separated(itemCount:current.rows.length,separatorBuilder:(_,__)=>const Divider(height:1),itemBuilder:(_,i){
           final row=current.rows[i],id=row['id']!,parts=id.split('-'),bookId=int.parse(parts.first),rawId=int.parse(parts.last),pageId=titles?titlePageId(bookId,rawId):rawId,book=byId[bookId];
           return ListTile(leading:book==null?const Icon(Icons.article_outlined):SizedBox(width:36,height:48,child:coverArt(book,compact:true)),title:Text('${page*studioCursorPageSize+i+1}. ${str(book?['book_name']??id)}'),subtitle:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
             Text('$id · ${str(book?['author_name'])} · ${titles?'عنوان مفهرس':studioSearchFieldLabel(row['matched_field']!)}'),
             Text.rich(marked(excerpt(studioSearchHitText(row),term),term,TextStyle(color:ink,height:1.5)),maxLines:4,overflow:TextOverflow.ellipsis),
           ]),trailing:IconButton(tooltip:'معاينة المصدر',onPressed:busy||book==null||pageId==null?null:()=>previewHit(ctx,book,pageId,pageMeta(bookId,pageId),term),icon:const Icon(Icons.visibility_outlined)));
         })),
       ]))));
     })));
   }finally{active?.cancel();}
 }

 Future<void> showStudioGuide()async{
   final actions=<({String title,String detail,IconData icon,VoidCallback run})>[
     (title:'البحث الممتد',detail:'تصفح نتائج الفهرس المباشر في صفحات مستقلة.',icon:Icons.manage_search,run:()=>showPagedSearch()),
     (title:'البحث العلمي المتقدم',detail:'بحث مرتبط، وصفات وتصفية النتائج.',icon:Icons.search,run:()=>textSearch()),
     (title:'القرآن والتفسير',detail:'فهرس الآيات والنطاقات العلمية.',icon:Icons.menu_book,run:()=>showScienceHub('quran')),
     (title:'الحديث وعلومه',detail:'الأسانيد والبحث في المصادر دون أحكام آلية.',icon:Icons.hub_outlined,run:()=>showScienceHub('hadith')),
     (title:'اللغة والمعاجم',detail:'البحث اللفظي في المصادر اللغوية.',icon:Icons.translate,run:()=>showScienceHub('language')),
     (title:'مركز الباحث',detail:'المشروعات والاقتباسات والتأليف والتصدير.',icon:Icons.edit_note,run:showResearchCenter),
     (title:'قياس الأداء',detail:'قياس صفحات الكتاب المفتوح.',icon:Icons.speed,run:showReadingBenchmark),
     (title:'سلامة المكتبة',detail:'تدقيق النصوص والملفات محليًا.',icon:Icons.fact_check_outlined,run:showIntegrityAudit),
     (title:'النسخ الاحتياطي',detail:'حفظ الملف الشخصي قبل التحديثات.',icon:Icons.backup_outlined,run:backupFullProfile),
   ];
   final chosen=await showDialog<int>(context:studioContext,builder:(d)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(title:const Text('دليل Shamela Studio'),content:SizedBox(width:800,height:520,child:ListView(children:[
     const Text('واجهة مستقلة وغير رسمية. النصوص والفهارس من مكتبتك المحلية؛ لا يوزع التطبيق الكتب ولا يغيّرها. Ctrl+K للأدوات وF1 للاختصارات.'),
     const Divider(),
     for(var i=0;i<actions.length;i++)ListTile(leading:Icon(actions[i].icon),title:Text(actions[i].title),subtitle:Text(actions[i].detail),trailing:const Icon(Icons.chevron_left),onTap:()=>Navigator.pop(d,i)),
   ])),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إغلاق'))])));
   if(mounted&&chosen!=null)actions[chosen].run();
 }
}

// A conventional location is used only when the configured default is absent
// and exactly one candidate exists. Explicit choices are never overridden.
String studioResolveLibraryRoot(String? explicit,String fallback,List<String> candidates,bool Function(String) exists){
 final configured=studioLibraryRoot(explicit,fallback);
 if((explicit!=null&&explicit.trim().isNotEmpty)||exists(configured))return configured;
 final found=candidates.where(exists).toSet();
 return found.length==1?found.single:configured;
}
String studioDiscoverLibraryRoot(String? explicit,String fallback)=>studioResolveLibraryRoot(explicit,fallback,Platform.isWindows?[for(final drive in ['C','D','E','F'])'$drive:\\shamela']:const [],(p)=>File('$p\\database\\master.db').existsSync());

// Local PDF generation using the installed browser's Arabic text shaping.
bool studioPdfEnvelope(Uint8List bytes){
 if(bytes.length<16)return false;
 return ascii.decode(bytes.take(5).toList(),allowInvalid:true)=='%PDF-'&&latin1.decode(bytes.sublist(bytes.length>1024?bytes.length-1024:0)).trimRight().endsWith('%%EOF');
}
Future<Uint8List> studioRenderManuscriptPdf(String htmlText)async{
 if(!Platform.isWindows)throw UnsupportedError('يتطلب إخراج PDF المحلي Edge أو Chrome على Windows');
 final env=Platform.environment;
 final dirs=<String>{for(final key in ['ProgramFiles(x86)','ProgramFiles','LOCALAPPDATA'])if(env[key]?.isNotEmpty==true)env[key]!};
 String? browser;
 for(final dir in dirs){
   for(final relative in [r'Microsoft\Edge\Application\msedge.exe',r'Google\Chrome\Application\chrome.exe']){
     final candidate='$dir\\$relative';
     if(await File(candidate).exists()){browser=candidate;break;}
   }
   if(browser!=null)break;
 }
 if(browser==null)throw StateError('لم يُعثر على Edge أو Chrome. صدّر HTML وافتحه في متصفحك للطباعة إلى PDF.');
 final temp=await Directory.systemTemp.createTemp('shamela_pdf_');
 Process? process;
 try{
   final input=File('${temp.path}\\research.html'),output=File('${temp.path}\\research.pdf');
   await input.writeAsString(htmlText,encoding:utf8,flush:true);
   process=await Process.start(browser,['--headless','--disable-gpu','--no-first-run','--disable-sync','--disable-background-networking','--disable-extensions','--no-pdf-header-footer','--user-data-dir=${temp.path}\\browser','--print-to-pdf=${output.path}',input.uri.toString()]);
   final data=await Future.wait<int>([process.stdout.fold<int>(0,(n,b)=>n+b.length),process.stderr.fold<int>(0,(n,b)=>n+b.length),process.exitCode]).timeout(const Duration(seconds:90));
   if(data[2]!=0||!await output.exists())throw StateError('تعذر إنشاء PDF بواسطة المتصفح المحلي.');
   if(await output.length()>128*1024*1024)throw StateError('ملف PDF أكبر من الحد الآمن.');
   final bytes=await output.readAsBytes();
   if(!studioPdfEnvelope(bytes))throw const FormatException('ملف PDF غير مكتمل');
   return bytes;
 }catch(_){process?.kill();rethrow;}
 finally{try{await temp.delete(recursive:true);}catch(_){}}
}

extension LibraryStartupRecovery on _LibraryScreenState{
 Future<void> chooseInitialLibrary()async{
   if(initializing||ready||profile!=null||File(path(r'database\master.db')).existsSync())return;
   try{
     final folder=await fs.getDirectoryPath();
     if(folder==null||!mounted)return;
     if(!await File('$folder\\database\\master.db').exists()){notice('المجلد لا يحتوي database\\master.db');return;}
     if(!mounted||initializing||ready||profile!=null)return;
     root=folder;
     await init();
   }catch(e){notice('تعذر اختيار المكتبة: $e');}
 }
}
