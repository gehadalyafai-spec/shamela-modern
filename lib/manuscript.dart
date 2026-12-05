part of 'main.dart';

// Session-only bounded undo/redo. No persistent schema changes.
class StudioDraftHistory{
 StudioDraftHistory({this.capacity=24,this.budget=2*1024*1024}):assert(capacity>0),assert(budget>0);
 final int capacity,budget;
 final _undo=<String>[],_redo=<String>[];
 bool get canUndo=>_undo.isNotEmpty;
 bool get canRedo=>_redo.isNotEmpty;
 int get weight=>[..._undo,..._redo].fold<int>(0,(n,s)=>n+s.length*2);
 void _push(List<String> stack,String snapshot){
   if(snapshot.length*2>budget){_undo.clear();_redo.clear();return;}
   stack.add(snapshot);
   while(stack.length>capacity){stack.removeAt(0);}
   while(weight>budget){
     if(_undo.isNotEmpty&&(!identical(stack,_undo)||_undo.length>1)){_undo.removeAt(0);}
     else if(_redo.isNotEmpty&&(!identical(stack,_redo)||_redo.length>1)){_redo.removeAt(0);}
     else{stack.clear();break;}
   }
 }
 void record(String snapshot){_redo.clear();if(_undo.isEmpty||_undo.last!=snapshot)_push(_undo,snapshot);}
 String? undo(String current){if(!canUndo)return null;final prior=_undo.removeLast();_push(_redo,current);return prior;}
 String? redo(String current){if(!canRedo)return null;final next=_redo.removeLast();_push(_undo,current);return next;}
}
const studioManuscriptTemplates=<String,List<String>>{
 'بحث علمي':['المقدمة','أهمية الموضوع وأهداف البحث','منهج البحث','المبحث الأول','المبحث الثاني','الخاتمة والنتائج','التوصيات'],
 'دراسة حديثية':['المقدمة','نص الحديث ومصادره','جمع الروايات','دراسة الأسانيد','دراسة المتن','النتائج'],
 'دراسة تفسيرية':['المقدمة','موضوع الآيات','أقوال المفسرين','المناقشة','الفوائد والنتائج'],
 'تلخيص كتاب':['التعريف بالكتاب','موضوع الكتاب ومنهجه','أبرز الفوائد','الملاحظات','الخلاصة'],
};
List<Map<String,dynamic>> studioTemplateDraft(String name)=>[for(final title in studioManuscriptTemplates[name]??const <String>[]) {'kind':'heading','text':title,'level':1}];

