// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/reflect/iter_test.x
module reflect_test

import iter
import maps
import reflect
import reflect as .
import testing

export type N = int8

export function test_value_seq(t: &testing::T) {
    let m: {string: integer} = { "1": 1, "2": 2, "3": 3, "4": 4 }
    let c = Channel<integer>::new(3)
    for i in 0..<3 {
        c.send(i)
    }
    c.close()
    let tests: [struct { name: string, val: Value, check: (&testing::T, iter::Seq<Value>) -> unit }] = [struct { name: string, val: reflect::Value, check: (&testing::T, iter::Seq<reflect::Value>) -> unit } { name: "int", val: value_of(4), check: function(mutable t: &testing::T, s: iter::Seq<Value>) {
        let mutable i = 0 as int64
        for v in s {
            if v.int() != i {
                t.fatalf("got %d, want %d", v.int(), i)
            }
            i += 1
        }
        if i != 4 {
            t.fatalf("should loop four times")
        }
    } }, struct { name: string, val: reflect::Value, check: (&testing::T, iter::Seq<reflect::Value>) -> unit } { name: "int8", val: value_of(4 as int8), check: function(mutable t: &testing::T, s: iter::Seq<Value>) {
        let mutable i = 0 as int8
        for v in s {
            if assert_as<int8>(v.interface()) != i {
                t.fatalf("got %d, want %d", v.int(), i)
            }
            i += 1
        }
        if i != 4 {
            t.fatalf("should loop four times")
        }
    } }, struct { name: string, val: reflect::Value, check: (&testing::T, iter::Seq<reflect::Value>) -> unit } { name: "uint", val: value_of(4 as uint64), check: function(mutable t: &testing::T, s: iter::Seq<Value>) {
        let mutable i = 0 as uint64
        for v in s {
            if v.uint() != i {
                t.fatalf("got %d, want %d", v.uint(), i)
            }
            i += 1
        }
        if i != 4 {
            t.fatalf("should loop four times")
        }
    } }, struct { name: string, val: reflect::Value, check: (&testing::T, iter::Seq<reflect::Value>) -> unit } { name: "uint8", val: value_of(4 as uint8), check: function(mutable t: &testing::T, s: iter::Seq<Value>) {
        let mutable i = 0 as uint8
        for v in s {
            if assert_as<uint8>(v.interface()) != i {
                t.fatalf("got %d, want %d", v.int(), i)
            }
            i += 1
        }
        if i != 4 {
            t.fatalf("should loop four times")
        }
    } }, struct { name: string, val: reflect::Value, check: (&testing::T, iter::Seq<reflect::Value>) -> unit } { name: "*[4]int", val: value_of(&([integer; 4]) { 1, 2, 3, 4 }), check: function(mutable t: &testing::T, s: iter::Seq<Value>) {
        let mutable i = 0 as int64
        for v in s {
            if v.int() != i {
                t.fatalf("got %d, want %d", v.int(), i)
            }
            i += 1
        }
        if i != 4 {
            t.fatalf("should loop four times")
        }
    } }, struct { name: string, val: reflect::Value, check: (&testing::T, iter::Seq<reflect::Value>) -> unit } { name: "nil *[3]int", val: value_of(nil as &[integer; 3]), check: function(mutable t: &testing::T, s: iter::Seq<Value>) {
        let mutable i = 0 as int64
        for v in s {
            if v.int() != i {
                t.fatalf("got %d, want %d", v.int(), i)
            }
            i += 1
        }
        if i != 3 {
            t.fatalf("should loop three times, got %d", i)
        }
    } }, struct { name: string, val: reflect::Value, check: (&testing::T, iter::Seq<reflect::Value>) -> unit } { name: "[4]int", val: value_of(([integer; 4]) { 1, 2, 3, 4 }), check: function(mutable t: &testing::T, s: iter::Seq<Value>) {
        let mutable i = 0 as int64
        for v in s {
            if v.int() != i {
                t.fatalf("got %d, want %d", v.int(), i)
            }
            i += 1
        }
        if i != 4 {
            t.fatalf("should loop four times")
        }
    } }, struct { name: string, val: reflect::Value, check: (&testing::T, iter::Seq<reflect::Value>) -> unit } { name: "[]int", val: value_of(([integer]) { 1, 2, 3, 4 }), check: function(mutable t: &testing::T, s: iter::Seq<Value>) {
        let mutable i = 0 as int64
        for v in s {
            if v.int() != i {
                t.fatalf("got %d, want %d", v.int(), i)
            }
            i += 1
        }
        if i != 4 {
            t.fatalf("should loop four times")
        }
    } }, struct { name: string, val: reflect::Value, check: (&testing::T, iter::Seq<reflect::Value>) -> unit } { name: "string", val: value_of("12语言"), check: function(mutable t: &testing::T, s: iter::Seq<Value>) {
        let mutable i = 0 as int64
        let indexes: [int64] = [0, 1, 2, 5]
        for v in s {
            if v.int() != indexes[i] {
                t.fatalf("got %d, want %d", v.int(), indexes[i])
            }
            i += 1
        }
        if i != 4 {
            t.fatalf("should loop four times")
        }
    } }, struct { name: string, val: reflect::Value, check: (&testing::T, iter::Seq<reflect::Value>) -> unit } { name: "map[string]int", val: value_of(m), check: function(mutable t: &testing::T, s: iter::Seq<Value>) {
        let copy = maps::clone(m)
        for v in s {
            {
                let (_, ok) = copy[v.string()]
                if not ok {
                    t.fatalf("unexpected %v", v.interface())
                }
            }
            copy.remove(v.string())
        }
        if copy.length() != 0 {
            t.fatalf("should loop four times")
        }
    } }, struct { name: string, val: reflect::Value, check: (&testing::T, iter::Seq<reflect::Value>) -> unit } { name: "chan int", val: value_of(c), check: function(mutable t: &testing::T, s: iter::Seq<Value>) {
        let mutable i = 0
        let mutable m: {int64: boolean} = { 0: false, 1: false, 2: false }
        for v in s {
            {
                let (b, ok) = m[v.int()]
                if not ok or b {
                    t.fatalf("unexpected %v", v.interface())
                }
            }
            m[v.int()] = true
            i += 1
        }
        if i != 3 {
            t.fatalf("should loop three times")
        }
    } }, struct { name: string, val: reflect::Value, check: (&testing::T, iter::Seq<reflect::Value>) -> unit } { name: "func", val: value_of(function(yield: (integer) -> boolean) {
        for i in 0..<4 {
            if not yield(i) {
                return
            }
        }
    }), check: function(mutable t: &testing::T, s: iter::Seq<Value>) {
        let mutable i = 0 as int64
        for v in s {
            if v.int() != i {
                t.fatalf("got %d, want %d", v.int(), i)
            }
            i += 1
        }
        if i != 4 {
            t.fatalf("should loop four times")
        }
    } }, struct { name: string, val: reflect::Value, check: (&testing::T, iter::Seq<reflect::Value>) -> unit } { name: "method", val: value_of(MethodIter {}).method_by_name("seq"), check: function(mutable t: &testing::T, s: iter::Seq<Value>) {
        let mutable i = 0 as int64
        for v in s {
            if v.int() != i {
                t.fatalf("got %d, want %d", v.int(), i)
            }
            i += 1
        }
        if i != 4 {
            t.fatalf("should loop four times")
        }
    } }, struct { name: string, val: reflect::Value, check: (&testing::T, iter::Seq<reflect::Value>) -> unit } { name: "type N int8", val: value_of(4 as N), check: function(mutable t: &testing::T, s: iter::Seq<Value>) {
        let mutable i = 0 as N
        for v in s {
            if v.int() != i as int64 {
                t.fatalf("got %d, want %d", v.int(), i)
            }
            i += 1
            if v.type() != reflect::type_of(i) {
                t.fatalf("got %s, want %s", v.type(), reflect::type_of(i))
            }
        }
        if i != 4 {
            t.fatalf("should loop four times")
        }
    } }]
    for tc in tests {
        let seq = tc.val.seq()
        tc.check(t, seq)
    }
}

