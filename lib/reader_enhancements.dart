part of 'main.dart';

// The text and offsets come from one pass through the original page markup.
// A heading is recognized only by the source's explicit heading tags.
class ReaderPage{
 const ReaderPage(this.text,this.headings);
 final String text;
 final List<({int start,int end})> headings;
}
ReaderPage parseReaderPage(String source){
 final fragment=html.parseFragment(source),out=StringBuffer();
 final headings=<({int start,int end})>[];
 bool atLineStart=true;
 void append(String value){
   if(value.isEmpty)return;
   out.write(value);atLineStart=value.endsWith('\n');
 }
 void boundary(){if(out.isNotEmpty&&!atLineStart)append('\n');}
 const blocks={'p','div','section','article','blockquote','li','ul','ol','h1','h2','h3','h4','h5','h6','tr','pre'};
 const headingTags={'h1','h2','h3','h4','h5','h6'};
 void visit(dom.Node node){
   if(node is dom.Text){append(node.data);return;}
   if(node is dom.Element){
     final tag=node.localName;
     if(tag=='script'||tag=='style')return;
     if(tag=='br'){append('\n');return;}
     if(tag=='hr'){boundary();return;}
     final isHeading=headingTags.contains(tag)||node.attributes['data-type']=='title';
     final block=blocks.contains(tag)||isHeading;
     if(block)boundary();
     final start=out.length;
     for(final child in node.nodes){visit(child);}
     if(isHeading&&out.length>start)headings.add((start:start,end:out.length));
     if(tag=='td'||tag=='th')append(' ');
     if(block)boundary();
     return;
   }
   for(final child in node.nodes){visit(child);}
 }
 visit(fragment);
 final raw=out.toString(),text=raw.trim(),offset=raw.length-raw.trimLeft().length;
 final ranges=<({int start,int end})>[];
 headings.sort((a,b)=>a.start.compareTo(b.start));
 for(final h in headings){
   final a=(h.start-offset).clamp(0,text.length).toInt(),b=(h.end-offset).clamp(0,text.length).toInt();
   if(a>=b)continue;
   if(ranges.isNotEmpty&&a<=ranges.last.end){
     final last=ranges.removeLast();
     ranges.add((start:last.start,end:b>last.end?b:last.end));
   }else{ranges.add((start:a,end:b));}
 }
 return ReaderPage(text,List.unmodifiable(ranges));
}

