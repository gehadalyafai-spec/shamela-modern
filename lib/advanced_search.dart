part of 'main.dart';

// Session-local cache of completed direct index searches only.
// Linked searches are deliberately excluded: their requested-to-source mapping
// can change independently of the text query.
String studioSearchCacheKey({required String term,required String mode,required String field,required bool titles,required String exclude,required Set<int>? books,required int limit})=>jsonEncode([term,mode,field,titles,exclude,books==null?null:(books.toList()..sort()),limit]);
typedef StudioCachedSearch=({Map<String,dynamic> data,int storedAt,int weight});
class StudioSearchCache{
 StudioSearchCache({int capacity=8,int budget=8*1024*1024,this.ttlMs=120000,int Function()? now})
   :_now=now??(()=>DateTime.now().millisecondsSinceEpoch),
    _cache=StudioMemoryCache<String,StudioCachedSearch>(capacity,maxWeight:budget,weigh:(e)=>e.weight);
 final int ttlMs;
 final int Function() _now;
 final StudioMemoryCache<String,StudioCachedSearch> _cache;
 int hits=0,misses=0;
 int get length=>_cache.length;
 int get weight=>_cache.weight;
 Map<String,dynamic>? get(String key){
   final entry=_cache.get(key);
   final age=entry==null?-1:_now()-entry.storedAt;
   if(entry==null||age<0||age>=ttlMs){if(entry!=null)_cache.remove(key);misses++;return null;}
   hits++;return entry.data;
 }
 bool put(String key,Map<String,dynamic> data,int limit,{Set<int>? books}){
   _cache.remove(key);
   final count=data['count'],raw=data['rows'];
   if(data['alias_search']==true||count is! int||count<0||limit<1||raw is! List||raw.length!=(count<limit?count:limit))return false;
   final seen=<String>{},rows=<Map<String,String>>[];
   var weight=studioTextWeight(key)+256;
   for(final row in raw){
     if(row is! Map<String,String>)return false;
     final id=row['id'],body=row['body'],foot=row['foot'];
     if(id==null||body==null||foot==null||!RegExp(r'^[1-9][0-9]*-[1-9][0-9]*$').hasMatch(id)||!seen.add(id))return false;
     if(books!=null&&!books.contains(studioResultBookId(id)))return false;
     final copy=Map<String,String>.unmodifiable(row);
     for(final e in copy.entries){weight+=studioTextWeight(e.key)+studioTextWeight(e.value);}
     if(weight>(_cache.maxWeight??0))return false;
     rows.add(copy);
   }
   final snapshot=Map<String,dynamic>.unmodifiable({...data,'rows':List<Map<String,String>>.unmodifiable(rows)});
   _cache.put(key,(data:snapshot,storedAt:_now(),weight:weight));
   return _cache.containsKey(key);
 }
 void remove(String key)=>_cache.remove(key);
 void clear()=>_cache.clear();
}

class StudioSearchCancelled implements Exception{
 const StudioSearchCancelled();
 @override String toString()=>'أُلغي البحث';
}
// Owns only the helper spawned for this query, never the persistent page reader.
class StudioSearchCancellation{
 bool _cancelled=false;
 Process? _process;
 bool get cancelled=>_cancelled;
 void check(){if(_cancelled)throw const StudioSearchCancelled();}
 void attach(Process process){
   _process=process;
   if(_cancelled){process.kill();throw const StudioSearchCancelled();}
 }
 void release(){_process=null;}
 void cancel(){_cancelled=true;_process?.kill();}
}

