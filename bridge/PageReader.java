import java.nio.file.*;
import java.nio.charset.StandardCharsets;
import java.lang.reflect.*;
import java.util.*;
import java.io.*;
public class PageReader {
 static Class<?> c(String name)throws Exception{return Class.forName("org.apache.lucene."+name);}
 static Object getDoc(Object reader,Object searcher,String id)throws Exception{
  Class<?> tc=c("index.Term");Object term=tc.getConstructor(String.class,String.class).newInstance("id",id);
  Object q=c("search.TermQuery").getConstructor(tc).newInstance(term);
  Object hits=c("search.IndexSearcher").getMethod("search",c("search.Query"),int.class).invoke(searcher,q,2);
  Object[] scores=(Object[])c("search.TopDocs").getField("scoreDocs").get(hits);
  if(scores.length!=1)throw new IOException("Expected one exact document for "+id+", got "+scores.length);
  int docId=c("search.ScoreDoc").getField("doc").getInt(scores[0]);
  Object stored=c("index.IndexReader").getMethod("storedFields").invoke(reader);
  Object doc=c("index.StoredFields").getMethod("document",int.class).invoke(stored,docId);
  if(!id.equals(get(doc,"id")))throw new IOException("Document ID mismatch");return doc;
 }
 static String get(Object doc,String field)throws Exception{return (String)c("document.Document").getMethod("get",String.class).invoke(doc,field);}
 static String inventory(Object doc)throws Exception{
  StringBuilder out=new StringBuilder();Class<?> fc=c("index.IndexableField");
  for(Object f:(Iterable<?>)c("document.Document").getMethod("getFields").invoke(doc)){
   String name=(String)fc.getMethod("name").invoke(f);Object text=fc.getMethod("stringValue").invoke(f),binary=fc.getMethod("binaryValue").invoke(f);
   out.append(name).append(':');if(text instanceof String)out.append("text(").append(((String)text).length()).append(')');else if(binary!=null)out.append("binary(").append(c("util.BytesRef").getField("length").getInt(binary)).append(')');else if(fc.getMethod("numericValue").invoke(f)!=null)out.append("number");else out.append("other");out.append(' ');
  }return out.toString().trim();
 }
 public static void main(String[] args)throws Exception{
  try{
   if(args.length<2)throw new IllegalArgumentException("index id | index --inspect id...");
   boolean inspect=args[1].equals("--inspect");if(inspect&&(args.length<3||args.length>22))throw new IllegalArgumentException("1 to 20 IDs");
   try(AutoCloseable dir=(AutoCloseable)c("store.NIOFSDirectory").getConstructor(Path.class).newInstance(Path.of(args[0]));AutoCloseable reader=(AutoCloseable)c("index.DirectoryReader").getMethod("open",c("store.Directory")).invoke(null,dir)){
    Object searcher=c("search.IndexSearcher").getConstructor(c("index.IndexReader")).newInstance(reader);
    if(inspect){for(int i=2;i<args.length;i++){String id=args[i];if(!id.matches("[0-9]+-[0-9]+"))throw new IllegalArgumentException("Invalid ID");try{Object doc=getDoc(reader,searcher,id);String body=get(doc,"body"),foot=get(doc,"foot");System.out.println(id+"\tbody="+(body==null?"missing":body.length())+"\tfoot="+(foot==null?"missing":foot.length())+"\t"+inventory(doc));}catch(Exception e){System.out.println(id+"\tERROR "+e.getClass().getSimpleName()+": "+e.getMessage());}}return;}
    Object doc=getDoc(reader,searcher,args[1]);String body=get(doc,"body");
    if(body==null||body.trim().isEmpty()){String foot=get(doc,"foot");throw new IOException("SHAMELA_NO_BODY "+args[1]+" body="+(body==null?"missing":"empty")+" foot="+(foot==null?"missing":foot.length())+" fields="+inventory(doc));}
    System.out.write(body.getBytes(StandardCharsets.UTF_8));System.out.flush();
   }
  }catch(Throwable e){e.printStackTrace(System.err);System.exit(1);}
 }
}
