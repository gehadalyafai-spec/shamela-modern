part of 'main.dart';

const studioHomeSections=<String,String>{
 'reading':'متابعة القراءة','collections':'المجموعات الشخصية','pins':'الأقسام المثبتة',
 'science':'أبواب المعرفة','recent':'الكتب الأخيرة','favorites':'المفضلة','tools':'أدوات العمل العلمي',
};
Set<String> studioHomeVisibility(Object? raw){
 if(raw is! List)return studioHomeSections.keys.toSet();
 return raw.whereType<String>().where(studioHomeSections.containsKey).toSet();
}
const studioCollectionLimit=80,studioCollectionBookLimit=500;
class StudioCollection{
 StudioCollection({required this.id,required this.name,required this.note,required this.color,required Set<int> books}):books=Set<int>.unmodifiable(books);
 final String id,name,note,color;
 final Set<int> books;
 Map<String,Object?> toJson()=>{'id':id,'name':name,'note':note,'color':color,'books':books.toList()..sort()};
 StudioCollection copyWith({String? id,String? name,String? note,String? color,Set<int>? books})=>StudioCollection(id:id??this.id,name:name??this.name,note:note??this.note,color:color??this.color,books:books??this.books);
}
List<StudioCollection> studioParseCollections(Object? raw,Set<int> known){
 final result=<StudioCollection>[],ids=<String>{};
 if(raw is! List)return result;
 for(final row in raw.take(1000)){
   if(row is! Map)continue;
   final id=row['id'],name=row['name'],note=row['note'],color=row['color'],books=row['books'];
   if(id is! String||id.isEmpty||id.length>120||name is! String||name.trim().isEmpty||name.length>100||note is! String||note.length>1000||color is! String||!studioMarkColors.containsKey(color)||books is! List)continue;
   if(!ids.add(id))continue;
   result.add(StudioCollection(id:id,name:name.trim(),note:note,color:color,books:books.take(5000).whereType<int>().where(known.contains).toSet().take(studioCollectionBookLimit).toSet()));
   if(result.length>=studioCollectionLimit)break;
 }
 return result;
}
List<StudioCollection> studioMergeCollections(List<StudioCollection> current,Object? incoming,Set<int> known){
 final result=studioParseCollections(current.map((c)=>c.toJson()).toList(),known);
 for(final item in studioParseCollections(incoming,known)){
   var id=item.id;
   int ix=result.indexWhere((c)=>c.id==id);
   if(ix>=0&&result[ix].name!=item.name){
     final stem=id.length>100?id.substring(0,100):id;
     var n=1;
     do{id='$stem-import-$n';ix=result.indexWhere((c)=>c.id==id);n++;}
     while(ix>=0&&result[ix].name!=item.name);
   }
   if(ix>=0){
     final old=result[ix];result[ix]=old.copyWith(books:{...old.books,...item.books}.take(studioCollectionBookLimit).toSet());continue;
   }
   if(result.length>=studioCollectionLimit)continue;
   result.add(item.copyWith(id:id));
 }
 return result;
}
extension StudioPersonalCollections on _LibraryScreenState{
 bool _saveCollections(List<StudioCollection> next){
   if(!mounted)return false;
   try{
     writeProfile(overrides:{'personalCollections':next.map((x)=>x.toJson()).toList()});
     refreshState((){personalCollections..clear()..addAll(next);});return true;
   }catch(ex){notice('تعذر حفظ المجموعات: $ex');return false;}
 }
 String _newCollectionId(){
   final base='collection-${DateTime.now().microsecondsSinceEpoch}';var id=base,n=0;
   while(personalCollections.any((x)=>x.id==id)){id='$base-${++n}';}return id;
 }
 Future<StudioCollection?> _editCollection(StudioCollection? old)async{
   if(old==null&&personalCollections.length>=studioCollectionLimit){notice('بلغت الحد الأقصى للمجموعات');return null;}
   String name=old?.name??'',note=old?.note??'',color=old?.color??'green',error='';
   final result=await showDialog<bool>(context:studioContext,builder:(d)=>StatefulBuilder(builder:(ctx,change)=>AlertDialog(title:Text(old==null?'مجموعة جديدة':'تعديل المجموعة'),content:SizedBox(width:540,child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     TextFormField(initialValue:name,autofocus:true,maxLength:100,decoration:InputDecoration(labelText:'اسم المجموعة',errorText:error.isEmpty?null:error),onChanged:(v)=>change((){name=v;error='';})),
     TextFormField(initialValue:note,maxLength:1000,minLines:2,maxLines:4,decoration:const InputDecoration(labelText:'وصف أو غرض المجموعة'),onChanged:(v)=>note=v),
     Wrap(spacing:6,children:[for(final entry in studioMarkColors.entries)ChoiceChip(avatar:Icon(Icons.circle,color:entry.value,size:15),label:Text(studioMarkLabels[entry.key]!),selected:color==entry.key,onSelected:(_)=>change(()=>color=entry.key))]),
   ]))),actions:[TextButton(onPressed:()=>Navigator.pop(d,false),child:const Text('إلغاء')),FilledButton(onPressed:(){if(name.trim().isEmpty||name.length>100||note.length>1000){change(()=>error='أدخل اسمًا صالحًا');return;}Navigator.pop(d,true);},child:const Text('حفظ'))])));
   if(result!=true||!mounted)return null;
   final item=StudioCollection(id:old?.id??_newCollectionId(),name:name.trim(),note:note.trim(),color:color,books:old?.books??{});
   final next=List<StudioCollection>.of(personalCollections);
   final ix=next.indexWhere((x)=>x.id==item.id);
   if(ix<0){if(next.length>=studioCollectionLimit)return null;next.add(item);}else{next[ix]=item.copyWith(books:next[ix].books);}
   return _saveCollections(next)?item:null;
 }
 Future<void> assignBookCollections(int book)async{
   if(!byId.containsKey(book))return;
   if(personalCollections.isEmpty){if(await _editCollection(null)==null||!mounted)return;}
   final chosen=personalCollections.where((c)=>c.books.contains(book)).map((c)=>c.id).toSet();
   final result=await showDialog<Set<String>>(context:studioContext,builder:(d)=>StatefulBuilder(builder:(ctx,change)=>AlertDialog(title:const Text('إضافة الكتاب إلى مجموعاتي'),content:SizedBox(width:550,height:390,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Text(str(byId[book]?['book_name']),maxLines:2,overflow:TextOverflow.ellipsis),const Divider(),
     Expanded(child:ListView.builder(itemCount:personalCollections.length,itemBuilder:(_,i){final item=personalCollections[i],checked=chosen.contains(item.id);return CheckboxListTile(value:checked,onChanged:!checked&&item.books.length>=studioCollectionBookLimit?null:(v)=>change((){if(v==true){chosen.add(item.id);}else{chosen.remove(item.id);}}),title:Text(item.name),subtitle:Text('${item.books.length} كتاب'),secondary:Icon(Icons.folder_outlined,color:studioMarkColors[item.color]));})),
   ])),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(d,Set<String>.of(chosen)),child:const Text('حفظ التحديد'))])));
   if(result==null||!mounted)return;
   final next=<StudioCollection>[];
   for(final item in personalCollections){
     final ids=Set<int>.of(item.books);
     if(result.contains(item.id)){if(ids.length>=studioCollectionBookLimit&&!ids.contains(book)){notice('إحدى المجموعات ممتلئة');return;}ids.add(book);}else{ids.remove(book);}
     next.add(item.copyWith(books:ids));
   }
   if(_saveCollections(next))notice('حُدّثت مجموعات الكتاب');
 }
 Future<void> _addCollectionBooks(String id)async{
   final item=studioFirst(personalCollections.where((c)=>c.id==id));if(item==null)return;
   final chosen=Set<int>.of(item.books);String query='';
   final result=await showDialog<Set<int>>(context:studioContext,builder:(d)=>StatefulBuilder(builder:(ctx,change){
     final q=norm(query.trim());
     final shown=q.isEmpty?books.where((b)=>chosen.contains(b['book_id'])).toList():books.where((b)=>norm("${b['book_name']} ${b['author_name']}").contains(q)||'#${b['book_id']}'==arabicDigits(query.trim())).take(250).toList();
     return AlertDialog(title:Text('كتب مجموعة: ${item.name}'),content:SizedBox(width:720,height:480,child:Column(children:[
       TextField(autofocus:true,decoration:const InputDecoration(hintText:'اسم الكتاب أو المؤلف أو #المعرف',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>query=v)),
       Padding(padding:const EdgeInsets.all(8),child:Text('${chosen.length}/$studioCollectionBookLimit مختار · ${q.isEmpty?'كل الكتب المختارة':'أول 250 نتيجة مطابقة'}')),
       Expanded(child:shown.isEmpty?const Center(child:Text('ابحث عن كتاب لإضافته')):ListView.builder(itemCount:shown.length,itemBuilder:(_,i){
         final b=shown[i],bid=b['book_id'] as int,checked=chosen.contains(bid);
         return CheckboxListTile(value:checked,onChanged:!checked&&chosen.length>=studioCollectionBookLimit?null:(v)=>change((){if(v==true){chosen.add(bid);}else{chosen.remove(bid);}}),title:Text(str(b['book_name']),maxLines:2,overflow:TextOverflow.ellipsis),subtitle:Text(str(b['author_name']),maxLines:1,overflow:TextOverflow.ellipsis));
       })),
     ])),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(d,Set<int>.of(chosen)),child:const Text('حفظ الكتب'))]);
   }));
   if(!mounted||result==null)return;
   _saveCollections([for(final x in personalCollections)x.id==id?x.copyWith(books:result):x]);
 }
 Future<void> showPersonalCollections({String? initialId})async{
   String? activeId=initialId;String query='';
   final action=await showDialog<({String kind,Set<int> ids})>(context:studioContext,builder:(d)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
     final item=studioFirst(personalCollections.where((x)=>x.id==activeId));
     final q=norm(query.trim());
     final visible=personalCollections.where((x)=>norm('${x.name} ${x.note}').contains(q)).toList();
     final rows=item==null?<Map<String,Object?>>[]:item.books.where(byId.containsKey).map((id)=>byId[id]!).where((b)=>norm("${b['book_name']} ${b['author_name']}").contains(q)).toList();
     return Dialog.fullscreen(child:Scaffold(backgroundColor:canvas,appBar:AppBar(leading:IconButton(tooltip:'إغلاق',icon:const Icon(Icons.close),onPressed:()=>Navigator.pop(d)),title:Text(item==null?'مجموعاتي الشخصية':item.name),actions:[TextButton.icon(onPressed:()async{final created=await _editCollection(null);if(ctx.mounted&&created!=null)change((){activeId=created.id;query='';});},icon:const Icon(Icons.add),label:const Text('مجموعة جديدة'))]),body:Padding(padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       if(item!=null)...[
         Wrap(spacing:8,runSpacing:8,children:[
           OutlinedButton.icon(onPressed:()=>change((){activeId=null;query='';}),icon:const Icon(Icons.arrow_forward),label:const Text('كل المجموعات')),
           FilledButton.icon(onPressed:item.books.isEmpty?null:()=>Navigator.pop(d,(kind:'search',ids:Set<int>.of(item.books))),icon:const Icon(Icons.manage_search),label:const Text('البحث في المجموعة')),
           OutlinedButton.icon(onPressed:item.books.isEmpty?null:()async{await createReadingProgram(item);if(ctx.mounted)change((){});},icon:const Icon(Icons.checklist),label:const Text('إنشاء برنامج قراءة')),
           OutlinedButton.icon(onPressed:item.books.isEmpty?null:()async{await saveCollectionSession(item);if(ctx.mounted)change((){});},icon:const Icon(Icons.dashboard_outlined),label:const Text('حفظ كجلسة قراءة')),
           OutlinedButton.icon(onPressed:()async{await _addCollectionBooks(item.id);if(ctx.mounted)change((){});},icon:const Icon(Icons.playlist_add),label:const Text('إدارة الكتب')),
           TextButton.icon(onPressed:()async{await _editCollection(item);if(ctx.mounted)change((){});},icon:const Icon(Icons.edit_outlined),label:const Text('تعديل')),
           TextButton.icon(onPressed:()async{
             final yes=await showDialog<bool>(context:ctx,builder:(confirm)=>AlertDialog(title:const Text('حذف المجموعة؟'),content:const Text('تُحذف المجموعة فقط، وتبقى الكتب والمفضلة والفوائد دون تغيير.'),actions:[TextButton(onPressed:()=>Navigator.pop(confirm,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(confirm,true),child:const Text('حذف'))]));
             if(yes==true&&mounted&&ctx.mounted&&_saveCollections(personalCollections.where((x)=>x.id!=item.id).toList()))change((){activeId=null;query='';});
           },icon:const Icon(Icons.delete_outline),label:const Text('حذف المجموعة')),
         ]),
         if(item.note.isNotEmpty)Padding(padding:const EdgeInsets.only(top:8),child:Text(item.note)),
         const SizedBox(height:8),
       ],
       TextFormField(key:ValueKey(activeId),initialValue:query,decoration:InputDecoration(hintText:item==null?'ابحث في المجموعات':'ابحث في كتب المجموعة',prefixIcon:const Icon(Icons.search)),onChanged:(v)=>change(()=>query=v)),
       const SizedBox(height:10),Text(item==null?'${visible.length} مجموعة':'${rows.length} من ${item.books.length} كتاب',style:TextStyle(color:muted)),const Divider(),
       Expanded(child:item==null?visible.isEmpty?const Center(child:Text('لا توجد مجموعات مطابقة. أنشئ مجموعة لتنظيم كتبك.')):ListView.separated(itemCount:visible.length,separatorBuilder:(_,__)=>const SizedBox(height:6),itemBuilder:(_,i){final x=visible[i];return Card(child:ListTile(leading:Icon(Icons.folder_outlined,color:studioMarkColors[x.color],size:30),title:Text(x.name),subtitle:Text('${x.books.length} كتاب${x.note.isEmpty?'':' · ${x.note}'}',maxLines:2,overflow:TextOverflow.ellipsis),trailing:const Icon(Icons.chevron_left),onTap:()=>change((){activeId=x.id;query='';})));}):rows.isEmpty?const Center(child:Text('لا توجد كتب مطابقة. استخدم إدارة الكتب للإضافة.')):ListView.builder(itemCount:rows.length,itemBuilder:(_,i){final b=rows[i],id=b['book_id'] as int;return ListTile(leading:SizedBox(width:36,height:48,child:coverArt(b,compact:true)),title:Text(str(b['book_name']),maxLines:2,overflow:TextOverflow.ellipsis),subtitle:Text(str(b['author_name'])),trailing:IconButton(tooltip:'فتح الكتاب',icon:const Icon(Icons.arrow_back),onPressed:()=>Navigator.pop(d,(kind:'open',ids:{id}))),onTap:()=>Navigator.pop(d,(kind:'open',ids:{id})));})),
     ]))));
   })));
   if(!mounted||action==null||action.ids.isEmpty)return;
   final ids=action.ids.where(byId.containsKey).toSet();if(ids.isEmpty){notice('لا توجد كتب متاحة في هذا النطاق');return;}
   if(action.kind=='open'){await openBook(byId[ids.first]!);}else if(action.kind=='search'){await textSearch(initialBooks:ids);}
 }
 Widget studioCollectionsHome(){
   if(personalCollections.isEmpty)return studioTile('أنشئ مجموعتك الأولى','اجمع كتب موضوع واحد أو برنامج قراءة في مكان مستقل',Icons.create_new_folder_outlined,showPersonalCollections);
   return Wrap(spacing:8,runSpacing:8,children:[for(final item in personalCollections.take(8))ActionChip(avatar:Icon(Icons.folder_outlined,color:studioMarkColors[item.color],size:18),label:Text('${item.name} · ${item.books.length}'),onPressed:()=>showPersonalCollections(initialId:item.id))]);
 }
 Future<void> showHomeSettings()async{
   final draft=Set<String>.of(homeSections);
   final apply=await showDialog<bool>(context:studioContext,builder:(d)=>StatefulBuilder(builder:(ctx,change)=>AlertDialog(title:const Text('تخصيص الصفحة الرئيسية'),content:SizedBox(width:500,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[const Text('يبقى البحث الرئيسي متاحًا دائمًا. إخفاء قسم لا يحذف أي بيانات.'),for(final entry in studioHomeSections.entries)CheckboxListTile(title:Text(entry.value),value:draft.contains(entry.key),onChanged:(v)=>change((){if(v==true){draft.add(entry.key);}else{draft.remove(entry.key);}}))]))),actions:[TextButton(onPressed:()=>change((){draft..clear()..addAll(studioHomeSections.keys);}),child:const Text('إظهار الكل')),TextButton(onPressed:()=>Navigator.pop(d,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(d,true),child:const Text('حفظ'))])));
   if(apply!=true||!mounted)return;
   try{writeProfile(overrides:{'homeSections':draft.toList()});refreshState((){homeSections..clear()..addAll(draft);});}catch(ex){notice('تعذر حفظ التخصيص: $ex');}
 }
}
