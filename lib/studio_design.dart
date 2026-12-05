part of 'main.dart';

typedef StudioCategory=({int id,String label,int count});
class StudioMenuLabel extends StatelessWidget{
 const StudioMenuLabel(this.icon,this.label,{super.key});
 final IconData icon;
 final String label;
 @override Widget build(BuildContext context)=>Row(children:[Icon(icon,size:19),const SizedBox(width:10),Expanded(child:Text(label,maxLines:2,overflow:TextOverflow.ellipsis))]);
}
String studioBookMetadataText(Map<String,Object?> book,String category)=>[
 'الكتاب: ${str(book['book_name'])}',
 if(str(book['author_name']).trim().isNotEmpty)'المؤلف: ${str(book['author_name'])}',
 'القسم: $category',
 'معرف الكتاب: ${str(book['book_id'])}',
].join('\n');
Set<int> studioToggleVisibleCategories(Set<int> selected,Iterable<StudioCategory> visible){
 final ids=visible.map((o)=>o.id).toSet();
 if(ids.isEmpty)return Set<int>.of(selected);
 return selected.containsAll(ids)?(Set<int>.of(selected)..removeAll(ids)):{...selected,...ids};
}
String studioLibraryRoot(String? override,String fallback)=>override==null||override.trim().isEmpty?fallback:override.trim();
class StudioPending<K,V>{
 final _pending=<K,Future<V>>{};
 bool contains(K key)=>_pending.containsKey(key);
 Future<V>? existing(K key)=>_pending[key];
 int get length=>_pending.length;
 Future<V> run(K key,Future<V> Function() load){
   final current=_pending[key];if(current!=null)return current;
   final future=Future<V>.sync(load).whenComplete((){_pending.remove(key);});
   _pending[key]=future;return future;
 }
}
// A single foreground-first reader queue. An active request is never interrupted,
// because the line protocol must consume its exact response before the next ID.
class StudioPrefetchCancelled implements Exception{
 const StudioPrefetchCancelled();
}
class _StudioReadJob<K,V>{
 _StudioReadJob(this.key,this.load,this.background,this.stillWanted);
 final K key;
 final Future<V> Function() load;
 bool background;
 final bool Function()? stillWanted;
 final result=Completer<V>();
}
class StudioReadQueue<K,V>{
 final _jobs=<K,_StudioReadJob<K,V>>{};
 final _waiting=<_StudioReadJob<K,V>>[];
 bool _active=false,_closed=false;
 int promoted=0,discarded=0;
 int get length=>_jobs.length;
 int get queued=>_waiting.length;
 int get foregroundWaiting=>_waiting.where((job)=>!job.background).length;
 bool contains(K key)=>_jobs.containsKey(key);
 Future<V>? existing(K key)=>_jobs[key]?.result.future;
 Future<V> run(K key,Future<V> Function() load,{bool background=false,bool Function()? stillWanted}){
   if(_closed)return Future<V>.error(StateError('Reader queue closed'));
   final current=_jobs[key];
   if(current!=null){
     if(!background&&current.background){current.background=false;promoted++;}
     return current.result.future;
   }
   final job=_StudioReadJob<K,V>(key,load,background,stillWanted);
   _jobs[key]=job;_waiting.add(job);
   scheduleMicrotask(_drain);
   return job.result.future;
 }
 void _discard(_StudioReadJob<K,V> job){
   _jobs.remove(job.key);discarded++;
   job.result.completeError(const StudioPrefetchCancelled());
 }
 void _drain(){
   if(_closed||_active)return;
   while(_waiting.isNotEmpty){
     final firstForeground=_waiting.indexWhere((job)=>!job.background);
     final job=_waiting.removeAt(firstForeground<0?0:firstForeground);
     if(job.background&&job.stillWanted!=null&&!job.stillWanted!()){
       _discard(job);continue;
     }
     _active=true;unawaited(_execute(job));return;
   }
 }
 Future<void> _execute(_StudioReadJob<K,V> job)async{
   try{job.result.complete(await job.load());}
   catch(error,stack){job.result.completeError(error,stack);}
   finally{_jobs.remove(job.key);_active=false;scheduleMicrotask(_drain);}
 }
 void close(){
   if(_closed)return;
   _closed=true;
   for(final job in _waiting){_discard(job);}
   _waiting.clear();
 }
}
// Bounded LRU, including cached empty strings. No failures are cached.
class StudioMemoryCache<K,V extends Object>{
 StudioMemoryCache(this.capacity,{this.maxWeight,this.weigh}):assert(capacity>0),assert(maxWeight==null||maxWeight>0);
 final int capacity;
 final int? maxWeight;
 final int Function(V)? weigh;
 final _values=<K,V>{};
 final _weights=<K,int>{};
 int weight=0,evictions=0,oversized=0;
 int get length=>_values.length;
 bool containsKey(K key)=>_values.containsKey(key);
 V? operator [](K key)=>_values[key];
 V? get(K key){
   final value=_values.remove(key);
   if(value!=null)_values[key]=value;
   return value;
 }
 void _remove(K key){
   _values.remove(key);weight-=_weights.remove(key)??0;
 }
 void remove(K key)=>_remove(key);
 void put(K key,V value){
   _remove(key);
   final cost=(weigh?.call(value)??1).clamp(0,0x7fffffff).toInt();
   if(maxWeight!=null&&cost>maxWeight!){oversized++;return;}
   _values[key]=value;_weights[key]=cost;weight+=cost;
   while(_values.length>capacity||(maxWeight!=null&&weight>maxWeight!)){
     _remove(_values.keys.first);evictions++;
   }
 }
 void clear(){_values.clear();_weights.clear();weight=0;}
}
const studioPageBudget=12*1024*1024,studioCoverBudget=24*1024*1024,studioFootBudget=4*1024*1024;
int studioTextWeight(String text)=>text.length*2+128;
int studioPageWeight(ReaderPage page)=>studioTextWeight(page.text)+(page.headings.length+page.sourceRed.length)*32+page.images.fold<int>(0,(n,i)=>n+studioTextWeight(i.source)+studioTextWeight(i.alt));
String studioCacheMiB(int bytes)=>(bytes/1048576).toStringAsFixed(2);
typedef StudioBookMetadata=({List<Map<String,Object?>> pages,List<Map<String,Object?>> headings});
String studioExactStoredFoot(Map<String,dynamic> result,String key){
 if(!RegExp(r'^\d+-\d+$').hasMatch(key))throw const FormatException('Invalid page ID');
 final rows=result['rows'];
 if(result['count']!=1||rows is! List||rows.length!=1)throw const FormatException('Expected exactly one stored page');
 final row=rows.single;
 if(row is! Map||row['id']!=key)throw const FormatException('Stored page ID mismatch');
 final foot=row['foot'];
 if(foot is! String)throw const FormatException('Stored foot field is invalid');
 return parseReaderPage(foot).text;
}
bool studioMissingBody(String message)=>message.contains('SHAMELA_NO_BODY')||message.contains('java.io.IOException: Missing body');
typedef StudioDisplayPage=({String text,bool footOnly});
const studioFootLabel='المحتوى من حقل foot للوثيقة المرتبطة بالموضع؛ المتن غير متاح.';
const studioArabicFallbacks=['Arabic Typesetting','Traditional Arabic','Arial','Tahoma','Segoe UI Symbol'];

// Unicode compatibility mappings limited to single Arabic letters and lam-alef.
// Preserve religious and ornamental ligatures, private-use glyphs, marks and controls.
const _studioArabicForms=<int,String>{
 0xFB50:'ٱ',0xFB51:'ٱ',0xFB52:'ٻ',0xFB53:'ٻ',0xFB54:'ٻ',0xFB55:'ٻ',
 0xFB56:'پ',0xFB57:'پ',0xFB58:'پ',0xFB59:'پ',0xFB5A:'ڀ',0xFB5B:'ڀ',
 0xFB5C:'ڀ',0xFB5D:'ڀ',0xFB5E:'ٺ',0xFB5F:'ٺ',0xFB60:'ٺ',0xFB61:'ٺ',
 0xFB62:'ٿ',0xFB63:'ٿ',0xFB64:'ٿ',0xFB65:'ٿ',0xFB66:'ٹ',0xFB67:'ٹ',
 0xFB68:'ٹ',0xFB69:'ٹ',0xFB6A:'ڤ',0xFB6B:'ڤ',0xFB6C:'ڤ',0xFB6D:'ڤ',
 0xFB6E:'ڦ',0xFB6F:'ڦ',0xFB70:'ڦ',0xFB71:'ڦ',0xFB72:'ڄ',0xFB73:'ڄ',
 0xFB74:'ڄ',0xFB75:'ڄ',0xFB76:'ڃ',0xFB77:'ڃ',0xFB78:'ڃ',0xFB79:'ڃ',
 0xFB7A:'چ',0xFB7B:'چ',0xFB7C:'چ',0xFB7D:'چ',0xFB7E:'ڇ',0xFB7F:'ڇ',
 0xFB80:'ڇ',0xFB81:'ڇ',0xFB82:'ڍ',0xFB83:'ڍ',0xFB84:'ڌ',0xFB85:'ڌ',
 0xFB86:'ڎ',0xFB87:'ڎ',0xFB88:'ڈ',0xFB89:'ڈ',0xFB8A:'ژ',0xFB8B:'ژ',
 0xFB8C:'ڑ',0xFB8D:'ڑ',0xFB8E:'ک',0xFB8F:'ک',0xFB90:'ک',0xFB91:'ک',
 0xFB92:'گ',0xFB93:'گ',0xFB94:'گ',0xFB95:'گ',0xFB96:'ڳ',0xFB97:'ڳ',
 0xFB98:'ڳ',0xFB99:'ڳ',0xFB9A:'ڱ',0xFB9B:'ڱ',0xFB9C:'ڱ',0xFB9D:'ڱ',
 0xFB9E:'ں',0xFB9F:'ں',0xFBA0:'ڻ',0xFBA1:'ڻ',0xFBA2:'ڻ',0xFBA3:'ڻ',
 0xFBA4:'ۀ',0xFBA5:'ۀ',0xFBA6:'ہ',0xFBA7:'ہ',0xFBA8:'ہ',0xFBA9:'ہ',
 0xFBAA:'ھ',0xFBAB:'ھ',0xFBAC:'ھ',0xFBAD:'ھ',0xFBAE:'ے',0xFBAF:'ے',
 0xFBB0:'ۓ',0xFBB1:'ۓ',0xFBD3:'ڭ',0xFBD4:'ڭ',0xFBD5:'ڭ',0xFBD6:'ڭ',
 0xFBD7:'ۇ',0xFBD8:'ۇ',0xFBD9:'ۆ',0xFBDA:'ۆ',0xFBDB:'ۈ',0xFBDC:'ۈ',
 0xFBDE:'ۋ',0xFBDF:'ۋ',0xFBE0:'ۅ',0xFBE1:'ۅ',0xFBE2:'ۉ',0xFBE3:'ۉ',
 0xFBE4:'ې',0xFBE5:'ې',0xFBE6:'ې',0xFBE7:'ې',0xFBE8:'ى',0xFBE9:'ى',
 0xFBFC:'ی',0xFBFD:'ی',0xFBFE:'ی',0xFBFF:'ی',0xFE80:'ء',0xFE81:'آ',
 0xFE82:'آ',0xFE83:'أ',0xFE84:'أ',0xFE85:'ؤ',0xFE86:'ؤ',0xFE87:'إ',
 0xFE88:'إ',0xFE89:'ئ',0xFE8A:'ئ',0xFE8B:'ئ',0xFE8C:'ئ',0xFE8D:'ا',
 0xFE8E:'ا',0xFE8F:'ب',0xFE90:'ب',0xFE91:'ب',0xFE92:'ب',0xFE93:'ة',
 0xFE94:'ة',0xFE95:'ت',0xFE96:'ت',0xFE97:'ت',0xFE98:'ت',0xFE99:'ث',
 0xFE9A:'ث',0xFE9B:'ث',0xFE9C:'ث',0xFE9D:'ج',0xFE9E:'ج',0xFE9F:'ج',
 0xFEA0:'ج',0xFEA1:'ح',0xFEA2:'ح',0xFEA3:'ح',0xFEA4:'ح',0xFEA5:'خ',
 0xFEA6:'خ',0xFEA7:'خ',0xFEA8:'خ',0xFEA9:'د',0xFEAA:'د',0xFEAB:'ذ',
 0xFEAC:'ذ',0xFEAD:'ر',0xFEAE:'ر',0xFEAF:'ز',0xFEB0:'ز',0xFEB1:'س',
 0xFEB2:'س',0xFEB3:'س',0xFEB4:'س',0xFEB5:'ش',0xFEB6:'ش',0xFEB7:'ش',
 0xFEB8:'ش',0xFEB9:'ص',0xFEBA:'ص',0xFEBB:'ص',0xFEBC:'ص',0xFEBD:'ض',
 0xFEBE:'ض',0xFEBF:'ض',0xFEC0:'ض',0xFEC1:'ط',0xFEC2:'ط',0xFEC3:'ط',
 0xFEC4:'ط',0xFEC5:'ظ',0xFEC6:'ظ',0xFEC7:'ظ',0xFEC8:'ظ',0xFEC9:'ع',
 0xFECA:'ع',0xFECB:'ع',0xFECC:'ع',0xFECD:'غ',0xFECE:'غ',0xFECF:'غ',
 0xFED0:'غ',0xFED1:'ف',0xFED2:'ف',0xFED3:'ف',0xFED4:'ف',0xFED5:'ق',
 0xFED6:'ق',0xFED7:'ق',0xFED8:'ق',0xFED9:'ك',0xFEDA:'ك',0xFEDB:'ك',
 0xFEDC:'ك',0xFEDD:'ل',0xFEDE:'ل',0xFEDF:'ل',0xFEE0:'ل',0xFEE1:'م',
 0xFEE2:'م',0xFEE3:'م',0xFEE4:'م',0xFEE5:'ن',0xFEE6:'ن',0xFEE7:'ن',
 0xFEE8:'ن',0xFEE9:'ه',0xFEEA:'ه',0xFEEB:'ه',0xFEEC:'ه',0xFEED:'و',
 0xFEEE:'و',0xFEEF:'ى',0xFEF0:'ى',0xFEF1:'ي',0xFEF2:'ي',0xFEF3:'ي',
 0xFEF4:'ي',0xFEF5:'لآ',0xFEF6:'لآ',0xFEF7:'لأ',0xFEF8:'لأ',0xFEF9:'لإ',
 0xFEFA:'لإ',0xFEFB:'لا',0xFEFC:'لا',
};
String studioArabicReadingPreview(String text){
 if(!text.runes.any(_studioArabicForms.containsKey))return text;
 return text.runes.map((cp)=>_studioArabicForms[cp]??String.fromCharCode(cp)).join();
}
String studioArabicHighlightFold(String text)=>norm(studioArabicReadingPreview(text)).replaceAll('ة','ه').replaceAll('ؤ','و').replaceAll('ی','ي').toLowerCase();
final _studioHighlightWords=RegExp(r'[\u0621-\u065F\u0670-\u06ED\uFB50-\uFDFF\uFE70-\uFEFCa-zA-Z0-9]+');
List<({int start,int end})> studioArabicHighlightRanges(String text,String query){
 final terms=_studioHighlightWords.allMatches(query).map((m)=>studioArabicHighlightFold(m.group(0)!)).where((s)=>s.isNotEmpty).toSet();
 if(terms.isEmpty)return [];
 return [for(final m in _studioHighlightWords.allMatches(text))if(terms.contains(studioArabicHighlightFold(m.group(0)!)))(start:m.start,end:m.end)];
}

