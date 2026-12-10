function f1(v: integer) -> integer {
    (v * 0x01010101) & 0xFFFFFFFF
}
function f2(v: integer) -> integer {
    ((v * 0x01010101) & 0xFFFFFFFF) >> 24
}
function main() {
    println(f1(7))
    println(f2(7))
}
