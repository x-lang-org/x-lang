module foo

function f(mutable m: integer, mutable n: integer) -> integer {
    let mutable a = g(n)
    let mutable b = g(m)
    return a + b
}

function g(mutable x: integer) -> integer {
    let mutable y = h(x + 1)
    let mutable z = h(x - 1)
    return y + z
}

function h(mutable x: integer) -> integer {
    return x * x
}
