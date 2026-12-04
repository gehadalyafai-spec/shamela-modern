part of 'main.dart';

const studioMenuFonts=<String,String>{
 'Studio Tajawal':'تجوّل — Tajawal',
 'Studio Cairo':'القاهرة — Cairo',
 'Studio Almarai':'المراعي — Almarai',
 'Studio IBM Plex Arabic':'IBM Plex Sans Arabic',
 'Segoe UI':'Segoe UI',
 'Tahoma':'Tahoma',
 'Arial':'Arial',
};
class StudioMenuAppearance{
 const StudioMenuAppearance({this.family='Studio Tajawal',this.scale=1,this.shape='soft'});
 final String family,shape;
 final double scale;
 double get radius=>switch(shape){'sharp'=>4,'rounded'=>18,_=>10};
 double get navRadius=>switch(shape){'sharp'=>4,'rounded'=>22,_=>8};
 factory StudioMenuAppearance.fromJson(Object? raw){
   final data=raw is Map?raw:const <String,Object?>{};
   final value=data['scale'];
   return StudioMenuAppearance(family:studioMenuFonts.containsKey(data['family'])?str(data['family']):'Studio Tajawal',scale:value is num&&value.isFinite?value.clamp(0.9,1.2).toDouble():1,shape:['sharp','soft','rounded'].contains(data['shape'])?str(data['shape']):'soft');
 }
 Map<String,Object?> toJson()=>{'family':family,'scale':scale,'shape':shape};
}
const studioMarkColors={'green':Color(0xff34835d),'gold':Color(0xffb48935),'blue':Color(0xff467cbb),'red':Color(0xffb35c52)};
const studioMarkLabels={'green':'أخضر','gold':'ذهبي','blue':'أزرق','red':'أحمر'};
List<Map<String,Object?>> studioPageMarks(Object? raw,Set<int> knownBooks){
 final out=<Map<String,Object?>>[],seen=<String>{};
 if(raw is! List)return out;
 for(final row in raw.take(4000)){
   if(row is! Map)continue;
   final b=row['book'],p=row['page'],label=row['label'],note=row['note'],color=row['color'],at=row['at'];
   if(b is! int||!knownBooks.contains(b)||p is! int||p<=0||label is! String||label.length>180||note is! String||note.length>4000||!studioMarkColors.containsKey(color)||at is! String||DateTime.tryParse(at)==null)continue;
   if(seen.add('$b-$p'))out.add({'book':b,'page':p,'label':label,'note':note,'color':color,'at':at});
   if(out.length>=2000)break;
 }
 return out;
}
extension StudioPageMarkTools on _LibraryScreenState{
 Map<String,Object?>? get studioCurrentMark=>studioFirst(pageMarks.where((m)=>m['book']==bookId&&m['page']==currentPageId));
 bool _commitPageMarks(List<Map<String,Object?>> next){
   if(!mounted)return false;
   try{writeProfile(overrides:{'pageMarks':next});refreshState((){pageMarks..clear()..addAll(next);});return true;}
   catch(ex){notice('تعذر حفظ الإشارات: $ex');return false;}
 }
 Future<void> editCurrentPageMark()async{
   final b=bookId,p=currentPageId;
   if(b==null||p==null||loading||body.isEmpty){notice('افتح صفحة نصية أولًا');return;}
   await _editPageMark(b,p,citation(selected!,pages[pos]),studioCurrentMark);
 }
 Future<bool> _editPageMark(int book,int page,String reference,Map<String,Object?>? old)async{
   if(old==null&&pageMarks.length>=2000){notice('بلغت الحد الأقصى 2000 إشارة');return false;}
   String label=str(old?['label']),note=str(old?['note']),color=str(old?['color']);
   if(!studioMarkColors.containsKey(color))color='green';
   final result=await showDialog<String>(context:studioContext,builder:(d)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change)=>AlertDialog(
     title:Text(old==null?'إضافة إشارة للصفحة':'تعديل إشارة الصفحة'),
     content:SizedBox(width:600,child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       Text(reference),Text('معرف الموضع: $book-$page'),const SizedBox(height:12),
       TextFormField(initialValue:label,maxLength:180,decoration:const InputDecoration(labelText:'عنوان الإشارة (اختياري)'),onChanged:(v)=>label=v),
       TextFormField(initialValue:note,maxLength:4000,minLines:3,maxLines:6,decoration:const InputDecoration(labelText:'ملاحظة شخصية'),onChanged:(v)=>note=v),
       Wrap(spacing:6,runSpacing:5,children:[for(final entry in studioMarkColors.entries)ChoiceChip(avatar:Icon(Icons.circle,size:14,color:entry.value),label:Text(studioMarkLabels[entry.key]!),selected:color==entry.key,onSelected:(_)=>change(()=>color=entry.key))]),
       const Text('الملاحظة محفوظة في بياناتك الشخصية ولا تغير نص الكتاب.'),
     ]))),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إلغاء')),if(old!=null)TextButton(onPressed:()=>Navigator.pop(d,'delete'),child:const Text('حذف الإشارة')),FilledButton(onPressed:()=>Navigator.pop(d,'save'),child:const Text('حفظ'))],
   ))));
   if(!mounted||result==null)return false;
   if(result=='delete'){
     final yes=await showDialog<bool>(context:studioContext,builder:(d)=>AlertDialog(title:const Text('حذف هذه الإشارة وملاحظتها؟'),actions:[TextButton(onPressed:()=>Navigator.pop(d,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(d,true),child:const Text('حذف'))]));
     if(yes!=true||!mounted)return false;
   }
   if(result=='save'&&(label.trim().length>180||note.trim().length>4000)){notice('العنوان أو الملاحظة يتجاوز الحد المدعوم');return false;}
   final next=pageMarks.where((m)=>m['book']!=book||m['page']!=page).toList();
   if(result=='save')next.insert(0,{'book':book,'page':page,'label':label.trim(),'note':note.trim(),'color':color,'at':DateTime.now().toIso8601String()});
   final savedOk=_commitPageMarks(next);
   if(savedOk)notice(result=='save'?'حُفظت إشارة الصفحة':'حُذفت الإشارة');
   return savedOk;
 }
 Future<void> showPageMarks()async{
   String query='',filter='all';bool currentOnly=false;
   final result=await showDialog<Map<String,Object?>>(context:studioContext,builder:(d)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
     final shown=pageMarks.where((m){
       if(currentOnly&&m['book']!=bookId)return false;
       if(filter!='all'&&m['color']!=filter)return false;
       return norm("${str(byId[m['book']]?['book_name'])} ${m['label']} ${m['note']} ${m['book']}-${m['page']}").contains(norm(query.trim()));
     }).toList();
     return AlertDialog(title:Text('إشارات الصفحات (${pageMarks.length})'),content:SizedBox(width:760,height:520,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       TextField(autofocus:true,decoration:const InputDecoration(hintText:'ابحث باسم الكتاب أو الملاحظة أو المعرف',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>query=v)),
       Wrap(spacing:6,runSpacing:4,children:[FilterChip(label:const Text('الكتاب الحالي'),selected:currentOnly,onSelected:bookId==null?null:(v)=>change(()=>currentOnly=v)),ChoiceChip(label:const Text('كل الألوان'),selected:filter=='all',onSelected:(_)=>change(()=>filter='all')),for(final e in studioMarkColors.entries)ChoiceChip(avatar:Icon(Icons.circle,color:e.value,size:13),label:Text(studioMarkLabels[e.key]!),selected:filter==e.key,onSelected:(_)=>change(()=>filter=e.key))]),
       const Divider(),
       Expanded(child:shown.isEmpty?const Center(child:Text('لا توجد إشارات مطابقة')):ListView.separated(itemCount:shown.length,separatorBuilder:(_,__)=>const Divider(height:1),itemBuilder:(_,i){
         final m=shown[i],book=byId[m['book']];
         final title=str(book?['book_name']),label=str(m['label']),note=str(m['note']);
         final ref='$title · معرف ${m['book']}-${m['page']}';
         return ListTile(leading:Icon(Icons.bookmark,color:studioMarkColors[m['color']]),title:Text(label.isEmpty?title:label),subtitle:Text('$ref${note.isEmpty?'':'\n$note'}',maxLines:4,overflow:TextOverflow.ellipsis),onTap:book==null?null:()=>Navigator.pop(d,m),trailing:IconButton(tooltip:'تعديل الملاحظة',icon:const Icon(Icons.edit_outlined),onPressed:()async{await _editPageMark(m['book'] as int,m['page'] as int,ref,m);if(ctx.mounted)change((){});}));
       })),
     ])),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إغلاق'))]);
   })));
   if(!mounted||result==null)return;
   final book=byId[result['book']];
   if(book!=null)await openBook(book,targetPage:result['page'] as int);
 }
}
