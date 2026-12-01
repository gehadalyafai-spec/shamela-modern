import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sqlite3/sqlite3.dart' hide Row;
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;

const root = r'D:\shamela';
const green = Color(0xff234b40);
const paper = Color(0xfff8f5ed);
String path(String suffix) => '$root\\$suffix';
String str(Object? v) => v?.toString() ?? '';
String norm(String s) => s.replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '').replaceAll(RegExp('[أإآٱ]'), 'ا').replaceAll('ى','ي');
// Convert stored Shamela markup into selectable plain text without editing the index.
String readableText(String source) {
  final fragment = html.parseFragment(source);
  final out = StringBuffer();
  bool atLineStart = true;
  void append(String value) {
    if (value.isEmpty) return;
    out.write(value);
    atLineStart = value.endsWith('\n');
  }
  void boundary() {
    if (out.isNotEmpty && !atLineStart) append('\n');
  }
  const blocks = {'p', 'div', 'section', 'article', 'blockquote', 'li',
    'ul', 'ol', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'tr', 'pre'};
  void visit(dom.Node node) {
    if (node is dom.Text) {
      append(node.data);
      return;
    }
    if (node is dom.Element) {
      final tag = node.localName;
      if (tag == 'script' || tag == 'style') return;
      if (tag == 'br') { append('\n'); return; }
      if (tag == 'hr') { boundary(); return; }
      final block = blocks.contains(tag) ||
          node.attributes['data-type'] == 'title';
      if (block) boundary();
      for (final child in node.nodes) { visit(child); }
      if (tag == 'td' || tag == 'th') append(' ');
      if (block) boundary();
      return;
    }
    for (final child in node.nodes) { visit(child); }
  }
  visit(fragment);
  return out.toString().trim();
}
void main() => runApp(const LibraryApp());
class LibraryApp extends StatelessWidget {
 const LibraryApp({super.key});
 @override Widget build(BuildContext context) => MaterialApp(debugShowCheckedModeBanner:false, title:'Shamela Modern', theme:ThemeData(useMaterial3:true,colorScheme:ColorScheme.fromSeed(seedColor:green),fontFamily:'Segoe UI'),home:const Directionality(textDirection:TextDirection.rtl,child:LibraryScreen()));
}
class LibraryScreen extends StatefulWidget {
 const LibraryScreen({super.key});
 @override State<LibraryScreen> createState()=>_LibraryScreenState();
}
class _LibraryScreenState extends State<LibraryScreen> {
 List<Map<String,Object?>> books=[], categories=[], pages=[];
 Map<String,Object?>? selected;
 String query='', body='', error='', startup=''; int? category; int pos=0, ticket=0; bool loading=false, night=false; double size=24;
 String? java, jars; Directory? bridge;
 bool home=true, focus=false, showLibrary=true, ready=false;
 int order=0, tone=0;
 double spacing=1.85;
 String readerFont='Traditional Arabic';
 final searchController=TextEditingController();
 final recent=<int>[];
 final positions=<int,int>{};
 Map<int,int> counts={};
 @override void initState(){super.initState(); init();}
 Future<void> init() async {
  try {
   final db=sqlite3.open(path(r'database\master.db'),mode:OpenMode.readOnly);
   try {books=db.select('SELECT b.book_id, b.book_name, b.book_category, a.author_name FROM book b LEFT JOIN author a ON a.author_id=b.main_author ORDER BY b.book_name').map((r)=>Map<String,Object?>.from(r)).toList();categories=db.select('SELECT category_id,category_name FROM category ORDER BY category_order').map((r)=>Map<String,Object?>.from(r)).toList();} finally {db.dispose();}
   final directJava=File(path(r'app\win\64\jre\2\bin\java.exe')); final directJar=File(path(r'app\lucene\2\lucene-core-10.4.0.jar'));
   if(await directJava.exists())java=directJava.path;
   if(await directJar.exists())jars=directJar.parent.path;
   if(java==null || jars==null){await for(final item in Directory(path('app')).list(recursive:true,followLinks:false)){if(item is File){final name=item.uri.pathSegments.last.toLowerCase();if(name=='java.exe')java??=item.path;if(name=='lucene-core-10.4.0.jar')jars??=item.parent.path;}if(java!=null&&jars!=null)break;}}
   if(java==null||jars==null)throw Exception('لم يتم العثور على Java أو Lucene 10.4.0');
   bridge=await Directory.systemTemp.createTemp('shamela_modern_'); final data=await rootBundle.load('bridge/PageReader.class'); await File('${bridge!.path}\\PageReader.class').writeAsBytes(data.buffer.asUint8List(data.offsetInBytes,data.lengthInBytes));
   final totals=<int,int>{};
   for(final b in books){final id=b['book_category'];if(id is int)totals[id]=(totals[id]??0)+1;}
   if(mounted)setState((){counts=totals;ready=true;});
  }catch(e){if(mounted)setState(()=>startup='$e');}
 }
 Future<void> openBook(Map<String,Object?> b) async {
  if(!ready)return;
  final id=b['book_id'] as int;
  final t=++ticket;
  if(MediaQuery.sizeOf(context).width<1048)showLibrary=false;
  setState((){selected=b;pages=[];pos=0;body='';error='';loading=true;home=false;recent.remove(id);recent.insert(0,id);if(recent.length>12)recent.removeLast();});
  try {final id=b['book_id'] as int;final folder=(id%1000).toString().padLeft(3,'0');final file=path('database\\book\\$folder\\$id.db');final db=sqlite3.open(file,mode:OpenMode.readOnly);List<Map<String,Object?>> rows;try{rows=db.select('SELECT id,part,page FROM page ORDER BY id').map((r)=>Map<String,Object?>.from(r)).toList();}finally{db.dispose();}if(!mounted||t!=ticket)return;setState(()=>pages=rows);if(rows.isEmpty)throw Exception('لا توجد صفحات محلية');await loadPage((positions[id]??0).clamp(0,rows.length-1).toInt());}catch(e){if(mounted&&t==ticket)setState((){error='$e';loading=false;});}
 }
 Future<void> loadPage(int index) async {
  if(index<0||index>=pages.length)return;final t=++ticket;final id='${selected!['book_id']}-${pages[index]['id']}';setState((){pos=index;loading=true;error='';body='';});
  try{if(java==null||jars==null||bridge==null)throw Exception('محرك القراءة غير جاهز بعد');final result=await Process.run(java!,['-Xmx512m','-cp','${bridge!.path};$jars\\*','PageReader',path(r'database\store\page'),id],stdoutEncoding:utf8,stderrEncoding:utf8).timeout(const Duration(seconds:45));if(result.exitCode!=0)throw Exception(str(result.stderr));if(mounted&&t==ticket)setState((){body=readableText(str(result.stdout).replaceAll('\r\n','\n').replaceAll('\r','\n'));positions[selected!['book_id'] as int]=index;});}catch(e){if(mounted&&t==ticket)setState(()=>error='$e');}finally{if(mounted&&t==ticket)setState(()=>loading=false);}
 }
 @override void dispose(){searchController.dispose();final temp=bridge;if(temp!=null){try{temp.deleteSync(recursive:true);}catch(_){}}super.dispose();}

