import java.nio.file.*;
import java.lang.reflect.*;
public class IndexProbe {
 static Class<?> c(String n)throws Exception{return Class.forName("org.apache.lucene."+n);}
 static Object invoke(String type,Object o,String method,Class<?>[] p,Object... a)throws Exception{return c(type).getMethod(method,p).invoke(o,a);}
 public static void main(String[] a)throws Exception{
  if(a.length!=1)throw new IllegalArgumentException("index directory required");
  try(AutoCloseable dir=(AutoCloseable)c("store.NIOFSDirectory").getConstructor(Path.class).newInstance(Path.of(a[0]));AutoCloseable reader=(AutoCloseable)invoke("index.DirectoryReader",null,"open",new Class<?>[]{c("store.Directory")},dir)){
   System.out.println("Live documents: "+invoke("index.IndexReader",reader,"numDocs",new Class<?>[0]));
   Object infos=invoke("index.FieldInfos",null,"getMergedFieldInfos",new Class<?>[]{c("index.IndexReader")},reader);
   for(Object field:(Iterable<?>)infos){String name=(String)c("index.FieldInfo").getField("name").get(field);Object options=invoke("index.FieldInfo",field,"getIndexOptions",new Class<?>[0]);Object values=invoke("index.FieldInfo",field,"getDocValuesType",new Class<?>[0]);System.out.println("Field: "+name+" | index="+options+" | values="+values);}
   Object search=c("search.IndexSearcher").getConstructor(c("index.IndexReader")).newInstance(reader);Object query=c("search.MatchAllDocsQuery").getConstructor().newInstance();Object hits=invoke("search.IndexSearcher",search,"search",new Class<?>[]{c("search.Query"),int.class},query,3);Object stored=invoke("index.IndexReader",reader,"storedFields",new Class<?>[0]);
   for(Object hit:(Object[])c("search.TopDocs").getField("scoreDocs").get(hits)){int id=c("search.ScoreDoc").getField("doc").getInt(hit);Object doc=invoke("index.StoredFields",stored,"document",new Class<?>[]{int.class},id);System.out.println("Sample document:");for(Object field:(Iterable<?>)doc){String name=(String)invoke("index.IndexableField",field,"name",new Class<?>[0]);String value=(String)invoke("index.IndexableField",field,"stringValue",new Class<?>[0]);System.out.println("  stored "+name+" | "+(value==null?"non-string":"length="+value.length()+(name.equals("id")&&value.matches("[0-9:_-]{1,80}")?" | id="+value:"")));}}
  }
 }
}
