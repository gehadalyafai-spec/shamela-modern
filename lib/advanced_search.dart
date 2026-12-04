part of 'main.dart';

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
extension AdvancedSearch on _LibraryScreenState {
  Future<StudioLinkedScope?> prepareLinkedSearch(Set<int> books,{required bool includeMultiple})async{
    if(books.isEmpty)return null;
    if(books.length==1&&!includeMultiple){
      final scope=studioAliases.searchScope(books.first);
      if(scope==null)return null;
      return StudioLinkedScope()..add(scope.bySource,skippedPositions:scope.skipped);
    }
    if(books.length>100)throw const FormatException('البحث المرتبط يدعم حتى 100 كتاب في الطلب؛ اختر نطاقًا أصغر أو ألغ خيار تضمين الروابط.');
    final merged=StudioLinkedScope();
    for(final id in books.toList()..sort()){
      final scope=studioAliases.searchScope(id,includeDirect:true);
      if(scope==null){merged.missingBooks++;}
      else{merged.add(scope.bySource,skippedPositions:scope.skipped);}
      // Yield between books; no original database writes.
      await Future<void>.delayed(Duration.zero);
    }
    return merged;
  }
  Future<Map<String,dynamic>> aliasScopedResearch(StudioLinkedScope scope,String mode,String term,String exclude,int limit)async{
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
      process=await Process.start(java!,['-Xmx768m','-cp','${temporary.path};${bridge!.path};$jars\\*','AliasScopedReader',path(r'database\store\page'),mode,file.path,term,'$limit',exclude]);
      final out=process.stdout.transform(utf8.decoder).join(),err=process.stderr.transform(utf8.decoder).join();
      final data=await Future.wait<Object>([out,err,process.exitCode]).timeout(const Duration(seconds:120));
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
    finally{try{await temporary.delete(recursive:true);}catch(_){}}
  }

  // Scope IDs are passed in a private temporary file, not a Windows command line.
  Future<Map<String,dynamic>> scopedResearch(String index,String mode,Set<int>? ids,String term,String exclude,int limit)async{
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
      process=await Process.start(java!,['-Xmx768m','-cp','${bridge!.path};$jars\\*','ScopedReader',path('database\\store\\$index'),mode,scopeFile,term,'$limit',exclude]);
      final out=process.stdout.transform(utf8.decoder).join(),err=process.stderr.transform(utf8.decoder).join();
      final data=await Future.wait<Object>([out,err,process.exitCode]).timeout(const Duration(seconds:120));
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
    finally{try{await temporary.delete(recursive:true);}catch(_){}}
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
              final existing=mergedProjects.where((p)=>p['id']==old).toList();
              if(existing.isNotEmpty&&existing.first['name']==x['name']&&jsonEncode(existing.first['draft']??[])==jsonEncode(x['draft']??[])){mapping[old]=old;continue;}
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
            final last={...recent,...(data['recent'] as List).whereType<int>()}.where(byId.containsKey).take(12).toList();
            final payload=jsonEncode({'recent':last,'favorites':fav.toList(),'pageRefs':refs.map((k,v)=>MapEntry('$k',v)),'saved':mergedSaved,'projects':mergedProjects,'searchHistory':history,'night':night,'tone':tone,'fontSize':size,'spacing':spacing,'font':readerFont,'studio':studioPreferences});
            // Commit to SQLite first; do not alter UI state if writing fails.
            profile!.execute('INSERT OR REPLACE INTO preferences(id,data) VALUES(1,?)',[payload]);
            refreshState((){projects..clear()..addAll(mergedProjects);saved..clear()..addAll(mergedSaved);favorites..clear()..addAll(fav);pageRefs..clear()..addAll(refs);recent..clear()..addAll(last);searchHistory..clear()..addAll(history);});
            change((){loaded=null;message='تم الدمج بنجاح. أضيفت $added فائدة دون حذف المحفوظات الموجودة.';});
          }catch(e){change(()=>message='تعذر الدمج: $e');}
        },child:const Text('دمج البيانات')),
      ]);
    })));
  }
}
