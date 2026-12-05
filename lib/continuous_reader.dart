part of 'main.dart';

// Bounded windows start at the requested position, not a guessed printed page.
class StudioReadingWindow{
 StudioReadingWindow({required this.total,required int start,this.capacity=18,this.batchSize=3})
   :assert(total>0),assert(capacity>0),assert(batchSize>0),
    start=start.clamp(0,total-1).toInt();
 final int total,start,capacity,batchSize;
 int get end=>(start+capacity).clamp(0,total).toInt(); // exclusive
 int? get previous=>start==0?null:(start-capacity).clamp(0,total-1).toInt();
 int? get next=>end<total?end:null;
 List<int> batch(int loaded){
   final first=(start+loaded.clamp(0,end-start)).toInt();
   final last=(first+batchSize).clamp(first,end).toInt();
   return [for(var i=first;i<last;i++)i];
 }
}
List<int> studioPrintedPositions(List<Map<String,Object?>> rows,String part,String page){
 final p=arabicDigits(part.trim()),n=arabicDigits(page.trim());
 if(n.isEmpty)return [];
 return [for(var i=0;i<rows.length;i++)
   if(arabicDigits(str(rows[i]['page']).trim())==n&&(p.isEmpty||arabicDigits(str(rows[i]['part']).trim())==p))i];
}
int? studioVisibleReadingPosition(List<({int index,double top,double bottom,bool readable})> rows,double anchor){
 int? best;double? distance;
 for(final row in rows){
   if(!row.readable||row.bottom<=row.top)continue;
   final d=anchor<row.top?row.top-anchor:anchor>row.bottom?anchor-row.bottom:0.0;
   if(distance==null||d<distance){distance=d;best=row.index;}
 }
 return best;
}
class _StudioContinuousEntry{
 const _StudioContinuousEntry({this.page,this.error=''});
 final StudioDisplayPage? page;
 final String error;
 bool get readable=>page!=null;
}
extension StudioContinuousMode on _LibraryScreenState{
 Future<void> showContinuousReader()async{
   final book=selected;
   if(book==null||pages.isEmpty||loading)return;
   final id=book['book_id'] as int,rows=List<Map<String,Object?>>.unmodifiable(pages);
   int last=pos;
   await showDialog<void>(context:studioContext,barrierDismissible:false,builder:(dialog)=>Directionality(
     textDirection:TextDirection.rtl,child:Dialog.fullscreen(child:_StudioContinuousReader(
       owner:this,book:book,rows:rows,initial:pos,onPosition:(index)=>last=index,
     )),
   ));
   if(mounted&&bookId==id&&last!=pos&&last>=0&&last<rows.length){
     final page=rows[last]['id'];
     final index=pages.indexWhere((row)=>row['id']==page);
     if(index>=0)await loadPage(index);
   }
 }
}
class _StudioContinuousReader extends StatefulWidget{
 const _StudioContinuousReader({super.key,required this.owner,required this.book,required this.rows,required this.initial,required this.onPosition,this.embedded=false,this.onVisiblePage});
 final _LibraryScreenState owner;
 final Map<String,Object?> book;
 final List<Map<String,Object?>> rows;
 final int initial;
 final ValueChanged<int> onPosition;
 final bool embedded;
 final void Function(int,StudioDisplayPage)? onVisiblePage;
 @override State<_StudioContinuousReader> createState()=>_StudioContinuousReaderState();
}
/// Retain the expensive formatted spans only while a small number of cards
/// need them. The signature includes every display option and exact source.
class StudioReaderSpanCache{
 final _cache=StudioMemoryCache<int,({Object signature,TextSpan span,int weight})>(8,maxWeight:4*1024*1024,weigh:(v)=>v.weight);
 int hits=0;
 TextSpan get(int index,Object signature,TextSpan Function() build){
   final previous=_cache.get(index);
   if(previous!=null&&previous.signature==signature){hits++;return previous.span;}
   final span=build();
   var weight=256;
   final stack=<InlineSpan>[span];
   while(stack.isNotEmpty&&weight<=4*1024*1024){
     final item=stack.removeLast();weight+=160;
     if(item is TextSpan){weight+=2*(item.text?.length??0);stack.addAll(item.children??const <InlineSpan>[]);}
   }
   _cache.put(index,(signature:signature,span:span,weight:weight));
   return span;
 }
 void remove(int index)=>_cache.remove(index);
 void clear()=>_cache.clear();
}
class _StudioContinuousReaderState extends State<_StudioContinuousReader>{
 final _scroll=ScrollController();
 final _viewport=GlobalKey();
 final _keys=<int,GlobalKey>{};
 final _entries=<int,_StudioContinuousEntry>{};
 final _spanCache=StudioReaderSpanCache();
 final _retrying=<int>{};
 late StudioReadingWindow _window;
 late int _active;
 late double _size;
 late bool _wide;
 late String _term;
 int _generation=0;
 bool _loading=false,_framePending=false;
 int? _reportedIndex;
 StudioDisplayPage? _reportedPage;
 _LibraryScreenState get owner=>widget.owner;
 int get _book=>widget.book['book_id'] as int;
 String _key(int index)=>'$_book-${widget.rows[index]['id']}';
 bool _valid(int generation)=>mounted&&generation==_generation;
 @override void initState(){
   super.initState();
   if(widget.embedded)owner.embeddedReader=this;
   _window=StudioReadingWindow(total:widget.rows.length,start:widget.initial);
   _active=widget.initial;_size=owner.size;_wide=owner.readerFillWidth;_term=owner.highlight;
   _scroll.addListener(_scheduleTrack);
   WidgetsBinding.instance.addPostFrameCallback((_){if(mounted)unawaited(_append());});
 }
 @override void dispose(){_generation++;if(identical(owner.embeddedReader,this))owner.embeddedReader=null;_scroll.dispose();super.dispose();}
 Future<_StudioContinuousEntry> _read(int index,{bool background=false})async{
   final generation=_generation;
   bool wanted()=>_valid(generation);
   try{return _StudioContinuousEntry(page:await owner.readDisplayPage(_key(index),background:background,stillWanted:wanted));}
   catch(ex){
     if(wanted()&&studioMissingBody('$ex')){
       final key=_key(index);
       if(!owner.pageIllustrations.containsKey(key)){try{await owner.readImageEvidence(key);}catch(_){}}
       final images=owner.pageIllustrations.get(key);
       if(studioHasPageImages(images))return const _StudioContinuousEntry(page:(text:'',footOnly:true));
     }
     return _StudioContinuousEntry(error:'$ex');
   }
 }
 Future<void> _append()async{
   if(!mounted||_loading)return;
   final batch=_window.batch(_entries.length);
   if(batch.isEmpty)return;
   final generation=_generation;
   setState(()=>_loading=true);
   for(final index in batch){
     final entry=await _read(index,background:_entries.isNotEmpty);
     if(!_valid(generation))return;
     setState(()=>_entries[index]=entry);
     _scheduleTrack();
   }
   if(_valid(generation)){setState(()=>_loading=false);_scheduleTrack();}
 }
 Future<void> _retry(int index)async{
   if(_retrying.contains(index))return;
   final generation=_generation;
   setState(()=>_retrying.add(index));_spanCache.remove(index);
   final key=_key(index);owner.pageCache.remove(key);owner.footOnlyCache.remove(key);owner.footCache.remove(key);owner.pageIllustrations.remove(key);
   final entry=await _read(index);
   if(!_valid(generation))return;
   setState((){_entries[index]=entry;_retrying.remove(index);});
   _scheduleTrack();
 }
 void _openWindow(int start){
   _generation++;
   if(_scroll.hasClients)_scroll.jumpTo(0);
   setState((){
     _window=StudioReadingWindow(total:widget.rows.length,start:start);
     _entries.clear();_spanCache.clear();_keys.clear();_retrying.clear();_reportedIndex=null;_reportedPage=null;_active=_window.start;_loading=false;
   });
   unawaited(_append());
 }
 void _scheduleTrack(){
   if(!mounted||_framePending)return;
   _framePending=true;
   WidgetsBinding.instance.addPostFrameCallback((_){
     _framePending=false;
     if(!mounted||!_scroll.hasClients)return;
     final viewport=_viewport.currentContext?.findRenderObject();
     if(viewport is! RenderBox||!viewport.hasSize)return;
     final origin=viewport.localToGlobal(Offset.zero).dy;
     final anchor=origin+(viewport.size.height*0.18);
     final visible=<({int index,double top,double bottom,bool readable})>[];
     for(final entry in _keys.entries){
       final render=entry.value.currentContext?.findRenderObject();
       if(render is! RenderBox||!render.attached||!render.hasSize)continue;
       final top=render.localToGlobal(Offset.zero).dy,bottom=top+render.size.height;
       if(bottom>origin&&top<origin+viewport.size.height){
         visible.add((index:entry.key,top:top,bottom:bottom,readable:_entries[entry.key]?.readable??false));
       }
     }
     final found=studioVisibleReadingPosition(visible,anchor);
     if(found!=null){_report(found);if(found!=_active)setState(()=>_active=found);}
     if(!_loading&&_scroll.position.hasContentDimensions&&_scroll.position.extentAfter<1200&&_entries.length<_window.end-_window.start&&_entries.values.any((e)=>e.readable)){
       unawaited(_append());
     }
   });
 }
 void _report(int index){
   final value=_entries[index]?.page;
   if(value==null||(_reportedIndex==index&&_reportedPage==value))return;
   _reportedIndex=index;_reportedPage=value;widget.onPosition(index);widget.onVisiblePage?.call(index,value);
 }
 bool seekVisible(int index){
   if(!mounted||!widget.embedded||owner.bookId!=_book||!identical(owner.pages,widget.rows)||!_scroll.hasClients||_entries[index]?.readable!=true)return false;
   final ctx=_keys[index]?.currentContext,render=ctx?.findRenderObject();
   if(ctx==null||render is! RenderBox||!render.attached||!render.hasSize)return false;
   unawaited(Scrollable.ensureVisible(ctx,duration:Duration.zero,alignment:0.03));
   if(_active!=index)setState(()=>_active=index);
   _report(index);
   _scheduleTrack();
   return true;
 }
 Future<void> _jump()async{
   String ordinal='${_active+1}',part='',printed='';
   bool byPrinted=false;
   String? validation;
   final target=await showDialog<int>(context:context,builder:(dialog)=>StatefulBuilder(builder:(ctx,change){
     final matches=byPrinted?studioPrintedPositions(widget.rows,part,printed):<int>[];
     return AlertDialog(title:const Text('الانتقال إلى موضع'),content:SizedBox(width:520,height:360,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       SegmentedButton<bool>(segments:const [ButtonSegment(value:false,label:Text('الترتيب')),ButtonSegment(value:true,label:Text('الجزء والصفحة'))],selected:{byPrinted},onSelectionChanged:(v)=>change((){byPrinted=v.first;validation=null;})),
       const SizedBox(height:14),
       if(!byPrinted)TextFormField(initialValue:ordinal,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:'ترتيب الصفحة من 1 إلى ${widget.rows.length}',errorText:validation),onChanged:(v)=>ordinal=v)
       else...[
         Row(children:[Expanded(child:TextFormField(initialValue:part,decoration:const InputDecoration(labelText:'الجزء (اختياري)'),onChanged:(v)=>change(()=>part=v))),const SizedBox(width:10),Expanded(child:TextFormField(initialValue:printed,decoration:const InputDecoration(labelText:'الصفحة المطبوعة'),onChanged:(v)=>change(()=>printed=v)))]),
         const SizedBox(height:10),Text('${matches.length} موضع مطابق'),
         Expanded(child:ListView.builder(itemCount:matches.length,itemBuilder:(_,i){final index=matches[i],row=widget.rows[index];return ListTile(title:Text('ج ${row['part']??'—'} · ص ${row['page']??'—'}'),subtitle:Text('الموضع ${index+1}'),onTap:()=>Navigator.pop(dialog,index));})),
       ],
     ])),actions:[TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إلغاء')),if(!byPrinted)FilledButton(onPressed:(){final n=int.tryParse(arabicDigits(ordinal.trim()));if(n==null||n<1||n>widget.rows.length){change(()=>validation='أدخل رقمًا ضمن النطاق');return;}Navigator.pop(dialog,n-1);},child:const Text('انتقال'))]);
   }));
   if(mounted&&target!=null)_openWindow(target);
 }
 Future<void> _foot(int index)async{
   final future=owner.readStoredFoot(_key(index));
   await showDialog<void>(context:context,builder:(dialog)=>AlertDialog(title:Text('حواشي الموضع ${index+1}'),content:SizedBox(width:650,height:410,child:FutureBuilder<String>(future:future,builder:(ctx,snap){
     if(snap.hasError)return SingleChildScrollView(child:SelectableText('تعذر استرجاع الحواشي: ${snap.error}'));
     if(!snap.hasData)return const Center(child:CircularProgressIndicator());
     final text=snap.data!;
     return SingleChildScrollView(child:SelectableText(text.isEmpty?'لا توجد حاشية مخزنة.':text,style:TextStyle(fontFamily:owner.readerFont,fontFamilyFallback:studioArabicFallbacks,fontSize:_size,height:owner.spacing)));
   })),actions:[TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إغلاق'))]));
 }
 void _scrollTo(int index){
   final ctx=_keys[index]?.currentContext;
   if(ctx!=null)unawaited(Scrollable.ensureVisible(ctx,duration:const Duration(milliseconds:160),alignment:0.05));
 }
 @override Widget build(BuildContext context){
   if(widget.embedded){final layoutChanged=_size!=owner.size||_wide!=owner.readerFillWidth;_size=owner.size;_wide=owner.readerFillWidth;_term=owner.highlight;if(layoutChanged)_scheduleTrack();}
   final row=widget.rows[_active];
   final matches=<int>[if(!widget.embedded&&_term.trim().isNotEmpty)for(final entry in _entries.entries)if(entry.value.page!=null&&studioArabicHighlightRanges(entry.value.page!.text,_term).isNotEmpty)entry.key];
   final next=_window.next,previous=_window.previous;
   final canAppend=_entries.length<_window.end-_window.start;
   final content=Column(children:[
     if(!widget.embedded)Container(color:owner.surface,padding:const EdgeInsets.symmetric(horizontal:16,vertical:8),child:Wrap(spacing:14,runSpacing:8,crossAxisAlignment:WrapCrossAlignment.center,children:[
       Text('الموضع ${_active+1} / ${widget.rows.length} · ج ${row['part']??'—'} · ص ${row['page']??'—'}',style:TextStyle(color:owner.accent,fontWeight:FontWeight.w700)),
       SizedBox(width:250,child:TextFormField(initialValue:_term,decoration:const InputDecoration(isDense:true,prefixIcon:Icon(Icons.search,size:18),hintText:'تمييز كلمات في الصفحات المحملة'),onChanged:(v)=>setState(()=>_term=v))),
       if(_term.trim().isNotEmpty)Text('${matches.length} صفحة مطابقة ضمن المحمّل',style:TextStyle(color:owner.muted,fontSize:12)),
       if(matches.isNotEmpty)TextButton.icon(onPressed:()=>_scrollTo(matches.firstWhere((i)=>i>_active,orElse:()=>matches.first)),icon:const Icon(Icons.arrow_downward,size:17),label:const Text('المطابقة التالية')),
       TextButton.icon(onPressed:_jump,icon:const Icon(Icons.numbers,size:17),label:const Text('انتقال')),
     ])),
     if(!widget.embedded)LinearProgressIndicator(value:(_active+1)/widget.rows.length,minHeight:3),
     Expanded(child:Container(key:_viewport,child:Scrollbar(controller:_scroll,thumbVisibility:true,child:ListView.builder(
       controller:_scroll,padding:EdgeInsets.symmetric(horizontal:_wide?8:18,vertical:8),
       // Only the visible and nearby cards are laid out. Loaded text remains
       // in the bounded window; off-screen widgets need not stay mounted.
       itemCount:_entries.length+2,
       itemBuilder:(ctx,slot){
         Widget child;
         if(slot==0){child=previous==null?const SizedBox.shrink():Align(alignment:Alignment.center,child:TextButton.icon(onPressed:()=>_openWindow(previous),icon:const Icon(Icons.keyboard_arrow_up),label:const Text('نطاق الصفحات السابق')));}
         else if(slot==_entries.length+1){
           child=_loading?const Padding(padding:EdgeInsets.all(14),child:Center(child:CircularProgressIndicator())):canAppend?OutlinedButton.icon(onPressed:_append,icon:const Icon(Icons.expand_more),label:const Text('تحميل صفحات أخرى')):next!=null?FilledButton.icon(onPressed:()=>_openWindow(next),icon:const Icon(Icons.arrow_downward),label:const Text('متابعة إلى نطاق الصفحات التالي')):Padding(padding:const EdgeInsets.all(16),child:Text('نهاية الكتاب',textAlign:TextAlign.center,style:TextStyle(color:owner.muted)));
         }else{
           final index=_window.start+slot-1;
           child=Padding(padding:const EdgeInsets.only(bottom:7),child:Container(key:_keys.putIfAbsent(index,()=>GlobalKey()),child:_card(index,_entries[index]!)));
         }
         return Center(child:ConstrainedBox(constraints:BoxConstraints(maxWidth:_wide?double.infinity:owner.readerMeasure),child: SizedBox(width:double.infinity,child:child)));
       },
     )))),
     if(!widget.embedded)Container(color:owner.surface,padding:const EdgeInsets.symmetric(horizontal:16,vertical:8),child:Row(children:[
       Expanded(child:Text('النطاق ${_window.start+1}–${_window.end} · المحمّل ${_entries.length}',style:TextStyle(color:owner.muted,fontSize:12))),
       if(previous!=null)IconButton(tooltip:'النطاق السابق',onPressed:()=>_openWindow(previous),icon:const Icon(Icons.keyboard_arrow_up)),
       if(next!=null)IconButton(tooltip:'النطاق التالي',onPressed:()=>_openWindow(next),icon:const Icon(Icons.keyboard_arrow_down)),
       TextButton(onPressed:()=>Navigator.pop(context),child:const Text('العودة إلى القراءة العادية')),
     ])),
   ]);
   if(widget.embedded)return content;
   return Scaffold(backgroundColor:owner.canvas,appBar:AppBar(backgroundColor:owner.surface,leading:IconButton(tooltip:'العودة إلى القارئ',onPressed:()=>Navigator.pop(context),icon:const Icon(Icons.arrow_back)),title:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
     Text(str(widget.book['book_name']),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:19,fontWeight:FontWeight.w700)),
     Text('القراءة المتصلة · ${str(widget.book['author_name'])}',maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(fontSize:12,color:owner.muted)),
   ]),actions:[IconButton(tooltip:'تصغير الخط',onPressed:()=>setState(()=>_size=(_size-2).clamp(16,44).toDouble()),icon:const Icon(Icons.text_decrease)),IconButton(tooltip:'تكبير الخط',onPressed:()=>setState(()=>_size=(_size+2).clamp(16,44).toDouble()),icon:const Icon(Icons.text_increase)),IconButton(tooltip:_wide?'عرض ورقي':'عرض كامل',onPressed:()=>setState(()=>_wide=!_wide),icon:const Icon(Icons.swap_horiz)),IconButton(tooltip:'انتقال إلى موضع',onPressed:_jump,icon:const Icon(Icons.numbers))]),
   body:SafeArea(child:content));
 }
 Widget _card(int index,_StudioContinuousEntry entry){
   final row=widget.rows[index],page=entry.page;
   final ref=owner.citation(widget.book,row);
   final colors=owner.documentColors;
   final style=TextStyle(fontSize:_size,height:owner.spacing,color:colors.ink,fontFamily:owner.readerFont,fontFamilyFallback:studioArabicFallbacks,fontWeight:owner.readerAppearance.theme=='heritageReader'?FontWeight.w600:FontWeight.normal);
   final key=_key(index),cached=owner.pageCache[_key(index)];
   final parsed=page?.footOnly==true?null:cached;
   final text=page?.text;
   final textSpan=text==null?null:_spanCache.get(index,(text,parsed?.headings,parsed?.sourceRed,_term,style,colors.paper,colors.heading,owner.formatHeadings,owner.readerAppearance.theme,owner.readerAppearance.expandHonorifics),()=>owner.formattedPageText(text,parsed,_term,style));
   final images=owner.pageIllustrations.get(key)??(body:cached?.images??const <StudioImageRef>[],foot:const <StudioImageRef>[]);
   final caption=studioHasImageCaption(page?.text??'');
   String resolved=key;if(studioHasPageImages(images)){try{resolved=owner.studioAliases.resolve(key);}catch(_){}}
   final sourceBook=int.tryParse(resolved.split('-').first)??_book;
   final imagePanel=studioHasPageImages(images)||caption||page?.text.isEmpty==true?StudioContinuousImages(illustrations:images,library:root,bookDirectory:File(owner.bookFile(sourceBook)).parent.path,caption:caption||page?.text.isEmpty==true,onInspect:widget.embedded?()=>owner.inspectContinuousPosition(index):null):null;
   return _StudioContinuousCard(key:ValueKey('$_generation-$index'),index:index,row:row,reference:ref,page:page,error:entry.error,retrying:_retrying.contains(index),
     paper:colors.paper,line:colors.line,accent:colors.heading,muted:colors.muted,align:owner.readerAppearance.align,active:index==_active,margin:owner.readerAppearance.margin,expandHonorifics:owner.readerAppearance.expandHonorifics,
     alias:owner.studioAliasNote(widget.book,row),imagePanel:imagePanel,
     textSpan:textSpan,
     onRetry:()=>_retry(index),onFoot:()=>_foot(index),
     onSave:page==null||page.footOnly||page.text.isEmpty?null:(text)=>owner.saveCaptured(widget.book,row['id'] as int,text,ref,context),
   );
 }
}
class _StudioContinuousCard extends StatefulWidget{
 const _StudioContinuousCard({super.key,required this.index,required this.row,required this.reference,required this.page,required this.error,required this.retrying,required this.paper,required this.line,required this.accent,required this.muted,required this.align,required this.alias,required this.textSpan,required this.onRetry,required this.onFoot,required this.onSave,required this.active,required this.margin,required this.expandHonorifics,this.imagePanel});
 final int index;
 final Map<String,Object?> row;
 final String reference,error,alias;
 final StudioDisplayPage? page;
 final bool retrying,active,expandHonorifics;
 final double margin;
 final Color paper,line,accent,muted;
 final TextAlign align;
 final TextSpan? textSpan;
 final Widget? imagePanel;
 final VoidCallback onRetry,onFoot;
 final ValueChanged<String>? onSave;
 @override State<_StudioContinuousCard> createState()=>_StudioContinuousCardState();
}
class _StudioContinuousCardState extends State<_StudioContinuousCard>{
 String _selection='';
 @override void didUpdateWidget(covariant _StudioContinuousCard oldWidget){
   super.didUpdateWidget(oldWidget);
   if(oldWidget.page!=widget.page||oldWidget.expandHonorifics!=widget.expandHonorifics)_selection='';
 }
 Future<void> _copy(String text)async{
   await Clipboard.setData(ClipboardData(text:'$text\n\n${widget.page?.footOnly==true?'$studioFootLabel\n':''}${widget.reference}'));
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('نُسخ النص مع مصدر الصفحة')));
 }
 @override Widget build(BuildContext context){
   final w=widget,page=w.page;
   return Container(decoration:BoxDecoration(color:w.paper,border:Border.all(color:w.active?w.accent:w.line),borderRadius:BorderRadius.circular(6)),padding:EdgeInsets.symmetric(horizontal:w.margin,vertical:14),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Row(children:[Expanded(child:Text(w.reference,maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:w.muted,fontSize:11))),PopupMenuButton<String>(tooltip:'أدوات الصفحة',onSelected:(v){if(v=='copy'&&page!=null&&page.text.isNotEmpty)_copy(page.text);if(v=='save'&&page!=null)w.onSave?.call(page.text);if(v=='foot')w.onFoot();},itemBuilder:(_)=>[PopupMenuItem(value:'copy',enabled:page!=null&&page.text.isNotEmpty,child:const Text('نسخ الصفحة مع المصدر')),PopupMenuItem(value:'save',enabled:w.onSave!=null,child:const Text('حفظ فائدة')),const PopupMenuItem(value:'foot',child:Text('الحواشي'))],icon:Icon(Icons.more_horiz,size:20,color:w.muted))]),
     if(w.alias.isNotEmpty)Text(w.alias,style:TextStyle(color:w.muted,fontSize:12)),
     Divider(color:w.line),
     if(page==null)...[
       Text('تعذر استرجاع هذه الصفحة من المصدر المحدد.',style:TextStyle(color:Theme.of(context).colorScheme.error)),
       SelectableText(w.error,style:const TextStyle(fontSize:12)),
       Align(alignment:AlignmentDirectional.centerStart,child:TextButton.icon(onPressed:w.retrying?null:w.onRetry,icon:const Icon(Icons.refresh),label:Text(w.retrying?'جارٍ إعادة المحاولة':'إعادة المحاولة'))),
     ]else...[
       if(page.footOnly)Padding(padding:const EdgeInsets.only(bottom:8),child:Text(page.text.isEmpty?'لا يوجد متن نصي؛ توجد مراجع صور من الوثيقة الأصلية.':'نص من حقل foot — ليس متنًا موثقًا',style:TextStyle(color:w.muted,fontSize:12))),
       if(page.text.isNotEmpty)SelectableText.rich(w.textSpan!,textAlign:w.align,onSelectionChanged:(selection,_){
         final text=page.text;
         final selected=studioOriginalDisplaySelection(text,selection,expandHonorifics:w.expandHonorifics);
         if(selected!=_selection)setState(()=>_selection=selected);
       }),
       if(_selection.isNotEmpty)Wrap(spacing:8,children:[
         TextButton.icon(onPressed:()=>_copy(_selection),icon:const Icon(Icons.copy,size:16),label:const Text('نسخ المحدد مع المصدر')),
         if(w.onSave!=null)TextButton.icon(onPressed:()=>w.onSave!(_selection),icon:const Icon(Icons.bookmark_add_outlined,size:16),label:const Text('حفظ المحدد')),
       ]),
     ],
     if(w.imagePanel!=null)w.imagePanel!,
     const SizedBox(height:8),Center(child:Container(padding:const EdgeInsets.symmetric(horizontal:10,vertical:4),decoration:BoxDecoration(color:w.active?w.accent:Colors.transparent,border:Border.all(color:w.active?w.accent:w.line),borderRadius:BorderRadius.circular(4)),child:Text(studioPrintedPageLabel(w.row),style:TextStyle(color:w.active?Colors.white:w.muted,fontSize:12,fontWeight:FontWeight.bold)))),
   ]));
 }
}

