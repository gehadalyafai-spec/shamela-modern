import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as studioMath;
import 'dart:typed_data';
import 'package:crypto/crypto.dart' as studioCrypto;
import 'package:pointycastle/export.dart' as studioPc;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:ui' show FrameTiming;
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart' as studioMarkdown;
import 'package:lucide_icons_flutter/lucide_icons.dart' as studioLucide;
import 'package:flutter/foundation.dart' show LicenseRegistry,LicenseEntryWithLineBreaks,kDebugMode,kProfileMode;
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart' as pdfx;
import 'package:file_selector/file_selector.dart' as fs;
import 'package:sqlite3/sqlite3.dart' hide Row;
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;

part 'workspace.dart';
part 'research_tools.dart';
part 'research_center.dart';
part 'advanced_search.dart';
part 'scanned_reader.dart';
part 'manuscript.dart';
part 'navigation_tools.dart';
part 'science_hub.dart';
part 'reader_enhancements.dart';
part 'continuous_reader.dart';
part 'scientific_indexes.dart';
part 'studio_design.dart';
part 'library_atlas.dart';
part 'page_marks.dart';
part 'personal_collections.dart';
part 'reading_sessions.dart';
part 'reading_programs.dart';
part 'integrity_audit.dart';
part 'release_workspace.dart';
part 'science_workspace.dart';
part 'evidence_board.dart';
part 'integrity_review.dart';
part 'studio_ai.dart';
part 'studio_ai_connect.dart';

