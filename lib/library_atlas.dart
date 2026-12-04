part of 'main.dart';

Map<String,List<StudioCategory>> studioAtlasGroups(List<StudioCategory> options,String query){
 final q=norm(query.trim()),result=<String,List<StudioCategory>>{};
 for(final entry in groupStudioCategories(options).entries){
   final shown=q.isEmpty||norm(entry.key).contains(q)?entry.value:entry.value.where((o)=>norm(o.label).contains(q)).toList();
   if(shown.isNotEmpty)result[entry.key]=shown;
 }
 return result;
}
int studioGalleryColumns(double width,{bool compact=false})=>(width/(compact?160:210)).floor().clamp(1,compact?8:6).toInt();
class StudioCatalogIndex{
 List<Map<String,Object?>>? _source,_categorySource;
 final _normalized=<Map<String,Object?>,String>{};
 final _labels=<Object?,String>{};
 final _orders=<int,List<Map<String,Object?>>>{};
 String? _lastKey;
 List<Map<String,Object?>> _last=[];
 int hits=0,misses=0,lastMs=0;
 int get indexed=>_normalized.length;
 String categoryLabel(List<Map<String,Object?>> categories,Object? id){
   if(!identical(_categorySource,categories)){
     _categorySource=categories;_labels.clear();
     for(final c in categories){_labels[c['category_id']]=str(c['category_name']);}
   }
   return _labels[id]??'غير مصنف';
 }
 List<Map<String,Object?>> filter(List<Map<String,Object?>> books,{required String query,required String match,required int? category,required Set<int> categories,required int order,required bool favoritesOnly,required Set<int> favorites,required bool localOnly,required int localRevision,required List<int> recent,required bool Function(Map<String,Object?>,int?) inCategory,required bool Function(Map<String,Object?>) isLocal}){
   final timer=Stopwatch()..start();
   if(!identical(_source,books)){
     _source=books;_normalized.clear();_orders.clear();_lastKey=null;
     for(final b in books){_normalized[b]=norm('${b['book_name']} ${b['author_name']}');}
   }
   final q=norm(query.trim()),tokens=q.split(RegExp(r'\s+')).where((s)=>s.isNotEmpty).toList();
   final key=jsonEncode([q,match,category,categories.toList()..sort(),order,favoritesOnly,if(favoritesOnly)favorites.toList()..sort(),localOnly,if(localOnly)localRevision,if(order==3)recent]);
   if(key==_lastKey){hits++;return _last;}
   misses++;
   final idMatch=RegExp(r'^#([0-9]+)
Map<String,Object?>? studioGallerySelection(List<Map<String,Object?>> rows,int? id){
 return studioFirst(rows.where((b)=>b['book_id']==id))??studioFirst(rows);
}
IconData studioScienceIcon(String group)=>switch(group){
 'القرآن وعلومه'=>Icons.menu_book_rounded,
 'الحديث والسنة'=>Icons.hub_outlined,
 'الفقه وأصوله'=>Icons.balance_outlined,
 'العقيدة والفكر'=>Icons.lightbulb_outline,
 'التاريخ والتراجم'=>Icons.history_edu_outlined,
 'اللغة والأدب'=>Icons.translate,
 _=>Icons.auto_stories_outlined,
};
extension LibraryAtlas on _LibraryScreenState{
 void studioTogglePin(int id){
   if(!studioPinnedCategories.contains(id)&&studioPinnedCategories.length>=40){notice('يمكن تثبيت 40 قسمًا كحد أقصى');return;}
   setting((){if(!studioPinnedCategories.remove(id))studioPinnedCategories.add(id);});
 }
 void _browseAtlas(Set<int> ids){
   browseCollection(null);
   refreshState(()=>studioCategoryFilter.addAll(ids));
 }
 Future<void> showLibraryAtlas()async{
   String filter='';
   final chosen=await showDialog<Set<int>>(context:studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
     final groups=studioAtlasGroups(studioOptions,filter);
     final showLectures=norm('المحاضرات المفرغة والدروس').contains(norm(filter.trim()));
     return Dialog.fullscreen(child:Scaffold(backgroundColor:canvas,appBar:AppBar(title:const Text('أطلس العلوم والأقسام'),leading:IconButton(tooltip:'إغلاق الأطلس',onPressed:()=>Navigator.pop(dialog),icon:const Icon(Icons.close))),body:Padding(padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       Text('كل الأقسام الأصلية، في خريطة واحدة',style:TextStyle(color:ink,fontFamily:'Traditional Arabic',fontSize:34,fontWeight:FontWeight.bold)),
       Text('${studioNumber(categories.length)} قسمًا في الفهرس · ${studioNumber(books.length)} سجل كتاب',style:TextStyle(color:muted)),
       const SizedBox(height:14),
       TextField(autofocus:true,decoration:const InputDecoration(hintText:'ابحث عن قسم أو علم...',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>filter=v)),
       const SizedBox(height:10),
       Expanded(child:ListView(padding:const EdgeInsets.only(bottom:12),children:[
         if(showLectures)ListTile(tileColor:active,leading:Icon(Icons.record_voice_over_outlined,color:accent),title:const Text('المحاضرات المفرغة والدروس'),subtitle:Text('${studioNumber(lectureCount)} سجلًا بحسب نوع الكتاب؛ قد تتداخل مع الأقسام'),trailing:const Icon(Icons.chevron_left),onTap:()=>Navigator.pop(dialog,{-6})),
         for(final entry in groups.entries)Padding(padding:const EdgeInsets.only(top:12),child:Container(decoration:BoxDecoration(color:surface,border:Border.all(color:line),borderRadius:BorderRadius.circular(12)),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
           ListTile(leading:Icon(studioScienceIcon(entry.key),color:accent,size:25),title:Text(entry.key,style:const TextStyle(fontWeight:FontWeight.bold)),subtitle:Text('${entry.value.length} قسمًا ظاهرًا · ${studioNumber(entry.value.fold<int>(0,(a,b)=>a+b.count))} سجلًا'),trailing:TextButton(onPressed:()=>Navigator.pop(dialog,entry.value.map((o)=>o.id).toSet()),child:const Text('عرض المجموعة الظاهرة'))),
           Divider(height:1,color:line),
           for(final option in entry.value)ListTile(dense:true,contentPadding:const EdgeInsetsDirectional.only(start:28,end:16),title:Text(option.label),trailing:Row(mainAxisSize:MainAxisSize.min,children:[Text(studioNumber(option.count),style:TextStyle(color:muted)),IconButton(tooltip:studioPinnedCategories.contains(option.id)?'إلغاء تثبيت القسم':'تثبيت القسم في القائمة',icon:Icon(studioPinnedCategories.contains(option.id)?Icons.push_pin:Icons.push_pin_outlined,color:accent,size:18),onPressed:(){studioTogglePin(option.id);change((){});})]),onTap:()=>Navigator.pop(dialog,{option.id})),
         ]))),
         if(groups.isEmpty&&!showLectures)const Padding(padding:EdgeInsets.all(24),child:Center(child:Text('لا توجد أقسام مطابقة'))),
       ])),
       Align(alignment:AlignmentDirectional.centerStart,child:TextButton.icon(onPressed:()=>Navigator.pop(dialog,<int>{}),icon:const Icon(Icons.library_books_outlined),label:const Text('جميع الكتب'))),
     ]))));
   })));
   if(chosen==null||!mounted)return;
   if(chosen.length==1&&chosen.contains(-6)){browseCollection(_LibraryScreenState.lecturesId);return;}
   if(chosen.length==1){browseCollection(chosen.single);return;}
   _browseAtlas(chosen);
 }
 Widget studioNewHome(){
   final rec=recent.where(byId.containsKey).map((id)=>byId[id]!).toList();
   final featured=studioFirst(rec),favoritesList=favorites.where(byId.containsKey).take(12).map((id)=>byId[id]!).toList();
   final display=rec.isEmpty?books.where((b)=>coverIds.contains(b['book_id'])).take(8).toList():rec.take(8).toList();
   final groups=groupStudioCategories(studioOptions);
   return SingleChildScrollView(padding:const EdgeInsets.fromLTRB(22,20,22,32),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Container(decoration:BoxDecoration(color:night?const Color(0xff202f2c):const Color(0xff213e36),borderRadius:BorderRadius.circular(18)),padding:const EdgeInsets.all(22),child:LayoutBuilder(builder:(ctx,box){
       final heading=Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
         const Text('مكتبة التراث العلمي',style:TextStyle(color:Color(0xffd8c49a),fontSize:13,letterSpacing:0.6)),
         const SizedBox(height:8),
         Text('اقرأ. ابحث. دوّن.',style:TextStyle(color:Colors.white,fontFamily:'Traditional Arabic',fontSize:box.maxWidth<520?34:49,height:1.15,fontWeight:FontWeight.bold)),
         const SizedBox(height:8),const Text('مساحة للعلم، من الكتاب الأول إلى بحثك الأخير.',style:TextStyle(color:Color(0xffd0e1d7),fontSize:14)),
         const SizedBox(height:18),
         TextField(controller:searchController,style:const TextStyle(color:Color(0xff213e36)),cursorColor:const Color(0xff35654e),textInputAction:TextInputAction.search,decoration:InputDecoration(filled:true,fillColor:Colors.white,hintText:'ابحث باسم كتاب أو مؤلف',hintStyle:const TextStyle(color:Color(0xff5c6d62)),prefixIcon:const Icon(Icons.search,color:Color(0xff35654e)),suffixIcon:IconButton(tooltip:'بحث في الفهرس',onPressed:(){query=searchController.text;browse(null);},icon:const Icon(Icons.arrow_back,color:Color(0xff35654e)))),onChanged:(v)=>query=v,onSubmitted:(v){query=v;browse(null);}),
         const SizedBox(height:12),Wrap(spacing:8,runSpacing:8,children:[
           FilledButton.icon(style:FilledButton.styleFrom(backgroundColor:const Color(0xffe5d6b6),foregroundColor:const Color(0xff213e36)),onPressed:()=>textSearch(),icon:const Icon(Icons.manage_search,size:18),label:const Text('البحث في النصوص')),
           OutlinedButton.icon(style:OutlinedButton.styleFrom(foregroundColor:Colors.white,side:const BorderSide(color:Color(0xff6e8c7d))),onPressed:showLibraryAtlas,icon:const Icon(Icons.account_tree_outlined,size:18),label:const Text('أطلس العلوم')),
         ]),
       ]);
       final stats=Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
         const Text('المكتبة في أرقام',style:TextStyle(color:Color(0xffd8c49a),fontSize:12)),
         for(final pair in [(books.length,'سجل كتاب'),(categories.length,'قسمًا علميًا'),(coverIds.length,'غلافًا أصليًا')])Padding(padding:const EdgeInsets.only(top:10),child:Row(children:[Text(studioNumber(pair.$1),style:const TextStyle(color:Colors.white,fontSize:24,fontWeight:FontWeight.w700)),const SizedBox(width:8),Expanded(child:Text(pair.$2,style:const TextStyle(color:Color(0xffd0e1d7),fontSize:12)))])),
       ]);
       return box.maxWidth>=700?Row(children:[Expanded(child:heading),const SizedBox(width:30),Container(width:1,height:156,color:const Color(0xff547468)),const SizedBox(width:24),SizedBox(width:180,child:stats)]):heading;
     })),
     const SizedBox(height:20),
     studioSection('مساحة القراءة',link:'سجل المواضع',action:showReadingTrail),
     const SizedBox(height:8),
     Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(color:surface,border:Border.all(color:line),borderRadius:BorderRadius.circular(12)),child:Row(children:[
       if(featured!=null)SizedBox(width:64,height:88,child:coverArt(featured))else Container(width:64,height:88,decoration:BoxDecoration(color:active,borderRadius:BorderRadius.circular(8)),child:Icon(Icons.auto_stories_outlined,color:accent,size:28)),
       const SizedBox(width:14),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
         Text(featured==null?'ابدأ قراءة كتاب':'آخر كتاب مفتوح',style:TextStyle(color:accent,fontSize:11,fontWeight:FontWeight.w700)),
         Text(featured==null?'استكشف تراث المكتبة':str(featured['book_name']),maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(color:ink,fontSize:20,fontWeight:FontWeight.bold)),
         if(featured!=null)Text(str(featured['author_name']),maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:muted,fontSize:12)),
         const SizedBox(height:6),TextButton.icon(onPressed:featured==null?()=>browseCollection(null):()=>openBook(featured),icon:const Icon(Icons.arrow_back,size:17),label:Text(featured==null?'تصفح الكتب':'متابعة القراءة')),
       ])),
     ])),
     const SizedBox(height:20),
     if(studioPinnedCategories.isNotEmpty)...[
       studioSection('أقسامي المثبتة',link:'إدارة',action:showLibraryAtlas),const SizedBox(height:8),
       Wrap(spacing:8,runSpacing:8,children:[for(final o in studioOptions.where((o)=>studioPinnedCategories.contains(o.id)))ActionChip(avatar:Icon(Icons.push_pin_outlined,color:accent,size:16),label:Text(o.label),onPressed:()=>browseCollection(o.id))]),const SizedBox(height:20),
     ],
     studioSection('أبواب المعرفة',link:'كل الأقسام',action:showLibraryAtlas),const SizedBox(height:8),
     LayoutBuilder(builder:(ctx,box){
       final columns=box.maxWidth>=1050?4:box.maxWidth>=680?3:box.maxWidth>=390?2:1;
       final width=(box.maxWidth-(columns-1)*10)/columns;
       return Wrap(spacing:10,runSpacing:10,children:[
         for(final group in groups.entries)SizedBox(width:width,child:_sciencePortal(group.key,group.value)),
         SizedBox(width:width,child:Material(color:surface,borderRadius:BorderRadius.circular(12),child:InkWell(onTap:()=>browseCollection(_LibraryScreenState.lecturesId),borderRadius:BorderRadius.circular(12),child:Container(padding:const EdgeInsets.all(14),decoration:BoxDecoration(border:Border.all(color:line),borderRadius:BorderRadius.circular(12)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
           Icon(Icons.record_voice_over_outlined,color:accent,size:28),const SizedBox(height:10),Text('المحاضرات المفرغة',maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:ink,fontWeight:FontWeight.bold)),Text('${studioNumber(lectureCount)} درسًا ومحاضرة',style:TextStyle(color:muted,fontSize:11)),const SizedBox(height:8),Icon(Icons.arrow_back,color:accent,size:17),
         ]))))),
       ]);
     }),
     const SizedBox(height:20),studioSection(rec.isEmpty?'من رفوف المكتبة':'الكتب الأخيرة',link:'عرض الرفوف',action:showVisualLibrary),const SizedBox(height:9),
     if(display.isNotEmpty)SizedBox(height:224,child:ListView.separated(scrollDirection:Axis.horizontal,itemCount:display.length,separatorBuilder:(_,__)=>const SizedBox(width:12),itemBuilder:(_,i)=>studioShelfBook(display[i]))),
     if(favoritesList.isNotEmpty)...[
       const SizedBox(height:20),studioSection('المفضلة',link:'عرض الكل',action:(){browseCollection(null);refreshState(()=>favoritesOnly=true);}),const SizedBox(height:8),
       SizedBox(height:224,child:ListView.separated(scrollDirection:Axis.horizontal,itemCount:favoritesList.length,separatorBuilder:(_,__)=>const SizedBox(width:12),itemBuilder:(_,i)=>studioShelfBook(favoritesList[i]))),
     ],
     const SizedBox(height:20),studioSection('أدوات العمل العلمي'),const SizedBox(height:8),
     LayoutBuilder(builder:(ctx,box){
       final columns=box.maxWidth>=670?2:1,width=(box.maxWidth-(columns-1)*10)/columns;
       return Wrap(spacing:10,runSpacing:10,children:[
         for(final item in [(title:'مركز الباحث',detail:'الفوائد والمشروعات والمسودات',icon:Icons.edit_note,run:showResearchCenter),(title:'دليل المؤلفين',detail:'تصفح كتب المؤلف',icon:Icons.people_outline,run:showAuthorIndex),(title:'مقارنة المصادر',detail:'عرض الاختلافات بين النصوص',icon:Icons.compare_arrows,run:showComparison),(title:'الكتب المصورة',detail:'النسخ المحلية المصورة',icon:Icons.picture_as_pdf_outlined,run:showScanLibrary),(title:'القرآن والتفسير',detail:'البوابة العلمية وفهرس الآيات',icon:Icons.menu_book_outlined,run:()=>showScienceHub('quran')),(title:'الحديث والسنة',detail:'البوابة العلمية وفهرس الأسانيد',icon:Icons.hub_outlined,run:()=>showScienceHub('hadith'))])SizedBox(width:width,child:studioTile(item.title,item.detail,item.icon,item.run)),
       ]);
     }),
     if(profileError.isNotEmpty)Text(profileError,style:TextStyle(color:muted)),
   ]));
 }
 Widget _sciencePortal(String group,List<StudioCategory> options){
   final count=options.fold<int>(0,(a,b)=>a+b.count);
   return Material(color:surface,borderRadius:BorderRadius.circular(12),child:InkWell(borderRadius:BorderRadius.circular(12),onTap:()=>_browseAtlas(options.map((o)=>o.id).toSet()),child:Container(padding:const EdgeInsets.all(14),decoration:BoxDecoration(border:Border.all(color:line),borderRadius:BorderRadius.circular(12)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
     Icon(studioScienceIcon(group),color:accent,size:28),const SizedBox(height:10),Text(group,maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:ink,fontWeight:FontWeight.bold)),
     Text('${options.length} قسم · ${studioNumber(count)} سجل',maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:muted,fontSize:11)),const SizedBox(height:8),Icon(Icons.arrow_back,color:accent,size:17),
   ]))));
 }
 Widget studioGallery(List<Map<String,Object?>> rows){
   final chosen=studioGallerySelection(rows,studioPreviewId);
   final scope=studioCategoryFilter.isNotEmpty?'${studioCategoryFilter.length} أقسام مختارة':categoryName;
   return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Padding(padding:const EdgeInsets.fromLTRB(18,14,18,10),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       Row(children:[Expanded(child:Text(scope,style:TextStyle(color:ink,fontFamily:'Traditional Arabic',fontSize:32,fontWeight:FontWeight.bold))),if(selected!=null)TextButton.icon(onPressed:()=>refreshState((){home=false;studioBrowsing=false;}),icon:const Icon(Icons.auto_stories_outlined,size:18),label:const Text('العودة للقارئ'))]),
       Text('${studioNumber(rows.length)} سجلًا في نطاق العرض',style:TextStyle(color:muted,fontSize:12)),
       const SizedBox(height:10),
       TextField(controller:searchController,decoration:InputDecoration(hintText:'اسم الكتاب أو المؤلف أو #معرف الكتاب',prefixIcon:const Icon(Icons.search),suffixIcon:query.isEmpty?null:IconButton(tooltip:'مسح البحث',onPressed:(){searchController.clear();refreshState(()=>query='');},icon:const Icon(Icons.close))),onChanged:(v)=>refreshState(()=>query=v)),
       const SizedBox(height:8),
       Wrap(spacing:6,runSpacing:6,crossAxisAlignment:WrapCrossAlignment.center,children:[
         OutlinedButton.icon(onPressed:showLibraryAtlas,icon:const Icon(Icons.account_tree_outlined,size:17),label:const Text('الأقسام')),
         StudioCategoryMenu(label:'تحديد أقسام',options:studioOptions,initial:studioCategoryFilter.isNotEmpty?studioCategoryFilter:studioOptions.any((o)=>o.id==category)?{category!}:{},onApply:(v)=>refreshState((){category=null;studioCategoryFilter..clear()..addAll(v);studioPreviewId=null;})),
         FilterChip(label:const Text('المفضلة'),selected:favoritesOnly,onSelected:(v)=>refreshState(()=>favoritesOnly=v)),
         FilterChip(label:const Text('محلي بحسب الفهرس'),selected:localOnly,onSelected:(v)=>refreshState(()=>localOnly=v)),
         PopupMenuButton<int>(tooltip:'ترتيب الكتب',initialValue:order,onSelected:(v)=>setting(()=>order=v),itemBuilder:(_)=>const [PopupMenuItem(value:0,child:Text('اسم الكتاب')),PopupMenuItem(value:1,child:Text('المؤلف')),PopupMenuItem(value:2,child:Text('تاريخ الوفاة')),PopupMenuItem(value:3,child:Text('آخر الكتب المفتوحة أولًا'))],icon:const Icon(Icons.sort)),
         SegmentedButton<String>(segments:const [ButtonSegment(value:'gallery',icon:Icon(Icons.grid_view),label:Text('أغلفة')),ButtonSegment(value:'list',icon:Icon(Icons.view_list_outlined),label:Text('قائمة')),ButtonSegment(value:'classic',icon:Icon(Icons.vertical_split_outlined),label:Text('تقليدي'))],selected:{studioBrowseLayout},showSelectedIcon:false,onSelectionChanged:(v)=>setting(()=>studioBrowseLayout=v.first)),
         IconButton(tooltip:'لوحة بيانات الكتاب',onPressed:()=>setting(()=>studioBrowseInspector=!studioBrowseInspector),isSelected:studioBrowseInspector,icon:const Icon(Icons.info_outline)),
         FilterChip(label:const Text('كل الكلمات'),selected:studioCatalogMatch=='words',onSelected:(v)=>setting(()=>studioCatalogMatch=v?'words':'phrase')),
         if(studioBrowseLayout=='gallery')IconButton(tooltip:studioGalleryDensity=='compact'?'أغلفة أكبر':'أغلفة مكثفة',onPressed:()=>setting(()=>studioGalleryDensity=studioGalleryDensity=='compact'?'comfortable':'compact'),icon:Icon(studioGalleryDensity=='compact'?Icons.zoom_out_map:Icons.grid_on)),
         if(category!=null&&studioOptions.any((o)=>o.id==category))IconButton(tooltip:studioPinnedCategories.contains(category)?'إلغاء تثبيت القسم':'تثبيت القسم',onPressed:()=>studioTogglePin(category!),icon:Icon(studioPinnedCategories.contains(category)?Icons.push_pin:Icons.push_pin_outlined,color:accent)),
         IconButton(tooltip:'مسح الفلاتر',onPressed:()=>browseCollection(null),icon:const Icon(Icons.filter_alt_off_outlined)),
       ]),
       if(legacyGroup(category)!=null)Text(legacyGroup(category)!.description,style:TextStyle(color:muted,fontSize:11)),
     ])),
     Divider(height:1,color:line),
     Expanded(child:LayoutBuilder(builder:(ctx,box){
       final inspector=studioBrowseInspector&&box.maxWidth>=940;
       final body=rows.isEmpty?Center(child:Text('لا توجد كتب مطابقة',style:TextStyle(color:muted))):LayoutBuilder(builder:(ctx,space){
         if(studioBrowseLayout=='list')return ListView.separated(key:const PageStorageKey('gallery-list'),padding:const EdgeInsets.all(12),itemCount:rows.length,separatorBuilder:(_,__)=>Divider(height:1,color:line),itemBuilder:(_,i){
           final b=rows[i],id=b['book_id'] as int;
           return GestureDetector(onSecondaryTapDown:(d)=>studioBookMenu(b,d.globalPosition),child:ListTile(selected:inspector&&chosen?['book_id']==id,leading:SizedBox(width:33,height:47,child:coverArt(b,compact:true)),title:Text(str(b['book_name']),maxLines:2,overflow:TextOverflow.ellipsis),subtitle:Text('${str(b['author_name'])} · ${studioCategoryOf(b)}',maxLines:1,overflow:TextOverflow.ellipsis),trailing:IconButton(tooltip:'فتح الكتاب',onPressed:()=>openBook(b),icon:const Icon(Icons.arrow_back)),onTap:(){if(inspector){refreshState(()=>studioPreviewId=id);}else{openBook(b);}}));
         });
         final compact=studioGalleryDensity=='compact',columns=studioGalleryColumns(space.maxWidth-24,compact:studioGalleryDensity=='compact');
         return GridView.builder(key:const PageStorageKey('gallery-grid'),padding:const EdgeInsets.all(12),gridDelegate:SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:columns,mainAxisSpacing:12,crossAxisSpacing:12,mainAxisExtent:compact?215:250),itemCount:rows.length,itemBuilder:(_,i)=>_galleryBook(rows[i],inspector,chosen?['book_id']));
       });
       if(!inspector)return body;
       return Row(crossAxisAlignment:CrossAxisAlignment.stretch,children:[Expanded(child:body),VerticalDivider(width:1,color:line),SizedBox(width:310,child:studioBookInspector(chosen))]);
     })),
   ]);
 }
 Widget _galleryBook(Map<String,Object?> book,bool inspector,Object? chosen){
   final id=book['book_id'] as int,selected=inspector&&id==chosen;
   return GestureDetector(onSecondaryTapDown:(d)=>studioBookMenu(book,d.globalPosition),child:Material(color:selected?active:surface,borderRadius:BorderRadius.circular(12),child:InkWell(borderRadius:BorderRadius.circular(12),onTap:(){if(inspector){refreshState(()=>studioPreviewId=id);}else{openBook(book);}},onDoubleTap:()=>openBook(book),child:Container(decoration:BoxDecoration(border:Border.all(color:selected?accent:line),borderRadius:BorderRadius.circular(12)),padding:const EdgeInsets.all(10),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Expanded(child:Stack(fit:StackFit.expand,children:[
       Container(decoration:BoxDecoration(color:canvas,borderRadius:BorderRadius.circular(8)),padding:const EdgeInsets.all(9),child:Center(child:SizedBox(width:studioGalleryDensity=='compact'?78:96,child:coverArt(book)))),
       PositionedDirectional(top:2,end:2,child:Material(color:surface,borderRadius:BorderRadius.circular(8),child:IconButton(tooltip:favorites.contains(id)?'إزالة من المفضلة':'إضافة للمفضلة',onPressed:()=>studioFavorite(book),icon:Icon(favorites.contains(id)?Icons.star:Icons.star_border,size:19,color:accent)))),
     ])),
     const SizedBox(height:8),Text(str(book['book_name']),maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(color:ink,fontWeight:FontWeight.w700,fontSize:14)),
     Text(str(book['author_name']),maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:muted,fontSize:11)),
     Row(children:[Expanded(child:Text(studioCategoryOf(book),maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:muted,fontSize:10))),IconButton(visualDensity:VisualDensity.compact,tooltip:'فتح الكتاب',onPressed:()=>openBook(book),icon:Icon(Icons.arrow_back,size:17,color:accent))]),
   ])))));
 }
}
).firstMatch(arabicDigits(q));
   final exactId=idMatch==null?null:int.tryParse(idMatch.group(1)!);
   final ordered=order==3?books:_orders.putIfAbsent(order,(){
     final rows=List<Map<String,Object?>>.of(books);
     if(order==1)rows.sort((a,b)=>str(a['author_name']).compareTo(str(b['author_name'])));
     if(order==2)rows.sort((a,b)=>(int.tryParse(str(a['death_number']))??999999).compareTo(int.tryParse(str(b['death_number']))??999999));
     return rows;
   });
   final rows=ordered.where((b){
     if((favoritesOnly&&!favorites.contains(b['book_id']))||!inCategory(b,category)||(categories.isNotEmpty&&!categories.contains(b['book_category']))||(localOnly&&!isLocal(b)))return false;
     if(idMatch!=null)return exactId!=null&&b['book_id']==exactId;
     final label=_normalized[b]??'';
     return match=='words'?tokens.every((token)=>label.contains(token)):label.contains(q);
   }).toList();
   if(order==3){
     final rank={for(var i=0;i<recent.length;i++)recent[i]:i};
     final original={for(var i=0;i<rows.length;i++)rows[i]:i};
     rows.sort((a,b){final compare=(rank[a['book_id']]??recent.length).compareTo(rank[b['book_id']]??recent.length);return compare!=0?compare:original[a]!.compareTo(original[b]!);});
   }
   _lastKey=key;_last=List<Map<String,Object?>>.unmodifiable(rows);lastMs=timer.elapsedMilliseconds;
   return _last;
 }
}
Map<String,Object?>? studioGallerySelection(List<Map<String,Object?>> rows,int? id){
 return studioFirst(rows.where((b)=>b['book_id']==id))??studioFirst(rows);
}
IconData studioScienceIcon(String group)=>switch(group){
 'القرآن وعلومه'=>Icons.menu_book_rounded,
 'الحديث والسنة'=>Icons.hub_outlined,
 'الفقه وأصوله'=>Icons.balance_outlined,
 'العقيدة والفكر'=>Icons.lightbulb_outline,
 'التاريخ والتراجم'=>Icons.history_edu_outlined,
 'اللغة والأدب'=>Icons.translate,
 _=>Icons.auto_stories_outlined,
};
extension LibraryAtlas on _LibraryScreenState{
 void _browseAtlas(Set<int> ids){
   browseCollection(null);
   refreshState(()=>studioCategoryFilter.addAll(ids));
 }
 Future<void> showLibraryAtlas()async{
   String filter='';
   final chosen=await showDialog<Set<int>>(context:studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
     final groups=studioAtlasGroups(studioOptions,filter);
     final showLectures=norm('المحاضرات المفرغة والدروس').contains(norm(filter.trim()));
     return Dialog.fullscreen(child:Scaffold(backgroundColor:canvas,appBar:AppBar(title:const Text('أطلس العلوم والأقسام'),leading:IconButton(tooltip:'إغلاق الأطلس',onPressed:()=>Navigator.pop(dialog),icon:const Icon(Icons.close))),body:Padding(padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       Text('كل الأقسام الأصلية، في خريطة واحدة',style:TextStyle(color:ink,fontFamily:'Traditional Arabic',fontSize:34,fontWeight:FontWeight.bold)),
       Text('${studioNumber(categories.length)} قسمًا في الفهرس · ${studioNumber(books.length)} سجل كتاب',style:TextStyle(color:muted)),
       const SizedBox(height:14),
       TextField(autofocus:true,decoration:const InputDecoration(hintText:'ابحث عن قسم أو علم...',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>filter=v)),
       const SizedBox(height:10),
       Expanded(child:ListView(padding:const EdgeInsets.only(bottom:12),children:[
         if(showLectures)ListTile(tileColor:active,leading:Icon(Icons.record_voice_over_outlined,color:accent),title:const Text('المحاضرات المفرغة والدروس'),subtitle:Text('${studioNumber(lectureCount)} سجلًا بحسب نوع الكتاب؛ قد تتداخل مع الأقسام'),trailing:const Icon(Icons.chevron_left),onTap:()=>Navigator.pop(dialog,{-6})),
         for(final entry in groups.entries)Padding(padding:const EdgeInsets.only(top:12),child:Container(decoration:BoxDecoration(color:surface,border:Border.all(color:line),borderRadius:BorderRadius.circular(12)),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
           ListTile(leading:Icon(studioScienceIcon(entry.key),color:accent,size:25),title:Text(entry.key,style:const TextStyle(fontWeight:FontWeight.bold)),subtitle:Text('${entry.value.length} قسمًا ظاهرًا · ${studioNumber(entry.value.fold<int>(0,(a,b)=>a+b.count))} سجلًا'),trailing:TextButton(onPressed:()=>Navigator.pop(dialog,entry.value.map((o)=>o.id).toSet()),child:const Text('عرض المجموعة الظاهرة'))),
           Divider(height:1,color:line),
           for(final option in entry.value)ListTile(dense:true,contentPadding:const EdgeInsetsDirectional.only(start:28,end:16),title:Text(option.label),trailing:Text(studioNumber(option.count),style:TextStyle(color:muted)),onTap:()=>Navigator.pop(dialog,{option.id})),
         ]))),
         if(groups.isEmpty&&!showLectures)const Padding(padding:EdgeInsets.all(24),child:Center(child:Text('لا توجد أقسام مطابقة'))),
       ])),
       Align(alignment:AlignmentDirectional.centerStart,child:TextButton.icon(onPressed:()=>Navigator.pop(dialog,<int>{}),icon:const Icon(Icons.library_books_outlined),label:const Text('جميع الكتب'))),
     ]))));
   })));
   if(chosen==null||!mounted)return;
   if(chosen.length==1&&chosen.contains(-6)){browseCollection(_LibraryScreenState.lecturesId);return;}
   if(chosen.length==1){browseCollection(chosen.single);return;}
   _browseAtlas(chosen);
 }
 Widget studioNewHome(){
   final rec=recent.where(byId.containsKey).map((id)=>byId[id]!).toList();
   final featured=studioFirst(rec),favoritesList=favorites.where(byId.containsKey).take(12).map((id)=>byId[id]!).toList();
   final display=rec.isEmpty?books.where((b)=>coverIds.contains(b['book_id'])).take(8).toList():rec.take(8).toList();
   final groups=groupStudioCategories(studioOptions);
   return SingleChildScrollView(padding:const EdgeInsets.fromLTRB(22,20,22,32),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Container(decoration:BoxDecoration(color:night?const Color(0xff202f2c):const Color(0xff213e36),borderRadius:BorderRadius.circular(18)),padding:const EdgeInsets.all(22),child:LayoutBuilder(builder:(ctx,box){
       final heading=Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
         const Text('مكتبة التراث العلمي',style:TextStyle(color:Color(0xffd8c49a),fontSize:13,letterSpacing:0.6)),
         const SizedBox(height:8),
         Text('اقرأ. ابحث. دوّن.',style:TextStyle(color:Colors.white,fontFamily:'Traditional Arabic',fontSize:box.maxWidth<520?34:49,height:1.15,fontWeight:FontWeight.bold)),
         const SizedBox(height:8),const Text('مساحة للعلم، من الكتاب الأول إلى بحثك الأخير.',style:TextStyle(color:Color(0xffd0e1d7),fontSize:14)),
         const SizedBox(height:18),
         TextField(controller:searchController,style:const TextStyle(color:Color(0xff213e36)),cursorColor:const Color(0xff35654e),textInputAction:TextInputAction.search,decoration:InputDecoration(filled:true,fillColor:Colors.white,hintText:'ابحث باسم كتاب أو مؤلف',hintStyle:const TextStyle(color:Color(0xff5c6d62)),prefixIcon:const Icon(Icons.search,color:Color(0xff35654e)),suffixIcon:IconButton(tooltip:'بحث في الفهرس',onPressed:(){query=searchController.text;browse(null);},icon:const Icon(Icons.arrow_back,color:Color(0xff35654e)))),onChanged:(v)=>query=v,onSubmitted:(v){query=v;browse(null);}),
         const SizedBox(height:12),Wrap(spacing:8,runSpacing:8,children:[
           FilledButton.icon(style:FilledButton.styleFrom(backgroundColor:const Color(0xffe5d6b6),foregroundColor:const Color(0xff213e36)),onPressed:()=>textSearch(),icon:const Icon(Icons.manage_search,size:18),label:const Text('البحث في النصوص')),
           OutlinedButton.icon(style:OutlinedButton.styleFrom(foregroundColor:Colors.white,side:const BorderSide(color:Color(0xff6e8c7d))),onPressed:showLibraryAtlas,icon:const Icon(Icons.account_tree_outlined,size:18),label:const Text('أطلس العلوم')),
         ]),
       ]);
       final stats=Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
         const Text('المكتبة في أرقام',style:TextStyle(color:Color(0xffd8c49a),fontSize:12)),
         for(final pair in [(books.length,'سجل كتاب'),(categories.length,'قسمًا علميًا'),(coverIds.length,'غلافًا أصليًا')])Padding(padding:const EdgeInsets.only(top:10),child:Row(children:[Text(studioNumber(pair.$1),style:const TextStyle(color:Colors.white,fontSize:24,fontWeight:FontWeight.w700)),const SizedBox(width:8),Expanded(child:Text(pair.$2,style:const TextStyle(color:Color(0xffd0e1d7),fontSize:12)))])),
       ]);
       return box.maxWidth>=700?Row(children:[Expanded(child:heading),const SizedBox(width:30),Container(width:1,height:156,color:const Color(0xff547468)),const SizedBox(width:24),SizedBox(width:180,child:stats)]):heading;
     })),
     const SizedBox(height:20),
     studioSection('مساحة القراءة',link:'سجل المواضع',action:showReadingTrail),
     const SizedBox(height:8),
     Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(color:surface,border:Border.all(color:line),borderRadius:BorderRadius.circular(12)),child:Row(children:[
       if(featured!=null)SizedBox(width:64,height:88,child:coverArt(featured))else Container(width:64,height:88,decoration:BoxDecoration(color:active,borderRadius:BorderRadius.circular(8)),child:Icon(Icons.auto_stories_outlined,color:accent,size:28)),
       const SizedBox(width:14),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
         Text(featured==null?'ابدأ قراءة كتاب':'آخر كتاب مفتوح',style:TextStyle(color:accent,fontSize:11,fontWeight:FontWeight.w700)),
         Text(featured==null?'استكشف تراث المكتبة':str(featured['book_name']),maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(color:ink,fontSize:20,fontWeight:FontWeight.bold)),
         if(featured!=null)Text(str(featured['author_name']),maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:muted,fontSize:12)),
         const SizedBox(height:6),TextButton.icon(onPressed:featured==null?()=>browseCollection(null):()=>openBook(featured),icon:const Icon(Icons.arrow_back,size:17),label:Text(featured==null?'تصفح الكتب':'متابعة القراءة')),
       ])),
     ])),
     const SizedBox(height:20),
     studioSection('أبواب المعرفة',link:'كل الأقسام',action:showLibraryAtlas),const SizedBox(height:8),
     LayoutBuilder(builder:(ctx,box){
       final columns=box.maxWidth>=1050?4:box.maxWidth>=680?3:box.maxWidth>=390?2:1;
       final width=(box.maxWidth-(columns-1)*10)/columns;
       return Wrap(spacing:10,runSpacing:10,children:[
         for(final group in groups.entries)SizedBox(width:width,child:_sciencePortal(group.key,group.value)),
         SizedBox(width:width,child:Material(color:surface,borderRadius:BorderRadius.circular(12),child:InkWell(onTap:()=>browseCollection(_LibraryScreenState.lecturesId),borderRadius:BorderRadius.circular(12),child:Container(padding:const EdgeInsets.all(14),decoration:BoxDecoration(border:Border.all(color:line),borderRadius:BorderRadius.circular(12)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
           Icon(Icons.record_voice_over_outlined,color:accent,size:28),const SizedBox(height:10),Text('المحاضرات المفرغة',maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:ink,fontWeight:FontWeight.bold)),Text('${studioNumber(lectureCount)} درسًا ومحاضرة',style:TextStyle(color:muted,fontSize:11)),const SizedBox(height:8),Icon(Icons.arrow_back,color:accent,size:17),
         ]))))),
       ]);
     }),
     const SizedBox(height:20),studioSection(rec.isEmpty?'من رفوف المكتبة':'الكتب الأخيرة',link:'عرض الرفوف',action:showVisualLibrary),const SizedBox(height:9),
     if(display.isNotEmpty)SizedBox(height:224,child:ListView.separated(scrollDirection:Axis.horizontal,itemCount:display.length,separatorBuilder:(_,__)=>const SizedBox(width:12),itemBuilder:(_,i)=>studioShelfBook(display[i]))),
     if(favoritesList.isNotEmpty)...[
       const SizedBox(height:20),studioSection('المفضلة',link:'عرض الكل',action:(){browseCollection(null);refreshState(()=>favoritesOnly=true);}),const SizedBox(height:8),
       SizedBox(height:224,child:ListView.separated(scrollDirection:Axis.horizontal,itemCount:favoritesList.length,separatorBuilder:(_,__)=>const SizedBox(width:12),itemBuilder:(_,i)=>studioShelfBook(favoritesList[i]))),
     ],
     const SizedBox(height:20),studioSection('أدوات العمل العلمي'),const SizedBox(height:8),
     LayoutBuilder(builder:(ctx,box){
       final columns=box.maxWidth>=670?2:1,width=(box.maxWidth-(columns-1)*10)/columns;
       return Wrap(spacing:10,runSpacing:10,children:[
         for(final item in [(title:'مركز الباحث',detail:'الفوائد والمشروعات والمسودات',icon:Icons.edit_note,run:showResearchCenter),(title:'دليل المؤلفين',detail:'تصفح كتب المؤلف',icon:Icons.people_outline,run:showAuthorIndex),(title:'مقارنة المصادر',detail:'عرض الاختلافات بين النصوص',icon:Icons.compare_arrows,run:showComparison),(title:'الكتب المصورة',detail:'النسخ المحلية المصورة',icon:Icons.picture_as_pdf_outlined,run:showScanLibrary),(title:'القرآن والتفسير',detail:'البوابة العلمية وفهرس الآيات',icon:Icons.menu_book_outlined,run:()=>showScienceHub('quran')),(title:'الحديث والسنة',detail:'البوابة العلمية وفهرس الأسانيد',icon:Icons.hub_outlined,run:()=>showScienceHub('hadith'))])SizedBox(width:width,child:studioTile(item.title,item.detail,item.icon,item.run)),
       ]);
     }),
     if(profileError.isNotEmpty)Text(profileError,style:TextStyle(color:muted)),
   ]));
 }
 Widget _sciencePortal(String group,List<StudioCategory> options){
   final count=options.fold<int>(0,(a,b)=>a+b.count);
   return Material(color:surface,borderRadius:BorderRadius.circular(12),child:InkWell(borderRadius:BorderRadius.circular(12),onTap:()=>_browseAtlas(options.map((o)=>o.id).toSet()),child:Container(padding:const EdgeInsets.all(14),decoration:BoxDecoration(border:Border.all(color:line),borderRadius:BorderRadius.circular(12)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
     Icon(studioScienceIcon(group),color:accent,size:28),const SizedBox(height:10),Text(group,maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:ink,fontWeight:FontWeight.bold)),
     Text('${options.length} قسم · ${studioNumber(count)} سجل',maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:muted,fontSize:11)),const SizedBox(height:8),Icon(Icons.arrow_back,color:accent,size:17),
   ]))));
 }
 Widget studioGallery(List<Map<String,Object?>> rows){
   final chosen=studioGallerySelection(rows,studioPreviewId);
   final scope=studioCategoryFilter.isNotEmpty?'${studioCategoryFilter.length} أقسام مختارة':categoryName;
   return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Padding(padding:const EdgeInsets.fromLTRB(18,14,18,10),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       Text(scope,style:TextStyle(color:ink,fontFamily:'Traditional Arabic',fontSize:32,fontWeight:FontWeight.bold)),
       Text('${studioNumber(rows.length)} سجلًا في نطاق العرض',style:TextStyle(color:muted,fontSize:12)),
       const SizedBox(height:10),
       TextField(controller:searchController,decoration:InputDecoration(hintText:'اسم الكتاب أو المؤلف...',prefixIcon:const Icon(Icons.search),suffixIcon:query.isEmpty?null:IconButton(tooltip:'مسح البحث',onPressed:(){searchController.clear();refreshState(()=>query='');},icon:const Icon(Icons.close))),onChanged:(v)=>refreshState(()=>query=v)),
       const SizedBox(height:8),
       Wrap(spacing:6,runSpacing:6,crossAxisAlignment:WrapCrossAlignment.center,children:[
         OutlinedButton.icon(onPressed:showLibraryAtlas,icon:const Icon(Icons.account_tree_outlined,size:17),label:const Text('الأقسام')),
         StudioCategoryMenu(label:'تحديد أقسام',options:studioOptions,initial:studioCategoryFilter.isNotEmpty?studioCategoryFilter:studioOptions.any((o)=>o.id==category)?{category!}:{},onApply:(v)=>refreshState((){category=null;studioCategoryFilter..clear()..addAll(v);studioPreviewId=null;})),
         FilterChip(label:const Text('المفضلة'),selected:favoritesOnly,onSelected:(v)=>refreshState(()=>favoritesOnly=v)),
         FilterChip(label:const Text('محلي بحسب الفهرس'),selected:localOnly,onSelected:(v)=>refreshState(()=>localOnly=v)),
         PopupMenuButton<int>(tooltip:'ترتيب الكتب',initialValue:order,onSelected:(v)=>refreshState(()=>order=v),itemBuilder:(_)=>const [PopupMenuItem(value:0,child:Text('اسم الكتاب')),PopupMenuItem(value:1,child:Text('المؤلف')),PopupMenuItem(value:2,child:Text('تاريخ الوفاة'))],icon:const Icon(Icons.sort)),
         SegmentedButton<String>(segments:const [ButtonSegment(value:'gallery',icon:Icon(Icons.grid_view),label:Text('أغلفة')),ButtonSegment(value:'list',icon:Icon(Icons.view_list_outlined),label:Text('قائمة')),ButtonSegment(value:'classic',icon:Icon(Icons.vertical_split_outlined),label:Text('تقليدي'))],selected:{studioBrowseLayout},showSelectedIcon:false,onSelectionChanged:(v)=>refreshState(()=>studioBrowseLayout=v.first)),
         IconButton(tooltip:'لوحة بيانات الكتاب',onPressed:()=>refreshState(()=>studioBrowseInspector=!studioBrowseInspector),isSelected:studioBrowseInspector,icon:const Icon(Icons.info_outline)),
         IconButton(tooltip:'مسح الفلاتر',onPressed:()=>browseCollection(null),icon:const Icon(Icons.filter_alt_off_outlined)),
       ]),
       if(legacyGroup(category)!=null)Text(legacyGroup(category)!.description,style:TextStyle(color:muted,fontSize:11)),
     ])),
     Divider(height:1,color:line),
     Expanded(child:LayoutBuilder(builder:(ctx,box){
       final inspector=studioBrowseInspector&&box.maxWidth>=940;
       final body=rows.isEmpty?Center(child:Text('لا توجد كتب مطابقة',style:TextStyle(color:muted))):LayoutBuilder(builder:(ctx,space){
         if(studioBrowseLayout=='list')return ListView.separated(key:const PageStorageKey('gallery-list'),padding:const EdgeInsets.all(12),itemCount:rows.length,separatorBuilder:(_,__)=>Divider(height:1,color:line),itemBuilder:(_,i){
           final b=rows[i],id=b['book_id'] as int;
           return ListTile(selected:inspector&&chosen?['book_id']==id,leading:SizedBox(width:33,height:47,child:coverArt(b,compact:true)),title:Text(str(b['book_name']),maxLines:2,overflow:TextOverflow.ellipsis),subtitle:Text('${str(b['author_name'])} · ${studioCategoryOf(b)}',maxLines:1,overflow:TextOverflow.ellipsis),trailing:IconButton(tooltip:'فتح الكتاب',onPressed:()=>openBook(b),icon:const Icon(Icons.arrow_back)),onTap:(){if(inspector){refreshState(()=>studioPreviewId=id);}else{openBook(b);}});
         });
         final columns=studioGalleryColumns(space.maxWidth-24);
         return GridView.builder(key:const PageStorageKey('gallery-grid'),padding:const EdgeInsets.all(12),gridDelegate:SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:columns,mainAxisSpacing:12,crossAxisSpacing:12,mainAxisExtent:250),itemCount:rows.length,itemBuilder:(_,i)=>_galleryBook(rows[i],inspector,chosen?['book_id']));
       });
       if(!inspector)return body;
       return Row(crossAxisAlignment:CrossAxisAlignment.stretch,children:[Expanded(child:body),VerticalDivider(width:1,color:line),SizedBox(width:310,child:studioBookInspector(chosen))]);
     })),
   ]);
 }
 Widget _galleryBook(Map<String,Object?> book,bool inspector,Object? chosen){
   final id=book['book_id'] as int,selected=inspector&&id==chosen;
   return GestureDetector(onSecondaryTapDown:(d)=>studioBookMenu(book,d.globalPosition),child:Material(color:selected?active:surface,borderRadius:BorderRadius.circular(12),child:InkWell(borderRadius:BorderRadius.circular(12),onTap:(){if(inspector){refreshState(()=>studioPreviewId=id);}else{openBook(book);}},onDoubleTap:()=>openBook(book),child:Container(decoration:BoxDecoration(border:Border.all(color:selected?accent:line),borderRadius:BorderRadius.circular(12)),padding:const EdgeInsets.all(10),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Expanded(child:Stack(fit:StackFit.expand,children:[
       Container(decoration:BoxDecoration(color:canvas,borderRadius:BorderRadius.circular(8)),padding:const EdgeInsets.all(9),child:Center(child:SizedBox(width:96,child:coverArt(book)))),
       PositionedDirectional(top:2,end:2,child:Material(color:surface,borderRadius:BorderRadius.circular(8),child:IconButton(tooltip:favorites.contains(id)?'إزالة من المفضلة':'إضافة للمفضلة',onPressed:()=>studioFavorite(book),icon:Icon(favorites.contains(id)?Icons.star:Icons.star_border,size:19,color:accent)))),
     ])),
     const SizedBox(height:8),Text(str(book['book_name']),maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(color:ink,fontWeight:FontWeight.w700,fontSize:14)),
     Text(str(book['author_name']),maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:muted,fontSize:11)),
     Row(children:[Expanded(child:Text(studioCategoryOf(book),maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:muted,fontSize:10))),IconButton(visualDensity:VisualDensity.compact,tooltip:'فتح الكتاب',onPressed:()=>openBook(book),icon:Icon(Icons.arrow_back,size:17,color:accent))]),
   ])))));
 }
}
