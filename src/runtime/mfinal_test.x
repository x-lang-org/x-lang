// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/mfinal_test.go
module runtime_test

import internal.asan
import runtime
import testing
import time
import unsafe

export type Tintptr = &integer

export type Tint = integer

function (t: &Tint).m() {
}

export interface Tinter {
    private function m()
}

//go:linkname test_finalizer_type runtime.TestFinalizerType
export function test_finalizer_type(mutable t: &testing::T) {
    let ch = Channel<boolean>::new(10)
    let finalize = function(x: &integer) {
        if *x != 97531 {
            t.errorf("finalizer %d, want %d", *x, 97531)
        }
        ch.send(true)
    }
    let finalizer_tests: [struct { convert: (&integer) -> any, finalizer: any }] = [struct { convert: (&integer) -> any, finalizer: any } { convert: function(x: &integer) -> any {
        return x
    }, finalizer: function(v: &integer) {
        finalize(v)
    } }, struct { convert: (&integer) -> any, finalizer: any } { convert: function(x: &integer) -> any {
        return x as Tintptr
    }, finalizer: function(v: Tintptr) {
        finalize(v)
    } }, struct { convert: (&integer) -> any, finalizer: any } { convert: function(x: &integer) -> any {
        return x as Tintptr
    }, finalizer: function(v: &integer) {
        finalize(v)
    } }, struct { convert: (&integer) -> any, finalizer: any } { convert: function(x: &integer) -> any {
        return x as &Tint
    }, finalizer: function(v: &Tint) {
        finalize(v as &integer)
    } }, struct { convert: (&integer) -> any, finalizer: any } { convert: function(x: &integer) -> any {
        return x as &Tint
    }, finalizer: function(v: Tinter) {
        finalize(assert_as<&Tint>(v) as &integer)
    } }, struct { convert: (&integer) -> any, finalizer: any } { convert: function(x: &integer) -> any {
        return x
    }, finalizer: function(v: any) -> [int64; 4] {
        print()
        finalize(assert_as<&integer>(v))
        return ([int64; 4])::zero()
    } }]
    for tt in finalizer_tests {
        let done = Channel<boolean>::new(1)
        concurrently { function() {
            // allocate struct with pointer to avoid hitting tinyalloc.
            // Otherwise we can't be sure when the allocation will
            // be freed.
            struct T {
                v: integer,
                p: unsafe::Pointer,
            }
            let mutable v = &(&T {}).v
            *v = 97531
            runtime::set_finalizer(tt.convert(v), tt.finalizer)
            v = nil
            done.send(true)
        }() }
        done.receive()
        runtime::gc()
        ch.receive()
    }
}

struct BigValue {
    fill: uint64,
    it: boolean,
    up: string,
}

//go:linkname test_finalizer_interface_big runtime.TestFinalizerInterfaceBig
export function test_finalizer_interface_big(mutable t: &testing::T) {
    let ch = Channel<boolean>::new()
    let done = Channel<boolean>::new(1)
    concurrently { function() {
        let mutable v = &BigValue { fill: 0xDEADBEEFDEADBEEF, it: true, up: "It matters not how strait the gate" }
        let old = *v
        runtime::set_finalizer(v, function(v: any) {
            let (i, ok) = try_as<&BigValue>(v)
            if not ok {
                t.errorf("finalizer called with type %T, want *bigValue", v)
            }
            if *i != old {
                t.errorf("finalizer called with %+v, want %+v", *i, old)
            }
            ch.close()
        })
        v = nil
        done.send(true)
    }() }
    done.receive()
    runtime::gc()
    ch.receive()
}

function fin(v: &integer) {
}

//go:linkname test_finalizer_zero_sized_struct runtime.TestFinalizerZeroSizedStruct
// Verify we don't crash at least. golang.org/issue/6857
export function test_finalizer_zero_sized_struct(t: &testing::T) {
    struct Z {}
    let z = &Z {}
    runtime::set_finalizer(z, function(_: &Z) {
    })
}

//go:linkname benchmark_finalizer runtime.BenchmarkFinalizer
export function benchmark_finalizer(mutable b: &testing::B) {
    const BATCH = 1000
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable data: [&integer; BATCH] = ([&integer; 1000])::zero()
        {
            let mutable i = 0
            while i < BATCH {
                data[i] = &integer::zero()
                i += 1
            }
        }
        while pb.next() {
            {
                let mutable i = 0
                while i < BATCH {
                    runtime::set_finalizer(data[i], fin)
                    i += 1
                }
            }
            {
                let mutable i = 0
                while i < BATCH {
                    runtime::set_finalizer(data[i], nil)
                    i += 1
                }
            }
        }
    })
}

