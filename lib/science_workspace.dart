part of 'main.dart';

/// User-supplied scientific references. Never synthesize a relation or grading.
typedef StudioSourceLink=({String topic,int book,int page,String witness,String attribution});
List<StudioSourceLink> studioParseSourceLinks(String content,Set<int> knownBooks){
 final out=<StudioSourceLink>[],seen=<String>{};
 for(final raw in LineSplitter.split(content)){
   final line=raw.replaceFirst('\uFEFF','').trim();
   if(line.isEmpty||line.startsWith('#'))continue;
   final p=line.split('\t');
   if(p.length!=5)throw const FormatException('خمسة أعمدة مفصولة بتبويب: الموضوع، الكتاب، الصفحة، شاهد النص، المصدر');
   final topic=p[0].trim(),book=int.tryParse(arabicDigits(p[1].trim())),page=int.tryParse(arabicDigits(p[2].trim())),witness=p[3].trim(),attribution=p[4].trim();
   if(topic.isEmpty||topic.length>300||book==null||!knownBooks.contains(book)||page==null||page<=0||witness.length<5||witness.length>3000||attribution.isEmpty||attribution.length>500)throw const FormatException('مرجع غير صالح أو كتاب غير معروف');
   if(!seen.add(jsonEncode([topic,book,page,witness,attribution])))throw const FormatException('مرجع مكرر');
   out.add((topic:topic,book:book,page:page,witness:witness,attribution:attribution));
   if(out.length>5000)throw const FormatException('الحد 5000 سجل');
 }
 if(out.isEmpty)throw const FormatException('لا توجد مراجع');
 return out;
}
String studioWitnessFold(String value)=>value.replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'),'').replaceAll(RegExp(r'\s+'),' ').trim();
bool studioWitnessMatches(String body,String witness){
 final text=studioWitnessFold(witness);
 return text.length>=5&&studioWitnessFold(body).contains(text);
}

/// Imported root/form assertions retain their source and are not an analyzer.
typedef StudioLexiconEntry=({String root,String form,String source});
List<StudioLexiconEntry> studioParseLexicon(String content){
 final out=<StudioLexiconEntry>[],seen=<String>{};
 for(final raw in LineSplitter.split(content)){
   final line=raw.replaceFirst('\uFEFF','').trim();
   if(line.isEmpty||line.startsWith('#'))continue;
   final p=line.split('\t');
   if(p.length!=3)throw const FormatException('ثلاثة أعمدة مفصولة بتبويب: الجذر، الصيغة، المصدر');
   final root=studioWitnessFold(p[0]),form=p[1].trim(),source=p[2].trim();
   if(!RegExp(r'^[\u0621-\u063A\u0641-\u064A]{2,6}$').hasMatch(root)||!RegExp(r'^[\u0621-\u063A\u0641-\u065F\u0670]{2,60}$').hasMatch(form)||source.isEmpty||source.length>500||!seen.add(jsonEncode([root,form,source])))throw const FormatException('مدخل لغوي غير صالح أو مكرر');
   out.add((root:root,form:form,source:source));
   if(out.length>20000)throw const FormatException('الحد 20000 مدخل');
 }
 if(out.isEmpty)throw const FormatException('لا توجد مداخل');
 return out;
}
List<String> studioLexiconForms(List<StudioLexiconEntry> entries,String root)=>entries.where((e)=>e.root==studioWitnessFold(root)).map((e)=>e.form).toSet().toList();

