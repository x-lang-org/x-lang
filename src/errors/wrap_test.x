// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/errors/wrap_test.x
module errors_test

import errors
import fmt
import io.fs
import os
import reflect
import testing

export function test_is(mutable t: &testing::T) {
    let err1 = errors::new("1")
    let erra = Wrapped { msg: "wrap 2", err: err1 }
    let errb = Wrapped { msg: "wrap 3", err: erra }
    let err3 = errors::new("3")
    let poser = &Poser { msg: "either 1 or 3", f: function(err: Error) -> boolean {
        return err == err1 or err == err3
    } }
    let test_cases: [struct { err: Error, target: Error, match: boolean }] = [
        struct { err: Error, target: Error, match: boolean } { err: nil, target: nil, match: true },
        struct { err: Error, target: Error, match: boolean } { err: nil, target: err1, match: false },
        struct { err: Error, target: Error, match: boolean } { err: err1, target: nil, match: false },
        struct { err: Error, target: Error, match: boolean } { err: err1, target: err1, match: true },
        struct { err: Error, target: Error, match: boolean } { err: erra, target: err1, match: true },
        struct { err: Error, target: Error, match: boolean } { err: errb, target: err1, match: true },
        struct { err: Error, target: Error, match: boolean } { err: err1, target: err3, match: false },
        struct { err: Error, target: Error, match: boolean } { err: erra, target: err3, match: false },
        struct { err: Error, target: Error, match: boolean } { err: errb, target: err3, match: false },
        struct { err: Error, target: Error, match: boolean } { err: poser, target: err1, match: true },
        struct { err: Error, target: Error, match: boolean } { err: poser, target: err3, match: true },
        struct { err: Error, target: Error, match: boolean } { err: poser, target: erra, match: false },
        struct { err: Error, target: Error, match: boolean } { err: poser, target: errb, match: false },
        struct { err: Error, target: Error, match: boolean } { err: ErrorUncomparable {}, target: ErrorUncomparable {}, match: true },
        struct { err: Error, target: Error, match: boolean } { err: ErrorUncomparable {}, target: &ErrorUncomparable {}, match: false },
        struct { err: Error, target: Error, match: boolean } { err: &ErrorUncomparable {}, target: ErrorUncomparable {}, match: true },
        struct { err: Error, target: Error, match: boolean } { err: &ErrorUncomparable {}, target: &ErrorUncomparable {}, match: false },
        struct { err: Error, target: Error, match: boolean } { err: ErrorUncomparable {}, target: err1, match: false },
        struct { err: Error, target: Error, match: boolean } { err: &ErrorUncomparable {}, target: err1, match: false },
        struct { err: Error, target: Error, match: boolean } { err: MultiErr::with_length(0), target: err1, match: false },
        struct { err: Error, target: Error, match: boolean } { err: MultiErr { err1, err3 }, target: err1, match: true },
        struct { err: Error, target: Error, match: boolean } { err: MultiErr { err3, err1 }, target: err1, match: true },
        struct { err: Error, target: Error, match: boolean } { err: MultiErr { err1, err3 }, target: errors::new("x"), match: false },
        struct { err: Error, target: Error, match: boolean } { err: MultiErr { err3, errb }, target: errb, match: true },
        struct { err: Error, target: Error, match: boolean } { err: MultiErr { err3, errb }, target: erra, match: true },
        struct { err: Error, target: Error, match: boolean } { err: MultiErr { err3, errb }, target: err1, match: true },
        struct { err: Error, target: Error, match: boolean } { err: MultiErr { errb, err3 }, target: err1, match: true },
        struct { err: Error, target: Error, match: boolean } { err: MultiErr { poser }, target: err1, match: true },
        struct { err: Error, target: Error, match: boolean } { err: MultiErr { poser }, target: err3, match: true },
        struct { err: Error, target: Error, match: boolean } { err: MultiErr { nil }, target: nil, match: false }
    ]
    for tc in test_cases {
        t.run("", function(mutable t: &testing::T) {
            {
                let got = errors::is(tc.err, tc.target)
                if got != tc.match {
                    t.errorf("Is(%v, %v) = %v, want %v", tc.err, tc.target, got, tc.match)
                }
            }
        })
    }
}

