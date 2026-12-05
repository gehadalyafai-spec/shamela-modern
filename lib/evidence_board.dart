part of 'main.dart';

List<String> studioEvidencePhrases(String text){
 final terms=<String>[],seen=<String>{};
 for(final line in text.split(RegExp(r'[\r\n]+'))){
   final phrase=line.trim();
   if(phrase.isEmpty)continue;
   if(phrase.length>240||phrase.split(RegExp(r'\s+')).length>30)throw const FormatException('العبارة تتجاوز الحد المسموح');
   if(seen.add(norm(phrase)))terms.add(phrase);
 }
 if(terms.isEmpty||terms.length>6)throw const FormatException('أدخل من عبارة إلى ست عبارات، كل واحدة في سطر');
 return terms;
}
class StudioEvidenceHit{
 StudioEvidenceHit(this.id,this.field,this.text);
 final String id,field,text;
 final phrases=<String>{};
 int bestRank=1<<30;
}
List<StudioEvidenceHit> studioMergeEvidence(Map<String,List<Map<String,String>>> byPhrase){
 final hits=<String,StudioEvidenceHit>{};
 for(final entry in byPhrase.entries){
   for(var i=0;i<entry.value.length;i++){
     final row=entry.value[i],id=row['id']!;
     studioPageKey(id);
     for(final part in studioSearchStoredParts(row)){
       final key='$id|${part.field}';
       final hit=hits.putIfAbsent(key,()=>StudioEvidenceHit(id,part.field,part.text));
       hit.phrases.add(entry.key);
       if(i+1<hit.bestRank)hit.bestRank=i+1;
     }
   }
 }
 return hits.values.toList()..sort((a,b){
   final coverage=b.phrases.length.compareTo(a.phrases.length);
   if(coverage!=0)return coverage;
   final rank=a.bestRank.compareTo(b.bestRank);
   if(rank!=0)return rank;
   final id=a.id.compareTo(b.id);
   return id==0?a.field.compareTo(b.field):id;
 });
}
extension StudioEvidenceBoard on _LibraryScreenState{
 Future<void> showEvidenceBoard({BuildContext? parent})async{
   if(!researchReady||!scopedReady){notice('محرك البحث غير جاهز');return;}
   String input='',bookInput='',error='',field='both';
   bool busy=false,complete=false;
   StudioSearchCancellation? token;
   var hits=<StudioEvidenceHit>[];
   final totals=<String,int>{};
   try{
     await showDialog<void>(context:parent??studioContext,barrierDismissible:false,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
       Future<void> run()async{
         if(busy)return;
         List<String> phrases;
         Set<int>? scope;
         try{
           phrases=studioEvidencePhrases(input);
           scope=auditScopeIds(bookInput);
           if(scope!=null&&scope.any((id)=>!byId.containsKey(id)))throw const FormatException('يتضمن النطاق كتابًا غير موجود');
         }catch(ex){change(()=>error='$ex');return;}
         final requestedField=field;
         final cancellation=StudioSearchCancellation();token=cancellation;
         final collected=<String,List<Map<String,String>>>{};
         change((){busy=true;complete=false;hits=[];totals.clear();error='';});
         try{
           String? version;
           for(final phrase in phrases){
             cancellation.check();
             final response=await cursorResearch(term:phrase,mode:'phrase',field:requestedField,exclude:'',books:scope,cursor:'',version:version??'',offset:0,cancellation:cancellation);
             if(version!=null&&version!=response.version)throw const FormatException('تغير الفهرس أثناء البحث؛ أعد المحاولة');
             version=response.version;
             if(!ctx.mounted)return;
             collected[phrase]=response.rows;
             change((){totals[phrase]=response.total;hits=studioMergeEvidence(collected);});
           }
           if(ctx.mounted)change(()=>complete=true);
         }catch(ex){if(ctx.mounted)change(()=>error='البحث غير مكتمل: $ex');}
         finally{if(ctx.mounted)change(()=>busy=false);}
       }
       return PopScope(canPop:!busy,child:Dialog.fullscreen(child:Scaffold(appBar:AppBar(title:const Text('لوحة الأدلة متعددة العبارات'),leading:IconButton(onPressed:busy?null:()=>Navigator.pop(ctx),icon:const Icon(Icons.close))),body:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
         const Text('بحث لفظي محلي في أول صفحة نتائج لكل عبارة. يجمع الشواهد بحسب المعرف والحقل، ويرتبها حسب عدد العبارات المطابقة. لا يولّد أحكامًا أو أجوبة شرعية.'),
         TextFormField(enabled:!busy,initialValue:input,maxLines:4,decoration:const InputDecoration(labelText:'عبارات البحث، واحدة في كل سطر (حتى ٦)'),onChanged:(v)=>input=v),
         Wrap(spacing:10,runSpacing:8,crossAxisAlignment:WrapCrossAlignment.center,children:[
           SizedBox(width:260,child:TextFormField(enabled:!busy,initialValue:bookInput,decoration:const InputDecoration(labelText:'معرفات الكتب (اختياري)'),onChanged:(v)=>bookInput=v)),
           DropdownButton<String>(value:field,items:const [DropdownMenuItem(value:'both',child:Text('المتن والحواشي')),DropdownMenuItem(value:'body',child:Text('المتن')),DropdownMenuItem(value:'foot',child:Text('الحواشي'))],onChanged:busy?null:(v){if(v!=null)change(()=>field=v);}),
           FilledButton.icon(onPressed:busy?null:run,icon:const Icon(Icons.search),label:const Text('جمع الشواهد')),
           TextButton(onPressed:busy?()=>token?.cancel():null,child:const Text('إلغاء')),
           TextButton.icon(onPressed:busy||hits.isEmpty?null:()=>Clipboard.setData(ClipboardData(text:['شواهد من الفهرس المحلي · ${complete?'اكتملت الدفعة المحدودة':'دفعة جزئية'}',for(final hit in hits)'${str(byId[studioPageKey(hit.id).book]?['book_name'])} · ${hit.id} · ${studioSearchFieldLabel(hit.field)}\n${hit.text}\nhttps://shamela.ws/book/${studioPageKey(hit.id).book}/${studioPageKey(hit.id).page}'].join('\n\n'))),icon:const Icon(Icons.copy),label:const Text('نسخ الشواهد مع المصادر')),
         ]),
         if(busy)const LinearProgressIndicator(),
         if(error.isNotEmpty)SelectableText(error),
         Text('الشواهد المعروضة: ${hits.length} · ${complete?'دفعة مكتملة ضمن الحد':'دفعة غير مكتملة'}'),
         if(totals.isNotEmpty)Text(totals.entries.map((e)=>'${e.key}: ${e.value} وثيقة').join(' · '),maxLines:2,overflow:TextOverflow.ellipsis),
         const Divider(),
         Expanded(child:ListView.builder(itemCount:hits.length,itemBuilder:(_,i){
           final hit=hits[i],id=studioPageKey(hit.id),book=byId[id.book];
           return ListTile(title:Text('${str(book?['book_name']??hit.id)} · ${studioSearchFieldLabel(hit.field)}'),subtitle:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
             Text('${hit.id} · ${hit.phrases.join(' / ')}'),
             Text(hit.text,maxLines:4,overflow:TextOverflow.ellipsis),
           ]),trailing:IconButton(tooltip:'معاينة الحقل الأصلي',onPressed:busy||book==null?null:()=>previewHit(ctx,book,id.page,pageMeta(id.book,id.page),hit.phrases.first,matchedField:hit.field),icon:const Icon(Icons.visibility_outlined)));
         })),
       ])))));
     })));
   }finally{token?.cancel();}
 }
}
