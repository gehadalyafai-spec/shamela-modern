import java.io.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;

/** One read-only Lucene reader/query per interactive search dialog. */
public class CursorSession extends CursorReader {
 public static void main(String[] a)throws Exception{
  if(a.length!=9||!Set.of("phrase","all","any","near").contains(a[1])||!Set.of("body","foot","both").contains(a[6])||!Set.of("all","books").contains(a[7]))throw new IllegalArgumentException("Invalid session arguments");
  int limit=Integer.parseInt(a[4]),slop=Integer.parseInt(a[8]);if(limit<1||limit>100)throw new IllegalArgumentException("Invalid page size");
  boolean be=!a[6].equals("foot"),fe=!a[6].equals("body"),near=a[1].equals("near");
  Object body=be?(near?nearQuery("body",a[3],slop):textQuery(a[3],a[1])):null,foot=fe?(near?nearQuery("foot",a[3],slop):footQuery(a[3],a[1])):null;
  Object b=make("search.BooleanQuery$Builder",types());add(b,be&&fe?either(body,foot):be?body:foot,"MUST");
  Set<String> books=new HashSet<>();
  if(a[7].equals("books")){books.addAll(Files.readAllLines(Path.of(a[2])));add(b,scopeFilter(Path.of(a[2])),"FILTER");}
  if(!a[5].trim().isEmpty())add(b,be&&fe?either(textQuery(a[5],"any"),footQuery(a[5],"any")):be?textQuery(a[5],"any"):footQuery(a[5],"any"),"MUST_NOT");
  Object query=finish(b);
  try(AutoCloseable d=(AutoCloseable)make("store.NIOFSDirectory",types(Path.class),Path.of(a[0]));AutoCloseable r=(AutoCloseable)call("index.DirectoryReader",null,"open",types(c("store.Directory")),d);BufferedReader in=new BufferedReader(new InputStreamReader(System.in,StandardCharsets.UTF_8));PrintWriter out=new PrintWriter(new OutputStreamWriter(System.out,StandardCharsets.UTF_8),true)){
   long version=(Long)call("index.DirectoryReader",r,"getVersion",types());
   Object s=make("search.IndexSearcher",types(c("index.IndexReader")),r),stored=call("index.IndexReader",r,"storedFields",types());
   Integer count=null;out.println("READY");String line;
   while((line=in.readLine())!=null){
    if(line.equals("QUIT"))break;
    try{
     String[] p=line.split("\t",-1);if(p.length!=2)throw new IllegalArgumentException("Invalid cursor request");
     Object changed=call("index.DirectoryReader",null,"openIfChanged",types(c("index.DirectoryReader")),r);
     if(changed!=null){((AutoCloseable)changed).close();throw new IllegalStateException("Index version changed; restart query");}
     if((!p[0].isEmpty()||!p[1].isEmpty())&&!Long.toString(version).equals(p[1]))throw new IllegalStateException("Index version changed; restart query");
     Object after=null;
     if(!p[0].isEmpty()){
      String[] cursor=p[0].split(":",-1);if(cursor.length!=2)throw new IllegalArgumentException("Invalid cursor");
      int doc=Integer.parseInt(cursor[0]);float score=Float.intBitsToFloat(Integer.parseUnsignedInt(cursor[1],16));
      if(doc<0||!Float.isFinite(score))throw new IllegalArgumentException("Invalid cursor values");
      after=make("search.ScoreDoc",types(int.class,float.class),doc,score);
     }
     if(count==null)count=(Integer)call("search.IndexSearcher",s,"count",types(c("search.Query")),query);
     Object hits=call("search.IndexSearcher",s,"searchAfter",types(c("search.ScoreDoc"),c("search.Query"),int.class),after,query,limit);
     Set<String> seen=new HashSet<>();String next="";
     out.println("TOTAL\t"+count);
     for(Object hit:(Object[])c("search.TopDocs").getField("scoreDocs").get(hits)){
      int n=c("search.ScoreDoc").getField("doc").getInt(hit);float score=c("search.ScoreDoc").getField("score").getFloat(hit);
      Object doc=call("index.StoredFields",stored,"document",types(int.class),n);String id=get(doc,"id");
      if(id==null||!id.matches("[1-9][0-9]*-[1-9][0-9]*")||!seen.add(id)||(!books.isEmpty()&&!books.contains(id.split("-")[0]))||(Integer)call("search.IndexSearcher",s,"count",types(c("search.Query")),tq("id",id))!=1)throw new IllegalStateException("Invalid or nonunique source ID: "+id);
      boolean bm=be&&(!fe||matches(s,body,n)),fm=fe&&(!be||matches(s,foot,n));if(!bm&&!fm)throw new IllegalStateException("No matching field: "+id);
      out.println(id+"\t"+(bm?(fm?"both":"body"):"foot")+"\t"+enc(bm?get(doc,"body"):"")+"\t"+enc(fm?get(doc,"foot"):""));
      next=n+":"+Integer.toHexString(Float.floatToIntBits(score));
     }
     out.println("CURSOR\t"+version+"\t"+next);out.println("END");
    }catch(Exception ex){out.println("ERR\t"+enc(ex.toString()));out.println("END");break;}
   }
  }
 }
}
