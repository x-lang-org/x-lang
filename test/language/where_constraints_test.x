interface Ordered {
}

interface Printable {
    function show(self) -> string,
}

record PrintableImpl {
    name: string,
    function show(self) -> string { return self.name }
}

function maximum<T>(a: T, b: T) -> T where T: integer {
    if a >= b then { return a }
    return b
}

function min3<T>(a: T, b: T, c: T) -> T where T: integer {
    let m = maximum(a, b)
    if m <= c then { return m }
    return c
}

function max_ordered<T>(a: T, b: T) -> T where T: Ordered {
    if a >= b then { return a }
    return b
}

function show_it<T>(x: T) -> string where T: Printable {
    return "ok"
}

function max2<T>(a: T, b: T) -> T {
    if a >= b then { return a }
    return b
}

record Pair<T> where T: integer {
    first: T,
    second: T,
}

function main() {
    print(maximum(3, 7))
    print(min3(9, 4, 6))
    print(max_ordered(10, 4))
    print(show_it(PrintableImpl(name: "hi")))
    print(max2(2, 5))
    let p = Pair(first: 1, second: 2)
    print(p.first + p.second)
}
