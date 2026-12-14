// errorcheck -0 -m -l
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test escape analysis for closure arguments.

// X 0.0.1 — test/escape_closure.x
module escape

let mutable sink: any

export function closure_call_args0() {
    let mutable x = 0
    function(mutable p: &integer) {
        *p = 1
    }(&x)
}

export function closure_call_args1() {
    let mutable x = 0
    loop {
        function(mutable p: &integer) {
            *p = 1
        }(&x)
    }
}

export function closure_call_args2() {
    loop {
        let mutable x = 0
        function(mutable p: &integer) {
            *p = 1
        }(&x)
    }
}

export function closure_call_args3() {
    let mutable x = 0
    function(p: &integer) {
        sink = p
    }(&x)
}

export function closure_call_args4() {
    let mutable x = 0
    _ = function(p: &integer) -> &integer {
        return p
    }(&x)
}

export function closure_call_args5() {
    let mutable x = 0
    sink = function(p: &integer) -> &integer {
        return p
    }(&x)
}

export function closure_call_args6() {
    let mutable x = 0
    function(mutable p: &integer) {
        sink = &p
    }(&x)
}

export function closure_call_args7() {
    let mutable pp: &integer = nil
    loop {
        let mutable x = 0
        function(p: &integer) {
            pp = p
        }(&x)
    }
    _ = pp
}

export function closure_call_args8() {
    let mutable x = 0
    defer function(mutable p: &integer) {
        *p = 1
    }(&x)
}

export function closure_call_args9() {
    let mutable x = 0
    loop {
        defer function(mutable p: &integer) {
            *p = 1
        }(&x)
    }
}

export function closure_call_args10() {
    loop {
        let mutable x = 0
        defer function(mutable p: &integer) {
            *p = 1
        }(&x)
    }
}

export function closure_call_args11() {
    let mutable x = 0
    defer function(p: &integer) {
        sink = p
    }(&x)
}

export function closure_call_args12() {
    let mutable x = 0
    defer function(p: &integer) -> &integer {
        return p
    }(&x)
}

export function closure_call_args13() {
    let mutable x = 0
    defer function(mutable p: &integer) {
        sink = &p
    }(&x)
}

export function closure_call_args14() {
    let mutable x = 0
    let mutable p = &x
    _ = function(p: &&integer) -> &integer {
        return *p
    }(&p)
}

export function closure_call_args15() {
    let mutable x = 0
    let mutable p = &x
    sink = function(p: &&integer) -> &integer {
        return *p
    }(&p)
}

export function closure_leak1(s: string) -> string {
    let t = s + "YYYY"
    return closure_leak1a(t)
}

// See #14409 -- returning part of captured var leaks it.
export function closure_leak1a(a: [string]...) -> string {
    return function() -> string {
        return a[0]
    }()
}

export function closure_leak2(s: string) -> string {
    let t = s + "YYYY"
    let c = closure_leak2a(t)
    return c
}

export function closure_leak2a(a: [string]...) -> string {
    return closure_leak2b(function() -> string {
        return a[0]
    })
}

export function closure_leak2b(f: () -> string) -> string {
    return f()
}

export function closure_indirect() {
    let f = function(p: &integer) {
    }
    f(&integer::zero())
    let g = f
    g(&integer::zero())
    let h = nop_func
    h(&integer::zero())
}

function nop_func(p: &integer) {
}

export function closure_indirect2() {
    let f = function(p: &integer) -> &integer {
        return p
    }
    f(&integer::zero())
    let g = f
    g(&integer::zero())
    let h = nop_func2
    h(&integer::zero())
}

function nop_func2(p: &integer) -> &integer {
    return p
}

export function closure_indirect_decl_assign() {
    let mutable f: (&integer) -> unit = nil
    f = function(p: &integer) {
    }
    f(&integer::zero())
}

export function closure_indirect_decl_assign2() {
    let mutable f: (&integer) -> &integer = nil
    f = function(p: &integer) -> &integer {
        return p
    }
    f(&integer::zero())
}

export function closure_indirect_decl_assign3() {
    let mutable f: (&integer) -> unit = nil
    f = function(p: &integer) {
        sink = p
    }
    f(&integer::zero())
}

export function closure_indirect_decl_reassign() {
    let mutable f: (&integer) -> unit = nil
    f = function(p: &integer) {
    }
    f = function(p: &integer) {
        sink = p
    }
    f(&integer::zero())
}

export function closure_indirect_decl_recursive() {
    let mutable visit: (&integer) -> unit = nil
    visit = function(p: &integer) {
        visit(p)
    }
    visit(&integer::zero())
}

