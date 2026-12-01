import java.nio.file.*;
import java.util.*;
public class ScopedReader extends ResearchReader {
 static Object scopeFilter(Path file) throws Exception {
  List<String> ids=Files.readAllLines(file); if(ids.isEmpty()||ids.size()>20000)throw new IllegalArgumentException("Invalid scope size");
  Object b=make("search.BooleanQuery$Builder",types());
  for(int start=0;start<ids.size();start+=100){
   List<String> group=ids.subList(start,Math.min(start+100,ids.size()));
   for(String id:group)if(!id.matches("[0-9]+"))throw new IllegalArgumentException("Invalid book ID");
   Object q=make("search.RegexpQuery",types(c("index.Term")),term("id","("+String.join("|",group)+")-[0-9]+"));add(b,q,"SHOULD");
  }return finish(b);
 }
 public static void main(String[] a)throws Exception{
  if(a.length!=6)throw new IllegalArgumentException("index mode scope query limit exclusion");
  int limit=Math.max(1,Math.min(500,a.length==6?Integer.parseInt(a[4]):100));
  try(AutoCloseable d=(AutoCloseable)make("store.NIOFSDirectory",types(Path.class),Path.of(a[0]));AutoCloseable r=(AutoCloseable)call("index.DirectoryReader",null,"open",types(c("store.Directory")),d)){
   Object s=make("search.IndexSearcher",types(c("index.IndexReader")),r), b=make("search.BooleanQuery$Builder",types());
   add(b,textQuery(a[3],a[1]),"MUST");if(!a[2].isEmpty())add(b,scopeFilter(Path.of(a[2])),"FILTER");if(!a[5].trim().isEmpty())add(b,textQuery(a[5],"any"),"MUST_NOT");Object q=finish(b);
   int count=(Integer)call("search.IndexSearcher",s,"count",types(c("search.Query")),q);System.out.println("TOTAL\t"+count);
   Object hits=call("search.IndexSearcher",s,"search",types(c("search.Query"),int.class),q,limit),stored=call("index.IndexReader",r,"storedFields",types());
   for(Object hit:(Object[])c("search.TopDocs").getField("scoreDocs").get(hits)){int n=c("search.ScoreDoc").getField("doc").getInt(hit);Object doc=call("index.StoredFields",stored,"document",types(int.class),n);String id=get(doc,"id");if(id!=null&&id.matches("[0-9]+-[0-9]+"))System.out.println(id+"\t"+enc(get(doc,"body"))+"\t");}
  }
 }
}
