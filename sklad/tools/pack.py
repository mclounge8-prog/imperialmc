"""Превращает UTF-8 исходник скрипта в файл, который wscript.exe читает без искажений (UTF-16 LE с BOM, переводы строк CRLF)."""
from pathlib import Path

here = Path(__file__).resolve().parent
src = (here / "Собрать_базу_данных.src.vbs").read_text(encoding="utf-8").replace("\r\n", "\n").replace("\n", "\r\n")
(here.parent / "Собрать_базу_данных.vbs").write_bytes(b"\xff\xfe" + src.encode("utf-16-le"))
print("ok")
