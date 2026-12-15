module b

let mutable q: integer

export function top(mutable x: integer) -> integer {
    q += 1
    if q != x {
        return 3
    }
    return 4
}

export function ooo(mutable x: integer) -> integer {
    defer function() {
        q += x & 7
    }()
    return top(x + 1)
}