typedef StudioDataset=({String name,String content});
const studioDatasetKinds={'sources','lexicon','narrators','verses'};
const studioDatasetMaxBytes=4*1024*1024;
void studioCheckDataset(String kind,StudioDataset value){
 if(!studioDatasetKinds.contains(kind)||value.name.trim().isEmpty||value.name.length>255||value.content.isEmpty||utf8.encode(value.content).length>studioDatasetMaxBytes)throw const FormatException('ملف مرجعي غير صالح أو يتجاوز 4 MiB');
}
void studioEnsureDatasets(Database db)=>db.execute('CREATE TABLE IF NOT EXISTS scientific_datasets(kind TEXT PRIMARY KEY,name TEXT NOT NULL,content TEXT NOT NULL,updated TEXT NOT NULL)');
StudioDataset? studioReadDataset(Database db,String kind){
 if(!studioDatasetKinds.contains(kind))throw const FormatException('نوع مرجع غير صالح');
 final table=db.select("SELECT name FROM sqlite_master WHERE type='table' AND name='scientific_datasets'");
 if(table.isEmpty)return null;
 final rows=db.select('SELECT name,content FROM scientific_datasets WHERE kind=?',[kind]);
 if(rows.isEmpty)return null;
 final value=(name:rows.single['name'] as String,content:rows.single['content'] as String);
 studioCheckDataset(kind,value);return value;
}
void studioWriteDataset(Database db,String kind,StudioDataset value){
 studioCheckDataset(kind,value);studioEnsureDatasets(db);
 db.execute('INSERT OR REPLACE INTO scientific_datasets(kind,name,content,updated) VALUES(?,?,?,?)',[kind,value.name,value.content,DateTime.now().toIso8601String()]);
}
void studioDeleteDataset(Database db,String kind){
 if(!studioDatasetKinds.contains(kind))throw const FormatException('نوع مرجع غير صالح');
 studioEnsureDatasets(db);db.execute('DELETE FROM scientific_datasets WHERE kind=?',[kind]);
}
extension StudioReferenceStorage on _LibraryScreenState{
 StudioDataset? savedDataset(String kind)=>profile==null?null:studioReadDataset(profile!,kind);
 void keepDataset(String kind,StudioDataset file){
   if(profile==null||!profileWritable)throw StateError('التخزين الشخصي غير متاح؛ لم يُحفظ الملف');
   studioWriteDataset(profile!,kind,file);
 }
 void forgetDataset(String kind){
   if(profile==null||!profileWritable)throw StateError('التخزين الشخصي غير متاح');
   studioDeleteDataset(profile!,kind);
 }
}
Future<({String name,String content})?> studioOpenTextDataset()async{
 final file=await fs.openFile(acceptedTypeGroups:const [fs.XTypeGroup(label:'UTF-8 TSV',extensions:['tsv','txt'])]);
 if(file==null)return null;
 final source=File(file.path);
 if(await source.length()>4*1024*1024)throw const FormatException('الملف أكبر من 4 MiB');
 return (name:file.name,content:await source.readAsString());
}

typedef StudioNarrator=({String id,String name});
typedef StudioNarratorChain=({String id,String topic,String source,List<StudioNarrator> narrators});
List<StudioNarratorChain> studioParseNarratorChains(String content){
 final metadata=<String,({String topic,String source})>{},positions=<String,Map<int,StudioNarrator>>{},names=<String,String>{};
 var count=0;
 for(final raw in LineSplitter.split(content)){
   final line=raw.replaceFirst('\uFEFF','').trim();if(line.isEmpty||line.startsWith('#'))continue;
   final p=line.split('\t');if(p.length!=6)throw const FormatException('ستة أعمدة: السند، الموضع، معرف الراوي، اسمه، الموضوع، المصدر');
   final chain=p[0].trim(),position=int.tryParse(arabicDigits(p[1].trim())),id=p[2].trim(),name=p[3].trim(),topic=p[4].trim(),source=p[5].trim();
   if(chain.isEmpty||chain.length>80||position==null||position<1||position>60||id.isEmpty||id.length>80||name.isEmpty||name.length>300||topic.isEmpty||topic.length>300||source.isEmpty||source.length>1000)throw const FormatException('مدخل إسناد غير صالح');
   if(names.containsKey(id)&&names[id]!=name)throw const FormatException('تعارض اسم الراوي لمعرف واحد في الملف');
   names[id]=name;
   final previous=metadata[chain];
   if(previous!=null&&(previous.topic!=topic||previous.source!=source))throw const FormatException('تعارض موضوع السند أو مصدره');
   metadata[chain]=(topic:topic,source:source);
   final rows=positions[chain]??=<int,StudioNarrator>{};
   if(rows.containsKey(position))throw const FormatException('موضع راوٍ مكرر في السند');
   rows[position]=(id:id,name:name);
   if(++count>20000||positions.length>3000)throw const FormatException('الحد 20000 راوٍ في 3000 سند');
 }
 final result=<StudioNarratorChain>[];
 for(final entry in positions.entries){
   final rows=entry.value,info=metadata[entry.key]!;
   if(List<int>.generate(rows.length,(i)=>i+1).any((i)=>!rows.containsKey(i)))throw const FormatException('ترقيم مواضع الرواة يجب أن يبدأ من 1 ويتتابع دون فجوات');
   result.add((id:entry.key,topic:info.topic,source:info.source,narrators:[for(var i=1;i<=rows.length;i++)rows[i]!]));
 }
 if(result.isEmpty)throw const FormatException('لا توجد أسانيد');
 return result;
}
class StudioNarratorNode{
 StudioNarratorNode(this.narrator);
 final StudioNarrator narrator;
 final children=<String,StudioNarratorNode>{};
 final ends=<StudioNarratorChain>[];
 int count=0;
}
Map<String,StudioNarratorNode> studioNarratorTree(List<StudioNarratorChain> chains){
 final roots=<String,StudioNarratorNode>{};
 for(final chain in chains){
   var children=roots;
   StudioNarratorNode? node;
   for(final narrator in chain.narrators){
     node=children.putIfAbsent(narrator.id,()=>StudioNarratorNode(narrator));
     node.count++;children=node.children;
   }
   node?.ends.add(chain);
 }
 return roots;
}