export function test_value_seq2(t: &testing::T) {
    let m: {string: integer} = { "1": 1, "2": 2, "3": 3, "4": 4 }
    let tests: [struct { name: string, val: Value, check: (&testing::T, iter::Seq2<Value, Value>) -> unit }] = [struct { name: string, val: reflect::Value, check: (&testing::T, iter::Seq2<reflect::Value, reflect::Value>) -> unit } { name: "*[4]int", val: value_of(&([integer; 4]) { 1, 2, 3, 4 }), check: function(mutable t: &testing::T, s: iter::Seq2<Value, Value>) {
        let mutable i = 0 as int64
        for (v1, v2) in s {
            if v1.int() != i {
                t.fatalf("got %d, want %d", v1.int(), i)
            }
            i += 1
            if v2.int() != i {
                t.fatalf("got %d, want %d", v2.int(), i)
            }
        }
        if i != 4 {
            t.fatalf("should loop four times")
        }
    } }, struct { name: string, val: reflect::Value, check: (&testing::T, iter::Seq2<reflect::Value, reflect::Value>) -> unit } { name: "[4]int", val: value_of(([integer; 4]) { 1, 2, 3, 4 }), check: function(mutable t: &testing::T, s: iter::Seq2<Value, Value>) {
        let mutable i = 0 as int64
        for (v1, v2) in s {
            if v1.int() != i {
                t.fatalf("got %d, want %d", v1.int(), i)
            }
            i += 1
            if v2.int() != i {
                t.fatalf("got %d, want %d", v2.int(), i)
            }
        }
        if i != 4 {
            t.fatalf("should loop four times")
        }
    } }, struct { name: string, val: reflect::Value, check: (&testing::T, iter::Seq2<reflect::Value, reflect::Value>) -> unit } { name: "[]int", val: value_of(([integer]) { 1, 2, 3, 4 }), check: function(mutable t: &testing::T, s: iter::Seq2<Value, Value>) {
        let mutable i = 0 as int64
        for (v1, v2) in s {
            if v1.int() != i {
                t.fatalf("got %d, want %d", v1.int(), i)
            }
            i += 1
            if v2.int() != i {
                t.fatalf("got %d, want %d", v2.int(), i)
            }
        }
        if i != 4 {
            t.fatalf("should loop four times")
        }
    } }, struct { name: string, val: reflect::Value, check: (&testing::T, iter::Seq2<reflect::Value, reflect::Value>) -> unit } { name: "string", val: value_of("12语言"), check: function(mutable t: &testing::T, s: iter::Seq2<Value, Value>) {
        let (next, stop) = iter::pull2(s)
        defer stop()
        let mutable i = 0 as int64
        for (j, s) in "12语言" {
            let (v1, v2, ok) = next()
            if not ok {
                t.fatalf("should loop four times")
            }
            if v1.int() != j as int64 {
                t.fatalf("got %d, want %d", v1.int(), j)
            }
            if v2.interface() != s {
                t.fatalf("got %v, want %v", v2.interface(), s)
            }
            i += 1
        }
        if i != 4 {
            t.fatalf("should loop four times")
        }
    } }, struct { name: string, val: reflect::Value, check: (&testing::T, iter::Seq2<reflect::Value, reflect::Value>) -> unit } { name: "map[string]int", val: value_of(m), check: function(mutable t: &testing::T, s: iter::Seq2<Value, Value>) {
        let copy = maps::clone(m)
        for (v1, v2) in s {
            let (v, ok) = copy[v1.string()]
            if not ok {
                t.fatalf("unexpected %v", v1.string())
            }
            if v != v2.interface() {
                t.fatalf("got %v, want %d", v2.interface(), v)
            }
            copy.remove(v1.string())
        }
        if copy.length() != 0 {
            t.fatalf("should loop four times")
        }
    } }, struct { name: string, val: reflect::Value, check: (&testing::T, iter::Seq2<reflect::Value, reflect::Value>) -> unit } { name: "func", val: value_of(function(f: (integer, integer) -> boolean) {
        for i in 0..<4 {
            f(i, i + 1)
        }
    }), check: function(mutable t: &testing::T, s: iter::Seq2<Value, Value>) {
        let mutable i = 0 as int64
        for (v1, v2) in s {
            if v1.int() != i {
                t.fatalf("got %d, want %d", v1.int(), i)
            }
            i += 1
            if v2.int() != i {
                t.fatalf("got %d, want %d", v2.int(), i)
            }
        }
        if i != 4 {
            t.fatalf("should loop four times")
        }
    } }, struct { name: string, val: reflect::Value, check: (&testing::T, iter::Seq2<reflect::Value, reflect::Value>) -> unit } { name: "method", val: value_of(MethodIter2 {}).method_by_name("seq2"), check: function(mutable t: &testing::T, s: iter::Seq2<Value, Value>) {
        let mutable i = 0 as int64
        for (v1, v2) in s {
            if v1.int() != i {
                t.fatalf("got %d, want %d", v1.int(), i)
            }
            i += 1
            if v2.int() != i {
                t.fatalf("got %d, want %d", v2.int(), i)
            }
        }
        if i != 4 {
            t.fatalf("should loop four times")
        }
    } }, struct { name: string, val: reflect::Value, check: (&testing::T, iter::Seq2<reflect::Value, reflect::Value>) -> unit } { name: "[4]N", val: value_of(([N; 4]) { 0, 1, 2, 3 }), check: function(mutable t: &testing::T, s: iter::Seq2<Value, Value>) {
        let mutable i = 0 as N
        for (v1, v2) in s {
            if v1.int() != i as int64 {
                t.fatalf("got %d, want %d", v1.int(), i)
            }
            if v2.int() != i as int64 {
                t.fatalf("got %d, want %d", v2.int(), i)
            }
            i += 1
            if v2.type() != reflect::type_of(i) {
                t.fatalf("got %s, want %s", v2.type(), reflect::type_of(i))
            }
        }
        if i != 4 {
            t.fatalf("should loop four times")
        }
    } }, struct { name: string, val: reflect::Value, check: (&testing::T, iter::Seq2<reflect::Value, reflect::Value>) -> unit } { name: "[]N", val: value_of(([N]) { 1, 2, 3, 4 }), check: function(mutable t: &testing::T, s: iter::Seq2<Value, Value>) {
        let mutable i = 0 as N
        for (v1, v2) in s {
            if v1.int() != i as int64 {
                t.fatalf("got %d, want %d", v1.int(), i)
            }
            i += 1
            if v2.int() != i as int64 {
                t.fatalf("got %d, want %d", v2.int(), i)
            }
            if v2.type() != reflect::type_of(i) {
                t.fatalf("got %s, want %s", v2.type(), reflect::type_of(i))
            }
        }
        if i != 4 {
            t.fatalf("should loop four times")
        }
    } }]
    for tc in tests {
        let seq = tc.val.seq2()
        tc.check(t, seq)
    }
}

