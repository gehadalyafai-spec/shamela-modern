import java.nio.file.*;
import java.util.*;
import java.util.regex.*;

/** Read-only direct index cursor, with optional Lucene phrase slop. */
public class CursorReader extends FieldSearchReader {
 static Object nearQuery(String field,String text,int slop)throws Exception {
  List<String> tokens=new ArrayList<>();Matcher m=Pattern.compile("[\\p{L}\\p{N}]+").matcher(normalize(text));
  while(m.find()){String t=m.group();tokens.add(t.equals("ابن")?"بن":t);}
  if(tokens.size()<2||tokens.size()>30||slop<1||slop>20)throw new IllegalArgumentException("Proximity requires 2 to 30 words and slop 1 to 20");
  Object b=make("search.PhraseQuery$Builder",types());
  call("search.PhraseQuery$Builder",b,"setSlop",types(int.class),slop);
  for(String t:tokens)call("search.PhraseQuery$Builder",b,"add",types(c("index.Term")),term(field,t));
  return call("search.PhraseQuery$Builder",b,"build",types());
 }
 public static void main(String[] a) throws Exception {
  if(a.length!=11 || !Set.of("phrase","all","any","near").contains(a[1]) || !Set.of("body","foot","both").contains(a[6]) || !Set.of("all","books").contains(a[7])) throw new IllegalArgumentException("Invalid cursor arguments");
  int limit=Integer.parseInt(a[4]),slop=Integer.parseInt(a[10]); if(limit<1||limit>100)throw new IllegalArgumentException("Invalid page size");
  boolean bodyEnabled=!a[6].equals("foot"),footEnabled=!a[6].equals("body"),near=a[1].equals("near");
  Object body=bodyEnabled?(near?nearQuery("body",a[3],slop):textQuery(a[3],a[1])):null,foot=footEnabled?(near?nearQuery("foot",a[3],slop):footQuery(a[3],a[1])):null;
  Object b=make("search.BooleanQuery$Builder",types()); add(b,bodyEnabled&&footEnabled?either(body,foot):bodyEnabled?body:foot,"MUST");
  Set<String> books=new HashSet<>();
  if(a[7].equals("books")){books.addAll(Files.readAllLines(Path.of(a[2])));add(b,scopeFilter(Path.of(a[2])),"FILTER");}
  if(!a[5].trim().isEmpty())add(b,bodyEnabled&&footEnabled?either(textQuery(a[5],"any"),footQuery(a[5],"any")):bodyEnabled?textQuery(a[5],"any"):footQuery(a[5],"any"),"MUST_NOT");
  Object query=finish(b);
  try(AutoCloseable d=(AutoCloseable)make("store.NIOFSDirectory",types(Path.class),Path.of(a[0])); AutoCloseable r=(AutoCloseable)call("index.DirectoryReader",null,"open",types(c("store.Directory")),d)){
   long version=(Long)call("index.DirectoryReader",r,"getVersion",types());
   Object after=null;
   if(!a[8].isEmpty()){
    if(!Long.toString(version).equals(a[9]))throw new IllegalStateException("Index version changed; restart query");
    String[] cursor=a[8].split(":",-1);if(cursor.length!=2)throw new IllegalArgumentException("Invalid cursor");
    int doc=Integer.parseInt(cursor[0]);float score=Float.intBitsToFloat(Integer.parseUnsignedInt(cursor[1],16));
    if(doc<0||!Float.isFinite(score))throw new IllegalArgumentException("Invalid cursor values");
    after=make("search.ScoreDoc",types(int.class,float.class),doc,score);
   }else if(!a[9].isEmpty()&&!Long.toString(version).equals(a[9]))throw new IllegalStateException("Index version changed; restart query");
   Object s=make("search.IndexSearcher",types(c("index.IndexReader")),r);
   int count=(Integer)call("search.IndexSearcher",s,"count",types(c("search.Query")),query);
   Object hits=call("search.IndexSearcher",s,"searchAfter",types(c("search.ScoreDoc"),c("search.Query"),int.class),after,query,limit);
   Object stored=call("index.IndexReader",r,"storedFields",types());
   Set<String> seen=new HashSet<>();String next="";
   System.out.println("TOTAL\t"+count);
   for(Object hit:(Object[])c("search.TopDocs").getField("scoreDocs").get(hits)){
    int n=c("search.ScoreDoc").getField("doc").getInt(hit);float score=c("search.ScoreDoc").getField("score").getFloat(hit);
    Object doc=call("index.StoredFields",stored,"document",types(int.class),n);String id=get(doc,"id");
    if(id==null||!id.matches("[1-9][0-9]*-[1-9][0-9]*")||!seen.add(id)||(!books.isEmpty()&&!books.contains(id.split("-")[0]))||(Integer)call("search.IndexSearcher",s,"count",types(c("search.Query")),tq("id",id))!=1)throw new IllegalStateException("Invalid or nonunique source ID: "+id);
    boolean bm=bodyEnabled&&(!footEnabled||matches(s,body,n)),fm=footEnabled&&(!bodyEnabled||matches(s,foot,n));
    if(!bm&&!fm)throw new IllegalStateException("No matching field: "+id);
    System.out.println(id+"\t"+(bm?(fm?"both":"body"):"foot")+"\t"+enc(bm?get(doc,"body"):"")+"\t"+enc(fm?get(doc,"foot"):""));
    next=n+":"+Integer.toHexString(Float.floatToIntBits(score));
   }
   System.out.println("CURSOR\t"+version+"\t"+next);
  }
 }
}