String root = studioDiscoverLibraryRoot(Platform.environment['SHAMELA_ROOT'],const String.fromEnvironment('SHAMELA_ROOT',defaultValue:r'D:\shamela'));
const green = Color(0xff234b40);
const paper = Color(0xfff8f5ed);
String path(String suffix) => '$root\\$suffix';
String str(Object? v) => v?.toString() ?? '';
String norm(String s) => s.replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '').replaceAll(RegExp('[أإآٱ]'), 'ا').replaceAll('ى','ي');
// Convert stored Shamela markup into selectable plain text without editing the index.
String readableText(String source) => parseReaderPage(source).text;
void main(){
 WidgetsFlutterBinding.ensureInitialized();
 root=studioStartupRoot(Platform.environment['SHAMELA_ROOT'],studioReadRememberedLibrary(),const String.fromEnvironment('SHAMELA_ROOT',defaultValue:r'D:\shamela'),Platform.isWindows?[for(final drive in ['C','D','E','F'])'$drive:\\shamela']:const [],(p)=>File('$p\\database\\master.db').existsSync());
 LicenseRegistry.addLicense(()async*{
   for(final item in [('Tajawal','tajawal'),('IBM Plex Sans Arabic','ibmplexsansarabic'),('Cairo','cairo'),('Almarai','almarai')]){
     yield LicenseEntryWithLineBreaks([item.$1],await rootBundle.loadString('assets/fonts/${item.$2}-OFL.txt'));
   }
 });
 runApp(const LibraryApp());
}
class LibraryApp extends StatelessWidget {
 const LibraryApp({super.key});
 @override Widget build(BuildContext context) => MaterialApp(debugShowCheckedModeBanner:false, title:'Shamela Studio', theme:ThemeData(useMaterial3:true,colorScheme:ColorScheme.fromSeed(seedColor:green),fontFamily:'Segoe UI'),home:const Directionality(textDirection:TextDirection.rtl,child:LibraryScreen()));
}
class LibraryScreen extends StatefulWidget {
 const LibraryScreen({super.key});
 @override State<LibraryScreen> createState()=>_LibraryScreenState();
}
class _LibraryScreenState extends State<LibraryScreen> {
 final studioAiConnection=StudioConnectClient();
 final studioFreeConnection=StudioFreeClient();
 final studioAiConversations=<StudioChatConversation>[];
 bool studioAiArchiveLoaded=false,studioAiArchiveEnabled=false;
 List<Map<String,Object?>> books=[], categories=[], pages=[];
 Map<String,Object?>? selected;
 String query='', body='', error='', startup='';
 String alternatePageText='',alternatePageError=''; int? category; int pos=0, ticket=0; bool loading=false, night=false; double size=24;
 String? java, jars; Directory? bridge;
 bool home=true, focus=false, showLibrary=true, ready=false;
 bool studioBrowsing=false,railCollapsed=false,studioLegacyMode=false;
 String studioBrowseLayout='gallery';
 bool studioBrowseInspector=false;
 String studioGalleryDensity='comfortable',studioCatalogMatch='phrase';
 final studioPinnedCategories=<int>{};
 final studioCatalogIndex=StudioCatalogIndex();
 final studioSearchCache=StudioSearchCache();
 int searchEngineRequests=0,searchCancelledRequests=0,searchFailedRequests=0;
 int? lastSearchEngineMs;
 int studioLocalRevision=0;
 late final Map<int,int> studioLegacyCounts={for(final g in _legacyGroups)g.id:books.where(g.matches).length};
 double studioCatalogWidth=360;
 bool readerInspector=false;
 bool readerContinuous=true,readerOutlineRail=true;
 int readerNavigationRevision=0;
 _StudioContinuousReaderState? embeddedReader;
 int readerWindowSeeks=0;
 int? lastMetadataMs,lastProfileWriteMs;
 final readerFrameSamples=StudioFrameSamples();
 void recordReaderFrames(List<FrameTiming> timings){if(!mounted||!ready||home||studioBrowsing||selected==null)return;for(final timing in timings){readerFrameSamples.add(timing.buildDuration.inMicroseconds,timing.rasterDuration.inMicroseconds);}}
 Object? _studioThemeSignature;
 ThemeData? _studioCachedTheme;
 bool get contextualReaderRail=>!home&&!studioBrowsing&&selected!=null&&readerOutlineRail;
 bool get wideReaderRail=>contextualReaderRail&&!focus&&!railCollapsed&&MediaQuery.sizeOf(context).width>=1060;
 String readerInspectorTab='toc';
 double readerMeasure=780;
 bool readerFillWidth=false;
 StudioReaderAppearance readerAppearance=const StudioReaderAppearance();
 StudioMenuAppearance menuAppearance=const StudioMenuAppearance();
 final pageMarks=<Map<String,Object?>>[];
 final personalCollections=<StudioCollection>[];
 final readingSessions=<StudioReadingSession>[];
 final readingPrograms=<StudioReadingProgram>[];
 final studioTabTargets=<int,int>{};
 final homeSections=<String>{...studioHomeSections.keys};
 String studioPaletteId='heritage';
 bool studioMotion=true,studioDense=false,restoreSession=false;
 int startupStage=0;
 final startupTimings=<String,int>{};
 String profilePath='';
 bool initializing=false;
 int? studioPreviewId,readerRequestedPage;
 final studioCategoryFilter=<int>{};
 final expandedStudioGroups=<String>{'القرآن وعلومه'};
 int order=0, tone=0;
 double spacing=1.85;
 String readerFont='Traditional Arabic';
 final searchController=TextEditingController();
 final studioScopeKey=GlobalKey();
 BuildContext get studioContext=>studioScopeKey.currentContext??context;
 final recent=<int>[];
 final readingTrail=<Map<String,Object?>>[];
 final positions=<int,int>{};
 Map<int,int> counts={};
 final byId=<int,Map<String,Object?>>{};
 Database? coverDatabase;
 final coverIds=<int>{};
 final coverCache=StudioMemoryCache<int,Uint8List>(80,maxWeight:studioCoverBudget,weigh:(v)=>v.lengthInBytes);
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
 final closedStudioTabs=<({int book,int? page})>[];
 final outlineCache=StudioMemoryCache<int,Map<String,dynamic>>(6,maxWeight:4*1024*1024,weigh:studioOutlineWeight);
 final pendingOutlines=StudioPending<int,Map<String,dynamic>>();
 final pendingCursorAssets=StudioPending<String,bool>();
 final sourcePageMetadata=StudioMemoryCache<String,Map<String,Object?>>(240);
 final sourceTitlePages=StudioMemoryCache<String,int>(240);
 final saved=<Map<String,dynamic>>[];
 String selectedQuote='';
 final projects=<Map<String,dynamic>>[];
 final searchHistory=<String>[];
 final searchRecipes=<StudioSearchRecipe>[];
 final pageCache=StudioMemoryCache<String,ReaderPage>(60,maxWeight:studioPageBudget,weigh:studioPageWeight);
 late final StudioAliasResolver studioAliases=StudioAliasResolver(bookFile);
 final pendingPages=StudioReadQueue<String,String>();
 StudioLiveReader? liveReader;
 final footOnlyCache=StudioMemoryCache<String,String>(60,maxWeight:studioFootBudget,weigh:studioTextWeight);
 final pageIllustrations=StudioMemoryCache<String,StudioPageIllustrations>(60,maxWeight:52*1024*1024,weigh:studioIllustrationWeight);
 StudioPageIllustrations? currentIllustrations;
 final footCache=StudioMemoryCache<String,String>(100,maxWeight:studioFootBudget,weigh:studioTextWeight);
 final pendingFoot=StudioPending<String,String>();
 final bookMetadata=StudioMemoryCache<int,StudioBookMetadata>(8);
 int bookMetadataHits=0,footCacheHits=0;
 int? lastPageMs;
 String liveReaderStatus='لم يُجهز';
 int liveReads=0;
 int pageCacheHits=0,pageLoads=0,sharedPageReads=0;
 bool formatHeadings=true;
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
     profilePath='${folder.path}\\profile$suffix.db';
     profile=sqlite3.open(profilePath);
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
     searchRecipes.addAll(studioMergeRecipes([],state['searchRecipes']));
     readingTrail.addAll(studioReadingHistory(state['readingTrail'],knownBooks:byId.keys.toSet()));
     night=state['night']==true;
     tone=state['tone']==1?1:0;
     if(state['fontSize'] is num)size=(state['fontSize'] as num).clamp(16,44).toDouble();
     if(state['spacing'] is num)spacing=(state['spacing'] as num).clamp(1.4,2.4).toDouble();
     if(['Traditional Arabic','Arial','Tahoma'].contains(state['font']))readerFont=state['font'] as String;
     final prefs=StudioPreferences.fromJson(state['studio']);
     readerAppearance=prefs.readerAppearance;menuAppearance=prefs.menuAppearance;readerContinuous=prefs.continuous;readerOutlineRail=prefs.outlineRail;
     pageMarks.addAll(studioPageMarks(state['pageMarks'],byId.keys.toSet()));
     personalCollections.addAll(studioParseCollections(state['personalCollections'],byId.keys.toSet()));
     homeSections..clear()..addAll(studioHomeVisibility(state['homeSections']));
     studioBrowseLayout=prefs.browseLayout;studioBrowseInspector=prefs.browseInspector;studioGalleryDensity=prefs.galleryDensity;studioCatalogMatch=prefs.catalogMatch;order=prefs.catalogOrder;
     studioPinnedCategories.addAll(prefs.pinnedCategories.where((id)=>categories.any((c)=>c['category_id']==id)));
     studioPaletteId=prefs.palette;studioMotion=prefs.motion;studioDense=prefs.dense;restoreSession=prefs.restoreSession;
     railCollapsed=prefs.railCollapsed;studioCatalogWidth=prefs.catalogWidth;readerMeasure=prefs.readerMeasure;readerFillWidth=prefs.readerFillWidth;readerInspector=prefs.inspector;formatHeadings=prefs.headings;
     readingSessions.addAll(studioParseSessions(state['readingSessions'],byId.keys.toSet()));
     readingPrograms.addAll(studioParsePrograms(state['readingPrograms'],byId.keys.toSet()));
     if(restoreSession){tabs.addAll(prefs.tabs.where(byId.containsKey));studioTabTargets.addAll(studioReadTabTargets(state['tabTargets'],tabs.toSet()));}
   }catch(e){profileWritable=false;profileError='تعذر تحميل البيانات الشخصية: $e';}
 }
 Map<String,Object?> profilePayload()=>{'recent':recent,'favorites':favorites.toList(),'pageRefs':pageRefs.map((k,v)=>MapEntry('$k',v)),
   'saved':saved,'projects':projects,'searchHistory':searchHistory,'searchRecipes':searchRecipes.map((r)=>r.toJson()).toList(),
   'readingTrail':readingTrail,'pageMarks':pageMarks,'personalCollections':personalCollections.map((x)=>x.toJson()).toList(),'homeSections':homeSections.toList(),'readingSessions':readingSessions.map((s)=>s.toJson()).toList(),'readingPrograms':readingPrograms.map((p)=>p.toJson()).toList(),'tabTargets':studioTabTargets.map((k,v)=>MapEntry('$k',v)),'night':night,'tone':tone,'fontSize':size,'spacing':spacing,'font':readerFont,'studio':studioPreferences};
 void writeProfile({Map<String,Object?> overrides=const {}}){
   if(profile==null||!profileWritable)throw StateError('التخزين المحلي غير متاح');
   profile!.execute('INSERT OR REPLACE INTO preferences(id,data) VALUES(1,?)',[jsonEncode({...profilePayload(),...overrides})]);
   profileError='';
 }
 Timer? readingPersistTimer;
 void scheduleReadingPersist(){readingPersistTimer?.cancel();readingPersistTimer=Timer(const Duration(milliseconds:900),(){readingPersistTimer=null;if(mounted)persist();});}
 // View-only controls should paint before serializing the personal profile.
 void readerSetting(VoidCallback change){if(!mounted)return;refreshState(change);scheduleReadingPersist();}
 void persist(){
   readingPersistTimer?.cancel();readingPersistTimer=null;
   try{
     if(!profileWritable)return;
     if(profile==null){if(profileError.isEmpty)profileError='التخزين المحلي غير متاح';return;}
     final clock=Stopwatch()..start();writeProfile();lastProfileWriteMs=clock.elapsedMilliseconds;
   }catch(e){profileError='تعذر حفظ البيانات الشخصية: $e';}
 }
 // State updates from extension-based tools must enter through this State member.
 void refreshState(VoidCallback change){if(mounted)setState(change);}
 void setting(VoidCallback change){if(!mounted)return;refreshState(change);persist();}
 void notice(String text){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(text)));}
 int? get bookId=>selected?['book_id'] as int?;
 int? get currentPageId=>pages.isEmpty||readerRequestedPage!=null?null:pages[pos]['id'] as int?;
 String citation(Map<String,Object?> b, Map<String,Object?>? page){
   final alias=studioAliasNote(b,page);
   return '${b['book_name']} — ${b['author_name']}، الجزء ${page?['part']??'غير محدد'}، الصفحة ${page?['page']??'غير محددة'}${alias.isEmpty?'':' [$alias]'}';
 }

 @override void initState(){super.initState();SchedulerBinding.instance.addTimingsCallback(recordReaderFrames);init();}
 Future<void> init() async {
  if(initializing||ready)return;
  final timer=Stopwatch()..start();
  int previous=0;
  void stage(int n,String name){final now=timer.elapsedMilliseconds;startupTimings[name]=now-previous;previous=now;refreshState(()=>startupStage=n);}
  refreshState((){initializing=true;startup='';startupStage=0;startupTimings.clear();});
  try {
   await Future<void>.delayed(Duration.zero);
   if(!mounted)return;
   final db=sqlite3.open(path(r'database\master.db'),mode:OpenMode.readOnly);
   try {books=db.select('SELECT b.book_id, b.book_name, b.book_category, b.main_author, b.group_id, b.cover_ondisk, b.pdf_ondisk, a.author_name, a.death_text, a.death_number, b.book_type, b.printed, b.pdf_links, b.major_ondisk FROM book b LEFT JOIN author a ON a.author_id=b.main_author ORDER BY b.book_name').map((r)=>Map<String,Object?>.from(r)).toList();categories=db.select('SELECT category_id,category_name FROM category ORDER BY category_order').map((r)=>Map<String,Object?>.from(r)).toList();} finally {db.dispose();}
   stage(1,'catalog');
   if(!mounted)return;
   final directJava=File(path(r'app\win\64\jre\2\bin\java.exe')); final directJar=File(path(r'app\lucene\2\lucene-core-10.4.0.jar'));
   if(await directJava.exists())java=directJava.path;
   if(await directJar.exists())jars=directJar.parent.path;
   if(java==null || jars==null){await for(final item in Directory(path('app')).list(recursive:true,followLinks:false)){if(item is File){final name=item.uri.pathSegments.last.toLowerCase();if(name=='java.exe')java??=item.path;if(name=='lucene-core-10.4.0.jar')jars??=item.parent.path;}if(java!=null&&jars!=null)break;}}
   if(java==null||jars==null)throw Exception('لم يتم العثور على Java أو Lucene 10.4.0');
   stage(2,'engine discovery');
   if(!mounted)return;
   bridge=await Directory.systemTemp.createTemp('shamela_modern_');
   final pagePacked=await rootBundle.loadString('bridge/PageReader.class.gz.b64');
   final pageBytes=gzip.decode(base64Decode(pagePacked.trim()));
   if(pageBytes.length!=6567)throw const FormatException('Unexpected page helper length');
   await File('${bridge!.path}\\PageReader.class').writeAsBytes(pageBytes);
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
   try{
     final packed=await rootBundle.loadString('bridge/LivePageReader.class.gz.b64');
     final bytes=gzip.decode(base64Decode(packed.trim()));
     if(bytes.length!=5156)throw const FormatException('Unexpected live reader length');
     await File('${bridge!.path}\\LivePageReader.class').writeAsBytes(bytes);
     liveReader=StudioLiveReader(java!,['-Xmx512m','-cp','${bridge!.path};$jars\\*','LivePageReader',path(r'database\store\page')]);
     liveReaderStatus='جارٍ تهيئة الاتصال';
   }catch(ex){liveReader?.close();liveReader=null;liveReaderStatus='المسار الاحتياطي: $ex';}
   stage(3,'helpers');
   if(!mounted)return;
   for(final b in books){byId[b['book_id'] as int]=b;}
   initCovers();
   restoreProfile();
   final totals=<int,int>{};
   for(final b in books){final id=b['book_category'];if(id is int)totals[id]=(totals[id]??0)+1;}
   categories.removeWhere((c)=>c['category_name']=='#'&&(totals[c['category_id']]??0)==0);
   if(mounted){
     stage(4,'profile and covers');
     startupTimings['ready']=timer.elapsedMilliseconds;
     setState((){counts=totals;ready=true;});
     final worker=liveReader;if(worker!=null)unawaited(warmStudioReader(worker));
     if(restoreSession&&tabs.isNotEmpty){final lastId=studioFirst(recent.where(tabs.contains))??tabs.last;final last=byId[lastId];if(last!=null)await openBook(last);}
   }
  }catch(e){if(mounted)setState(()=>startup='$e');}
  finally{if(!ready){liveReader?.close();liveReader=null;final temp=bridge;bridge=null;if(temp!=null){try{await temp.delete(recursive:true);}catch(_){}}}if(mounted)refreshState(()=>initializing=false);}
 }
 Future<void> warmStudioReader(StudioLiveReader worker)async{
   final timer=Stopwatch()..start();
   try{
     await worker.warm();
     if(mounted&&identical(liveReader,worker))refreshState(()=>liveReaderStatus='متصل');
   }catch(ex){
     worker.close();
     if(mounted&&identical(liveReader,worker))refreshState((){liveReader=null;liveReaderStatus='المسار الاحتياطي: $ex';});
   }finally{if(mounted)startupTimings['live reader warm']=timer.elapsedMilliseconds;}
 }
 Future<void> openBook(Map<String,Object?> b,{int? targetPage,String? searchTerm}) async {
  if(!ready)return;
  final id=b['book_id'] as int;
  if(!tabs.contains(id)&&tabs.length>=60){notice('أغلق أحد التبويبات قبل فتح كتاب جديد (60 تبويبًا).');return;}
  final t=++ticket;
  final requested=targetPage??studioTabTargets[id];
  showLibrary=false;
  setState((){if(bookId!=id)readerInspectorTab='toc';readerRequestedPage=requested;if(requested!=null)studioTabTargets[id]=requested;closedStudioTabs.removeWhere((entry)=>entry.book==id);selectedQuote='';studioBrowsing=false;selected=b;pages=[];tocRows=[];pos=0;body='';error='';alternatePageText='';alternatePageError='';currentIllustrations=null;loading=true;home=false;highlight=searchTerm??'';recent.remove(id);recent.insert(0,id);if(recent.length>12)recent.removeLast();if(!tabs.contains(id))tabs.add(id);});scheduleReadingPersist();
  try{
    final file=bookFile(id),exists=await File(file).exists();
    if(!mounted||t!=ticket)return;
    setState((){if(localFileStatus[id]!=exists){localFileStatus[id]=exists;studioLocalRevision++;}});
    if(!exists)throw Exception('ملف هذا الكتاب غير موجود محليًا. حدّث الكتب أو نزّل الكتاب من برنامج الشاملة الرسمي ثم أعد تشغيل البرنامج.');
    var metadata=bookMetadata.get(id);
    if(metadata!=null){bookMetadataHits++;}
    else{
      final clock=Stopwatch()..start();
      metadata=await studioLoadBookMetadata(file);
      lastMetadataMs=clock.elapsedMilliseconds;
      if(!mounted||t!=ticket)return;
      if(metadata.pages.length+metadata.headings.length<=20000&&metadata.pages.isNotEmpty)bookMetadata.put(id,metadata);
    }
    if(!mounted||t!=ticket)return;
    final rows=metadata.pages,headings=metadata.headings;
    setState((){pages=rows;tocRows=headings;});
    if(rows.isEmpty)throw Exception('لا توجد صفحات محلية');
    final wanted=requested??pageRefs[id];
    final ix=wanted==null?-1:rows.indexWhere((r)=>r['id']==wanted);
    if(requested!=null&&ix<0)throw Exception('لم يتم العثور على الصفحة المطلوبة في ملف الكتاب المحلي');
    await loadPage(ix>=0?ix:0);
  }catch(e){if(mounted&&t==ticket)setState((){error='$e';loading=false;});}
 }
 Future<void> loadPage(int index) async {
  if(index<0||index>=pages.length||selected==null)return;
  if(readerContinuous&&!loading&&readerRequestedPage==null&&embeddedReader?.seekVisible(index)==true){readerWindowSeeks++;return;}
  readerNavigationRevision++;
  final t=++ticket,id='${selected!['book_id']}-${pages[index]['id']}';
  final timer=Stopwatch()..start();
  final cached=pageCache.get(id);
  if(cached!=null){
    pageCacheHits++;
    setState((){studioTabTargets[selected!['book_id'] as int]=pages[index]['id'] as int;readerRequestedPage=null;selectedQuote='';pos=index;loading=false;error='';body=cached.text;alternatePageText='';alternatePageError='';currentIllustrations=pageIllustrations.get(id)??(body:cached.images,foot:const <StudioImageRef>[]);positions[selected!['book_id'] as int]=index;pageRefs[selected!['book_id'] as int]=pages[index]['id'] as int;rememberReading();lastPageMs=timer.elapsedMilliseconds;});
    scheduleReadingPersist();if(!readerContinuous)unawaited(prefetchReaderNeighbors(t,index));return;
  }
  setState((){studioTabTargets[selected!['book_id'] as int]=pages[index]['id'] as int;readerRequestedPage=null;selectedQuote='';pos=index;loading=true;error='';body='';alternatePageText='';alternatePageError='';currentIllustrations=null;});
  try{
    if(java==null||jars==null||bridge==null)throw Exception('محرك القراءة غير جاهز بعد');
    final text=await readPageText(id);
    if(mounted&&t==ticket)setState((){body=text;currentIllustrations=pageIllustrations.get(id);positions[selected!['book_id'] as int]=index;pageRefs[selected!['book_id'] as int]=pages[index]['id'] as int;rememberReading();});
    if(mounted&&t==ticket){scheduleReadingPersist();if(!readerContinuous)unawaited(prefetchReaderNeighbors(t,index));}
  }catch(e){
    if(!mounted||t!=ticket)return;
    final failure='$e';
    String alternate='',alternateError='';
    if(studioMissingBody(failure)){
      try{
        alternate=await readStoredFoot(id);
      }catch(ex){alternateError='$ex';}
    }
    if(studioMissingBody(failure)&&!pageIllustrations.containsKey(id)&&mounted&&t==ticket){
      try{await readImageEvidence(id);}catch(_){}
    }
    if(mounted&&t==ticket){setState((){error=failure;alternatePageText=alternate;alternatePageError=alternateError;currentIllustrations=pageIllustrations.get(id);if(alternate.trim().isNotEmpty||hasCurrentImages){positions[selected!['book_id'] as int]=index;pageRefs[selected!['book_id'] as int]=pages[index]['id'] as int;}});scheduleReadingPersist();if(!readerContinuous)unawaited(prefetchReaderNeighbors(t,index));}
  }finally{if(mounted&&t==ticket)setState((){loading=false;lastPageMs=timer.elapsedMilliseconds;});}
 }
 @override void dispose(){studioAiConnection.cancel();studioFreeConnection.cancel();SchedulerBinding.instance.removeTimingsCallback(recordReaderFrames);if(readingPersistTimer!=null)persist();readingPersistTimer?.cancel();pendingPages.close();liveReader?.close();searchController.dispose();coverDatabase?.dispose();coverCache.clear();pageCache.clear();footOnlyCache.clear();footCache.clear();pageIllustrations.clear();bookMetadata.clear();outlineCache.clear();sourcePageMetadata.clear();sourceTitlePages.clear();studioSearchCache.clear();profile?.dispose();final temp=bridge;if(temp!=null){try{temp.deleteSync(recursive:true);}catch(_){}}super.dispose();}

 StudioPalette get palette=>studioPalettes[studioPaletteId]??studioPalettes['heritage']!;
 Color get canvas=>night?palette.darkCanvas:palette.canvas;
 Color get surface=>night?palette.darkSurface:palette.surface;
 Color get ink=>night?const Color(0xffe9eaf0):palette.ink;
 Color get muted=>night?const Color(0xffa6acb9):palette.muted;
 Color get line=>night?const Color(0xff343842):palette.line;
 Color get accent=>night?palette.darkAccent:palette.accent;
 Color get readerPaper=>night?palette.darkPaper:tone==1?Colors.white:palette.paper;
 Color get active=>night?palette.darkActive:palette.active;
 List<Map<String,Object?>> get filtered=>studioCatalogIndex.filter(books,
   query:query,match:studioCatalogMatch,category:category,categories:studioCategoryFilter,order:order,
   favoritesOnly:favoritesOnly,favorites:favorites,localOnly:localOnly,localRevision:studioLocalRevision,recent:recent,
   inCategory:inCategory,isLocal:catalogLocal);
 String get categoryName {
   if(category==lecturesId)return 'المحاضرات المفرغة والدروس';
   final legacy=legacyGroup(category);if(legacy!=null)return legacy.name;
   for(final c in categories){if(c['category_id']==category)return str(c['category_name']);}
   return 'جميع الكتب';
 }
 void browse(int? id){setState((){category=id;studioCategoryFilter.clear();studioPreviewId=null;studioBrowsing=true;favoritesOnly=false;localOnly=false;home=false;focus=false;showLibrary=true;});}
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
   return AnimatedTheme(data:studioTheme(),duration:studioDuration(180),child:CallbackShortcuts(bindings:desktopShortcuts(),child:Focus(autofocus:true,child:Scaffold(
     key:studioScopeKey,backgroundColor:canvas,body:SafeArea(child:LayoutBuilder(builder:(ctx,bounds){
       final compact=railCollapsed||bounds.maxWidth<1060;
       return Padding(padding:const EdgeInsets.all(10),child:Row(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
         if(!focus&&ready)...[SizedBox(width:compact?62:contextualReaderRail?300:240,child:!compact&&contextualReaderRail?studioReadingRail():studioRail(compact)),const SizedBox(width:10)],
         Expanded(child:Container(decoration:BoxDecoration(color:surface,border:Border.all(color:line),borderRadius:BorderRadius.circular(14)),clipBehavior:Clip.antiAlias,child:Column(children:[
           if(ready&&!focus)studioHeader(),
           Expanded(child:!ready?studioStartup():home?studioHome():studioWorkArea()),
         ]))),
       ]));
     })),
   ))));
 }
 Future<void> jump() async {
   if(pages.isEmpty||loading)return;
   final max=pages.length,id=bookId,generation=ticket;
   final snapshot=List<Map<String,Object?>>.of(pages);
   String input='${pos+1}';
   int preview=pos,revision=0;
   String? validation;
   final target=await showDialog<int>(context:studioContext,builder:(context)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(context,change)=>AlertDialog(
     title:const Text('الانتقال إلى صفحة'),
     content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       Text('ترتيب الصفحة داخل الكتاب: من 1 إلى $max، وليس رقم صفحة الطبعة.'),
       const SizedBox(height:16),
       TextFormField(key:ValueKey(revision),initialValue:input,autofocus:true,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:'ترتيب الصفحة',errorText:validation),onChanged:(v)=>change((){input=v;validation=null;final ix=studioOrdinalIndex(v,max);if(ix!=null)preview=ix;})),
       if(max>1)Slider(value:preview.toDouble(),min:0,max:(max-1).toDouble(),onChanged:(v)=>change((){preview=v.round();input='${preview+1}';revision++;validation=null;})),
       Text('معاينة الموضع: ${preview+1} / $max · ج ${snapshot[preview]['part']??'—'} · ص ${snapshot[preview]['page']??'—'} · معرف ${snapshot[preview]['id']}'),
       Wrap(spacing:8,children:[TextButton(onPressed:()=>change((){preview=0;input='1';revision++;validation=null;}),child:const Text('أول موضع')),TextButton(onPressed:()=>change((){preview=max-1;input='$max';revision++;validation=null;}),child:const Text('آخر موضع'))]),
     ]),
     actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('إلغاء')),FilledButton(onPressed:(){
       final ix=studioOrdinalIndex(input,max);if(ix==null){change(()=>validation='أدخل رقمًا ضمن النطاق');return;}Navigator.pop(context,ix);
     },child:const Text('انتقال'))],
   ))));
   if(mounted&&target!=null&&id==bookId&&generation==ticket){final ix=pages.indexWhere((row)=>row['id']==snapshot[target]['id']);if(ix>=0)await loadPage(ix);}
 }
 Widget reader(){
   final page=pages.isEmpty||readerRequestedPage!=null?null:pages[pos];
   final book=selected,colors=documentColors;
   return Column(children:[
     if(tabs.isNotEmpty&&!focus)tabStrip(),
     if(book!=null)...[
       Padding(padding:const EdgeInsets.fromLTRB(14,7,14,5),child:Row(children:[
         if(!focus&&coverIds.contains(bookId))...[
           InkWell(onTap:()=>showCover(book),child:SizedBox(width:34,height:47,child:coverArt(book,compact:true))),const SizedBox(width:10),
         ],
         Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
           Text(str(book['book_name']),maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(color:ink,fontSize:19,fontWeight:FontWeight.w700)),
           Text(str(book['author_name']),maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:muted,fontSize:12)),
         ])),
         if(!focus)action(Icons.view_sidebar_outlined,'إظهار أو إخفاء قائمة الكتب',toggleReaderCatalog),
         if(!focus)action(wideReaderRail||readerInspector?Icons.vertical_split:Icons.vertical_split_outlined,'لوحة المصدر والفهرس والحواشي',toggleReaderInspector),
         action(studioCurrentMark==null?Icons.bookmark_border:Icons.bookmark,'إشارة مرجعية وملاحظة',currentPageId==null||loading||body.isEmpty?null:editCurrentPageMark),
         action(focus?Icons.fullscreen_exit:Icons.fullscreen,'قراءة مركزة',()=>refreshState(()=>focus=!focus)),
         action(favorites.contains(bookId)?Icons.star:Icons.star_border,'المفضلة',toggleFavorite),
       ])),
       if(focus)studioFocusTools()else studioReaderTools(),
     ],
     Divider(color:line,height:1),
     Expanded(child:LayoutBuilder(builder:(ctx,box){
       final showPanel=readerInspector&&!wideReaderRail&&!focus&&book!=null&&box.maxWidth>=880;
       final integrated=readerContinuous&&!loading&&pages.isNotEmpty&&readerRequestedPage==null;
       final document=Container(color:canvas,child:integrated&&book!=null?_StudioContinuousReader(key:ValueKey('embedded-$bookId-$readerNavigationRevision'),owner:this,book:book,rows:pages,initial:pos,embedded:true,onPosition:(_){},onVisiblePage:(index,value)=>syncEmbeddedPosition(book['book_id'] as int,index,value)):loading?const Center(child:CircularProgressIndicator()):error.isNotEmpty?studioPageProblem():book==null?Center(child:Column(mainAxisSize:MainAxisSize.min,children:[
         Icon(Icons.auto_stories_outlined,size:56,color:muted),const SizedBox(height:12),Text('مساحة القراءة',style:TextStyle(color:ink,fontSize:24,fontWeight:FontWeight.w600)),const SizedBox(height:8),Text('افتح كتابًا من المكتبة لبدء القراءة',style:TextStyle(color:muted)),const SizedBox(height:16),FilledButton(onPressed:()=>browseCollection(null),child:const Text('استكشف المكتبة')),
       ])):SingleChildScrollView(key:ValueKey('${book['book_id']}-$pos'),padding:EdgeInsets.symmetric(horizontal:readerFillWidth?8:20,vertical:readerFillWidth?10:22),child:Center(child:ConstrainedBox(constraints:BoxConstraints(maxWidth:readerFillWidth?double.infinity:readerMeasure),child:Container(width:double.infinity,decoration:BoxDecoration(color:colors.paper,border:Border.all(color:colors.line),borderRadius:BorderRadius.circular(6),boxShadow:[BoxShadow(color:Colors.black.withAlpha(night?18:9),blurRadius:16,offset:const Offset(0,4))]),padding:EdgeInsets.symmetric(horizontal:studioReaderMargin(readerAppearance.margin,readerFillWidth?box.maxWidth-16:(box.maxWidth-40).clamp(0.0,readerMeasure).toDouble(),readerFillWidth),vertical:readerFillWidth?20:30),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
         Row(children:[Expanded(child:Text(str(book['book_name']),maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:colors.muted,fontSize:11))),Text(page==null?'':'${page['part']==null?'':'ج ${page['part']} · '}ص ${page['page']??'—'}',style:TextStyle(color:colors.muted,fontSize:11))]),
         if(studioAliasNote(book,page).isNotEmpty)Padding(padding:const EdgeInsets.only(top:8),child:Text(studioAliasNote(book,page),style:TextStyle(color:colors.muted,fontSize:12))),
         const SizedBox(height:8),Divider(color:colors.line),const SizedBox(height:16),
         SelectableText.rich(formattedReaderText(),textAlign:readerAppearance.align,contextMenuBuilder:studioSelectionMenu,onSelectionChanged:(selection,_){selectedQuote=studioOriginalDisplaySelection(body,selection,expandHonorifics:readerAppearance.expandHonorifics);}),
         if(hasCurrentImages||studioHasImageCaption(body))studioPageImageSection(book),
         const SizedBox(height:22),Divider(color:colors.line),Text(page==null?'':studioPrintedPageLabel(page),textAlign:TextAlign.center,style:TextStyle(color:colors.muted,fontSize:13,fontWeight:FontWeight.w600)),
       ]))))));
       if(!showPanel)return document;
       return Row(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
         Expanded(child:document),VerticalDivider(width:1,color:line),SizedBox(width:290,child:studioReaderInspector(book)),
       ]);
     })),
     if(book!=null)...[
       if(error.isNotEmpty&&!loading&&((!readerContinuous&&alternatePageText.trim().isEmpty&&!hasCurrentImages)||pages.isEmpty||readerRequestedPage!=null))TextButton.icon(onPressed:()=>pages.isEmpty||readerRequestedPage!=null?openBook(book,targetPage:readerRequestedPage):loadPage(pos),icon:const Icon(Icons.refresh),label:const Text('إعادة محاولة القراءة')),
       Divider(color:line,height:1),
       Padding(padding:const EdgeInsets.symmetric(horizontal:12,vertical:7),child:Row(children:[
         TextButton.icon(onPressed:!loading&&pos>0?()=>loadPage(pos-1):null,icon:const Icon(Icons.chevron_right),label:const Text('السابق')),
         Expanded(child:Column(mainAxisSize:MainAxisSize.min,children:[
           TextButton(onPressed:pages.isEmpty||loading?null:jump,child:Text(page==null?'—':'الموضع ${pos+1} من ${pages.length}  ·  ${page['part']==null?'':'ج ${page['part']} · '}ص ${page['page']??'—'}',textAlign:TextAlign.center,style:TextStyle(fontSize:13,color:ink))),
           if(pages.length>1&&readerRequestedPage==null)StudioReaderPositionSlider(key:ValueKey('position-$bookId'),index:pos,total:pages.length,enabled:!loading,onSeek:loadPage),
         ])),
         TextButton.icon(onPressed:!loading&&pos+1<pages.length?()=>loadPage(pos+1):null,icon:const Icon(Icons.chevron_left),label:const Text('التالي')),
       ])),
     ],
   ]);
 }

 void toggleFavorite(){
   final id=bookId;if(id==null)return;
   setState((){if(!favorites.remove(id))favorites.add(id);});persist();
   notice(favorites.contains(id)?'أضيف الكتاب إلى المفضلة':'أزيل الكتاب من المفضلة');
 }
 void closeStudioTab(int id)=>closeStudioTabs({id});
 void closeStudioTabs(Set<int> ids){
   final active=bookId,oldIndex=active==null?-1:tabs.indexOf(active),removed=tabs.where(ids.contains).toList();
   if(removed.isEmpty)return;
   for(final id in removed){
     closedStudioTabs.removeWhere((entry)=>entry.book==id);
     closedStudioTabs.insert(0,(book:id,page:id==active?(readerRequestedPage??currentPageId??pageRefs[id]):(studioTabTargets[id]??pageRefs[id])));
   }
   if(closedStudioTabs.length>20)closedStudioTabs.removeRange(20,closedStudioTabs.length);
   setting((){tabs.removeWhere(ids.contains);studioTabTargets.removeWhere((id,_)=>ids.contains(id));});
   if(active!=null&&ids.contains(active)){
     if(tabs.isNotEmpty){final next=byId[tabs[oldIndex.clamp(0,tabs.length-1).toInt()]];if(next!=null)openBook(next);}
     else{ticket++;refreshState((){selected=null;pages=[];tocRows=[];body='';error='';alternatePageText='';alternatePageError='';currentIllustrations=null;selectedQuote='';readerRequestedPage=null;loading=false;home=true;focus=false;studioBrowsing=false;});}
   }
 }
 Future<void> reopenStudioTab()async{
   final entry=studioFirst(closedStudioTabs.where((e)=>!tabs.contains(e.book)&&byId.containsKey(e.book)));
   if(entry==null){notice('لا يوجد تبويب مغلق قابل للاستعادة في هذه الجلسة');return;}
   if(tabs.length>=60){notice('أغلق تبويبًا قبل الاستعادة');return;}
   closedStudioTabs.remove(entry);
   await openBook(byId[entry.book]!,targetPage:entry.page);
 }
 void activateStudioTab(int id){
   final b=byId[id];if(b==null)return;
   if(bookId==id){refreshState((){home=false;studioBrowsing=false;});return;}
   openBook(b);
 }
 void cycleStudioTabs(int delta){
   final next=studioAdjacentTab(tabs,bookId,delta);if(next!=null)activateStudioTab(next);
 }
 Future<void> showTabManager()async{
   String query='';
   final result=await showDialog<int>(context:studioContext,builder:(d)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
     final rows=tabs.where((id)=>norm(str(byId[id]?['book_name'])+' '+str(byId[id]?['author_name'])).contains(norm(query.trim()))).toList();
     return AlertDialog(title:Text('التبويبات المفتوحة (${tabs.length}/60)'),content:SizedBox(width:680,height:440,child:Column(children:[
       TextField(autofocus:true,decoration:const InputDecoration(hintText:'ابحث في التبويبات',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>query=v)),
       const SizedBox(height:8),Expanded(child:ListView.builder(itemCount:rows.length,itemBuilder:(_,i){final id=rows[i];return ListTile(selected:id==bookId,leading:const Icon(Icons.menu_book_outlined),title:Text(str(byId[id]?['book_name'])),subtitle:Text(str(byId[id]?['author_name'])),onTap:()=>Navigator.pop(d,id),trailing:IconButton(tooltip:'إغلاق التبويب',icon:const Icon(Icons.close),onPressed:(){if(id==bookId){Navigator.pop(d);closeStudioTab(id);}else{closeStudioTab(id);change((){});}}));})),
     ])),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إغلاق النافذة')),TextButton(onPressed:(){Navigator.pop(d);showReadingSessions();},child:const Text('جلسات القراءة')),TextButton(onPressed:tabs.length<2||bookId==null?null:(){Navigator.pop(d);closeStudioTabs(tabs.where((id)=>id!=bookId).toSet());},child:const Text('إغلاق التبويبات الأخرى')),TextButton(onPressed:closedStudioTabs.isEmpty?null:(){Navigator.pop(d);reopenStudioTab();},child:const Text('استعادة آخر مغلق'))]);
   })));
   if(mounted&&result!=null)activateStudioTab(result);
 }
 Widget tabStrip()=>Container(color:canvas,height:46,child:Row(children:[
   Expanded(child:ReorderableListView.builder(scrollDirection:Axis.horizontal,buildDefaultDragHandles:false,padding:const EdgeInsets.symmetric(horizontal:6,vertical:4),itemCount:tabs.length,onReorderItem:(oldIndex,newIndex)=>setting(()=>studioReorder(tabs,oldIndex,newIndex)),itemBuilder:(ctx,i){
     final id=tabs[i],b=byId[id]!,chosen=id==bookId;
     return Container(key:ValueKey(id),margin:const EdgeInsetsDirectional.only(end:4),decoration:BoxDecoration(color:chosen?surface:canvas,border:Border.all(color:chosen?accent:line),borderRadius:BorderRadius.circular(7)),child:Row(mainAxisSize:MainAxisSize.min,children:[
       ReorderableDragStartListener(index:i,child:Padding(padding:const EdgeInsets.symmetric(horizontal:5),child:Icon(Icons.drag_indicator,size:15,color:muted))),
       InkWell(onTap:()=>activateStudioTab(id),child:Padding(padding:const EdgeInsets.symmetric(horizontal:4),child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:180),child:Text(str(b['book_name']),maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(fontSize:12,color:ink,fontWeight:chosen?FontWeight.w700:FontWeight.w400))))),
       IconButton(tooltip:'إغلاق الكتاب',icon:Icon(Icons.close,size:14,color:muted),visualDensity:VisualDensity.compact,onPressed:()=>closeStudioTab(id)),
     ]));
   })),
   IconButton(tooltip:'فتح كتاب آخر',onPressed:showCommandPalette,icon:const Icon(Icons.add,size:19)),
   IconButton(tooltip:'إدارة التبويبات',onPressed:showTabManager,icon:const Icon(Icons.view_list_outlined,size:19)),
   IconButton(tooltip:'جلسات القراءة المحفوظة',onPressed:showReadingSessions,icon:const Icon(Icons.dashboard_outlined,size:19)),
 ]));
 Future<Map<String,dynamic>> research(String index,String mode,String scope,String query,int limit,{StudioSearchCancellation? cancellation}) async {
   cancellation?.check();
   if(!researchReady||java==null||bridge==null||jars==null)throw Exception(researchError.isEmpty?'مساعد البحث غير جاهز':researchError);
   final process=await Process.start(java!,['-Xmx512m','-cp','${bridge!.path};$jars\\*','ResearchReader',path('database\\store\\$index'),mode,scope,query,'$limit']);
   try{
     cancellation?.attach(process);
     final output=process.stdout.transform(utf8.decoder).join();
     final errors=process.stderr.transform(utf8.decoder).join();
     final results=await Future.wait<Object>([output,errors,process.exitCode]).timeout(const Duration(seconds:65));
     cancellation?.check();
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
   }on TimeoutException{process.kill();throw Exception('انتهت مهلة البحث. حاول بعبارة أكثر تحديدًا.');}catch(_){process.kill();rethrow;}finally{cancellation?.release();}
 }
 TextSpan marked(String text,String query,TextStyle style){
   if(query.trim().isEmpty)return TextSpan(text:text,style:style);
   final ranges=studioArabicHighlightRanges(text,query);
   if(ranges.isEmpty)return TextSpan(text:text,style:style);
   final spans=<TextSpan>[];int last=0;
   for(final m in ranges){
     if(m.start>last)spans.add(TextSpan(text:text.substring(last,m.start)));
     spans.add(TextSpan(text:text.substring(m.start,m.end),style:const TextStyle(backgroundColor:Color(0xffefd58a),color:Color(0xff29271e),fontWeight:FontWeight.w600)));
     last=m.end;
   }
   if(last<text.length)spans.add(TextSpan(text:text.substring(last)));
   return TextSpan(style:style,children:spans);
 }
 String excerpt(String text,String term){
   final words=studioArabicHighlightFold(term).trim().split(RegExp(r'\s+'));
   final first=words.isEmpty?'':words.first;
   int source=0;int hit=-1;
   if(first.isNotEmpty){for(final m in RegExp(r'\S+').allMatches(text)){if(studioArabicHighlightFold(m.group(0)!).contains(first)){hit=m.start;break;}}}
   if(hit>100)source=hit-100;
   final end=studioSafeEnd(text,(source+420).clamp(0,text.length).toInt());
   if(source>0&&source<text.length&&text.codeUnitAt(source)>=0xDC00&&text.codeUnitAt(source)<=0xDFFF)source--;
   return '${source>0?'… ':''}${text.substring(source,end)}${end<text.length?' …':''}';
 }
 Future<void> textSearch({bool inBook=false,Set<int>? initialBooks,String initialTerm='',String initialMode='phrase'}) async {
   final scopeBook=selected;
   String term=initialTerm,mode=['phrase','all','any'].contains(initialMode)?initialMode:'phrase',scope=initialBooks==null&&inBook&&scopeBook!=null?str(scopeBook['book_id']):'';
   int limit=100, resultIndex=0,filterRevision=0;
   String resultField='all',resultGrouping='none';
   bool queryExpanded=true,fullExport=false;
   final collapsedGroups=<String>{};
   final selectedHits=<String>{};
   String submittedMode='',submittedScope='';
   bool titlesOnly=false, submittedTitles=false;
   String searchField='body',submittedField='body';
   Set<int>? chosenBooks=initialBooks==null?null:Set<int>.of(initialBooks),submittedBooks;
   String exclude='',submittedExclude='';
   final scopeChoices=<String,Map<String,Object?>>{if(scopeBook!=null)str(scopeBook['book_id']):scopeBook};
   String message='',submittedTerm='',resultFilter='',resultSort='rank';int? total;int? resultCategory,resultBook;bool busy=false,exporting=false;int generation=0;String? activeHit;
   int? elapsedMs;
   bool searchFromCache=false;
   bool linkedSearch=false,includeLinked=false,submittedIncludeLinked=false;
   StudioLinkedScope? linkedPlan;
   int sourceLoaded=0,skippedLinks=0,missingLinkedBooks=0;
   final snippets=<String,String>{};
   List<Map<String,String>> results=[];
   List<Map<String,String>>? proximitySource;
   String proximityQuery='';
   List<Map<String,String>> proximityRanked=[];
   StudioSearchCancellation? activeSearch;
   try{await showDialog<void>(context:studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
     Future<void> run({bool more=false,bool fresh=false})async{
       if((more?submittedTerm:term).trim().isEmpty||busy)return;
       final token=++generation;final input=more?submittedTerm:term.trim();final queryMode=more?submittedMode:mode;final queryScope=more?submittedScope:scope;
       final useTitles=more?submittedTitles:titlesOnly;
       final field=useTitles?'body':more?submittedField:searchField;
       final ids=more?submittedBooks:chosenBooks==null?(queryScope.isEmpty?null:<int>{int.parse(queryScope)}):Set<int>.of(chosenBooks!);
       if(ids!=null&&ids.isEmpty){change(()=>message='حدد كتابًا واحدًا على الأقل في النطاق المخصص.');return;}
       final omitted=more?submittedExclude:exclude.trim();
       final useLinked=more?submittedIncludeLinked:includeLinked;
       final nextLimit=more?(limit+100).clamp(100,500).toInt():100;
       final timer=Stopwatch()..start();
       final cancellation=StudioSearchCancellation();activeSearch=cancellation;
       change((){busy=true;message='';if(!more){results=[];total=null;resultFilter='';resultCategory=null;resultBook=null;resultSort='rank';resultField='all';collapsedGroups.clear();selectedHits.clear();filterRevision++;activeHit=null;elapsedMs=null;searchFromCache=false;linkedSearch=false;sourceLoaded=0;skippedLinks=0;missingLinkedBooks=0;linkedPlan=null;snippets.clear();}submittedTerm=input;submittedMode=queryMode;submittedScope=queryScope;submittedTitles=useTitles;submittedBooks=ids;submittedExclude=omitted;submittedIncludeLinked=useLinked;submittedField=field;});
       if(!more){searchHistory.remove(input);searchHistory.insert(0,input);if(searchHistory.length>20)searchHistory.removeLast();persist();}
       try{
         if(!more&&!useTitles&&ids!=null&&(ids.length==1||useLinked)){
           final prepared=await prepareLinkedSearch(ids,includeMultiple:useLinked,cancellation:cancellation);
           cancellation.check();if(!ctx.mounted||token!=generation)return;
           linkedPlan=prepared;
         }
         if(!ctx.mounted||token!=generation)return;
         final plan=linkedPlan;
         final cacheKey=studioSearchCacheKey(term:input,mode:queryMode,field:field,titles:useTitles,exclude:omitted,books:ids,limit:nextLimit);
         if(fresh)studioSearchCache.remove(cacheKey);
         final cached=plan==null&&!fresh?studioSearchCache.get(cacheKey):null;
         Map<String,dynamic> data;
         if(cached!=null){data=cached;}
         else{
           searchEngineRequests++;
           final engineTimer=Stopwatch()..start();
           try{
             final linked=field!='body'?await fieldResearch(plan,ids,field,queryMode,input,omitted,nextLimit,cancellation:cancellation):plan==null?null:await aliasScopedResearch(plan,queryMode,input,omitted,nextLimit,cancellation:cancellation);
             cancellation.check();
             data=linked??(ids==null&&omitted.isEmpty?await research(useTitles?'title':'page',queryMode,'',input,nextLimit,cancellation:cancellation):ids!=null&&ids.length==1&&omitted.isEmpty?await research(useTitles?'title':'page',queryMode,ids.first.toString(),input,nextLimit,cancellation:cancellation):await scopedResearch(useTitles?'title':'page',queryMode,ids,input,omitted,nextLimit,cancellation:cancellation));
             cancellation.check();
             if(mounted&&plan==null)studioSearchCache.put(cacheKey,data,nextLimit,books:ids);
           }finally{lastSearchEngineMs=engineTimer.elapsedMilliseconds;}
         }
         cancellation.check();
         if(!ctx.mounted||token!=generation)return;
         change((){total=data['count'] as int;results=(data['rows'] as List).cast<Map<String,String>>();limit=nextLimit;elapsedMs=timer.elapsedMilliseconds;searchFromCache=cached!=null;linkedSearch=data['alias_search']==true;sourceLoaded=(data['source_loaded'] as int?)??results.length;skippedLinks=(data['skipped'] as int?)??0;missingLinkedBooks=(data['missing_books'] as int?)??0;selectedHits.retainAll(results.map((r)=>r['id']!));if(!more)queryExpanded=false;snippets.clear();});
       }catch(e){if(cancellation.cancelled){searchCancelledRequests++;}else{searchFailedRequests++;}if(ctx.mounted&&token==generation)change(()=>message=cancellation.cancelled?'أُلغي البحث؛ لم تُضف نتائج غير مكتملة.':'تعذر البحث: $e');}
       finally{if(identical(activeSearch,cancellation))activeSearch=null;if(ctx.mounted&&token==generation)change(()=>busy=false);}
     }
     final bookCounts=studioResultBookCounts(results);
     final categoryCounts=<int,int>{};
     for(final entry in bookCounts.entries){final cat=byId[entry.key]?['book_category'];if(cat is int)categoryCounts[cat]=(categoryCounts[cat]??0)+entry.value;}
     if(resultSort=='proximity'&&(!identical(proximitySource,results)||proximityQuery!=submittedTerm)){proximityRanked=studioRankProximity(results,submittedTerm);proximitySource=results;proximityQuery=submittedTerm;}
     final shown=studioFilterSearchFields(studioSearchRows(resultSort=='proximity'?proximityRanked:results,byId,query:resultFilter,category:resultCategory,book:resultBook,sort:resultSort=='proximity'?'rank':resultSort),submittedTitles?'all':resultField);
     final selectedShown=studioSelectedSearchRows(shown,selectedHits);
     final groups=studioGroupSearchHits(shown,byId,resultGrouping);
     final presentation=studioSearchPresentation(shown,groups,collapsedGroups);
     final navigable=presentation.map((e)=>e.row).whereType<Map<String,String>>().toList();
     final shownBookCount=studioResultBookCounts(shown).length;
     void saveRecipe(){
       if(busy||total==null)return;
       final recipe=StudioSearchRecipe(term:submittedTerm,mode:submittedMode,field:submittedField,titles:submittedTitles,exclude:submittedExclude,books:submittedBooks,linked:submittedIncludeLinked);
       if(StudioSearchRecipe.parse(recipe.toJson())==null){change(()=>message='تعذر حفظ إعدادات البحث ضمن الحدود المدعومة.');return;}
       searchRecipes.removeWhere((r)=>r.identity==recipe.identity);
       searchRecipes.insert(0,recipe);
       if(searchRecipes.length>30)searchRecipes.removeLast();
       persist();
       change(()=>message=profileError.isEmpty?'حُفظت إعدادات البحث محليًا.':profileError);
     }
     Future<void> chooseRecipe()async{
       final recipe=await showDialog<StudioSearchRecipe>(context:ctx,builder:(d)=>StatefulBuilder(builder:(local,update)=>AlertDialog(title:const Text('عمليات البحث المحفوظة'),content:SizedBox(width:680,height:430,child:searchRecipes.isEmpty?const Center(child:Text('لا توجد عمليات بحث محفوظة بعد.')):ListView.builder(itemCount:searchRecipes.length,itemBuilder:(_,i){
         final item=searchRecipes[i];
         return ListTile(title:Text(item.term,maxLines:2,overflow:TextOverflow.ellipsis),subtitle:Text('${item.titles?'العناوين':studioSearchFieldLabel(item.field)} · ${item.books==null?'كل المكتبة':'${item.books!.length} كتاب'} · ${item.mode=='phrase'?'عبارة مرتبة':item.mode=='all'?'جميع الكلمات':'أي كلمة'}'),onTap:()=>Navigator.pop(d,item),trailing:IconButton(tooltip:'إزالة البحث المحفوظ',icon:const Icon(Icons.delete_outline),onPressed:(){update(()=>searchRecipes.remove(item));persist();}));
       })),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إغلاق'))])));
       if(!ctx.mounted)return;
       if(recipe==null){change((){});return;}
       final missing=recipe.books?.where((id)=>!byId.containsKey(id)).length??0;
       if(missing>0){change(()=>message='لا يمكن استعادة النطاق بدقة: $missing كتابًا غير موجود في الفهرس الحالي. لم يُوسّع نطاق البحث.');return;}
       change((){term=recipe.term;mode=recipe.mode;searchField=recipe.field;titlesOnly=recipe.titles;exclude=recipe.exclude;scope='';chosenBooks=recipe.books==null?null:Set<int>.of(recipe.books!);includeLinked=recipe.linked;queryExpanded=true;resultIndex++;message='استُعيدت الإعدادات؛ اضغط بحث لتنفيذها.';});
     }
     final bookOptions=<StudioCategory>[for(final entry in bookCounts.entries)(id:entry.key,label:'${str(byId[entry.key]?['book_name']??'كتاب ${entry.key}')} — ${str(byId[entry.key]?['author_name'])} (${entry.key})',count:entry.value)]..sort((a,b)=>b.count.compareTo(a.count));
     String snippet(Map<String,String> row)=>snippets.putIfAbsent(row['id']!,()=>excerpt(studioSearchHitText(row),submittedTerm));
     Future<void> exportResults({bool onlySelected=false})async{
       if(exporting||busy)return;
       final snapshot=List<Map<String,String>>.of(onlySelected?selectedShown:shown);
       if(snapshot.isEmpty)return;
       final termSnapshot=submittedTerm,modeSnapshot=submittedMode,scopeSnapshot=submittedBooks==null?'كل المكتبة':'${submittedBooks!.length} كتاب';
       final countSnapshot=total,excludedSnapshot=submittedExclude;
       final titlesSnapshot=submittedTitles,linkedSnapshot=linkedSearch,fieldSnapshot=submittedField,fullSnapshot=fullExport;
       final skippedSnapshot=skippedLinks,missingBooksSnapshot=missingLinkedBooks;
       change(()=>exporting=true);
       try{
         final destination=await fs.getSaveLocation(suggestedName:'Shamela-search-${DateTime.now().millisecondsSinceEpoch}.txt',acceptedTypeGroups:[const fs.XTypeGroup(label:'Text UTF-8',extensions:['txt'])]);
         if(destination==null||!ctx.mounted)return;
         final target=File(destination.path);
         final out=StringBuffer('نتائج بحث الشاملة — Shamela Studio\nالعبارة: $termSnapshot\nالنمط: $modeSnapshot\nالنطاق: $scopeSnapshot\nالكلمات المستبعدة: ${excludedSnapshot.isEmpty?'لا يوجد':excludedSnapshot}\nالمطابقات في الفهرس: $countSnapshot${linkedSnapshot?' وثيقة مصدر؛ قد ترتبط الوثيقة بأكثر من موضع.':''}\nروابط تعذر تتبعها: $skippedSnapshot\nكتب بلا ملف محلي في النطاق المرتبط: $missingBooksSnapshot\nالنتائج المصدرة: ${snapshot.length} من النتائج المحمّلة بعد التصفية${onlySelected?' (المحددة فقط)':''}\nنوع النتائج: ${titlesSnapshot?'عناوين الأبواب':studioSearchFieldLabel(fieldSnapshot)}\n${fullSnapshot?'النصوص المخزنة في الحقول المطابقة، وليست بالضرورة صفحات كاملة.':'المقتطفات من الحقل المخزن.'} تحقق من المصدر الكامل قبل الاستشهاد.\n\n');
         for(final row in snapshot){
           final id=row['id']!,book=byId[studioResultBookId(id)];
           out.writeln('${str(book?['book_name']??'كتاب غير معروف')} — ${str(book?['author_name'])}');
           out.writeln('معرف الموضع: $id · معرف وثيقة الفهرس: ${row['source_id']??id}');
           if(!titlesSnapshot)out.writeln('الحقل المطابق: ${studioSearchFieldLabel(row['matched_field']??'body')}');
           out.writeln(studioSearchExportText(row,titles:titlesSnapshot,full:fullSnapshot,excerptOf:(text)=>excerpt(text,termSnapshot)));out.writeln('\n────────────\n');
         }
         await target.create(exclusive:true);
         await target.writeAsString(out.toString(),encoding:utf8,flush:true);
         if(ctx.mounted)change(()=>message='تم تصدير ${snapshot.length} نتيجة إلى ${target.path}');
       }catch(e){if(ctx.mounted)change(()=>message='تعذر التصدير: $e');}
       finally{if(ctx.mounted)change(()=>exporting=false);}
     }
     return Dialog.fullscreen(child:Scaffold(backgroundColor:surface,appBar:AppBar(title:const Text('استوديو البحث العلمي'),leading:IconButton(tooltip:'إغلاق البحث',onPressed:()=>Navigator.pop(dialog),icon:const Icon(Icons.close))),body:Padding(padding:const EdgeInsets.fromLTRB(24,12,24,16),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       Row(children:[Expanded(child:Text(total==null?'إعدادات البحث':'البحث المنفذ: $submittedTerm',maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:ink,fontWeight:FontWeight.bold))),TextButton.icon(onPressed:()=>change(()=>queryExpanded=!queryExpanded),icon:Icon(queryExpanded?Icons.expand_less:Icons.expand_more),label:Text(queryExpanded?'طي الإعدادات':'تعديل البحث'))]),
       if(queryExpanded)ConstrainedBox(constraints:BoxConstraints(maxHeight:MediaQuery.sizeOf(ctx).height*0.38),child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       TextFormField(initialValue:term,autofocus:true,enabled:!busy,decoration:const InputDecoration(labelText:'العبارة أو الكلمات',prefixIcon:Icon(Icons.search)),onChanged:(v){term=v;},onFieldSubmitted:(_)=>run(),key:ValueKey('search-input-$resultIndex')),
       const SizedBox(height:10),
       Wrap(spacing:16,runSpacing:8,crossAxisAlignment:WrapCrossAlignment.center,children:[
         SegmentedButton<String>(segments:const [ButtonSegment(value:'phrase',label:Text('عبارة مرتبة')),ButtonSegment(value:'all',label:Text('جميع الكلمات')),ButtonSegment(value:'any',label:Text('أي كلمة'))],selected:{mode},showSelectedIcon:false,onSelectionChanged:busy?null:(v)=>change(()=>mode=v.first)),
         DropdownButton<String>(value:scope,items:[DropdownMenuItem(value:'',child:Text(chosenBooks==null?'جميع الكتب':'نطاق مخصص')),for(final entry in scopeChoices.entries)DropdownMenuItem(value:entry.key,child:Text(str(entry.value['book_name']).length>30?'${str(entry.value['book_name']).substring(0,30)}…':str(entry.value['book_name'])))],onChanged:busy?null:(v){if(v!=null)change((){scope=v;chosenBooks=null;});}),
         OutlinedButton.icon(onPressed:busy?null:()async{final b=await chooseBook(ctx);if(b!=null&&ctx.mounted)change((){final id=str(b['book_id']);scopeChoices[id]=b;scope=id;chosenBooks=null;});},icon:const Icon(Icons.menu_book),label:const Text('تحديد كتاب')),
         OutlinedButton.icon(onPressed:busy?null:()async{final ids=await chooseSearchScope(ctx,chosenBooks??(scope.isEmpty?<int>{}:<int>{int.parse(scope)}));if(ids!=null&&ctx.mounted)change((){chosenBooks=ids;scope='';});},icon:const Icon(Icons.checklist),label:Text(chosenBooks==null?'اختيار عدة كتب وأقسام':'${chosenBooks!.length} كتابًا محددًا')),
         if(!busy)StudioCategoryMenu(label:'الأقسام العلمية',options:studioOptions,initial:chosenBooks==null?{}:{for(final o in studioOptions)if(books.where((b)=>b['book_category']==o.id).every((b)=>chosenBooks!.contains(b['book_id'])))o.id},onApply:(v)=>change((){scope='';chosenBooks=v.isEmpty?null:scienceBookIds(books,v);})),
         FilterChip(label:const Text('عناوين الأبواب'),selected:titlesOnly,onSelected:busy?null:(v)=>change(()=>titlesOnly=v)),
         if(!titlesOnly)SegmentedButton<String>(segments:const [ButtonSegment(value:'body',label:Text('المتن')),ButtonSegment(value:'foot',label:Text('الحواشي')),ButtonSegment(value:'both',label:Text('كلاهما'))],selected:{searchField},showSelectedIcon:false,onSelectionChanged:busy?null:(v)=>change(()=>searchField=v.first)),
         if(!titlesOnly&&chosenBooks!=null&&chosenBooks!.length>1)FilterChip(label:const Text('تضمين الصفحات المرتبطة'),selected:includeLinked,onSelected:busy?null:(v)=>change(()=>includeLinked=v)),
         FilledButton.icon(onPressed:busy?null:()=>run(),icon:const Icon(Icons.search),label:const Text('بحث')),
         OutlinedButton.icon(onPressed:busy?null:()=>showPagedSearch(parent:ctx,initialTerm:term,initialMode:mode,initialField:searchField,initialExclude:exclude,initialTitles:titlesOnly,initialBooks:chosenBooks??(scope.isEmpty?null:<int>{int.parse(scope)})),icon:const Icon(Icons.view_list_outlined),label:const Text('بحث ممتد بلا حد 500')),
         OutlinedButton.icon(onPressed:busy?null:()=>run(fresh:true),icon:const Icon(Icons.refresh),label:const Text('بحث من الفهرس مباشرة')),
         if(busy)OutlinedButton.icon(onPressed:activeSearch?.cancelled==true?null:(){activeSearch?.cancel();change(()=>message='جارٍ إيقاف البحث...');},icon:const Icon(Icons.stop_circle_outlined),label:const Text('إلغاء البحث')),
         OutlinedButton.icon(onPressed:busy?null:chooseRecipe,icon:const Icon(Icons.bookmarks_outlined),label:Text('بحوث محفوظة (${searchRecipes.length})')),
         if(total!=null)OutlinedButton.icon(onPressed:busy?null:saveRecipe,icon:const Icon(Icons.bookmark_add_outlined),label:const Text('حفظ إعدادات البحث المنفذ')),
       ]),
       const SizedBox(height:10),
       TextFormField(key:ValueKey('exclude-$resultIndex'),initialValue:exclude,enabled:!busy,decoration:const InputDecoration(labelText:'استبعاد أي من هذه الكلمات (اختياري)',prefixIcon:Icon(Icons.remove_circle_outline)),onChanged:(v)=>exclude=v),
       ]))),
       if(busy&&!queryExpanded)Align(alignment:AlignmentDirectional.centerStart,child:TextButton.icon(onPressed:activeSearch?.cancelled==true?null:(){activeSearch?.cancel();change(()=>message='جارٍ إيقاف البحث...');},icon:const Icon(Icons.stop_circle_outlined),label:const Text('إلغاء البحث'))),
       if(busy)const LinearProgressIndicator(),
       if(message.isNotEmpty)SelectableText(message,style:TextStyle(color:message.startsWith('تعذر')?Theme.of(ctx).colorScheme.error:accent)),
       if(searchHistory.isNotEmpty&&!busy&&total==null)SizedBox(height:40,child:ListView(scrollDirection:Axis.horizontal,children:searchHistory.take(8).map((q)=>Padding(padding:const EdgeInsetsDirectional.only(end:6),child:ActionChip(label:Text(q.length>32?'${q.substring(0,32)}…':q),onPressed:()=>change((){term=q;resultIndex++;})))).toList())),
       if(total!=null)Padding(padding:const EdgeInsets.symmetric(vertical:8),child:Text(linkedSearch?'$total وثيقة مصدر مطابقة • حُمّلت $sourceLoaded وثيقة (حتى 500) • ${results.length} موضعًا في الكتب المحددة':'$total ${submittedTitles?'عنوانًا':'صفحة'} مطابقة في الفهرس • عرض ${results.length} نتيجة (حتى 500)${submittedBooks==null?' • جميع الكتب':' • نطاق ${submittedBooks!.length} كتاب'}')),
       if(total!=null&&!submittedTitles)Text('حقل البحث: ${studioSearchFieldLabel(submittedField)}${submittedField=='both'?' • العبارة أو جميع الكلمات يجب أن تتطابق داخل حقل واحد؛ لا ندمج كلمات الحقلين.':''}',style:TextStyle(color:muted,fontSize:12)),
       if(linkedSearch)Text('البحث بالمعرفات المرتبطة؛ روابط تعذر تتبعها: $skippedLinks. كتب بلا ملف محلي: $missingLinkedBooks. قد يتكرر النص في عدة مواضع.',style:TextStyle(color:muted,fontSize:12)),
       if(!linkedSearch)Text('البحث المرتبط تلقائي لكتاب واحد، واختياري لعدة كتب (حتى 100 كتاب و250 ألف موضع). البحث العام والعناوين يستخدمان الفهرس المباشر.',style:TextStyle(color:muted,fontSize:12)),
       if(total!=null&&sourceLoaded<total!&&limit<500)Align(alignment:AlignmentDirectional.centerStart,child:TextButton.icon(onPressed:busy?null:()=>run(more:true),icon:const Icon(Icons.expand_more),label:Text(linkedSearch?'تحميل 100 وثيقة مصدر إضافية':'تحميل 100 نتيجة إضافية'))),
       if(total!=null)ConstrainedBox(constraints:BoxConstraints(maxHeight:MediaQuery.sizeOf(ctx).height*0.27),child:SingleChildScrollView(child:Wrap(spacing:8,runSpacing:6,crossAxisAlignment:WrapCrossAlignment.center,children:[
         SizedBox(width:240,child:TextFormField(key:ValueKey('result-$filterRevision'),initialValue:resultFilter,decoration:const InputDecoration(hintText:'تصفية بالكتاب أو المؤلف',prefixIcon:Icon(Icons.filter_list,size:17)),onChanged:(v)=>change(()=>resultFilter=v))),
         StudioCategoryMenu(label:resultCategory==null?'كل الأقسام المحمّلة':str(studioFirst(categories.where((c)=>c['category_id']==resultCategory))?['category_name']),options:[for(final c in categories)if(categoryCounts.containsKey(c['category_id']))(id:c['category_id'] as int,label:str(c['category_name']),count:categoryCounts[c['category_id']]!)],initial:resultCategory==null?{}:{resultCategory!},single:true,onApply:(v)=>change(()=>resultCategory=studioFirst(v))),
         StudioCategoryMenu(label:resultBook==null?'كل كتب النتائج':str(byId[resultBook]?['book_name']??'كتاب $resultBook'),heading:'تحديد كتاب من النتائج',hint:'ابحث عن كتاب أو مؤلف...',emptyLabel:'لا توجد كتب مطابقة',options:bookOptions,initial:resultBook==null?{}:{resultBook!},single:true,onApply:(v)=>change(()=>resultBook=studioFirst(v))),
         PopupMenuButton<String>(tooltip:'ترتيب النتائج المحمّلة',initialValue:resultSort,onSelected:(v)=>change(()=>resultSort=v),itemBuilder:(_)=>const [PopupMenuItem(value:'rank',child:Text('ترتيب محرك البحث')),PopupMenuItem(value:'proximity',child:Text('تقارب الكلمات في النتائج المحمّلة')),PopupMenuItem(value:'book',child:Text('الكتاب ثم معرف الموضع')),PopupMenuItem(value:'author',child:Text('المؤلف ثم الكتاب'))],child:Padding(padding:const EdgeInsets.all(10),child:Icon(Icons.sort,color:accent,size:19))),
         IconButton(tooltip:'مسح تصفية النتائج',onPressed:busy?null:()=>change((){resultFilter='';resultBook=null;resultCategory=null;resultField='all';filterRevision++;}),icon:const Icon(Icons.filter_alt_off_outlined,size:19)),
         if(!submittedTitles&&submittedField=='both')DropdownButton<String>(value:resultField,items:const [DropdownMenuItem(value:'all',child:Text('كل الحقول المطابقة')),DropdownMenuItem(value:'body',child:Text('المتن فقط')),DropdownMenuItem(value:'foot',child:Text('الحواشي فقط')),DropdownMenuItem(value:'both',child:Text('كلا الحقلين'))],onChanged:busy?null:(v){if(v!=null)change(()=>resultField=v);}),
         DropdownButton<String>(value:resultGrouping,items:const [DropdownMenuItem(value:'none',child:Text('نتائج منفردة')),DropdownMenuItem(value:'book',child:Text('تجميع حسب الكتاب')),DropdownMenuItem(value:'author',child:Text('تجميع حسب المؤلف'))],onChanged:busy?null:(v){if(v!=null)change((){resultGrouping=v;collapsedGroups.clear();});}),
         if(groups.isNotEmpty)IconButton(tooltip:'طي أو توسيع كل المجموعات',onPressed:()=>change((){if(groups.every((g)=>collapsedGroups.contains(g.key))){collapsedGroups.clear();}else{collapsedGroups.addAll(groups.map((g)=>g.key));}}),icon:Icon(groups.every((g)=>collapsedGroups.contains(g.key))?Icons.unfold_more:Icons.unfold_less)),
         FilterChip(label:Text(fullExport?'تصدير النص المخزن':'تصدير المقتطفات'),selected:fullExport,onSelected:busy||exporting?null:(v)=>change(()=>fullExport=v)),
         OutlinedButton.icon(onPressed:busy||exporting||shown.isEmpty?null:()=>exportResults(),icon:const Icon(Icons.file_download_outlined,size:17),label:const Text('تصدير المصفّى')),
         if(selectedShown.isNotEmpty)OutlinedButton.icon(onPressed:busy||exporting?null:()=>exportResults(onlySelected:true),icon:const Icon(Icons.file_download,size:17),label:Text('تصدير المحدد (${selectedShown.length})')),
         if(shown.isNotEmpty)TextButton(onPressed:busy?null:()=>change((){if(selectedShown.length==shown.length){selectedHits.removeAll(shown.map((r)=>r['id']!));}else{selectedHits.addAll(shown.map((r)=>r['id']!));}}),child:Text(selectedShown.length==shown.length?'إلغاء تحديد المصفّى':'تحديد المصفّى')),
         if(selectedHits.isNotEmpty)TextButton(onPressed:busy?null:()=>change(()=>selectedHits.clear()),child:Text('مسح التحديد (${selectedHits.length})')),
         Text('${shown.length} نتيجة مصفّاة · $shownBookCount كتابًا · ${navigable.length} نتيجة موسّعة',style:TextStyle(color:muted,fontSize:12)),
         if(navigable.length<shown.length)Text('التصدير والتحديد يشملان المجموعات المطوية ضمن التصفية الحالية.',style:TextStyle(color:muted,fontSize:11)),
         if(elapsedMs!=null)Text('زمن آخر طلب: ${(elapsedMs!/1000).toStringAsFixed(2)} ث • ${searchFromCache?'نتائج محفوظة مؤقتًا':'بحث من الفهرس'}',style:TextStyle(color:muted,fontSize:11)),
       ]))),
       Expanded(child:LayoutBuilder(builder:(ctx,bounds){
         final wide=bounds.maxWidth>=950;
         final hit=studioFirst(navigable.where((r)=>r['id']==activeHit))??studioFirst(navigable);
         final list=shown.isEmpty?Center(child:Column(mainAxisSize:MainAxisSize.min,children:[Icon(Icons.manage_search,size:48,color:muted),const SizedBox(height:12),Text(total==null?'ابدأ بكتابة عبارة وحدد نطاق البحث':'لا توجد نتائج مطابقة',style:TextStyle(color:muted))])):ListView.separated(itemCount:presentation.length,separatorBuilder:(_,__)=>Divider(height:1,color:line),itemBuilder:(_,i){
           final entry=presentation[i],group=entry.group;
           if(group!=null){
             final folded=collapsedGroups.contains(group.key),count=studioSelectedSearchRows(group.rows,selectedHits).length;
             return Material(color:canvas,child:ListTile(dense:true,leading:Icon(folded?Icons.chevron_left:Icons.expand_more,color:accent),title:Text(group.label,maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(fontWeight:FontWeight.bold,color:ink)),subtitle:Text('${group.rows.length} نتيجة مصفّاة · $count محددة'),onTap:()=>change((){if(!collapsedGroups.remove(group.key))collapsedGroups.add(group.key);}),trailing:IconButton(tooltip:count==group.rows.length?'إلغاء تحديد المجموعة':'تحديد المجموعة',onPressed:busy?null:()=>change((){final next=studioToggleHitSelection(selectedHits,group.rows);selectedHits..clear()..addAll(next);}),icon:Icon(count==group.rows.length?Icons.check_box:count==0?Icons.check_box_outline_blank:Icons.indeterminate_check_box))));
           }
           final r=entry.row!,parts=r['id']!.split('-'),book=byId[int.tryParse(parts.first)];
           final chosen=hit?['id']==r['id'];
           return Material(color:chosen?active:surface,child:InkWell(onTap:busy?null:() {
             if(wide){change(()=>activeHit=r['id']);return;}
             final pageId=submittedTitles?titlePageId(int.parse(parts.first),int.parse(parts.last)):int.parse(parts.last);
             if(book!=null&&pageId!=null){Navigator.pop(dialog);openBook(book,targetPage:pageId,searchTerm:submittedTerm);}
           },child:Padding(padding:const EdgeInsets.all(13),child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
             Checkbox(value:selectedHits.contains(r['id']),onChanged:busy?null:(v)=>change((){if(v==true){selectedHits.add(r['id']!);}else{selectedHits.remove(r['id']);}}),visualDensity:VisualDensity.compact),
             if(book!=null)SizedBox(width:36,height:48,child:coverArt(book,compact:true))else Icon(Icons.article_outlined,color:muted),
             const SizedBox(width:10),
             Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
               Text(book==null?'كتاب غير معروف (${parts.first})':str(book['book_name']),maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(fontWeight:FontWeight.w700,color:ink)),
               Text(str(book?['author_name']),style:TextStyle(fontSize:12,color:muted)),
               if(!submittedTitles)Text('التطابق: ${studioSearchFieldLabel(r['matched_field']??'body')}',style:TextStyle(fontSize:11,color:accent)),
               if(r['source_id']!=null&&r['source_id']!=r['id'])Text('موضع ${r['id']} ← مصدر ${r['source_id']}',style:TextStyle(fontSize:11,color:muted)),
               const SizedBox(height:7),
               Text.rich(marked(snippet(r),submittedTerm,TextStyle(fontSize:14,height:1.65,color:ink,fontFamilyFallback:studioArabicFallbacks)),maxLines:wide?3:5,overflow:TextOverflow.ellipsis),
             ])),
             if(!wide&&book!=null)IconButton(tooltip:'معاينة المصدر',onPressed:busy?null:(){final pageId=submittedTitles?titlePageId(int.parse(parts.first),int.parse(parts.last)):int.parse(parts.last);if(pageId!=null)previewHit(dialog,book,pageId,pageMeta(book['book_id'] as int,pageId),submittedTerm,matchedField:submittedTitles?'body':r['matched_field']??'body');},icon:const Icon(Icons.visibility_outlined,size:19))else Icon(Icons.chevron_left,color:muted,size:18),
           ]))));
         });
         if(!wide)return list;
         return Row(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
           Expanded(flex:4,child:Container(decoration:BoxDecoration(border:Border.all(color:line),borderRadius:BorderRadius.circular(10)),clipBehavior:Clip.antiAlias,child:list)),
           const SizedBox(width:12),
           Expanded(flex:6,child:Column(children:[
             if(hit!=null)Row(children:[
               IconButton(tooltip:'النتيجة السابقة',onPressed:busy||navigable.indexOf(hit)<=0?null:()=>change(()=>activeHit=navigable[navigable.indexOf(hit)-1]['id']),icon:const Icon(Icons.chevron_right)),
               Expanded(child:Text('${navigable.indexOf(hit)+1} / ${navigable.length}',textAlign:TextAlign.center,style:TextStyle(color:muted,fontSize:12))),
               IconButton(tooltip:'النتيجة التالية',onPressed:busy||navigable.indexOf(hit)+1>=navigable.length?null:()=>change(()=>activeHit=navigable[navigable.indexOf(hit)+1]['id']),icon:const Icon(Icons.chevron_left)),
             ]),
             Expanded(child:studioSearchPreview(hit,submittedTitles,submittedTerm,dialog,busy)),
           ])),
         ]);
       })),

     ]))));
   })));}finally{activeSearch?.cancel();}
 }
 Future<void> showToc()async{
   final id=bookId;if(id==null||loading)return;
   final rows=List<Map<String,Object?>>.of(tocRows),pageList=List<Map<String,Object?>>.of(pages);
   if(rows.isEmpty){notice('لا يتوفر فهرس لهذا الكتاب');return;}
   final target=await showDialog<int>(context:studioContext,builder:(d)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(
     title:const Text('فهرس الكتاب'),content:SizedBox(width:720,height:520,child:_StudioOutline(rows:rows,pages:pageList,current:currentPageId,load:()=>loadStudioOutline(id),onOpen:(index)=>Navigator.pop(d,index))),
     actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إغلاق'))],
   )));
   if(mounted&&target!=null&&bookId==id&&target>=0&&target<pageList.length){
     final ix=pages.indexWhere((r)=>r['id']==pageList[target]['id']);if(ix>=0)await loadPage(ix);
   }
 }
 Future<void> showFootnotes()async{
   final id=bookId,pg=currentPageId,book=selected;if(id==null||pg==null||book==null)return;
   if(!researchReady&&liveReader==null){notice(researchError.isEmpty?'مساعد البحث غير جاهز':researchError);return;}
   final ref=citation(book,pages[pos]);
   await showDialog<void>(context:studioContext,builder:(d)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(title:const Text('حواشي الصفحة'),content:SizedBox(width:740,height:480,child:_StudioFootnotes(load:()=>readStoredFoot('$id-$pg'),font:readerFont,reference:'$ref\nمعرف الموضع: $id-$pg')),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إغلاق'))])));
 }
 Future<void> savePage()async{
   final id=bookId,pg=currentPageId;
   if(id==null||pg==null||body.isEmpty||loading)return;
   await saveCaptured(selected!,pg,body,citation(selected!,pages[pos]),context);
 }
 Future<void> showSaved()async{
   String filter='',mode='quotes',projectId='';
   Map<String,dynamic>? selectedItem;
   bool narrowPreview=false;
   await showDialog<void>(context:studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
     final rows=saved.where((item)=>studioSavedMatch(item,filter,projectId)).toList();
     final chosen=studioFirst(rows.where((x)=>identical(x,selectedItem)))??studioFirst(rows);
     final favoriteBooks=favorites.where(byId.containsKey).map((id)=>byId[id]!).where((b)=>commandScore(str(b['book_name']),str(b['author_name']),filter)>0).toList();
     Future<void> copyQuotes(List<Map<String,dynamic>> items)async{
       final content=items.map((item)=>'${item['text']}\n\n${item['citation']}${str(item['note']).isEmpty?'':'\nملاحظة: ${item['note']}'}').join('\n\n────────────\n\n');
       await Clipboard.setData(ClipboardData(text:content));
       if(ctx.mounted)ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content:Text('نُسخت الفوائد مع مصادرها')));
     }
     void openSource(Map<String,dynamic> item){
       final book=byId[item['book']],page=item['pageId'];
       if(book!=null&&page is int){Navigator.pop(dialog);openBook(book,targetPage:page);}
     }
     Future<void> removeQuote(Map<String,dynamic> item)async{
       final yes=await showDialog<bool>(context:ctx,builder:(d)=>AlertDialog(title:const Text('حذف الفائدة؟'),content:const Text('ستُحذف من المحفوظات والمشروعات المرتبطة بها. الاقتباسات المدرجة سابقًا في المسودات تبقى كما هي.'),actions:[TextButton(onPressed:()=>Navigator.pop(d,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(d,true),child:const Text('حذف'))]));
       if(yes==true&&ctx.mounted){setting(()=>saved.remove(item));change((){selectedItem=null;narrowPreview=false;});}
     }
     return Dialog.fullscreen(child:Scaffold(backgroundColor:canvas,appBar:AppBar(title:const Text('المحفوظات'),leading:IconButton(tooltip:'إغلاق المحفوظات',onPressed:()=>Navigator.pop(dialog),icon:const Icon(Icons.close))),body:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       studioBanner('دفتر الباحث','${studioNumber(saved.length)} فائدة محفوظة · ${studioNumber(favorites.length)} كتاب مفضل',Icons.bookmarks_outlined),
       const SizedBox(height:12),
       Wrap(spacing:8,runSpacing:8,crossAxisAlignment:WrapCrossAlignment.center,children:[
         SegmentedButton<String>(segments:const [ButtonSegment(value:'quotes',icon:Icon(Icons.bookmark_outline),label:Text('الفوائد')),ButtonSegment(value:'favorites',icon:Icon(Icons.star_border),label:Text('الكتب المفضلة'))],selected:{mode},showSelectedIcon:false,onSelectionChanged:(v)=>change((){mode=v.first;narrowPreview=false;})),
         SizedBox(width:270,child:TextField(decoration:const InputDecoration(hintText:'ابحث في المحفوظات',prefixIcon:Icon(Icons.search,size:18)),onChanged:(v)=>change((){filter=v;selectedItem=null;narrowPreview=false;}))),
         if(mode=='quotes')PopupMenuButton<String>(tooltip:'تصفية حسب المشروع',initialValue:projectId,onSelected:(v)=>change((){projectId=v;selectedItem=null;narrowPreview=false;}),itemBuilder:(_)=>[const PopupMenuItem(value:'',child:Text('كل الفوائد')),for(final p in projects)PopupMenuItem(value:str(p['id']),child:Text(str(p['name'])))],child:Padding(padding:const EdgeInsets.all(10),child:Row(mainAxisSize:MainAxisSize.min,children:[const Icon(Icons.folder_outlined,size:18),const SizedBox(width:6),ConstrainedBox(constraints:const BoxConstraints(maxWidth:150),child:Text(projectId.isEmpty?'كل المشروعات':str(studioFirst(projects.where((p)=>p['id']==projectId))?['name']),overflow:TextOverflow.ellipsis))]))),
         if(mode=='quotes')OutlinedButton.icon(onPressed:rows.isEmpty?null:()=>copyQuotes(rows),icon:const Icon(Icons.copy,size:17),label:const Text('نسخ النتائج')),
         if(mode=='quotes')TextButton(onPressed:saved.isEmpty?null:()=>copyQuotes(saved),child:const Text('نسخ جميع الفوائد')),
       ]),
       const SizedBox(height:10),
       Expanded(child:LayoutBuilder(builder:(context,box){
         final wide=box.maxWidth>=850;
         if(mode=='favorites')return studioPanel(favoriteBooks.isEmpty?const Center(child:Text('لا توجد كتب مفضلة مطابقة')):GridView.builder(padding:const EdgeInsets.all(12),gridDelegate:const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent:230,mainAxisExtent:270,crossAxisSpacing:12,mainAxisSpacing:12),itemCount:favoriteBooks.length,itemBuilder:(_,i){
           final book=favoriteBooks[i];return Card(clipBehavior:Clip.antiAlias,child:InkWell(onTap:(){Navigator.pop(dialog);openBook(book);},child:Padding(padding:const EdgeInsets.all(10),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
             Expanded(child:coverArt(book)),const SizedBox(height:7),Text(str(book['book_name']),maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontWeight:FontWeight.w600)),
             Row(children:[Expanded(child:Text(str(book['author_name']),maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:muted,fontSize:11))),IconButton(tooltip:'إزالة من المفضلة',onPressed:(){studioFavorite(book);change((){});},icon:Icon(Icons.star,color:accent,size:19))]),
           ]))));
         }));
         final list=rows.isEmpty?const Center(child:Text('لا توجد فوائد مطابقة')):ListView.separated(itemCount:rows.length,separatorBuilder:(_,__)=>Divider(height:1,color:line),itemBuilder:(_,i){
           final item=rows[i];return Material(color:identical(item,chosen)?active:surface,child:ListTile(
             leading:Icon(Icons.bookmark_outline,color:accent),title:Text(str(item['title']).isEmpty?str(item['citation']):str(item['title']),maxLines:2,overflow:TextOverflow.ellipsis),
             subtitle:Text(str(item['note']).isEmpty?excerpt(str(item['text']),''):str(item['note']),maxLines:3,overflow:TextOverflow.ellipsis),trailing:const Icon(Icons.chevron_left,size:16),
             onTap:()=>change((){selectedItem=item;narrowPreview=true;}),
           ));
         });
         final preview=chosen==null?const Center(child:Text('اختر فائدة للمعاينة')):SingleChildScrollView(padding:const EdgeInsets.all(22),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
           if(!wide)Align(alignment:AlignmentDirectional.centerStart,child:TextButton.icon(onPressed:()=>change(()=>narrowPreview=false),icon:const Icon(Icons.arrow_forward),label:const Text('قائمة الفوائد'))),
           Text('معاينة الفائدة',style:TextStyle(color:accent,fontSize:12,fontWeight:FontWeight.bold)),const SizedBox(height:8),
           if(str(chosen['title']).isNotEmpty)Text(str(chosen['title']),style:TextStyle(color:ink,fontSize:23,fontWeight:FontWeight.w700)),
           const SizedBox(height:6),SelectableText(str(chosen['citation']),style:TextStyle(color:muted,fontSize:13)),
           const SizedBox(height:16),Container(padding:const EdgeInsets.all(20),decoration:BoxDecoration(color:readerPaper,border:Border.all(color:line),borderRadius:BorderRadius.circular(8)),child:SelectableText(str(chosen['text']),style:TextStyle(color:ink,fontFamily:readerFont,fontSize:23,height:1.8))),
           if(str(chosen['note']).isNotEmpty)...[const SizedBox(height:14),Text('ملاحظة الباحث',style:TextStyle(color:accent,fontWeight:FontWeight.bold)),const SizedBox(height:5),SelectableText(str(chosen['note']))],
           const SizedBox(height:14),
           Wrap(spacing:6,runSpacing:6,children:[for(final p in projects.where((p)=>membership(chosen).contains(p['id'])))Chip(label:Text(str(p['name'])),avatar:const Icon(Icons.folder_outlined,size:15))]),
           const SizedBox(height:12),Wrap(spacing:8,runSpacing:8,children:[
             FilledButton.icon(onPressed:byId[chosen['book']]==null||chosen['pageId'] is! int?null:()=>openSource(chosen),icon:const Icon(Icons.menu_book_outlined,size:18),label:const Text('فتح المصدر')),
             OutlinedButton.icon(onPressed:()=>copyQuotes([chosen]),icon:const Icon(Icons.copy,size:17),label:const Text('نسخ')),
             OutlinedButton.icon(onPressed:()async{await editSaved(chosen,ctx);if(ctx.mounted)change((){});},icon:const Icon(Icons.edit_outlined,size:17),label:const Text('تعديل الملاحظة')),
             OutlinedButton.icon(onPressed:()async{await assignProject(chosen,ctx);if(ctx.mounted)change((){});},icon:const Icon(Icons.create_new_folder_outlined,size:17),label:const Text('إضافة إلى مشروع')),
             TextButton.icon(onPressed:()=>removeQuote(chosen),icon:const Icon(Icons.delete_outline,size:17),label:const Text('حذف')),
           ]),
         ]));
         if(!wide)return studioPanel(narrowPreview&&chosen!=null?preview:list);
         return Row(crossAxisAlignment:CrossAxisAlignment.stretch,children:[SizedBox(width:320,child:studioPanel(list)),const SizedBox(width:12),Expanded(child:studioPanel(preview))]);
       })),
     ]))));
   })));
 }

}