// A draft is stored inside the project JSON, so the existing backup includes it.
bool validDraft(Object? data){
  if(data==null)return true;
  if(data is! List||data.length>10000)return false;
  return data.every((x)=>x is Map&&['heading','text','quote'].contains(x['kind'])&&x['text'] is String&&str(x['text']).trim().isNotEmpty&&(x['kind']!='heading'||x['level']==null||(x['level'] is int&&x['level']>=1&&x['level']<=3))&&(x['kind']!='quote'||(x['citation'] is String&&str(x['citation']).trim().isNotEmpty)));
}
List<Map<String,dynamic>> draftBlocks(Map<String,dynamic> project){
  final value=project['draft'];
  if(!validDraft(value))throw const FormatException('بنية المسودة غير صالحة');
  return (value as List? ?? []).map((x)=>Map<String,dynamic>.from(x as Map)).toList();
}
List<String> manuscriptReferences(List<Map<String,dynamic>> blocks){
  return blocks.where((b)=>b['kind']=='quote').map((b)=>str(b['citation']).trim()).where((s)=>s.isNotEmpty).toSet().toList();
}
// Old drafts without a level remain chapters. Numbering is computed, not stored.
int manuscriptHeadingLevel(Map<String,dynamic> block){
 final level=block['level'];
 return level is int&&level>=1&&level<=3?level:1;
}
typedef ManuscriptSection=({int index,int level,String number,String title});
List<ManuscriptSection> manuscriptOutline(List<Map<String,dynamic>> blocks){
 final counts=[0,0,0],result=<ManuscriptSection>[];
 for(var i=0;i<blocks.length;i++){
   final b=blocks[i];if(b['kind']!='heading')continue;
   final level=manuscriptHeadingLevel(b);
   counts[level-1]++;
   for(var j=level;j<3;j++){counts[j]=0;}
   result.add((index:i,level:level,number:counts.take(level).join('.'),title:str(b['text'])));
 }
 return result;
}
typedef ManuscriptStats=({int headings,int paragraphs,int quotes,int words,int references});
ManuscriptStats manuscriptStats(List<Map<String,dynamic>> blocks){
 var headings=0,paragraphs=0,quotes=0,words=0;
 for(final block in blocks){
   switch(block['kind']){case 'heading':headings++;break;case 'text':paragraphs++;break;case 'quote':quotes++;break;}
   words+=RegExp(r'\S+').allMatches(str(block['text'])).length;
 }
 return (headings:headings,paragraphs:paragraphs,quotes:quotes,words:words,references:manuscriptReferences(blocks).length);
}
List<int> manuscriptReferencePositions(List<Map<String,dynamic>> blocks,String reference)=>[for(var i=0;i<blocks.length;i++)if(blocks[i]['kind']=='quote'&&str(blocks[i]['citation']).trim()==reference.trim())i];
String manuscriptPlain(Map<String,dynamic> project,List<Map<String,dynamic>> blocks,{bool includeOutline=false,bool numberHeadings=false}){
  final out=StringBuffer('${project['name']}\n\n');
  final refs=manuscriptReferences(blocks),outline=manuscriptOutline(blocks);
  final sections={for(final section in outline)section.index:section};
  if(includeOutline&&outline.isNotEmpty){out.writeln('فهرس المحتويات');for(final s in outline){out.writeln('${'  '*(s.level-1)}${s.number}  ${s.title}');}out.writeln();}
  for(var i=0;i<blocks.length;i++){
    final b=blocks[i],section=sections[i];
    if(b['kind']=='quote'){
      final n=refs.indexOf(str(b['citation']).trim())+1;
      out.writeln('«${b['text']}»');out.writeln('[$n] ${b['citation']}');
    }else{out.writeln(section!=null&&numberHeadings?'${section.number}  ${section.title}':b['text']);}
    out.writeln();
  }
  if(refs.isNotEmpty){out.writeln('المواضع والمراجع');for(var i=0;i<refs.length;i++){out.writeln('[${i+1}] ${refs[i]}');}}
  return out.toString();
}
String manuscriptHtml(Map<String,dynamic> project,List<Map<String,dynamic>> blocks,{bool includeOutline=false,bool numberHeadings=false,String coverDetails='',bool includeCover=false}){
  String e(Object? value)=>const HtmlEscape().convert(str(value));
  final refs=manuscriptReferences(blocks);
  final out=StringBuffer('<!doctype html><html lang="ar" dir="rtl"><head><meta charset="utf-8"><title>${e(project['name'])}</title><style>body{font-family:Arial,sans-serif;font-size:17px;line-height:1.9;color:#202c25;max-width:800px;margin:40px auto;padding:24px}h1,h2,h3,h4{color:#234b40}nav a{color:#234b40;text-decoration:none}h1{text-align:center}p,blockquote{white-space:pre-wrap}blockquote{margin:16px 0;padding:12px 20px;border-right:3px solid #326b54;background:#f5f6f1}cite{font-size:13px;font-style:normal} @page{size:A4;margin:18mm} @media print{body{margin:0;max-width:none;padding:0}h2,h3,h4{break-after:avoid}blockquote{break-inside:avoid}}</style></head><body>${!includeCover&&coverDetails.trim().isEmpty?'<h1>${e(project['name'])}</h1>':'<section style="text-align:center;padding:90px 0;break-after:page"><h1>${e(project['name'])}</h1><p>${e(coverDetails.trim())}</p></section>'}');
  final outline=manuscriptOutline(blocks);
  final sections={for(final s in outline)s.index:s};
  if(includeOutline&&outline.isNotEmpty){
    out.write('<nav aria-label="فهرس المحتويات"><h2>فهرس المحتويات</h2>');
    for(final s in outline){out.write('<p style="margin-inline-start:${(s.level-1)*20}px"><a href="#section-${s.index}">${s.number}  ${e(s.title)}</a></p>');}
    out.write('</nav>');
  }
  for(var i=0;i<blocks.length;i++){
    final b=blocks[i],section=sections[i];
    if(section!=null){final tag='h${section.level+1}';out.write('<$tag id="section-$i">${e(numberHeadings?'${section.number}  ${section.title}':section.title)}</$tag>');}
    else if(b['kind']=='quote'){
      final n=refs.indexOf(str(b['citation']).trim())+1;
      out.write('<blockquote>${e(b['text'])}</blockquote><cite>[$n] ${e(b['citation'])}</cite>');
    }else{out.write('<p>${e(b['text'])}</p>');}
  }
  if(refs.isNotEmpty){out.write('<h2>المواضع والمراجع</h2><ol>');for(final ref in refs){out.write('<li>${e(ref)}</li>');}out.write('</ol>');}
  return '$out</body></html>';
}
String manuscriptWordHeading(String text,int level,{String? bookmark}){
 final safe=level.clamp(1,3).toInt();
 final mark=bookmark==null?'':'<w:bookmarkStart w:id="$bookmark" w:name="section_$bookmark"/>';
 final end=bookmark==null?'':'<w:bookmarkEnd w:id="$bookmark"/>';
 return '<w:p><w:pPr><w:pStyle w:val="Heading$safe"/><w:bidi/><w:jc w:val="right"/></w:pPr>$mark<w:r><w:rPr><w:rtl/></w:rPr><w:t xml:space="preserve">${xmlText(text)}</w:t></w:r>$end</w:p>';
}
String manuscriptWordStyles(){
 final out=StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">');
 out.write('<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/><w:pPr><w:bidi/><w:jc w:val="right"/></w:pPr><w:rPr><w:rFonts w:ascii="Arial" w:hAnsi="Arial" w:cs="Arial"/><w:sz w:val="26"/><w:szCs w:val="26"/><w:rtl/></w:rPr></w:style>');
 for(var i=1;i<=3;i++){
   final size=36-i*2;
   out.write('<w:style w:type="paragraph" w:styleId="Heading$i"><w:name w:val="heading $i"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:qFormat/><w:pPr><w:keepNext/><w:keepLines/><w:spacing w:before="240" w:after="120"/><w:bidi/><w:jc w:val="right"/><w:outlineLvl w:val="${i-1}"/></w:pPr><w:rPr><w:rFonts w:ascii="Arial" w:hAnsi="Arial" w:cs="Arial"/><w:b/><w:bCs/><w:sz w:val="$size"/><w:szCs w:val="$size"/><w:rtl/></w:rPr></w:style>');
 }
 return '$out</w:styles>';
}
String studioWordInlineRuns(String text)=>text.replaceAll('\r\n','\n').replaceAll('\r','\n').split('\n').map((line)=>'<w:r><w:rPr><w:rtl/></w:rPr><w:t xml:space="preserve">${xmlText(line)}</w:t></w:r>').join('<w:r><w:br/></w:r>');
String manuscriptFootnoteReference(String text,int id)=>'<w:p><w:pPr><w:bidi/><w:jc w:val="right"/></w:pPr>${studioWordInlineRuns(text)}<w:r><w:rPr><w:vertAlign w:val="superscript"/></w:rPr><w:footnoteReference w:id="$id"/></w:r></w:p>';
String manuscriptFootnotes(List<Map<String,dynamic>> blocks){
 final out=StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:footnotes xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:footnote w:type="separator" w:id="-1"><w:p><w:r><w:separator/></w:r></w:p></w:footnote><w:footnote w:type="continuationSeparator" w:id="0"><w:p><w:r><w:continuationSeparator/></w:r></w:p></w:footnote>');
 var id=0;
 for(final b in blocks.where((b)=>b['kind']=='quote')){
   id++;
   out.write('<w:footnote w:id="$id"><w:p><w:pPr><w:bidi/><w:jc w:val="right"/></w:pPr><w:r><w:rPr><w:vertAlign w:val="superscript"/></w:rPr><w:footnoteRef/></w:r>${studioWordInlineRuns(' ${b['citation']}')}</w:p></w:footnote>');
 }
 return '$out</w:footnotes>';
}

