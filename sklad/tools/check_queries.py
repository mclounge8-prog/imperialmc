"""
Проверка логики запросов без Access: те же данные кладем в SQLite, запросы слегка
переводим с диалекта Access (Nz, Left, &, TOP, Like "*") и смотрим, что получается.
Результаты выборок складываются в results.json: из них потом берутся примеры для записки.
"""
import csv, json, re, sqlite3, sys
from collections import OrderedDict, defaultdict
from pathlib import Path

root = Path(__file__).resolve().parent.parent
data = root / "tools" / "data"
con = sqlite3.connect(":memory:")

schema = {
    "Категории_товаров": ["КодКатегории INTEGER PRIMARY KEY", "НазваниеКатегории TEXT"],
    "Должности": ["КодДолжности INTEGER PRIMARY KEY", "НазваниеДолжности TEXT"],
    "Сотрудники": ["КодСотрудника INTEGER PRIMARY KEY", "Фамилия TEXT", "Имя TEXT", "Отчество TEXT", "Телефон TEXT", "КодДолжности INTEGER"],
    "Поставщики": ["КодПоставщика INTEGER PRIMARY KEY", "НазваниеПоставщика TEXT", "КонтактноеЛицо TEXT", "Телефон TEXT", "Город TEXT"],
    "Получатели": ["КодПолучателя INTEGER PRIMARY KEY", "НазваниеПолучателя TEXT", "Адрес TEXT", "Телефон TEXT"],
    "Товары": ["КодТовара INTEGER PRIMARY KEY", "Артикул TEXT", "НаименованиеТовара TEXT", "КодКатегории INTEGER", "ЕдиницаИзмерения TEXT", "ЗакупочнаяЦена REAL", "ОтпускнаяЦена REAL", "МинимальныйОстаток INTEGER"],
    "Приходные_накладные": ["КодПриходной INTEGER PRIMARY KEY", "НомерНакладной TEXT", "ДатаПоступления TEXT", "КодПоставщика INTEGER", "КодСотрудника INTEGER"],
    "Строки_прихода": ["КодСтрокиПрихода INTEGER PRIMARY KEY", "КодПриходной INTEGER", "КодТовара INTEGER", "Количество INTEGER", "ЦенаЗакупки REAL"],
    "Расходные_накладные": ["КодРасходной INTEGER PRIMARY KEY", "НомерНакладной TEXT", "ДатаОтпуска TEXT", "КодПолучателя INTEGER", "КодСотрудника INTEGER"],
    "Строки_расхода": ["КодСтрокиРасхода INTEGER PRIMARY KEY", "КодРасходной INTEGER", "КодТовара INTEGER", "Количество INTEGER", "ЦенаОтпуска REAL"],
}
for table, cols in schema.items():
    con.execute(f"CREATE TABLE {table} ({', '.join(cols)})")
    with open(data / f"{table}.csv", encoding="utf-8") as f:
        rows = list(csv.reader(f, delimiter=";"))[1:]
    con.executemany(f"INSERT INTO {table} VALUES (NULL, {', '.join('?' * (len(cols) - 1))})", rows)

def translate(sql, params=None):
    sql = re.sub(r"^PARAMETERS[^;]*;\s*", "", sql.strip(), flags=re.S)
    sql = sql.rstrip(";")
    sql = re.sub(r"\bNz\(", "COALESCE(", sql)
    sql = re.sub(r"\bLeft\(", "substr_left(", sql)
    sql = sql.replace("&", "||")
    sql = re.sub(r'"([^"]*)"', r"'\1'", sql)
    sql = re.sub(r"Like '\*' \|\| (\[[^\]]+\]) \|\| '\*'", r"LIKE '%' || \1 || '%'", sql)
    m = re.match(r"(\s*SELECT)\s+TOP\s+(\d+)\s+(.*)", sql, flags=re.S)
    if m:
        sql = f"{m.group(1)} {m.group(3)} LIMIT {m.group(2)}"
    m = re.search(r"\bINTO\s+(\w+)\s+FROM", sql)
    if m:
        sql = "CREATE TABLE " + m.group(1) + " AS " + re.sub(r"\bINTO\s+\w+\s+FROM", "FROM", sql)
    for k, v in (params or {}).items():
        sql = sql.replace(f"[{k}]", repr(v) if isinstance(v, str) else str(v))
    return sql