extension ScienceWorkspace on _LibraryScreenState{
 Future<void> showSourceLinks({BuildContext? parent,String initialTopic=''})async{
   String query=initialTopic,name='',error='';bool busy=false;
   List<StudioSourceLink> links=[];
   try{final saved=savedDataset('sources');if(saved!=null){links=studioParseSourceLinks(saved.content,byId.keys.toSet());name=saved.name;}}catch(e){error='تعذر تحميل المرجع المحلي: $e';}
   final checked=<int,String>{};
   await showDialog<void>(context:parent??studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
     final filtered=<int>[for(var i=0;i<links.length;i++)if(norm('${links[i].topic} ${links[i].attribution}').contains(norm(query.trim())))i];
     Future<void> load()async{
       change((){busy=true;error='';});
       try{final file=await studioOpenTextDataset();if(file==null)return;
         final parsed=studioParseSourceLinks(file.content,byId.keys.toSet());
         if(!ctx.mounted)return;keepDataset('sources',file);
         if(ctx.mounted)change((){links=parsed;name=file.name;checked.clear();});
       }catch(e){if(ctx.mounted)change(()=>error=str(e));}
       finally{if(ctx.mounted)change(()=>busy=false);}
     }
     Future<void> verify(int i)async{
       if(busy)return;final link=links[i];
       change((){busy=true;error='';});
       try{
         final meta=pageMeta(link.book,link.page);
         if(meta==null)throw StateError('معرف الصفحة غير موجود في ملف الكتاب');
         final text=await readPageText('${link.book}-${link.page}');
         if(ctx.mounted)change(()=>checked[i]=studioWitnessMatches(text,link.witness)?'وجد الشاهد في المتن':'لم يوجد الشاهد في المتن');
       }catch(e){if(ctx.mounted)change(()=>checked[i]='تعذر التحقق: $e');}
       finally{if(ctx.mounted)change(()=>busy=false);}
     }
     return Dialog.fullscreen(child:Scaffold(backgroundColor:surface,appBar:AppBar(title:const Text('مختبر المراجع العلمية'),leading:IconButton(onPressed:()=>Navigator.pop(dialog),icon:const Icon(Icons.close))),body:Padding(padding:const EdgeInsets.all(20),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       studioBanner('روابط يراجعها الباحث','استيراد مواضع التفسير أو الروايات أو التراجم من ملف محلي، ثم التحقق من وجود الشاهد النصي.',Icons.fact_check_outlined),
       const SizedBox(height:10),
       const Text('TSV: الموضوع، معرف الكتاب، معرف الصفحة الداخلي، شاهد من المتن، نسبة المرجع. وجود الشاهد لا يثبت صحة الإسناد أو الحكم أو علاقة التفسير. يحفظ الملف المستورد محليًا في ملف الباحث ويُستبدل فقط باستيراد ملف جديد؛ لا يعني حفظه اعتماده.'),
       Wrap(spacing:10,runSpacing:5,crossAxisAlignment:WrapCrossAlignment.center,children:[FilledButton.icon(onPressed:busy?null:load,icon:const Icon(Icons.file_open_outlined),label:const Text('استيراد ملف المراجع')),Text(name.isEmpty?'لم يستورد ملف':'$name • ${links.length} سجل'),if(links.isNotEmpty)Text('${checked.length} محاولة تحقق'),if(name.isNotEmpty)TextButton(onPressed:busy?null:(){try{forgetDataset('sources');change((){links=[];name='';checked.clear();});}catch(e){change(()=>error=str(e));}},child:const Text('إزالة المرجع المحلي'))]),
       TextFormField(initialValue:query,decoration:const InputDecoration(labelText:'الموضوع أو المصدر',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>query=v)),
       if(busy)const LinearProgressIndicator(),if(error.isNotEmpty)SelectableText(error),
       const Divider(),
       Expanded(child:filtered.isEmpty?const Center(child:Text('لا توجد مراجع مطابقة. استورد ملفًا موثقًا أولًا.')):ListView.separated(itemCount:filtered.length,separatorBuilder:(_,__)=>const Divider(height:1),itemBuilder:(_,index){
         final i=filtered[index],link=links[i],book=byId[link.book]!;
         return ListTile(title:Text(link.topic),subtitle:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
           Text('${str(book['book_name'])} · ${link.book}-${link.page}'),
           SelectableText(link.witness,maxLines:4),Text('النسبة المستوردة: ${link.attribution}'),
           if(checked[i]!=null)Text(checked[i]!,style:TextStyle(color:checked[i]=='وجد الشاهد في المتن'?accent:muted)),
         ]),trailing:Wrap(children:[
           IconButton(tooltip:'التحقق من الشاهد',onPressed:busy?null:()=>verify(i),icon:const Icon(Icons.fact_check_outlined)),
           IconButton(tooltip:'معاينة الصفحة',onPressed:busy?null:()=>previewHit(ctx,book,link.page,pageMeta(link.book,link.page),link.witness),icon:const Icon(Icons.visibility_outlined)),
         ]));
       })),
     ]))));
   })));
 }
 Future<void> showLexiconWorkspace({BuildContext? parent,String initialRoot=''})async{
   String rootQuery=initialRoot,name='',error='';bool busy=false;
   List<StudioLexiconEntry> entries=[];
   try{final saved=savedDataset('lexicon');if(saved!=null){entries=studioParseLexicon(saved.content);name=saved.name;}}catch(e){error='تعذر تحميل المعجم المحلي: $e';}
   final selectedForms=<String>{};
   final scope=scienceBookIds(books,scienceCategoryIds('language',categories));
   await showDialog<void>(context:parent??studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
     final root=studioWitnessFold(rootQuery),matches=entries.where((e)=>e.root==root).toList();
     final forms=studioLexiconForms(entries,root);
     Future<void> load()async{
       change((){busy=true;error='';});
       try{final file=await studioOpenTextDataset();if(file==null)return;final parsed=studioParseLexicon(file.content);
         if(!ctx.mounted)return;keepDataset('lexicon',file);
         if(ctx.mounted)change((){entries=parsed;name=file.name;selectedForms.clear();});
       }catch(e){if(ctx.mounted)change(()=>error=str(e));}
       finally{if(ctx.mounted)change(()=>busy=false);}
     }
     return Dialog.fullscreen(child:Scaffold(backgroundColor:surface,appBar:AppBar(title:const Text('مختبر الجذور والصيغ'),leading:IconButton(onPressed:()=>Navigator.pop(dialog),icon:const Icon(Icons.close))),body:Padding(padding:const EdgeInsets.all(20),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       studioBanner('من الجذر إلى الشاهد','صيغ من معجم مستورد مع نسبتها إلى مصدرها، ثم بحث لفظي في كتب اللغة.',Icons.translate),
       const SizedBox(height:10),
       const Text('استورد TSV: الجذر، الصيغة، المصدر. لا يستنتج البرنامج الجذر آليًا، ولا يعد الملف معجمًا معتمدًا. اختر حتى 30 صيغة للبحث بأي كلمة في الفهرس.'),
       Wrap(spacing:10,runSpacing:6,crossAxisAlignment:WrapCrossAlignment.center,children:[
         FilledButton.icon(onPressed:busy?null:load,icon:const Icon(Icons.file_open_outlined),label:const Text('استيراد معجم الصيغ')),
         Text(name.isEmpty?'لم يستورد معجم':'$name • ${entries.length} مدخل محفوظ محليًا'),
         if(name.isNotEmpty)TextButton(onPressed:busy?null:(){try{forgetDataset('lexicon');change((){entries=[];name='';selectedForms.clear();});}catch(e){change(()=>error=str(e));}},child:const Text('إزالة المعجم المحلي')),
         Text('نطاق اللغة: ${scope.length} كتابًا'),
       ]),
       TextFormField(initialValue:rootQuery,decoration:const InputDecoration(labelText:'الجذر كما ورد في الملف',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change((){rootQuery=v;selectedForms.clear();})),
       if(busy)const LinearProgressIndicator(),if(error.isNotEmpty)SelectableText(error),
       Wrap(spacing:10,runSpacing:5,crossAxisAlignment:WrapCrossAlignment.center,children:[
         Text('${forms.length} صيغة · ${selectedForms.length}/30 محددة'),
         TextButton(onPressed:forms.isEmpty?null:()=>change((){selectedForms..clear()..addAll(forms.take(30));}),child:const Text('تحديد أول 30')),
         TextButton(onPressed:selectedForms.isEmpty?null:()=>change(()=>selectedForms.clear()),child:const Text('مسح التحديد')),
         FilledButton.icon(onPressed:busy||scope.isEmpty||selectedForms.isEmpty?null:()=>showPagedSearch(parent:ctx,initialTerm:selectedForms.join(' '),initialMode:'any',initialBooks:scope),icon:const Icon(Icons.manage_search),label:const Text('بحث موسع بالصيغ')),
       ]),
       const Divider(),
       Expanded(child:matches.isEmpty?const Center(child:Text('لا توجد صيغ لهذا الجذر في الملف المستورد.')):ListView.builder(itemCount:matches.length,itemBuilder:(_,i){
         final entry=matches[i];
         return CheckboxListTile(value:selectedForms.contains(entry.form),title:Text(entry.form),subtitle:Text(entry.source),onChanged:busy?null:(v)=>change((){if(v==true&&selectedForms.length<30){selectedForms.add(entry.form);}else if(v==false){selectedForms.remove(entry.form);}}));
       })),
     ]))));
   })));
 }
 Future<void> showNarratorTree({BuildContext? parent})async{
   String query='',fileName='',error='';bool busy=false;
   List<StudioNarratorChain> chains=[];
   try{final saved=savedDataset('narrators');if(saved!=null){chains=studioParseNarratorChains(saved.content);fileName=saved.name;}}catch(e){error='تعذر تحميل الأسانيد المحلية: $e';}
   await showDialog<void>(context:parent??studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
     final matches=chains.where((c)=>norm('${c.topic} ${c.source} ${c.id}').contains(norm(query.trim()))).toList();
     final selected=matches.take(100).toList(),roots=studioNarratorTree(selected);
     Future<void> load()async{
       change((){busy=true;error='';});
       try{final file=await studioOpenTextDataset();if(file==null)return;final parsed=studioParseNarratorChains(file.content);
         if(!ctx.mounted)return;keepDataset('narrators',file);
         if(ctx.mounted)change((){chains=parsed;fileName=file.name;});
       }catch(e){if(ctx.mounted)change(()=>error=str(e));}
       finally{if(ctx.mounted)change(()=>busy=false);}
     }
     Widget branch(StudioNarratorNode node,String prefix){
       final key='$prefix/${node.narrator.id}';
       return ExpansionTile(key:ValueKey(key),leading:const Icon(Icons.person_outline),title:Text(node.narrator.name),subtitle:Text('معرف مستورد: ${node.narrator.id} · ${node.count} مسار ضمن المعروض'),
         childrenPadding:const EdgeInsetsDirectional.only(start:12),
         children:[
           for(final end in node.ends)ListTile(leading:const Icon(Icons.article_outlined),title:Text(end.topic),subtitle:SelectableText('${end.source}\nمعرف السند المستورد: ${end.id}')),
           for(final child in node.children.values)branch(child,key),
         ]);
     }
     return Dialog.fullscreen(child:Scaffold(backgroundColor:surface,appBar:AppBar(title:const Text('شجرة الأسانيد المستوردة'),leading:IconButton(onPressed:()=>Navigator.pop(dialog),icon:const Icon(Icons.close))),body:Padding(padding:const EdgeInsets.all(20),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       studioBanner('مسارات الرواة','عرض شجري لطرق الإسناد كما ورد ترتيبها في الملف المرجعي.',Icons.account_tree_outlined),
       const SizedBox(height:10),
       const Text('استورد TSV بستة أعمدة: معرف السند، ترتيب الراوي (بدءًا من 1)، معرف الراوي، الاسم، الموضوع، المصدر. تُدمج البدايات المتطابقة بمعرفات صريحة فقط؛ لا يُستنتج اتصال أو صحة أو هوية راوٍ من تشابه الأسماء.'),
       Wrap(spacing:10,runSpacing:6,crossAxisAlignment:WrapCrossAlignment.center,children:[
         FilledButton.icon(onPressed:busy?null:load,icon:const Icon(Icons.file_open_outlined),label:const Text('استيراد أسانيد موثقة')),
         Text(fileName.isEmpty?'لم يستورد ملف':'$fileName • ${chains.length} سند محفوظ محليًا'),
         if(fileName.isNotEmpty)TextButton(onPressed:busy?null:(){try{forgetDataset('narrators');change((){chains=[];fileName='';});}catch(e){change(()=>error=str(e));}},child:const Text('إزالة الأسانيد المحلية')),
         Text('عرض ${selected.length} من ${matches.length} مسار مطابق (حتى 100)'),
       ]),
       TextFormField(initialValue:query,decoration:const InputDecoration(labelText:'الموضوع أو المصدر أو معرف السند',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>query=v)),
       if(busy)const LinearProgressIndicator(),if(error.isNotEmpty)SelectableText(error),
       const Divider(),
       Expanded(child:roots.isEmpty?const Center(child:Text('لا توجد مسارات مستوردة مطابقة.')):ListView.builder(itemCount:roots.length,itemBuilder:(_,i)=>branch(roots.values.elementAt(i),fileName))),
     ]))));
   })));
 }

 Future<void> showParallelSources(String kind,{BuildContext? parent,String initialTerm=''})async{
   final allowed=scienceBookIds(books,scienceCategoryIds(kind,categories));
   final chosen=<int>{};String term=initialTerm,filter='',error='';bool busy=false;
   final results=<int,List<Map<String,String>>>{},counts=<int,int>{},errors=<int,String>{};
   StudioSearchCancellation? active;
   try{await showDialog<void>(context:parent??studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
     final available=books.where((b)=>allowed.contains(b['book_id'])&&commandScore(str(b['book_name']),str(b['author_name']),filter)>0).toList();
     Future<void> run()async{
       if(busy||chosen.isEmpty||term.trim().isEmpty)return;
       final token=StudioSearchCancellation();active=token;final input=term.trim();
       change((){busy=true;error='';results.clear();counts.clear();errors.clear();});
       try{
         for(final id in chosen.toList()){
           token.check();
           try{
             final response=await research('page','phrase',str(id),input,10,cancellation:token);
             token.check();if(!ctx.mounted)return;
             final rows=(response['rows'] as List).cast<Map<String,String>>();
             if(rows.any((r)=>studioResultBookId(r['id']??'')!=id))throw const FormatException('نتيجة خارج الكتاب');
             change((){results[id]=rows.map((r)=>{...r,'matched_field':'body','foot':''}).toList();counts[id]=response['count'] as int;});
           }catch(e){if(token.cancelled)rethrow;if(ctx.mounted)change(()=>errors[id]=str(e));}
         }
       }catch(e){if(ctx.mounted)change(()=>error=token.cancelled?'أُلغي الطلب؛ النتائج المكتملة فقط معروضة.':str(e));}
       finally{if(identical(active,token))active=null;if(ctx.mounted)change(()=>busy=false);}
     }
     void reset(){results.clear();counts.clear();errors.clear();error='';}
     Widget panel(int id){
       final book=byId[id]!,rows=results[id];
       return Container(width:370,decoration:BoxDecoration(color:canvas,border:Border.all(color:line),borderRadius:BorderRadius.circular(12)),padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
         Text(str(book['book_name']),maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(color:ink,fontWeight:FontWeight.bold,fontSize:16)),
         Text(str(book['author_name']),style:TextStyle(color:muted,fontSize:12)),
         if(counts[id]!=null)Text('${counts[id]} مطابقة · أول ${rows!.length} فقط',style:TextStyle(color:accent)),
         if(errors[id]!=null)SelectableText(errors[id]!),
         const Divider(),
         Expanded(child:rows==null?const Center(child:Text('لم ينفذ البحث بعد')):rows.isEmpty?const Center(child:Text('لا توجد مطابقات مباشرة')):ListView.separated(itemCount:rows.length,separatorBuilder:(_,__)=>const Divider(),itemBuilder:(_,i){
           final row=rows[i],p=int.parse(row['id']!.split('-').last);
           return ListTile(contentPadding:EdgeInsets.zero,title:Text.rich(marked(excerpt(studioSearchHitText(row),term),term,TextStyle(color:ink,height:1.6)),maxLines:8,overflow:TextOverflow.ellipsis),subtitle:Text('معرف الموضع: $p'),trailing:IconButton(tooltip:'معاينة المصدر',onPressed:()=>previewHit(ctx,book,p,pageMeta(id,p),term),icon:const Icon(Icons.visibility_outlined)));
         })),
       ]));
     }
     return Dialog.fullscreen(child:Scaffold(backgroundColor:surface,appBar:AppBar(title:Text('مقابلة المصادر · ${scienceNames[kind]??kind}'),leading:IconButton(onPressed:()=>Navigator.pop(dialog),icon:const Icon(Icons.close))),body:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       const Text('ابحث بالعبارة نفسها في 1–4 كتب، واعرض أول عشرة مواضع من الفهرس المباشر لكل كتاب. هذه مقابلة لفظية لا تثبت ارتباط تفسير أو اتحاد حديث أو تعريف معجمي.'),
       const SizedBox(height:8),
       TextFormField(initialValue:term,enabled:!busy,decoration:const InputDecoration(labelText:'العبارة المشتركة',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change((){term=v;reset();})),
       Wrap(spacing:10,runSpacing:5,crossAxisAlignment:WrapCrossAlignment.center,children:[
         Text('${chosen.length}/4 مصادر'),FilledButton.icon(onPressed:busy||chosen.isEmpty||term.trim().isEmpty?null:run,icon:const Icon(Icons.compare_arrows),label:const Text('مقابلة')),
         if(busy)TextButton(onPressed:()=>active?.cancel(),child:const Text('إلغاء')),
         TextButton(onPressed:busy?null:()=>change((){chosen.clear();reset();}),child:const Text('مسح المصادر')),
       ]),
       if(busy)const LinearProgressIndicator(),if(error.isNotEmpty)SelectableText(error),
       Expanded(child:LayoutBuilder(builder:(context,box){
         final picker=Column(children:[TextField(decoration:const InputDecoration(hintText:'تصفية الكتب'),onChanged:(v)=>change(()=>filter=v)),Expanded(child:ListView.builder(itemCount:available.length,itemBuilder:(_,i){final b=available[i],id=b['book_id'] as int;return CheckboxListTile(dense:true,value:chosen.contains(id),title:Text(str(b['book_name']),maxLines:2,overflow:TextOverflow.ellipsis),subtitle:Text(str(b['author_name'])),onChanged:busy?null:(v)=>change((){if(v==true&&chosen.length<4){chosen.add(id);reset();}else if(v==false){chosen.remove(id);reset();}}));}))]);
         final panels=chosen.isEmpty?const Center(child:Text('اختر الكتب للمقابلة')):ListView(scrollDirection:Axis.horizontal,children:[for(final id in chosen)Padding(padding:const EdgeInsetsDirectional.only(end:10),child:panel(id))]);
         if(box.maxWidth<650)return Column(children:[SizedBox(height:180,child:picker),const Divider(),Expanded(child:panels)]);
         return Row(crossAxisAlignment:CrossAxisAlignment.stretch,children:[SizedBox(width:260,child:picker),const SizedBox(width:12),Expanded(child:panels)]);
       })),
     ]))));
   })));}finally{active?.cancel();}
 }

 Widget studioScienceLaunchpad()=>LayoutBuilder(builder:(ctx,box){
   final items=<({String title,String detail,IconData icon,Color color,VoidCallback run})>[
     (title:'القرآن والتفسير',detail:'فهرس الآيات · مقابلة التفاسير',icon:Icons.menu_book_outlined,color:const Color(0xff326b54),run:()=>showScienceHub('quran')),
     (title:'الحديث والروايات',detail:'الأسانيد · مقابلة المصادر',icon:Icons.hub_outlined,color:const Color(0xff92713c),run:()=>showScienceHub('hadith')),
     (title:'اللغة والمعاجم',detail:'الجذور المستوردة · الصيغ',icon:Icons.translate,color:const Color(0xff4b719c),run:()=>showScienceHub('language')),
     (title:'مختبر المراجع',detail:'الشواهد · التحقق من الموضع',icon:Icons.fact_check_outlined,color:const Color(0xff78669b),run:()=>showSourceLinks()),
   ];
   final columns=box.maxWidth>=920?4:box.maxWidth>=450?2:1,w=(box.maxWidth-(columns-1)*10)/columns;
   return Wrap(spacing:10,runSpacing:10,children:[for(final item in items)SizedBox(width:w,child:Material(color:canvas,borderRadius:BorderRadius.circular(14),child:InkWell(borderRadius:BorderRadius.circular(14),onTap:item.run,child:Container(padding:const EdgeInsets.all(15),decoration:BoxDecoration(border:Border.all(color:line),borderRadius:BorderRadius.circular(14)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
     Row(children:[Container(padding:const EdgeInsets.all(10),decoration:BoxDecoration(color:item.color.withAlpha(night?75:30),borderRadius:BorderRadius.circular(10)),child:Icon(item.icon,color:night?ink:item.color,size:25)),const Spacer(),Icon(Icons.arrow_back,size:17,color:muted)]),
     const SizedBox(height:14),Text(item.title,maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:ink,fontWeight:FontWeight.bold,fontSize:16)),const SizedBox(height:4),Text(item.detail,maxLines:2,overflow:TextOverflow.ellipsis,style:TextStyle(color:muted,fontSize:12)),
   ])))))]);
 });
}