/// Verify the specific uncompressed ZIP layout emitted by zipStored:
/// local records, central directory, sizes, CRCs and the required DOCX parts.
Set<String> studioVerifyStoredDocx(Uint8List bytes,{bool footnotes=false}){
 final v=ByteData.sublistView(bytes);
 Never invalid()=>throw const FormatException('حزمة Word غير مكتملة أو تالفة');
 int u16(int p){if(p<0||p+2>bytes.length)invalid();return v.getUint16(p,Endian.little);}
 int u32(int p){if(p<0||p+4>bytes.length)invalid();return v.getUint32(p,Endian.little);}
 String name(int p,int n){if(n<=0||p<0||p+n>bytes.length)invalid();return utf8.decode(bytes.sublist(p,p+n));}
 if(bytes.length<22)invalid();
 final e=bytes.length-22;
 if(u32(e)!=0x06054b50||u16(e+4)!=0||u16(e+6)!=0||u16(e+20)!=0)invalid();
 final count=u16(e+10),centralSize=u32(e+12),centralStart=u32(e+16);
 if(count==0||count>40||u16(e+8)!=count||centralStart+centralSize!=e)invalid();
 final local=<String,({int offset,int crc,int size})>{};
 int p=0;
 while(p<centralStart){
   if(p+30>centralStart||u32(p)!=0x04034b50||u16(p+6)!=0x800||u16(p+8)!=0||u16(p+28)!=0)invalid();
   final crc=u32(p+14),size=u32(p+18),n=u16(p+26),start=p+30+n;
   if(u32(p+22)!=size||start+size>centralStart)invalid();
   final entry=name(p+30,n);
   if(local.containsKey(entry)||zipCrc(Uint8List.sublistView(bytes,start,start+size))!=crc)invalid();
   local[entry]=(offset:p,crc:crc,size:size);p=start+size;
 }
 if(p!=centralStart||local.length!=count)invalid();
 final checked=<String>{};
 for(var i=0;i<count;i++){
   if(p+46>e||u32(p)!=0x02014b50||u16(p+8)!=0x800||u16(p+10)!=0||u16(p+30)!=0||u16(p+32)!=0||u16(p+34)!=0)invalid();
   final n=u16(p+28);if(p+46+n>e)invalid();
   final entry=name(p+46,n),info=local[entry];
   if(info==null||!checked.add(entry)||info.offset!=u32(p+42)||info.crc!=u32(p+16)||info.size!=u32(p+20)||info.size!=u32(p+24))invalid();
   p+=46+n;
 }
 if(p!=e||!checked.containsAll({'[Content_Types].xml','_rels/.rels','word/document.xml','word/styles.xml','word/_rels/document.xml.rels'})||(footnotes&&!checked.contains('word/footnotes.xml')))invalid();
 return checked;
}
Future<int> studioWriteVerifiedExport(File dest,List<int> data,String type,{bool footnotes=false})async{
 if(data.isEmpty)throw const FormatException('ملف تصدير فارغ');
 final bytes=data is Uint8List?data:Uint8List.fromList(data);
 if(type=='docx'){await Isolate.run(()=>studioVerifyStoredDocx(bytes,footnotes:footnotes));}
 else if(type=='pdf'){if(!studioPdfEnvelope(bytes))throw const FormatException('ملف PDF غير مكتمل');}
 else if(type=='html'||type=='txt'){utf8.decode(bytes);}
 else{throw const FormatException('نوع تصدير غير مدعوم');}
 // Exclusive create: never delete a pre-existing user file on failure.
 await dest.create(exclusive:true);
 try{
   await dest.writeAsBytes(bytes,flush:true);
   final size=await dest.length();
   if(size!=bytes.length)throw StateError('حجم الملف المحفوظ غير مطابق');
   return size;
 }catch(_){try{await dest.delete();}catch(_){}rethrow;}
}
Uint8List manuscriptDocx(Map<String,dynamic> project,List<Map<String,dynamic>> blocks,{bool includeOutline=false,bool numberHeadings=false,bool footnotes=false,String coverDetails='',bool includeCover=false}){
  var footnoteId=0;
  final refs=manuscriptReferences(blocks);
  final xml=StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>');
  xml.write(docParagraph(str(project['name']),heading:true));
  if(includeCover||coverDetails.trim().isNotEmpty){for(final line in LineSplitter.split(coverDetails.trim())){xml.write(docParagraph(line));}xml.write('<w:p><w:r><w:br w:type="page"/></w:r></w:p>');}
  final outline=manuscriptOutline(blocks);
  final sections={for(final s in outline)s.index:s};
  if(includeOutline&&outline.isNotEmpty){
    xml.write(docParagraph('فهرس المحتويات',heading:true));
    for(final s in outline){
      xml.write('<w:p><w:pPr><w:bidi/><w:jc w:val="right"/></w:pPr><w:hyperlink w:anchor="section_${s.index+1}"><w:r><w:rPr><w:rtl/></w:rPr><w:t xml:space="preserve">${xmlText('${s.number}  ${s.title}')}</w:t></w:r></w:hyperlink></w:p>');
    }
  }
  for(var i=0;i<blocks.length;i++){
    final b=blocks[i],kind=b['kind'],section=sections[i];
    if(kind=='quote'){
      if(footnotes){xml.write(manuscriptFootnoteReference('«${b['text']}»',++footnoteId));}
      else{xml.write(docParagraph('«${b['text']}»'));xml.write(docParagraph('[${refs.indexOf(str(b['citation']).trim())+1}] ${b['citation']}'));}
    }else if(section!=null){xml.write(manuscriptWordHeading(numberHeadings?'${section.number}  ${section.title}':section.title,section.level,bookmark:'${i+1}'));}
    else{xml.write(docParagraph(str(b['text'])));}
  }
  if(refs.isNotEmpty){xml.write(docParagraph('المواضع والمراجع',heading:true));for(var i=0;i<refs.length;i++){xml.write(docParagraph(footnotes?'• ${refs[i]}':'[${i+1}] ${refs[i]}'));}}
  xml.write('<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440" w:header="720" w:footer="720" w:gutter="0"/></w:sectPr></w:body></w:document>');
  return zipStored({
    '[Content_Types].xml':'<?xml version="1.0" encoding="UTF-8"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/><Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>${footnotes?'<Override PartName="/word/footnotes.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.footnotes+xml"/>':''}</Types>',
    '_rels/.rels':'<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>',
    'word/document.xml':xml.toString(),
    'word/styles.xml':manuscriptWordStyles(),
    if(footnotes)'word/footnotes.xml':manuscriptFootnotes(blocks),
    'word/_rels/document.xml.rels':'<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>${footnotes?'<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/footnotes" Target="footnotes.xml"/>':''}</Relationships>',
  });
}
// Recovery is not a saved manuscript: incomplete editable paragraphs may be
// recovered, but quote citations remain mandatory. The original project is
// not changed until the researcher presses Save.
typedef StudioDraftCheckpoint=({String base,List<Map<String,dynamic>> draft,String updated});
bool studioValidRecoveryDraft(Object? data){
 if(data is! List||data.length>10000)return false;
 return validDraft(data.map((b){
   if(b is Map&&['text','heading'].contains(b['kind'])&&b['text'] is String&&str(b['text']).trim().isEmpty)return {...b,'text':'placeholder'};
   return b;
 }).toList());
}
void studioEnsureRecoveryTable(Database db)=>db.execute('CREATE TABLE IF NOT EXISTS draft_recovery (project_id TEXT PRIMARY KEY, base TEXT NOT NULL, draft TEXT NOT NULL, updated TEXT NOT NULL)');
const studioRecoveryByteLimit=4*1024*1024;
void studioWriteDraftCheckpoint(Database db,String id,List<Map<String,dynamic>> base,List<Map<String,dynamic>> draft){
 if(id.isEmpty||!validDraft(base)||!studioValidRecoveryDraft(draft))throw const FormatException('مسودة استرداد غير صالحة');
 final before=jsonEncode(base),after=jsonEncode(draft);
 if(utf8.encode(before).length+utf8.encode(after).length>studioRecoveryByteLimit)throw const FormatException('حجم نسخة الاسترداد أكبر من 4 MiB');
 db.execute('INSERT OR REPLACE INTO draft_recovery(project_id,base,draft,updated) VALUES(?,?,?,?)',[id,before,after,DateTime.now().toIso8601String()]);
}
StudioDraftCheckpoint? studioReadDraftCheckpoint(Database db,String id){
 final rows=db.select('SELECT base,draft,updated FROM draft_recovery WHERE project_id=?',[id]);
 if(rows.isEmpty)return null;
 final row=rows.first,base=str(row['base']),draft=str(row['draft']);
 if(utf8.encode(base).length+utf8.encode(draft).length>studioRecoveryByteLimit)throw const FormatException('حجم نسخة الاسترداد غير صالح');
 final old=jsonDecode(base),next=jsonDecode(draft);
 if(old is! List||!validDraft(old)||!studioValidRecoveryDraft(next))throw const FormatException('نسخة استرداد تالفة');
 return (base:base,draft:(next as List).map((b)=>Map<String,dynamic>.from(b as Map)).toList(),updated:str(row['updated']));
}
void studioClearDraftCheckpoint(Database db,String id)=>db.execute('DELETE FROM draft_recovery WHERE project_id=?',[id]);

