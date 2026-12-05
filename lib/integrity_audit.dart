part of 'main.dart';

// The official book database can point a page at another book/page via alias.
// Keep the requested page identity distinct from the final stored document.
class StudioAliasException implements Exception {
 const StudioAliasException(this.message);
 final String message;
 @override String toString()=> 'تعذر تتبع رابط الصفحة: $message';
}
({int book,int page}) studioPageKey(String key){
 if(!RegExp(r'^[1-9]\d*-[1-9]\d*$').hasMatch(key))throw StudioAliasException('معرف غير صالح: $key');
 final parts=key.split('-');
 final book=int.tryParse(parts[0]),page=int.tryParse(parts[1]);
 if(book==null||page==null||book<=0||page<=0)throw StudioAliasException('معرف غير صالح: $key');
 return (book:book,page:page);
}
String studioResolveAlias(String key,String? Function(String) next,{List<String>? trace}){
 final visited=<String>{};
 var current=key;
 for(var hop=0;hop<=32;hop++){
   trace?.add(current);
   studioPageKey(current);
   if(!visited.add(current))throw StudioAliasException('رابط دائري عند $current');
   final target=next(current);
   if(target==null)return current;
   current=target;
 }
 throw StudioAliasException('تجاوز الحد الآمن لسلسلة الروابط: $key');
}
typedef StudioAliasBook=({Set<int> pages,Map<int,String> links,Map<int,String> invalid});
class StudioAliasResolver{
 StudioAliasResolver(this.bookPath);
 final String Function(int) bookPath;
 final _books=<int,StudioAliasBook>{};
 StudioAliasBook _load(int id){
   final cached=_books.remove(id);
   if(cached!=null){_books[id]=cached;return cached;}
   final file=bookPath(id);
   if(!File(file).existsSync())throw StudioAliasException('ملف الكتاب $id غير موجود');
   final db=sqlite3.open(file,mode:OpenMode.readOnly);
   try{
     final pages=<int>{for(final row in db.select('SELECT id FROM page'))if(row['id'] is int)row['id'] as int};
     final links=<int,String>{},invalid=<int,String>{};
     if(db.select("SELECT name FROM sqlite_master WHERE type='table' AND name='alias'").isNotEmpty){
       for(final row in db.select('SELECT this_id, book_id, page_id FROM alias')){
         final from=row['this_id'],book=row['book_id'],page=row['page_id'];
         // Do not follow an alias row whose source is absent from page.
         // Record addressable orphan rows to block unsafe terminal fallback.
         if(from is! int||from<=0)continue;
         if(!pages.contains(from)){
           invalid[from]='رابط بلا سجل صفحة في جدول page: $id-$from';
           continue;
         }
         if(book is! int||page is! int||book<=0||page<=0||links.containsKey(from)||invalid.containsKey(from)){
           links.remove(from);
           invalid[from]='سجل alias غير صالح أو مكرر للموضع $id-$from (book_id=$book, page_id=$page)';
           continue;
         }
         links[from]='$book-$page';
       }
     }
     final result=(pages:pages,links:links,invalid:invalid);
     _books[id]=result;
     if(_books.length>48)_books.remove(_books.keys.first);
     return result;
   }finally{db.dispose();}
 }
 /// A terminal ID reached by an explicit alias may lack a page row.
 /// This only nominates a candidate: callers still require one exact Lucene
 /// document with the matching stored ID. Never infer a neighboring page.
 String resolve(String key,{List<String>? trace,List<String>? indexOnlyTargets})=>studioResolveAlias(key,(current){
   final p=studioPageKey(current),b=_load(p.book);
   final fault=b.invalid[p.page];
   if(fault!=null)throw StudioAliasException(fault);
   if(!b.pages.contains(p.page)){
     if(current==key)throw StudioAliasException('الموضع $current غير مسجل في جدول page');
     indexOnlyTargets?.add(current);
     return null;
   }
   return b.links[p.page];
 },trace:trace);
 /// Returns null for books without alias rows or without a local book file.
 /// Source candidates are exact IDs, never all pages of a source book.
 ({Map<String,List<String>> bySource,int skipped})? searchScope(int id,{bool includeDirect=false}){
   if(!File(bookPath(id)).existsSync())return null;
   final b=_load(id);
   if(!includeDirect&&b.links.isEmpty&&b.invalid.isEmpty)return null;
   if(b.pages.length>250000)throw const FormatException('نطاق الكتاب يتجاوز الحد الآمن للبحث المرتبط');
   final bySource=<String,List<String>>{};
   var skipped=0;
   final ordered=b.pages.toList()..sort();
   for(final page in ordered){
     final key='$id-$page';
     try{
       final source=resolve(key);
       (bySource[source]??=[]).add(key);
     }on StudioAliasException{skipped++;}
   }
   return (bySource:bySource,skipped:skipped);
 }
 bool hasLink(String key){
   final p=studioPageKey(key),b=_load(p.book);
   return b.links.containsKey(p.page)||b.invalid.containsKey(p.page);
 }
 String? directLink(String key){
   final p=studioPageKey(key),b=_load(p.book);
   return b.links[p.page];
 }
}