struct Poser {
    msg: string,
    f: (Error) -> boolean,
}

let poser_path_err = &fs::PathError { op: "poser" }

export function (p: &Poser).error() -> string {
    return p.msg
}

export function (p: &Poser).is(err: Error) -> boolean {
    return p.f(err)
}

export function (p: &Poser).as(err: any) -> boolean {
    when err is {
        &&Poser as x => {
            *x = p
        }
        &ErrorT as x => {
            *x = ErrorT { s: "poser" }
        }
        &&fs::PathError as x => {
            *x = poser_path_err
        }
        _ => {
            return false
        }
    }
    return true
}

export function test_as(mutable t: &testing::T) {
    let mutable err_t = ErrorT {}
    let mutable err_p: &fs::PathError = nil
    let mutable timeout: interface { function timeout() -> boolean } = nil
    let mutable p: &Poser = nil
    let (_, err_f) = os::open("non-existing")
    let poser_err = &Poser { msg: "oh no", f: nil }
    let test_cases: [struct { err: Error, target: any, match: boolean, want: any }] = [struct { err: Error, target: any, match: boolean, want: any } { err: nil, target: &err_p, match: false, want: nil }, struct { err: Error, target: any, match: boolean, want: any } {
        err: Wrapped { msg: "pitied the fool", err: ErrorT { s: "T" } },
        target: &err_t,
        match: true,
        want: ErrorT { s: "T" },
    }, struct { err: Error, target: any, match: boolean, want: any } { err: err_f, target: &err_p, match: true, want: err_f }, struct { err: Error, target: any, match: boolean, want: any } {
        err: ErrorT {},
        target: &err_p,
        match: false,
        want: nil,
    }, struct { err: Error, target: any, match: boolean, want: any } {
        err: Wrapped { msg: "wrapped", err: nil },
        target: &err_t,
        match: false,
        want: nil,
    }, struct { err: Error, target: any, match: boolean, want: any } {
        err: &Poser { msg: "error", f: nil },
        target: &err_t,
        match: true,
        want: ErrorT { s: "poser" },
    }, struct { err: Error, target: any, match: boolean, want: any } {
        err: &Poser { msg: "path", f: nil },
        target: &err_p,
        match: true,
        want: poser_path_err,
    }, struct { err: Error, target: any, match: boolean, want: any } {
        err: poser_err,
        target: &p,
        match: true,
        want: poser_err,
    }, struct { err: Error, target: any, match: boolean, want: any } {
        err: errors::new("err"),
        target: &timeout,
        match: false,
        want: nil,
    }, struct { err: Error, target: any, match: boolean, want: any } { err: err_f, target: &timeout, match: true, want: err_f }, struct { err: Error, target: any, match: boolean, want: any } {
        err: Wrapped { msg: "path error", err: err_f },
        target: &timeout,
        match: true,
        want: err_f,
    }, struct { err: Error, target: any, match: boolean, want: any } {
        err: MultiErr::with_length(0),
        target: &err_t,
        match: false,
        want: nil,
    }, struct { err: Error, target: any, match: boolean, want: any } {
        err: MultiErr { errors::new("a"), ErrorT { s: "T" } },
        target: &err_t,
        match: true,
        want: ErrorT { s: "T" },
    }, struct { err: Error, target: any, match: boolean, want: any } {
        err: MultiErr { ErrorT { s: "T" }, errors::new("a") },
        target: &err_t,
        match: true,
        want: ErrorT { s: "T" },
    }, struct { err: Error, target: any, match: boolean, want: any } {
        err: MultiErr { ErrorT { s: "a" }, ErrorT { s: "b" } },
        target: &err_t,
        match: true,
        want: ErrorT { s: "a" },
    }, struct { err: Error, target: any, match: boolean, want: any } {
        err: MultiErr { MultiErr { errors::new("a"), ErrorT { s: "a" } }, ErrorT { s: "b" } },
        target: &err_t,
        match: true,
        want: ErrorT { s: "a" },
    }, struct { err: Error, target: any, match: boolean, want: any } {
        err: MultiErr { Wrapped { msg: "path error", err: err_f } },
        target: &timeout,
        match: true,
        want: err_f,
    }, struct { err: Error, target: any, match: boolean, want: any } {
        err: MultiErr { nil },
        target: &err_t,
        match: false,
        want: nil,
    }]
    for (i, tc) in test_cases {
        let name = fmt::sprintf("%d:As(Errorf(..., %v), %v)", i, tc.err, tc.target)
        let rtarget = reflect::value_of(tc.target)
        rtarget.elem().set(reflect::zero(reflect::type_of(tc.target).elem()))
        t.run(name, function(mutable t: &testing::T) {
            let match = errors::as(tc.err, tc.target)
            if match != tc.match {
                t.fatalf("match: got %v; want %v", match, tc.match)
            }
            if not match {
                return
            }
            {
                let got = rtarget.elem().interface()
                if got != tc.want {
                    t.fatalf("got %#v, want %#v", got, tc.want)
                }
            }
        })
    }
}

