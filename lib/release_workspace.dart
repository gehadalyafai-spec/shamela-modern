part of 'main.dart';

class StudioFrameSamples{
 StudioFrameSamples({this.capacity=240}):assert(capacity>0);
 final int capacity;
 final _frames=<({int build,int raster})>[];
 int get length=>_frames.length;
 void add(int build,int raster){
   if(build<0||raster<0)return;
   _frames.add((build:build,raster:raster));if(_frames.length>capacity)_frames.removeAt(0);
 }
 void clear()=>_frames.clear();
 int get slow60=>_frames.where((f)=>f.build>16667||f.raster>16667).length;
 int? percentile(bool raster,double percentile){
   if(_frames.isEmpty)return null;
   final values=_frames.map((f)=>raster?f.raster:f.build).toList()..sort();
   return values[((values.length*percentile.clamp(0.0,1.0)).ceil()-1).clamp(0,values.length-1).toInt()];
 }
 String get report{
   String ms(int? value)=>value==null?'غير مقاس':'${(value/1000).toStringAsFixed(2)} ms';
   return 'عينات إطارات القارئ: $length · تجاوز 16.67 ms في البناء أو الرسم: $slow60\nP95 بناء: ${ms(percentile(false,.95))} · P95 رسم: ${ms(percentile(true,.95))}';
 }
}
String get studioBuildMode=>kDebugMode?'Debug':kProfileMode?'Profile':'Release';
const studioCursorPageSize=100;
typedef StudioCursorPage=({int total,String version,String next,List<Map<String,String>> rows});
StudioCursorPage studioDecodeCursorPage(String output,{required String field,required int offset,required String expectedVersion,Set<int>? books}){
 int? total;String? version,next;
 final rows=<Map<String,String>>[],seen=<String>{};
 for(final line in LineSplitter.split(output)){
   final parts=line.split('\t');
   if(parts.length==2&&parts[0]=='TOTAL'){
     if(total!=null)throw const FormatException('Duplicate count');total=int.parse(parts[1]);continue;
   }
   if(parts.length==3&&parts[0]=='CURSOR'){
     if(version!=null)throw const FormatException('Duplicate cursor');version=parts[1];next=parts[2];continue;
   }
   if(version!=null||total==null)throw const FormatException('Invalid cursor response order');
   final hit=studioDecodeFieldHit(line,field),id=hit['id']!;
   if(!seen.add(id)||(field=='body'&&hit['matched_field']!='body')||(books!=null&&!books.contains(studioResultBookId(id))))throw const FormatException('Invalid cursor source');
   rows.add(hit);
   if(rows.length>studioCursorPageSize)throw const FormatException('Too many source documents');
 }
 if(total==null||total<0||offset<0||offset>total||version==null||next==null||!RegExp(r'^[0-9]+$').hasMatch(version)||(expectedVersion.isNotEmpty&&version!=expectedVersion))throw const FormatException('Invalid cursor metadata');
 final remaining=total-offset,expected=remaining<studioCursorPageSize?remaining:studioCursorPageSize;
 if(rows.length!=expected||(rows.isEmpty?next.isNotEmpty:!RegExp(r'^[0-9]+:[0-9a-f]{1,8}$').hasMatch(next)))throw const FormatException('Incomplete cursor response');
 return (total:total,version:version,next:next,rows:rows);
}

/// An export is a snapshot of ONE loaded result page. Keep stored fields
/// separate; title IDs are not silently converted into page IDs.
String studioCursorExportJson(StudioCursorPage page,{required int index,required String term,required String mode,required String field,required bool titles,required String exclude,required Set<int>? scope,required int slop,required Map<int,Map<String,Object?>> books}){
 if(index<0||page.rows.length>studioCursorPageSize)throw const FormatException('Invalid export page');
 final offset=index*studioCursorPageSize;
 if(offset>page.total||offset+page.rows.length>page.total)throw const FormatException('Invalid export range');
 return const JsonEncoder.withIndent('  ').convert({
   'format':'shamela-direct-search-page-v1','term':term,'mode':mode,'field':field,'titles':titles,'exclude':exclude,'slop':mode=='near'?slop:null,
   'scope':scope==null?null:(scope.toList()..sort()),'indexVersion':page.version,'totalSourceDocuments':page.total,'page':index+1,'offset':offset,
   'linkedExpansion':false,'results':[for(var i=0;i<page.rows.length;i++) {
     'rank':offset+i+1,'sourceId':page.rows[i]['id'],'idKind':titles?'title':'page',
     'book':str(books[studioResultBookId(page.rows[i]['id']??'')]?['book_name']),
     'author':str(books[studioResultBookId(page.rows[i]['id']??'')]?['author_name']),
     'matchedField':page.rows[i]['matched_field'],'body':page.rows[i]['body']??'','foot':page.rows[i]['foot']??'',
   }]
 });
}
Future<int> studioWriteNewSearchExport(String path,String json)async{
 final file=File(path);
 if(!path.toLowerCase().endsWith('.json'))throw const FormatException('امتداد الملف يجب أن يكون json');
 final bytes=utf8.encode(json);
 if(bytes.length>64*1024*1024)throw const FormatException('صفحة التصدير أكبر من 64 MiB');
 await file.create(exclusive:true);
 try{await file.writeAsBytes(bytes,flush:true);if(await file.length()!=bytes.length)throw StateError('حجم الملف غير مطابق');return bytes.length;}
 catch(_){try{await file.delete();}catch(_){}rethrow;}
}

// Per-query snapshots only: reset at new query/refresh, bounded LRU, no disk writes.
class StudioCursorCache{
 StudioCursorCache({int capacity=6,int budget=12*1024*1024,this.ttlMs=120000,int Function()? now})
   :_now=now??(()=>DateTime.now().millisecondsSinceEpoch),
    _cache=StudioMemoryCache<int,({StudioCursorPage page,int at,int weight})>(capacity,maxWeight:budget,weigh:(e)=>e.weight);
 final int ttlMs;
 final int Function() _now;
 final StudioMemoryCache<int,({StudioCursorPage page,int at,int weight})> _cache;
 int get length=>_cache.length;
 int get weight=>_cache.weight;
 StudioCursorPage? get(int index,String version,int total){
   final e=_cache.get(index);
   if(e==null)return null;
   final age=_now()-e.at;
   if(age<0||age>=ttlMs||e.page.version!=version||e.page.total!=total){_cache.remove(index);return null;}
   return e.page;
 }
 bool put(int index,StudioCursorPage page){
   if(index<0)return false;
   var weight=256+studioTextWeight(page.version)+studioTextWeight(page.next);
   for(final row in page.rows){
     for(final item in row.entries){weight+=studioTextWeight(item.key)+studioTextWeight(item.value);}
     if(weight>(_cache.maxWeight??0)){_cache.remove(index);return false;}
   }
   final copy=(total:page.total,version:page.version,next:page.next,rows:List<Map<String,String>>.unmodifiable(page.rows.map((r)=>Map<String,String>.unmodifiable(r))));
   _cache.put(index,(page:copy,at:_now(),weight:weight));
   return _cache.containsKey(index);
 }
 void clear()=>_cache.clear();
}
String studioCursorRange(int index,int length,int total){
 if(total==0||length==0)return '0 / $total';
 return '${index*studioCursorPageSize+1}–${index*studioCursorPageSize+length} / $total';
}
typedef StudioAcceptanceEntry=({String label,String status,String detail,int ms});
const studioAcceptanceStageNames=[
 'سلامة مساعدات Java','بحث المتون المباشر','الانتقال إلى صفحة نتائج ثانية','إعادة فتح صفحة النتائج الأولى',
 'نطاق كتاب واحد','قراءة عينة من نتائج البحث','فهرس عناوين الأبواب','بحث التقارب داخل Lucene','مطابقة محرك الجلسة المستمرة',
];