String studioSelectedText(String text,TextSelection selection){
 if(!selection.isValid||selection.isCollapsed||selection.start<0||selection.end>text.length)return '';
 return text.substring(selection.start,selection.end);
}
typedef StudioPageMatch=({int start,int end,String before,String hit,String after});
List<StudioPageMatch> studioPageMatches(String text,String query,{int contextChars=72,int limit=200}){
 final results=<StudioPageMatch>[];
 for(final range in studioArabicHighlightRanges(text,query).take(limit)){
   var start=(range.start-contextChars).clamp(0,text.length).toInt();
   if(start>0&&start<text.length&&text.codeUnitAt(start)>=0xdc00&&text.codeUnitAt(start)<=0xdfff)start--;
   final end=studioSafeEnd(text,(range.end+contextChars).clamp(0,text.length).toInt());
   results.add((start:range.start,end:range.end,before:text.substring(start,range.start),hit:text.substring(range.start,range.end),after:text.substring(range.end,end)));
 }
 return results;
}
extension ReaderEnhancements on _LibraryScreenState{
 Future<void> showPageMatches()async{
   final book=selected,pg=currentPageId,generation=ticket,text=body;
   if(book==null||pg==null||loading||text.isEmpty)return;
   final reference=citation(book,pages[pos]);
   String term=highlight;
   await showDialog<void>(context:studioContext,builder:(d)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
     final matches=studioPageMatches(text,term);
     return AlertDialog(title:const Text('البحث داخل الصفحة الحالية'),content:SizedBox(width:720,height:470,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       Text(reference,style:TextStyle(color:muted,fontSize:12)),
       const SizedBox(height:8),TextFormField(initialValue:term,autofocus:true,decoration:const InputDecoration(hintText:'كلمة أو عدة كلمات منفردة',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>term=v)),
       const SizedBox(height:8),Text(matches.length==200?'أول 200 تطابق':'${matches.length} تطابقًا · مطابقة كلمات بعد التطبيع العربي'),
       const Divider(),
       Expanded(child:matches.isEmpty?const Center(child:Text('اكتب كلمة موجودة في الصفحة')):ListView.separated(itemCount:matches.length,separatorBuilder:(_,__)=>const Divider(height:1),itemBuilder:(_,i){
         final m=matches[i];
         return ListTile(title:Text.rich(TextSpan(children:[TextSpan(text:m.before),TextSpan(text:m.hit,style:const TextStyle(backgroundColor:Color(0xffefd58a),color:Color(0xff29271e))),TextSpan(text:m.after)]),style:TextStyle(fontFamily:readerFont,fontSize:20,height:1.6)),subtitle:Text('التطابق ${i+1}'),trailing:IconButton(tooltip:'نسخ الكلمة الأصلية مع المصدر',onPressed:()=>Clipboard.setData(ClipboardData(text:'${m.hit}\n\n$reference')),icon:const Icon(Icons.copy,size:18)));
       })),
     ])),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إغلاق')),FilledButton(onPressed:(){if(mounted&&ticket==generation&&bookId==book['book_id']&&currentPageId==pg)setting(()=>highlight=term.trim());Navigator.pop(d);},child:const Text('تمييز في الصفحة'))]);
   })));
 }

 TextSpan formattedReaderText(){
   final style=TextStyle(fontSize:size,height:spacing,color:ink,fontFamily:readerFont,fontFamilyFallback:studioArabicFallbacks);
   final text=body.isEmpty?'لا يوجد نص معروض في هذه الصفحة.':body;
   final cached=pageCache['$bookId-$currentPageId'];
   return formattedPageText(text,cached,highlight,style);
 }
 TextSpan formattedPageText(String text,ReaderPage? cached,String term,TextStyle style){
   if(!formatHeadings||cached==null||cached.text!=text||cached.headings.isEmpty)return marked(text,term,style);
   final spans=<TextSpan>[];
   int cursor=0;
   for(final h in cached.headings){
     if(h.start>cursor)spans.add(marked(text.substring(cursor,h.start),term,style));
     spans.add(marked(text.substring(h.start,h.end),term,style.copyWith(color:accent,fontWeight:FontWeight.bold,fontSize:(style.fontSize??size)+2)));
     cursor=h.end;
   }
   if(cursor<text.length)spans.add(marked(text.substring(cursor),term,style));
   return TextSpan(style:style,children:spans);
 }
 Future<String> probeScientificIndexes()async{
   if(java==null||jars==null||bridge==null)throw StateError('محرك Java غير جاهز');
   final temp=await Directory.systemTemp.createTemp('shamela_probe_');
   final report=StringBuffer('Shamela Modern — Lucene schema report\nRead-only; no book text exported.\n');
   try{
     final packed=await rootBundle.loadString('bridge/IndexProbe.class.gz.b64');
     final bytes=gzip.decode(base64Decode(packed.trim()));
     if(bytes.length!=5008)throw const FormatException('Unexpected probe length');
     await File('${temp.path}\\IndexProbe.class').writeAsBytes(bytes,flush:true);
     for(final name in ['aya','esnad','title','page']){
       report.writeln('\n=== $name ===');
       final location=path('database\\store\\$name');
       if(!await Directory(location).exists()){report.writeln('Index directory missing');continue;}
       Process? proc;
       try{
         proc=await Process.start(java!,['-Xmx512m','-cp','${temp.path};$jars\\*','IndexProbe',location]);
         final result=await Future.wait<Object>([proc.stdout.transform(utf8.decoder).join(),proc.stderr.transform(utf8.decoder).join(),proc.exitCode]).timeout(const Duration(seconds:45));
         if(result[2]!=0)report.writeln('Index probe failed: ${result[1]}');
         else report.writeln(result[0]);
       }catch(e){proc?.kill();report.writeln('Index probe failed: $e');}
     }
     return report.toString();
   }finally{try{await temp.delete(recursive:true);}catch(_){}}
 }
 Future<void> showIndexProbe()async{
   final future=probeScientificIndexes();
   await showDialog<void>(context:studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:FutureBuilder<String>(future:future,builder:(ctx,snap){
     final result=snap.data;
     return AlertDialog(title:const Text('فحص الفهارس العلمية'),content:SizedBox(width:780,height:490,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       const Text('يفحص أسماء الحقول وأنواعها وعدد السجلات وبعض المعرفات في فهارس الآيات والأسانيد والعناوين والصفحات. لا يعدل الفهارس ولا يرسل البيانات تلقائيًا.'),
       const Divider(),
       Expanded(child:snap.hasError?SingleChildScrollView(child:SelectableText(str(snap.error))):result==null?const Center(child:CircularProgressIndicator()):SingleChildScrollView(child:SelectableText(result,textDirection:TextDirection.ltr,style:const TextStyle(fontFamily:'Consolas',fontSize:13)))),
     ])),actions:[TextButton.icon(onPressed:result==null?null:()async{await Clipboard.setData(ClipboardData(text:result));if(ctx.mounted)notice('نُسخ تقرير الفهارس');},icon:const Icon(Icons.copy),label:const Text('نسخ التقرير')),TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إغلاق'))]);
   })));
 }
}