String studioPrintedPageLabel(Map<String,Object?> page){
 final number=str(page['page']).trim(),part=str(page['part']).trim();
 if(number.isEmpty)return 'الموضع ${page['id']??'—'}';
 return part.isEmpty?'ص $number':'ج $part · ص $number';
}
class StudioReaderPositionSlider extends StatefulWidget{
 const StudioReaderPositionSlider({super.key,required this.index,required this.total,required this.enabled,required this.onSeek});
 final int index,total;
 final bool enabled;
 final ValueChanged<int> onSeek;
 @override State<StudioReaderPositionSlider> createState()=>_StudioReaderPositionSliderState();
}
class _StudioReaderPositionSliderState extends State<StudioReaderPositionSlider>{
 double? draft;
 @override Widget build(BuildContext context){
   final max=(widget.total-1).clamp(1,10000000).toDouble(),value=(draft??widget.index.toDouble()).clamp(0.0,max).toDouble();
   return SizedBox(height:22,child:Slider(value:value,min:0,max:max,label:'الموضع ${value.round()+1}',onChanged:!widget.enabled?null:(v)=>setState(()=>draft=v),onChangeEnd:!widget.enabled?null:(v){setState(()=>draft=null);final index=v.round().clamp(0,widget.total-1).toInt();if(index!=widget.index)widget.onSeek(index);}));
 }
}