class StudioCursorSession{
 StudioCursorSession(this.executable,this.arguments,this.directory);
 final String executable;
 final List<String> arguments;
 final Directory directory;
 Process? _process;
 StreamIterator<String>? _lines;
 bool _closed=false,_busy=false;
 bool get closed=>_closed;
 Future<void> _start(StudioSearchCancellation token)async{
   token.check();if(_closed)throw StateError('Cursor session closed');
   final proc=await Process.start(executable,arguments);
   if(_closed){proc.kill();throw StateError('Cursor session closed');}
   _process=proc;token.attach(proc);
   proc.stderr.listen((_) {},onError:(Object _){});
   unawaited(proc.exitCode.then<void>((_){}));
   final lines=StreamIterator(proc.stdout.transform(utf8.decoder).transform(const LineSplitter()));_lines=lines;
   if(!await lines.moveNext().timeout(const Duration(seconds:30))||lines.current!='READY')throw StateError('Cursor session did not initialize');
 }
 Future<StudioCursorPage> read({required String field,required Set<int>? books,required String cursor,required String version,required int offset,required StudioSearchCancellation token})async{
   if(_closed||_busy)throw StateError('Cursor session unavailable');
   if(cursor.contains('\t')||version.contains('\t')||cursor.contains('\n')||version.contains('\n'))throw const FormatException('Invalid cursor input');
   _busy=true;
   try{
     if(_process==null)await _start(token);
     final proc=_process!,lines=_lines!;
     token.attach(proc);token.check();
     proc.stdin.writeln('$cursor\t$version');await proc.stdin.flush();
     final result=await _response(lines).timeout(const Duration(seconds:120));
     token.check();
     return studioDecodeCursorPage(result,field:field,offset:offset,expectedVersion:version,books:books);
   }catch(_){await close();rethrow;}
   finally{token.release();_busy=false;}
 }
 Future<String> _response(StreamIterator<String> lines)async{
   final out=StringBuffer();var count=0;
   while(await lines.moveNext()){
     final line=lines.current;
     if(line=='END')return out.toString();
     if(line.startsWith('ERR\t'))throw StateError(utf8.decode(base64Decode(line.substring(4))));
     if(++count>studioCursorPageSize+2||out.length+line.length>64*1024*1024)throw const FormatException('Cursor response exceeds bounds');
     out.writeln(line);
   }
   throw StateError('Cursor session ended before complete response');
 }
 Future<void> close()async{
   if(_closed)return;_closed=true;
   final proc=_process,lines=_lines;_process=null;_lines=null;
   proc?.kill();
   if(lines!=null){try{await lines.cancel();}catch(_){}}
   if(proc!=null){try{await proc.exitCode.timeout(const Duration(seconds:3));}catch(_){}}
   try{await directory.delete(recursive:true);}catch(_){}
 }
}
extension ReleaseWorkspace on _LibraryScreenState{
 Future<String> studioCursorHelpers({bool session=false})async{
   final helperRoot=bridge?.path;
   if(helperRoot==null)throw StateError('محرك البحث غير جاهز');
   await pendingCursorAssets.run('$helperRoot:${session?'session':'direct'}',()async{
     for(final name in session?['CursorSession']:['FieldSearchReader','CursorReader']){
       final file=File('$helperRoot\\$name.class');
       if(await file.exists()){
         final bytes=await file.readAsBytes();
         if(bytes.length==studioBridgeLengths[name]&&bytes[0]==0xca&&bytes[1]==0xfe&&bytes[2]==0xba&&bytes[3]==0xbe)continue;
       }
       final bytes=studioDecodeBridge(name,await rootBundle.loadString('bridge/$name.class.gz.b64'));
       await file.writeAsBytes(bytes,flush:true);
     }
     return true;
   });
   return helperRoot;
 }
 Future<StudioCursorSession> openCursorSession({required String term,required String mode,required String field,required String exclude,required Set<int>? books,required bool titles,required int slop})async{
   if(!researchReady||!scopedReady||java==null||jars==null||bridge==null)throw StateError('محرك البحث غير جاهز');
   if(books?.isEmpty==true)throw const FormatException('حدد نطاقًا غير فارغ');
   final helperRoot=await studioCursorHelpers();await studioCursorHelpers(session:true);
   final temp=await Directory.systemTemp.createTemp('shamela_cursor_session_');
   try{
     String scope='';
     if(books!=null){final file=File('${temp.path}\\scope.txt');await file.writeAsString((books.toList()..sort()).join('\n'),flush:true);scope=file.path;}
     return StudioCursorSession(java!,['-Xmx768m','-cp','$helperRoot;$jars\\*','CursorSession',path(titles?r'database\store\title':r'database\store\page'),mode,scope,term,'$studioCursorPageSize',exclude,field,books==null?'all':'books','$slop'],temp);
   }catch(_){try{await temp.delete(recursive:true);}catch(_){}rethrow;}
 }

