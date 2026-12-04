import java.io.*;
import java.nio.file.*;
import java.nio.charset.StandardCharsets;
import java.lang.reflect.Method;
import java.util.*;

/** Read-only stored-field inventory; never emits book text. */
public final class IndexAudit {
 static Class<?> c(String name) throws Exception { return Class.forName("org.apache.lucene."+name); }
 static int bookId(String id) {
  if(id==null) return -1;
  int dash=id.indexOf('-'); if(dash<=0||dash==id.length()-1)return -1;
  for(int i=0;i<id.length();i++)if(i!=dash&&(id.charAt(i)<'0'||id.charAt(i)>'9'))return -1;
  try{int book=Integer.parseInt(id.substring(0,dash));int page=Integer.parseInt(id.substring(dash+1));return book>0&&page>0?book:-1;}catch(NumberFormatException e){return -1;}
 }
 static boolean present(String value) {
  if(value==null)return false;
  return value.codePoints().anyMatch(cp->!(cp==0xFEFF||cp==0x85||Character.isWhitespace(cp)||Character.isSpaceChar(cp)));
 }
 static int flags(String value){
  int result=0;if(value==null)return result;
  for(int i=0;i<value.length();){int cp=value.codePointAt(i);i+=Character.charCount(cp);
   if((cp>=0xe000&&cp<=0xf8ff)||(cp>=0xf0000&&cp<=0xffffd)||(cp>=0x100000&&cp<=0x10fffd))result|=1;
   if(cp==0xfffd)result|=2;
   if((cp>=0xfb50&&cp<=0xfdff)||(cp>=0xfe70&&cp<=0xfefc))result|=4;
   if((cp>=0x202a&&cp<=0x202e)||(cp>=0x2066&&cp<=0x2069))result|=8;
  }return result;
 }
 static void add(long[] a,String body,String foot){
  a[0]++;if(present(body))a[1]++;else if(present(foot))a[2]++;else a[3]++;
  int mask=flags(body)|flags(foot);for(int i=0;i<4;i++)if((mask&(1<<i))!=0)a[4+i]++;
  if(body==null)a[8]++;if(foot==null)a[9]++;
 }
 static void test(){long[] a=new long[10];add(a,"متن","حاشية");add(a,null,"نص\ue001");add(a," \u00a0",null);add(a,"\ufffd\ufb50\u202e","");
  if(!Arrays.equals(a,new long[]{4,2,1,1,1,1,1,1,1,1})||bookId("30100-3")!=30100||bookId("0-1")!=-1||bookId("1-2-3")!=-1||bookId("1--2")!=-1)throw new AssertionError("classification");System.out.println("IndexAudit self-test passed");}
 static void inspect(Object document,Method get,Map<Integer,long[]> byBook,long[] totals,long[] invalid, int scope)throws Exception{
  String id=(String)get.invoke(document,"id");int book=bookId(id);if(book<0||(scope>0&&book!=scope)){invalid[0]++;return;}
  String body=(String)get.invoke(document,"body"),foot=(String)get.invoke(document,"foot");
  add(byBook.computeIfAbsent(book,k->new long[10]),body,foot);add(totals,body,foot);
 }
 static void row(BufferedWriter out,String id,long[] values)throws IOException{
  out.write(id);for(long value:values){out.write('\t');out.write(Long.toString(value));}out.newLine();
 }
 public static void main(String[] args)throws Exception{
  if(args.length==1&&args[0].equals("--self-test")){test();return;}
  if(args.length!=3)throw new IllegalArgumentException("index-directory report-tsv all|book-id");
  int scope=args[2].equals("all")?0:Integer.parseInt(args[2]);if(scope<0||(!args[2].equals("all")&&scope==0))throw new IllegalArgumentException("Invalid scope");
  long start=System.nanoTime(),visited=0;long[] totals=new long[10],invalid={0};Map<Integer,long[]> books=new TreeMap<>();
  Class<?> ir=c("index.IndexReader"),sf=c("index.StoredFields"),doc=c("document.Document");
  Method get=doc.getMethod("get",String.class),read=sf.getMethod("document",int.class,Set.class);
  Set<String> fields=Set.of("id","body","foot");
  try(AutoCloseable dir=(AutoCloseable)c("store.NIOFSDirectory").getConstructor(Path.class).newInstance(Path.of(args[0]));AutoCloseable reader=(AutoCloseable)c("index.DirectoryReader").getMethod("open",c("store.Directory")).invoke(null,dir)){
   int live=(Integer)ir.getMethod("numDocs").invoke(reader),max=(Integer)ir.getMethod("maxDoc").invoke(reader);
   if(scope>0){
    Class<?> searcherType=c("search.IndexSearcher"),queryType=c("search.Query"),termType=c("index.Term");
    Object searcher=searcherType.getConstructor(ir).newInstance(reader),term=termType.getConstructor(String.class,String.class).newInstance("id",scope+"-");
    Object query=c("search.PrefixQuery").getConstructor(termType).newInstance(term);
    int count=(Integer)searcherType.getMethod("count",queryType).invoke(searcher,query);
    if(count>250000)throw new IOException("Book scope exceeds 250000 documents; use all scope");
    if(count>0){Object hits=searcherType.getMethod("search",queryType,int.class).invoke(searcher,query,count);Object[] docs=(Object[])c("search.TopDocs").getField("scoreDocs").get(hits);if(docs.length!=count)throw new IOException("Incomplete scoped hits");
     Object stored=ir.getMethod("storedFields").invoke(reader);var docId=c("search.ScoreDoc").getField("doc");
     for(Object hit:docs){inspect(read.invoke(stored,docId.getInt(hit),fields),get,books,totals,invalid,scope);visited++;}
    }
    if(visited!=count)throw new IOException("Scoped count mismatch");
   }else{
    Class<?> leaf=c("index.LeafReader"),context=c("index.LeafReaderContext"),bits=c("util.Bits");
    Method liveDocs=leaf.getMethod("getLiveDocs"),isLive=bits.getMethod("get",int.class),leafReader=context.getMethod("reader"),storedFields=ir.getMethod("storedFields"),maxDoc=ir.getMethod("maxDoc");
    for(Object ctx:(List<?>)ir.getMethod("leaves").invoke(reader)){
     Object lr=leafReader.invoke(ctx),mask=liveDocs.invoke(lr),stored=storedFields.invoke(lr);int end=(Integer)maxDoc.invoke(lr);
     for(int i=0;i<end;i++){if(mask!=null&&!(Boolean)isLive.invoke(mask,i))continue;inspect(read.invoke(stored,i,fields),get,books,totals,invalid,scope);visited++;if(visited%50000==0)System.err.printf(Locale.ROOT,"Scanned %,d / %,d live documents%n",visited,live);}
    }
    if(visited!=live)throw new IOException("Live document count mismatch");
   }
   if(totals[0]+invalid[0]!=visited)throw new IOException("Accounting mismatch");
   try(BufferedWriter out=Files.newBufferedWriter(Path.of(args[1]),StandardCharsets.UTF_8,StandardOpenOption.CREATE_NEW,StandardOpenOption.WRITE)){
    out.write("# shamela-index-inventory-v1\n# scope="+args[2]+"\n# index_live="+live+"\n# index_max="+max+"\n# visited="+visited+"\n# invalid_or_out_of_scope_stored_id="+invalid[0]+"\n# elapsed_ms="+((System.nanoTime()-start)/1000000)+"\n");
    out.write("book_id\tdocuments\tbody\tfoot_only\tempty\tprivate_use_pages\treplacement_pages\tpresentation_pages\tbidi_pages\tbody_missing\tfoot_missing\n");
    for(var entry:books.entrySet())row(out,entry.getKey().toString(),entry.getValue());row(out,"TOTAL",totals);out.write("# complete=true\n");
   }
  }
 }
}