//go:linkname benchmark_finalizer_run runtime.BenchmarkFinalizerRun
export function benchmark_finalizer_run(mutable b: &testing::B) {
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            let v = &integer::zero()
            runtime::set_finalizer(v, fin)
        }
    })
}

// One chunk must be exactly one sizeclass in size.
// It should be a sizeclass not used much by others, so we
// have a greater chance of finding adjacent ones.
// size class 19: 320 byte objects, 25 per page, 1 page alloc at a time
const OBJSIZE = 320

type Objtype = [byte; OBJSIZE]

//go:linkname adj_chunks runtime.adjChunks
function adj_chunks() -> (&Objtype, &Objtype) {
    let mutable s: [&Objtype] = nil
    loop {
        let c = &Objtype::zero()
        for d in s {
            if (c as unsafe::Pointer as uintptr) + unsafe::sizeof(*c) == d as unsafe::Pointer as uintptr {
                return (c, d)
            }
            if (d as unsafe::Pointer as uintptr) + unsafe::sizeof(*c) == c as unsafe::Pointer as uintptr {
                return (d, c)
            }
        }
        s = s.appending(c)
    }
}

//go:linkname test_empty_slice runtime.TestEmptySlice
// Make sure an empty slice on the stack doesn't pin the next object in memory.
export function test_empty_slice(mutable t: &testing::T) {
    if asan::ENABLED {
        t.skip("skipping with -asan: test assumes exact size class alignment, but asan redzone breaks that assumption")
    }
    let (x, y) = adj_chunks()
    let xs = x[OBJSIZE..]
    let fin = Channel<boolean>::new(1)
    runtime::set_finalizer(y, function(z: &Objtype) {
        fin.send(true)
    })
    runtime::gc()
    fin.receive()
    xsglobal = xs
}

let mutable xsglobal: [byte]

//go:linkname adj_string_chunk runtime.adjStringChunk
function adj_string_chunk() -> (string, &Objtype) {
    let b = ([byte])::with_length(OBJSIZE)
    loop {
        let mutable s = b as string
        let t = &Objtype::zero()
        let p = *((&s) as unsafe::Pointer as &uintptr)
        let q = t as unsafe::Pointer as uintptr
        if p + OBJSIZE == q {
            return (s, t)
        }
    }
}

//go:linkname test_empty_string runtime.TestEmptyString
// Make sure an empty string on the stack doesn't pin the next object in memory.
export function test_empty_string(mutable t: &testing::T) {
    if asan::ENABLED {
        t.skip("skipping with -asan: test assumes exact size class alignment, but asan redzone breaks that assumption")
    }
    let (x, y) = adj_string_chunk()
    let ss = x[OBJSIZE..]
    let fin = Channel<boolean>::new(1)
    runtime::set_finalizer(y, function(z: &Objtype) {
        fin.send(true)
    })
    runtime::gc()
    fin.receive()
    ssglobal = ss
}

let mutable ssglobal: string

//go:linkname test_finalizer_on_global runtime.TestFinalizerOnGlobal
// Test for issue 7656.
export function test_finalizer_on_global(t: &testing::T) {
    runtime::set_finalizer(foo1, function(p: &Object1) {
    })
    runtime::set_finalizer(foo2, function(p: &Object2) {
    })
    runtime::set_finalizer(foo1, nil)
    runtime::set_finalizer(foo2, nil)
}

export struct Object1 {
    export something: [byte],
}

export struct Object2 {
    export something: byte,
}

//go:linkname foo2 runtime.Foo2
export let foo2 = &Object2 {}

//go:linkname foo1 runtime.Foo1
export let foo1 = &Object1 {}

//go:linkname test_defer_keep_alive runtime.TestDeferKeepAlive
export function test_defer_keep_alive(mutable t: &testing::T) {
    if *flag_quick {
        t.skip("-quick")
    }
    t.parallel()
    type T = &integer
    let x = &T::zero()
    let mutable fin_run = false
    runtime::set_finalizer(x, function(x: &T) {
        fin_run = true
    })
    defer runtime::keep_alive(x)
    runtime::gc()
    time::sleep(time::SECOND)
    if fin_run {
        t.errorf("finalizer ran prematurely")
    }
}