export function test_as_validation(mutable t: &testing::T) {
    let mutable s: string = ""
    let test_cases: [any] = [nil, nil as &integer, "error", &s]
    let err = errors::new("error")
    for tc in test_cases {
        t.run(fmt::sprintf("%T(%v)", tc, tc), function(mutable t: &testing::T) {
            defer function() {
                recover()
            }()
            if errors::as(err, tc) {
                t.errorf("As(err, %T(%v)) = true, want false", tc, tc)
                return
            }
            t.errorf("As(err, %T(%v)) did not panic", tc, tc)
        })
    }
}

export function test_as_type(t: &testing::T) {
    let err_t = ErrorT {}
    let err_p: &fs::PathError = nil
    interface Timeout extends Error {
        function timeout() -> boolean
    }
    let (_, err_f) = os::open("non-existing")
    let poser_err = &Poser { msg: "oh no", f: nil }
    test_as_type_inner(t, nil, err_p, false)
    test_as_type_inner(t, Wrapped { msg: "pitied the fool", err: ErrorT { s: "T" } }, ErrorT { s: "T" }, true)
    test_as_type_inner(t, err_f, err_f, true)
    test_as_type_inner(t, err_t, err_p, false)
    test_as_type_inner(t, Wrapped { msg: "wrapped", err: nil }, err_t, false)
    test_as_type_inner(t, &Poser { msg: "error", f: nil }, ErrorT { s: "poser" }, true)
    test_as_type_inner(t, &Poser { msg: "path", f: nil }, poser_path_err, true)
    test_as_type_inner(t, poser_err, poser_err, true)
    test_as_type_inner(t, errors::new("err"), nil as Timeout, false)
    test_as_type_inner(t, err_f, assert_as<Timeout>(err_f), true)
    test_as_type_inner(t, Wrapped { msg: "path error", err: err_f }, assert_as<Timeout>(err_f), true)
    test_as_type_inner(t, MultiErr::with_length(0), err_t, false)
    test_as_type_inner(t, MultiErr { errors::new("a"), ErrorT { s: "T" } }, ErrorT { s: "T" }, true)
    test_as_type_inner(t, MultiErr { ErrorT { s: "T" }, errors::new("a") }, ErrorT { s: "T" }, true)
    test_as_type_inner(t, MultiErr { ErrorT { s: "a" }, ErrorT { s: "b" } }, ErrorT { s: "a" }, true)
    test_as_type_inner(t, MultiErr { MultiErr { errors::new("a"), ErrorT { s: "a" } }, ErrorT { s: "b" } }, ErrorT { s: "a" }, true)
    test_as_type_inner(t, MultiErr { Wrapped { msg: "path error", err: err_f } }, assert_as<Timeout>(err_f), true)
    test_as_type_inner(t, MultiErr { nil }, err_t, false)
}

