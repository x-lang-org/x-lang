// errorcheck -0 -m
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/devirtualization.x
module escape

export interface M {
    function m()
}

export interface A {
    function a()
}

export interface C {
    function c()
}

export struct Impl {}

export function (&Impl).m() {
}

export function (&Impl).a() {
}

export struct Impl2 {}

export function (&Impl2).m() {
}

export function (&Impl2).a() {
}

export struct CImpl {}

export function (CImpl).c() {
}

function type_asserts() {
    let a: M = &Impl {}
    (assert_as<M>(a)).m()
    (assert_as<A>(a)).a()
    (assert_as<&Impl>(a)).m()
    (assert_as<&Impl>(a)).a()
    let v = assert_as<M>(a)
    v.m()
    (assert_as<A>(v)).a()
    (assert_as<&Impl>(v)).a()
    (assert_as<&Impl>(v)).m()
    let v2 = assert_as<A>(a)
    v2.a()
    (assert_as<M>(v2)).m()
    (assert_as<&Impl>(v2)).a()
    (assert_as<&Impl>(v2)).m()
    (assert_as<A>(assert_as<M>(a))).a()
    (assert_as<M>(assert_as<A>(a))).m()
    (assert_as<&Impl>(assert_as<A>(assert_as<M>(a)))).a()
    (assert_as<&Impl>(assert_as<M>(assert_as<A>(a)))).m()
    (assert_as<M>(a as any)).m()
    (assert_as<A>(a as any)).a()
    (assert_as<A>(assert_as<any>(assert_as<M>(a as any)))).a()
    let c = a as any
    (assert_as<A>(c)).a()
    (assert_as<M>(c)).m()
    (a as M).m()
    (a as M as M).m()
    let a2 = assert_as<A>(a)
    (a2 as A).a()
    (a2 as A as A).a()
    {
        let a: C = &CImpl {}
        (assert_as<C>(assert_as<any>(a))).c()
        (assert_as<&CImpl>(assert_as<any>(a))).c()
    }
}

function type_asserts_with_ok_return() {
    {
        let a: M = &Impl {}
        {
            let (v, ok) = try_as<M>(a)
            if ok {
                v.m()
            }
        }
    }
    {
        let a: M = &Impl {}
        {
            let (v, ok) = try_as<A>(a)
            if ok {
                v.a()
            }
        }
    }
    {
        let a: M = &Impl {}
        let (v, ok) = try_as<M>(a)
        if ok {
            v.m()
        }
    }
    {
        let a: M = &Impl {}
        let (v, ok) = try_as<A>(a)
        if ok {
            v.a()
        }
    }
    {
        let a: M = &Impl {}
        let (mutable v, ok) = try_as<&Impl>(a)
        if ok {
            v.a()
            v.m()
        }
    }
    {
        let a: M = &Impl {}
        let (v, _) = try_as<M>(a)
        v.m()
    }
    {
        let a: M = &Impl {}
        let (v, _) = try_as<A>(a)
        v.a()
    }
    {
        let a: M = &Impl {}
        let (mutable v, _) = try_as<&Impl>(a)
        v.a()
        v.m()
    }
    {
        let a = new_m()
        call_a(a)
        call_if_a(a)
    }
    {
        let (_, a) = new_m2ret()
        call_a(a)
        call_if_a(a)
    }
    {
        let a: M = &Impl {}
        {
            let (v, ok) = try_as<M>(a)
            if not ok {
                v.m()
            }
        }
    }
    {
        let a: A = new_impl_no_inline()
        {
            let (v, ok) = try_as<M>(a)
            if ok {
                v.m()
            }
        }
    }
    {
        let impl2_in_a: A = &Impl2 {}
        let mutable a: A = nil
        (a, _) = try_as<&Impl>(impl2_in_a)
        a.a()
    }
    {
        let a = new_a_no_inline()
        a.a()
    }
    {
        let (_, a) = new_a_no_inline_ret2()
        a.a()
    }
}

function new_m() -> M {
    return &Impl {}
}

function new_m2ret() -> (integer, M) {
    return (-1, &Impl {})
}