int studioSafeEnd(String text,int end){
 if(end>0&&end<text.length&&text.codeUnitAt(end)>=0xDC00&&text.codeUnitAt(end)<=0xDFFF)return end-1;
 return end;
}
// The existing Java helper caps the exact-ID search at two hits.
class StudioExactPageCountException implements Exception {
 const StudioExactPageCountException(this.id,this.count);
 final String id;
 final int count;
 @override String toString()=> '$id: ${count==0?'no exact document':'at least two exact documents'}';
}
String studioExactPageProblem(String error){
 if(RegExp(r'\b\d+-\d+: no exact document\b').hasMatch(error)||RegExp(r'Expected one exact document for \d+-\d+, got 0\b').hasMatch(error))return 'missing';
 if(RegExp(r'\b\d+-\d+: at least two exact documents\b').hasMatch(error)||RegExp(r'Expected one exact document for \d+-\d+, got 2\b').hasMatch(error))return 'duplicate';
 return '';
}
({String body,String foot}) studioDecodeLivePage(String line,String id){
 final fields=line.split('\t');
 if(fields.length==3&&fields[0]==id&&fields[1]=='ERR'){
   final message=utf8.decode(base64Decode(fields[2]));
   if(message=='java.io.IOException: Expected one exact document, got 0')throw StudioExactPageCountException(id,0);
   if(message=='java.io.IOException: Expected one exact document, got 2')throw StudioExactPageCountException(id,2);
   throw FormatException('Exact-page request failed: $message');
 }
 if(fields.length!=4||fields[0]!=id||fields[1]!='OK')throw const FormatException('Invalid exact-page response');
 return (body:utf8.decode(base64Decode(fields[2])),foot:utf8.decode(base64Decode(fields[3])));
}
class StudioLiveReader{
 StudioLiveReader(this.executable,this.arguments);
 final String executable;
 final List<String> arguments;
 Process? _process;
 StreamIterator<String>? _lines;
 Future<void> _tail=Future<void>.value();
 bool _closed=false;
 Future<void>? _warming;
 Future<void> warm()=>_closed?Future<void>.error(StateError('Reader closed')):(_warming??=_start());
 Future<void> _start()async{
   if(_closed)throw StateError('Reader closed');
   final proc=await Process.start(executable,arguments);
   if(_closed){proc.kill();throw StateError('Reader closed');}
   _process=proc;
   proc.stderr.listen((_) {},onError:(Object _) {});
   unawaited(proc.exitCode.then<void>((_){}));
   final lines=StreamIterator(proc.stdout.transform(utf8.decoder).transform(const LineSplitter()));
   _lines=lines;
   if(!await lines.moveNext().timeout(const Duration(seconds:30))||lines.current!='READY')throw StateError('Live reader did not initialize');
 }
 Future<({String body,String foot})> read(String id){
   final next=_tail.then((_)async{
     if(_closed)throw StateError('Reader closed');
     await warm();
     final proc=_process!,lines=_lines!;
     proc.stdin.writeln(id);
     await proc.stdin.flush();
     if(!await lines.moveNext().timeout(const Duration(seconds:15)))throw StateError('Live reader ended');
     return studioDecodeLivePage(lines.current,id);
   });
   _tail=next.then<void>((_) {},onError:(Object ex,StackTrace _){if(ex is! StudioExactPageCountException)close();});
   return next;
 }
 void close(){
   _closed=true;
   _process?.kill();
   final lines=_lines;
   if(lines!=null)unawaited(lines.cancel().catchError((Object _){}));
   _lines=null;_process=null;
 }
}
String studioSymbolReport(String text){
 final counts=<int,int>{};
 for(final cp in text.runes){
   if((cp>=0xE000&&cp<=0xF8FF)||(cp>=0xF0000&&cp<=0xFFFFD)||(cp>=0x100000&&cp<=0x10FFFD)||cp==0xFFFD||(cp>=0x202A&&cp<=0x202E)||(cp>=0x2066&&cp<=0x2069)||(cp>=0xFB50&&cp<=0xFDFF)||(cp>=0xFE70&&cp<=0xFEFC))counts[cp]=(counts[cp]??0)+1;
 }
 return counts.isEmpty?'لم تُرصد رموز خاصة ضمن الفئات المفحوصة.':counts.entries.map((e)=>'U+${e.key.toRadixString(16).toUpperCase().padLeft(4,'0')} × ${e.value}').join('\n');
}
int? studioResultBookId(String id)=>int.tryParse(id.split('-').first);
Map<int,int> studioResultBookCounts(List<Map<String,String>> rows){
 final counts=<int,int>{};
 for(final row in rows){final id=studioResultBookId(row['id']??'');if(id!=null)counts[id]=(counts[id]??0)+1;}
 return counts;
}
List<Map<String,String>> studioSearchRows(List<Map<String,String>> rows,Map<int,Map<String,Object?>> books,{String query='',int? category,int? book,String sort='rank'}){
 final q=norm(query.trim());
 final result=rows.where((r){
   final id=studioResultBookId(r['id']??'');
   final b=books[id];
   return (book==null||id==book)&&(category==null||b?['book_category']==category)&&norm('${str(b?['book_name'])} ${str(b?['author_name'])}').contains(q);
 }).toList();
 if(sort=='rank')return result;
 final rank={for(var i=0;i<rows.length;i++)rows[i]['id']:i};
 result.sort((a,b){
   final ai=studioResultBookId(a['id']??''),bi=studioResultBookId(b['id']??'');
   final aa=books[ai],bb=books[bi];
   if(sort=='author'){final c=norm(str(aa?['author_name'])).compareTo(norm(str(bb?['author_name'])));if(c!=0)return c;}
   final c=norm(str(aa?['book_name'])).compareTo(norm(str(bb?['book_name'])));if(c!=0)return c;
   final ids=(ai??0).compareTo(bi??0);if(ids!=0)return ids;
   final pos=(int.tryParse((a['id']??'').split('-').last)??0).compareTo(int.tryParse((b['id']??'').split('-').last)??0);
   return pos!=0?pos:(rank[a['id']]??0).compareTo(rank[b['id']]??0);
 });
 return result;
}

class StudioPalette{
 const StudioPalette(this.name,this.canvas,this.surface,this.ink,this.muted,this.line,this.accent,this.active,this.paper,this.darkCanvas,this.darkSurface,this.darkAccent,this.darkActive,this.darkPaper);
 final String name;
 final Color canvas,surface,ink,muted,line,accent,active,paper,darkCanvas,darkSurface,darkAccent,darkActive,darkPaper;
}
const studioPalettes=<String,StudioPalette>{
 'heritage':StudioPalette('التراث المعاصر',Color(0xfff5f2eb),Color(0xfffcfaf6),Color(0xff202e2b),Color(0xff6e756b),Color(0xffe2ddd2),Color(0xff326b54),Color(0xffe5ece5),Color(0xfffaf6eb),Color(0xff17191e),Color(0xff1e2127),Color(0xff9fceb0),Color(0xff2b3835),Color(0xff202925)),
 'research':StudioPalette('استوديو الباحث',Color(0xffeef1f6),Color(0xfffafbfe),Color(0xff202b40),Color(0xff586477),Color(0xffd7deea),Color(0xff3c6292),Color(0xffdfe8f5),Color(0xfff8fafc),Color(0xff151922),Color(0xff202633),Color(0xffa9c7f1),Color(0xff2c3b51),Color(0xff202734)),
 'sand':StudioPalette('الورق والمخطوط',Color(0xffeee8dc),Color(0xfffbf6ec),Color(0xff3b3026),Color(0xff756858),Color(0xffded1bc),Color(0xff805e37),Color(0xffeee0cb),Color(0xfff7eedc),Color(0xff211d19),Color(0xff2b2520),Color(0xffe1bf88),Color(0xff483a2b),Color(0xff302820)),
};
class StudioPreferences{
 const StudioPreferences({this.palette='heritage',this.motion=true,this.dense=false,this.restoreSession=false,this.railCollapsed=false,this.catalogWidth=360,this.readerMeasure=780,this.readerFillWidth=false,this.inspector=false,this.headings=true,this.tabs=const [],this.browseLayout='gallery',this.browseInspector=false,this.galleryDensity='comfortable',this.catalogMatch='phrase',this.catalogOrder=0,this.pinnedCategories=const [],this.readerAppearance=const StudioReaderAppearance(),this.menuAppearance=const StudioMenuAppearance(),this.continuous=true,this.outlineRail=true});
 final String palette;
 final bool motion,dense,restoreSession,railCollapsed,inspector,headings,readerFillWidth;
 final double catalogWidth,readerMeasure;
 final List<int> tabs,pinnedCategories;
 final String browseLayout,galleryDensity,catalogMatch;
 final bool browseInspector;
 final int catalogOrder;
 final bool continuous,outlineRail;
 final StudioReaderAppearance readerAppearance;
 final StudioMenuAppearance menuAppearance;
 factory StudioPreferences.fromJson(Object? raw){
   final data=raw is Map?raw:const <String,Object?>{};
   double number(String key,double fallback,double low,double high){
     final value=data[key];return value is num&&value.isFinite?value.clamp(low,high).toDouble():fallback;
   }
   final name=str(data['palette']),items=data['tabs'],pins=data['pinnedCategories'];
   return StudioPreferences(palette:studioPalettes.containsKey(name)?name:'heritage',motion:data['motion']!=false,dense:data['dense']==true,restoreSession:data['restoreSession']==true,railCollapsed:data['railCollapsed']==true,catalogWidth:number('catalogWidth',360,260,680),readerMeasure:number('readerMeasure',780,600,1100),readerFillWidth:data['readerFillWidth']==true,inspector:data['inspector']==true,headings:data['headings']!=false,tabs:items is List?items.whereType<int>().where((id)=>id>0).toSet().take(60).toList():const [],browseLayout:['gallery','list','classic'].contains(data['browseLayout'])?str(data['browseLayout']):'gallery',browseInspector:data['browseInspector']==true,galleryDensity:data['galleryDensity']=='compact'?'compact':'comfortable',catalogMatch:data['catalogMatch']=='words'?'words':'phrase',catalogOrder:data['catalogOrder'] is int&&(data['catalogOrder'] as int)>=0&&(data['catalogOrder'] as int)<=3?data['catalogOrder'] as int:0,pinnedCategories:pins is List?pins.whereType<int>().where((id)=>id>0).toSet().take(40).toList():const [],readerAppearance:StudioReaderAppearance.fromJson(data['readerAppearance']),menuAppearance:StudioMenuAppearance.fromJson(data['menuAppearance']),continuous:data['continuous']!=false,outlineRail:data['outlineRail']!=false);
 }
 Map<String,Object?> toJson()=>{'palette':palette,'motion':motion,'dense':dense,'restoreSession':restoreSession,'railCollapsed':railCollapsed,'catalogWidth':catalogWidth,'readerMeasure':readerMeasure,'readerFillWidth':readerFillWidth,'inspector':inspector,'headings':headings,'tabs':tabs,'browseLayout':browseLayout,'browseInspector':browseInspector,'galleryDensity':galleryDensity,'catalogMatch':catalogMatch,'catalogOrder':catalogOrder,'pinnedCategories':pinnedCategories,'readerAppearance':readerAppearance.toJson(),'menuAppearance':menuAppearance.toJson(),'continuous':continuous,'outlineRail':outlineRail};
}

// Identity comes from the original primary-author ID, never a display-name guess.
Map<int,List<Map<String,Object?>>> studioAuthorGroups(List<Map<String,Object?>> books){
 final groups=<int,List<Map<String,Object?>>>{};
 for(final b in books){final id=b['main_author'];if(id is int&&id>0&&str(b['author_name']).trim().isNotEmpty)(groups[id]??=[]).add(b);}
 return groups;
}
bool studioSavedMatch(Map<String,dynamic> item,String query,String projectId){
 final projects=item['projects'];
 if(projectId.isNotEmpty&&(projects is! List||!projects.contains(projectId)))return false;
 return norm('${str(item['title'])} ${str(item['citation'])} ${str(item['text'])} ${str(item['note'])}').contains(norm(query.trim()));
}
class StudioMark extends StatelessWidget{
 const StudioMark({super.key});
 @override Widget build(BuildContext context)=>Semantics(label:'Shamela Studio',child:CustomPaint(size:const Size(40,40),painter:_StudioMarkPainter()));
}
class _StudioMarkPainter extends CustomPainter{
 @override void paint(Canvas canvas,Size size){
   canvas.save();canvas.scale(size.width/40,size.height/40);
   final border=Paint()..color=const Color(0xffb79b69)..style=PaintingStyle.stroke..strokeWidth=1.1..strokeJoin=StrokeJoin.round;
   final gold=Paint()..color=const Color(0xffead9b1)..style=PaintingStyle.stroke..strokeWidth=1.65..strokeCap=StrokeCap.round..strokeJoin=StrokeJoin.round;
   canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(.6,.6,38.8,38.8),const Radius.circular(10)),Paint()..color=const Color(0xff203e36));
   canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(.6,.6,38.8,38.8),const Radius.circular(10)),border);
   final arch=Path()..moveTo(9,23)..lineTo(9,16)..quadraticBezierTo(9,10,20,5)..quadraticBezierTo(31,10,31,16)..lineTo(31,23);
   canvas.drawPath(arch,border);
   final book=Path()..moveTo(20,32)..quadraticBezierTo(14,26,7,28)..lineTo(7,18)..quadraticBezierTo(15,17,20,23)..quadraticBezierTo(25,17,33,18)..lineTo(33,28)..quadraticBezierTo(26,26,20,32)..lineTo(20,23);
   canvas.drawPath(book,gold);
   canvas.drawPath(Path()..moveTo(11,23)..quadraticBezierTo(15,22,17,25)..moveTo(29,23)..quadraticBezierTo(25,22,23,25),border);
   canvas.restore();
 }
 @override bool shouldRepaint(covariant _StudioMarkPainter oldDelegate)=>false;
}

T? studioFirst<T>(Iterable<T> items)=>items.isEmpty?null:items.first;
const studioGroups=<String,List<int>>{
 'القرآن وعلومه':[3,4,5],
 'الحديث والسنة':[6,7,8,9,10],
 'الفقه وأصوله':[11,12,14,15,16,17,18,19,20,21,22],
 'العقيدة والفكر':[1,2,13,23],
 'التاريخ والتراجم':[24,25,26,27,28],
 'اللغة والأدب':[29,30,31,32,33,34,35],
 'بقية العلوم':[36,37,38,39,40],
};
Map<String,List<StudioCategory>> groupStudioCategories(List<StudioCategory> options){
 final result=<String,List<StudioCategory>>{};
 final assigned=<int>{};
 for(final entry in studioGroups.entries){
   final group=options.where((o)=>entry.value.contains(o.id)&&assigned.add(o.id)).toList();
   if(group.isNotEmpty)result[entry.key]=group;
 }
 final rest=options.where((o)=>assigned.add(o.id)).toList();
 if(rest.isNotEmpty)result.putIfAbsent('بقية العلوم',()=>[]).addAll(rest);
 return result;
}
// onReorderItem already supplies the final index after removal.
void studioReorder<T>(List<T> items,int oldIndex,int newIndex){if(oldIndex<0||oldIndex>=items.length||newIndex<0||newIndex>=items.length||oldIndex==newIndex)return;final item=items.removeAt(oldIndex);items.insert(newIndex,item);}
String studioNumber(int n)=>n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'),(_)=>',');

// Catalog-only selection, without mutating the input or duplicating titles.
List<Map<String,Object?>> studioShelfRows(List<Map<String,Object?>> books,{required String query,required String sort,required Set<int> categories,required Set<Object?> hasPdf,required Set<int> hasCover,required Set<int> favorites,bool onlyPdf=false,bool onlyCover=false,bool onlyFavorites=false}){
 final scores=<int,int>{};
 final rows=books.where((b){
   final id=b['book_id'];if(id is! int)return false;
   final inScope=categories.isEmpty||categories.contains(b['book_category'])||(categories.contains(-6)&&b['book_type']==6);
   if(!inScope||(onlyPdf&&!hasPdf.contains(id))||(onlyCover&&!hasCover.contains(id))||(onlyFavorites&&!favorites.contains(id)))return false;
   final score=commandScore(str(b['book_name']),str(b['author_name']),query);
   if(score<=0)return false;
   scores[id]=score;return true;
 }).toList();
 rows.sort((a,b){
   if(sort=='match'){final compare=(scores[b['book_id']]??0).compareTo(scores[a['book_id']]??0);if(compare!=0)return compare;}
   if(sort=='author'){final compare=norm(str(a['author_name'])).compareTo(norm(str(b['author_name'])));if(compare!=0)return compare;}
   final compare=norm(str(a['book_name'])).compareTo(norm(str(b['book_name'])));
   return compare!=0?compare:(a['book_id'] as int).compareTo(b['book_id'] as int);
 });
 return rows;
}

