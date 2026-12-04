import java.nio.file.*;
import java.util.*;
public class AliasScopedReader extends ResearchReader {
 public static void main(String[] a)throws Exception{
  if(a.length!=6)throw new IllegalArgumentException("index mode exact-ids query limit exclusion");
  List<String> ids=Files.readAllLines(Path.of(a[2]));
  if(ids.isEmpty()||ids.size()>250000)throw new IllegalArgumentException("Invalid exact scope size");
  Set<String> allowed=new HashSet<>();List<Object> terms=new ArrayList<>();
  for(String id:ids){if(!id.matches("[1-9][0-9]*-[1-9][0-9]*")||!allowed.add(id))throw new IllegalArgumentException("Invalid or duplicate scope ID");terms.add(make("util.BytesRef",types(CharSequence.class),id));}
  Object filter=make("search.TermInSetQuery",types(String.class,Collection.class),"id",terms);
  int limit=Math.max(1,Math.min(500,Integer.parseInt(a[4])));
  try(AutoCloseable d=(AutoCloseable)make("store.NIOFSDirectory",types(Path.class),Path.of(a[0]));AutoCloseable r=(AutoCloseable)call("index.DirectoryReader",null,"open",types(c("store.Directory")),d)){
   Object s=make("search.IndexSearcher",types(c("index.IndexReader")),r),b=make("search.BooleanQuery$Builder",types());
   add(b,textQuery(a[3],a[1]),"MUST");add(b,filter,"FILTER");if(!a[5].trim().isEmpty())add(b,textQuery(a[5],"any"),"MUST_NOT");Object q=finish(b);
   int count=(Integer)call("search.IndexSearcher",s,"count",types(c("search.Query")),q);System.out.println("TOTAL\t"+count);
   Object hits=call("search.IndexSearcher",s,"search",types(c("search.Query"),int.class),q,limit),stored=call("index.IndexReader",r,"storedFields",types());
   for(Object hit:(Object[])c("search.TopDocs").getField("scoreDocs").get(hits)){
    int n=c("search.ScoreDoc").getField("doc").getInt(hit);Object doc=call("index.StoredFields",stored,"document",types(int.class),n);String id=get(doc,"id");
    if(!allowed.contains(id)||(Integer)call("search.IndexSearcher",s,"count",types(c("search.Query")),tq("id",id))!=1)throw new IllegalStateException("Invalid or nonunique source ID: "+id);
    System.out.println(id+"\t"+enc(get(doc,"body")));
   }
  }
 }
}
