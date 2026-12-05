part of 'main.dart';

typedef ScienceRecord=({String id,String body,String extra,String third});
String scienceFold(String value)=>norm(value).replaceAll(RegExp(r'[\u06D6-\u06ED]'),'').replaceAll(RegExp(r'\s+'),' ').trim();
({int total,List<ScienceRecord> rows}) decodeScienceRows(String output,String kind){
 final rows=<ScienceRecord>[];int? total;
 final pattern=RegExp(kind=='aya'?r'^\d+$':r'^\d+-\d+$');
 for(final line in LineSplitter.split(output)){
   final p=line.split('\t');
   if(p.length==2&&p.first=='TOTAL'){total=int.tryParse(p[1]);continue;}
   if(p.length!=4||!pattern.hasMatch(p.first))throw const FormatException('Invalid science index response');
   String decode(int i)=>utf8.decode(base64Decode(p[i]));
   rows.add((id:p[0],body:decode(1),extra:decode(2),third:decode(3)));
 }
 if(total==null||total<rows.length)throw const FormatException('Invalid science index count');
 if(kind=='aya')rows.sort((a,b)=>int.parse(a.id).compareTo(int.parse(b.id)));
 return (total:total,rows:rows);
}
String verseDisplay(ScienceRecord row,String field)=>field=='majma'?row.extra:field=='amiri'?row.third:row.body;

// Imported references are not a shipped or certified Quran edition.
// Preserve letters; remove combining vowel/recitation marks only.
String studioVerseKey(String value)=>value.replaceAll(RegExp(r'[\u064B-\u065F\u0670\u06D6-\u06ED\u0640]'),'').replaceAll(RegExp(r'\s+'),' ').trim();
typedef StudioVerseReference=({int surah,int ayah,String text});
List<StudioVerseReference> studioParseVerseReferences(String content){
 final result=<StudioVerseReference>[],seen=<String>{};
 for(var raw in LineSplitter.split(content)){
   raw=raw.replaceFirst('\uFEFF','').trim();if(raw.isEmpty||raw.startsWith('#'))continue;
   final columns=raw.contains('\t')?raw.split('\t'):raw.split('|');
   if(columns.length!=3)throw const FormatException('استخدم ثلاثة حقول: رقم السورة، رقم الآية، النص');
   final s=int.tryParse(arabicDigits(columns[0].trim())),a=int.tryParse(arabicDigits(columns[1].trim())),text=columns[2].trim();
   if(s==null||s<1||s>114||a==null||a<1||a>286||studioVerseKey(text).isEmpty||text.length>12000||!seen.add('$s:$a'))throw const FormatException('مرجع مكرر أو غير صالح');
   result.add((surah:s,ayah:a,text:text));if(result.length>7000)throw const FormatException('عدد السجلات أكبر من الحد المسموح');
 }
 if(result.isEmpty)throw const FormatException('لم يُعثر على مراجع');
 return result;
}
String studioVerseRefLabel(StudioVerseReference row)=>'${row.surah}:${row.ayah}';
Map<String,List<String>> studioMatchVerseReferences(List<ScienceRecord> rows,List<StudioVerseReference> refs){
 final byText=<String,Set<String>>{},out=<String,List<String>>{};
 for(final ref in refs)(byText[studioVerseKey(ref.text)]??={}).add(studioVerseRefLabel(ref));
 for(final row in rows){
   final ids=<String>{};
   for(final text in [row.body,row.extra,row.third]){final key=studioVerseKey(text);if(key.isNotEmpty)ids.addAll(byText[key]??const <String>{});}
   if(ids.isNotEmpty)out[row.id]=ids.toList()..sort();
 }
 return out;
}

