part of 'main.dart';

Future<int> studioCreateProfileSnapshot(Database source,String destination)async{
 final target=File(destination);
 if(!target.path.toLowerCase().endsWith('.db'))throw const FormatException('امتداد النسخة الكاملة يجب أن يكون db');
 await target.create(exclusive:true);
 try{
   source.execute('VACUUM INTO ?',[target.absolute.path]);
   final copy=sqlite3.open(target.absolute.path,mode:OpenMode.readOnly);
   try{
     final check=copy.select('PRAGMA quick_check');
     if(check.length!=1||check.first.values.first!='ok')throw StateError('لم يجتز الملف فحص SQLite');
   }finally{copy.dispose();}
   return await target.length();
 }catch(_){try{await target.delete();}catch(_){}rethrow;}
}
typedef StudioProfileInspection=({int bytes,Map<String,int> counts,List<String> extraTables});
/// Inspect a candidate snapshot without attaching it to the active profile.
/// Only fixed table identifiers are queried. No writes or SQL from the file.
StudioProfileInspection studioInspectProfileSnapshot(String path){
 final file=File(path),size=file.lengthSync();
 if(size<100||size>512*1024*1024)throw const FormatException('حجم النسخة خارج الحد المدعوم (512 MiB)');
 final db=sqlite3.open(file.absolute.path,mode:OpenMode.readOnly);
 try{
   db.execute('PRAGMA trusted_schema=OFF');
   final check=db.select('PRAGMA quick_check');
   if(check.length!=1||check.first.values.first!='ok')throw const FormatException('فشل فحص SQLite');
   final tables=db.select("SELECT name FROM sqlite_master WHERE type='table'").map((r)=>r['name'] as String).toSet();
   const known={'preferences','scan_binding','scan_anchor','draft_recovery','scientific_datasets'};
   if(!tables.contains('preferences'))throw const FormatException('ليست نسخة قاعدة الباحث: جدول التفضيلات مفقود');
   final rows=db.select('SELECT data FROM preferences WHERE id=1');
   if(rows.length!=1||rows.single['data'] is! String)throw const FormatException('بيانات الباحث غير موجودة');
   final value=jsonDecode(rows.single['data'] as String);
   if(value is! Map||value['projects'] is! List||value['saved'] is! List)throw const FormatException('بنية بيانات الباحث غير صالحة');
   final counts=<String,int>{};
   for(final key in ['projects','saved','favorites','recent','pageMarks','personalCollections','readingSessions','readingPrograms','searchRecipes']){
     final list=value[key];if(list!=null&&list is! List)throw FormatException('حقل غير صالح: $key');
     counts[key]=list is List?list.length:0;
   }
   for(final table in known.where((t)=>t!='preferences'&&tables.contains(t))){
     counts[table]=db.select('SELECT count(*) AS n FROM $table').single['n'] as int;
   }
   if(tables.contains('scientific_datasets')){
     final kinds=db.select('SELECT kind FROM scientific_datasets');
     if(kinds.length>studioDatasetKinds.length)throw const FormatException('عدد مراجع غير صالح');
     for(final row in kinds){final kind=row['kind'];if(kind is! String||!studioDatasetKinds.contains(kind))throw const FormatException('نوع مرجع غير معروف');studioReadDataset(db,kind);}
   }
   return (bytes:size,counts:Map.unmodifiable(counts),extraTables:List.unmodifiable(tables.difference(known).toList()..sort()));
 }finally{db.dispose();}
}
List<Map<String,Object?>> studioMergeReadingHistory(List<Map<String,Object?>> current,Object? incoming,Set<int> knownBooks){
 final imported=studioReadingHistory(incoming,knownBooks:knownBooks);
 final all=[...studioReadingHistory(current,knownBooks:knownBooks),...imported];
 all.sort((a,b)=>DateTime.parse(str(b['at'])).compareTo(DateTime.parse(str(a['at']))));
 return studioReadingHistory(all,knownBooks:knownBooks);
}
extension StudioProfileMaintenance on _LibraryScreenState{
 Future<void> inspectFullProfile()async{
   final picked=await fs.openFile(acceptedTypeGroups:const [fs.XTypeGroup(label:'SQLite backup',extensions:['db'])]);
   if(picked==null||!mounted)return;
   final path=picked.path;
   final future=Isolate.run(()=>studioInspectProfileSnapshot(path));
   await showDialog<void>(context:studioContext,builder:(dialog)=>FutureBuilder<StudioProfileInspection>(future:future,builder:(ctx,snap){
     final data=snap.data;
     final report=data==null?'':[
       'Shamela Studio — فحص نسخة الباحث (قراءة فقط)','الملف: ${picked.name}','الحجم: ${data.bytes} bytes',
       for(final e in data.counts.entries)'${e.key}: ${e.value}',
       if(data.extraTables.isNotEmpty)'جداول إضافية لم تُفحص دلاليًا: ${data.extraTables.join(', ')}',
       'نجح الفحص البنيوي فقط. لم تُستعد البيانات ولم تُستبدل قاعدة الباحث الحالية.'
     ].join('\n');
     return AlertDialog(title:const Text('فحص نسخة الباحث قبل الاستعادة'),content:SizedBox(width:660,height:420,child:snap.hasError?SelectableText('تعذر اعتماد بنية النسخة: ${snap.error}'):data==null?const Center(child:CircularProgressIndicator()):SingleChildScrollView(child:SelectableText(report))),actions:[
       TextButton(onPressed:data==null?null:()=>Clipboard.setData(ClipboardData(text:report)),child:const Text('نسخ التقرير')),
       FilledButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إغلاق')),
     ]);
   }));
 }
 Future<void> backupFullProfile()async{
   if(profile==null||!profileWritable){notice('التخزين الشخصي غير متاح');return;}
   String message='';bool busy=false;
   await showDialog<void>(context:studioContext,builder:(d)=>StatefulBuilder(builder:(ctx,change)=>AlertDialog(
     title:const Text('نسخة كاملة من بيانات المستخدم'),content:SizedBox(width:600,child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       const Text('تتضمن كل الجداول المحلية: المشروعات والفوائد والتفضيلات وسجل القراءة وروابط النسخ المصورة ونسخ استرداد المسودات والمراجع العلمية المستوردة. لا تتضمن الكتب ولا ملفات PDF نفسها.'),
       const SizedBox(height:10),const Text('النسخة غير مشفرة وقد تتضمن نصوصًا وملاحظات ومسارات ملفات شخصية؛ احفظها في مكان آمن. للاستعادة الكاملة يلزم إغلاق البرنامج أولًا.'),
       if(profilePath.isNotEmpty)Padding(padding:const EdgeInsets.only(top:10),child:SelectableText('ملف البيانات الحالي: $profilePath')),
       if(busy)const LinearProgressIndicator(),
       if(message.isNotEmpty)SelectableText(message),
     ])),actions:[
       TextButton(onPressed:busy?null:()=>Navigator.pop(d),child:const Text('إغلاق')),
       TextButton(onPressed:busy?null:()async{await Clipboard.setData(ClipboardData(text:profilePath));if(mounted)notice('نُسخ مسار قاعدة بيانات المستخدم');},child:const Text('نسخ مسار البيانات')),
       FilledButton.icon(onPressed:busy?null:()async{
         change(()=>busy=true);
         try{
           final location=await fs.getSaveLocation(suggestedName:'Shamela-profile-${DateTime.now().millisecondsSinceEpoch}.db',acceptedTypeGroups:const [fs.XTypeGroup(label:'SQLite database',extensions:['db'])]);
           if(location==null||!ctx.mounted||!mounted)return;
           writeProfile();
           final bytes=await studioCreateProfileSnapshot(profile!,location.path);
           final outputPath=location.path;
           final inspection=await Isolate.run(()=>studioInspectProfileSnapshot(outputPath));
           if(ctx.mounted)change(()=>message='تم إنشاء النسخة وفحص بنيتها ( $bytes بايت): $outputPath\nالمشروعات: ${inspection.counts['projects']} · الفوائد: ${inspection.counts['saved']}');
         }catch(ex){if(ctx.mounted)change(()=>message='تعذر إنشاء النسخة: $ex');}
         finally{if(ctx.mounted)change(()=>busy=false);}
       },icon:const Icon(Icons.save_alt),label:const Text('حفظ نسخة كاملة')),
     ],
   )));
 }
}