// MethodIter is a type from which we can derive a method
// value that is an iter.Seq.
struct MethodIter {}

export function (MethodIter).seq(yield: (integer) -> boolean) {
    for i in 0..<4 {
        if not yield(i) {
            return
        }
    }
}

// For Type.CanSeq test.
export function (MethodIter).non_seq(yield: (integer) -> unit) {
}

// MethodIter2 is a type from which we can derive a method
// value that is an iter.Seq2.
struct MethodIter2 {}

export function (MethodIter2).seq2(yield: (integer, integer) -> boolean) {
    for i in 0..<4 {
        if not yield(i, i + 1) {
            return
        }
    }
}

// For Type.CanSeq2 test.
export function (MethodIter2).non_seq2(yield: (integer, integer) -> unit) {
}

export function test_seq_ret_named_bool(mutable t: &testing::T) {
    // Note: Type.Name() == "bool" is a incorrect check,
    // the named boolean type below will pass the incorrect check.
    type Bool = boolean
    let v = value_of(function(_: (integer) -> Bool) {
    })
    if v.type().can_seq() {
        t.fatal("got true, want false")
    }
    should_panic("reflect: func(func(int) reflect_test.Bool) cannot produce iter.Seq[Value]", function() {
        v.seq()
    })
    let v2 = value_of(function(_: (integer, integer) -> Bool) {
    })
    if v2.type().can_seq() {
        t.fatal("got true, want false")
    }
    should_panic("func(func(int, int) reflect_test.Bool) cannot produce iter.Seq2[Value, Value]", function() {
        v2.seq2()
    })
}
