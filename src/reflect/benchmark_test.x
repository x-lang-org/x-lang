// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/reflect/benchmark_test.go
module reflect_test

import fmt
import reflect as .
import strconv
import testing
import time
import unsafe as _

//go:linkname source_all reflect.sourceAll
let source_all = struct { export bool: Value, export string: Value, export bytes: Value, export named_bytes: Value, export bytes_array: Value, export slice_any: Value, export map_string_any: Value } {
    bool: value_of(&boolean::zero()).elem(),
    string: value_of(&string::zero()).elem(),
    bytes: value_of(&([byte])::zero()).elem(),
    named_bytes: value_of(&NamedBytes::zero()).elem(),
    bytes_array: value_of(&([byte; 32])::zero()).elem(),
    slice_any: value_of(&([any])::zero()).elem(),
    map_string_any: value_of(&({string: any})::zero()).elem(),
}

//go:linkname sink_all reflect.sinkAll
let mutable sink_all: struct { export raw_bool: boolean, export raw_string: string, export raw_bytes: [byte], export raw_int: integer }

//go:linkname benchmark_bool reflect.BenchmarkBool
export function benchmark_bool(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            sink_all.raw_bool = source_all.bool.bool()
            i += 1
        }
    }
}

//go:linkname benchmark_string reflect.BenchmarkString
export function benchmark_string(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            sink_all.raw_string = source_all.string.string()
            i += 1
        }
    }
}

//go:linkname benchmark_bytes reflect.BenchmarkBytes
export function benchmark_bytes(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            sink_all.raw_bytes = source_all.bytes.bytes()
            i += 1
        }
    }
}

//go:linkname benchmark_named_bytes reflect.BenchmarkNamedBytes
export function benchmark_named_bytes(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            sink_all.raw_bytes = source_all.named_bytes.bytes()
            i += 1
        }
    }
}

//go:linkname benchmark_bytes_array reflect.BenchmarkBytesArray
export function benchmark_bytes_array(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            sink_all.raw_bytes = source_all.bytes_array.bytes()
            i += 1
        }
    }
}

//go:linkname benchmark_slice_len reflect.BenchmarkSliceLen
export function benchmark_slice_len(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            sink_all.raw_int = source_all.slice_any.len()
            i += 1
        }
    }
}

//go:linkname benchmark_map_len reflect.BenchmarkMapLen
export function benchmark_map_len(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            sink_all.raw_int = source_all.map_string_any.len()
            i += 1
        }
    }
}

//go:linkname benchmark_string_len reflect.BenchmarkStringLen
export function benchmark_string_len(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            sink_all.raw_int = source_all.string.len()
            i += 1
        }
    }
}

//go:linkname benchmark_array_len reflect.BenchmarkArrayLen
export function benchmark_array_len(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            sink_all.raw_int = source_all.bytes_array.len()
            i += 1
        }
    }
}

//go:linkname benchmark_slice_cap reflect.BenchmarkSliceCap
export function benchmark_slice_cap(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            sink_all.raw_int = source_all.slice_any.cap()
            i += 1
        }
    }
}

//go:linkname benchmark_deep_equal reflect.BenchmarkDeepEqual
export function benchmark_deep_equal(mutable b: &testing::B) {
    for bb in deep_equal_perf_tests {
        b.run(value_of(bb.x).type().string(), function(mutable b: &testing::B) {
            b.report_allocs()
            {
                let mutable i = 0
                while i < b.n {
                    sink = deep_equal(bb.x, bb.y)
                    i += 1
                }
            }
        })
    }
}

//go:linkname benchmark_maps_deep_equal reflect.BenchmarkMapsDeepEqual
export function benchmark_maps_deep_equal(b: &testing::B) {
    let m1 = { 1: 1, 2: 2 }
    let m2 = { 1: 1, 2: 2 }
    {
        let mutable i = 0
        while i < b.n {
            deep_equal(m1, m2)
            i += 1
        }
    }
}