extension Manuscripts on _LibraryScreenState {
  Future<void> chooseManuscript()async{
    if(!ready)return;
    final project=await showDialog<Map<String,dynamic>>(context:studioContext,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(title:const Text('اختر مشروعًا لتحرير البحث'),content:SizedBox(width:560,height:380,child:ListView(children:[
      if(projects.isEmpty)const Padding(padding:EdgeInsets.all(12),child:Text('أنشئ مشروعًا بحثيًا أولًا.')),
      for(final p in projects)ListTile(leading:const Icon(Icons.description_outlined),title:Text(str(p['name'])),onTap:()=>Navigator.pop(dialog,p)),
    ])),actions:[TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('إلغاء')),FilledButton(onPressed:()async{
      final p=await editProject(dialog);
      if(p!=null&&dialog.mounted){setting(()=>projects.add(p));Navigator.pop(dialog,p);}
    },child:const Text('مشروع جديد'))])));
    if(mounted&&project!=null)await openManuscript(project);
  }
  Future<void> openManuscript(Map<String,dynamic> project,{BuildContext? parent})async{
    try{
      final blocks=draftBlocks(project);
      final id=str(project['id']);
      final db=profile;
      var initial=blocks;
      bool recovered=false,recoveryEnabled=false;
      String recoveryWarning='';
      if(db!=null&&profileWritable&&id.isNotEmpty){
        try{
          studioEnsureRecoveryTable(db);
          final checkpoint=studioReadDraftCheckpoint(db,id);
          recoveryEnabled=true;
          if(checkpoint!=null){
            if(jsonEncode(checkpoint.draft)==jsonEncode(blocks)){studioClearDraftCheckpoint(db,id);}
            else{
              final changed=checkpoint.base!=jsonEncode(blocks);
              final choice=await showDialog<String>(context:parent??studioContext,barrierDismissible:false,builder:(d)=>AlertDialog(
                title:const Text('نسخة استرداد غير محفوظة'),content:Text('وجدت نسخة استرداد من ${checkpoint.updated.replaceFirst('T',' ').split('.').first} تحتوي ${checkpoint.draft.length} مقطعًا.\n${changed?'تنبيه: تغيرت المسودة المحفوظة منذ إنشاء النسخة. راجعها قبل الحفظ كي لا تستبدل تغييرات أحدث.':'يمكنك استعادتها دون تغيير النسخة المحفوظة حتى تضغط حفظ.'}'),
                actions:[TextButton(onPressed:()=>Navigator.pop(d,'cancel'),child:const Text('إلغاء فتح المحرر')),TextButton(onPressed:()=>Navigator.pop(d,'discard'),child:const Text('حذف نسخة الاسترداد')),FilledButton(onPressed:()=>Navigator.pop(d,'recover'),child:const Text('استعادة ومراجعة'))],
              ));
              if(!mounted||choice==null||choice=='cancel')return;
              if(choice=='recover'){initial=checkpoint.draft;recovered=true;}
              else{studioClearDraftCheckpoint(db,id);}
            }
          }
        }catch(e){recoveryEnabled=false;recoveryWarning='تعذر تجهيز الاسترداد التلقائي: $e';}
      }else{recoveryWarning='الاسترداد التلقائي غير متاح لهذا المشروع.';}
      if(!mounted||(parent!=null&&!parent.mounted))return;
      final quotes=saved.where((b)=>membership(b).contains(project['id'])).map((b)=>Map<String,dynamic>.from(b)).toList();
      await showDialog<void>(context:parent??studioContext,barrierDismissible:false,builder:(dialog)=>Directionality(textDirection:TextDirection.rtl,child:Dialog.fullscreen(child:_ManuscriptEditor(
        project:project,initial:initial,quotes:quotes,allQuotes:saved.map((b)=>Map<String,dynamic>.from(b)).toList(),
        recovered:recovered,recoveryWarning:recoveryWarning,
        checkpoint:recoveryEnabled&&db!=null?(next){if(!projects.contains(project)||!profileWritable)throw StateError('المشروع أو التخزين غير متاح');studioWriteDraftCheckpoint(db,id,draftBlocks(project),next);}:null,
        clearCheckpoint:recoveryEnabled&&db!=null?()=>studioClearDraftCheckpoint(db,id):null,
        save:(next){
          if(!validDraft(next))throw const FormatException('بنية المسودة غير صالحة');
          if(profile==null||!profileWritable)throw StateError('التخزين المحلي غير متاح');
          if(!projects.contains(project))throw StateError('المشروع غير موجود');
          final before=project['draft'];
          project['draft']=next.map((b)=>Map<String,dynamic>.from(b)).toList();
          bool transaction=false;
          try{
            profile!.execute('BEGIN IMMEDIATE');transaction=true;
            writeProfile();
            if(recoveryEnabled&&db!=null)studioClearDraftCheckpoint(db,id);
            profile!.execute('COMMIT');transaction=false;
          }catch(_){if(transaction){try{profile!.execute('ROLLBACK');}catch(_){}}if(before==null){project.remove('draft');}else{project['draft']=before;}rethrow;}
          refreshState((){});
        },
      ))));
    }catch(e){notice('تعذر فتح محرر البحث: $e');}
  }
}
class _ManuscriptEditor extends StatefulWidget{
  const _ManuscriptEditor({required this.project,required this.initial,required this.quotes,required this.allQuotes,required this.save,required this.recovered,required this.recoveryWarning,this.checkpoint,this.clearCheckpoint});
  final bool recovered;
  final String recoveryWarning;
  final void Function(List<Map<String,dynamic>>)? checkpoint;
  final VoidCallback? clearCheckpoint;
  final Map<String,dynamic> project;
  final List<Map<String,dynamic>> initial,quotes,allQuotes;
  final void Function(List<Map<String,dynamic>>) save;
  @override State<_ManuscriptEditor> createState()=>_ManuscriptEditorState();
}
class _ManuscriptEditorState extends State<_ManuscriptEditor>{
  late List<Map<String,dynamic>> blocks;
  bool dirty=false,preview=false,closing=false;
  int selected=-1;
  bool showReferences=true,headingsOnly=false,numberHeadings=false;
  bool projectQuotesOnly=false;
  String referenceFilter='';
  final history=StudioDraftHistory();
  Timer? checkpointTimer;
  String checkpointStatus='';
  void scheduleCheckpoint(){
    if(widget.checkpoint==null)return;
    checkpointTimer?.cancel();
    checkpointTimer=Timer(const Duration(seconds:1),(){
      checkpointTimer=null;if(!mounted||!dirty)return;
      try{widget.checkpoint!(blocks);setState(()=>checkpointStatus='حُفظت نسخة استرداد محلية مستقلة');}
      catch(e){setState(()=>checkpointStatus='تعذر تحديث نسخة الاسترداد: $e');}
    });
  }
  @override void dispose(){checkpointTimer?.cancel();if(dirty&&widget.checkpoint!=null){try{widget.checkpoint!(blocks);}catch(_){}}super.dispose();}
  int typingIndex=-1;DateTime? lastTyping;
  String snapshot()=>jsonEncode(blocks);
  void resetTyping(){typingIndex=-1;lastTyping=null;}
  void restoreSnapshot(String value){blocks=(jsonDecode(value) as List).map((b)=>Map<String,dynamic>.from(b as Map)).toList();selected=-1;dirty=true;preview=false;resetTyping();}
  @override void initState(){super.initState();blocks=widget.initial.map((x)=>Map<String,dynamic>.from(x)).toList();dirty=widget.recovered;checkpointStatus=widget.recovered?'استُعيدت نسخة غير محفوظة؛ راجعها ثم احفظها.':widget.recoveryWarning;}
  void notify(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
  void update(VoidCallback change){setState((){history.record(snapshot());resetTyping();change();dirty=true;});scheduleCheckpoint();}
  void editText(Map<String,dynamic> current,String value){
    final now=DateTime.now();
    setState((){if(typingIndex!=selected||lastTyping==null||now.difference(lastTyping!).inMilliseconds>800)history.record(snapshot());typingIndex=selected;lastTyping=now;current['text']=value;dirty=true;});scheduleCheckpoint();
  }
  void undoDraft(){final value=history.undo(snapshot());if(value!=null){setState(()=>restoreSnapshot(value));scheduleCheckpoint();}}
  void redoDraft(){final value=history.redo(snapshot());if(value!=null){setState(()=>restoreSnapshot(value));scheduleCheckpoint();}}
  Future<void> chooseTemplate()async{
    if(blocks.isNotEmpty)return;
    final name=await showDialog<String>(context:context,builder:(d)=>AlertDialog(title:const Text('قوالب هيكل البحث'),content:SizedBox(width:540,child:Column(mainAxisSize:MainAxisSize.min,children:[const Text('تضيف القوالب عناوين تنظيمية فقط، ولا تنشئ نتائج علمية أو مراجع وهمية.'),for(final item in studioManuscriptTemplates.entries)ListTile(title:Text(item.key),subtitle:Text(item.value.join(' · '),maxLines:2,overflow:TextOverflow.ellipsis),onTap:()=>Navigator.pop(d,item.key))])),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إلغاء'))]));
    if(mounted&&name!=null&&blocks.isEmpty)update((){blocks=studioTemplateDraft(name);selected=blocks.isEmpty?-1:0;preview=false;});
  }
  void selectBlock(int index){setState((){resetTyping();selected=index;preview=false;});}
  void addQuote(Map<String,dynamic> choice){update((){preview=false;final at=selected<0?blocks.length:selected+1;blocks.insert(at,{'kind':'quote','text':str(choice['text']),'citation':str(choice['citation']),'book':choice['book'],'pageId':choice['pageId']});selected=at;});}
  bool saveNow(){
    try{widget.save(blocks);checkpointTimer?.cancel();checkpointTimer=null;setState((){dirty=false;resetTyping();checkpointStatus=widget.recoveryWarning;});notify('حُفظت مسودة البحث');return true;}
    catch(e){notify('تعذر حفظ المسودة: $e');return false;}
  }
  Future<void> close()async{
    if(closing)return;
    if(!dirty){Navigator.pop(context);return;}
    closing=true;
    final decision=await showDialog<String>(context:context,builder:(d)=>AlertDialog(title:const Text('تغييرات غير محفوظة'),content:const Text('هل تريد حفظ المسودة قبل الإغلاق؟'),actions:[
      TextButton(onPressed:()=>Navigator.pop(d,'cancel'),child:const Text('إلغاء')),
      TextButton(onPressed:()=>Navigator.pop(d,'discard'),child:const Text('تجاهل التغييرات')),
      FilledButton(onPressed:()=>Navigator.pop(d,'save'),child:const Text('حفظ وإغلاق')),
    ]));
    if(!mounted)return;
    closing=false;
    if(decision=='discard'){try{widget.clearCheckpoint?.call();checkpointTimer?.cancel();checkpointTimer=null;}catch(e){notify('تعذر حذف نسخة الاسترداد: $e');return;}}
    if(decision=='discard'||(decision=='save'&&saveNow())){
      setState(()=>dirty=false);
      Navigator.pop(context);
    }
  }
  Future<void> editBlock(String kind,{int? index,int level=1})async{
    String text=index==null?'':str(blocks[index]['text']);
    final value=await showDialog<String>(context:context,builder:(d)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(title:Text(kind=='heading'?'عنوان فصل أو مبحث':'نص الباحث'),content:SizedBox(width:680,child:TextFormField(initialValue:text,autofocus:true,maxLines:kind=='heading'?2:12,decoration:const InputDecoration(border:OutlineInputBorder(),hintText:'اكتب هنا'),onChanged:(v)=>text=v)),actions:[
      TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إلغاء')),
      FilledButton(onPressed:(){if(text.trim().isNotEmpty)Navigator.pop(d,text.trim());},child:const Text('اعتماد')),
    ])));
    if(value==null||!mounted)return;
    update((){if(index==null){preview=false;final at=selected<0?blocks.length:selected+1;blocks.insert(at,{'kind':kind,'text':value,if(kind=='heading')'level':level});selected=at;}else{blocks[index]['text']=value;selected=index;}});
  }
  Future<void> insertQuote()async{
    String q='';bool all=widget.quotes.isEmpty;
    final choice=await showDialog<Map<String,dynamic>>(context:context,builder:(d)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change){
      final source=all?widget.allQuotes:widget.quotes;
      final rows=source.where((b)=>str(b['text']).isNotEmpty&&str(b['citation']).isNotEmpty&&norm('${b['title']} ${b['citation']} ${b['text']}').contains(norm(q))).toList();
      return AlertDialog(title:const Text('إدراج اقتباس موثق'),content:SizedBox(width:720,height:470,child:Column(children:[
        TextField(autofocus:true,decoration:const InputDecoration(hintText:'ابحث في الفوائد',prefixIcon:Icon(Icons.search)),onChanged:(v)=>change(()=>q=v)),
        FilterChip(label:const Text('جميع المحفوظات'),selected:all,onSelected:(v)=>change(()=>all=v)),
        Expanded(child:rows.isEmpty?const Center(child:Text('لا توجد فوائد مطابقة')):ListView.builder(itemCount:rows.length,itemBuilder:(_,i){final b=rows[i];return ListTile(title:Text(str(b['title']).isEmpty?str(b['citation']):str(b['title'])),subtitle:Text('${b['citation']}\n${b['text']}',maxLines:4,overflow:TextOverflow.ellipsis),onTap:()=>Navigator.pop(d,b));})),
      ])),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إلغاء'))]);
    })));
    if(choice==null||!mounted)return;
    addQuote(choice);
  }
  void move(int index,int delta){
    final target=index+delta;if(target<0||target>=blocks.length)return;
    update((){final block=blocks.removeAt(index);blocks.insert(target,block);selected=target;});
  }
  Future<void> remove(int index)async{
    final yes=await showDialog<bool>(context:context,builder:(d)=>AlertDialog(title:const Text('حذف هذا المقطع؟'),content:const Text('لا يحذف الاقتباس من المحفوظات العامة.'),actions:[TextButton(onPressed:()=>Navigator.pop(d,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(d,true),child:const Text('حذف'))]));
    if(yes==true&&mounted)update((){blocks.removeAt(index);selected=-1;});
  }
  Future<void> export()async{
    if(blocks.isEmpty||!validDraft(blocks)){notify('أكمل المقاطع الفارغة قبل التصدير');return;}
    String type='docx',error='',coverDetails='';bool busy=false,includeOutline=true,numbered=numberHeadings,footnotes=false,cover=false;
    await showDialog<void>(context:context,builder:(d)=>Directionality(textDirection:TextDirection.rtl,child:StatefulBuilder(builder:(ctx,change)=>AlertDialog(title:const Text('تصدير مسودة البحث'),content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      DropdownButton<String>(value:type,items:const [DropdownMenuItem(value:'docx',child:Text('Word — DOCX')),DropdownMenuItem(value:'html',child:Text('HTML — للطباعة من المتصفح')),DropdownMenuItem(value:'pdf',child:Text('PDF — عبر المتصفح المحلي')),DropdownMenuItem(value:'txt',child:Text('نص UTF-8'))],onChanged:busy?null:(v){if(v!=null)change(()=>type=v);}),
      CheckboxListTile(value:includeOutline,onChanged:busy?null:(v)=>change(()=>includeOutline=v==true),title:const Text('إضافة فهرس المحتويات')),
      CheckboxListTile(value:numbered,onChanged:busy?null:(v)=>change(()=>numbered=v==true),title:const Text('ترقيم العناوين هرميًا')),
      if(type=='pdf')const Text('يستخدم Edge أو Chrome المثبت محليًا لإنشاء PDF عربي من المسودة. تظهر المراجع نصيًا؛ لا يتطلب رفع البحث لأي موقع.'),
      if(type!='txt')CheckboxListTile(value:cover,onChanged:busy?null:(v)=>change(()=>cover=v==true),title:const Text('صفحة غلاف مستقلة')),
      if(cover&&type!='txt')TextFormField(initialValue:coverDetails,enabled:!busy,maxLength:1000,maxLines:3,decoration:const InputDecoration(labelText:'اسم الباحث، الجهة، التاريخ (اختياري)'),onChanged:(v)=>coverDetails=v),
      if(type=='docx')CheckboxListTile(value:footnotes,onChanged:busy?null:(v)=>change(()=>footnotes=v==true),title:const Text('حواشٍ سفلية مرقمة في Word')),
      const Text('يتضمن الملف المسودة الحالية وترتيب الفصول والاقتباسات ومراجعها. لن يُستبدل ملف موجود. يفحص البرنامج بنية الحزمة والحجم قبل إعلان نجاح الحفظ؛ لا يغني ذلك عن معاينة التنسيق في Word أو PDF.'),
      if(error.isNotEmpty)SelectableText(error),
    ]),actions:[TextButton(onPressed:busy?null:()=>Navigator.pop(d),child:const Text('إغلاق')),FilledButton(onPressed:busy?null:()async{
      change((){busy=true;error='';});
      try{
        final location=await fs.getSaveLocation(suggestedName:'Shamela-${DateTime.now().millisecondsSinceEpoch}.$type',acceptedTypeGroups:[fs.XTypeGroup(label:type.toUpperCase(),extensions:[type])]);
        if(location==null)return;
        final dest=File(location.path);
        if(!dest.path.toLowerCase().endsWith('.$type'))throw const FormatException('امتداد الملف غير مطابق');
        if(await dest.exists())throw StateError('الملف موجود، اختر اسمًا جديدًا');
        final data=type=='pdf'?await studioRenderManuscriptPdf(manuscriptHtml(widget.project,blocks,includeOutline:includeOutline,numberHeadings:numbered,coverDetails:cover?coverDetails:'',includeCover:cover)):type=='docx'?manuscriptDocx(widget.project,blocks,includeOutline:includeOutline,numberHeadings:numbered,footnotes:footnotes,coverDetails:cover?coverDetails:'',includeCover:cover):utf8.encode('\uFEFF${type=='html'?manuscriptHtml(widget.project,blocks,includeOutline:includeOutline,numberHeadings:numbered,coverDetails:cover?coverDetails:'',includeCover:cover):manuscriptPlain(widget.project,blocks,includeOutline:includeOutline,numberHeadings:numbered)}');
        final bytes=await studioWriteVerifiedExport(dest,data,type,footnotes:footnotes);
        if(ctx.mounted)Navigator.pop(d);if(mounted)notify('تم تصدير البحث وفحص بنية الملف ($bytes بايت): ${dest.path}');
      }catch(e){if(ctx.mounted)change(()=>error=str(e));}
      finally{if(ctx.mounted)change(()=>busy=false);}
    },child:const Text('اختيار مكان الحفظ'))]))));
  }
  Widget outline(){
    final theme=Theme.of(context),sections=manuscriptOutline(blocks);
    final byIndex={for(final s in sections)s.index:s};
    return Container(decoration:BoxDecoration(color:theme.colorScheme.surface,border:Border.all(color:theme.dividerColor),borderRadius:BorderRadius.circular(10)),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('هيكل البحث',style:theme.textTheme.titleMedium),Text('${blocks.length} مقطع • اسحب لإعادة الترتيب',style:theme.textTheme.bodySmall),FilterChip(label:const Text('العناوين فقط'),selected:headingsOnly,onSelected:(v)=>setState(()=>headingsOnly=v))])),
      const Divider(height:1),
      Expanded(child:headingsOnly?ListView.builder(itemCount:sections.length,itemBuilder:(_,i){final s=sections[i];return ListTile(dense:true,selected:selected==s.index,contentPadding:EdgeInsetsDirectional.only(start:12.0+(s.level-1)*12,end:8),title:Text('${s.number}  ${s.title}',maxLines:2,overflow:TextOverflow.ellipsis),onTap:()=>selectBlock(s.index));}):blocks.isEmpty?const Padding(padding:EdgeInsets.all(14),child:Text('أضف فصلًا أو فقرة أو اقتباسًا.')):ReorderableListView.builder(buildDefaultDragHandles:false,itemCount:blocks.length,onReorderItem:(oldIndex,newIndex){
        final chosen=selected>=0&&selected<blocks.length?blocks[selected]:null;
        update((){studioReorder(blocks,oldIndex,newIndex);if(chosen!=null)selected=blocks.indexOf(chosen);});
      },itemBuilder:(_,i){
        final b=blocks[i],kind=b['kind'];
        return ListTile(key:ObjectKey(b),dense:true,selected:selected==i,leading:Icon(kind=='heading'?Icons.title:kind=='quote'?Icons.format_quote:Icons.notes,size:17),title:Text(byIndex[i]==null?str(b['text']):'${byIndex[i]!.number}  ${b['text']}',maxLines:2,overflow:TextOverflow.ellipsis),trailing:ReorderableDragStartListener(index:i,child:const Icon(Icons.drag_indicator,size:18)),onTap:()=>selectBlock(i));
      })),
      const Divider(height:1),Padding(padding:const EdgeInsets.all(12),child:Text('${manuscriptReferences(blocks).length} موضع مرجعي',style:theme.textTheme.bodySmall)),
    ]));
  }
  Widget referencePane(){
    final theme=Theme.of(context),refs=manuscriptReferences(blocks);
    final rows=(projectQuotesOnly?widget.quotes:widget.allQuotes).where((b)=>str(b['text']).trim().isNotEmpty&&str(b['citation']).trim().isNotEmpty&&norm('${b['title']} ${b['text']} ${b['citation']}').contains(norm(referenceFilter.trim()))).toList();
    return Container(decoration:BoxDecoration(color:theme.colorScheme.surface,border:Border.all(color:theme.dividerColor),borderRadius:BorderRadius.circular(10)),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Padding(padding:const EdgeInsets.all(12),child:Text('الفوائد والمراجع',style:theme.textTheme.titleMedium)),
      Padding(padding:const EdgeInsets.symmetric(horizontal:10),child:TextField(decoration:const InputDecoration(hintText:'ابحث في المحفوظات',prefixIcon:Icon(Icons.search,size:18)),onChanged:(v)=>setState(()=>referenceFilter=v))),
      Padding(padding:const EdgeInsets.symmetric(horizontal:10),child:FilterChip(label:const Text('فوائد المشروع فقط'),selected:projectQuotesOnly,onSelected:(v)=>setState(()=>projectQuotesOnly=v))),
      Padding(padding:const EdgeInsets.all(10),child:Text('${rows.length} فائدة متاحة للإدراج',style:theme.textTheme.bodySmall)),
      Expanded(child:rows.isEmpty?const Center(child:Text('لا توجد فوائد مطابقة')):ListView.separated(itemCount:rows.length,separatorBuilder:(_,__)=>const Divider(height:1),itemBuilder:(_,i){
        final b=rows[i];return ListTile(dense:true,title:Text(str(b['title']).isEmpty?str(b['text']):str(b['title']),maxLines:3,overflow:TextOverflow.ellipsis),subtitle:Text(str(b['citation']),maxLines:2,overflow:TextOverflow.ellipsis),trailing:IconButton(tooltip:'إدراج الفائدة',onPressed:()=>addQuote(b),icon:const Icon(Icons.add_circle_outline,size:19)));
      })),
      const Divider(height:1),
      Padding(padding:const EdgeInsets.all(12),child:Text('المواضع والمراجع · ${refs.length}',style:theme.textTheme.titleSmall)),
      Expanded(child:refs.isEmpty?const Padding(padding:EdgeInsets.all(12),child:Text('تظهر المراجع بعد إدراج الاقتباسات.')):ListView.builder(itemCount:refs.length,itemBuilder:(_,i)=>ListTile(dense:true,title:SelectableText('[${i+1}] ${refs[i]}',style:theme.textTheme.bodySmall),trailing:IconButton(tooltip:'الانتقال إلى الاقتباس التالي من المرجع',icon:const Icon(Icons.arrow_back,size:18),onPressed:(){final positions=manuscriptReferencePositions(blocks,refs[i]);if(positions.isNotEmpty)selectBlock(positions.firstWhere((p)=>p>selected,orElse:()=>positions.first));})))),
    ]));
  }
  Widget editor(){
    final theme=Theme.of(context),refs=manuscriptReferences(blocks);
    final current=selected>=0&&selected<blocks.length?blocks[selected]:null;
    final sections={for(final s in manuscriptOutline(blocks))s.index:s};
    return Container(color:theme.scaffoldBackgroundColor,child:SingleChildScrollView(padding:const EdgeInsets.all(18),child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:800),child:Container(width:double.infinity,padding:const EdgeInsets.all(28),decoration:BoxDecoration(color:theme.colorScheme.surface,border:Border.all(color:theme.dividerColor),borderRadius:BorderRadius.circular(6),boxShadow:[BoxShadow(color:Colors.black.withAlpha(12),blurRadius:16,offset:const Offset(0,4))]),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Text(str(widget.project['name']),textAlign:TextAlign.center,style:const TextStyle(fontFamily:'Traditional Arabic',fontSize:32,fontWeight:FontWeight.bold)),
      const SizedBox(height:8),Text(preview?'معاينة المسودة كاملة':'مسودة الباحث',textAlign:TextAlign.center,style:theme.textTheme.bodySmall),
      const SizedBox(height:12),const Divider(),
      if(blocks.isEmpty)Padding(padding:const EdgeInsets.symmetric(vertical:30),child:Column(children:[const Text('ابدأ كتابة البحث'),const SizedBox(height:12),FilledButton.icon(onPressed:()=>editBlock('heading'),icon:const Icon(Icons.add),label:const Text('أضف عنوانًا'))]))
      else if(preview)...[
        for(var i=0;i<blocks.length;i++)Padding(padding:const EdgeInsets.symmetric(vertical:9),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          SelectableText(numberHeadings&&sections[i]!=null?'${sections[i]!.number}  ${blocks[i]['text']}':str(blocks[i]['text']),style:TextStyle(fontFamily:'Traditional Arabic',fontSize:sections[i]==null?22:29.0-(sections[i]!.level-1)*3,height:1.8,fontWeight:sections[i]!=null?FontWeight.bold:FontWeight.normal,color:sections[i]!=null?theme.colorScheme.primary:null)),
          if(blocks[i]['kind']=='quote')Padding(padding:const EdgeInsetsDirectional.only(start:12),child:SelectableText('[${refs.indexOf(str(blocks[i]['citation']).trim())+1}] ${blocks[i]['citation']}',style:theme.textTheme.bodySmall)),
        ])),
        if(refs.isNotEmpty)...[const Divider(),Text('المواضع والمراجع',style:theme.textTheme.titleLarge),for(var i=0;i<refs.length;i++)Padding(padding:const EdgeInsets.symmetric(vertical:6),child:SelectableText('[${i+1}] ${refs[i]}'))],
      ]else if(current==null)...[
        const SizedBox(height:18),Text('اختر مقطعًا من هيكل البحث لتحريره',style:theme.textTheme.bodyMedium),
        for(var i=0;i<blocks.length;i++)ListTile(title:Text(str(blocks[i]['text']),maxLines:2,overflow:TextOverflow.ellipsis),trailing:const Icon(Icons.chevron_left),onTap:()=>selectBlock(i)),
      ]else...[
        Wrap(spacing:8,runSpacing:5,crossAxisAlignment:WrapCrossAlignment.center,children:[
          Text('المقطع ${selected+1} من ${blocks.length} · ${current['kind']=='quote'?'اقتباس موثق':current['kind']=='heading'?'عنوان فصل':'نص الباحث'}',style:theme.textTheme.bodySmall),
          IconButton(tooltip:'السابق',onPressed:selected>0?()=>selectBlock(selected-1):null,icon:const Icon(Icons.chevron_right)),
          IconButton(tooltip:'التالي',onPressed:selected+1<blocks.length?()=>selectBlock(selected+1):null,icon:const Icon(Icons.chevron_left)),
          IconButton(tooltip:'تحريك لأعلى',onPressed:selected>0?()=>move(selected,-1):null,icon:const Icon(Icons.arrow_upward,size:18)),
          IconButton(tooltip:'تحريك لأسفل',onPressed:selected+1<blocks.length?()=>move(selected,1):null,icon:const Icon(Icons.arrow_downward,size:18)),
          IconButton(tooltip:'حذف المقطع',onPressed:()=>remove(selected),icon:const Icon(Icons.delete_outline,size:18)),
        ]),
        const SizedBox(height:12),
        if(current['kind']=='heading')Padding(padding:const EdgeInsets.only(bottom:10),child:DropdownButton<int>(value:manuscriptHeadingLevel(current),items:const [DropdownMenuItem(value:1,child:Text('فصل — المستوى الأول')),DropdownMenuItem(value:2,child:Text('مبحث — المستوى الثاني')),DropdownMenuItem(value:3,child:Text('مطلب — المستوى الثالث'))],onChanged:(v){if(v!=null)update(()=>current['level']=v);})),
        if(current['kind']=='quote')Container(decoration:BoxDecoration(color:theme.colorScheme.secondaryContainer,border:BorderDirectional(start:BorderSide(color:theme.colorScheme.primary,width:3)),borderRadius:BorderRadius.circular(6)),padding:const EdgeInsets.all(18),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          SelectableText(str(current['text']),style:const TextStyle(fontFamily:'Traditional Arabic',fontSize:25,height:1.8)),const Divider(),SelectableText(str(current['citation']),style:theme.textTheme.bodySmall),const SizedBox(height:6),const Text('اقتباس ثابت من المصدر؛ لا يُعدل داخل البحث.',style:TextStyle(fontSize:11)),
        ]))else TextFormField(key:ObjectKey(current),initialValue:str(current['text']),minLines:current['kind']=='heading'?2:9,maxLines:null,style:TextStyle(fontFamily:'Traditional Arabic',fontSize:current['kind']=='heading'?28:24,height:1.8,fontWeight:current['kind']=='heading'?FontWeight.bold:FontWeight.normal),decoration:const InputDecoration(hintText:'اكتب نصك هنا',border:OutlineInputBorder()),onChanged:(v)=>editText(current,v)),
        const SizedBox(height:12),
        if(str(current['text']).trim().isEmpty)Text('لا يمكن حفظ مقطع فارغ؛ اكتب النص أو احذف المقطع.',style:TextStyle(color:theme.colorScheme.error)),
      ],
    ]))))));
  }
  @override Widget build(BuildContext context)=>PopScope(canPop:!dirty,onPopInvokedWithResult:(didPop,_){if(!didPop&&dirty)close();},child:Scaffold(
    appBar:AppBar(title:Text(str(widget.project['name']),maxLines:1,overflow:TextOverflow.ellipsis),leading:IconButton(tooltip:'إغلاق المحرر',onPressed:close,icon:const Icon(Icons.close)),actions:[
      TextButton.icon(onPressed:dirty?saveNow:null,icon:const Icon(Icons.save_outlined),label:Text(dirty?'حفظ التغييرات':'محفوظ')),
      TextButton.icon(onPressed:blocks.isEmpty||!validDraft(blocks)?null:export,icon:const Icon(Icons.file_download_outlined),label:const Text('تصدير')),
      IconButton(tooltip:'لوحة الفوائد والمراجع',onPressed:()=>setState(()=>showReferences=!showReferences),icon:const Icon(Icons.vertical_split_outlined)),
    ]),
    body:SafeArea(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Wrap(spacing:10,runSpacing:6,children:[
        IconButton(tooltip:'تراجع عن التعديل (هذه الجلسة)',onPressed:history.canUndo?undoDraft:null,icon:const Icon(Icons.undo)),
        IconButton(tooltip:'إعادة التعديل',onPressed:history.canRedo?redoDraft:null,icon:const Icon(Icons.redo)),
        if(blocks.isEmpty)OutlinedButton.icon(onPressed:chooseTemplate,icon:const Icon(Icons.description_outlined),label:const Text('قوالب البحوث')),
        PopupMenuButton<int>(tooltip:'إضافة عنوان',onSelected:(v)=>editBlock('heading',level:v),itemBuilder:(_)=>const [PopupMenuItem(value:1,child:Text('عنوان فصل')),PopupMenuItem(value:2,child:Text('عنوان مبحث')),PopupMenuItem(value:3,child:Text('عنوان مطلب'))],child:const Padding(padding:EdgeInsets.all(10),child:Row(mainAxisSize:MainAxisSize.min,children:[Icon(Icons.title,size:18),SizedBox(width:6),Text('إضافة عنوان'),Icon(Icons.arrow_drop_down)]))),
        OutlinedButton.icon(onPressed:()=>editBlock('text'),icon:const Icon(Icons.notes),label:const Text('إضافة فقرة')),
        FilledButton.icon(onPressed:insertQuote,icon:const Icon(Icons.format_quote),label:const Text('إدراج فائدة موثقة')),
        FilterChip(label:const Text('ترقيم العناوين'),selected:numberHeadings,onSelected:(v)=>setState(()=>numberHeadings=v)),
        OutlinedButton.icon(onPressed:()=>setState(()=>preview=!preview),icon:Icon(preview?Icons.edit_outlined:Icons.visibility_outlined),label:Text(preview?'تحرير':'معاينة')),
        OutlinedButton.icon(onPressed:blocks.isEmpty?null:()async{await Clipboard.setData(ClipboardData(text:manuscriptPlain(widget.project,blocks,numberHeadings:numberHeadings)));notify('نُسخ البحث مع مراجعه');},icon:const Icon(Icons.copy),label:const Text('نسخ البحث')),
      ]),
      const SizedBox(height:10),
      Builder(builder:(_){final stats=manuscriptStats(blocks);return Text('${stats.headings} عنوان · ${stats.paragraphs} فقرة · ${stats.quotes} اقتباس · ${stats.references} مرجع · ${stats.words} كلمة تقريبًا',style:Theme.of(context).textTheme.bodySmall);}),
      if(manuscriptOutline(blocks).any((s)=>s.number.split('.').contains('0')))const Text('تنبيه: يوجد عنوان فرعي دون عنوان أعلى؛ يدل الصفر في الترقيم على المستوى المفقود.'),
      Text(dirty?'تغييرات غير محفوظة — اضغط حفظ':'المسودة محفوظة محليًا. الاقتباسات نسخ ثابتة لا تتغير عند تعديل الفوائد الأصلية.'),
      const Text('التراجع والإعادة لهذه الجلسة فقط، بحد 24 لقطة و2 MiB من النصوص؛ الحفظ الصريح يبقى مطلوبًا.',style:TextStyle(fontSize:11)),
      if(checkpointStatus.isNotEmpty)Text(checkpointStatus,style:Theme.of(context).textTheme.bodySmall),
      const SizedBox(height:10),
      Expanded(child:LayoutBuilder(builder:(ctx,box){if(box.maxWidth<780)return editor();return Row(crossAxisAlignment:CrossAxisAlignment.stretch,children:[SizedBox(width:220,child:outline()),const SizedBox(width:10),Expanded(child:editor()),if(showReferences&&box.maxWidth>=1150)...[const SizedBox(width:10),SizedBox(width:275,child:referencePane())]]);})),
    ]))),
  ));
}
