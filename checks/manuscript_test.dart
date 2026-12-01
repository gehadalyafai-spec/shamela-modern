import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:shamela_modern/main.dart';

Map<String,String> readStoredZip(Uint8List bytes) {
  final view=ByteData.sublistView(bytes);
  final parts=<String,String>{};
  var p=0;
  while(p+30<=bytes.length && view.getUint32(p,Endian.little)==0x04034b50){
    expect(view.getUint16(p+8,Endian.little),0);
    final size=view.getUint32(p+18,Endian.little);
    final nameLen=view.getUint16(p+26,Endian.little);
    final extraLen=view.getUint16(p+28,Endian.little);
    final name=utf8.decode(bytes.sublist(p+30,p+30+nameLen));
    final start=p+30+nameLen+extraLen;
    final data=bytes.sublist(start,start+size);
    expect(zipCrc(data),view.getUint32(p+14,Endian.little));
    parts[name]=utf8.decode(data);
    p=start+size;
  }
  expect(view.getUint32(p,Endian.little),0x02014b50);
  return parts;
}
void main(){
  test('quick navigation ranks exact and normalized title matches',(){
    expect(commandScore('تفسير القرآن','ابن كثير','تفسير القرآن'),100);
    expect(commandScore('الأذكار','النووي','الاذكار'),100);
    expect(commandScore('رياض الصالحين','النووي','رياض'),80);
    expect(commandScore('رياض الصالحين','النووي','النووي'),50);
    expect(commandScore('رياض الصالحين','النووي','رياض النووي'),20);
    expect(commandScore('رياض الصالحين','النووي','الطبري'),0);
  });

  final project=<String,dynamic>{'name':'بحث & دراسة'};
  final blocks=<Map<String,dynamic>>[
    {'kind':'heading','text':'المقدمة'},
    {'kind':'text','text':'نص الباحث <مثال>'},
    {'kind':'quote','text':'اقتباس أول','citation':'المصدر — ج 1، ص 5'},
    {'kind':'quote','text':'اقتباس ثانٍ','citation':'المصدر — ج 1، ص 5'},
    {'kind':'heading','text':'الخاتمة'},
  ];
  test('validate draft and reject missing citations',(){
    expect(validDraft(blocks),isTrue);
    expect(validDraft(null),isTrue);
    expect(validDraft([{'kind':'quote','text':'نص'}]),isFalse);
    expect(validDraft([{'kind':'quote','text':'نص','citation':' '}]),isFalse);
    expect(validDraft([{'kind':'unknown','text':'نص'}]),isFalse);
  });
  test('references remain deduplicated and content is ordered',(){
    expect(manuscriptReferences(blocks),['المصدر — ج 1، ص 5']);
    final result=manuscriptPlain(project,blocks);
    expect(result.indexOf('المقدمة'),lessThan(result.indexOf('نص الباحث')));
    expect(result.indexOf('اقتباس ثانٍ'),lessThan(result.indexOf('الخاتمة')));
    expect(result,contains('[1] المصدر — ج 1، ص 5'));
    expect(result,contains('المواضع والمراجع'));
  });
  test('draft editing does not mutate original project',(){
    final input={'draft':blocks};
    final copied=draftBlocks(input);
    copied.first['text']='عنوان جديد';
    expect(blocks.first['text'],'المقدمة');
  });
  test('HTML escapes content and is Arabic RTL',(){
    final result=manuscriptHtml(project,blocks);
    expect(result,contains('dir="rtl"'));
    expect(result,contains('بحث &amp; دراسة'));
    expect(result,contains('&lt;مثال&gt;'));
    expect(result,isNot(contains('<مثال>')));
  });
  test('DOCX contains valid stored entries with matching CRCs',(){
    final parts=readStoredZip(manuscriptDocx(project,blocks));
    expect(parts.keys,containsAll(['[Content_Types].xml','_rels/.rels','word/document.xml']));
    final xml=parts['word/document.xml']!;
    expect(xml,contains('<w:bidi/>'));
    expect(xml,contains('بحث &amp; دراسة'));
    expect(xml,contains('&lt;مثال&gt;'));
    expect(xml,contains('المواضع والمراجع'));
    expect(xml.indexOf('المقدمة'),lessThan(xml.indexOf('الخاتمة')));
  });
}