/// Expand returned source IDs only into the requested catalog positions.
List<Map<String,String>> studioMapAliasHits(List<Map<String,String>> hits,Map<String,List<String>> bySource){
 final rows=<Map<String,String>>[],seen=<String>{};
 for(final hit in hits){
   final source=hit['id'];
   if(source==null||!bySource.containsKey(source)||!seen.add(source))throw const FormatException('Invalid or repeated source hit');
   for(final requested in bySource[source]!){
     rows.add({...hit,'id':requested,'source_id':source});
   }
 }
 return rows;
}
/// Merge exact mappings from selected books without widening a source scope.
class StudioLinkedScope{
 final bySource=<String,List<String>>{};
 int positions=0,skipped=0,missingBooks=0;
 void add(Map<String,List<String>> mapping,{int skippedPositions=0,int maxPositions=250000}){
   final added=mapping.values.fold<int>(0,(n,ids)=>n+ids.length);
   if(positions+added+skipped+skippedPositions>maxPositions)throw const FormatException('النطاق المرتبط يتجاوز 250 ألف موضع؛ اختر مجموعة أصغر أو استخدم الفهرس المباشر.');
   for(final entry in mapping.entries){
     (bySource[entry.key]??=[]).addAll(entry.value);
   }
   positions+=added;skipped+=skippedPositions;
 }
}
// Recipes preserve exact scopes; invalid scopes must not become all-library.
class StudioSearchRecipe{
 StudioSearchRecipe({required this.term,required this.mode,required this.field,required this.titles,required this.exclude,required Set<int>? books,required this.linked})
   :books=books==null?null:Set<int>.unmodifiable(books);
 final String term,mode,field,exclude;
 final bool titles,linked;
 final Set<int>? books;
 Map<String,Object?> toJson()=>{'term':term,'mode':mode,'field':field,'titles':titles,'exclude':exclude,'books':books==null?null:(books!.toList()..sort()),'linked':linked};
 String get identity=>jsonEncode(toJson());
 static StudioSearchRecipe? parse(Object? raw){
   if(raw is! Map||!raw.containsKey('books'))return null;
   final term=raw['term'],mode=raw['mode'],field=raw['field'],exclude=raw['exclude'],ids=raw['books'],titles=raw['titles'],linked=raw['linked'];
   if(term is! String||term.trim().isEmpty||term.length>4000||mode is! String||!['phrase','all','any'].contains(mode)||field is! String||!['body','foot','both'].contains(field)||exclude is! String||exclude.length>4000||titles is! bool||linked is! bool)return null;
   if(ids!=null&&(ids is! List||ids.isEmpty||ids.length>20000||!ids.every((id)=>id is int&&id>0)))return null;
   if(titles&&field!='body')return null;
   return StudioSearchRecipe(term:term,mode:mode,field:field,titles:titles,exclude:exclude,books:ids==null?null:(ids as List).cast<int>().toSet(),linked:linked);
 }
}
List<StudioSearchRecipe> studioMergeRecipes(List<StudioSearchRecipe> current,Object? incoming){
 final merged=<StudioSearchRecipe>[],seen=<String>{};
 void add(StudioSearchRecipe recipe){if(merged.length<30&&seen.add(recipe.identity))merged.add(recipe);}
 for(final recipe in current){add(recipe);}
 if(incoming is List){for(final raw in incoming.take(1000)){final recipe=StudioSearchRecipe.parse(raw);if(recipe!=null)add(recipe);}}
 return merged;
}
List<Map<String,String>> studioFilterSearchFields(List<Map<String,String>> rows,String field){
 if(field=='all')return rows;
 return rows.where((r)=>(r['matched_field']??'body')==field).toList();
}
List<Map<String,String>> studioSelectedSearchRows(List<Map<String,String>> shown,Set<String> selected)=>shown.where((r)=>selected.contains(r['id'])).toList();
typedef StudioHitGroup=({String key,String label,List<Map<String,String>> rows});
typedef StudioHitEntry=({StudioHitGroup? group,Map<String,String>? row});
List<StudioHitGroup> studioGroupSearchHits(List<Map<String,String>> rows,Map<int,Map<String,Object?>> books,String mode){
 if(mode!='book'&&mode!='author')return [];
 final groups=<String,List<Map<String,String>>>{},labels=<String,String>{};
 for(final row in rows){
   final id=studioResultBookId(row['id']??''),book=books[id];
   final author=str(book?['author_name']).trim(),authorId=book?['main_author'];
   final key=mode=='book'?'book:$id':authorId is int&&authorId>0?'author:$authorId':author.isEmpty?'unknown:$id':'name:$author';
   final label=mode=='book'?(book==null?'كتاب غير معروف ($id)':str(book['book_name'])):author.isEmpty?'مؤلف غير محدد · ${str(book?['book_name']??id)}':authorId is int&&authorId>0?'$author · #$authorId':'$author (بحسب الاسم)';
   labels.putIfAbsent(key,()=>label);groups.putIfAbsent(key,()=>[]).add(row);
 }
 return [for(final e in groups.entries)(key:e.key,label:labels[e.key]!,rows:e.value)];
}
List<StudioHitEntry> studioSearchPresentation(List<Map<String,String>> rows,List<StudioHitGroup> groups,Set<String> collapsed){
 if(groups.isEmpty)return [for(final row in rows)(group:null,row:row)];
 final entries=<StudioHitEntry>[];
 for(final group in groups){
   entries.add((group:group,row:null));
   if(!collapsed.contains(group.key)){for(final row in group.rows){entries.add((group:null,row:row));}}
 }
 return entries;
}
Set<String> studioToggleHitSelection(Set<String> selected,List<Map<String,String>> rows){
 final ids=rows.map((r)=>r['id']).whereType<String>().toSet();
 return selected.containsAll(ids)?(Set<String>.of(selected)..removeAll(ids)):{...selected,...ids};
}
String studioSearchExportText(Map<String,String> row,{required bool titles,required bool full,String Function(String)? excerptOf}){
 if(!full)return excerptOf?.call(studioSearchHitText(row))??studioSearchHitText(row);
 return [for(final part in studioSearchStoredParts(row))'${titles?'عنوان مفهرس':studioSearchFieldLabel(part.field)}:\n${part.text.isEmpty?'[الحقل مفهرس لكن نصه المخزن غير متاح]':part.text}'].join('\n\n');
}
String studioSearchFieldLabel(String field)=>switch(field){
 'foot'=>'الحواشي (foot)',
 'both'=>'المتن والحواشي',
 _=>'المتن',
};
List<({String field,String text})> studioSearchStoredParts(Map<String,String> row){
 final field=row['matched_field']??'body';
 return [if(field=='body'||field=='both')(field:'body',text:readableText(row['body']??'')),if(field=='foot'||field=='both')(field:'foot',text:readableText(row['foot']??''))];
}
String studioSearchHitText(Map<String,String> row){
 final body=readableText(row['body']??''),foot=readableText(row['foot']??'');
 const unavailable='[الحقل مفهرس لكن نصه المخزن غير متاح]';
 switch(row['matched_field']){
   case 'foot':return foot.isEmpty?unavailable:foot;
   case 'both':return 'المتن:\n${body.isEmpty?unavailable:body}\n\nالحواشي (foot):\n${foot.isEmpty?unavailable:foot}';
   default:return row['matched_field']=='body'&&body.isEmpty?unavailable:body;
 }
}
Map<String,String> studioDecodeFieldHit(String line,String requestedField){
 final fields=line.split('\t');
 if(fields.length!=4||!RegExp(r'^[1-9]\d*-[1-9]\d*$').hasMatch(fields[0])||!['body','foot','both'].contains(fields[1])||(requestedField=='foot'&&fields[1]!='foot'))throw const FormatException('Invalid field search response');
 final body=utf8.decode(base64Decode(fields[2])),foot=utf8.decode(base64Decode(fields[3]));
 if((fields[1]=='foot'&&body.isNotEmpty)||(fields[1]=='body'&&foot.isNotEmpty))throw const FormatException('Unexpected unmatched field');
 return {'id':fields[0],'matched_field':fields[1],'body':body,'foot':foot};
}
// Rank loaded stored fields; no change to Lucene matching.
Set<String> studioProximityWords(String text)=>norm(text).split(RegExp(r'[^a-zA-Z0-9\u0660-\u0669\u0621-\u063A\u0641-\u064A]+')).where((w)=>w.isNotEmpty).toSet();
int? studioProximitySpan(String text,Set<String> words){
 if(words.isEmpty||words.length>32)return null;
 final tokens=norm(text).split(RegExp(r'[^a-zA-Z0-9\u0660-\u0669\u0621-\u063A\u0641-\u064A]+')).where((w)=>w.isNotEmpty).take(20000).toList();
 final counts=<String,int>{};int left=0;int? best;
 for(var right=0;right<tokens.length;right++){
   final word=tokens[right];if(words.contains(word))counts[word]=(counts[word]??0)+1;
   while(counts.length==words.length&&left<=right){
     final span=right-left+1;if(best==null||span<best)best=span;
     final old=tokens[left++];if(counts.containsKey(old)){final n=counts[old]!-1;if(n==0){counts.remove(old);}else{counts[old]=n;}}
   }
 }
 return best;
}
List<Map<String,String>> studioRankProximity(List<Map<String,String>> rows,String query){
 final words=studioProximityWords(query);
 if(words.isEmpty||words.length>32)return rows;
 final ranked=<({Map<String,String> row,int? span,int rank})>[];
 for(var i=0;i<rows.length;i++){
   int? best;
   for(final part in studioSearchStoredParts(rows[i])){
     final span=studioProximitySpan(part.text,words);if(span!=null&&(best==null||span<best))best=span;
   }
   ranked.add((row:rows[i],span:best,rank:i));
 }
 ranked.sort((a,b){final c=(a.span??0x7fffffff).compareTo(b.span??0x7fffffff);return c!=0?c:a.rank.compareTo(b.rank);});
 return ranked.map((r)=>r.row).toList();
}

