part of 'main.dart';

const studioReaderThemes=['follow','cream','white','sepia','night','contrast','heritageReader'];
class StudioReaderAppearance{
 const StudioReaderAppearance({this.theme='follow',this.margin=36,this.justified=false,this.expandHonorifics=true});
 final String theme;
 final double margin;
 final bool justified,expandHonorifics;
 factory StudioReaderAppearance.fromJson(Object? raw){
   final map=raw is Map?raw:const <String,Object?>{},value=raw is Map?raw['margin']:null;
   return StudioReaderAppearance(theme:studioReaderThemes.contains(map['theme'])?str(map['theme']):'follow',margin:value is num&&value.isFinite?value.clamp(12,64).toDouble():36,justified:map['justified']==true,expandHonorifics:map['expandHonorifics']!=false);
 }
 Map<String,Object?> toJson()=>{'theme':theme,'margin':margin,'justified':justified,'expandHonorifics':expandHonorifics};
 TextAlign get align=>justified?TextAlign.justify:TextAlign.start;
}
typedef StudioReadingColors=({Color paper,Color ink,Color muted,Color line,Color heading});
StudioReadingColors studioReadingColors(String theme,StudioReadingColors fallback)=>switch(theme){
 'heritageReader'=>(paper:const Color(0xffeee9d5),ink:const Color(0xff211b15),muted:const Color(0xff75674e),line:const Color(0xffcfc3a5),heading:const Color(0xff8b211b)),
 'cream'=>(paper:const Color(0xfffaf5e8),ink:const Color(0xff302d26),muted:const Color(0xff675e50),line:const Color(0xffd6cbb6),heading:const Color(0xff315e49)),
 'white'=>(paper:Colors.white,ink:const Color(0xff222222),muted:const Color(0xff595959),line:const Color(0xffd6d6d6),heading:const Color(0xff245643)),
 'sepia'=>(paper:const Color(0xffead9bc),ink:const Color(0xff392d20),muted:const Color(0xff67513b),line:const Color(0xffc6ae8b),heading:const Color(0xff69491e)),
 'night'=>(paper:const Color(0xff202823),ink:const Color(0xffe7e4d8),muted:const Color(0xffb6c4b8),line:const Color(0xff47554c),heading:const Color(0xffabd3b5)),
 'contrast'=>(paper:const Color(0xff101010),ink:Colors.white,muted:const Color(0xffdddddd),line:const Color(0xff777777),heading:const Color(0xffffe19a)),
 _=>fallback,
};
String studioReaderThemeLabel(String theme)=>switch(theme){'heritageReader'=>'القراءة التراثية','cream'=>'ورق كريمي','white'=>'أبيض نقي','sepia'=>'ورق معتّق','night'=>'ليل هادئ','contrast'=>'تباين مرتفع',_=>'حسب مظهر البرنامج'};
int? studioOrdinalIndex(String input,int count){
 final digits=arabicDigits(input);
 if(!RegExp(r'^[0-9]+$').hasMatch(digits))return null;
 final value=int.tryParse(digits);
 return value==null||value<1||value>count?null:value-1;
}
double studioReaderMargin(double preferred,double width,bool fill)=>preferred.clamp(0.0,((width-100)/2).clamp(0.0,fill?40.0:64.0)).toDouble();


