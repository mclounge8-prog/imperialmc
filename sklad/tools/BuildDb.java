import com.healthmarketscience.jackcess.*;
import com.healthmarketscience.jackcess.util.*;

import java.io.File;
import java.math.BigDecimal;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.*;

/**
 * Собирает заготовку базы данных «Складской учет»: таблицы, связи и данные.
 * Запросы, формы и отчеты Access строит отдельно (скрипт Собрать_базу_данных.vbs).
 */
public class BuildDb {

    static Database db;
    static Path dataDir;

    public static void main(String[] args) throws Exception {
        File out = new File(args[0]);
        dataDir = Path.of(args[1]);
        if (out.exists()) out.delete();
        db = new DatabaseBuilder(out).setFileFormat(Database.FileFormat.V2010).create();

        createTables();
        createRelationships();
        fillTables();
        db.close();
        System.out.println("Готово: " + out);
    }

    // ---------------------------------------------------------------- таблицы

    static ColumnBuilder key(String name) {
        return new ColumnBuilder(name, DataType.LONG).setAutoNumber(true);
    }

    static ColumnBuilder text(String name, int length) {
        return new ColumnBuilder(name, DataType.TEXT).setLengthInUnits(length);
    }

    static ColumnBuilder number(String name) {
        return new ColumnBuilder(name, DataType.LONG);
    }

    static ColumnBuilder money(String name) {
        return new ColumnBuilder(name, DataType.MONEY);
    }

    static ColumnBuilder day(String name) {
        return new ColumnBuilder(name, DataType.SHORT_DATE_TIME);
    }

    static void table(String name, String primaryKey, List<ColumnBuilder> columns, IndexBuilder... extra) throws Exception {
        TableBuilder tb = new TableBuilder(name);
        for (ColumnBuilder c : columns) tb.addColumn(c);
        tb.addIndex(new IndexBuilder(IndexBuilder.PRIMARY_KEY_NAME).addColumns(primaryKey).setPrimaryKey());
        for (IndexBuilder ix : extra) tb.addIndex(ix);
        tb.toTable(db);
    }

    static IndexBuilder unique(String indexName, String... columns) {
        return new IndexBuilder(indexName).addColumns(columns).setUnique();
    }

    static void createTables() throws Exception {
        table("Категории_товаров", "КодКатегории",
            List.of(key("КодКатегории"), text("НазваниеКатегории", 50)),
            unique("УникальноеНазваниеКатегории", "НазваниеКатегории"));

        table("Должности", "КодДолжности",
            List.of(key("КодДолжности"), text("НазваниеДолжности", 50)),
            unique("УникальноеНазваниеДолжности", "НазваниеДолжности"));

        table("Сотрудники", "КодСотрудника",
            List.of(key("КодСотрудника"), text("Фамилия", 30), text("Имя", 30), text("Отчество", 30),
                text("Телефон", 25), number("КодДолжности")));

        table("Поставщики", "КодПоставщика",
            List.of(key("КодПоставщика"), text("НазваниеПоставщика", 80), text("КонтактноеЛицо", 60),
                text("Телефон", 25), text("Город", 40)),
            unique("УникальноеНазваниеПоставщика", "НазваниеПоставщика"));

        table("Получатели", "КодПолучателя",
            List.of(key("КодПолучателя"), text("НазваниеПолучателя", 80), text("Адрес", 100), text("Телефон", 25)),
            unique("УникальноеНазваниеПолучателя", "НазваниеПолучателя"));

        table("Товары", "КодТовара",
            List.of(key("КодТовара"), text("Артикул", 15), text("НаименованиеТовара", 80), number("КодКатегории"),
                text("ЕдиницаИзмерения", 10), money("ЗакупочнаяЦена"), money("ОтпускнаяЦена"), number("МинимальныйОстаток")),
            unique("УникальныйАртикул", "Артикул"));

        table("Приходные_накладные", "КодПриходной",
            List.of(key("КодПриходной"), text("НомерНакладной", 20), day("ДатаПоступления"),
                number("КодПоставщика"), number("КодСотрудника")),
            unique("УникальныйНомерПриходной", "НомерНакладной"));

        table("Строки_прихода", "КодСтрокиПрихода",
            List.of(key("КодСтрокиПрихода"), number("КодПриходной"), number("КодТовара"),
                number("Количество"), money("ЦенаЗакупки")),
            unique("ОдинТоварВНакладнойПрихода", "КодПриходной", "КодТовара"));

        table("Расходные_накладные", "КодРасходной",
            List.of(key("КодРасходной"), text("НомерНакладной", 20), day("ДатаОтпуска"),
                number("КодПолучателя"), number("КодСотрудника")),
            unique("УникальныйНомерРасходной", "НомерНакладной"));

        table("Строки_расхода", "КодСтрокиРасхода",
            List.of(key("КодСтрокиРасхода"), number("КодРасходной"), number("КодТовара"),
                number("Количество"), money("ЦенаОтпуска")),
            unique("ОдинТоварВНакладнойРасхода", "КодРасходной", "КодТовара"));

        describeFields();
    }

