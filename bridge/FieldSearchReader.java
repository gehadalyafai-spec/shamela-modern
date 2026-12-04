import java.nio.file.*;
import java.util.*;
import java.util.regex.*;
public class FieldSearchReader extends ScopedReader {
 static Object footQuery(String text,String mode)throws Exception{
  List<String> tokens=new ArrayList<>();Matcher m=Pattern.compile("[\\p{L}\\p{N}]+").matcher(normalize(text));
  while(m.find()){String t=m.group();tokens.add(t.equals("ابن")?"بن":t);}
  if(tokens.isEmpty()||tokens.size()>30)throw new IllegalArgumentException("Enter 1 to 30 words");
  if(mode.equals("phrase")){Object b=make("search.PhraseQuery$Builder",types());for(String t:tokens)call("search.PhraseQuery$Builder",b,"add",types(c("index.Term")),term("foot",t));return call("search.PhraseQuery$Builder",b,"build",types());}
  Object b=make("search.BooleanQuery$Builder",types());for(String t:tokens)add(b,tq("foot",t),mode.equals("any")?"SHOULD":"MUST");return finish(b);
 }
 static Object either(Object body,Object foot)throws Exception{
  Object b=make("search.BooleanQuery$Builder",types());add(b,body,"SHOULD");add(b,foot,"SHOULD");return finish(b);
 }
 static boolean matches(Object s,Object q,int n)throws Exception{
  Object e=call("search.IndexSearcher",s,"explain",types(c("search.Query"),int.class),q,n);
  return (Boolean)call("search.Explanation",e,"isMatch",types());
 }
 public static void main(String[] a)throws Exception{
  if(a.length!=8||!Set.of("foot","both").contains(a[6])||!Set.of("all","books","exact").contains(a[7])||!Set.of("phrase","all","any").contains(a[1]))throw new IllegalArgumentException("Invalid field search arguments");
  Set<String> allowed=new HashSet<>();Object filter=null;
  if(a[7].equals("exact")){
   List<String> ids=Files.readAllLines(Path.of(a[2]));if(ids.isEmpty()||ids.size()>250000)throw new IllegalArgumentException("Invalid exact scope size");List<Object> terms=new ArrayList<>();
   for(String id:ids){if(!id.matches("[1-9][0-9]*-[1-9][0-9]*")||!allowed.add(id))throw new IllegalArgumentException("Invalid or duplicate scope ID");terms.add(make("util.BytesRef",types(CharSequence.class),id));}
   filter=make("search.TermInSetQuery",types(String.class,Collection.class),"id",terms);
  }else if(a[7].equals("books")){filter=scopeFilter(Path.of(a[2]));allowed.addAll(Files.readAllLines(Path.of(a[2])));}
  boolean both=a[6].equals("both");Object foot=footQuery(a[3],a[1]),body=both?textQuery(a[3],a[1]):null;
  Object b=make("search.BooleanQuery$Builder",types());add(b,both?either(body,foot):foot,"MUST");if(filter!=null)add(b,filter,"FILTER");
  if(!a[5].trim().isEmpty()){Object excluded=footQuery(a[5],"any");add(b,both?either(textQuery(a[5],"any"),excluded):excluded,"MUST_NOT");}
  Object q=finish(b);int limit=Math.max(1,Math.min(500,Integer.parseInt(a[4])));
  try(AutoCloseable d=(AutoCloseable)make("store.NIOFSDirectory",types(Path.class),Path.of(a[0]));AutoCloseable r=(AutoCloseable)call("index.DirectoryReader",null,"open",types(c("store.Directory")),d)){
   Object s=make("search.IndexSearcher",types(c("index.IndexReader")),r);int count=(Integer)call("search.IndexSearcher",s,"count",types(c("search.Query")),q);System.out.println("TOTAL\t"+count);
   Object hits=call("search.IndexSearcher",s,"search",types(c("search.Query"),int.class),q,limit),stored=call("index.IndexReader",r,"storedFields",types());
   for(Object hit:(Object[])c("search.TopDocs").getField("scoreDocs").get(hits)){
    int n=c("search.ScoreDoc").getField("doc").getInt(hit);Object doc=call("index.StoredFields",stored,"document",types(int.class),n);String id=get(doc,"id");
    if(id==null||!id.matches("[1-9][0-9]*-[1-9][0-9]*")||(a[7].equals("exact")&&!allowed.contains(id))||(a[7].equals("books")&&!allowed.contains(id.split("-")[0]))||(Integer)call("search.IndexSearcher",s,"count",types(c("search.Query")),tq("id",id))!=1)throw new IllegalStateException("Invalid or nonunique source ID: "+id);
    boolean bm=both&&matches(s,body,n),fm=!both||matches(s,foot,n);if(!bm&&!fm)throw new IllegalStateException("No matching field: "+id);
    System.out.println(id+"\t"+(bm?(fm?"both":"body"):"foot")+"\t"+enc(bm?get(doc,"body"):"")+"\t"+enc(fm?get(doc,"foot"):""));
   }
  }
 }
}