function call_a(m: M) {
    (assert_as<A>(m)).a()
}

function call_if_a(m: M) {
    {
        let (v, ok) = try_as<A>(m)
        if ok {
            v.a()
        }
    }
}

//x:noinline
function new_impl_no_inline() -> &Impl {
    return &Impl {}
}

//x:noinline
function new_impl2ret2() -> (string, &Impl2) {
    return ("str", &Impl2 {})
}

//x:noinline
function new_impl2() -> &Impl2 {
    return &Impl2 {}
}

//x:noinline
function new_a_no_inline() -> A {
    return &Impl {}
}

//x:noinline
function new_a_no_inline_ret2() -> (string, A) {
    return ("", &Impl {})
}

function test_type_switch() {
    {
        let v: A = &Impl {}
        when v is {
            A as v => {
                v.a()
            }
            M as v => {
                v.m()
            }
        }
    }
    {
        let v: A = &Impl {}
        when v is {
            A as v => {
                v.a()
            }
            M as v => {
                v.m()
                v = &Impl {}
                v.m()
            }
        }
        (assert_as<M>(v)).m()
    }
    {
        let mutable v: A = &Impl {}
        when v is {
            A as v1 => {
                v1.a()
            }
            M as v1 => {
                v1.m()
                v = &Impl2 {}
            }
        }
    }
    {
        let v: A = &Impl {}
        when v is {
            A as v => {
                v.a()
            }
            M as v => {
                v.m()
            }
            C as v => {
                v.c()
            }
        }
    }
    {
        let v: A = &Impl {}
        when v is {
            M as v => {
                v.m()
            }
            _ => {
                panic("does not implement M")
            }
        }
    }
}

function different_type_assign() {
    {
        let mutable a: A = nil
        a = &Impl {}
        a = &Impl2 {}
        a.a()
    }
    {
        let mutable a = (&Impl {}) as A
        a = &Impl2 {}
        a.a()
    }
    {
        let mutable a = (&Impl {}) as A
        a.a()
        a = &Impl2 {}
    }
    {
        let mutable a = (&Impl {}) as A
        a = &Impl2 {}
        let as_any: any = a
        (assert_as<A>(as_any)).a()
    }
    {
        let a = (&Impl {}) as A
        let mutable as_any: any = a
        as_any = &Impl2 {}
        (assert_as<A>(as_any)).a()
    }
    {
        let a = (&Impl {}) as A
        let mutable as_any: any = a
        (assert_as<A>(as_any)).a()
        as_any = &Impl2 {}
        a.a()
    }
    {
        let mutable a: A = nil
        a = &Impl {}
        a = new_impl2()
        a.a()
    }
    {
        let mutable a: A = nil
        a = &Impl {}
        (_, a) = new_impl2ret2()
        a.a()
    }
}

function assign_with_type_assert() {
    {
        let mutable i1: A = &Impl {}
        let i2: A = &Impl2 {}
        i1 = assert_as<&Impl>(i2)
        i1.a()
        i2.a()
    }
    {
        let mutable i1: A = &Impl {}
        let i2: A = &Impl2 {}
        (i1, _) = try_as<&Impl>(i2)
        i1.a()
        i2.a()
    }
}

function nil_iface() {
    {
        let mutable v: A = &Impl {}
        v = nil
        v.a()
    }
    {
        let mutable v: A = &Impl {}
        v.a()
        v = nil
    }
    {
        let nil_iface: A = nil
        let mutable v: A = &Impl {}
        v.a()
        v = nil_iface
    }
    {
        let nil_iface: A = nil
        let mutable v: A = &Impl {}
        v = nil_iface
        v.a()
    }
    {
        let mutable v: A = nil
        v.a()
        v = &Impl {}
    }
    {
        let v: A = nil
        let mutable v2: A = v
        v2.a()
        v2 = &Impl {}
    }
    {
        let v: A = nil
        v.a()
    }
    {
        let v: A = nil
        let v2: A = v
        v2.a()
    }
    {
        let v: A = nil
        let mutable v2: A = nil
        v2 = v
        v2.a()
    }
}

