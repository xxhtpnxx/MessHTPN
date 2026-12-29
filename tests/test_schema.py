"""Nâng cấp dữ liệu v0.1 lên v0.2 bằng đúng SQL trong Sources/HTStore.m."""
import pathlib, re, sqlite3
src = (pathlib.Path(__file__).parent.parent / "Sources/HTStore.m").read_text()
def sql(name):
    body = re.search(name + r" =\n(.*?\");\n", src, re.S).group(1)
    return "".join(re.findall(r'"(.*)"', body))
v1, v2 = sql("kSchemaV1"), sql("kSchemaV2")
for old in (True, False):
    db = sqlite3.connect(":memory:")
    if old:
        db.executescript(v1)
        db.execute("INSERT INTO customers(name,phone,address,note,label,created,updated) VALUES('Lan','0912','HN','x',2,1,1)")
    db.executescript(v1 + v2)
    assert db.execute("PRAGMA user_version").fetchone()[0] == 2
    assert db.execute("SELECT count(*) FROM labels").fetchone()[0] == 5
    if old:
        assert db.execute("SELECT c.name,l.name,thread_key FROM customers c JOIN labels l ON l.id=c.label").fetchall() == [("Lan", "Đã chốt", "")]
    db.execute("INSERT INTO labels(name,rgb) VALUES('Khách sỉ',1)")
    assert db.execute("SELECT max(id) FROM labels").fetchone()[0] == 5
print("OK")