bool studioHasPageImages(StudioPageIllustrations? images)=>images?.body.isNotEmpty==true||images?.foot.isNotEmpty==true;
class StudioContinuousImages extends StatefulWidget{
 const StudioContinuousImages({super.key,required this.illustrations,required this.library,required this.bookDirectory,required this.caption,this.onInspect});
 final StudioPageIllustrations illustrations;
 final String library,bookDirectory;
 final bool caption;
 final VoidCallback? onInspect;
 @override State<StudioContinuousImages> createState()=>_StudioContinuousImagesState();
}
class _StudioContinuousImagesState extends State<StudioContinuousImages>{
 bool expanded=false;
 @override Widget build(BuildContext context){
   final images=widget.illustrations,count=images.body.length+images.foot.length;
   return Padding(padding:const EdgeInsets.only(top:10),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     if(count==0&&widget.caption)const Text('لا يتوفر مرجع صورة محفوظ للعرض هنا. افحص الموضع في الصفحة المفردة.'),
     if(count>0)Align(alignment:AlignmentDirectional.centerStart,child:OutlinedButton.icon(onPressed:()=>setState(()=>expanded=!expanded),icon:Icon(expanded?Icons.expand_less:Icons.image_outlined),label:Text(expanded?'إخفاء الصور':'عرض الصور الأصلية ($count)'))),
     if(expanded)for(final field in [(name:'body',refs:images.body),(name:'foot',refs:images.foot)])if(field.refs.isNotEmpty)...[
       Text('مراجع الصور من ${field.name}'),
       for(var i=0;i<field.refs.length;i++)StudioInlineImage(key:ValueKey('${field.name}-$i'),image:field.refs[i],library:widget.library,bookDirectory:widget.bookDirectory),
     ],
     if(widget.onInspect!=null)Align(alignment:AlignmentDirectional.centerStart,child:TextButton.icon(onPressed:widget.onInspect,icon:const Icon(Icons.manage_search),label:const Text('معاينة الموضع والصور في الصفحة المفردة'))),
   ]));
 }
}
