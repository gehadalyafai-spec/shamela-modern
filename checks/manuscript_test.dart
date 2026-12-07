import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:sqlite3/sqlite3.dart' as sql;
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  test('agent heading ranking and contextual slices preserve exact source offsets',(){
    expect(studioAgentHeadingScore('فصل في الصيام','الصيام'),greaterThan(studioAgentHeadingScore('فصل طويل في أحكام الصيام وأنواعه','الصيام')));
    expect(studioAgentHeadingScore('صيام التطوع','الصيام'),greaterThan(0));
    expect(studioAgentHeadingScore('الصيامية','الصيام'),0);
    final full='${List.filled(50,'مقدمة ').join()}😀 وفي الصيام أحكام. وخاتمة';
    final slice=studioAgentTopicSlice(full,['الصيام'],40);
    expect(slice.topicMatched,isTrue);
    expect(slice.text,contains('الصيام'));
    expect(studioAgentTextSlice(full,slice.offset,40).text,slice.text);
    expect(slice.offset,greaterThan(0));
  });
  test('agent follows prior identifiers without treating old answers as evidence',(){
    final t=StudioChatTurn('كتاب سابق','Gemini',true)..complete=true..answer='نص سابق ليس دليلًا';
    t.catalogBooks.add({'book_id':197,'title':'زاد المعاد','author':'ابن القيم'});
    final refs=studioAgentPreviousReferences([t],compact:true);
    expect(jsonEncode(refs),contains('197'));
    expect(jsonEncode(refs),isNot(contains(t.answer)));
    t.complete=false;
    expect(studioAgentPreviousReferences([t],compact:true),isEmpty);
    final plan=studioAgentParse({'calls':[{'tool':'research_book','args':{'query':'زاد المعاد','topic':'الصيام','terms':['الصوم'],'field':'body'}}],'more':false});
    expect(plan.calls.single.args['terms'],['الصوم']);
    expect(()=>studioAgentParse({'calls':[{'tool':'research_book','args':{'query':'زاد المعاد','topic':'الصيام','terms':List.filled(4,'الصوم'),'field':'body'}}],'more':false}),throwsFormatException);
  });

  test('compound book research validates model-selected scope and ranks title matches',(){
    final plan=studioAgentParse({'calls':[{'tool':'research_book','args':{'query':'زاد المعاد','author':'ابن القيم','topic':'الصيام','field':'body'}}],'more':false});
    expect(plan.calls.single.name,'research_book');
    final books=<Map<String,Object?>>[
      {'book_id':9,'book_name':'مختصر زاد المعاد','author_name':'محمد بن عبد الوهاب'},
      {'book_id':197,'book_name':'زاد المعاد في هدي خير العباد','author_name':'ابن القيم'},
      {'book_id':198,'book_name':'زاد المعاد - طبعة أخرى','author_name':'ابن قيم الجوزية'},
    ];
    expect(studioAgentResearchBooks(books,'زاد المعاد',author:'ابن القيم').map((b)=>b['book_id']),[197,198]);
    expect(studioAgentResearchBooks(books,'زاد المعاد',author:'غير موجود'),isEmpty);
    expect(()=>studioAgentParse({'calls':[{'tool':'research_book','args':{'query':'زاد المعاد','topic':'','field':'body'}}],'more':false}),throwsFormatException);
    expect(studioAgentParse({'calls':[{'tool':'get_toc','args':{'book_id':197,'query':'الصيام','read_matches':false}}],'more':true}).calls.single.args['read_matches'],false);
  });

  test('agent page slices preserve exact Unicode text and next offsets',(){
    final one=studioAgentTextSlice('أب😀ج',0,3);
    expect(one.text,'أب😀');
    expect(one.nextOffset,3);
    expect(one.total,4);
    final two=studioAgentTextSlice('أب😀ج',3,3);
    expect(two.text,'ج');
    expect(two.nextOffset,isNull);
    expect(studioAgentTextSlice('أب',10,3).text,isEmpty);
    expect(studioAgentParse({'calls':[{'tool':'read_page','args':{'book_id':42,'page_id':9,'field':'body','offset':20}}],'more':true}).calls.single.args['offset'],20);
  });

  test('AI archive keeps account isolation, source references and local research metadata',(){
    final chat=StudioChatConversation()..accountKey=studioChatConsentKey('test')..project='بحث'..customTitle='عنوان';
    final turn=StudioChatTurn('سؤال','Gemini',true)..answer='جواب'..complete=true;
    chat.turns.add(turn);
    final saved=studioChatArchive([chat]);
    final restored=studioChatRestoreArchive(jsonDecode(saved)).single;
    expect(restored.accountKey,chat.accountKey);
    expect(restored.title,'عنوان');
    expect(restored.project,'بحث');
    expect(restored.turns.single.answer,'جواب');
    expect(studioChatMarkdownExport(restored),contains('## السؤال'));
    expect(studioChatRestoreArchive({'format':'shamela-ai-archive-v1','conversations':[{'account_key':'invalid','turns':[]}]}),isEmpty);
  });

  test('agent contextual pages use real ordered IDs and bounded heading segments',(){
    final pages=<Map<String,Object?>>[{'id':5},{'id':9},{'id':20},{'id':30}];
    final headings=<Map<String,Object?>>[{'id':1,'page':5},{'id':2,'page':20}];
    expect(studioAgentPageWindow(pages,9,1,1),[5,9,20]);
    expect(studioAgentPageWindow(pages,10,1,1),isEmpty);
    expect(studioAgentHeadingWindow(pages,headings,1),[5,9]);
    expect(studioAgentHeadingWindow(pages,headings,1,offset:2),isEmpty);
    expect(studioAgentRounds('gemini',2),4);
    expect(studioAgentRounds('groq',2),2);
    expect(studioAgentQuoteStatus('هذا نص عربي','نص عربي'),'exact');
    expect(studioAgentQuoteStatus('هذا نص عربي','نص مختلف'),'missing');
  });
  test('agent advanced tools reject invalid bounds and arbitrary arguments',(){
    expect(studioAgentParse({'calls':[{'tool':'get_toc','args':{'book_id':42,'query':'الصيام'}}],'more':true}).calls.single.name,'get_toc');
    expect(()=>studioAgentParse({'calls':[{'tool':'read_page_range','args':{'book_id':42,'page_id':5,'before':20,'after':1,'field':'body'}}],'more':false}),throwsFormatException);
    expect(()=>studioAgentParse({'calls':[{'tool':'verify_quote','args':{'book_id':42,'page_id':5,'field':'both','quote':'نص عربي'}}],'more':false}),throwsFormatException);
  });

  test('AI reading appearance validates settings and packaged fonts',(){
    final d=StudioChatReading.fromJson(null);
    expect(d.size,16);
    final saved=d.copyWith(font:'Studio Cairo',size:14,width:1200);
    expect(StudioChatReading.fromJson(saved.toJson()).font,'Studio Cairo');
    expect(StudioChatReading.fromJson(saved.toJson()).size,14);
    expect(StudioChatReading.fromJson({'font':'invalid','size':200}).size,24);
    expect(StudioChatReading.fromJson({'font':'invalid'}).font,d.font);
  });
  test('author tool expands actual catalog records by author identifier',(){
    final books=<Map<String,Object?>>[
      {'book_id':1,'book_name':'كتاب أول','main_author':57,'author_name':'ابن عثيمين'},
      {'book_id':2,'book_name':'كتاب ثان','main_author':57,'author_name':'محمد بن صالح العثيمين'},
      {'book_id':3,'book_name':'شرح مؤلفات ابن عثيمين','main_author':99,'author_name':'مؤلف آخر'},
    ];
    expect(studioAgentBooksForAuthors(books,[{'author_id':57,'author':'ابن عثيمين'}]).map((r)=>r['book_id']),[1,2]);
    expect(studioChatPrompt('ما مؤلفات هذا المؤلف؟',[],[],library:true),contains('book_rows'));
  });

  test('explicit catalog requests use deterministic local records without provider quota',(){
    final rows=<Map<String,Object?>>[
      {'book_id':11235,'book_name':'فقه اللغة وسر العربية','author_name':'أبو منصور الثعالبي'},
      {'book_id':1,'book_name':'الفوائد','author_name':'ابن قيم الجوزية'},
      {'book_id':2,'book_name':'الفوائد - طبعة أخرى','author_name':'ابن القيم'},
      {'book_id':3,'book_name':'شرح كتب ابن القيم','author_name':'باحث آخر'},
    ];
    final a=studioAgentCatalogIntent('هل يوجد كتاب فقه اللغة وسر العربية للثعالبي في المكتبة؟')!;
    expect(a.author,isFalse);
    expect(studioAgentCatalogBooks(rows,a.query,author:a.author).single['book_id'],11235);
    final b=studioAgentCatalogIntent('ابحث عن كتب ابن القيم الموجودة في فهرس المكتبة.')!;
    expect(b.author,isTrue);
    expect(studioAgentCatalogBooks(rows,b.query,author:b.author).map((r)=>r['book_id']),[1,2]);
    expect(studioAgentCatalogIntent('ما حكم التلفظ بالنية؟'),isNull);
    expect(studioAgentCatalogIntent('ابحث عن كتب في الفقه الموجودة في المكتبة'),isNull);
    expect(studioFreeRetrySeconds('17'),17);
    expect(studioFreeRetrySeconds('invalid'),isNull);
  });

  test('agent validates allowed read-only tools and bounded requests',(){
    final plan=studioAgentParse({'calls':[{'tool':'find_books','args':{'query':'فقه اللغة'}},{'tool':'search_text','args':{'terms':['التلفظ بالنية'],'field':'body','book_id':42}}],'more':true});
    expect(plan.calls.length,2);
    expect(plan.more,isTrue);
    expect(()=>studioAgentParse({'calls':[{'tool':'delete_book','args':{}}],'more':false}),throwsFormatException);
    expect(()=>studioAgentParse({'calls':[{'tool':'read_page','args':{'book_id':0,'page_id':2,'field':'body'}}],'more':false}),throwsFormatException);
    expect(()=>studioAgentParse({'calls':[{'tool':'library_info','args':{'path':'secret'}}],'more':false}),throwsFormatException);
    expect(()=>studioAgentParse({'calls':List.filled(3,{'tool':'library_info','args':{}}),'more':false}),throwsFormatException);
    expect(studioChatQuickCatalogQuestion('كم عدد الكتب وأقسام المكتبة؟'),isTrue);
    expect(studioChatQuickCatalogQuestion('هل تفهم أنت وكيف اتصالك بالمكتبة؟'),isFalse);
  });
  test('agent catalog tool returns actual book IDs and author counts',(){
    final books=<Map<String,Object?>>[
      {'book_id':1,'book_name':'فقه اللغة وسر العربية','author_name':'الثعالبي','main_author':7},
      {'book_id':2,'book_name':'يتيمة الدهر','author_name':'الثعالبي','main_author':7},
    ];
    expect(studioAgentFindBooks(books,'فقه اللغة').single['book_id'],1);
    expect(studioAgentFindBooks(books,'الثعالبي',authorsOnly:true).single['matching_records'],2);
    expect(studioAgentFindBooks(books,'اسم غير موجود'),isEmpty);
  });

  test('personal free providers use fixed HTTPS endpoints and isolated consent',(){
    expect(studioFreeProviders.keys,containsAll(['gemini','groq']));
    expect(studioFreeProviders['groq']!.models.first.slug,'qwen/qwen3.8-27b');
    expect(studioFreeProviders['gemini']!.models.first.slug,'gemini-3.1-flash-lite');
    expect(studioFreeKeyValid('fake-test-key-0123456789'),isTrue);
    expect(studioFreeKeyValid('bad key'),isFalse);
    expect(studioFreeIdentity('gemini','fake-test-key-0123456789'),isNot(contains('fake-test-key')));
    expect(studioFreeIdentity('gemini','same'),isNot(studioFreeIdentity('groq','same')));
  });

  test('verified registration selection separates workspaces even with identical account email',(){
    final a={'client_id':'oaiapp_a','subject':'same','email':'same@example.test'};
    final b={'client_id':'oaiapp_b','subject':'same','email':'same@example.test'};
    final rows=studioConnectRegistrations([a,b,{'client_id':'oaiapp_pending'},{'client_id':'dynamic_agent_client','subject':'same'}],legacy:a);
    expect(rows.length,2);
    expect(rows.map((r)=>r['client_id']),containsAll(['oaiapp_a','oaiapp_b']));
    expect(studioChatConsentKey('same:oaiapp_a'),isNot(studioChatConsentKey('same:oaiapp_b')));
    expect(studioConnectError('التفويض',403,'{"error":"3p_login_workspace_scope_denied"}'),contains('مساحة عمل أخرى'));
  });

  test('OAuth invalid grant permits one fresh authorization with issued registration only',(){
    final rejected=StudioConnectHttpError('استبدال رمز التفويض',400,'{"error":"invalid_grant","code":"SECRET"}');
    expect(studioConnectRetryGrant(rejected,0),isTrue);
    expect(studioConnectRetryGrant(rejected,1),isFalse);
    expect(studioConnectRetryGrant(StudioConnectHttpError('تحميل نماذج الحساب',400,'{"error":"invalid_grant"}'),0),isFalse);
    expect(studioConnectRetryGrant(StudioConnectHttpError('استبدال رمز التفويض',403,'{"error":"subscription_sharing_user_not_eligible"}'),0),isFalse);
    expect(rejected.toString(),isNot(contains('SECRET')));
    expect(studioConnectIssuedClient('dynamic_agent_client'),isNull);
    expect(studioConnectIssuedClient('oaiapp_test'),'oaiapp_test');
    expect(studioConnectIssuedClient('invalid client'),isNull);
  });

  test('ChatGPT connection errors show stage and safe code, not raw credentials',(){
    final message=studioConnectError('استبدال رمز التفويض',400,'{"error":"invalid_grant","access_token":"SECRET_TOKEN"}',requestId:'req_123');
    expect(message,contains('HTTP 400'));
    expect(message,contains('invalid_grant'));
    expect(message,contains('req_123'));
    expect(message,isNot(contains('SECRET_TOKEN')));
    expect(studioConnectSameAccount('a','b'),isFalse);
    expect(studioConnectSameAccount(null,'b'),isTrue);
    expect(studioConnectSameAccount('a','a'),isTrue);
    expect(studioConnectError('النماذج',403,'{"error":{"code":"subscription_sharing_user_not_eligible"}}'),contains('غير مؤهل'));
  });

  test('AI consent keys are account-specific and do not expose subjects',(){
    final first=studioChatConsentKey('account-one');
    expect(first,studioChatConsentKey('account-one'));
    expect(first,isNot(studioChatConsentKey('account-two')));
    expect(first,isNot(contains('account-one')));
    expect(first,startsWith('shamela.ai.research-consent.v1.'));
  });

  test('chat reads actual local catalog counts without model guesses',(){
    final catalog=studioChatCatalog([
      {'book_id':1,'book_category':3,'main_author':7},
      {'book_id':2,'book_category':3,'main_author':7},
      {'book_id':3,'book_category':6,'main_author':8},
    ],[{'category_id':3,'category_name':'التفسير'},{'category_id':6,'category_name':'الحديث'}]);
    expect(catalog['catalog_records'],3);
    expect(catalog['distinct_main_author_ids'],2);
    expect(catalog['category_count'],2);
    expect((catalog['categories'] as List).first['records'],2);
    expect(studioChatCatalogQuestion('ممكن اعرف كيف اتصالك بالمكتبة وكم عدد الكتب واقسام المكتبة'),isTrue);
    expect(studioChatCatalogQuestion('كم عدد الكتب وأقسام المكتبة؟'),isTrue);
    expect(studioChatCatalogQuestion('ما حكم التلفظ بالنية حسب المذاهب؟'),isFalse);
    expect(studioChatCatalogQuestion('كم كتابا ألف ابن تيمية؟'),isFalse);
    expect(studioChatCatalogAnswer(catalog,engineReady:true),contains('سجلات الكتب: **3**'));
    expect(studioChatPrompt('ما أقسام المكتبة؟',[],[],library:true,catalog:catalog),contains('"catalog_records":3'));
    expect(studioChatPlanTerms({'terms':['التلفظ بالنية','نية الصلاة']}),['التلفظ بالنية','نية الصلاة']);
    expect(()=>studioChatPlanTerms({'terms':[]}),throwsFormatException);
  });

  test('chat hides generic question words and retains topical phrases',(){
    final terms=studioChatSearchTerms('ممكن تجيب لي باختصار عن حكم التلفظ بالنية حسب المذاهب والارجح فيها');
    expect(terms,contains('التلفظ بالنية'));
    expect(terms,isNot(contains('ممكن تجيب')));
    expect(terms,isNot(contains('حسب المذاهب')));
    expect(studioChatSearchTerms('وما الدليل؟',previous:'حكم التلفظ بالنية'),contains('التلفظ بالنية'));
  });
  test('chat citations are local to each answer and unknown numbers stay unresolved',(){
    expect(studioChatCitedNumbers('نص [S1] [S3] [S99]',3),{1,3});
    expect(studioChatMarkdown('قول [S1] [S99]',1),'قول [[1]](shamela-source:1) [مرجع غير متاح]');
    expect(studioChatPrompt('سؤال',[],[],library:false),contains('وضع المحادثة العامة'));
  });

  test('ChatGPT identity validation rejects wrong audience, nonce and expiry',(){
    final now=DateTime.utc(2026,12,5),seconds=now.millisecondsSinceEpoch~/1000;
    final claims=<String,dynamic>{'iss':'https://auth.openai.com','aud':'oaiapp_test','sub':'user','nonce':'fresh','exp':seconds+600,'iat':seconds-10};
    expect(()=>studioConnectValidateClaims(claims,'oaiapp_test','fresh',now:now),returnsNormally);
    expect(()=>studioConnectValidateClaims(claims,'wrong','fresh',now:now),throwsFormatException);
    expect(()=>studioConnectValidateClaims(claims,'oaiapp_test','wrong',now:now),throwsFormatException);
    expect(()=>studioConnectValidateClaims({...claims,'exp':seconds-1},'oaiapp_test','fresh',now:now),throwsFormatException);
    expect(()=>studioConnectVerifyId('a.b.c',{'keys':[]},'oaiapp_test','fresh',now:now),throwsFormatException);
  });

  test('AI direct prompt requires verified evidence and checks response quotes',(){
    final e=StudioAiEvidence(id:'4268-57',field:'body',text:'الدين النصيحة حديث عظيم',citation:'مصدر',book:'كتاب',author:'مؤلف',pageMapped:true,terms:['الدين النصيحة']);
    expect(()=>studioAiWebPrompt('اشرح الحديث',[e]),throwsFormatException);
    e.exactLocalVerified=true;
    expect(studioAiWebPrompt('اشرح الحديث',[e]),contains('4268-57:body'));
    expect(studioConnectChallenge('dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk'),'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM');
    expect(studioConnectUuid(),matches(RegExp(r'^urn:uuid:[0-9a-f-]{36}$')));
    const json='{"statements":[{"comment":"تعليق","source":"4268-57:body","quote":"الدين النصيحة حديث عظيم"}]}';
    expect(studioAiValidateDraft(studioAiDecodeWebDraft(json),[e]).length,1);
    expect(()=>studioAiValidateDraft(studioAiDecodeWebDraft(json.replaceAll('حديث عظيم','حديث صحيح')),[e]),throwsFormatException);
  });

  test('AI excerpt chooses a literal window near a matching phrase',(){
    final text=List.filled(1500,'كلمة').join(' ')+'\nالدِّينُ النَّصيحةُ حديث عظيم\n'+List.filled(500,'كلمة').join(' ');
    final excerpt=studioAiExcerpt(text,['الدين النصيحة'],limit:200);
    expect(text.contains(excerpt),isTrue);
    expect(studioReferenceHasAnchors(excerpt,['الدين النصيحة']),isTrue);
    expect(excerpt.runes.length,lessThanOrEqualTo(200));
  });

  test('AI plan is bounded and avoids joining across stop words',(){
    final terms=studioAiTerms('ما أثر النية على صحة الأعمال؟');
    expect(terms,contains('أثر النية'));
    expect(terms,contains('صحة الأعمال'));
    expect(terms,isNot(contains('النية صحة')));
    expect(terms.length,lessThanOrEqualTo(6));
    expect(()=>studioAiValidatePlan({'terms':['أ','ب','ج','د','ه','و','ز']}),throwsFormatException);
  });
  test('AI quotes must be literal and attributable to supplied field',(){
    final e=StudioAiEvidence(id:'4268-57',field:'body',text:'الدين النصيحة حديث عظيم',citation:'مصدر',book:'كتاب',author:'مؤلف',pageMapped:true,terms:['الدين النصيحة']);
    Map<String,Object?> draft(String id,String quote)=>{'statements':[{'source':id,'quote':quote,'comment':'تعليق يحتاج مراجعة'}]};
    expect(studioAiValidateDraft(draft('4268-57:body','الدين النصيحة حديث عظيم'),[e]).length,1);
    expect(()=>studioAiValidateDraft(draft('4268-57:foot','الدين النصيحة حديث عظيم'),[e]),throwsFormatException);
    expect(()=>studioAiValidateDraft(draft('4268-57:body','الدين النصيحة حديث صحيح'),[e]),throwsFormatException);
    expect(studioAiCosine([1,0],[1,0]),1);
    expect(studioAiCosine([1,0],[0,1]),0);
    expect(()=>studioAiCosine([1],[1,2]),throwsFormatException);
    expect(studioAiLocalModelName('qwen2.5:3b'),isTrue);
    expect(studioAiLocalModelName('model:cloud'),isFalse);
  });

  test('4268-57 reference matches quoted Arabic words without changing stored text',(){
    const sample=StudioReferenceSample('4268-57','1/63','body',['الفقه يدور على خمسة أحاديث','الدين النصيحة'],otherFieldEmpty:null);
    const raw='وفي رواية أخرى عنه أنه قال: الفقه يدورُ على خمسةِ أحاديث: "الحلال بَيِّنٌ"، وقوله: "الدِّينُ النَّصيحةُ"، وقوله ﷺ:';
    final result=studioCompareReference(sample,raw,'(¬١) حاشية');
    expect(result['status'],'sample_match');
    final details=result['anchor_results'] as List;
    expect(details.length,2);
    expect(details.every((r)=>r['expected_field_match']==true),isTrue);
    expect(studioReferenceHasAnchors('«الدِّينُ النَّصيحةُ»',['الدين النصيحة']),isTrue);
    expect(studioReferenceHasAnchors('“الدِّينُ النَّصيحةُ”',['الدين النصيحة']),isTrue);
    expect(studioReferenceHasAnchors("'الدِّينُ النَّصيحةُ'",['الدين النصيحة']),isTrue);
    expect(studioReferenceHasAnchors('الدين النصيحتان',['الدين النصيحة']),isFalse);
    final split=studioCompareReference(sample,'الفقه يدورُ على خمسةِ أحاديث','"الدِّينُ النَّصيحةُ"');
    expect(split['status'],'sample_difference');
    final anchors=split['anchor_results'] as List;
    expect(anchors[0]['expected_field_match'],isTrue);
    expect(anchors[1]['other_field_match'],isTrue);
    expect(raw,contains('"الدِّينُ النَّصيحةُ"'));
  });

  test('reference requests paginate without losing or repeating later candidates',(){
    final a=AuditBookResult(1,'أ',1),b=AuditBookResult(2,'ب',2);
    for(var i=1;i<=3;i++)a.accept('1-$i','','حاشية');
    for(var i=1;i<=2;i++)b.accept('2-$i','','حاشية');
    final first=studioReferenceRequests([a,b],limit:2);
    final second=studioReferenceRequests([a,b],limit:2,offset:first['next_offset'] as int);
    final third=studioReferenceRequests([a,b],limit:2,offset:second['next_offset'] as int);
    final ids=[for(final batch in [first,second,third])for(final row in batch['requests'] as List)row['id']];
    expect(ids,['1-1','1-2','1-3','2-1','2-2']);
    expect(third['next_offset'],isNull);
    expect(third['total_candidates'],5);
    expect(studioReferenceRequests([a,b],offset:5)['requests'],isEmpty);
  });

  test('audit comparison never treats incomplete scans as repaired',(){
    Map<String,dynamic> report({required bool complete,required bool issue, int pages=1})=>{
      'format':'shamela-integrity-v8','root':'D:/shamela','scope':'30100','deep':true,'complete':complete,
      'categories':[{'id':1,'name':'الحديث'}],
      'books':[{'id':30100,'name':'كتاب','status':'ok','pages':pages,'checked':pages,'errors':0,'invalid_ids':0,
       'missing_documents':0,'duplicate_page_ids':0,'empty':0,'foot_only':issue?1:0,
       'missing_ids':[],'duplicate_ids':[],'empty_ids':[],'foot_only_ids':issue?['30100-5']:[]}],
    };
    final before=report(complete:true,issue:true);
    final incomplete=studioCompareAuditReports(before,report(complete:false,issue:false));
    expect(incomplete['page_comparison_enabled'],isFalse);
    expect(incomplete['changes'],isEmpty);
    final compared=studioCompareAuditReports(before,report(complete:true,issue:false));
    expect(compared['comparable_books'],1);
    expect((compared['changes'] as List).single['no_longer_reported'],['30100-5']);
    expect(studioCompareAuditReports(before,report(complete:true,issue:false,pages:2))['changes'],isEmpty);
    final plan=studioBuildReviewPlan(before);
    expect(plan['read_only'],isTrue);
    expect((plan['tasks'] as List).single['page_ids'],['30100-5']);
    expect(studioReadIntegrityReport(jsonEncode(before))['scope'],'30100');
  });

  test('reference packs round trip and reject duplicate or invalid IDs',(){
    final data=jsonEncode(studioReferencePack(studioReferenceSamples));
    final parsed=studioParseReferencePack(data);
    expect(parsed.length,studioReferenceSamples.length);
    expect(parsed.last.otherFieldEmpty,isNull);
    expect(parsed.first.url,'https://shamela.ws/book/23606/347');
    expect(()=>studioParseReferencePack(jsonEncode(studioReferencePack([parsed.first,parsed.first]))),throwsFormatException);
    expect(()=>studioParseReferencePack('{"format":"unknown"}'),throwsFormatException);
  });
  test('reference requests are bounded and contain no local text',(){
    final book=AuditBookResult(30100,'كتاب',null);
    for(var i=1;i<=3;i++){book.accept('30100-$i','','نص خاص');}
    final data=studioReferenceRequests([book],limit:2);
    expect(data['total_candidates'],3);
    expect(data['truncated'],isTrue);
    expect((data['requests'] as List).length,2);
    expect(jsonEncode(data),isNot(contains('نص خاص')));
  });
  test('evidence deduplicates page and field, keeping independent field provenance',(){
    final rows=[{'id':'10-20','matched_field':'both','body':'متن','foot':'حاشية'}];
    final hits=studioMergeEvidence({'أول':rows,'ثان':[{'id':'10-20','matched_field':'foot','body':'','foot':'حاشية'}]});
    expect(hits.length,2);
    expect(hits.first.field,'foot');
    expect(hits.first.phrases.length,2);
    expect(studioEvidencePhrases('عبارة\nعبارة\nأخرى'),['عبارة','أخرى']);
  });

  test('reference samples allow display normalization but never merge fields',(){
    const sample=StudioReferenceSample('23606-347','360','body',['بسم الله الرحمن الرحيم','مدخل الصدق، ومخرج الصدق']);
    const body='<span data-type="title">عنوان</span> ﷽ مَدْخَل الصِّدق، ومَخرج الصِّدق';
    expect(studioCompareReference(sample,body,'')['status'],'sample_match');
    expect(studioCompareReference(sample,'',body)['status'],'other_field');
    expect(studioCompareReference(sample,body,'حاشية')['status'],'field_layout_differs');
    expect(studioCompareReference(sample,'﷽','مدخل الصدق ومخرج الصدق')['status'],'sample_difference');
    expect(studioCompareReference(sample,'','')['status'],'sample_difference');
    expect(studioReferenceHasAnchors('مدخل الصدق ومخرجه',['مدخل الصدق ومخرج الصدق']),isFalse);
  });
  test('reference foot-only layout and full foot-only audit IDs are preserved',(){
    const sample=StudioReferenceSample('30100-5','9','foot',['الفصل الأول دراسة الكتاب']);
    const foot='الفصل الأول دراسة الكتاب\n_________\n(١) حاشية';
    expect(studioCompareReference(sample,'',foot)['status'],'sample_match');
    expect(studioCompareReference(sample,foot,'')['status'],'other_field');
    final result=AuditBookResult(30100,'المنتخب',null);
    for(var i=1;i<=40;i++){result.accept('30100-$i','',foot);}
    expect(result.footOnly,40);
    expect(result.toJson()['foot_only_ids'],[for(var i=1;i<=40;i++)'30100-$i']);
    expect(result.samples.length,12);
  });

  test('reader span cache reuses only an identical display signature',(){
    final cache=StudioReaderSpanCache();var builds=0;
    TextSpan build(){builds++;return const TextSpan(text:'نص');}
    final first=cache.get(1,('source','style',true),build);
    expect(identical(cache.get(1,('source','style',true),build),first),isTrue);
    expect(builds,1);
    cache.get(1,('source','style',false),build);expect(builds,2);
    cache.remove(1);cache.get(1,('source','style',false),build);expect(builds,3);
    cache.clear();cache.get(1,('source','style',false),build);expect(builds,4);
    expect(cache.hits,1);
  });

  test('known religious ligatures expand optionally while exact source offsets survive',(){
    const source='قبل \uFDFF ثم \uFDFA ثم \uFDFD \uE001 بعد';
    final display=studioReadingDisplay(source,expandHonorifics:true);
    expect(display,'قبل عز وجل ثم صلى الله عليه وسلم ثم $studioFullBasmala \uE001 بعد');
    final begin=display.indexOf('عز وجل'),finish=display.indexOf(' وسلم')+5;
    expect(studioOriginalDisplaySelection(source,TextSelection(baseOffset:begin,extentOffset:finish),expandHonorifics:true),'\uFDFF ثم \uFDFA');
    expect(studioOriginalDisplaySelection(source,TextSelection(baseOffset:0,extentOffset:display.length),expandHonorifics:true),source);
    expect(studioReadingDisplay('\uFDFB \uFDFE \uFDFF'),'\uFDFB \uFDFE \uFDFF');
    expect(studioReadingDisplay('\uFDFB \uFDFE \uFDFF',expandHonorifics:true),'جل جلاله سبحانه وتعالى عز وجل');
    expect(StudioReaderAppearance.fromJson({}).expandHonorifics,isTrue);
    expect(StudioReaderAppearance.fromJson(const StudioReaderAppearance(expandHonorifics:false).toJson()).expandHonorifics,isFalse);
  });

  test('snapshot inspection rejects non-profile database and preserves counts',()async{
    final dir=await Directory.systemTemp.createTemp('studio-inspect-profile');
    try{
      final file=File('${dir.path}${Platform.pathSeparator}profile.db');
      final db=sql.sqlite3.open(file.path);
      try{db.execute('CREATE TABLE preferences(id INTEGER PRIMARY KEY,data TEXT NOT NULL)');db.execute('INSERT INTO preferences VALUES(1,?)',[jsonEncode({'projects':[{'id':'1'}],'saved':[],'favorites':[1,2]})]);studioWriteDataset(db,'lexicon',(name:'lexicon.tsv',content:'علم\tعلم\tمصدر'));}finally{db.dispose();}
      final before=await file.readAsBytes(),result=studioInspectProfileSnapshot(file.path);
      expect(result.counts['projects'],1);expect(result.counts['favorites'],2);expect(result.counts['scientific_datasets'],1);expect(await file.readAsBytes(),before);
      final other=File('${dir.path}${Platform.pathSeparator}other.db');
      final invalid=sql.sqlite3.open(other.path);invalid.execute('CREATE TABLE page(id INTEGER)');invalid.dispose();
      expect(()=>studioInspectProfileSnapshot(other.path),throwsFormatException);
    }finally{await dir.delete(recursive:true);}
  });
  test('direct search export retains rank, title identity and separate source fields',(){
    final page=(total:102,version:'15',next:'1:aa',rows:[{'id':'10-20','matched_field':'foot','body':'','foot':'حاشية\nنص'},{'id':'10-21','matched_field':'body','body':'متن','foot':''}]);
    final output=jsonDecode(studioCursorExportJson(page,index:1,term:'نص',mode:'phrase',field:'both',titles:false,exclude:'',scope:{10},slop:4,books:{10:{'book_name':'كتاب','author_name':'مؤلف'}})) as Map;
    expect(output['totalSourceDocuments'],102);expect(output['linkedExpansion'],isFalse);
    final rows=output['results'] as List;expect(rows.first['rank'],101);expect(rows.first['foot'],'حاشية\nنص');expect(rows.first['body'],'');
    expect(rows.first['idKind'],'page');expect(rows.last['sourceId'],'10-21');
  });
  test('search export is exclusive and leaves existing data intact',()async{
    final dir=await Directory.systemTemp.createTemp('studio-search-export');
    try{
      final path='${dir.path}${Platform.pathSeparator}results.json';
      await studioWriteNewSearchExport(path,'{"test":1}');
      await expectLater(studioWriteNewSearchExport(path,'{"test":2}'),throwsA(isA<FileSystemException>()));
      expect(await File(path).readAsString(),'{"test":1}');
    }finally{await dir.delete(recursive:true);}
  });

  test('tafsir source newlines are not doubled by synthetic heading breaks',(){
    final page=parseReaderPage('<span data-type="title" id=toc-189>سورة الأسراء</span>\n\uFDFD\n\n<span data-type="title" id=toc-190>[سورة الإسراء (١٧) : الآيات ٨٠ الى ٨٢]</span>\nنص \uFDFA');
    expect(page.text,'سورة الأسراء\n\uFDFD\n\n[سورة الإسراء (١٧) : الآيات ٨٠ الى ٨٢]\nنص \uFDFA');
    expect(page.headings.length,2);
    expect(page.text.substring(page.headings.first.start,page.headings.first.end),'سورة الأسراء');
    expect(page.sourceRed,isEmpty);
    expect(studioReadingSymbols.allMatches(page.text).map((m)=>m.group(0)),[studioBasmalaGlyph,studioSalawatGlyph]);
    expect(studioReadingDisplay(page.text),contains('$studioFullBasmala\n\n'));
    expect(studioReadingDisplay(page.text),contains(studioSalawatGlyph));
  });
  test('tafsir outline preserves recorded cross-surah parents and exposes only active branch',(){
    final all=studioOutlineEntries(
      [{'id':147,'page':284,'parent':0},{'id':151,'page':290,'parent':147},{'id':189,'page':347,'parent':0},{'id':190,'page':347,'parent':189},{'id':191,'page':350,'parent':189}],
      [{'id':284},{'id':290},{'id':347},{'id':350}],
      {147:'سورة الأنفال',151:'[سورة التوبة (٩) : آية ٤٦]',189:'سورة الأسراء',190:'[سورة الإسراء (١٧) : الآيات ٨٠ الى ٨٢]',191:'[سورة الإسراء (١٧) : آية ٨٢]'});
    final active=studioActiveOutlineIds(all,2);
    expect(active,{189,190});
    expect(studioVisibleOutline(all,studioOutlineCollapsed(all,active),'').map((r)=>r.id),[147,189,190,191]);
    expect(studioVisibleOutline(all,studioOutlineCollapsed(all,active,follow:false),'').map((r)=>r.id),[147,189]);
    expect(studioVisibleOutline(all,{147,189},'التوبة').single.parent,147);
  });

  test('outline orders children under exact stored parents and folds other branches',(){
    final rows=<Map<String,Object?>>[
      {'id':1,'page':10,'parent':0},{'id':2,'page':20,'parent':0},
      {'id':3,'page':11,'parent':1},{'id':4,'page':12,'parent':3},
      {'id':5,'page':21,'parent':2},{'id':6,'page':99,'parent':999}];
    final pages=<Map<String,Object?>>[for(final id in [10,11,12,20,21]){'id':id}];
    final all=studioOutlineEntries(rows,pages,{1:'سورة أولى',2:'سورة ثانية',3:'فصل',4:'آيات',5:'تفسير',6:'عنوان مستقل'});
    expect(all.map((r)=>r.id),[1,3,4,2,5,6]);
    final active=studioActiveOutlineIds(all,2);
    expect(studioOutlineActivePath(all,active),{3,1});
    final folded=studioOutlineCollapsed(all,active);
    expect(studioVisibleOutline(all,folded,'').map((r)=>r.id),[1,3,4,2,6]);
    expect(studioVisibleOutline(all,folded,'تفسير').single.id,5);
    expect(studioVisibleOutline(all,studioOutlineCollapsed(all,active,follow:false),'').map((r)=>r.id),[1,2,6]);
    expect(studioVisibleOutline(all,studioOutlineCollapsed(all,active,closed:{1}),'').map((r)=>r.id),[1,2,6]);
    expect(all.last.index,isNull);
  });
  test('outline handles forward parents and cycles without dropping or duplicating headings',(){
    final all=studioOutlineEntries([{'id':3,'parent':1,'page':3},{'id':1,'parent':0,'page':1},{'id':4,'parent':5,'page':4},{'id':5,'parent':4,'page':5},{'id':6,'parent':6,'page':6}],[for(var i=1;i<=6;i++){'id':i}],{});
    expect(all.map((r)=>r.id),[1,3,4,5,6]);
    expect(all.where((r)=>r.parent==null).map((r)=>r.id),[1,4,6]);
    expect(all.first.expandable,isTrue);
    expect(all.last.expandable,isFalse);
  });

  test('standard basmala ligature displays the complete phrase and preserves source selection',(){
    const source='قبل \uFDFD بعد';
    final shown=studioReadingDisplay(source),start=shown.indexOf(studioFullBasmala),end=start+studioFullBasmala.length;
    expect(shown,'قبل $studioFullBasmala بعد');
    expect(studioOriginalDisplaySelection(source,TextSelection(baseOffset:start,extentOffset:end)),'\uFDFD');
    expect(studioOriginalDisplaySelection(source,TextSelection(baseOffset:start+1,extentOffset:end-1)),'\uFDFD');
    expect(studioOriginalDisplaySelection(source,TextSelection(baseOffset:end+1,extentOffset:shown.length)),'بعد');
    expect(studioOriginalDisplaySelection(source,TextSelection(baseOffset:shown.length,extentOffset:0)),source);
    expect(studioReadingDisplay('بسم \uE001'), 'بسم \uE001');
  });
  test('explicit red source ranges are retained without altering source words or inferring CSS classes',(){
    final p=parseReaderPage('<p>قبل <font color="#a00">أحمر</font> <span style="color: blue">أزرق</span> <span class="red">مجهول</span></p><h2 style="color:maroon">عنوان</h2>');
    expect(p.sourceRed.map((r)=>p.text.substring(r.start,r.end)),['أحمر','عنوان']);
    expect(p.text,'قبل أحمر أزرق مجهول\nعنوان');
    expect(p.headings.length,1);
    expect(studioTypographyEvidence('<p>\uFDFD</p>'),contains('U+FDFD'));
  });

  test('cursor acceptance has a distinct session parity stage',(){
    expect(studioAcceptanceStageNames.length,9);
    expect(studioAcceptanceStageNames.last,'مطابقة محرك الجلسة المستمرة');
    expect(studioBridgeLengths['CursorSession'],8885);
  });

  test('Word package verifier checks central directory and content CRCs',(){
    final bytes=manuscriptDocx({'name':'بحث'},[{'kind':'quote','text':'نص','citation':'كتاب'}],footnotes:true);
    expect(studioVerifyStoredDocx(bytes,footnotes:true),contains('word/footnotes.xml'));
    final broken=Uint8List.fromList(bytes);broken[80]^=1;
    expect(()=>studioVerifyStoredDocx(broken),throwsFormatException);
    expect(()=>studioVerifyStoredDocx(Uint8List.sublistView(bytes,0,bytes.length-1)),throwsFormatException);
    expect(()=>studioVerifyStoredDocx(manuscriptDocx({'name':'بحث'},[]),footnotes:true),throwsFormatException);
  });
  test('frame timing sample bounds and nearest rank percentiles',(){
    final frames=StudioFrameSamples(capacity:3);
    frames.add(100,100);frames.add(1000,2000);frames.add(18000,1000);frames.add(3000,20000);
    expect(frames.length,3);expect(frames.slow60,2);
    expect(frames.percentile(false,.95),18000);expect(frames.percentile(true,.5),2000);
    frames.clear();expect(frames.percentile(false,.95),isNull);
  });
  test('verified export refuses to overwrite a pre-existing file',()async{
    final dir=await Directory.systemTemp.createTemp('studio-export');
    try{
      final file=File('${dir.path}${Platform.pathSeparator}research.docx');
      final bytes=manuscriptDocx({'name':'بحث'},[]);
      expect(await studioWriteVerifiedExport(file,bytes,'docx'),bytes.length);
      await expectLater(studioWriteVerifiedExport(file,bytes,'docx'),throwsA(isA<FileSystemException>()));
      expect(await file.readAsBytes(),bytes);
    }finally{await dir.delete(recursive:true);}
  });

  test('scientific dataset storage persists independent kinds and supports deletion',(){
    final db=sql.sqlite3.openInMemory();
    try{
      expect(studioReadDataset(db,'sources'),isNull);
      final first=(name:'refs.tsv',content:'topic\t1\t1\twitness\tsource');
      final second=(name:'lexicon.tsv',content:'علم\tعلم\tمصدر');
      studioWriteDataset(db,'sources',first);
      studioWriteDataset(db,'lexicon',second);
      expect(studioReadDataset(db,'sources'),first);
      expect(studioReadDataset(db,'lexicon'),second);
      studioDeleteDataset(db,'sources');
      expect(studioReadDataset(db,'sources'),isNull);
      expect(studioReadDataset(db,'lexicon'),second);
      expect(()=>studioWriteDataset(db,'unknown',first),throwsFormatException);
      expect(()=>studioWriteDataset(db,'verses',(name:'x',content:'')),throwsFormatException);
    }finally{db.dispose();}
  });

  test('large markup async parser preserves text headings and images exactly',()async{
    final raw='<h2>عنوان</h2><p>'+List.filled(9000,'نص عربي ').join()+'</p><img src="images/a.png">';
    final foot='<p>حاشية</p>';
    expect(raw.length,greaterThan(studioLargeMarkupThreshold));
    final expected=studioParseFields(raw,foot),actual=await studioParseFieldsAsync(raw,foot);
    expect(actual.body.text,expected.body.text);
    expect(actual.body.headings,expected.body.headings);
    expect(actual.body.images,expected.body.images);
    expect(actual.foot.text,expected.foot.text);
  });

  test('book metadata loader preserves exact rows and reads in a separate isolate',()async{
    final dir=await Directory.systemTemp.createTemp('studio-book-metadata');
    final file='${dir.path}${Platform.pathSeparator}book.db';
    try{
      final db=sql.sqlite3.open(file);
      try{
        db.execute('CREATE TABLE page(id INTEGER,part INTEGER,page INTEGER)');
        db.execute('CREATE TABLE title(id INTEGER,page INTEGER,parent INTEGER)');
        db.execute('INSERT INTO page VALUES(20,2,14),(10,NULL,3)');
        db.execute('INSERT INTO title VALUES(5,20,0)');
      }finally{db.dispose();}
      final result=await studioLoadBookMetadata(file);
      expect(result.pages.map((r)=>r['id']),[10,20]);
      expect(result.pages.first['part'],isNull);
      expect(result.headings.single['page'],20);
      expect(()=>result.pages.add({'id':30}),throwsUnsupportedError);
    }finally{await dir.delete(recursive:true);}
  });

  test('outline tracks heading pages without inventing paragraph-level alignment',(){
    final rows=studioOutlineEntries(
      [{'id':1,'page':11,'parent':0},{'id':2,'page':13,'parent':0},{'id':3,'page':13,'parent':0},{'id':4,'page':99,'parent':0}],
      [{'id':10},{'id':11},{'id':12},{'id':13},{'id':14}],{});
    expect(studioActiveOutlineIds(rows,0),isEmpty);
    expect(studioActiveOutlineIds(rows,2),{1});
    expect(studioActiveOutlineIds(rows,4),{2,3});
  });

  test('continuous images retain field provenance and do not imply body text',(){
    expect(studioHasPageImages(null),isFalse);
    expect(studioHasPageImages((body:[],foot:[])),isFalse);
    expect(studioHasPageImages((body:[],foot:[(source:'a.png',alt:'مخطوط')])),isTrue);
    expect(studioHasPageImages((body:[(source:'a.png',alt:'')],foot:[])),isTrue);
  });
  testWidgets('reader seek slider issues a single request when the drag ends',(tester)async{
    final requests=<int>[];
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:StudioReaderPositionSlider(index:0,total:100,enabled:true,onSeek:requests.add))));
    final slider=tester.widget<Slider>(find.byType(Slider));
    slider.onChanged!(20);await tester.pump();
    slider.onChanged!(30);await tester.pump();
    expect(requests,isEmpty);
    slider.onChangeEnd!(30);await tester.pump();
    expect(requests,[30]);
  });

  test('reader joins punctuation directly following a heading but preserves explicit breaks',(){
    final page=parseReaderPage('<span data-type="title">هل يصح أم لا</span>؟<p>الجواب</p>');
    expect(page.text,'هل يصح أم لا؟\nالجواب');
    expect(page.text.substring(page.headings.single.start,page.headings.single.end),'هل يصح أم لا؟');
    expect(parseReaderPage('<h2>عنوان</h2><p>؟</p>').text,'عنوان\n؟');
    expect(parseReaderPage('<h2>عنوان</h2><br>؟').text,'عنوان\n\n؟');
  });
  test('reader profile defaults to integrated mode and roundtrips explicit alternatives',(){
    final prefs=StudioPreferences.fromJson({'continuous':false,'outlineRail':false});
    expect(prefs.continuous,isFalse);expect(prefs.outlineRail,isFalse);
    expect(StudioPreferences.fromJson(prefs.toJson()).continuous,isFalse);
    expect(StudioPreferences.fromJson({}).continuous,isTrue);
    expect(studioPrintedPageLabel({'id':10,'page':14,'part':null}),'ص 14');
    expect(studioPrintedPageLabel({'id':10,'page':null}),'الموضع 10');
  });

  test('image evidence retains raw markup and distinguishes caption-only content',(){
    expect(studioImageEvidenceField('foot','<p>صورة اللوحة الأولى من المخطوط</p>'),contains('0 مرجع صورة'));
    expect(studioImageEvidenceField('body','<img src="images/a.png">'),contains('src: images/a.png'));
    expect(studioBoundedEvidence('abcdef',3),'abc…');
  });

  test('page parsing retains exact image references without adding them to citable text',(){
    final page=parseReaderPage('<p>النص</p><img src="images/a.png" alt="صورة المخطوط"><p>بعد</p>');
    expect(page.text,'النص\nبعد');expect(page.images.single.source,'images/a.png');
    expect(page.images.single.alt,'صورة المخطوط');
    expect(parseReaderPage('<img src="a.jpg">').text,isEmpty);
    expect(studioHasImageCaption('صور من النسخ الخطية\nصورة عنوان المخطوط'),isTrue);
    expect(studioHasImageCaption('هذا نص في الفقه'),isFalse);
  });
  test('local image references reject network traversal devices and non-raster files',(){
    expect(studioLocalImageSegments(r'images\page.png'),['images','page.png']);
    for(final path in ['https://example.com/a.png','//server/a.png','../a.png','%2e%2e/a.png','C:/a.png','a.png:stream','a.svg','/a.png','images//a.png','NUL.png']){
      expect(studioLocalImageSegments(path),isNull,reason:path);
    }
    expect(studioImageDataSource('data:image/png;base64,abc'),isTrue);
    expect(studioImageDataSource('data:image/svg+xml;base64,abc'),isFalse);
  });
  test('embedded and exact local raster image bytes are bounded and read locally',()async{
    final dir=await Directory.systemTemp.createTemp('studio-image-test');
    try{
      final bytes=base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aXioAAAAASUVORK5CYII=');
      final image=File('${dir.path}${Platform.pathSeparator}page.png');await image.writeAsBytes(bytes);
      expect(await studioReadImage((source:'page.png',alt:''),dir.path,dir.path),bytes);
      expect(await studioReadImage((source:'data:image/png;base64,${base64Encode(bytes)}',alt:''),dir.path,dir.path),bytes);
      await expectLater(studioReadImage((source:'missing.png',alt:''),dir.path,dir.path),throwsStateError);
      await expectLater(studioReadImage((source:'https://example.com/a.png',alt:''),dir.path,dir.path),throwsFormatException);
    }finally{await dir.delete(recursive:true);}
  });

  test('cursor page snapshots are immutable, bounded and expire by query version',(){
    var now=1000;
    final cache=StudioCursorCache(capacity:2,budget:8000,ttlMs:100,now:()=>now);
    final row=<String,String>{'id':'1-1','body':'نص','foot':'','matched_field':'body'};
    StudioCursorPage page(String version)=>(total:300,version:version,next:'1:ff',rows:[row]);
    expect(cache.put(0,page('1')),isTrue);
    row['body']='تعديل';
    expect(cache.get(0,'1',300)!.rows.single['body'],'نص');
    expect(()=>cache.get(0,'1',300)!.rows.single['body']='x',throwsUnsupportedError);
    expect(cache.put(1,page('1')),isTrue);
    expect(cache.put(2,page('1')),isTrue);
    expect(cache.length,2);expect(cache.get(0,'1',300),isNull);
    expect(cache.get(1,'2',300),isNull);
    now=1100;expect(cache.get(2,'1',300),isNull);
    expect(cache.put(0,page('1')),isTrue);cache.clear();expect(cache.length,0);
  });
  test('oversized cursor snapshots do not exceed budget',(){
    final cache=StudioCursorCache(budget:1024);
    final page=(total:1,version:'1',next:'1:ff',rows:[{'id':'1-1','body':List.filled(2000,'a').join(),'foot':'','matched_field':'body'}]);
    expect(cache.put(0,page),isFalse);expect(cache.weight,0);
    expect(studioCursorRange(1,100,250),'101–200 / 250');
    expect(studioCursorRange(2,50,250),'201–250 / 250');
    expect(studioCursorRange(0,0,0),'0 / 0');
  });
  test('Word footnotes preserve multiline quotes and citations with explicit breaks',(){
    final blocks=<Map<String,dynamic>>[{'kind':'quote','text':'سطر أول\r\nسطر ثان','citation':'كتاب\nصفحة & 2'},{'kind':'quote','text':'اقتباس','citation':'كتاب\nصفحة & 2'}];
    final zip=readStoredZip(manuscriptDocx({'name':'بحث'},blocks,footnotes:true));
    expect(zip['word/document.xml'],contains('<w:br/>'));
    expect(zip['word/document.xml'],contains('w:footnoteReference w:id="2"'));
    expect(zip['word/footnotes.xml'],contains('<w:br/>'));
    expect(zip['word/footnotes.xml'],contains('&amp;'));
    expect(zip['word/document.xml'],isNot(contains('[1] كتاب')));
  });

  test('draft recovery keeps incomplete editable text separate from saved draft',(){
    final db=sql.sqlite3.openInMemory();
    try{
      studioEnsureRecoveryTable(db);
      final saved=<Map<String,dynamic>>[{'kind':'text','text':'محفوظ'}];
      final draft=<Map<String,dynamic>>[{'kind':'heading','text':'','level':2},{'kind':'text','text':'تعديل'}];
      expect(validDraft(draft),isFalse);
      expect(studioValidRecoveryDraft(draft),isTrue);
      studioWriteDraftCheckpoint(db,'project',saved,draft);
      final copy=studioReadDraftCheckpoint(db,'project')!;
      expect(copy.base,jsonEncode(saved));expect(copy.draft,draft);
      expect(saved.single['text'],'محفوظ');
      expect(studioReadDraftCheckpoint(db,'other'),isNull);
      studioClearDraftCheckpoint(db,'project');expect(studioReadDraftCheckpoint(db,'project'),isNull);
    }finally{db.dispose();}
  });
  test('draft recovery rejects malformed quotes and invalid heading levels',(){
    expect(studioValidRecoveryDraft([{'kind':'quote','text':'نص','citation':''}]),isFalse);
    expect(studioValidRecoveryDraft([{'kind':'heading','text':'','level':4}]),isFalse);
    expect(studioValidRecoveryDraft([{'kind':'text','text':2}]),isFalse);
    expect(studioValidRecoveryDraft(null),isFalse);
  });
  test('draft checkpoint deletion is transactional with a failed save',(){
    final db=sql.sqlite3.openInMemory();
    try{
      studioEnsureRecoveryTable(db);
      final draft=<Map<String,dynamic>>[{'kind':'text','text':'تعديل'}];
      studioWriteDraftCheckpoint(db,'p',[],draft);
      db.execute('BEGIN');studioClearDraftCheckpoint(db,'p');db.execute('ROLLBACK');
      expect(studioReadDraftCheckpoint(db,'p')!.draft,draft);
    }finally{db.dispose();}
  });

  test('remembered library is retained but explicit path has priority',(){
    expect(studioStartupRoot('X','R','D',['E'],(p)=>p=='E'),'X');
    expect(studioStartupRoot(null,'R','D',['E'],(p)=>p=='E'),'R');
    expect(studioStartupRoot('  ',null,'D',['E'],(p)=>p=='E'),'E');
  });
  test('all shipped Java class assets decode with expected headers and sizes',(){
    for(final name in studioBridgeLengths.keys){
      final file=File('bridge/$name.class.gz.b64');
      expect(file.existsSync(),isTrue,reason:name);
      expect(studioDecodeBridge(name,file.readAsStringSync()).length,studioBridgeLengths[name]);
    }
  });
  test('cursor acceptance detects overlapping pages and changed results',(){
    StudioCursorPage page(String id,{String version='1',String body='text'})=>(total:200,version:version,next:'1:ff',rows:[{'id':id,'body':body,'foot':''}]);
    expect(studioCursorPagesDisjoint(page('1-1'),page('1-2')),isTrue);
    expect(studioCursorPagesDisjoint(page('1-1'),page('1-1')),isFalse);
    expect(studioCursorPagesDisjoint(page('1-1'),page('1-2',version:'2')),isFalse);
    expect(studioCursorPageSame(page('1-1'),page('1-1')),isTrue);
    expect(studioCursorPageSame(page('1-1'),page('1-1',body:'other')),isFalse);
  });

  test('narrator tree merges identical IDs in shared prefixes, not equal names',(){
    final rows=studioParseNarratorChains('a\t1\t1\tراوٍ\tموضوع\tمصدر أ\na\t2\t2\tآخر\tموضوع\tمصدر أ\nb\t1\t1\tراوٍ\tموضوع\tمصدر ب\nb\t2\t3\tآخر\tموضوع\tمصدر ب\nc\t1\t4\tراوٍ\tموضوع\tمصدر ج');
    final tree=studioNarratorTree(rows);
    expect(tree.keys,['1','4']);expect(tree['1']!.count,2);
    expect(tree['1']!.children.keys,['2','3']);
    expect(tree['1']!.children['2']!.ends.single.source,'مصدر أ');
    expect(()=>studioParseNarratorChains('a\t2\t1\tراوٍ\tموضوع\tمصدر'),throwsFormatException);
    expect(()=>studioParseNarratorChains('a\t1\t1\tراوٍ\tموضوع\tمصدر\na\t2\t1\tغيره\tموضوع\tمصدر'),throwsFormatException);
  });

  test('draft history supports undo redo and clears redo on new edits',(){
    final history=StudioDraftHistory(capacity:3,budget:100);
    history.record('a');history.record('b');
    expect(history.undo('c'),'b');expect(history.undo('b'),'a');
    expect(history.redo('a'),'b');history.record('b');
    expect(history.canRedo,isFalse);expect(history.weight,lessThanOrEqualTo(100));
  });
  test('draft templates contain only fresh editable headings',(){
    final a=studioTemplateDraft('بحث علمي'),b=studioTemplateDraft('بحث علمي');
    expect(validDraft(a),isTrue);expect(a.every((r)=>r['kind']=='heading'),isTrue);
    a.first['text']='تعديل';expect(b.first['text'],'المقدمة');
    expect(studioTemplateDraft('غير معروف'),isEmpty);
  });
  test('export cover escapes user details and creates a Word page break',(){
    final blocks=<Map<String,dynamic>>[{'kind':'text','text':'متن'}];
    final project=<String,dynamic>{'name':'بحث'};
    final html=manuscriptHtml(project,blocks,coverDetails:'باحث <اسم>');
    expect(html,contains('break-after:page'));expect(html,contains('&lt;اسم&gt;'));
    expect(manuscriptHtml(project,blocks,includeCover:true),contains('break-after:page'));
    expect(readStoredZip(manuscriptDocx(project,blocks,includeCover:true))['word/document.xml'],contains('w:type="page"'));
    final zip=readStoredZip(manuscriptDocx(project,blocks,coverDetails:'باحث <اسم>'));
    expect(zip['word/document.xml'],contains('w:type="page"'));
    expect(zip['word/document.xml'],contains('&lt;اسم&gt;'));
  });

  test('source links validate exact known IDs and preserve witnesses',(){
    final rows=studioParseSourceLinks('موضوع\t2\t3\tشاهد النص\tمرجع', {2});
    expect(rows.single.book,2);expect(rows.single.page,3);
    expect(studioWitnessMatches('هذا شَاهِد النص هنا',rows.single.witness),isTrue);
    expect(studioWitnessMatches('شاهد مختلف',rows.single.witness),isFalse);
    expect(()=>studioParseSourceLinks('موضوع\t4\t3\tشاهد النص\tمرجع',{2}),throwsFormatException);
    expect(()=>studioParseSourceLinks('موضوع\t2\t3\tشاهد النص\tمرجع\nموضوع\t2\t3\tشاهد النص\tمرجع',{2}),throwsFormatException);
  });
  test('imported lexicon keeps distinct forms and source attribution',(){
    final rows=studioParseLexicon('كتب\tكاتب\tمعجم أ\nكتب\tكاتب\tمعجم ب\nكتب\tمكتوب\tمعجم أ\nقرأ\tقارئ\tمعجم أ');
    expect(studioLexiconForms(rows,'كَتَبَ'),['كاتب','مكتوب']);
    expect(rows[1].source,'معجم ب');
    expect(studioLexiconForms(rows,'قرا'),isEmpty);
    expect(()=>studioParseLexicon('كتب\tكاتب\t'),throwsFormatException);
  });

  test('cursor protocol accepts a final window and rejects scope drift',(){
    final body=base64Encode(utf8.encode('متن'));
    final output='TOTAL\t101\n2-1\tbody\t$body\t\nCURSOR\t99\t120:3f800000\n';
    final page=studioDecodeCursorPage(output,field:'body',offset:100,expectedVersion:'99',books:{2});
    expect(page.total,101);expect(page.next,'120:3f800000');expect(page.rows.single['body'],'متن');
    expect(()=>studioDecodeCursorPage(output,field:'body',offset:100,expectedVersion:'98'),throwsFormatException);
    expect(()=>studioDecodeCursorPage(output,field:'body',offset:100,expectedVersion:'99',books:{3}),throwsFormatException);
  });
  test('cursor protocol refuses incomplete windows',(){
    expect(()=>studioDecodeCursorPage('TOTAL\t101\nCURSOR\t99\t\n',field:'body',offset:0,expectedVersion:''),throwsFormatException);
    expect(studioDecodeCursorPage('TOTAL\t0\nCURSOR\t99\t\n',field:'body',offset:0,expectedVersion:'').rows,isEmpty);
  });
  test('PDF envelope checks both signature and end marker',(){
    expect(studioPdfEnvelope(Uint8List.fromList(ascii.encode('%PDF-1.7\nsome bytes\n%%EOF\n'))),isTrue);
    expect(studioPdfEnvelope(Uint8List.fromList(ascii.encode('%PDF-1.7\nmissing end'))),isFalse);
  });
  test('automatic root never overrides explicit or ambiguous paths',(){
    expect(studioResolveLibraryRoot('X','D',['E'],(p)=>p=='E'),'X');
    expect(studioResolveLibraryRoot(null,'D',['E'],(p)=>p=='E'),'E');
    expect(studioResolveLibraryRoot(null,'D',['E','F'],(p)=>p!='D'),'D');
  });
  test('imported verse references preserve ambiguous textual matches and reject duplicates',(){
    final refs=studioParseVerseReferences('1|1|بِسْمِ اللَّهِ\n2|3|بسم الله\n');
    final rows=<ScienceRecord>[(id:'8',body:'بسم الله',extra:'',third:''),(id:'9',body:'نص مختلف',extra:'',third:'')];
    final matches=studioMatchVerseReferences(rows,refs);
    expect(matches['8'],['1:1','2:3']);expect(matches.containsKey('9'),isFalse);
    expect(()=>studioParseVerseReferences('1|1|أ\n1|1|ب'),throwsFormatException);
    expect(studioVerseKey('أ'),isNot(studioVerseKey('ا')));
  });

  test('reading benchmark samples bounded positions and reports median',(){
    expect(studioBenchmarkIndices(0,0),isEmpty);
    expect(studioBenchmarkIndices(3,2),[0,1,2]);
    expect(studioBenchmarkIndices(10,9),[5,6,7,8,9]);
    expect(studioBenchmarkIndices(10,4),[2,3,4,5,6]);
    expect(studioBenchmarkMedian([]),isNull);
    expect(studioBenchmarkMedian([6,2,4]),4);
    expect(studioBenchmarkMedian([7,1]),4);
  });
  test('proximity uses normalized whole words and shortest window',(){
    final words=studioProximityWords('عِلْمُ الحديث');
    expect(studioProximitySpan('علم في فضل الحديث علم الحديث',words),2);
    expect(studioProximitySpan('معلم الحديث',words),isNull);
  });
  test('proximity keeps body and foot separate and stable ties',(){
    final rows=<Map<String,String>>[
      {'id':'1-1','matched_field':'both','body':'علم','foot':'الحديث'},
      {'id':'1-2','body':'علم في فضل الحديث'},
      {'id':'1-3','body':'علم الحديث'},
      {'id':'1-4','body':'علم الحديث'},
    ];
    expect(studioRankProximity(rows,'علم الحديث').map((r)=>r['id']),['1-3','1-4','1-2','1-1']);
    expect(rows.first['id'],'1-1');
  });
  test('science presets select only exact real category names',(){
    final categories=<Map<String,Object?>>[{'category_id':1,'category_name':'التفسير'},{'category_id':2,'category_name':'علوم القرآن وأصول التفسير'},{'category_id':3,'category_name':'الغريب والمعاجم'}];
    expect(sciencePresetIds('quran','التفسير فقط',categories),{1});
    expect(sciencePresetIds('language','المعاجم والغريب',categories),{3});
    expect(sciencePresetIds('hadith','التخريج',categories),isEmpty);
  });
  test('optional Word footnotes contain escaped original citations and unique ids',(){
    final blocks=<Map<String,dynamic>>[{'kind':'quote','text':'نص أول','citation':'كتاب & مرجع'},{'kind':'quote','text':'نص ثان','citation':'كتاب & مرجع'}];
    final zip=readStoredZip(manuscriptDocx({'name':'بحث'},blocks,footnotes:true));
    expect(zip['word/document.xml'],contains('w:footnoteReference w:id="1"'));
    expect(zip['word/document.xml'],contains('w:footnoteReference w:id="2"'));
    expect(zip['word/footnotes.xml'],contains('كتاب &amp; مرجع'));
    expect(zip['word/_rels/document.xml.rels'],contains('Target="footnotes.xml"'));
    expect(zip['[Content_Types].xml'],contains('/word/footnotes.xml'));
    expect(readStoredZip(manuscriptDocx({'name':'بحث'},blocks)).containsKey('word/footnotes.xml'),isFalse);
  });
  test('search grouping keeps books separate and preserves order inside groups',(){
    final rows=<Map<String,String>>[{'id':'2-4'},{'id':'1-3'},{'id':'2-8'},{'id':'3-1'}];
    final books=<int,Map<String,Object?>>{1:{'book_name':'أ','main_author':9,'author_name':'مؤلف'},2:{'book_name':'ب','main_author':9,'author_name':'مؤلف'},3:{'book_name':'ج','main_author':10,'author_name':'مؤلف'}};
    final groups=studioGroupSearchHits(rows,books,'book');
    expect(groups.map((g)=>g.key),['book:2','book:1','book:3']);expect(groups.first.rows.map((r)=>r['id']),['2-4','2-8']);
    final authors=studioGroupSearchHits(rows,books,'author');
    expect(authors.length,2);expect(authors.first.key,'author:9');expect(authors.last.key,'author:10');expect(authors.first.rows.map((r)=>r['id']),['2-4','1-3','2-8']);
  });
  test('collapsing groups affects presentation but not selection or filtered results',(){
    final rows=<Map<String,String>>[{'id':'1-1'},{'id':'2-1'},{'id':'1-2'}];
    final groups=studioGroupSearchHits(rows,{},'book');
    final entries=studioSearchPresentation(rows,groups,{'book:1'});
    expect(entries.where((e)=>e.group!=null).length,2);
    expect(entries.map((e)=>e.row).whereType<Map<String,String>>().map((r)=>r['id']),['2-1']);
    expect(studioToggleHitSelection({'2-1'},groups.first.rows),{'1-1','1-2','2-1'});
    expect(studioToggleHitSelection({'1-1','1-2','2-1'},groups.first.rows),{'2-1'});
    expect(rows.length,3);
  });
  test('full search export separates only matched stored fields',(){
    final foot=<String,String>{'id':'1-2','body':'متن غير مطابق','foot':'حاشية','matched_field':'foot'};
    final text=studioSearchExportText(foot,titles:false,full:true);
    expect(text,contains('حاشية'));expect(text,isNot(contains('متن غير مطابق')));
    final both=studioSearchExportText({...foot,'matched_field':'both','body':''},titles:false,full:true);
    expect(both,contains('الحقل مفهرس لكن نصه المخزن غير متاح'));
    expect(studioSearchExportText(foot,titles:false,full:false,excerptOf:(s)=>'مقتطف'), 'مقتطف');
  });
  test('reading programs use manual completion only within known source snapshot',(){
    final raw=[{'id':'p','name':'قراءة','created':'2026-12-01T00:00:00','books':[1,2,2,99],'completed':[1,3,99]}];
    final p=studioParsePrograms(raw,{1,2,3}).single;
    expect(p.books,{1,2});expect(p.completed,{1});expect(p.progress,0.5);
    expect(p.withCompleted({1,2,3}).completed,{1,2});expect(p.completed,{1});
  });
  test('program import does not silently merge different completion states',(){
    final a=StudioReadingProgram(id:'p',name:'برنامج',created:'2026-12-01T00:00:00',books:{1,2},completed:{1});
    final b=a.withCompleted({2});
    final merged=studioMergePrograms([a],[b.toJson()],{1,2});
    expect(merged.length,2);expect(merged.first.completed,{1});expect(merged.last.completed,{2});
    expect(studioMergePrograms(merged,[b.toJson()],{1,2}).length,2);
  });
  test('activity reports retained distinct positions in seven local calendar days',(){
    final now=DateTime(2026,12,5,12);
    final trail=<Map<String,Object?>>[{'book':1,'page':1,'at':'2026-12-05T09:00:00'},{'book':1,'page':1,'at':'2026-12-04T09:00:00'},{'book':2,'page':1,'at':'2026-11-29T09:00:00'},{'book':3,'page':1,'at':'2026-11-28T09:00:00'},{'book':4,'page':1,'at':'2026-12-06T09:00:00'}];
    final days=studioRecentActivity(trail,now);
    expect(days.length,7);expect(days.first.positions,1);expect(days.last.positions,1);expect(days.fold<int>(0,(a,b)=>a+b.positions),2);
  });
  test('project scope excludes invalid and unknown book IDs',(){
    expect(studioProjectBooks([1,2,2,7,'3'],{1,2,3}),{1,2});
    expect(studioProjectBooks(null,{1}),isEmpty);
  });
  test('session validation preserves ordered exact positions and selects existing active book',(){
    final raw=[{'id':'s','name':'جلسة','note':'','active':99,'updated':'2026-12-01T00:00:00','tabs':[{'book':2,'page':77},{'book':1,'page':null},{'book':2,'page':9},{'book':99,'page':1},{'book':3,'page':0}]}];
    final out=studioParseSessions(raw,{1,2,3});
    expect(out.single.active,2);expect(out.single.tabs,[(book:2,page:77),(book:1,page:null)]);
    expect(studioParseSessions(out.map((s)=>s.toJson()).toList(),{1,2,3}).single.toJson(),out.single.toJson());
  });
  test('session capture gives exact tab positions precedence over global reading history',(){
    final targets=<int,int>{1:80,2:40},history=<int,int>{1:100,2:200,3:300};
    final captured=studioCaptureSessionTabs([2,1,3,2,9],{1,2,3},targets,history,active:1,requested:81,current:80);
    expect(captured,[(book:2,page:40),(book:1,page:81),(book:3,page:300)]);
    expect(targets[1],80);expect(history[2],200);
    expect(studioCaptureSessionTabs([3],{3},{},{3:-1}).single.page,isNull);
  });
  test('tab targets reject invalid or unrelated book references',(){
    expect(studioReadTabTargets({'1':44,'2':0,'3':9,'4':'8'}, {1,2,4}),{1:44});
  });
  test('session import preserves conflicts and repeated import is idempotent',(){
    final one=StudioReadingSession(id:'s',name:'جلسة',note:'',active:1,tabs:[(book:1,page:4)],updated:'2026-12-01T00:00:00');
    final two=StudioReadingSession(id:'s',name:'جلسة',note:'',active:1,tabs:[(book:1,page:8)],updated:'2026-12-02T00:00:00');
    final merged=studioMergeSessions([one],[two.toJson()],{1});
    expect(merged.length,2);expect(merged.first.tabs.single.page,4);expect(merged.last.tabs.single.page,8);
    expect(studioMergeSessions(merged,[two.toJson()],{1}).length,2);
  });
  test('session limits do not alter original snapshots',(){
    final ids=List.generate(70,(i)=>i+1);
    final rows=List.generate(45,(i)=>{'id':'s$i','name':'جلسة $i','note':'','active':1,'updated':'2026-12-01T00:00:00','tabs':ids.map((id)=>{'book':id,'page':id+100}).toList()});
    final result=studioParseSessions(rows,ids.toSet());
    expect(result.length,studioSessionLimit);expect(result.first.tabs.length,studioSessionTabLimit);
    expect((rows.first['tabs'] as List).length,70);
  });
  test('home section visibility preserves defaults and intentionally empty layouts',(){
    expect(studioHomeVisibility(null),studioHomeSections.keys.toSet());
    expect(studioHomeVisibility([]),isEmpty);
    expect(studioHomeVisibility(['reading','reading','bad',1]),{'reading'});
  });
  test('collections parse only valid known books and preserve stable IDs',(){
    final raw=[{'id':'a','name':' الحديث ','note':'','color':'green','books':[1,1,2,9,'2']},{'id':'a','name':'duplicate','note':'','color':'blue','books':[2]},{'id':'b','name':'bad','note':'','color':'invalid','books':[]}];
    final out=studioParseCollections(raw,{1,2});
    expect(out.length,1);expect(out.single.name,'الحديث');expect(out.single.books,{1,2});
    expect(()=>out.single.books.add(3),throwsUnsupportedError);
    expect(studioParseCollections(out.map((c)=>c.toJson()).toList(),{1,2}).single.toJson(),out.single.toJson());
  });
  test('collection import merges matching IDs and preserves conflicting groups',(){
    final old=StudioCollection(id:'a',name:'حديث',note:'محلي',color:'green',books:{1});
    final incoming=[{'id':'a','name':'حديث','note':'مستورد','color':'blue','books':[2]}];
    final merged=studioMergeCollections([old],incoming,{1,2});
    expect(merged.single.books,{1,2});expect(merged.single.note,'محلي');expect(old.books,{1});
    final conflicting=studioMergeCollections(merged,[{'id':'a','name':'فقه','note':'','color':'gold','books':[2]}],{1,2});
    expect(conflicting.length,2);expect(conflicting.map((c)=>c.id).toSet().length,2);
    final repeated=studioMergeCollections(conflicting,[{'id':'a','name':'فقه','note':'','color':'gold','books':[1]}],{1,2});
    expect(repeated.length,2);expect(repeated.last.books,{1,2});
  });
  test('collection parsing bounds number of groups and books',(){
    final ids=List.generate(600,(i)=>i+1);
    final rows=List.generate(100,(i)=>{'id':'c$i','name':'مجموعة $i','note':'','color':'green','books':ids});
    final result=studioParseCollections(rows,ids.toSet());
    expect(result.length,studioCollectionLimit);expect(result.first.books.length,studioCollectionBookLimit);
  });
  test('menu shape presets survive preference round trips',(){
    final p=StudioPreferences.fromJson({'menuAppearance':{'family':'Studio Almarai','shape':'rounded','scale':1.1}});
    expect(p.menuAppearance.family,'Studio Almarai');expect(p.menuAppearance.radius,18);expect(p.menuAppearance.navRadius,22);
    expect(StudioPreferences.fromJson(p.toJson()).menuAppearance.shape,'rounded');
    expect(StudioMenuAppearance.fromJson({'shape':'unknown'}).shape,'soft');
    expect(StudioMenuAppearance.fromJson({'shape':'sharp'}).radius,4);
  });
  test('visible category selection preserves hidden selected IDs',(){
    const shown=<StudioCategory>[(id:2,label:'الفقه',count:4),(id:3,label:'التفسير',count:5)];
    final original=<int>{1,2};
    expect(studioToggleVisibleCategories(original,shown),{1,2,3});
    expect(studioToggleVisibleCategories({1,2,3},shown),{1});
    expect(studioToggleVisibleCategories(original,[]),original);
    expect(original,{1,2});
  });
  test('book metadata copy preserves exact ID and does not invent page citation',(){
    expect(studioBookMetadataText({'book_id':30100,'book_name':'كتاب','author_name':'مؤلف'},'الحديث'),'الكتاب: كتاب\nالمؤلف: مؤلف\nالقسم: الحديث\nمعرف الكتاب: 30100');
    expect(studioBookMetadataText({'book_id':1,'book_name':'كتاب'},'غير مصنف'),isNot(contains('المؤلف:')));
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  test('bundled fonts and license assets are available offline',()async{
    for(final name in ['Tajawal-Regular.ttf','Tajawal-Bold.ttf','IBMPlexSansArabic-Regular.ttf','IBMPlexSansArabic-SemiBold.ttf','Cairo-Variable.ttf','Almarai-Regular.ttf','Almarai-Bold.ttf']){
      final bytes=await rootBundle.load('assets/fonts/$name');
      expect(bytes.lengthInBytes,greaterThan(10000));expect(bytes.getUint32(0),0x00010000);
    }
    for(final name in ['tajawal','ibmplexsansarabic','cairo','almarai']){expect(await rootBundle.loadString('assets/fonts/$name-OFL.txt'),contains('SIL OPEN FONT LICENSE'));}
  });
  test('menu font preferences are independent and validated',(){
    final p=StudioPreferences.fromJson({'menuAppearance':{'family':'Studio IBM Plex Arabic','scale':1.15},'readerAppearance':{'theme':'night'}});
    expect(p.menuAppearance.family,'Studio IBM Plex Arabic');expect(p.menuAppearance.scale,1.15);expect(p.readerAppearance.theme,'night');
    expect(StudioPreferences.fromJson(p.toJson()).menuAppearance.toJson(),p.menuAppearance.toJson());
    expect(StudioMenuAppearance.fromJson({'family':'bad','scale':10}).family,'Studio Tajawal');
    expect(StudioMenuAppearance.fromJson({'family':'bad','scale':10}).scale,1.2);
    expect(StudioMenuAppearance.fromJson(null).scale,1);
  });
  test('page marks retain exact page identity and existing marks win on import',(){
    final rows=[{'book':1,'page':4,'label':'أصل','note':'ملاحظة','color':'green','at':'2026-12-01T00:00:00'},{'book':1,'page':4,'label':'مكرر','note':'','color':'gold','at':'2026-12-02T00:00:00'},{'book':2,'page':4,'label':'آخر','note':'','color':'gold','at':'2026-12-01T00:00:00'},{'book':9,'page':4,'label':'مفقود','note':'','color':'green','at':'2026-12-01T00:00:00'}];
    final marks=studioPageMarks(rows,{1,2});
    expect(marks.length,2);expect(marks.first['label'],'أصل');expect(marks.last['book'],2);
  });
  test('invalid page marks do not turn into valid references',(){
    expect(studioPageMarks([{'book':1,'page':0,'label':'أ','note':'','color':'green','at':'2026-12-01T00:00:00'}],{1}),isEmpty);
    expect(studioPageMarks([{'book':1,'page':4,'label':'أ','note':'','color':'bad','at':'bad'}],{1}),isEmpty);
  });
  test('reader appearance defaults and round trip preserve validated preferences',(){
    final a=StudioReaderAppearance.fromJson({'theme':'sepia','margin':90,'justified':true});
    expect(a.theme,'sepia');expect(a.margin,64);expect(a.align,TextAlign.justify);
    final p=StudioPreferences.fromJson({'readerAppearance':a.toJson()});
    expect(p.readerAppearance.toJson(),a.toJson());
    expect(StudioPreferences.fromJson(p.toJson()).readerAppearance.toJson(),a.toJson());
    final bad=StudioReaderAppearance.fromJson({'theme':'unknown','margin':double.nan,'justified':1});
    expect(bad.theme,'follow');expect(bad.margin,36);expect(bad.justified,isFalse);
  });
  test('reading themes have legible body contrast independent of app theme',(){
    final fallback=(paper:Colors.white,ink:Colors.black,muted:Colors.black,line:Colors.black,heading:Colors.black);
    expect(studioReadingColors('follow',fallback),fallback);
    for(final theme in studioReaderThemes){
      final colors=studioReadingColors(theme,fallback);
      final a=colors.paper.computeLuminance(),b=colors.ink.computeLuminance();
      final ratio=((a>b?a:b)+0.05)/((a<b?a:b)+0.05);
      expect(ratio,greaterThanOrEqualTo(7),reason:theme);
    }
  });
  test('ordinal jump validates Arabic Persian and Latin digits without guessing',(){
    expect(studioOrdinalIndex(' ١٢ ',20),11);
    expect(studioOrdinalIndex('۱۲',20),11);
    expect(studioOrdinalIndex('20',20),19);
    for(final invalid in ['0','-1','21','1.5','ص 12','','0x10','+12']){expect(studioOrdinalIndex(invalid,20),isNull);}
    expect(studioOrdinalIndex('1',0),isNull);
  });
  test('reader margins are responsive without altering requested setting',(){
    expect(studioReaderMargin(36,800,false),36);
    expect(studioReaderMargin(36,800,true),36);
    expect(studioReaderMargin(64,800,true),40);
    expect(studioReaderMargin(36,120,false),10);
    expect(studioReaderMargin(36,60,true),0);
  });
  test('search cache key retains exact field scope exclusions and limit',(){
    String key({Set<int>? books,String field='body',String term='العلم',String exclude='',int limit=100,bool titles=false})=>studioSearchCacheKey(term:term,mode:'phrase',field:field,titles:titles,exclude:exclude,books:books,limit:limit);
    expect(key(books:{2,1}),key(books:{1,2}));
    expect(key(),isNot(key(books:{})));
    expect(key(),isNot(key(field:'foot')));
    expect(key(),isNot(key(term:'العِلْم')));
    expect(key(),isNot(key(exclude:'عمل')));
    expect(key(),isNot(key(limit:200)));
    expect(key(),isNot(key(titles:true)));
  });
  test('search cache retains immutable complete snapshots and expires by age',(){
    var now=1000;
    final cache=StudioSearchCache(now:()=>now,ttlMs:20);
    final row=<String,String>{'id':'1-4','body':'نص','foot':''};
    final data=<String,dynamic>{'count':1,'rows':[row]};
    expect(cache.put('a',data,100,books:{1}),isTrue);
    row['body']='تغيير';
    final hit=cache.get('a')!;
    final rows=(hit['rows'] as List).cast<Map<String,String>>();
    expect(rows.single['body'],'نص');
    expect(()=>rows.single['body']='تعديل',throwsUnsupportedError);
    now+=20;expect(cache.get('a'),isNull);expect(cache.length,0);
    expect(cache.hits,1);expect(cache.misses,1);
    expect(cache.put('a',data,100),isTrue);cache.remove('a');expect(cache.get('a'),isNull);
  });
  test('search cache rejects partial duplicates wrong scopes and alias results',(){
    final cache=StudioSearchCache();
    final row=<String,String>{'id':'1-4','body':'نص','foot':''};
    expect(cache.put('partial',{'count':2,'rows':[row]},100),isFalse);
    expect(cache.put('dup',{'count':2,'rows':[row,row]},100),isFalse);
    expect(cache.put('scope',{'count':1,'rows':[row]},100,books:{2}),isFalse);
    expect(cache.put('alias',{'count':1,'rows':[row],'alias_search':true},100),isFalse);
    expect(cache.put('empty',{'count':0,'rows':<Map<String,String>>[]},100),isTrue);
    cache.clear();expect(cache.length,0);expect(cache.weight,0);
  });
  test('search cache refuses oversized snapshots without truncation',(){
    final cache=StudioSearchCache(budget:500);
    expect(cache.put('large',{'count':1,'rows':[<String,String>{'id':'1-1','body':List.filled(600,'ن').join(),'foot':''}]},100),isFalse);
    expect(cache.get('large'),isNull);
  });
  test('full profile snapshot preserves all tables and refuses overwrite',()async{
    final dir=await Directory.systemTemp.createTemp('shamela_profile_test');
    final db=sql.sqlite3.openInMemory();
    try{
      db.execute('CREATE TABLE preferences (id INTEGER PRIMARY KEY, data TEXT NOT NULL)');
      db.execute('CREATE TABLE scan_anchor (text_id INTEGER, pdf_page INTEGER)');
      db.execute("INSERT INTO preferences VALUES (1,'saved')");
      db.execute('INSERT INTO scan_anchor VALUES (42,9)');
      final file=File('${dir.path}${Platform.pathSeparator}snapshot.db');
      expect(await studioCreateProfileSnapshot(db,file.path),greaterThan(0));
      final copy=sql.sqlite3.open(file.path,mode:sql.OpenMode.readOnly);
      try{expect(copy.select('SELECT data FROM preferences').single['data'],'saved');expect(copy.select('SELECT pdf_page FROM scan_anchor').single['pdf_page'],9);}finally{copy.dispose();}
      final before=await file.readAsBytes();
      await expectLater(studioCreateProfileSnapshot(db,file.path),throwsA(isA<FileSystemException>()));
      expect(await file.readAsBytes(),before);
    }finally{db.dispose();await dir.delete(recursive:true);}
  });
  test('history merge is chronological, deduplicated and ignores unknown books',(){
    final old=<Map<String,Object?>>[{'book':1,'page':2,'reference':'قديم','at':'2026-11-01T12:00:00'}];
    final incoming=[{'book':1,'page':2,'reference':'أحدث','at':'2026-12-01T12:00:00'},{'book':1,'page':3,'reference':'آخر','at':'2026-11-15T12:00:00'},{'book':99,'page':3,'reference':'غير موجود','at':'2026-12-02T12:00:00'}];
    final result=studioMergeReadingHistory(old,incoming,{1});
    expect(result.map((r)=>r['reference']),['أحدث','آخر']);
    expect(old.single['reference'],'قديم');
    expect(studioMergeReadingHistory(old,null,{1}),old);
  });
  test('closed live reader rejects warm and does not spawn process',()async{
    final reader=StudioLiveReader('not-a-real-executable',[]);
    reader.close();
    await expectLater(reader.warm(),throwsStateError);
    await expectLater(reader.read('1-1'),throwsStateError);
  });
  test('manual scan anchors require exact text identity and valid PDF bounds',(){
    final anchors=<StudioScanAnchor>[(textId:42,pdfPage:9),(textId:50,pdfPage:11)];
    expect(studioScanTarget(anchors,42,15),9);
    expect(studioScanTarget(anchors,43,15),isNull);
    expect(studioScanTarget(anchors,50,10),isNull);
    expect(studioScanTarget([...anchors,(textId:42,pdfPage:10)],42,15),isNull);
  });
  test('reverse scan navigation rejects ambiguous or missing text positions',(){
    final rows=<Map<String,Object?>>[{'id':42},{'id':50}];
    final anchors=<StudioScanAnchor>[(textId:42,pdfPage:9),(textId:50,pdfPage:11)];
    expect(studioScanTextTarget(anchors,11,rows),1);
    expect(studioScanTextTarget(anchors,10,rows),isNull);
    expect(studioScanTextTarget([...anchors,(textId:50,pdfPage:9)],9,rows),isNull);
    expect(studioScanTextTarget([(textId:99,pdfPage:2)],2,rows),isNull);
  });
  test('scan identity changes after file size changes',()async{
    final dir=await Directory.systemTemp.createTemp('shamela_scan_test');
    try{
      final f=File('${dir.path}${Platform.pathSeparator}example.pdf');
      await f.writeAsString('%PDF-1.7');
      final first=await studioScanIdentity(f.path);
      expect(first,await studioScanIdentity(f.path));
      await f.writeAsString('%PDF-1.7 changed');
      expect(await studioScanIdentity(f.path),isNot(first));
    }finally{await dir.delete(recursive:true);}
  });
  test('search cancellation is idempotent and rejects later work',(){
    final token=StudioSearchCancellation();
    expect(token.cancelled,isFalse);token.check();token.cancel();token.cancel();
    expect(token.cancelled,isTrue);expect(token.check,throwsA(isA<StudioSearchCancelled>()));
    token.release();expect(token.cancelled,isTrue);
  });
  test('tab cycling wraps and handles missing current tab',(){
    expect(studioAdjacentTab([1,2,3],3,1),1);expect(studioAdjacentTab([1,2,3],1,-1),3);
    expect(studioAdjacentTab([1,2],null,1),1);expect(studioAdjacentTab([],1,1),isNull);
  });
  test('outline preserves exact page links and collapsed descendants',(){
    final pages=<Map<String,Object?>>[{'id':7},{'id':11},{'id':12}];
    final rows=<Map<String,Object?>>[{'id':1,'page':7},{'id':2,'parent':1,'page':11},{'id':3,'parent':2,'page':12},{'id':4,'page':99}];
    final all=studioOutlineEntries(rows,pages,{1:'باب',2:'فصل',3:'مطلب'});
    expect(all.map((r)=>r.index),[0,1,2,null]);
    expect(all[2].depth,2);expect(studioVisibleOutline(all,{1},'').map((r)=>r.id),[1,4]);
    expect(studioVisibleOutline(all,{1},'مطلب').single.id,3);
    expect(studioAdjacentHeading(all,1,-1),0);expect(studioAdjacentHeading(all,1,1),2);
  });
  test('outline tolerates cyclic parent records and missing pages',(){
    final all=studioOutlineEntries([{'id':1,'parent':2,'page':4},{'id':2,'parent':1,'page':8}],[{'id':4}],{});
    expect(all.first.depth,0);expect(all.last.index,isNull);
    expect(studioVisibleOutline(all,{},'').length,2);
    expect(studioAdjacentHeading(all,0,1),isNull);
  });
  test('search preview fields never substitute body for foot or the reverse',(){
    final row={'matched_field':'foot','body':'غير مطابق','foot':'<p>حاشية</p>'};
    expect(studioSearchStoredParts(row).single.field,'foot');expect(studioSearchStoredParts(row).single.text,'حاشية');
    final both=studioSearchStoredParts({...row,'matched_field':'both','body':''});
    expect(both.map((p)=>p.field),['body','foot']);expect(both.first.text,isEmpty);
  });
  test('weighted cache evicts least recently used and handles oversized entries',(){
    final cache=StudioMemoryCache<String,String>(3,maxWeight:5,weigh:(v)=>v.length);
    cache.put('a','aa');cache.put('b','bb');expect(cache.get('a'),'aa');
    cache.put('c','cc');expect(cache.containsKey('b'),isFalse);expect(cache.weight,4);
    cache.put('a','oversized');expect(cache.containsKey('a'),isFalse);expect(cache.oversized,1);expect(cache.weight,2);
    cache.put('c','x');expect(cache.weight,1);cache.clear();expect(cache.weight,0);
  });
  test('history validation preserves exact IDs and bounds duplicates',(){
    final raw=[{'book':1,'page':7,'reference':'مرجع','at':'2026-12-01T12:00:00'},{'book':1,'page':7,'reference':'قديم','at':'2026-11-01T12:00:00'},{'book':2,'page':7,'reference':'آخر','at':'bad'},{'book':3,'page':1,'reference':'غير موجود','at':'2026-12-01T12:00:00'}];
    final result=studioReadingHistory(raw,knownBooks:{1,2});
    expect(result.length,1);expect(result.single['reference'],'مرجع');
    expect(studioReadingHistory(null,knownBooks:{1}),isEmpty);
  });
  test('collapsed or invalid reader selection never reuses previous text',(){
    expect(studioSelectedText('نص كامل',const TextSelection(baseOffset:0,extentOffset:2)),'نص');
    expect(studioSelectedText('نص كامل',const TextSelection.collapsed(offset:2)),isEmpty);
    expect(studioSelectedText('نص',const TextSelection(baseOffset:-1,extentOffset:3)),isEmpty);
    expect(studioSelectedText('نص',const TextSelection(baseOffset:0,extentOffset:99)),isEmpty);
  });
  test('page search matches retain original Arabic form and context',(){
    const text='قبل 😀 العِلْمُ ثم العلم';
    final matches=studioPageMatches(text,'العلم');
    expect(matches.length,2);
    expect(matches.first.hit,'العِلْمُ');
    expect(matches.last.hit,'العلم');
    expect(text.substring(matches.first.start,matches.first.end),matches.first.hit);
    expect(studioPageMatches(text,'العلم',limit:1).length,1);
  });
  test('gallery preferences round trip and reject unsupported choices',(){
    final p=StudioPreferences.fromJson({'browseLayout':'list','browseInspector':true,'galleryDensity':'compact','catalogMatch':'words','catalogOrder':3,'pinnedCategories':[4,4,7,-1,'9']});
    expect(p.browseLayout,'list');expect(p.browseInspector,isTrue);expect(p.galleryDensity,'compact');expect(p.catalogMatch,'words');expect(p.catalogOrder,3);expect(p.pinnedCategories,[4,7]);
    expect(StudioPreferences.fromJson(p.toJson()).toJson(),p.toJson());
    final bad=StudioPreferences.fromJson({'browseLayout':'bad','catalogOrder':12,'galleryDensity':'bad','catalogMatch':'bad'});
    expect(bad.browseLayout,'gallery');expect(bad.catalogOrder,0);expect(bad.galleryDensity,'comfortable');expect(bad.catalogMatch,'phrase');
  });
  test('gallery compact sizing is bounded',(){
    expect(studioGalleryColumns(320,compact:true),2);
    expect(studioGalleryColumns(1000,compact:true),6);
    expect(studioGalleryColumns(4000,compact:true),8);
  });
  test('catalog cache preserves filters and invalidates local and favorite state',(){
    final index=StudioCatalogIndex();
    final rows=<Map<String,Object?>>[{'book_id':1,'book_name':'كتاب العلم','author_name':'أحمد','book_category':3},{'book_id':2,'book_name':'العلم والعمل','author_name':'محمد','book_category':4}];
    final fav=<int>{1},local=<int>{1};
    List<Map<String,Object?>> run({String q='',String match='phrase',Set<int> cats=const {},bool favorite=false,bool localOnly=false,int revision=0,int order=0,List<int> recent=const []})=>index.filter(rows,query:q,match:match,category:null,categories:cats,order:order,favoritesOnly:favorite,favorites:fav,localOnly:localOnly,localRevision:revision,recent:recent,inCategory:(b,id)=>id==null||b['book_category']==id,isLocal:(b)=>local.contains(b['book_id']));
    expect(run(q:'العلم احمد',match:'words').map((b)=>b['book_id']),[1]);
    expect(identical(run(q:'العلم احمد',match:'words'),run(q:'العلم احمد',match:'words')),isTrue);
    expect(run(q:'#٢').single['book_id'],2);
    expect(run(cats:{4}).single['book_id'],2);
    expect(run(favorite:true).single['book_id'],1);fav..clear()..add(2);expect(run(favorite:true).single['book_id'],2);
    expect(run(localOnly:true).single['book_id'],1);local..clear()..add(2);expect(run(localOnly:true,revision:1).single['book_id'],2);
    expect(run(order:3,recent:[2]).map((b)=>b['book_id']),[2,1]);
    expect(index.hits,greaterThan(0));expect(index.indexed,2);
  });
  test('catalog index rebuilds on source identity change and category labels remain exact',(){
    final index=StudioCatalogIndex();
    List<Map<String,Object?>> run(List<Map<String,Object?>> rows)=>index.filter(rows,query:'',match:'phrase',category:null,categories:{},order:0,favoritesOnly:false,favorites:{},localOnly:false,localRevision:0,recent:[],inCategory:(b,id)=>true,isLocal:(b)=>true);
    expect(run([{'book_id':1}]).single['book_id'],1);
    expect(run([{'book_id':2}]).single['book_id'],2);
    final cats=<Map<String,Object?>>[{'category_id':3,'category_name':'التفسير'}];
    expect(index.categoryLabel(cats,3),'التفسير');expect(index.categoryLabel(cats,99),'غير مصنف');
    expect(index.categoryLabel([{'category_id':3,'category_name':'قسم'}],3),'قسم');
  });
  test('atlas filter preserves all official category IDs and searches group names',(){
    final options=<StudioCategory>[(id:3,label:'التفسير',count:30),(id:4,label:'علوم القرآن',count:20),(id:999,label:'قسم جديد',count:5)];
    final groups=studioAtlasGroups(options,'');
    expect(groups.values.expand((x)=>x).map((x)=>x.id).toSet(),{3,4,999});
    expect(studioAtlasGroups(options,'القران وعلومه').values.expand((x)=>x).map((x)=>x.id),[3,4]);
    expect(studioAtlasGroups(options,'قسم جديد').values.expand((x)=>x).single.id,999);
  });
  test('atlas category membership never substitutes an unknown ID',(){
    final options=<StudioCategory>[(id:6,label:'الحديث',count:2),(id:1000,label:'الحديث المعاصر',count:1)];
    expect(studioAtlasGroups(options,'غير موجود'),isEmpty);
    expect(studioAtlasGroups(options,'الحديث').values.expand((x)=>x).map((x)=>x.id).toSet(),{6,1000});
  });
  test('gallery columns are bounded and responsive',(){
    expect(studioGalleryColumns(100),1);
    expect(studioGalleryColumns(420),2);
    expect(studioGalleryColumns(1000),4);
    expect(studioGalleryColumns(4000),6);
  });
  test('catalog preview resolves exact ID or first displayed record',(){
    final rows=<Map<String,Object?>>[{'book_id':4},{'book_id':9}];
    expect(studioGallerySelection(rows,9),same(rows[1]));
    expect(studioGallerySelection(rows,12),same(rows[0]));
    expect(studioGallerySelection([],9),isNull);
  });
  test('manuscript heading levels are backward compatible and validated',(){
    expect(validDraft([{'kind':'heading','text':'فصل'}]),isTrue);
    expect(validDraft([{'kind':'heading','text':'مبحث','level':2}]),isTrue);
    expect(validDraft([{'kind':'heading','text':'خطأ','level':4}]),isFalse);
    expect(validDraft([{'kind':'heading','text':'خطأ','level':'2'}]),isFalse);
    expect(manuscriptHeadingLevel({'kind':'heading'}),1);
  });
  test('outline hierarchy numbers restart under each chapter',(){
    final blocks=<Map<String,dynamic>>[{'kind':'heading','text':'أ'},{'kind':'heading','text':'ب','level':2},{'kind':'heading','text':'ج','level':3},{'kind':'text','text':'نص'},{'kind':'heading','text':'د','level':2},{'kind':'heading','text':'هـ'}];
    final sections=manuscriptOutline(blocks);
    expect(sections.map((s)=>s.number),['1','1.1','1.1.1','1.2','2']);
    expect(sections.map((s)=>s.index),[0,1,2,4,5]);
    expect(manuscriptOutline([{'kind':'heading','text':'مطلب','level':3}]).single.number,'0.0.1');
  });
  test('manuscript stats and reference navigation do not change snapshots',(){
    final blocks=<Map<String,dynamic>>[{'kind':'heading','text':'باب العلم'},{'kind':'quote','text':'نص واحد','citation':'مرجع'},{'kind':'text','text':'كلام الباحث'},{'kind':'quote','text':'نص آخر','citation':'مرجع'}];
    final s=manuscriptStats(blocks);
    expect(s.words,8);expect(s.headings,1);expect(s.paragraphs,1);expect(s.quotes,2);expect(s.references,1);
    expect(manuscriptReferencePositions(blocks,'مرجع'),[1,3]);
  });
  test('hierarchical exports contain navigation styles and optional outline',(){
    final p=<String,dynamic>{'name':'بحث'};
    final blocks=<Map<String,dynamic>>[{'kind':'heading','text':'فصل'},{'kind':'heading','text':'مبحث & مثال','level':2}];
    final html=manuscriptHtml(p,blocks,includeOutline:true,numberHeadings:true);
    expect(html,contains('href="#section-1"'));expect(html,contains('<h3 id="section-1">1.1  مبحث &amp; مثال</h3>'));
    final parts=readStoredZip(manuscriptDocx(p,blocks,includeOutline:true,numberHeadings:true));
    expect(parts['word/document.xml'],contains('w:pStyle w:val="Heading2"'));
    expect(parts['word/document.xml'],contains('w:anchor="section_2"'));
    expect(parts['word/document.xml'],contains('w:name="section_2"'));
    expect(parts['word/styles.xml'],contains('w:outlineLvl w:val="2"'));
    expect(parts['word/_rels/document.xml.rels'],contains('Target="styles.xml"'));
    expect(manuscriptPlain(p,blocks,includeOutline:true,numberHeadings:true),contains('1.1  مبحث & مثال'));
  });
  test('comparison detects inserted words without altering original offsets',(){
    final d=studioCompareText('العلم نور','العلم النافع نور');
    expect(d.matched,2);expect(d.first,isEmpty);
    expect(d.second.map((r)=>'العلم النافع نور'.substring(r.start,r.end)),['النافع']);
  });
  test('comparison strict and relaxed Arabic forms remain distinct options',(){
    expect(studioCompareText('العِلْمُ','العلم').matched,0);
    expect(studioCompareText('العِلْمُ','العلم',relaxed:true).matched,1);
    expect(studioCompareText('ﻻ','لا',relaxed:true).matched,1);
    expect(studioCompareText('علم  نافع','علم\nنافع').matched,2);
  });
  test('comparison bounded allocation and empty inputs',(){
    final d=studioCompareText('أ ب ج','أ',maxWords:2);
    expect(d.limited,isTrue);expect(d.firstWords,3);expect(d.first,isEmpty);
    final empty=studioCompareText('','نص');
    expect(empty.matched,0);expect(empty.second.single.end,'نص'.length);
  });
  test('comparison spans reconstruct original text including supplementary characters',(){
    const a='نص 😀 آخر',b='نص مختلف آخر';
    final d=studioCompareText(a,b);
    expect(d.first.map((r)=>a.substring(r.start,r.end)),['😀']);
    expect(studioDifferenceSpan(a,d.first,const TextStyle(),Colors.amber).toPlainText(),a);
  });
  test('research inbox includes unassigned and orphan memberships without changing data',(){
    final projects=<Map<String,dynamic>>[{'id':'a'}];
    final quotes=<Map<String,dynamic>>[{'projects':[]},{'projects':['gone']},{'projects':['gone','a']},{'projects':null}];
    expect(studioResearchInbox(quotes,projects),[quotes[0],quotes[1],quotes[3]]);
    expect(quotes[1]['projects'],['gone']);
  });
  test('research project usage matches exact text citation and known page identity',(){
    final q=<String,dynamic>{'book':1,'pageId':2,'text':'النص','citation':'مرجع'};
    final draft=<Map<String,dynamic>>[{'kind':'quote',...q}];
    expect(studioResearchQuoteUsed(q,draft),isTrue);
    expect(studioResearchQuoteUsed({...q,'pageId':3},draft),isFalse);
    expect(studioResearchQuoteUsed({...q,'text':'نص آخر'},draft),isFalse);
    expect(studioResearchQuoteUsed(q,[{'kind':'text',...q}]),isFalse);
    expect(studioResearchQuoteUsed(q,[{'kind':'quote','text':'النص','citation':'مرجع'}]),isTrue);
  });
  test('research sources group by book ID and retain unresolved items',(){
    final q=<Map<String,dynamic>>[{'book':1,'pageId':2},{'book':1,'pageId':2},{'book':2,'pageId':2},{'book':'unknown'}];
    final groups=studioResearchSources(q);
    expect(groups[1]!.length,2);expect(groups[2]!.length,1);expect(groups[null]!.length,1);
    expect(studioResearchPageCount(groups[1]!),1);
  });
  test('project metrics distinguish collected quotes and used snapshots',(){
    final project=<String,dynamic>{'id':'a','draft':[{'kind':'quote','text':'أ','citation':'م','book':1,'pageId':2},{'kind':'heading','text':'عنوان'}]};
    final saved=<Map<String,dynamic>>[{'projects':['a'],'book':1,'pageId':2,'text':'أ','citation':'م'},{'projects':['a'],'book':1,'pageId':3,'text':'ب','citation':'م'},{'projects':['b']}];
    final info=studioResearchProjectInfo(project,saved);
    expect(info.items.length,2);expect(info.used,1);expect(info.blocks,2);expect(info.references,1);expect(info.valid,isTrue);
    expect(studioResearchProjectInfo({...project,'draft':'bad'},saved).valid,isFalse);
  });
  test('search recipes preserve exact scope and deduplicate unordered IDs',(){
    final recipe=StudioSearchRecipe(term:'العلم',mode:'all',field:'both',titles:false,exclude:'الجهل',books:{9,2},linked:true);
    final restored=StudioSearchRecipe.parse(recipe.toJson())!;
    expect(restored.books,{2,9});expect(restored.exclude,'الجهل');expect(restored.linked,isTrue);expect(restored.field,'both');
    expect(studioMergeRecipes([recipe],[{...recipe.toJson(),'books':[2,9]}]).length,1);
    expect(StudioSearchRecipe.parse({...recipe.toJson(),'books':[]}),isNull);
    expect(StudioSearchRecipe.parse({...recipe.toJson(),'books':['2']}),isNull);
  });
  test('invalid recipes cannot silently widen scope',(){
    final raw={'term':'نص','mode':'phrase','field':'body','titles':false,'exclude':'','linked':false};
    expect(StudioSearchRecipe.parse(raw),isNull);
    expect(StudioSearchRecipe.parse({...raw,'books':null})!.books,isNull);
    expect(StudioSearchRecipe.parse({...raw,'books':[1],'mode':'invalid'}),isNull);
    expect(StudioSearchRecipe.parse({...raw,'books':[1],'titles':true,'field':'foot'}),isNull);
  });
  test('saved recipe merge retains current entries and caps storage',(){
    final raw=[for(var i=0;i<35;i++){'term':'نص $i','mode':'phrase','field':'body','titles':false,'exclude':'','linked':false,'books':null}];
    final merged=studioMergeRecipes([],raw);
    expect(merged.length,30);
    expect(studioMergeRecipes(merged,[raw.last]).first.identity,merged.first.identity);
  });
  test('field facets and selection export preserve visible result order',(){
    final rows=<Map<String,String>>[{'id':'1-1'},{'id':'1-2','matched_field':'foot'},{'id':'2-1','matched_field':'both'}];
    expect(studioFilterSearchFields(rows,'body').map((r)=>r['id']),['1-1']);
    expect(studioFilterSearchFields(rows,'both').map((r)=>r['id']),['2-1']);
    expect(studioSelectedSearchRows(studioFilterSearchFields(rows,'foot'),{'1-1','1-2'}).map((r)=>r['id']),['1-2']);
    expect(studioSelectedSearchRows(rows,{'2-1','1-1'}).map((r)=>r['id']),['1-1','2-1']);
  });
  test('continuous reading windows preserve exact requested ordinal and bounded batches',(){
    final window=StudioReadingWindow(total:100,start:7);
    expect(window.start,7);expect(window.end,25);
    expect(window.batch(0),[7,8,9]);expect(window.batch(15),[22,23,24]);expect(window.batch(18),isEmpty);
    expect(window.previous,0);expect(window.next,25);
  });
  test('continuous reading windows handle beginning and final partial range',(){
    final first=StudioReadingWindow(total:2,start:-5);
    expect(first.start,0);expect(first.batch(0),[0,1]);expect(first.previous,isNull);expect(first.next,isNull);
    final last=StudioReadingWindow(total:20,start:99);
    expect(last.start,19);expect(last.batch(0),[19]);expect(last.next,isNull);
  });
  test('printed jump preserves duplicate page numbers and Arabic digits',(){
    final rows=<Map<String,Object?>>[{'id':9,'part':1,'page':5},{'id':10,'part':2,'page':5},{'id':11,'part':2,'page':6}];
    expect(studioPrintedPositions(rows,'','٥'),[0,1]);
    expect(studioPrintedPositions(rows,'۲','٥'),[1]);
    expect(studioPrintedPositions(rows,'',''),isEmpty);
  });
  test('visible reading anchor ignores unavailable pages',(){
    final rows=[(index:4,top:0.0,bottom:100.0,readable:true),(index:5,top:100.0,bottom:200.0,readable:false),(index:6,top:200.0,bottom:300.0,readable:true)];
    expect(studioVisibleReadingPosition(rows,250),6);
    expect(studioVisibleReadingPosition(rows,150),4);
    expect(studioVisibleReadingPosition([],100),isNull);
  });
  test('reader queue prioritizes foreground without interrupting active reads',()async{
    final queue=StudioReadQueue<String,String>(),gate=Completer<String>(),started=Completer<void>();
    final order=<String>[];
    final active=queue.run('active',()async{order.add('active');started.complete();return gate.future;},background:true);
    await started.future;
    final background=queue.run('background',()async{order.add('background');return 'b';},background:true);
    final foreground=queue.run('foreground',()async{order.add('foreground');return 'f';});
    expect(queue.foregroundWaiting,1);
    gate.complete('a');
    expect(await active,'a');expect(await foreground,'f');expect(await background,'b');
    expect(order,['active','foreground','background']);
    expect(queue.length,0);
  });
  test('foreground promotes identical queued prefetch even when its generation expired',()async{
    final queue=StudioReadQueue<String,String>(),gate=Completer<String>(),started=Completer<void>();
    final active=queue.run('active',()async{started.complete();return gate.future;});
    await started.future;
    var calls=0;
    final speculative=queue.run('page',()async{calls++;return 'exact';},background:true,stillWanted:()=>false);
    final direct=queue.run('page',()async{calls++;return 'unexpected';});
    expect(identical(speculative,direct),isTrue);
    expect(queue.promoted,1);
    gate.complete('done');await active;
    expect(await direct,'exact');expect(calls,1);expect(queue.discarded,0);
  });
  test('stale queued prefetch is discarded and exact failures allow retry',()async{
    final queue=StudioReadQueue<String,String>();
    var calls=0;
    final stale=queue.run('old',()async{calls++;return 'old';},background:true,stillWanted:()=>false);
    final discarded=expectLater(stale,throwsA(isA<StudioPrefetchCancelled>()));
    final failure=queue.run('page',()=>Future<String>.error(StateError('failed')));
    await expectLater(failure,throwsStateError);await discarded;
    expect(calls,0);expect(queue.discarded,1);
    expect(await queue.run('page',()async=>'retry'),'retry');
  });
  test('closing queue releases waiting jobs without starting them',()async{
    final queue=StudioReadQueue<String,String>();
    var calls=0;
    final waiting=queue.run('queued',()async{calls++;return 'value';});
    final rejected=expectLater(waiting,throwsA(isA<StudioPrefetchCancelled>()));
    queue.close();await rejected;
    expect(calls,0);expect(queue.length,0);
    await expectLater(queue.run('new',()async=>'no'),throwsStateError);
  });
  test('bounded LRU retains empty values and promotes recent reads',(){
    final cache=StudioMemoryCache<String,String>(2);
    cache.put('a','');cache.put('b','body');
    expect(cache.get('a'),'');
    cache.put('c','foot');
    expect(cache.get('b'),isNull);
    expect(cache.get('a'),'');
    cache.put('a','new');
    expect(cache.length,2);
    expect(cache.get('a'),'new');
    cache.clear();expect(cache.length,0);
  });
  test('pending read exposes existing future without starting another load',()async{
    final pending=StudioPending<String,String>(),gate=Completer<String>();
    final original=pending.run('1-2',()=>gate.future);
    expect(identical(pending.existing('1-2'),original),isTrue);
    expect(pending.existing('1-3'),isNull);
    gate.complete('exact');
    expect(await original,'exact');
    expect(pending.existing('1-2'),isNull);
  });
  test('field search protocol preserves foot text and never relabels it body',(){
    final foot=base64Encode(utf8.encode('حاشية'));
    final body=base64Encode(utf8.encode('متن'));
    final row=studioDecodeFieldHit('1-2\tfoot\t\t$foot','foot');
    expect(row['body'],'');
    expect(row['foot'],'حاشية');
    expect(studioSearchHitText(row),'حاشية');
    expect(studioSearchFieldLabel(row['matched_field']!),'الحواشي (foot)');
    final both=studioDecodeFieldHit('1-2\tboth\t$body\t$foot','both');
    expect(studioSearchHitText(both),'المتن:\nمتن\n\nالحواشي (foot):\nحاشية');
    expect(()=>studioDecodeFieldHit('1-2\tbody\t$body\t','foot'),throwsFormatException);
    expect(()=>studioDecodeFieldHit('1-2\tfoot\t$body\t$foot','both'),throwsFormatException);
    final mapped=studioMapAliasHits([row],{'1-2':['23700-1']}).single;
    expect(mapped['matched_field'],'foot');
    expect(mapped['foot'],'حاشية');
    expect(mapped['source_id'],'1-2');
  });

  test('multi-book linked scopes merge shared exact sources and enforce position budget',(){
    final scope=StudioLinkedScope();
    scope.add({'1564-1':['23700-1'],'1564-2':['23700-2']});
    scope.add({'1564-1':['1564-1'],'950-1':['21514-1']},skippedPositions:1);
    expect(scope.positions,4);
    expect(scope.skipped,1);
    expect(scope.bySource.length,3);
    expect(scope.bySource['1564-1'],['23700-1','1564-1']);
    final rows=studioMapAliasHits([{'id':'1564-1','body':'نص'}],scope.bySource);
    expect(rows.map((r)=>r['id']),['23700-1','1564-1']);
    expect(()=>scope.add({'950-2':['21514-2']},maxPositions:5),throwsFormatException);
    expect(scope.positions,4);
  });
  test('ordinary local books can participate in a linked multi-book scope',(){
    final dir=Directory.systemTemp.createTempSync('shamela-scope-test-');
    try{
      final db=sql.sqlite3.open('${dir.path}/1.db');
      try{db.execute('CREATE TABLE page(id INTEGER PRIMARY KEY)');db.execute('INSERT INTO page VALUES (1),(2)');}finally{db.dispose();}
      final resolver=StudioAliasResolver((id)=>'${dir.path}/$id.db');
      expect(resolver.searchScope(1),isNull);
      expect(resolver.searchScope(1,includeDirect:true)?.bySource,{'1-1':['1-1'],'1-2':['1-2']});
      expect(resolver.searchScope(2,includeDirect:true),isNull);
    }finally{dir.deleteSync(recursive:true);}
  });

  test('linked search maps exact source hits to selected book positions only',(){
    final hits=<Map<String,String>>[{'id':'1564-1','body':'نص'}];
    final scope=<String,List<String>>{'1564-1':['23700-1','23700-2'],'1564-2':['23700-3']};
    final rows=studioMapAliasHits(hits,scope);
    expect(rows.map((r)=>r['id']),['23700-1','23700-2']);
    expect(rows.every((r)=>r['source_id']=='1564-1'),isTrue);
    expect(()=>studioMapAliasHits([{'id':'1564-999'}],scope),throwsFormatException);
    expect(()=>studioMapAliasHits([...hits,...hits],scope),throwsFormatException);
  });

  test('alias permits only explicit terminal index candidate without page row',(){
    final dir=Directory.systemTemp.createTempSync('shamela-alias-test-');
    try{
      String path(int id)=>'${dir.path}/$id.db';
      final a=sql.sqlite3.open(path(21514));
      try{
        a.execute('CREATE TABLE page(id INTEGER PRIMARY KEY)');
        a.execute('INSERT INTO page VALUES (672),(673),(674),(675)');
        a.execute('CREATE TABLE alias(this_id INTEGER,book_id INTEGER,page_id INTEGER)');
        a.execute('INSERT INTO alias VALUES (672,950,169),(673,950,170),(674,950,171),(675,950,172)');
      }finally{a.dispose();}
      final b=sql.sqlite3.open(path(950));
      try{
        b.execute('CREATE TABLE page(id INTEGER PRIMARY KEY)');
        b.execute('INSERT INTO page VALUES (171)');
        b.execute('CREATE TABLE alias(this_id INTEGER,book_id INTEGER,page_id INTEGER)');
        b.execute('INSERT INTO alias VALUES (172,950,171)');
      }finally{b.dispose();}
      final resolver=StudioAliasResolver(path);
      final candidates=<String>[],trace=<String>[];
      expect(resolver.resolve('21514-672',trace:trace,indexOnlyTargets:candidates),'950-169');
      expect(trace,['21514-672','950-169']);
      expect(candidates,['950-169']);
      candidates.clear();
      expect(resolver.resolve('21514-674',indexOnlyTargets:candidates),'950-171');
      expect(candidates,isEmpty);
      expect(()=>resolver.resolve('950-169'),throwsA(isA<StudioAliasException>()));
      expect(()=>resolver.resolve('21514-675'),throwsA(isA<StudioAliasException>()));
      expect(()=>resolver.resolve('21514-999'),throwsA(isA<StudioAliasException>()));
    }finally{dir.deleteSync(recursive:true);}
  });

  test('alias failures retain complete traces beyond the sample limit',(){
    final result=AuditBookResult(21514,'كتاب',36);
    for(var i=0;i<12;i++){result.sample('example');}
    final trace=<String>[];
    try{
      studioResolveAlias('21514-1',(key)=>key=='21514-1'?'950-1':throw const StudioAliasException('missing destination'),trace:trace);
      fail('Expected an alias failure');
    }on StudioAliasException catch(ex){
      result.recordAliasFailure('21514-1',trace,ex);
    }
    trace.clear();
    expect(result.aliasErrors,1);
    expect(result.errors,1);
    expect(result.samples.length,12);
    expect(result.aliasFailures.single['trace'],['21514-1','950-1']);
    expect((result.toJson()['alias_failures'] as List).length,1);
  });

  test('alias chain follows exact stored mappings and rejects cycles and malformed keys',(){
    final links={'23700-1':'1564-1','1564-1':'628-2'};
    expect(studioResolveAlias('23700-1',(key)=>links[key]),'628-2');
    expect(studioResolveAlias('83-39',(key)=>links[key]),'83-39');
    expect(()=>studioResolveAlias('1-1',(_)=>'1-1'),throwsA(isA<StudioAliasException>()));
    expect(()=>studioResolveAlias('1-1',(_)=>'0-3'),throwsA(isA<StudioAliasException>()));
    expect(studioPageKey('23700-1').book,23700);
  });

  test('exact-page absence and duplicates are distinct from missing body',(){
    expect(studioExactPageProblem(const StudioExactPageCountException('23700-1',0).toString()),'missing');
    expect(studioExactPageProblem(const StudioExactPageCountException('23700-1',2).toString()),'duplicate');
    expect(studioExactPageProblem('java.io.IOException: Expected one exact document for 23700-1, got 0'),'missing');
    expect(studioExactPageProblem('SHAMELA_NO_BODY 23700-1'),'');
    expect(studioExactPageProblem('timeout'),'');
  });
  test('audit index coverage does not label structural success as complete index coverage',(){
    final r=AuditBookResult(615,'كتاب',18)..pages=2..status='ok';
    expect(r.indexCoverage,'not_checked');
    r.recordCountFailure(const StudioExactPageCountException('615-1',0));
    expect(r.indexCoverage,'incomplete_check');
    r.accept('615-2','','حاشية');
    expect(r.indexCoverage,'partial_documents');
    final absent=AuditBookResult(284,'كتاب',36)..pages=1..status='ok';
    absent.recordCountFailure(const StudioExactPageCountException('284-1',0));
    expect(absent.indexCoverage,'no_documents');
    final empty=AuditBookResult(83,'كتاب',30)..pages=1..status='ok';
    empty.accept('83-39','','');
    expect(empty.indexCoverage,'all_ids_found');
    expect(empty.flagged,isTrue);
  });

  test('audit scopes accept distinct positive IDs and reject malformed IDs',(){
    expect(auditScopeIds('83، 1144, 284 83'),{83,1144,284});
    expect(auditScopeIds(''),isNull);
    expect(()=>auditScopeIds('0,2'),throwsFormatException);
    expect(()=>auditScopeIds('83-1'),throwsFormatException);
  });
  test('live reader distinguishes missing or duplicate exact IDs from other errors',(){
    String reply(int count)=>'83-1\tERR\t${base64Encode(utf8.encode('java.io.IOException: Expected one exact document, got $count'))}';
    expect(()=>studioDecodeLivePage(reply(0),'83-1'),throwsA(isA<StudioExactPageCountException>().having((e)=>e.count,'count',0)));
    expect(()=>studioDecodeLivePage(reply(2),'83-1'),throwsA(isA<StudioExactPageCountException>().having((e)=>e.count,'count',2)));
    expect(()=>studioDecodeLivePage(reply(0),'83-2'),throwsFormatException);
    final r=AuditBookResult(83,'كتاب',30);
    r.status='ok';
    r.accept('83-2','','');
    r.recordCountFailure(const StudioExactPageCountException('83-1',0));
    r.recordCountFailure(const StudioExactPageCountException('83-3',2));
    expect(r.attempted,3);
    expect(r.emptyIds,['83-2']);
    expect(r.missingIds,['83-1']);
    expect(r.duplicateIds,['83-3']);
    expect(r.flagged,isTrue);
  });

  test('integrity distinguishes body, foot-only and empty raw fields',(){
    expect(auditPageKind('متن','حاشية'),'body');
    expect(auditPageKind(' ','حاشية'),'foot_only');
    expect(auditPageKind('','  '),'empty');
  });
  test('integrity records private-use and replacement pages without modifying text',(){
    final r=AuditBookResult(30100,'كتاب',3);
    r.status='ok';
    r.accept('30100-1','','نص\uE001');
    r.accept('30100-2','نص\uFFFD','');
    expect(r.checked,2);
    expect(r.footOnly,1);
    expect(r.privateUse,1);
    expect(r.replacement,1);
    expect(r.flagged,isTrue);
  });

  test('live page protocol preserves UTF-8 and validates exact page identity',(){
    final body=base64Encode(utf8.encode('نص عربي')),foot=base64Encode(utf8.encode('حاشية'));
    final line='30100-3\tOK\t$body\t$foot';
    expect(studioDecodeLivePage(line,'30100-3').body,'نص عربي');
    expect(studioDecodeLivePage(line,'30100-3').foot,'حاشية');
    expect(()=>studioDecodeLivePage(line,'30100-4'),throwsFormatException);
    expect(studioDecodeLivePage('1-1\tOK\t\t','1-1').body,'');
  });
  test('Arabic reading preview folds letter shapes but preserves unknown and sacred ligatures',(){
    const original='\uFE8D\uFEDF\uFEF2 \uFEFB \uFB8E \uE001 \uFDFA \uFFFD \u202E';
    expect(studioArabicReadingPreview(original),'الي لا ک \uE001 \uFDFA \uFFFD \u202E');
    expect(studioArabicReadingPreview('نَصٌّ عربي'),'نَصٌّ عربي');
    expect(studioArabicReadingPreview(studioArabicReadingPreview(original)),studioArabicReadingPreview(original));
  });
  test('Arabic highlighting maps shaped text to exact original UTF-16 offsets',(){
    const source='😀 \uFEFB ثم \uFE8D\uFEDF\uFEF2';
    final ranges=studioArabicHighlightRanges(source,'لا الي');
    expect(ranges.map((r)=>source.substring(r.start,r.end)).toList(),['\uFEFB','\uFE8D\uFEDF\uFEF2']);
    expect(ranges.first.start,3);
    expect(studioArabicHighlightRanges('نَصٌّ','نص').single.end,'نَصٌّ'.length);
    expect(studioArabicHighlightRanges('نص \uE001','كتاب'),isEmpty);
  });
  test('symbol inspection preserves original text and detects private-use characters',(){
    expect(studioSymbolReport('نص\uE001\uE001'),contains('U+E001 × 2'));
    expect(studioSafeEnd('a😀b',2),1);
    expect(studioSafeEnd('a😀b',3),3);
  });

  test('reader full-width preference persists independently of paper measure',(){
    expect(StudioPreferences.fromJson(null).readerFillWidth,isFalse);
    final prefs=StudioPreferences.fromJson({'readerFillWidth':true,'readerMeasure':780});
    expect(prefs.readerFillWidth,isTrue);
    expect(prefs.readerMeasure,780);
    expect(StudioPreferences.fromJson(prefs.toJson()).readerFillWidth,isTrue);
    expect(StudioPreferences.fromJson({'readerFillWidth':'true'}).readerFillWidth,isFalse);
  });

  test('alternate stored foot text requires one exact matching document',(){
    final result=<String,dynamic>{'count':1,'rows':[{'id':'30100-1','body':'','foot':'<p>نص متاح</p>'}]};
    expect(studioExactStoredFoot(result,'30100-1'),'نص متاح');
    expect(()=>studioExactStoredFoot(result,'30100-2'),throwsFormatException);
    expect(()=>studioExactStoredFoot({...result,'count':2},'30100-1'),throwsFormatException);
    expect(()=>studioExactStoredFoot({...result,'rows':[]},'30100-1'),throwsFormatException);
    expect(studioExactStoredFoot({'count':1,'rows':[{'id':'30100-1','foot':''}]},'30100-1'),'');
  });

  test('missing page body is distinguished from other engine errors',(){
    expect(studioMissingBody('java.io.IOException: Missing body'),isTrue);
    expect(studioMissingBody('SHAMELA_NO_BODY 30100-1 body=missing foot=0'),isTrue);
    expect(studioMissingBody('Expected one exact document, got 0'),isFalse);
    expect(studioMissingBody('Java vector incubator warning'),isFalse);
  });

  test('runtime library root falls back to the compiled path',(){
    expect(studioLibraryRoot(null,'D:/shamela'),'D:/shamela');
    expect(studioLibraryRoot('  ','D:/shamela'),'D:/shamela');
    expect(studioLibraryRoot(' E:/books ','D:/shamela'),'E:/books');
  });
  test('identical pending page loads share one request and failures are retriable',()async{
    final pending=StudioPending<String,String>();
    final gate=Completer<String>();var calls=0;
    Future<String> load(){calls++;return gate.future;}
    final a=pending.run('1-2',load),b=pending.run('1-2',load);
    expect(identical(a,b),isTrue);expect(calls,1);expect(pending.length,1);
    gate.complete('text');expect(await a,'text');expect(await b,'text');expect(pending.length,0);
    await expectLater(pending.run('1-3',()=>Future<String>.error(StateError('failed'))),throwsStateError);
    expect(pending.length,0);
    expect(await pending.run('1-3',()=>Future.value('retry')),'retry');
  });
  test('loaded search facets count records and preserve rank or sort by source',(){
    final books=<int,Map<String,Object?>>{1:{'book_name':'ألف','author_name':'زيد','book_category':3},2:{'book_name':'باء','author_name':'أحمد','book_category':6}};
    final rows=<Map<String,String>>[{'id':'1-12'},{'id':'2-1'},{'id':'1-2'}];
    expect(studioResultBookCounts(rows),{1:2,2:1});
    expect(studioSearchRows(rows,books).map((r)=>r['id']),['1-12','2-1','1-2']);
    expect(studioSearchRows(rows,books,category:3,sort:'book').map((r)=>r['id']),['1-2','1-12']);
    expect(studioSearchRows(rows,books,book:2,query:'احمد').map((r)=>r['id']),['2-1']);
    expect(studioSearchRows(rows,books,book:2,category:3),isEmpty);
  });

  test('studio preferences round trip and validate old or malformed data',(){
    final defaults=StudioPreferences.fromJson(null);
    expect(defaults.palette,'heritage');
    expect(defaults.restoreSession,isFalse);
    final prefs=StudioPreferences.fromJson({'palette':'research','dense':true,'motion':false,'restoreSession':true,'tabs':[12,12,-1,14,'15'],'catalogWidth':999,'readerMeasure':1});
    expect(prefs.tabs,[12,14]);
    expect(prefs.catalogWidth,680);
    expect(prefs.readerMeasure,600);
    expect(prefs.motion,isFalse);
    expect(StudioPreferences.fromJson(prefs.toJson()).toJson(),prefs.toJson());
    expect(StudioPreferences.fromJson({'palette':'invalid','readerMeasure':double.nan}).readerMeasure,780);
    expect(StudioPreferences.fromJson({'palette':'invalid'}).palette,'heritage');
  });

  test('author directory groups exact IDs even for identical names',(){
    final books=<Map<String,Object?>>[
      {'book_id':1,'main_author':12,'author_name':'محمد'},
      {'book_id':2,'main_author':13,'author_name':'محمد'},
      {'book_id':3,'main_author':12,'author_name':'محمد'},
      {'book_id':4,'main_author':0,'author_name':''},
    ];
    final groups=studioAuthorGroups(books);
    expect(groups.keys.toSet(),{12,13});
    expect(groups[12]!.map((b)=>b['book_id']),[1,3]);
    expect(groups[13]!.length,1);
  });
  test('saved quote filters by normalized text and exact project ID',(){
    final item=<String,dynamic>{'title':'الإخلاص','text':'نص','note':'ملاحظة','projects':['p1']};
    expect(studioSavedMatch(item,'الاخلاص','p1'),isTrue);
    expect(studioSavedMatch(item,'ملاحظة',''),isTrue);
    expect(studioSavedMatch(item,'الاخلاص','p2'),isFalse);
    expect(studioSavedMatch(item,'غير موجود',''),isFalse);
  });

  test('visual shelf filters combine categories, lectures and original covers',(){
    final books=<Map<String,Object?>>[
      {'book_id':1,'book_name':'التفسير','author_name':'أحمد','book_category':3,'book_type':1},
      {'book_id':2,'book_name':'دروس التفسير','author_name':'أحمد','book_category':10,'book_type':6},
      {'book_id':3,'book_name':'الحديث','author_name':'محمد','book_category':6,'book_type':1},
    ];
    final rows=studioShelfRows(books,query:'التفسير',sort:'match',categories:{3,-6},hasPdf:{1,2},hasCover:{1,2},favorites:{2},onlyPdf:true,onlyCover:true);
    expect(rows.map((b)=>b['book_id']),[1,2]);
    final favoritesOnly=studioShelfRows(books,query:'',sort:'author',categories:{3,-6},hasPdf:{1,2},hasCover:{1,2},favorites:{2},onlyFavorites:true);
    expect(favoritesOnly.map((b)=>b['book_id']),[2]);
    expect(books.map((b)=>b['book_id']),[1,2,3]);
  });

  test('studio reorder preserves all entries and moves in both directions',(){
    final items=[1,2,3,4];
    studioReorder(items,0,2);
    expect(items,[2,3,1,4]);
    studioReorder(items,3,0);
    expect(items,[4,2,3,1]);
    studioReorder(items,0,3);
    expect(items,[2,3,1,4]);
    studioReorder(items,1,1);
    studioReorder(items,-1,2);
    studioReorder(items,0,4);
    expect(items,[2,3,1,4]);
    final singleton=[7];
    studioReorder(singleton,0,0);
    expect(singleton,[7]);
  });

  testWidgets('category popover filters and applies selected IDs',(tester)async{
    Set<int>? applied;
    await tester.binding.setSurfaceSize(const Size(1024,720));
    addTearDown(()=>tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home:Directionality(textDirection:TextDirection.rtl,child:Scaffold(body:Center(child:StudioCategoryMenu(
      label:'الأقسام',options:const [(id:3,label:'التفسير',count:274),(id:6,label:'كتب السنة',count:1245)],
      initial:const {3},onApply:(v)=>applied=v,
    ))))));
    await tester.tap(find.text('الأقسام'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('studio-category-filter')),findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('studio-category-filter')),'السنة');
    await tester.pumpAndSettle();
    expect(find.text('التفسير'),findsNothing);
    await tester.tap(find.byKey(const ValueKey('studio-category-6')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('studio-category-apply')));
    await tester.pumpAndSettle();
    expect(applied,{3,6});
    expect(find.byKey(const ValueKey('studio-category-filter')),findsNothing);
    expect(tester.takeException(),isNull);
  });

  testWidgets('category bulk action toggles visible IDs only',(tester)async{
    Set<int>? applied;
    await tester.binding.setSurfaceSize(const Size(1024,720));
    addTearDown(()=>tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home:Directionality(textDirection:TextDirection.rtl,child:Scaffold(body:Center(child:StudioCategoryMenu(
      label:'الأقسام',options:const [(id:1,label:'التفسير',count:4),(id:2,label:'الفقه',count:5),(id:3,label:'أصول الفقه',count:6)],
      initial:const {1},onApply:(v)=>applied=v,
    ))))));
    await tester.tap(find.text('الأقسام'));await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('studio-category-filter')),'الفقه');await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('studio-category-visible')));await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('studio-category-visible')));await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('studio-category-apply')));await tester.pumpAndSettle();
    expect(applied,{1});expect(tester.takeException(),isNull);
  });
  testWidgets('category popover single selection and cancel',(tester)async{
    Set<int>? applied;
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:Center(child:StudioCategoryMenu(
      label:'الأقسام',options:const [(id:3,label:'التفسير',count:274),(id:6,label:'كتب السنة',count:1245)],
      initial:const {3},single:true,onApply:(v)=>applied=v,
    )))));
    await tester.tap(find.text('الأقسام'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('studio-category-6')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('إلغاء'));
    await tester.pumpAndSettle();
    expect(applied,isNull);
    await tester.tap(find.text('الأقسام'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('studio-category-6')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('studio-category-apply')));
    await tester.pumpAndSettle();
    expect(applied,{6});
    expect(tester.takeException(),isNull);
  });

  test('studio category grouping preserves each catalog category once',(){
    final groups=groupStudioCategories([
      (id:3,label:'التفسير',count:274),
      (id:6,label:'كتب السنة',count:1245),
      (id:40,label:'علوم أخرى',count:12),
      (id:99,label:'قسم جديد',count:8),
    ]);
    expect(groups['القرآن وعلومه']!.first.id,3);
    expect(groups['الحديث والسنة']!.first.id,6);
    expect(groups['بقية العلوم']!.map((o)=>o.id),[40,99]);
    expect(groups.values.expand((v)=>v).length,4);
    expect(studioNumber(8598),'8,598');
  });

  test('verse index preserves stored strings and sorts numeric IDs',(){
    String e(String v)=>base64Encode(utf8.encode(v));
    final rows=decodeScienceRows('10\t${e('نص')}\t${e('نَصٌّ')}\t${e('رسم')}\n2\t${e('آية')}\t${e('آيَةٌ')}\t${e('رسم آخر')}\nTOTAL\t2\n','aya');
    expect(rows.rows.map((r)=>r.id),['2','10']);
    expect(verseDisplay(rows.rows.first,'majma'),'آيَةٌ');
    expect(rows.total,2);
  });
  test('isnad duplicate record identifiers are not collapsed',(){
    final e=base64Encode(utf8.encode('سند'));
    final data=decodeScienceRows('711-11\t$e\tMQ==\t\n711-11\t$e\tMg==\t\nTOTAL\t2\n','esnad');
    expect(data.rows.length,2);
    expect(data.rows.map((r)=>r.extra),['1','2']);
    expect(()=>decodeScienceRows('TOTAL\t-1\n','esnad'),throwsFormatException);
  });

  test('explicit source headings preserve exact text and offsets',(){
    final p=parseReaderPage('  <span data-type="title" id="toc-1">بابُ العلم</span><p>النَّص الأصلي &amp; الشرح</p> ');
    expect(p.text,'بابُ العلم\nالنَّص الأصلي & الشرح');
    expect(p.headings.length,1);
    expect(p.text.substring(p.headings.first.start,p.headings.first.end),'بابُ العلم');
    expect(readableText('<p>نص</p><p>آخر</p>'),'نص\nآخر');
  });
  test('nested heading ranges merge without duplicating text',(){
    final p=parseReaderPage('<h2><span data-type="title">عنوان</span></h2><p>نص</p>');
    expect(p.text,'عنوان\nنص');
    expect(p.headings.length,1);
    expect(p.text.substring(p.headings.first.start,p.headings.first.end).trim(),'عنوان');
  });
  test('ordinary paragraphs are not inferred to be headings',(){
    final p=parseReaderPage('<p>باب العلم</p><script>ignored</script><p>حديث</p>');
    expect(p.text,'باب العلم\nحديث');
    expect(p.headings,isEmpty);
  });

  test('science scope uses current category names and deduplicates IDs',(){
    final categories=<Map<String,Object?>>[
      {'category_id':93,'category_name':'التفسير'},
      {'category_id':94,'category_name':'علوم القرآن وأصول التفسير'},
      {'category_id':95,'category_name':'كتب السنة'},
    ];
    final ids=scienceCategoryIds('quran',categories);
    expect(ids,{93,94});
    expect(scienceCategoryIds('hadith',categories),{95});
    expect(scienceCategoryIds('unknown',categories),isEmpty);
    expect(scienceBookIds([
      {'book_id':1,'book_category':93},
      {'book_id':1,'book_category':94},
      {'book_id':2,'book_category':95},
      {'book_id':3,'book_category':94},
    ],ids),{1,3});
  });
  test('selected text retains original letters and diacritics',(){
    expect(selectionSearchText('  الكَلِمَةُ\n\tالطَّيِّبَةُ  '),'الكَلِمَةُ الطَّيِّبَةُ');
  });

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