//go:linkname benchmark_is_zero reflect.BenchmarkIsZero
export function benchmark_is_zero(mutable b: &testing::B) {
    struct Int4 {
        a: integer,
        b: integer,
        c: integer,
        d: integer,
    }
    struct Int1024 {
        a: [integer; 1024],
    }
    struct Int512 {
        a1: [S; 16],
        a2: [S; 16],
        a3: [S; 16],
        a4: [S; 16],
        a5: [S; 16],
        a6: [S; 16],
        a7: [S; 16],
        a8: [S; 16],
        a9: [S; 16],
        a10: [S; 16],
        a11: [S; 16],
        a12: [S; 16],
        a13: [S; 16],
        a14: [S; 16],
        a15: [S; 16],
        a16: [S; 16],
    }
    let mutable s = struct { export array_comparable: [T; 4], export array_incomparable: [Complex; 4], export struct_comparable: T, export struct_incomparable: Complex, export array_int_4: [integer; 4], export array_int_1024: [integer; 1024], export array_int_1024_no_zero: [integer; 1024], export struct4_int: Int4, export array_struct4_int_1024: [Int4; 256], export array_chan_int_1024: [Channel<integer>; 1024], export struct_int_512: Int512 } {}
    s.array_int_1024_no_zero[512] = 1
    let source = value_of(s)
    for (field, value) in source.fields() {
        b.run(field.name, function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    sink = value.is_zero()
                    i += 1
                }
            }
        })
    }
}

//go:linkname benchmark_set_zero reflect.BenchmarkSetZero
export function benchmark_set_zero(mutable b: &testing::B) {
    let source = value_of(&struct { export bool: boolean, export int: int64, export uint: uint64, export float: float, export complex: complex64, export array: [Value; 4], export chan: Channel<Value>, export func: () -> Value, export interface: interface { function string() -> string }, export map: {string: Value}, export pointer: &Value, export slice: [Value], export string: string, export struct: Value } {}).elem()
    for (field, value) in source.fields() {
        let name = field.name
        let zero = zero(value.type())
        b.run(name + "/Direct", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    value.set_zero()
                    i += 1
                }
            }
        })
        b.run(name + "/CachedZero", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    value.set(zero)
                    i += 1
                }
            }
        })
        b.run(name + "/NewZero", function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    value.set(zero(value.type()))
                    i += 1
                }
            }
        })
    }
}

//go:linkname benchmark_zero reflect.BenchmarkZero
// benchmark_zero overlaps some with BenchmarkSetZero,
// but the inputs are set up differently to exercise
// different optimizations.
export function benchmark_zero(mutable b: &testing::B) {
    struct Bm {
        name: string,
        zero: Value,
        non_zero: Value,
        size: integer,
    }
    struct Small {
        export a: int64,
        export b: boolean,
        export c: boolean,
    }
    struct Big {
        export a: int64,
        export b: boolean,
        export c: boolean,
        export d: [byte; 1008],
    }
    let entry = function(name: string, zero: any, non_zero: any) -> Bm {
        return Bm { name: name, zero: value_of(zero), non_zero: value_of(non_zero).elem(), size: type_of(zero).size() as integer }
    }
    let non_zero_time = function() -> &time::Time {
        let mutable t = time::now()
        return &t
    }
    let bms: [Bm] = [
        entry("ByteArray", ([byte; 16])::zero(), &([byte; 16]) { 1 }),
        entry("ByteArray", ([byte; 64])::zero(), &([byte; 64]) { 1 }),
        entry("ByteArray", ([byte; 1024])::zero(), &([byte; 1024]) { 1 }),
        entry("BigStruct", Big {}, &Big { a: 1 }), entry("SmallStruct", Small {}, &Small { a: 1 }),
        entry("SmallStructArray", ([Small; 4])::zero(), &([Small; 4]) { Small { a: 1 }, Small {}, Small {}, Small {} }),
        entry("SmallStructArray", ([Small; 64])::zero(), &([Small; 64]) { Small { a: 1 }, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {}, Small {} }),
        entry("Time", time::Time {}, non_zero_time())
    ]
    for bm in bms {
        b.run(fmt::sprintf("IsZero/%s/size=%d", bm.name, bm.size), function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    bm.zero.is_zero()
                    i += 1
                }
            }
        })
    }
    for bm in bms {
        b.run(fmt::sprintf("SetZero/%s/size=%d", bm.name, bm.size), function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    bm.non_zero.set(bm.zero)
                    i += 1
                }
            }
        })
    }
}

//go:linkname benchmark_select reflect.BenchmarkSelect
export function benchmark_select(mutable b: &testing::B) {
    let channel = Channel<integer>::new()
    channel.close()
    let mutable cases: [SelectCase] = nil
    {
        let mutable i = 0
        while i < 8 {
            cases = cases.appending(SelectCase { dir: SELECT_RECV, chan: value_of(channel) })
            i += 1
        }
    }
    for num_cases in [1, 4, 8] {
        b.run(strconv::itoa(num_cases), function(mutable b: &testing::B) {
            b.report_allocs()
            {
                let mutable i = 0
                while i < b.n {
                    (_, _, _) = select(cases[..<num_cases])
                    i += 1
                }
            }
        })
    }
}