// An anchored, bounded dialog route owns its filter and draft independently.
// It captures the caller's theme and restores focus when the route closes.
class StudioCategoryMenu extends StatefulWidget{
 const StudioCategoryMenu({super.key,required this.label,required this.options,required this.initial,required this.onApply,this.single=false,this.heading='تحديد الأقسام',this.hint='ابحث عن قسم...',this.emptyLabel='لا توجد أقسام مطابقة'});
 final String label,heading,hint,emptyLabel;
 final List<StudioCategory> options;
 final Set<int> initial;
 final ValueChanged<Set<int>> onApply;
 final bool single;
 @override State<StudioCategoryMenu> createState()=>_StudioCategoryMenuState();
}
class _StudioCategoryMenuState extends State<StudioCategoryMenu>{
 final anchorKey=GlobalKey();
 bool opening=false;
 Future<void> open()async{
   if(opening)return;
   final anchor=anchorKey.currentContext?.findRenderObject();
   final overlay=Navigator.of(context,rootNavigator:true).overlay?.context.findRenderObject();
   Rect? target;
   if(anchor is RenderBox&&overlay is RenderBox&&anchor.hasSize&&overlay.hasSize){
     final origin=anchor.localToGlobal(Offset.zero,ancestor:overlay);
     target=origin&anchor.size;
   }
   final direction=Directionality.of(context);
   opening=true;
   try{
     final result=await showDialog<Set<int>>(context:context,useSafeArea:false,barrierDismissible:true,barrierColor:Colors.transparent,builder:(dialog)=>Directionality(textDirection:direction,child:LayoutBuilder(builder:(ctx,bounds){
       final maxW=bounds.maxWidth,maxH=bounds.maxHeight;
       final width=(maxW-24).clamp(0.0,320.0).toDouble();
       final height=(maxH-24).clamp(0.0,386.0).toDouble();
       final a=target;
       final x=a==null?(maxW-width)/2:direction==TextDirection.rtl?a.right-width:a.left;
       final below=a==null?0.0:maxH-a.bottom-6;
       final above=a==null?0.0:a.top-6;
       final y=a==null?(maxH-height)/2:below>=height+12?a.bottom+6:above>=height+12?a.top-height-6:(maxH-height)/2;
       return Stack(children:[
         Positioned(left:x.clamp(12.0,(maxW-width-12).clamp(12.0,maxW).toDouble()).toDouble(),top:y.clamp(12.0,(maxH-height-12).clamp(12.0,maxH).toDouble()).toDouble(),width:width,height:height,
           child:_StudioCategoryPopover(options:List<StudioCategory>.of(widget.options),initial:Set<int>.of(widget.initial),single:widget.single,heading:widget.heading,hint:widget.hint,emptyLabel:widget.emptyLabel)),
       ]);
     })));
     if(mounted&&result!=null)widget.onApply(result);
   }finally{opening=false;}
 }
 @override Widget build(BuildContext context)=>OutlinedButton.icon(key:anchorKey,onPressed:open,icon:const Icon(Icons.filter_list,size:17),label:ConstrainedBox(constraints:const BoxConstraints(maxWidth:210),child:Text(widget.label,maxLines:1,overflow:TextOverflow.ellipsis)));
}
class _StudioCategoryPopover extends StatefulWidget{
 const _StudioCategoryPopover({required this.options,required this.initial,required this.single,required this.heading,required this.hint,required this.emptyLabel});
 final String heading,hint,emptyLabel;
 final List<StudioCategory> options;
 final Set<int> initial;
 final bool single;
 @override State<_StudioCategoryPopover> createState()=>_StudioCategoryPopoverState();
}
class _StudioCategoryPopoverState extends State<_StudioCategoryPopover>{
 late final Set<int> draft;
 String filter='';
 @override void initState(){
   super.initState();
   draft=widget.initial.intersection(widget.options.map((o)=>o.id).toSet());
 }
 void toggle(int id){
   setState((){
     if(!draft.remove(id)){if(widget.single)draft.clear();draft.add(id);}
   });
 }
 @override Widget build(BuildContext context){
   final theme=Theme.of(context),shown=widget.options.where((o)=>norm(o.label).contains(norm(filter.trim()))).toList();
   return Material(elevation:5,color:theme.colorScheme.surface,shape:theme.popupMenuTheme.shape??RoundedRectangleBorder(borderRadius:BorderRadius.circular(12),side:BorderSide(color:theme.dividerColor)),clipBehavior:Clip.antiAlias,child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Row(children:[Expanded(child:Text(widget.heading,style:theme.textTheme.titleSmall)),IconButton(tooltip:'إلغاء',onPressed:()=>Navigator.pop(context),icon:const Icon(Icons.close,size:18),visualDensity:VisualDensity.compact)]),
     TextField(key:const ValueKey('studio-category-filter'),autofocus:true,decoration:InputDecoration(hintText:widget.hint,prefixIcon:const Icon(Icons.search,size:18),isDense:true),onChanged:(v)=>setState(()=>filter=v)),
     const SizedBox(height:6),
     Row(children:[Expanded(child:Text('${draft.length} محدد • ${shown.length} معروض',style:theme.textTheme.bodySmall)),if(!widget.single)IconButton(key:const ValueKey('studio-category-visible'),visualDensity:VisualDensity.compact,tooltip:shown.isNotEmpty&&shown.every((o)=>draft.contains(o.id))?'إلغاء تحديد المعروض':'تحديد المعروض',onPressed:shown.isEmpty?null:()=>setState((){final next=studioToggleVisibleCategories(draft,shown);draft..clear()..addAll(next);}),icon:Icon(shown.isNotEmpty&&shown.every((o)=>draft.contains(o.id))?Icons.remove_done:Icons.select_all,size:18))]),
     const SizedBox(height:4),
     Expanded(child:shown.isEmpty?Center(child:Text(widget.emptyLabel)):ListView.builder(itemCount:shown.length,itemBuilder:(_,i){
       final o=shown[i],checked=draft.contains(o.id);
       return Semantics(checked:checked,child:Material(color:checked?theme.colorScheme.secondaryContainer:Colors.transparent,borderRadius:BorderRadius.circular(6),child:InkWell(key:ValueKey('studio-category-${o.id}'),borderRadius:BorderRadius.circular(6),onTap:()=>toggle(o.id),child:ConstrainedBox(constraints:const BoxConstraints(minHeight:42),child:Padding(padding:const EdgeInsets.symmetric(horizontal:8,vertical:5),child:Row(children:[
         Icon(checked?Icons.check_box:Icons.check_box_outline_blank,size:18,color:checked?theme.colorScheme.primary:theme.colorScheme.onSurfaceVariant),
         const SizedBox(width:9),Expanded(child:Text(o.label,maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:13))),Text(studioNumber(o.count),style:theme.textTheme.bodySmall),
       ]))))));
     })),
     const Divider(),
     Row(children:[TextButton(onPressed:()=>setState(()=>draft.clear()),child:const Text('مسح التحديد')),const Spacer(),FilledButton(key:const ValueKey('studio-category-apply'),onPressed:()=>Navigator.pop(context,Set<int>.of(draft)),child:const Text('تطبيق'))]),
   ])));
 }
}
extension StudioDesign on _LibraryScreenState{
 Map<String,Object?> get studioPreferences=>StudioPreferences(palette:studioPaletteId,motion:studioMotion,dense:studioDense,restoreSession:restoreSession,railCollapsed:railCollapsed,catalogWidth:studioCatalogWidth,readerMeasure:readerMeasure,readerFillWidth:readerFillWidth,inspector:readerInspector,headings:formatHeadings,tabs:tabs.take(60).toList(),browseLayout:studioBrowseLayout,browseInspector:studioBrowseInspector,galleryDensity:studioGalleryDensity,catalogMatch:studioCatalogMatch,catalogOrder:order,pinnedCategories:studioPinnedCategories.take(40).toList(),readerAppearance:readerAppearance,menuAppearance:menuAppearance,continuous:readerContinuous,outlineRail:readerOutlineRail).toJson();
 Duration studioDuration(int milliseconds)=>studioMotion?Duration(milliseconds:milliseconds):Duration.zero;
 Widget studioStartup(){
   const stages=['قراءة فهرس الكتب والأقسام','العثور على محرك القراءة المحلي','تجهيز محركات البحث','تحميل بيانات الباحث والأغلفة'];
   return Center(child:SingleChildScrollView(padding:const EdgeInsets.all(24),child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:520),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     const Center(child:SizedBox(width:76,height:76,child:FittedBox(child:StudioMark()))),
     const SizedBox(height:18),Text('الشاملة',textAlign:TextAlign.center,style:TextStyle(fontFamily:'Traditional Arabic',fontSize:42,fontWeight:FontWeight.bold,color:ink)),
     Text('SHAMELA STUDIO',textAlign:TextAlign.center,style:TextStyle(letterSpacing:3,fontSize:12,color:accent)),const SizedBox(height:24),
     Text(startup.isEmpty?'تهيئة مساحة العمل العلمية':'تعذر تهيئة المكتبة',textAlign:TextAlign.center,style:TextStyle(color:ink,fontSize:17,fontWeight:FontWeight.w600)),
     const SizedBox(height:12),
     if(startup.isEmpty)LinearProgressIndicator(value:startupStage/4,color:accent,backgroundColor:line,minHeight:4),
     if(startupTimings.isNotEmpty)Text('زمن المراحل المكتملة: ${startupTimings.entries.where((e)=>e.key!='ready'&&e.key!='live reader warm').fold<int>(0,(sum,e)=>sum+e.value)} ms',textAlign:TextAlign.center,style:TextStyle(color:muted,fontSize:11)),
     const SizedBox(height:14),
     for(var i=0;i<stages.length;i++)Padding(padding:const EdgeInsets.symmetric(vertical:5),child:Row(children:[
       Icon(i<startupStage?Icons.check_circle_outline:i==startupStage&&startup.isNotEmpty?Icons.error_outline:Icons.circle_outlined,color:i<startupStage?accent:muted,size:19),const SizedBox(width:9),Expanded(child:Text(stages[i],style:TextStyle(color:ink,fontSize:13))),
     ])),
     if(startup.isNotEmpty)...[
       const SizedBox(height:10),SelectableText(startup,style:TextStyle(color:ink,fontSize:12)),
       const SizedBox(height:12),Text('تحقق من مسار الشاملة ومكوناتها ثم أعد تشغيل البرنامج.',style:TextStyle(color:muted)),
       if(!initializing&&profile==null)OutlinedButton.icon(onPressed:chooseInitialLibrary,icon:const Icon(Icons.folder_open_outlined),label:const Text('اختيار مجلد الشاملة')),
       if(!initializing&&profile==null)OutlinedButton.icon(onPressed:(){java=null;jars=null;researchReady=false;scopedReady=false;byId.clear();init();},icon:const Icon(Icons.refresh),label:const Text('إعادة المحاولة')),
       OutlinedButton.icon(onPressed:()=>Clipboard.setData(ClipboardData(text:'$root\n$startup')),icon:const Icon(Icons.copy,size:17),label:const Text('نسخ تفاصيل الخطأ')),
     ],
     const SizedBox(height:20),Text('مصدر محلي · واجهة مستقلة غير رسمية',textAlign:TextAlign.center,style:TextStyle(color:muted,fontSize:11)),
   ]))));
 }
 Future<void> showStudioSettings()async{
   var paletteId=studioPaletteId,dark=night,motion=studioMotion,dense=studioDense,collapse=railCollapsed,resume=restoreSession,inspector=readerInspector,headings=formatHeadings;
   var measure=readerMeasure,width=studioCatalogWidth,fontSize=size,leading=spacing;
   var fillWidth=readerFillWidth;
   var browseLayout=studioBrowseLayout,browseInspector=studioBrowseInspector,galleryDensity=studioGalleryDensity,catalogMatch=studioCatalogMatch;
   var font=readerFont,paperTone=tone;
   var menuFont=menuAppearance.family,menuScale=menuAppearance.scale,menuShape=menuAppearance.shape;
   final result=await showDialog<bool>(context:studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
     final sample=studioPalettes[paletteId]!;
     final sampleCanvas=dark?sample.darkCanvas:sample.canvas,sampleSurface=dark?sample.darkSurface:sample.surface,sampleInk=dark?const Color(0xffe9eaf0):sample.ink,sampleAccent=dark?sample.darkAccent:sample.accent;
     Widget title(String value)=>Padding(padding:const EdgeInsets.fromLTRB(0,12,0,8),child:Text(value,style:TextStyle(color:ink,fontWeight:FontWeight.bold,fontSize:17)));
     Widget toggle(String label,String detail,bool value,ValueChanged<bool> onChanged)=>SwitchListTile(contentPadding:EdgeInsets.zero,title:Text(label),subtitle:Text(detail,style:TextStyle(color:muted,fontSize:12)),value:value,onChanged:onChanged);
     return Dialog.fullscreen(child:Scaffold(backgroundColor:canvas,appBar:AppBar(title:const Text('تخصيص مساحة العمل'),leading:IconButton(tooltip:'إلغاء التغييرات',onPressed:()=>Navigator.pop(dialog,false),icon:const Icon(Icons.close))),body:Column(children:[
       Expanded(child:SingleChildScrollView(padding:const EdgeInsets.all(20),child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:980),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
         studioBanner('هويتك، طريقتك','اختر المظهر الذي يناسب القراءة والبحث الطويل',Icons.palette_outlined),
         title('المظهر والألوان'),
         Wrap(spacing:12,runSpacing:12,children:[for(final entry in studioPalettes.entries)SizedBox(width:240,child:Material(color:surface,borderRadius:BorderRadius.circular(10),child:InkWell(onTap:()=>change(()=>paletteId=entry.key),borderRadius:BorderRadius.circular(10),child:Container(padding:const EdgeInsets.all(12),decoration:BoxDecoration(border:Border.all(color:paletteId==entry.key?accent:line,width:paletteId==entry.key?2:1),borderRadius:BorderRadius.circular(10)),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
           Container(height:64,padding:const EdgeInsets.all(7),decoration:BoxDecoration(color:dark?entry.value.darkCanvas:entry.value.canvas,borderRadius:BorderRadius.circular(6)),child:Row(children:[
             Container(width:42,decoration:BoxDecoration(color:dark?entry.value.darkActive:entry.value.active,borderRadius:BorderRadius.circular(4))),const SizedBox(width:6),Expanded(child:Container(decoration:BoxDecoration(color:dark?entry.value.darkSurface:entry.value.surface,borderRadius:BorderRadius.circular(4)),child:Center(child:Icon(Icons.auto_stories_outlined,color:dark?entry.value.darkAccent:entry.value.accent)))),
           ])),const SizedBox(height:8),Row(children:[Expanded(child:Text(entry.value.name,style:TextStyle(fontWeight:FontWeight.w600,color:ink))),Icon(paletteId==entry.key?Icons.radio_button_checked:Icons.radio_button_off,color:accent,size:19)]),
         ])))))]),
         const SizedBox(height:8),toggle('المظهر الليلي','ألوان داكنة مريحة للقراءة',dark,(v)=>change(()=>dark=v)),
         title('معاينة المظهر'),
         Container(padding:const EdgeInsets.all(14),decoration:BoxDecoration(color:sampleCanvas,borderRadius:BorderRadius.circular(10)),child:Row(children:[
           Container(width:78,height:116,padding:const EdgeInsets.all(8),decoration:BoxDecoration(color:sampleSurface,borderRadius:BorderRadius.circular(6)),child:Column(children:[Icon(Icons.library_books_outlined,color:sampleAccent),const SizedBox(height:8),Icon(Icons.search,color:sampleAccent),const SizedBox(height:8),Icon(Icons.bookmark_outline,color:sampleAccent)])),
           const SizedBox(width:10),Expanded(child:Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(color:dark?sample.darkPaper:paperTone==1?Colors.white:sample.paper,borderRadius:BorderRadius.circular(6)),child:Text('مساحة للقراءة والبحث والتأليف العلمي.',style:TextStyle(fontFamily:font,fontSize:fontSize,height:leading,color:sampleInk)))),
         ])),
         title('خطوط القوائم والواجهة'),
         Text('خط مستقل عن خط الكتاب. الخطوط العربية الأربعة مضمنة وتعمل دون اتصال.',style:TextStyle(color:muted,fontSize:12)),
         Wrap(spacing:10,runSpacing:10,children:[for(final entry in studioMenuFonts.entries)SizedBox(width:210,child:Material(color:sampleSurface,borderRadius:BorderRadius.circular(10),child:InkWell(onTap:()=>change(()=>menuFont=entry.key),borderRadius:BorderRadius.circular(10),child:Container(padding:const EdgeInsets.all(12),decoration:BoxDecoration(border:Border.all(color:menuFont==entry.key?sampleAccent:line,width:menuFont==entry.key?2:1),borderRadius:BorderRadius.circular(10)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
           Text(entry.value,style:TextStyle(fontFamily:entry.key,fontSize:18,fontWeight:FontWeight.w600,color:sampleInk)),
           Text('المكتبة · البحث العلمي',style:TextStyle(fontFamily:entry.key,fontSize:14*menuScale,color:sampleInk)),
           const SizedBox(height:4),Text('الفوائد والمشروعات',style:TextStyle(fontFamily:entry.key,fontSize:12*menuScale,color:sampleInk)),
         ])))))]),
         Text('حجم نص التنقل: ${(menuScale*100).round()}٪'),Slider(value:menuScale,min:0.9,max:1.2,divisions:6,onChanged:(v)=>change(()=>menuScale=v)),
         Container(padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:sampleSurface,border:Border.all(color:line),borderRadius:BorderRadius.circular(10)),child:Column(children:[for(final item in [('استكشاف المكتبة',Icons.library_books_outlined),('أطلس العلوم والأقسام',Icons.account_tree_outlined),('مركز الباحث',Icons.edit_note)])Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Row(children:[Icon(item.$2,color:sampleAccent,size:20),const SizedBox(width:10),Expanded(child:Text(item.$1,style:TextStyle(fontFamily:menuFont,fontSize:13*menuScale,fontWeight:FontWeight.w600,color:sampleInk))),Icon(Icons.chevron_left,color:sampleAccent,size:16)]))])),
         title('أسلوب القوائم والبطاقات'),
         Wrap(spacing:10,runSpacing:8,children:[for(final item in [('sharp','هندسي',4.0),('soft','متوازن',10.0),('rounded','ناعم',18.0)])SizedBox(width:195,child:Material(color:sampleSurface,borderRadius:BorderRadius.circular(item.$3),child:InkWell(borderRadius:BorderRadius.circular(item.$3),onTap:()=>change(()=>menuShape=item.$1),child:Container(padding:const EdgeInsets.all(12),decoration:BoxDecoration(borderRadius:BorderRadius.circular(item.$3),border:Border.all(color:menuShape==item.$1?sampleAccent:line,width:menuShape==item.$1?2:1)),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
           Container(padding:const EdgeInsets.all(9),decoration:BoxDecoration(color:sampleCanvas,borderRadius:BorderRadius.circular(item.$3)),child:Row(children:[Icon(Icons.menu_book_outlined,color:sampleAccent,size:18),const SizedBox(width:8),Expanded(child:Text('المكتبة',style:TextStyle(fontFamily:menuFont,color:sampleInk))),Icon(Icons.chevron_left,color:sampleAccent,size:16)])),
           const SizedBox(height:8),Text(item.$2,style:TextStyle(color:sampleInk,fontWeight:FontWeight.w600)),
         ])))))]),
         title('مساحة العمل'),
         toggle('قوائم مكثفة','تقليل ارتفاع صفوف التنقل',dense,(v)=>change(()=>dense=v)),
         toggle('الحركات الانتقالية','انتقالات خفيفة بين الألوان والمعاينات',motion,(v)=>change(()=>motion=v)),
         toggle('طي القائمة الجانبية','توفير مساحة إضافية للقارئ',collapse,(v)=>change(()=>collapse=v)),
         toggle('استعادة جلسة القراءة','فتح آخر كتاب مفتوح واستعادة التبويبات عند بدء البرنامج',resume,(v)=>change(()=>resume=v)),
         Text('عرض قائمة الكتب: ${width.round()} بكسل',style:TextStyle(color:muted)),Slider(value:width,min:260,max:680,onChanged:(v)=>change(()=>width=v)),
         title('استكشاف المكتبة'),
         Wrap(spacing:8,runSpacing:8,children:[for(final option in [('gallery','أغلفة'),('list','قائمة'),('classic','تقليدي')])ChoiceChip(label:Text(option.$2),selected:browseLayout==option.$1,onSelected:(_)=>change(()=>browseLayout=option.$1))]),
         toggle('لوحة معاينة بيانات الكتاب','تظهر على الشاشات الواسعة',browseInspector,(v)=>change(()=>browseInspector=v)),
         toggle('أغلفة مكثفة','عرض عدد أكبر من الكتب في الشاشة',galleryDensity=='compact',(v)=>change(()=>galleryDensity=v?'compact':'comfortable')),
         toggle('البحث بجميع الكلمات','مطابقة الكلمات دون اشتراط ترتيبها',catalogMatch=='words',(v)=>change(()=>catalogMatch=v?'words':'phrase')),
         title('القراءة'),
         Wrap(spacing:8,runSpacing:8,children:[
           for(final value in ['Traditional Arabic','Arial','Tahoma'])ChoiceChip(label:Text(value),selected:font==value,onSelected:(_)=>change(()=>font=value)),
           ChoiceChip(label:const Text('ورقي'),selected:paperTone==0,onSelected:(_)=>change(()=>paperTone=0)),
           ChoiceChip(label:const Text('أبيض'),selected:paperTone==1,onSelected:(_)=>change(()=>paperTone=1)),
         ]),
         const SizedBox(height:10),Text('حجم الخط: ${fontSize.round()}'),Slider(value:fontSize,min:16,max:44,onChanged:(v)=>change(()=>fontSize=v)),
         Text('تباعد السطور: ${leading.toStringAsFixed(2)}'),Slider(value:leading,min:1.4,max:2.4,onChanged:(v)=>change(()=>leading=v)),
         toggle('ملء عرض منطقة القراءة','استغلال العرض المتاح دون إخفاء القوائم',fillWidth,(v)=>change(()=>fillWidth=v)),
         Text('عرض الصفحة الورقية: ${measure.round()} بكسل'),Slider(value:measure,min:600,max:1100,onChanged:fillWidth?null:(v)=>change(()=>measure=v)),
         toggle('لوحة المصدر','الفهرس والحواشي والفوائد على الشاشات الواسعة',inspector,(v)=>change(()=>inspector=v)),
         toggle('تمييز عناوين المصدر','إبراز العناوين المعروفة من النص الأصلي',headings,(v)=>change(()=>headings=v)),
       ]))))),
       Divider(height:1,color:line),
       Padding(padding:const EdgeInsets.all(12),child:Wrap(spacing:8,runSpacing:8,children:[
         OutlinedButton(onPressed:()=>change((){paletteId='heritage';dark=false;motion=true;dense=false;collapse=false;resume=false;inspector=false;headings=true;fillWidth=false;measure=780;width=360;fontSize=24;leading=1.85;font='Traditional Arabic';paperTone=0;browseLayout='gallery';browseInspector=false;galleryDensity='comfortable';catalogMatch='phrase';menuFont='Studio Tajawal';menuScale=1;menuShape='soft';}),child:const Text('استعادة الافتراضي')),
         TextButton(onPressed:()=>Navigator.pop(dialog,false),child:const Text('إلغاء')),
         FilledButton.icon(onPressed:()=>Navigator.pop(dialog,true),icon:const Icon(Icons.check),label:const Text('حفظ الإعدادات')),
       ])),
     ])));
   })));
   if(result!=true||!mounted)return;
   setting((){menuAppearance=StudioMenuAppearance(family:menuFont,scale:menuScale,shape:menuShape);studioBrowseLayout=browseLayout;studioBrowseInspector=browseInspector;studioGalleryDensity=galleryDensity;studioCatalogMatch=catalogMatch;studioPaletteId=paletteId;night=dark;studioMotion=motion;studioDense=dense;railCollapsed=collapse;restoreSession=resume;readerInspector=inspector;formatHeadings=headings;readerMeasure=measure;readerFillWidth=fillWidth;studioCatalogWidth=width;size=fontSize;spacing=leading;readerFont=font;tone=paperTone;});
   notice(profileError.isEmpty?'حُفظت إعدادات مساحة العمل':profileError);
 }

 Widget studioPanel(Widget content)=>Container(decoration:BoxDecoration(color:surface,border:Border.all(color:line),borderRadius:BorderRadius.circular(menuAppearance.radius)),clipBehavior:Clip.antiAlias,child:content);
 Widget studioBanner(String title,String detail,IconData icon)=>Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(gradient:LinearGradient(colors:night?[const Color(0xff243c35),const Color(0xff292d35)]:[const Color(0xffe5ece1),const Color(0xfff2e8d6)]),border:Border.all(color:line),borderRadius:BorderRadius.circular(12)),child:Row(children:[
   const StudioMark(),const SizedBox(width:12),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:TextStyle(color:ink,fontFamily:'Traditional Arabic',fontSize:30,fontWeight:FontWeight.bold,height:1.15)),Text(detail,style:TextStyle(color:muted,fontSize:12))])),Icon(icon,color:accent,size:30),
 ]));

 ThemeData studioTheme(){
   final signature=(studioPaletteId,night,menuAppearance.family,menuAppearance.radius);
   final cached=_studioCachedTheme;
   if(cached!=null&&_studioThemeSignature==signature)return cached;
   final brightness=night?Brightness.dark:Brightness.light;
   final colors=ColorScheme.fromSeed(seedColor:palette.accent,brightness:brightness).copyWith(surface:surface,onSurface:ink,onSurfaceVariant:muted,primary:accent,secondaryContainer:active,outline:line);
   final radius=menuAppearance.radius;
   final outline=RoundedRectangleBorder(borderRadius:BorderRadius.circular(radius),side:BorderSide(color:line));
   final result=ThemeData(useMaterial3:true,brightness:brightness,colorScheme:colors,scaffoldBackgroundColor:canvas,fontFamily:menuAppearance.family,fontFamilyFallback:const ['Studio Tajawal','Segoe UI','Arial'],dividerColor:line,
     dividerTheme:DividerThemeData(color:line,space:16,thickness:1),
     snackBarTheme:SnackBarThemeData(behavior:SnackBarBehavior.floating,backgroundColor:surface,contentTextStyle:TextStyle(color:ink),shape:outline),
     appBarTheme:AppBarTheme(backgroundColor:surface,foregroundColor:ink,elevation:0,scrolledUnderElevation:0),
     dialogTheme:DialogThemeData(backgroundColor:surface,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(radius+4),side:BorderSide(color:line))),
     popupMenuTheme:PopupMenuThemeData(color:surface,elevation:5,shape:outline),
     listTileTheme:ListTileThemeData(shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(radius)),selectedTileColor:active,iconColor:muted,selectedColor:accent,contentPadding:const EdgeInsets.symmetric(horizontal:12,vertical:2)),
     cardTheme:CardThemeData(color:surface,elevation:0,shape:outline),
     chipTheme:ChipThemeData(shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(radius)),side:BorderSide(color:line),selectedColor:active),
     textButtonTheme:TextButtonThemeData(style:TextButton.styleFrom(shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(radius)))),
     inputDecorationTheme:InputDecorationTheme(filled:true,fillColor:canvas,isDense:true,contentPadding:const EdgeInsets.symmetric(horizontal:12,vertical:12),border:OutlineInputBorder(borderRadius:BorderRadius.circular(radius),borderSide:BorderSide(color:line)),enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(radius),borderSide:BorderSide(color:line)),focusedBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(radius),borderSide:BorderSide(color:accent))),
     outlinedButtonTheme:OutlinedButtonThemeData(style:OutlinedButton.styleFrom(foregroundColor:ink,side:BorderSide(color:line),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(radius)),padding:const EdgeInsets.symmetric(horizontal:13,vertical:12))),
     filledButtonTheme:FilledButtonThemeData(style:FilledButton.styleFrom(shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(radius)),padding:const EdgeInsets.symmetric(horizontal:15,vertical:12))),
     tooltipTheme:TooltipThemeData(waitDuration:const Duration(milliseconds:400),decoration:BoxDecoration(color:night?const Color(0xff353944):const Color(0xff273d35),borderRadius:BorderRadius.circular(6)),textStyle:TextStyle(color:Colors.white,fontFamily:menuAppearance.family,fontSize:12)),
   );
   _studioThemeSignature=signature;_studioCachedTheme=result;return result;
 }
 List<StudioCategory> get studioOptions=>[for(final c in categories)(id:c['category_id'] as int,label:str(c['category_name']),count:counts[c['category_id']]??0)];
 String studioCategoryOf(Map<String,Object?> b)=>studioCatalogIndex.categoryLabel(categories,b['book_category']);
 Widget studioSection(String title,{String? link,VoidCallback? action})=>Row(children:[
   Expanded(child:Text(title,style:TextStyle(fontSize:20,fontWeight:FontWeight.w700,color:ink))),
   if(link!=null&&action!=null)TextButton.icon(onPressed:action,icon:const Icon(Icons.arrow_back,size:16),label:Text(link)),
 ]);
 Widget studioHeader()=>Container(height:62,padding:const EdgeInsets.symmetric(horizontal:16),decoration:BoxDecoration(border:Border(bottom:BorderSide(color:line))),child:Row(children:[
   if(focus)IconButton(tooltip:'إظهار مساحة العمل',onPressed:()=>refreshState(()=>focus=false),icon:const Icon(Icons.fullscreen_exit)),
   Expanded(child:Text(home?'مساحة العمل  /  الرئيسية':studioBrowsing?'المكتبة  /  $categoryName':'القراءة  /  ${str(selected?['book_name'])}',maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:ink,fontWeight:FontWeight.w600,fontSize:13))),
   const SizedBox(width:8),
   OutlinedButton.icon(onPressed:ready?showCommandPalette:null,icon:const Icon(Icons.search,size:18),label:Text(MediaQuery.sizeOf(context).width>850?'ابحث عن كتاب أو أمر   Ctrl K':'Ctrl K',style:const TextStyle(fontSize:12))),
   const SizedBox(width:5),
   IconButton(tooltip:'تخصيص مساحة العمل',onPressed:showStudioSettings,icon:const Icon(Icons.settings_outlined)),
   IconButton(tooltip:'تغيير المظهر',onPressed:()=>setting(()=>night=!night),icon:Icon(night?Icons.light_mode_outlined:Icons.dark_mode_outlined)),
   PopupMenuButton<String>(tooltip:'أدوات مساحة العمل',onSelected:(v){
     switch(v){case 'shortcuts':showShortcutHelp();break;case 'diagnostics':showDiagnostics();break;case 'history':showReadingTrail();break;case 'backup':backupResearch();break;case 'restore':restoreResearchBackup();break;case 'probe':showIndexProbe();break;case 'audit':showLibraryAudit();break;}
   },itemBuilder:(_)=>[
     const PopupMenuItem(value:'shortcuts',child:StudioMenuLabel(Icons.keyboard_outlined,'اختصارات لوحة المفاتيح')),
     const PopupMenuItem(value:'diagnostics',child:StudioMenuLabel(Icons.info_outline,'تشخيص البرنامج')),
     PopupMenuItem(value:'history',enabled:ready,child:const StudioMenuLabel(Icons.history,'سجل القراءة')),
     const PopupMenuDivider(),
     PopupMenuItem(value:'backup',enabled:ready,child:const StudioMenuLabel(Icons.backup_outlined,'نسخة احتياطية')),
     PopupMenuItem(value:'restore',enabled:ready,child:const StudioMenuLabel(Icons.restore,'استيراد نسخة احتياطية')),
     const PopupMenuDivider(),
     PopupMenuItem(value:'probe',enabled:ready,child:const StudioMenuLabel(Icons.storage_outlined,'فحص الفهارس العلمية')),
     PopupMenuItem(value:'audit',enabled:ready,child:const StudioMenuLabel(Icons.fact_check_outlined,'فحص اكتمال المكتبة')),
   ]),
 ]));
 Widget studioNav(String label,IconData icon,VoidCallback? run,{bool selected=false,bool compact=false,String? detail}){
   final radius=BorderRadius.circular(menuAppearance.navRadius),enabled=run!=null;
   return Semantics(button:true,selected:selected,enabled:enabled,label:label,child:Tooltip(message:label,child:Material(color:selected?active:Colors.transparent,borderRadius:radius,child:InkWell(borderRadius:radius,onTap:run,child:SizedBox(height:(studioDense?38.0:46.0)*menuAppearance.scale,child:Stack(children:[
     if(selected)PositionedDirectional(start:0,top:8,bottom:8,child:Container(width:3,decoration:BoxDecoration(color:accent,borderRadius:BorderRadius.circular(3)))),
     Padding(padding:EdgeInsets.symmetric(horizontal:compact?0:10),child:Row(mainAxisAlignment:compact?MainAxisAlignment.center:MainAxisAlignment.start,children:[
       Icon(icon,size:20,color:!enabled?muted.withAlpha(120):selected?accent:muted),
       if(!compact)...[const SizedBox(width:10),Expanded(child:Text(label,maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(fontSize:13*menuAppearance.scale,fontWeight:selected?FontWeight.w700:FontWeight.w500,color:enabled?ink:muted))),if(detail!=null)...[const SizedBox(width:5),Text(detail,style:TextStyle(fontSize:11*menuAppearance.scale,color:muted))]],
     ])),
   ]))))));
 }
 Widget studioRail(bool compact){
   final groups=groupStudioCategories(studioOptions);
   final main=<({String label,IconData icon,VoidCallback run,bool chosen})>[
     (label:'الرئيسية',icon:Icons.home_outlined,run:goHome,chosen:home),
     (label:'استكشاف المكتبة',icon:Icons.library_books_outlined,run:()=>browseCollection(null),chosen:!home&&studioBrowsing&&!favoritesOnly),
     (label:'أطلس العلوم والأقسام',icon:Icons.account_tree_outlined,run:showLibraryAtlas,chosen:false),
     (label:'دليل المؤلفين',icon:Icons.people_outline,run:showAuthorIndex,chosen:false),
     (label:'البحث العلمي',icon:Icons.manage_search,run:()=>textSearch(),chosen:false),
     (label:'البحث الممتد',icon:Icons.view_list_outlined,run:()=>showPagedSearch(),chosen:false),
     (label:'الباحث الذكي AI',icon:Icons.psychology_outlined,run:()=>showStudioAI(),chosen:false),
     (label:'المفضلة',icon:Icons.star_border,run:(){browseCollection(null);refreshState(()=>favoritesOnly=true);},chosen:!home&&studioBrowsing&&favoritesOnly),
     (label:'مركز الباحث',icon:Icons.edit_note,run:showResearchCenter,chosen:false),
     (label:'المحفوظات',icon:Icons.bookmarks_outlined,run:showSaved,chosen:false),
     (label:'إشارات الصفحات',icon:Icons.bookmark_outline,run:showPageMarks,chosen:false),
     (label:'مجموعاتي',icon:Icons.collections_bookmark_outlined,run:showPersonalCollections,chosen:false),
     (label:'جلسات القراءة',icon:Icons.dashboard_outlined,run:showReadingSessions,chosen:false),
     (label:'برامج القراءة',icon:Icons.checklist,run:showReadingPrograms,chosen:false),
   ];
   return Container(decoration:BoxDecoration(color:surface.withAlpha(242),border:Border.all(color:line),borderRadius:BorderRadius.circular(14)),child:Column(children:[
     Padding(padding:EdgeInsets.fromLTRB(compact?4:12,14,compact?4:12,12),child:Row(mainAxisAlignment:MainAxisAlignment.center,children:[
       const StudioMark(),
       if(!compact)...[const SizedBox(width:9),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('الشاملة',style:TextStyle(fontSize:19,fontWeight:FontWeight.bold,color:ink)),Text('SHAMELA STUDIO',style:TextStyle(fontSize:9,letterSpacing:1.4,color:muted))]))],
     ])),
     if(!compact)Padding(padding:const EdgeInsets.fromLTRB(8,0,8,8),child:Row(mainAxisAlignment:MainAxisAlignment.spaceEvenly,children:[IconButton(tooltip:'الرئيسية',onPressed:ready?goHome:null,icon:Icon(Icons.home_outlined,color:accent)),IconButton(tooltip:'استكشاف المكتبة',onPressed:ready?()=>browseCollection(null):null,icon:Icon(Icons.library_books_outlined,color:accent)),IconButton(tooltip:'البحث العلمي',onPressed:ready?()=>textSearch():null,icon:Icon(Icons.manage_search,color:accent))])),
     Divider(height:1,color:line),
     Expanded(child:ListView(padding:EdgeInsets.symmetric(horizontal:compact?5:9),children:[
       if(!compact)Padding(padding:const EdgeInsets.all(9),child:Text('مساحة العمل',style:TextStyle(fontSize:11,color:muted,fontWeight:FontWeight.w700))),
       for(final item in main.take(6))studioNav(item.label,item.icon,ready?item.run:null,selected:item.chosen,compact:compact),
       const SizedBox(height:8),Divider(height:16,color:line),
       if(!compact)Padding(padding:const EdgeInsets.all(9),child:Text('مكتبتي وأبحاثي',style:TextStyle(fontSize:11,color:muted,fontWeight:FontWeight.w700))),
       for(final item in main.skip(6))studioNav(item.label,item.icon,ready?item.run:null,selected:item.chosen,compact:compact),
       const SizedBox(height:12),
       if(!compact&&studioPinnedCategories.isNotEmpty)...[
         Padding(padding:const EdgeInsets.all(9),child:Text('أقسامي المثبتة',style:TextStyle(fontSize:11,color:muted,fontWeight:FontWeight.w700))),
         for(final o in studioOptions.where((o)=>studioPinnedCategories.contains(o.id)))studioNav(o.label,Icons.push_pin_outlined,()=>browseCollection(o.id),selected:!home&&studioBrowsing&&category==o.id,detail:studioNumber(o.count)),
         const Divider(),
       ],
       if(compact)...[
         studioNav('مجموعات الشاملة القديمة',Icons.folder_copy_outlined,ready?showLegacyCatalog:null,compact:true),
         studioNav('القرآن والتفسير',Icons.menu_book_outlined,ready?()=>showScienceHub('quran'):null,compact:true),
         studioNav('الحديث وعلومه',Icons.hub_outlined,ready?()=>showScienceHub('hadith'):null,compact:true),
         studioNav('اللغة والمعاجم',Icons.translate,ready?()=>showScienceHub('language'):null,compact:true),
         studioNav('جميع الأدوات',Icons.apps,ready?showCommandPalette:null,compact:true),
       ]else...[
         Padding(padding:const EdgeInsets.all(9),child:Text('العلوم والمصادر',style:TextStyle(fontSize:11,color:muted,fontWeight:FontWeight.w700))),
         Padding(padding:const EdgeInsets.symmetric(horizontal:4,vertical:5),child:SegmentedButton<bool>(segments:const [ButtonSegment(value:false,label:Text('الحديثة')),ButtonSegment(value:true,label:Text('القديمة'))],selected:{studioLegacyMode},showSelectedIcon:false,onSelectionChanged:(v)=>refreshState(()=>studioLegacyMode=v.first))),
         if(studioLegacyMode)...[
           Padding(padding:const EdgeInsets.all(8),child:Text('أسماء المجموعات في الشاملة القديمة؛ العضوية بحسب الفهرس الحالي، وبعضها تقريبي أو غير متاح.',style:TextStyle(color:muted,fontSize:10,height:1.4))),
           for(final g in _legacyGroups)studioNav(g.name,g.available?Icons.folder_outlined:Icons.info_outline,g.available?()=>browseCollection(g.id):()=>showLegacyCatalog(),selected:!home&&studioBrowsing&&category==g.id,detail:g.available?studioNumber(studioLegacyCounts[g.id]??0):'؟'),
         ]else for(final entry in groups.entries)...[
           studioNav(entry.key,expandedStudioGroups.contains(entry.key)?Icons.expand_more:Icons.chevron_left,()=>refreshState((){if(!expandedStudioGroups.remove(entry.key))expandedStudioGroups.add(entry.key);}),detail:studioNumber(entry.value.fold<int>(0,(a,b)=>a+b.count))),
           if(expandedStudioGroups.contains(entry.key))for(final o in entry.value)Padding(padding:const EdgeInsetsDirectional.only(start:14),child:studioNav(o.label,Icons.folder_outlined,()=>browseCollection(o.id),selected:!home&&studioBrowsing&&category==o.id,detail:studioNumber(o.count))),
         ],
         const Divider(),
         studioNav('المحاضرات المفرغة',Icons.record_voice_over_outlined,ready?()=>browseCollection(_LibraryScreenState.lecturesId):null,detail:studioNumber(lectureCount)),
         studioNav('دليل المجموعات القديمة',Icons.account_tree_outlined,ready?showLegacyCatalog:null),
         studioNav('القرآن والتفسير',Icons.menu_book_outlined,ready?()=>showScienceHub('quran'):null),
         studioNav('الحديث وعلومه',Icons.hub_outlined,ready?()=>showScienceHub('hadith'):null),
         studioNav('اللغة والمعاجم',Icons.translate,ready?()=>showScienceHub('language'):null),
         studioNav('فهرس الآيات',Icons.menu_book_rounded,ready?showVerseIndex:null),
         studioNav('فهرس الأسانيد',Icons.hub_outlined,ready?showIsnadIndex:null),
         studioNav('الكتب المصورة',Icons.picture_as_pdf_outlined,ready?showScanLibrary:null),
         studioNav('جميع الأدوات',Icons.apps,ready?showCommandPalette:null),
       ],
     ])),
     Divider(height:1,color:line),
     if(!compact)Padding(padding:const EdgeInsets.fromLTRB(12,10,12,0),child:Row(children:[Icon(Icons.circle,size:8,color:ready?accent:muted),const SizedBox(width:7),Expanded(child:Text('${studioNumber(books.length)} كتابًا • محلي',style:TextStyle(fontSize:11,color:muted)))])),
     IconButton(tooltip:railCollapsed?'توسيع القائمة':'طي القائمة',onPressed:()=>setting(()=>railCollapsed=!railCollapsed),icon:Icon(railCollapsed?Icons.keyboard_double_arrow_left:Icons.keyboard_double_arrow_right,size:20)),
   ]));
 }
 Widget studioTile(String title,String detail,IconData icon,VoidCallback onTap)=>Material(color:canvas,borderRadius:BorderRadius.circular(10),child:InkWell(borderRadius:BorderRadius.circular(10),onTap:onTap,child:Container(padding:const EdgeInsets.all(14),decoration:BoxDecoration(border:Border.all(color:line),borderRadius:BorderRadius.circular(10)),child:Row(children:[
   Container(width:38,height:38,decoration:BoxDecoration(color:active,borderRadius:BorderRadius.circular(8)),child:Icon(icon,size:21,color:accent)),const SizedBox(width:10),
   Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:TextStyle(fontWeight:FontWeight.w700,color:ink,fontSize:14)),Text(detail,maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(fontSize:11,color:muted))])),
   Icon(Icons.chevron_left,color:muted,size:17),
 ]))));
 Widget studioHome()=>studioNewHome();
 Widget studioShelfBook(Map<String,Object?> book)=>SizedBox(width:166,child:GestureDetector(onSecondaryTapDown:(d)=>studioBookMenu(book,d.globalPosition),child:InkWell(borderRadius:BorderRadius.circular(9),onTap:()=>openBook(book),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
   Expanded(child:Container(padding:const EdgeInsets.all(12),decoration:BoxDecoration(gradient:LinearGradient(colors:[canvas,active]),border:Border.all(color:line),borderRadius:BorderRadius.circular(9)),child:Center(child:SizedBox(width:105,child:coverArt(book))))),
   const SizedBox(height:8),Text(str(book['book_name']),maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(fontWeight:FontWeight.w700,fontSize:13,color:ink)),
   Text(str(book['author_name']),maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(fontSize:11,color:muted)),
 ]))));
 Widget studioBookActions(Map<String,Object?> book,{bool small=false})=>Builder(builder:(ctx)=>IconButton(tooltip:'إجراءات الكتاب',visualDensity:VisualDensity.compact,iconSize:small?18:22,icon:const Icon(Icons.more_horiz),onPressed:(){
   final box=ctx.findRenderObject();
   if(box is RenderBox&&box.hasSize)studioBookMenu(book,box.localToGlobal(Offset(box.size.width/2,box.size.height)));
 }));
 Future<void> studioBookMenu(Map<String,Object?> book,Offset point)async{
   final overlay=Overlay.of(studioContext,rootOverlay:true).context.findRenderObject();
   if(overlay is! RenderBox||!overlay.hasSize)return;
   final local=overlay.globalToLocal(point);
   final pos=RelativeRect.fromRect(Rect.fromLTWH(local.dx,local.dy,1,1),Offset.zero&overlay.size);
   final id=book['book_id'] as int;
   final value=await showMenu<String>(context:studioContext,position:pos,useRootNavigator:true,items:[
     PopupMenuItem<String>(enabled:false,height:42,child:Text(str(book['book_name']),maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(color:ink,fontWeight:FontWeight.w700))),
     const PopupMenuDivider(),
     const PopupMenuItem(value:'open',child:StudioMenuLabel(Icons.book_outlined,'فتح القارئ')),
     const PopupMenuItem(value:'search',child:StudioMenuLabel(Icons.search,'البحث داخل الكتاب')),
     PopupMenuItem(value:'favorite',child:StudioMenuLabel(favorites.contains(id)?Icons.star:Icons.star_border,favorites.contains(id)?'إزالة من المفضلة':'إضافة إلى المفضلة')),
     const PopupMenuItem(value:'collection',child:StudioMenuLabel(Icons.create_new_folder_outlined,'إضافة إلى مجموعة شخصية')),
     const PopupMenuItem(value:'pdf',child:StudioMenuLabel(Icons.picture_as_pdf_outlined,'النسخة المصورة')),
     const PopupMenuDivider(),
     const PopupMenuItem(value:'details',child:StudioMenuLabel(Icons.info_outline,'بيانات الكتاب')),
     const PopupMenuItem(value:'copy',child:StudioMenuLabel(Icons.copy_outlined,'نسخ بيانات الكتاب')),
   ]);
   if(!mounted)return;
   switch(value){
     case 'open':openBook(book);break;
     case 'search':textSearch(initialBooks:{id});break;
     case 'favorite':studioFavorite(book);break;
     case 'collection':await assignBookCollections(id);break;
     case 'pdf':showScannedBook(book);break;
     case 'details':detailedBook(book);break;
     case 'copy':
       try{await Clipboard.setData(ClipboardData(text:studioBookMetadataText(book,studioCategoryOf(book))));if(mounted)notice('نُسخت بيانات الكتاب');}catch(ex){if(mounted)notice('تعذر النسخ: $ex');}
       break;
   }
 }
 void studioFavorite(Map<String,Object?> book){final id=book['book_id'] as int;setting((){if(!favorites.remove(id))favorites.add(id);});}
 Widget studioDivider(double maxWidth)=>MouseRegion(cursor:SystemMouseCursors.resizeColumn,child:GestureDetector(behavior:HitTestBehavior.opaque,onHorizontalDragEnd:(_)=>persist(),onHorizontalDragUpdate:(d)=>refreshState(()=>studioCatalogWidth=(studioCatalogWidth.clamp(260.0,maxWidth)-d.delta.dx).clamp(260.0,maxWidth).toDouble()),child:Container(width:10,alignment:Alignment.center,child:Container(width:2,height:42,decoration:BoxDecoration(color:line,borderRadius:BorderRadius.circular(2))))));
 Widget studioWorkArea()=>LayoutBuilder(builder:(ctx,box){
   if(focus)return reader();
   final wide=box.maxWidth>=760;
   if(studioBrowsing){
     final rows=filtered;
     if(studioBrowseLayout!='classic')return studioGallery(rows);
     final chosen=studioFirst(rows.where((b)=>b['book_id']==studioPreviewId))??studioFirst(rows);
     if(!wide)return studioCatalog(rows,preview:false);
     final max=(box.maxWidth-320).clamp(260.0,680.0).toDouble(),width=studioCatalogWidth.clamp(260.0,max).toDouble();
     return Row(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       SizedBox(width:width,child:studioCatalog(rows,preview:true,highlighted:chosen?['book_id'] as int?)),
       studioDivider(max),Expanded(child:studioBookInspector(chosen)),
     ]);
   }
   if(!wide)return reader();
   final max=(box.maxWidth-350).clamp(260.0,620.0).toDouble();
   return Row(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     if(showLibrary)...[SizedBox(width:studioCatalogWidth.clamp(260.0,max).toDouble(),child:studioCatalog(filtered,preview:false,highlighted:bookId)),studioDivider(max)],
     Expanded(child:reader()),
   ]);
 });
 Widget studioCatalog(List<Map<String,Object?>> rows,{required bool preview,int? highlighted}){
   return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Padding(padding:const EdgeInsets.fromLTRB(14,15,14,9),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       Row(children:[Expanded(child:Text('استكشاف المكتبة',style:TextStyle(fontWeight:FontWeight.w700,fontSize:20,color:ink))),if(studioBrowsing)IconButton(tooltip:'العرض البصري الجديد',onPressed:()=>setting(()=>studioBrowseLayout='gallery'),icon:const Icon(Icons.grid_view_outlined))]),const SizedBox(height:9),
       TextField(controller:searchController,decoration:InputDecoration(hintText:'اسم الكتاب أو المؤلف...',prefixIcon:const Icon(Icons.search,size:19),suffixIcon:query.isEmpty?null:IconButton(icon:const Icon(Icons.close,size:16),onPressed:(){searchController.clear();refreshState(()=>query='');})),onChanged:(v)=>refreshState(()=>query=v)),
       const SizedBox(height:9),
       Wrap(spacing:6,runSpacing:6,children:[
         StudioCategoryMenu(label:studioCategoryFilter.isNotEmpty?'${studioCategoryFilter.length} أقسام':categoryName,options:studioOptions,initial:studioCategoryFilter.isNotEmpty?studioCategoryFilter:studioOptions.any((o)=>o.id==category)?{category!}:{},onApply:(v)=>refreshState((){category=null;studioBrowsing=true;studioCategoryFilter..clear()..addAll(v);studioPreviewId=null;})),
         PopupMenuButton<int>(tooltip:'ترتيب الكتب',initialValue:order,onSelected:(v)=>setting(()=>order=v),itemBuilder:(_)=>const [PopupMenuItem(value:0,child:Text('اسم الكتاب')),PopupMenuItem(value:1,child:Text('المؤلف')),PopupMenuItem(value:2,child:Text('تاريخ الوفاة')),PopupMenuItem(value:3,child:Text('آخر الكتب المفتوحة أولًا'))],child:Container(padding:const EdgeInsets.all(10),decoration:BoxDecoration(border:Border.all(color:line),borderRadius:BorderRadius.circular(8)),child:const Icon(Icons.sort,size:18))),
         FilterChip(label:const Text('المفضلة'),selected:favoritesOnly,onSelected:(v)=>refreshState(()=>favoritesOnly=v)),
         FilterChip(label:const Text('محلي'),selected:localOnly,onSelected:(v)=>refreshState(()=>localOnly=v)),
       ]),
       if(legacyGroup(category)!=null)Text(legacyGroup(category)!.description,style:TextStyle(fontSize:11,color:muted)),
       const SizedBox(height:6),Row(children:[Expanded(child:Text('${studioNumber(rows.length)} سجلًا',style:TextStyle(color:muted,fontSize:12))),if(!studioBrowsing)TextButton(onPressed:()=>refreshState(()=>showLibrary=false),child:const Text('القارئ')),IconButton(tooltip:'مسح الفلاتر',onPressed:(){searchController.clear();refreshState((){query='';category=null;studioCategoryFilter.clear();favoritesOnly=false;localOnly=false;});},icon:const Icon(Icons.filter_alt_off_outlined,size:17))]),
     ])),
     Divider(height:1,color:line),
     Expanded(child:rows.isEmpty?Center(child:Text('لا توجد كتب مطابقة',style:TextStyle(color:muted))):ListView.separated(itemCount:rows.length,separatorBuilder:(_,__)=>Divider(height:1,color:line),itemBuilder:(_,i){
       final book=rows[i],id=book['book_id'] as int,chosen=id==highlighted;
       return GestureDetector(onSecondaryTapDown:(d)=>studioBookMenu(book,d.globalPosition),child:Material(color:chosen?active:surface,child:InkWell(onTap:(){if(preview){refreshState(()=>studioPreviewId=id);}else{openBook(book);}},onDoubleTap:()=>openBook(book),child:Container(decoration:BoxDecoration(border:BorderDirectional(start:BorderSide(color:chosen?accent:Colors.transparent,width:3))),padding:const EdgeInsets.fromLTRB(12,12,12,12),child:Row(children:[
         SizedBox(width:40,height:56,child:coverArt(book,compact:true)),const SizedBox(width:10),
         Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
           Text(str(book['book_name']),maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(color:ink,fontWeight:FontWeight.w600,fontSize:14)),
           const SizedBox(height:4),Text(str(book['author_name']),maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:muted,fontSize:12)),
           Text(catalogLocal(book)?studioCategoryOf(book):'غير متاح بحسب الفهرس أو الفحص',maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:muted,fontSize:10)),
         ])),
         Builder(builder:(ctx)=>IconButton(tooltip:'خيارات الكتاب',icon:Icon(Icons.more_horiz,color:muted),onPressed:(){final box=ctx.findRenderObject() as RenderBox;studioBookMenu(book,box.localToGlobal(Offset.zero));})),
       ])))));
     })),
   ]);
 }
 Widget studioBookInspector(Map<String,Object?>? book){
   if(book==null)return Center(child:Text('اختر كتابًا لمعاينة بياناته',style:TextStyle(color:muted)));
   final id=book['book_id'] as int,files=pdfFiles(book);
   return SingleChildScrollView(padding:const EdgeInsets.all(24),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Text('معاينة المصدر',style:TextStyle(fontSize:12,fontWeight:FontWeight.w700,color:accent)),
     const SizedBox(height:14),Center(child:InkWell(onTap:()=>showCover(book),child:SizedBox(width:112,height:154,child:coverArt(book)))),
     const SizedBox(height:14),SelectableText(str(book['book_name']),textAlign:TextAlign.center,style:TextStyle(fontSize:21*menuAppearance.scale,fontWeight:FontWeight.bold,color:ink,height:1.45)),
     const SizedBox(height:7),Text(str(book['author_name']),textAlign:TextAlign.center,style:TextStyle(fontSize:14,color:muted,height:1.5)),
     const SizedBox(height:5),Text(studioCategoryOf(book),textAlign:TextAlign.center,style:TextStyle(fontSize:12,color:accent)),
     const SizedBox(height:18),Wrap(spacing:8,runSpacing:8,children:[
       FilledButton.icon(onPressed:()=>openBook(book),icon:const Icon(Icons.book_outlined,size:18),label:const Text('فتح القارئ')),
       OutlinedButton.icon(onPressed:()=>studioFavorite(book),icon:Icon(favorites.contains(id)?Icons.star:Icons.star_border,size:18),label:const Text('المفضلة')),
       OutlinedButton.icon(onPressed:()=>assignBookCollections(id),icon:const Icon(Icons.create_new_folder_outlined,size:18),label:const Text('مجموعاتي')),
       OutlinedButton.icon(onPressed:()=>textSearch(initialBooks:{id}),icon:const Icon(Icons.search,size:18),label:const Text('بحث في الكتاب')),
     ]),
     const SizedBox(height:20),Divider(color:line),
     const SizedBox(height:8),
     for(final item in [('القسم العلمي',studioCategoryOf(book)),('معرف الكتاب','$id'),('وفاة المؤلف',str(book['death_text'])),('مصدر الغلاف',coverIds.contains(id)?'غلاف أصلي محلي':'غلاف تعريفي'),('حالة النص',catalogLocal(book)?'متاح بحسب الفهرس أو الفحص':'غير متاح بحسب الفهرس أو الفحص'),('المصورات المسجلة','${files.length}')])
       Padding(padding:const EdgeInsets.symmetric(vertical:8),child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[Expanded(child:Text(item.$1,style:TextStyle(color:muted,fontSize:12))),Expanded(child:Text(item.$2.isEmpty?'غير محدد':item.$2,style:TextStyle(color:ink,fontWeight:FontWeight.w600,fontSize:13)))])),
     const SizedBox(height:16),Wrap(spacing:8,runSpacing:8,children:[OutlinedButton.icon(onPressed:()=>detailedBook(book),icon:const Icon(Icons.info_outline,size:18),label:const Text('بيانات الكتاب')),OutlinedButton.icon(onPressed:()=>showScannedBook(book),icon:const Icon(Icons.picture_as_pdf_outlined,size:18),label:const Text('النسخة المصورة'))]),
   ]));
 }
 Future<void> showStudioSymbols(String text)async{
   final report=studioSymbolReport(text),preview=studioArabicReadingPreview(text);
   final changed=preview!=text;
   bool normalized=false;
   await showDialog<void>(context:studioContext,builder:(dialog)=>StatefulBuilder(builder:(ctx,change)=>AlertDialog(
     title:const Text('فحص رموز النص الأصلية'),
     content:SizedBox(width:740,height:520,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       const Text('تُعرض الرموز كما وردت. المعاينة البديلة توحّد أشكال الحروف العربية المعروفة فقط، ولا تعيد تفسير الرموز المجهولة أو تعدّل المصدر.'),
       const SizedBox(height:8),
       SizedBox(height:100,child:SingleChildScrollView(child:SelectableText(report,textDirection:TextDirection.ltr))),
       const Divider(),
       SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('معاينة الحروف الموحّدة'),subtitle:Text(changed?'معاينة منفصلة؛ الاقتباس المعتمد من النص الأصلي.':'لا توجد أشكال قابلة للتوحيد في النص.'),value:normalized,onChanged:changed?(v)=>change(()=>normalized=v):null),
       Expanded(child:SingleChildScrollView(child:SelectableText(normalized?preview:text,textDirection:TextDirection.rtl,style:TextStyle(fontFamily:readerFont,fontFamilyFallback:studioArabicFallbacks,fontSize:22,height:1.8)))),
     ])),
     actions:[TextButton(onPressed:()=>Clipboard.setData(ClipboardData(text:report)),child:const Text('نسخ التقرير')),TextButton(onPressed:()=>Clipboard.setData(ClipboardData(text:text)),child:const Text('نسخ النص الأصلي')),TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إغلاق'))],
   )));
 }
 Widget studioSearchPreview(Map<String,String>? hit,bool titles,String term,BuildContext dialog,bool busy){
   if(hit==null)return Center(child:Text('ستظهر معاينة المصدر هنا',style:TextStyle(color:muted)));
   final parts=hit['id']!.split('-'),book=byId[int.tryParse(parts.first)],hitId=int.parse(parts.last);
   final pageId=titles?titlePageId(int.parse(parts.first),hitId):hitId;
   final meta=book==null||pageId==null?null:pageMeta(book['book_id'] as int,pageId);
   return Container(decoration:BoxDecoration(color:canvas,border:Border.all(color:line),borderRadius:BorderRadius.circular(10)),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
       Text(titles?'معاينة عنوان من الفهرس':'معاينة النص المخزن في الفهرس',style:TextStyle(color:accent,fontSize:12,fontWeight:FontWeight.w700)),
       if(!titles)Text('الحقل المطابق: ${studioSearchFieldLabel(hit['matched_field']??'body')}',style:TextStyle(color:accent,fontSize:12)),
       const SizedBox(height:8),Text(str(book?['book_name']??'كتاب غير معروف'),style:TextStyle(color:ink,fontWeight:FontWeight.bold,fontSize:20)),
       Text(book==null?'معرف الموضع $hitId':citation(book,meta),style:TextStyle(color:muted,fontSize:12)),
       const SizedBox(height:12),Wrap(spacing:8,runSpacing:6,children:[
         FilledButton.icon(onPressed:busy||book==null||pageId==null?null:(){Navigator.pop(dialog);openBook(book,targetPage:pageId,searchTerm:term);},icon:const Icon(Icons.book_outlined,size:17),label:const Text('فتح القارئ')),
         OutlinedButton.icon(onPressed:busy||book==null||pageId==null?null:()=>previewHit(dialog,book,pageId,meta,term),icon:const Icon(Icons.visibility_outlined,size:17),label:const Text('الصفحة كاملة')),
         OutlinedButton.icon(onPressed:busy?null:()=>Clipboard.setData(ClipboardData(text:'${studioSearchHitText(hit)}\n\n${titles?'عنوان':studioSearchFieldLabel(hit['matched_field']??'body')} — ${str(book?['book_name']??'كتاب غير معروف')} — معرف الموضع: ${hit['id']} · معرف الفهرس: ${hit['source_id']??hit['id']}')),icon:const Icon(Icons.copy,size:17),label:const Text('نسخ النص المفهرس')),
         IconButton(tooltip:'فحص رموز النص',onPressed:()=>showStudioSymbols(studioSearchHitText(hit)),icon:const Icon(Icons.text_fields,size:18)),
       ]),
     ])),
     Divider(height:1,color:line),
     Expanded(child:SingleChildScrollView(key:ValueKey(hit['id']),padding:const EdgeInsets.all(22),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       for(final part in studioSearchStoredParts(hit))...[
         Row(children:[Expanded(child:Text(titles?'عنوان مفهرس':studioSearchFieldLabel(part.field),style:TextStyle(color:accent,fontWeight:FontWeight.bold))),IconButton(tooltip:'نسخ الحقل مع معرف المصدر',onPressed:busy||part.text.isEmpty?null:()=>Clipboard.setData(ClipboardData(text:'${titles?'عنوان':studioSearchFieldLabel(part.field)}\n${part.text}\n\n${book==null?'كتاب غير معروف':citation(book,meta)}\nالموضع: ${hit['id']} · الفهرس: ${hit['source_id']??hit['id']}')),icon:const Icon(Icons.copy,size:17))]),
         SelectableText.rich(marked(part.text.isEmpty?'[الحقل مفهرس لكن نصه المخزن غير متاح]':part.text,term,TextStyle(fontSize:22,height:1.9,fontFamily:readerFont,fontFamilyFallback:studioArabicFallbacks,color:ink))),
         Divider(color:line),
       ],
     ]))),
   ]));
 }
 Widget studioPageProblem(){
   final missing=studioMissingBody(error),exactProblem=studioExactPageProblem(error);
   final book=selected;
   if(missing&&(alternatePageText.trim().isNotEmpty||hasCurrentImages)&&book!=null&&pages.isNotEmpty)return studioAlternatePage(book);
   return Center(child:SingleChildScrollView(padding:const EdgeInsets.all(24),child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:680),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Icon(missing?Icons.article_outlined:Icons.error_outline,size:44,color:muted),const SizedBox(height:12),
     Text(exactProblem=='missing'?'هذا الموضع غير موجود في فهرس النصوص':exactProblem=='duplicate'?'توجد وثائق متعددة لهذا الموضع':missing?'متن الصفحة غير متاح في الفهرس المحلي':'تعذرت قراءة الصفحة',textAlign:TextAlign.center,style:TextStyle(color:ink,fontWeight:FontWeight.bold,fontSize:22)),
     const SizedBox(height:10),Text(exactProblem=='missing'?'الموضع مسجل في ملف الكتاب، لكن الفهرس المحلي لم يرجع وثيقة بمعرفه. لا يعني ذلك بالضرورة فقدان النص من الشاملة الأصلية. استخدم النسخة المصورة المطابقة إن توفرت.':exactProblem=='duplicate'?'أوقفنا عرض النص لأن أكثر من وثيقة تحمل معرف الموضع نفسه. يلزم التحقق قبل الاستشهاد.':missing?'تم العثور على الموضع، لكن حقل النص الأصلي مفقود أو فارغ. قد تكون صفحة خالية أو ذات حواشٍ فقط أو نصها مخزنًا بصيغة أخرى. لم نستبدلها بنص من صفحة أخرى.':'يمكنك إعادة المحاولة أو فحص بيانات الموضع، دون تغيير ملفات المكتبة.',textAlign:TextAlign.center,style:TextStyle(color:muted,height:1.7)),
     if(book!=null&&currentPageId!=null)Padding(padding:const EdgeInsets.all(12),child:Text('${citation(book,pages[pos])}\nمعرف الموضع: $bookId-$currentPageId',textAlign:TextAlign.center,style:TextStyle(color:ink,fontSize:13))),
     if(readerRequestedPage!=null)Text('معرف الصفحة المطلوبة: $bookId-$readerRequestedPage',textAlign:TextAlign.center,style:TextStyle(color:muted)),
     Wrap(alignment:WrapAlignment.center,spacing:8,runSpacing:8,children:[
       if(currentPageId!=null)FilledButton.icon(onPressed:inspectReaderPage,icon:const Icon(Icons.manage_search,size:18),label:const Text('فحص الصفحة والمواضع المجاورة')),
       if(currentPageId!=null&&researchReady&&exactProblem.isEmpty)OutlinedButton.icon(onPressed:showFootnotes,icon:const Icon(Icons.notes_outlined,size:18),label:const Text('عرض الحواشي فقط')),
       if(book!=null)OutlinedButton.icon(onPressed:()=>showScannedBook(book),icon:const Icon(Icons.picture_as_pdf_outlined,size:18),label:const Text('النسخة المصورة')),
       if(pos+1<pages.length)OutlinedButton.icon(onPressed:()=>loadPage(pos+1),icon:const Icon(Icons.chevron_left),label:const Text('الصفحة التالية')),
     ]),
     const SizedBox(height:12),ExpansionTile(title:const Text('التفاصيل الفنية'),children:[SelectableText(alternatePageError.isEmpty?error:'$error\nتعذر قراءة الحقل الآخر: $alternatePageError',style:TextStyle(color:muted,fontSize:12)),TextButton.icon(onPressed:()=>Clipboard.setData(ClipboardData(text:error)),icon:const Icon(Icons.copy,size:16),label:const Text('نسخ الخطأ'))]),
   ]))));
 }
 Widget studioAlternatePage(Map<String,Object?> book){
   final ref=citation(book,pages[pos]),key='$bookId-$currentPageId';
   return SingleChildScrollView(key:ValueKey('alternate-$key'),padding:EdgeInsets.symmetric(horizontal:readerFillWidth?8:20,vertical:readerFillWidth?10:18),child:Center(child:ConstrainedBox(constraints:BoxConstraints(maxWidth:readerFillWidth?double.infinity:readerMeasure),child:Container(width:double.infinity,padding:EdgeInsets.all(readerFillWidth?18:24),decoration:BoxDecoration(color:documentColors.paper,border:Border.all(color:documentColors.line),borderRadius:BorderRadius.circular(8)),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Text(ref,style:TextStyle(color:muted,fontSize:12)),const SizedBox(height:12),
     Row(children:[Icon(Icons.info_outline,color:accent,size:18),const SizedBox(width:8),Expanded(child:Text(alternatePageText.trim().isNotEmpty?'نص متاح من حقل الحواشي (foot) — لا يوجد متن نصي قابل للاقتباس':'لا يوجد متن نصي قابل للاقتباس — مراجع الصور أدناه',style:TextStyle(color:muted,fontSize:13,height:1.5)))]),
     const SizedBox(height:20),
     if(alternatePageText.trim().isNotEmpty)SelectableText.rich(formattedPageText(alternatePageText,null,highlight,TextStyle(color:documentColors.ink,fontFamily:readerFont,fontFamilyFallback:studioArabicFallbacks,fontSize:size,height:spacing)),textAlign:readerAppearance.align),
     if(hasCurrentImages||studioHasImageCaption(alternatePageText))studioPageImageSection(book),
     const SizedBox(height:18),Divider(color:line),Text('معرف الموضع: $key${alternatePageText.trim().isNotEmpty?' · النص: foot':''}',textDirection:TextDirection.ltr,textAlign:TextAlign.right,style:TextStyle(color:muted,fontSize:12)),
     const SizedBox(height:8),Wrap(spacing:8,runSpacing:8,children:[
       OutlinedButton.icon(onPressed:alternatePageText.trim().isEmpty?null:()=>Clipboard.setData(ClipboardData(text:'[المحتوى المخزن في حقل foot؛ المتن غير متاح]\n$alternatePageText\n\n$ref\nمعرف الموضع: $key')),icon:const Icon(Icons.copy,size:16),label:const Text('نسخ مع بيان الحقل')),
       OutlinedButton.icon(onPressed:inspectReaderPage,icon:const Icon(Icons.manage_search,size:17),label:const Text('فحص الموضع')),
       OutlinedButton.icon(onPressed:()=>showScannedBook(book),icon:const Icon(Icons.picture_as_pdf_outlined,size:17),label:const Text('النسخة المصورة')),
     ]),
     ExpansionTile(title:const Text('التفاصيل الفنية'),children:[SelectableText(error,style:TextStyle(color:muted,fontSize:12)),TextButton.icon(onPressed:retryIllustratedPage,icon:const Icon(Icons.refresh),label:const Text('إعادة فحص الموضع'))]),
   ])))));
 }
 Widget studioReaderTools(){
   final available=!loading&&body.isNotEmpty;
   final book=selected!;
   return Padding(padding:const EdgeInsets.symmetric(horizontal:12,vertical:8),child:Wrap(spacing:7,runSpacing:5,crossAxisAlignment:WrapCrossAlignment.center,children:[
     FilledButton.tonalIcon(onPressed:loading||pages.isEmpty?null:()=>readerSetting(()=>readerContinuous=!readerContinuous),icon:Icon(readerContinuous?Icons.view_agenda_outlined:Icons.article_outlined,size:18),label:Text(readerContinuous?'قراءة متصلة':'صفحة مفردة')),
     PopupMenuButton<String>(tooltip:'أنماط القراءة',onSelected:applyReadingPreset,itemBuilder:(_)=>const [PopupMenuItem(value:'heritage',child:Text('التراثي')),PopupMenuItem(value:'modern',child:Text('العصري')),PopupMenuItem(value:'focus',child:Text('القراءة المركزة'))],child:Container(padding:const EdgeInsets.symmetric(horizontal:10,vertical:8),decoration:BoxDecoration(border:Border.all(color:line),borderRadius:BorderRadius.circular(8)),child:const Row(mainAxisSize:MainAxisSize.min,children:[Icon(Icons.auto_stories_outlined,size:17),SizedBox(width:5),Text('نمط القراءة')]))),
     OutlinedButton.icon(onPressed:loading||pages.isEmpty?null:()=>openReaderPanel('toc'),icon:const Icon(Icons.list_alt,size:18),label:const Text('الفهرس')),
     OutlinedButton.icon(onPressed:!loading&&pages.isNotEmpty&&researchReady?()=>openReaderPanel('foot'):null,icon:const Icon(Icons.notes_outlined,size:17),label:const Text('الحواشي')),
     OutlinedButton.icon(onPressed:()=>textSearch(inBook:true),icon:const Icon(Icons.search,size:17),label:const Text('بحث')),
     IconButton(tooltip:'البحث داخل الصفحة الحالية',onPressed:available?findOnPage:null,icon:const Icon(Icons.find_in_page_outlined,size:19)),
     OutlinedButton.icon(onPressed:available?savePage:null,icon:const Icon(Icons.bookmark_add_outlined,size:17),label:const Text('فائدة')),
     Tooltip(message:readerFillWidth?'العودة إلى عرض الصفحة الورقية':'ملء العرض المتاح مع إبقاء القوائم',child:OutlinedButton.icon(style:readerFillWidth?OutlinedButton.styleFrom(backgroundColor:active,foregroundColor:ink):null,onPressed:()=>readerSetting(()=>readerFillWidth=!readerFillWidth),icon:const Icon(Icons.swap_horiz,size:19),label:Text(readerFillWidth?'عرض ورقي':'العرض الكامل'))),
     IconButton(tooltip:'مظهر الورق والخط والهوامش',onPressed:showReaderAppearance,icon:const Icon(Icons.tune)),
     PopupMenuButton<String>(tooltip:'إعدادات القراءة',onSelected:(v){
       switch(v){case 'plus':readerSetting(()=>size=(size+2).clamp(16,44).toDouble());break;case 'minus':readerSetting(()=>size=(size-2).clamp(16,44).toDouble());break;case 'paper':showReaderAppearance();break;case 'headings':readerSetting(()=>formatHeadings=!formatHeadings);break;case 'compact':readerSetting(()=>spacing=1.5);break;case 'medium':readerSetting(()=>spacing=1.85);break;case 'wide':readerSetting(()=>spacing=2.2);break;case 'narrow':readerSetting((){readerFillWidth=false;readerMeasure=600;});break;case 'normal':readerSetting((){readerFillWidth=false;readerMeasure=780;});break;case 'full':readerSetting((){readerFillWidth=false;readerMeasure=1100;});break;case 'fill':readerSetting(()=>readerFillWidth=true);break;default:readerSetting(()=>readerFont=v);}
     },itemBuilder:(_)=>[
       PopupMenuItem(value:'plus',child:Text('تكبير الخط · ${size.toInt()}')),
       const PopupMenuItem(value:'minus',child:Text('تصغير الخط')),
       const PopupMenuDivider(),
       for(final font in ['Traditional Arabic','Arial','Tahoma'])PopupMenuItem(value:font,child:Text(font)),
       const PopupMenuDivider(),const PopupMenuItem(value:'compact',child:Text('تباعد متقارب')),const PopupMenuItem(value:'medium',child:Text('تباعد متوسط')),const PopupMenuItem(value:'wide',child:Text('تباعد واسع')),
       const PopupMenuItem(value:'narrow',child:Text('عرض النص: ضيق')),const PopupMenuItem(value:'normal',child:Text('عرض النص: متوسط')),const PopupMenuItem(value:'full',child:Text('عرض النص: واسع')),
       CheckedPopupMenuItem(value:'fill',checked:readerFillWidth,child:const Text('ملء عرض منطقة القراءة')),
       const PopupMenuItem(value:'paper',child:Text('مظهر الورق')),const PopupMenuItem(value:'headings',child:Text('تمييز العناوين الأصلية')),
     ],child:Container(padding:const EdgeInsets.all(10),decoration:BoxDecoration(border:Border.all(color:line),borderRadius:BorderRadius.circular(8)),child:const Row(mainAxisSize:MainAxisSize.min,children:[Icon(Icons.text_fields,size:18),SizedBox(width:5),Text('القراءة')]))),
     PopupMenuButton<String>(tooltip:'أدوات الكتاب',onSelected:(v){
       switch(v){case 'selection':saveSelection();break;case 'research':researchSelection();break;case 'printed':jumpPrinted();break;case 'foot':openReaderPanel('foot');break;case 'inspect':inspectReaderPage();break;case 'compare':showComparison();break;case 'details':showBookDetails();break;case 'pdf':showScannedBook(book);break;case 'find':findOnPage();break;case 'symbols':showStudioSymbols(body.isEmpty?alternatePageText:body);break;case 'history':showReadingTrail();break;case 'copy':Clipboard.setData(ClipboardData(text:'$body\n\n${citation(book,pages.isEmpty?null:pages[pos])}'));notice('تم نسخ النص مع المصدر');break;}
     },itemBuilder:(_)=>[
       PopupMenuItem(value:'selection',enabled:available,child:const Text('حفظ النص المحدد')),
       PopupMenuItem(value:'research',enabled:available,child:const Text('البحث عن النص المحدد')),
       PopupMenuItem(value:'printed',enabled:!loading&&pages.isNotEmpty,child:const Text('انتقال بالجزء والصفحة')),
       PopupMenuItem(value:'foot',enabled:!loading&&pages.isNotEmpty&&researchReady,child:const Text('الحواشي')),
       PopupMenuItem(value:'inspect',enabled:!loading&&pages.isNotEmpty,child:const Text('فحص الصفحة')),
       PopupMenuItem(value:'find',enabled:available,child:const Text('البحث في الصفحة')),
       PopupMenuItem(value:'symbols',enabled:available||alternatePageText.isNotEmpty,child:const Text('فحص رموز النص')),
       const PopupMenuDivider(),PopupMenuItem(value:'compare',enabled:available,child:const Text('مقارنة كتابين')),
       const PopupMenuItem(value:'details',child:Text('بيانات الكتاب')),const PopupMenuItem(value:'pdf',child:Text('النسخة المصورة')),const PopupMenuItem(value:'history',child:Text('سجل القراءة')),
       PopupMenuItem(value:'copy',enabled:available,child:const Text('نسخ الصفحة والمصدر')),
     ],child:Container(padding:const EdgeInsets.all(10),decoration:BoxDecoration(border:Border.all(color:line),borderRadius:BorderRadius.circular(8)),child:const Row(mainAxisSize:MainAxisSize.min,children:[Icon(Icons.more_horiz,size:18),SizedBox(width:5),Text('أدوات')]))),
   ]));
 }
 double get studioContentWidth{
   final render=studioScopeKey.currentContext?.findRenderObject();
   final width=render is RenderBox&&render.hasSize?render.size.width:MediaQuery.sizeOf(context).width;
   return width-(focus?20:railCollapsed||width<1060?92:contextualReaderRail?330:270);
 }
 void toggleReaderCatalog(){
   if(studioContentWidth<760){browseCollection(category);return;}
   refreshState(()=>showLibrary=!showLibrary);
 }
 void toggleReaderInspector(){
   if(wideReaderRail){readerSetting((){readerOutlineRail=false;readerInspector=false;});return;}
   if(readerInspector){readerSetting(()=>readerInspector=false);return;}
   openReaderPanel(readerInspectorTab);
 }
 void openReaderPanel(String tab){
   if(!focus&&!railCollapsed&&MediaQuery.sizeOf(context).width>=1060&&selected!=null){readerSetting((){readerOutlineRail=true;readerInspector=false;readerInspectorTab=tab;});return;}
   // Use existing dialogs when the page cannot accommodate an inspector.
   final width=studioContentWidth;
   final available=width-(showLibrary&&width>=760?studioCatalogWidth.clamp(260.0,(width-350).clamp(260.0,620.0).toDouble()).toDouble()+10:0);
   if(focus||available<920){if(tab=='toc'){showToc();}else if(tab=='foot'){showFootnotes();}else{showSaved();}return;}
   readerSetting((){readerInspector=true;readerInspectorTab=tab;});
 }
 Widget studioReaderInspector(Map<String,Object?> book){
   final id=book['book_id'] as int,pg=currentPageId;
   return Container(color:surface,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Padding(padding:const EdgeInsets.fromLTRB(12,8,8,4),child:Row(children:[Expanded(child:Text('فهرس الكتاب ومصادره',style:TextStyle(color:ink,fontWeight:FontWeight.w700))),IconButton(tooltip:'إخفاء لوحة المصدر',onPressed:()=>setting((){if(wideReaderRail)readerOutlineRail=false;readerInspector=false;}),icon:const Icon(Icons.close,size:18))])),
     Padding(padding:const EdgeInsets.symmetric(horizontal:8),child:Wrap(spacing:4,children:[
       for(final option in [('toc','الفهرس'),('foot','الحواشي'),('saved','الفوائد')])ChoiceChip(label:Text(option.$2),selected:readerInspectorTab==option.$1,onSelected:(_)=>refreshState(()=>readerInspectorTab=option.$1)),
     ])),
     Divider(color:line),
     Expanded(child:readerInspectorTab=='toc'?_StudioOutline(key:ValueKey('outline-$id-${tocRows.length}'),rows:tocRows,pages:pages,current:pg,load:()=>loadStudioOutline(id),onOpen:loadPage):readerInspectorTab=='foot'?(loading||pg==null?const Center(child:Text('اختر صفحة')):_StudioFootnotes(key:ValueKey('foot-$id-$pg'),load:()=>readStoredFoot('$id-$pg'),font:readerFont,reference:'${citation(book,pages[pos])}\nمعرف الموضع: $id-$pg')):ListView(children:[
       Padding(padding:const EdgeInsets.all(12),child:OutlinedButton.icon(onPressed:loading||body.isEmpty?null:savePage,icon:const Icon(Icons.bookmark_add_outlined,size:17),label:const Text('حفظ فائدة من الصفحة'))),
       if(!saved.any((v)=>v['book']==id))const Padding(padding:EdgeInsets.all(12),child:Text('لا توجد فوائد محفوظة لهذا الكتاب.')),
       for(final v in saved.where((v)=>v['book']==id))ListTile(title:Text(str(v['title']).isEmpty?str(v['text']):str(v['title']),maxLines:3,overflow:TextOverflow.ellipsis),subtitle:Text(str(v['citation']),maxLines:2,overflow:TextOverflow.ellipsis),onTap:(){final ix=pages.indexWhere((p)=>p['id']==v['pageId']);if(ix>=0)loadPage(ix);}),
       TextButton(onPressed:showSaved,child:const Text('جميع المحفوظات')),
     ])),
     Divider(color:line,height:1),Padding(padding:const EdgeInsets.all(10),child:Text(citation(book,currentPageId==null?null:pages[pos]),maxLines:3,overflow:TextOverflow.ellipsis,style:TextStyle(fontSize:11,color:muted))),
   ]));
 }
 Widget studioSelectionMenu(BuildContext ctx,EditableTextState editable){
   final items=editable.contextMenuButtonItems;
   final selection=editable.textEditingValue.selection;
   final text=editable.textEditingValue.text;
   if(body.isNotEmpty&&currentPageId!=null&&text==body&&selection.isValid&&!selection.isCollapsed&&selection.start>=0&&selection.end<=text.length){
     final quote=text.substring(selection.start,selection.end),sourceBook=bookId,sourcePage=currentPageId,generation=ticket;
     final ref=sourcePage==null||selected==null?'':citation(selected!,pages[pos]);
     bool validSource()=>mounted&&!loading&&ticket==generation&&bookId==sourceBook&&currentPageId==sourcePage&&body==text;
     return AdaptiveTextSelectionToolbar.buttonItems(anchors:editable.contextMenuAnchors,buttonItems:[
       ...items,
       ContextMenuButtonItem(label:'نسخ مع المصدر',onPressed:()async{editable.hideToolbar();if(validSource()&&sourcePage!=null){try{await Clipboard.setData(ClipboardData(text:'$quote\n\n$ref\nمعرف الموضع: $sourceBook-$sourcePage'));notice('نُسخ النص المحدد مع مصدره');}catch(ex){notice('تعذر النسخ: $ex');}}}),
       ContextMenuButtonItem(label:'حفظ فائدة',onPressed:(){editable.hideToolbar();if(validSource()){selectedQuote=quote;saveSelection();}}),
       ContextMenuButtonItem(label:'بحث علمي',onPressed:(){editable.hideToolbar();if(validSource()){selectedQuote=quote;researchSelection();}}),
     ]);
   }
   return AdaptiveTextSelectionToolbar.buttonItems(anchors:editable.contextMenuAnchors,buttonItems:items);
 }
}