// The text and offsets come from one pass through the original page markup.
// A heading is recognized only by the source's explicit heading tags.
typedef StudioImageRef=({String source,String alt});
typedef StudioPageIllustrations=({List<StudioImageRef> body,List<StudioImageRef> foot});
class ReaderPage{
 const ReaderPage(this.text,this.headings,{this.images=const [],this.sourceRed=const []});
 final String text;
 final List<({int start,int end})> headings,sourceRed;
 final List<StudioImageRef> images;
}
const studioImageByteLimit=8*1024*1024;
const studioImageSourceLimit=12*1024*1024;
const studioImageTypes={'png','jpeg','jpg','gif','webp','bmp'};
bool studioImageDataSource(String value)=>RegExp(r'^data:image/(png|jpeg|jpg|gif|webp|bmp);base64,',caseSensitive:false).hasMatch(value);
List<String>? studioLocalImageSegments(String value){
 try{
   final decoded=Uri.decodeComponent(value.trim()).replaceAll('\\','/');
   if(decoded.isEmpty||decoded.startsWith('/')||decoded.contains(RegExp(r'[:?*<>|"#\x00-\x1f]')))return null;
   final parts=decoded.split('/');
   final reserved=RegExp(r'^(con|prn|aux|nul|com[1-9]|lpt[1-9])(?:\.|$)',caseSensitive:false);
   if(parts.any((p)=>p.isEmpty||p=='.'||p=='..'||p.endsWith('.')||p.endsWith(' ')||reserved.hasMatch(p)))return null;
   final ext=parts.last.split('.').last.toLowerCase();
   return studioImageTypes.contains(ext)?parts:null;
 }catch(_){return null;}
}
bool studioImageBytesSupported(List<int> b){
 if(b.length<12)return false;
 bool starts(List<int> signature)=>b.length>=signature.length&&List<int>.generate(signature.length,(i)=>i).every((i)=>b[i]==signature[i]);
 return starts([137,80,78,71,13,10,26,10])||starts([255,216,255])||starts([71,73,70,56])||starts([66,77])||(starts([82,73,70,70])&&b[8]==87&&b[9]==69&&b[10]==66&&b[11]==80);
}
String studioComparableImagePath(String value)=>Platform.isWindows?value.replaceAll('\\','/').toLowerCase():value;
bool studioPathInsideLibrary(String candidate,String directory){
 final base=studioComparableImagePath(directory).replaceFirst(RegExp(r'/+$'),'');
 return studioComparableImagePath(candidate).startsWith('$base/');
}
Future<Uint8List> studioReadImage(StudioImageRef image,String library,String bookDirectory)async{
 final source=image.source;
 if(source.length>studioImageSourceLimit)throw const FormatException('مرجع الصورة يتجاوز الحد المدعوم');
 Uint8List bytes;
 if(studioImageDataSource(source)){
   bytes=base64Decode(source.substring(source.indexOf(',')+1));
 }else{
   final parts=studioLocalImageSegments(source);
   if(parts==null)throw const FormatException('مرجع صورة غير محلي أو غير مدعوم');
   final libraryReal=await Directory(library).resolveSymbolicLinks();
   final matches=<String,String>{};
   for(final folder in {library,bookDirectory}){
     final candidate=File([folder,...parts].join(Platform.pathSeparator));
     if(!await candidate.exists())continue;
     final actual=await candidate.resolveSymbolicLinks();
     if(!studioPathInsideLibrary(actual,libraryReal))continue;
     matches[studioComparableImagePath(actual)]=actual;
   }
   if(matches.length!=1)throw StateError(matches.isEmpty?'ملف الصورة غير موجود في المسار المحلي الصريح':'مرجع الصورة يطابق أكثر من ملف؛ يلزم التحقق');
   final file=File(matches.values.single);
   if(await file.length()>studioImageByteLimit)throw const FormatException('الصورة أكبر من الحد المدعوم');
   final stream=await file.open();
   try{bytes=await stream.read(studioImageByteLimit+1);}finally{await stream.close();}
 }
 if(bytes.length>studioImageByteLimit||!studioImageBytesSupported(bytes))throw const FormatException('صيغة الصورة غير مدعومة أو الملف تالف');
 return bytes;
}
class StudioInlineImage extends StatefulWidget{
 const StudioInlineImage({super.key,required this.image,required this.library,required this.bookDirectory});
 final StudioImageRef image;
 final String library,bookDirectory;
 @override State<StudioInlineImage> createState()=>_StudioInlineImageState();
}
class _StudioInlineImageState extends State<StudioInlineImage>{
 late Future<Uint8List> _data;
 @override void initState(){super.initState();_load();}
 void _load(){_data=studioReadImage(widget.image,widget.library,widget.bookDirectory);}
 @override void didUpdateWidget(covariant StudioInlineImage old){super.didUpdateWidget(old);if(old.image!=widget.image||old.library!=widget.library||old.bookDirectory!=widget.bookDirectory)_load();}
 @override Widget build(BuildContext context)=>FutureBuilder<Uint8List>(future:_data,builder:(ctx,snap){
   final alt=widget.image.alt;
   Widget unavailable(String message)=>Padding(padding:const EdgeInsets.all(14),child:Column(mainAxisSize:MainAxisSize.min,children:[const Icon(Icons.broken_image_outlined,size:32),const SizedBox(height:6),Text(alt.isEmpty?'صورة من المصدر':alt,textAlign:TextAlign.center),Text(message,textAlign:TextAlign.center,style:Theme.of(ctx).textTheme.bodySmall)]));
   return Card(clipBehavior:Clip.antiAlias,child:snap.hasError?unavailable('تعذر عرض مرجع الصورة: ${snap.error}'):!snap.hasData?const Padding(padding:EdgeInsets.all(24),child:Center(child:CircularProgressIndicator())):Column(children:[
     ConstrainedBox(constraints:const BoxConstraints(maxHeight:650),child:Image.memory(snap.data!,fit:BoxFit.contain,cacheWidth:1400,errorBuilder:(_,__,___)=>unavailable('تعذر فك ترميز الصورة'))),
     if(alt.isNotEmpty)Padding(padding:const EdgeInsets.all(10),child:Text(alt,textAlign:TextAlign.center)),
   ]));
 });
}
bool studioHasImageCaption(String text)=>RegExp(r'(^|\n)\s*(صور من النسخ الخطيه|صور من النسخ الخطية|صوره عنوان المخطوط|صورة عنوان المخطوط|صورة اللوحه|صورة اللوحة|صورة الورقة|صورة الصفحة|صورة من المخطوط)').hasMatch(norm(text));
String studioBoundedEvidence(String value,int limit)=>value.length<=limit?value:'${value.substring(0,limit)}…';
String studioImageEvidenceField(String name,String raw){
 final page=parseReaderPage(raw);
 return ['$name: ${raw.length} حرفًا خامًا، ${page.text.length} حرفًا نصيًا، ${page.images.length} مرجع صورة محفوظ',
   for(final ref in page.images) 'src: ${studioImageDataSource(ref.source)?'صورة مضمّنة (${ref.source.length} حرفًا)':studioBoundedEvidence(ref.source,500)}',
   'بداية الترميز الخام: ${studioBoundedEvidence(raw,2500)}'].join('\n');
}
int studioIllustrationWeight(StudioPageIllustrations value)=>[...value.body,...value.foot].fold<int>(256,(n,i)=>n+studioTextWeight(i.source)+studioTextWeight(i.alt));