function long_devirt_test() {
    let a: interface { M; A } = &Impl {}
    {
        let b: A = a
        b.a()
        (assert_as<M>(b)).m()
    }
    {
        let b: M = a
        b.m()
        (assert_as<A>(b)).a()
    }
    {
        let b: A = assert_as<A>(assert_as<M>(a))
        b.a()
        (assert_as<M>(b)).m()
    }
    {
        let b: M = assert_as<M>(assert_as<A>(a))
        b.m()
        (assert_as<A>(b)).a()
    }
    {
        let (v, ok) = try_as<A>(a)
        if ok {
            v.a()
        }
    }
    {
        let (v, ok) = try_as<M>(a)
        if ok {
            v.m()
        }
    }
    {
        let mutable c: A = a
        {
            let (v, ok) = try_as<A>(c)
            if ok {
                v.a()
            }
        }
        c = &Impl {}
        {
            let (v, ok) = try_as<M>(c)
            if ok {
                v.m()
            }
        }
        {
            let (v, ok) = try_as<interface { A; M }>(c)
            if ok {
                v.m()
                v.a()
            }
        }
    }
}

function defer_devirt() {
    let mutable a: A = nil
    defer function() {
        a = &Impl {}
    }()
    a = &Impl {}
    a.a()
}

function defer_no_devirt() {
    let mutable a: A = nil
    defer function() {
        a = &Impl2 {}
    }()
    a = &Impl {}
    a.a()
}

//x:noinline
function closure_devirt() {
    let mutable a: A = nil
    function() {
        defer function() {
        }()
        a = &Impl {}
    }()
    a = &Impl {}
    a.a()
}

//x:noinline
function closure_no_devirt() {
    let mutable a: A = nil
    function() {
        defer function() {
        }()
        a = &Impl2 {}
    }()
    a = &Impl {}
    a.a()
}

let global = "1"

function closure_devirt2() {
    let mutable a: A = nil
    a = &Impl {}
    let mutable c = function() {
        a = &Impl {}
    }
    if global == "1" {
        c = function() {
            a = &Impl {}
        }
    }
    a.a()
    c()
}

function closure_no_devirt2() {
    let mutable a: A = nil
    a = &Impl {}
    let mutable c = function() {
        a = &Impl2 {}
    }
    if global == "1" {
        c = function() {
            a = &Impl {}
        }
    }
    a.a()
    c()
}

//x:noinline
function closure_devirt3() {
    let a: A = &Impl {}
    function() {
        defer function() {
        }()
        a.a()
    }()
    function() {
        a.a()
    }()
}

//x:noinline
function closure_no_devirt3() {
    let mutable a: A = &Impl {}
    function() {
        defer function() {
        }()
        a.a()
    }()
    function() {
        a.a()
    }()
    a = &Impl2 {}
}

//x:noinline
function var_declared_in_closure_references_outer() {
    let a: A = &Impl {}
    function() {
        defer function() {
        }()
        let v: A = a
        v.a()
    }()
    function() {
        defer function() {
        }()
        let mutable v: A = a
        v = &Impl {}
        v.a()
    }()
    let b: A = &Impl {}
    function() {
        defer function() {
        }()
        let mutable v: A = b
        v = &Impl2 {}
        v.a()
    }()
    function() {
        defer function() {
        }()
        let mutable v: A = b
        v.a()
        v = &Impl2 {}
    }()
}

//x:noinline
function test_named_return0() -> A {
    let mutable v: A = nil
    v = &Impl {}
    v.a()
    return v
}

//x:noinline
function test_named_return1() -> A {
    let mutable v: A = nil
    v = &Impl {}
    v.a()
    return &Impl {}
}

function test_named_returns3() -> A {
    let mutable v: A = nil
    v = &Impl {}
    defer function() {
        v.a()
    }()
    v.a()
    return &Impl2 {}
}

let global_impl = &Impl {}

let global_impl2 = &Impl2 {}

let global_a: A = &Impl {}

let global_m: M = &Impl {}

