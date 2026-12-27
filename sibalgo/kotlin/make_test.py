"""JugglucoNG'nin test kayitlarini (resmi V116A ciktilari) bir Kotlin testine cevirir."""
import sys

rows = [l.split(",") for l in open(sys.argv[1]).read().split()[1:]]
chunks = [rows[i:i + 40] for i in range(0, len(rows), 40)]
out = ["import tk.glucodata.drivers.sibionics.StockAlgorithm",
       "import tk.glucodata.drivers.sibionics.v116a.SibionicsExactV116ACore", ""]
for n, chunk in enumerate(chunks):
    body = ", ".join(f"floatArrayOf({r[0]}f, {r[1]}f, {r[2]}f, {r[3]}f)" for r in chunk)
    out.append(f"private fun rows{n}() = listOf({body})")
out.append("""
fun main() {
    val rows = %s
    val core = SibionicsExactV116ACore(1.44f)
    var shown = 0
    for (r in rows) {
        val index = r[0].toInt()
        val actual = core.process(r[1], r[2], index)
        if (r[3] == 0f) check(actual == null) { "beklenmeyen deger: $index -> $actual" }
        else {
            check(actual != null && kotlin.math.abs(actual - r[3]) < 0.0001f) { "fark: $index $actual != ${r[3]}" }
            shown++
        }
    }
    val wrapper = StockAlgorithm(1.44f)
    val values = rows.associate { it[0].toInt() to wrapper.process(it[1], it[2], it[0].toInt(), false) }
    for ((i, v) in listOf(80 to 4.0f, 81 to 3.9f, 84 to 3.7f, 85 to 3.8f)) {
        check(kotlin.math.abs(values.getValue(i) - v) < 0.0001f) { "sarmalayici farki: $i ${values[i]} != $v" }
    }
    println("TEST TAMAM: ${rows.size} kayit, $shown resmi deger birebir ayni")
}""" % " + ".join(f"rows{n}()" for n in range(len(chunks))))
open(sys.argv[2], "w").write("\n".join(out) + "\n")