typedef StudioParsedFields=({ReaderPage body,ReaderPage foot});
const studioLargeMarkupThreshold=65536;
StudioParsedFields studioParseFields(String body,String foot)=>(body:parseReaderPage(body),foot:parseReaderPage(foot));
// Large source documents are parsed away from the UI. Small pages avoid
// isolate startup overhead. Both paths use the exact same parser.
Future<StudioParsedFields> studioParseFieldsAsync(String body,String foot)async{
 if(body.length+foot.length<studioLargeMarkupThreshold)return studioParseFields(body,foot);
 return Isolate.run(()=>studioParseFields(body,foot));
}
typedef StudioTextRange=({int start,int end});
const studioBasmalaGlyph='\uFDFD';
const studioSalawatGlyph='\uFDFA';
final studioReadingSymbols=RegExp('[\uFDFD\uFDFA\uFDFB\uFDFE\uFDFF]');
const studioFullBasmala='بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ';
// Unicode 15.1 named religious ligatures only. No PUA guesses or insertion.
const studioHonorifics={
 '\uFDFA':'صلى الله عليه وسلم',
 '\uFDFB':'جل جلاله',
 '\uFDFE':'سبحانه وتعالى',
 '\uFDFF':'عز وجل',
};
String studioDisplaySymbol(String symbol,{bool expandHonorifics=false})=>symbol==studioBasmalaGlyph?studioFullBasmala:expandHonorifics?(studioHonorifics[symbol]??symbol):symbol;
String studioReadingDisplay(String text,{bool expandHonorifics=false})=>text.replaceAllMapped(studioReadingSymbols,(m)=>studioDisplaySymbol(m.group(0)!,expandHonorifics:expandHonorifics));
String studioOriginalDisplaySelection(String source,TextSelection selection,{bool expandHonorifics=false}){
 if(!selection.isValid||selection.isCollapsed||selection.start<0)return '';
 if(!studioReadingSymbols.hasMatch(source))return studioSelectedText(source,selection);
 final display=studioReadingDisplay(source,expandHonorifics:expandHonorifics);
 if(selection.end>display.length)return '';
 int originalOffset(int offset,{required bool end}){
   int original=0,shown=0;
   for(final match in studioReadingSymbols.allMatches(source)){
     final prefix=match.start-original;
     if(offset<=shown+prefix)return original+offset-shown;
     shown+=prefix;original=match.start;
     final after=shown+studioDisplaySymbol(match.group(0)!,expandHonorifics:expandHonorifics).length;
     if(offset<after)return end?original+1:original;
     shown=after;original++;
   }
   return original+offset-shown;
 }
 return source.substring(originalOffset(selection.start,end:false),originalOffset(selection.end,end:true));
}
bool studioExplicitSourceRed(dom.Element element){
 String? value=element.localName=='font'?element.attributes['color']:null;
 // Use only the explicit color property, not class guesses or external CSS.
 for(final declaration in (element.attributes['style']??'').split(';')){
   final colon=declaration.indexOf(':');
   if(colon>=0&&declaration.substring(0,colon).trim().toLowerCase()=='color')value=declaration.substring(colon+1).trim();
 }
 final color=(value??'').trim().toLowerCase().replaceFirst(RegExp(r'\s*!important\s*$'),'').trim();
 if({'red','maroon','darkred','firebrick','crimson','indianred','brown'}.contains(color))return true;
 String hex=color.startsWith('#')?color.substring(1):'';
 if(hex.length==3)hex=hex.split('').map((c)=>c+c).join();
 if(!RegExp(r'^[0-9a-f]{6}$').hasMatch(hex))return false;
 final number=int.parse(hex,radix:16),red=(number>>16)&255,green=(number>>8)&255,blue=number&255;
 return red>=96&&red>=green+48&&red>=blue+48;
}
List<StudioTextRange> studioTrimTextRanges(List<StudioTextRange> input,int offset,int length){
 final ranges=<StudioTextRange>[];
 input.sort((a,b)=>a.start.compareTo(b.start));
 for(final h in input){
   final a=(h.start-offset).clamp(0,length).toInt(),b=(h.end-offset).clamp(0,length).toInt();
   if(a>=b)continue;
   if(ranges.isNotEmpty&&a<=ranges.last.end){final last=ranges.removeLast();ranges.add((start:last.start,end:b>last.end?b:last.end));}
   else{ranges.add((start:a,end:b));}
 }
 return List.unmodifiable(ranges);
}
String studioTypographyEvidence(String raw){
 final page=parseReaderPage(raw);
 final out=StringBuffer('طول الترميز: ${raw.length} · طول النص: ${page.text.length}\nالعناوين: ${page.headings.length} · مقاطع اللون الأحمر الصريح: ${page.sourceRed.length}\n');
 out.writeln('رموز خاصة: ${studioSymbolReport(page.text)}');
 out.writeln('الترميز الخام (أول 5000 حرف):\n${studioBoundedEvidence(raw,5000)}');
 out.writeln('بداية النص مع نقاط Unicode (أول 12 سطرًا غير فارغ، حتى 100 حرف لكل سطر):');
 for(final line in LineSplitter.split(page.text).where((v)=>v.trim().isNotEmpty).take(12)){
   final sample=String.fromCharCodes(line.runes.take(100));
   out.writeln(sample);
   out.writeln(sample.runes.map((cp)=>'U+${cp.toRadixString(16).toUpperCase().padLeft(4,'0')}').join(' '));
 }
 return out.toString();
}
ReaderPage parseReaderPage(String source){
 final fragment=html.parseFragment(source),out=StringBuffer();
 final headings=<StudioTextRange>[],sourceRed=<StudioTextRange>[];
 final images=<StudioImageRef>[];int imageChars=0;
 bool atLineStart=true,syntheticHeadingBreak=false;
 void append(String value){
   if(value.isEmpty)return;
   // Only remove the line break inserted by our heading conversion, never
   // a source <br> or a block boundary in a subsequent paragraph.
   if(syntheticHeadingBreak){
     syntheticHeadingBreak=false;
     // The original page already supplies this newline. Remove only the
     // extra break we inserted after the heading, keeping source whitespace.
     if(value.startsWith('\n')&&atLineStart){
       final prior=out.toString();
       if(prior.endsWith('\n')&&headings.isNotEmpty&&headings.last.end==prior.length-1){
         out.clear();out.write(prior.substring(0,prior.length-1));atLineStart=false;
       }
     }
     final punctuation=RegExp(r'^[ \t]*[؟?!،؛:…]+').firstMatch(value);
     if(punctuation!=null&&headings.isNotEmpty&&atLineStart){
       final prior=out.toString();
       if(prior.endsWith('\n')&&headings.last.end==prior.length-1){
         out.clear();out.write(prior.substring(0,prior.length-1));atLineStart=false;
         final prefix=punctuation.group(0)!;out.write(prefix);
         final heading=headings.removeLast();headings.add((start:heading.start,end:out.length));
         final rest=value.substring(prefix.length);
         if(rest.isNotEmpty){if(!rest.startsWith('\n'))out.write('\n');out.write(rest);atLineStart=rest.endsWith('\n');}
         return;
       }
     }
   }
   out.write(value);atLineStart=value.endsWith('\n');
 }
 void boundary(){syntheticHeadingBreak=false;if(out.isNotEmpty&&!atLineStart)append('\n');}
 const blocks={'p','div','section','article','blockquote','li','ul','ol','h1','h2','h3','h4','h5','h6','tr','pre'};
 const headingTags={'h1','h2','h3','h4','h5','h6'};
 void visit(dom.Node node){
   if(node is dom.Text){append(node.data);return;}
   if(node is dom.Element){
     final tag=node.localName;
     if(tag=='script'||tag=='style')return;
     if(tag=='img'){
       final src=(node.attributes['src']??'').trim(),alt=(node.attributes['alt']??'').trim();
       if(src.isNotEmpty&&images.length<12&&imageChars+src.length<=studioImageSourceLimit){imageChars+=src.length;images.add((source:src,alt:alt.length<=500?alt:alt.substring(0,500)));}
       return;
     }
     if(tag=='br'){syntheticHeadingBreak=false;append('\n');return;}
     if(tag=='hr'){boundary();return;}
     final isHeading=headingTags.contains(tag)||node.attributes['data-type']=='title';
     final block=blocks.contains(tag)||isHeading;
     if(block)boundary();
     final start=out.length;
     for(final child in node.nodes){visit(child);}
     if(isHeading&&out.length>start)headings.add((start:start,end:out.length));
     if(out.length>start&&studioExplicitSourceRed(node))sourceRed.add((start:start,end:out.length));
     if(tag=='td'||tag=='th')append(' ');
     if(block){final inserted=!atLineStart&&out.isNotEmpty;boundary();if(isHeading&&inserted)syntheticHeadingBreak=true;}
     return;
   }
   for(final child in node.nodes){visit(child);}
 }
 visit(fragment);
 final raw=out.toString(),text=raw.trim(),offset=raw.length-raw.trimLeft().length;
 return ReaderPage(text,studioTrimTextRanges(headings,offset,text.length),images:List.unmodifiable(images),sourceRed:studioTrimTextRanges(sourceRed,offset,text.length));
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
 StudioReadingColors get readerDefaultColors=>(paper:readerPaper,ink:ink,muted:muted,line:line,heading:accent);
 StudioReadingColors get documentColors=>studioReadingColors(readerAppearance.theme,readerDefaultColors);
 Future<void> showReaderAppearance()async{
   String theme=readerAppearance.theme;
   double margin=readerAppearance.margin,fontSize=size,leading=spacing;
   bool justified=readerAppearance.justified,wide=readerFillWidth,expandHonorifics=readerAppearance.expandHonorifics;
   final apply=await showDialog<bool>(context:studioContext,builder:(d)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
     final colors=studioReadingColors(theme,readerDefaultColors);
     return AlertDialog(title:const Text('مظهر القراءة'),content:SizedBox(width:720,height:520,child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
       Wrap(spacing:8,runSpacing:6,children:[for(final option in studioReaderThemes)ChoiceChip(label:Text(studioReaderThemeLabel(option)),selected:theme==option,onSelected:(_)=>change(()=>theme=option))]),
       const SizedBox(height:12),
       Container(decoration:BoxDecoration(color:colors.paper,border:Border.all(color:colors.line),borderRadius:BorderRadius.circular(10)),padding:EdgeInsets.all(margin.clamp(12,40).toDouble()),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
         Text('معاينة التنسيق',style:TextStyle(color:colors.heading,fontFamily:readerFont,fontSize:fontSize+2,fontWeight:FontWeight.bold)),
         Text('القراءة المتأنية تعين على فهم المعاني، وتدوين الفوائد ييسّر الرجوع إليها.',textAlign:justified?TextAlign.justify:TextAlign.start,style:TextStyle(color:colors.ink,fontFamily:readerFont,fontFamilyFallback:studioArabicFallbacks,fontSize:fontSize,height:leading)),
         Text(studioReadingDisplay('$studioBasmalaGlyph\n$studioSalawatGlyph · \uFDFF',expandHonorifics:expandHonorifics),style:TextStyle(color:colors.heading,fontFamily:readerFont,fontFamilyFallback:studioArabicFallbacks,fontSize:fontSize,height:leading)),
         Text('نص تجريبي للمعاينة فقط',style:TextStyle(color:colors.muted,fontSize:12)),
       ])),
       Text('حجم الخط: ${fontSize.round()}'),Slider(value:fontSize,min:16,max:44,onChanged:(v)=>change(()=>fontSize=v)),
       Text('تباعد السطور: ${leading.toStringAsFixed(2)}'),Slider(value:leading,min:1.4,max:2.4,onChanged:(v)=>change(()=>leading=v)),
       Text('الهامش المطلوب: ${margin.round()}'),Slider(value:margin,min:12,max:64,onChanged:(v)=>change(()=>margin=v)),
       SwitchListTile(title:const Text('محاذاة على الجانبين'),subtitle:const Text('تغيير العرض فقط؛ يبقى النص كما هو'),value:justified,onChanged:(v)=>change(()=>justified=v)),
       SwitchListTile(title:const Text('عرض صيغ الصلاة والسلام والتعظيم كاملة'),subtitle:const Text('للرموز المعيارية المعروفة فقط؛ يُحفظ الرمز الأصلي عند الاقتباس'),value:expandHonorifics,onChanged:(v)=>change(()=>expandHonorifics=v)),
       SwitchListTile(title:const Text('ملء عرض منطقة القراءة'),value:wide,onChanged:(v)=>change(()=>wide=v)),
     ]))),actions:[
       TextButton(onPressed:()=>change((){theme='follow';margin=36;justified=false;fontSize=24;leading=1.85;wide=false;expandHonorifics=true;}),child:const Text('الافتراضي')),
       TextButton(onPressed:()=>Navigator.pop(d,false),child:const Text('إلغاء')),
       FilledButton(onPressed:()=>Navigator.pop(d,true),child:const Text('حفظ المظهر')),
     ]);
   })));
   if(apply==true&&mounted)readerSetting((){readerAppearance=StudioReaderAppearance(theme:theme,margin:margin,justified:justified,expandHonorifics:expandHonorifics);size=fontSize;spacing=leading;readerFillWidth=wide;});
 }
 Widget studioFocusTools(){
   final available=!loading&&currentPageId!=null&&body.isNotEmpty;
   return Padding(padding:const EdgeInsets.symmetric(horizontal:12,vertical:3),child:Wrap(spacing:4,crossAxisAlignment:WrapCrossAlignment.center,children:[
     IconButton(tooltip:readerContinuous?'صفحة مفردة':'قراءة متصلة',onPressed:()=>readerSetting(()=>readerContinuous=!readerContinuous),icon:Icon(readerContinuous?Icons.view_agenda_outlined:Icons.article_outlined)),
     IconButton(tooltip:'مظهر القراءة',onPressed:showReaderAppearance,icon:const Icon(Icons.tune)),
     IconButton(tooltip:'الفهرس',onPressed:loading||pages.isEmpty?null:showToc,icon:const Icon(Icons.list_alt)),
     IconButton(tooltip:'الحواشي',onPressed:currentPageId==null||loading?null:showFootnotes,icon:const Icon(Icons.notes_outlined)),
     IconButton(tooltip:'البحث داخل الصفحة',onPressed:available?findOnPage:null,icon:const Icon(Icons.find_in_page_outlined)),
     IconButton(tooltip:'إشارة مرجعية',onPressed:available?editCurrentPageMark:null,icon:Icon(studioCurrentMark==null?Icons.bookmark_border:Icons.bookmark)),
     IconButton(tooltip:'حفظ فائدة',onPressed:available?savePage:null,icon:const Icon(Icons.bookmark_add_outlined)),
     IconButton(tooltip:'قراءة متصلة',onPressed:currentPageId==null||loading?null:showContinuousReader,icon:const Icon(Icons.view_agenda_outlined)),
     IconButton(tooltip:'ملء العرض أو العودة للورق',onPressed:()=>readerSetting(()=>readerFillWidth=!readerFillWidth),icon:const Icon(Icons.swap_horiz)),
     TextButton.icon(onPressed:()=>refreshState(()=>focus=false),icon:const Icon(Icons.fullscreen_exit),label:const Text('إنهاء التركيز')),
   ]));
 }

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
     ])),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إغلاق')),FilledButton(onPressed:(){if(mounted&&ticket==generation&&bookId==book['book_id']&&currentPageId==pg)readerSetting(()=>highlight=term.trim());Navigator.pop(d);},child:const Text('تمييز في الصفحة'))]);
   })));
 }

 TextSpan formattedReaderText(){
   final style=TextStyle(fontSize:size,height:spacing,color:documentColors.ink,fontFamily:readerFont,fontFamilyFallback:studioArabicFallbacks,fontWeight:readerAppearance.theme=='heritageReader'?FontWeight.w600:FontWeight.normal);
   final text=body.isEmpty?'لا يوجد نص معروض في هذه الصفحة.':body;
   final cached=pageCache['$bookId-$currentPageId'];
   return formattedPageText(text,cached,highlight,style);
 }
 TextSpan formattedPageText(String text,ReaderPage? cached,String term,TextStyle style){
   final heritage=readerAppearance.theme=='heritageReader';
   final red=ThemeData.estimateBrightnessForColor(documentColors.paper)==Brightness.dark?const Color(0xffff9e91):const Color(0xff8b211b);
   final headings=formatHeadings&&cached?.text==text?cached!.headings:const <StudioTextRange>[];
   final sourceRed=formatHeadings&&cached?.text==text?cached!.sourceRed:const <StudioTextRange>[];
   final spans=<TextSpan>[];
   void append(String segment,TextStyle segmentStyle){
     if(segment.isEmpty)return;
     if(!studioReadingSymbols.hasMatch(segment)){spans.add(marked(segment,term,segmentStyle));return;}
     int from=0;
     for(final match in studioReadingSymbols.allMatches(segment)){
       if(match.start>from)spans.add(marked(segment.substring(from,match.start),term,segmentStyle));
       final symbol=match.group(0)!;
       final appearance=segmentStyle.copyWith(color:heritage?red:documentColors.heading,fontWeight:FontWeight.w600);
       spans.add(marked(studioDisplaySymbol(symbol,expandHonorifics:readerAppearance.expandHonorifics),term,appearance));
       from=match.end;
     }
     if(from<segment.length)spans.add(marked(segment.substring(from),term,segmentStyle));
   }
   if(headings.isEmpty&&sourceRed.isEmpty&&!studioReadingSymbols.hasMatch(text))return marked(text,term,style);
   final boundaries=<int>{0,text.length,for(final h in headings)...[h.start,h.end],for(final h in sourceRed)...[h.start,h.end]}.toList()..sort();
   int hi=0,ri=0;
   for(int i=0;i+1<boundaries.length;i++){
     final a=boundaries[i],b=boundaries[i+1];
     while(hi<headings.length&&headings[hi].end<=a){hi++;}
     while(ri<sourceRed.length&&sourceRed[ri].end<=a){ri++;}
     final heading=hi<headings.length&&headings[hi].start<=a;
     final colored=ri<sourceRed.length&&sourceRed[ri].start<=a;
     final appearance=heading?style.copyWith(color:colored?red:documentColors.heading,fontWeight:FontWeight.bold,fontSize:(style.fontSize??size)+2):colored?style.copyWith(color:red):style;
     append(text.substring(a,b),appearance);
   }
   return TextSpan(style:style,children:spans);
 }
 Future<void> showPageTypography()async{
   final id=bookId,pg=currentPageId;
   if(id==null||pg==null||loading){notice('افتح صفحة الكتاب أولًا');return;}
   final key='$id-$pg';
   final future=()async{
     final raw=await readImageEvidence(key);
     return 'Shamela Studio — تشخيص البسملة وتنسيق الصفحة\nالموضع المطلوب: $key\nالوثيقة: ${raw.source}\nBODY\n${studioTypographyEvidence(raw.body)}\nFOOT\n${studioTypographyEvidence(raw.foot)}';
   }();
   await showDialog<void>(context:studioContext,builder:(dialog)=>FutureBuilder<String>(future:future,builder:(ctx,snap)=>AlertDialog(title:const Text('تشخيص البسملة وتنسيق الصفحة'),content:SizedBox(width:820,height:550,child:snap.hasData?SingleChildScrollView(child:SelectableText(snap.data!,textDirection:TextDirection.ltr)):snap.hasError?SelectableText(str(snap.error)):const Center(child:CircularProgressIndicator())),actions:[
     TextButton(onPressed:snap.hasData?()=>Clipboard.setData(ClipboardData(text:snap.data!)):null,child:const Text('نسخ التقرير')),
     TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إغلاق')),
   ])));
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
