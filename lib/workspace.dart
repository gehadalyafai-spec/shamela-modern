part of 'main.dart';

// The workspace uses only read-only book connections and the existing Java page reader.
extension ResearchWorkspace on _LibraryScreenState {
  String bookFile(int id)=>path('database\\book\\${(id%1000).toString().padLeft(3,'0')}\\$id.db');
  List<Map<String,Object?>> listBookPages(int id){
    final db=sqlite3.open(bookFile(id),mode:OpenMode.readOnly);
    try{return db.select('SELECT id,part,page FROM page ORDER BY id').map((r)=>Map<String,Object?>.from(r)).toList();}
    finally{db.dispose();}
  }
  Map<String,Object?>? pageMeta(int book,int id){
    try{final db=sqlite3.open(bookFile(book),mode:OpenMode.readOnly);
      try{final rows=db.select('SELECT id,part,page FROM page WHERE id=?',[id]);return rows.isEmpty?null:Map<String,Object?>.from(rows.first);}
      finally{db.dispose();}
    }catch(_){return null;}
  }
  int? titlePageId(int book,int title){
    try{final db=sqlite3.open(bookFile(book),mode:OpenMode.readOnly);
      try{final rows=db.select('SELECT page FROM title WHERE id=?',[title]);return rows.isEmpty?null:rows.first['page'] as int?;}
      finally{db.dispose();}
    }catch(_){return null;}
  }
  Future<String> readPageText(String key,{bool background=false,bool Function()? stillWanted})async{
    final cached=pageCache.remove(key);
    if(cached!=null){pageCache[key]=cached;pageCacheHits++;return cached.text;}
    if(footOnlyCache.containsKey(key))throw StateError('SHAMELA_NO_BODY $key');
    if(pendingPages.contains(key))sharedPageReads++;
    return pendingPages.run(key,()=>loadUncachedPage(key),background:background,stillWanted:stillWanted);
  }
  Future<String> loadUncachedPage(String key)async{
    pageLoads++;
    final source=studioAliases.resolve(key);
    final worker=liveReader;
    if(worker!=null){
      ({String body,String foot})? stored;
      try{stored=await worker.read(source);liveReads++;}
      on StudioExactPageCountException{rethrow;}
      catch(ex){liveReaderStatus='المسار الاحتياطي: $ex';worker.close();if(identical(liveReader,worker))liveReader=null;}
      if(stored!=null){
        final parsed=parseReaderPage(stored.body);
        final foot=parseReaderPage(stored.foot).text;
        if(mounted)footCache.put(key,foot);
        if(parsed.text.trim().isEmpty){
          if(mounted){footOnlyCache[key]=foot;if(footOnlyCache.length>60)footOnlyCache.remove(footOnlyCache.keys.first);}
          throw StateError('SHAMELA_NO_BODY $key');
        }
        if(mounted){pageCache[key]=parsed;if(pageCache.length>60)pageCache.remove(pageCache.keys.first);}
        return parsed.text;
      }
    }
    if(!mounted)throw StateError('Reader disposed');
    if(java==null||jars==null||bridge==null)throw Exception('محرك القراءة غير جاهز');
    final proc=await Process.start(java!,['-Xmx512m','-cp','${bridge!.path};$jars\\*','PageReader',path(r'database\store\page'),source]);
    try{
      final out=proc.stdout.transform(utf8.decoder).join();
      final err=proc.stderr.transform(utf8.decoder).join();
      final result=await Future.wait<Object>([out,err,proc.exitCode]).timeout(const Duration(seconds:45));
      if(result[2]!=0)throw Exception(result[1]);
      final parsed=parseReaderPage((result[0] as String).replaceAll('\r\n','\n').replaceAll('\r','\n'));
      if(parsed.text.trim().isEmpty)throw StateError('SHAMELA_NO_BODY $key body=empty after markup conversion');
      if(mounted){pageCache[key]=parsed;if(pageCache.length>60)pageCache.remove(pageCache.keys.first);}
      return parsed.text;
    }catch(_){proc.kill();rethrow;}
  }
  // Only the same uniquely matched stored document may provide alternate text.
  // Never merge it into the original body, page cache, or citation snapshots.
  Future<String> readStoredFoot(String key)async{
    final cached=footCache.get(key);
    if(cached!=null){footCacheHits++;return cached;}
    if(footOnlyCache.containsKey(key)){footCacheHits++;return footOnlyCache[key]!;}
    return pendingFoot.run(key,()async{
      final inFlight=pendingPages.existing(key);
      if(inFlight!=null){
        try{await inFlight;}catch(_){}
        final fromPage=footCache.get(key);
        if(fromPage!=null){footCacheHits++;return fromPage;}
        if(footOnlyCache.containsKey(key)){footCacheHits++;return footOnlyCache[key]!;}
      }
      final source=studioAliases.resolve(key);
      final result=await research('page','page',source,'',1);
      final foot=studioExactStoredFoot(result,source);
      if(mounted)footCache.put(key,foot);
      return foot;
    });
  }
  Future<StudioDisplayPage> readDisplayPage(String key)async{
    try{return (text:await readPageText(key),footOnly:false);}
    catch(ex){if(!studioMissingBody('$ex'))rethrow;final foot=await readStoredFoot(key);if(foot.trim().isEmpty)rethrow;return (text:foot,footOnly:true);}
  }
  Future<void> prefetchReaderNeighbors(int generation,int index)async{
    if(liveReader==null||selected==null)return;
    final id=bookId;
    for(final next in [index+1,index-1,index+2]){
      if(!mounted||ticket!=generation||bookId!=id||liveReader==null)return;
      if(next<0||next>=pages.length)continue;
      final key='$id-${pages[next]['id']}';
      try{await readPageText(key,background:true,stillWanted:()=>mounted&&ticket==generation&&bookId==id&&liveReader!=null);}catch(_){}
    }
  }
  String studioAliasNote(Map<String,Object?> book,Map<String,Object?>? page){
    if(page==null)return '';
    final key='${book['book_id']}-${page['id']}';
    try{
      final indexOnly=<String>[];
      final source=studioAliases.resolve(key,indexOnlyTargets:indexOnly);
      if(source==key)return '';
      final origin=byId[studioPageKey(source).book];
      return 'رابط الشاملة: $key → $source${origin==null?'':' — ${str(origin['book_name'])}'}${indexOnly.isEmpty?'':' [الوجهة بلا سجل صفحة في SQLite؛ الاسترجاع بالمعرف الصريح من الفهرس]'}';
    }catch(_){return '';}
  }
  Future<void> inspectReaderPage()async{
    final book=selected,pg=currentPageId;
    if(book==null||pg==null||bridge==null||java==null||jars==null)return;
    final id=book['book_id'] as int,position=pos;
    final sample=<int>{pg,for(final page in pages.take(4))page['id'] as int,for(var i=(position-2).clamp(0,pages.length).toInt();i<pages.length&&i<=position+5;i++)pages[i]['id'] as int};
    final title=str(book['book_name']);
    final metadata=StringBuffer('كتاب: $title\nمعرف الكتاب: $id\nمعرف الصفحة المطلوبة: $pg\n${citation(book,pages[position])}\n');
    try{
      final db=sqlite3.open(bookFile(id),mode:OpenMode.readOnly);
      try{
        metadata.writeln('SQLite page columns: ${db.select("PRAGMA table_info(page)").map((r)=>r['name']).join(", ")}');
        for(final page in pages.where((p)=>sample.contains(p['id'])))metadata.writeln('SQLite id=${page['id']} part=${page['part']} printed=${page['page']}');
      }finally{db.dispose();}
    }catch(e){metadata.writeln('SQLite inspection error: $e');}
    final sources=<String>{};
    for(final page in sample){
      final key='$id-$page';
      try{
        final indexOnly=<String>[];
        final source=studioAliases.resolve(key,indexOnlyTargets:indexOnly);
        sources.add(source);
        if(source!=key)metadata.writeln('Alias: $key -> $source');
        if(indexOnly.isNotEmpty)metadata.writeln('Explicit terminal alias target without page row: $source; exact index verification required');
      }catch(ex){metadata.writeln('Alias resolution failed for $key: $ex');}
    }
    Future<String> inspect()async{
      if(sources.isEmpty)return metadata.toString();
      final proc=await Process.start(java!,['-Xmx512m','-cp','${bridge!.path};$jars\\*','PageReader',path(r'database\store\page'),'--inspect',...sources]);
      try{
        final values=await Future.wait<Object>([proc.stdout.transform(utf8.decoder).join(),proc.stderr.transform(utf8.decoder).join(),proc.exitCode]).timeout(const Duration(seconds:60));
        return '$metadata\nLucene exact-ID stored field inventory:\n${values[0]}\nExit: ${values[2]}\n${values[1]}';
      }catch(e){proc.kill();return '$metadata\nInspection failed: $e';}
    }
    final future=inspect();
    await showDialog<void>(context:studioContext,builder:(dialog)=>AlertDialog(title:const Text('فحص النص المخزن للصفحات'),content:SizedBox(width:800,height:440,child:FutureBuilder<String>(future:future,builder:(ctx,snap){
      if(snap.hasError)return SelectableText('تعذر الفحص: ${snap.error}');
      final report=snap.data;if(report==null)return const Center(child:CircularProgressIndicator());
      return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        const Text('يعرض الفحص أسماء الحقول وأطوالها فقط، ولا يعدل الفهرس. انسخ التقرير للمراجعة.'),
        const SizedBox(height:8),Expanded(child:SingleChildScrollView(child:SelectableText(report,textDirection:TextDirection.ltr))),TextButton.icon(onPressed:()=>Clipboard.setData(ClipboardData(text:report)),icon:const Icon(Icons.copy),label:const Text('نسخ التقرير كاملًا')),
      ]);
    })),actions:[TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إغلاق'))]));
  }
  Future<Map<String,Object?>?> chooseBook(BuildContext parent)async{
    String filter='';
    return showDialog<Map<String,Object?>>(context:parent,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
      final q=norm(filter.trim());
      final matches=books.where((b)=>norm('${b['book_name']} ${b['author_name']}').contains(q)).toList();
      return AlertDialog(title:const Text('اختيار كتاب'),content:SizedBox(width:570,height:440,child:Column(children:[
        TextField(autofocus:true,decoration:const InputDecoration(hintText:'اسم الكتاب أو المؤلف',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>filter=v)),
        Padding(padding:const EdgeInsets.all(8),child:Text('${matches.length} كتاب')),
        Expanded(child:ListView.builder(itemCount:matches.length,itemBuilder:(_,i){final b=matches[i];return ListTile(leading:const Icon(Icons.menu_book_outlined),title:Text(str(b['book_name'])),subtitle:Text(str(b['author_name'])),onTap:()=>Navigator.pop(dialog,b));})),
      ])),actions:[TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إلغاء'))]);
    })));
  }
  Future<void> showComparison()async{
    final initial=selected;
    await showDialog<void>(context:studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:Dialog.fullscreen(child:_ComparisonWorkspace(
      choose:chooseBook,loadPages:listBookPages,loadText:readDisplayPage,reference:citation,initial:initial,initialPage:currentPageId,font:readerFont,fontSize:size,
    ))));
  }
  Future<void> findOnPage()async{
    String q=highlight;
    final result=await showDialog<String>(context:studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(title:const Text('تمييز كلمات في الصفحة'),content:TextFormField(initialValue:q,autofocus:true,onChanged:(v)=>q=v,onFieldSubmitted:(v)=>Navigator.pop(dialog,v)),actions:[TextButton(onPressed:()=>Navigator.pop(dialog,''),child:const Text('مسح التمييز')),FilledButton(onPressed:()=>Navigator.pop(dialog,q),child:const Text('تمييز'))])));
    if(mounted&&result!=null){setting(()=>highlight=result);}
  }
  Future<void> showBookDetails()async{
    final book=selected;if(book!=null)await detailedBook(book);
  }
  Future<Map<String,dynamic>?> editProject(BuildContext parent,{Map<String,dynamic>? existing})async{
    String name=str(existing?['name']),description=str(existing?['description']);String? validation;
    return showDialog<Map<String,dynamic>>(context:parent,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change)=>AlertDialog(
      title:Text(existing==null?'مشروع بحثي جديد':'تعديل المشروع'),
      content:SizedBox(width:500,child:Column(mainAxisSize:MainAxisSize.min,children:[
        TextFormField(initialValue:name,autofocus:true,maxLength:100,decoration:InputDecoration(labelText:'عنوان البحث',errorText:validation),onChanged:(v)=>name=v),
        TextFormField(initialValue:description,maxLines:4,decoration:const InputDecoration(labelText:'الهدف أو وصف البحث'),onChanged:(v)=>description=v),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إلغاء')),FilledButton(onPressed:(){
        if(name.trim().isEmpty){change(()=>validation='اكتب عنوانًا للمشروع');return;}
        Navigator.pop(dialog,<String,dynamic>{'id':existing?['id']??DateTime.now().microsecondsSinceEpoch.toString(),'name':name.trim(),'description':description.trim()});
      },child:const Text('حفظ'))],
    ))));
  }
  List<String> membership(Map<String,dynamic> item)=>(item['projects'] as List? ?? []).whereType<String>().toList();
  Future<void> assignProject(Map<String,dynamic> item,BuildContext parent)async{
    if(projects.isEmpty){
      final p=await editProject(parent);if(p==null||!mounted||!parent.mounted)return;
      setting(()=>projects.add(p));
    }
    final selectedIds=membership(item).toSet();
    final ok=await showDialog<bool>(context:parent,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change)=>AlertDialog(title:const Text('إضافة الفائدة إلى مشروعاتك'),content:SizedBox(width:480,height:360,child:ListView(children:[
      for(final p in projects)CheckboxListTile(title:Text(str(p['name'])),value:selectedIds.contains(p['id']),onChanged:(v)=>change((){if(v==true)selectedIds.add(str(p['id']));else selectedIds.remove(str(p['id']));})),
    ])),actions:[TextButton(onPressed:()=>Navigator.pop(dialog,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(dialog,true),child:const Text('حفظ'))]))));
    if(ok==true&&mounted)setting(()=>item['projects']=selectedIds.toList());
  }
  Future<void> showProjects({String? initialProjectId})async{
    String? activeId=initialProjectId??(projects.isEmpty?null:str(projects.first['id']));
    String filter='',projectFilter='';
    bool narrowDetail=initialProjectId!=null;
    await showDialog<void>(context:studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
      final visibleProjects=projects.where((p)=>norm('${str(p['name'])} ${str(p['description'])}').contains(norm(projectFilter.trim()))).toList();
      final current=studioFirst(visibleProjects.where((p)=>p['id']==activeId))??studioFirst(visibleProjects);
      final items=current==null?<Map<String,dynamic>>[]:saved.where((item)=>membership(item).contains(current['id'])).toList();
      final shown=items.where((item)=>studioSavedMatch(item,filter,'')).toList();
      final draft=current==null?<Map<String,dynamic>>[]:validDraft(current['draft'])?draftBlocks(current):<Map<String,dynamic>>[];
      final refs=manuscriptReferences(draft);
      Future<void> create()async{
        final project=await editProject(ctx);
        if(project!=null&&ctx.mounted){setting(()=>projects.add(project));change((){activeId=str(project['id']);projectFilter='';filter='';narrowDetail=true;});}
      }
      return Dialog.fullscreen(child:Scaffold(backgroundColor:canvas,appBar:AppBar(title:const Text('استوديو المشروعات العلمية'),leading:IconButton(tooltip:'إغلاق المشروعات',onPressed:()=>Navigator.pop(dialog),icon:const Icon(Icons.close))),body:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        studioBanner('مساحة الباحث','${studioNumber(projects.length)} مشروعًا · ${studioNumber(saved.length)} فائدة في المحفوظات العامة',Icons.folder_special_outlined),
        const SizedBox(height:12),
        Expanded(child:LayoutBuilder(builder:(layout,bounds){
          final wide=bounds.maxWidth>=900;
          final directory=Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
              FilledButton.icon(onPressed:create,icon:const Icon(Icons.add,size:19),label:const Text('مشروع جديد')),
              const SizedBox(height:10),TextFormField(key:ValueKey('projects-${projects.length}'),initialValue:projectFilter,decoration:const InputDecoration(hintText:'البحث في المشروعات',prefixIcon:Icon(Icons.search,size:18)),onChanged:(v)=>change((){projectFilter=v;filter='';narrowDetail=false;})),
            ])),Divider(height:1,color:line),
            Expanded(child:visibleProjects.isEmpty?const Center(child:Text('لا توجد مشروعات مطابقة')):ListView.separated(itemCount:visibleProjects.length,separatorBuilder:(_,__)=>Divider(height:1,color:line),itemBuilder:(_,i){
              final project=visibleProjects[i];
              final count=saved.where((item)=>membership(item).contains(project['id'])).length;
              return Material(color:project['id']==current?['id']?active:surface,child:ListTile(
                leading:Icon(Icons.folder_outlined,color:accent),
                title:Text(str(project['name']),maxLines:2,overflow:TextOverflow.ellipsis),
                subtitle:Text('$count فائدة · ${validDraft(project['draft'])?draftBlocks(project).length:0} مقطع في المسودة',maxLines:2,overflow:TextOverflow.ellipsis),
                trailing:const Icon(Icons.chevron_left,size:17),onTap:()=>change((){activeId=str(project['id']);filter='';narrowDetail=true;}),
              ));
            })),
          ]);
          final detail=current==null?const Center(child:Text('أنشئ مشروعًا بحثيًا أو اختر مشروعًا من القائمة')):Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
              if(!wide)Align(alignment:AlignmentDirectional.centerStart,child:TextButton.icon(onPressed:()=>change(()=>narrowDetail=false),icon:const Icon(Icons.arrow_forward),label:const Text('جميع المشروعات'))),
              Text('ملف المشروع',style:TextStyle(color:accent,fontWeight:FontWeight.w700,fontSize:12)),
              const SizedBox(height:5),Text(str(current['name']),style:TextStyle(color:ink,fontSize:26,fontWeight:FontWeight.w700),maxLines:3,overflow:TextOverflow.ellipsis),
              if(str(current['description']).isNotEmpty)Padding(padding:const EdgeInsets.only(top:5),child:Text(str(current['description']),maxLines:4,overflow:TextOverflow.ellipsis,style:TextStyle(color:muted))),
              const SizedBox(height:12),
              Wrap(spacing:8,runSpacing:8,children:[
                for(final entry in [('الفوائد',items.length),('مقاطع المسودة',draft.length),('العناوين',draft.where((b)=>b['kind']=='heading').length),('مراجع المسودة',refs.length)])Container(width:112,padding:const EdgeInsets.all(10),decoration:BoxDecoration(color:canvas,border:Border.all(color:line),borderRadius:BorderRadius.circular(8)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('${entry.$2}',style:TextStyle(color:accent,fontSize:24,fontWeight:FontWeight.bold)),Text(entry.$1,style:TextStyle(color:muted,fontSize:11))])),
              ]),
              const SizedBox(height:12),
              Wrap(spacing:8,runSpacing:6,children:[
                FilledButton.icon(onPressed:()async{await openManuscript(current,parent:ctx);if(ctx.mounted)change((){});},icon:const Icon(Icons.edit_document),label:const Text('تحرير المسودة')),
                OutlinedButton.icon(onPressed:items.isEmpty?null:()=>exportProject(ctx,current,items),icon:const Icon(Icons.file_download_outlined),label:const Text('تصدير الفوائد')),
                OutlinedButton.icon(onPressed:()async{final updated=await editProject(ctx,existing:current);if(updated!=null&&ctx.mounted){setting(()=>current.addAll(updated));change((){});}},icon:const Icon(Icons.edit_outlined),label:const Text('تعديل المشروع')),
                PopupMenuButton<String>(tooltip:'إدارة المشروع',onSelected:(v)async{
                  if(v!='delete')return;
                  final yes=await showDialog<bool>(context:ctx,builder:(dialog)=>AlertDialog(title:const Text('حذف المشروع؟'),content:const Text('سيُحذف المشروع ومسودته، وستبقى الفوائد في المحفوظات العامة.'),actions:[TextButton(onPressed:()=>Navigator.pop(dialog,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(dialog,true),child:const Text('حذف'))]));
                  if(yes==true&&ctx.mounted){setting((){projects.remove(current);for(final item in saved){item['projects']=membership(item)..remove(str(current['id']));}});change((){activeId=null;narrowDetail=false;filter='';});}
                },itemBuilder:(_)=>const [PopupMenuItem(value:'delete',child:Text('حذف المشروع'))]),
              ]),
            ])),
            Divider(height:1,color:line),
            Expanded(child:DefaultTabController(key:ValueKey(current['id']),length:3,child:Column(children:[
              const TabBar(tabs:[Tab(text:'الفوائد'),Tab(text:'هيكل المسودة'),Tab(text:'المراجع')]),
              Expanded(child:TabBarView(children:[
                Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                  Padding(padding:const EdgeInsets.all(12),child:TextFormField(key:ValueKey(current['id']),initialValue:filter,decoration:const InputDecoration(hintText:'البحث داخل فوائد المشروع',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>filter=v))),
                  Padding(padding:const EdgeInsets.symmetric(horizontal:12),child:Text('${shown.length} من ${items.length} فائدة',style:TextStyle(color:muted,fontSize:12))),
                  Expanded(child:shown.isEmpty?const Center(child:Text('أضف فوائد من دفتر الباحث أو غيّر البحث.')):ListView.separated(itemCount:shown.length,separatorBuilder:(_,__)=>Divider(height:1,color:line),itemBuilder:(_,i){
                    final item=shown[i],book=byId[item['book']],page=item['pageId'];
                    return ListTile(leading:Icon(Icons.bookmark_outline,color:accent),title:Text(str(item['title']).isEmpty?str(item['citation']):str(item['title']),maxLines:2,overflow:TextOverflow.ellipsis),subtitle:Text('${str(item['citation'])}\n${str(item['note']).isEmpty?excerpt(str(item['text']),''):str(item['note'])}',maxLines:3,overflow:TextOverflow.ellipsis),
                      onTap:book==null||page is! int?null:(){Navigator.pop(dialog);openBook(book,targetPage:page);},
                      trailing:IconButton(tooltip:'إزالة من المشروع فقط',icon:const Icon(Icons.remove_circle_outline),onPressed:(){setting(()=>item['projects']=membership(item)..remove(str(current['id'])));change((){});}));
                  })),
                ]),
                draft.isEmpty?const Center(child:Text('لا توجد مقاطع في المسودة حتى الآن.')):ListView.separated(padding:const EdgeInsets.all(12),itemCount:draft.length,separatorBuilder:(_,__)=>Divider(height:1,color:line),itemBuilder:(_,i){
                  final block=draft[i],kind=block['kind'];
                  return ListTile(leading:Icon(kind=='heading'?Icons.title:kind=='quote'?Icons.format_quote:Icons.notes,color:accent),title:Text(str(block['text']),maxLines:kind=='heading'?2:3,overflow:TextOverflow.ellipsis),subtitle:kind=='quote'?Text(str(block['citation']),maxLines:2,overflow:TextOverflow.ellipsis):null);
                }),
                refs.isEmpty?const Center(child:Text('تظهر مراجع المسودة عند إدراج اقتباسات موثقة.')):ListView.separated(padding:const EdgeInsets.all(12),itemCount:refs.length,separatorBuilder:(_,__)=>Divider(height:1,color:line),itemBuilder:(_,i)=>ListTile(leading:CircleAvatar(backgroundColor:active,foregroundColor:accent,child:Text('${i+1}')),title:SelectableText(refs[i]))),
              ])),
            ]))),
          ]);
          if(!wide)return studioPanel(narrowDetail&&current!=null?detail:directory);
          return Row(crossAxisAlignment:CrossAxisAlignment.stretch,children:[SizedBox(width:285,child:studioPanel(directory)),const SizedBox(width:12),Expanded(child:studioPanel(detail))]);
        })),
      ]))));
    })));
  }
  Future<void> exportProject(BuildContext parent,Map<String,dynamic> project,List<Map<String,dynamic>> items)async{
    final documents=Platform.environment['USERPROFILE'];
    String folder=documents==null?Directory.systemTemp.path:'$documents\\Documents';
    if(!Directory(folder).existsSync())folder=Platform.environment['LOCALAPPDATA']??Directory.systemTemp.path;
    String filename='$folder\\Shamela-${DateTime.now().millisecondsSinceEpoch}.html';
    String type='html';String? message;
    await showDialog<void>(context:parent,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change)=>AlertDialog(
      title:const Text('تصدير المشروع'),
      content:SizedBox(width:600,child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        DropdownButton<String>(value:type,items:const [DropdownMenuItem(value:'docx',child:Text('Word — DOCX')),DropdownMenuItem(value:'html',child:Text('HTML — يفتح في المتصفح وWord')),DropdownMenuItem(value:'txt',child:Text('نص UTF-8'))],onChanged:(v){if(v!=null)change((){type=v;filename=filename.replaceFirst(RegExp(r'\.(html|txt|docx)$',caseSensitive:false),'.$v');});}),
        TextFormField(key:ValueKey(type),initialValue:filename,decoration:const InputDecoration(labelText:'مسار الملف على جهازك'),onChanged:(v)=>filename=v),
        const SizedBox(height:10),
        const Text('يتضمن عنوان البحث والفوائد كاملة ومراجعها وملاحظاتك. لا يُستبدل ملف موجود.'),
        if(message!=null)Text(message!,style:const TextStyle(color:Colors.red)),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إلغاء')),FilledButton(onPressed:()async{
        try{
          final dest=File(filename.trim());if(!filename.toLowerCase().endsWith('.$type'))throw Exception('امتداد الملف يجب أن يكون .$type');
          if(await dest.exists())throw Exception('الملف موجود؛ اختر اسمًا آخر');
          if(!await dest.parent.exists())throw Exception('المجلد غير موجود');
          final bytes=type=='docx'?projectDocx(project,items):utf8.encode('\uFEFF${type=='html'?projectHtml(project,items):projectText(project,items)}');
          await dest.create(exclusive:true);await dest.writeAsBytes(bytes,flush:true);
          if(ctx.mounted)Navigator.pop(dialog);notice('تم التصدير إلى ${dest.path}');
        }catch(e){if(ctx.mounted)change(()=>message=str(e));}
      },child:const Text('تصدير'))],
    ))));
  }
}