String arabicDigits(String v) {
  const a='٠١٢٣٤٥٦٧٨٩', p='۰۱۲۳۴۵۶۷۸۹';
  for(var i=0;i<10;i++){v=v.replaceAll(a[i],'$i').replaceAll(p[i],'$i');}
  return v.trim();
}
List<String> pdfFiles(Map<String,Object?> b){
  try{
    final data=jsonDecode(str(b['pdf_links']));
    if(data is Map&&data['files'] is List)return (data['files'] as List).whereType<String>().where((v)=>v.trim().isNotEmpty).toList();
  }catch(_){}
  return [];
}
extension ResearchTools on _LibraryScreenState {
  Future<void> jumpPrinted()async{
    if(pages.isEmpty||loading)return;
    final id=bookId, rows=List<Map<String,Object?>>.of(pages);
    String part=str(rows[pos]['part']), page=str(rows[pos]['page']);
    final target=await showDialog<int>(context:studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
      final matches=<int>[for(int i=0;i<rows.length;i++)if(page.trim().isNotEmpty&&arabicDigits(str(rows[i]['page']))==arabicDigits(page)&&(part.trim().isEmpty||arabicDigits(str(rows[i]['part']))==arabicDigits(part)))i];
      return AlertDialog(title:const Text('الانتقال إلى الصفحة المطبوعة'),content:SizedBox(width:540,height:370,child:Column(children:[
        const Text('اترك الجزء فارغًا للبحث في جميع الأجزاء. اختر الموضع عند تكرار رقم الصفحة.'),
        const SizedBox(height:12),
        Row(children:[Expanded(child:TextFormField(initialValue:part,decoration:const InputDecoration(labelText:'الجزء (اختياري)'),onChanged:(v)=>change(()=>part=v))),const SizedBox(width:12),Expanded(child:TextFormField(initialValue:page,autofocus:true,decoration:const InputDecoration(labelText:'رقم الصفحة'),onChanged:(v)=>change(()=>page=v)))]),
        const SizedBox(height:10),Text('${matches.length} موضع مطابق'),
        Expanded(child:ListView.builder(itemCount:matches.length,itemBuilder:(_,i){
          final ix=matches[i], r=rows[ix];
          return ListTile(title:Text('ج ${r['part']??'—'} • ص ${r['page']??'—'}'),subtitle:Text('ترتيب الصفحة: ${ix+1}'),onTap:()=>Navigator.pop(dialog,ix));
        })),
      ])),actions:[TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إلغاء'))]);
    })));
    if(mounted&&target!=null&&bookId==id)await loadPage(target);
  }
  Future<void> saveSelection()async{
    final b=selected,id=currentPageId,text=selectedQuote.trim();
    if(b==null||id==null||loading)return;
    if(text.isEmpty||!body.contains(text)){notice('حدد نصًا بالفأرة أولًا ثم اضغط زر حفظ النص المحدد.');return;}
    await saveCaptured(b,id,text,citation(b,pages[pos]),context);
  }
  Future<void> saveCaptured(Map<String,Object?> book,int pageId,String text,String ref,BuildContext parent)async{
    if(text.trim().isEmpty)return;
    final existing=saved.indexWhere((x)=>x['book']==book['book_id']&&x['pageId']==pageId&&x['text']==text);
    final previous=existing<0?null:saved[existing];
    String title=str(previous?['title']),note=str(previous?['note']);
    final chosen=membership(previous??<String,dynamic>{}).toSet();
    final ok=await showDialog<bool>(context:parent,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change)=>AlertDialog(
      title:const Text('حفظ اقتباس أو فائدة'),
      content:SizedBox(width:650,height:490,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text(ref,style:const TextStyle(fontWeight:FontWeight.w600)),const SizedBox(height:8),
        Expanded(child:SingleChildScrollView(child:SelectableText(text,style:TextStyle(fontFamily:readerFont,fontSize:21,height:1.7)))),
        const Divider(),
        TextFormField(initialValue:title,decoration:const InputDecoration(labelText:'عنوان الفائدة (اختياري)'),onChanged:(v)=>title=v),
        TextFormField(initialValue:note,maxLines:2,decoration:const InputDecoration(labelText:'ملاحظتك الشخصية'),onChanged:(v)=>note=v),
        if(projects.isNotEmpty)SizedBox(height:95,child:ListView(children:[for(final p in projects)CheckboxListTile(dense:true,title:Text(str(p['name'])),value:chosen.contains(p['id']),onChanged:(v)=>change((){if(v==true)chosen.add(str(p['id']));else chosen.remove(str(p['id']));}))])),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(dialog,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(dialog,true),child:const Text('حفظ'))],
    ))));
    if(ok!=true||!mounted)return;
    final item=<String,dynamic>{if(previous!=null)...previous,'book':book['book_id'],'pageId':pageId,'citation':ref,'text':text,'title':title.trim(),'note':note.trim(),'projects':chosen.toList()};
    setting((){if(existing>=0)saved[existing]=item;else saved.insert(0,item);});
    notice(profileError.isEmpty?'حُفظت الفائدة مع مصدرها':profileError);
  }
  Future<void> editSaved(Map<String,dynamic> item,BuildContext parent)async{
    String title=str(item['title']),note=str(item['note']);
    final ok=await showDialog<bool>(context:parent,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(title:const Text('تفاصيل الفائدة'),content:SizedBox(width:650,height:450,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Text(str(item['citation'])),const Divider(),Expanded(child:SingleChildScrollView(child:SelectableText(str(item['text']),style:TextStyle(fontSize:20,fontFamily:readerFont,height:1.7)))),
      TextFormField(initialValue:title,decoration:const InputDecoration(labelText:'العنوان'),onChanged:(v)=>title=v),
      TextFormField(initialValue:note,maxLines:3,decoration:const InputDecoration(labelText:'ملاحظتك'),onChanged:(v)=>note=v),
    ])),actions:[TextButton(onPressed:()=>Navigator.pop(dialog,false),child:const Text('إلغاء')),TextButton(onPressed:()=>Clipboard.setData(ClipboardData(text:'${item['text']}\n\n${item['citation']}')),child:const Text('نسخ النص والمصدر')),FilledButton(onPressed:()=>Navigator.pop(dialog,true),child:const Text('حفظ التعديل'))])));
    if(ok==true&&mounted)setting((){item['title']=title.trim();item['note']=note.trim();});
  }
  Future<void> previewHit(BuildContext parent,Map<String,Object?> book,int pageId,Map<String,Object?>? meta,String term,{String matchedField='body'})async{
    if(matchedField=='both'){
      final selected=await showDialog<String>(context:parent,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:SimpleDialog(title:const Text('اختر الحقل المطابق للمعاينة'),children:[
        SimpleDialogOption(onPressed:()=>Navigator.pop(dialog,'body'),child:const Text('المتن')),
        SimpleDialogOption(onPressed:()=>Navigator.pop(dialog,'foot'),child:const Text('الحواشي (foot)')),
      ])));
      if(selected==null||!parent.mounted)return;
      await previewHit(parent,book,pageId,meta,term,matchedField:selected);
      return;
    }
    final key='${book['book_id']}-$pageId';
    final Future<StudioDisplayPage> future=matchedField=='foot'
      ?readStoredFoot(key).then((text)=>(text:text,footOnly:true))
      :readDisplayPage(key);
    final ref=citation(book,meta);
    await showDialog<void>(context:parent,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:FutureBuilder<StudioDisplayPage>(future:future,builder:(ctx,snap){
      final text=snap.data?.text??'',footOnly=snap.data?.footOnly??false;
      return AlertDialog(title:Text(str(book['book_name'])),content:SizedBox(width:780,height:470,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text(ref),if(footOnly)Text(matchedField=='foot'?'معاينة حقل الحواشي المطابق للبحث — ليس متنًا موثقًا':studioFootLabel),const Divider(),
        Expanded(child:snap.hasError?SingleChildScrollView(child:SelectableText(str(snap.error))):!snap.hasData?const Center(child:CircularProgressIndicator()):SingleChildScrollView(child:SelectableText.rich(marked(text,term,TextStyle(fontSize:size,fontFamily:readerFont,fontFamilyFallback:studioArabicFallbacks,height:spacing))))),
      ])),actions:[TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('العودة للنتائج')),TextButton(onPressed:text.isEmpty?null:()=>Clipboard.setData(ClipboardData(text:'${footOnly?studioFootLabel+'\n':''}$text\n\n$ref')),child:const Text('نسخ الصفحة مع المصدر')),FilledButton(onPressed:text.isEmpty||footOnly?null:()=>saveCaptured(book,pageId,text,ref,ctx),child:const Text('حفظ الصفحة'))]);
    })));
  }
  Future<void> detailedBook(Map<String,Object?> book)async{
    final id=book['book_id'],cats=categories.where((c)=>c['category_id']==book['book_category']);
    final group=book['group_id'];
    final related=group==null||group==0?<Map<String,Object?>>[]:books.where((b)=>b['group_id']==group&&b['book_id']!=id).toList();
    final pdf=pdfFiles(book), authors=<String>[];
    try{final db=sqlite3.open(path(r'database\master.db'),mode:OpenMode.readOnly);
      try{for(final row in db.select('SELECT DISTINCT a.author_name FROM author a JOIN author_book ab ON a.author_id=ab.author_id WHERE ab.book_id=?',[id])){authors.add(str(row['author_name']));}}finally{db.dispose();}
    }catch(_){}
    await showDialog<void>(context:studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(title:Text(str(book['book_name'])),content:SizedBox(width:660,height:450,child:ListView(children:[
      if(coverIds.contains(id))Center(child:InkWell(onTap:()=>showCover(book,parent:dialog),child:SizedBox(width:135,height:190,child:coverArt(book)))),
      SelectableText('المؤلف الرئيسي: ${book['author_name']??'غير محدد'}\nالوفاة: ${book['death_text']??'غير محددة'}\nالقسم: ${cats.isEmpty?'غير محدد':cats.first['category_name']}\nمعرف الكتاب: $id\n${authors.isEmpty?'':'المؤلفون المرتبطون: ${authors.join('، ')}'}'),
      const Divider(),Text('المصورات المسجلة: ${pdf.length}',style:const TextStyle(fontWeight:FontWeight.bold)),
      if(pdf.isEmpty)const Text('لا توجد ملفات PDF مسجلة في هذا السجل (قد يوجد غلاف فقط).'),
      for(final file in pdf)SelectableText(file),
      if(pdf.isNotEmpty)const Text('هذه مسارات مسجلة في الفهرس، وليست روابط تنزيل مؤكدة.'),
      OutlinedButton.icon(onPressed:()=>showScannedBook(book,parent:dialog),icon:const Icon(Icons.picture_as_pdf_outlined),label:const Text('اختيار مصورة محلية وعرضها بجانب النص')),
      if(related.isNotEmpty)...[const Divider(),const Text('كتب ضمن المجموعة نفسها في الفهرس',style:TextStyle(fontWeight:FontWeight.bold)),for(final b in related)ListTile(title:Text(str(b['book_name'])),subtitle:Text(str(b['author_name'])),onTap:(){Navigator.pop(dialog);openBook(b);})],
    ])),actions:[TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إغلاق'))])));
  }
  Future<void> backupResearch()async{
    final dir=Platform.environment['USERPROFILE']??Directory.systemTemp.path;
    final stamp=DateTime.now().millisecondsSinceEpoch;
    String filename='$dir\\Shamela-backup-$stamp.json',message='';bool busy=false;
    await showDialog<void>(context:studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change)=>AlertDialog(title:const Text('نسخة احتياطية لبيانات الباحث'),content:SizedBox(width:580,child:Column(mainAxisSize:MainAxisSize.min,children:[
      const Text('تحتوي النسخة على المحفوظات والمشروعات والمفضلات وسجل القراءة ومواضع القراءة ومجموعات الكتب والإعدادات. لا تشمل قاعدة الكتب أو روابط المصورات؛ استخدم النسخة الكاملة لحفظ كل الجداول. يمكن استيرادها ودمجها من الصفحة الرئيسية دون حذف المحفوظات الحالية.'),
      TextFormField(initialValue:filename,enabled:!busy,decoration:const InputDecoration(labelText:'مسار النسخة الاحتياطية'),onChanged:(v)=>filename=v),
      if(message.isNotEmpty)SelectableText(message),
    ])),actions:[TextButton(onPressed:busy?null:()=>Navigator.pop(dialog),child:const Text('إغلاق')),FilledButton(onPressed:busy?null:()async{
      change((){busy=true;message='';});
      try{final f=File(filename.trim());if(!f.path.toLowerCase().endsWith('.json'))throw Exception('امتداد الملف يجب أن يكون JSON');
        final payload=const JsonEncoder.withIndent('  ').convert({'format':'shamela-modern-research','version':1,'createdAt':DateTime.now().toIso8601String(),'saved':saved,'projects':projects,'favorites':favorites.toList(),'pageRefs':pageRefs.map((k,v)=>MapEntry('$k',v)),'recent':recent,'searchHistory':searchHistory,'searchRecipes':searchRecipes.map((r)=>r.toJson()).toList(),'readingTrail':readingTrail,'pageMarks':pageMarks,'personalCollections':personalCollections.map((x)=>x.toJson()).toList(),'homeSections':homeSections.toList(),'readingSessions':readingSessions.map((s)=>s.toJson()).toList(),'readingPrograms':readingPrograms.map((p)=>p.toJson()).toList(),'settings':{'night':night,'tone':tone,'fontSize':size,'font':readerFont,'spacing':spacing,'studio':studioPreferences}});
        await f.create(exclusive:true);await f.writeAsString(payload,flush:true);if(ctx.mounted)change(()=>message='تم حفظ النسخة: ${f.path}');
      }catch(e){if(ctx.mounted)change(()=>message='تعذر الحفظ: $e');}finally{if(ctx.mounted)change(()=>busy=false);}
    },child:const Text('حفظ النسخة'))]))));
  }
  Future<void> showVisualLibrary()async{
    String q='',sort='title';final selectedCategories=<int>{};
    bool onlyPdf=false,onlyCover=false,onlyFavorites=false,asList=false;
    double coverSize=190;
    int? selectedId;
    final pdfIds=books.where((b)=>pdfFiles(b).isNotEmpty).map((b)=>b['book_id']).toSet();
    final options=<StudioCategory>[...studioOptions,(id:_LibraryScreenState.lecturesId,label:'المحاضرات المفرغة والدروس',count:lectureCount)];
    await showDialog<void>(context:studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
      final rows=studioShelfRows(books,query:q,sort:sort,categories:selectedCategories,hasPdf:pdfIds,hasCover:coverIds,favorites:favorites,onlyPdf:onlyPdf,onlyCover:onlyCover,onlyFavorites:onlyFavorites);
      final chosen=studioFirst(rows.where((b)=>b['book_id']==selectedId))??studioFirst(rows);
      final coverCount=rows.where((b)=>coverIds.contains(b['book_id'])).length;
      void open(Map<String,Object?> book){Navigator.pop(dialog);openBook(book);}
      return Dialog.fullscreen(child:Scaffold(backgroundColor:canvas,appBar:AppBar(
        title:const Text('مكتبة الأغلفة',style:TextStyle(fontWeight:FontWeight.w700)),leading:IconButton(tooltip:'إغلاق الرفوف',icon:const Icon(Icons.close),onPressed:()=>Navigator.pop(dialog)),
        actions:[Padding(padding:const EdgeInsetsDirectional.only(end:16),child:Text('SHAMELA STUDIO',style:TextStyle(color:muted,fontSize:11,letterSpacing:1.5)))],
      ),body:Padding(padding:const EdgeInsets.fromLTRB(18,10,18,18),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Container(padding:const EdgeInsets.all(18),decoration:BoxDecoration(gradient:LinearGradient(colors:night?[const Color(0xff253a35),const Color(0xff252b33)]:[const Color(0xffe5ece1),const Color(0xfff2e8d6)]),border:Border.all(color:line),borderRadius:BorderRadius.circular(12)),child:Row(children:[
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('الرفوف / تصفح بصري',style:TextStyle(color:accent,fontSize:12,fontWeight:FontWeight.w700)),
            const SizedBox(height:4),Text('مكتبتك، كتابًا بعد كتاب.',style:TextStyle(fontFamily:'Traditional Arabic',fontSize:31,fontWeight:FontWeight.bold,color:ink,height:1.2)),
            Text('${studioNumber(rows.length)} سجلًا معروضًا · ${studioNumber(coverCount)} غلافًا أصليًا محليًا',style:TextStyle(color:muted,fontSize:12)),
          ])),Icon(Icons.auto_stories_outlined,color:accent,size:38),
        ])),
        const SizedBox(height:12),
        Wrap(spacing:8,runSpacing:8,crossAxisAlignment:WrapCrossAlignment.center,children:[
          SizedBox(width:285,child:TextField(decoration:const InputDecoration(hintText:'عنوان الكتاب أو المؤلف...',prefixIcon:Icon(Icons.search,size:19)),onChanged:(v)=>change(()=>q=v))),
          StudioCategoryMenu(label:selectedCategories.isEmpty?'جميع الأقسام':'${selectedCategories.length} أقسام',options:options,initial:selectedCategories,onApply:(v){if(ctx.mounted)change((){selectedCategories..clear()..addAll(v);selectedId=null;});}),
          PopupMenuButton<String>(tooltip:'ترتيب الرفوف',initialValue:sort,onSelected:(v)=>change(()=>sort=v),itemBuilder:(_)=>const [
            PopupMenuItem(value:'title',child:Text('اسم الكتاب')),PopupMenuItem(value:'author',child:Text('اسم المؤلف')),PopupMenuItem(value:'match',child:Text('قوة التطابق')),
          ],child:Container(padding:const EdgeInsets.all(11),decoration:BoxDecoration(border:Border.all(color:line),borderRadius:BorderRadius.circular(8)),child:Row(mainAxisSize:MainAxisSize.min,children:[const Icon(Icons.sort,size:18),const SizedBox(width:6),Text(sort=='author'?'المؤلف':sort=='match'?'التطابق':'العنوان')]))),
          FilterChip(label:const Text('أغلفة أصلية'),selected:onlyCover,onSelected:(v)=>change(()=>onlyCover=v)),
          FilterChip(label:const Text('مفضلة'),selected:onlyFavorites,onSelected:(v)=>change(()=>onlyFavorites=v)),
          FilterChip(label:const Text('مصورة مسجلة'),selected:onlyPdf,onSelected:(v)=>change(()=>onlyPdf=v)),
          IconButton(tooltip:'مسح خيارات التصفية',onPressed:()=>change((){selectedCategories.clear();onlyPdf=false;onlyCover=false;onlyFavorites=false;selectedId=null;}),icon:const Icon(Icons.filter_alt_off_outlined)),
          SegmentedButton<bool>(segments:const [ButtonSegment(value:false,icon:Icon(Icons.grid_view_rounded),tooltip:'عرض الأغلفة'),ButtonSegment(value:true,icon:Icon(Icons.view_list_outlined),tooltip:'عرض قائمة')],selected:{asList},showSelectedIcon:false,onSelectionChanged:(v)=>change(()=>asList=v.first)),
          if(!asList)SizedBox(width:125,child:Slider(value:coverSize,min:150,max:250,divisions:5,label:'حجم الغلاف',onChanged:(v)=>change(()=>coverSize=v))),
        ]),
        if(coverDatabase==null)Padding(padding:const EdgeInsets.only(top:6),child:Text('$coverStatus — تعرض أغلفة تعريفية.',style:TextStyle(color:muted,fontSize:12))),
        const SizedBox(height:10),
        Expanded(child:LayoutBuilder(builder:(context,bounds){
          final wide=bounds.maxWidth>=1040;
          final results=rows.isEmpty?Center(child:Column(mainAxisSize:MainAxisSize.min,children:[Icon(Icons.search_off,size:42,color:muted),const SizedBox(height:10),Text('لا توجد كتب مطابقة',style:TextStyle(color:muted))])):asList?ListView.separated(itemCount:rows.length,separatorBuilder:(_,__)=>Divider(color:line,height:1),itemBuilder:(_,i){
            final book=rows[i],id=book['book_id'] as int;
            return Material(color:chosen?['book_id']==id&&wide?active:surface,child:ListTile(
              leading:SizedBox(width:34,height:48,child:coverArt(book,compact:true)),title:Text(str(book['book_name']),maxLines:2,overflow:TextOverflow.ellipsis),subtitle:Text(str(book['author_name'])),
              trailing:IconButton(tooltip:'فتح الكتاب',onPressed:()=>open(book),icon:const Icon(Icons.arrow_back)),onTap:(){if(wide){change(()=>selectedId=id);}else{open(book);}},
            ));
          }):GridView.builder(
            gridDelegate:SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent:coverSize,mainAxisExtent:coverSize+94,crossAxisSpacing:12,mainAxisSpacing:12),
            itemCount:rows.length,itemBuilder:(_,i){
              final book=rows[i],id=book['book_id'] as int,isChosen=wide&&chosen?['book_id']==id;
              return Material(color:surface,borderRadius:BorderRadius.circular(10),child:InkWell(borderRadius:BorderRadius.circular(10),onTap:(){if(wide){change(()=>selectedId=id);}else{open(book);}},onDoubleTap:wide?()=>open(book):null,child:AnimatedContainer(
                duration:studioDuration(160),decoration:BoxDecoration(border:Border.all(color:isChosen?accent:line,width:isChosen?1.7:1),borderRadius:BorderRadius.circular(10)),padding:const EdgeInsets.all(9),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                  Expanded(child:Container(padding:const EdgeInsets.all(10),decoration:BoxDecoration(gradient:LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,colors:[canvas,active]),borderRadius:BorderRadius.circular(7)),child:coverArt(book))),
                  const SizedBox(height:8),Text(str(book['book_name']),maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(fontSize:13,fontWeight:FontWeight.w700,color:ink)),
                  Text(str(book['author_name']),maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:muted,fontSize:11)),
                  Row(children:[
                    Expanded(child:Text(coverIds.contains(id)?'غلاف أصلي':'غلاف تعريفي',maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:muted,fontSize:10))),
                    IconButton(tooltip:favorites.contains(id)?'إزالة من المفضلة':'إضافة إلى المفضلة',visualDensity:VisualDensity.compact,icon:Icon(favorites.contains(id)?Icons.star:Icons.star_border,size:17,color:favorites.contains(id)?accent:muted),onPressed:(){studioFavorite(book);change((){});}),
                    if(!wide)IconButton(tooltip:'معاينة الغلاف',visualDensity:VisualDensity.compact,icon:const Icon(Icons.visibility_outlined,size:16),onPressed:coverIds.contains(id)?()=>showCover(book,parent:ctx):null),
                  ]),
                ]),
              )));
            });
          final panel=Container(decoration:BoxDecoration(color:surface,border:Border.all(color:line),borderRadius:BorderRadius.circular(10)),clipBehavior:Clip.antiAlias,child:results);
          if(!wide)return panel;
          return Row(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Expanded(child:panel),const SizedBox(width:12),
            SizedBox(width:310,child:Container(decoration:BoxDecoration(color:surface,border:Border.all(color:line),borderRadius:BorderRadius.circular(10)),child:AnimatedSwitcher(duration:studioDuration(180),child:chosen==null?const Center(key:ValueKey('empty'),child:Text('اختر كتابًا')):SingleChildScrollView(key:ValueKey(chosen['book_id']),padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
              Text('بطاقة المصدر',style:TextStyle(color:accent,fontWeight:FontWeight.w700,fontSize:12)),const SizedBox(height:12),
              Center(child:InkWell(onTap:coverIds.contains(chosen['book_id'])?()=>showCover(chosen,parent:ctx):null,child:SizedBox(width:145,height:202,child:coverArt(chosen)))),
              const SizedBox(height:14),Text(str(chosen['book_name']),style:TextStyle(color:ink,fontSize:21,fontWeight:FontWeight.w700,height:1.4)),
              const SizedBox(height:5),Text(str(chosen['author_name']),style:TextStyle(color:muted)),
              const Divider(height:26),Text(studioCategoryOf(chosen),style:TextStyle(color:accent,fontSize:13)),
              const SizedBox(height:5),Text('معرف الكتاب: ${chosen['book_id']}',style:TextStyle(color:muted,fontSize:12)),
              Text('${pdfFiles(chosen).length} ملف مصور مسجل',style:TextStyle(color:muted,fontSize:12)),
              const SizedBox(height:16),FilledButton.icon(onPressed:()=>open(chosen),icon:const Icon(Icons.menu_book_outlined),label:const Text('فتح القارئ')),
              const SizedBox(height:6),OutlinedButton.icon(onPressed:(){studioFavorite(chosen);change((){});},icon:Icon(favorites.contains(chosen['book_id'])?Icons.star:Icons.star_border),label:Text(favorites.contains(chosen['book_id'])?'إزالة من المفضلة':'حفظ في المفضلة')),
              const SizedBox(height:6),OutlinedButton.icon(onPressed:(){Navigator.pop(dialog);detailedBook(chosen);},icon:const Icon(Icons.info_outline),label:const Text('بيانات الكتاب الكاملة')),
              const SizedBox(height:6),OutlinedButton.icon(onPressed:(){Navigator.pop(dialog);textSearch(initialBooks:{chosen['book_id'] as int});},icon:const Icon(Icons.search),label:const Text('بحث داخل الكتاب')),
            ]))))),
          ]);
        })),
      ]))));
    })));
  }

}

