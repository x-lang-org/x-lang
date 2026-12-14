// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test independent goroutines modifying a comprehensive
// variety of vars during aggressive garbage collection.
// The point is to catch GC regressions like fixedbugs/issue22781.go

// X 0.0.1 — test/gcgort.x
module main

import errors
import runtime
import runtime.debug
import sync

const GOROUTINES = 8

const ALLOCS = 8

const MODS = 8

const LENGTH = 9

function main() {
    debug::set_gc_percent(1)
    let mutable wg = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < GOROUTINES {
            for t in types {
                let err = t.valid()
                if err != nil {
                    panic(err)
                }
                wg.add(1)
                concurrently { function(f: Modifier) {
                    let mutable wg2 = sync::WaitGroup {}
                    {
                        let mutable j = 0
                        while j < ALLOCS {
                            wg2.add(1)
                            concurrently { function() {
                                f.t()
                                wg2.done()
                            }() }
                            wg2.add(1)
                            concurrently { function() {
                                f.pointer_t()
                                wg2.done()
                            }() }
                            wg2.add(1)
                            concurrently { function() {
                                f.array_t()
                                wg2.done()
                            }() }
                            wg2.add(1)
                            concurrently { function() {
                                f.slice_t()
                                wg2.done()
                            }() }
                            wg2.add(1)
                            concurrently { function() {
                                f.map_t()
                                wg2.done()
                            }() }
                            wg2.add(1)
                            concurrently { function() {
                                f.map_pointer_key_t()
                                wg2.done()
                            }() }
                            wg2.add(1)
                            concurrently { function() {
                                f.chan_t()
                                wg2.done()
                            }() }
                            wg2.add(1)
                            concurrently { function() {
                                f.interface_t()
                                wg2.done()
                            }() }
                            j += 1
                        }
                    }
                    wg2.wait()
                    wg.done()
                }(t) }
            }
            i += 1
        }
    }
    wg.wait()
}

struct Modifier {
    name: string,
    t: () -> unit,
    pointer_t: () -> unit,
    array_t: () -> unit,
    slice_t: () -> unit,
    map_t: () -> unit,
    map_pointer_key_t: () -> unit,
    chan_t: () -> unit,
    interface_t: () -> unit,
}

function (a: Modifier).valid() -> Error {
    when {
        a.name == "" => {
            return errors::new("modifier without name")
        }
        a.t == nil => {
            return errors::new(a.name + " missing t")
        }
        a.pointer_t == nil => {
            return errors::new(a.name + " missing pointerT")
        }
        a.array_t == nil => {
            return errors::new(a.name + " missing arrayT")
        }
        a.slice_t == nil => {
            return errors::new(a.name + " missing sliceT")
        }
        a.map_t == nil => {
            return errors::new(a.name + " missing mapT")
        }
        a.map_pointer_key_t == nil => {
            return errors::new(a.name + " missing mapPointerKeyT")
        }
        a.chan_t == nil => {
            return errors::new(a.name + " missing chanT")
        }
        a.interface_t == nil => {
            return errors::new(a.name + " missing interfaceT")
        }
        _ => {
            return nil
        }
    }
}