interface CompError extends Comparable, Error {}

function test_as_type_inner<E: CompError>(mutable t: &testing::T, err: Error, want: E, want_ok: boolean) {
    t.helper()
    let name = fmt::sprintf("AsType[%T](Errorf(..., %v))", want, err)
    t.run(name, function(mutable t: &testing::T) {
        let (got, got_ok) = errors::as_type<E>(err)
        if got_ok != want_ok or got != want {
            t.fatalf("got %v, %t; want %v, %t", got, got_ok, want, want_ok)
        }
    })
}

export function benchmark_is(mutable b: &testing::B) {
    let err1 = errors::new("1")
    let err2 = MultiErr { MultiErr { MultiErr { err1, ErrorT { s: "a" } }, ErrorT { s: "b" } } }
    {
        let mutable i = 0
        while i < b.n {
            if not errors::is(err2, err1) {
                b.fatal("Is failed")
            }
            i += 1
        }
    }
}

export function benchmark_as(mutable b: &testing::B) {
    let err = MultiErr { MultiErr { MultiErr { errors::new("a"), ErrorT { s: "a" } }, ErrorT { s: "b" } } }
    {
        let mutable i = 0
        while i < b.n {
            let mutable target = ErrorT {}
            if not errors::as(err, &target) {
                b.fatal("As failed")
            }
            i += 1
        }
    }
}

export function benchmark_as_type(mutable b: &testing::B) {
    let err = MultiErr { MultiErr { MultiErr { errors::new("a"), ErrorT { s: "a" } }, ErrorT { s: "b" } } }
    for _ in 0..<b.n {
        {
            let (_, ok) = errors::as_type<ErrorT>(err)
            if not ok {
                b.fatal("AsType failed")
            }
        }
    }
}

export function test_unwrap(mutable t: &testing::T) {
    let err1 = errors::new("1")
    let erra = Wrapped { msg: "wrap 2", err: err1 }
    let test_cases: [struct { err: Error, want: Error }] = [
        struct { err: Error, want: Error } { err: nil, want: nil },
        struct { err: Error, want: Error } { err: Wrapped { msg: "wrapped", err: nil }, want: nil },
        struct { err: Error, want: Error } { err: err1, want: nil },
        struct { err: Error, want: Error } { err: erra, want: err1 },
        struct { err: Error, want: Error } { err: Wrapped { msg: "wrap 3", err: erra }, want: erra }
    ]
    for tc in test_cases {
        {
            let got = errors::unwrap(tc.err)
            if got != tc.want {
                t.errorf("Unwrap(%v) = %v, want %v", tc.err, got, tc.want)
            }
        }
    }
}

struct ErrorT {
    s: string,
}

export function (e: ErrorT).error() -> string {
    return fmt::sprintf("errorT(%s)", e.s)
}

struct Wrapped {
    msg: string,
    err: Error,
}

export function (e: Wrapped).error() -> string {
    return e.msg
}

export function (e: Wrapped).unwrap() -> Error {
    return e.err
}

type MultiErr = [Error]

export function (m: MultiErr).error() -> string {
    return "multiError"
}

export function (m: MultiErr).unwrap() -> [Error] {
    return m as [Error]
}

struct ErrorUncomparable {
    f: [string],
}

export function (ErrorUncomparable).error() -> string {
    return "uncomparable error"
}

export function (ErrorUncomparable).is(target: Error) -> boolean {
    let (_, ok) = try_as<ErrorUncomparable>(target)
    return ok
}
