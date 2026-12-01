import java.nio.file.*;
import java.nio.charset.StandardCharsets;
import java.lang.reflect.*;
import java.io.*;
public class PageReader {
 public static void main(String[] args) throws Exception {
  try {
   Class<?> dc=Class.forName("org.apache.lucene.store.Directory"), rc=Class.forName("org.apache.lucene.index.IndexReader"), qc=Class.forName("org.apache.lucene.search.Query"), tc=Class.forName("org.apache.lucene.index.Term");
   try(AutoCloseable dir=(AutoCloseable)Class.forName("org.apache.lucene.store.NIOFSDirectory").getConstructor(Path.class).newInstance(Path.of(args[0])); AutoCloseable reader=(AutoCloseable)Class.forName("org.apache.lucene.index.DirectoryReader").getMethod("open",dc).invoke(null,dir)) {
    Class<?> sc=Class.forName("org.apache.lucene.search.IndexSearcher"); Object searcher=sc.getConstructor(rc).newInstance(reader);
    Object term=tc.getConstructor(String.class,String.class).newInstance("id",args[1]);
    Object query=Class.forName("org.apache.lucene.search.TermQuery").getConstructor(tc).newInstance(term);
    Object hits=sc.getMethod("search",qc,int.class).invoke(searcher,query,2);
    Object[] scores=(Object[])Class.forName("org.apache.lucene.search.TopDocs").getField("scoreDocs").get(hits);
    if(scores.length!=1) throw new IOException("Expected one exact document for "+args[1]+", got "+scores.length);
    int docId=Class.forName("org.apache.lucene.search.ScoreDoc").getField("doc").getInt(scores[0]);
    Object stored=rc.getMethod("storedFields").invoke(reader);
    Object doc=Class.forName("org.apache.lucene.index.StoredFields").getMethod("document",int.class).invoke(stored,docId);
    Method get=Class.forName("org.apache.lucene.document.Document").getMethod("get",String.class);
    if(!args[1].equals(get.invoke(doc,"id"))) throw new IOException("Document ID mismatch");
    String body=(String)get.invoke(doc,"body"); if(body==null) throw new IOException("Missing body");
    System.out.write(body.getBytes(StandardCharsets.UTF_8)); System.out.flush();
   }
  } catch(Throwable e) { e.printStackTrace(System.err); System.exit(1); }
 }
}