 Future<StudioCursorPage> cursorResearch({required String term,required String mode,required String field,required String exclude,required Set<int>? books,required String cursor,required String version,required int offset,required StudioSearchCancellation cancellation,bool titles=false,int slop=4})async{
   cancellation.check();
   if(!researchReady||!scopedReady||java==null||jars==null||bridge==null)throw StateError('محرك البحث غير جاهز');
   if(books!=null&&books.isEmpty)throw const FormatException('حدد نطاقًا غير فارغ');
   final temp=await Directory.systemTemp.createTemp('shamela_cursor_');
   Process? process;
   try{
     await studioCursorHelpers();
     String scope='';
     if(books!=null){
       final file=File('${temp.path}\\scope.txt');await file.writeAsString((books.toList()..sort()).join('\n'),flush:true);scope=file.path;
     }
     cancellation.check();
     process=await Process.start(java!,['-Xmx768m','-cp','${bridge!.path};$jars\\*','CursorReader',path(titles?r'database\store\title':r'database\store\page'),mode,scope,term,'$studioCursorPageSize',exclude,field,books==null?'all':'books',cursor,version,'$slop']);
     cancellation.attach(process);
     final data=await Future.wait<Object>([process.stdout.transform(utf8.decoder).join(),process.stderr.transform(utf8.decoder).join(),process.exitCode]).timeout(const Duration(seconds:120));
     cancellation.check();if(data[2]!=0)throw StateError(str(data[1]));
     return studioDecodeCursorPage(data[0] as String,field:field,offset:offset,expectedVersion:version,books:books);
   }catch(_){process?.kill();rethrow;}
   finally{cancellation.release();try{await temp.delete(recursive:true);}catch(_){}}
 }
 Future<void> showPagedSearch({BuildContext? parent,String initialTerm='',String initialMode='phrase',String initialField='body',String initialExclude='',Set<int>? initialBooks,bool initialTitles=false})async{
   String term=initialTerm,mode=initialMode,field=initialField,exclude=initialExclude,error='';
   Set<int>? scope=initialBooks==null?null:Set<int>.of(initialBooks);
   StudioCursorPage? result;int page=-1,slop=4;bool busy=false,titles=initialTitles;
   if(titles)field='body';
   final starts=<String>[''];
   final snapshots=StudioCursorCache();
   StudioCursorSession? session;
   bool useSession=false,sessionUsed=false,sessionFallback=false;
   Future<void> resetSession()async{final previous=session;session=null;sessionUsed=false;sessionFallback=false;await previous?.close();}
   bool fromCache=false;int? elapsed;
   StudioSearchCancellation? active;
   try{
     await showDialog<void>(context:parent??studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
       Future<void> run(int target)async{
         if(busy||term.trim().isEmpty||target<0)return;
         if(scope?.isEmpty==true){change(()=>error='حدد كتابًا واحدًا على الأقل');return;}
         final clock=Stopwatch()..start();
         final previous=result;
         if(previous!=null){final saved=snapshots.get(target,previous.version,previous.total);if(saved!=null){change((){page=target;result=saved;fromCache=true;elapsed=clock.elapsedMilliseconds;error='';});return;}}
         final cursor=target<starts.length?starts[target]:result?.next;
         if(cursor==null||(target>0&&cursor.isEmpty))return;
         final token=StudioSearchCancellation();active=token;
         final version=result?.version??'';
         change((){busy=true;error='';});
         try{
           if(result==null){await session?.close();session=null;sessionFallback=false;sessionUsed=false;}
           StudioCursorPage? response;
           if(useSession&&!sessionFallback){
             try{
               session??=await openCursorSession(term:term.trim(),mode:mode,field:field,exclude:exclude.trim(),books:scope,titles:titles,slop:slop);
               token.check();
               response=await session!.read(field:field,books:scope,cursor:cursor,version:version,offset:target*studioCursorPageSize,token:token);
               sessionUsed=true;
             }catch(_){
               await session?.close();session=null;sessionUsed=false;token.check();sessionFallback=true;
             }
           }
           final received=response??await cursorResearch(term:term.trim(),mode:mode,field:field,exclude:exclude.trim(),books:scope,cursor:cursor,version:version,offset:target*studioCursorPageSize,cancellation:token,titles:titles,slop:slop);
           if(!ctx.mounted)return;
           if(result!=null&&(result!.total!=received.total||result!.version!=received.version))throw const FormatException('تغير الفهرس؛ ابدأ بحثًا جديدًا');
           if(previous!=null&&(target-page).abs()==1&&!studioCursorPagesDisjoint(previous,received))throw const FormatException('تداخل صفحات النتائج؛ أعد البحث');
           snapshots.put(target,received);
           change((){if(target==starts.length)starts.add(cursor);page=target;result=received;fromCache=false;elapsed=clock.elapsedMilliseconds;});
         }catch(e){if(ctx.mounted)change(()=>error=token.cancelled?'أُلغي الطلب؛ بقيت الصفحة السابقة.':'تعذر البحث: $e');}
         finally{if(identical(active,token))active=null;if(ctx.mounted)change(()=>busy=false);}
       }
       final current=result;
       final hasNext=current!=null&&(page*studioCursorPageSize+current.rows.length)<current.total;
       return Dialog.fullscreen(child:Scaffold(backgroundColor:surface,appBar:AppBar(title:const Text('البحث الممتد · تصفح صفحات النتائج'),leading:IconButton(tooltip:'إغلاق',onPressed:()=>Navigator.pop(dialog),icon:const Icon(Icons.close))),body:Padding(padding:const EdgeInsets.all(20),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
         Text('مئة وثيقة في كل صفحة دون حد 500 في الفهرس المباشر، للمتون والحواشي أو عناوين الأبواب. الصفحات المرتبطة متاحة في البحث المعتاد.',style:TextStyle(color:muted)),
         const SizedBox(height:10),
         if(current==null)...[
           TextFormField(initialValue:term,enabled:!busy,autofocus:true,decoration:const InputDecoration(labelText:'عبارة البحث',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>term=v),onFieldSubmitted:(_)=>run(0)),
           const SizedBox(height:8),
           Wrap(spacing:10,runSpacing:8,crossAxisAlignment:WrapCrossAlignment.center,children:[
             SegmentedButton<String>(segments:const [ButtonSegment(value:'phrase',label:Text('عبارة')),ButtonSegment(value:'all',label:Text('كل الكلمات')),ButtonSegment(value:'any',label:Text('أي كلمة')),ButtonSegment(value:'near',label:Text('تقارب'))],selected:{mode},onSelectionChanged:busy?null:(v)=>change(()=>mode=v.first)),
             if(mode=='near')DropdownButton<int>(value:slop,items:[for(final n in [1,2,4,6,10,15,20])DropdownMenuItem(value:n,child:Text('مسافة Lucene $n'))],onChanged:busy?null:(v){if(v!=null)change(()=>slop=v);}),
             FilterChip(label:const Text('محرك جلسة سريع (تجريبي بعد فحص التكامل)'),selected:useSession,onSelected:busy?null:(v)=>change(()=>useSession=v)),
             FilterChip(label:const Text('عناوين الأبواب'),selected:titles,onSelected:busy?null:(v)=>change((){titles=v;if(v)field='body';})),
             if(!titles)SegmentedButton<String>(segments:const [ButtonSegment(value:'body',label:Text('المتن')),ButtonSegment(value:'foot',label:Text('الحواشي')),ButtonSegment(value:'both',label:Text('كلاهما'))],selected:{field},onSelectionChanged:busy?null:(v)=>change(()=>field=v.first)),
             OutlinedButton.icon(onPressed:busy?null:()async{final picked=await chooseSearchScope(ctx,scope??<int>{});if(ctx.mounted&&picked!=null)change(()=>scope=picked);},icon:const Icon(Icons.library_books_outlined),label:Text(scope==null?'كل المكتبة':'${scope!.length} كتاب')),
             TextButton(onPressed:busy?null:()=>change(()=>scope=null),child:const Text('كل المكتبة')),
             FilledButton.icon(onPressed:busy||term.trim().isEmpty?null:()=>run(0),icon:const Icon(Icons.search),label:const Text('بحث')),
           ]),
           if(mode=='near')const Text('التقارب هو مسافة مواقع Lucene (Phrase slop)، وليس عدد الكلمات الفاصلة دائمًا؛ قد يسمح بتبديل ترتيب الكلمات.'),
           const SizedBox(height:8),
           TextFormField(initialValue:exclude,enabled:!busy,decoration:const InputDecoration(labelText:'استبعاد كلمات (اختياري)'),onChanged:(v)=>exclude=v),
         ]else...[
           Wrap(spacing:12,runSpacing:8,crossAxisAlignment:WrapCrossAlignment.center,children:[
             Text('$term${mode=='near'?' • تقارب $slop':''} • ${titles?'عناوين الأبواب':studioSearchFieldLabel(field)} • ${scope==null?'كل المكتبة':'${scope!.length} كتاب'}',style:const TextStyle(fontWeight:FontWeight.bold)),
             OutlinedButton.icon(onPressed:busy?null:()async{change(()=>busy=true);await resetSession();if(ctx.mounted)change((){busy=false;result=null;page=-1;starts..clear()..add('');snapshots.clear();fromCache=false;elapsed=null;error='';});},icon:const Icon(Icons.edit),label:const Text('بحث جديد')),
           TextButton.icon(onPressed:busy?null:()async{change(()=>busy=true);await resetSession();if(!ctx.mounted)return;change((){busy=false;result=null;page=-1;starts..clear()..add('');snapshots.clear();fromCache=false;elapsed=null;error='';});await run(0);},icon:const Icon(Icons.refresh),label:const Text('تحديث من الفهرس')),
             IconButton(tooltip:'الصفحة السابقة',onPressed:busy||page<=0?null:()=>run(page-1),icon:const Icon(Icons.chevron_right)),
             Text('${page+1} / ${current.total==0?1:(current.total+studioCursorPageSize-1)~/studioCursorPageSize}'),
             IconButton(tooltip:'الصفحة التالية',onPressed:busy||!hasNext?null:()=>run(page+1),icon:const Icon(Icons.chevron_left)),
             Text(studioCursorRange(page,current.rows.length,current.total)),
             if(elapsed!=null)Text('${fromCache?'لقطة مؤقتة':sessionUsed?'جلسة Lucene مستمرة':sessionFallback?'المحرك الاحتياطي':'استعلام مباشر'} · $elapsed ms',style:TextStyle(color:accent,fontWeight:FontWeight.w600)),
             TextButton.icon(onPressed:busy||current.rows.isEmpty?null:()async{
               change(()=>busy=true);
               try{
                 final target=await fs.getSaveLocation(suggestedName:'Shamela-search-page-${page+1}.json',acceptedTypeGroups:const [fs.XTypeGroup(label:'UTF-8 JSON',extensions:['json'])]);
                 if(target==null||!ctx.mounted)return;
                 final data=studioCursorExportJson(current,index:page,term:term,mode:mode,field:field,titles:titles,exclude:exclude,scope:scope,slop:slop,books:byId);
                 final count=await studioWriteNewSearchExport(target.path,data);
                 if(ctx.mounted)notice('تم حفظ صفحة النتائج فقط ( $count بايت)');
               }catch(e){if(ctx.mounted)change(()=>error='تعذر تصدير الصفحة: $e');}
               finally{if(ctx.mounted)change(()=>busy=false);}
             },icon:const Icon(Icons.save_alt),label:const Text('حفظ الصفحة JSON')),
             TextButton.icon(onPressed:busy||current.rows.isEmpty?null:()=>Clipboard.setData(ClipboardData(text:['البحث المباشر: $term · صفحة ${page+1} · ${titles?'عناوين الأبواب':studioSearchFieldLabel(field)}',for(final row in current.rows)'${row['id']} · ${str(byId[studioResultBookId(row['id']!)]?['book_name'])}\n${studioSearchHitText(row)}'].join('\n\n'))),icon:const Icon(Icons.copy),label:const Text('نسخ الصفحة')),
           ]),
         ],
         if(current!=null)Padding(padding:const EdgeInsets.only(top:8),child:Text('الصفحات المخزنة مؤقتًا لجلستك فقط: ${snapshots.length} (حتى 6، 12 MiB، دقيقتان). لإعادة التحقق من الفهرس اضغط تحديث.',style:TextStyle(color:muted,fontSize:12))),
         if(busy)Row(children:[const Expanded(child:LinearProgressIndicator()),TextButton(onPressed:active?.cancelled==true?null:(){active?.cancel();change((){});},child:const Text('إلغاء'))]),
         if(error.isNotEmpty)SelectableText(error,style:TextStyle(color:Theme.of(ctx).colorScheme.error)),
         const Divider(),
         Expanded(child:current==null||current.rows.isEmpty?Center(child:Text(current==null?'ابدأ البحث':'لا توجد نتائج مطابقة')):ListView.separated(itemCount:current.rows.length,separatorBuilder:(_,__)=>const Divider(height:1),itemBuilder:(_,i){
           final row=current.rows[i],id=row['id']!,parts=id.split('-'),bookId=int.parse(parts.first),rawId=int.parse(parts.last),book=byId[bookId];
           return ListTile(leading:book==null?const Icon(Icons.article_outlined):SizedBox(width:36,height:48,child:coverArt(book,compact:true)),title:Text('${page*studioCursorPageSize+i+1}. ${str(book?['book_name']??id)}'),subtitle:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
             Text('$id · ${str(book?['author_name'])} · ${titles?'عنوان مفهرس':studioSearchFieldLabel(row['matched_field']!)}'),
             Text.rich(marked(excerpt(studioSearchHitText(row),term),term,TextStyle(color:ink,height:1.5)),maxLines:4,overflow:TextOverflow.ellipsis),
           ]),trailing:IconButton(tooltip:'معاينة المصدر',onPressed:busy||book==null?null:()async{final pageId=titles?titlePageId(bookId,rawId):rawId;if(pageId==null){notice('لا يوجد ربط محلي لهذا العنوان');return;}await previewHit(ctx,book,pageId,pageMeta(bookId,pageId),term,matchedField:titles?'body':row['matched_field']??'body');},icon:const Icon(Icons.visibility_outlined)));
         })),
       ]))));
     })));
   }finally{active?.cancel();await session?.close();}
 }

 Future<void> showStudioGuide()async{
   final actions=<({String title,String detail,IconData icon,VoidCallback run})>[
     (title:'البحث الممتد',detail:'تصفح نتائج الفهرس المباشر في صفحات مستقلة.',icon:Icons.manage_search,run:()=>showPagedSearch()),
     (title:'البحث العلمي المتقدم',detail:'بحث مرتبط، وصفات وتصفية النتائج.',icon:Icons.search,run:()=>textSearch()),
     (title:'القرآن والتفسير',detail:'فهرس الآيات والنطاقات العلمية.',icon:Icons.menu_book,run:()=>showScienceHub('quran')),
     (title:'الحديث وعلومه',detail:'الأسانيد والبحث في المصادر دون أحكام آلية.',icon:Icons.hub_outlined,run:()=>showScienceHub('hadith')),
     (title:'اللغة والمعاجم',detail:'البحث اللفظي في المصادر اللغوية.',icon:Icons.translate,run:()=>showScienceHub('language')),
     (title:'Shamela Studio AI',detail:'بحث موجّه، شواهد موثقة ونموذج محلي اختياري.',icon:Icons.psychology_outlined,run:()=>showStudioAI()),
     (title:'لوحة الأدلة متعددة العبارات',detail:'جمع نتائج عدة عبارات من الفهرس مع توثيق الحقول والمصادر.',icon:Icons.fact_check_outlined,run:()=>showEvidenceBoard()),
     (title:'مركز الباحث',detail:'المشروعات والاقتباسات والتأليف والتصدير.',icon:Icons.edit_note,run:showResearchCenter),
     (title:'قياس الأداء',detail:'قياس صفحات الكتاب المفتوح.',icon:Icons.speed,run:showReadingBenchmark),
     (title:'فحص تكامل المحرك',detail:'اختبار البحث والقراءة على بياناتك الفعلية.',icon:Icons.fact_check_outlined,run:showEngineAcceptance),
     (title:'مجلد المكتبة',detail:'حفظ مسار تشغيل لاحق.',icon:Icons.folder_open_outlined,run:showLibraryLocation),
     (title:'سلامة المكتبة',detail:'تدقيق النصوص والملفات محليًا.',icon:Icons.fact_check_outlined,run:showIntegrityAudit),
     (title:'النسخ الاحتياطي',detail:'حفظ الملف الشخصي قبل التحديثات.',icon:Icons.backup_outlined,run:backupFullProfile),
   ];
   final chosen=await showDialog<int>(context:studioContext,builder:(d)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(title:const Text('دليل Shamela Studio'),content:SizedBox(width:800,height:520,child:ListView(children:[
     const Text('واجهة مستقلة وغير رسمية. النصوص والفهارس من مكتبتك المحلية؛ لا يوزع التطبيق الكتب ولا يغيّرها. Ctrl+K للأدوات وF1 للاختصارات.'),
     const Divider(),
     for(var i=0;i<actions.length;i++)ListTile(leading:Icon(actions[i].icon),title:Text(actions[i].title),subtitle:Text(actions[i].detail),trailing:const Icon(Icons.chevron_left),onTap:()=>Navigator.pop(d,i)),
   ])),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إغلاق'))])));
   if(mounted&&chosen!=null)actions[chosen].run();
 }
}

// A conventional location is used only when the configured default is absent
// and exactly one candidate exists. Explicit choices are never overridden.
String studioResolveLibraryRoot(String? explicit,String fallback,List<String> candidates,bool Function(String) exists){
 final configured=studioLibraryRoot(explicit,fallback);
 if((explicit!=null&&explicit.trim().isNotEmpty)||exists(configured))return configured;
 final found=candidates.where(exists).toSet();
 return found.length==1?found.single:configured;
}
String studioDiscoverLibraryRoot(String? explicit,String fallback)=>studioResolveLibraryRoot(explicit,fallback,Platform.isWindows?[for(final drive in ['C','D','E','F'])'$drive:\\shamela']:const [],(p)=>File('$p\\database\\master.db').existsSync());

// Local PDF generation using the installed browser's Arabic text shaping.
bool studioPdfEnvelope(Uint8List bytes){
 if(bytes.length<16)return false;
 return ascii.decode(bytes.take(5).toList(),allowInvalid:true)=='%PDF-'&&latin1.decode(bytes.sublist(bytes.length>1024?bytes.length-1024:0)).trimRight().endsWith('%%EOF');
}
Future<Uint8List> studioRenderManuscriptPdf(String htmlText)async{
 if(!Platform.isWindows)throw UnsupportedError('يتطلب إخراج PDF المحلي Edge أو Chrome على Windows');
 final env=Platform.environment;
 final dirs=<String>{for(final key in ['ProgramFiles(x86)','ProgramFiles','LOCALAPPDATA'])if(env[key]?.isNotEmpty==true)env[key]!};
 String? browser;
 for(final dir in dirs){
   for(final relative in [r'Microsoft\Edge\Application\msedge.exe',r'Google\Chrome\Application\chrome.exe']){
     final candidate='$dir\\$relative';
     if(await File(candidate).exists()){browser=candidate;break;}
   }
   if(browser!=null)break;
 }
 if(browser==null)throw StateError('لم يُعثر على Edge أو Chrome. صدّر HTML وافتحه في متصفحك للطباعة إلى PDF.');
 final temp=await Directory.systemTemp.createTemp('shamela_pdf_');
 Process? process;
 try{
   final input=File('${temp.path}\\research.html'),output=File('${temp.path}\\research.pdf');
   await input.writeAsString(htmlText,encoding:utf8,flush:true);
   process=await Process.start(browser,['--headless','--disable-gpu','--no-first-run','--disable-sync','--disable-background-networking','--disable-extensions','--no-pdf-header-footer','--user-data-dir=${temp.path}\\browser','--print-to-pdf=${output.path}',input.uri.toString()]);
   final data=await Future.wait<int>([process.stdout.fold<int>(0,(n,b)=>n+b.length),process.stderr.fold<int>(0,(n,b)=>n+b.length),process.exitCode]).timeout(const Duration(seconds:90));
   if(data[2]!=0||!await output.exists())throw StateError('تعذر إنشاء PDF بواسطة المتصفح المحلي.');
   if(await output.length()>128*1024*1024)throw StateError('ملف PDF أكبر من الحد الآمن.');
   final bytes=await output.readAsBytes();
   if(!studioPdfEnvelope(bytes))throw const FormatException('ملف PDF غير مكتمل');
   return bytes;
 }catch(_){process?.kill();rethrow;}
 finally{try{await temp.delete(recursive:true);}catch(_){}}
}

extension LibraryStartupRecovery on _LibraryScreenState{
 Future<void> chooseInitialLibrary()async{
   if(initializing||ready||profile!=null)return;
   try{
     final folder=await fs.getDirectoryPath();
     if(folder==null||!mounted)return;
     if(!await File('$folder\\database\\master.db').exists()){notice('المجلد لا يحتوي database\\master.db');return;}
     if(!mounted||initializing||ready||profile!=null)return;
     root=folder;java=null;jars=null;researchReady=false;scopedReady=false;byId.clear();
     await init();
     if(ready&&mounted){try{studioRememberLibrary(folder);notice('حُفظ مجلد المكتبة للتشغيل القادم');}catch(e){notice('المكتبة مفتوحة؛ تعذر حفظ المسار: $e');}}
   }catch(e){notice('تعذر اختيار المكتبة: $e');}
 }
}

// A saved library is deliberately separate from per-library research profiles.
// Explicit launcher/environment choices win. A disconnected remembered drive
// is shown as an error, not silently replaced with a different library.
String studioStartupRoot(String? explicit,String? remembered,String fallback,List<String> candidates,bool Function(String) exists){
 final preference=explicit?.trim().isNotEmpty==true?explicit:remembered;
 return studioResolveLibraryRoot(preference,fallback,candidates,exists);
}
String? studioStartupConfigPath(){
 final base=Platform.environment['LOCALAPPDATA'];
 return base==null||base.isEmpty?null:'$base\\ShamelaModern\\startup.db';
}
String? studioReadRememberedLibrary(){
 final config=studioStartupConfigPath();
 if(config==null||!File(config).existsSync())return null;
 Database? db;
 try{db=sqlite3.open(config,mode:OpenMode.readOnly);
   final rows=db.select('SELECT library_root FROM startup WHERE id=1');
   return rows.isEmpty?null:str(rows.first['library_root']).trim();
 }catch(_){return null;}finally{db?.dispose();}
}
void studioRememberLibrary(String folder){
 final config=studioStartupConfigPath();
 if(config==null)throw StateError('LOCALAPPDATA غير متاح');
 if(!File('$folder\\database\\master.db').existsSync())throw StateError('مجلد المكتبة غير صالح');
 File(config).parent.createSync(recursive:true);
 final db=sqlite3.open(config);
 try{
   db.execute('CREATE TABLE IF NOT EXISTS startup (id INTEGER PRIMARY KEY CHECK(id=1), library_root TEXT NOT NULL)');
   db.execute('INSERT OR REPLACE INTO startup(id,library_root) VALUES(1,?)',[folder]);
 }finally{db.dispose();}
}
const studioBridgeLengths=<String,int>{
 'PageReader':6567,'LivePageReader':5156,'ResearchReader':8181,'ScopedReader':4805,
 'AliasScopedReader':4964,'FieldSearchReader':7929,'CursorReader':8661,'CursorSession':8885,'IndexProbe':5008,'ScienceReader':5858,
};
List<int> studioDecodeBridge(String name,String packed){
 final bytes=gzip.decode(base64Decode(packed.trim()));
 if(bytes.length!=studioBridgeLengths[name]||bytes.length<10||bytes[0]!=0xca||bytes[1]!=0xfe||bytes[2]!=0xba||bytes[3]!=0xbe)throw FormatException('Invalid class asset: $name');
 return bytes;
}
bool studioCursorPagesDisjoint(StudioCursorPage first,StudioCursorPage next){
 final ids=first.rows.map((r)=>r['id']).toSet();
 return first.version==next.version&&first.total==next.total&&next.rows.every((r)=>!ids.contains(r['id']));
}
bool studioCursorPageSame(StudioCursorPage a,StudioCursorPage b)=>a.version==b.version&&a.total==b.total&&a.rows.length==b.rows.length&&List<int>.generate(a.rows.length,(i)=>i).every((i)=>a.rows[i]['id']==b.rows[i]['id']&&a.rows[i]['body']==b.rows[i]['body']&&a.rows[i]['foot']==b.rows[i]['foot']&&a.rows[i]['matched_field']==b.rows[i]['matched_field']);

extension StudioAcceptance on _LibraryScreenState{
 Future<void> showLibraryLocation()async{
   String message='';
   await showDialog<void>(context:studioContext,builder:(dialog)=>StatefulBuilder(builder:(ctx,change)=>AlertDialog(title:const Text('مجلد المكتبة المحلية'),content:SizedBox(width:560,child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
     const Text('المكتبة المفتوحة حاليًا:'),SelectableText(root),
     const SizedBox(height:12),const Text('يمكن اختيار مجلد للتشغيل القادم. لا تُغيّر المكتبة أثناء القراءة، ولا تُنقل البيانات الشخصية بين المكتبات. المسار الصريح في أمر التشغيل له الأولوية.'),
     if(message.isNotEmpty)SelectableText(message),
   ])),actions:[TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إغلاق')),FilledButton.icon(onPressed:()async{
     try{final folder=await fs.getDirectoryPath();if(folder==null||!ctx.mounted)return;
       studioRememberLibrary(folder);
       change(()=>message='حُفظ مجلد التشغيل القادم: $folder\nأغلق البرنامج وافتحه دون مسار صريح.');
     }catch(e){if(ctx.mounted)change(()=>message='تعذر حفظ المسار: $e');}
   },icon:const Icon(Icons.folder_open_outlined),label:const Text('اختيار مجلد'))])));
 }
 Future<void> showEngineAcceptance()async{
   String term='الحمد لله',report='',runningLabel='';bool busy=false,showRaw=false;
   int passed=0,failed=0,skipped=0;
   final entries=<StudioAcceptanceEntry>[];
   List<StudioAcceptanceEntry> baseline=[];String lastQuery='',baselineQuery='';
   StudioSearchCancellation? active;
   try{await showDialog<void>(context:studioContext,barrierDismissible:false,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
     Future<void> run()async{
       if(busy||term.trim().isEmpty)return;
       final input=term.trim(),token=StudioSearchCancellation();active=token;
       final log=StringBuffer('Shamela Studio — فحص التكامل المحلي\nعبارة: $input\nمجلد المكتبة: $root\n');
       change((){if(entries.length==studioAcceptanceStageNames.length){baseline=List.of(entries);baselineQuery=lastQuery;}lastQuery=input;busy=true;passed=0;failed=0;skipped=0;entries.clear();runningLabel='';report=log.toString();});
       void emit(String label,String status,String detail,int ms){
         log.writeln('$status | $label | $ms ms | $detail');
         if(ctx.mounted)change((){entries.add((label:label,status:status,detail:detail,ms:ms));if(status=='نجح'){passed++;}else if(status=='فشل'){failed++;}else{skipped++;}report=log.toString();});
       }
       Future<void> stage(String label,Future<String?> Function() action)async{
         token.check();if(ctx.mounted)change(()=>runningLabel=label);final timer=Stopwatch()..start();
         try{final detail=await action();token.check();emit(label,detail==null?'لم يُحسم':'نجح',detail??'لا توجد عينة كافية',timer.elapsedMilliseconds);}
         catch(e){if(token.cancelled)rethrow;emit(label,'فشل',str(e),timer.elapsedMilliseconds);}
       }
       StudioCursorPage? first,next;String? sampleId;
       Future<StudioCursorPage> search({bool titles=false,String mode='phrase',String cursor='',String version='',int offset=0,Set<int>? scope})=>cursorResearch(term:input,mode:mode,field:'body',exclude:'',books:scope,cursor:cursor,version:version,offset:offset,cancellation:token,titles:titles);
       try{
         await stage('سلامة مساعدات Java',()async{
           for(final name in studioBridgeLengths.keys){token.check();studioDecodeBridge(name,await rootBundle.loadString('bridge/$name.class.gz.b64'));}
           return '${studioBridgeLengths.length} ملفات class سليمة بنيويًا (ليس فحص توافق مع Lucene)';
         });
         await stage('بحث المتون المباشر',()async{
           first=await search();final page=first!;
           if(page.rows.isEmpty)return null;
           sampleId=page.rows.first['id'];return '${page.total} وثيقة؛ عينة $sampleId';
         });
         await stage('الانتقال إلى صفحة نتائج ثانية',()async{
           final a=first;if(a==null||a.total<=studioCursorPageSize)return null;
           next=await search(cursor:a.next,version:a.version,offset:studioCursorPageSize);
           if(!studioCursorPagesDisjoint(a,next!))throw StateError('تكرار النتائج أو تغير نسخة الفهرس');
           return 'الصفحتان بلا تكرار، والعدد والنسخة متطابقان';
         });
         await stage('إعادة فتح صفحة النتائج الأولى',()async{
           final a=first;if(a==null||a.rows.isEmpty)return null;
           final back=await search(version:a.version);
           if(!studioCursorPageSame(a,back))throw StateError('تغير ترتيب أو محتوى الصفحة الأولى');
           return '${back.rows.length} نتيجة متطابقة';
         });
         await stage('نطاق كتاب واحد',()async{
           final id=sampleId;if(id==null)return null;
           final book=studioResultBookId(id);if(book==null)return null;
           final page=await search(scope:{book});
           if(page.rows.isEmpty)throw StateError('اختفت عينة النطاق');
           return '${page.total} وثيقة ضمن الكتاب $book';
         });
         await stage('قراءة عينة من نتائج البحث',()async{
           final id=sampleId;if(id==null)return null;
           final book=int.parse(id.split('-').first),page=int.parse(id.split('-').last);
           if(pageMeta(book,page)==null)return null;
           final text=await readPageText(id);if(text.trim().isEmpty)throw StateError('متن فارغ');
           return '$id • ${text.length} حرفًا؛ لم يتغير موضع القراءة';
         });
         await stage('فهرس عناوين الأبواب',()async{
           final page=await search(titles:true);if(page.rows.isEmpty)return null;
           final mapped=page.rows.where((r){final parts=r['id']!.split('-');return titlePageId(int.parse(parts.first),int.parse(parts.last))!=null;}).length;
           if(mapped==0)throw StateError('تعذر ربط العناوين بصفحات محلية');
           return '${page.total} وثيقة؛ $mapped/${page.rows.length} لها ربط محلي';
         });
         await stage('بحث التقارب داخل Lucene',()async{
           if(studioProximityWords(input).length<2)return null;
           final page=await search(mode:'near');if(page.rows.isEmpty)return null;
           return '${page.total} وثيقة عند مسافة Lucene الافتراضية 4';
         });
         await stage('مطابقة محرك الجلسة المستمرة',()async{
           final a=first,b=next;if(a==null||a.rows.isEmpty)return null;
           final session=await openCursorSession(term:input,mode:'phrase',field:'body',exclude:'',books:null,titles:false,slop:4);
           try{
             final initial=await session.read(field:'body',books:null,cursor:'',version:a.version,offset:0,token:token);
             if(!studioCursorPageSame(a,initial))throw StateError('صفحة الجلسة الأولى لا تطابق المسار المستقل');
             if(b==null)return null;
             final clock=Stopwatch()..start();
             final second=await session.read(field:'body',books:null,cursor:initial.next,version:initial.version,offset:studioCursorPageSize,token:token);
             final secondMs=clock.elapsedMilliseconds;
             final back=await session.read(field:'body',books:null,cursor:'',version:initial.version,offset:0,token:token);
             if(!studioCursorPageSame(b,second)||!studioCursorPageSame(a,back)||!studioCursorPagesDisjoint(initial,second))throw StateError('نتائج الجلسة المستمرة لا تطابق المسار المستقل');
             return 'تطابق المتن والمعرفات والترتيب والعدد والنسخة في الصفحتين والرجوع؛ زمن الصفحة الثانية الدافئة $secondMs ms';
           }finally{await session.close();}
         });
       }catch(e){log.writeln('توقف الفحص: $e');}
       finally{if(identical(active,token))active=null;if(ctx.mounted)change((){busy=false;runningLabel='';report=log.toString();});}
     }
     final complete=entries.length==studioAcceptanceStageNames.length&&!busy;
     final totalMs=entries.fold<int>(0,(sum,e)=>sum+e.ms);
     final maxMs=entries.fold<int>(1,(n,e)=>e.ms>n?e.ms:n);
     final theme=Theme.of(ctx),danger=theme.colorScheme.error;
     final good=accent,warning=night?const Color(0xffffcf82):const Color(0xff91611f);
     Widget metric(String label,String value,IconData icon,Color color)=>Container(width:185,padding:const EdgeInsets.all(16),decoration:BoxDecoration(color:surface,border:Border.all(color:line),borderRadius:BorderRadius.circular(14)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
       Icon(icon,color:color,size:23),const SizedBox(height:9),Text(value,style:TextStyle(fontSize:28,fontWeight:FontWeight.bold,color:color)),Text(label,style:TextStyle(color:muted,fontSize:13)),
     ]));
     return Dialog.fullscreen(child:Scaffold(backgroundColor:canvas,appBar:AppBar(title:const Text('مختبر قبول محرك المكتبة'),leading:IconButton(tooltip:'إغلاق',onPressed:busy?null:()=>Navigator.pop(dialog),icon:const Icon(Icons.close))),body:SingleChildScrollView(padding:const EdgeInsets.all(24),child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:1160),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       Container(padding:const EdgeInsets.all(24),decoration:BoxDecoration(color:night?const Color(0xff263b33):const Color(0xff234b40),borderRadius:BorderRadius.circular(20)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
         const Text('SHAMELA STUDIO / QUALITY LAB',style:TextStyle(color:Color(0xffd9c79d),fontSize:12,letterSpacing:1.2)),
         const SizedBox(height:10),
         Text(complete?(failed==0&&skipped==0?'اجتاز المحرك جميع مراحل الفحص':'اكتمل الفحص — راجع النتائج'):busy?'يجري فحص المكتبة المحلية':'تحقق من محرك المكتبة',style:const TextStyle(color:Colors.white,fontSize:30,fontWeight:FontWeight.bold)),
         const SizedBox(height:8),
         const Text('تسع مراحل فعلية على الفهرس والكتب المحلية دون تعديل المحتوى أو موضع القراءة.',style:TextStyle(color:Color(0xffd3e4da),fontSize:15,height:1.6)),
         const SizedBox(height:16),LinearProgressIndicator(value:entries.length/studioAcceptanceStageNames.length,color:const Color(0xffd9c79d),backgroundColor:Colors.white24,minHeight:6),
         const SizedBox(height:8),Text('${entries.length} / ${studioAcceptanceStageNames.length} مراحل مكتملة',style:const TextStyle(color:Colors.white70)),
       ])),
       const SizedBox(height:16),
       Wrap(spacing:10,runSpacing:10,children:[
         metric('اختبارات ناجحة','$passed',Icons.check_circle_outline,good),
         metric('اختبارات فاشلة','$failed',Icons.error_outline,danger),
         metric('غير محسومة','$skipped',Icons.help_outline,warning),
         metric('مجموع أزمنة المراحل','${(totalMs/1000).toStringAsFixed(2)} s',Icons.speed,ink),
       ]),
       const SizedBox(height:16),
       Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(color:surface,border:Border.all(color:line),borderRadius:BorderRadius.circular(14)),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
         Text('إعداد الفحص',style:TextStyle(color:ink,fontSize:18,fontWeight:FontWeight.bold)),
         const SizedBox(height:8),
         TextFormField(initialValue:term,enabled:!busy,decoration:const InputDecoration(labelText:'عبارة اختبار محلية',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>term=v),onFieldSubmitted:(_)=>run()),
         const SizedBox(height:10),Text('غياب النتائج لا يعني نجاحًا أو فشلًا. الأزمنة تشمل تشغيل العمليات والتخزين المؤقت، ولا تمثل معيار سرعة ثابتًا.',style:TextStyle(color:muted,fontSize:13,height:1.5)),
         const SizedBox(height:10),
         Wrap(spacing:10,runSpacing:6,crossAxisAlignment:WrapCrossAlignment.center,children:[
           FilledButton.icon(onPressed:busy||term.trim().isEmpty?null:run,icon:const Icon(Icons.play_arrow),label:const Text('تشغيل فحص التكامل')),
           if(busy)OutlinedButton.icon(onPressed:()=>active?.cancel(),icon:const Icon(Icons.stop_circle_outlined),label:const Text('إيقاف الفحص')),
           OutlinedButton.icon(onPressed:report.isEmpty?null:()async{await Clipboard.setData(ClipboardData(text:report));if(ctx.mounted)notice('نُسخ التقرير');},icon:const Icon(Icons.copy),label:const Text('نسخ التقرير')),
           if(report.isNotEmpty)TextButton.icon(onPressed:()=>change(()=>showRaw=!showRaw),icon:const Icon(Icons.article_outlined),label:Text(showRaw?'إخفاء التقرير النصي':'عرض التقرير النصي')),
         ]),
       ])),
       const SizedBox(height:24),
       Text('نتائج مراحل الفحص',style:TextStyle(color:ink,fontSize:22,fontWeight:FontWeight.bold)),
       const SizedBox(height:4),Text('تظهر مقارنة زمنية عند تكرار الفحص بالعبارة نفسها خلال هذه الجلسة. لا تمثل الأزمنة معيار سرعة ثابتًا.',style:TextStyle(color:muted,fontSize:12)),
       const SizedBox(height:10),
       for(var i=0;i<studioAcceptanceStageNames.length;i++)Builder(builder:(_){
         final entry=i<entries.length?entries[i]:null;
         final running=busy&&runningLabel==studioAcceptanceStageNames[i];
         final color=entry==null?muted:entry.status=='نجح'?good:entry.status=='فشل'?danger:warning;
         return Container(margin:const EdgeInsets.only(bottom:8),padding:const EdgeInsets.all(15),decoration:BoxDecoration(color:surface,border:Border.all(color:line),borderRadius:BorderRadius.circular(12)),child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
           Container(width:40,height:40,alignment:Alignment.center,decoration:BoxDecoration(color:color.withAlpha(26),borderRadius:BorderRadius.circular(10)),child:running?SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2,color:accent)):Icon(entry==null?Icons.radio_button_unchecked:entry.status=='نجح'?Icons.check_circle_outline:entry.status=='فشل'?Icons.error_outline:Icons.help_outline,color:color,size:23)),
           const SizedBox(width:12),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
             Text('${i+1}. ${studioAcceptanceStageNames[i]}',style:TextStyle(color:ink,fontSize:16,fontWeight:FontWeight.bold)),
             const SizedBox(height:4),
             if(entry!=null)...[
               SelectableText(entry.detail,style:TextStyle(color:ink,fontSize:14,height:1.5)),
               const SizedBox(height:8),LinearProgressIndicator(value:entry.ms/maxMs,color:color,backgroundColor:line,minHeight:4),
               const SizedBox(height:5),Text('${entry.ms} ms${baselineQuery==lastQuery&&i<baseline.length&&baseline[i].status=='نجح'&&entry.status=='نجح'?' · الفحص السابق: ${baseline[i].ms} ms':''}',style:TextStyle(color:muted,fontSize:12)),
             ]else Text(running?'يجري التنفيذ...':'لم يُنفذ بعد',style:TextStyle(color:muted)),
           ])),const SizedBox(width:8),Text(entry?.status??(running?'جارٍ':'—'),style:TextStyle(color:color,fontWeight:FontWeight.w700)),
         ]));
       }),
       if(showRaw&&report.isNotEmpty)...[const SizedBox(height:18),Text('التقرير النصي الكامل',style:TextStyle(color:ink,fontSize:18,fontWeight:FontWeight.bold)),const SizedBox(height:8),SelectableText(report,style:TextStyle(color:ink,fontSize:14,height:1.6))],
       const SizedBox(height:20),
     ]))))));
   })));}finally{active?.cancel();}
 }
}