int studioOutlineWeight(Map<String,dynamic> result){
 final rows=result['rows'];if(rows is! List)return 128;
 return rows.fold<int>(128,(sum,row)=>sum+(row is Map?studioTextWeight(str(row['body']))+studioTextWeight(str(row['foot']))+studioTextWeight(str(row['id'])):64));
}
typedef StudioOutlineEntry=({int id,int? parent,int? index,int depth,String label,bool expandable});
// Rebuild a forest from exact stored parent IDs, keeping source sibling
// order. Missing parents and cycles are exposed as roots, not guessed links.
List<StudioOutlineEntry> studioOutlineEntries(List<Map<String,Object?>> rows,List<Map<String,Object?>> pages,Map<int,String> labels){
 final positions={for(var i=0;i<pages.length;i++)pages[i]['id']:i};
 final records=<int,Map<String,Object?>>{};
 for(final row in rows){final id=row['id'];if(id is int)records.putIfAbsent(id,()=>row);}
 final parents=<int,int?>{};
 for(final e in records.entries){
   final parent=e.value['parent'];
   parents[e.key]=parent is int&&parent>0&&parent!=e.key&&records.containsKey(parent)?parent:null;
 }
 final resolved=<int>{};
 for(final id in records.keys){
   final chain=<int>{};int? cursor=id;
   while(cursor!=null&&!resolved.contains(cursor)){
     if(!chain.add(cursor)){parents[cursor]=null;break;}
     cursor=parents[cursor];
   }
   resolved.addAll(chain);
 }
 final children=<int?,List<int>>{};
 for(final id in records.keys){(children[parents[id]]??=<int>[]).add(id);}
 final result=<StudioOutlineEntry>[];
 final stack=<({int id,int depth})>[for(final id in (children[null]??const <int>[]).reversed)(id:id,depth:0)];
 while(stack.isNotEmpty){
   final item=stack.removeLast(),id=item.id,depth=item.depth;
   final branch=children[id]??const <int>[];
   final label=labels[id]?.trim()??'';
   result.add((id:id,parent:parents[id],index:positions[records[id]!['page']],depth:depth.clamp(0,6).toInt(),label:label.isEmpty?'عنوان $id':label,expandable:branch.isNotEmpty));
   for(final child in branch.reversed){stack.add((id:child,depth:depth+1));}
 }
 return result;
}
Set<int> studioOutlineActivePath(List<StudioOutlineEntry> rows,Set<int> active){
 final byId={for(final row in rows)row.id:row};
 final result=<int>{};
 for(final id in active){
   StudioOutlineEntry? current=byId[id];
   if(current?.expandable==true)result.add(id);
   while(current?.parent!=null){
     final parent=current!.parent!;
     if(!result.add(parent))break;
     current=byId[parent];
   }
 }
 return result;
}
Set<int> studioOutlineCollapsed(List<StudioOutlineEntry> rows,Set<int> active,{bool follow=true,Set<int> opened=const {},Set<int> closed=const {}}){
 final path=follow?studioOutlineActivePath(rows,active):const <int>{};
 return {for(final row in rows)if(row.expandable&&(closed.contains(row.id)||(!opened.contains(row.id)&&!path.contains(row.id))))row.id};
}
List<StudioOutlineEntry> studioVisibleOutline(List<StudioOutlineEntry> rows,Set<int> collapsed,String query){
 final q=norm(query.trim()),parents={for(final row in rows)row.id:row.parent};
 if(q.isNotEmpty)return rows.where((r)=>norm(r.label).contains(q)||str(r.id)==q).toList();
 return rows.where((r){final seen=<int>{r.id};var parent=r.parent;while(parent!=null&&seen.add(parent)){if(collapsed.contains(parent))return false;parent=parents[parent];}return true;}).toList();
}
// Selection describes the last heading page at or before the current page,
// not a claimed paragraph-level reading location.
Set<int> studioActiveOutlineIds(List<StudioOutlineEntry> rows,int current){
 if(current<0)return {};
 int? last;
 for(final row in rows){final i=row.index;if(i!=null&&i<=current&&(last==null||i>last))last=i;}
 if(last==null)return {};
 return rows.where((r)=>r.index==last).map((r)=>r.id).toSet();
}
int? studioAdjacentHeading(List<StudioOutlineEntry> rows,int? current,int direction){
 if(current==null)return null;
 int? best;
 for(final r in rows){final ix=r.index;if(ix==null)continue;
   if(direction<0&&ix<current&&(best==null||ix>best)){best=ix;}
   if(direction>0&&ix>current&&(best==null||ix<best)){best=ix;}
 }
 return best;
}
class _StudioOutline extends StatefulWidget{
 const _StudioOutline({super.key,required this.rows,required this.pages,required this.current,required this.load,required this.onOpen});
 final List<Map<String,Object?>> rows,pages;
 final int? current;
 final Future<Map<String,dynamic>> Function() load;
 final ValueChanged<int> onOpen;
 @override State<_StudioOutline> createState()=>_StudioOutlineState();
}
class _StudioOutlineState extends State<_StudioOutline>{
 late Future<Map<String,dynamic>> future;
 String query='';
 bool follow=true;
 final opened=<int>{},closed=<int>{};
 final scroll=ScrollController();
 Map<String,dynamic>? lastResult;
 final labels=<int,String>{};
 List<StudioOutlineEntry>? _all,_visible;
 List<Map<String,Object?>>? _sourceRows,_sourcePages;
 String? _filter;
 Set<int>? _collapsedSnapshot;
 int? _lastCurrent;
 bool _reveal=true;
 @override void initState(){super.initState();_reload();}
 @override void didUpdateWidget(covariant _StudioOutline old){
   super.didUpdateWidget(old);
   if(!identical(old.rows,widget.rows)||!identical(old.pages,widget.pages)){
     opened.clear();closed.clear();follow=true;_reload();
   }
 }
 @override void dispose(){scroll.dispose();super.dispose();}
 void _reload(){future=widget.rows.isEmpty?Future.value(<String,dynamic>{'rows':<Map<String,String>>[],'count':0}):widget.load();lastResult=null;labels.clear();_all=null;_visible=null;_reveal=true;}
 void _revealRow(int index,double extent){
   if(index<0)return;
   WidgetsBinding.instance.addPostFrameCallback((_){
     if(!mounted||!scroll.hasClients||query.trim().isNotEmpty)return;
     final position=scroll.position;
     if(!position.hasContentDimensions)return;
     final top=index*extent,bottom=top+extent;
     if(top<position.pixels||bottom>position.pixels+position.viewportDimension){
       final target=(top-position.viewportDimension*.30).clamp(0.0,position.maxScrollExtent).toDouble();
       scroll.jumpTo(target);
     }
   });
 }
 @override Widget build(BuildContext context)=>FutureBuilder<Map<String,dynamic>>(future:future,builder:(ctx,snap){
   if(snap.hasData&&!identical(lastResult,snap.data)){
     lastResult=snap.data;labels.clear();_all=null;_visible=null;_reveal=true;
     for(final hit in (snap.data?['rows'] as List? ?? [])){final id=int.tryParse(str(hit['id']).split('-').last);if(id!=null)labels[id]=readableText(str(hit['body']));}
   }
   if(_all==null||!identical(_sourceRows,widget.rows)||!identical(_sourcePages,widget.pages)){
     _sourceRows=widget.rows;_sourcePages=widget.pages;_all=studioOutlineEntries(widget.rows,widget.pages,labels);_visible=null;
   }
   final all=_all!;
   final current=widget.pages.indexWhere((p)=>p['id']==widget.current);
   final activeIds=studioActiveOutlineIds(all,current);
   final path=studioOutlineActivePath(all,activeIds);
   final collapsed=studioOutlineCollapsed(all,activeIds,follow:follow,opened:opened,closed:closed);
   if(_visible==null||_filter!=query||_collapsedSnapshot==null||_collapsedSnapshot!.length!=collapsed.length||!_collapsedSnapshot!.containsAll(collapsed)){
     _visible=studioVisibleOutline(all,collapsed,query);_filter=query;_collapsedSnapshot=Set.of(collapsed);
   }
   final rows=_visible!;
   final previous=studioAdjacentHeading(all,current<0?null:current,-1),next=studioAdjacentHeading(all,current<0?null:current,1);
   final theme=Theme.of(context),color=theme.colorScheme;
   final textSize=theme.textTheme.bodyMedium?.fontSize??14.0;
   final extent=(MediaQuery.textScalerOf(context).scale(textSize)*1.45+13).clamp(34.0,76.0).toDouble();
   if((_reveal||_lastCurrent!=current)&&follow&&query.trim().isEmpty){
     var index=rows.indexWhere((r)=>activeIds.contains(r.id));
     if(index<0)index=rows.lastIndexWhere((r)=>path.contains(r.id));
     _revealRow(index,extent);
   }
   _reveal=false;_lastCurrent=current;
   return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Padding(padding:const EdgeInsets.fromLTRB(8,4,8,4),child:TextField(decoration:const InputDecoration(isDense:true,hintText:'ابحث في كامل الفهرس',prefixIcon:Icon(Icons.search,size:17)),onChanged:(v)=>setState((){query=v;if(v.trim().isEmpty)_reveal=true;}))),
     Padding(padding:const EdgeInsets.symmetric(horizontal:5),child:Wrap(spacing:0,runSpacing:0,crossAxisAlignment:WrapCrossAlignment.center,children:[
       IconButton(visualDensity:VisualDensity.compact,tooltip:'الباب السابق',onPressed:previous==null?null:()=>widget.onOpen(previous),icon:const Icon(Icons.chevron_right,size:19)),
       IconButton(visualDensity:VisualDensity.compact,tooltip:'الباب التالي',onPressed:next==null?null:()=>widget.onOpen(next),icon:const Icon(Icons.chevron_left,size:19)),
       IconButton(visualDensity:VisualDensity.compact,tooltip:'العناوين الرئيسية فقط — طي جميع الفروع',onPressed:query.trim().isNotEmpty?null:()=>setState((){follow=false;opened.clear();closed.clear();}),icon:const Icon(Icons.unfold_less,size:19)),
       IconButton(visualDensity:VisualDensity.compact,tooltip:'توسيع جميع الفروع',onPressed:query.trim().isNotEmpty?null:()=>setState((){follow=false;closed.clear();opened.addAll(all.where((r)=>r.expandable).map((r)=>r.id));}),icon:const Icon(Icons.unfold_more,size:19)),
       IconButton(visualDensity:VisualDensity.compact,tooltip:'اتبع موضع القراءة وأظهر فرعه',onPressed:query.trim().isNotEmpty?null:()=>setState((){follow=true;opened.clear();closed.clear();_reveal=true;}),icon:Icon(Icons.my_location,size:18,color:follow?color.primary:color.onSurfaceVariant)),
     ])),
     Padding(padding:const EdgeInsets.fromLTRB(10,0,10,5),child:Text('${rows.length} من ${all.length} عنوانًا · ${query.trim().isNotEmpty?'بحث في كل الفروع':follow?'متابعة القراءة':opened.isEmpty?'العناوين الرئيسية':'عرض يدوي'}',style:theme.textTheme.bodySmall)),
     if(snap.connectionState==ConnectionState.waiting)const LinearProgressIndicator(),
     if(snap.hasError)Row(children:[const Expanded(child:Text('تعذر تحميل نص العناوين.')),IconButton(tooltip:'إعادة تحميل العناوين',onPressed:()=>setState(_reload),icon:const Icon(Icons.refresh))]),
     if(snap.hasData&&(snap.data!['count'] as int? ?? 0)>labels.length)const Padding(padding:EdgeInsets.all(8),child:Text('بعض العناوين لم تُحمّل.')),
     Expanded(child:rows.isEmpty?const Center(child:Text('لا توجد عناوين مطابقة')):ListView.builder(controller:scroll,itemExtent:extent,itemCount:rows.length,itemBuilder:(_,i){
       final r=rows[i],ix=r.index,selected=activeIds.contains(r.id),ancestor=path.contains(r.id),folded=collapsed.contains(r.id);
       final searching=query.trim().isNotEmpty;
       final label=r.label.replaceAll(RegExp(r'\s+'),' ').trim();
       final page=ix==null?'غير مرتبط':str(widget.pages[ix]['page']);
       return Padding(padding:const EdgeInsets.symmetric(horizontal:5,vertical:1),child:Material(color:selected?color.primaryContainer:ancestor&&folded?color.primaryContainer.withAlpha(100):Colors.transparent,borderRadius:BorderRadius.circular(5),child:InkWell(borderRadius:BorderRadius.circular(5),onTap:ix==null?null:()=>widget.onOpen(ix),child:Padding(padding:EdgeInsetsDirectional.only(start:searching?4:(r.depth*12.0).clamp(0.0,60.0).toDouble(),end:6),child:Row(children:[
         SizedBox(width:26,child:r.expandable?IconButton(padding:EdgeInsets.zero,constraints:const BoxConstraints(),tooltip:folded?'توسيع الفرع':'طي الفرع',onPressed:searching?null:()=>setState((){
           if(folded){closed.remove(r.id);opened.add(r.id);}else{opened.remove(r.id);closed.add(r.id);}
         }),icon:Icon(folded?Icons.chevron_left:Icons.expand_more,size:17)):const SizedBox.shrink()),
         Icon(r.expandable?(folded?Icons.folder_outlined:Icons.folder_open_outlined):Icons.description_outlined,size:16,color:selected||ancestor?color.primary:color.onSurfaceVariant),
         const SizedBox(width:6),
         Expanded(child:Tooltip(message:'${r.label}\n${ix==null?'الموضع غير موجود محليًا':'ص $page'}',child:Text(label,maxLines:1,overflow:TextOverflow.ellipsis,style:theme.textTheme.bodyMedium?.copyWith(fontWeight:selected||r.expandable?FontWeight.w600:FontWeight.normal,color:selected||ancestor?color.primary:null)))),
         if(ix!=null&&page.isNotEmpty)...[const SizedBox(width:4),Text(page,style:theme.textTheme.bodySmall)],
         if(ix==null)Icon(Icons.link_off,size:14,color:color.onSurfaceVariant),
       ])))));
     })),
   ]);
 });
}
class _StudioFootnotes extends StatefulWidget{
 const _StudioFootnotes({super.key,required this.load,required this.font,required this.reference});
 final String font,reference;
 final Future<String> Function() load;
 @override State<_StudioFootnotes> createState()=>_StudioFootnotesState();
}
class _StudioFootnotesState extends State<_StudioFootnotes>{
 late Future<String> future;
 String query='';
 @override void initState(){super.initState();future=widget.load();}
 @override Widget build(BuildContext context)=>FutureBuilder<String>(future:future,builder:(ctx,snap){
   if(snap.hasError)return Column(children:[Expanded(child:SingleChildScrollView(padding:const EdgeInsets.all(12),child:SelectableText('تعذر قراءة الحواشي: ${snap.error}'))),TextButton.icon(onPressed:()=>setState((){future=widget.load();}),icon:const Icon(Icons.refresh),label:const Text('إعادة المحاولة'))]);
   if(snap.connectionState==ConnectionState.waiting||!snap.hasData)return const Center(child:CircularProgressIndicator());
   final foot=snap.data!,ranges=studioArabicHighlightRanges(foot,query);
   final spans=<TextSpan>[];int cursor=0;
   for(final r in ranges){if(r.start>cursor)spans.add(TextSpan(text:foot.substring(cursor,r.start)));spans.add(TextSpan(text:foot.substring(r.start,r.end),style:const TextStyle(backgroundColor:Color(0xffefd58a),color:Color(0xff29271e))));cursor=r.end;}
   if(cursor<foot.length)spans.add(TextSpan(text:foot.substring(cursor)));
   return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Padding(padding:const EdgeInsets.all(8),child:Text(widget.reference,maxLines:3,overflow:TextOverflow.ellipsis,style:Theme.of(context).textTheme.bodySmall)),
     if(foot.isNotEmpty)...[
       Padding(padding:const EdgeInsets.symmetric(horizontal:8),child:TextField(decoration:const InputDecoration(hintText:'تمييز كلمات الحاشية',prefixIcon:Icon(Icons.search,size:17)),onChanged:(v)=>setState(()=>query=v))),
       Wrap(spacing:4,children:[TextButton.icon(onPressed:()=>Clipboard.setData(ClipboardData(text:'حواشي الصفحة (foot)\n$foot\n\n${widget.reference}')),icon:const Icon(Icons.copy,size:16),label:const Text('نسخ الحواشي والمصدر')),if(query.trim().isNotEmpty)Text('${ranges.length} تطابق',style:Theme.of(context).textTheme.bodySmall)]),
     ],
     Expanded(child:SingleChildScrollView(padding:const EdgeInsets.all(14),child:foot.isEmpty?const Text('لا توجد حاشية مخزنة لهذه الصفحة.'):SelectableText.rich(TextSpan(style:TextStyle(fontFamily:widget.font,fontFamilyFallback:studioArabicFallbacks,fontSize:21,height:1.8),children:spans)))),
   ]);
 });
}

