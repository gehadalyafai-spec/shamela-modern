part of 'main.dart';

// Read-only review of exported audits. An absent issue is not proof of repair.
const studioIssueFields=<String,String>{
 'missing_ids':'missing_documents',
 'duplicate_ids':'duplicate_page_ids',
 'empty_ids':'empty',
 'foot_only_ids':'foot_only',
};
const studioIssueLabels=<String,String>{
 'missing_ids':'وثائق مفقودة',
 'duplicate_ids':'معرفات مكررة',
 'empty_ids':'الحقلان فارغان',
 'foot_only_ids':'متن فارغ وحقل foot موجود',
};
Map<String,dynamic> studioReadIntegrityReport(String content){
 if(content.length>32000000)throw const FormatException('التقرير يتجاوز الحد الآمن للقراءة');
 final decoded=jsonDecode(content);
 if(decoded is! Map<String,dynamic>||!{'shamela-integrity-v6','shamela-integrity-v7','shamela-integrity-v8'}.contains(decoded['format'])||decoded['books'] is! List||decoded['categories'] is! List||decoded['deep'] is! bool||decoded['complete'] is! bool||decoded['scope'] is! String)throw const FormatException('يتطلب تقرير سلامة V6 أو V7 أو V8');
 studioAuditBookMap(decoded);
 return decoded;
}
Map<int,Map<String,dynamic>> studioAuditBookMap(Map<String,dynamic> report){
 final list=report['books'];
 if(list is! List||list.length>150000)throw const FormatException('قائمة الكتب غير صالحة');
 final result=<int,Map<String,dynamic>>{};
 for(final row in list){
   if(row is! Map<String,dynamic>||row['id'] is! int)throw const FormatException('معرف كتاب غير صالح');
   final id=row['id'] as int;
   if(id<=0)continue; // Invalid catalog entries are not comparable by ID.
   if(result.containsKey(id))throw const FormatException('معرف كتاب مكرر في التقرير');
   result[id]=row;
 }
 return result;
}
Set<String>? studioAuditIssueSet(Map<String,dynamic> row,String field){
 final raw=row[field],count=row[studioIssueFields[field]];
 if(raw is! List||count is! int||count<0||raw.length!=count)return null;
 final ids=<String>{};
 for(final value in raw){
   if(value is! String)return null;
   try{if(studioPageKey(value).book!=row['id'])return null;}on StudioAliasException{return null;}
   if(!ids.add(value))return null;
 }
 return ids;
}
bool studioAuditBookComplete(Map<String,dynamic> row){
 final pages=row['pages'],checked=row['checked'],missing=row['missing_documents'],duplicate=row['duplicate_page_ids'];
 return row['status']=='ok'&&pages is int&&pages>0&&checked is int&&checked>=0&&missing is int&&missing>=0&&duplicate is int&&duplicate>=0&&row['errors']==0&&row['invalid_ids']==0&&checked+missing+duplicate==pages&&
   studioIssueFields.keys.every((f)=>studioAuditIssueSet(row,f)!=null);
}
bool studioAuditSameScope(String a,String b){
 try{
   final x=auditScopeIds(a),y=auditScopeIds(b);
   return x==null?y==null:y!=null&&x.length==y.length&&x.containsAll(y);
 }catch(_){return false;}
}
Map<String,Object?> studioCompareAuditReports(Map<String,dynamic> before,Map<String,dynamic> after){
 final a=studioAuditBookMap(before),b=studioAuditBookMap(after);
 final sameScope=studioAuditSameScope(str(before['scope']),str(after['scope']));
 final sameRoot=str(before['root']).isNotEmpty&&before['root']==after['root'];
 final comparable=sameScope&&sameRoot&&before['deep']==true&&after['deep']==true&&before['complete']==true&&after['complete']==true;
 final changes=<Map<String,Object?>>[],skipped=<int>[];
 var matched=0;
 for(final id in a.keys.where(b.containsKey)){
   final old=a[id]!,now=b[id]!;
   // Page count changes can hide removed/replaced pages. Do not classify them
   // as resolved even when the overall report says complete.
   if(!comparable||!studioAuditBookComplete(old)||!studioAuditBookComplete(now)||old['pages']!=now['pages']){
     skipped.add(id);continue;
   }
   matched++;
   for(final field in studioIssueFields.keys){
     final x=studioAuditIssueSet(old,field)!,y=studioAuditIssueSet(now,field)!;
     final absent=x.difference(y).toList()..sort(),added=y.difference(x).toList()..sort();
     if(absent.isNotEmpty||added.isNotEmpty)changes.add({'book_id':id,'book_name':str(now['name']),'kind':field,'no_longer_reported':absent,'newly_reported':added,'persisting_count':x.intersection(y).length});
   }
 }
 // Inventory changes mean only presence in the exported report.
 final removed=a.keys.where((id)=>!b.containsKey(id)).toList()..sort(),added=b.keys.where((id)=>!a.containsKey(id)).toList()..sort();
 Map<String,String> categoryNames(Map<String,dynamic> report){
   final names=<String,String>{};
   for(final c in report['categories'] as List){
     if(c is Map&&c['id']!=null)names[str(c['id'])]=str(c['name']);
   }
   return names;
 }
 final ca=categoryNames(before),cb=categoryNames(after);
 return {'format':'shamela-audit-comparison-v1','same_scope':sameScope,'same_root':sameRoot,'page_comparison_enabled':comparable,
   'comparable_books':matched,'skipped_books':skipped,'books_only_before':removed,'books_only_after':added,
   'categories_only_before':[for(final key in ca.keys)if(!cb.containsKey(key)){'id':key,'name':ca[key]}],
   'categories_only_after':[for(final key in cb.keys)if(!ca.containsKey(key)){'id':key,'name':cb[key]}],
   'category_renames':[for(final key in ca.keys)if(cb.containsKey(key)&&ca[key]!=cb[key]){'id':key,'before':ca[key],'after':cb[key]}],
   'changes':changes,'note':'No longer reported is not proof of repair; exact page identity, source edition and printed content still require verification.'};
}
Map<String,Object?> studioBuildReviewPlan(Map<String,dynamic> report){
 final books=studioAuditBookMap(report),tasks=<Map<String,Object?>>[];
 const actions={
   'missing_ids':'استرجع الموضع من المصدر المرجعي وتحقق من alias قبل اقتراح إصلاح في نسخة منفصلة.',
   'duplicate_ids':'راجع جميع الوثائق المطابقة ولا تختر وثيقة عشوائيًا.',
   'empty_ids':'افحص النص والصور والطبعة قبل اعتبار الصفحة ناقصة.',
   'foot_only_ids':'اعرض الحقل كما هو؛ لا تنقل محتواه إلى المتن دون مراجعة.',
 };
 for(final entry in books.entries){
   final row=entry.value,id=entry.key,name=str(row['name']);
   if(row['status']!='ok')tasks.add({'book_id':id,'book_name':name,'kind':'book_status','status':row['status'],'action':'راجع ملف الكتاب أو نطاق الفحص، وأعد التدقيق.'});
   for(final field in studioIssueFields.keys){
     final ids=studioAuditIssueSet(row,field);
     if(ids==null){
       final count=row[studioIssueFields[field]];
       if(count is int&&count>0)tasks.add({'book_id':id,'book_name':name,'kind':field,'count':count,'ids_available':false,'action':'أعد الفحص لتحديد المعرفات بدقة.'});
     }else if(ids.isNotEmpty){
       tasks.add({'book_id':id,'book_name':name,'kind':field,'count':ids.length,'ids_available':true,'page_ids':ids.toList()..sort(),'action':actions[field]});
     }
   }
   for(final field in ['alias_errors','private_use_pages','replacement_pages','invalid_ids','errors']){
     final count=row[field];
     if(count is int&&count>0)tasks.add({'book_id':id,'book_name':name,'kind':field,'count':count,'action':'راجع دليل الخلل في التقرير الأصلي، ثم أعد فحص المواضع دون تعديل المصدر.'});
   }
 }
 return {'format':'shamela-review-plan-v1','source_scope':report['scope'],'source_complete':report['complete'],'source_deep':report['deep'],'read_only':true,'task_groups':tasks.length,'tasks':tasks};
}

