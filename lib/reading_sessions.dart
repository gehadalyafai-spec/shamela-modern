part of 'main.dart';

const studioSessionLimit=40,studioSessionTabLimit=60;
typedef StudioSessionTab=({int book,int? page});
class StudioReadingSession{
 StudioReadingSession({required this.id,required this.name,required this.note,required this.active,required List<StudioSessionTab> tabs,required this.updated}):tabs=List<StudioSessionTab>.unmodifiable(tabs);
 final String id,name,note,updated;
 final int active;
 final List<StudioSessionTab> tabs;
 Map<String,Object?> toJson()=>{'id':id,'name':name,'note':note,'active':active,'updated':updated,'tabs':[for(final tab in tabs){'book':tab.book,'page':tab.page}]};
}
Map<int,int> studioReadTabTargets(Object? raw,Set<int> allowed){
 final out=<int,int>{};
 if(raw is! Map)return out;
 for(final e in raw.entries.take(1000)){
   final id=int.tryParse(str(e.key)),page=e.value;
   if(id!=null&&allowed.contains(id)&&page is int&&page>0)out[id]=page;
 }
 return out;
}
List<StudioSessionTab> studioCaptureSessionTabs(List<int> tabs,Set<int> known,Map<int,int> targets,Map<int,int> history,{int? active,int? requested,int? current}){
 final result=<StudioSessionTab>[],seen=<int>{};
 for(final id in tabs){
   if(!known.contains(id)||!seen.add(id))continue;
   final page=id==active?(requested??current??targets[id]??history[id]):(targets[id]??history[id]);
   result.add((book:id,page:page!=null&&page>0?page:null));
   if(result.length>=studioSessionTabLimit)break;
 }
 return result;
}
List<StudioReadingSession> studioParseSessions(Object? raw,Set<int> known){
 final out=<StudioReadingSession>[],seen=<String>{};
 if(raw is! List)return out;
 for(final row in raw.take(500)){
   if(row is! Map)continue;
   final id=row['id'],name=row['name'],note=row['note'],active=row['active'],updated=row['updated'],tabs=row['tabs'];
   if(id is! String||id.isEmpty||id.length>120||name is! String||name.trim().isEmpty||name.length>100||note is! String||note.length>1000||updated is! String||DateTime.tryParse(updated)==null||tabs is! List||seen.contains(id))continue;
   final entries=<StudioSessionTab>[],books=<int>{};
   for(final tab in tabs.take(500)){
     if(tab is! Map)continue;
     final b=tab['book'],p=tab['page'];
     if(b is! int||!known.contains(b)||(p!=null&&(p is! int||p<=0))||!books.add(b))continue;
     entries.add((book:b,page:p as int?));
     if(entries.length>=studioSessionTabLimit)break;
   }
   if(entries.isEmpty)continue;
   seen.add(id);out.add(StudioReadingSession(id:id,name:name.trim(),note:note,active:active is int&&books.contains(active)?active:entries.first.book,tabs:entries,updated:updated));
   if(out.length>=studioSessionLimit)break;
 }
 return out;
}
List<StudioReadingSession> studioMergeSessions(List<StudioReadingSession> current,Object? incoming,Set<int> known){
 final out=studioParseSessions(current.map((s)=>s.toJson()).toList(),known);
 for(final item in studioParseSessions(incoming,known)){
   final same=out.any((s)=>jsonEncode(s.toJson())==jsonEncode(item.toJson()));
   if(same)continue;
   // Match previously imported copies by their entire snapshot except identifier.
   final data=item.toJson()..remove('id');
   final stem=item.id.length>100?item.id.substring(0,100):item.id;
   if(out.any((s)=>(s.id==item.id||s.id.startsWith('$stem-import-'))&&jsonEncode(s.toJson()..remove('id'))==jsonEncode(data)))continue;
   if(out.length>=studioSessionLimit)continue;
   var id=item.id,n=1;
   while(out.any((s)=>s.id==id)){id='$stem-import-${n++}';}
   out.add(StudioReadingSession(id:id,name:item.name,note:item.note,active:item.active,tabs:item.tabs,updated:item.updated));
 }
 return out;
}
extension StudioReadingSessions on _LibraryScreenState{
 List<StudioSessionTab> _snapshotTabs()=>studioCaptureSessionTabs(tabs,byId.keys.toSet(),studioTabTargets,pageRefs,active:bookId,requested:readerRequestedPage,current:currentPageId);
 bool _saveSessions(List<StudioReadingSession> next){
   if(!mounted)return false;
   try{writeProfile(overrides:{'readingSessions':next.map((s)=>s.toJson()).toList()});refreshState((){readingSessions..clear()..addAll(next);});return true;}
   catch(e){notice('تعذر حفظ الجلسات: $e');return false;}
 }
 Future<bool> _saveSessionDialog(List<StudioSessionTab> entries,int active,{String initialName='',StudioReadingSession? replace})async{
   if(entries.isEmpty){notice('افتح كتابًا قبل حفظ جلسة');return false;}
   if(entries.length>studioSessionTabLimit){notice('الجلسة تدعم حتى 60 كتابًا؛ اختر مجموعة أصغر');return false;}
   if(replace==null&&readingSessions.length>=studioSessionLimit){notice('بلغت الحد الأقصى للجلسات');return false;}
   String name=replace?.name??initialName,note=replace?.note??'',error='';
   final yes=await showDialog<bool>(context:studioContext,builder:(d)=>StatefulBuilder(builder:(ctx,change)=>AlertDialog(title:Text(replace==null?'حفظ جلسة قراءة':'استبدال لقطة الجلسة'),content:SizedBox(width:550,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Text('${entries.length} تبويبًا · ${entries.where((e)=>e.page!=null).length} موضعًا محددًا'),
     const Text('هذه لقطة ثابتة؛ لا تتغير تلقائيًا أثناء القراءة.'),
     TextFormField(initialValue:name,autofocus:true,maxLength:100,decoration:InputDecoration(labelText:'اسم الجلسة',errorText:error.isEmpty?null:error),onChanged:(v)=>change((){name=v;error='';})),
     TextFormField(initialValue:note,maxLength:1000,minLines:2,maxLines:3,decoration:const InputDecoration(labelText:'وصف الجلسة'),onChanged:(v)=>note=v),
   ]))),actions:[TextButton(onPressed:()=>Navigator.pop(d,false),child:const Text('إلغاء')),FilledButton(onPressed:(){if(name.trim().isEmpty||name.length>100||note.length>1000){change(()=>error='أدخل اسمًا صالحًا');return;}Navigator.pop(d,true);},child:Text(replace==null?'حفظ':'استبدال اللقطة'))])));
   if(yes!=true||!mounted)return false;
   final base='session-${DateTime.now().microsecondsSinceEpoch}';var id=replace?.id??base,n=1;
   if(replace==null){while(readingSessions.any((s)=>s.id==id)){id='$base-${n++}';}}
   final item=StudioReadingSession(id:id,name:name.trim(),note:note.trim(),active:entries.any((t)=>t.book==active)?active:entries.first.book,tabs:entries,updated:DateTime.now().toIso8601String());
   final next=[item,...readingSessions.where((s)=>s.id!=id)];
   if(next.length>studioSessionLimit)return false;
   final ok=_saveSessions(next);if(ok)notice('حُفظت جلسة القراءة');return ok;
 }
 Future<void> saveCollectionSession(StudioCollection collection)async{
   final entries=<StudioSessionTab>[for(final id in collection.books.where(byId.containsKey))(book:id,page:studioTabTargets[id]??pageRefs[id])];
   if(entries.isEmpty)return;
   await _saveSessionDialog(entries,entries.first.book,initialName:collection.name);
 }
 Future<void> _restoreSession(StudioReadingSession session)async{
   final valid=studioParseSessions([session.toJson()],byId.keys.toSet());
   if(valid.isEmpty){notice('لا تتوفر كتب هذه الجلسة في الفهرس');return;}
   final item=valid.single;
   final yes=await showDialog<bool>(context:studioContext,builder:(d)=>AlertDialog(title:Text('فتح جلسة: ${item.name}'),content:Text('سيُستبدل شريط التبويبات الحالي بـ ${item.tabs.length} تبويبًا. احفظ الجلسة الحالية أولًا إذا أردت الرجوع إليها. لا تُحذف الكتب أو الفوائد أو الملاحظات.\nالمواضع غير المحددة تستخدم آخر موضع محفوظ للكتاب إن وجد.'),actions:[TextButton(onPressed:()=>Navigator.pop(d,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(d,true),child:const Text('فتح الجلسة'))]));
   if(yes!=true||!mounted)return;
   final nextTabs=item.tabs.map((t)=>t.book).toList();
   final targets=<int,int>{for(final t in item.tabs)if(t.page!=null)t.book:t.page!};
   try{writeProfile(overrides:{'studio':{...studioPreferences,'tabs':nextTabs},'tabTargets':targets.map((k,v)=>MapEntry('$k',v))});}
   catch(e){notice('تعذر استعادة الجلسة: $e');return;}
   ticket++;
   refreshState((){tabs..clear()..addAll(nextTabs);studioTabTargets..clear()..addAll(targets);closedStudioTabs.clear();selected=null;pages=[];tocRows=[];body='';error='';alternatePageText='';alternatePageError='';selectedQuote='';readerRequestedPage=null;loading=false;focus=false;home=true;studioBrowsing=false;});
   await openBook(byId[item.active]!,targetPage:targets[item.active]);
 }
 Future<void> showReadingSessions()async{
   String query='';
   final chosen=await showDialog<StudioReadingSession>(context:studioContext,builder:(d)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
     final shown=readingSessions.where((s)=>norm('${s.name} ${s.note}').contains(norm(query.trim()))).toList();
     return Dialog.fullscreen(child:Scaffold(backgroundColor:canvas,appBar:AppBar(title:const Text('جلسات القراءة المحفوظة'),leading:IconButton(tooltip:'إغلاق',onPressed:()=>Navigator.pop(d),icon:const Icon(Icons.close)),actions:[TextButton.icon(onPressed:tabs.isEmpty?null:()async{final entries=_snapshotTabs();if(entries.isEmpty)return;await _saveSessionDialog(entries,bookId??entries.first.book);if(ctx.mounted)change((){});},icon:const Icon(Icons.save_outlined),label:const Text('حفظ الجلسة الحالية'))]),body:Padding(padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       Text('${readingSessions.length}/$studioSessionLimit جلسة · ${tabs.length} تبويبًا حاليًا',style:TextStyle(color:muted)),
       const SizedBox(height:10),TextField(decoration:const InputDecoration(hintText:'ابحث باسم الجلسة أو وصفها',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>query=v)),
       const SizedBox(height:10),
       Expanded(child:shown.isEmpty?const Center(child:Text('لا توجد جلسات مطابقة. احفظ التبويبات الحالية للرجوع إليها.')):ListView.separated(itemCount:shown.length,separatorBuilder:(_,__)=>const SizedBox(height:8),itemBuilder:(_,i){
         final s=shown[i];
         return Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
           ListTile(leading:Icon(Icons.dashboard_outlined,color:accent),title:Text(s.name),subtitle:Text('${s.tabs.length} كتاب · ${s.tabs.where((t)=>t.page!=null).length} موضع محفوظ\n${s.updated.replaceFirst('T',' ').split('.').first}'),trailing:FilledButton(onPressed:()=>Navigator.pop(d,s),child:const Text('فتح'))),
           if(s.note.isNotEmpty)Text(s.note),
           ExpansionTile(title:const Text('الكتب والمواضع'),children:[for(final tab in s.tabs)ListTile(dense:true,title:Text(str(byId[tab.book]?['book_name'])),subtitle:Text('معرف الكتاب: ${tab.book} · ${tab.page==null?'موضع غير محدد':'معرف الصفحة: ${tab.page}'}'),leading:Icon(tab.book==s.active?Icons.auto_stories:Icons.menu_book_outlined))]),
           Wrap(spacing:8,children:[TextButton.icon(onPressed:tabs.isEmpty?null:()async{final entries=_snapshotTabs();if(entries.isEmpty)return;await _saveSessionDialog(entries,bookId??entries.first.book,replace:s);if(ctx.mounted)change((){});},icon:const Icon(Icons.sync),label:const Text('استبدال بالجلسة الحالية')),TextButton.icon(onPressed:()async{
             final yes=await showDialog<bool>(context:ctx,builder:(confirm)=>AlertDialog(title:const Text('حذف لقطة الجلسة؟'),content:const Text('لن تُغلق التبويبات الحالية ولن تُحذف الكتب.'),actions:[TextButton(onPressed:()=>Navigator.pop(confirm,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(confirm,true),child:const Text('حذف'))]));
             if(yes==true&&ctx.mounted&&_saveSessions(readingSessions.where((x)=>x.id!=s.id).toList()))change((){});
           },icon:const Icon(Icons.delete_outline),label:const Text('حذف'))]),
         ])));
       })),
     ]))));
   })));
   if(mounted&&chosen!=null)await _restoreSession(chosen);
 }
 Widget studioSessionsHome()=>readingSessions.isEmpty?studioTile('احفظ جلسة قراءة','احتفظ بالكتب المفتوحة ومواضعها للعودة إليها',Icons.dashboard_outlined,showReadingSessions):Wrap(spacing:8,runSpacing:8,children:[for(final s in readingSessions.take(6))ActionChip(avatar:Icon(Icons.dashboard_outlined,color:accent,size:18),label:Text('${s.name} · ${s.tabs.length}'),onPressed:()=>_restoreSession(s))]);
}