//go:linkname benchmark_select_static_lit reflect.BenchmarkSelectStaticLit
export function benchmark_select_static_lit(mutable b: &testing::B) {
    let channel = Channel<integer>::new()
    channel.close()
    let sc = SelectCase { dir: SELECT_RECV, chan: value_of(channel) }
    b.run("[4]SelectCase", function(b: &testing::B) {
        for _ in 0..<b.n {
            (_, _, _) = select([sc, sc, sc, sc])
        }
    })
    b.run("[8]SelectCase", function(b: &testing::B) {
        for _ in 0..<b.n {
            (_, _, _) = select([sc, sc, sc, sc, sc, sc, sc, sc])
        }
    })
}

//go:linkname benchmark_call reflect.BenchmarkCall
export function benchmark_call(mutable b: &testing::B) {
    let fv = value_of(function(a: string, b: string) {
    })
    b.report_allocs()
    b.run_parallel(function(mutable pb: &testing::PB) {
        let args: [Value] = [value_of("a"), value_of("b")]
        while pb.next() {
            fv.call(args)
        }
    })
}

type Myint = int64

function (mutable i: &Myint).inc() {
    *i = *i + 1
}

//go:linkname benchmark_call_method reflect.BenchmarkCallMethod
export function benchmark_call_method(mutable b: &testing::B) {
    b.report_allocs()
    let z = &Myint::zero()
    let v = value_of(z.inc)
    {
        let mutable i = 0
        while i < b.n {
            v.call(nil)
            i += 1
        }
    }
}

//go:linkname benchmark_call_arg_copy reflect.BenchmarkCallArgCopy
export function benchmark_call_arg_copy(mutable b: &testing::B) {
    let byte_array = function(n: integer) -> Value {
        return zero(array_of(n, type_of(0 as byte)))
    }
    let sizes = ([struct { fv: reflect::Value, arg: reflect::Value }; 5]) { struct { fv: reflect::Value, arg: reflect::Value } { fv: value_of(function(a: [byte; 128]) {
    }), arg: byte_array(128) }, struct { fv: reflect::Value, arg: reflect::Value } { fv: value_of(function(a: [byte; 256]) {
    }), arg: byte_array(256) }, struct { fv: reflect::Value, arg: reflect::Value } { fv: value_of(function(a: [byte; 1024]) {
    }), arg: byte_array(1024) }, struct { fv: reflect::Value, arg: reflect::Value } { fv: value_of(function(a: [byte; 4096]) {
    }), arg: byte_array(4096) }, struct { fv: reflect::Value, arg: reflect::Value } { fv: value_of(function(a: [byte; 65536]) {
    }), arg: byte_array(65536) } }
    for size in sizes {
        let bench = function(mutable b: &testing::B) {
            let args: [Value] = [size.arg]
            b.set_bytes(size.arg.len() as int64)
            b.reset_timer()
            b.run_parallel(function(mutable pb: &testing::PB) {
                while pb.next() {
                    size.fv.call(args)
                }
            })
        }
        let name = fmt::sprintf("size=%v", size.arg.len())
        b.run(name, bench)
    }
}

//go:linkname benchmark_ptr_to reflect.BenchmarkPtrTo
export function benchmark_ptr_to(mutable b: &testing::B) {
    // Construct a type with a zero ptrToThis.
    struct T {
        int: integer,
    }
    let t = slice_of(type_of(T {}))
    let ptr_to_this = value_of(t).elem().field_by_name("PtrToThis")
    if not ptr_to_this.is_valid() {
        b.skipf("%v has no ptrToThis field; was it removed from rtype?", t)
    }
    if ptr_to_this.int() != 0 {
        b.fatalf("%v.ptrToThis unexpectedly nonzero", t)
    }
    b.reset_timer()
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            pointer_to(t)
        }
    })
}

export struct B1 {
    export x: integer,
    export y: integer,
    export z: integer,
}

//go:linkname benchmark_field_by_name1 reflect.BenchmarkFieldByName1
export function benchmark_field_by_name1(mutable b: &testing::B) {
    let t = type_of(B1 {})
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            t.field_by_name("Z")
        }
    })
}