extension AdvancedSearch on _LibraryScreenState {
  Future<Map<String,dynamic>> fieldResearch(StudioLinkedScope? plan,Set<int>? ids,String field,String mode,String term,String exclude,int limit,{StudioSearchCancellation? cancellation})async{
    cancellation?.check();
    if(!['foot','both'].contains(field))throw const FormatException('Invalid search field');
    final exact=plan?.bySource;
    final linked=plan!=null;
    Map<String,dynamic> result(int count,List<Map<String,String>> hits)=>{'count':count,'rows':exact==null?hits:studioMapAliasHits(hits,exact),'alias_search':linked,'source_loaded':hits.length,'skipped':plan?.skipped??0,'missing_books':plan?.missingBooks??0};
    if(exact!=null?exact.isEmpty:ids!=null&&ids.isEmpty)return result(0,<Map<String,String>>[]);
    if(!researchReady||!scopedReady||bridge==null||java==null||jars==null)throw StateError('مساعد البحث المتقدم غير جاهز');
    final temporary=await Directory.systemTemp.createTemp('shamela_field_search_');
    Process? process;
    try{
      final packed=await rootBundle.loadString('bridge/FieldSearchReader.class.gz.b64');
      final bytes=gzip.decode(base64Decode(packed.trim()));
      if(bytes.length!=7929)throw const FormatException('Unexpected field search helper length');
      await File('${temporary.path}\\FieldSearchReader.class').writeAsBytes(bytes,flush:true);
      final scopeKind=exact!=null?'exact':ids!=null?'books':'all';
      String scopeFile='';
      if(scopeKind!='all'){
        final file=File('${temporary.path}\\scope.txt');
        final keys=exact!=null?exact.keys:(ids!.toList()..sort()).map((id)=>'$id');
        await file.writeAsString(keys.join('\n'),flush:true);scopeFile=file.path;
      }
      cancellation?.check();
      process=await Process.start(java!,['-Xmx768m','-cp','${temporary.path};${bridge!.path};$jars\\*','FieldSearchReader',path(r'database\store\page'),mode,scopeFile,term,'$limit',exclude,field,scopeKind]);
      cancellation?.attach(process);
      final out=process.stdout.transform(utf8.decoder).join(),err=process.stderr.transform(utf8.decoder).join();
      final data=await Future.wait<Object>([out,err,process.exitCode]).timeout(const Duration(seconds:120));
      cancellation?.check();
      if(data[2]!=0)throw StateError(str(data[1]));
      int? count;final hits=<Map<String,String>>[],seen=<String>{};
      for(final line in LineSplitter.split(data[0] as String)){
        final fields=line.split('\t');
        if(fields.length==2&&fields[0]=='TOTAL'){
          if(count!=null)throw const FormatException('Duplicate count');
          count=int.parse(fields[1]);continue;
        }
        final hit=studioDecodeFieldHit(line,field),id=hit['id']!;
        if(!seen.add(id)||(exact!=null&&!exact.containsKey(id))||(exact==null&&ids!=null&&!ids.contains(studioPageKey(id).book)))throw const FormatException('Invalid or repeated source ID');
        hits.add(hit);
      }
      if(count==null||count<0||hits.length!=(count<limit?count:limit))throw const FormatException('Incomplete field search response');
      return result(count,hits);
    }catch(_){process?.kill();rethrow;}
    finally{cancellation?.release();try{await temporary.delete(recursive:true);}catch(_){}}
  }