let types: [Modifier] = [Modifier {
    name: "bool",
    t: function() {
        let mutable a: boolean = false
        {
            let mutable i = 0
            while i < MODS {
                a = not a
                runtime::gosched()
                i += 1
            }
        }
    },
    pointer_t: function() {
        let mutable a = function() -> &boolean {
            return &boolean::zero()
        }()
        {
            let mutable i = 0
            while i < MODS {
                *a = not (*a)
                runtime::gosched()
                i += 1
            }
        }
    },
    array_t: function() {
        let mutable a = ([boolean; LENGTH])::zero()
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] = not a[j]
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    slice_t: function() {
        let mutable a = ([boolean])::with_length(LENGTH)
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] = not a[j]
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    map_t: function() {
        let mutable a = ({boolean: boolean})::new()
        {
            let mutable i = 0
            while i < MODS {
                a[false] = not a[false]
                a[true] = not a[true]
                runtime::gosched()
                i += 1
            }
        }
    },
    map_pointer_key_t: function() {
        let mutable a = ({&boolean: boolean})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[&boolean::zero()] = false
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for (k, v) in a {
                    a[k] = not v
                    runtime::gosched()
                }
                i += 1
            }
        }
    },
    chan_t: function() {
        let a = Channel<boolean>::new()
        {
            let mutable i = 0
            while i < MODS {
                concurrently { function() {
                    a.send(false)
                }() }
                a.receive()
                runtime::gosched()
                i += 1
            }
        }
    },
    interface_t: function() {
        let mutable a = false as boolean as any
        {
            let mutable i = 0
            while i < MODS {
                a = not assert_as<boolean>(a)
                runtime::gosched()
                i += 1
            }
        }
    },
}, Modifier {
    name: "uint8",
    t: function() {
        let mutable u: uint8 = 0
        {
            let mutable i = 0
            while i < MODS {
                u += 1
                runtime::gosched()
                i += 1
            }
        }
    },
    pointer_t: function() {
        let mutable a = function() -> &uint8 {
            return &uint8::zero()
        }()
        {
            let mutable i = 0
            while i < MODS {
                *a += 1
                runtime::gosched()
                i += 1
            }
        }
    },
    array_t: function() {
        let mutable a = ([uint8; LENGTH])::zero()
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] += 1
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    slice_t: function() {
        let mutable a = ([uint8])::with_length(LENGTH)
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] += 1
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    map_t: function() {
        let mutable a = ({uint8: uint8})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[i as uint8] = i as uint8
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] += 1
                }
                runtime::gosched()
                i += 1
            }
        }
    },
    map_pointer_key_t: function() {
        let mutable a = ({&uint8: uint8})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[&uint8::zero()] = i as uint8
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] += 1
                    runtime::gosched()
                }
                i += 1
            }
        }
    },
    chan_t: function() {
        let a = Channel<uint8>::new()
        {
            let mutable i = 0
            while i < MODS {
                concurrently { function() {
                    a.send(i as uint8)
                }() }
                a.receive()
                runtime::gosched()
                i += 1
            }
        }
    },
    interface_t: function() {
        let mutable a = 0 as uint8 as any
        {
            let mutable i = 0
            while i < MODS {
                a = assert_as<uint8>(a) + 1
                runtime::gosched()
                i += 1
            }
        }
    },
}, Modifier {
    name: "uint16",
    t: function() {
        let mutable u: uint16 = 0
        {
            let mutable i = 0
            while i < MODS {
                u += 1
                runtime::gosched()
                i += 1
            }
        }
    },
    pointer_t: function() {
        let mutable a = function() -> &uint16 {
            return &uint16::zero()
        }()
        {
            let mutable i = 0
            while i < MODS {
                *a += 1
                runtime::gosched()
                i += 1
            }
        }
    },
    array_t: function() {
        let mutable a = ([uint16; LENGTH])::zero()
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] += 1
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    slice_t: function() {
        let mutable a = ([uint16])::with_length(LENGTH)
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] += 1
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    map_t: function() {
        let mutable a = ({uint16: uint16})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[i as uint16] = i as uint16
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] += 1
                }
                runtime::gosched()
                i += 1
            }
        }
    },
    map_pointer_key_t: function() {
        let mutable a = ({&uint16: uint16})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[&uint16::zero()] = i as uint16
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] += 1
                    runtime::gosched()
                }
                i += 1
            }
        }
    },
    chan_t: function() {
        let a = Channel<uint16>::new()
        {
            let mutable i = 0
            while i < MODS {
                concurrently { function() {
                    a.send(i as uint16)
                }() }
                a.receive()
                runtime::gosched()
                i += 1
            }
        }
    },
    interface_t: function() {
        let mutable a = 0 as uint16 as any
        {
            let mutable i = 0
            while i < MODS {
                a = assert_as<uint16>(a) + 1
                runtime::gosched()
                i += 1
            }
        }
    },
}, Modifier {
    name: "uint32",
    t: function() {
        let mutable u: uint32 = 0
        {
            let mutable i = 0
            while i < MODS {
                u += 1
                runtime::gosched()
                i += 1
            }
        }
    },
    pointer_t: function() {
        let mutable a = function() -> &uint32 {
            return &uint32::zero()
        }()
        {
            let mutable i = 0
            while i < MODS {
                *a += 1
                runtime::gosched()
                i += 1
            }
        }
    },
    array_t: function() {
        let mutable a = ([uint32; LENGTH])::zero()
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] += 1
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    slice_t: function() {
        let mutable a = ([uint32])::with_length(LENGTH)
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] += 1
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    map_t: function() {
        let mutable a = ({uint32: uint32})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[i as uint32] = i as uint32
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] += 1
                }
                runtime::gosched()
                i += 1
            }
        }
    },
    map_pointer_key_t: function() {
        let mutable a = ({&uint32: uint32})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[&uint32::zero()] = i as uint32
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] += 1
                    runtime::gosched()
                }
                i += 1
            }
        }
    },
    chan_t: function() {
        let a = Channel<uint32>::new()
        {
            let mutable i = 0
            while i < MODS {
                concurrently { function() {
                    a.send(i as uint32)
                }() }
                a.receive()
                runtime::gosched()
                i += 1
            }
        }
    },
    interface_t: function() {
        let mutable a = 0 as uint32 as any
        {
            let mutable i = 0
            while i < MODS {
                a = assert_as<uint32>(a) + 1
                runtime::gosched()
                i += 1
            }
        }
    },
}, Modifier {
    name: "uint64",
    t: function() {
        let mutable u: uint64 = 0
        {
            let mutable i = 0
            while i < MODS {
                u += 1
                runtime::gosched()
                i += 1
            }
        }
    },
    pointer_t: function() {
        let mutable a = function() -> &uint64 {
            return &uint64::zero()
        }()
        {
            let mutable i = 0
            while i < MODS {
                *a += 1
                runtime::gosched()
                i += 1
            }
        }
    },
    array_t: function() {
        let mutable a = ([uint64; LENGTH])::zero()
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] += 1
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    slice_t: function() {
        let mutable a = ([uint64])::with_length(LENGTH)
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] += 1
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    map_t: function() {
        let mutable a = ({uint64: uint64})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[i as uint64] = i as uint64
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] += 1
                }
                runtime::gosched()
                i += 1
            }
        }
    },
    map_pointer_key_t: function() {
        let mutable a = ({&uint64: uint64})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[&uint64::zero()] = i as uint64
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] += 1
                    runtime::gosched()
                }
                i += 1
            }
        }
    },
    chan_t: function() {
        let a = Channel<uint64>::new()
        {
            let mutable i = 0
            while i < MODS {
                concurrently { function() {
                    a.send(i as uint64)
                }() }
                a.receive()
                runtime::gosched()
                i += 1
            }
        }
    },
    interface_t: function() {
        let mutable a = 0 as uint64 as any
        {
            let mutable i = 0
            while i < MODS {
                a = assert_as<uint64>(a) + 1
                runtime::gosched()
                i += 1
            }
        }
    },
}, Modifier {
    name: "int8",
    t: function() {
        let mutable u: int8 = 0
        {
            let mutable i = 0
            while i < MODS {
                u += 1
                runtime::gosched()
                i += 1
            }
        }
    },
    pointer_t: function() {
        let mutable a = function() -> &int8 {
            return &int8::zero()
        }()
        {
            let mutable i = 0
            while i < MODS {
                *a += 1
                runtime::gosched()
                i += 1
            }
        }
    },
    array_t: function() {
        let mutable a = ([int8; LENGTH])::zero()
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] += 1
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    slice_t: function() {
        let mutable a = ([int8])::with_length(LENGTH)
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] += 1
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    map_t: function() {
        let mutable a = ({int8: int8})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[i as int8] = i as int8
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] += 1
                }
                runtime::gosched()
                i += 1
            }
        }
    },
    map_pointer_key_t: function() {
        let mutable a = ({&int8: int8})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[&int8::zero()] = i as int8
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] += 1
                    runtime::gosched()
                }
                i += 1
            }
        }
    },
    chan_t: function() {
        let a = Channel<int8>::new()
        {
            let mutable i = 0
            while i < MODS {
                concurrently { function() {
                    a.send(i as int8)
                }() }
                a.receive()
                runtime::gosched()
                i += 1
            }
        }
    },
    interface_t: function() {
        let mutable a = 0 as int8 as any
        {
            let mutable i = 0
            while i < MODS {
                a = assert_as<int8>(a) + 1
                runtime::gosched()
                i += 1
            }
        }
    },
}, Modifier {
    name: "int16",
    t: function() {
        let mutable u: int16 = 0
        {
            let mutable i = 0
            while i < MODS {
                u += 1
                runtime::gosched()
                i += 1
            }
        }
    },
    pointer_t: function() {
        let mutable a = function() -> &int16 {
            return &int16::zero()
        }()
        {
            let mutable i = 0
            while i < MODS {
                *a += 1
                runtime::gosched()
                i += 1
            }
        }
    },
    array_t: function() {
        let mutable a = ([int16; LENGTH])::zero()
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] += 1
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    slice_t: function() {
        let mutable a = ([int16])::with_length(LENGTH)
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] += 1
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    map_t: function() {
        let mutable a = ({int16: int16})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[i as int16] = i as int16
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] += 1
                }
                runtime::gosched()
                i += 1
            }
        }
    },
    map_pointer_key_t: function() {
        let mutable a = ({&int16: int16})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[&int16::zero()] = i as int16
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] += 1
                    runtime::gosched()
                }
                i += 1
            }
        }
    },
    chan_t: function() {
        let a = Channel<int16>::new()
        {
            let mutable i = 0
            while i < MODS {
                concurrently { function() {
                    a.send(i as int16)
                }() }
                a.receive()
                runtime::gosched()
                i += 1
            }
        }
    },
    interface_t: function() {
        let mutable a = 0 as int16 as any
        {
            let mutable i = 0
            while i < MODS {
                a = assert_as<int16>(a) + 1
                runtime::gosched()
                i += 1
            }
        }
    },
}, Modifier {
    name: "int32",
    t: function() {
        let mutable u: int32 = 0
        {
            let mutable i = 0
            while i < MODS {
                u += 1
                runtime::gosched()
                i += 1
            }
        }
    },
    pointer_t: function() {
        let mutable a = function() -> &int32 {
            return &int32::zero()
        }()
        {
            let mutable i = 0
            while i < MODS {
                *a += 1
                runtime::gosched()
                i += 1
            }
        }
    },
    array_t: function() {
        let mutable a = ([int32; LENGTH])::zero()
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] += 1
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    slice_t: function() {
        let mutable a = ([int32])::with_length(LENGTH)
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] += 1
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    map_t: function() {
        let mutable a = ({int32: int32})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[i as int32] = i as int32
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] += 1
                }
                runtime::gosched()
                i += 1
            }
        }
    },
    map_pointer_key_t: function() {
        let mutable a = ({&int32: int32})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[&int32::zero()] = i as int32
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] += 1
                    runtime::gosched()
                }
                i += 1
            }
        }
    },
    chan_t: function() {
        let a = Channel<int32>::new()
        {
            let mutable i = 0
            while i < MODS {
                concurrently { function() {
                    a.send(i as int32)
                }() }
                a.receive()
                runtime::gosched()
                i += 1
            }
        }
    },
    interface_t: function() {
        let mutable a = 0 as int32 as any
        {
            let mutable i = 0
            while i < MODS {
                a = assert_as<int32>(a) + 1
                runtime::gosched()
                i += 1
            }
        }
    },
}, Modifier {
    name: "int64",
    t: function() {
        let mutable u: int64 = 0
        {
            let mutable i = 0
            while i < MODS {
                u += 1
                runtime::gosched()
                i += 1
            }
        }
    },
    pointer_t: function() {
        let mutable a = function() -> &int64 {
            return &int64::zero()
        }()
        {
            let mutable i = 0
            while i < MODS {
                *a += 1
                runtime::gosched()
                i += 1
            }
        }
    },
    array_t: function() {
        let mutable a = ([int64; LENGTH])::zero()
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] += 1
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    slice_t: function() {
        let mutable a = ([int64])::with_length(LENGTH)
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] += 1
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    map_t: function() {
        let mutable a = ({int64: int64})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[i as int64] = i as int64
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] += 1
                }
                runtime::gosched()
                i += 1
            }
        }
    },
    map_pointer_key_t: function() {
        let mutable a = ({&int64: int64})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[&int64::zero()] = i as int64
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] += 1
                    runtime::gosched()
                }
                i += 1
            }
        }
    },
    chan_t: function() {
        let a = Channel<int64>::new()
        {
            let mutable i = 0
            while i < MODS {
                concurrently { function() {
                    a.send(i as int64)
                }() }
                a.receive()
                runtime::gosched()
                i += 1
            }
        }
    },
    interface_t: function() {
        let mutable a = 0 as int64 as any
        {
            let mutable i = 0
            while i < MODS {
                a = assert_as<int64>(a) + 1
                runtime::gosched()
                i += 1
            }
        }
    },
}, Modifier {
    name: "float32",
    t: function() {
        let mutable u = 1.01 as float32
        {
            let mutable i = 0
            while i < MODS {
                u *= 1.01
                runtime::gosched()
                i += 1
            }
        }
    },
    pointer_t: function() {
        let mutable a = function() -> &float32 {
            return &float32::zero()
        }()
        *a = 1.01
        {
            let mutable i = 0
            while i < MODS {
                *a *= 1.01
                runtime::gosched()
                i += 1
            }
        }
    },
    array_t: function() {
        let mutable a = ([float32; LENGTH])::zero()
        {
            let mutable i = 0
            while i < LENGTH {
                a[i] = 1.01 as float32
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] *= 1.01
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    slice_t: function() {
        let mutable a = ([float32])::with_length(LENGTH)
        {
            let mutable i = 0
            while i < LENGTH {
                a[i] = 1.01 as float32
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] *= 1.01
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    map_t: function() {
        let mutable a = ({float32: float32})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[i as float32] = (i as float32) + 0.01
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] *= 1.01
                }
                runtime::gosched()
                i += 1
            }
        }
    },
    map_pointer_key_t: function() {
        let mutable a = ({&float32: float32})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[&float32::zero()] = (i as float32) + 0.01
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] *= 1.01
                    runtime::gosched()
                }
                i += 1
            }
        }
    },
    chan_t: function() {
        let a = Channel<float32>::new()
        {
            let mutable i = 0
            while i < MODS {
                concurrently { function() {
                    a.send(i as float32)
                }() }
                a.receive()
                runtime::gosched()
                i += 1
            }
        }
    },
    interface_t: function() {
        let mutable a = 0 as float32 as any
        {
            let mutable i = 0
            while i < MODS {
                a = assert_as<float32>(a) * 1.01
                runtime::gosched()
                i += 1
            }
        }
    },
}, Modifier {
    name: "float64",
    t: function() {
        let mutable u = 1.01 as float
        {
            let mutable i = 0
            while i < MODS {
                u *= 1.01
                runtime::gosched()
                i += 1
            }
        }
    },
    pointer_t: function() {
        let mutable a = function() -> &float {
            return &float::zero()
        }()
        *a = 1.01
        {
            let mutable i = 0
            while i < MODS {
                *a *= 1.01
                runtime::gosched()
                i += 1
            }
        }
    },
    array_t: function() {
        let mutable a = ([float; LENGTH])::zero()
        {
            let mutable i = 0
            while i < LENGTH {
                a[i] = 1.01 as float
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] *= 1.01
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    slice_t: function() {
        let mutable a = ([float])::with_length(LENGTH)
        {
            let mutable i = 0
            while i < LENGTH {
                a[i] = 1.01 as float
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] *= 1.01
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    map_t: function() {
        let mutable a = ({float: float})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[i as float] = (i as float) + 0.01
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] *= 1.01
                }
                runtime::gosched()
                i += 1
            }
        }
    },
    map_pointer_key_t: function() {
        let mutable a = ({&float: float})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[&float::zero()] = (i as float) + 0.01
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] *= 1.01
                    runtime::gosched()
                }
                i += 1
            }
        }
    },
    chan_t: function() {
        let a = Channel<float>::new()
        {
            let mutable i = 0
            while i < MODS {
                concurrently { function() {
                    a.send(i as float)
                }() }
                a.receive()
                runtime::gosched()
                i += 1
            }
        }
    },
    interface_t: function() {
        let mutable a = 0 as float as any
        {
            let mutable i = 0
            while i < MODS {
                a = assert_as<float>(a) * 1.01
                runtime::gosched()
                i += 1
            }
        }
    },
}, Modifier {
    name: "complex64",
    t: function() {
        let mutable c = complex(1.01 as float32, 1.01 as float32) as complex32
        {
            let mutable i = 0
            while i < MODS {
                c = complex(c.real() * 1.01, c.imag() * 1.01)
                runtime::gosched()
                i += 1
            }
        }
    },
    pointer_t: function() {
        let mutable a = function() -> &complex32 {
            return &complex32::zero()
        }()
        *a = complex(1.01 as float32, 1.01 as float32) as complex32
        {
            let mutable i = 0
            while i < MODS {
                *a *= complex((*a).real() * 1.01, (*a).imag() * 1.01)
                runtime::gosched()
                i += 1
            }
        }
    },
    array_t: function() {
        let mutable a = ([complex32; LENGTH])::zero()
        {
            let mutable i = 0
            while i < LENGTH {
                a[i] = complex(1.01 as float32, 1.01 as float32) as complex32
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] *= complex(a[j].real() * 1.01, a[j].imag() * 1.01)
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    slice_t: function() {
        let mutable a = ([complex32])::with_length(LENGTH)
        {
            let mutable i = 0
            while i < LENGTH {
                a[i] = complex(1.01 as float32, 1.01 as float32) as complex32
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] *= complex(a[j].real() * 1.01, a[j].imag() * 1.01)
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    map_t: function() {
        let mutable a = ({complex32: complex32})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[complex(i as float32, i as float32) as complex32] = (complex(i as float32, i as float32) as complex32) + 0.01
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] *= complex(a[k].real() * 1.01, a[k].imag() * 1.01)
                }
                runtime::gosched()
                i += 1
            }
        }
    },
    map_pointer_key_t: function() {
        let mutable a = ({&complex32: complex32})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[&complex32::zero()] = (complex(i as float32, i as float32) as complex32) + 0.01
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] *= complex(a[k].real() * 1.01, a[k].imag() * 1.01)
                    runtime::gosched()
                }
                i += 1
            }
        }
    },
    chan_t: function() {
        let a = Channel<complex32>::new()
        {
            let mutable i = 0
            while i < MODS {
                concurrently { function() {
                    a.send(complex(i as float32, i as float32) as complex32)
                }() }
                a.receive()
                runtime::gosched()
                i += 1
            }
        }
    },
    interface_t: function() {
        let mutable a = complex(1.01 as float32, 1.01 as float32) as complex32 as any
        {
            let mutable i = 0
            while i < MODS {
                a = assert_as<complex32>(a) * complex((assert_as<complex32>(a)).real() * 1.01, (assert_as<complex32>(a)).imag() * 1.01)
                runtime::gosched()
                i += 1
            }
        }
    },
}, Modifier {
    name: "complex128",
    t: function() {
        let mutable c = complex(1.01 as float, 1.01 as float) as complex64
        {
            let mutable i = 0
            while i < MODS {
                c = complex(c.real() * 1.01, c.imag() * 1.01)
                runtime::gosched()
                i += 1
            }
        }
    },
    pointer_t: function() {
        let mutable a = function() -> &complex64 {
            return &complex64::zero()
        }()
        *a = complex(1.01 as float, 1.01 as float) as complex64
        {
            let mutable i = 0
            while i < MODS {
                *a *= complex((*a).real() * 1.01, (*a).imag() * 1.01)
                runtime::gosched()
                i += 1
            }
        }
    },
    array_t: function() {
        let mutable a = ([complex64; LENGTH])::zero()
        {
            let mutable i = 0
            while i < LENGTH {
                a[i] = complex(1.01 as float, 1.01 as float) as complex64
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] *= complex(a[j].real() * 1.01, a[j].imag() * 1.01)
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    slice_t: function() {
        let mutable a = ([complex64])::with_length(LENGTH)
        {
            let mutable i = 0
            while i < LENGTH {
                a[i] = complex(1.01 as float, 1.01 as float) as complex64
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] *= complex(a[j].real() * 1.01, a[j].imag() * 1.01)
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    map_t: function() {
        let mutable a = ({complex64: complex64})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[complex(i as float, i as float) as complex64] = (complex(i as float, i as float) as complex64) + 0.01
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] *= complex(a[k].real() * 1.01, a[k].imag() * 1.01)
                }
                runtime::gosched()
                i += 1
            }
        }
    },
    map_pointer_key_t: function() {
        let mutable a = ({&complex64: complex64})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[&complex64::zero()] = (complex(i as float, i as float) as complex64) + 0.01
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] *= complex(a[k].real() * 1.01, a[k].imag() * 1.01)
                    runtime::gosched()
                }
                i += 1
            }
        }
    },
    chan_t: function() {
        let a = Channel<complex64>::new()
        {
            let mutable i = 0
            while i < MODS {
                concurrently { function() {
                    a.send(complex(i as float, i as float) as complex64)
                }() }
                a.receive()
                runtime::gosched()
                i += 1
            }
        }
    },
    interface_t: function() {
        let mutable a = complex(1.01 as float, 1.01 as float) as complex64 as any
        {
            let mutable i = 0
            while i < MODS {
                a = assert_as<complex64>(a) * complex((assert_as<complex64>(a)).real() * 1.01, (assert_as<complex64>(a)).imag() * 1.01)
                runtime::gosched()
                i += 1
            }
        }
    },
}, Modifier {
    name: "byte",
    t: function() {
        let mutable a: byte = 0
        {
            let mutable i = 0
            while i < MODS {
                a += 1
                runtime::gosched()
                i += 1
            }
        }
    },
    pointer_t: function() {
        let mutable a = function() -> &byte {
            return &byte::zero()
        }()
        {
            let mutable i = 0
            while i < MODS {
                *a += 1
                runtime::gosched()
                i += 1
            }
        }
    },
    array_t: function() {
        let mutable a = ([byte; LENGTH])::zero()
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] += 1
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    slice_t: function() {
        let mutable a = ([byte])::with_length(LENGTH)
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] += 1
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    map_t: function() {
        let mutable a = ({byte: byte})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[i as byte] = i as byte
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] += 1
                }
                runtime::gosched()
                i += 1
            }
        }
    },
    map_pointer_key_t: function() {
        let mutable a = ({&byte: byte})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[&byte::zero()] = i as byte
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] += 1
                    runtime::gosched()
                }
                i += 1
            }
        }
    },
    chan_t: function() {
        let a = Channel<byte>::new()
        {
            let mutable i = 0
            while i < MODS {
                concurrently { function() {
                    a.send(i as byte)
                }() }
                a.receive()
                runtime::gosched()
                i += 1
            }
        }
    },
    interface_t: function() {
        let mutable a = 0 as byte as any
        {
            let mutable i = 0
            while i < MODS {
                a = assert_as<byte>(a) + 1
                runtime::gosched()
                i += 1
            }
        }
    },
}, Modifier {
    name: "rune",
    t: function() {
        let mutable a: character = '\0'
        {
            let mutable i = 0
            while i < MODS {
                a += 1
                runtime::gosched()
                i += 1
            }
        }
    },
    pointer_t: function() {
        let mutable a = function() -> &character {
            return &character::zero()
        }()
        {
            let mutable i = 0
            while i < MODS {
                *a += 1
                runtime::gosched()
                i += 1
            }
        }
    },
    array_t: function() {
        let mutable a = ([character; LENGTH])::zero()
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] += 1
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    slice_t: function() {
        let mutable a = ([character])::with_length(LENGTH)
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] += 1
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    map_t: function() {
        let mutable a = ({character: character})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[i as character] = i as character
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] += 1
                }
                runtime::gosched()
                i += 1
            }
        }
    },
    map_pointer_key_t: function() {
        let mutable a = ({&character: character})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[&character::zero()] = i as character
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] += 1
                    runtime::gosched()
                }
                i += 1
            }
        }
    },
    chan_t: function() {
        let a = Channel<character>::new()
        {
            let mutable i = 0
            while i < MODS {
                concurrently { function() {
                    a.send(i as character)
                }() }
                a.receive()
                runtime::gosched()
                i += 1
            }
        }
    },
    interface_t: function() {
        let mutable a = 0 as character as any
        {
            let mutable i = 0
            while i < MODS {
                a = assert_as<character>(a) + 1
                runtime::gosched()
                i += 1
            }
        }
    },
}, Modifier {
    name: "uint",
    t: function() {
        let mutable a: uint = 0
        {
            let mutable i = 0
            while i < MODS {
                a += 1
                runtime::gosched()
                i += 1
            }
        }
    },
    pointer_t: function() {
        let mutable a = function() -> &uint {
            return &uint::zero()
        }()
        {
            let mutable i = 0
            while i < MODS {
                *a += 1
                runtime::gosched()
                i += 1
            }
        }
    },
    array_t: function() {
        let mutable a = ([uint; LENGTH])::zero()
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] += 1
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    slice_t: function() {
        let mutable a = ([uint])::with_length(LENGTH)
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] += 1
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    map_t: function() {
        let mutable a = ({uint: uint})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[i as uint] = i as uint
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] += 1
                }
                runtime::gosched()
                i += 1
            }
        }
    },
    map_pointer_key_t: function() {
        let mutable a = ({&uint: uint})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[&uint::zero()] = i as uint
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] += 1
                    runtime::gosched()
                }
                i += 1
            }
        }
    },
    chan_t: function() {
        let a = Channel<uint>::new()
        {
            let mutable i = 0
            while i < MODS {
                concurrently { function() {
                    a.send(i as uint)
                }() }
                a.receive()
                runtime::gosched()
                i += 1
            }
        }
    },
    interface_t: function() {
        let mutable a = 0 as uint as any
        {
            let mutable i = 0
            while i < MODS {
                a = assert_as<uint>(a) + 1
                runtime::gosched()
                i += 1
            }
        }
    },
}, Modifier {
    name: "int",
    t: function() {
        let mutable a: integer = 0
        {
            let mutable i = 0
            while i < MODS {
                a += 1
                runtime::gosched()
                i += 1
            }
        }
    },
    pointer_t: function() {
        let mutable a = function() -> &integer {
            return &integer::zero()
        }()
        {
            let mutable i = 0
            while i < MODS {
                *a += 1
                runtime::gosched()
                i += 1
            }
        }
    },
    array_t: function() {
        let mutable a = ([integer; LENGTH])::zero()
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] += 1
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    slice_t: function() {
        let mutable a = ([integer])::with_length(LENGTH)
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] += 1
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    map_t: function() {
        let mutable a = ({integer: integer})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[i as integer] = i as integer
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] += 1
                }
                runtime::gosched()
                i += 1
            }
        }
    },
    map_pointer_key_t: function() {
        let mutable a = ({&integer: integer})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[&integer::zero()] = i as integer
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] += 1
                    runtime::gosched()
                }
                i += 1
            }
        }
    },
    chan_t: function() {
        let a = Channel<integer>::new()
        {
            let mutable i = 0
            while i < MODS {
                concurrently { function() {
                    a.send(i as integer)
                }() }
                a.receive()
                runtime::gosched()
                i += 1
            }
        }
    },
    interface_t: function() {
        let mutable a = 0 as integer as any
        {
            let mutable i = 0
            while i < MODS {
                a = assert_as<integer>(a) + 1
                runtime::gosched()
                i += 1
            }
        }
    },
}, Modifier {
    name: "uintptr",
    t: function() {
        let mutable a: uintptr = 0
        {
            let mutable i = 0
            while i < MODS {
                a += 1
                runtime::gosched()
                i += 1
            }
        }
    },
    pointer_t: function() {
        let mutable a = function() -> &uintptr {
            return &uintptr::zero()
        }()
        {
            let mutable i = 0
            while i < MODS {
                *a += 1
                runtime::gosched()
                i += 1
            }
        }
    },
    array_t: function() {
        let mutable a = ([uintptr; LENGTH])::zero()
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] += 1
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    slice_t: function() {
        let mutable a = ([uintptr])::with_length(LENGTH)
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] += 1
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    map_t: function() {
        let mutable a = ({uintptr: uintptr})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[i as uintptr] = i as uintptr
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] += 1
                }
                runtime::gosched()
                i += 1
            }
        }
    },
    map_pointer_key_t: function() {
        let mutable a = ({&uintptr: uintptr})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[&uintptr::zero()] = i as uintptr
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] += 1
                    runtime::gosched()
                }
                i += 1
            }
        }
    },
    chan_t: function() {
        let a = Channel<uintptr>::new()
        {
            let mutable i = 0
            while i < MODS {
                concurrently { function() {
                    a.send(i as uintptr)
                }() }
                a.receive()
                runtime::gosched()
                i += 1
            }
        }
    },
    interface_t: function() {
        let mutable a = 0 as uintptr as any
        {
            let mutable i = 0
            while i < MODS {
                a = assert_as<uintptr>(a) + 1
                runtime::gosched()
                i += 1
            }
        }
    },
}, Modifier {
    name: "string",
    t: function() {
        let mutable s: string = ""
        let f = function(a: string) -> string {
            return a
        }
        {
            let mutable i = 0
            while i < MODS {
                s = str(i)
                s = f(s)
                i += 1
            }
        }
    },
    pointer_t: function() {
        let mutable a = function() -> &string {
            return &string::zero()
        }()
        {
            let mutable i = 0
            while i < MODS {
                *a = str(i)
                runtime::gosched()
                i += 1
            }
        }
    },
    array_t: function() {
        let mutable a = ([string; LENGTH])::zero()
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] = str(i)
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    slice_t: function() {
        let mutable a = ([string])::with_length(LENGTH)
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j] = str(i)
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    map_t: function() {
        let mutable a = ({string: string})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[i as string] = str(i)
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] = str(i)
                }
                runtime::gosched()
                i += 1
            }
        }
    },
    map_pointer_key_t: function() {
        let mutable a = ({&string: string})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                a[&string::zero()] = str(i)
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for k in a.keys() {
                    a[k] = str(i)
                    runtime::gosched()
                }
                i += 1
            }
        }
    },
    chan_t: function() {
        let a = Channel<string>::new()
        {
            let mutable i = 0
            while i < MODS {
                concurrently { function() {
                    a.send(str(i))
                }() }
                a.receive()
                runtime::gosched()
                i += 1
            }
        }
    },
    interface_t: function() {
        let mutable a = str(0) as any
        let f = function(a: string) -> string {
            return a
        }
        {
            let mutable i = 0
            while i < MODS {
                a = str(i)
                a = f(assert_as<string>(a))
                runtime::gosched()
                i += 1
            }
        }
    },
}, Modifier {
    name: "structT",
    t: function() {
        let mutable s = new_struct_t()
        {
            let mutable i = 0
            while i < MODS {
                s.u8 += 1
                s.u16 += 1
                s.u32 += 1
                s.u64 += 1
                s.i8 += 1
                s.i16 += 1
                s.i32 += 1
                s.i64 += 1
                s.f32 *= 1.01
                s.f64 *= 1.01
                s.c64 = complex(s.c64.real() * 1.01, s.c64.imag() * 1.01)
                s.c128 = complex(s.c128.real() * 1.01, s.c128.imag() * 1.01)
                s.b += 1
                s.r += 1
                s.u += 1
                s.in += 1
                s.uip += 1
                s.s = str(i)
                runtime::gosched()
                i += 1
            }
        }
    },
    pointer_t: function() {
        let mutable s = function() -> &StructT {
            let mutable t = new_struct_t()
            return &t
        }()
        {
            let mutable i = 0
            while i < MODS {
                s.u8 += 1
                s.u16 += 1
                s.u32 += 1
                s.u64 += 1
                s.i8 += 1
                s.i16 += 1
                s.i32 += 1
                s.i64 += 1
                s.f32 *= 1.01
                s.f64 *= 1.01
                s.c64 = complex(s.c64.real() * 1.01, s.c64.imag() * 1.01)
                s.c128 = complex(s.c128.real() * 1.01, s.c128.imag() * 1.01)
                s.b += 1
                s.r += 1
                s.u += 1
                s.in += 1
                s.uip += 1
                s.s = str(i)
                runtime::gosched()
                i += 1
            }
        }
    },
    array_t: function() {
        let mutable a = ([StructT; LENGTH])::zero()
        {
            let mutable i = 0
            while i < a.length() {
                a[i] = new_struct_t()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j].u8 += 1
                        a[j].u16 += 1
                        a[j].u32 += 1
                        a[j].u64 += 1
                        a[j].i8 += 1
                        a[j].i16 += 1
                        a[j].i32 += 1
                        a[j].i64 += 1
                        a[j].f32 *= 1.01
                        a[j].f64 *= 1.01
                        a[j].c64 = complex(a[j].c64.real() * 1.01, a[j].c64.imag() * 1.01)
                        a[j].c128 = complex(a[j].c128.real() * 1.01, a[j].c128.imag() * 1.01)
                        a[j].b += 1
                        a[j].r += 1
                        a[j].u += 1
                        a[j].in += 1
                        a[j].uip += 1
                        a[j].s = str(i)
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    slice_t: function() {
        let mutable a = ([StructT])::with_length(LENGTH)
        {
            let mutable i = 0
            while i < a.length() {
                a[i] = new_struct_t()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                {
                    let mutable j = 0
                    while j < a.length() {
                        a[j].u8 += 1
                        a[j].u16 += 1
                        a[j].u32 += 1
                        a[j].u64 += 1
                        a[j].i8 += 1
                        a[j].i16 += 1
                        a[j].i32 += 1
                        a[j].i64 += 1
                        a[j].f32 *= 1.01
                        a[j].f64 *= 1.01
                        a[j].c64 = complex(a[j].c64.real() * 1.01, a[j].c64.imag() * 1.01)
                        a[j].c128 = complex(a[j].c128.real() * 1.01, a[j].c128.imag() * 1.01)
                        a[j].b += 1
                        a[j].r += 1
                        a[j].u += 1
                        a[j].in += 1
                        a[j].uip += 1
                        a[j].s = str(i)
                        runtime::gosched()
                        j += 1
                    }
                }
                i += 1
            }
        }
    },
    map_t: function() {
        let mutable a = ({StructT: StructT})::new()
        {
            let mutable i = 0
            while i < LENGTH {
                let mutable m = new_struct_t()
                m.in = i
                a[m] = new_struct_t()
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for j in a.keys() {
                    let mutable m = a[j]
                    m.u8 += 1
                    m.u16 += 1
                    m.u32 += 1
                    m.u64 += 1
                    m.i8 += 1
                    m.i16 += 1
                    m.i32 += 1
                    m.i64 += 1
                    m.f32 *= 1.01
                    m.f64 *= 1.01
                    m.c64 = complex(a[j].c64.real() * 1.01, a[j].c64.imag() * 1.01)
                    m.c128 = complex(a[j].c128.real() * 1.01, a[j].c128.imag() * 1.01)
                    m.b += 1
                    m.r += 1
                    m.u += 1
                    m.in += 1
                    m.uip += 1
                    m.s = str(i)
                    a[j] = m
                    runtime::gosched()
                }
                runtime::gosched()
                i += 1
            }
        }
    },
    map_pointer_key_t: function() {
        let mutable a = ({&StructT: StructT})::new()
        let f = function() -> &StructT {
            let mutable m = new_struct_t()
            return &m
        }
        {
            let mutable i = 0
            while i < LENGTH {
                let mutable m = f()
                m.in = i
                a[m] = new_struct_t()
                runtime::gosched()
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < MODS {
                for j in a.keys() {
                    let mutable m = a[j]
                    m.u8 += 1
                    m.u16 += 1
                    m.u32 += 1
                    m.u64 += 1
                    m.i8 += 1
                    m.i16 += 1
                    m.i32 += 1
                    m.i64 += 1
                    m.f32 *= 1.01
                    m.f64 *= 1.01
                    m.c64 = complex(a[j].c64.real() * 1.01, a[j].c64.imag() * 1.01)
                    m.c128 = complex(a[j].c128.real() * 1.01, a[j].c128.imag() * 1.01)
                    m.b += 1
                    m.r += 1
                    m.u += 1
                    m.in += 1
                    m.uip += 1
                    m.s = str(i)
                    a[j] = m
                    runtime::gosched()
                }
                runtime::gosched()
                i += 1
            }
        }
    },
    chan_t: function() {
        let a = Channel<StructT>::new()
        {
            let mutable i = 0
            while i < MODS {
                concurrently { function() {
                    a.send(new_struct_t())
                }() }
                a.receive()
                runtime::gosched()
                i += 1
            }
        }
    },
    interface_t: function() {
        let mutable a = new_struct_t() as any
        {
            let mutable i = 0
            while i < MODS {
                a = assert_as<StructT>(a)
                runtime::gosched()
                i += 1
            }
        }
    },
}]

struct StructT {
    u8: uint8,
    u16: uint16,
    u32: uint32,
    u64: uint64,
    i8: int8,
    i16: int16,
    i32: int32,
    i64: int64,
    f32: float32,
    f64: float,
    c64: complex32,
    c128: complex64,
    b: byte,
    r: character,
    u: uint,
    in: integer,
    uip: uintptr,
    s: string,
}

function new_struct_t() -> StructT {
    return StructT {
        f32: 1.01,
        f64: 1.01,
        c64: complex(1.01 as float32, 1.01 as float32),
        c128: complex(1.01 as float, 1.01 as float),
    }
}

function str(in: integer) -> string {
    when in % 3 is {
        0 => {
            return "Hello"
        }
        1 => {
            return "world"
        }
        2 => {
            return "!"
        }
    }
    return "?"
}
