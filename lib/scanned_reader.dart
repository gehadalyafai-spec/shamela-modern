part of 'main.dart';

typedef StudioScanAnchor=({int textId,int pdfPage});
typedef StudioScanIdentity=({String path,int bytes,int modified});
int? studioScanTarget(List<StudioScanAnchor> anchors,int textId,int count){
 final matches=anchors.where((a)=>a.textId==textId).toList();
 if(matches.length!=1)return null;
 final page=matches.single.pdfPage;
 return page>=1&&page<=count?page:null;
}
int? studioScanTextTarget(List<StudioScanAnchor> anchors,int pdfPage,List<Map<String,Object?>> rows){
 final matches=anchors.where((a)=>a.pdfPage==pdfPage).toList();
 if(matches.length!=1)return null;
 final index=rows.indexWhere((r)=>r['id']==matches.single.textId);
 return index<0?null:index;
}
Future<StudioScanIdentity> studioScanIdentity(String path)async{
 final f=File(path).absolute,stat=await f.stat();
 if(stat.type!=FileSystemEntityType.file)throw StateError('ملف المصورة غير موجود');
 return (path:f.path,bytes:stat.size,modified:stat.modified.millisecondsSinceEpoch);
}

// Local scanned editions are selected explicitly. No metadata path is fetched as a URL.
extension ScannedBooks on _LibraryScreenState {
  void ensureScanTable(){
    if(profile==null||!profileWritable)return;
    profile!.execute('CREATE TABLE IF NOT EXISTS scan_binding (book_id INTEGER PRIMARY KEY, file_path TEXT NOT NULL, pdf_page INTEGER NOT NULL DEFAULT 1)');
  }
  void ensureScanAnchors(){
    if(profile==null||!profileWritable)throw StateError('التخزين الشخصي غير متاح');
    profile!.execute('CREATE TABLE IF NOT EXISTS scan_anchor (book_id INTEGER NOT NULL, file_path TEXT NOT NULL, file_bytes INTEGER NOT NULL, file_modified INTEGER NOT NULL, text_id INTEGER NOT NULL, pdf_page INTEGER NOT NULL, PRIMARY KEY(book_id,file_path,file_bytes,file_modified,text_id))');
  }
  List<StudioScanAnchor> scanAnchors(int id,StudioScanIdentity source){
    ensureScanAnchors();
    final rows=profile!.select('SELECT text_id,pdf_page FROM scan_anchor WHERE book_id=? AND file_path=? AND file_bytes=? AND file_modified=? ORDER BY text_id LIMIT 1001',[id,source.path,source.bytes,source.modified]);
    if(rows.length>1000)throw StateError('تجاوز عدد الروابط الحد المدعوم');
    return [for(final row in rows)if(row['text_id'] is int&&row['pdf_page'] is int&&(row['text_id'] as int)>0&&(row['pdf_page'] as int)>0)(textId:row['text_id'] as int,pdfPage:row['pdf_page'] as int)];
  }
  void storeScanAnchor(int id,StudioScanIdentity source,int textId,int? pdfPage){
    ensureScanAnchors();
    final keys=<Object?>[id,source.path,source.bytes,source.modified,textId];
    if(pdfPage==null){profile!.execute('DELETE FROM scan_anchor WHERE book_id=? AND file_path=? AND file_bytes=? AND file_modified=? AND text_id=?',keys);return;}
    if(textId<=0||pdfPage<=0)throw const FormatException('معرف موضع غير صالح');
    final current=scanAnchors(id,source);
    if(current.length>=1000&&!current.any((a)=>a.textId==textId))throw StateError('الحد الأقصى 1000 رابط لكل نسخة محلية');
    profile!.execute('INSERT OR REPLACE INTO scan_anchor(book_id,file_path,file_bytes,file_modified,text_id,pdf_page) VALUES(?,?,?,?,?,?)',[...keys,pdfPage]);
  }
  Map<String,Object?>? scanBinding(int id){
    try{
      ensureScanTable();
      if(profile==null||!profileWritable)return null;
      final rows=profile!.select('SELECT file_path,pdf_page FROM scan_binding WHERE book_id=?',[id]);
      return rows.isEmpty?null:Map<String,Object?>.from(rows.first);
    }catch(_){return null;}
  }
  Set<int> boundScanIds(){
    try{
      ensureScanTable();
      if(profile==null||!profileWritable)return {};
      return profile!.select('SELECT book_id FROM scan_binding').map((r)=>r['book_id']).whereType<int>().toSet();
    }catch(_){return {};}
  }
  void rememberScan(int id,String file,int page){
    ensureScanTable();
    if(profile==null||!profileWritable)throw StateError('التخزين الشخصي غير متاح');
    profile!.execute('INSERT OR REPLACE INTO scan_binding(book_id,file_path,pdf_page) VALUES(?,?,?)',[id,file,page]);
  }
  Future<void> showScannedBook(Map<String,Object?> book,{BuildContext? parent})async{
    final id=book['book_id'] as int;
    final binding=scanBinding(id);
    final initialTextPage=bookId==id?(readerRequestedPage??currentPageId):pageRefs[id];
    await showDialog<void>(context:parent??studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:Dialog.fullscreen(child:_ScanWorkspace(
      book:book,initialTextPage:initialTextPage,initialFile:str(binding?['file_path']),initialPdfPage:binding?['pdf_page'] as int? ?? 1,
      registered:pdfFiles(book),loadPages:listBookPages,loadText:readDisplayPage,reference:citation,
      remember:(file,page)=>rememberScan(id,file,page),loadAnchors:(source)=>scanAnchors(id,source),writeAnchor:(source,textId,pdfPage)=>storeScanAnchor(id,source,textId,pdfPage),readerFont:readerFont,readerSize:size,
    ))));
  }
  Future<void> showScanLibrary()async{
    String q='';bool boundOnly=false;
    final ids=boundScanIds();
    final registered=books.where((b)=>pdfFiles(b).isNotEmpty||ids.contains(b['book_id'])).toList();
    await showDialog<void>(context:studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
      final rows=registered.where((b)=>(!boundOnly||ids.contains(b['book_id']))&&norm('${b['book_name']} ${b['author_name']}').contains(norm(q))).toList();
      return AlertDialog(title:const Text('الكتب المصورة'),content:SizedBox(width:780,height:500,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        const Text('المصورات المسجلة ليست بالضرورة مثبتة على الجهاز. اربط الملف المحلي الصحيح بالكتاب لعرضه.'),
        TextField(autofocus:true,decoration:const InputDecoration(hintText:'ابحث باسم الكتاب أو المؤلف',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>q=v)),
        FilterChip(label:const Text('الملفات المرتبطة محليًا'),selected:boundOnly,onSelected:(v)=>change(()=>boundOnly=v)),
        Padding(padding:const EdgeInsets.all(8),child:Text('${rows.length} سجل')),
        Expanded(child:ListView.builder(itemCount:rows.length,itemBuilder:(_,i){
          final b=rows[i],id=rows[i]['book_id'] as int;
          return ListTile(leading:SizedBox(width:34,height:45,child:coverArt(b,compact:true)),title:Text(str(b['book_name'])),subtitle:Text('${b['author_name']??''} • ${pdfFiles(b).length} ملف مسجل${ids.contains(id)?' • ربط محلي محفوظ':''}'),trailing:const Icon(Icons.picture_as_pdf_outlined),onTap:()async{await showScannedBook(b,parent:ctx);if(ctx.mounted)change((){ids..clear()..addAll(boundScanIds());});});
        })),
      ])),actions:[TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إغلاق'))]);
    })));
  }
}

