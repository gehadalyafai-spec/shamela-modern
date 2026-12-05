part of 'main.dart';

// Scope mapping is based on the actual names in the local master catalog.
// This is textual research, not a verified verse-to-commentary or isnad linkage.
const scienceCategories=<String,List<String>>{
 'quran':['التفسير','علوم القرآن وأصول التفسير','التجويد والقراءات'],
 'hadith':['كتب السنة','شروح الحديث','التخريج والأطراف','العلل والسؤلات الحديثية','علوم الحديث'],
 'language':['كتب اللغة','الغريب والمعاجم','النحو والصرف','البلاغة'],
};
const sciencePresets=<String,Map<String,List<String>>>{
 'quran':{'التفسير فقط':['التفسير'],'علوم القرآن':['علوم القرآن وأصول التفسير'],'القراءات':['التجويد والقراءات']},
 'hadith':{'المتون':['كتب السنة'],'الشروح':['شروح الحديث'],'التخريج':['التخريج والأطراف','العلل والسؤلات الحديثية'],'علوم الحديث':['علوم الحديث']},
 'language':{'المعاجم والغريب':['الغريب والمعاجم'],'اللغة':['كتب اللغة'],'النحو والصرف':['النحو والصرف'],'البلاغة':['البلاغة']},
};
Set<int> sciencePresetIds(String kind,String label,List<Map<String,Object?>> categories){
 final names=sciencePresets[kind]?[label]??const <String>[];
 return {for(final c in categories)if(c['category_id'] is int&&names.contains(c['category_name']))c['category_id'] as int};
}
const scienceNames={'quran':'القرآن والتفسير','hadith':'الحديث وعلومه','language':'اللغة والمعاجم'};
Set<int> scienceCategoryIds(String kind,List<Map<String,Object?>> categories){
 final names=scienceCategories[kind]??const <String>[];
 return {for(final c in categories)if(c['category_id'] is int&&names.contains(c['category_name']))c['category_id'] as int};
}
Set<int> scienceBookIds(List<Map<String,Object?>> books,Set<int> categoryIds){
 return {for(final b in books)if(b['book_id'] is int&&categoryIds.contains(b['book_category']))b['book_id'] as int};
}
String selectionSearchText(String value)=>value.replaceAll(RegExp(r'\s+'),' ').trim();
extension ScienceHub on _LibraryScreenState{
 Future<void> researchSelection()async{
   final quote=selectionSearchText(selectedQuote);
   if(quote.isEmpty){notice('حدد نصًا من الصفحة أولًا، ثم اختر مجال البحث.');return;}
   final kind=await showDialog<String>(context:studioContext,builder:(d)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(title:const Text('البحث عن النص المحدد'),content:Column(mainAxisSize:MainAxisSize.min,children:[
     Text(quote,maxLines:4,overflow:TextOverflow.ellipsis),
     const Divider(),
     for(final e in scienceNames.entries)ListTile(title:Text(e.value),leading:const Icon(Icons.search),onTap:()=>Navigator.pop(d,e.key)),
     ListTile(title:const Text('جميع المكتبة'),leading:const Icon(Icons.library_books_outlined),onTap:()=>Navigator.pop(d,'all')),
   ])),));
   if(!mounted||kind==null)return;
   if(kind=='all'){await textSearch(initialTerm:quote);return;}
   await showScienceHub(kind,initialTerm:quote);
 }
 Future<void> showScienceHub(String kind,{String initialTerm=''})async{
   if(!ready||!scienceNames.containsKey(kind))return;
   final matching=scienceCategoryIds(kind,categories);
   final choices=Set<int>.of(matching);
   final sources=books.where((b)=>matching.contains(b['book_category'])).toList();
   final counts=<int,int>{};
   for(final b in sources){final id=b['book_category'] as int;counts[id]=(counts[id]??0)+1;}
   String term=initialTerm,filter='',mode='phrase';
   bool favoritesFilter=false;
   final result=await showDialog<({String term,String mode,Set<int> ids,Map<String,Object?>? book})>(context:studioContext,builder:(d)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
     final ids=scienceBookIds(sources,choices);
     if(favoritesFilter)ids.retainAll(favorites);
     final visible=sources.where((b)=>ids.contains(b['book_id'])&&commandScore(str(b['book_name']),str(b['author_name']),filter)>0).toList();
     void search(){
       if(term.trim().isEmpty||ids.isEmpty)return;
       Navigator.pop(d,(term:term.trim(),mode:mode,ids:Set<int>.of(ids),book:null));
     }
     final scienceColor=kind=='quran'?const Color(0xff326b54):kind=='hadith'?const Color(0xff967543):const Color(0xff4d7191);
     final scienceIcon=kind=='quran'?Icons.menu_book_rounded:kind=='hadith'?Icons.hub_outlined:Icons.translate;
     return Dialog.fullscreen(child:Scaffold(backgroundColor:surface,appBar:AppBar(title:Text(scienceNames[kind]!,style:const TextStyle(fontWeight:FontWeight.w700)),leading:IconButton(tooltip:'إغلاق البوابة',onPressed:()=>Navigator.pop(d),icon:const Icon(Icons.close))),body:Padding(padding:const EdgeInsets.fromLTRB(22,12,22,18),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       Container(padding:const EdgeInsets.all(17),decoration:BoxDecoration(color:scienceColor.withAlpha(night?42:22),borderRadius:BorderRadius.circular(12),border:Border.all(color:scienceColor.withAlpha(80))),child:Row(children:[
         Container(width:58,height:58,decoration:BoxDecoration(color:scienceColor,borderRadius:BorderRadius.circular(12)),child:Icon(scienceIcon,color:Colors.white,size:30)),const SizedBox(width:14),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(scienceNames[kind]!,style:TextStyle(color:ink,fontFamily:'Traditional Arabic',fontWeight:FontWeight.bold,fontSize:30)),Text('${studioNumber(sources.length)} سجل مصدر · ${matching.length} أقسام علمية',style:TextStyle(color:muted,fontSize:12))])),
       ])),const SizedBox(height:10),
       Text(kind=='quran'?'ابحث بجزء من الآية أو بعبارة في كتب التفسير وعلوم القرآن. النتائج نصية ولا تثبت أنها تفسير للآية نفسها.':kind=='hadith'?'ابحث بلفظ الحديث أو بجزء منه في كتب السنة والشروح والتخريج. النتائج ليست حكمًا على صحة الحديث أو تخريجًا آليًا.':'ابحث بكلمة أو عبارة في المعاجم وكتب اللغة. البحث لفظي وليس تحليلًا صرفيًا أو استخراجًا للجذور.'),
       const SizedBox(height:12),
       TextFormField(initialValue:term,autofocus:true,maxLines:2,decoration:const InputDecoration(labelText:'النص أو العبارة المطلوبة',border:OutlineInputBorder(),prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>term=v),onFieldSubmitted:(_)=>search()),
       Wrap(spacing:12,runSpacing:6,crossAxisAlignment:WrapCrossAlignment.center,children:[
         SegmentedButton<String>(segments:const [ButtonSegment(value:'phrase',label:Text('عبارة مرتبة')),ButtonSegment(value:'all',label:Text('كل الكلمات')),ButtonSegment(value:'any',label:Text('أي كلمة'))],selected:{mode},showSelectedIcon:false,onSelectionChanged:(v)=>change(()=>mode=v.first)),
         StudioCategoryMenu(label:'${choices.length} أقسام محددة',options:studioOptions.where((o)=>matching.contains(o.id)).toList(),initial:choices,onApply:(v){if(ctx.mounted)change((){choices..clear()..addAll(v);});}),
         for(final preset in sciencePresets[kind]!.keys)ActionChip(label:Text(preset),onPressed:()=>change((){choices..clear()..addAll(sciencePresetIds(kind,preset,categories));})),
         OutlinedButton.icon(onPressed:()=>showParallelSources(kind,parent:ctx,initialTerm:term),icon:const Icon(Icons.compare_arrows),label:const Text('مقابلة مصادر')),
         OutlinedButton.icon(onPressed:()=>showSourceLinks(parent:ctx,initialTopic:term),icon:const Icon(Icons.fact_check_outlined),label:const Text('المراجع المستوردة')),
         if(kind=='language')OutlinedButton.icon(onPressed:()=>showLexiconWorkspace(parent:ctx),icon:const Icon(Icons.translate),label:const Text('الجذور والصيغ')),
         if(kind=='quran')OutlinedButton(onPressed:()=>showVerseIndex(parent:ctx),child:const Text('فهرس الآيات الأصلي')),
         if(kind=='hadith')OutlinedButton(onPressed:()=>showIsnadIndex(parent:ctx),child:const Text('فهرس الأسانيد الأصلي')),
         if(kind=='hadith')OutlinedButton.icon(onPressed:()=>showNarratorTree(parent:ctx),icon:const Icon(Icons.account_tree_outlined),label:const Text('شجرة الأسانيد المستوردة')),
         FilterChip(label:const Text('المفضلة فقط'),selected:favoritesFilter,onSelected:(v)=>change(()=>favoritesFilter=v)),
         Text('نطاق البحث: ${ids.length} كتابًا'),
         FilledButton.icon(onPressed:term.trim().isEmpty||ids.isEmpty?null:search,icon:const Icon(Icons.search),label:const Text('فتح البحث المتخصص')),
       ]),
       const Divider(),
       Expanded(child:LayoutBuilder(builder:(ctx,bounds)=>Row(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
         if(bounds.maxWidth>=780)...[SizedBox(width:250,child:Container(decoration:BoxDecoration(color:canvas,border:Border.all(color:line),borderRadius:BorderRadius.circular(10)),child:ListView(children:[
           const Padding(padding:EdgeInsets.all(8),child:Text('اختيار الأقسام',style:TextStyle(fontWeight:FontWeight.bold))),
           for(final c in categories.where((c)=>matching.contains(c['category_id'])))CheckboxListTile(dense:true,title:Text(str(c['category_name'])),subtitle:Text('${counts[c['category_id']]??0} سجل'),value:choices.contains(c['category_id']),onChanged:(v)=>change((){final id=c['category_id'] as int;if(v==true){choices.add(id);}else{choices.remove(id);}})),
           TextButton(onPressed:()=>change(()=>choices.addAll(matching)),child:const Text('تحديد جميع الأقسام')),
           TextButton(onPressed:()=>change(()=>choices.clear()),child:const Text('إلغاء تحديد الأقسام')),
           if(matching.isEmpty)const Text('لم توجد أقسام مطابقة بأسمائها في الفهرس الحالي.'),
         ]))),
         const SizedBox(width:12)],
         Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
           TextField(decoration:const InputDecoration(hintText:'تصفية قائمة الكتب فقط (لا تغير نطاق البحث)',prefixIcon:Icon(Icons.filter_list)),onChanged:(v)=>change(()=>filter=v)),
           Padding(padding:const EdgeInsets.all(8),child:Text('${visible.length} سجل معروض')),
           Expanded(child:visible.isEmpty?const Center(child:Text('لا توجد كتب مطابقة')):ListView.builder(itemCount:visible.length,itemBuilder:(_,i){
             final b=visible[i];
             return ListTile(leading:SizedBox(width:32,height:43,child:coverArt(b,compact:true)),title:Text(str(b['book_name']),maxLines:2,overflow:TextOverflow.ellipsis),subtitle:Text(str(b['author_name'])),trailing:IconButton(tooltip:'بحث في هذا الكتاب فقط',icon:const Icon(Icons.manage_search),onPressed:term.trim().isEmpty?null:()=>Navigator.pop(d,(term:term.trim(),mode:mode,ids:<int>{b['book_id'] as int},book:null))),onTap:()=>Navigator.pop(d,(term:'',mode:mode,ids:<int>{},book:b)));
           })),
         ])),
       ]))),
     ]))));
   })));
   if(!mounted||result==null)return;
   if(result.book!=null){await openBook(result.book!);return;}
   if(result.ids.isNotEmpty)await textSearch(initialBooks:result.ids,initialTerm:result.term,initialMode:result.mode);
 }
}
