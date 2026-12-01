import java.nio.file.*;
import java.nio.charset.StandardCharsets;
import java.lang.reflect.*;
import java.util.*;
import java.util.regex.*;
import java.text.Normalizer;

public class ResearchReader {
 static Class<?> c(String name) throws Exception { return Class.forName("org.apache.lucene."+name); }
 static Object make(String name, Class<?>[] types, Object... args) throws Exception {return c(name).getConstructor(types).newInstance(args);}
 static Object call(String name, Object target, String method, Class<?>[] types, Object... args) throws Exception {return c(name).getMethod(method,types).invoke(target,args);}
 static Class<?>[] types(Class<?>... cs){return cs;}
 static Object term(String field,String value) throws Exception {return make("index.Term",types(String.class,String.class),field,value);}
 static Object tq(String field,String value) throws Exception {return make("search.TermQuery",types(c("index.Term")),term(field,value));}
 static Object prefix(String id) throws Exception {return make("search.PrefixQuery",types(c("index.Term")),term("id",id+"-"));}
 static void add(Object builder,Object q,String occur) throws Exception {Class<?> oc=c("search.BooleanClause$Occur");call("search.BooleanQuery$Builder",builder,"add",types(c("search.Query"),oc),q,oc.getField(occur).get(null));}
 static Object finish(Object b)throws Exception{return call("search.BooleanQuery$Builder",b,"build",types());}
 static String normalize(String s){s=Normalizer.normalize(s,Normalizer.Form.NFC).replaceAll("[\\u0640\\u064B-\\u065F\\u0670\\u06D6-\\u06ED\\u200B-\\u200F\\u202A-\\u202E\\u2060-\\u2064\\uFEFF]","");String from="آأإٱىیؤةگکپچ٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹",to="ااااييوهككبج01234567890123456789";for(int i=0;i<from.length();i++)s=s.replace(from.charAt(i),to.charAt(i));return s;}
 static Object textQuery(String text,String mode)throws Exception{List<String> tokens=new ArrayList<>();Matcher m=Pattern.compile("[\\p{L}\\p{N}]+").matcher(normalize(text));while(m.find()){String t=m.group();tokens.add(t.equals("ابن")?"بن":t);}if(tokens.isEmpty()||tokens.size()>30)throw new IllegalArgumentException("Enter 1 to 30 words");if(mode.equals("phrase")){Object b=make("search.PhraseQuery$Builder",types());for(String t:tokens)call("search.PhraseQuery$Builder",b,"add",types(c("index.Term")),term("body",t));return call("search.PhraseQuery$Builder",b,"build",types());}Object b=make("search.BooleanQuery$Builder",types());for(String t:tokens)add(b,tq("body",t),mode.equals("any")?"SHOULD":"MUST");return finish(b);}
 static String enc(String s){return Base64.getEncoder().encodeToString((s==null?"":s).getBytes(StandardCharsets.UTF_8));}
 static String get(Object doc,String field)throws Exception{return (String)call("document.Document",doc,"get",types(String.class),field);}
 public static void main(String[] a)throws Exception{
  if(a.length!=5)throw new IllegalArgumentException("index mode scope query limit");
  String mode=a[1],scope=a[2];int limit=Math.max(1,Math.min(5000,Integer.parseInt(a[4])));
  try(AutoCloseable d=(AutoCloseable)make("store.NIOFSDirectory",types(Path.class),Path.of(a[0]));AutoCloseable r=(AutoCloseable)call("index.DirectoryReader",null,"open",types(c("store.Directory")),d)){
   Object s=make("search.IndexSearcher",types(c("index.IndexReader")),r);Object q;
   if(mode.equals("titles"))q=prefix(scope);else if(mode.equals("page"))q=tq("id",scope);else{q=textQuery(a[3],mode);if(!scope.isEmpty()){Object b=make("search.BooleanQuery$Builder",types());add(b,q,"MUST");add(b,prefix(scope),"FILTER");q=finish(b);}}
   int count=(Integer)call("search.IndexSearcher",s,"count",types(c("search.Query")),q);
   System.out.println("TOTAL\t"+count);
   Object hits=call("search.IndexSearcher",s,"search",types(c("search.Query"),int.class),q,limit);
   Object stored=call("index.IndexReader",r,"storedFields",types());
   Object[] scores=(Object[])c("search.TopDocs").getField("scoreDocs").get(hits);
   for(Object hit:scores){int n=c("search.ScoreDoc").getField("doc").getInt(hit);Object doc=call("index.StoredFields",stored,"document",types(int.class),n);String id=get(doc,"id");if(id==null||!id.matches("[0-9]+-[0-9]+"))continue;String body=get(doc,"body");System.out.println(id+"\t"+enc(body)+"\t"+enc(mode.equals("page")?get(doc,"foot"):""));}
  }
 }
}