  Future<StudioLinkedScope?> prepareLinkedSearch(Set<int> books,{required bool includeMultiple,StudioSearchCancellation? cancellation})async{
    cancellation?.check();
    if(books.isEmpty)return null;
    if(books.length==1&&!includeMultiple){
      final scope=studioAliases.searchScope(books.first);
      if(scope==null)return null;
      return StudioLinkedScope()..add(scope.bySource,skippedPositions:scope.skipped);
    }
    if(books.length>100)throw const FormatException('البحث المرتبط يدعم حتى 100 كتاب في الطلب؛ اختر نطاقًا أصغر أو ألغ خيار تضمين الروابط.');
    final merged=StudioLinkedScope();
    for(final id in books.toList()..sort()){
      cancellation?.check();
      final scope=studioAliases.searchScope(id,includeDirect:true);
      if(scope==null){merged.missingBooks++;}
      else{merged.add(scope.bySource,skippedPositions:scope.skipped);}
      // Yield between books; no original database writes.
      await Future<void>.delayed(Duration.zero);
    }
    cancellation?.check();
    return merged;
  }
  Future<Map<String,dynamic>> aliasScopedResearch(StudioLinkedScope scope,String mode,String term,String exclude,int limit,{StudioSearchCancellation? cancellation})async{
    cancellation?.check();
    final sources=scope.bySource;
    if(sources.isEmpty)return {'count':0,'rows':<Map<String,String>>[],'alias_search':true,'source_loaded':0,'skipped':scope.skipped,'missing_books':scope.missingBooks};
    if(!researchReady||bridge==null||java==null||jars==null)throw StateError('محرك البحث غير جاهز');
    final temporary=await Directory.systemTemp.createTemp('shamela_alias_search_');
    Process? process;
    try{
      final packed=await rootBundle.loadString('bridge/AliasScopedReader.class.gz.b64');
      final bytes=gzip.decode(base64Decode(packed.trim()));
      if(bytes.length!=4964)throw const FormatException('Unexpected alias search helper length');
      await File('${temporary.path}\\AliasScopedReader.class').writeAsBytes(bytes,flush:true);
      final file=File('${temporary.path}\\exact-ids.txt');
      await file.writeAsString(sources.keys.join('\n'),flush:true);
      cancellation?.check();
      process=await Process.start(java!,['-Xmx768m','-cp','${temporary.path};${bridge!.path};$jars\\*','AliasScopedReader',path(r'database\store\page'),mode,file.path,term,'$limit',exclude]);
      cancellation?.attach(process);
      final out=process.stdout.transform(utf8.decoder).join(),err=process.stderr.transform(utf8.decoder).join();
      final data=await Future.wait<Object>([out,err,process.exitCode]).timeout(const Duration(seconds:120));
      cancellation?.check();
      if(data[2]!=0)throw StateError(str(data[1]));
      int? count;
      final hits=<Map<String,String>>[];
      for(final line in LineSplitter.split(data[0] as String)){
        final fields=line.split('\t');
        if(fields.length==2&&fields[0]=='TOTAL'){
          if(count!=null)throw const FormatException('Duplicate count');
          count=int.parse(fields[1]);continue;
        }
        if(fields.length!=2||!sources.containsKey(fields[0]))throw const FormatException('Invalid exact source response');
        hits.add({'id':fields[0],'body':utf8.decode(base64Decode(fields[1])),'foot':''});
      }
      if(count==null||count<0||hits.length!=(count<limit?count:limit))throw const FormatException('Incomplete source search response');
      return {'count':count,'rows':studioMapAliasHits(hits,sources),'alias_search':true,'source_loaded':hits.length,'skipped':scope.skipped,'missing_books':scope.missingBooks};
    }catch(_){process?.kill();rethrow;}
    finally{cancellation?.release();try{await temporary.delete(recursive:true);}catch(_){}}
  }

