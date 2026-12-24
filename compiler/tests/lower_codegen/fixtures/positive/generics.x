function identity<T>(v: T) -> T {
    return v
}
function pair_second<A, B>(first: A, second: B) -> B {
    return second
}
function call_twice<T>(f: function(T) -> T, v: T) -> T {
    return f(f(v))
}
function first<T>(items: [T]) -> T {
    return items[0]
}
record Pair<A, B> {
    first: A,
    second: B,
}
choice Box<T> {
    some(value: T),
    none,
}
function unwrap_or<T>(box: Box<T>, fallback: T) -> T {
    when box is {
        Box.some(value: v) => { return v }
        Box.none => { return fallback }
    }
    return fallback
}
function main() {
    print(string(identity(42)))
    print(identity("hello"))
    print(string(pair_second(1, "two")))
    print(string(pair_second("a", 3)))
    print(string(call_twice(identity, 5)))
    print(string(first([9, 8, 7])))
    print(first(["a", "b"]))
    let p = Pair(first: 1, second: "x")
    print(string(p.first) + p.second)
    print(string(unwrap_or(Box.some(value: 5), 0)))
    print(string(unwrap_or(Box.none, 7)))
}