extension StudioIllustratedReader on _LibraryScreenState{
 Future<void> retryIllustratedPage()async{
   final id=currentPageId,book=bookId;if(id==null||book==null||loading)return;
   final key='$book-$id';pageCache.remove(key);footOnlyCache.remove(key);footCache.remove(key);pageIllustrations.remove(key);
   await loadPage(pos);
 }
 Future<void> showImageEvidence(Map<String,Object?> book)async{
   final id=currentPageId;if(id==null)return;
   final bookNumber=book['book_id'] as int,key='$bookNumber-$id';
   final future=()async{
     final out=StringBuffer('Shamela Studio — تشخيص مراجع الصور\nالموضع المطلوب: $key\n');
     try{
       final raw=await readImageEvidence(key);
       out.writeln('معرف الوثيقة: ${raw.source}');
       out.writeln(studioImageEvidenceField('body',raw.body));
       out.writeln(studioImageEvidenceField('foot',raw.foot));
     }catch(e){out.writeln('تعذر قراءة الحقول: $e');}
     try{
       final db=sqlite3.open(bookFile(bookNumber),mode:OpenMode.readOnly);
       try{
         final cols=db.select('PRAGMA table_info(page)').map((r)=>str(r['name'])).toList();
         out.writeln('أعمدة جدول page: ${cols.join(', ')}');
         if(cols.contains('services')){
           final rows=db.select('SELECT services FROM page WHERE id=?',[id]);
           if(rows.length==1){final value=rows.single['services'];
             out.writeln('services: ${value is List<int>?'BLOB (${value.length} bytes)':studioBoundedEvidence(str(value),2000)}');
           }
         }
       }finally{db.dispose();}
     }catch(e){out.writeln('تعذر قراءة بيانات الموضع: $e');}
     if(mounted&&currentPageId==id&&bookId==bookNumber)refreshState(()=>currentIllustrations=pageIllustrations.get(key));
     return out.toString();
   }();
   await showDialog<void>(context:studioContext,builder:(dialog)=>FutureBuilder<String>(future:future,builder:(ctx,snap)=>AlertDialog(title:const Text('تشخيص مراجع الصور الأصلية'),content:SizedBox(width:780,height:490,child:snap.hasData?SingleChildScrollView(child:SelectableText(snap.data!,textDirection:TextDirection.ltr)):snap.hasError?SelectableText(str(snap.error)):const Center(child:CircularProgressIndicator())),actions:[
     TextButton(onPressed:snap.hasData?()=>Clipboard.setData(ClipboardData(text:snap.data!)):null,child:const Text('نسخ التقرير')),
     TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إغلاق')),
   ])));
 }
 bool get hasCurrentImages=>currentIllustrations?.body.isNotEmpty==true||currentIllustrations?.foot.isNotEmpty==true;
 Widget studioPageImageSection(Map<String,Object?> book){
   final images=currentIllustrations;
   final sourceKey='${book['book_id']}-$currentPageId';
   String source=sourceKey;
   try{source=studioAliases.resolve(sourceKey);}catch(_){}
   final sourceBook=int.tryParse(source.split('-').first)??(book['book_id'] as int);
   final folder=File(bookFile(sourceBook)).parent.path;
   return Padding(padding:const EdgeInsets.only(top:16,bottom:12),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     if(!hasCurrentImages)Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(border:Border.all(color:line),borderRadius:BorderRadius.circular(12)),child:Column(children:[
       Icon(Icons.image_not_supported_outlined,size:34,color:muted),const SizedBox(height:8),
       Text('ورد عنوان لصورة في النص، ولم نجد مرجع صورة في الترميز المسترجع.',textAlign:TextAlign.center,style:TextStyle(color:ink,fontSize:15,height:1.6)),
       const SizedBox(height:8),OutlinedButton.icon(onPressed:()=>showScannedBook(book),icon:const Icon(Icons.picture_as_pdf_outlined),label:const Text('فتح النسخة المصورة المطابقة')),
     ])),
     Align(alignment:AlignmentDirectional.centerStart,child:TextButton.icon(onPressed:()=>showImageEvidence(book),icon:const Icon(Icons.manage_search),label:const Text('تشخيص مراجع الصور'))),
     if(images!=null)for(final field in [(name:'body',refs:images.body),(name:'foot',refs:images.foot)])if(field.refs.isNotEmpty)...[
       Text('مراجع الصور من الحقل ${field.name} · ${field.refs.length}',style:TextStyle(color:muted,fontSize:13)),
       for(var i=0;i<field.refs.length;i++)StudioInlineImage(key:ValueKey('$source-${field.name}-$i'),image:field.refs[i],library:root,bookDirectory:folder),
     ],
   ]));
 }
}