function globals() {
    {
        global_a.a()
        (assert_as<M>(global_a)).m()
        global_m.m()
        (assert_as<A>(global_m)).a()
        let a = global_a
        a.a()
        (assert_as<M>(a)).m()
        let m = global_m
        m.m()
        (assert_as<A>(m)).a()
    }
    {
        let mutable a: A = &Impl {}
        a = global_impl
        a.a()
    }
    {
        let mutable a: A = &Impl {}
        a = global_impl as A
        a.a()
    }
    {
        let mutable a: A = &Impl {}
        a = assert_as<A>(global_impl as M)
        a.a()
    }
    {
        let mutable a: A = &Impl {}
        a = assert_as<&Impl>(global_a)
        a.a()
        a = assert_as<&Impl>(global_m)
        a.a()
    }
    {
        let mutable a: A = &Impl {}
        a = global_impl2
        a.a()
    }
    {
        let mutable a: A = &Impl {}
        a = global_a
        a.a()
    }
    {
        let mutable a: A = &Impl {}
        a = assert_as<A>(global_m)
        a.a()
    }
}

function maps_devirt() {
    {
        let m = ({integer: &Impl})::new()
        let v: A = m[0]
        v.a()
        (assert_as<M>(v)).m()
    }
    {
        let m = ({integer: &Impl})::new()
        let mutable v: A = nil
        let mutable ok: boolean = false
        {
            (v, ok) = m[0]
            if ok {
                v.a()
            }
        }
        v.a()
    }
    {
        let m = ({integer: &Impl})::new()
        let mutable v: A = nil
        (v, _) = m[0]
        v.a()
    }
}

function maps_no_devirt() {
    {
        let m = ({integer: &Impl})::new()
        let mutable v: A = m[0]
        v.a()
        v = &Impl2 {}
        (assert_as<M>(v)).m()
    }
    {
        let m = ({integer: &Impl})::new()
        let mutable v: A = nil
        let mutable ok: boolean = false
        {
            (v, ok) = m[0]
            if ok {
                v.a()
            }
        }
        v = &Impl2 {}
        v.a()
    }
    {
        let m = ({integer: &Impl})::new()
        let mutable v: A = &Impl {}
        (v, _) = m[0]
        v = &Impl2 {}
        v.a()
    }
    {
        let m = ({integer: A})::new()
        let mutable v: A = &Impl {}
        v = m[0]
        v.a()
    }
    {
        let m = ({integer: A})::new()
        let mutable v: A = &Impl {}
        let mutable ok: boolean = false
        {
            (v, ok) = m[0]
            if ok {
                v.a()
            }
        }
        v.a()
    }
    {
        let m = ({integer: A})::new()
        let mutable v: A = &Impl {}
        (v, _) = m[0]
        v.a()
    }
}

function chan_devirt() {
    {
        let m = Channel<&Impl>::new()
        let v: A = m.receive()
        v.a()
    }
    {
        let m = Channel<&Impl>::new()
        let mutable v: A = nil
        v = m.receive()
        v.a()
    }
    {
        let m = Channel<&Impl>::new()
        let mutable v: A = nil
        (v, _) = m.receive()
        v.a()
    }
    {
        let m = Channel<&Impl>::new()
        let mutable v: A = nil
        let mutable ok: boolean = false
        {
            (v, ok) = m.receive()
            if ok {
                v.a()
            }
        }
        v.a()
    }
    {
        let m = Channel<&Impl>::new()
        let mutable v: A = nil
        let mutable ok: boolean = false
        {
            (v, ok) = m.receive()
            if ok {
                v.a()
            }
        }
        wait race {
            m.receive() => {
                v.a()
            }
            v = m.receive() => {
                v.a()
            }
            (v, ok) = m.receive() => {
                v.a()
            }
        }
    }
}

