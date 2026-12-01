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
   if(mounted)setState((){});
   final initial=books.where((b)=>b['book_id']==21821);if(mounted&&selected==null&&initial.isNotEmpty)await openBook(initial.first);
  }catch(e){if(mounted)setState(()=>startup='$e');}
 }
 Future<void> openBook(Map<String,Object?> b) async {
  final t=++ticket;setState((){selected=b;pages=[];pos=0;body='';error='';loading=true;});
  try {final id=b['book_id'] as int;final folder=(id%1000).toString().padLeft(3,'0');final file=path('database\\book\\$folder\\$id.db');final db=sqlite3.open(file,mode:OpenMode.readOnly);List<Map<String,Object?>> rows;try{rows=db.select('SELECT id,part,page FROM page ORDER BY id').map((r)=>Map<String,Object?>.from(r)).toList();}finally{db.dispose();}if(!mounted||t!=ticket)return;setState(()=>pages=rows);if(rows.isEmpty)throw Exception('لا توجد صفحات محلية');await loadPage(0);}catch(e){if(mounted&&t==ticket)setState((){error='$e';loading=false;});}
 }
 Future<void> loadPage(int index) async {
  if(index<0||index>=pages.length)return;final t=++ticket;final id='${selected!['book_id']}-${pages[index]['id']}';setState((){pos=index;loading=true;error='';body='';});
  try{if(java==null||jars==null||bridge==null)throw Exception('محرك القراءة غير جاهز بعد');final result=await Process.run(java!,['-Xmx512m','-cp','${bridge!.path};$jars\\*','PageReader',path(r'database\store\page'),id],stdoutEncoding:utf8,stderrEncoding:utf8).timeout(const Duration(seconds:45));if(result.exitCode!=0)throw Exception(str(result.stderr));if(mounted&&t==ticket)setState(()=>body=readableText(str(result.stdout).replaceAll('\r\n','\n').replaceAll('\r','\n')));}catch(e){if(mounted&&t==ticket)setState(()=>error='$e');}finally{if(mounted&&t==ticket)setState(()=>loading=false);}
 }
 @override void dispose(){final temp=bridge;if(temp!=null){try{temp.deleteSync(recursive:true);}catch(_){}}super.dispose();}
 @override Widget build(BuildContext context){final filtered=books.where((b)=>(category==null||b['book_category']==category)&&norm('${b['book_name']} ${b['author_name']}').contains(norm(query))).toList();final ink=night?const Color(0xffe9e5d9):const Color(0xff292e29);final page=pages.isEmpty?null:pages[pos];return Scaffold(backgroundColor:paper,body:Row(children:[SizedBox(width:305,child:Material(color:green,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[const SizedBox(height:30),const ListTile(leading:Icon(Icons.auto_stories_outlined,color:Colors.white,size:34),title:Text('المكتبة الشاملة',style:TextStyle(color:Colors.white,fontSize:23,fontWeight:FontWeight.bold)),subtitle:Text('واجهة تجريبية غير رسمية',style:TextStyle(color:Colors.white70))),const Padding(padding:EdgeInsets.all(18),child:Text('الأقسام العلمية',style:TextStyle(color:Colors.white70,fontSize:14))),Expanded(child:ListView(children:[categoryTile('جميع الكتب',null),...categories.map((c)=>categoryTile(str(c['category_name']),c['category_id'] as int))])),Padding(padding:const EdgeInsets.all(18),child:Text('${books.length} سجل كتاب • قراءة محلية',style:const TextStyle(color:Colors.white70)))]))),Expanded(flex:3,child:Material(color:Colors.white,child:Column(children:[Padding(padding:const EdgeInsets.fromLTRB(18,30,18,12),child:TextField(onChanged:(v)=>setState(()=>query=v),decoration:InputDecoration(hintText:'ابحث عن كتاب أو مؤلف',prefixIcon:const Icon(Icons.search),filled:true,fillColor:paper,border:OutlineInputBorder(borderRadius:BorderRadius.circular(14),borderSide:BorderSide.none)))),Padding(padding:const EdgeInsets.all(10),child:Text('${filtered.length} نتيجة')),Expanded(child:ListView.builder(itemCount:filtered.length,itemBuilder:(context,i){final b=filtered[i];return ListTile(selected:selected?['book_id']==b['book_id'],selectedTileColor:const Color(0xffe7eee8),leading:const Icon(Icons.menu_book_outlined,color:green),title:Text(str(b['book_name']),maxLines:2,overflow:TextOverflow.ellipsis),subtitle:Text(str(b['author_name']),maxLines:1,overflow:TextOverflow.ellipsis),onTap:()=>openBook(b));}))]))),Expanded(flex:6,child:Container(color:night?const Color(0xff222b29):paper,child:Column(children:[Container(padding:const EdgeInsets.all(18),decoration:BoxDecoration(border:Border(bottom:BorderSide(color:ink.withAlpha(35)))),child:Row(children:[Expanded(child:Text(str(selected?['book_name']??'اختر كتابًا'),style:TextStyle(color:ink,fontSize:22,fontWeight:FontWeight.w600),maxLines:2)),IconButton(tooltip:'الوضع الليلي',onPressed:()=>setState(()=>night=!night),icon:Icon(night?Icons.light_mode_outlined:Icons.dark_mode_outlined,color:ink)),IconButton(tooltip:'تصغير الخط',onPressed:()=>setState(()=>size=(size-2).clamp(16,40).toDouble()),icon:Icon(Icons.text_decrease,color:ink)),IconButton(tooltip:'تكبير الخط',onPressed:()=>setState(()=>size=(size+2).clamp(16,40).toDouble()),icon:Icon(Icons.text_increase,color:ink)),IconButton(tooltip:'نسخ النص مع المصدر',onPressed:body.isEmpty?null:()=>Clipboard.setData(ClipboardData(text:'$body\n\n${selected!['book_name']} — الجزء ${page?['part']??'غير محدد'}، الصفحة ${page?['page']??'غير محددة'}')),icon:Icon(Icons.copy,color:ink))])),if(startup.isNotEmpty)Padding(padding:const EdgeInsets.all(12),child:SelectableText(startup,style:const TextStyle(color:Colors.red))),Expanded(child:loading?const Center(child:CircularProgressIndicator()):error.isNotEmpty?SingleChildScrollView(padding:const EdgeInsets.all(25),child:SelectableText('تعذرت قراءة الصفحة:\n$error',style:TextStyle(color:ink))):SingleChildScrollView(key:ValueKey('${selected?['book_id']}-$pos'),padding:const EdgeInsets.symmetric(horizontal:38,vertical:35),child:SelectableText(body.isEmpty?'اختر كتابًا من المكتبة لبدء القراءة.':body,textAlign:TextAlign.start,style:TextStyle(fontSize:size,height:1.9,color:ink,fontFamily:'Traditional Arabic')))),Container(padding:const EdgeInsets.all(12),decoration:BoxDecoration(border:Border(top:BorderSide(color:ink.withAlpha(35)))),child:Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[TextButton.icon(onPressed:!loading&&pos>0?()=>loadPage(pos-1):null,icon:const Icon(Icons.chevron_right),label:const Text('السابق')),Text(page==null?'—':'${pos+1} / ${pages.length}  •  صفحة ${page['page']??'—'}${page['part']==null?'':'  •  جزء ${page['part']}'}',style:TextStyle(color:ink)),TextButton.icon(onPressed:!loading&&pos+1<pages.length?()=>loadPage(pos+1):null,icon:const Icon(Icons.chevron_left),label:const Text('التالي'))]))])))]));}
 Widget categoryTile(String name,int? id)=>ListTile(dense:true,selected:category==id,selectedTileColor:Colors.white.withAlpha(35),title:Text(name,style:const TextStyle(color:Colors.white)),leading:const Icon(Icons.folder_outlined,color:Colors.white70,size:19),onTap:()=>setState(()=>category=id));
}
