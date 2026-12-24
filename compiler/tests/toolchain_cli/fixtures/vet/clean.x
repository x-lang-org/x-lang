function add(a: integer, b: integer) -> integer {
    return a + b
}

function main() {
    let x = (1 + 2) << 3
    let y = (7 & 3) == 1
    let z = (true and false) or true
    let w = 1 < 2
    print(string(x))
    print(string(y))
    print(string(z))
    print(string(w))
}
