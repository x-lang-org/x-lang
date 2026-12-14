// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/encoding/gob/type_test.go
module gob

import bytes
import reflect
import sync
import testing

struct TypeT {
    id: TypeId,
    str: string,
}

let basic_types: [TypeT] = [
    TypeT { id: t_bool, str: "bool" }, TypeT { id: t_int, str: "int" },
    TypeT { id: t_uint, str: "uint" }, TypeT { id: t_float, str: "float" },
    TypeT { id: t_bytes, str: "bytes" }, TypeT { id: t_string, str: "string" }
]

function get_type_unlocked(name: string, rt: reflect::Type) -> GobType {
    type_lock.lock()
    defer type_lock.unlock()
    let (t, err) = get_base_type(name, rt)
    if err != nil {
        panic("getTypeUnlocked: " + err.error())
    }
    return t
}

// Sanity checks
export function test_basic(mutable t: &testing::T) {
    for tt in basic_types {
        if tt.id.string() != tt.str {
            t.common.errorf("checkType: expected %q got %s", tt.str, tt.id.string())
        }
        if tt.id == 0 {
            t.common.errorf("id for %q is zero", tt.str)
        }
    }
}

// Reregister some basic types to check registration is idempotent.
export function test_reregistration(mutable t: &testing::T) {
    let mutable newtyp = get_type_unlocked("int", reflect::type_for<integer>())
    if newtyp != t_int.gob_type() {
        t.common.errorf("reregistration of %s got new type", newtyp.string())
    }
    newtyp = get_type_unlocked("uint", reflect::type_for<uint>())
    if newtyp != t_uint.gob_type() {
        t.common.errorf("reregistration of %s got new type", newtyp.string())
    }
    newtyp = get_type_unlocked("string", reflect::type_for<string>())
    if newtyp != t_string.gob_type() {
        t.common.errorf("reregistration of %s got new type", newtyp.string())
    }
}

export function test_array_type(mutable t: &testing::T) {
    let a3: [integer; 3] = ([integer; 3])::zero()
    let a3int = get_type_unlocked("foo", reflect::type_of(a3))
    let newa3int = get_type_unlocked("bar", reflect::type_of(a3))
    if a3int != newa3int {
        t.common.errorf("second registration of [3]int creates new type")
    }
    let a4: [integer; 4] = ([integer; 4])::zero()
    let a4int = get_type_unlocked("goo", reflect::type_of(a4))
    if a3int == a4int {
        t.common.errorf("registration of [3]int creates same type as [4]int")
    }
    let b3: [boolean; 3] = ([boolean; 3])::zero()
    let a3bool = get_type_unlocked("", reflect::type_of(b3))
    if a3int == a3bool {
        t.common.errorf("registration of [3]bool creates same type as [3]int")
    }
    let str = a3bool.string()
    let expected = "[3]bool"
    if str != expected {
        t.common.errorf("array printed as %q; expected %q", str, expected)
    }
}

export function test_slice_type(mutable t: &testing::T) {
    let s: [integer] = nil
    let sint = get_type_unlocked("slice", reflect::type_of(s))
    let news: [integer] = nil
    let newsint = get_type_unlocked("slice1", reflect::type_of(news))
    if sint != newsint {
        t.common.errorf("second registration of []int creates new type")
    }
    let b: [boolean] = nil
    let sbool = get_type_unlocked("", reflect::type_of(b))
    if sbool == sint {
        t.common.errorf("registration of []bool creates same type as []int")
    }
    let str = sbool.string()
    let expected = "[]bool"
    if str != expected {
        t.common.errorf("slice printed as %q; expected %q", str, expected)
    }
}

export function test_map_type(mutable t: &testing::T) {
    let m: {string: integer} = nil
    let map_string_int = get_type_unlocked("map", reflect::type_of(m))
    let newm: {string: integer} = nil
    let new_map_string_int = get_type_unlocked("map1", reflect::type_of(newm))
    if map_string_int != new_map_string_int {
        t.common.errorf("second registration of map[string]int creates new type")
    }
    let b: {string: boolean} = nil
    let map_string_bool = get_type_unlocked("", reflect::type_of(b))
    if map_string_bool == map_string_int {
        t.common.errorf("registration of map[string]bool creates same type as map[string]int")
    }
    let str = map_string_bool.string()
    let expected = "map[string]bool"
    if str != expected {
        t.common.errorf("map printed as %q; expected %q", str, expected)
    }
}

