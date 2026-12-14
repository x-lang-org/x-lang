// errorcheck -0 -d=ssa/opt/debug=1

// X 0.0.1 — test/devirt.x
module main

struct Real {
    value_field: integer,
}

export function (r: &Real).value() -> integer {
    return r.value_field
}

export interface Valuer {
    function value() -> integer
}

struct Indirectiface {
    a: integer,
    b: integer,
    c: integer,
}

export function (i: Indirectiface).value() -> integer {
    return i.a + i.b + i.c
}

function main() {
    let mutable r: Valuer = nil
    let rptr = &Real { value_field: 3 }
    r = rptr
    if r.value() != 3 {
        panic("not 3")
    }
    r = Indirectiface { a: 3, b: 4, c: 5 }
    if r.value() != 12 {
        panic("not 12")
    }
}