    /** Подписи полей (их видно в таблицах и запросах), обязательность и условия на значения. */
    static void describeFields() throws Exception {
        caption("Категории_товаров", "КодКатегории", "Код категории", false, null, null);
        caption("Категории_товаров", "НазваниеКатегории", "Название категории", true, null, null);

        caption("Должности", "КодДолжности", "Код должности", false, null, null);
        caption("Должности", "НазваниеДолжности", "Название должности", true, null, null);

        caption("Сотрудники", "КодСотрудника", "Код сотрудника", false, null, null);
        caption("Сотрудники", "Фамилия", "Фамилия", true, null, null);
        caption("Сотрудники", "Имя", "Имя", true, null, null);
        caption("Сотрудники", "Отчество", "Отчество", false, null, null);
        caption("Сотрудники", "Телефон", "Телефон", true, null, null);
        caption("Сотрудники", "КодДолжности", "Должность", true, null, null);

        caption("Поставщики", "КодПоставщика", "Код поставщика", false, null, null);
        caption("Поставщики", "НазваниеПоставщика", "Название поставщика", true, null, null);
        caption("Поставщики", "КонтактноеЛицо", "Контактное лицо", true, null, null);
        caption("Поставщики", "Телефон", "Телефон", true, null, null);
        caption("Поставщики", "Город", "Город", true, null, null);

        caption("Получатели", "КодПолучателя", "Код получателя", false, null, null);
        caption("Получатели", "НазваниеПолучателя", "Название получателя", true, null, null);
        caption("Получатели", "Адрес", "Адрес", true, null, null);
        caption("Получатели", "Телефон", "Телефон", true, null, null);

        caption("Товары", "КодТовара", "Код товара", false, null, null);
        caption("Товары", "Артикул", "Артикул", true, null, null);
        caption("Товары", "НаименованиеТовара", "Наименование товара", true, null, null);
        caption("Товары", "КодКатегории", "Категория", true, null, null);
        caption("Товары", "ЕдиницаИзмерения", "Единица измерения", true, null, null);
        caption("Товары", "ЗакупочнаяЦена", "Закупочная цена", true, ">=0", "Цена не может быть отрицательной");
        caption("Товары", "ОтпускнаяЦена", "Отпускная цена", true, ">=0", "Цена не может быть отрицательной");
        caption("Товары", "МинимальныйОстаток", "Минимальный остаток", true, ">=0", "Остаток не может быть отрицательным");

        caption("Приходные_накладные", "КодПриходной", "Код приходной накладной", false, null, null);
        caption("Приходные_накладные", "НомерНакладной", "Номер накладной", true, null, null);
        caption("Приходные_накладные", "ДатаПоступления", "Дата поступления", true, null, null);
        caption("Приходные_накладные", "КодПоставщика", "Поставщик", true, null, null);
        caption("Приходные_накладные", "КодСотрудника", "Принял сотрудник", true, null, null);

        caption("Строки_прихода", "КодСтрокиПрихода", "Код строки", false, null, null);
        caption("Строки_прихода", "КодПриходной", "Приходная накладная", true, null, null);
        caption("Строки_прихода", "КодТовара", "Товар", true, null, null);
        caption("Строки_прихода", "Количество", "Количество", true, ">0", "Количество должно быть больше нуля");
        caption("Строки_прихода", "ЦенаЗакупки", "Цена закупки", true, ">=0", "Цена не может быть отрицательной");

        caption("Расходные_накладные", "КодРасходной", "Код расходной накладной", false, null, null);
        caption("Расходные_накладные", "НомерНакладной", "Номер накладной", true, null, null);
        caption("Расходные_накладные", "ДатаОтпуска", "Дата отпуска", true, null, null);
        caption("Расходные_накладные", "КодПолучателя", "Получатель", true, null, null);
        caption("Расходные_накладные", "КодСотрудника", "Отпустил сотрудник", true, null, null);

        caption("Строки_расхода", "КодСтрокиРасхода", "Код строки", false, null, null);
        caption("Строки_расхода", "КодРасходной", "Расходная накладная", true, null, null);
        caption("Строки_расхода", "КодТовара", "Товар", true, null, null);
        caption("Строки_расхода", "Количество", "Количество", true, ">0", "Количество должно быть больше нуля");
        caption("Строки_расхода", "ЦенаОтпуска", "Цена отпуска", true, ">=0", "Цена не может быть отрицательной");
    }