/// Classifies raw stored fields, without treating footnotes as verified body text.
String auditPageKind(String body,String foot){
 if(body.trim().isNotEmpty)return 'body';
 if(foot.trim().isNotEmpty)return 'foot_only';
 return 'empty';
}
/// Fixed excerpts retrieved from the Shamela connector; no runtime network.
class StudioReferenceSample {
 const StudioReferenceSample(this.key,this.printedPage,this.field,this.anchors,{this.otherFieldEmpty=true});
 final String key,printedPage,field;
 final List<String> anchors;
 final bool? otherFieldEmpty;
 String get url {final p=studioPageKey(key);return 'https://shamela.ws/book/${p.book}/${p.page}';}
}
const studioReferenceSamples=<StudioReferenceSample>[
 StudioReferenceSample('23606-347','360','body',[
   'بسم الله الرحمن الرحيم',
   'وهذه خمسة أشياء: مدخل الصدق، ومخرج الصدق، ولسان الصدق، وقدم الصدق، ومقعد الصدق',
 ]),
 StudioReferenceSample('30100-5','9','foot',[
   'الفصل الأول دراسة الكتاب','الحالة السياسية والعلمية',
   'شهد العالم الإسلامي عامة والعراق خاصة فاجعة',
 ]),
 StudioReferenceSample('30100-6','10','foot',[
   'أعانهم على ذلك خيانة، وحقد دفين، مع ضعف في أواصر الأمة',
   'دخل التتار العراق، وقتلوا الخليفة المستعصم بالله',
 ]),
 StudioReferenceSample('13012-2178','2/290','body',['الفقه يدور على خمسة أحاديث','إنما الأعمال بالنيات'],otherFieldEmpty:null),
 StudioReferenceSample('13012-2179','2/290','body',['يدخل هذا الحديث','في سبعين بابا من الفقه'],otherFieldEmpty:null),
 StudioReferenceSample('17350-86','1/18','body',['الفقه يدور على خمسة أحاديث','لا ضرر ولا ضرار'],otherFieldEmpty:null),
 StudioReferenceSample('17350-87','1/19','body',['يدخل هذا الحديث في سبعين بابا من الفقه','يستحبون استفتاح المصنفات بهذا الحديث'],otherFieldEmpty:null),
 StudioReferenceSample('4268-57','1/63','body',['الفقه يدور على خمسة أحاديث','الدين النصيحة'],otherFieldEmpty:null),
 StudioReferenceSample('4268-58','1/64','body',['الأعمال صحيحة','الأعمال الشرعية المفتقرة إلى النية'],otherFieldEmpty:null),
 StudioReferenceSample('199-1361','2/630','body',['فهذه خمسة أشياء','مدخل الصدق ومخرج الصدق'],otherFieldEmpty:null),
 StudioReferenceSample('9856-1576','3/400','body',['فأعلى مراتب الصدق مرتبة الصديقية','كمال الانقياد للرسول'],otherFieldEmpty:null),
];
// Normalize only comparison copies, never the stored source.
String studioReferenceNormalize(String plain)=>norm(studioReadingDisplay(plain,expandHonorifics:true))
 // Quotes are separators too: keep word boundaries without changing source.
 .replaceAll(RegExp(r'[\s،؛:!?؟.,«»()\[\]{}﴿﴾_\-–—*\u0022\u0027\u2018-\u201F\u2039\u203A\u2026]+'),' ').trim();
bool studioReferenceHasAnchors(String plain,List<String> anchors){
 final text=' ${studioReferenceNormalize(plain)} ';
 return anchors.isNotEmpty&&anchors.every((anchor){
   final normalized=studioReferenceNormalize(anchor);
   return normalized.isNotEmpty&&text.contains(' $normalized ');
 });
}
Map<String,Object?> studioCompareReference(StudioReferenceSample sample,String rawBody,String rawFoot){
 final body=readableText(rawBody),foot=readableText(rawFoot);
 final expected=sample.field=='body'?body:foot,other=sample.field=='body'?foot:body;
 final anchorResults=<Map<String,Object?>>[
   for(final anchor in sample.anchors){
     'anchor':anchor,
     'expected_field_match':studioReferenceHasAnchors(expected,[anchor]),
     'other_field_match':studioReferenceHasAnchors(other,[anchor]),
   }
 ];
 final expectedMatch=anchorResults.isNotEmpty&&anchorResults.every((r)=>r['expected_field_match']==true);
 final otherMatch=anchorResults.isNotEmpty&&anchorResults.every((r)=>r['other_field_match']==true);
 final kind=auditPageKind(body,foot);
 final status=expectedMatch
   ?(sample.otherFieldEmpty==null||sample.otherFieldEmpty==other.trim().isEmpty?'sample_match':'field_layout_differs')
   :otherMatch?'other_field':'sample_difference';
 return {'requested_id':sample.key,'printed_page':sample.printedPage,'url':sample.url,
   'reference_field':sample.field,'reference_other_field_empty':sample.otherFieldEmpty,
   'anchors':sample.anchors,'anchor_results':anchorResults,'raw_kind':auditPageKind(rawBody,rawFoot),'visible_kind':kind,
   'expected_field_match':expectedMatch,'other_field_match':otherMatch,'status':status};
}
/// Import explicitly supplied reference data, never a URL or executable code.
List<StudioReferenceSample> studioParseReferencePack(String content){
 if(content.length>2000000)throw const FormatException('حزمة مرجعية كبيرة جدًا');
 final data=jsonDecode(content);
 if(data is! Map||data['format']!='shamela-reference-pack-v1'||data['samples'] is! List)throw const FormatException('صيغة الحزمة غير معروفة');
 final rows=data['samples'] as List;
 if(rows.isEmpty||rows.length>500)throw const FormatException('الحد من ١ إلى ٥٠٠ عينة');
 final seen=<String>{},out=<StudioReferenceSample>[];
 for(final row in rows){
   if(row is! Map)throw const FormatException('سجل مرجعي غير صالح');
   final key=row['id'],page=row['printed_page'],field=row['field'],anchors=row['anchors'],other=row['other_field_empty'];
   if(key is! String||page is! String||page.trim().isEmpty||page.length>80||
      (field!='body'&&field!='foot')||anchors is! List||anchors.isEmpty||anchors.length>8||
      (other!=null&&other is! bool))throw const FormatException('حقول العينة غير صالحة');
   try{studioPageKey(key);}on StudioAliasException{throw const FormatException('معرف عينة غير صالح');}
   if(!seen.add(key))throw const FormatException('معرف عينة مكرر');
   final phrases=<String>[];
   for(final anchor in anchors){
     if(anchor is! String||anchor.length>500||studioReferenceNormalize(anchor).length<8)throw const FormatException('عبارة مرجعية غير صالحة');
     phrases.add(anchor);
   }
   out.add(StudioReferenceSample(key,page,field as String,List.unmodifiable(phrases),otherFieldEmpty:other as bool?));
 }
 return List.unmodifiable(out);
}
Map<String,Object?> studioReferencePack(List<StudioReferenceSample> samples)=>{'format':'shamela-reference-pack-v1','samples':[for(final s in samples){'id':s.key,'printed_page':s.printedPage,'field':s.field,'anchors':s.anchors,'other_field_empty':s.otherFieldEmpty}]};

