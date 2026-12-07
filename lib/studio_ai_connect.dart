part of 'main.dart';

// Official Sign in with ChatGPT (local personal app preview).
// No consumer-site automation, API key fallback, or developer billing.
const _studioPlanScope='chatgpt.tokens.use.direct';
const _studioAuth='https://auth.openai.com';
const _studioResource='https://api.openai.com/v1';
const _studioStorage=FlutterSecureStorage();
String studioConnectRandom([int bytes=32])=>base64Url.encode(List<int>.generate(bytes,(_)=>studioMath.Random.secure().nextInt(256))).replaceAll('=','');
String studioConnectChallenge(String verifier)=>base64Url.encode(studioCrypto.sha256.convert(utf8.encode(verifier)).bytes).replaceAll('=','');
String studioConnectUuid(){
 final random=studioMath.Random.secure(),b=List<int>.generate(16,(_)=>random.nextInt(256));
 b[6]=(b[6]&15)|64;b[8]=(b[8]&63)|128;
 final h=b.map((x)=>x.toRadixString(16).padLeft(2,'0')).join();
 return 'urn:uuid:${h.substring(0,8)}-${h.substring(8,12)}-${h.substring(12,16)}-${h.substring(16,20)}-${h.substring(20)}';
}
Future<void> studioConnectOpen(Uri uri)async{
 if(!Platform.isWindows)throw StateError('التفويض متاح على Windows في هذا الإصدار');
 if(uri.scheme!='https'||(!['auth.openai.com','chatgpt.com'].contains(uri.host)&&!studioFreeProviders.values.any((p)=>p.keys==uri.toString()))||uri.userInfo.isNotEmpty)throw const FormatException('وجهة غير معتمدة');
 // Argument list, no shell interpretation; authorization URL never logged.
 final result=await Process.run('rundll32.exe',['url.dll,FileProtocolHandler',uri.toString()]).timeout(const Duration(seconds:15));
 if(result.exitCode!=0)throw StateError('تعذر فتح المتصفح');
}
Map<String,dynamic> _studioConnectJson(String s){
 final value=jsonDecode(s);
 if(value is! Map<String,dynamic>)throw const FormatException('صيغة خدمة الاتصال غير صالحة');
 return value;
}
Map<String,dynamic> _studioConnectSegment(String s)=>_studioConnectJson(utf8.decode(base64Url.decode(base64Url.normalize(s))));
BigInt _studioConnectInteger(String s){
 final bytes=base64Url.decode(base64Url.normalize(s));
 return bytes.fold(BigInt.zero,(n,b)=>(n<<8)|BigInt.from(b));
}
Map<String,dynamic> studioConnectVerifyId(String jwt,Map<String,dynamic> jwks,String client,String nonce,{DateTime? now}){
 if(jwt.length>32000)throw const FormatException('رمز هوية غير صالح');
 final parts=jwt.split('.');
 if(parts.length!=3)throw const FormatException('رمز هوية غير صالح');
 final header=_studioConnectSegment(parts[0]),claims=_studioConnectSegment(parts[1]);
 final keys=jwks['keys'];
 if(header['alg']!='RS256'||header['kid'] is! String||keys is! List)throw const FormatException('مفتاح توقيع غير صالح');
 final matches=keys.whereType<Map>().where((k)=>k['kid']==header['kid']&&k['kty']=='RSA'&&(k['alg']==null||k['alg']=='RS256')&&(k['use']==null||k['use']=='sig')).toList();
 if(matches.length!=1)throw const FormatException('لم يوجد مفتاح توقيع موثوق');
 final k=matches.single,n=_studioConnectInteger(k['n'] as String),e=_studioConnectInteger(k['e'] as String);
 if(n.bitLength<2048||n.bitLength>8192||e<=BigInt.one)throw const FormatException('مفتاح توقيع غير صالح');
 final sig=base64Url.decode(base64Url.normalize(parts[2]));
 final signer=studioPc.Signer('SHA-256/RSA')..init(false,studioPc.PublicKeyParameter<studioPc.RSAPublicKey>(studioPc.RSAPublicKey(n,e)));
 if(!signer.verifySignature(Uint8List.fromList(utf8.encode('${parts[0]}.${parts[1]}')),studioPc.RSASignature(sig)))throw const FormatException('فشل تحقق توقيع الهوية');
 studioConnectValidateClaims(claims,client,nonce,now:now);
 return claims;
}
void studioConnectValidateClaims(Map<String,dynamic> claims,String client,String nonce,{DateTime? now}){
 final seconds=(now??DateTime.now()).millisecondsSinceEpoch~/1000;
 final aud=claims['aud'],exp=claims['exp'],iat=claims['iat'],nbf=claims['nbf'];
 final validAud=aud==client||(aud is List&&aud.contains(client)&&(aud.length==1||claims['azp']==client));
 if(claims['iss']!=_studioAuth||!validAud||(claims['azp']!=null&&claims['azp']!=client)||claims['nonce']!=nonce||claims['sub'] is! String||(claims['sub'] as String).isEmpty||exp is! num||exp<=seconds||iat is! num||iat>seconds+60||(nbf!=null&&(nbf is! num||nbf>seconds+60)))throw const FormatException('لم تثبت صلاحية هوية الحساب');
}
// Only stable, short machine codes are surfaced. Never expose an OAuth
// callback URI, raw token response, credentials, or arbitrary error text.
String studioConnectErrorCode(String body){
 String code='';
 try{
   final raw=jsonDecode(body);
   if(raw is Map){
     final error=raw['error'];
     final value=error is Map?error['code']:error;
     if(value is String&&RegExp(r'^[a-zA-Z0-9_.-]{1,100}$').hasMatch(value))code=value;
   }
 }catch(_){}
 return code;
}
String studioConnectError(String stage,int status,String body,{String? requestId}){
 final code=studioConnectErrorCode(body);
 final advice=switch(code){
   'invalid_grant'=>'انتهى رمز التفويض أو لم يعد صالحًا. ابدأ تفويضًا جديدًا.',
   'invalid_client'=>'التسجيل السابق غير صالح. اختر ربط حساب آخر / تسجيل جديد.',
   '3p_login_workspace_scope_denied'=>'التسجيل مرتبط بمساحة عمل أخرى. ألغِ العملية واختر تسجيلًا جديدًا أو الحساب والمساحة الأصليين.',
   'subscription_sharing_user_not_eligible'=>'هذا الحساب أو مساحة العمل غير مؤهل لاستخدام حصة ChatGPT في التطبيق.',
   'subscription_sharing_usage_limit_exceeded'=>'بلغت حد الاستخدام المتاح للتطبيق. راجع إدارة الحصة.',
   _=>status==429?'بلغت حد الطلبات؛ راجع إدارة الحصة.':status==401?'أعد تفويض الحساب.':status==403?'تحقق من أهلية الحساب وإذن استخدام الحصة.':'راجع مرحلة الاتصال أو جرّب تسجيلًا جديدًا.',
 };
 final safeId=requestId!=null&&RegExp(r'^[a-zA-Z0-9_-]{1,100}$').hasMatch(requestId)?requestId:'';
 return '$stage — HTTP $status${code.isEmpty?'':' · $code'}\n$advice${safeId.isEmpty?'':'\nمعرف الطلب: $safeId'}';
}
bool studioConnectSameAccount(String? registered,String verified)=>registered==null||registered==verified;
class StudioConnectHttpError implements Exception{
 StudioConnectHttpError(this.stage,this.status,String body,{String? requestId}):code=studioConnectErrorCode(body),message=studioConnectError(stage,status,body,requestId:requestId);
 final String stage,code,message;
 final int status;
 @override String toString()=>message;
}
bool studioConnectRetryGrant(Object error,int attempt)=>attempt==0&&error is StudioConnectHttpError&&error.stage=='استبدال رمز التفويض'&&error.code=='invalid_grant';
const _studioPendingRegistrationKey='shamela.ai.connect.pending-registration.v1';
String? studioConnectIssuedClient(String? value)=>value!=null&&value!='dynamic_agent_client'&&RegExp(r'^[A-Za-z0-9_-]{1,200}$').hasMatch(value)?value:null;
// Persist verified registrations independently by issued client ID, not email.
// Never merge a pending or unverified registration into this list.
const _studioVerifiedRegistrationsKey='shamela.ai.connect.verified-registrations.v2';
List<Map<String,dynamic>> studioConnectRegistrations(Object? rows,{Map<String,dynamic>? legacy}){
 final result=<String,Map<String,dynamic>>{};
 for(final row in [...(rows is List?rows:const []),if(legacy!=null)legacy]){
   if(row is! Map)continue;
   final id=studioConnectIssuedClient(row['client_id'] is String?row['client_id'] as String:null),sub=row['subject'];
   if(id==null||sub is! String||sub.isEmpty)continue;
   result[id]={'client_id':id,'subject':sub,if(row['email'] is String)'email':row['email']};
 }
 return result.values.toList();
}
class StudioConnectClient{
 HttpClient? _http;
 HttpServer? _listener;
 bool cancelled=false;
 Map<String,dynamic>? _record;
 List<({String slug,String name})> models=[];
 String get email=>str(_record?['email']??'حساب ChatGPT');
 bool get connected=>_record!=null;
 String? get consentKey{
   final sub=_record?['subject'],client=_record?['client_id'];
   if(sub is! String||sub.isEmpty||client is! String||client.isEmpty)return null;
   return studioChatConsentKey('$sub:$client');
 }
 Future<bool> hasResearchConsent()async{
   final key=consentKey;
   if(key==null)return false;
   try{return await _studioStorage.read(key:key)=='accepted';}catch(_){return false;}
 }
 Future<void> setResearchConsent(bool allowed)async{
   final key=consentKey;
   if(key==null)throw StateError('اربط حساب ChatGPT أولًا');
   if(allowed){await _studioStorage.write(key:key,value:'accepted');}
   else{await _studioStorage.delete(key:key);}
 }
 bool get usable=>connected&&(_record!['expires_at'] as int)>DateTime.now().millisecondsSinceEpoch+60000;
 void resetCancel(){cancelled=false;}
 void cancel(){cancelled=true;_http?.close(force:true);unawaited(_listener?.close(force:true)??Future<void>.value());}
 Future<Map<String,dynamic>> _json(Uri uri,{Map<String,String>? form,String? bearer,required String stage})async{
   if(cancelled)throw const StudioSearchCancelled();
   final http=HttpClient()..connectionTimeout=const Duration(seconds:15);
   _http=http;
   try{
     Future<Map<String,dynamic>> read()async{
       final req=form==null?await http.getUrl(uri):await http.postUrl(uri);
       req.followRedirects=false;
       if(bearer!=null)req.headers.set(HttpHeaders.authorizationHeader,'Bearer $bearer');
       if(form!=null){req.headers.contentType=ContentType('application','x-www-form-urlencoded',charset:'utf-8');req.write(Uri(queryParameters:form).query);}
       final res=await req.close();
       final data=BytesBuilder(copy:false);
       await for(final chunk in res){if(data.length+chunk.length>4*1024*1024)throw const FormatException('استجابة كبيرة');data.add(chunk);}
       if(cancelled)throw const StudioSearchCancelled();
       final text=utf8.decode(data.takeBytes(),allowMalformed:true);
       if(res.statusCode!=200)throw StudioConnectHttpError(stage,res.statusCode,text,requestId:res.headers.value('x-request-id'));
       return text.trim().isEmpty?<String,dynamic>{}:_studioConnectJson(text);
     }
     return await read().timeout(const Duration(seconds:45));
   }finally{http.close(force:true);if(identical(_http,http))_http=null;}
 }
 Future<String> _host()async{
   const key='shamela.ai.connect.host.v1';
   final prior=await _studioStorage.read(key:key);
   if(prior!=null&&RegExp(r'^urn:uuid:[0-9a-f-]{36}$').hasMatch(prior))return prior;
   final host=studioConnectUuid();await _studioStorage.write(key:key,value:host);return host;
 }
 // The preview retains only the registration mapping across app launches.
 // Access and refresh credentials remain in the process, not in exports.
 Future<Map<String,dynamic>?> _registration()async{
   final raw=await _studioStorage.read(key:'shamela.ai.connect.registration.v1');
   return raw==null?null:_studioConnectJson(raw);
 }
 Future<Map<String,dynamic>?> _pendingRegistration()async{
   final raw=await _studioStorage.read(key:_studioPendingRegistrationKey);
   if(raw==null)return null;
   final value=_studioConnectJson(raw);
   return studioConnectIssuedClient(value['client_id'] is String?value['client_id'] as String:null)==null?null:value;
 }
 Future<List<Map<String,dynamic>>> savedRegistrations()async{
   final raw=await _studioStorage.read(key:_studioVerifiedRegistrationsKey);
   return studioConnectRegistrations(raw==null?null:jsonDecode(raw),legacy:await _registration());
 }
 Future<void> _saveVerifiedRegistration(Map<String,dynamic> registration)async{
   final prior=await savedRegistrations();
   final merged=studioConnectRegistrations(prior,legacy:registration);
   await _studioStorage.write(key:_studioVerifiedRegistrationsKey,value:jsonEncode(merged));
   await _studioStorage.write(key:'shamela.ai.connect.registration.v1',value:jsonEncode(registration));
 }
 Future<void> signIn({bool newAccount=false,String? registrationId,void Function(String)? onStage})async{
   resetCancel();
   final host=await _host();
   // Pending IDs belong only to the attempt that issued them. They must
   // never override a verified account when a new sign-in is initiated.
   await _studioStorage.delete(key:_studioPendingRegistrationKey);
   Map<String,dynamic>? previous;
   if(!newAccount){
     if(registrationId==null){previous=await _registration();}
     else{
       final rows=await savedRegistrations();
       final matching=rows.where((r)=>r['client_id']==registrationId).toList();
       if(matching.length!=1)throw StateError('لم يعد التسجيل المحفوظ متاحًا. اختر تسجيلًا جديدًا.');
       previous=matching.single;
     }
   }
   if(previous!=null&&studioConnectRegistrations([previous]).isEmpty)previous=null;
   try{
   for(var attempt=0;attempt<2;attempt++){
     if(cancelled)throw const StudioSearchCancelled();
     try{
       onStage?.call(attempt==0?'أكمل تسجيل الدخول في المتصفح':'أعد الموافقة في المتصفح؛ تم الاحتفاظ بمعرف التسجيل');
       await _authorize(host,previous,onStage:onStage);
       return;
     }catch(e){
       if(cancelled||!studioConnectRetryGrant(e,attempt))rethrow;
       // A fresh code, state, nonce, PKCE verifier and listener; never
       // replay the rejected code or register another dynamic client.
       previous=await _pendingRegistration();
       if(previous==null)rethrow;
     }
   }
   }finally{
     // Never let an incomplete attempt poison the next account selection.
     await _studioStorage.delete(key:_studioPendingRegistrationKey);
   }
 }
 Future<void> _authorize(String host,Map<String,dynamic>? previous,{void Function(String)? onStage})async{
   final savedClient=studioConnectIssuedClient(previous?['client_id'] as String?);
   final state=studioConnectRandom(),nonce=studioConnectRandom(),verifier=studioConnectRandom(48);
   final listener=await HttpServer.bind(InternetAddress.loopbackIPv4,0,shared:false);
   _listener=listener;
   final redirect='http://127.0.0.1:${listener.port}/auth/callback';
   final uri=Uri.parse('$_studioAuth/api/accounts/authorize').replace(queryParameters:{
     'client_id':savedClient??'dynamic_agent_client',
     if(savedClient==null)'agent_name_hint':'Shamela Studio',
     if(savedClient!=null&&previous?['email'] is String)'login_hint':previous!['email'] as String,
     'ext_agent_host_id':host,'response_type':'code','redirect_uri':redirect,
     'scope':'openid profile email offline_access resource.invoke $_studioPlanScope',
     'resource':_studioResource,'state':state,'nonce':nonce,'code_challenge_method':'S256','code_challenge':studioConnectChallenge(verifier)
   });
   try{
     final callback=Completer<Map<String,String>>();
     var callbackClaimed=false;
     listener.listen((req)async{
       final q=req.uri.queryParameters;
       final valid=req.method=='GET'&&req.uri.path=='/auth/callback'&&q['state']==state&&!callbackClaimed&&!callback.isCompleted;
       if(valid)callbackClaimed=true;
       req.response.headers.set('Cache-Control','no-store');
       req.response.headers.contentType=ContentType('text','plain',charset:'utf-8');
       req.response.statusCode=valid?200:400;
       req.response.write(valid?'Authorization received. Return to Shamela Studio to check whether sign-in succeeded.':'Invalid or already received callback.');
       try{await req.response.close();}finally{if(valid&&!callback.isCompleted)callback.complete(Map.of(q));}
     },onError:(Object e){if(!callback.isCompleted)callback.completeError(StateError('تعذر استقبال التفويض'));},onDone:(){if(!callback.isCompleted)callback.completeError(StateError('أغلق اتصال التفويض'));});
     // Attach error handling before opening the browser.
     final waiting=callback.future.timeout(const Duration(minutes:3));
     unawaited(waiting.then<void>((_){},onError:(Object _){}));
     await studioConnectOpen(uri);
     final q=await waiting.onError<TimeoutException>((_,__)=>throw StateError('لم يصل التفويض إلى البرنامج. إذا عرض المتصفح رفض مساحة العمل، أغلقه واختر تسجيلًا جديدًا من الباحث.'));
     if(cancelled)throw const StudioSearchCancelled();
     if(q.containsKey('error'))throw StateError(studioConnectError('التفويض في المتصفح',400,jsonEncode({'error':q['error']})));
     final code=q['code'],client=studioConnectIssuedClient(q['client_id']??savedClient);
     if(code==null||code.isEmpty||client==null||(savedClient!=null&&savedClient!=client))throw const FormatException('تفويض غير مكتمل');
     // Save the issued ID before exchanging the one-time code. This is
     // only a pending registration, not an authenticated account.
     await _studioStorage.write(key:_studioPendingRegistrationKey,value:jsonEncode({'client_id':client,if(previous?['subject'] is String)'subject':previous!['subject'],if(previous?['email'] is String)'email':previous!['email']}));
     if(cancelled)throw const StudioSearchCancelled();
     onStage?.call('استبدال رمز التفويض والتحقق من الحساب');
     final result=await _json(Uri.parse('$_studioAuth/api/accounts/oauth/token'),stage:'استبدال رمز التفويض',form:{'grant_type':'authorization_code','client_id':client,'code':code,'code_verifier':verifier,'redirect_uri':redirect,'resource':_studioResource});
     final scope=str(result['scope']).split(RegExp(r'\s+')).toSet(),token=result['access_token'],id=result['id_token'],expires=result['expires_in'];
     if(!scope.contains(_studioPlanScope)||token is! String||token.isEmpty||id is! String||expires is! num||expires<=60||str(result['token_type']).toLowerCase()!='bearer')throw StateError('لم يمنح الحساب صلاحية استخدام خطة ChatGPT');
     final jwks=await _json(Uri.parse('$_studioAuth/.well-known/jwks.json'),stage:'التحقق من توقيع الهوية');
     final claims=studioConnectVerifyId(id,jwks,client,nonce);
     if(!studioConnectSameAccount(previous?['subject'] as String?,claims['sub'] as String))throw StateError('الحساب مختلف عن التسجيل السابق. اختر ربط حساب آخر / تسجيل جديد.');
     if(cancelled)throw const StudioSearchCancelled();
     final record=<String,dynamic>{'client_id':client,'subject':claims['sub'],'email':claims['email']??'حساب ChatGPT','access_token':token,'refresh_token':result['refresh_token'],'expires_at':DateTime.now().millisecondsSinceEpoch+(expires*1000).toInt()};
     onStage?.call('تحميل النماذج المتاحة للحساب');
     final catalog=await _catalog(token);
     if(cancelled)throw const StudioSearchCancelled();
     await _saveVerifiedRegistration({'client_id':client,'subject':claims['sub'],'email':claims['email']});
     if(cancelled)throw const StudioSearchCancelled();
     _record=record;models=catalog;
     await _studioStorage.delete(key:_studioPendingRegistrationKey);
   }finally{await listener.close(force:true);if(identical(_listener,listener))_listener=null;}
 }
 Future<List<({String slug,String name})>> _catalog(String token)async{
   final raw=await _json(Uri.parse('$_studioResource/models'),bearer:token,stage:'تحميل نماذج الحساب'),list=raw['models'];
   if(list is! List)throw const FormatException('لم تتوفر نماذج الخطة');
   final seen=<String>{},out=<({String slug,String name})>[];
   for(final m in list.whereType<Map>()){
     if(m['visibility']!='list'||m['slug'] is! String||m['display_name'] is! String)continue;
     final slug=m['slug'] as String,name=m['display_name'] as String;
     if(slug.isNotEmpty&&name.isNotEmpty&&seen.add(slug))out.add((slug:slug,name:name));
   }
   if(out.isEmpty)throw StateError('لا توجد نماذج متاحة لحصة هذا الحساب');
   return out;
 }
 Future<void> disconnect()async{
   final consent=consentKey;
   cancel();
   _record=null;models=[];
   // Keep verified account/workspace mapping for a later sign-in.
   // Clearing the local session is not remote revocation.
   try{
     if(consent!=null)await _studioStorage.delete(key:consent);
   }finally{
     await _studioStorage.delete(key:_studioPendingRegistrationKey);
   }
 }
 Future<String> infer(String model,String prompt,void Function(String) progress)async{
   resetCancel();
   if(!usable)throw StateError('أعد تفويض ChatGPT؛ انتهت الجلسة أو لم تتصل بعد');
   if(!models.any((m)=>m.slug==model))throw const FormatException('اختر نموذجًا متاحًا في حسابك');
   if(prompt.length>35000)throw const FormatException('حزمة الشواهد كبيرة');
   final token=_record!['access_token'] as String;
   final http=HttpClient()..connectionTimeout=const Duration(seconds:15);
   _http=http;
   try{
     Future<String> read()async{
       final req=await http.postUrl(Uri.parse('$_studioResource/responses'));
       req.followRedirects=false;req.headers.contentType=ContentType.json;
       req.headers.set(HttpHeaders.authorizationHeader,'Bearer $token');
       req.headers.set(HttpHeaders.acceptHeader,'text/event-stream');
       req.write(jsonEncode({'model':model,'input':[{'role':'user','content':prompt}],'store':false,'stream':true}));
       final response=await req.close();
       if(response.statusCode!=200){
         final data=BytesBuilder(copy:false);
         await for(final chunk in response){
           if(data.length+chunk.length>65536)break;
           data.add(chunk);
         }
         throw StateError(studioConnectError('استقبال إجابة ChatGPT',response.statusCode,utf8.decode(data.takeBytes(),allowMalformed:true),requestId:response.headers.value('x-request-id')));
       }
       final output=StringBuffer();bool complete=false;
       var received=0;
       await for(final line in response.transform(utf8.decoder).transform(const LineSplitter())){
         if(cancelled)throw const StudioSearchCancelled();
         received+=line.length;
         if(received>2000000)throw const FormatException('تجاوزت الاستجابة الحد');
         if(!line.startsWith('data:'))continue;
         final value=line.substring(5).trim();
         if(value.isEmpty||value=='[DONE]')continue;
         final event=_studioConnectJson(value),type=event['type'];
         if(type=='response.output_text.delta'){
           final d=event['delta'];if(d is! String)throw const FormatException('استجابة غير صالحة');
           output.write(d);if(output.length>100000)throw const FormatException('المسودة كبيرة');
           progress(d);
         }else if(type=='response.failed'||type=='response.incomplete'||type=='error'||type=='response.refusal.delta'){
           throw StateError('لم تكتمل إجابة ChatGPT؛ لا تعرض مسودة ناقصة.');
         }else if(type=='response.completed'){complete=true;break;}
       }
       if(!complete||output.isEmpty)throw const FormatException('انقطع الاتصال قبل اكتمال المسودة');
       return output.toString();
     }
     return await read().timeout(const Duration(minutes:5));
   }finally{http.close(force:true);if(identical(_http,http))_http=null;}
 }
}