function chan_no_devirt() {
    {
        let m = Channel<&Impl>::new()
        let mutable v: A = m.receive()
        v = &Impl2 {}
        v.a()
    }
    {
        let m = Channel<&Impl>::new()
        let mutable v: A = nil
        v = m.receive()
        v = &Impl2 {}
        v.a()
    }
    {
        let m = Channel<&Impl>::new()
        let mutable v: A = nil
        (v, _) = m.receive()
        v = &Impl2 {}
        v.a()
    }
    {
        let m = Channel<&Impl>::new()
        let mutable v: A = nil
        let mutable ok: boolean = false
        {
            (v, ok) = m.receive()
            if ok {
                v.a()
            }
        }
        v = &Impl2 {}
        v.a()
    }
    {
        let m = Channel<&Impl>::new()
        let mutable v: A = &Impl2 {}
        let mutable ok: boolean = false
        {
            (v, ok) = m.receive()
            if ok {
                v.a()
            }
        }
    }
    {
        let m = Channel<&Impl>::new()
        let mutable v: A = &Impl2 {}
        wait race {
            v = m.receive() => {
                v.a()
            }
        }
        v.a()
    }
    {
        let m = Channel<&Impl>::new()
        let mutable v: A = &Impl2 {}
        wait race {
            (v, _) = m.receive() => {
                v.a()
            }
        }
        v.a()
    }
    {
        let m = Channel<A>::new()
        let mutable v: A = &Impl {}
        v = m.receive()
        v.a()
    }
    {
        let m = Channel<A>::new()
        let mutable v: A = &Impl {}
        (v, _) = m.receive()
        v.a()
    }
    {
        let m = Channel<A>::new()
        let mutable v: A = &Impl {}
        let mutable ok: boolean = false
        {
            (v, ok) = m.receive()
            if ok {
                v.a()
            }
        }
    }
    {
        let m = Channel<A>::new()
        let mutable v: A = &Impl {}
        wait race {
            v = m.receive() => {
                v.a()
            }
        }
        v.a()
    }
    {
        let m = Channel<A>::new()
        let mutable v: A = &Impl {}
        wait race {
            (v, _) = m.receive() => {
                v.a()
            }
        }
        v.a()
    }
}

function range_devirt() {
    {
        let mutable v: A = nil
        let m = ({&Impl: struct {}})::new()
        v = &Impl {}
        for _range_k in m.keys() {
            v = _range_k
        }
        v.a()
    }
    {
        let mutable v: A = nil
        let m = ({&Impl: &Impl})::new()
        v = &Impl {}
        for _range_k in m.keys() {
            v = _range_k
        }
        v.a()
    }
    {
        let mutable v: A = nil
        let m = ({&Impl: &Impl})::new()
        v = &Impl {}
        for _range_v in m.values() {
            v = _range_v
        }
        v.a()
    }
    {
        let mutable v: A = nil
        let m = Channel<&Impl>::new()
        v = &Impl {}
        for _range_k in m {
            v = _range_k
        }
        v.a()
    }
    {
        let mutable v: A = nil
        let m: [&Impl] = []
        v = &Impl {}
        for _range_v in m {
            v = _range_v
        }
        v.a()
    }
    {
        let mutable v: A = nil
        v = &Impl {}
        let impl = &Impl {}
        let mutable i = 0
        {
            v = impl
            while i < 10 {
                i += 1
            }
        }
        v.a()
    }
    {
        let mutable v: A = nil
        v = &Impl {}
        let impl = &Impl {}
        let mutable i = 0
        {
            v = impl
            while i < 10 {
                i += 1
            }
        }
        v.a()
    }
    {
        let mutable v: A = nil
        let m = ([&Impl; 1]) { &Impl {} }
        v = &Impl {}
        for _range_v in m {
            v = _range_v
        }
        v.a()
    }
    {
        let mutable v: A = nil
        let mutable m = ([&Impl; 1]) { &Impl {} }
        v = &Impl {}
        for _range_v in &m {
            v = _range_v
        }
        v.a()
    }
}

