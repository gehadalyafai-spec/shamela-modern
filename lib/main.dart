import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart' as pdfx;
import 'package:file_selector/file_selector.dart' as fs;
import 'package:sqlite3/sqlite3.dart' hide Row;
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;

part 'workspace.dart';
part 'research_tools.dart';
part 'advanced_search.dart';
part 'scanned_reader.dart';
part 'manuscript.dart';
part 'navigation_tools.dart';
part 'science_hub.dart';

const root = String.fromEnvironment('SHAMELA_ROOT', defaultValue: r'D:\shamela');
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
 final readingTrail=<Map<String,Object?>>[];
 final positions=<int,int>{};
 Map<int,int> counts={};
 final byId=<int,Map<String,Object?>>{};
 Database? coverDatabase;
 final coverIds=<int>{};
 final coverCache=<int,Uint8List>{};
 String coverStatus='';
 static const lecturesId=-6;
 final localFileStatus=<int,bool>{};
 bool localOnly=false;
 int get lectureCount=>books.where((b)=>b['book_type']==6).length;
 bool inCategory(Map<String,Object?> b,int? id){
   if(id==null)return true;
   if(id==lecturesId)return b['book_type']==6;
   final legacy=legacyGroup(id);
   return legacy==null?b['book_category']==id:legacy.matches(b);
 }
 bool catalogLocal(Map<String,Object?> b)=>localFileStatus[b['book_id']]??((b['major_ondisk'] as int? ?? 0)>0);

 final favorites=<int>{};
 final pageRefs=<int,int>{};
 final tabs=<int>[];
 final saved=<Map<String,dynamic>>[];
 String selectedQuote='';
 final projects=<Map<String,dynamic>>[];
 final searchHistory=<String>[];
 final pageCache=<String,String>{};
 bool favoritesOnly=false;
 bool profileWritable=true;
 List<Map<String,Object?>> tocRows=[];
 Database? profile;
 String profileError='', researchError='', highlight='';
 bool researchReady=false,scopedReady=false;
 String scopedError='';
 // Local personal data is deliberately separate from the original library.
 void restoreProfile(){
   try{
     final base=Platform.environment['LOCALAPPDATA']??Directory.systemTemp.path;
     final folder=Directory('$base\\ShamelaModern');folder.createSync(recursive:true);
     final normalized=root.replaceAll('/','\\').replaceFirst(RegExp(r'\\+$'),'').toLowerCase();
     var suffix='';
     if(normalized!=r'd:\shamela'){
       var h=2166136261;
       for(final c in normalized.codeUnits){h=((h^c)*16777619)&0xffffffff;}
       suffix='-${h.toRadixString(16)}';
     }
     profile=sqlite3.open('${folder.path}\\profile$suffix.db');
     profile!.execute('CREATE TABLE IF NOT EXISTS preferences (id INTEGER PRIMARY KEY, data TEXT NOT NULL)');
     final rows=profile!.select('SELECT data FROM preferences WHERE id=1');
     if(rows.isEmpty)return;
     final state=jsonDecode(rows.first['data'] as String) as Map<String,dynamic>;
     recent.addAll((state['recent'] as List? ?? []).whereType<int>().where(byId.containsKey).take(12));
     favorites.addAll((state['favorites'] as List? ?? []).whereType<int>().where(byId.containsKey));
     final refs=state['pageRefs'];if(refs is Map){for(final entry in refs.entries){final key=int.tryParse(str(entry.key));if(key!=null&&entry.value is int)pageRefs[key]=entry.value as int;}}
     for(final item in (state['saved'] as List? ?? [])){if(item is Map&&item['book'] is int&&item['pageId'] is int)saved.add(Map<String,dynamic>.from(item));}
     for(final item in (state['projects'] as List? ?? [])){if(item is Map&&item['id'] is String&&item['name'] is String)projects.add(Map<String,dynamic>.from(item));}
     searchHistory.addAll((state['searchHistory'] as List? ?? []).whereType<String>().take(20));
     night=state['night']==true;
     tone=state['tone']==1?1:0;
     if(state['fontSize'] is num)size=(state['fontSize'] as num).clamp(16,44).toDouble();
     if(state['spacing'] is num)spacing=(state['spacing'] as num).clamp(1.4,2.4).toDouble();
     if(['Traditional Arabic','Arial','Tahoma'].contains(state['font']))readerFont=state['font'] as String;
   }catch(e){profileWritable=false;profileError='تعذر تحميل البيانات الشخصية: $e';}
 }
 void persist(){
   try{
     if(!profileWritable)return;
     if(profile==null){if(profileError.isEmpty)profileError='التخزين المحلي غير متاح';return;}
     profile!.execute('INSERT OR REPLACE INTO preferences(id,data) VALUES(1,?)',[jsonEncode({
       'recent':recent,'favorites':favorites.toList(),'pageRefs':pageRefs.map((k,v)=>MapEntry('$k',v)),
       'saved':saved,'projects':projects,'searchHistory':searchHistory,'night':night,'tone':tone,'fontSize':size,'spacing':spacing,'font':readerFont,
     })]);
   }catch(e){profileError='تعذر حفظ البيانات الشخصية: $e';}
 }
 // State updates from extension-based tools must enter through this State member.
 void refreshState(VoidCallback change){if(mounted)setState(change);}
 void setting(VoidCallback change){if(!mounted)return;refreshState(change);persist();}
 void notice(String text){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(text)));}
 int? get bookId=>selected?['book_id'] as int?;
 int? get currentPageId=>pages.isEmpty?null:pages[pos]['id'] as int?;
 String citation(Map<String,Object?> b, Map<String,Object?>? page)=>'${b['book_name']} — ${b['author_name']}، الجزء ${page?['part']??'غير محدد'}، الصفحة ${page?['page']??'غير محددة'}';

 @override void initState(){super.initState(); init();}
 Future<void> init() async {
  try {
   final db=sqlite3.open(path(r'database\master.db'),mode:OpenMode.readOnly);
   try {books=db.select('SELECT b.book_id, b.book_name, b.book_category, b.main_author, b.group_id, b.cover_ondisk, b.pdf_ondisk, a.author_name, a.death_text, a.death_number, b.book_type, b.printed, b.pdf_links, b.major_ondisk FROM book b LEFT JOIN author a ON a.author_id=b.main_author ORDER BY b.book_name').map((r)=>Map<String,Object?>.from(r)).toList();categories=db.select('SELECT category_id,category_name FROM category ORDER BY category_order').map((r)=>Map<String,Object?>.from(r)).toList();} finally {db.dispose();}
   final directJava=File(path(r'app\win\64\jre\2\bin\java.exe')); final directJar=File(path(r'app\lucene\2\lucene-core-10.4.0.jar'));
   if(await directJava.exists())java=directJava.path;
   if(await directJar.exists())jars=directJar.parent.path;
   if(java==null || jars==null){await for(final item in Directory(path('app')).list(recursive:true,followLinks:false)){if(item is File){final name=item.uri.pathSegments.last.toLowerCase();if(name=='java.exe')java??=item.path;if(name=='lucene-core-10.4.0.jar')jars??=item.parent.path;}if(java!=null&&jars!=null)break;}}
   if(java==null||jars==null)throw Exception('لم يتم العثور على Java أو Lucene 10.4.0');
   bridge=await Directory.systemTemp.createTemp('shamela_modern_'); final data=await rootBundle.load('bridge/PageReader.class'); await File('${bridge!.path}\\PageReader.class').writeAsBytes(data.buffer.asUint8List(data.offsetInBytes,data.lengthInBytes));
   try {
     final packed=await rootBundle.loadString('bridge/ResearchReader.class.gz.b64');
     final bytes=gzip.decode(base64Decode(packed.trim()));
     if(bytes.length!=8181)throw FormatException('Unexpected research helper length');
     await File('${bridge!.path}\\ResearchReader.class').writeAsBytes(bytes);
     researchReady=true;
   }catch(e){researchError='تعذر تجهيز مساعد البحث: $e';}
   try{
     final packed=await rootBundle.loadString('bridge/ScopedReader.class.gz.b64');
     final bytes=gzip.decode(base64Decode(packed.trim()));
     if(bytes.length!=4805)throw const FormatException('Unexpected scoped helper length');
     await File('${bridge!.path}\\ScopedReader.class').writeAsBytes(bytes);
     scopedReady=researchReady;
   }catch(e){scopedError='تعذر تجهيز البحث المتقدم: $e';}
   for(final b in books){byId[b['book_id'] as int]=b;}
   initCovers();
   restoreProfile();
   final totals=<int,int>{};
   for(final b in books){final id=b['book_category'];if(id is int)totals[id]=(totals[id]??0)+1;}
   categories.removeWhere((c)=>c['category_name']=='#'&&(totals[c['category_id']]??0)==0);
   if(mounted)setState((){counts=totals;ready=true;});
  }catch(e){if(mounted)setState(()=>startup='$e');}
 }
 Future<void> openBook(Map<String,Object?> b,{int? targetPage,String? searchTerm}) async {
  if(!ready)return;
  final id=b['book_id'] as int;
  final t=++ticket;
  if(MediaQuery.sizeOf(context).width<1048)showLibrary=false;
  setState((){selectedQuote='';selected=b;pages=[];tocRows=[];pos=0;body='';error='';loading=true;home=false;highlight=searchTerm??'';recent.remove(id);recent.insert(0,id);if(recent.length>12)recent.removeLast();if(!tabs.contains(id))tabs.add(id);});persist();
  try {final id=b['book_id'] as int;final folder=(id%1000).toString().padLeft(3,'0');final file=path('database\\book\\$folder\\$id.db');final exists=await File(file).exists();if(!mounted||t!=ticket)return;setState(()=>localFileStatus[id]=exists);if(!exists)throw Exception('ملف هذا الكتاب غير موجود محليًا. حدّث الكتب أو نزّل الكتاب من برنامج الشاملة الرسمي ثم أعد تشغيل البرنامج.');final db=sqlite3.open(file,mode:OpenMode.readOnly);List<Map<String,Object?>> rows;List<Map<String,Object?>> headings=[];try{rows=db.select('SELECT id,part,page FROM page ORDER BY id').map((r)=>Map<String,Object?>.from(r)).toList();try{headings=db.select('SELECT id,page,parent FROM title ORDER BY id').map((r)=>Map<String,Object?>.from(r)).toList();}catch(_){} }finally{db.dispose();}if(!mounted||t!=ticket)return;setState((){pages=rows;tocRows=headings;});if(rows.isEmpty)throw Exception('لا توجد صفحات محلية');final wanted=targetPage??pageRefs[id];final ix=wanted==null?-1:rows.indexWhere((r)=>r['id']==wanted);if(targetPage!=null&&ix<0)throw Exception('لم يتم العثور على الصفحة المطلوبة في ملف الكتاب المحلي');await loadPage(ix>=0?ix:0);}catch(e){if(mounted&&t==ticket)setState((){error='$e';loading=false;});}
 }
 Future<void> loadPage(int index) async {
  if(index<0||index>=pages.length)return;final t=++ticket;final id='${selected!['book_id']}-${pages[index]['id']}';setState((){selectedQuote='';pos=index;loading=true;error='';body='';});
  try{if(java==null||jars==null||bridge==null)throw Exception('محرك القراءة غير جاهز بعد');final text=await readPageText(id);if(mounted&&t==ticket)setState((){body=text;positions[selected!['book_id'] as int]=index;pageRefs[selected!['book_id'] as int]=pages[index]['id'] as int;rememberReading();});if(mounted&&t==ticket)persist();}catch(e){if(mounted&&t==ticket)setState(()=>error='$e');}finally{if(mounted&&t==ticket)setState(()=>loading=false);}
 }
 @override void dispose(){searchController.dispose();coverDatabase?.dispose();coverCache.clear();profile?.dispose();final temp=bridge;if(temp!=null){try{temp.deleteSync(recursive:true);}catch(_){}}super.dispose();}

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
   final rows=books.where((b)=>(!favoritesOnly||favorites.contains(b['book_id']))&&inCategory(b,category)&&(!localOnly||catalogLocal(b))&&norm('${b['book_name']} ${b['author_name']}').contains(q)).toList();
   if(order==1)rows.sort((a,b)=>str(a['author_name']).compareTo(str(b['author_name'])));
   if(order==2)rows.sort((a,b)=>(int.tryParse(str(a['death_number']))??999999).compareTo(int.tryParse(str(b['death_number']))??999999));
   return rows;
 }
 String get categoryName {
   if(category==lecturesId)return 'المحاضرات المفرغة والدروس';
   final legacy=legacyGroup(category);if(legacy!=null)return legacy.name;
   for(final c in categories){if(c['category_id']==category)return str(c['category_name']);}
   return 'جميع الكتب';
 }
 void browse(int? id){setState((){category=id;favoritesOnly=false;localOnly=false;home=false;focus=false;showLibrary=true;});}
 void browseCollection(int? id){searchController.clear();query='';browse(id);}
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
     child:CallbackShortcuts(bindings:desktopShortcuts(),child:Focus(autofocus:true,child:Scaffold(backgroundColor:canvas,body:SafeArea(child:Column(children:[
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
     ]))))),
   );
 }
 Widget topBar()=>Container(height:70,padding:const EdgeInsets.symmetric(horizontal:20),child:Row(children:[
   Container(width:42,height:42,decoration:BoxDecoration(color:green,borderRadius:BorderRadius.circular(13)),child:const Icon(Icons.auto_stories_rounded,color:Color(0xffe8d7a9),size:25)),
   const SizedBox(width:12),
   Expanded(child:Column(mainAxisAlignment:MainAxisAlignment.center,crossAxisAlignment:CrossAxisAlignment.start,children:[
     Text('المكتبة الشاملة',style:TextStyle(color:ink,fontSize:20,fontWeight:FontWeight.bold),overflow:TextOverflow.ellipsis),
     Text('واجهة غير رسمية • 0.9.0',style:TextStyle(color:muted,fontSize:11)),
   ])),
   action(Icons.search,'الوصول السريع — Ctrl+K',ready?showCommandPalette:null),
   action(Icons.home_outlined,'الرئيسية',goHome),
   action(Icons.local_library_outlined,'تصفح المكتبة',()=>browse(category)),
   action(Icons.manage_search,'البحث في النصوص',ready?()=>textSearch():null),
   if(MediaQuery.sizeOf(context).width>=860)action(Icons.bookmarks_outlined,'محفوظاتي',ready?showSaved:null),
   if(MediaQuery.sizeOf(context).width>=860)action(Icons.folder_special_outlined,'مشروعات البحوث',ready?showProjects:null),
   if(MediaQuery.sizeOf(context).width>=860)action(Icons.compare_arrows,'مقارنة كتابين',ready?showComparison:null),
   if(!home&&selected!=null)action(focus?Icons.fullscreen_exit:Icons.fullscreen,'وضع القراءة المركزة',()=>setState((){focus=!focus;})),
   if(MediaQuery.sizeOf(context).width>=720)action(night?Icons.light_mode_outlined:Icons.dark_mode_outlined,'تغيير المظهر',()=>setting(()=>night=!night)),
   PopupMenuButton<String>(tooltip:'أدوات البرنامج',icon:Icon(Icons.more_vert,color:ink),onSelected:(v){if(v=='shortcuts')showShortcutHelp();if(v=='diagnostics')showDiagnostics();if(v=='history')showReadingTrail();if(v=='theme')setting(()=>night=!night);},itemBuilder:(_)=>[const PopupMenuItem(value:'shortcuts',child:Text('اختصارات لوحة المفاتيح')),const PopupMenuItem(value:'diagnostics',child:Text('تشخيص البرنامج')),PopupMenuItem(value:'history',enabled:ready,child:const Text('سجل مواضع القراءة')),const PopupMenuItem(value:'theme',child:Text('تغيير المظهر'))]),
 ]));
 Widget sidebar()=>panel(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
   Expanded(child:ListView(padding:EdgeInsets.zero,children:[
   Padding(padding:const EdgeInsets.fromLTRB(14,18,14,8),child:Text('مساحة العمل',style:TextStyle(color:muted,fontSize:12,fontWeight:FontWeight.w600))),
   navTile('الرئيسية',Icons.home_outlined,home,goHome),
   navTile('جميع الكتب',Icons.library_books_outlined,!home&&category==null,()=>browseCollection(null)),
   navTile('تصنيفات الشاملة القديمة',Icons.account_tree_outlined,legacyGroup(category)!=null&&!home,showLegacyCatalog),
   navTile('المحاضرات المفرغة',Icons.record_voice_over_outlined,!home&&category==lecturesId,()=>browseCollection(lecturesId),count:lectureCount),
   navTile('البحث النصي',Icons.manage_search,false,()=>textSearch()),
   navTile('بوابة القرآن والتفسير',Icons.menu_book_outlined,false,()=>showScienceHub('quran')),
   navTile('بوابة الحديث وعلومه',Icons.auto_stories_outlined,false,()=>showScienceHub('hadith')),
   navTile('المحفوظات',Icons.bookmarks_outlined,false,showSaved),
   navTile('مشروعات البحوث',Icons.folder_special_outlined,false,showProjects,count:projects.length),
   navTile('مقارنة كتابين',Icons.compare_arrows,false,showComparison),
   navTile('فحص اكتمال المكتبة',Icons.fact_check_outlined,false,showLibraryAudit),
   navTile('سجل مواضع القراءة',Icons.history,false,showReadingTrail),
   Divider(color:line,height:26),
   Padding(padding:const EdgeInsets.symmetric(horizontal:14),child:Text('الأقسام العلمية',style:TextStyle(color:muted,fontSize:12,fontWeight:FontWeight.w600))),
   const SizedBox(height:8),
   for(final c in categories)navTile(str(c['category_name']),Icons.folder_outlined,!home&&category==c['category_id'],()=>browseCollection(c['category_id'] as int),count:counts[c['category_id']]??0),
   ])),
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
     const SizedBox(height:16),
     Wrap(spacing:10,runSpacing:10,children:[
       OutlinedButton.icon(onPressed:()=>textSearch(),icon:const Icon(Icons.manage_search),label:const Text('بحث في نصوص الكتب')),
       OutlinedButton.icon(onPressed:showProjects,icon:const Icon(Icons.folder_special_outlined),label:const Text('مشروعات البحوث')),
       OutlinedButton.icon(onPressed:()=>showScienceHub('quran'),icon:const Icon(Icons.menu_book_outlined),label:const Text('القرآن والتفسير')),
       OutlinedButton.icon(onPressed:()=>showScienceHub('hadith'),icon:const Icon(Icons.auto_stories_outlined),label:const Text('الحديث وعلومه')),
       OutlinedButton.icon(onPressed:()=>showScienceHub('language'),icon:const Icon(Icons.translate),label:const Text('اللغة والمعاجم')),
       OutlinedButton.icon(onPressed:chooseManuscript,icon:const Icon(Icons.edit_document),label:const Text('محرر البحوث')),
       OutlinedButton.icon(onPressed:showComparison,icon:const Icon(Icons.compare_arrows),label:const Text('مقارنة كتابين')),
       OutlinedButton.icon(onPressed:showSaved,icon:const Icon(Icons.bookmarks_outlined),label:Text('المحفوظات (${saved.length})')),
     ]),
     const SizedBox(height:16),
     Material(color:active,borderRadius:BorderRadius.circular(16),child:ListTile(
       contentPadding:const EdgeInsets.all(16),leading:Icon(Icons.record_voice_over_outlined,color:accent,size:32),
       title:Text('المحاضرات المفرغة والدروس',style:TextStyle(color:ink,fontWeight:FontWeight.bold,fontSize:18)),
       subtitle:Text('$lectureCount سجلًا من الدروس والشروح بحسب نوع المحتوى في قاعدة الشاملة',style:TextStyle(color:muted)),
       trailing:Icon(Icons.chevron_left,color:accent),onTap:()=>browseCollection(lecturesId))),
     const SizedBox(height:10),
     Wrap(spacing:10,runSpacing:10,children:[
       OutlinedButton.icon(onPressed:showLegacyCatalog,icon:const Icon(Icons.account_tree_outlined),label:const Text('تصنيفات الشاملة القديمة')),
       OutlinedButton.icon(onPressed:showVisualLibrary,icon:const Icon(Icons.grid_view),label:Text('رفوف الكتب • ${coverIds.length} غلاف أصلي')),
       OutlinedButton.icon(onPressed:restoreResearchBackup,icon:const Icon(Icons.restore),label:const Text('استيراد نسخة احتياطية')),
       OutlinedButton.icon(onPressed:backupResearch,icon:const Icon(Icons.backup_outlined),label:const Text('نسخة احتياطية')),
       OutlinedButton.icon(onPressed:showScanLibrary,icon:const Icon(Icons.picture_as_pdf_outlined),label:const Text('الكتب المصورة')),
       OutlinedButton.icon(onPressed:showLibraryAudit,icon:const Icon(Icons.fact_check_outlined),label:const Text('فحص اكتمال المكتبة')),
       OutlinedButton.icon(onPressed:showAuthorIndex,icon:const Icon(Icons.people_outline),label:const Text('فهرس المؤلفين')),
     ]),
     if(profileError.isNotEmpty)Padding(padding:const EdgeInsets.only(top:12),child:Text(profileError,style:TextStyle(color:muted))),
     const SizedBox(height:26),
     if(recentBooks.isNotEmpty)...[
       sectionTitle('أكمل القراءة',detail:'آخر مواضع محفوظة'),
       const SizedBox(height:12),
       Wrap(spacing:10,runSpacing:10,children:recentBooks.take(6).map((b)=>SizedBox(width:235,child:bookCard(b))).toList()),
       const SizedBox(height:26),
     ],
     if(favorites.isNotEmpty)...[
       sectionTitle('كتبي المفضلة',detail:'${favorites.length} كتاب'),
       const SizedBox(height:12),
       Wrap(spacing:10,runSpacing:10,children:favorites.where(byId.containsKey).take(12).map((id)=>SizedBox(width:235,child:bookCard(byId[id]!))).toList()),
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
   SizedBox(width:44,height:59,child:coverArt(b,compact:true)),
   const SizedBox(width:10),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
     Text(str(b['book_name']),maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(color:ink,fontWeight:FontWeight.w600)),
     Text(str(b['author_name']),maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:muted,fontSize:12)),
   ])),
 ]))));
 Widget catalog(){
   final rows=filtered;
   return panel(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Padding(padding:const EdgeInsets.all(15),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       sectionTitle(categoryName,detail:'${rows.length} نتيجة'),const SizedBox(height:12),searchField(),const SizedBox(height:10),
       TextButton.icon(onPressed:showLegacyCatalog,icon:const Icon(Icons.account_tree_outlined),label:const Text('تصنيفات الشاملة القديمة')),
       if(legacyGroup(category)!=null)Text(legacyGroup(category)!.description,style:TextStyle(color:muted,fontSize:11)),
       DropdownButton<int?>(isExpanded:true,value:category,items:[const DropdownMenuItem<int?>(value:null,child:Text('جميع الكتب')), const DropdownMenuItem<int?>(value:lecturesId,child:Text('المحاضرات المفرغة والدروس')), if(legacyGroup(category)!=null)DropdownMenuItem<int?>(value:category,child:Text(categoryName,overflow:TextOverflow.ellipsis)), ...categories.map((c)=>DropdownMenuItem<int?>(value:c['category_id'] as int,child:Text(str(c['category_name']),overflow:TextOverflow.ellipsis)))],onChanged:(v)=>setState(()=>category=v)),
       Row(children:[Expanded(child:Text('ترتيب حسب',style:TextStyle(color:muted,fontSize:12))),DropdownButton<int>(value:order,items:const [DropdownMenuItem(value:0,child:Text('اسم الكتاب')),DropdownMenuItem(value:1,child:Text('المؤلف')),DropdownMenuItem(value:2,child:Text('تاريخ الوفاة'))],onChanged:(v){if(v!=null)setState(()=>order=v);})]),
     ])),
     Padding(padding:const EdgeInsets.symmetric(horizontal:12),child:Wrap(spacing:6,runSpacing:4,children:[
       FilterChip(label:const Text('المفضلة فقط'),selected:favoritesOnly,onSelected:(v)=>setState(()=>favoritesOnly=v)),
       FilterChip(label:const Text('المتاح محليًا بحسب الفهرس أو الفحص'),selected:localOnly,onSelected:(v)=>setState(()=>localOnly=v)),
     ])),
     Divider(height:1,color:line),
     Expanded(child:rows.isEmpty?Center(child:Text('لا توجد نتائج',style:TextStyle(color:muted))):ListView.builder(padding:const EdgeInsets.all(8),itemCount:rows.length,itemBuilder:(context,i){
       final b=rows[i];final chosen=selected?['book_id']==b['book_id'];
       return Padding(padding:const EdgeInsets.only(bottom:4),child:Material(color:chosen?active:surface,borderRadius:BorderRadius.circular(11),child:ListTile(shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(11)),leading:coverIds.contains(b['book_id'])?SizedBox(width:30,height:42,child:coverArt(b,compact:true)):Icon(b['book_type']==6?Icons.record_voice_over_outlined:Icons.menu_book_outlined,color:accent),title:Text(str(b['book_name']),maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(fontSize:14,fontWeight:chosen?FontWeight.w700:FontWeight.w500,color:ink)),subtitle:Text('${str(b['author_name'])}${catalogLocal(b)?'':' • غير متاح محليًا بحسب الفهرس أو الفحص'}',maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(color:muted,fontSize:12)),onTap:(){if(MediaQuery.sizeOf(context).width<1048)setState(()=>showLibrary=false);openBook(b);})));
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
     if(tabs.isNotEmpty&&!focus)tabStrip(),
     Padding(padding:const EdgeInsets.fromLTRB(16,14,16,9),child:Row(children:[
       if(!focus&&selected!=null&&coverIds.contains(bookId))...[
         InkWell(onTap:()=>showCover(selected!),child:SizedBox(width:34,height:47,child:coverArt(selected!,compact:true))),const SizedBox(width:10),
       ],
       Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
         Text(str(selected?['book_name']??'اختر كتابًا'),maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(color:ink,fontSize:20,fontWeight:FontWeight.bold)),
         if(selected!=null)Text(str(selected?['author_name']),style:TextStyle(color:muted,fontSize:12)),
       ])),
       if(!focus)action(Icons.view_sidebar_outlined,'إظهار أو إخفاء قائمة الكتب',()=>setState(()=>showLibrary=!showLibrary)),
       action(focus?Icons.fullscreen_exit:Icons.fullscreen,'قراءة مركزة',()=>setState(()=>focus=!focus)),
       if(bookId!=null)action(favorites.contains(bookId)?Icons.star:Icons.star_border,'إضافة الكتاب أو إزالته من المفضلة',toggleFavorite),
     ])),
     Divider(color:line,height:1),
     if(selected!=null)Padding(padding:const EdgeInsets.symmetric(horizontal:12,vertical:5),child:Wrap(alignment:WrapAlignment.start,crossAxisAlignment:WrapCrossAlignment.center,spacing:4,runSpacing:4,children:[
       action(Icons.text_decrease,'تصغير الخط',()=>setting(()=>size=(size-2).clamp(16,44).toDouble())),
       Text('${size.toInt()}',style:TextStyle(color:muted,fontSize:12)),
       action(Icons.text_increase,'تكبير الخط',()=>setting(()=>size=(size+2).clamp(16,44).toDouble())),
       PopupMenuButton<String>(tooltip:'خط القراءة',icon:Icon(Icons.font_download_outlined,color:ink),onSelected:(v)=>setting(()=>readerFont=v),itemBuilder:(_)=>const [PopupMenuItem(value:'Traditional Arabic',child:Text('Traditional Arabic')),PopupMenuItem(value:'Arial',child:Text('Arial')),PopupMenuItem(value:'Tahoma',child:Text('Tahoma'))]),
       PopupMenuButton<double>(tooltip:'تباعد الأسطر',icon:Icon(Icons.format_line_spacing,color:ink),onSelected:(v)=>setting(()=>spacing=v),itemBuilder:(_)=>const [PopupMenuItem(value:1.5,child:Text('متقارب')),PopupMenuItem(value:1.85,child:Text('متوسط')),PopupMenuItem(value:2.2,child:Text('واسع'))]),
       action(Icons.palette_outlined,'التبديل بين الورقي والأبيض',()=>setting((){night=false;tone=1-tone;})),
       action(Icons.format_list_bulleted,'فهرس الكتاب',loading||pages.isEmpty?null:showToc),
       action(Icons.manage_search,'بحث داخل الكتاب',()=>textSearch(inBook:true)),
       action(Icons.travel_explore,'البحث عن النص المحدد في علوم أخرى',loading||body.isEmpty?null:researchSelection),
       action(Icons.bookmark_add_outlined,'حفظ الصفحة والفائدة',loading||body.isEmpty?null:savePage),
       action(Icons.format_quote,'حفظ آخر نص محدد في هذه الصفحة',loading||body.isEmpty?null:saveSelection),
       action(Icons.numbers,'الانتقال برقم الجزء والصفحة المطبوعة',loading||pages.isEmpty?null:jumpPrinted),
       action(Icons.notes_outlined,'الحواشي',loading||body.isEmpty?null:showFootnotes),
       action(Icons.compare_arrows,'مقارنة مع كتاب آخر',loading||body.isEmpty?null:showComparison),
       action(Icons.info_outline,'بيانات الكتاب',showBookDetails),
       action(Icons.picture_as_pdf_outlined,'عرض المصورة بجانب النص',()=>showScannedBook(selected!)),
       action(Icons.find_in_page_outlined,'بحث في الصفحة',loading||body.isEmpty?null:findOnPage),
       action(Icons.history,'سجل المواضع — Ctrl+Shift+H',showReadingTrail),
       action(Icons.copy_outlined,'نسخ النص مع المصدر',body.isEmpty?null:() async {await Clipboard.setData(ClipboardData(text:'$body\n\n${selected!['book_name']} — ${selected!['author_name']}، الجزء ${page?['part']??'غير محدد'}، الصفحة ${page?['page']??'غير محددة'}'));if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('تم نسخ النص مع المصدر')));}),
     ])),
     Divider(color:line,height:1),
     Expanded(child:loading?const Center(child:CircularProgressIndicator()):error.isNotEmpty?SingleChildScrollView(padding:const EdgeInsets.all(24),child:SelectableText('تعذرت قراءة الصفحة:\n$error',style:TextStyle(color:ink))):selected==null?Center(child:Column(mainAxisSize:MainAxisSize.min,children:[Icon(Icons.auto_stories_outlined,size:55,color:muted),const SizedBox(height:14),Text('اختر كتابًا لبدء القراءة',style:TextStyle(color:ink,fontSize:20))])):SingleChildScrollView(key:ValueKey('${selected?['book_id']}-$pos'),padding:const EdgeInsets.symmetric(horizontal:28,vertical:34),child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:880),child:SizedBox(width:double.infinity,child:SelectableText.rich(marked(body.isEmpty?'لا يوجد نص معروض في هذه الصفحة.':body,highlight,TextStyle(fontSize:size,height:spacing,color:ink,fontFamily:readerFont)),textAlign:TextAlign.start,onSelectionChanged:(selection,_) {if(selection.isValid&&!selection.isCollapsed&&selection.start>=0&&selection.end<=body.length){selectedQuote=body.substring(selection.start,selection.end);}})))))),
     Divider(color:line,height:1),
     Padding(padding:const EdgeInsets.symmetric(horizontal:10,vertical:8),child:Row(children:[
       TextButton.icon(onPressed:!loading&&pos>0?()=>loadPage(pos-1):null,icon:const Icon(Icons.chevron_right),label:const Text('السابق')),
       Expanded(child:TextButton(onPressed:pages.isEmpty||loading?null:jump,child:Text(page==null?'—':'${pos+1} / ${pages.length}\n${page['part']==null?'':'ج ${page['part']} • '}ص ${page['page']??'—'}',textAlign:TextAlign.center,style:TextStyle(fontSize:12,color:ink)))),
       TextButton.icon(onPressed:!loading&&pos+1<pages.length?()=>loadPage(pos+1):null,icon:const Icon(Icons.chevron_left),label:const Text('التالي')),
     ])),
     if(error.isNotEmpty&&selected!=null&&!loading)TextButton.icon(onPressed:()=>pages.isEmpty?openBook(selected!):loadPage(pos),icon:const Icon(Icons.refresh),label:const Text('إعادة محاولة القراءة')),
     if(pages.isNotEmpty)LinearProgressIndicator(value:(pos+1)/pages.length,minHeight:3,color:accent,backgroundColor:line),
   ]));
 }

 void toggleFavorite(){
   final id=bookId;if(id==null)return;
   setState((){if(!favorites.remove(id))favorites.add(id);});persist();
   notice(favorites.contains(id)?'أضيف الكتاب إلى المفضلة':'أزيل الكتاب من المفضلة');
 }
 Widget tabStrip()=>Container(color:canvas,height:42,child:ListView.separated(scrollDirection:Axis.horizontal,padding:const EdgeInsets.all(4),itemCount:tabs.length,separatorBuilder:(_,__)=>const SizedBox(width:4),itemBuilder:(context,i){
   final id=tabs[i];final b=byId[id]!;final chosen=id==bookId;
   return Material(color:chosen?active:surface,borderRadius:BorderRadius.circular(8),child:Row(mainAxisSize:MainAxisSize.min,children:[
     InkWell(onTap:()=>openBook(b),child:Padding(padding:const EdgeInsets.symmetric(horizontal:10),child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:165),child:Text(str(b['book_name']),maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(fontSize:12,color:ink,fontWeight:chosen?FontWeight.w700:FontWeight.w400))))),
     IconButton(tooltip:'إغلاق الكتاب',icon:Icon(Icons.close,size:15,color:muted),visualDensity:VisualDensity.compact,onPressed:(){
       final activeBook=id==bookId;setState(()=>tabs.remove(id));
       if(activeBook){if(tabs.isNotEmpty){openBook(byId[tabs.last]!);}else{ticket++;setState((){selected=null;pages=[];tocRows=[];body='';error='';loading=false;home=true;focus=false;});}}
     }),
   ]));
 }));
 Future<Map<String,dynamic>> research(String index,String mode,String scope,String query,int limit) async {
   if(!researchReady||java==null||bridge==null||jars==null)throw Exception(researchError.isEmpty?'مساعد البحث غير جاهز':researchError);
   final process=await Process.start(java!,['-Xmx512m','-cp','${bridge!.path};$jars\\*','ResearchReader',path('database\\store\\$index'),mode,scope,query,'$limit']);
   try{
     final output=process.stdout.transform(utf8.decoder).join();
     final errors=process.stderr.transform(utf8.decoder).join();
     final results=await Future.wait<Object>([output,errors,process.exitCode]).timeout(const Duration(seconds:65));
     if(results[2]!=0)throw Exception(results[1]);
     final rows=<Map<String,String>>[];int? count;
     for(final line in LineSplitter.split(results[0] as String)){
       final parts=line.split('\t');
       if(parts.length==2&&parts[0]=='TOTAL'){count=int.tryParse(parts[1]);continue;}
       if(parts.length!=3||!RegExp(r'^\d+-\d+$').hasMatch(parts[0]))continue;
       rows.add({'id':parts[0],'body':utf8.decode(base64Decode(parts[1])),'foot':utf8.decode(base64Decode(parts[2]))});
     }
     if(count==null)throw const FormatException('Missing result count');
     return {'count':count,'rows':rows};
   }on TimeoutException{process.kill();throw Exception('انتهت مهلة البحث. حاول بعبارة أكثر تحديدًا.');}catch(_){process.kill();rethrow;}
 }
 TextSpan marked(String text,String query,TextStyle style){
   if(query.trim().isEmpty)return TextSpan(text:text,style:style);
   String fold(String s)=>norm(s).replaceAll('ة','ه').replaceAll('ؤ','و').replaceAll('ی','ي');
   final terms=fold(query).split(RegExp(r'[\s،.؛:!?؟«»()]+')).where((v)=>v.isNotEmpty).toSet();
   if(terms.isEmpty)return TextSpan(text:text,style:style);
   final spans=<TextSpan>[];int last=0;
   for(final m in RegExp(r'[\u0621-\u065F\u0670-\u06EDa-zA-Z0-9]+').allMatches(text)){
     if(!terms.contains(fold(m.group(0)!)))continue;
     if(m.start>last)spans.add(TextSpan(text:text.substring(last,m.start)));
     spans.add(TextSpan(text:m.group(0),style:const TextStyle(backgroundColor:Color(0xffefd58a),color:Color(0xff29271e),fontWeight:FontWeight.w600)));
     last=m.end;
   }
   if(last<text.length)spans.add(TextSpan(text:text.substring(last)));
   return TextSpan(style:style,children:spans);
 }
 String excerpt(String text,String term){
   final words=norm(term).trim().split(RegExp(r'\s+'));
   final first=words.isEmpty?'':words.first;
   int source=0;int hit=-1;
   if(first.isNotEmpty){for(final m in RegExp(r'\S+').allMatches(text)){if(norm(m.group(0)!).contains(first)){hit=m.start;break;}}}
   if(hit>100)source=hit-100;
   final end=(source+420).clamp(0,text.length).toInt();
   return '${source>0?'… ':''}${text.substring(source,end)}${end<text.length?' …':''}';
 }
 Future<void> textSearch({bool inBook=false,Set<int>? initialBooks,String initialTerm='',String initialMode='phrase'}) async {
   final scopeBook=selected;
   String term=initialTerm,mode=['phrase','all','any'].contains(initialMode)?initialMode:'phrase',scope=initialBooks==null&&inBook&&scopeBook!=null?str(scopeBook['book_id']):'';
   int limit=100, resultIndex=0;
   String submittedMode='',submittedScope='';
   bool titlesOnly=false, submittedTitles=false;
   Set<int>? chosenBooks=initialBooks==null?null:Set<int>.of(initialBooks),submittedBooks;
   String exclude='',submittedExclude='';
   final scopeChoices=<String,Map<String,Object?>>{if(scopeBook!=null)str(scopeBook['book_id']):scopeBook};
   String message='',submittedTerm='',resultFilter='';int? total;int? resultCategory;bool busy=false;int generation=0;
   List<Map<String,String>> results=[];
   await showDialog<void>(context:context,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
     Future<void> run({bool more=false})async{
       if((more?submittedTerm:term).trim().isEmpty||busy)return;
       final token=++generation;final input=more?submittedTerm:term.trim();final queryMode=more?submittedMode:mode;final queryScope=more?submittedScope:scope;
       final useTitles=more?submittedTitles:titlesOnly;
       final ids=more?submittedBooks:chosenBooks==null?(queryScope.isEmpty?null:<int>{int.parse(queryScope)}):Set<int>.of(chosenBooks!);
       final omitted=more?submittedExclude:exclude.trim();
       final nextLimit=more?(limit+100).clamp(100,500).toInt():100;
       change((){busy=true;message='';if(!more){results=[];total=null;resultFilter='';resultCategory=null;}submittedTerm=input;submittedMode=queryMode;submittedScope=queryScope;submittedTitles=useTitles;submittedBooks=ids;submittedExclude=omitted;});
       if(!more){searchHistory.remove(input);searchHistory.insert(0,input);if(searchHistory.length>20)searchHistory.removeLast();persist();}
       try{final data=ids==null&&omitted.isEmpty?await research(useTitles?'title':'page',queryMode,'',input,nextLimit):ids!=null&&ids.length==1&&omitted.isEmpty?await research(useTitles?'title':'page',queryMode,ids.first.toString(),input,nextLimit):await scopedResearch(useTitles?'title':'page',queryMode,ids,input,omitted,nextLimit);
         if(!ctx.mounted||token!=generation)return;
         change((){total=data['count'] as int;results=(data['rows'] as List).cast<Map<String,String>>();limit=nextLimit;});
       }catch(e){if(ctx.mounted&&token==generation)change(()=>message='تعذر البحث: $e');}
       finally{if(ctx.mounted&&token==generation)change(()=>busy=false);}
     }
     final shown=results.where((r){
       final b=byId[int.tryParse(r['id']!.split('-').first)];
       return (resultCategory==null||b?['book_category']==resultCategory)&&norm('${b?['book_name']??''} ${b?['author_name']??''}').contains(norm(resultFilter));
     }).toList();
     return AlertDialog(title:const Text('البحث في نصوص المكتبة'),content:SizedBox(width:860,height:520,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       TextFormField(initialValue:term,autofocus:true,enabled:!busy,decoration:const InputDecoration(labelText:'العبارة أو الكلمات',prefixIcon:Icon(Icons.search)),onChanged:(v){term=v;},onFieldSubmitted:(_)=>run(),key:ValueKey('search-input-$resultIndex')),
       const SizedBox(height:10),
       Wrap(spacing:16,runSpacing:8,crossAxisAlignment:WrapCrossAlignment.center,children:[
         DropdownButton<String>(value:mode,items:const [DropdownMenuItem(value:'phrase',child:Text('عبارة مرتبة')),DropdownMenuItem(value:'all',child:Text('جميع الكلمات')),DropdownMenuItem(value:'any',child:Text('أي كلمة'))],onChanged:busy?null:(v){if(v!=null)change(()=>mode=v);}),
         DropdownButton<String>(value:scope,items:[DropdownMenuItem(value:'',child:Text(chosenBooks==null?'جميع الكتب':'نطاق مخصص')),for(final entry in scopeChoices.entries)DropdownMenuItem(value:entry.key,child:Text(str(entry.value['book_name']).length>30?'${str(entry.value['book_name']).substring(0,30)}…':str(entry.value['book_name'])))],onChanged:busy?null:(v){if(v!=null)change((){scope=v;chosenBooks=null;});}),
         OutlinedButton.icon(onPressed:busy?null:()async{final b=await chooseBook(ctx);if(b!=null&&ctx.mounted)change((){final id=str(b['book_id']);scopeChoices[id]=b;scope=id;chosenBooks=null;});},icon:const Icon(Icons.menu_book),label:const Text('تحديد كتاب')),
         OutlinedButton.icon(onPressed:busy?null:()async{final ids=await chooseSearchScope(ctx,chosenBooks??(scope.isEmpty?<int>{}:<int>{int.parse(scope)}));if(ids!=null&&ctx.mounted)change((){chosenBooks=ids;scope='';});},icon:const Icon(Icons.checklist),label:Text(chosenBooks==null?'اختيار عدة كتب وأقسام':'${chosenBooks!.length} كتابًا محددًا')),
         FilterChip(label:const Text('عناوين الأبواب'),selected:titlesOnly,onSelected:busy?null:(v)=>change(()=>titlesOnly=v)),
         FilledButton.icon(onPressed:busy?null:()=>run(),icon:const Icon(Icons.search),label:const Text('بحث')),
       ]),
       const SizedBox(height:10),
       TextFormField(enabled:!busy,decoration:const InputDecoration(labelText:'استبعاد أي من هذه الكلمات (اختياري)',prefixIcon:Icon(Icons.remove_circle_outline)),onChanged:(v)=>exclude=v),
       if(busy)const LinearProgressIndicator(),
       if(message.isNotEmpty)SelectableText(message,style:const TextStyle(color:Colors.red)),
       if(searchHistory.isNotEmpty&&!busy&&total==null)SizedBox(height:40,child:ListView(scrollDirection:Axis.horizontal,children:searchHistory.take(8).map((q)=>Padding(padding:const EdgeInsetsDirectional.only(end:6),child:ActionChip(label:Text(q.length>32?'${q.substring(0,32)}…':q),onPressed:()=>change((){term=q;resultIndex++;})))).toList())),
       if(total!=null)Padding(padding:const EdgeInsets.symmetric(vertical:8),child:Text('$total ${submittedTitles?'عنوانًا':'صفحة'} مطابقة في الفهرس • عرض ${results.length} نتيجة (حتى 500)${submittedBooks==null?' • جميع الكتب':' • نطاق ${submittedBooks!.length} كتاب'}')),
       if(total!=null&&results.length<total!&&limit<500)Align(alignment:AlignmentDirectional.centerStart,child:TextButton.icon(onPressed:busy?null:()=>run(more:true),icon:const Icon(Icons.expand_more),label:const Text('تحميل 100 نتيجة إضافية'))),
       if(total!=null)Wrap(spacing:12,runSpacing:6,crossAxisAlignment:WrapCrossAlignment.center,children:[SizedBox(width:265,child:TextFormField(key:ValueKey('result-$generation'),initialValue:resultFilter,decoration:const InputDecoration(hintText:'تصفية النتائج المحمّلة بالكتاب أو المؤلف'),onChanged:(v)=>change(()=>resultFilter=v))),SizedBox(width:240,child:DropdownButton<int?>(isExpanded:true,value:resultCategory,items:[const DropdownMenuItem<int?>(value:null,child:Text('كل أقسام النتائج المحمّلة')), ...categories.map((c)=>DropdownMenuItem<int?>(value:c['category_id'] as int,child:Text(str(c['category_name']),overflow:TextOverflow.ellipsis)))],onChanged:(v)=>change(()=>resultCategory=v))),Text('${shown.length} نتيجة بعد التصفية')]),
       Expanded(child:ListView.separated(itemCount:shown.length,separatorBuilder:(_,__)=>const Divider(),itemBuilder:(_,i){
         final r=shown[i];final parts=r['id']!.split('-');final b=byId[int.tryParse(parts.first)];final hitId=int.parse(parts.last);
         final pageId=submittedTitles?titlePageId(int.parse(parts.first),hitId):hitId;
         final ref=b==null||pageId==null?null:pageMeta(b['book_id'] as int,pageId);
         final snippet=excerpt(readableText(r['body']??''),submittedTerm);
         return ListTile(leading:const Icon(Icons.article_outlined),title:Text(b==null?'كتاب غير معروف (${parts.first})':str(b['book_name']),style:const TextStyle(fontWeight:FontWeight.w700)),subtitle:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
           Text('${b?['author_name']??''} • ${ref==null?'معرف الموضع $hitId':'ج ${ref['part']??'—'} • ص ${ref['page']??'—'}'}',style:const TextStyle(fontSize:12)),
           const SizedBox(height:6),Text.rich(marked(snippet,submittedTerm,const TextStyle(fontSize:16,height:1.6)),maxLines:5,overflow:TextOverflow.ellipsis),
         ]),trailing:IconButton(tooltip:'معاينة الصفحة دون إغلاق البحث',icon:const Icon(Icons.visibility_outlined),onPressed:b==null||pageId==null||busy?null:()=>previewHit(ctx,b,pageId,ref,submittedTerm)),onTap:b==null||pageId==null||busy?null:(){Navigator.pop(dialog);openBook(b,targetPage:pageId,searchTerm:submittedTerm);});
       })),
     ])),actions:[TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إغلاق'))]);
   })));
 }
 Future<void> showToc()async{
   final id=bookId;if(id==null)return;
   final rows=List<Map<String,Object?>>.from(tocRows);
   final pageList=List<Map<String,Object?>>.from(pages);
   if(rows.isEmpty){notice('لا يتوفر فهرس لهذا الكتاب');return;}
   final labels=<int,String>{};String warning='';bool busy=true;
   bool started=false;String filter='';
   final parents=<int,Object?>{for(final row in rows) (row['id'] as int):row['parent']};
   int depth(int id){var level=0;final visited=<int>{};Object? p=parents[id];while(p is int&&p>0&&visited.add(p)&&level<6){level++;p=parents[p];}return level;}
   await showDialog<void>(context:context,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
     if(!started){started=true;Future<void>(()async{
       try{final result=await research('title','titles','$id','',5000);if(!ctx.mounted)return;
         final hits=(result['rows'] as List).cast<Map<String,String>>();
         change((){for(final hit in hits){final key=int.parse(hit['id']!.split('-').last);labels[key]=readableText(hit['body']??'');}if((result['count'] as int)>hits.length)warning='بعض العناوين لم تُحمّل؛ تظهر روابط الصفحات المتاحة.';});
       }catch(e){if(ctx.mounted)change(()=>warning='تعذر قراءة نص العناوين: $e');}
       finally{if(ctx.mounted)change(()=>busy=false);}
     });}
     final shown=rows.where((r)=>filter.trim().isEmpty||norm(labels[r['id']]??'').contains(norm(filter))).toList();
     return AlertDialog(title:const Text('فهرس الكتاب'),content:SizedBox(width:620,height:520,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       if(busy)const LinearProgressIndicator(),
       if(warning.isNotEmpty)Text(warning),
       TextField(decoration:const InputDecoration(hintText:'ابحث في عناوين الأبواب',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>filter=v)),
       const SizedBox(height:8),
       Expanded(child:ListView.builder(itemCount:shown.length,itemBuilder:(_,i){final r=shown[i];final ix=pageList.indexWhere((p)=>p['id']==r['page']);final title=labels[r['id']]??'عنوان غير محمّل • معرف ${r['id']}';
         return Padding(padding:EdgeInsetsDirectional.only(start:depth(r['id'] as int)*12.0),child:ListTile(dense:true,leading:const Icon(Icons.segment),title:Text(title),subtitle:ix<0?null:Text('صفحة ${pageList[ix]['page']??'—'}'),onTap:ix<0?null:(){Navigator.pop(dialog);if(bookId==id)loadPage(ix);}));
       })),
     ])),actions:[TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إغلاق'))]);
   })));
 }
 Future<void> showFootnotes()async{
   final id=bookId,pg=currentPageId;if(id==null||pg==null)return;
   if(!researchReady){notice(researchError.isEmpty?'مساعد البحث غير جاهز':researchError);return;}
   final future=research('page','page','$id-$pg','',1);
   await showDialog<void>(context:context,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(title:const Text('حواشي الصفحة'),content:SizedBox(width:690,height:420,child:FutureBuilder<Map<String,dynamic>>(future:future,builder:(context,snap){
     if(snap.hasError)return SingleChildScrollView(child:SelectableText('تعذرت قراءة الحواشي:\n${snap.error}'));
     if(!snap.hasData)return const Center(child:CircularProgressIndicator());
     final hits=(snap.data!['rows'] as List).cast<Map<String,String>>();
     if(hits.length!=1||hits.first['id']!='$id-$pg')return const Text('تعذر مطابقة الصفحة في الفهرس');
     final foot=readableText(hits.first['foot']??'');
     return SingleChildScrollView(child:SelectableText(foot.isEmpty?'لا توجد حاشية مخزنة لهذه الصفحة.':foot,style:TextStyle(fontSize:22,height:1.8,fontFamily:readerFont)));
   })),actions:[TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إغلاق'))])));
 }
 Future<void> savePage()async{
   final id=bookId,pg=currentPageId;
   if(id==null||pg==null||body.isEmpty||loading)return;
   await saveCaptured(selected!,pg,body,citation(selected!,pages[pos]),context);
 }
 Future<void> showSaved()async{
   String filter='';
   await showDialog<void>(context:context,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change)=>AlertDialog(
     title:const Text('محفوظاتي ومفضلاتي'),
     content:SizedBox(width:750,height:500,child:ListView(children:[
       Text('الكتب المفضلة (${favorites.length})',style:const TextStyle(fontSize:17,fontWeight:FontWeight.bold)),
       if(favorites.isEmpty)const Padding(padding:EdgeInsets.all(12),child:Text('أضف كتابًا إلى المفضلة من قارئ الكتب.')),
       for(final id in favorites.where(byId.containsKey))ListTile(leading:const Icon(Icons.star_outline),title:Text(str(byId[id]!['book_name'])),subtitle:Text(str(byId[id]!['author_name'])),trailing:IconButton(tooltip:'إزالة من المفضلة',icon:const Icon(Icons.close),onPressed:(){setState(()=>favorites.remove(id));persist();change((){});}),onTap:(){Navigator.pop(dialog);openBook(byId[id]!);}),
       const Divider(),
       Text('الفوائد المحفوظة (${saved.length})',style:const TextStyle(fontSize:17,fontWeight:FontWeight.bold)),
       TextField(decoration:const InputDecoration(hintText:'البحث في الفوائد والملاحظات',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>filter=v)),
       if(saved.isEmpty)const Padding(padding:EdgeInsets.all(12),child:Text('احفظ صفحة مع ملاحظتك من القارئ.')),
       for(final item in saved.where((x)=>norm('${x['title']??''} ${x['citation']} ${x['text']} ${x['note']}').contains(norm(filter))))ListTile(leading:const Icon(Icons.bookmark_outline),title:Text(str(item['title']).isEmpty?str(item['citation']):'${item['title']} — ${item['citation']}'),subtitle:Text(str(item['note']).isEmpty?excerpt(str(item['text']),''):str(item['note']),maxLines:3,overflow:TextOverflow.ellipsis),
         onTap:byId[item['book']]==null?null:(){Navigator.pop(dialog);openBook(byId[item['book']]!,targetPage:item['pageId'] as int);},
         trailing:Row(mainAxisSize:MainAxisSize.min,children:[IconButton(tooltip:'عرض الفائدة وتعديل الملاحظة',icon:const Icon(Icons.edit_outlined),onPressed:()async{await editSaved(item,ctx);if(ctx.mounted)change((){});}),IconButton(tooltip:'إضافة إلى مشروع بحثي',icon:const Icon(Icons.create_new_folder_outlined),onPressed:()async{await assignProject(item,ctx);if(ctx.mounted)change((){});}),IconButton(tooltip:'حذف الفائدة',icon:const Icon(Icons.delete_outline),onPressed:(){setState(()=>saved.remove(item));persist();change((){});})]),
       ),
     ])),
     actions:[TextButton.icon(onPressed:saved.isEmpty?null:()async{final content=saved.map((s)=>'${s['text']}\n\n${s['citation']}\n${str(s['note']).isEmpty?'':'ملاحظة: ${s['note']}'}').join('\n\n────────────\n\n');await Clipboard.setData(ClipboardData(text:content));notice('نُسخت الفوائد مع مراجعها');},icon:const Icon(Icons.copy),label:const Text('نسخ جميع الفوائد')),TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إغلاق'))],
   ))));
 }
}