  // Scope IDs are passed in a private temporary file, not a Windows command line.
  Future<Map<String,dynamic>> scopedResearch(String index,String mode,Set<int>? ids,String term,String exclude,int limit,{StudioSearchCancellation? cancellation})async{
    cancellation?.check();
    if(!scopedReady||bridge==null||java==null||jars==null)throw Exception(scopedError.isEmpty?'مساعد البحث متعدد النطاقات غير جاهز':scopedError);
    if(ids!=null&&ids.isEmpty)return {'count':0,'rows':<Map<String,String>>[]};
    final temporary=await Directory.systemTemp.createTemp('shamela_scope_');
    Process? process;
    try{
      String scopeFile='';
      if(ids!=null){
        final file=File('${temporary.path}\\scope.txt');
        final ordered=ids.toList()..sort();
        await file.writeAsString(ordered.join('\n'),flush:true);scopeFile=file.path;
      }
      cancellation?.check();
      process=await Process.start(java!,['-Xmx768m','-cp','${bridge!.path};$jars\\*','ScopedReader',path('database\\store\\$index'),mode,scopeFile,term,'$limit',exclude]);
      cancellation?.attach(process);
      final out=process.stdout.transform(utf8.decoder).join(),err=process.stderr.transform(utf8.decoder).join();
      final data=await Future.wait<Object>([out,err,process.exitCode]).timeout(const Duration(seconds:120));
      cancellation?.check();
      if(data[2]!=0)throw Exception(str(data[1]));
      int? count;final rows=<Map<String,String>>[];
      for(final line in LineSplitter.split(data[0] as String)){
        final fields=line.split('\t');
        if(fields.length==2&&fields[0]=='TOTAL'){count=int.tryParse(fields[1]);continue;}
        if(fields.length!=3||!RegExp(r'^\d+-\d+$').hasMatch(fields[0]))continue;
        final book=int.parse(fields[0].split('-').first);
        if(ids!=null&&!ids.contains(book))throw const FormatException('Result outside requested scope');
        rows.add({'id':fields[0],'body':utf8.decode(base64Decode(fields[1])),'foot':''});
      }
      if(count==null)throw const FormatException('Missing result count');
      return {'count':count,'rows':rows};
    }on TimeoutException{process?.kill();throw Exception('انتهت مهلة البحث المتقدم. جرّب نطاقًا أصغر أو عبارة أدق.');}
    catch(_){process?.kill();rethrow;}
    finally{cancellation?.release();try{await temporary.delete(recursive:true);}catch(_){}}
  }
  Future<Set<int>?> chooseSearchScope(BuildContext parent,Set<int> initial)async{
    final ids=Set<int>.of(initial);String q='';int? cat;bool selectedOnly=false;
    final groups=<int,List<int>>{};
    for(final b in books){final id=b['book_id'] as int,c=b['book_category'];if(c is int)(groups[c]??=[]).add(id);}
    final lectureIds=books.where((b)=>b['book_type']==6).map((b)=>b['book_id'] as int).toList();
    final legacyMembers=<int,List<int>>{for(final g in _legacyGroups.where((g)=>g.available))g.id:books.where(g.matches).map((b)=>b['book_id'] as int).toList()};
    return showDialog<Set<int>>(context:parent,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
      final rows=books.where((b)=>(!selectedOnly||ids.contains(b['book_id']))&&inCategory(b,cat)&&norm('${b['book_name']} ${b['author_name']}').contains(norm(q.trim()))).toList();
      Widget collection(String label,List<int> members){
        final n=members.where(ids.contains).length;
        return CheckboxListTile(dense:true,tristate:true,value:n==0?false:n==members.length?true:null,title:Text(label,maxLines:2,overflow:TextOverflow.ellipsis),subtitle:Text('$n / ${members.length}'),onChanged:members.isEmpty?null:(_)=>change((){if(n==members.length)ids.removeAll(members);else ids.addAll(members);}));
      }
      return AlertDialog(title:const Text('تحديد نطاق البحث'),content:SizedBox(width:1000,height:540,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text('${ids.length} كتابًا محددًا • الاختيار لا يكرر الكتاب عند وجوده في مجموعتين'),
        Wrap(spacing:8,runSpacing:4,children:[
          OutlinedButton(onPressed:()=>change(()=>ids.addAll(byId.keys)),child:const Text('تحديد الكل')),
          OutlinedButton(onPressed:()=>change(()=>ids.clear()),child:const Text('إلغاء الكل')),
          OutlinedButton(onPressed:()=>change(()=>ids.addAll(favorites)),child:const Text('إضافة المفضلة')),
          FilterChip(label:const Text('المحدد فقط'),selected:selectedOnly,onSelected:(v)=>change(()=>selectedOnly=v)),
        ]),
        const Divider(),
        Expanded(child:Row(children:[
          SizedBox(width:270,child:ListView(children:[
            collection('المحاضرات المفرغة',lectureIds),
            for(final c in categories)collection(str(c['category_name']),groups[c['category_id']]??<int>[]),
            const Divider(),const Padding(padding:EdgeInsets.all(8),child:Text('مجموعات الشاملة القديمة (مطابقة أو تقريبية)')),
            for(final g in _legacyGroups.where((g)=>g.available))collection(g.name,legacyMembers[g.id]??<int>[]),
          ])),
          const VerticalDivider(width:20),
          Expanded(child:Column(children:[
            TextField(autofocus:true,decoration:const InputDecoration(hintText:'ابحث بالكتاب أو المؤلف',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>q=v)),
            DropdownButton<int?>(isExpanded:true,value:cat,items:[const DropdownMenuItem<int?>(value:null,child:Text('جميع الأقسام')), ...categories.map((c)=>DropdownMenuItem<int?>(value:c['category_id'] as int,child:Text(str(c['category_name']),overflow:TextOverflow.ellipsis)))],onChanged:(v)=>change(()=>cat=v)),
            Row(children:[Expanded(child:Text('${rows.length} سجل')),TextButton(onPressed:()=>change(()=>ids.addAll(rows.map((b)=>b['book_id'] as int))),child:const Text('تحديد المعروض')),TextButton(onPressed:()=>change(()=>ids.removeAll(rows.map((b)=>b['book_id'] as int))),child:const Text('إلغاء المعروض'))]),
            Expanded(child:ListView.builder(itemCount:rows.length,itemBuilder:(_,i){final b=rows[i],id=rows[i]['book_id'] as int;return CheckboxListTile(dense:true,value:ids.contains(id),title:Text(str(b['book_name']),maxLines:2,overflow:TextOverflow.ellipsis),subtitle:Text(str(b['author_name']),maxLines:1,overflow:TextOverflow.ellipsis),onChanged:(v)=>change((){if(v==true)ids.add(id);else ids.remove(id); }));})),
          ])),
        ])),
      ])),actions:[TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إلغاء')),FilledButton(onPressed:ids.isEmpty?null:()=>Navigator.pop(dialog,Set<int>.of(ids)),child:const Text('اعتماد النطاق'))]);
    })));
  }
  Future<void> restoreResearchBackup()async{
    if(profile==null||!profileWritable){notice('التخزين الشخصي غير متاح. لم يتم استيراد أي بيانات.');return;}
    String filename='',message='';bool busy=false;
    Map<String,dynamic>? loaded;
    await showDialog<void>(context:studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
      return AlertDialog(title:const Text('استيراد نسخة الباحث'),content:SizedBox(width:650,child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        const Text('استيراد ملف JSON صادر من Shamela Modern. الدمج يحافظ على الملاحظات الحالية، ولا يستبدل الإعدادات أو المواضع الموجودة، ولا يمس كتب الشاملة.'),
        TextField(enabled:!busy,decoration:const InputDecoration(labelText:'مسار ملف النسخة الاحتياطية'),onChanged:(v)=>change((){filename=v;loaded=null;message='';})),
        if(message.isNotEmpty)Padding(padding:const EdgeInsets.only(top:10),child:SelectableText(message)),
      ])),actions:[
        TextButton(onPressed:busy?null:()=>Navigator.pop(dialog),child:const Text('إغلاق')),
        OutlinedButton(onPressed:busy?null:()async{
          change((){busy=true;message='';loaded=null;});
          try{
            final file=File(filename.trim().replaceAll('"',''));
            if(!await file.exists()||await file.length()>100*1024*1024)throw const FormatException('الملف غير موجود أو حجمه يتجاوز 100 MB');
            final raw=jsonDecode(await file.readAsString());
            if(raw is! Map||raw['format']!='shamela-modern-research'||raw['version']!=1)throw const FormatException('صيغة النسخة غير معروفة');
            for(final k in ['saved','projects','favorites','recent','searchHistory']){if(raw[k] is! List)throw FormatException('حقل غير صالح: $k');}
            if(raw['pageRefs'] is! Map)throw const FormatException('مواضع غير صالحة');
            final data=Map<String,dynamic>.from(raw);
            final validProjects=(data['projects'] as List).every((x)=>x is Map&&x['id'] is String&&x['name'] is String);
            final validSaved=(data['saved'] as List).every((x)=>x is Map&&x['book'] is int&&x['pageId'] is int&&x['text'] is String&&x['citation'] is String&&(x['projects']==null||(x['projects'] is List&&(x['projects'] as List).every((v)=>v is String))));
            if(!validProjects||!validSaved)throw const FormatException('بيانات المشروعات أو الفوائد غير صالحة');
            if(!(data['projects'] as List).every((x)=>validDraft(x['draft'])))throw const FormatException('بنية مسودة بحث غير صالحة');
            if(ctx.mounted)change((){loaded=data;message='النسخة صالحة للدمج: ${(data['saved'] as List).length} فائدة، ${(data['projects'] as List).length} مشروع. لن تُحذف بيانات حالية.';});
          }catch(e){if(ctx.mounted)change(()=>message='تعذر قراءة النسخة: $e');}
          finally{if(ctx.mounted)change(()=>busy=false);}
        },child:const Text('فحص النسخة')),
        FilledButton(onPressed:busy||loaded==null?null:(){
          final data=loaded!;
          try{
            final mergedProjects=projects.map((p)=>Map<String,dynamic>.from(p)).toList();
            final mergedSaved=saved.map((p)=>Map<String,dynamic>.from(p)).toList();
            final mapping=<String,String>{};
            final stamp=DateTime.now().microsecondsSinceEpoch;int seq=0;
            for(final raw in data['projects'] as List){
              final x=Map<String,dynamic>.from(raw as Map),old=str(raw['id']);
              x['sourceBooks']=studioProjectBooks(x['sourceBooks'],byId.keys.toSet()).toList();
              final existing=mergedProjects.where((p)=>p['id']==old).toList();
              if(existing.isNotEmpty&&existing.first['name']==x['name']&&jsonEncode(existing.first['draft']??[])==jsonEncode(x['draft']??[])){if(!existing.first.containsKey('sourceBooks')&&((x['sourceBooks'] as List).isNotEmpty)){existing.first['sourceBooks']=x['sourceBooks'];}mapping[old]=old;continue;}
              String id=old;
              while(mergedProjects.any((p)=>p['id']==id)){id='import-$stamp-${seq++}';}
              x['id']=id;mapping[old]=id;mergedProjects.add(x);
            }
            int added=0;
            for(final raw in data['saved'] as List){
              final x=Map<String,dynamic>.from(raw as Map);
              final same=mergedSaved.indexWhere((p)=>p['book']==x['book']&&p['pageId']==x['pageId']&&p['text']==x['text']&&str(p['note'])==str(x['note'])&&str(p['title'])==str(x['title']));
              final links=membership(x).where(mapping.containsKey).map((id)=>mapping[id]!).toSet();
              if(same>=0){
                mergedSaved[same]['projects']={...membership(mergedSaved[same]),...links}.toList();
                continue;
              }
              x['projects']=links.toList();
              mergedSaved.add(x);added++;
            }
            final fav={...favorites,...(data['favorites'] as List).whereType<int>()};
            final refs=Map<int,int>.of(pageRefs);
            for(final entry in (data['pageRefs'] as Map).entries){final key=int.tryParse(str(entry.key));if(key!=null&&entry.value is int)refs.putIfAbsent(key,()=>entry.value as int);}
            final history={...searchHistory,...(data['searchHistory'] as List).whereType<String>()}.take(20).toList();
            final recipes=studioMergeRecipes(searchRecipes,data['searchRecipes']);
            final trail=studioMergeReadingHistory(readingTrail,data['readingTrail'],byId.keys.toSet());
            final marks=studioPageMarks([...pageMarks,...(data['pageMarks'] is List?(data['pageMarks'] as List).take(2000):const [])],byId.keys.toSet());
            final collections=studioMergeCollections(personalCollections,data['personalCollections'],byId.keys.toSet());
            final sessions=studioMergeSessions(readingSessions,data['readingSessions'],byId.keys.toSet());
            final programs=studioMergePrograms(readingPrograms,data['readingPrograms'],byId.keys.toSet());
            final last={...recent,...(data['recent'] as List).whereType<int>()}.where(byId.containsKey).take(12).toList();
            // Commit to SQLite first; do not alter UI state if writing fails.
            writeProfile(overrides:{'recent':last,'favorites':fav.toList(),'pageRefs':refs.map((k,v)=>MapEntry('$k',v)),'saved':mergedSaved,'projects':mergedProjects,'searchHistory':history,'searchRecipes':recipes.map((r)=>r.toJson()).toList(),'readingTrail':trail,'pageMarks':marks,'personalCollections':collections.map((x)=>x.toJson()).toList(),'readingSessions':sessions.map((x)=>x.toJson()).toList(),'readingPrograms':programs.map((p)=>p.toJson()).toList()});
            refreshState((){projects..clear()..addAll(mergedProjects);saved..clear()..addAll(mergedSaved);favorites..clear()..addAll(fav);pageRefs..clear()..addAll(refs);recent..clear()..addAll(last);searchHistory..clear()..addAll(history);searchRecipes..clear()..addAll(recipes);readingTrail..clear()..addAll(trail);pageMarks..clear()..addAll(marks);personalCollections..clear()..addAll(collections);readingSessions..clear()..addAll(sessions);readingPrograms..clear()..addAll(programs);});
            change((){loaded=null;message='تم الدمج بنجاح. أضيفت $added فائدة دون حذف المحفوظات الموجودة.';});
          }catch(e){change(()=>message='تعذر الدمج: $e');}
        },child:const Text('دمج البيانات')),
      ]);
    })));
  }
}
