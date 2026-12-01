import java.nio.file.*;
import java.nio.charset.StandardCharsets;
import java.util.*;
public class ScienceReader {
 static Class<?> c(String n)throws Exception{return Class.forName("org.apache.lucene."+n);}
 static Object call(String n,Object o,String m,Class<?>[] p,Object... a)throws Exception{return c(n).getMethod(m,p).invoke(o,a);}
 static String get(Object doc,String f)throws Exception{return (String)call("document.Document",doc,"get",new Class<?>[]{String.class},f);}
 static String enc(String s){return Base64.getEncoder().encodeToString((s==null?"":s).getBytes(StandardCharsets.UTF_8));}
 static String fold(String s){return (s==null?"":s).replaceAll("[\\u0640\\u064B-\\u065F\\u0670\\u06D6-\\u06ED]","").replaceAll("[آأإٱ]","ا").replace('ى','ي').replaceAll("\\s+"," ").trim();}
 public static void main(String[] a)throws Exception{
  if(a.length!=3||!Set.of("aya","esnad").contains(a[1]))throw new IllegalArgumentException("index kind query");
  boolean aya=a[1].equals("aya");String query=fold(a[2]);int total=0,shown=0;
  try(AutoCloseable d=(AutoCloseable)c("store.NIOFSDirectory").getConstructor(Path.class).newInstance(Path.of(a[0]));AutoCloseable r=(AutoCloseable)call("index.DirectoryReader",null,"open",new Class<?>[]{c("store.Directory")},d)){
   int count=(Integer)call("index.IndexReader",r,"numDocs",new Class<?>[0]);if(count>100000)throw new IllegalStateException("Index too large for stored-field scan");
   Object s=c("search.IndexSearcher").getConstructor(c("index.IndexReader")).newInstance(r),q=c("search.MatchAllDocsQuery").getConstructor().newInstance();
   Object hits=call("search.IndexSearcher",s,"search",new Class<?>[]{c("search.Query"),int.class},q,Math.max(1,count)),stored=call("index.IndexReader",r,"storedFields",new Class<?>[0]);
   for(Object hit:(Object[])c("search.TopDocs").getField("scoreDocs").get(hits)){
    int n=c("search.ScoreDoc").getField("doc").getInt(hit);Object doc=call("index.StoredFields",stored,"document",new Class<?>[]{int.class},n);String id=get(doc,"id");
    if(id==null||!id.matches(aya?"[0-9]+":"[0-9]+-[0-9]+"))continue;
    String body=get(doc,aya?"body":"esnad"),extra=get(doc,aya?"majma":"hadeeth"),third=aya?get(doc,"amiri"):"";
    if(!aya&&!query.isEmpty()&&!fold(body).contains(query)&&!id.equals(query))continue;
    total++;if(shown++<(aya?10000:200))System.out.println(id+"\t"+enc(body)+"\t"+enc(extra)+"\t"+enc(third));
   }
   System.out.println("TOTAL\t"+total);
  }
 }
}
