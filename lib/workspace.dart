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
  Future<String> readPageText(String key)async{
    final cached=pageCache.remove(key);
    if(cached!=null){pageCache[key]=cached;return cached;}
    if(java==null||jars==null||bridge==null)throw Exception('محرك القراءة غير جاهز');
    final proc=await Process.start(java!,['-Xmx512m','-cp','${bridge!.path};$jars\\*','PageReader',path(r'database\store\page'),key]);
    try{
      final out=proc.stdout.transform(utf8.decoder).join();
      final err=proc.stderr.transform(utf8.decoder).join();
      final result=await Future.wait<Object>([out,err,proc.exitCode]).timeout(const Duration(seconds:45));
      if(result[2]!=0)throw Exception(result[1]);
      final text=readableText((result[0] as String).replaceAll('\r\n','\n').replaceAll('\r','\n'));
      pageCache[key]=text;if(pageCache.length>60)pageCache.remove(pageCache.keys.first);
      return text;
    }catch(_){proc.kill();rethrow;}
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
    await showDialog<void>(context:context,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:Dialog.fullscreen(child:_ComparisonWorkspace(
      choose:chooseBook,loadPages:listBookPages,loadText:readPageText,reference:citation,initial:initial,initialPage:currentPageId,font:readerFont,fontSize:size,
    ))));
  }
  Future<void> findOnPage()async{
    String q=highlight;
    final result=await showDialog<String>(context:context,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(title:const Text('تمييز كلمات في الصفحة'),content:TextFormField(initialValue:q,autofocus:true,onChanged:(v)=>q=v,onFieldSubmitted:(v)=>Navigator.pop(dialog,v)),actions:[TextButton(onPressed:()=>Navigator.pop(dialog,''),child:const Text('مسح التمييز')),FilledButton(onPressed:()=>Navigator.pop(dialog,q),child:const Text('تمييز'))])));
    if(mounted&&result!=null){setting(()=>highlight=result);}
  }
  Future<void> showBookDetails()async{
    final b=selected;if(b==null)return;
    final cats=categories.where((c)=>c['category_id']==b['book_category']);
    await showDialog<void>(context:context,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(title:Text(str(b['book_name'])),content:SizedBox(width:560,child:SelectableText([
      'المؤلف: ${b['author_name']??'غير محدد'}',
      'الوفاة: ${b['death_text']??'غير محددة'}',
      'القسم: ${cats.isEmpty?'غير محدد':cats.first['category_name']}',
      'معرف الكتاب في الشاملة: ${b['book_id']}',
      'عدد الصفحات في الملف المحلي: ${pages.length}',
      'بيانات المصورة: ${str(b['pdf_links']).isEmpty?'لا توجد روابط مسجلة':'توجد روابط في قاعدة البيانات؛ العارض المصور غير مفعّل بعد'}',
    ].join('\n\n'))),actions:[TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إغلاق'))])));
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
  Future<void> showProjects()async{
    String? activeId;String filter='';
    await showDialog<void>(context:context,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
      Map<String,dynamic>? active;for(final p in projects){if(p['id']==activeId)active=p;}
      final current=active;
      final items=current==null?<Map<String,dynamic>>[]:saved.where((item)=>membership(item).contains(current['id'])).toList();
      final shown=items.where((item)=>norm('${item['citation']} ${item['note']} ${item['text']}').contains(norm(filter))).toList();
      return AlertDialog(title:const Text('مساحة الباحث — المشروعات'),content:SizedBox(width:980,height:540,child:Row(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        SizedBox(width:230,child:Column(children:[
          FilledButton.icon(onPressed:()async{final p=await editProject(ctx);if(p!=null&&ctx.mounted){setting(()=>projects.add(p));change((){activeId=str(p['id']);filter='';});}},icon:const Icon(Icons.add),label:const Text('مشروع جديد')),
          const SizedBox(height:12),
          Expanded(child:ListView(children:[for(final p in projects)ListTile(selected:p['id']==activeId,leading:const Icon(Icons.folder_outlined),title:Text(str(p['name']),maxLines:2,overflow:TextOverflow.ellipsis),subtitle:Text('${saved.where((x)=>membership(x).contains(p['id'])).length} فائدة'),onTap:()=>change((){activeId=str(p['id']);filter='';}))])),
        ])),
        const VerticalDivider(width:24),
        Expanded(child:current==null?const Center(child:Text('أنشئ مشروعًا بحثيًا أو اختر مشروعًا من القائمة')):Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text(str(current['name']),style:const TextStyle(fontSize:23,fontWeight:FontWeight.bold)),
          if(str(current['description']).isNotEmpty)Text(str(current['description'])),
          Wrap(spacing:8,runSpacing:4,children:[
            OutlinedButton.icon(onPressed:()async{final updated=await editProject(ctx,existing:current);if(updated!=null&&ctx.mounted){setting(()=>current.addAll(updated));change((){});}},icon:const Icon(Icons.edit_outlined),label:const Text('تعديل')),
            OutlinedButton.icon(onPressed:items.isEmpty?null:()=>exportProject(ctx,current,items),icon:const Icon(Icons.file_download_outlined),label:const Text('تصدير البحث')),
            OutlinedButton.icon(onPressed:()async{
              final yes=await showDialog<bool>(context:ctx,builder:(d)=>AlertDialog(title:const Text('حذف المشروع؟'),content:const Text('ستبقى الفوائد في المحفوظات العامة.'),actions:[TextButton(onPressed:()=>Navigator.pop(d,false),child:const Text('إلغاء')),TextButton(onPressed:()=>Navigator.pop(d,true),child:const Text('حذف'))]));
              if(yes==true&&ctx.mounted){setting((){projects.remove(current);for(final item in saved){item['projects']=membership(item)..remove(str(current['id']));}});change(()=>activeId=null);}
            },icon:const Icon(Icons.delete_outline),label:const Text('حذف المشروع')),
          ]),
          const SizedBox(height:10),
          TextFormField(key:ValueKey(activeId),initialValue:filter,decoration:const InputDecoration(hintText:'البحث داخل الفوائد',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>filter=v)),
          const SizedBox(height:8),
          Text('${shown.length} من ${items.length} فائدة'),
          Expanded(child:shown.isEmpty?const Center(child:Text('أضف فوائد من المحفوظات باستخدام زر المجلد.')):ListView.separated(itemCount:shown.length,separatorBuilder:(_,__)=>const Divider(),itemBuilder:(_,i){
            final item=shown[i];final b=byId[item['book']];
            return ListTile(title:Text(str(item['citation']),style:const TextStyle(fontWeight:FontWeight.w600)),subtitle:Text('${str(item['note'])}\n${excerpt(str(item['text']),'')}',maxLines:4,overflow:TextOverflow.ellipsis),
              onTap:b==null?null:(){Navigator.pop(dialog);openBook(b,targetPage:item['pageId'] as int);},
              trailing:IconButton(tooltip:'إزالة من المشروع فقط',icon:const Icon(Icons.remove_circle_outline),onPressed:(){setting(()=>item['projects']=membership(item)..remove(str(current['id'])));change((){});}));
          })),
        ])),
      ])),actions:[TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إغلاق'))]);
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
        DropdownButton<String>(value:type,items:const [DropdownMenuItem(value:'html',child:Text('HTML — يفتح في المتصفح وWord')),DropdownMenuItem(value:'txt',child:Text('نص UTF-8'))],onChanged:(v){if(v!=null)change((){type=v;filename=filename.replaceFirst(RegExp(r'\.(html|txt)$'),'.$v');});}),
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
          final content=type=='html'?projectHtml(project,items):projectText(project,items);
          await dest.create(exclusive:true);await dest.writeAsString('\uFEFF$content',flush:true);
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
    out.writeln('${i+1}. ${item['citation']}');out.writeln(item['text']??'');
    if(str(item['note']).isNotEmpty)out.writeln('ملاحظة الباحث: ${item['note']}');
    out.writeln('\n────────────\n');
  }
  return out.toString();
}
String projectHtml(Map<String,dynamic> project,List<Map<String,dynamic>> items){
  String esc(Object? o)=>const HtmlEscape().convert(str(o));
  final out=StringBuffer('<!doctype html><html lang="ar" dir="rtl"><head><meta charset="utf-8"><title>${esc(project['name'])}</title><style>body{font-family:Arial,sans-serif;line-height:1.8;margin:2.5em;color:#24362c}h1,h2{color:#234b40}section{border-top:1px solid #ccc;padding:1em 0}.quote{white-space:pre-wrap;font-size:16pt}.note{background:#f2f5ed;padding:0.7em;white-space:pre-wrap}</style></head><body><h1>${esc(project['name'])}</h1><p>${esc(project['description'])}</p>');
  for(var i=0;i<items.length;i++){
    final item=items[i];out.write('<section><h2>${i+1}. ${esc(item['citation'])}</h2><div class="quote">${esc(item['text'])}</div>');
    if(str(item['note']).isNotEmpty)out.write('<p class="note">ملاحظة الباحث: ${esc(item['note'])}</p>');
    out.write('</section>');
  }
  return '$out</body></html>';
}

class _ComparisonWorkspace extends StatelessWidget {
  const _ComparisonWorkspace({required this.choose,required this.loadPages,required this.loadText,required this.reference,required this.initial,required this.initialPage,required this.font,required this.fontSize});
  final Future<Map<String,Object?>?> Function(BuildContext) choose;
  final List<Map<String,Object?>> Function(int) loadPages;
  final Future<String> Function(String) loadText;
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
  final Future<String> Function(String) loadText;
  final String Function(Map<String,Object?>,Map<String,Object?>?) reference;
  final Map<String,Object?>? initial;final int? initialPage;
  @override State<_ComparePane> createState()=>_ComparePaneState();
}
class _ComparePaneState extends State<_ComparePane>{
  Map<String,Object?>? book;List<Map<String,Object?>> rows=[];
  int pos=0,token=0;bool busy=false;String body='',error='';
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
    try{final text=await widget.loadText(id);if(mounted&&t==token)setState(()=>body=text);}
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
        IconButton(tooltip:'نسخ النص مع مصدره',icon:const Icon(Icons.copy),onPressed:body.isEmpty||book==null?null:()=>Clipboard.setData(ClipboardData(text:'$body\n\n${widget.reference(book!,page)}'))),
      ])),
      const Divider(height:1),
      Expanded(child:busy?const Center(child:CircularProgressIndicator()):error.isNotEmpty?SingleChildScrollView(padding:const EdgeInsets.all(15),child:SelectableText(error)):book==null?Center(child:OutlinedButton.icon(onPressed:choose,icon:const Icon(Icons.add),label:const Text('اختر كتابًا للمقارنة'))):SingleChildScrollView(key:ValueKey('${book!['book_id']}-$pos'),padding:const EdgeInsets.all(20),child:SelectableText(body,style:TextStyle(fontFamily:widget.font,fontSize:widget.fontSize.clamp(18,32).toDouble(),height:1.8)))),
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
    await showDialog<void>(context:context,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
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
          if(mounted)setState(()=>localFileStatus.addAll(status));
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
    final groups=<String,List<Map<String,Object?>>>{};
    for(final b in books){final name=str(b['author_name']).trim();if(name.isNotEmpty)(groups[name]??=[]).add(b);}
    final names=groups.keys.toList()..sort();
    String q='';bool onlyLectures=false;
    final chosen=await showDialog<String>(context:context,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
      final shown=names.where((name)=>norm(name).contains(norm(q))&&(!onlyLectures||groups[name]!.any((b)=>b['book_type']==6))).toList();
      return AlertDialog(title:const Text('فهرس المؤلفين'),content:SizedBox(width:600,height:480,child:Column(children:[
        TextField(autofocus:true,decoration:const InputDecoration(hintText:'اسم المؤلف أو الشيخ',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>q=v)),
        FilterChip(label:const Text('أصحاب المحاضرات والدروس فقط'),selected:onlyLectures,onSelected:(v)=>change(()=>onlyLectures=v)),
        Text('${shown.length} اسمًا'),
        Expanded(child:ListView.builder(itemCount:shown.length,itemBuilder:(_,i){
          final name=shown[i];final matches=groups[name]!;final count=onlyLectures?matches.where((b)=>b['book_type']==6).length:matches.length;
          return ListTile(leading:const Icon(Icons.person_outline),title:Text(name),subtitle:Text('$count سجلًا'),onTap:()=>Navigator.pop(dialog,name));
        })),
      ])),actions:[TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إغلاق'))]);
    })));
    if(chosen!=null&&mounted){searchController.text=chosen;query=chosen;browse(onlyLectures?_LibraryScreenState.lecturesId:null);}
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
   final totals=<int,int>{for(final g in _legacyGroups)g.id:books.where(g.matches).length};
   String q='';
   final choice=await showDialog<int>(context:context,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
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
   if(choice!=null&&mounted)browseCollection(choice);
 }
}
