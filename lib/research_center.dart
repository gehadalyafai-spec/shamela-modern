part of 'main.dart';

Set<String> studioResearchMembership(Map<String,dynamic> item){
 final raw=item['projects'];
 return raw is List?raw.whereType<String>().toSet():<String>{};
}
List<Map<String,dynamic>> studioResearchInbox(List<Map<String,dynamic>> quotes,List<Map<String,dynamic>> projects){
 final ids=projects.map((p)=>p['id']).whereType<String>().toSet();
 return quotes.where((q)=>studioResearchMembership(q).intersection(ids).isEmpty).toList();
}
bool studioResearchQuoteUsed(Map<String,dynamic> quote,List<Map<String,dynamic>> blocks){
 return blocks.any((block)=>block['kind']=='quote'&&block['text']==quote['text']&&block['citation']==quote['citation']&&
   (block['book']==null||block['book']==quote['book'])&&(block['pageId']==null||block['pageId']==quote['pageId']));
}
Map<int?,List<Map<String,dynamic>>> studioResearchSources(List<Map<String,dynamic>> quotes){
 final result=<int?,List<Map<String,dynamic>>>{};
 for(final q in quotes){final raw=q['book'];final key=raw is int&&raw>0?raw:null;(result[key]??=[]).add(q);}
 return result;
}
int studioResearchPageCount(List<Map<String,dynamic>> quotes)=>quotes.map((q)=>q['pageId']).whereType<int>().where((id)=>id>0).toSet().length;
typedef StudioResearchInfo=({List<Map<String,dynamic>> items,int used,int blocks,int references,bool valid});
StudioResearchInfo studioResearchProjectInfo(Map<String,dynamic> project,List<Map<String,dynamic>> quotes){
 final items=quotes.where((q)=>studioResearchMembership(q).contains(project['id'])).toList();
 final valid=validDraft(project['draft']),draft=valid?draftBlocks(project):<Map<String,dynamic>>[];
 // Index exact snapshots once, rather than comparing every quote to every block.
 final exact=<String>{},legacy=<String>{};
 for(final b in draft.where((b)=>b['kind']=='quote')){
   final key=jsonEncode([b['text'],b['citation']]);
   if(b['book']==null||b['pageId']==null){legacy.add(key);}
   else{exact.add(jsonEncode([b['text'],b['citation'],b['book'],b['pageId']]));}
 }
 final used=items.where((q){
   if(exact.contains(jsonEncode([q['text'],q['citation'],q['book'],q['pageId']])))return true;
   return legacy.contains(jsonEncode([q['text'],q['citation']]))&&studioResearchQuoteUsed(q,draft);
 }).length;
 return (items:items,used:used,blocks:draft.length,references:manuscriptReferences(draft).length,valid:valid);
}
extension StudioResearchCenter on _LibraryScreenState{
 Future<void> showResearchCenter()async{
   if(!ready)return;
   await showDialog<void>(context:studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:Dialog.fullscreen(child:_StudioResearchCenter(owner:this))));
 }
}
class _StudioResearchCenter extends StatefulWidget{
 const _StudioResearchCenter({required this.owner});
 final _LibraryScreenState owner;
 @override State<_StudioResearchCenter> createState()=>_StudioResearchCenterState();
}
class _StudioResearchCenterState extends State<_StudioResearchCenter>{
 _LibraryScreenState get owner=>widget.owner;
 String _tab='projects',_filter='',_scope='';
 final _search=TextEditingController();
 @override void dispose(){_search.dispose();super.dispose();}
 void _refresh(){if(mounted)setState((){});}
 Future<void> _open(Future<void> Function() action)async{
   final previousTicket=owner.ticket;
   await action();
   if(!mounted)return;
   if(owner.ticket!=previousTicket&&ModalRoute.of(context)?.isCurrent==true){Navigator.pop(context);return;}
   if(_scope.isNotEmpty&&!owner.projects.any((p)=>p['id']==_scope))_scope='';
   _refresh();
 }
 void _switch(String tab){setState((){_tab=tab;_filter='';_search.clear();});}
 Future<void> _create()async{
   final p=await owner.editProject(context);
   if(p==null||!mounted||!owner.mounted)return;
   owner.setting(()=>owner.projects.add(p));
   _switch('projects');
 }
 void _source(Map<String,dynamic> item){
   final book=owner.byId[item['book']],page=item['pageId'];
   if(book==null||page is! int)return;
   Navigator.pop(context);unawaited(owner.openBook(book,targetPage:page));
 }
 Future<void> _copy(Map<String,dynamic> item)async{
   await Clipboard.setData(ClipboardData(text:'${str(item['text'])}\n\n${str(item['citation'])}'));
   if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('نُسخت الفائدة مع مصدرها')));
 }
 Widget _metric(String label,int value,IconData icon,String tab){
   return Material(color:owner.surface,borderRadius:BorderRadius.circular(10),child:InkWell(borderRadius:BorderRadius.circular(10),onTap:()=>_switch(tab),child:Container(width:168,padding:const EdgeInsets.all(14),decoration:BoxDecoration(border:Border.all(color:owner.line),borderRadius:BorderRadius.circular(10)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
     Icon(icon,color:owner.accent,size:22),const SizedBox(height:8),Text('$value',style:TextStyle(color:owner.ink,fontSize:27,fontWeight:FontWeight.w700)),Text(label,style:TextStyle(color:owner.muted,fontSize:12)),
   ]))));
 }
 Widget _projectCard(Map<String,dynamic> project){
   final info=studioResearchProjectInfo(project,owner.saved);
   final id=str(project['id']);
   return Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(color:owner.surface,border:Border.all(color:owner.line),borderRadius:BorderRadius.circular(12)),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Row(children:[Icon(Icons.folder_outlined,color:owner.accent),const SizedBox(width:8),Expanded(child:Text(str(project['name']),style:TextStyle(color:owner.ink,fontSize:20,fontWeight:FontWeight.w700)))]),
     if(str(project['description']).isNotEmpty)Padding(padding:const EdgeInsets.only(top:8),child:Text(str(project['description']),maxLines:3,overflow:TextOverflow.ellipsis,style:TextStyle(color:owner.muted))),
     const SizedBox(height:12),
     Wrap(spacing:14,runSpacing:6,children:[
       Text('${info.items.length} فائدة'),Text('${info.blocks} مقطعًا'),Text('${info.references} مرجعًا'),
     ]),
     if(!info.valid)Text('بنية المسودة غير صالحة؛ يلزم فحصها.',style:TextStyle(color:Theme.of(context).colorScheme.error)),
     if(info.valid&&info.items.isNotEmpty)...[
       const SizedBox(height:12),LinearProgressIndicator(value:info.used/info.items.length,minHeight:5,borderRadius:BorderRadius.circular(4),color:owner.accent,backgroundColor:owner.line),
       const SizedBox(height:5),Text('${info.used} من ${info.items.length} فائدة لها نسخة مطابقة في المسودة المحفوظة (ليس نسبة إنجاز البحث)',style:TextStyle(color:owner.muted,fontSize:12)),
     ],
     const SizedBox(height:10),
     Wrap(spacing:8,runSpacing:6,children:[
       FilledButton.tonalIcon(onPressed:()=>_open(()=>owner.showProjects(initialProjectId:id)),icon:const Icon(Icons.folder_open,size:17),label:const Text('ملف المشروع')),
       OutlinedButton.icon(onPressed:info.valid?()=>_open(()=>owner.openManuscript(project,parent:context)):null,icon:const Icon(Icons.edit_document,size:17),label:const Text('المسودة')),
       TextButton.icon(onPressed:(){setState((){_scope=id;_tab='sources';_filter='';_search.clear();});},icon:const Icon(Icons.library_books_outlined,size:17),label:const Text('المصادر')),
       OutlinedButton.icon(onPressed:()=>_open(()=>owner.editProjectSources(id)),icon:const Icon(Icons.collections_bookmark_outlined,size:17),label:Text('نطاق المصادر (${studioProjectBooks(project['sourceBooks'],owner.byId.keys.toSet()).length})')),
       TextButton.icon(onPressed:studioProjectBooks(project['sourceBooks'],owner.byId.keys.toSet()).isEmpty?null:()=>_open(()=>owner.searchProjectSources(id)),icon:const Icon(Icons.search,size:17),label:const Text('بحث في النطاق')),
     ]),
   ]));
 }
 Widget _quote(Map<String,dynamic> item,{bool assign=true}){
   final book=owner.byId[item['book']];
   final available=book!=null&&item['pageId'] is int;
   return Container(padding:const EdgeInsets.all(14),decoration:BoxDecoration(color:owner.surface,border:Border.all(color:owner.line),borderRadius:BorderRadius.circular(9)),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Text(str(item['title']).isEmpty?'فائدة بلا عنوان':str(item['title']),style:TextStyle(color:owner.ink,fontWeight:FontWeight.w700,fontSize:17)),
     Text(str(item['citation']),maxLines:3,overflow:TextOverflow.ellipsis,style:TextStyle(color:owner.accent,fontSize:12)),
     const SizedBox(height:8),Text(str(item['text']),maxLines:4,overflow:TextOverflow.ellipsis,style:TextStyle(color:owner.ink,fontFamily:owner.readerFont,fontFamilyFallback:studioArabicFallbacks,fontSize:19,height:1.5)),
     if(str(item['note']).isNotEmpty)Text(str(item['note']),maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(color:owner.muted)),
     Wrap(spacing:6,runSpacing:4,children:[
       if(assign)FilledButton.tonalIcon(onPressed:()=>_open(()=>owner.assignProject(item,context)),icon:const Icon(Icons.playlist_add,size:17),label:const Text('إسناد إلى مشروع')),
       TextButton.icon(onPressed:()=>_open(()=>owner.editSaved(item,context)),icon:const Icon(Icons.edit_outlined,size:16),label:const Text('تفاصيل')),
       TextButton.icon(onPressed:available?()=>_source(item):null,icon:const Icon(Icons.menu_book_outlined,size:16),label:const Text('فتح المصدر')),
       TextButton.icon(onPressed:()=>_copy(item),icon:const Icon(Icons.copy,size:16),label:const Text('نسخ')),
     ]),
   ]));
 }
 Widget _sourceCard(int? id,List<Map<String,dynamic>> items){
   final book=owner.byId[id];
   final name=book==null?(id==null?'مصدر بلا معرف صالح':'كتاب غير موجود في الفهرس ($id)'):str(book['book_name']);
   return Material(color:owner.surface,borderRadius:BorderRadius.circular(10),child:ExpansionTile(key:ValueKey('source-$_scope-$id'),leading:Icon(Icons.menu_book_outlined,color:owner.accent),title:Text(name),subtitle:Text('${str(book?['author_name'])} · ${items.length} فائدة · ${studioResearchPageCount(items)} موضعًا مميزًا'),children:[
     for(final item in items)Padding(padding:const EdgeInsets.fromLTRB(12,0,12,10),child:_quote(item,assign:false)),
   ]));
 }
 @override Widget build(BuildContext context){
   final all=owner.saved,projects=owner.projects,inbox=studioResearchInbox(all,projects);
   final q=norm(_filter.trim());
   final scoped=all.where((item)=>_scope.isEmpty||studioResearchMembership(item).contains(_scope)).toList();
   final sources=studioResearchSources(scoped);
   final sourceEntries=sources.entries.where((entry){
     final b=owner.byId[entry.key];
     return q.isEmpty||norm('${str(b?['book_name'])} ${str(b?['author_name'])} ${entry.key??''}').contains(q)||entry.value.any((item)=>studioSavedMatch(item,_filter,''));
   }).toList()..sort((a,b)=>b.value.length.compareTo(a.value.length));
   final projectRows=projects.where((p)=>norm('${str(p['name'])} ${str(p['description'])}').contains(q)).toList();
   final inboxRows=inbox.where((item)=>studioSavedMatch(item,_filter,'')).toList();
   return Scaffold(backgroundColor:owner.canvas,appBar:AppBar(title:const Text('مركز الباحث العلمي'),leading:IconButton(tooltip:'إغلاق المركز',onPressed:()=>Navigator.pop(context),icon:const Icon(Icons.close)),actions:[
     IconButton(tooltip:'الباحث الذكي Shamela Studio AI',onPressed:()=>_open(()=>owner.showStudioAI(parent:context)),icon:const Icon(Icons.psychology_outlined)),
     IconButton(tooltip:'لوحة الأدلة متعددة العبارات',onPressed:()=>_open(()=>owner.showEvidenceBoard(parent:context)),icon:const Icon(Icons.fact_check_outlined)),
     IconButton(tooltip:'البحث العلمي',onPressed:()=>_open(()=>owner.textSearch()),icon:const Icon(Icons.search)),
     IconButton(tooltip:'النسخة الاحتياطية',onPressed:()=>_open(owner.backupResearch),icon:const Icon(Icons.backup_outlined)),
   ]),body:SafeArea(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Padding(padding:const EdgeInsets.fromLTRB(16,8,16,10),child:owner.studioBanner('مساحة عمل الباحث','نظّم الفوائد، راجع المصادر، وتابع مسودات مشروعاتك',Icons.dashboard_outlined)),
     SizedBox(height:128,child:ListView(scrollDirection:Axis.horizontal,padding:const EdgeInsets.symmetric(horizontal:16),children:[
       _metric('المشروعات',projects.length,Icons.folder_open,'projects'),const SizedBox(width:8),
       _metric('فوائد تحتاج إلى تنظيم',inbox.length,Icons.inbox_outlined,'inbox'),const SizedBox(width:8),
       _metric('مجموعات مصادر الفوائد',studioResearchSources(all).length,Icons.library_books_outlined,'sources'),
     ])),
     Padding(padding:const EdgeInsets.all(12),child:Wrap(spacing:8,runSpacing:8,crossAxisAlignment:WrapCrossAlignment.center,children:[
       for(final tab in [('projects','المشروعات'),('inbox','صندوق الفوائد'),('sources','دليل المصادر')])ChoiceChip(label:Text(tab.$2),selected:_tab==tab.$1,onSelected:(_)=>_switch(tab.$1)),
       FilledButton.icon(onPressed:_create,icon:const Icon(Icons.add,size:18),label:const Text('مشروع جديد')),
       OutlinedButton.icon(onPressed:()=>_open(owner.showSaved),icon:const Icon(Icons.bookmarks_outlined,size:17),label:const Text('كل المحفوظات')),
       OutlinedButton.icon(onPressed:()=>_open(()=>owner.showProjects()),icon:const Icon(Icons.folder_special_outlined,size:17),label:const Text('إدارة المشروعات')),
       SizedBox(width:230,child:TextField(controller:_search,onChanged:(v)=>setState(()=>_filter=v),decoration:const InputDecoration(isDense:true,hintText:'تصفية المعروض',prefixIcon:Icon(Icons.filter_list,size:18)))),
       if(_tab=='sources')SizedBox(width:230,child:DropdownButton<String>(isExpanded:true,value:projects.any((p)=>p['id']==_scope)?_scope:'',items:[const DropdownMenuItem(value:'',child:Text('كل المصادر')),for(final p in projects)DropdownMenuItem(value:str(p['id']),child:Text(str(p['name']),overflow:TextOverflow.ellipsis))],onChanged:(v){if(v!=null)setState(()=>_scope=v);})),
     ])),
     Divider(height:1,color:owner.line),
     Expanded(child:_tab=='projects'?(projectRows.isEmpty?const Center(child:Text('أنشئ مشروعًا أو غيّر التصفية.')):ListView.separated(padding:const EdgeInsets.all(16),itemCount:projectRows.length,separatorBuilder:(_,__)=>const SizedBox(height:10),itemBuilder:(_,i)=>_projectCard(projectRows[i]))):
       _tab=='inbox'?(inboxRows.isEmpty?const Center(child:Text('لا توجد فوائد غير مسندة ضمن التصفية الحالية.')):ListView.separated(padding:const EdgeInsets.all(16),itemCount:inboxRows.length,separatorBuilder:(_,__)=>const SizedBox(height:10),itemBuilder:(_,i)=>_quote(inboxRows[i]))):
       (sourceEntries.isEmpty?const Center(child:Text('لا توجد مصادر مطابقة.')):ListView.separated(padding:const EdgeInsets.all(16),itemCount:sourceEntries.length,separatorBuilder:(_,__)=>const SizedBox(height:8),itemBuilder:(_,i)=>_sourceCard(sourceEntries[i].key,sourceEntries[i].value)))),
     Padding(padding:const EdgeInsets.all(10),child:Text('المؤشرات من المحفوظات والمسودات المحلية؛ لا تقيس اكتمال البحث أو صحة النص علميًا.',textAlign:TextAlign.center,style:TextStyle(color:owner.muted,fontSize:12))),
   ])));
 }
}