export function closure_indirect_nil_init() {
    let mutable f: (&integer) -> unit = nil
    f = function(p: &integer) {
    }
    f(&integer::zero())
}

export function closure_indirect_typed_nil_init() {
    let mutable f: (&integer) -> unit = nil as (&integer) -> unit
    f = function(p: &integer) {
    }
    f(&integer::zero())
}

export function closure_indirect_nested_assign() {
    let mutable f: (&integer) -> unit = nil
    function() {
        f = function(p: &integer) {
        }
    }()
    f(&integer::zero())
}

export function closure_indirect_nested_assign_leak() {
    let mutable f: (&integer) -> unit = nil
    function() {
        f = function(p: &integer) {
            sink = p
        }
    }()
    f(&integer::zero())
}

export function closure_indirect_type_switch() {
    let foo = function(a: &integer) {
        sink = a
    } as any
    when foo is {
        (&integer) -> unit as foo => {
            foo(&integer::zero())
        }
    }
}

export function closure_indirect_type_switch_reassign() {
    let foo = function(a: &integer) {
        sink = a
    } as any
    when foo is {
        (&integer) -> unit as foo => {
            foo = function(a: &integer) {
            }
            foo(&integer::zero())
        }
    }
}

export function closure_indirect_nil_reassign() {
    let mutable f: (&integer) -> unit = nil
    f = nil
    f = function(p: &integer) {
    }
    f(&integer::zero())
}

export function closure_indirect_multi_assign(b: boolean) {
    let mutable f: (&integer) -> unit = nil
    if b {
        f = function(p: &integer) {
        }
    } else {
        f = function(p: &integer) {
        }
    }
    f(&integer::zero())
}

export function closure_indirect_multi_assign_named(b: boolean) {
    let mutable f: (&integer) -> unit = nil
    if b {
        f = nop_func
    } else {
        f = nop_func
    }
    f(&integer::zero())
}

export function closure_indirect_multi_assign_result(b: boolean) -> &integer {
    let mutable f: (&integer) -> &integer = nil
    if b {
        f = function(p: &integer) -> &integer {
            return p
        }
    } else {
        f = function(p: &integer) -> &integer {
            return p
        }
    }
    return f(&integer::zero())
}

export function closure_indirect_multi_assign_safe(b: boolean) -> integer {
    let mutable f: (&integer) -> integer = nil
    if b {
        f = function(p: &integer) -> integer {
            return *p
        }
    } else {
        f = function(p: &integer) -> integer {
            return 42
        }
    }
    return f(&integer::zero())
}

export function closure_indirect_triple_assign(x: integer) {
    let mutable f: (&integer) -> unit = nil
    when x is {
        1 => {
            f = function(p: &integer) {
            }
        }
        2 => {
            f = function(p: &integer) {
            }
        }
        _ => {
            f = function(p: &integer) {
            }
        }
    }
    f(&integer::zero())
}

export function closure_indirect_reassign_init(b: boolean) {
    let mutable f = function(p: &integer) {
    }
    if b {
        f = function(p: &integer) {
        }
    }
    f(&integer::zero())
}

export function closure_indirect_nested_multi_assign(b: boolean) {
    let mutable f: (&integer) -> unit = nil
    f = function(p: &integer) {
    }
    function() {
        f = function(p: &integer) {
        }
    }()
    f(&integer::zero())
}

struct MyFloat {
    v: float,
}

function (mutable f: &MyFloat).add(p: &MyFloat) -> &MyFloat {
    f.v += p.v
    return f
}

function (mutable f: &MyFloat).sub(p: &MyFloat) -> &MyFloat {
    f.v -= p.v
    return f
}

export function closure_indirect_method_expr(b: boolean) {
    let mutable op: (&MyFloat, &MyFloat) -> &MyFloat = nil
    if b {
        op = (&MyFloat)::add
    } else {
        op = (&MyFloat)::sub
    }
    let f = &MyFloat { v: 1.0 }
    let g = &MyFloat { v: 2.0 }
    op(f, g)
}

export function closure_indirect_method_expr_mixed(b: boolean) {
    let mutable op: (&MyFloat, &MyFloat) -> &MyFloat = nil
    if b {
        op = (&MyFloat)::add
    } else {
        op = function(f: &MyFloat, g: &MyFloat) -> &MyFloat {
            return nil
        }
    }
    let f = &MyFloat { v: 1.0 }
    let g = &MyFloat { v: 2.0 }
    op(f, g)
}