    static void caption(String table, String column, String caption, boolean required, String rule, String ruleText) throws Exception {
        Column c = db.getTable(table).getColumn(column);
        PropertyMap props = c.getProperties();
        props.put("Caption", caption);
        if (required) props.put("Required", true);
        if (rule != null) {
            props.put("ValidationRule", rule);
            props.put("ValidationText", ruleText);
        }
        props.save();
    }

    // ---------------------------------------------------------------- связи

    static void link(String parent, String parentKey, String child, String childKey, boolean cascadeDelete) throws Exception {
        RelationshipBuilder rb = new RelationshipBuilder(parent, child)
            .addColumns(parentKey, childKey)
            .setReferentialIntegrity()
            .setCascadeUpdates();
        if (cascadeDelete) rb.setCascadeDeletes();
        rb.toRelationship(db);
    }

    static void createRelationships() throws Exception {
        link("Категории_товаров", "КодКатегории", "Товары", "КодКатегории", false);
        link("Должности", "КодДолжности", "Сотрудники", "КодДолжности", false);
        link("Поставщики", "КодПоставщика", "Приходные_накладные", "КодПоставщика", false);
        link("Сотрудники", "КодСотрудника", "Приходные_накладные", "КодСотрудника", false);
        link("Получатели", "КодПолучателя", "Расходные_накладные", "КодПолучателя", false);
        link("Сотрудники", "КодСотрудника", "Расходные_накладные", "КодСотрудника", false);
        // строки накладной не живут без самой накладной, поэтому при ее удалении они удаляются вместе с ней
        link("Приходные_накладные", "КодПриходной", "Строки_прихода", "КодПриходной", true);
        link("Расходные_накладные", "КодРасходной", "Строки_расхода", "КодРасходной", true);
        // а вот товар с историей удалить нельзя: так не пропадут данные о движении
        link("Товары", "КодТовара", "Строки_прихода", "КодТовара", false);
        link("Товары", "КодТовара", "Строки_расхода", "КодТовара", false);
    }

    // ---------------------------------------------------------------- данные

    static List<String[]> read(String name) throws Exception {
        List<String> lines = Files.readAllLines(dataDir.resolve(name + ".csv"), StandardCharsets.UTF_8);
        List<String[]> rows = new ArrayList<>();
        for (int i = 1; i < lines.size(); i++) {
            if (lines.get(i).isBlank()) continue;
            rows.add(lines.get(i).split(";", -1));
        }
        return rows;
    }

    static LocalDateTime date(String iso) {
        return LocalDate.parse(iso).atStartOfDay();
    }

    static void fillTables() throws Exception {
        Table t = db.getTable("Категории_товаров");
        for (String[] r : read("Категории_товаров")) t.addRow(Column.AUTO_NUMBER, r[0]);

        t = db.getTable("Должности");
        for (String[] r : read("Должности")) t.addRow(Column.AUTO_NUMBER, r[0]);

        t = db.getTable("Сотрудники");
        for (String[] r : read("Сотрудники")) t.addRow(Column.AUTO_NUMBER, r[0], r[1], r[2], r[3], Integer.parseInt(r[4]));

        t = db.getTable("Поставщики");
        for (String[] r : read("Поставщики")) t.addRow(Column.AUTO_NUMBER, r[0], r[1], r[2], r[3]);

        t = db.getTable("Получатели");
        for (String[] r : read("Получатели")) t.addRow(Column.AUTO_NUMBER, r[0], r[1], r[2]);

        t = db.getTable("Товары");
        for (String[] r : read("Товары")) {
            t.addRow(Column.AUTO_NUMBER, r[0], r[1], Integer.parseInt(r[2]), r[3],
                new BigDecimal(r[4]), new BigDecimal(r[5]), Integer.parseInt(r[6]));
        }

        t = db.getTable("Приходные_накладные");
        for (String[] r : read("Приходные_накладные")) {
            t.addRow(Column.AUTO_NUMBER, r[0], date(r[1]), Integer.parseInt(r[2]), Integer.parseInt(r[3]));
        }

        t = db.getTable("Строки_прихода");
        for (String[] r : read("Строки_прихода")) {
            t.addRow(Column.AUTO_NUMBER, Integer.parseInt(r[0]), Integer.parseInt(r[1]),
                Integer.parseInt(r[2]), new BigDecimal(r[3]));
        }

        t = db.getTable("Расходные_накладные");
        for (String[] r : read("Расходные_накладные")) {
            t.addRow(Column.AUTO_NUMBER, r[0], date(r[1]), Integer.parseInt(r[2]), Integer.parseInt(r[3]));
        }

        t = db.getTable("Строки_расхода");
        for (String[] r : read("Строки_расхода")) {
            t.addRow(Column.AUTO_NUMBER, Integer.parseInt(r[0]), Integer.parseInt(r[1]),
                Integer.parseInt(r[2]), new BigDecimal(r[3]));
        }
    }
}
