part of 'main.dart';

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
  Future<void> previewHit(BuildContext parent,Map<String,Object?> book,int pageId,Map<String,Object?>? meta,String term)async{
    final future=readPageText('${book['book_id']}-$pageId'),ref=citation(book,meta);
    await showDialog<void>(context:parent,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:FutureBuilder<String>(future:future,builder:(ctx,snap){
      final text=snap.data??'';
      return AlertDialog(title:Text(str(book['book_name'])),content:SizedBox(width:780,height:470,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text(ref),const Divider(),
        Expanded(child:snap.hasError?SingleChildScrollView(child:SelectableText(str(snap.error))):!snap.hasData?const Center(child:CircularProgressIndicator()):SingleChildScrollView(child:SelectableText.rich(marked(text,term,TextStyle(fontSize:size,fontFamily:readerFont,height:spacing))))),
      ])),actions:[TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('العودة للنتائج')),TextButton(onPressed:text.isEmpty?null:()=>Clipboard.setData(ClipboardData(text:'$text\n\n$ref')),child:const Text('نسخ الصفحة مع المصدر')),FilledButton(onPressed:text.isEmpty?null:()=>saveCaptured(book,pageId,text,ref,ctx),child:const Text('حفظ الصفحة'))]);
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
      const Text('تحتوي النسخة على المحفوظات والمشروعات والمفضلات ومواضع القراءة والإعدادات. لا تشمل قاعدة الكتب. يمكن استيرادها ودمجها من الصفحة الرئيسية دون حذف المحفوظات الحالية.'),
      TextFormField(initialValue:filename,enabled:!busy,decoration:const InputDecoration(labelText:'مسار النسخة الاحتياطية'),onChanged:(v)=>filename=v),
      if(message.isNotEmpty)SelectableText(message),
    ])),actions:[TextButton(onPressed:busy?null:()=>Navigator.pop(dialog),child:const Text('إغلاق')),FilledButton(onPressed:busy?null:()async{
      change((){busy=true;message='';});
      try{final f=File(filename.trim());if(!f.path.toLowerCase().endsWith('.json'))throw Exception('امتداد الملف يجب أن يكون JSON');
        final payload=const JsonEncoder.withIndent('  ').convert({'format':'shamela-modern-research','version':1,'createdAt':DateTime.now().toIso8601String(),'saved':saved,'projects':projects,'favorites':favorites.toList(),'pageRefs':pageRefs.map((k,v)=>MapEntry('$k',v)),'recent':recent,'searchHistory':searchHistory,'settings':{'night':night,'tone':tone,'fontSize':size,'font':readerFont,'spacing':spacing}});
        await f.create(exclusive:true);await f.writeAsString(payload,flush:true);if(ctx.mounted)change(()=>message='تم حفظ النسخة: ${f.path}');
      }catch(e){if(ctx.mounted)change(()=>message='تعذر الحفظ: $e');}finally{if(ctx.mounted)change(()=>busy=false);}
    },child:const Text('حفظ النسخة'))]))));
  }
  Future<void> showVisualLibrary()async{
    String q='';int? cat;bool onlyPdf=false,onlyCover=false,onlyFavorites=false;
    final pdfIds=books.where((b)=>pdfFiles(b).isNotEmpty).map((b)=>b['book_id']).toSet();
    await showDialog<void>(context:studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
      final rows=books.where((b)=>inCategory(b,cat)&&(!onlyPdf||pdfIds.contains(b['book_id']))&&(!onlyCover||coverIds.contains(b['book_id']))&&(!onlyFavorites||favorites.contains(b['book_id']))&&norm('${b['book_name']} ${b['author_name']}').contains(norm(q))).toList();
      return Dialog.fullscreen(child:Scaffold(appBar:AppBar(title:const Text('رفوف الكتب'),leading:IconButton(tooltip:'إغلاق',icon:const Icon(Icons.close),onPressed:()=>Navigator.pop(dialog))),body:Padding(padding:const EdgeInsets.all(20),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Wrap(spacing:12,runSpacing:8,crossAxisAlignment:WrapCrossAlignment.center,children:[
          SizedBox(width:300,child:TextField(decoration:const InputDecoration(hintText:'ابحث عن كتاب أو مؤلف',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>q=v))),
          SizedBox(width:220,child:DropdownButton<int?>(value:cat,isExpanded:true,items:[const DropdownMenuItem<int?>(value:null,child:Text('جميع الأقسام')),const DropdownMenuItem<int?>(value:_LibraryScreenState.lecturesId,child:Text('المحاضرات المفرغة')), ...categories.map((c)=>DropdownMenuItem<int?>(value:c['category_id'] as int,child:Text(str(c['category_name']),overflow:TextOverflow.ellipsis)))],onChanged:(v)=>change(()=>cat=v))),
          FilterChip(label:const Text('مصورة مسجلة'),selected:onlyPdf,onSelected:(v)=>change(()=>onlyPdf=v)),
          FilterChip(label:const Text('غلاف أصلي محلي'),selected:onlyCover,onSelected:(v)=>change(()=>onlyCover=v)),
          FilterChip(label:const Text('المفضلة'),selected:onlyFavorites,onSelected:(v)=>change(()=>onlyFavorites=v)),
        ]),
        Padding(padding:const EdgeInsets.symmetric(vertical:12),child:Text('${rows.length} سجل • ${rows.where((b)=>coverIds.contains(b['book_id'])).length} غلاف أصلي متاح في النطاق • $coverStatus')),
        if(coverDatabase==null)const Text('تظهر الأغلفة التعريفية عند غياب قاعدة الأغلفة. أعد تشغيل التطبيق بعد تنزيل الأغلفة في الشاملة الرسمية.'),
        Expanded(child:GridView.builder(gridDelegate:const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent:205,mainAxisExtent:300,crossAxisSpacing:12,mainAxisSpacing:12),itemCount:rows.length,itemBuilder:(_,i){
          final b=rows[i],id=rows[i]['book_id'] as int;
          return Card(clipBehavior:Clip.antiAlias,child:InkWell(onTap:(){Navigator.pop(dialog);openBook(b);},child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Expanded(child:Padding(padding:const EdgeInsets.fromLTRB(12,12,12,4),child:coverArt(b))),
            Padding(padding:const EdgeInsets.symmetric(horizontal:10),child:Text(str(b['book_name']),maxLines:2,overflow:TextOverflow.ellipsis,textAlign:TextAlign.center,style:const TextStyle(fontSize:13,fontWeight:FontWeight.w600))),
            Padding(padding:const EdgeInsets.symmetric(horizontal:8),child:Row(mainAxisAlignment:MainAxisAlignment.center,children:[
              Expanded(child:Text(coverIds.contains(id)?'غلاف محلي':'غلاف تعريفي',maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:11))),
              IconButton(tooltip:'معاينة الغلاف',visualDensity:VisualDensity.compact,icon:const Icon(Icons.visibility_outlined,size:17),onPressed:coverIds.contains(id)?()=>showCover(b,parent:ctx):null),
            ])),
            Padding(padding:const EdgeInsets.fromLTRB(10,0,10,10),child:Text(str(b['author_name']),maxLines:2,overflow:TextOverflow.ellipsis,textAlign:TextAlign.center)),
          ])));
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
    final cached=coverCache.remove(id);
    if(cached!=null){coverCache[id]=cached;return cached;}
    if(!coverIds.contains(id)||coverDatabase==null)return null;
    try{
      final rows=coverDatabase!.select('SELECT cover FROM cover WHERE id=?',[id]);
      if(rows.isEmpty)return null;
      final raw=rows.first['cover'];
      if(raw is! Uint8List||raw.isEmpty||raw.length>8*1024*1024)return null;
      final copy=Uint8List.fromList(raw);
      coverCache[id]=copy;
      if(coverCache.length>80)coverCache.remove(coverCache.keys.first);
      return copy;
    }catch(_){return null;}
  }
  Widget coverPlaceholder(Map<String,Object?> book,{bool compact=false}){
    const colors=[Color(0xff254c40),Color(0xff564936),Color(0xff34495c),Color(0xff633d42)];
    final id=book['book_id'] as int;
    return Container(decoration:BoxDecoration(color:colors[id%colors.length],borderRadius:BorderRadius.circular(5),border:Border.all(color:const Color(0xffcdb990))),padding:EdgeInsets.all(compact?2:10),child:compact
      ?const Center(child:Icon(Icons.menu_book_outlined,color:Color(0xffe8d7a9),size:18))
      :Column(mainAxisAlignment:MainAxisAlignment.center,children:[
        const Icon(Icons.auto_stories_outlined,color:Color(0xffdfcda1)),
        const SizedBox(height:8),
        Flexible(child:Text(str(book['book_name']),maxLines:4,overflow:TextOverflow.ellipsis,textAlign:TextAlign.center,style:const TextStyle(color:Colors.white,fontSize:14,fontWeight:FontWeight.w600))),
      ]));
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