class _ScanWorkspace extends StatefulWidget {
 const _ScanWorkspace({required this.book,required this.initialTextPage,required this.initialFile,required this.initialPdfPage,required this.registered,required this.loadPages,required this.loadText,required this.reference,required this.remember,required this.loadAnchors,required this.writeAnchor,required this.readerFont,required this.readerSize});
 final Map<String,Object?> book;
 final int? initialTextPage;
 final String initialFile,readerFont;
 final int initialPdfPage;
 final double readerSize;
 final List<String> registered;
 final List<Map<String,Object?>> Function(int) loadPages;
 final Future<StudioDisplayPage> Function(String) loadText;
 final String Function(Map<String,Object?>,Map<String,Object?>?) reference;
 final void Function(String,int) remember;
 final List<StudioScanAnchor> Function(StudioScanIdentity) loadAnchors;
 final void Function(StudioScanIdentity,int,int?) writeAnchor;
 @override State<_ScanWorkspace> createState()=>_ScanWorkspaceState();
}
class _ScanWorkspaceState extends State<_ScanWorkspace>{
 List<Map<String,Object?>> rows=[];
 int pos=0,token=0,pdfPage=1,pdfCount=0,pdfGeneration=0;
 bool busy=false,picking=false,pdfReady=false,footOnly=false;
 String body='',textError='',pdfError='',file='',anchorError='';
 StudioScanIdentity? identity;
 List<StudioScanAnchor> anchors=[];
 bool textResolved=false,anchorBusy=false;
 int? get textId=>textResolved&&rows.isNotEmpty?rows[pos]['id'] as int?:null;
 pdfx.PdfViewerController controller=pdfx.PdfViewerController();
 @override void initState(){
   super.initState();
   WidgetsBinding.instance.addPostFrameCallback((_){if(!mounted)return;initText();if(widget.initialFile.isNotEmpty)attach(widget.initialFile,widget.initialPdfPage);});
 }
 Future<void> initText()async{
   try{
     final data=widget.loadPages(widget.book['book_id'] as int);
     if(!mounted)return;
     setState(()=>rows=data);
     if(data.isEmpty)throw StateError('لا توجد صفحات نصية محلية');
     final ix=data.indexWhere((r)=>r['id']==widget.initialTextPage);
     if(widget.initialTextPage!=null&&ix<0){setState(()=>textError='الموضع المطلوب ${widget.initialTextPage} غير موجود في ملف الكتاب. اختر موضعًا نصيًا يدويًا.');return;}
     await read(ix<0?0:ix);
   }catch(e){if(mounted)setState(()=>textError='تعذر فتح النص المحلي: $e');}
 }
 Future<void> read(int index)async{
   if(index<0||index>=rows.length)return;
   final t=++token;
   final key='${widget.book['book_id']}-${rows[index]['id']}';
   setState((){pos=index;textResolved=true;busy=true;textError='';body='';footOnly=false;});
   try{final value=await widget.loadText(key);if(mounted&&t==token)setState((){body=value.text;footOnly=value.footOnly;});}
   catch(e){if(mounted&&t==token)setState(()=>textError=str(e));}
   finally{if(mounted&&t==token)setState(()=>busy=false);}
 }
 Future<void> attach(String candidate,int startPage)async{
   final request=++pdfGeneration;
   if(!mounted)return;
   setState((){pdfError='';pdfReady=false;pdfCount=0;file='';identity=null;anchors=[];anchorError='';});
   try{
     final f=File(candidate);
     if(!candidate.toLowerCase().endsWith('.pdf')||!await f.exists())throw StateError('ملف PDF غير موجود. اختر الملف من جديد.');
     // The native parser handles the actual format; this check rejects obvious non-PDFs.
     final stream=await f.open();
     try{
       final header=await stream.read(1024);
       if(!latin1.decode(header).contains('%PDF-'))throw const FormatException('الملف لا يحمل ترويسة PDF');
     }finally{await stream.close();}
     final source=await studioScanIdentity(f.path);
     if(!mounted||request!=pdfGeneration)return;
     List<StudioScanAnchor> stored=[];String issue='';
     try{stored=widget.loadAnchors(source);}catch(e){issue='تعذر تحميل الروابط: $e';}
     setState((){identity=source;anchors=stored;anchorError=issue;file=source.path;pdfPage=startPage<1?1:startPage;controller=pdfx.PdfViewerController();});
   }catch(e){if(mounted&&request==pdfGeneration)setState(()=>pdfError=str(e));}
 }
 Future<void> pick()async{
   if(picking)return;
   setState(()=>picking=true);
   try{
     final chosen=await fs.openFile(acceptedTypeGroups:const [fs.XTypeGroup(label:'PDF',extensions:['pdf'])]);
     if(chosen!=null&&mounted)await attach(chosen.path,1);
   }catch(e){if(mounted)setState(()=>pdfError=str(e));}
   finally{if(mounted)setState(()=>picking=false);}
 }
 void status(String msg){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(msg)));}
 void saveBinding(){
   if(file.isEmpty||!pdfReady||!controller.isReady)return;
   try{widget.remember(file,controller.pageNumber??pdfPage);status('تم حفظ رابط المصورة وموضعها محليًا');}
   catch(e){status('تعذر الحفظ: $e');}
 }
 Future<void> movePdf(int page)async{
   if(!pdfReady||!controller.isReady||page<1||page>pdfCount)return;
   try{await controller.goToPage(pageNumber:page);}
   catch(e){status('تعذر الانتقال: $e');}
 }
 Future<bool> _verifyIdentity(StudioScanIdentity source,int generation)async{
   try{
     final actual=await studioScanIdentity(source.path);
     if(!mounted||generation!=pdfGeneration)return false;
     if(actual!=source){setState((){identity=null;anchors=[];anchorError='تغير ملف PDF على القرص. أعد اختياره قبل استخدام الروابط.';});return false;}
     return true;
   }catch(e){if(mounted&&generation==pdfGeneration)setState((){identity=null;anchors=[];anchorError='تعذر التحقق من الملف: $e';});return false;}
 }
 Future<void> saveAnchor()async{
   final source=identity,id=textId,generation=pdfGeneration,p=controller.isReady?controller.pageNumber:null;
   if(anchorBusy||source==null||id==null||busy||!pdfReady||p==null||p<1||p>pdfCount)return;
   final old=studioScanTarget(anchors,id,pdfCount);
   final yes=await showDialog<bool>(context:context,builder:(d)=>AlertDialog(title:const Text('تثبيت تطابق الموضع يدويًا'),content:Text('هل تحققت من تطابق الموضع النصي $id مع الصفحة $p في ملف PDF الحالي؟${old==null?'':' سيستبدل الربط السابق ($old).'}\nهذا الربط لا يعني تطابق الصفحات المجاورة.'),actions:[TextButton(onPressed:()=>Navigator.pop(d,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(d,true),child:const Text('حفظ الرابط'))]));
   if(yes!=true||!mounted||generation!=pdfGeneration)return;
   setState(()=>anchorBusy=true);
   try{
     if(!await _verifyIdentity(source,generation))return;
     widget.writeAnchor(source,id,p);
     if(mounted&&generation==pdfGeneration)setState((){anchors=widget.loadAnchors(source);anchorError='';});
   }catch(e){status('تعذر حفظ الرابط: $e');}
   finally{if(mounted)setState(()=>anchorBusy=false);}
 }
 Future<void> goToLinkedPdf()async{
   final source=identity,id=textId,generation=pdfGeneration;
   if(source==null||id==null)return;
   final target=studioScanTarget(anchors,id,pdfCount);
   if(target==null){status('لا يوجد رابط صالح لهذا الموضع');return;}
   if(await _verifyIdentity(source,generation)&&textId==id)await movePdf(target);
 }
 Future<void> goToLinkedText()async{
   final source=identity,generation=pdfGeneration,p=pdfPage;
   if(source==null)return;
   final target=studioScanTextTarget(anchors,p,rows);
   if(target==null){status('لا يوجد رابط نصي وحيد لهذه الصفحة');return;}
   if(await _verifyIdentity(source,generation)&&pdfPage==p)await read(target);
 }
 Future<void> copyPositions()async{
   final id=textId,source=identity,p=pdfPage,generation=pdfGeneration;
   if(id==null||!pdfReady)return;
   final ref=widget.reference(widget.book,rows[pos]),name=file.split(RegExp(r'[\\/]')).last;
   final linked=source!=null&&await _verifyIdentity(source,generation)&&studioScanTarget(anchors,id,pdfCount)==p;
   if(!mounted||generation!=pdfGeneration)return;
   await Clipboard.setData(ClipboardData(text:'$ref\nمعرف النص: ${widget.book['book_id']}-$id\nملف المصورة: $name\nصفحة PDF: $p\n${linked?'ربط يدوي محفوظ':'موضعان معروضان، دون ربط مؤكد'}'));
 }
 Future<void> showAnchors()async{
   final source=identity,generation=pdfGeneration;
   if(source==null||anchorBusy||!await _verifyIdentity(source,generation)||!mounted)return;
   String q='';
   final chosen=await showDialog<StudioScanAnchor>(context:context,builder:(d)=>StatefulBuilder(builder:(ctx,change){
     final shown=anchors.where((a)=>q.trim().isEmpty||'${a.textId} ${a.pdfPage}'.contains(arabicDigits(q.trim()))).toList();
     final positions={for(var i=0;i<rows.length;i++)rows[i]['id']:i};
     return AlertDialog(title:Text('روابط المواضع اليدوية (${anchors.length})'),content:SizedBox(width:640,height:450,child:Column(children:[
       TextField(decoration:const InputDecoration(hintText:'معرف النص أو رقم PDF',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>q=v)),
       Expanded(child:ListView.builder(itemCount:shown.length,itemBuilder:(_,i){final a=shown[i],ix=positions[a.textId];return ListTile(title:Text('معرف النص ${a.textId} ↔ PDF ${a.pdfPage}'),subtitle:Text(ix==null?'الموضع غير موجود محليًا':widget.reference(widget.book,rows[ix])),onTap:ix==null||a.pdfPage>pdfCount?null:()=>Navigator.pop(d,a),trailing:IconButton(tooltip:'حذف الرابط فقط',icon:const Icon(Icons.delete_outline),onPressed:()async{
         final yes=await showDialog<bool>(context:ctx,builder:(confirm)=>AlertDialog(title:const Text('حذف الربط اليدوي؟'),actions:[TextButton(onPressed:()=>Navigator.pop(confirm,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(confirm,true),child:const Text('حذف'))]));
         if(yes!=true||!ctx.mounted||!await _verifyIdentity(source,generation)||!ctx.mounted)return;
         try{widget.writeAnchor(source,a.textId,null);if(mounted)setState(()=>anchors=widget.loadAnchors(source));change((){});}catch(e){status('تعذر حذف الرابط: $e');}
       }));})),
     ])),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إغلاق'))]);
   }));
   if(!mounted||chosen==null||!await _verifyIdentity(source,generation)||!mounted)return;
   final ix=rows.indexWhere((r)=>r['id']==chosen.textId);
   if(ix>=0&&chosen.pdfPage<=pdfCount){await Future.wait<void>([read(ix),movePdf(chosen.pdfPage)]);}
 }
 Future<void> jumpPdf()async{
   if(!pdfReady)return;
   String input='$pdfPage';
   final target=await showDialog<int>(context:context,builder:(d)=>AlertDialog(title:const Text('رقم صفحة ملف PDF'),content:TextFormField(initialValue:input,autofocus:true,keyboardType:TextInputType.number,onChanged:(v)=>input=v),actions:[
     TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إلغاء')),
     FilledButton(onPressed:(){final n=int.tryParse(arabicDigits(input));if(n!=null&&n>=1&&n<=pdfCount)Navigator.pop(d,n);},child:const Text('انتقال')),
   ]));
   if(mounted&&target!=null)await movePdf(target);
 }
 Future<void> jumpText()async{
   if(rows.isEmpty)return;
   String input='${pos+1}';
   final target=await showDialog<int>(context:context,builder:(d)=>AlertDialog(title:const Text('ترتيب الصفحة النصية'),content:TextFormField(initialValue:input,autofocus:true,keyboardType:TextInputType.number,onChanged:(v)=>input=v),actions:[
     TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إلغاء')),
     FilledButton(onPressed:(){final n=int.tryParse(arabicDigits(input));if(n!=null&&n>=1&&n<=rows.length)Navigator.pop(d,n-1);},child:const Text('انتقال')),
   ]));
   if(mounted&&target!=null)await read(target);
 }
 Widget textPane(){
   final ref=widget.reference(widget.book,textId==null?null:rows[pos]);
   return Card(clipBehavior:Clip.antiAlias,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     ListTile(title:Text(footOnly?'المحتوى المتاح في الفهرس':'النص المخزن في الشاملة'),subtitle:Text(ref,maxLines:2,overflow:TextOverflow.ellipsis),trailing:IconButton(tooltip:'نسخ النص والمصدر',icon:const Icon(Icons.copy),onPressed:body.isEmpty?null:()=>Clipboard.setData(ClipboardData(text:'${footOnly?studioFootLabel+'\n':''}$body\n\n$ref')))),
     const Divider(height:1),
     Expanded(child:busy?const Center(child:CircularProgressIndicator()):SingleChildScrollView(key:ValueKey(pos),padding:const EdgeInsets.all(22),child:textError.isNotEmpty?Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[const Text('تعذر عرض النص المخزن لهذا الموضع.'),ExpansionTile(title:const Text('التفاصيل الفنية'),children:[SelectableText(textError,style:const TextStyle(fontSize:12))])]):Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[if(footOnly)const Padding(padding:EdgeInsets.only(bottom:12),child:Text(studioFootLabel)),SelectableText(body,style:TextStyle(fontFamily:widget.readerFont,fontFamilyFallback:studioArabicFallbacks,fontSize:widget.readerSize.clamp(18,34).toDouble(),height:1.8))]))),
     const Divider(height:1),
     Row(children:[TextButton(onPressed:busy||pos==0?null:()=>read(pos-1),child:const Text('السابق')),Expanded(child:TextButton(onPressed:busy||rows.isEmpty?null:jumpText,child:Text(rows.isEmpty?'—':!textResolved?'اختر موضعًا':'${pos+1} / ${rows.length}'))),TextButton(onPressed:busy||pos+1>=rows.length?null:()=>read(pos+1),child:const Text('التالي'))]),
   ]));
 }
 Widget pdfPane(){
   final generation=pdfGeneration;
   return Card(clipBehavior:Clip.antiAlias,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     ListTile(title:const Text('المصورة المحلية'),subtitle:Text(file.isEmpty?'اختر ملف PDF من جهازك':file.split(RegExp(r'[\\/]')).last,maxLines:1,overflow:TextOverflow.ellipsis),trailing:IconButton(tooltip:'اختيار ملف PDF',onPressed:picking?null:pick,icon:const Icon(Icons.folder_open_outlined))),
     if(pdfError.isNotEmpty)Padding(padding:const EdgeInsets.all(10),child:SelectableText(pdfError)),
     const Divider(height:1),
     Expanded(child:file.isEmpty?Center(child:Padding(padding:const EdgeInsets.all(20),child:Column(mainAxisSize:MainAxisSize.min,children:[
       const Icon(Icons.picture_as_pdf_outlined,size:50),const SizedBox(height:12),
       Text('${widget.registered.length} ملف مصور مسجل في الفهرس. اختر النسخة المطابقة للطبعة من جهازك.',textAlign:TextAlign.center),
       const SizedBox(height:12),FilledButton.icon(onPressed:picking?null:pick,icon:const Icon(Icons.folder_open),label:const Text('اختيار PDF')),
     ]))):pdfx.PdfViewer.file(file,key:ValueKey(generation),controller:controller,
       params:pdfx.PdfViewerParams(
         onViewerReady:(document,c){
           if(!mounted||generation!=pdfGeneration)return;
           WidgetsBinding.instance.addPostFrameCallback((_){
             if(!mounted||generation!=pdfGeneration||!c.isReady)return;
             final target=pdfPage.clamp(1,c.pageCount>0?c.pageCount:1).toInt();
             setState((){pdfReady=true;pdfCount=c.pageCount;pdfPage=c.pageNumber??1;});
             if(target!=pdfPage)movePdf(target);
           });
         },
         onPageChanged:(page){
           if(page==null||!mounted||generation!=pdfGeneration)return;
           WidgetsBinding.instance.addPostFrameCallback((_){if(mounted&&generation==pdfGeneration&&pdfReady&&pdfPage!=page)setState(()=>pdfPage=page);});
         },
       ))),
     const Divider(height:1),
     Row(children:[TextButton(onPressed:!pdfReady||pdfPage<=1?null:()=>movePdf(pdfPage-1),child:const Text('السابق')),Expanded(child:TextButton(onPressed:pdfReady?jumpPdf:null,child:Text(pdfReady?'$pdfPage / $pdfCount':'—'))),TextButton(onPressed:!pdfReady||pdfPage>=pdfCount?null:()=>movePdf(pdfPage+1),child:const Text('التالي'))]),
   ]));
 }
 @override Widget build(BuildContext context)=>Scaffold(
   appBar:AppBar(title:Text(str(widget.book['book_name']),maxLines:1,overflow:TextOverflow.ellipsis),leading:IconButton(tooltip:'إغلاق المصورة',icon:const Icon(Icons.close),onPressed:()=>Navigator.pop(context)),actions:[
     TextButton.icon(onPressed:pdfReady?saveBinding:null,icon:const Icon(Icons.save_outlined),label:const Text('حفظ الربط والموضع')),
   ]),
   body:SafeArea(child:Padding(padding:const EdgeInsets.all(12),child:Column(children:[
     const Text('قارن الطبعة يدويًا: لا نفترض تطابق أرقام الصفحات. الروابط تخص مواضع محددة فقط ولا تغيّر موضع القارئ الأساسي.'),
     Wrap(spacing:8,runSpacing:5,crossAxisAlignment:WrapCrossAlignment.center,children:[
       FilledButton.tonalIcon(onPressed:identity!=null&&pdfReady&&textId!=null&&!busy&&!anchorBusy?saveAnchor:null,icon:const Icon(Icons.link,size:18),label:const Text('ربط الموضع الحالي')),
       OutlinedButton.icon(onPressed:pdfReady&&textId!=null&&studioScanTarget(anchors,textId!,pdfCount)!=null?goToLinkedPdf:null,icon:const Icon(Icons.picture_as_pdf_outlined,size:17),label:const Text('المصورة المرتبطة')),
       OutlinedButton.icon(onPressed:pdfReady&&studioScanTextTarget(anchors,pdfPage,rows)!=null?goToLinkedText:null,icon:const Icon(Icons.menu_book_outlined,size:17),label:const Text('النص المرتبط')),
       TextButton.icon(onPressed:identity!=null&&pdfReady?showAnchors:null,icon:const Icon(Icons.list_alt,size:17),label:Text('الروابط (${anchors.length})')),
       TextButton.icon(onPressed:pdfReady&&textId!=null?copyPositions:null,icon:const Icon(Icons.copy,size:17),label:const Text('نسخ الموضعين')),
     ]),
     if(anchorError.isNotEmpty)Text(anchorError,style:TextStyle(color:Theme.of(context).colorScheme.error)),
     const SizedBox(height:8),
     Expanded(child:LayoutBuilder(builder:(ctx,box){
       final children=[Expanded(child:textPane()),const SizedBox(width:10,height:10),Expanded(child:pdfPane())];
       return box.maxWidth>=820?Row(crossAxisAlignment:CrossAxisAlignment.stretch,children:children):Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:children);
     })),
   ]))),
 );
}
