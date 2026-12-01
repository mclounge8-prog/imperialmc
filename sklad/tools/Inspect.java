import com.healthmarketscience.jackcess.*;
import com.healthmarketscience.jackcess.query.Query;
import java.io.File;
import java.util.*;

public class Inspect {
    public static void main(String[] a) throws Exception {
        try (Database db = new DatabaseBuilder(new File(a[0])).setReadOnly(true).open()) {
            System.out.println("FORMAT " + db.getFileFormat());
            System.out.println("== TABLES");
            for (String t : db.getTableNames()) {
                Table tb = db.getTable(t);
                System.out.println(t + " rows=" + tb.getRowCount());
                for (Column c : tb.getColumns()) System.out.println("    " + c.getName() + " : " + c.getType() + (c.isAutoNumber() ? " (auto)" : ""));
            }
            System.out.println("== RELATIONSHIPS");
            for (Relationship r : db.getRelationships()) {
                System.out.println(r.getFromTable().getName() + "." + r.getFromColumns() + " -> " + r.getToTable().getName() + "." + r.getToColumns()
                    + " oneToOne=" + r.isOneToOne() + " ri=" + r.hasReferentialIntegrity() + " cascadeUpd=" + r.cascadeUpdates() + " cascadeDel=" + r.cascadeDeletes());
            }
            System.out.println("== QUERIES");
            for (Query q : db.getQueries()) {
                System.out.println("-- " + q.getName() + " [" + q.getType() + "]");
                System.out.println(q.toSQLString());
            }
            System.out.println("== SYSTEM OBJECTS (forms/reports/macros/modules)");
            Table sys = db.getSystemTable("MSysObjects");
            if (sys != null) {
                for (Row r : sys) {
                    Object type = r.get("Type");
                    String name = String.valueOf(r.get("Name"));
                    if (name.startsWith("MSys") || name.startsWith("~")) continue;
                    System.out.println(type + "\t" + name);
                }
            }
        }
    }
}