String projectText(Map<String,dynamic> project,List<Map<String,dynamic>> items){
  final out=StringBuffer('${project['name']}\n${project['description']??''}\n\n');
  for(var i=0;i<items.length;i++){
    final item=items[i];
    out.writeln('${i+1}. ${str(item['title']).isEmpty?item['citation']:item['title']}');if(str(item['title']).isNotEmpty)out.writeln(item['citation']);out.writeln(item['text']??'');
    if(str(item['note']).isNotEmpty)out.writeln('ملاحظة الباحث: ${item['note']}');
    out.writeln('\n────────────\n');
  }
  return out.toString();
}
String projectHtml(Map<String,dynamic> project,List<Map<String,dynamic>> items){
  String esc(Object? o)=>const HtmlEscape().convert(str(o));
  final out=StringBuffer('<!doctype html><html lang="ar" dir="rtl"><head><meta charset="utf-8"><title>${esc(project['name'])}</title><style>body{font-family:Arial,sans-serif;line-height:1.8;margin:2.5em;color:#24362c}h1,h2{color:#234b40}section{border-top:1px solid #ccc;padding:1em 0}.quote{white-space:pre-wrap;font-size:16pt}.note{background:#f2f5ed;padding:0.7em;white-space:pre-wrap}</style></head><body><h1>${esc(project['name'])}</h1><p>${esc(project['description'])}</p>');
  for(var i=0;i<items.length;i++){
    final item=items[i];out.write('<section><h2>${i+1}. ${esc(str(item['title']).isEmpty?item['citation']:item['title'])}</h2>');if(str(item['title']).isNotEmpty)out.write('<p>${esc(item['citation'])}</p>');out.write('<div class="quote">${esc(item['text'])}</div>');
    if(str(item['note']).isNotEmpty)out.write('<p class="note">ملاحظة الباحث: ${esc(item['note'])}</p>');
    out.write('</section>');
  }
  return '$out</body></html>';
}

