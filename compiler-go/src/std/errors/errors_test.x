module std.errors_test

import std.errors
import testing

struct CustomErr {
    export code: integer,
    export msg: string,
}

export function (e: &CustomErr).error() -> string {
    return e.msg
}

struct WrapErr {
    export inner: Error,
    export note: string,
}

export function (e: &WrapErr).error() -> string {
    return e.note
}

export function (e: &WrapErr).unwrap() -> Error {
    return e.inner
}

export function test_errors_core(t: &testing::T) {
    let e1 = errors::new("first")
    let e2 = errors::new("second")
    if e1.error() != "first" {
        t.Errorf("e1.error() = %q", e1.error())
    }

    let c = &CustomErr { code: 42, msg: "bad input" }
    let w = &WrapErr { inner: c, note: "wrapper" }

    if errors::unwrap(w) != c {
        t.Errorf("unwrap did not return inner error")
    }
    if not errors::is(w, c) {
        t.Errorf("errors::is(w, c) = false, want true")
    }
    if errors::is(w, e1) {
        t.Errorf("errors::is(w, e1) = true, want false")
    }

    let mutable out: &CustomErr = nil
    if not errors::as(w, &out) or out == nil or out.code != 42 {
        t.Errorf("errors::as(w, &out) failed")
    }

    let (typed, ok) = errors::as_type<&CustomErr>(w)
    if not ok or typed.code != 42 {
        t.Errorf("errors::as_type failed")
    }

    let joined = errors::join(e1, nil, e2)
    if not errors::is(joined, e1) or not errors::is(joined, e2) {
        t.Errorf("errors::join failed is check")
    }
}
