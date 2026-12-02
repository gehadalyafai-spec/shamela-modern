part of 'main.dart';

// Local scanned editions are selected explicitly. No metadata path is fetched as a URL.
extension ScannedBooks on _LibraryScreenState {
  void ensureScanTable(){
    if(profile==null||!profileWritable)return;
    profile!.execute('CREATE TABLE IF NOT EXISTS scan_binding (book_id INTEGER PRIMARY KEY, file_path TEXT NOT NULL, pdf_page INTEGER NOT NULL DEFAULT 1)');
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
    final initialTextPage=bookId==id?currentPageId:pageRefs[id];
    await showDialog<void>(context:parent??studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:Dialog.fullscreen(child:_ScanWorkspace(
      book:book,initialTextPage:initialTextPage,initialFile:str(binding?['file_path']),initialPdfPage:binding?['pdf_page'] as int? ?? 1,
      registered:pdfFiles(book),loadPages:listBookPages,loadText:readDisplayPage,reference:citation,
      remember:(file,page)=>rememberScan(id,file,page),readerFont:readerFont,readerSize:size,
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
 const _ScanWorkspace({required this.book,required this.initialTextPage,required this.initialFile,required this.initialPdfPage,required this.registered,required this.loadPages,required this.loadText,required this.reference,required this.remember,required this.readerFont,required this.readerSize});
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
 @override State<_ScanWorkspace> createState()=>_ScanWorkspaceState();
}
class _ScanWorkspaceState extends State<_ScanWorkspace>{
 List<Map<String,Object?>> rows=[];
 int pos=0,token=0,pdfPage=1,pdfCount=0,pdfGeneration=0;
 bool busy=false,picking=false,pdfReady=false,footOnly=false;
 String body='',textError='',pdfError='',file='';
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
     await read(ix<0?0:ix);
   }catch(e){if(mounted)setState(()=>textError='تعذر فتح النص المحلي: $e');}
 }
 Future<void> read(int index)async{
   if(index<0||index>=rows.length)return;
   final t=++token;
   final key='${widget.book['book_id']}-${rows[index]['id']}';
   setState((){pos=index;busy=true;textError='';body='';footOnly=false;});
   try{final value=await widget.loadText(key);if(mounted&&t==token)setState((){body=value.text;footOnly=value.footOnly;});}
   catch(e){if(mounted&&t==token)setState(()=>textError=str(e));}
   finally{if(mounted&&t==token)setState(()=>busy=false);}
 }
 Future<void> attach(String candidate,int startPage)async{
   final request=++pdfGeneration;
   if(!mounted)return;
   setState((){pdfError='';pdfReady=false;pdfCount=0;file='';});
   try{
     final f=File(candidate);
     if(!candidate.toLowerCase().endsWith('.pdf')||!await f.exists())throw StateError('ملف PDF غير موجود. اختر الملف من جديد.');
     // The native parser handles the actual format; this check rejects obvious non-PDFs.
     final stream=await f.open();
     try{
       final header=await stream.read(1024);
       if(!latin1.decode(header).contains('%PDF-'))throw const FormatException('الملف لا يحمل ترويسة PDF');
     }finally{await stream.close();}
     if(!mounted||request!=pdfGeneration)return;
     setState((){file=f.absolute.path;pdfPage=startPage<1?1:startPage;controller=pdfx.PdfViewerController();});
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
   final ref=widget.reference(widget.book,rows.isEmpty?null:rows[pos]);
   return Card(clipBehavior:Clip.antiAlias,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     ListTile(title:Text(footOnly?'المحتوى المتاح في الفهرس':'النص المخزن في الشاملة'),subtitle:Text(ref,maxLines:2,overflow:TextOverflow.ellipsis),trailing:IconButton(tooltip:'نسخ النص والمصدر',icon:const Icon(Icons.copy),onPressed:body.isEmpty?null:()=>Clipboard.setData(ClipboardData(text:'${footOnly?studioFootLabel+'\n':''}$body\n\n$ref')))),
     const Divider(height:1),
     Expanded(child:busy?const Center(child:CircularProgressIndicator()):SingleChildScrollView(key:ValueKey(pos),padding:const EdgeInsets.all(22),child:textError.isNotEmpty?Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[const Text('تعذر عرض النص المخزن لهذا الموضع.'),ExpansionTile(title:const Text('التفاصيل الفنية'),children:[SelectableText(textError,style:const TextStyle(fontSize:12))])]):Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[if(footOnly)const Padding(padding:EdgeInsets.only(bottom:12),child:Text(studioFootLabel)),SelectableText(body,style:TextStyle(fontFamily:widget.readerFont,fontFamilyFallback:studioArabicFallbacks,fontSize:widget.readerSize.clamp(18,34).toDouble(),height:1.8))]))),
     const Divider(height:1),
     Row(children:[TextButton(onPressed:busy||pos==0?null:()=>read(pos-1),child:const Text('السابق')),Expanded(child:TextButton(onPressed:busy||rows.isEmpty?null:jumpText,child:Text(rows.isEmpty?'—':'${pos+1} / ${rows.length}'))),TextButton(onPressed:busy||pos+1>=rows.length?null:()=>read(pos+1),child:const Text('التالي'))]),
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
     const Text('قارن الطبعة يدويًا: رقم صفحة PDF ليس بالضرورة رقم الصفحة المطبوعة. التنقل مستقل ولا يغير موضع القارئ الأساسي.'),
     const SizedBox(height:8),
     Expanded(child:LayoutBuilder(builder:(ctx,box){
       final children=[Expanded(child:textPane()),const SizedBox(width:10,height:10),Expanded(child:pdfPane())];
       return box.maxWidth>=820?Row(crossAxisAlignment:CrossAxisAlignment.stretch,children:children):Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:children);
     })),
   ]))),
 );
}