extension StudioDatasetReadiness on _LibraryScreenState{
 Future<void> showDatasetReadiness()async{
   final entries=<String,String>{};
   final db=profile;
   for(final kind in studioDatasetKinds){
     if(db==null){entries[kind]='ملف الباحث غير متاح';continue;}
     try{
       final value=studioReadDataset(db,kind);
       if(value==null){entries[kind]='لم يُستورد ملف';continue;}
       final count=switch(kind){
         'sources'=>studioParseSourceLinks(value.content,byId.keys.toSet()).length,
         'lexicon'=>studioParseLexicon(value.content).length,
         'narrators'=>studioParseNarratorChains(value.content).length,
         'verses'=>studioParseVerseReferences(value.content).length,
         _=>throw const FormatException('نوع غير معروف')
       };
       entries[kind]='${value.name} · $count سجل — بنية صالحة، لا يعني اعتمادًا علميًا';
     }catch(e){entries[kind]='تعذر التحقق: $e';}
   }
   const names={'sources':'المراجع والشواهد','lexicon':'الجذور والصيغ','narrators':'الأسانيد والرواة','verses':'مراجع الآيات'};
   final report=[for(final entry in entries.entries)'${names[entry.key]}: ${entry.value}'].join('\n\n');
   await showDialog<void>(context:studioContext,builder:(d)=>AlertDialog(title:const Text('فحص المراجع العلمية المستوردة'),content:SizedBox(width:660,height:360,child:SingleChildScrollView(child:SelectableText(report))),actions:[
     TextButton(onPressed:()=>Clipboard.setData(ClipboardData(text:report)),child:const Text('نسخ التقرير')),
     TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إغلاق')),
   ]));
 }
}