con.create_function("substr_left", 2, lambda s, n: s[:n])

files = sorted((root / "sql").glob("*.sql"))
results = OrderedDict()
kinds = {}
for path in files:
    name = path.stem.split(" ", 1)[1]
    sql = path.read_text(encoding="utf-8")
    if name.startswith(("Добавление", "Обновление", "Перекрестный")):
        kinds[name] = "action"
        continue
    if name.startswith(("Создание", "Удаление")):
        kinds[name] = "action"
        continue
    if name.startswith("Параметр"):
        params = {"Введите дату начала периода": "2026-10-01", "Введите дату конца периода": "2026-10-31",
                  "Введите часть названия товара": "Бумаг"}
        cur = con.execute(translate(sql, params))
        header = [d[0] for d in cur.description]
        results[name] = {"columns": header, "rows": cur.fetchall()}
        continue
    con.execute(f"CREATE VIEW {name} AS {translate(sql)}")
    cur = con.execute(f"SELECT * FROM {name}")
    header = [d[0] for d in cur.description]
    results[name] = {"columns": header, "rows": cur.fetchall()}

# перекрестный запрос считаем руками тем же смыслом
cross = con.execute("""
SELECT Кат.НазваниеКатегории, substr(Нак.ДатаОтпуска,1,7) AS М, SUM(Стр.Количество)
FROM Категории_товаров Кат JOIN Товары Тов ON Кат.КодКатегории=Тов.КодКатегории
JOIN Строки_расхода Стр ON Тов.КодТовара=Стр.КодТовара
JOIN Расходные_накладные Нак ON Стр.КодРасходной=Нак.КодРасходной
GROUP BY 1,2 ORDER BY 1,2""").fetchall()
months = ["2026-09", "2026-10", "2026-11", "2026-12"]
table = defaultdict(dict)
for cat, m, s in cross:
    table[cat][m] = s
results["Перекрестный_Отпуск_по_категориям_и_месяцам"] = {
    "columns": ["НазваниеКатегории"] + months,
    "rows": [tuple([c] + [table[c].get(m) for m in months]) for c in sorted(table)],
}

# проверки здравого смысла
stock = {r[0]: r for r in con.execute("SELECT КодТовара, Остаток, Поступило, Выдано, МинимальныйОстаток FROM Выборка_Остатки_на_складе")}
assert all(r[1] >= 0 for r in stock.values()), "есть отрицательные остатки"
assert len(stock) == 30
total_in = con.execute("SELECT SUM(Количество) FROM Строки_прихода").fetchone()[0]
total_out = con.execute("SELECT SUM(Количество) FROM Строки_расхода").fetchone()[0]
assert sum(r[1] for r in stock.values()) == total_in - total_out
low = con.execute("SELECT COUNT(*) FROM Выборка_Товары_ниже_минимума").fetchone()[0]
print("остатки сходятся: приход", total_in, "расход", total_out, "ниже минимума", low)

# действия: пробуем обновление / архив / удаление на копии данных
con.execute("UPDATE Товары SET ОтпускнаяЦена = ROUND(ОтпускнаяЦена * (1 + 10.0 / 100), 2) WHERE КодКатегории = 1")
con.execute(translate((root / "sql" / "40 Создание_Архив_товаров_без_движения.sql").read_text(encoding="utf-8")))
n_arch = con.execute("SELECT COUNT(*) FROM Архив_товаров_без_движения").fetchone()[0]
con.execute(translate((root / "sql" / "41 Удаление_Товары_без_движения.sql").read_text(encoding="utf-8")).replace("DELETE FROM Товары", "DELETE FROM Товары"))
n_left = con.execute("SELECT COUNT(*) FROM Товары").fetchone()[0]
print("архивировано", n_arch, "осталось товаров", n_left)

out = {k: {"columns": v["columns"], "rows": v["rows"]} for k, v in results.items()}
(root / "tools" / "results.json").write_text(json.dumps(out, ensure_ascii=False, default=str, indent=1), encoding="utf-8")
for name, r in results.items():
    print(f"\n## {name}  ({len(r['rows'])} строк)")
    print("   ", r["columns"])
    for row in r["rows"][:4]:
        print("   ", row)