const studioReleaseChecks=[
 (title:'تحليل الكود والاختبارات',detail:'Check-Desktop.cmd — تحقق من نجاح جميع الاختبارات في الطرفية.'),
 (title:'تكامل المحرك',detail:'تسع مراحل؛ لا تفعّل جلسة Lucene التجريبية قبل المطابقة.'),
 (title:'النصوص والفهارس والصور',detail:'مقارنة مع الشاملة الأصلية، ومنها 23606-347 ومواضع المخطوطات.'),
 (title:'الأداء الفعلي',detail:'Run-Optimized.cmd، قياس السلاسة والقراءة والبحث.'),
 (title:'الأبحاث والنسخ الاحتياطية',detail:'معاينة Word/PDF واسترداد مسودة وفحص نسخة مستقلة.'),
 (title:'التوزيع المحلي',detail:'Build-Release.cmd ثم Verify-Release.cmd والتثبيت على جهاز آخر.'),
 (title:'حقوق التوزيع والتوقيع',detail:'تراخيص المصادر ومراجعة قانونية وتوقيع موثوق؛ لا تكفي تجزئات الملفات.')
];
extension StudioReleaseReadiness on _LibraryScreenState{
 Future<void> showReleaseReadiness()async{
   final actions=<({String name,Future<void> Function() run,IconData icon})>[
     (name:'تكامل محرك المكتبة',run:showEngineAcceptance,icon:Icons.fact_check_outlined),
     (name:'سلامة المكتبة',run:showIntegrityAudit,icon:Icons.library_books_outlined),
     (name:'سلاسة الواجهة',run:showFrameDiagnostics,icon:Icons.speed),
     (name:'المراجع المستوردة',run:showDatasetReadiness,icon:Icons.account_tree_outlined),
     (name:'فحص نسخة الباحث',run:inspectFullProfile,icon:Icons.storage_outlined),
     (name:'النسخ الاحتياطي الكامل',run:backupFullProfile,icon:Icons.backup_outlined),
   ];
   final done=<int>{};
   await showDialog<void>(context:studioContext,builder:(d)=>StatefulBuilder(builder:(ctx,change)=>Dialog.fullscreen(child:Scaffold(
     appBar:AppBar(title:const Text('Shamela Studio · مركز الاعتماد النهائي'),leading:IconButton(onPressed:()=>Navigator.pop(d),icon:const Icon(Icons.close))),
     body:SingleChildScrollView(padding:const EdgeInsets.all(24),child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:1050),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       Text('0.99.9 — مرشح للاعتماد',style:Theme.of(ctx).textTheme.headlineMedium),
       const SizedBox(height:8),Text('وضع التشغيل: $studioBuildMode · حالة المحرك: ${researchReady?'متاح':'غير جاهز'}'),
       const Text('القائمة إقرار يدوي لهذه الجلسة وليست شهادة اختبار. لا تُمنح علامة نجاح تلقائيًا ولا تُرسل بيانات خارج الجهاز.'),
       const SizedBox(height:12),LinearProgressIndicator(value:done.length/studioReleaseChecks.length),
       Text('${done.length} من ${studioReleaseChecks.length} عناصر راجعتها يدويًا'),
       for(var i=0;i<studioReleaseChecks.length;i++)CheckboxListTile(value:done.contains(i),onChanged:(v)=>change((){if(v==true){done.add(i);}else{done.remove(i);}}),title:Text(studioReleaseChecks[i].title),subtitle:Text(studioReleaseChecks[i].detail),controlAffinity:ListTileControlAffinity.leading),
       const Divider(),Text('أدوات التحقق المحلية',style:Theme.of(ctx).textTheme.titleLarge),
       const SizedBox(height:10),Wrap(spacing:10,runSpacing:10,children:[for(var i=0;i<actions.length;i++)OutlinedButton.icon(onPressed:actions[i].run,icon:Icon(actions[i].icon),label:Text(actions[i].name))]),
       const SizedBox(height:16),OutlinedButton.icon(onPressed:()=>Clipboard.setData(ClipboardData(text:['Shamela Studio 0.99.9 — مراجعة يدوية','وضع التشغيل: $studioBuildMode',for(var i=0;i<studioReleaseChecks.length;i++)'${done.contains(i)?'تمت المراجعة':'لم تُراجع'} | ${studioReleaseChecks[i].title}','لا يمثل التقرير نجاح الاختبارات تلقائيًا.'].join('\n'))),icon:const Icon(Icons.copy),label:const Text('نسخ قائمة المراجعة')),
     ]))))))));
 }
}