export struct Bar {
    export x: string,
}

// This structure has pointers and refers to itself, making it a good test case.
export struct Foo {
    export a: integer,
    export b: int32,
    export c: string,
    export d: [byte],
    export e: &float,
    export f: &&&&float,
    export g: &Bar,
    export h: &Bar,
    export i: &Foo,
}

export function test_struct_type(mutable t: &testing::T) {
    let sstruct = get_type_unlocked("Foo", reflect::type_for<Foo>())
    let str = sstruct.string()
    let expected = "Foo = struct { A int; B int; C string; D bytes; E float; F float; G Bar = struct { X string; }; H Bar; I Foo; }"
    if str != expected {
        t.common.errorf("struct printed as %q; expected %q", str, expected)
    }
}

// Should be OK to register the same type multiple times, as long as they're
// at the same level of indirection.
export function test_registration(t: &testing::T) {
    struct T {
        a: integer,
    }
    register(&T {})
    register(&T {})
}

export struct N1 {}

export struct N2 {}

// See comment in type.go/Register.
export function test_registration_naming(mutable t: &testing::T) {
    let test_cases: [struct { t: any, name: string }] = [struct { t: any, name: string } { t: &N1 {}, name: "*gob.N1" }, struct { t: any, name: string } { t: N2 {}, name: "encoding/gob.N2" }]
    for tc in test_cases {
        register(tc.t)
        let mutable tct = reflect::type_of(tc.t)
        let (ct, _) = name_to_concrete_type.load(tc.name)
        if ct != tct {
            t.common.errorf("nameToConcreteType[%q] = %v, want %v", tc.name, ct, tct)
        }
        if tct.kind() == reflect::POINTER {
            tct = tct.elem()
        }
        {
            let (n, _) = concrete_type_to_name.load(tct)
            if n != tc.name {
                t.common.errorf("concreteTypeToName[%v] got %v, want %v", tct, n, tc.name)
            }
        }
    }
}

export function test_stress_parallel(mutable t: &testing::T) {
    struct T2 {
        export a: integer,
    }
    let c = Channel<boolean>::new()
    const N = 10
    {
        let mutable i = 0
        while i < N {
            concurrently { function() {
                let p = &T2 {}
                register(p)
                let b = &bytes::Buffer {}
                let mutable enc = new_encoder(b)
                let mutable err = enc.encode(p)
                if err != nil {
                    t.common.error("encoder fail:", err)
                }
                let mutable dec = new_decoder(b)
                err = dec.decode(p)
                if err != nil {
                    t.common.error("decoder fail:", err)
                }
                c.send(true)
            }() }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < N {
            c.receive()
            i += 1
        }
    }
}

// Issue 23328. Note that this test name is known to cmd/dist/test.go.
export function test_type_race(mutable t: &testing::T) {
    let c = Channel<boolean>::new()
    let mutable wg = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < 2 {
            wg.add(1)
            concurrently { function(i: integer) {
                defer wg.done()
                let mutable buf = bytes::Buffer {}
                let mutable enc = new_encoder(&buf)
                let mutable dec = new_decoder(&buf)
                let mutable x: any = nil
                when i is {
                    0 => {
                        x = &N1 {}
                    }
                    1 => {
                        x = &N2 {}
                    }
                    _ => {
                        t.common.errorf("bad i %d", i)
                        return
                    }
                }
                let mutable m = ({string: string})::new()
                c.receive()
                {
                    let err = enc.encode(x)
                    if err != nil {
                        t.common.error(err)
                        return
                    }
                }
                {
                    let err = enc.encode(x)
                    if err != nil {
                        t.common.error(err)
                        return
                    }
                }
                {
                    let err = dec.decode(&m)
                    if err == nil {
                        t.common.error("decode unexpectedly succeeded")
                        return
                    }
                }
            }(i) }
            i += 1
        }
    }
    c.close()
    wg.wait()
}
