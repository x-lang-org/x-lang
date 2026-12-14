// errorcheck -0 -m -l
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test escape analysis for function parameters.
// In this test almost everything is BAD except the simplest cases
// where input directly flows to output.

// X 0.0.1 — test/escape_param.x
module escape

function zero() -> integer {
    return 0
}

let mutable sink_inner: any

// in -> out
function param0(p: &integer) -> &integer {
    return p
}

function caller0a() {
    let mutable i = 0
    _ = param0(&i)
}

function caller0b() {
    let mutable i = 0
    sink_inner = param0(&i)
}

// in, in -> out, out
function param1(p1: &integer, p2: &integer) -> (&integer, &integer) {
    return (p1, p2)
}

function caller1() {
    let mutable i = 0
    let mutable j = 0
    (sink_inner, _) = param1(&i, &j)
}

// in -> other in
function param2(p1: &integer, mutable p2: &&integer) {
    *p2 = p1
}

function caller2a() {
    let mutable i = 0
    let mutable p: &integer = nil
    param2(&i, &p)
    _ = p
}

function caller2b() {
    let mutable i = 0
    let mutable p: &integer = nil
    param2(&i, &p)
    sink_inner = p
}

function param_array_self_assign(mutable p: &PairOfPairs) {
    p.pairs[0] = p.pairs[1]
}

function param_array_self_assign_unsafe_index(mutable p: &PairOfPairs) {
    p.pairs[zero()] = p.pairs[1]
    p.pairs[zero() + 1] = p.pairs[1]
}

export struct PairOfPairs {
    pairs: [&Pair; 2],
}

export struct BoxedPair {
    pair: &Pair,
}

export struct WrappedPair {
    pair: Pair,
}

function leak_param(x: any) {
    sink_inner = x
}

function sink_after_self_assignment1(mutable box: &BoxedPair) {
    box.pair.p1 = box.pair.p2
    sink_inner = box.pair.p2
}

function sink_after_self_assignment2(mutable box: &BoxedPair) {
    box.pair.p1 = box.pair.p2
    sink_inner = box.pair
}

function sink_after_self_assignment3(mutable box: &BoxedPair) {
    box.pair.p1 = box.pair.p2
    leak_param(box.pair.p2)
}

function sink_after_self_assignment4(mutable box: &BoxedPair) {
    box.pair.p1 = box.pair.p2
    leak_param(box.pair)
}

function self_assignment_and_unrelated(mutable box1: &BoxedPair, box2: &BoxedPair) {
    box1.pair.p1 = box1.pair.p2
    leak_param(box2.pair.p2)
}

function not_self_assignment1(mutable box1: &BoxedPair, box2: &BoxedPair) {
    box1.pair.p1 = box2.pair.p1
}

function not_self_assignment2(mutable p1: &PairOfPairs, p2: &PairOfPairs) {
    p1.pairs[0] = p2.pairs[1]
}

function not_self_assignment3(mutable p1: &PairOfPairs, p2: &PairOfPairs) {
    p1.pairs[0].p1 = p2.pairs[1].p1
}

function boxed_pair_self_assign(mutable box: &BoxedPair) {
    box.pair.p1 = box.pair.p2
}

function wrapped_pair_self_assign(mutable w: &WrappedPair) {
    w.pair.p1 = w.pair.p2
}

// in -> in
export struct Pair {
    p1: &integer,
    p2: &integer,
}

function param3(mutable p: &Pair) {
    p.p1 = p.p2
}

function caller3a() {
    let mutable i = 0
    let mutable j = 0
    let mutable p = Pair { p1: &i, p2: &j }
    param3(&p)
    _ = p
}

function caller3b() {
    let mutable i = 0
    let mutable j = 0
    let mutable p = Pair { p1: &i, p2: &j }
    param3(&p)
    sink_inner = p
}

// in -> rcvr
function (mutable p: &Pair).param4(i: &integer) {
    p.p1 = i
}

function caller4a() {
    let mutable i = 0
    let mutable p = Pair {}
    p.param4(&i)
    _ = p
}

function caller4b() {
    let mutable i = 0
    let mutable p = Pair {}
    p.param4(&i)
    sink_inner = p
}

// in -> heap
function param5(i: &integer) {
    sink_inner = i
}

function caller5() {
    let mutable i = 0
    param5(&i)
}

// *in -> heap
function param6(i: &&&integer) {
    sink_inner = *i
}

function caller6a() {
    let mutable i = 0
    let mutable p = &i
    let mutable p2 = &p
    param6(&p2)
}

