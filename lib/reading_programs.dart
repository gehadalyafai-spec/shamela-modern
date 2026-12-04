part of 'main.dart';

const studioProgramLimit=40;
Set<int> studioProjectBooks(Object? raw,Set<int> known){
 if(raw is! List)return {};
 return raw.take(5000).whereType<int>().where(known.contains).toSet().take(studioCollectionBookLimit).toSet();
}
class StudioReadingProgram{
 StudioReadingProgram({required this.id,required this.name,required this.created,required Set<int> books,required Set<int> completed}):books=Set<int>.unmodifiable(books),completed=Set<int>.unmodifiable(completed.intersection(books));
 final String id,name,created;
 final Set<int> books,completed;
 Map<String,Object?> toJson()=>{'id':id,'name':name,'created':created,'books':books.toList()..sort(),'completed':completed.toList()..sort()};
 double get progress=>books.isEmpty?0:completed.length/books.length;
 StudioReadingProgram withCompleted(Set<int> value)=>StudioReadingProgram(id:id,name:name,created:created,books:books,completed:value);
}
List<StudioReadingProgram> studioParsePrograms(Object? raw,Set<int> known){
 final out=<StudioReadingProgram>[],seen=<String>{};
 if(raw is! List)return out;
 for(final row in raw.take(500)){
   if(row is! Map)continue;
   final id=row['id'],name=row['name'],created=row['created'];
   if(id is! String||id.isEmpty||id.length>120||name is! String||name.trim().isEmpty||name.length>100||created is! String||DateTime.tryParse(created)==null||seen.contains(id))continue;
   final books=studioProjectBooks(row['books'],known);
   if(books.isEmpty)continue;
   seen.add(id);out.add(StudioReadingProgram(id:id,name:name.trim(),created:created,books:books,completed:studioProjectBooks(row['completed'],known)));
   if(out.length>=studioProgramLimit)break;
 }
 return out;
}
List<StudioReadingProgram> studioMergePrograms(List<StudioReadingProgram> current,Object? raw,Set<int> known){
 final out=studioParsePrograms(current.map((p)=>p.toJson()).toList(),known);
 for(final item in studioParsePrograms(raw,known)){
   // Preserve separate snapshots, even when completion differs: importing must not mark a book completed silently.
   final data=item.toJson()..remove('id'),stem=item.id.length>100?item.id.substring(0,100):item.id;
   if(out.any((p)=>(p.id==item.id||p.id.startsWith('$stem-import-'))&&jsonEncode(p.toJson()..remove('id'))==jsonEncode(data)))continue;
   if(out.length>=studioProgramLimit)break;
   var id=item.id,n=1;
   while(out.any((p)=>p.id==id)){id='$stem-import-${n++}';}
   out.add(StudioReadingProgram(id:id,name:item.name,created:item.created,books:item.books,completed:item.completed));
 }
 return out;
}
typedef StudioActivityDay=({DateTime day,int positions});
List<StudioActivityDay> studioRecentActivity(List<Map<String,Object?>> trail,DateTime now){
 final today=DateTime(now.year,now.month,now.day);
 final days=[for(var i=6;i>=0;i--)DateTime(today.year,today.month,today.day-i)];
 final counts=List<int>.filled(7,0),seen=<String>{};
 for(final row in trail){
   final book=row['book'],page=row['page'],raw=row['at'];
   if(book is! int||page is! int||book<=0||page<=0||raw is! String)continue;
   final at=DateTime.tryParse(raw)?.toLocal();if(at==null||at.isAfter(now))continue;
   final ix=days.indexWhere((d)=>d.year==at.year&&d.month==at.month&&d.day==at.day);
   if(ix>=0&&seen.add('$book-$page'))counts[ix]++;
 }
 return [for(var i=0;i<7;i++)(day:days[i],positions:counts[i])];
}
extension StudioReadingPrograms on _LibraryScreenState{
 bool _commitPrograms(List<StudioReadingProgram> next){
   if(!mounted)return false;
   try{writeProfile(overrides:{'readingPrograms':next.map((p)=>p.toJson()).toList()});refreshState((){readingPrograms..clear()..addAll(next);});return true;}
   catch(e){notice('تعذر حفظ البرنامج: $e');return false;}
 }
 Future<void> createReadingProgram(StudioCollection collection)async{
   if(collection.books.isEmpty||readingPrograms.length>=studioProgramLimit){notice('لا توجد كتب أو بلغ عدد البرامج الحد الأقصى');return;}
   String name=collection.name,error='';
   final yes=await showDialog<bool>(context:studioContext,builder:(d)=>StatefulBuilder(builder:(ctx,change)=>AlertDialog(title:const Text('برنامج قراءة جديد'),content:SizedBox(width:510,child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Text('نسخة مستقلة من ${collection.books.length} كتابًا. تغييرات المجموعة اللاحقة لا تغير البرنامج.'),
     TextFormField(initialValue:name,maxLength:100,autofocus:true,decoration:InputDecoration(labelText:'اسم البرنامج',errorText:error.isEmpty?null:error),onChanged:(v)=>change(()=>name=v)),
     const Text('تحدد إتمام كل كتاب بنفسك؛ فتح الكتاب لا يعني إتمامه.'),
   ])),actions:[TextButton(onPressed:()=>Navigator.pop(d,false),child:const Text('إلغاء')),FilledButton(onPressed:(){if(name.trim().isEmpty||name.length>100){change(()=>error='أدخل اسمًا صالحًا');return;}Navigator.pop(d,true);},child:const Text('إنشاء'))])));
   if(yes!=true||!mounted||readingPrograms.length>=studioProgramLimit)return;
   final ids=collection.books.where(byId.containsKey).toSet();if(ids.isEmpty)return;
   final base='program-${DateTime.now().microsecondsSinceEpoch}';var id=base,n=1;
   while(readingPrograms.any((p)=>p.id==id)){id='$base-${n++}';}
   final p=StudioReadingProgram(id:id,name:name.trim(),created:DateTime.now().toIso8601String(),books:ids,completed:{});
   if(_commitPrograms([p,...readingPrograms]))notice('أُنشئ برنامج القراءة');
 }
 Future<void> showReadingPrograms({String? initialId})async{
   String? active=initialId;String query='';bool pendingOnly=false;
   final id=await showDialog<int>(context:studioContext,builder:(d)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
     final p=studioFirst(readingPrograms.where((x)=>x.id==active)),q=norm(query.trim());
     final programs=readingPrograms.where((x)=>norm(x.name).contains(q)).toList();
     final rows=p==null?<int>[]:p.books.where((b)=>(!pendingOnly||!p.completed.contains(b))&&norm("${byId[b]?['book_name']} ${byId[b]?['author_name']}").contains(q)).toList();
     return Dialog.fullscreen(child:Scaffold(backgroundColor:canvas,appBar:AppBar(leading:IconButton(onPressed:()=>Navigator.pop(d),icon:const Icon(Icons.close),tooltip:'إغلاق'),title:Text(p?.name??'برامج القراءة'),actions:[TextButton.icon(onPressed:()async{
       final previous=ticket;await showPersonalCollections();if(ctx.mounted){if(ticket!=previous&&ModalRoute.of(ctx)?.isCurrent==true){Navigator.pop(d);}else{change((){});}}
     },icon:const Icon(Icons.collections_bookmark_outlined),label:const Text('المجموعات'))]),body:Padding(padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       if(p!=null)...[
         Wrap(spacing:8,children:[TextButton.icon(onPressed:()=>change((){active=null;query='';}),icon:const Icon(Icons.arrow_forward),label:const Text('كل البرامج')),FilterChip(label:const Text('غير المكتمل فقط'),selected:pendingOnly,onSelected:(v)=>change(()=>pendingOnly=v)),
           TextButton.icon(onPressed:()async{
             final yes=await showDialog<bool>(context:ctx,builder:(confirm)=>AlertDialog(title:const Text('حذف برنامج القراءة؟'),content:const Text('تحذف حالة الإنجاز لهذا البرنامج فقط ولا تحذف الكتب.'),actions:[TextButton(onPressed:()=>Navigator.pop(confirm,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(confirm,true),child:const Text('حذف'))]));
             if(yes==true&&ctx.mounted&&_commitPrograms(readingPrograms.where((x)=>x.id!=p.id).toList()))change((){active=null;query='';});
           },icon:const Icon(Icons.delete_outline),label:const Text('حذف البرنامج'))]),
         LinearProgressIndicator(value:p.progress),const SizedBox(height:6),Text('${p.completed.length} من ${p.books.length} كتابًا · إنجاز يدوي'),
       ],
       const SizedBox(height:12),TextFormField(key:ValueKey(active),initialValue:query,decoration:const InputDecoration(hintText:'بحث',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>query=v)),const SizedBox(height:10),
       Expanded(child:p==null?programs.isEmpty?const Center(child:Text('أنشئ برنامجًا من داخل إحدى مجموعات الكتب الشخصية.')):ListView.builder(itemCount:programs.length,itemBuilder:(_,i){final x=programs[i];return Card(child:ListTile(leading:Icon(Icons.checklist,color:accent),title:Text(x.name),subtitle:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[Text('${x.completed.length}/${x.books.length} كتاب'),LinearProgressIndicator(value:x.progress)]),trailing:const Icon(Icons.chevron_left),onTap:()=>change((){active=x.id;query='';pendingOnly=false;})));}):rows.isEmpty?const Center(child:Text('لا توجد كتب مطابقة')):ListView.builder(itemCount:rows.length,itemBuilder:(_,i){
         final b=rows[i],book=byId[b]!;
         return ListTile(leading:Checkbox(value:p.completed.contains(b),semanticLabel:'إتمام قراءة ${str(book['book_name'])}',onChanged:(v){
           final done=Set<int>.of(p.completed);if(v==true){done.add(b);}else{done.remove(b);}
           if(_commitPrograms([for(final x in readingPrograms)x.id==p.id?x.withCompleted(done):x]))change((){});
         }),title:Text(str(book['book_name'])),subtitle:Text(str(book['author_name'])),trailing:IconButton(tooltip:'فتح الكتاب',icon:const Icon(Icons.menu_book_outlined),onPressed:()=>Navigator.pop(d,b)),onTap:()=>Navigator.pop(d,b));
       })),
     ]))));
   })));
   if(mounted&&id!=null&&byId.containsKey(id))await openBook(byId[id]!);
 }
 Widget studioProgramsHome()=>readingPrograms.isEmpty?studioTile('أنشئ برنامج قراءة','من مجموعات الكتب الشخصية، مع متابعة الإنجاز يدويًا',Icons.checklist,showReadingPrograms):Wrap(spacing:8,runSpacing:8,children:[for(final p in readingPrograms.take(6))ActionChip(avatar:Icon(Icons.checklist,color:accent,size:18),label:Text('${p.name} · ${p.completed.length}/${p.books.length}'),onPressed:()=>showReadingPrograms(initialId:p.id))]);
 Widget studioActivitySummary(){
   final days=studioRecentActivity(readingTrail,DateTime.now()),total=days.fold<int>(0,(a,b)=>a+b.positions);
   return Wrap(spacing:8,runSpacing:8,children:[for(final item in [(label:'مواضع من السجل خلال 7 أيام',count:total),(label:'فوائد محفوظة',count:saved.length),(label:'مشروعات',count:projects.length),(label:'إشارات صفحات',count:pageMarks.length)])Chip(label:Text('${item.label}: ${item.count}'))]);
 }
 Future<void> showReadingActivity()async{
   final days=studioRecentActivity(readingTrail,DateTime.now()),max=days.fold<int>(1,(m,d)=>d.positions>m?d.positions:m);
   await showDialog<void>(context:studioContext,builder:(d)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(title:const Text('نشاطي العلمي'),content:SizedBox(width:690,height:440,child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     const Text('هذه إحصاءات من آخر 100 موضع ناجح في سجل القراءة. كل موضع يظهر مرة واحدة حسب آخر زيارة؛ لا تمثل مدة القراءة أو عدد كل الزيارات.'),
     const SizedBox(height:12),studioActivitySummary(),const Divider(),
     for(final item in days)Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Row(children:[SizedBox(width:92,child:Text('${item.day.day}/${item.day.month}')),Expanded(child:LinearProgressIndicator(value:item.positions/max)),const SizedBox(width:12),Text('${item.positions}') ])),
     const Divider(),Text('برامج القراءة: ${readingPrograms.length} · جلسات محفوظة: ${readingSessions.length} · مجموعات: ${personalCollections.length}'),
   ]))),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إغلاق'))])));
 }
 Future<void> editProjectSources(String id)async{
   final project=studioFirst(projects.where((p)=>p['id']==id));if(project==null)return;
   final selected=studioProjectBooks(project['sourceBooks'],byId.keys.toSet());String query='';
   final next=await showDialog<Set<int>>(context:studioContext,builder:(d)=>StatefulBuilder(builder:(ctx,change){
     final rows=selected.where(byId.containsKey).where((b)=>norm(str(byId[b]?['book_name'])).contains(norm(query.trim()))).toList();
     return AlertDialog(title:const Text('مصادر المشروع المختارة'),content:SizedBox(width:690,height:470,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       const Text('أضف نسخة من معرفات كتب مجموعة شخصية. لا يتغير النطاق عند تعديل المجموعة لاحقًا.'),
       if(personalCollections.isEmpty)const Text('أنشئ مجموعة كتب شخصية أولًا لإضافة مصادرها.'),
       if(personalCollections.isNotEmpty)DropdownButtonFormField<String>(decoration:const InputDecoration(labelText:'إضافة كتب من مجموعة'),isExpanded:true,items:[for(final c in personalCollections)DropdownMenuItem(value:c.id,child:Text('${c.name} · ${c.books.length} كتاب',overflow:TextOverflow.ellipsis))],onChanged:(id){
         final group=studioFirst(personalCollections.where((c)=>c.id==id));if(group==null)return;
         final merged={...selected,...group.books};if(merged.length>studioCollectionBookLimit){notice('النطاق يدعم حتى 500 كتاب');return;}change(()=>selected.addAll(group.books));
       }),
       TextField(decoration:const InputDecoration(hintText:'بحث في المصادر المختارة'),onChanged:(v)=>change(()=>query=v)),
       Text('${selected.length}/$studioCollectionBookLimit كتاب · ${rows.length} معروض'),
       Expanded(child:ListView.builder(itemCount:rows.length,itemBuilder:(_,i){final b=rows[i];return ListTile(title:Text(str(byId[b]?['book_name'])),trailing:IconButton(tooltip:'إزالة من النطاق',icon:const Icon(Icons.close),onPressed:()=>change(()=>selected.remove(b))));})),
     ])),actions:[TextButton(onPressed:()=>change(()=>selected.clear()),child:const Text('مسح النطاق')),TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(d,Set<int>.of(selected)),child:const Text('حفظ'))]);
   }));
   if(next==null||!mounted||!projects.any((p)=>p['id']==id))return;
   final updated=projects.map((p)=>p['id']==id?{...p,'sourceBooks':next.toList()}:p).toList();
   try{writeProfile(overrides:{'projects':updated});refreshState((){projects..clear()..addAll(updated);});notice('حُفظ نطاق مصادر المشروع');}catch(e){notice('تعذر حفظ النطاق: $e');}
 }
 Future<void> searchProjectSources(String id)async{
   final p=studioFirst(projects.where((p)=>p['id']==id));
   final ids=studioProjectBooks(p?['sourceBooks'],byId.keys.toSet());
   if(ids.isEmpty){notice('حدد مصادر المشروع أولًا');return;}
   await textSearch(initialBooks:ids);
 }
}
