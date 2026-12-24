function identity<T>(value: T) -> T {
    return value
}

function pair<A, B>(a: A, b: B) -> (A, B) {
    return (a, b)
}

function same<T>(a: T, b: T) -> boolean where T: integer {
    return a == b
}

record Box<T> {
    value: T,
}

choice Maybe<T> {
    some(value: T),
    none,
}

function unwrap_or<T>(m: Maybe<T>, fallback: T) -> T {
    when m is {
        Maybe.some(value: v) => { return v }
        Maybe.none => { return fallback }
    }
    return fallback
}

function main() {
    print(identity(5))
    print(identity("hi"))
    let (left, right) = pair(1, "a")
    print(left)
    print(right)
    let b = Box(value: 9)
    print(b.value)
    print(unwrap_or(Maybe.some(value: 4), 0))
    print(unwrap_or(Maybe.none, 7))
    print(same(2, 2))
}