extension StudioReadingShell on _LibraryScreenState{
 Widget studioReadingRail(){
   final book=selected!;
   return panel(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Padding(padding:const EdgeInsets.fromLTRB(10,12,10,6),child:Row(children:[
       const StudioMark(),const SizedBox(width:8),Expanded(child:Text('مساحة القراءة',style:TextStyle(color:ink,fontSize:16,fontWeight:FontWeight.bold))),
       IconButton(tooltip:'الرئيسية',onPressed:goHome,icon:const Icon(Icons.home_outlined,size:19)),
       IconButton(tooltip:'أقسام المكتبة',onPressed:()=>setting(()=>readerOutlineRail=false),icon:const Icon(Icons.library_books_outlined,size:19)),
     ])),
     Padding(padding:const EdgeInsets.symmetric(horizontal:12,vertical:5),child:Text(str(book['book_name']),maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(color:muted,fontSize:13,height:1.5))),
     Divider(color:line,height:1),
     Expanded(child:studioReaderInspector(book)),
     Divider(color:line,height:1),
     Padding(padding:const EdgeInsets.all(8),child:Wrap(spacing:5,children:[
       TextButton.icon(onPressed:()=>browseCollection(null),icon:const Icon(Icons.library_books_outlined,size:16),label:const Text('المكتبة')),
       TextButton.icon(onPressed:()=>textSearch(),icon:const Icon(Icons.search,size:16),label:const Text('بحث')),
       IconButton(tooltip:'طي القائمة',onPressed:()=>setting(()=>railCollapsed=true),icon:const Icon(Icons.keyboard_double_arrow_right,size:19)),
     ])),
   ]));
 }
 void applyReadingPreset(String preset){
   if(preset=='focus'){readerSetting((){focus=true;readerContinuous=true;readerFillWidth=false;});return;}
   readerSetting((){
     focus=false;readerContinuous=true;readerOutlineRail=true;readerInspectorTab='toc';railCollapsed=false;readerInspector=false;showLibrary=false;formatHeadings=true;
     if(preset=='heritage'){
       readerAppearance=const StudioReaderAppearance(theme:'heritageReader',margin:24,justified:false);readerFillWidth=true;readerFont='Traditional Arabic';size=26;spacing=1.65;
     }else{
       readerAppearance=const StudioReaderAppearance(theme:'follow',margin:30);readerFillWidth=true;size=24;spacing=1.75;
     }
   });
 }
 void inspectContinuousPosition(int index){
   if(index<0||index>=pages.length)return;
   readerSetting(()=>readerContinuous=false);unawaited(loadPage(index));
 }
 void syncEmbeddedPosition(int id,int index,StudioDisplayPage value){
   if(!mounted||!readerContinuous||loading||home||studioBrowsing||bookId!=id||index<0||index>=pages.length)return;
   final pg=pages[index]['id'] as int,key='$id-$pg';
   if(pos==index&&((value.footOnly&&alternatePageText==value.text)||(!value.footOnly&&body==value.text&&error.isEmpty)))return;
   refreshState((){
     pos=index;readerRequestedPage=null;selectedQuote='';body=value.footOnly?'':value.text;
     error=value.footOnly?'SHAMELA_NO_BODY $key':'';alternatePageText=value.footOnly?value.text:'';alternatePageError='';
     currentIllustrations=pageIllustrations.get(key);
     studioTabTargets[id]=pg;positions[id]=index;pageRefs[id]=pg;
     if(!value.footOnly&&value.text.isNotEmpty)rememberReading();
   });
   scheduleReadingPersist();
 }
}