class _ComparisonWorkspace extends StatelessWidget {
  const _ComparisonWorkspace({required this.choose,required this.loadPages,required this.loadText,required this.reference,required this.initial,required this.initialPage,required this.font,required this.fontSize});
  final Future<Map<String,Object?>?> Function(BuildContext) choose;
  final List<Map<String,Object?>> Function(int) loadPages;
  final Future<StudioDisplayPage> Function(String) loadText;
  final String Function(Map<String,Object?>,Map<String,Object?>?) reference;
  final Map<String,Object?>? initial;
  final int? initialPage;
  final String font;final double fontSize;
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('مقارنة الكتب'),leading:IconButton(icon:const Icon(Icons.close),tooltip:'إغلاق المقارنة',onPressed:()=>Navigator.pop(context))),body:SafeArea(child:Padding(padding:const EdgeInsets.all(12),child:LayoutBuilder(builder:(context,box){
    Widget pane(String label,Map<String,Object?>? initialBook,int? pg)=>_ComparePane(key:ValueKey(label),label:label,choose:choose,loadPages:loadPages,loadText:loadText,reference:reference,initial:initialBook,initialPage:pg,font:font,fontSize:fontSize);
    final children=[Expanded(child:pane('الكتاب الأول',initial,initialPage)),const SizedBox(width:12,height:12),Expanded(child:pane('الكتاب الثاني',null,null))];
    return box.maxWidth>=850?Row(crossAxisAlignment:CrossAxisAlignment.stretch,children:children):Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:children);
  }))));
}
class _ComparePane extends StatefulWidget {
  const _ComparePane({super.key,required this.label,required this.choose,required this.loadPages,required this.loadText,required this.reference,required this.initial,required this.initialPage,required this.font,required this.fontSize});
  final String label,font;final double fontSize;
  final Future<Map<String,Object?>?> Function(BuildContext) choose;
  final List<Map<String,Object?>> Function(int) loadPages;
  final Future<StudioDisplayPage> Function(String) loadText;
  final String Function(Map<String,Object?>,Map<String,Object?>?) reference;
  final Map<String,Object?>? initial;final int? initialPage;
  @override State<_ComparePane> createState()=>_ComparePaneState();
}
class _ComparePaneState extends State<_ComparePane>{
  Map<String,Object?>? book;List<Map<String,Object?>> rows=[];
  int pos=0,token=0;bool busy=false,footOnly=false;String body='',error='';
  @override void initState(){super.initState();if(widget.initial!=null)WidgetsBinding.instance.addPostFrameCallback((_){if(mounted)open(widget.initial!,widget.initialPage);});}
  Future<void> open(Map<String,Object?> b,int? pg)async{
    token++;setState((){book=b;rows=[];body='';error='';pos=0;busy=true;});
    try{final result=widget.loadPages(b['book_id'] as int);if(result.isEmpty)throw Exception('لا توجد صفحات محلية');
      final ix=pg==null?0:result.indexWhere((r)=>r['id']==pg);
      if(!mounted)return;setState(()=>rows=result);await load(ix<0?0:ix);
    }catch(e){if(mounted)setState((){error=str(e);busy=false;});}
  }
  Future<void> load(int index)async{
    if(index<0||index>=rows.length||book==null)return;
    final t=++token;final id='${book!['book_id']}-${rows[index]['id']}';
    setState((){pos=index;body='';error='';busy=true;});
    try{final page=await widget.loadText(id);if(mounted&&t==token)setState((){body=page.text;footOnly=page.footOnly;});}
    catch(e){if(mounted&&t==token)setState(()=>error=str(e));}
    finally{if(mounted&&t==token)setState(()=>busy=false);}
  }
  Future<void> choose()async{final selected=await widget.choose(context);if(mounted&&selected!=null)await open(selected,null);}
  Future<void> jump()async{
    String input='${pos+1}';
    final target=await showDialog<int>(context:context,builder:(dialog)=>AlertDialog(title:const Text('ترتيب الصفحة داخل الكتاب'),content:TextFormField(initialValue:input,keyboardType:TextInputType.number,onChanged:(v)=>input=v),actions:[TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إلغاء')),FilledButton(onPressed:(){final n=int.tryParse(input);if(n!=null&&n>=1&&n<=rows.length)Navigator.pop(dialog,n-1);},child:const Text('انتقال'))]));
    if(mounted&&target!=null)await load(target);
  }
  @override Widget build(BuildContext context){
    final theme=Theme.of(context);final page=rows.isEmpty?null:rows[pos];
    return Card(clipBehavior:Clip.antiAlias,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Padding(padding:const EdgeInsets.all(12),child:Row(children:[
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(widget.label,style:theme.textTheme.labelMedium),Text(str(book?['book_name']??'اختر كتابًا'),maxLines:2,overflow:TextOverflow.ellipsis,style:theme.textTheme.titleMedium)])),
        IconButton(tooltip:'اختيار كتاب',icon:const Icon(Icons.menu_book),onPressed:choose),
        IconButton(tooltip:'نسخ النص مع مصدره',icon:const Icon(Icons.copy),onPressed:body.isEmpty||book==null?null:()=>Clipboard.setData(ClipboardData(text:'${footOnly?studioFootLabel+'\n':''}$body\n\n${widget.reference(book!,page)}'))),
      ])),
      const Divider(height:1),
      Expanded(child:busy?const Center(child:CircularProgressIndicator()):error.isNotEmpty?SingleChildScrollView(padding:const EdgeInsets.all(15),child:SelectableText(error)):book==null?Center(child:OutlinedButton.icon(onPressed:choose,icon:const Icon(Icons.add),label:const Text('اختر كتابًا للمقارنة'))):SingleChildScrollView(key:ValueKey('${book!['book_id']}-$pos'),padding:const EdgeInsets.all(20),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[if(footOnly)const Text(studioFootLabel),SelectableText(body,style:TextStyle(fontFamily:widget.font,fontFamilyFallback:studioArabicFallbacks,fontSize:widget.fontSize.clamp(18,32).toDouble(),height:1.8))]))),
      const Divider(height:1),
      Row(children:[TextButton(onPressed:busy||pos==0?null:()=>load(pos-1),child:const Text('السابق')),Expanded(child:TextButton(onPressed:rows.isEmpty||busy?null:jump,child:Text(page==null?'—':'${pos+1}/${rows.length} • ج ${page['part']??'—'} ص ${page['page']??'—'}',textAlign:TextAlign.center))),TextButton(onPressed:busy||pos+1>=rows.length?null:()=>load(pos+1),child:const Text('التالي'))]),
    ]));
  }
}