//go:linkname benchmark_field_by_name2 reflect.BenchmarkFieldByName2
export function benchmark_field_by_name2(mutable b: &testing::B) {
    let t = type_of(S3 {})
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            t.field_by_name("B")
        }
    })
}

//go:linkname benchmark_field_by_name3 reflect.BenchmarkFieldByName3
export function benchmark_field_by_name3(mutable b: &testing::B) {
    let t = type_of(R0 {})
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            t.field_by_name("X")
        }
    })
}

export struct S {
    i1: int64,
    i2: int64,
}

//go:linkname benchmark_interface_big reflect.BenchmarkInterfaceBig
export function benchmark_interface_big(mutable b: &testing::B) {
    let v = value_of(S {})
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            v.interface()
        }
    })
    b.stop_timer()
}

//go:linkname benchmark_interface_small reflect.BenchmarkInterfaceSmall
export function benchmark_interface_small(mutable b: &testing::B) {
    let v = value_of(0 as int64)
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            v.interface()
        }
    })
}

//go:linkname benchmark_new reflect.BenchmarkNew
export function benchmark_new(mutable b: &testing::B) {
    let v = type_of(XM {})
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            new(v)
        }
    })
}

//go:linkname benchmark_map reflect.BenchmarkMap
export function benchmark_map(mutable b: &testing::B) {
    type V = &integer
    type S = string
    let value = value_of(nil as V)
    let mutable string_keys: [string] = []
    let mutable map_of_strings = ({string: V})::new()
    let mutable uint64_keys: [uint64] = []
    let mutable map_of_uint64s = ({uint64: V})::new()
    let mutable user_string_keys: [S] = []
    let mutable map_of_user_strings = ({S: V})::new()
    {
        let mutable i = 0
        while i < 100 {
            let string_key = fmt::sprintf("key%d", i)
            string_keys = string_keys.appending(string_key)
            map_of_strings[string_key] = nil
            let uint64_key = i as uint64
            uint64_keys = uint64_keys.appending(uint64_key)
            map_of_uint64s[uint64_key] = nil
            let user_string_key = fmt::sprintf("key%d", i) as S
            user_string_keys = user_string_keys.appending(user_string_key)
            map_of_user_strings[user_string_key] = nil
            i += 1
        }
    }
    let tests: [struct { label: string, m: Value, keys: Value, value: Value }] = [struct { label: string, m: reflect::Value, keys: reflect::Value, value: reflect::Value } {
        label: "StringKeys",
        m: value_of(map_of_strings),
        keys: value_of(string_keys),
        value: value,
    }, struct { label: string, m: reflect::Value, keys: reflect::Value, value: reflect::Value } {
        label: "Uint64Keys",
        m: value_of(map_of_uint64s),
        keys: value_of(uint64_keys),
        value: value,
    }, struct { label: string, m: reflect::Value, keys: reflect::Value, value: reflect::Value } {
        label: "UserStringKeys",
        m: value_of(map_of_user_strings),
        keys: value_of(user_string_keys),
        value: value,
    }]
    for tt in tests {
        b.run(tt.label, function(mutable b: &testing::B) {
            b.run("MapIndex", function(mutable b: &testing::B) {
                b.report_allocs()
                {
                    let mutable i = 0
                    while i < b.n {
                        {
                            let mutable j = tt.keys.len() - 1
                            while j >= 0 {
                                tt.m.map_index(tt.keys.index(j))
                                j -= 1
                            }
                        }
                        i += 1
                    }
                }
            })
            b.run("SetMapIndex", function(mutable b: &testing::B) {
                b.report_allocs()
                {
                    let mutable i = 0
                    while i < b.n {
                        {
                            let mutable j = tt.keys.len() - 1
                            while j >= 0 {
                                tt.m.set_map_index(tt.keys.index(j), tt.value)
                                j -= 1
                            }
                        }
                        i += 1
                    }
                }
            })
        })
    }
}

//go:linkname benchmark_map_iter_next reflect.BenchmarkMapIterNext
export function benchmark_map_iter_next(b: &testing::B) {
    let m = value_of({ "a": 0, "b": 1, "c": 2, "d": 3 })
    let mutable it = m.map_range()
    {
        let mutable i = 0
        while i < b.n {
            while it.next() {
            }
            it.reset(m)
            i += 1
        }
    }
}