// Native DOCX, a minimal Open XML package using only SDK primitives.
String xmlText(Object? v)=>const HtmlEscape().convert(str(v).replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'),''));
String docParagraph(String text,{bool heading=false}){
  return text.replaceAll('\r\n','\n').replaceAll('\r','\n').split('\n').map((line)=>'<w:p><w:pPr><w:bidi/><w:spacing w:after="100"/><w:jc w:val="right"/></w:pPr><w:r><w:rPr><w:rFonts w:ascii="Arial" w:hAnsi="Arial" w:cs="Arial"/>${heading?'<w:b/><w:bCs/>':''}<w:sz w:val="${heading?32:26}"/><w:szCs w:val="${heading?32:26}"/><w:rtl/></w:rPr><w:t xml:space="preserve">${xmlText(line)}</w:t></w:r></w:p>').join();
}
Uint8List projectDocx(Map<String,dynamic> project,List<Map<String,dynamic>> items){
  final xml=StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>');
  xml.write(docParagraph(str(project['name']),heading:true));xml.write(docParagraph(str(project['description'])));
  for(int i=0;i<items.length;i++){
    final item=items[i];xml.write(docParagraph('${i+1}. ${str(item['title']).isEmpty?item['citation']:item['title']}',heading:true));
    if(str(item['title']).isNotEmpty)xml.write(docParagraph(str(item['citation'])));
    xml.write(docParagraph(str(item['text'])));if(str(item['note']).isNotEmpty)xml.write(docParagraph('ملاحظة الباحث: ${item['note']}'));
  }
  xml.write('<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440" w:header="720" w:footer="720" w:gutter="0"/></w:sectPr></w:body></w:document>');
  return zipStored({
    '[Content_Types].xml':'<?xml version="1.0" encoding="UTF-8"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>',
    '_rels/.rels':'<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>',
    'word/document.xml':xml.toString(),
  });
}
int zipCrc(List<int> bytes){
  var crc=0xffffffff;
  for(final b in bytes){crc^=b;for(int i=0;i<8;i++){crc=(crc&1)==1?(crc>>>1)^0xedb88320:crc>>>1;}}
  return (crc^0xffffffff)&0xffffffff;
}
Uint8List zipStored(Map<String,String> entries){
  final out=BytesBuilder(copy:false),central=BytesBuilder(copy:false);
  void u16(BytesBuilder dest,int v){final d=ByteData(2)..setUint16(0,v,Endian.little);dest.add(d.buffer.asUint8List());}
  void u32(BytesBuilder dest,int v){final d=ByteData(4)..setUint32(0,v,Endian.little);dest.add(d.buffer.asUint8List());}
  for(final e in entries.entries){
    final name=utf8.encode(e.key),data=utf8.encode(e.value),crc=zipCrc(data),offset=out.length;
    u32(out,0x04034b50);for(final n in [20,0x800,0,0,33]){u16(out,n);}u32(out,crc);u32(out,data.length);u32(out,data.length);u16(out,name.length);u16(out,0);out.add(name);out.add(data);
    u32(central,0x02014b50);for(final n in [20,20,0x800,0,0,33]){u16(central,n);}u32(central,crc);u32(central,data.length);u32(central,data.length);for(final n in [name.length,0,0,0,0]){u16(central,n);}u32(central,0);u32(central,offset);central.add(name);
  }
  final offset=out.length,size=central.length;out.add(central.takeBytes());u32(out,0x06054b50);for(final n in [0,0,entries.length,entries.length]){u16(out,n);}u32(out,size);u32(out,offset);u16(out,0);return out.takeBytes();
}


// The original cover table is accessed directly, never copied or modified.
extension OriginalCovers on _LibraryScreenState {
  void initCovers(){
    Database? db;
    try{
      final file=File(path(r'database\cover.db'));
      if(!file.existsSync()){coverStatus='قاعدة الأغلفة غير موجودة';return;}
      db=sqlite3.open(file.path,mode:OpenMode.readOnly);
      final ids=db.select('SELECT id FROM cover WHERE length(cover)>0');
      coverIds.addAll(ids.map((row)=>row['id']).whereType<int>().where(byId.containsKey));
      coverDatabase=db;
      coverStatus='${coverIds.length} غلاف أصلي في المكتبة';
    }catch(e){
      db?.dispose();coverDatabase=null;coverIds.clear();coverStatus='تعذر فتح قاعدة الأغلفة؛ القراءة متاحة دونها';
    }
  }
  Uint8List? coverBytes(int id){
    final cached=coverCache.get(id);
    if(cached!=null)return cached;
    if(!coverIds.contains(id)||coverDatabase==null)return null;
    try{
      final rows=coverDatabase!.select('SELECT cover FROM cover WHERE id=?',[id]);
      if(rows.isEmpty)return null;
      final raw=rows.first['cover'];
      if(raw is! Uint8List||raw.isEmpty||raw.length>8*1024*1024)return null;
      final copy=Uint8List.fromList(raw);
      coverCache.put(id,copy);
      return copy;
    }catch(_){return null;}
  }
  Widget coverPlaceholder(Map<String,Object?> book,{bool compact=false}){
    const colors=[Color(0xff254c40),Color(0xff564936),Color(0xff34495c),Color(0xff633d42)];
    final id=book['book_id'] as int;
    return Container(decoration:BoxDecoration(color:colors[id%colors.length],borderRadius:BorderRadius.circular(5),border:Border.all(color:const Color(0xffcdb990))),padding:EdgeInsets.all(compact?2:10),child:compact
      ?const Center(child:Icon(Icons.menu_book_outlined,color:Color(0xffe8d7a9),size:18))
      :LayoutBuilder(builder:(context,box){
        const icon=Icon(Icons.auto_stories_outlined,color:Color(0xffdfcda1));
        if(!box.hasBoundedWidth||!box.hasBoundedHeight||box.maxWidth<28||box.maxHeight<54){
          return const Center(child:FittedBox(fit:BoxFit.scaleDown,child:icon));
        }
        final words=str(book['book_name']).trim().split(RegExp(r'\s+')).where((w)=>w.isNotEmpty).toList();
        final direction=Directionality.of(context),scaler=MediaQuery.textScalerOf(context);
        final base=DefaultTextStyle.of(context).style;
        String? label;
        TextStyle? style;
        // Prefer the entire title. If it cannot fit legibly, shorten only
        // at word boundaries; the complete title remains below the cover.
        for(final abbreviated in [false,true]){
          for(final size in [14.0,12.0,10.0]){
            final candidateStyle=base.merge(TextStyle(color:Colors.white,fontSize:size,fontWeight:FontWeight.w600,height:1.2));
            final painter=TextPainter(textDirection:direction,textScaler:scaler,textAlign:TextAlign.center,maxLines:4);
            bool fits(String value){
              painter.text=TextSpan(text:value,style:candidateStyle);
              painter.layout(maxWidth:box.maxWidth);
              if(painter.didExceedMaxLines||painter.height>box.maxHeight-32)return false;
              for(final word in value.split(' ')){
                painter.text=TextSpan(text:word,style:candidateStyle);
                painter.layout();
                if(painter.width>box.maxWidth)return false;
              }
              return true;
            }
            if(!abbreviated){
              final value=words.join(' ');
              if(value.isNotEmpty&&fits(value)){label=value;style=candidateStyle;}
            }else{
              for(var n=1;n<words.length&&n<=8;n++){
                final value='${words.take(n).join(' ')}…';
                if(!fits(value))break;
                label=value;style=candidateStyle;
              }
            }
            painter.dispose();
            if(label!=null)break;
          }
          if(label!=null)break;
        }
        if(label==null)return const Center(child:icon);
        return Column(mainAxisAlignment:MainAxisAlignment.center,children:[
          icon,const SizedBox(height:8),
          Text(label,textAlign:TextAlign.center,style:style,softWrap:true),
        ]);
      }));
  }
  Widget coverArt(Map<String,Object?> book,{bool compact=false}){
    final bytes=coverBytes(book['book_id'] as int);
    if(bytes==null)return coverPlaceholder(book,compact:compact);
    return ClipRRect(borderRadius:BorderRadius.circular(4),child:Image.memory(bytes,fit:BoxFit.contain,cacheWidth:compact?100:320,filterQuality:FilterQuality.medium,errorBuilder:(_,__,___)=>coverPlaceholder(book,compact:compact)));
  }
  Future<void> showCover(Map<String,Object?> book,{BuildContext? parent})async{
    final bytes=coverBytes(book['book_id'] as int);
    if(bytes==null){notice('لا يتوفر غلاف محلي لهذا الكتاب');return;}
    await showDialog<void>(context:parent??studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(
      title:Text(str(book['book_name'])),
      content:SizedBox(width:490,height:490,child:InteractiveViewer(minScale:1,maxScale:4,child:Image.memory(bytes,fit:BoxFit.contain,errorBuilder:(_,__,___)=>const Center(child:Text('تعذر عرض الغلاف'))))),
      actions:[TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إغلاق'))],
    )));
  }
}
