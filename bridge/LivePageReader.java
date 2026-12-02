import java.io.*;
import java.nio.file.*;
import java.nio.charset.StandardCharsets;
import java.util.Base64;
public class LivePageReader {
 static Class<?> c(String n)throws Exception{return Class.forName("org.apache.lucene."+n);}
 static String enc(String x){return Base64.getEncoder().encodeToString((x==null?"":x).getBytes(StandardCharsets.UTF_8));}
 static String get(Object doc,String name)throws Exception{return (String)c("document.Document").getMethod("get",String.class).invoke(doc,name);}
 public static void main(String[] args)throws Exception{
  if(args.length!=1)throw new IllegalArgumentException("index path required");
  try(AutoCloseable dir=(AutoCloseable)c("store.NIOFSDirectory").getConstructor(Path.class).newInstance(Path.of(args[0]));AutoCloseable reader=(AutoCloseable)c("index.DirectoryReader").getMethod("open",c("store.Directory")).invoke(null,dir);BufferedReader in=new BufferedReader(new InputStreamReader(System.in,StandardCharsets.UTF_8));PrintWriter out=new PrintWriter(new OutputStreamWriter(System.out,StandardCharsets.UTF_8),true)){
   Object searcher=c("search.IndexSearcher").getConstructor(c("index.IndexReader")).newInstance(reader);
   Object stored=c("index.IndexReader").getMethod("storedFields").invoke(reader);
   out.println("READY");String id;
   while((id=in.readLine())!=null){
    if(id.equals("QUIT"))break;
    try{
     if(!id.matches("[0-9]+-[0-9]+"))throw new IOException("Invalid ID");
     Class<?> tc=c("index.Term");Object term=tc.getConstructor(String.class,String.class).newInstance("id",id);
     Object q=c("search.TermQuery").getConstructor(tc).newInstance(term);
     Object hits=c("search.IndexSearcher").getMethod("search",c("search.Query"),int.class).invoke(searcher,q,2);
     Object[] scores=(Object[])c("search.TopDocs").getField("scoreDocs").get(hits);
     if(scores.length!=1)throw new IOException("Expected one exact document, got "+scores.length);
     int docId=c("search.ScoreDoc").getField("doc").getInt(scores[0]);
     Object doc=c("index.StoredFields").getMethod("document",int.class).invoke(stored,docId);
     if(!id.equals(get(doc,"id")))throw new IOException("Document ID mismatch");
     out.println(id+"\tOK\t"+enc(get(doc,"body"))+"\t"+enc(get(doc,"foot")));
    }catch(Exception e){out.println(id+"\tERR\t"+enc(e.toString()));}
   }
  }
 }
}
