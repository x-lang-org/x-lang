module main

export struct T {
    m: {integer: integer},
}

function main() {
    let mutable t = T { m: ({integer: integer})::new() }
    t.inc(5)
    t.inc(7)
}

export function (mutable s: &T).inc(mutable key: integer) {
    let mutable v = s.m[key]
    v += 1
    s.m[key] = v
}
