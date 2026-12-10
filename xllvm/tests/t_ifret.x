function f(neg: integer) -> integer {
    let mut v = 5
    v = v + 1
    if neg == 1 { 0 - v } else { v }
}
function g(x: integer) -> integer {
    let mut v = 0
    while v < 3 { v = v + x }
    if x == 9 { 0 - v } else { v }
}
function main() {
    println(f(0))
    println(f(2))
    println(g(2))
    println(g(9))
}