function range_no_devirt() {
    {
        let mutable v: A = &Impl2 {}
        let m = ({&Impl: struct {}})::new()
        for _range_k in m.keys() {
            v = _range_k
        }
        v.a()
    }
    {
        let mutable v: A = &Impl2 {}
        let m = ({&Impl: &Impl})::new()
        for _range_k in m.keys() {
            v = _range_k
        }
        v.a()
    }
    {
        let mutable v: A = &Impl2 {}
        let m = ({&Impl: &Impl})::new()
        for _range_v in m.values() {
            v = _range_v
        }
        v.a()
    }
    {
        let mutable v: A = &Impl2 {}
        let m = Channel<&Impl>::new()
        for _range_k in m {
            v = _range_k
        }
        v.a()
    }
    {
        let mutable v: A = &Impl2 {}
        let m: [&Impl] = []
        for _range_v in m {
            v = _range_v
        }
        v.a()
    }
    {
        let mutable v: A = nil
        v = &Impl2 {}
        let impl = &Impl {}
        let mutable i = 0
        {
            v = impl
            while i < 10 {
                i += 1
            }
        }
        v.a()
    }
    {
        let mutable v: A = nil
        v = &Impl2 {}
        let impl = &Impl {}
        let mutable i = 0
        {
            v = impl
            while i < 10 {
                i += 1
            }
        }
        v.a()
    }
    {
        let mutable v: A = nil
        let m = ([&Impl; 1]) { &Impl {} }
        v = &Impl2 {}
        for _range_v in m {
            v = _range_v
        }
        v.a()
    }
    {
        let mutable v: A = nil
        let mutable m = ([&Impl; 1]) { &Impl {} }
        v = &Impl2 {}
        for _range_v in &m {
            v = _range_v
        }
        v.a()
    }
    {
        let mutable v: A = &Impl {}
        let m = ({A: struct {}})::new()
        for _range_k in m.keys() {
            v = _range_k
        }
        v.a()
    }
    {
        let mutable v: A = &Impl {}
        let m = ({A: A})::new()
        for _range_k in m.keys() {
            v = _range_k
        }
        v.a()
    }
    {
        let mutable v: A = &Impl {}
        let m = ({A: A})::new()
        for _range_v in m.values() {
            v = _range_v
        }
        v.a()
    }
    {
        let mutable v: A = &Impl {}
        let m = Channel<A>::new()
        for _range_k in m {
            v = _range_k
        }
        v.a()
    }
    {
        let mutable v: A = &Impl {}
        let m: [A] = []
        for _range_v in m {
            v = _range_v
        }
        v.a()
    }
    {
        let mutable v: A = nil
        let m = ([A; 1]) { &Impl {} }
        v = &Impl {}
        for _range_v in m {
            v = _range_v
        }
        v.a()
    }
    {
        let mutable v: A = nil
        let mutable m = ([A; 1]) { &Impl {} }
        v = &Impl {}
        for _range_v in &m {
            v = _range_v
        }
        v.a()
    }
}

let global_int = 1

function test_if_init() {
    {
        let mutable a: A = &Impl {}
        let i = &Impl {}
        {
            a = i
            if global_int == 1 {
                a.a()
            }
        }
        a.a()
        (assert_as<M>(a)).m()
    }
    {
        let mutable a: A = &Impl {}
        let i2 = &Impl2 {}
        {
            a = i2
            if global_int == 1 {
                a.a()
            }
        }
        a.a()
    }
}

function test_switch_init() {
    {
        let mutable a: A = &Impl {}
        let i = &Impl {}
        {
            a = i
            when global_int is {
                12 => {
                    a.a()
                }
            }
        }
        a.a()
        (assert_as<M>(a)).m()
    }
    {
        let mutable a: A = &Impl {}
        let i2 = &Impl2 {}
        {
            a = i2
            when global_int is {
                12 => {
                    a.a()
                }
            }
        }
        a.a()
    }
}

type ImplWrapper = Impl

export function (ImplWrapper).a() {
}

//x:noinline
function devirt_wrapper_type() {
    {
        let i = &Impl {}
        let a: A = i as &ImplWrapper
        a.a()
    }
    {
        let i = Impl {}
        let a: A = i as ImplWrapper
        a.a()
    }
    {
        type AnyWrapper = any
        let foo: any = &Impl {}
        let bar: AnyWrapper = foo
        (assert_as<M>(bar)).m()
    }
}