// Catalog audit: checks only the expected SQLite files, without touching originals.
extension CatalogAudit on _LibraryScreenState {
  Future<void> showLibraryAudit() async {
    final expected=List<Map<String,Object?>>.from(books);
    final missing=<Map<String,Object?>>[];
    final status=<int,bool>{};
    final metadataMissing=expected.where((b)=>(b['major_ondisk'] as int? ?? 0)<=0).length;
    int done=0;bool busy=false;bool started=false;String problem='';
    await showDialog<void>(context:studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
      Future<void> scan() async {
        if(busy)return;
        change((){busy=true;done=0;missing.clear();status.clear();problem='';});
        try{
          final dir=Directory(path(r'database\book'));
          if(!await dir.exists())throw Exception('مجلد ملفات الكتب غير موجود');
          for(int start=0;start<expected.length;start+=64){
            if(!ctx.mounted)return;
            final batch=expected.skip(start).take(64).toList();
            final flags=await Future.wait(batch.map((b)=>File(bookFile(b['book_id'] as int)).exists()));
            if(!ctx.mounted)return;
            change((){for(int i=0;i<batch.length;i++){final b=batch[i];status[b['book_id'] as int]=flags[i];if(!flags[i])missing.add(b);}done+=batch.length;});
          }
          refreshState(()=>localFileStatus.addAll(status));
        }catch(e){if(ctx.mounted)change(()=>problem=str(e));}
        finally{if(ctx.mounted)change(()=>busy=false);}
      }
      if(!started){started=true;WidgetsBinding.instance.addPostFrameCallback((_){if(ctx.mounted)scan();});}
      final complete=done==expected.length&&!busy&&problem.isEmpty;
      final lectureMissing=missing.where((b)=>b['book_type']==6).length;
      return AlertDialog(title:const Text('فحص اكتمال ملفات المكتبة'),content:SizedBox(width:710,height:480,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text('عدد سجلات الفهرس: ${expected.length} • مؤشر عدم التثبيت: $metadataMissing'),
        const SizedBox(height:8),
        LinearProgressIndicator(value:expected.isEmpty?0.0:done/expected.length),
        const SizedBox(height:8),
        Text('تم فحص $done سجلًا • ملفات موجودة: ${done-missing.length} • ملفات غير موجودة: ${missing.length}'),
        Text('ملفات المحاضرات غير الموجودة: $lectureMissing'),
        const SizedBox(height:8),
        const Text('الفحص يتحقق من وجود ملفات SQLite المتوقعة فقط؛ لا يثبت سلامة النصوص داخل Lucene ولا يضيف كتبًا أو ينزلها.'),
        if(problem.isNotEmpty)SelectableText(problem),
        const Divider(),
        Expanded(child:missing.isEmpty?Center(child:Text(complete?'لم تُكتشف ملفات كتب مفقودة.':'يجري فحص الملفات...')):ListView.builder(itemCount:missing.length,itemBuilder:(_,i){
          final b=missing[i];
          return ListTile(leading:const Icon(Icons.error_outline),title:Text(str(b['book_name'])),subtitle:Text('معرف ${b['book_id']} • ${str(b['author_name'])}'));
        })),
      ])),actions:[
        TextButton(onPressed:busy?null:()=>scan(),child:const Text('إعادة الفحص')),
        TextButton.icon(onPressed:!complete?null:()async{
          final report=StringBuffer('Shamela Modern — فحص ملفات الكتب\nسجلات الفهرس: ${expected.length}\nملفات موجودة: ${done-missing.length}\nملفات مفقودة: ${missing.length}\nمؤشر عدم التثبيت: $metadataMissing\nمحاضرات مفقودة: $lectureMissing\n');
          for(final b in missing){report.writeln('${b['book_id']}\t${b['book_name']}\t${bookFile(b['book_id'] as int)}');}
          await Clipboard.setData(ClipboardData(text:report.toString()));if(ctx.mounted)notice('نُسخ تقرير الفحص');
        },icon:const Icon(Icons.copy),label:const Text('نسخ التقرير')),
        TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إغلاق')),
      ]);
    })));
  }
  Future<void> showAuthorIndex() async {
    final groups=studioAuthorGroups(books);
    String q='',bookQuery='',sort='name';bool onlyLectures=false;
    int? authorId;
    await showDialog<void>(context:studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
      final shown=groups.entries.where((e)=>norm(str(e.value.first['author_name'])).contains(norm(q.trim()))&&(!onlyLectures||e.value.any((b)=>b['book_type']==6))).toList();
      int count(List<Map<String,Object?>> b)=>onlyLectures?b.where((x)=>x['book_type']==6).length:b.length;
      shown.sort((a,b){
        final aa=a.value.first,bb=b.value.first;
        if(sort=='count'){final c=count(b.value).compareTo(count(a.value));if(c!=0)return c;}
        if(sort=='death'){final x=aa['death_number'],y=bb['death_number'];final c=(x is int&&x>0?x:999999).compareTo(y is int&&y>0?y:999999);if(c!=0)return c;}
        final c=norm(str(aa['author_name'])).compareTo(norm(str(bb['author_name'])));
        return c!=0?c:a.key.compareTo(b.key);
      });
      final selected=studioFirst(shown.where((e)=>e.key==authorId))??studioFirst(shown);
      final author=selected==null?null:selected.value.first;
      final titles=selected==null?<Map<String,Object?>>[]:selected.value.where((b)=>(!onlyLectures||b['book_type']==6)&&norm(str(b['book_name'])).contains(norm(bookQuery.trim()))).toList();
      void open(Map<String,Object?> book){Navigator.pop(dialog);openBook(book);}
      return Dialog.fullscreen(child:Scaffold(backgroundColor:canvas,appBar:AppBar(title:const Text('دليل المؤلفين'),leading:IconButton(tooltip:'إغلاق الدليل',onPressed:()=>Navigator.pop(dialog),icon:const Icon(Icons.close))),body:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        studioBanner('أعلام المكتبة','${studioNumber(groups.length)} مؤلفًا رئيسيًا مرتبطًا بسجلات الكتب',Icons.people_outline),
        const SizedBox(height:12),
        Wrap(spacing:8,runSpacing:8,crossAxisAlignment:WrapCrossAlignment.center,children:[
          SizedBox(width:280,child:TextField(decoration:const InputDecoration(hintText:'ابحث عن مؤلف أو شيخ',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change((){q=v;authorId=null;bookQuery='';}))),
          FilterChip(label:const Text('أصحاب المحاضرات فقط'),selected:onlyLectures,onSelected:(v)=>change((){onlyLectures=v;authorId=null;bookQuery='';})),
          PopupMenuButton<String>(tooltip:'ترتيب المؤلفين',initialValue:sort,onSelected:(v)=>change(()=>sort=v),itemBuilder:(_)=>const [PopupMenuItem(value:'name',child:Text('الاسم')),PopupMenuItem(value:'count',child:Text('عدد الكتب')),PopupMenuItem(value:'death',child:Text('تاريخ الوفاة'))],child:Padding(padding:const EdgeInsets.all(10),child:Row(mainAxisSize:MainAxisSize.min,children:[const Icon(Icons.sort,size:18),const SizedBox(width:6),Text(sort=='count'?'عدد الكتب':sort=='death'?'الوفاة':'الاسم')]))),
          Text('${studioNumber(shown.length)} نتيجة',style:TextStyle(color:muted)),
        ]),
        const SizedBox(height:10),
        Expanded(child:LayoutBuilder(builder:(context,box){
          final wide=box.maxWidth>=790;
          final directory=ListView.separated(itemCount:shown.length,separatorBuilder:(_,__)=>Divider(height:1,color:line),itemBuilder:(_,i){
            final entry=shown[i],data=entry.value.first;
            return Material(color:entry.key==selected?.key?active:surface,child:ListTile(
              leading:CircleAvatar(backgroundColor:active,foregroundColor:accent,child:const Icon(Icons.person_outline,size:20)),
              title:Text(str(data['author_name']),maxLines:2,overflow:TextOverflow.ellipsis),subtitle:Text('${count(entry.value)} سجل · ${str(data['death_text']).isEmpty?'وفاة غير مسجلة':str(data['death_text'])}',maxLines:2,overflow:TextOverflow.ellipsis),
              trailing:const Icon(Icons.chevron_left,size:17),onTap:()=>change((){authorId=entry.key;bookQuery='';}),
            ));
          });
          final details=author==null?const Center(child:Text('لا يوجد مؤلف مطابق')):Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
              Text('ملف المؤلف',style:TextStyle(color:accent,fontSize:12,fontWeight:FontWeight.bold)),const SizedBox(height:5),
              Text(str(author['author_name']),style:TextStyle(color:ink,fontFamily:'Traditional Arabic',fontWeight:FontWeight.bold,fontSize:29)),
              Text('${str(author['death_text']).isEmpty?'الوفاة غير مسجلة':str(author['death_text'])} · ${count(selected!.value)} سجل',style:TextStyle(color:muted,fontSize:12)),
              const SizedBox(height:10),
              Wrap(spacing:8,runSpacing:6,children:[
                FilledButton.icon(onPressed:(){final ids=selected.value.where((b)=>!onlyLectures||b['book_type']==6).map((b)=>b['book_id'] as int).toSet();Navigator.pop(dialog);textSearch(initialBooks:ids);},icon:const Icon(Icons.search,size:18),label:const Text('بحث في مؤلفاته')),
                if(!wide)OutlinedButton(onPressed:()=>change(()=>authorId=null),child:const Text('دليل الأسماء')),
              ]),
              const SizedBox(height:10),
              TextField(key:ValueKey(selected.key),decoration:const InputDecoration(hintText:'تصفية عناوين المؤلفات',prefixIcon:Icon(Icons.filter_list,size:18)),onChanged:(v)=>change(()=>bookQuery=v)),
            ])),
            Divider(height:1,color:line),
            Expanded(child:titles.isEmpty?const Center(child:Text('لا توجد مؤلفات مطابقة')):ListView.separated(itemCount:titles.length,separatorBuilder:(_,__)=>Divider(height:1,color:line),itemBuilder:(_,i){
              final book=titles[i];
              return ListTile(leading:SizedBox(width:36,height:48,child:coverArt(book,compact:true)),title:Text(str(book['book_name']),maxLines:2,overflow:TextOverflow.ellipsis),subtitle:Text(studioCategoryOf(book)),trailing:IconButton(tooltip:'بيانات الكتاب',icon:const Icon(Icons.info_outline),onPressed:(){Navigator.pop(dialog);detailedBook(book);}),onTap:()=>open(book));
            })),
          ]);
          if(!wide)return studioPanel(authorId==null?directory:details);
          return Row(crossAxisAlignment:CrossAxisAlignment.stretch,children:[SizedBox(width:320,child:studioPanel(directory)),const SizedBox(width:12),Expanded(child:studioPanel(details))]);
        })),
      ]))));
    })));
  }

}

 
// Compatibility views only: current master.db has no old group membership table.
class _LegacyGroup {
 const _LegacyGroup(this.id,this.name,{this.cats=const [],this.types=const [],this.authors=const [],this.words=const [],this.note=''});
 final int id; final String name,note;
 final List<int> cats,types,authors;
 final List<String> words;
 bool get available=>cats.isNotEmpty||types.isNotEmpty||authors.isNotEmpty||words.isNotEmpty;
 String get description=>note.isNotEmpty?note:authors.isNotEmpty?'حسب المؤلف الرئيسي في الفهرس الحالي.':types.isNotEmpty?'حسب نوع الكتاب في الفهرس الحالي.':'مطابقة أقسام الفهرس الحالي؛ ليست إثباتًا لقائمة الكتب القديمة.';
 bool matches(Map<String,Object?> b){
   if(!available)return false;
   final categorical=cats.contains(b['book_category'])||types.contains(b['book_type'])||authors.contains(b['main_author']);
   if(words.isEmpty)return categorical;
   if((cats.isNotEmpty||types.isNotEmpty||authors.isNotEmpty)&&!categorical)return false;
   final title=norm(str(b['book_name']));
   return words.any((word)=>title.contains(norm(word)));
 }
}
const _legacyGroups=<_LegacyGroup>[
  _LegacyGroup(-100,"العقيدة",cats:[1],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-101,"التفاسير",cats:[3],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-102,"علوم القرآن",cats:[4],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-103,"متون الحديث",cats:[6],types:[],authors:[],words:[],note:"قسم كتب السنة أوسع من متون الحديث القديمة."),
  _LegacyGroup(-104,"الأجزاء الحديثية",cats:[6,8],types:[],authors:[],words:["جزء","أجزاء","الجزء","الأجزاء"],note:"مطابقة عناوين في أقسام السنة والتخريج؛ ليست قائمة العضوية القديمة."),
  _LegacyGroup(-105,"كتب ابن أبي الدنيا",cats:[],types:[],authors:[273],words:[],note:""),
  _LegacyGroup(-106,"شروح الحديث",cats:[7],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-107,"كتب التخريج والزوائد",cats:[8],types:[],authors:[],words:[],note:"التخريج والأطراف؛ قد توجد الزوائد في كتب السنة أيضًا."),
  _LegacyGroup(-108,"كتب الألباني",cats:[],types:[],authors:[414],words:[],note:""),
  _LegacyGroup(-109,"العلل والسؤالات",cats:[9],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-110,"أصول الفقه والقواعد الفقهية",cats:[11,12],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-111,"فقه حنفي",cats:[14],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-112,"فقه مالكي",cats:[15],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-113,"فقه شافعي",cats:[16],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-114,"فقه حنبلي",cats:[17],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-115,"فقه عام",cats:[18],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-116,"السياسة الشرعية والقضاء",cats:[20],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-117,"الفتاوى",cats:[22],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-118,"كتب ابن تيمية",cats:[],types:[],authors:[54],words:[],note:""),
  _LegacyGroup(-119,"كتب ابن القيم",cats:[],types:[],authors:[14],words:[],note:""),
  _LegacyGroup(-120,"السيرة والشمائل",cats:[24],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-121,"التاريخ",cats:[25],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-122,"التراجم والطبقات",cats:[26],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-123,"الأنساب",cats:[27],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-124,"كتب اللغة",cats:[29],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-125,"الغريب والمعاجم ولغة الفقه",cats:[30],types:[],authors:[],words:[],note:"الغريب والمعاجم في التصنيف الحالي؛ بعض لغة الفقه قد تكون موزعة."),
  _LegacyGroup(-126,"النحو والصرف",cats:[31],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-127,"الأدب والبلاغة",cats:[32,35],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-128,"الدواوين الشعرية",cats:[34],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-129,"الجوامع والمجلات ونحوها",cats:[36],types:[2],authors:[],words:[],note:"الجوامع وسجلات النوع 2، وتشمل مقالات وبحوثًا؛ تجميع تقريبي."),
  _LegacyGroup(-130,"فهارس الكتب والأدلة",cats:[37],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-131,"محاضرات مفرغة",cats:[],types:[6],authors:[],words:[],note:""),
  _LegacyGroup(-132,"الدعوة وأحوال المسلمين",cats:[],types:[],authors:[],words:["الدعوة","الدعاة","أحوال المسلمين","واقع المسلمين","دعوة"],note:"ترشيح بالعناوين؛ لا توجد عضوية أصلية لهذه المجموعة في الفهرس الحالي."),
  _LegacyGroup(-133,"كتب إسلامية عامة",cats:[39],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-134,"علوم أخرى",cats:[40],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-135,"الرقائق والآداب والأذكار",cats:[23],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-136,"بحوث ومسائل",cats:[19],types:[2,4],authors:[],words:[],note:"مسائل فقهية وسجلات النوعين 2 و4؛ تجميع تقريبي."),
  _LegacyGroup(-137,"البلدان والجغرافيا والرحلات",cats:[28],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-138,"علوم الحديث",cats:[10],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-139,"مخطوطات حديثية",cats:[],types:[3],authors:[],words:[],note:"سجلات النوع 3 في النسخة الحالية؛ لا نملك قائمة المجموعة القديمة."),
  _LegacyGroup(-140,"التجويد والقراءات",cats:[5],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-141,"الفرق والردود",cats:[2],types:[],authors:[],words:[],note:""),
  _LegacyGroup(-142,"كتب الطوائف المبتدعة",cats:[],types:[],authors:[],words:[],note:"لا يوجد تصنيف مطابق موثّق. راجع الفرق والردود للمؤلفات المتعلقة بالموضوع، دون اعتبارها نفس المجموعة."),
  _LegacyGroup(-143,"مكتبة الحاج والمعتمر",cats:[],types:[],authors:[],words:["الحج","العمرة","المناسك","المعتمر","الحجاج"],note:"ترشيح بالعناوين؛ يحتاج مراجعة بشرية. لا يمثل عضوية المجموعة القديمة."),
  _LegacyGroup(-144,"المكتبة الرمضانية",cats:[],types:[],authors:[],words:["رمضان","رمضانية","الصيام","الصوم","التراويح","ليلة القدر"],note:"ترشيح بالعناوين؛ لا يمثل عضوية المجموعة القديمة."),
  _LegacyGroup(-145,"other langh",cats:[],types:[],authors:[],words:[],note:"لا يوجد حقل لغة موثّق أو تصنيف مطابق في master.db؛ لا يمكن تحديد الكتب من العنوان وحده."),
];
_LegacyGroup? legacyGroup(int? id){
 for(final group in _legacyGroups){if(group.id==id)return group;}return null;
}
extension LegacyCatalog on _LibraryScreenState {
 Future<void> showLegacyCatalog() async {
   final totals=studioLegacyCounts;
   String q='';
   final choice=await showDialog<int>(context:studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
     final shown=_legacyGroups.where((g)=>norm(g.name).contains(norm(q))).toList();
     return AlertDialog(title:const Text('تصنيفات الشاملة القديمة'),content:SizedBox(width:760,height:550,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       Text('جميع المجموعات الظاهرة في الصور (${_legacyGroups.length}). هذه طرق عرض لنفس الكتب وليست نسخًا إضافية منها.'),
       const SizedBox(height:8),
       const Text('الأقسام المطابقة بحسب الفهرس الحالي، والتجميعات التقريبية موضحة صراحةً. لا يمكن إثبات اكتمال قائمة الكتب القديمة من صور الأقسام وحدها.'),
       const SizedBox(height:8),
       TextField(decoration:const InputDecoration(hintText:'ابحث عن مجموعة',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>q=v)),
       const Divider(),
       Expanded(child:ListView.builder(itemCount:shown.length,itemBuilder:(_,i){
         final g=shown[i];
         return ListTile(leading:Icon(g.available?Icons.folder_outlined:Icons.info_outline),title:Text(g.name),subtitle:Text(g.description),trailing:Text(g.available?'${totals[g.id]}':'غير محدد'),enabled:g.available,onTap:g.available?()=>Navigator.pop(dialog,g.id):null);
       })),
     ])),actions:[
       TextButton.icon(onPressed:()async{
         final report=_legacyGroups.map((g)=>'${g.name}\t${g.available?totals[g.id]:"غير محدد"}\t${g.description}').join('\n');
         await Clipboard.setData(ClipboardData(text:report));if(ctx.mounted)notice('نُسخ تقرير التصنيفات');
       },icon:const Icon(Icons.copy),label:const Text('نسخ تقرير التصنيفات')),
       TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إغلاق')),
     ]);
   })));
   if(choice!=null&&mounted){refreshState(()=>studioLegacyMode=true);browseCollection(choice);}
 }
}
