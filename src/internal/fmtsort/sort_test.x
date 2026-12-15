// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/internal/fmtsort/sort_test.x
module fmtsort_test

import cmp
import fmt
import internal.fmtsort
import math
import reflect
import runtime
import slices
import strings
import testing
import unsafe

let compare_tests: [[reflect::Value]] = [
    ct(reflect::type_of(0 as integer), -1, 0, 1), ct(reflect::type_of(0 as int8), -1, 0, 1),
    ct(reflect::type_of(0 as int16), -1, 0, 1), ct(reflect::type_of(0 as int32), -1, 0, 1),
    ct(reflect::type_of(0 as int64), -1, 0, 1), ct(reflect::type_of(0 as uint), 0, 1, 5),
    ct(reflect::type_of(0 as uint8), 0, 1, 5), ct(reflect::type_of(0 as uint16), 0, 1, 5),
    ct(reflect::type_of(0 as uint32), 0, 1, 5), ct(reflect::type_of(0 as uint64), 0, 1, 5),
    ct(reflect::type_of(0 as uintptr), 0, 1, 5),
    ct(reflect::type_of("" as string), "", "a", "ab"),
    ct(reflect::type_of(0 as float32), math::nan(), math::inf(-1), -1e10, 0, 1e10, math::inf(1)),
    ct(reflect::type_of(0 as float), math::nan(), math::inf(-1), -1e10, 0, 1e10, math::inf(1)),
    ct(reflect::type_of((0 + 1i) as complex32), -1 - 1i, -1 + 0i, -1 + 1i, 0 - 1i, 0 + 0i, 0 + 1i, 1 - 1i, 1 + 0i, 1 + 1i),
    ct(reflect::type_of((0 + 1i) as complex64), -1 - 1i, -1 + 0i, -1 + 1i, 0 - 1i, 0 + 0i, 0 + 1i, 1 - 1i, 1 + 0i, 1 + 1i),
    ct(reflect::type_of(false), false, true),
    ct(reflect::type_of(&ints[0]), &ints[0], &ints[1], &ints[2]),
    ct(reflect::type_of((&ints[0]) as unsafe::Pointer), (&ints[0]) as unsafe::Pointer, (&ints[1]) as unsafe::Pointer, (&ints[2]) as unsafe::Pointer),
    ct(reflect::type_of(chans[0]), chans[0], chans[1], chans[2]),
    ct(reflect::type_of(Toy {}), Toy { a: 0, b: 1 }, Toy { a: 0, b: 2 }, Toy { a: 1, b: -1 }, Toy { a: 1, b: 1 }),
    ct(reflect::type_of(([integer; 2])::zero()), ([integer; 2]) { 1, 1 }, ([integer; 2]) { 1, 2 }, ([integer; 2]) { 2, 0 }),
    ct(reflect::type_of(0 as any), i_face, 1, 2, 3)
]

let mutable i_face: any

function ct(typ: reflect::Type, args: [any]...) -> [reflect::Value] {
    let mutable value = ([reflect::Value])::with_length(args.length())
    for (i, v) in args {
        let mutable x = reflect::value_of(v)
        if not x.is_valid() {
            x = reflect::zero(typ)
        } else {
            x = x.convert(typ)
        }
        value[i] = x
    }
    return value
}

export function test_compare(mutable t: &testing::T) {
    for test in compare_tests {
        for (i, v0) in test {
            for (j, v1) in test {
                let c = fmtsort::compare(v0, v1)
                let mutable expect: integer = 0
                when {
                    i == j => {
                        expect = 0
                    }
                    i < j => {
                        expect = -1
                    }
                    i > j => {
                        expect = 1
                    }
                }
                if c != expect {
                    t.errorf("%s: compare(%v,%v)=%d; expect %d", v0.type(), v0, v1, c, expect)
                }
            }
        }
    }
}

struct SortTest {
    data: any,
    print: string,
}

let sort_tests: [SortTest] = [SortTest { data: ({integer: string}) { 7: "bar", -3: "foo" }, print: "-3:foo 7:bar" }, SortTest { data: ({uint8: string}) { 7: "bar", 3: "foo" }, print: "3:foo 7:bar" }, SortTest { data: ({string: string}) { "7": "bar", "3": "foo" }, print: "3:foo 7:bar" }, SortTest { data: ({float: string}) { 7: "bar", -3: "foo", math::nan(): "nan", math::inf(0): "inf" }, print: "NaN:nan -3:foo 7:bar +Inf:inf" }, SortTest { data: ({complex64: string}) {
    7 + 2i: "bar2",
    7 + 1i: "bar",
    -3: "foo",
    complex(math::nan(), 0i): "nan",
    complex(math::inf(0), 0i): "inf",
}, print: "(NaN+0i):nan (-3+0i):foo (7+1i):bar (7+2i):bar2 (+Inf+0i):inf" }, SortTest { data: ({boolean: string}) { true: "true", false: "false" }, print: "false:false true:true" }, SortTest { data: chan_map(), print: "CHAN0:0 CHAN1:1 CHAN2:2" }, SortTest { data: pointer_map(), print: "PTR0:0 PTR1:1 PTR2:2" }, SortTest { data: unsafe_pointer_map(), print: "UNSAFEPTR0:0 UNSAFEPTR1:1 UNSAFEPTR2:2" }, SortTest { data: ({Toy: string}) { Toy { a: 7, b: 2 }: "72", Toy { a: 7, b: 1 }: "71", Toy { a: 3, b: 4 }: "34" }, print: "{3 4}:34 {7 1}:71 {7 2}:72" }, SortTest { data: ({[integer; 2]: string}) {
    ([integer; 2]) { 7, 2 }: "72",
    ([integer; 2]) { 7, 1 }: "71",
    ([integer; 2]) { 3, 4 }: "34",
}, print: "[3 4]:34 [7 1]:71 [7 2]:72" }]