function self_assigns() {
    {
        let mutable a: A = &Impl {}
        a = a
        a.a()
    }
    {
        let a: A = &Impl {}
        let mutable as_any: any = a
        as_any = as_any
        (assert_as<A>(as_any)).a()
    }
    {
        let mutable a: A = &Impl {}
        let as_any: any = a
        a = assert_as<A>(as_any)
        (assert_as<A>(as_any)).a()
        (assert_as<A>(a)).a()
        let b = a
        (assert_as<A>(b)).a()
    }
    {
        let mutable a: A = &Impl {}
        let mutable as_any: any = a
        as_any = as_any
        a = assert_as<A>(as_any)
        as_any = a
        (assert_as<A>(as_any)).a()
        (assert_as<M>(as_any)).m()
    }
    {
        let mutable a: A = &Impl {}
        let as_any: A = a
        a = assert_as<A>(as_any)
        a.a()
    }
    {
        let mutable a: A = nil
        let mutable b: A = nil
        let mutable c: A = nil
        c = &Impl {}
        a = c
        c = b
        b = c
        a = b
        b = a
        c = a
        a.a()
    }
}

function bool_no_devirt() {
    {
        let m = ({integer: &Impl})::new()
        let mutable v: any = &Impl {}
        (_, v) = m[0]
        (assert_as<A>(v)).a()
    }
    {
        let m = Channel<&Impl>::new()
        let mutable v: any = &Impl {}
        wait race {
            (_, v) = m.receive() => {
            }
        }
        (assert_as<A>(v)).a()
    }
    {
        let m = Channel<&Impl>::new()
        let mutable v: any = &Impl {}
        (_, v) = m.receive()
        (assert_as<A>(v)).a()
    }
    {
        let a: any = 4
        let mutable v: any = &Impl {}
        (_, v) = try_as<integer>(a)
        (assert_as<A>(v)).a()
    }
}

function addr_taken() {
    {
        let mutable a: A = &Impl {}
        let ptr_a = &a
        a.a()
        _ = ptr_a
    }
    {
        let mutable a: A = &Impl {}
        let mutable ptr_a = &a
        *ptr_a = &Impl {}
        a.a()
    }
    {
        let mutable a: A = &Impl {}
        let mutable ptr_a = &a
        *ptr_a = &Impl2 {}
        a.a()
    }
}

function test_invalid_asserts() {
    (assert_as<interface { function a() }>(0 as any)).a()
    {
        let a: M = &Impl {}
        (assert_as<C>(a)).c()
        (assert_as<C>(assert_as<any>(a))).c()
    }
    {
        let a: C = &CImpl {}
        (assert_as<M>(a)).m()
        (assert_as<M>(assert_as<any>(a))).m()
    }
    {
        let a: C = &CImpl {}
        (assert_as<&Impl>(assert_as<M>(a))).m()
        (assert_as<&Impl>(assert_as<M>(assert_as<any>(a)))).m()
    }
}

type NamedBool = boolean

export function (NamedBool).m() {
}

//x:noinline
function named_bool_test() {
    let m = ({integer: integer})::new()
    let mutable ok: NamedBool = false
    (_, ok) = m[5]
    let i: M = ok
    i.m()
}

//x:noinline
function identical_type() {
    let mutable i: C = Anon_devirtualization_0 {}
    i = Anon_devirtualization_1 {}
    i.c()
}

export struct GenericAImpl<T> {
    _t: T,
}

//x:noinline
export function (GenericAImpl<T>).a() {
}

//x:noinline
function generics() {
    {
        let i: A = GenericAImpl<integer> {}
        i.a()
    }
    {
        let mutable i: A = GenericAImpl<integer> {}
        i = GenericAImpl<integer> {}
        i.a()
    }
    {
        let mutable i: A = GenericAImpl<integer> {}
        i = GenericAImpl<byte> {}
        i.a()
    }
}

struct Anon_devirtualization_0 {
    export c_impl: CImpl,
}

export function (self_recv: Anon_devirtualization_0).c() {
    self_recv.c_impl.c()
}

struct Anon_devirtualization_1 {
    export c_impl: CImpl,
}

export function (self_recv: Anon_devirtualization_1).c() {
    self_recv.c_impl.c()
}