extension ScientificIndexes on _LibraryScreenState {
 Future<({int total,List<ScienceRecord> rows})> readScientificIndex(String kind,{String query=''})async{
   if(!['aya','esnad'].contains(kind))throw ArgumentError('Invalid index');
   if(java==null||jars==null)throw StateError('محرك القراءة غير جاهز');
   final temp=await Directory.systemTemp.createTemp('shamela_scientific_');
   Process? process;
   try{
     final packed=await rootBundle.loadString('bridge/ScienceReader.class.gz.b64');
     final bytes=gzip.decode(base64Decode(packed.trim()));
     if(bytes.length!=5858)throw const FormatException('Unexpected science helper length');
     await File('${temp.path}\\ScienceReader.class').writeAsBytes(bytes,flush:true);
     process=await Process.start(java!,['-Xmx512m','-cp','${temp.path};$jars\\*','ScienceReader',path('database\\store\\$kind'),kind,query]);
     final result=await Future.wait<Object>([process.stdout.transform(utf8.decoder).join(),process.stderr.transform(utf8.decoder).join(),process.exitCode]).timeout(const Duration(seconds:90));
     if(result[2]!=0)throw StateError(str(result[1]));
     return decodeScienceRows(result[0] as String,kind);
   }on TimeoutException{process?.kill();throw StateError('انتهت مهلة قراءة الفهرس');}
   catch(_){process?.kill();rethrow;}
   finally{try{await temp.delete(recursive:true);}catch(_){}}
 }
 Future<void> showVerseIndex({BuildContext? parent})async{
   final future=readScientificIndex('aya');
   String filter='',field='majma',referenceFile='',referenceError='';bool exact=false,importing=false;
   Map<String,List<String>> referenceMatches={};
   List<StudioVerseReference>? remembered;
   try{final saved=savedDataset('verses');if(saved!=null){remembered=studioParseVerseReferences(saved.content);referenceFile=saved.name;}}catch(e){referenceError='تعذر تحميل مرجع الآيات: $e';}
   await showDialog<void>(context:parent??studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
     return AlertDialog(title:const Text('فهرس الآيات القرآنية الأصلي'),content:SizedBox(width:900,height:570,child:FutureBuilder<({int total,List<ScienceRecord> rows})>(future:future,builder:(ctx,snap){
       if(snap.hasError)return SingleChildScrollView(child:SelectableText(str(snap.error)));
       if(!snap.hasData)return const Center(child:CircularProgressIndicator());
       final data=snap.data!,q=scienceFold(filter);
       if(remembered!=null){referenceMatches=studioMatchVerseReferences(data.rows,remembered!);remembered=null;}
       final referenceQuery=RegExp(r'^\d{1,3}:\d{1,3}$').hasMatch(arabicDigits(filter.trim()))?arabicDigits(filter.trim()):null;
       final refCounts=<String,int>{};for(final values in referenceMatches.values){for(final ref in values){refCounts[ref]=(refCounts[ref]??0)+1;}}
       Future<void> importReferences()async{
         if(importing)return;change((){importing=true;referenceError='';});
         try{final picked=await fs.openFile(acceptedTypeGroups:const [fs.XTypeGroup(label:'TSV / TXT',extensions:['tsv','txt'])]);if(picked==null)return;
           final file=File(picked.path);if(await file.length()>4*1024*1024)throw const FormatException('الملف أكبر من 4 MiB');
           final content=await file.readAsString();final refs=studioParseVerseReferences(content);final matches=studioMatchVerseReferences(data.rows,refs);
           if(!ctx.mounted)return;keepDataset('verses',(name:picked.name,content:content));
           if(ctx.mounted)change((){referenceMatches=matches;referenceFile=picked.name;});
         }catch(e){if(ctx.mounted)change(()=>referenceError=str(e));}
         finally{if(ctx.mounted)change(()=>importing=false);}
       }
       final shown=data.rows.where((r)=>referenceQuery!=null?(referenceMatches[r.id]?.contains(referenceQuery)??false):q.isEmpty||r.id==arabicDigits(filter.trim())||[r.body,r.extra,r.third].any((v)=>exact?scienceFold(v)==q:scienceFold(v).contains(q))).toList();
       return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
         const Text('النصوص من فهرس الشاملة المحلي دون إعادة صياغة. الأرقام معرّفات داخلية وليست أرقام الآيات في السور. اختيار التفسير ينفذ بحثًا لفظيًا فقط.'),
         const SizedBox(height:8),
         Wrap(spacing:10,runSpacing:4,crossAxisAlignment:WrapCrossAlignment.center,children:[OutlinedButton.icon(onPressed:importing?null:importReferences,icon:const Icon(Icons.file_open_outlined),label:const Text('استيراد مراجع السور والآيات')),if(referenceFile.isNotEmpty)Text('مطابقات نصية: ${referenceMatches.length} • $referenceFile'),if(referenceFile.isNotEmpty)TextButton(onPressed:importing?null:(){try{forgetDataset('verses');change((){referenceMatches={};referenceFile='';});}catch(e){change(()=>referenceError=str(e));}},child:const Text('إزالة المرجع'))]),
         const Text('ملف محلي UTF-8: سورة | آية | نص (أو TSV). يحفظ المرجع محليًا. المطابقة النصية ليست اعتمادًا للمصدر؛ المراجع المتكررة تُعرض بوصفها ملتبسة.'),
         if(referenceError.isNotEmpty)SelectableText(referenceError,maxLines:2),
         TextField(autofocus:true,decoration:const InputDecoration(hintText:'نص الآية، المعرف الداخلي، أو سورة:آية بعد الاستيراد',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>filter=v)),
         Row(children:[
           Expanded(child:Text('${shown.length} / ${data.total} سجل')),
           FilterChip(label:const Text('مطابقة النص كاملًا'),selected:exact,onSelected:(v)=>change(()=>exact=v)),
           DropdownButton<String>(value:field,items:const [DropdownMenuItem(value:'majma',child:Text('الرسم المخزن: majma')),DropdownMenuItem(value:'amiri',child:Text('الرسم المخزن: amiri')),DropdownMenuItem(value:'body',child:Text('النص المخزن: body'))],onChanged:(v){if(v!=null)change(()=>field=v);}),
         ]),
         const Divider(),
         Expanded(child:shown.isEmpty?const Center(child:Text('لا توجد نتائج مطابقة')):ListView.separated(itemCount:shown.length,separatorBuilder:(_,__)=>const Divider(),itemBuilder:(_,i){
           final row=shown[i],text=verseDisplay(row,field);
           return ListTile(title:SelectableText(text.isEmpty?'لا يوجد نص في الحقل المحدد':text,style:const TextStyle(fontFamily:'Traditional Arabic',fontSize:26,height:1.8)),subtitle:Text('معرف الفهرس: ${row.id}${referenceMatches[row.id]==null?'':' • مرجع مستورد ${referenceMatches[row.id]!.join('، ')}${referenceMatches[row.id]!.length>1||referenceMatches[row.id]!.any((r)=>(refCounts[r]??0)>1)?' (ملتبس)':' (مطابقة نصية)'}'}'),trailing:Wrap(children:[
             IconButton(tooltip:'نسخ النص كما هو',onPressed:text.isEmpty?null:()=>Clipboard.setData(ClipboardData(text:text)),icon:const Icon(Icons.copy)),
             IconButton(tooltip:'مقابلة التفاسير لفظيًا',onPressed:row.body.trim().isEmpty?null:()=>showParallelSources('quran',parent:ctx,initialTerm:row.body),icon:const Icon(Icons.compare_arrows)),
             IconButton(tooltip:'بحث لفظي في كتب التفسير',onPressed:row.body.trim().isEmpty?null:()=>showScienceHub('quran',initialTerm:row.body),icon:const Icon(Icons.manage_search)),
           ]));
         })),
       ]);
     })),actions:[TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إغلاق'))]);
   })));
 }
 Future<void> showIsnadIndex({BuildContext? parent})async{
   String query='',submitted='',error='';bool busy=false;
   int? total;List<ScienceRecord> rows=[];
   await showDialog<void>(context:parent??studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
     Future<void> run()async{
       if(busy||query.trim().isEmpty)return;
       final value=query.trim();
       change((){busy=true;rows=[];total=null;error='';submitted=value;});
       try{final result=await readScientificIndex('esnad',query:arabicDigits(value));if(ctx.mounted)change((){rows=result.rows;total=result.total;});}
       catch(e){if(ctx.mounted)change(()=>error=str(e));}
       finally{if(ctx.mounted)change(()=>busy=false);}
     }
     return AlertDialog(title:const Text('فهرس الأسانيد الأصلي'),content:SizedBox(width:900,height:550,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       const Text('بحث حرفي مبسط في حقل الإسناد المخزن أو بمعرف السجل الكامل. يعرض البيانات كما هي، وقد تكون مرمزة. تكرار المعرف لا يعني تكرار السند. لا يستنتج صحة الحديث أو هوية الرواة.'),
       const SizedBox(height:8),
       Row(children:[Expanded(child:TextField(autofocus:true,enabled:!busy,decoration:const InputDecoration(hintText:'نص من حقل الإسناد أو معرف مثل 711-11'),onChanged:(v)=>change(()=>query=v),onSubmitted:(_)=>run())),const SizedBox(width:8),FilledButton(onPressed:busy||query.trim().isEmpty?null:run,child:const Text('بحث'))]),
       if(busy)const LinearProgressIndicator(),
       if(error.isNotEmpty)SelectableText(error),
       if(total!=null)Padding(padding:const EdgeInsets.all(8),child:Text('$total سجل مطابق لعبارة «$submitted» • عرض ${rows.length} (حتى 200)')),
       const Divider(),
       Expanded(child:ListView.separated(itemCount:rows.length,separatorBuilder:(_,__)=>const Divider(),itemBuilder:(_,i){
         final row=rows[i],parts=row.id.split('-');
         final book=byId[int.tryParse(parts.first)];
         return ListTile(title:SelectableText(row.body.isEmpty?'حقل الإسناد فارغ':row.body,style:const TextStyle(fontFamily:'Traditional Arabic',fontSize:22)),subtitle:Text('معرف السجل: ${row.id} • حقل hadeeth: ${row.extra}\n${book==null?'معرف كتاب غير مؤكد':str(book['book_name'])}'),trailing:Wrap(children:[IconButton(tooltip:'نسخ السجل الأصلي',onPressed:()=>Clipboard.setData(ClipboardData(text:jsonEncode({'id':row.id,'body':row.body,'hadeeth':row.extra,'third':row.third}))),icon:const Icon(Icons.copy)),IconButton(tooltip:'تحقق من وجود الصفحة المرشحة ومعاينتها',icon:const Icon(Icons.visibility_outlined),onPressed:book==null?null:()async{
           final pageId=int.tryParse(parts.last);
           if(pageId==null)return;
           final meta=pageMeta(book['book_id'] as int,pageId);
           if(meta==null){notice('لم يُعثر على صفحة محلية بهذا المعرف');return;}
           await showDialog<void>(context:ctx,builder:(confirm)=>AlertDialog(title:const Text('موضع محتمل للإسناد'),content:Text('${citation(book,meta)}\nتطابق معرف الكتاب والصفحة لا يثبت أن هذا الإسناد وارد في الموضع. راجع النص يدويًا.'),actions:[TextButton(onPressed:()=>Navigator.pop(confirm),child:const Text('إلغاء')),FilledButton(onPressed:(){Navigator.pop(confirm);previewHit(ctx,book,pageId,meta,'');},child:const Text('معاينة الصفحة'))]));
         })]));
       })),
     ])),actions:[TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إغلاق'))]);
   })));
 }
}