 Color get canvas=>night?const Color(0xff171e1c):const Color(0xfff3f5f1);
 Color get surface=>night?const Color(0xff232d29):Colors.white;
 Color get ink=>night?const Color(0xffecece3):const Color(0xff20362e);
 Color get muted=>night?const Color(0xffb5c2b9):const Color(0xff64736a);
 Color get line=>night?const Color(0xff3b4941):const Color(0xffe0e6df);
 Color get accent=>night?const Color(0xff9fceb0):const Color(0xff326b54);
 Color get readerPaper=>night?const Color(0xff202925):tone==1?Colors.white:const Color(0xfffaf6eb);
 Color get active=>night?const Color(0xff35483d):const Color(0xffe6efe7);
 List<Map<String,Object?>> get filtered {
   final q=norm(query.trim());
   final rows=books.where((b)=>(category==null||b['book_category']==category)&&norm('${b['book_name']} ${b['author_name']}').contains(q)).toList();
   if(order==1)rows.sort((a,b)=>str(a['author_name']).compareTo(str(b['author_name'])));
   return rows;
 }
 String get categoryName {
   for(final c in categories){if(c['category_id']==category)return str(c['category_name']);}
   return 'جميع الكتب';
 }
 void browse(int? id){setState((){category=id;home=false;focus=false;showLibrary=true;});}
 void goHome(){setState((){home=true;focus=false;});}
 Widget action(IconData icon,String tip,VoidCallback? onTap)=>IconButton(tooltip:tip,onPressed:onTap,icon:Icon(icon,color:onTap==null?muted:ink));
 Widget panel({required Widget child,EdgeInsetsGeometry? padding})=>Container(
   padding:padding,decoration:BoxDecoration(color:surface,border:Border.all(color:line),borderRadius:BorderRadius.circular(18)),clipBehavior:Clip.antiAlias,child:child);
 Widget sectionTitle(String title,{String? detail})=>Row(children:[
   Expanded(child:Text(title,style:TextStyle(fontSize:19,fontWeight:FontWeight.w700,color:ink))),
   if(detail!=null)Text(detail,style:TextStyle(fontSize:12,color:muted)),
 ]);
 @override Widget build(BuildContext context){
   return Theme(
     data:ThemeData(useMaterial3:true,brightness:night?Brightness.dark:Brightness.light,
       colorScheme:ColorScheme.fromSeed(seedColor:green,brightness:night?Brightness.dark:Brightness.light),fontFamily:'Segoe UI'),
     child:Scaffold(backgroundColor:canvas,body:SafeArea(child:Column(children:[
       topBar(),
       Expanded(child:Padding(padding:const EdgeInsets.fromLTRB(14,0,14,14),child:
         !ready?Center(child:startup.isEmpty?const CircularProgressIndicator():SelectableText('تعذر تهيئة المكتبة:\n$startup')):
         LayoutBuilder(builder:(context,box){
           final wide=box.maxWidth>=1020;
           return Row(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
             if(wide&&!focus)...[SizedBox(width:218,child:sidebar()),const SizedBox(width:12)],
             if(home)Expanded(child:dashboard())
             else ...[
               if(!focus&&showLibrary)...[
                 SizedBox(width:wide?310:box.maxWidth,child:catalog()),
                 if(wide)const SizedBox(width:12),
               ],
               if(wide||focus||!showLibrary)Expanded(child:reader()),
             ],
           ]);
         }))),
     ]))),
   );
 }
 Widget topBar()=>Container(height:70,padding:const EdgeInsets.symmetric(horizontal:20),child:Row(children:[
   Container(width:42,height:42,decoration:BoxDecoration(color:green,borderRadius:BorderRadius.circular(13)),child:const Icon(Icons.auto_stories_rounded,color:Color(0xffe8d7a9),size:25)),
   const SizedBox(width:12),
   Expanded(child:Column(mainAxisAlignment:MainAxisAlignment.center,crossAxisAlignment:CrossAxisAlignment.start,children:[
     Text('المكتبة الشاملة',style:TextStyle(color:ink,fontSize:20,fontWeight:FontWeight.bold),overflow:TextOverflow.ellipsis),
     Text('واجهة غير رسمية • 0.2.0',style:TextStyle(color:muted,fontSize:11)),
   ])),
   action(Icons.home_outlined,'الرئيسية',goHome),
   action(Icons.local_library_outlined,'تصفح المكتبة',()=>browse(category)),
   if(!home&&selected!=null)action(focus?Icons.fullscreen_exit:Icons.fullscreen,'وضع القراءة المركزة',()=>setState((){focus=!focus;})),
   action(night?Icons.light_mode_outlined:Icons.dark_mode_outlined,'تغيير المظهر',()=>setState(()=>night=!night)),
 ]));
 Widget sidebar()=>panel(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
   Padding(padding:const EdgeInsets.fromLTRB(14,18,14,8),child:Text('مساحة العمل',style:TextStyle(color:muted,fontSize:12,fontWeight:FontWeight.w600))),
   navTile('الرئيسية',Icons.home_outlined,home,goHome),
   navTile('جميع الكتب',Icons.library_books_outlined,!home&&category==null,()=>browse(null)),
   Divider(color:line,height:26),
   Padding(padding:const EdgeInsets.symmetric(horizontal:14),child:Text('الأقسام العلمية',style:TextStyle(color:muted,fontSize:12,fontWeight:FontWeight.w600))),
   const SizedBox(height:8),
   Expanded(child:ListView.builder(padding:const EdgeInsets.only(bottom:8),itemCount:categories.length,itemBuilder:(context,i){
     final c=categories[i];final id=c['category_id'] as int;
     return navTile(str(c['category_name']),Icons.folder_outlined,!home&&category==id,()=>browse(id),count:counts[id]??0);
   })),
   Padding(padding:const EdgeInsets.all(14),child:Row(children:[Icon(Icons.offline_pin_outlined,color:accent,size:18),const SizedBox(width:7),Expanded(child:Text('مكتبة محلية • قراءة فقط',style:TextStyle(fontSize:11,color:muted)))])),
 ]));
 Widget navTile(String name,IconData icon,bool selected,VoidCallback callback,{int? count})=>Padding(padding:const EdgeInsets.symmetric(horizontal:7,vertical:2),child:Material(color:selected?active:surface,borderRadius:BorderRadius.circular(10),child:ListTile(
   dense:true,visualDensity:VisualDensity.compact,contentPadding:const EdgeInsets.symmetric(horizontal:9),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(10)),leading:Icon(icon,color:selected?accent:muted,size:19),
   title:Text(name,maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(color:ink,fontSize:13,fontWeight:selected?FontWeight.w700:FontWeight.w400)),
   trailing:count==null?null:Text('$count',style:TextStyle(fontSize:10,color:muted)),onTap:callback,
 )));
 Widget searchField({bool fromHome=false})=>TextField(controller:searchController,onChanged:(v)=>setState(()=>query=v),onSubmitted:(_){if(fromHome)browse(null);},
   decoration:InputDecoration(hintText:'ابحث عن كتاب أو مؤلف',hintStyle:TextStyle(color:muted,fontSize:13),prefixIcon:Icon(Icons.search,color:accent),
     suffixIcon:query.isEmpty?null:IconButton(tooltip:'مسح البحث',icon:const Icon(Icons.close,size:18),onPressed:(){searchController.clear();setState(()=>query='');}),
     filled:true,fillColor:canvas,contentPadding:const EdgeInsets.symmetric(vertical:14,horizontal:12),border:OutlineInputBorder(borderRadius:BorderRadius.circular(12),borderSide:BorderSide.none)));
 Widget dashboard(){
   final recentBooks=<Map<String,Object?>>[];
   for(final id in recent){for(final b in books){if(b['book_id']==id){recentBooks.add(b);break;}}}
   final all=categories.toList()..sort((a,b)=>(counts[b['category_id']]??0).compareTo(counts[a['category_id']]??0));
   return panel(child:SingleChildScrollView(padding:const EdgeInsets.all(24),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Container(padding:const EdgeInsets.all(24),decoration:BoxDecoration(borderRadius:BorderRadius.circular(20),gradient:const LinearGradient(colors:[Color(0xff183e33),Color(0xff34694f)])),
       child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
         const Text('مكتبتك العلمية',style:TextStyle(color:Color(0xffe4d5a6),fontSize:14)),
         const SizedBox(height:8),
         const Text('عالم من المعرفة بين يديك',style:TextStyle(color:Colors.white,fontSize:29,fontWeight:FontWeight.bold)),
         const SizedBox(height:10),
         const Text('تصفح كتب التراث الإسلامي واقرأ من مكتبتك الأصلية دون اتصال بالإنترنت.',style:TextStyle(color:Color(0xffd5e4d9),fontSize:14,height:1.6)),
         const SizedBox(height:20),
         Wrap(spacing:10,runSpacing:10,children:[heroStat('${books.length}','سجل كتاب'),heroStat('${categories.length}','قسم علمي'),heroStat('محلي','مصدر البيانات')]),
       ])),
     const SizedBox(height:22),
     Row(children:[Expanded(child:searchField(fromHome:true)),const SizedBox(width:8),FilledButton(onPressed:()=>browse(null),child:const Text('بحث'))]),
     const SizedBox(height:26),
     if(recentBooks.isNotEmpty)...[
       sectionTitle('أكمل القراءة',detail:'خلال هذه الجلسة'),
       const SizedBox(height:12),
       Wrap(spacing:10,runSpacing:10,children:recentBooks.take(6).map((b)=>SizedBox(width:235,child:bookCard(b))).toList()),
       const SizedBox(height:26),
     ],
     sectionTitle('الأقسام العلمية',detail:'${all.length} قسمًا'),
     const SizedBox(height:14),
     LayoutBuilder(builder:(context,bounds){
       final n=bounds.maxWidth>=860?4:bounds.maxWidth>=600?3:bounds.maxWidth>=360?2:1;
       final w=(bounds.maxWidth-12*(n-1))/n;
       return Wrap(spacing:12,runSpacing:12,children:all.map((c){
         final id=c['category_id'] as int;
         return SizedBox(width:w,child:Material(color:canvas,borderRadius:BorderRadius.circular(14),child:InkWell(borderRadius:BorderRadius.circular(14),onTap:(){searchController.clear();query='';browse(id);},child:Padding(padding:const EdgeInsets.all(15),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
           Icon(Icons.folder_copy_outlined,color:accent,size:24),const SizedBox(height:13),
           Text(str(c['category_name']),style:TextStyle(color:ink,fontWeight:FontWeight.w600,fontSize:14),maxLines:2,overflow:TextOverflow.ellipsis),
           const SizedBox(height:5),Text('${counts[id]??0} كتاب',style:TextStyle(color:muted,fontSize:12)),
         ])))));
       }).toList());
     }),
   ])));
 }
 Widget heroStat(String value,String label)=>Container(width:125,padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:Colors.white.withAlpha(22),borderRadius:BorderRadius.circular(12)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(value,style:const TextStyle(color:Colors.white,fontSize:20,fontWeight:FontWeight.bold)),Text(label,style:const TextStyle(color:Color(0xffd5e4d9),fontSize:12))]));
 Widget bookCard(Map<String,Object?> b)=>Material(color:canvas,borderRadius:BorderRadius.circular(13),child:InkWell(borderRadius:BorderRadius.circular(13),onTap:()=>openBook(b),child:Padding(padding:const EdgeInsets.all(12),child:Row(children:[
   Container(width:44,height:59,decoration:BoxDecoration(color:green,borderRadius:BorderRadius.circular(7)),child:const Icon(Icons.menu_book_rounded,color:Color(0xffe8d7a9))),
   const SizedBox(width:10),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
     Text(str(b['book_name']),maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(color:ink,fontWeight:FontWeight.w600)),
     Text(str(b['author_name']),maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:muted,fontSize:12)),
   ])),
 ]))));
 Widget catalog(){
   final rows=filtered;
   return panel(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Padding(padding:const EdgeInsets.all(15),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       sectionTitle('الكتب',detail:'${rows.length} نتيجة'),const SizedBox(height:12),searchField(),const SizedBox(height:10),
       DropdownButton<int?>(isExpanded:true,value:category,items:[const DropdownMenuItem<int?>(value:null,child:Text('جميع الكتب')), ...categories.map((c)=>DropdownMenuItem<int?>(value:c['category_id'] as int,child:Text(str(c['category_name']),overflow:TextOverflow.ellipsis)))],onChanged:(v)=>setState(()=>category=v)),
       Row(children:[Expanded(child:Text('ترتيب حسب',style:TextStyle(color:muted,fontSize:12))),DropdownButton<int>(value:order,items:const [DropdownMenuItem(value:0,child:Text('اسم الكتاب')),DropdownMenuItem(value:1,child:Text('المؤلف'))],onChanged:(v){if(v!=null)setState(()=>order=v);})]),
     ])),
     Divider(height:1,color:line),
     Expanded(child:rows.isEmpty?Center(child:Text('لا توجد نتائج',style:TextStyle(color:muted))):ListView.builder(padding:const EdgeInsets.all(8),itemCount:rows.length,itemBuilder:(context,i){
       final b=rows[i];final chosen=selected?['book_id']==b['book_id'];
       return Padding(padding:const EdgeInsets.only(bottom:4),child:Material(color:chosen?active:surface,borderRadius:BorderRadius.circular(11),child:ListTile(shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(11)),leading:Icon(Icons.menu_book_outlined,color:accent),title:Text(str(b['book_name']),maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(fontSize:14,fontWeight:chosen?FontWeight.w700:FontWeight.w500,color:ink)),subtitle:Text(str(b['author_name']),maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:muted,fontSize:12)),onTap:(){if(MediaQuery.sizeOf(context).width<1048)setState(()=>showLibrary=false);openBook(b);})));
     })),
   ]));
 }
 Future<void> jump() async {
   if(pages.isEmpty||loading)return;
   final max=pages.length;
   String input='${pos+1}';
   String? validation;
   final target=await showDialog<int>(context:context,builder:(context)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(context,change)=>AlertDialog(
     title:const Text('الانتقال إلى صفحة'),
     content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       Text('ترتيب الصفحة داخل الكتاب: من 1 إلى $max، وليس رقم صفحة الطبعة.'),
       const SizedBox(height:16),
       TextFormField(initialValue:input,autofocus:true,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:'ترتيب الصفحة',errorText:validation),onChanged:(v)=>input=v),
     ]),
     actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('إلغاء')),FilledButton(onPressed:(){
       var value=input.trim();const arabic='٠١٢٣٤٥٦٧٨٩';const persian='۰۱۲۳۴۵۶۷۸۹';
       for(var i=0;i<10;i++){value=value.replaceAll(arabic[i],'$i').replaceAll(persian[i],'$i');}
       final n=int.tryParse(value);if(n==null||n<1||n>max){change(()=>validation='أدخل رقمًا ضمن النطاق');return;}Navigator.pop(context,n-1);
     },child:const Text('انتقال'))],
   ))));
   if(mounted&&target!=null)await loadPage(target);
 }
 Widget reader(){
   final page=pages.isEmpty?null:pages[pos];
   return Container(decoration:BoxDecoration(color:readerPaper,border:Border.all(color:line),borderRadius:BorderRadius.circular(18)),clipBehavior:Clip.antiAlias,child:Column(children:[
     Padding(padding:const EdgeInsets.fromLTRB(16,14,16,9),child:Row(children:[
       Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
         Text(str(selected?['book_name']??'اختر كتابًا'),maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(color:ink,fontSize:20,fontWeight:FontWeight.bold)),
         if(selected!=null)Text(str(selected?['author_name']),style:TextStyle(color:muted,fontSize:12)),
       ])),
       if(!focus)action(Icons.view_sidebar_outlined,'إظهار أو إخفاء قائمة الكتب',()=>setState(()=>showLibrary=!showLibrary)),
       action(focus?Icons.fullscreen_exit:Icons.fullscreen,'قراءة مركزة',()=>setState(()=>focus=!focus)),
     ])),
     Divider(color:line,height:1),
     if(selected!=null)Padding(padding:const EdgeInsets.symmetric(horizontal:12,vertical:5),child:Wrap(alignment:WrapAlignment.start,crossAxisAlignment:WrapCrossAlignment.center,spacing:4,runSpacing:4,children:[
       action(Icons.text_decrease,'تصغير الخط',()=>setState(()=>size=(size-2).clamp(16,44).toDouble())),
       Text('${size.toInt()}',style:TextStyle(color:muted,fontSize:12)),
       action(Icons.text_increase,'تكبير الخط',()=>setState(()=>size=(size+2).clamp(16,44).toDouble())),
       PopupMenuButton<String>(tooltip:'خط القراءة',icon:Icon(Icons.font_download_outlined,color:ink),onSelected:(v)=>setState(()=>readerFont=v),itemBuilder:(_)=>const [PopupMenuItem(value:'Traditional Arabic',child:Text('Traditional Arabic')),PopupMenuItem(value:'Arial',child:Text('Arial')),PopupMenuItem(value:'Tahoma',child:Text('Tahoma'))]),
       PopupMenuButton<double>(tooltip:'تباعد الأسطر',icon:Icon(Icons.format_line_spacing,color:ink),onSelected:(v)=>setState(()=>spacing=v),itemBuilder:(_)=>const [PopupMenuItem(value:1.5,child:Text('متقارب')),PopupMenuItem(value:1.85,child:Text('متوسط')),PopupMenuItem(value:2.2,child:Text('واسع'))]),
       action(Icons.palette_outlined,'التبديل بين الورقي والأبيض',()=>setState((){night=false;tone=1-tone;})),
       action(Icons.copy_outlined,'نسخ النص مع المصدر',body.isEmpty?null:() async {await Clipboard.setData(ClipboardData(text:'$body\n\n${selected!['book_name']} — ${selected!['author_name']}، الجزء ${page?['part']??'غير محدد'}، الصفحة ${page?['page']??'غير محددة'}'));if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('تم نسخ النص مع المصدر')));}),
     ])),
     Divider(color:line,height:1),
     Expanded(child:loading?const Center(child:CircularProgressIndicator()):error.isNotEmpty?SingleChildScrollView(padding:const EdgeInsets.all(24),child:SelectableText('تعذرت قراءة الصفحة:\n$error',style:TextStyle(color:ink))):selected==null?Center(child:Column(mainAxisSize:MainAxisSize.min,children:[Icon(Icons.auto_stories_outlined,size:55,color:muted),const SizedBox(height:14),Text('اختر كتابًا لبدء القراءة',style:TextStyle(color:ink,fontSize:20))])):SingleChildScrollView(key:ValueKey('${selected?['book_id']}-$pos'),padding:const EdgeInsets.symmetric(horizontal:28,vertical:34),child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:880),child:SizedBox(width:double.infinity,child:SelectableText(body.isEmpty?'لا يوجد نص معروض في هذه الصفحة.':body,textAlign:TextAlign.start,style:TextStyle(fontSize:size,height:spacing,color:ink,fontFamily:readerFont))))))),
     Divider(color:line,height:1),
     Padding(padding:const EdgeInsets.symmetric(horizontal:10,vertical:8),child:Row(children:[
       TextButton.icon(onPressed:!loading&&pos>0?()=>loadPage(pos-1):null,icon:const Icon(Icons.chevron_right),label:const Text('السابق')),
       Expanded(child:TextButton(onPressed:pages.isEmpty||loading?null:jump,child:Text(page==null?'—':'${pos+1} / ${pages.length}\n${page['part']==null?'':'ج ${page['part']} • '}ص ${page['page']??'—'}',textAlign:TextAlign.center,style:TextStyle(fontSize:12,color:ink)))),
       TextButton.icon(onPressed:!loading&&pos+1<pages.length?()=>loadPage(pos+1):null,icon:const Icon(Icons.chevron_left),label:const Text('التالي')),
     ])),
     if(pages.isNotEmpty)LinearProgressIndicator(value:(pos+1)/pages.length,minHeight:3,color:accent,backgroundColor:line),
   ]));
 }
}