// **in -> heap
function param7(i: &&&integer) {
    sink_inner = **i
}

function caller7() {
    let mutable i = 0
    let mutable p = &i
    let mutable p2 = &p
    param7(&p2)
}

// **in -> heap
function param8(i: &&integer) {
    sink_inner = **i
}

function caller8() {
    let mutable i = 0
    let mutable p = &i
    param8(&p)
}

// *in -> out
function param9(p: &&&integer) -> &&integer {
    return *p
}

function caller9a() {
    let mutable i = 0
    let mutable p = &i
    let mutable p2 = &p
    _ = param9(&p2)
}

function caller9b() {
    let mutable i = 0
    let mutable p = &i
    let mutable p2 = &p
    sink_inner = param9(&p2)
}

// **in -> out
function param10(p: &&&integer) -> &integer {
    return **p
}

function caller10a() {
    let mutable i = 0
    let mutable p = &i
    let mutable p2 = &p
    _ = param10(&p2)
}

function caller10b() {
    let mutable i = 0
    let mutable p = &i
    let mutable p2 = &p
    sink_inner = param10(&p2)
}

// in escapes to heap (address of param taken and returned)
function param11(mutable i: &&integer) -> &&&integer {
    return &i
}

function caller11a() {
    let mutable i = 0
    let mutable p = &i
    _ = param11(&p)
}

function caller11b() {
    let mutable i = 0
    let mutable p = &i
    sink_inner = param11(&p)
}

function caller11c() {
    let mutable i = 0
    let mutable p = &i
    sink_inner = *param11(&p)
}

function caller11d() {
    let mutable i = 0
    let mutable p = &i
    let p2 = &p
    sink_inner = param11(p2)
}

// &in -> rcvr
export struct Indir {
    p: &&&integer,
}

function (mutable r: &Indir).param12(mutable i: &&integer) {
    r.p = &i
}

function caller12a() {
    let mutable i = 0
    let mutable p = &i
    let mutable r = Indir {}
    r.param12(&p)
    _ = r
}

function caller12b() {
    let mutable i = 0
    let mutable p = &i
    let mutable r = &Indir {}
    r.param12(&p)
    _ = r
}

function caller12c() {
    let mutable i = 0
    let mutable p = &i
    let mutable r = Indir {}
    r.param12(&p)
    sink_inner = r
}

function caller12d() {
    let mutable i = 0
    let mutable p = &i
    let mutable r = Indir {}
    r.param12(&p)
    sink_inner = **r.p
}

// in -> value rcvr
export struct Val {
    p: &&integer,
}

function (mutable v: Val).param13(i: &integer) {
    *v.p = i
}

function caller13a() {
    let mutable i = 0
    let mutable p: &integer = nil
    let mutable v = Val {}
    v.p = &p
    v.param13(&i)
    _ = v
}

function caller13b() {
    let mutable i = 0
    let mutable p: &integer = nil
    let v = Val { p: &p }
    v.param13(&i)
    _ = v
}

function caller13c() {
    let mutable i = 0
    let mutable p: &integer = nil
    let v = &Val { p: &p }
    v.param13(&i)
    _ = v
}

function caller13d() {
    let mutable i = 0
    let mutable p: &integer = nil
    let mutable v = Val {}
    v.p = &p
    v.param13(&i)
    sink_inner = v
}

function caller13e() {
    let mutable i = 0
    let mutable p: &integer = nil
    let v = Val { p: &p }
    v.param13(&i)
    sink_inner = v
}

function caller13f() {
    let mutable i = 0
    let mutable p: &integer = nil
    let v = &Val { p: &p }
    v.param13(&i)
    sink_inner = v
}

function caller13g() {
    let mutable i = 0
    let mutable p: &integer = nil
    let v = Val { p: &p }
    v.param13(&i)
    sink_inner = *v.p
}

function caller13h() {
    let mutable i = 0
    let mutable p: &integer = nil
    let v = &Val { p: &p }
    v.param13(&i)
    sink_inner = **v.p
}

export struct Node {
    p: &Node,
}

export let mutable sink: &Node

function f(x: &Node) {
    sink = &Node { p: x.p }
}

function g(x: &Node) -> &Node {
    return &Node { p: x.p }
}

function h(x: &Node) {
    let y = &Node { p: x }
    sink = g(y)
    f(y)
}

// Convert to a non-direct interface, require an allocation and
// copy x to heap (not to result).
function param14a(x: [&integer; 4]) -> any {
    return x
}

// Convert to a direct interface, does not need an allocation.
// So x only leaks to result.
function param14b(x: &integer) -> any {
    return x
}
