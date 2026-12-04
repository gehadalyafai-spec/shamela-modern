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

extension ReaderEnhancements on _LibraryScreenState{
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