/// Bounded diagnostic handoff: no local text, paths or personal data.
Map<String,Object?> studioReferenceRequests(List<AuditBookResult> books,{int limit=500,int offset=0}){
 if(limit<1||limit>500)throw ArgumentError.value(limit);
 if(offset<0)throw ArgumentError.value(offset);
 final rows=<Map<String,Object?>>[],seen=<String>{};
 var candidates=0;
 for(final b in books){
   for(final group in [('missing_document',b.missingIds),('duplicate_document',b.duplicateIds),('empty',b.emptyIds),('foot_only',b.footOnlyIds)]){
     for(final id in group.$2){
       if(!seen.add(id))continue;
       candidates++;
       if(candidates<=offset||rows.length>=limit)continue;
       final p=studioPageKey(id);
       rows.add({'id':id,'book_id':p.book,'page_id':p.page,'reason':group.$1,'url':'https://shamela.ws/book/${p.book}/${p.page}'});
     }
   }
 }
 final next=offset+rows.length;
 return {'format':'shamela-reference-requests-v1','total_candidates':candidates,'offset':offset,'next_offset':next<candidates?next:null,'truncated':candidates>rows.length,'requests':rows};
}
String studioReferenceStatus(Object? value)=>switch(value){
 'sample_match'=>'العينة متوافقة',
 'field_layout_differs'=>'النص موجود لكن توزيع الحقول مختلف',
 'other_field'=>'العينة موجودة في الحقل الآخر',
 'sample_difference'=>'العينة مختلفة أو غير موجودة',
 'missing_book'=>'ملف الكتاب غير موجود محليًا',
 'error'=>'تعذر التحقق',
 _=>'غير مفحوص',
};
Set<int>? auditScopeIds(String input){
 final value=input.trim();
 if(value.isEmpty||value=='all')return null;
 final ids=<int>{};
 for(final token in value.split(RegExp(r'[,،\s]+'))){
   final id=int.tryParse(token);
   if(id==null||id<=0||!RegExp(r'^\d+$').hasMatch(token))throw const FormatException('اكتب معرفات كتب صحيحة مفصولة بفواصل');
   ids.add(id);
 }
 return ids;
}
bool auditPrivateUse(int cp)=>(cp>=0xe000&&cp<=0xf8ff)||(cp>=0xf0000&&cp<=0xffffd)||(cp>=0x100000&&cp<=0x10fffd);
class AuditBookResult{
 AuditBookResult(this.id,this.name,this.category);
 final int id;
 final String name;
 final Object? category;
 int pages=0,checked=0,body=0,footOnly=0,empty=0,errors=0,privateUse=0,replacement=0,invalidIds=0,missing=0,duplicate=0;
 final emptyIds=<String>[],footOnlyIds=<String>[],missingIds=<String>[],duplicateIds=<String>[];
 int aliasLinks=0,aliasResolved=0,aliasErrors=0,indexOnlyResolved=0;
 final indexOnlyAttempts=<Map<String,Object?>>[];
 int get attempted=>checked+missing+duplicate+errors;
 String status='pending',detail='';
 final samples=<String>[];
 final aliasFailures=<Map<String,Object?>>[];
 void sample(String value){if(samples.length<12)samples.add(value);}
 void accept(String key,String rawBody,String rawFoot){
   checked++;
   switch(auditPageKind(rawBody,rawFoot)){
     case 'body':body++;break;
     case 'foot_only':footOnly++;footOnlyIds.add(key);sample('$key foot_only');break;
     default:empty++;emptyIds.add(key);sample('$key empty');
   }
   var private=false,replaced=false;
   for(final cp in rawBody.runes.followedBy(rawFoot.runes)){if(auditPrivateUse(cp))private=true;if(cp==0xfffd)replaced=true;}
   if(private){privateUse++;sample('$key private_use');}
   if(replaced){replacement++;sample('$key replacement');}
 }
 void recordAliasFailure(String key,List<String> trace,Object error){
   errors++;aliasErrors++;
   aliasFailures.add({'requested_id':key,'trace':List<String>.of(trace),'error':'$error'});
   sample('$key $error');
 }
 void recordCountFailure(StudioExactPageCountException failure){
   if(failure.count==0){missing++;missingIds.add(failure.id);}
   else{duplicate++;duplicateIds.add(failure.id);}
 }
 String get indexCoverage{
   if(attempted==0)return 'not_checked';
   if(errors>0||attempted!=pages||invalidIds>0)return 'incomplete_check';
   if(duplicate>0)return 'duplicate_ids';
   if(missing==pages&&pages>0)return 'no_documents';
   if(missing>0)return 'partial_documents';
   return 'all_ids_found';
 }
 String get coverageLabel=>switch(indexCoverage){
   'not_checked'=>'النصوص لم تُفحص',
   'incomplete_check'=>'فحص النصوص غير مكتمل',
   'duplicate_ids'=>'معرفات مكررة',
   'no_documents'=>'لا توجد وثائق مطابقة',
   'partial_documents'=>'تغطية الفهرس جزئية',
   _=>empty>0||footOnly>0?'المواضع قابلة للاسترجاع مع ملاحظات على الحقول':'جميع المواضع قابلة للاسترجاع',
 };
 bool get flagged=>status!='ok'||footOnly+empty+errors+privateUse+replacement+invalidIds+missing+duplicate>0;
 Map<String,Object?> toJson()=>{'id':id,'name':name,'category':category,'status':status,'index_coverage':indexCoverage,'alias_links':aliasLinks,'alias_resolved':aliasResolved,'alias_errors':aliasErrors,'alias_failures':aliasFailures,'index_only_resolved':indexOnlyResolved,'index_only_attempts':indexOnlyAttempts,'detail':detail,'pages':pages,'checked':checked,'body':body,'foot_only':footOnly,'empty':empty,'errors':errors,'private_use_pages':privateUse,'replacement_pages':replacement,'invalid_ids':invalidIds,'samples':samples,'attempted':attempted,'missing_documents':missing,'duplicate_page_ids':duplicate,'empty_ids':emptyIds,'foot_only_ids':footOnlyIds,'missing_ids':missingIds,'duplicate_ids':duplicateIds};
}

