// X 0.0.1 — test/fixedbugs/issue43551.dir/a.x
module a

export struct S {
    a_field: Key,
}

export function (s: S).a() -> Key {
    return s.a_field
}

export struct Key {
    key: int64,
}