Future<void> studioShowIntegrityReview(BuildContext parent,{Map<String,Object?>? current})async{
 Map<String,dynamic>? before,after=current==null?null:Map<String,dynamic>.from(current);
 Map<String,Object?>? output;
 var busy=false,message='',kind='';
 await showDialog<void>(context:parent,barrierDismissible:false,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
   Future<void> load(bool first)async{
     if(busy)return;
     change(()=>busy=true);
     try{
       final file=await fs.openFile(acceptedTypeGroups:const [fs.XTypeGroup(label:'JSON',extensions:['json'])]);
       if(file==null||!ctx.mounted)return;
       if(await file.length()>32000000)throw const FormatException('التقرير كبير جدًا');
       final result=studioReadIntegrityReport(await file.readAsString());
       if(!ctx.mounted)return;
       change((){if(first){before=result;}else{after=result;}output=null;message='تم تحميل التقرير';});
     }catch(ex){if(ctx.mounted)change(()=>message='$ex');}
     finally{if(ctx.mounted)change(()=>busy=false);}
   }
   void compute(bool comparison){
     try{
       final result=comparison?studioCompareAuditReports(before!,after!):studioBuildReviewPlan(after!);
       change((){output=result;kind=comparison?'comparison':'plan';message='';});
     }catch(ex){change(()=>message='$ex');}
   }
   Future<void> save()async{
     final data=output;if(data==null||busy)return;
     change(()=>busy=true);
     try{
       final target=await fs.getSaveLocation(suggestedName:kind=='comparison'?'Shamela-audit-comparison.json':'Shamela-review-plan.json',acceptedTypeGroups:const [fs.XTypeGroup(label:'JSON',extensions:['json'])]);
       if(target==null||!ctx.mounted)return;
       final file=File(target.path);await file.create(exclusive:true);
       await file.writeAsString(const JsonEncoder.withIndent('  ').convert(data),flush:true);
       if(ctx.mounted)change(()=>message='حُفظ الملف: ${file.path}');
     }catch(ex){if(ctx.mounted)change(()=>message='$ex');}
     finally{if(ctx.mounted)change(()=>busy=false);}
   }
   final data=output;
   final rows=data==null?const <dynamic>[]:((data[kind=='comparison'?'changes':'tasks'] as List?)??const []);
   String description(Map<String,dynamic>? r)=>r==null?'لم يُحمّل':'نطاق ${r['scope']} · ${(r['books'] as List).length} كتابًا · ${r['complete']==true?'مكتمل':'غير مكتمل'}';
   return PopScope(canPop:!busy,child:Dialog.fullscreen(child:Scaffold(appBar:AppBar(title:const Text('مراجعة تقارير السلامة'),leading:IconButton(onPressed:busy?null:()=>Navigator.pop(ctx),icon:const Icon(Icons.close))),body:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     const Text('أداة قراءة فقط. مقارنة الصفحات تتطلب تقريرين عميقين مكتملين من نفس المسار والنطاق، مع اكتمال بيانات كل كتاب وثبات عدد صفحاته. لا تثبت اختفاء الخلل من المصدر.'),
     ListTile(title:const Text('التقرير السابق'),subtitle:Text(description(before)),trailing:OutlinedButton(onPressed:busy?null:()=>load(true),child:const Text('تحميل'))),
     ListTile(title:const Text('التقرير اللاحق أو الحالي'),subtitle:Text(description(after)),trailing:OutlinedButton(onPressed:busy?null:()=>load(false),child:const Text('تحميل'))),
     Wrap(spacing:8,runSpacing:8,children:[
       FilledButton.icon(onPressed:busy||before==null||after==null?null:()=>compute(true),icon:const Icon(Icons.compare_arrows),label:const Text('مقارنة التقريرين')),
       OutlinedButton.icon(onPressed:busy||after==null?null:()=>compute(false),icon:const Icon(Icons.checklist),label:const Text('إنشاء خطة مراجعة')),
       TextButton.icon(onPressed:busy||data==null?null:save,icon:const Icon(Icons.save_alt),label:const Text('تصدير JSON')),
     ]),
     if(busy)const LinearProgressIndicator(),
     if(message.isNotEmpty)SelectableText(message),
     if(data!=null&&kind=='comparison')...[
       Text(data['page_comparison_enabled']==true?'شروط المقارنة العامة متوافقة':'شروط المقارنة غير متوافقة؛ لم تُقارن مشكلات الصفحات'),
       Text('كتب قابلة للمقارنة: ${data['comparable_books']} · مستبعدة: ${(data['skipped_books'] as List).length}'),
       Text('كتب في السابق فقط: ${(data['books_only_before'] as List).length} · في اللاحق فقط: ${(data['books_only_after'] as List).length}'),
       Text('أقسام في السابق فقط: ${(data['categories_only_before'] as List).length} · في اللاحق فقط: ${(data['categories_only_after'] as List).length} · تغير الاسم: ${(data['category_renames'] as List).length}'),
     ],
     if(data!=null&&kind=='plan')Text('مجموعات المراجعة: ${data['task_groups']} · لا توجد أوامر إصلاح تلقائي'),
     const Divider(),
     Expanded(child:rows.isEmpty?const Center(child:Text('لا توجد مجموعات معروضة')):ListView.builder(itemCount:rows.length,itemBuilder:(_,i){
       final row=rows[i] as Map;
       final title='${row['book_name']} · ${studioIssueLabels[row['kind']]??row['kind']}';
       final details=kind=='comparison'?'اختفت من التقرير: ${(row['no_longer_reported'] as List).length} · ظهرت: ${(row['newly_reported'] as List).length} · مستمرة: ${row['persisting_count']}':'${row['count']??row['status']??''} · ${row['action']}';
       return ListTile(title:Text(title),subtitle:Text(details),trailing:IconButton(tooltip:'نسخ تفاصيل المجموعة',onPressed:()=>Clipboard.setData(ClipboardData(text:const JsonEncoder.withIndent('  ').convert(row))),icon:const Icon(Icons.copy)));
     })),
   ])))));
 })));
}