extension StudioIntegrity on _LibraryScreenState{
 Future<void> showIntegrityAudit()async{
   await showDialog<void>(context:studioContext,barrierDismissible:false,builder:(_)=>Directionality(textDirection:TextDirection.rtl,child:_IntegrityAudit(
     catalog:List.of(books),categories:List.of(categories),bookPath:bookFile,
     executable:java,arguments:bridge==null||jars==null?null:['-Xmx512m','-cp','${bridge!.path};$jars\\*','LivePageReader',path(r'database\store\page')],
     openBook: (id){final book=byId[id];if(book!=null)openBook(book);},
   )));
 }
}
class _IntegrityAudit extends StatefulWidget{
 const _IntegrityAudit({required this.catalog,required this.categories,required this.bookPath,required this.executable,required this.arguments,required this.openBook});
 final List<Map<String,Object?>> catalog,categories;
 final String Function(int) bookPath;
 final String? executable;
 final List<String>? arguments;
 final ValueChanged<int> openBook;
 @override State<_IntegrityAudit> createState()=>_IntegrityAuditState();
}
class _IntegrityAuditState extends State<_IntegrityAudit>{
 final results=<AuditBookResult>[];
 final referenceResults=<Map<String,Object?>>[];
 List<StudioReferenceSample> referenceSamples=List.of(studioReferenceSamples);
 String referenceOrigin='builtin_shamela_2026-12-05';
 String referenceStartedAt='',referenceFinishedAt='';
 bool referenceComplete=false;
 final categories=<Object?,int>{};
 StudioLiveReader? worker;
 bool busy=false,stop=false,complete=false,deep=false,issuesOnly=true,exporting=false;
 int done=0,total=0,checked=0,requestOffset=0;
 bool requestsFinished=false;
 String message='',query='',scope='all',active='',startedAt='',scannedScope='all';
 bool scannedDeep=false;
 @override void dispose(){stop=true;worker?.close();super.dispose();}
 Future<void> scan()async{
   if(busy)return;
   Set<int>? ids;
   try{
     ids=auditScopeIds(scope);
     if(ids!=null){
       final knownIds=widget.catalog.map((b)=>b['book_id']).toSet();
       final unknown=ids.where((id)=>!knownIds.contains(id)).toList();
       if(unknown.isNotEmpty)throw FormatException('معرفات غير موجودة في فهرس الكتب: ${unknown.join(', ')}');
     }
   }catch(ex){setState(()=>message='$ex');return;}
   final selectedIds=ids;
   final chosen=widget.catalog.where((b)=>selectedIds==null||selectedIds.contains(b['book_id'])).toList();
   setState((){busy=true;stop=false;complete=false;done=0;checked=0;requestOffset=0;requestsFinished=false;total=chosen.length;results.clear();categories.clear();message='';startedAt=DateTime.now().toIso8601String();scannedScope=scope;scannedDeep=deep;});
   try{
     if(deep){
       final exe=widget.executable,args=widget.arguments;
       if(exe==null||args==null)throw StateError('محرك القراءة غير جاهز');
       worker=StudioLiveReader(exe,args);
       await worker!.warm();
     }
     final known=widget.categories.map((c)=>c['category_id']).toSet();
   final aliases=StudioAliasResolver(widget.bookPath);
     for(final b in chosen){
       if(stop||!mounted)break;
       final id=b['book_id'];
       if(id is! int||id<=0){final r=AuditBookResult(0,str(b['book_name']),b['book_category']);r.status='invalid_book_id';results.add(r);done++;continue;}
       final r=AuditBookResult(id,str(b['book_name']),b['book_category']);
       results.add(r);active=r.name;
       categories.update(r.category,(n)=>n+1,ifAbsent:()=>1);
       if(!known.contains(r.category))r.detail='unknown_category';
       try{
         if(!await File(widget.bookPath(id)).exists()){r.status='missing_file';}
         else{
           final db=sqlite3.open(widget.bookPath(id),mode:OpenMode.readOnly);
           List<int> ids=[];
           try{
             final rows=db.select('SELECT id FROM page ORDER BY id');
             r.pages=rows.length;
             final seen=<int>{};
             for(final row in rows){final v=row['id'];if(v is! int||v<=0||!seen.add(v)){r.invalidIds++;}else if(deep){ids.add(v);}}
           }finally{db.dispose();}
           r.status=r.pages==0?'no_pages':r.detail.isNotEmpty?'unknown_category':'ok';
           if(deep){
             for(final pg in ids){
               if(stop||!mounted){r.status='partial';break;}
               final key='$id-$pg';
               var source=key;
               final trace=<String>[],indexOnly=<String>[];
               Map<String,Object?>? indexAttempt;
               try{
                 if(aliases.hasLink(key))r.aliasLinks++;
                 source=aliases.resolve(key,trace:trace,indexOnlyTargets:indexOnly);
                 if(indexOnly.isNotEmpty){
                   indexAttempt={'requested_id':key,'target_id':source,'trace':List<String>.of(trace),'status':'pending'};
                   r.indexOnlyAttempts.add(indexAttempt);
                 }
                 final value=await worker!.read(source);
                 if(indexAttempt!=null){
                   indexAttempt['status']='exact_document_found';
                   indexAttempt['field_kind']=auditPageKind(value.body,value.foot);
                   r.indexOnlyResolved++;
                 }
                 r.accept(key,value.body,value.foot);
                 if(source!=key){r.aliasResolved++;r.sample('$key -> $source');}
                 checked++;
               }on StudioAliasException catch(ex){
                 r.recordAliasFailure(key,trace,ex);
               }on StudioExactPageCountException catch(ex){
                 if(indexAttempt!=null)indexAttempt['status']=ex.count==0?'missing_document':'duplicate_documents';
                 r.recordCountFailure(StudioExactPageCountException(key,ex.count));
                 if(source!=key)r.sample('$key -> $source: $ex');
               }catch(ex){
                 if(indexAttempt!=null){indexAttempt['status']='request_error';indexAttempt['error']='$ex';}
                 r.errors++;r.sample('$key $ex');
                 // Transport failure closes StudioLiveReader. Stop rather than
                 // falsely mark every remaining document as missing.
                 r.status='interrupted';message='توقف الفحص العميق عند $key: $ex';stop=true;break;
               }
               if(r.attempted%128==0&&mounted){setState((){});await Future<void>.delayed(Duration.zero);}
             }
           }
         }
       }catch(ex){r.status='sqlite_error';r.detail='${r.detail} $ex';}
       if(!mounted)return;
       done++;
       if(done%16==0||stop){setState((){});await Future<void>.delayed(Duration.zero);}
     }
     complete=!stop&&done==total;
   }catch(ex){message='تعذر بدء الفحص: $ex';}
   finally{worker?.close();worker=null;if(mounted)setState((){busy=false;active='';});}
 }
 Future<void> scanReferences()async{
   if(busy||exporting)return;
   setState((){busy=true;stop=false;referenceComplete=false;referenceResults.clear();message='';referenceStartedAt=DateTime.now().toIso8601String();referenceFinishedAt='';});
   try{
     final exe=widget.executable,args=widget.arguments;
     if(exe==null||args==null)throw StateError('محرك القراءة غير جاهز');
     worker=StudioLiveReader(exe,args);
     await worker!.warm();
     final aliases=StudioAliasResolver(widget.bookPath);
     for(final sample in referenceSamples){
       if(stop||!mounted)break;
       final row=<String,Object?>{'requested_id':sample.key,'url':sample.url,'printed_page':sample.printedPage,'reference_field':sample.field};
       try{
         if(!await File(widget.bookPath(studioPageKey(sample.key).book)).exists()){
           row['status']='missing_book';
         }else{
           final source=aliases.resolve(sample.key);
           row['source_id']=source;
           final raw=await worker!.read(source);
           row.addAll(studioCompareReference(sample,raw.body,raw.foot));
         }
       }catch(ex){row['status']='error';row['error']='$ex';}
       if(!mounted)return;
       setState(()=>referenceResults.add(row));
       await Future<void>.delayed(Duration.zero);
     }
     referenceComplete=!stop&&referenceResults.length==referenceSamples.length;
     message=referenceComplete?'انتهت مراجعة العينات؛ المطابقة لا تشمل كامل الصفحات.':'لم يكتمل فحص العينات.';
   }catch(ex){message='تعذر بدء الفحص المرجعي: $ex';}
   finally{worker?.close();worker=null;referenceFinishedAt=DateTime.now().toIso8601String();if(mounted)setState(()=>busy=false);}
 }
 Map<String,Object?> report()=>{'format':'shamela-integrity-v8','reference_audit':{'source':referenceOrigin,'retrieved_date':referenceOrigin.startsWith('builtin')?'2026-12-05':null,'comparison':'normalized excerpt presence and field layout; not full text','normalization_version':2,'started':referenceStartedAt,'finished':referenceFinishedAt,'complete':referenceComplete,'expected_samples':referenceSamples.length,'reference_books':[for(final id in referenceSamples.map((s)=>studioPageKey(s.key).book).toSet()){'id':id,'catalog_present':widget.catalog.any((b)=>b['book_id']==id)}],'results':referenceResults},'root':root,'started':startedAt,'finished':DateTime.now().toIso8601String(),'scope':scannedScope,'deep':scannedDeep,'complete':complete,'catalog_records':total,'visited':done,'successful_page_reads':checked,'message':message,'categories':[for(final c in widget.categories){'id':c['category_id'],'name':c['category_name'],'records_in_scope':categories[c['category_id']]??0}],'books':results.map((r)=>r.toJson()).toList()};
 Future<void> importReferences()async{
   if(busy||exporting)return;
   setState(()=>exporting=true);
   try{
     final file=await fs.openFile(acceptedTypeGroups:const [fs.XTypeGroup(label:'JSON',extensions:['json'])]);
     if(file==null||!mounted)return;
     if(await file.length()>2000000)throw const FormatException('حزمة مرجعية كبيرة جدًا');
     final samples=studioParseReferencePack(await file.readAsString());
     if(!mounted)return;
     setState((){referenceSamples=samples;referenceOrigin='imported_unverified_pack';referenceResults.clear();referenceComplete=false;referenceStartedAt='';referenceFinishedAt='';message='استوردت ${samples.length} عينة؛ لم تُتحقق أصالة الحزمة الخارجية.';});
   }catch(ex){if(mounted)setState(()=>message='تعذر استيراد الحزمة: $ex');}
   finally{if(mounted)setState(()=>exporting=false);}
 }
 Future<void> exportReferenceData({required bool requests})async{
   if(busy||exporting)return;
   setState(()=>exporting=true);
   try{
     final data=requests?studioReferenceRequests(results,offset:requestOffset):studioReferencePack(referenceSamples);
     if(requests&&(data['requests'] as List).isEmpty){if(mounted)setState(()=>message='لا توجد طلبات في هذه الدفعة');return;}
     final target=await fs.getSaveLocation(suggestedName:requests?'Shamela-reference-requests-${requestOffset+1}.json':'Shamela-reference-pack.json',acceptedTypeGroups:const [fs.XTypeGroup(label:'JSON',extensions:['json'])]);
     if(target==null||!mounted)return;
     final file=File(target.path);await file.create(exclusive:true);
     await file.writeAsString(const JsonEncoder.withIndent('  ').convert(data),flush:true);
     if(mounted)setState((){if(requests){final next=data['next_offset'] as int?;requestsFinished=next==null;requestOffset=next??(data['total_candidates'] as int);}
       message='حُفظ الملف: ${file.path}${requests?' · طلبات مصدرة: $requestOffset من ${data['total_candidates']}':''}';});
   }catch(ex){if(mounted)setState(()=>message='تعذر التصدير: $ex');}
   finally{if(mounted)setState(()=>exporting=false);}
 }
 Future<void> export()async{
   if(busy||exporting||(results.isEmpty&&referenceResults.isEmpty))return;
   setState(()=>exporting=true);
   try{
     final dest=await fs.getSaveLocation(suggestedName:'Shamela-integrity-${DateTime.now().millisecondsSinceEpoch}.json',acceptedTypeGroups:const [fs.XTypeGroup(label:'JSON',extensions:['json'])]);
     if(dest==null||!mounted)return;
     final file=File(dest.path);await file.create(exclusive:true);
     await file.writeAsString(const JsonEncoder.withIndent('  ').convert(report()),flush:true);
     if(mounted)setState(()=>message='حُفظ التقرير: ${file.path}');
   }catch(ex){if(mounted)setState(()=>message='تعذر حفظ التقرير: $ex');}
   finally{if(mounted)setState(()=>exporting=false);}
 }
 @override Widget build(BuildContext context){
   final theme=Theme.of(context);
   final shown=results.where((r)=>(!issuesOnly||r.flagged)&&norm('${r.id} ${r.name}').contains(norm(query.trim()))).toList();
   int sum(int Function(AuditBookResult) get)=>results.fold(0,(n,r)=>n+get(r));
   return PopScope(canPop:!busy&&!exporting,child:Dialog.fullscreen(child:Scaffold(appBar:AppBar(title:const Text('مركز سلامة المكتبة'),leading:IconButton(tooltip:'إغلاق',onPressed:busy||exporting?null:()=>Navigator.pop(context),icon:const Icon(Icons.close))),body:Padding(padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     Text('تدقيق المحتوى المحلي',style:theme.textTheme.headlineSmall),
     const Text('الفحص البنيوي يراجع ملفات الكتب ومعرفات الصفحات والأقسام. الفحص العميق يتبع روابط alias الرسمية ثم يقرأ الحقول المخزنة لكل موضع في النطاق المحدد. لا يعدّل أي مصدر، ولا يثبت التطابق مع الطبعة المطبوعة.'),
     const SizedBox(height:10),
     Wrap(spacing:12,runSpacing:8,crossAxisAlignment:WrapCrossAlignment.center,children:[
       ChoiceChip(label:const Text('فحص بنيوي'),selected:!deep,onSelected:busy||exporting?null:(_)=>setState(()=>deep=false)),
       ChoiceChip(label:const Text('فحص النصوص العميق'),selected:deep,onSelected:busy||exporting?null:(_)=>setState(()=>deep=true)),
       SizedBox(width:230,child:TextField(enabled:!busy&&!exporting,decoration:const InputDecoration(labelText:'معرفات كتب، مفصولة بفواصل'),onChanged:(v)=>setState(()=>scope=v.trim().isEmpty?'all':v.trim()))),
       FilledButton.icon(onPressed:busy||exporting?null:scan,icon:const Icon(Icons.play_arrow),label:const Text('ابدأ التدقيق')),
       OutlinedButton.icon(onPressed:busy&&!stop?()=>setState(()=>stop=true):null,icon:const Icon(Icons.stop),label:const Text('إيقاف بعد الطلب الحالي')),
       OutlinedButton.icon(onPressed:busy||exporting?null:scanReferences,icon:const Icon(Icons.fact_check_outlined),label:const Text('فحص عينات الشاملة المرجعية')),
       OutlinedButton.icon(onPressed:busy||exporting?null:()=>studioShowIntegrityReview(context,current:results.isEmpty?null:report()),icon:const Icon(Icons.compare_arrows),label:const Text('مقارنة التقارير وخطة المعالجة')),
       OutlinedButton.icon(onPressed:busy||exporting?null:importReferences,icon:const Icon(Icons.file_upload_outlined),label:const Text('استيراد حزمة مرجعية')),
       TextButton(onPressed:busy||exporting?null:()=>exportReferenceData(requests:false),child:const Text('تصدير الحزمة')),
       TextButton(onPressed:busy||exporting||results.isEmpty||requestsFinished?null:()=>exportReferenceData(requests:true),child:Text('تصدير طلبات التحقق (${requestOffset+1})')),
       if(requestOffset>0)TextButton(onPressed:busy||exporting?null:()=>setState((){requestOffset=0;requestsFinished=false;}),child:const Text('إعادة التصدير من البداية')),
       TextButton(onPressed:busy||exporting||referenceOrigin.startsWith('builtin')?null:()=>setState((){referenceSamples=List.of(studioReferenceSamples);referenceOrigin='builtin_shamela_2026-12-05';referenceResults.clear();referenceComplete=false;referenceStartedAt='';referenceFinishedAt='';}),child:const Text('استعادة العينات الأصلية')),
       OutlinedButton.icon(onPressed:busy||exporting||(results.isEmpty&&referenceResults.isEmpty)?null:export,icon:const Icon(Icons.file_download_outlined),label:const Text('تصدير JSON')),
     ]),
     Padding(padding:const EdgeInsets.symmetric(vertical:4),child:Text('الفحص المرجعي: ${referenceSamples.length} عينة · ${referenceOrigin.startsWith('builtin')?'من الشاملة بتاريخ ٥ ديسمبر ٢٠٢٦':'حزمة مستوردة غير موثقة تلقائيًا'}. يعمل دون إنترنت ولا يعدّل المصادر.')),
     if(referenceResults.isNotEmpty)Text('المتوافق: ${referenceResults.where((r)=>r['status']=='sample_match').length} · مواضع تحتاج مراجعة: ${referenceResults.where((r)=>r['status']!='sample_match').length}'),
     if(referenceResults.isNotEmpty)ExpansionTile(
       title:Text('العينات المرجعية: ${referenceResults.length}/${referenceSamples.length} · المتوافقة: ${referenceResults.where((r)=>r['status']=='sample_match').length}'),
       children:[SizedBox(height:240,child:ListView(children:[for(final r in referenceResults)ListTile(dense:true,title:Text("${r['requested_id']} · ${studioReferenceStatus(r['status'])}"),subtitle:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
         SelectableText("${r['url']}\n${r['error']??r['visible_kind']??r['reference_field']}"),
         for(final anchor in (r['anchor_results'] as List? ?? const []))
           Text("${anchor['expected_field_match']==true?'✓':anchor['other_field_match']==true?'↔':'✗'} ${anchor['anchor']}",style:TextStyle(color:anchor['expected_field_match']==true?null:theme.colorScheme.error)),
       ]),trailing:IconButton(tooltip:'نسخ رابط المرجع',onPressed:()=>Clipboard.setData(ClipboardData(text:str(r['url']))),icon:const Icon(Icons.copy)))]))],
     ),
     if(deep)const Padding(padding:EdgeInsets.symmetric(vertical:6),child:Text('الفحص العميق يستمر عند غياب وثيقة أو تكرار معرفها، ويتوقف عند تعطل الاتصال بالمحرك. اترك المعرفات فارغة للفحص الشامل (قد يستغرق وقتًا طويلًا).')),
     if(total>0)LinearProgressIndicator(value:done/total),
     const SizedBox(height:8),
     Text('الكتب المعالجة: $done / $total · الصفحات المقروءة: $checked · الطلبات: ${sum((r)=>r.attempted)} · ${complete?'اكتمل النطاق':busy?'قيد الفحص':'غير مكتمل'}'),
     if(active.isNotEmpty)Text(active,maxLines:1,overflow:TextOverflow.ellipsis),
     if(message.isNotEmpty)SelectableText(message),
     const SizedBox(height:8),
     Wrap(spacing:8,runSpacing:8,children:[
       for(final item in [('ملفات مفقودة',results.where((r)=>r.status=='missing_file').length),('صفحات بلا متن ولها foot',sum((r)=>r.footOnly)),('الحقلان فارغان',sum((r)=>r.empty)),('رموز خاصة',sum((r)=>r.privateUse)),('رمز استبدال',sum((r)=>r.replacement)),('روابط صفحات',sum((r)=>r.aliasLinks)),('روابط مسترجعة',sum((r)=>r.aliasResolved)),('وجهات من الفهرس دون سجل صفحة',sum((r)=>r.indexOnlyResolved)),('روابط غير صالحة',sum((r)=>r.aliasErrors)),('مواضع غير مسترجعة',sum((r)=>r.missing)),('معرفات مكررة',sum((r)=>r.duplicate)),('أخطاء طلبات',sum((r)=>r.errors)),('أقسام غير معروفة',results.where((r)=>r.detail.contains('unknown_category')).length)])
         Chip(label:Text('${item.$1}: ${item.$2}')),
     ]),
     const Divider(),
     Wrap(spacing:10,crossAxisAlignment:WrapCrossAlignment.center,children:[FilterChip(label:const Text('الملاحظات فقط'),selected:issuesOnly,onSelected:(v)=>setState(()=>issuesOnly=v)),SizedBox(width:260,child:TextField(decoration:const InputDecoration(hintText:'ابحث في التقرير',prefixIcon:Icon(Icons.search)),onChanged:(v)=>setState(()=>query=v)))]),
     Expanded(child:shown.isEmpty?const Center(child:Text('لا توجد نتائج معروضة')):ListView.builder(itemCount:shown.length,itemBuilder:(_,i){
       final r=shown[i];
       return ExpansionTile(title:Text('${r.name} · ${r.id}'),subtitle:Text('${r.status=='ok'?'ملف الكتاب موجود':r.status} · ${r.coverageLabel} | مواضع ${r.pages} | فُحص ${r.checked} | foot فقط ${r.footOnly} | فارغة ${r.empty} | روابط ${r.aliasResolved}/${r.aliasLinks} | غير مسترجعة ${r.missing} | مكررة ${r.duplicate}'),children:[if(r.detail.isNotEmpty)SelectableText(r.detail),if(r.footOnlyIds.isNotEmpty)...[
         SelectableText('مواضع المتن الفارغ مع وجود foot: ${r.footOnlyIds.take(30).join(', ')}',textDirection:TextDirection.ltr),
         TextButton.icon(onPressed:()=>Clipboard.setData(ClipboardData(text:r.footOnlyIds.join('\n'))),icon:const Icon(Icons.copy),label:const Text('نسخ جميع معرفات المتن الفارغ')),
       ],if(r.emptyIds.isNotEmpty)SelectableText('مواضع الحقلين الفارغين: ${r.emptyIds.take(30).join(', ')}',textDirection:TextDirection.ltr),if(r.missingIds.isNotEmpty)SelectableText('مواضع بلا وثيقة: ${r.missingIds.take(30).join(', ')}',textDirection:TextDirection.ltr),if(r.duplicateIds.isNotEmpty)SelectableText('معرفات مكررة (وثيقتان فأكثر): ${r.duplicateIds.take(30).join(', ')}',textDirection:TextDirection.ltr),if(r.indexOnlyAttempts.isNotEmpty)...[
         Text('وجهات alias بلا سجل page: ${r.indexOnlyResolved} / ${r.indexOnlyAttempts.length}'),
         for(final item in r.indexOnlyAttempts.take(30))SelectableText('${item['requested_id']} → ${item['target_id']} · ${item['status']}'),
       ],if(r.aliasFailures.isNotEmpty)...[
         Text('أخطاء الروابط: ${r.aliasFailures.length} (التقرير يحفظها جميعًا)'),
         for(final failure in r.aliasFailures.take(30))SelectableText('${failure['requested_id']} · ${(failure['trace'] as List).join(' → ')}\n${failure['error']}'),
         TextButton.icon(onPressed:()=>Clipboard.setData(ClipboardData(text:const JsonEncoder.withIndent('  ').convert(r.aliasFailures))),icon:const Icon(Icons.copy),label:const Text('نسخ جميع أخطاء الروابط')),
       ],for(final sample in r.samples)SelectableText(sample,textDirection:TextDirection.ltr),TextButton(onPressed:busy||exporting||r.id==0?null:(){Navigator.pop(context);widget.openBook(r.id);},child:const Text('فتح الكتاب'))]);
     })),
   ])))));
 }
}
