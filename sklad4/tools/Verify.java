import com.healthmarketscience.jackcess.*;
import java.io.File;

public class Verify {
    public static void main(String[] a) throws Exception {
        try (Database db = new DatabaseBuilder(new File(a[0])).setReadOnly(true).open()) {
            System.out.println("связей: " + db.getRelationships().size());
            for (Relationship r : db.getRelationships()) {
                System.out.println("  " + r.getFromTable().getName() + " -> " + r.getToTable().getName()
                    + " RI=" + r.hasReferentialIntegrity() + " cascadeDel=" + r.cascadeDeletes() + " cascadeUpd=" + r.cascadeUpdates());
            }
            for (String t : new String[]{"Товары", "Строки_расхода"}) {
                Table tb = db.getTable(t);
                for (Column c : tb.getColumns()) {
                    PropertyMap pm = c.getProperties();
                    System.out.println(t + "." + c.getName() + " caption=" + pm.getValue("Caption")
                        + " required=" + pm.getValue("Required") + " rule=" + pm.getValue("ValidationRule"));
                }
                for (Index ix : tb.getIndexes()) System.out.println("  индекс " + ix.getName() + " unique=" + ix.isUnique() + " pk=" + ix.isPrimaryKey());
            }
            Table t = db.getTable("Товары");
            Row r = t.iterator().next();
            System.out.println(r);
        }
    }
}
