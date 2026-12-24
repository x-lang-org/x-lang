function trace(tag: string, v: integer = 1) -> integer {
    print(tag + "=" + string(v))
    return v
}
function defaults(a: integer = trace("d-a", 10), b: integer = trace("d-b", a + 1), c: integer = trace("d-c", b + 1)) -> integer {
    return a * 100 + b * 10 + c
}
function combine(a: integer, b: integer = 5, c: integer = 7) -> integer {
    return a * 100 + b * 10 + c
}
function main() {
    print("call1: " + string(defaults()))
    print("call2: " + string(defaults(2)))
    print("call3: " + string(defaults(c: 9)))
    print("combine: " + string(combine(1, c: 3)))
    print("combine2: " + string(combine(b: 2, a: 4)))
    print("combine3: " + string(combine(1, 2, 3)))
}