function sprint(data: any) -> string {
    let om = fmtsort::sort(reflect::value_of(data))
    if om == nil {
        return "nil"
    }
    let mutable b = &strings::Builder {}
    for (i, m) in om {
        if i > 0 {
            b.write_rune(' ')
        }
        b.write_string(sprint_key(m.key))
        b.write_rune(':')
        fmt::fprint(b, m.value)
    }
    return b.string()
}

// sprint_key formats a reflect.Value but gives reproducible values for some
// problematic types such as pointers. Note that it only does special handling
// for the troublesome types used in the test cases; it is not a general
// printer.
function sprint_key(key: reflect::Value) -> string {
    {
        let str = key.type().string()
        when str is {
            "*int" => {
                let ptr = assert_as<&integer>(key.interface())
                for i in 0..<ints.length() {
                    if ptr == &ints[i] {
                        return fmt::sprintf("PTR%d", i)
                    }
                }
                return "PTR???"
            }
            "unsafe.Pointer" => {
                let ptr = assert_as<unsafe::Pointer>(key.interface())
                for i in 0..<ints.length() {
                    if ptr == (&ints[i]) as unsafe::Pointer {
                        return fmt::sprintf("UNSAFEPTR%d", i)
                    }
                }
                return "UNSAFEPTR???"
            }
            "chan int" => {
                let c = assert_as<Channel<integer>>(key.interface())
                for i in 0..<chans.length() {
                    if c == chans[i] {
                        return fmt::sprintf("CHAN%d", i)
                    }
                }
                return "CHAN???"
            }
            _ => {
                return fmt::sprint(key)
            }
        }
    }
}

let mutable ints: [integer; 3]

let chans = make_chans()

let mutable pin: runtime::Pinner

function make_chans() -> [Channel<integer>] {
    let cs: [Channel<integer>] = [Channel<integer>::new(), Channel<integer>::new(), Channel<integer>::new()]
    for i in 0..<cs.length() {
        pin.pin(reflect::value_of(cs[i]).unsafe_pointer())
    }
    slices::sort_func(cs, function(a: Channel<integer>, b: Channel<integer>) -> integer {
        return cmp::compare(reflect::value_of(a).pointer(), reflect::value_of(b).pointer())
    })
    return cs
}

function pointer_map() -> {&integer: string} {
    let mutable m = ({&integer: string})::new()
    {
        let mutable i = 2
        while i >= 0 {
            m[&ints[i]] = fmt::sprint(i)
            i -= 1
        }
    }
    return m
}

function unsafe_pointer_map() -> {unsafe::Pointer: string} {
    let mutable m = ({unsafe::Pointer: string})::new()
    {
        let mutable i = 2
        while i >= 0 {
            m[(&ints[i]) as unsafe::Pointer] = fmt::sprint(i)
            i -= 1
        }
    }
    return m
}

function chan_map() -> {Channel<integer>: string} {
    let mutable m = ({Channel<integer>: string})::new()
    {
        let mutable i = 2
        while i >= 0 {
            m[chans[i]] = fmt::sprint(i)
            i -= 1
        }
    }
    return m
}

struct Toy {
    export a: integer,
    b: integer,
}

export function test_order(mutable t: &testing::T) {
    for test in sort_tests {
        let got = sprint(test.data)
        if got != test.print {
            t.errorf("%s: got %q, want %q", reflect::type_of(test.data), got, test.print)
        }
    }
}

export function test_interface(mutable t: &testing::T) {
    let m: {any: string} = {
        ([integer; 2]) { 1, 0 }: "",
        ([integer; 2]) { 0, 1 }: "",
        true: "",
        false: "",
        3.1: "",
        2.1: "",
        1.1: "",
        math::nan(): "",
        3: "",
        2: "",
        1: "",
        "c": "",
        "b": "",
        "a": "",
        struct { x: integer, y: integer } { x: 1, y: 0 }: "",
        struct { x: integer, y: integer } { x: 0, y: 1 }: "",
    }
    let got = sprint(m)
    let type_groups = ["NaN: 1.1: 2.1: 3.1:", "false: true:", "1: 2: 3:", "a: b: c:", "[0 1]: [1 0]:", "{0 1}: {1 0}:"]
    for g in type_groups {
        if not strings::contains(got, g) {
            t.errorf("sorted map should contain %q", g)
        }
    }
}