// Personal keys only. Free status depends on the user's project billing.
const studioFreeProviders={
 'gemini':(name:'Gemini',keys:'https://aistudio.google.com/apikey',endpoint:'https://generativelanguage.googleapis.com/v1beta/openai/chat/completions',models:[(slug:'gemini-3.1-flash-lite',name:'Gemini 3.1 Flash-Lite')]),
 'groq':(name:'GroqCloud',keys:'https://console.groq.com/keys',endpoint:'https://api.groq.com/openai/v1/chat/completions',models:[(slug:'qwen/qwen3.8-27b',name:'Qwen 3.8 27B'),(slug:'openai/gpt-oss-120b',name:'GPT-OSS 120B'),(slug:'openai/gpt-oss-20b',name:'GPT-OSS 20B')]),
};
bool studioFreeKeyValid(String key)=>key.length>=16&&key.length<=512&&RegExp(r'^[A-Za-z0-9_.-]+$').hasMatch(key);
String studioFreeIdentity(String provider,String key)=>'free:$provider:${studioCrypto.sha256.convert(utf8.encode(key))}';
class StudioFreeRateLimit implements Exception{
 const StudioFreeRateLimit(this.provider,this.retryAfter);
 final String provider;
 final int? retryAfter;
 @override String toString()=>'$provider — تجاوز حد الاستخدام (HTTP 429). ${retryAfter==null?'راجع الحصة اليومية وحد الدقيقة لدى المزود.':'مدة الانتظار التي أشار إليها الخادم: $retryAfter ثانية.'} لم تُعد المحاولة تلقائيًا.';
}
int? studioFreeRetrySeconds(String? value){
 final n=int.tryParse(value??'');
 return n!=null&&n>=0?n:null;
}
class StudioFreeClient{
 final _keys=<String,String>{};
 HttpClient? _http;
 bool _cancelled=false;
 String? key(String provider)=>_keys[provider];
 String? consentKey(String provider){final k=key(provider);return k==null?null:studioChatConsentKey(studioFreeIdentity(provider,k));}
 Future<void> load()async{
   for(final p in studioFreeProviders.keys){
     try{final k=await _studioStorage.read(key:'shamela.ai.byok.v1.$p');if(k!=null&&studioFreeKeyValid(k))_keys[p]=k;}catch(_){}
   }
 }
 Future<void> save(String provider,String key)async{
   if(!studioFreeProviders.containsKey(provider)||!studioFreeKeyValid(key))throw const FormatException('صيغة المفتاح غير صالحة');
   await _studioStorage.write(key:'shamela.ai.byok.v1.$provider',value:key);
   _keys[provider]=key;
 }
 Future<void> forget(String provider)async{
   final consent=consentKey(provider);_keys.remove(provider);
   await _studioStorage.delete(key:'shamela.ai.byok.v1.$provider');
   if(consent!=null)await _studioStorage.delete(key:consent);
 }
 void cancel(){_cancelled=true;_http?.close(force:true);}
 Future<String> infer(String provider,String model,String prompt,void Function(String) progress,{int maxTokens=1800})async{
   final config=studioFreeProviders[provider],secret=key(provider);
   if(config==null||secret==null||!config.models.any((m)=>m.slug==model))throw StateError('اختر محركًا ونموذجًا ومفتاحًا صالحًا');
   if(prompt.length>35000||maxTokens<1||maxTokens>2400)throw const FormatException('تجاوزت حزمة البحث الحد');
   _cancelled=false;
   final http=HttpClient()..connectionTimeout=const Duration(seconds:15);
   _http=http;
   try{
     Future<String> run()async{
       final req=await http.postUrl(Uri.parse(config.endpoint));
       req.followRedirects=false;
       req.headers.contentType=ContentType.json;
       req.headers.set(HttpHeaders.authorizationHeader,'Bearer $secret');
       req.headers.set(HttpHeaders.acceptHeader,'text/event-stream');
       req.write(jsonEncode({'model':model,'messages':[{'role':'user','content':prompt}],'stream':true,if(provider=='gemini')'max_tokens':maxTokens else 'max_completion_tokens':maxTokens}));
       final res=await req.close();
       if(res.statusCode==429)throw StudioFreeRateLimit(config.name,studioFreeRetrySeconds(res.headers.value('retry-after')));
       if(res.statusCode!=200){
         final message=switch(res.statusCode){401=>'المفتاح غير صالح.',403=>'المفتاح أو المشروع غير مصرح له بالنموذج.',404=>'النموذج غير متاح حاليًا.',429=>'انتهت الحصة أو تجاوزت حد الدقيقة. جرّب لاحقًا أو قلل التخطيط الذكي.',402=>'يتطلب المشروع رصيدًا أو فوترة. لن ينتقل البرنامج إلى خدمة مدفوعة.',_=>'تعذر تنفيذ الطلب. تحقق من المشروع والنموذج.'};
         throw StateError('${config.name} — HTTP ${res.statusCode}: $message');
       }
       final out=StringBuffer();var received=0;bool finished=false,truncated=false;
       await for(final line in res.transform(utf8.decoder).transform(const LineSplitter())){
         if(_cancelled)throw const StudioSearchCancelled();
         received+=line.length;if(received>2000000)throw const FormatException('استجابة كبيرة جدًا');
         if(!line.startsWith('data:'))continue;
         final data=line.substring(5).trim();
         if(data=='[DONE]')break;
         if(data.isEmpty)continue;
         final event=jsonDecode(data);
         if(event is! Map||event['error']!=null)throw const FormatException('استجابة غير صالحة من المحرك');
         final choices=event['choices'];
         if(choices is! List||choices.isEmpty)continue;
         final first=choices.first;if(first is! Map)continue;
         final delta=first['delta'];
         final content=delta is Map?delta['content']:null;
         if(content is String&&content.isNotEmpty){out.write(content);if(out.length>100000)throw const FormatException('الإجابة كبيرة جدًا');progress(content);}
         final reason=first['finish_reason'];
         if(reason=='stop')finished=true;
         else if(reason!=null){truncated=true;}
       }
       if(!finished||truncated||out.isEmpty)throw StateError('الإجابة غير مكتملة؛ قلل نطاق السؤال أو أعد المحاولة.');
       return out.toString();
     }
     return await run().timeout(const Duration(minutes:4));
   }finally{http.close(force:true);if(identical(_http,http))_http=null;}
 }
}
