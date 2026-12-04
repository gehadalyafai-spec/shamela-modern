part of 'main.dart';

// A draft is stored inside the project JSON, so the existing backup includes it.
bool validDraft(Object? data){
  if(data==null)return true;
  if(data is! List||data.length>10000)return false;
  return data.every((x)=>x is Map&&['heading','text','quote'].contains(x['kind'])&&x['text'] is String&&str(x['text']).trim().isNotEmpty&&(x['kind']!='quote'||(x['citation'] is String&&str(x['citation']).trim().isNotEmpty)));
}
List<Map<String,dynamic>> draftBlocks(Map<String,dynamic> project){
  final value=project['draft'];
  if(!validDraft(value))throw const FormatException('بنية المسودة غير صالحة');
  return (value as List? ?? []).map((x)=>Map<String,dynamic>.from(x as Map)).toList();
}
List<String> manuscriptReferences(List<Map<String,dynamic>> blocks){
  return blocks.where((b)=>b['kind']=='quote').map((b)=>str(b['citation']).trim()).where((s)=>s.isNotEmpty).toSet().toList();
}
String manuscriptPlain(Map<String,dynamic> project,List<Map<String,dynamic>> blocks){
  final out=StringBuffer('${project['name']}\n\n');
  final refs=manuscriptReferences(blocks);
  for(final b in blocks){
    if(b['kind']=='quote'){
      final n=refs.indexOf(str(b['citation']).trim())+1;
      out.writeln('«${b['text']}»');out.writeln('[$n] ${b['citation']}');
    }else{out.writeln(b['text']);}
    out.writeln();
  }
  if(refs.isNotEmpty){out.writeln('المواضع والمراجع');for(var i=0;i<refs.length;i++){out.writeln('[${i+1}] ${refs[i]}');}}
  return out.toString();
}
String manuscriptHtml(Map<String,dynamic> project,List<Map<String,dynamic>> blocks){
  String e(Object? value)=>const HtmlEscape().convert(str(value));
  final refs=manuscriptReferences(blocks);
  final out=StringBuffer('<!doctype html><html lang="ar" dir="rtl"><head><meta charset="utf-8"><title>${e(project['name'])}</title><style>body{font-family:Arial,sans-serif;font-size:17px;line-height:1.9;color:#202c25;max-width:800px;margin:40px auto;padding:24px}h1,h2{color:#234b40}h1{text-align:center}p,blockquote{white-space:pre-wrap}blockquote{margin:16px 0;padding:12px 20px;border-right:3px solid #326b54;background:#f5f6f1}cite{font-size:13px;font-style:normal} @media print{body{margin:0;max-width:none}blockquote{break-inside:avoid}}</style></head><body><h1>${e(project['name'])}</h1>');
  for(final b in blocks){
    if(b['kind']=='heading'){out.write('<h2>${e(b['text'])}</h2>');}
    else if(b['kind']=='quote'){
      final n=refs.indexOf(str(b['citation']).trim())+1;
      out.write('<blockquote>${e(b['text'])}</blockquote><cite>[$n] ${e(b['citation'])}</cite>');
    }else{out.write('<p>${e(b['text'])}</p>');}
  }
  if(refs.isNotEmpty){out.write('<h2>المواضع والمراجع</h2><ol>');for(final ref in refs){out.write('<li>${e(ref)}</li>');}out.write('</ol>');}
  return '$out</body></html>';
}
Uint8List manuscriptDocx(Map<String,dynamic> project,List<Map<String,dynamic>> blocks){
  final refs=manuscriptReferences(blocks);
  final xml=StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>');
  xml.write(docParagraph(str(project['name']),heading:true));
  for(final b in blocks){
    final kind=b['kind'];
    if(kind=='quote'){
      xml.write(docParagraph('«${b['text']}»'));
      xml.write(docParagraph('[${refs.indexOf(str(b['citation']).trim())+1}] ${b['citation']}'));
    }else{xml.write(docParagraph(str(b['text']),heading:kind=='heading'));}
  }
  if(refs.isNotEmpty){xml.write(docParagraph('المواضع والمراجع',heading:true));for(var i=0;i<refs.length;i++){xml.write(docParagraph('[${i+1}] ${refs[i]}'));}}
  xml.write('<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440" w:header="720" w:footer="720" w:gutter="0"/></w:sectPr></w:body></w:document>');
  return zipStored({
    '[Content_Types].xml':'<?xml version="1.0" encoding="UTF-8"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>',
    '_rels/.rels':'<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>',
    'word/document.xml':xml.toString(),
  });
}
extension Manuscripts on _LibraryScreenState {
  Future<void> chooseManuscript()async{
    if(!ready)return;
    final project=await showDialog<Map<String,dynamic>>(context:studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(title:const Text('اختر مشروعًا لتحرير البحث'),content:SizedBox(width:560,height:380,child:ListView(children:[
      if(projects.isEmpty)const Padding(padding:EdgeInsets.all(12),child:Text('أنشئ مشروعًا بحثيًا أولًا.')),
      for(final p in projects)ListTile(leading:const Icon(Icons.description_outlined),title:Text(str(p['name'])),onTap:()=>Navigator.pop(dialog,p)),
    ])),actions:[TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إلغاء')),FilledButton(onPressed:()async{
      final p=await editProject(dialog);
      if(p!=null&&dialog.mounted){setting(()=>projects.add(p));Navigator.pop(dialog,p);}
    },child:const Text('مشروع جديد'))])));
    if(mounted&&project!=null)await openManuscript(project);
  }
  Future<void> openManuscript(Map<String,dynamic> project,{BuildContext? parent})async{
    try{
      final blocks=draftBlocks(project);
      final quotes=saved.where((b)=>membership(b).contains(project['id'])).map((b)=>Map<String,dynamic>.from(b)).toList();
      await showDialog<void>(context:parent??studioContext,barrierDismissible:false,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:Dialog.fullscreen(child:_ManuscriptEditor(
        project:project,initial:blocks,quotes:quotes,allQuotes:saved.map((b)=>Map<String,dynamic>.from(b)).toList(),
        save:(next){
          if(!validDraft(next))throw const FormatException('بنية المسودة غير صالحة');
          if(profile==null||!profileWritable)throw StateError('التخزين المحلي غير متاح');
          if(!projects.contains(project))throw StateError('المشروع غير موجود');
          final before=project['draft'];
          project['draft']=next.map((b)=>Map<String,dynamic>.from(b)).toList();
          try{
            profile!.execute('INSERT OR REPLACE INTO preferences(id,data) VALUES(1,?)',[jsonEncode({
              'recent':recent,'favorites':favorites.toList(),'pageRefs':pageRefs.map((k,v)=>MapEntry('$k',v)),
              'saved':saved,'projects':projects,'searchHistory':searchHistory,'searchRecipes':searchRecipes.map((r)=>r.toJson()).toList(),'night':night,'tone':tone,'fontSize':size,'spacing':spacing,'font':readerFont,'studio':studioPreferences,
            })]);
          }catch(_){if(before==null){project.remove('draft');}else{project['draft']=before;}rethrow;}
          refreshState((){});
        },
      ))));
    }catch(e){notice('تعذر فتح محرر البحث: $e');}
  }
}
class _ManuscriptEditor extends StatefulWidget{
  const _ManuscriptEditor({required this.project,required this.initial,required this.quotes,required this.allQuotes,required this.save});
  final Map<String,dynamic> project;
  final List<Map<String,dynamic>> initial,quotes,allQuotes;
  final void Function(List<Map<String,dynamic>>) save;
  @override State<_ManuscriptEditor> createState()=>_ManuscriptEditorState();
}
class _ManuscriptEditorState extends State<_ManuscriptEditor>{
  late List<Map<String,dynamic>> blocks;
  bool dirty=false,preview=false,closing=false;
  int selected=-1;
  bool showReferences=true;
  String referenceFilter='';
  @override void initState(){super.initState();blocks=widget.initial.map((x)=>Map<String,dynamic>.from(x)).toList();}
  void notify(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
  void update(VoidCallback change){setState((){change();dirty=true;});}
  void selectBlock(int index){setState((){selected=index;preview=false;});}
  void addQuote(Map<String,dynamic> choice){update((){preview=false;final at=selected<0?blocks.length:selected+1;blocks.insert(at,{'kind':'quote','text':str(choice['text']),'citation':str(choice['citation']),'book':choice['book'],'pageId':choice['pageId']});selected=at;});}
  bool saveNow(){
    try{widget.save(blocks);setState(()=>dirty=false);notify('حُفظت مسودة البحث');return true;}
    catch(e){notify('تعذر حفظ المسودة: $e');return false;}
  }
  Future<void> close()async{
    if(closing)return;
    if(!dirty){Navigator.pop(context);return;}
    closing=true;
    final decision=await showDialog<String>(context:context,builder:(d)=>AlertDialog(title:const Text('تغييرات غير محفوظة'),content:const Text('هل تريد حفظ المسودة قبل الإغلاق؟'),actions:[
      TextButton(onPressed:()=>Navigator.pop(d,'cancel'),child:const Text('إلغاء')),
      TextButton(onPressed:()=>Navigator.pop(d,'discard'),child:const Text('تجاهل التغييرات')),
      FilledButton(onPressed:()=>Navigator.pop(d,'save'),child:const Text('حفظ وإغلاق')),
    ]));
    if(!mounted)return;
    closing=false;
    if(decision=='discard'||(decision=='save'&&saveNow())){
      setState(()=>dirty=false);
      Navigator.pop(context);
    }
  }
  Future<void> editBlock(String kind,{int? index})async{
    String text=index==null?'':str(blocks[index]['text']);
    final value=await showDialog<String>(context:context,builder:(d)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(title:Text(kind=='heading'?'عنوان فصل أو مبحث':'نص الباحث'),content:SizedBox(width:680,child:TextFormField(initialValue:text,autofocus:true,maxLines:kind=='heading'?2:12,decoration:const InputDecoration(border:OutlineInputBorder(),hintText:'اكتب هنا'),onChanged:(v)=>text=v)),actions:[
      TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إلغاء')),
      FilledButton(onPressed:(){if(text.trim().isNotEmpty)Navigator.pop(d,text.trim());},child:const Text('اعتماد')),
    ])));
    if(value==null||!mounted)return;
    update((){if(index==null){preview=false;final at=selected<0?blocks.length:selected+1;blocks.insert(at,{'kind':kind,'text':value});selected=at;}else{blocks[index]['text']=value;selected=index;}});
  }
  Future<void> insertQuote()async{
    String q='';bool all=widget.quotes.isEmpty;
    final choice=await showDialog<Map<String,dynamic>>(context:context,builder:(d)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
      final source=all?widget.allQuotes:widget.quotes;
      final rows=source.where((b)=>str(b['text']).isNotEmpty&&str(b['citation']).isNotEmpty&&norm('${b['title']} ${b['citation']} ${b['text']}').contains(norm(q))).toList();
      return AlertDialog(title:const Text('إدراج اقتباس موثق'),content:SizedBox(width:720,height:470,child:Column(children:[
        TextField(autofocus:true,decoration:const InputDecoration(hintText:'ابحث في الفوائد',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>q=v)),
        FilterChip(label:const Text('جميع المحفوظات'),selected:all,onSelected:(v)=>change(()=>all=v)),
        Expanded(child:rows.isEmpty?const Center(child:Text('لا توجد فوائد مطابقة')):ListView.builder(itemCount:rows.length,itemBuilder:(_,i){final b=rows[i];return ListTile(title:Text(str(b['title']).isEmpty?str(b['citation']):str(b['title'])),subtitle:Text('${b['citation']}\n${b['text']}',maxLines:4,overflow:TextOverflow.ellipsis),onTap:()=>Navigator.pop(d,b));})),
      ])),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إلغاء'))]);
    })));
    if(choice==null||!mounted)return;
    addQuote(choice);
  }
  void move(int index,int delta){
    final target=index+delta;if(target<0||target>=blocks.length)return;
    update((){final block=blocks.removeAt(index);blocks.insert(target,block);selected=target;});
  }
  Future<void> remove(int index)async{
    final yes=await showDialog<bool>(context:context,builder:(d)=>AlertDialog(title:const Text('حذف هذا المقطع؟'),content:const Text('لا يحذف الاقتباس من المحفوظات العامة.'),actions:[TextButton(onPressed:()=>Navigator.pop(d,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(d,true),child:const Text('حذف'))]));
    if(yes==true&&mounted)update((){blocks.removeAt(index);selected=-1;});
  }
  Future<void> export()async{
    if(blocks.isEmpty||!validDraft(blocks)){notify('أكمل المقاطع الفارغة قبل التصدير');return;}
    String type='docx',error='';bool busy=false;
    await showDialog<void>(context:context,builder:(d)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change)=>AlertDialog(title:const Text('تصدير مسودة البحث'),content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      DropdownButton<String>(value:type,items:const [DropdownMenuItem(value:'docx',child:Text('Word — DOCX')),DropdownMenuItem(value:'html',child:Text('HTML — للطباعة أو الحفظ PDF من المتصفح')),DropdownMenuItem(value:'txt',child:Text('نص UTF-8'))],onChanged:busy?null:(v){if(v!=null)change(()=>type=v);}),
      const Text('يتضمن الملف المسودة الحالية وترتيب الفصول والاقتباسات ومراجعها. لن يُستبدل ملف موجود.'),
      if(error.isNotEmpty)SelectableText(error),
    ]),actions:[TextButton(onPressed:busy?null:()=>Navigator.pop(d),child:const Text('إغلاق')),FilledButton(onPressed:busy?null:()async{
      change((){busy=true;error='';});
      try{
        final location=await fs.getSaveLocation(suggestedName:'Shamela-${DateTime.now().millisecondsSinceEpoch}.$type',acceptedTypeGroups:[fs.XTypeGroup(label:type.toUpperCase(),extensions:[type])]);
        if(location==null)return;
        final dest=File(location.path);
        if(!dest.path.toLowerCase().endsWith('.$type'))throw const FormatException('امتداد الملف غير مطابق');
        if(await dest.exists())throw StateError('الملف موجود، اختر اسمًا جديدًا');
        final data=type=='docx'?manuscriptDocx(widget.project,blocks):utf8.encode('\uFEFF${type=='html'?manuscriptHtml(widget.project,blocks):manuscriptPlain(widget.project,blocks)}');
        await dest.create(exclusive:true);await dest.writeAsBytes(data,flush:true);
        if(ctx.mounted)Navigator.pop(d);notify('تم تصدير البحث: ${dest.path}');
      }catch(e){if(ctx.mounted)change(()=>error=str(e));}
      finally{if(ctx.mounted)change(()=>busy=false);}
    },child:const Text('اختيار مكان الحفظ'))]))));
  }
  Widget outline(){
    final theme=Theme.of(context);
    return Container(decoration:BoxDecoration(color:theme.colorScheme.surface,border:Border.all(color:theme.dividerColor),borderRadius:BorderRadius.circular(10)),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('هيكل البحث',style:theme.textTheme.titleMedium),Text('${blocks.length} مقطع • اسحب لإعادة الترتيب',style:theme.textTheme.bodySmall)])),
      const Divider(height:1),
      Expanded(child:blocks.isEmpty?const Padding(padding:EdgeInsets.all(14),child:Text('أضف فصلًا أو فقرة أو اقتباسًا.')):ReorderableListView.builder(buildDefaultDragHandles:false,itemCount:blocks.length,onReorderItem:(oldIndex,newIndex){
        final chosen=selected>=0&&selected<blocks.length?blocks[selected]:null;
        update((){studioReorder(blocks,oldIndex,newIndex);if(chosen!=null)selected=blocks.indexOf(chosen);});
      },itemBuilder:(_,i){
        final b=blocks[i],kind=b['kind'];
        return ListTile(key:ObjectKey(b),dense:true,selected:selected==i,leading:Icon(kind=='heading'?Icons.title:kind=='quote'?Icons.format_quote:Icons.notes,size:17),title:Text(str(b['text']),maxLines:2,overflow:TextOverflow.ellipsis),trailing:ReorderableDragStartListener(index:i,child:const Icon(Icons.drag_indicator,size:18)),onTap:()=>selectBlock(i));
      })),
      const Divider(height:1),Padding(padding:const EdgeInsets.all(12),child:Text('${manuscriptReferences(blocks).length} موضع مرجعي',style:theme.textTheme.bodySmall)),
    ]));
  }
  Widget referencePane(){
    final theme=Theme.of(context),refs=manuscriptReferences(blocks);
    final rows=widget.allQuotes.where((b)=>str(b['text']).trim().isNotEmpty&&str(b['citation']).trim().isNotEmpty&&norm('${b['title']} ${b['text']} ${b['citation']}').contains(norm(referenceFilter.trim()))).toList();
    return Container(decoration:BoxDecoration(color:theme.colorScheme.surface,border:Border.all(color:theme.dividerColor),borderRadius:BorderRadius.circular(10)),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Padding(padding:const EdgeInsets.all(12),child:Text('الفوائد والمراجع',style:theme.textTheme.titleMedium)),
      Padding(padding:const EdgeInsets.symmetric(horizontal:10),child:TextField(decoration:const InputDecoration(hintText:'ابحث في المحفوظات',prefixIcon:Icon(Icons.search,size:18)),onChanged:(v)=>setState(()=>referenceFilter=v))),
      Padding(padding:const EdgeInsets.all(10),child:Text('${rows.length} فائدة متاحة للإدراج',style:theme.textTheme.bodySmall)),
      Expanded(child:rows.isEmpty?const Center(child:Text('لا توجد فوائد مطابقة')):ListView.separated(itemCount:rows.length,separatorBuilder:(_,__)=>const Divider(height:1),itemBuilder:(_,i){
        final b=rows[i];return ListTile(dense:true,title:Text(str(b['title']).isEmpty?str(b['text']):str(b['title']),maxLines:3,overflow:TextOverflow.ellipsis),subtitle:Text(str(b['citation']),maxLines:2,overflow:TextOverflow.ellipsis),trailing:IconButton(tooltip:'إدراج الفائدة',onPressed:()=>addQuote(b),icon:const Icon(Icons.add_circle_outline,size:19)));
      })),
      const Divider(height:1),
      Padding(padding:const EdgeInsets.all(12),child:Text('المواضع والمراجع · ${refs.length}',style:theme.textTheme.titleSmall)),
      Expanded(child:refs.isEmpty?const Padding(padding:EdgeInsets.all(12),child:Text('تظهر المراجع بعد إدراج الاقتباسات.')):ListView.builder(itemCount:refs.length,itemBuilder:(_,i)=>Padding(padding:const EdgeInsets.fromLTRB(12,5,12,8),child:SelectableText('[${i+1}] ${refs[i]}',style:theme.textTheme.bodySmall)))),
    ]));
  }
  Widget editor(){
    final theme=Theme.of(context),refs=manuscriptReferences(blocks);
    final current=selected>=0&&selected<blocks.length?blocks[selected]:null;
    return Container(color:theme.scaffoldBackgroundColor,child:SingleChildScrollView(padding:const EdgeInsets.all(18),child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:800),child:Container(width:double.infinity,padding:const EdgeInsets.all(28),decoration:BoxDecoration(color:theme.colorScheme.surface,border:Border.all(color:theme.dividerColor),borderRadius:BorderRadius.circular(6),boxShadow:[BoxShadow(color:Colors.black.withAlpha(12),blurRadius:16,offset:const Offset(0,4))]),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Text(str(widget.project['name']),textAlign:TextAlign.center,style:const TextStyle(fontFamily:'Traditional Arabic',fontSize:32,fontWeight:FontWeight.bold)),
      const SizedBox(height:8),Text(preview?'معاينة المسودة كاملة':'مسودة الباحث',textAlign:TextAlign.center,style:theme.textTheme.bodySmall),
      const SizedBox(height:12),const Divider(),
      if(blocks.isEmpty)Padding(padding:const EdgeInsets.symmetric(vertical:30),child:Column(children:[const Text('ابدأ كتابة البحث'),const SizedBox(height:12),FilledButton.icon(onPressed:()=>editBlock('heading'),icon:const Icon(Icons.add),label:const Text('أضف عنوانًا'))]))
      else if(preview)...[
        for(final b in blocks)Padding(padding:const EdgeInsets.symmetric(vertical:9),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          SelectableText(str(b['text']),style:TextStyle(fontFamily:'Traditional Arabic',fontSize:b['kind']=='heading'?27:22,height:1.8,fontWeight:b['kind']=='heading'?FontWeight.bold:FontWeight.normal,color:b['kind']=='heading'?theme.colorScheme.primary:null)),
          if(b['kind']=='quote')Padding(padding:const EdgeInsetsDirectional.only(start:12),child:SelectableText('[${refs.indexOf(str(b['citation']).trim())+1}] ${b['citation']}',style:theme.textTheme.bodySmall)),
        ])),
        if(refs.isNotEmpty)...[const Divider(),Text('المواضع والمراجع',style:theme.textTheme.titleLarge),for(var i=0;i<refs.length;i++)Padding(padding:const EdgeInsets.symmetric(vertical:6),child:SelectableText('[${i+1}] ${refs[i]}'))],
      ]else if(current==null)...[
        const SizedBox(height:18),Text('اختر مقطعًا من هيكل البحث لتحريره',style:theme.textTheme.bodyMedium),
        for(var i=0;i<blocks.length;i++)ListTile(title:Text(str(blocks[i]['text']),maxLines:2,overflow:TextOverflow.ellipsis),trailing:const Icon(Icons.chevron_left),onTap:()=>selectBlock(i)),
      ]else...[
        Wrap(spacing:8,runSpacing:5,crossAxisAlignment:WrapCrossAlignment.center,children:[
          Text('المقطع ${selected+1} من ${blocks.length} · ${current['kind']=='quote'?'اقتباس موثق':current['kind']=='heading'?'عنوان فصل':'نص الباحث'}',style:theme.textTheme.bodySmall),
          IconButton(tooltip:'السابق',onPressed:selected>0?()=>selectBlock(selected-1):null,icon:const Icon(Icons.chevron_right)),
          IconButton(tooltip:'التالي',onPressed:selected+1<blocks.length?()=>selectBlock(selected+1):null,icon:const Icon(Icons.chevron_left)),
          IconButton(tooltip:'تحريك لأعلى',onPressed:selected>0?()=>move(selected,-1):null,icon:const Icon(Icons.arrow_upward,size:18)),
          IconButton(tooltip:'تحريك لأسفل',onPressed:selected+1<blocks.length?()=>move(selected,1):null,icon:const Icon(Icons.arrow_downward,size:18)),
          IconButton(tooltip:'حذف المقطع',onPressed:()=>remove(selected),icon:const Icon(Icons.delete_outline,size:18)),
        ]),
        const SizedBox(height:12),
        if(current['kind']=='quote')Container(decoration:BoxDecoration(color:theme.colorScheme.secondaryContainer,border:BorderDirectional(start:BorderSide(color:theme.colorScheme.primary,width:3)),borderRadius:BorderRadius.circular(6)),padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          SelectableText(str(current['text']),style:const TextStyle(fontFamily:'Traditional Arabic',fontSize:25,height:1.8)),const Divider(),SelectableText(str(current['citation']),style:theme.textTheme.bodySmall),const SizedBox(height:6),const Text('اقتباس ثابت من المصدر؛ لا يُعدل داخل البحث.',style:TextStyle(fontSize:11)),
        ]))else TextFormField(key:ObjectKey(current),initialValue:str(current['text']),minLines:current['kind']=='heading'?2:9,maxLines:null,style:TextStyle(fontFamily:'Traditional Arabic',fontSize:current['kind']=='heading'?28:24,height:1.8,fontWeight:current['kind']=='heading'?FontWeight.bold:FontWeight.normal),decoration:const InputDecoration(hintText:'اكتب نصك هنا',border:OutlineInputBorder()),onChanged:(v)=>update(()=>current['text']=v)),
        const SizedBox(height:12),
        if(str(current['text']).trim().isEmpty)Text('لا يمكن حفظ مقطع فارغ؛ اكتب النص أو احذف المقطع.',style:TextStyle(color:theme.colorScheme.error)),
      ],
    ]))))));
  }
  @override Widget build(BuildContext context)=>PopScope(canPop:!dirty,onPopInvokedWithResult:(didPop,_){if(!didPop&&dirty)close();},child:Scaffold(
    appBar:AppBar(title:Text(str(widget.project['name']),maxLines:1,overflow:TextOverflow.ellipsis),leading:IconButton(tooltip:'إغلاق المحرر',onPressed:close,icon:const Icon(Icons.close)),actions:[
      TextButton.icon(onPressed:dirty?saveNow:null,icon:const Icon(Icons.save_outlined),label:Text(dirty?'حفظ التغييرات':'محفوظ')),
      TextButton.icon(onPressed:blocks.isEmpty||!validDraft(blocks)?null:export,icon:const Icon(Icons.file_download_outlined),label:const Text('تصدير')),
      IconButton(tooltip:'لوحة الفوائد والمراجع',onPressed:()=>setState(()=>showReferences=!showReferences),icon:const Icon(Icons.vertical_split_outlined)),
    ]),
    body:SafeArea(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Wrap(spacing:10,runSpacing:6,children:[
        OutlinedButton.icon(onPressed:()=>editBlock('heading'),icon:const Icon(Icons.title),label:const Text('عنوان فصل')),
        OutlinedButton.icon(onPressed:()=>editBlock('text'),icon:const Icon(Icons.notes),label:const Text('إضافة فقرة')),
        FilledButton.icon(onPressed:insertQuote,icon:const Icon(Icons.format_quote),label:const Text('إدراج فائدة موثقة')),
        OutlinedButton.icon(onPressed:()=>setState(()=>preview=!preview),icon:Icon(preview?Icons.edit_outlined:Icons.visibility_outlined),label:Text(preview?'تحرير':'معاينة')),
        OutlinedButton.icon(onPressed:blocks.isEmpty?null:()async{await Clipboard.setData(ClipboardData(text:manuscriptPlain(widget.project,blocks)));notify('نُسخ البحث مع مراجعه');},icon:const Icon(Icons.copy),label:const Text('نسخ البحث')),
      ]),
      const SizedBox(height:10),
      Text(dirty?'تغييرات غير محفوظة — اضغط حفظ':'المسودة محفوظة محليًا. الاقتباسات نسخ ثابتة لا تتغير عند تعديل الفوائد الأصلية.'),
      const SizedBox(height:10),
      Expanded(child:LayoutBuilder(builder:(ctx,box){if(box.maxWidth<780)return editor();return Row(crossAxisAlignment:CrossAxisAlignment.stretch,children:[SizedBox(width:220,child:outline()),const SizedBox(width:10),Expanded(child:editor()),if(showReferences&&box.maxWidth>=1150)...[const SizedBox(width:10),SizedBox(width:275,child:referencePane())]]);})),
    ]))),
  ));
}