extension StudioOutlineEvidence on _LibraryScreenState{
 Future<void> showOutlineEvidence()async{
   final id=bookId;
   if(id==null||loading){notice('افتح كتابًا أولًا');return;}
   final rows=List<Map<String,Object?>>.of(tocRows),pageList=List<Map<String,Object?>>.of(pages);
   final future=()async{
     final labels=<int,String>{},result=await loadStudioOutline(id);
     for(final hit in (result['rows'] as List? ?? [])){
       final key=str(hit['id']).split('-');
       if(key.length!=2||int.tryParse(key.first)!=id)continue;
       final titleId=int.tryParse(key.last);if(titleId!=null)labels[titleId]=readableText(str(hit['body']));
     }
     final forest=studioOutlineEntries(rows,pageList,labels);
     final original={for(final row in rows)row['id']:row['parent']};
     final out=StringBuffer('Shamela Studio — تشخيص شجرة الفهرس\nالكتاب: $id\nعناوين SQLite: ${rows.length} · عناوين Lucene المسترجعة: ${labels.length}\nالجذور: ${forest.where((r)=>r.parent==null).length} · الفروع القابلة للتوسيع: ${forest.where((r)=>r.expandable).length}\nالمواضع غير المرتبطة: ${forest.where((r)=>r.index==null).length}\nمعرف العنوان | الأب في المصدر | الأب المعروض | العمق | الصفحة المطبوعة | العنوان\n');
     for(final r in forest.take(1000)){
       out.writeln('${r.id} | ${original[r.id]??'—'} | ${r.parent??'—'} | ${r.depth} | ${r.index==null?'—':pageList[r.index!]['page']??'—'} | ${studioBoundedEvidence(r.label.replaceAll(RegExp(r'\s+'),' '),250)}');
     }
     if(forest.length>1000)out.writeln('اقتصر التقرير على أول 1000 عنوان من ${forest.length}.');
     return out.toString();
   }();
   await showDialog<void>(context:studioContext,builder:(dialog)=>FutureBuilder<String>(future:future,builder:(ctx,snap)=>AlertDialog(title:const Text('تشخيص شجرة الفهرس'),content:SizedBox(width:820,height:530,child:snap.hasData?SingleChildScrollView(child:SelectableText(snap.data!,textDirection:TextDirection.ltr)):snap.hasError?SelectableText(str(snap.error)):const Center(child:CircularProgressIndicator())),actions:[
     TextButton(onPressed:snap.hasData?()=>Clipboard.setData(ClipboardData(text:snap.data!)):null,child:const Text('نسخ التقرير')),
     TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إغلاق')),
   ])));
 }
}
