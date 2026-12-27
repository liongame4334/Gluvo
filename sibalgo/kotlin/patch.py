"""Java'ya ozgu birkac satiri saf Kotlin yapar; baska hicbir seye dokunmaz."""
import re
import sys

src = open(sys.argv[1], encoding="utf-8").read()


def sub(pattern, repl, expected):
    global src
    src, n = re.subn(pattern, repl, src)
    if n != expected:
        sys.exit(f"patch: {pattern!r} icin {expected} yerine {n} eslesme")


sub(r"Integer\.compareUnsigned\(", "cmpU(", 6)
sub(r"java\.lang\.Long\.toUnsignedString\(value\)\.toDouble\(\)", "value.toULong().toDouble()", 1)
sub(r"Math\.pow\((\w+), ([\d.]+)\)", r"\1.pow(\2)", 8)
sub(r'"%016x"\.format\(hash\)', "hash.toULong().toString(16).padStart(16, '0')", 1)
sub(r"(?m)^(package .*)$", r"\1\n\nimport kotlin.math.pow", 1)
src += "\nprivate fun cmpU(a: Int, b: Int): Int = a.toUInt().compareTo(b.toUInt())\n"
open(sys.argv[2], "w", encoding="utf-8").write(src)
