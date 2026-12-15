// run

// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Test independent goroutines modifying a comprehensive
// variety of vars during aggressive garbage collection.

// The point is to catch GC regressions like fixedbugs/issue22781.go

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
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < GOROUTINES {
            for t in types {
                let mutable err = t.valid()
                if err != nil {
                    panic(err)
                }
                wg.add(1)
                concurrently { function(mutable f: Modifier) {
                        let mutable wg2: sync::WaitGroup = sync::WaitGroup {}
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
                                        f.pointert()
                                        wg2.done()
                                    }() }
                                wg2.add(1)
                                concurrently { function() {
                                        f.arrayt()
                                        wg2.done()
                                    }() }
                                wg2.add(1)
                                concurrently { function() {
                                        f.slicet()
                                        wg2.done()
                                    }() }
                                wg2.add(1)
                                concurrently { function() {
                                        f.mapt()
                                        wg2.done()
                                    }() }
                                wg2.add(1)
                                concurrently { function() {
                                        f.map_pointer_keyt()
                                        wg2.done()
                                    }() }
                                wg2.add(1)
                                concurrently { function() {
                                        f.chant()
                                        wg2.done()
                                    }() }
                                wg2.add(1)
                                concurrently { function() {
                                        f.interfacet()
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
    pointert: () -> unit,
    arrayt: () -> unit,
    slicet: () -> unit,
    mapt: () -> unit,
    map_pointer_keyt: () -> unit,
    chant: () -> unit,
    interfacet: () -> unit,
}

function (mutable a: Modifier).valid() -> Error {
    when {
        a.name == "" => {
            return errors::new("modifier without name")
        }
        a.t == nil => {
            return errors::new(a.name + " missing t")
        }
        a.pointert == nil => {
            return errors::new(a.name + " missing pointerT")
        }
        a.arrayt == nil => {
            return errors::new(a.name + " missing arrayT")
        }
        a.slicet == nil => {
            return errors::new(a.name + " missing sliceT")
        }
        a.mapt == nil => {
            return errors::new(a.name + " missing mapT")
        }
        a.map_pointer_keyt == nil => {
            return errors::new(a.name + " missing mapPointerKeyT")
        }
        a.chant == nil => {
            return errors::new(a.name + " missing chanT")
        }
        a.interfacet == nil => {
            return errors::new(a.name + " missing interfaceT")
        }
        _ => {
            return nil
        }
    }
}

let types = ([Modifier]) { Modifier { name: "bool", t: function() {
    let mutable a_1: boolean = false
    {
        let mutable i = 0
        while i < MODS {
            a_1 = not a_1
            runtime::gosched()
            i += 1
        }
    }
}, pointert: function() {
    let mutable a_2 = function() -> &boolean {
        return new(boolean)
    }()
    {
        let mutable i_1 = 0
        while i_1 < MODS {
            *a_2 = not *a_2
            runtime::gosched()
            i_1 += 1
        }
    }
}, arrayt: function() {
    let mutable a_3 = ([boolean; LENGTH])::zero()
    {
        let mutable i_2 = 0
        while i_2 < MODS {
            {
                let mutable j = 0
                while j < a_3.length() {
                    a_3[j] = not a_3[j]
                    runtime::gosched()
                    j += 1
                }
            }
            i_2 += 1
        }
    }
}, slicet: function() {
    let mutable a_4 = ([boolean])::with_length(LENGTH)
    {
        let mutable i_3 = 0
        while i_3 < MODS {
            {
                let mutable j_1 = 0
                while j_1 < a_4.length() {
                    a_4[j_1] = not a_4[j_1]
                    runtime::gosched()
                    j_1 += 1
                }
            }
            i_3 += 1
        }
    }
}, mapt: function() {
    let mutable a_5 = ({boolean: boolean})::new()
    {
        let mutable i_4 = 0
        while i_4 < MODS {
            a_5[false] = not a_5[false]
            a_5[true] = not a_5[true]
            runtime::gosched()
            i_4 += 1
        }
    }
}, map_pointer_keyt: function() {
    let mutable a_6 = ({&boolean: boolean})::new()
    {
        let mutable i_5 = 0
        while i_5 < LENGTH {
            a_6[new(boolean)] = false
            runtime::gosched()
            i_5 += 1
        }
    }
    {
        let mutable i_6 = 0
        while i_6 < MODS {
            for (k, v) in a_6 {
                a_6[k] = not v
                runtime::gosched()
            }
            i_6 += 1
        }
    }
}, chant: function() {
    let mutable a_7 = Channel<boolean>::new()
    {
        let mutable i_7 = 0
        while i_7 < MODS {
            concurrently { function() {
                    a_7.send(false)
                }() }
            a_7.receive()
            runtime::gosched()
            i_7 += 1
        }
    }
}, interfacet: function() {
    let mutable a_8 = ((false as boolean) as any)
    {
        let mutable i_8 = 0
        while i_8 < MODS {
            a_8 = not assert_as<boolean>(a_8)
            runtime::gosched()
            i_8 += 1
        }
    }
} }, Modifier { name: "uint8", t: function() {
    let mutable u_1: uint8 = 0
    {
        let mutable i_9 = 0
        while i_9 < MODS {
            u_1 += 1
            runtime::gosched()
            i_9 += 1
        }
    }
}, pointert: function() {
    let mutable a_9 = function() -> &uint8 {
        return new(uint8)
    }()
    {
        let mutable i_10 = 0
        while i_10 < MODS {
            *a_9 += 1
            runtime::gosched()
            i_10 += 1
        }
    }
}, arrayt: function() {
    let mutable a_10 = ([uint8; LENGTH])::zero()
    {
        let mutable i_11 = 0
        while i_11 < MODS {
            {
                let mutable j_2 = 0
                while j_2 < a_10.length() {
                    a_10[j_2] += 1
                    runtime::gosched()
                    j_2 += 1
                }
            }
            i_11 += 1
        }
    }
}, slicet: function() {
    let mutable a_11 = ([uint8])::with_length(LENGTH)
    {
        let mutable i_12 = 0
        while i_12 < MODS {
            {
                let mutable j_3 = 0
                while j_3 < a_11.length() {
                    a_11[j_3] += 1
                    runtime::gosched()
                    j_3 += 1
                }
            }
            i_12 += 1
        }
    }
}, mapt: function() {
    let mutable a_12 = ({uint8: uint8})::new()
    {
        let mutable i_13 = 0
        while i_13 < LENGTH {
            a_12[(i_13 as uint8)] = (i_13 as uint8)
            runtime::gosched()
            i_13 += 1
        }
    }
    {
        let mutable i_14 = 0
        while i_14 < MODS {
            for k_1 in a_12.keys() {
                a_12[k_1] += 1
            }
            runtime::gosched()
            i_14 += 1
        }
    }
}, map_pointer_keyt: function() {
    let mutable a_13 = ({&uint8: uint8})::new()
    {
        let mutable i_15 = 0
        while i_15 < LENGTH {
            a_13[new(uint8)] = (i_15 as uint8)
            runtime::gosched()
            i_15 += 1
        }
    }
    {
        let mutable i_16 = 0
        while i_16 < MODS {
            for k_2 in a_13.keys() {
                a_13[k_2] += 1
                runtime::gosched()
            }
            i_16 += 1
        }
    }
}, chant: function() {
    let mutable a_14 = Channel<uint8>::new()
    {
        let mutable i_17 = 0
        while i_17 < MODS {
            concurrently { function() {
                    a_14.send((i_17 as uint8))
                }() }
            a_14.receive()
            runtime::gosched()
            i_17 += 1
        }
    }
}, interfacet: function() {
    let mutable a_15 = ((0 as uint8) as any)
    {
        let mutable i_18 = 0
        while i_18 < MODS {
            a_15 = assert_as<uint8>(a_15) + 1
            runtime::gosched()
            i_18 += 1
        }
    }
} }, Modifier { name: "uint16", t: function() {
    let mutable u_2: uint16 = 0
    {
        let mutable i_19 = 0
        while i_19 < MODS {
            u_2 += 1
            runtime::gosched()
            i_19 += 1
        }
    }
}, pointert: function() {
    let mutable a_16 = function() -> &uint16 {
        return new(uint16)
    }()
    {
        let mutable i_20 = 0
        while i_20 < MODS {
            *a_16 += 1
            runtime::gosched()
            i_20 += 1
        }
    }
}, arrayt: function() {
    let mutable a_17 = ([uint16; LENGTH])::zero()
    {
        let mutable i_21 = 0
        while i_21 < MODS {
            {
                let mutable j_4 = 0
                while j_4 < a_17.length() {
                    a_17[j_4] += 1
                    runtime::gosched()
                    j_4 += 1
                }
            }
            i_21 += 1
        }
    }
}, slicet: function() {
    let mutable a_18 = ([uint16])::with_length(LENGTH)
    {
        let mutable i_22 = 0
        while i_22 < MODS {
            {
                let mutable j_5 = 0
                while j_5 < a_18.length() {
                    a_18[j_5] += 1
                    runtime::gosched()
                    j_5 += 1
                }
            }
            i_22 += 1
        }
    }
}, mapt: function() {
    let mutable a_19 = ({uint16: uint16})::new()
    {
        let mutable i_23 = 0
        while i_23 < LENGTH {
            a_19[(i_23 as uint16)] = (i_23 as uint16)
            runtime::gosched()
            i_23 += 1
        }
    }
    {
        let mutable i_24 = 0
        while i_24 < MODS {
            for k_3 in a_19.keys() {
                a_19[k_3] += 1
            }
            runtime::gosched()
            i_24 += 1
        }
    }
}, map_pointer_keyt: function() {
    let mutable a_20 = ({&uint16: uint16})::new()
    {
        let mutable i_25 = 0
        while i_25 < LENGTH {
            a_20[new(uint16)] = (i_25 as uint16)
            runtime::gosched()
            i_25 += 1
        }
    }
    {
        let mutable i_26 = 0
        while i_26 < MODS {
            for k_4 in a_20.keys() {
                a_20[k_4] += 1
                runtime::gosched()
            }
            i_26 += 1
        }
    }
}, chant: function() {
    let mutable a_21 = Channel<uint16>::new()
    {
        let mutable i_27 = 0
        while i_27 < MODS {
            concurrently { function() {
                    a_21.send((i_27 as uint16))
                }() }
            a_21.receive()
            runtime::gosched()
            i_27 += 1
        }
    }
}, interfacet: function() {
    let mutable a_22 = ((0 as uint16) as any)
    {
        let mutable i_28 = 0
        while i_28 < MODS {
            a_22 = assert_as<uint16>(a_22) + 1
            runtime::gosched()
            i_28 += 1
        }
    }
} }, Modifier { name: "uint32", t: function() {
    let mutable u_3: uint32 = 0
    {
        let mutable i_29 = 0
        while i_29 < MODS {
            u_3 += 1
            runtime::gosched()
            i_29 += 1
        }
    }
}, pointert: function() {
    let mutable a_23 = function() -> &uint32 {
        return new(uint32)
    }()
    {
        let mutable i_30 = 0
        while i_30 < MODS {
            *a_23 += 1
            runtime::gosched()
            i_30 += 1
        }
    }
}, arrayt: function() {
    let mutable a_24 = ([uint32; LENGTH])::zero()
    {
        let mutable i_31 = 0
        while i_31 < MODS {
            {
                let mutable j_6 = 0
                while j_6 < a_24.length() {
                    a_24[j_6] += 1
                    runtime::gosched()
                    j_6 += 1
                }
            }
            i_31 += 1
        }
    }
}, slicet: function() {
    let mutable a_25 = ([uint32])::with_length(LENGTH)
    {
        let mutable i_32 = 0
        while i_32 < MODS {
            {
                let mutable j_7 = 0
                while j_7 < a_25.length() {
                    a_25[j_7] += 1
                    runtime::gosched()
                    j_7 += 1
                }
            }
            i_32 += 1
        }
    }
}, mapt: function() {
    let mutable a_26 = ({uint32: uint32})::new()
    {
        let mutable i_33 = 0
        while i_33 < LENGTH {
            a_26[(i_33 as uint32)] = (i_33 as uint32)
            runtime::gosched()
            i_33 += 1
        }
    }
    {
        let mutable i_34 = 0
        while i_34 < MODS {
            for k_5 in a_26.keys() {
                a_26[k_5] += 1
            }
            runtime::gosched()
            i_34 += 1
        }
    }
}, map_pointer_keyt: function() {
    let mutable a_27 = ({&uint32: uint32})::new()
    {
        let mutable i_35 = 0
        while i_35 < LENGTH {
            a_27[new(uint32)] = (i_35 as uint32)
            runtime::gosched()
            i_35 += 1
        }
    }
    {
        let mutable i_36 = 0
        while i_36 < MODS {
            for k_6 in a_27.keys() {
                a_27[k_6] += 1
                runtime::gosched()
            }
            i_36 += 1
        }
    }
}, chant: function() {
    let mutable a_28 = Channel<uint32>::new()
    {
        let mutable i_37 = 0
        while i_37 < MODS {
            concurrently { function() {
                    a_28.send((i_37 as uint32))
                }() }
            a_28.receive()
            runtime::gosched()
            i_37 += 1
        }
    }
}, interfacet: function() {
    let mutable a_29 = ((0 as uint32) as any)
    {
        let mutable i_38 = 0
        while i_38 < MODS {
            a_29 = assert_as<uint32>(a_29) + 1
            runtime::gosched()
            i_38 += 1
        }
    }
} }, Modifier { name: "uint64", t: function() {
    let mutable u_4: uint64 = 0
    {
        let mutable i_39 = 0
        while i_39 < MODS {
            u_4 += 1
            runtime::gosched()
            i_39 += 1
        }
    }
}, pointert: function() {
    let mutable a_30 = function() -> &uint64 {
        return new(uint64)
    }()
    {
        let mutable i_40 = 0
        while i_40 < MODS {
            *a_30 += 1
            runtime::gosched()
            i_40 += 1
        }
    }
}, arrayt: function() {
    let mutable a_31 = ([uint64; LENGTH])::zero()
    {
        let mutable i_41 = 0
        while i_41 < MODS {
            {
                let mutable j_8 = 0
                while j_8 < a_31.length() {
                    a_31[j_8] += 1
                    runtime::gosched()
                    j_8 += 1
                }
            }
            i_41 += 1
        }
    }
}, slicet: function() {
    let mutable a_32 = ([uint64])::with_length(LENGTH)
    {
        let mutable i_42 = 0
        while i_42 < MODS {
            {
                let mutable j_9 = 0
                while j_9 < a_32.length() {
                    a_32[j_9] += 1
                    runtime::gosched()
                    j_9 += 1
                }
            }
            i_42 += 1
        }
    }
}, mapt: function() {
    let mutable a_33 = ({uint64: uint64})::new()
    {
        let mutable i_43 = 0
        while i_43 < LENGTH {
            a_33[(i_43 as uint64)] = (i_43 as uint64)
            runtime::gosched()
            i_43 += 1
        }
    }
    {
        let mutable i_44 = 0
        while i_44 < MODS {
            for k_7 in a_33.keys() {
                a_33[k_7] += 1
            }
            runtime::gosched()
            i_44 += 1
        }
    }
}, map_pointer_keyt: function() {
    let mutable a_34 = ({&uint64: uint64})::new()
    {
        let mutable i_45 = 0
        while i_45 < LENGTH {
            a_34[new(uint64)] = (i_45 as uint64)
            runtime::gosched()
            i_45 += 1
        }
    }
    {
        let mutable i_46 = 0
        while i_46 < MODS {
            for k_8 in a_34.keys() {
                a_34[k_8] += 1
                runtime::gosched()
            }
            i_46 += 1
        }
    }
}, chant: function() {
    let mutable a_35 = Channel<uint64>::new()
    {
        let mutable i_47 = 0
        while i_47 < MODS {
            concurrently { function() {
                    a_35.send((i_47 as uint64))
                }() }
            a_35.receive()
            runtime::gosched()
            i_47 += 1
        }
    }
}, interfacet: function() {
    let mutable a_36 = ((0 as uint64) as any)
    {
        let mutable i_48 = 0
        while i_48 < MODS {
            a_36 = assert_as<uint64>(a_36) + 1
            runtime::gosched()
            i_48 += 1
        }
    }
} }, Modifier { name: "int8", t: function() {
    let mutable u_5: int8 = 0
    {
        let mutable i_49 = 0
        while i_49 < MODS {
            u_5 += 1
            runtime::gosched()
            i_49 += 1
        }
    }
}, pointert: function() {
    let mutable a_37 = function() -> &int8 {
        return new(int8)
    }()
    {
        let mutable i_50 = 0
        while i_50 < MODS {
            *a_37 += 1
            runtime::gosched()
            i_50 += 1
        }
    }
}, arrayt: function() {
    let mutable a_38 = ([int8; LENGTH])::zero()
    {
        let mutable i_51 = 0
        while i_51 < MODS {
            {
                let mutable j_10 = 0
                while j_10 < a_38.length() {
                    a_38[j_10] += 1
                    runtime::gosched()
                    j_10 += 1
                }
            }
            i_51 += 1
        }
    }
}, slicet: function() {
    let mutable a_39 = ([int8])::with_length(LENGTH)
    {
        let mutable i_52 = 0
        while i_52 < MODS {
            {
                let mutable j_11 = 0
                while j_11 < a_39.length() {
                    a_39[j_11] += 1
                    runtime::gosched()
                    j_11 += 1
                }
            }
            i_52 += 1
        }
    }
}, mapt: function() {
    let mutable a_40 = ({int8: int8})::new()
    {
        let mutable i_53 = 0
        while i_53 < LENGTH {
            a_40[(i_53 as int8)] = (i_53 as int8)
            runtime::gosched()
            i_53 += 1
        }
    }
    {
        let mutable i_54 = 0
        while i_54 < MODS {
            for k_9 in a_40.keys() {
                a_40[k_9] += 1
            }
            runtime::gosched()
            i_54 += 1
        }
    }
}, map_pointer_keyt: function() {
    let mutable a_41 = ({&int8: int8})::new()
    {
        let mutable i_55 = 0
        while i_55 < LENGTH {
            a_41[new(int8)] = (i_55 as int8)
            runtime::gosched()
            i_55 += 1
        }
    }
    {
        let mutable i_56 = 0
        while i_56 < MODS {
            for k_10 in a_41.keys() {
                a_41[k_10] += 1
                runtime::gosched()
            }
            i_56 += 1
        }
    }
}, chant: function() {
    let mutable a_42 = Channel<int8>::new()
    {
        let mutable i_57 = 0
        while i_57 < MODS {
            concurrently { function() {
                    a_42.send((i_57 as int8))
                }() }
            a_42.receive()
            runtime::gosched()
            i_57 += 1
        }
    }
}, interfacet: function() {
    let mutable a_43 = ((0 as int8) as any)
    {
        let mutable i_58 = 0
        while i_58 < MODS {
            a_43 = assert_as<int8>(a_43) + 1
            runtime::gosched()
            i_58 += 1
        }
    }
} }, Modifier { name: "int16", t: function() {
    let mutable u_6: int16 = 0
    {
        let mutable i_59 = 0
        while i_59 < MODS {
            u_6 += 1
            runtime::gosched()
            i_59 += 1
        }
    }
}, pointert: function() {
    let mutable a_44 = function() -> &int16 {
        return new(int16)
    }()
    {
        let mutable i_60 = 0
        while i_60 < MODS {
            *a_44 += 1
            runtime::gosched()
            i_60 += 1
        }
    }
}, arrayt: function() {
    let mutable a_45 = ([int16; LENGTH])::zero()
    {
        let mutable i_61 = 0
        while i_61 < MODS {
            {
                let mutable j_12 = 0
                while j_12 < a_45.length() {
                    a_45[j_12] += 1
                    runtime::gosched()
                    j_12 += 1
                }
            }
            i_61 += 1
        }
    }
}, slicet: function() {
    let mutable a_46 = ([int16])::with_length(LENGTH)
    {
        let mutable i_62 = 0
        while i_62 < MODS {
            {
                let mutable j_13 = 0
                while j_13 < a_46.length() {
                    a_46[j_13] += 1
                    runtime::gosched()
                    j_13 += 1
                }
            }
            i_62 += 1
        }
    }
}, mapt: function() {
    let mutable a_47 = ({int16: int16})::new()
    {
        let mutable i_63 = 0
        while i_63 < LENGTH {
            a_47[(i_63 as int16)] = (i_63 as int16)
            runtime::gosched()
            i_63 += 1
        }
    }
    {
        let mutable i_64 = 0
        while i_64 < MODS {
            for k_11 in a_47.keys() {
                a_47[k_11] += 1
            }
            runtime::gosched()
            i_64 += 1
        }
    }
}, map_pointer_keyt: function() {
    let mutable a_48 = ({&int16: int16})::new()
    {
        let mutable i_65 = 0
        while i_65 < LENGTH {
            a_48[new(int16)] = (i_65 as int16)
            runtime::gosched()
            i_65 += 1
        }
    }
    {
        let mutable i_66 = 0
        while i_66 < MODS {
            for k_12 in a_48.keys() {
                a_48[k_12] += 1
                runtime::gosched()
            }
            i_66 += 1
        }
    }
}, chant: function() {
    let mutable a_49 = Channel<int16>::new()
    {
        let mutable i_67 = 0
        while i_67 < MODS {
            concurrently { function() {
                    a_49.send((i_67 as int16))
                }() }
            a_49.receive()
            runtime::gosched()
            i_67 += 1
        }
    }
}, interfacet: function() {
    let mutable a_50 = ((0 as int16) as any)
    {
        let mutable i_68 = 0
        while i_68 < MODS {
            a_50 = assert_as<int16>(a_50) + 1
            runtime::gosched()
            i_68 += 1
        }
    }
} }, Modifier { name: "int32", t: function() {
    let mutable u_7: int32 = 0
    {
        let mutable i_69 = 0
        while i_69 < MODS {
            u_7 += 1
            runtime::gosched()
            i_69 += 1
        }
    }
}, pointert: function() {
    let mutable a_51 = function() -> &int32 {
        return new(int32)
    }()
    {
        let mutable i_70 = 0
        while i_70 < MODS {
            *a_51 += 1
            runtime::gosched()
            i_70 += 1
        }
    }
}, arrayt: function() {
    let mutable a_52 = ([int32; LENGTH])::zero()
    {
        let mutable i_71 = 0
        while i_71 < MODS {
            {
                let mutable j_14 = 0
                while j_14 < a_52.length() {
                    a_52[j_14] += 1
                    runtime::gosched()
                    j_14 += 1
                }
            }
            i_71 += 1
        }
    }
}, slicet: function() {
    let mutable a_53 = ([int32])::with_length(LENGTH)
    {
        let mutable i_72 = 0
        while i_72 < MODS {
            {
                let mutable j_15 = 0
                while j_15 < a_53.length() {
                    a_53[j_15] += 1
                    runtime::gosched()
                    j_15 += 1
                }
            }
            i_72 += 1
        }
    }
}, mapt: function() {
    let mutable a_54 = ({int32: int32})::new()
    {
        let mutable i_73 = 0
        while i_73 < LENGTH {
            a_54[(i_73 as int32)] = (i_73 as int32)
            runtime::gosched()
            i_73 += 1
        }
    }
    {
        let mutable i_74 = 0
        while i_74 < MODS {
            for k_13 in a_54.keys() {
                a_54[k_13] += 1
            }
            runtime::gosched()
            i_74 += 1
        }
    }
}, map_pointer_keyt: function() {
    let mutable a_55 = ({&int32: int32})::new()
    {
        let mutable i_75 = 0
        while i_75 < LENGTH {
            a_55[new(int32)] = (i_75 as int32)
            runtime::gosched()
            i_75 += 1
        }
    }
    {
        let mutable i_76 = 0
        while i_76 < MODS {
            for k_14 in a_55.keys() {
                a_55[k_14] += 1
                runtime::gosched()
            }
            i_76 += 1
        }
    }
}, chant: function() {
    let mutable a_56 = Channel<int32>::new()
    {
        let mutable i_77 = 0
        while i_77 < MODS {
            concurrently { function() {
                    a_56.send((i_77 as int32))
                }() }
            a_56.receive()
            runtime::gosched()
            i_77 += 1
        }
    }
}, interfacet: function() {
    let mutable a_57 = ((0 as int32) as any)
    {
        let mutable i_78 = 0
        while i_78 < MODS {
            a_57 = assert_as<int32>(a_57) + 1
            runtime::gosched()
            i_78 += 1
        }
    }
} }, Modifier { name: "int64", t: function() {
    let mutable u_8: int64 = 0
    {
        let mutable i_79 = 0
        while i_79 < MODS {
            u_8 += 1
            runtime::gosched()
            i_79 += 1
        }
    }
}, pointert: function() {
    let mutable a_58 = function() -> &int64 {
        return new(int64)
    }()
    {
        let mutable i_80 = 0
        while i_80 < MODS {
            *a_58 += 1
            runtime::gosched()
            i_80 += 1
        }
    }
}, arrayt: function() {
    let mutable a_59 = ([int64; LENGTH])::zero()
    {
        let mutable i_81 = 0
        while i_81 < MODS {
            {
                let mutable j_16 = 0
                while j_16 < a_59.length() {
                    a_59[j_16] += 1
                    runtime::gosched()
                    j_16 += 1
                }
            }
            i_81 += 1
        }
    }
}, slicet: function() {
    let mutable a_60 = ([int64])::with_length(LENGTH)
    {
        let mutable i_82 = 0
        while i_82 < MODS {
            {
                let mutable j_17 = 0
                while j_17 < a_60.length() {
                    a_60[j_17] += 1
                    runtime::gosched()
                    j_17 += 1
                }
            }
            i_82 += 1
        }
    }
}, mapt: function() {
    let mutable a_61 = ({int64: int64})::new()
    {
        let mutable i_83 = 0
        while i_83 < LENGTH {
            a_61[(i_83 as int64)] = (i_83 as int64)
            runtime::gosched()
            i_83 += 1
        }
    }
    {
        let mutable i_84 = 0
        while i_84 < MODS {
            for k_15 in a_61.keys() {
                a_61[k_15] += 1
            }
            runtime::gosched()
            i_84 += 1
        }
    }
}, map_pointer_keyt: function() {
    let mutable a_62 = ({&int64: int64})::new()
    {
        let mutable i_85 = 0
        while i_85 < LENGTH {
            a_62[new(int64)] = (i_85 as int64)
            runtime::gosched()
            i_85 += 1
        }
    }
    {
        let mutable i_86 = 0
        while i_86 < MODS {
            for k_16 in a_62.keys() {
                a_62[k_16] += 1
                runtime::gosched()
            }
            i_86 += 1
        }
    }
}, chant: function() {
    let mutable a_63 = Channel<int64>::new()
    {
        let mutable i_87 = 0
        while i_87 < MODS {
            concurrently { function() {
                    a_63.send((i_87 as int64))
                }() }
            a_63.receive()
            runtime::gosched()
            i_87 += 1
        }
    }
}, interfacet: function() {
    let mutable a_64 = ((0 as int64) as any)
    {
        let mutable i_88 = 0
        while i_88 < MODS {
            a_64 = assert_as<int64>(a_64) + 1
            runtime::gosched()
            i_88 += 1
        }
    }
} }, Modifier { name: "float32", t: function() {
    let mutable u_9 = (1.01 as float32)
    {
        let mutable i_89 = 0
        while i_89 < MODS {
            u_9 *= 1.01
            runtime::gosched()
            i_89 += 1
        }
    }
}, pointert: function() {
    let mutable a_65 = function() -> &float32 {
        return new(float32)
    }()
    *a_65 = 1.01
    {
        let mutable i_90 = 0
        while i_90 < MODS {
            *a_65 *= 1.01
            runtime::gosched()
            i_90 += 1
        }
    }
}, arrayt: function() {
    let mutable a_66 = ([float32; LENGTH])::zero()
    {
        let mutable i_91 = 0
        while i_91 < LENGTH {
            a_66[i_91] = (1.01 as float32)
            runtime::gosched()
            i_91 += 1
        }
    }
    {
        let mutable i_92 = 0
        while i_92 < MODS {
            {
                let mutable j_18 = 0
                while j_18 < a_66.length() {
                    a_66[j_18] *= 1.01
                    runtime::gosched()
                    j_18 += 1
                }
            }
            i_92 += 1
        }
    }
}, slicet: function() {
    let mutable a_67 = ([float32])::with_length(LENGTH)
    {
        let mutable i_93 = 0
        while i_93 < LENGTH {
            a_67[i_93] = (1.01 as float32)
            runtime::gosched()
            i_93 += 1
        }
    }
    {
        let mutable i_94 = 0
        while i_94 < MODS {
            {
                let mutable j_19 = 0
                while j_19 < a_67.length() {
                    a_67[j_19] *= 1.01
                    runtime::gosched()
                    j_19 += 1
                }
            }
            i_94 += 1
        }
    }
}, mapt: function() {
    let mutable a_68 = ({float32: float32})::new()
    {
        let mutable i_95 = 0
        while i_95 < LENGTH {
            a_68[(i_95 as float32)] = (i_95 as float32) + 0.01
            runtime::gosched()
            i_95 += 1
        }
    }
    {
        let mutable i_96 = 0
        while i_96 < MODS {
            for k_17 in a_68.keys() {
                a_68[k_17] *= 1.01
            }
            runtime::gosched()
            i_96 += 1
        }
    }
}, map_pointer_keyt: function() {
    let mutable a_69 = ({&float32: float32})::new()
    {
        let mutable i_97 = 0
        while i_97 < LENGTH {
            a_69[new(float32)] = (i_97 as float32) + 0.01
            runtime::gosched()
            i_97 += 1
        }
    }
    {
        let mutable i_98 = 0
        while i_98 < MODS {
            for k_18 in a_69.keys() {
                a_69[k_18] *= 1.01
                runtime::gosched()
            }
            i_98 += 1
        }
    }
}, chant: function() {
    let mutable a_70 = Channel<float32>::new()
    {
        let mutable i_99 = 0
        while i_99 < MODS {
            concurrently { function() {
                    a_70.send((i_99 as float32))
                }() }
            a_70.receive()
            runtime::gosched()
            i_99 += 1
        }
    }
}, interfacet: function() {
    let mutable a_71 = ((0 as float32) as any)
    {
        let mutable i_100 = 0
        while i_100 < MODS {
            a_71 = assert_as<float32>(a_71) * 1.01
            runtime::gosched()
            i_100 += 1
        }
    }
} }, Modifier { name: "float64", t: function() {
    let mutable u_10 = (1.01 as float)
    {
        let mutable i_101 = 0
        while i_101 < MODS {
            u_10 *= 1.01
            runtime::gosched()
            i_101 += 1
        }
    }
}, pointert: function() {
    let mutable a_72 = function() -> &float {
        return new(float)
    }()
    *a_72 = 1.01
    {
        let mutable i_102 = 0
        while i_102 < MODS {
            *a_72 *= 1.01
            runtime::gosched()
            i_102 += 1
        }
    }
}, arrayt: function() {
    let mutable a_73 = ([float; LENGTH])::zero()
    {
        let mutable i_103 = 0
        while i_103 < LENGTH {
            a_73[i_103] = (1.01 as float)
            runtime::gosched()
            i_103 += 1
        }
    }
    {
        let mutable i_104 = 0
        while i_104 < MODS {
            {
                let mutable j_20 = 0
                while j_20 < a_73.length() {
                    a_73[j_20] *= 1.01
                    runtime::gosched()
                    j_20 += 1
                }
            }
            i_104 += 1
        }
    }
}, slicet: function() {
    let mutable a_74 = ([float])::with_length(LENGTH)
    {
        let mutable i_105 = 0
        while i_105 < LENGTH {
            a_74[i_105] = (1.01 as float)
            runtime::gosched()
            i_105 += 1
        }
    }
    {
        let mutable i_106 = 0
        while i_106 < MODS {
            {
                let mutable j_21 = 0
                while j_21 < a_74.length() {
                    a_74[j_21] *= 1.01
                    runtime::gosched()
                    j_21 += 1
                }
            }
            i_106 += 1
        }
    }
}, mapt: function() {
    let mutable a_75 = ({float: float})::new()
    {
        let mutable i_107 = 0
        while i_107 < LENGTH {
            a_75[(i_107 as float)] = (i_107 as float) + 0.01
            runtime::gosched()
            i_107 += 1
        }
    }
    {
        let mutable i_108 = 0
        while i_108 < MODS {
            for k_19 in a_75.keys() {
                a_75[k_19] *= 1.01
            }
            runtime::gosched()
            i_108 += 1
        }
    }
}, map_pointer_keyt: function() {
    let mutable a_76 = ({&float: float})::new()
    {
        let mutable i_109 = 0
        while i_109 < LENGTH {
            a_76[new(float)] = (i_109 as float) + 0.01
            runtime::gosched()
            i_109 += 1
        }
    }
    {
        let mutable i_110 = 0
        while i_110 < MODS {
            for k_20 in a_76.keys() {
                a_76[k_20] *= 1.01
                runtime::gosched()
            }
            i_110 += 1
        }
    }
}, chant: function() {
    let mutable a_77 = Channel<float>::new()
    {
        let mutable i_111 = 0
        while i_111 < MODS {
            concurrently { function() {
                    a_77.send((i_111 as float))
                }() }
            a_77.receive()
            runtime::gosched()
            i_111 += 1
        }
    }
}, interfacet: function() {
    let mutable a_78 = ((0 as float) as any)
    {
        let mutable i_112 = 0
        while i_112 < MODS {
            a_78 = assert_as<float>(a_78) * 1.01
            runtime::gosched()
            i_112 += 1
        }
    }
} }, Modifier { name: "complex64", t: function() {
    let mutable c = (complex((1.01 as float32), (1.01 as float32)) as complex32)
    {
        let mutable i_113 = 0
        while i_113 < MODS {
            c = complex((c as Real) * 1.01, imag(c) * 1.01)
            runtime::gosched()
            i_113 += 1
        }
    }
}, pointert: function() {
    let mutable a_79 = function() -> &complex32 {
        return new(complex32)
    }()
    *a_79 = (complex((1.01 as float32), (1.01 as float32)) as complex32)
    {
        let mutable i_114 = 0
        while i_114 < MODS {
            *a_79 *= complex(((*a_79) as Real) * 1.01, imag(*a_79) * 1.01)
            runtime::gosched()
            i_114 += 1
        }
    }
}, arrayt: function() {
    let mutable a_80 = ([complex32; LENGTH])::zero()
    {
        let mutable i_115 = 0
        while i_115 < LENGTH {
            a_80[i_115] = (complex((1.01 as float32), (1.01 as float32)) as complex32)
            runtime::gosched()
            i_115 += 1
        }
    }
    {
        let mutable i_116 = 0
        while i_116 < MODS {
            {
                let mutable j_22 = 0
                while j_22 < a_80.length() {
                    a_80[j_22] *= complex((a_80[j_22] as Real) * 1.01, imag(a_80[j_22]) * 1.01)
                    runtime::gosched()
                    j_22 += 1
                }
            }
            i_116 += 1
        }
    }
}, slicet: function() {
    let mutable a_81 = ([complex32])::with_length(LENGTH)
    {
        let mutable i_117 = 0
        while i_117 < LENGTH {
            a_81[i_117] = (complex((1.01 as float32), (1.01 as float32)) as complex32)
            runtime::gosched()
            i_117 += 1
        }
    }
    {
        let mutable i_118 = 0
        while i_118 < MODS {
            {
                let mutable j_23 = 0
                while j_23 < a_81.length() {
                    a_81[j_23] *= complex((a_81[j_23] as Real) * 1.01, imag(a_81[j_23]) * 1.01)
                    runtime::gosched()
                    j_23 += 1
                }
            }
            i_118 += 1
        }
    }
}, mapt: function() {
    let mutable a_82 = ({complex32: complex32})::new()
    {
        let mutable i_119 = 0
        while i_119 < LENGTH {
            a_82[(complex((i_119 as float32), (i_119 as float32)) as complex32)] = (complex((i_119 as float32), (i_119 as float32)) as complex32) + 0.01
            runtime::gosched()
            i_119 += 1
        }
    }
    {
        let mutable i_120 = 0
        while i_120 < MODS {
            for k_21 in a_82.keys() {
                a_82[k_21] *= complex((a_82[k_21] as Real) * 1.01, imag(a_82[k_21]) * 1.01)
            }
            runtime::gosched()
            i_120 += 1
        }
    }
}, map_pointer_keyt: function() {
    let mutable a_83 = ({&complex32: complex32})::new()
    {
        let mutable i_121 = 0
        while i_121 < LENGTH {
            a_83[new(complex32)] = (complex((i_121 as float32), (i_121 as float32)) as complex32) + 0.01
            runtime::gosched()
            i_121 += 1
        }
    }
    {
        let mutable i_122 = 0
        while i_122 < MODS {
            for k_22 in a_83.keys() {
                a_83[k_22] *= complex((a_83[k_22] as Real) * 1.01, imag(a_83[k_22]) * 1.01)
                runtime::gosched()
            }
            i_122 += 1
        }
    }
}, chant: function() {
    let mutable a_84 = Channel<complex32>::new()
    {
        let mutable i_123 = 0
        while i_123 < MODS {
            concurrently { function() {
                    a_84.send((complex((i_123 as float32), (i_123 as float32)) as complex32))
                }() }
            a_84.receive()
            runtime::gosched()
            i_123 += 1
        }
    }
}, interfacet: function() {
    let mutable a_85 = ((complex((1.01 as float32), (1.01 as float32)) as complex32) as any)
    {
        let mutable i_124 = 0
        while i_124 < MODS {
            a_85 = assert_as<complex32>(a_85) * complex((assert_as<complex32>(a_85) as Real) * 1.01, imag(assert_as<complex32>(a_85)) * 1.01)
            runtime::gosched()
            i_124 += 1
        }
    }
} }, Modifier { name: "complex128", t: function() {
    let mutable c_1 = (complex((1.01 as float), (1.01 as float)) as complex64)
    {
        let mutable i_125 = 0
        while i_125 < MODS {
            c_1 = complex((c_1 as Real) * 1.01, imag(c_1) * 1.01)
            runtime::gosched()
            i_125 += 1
        }
    }
}, pointert: function() {
    let mutable a_86 = function() -> &complex64 {
        return new(complex64)
    }()
    *a_86 = (complex((1.01 as float), (1.01 as float)) as complex64)
    {
        let mutable i_126 = 0
        while i_126 < MODS {
            *a_86 *= complex(((*a_86) as Real) * 1.01, imag(*a_86) * 1.01)
            runtime::gosched()
            i_126 += 1
        }
    }
}, arrayt: function() {
    let mutable a_87 = ([complex64; LENGTH])::zero()
    {
        let mutable i_127 = 0
        while i_127 < LENGTH {
            a_87[i_127] = (complex((1.01 as float), (1.01 as float)) as complex64)
            runtime::gosched()
            i_127 += 1
        }
    }
    {
        let mutable i_128 = 0
        while i_128 < MODS {
            {
                let mutable j_24 = 0
                while j_24 < a_87.length() {
                    a_87[j_24] *= complex((a_87[j_24] as Real) * 1.01, imag(a_87[j_24]) * 1.01)
                    runtime::gosched()
                    j_24 += 1
                }
            }
            i_128 += 1
        }
    }
}, slicet: function() {
    let mutable a_88 = ([complex64])::with_length(LENGTH)
    {
        let mutable i_129 = 0
        while i_129 < LENGTH {
            a_88[i_129] = (complex((1.01 as float), (1.01 as float)) as complex64)
            runtime::gosched()
            i_129 += 1
        }
    }
    {
        let mutable i_130 = 0
        while i_130 < MODS {
            {
                let mutable j_25 = 0
                while j_25 < a_88.length() {
                    a_88[j_25] *= complex((a_88[j_25] as Real) * 1.01, imag(a_88[j_25]) * 1.01)
                    runtime::gosched()
                    j_25 += 1
                }
            }
            i_130 += 1
        }
    }
}, mapt: function() {
    let mutable a_89 = ({complex64: complex64})::new()
    {
        let mutable i_131 = 0
        while i_131 < LENGTH {
            a_89[(complex((i_131 as float), (i_131 as float)) as complex64)] = (complex((i_131 as float), (i_131 as float)) as complex64) + 0.01
            runtime::gosched()
            i_131 += 1
        }
    }
    {
        let mutable i_132 = 0
        while i_132 < MODS {
            for k_23 in a_89.keys() {
                a_89[k_23] *= complex((a_89[k_23] as Real) * 1.01, imag(a_89[k_23]) * 1.01)
            }
            runtime::gosched()
            i_132 += 1
        }
    }
}, map_pointer_keyt: function() {
    let mutable a_90 = ({&complex64: complex64})::new()
    {
        let mutable i_133 = 0
        while i_133 < LENGTH {
            a_90[new(complex64)] = (complex((i_133 as float), (i_133 as float)) as complex64) + 0.01
            runtime::gosched()
            i_133 += 1
        }
    }
    {
        let mutable i_134 = 0
        while i_134 < MODS {
            for k_24 in a_90.keys() {
                a_90[k_24] *= complex((a_90[k_24] as Real) * 1.01, imag(a_90[k_24]) * 1.01)
                runtime::gosched()
            }
            i_134 += 1
        }
    }
}, chant: function() {
    let mutable a_91 = Channel<complex64>::new()
    {
        let mutable i_135 = 0
        while i_135 < MODS {
            concurrently { function() {
                    a_91.send((complex((i_135 as float), (i_135 as float)) as complex64))
                }() }
            a_91.receive()
            runtime::gosched()
            i_135 += 1
        }
    }
}, interfacet: function() {
    let mutable a_92 = ((complex((1.01 as float), (1.01 as float)) as complex64) as any)
    {
        let mutable i_136 = 0
        while i_136 < MODS {
            a_92 = assert_as<complex64>(a_92) * complex((assert_as<complex64>(a_92) as Real) * 1.01, imag(assert_as<complex64>(a_92)) * 1.01)
            runtime::gosched()
            i_136 += 1
        }
    }
} }, Modifier { name: "byte", t: function() {
    let mutable a_93: byte = 0
    {
        let mutable i_137 = 0
        while i_137 < MODS {
            a_93 += 1
            runtime::gosched()
            i_137 += 1
        }
    }
}, pointert: function() {
    let mutable a_94 = function() -> &byte {
        return new(byte)
    }()
    {
        let mutable i_138 = 0
        while i_138 < MODS {
            *a_94 += 1
            runtime::gosched()
            i_138 += 1
        }
    }
}, arrayt: function() {
    let mutable a_95 = ([byte; LENGTH])::zero()
    {
        let mutable i_139 = 0
        while i_139 < MODS {
            {
                let mutable j_26 = 0
                while j_26 < a_95.length() {
                    a_95[j_26] += 1
                    runtime::gosched()
                    j_26 += 1
                }
            }
            i_139 += 1
        }
    }
}, slicet: function() {
    let mutable a_96 = ([byte])::with_length(LENGTH)
    {
        let mutable i_140 = 0
        while i_140 < MODS {
            {
                let mutable j_27 = 0
                while j_27 < a_96.length() {
                    a_96[j_27] += 1
                    runtime::gosched()
                    j_27 += 1
                }
            }
            i_140 += 1
        }
    }
}, mapt: function() {
    let mutable a_97 = ({byte: byte})::new()
    {
        let mutable i_141 = 0
        while i_141 < LENGTH {
            a_97[(i_141 as byte)] = (i_141 as byte)
            runtime::gosched()
            i_141 += 1
        }
    }
    {
        let mutable i_142 = 0
        while i_142 < MODS {
            for k_25 in a_97.keys() {
                a_97[k_25] += 1
            }
            runtime::gosched()
            i_142 += 1
        }
    }
}, map_pointer_keyt: function() {
    let mutable a_98 = ({&byte: byte})::new()
    {
        let mutable i_143 = 0
        while i_143 < LENGTH {
            a_98[new(byte)] = (i_143 as byte)
            runtime::gosched()
            i_143 += 1
        }
    }
    {
        let mutable i_144 = 0
        while i_144 < MODS {
            for k_26 in a_98.keys() {
                a_98[k_26] += 1
                runtime::gosched()
            }
            i_144 += 1
        }
    }
}, chant: function() {
    let mutable a_99 = Channel<byte>::new()
    {
        let mutable i_145 = 0
        while i_145 < MODS {
            concurrently { function() {
                    a_99.send((i_145 as byte))
                }() }
            a_99.receive()
            runtime::gosched()
            i_145 += 1
        }
    }
}, interfacet: function() {
    let mutable a_100 = ((0 as byte) as any)
    {
        let mutable i_146 = 0
        while i_146 < MODS {
            a_100 = assert_as<byte>(a_100) + 1
            runtime::gosched()
            i_146 += 1
        }
    }
} }, Modifier { name: "rune", t: function() {
    let mutable a_101: character = 0
    {
        let mutable i_147 = 0
        while i_147 < MODS {
            a_101 += 1
            runtime::gosched()
            i_147 += 1
        }
    }
}, pointert: function() {
    let mutable a_102 = function() -> &character {
        return new(character)
    }()
    {
        let mutable i_148 = 0
        while i_148 < MODS {
            *a_102 += 1
            runtime::gosched()
            i_148 += 1
        }
    }
}, arrayt: function() {
    let mutable a_103 = ([character; LENGTH])::zero()
    {
        let mutable i_149 = 0
        while i_149 < MODS {
            {
                let mutable j_28 = 0
                while j_28 < a_103.length() {
                    a_103[j_28] += 1
                    runtime::gosched()
                    j_28 += 1
                }
            }
            i_149 += 1
        }
    }
}, slicet: function() {
    let mutable a_104 = ([character])::with_length(LENGTH)
    {
        let mutable i_150 = 0
        while i_150 < MODS {
            {
                let mutable j_29 = 0
                while j_29 < a_104.length() {
                    a_104[j_29] += 1
                    runtime::gosched()
                    j_29 += 1
                }
            }
            i_150 += 1
        }
    }
}, mapt: function() {
    let mutable a_105 = ({character: character})::new()
    {
        let mutable i_151 = 0
        while i_151 < LENGTH {
            a_105[(i_151 as character)] = (i_151 as character)
            runtime::gosched()
            i_151 += 1
        }
    }
    {
        let mutable i_152 = 0
        while i_152 < MODS {
            for k_27 in a_105.keys() {
                a_105[k_27] += 1
            }
            runtime::gosched()
            i_152 += 1
        }
    }
}, map_pointer_keyt: function() {
    let mutable a_106 = ({&character: character})::new()
    {
        let mutable i_153 = 0
        while i_153 < LENGTH {
            a_106[new(character)] = (i_153 as character)
            runtime::gosched()
            i_153 += 1
        }
    }
    {
        let mutable i_154 = 0
        while i_154 < MODS {
            for k_28 in a_106.keys() {
                a_106[k_28] += 1
                runtime::gosched()
            }
            i_154 += 1
        }
    }
}, chant: function() {
    let mutable a_107 = Channel<character>::new()
    {
        let mutable i_155 = 0
        while i_155 < MODS {
            concurrently { function() {
                    a_107.send((i_155 as character))
                }() }
            a_107.receive()
            runtime::gosched()
            i_155 += 1
        }
    }
}, interfacet: function() {
    let mutable a_108 = ((0 as character) as any)
    {
        let mutable i_156 = 0
        while i_156 < MODS {
            a_108 = assert_as<character>(a_108) + 1
            runtime::gosched()
            i_156 += 1
        }
    }
} }, Modifier { name: "uint", t: function() {
    let mutable a_109: uint = 0
    {
        let mutable i_157 = 0
        while i_157 < MODS {
            a_109 += 1
            runtime::gosched()
            i_157 += 1
        }
    }
}, pointert: function() {
    let mutable a_110 = function() -> &uint {
        return new(uint)
    }()
    {
        let mutable i_158 = 0
        while i_158 < MODS {
            *a_110 += 1
            runtime::gosched()
            i_158 += 1
        }
    }
}, arrayt: function() {
    let mutable a_111 = ([uint; LENGTH])::zero()
    {
        let mutable i_159 = 0
        while i_159 < MODS {
            {
                let mutable j_30 = 0
                while j_30 < a_111.length() {
                    a_111[j_30] += 1
                    runtime::gosched()
                    j_30 += 1
                }
            }
            i_159 += 1
        }
    }
}, slicet: function() {
    let mutable a_112 = ([uint])::with_length(LENGTH)
    {
        let mutable i_160 = 0
        while i_160 < MODS {
            {
                let mutable j_31 = 0
                while j_31 < a_112.length() {
                    a_112[j_31] += 1
                    runtime::gosched()
                    j_31 += 1
                }
            }
            i_160 += 1
        }
    }
}, mapt: function() {
    let mutable a_113 = ({uint: uint})::new()
    {
        let mutable i_161 = 0
        while i_161 < LENGTH {
            a_113[(i_161 as uint)] = (i_161 as uint)
            runtime::gosched()
            i_161 += 1
        }
    }
    {
        let mutable i_162 = 0
        while i_162 < MODS {
            for k_29 in a_113.keys() {
                a_113[k_29] += 1
            }
            runtime::gosched()
            i_162 += 1
        }
    }
}, map_pointer_keyt: function() {
    let mutable a_114 = ({&uint: uint})::new()
    {
        let mutable i_163 = 0
        while i_163 < LENGTH {
            a_114[new(uint)] = (i_163 as uint)
            runtime::gosched()
            i_163 += 1
        }
    }
    {
        let mutable i_164 = 0
        while i_164 < MODS {
            for k_30 in a_114.keys() {
                a_114[k_30] += 1
                runtime::gosched()
            }
            i_164 += 1
        }
    }
}, chant: function() {
    let mutable a_115 = Channel<uint>::new()
    {
        let mutable i_165 = 0
        while i_165 < MODS {
            concurrently { function() {
                    a_115.send((i_165 as uint))
                }() }
            a_115.receive()
            runtime::gosched()
            i_165 += 1
        }
    }
}, interfacet: function() {
    let mutable a_116 = ((0 as uint) as any)
    {
        let mutable i_166 = 0
        while i_166 < MODS {
            a_116 = assert_as<uint>(a_116) + 1
            runtime::gosched()
            i_166 += 1
        }
    }
} }, Modifier { name: "int", t: function() {
    let mutable a_117: integer = 0
    {
        let mutable i_167 = 0
        while i_167 < MODS {
            a_117 += 1
            runtime::gosched()
            i_167 += 1
        }
    }
}, pointert: function() {
    let mutable a_118 = function() -> &integer {
        return new(integer)
    }()
    {
        let mutable i_168 = 0
        while i_168 < MODS {
            *a_118 += 1
            runtime::gosched()
            i_168 += 1
        }
    }
}, arrayt: function() {
    let mutable a_119 = ([integer; LENGTH])::zero()
    {
        let mutable i_169 = 0
        while i_169 < MODS {
            {
                let mutable j_32 = 0
                while j_32 < a_119.length() {
                    a_119[j_32] += 1
                    runtime::gosched()
                    j_32 += 1
                }
            }
            i_169 += 1
        }
    }
}, slicet: function() {
    let mutable a_120 = ([integer])::with_length(LENGTH)
    {
        let mutable i_170 = 0
        while i_170 < MODS {
            {
                let mutable j_33 = 0
                while j_33 < a_120.length() {
                    a_120[j_33] += 1
                    runtime::gosched()
                    j_33 += 1
                }
            }
            i_170 += 1
        }
    }
}, mapt: function() {
    let mutable a_121 = ({integer: integer})::new()
    {
        let mutable i_171 = 0
        while i_171 < LENGTH {
            a_121[(i_171 as integer)] = (i_171 as integer)
            runtime::gosched()
            i_171 += 1
        }
    }
    {
        let mutable i_172 = 0
        while i_172 < MODS {
            for k_31 in a_121.keys() {
                a_121[k_31] += 1
            }
            runtime::gosched()
            i_172 += 1
        }
    }
}, map_pointer_keyt: function() {
    let mutable a_122 = ({&integer: integer})::new()
    {
        let mutable i_173 = 0
        while i_173 < LENGTH {
            a_122[new(integer)] = (i_173 as integer)
            runtime::gosched()
            i_173 += 1
        }
    }
    {
        let mutable i_174 = 0
        while i_174 < MODS {
            for k_32 in a_122.keys() {
                a_122[k_32] += 1
                runtime::gosched()
            }
            i_174 += 1
        }
    }
}, chant: function() {
    let mutable a_123 = Channel<integer>::new()
    {
        let mutable i_175 = 0
        while i_175 < MODS {
            concurrently { function() {
                    a_123.send((i_175 as integer))
                }() }
            a_123.receive()
            runtime::gosched()
            i_175 += 1
        }
    }
}, interfacet: function() {
    let mutable a_124 = ((0 as integer) as any)
    {
        let mutable i_176 = 0
        while i_176 < MODS {
            a_124 = assert_as<integer>(a_124) + 1
            runtime::gosched()
            i_176 += 1
        }
    }
} }, Modifier { name: "uintptr", t: function() {
    let mutable a_125: uintptr = 0
    {
        let mutable i_177 = 0
        while i_177 < MODS {
            a_125 += 1
            runtime::gosched()
            i_177 += 1
        }
    }
}, pointert: function() {
    let mutable a_126 = function() -> &uintptr {
        return new(uintptr)
    }()
    {
        let mutable i_178 = 0
        while i_178 < MODS {
            *a_126 += 1
            runtime::gosched()
            i_178 += 1
        }
    }
}, arrayt: function() {
    let mutable a_127 = ([uintptr; LENGTH])::zero()
    {
        let mutable i_179 = 0
        while i_179 < MODS {
            {
                let mutable j_34 = 0
                while j_34 < a_127.length() {
                    a_127[j_34] += 1
                    runtime::gosched()
                    j_34 += 1
                }
            }
            i_179 += 1
        }
    }
}, slicet: function() {
    let mutable a_128 = ([uintptr])::with_length(LENGTH)
    {
        let mutable i_180 = 0
        while i_180 < MODS {
            {
                let mutable j_35 = 0
                while j_35 < a_128.length() {
                    a_128[j_35] += 1
                    runtime::gosched()
                    j_35 += 1
                }
            }
            i_180 += 1
        }
    }
}, mapt: function() {
    let mutable a_129 = ({uintptr: uintptr})::new()
    {
        let mutable i_181 = 0
        while i_181 < LENGTH {
            a_129[(i_181 as uintptr)] = (i_181 as uintptr)
            runtime::gosched()
            i_181 += 1
        }
    }
    {
        let mutable i_182 = 0
        while i_182 < MODS {
            for k_33 in a_129.keys() {
                a_129[k_33] += 1
            }
            runtime::gosched()
            i_182 += 1
        }
    }
}, map_pointer_keyt: function() {
    let mutable a_130 = ({&uintptr: uintptr})::new()
    {
        let mutable i_183 = 0
        while i_183 < LENGTH {
            a_130[new(uintptr)] = (i_183 as uintptr)
            runtime::gosched()
            i_183 += 1
        }
    }
    {
        let mutable i_184 = 0
        while i_184 < MODS {
            for k_34 in a_130.keys() {
                a_130[k_34] += 1
                runtime::gosched()
            }
            i_184 += 1
        }
    }
}, chant: function() {
    let mutable a_131 = Channel<uintptr>::new()
    {
        let mutable i_185 = 0
        while i_185 < MODS {
            concurrently { function() {
                    a_131.send((i_185 as uintptr))
                }() }
            a_131.receive()
            runtime::gosched()
            i_185 += 1
        }
    }
}, interfacet: function() {
    let mutable a_132 = ((0 as uintptr) as any)
    {
        let mutable i_186 = 0
        while i_186 < MODS {
            a_132 = assert_as<uintptr>(a_132) + 1
            runtime::gosched()
            i_186 += 1
        }
    }
} }, Modifier { name: "string", t: function() {
    let mutable s: string = ""
    let mutable f = function(mutable a_133: string) -> string {
        return a_133
    }
    {
        let mutable i_187 = 0
        while i_187 < MODS {
            s = str(i_187)
            s = f(s)
            i_187 += 1
        }
    }
}, pointert: function() {
    let mutable a_134 = function() -> &string {
        return new(string)
    }()
    {
        let mutable i_188 = 0
        while i_188 < MODS {
            *a_134 = str(i_188)
            runtime::gosched()
            i_188 += 1
        }
    }
}, arrayt: function() {
    let mutable a_135 = ([string; LENGTH])::zero()
    {
        let mutable i_189 = 0
        while i_189 < MODS {
            {
                let mutable j_36 = 0
                while j_36 < a_135.length() {
                    a_135[j_36] = str(i_189)
                    runtime::gosched()
                    j_36 += 1
                }
            }
            i_189 += 1
        }
    }
}, slicet: function() {
    let mutable a_136 = ([string])::with_length(LENGTH)
    {
        let mutable i_190 = 0
        while i_190 < MODS {
            {
                let mutable j_37 = 0
                while j_37 < a_136.length() {
                    a_136[j_37] = str(i_190)
                    runtime::gosched()
                    j_37 += 1
                }
            }
            i_190 += 1
        }
    }
}, mapt: function() {
    let mutable a_137 = ({string: string})::new()
    {
        let mutable i_191 = 0
        while i_191 < LENGTH {
            a_137[(i_191 as string)] = str(i_191)
            runtime::gosched()
            i_191 += 1
        }
    }
    {
        let mutable i_192 = 0
        while i_192 < MODS {
            for k_35 in a_137.keys() {
                a_137[k_35] = str(i_192)
            }
            runtime::gosched()
            i_192 += 1
        }
    }
}, map_pointer_keyt: function() {
    let mutable a_138 = ({&string: string})::new()
    {
        let mutable i_193 = 0
        while i_193 < LENGTH {
            a_138[new(string)] = str(i_193)
            runtime::gosched()
            i_193 += 1
        }
    }
    {
        let mutable i_194 = 0
        while i_194 < MODS {
            for k_36 in a_138.keys() {
                a_138[k_36] = str(i_194)
                runtime::gosched()
            }
            i_194 += 1
        }
    }
}, chant: function() {
    let mutable a_139 = Channel<string>::new()
    {
        let mutable i_195 = 0
        while i_195 < MODS {
            concurrently { function() {
                    a_139.send(str(i_195))
                }() }
            a_139.receive()
            runtime::gosched()
            i_195 += 1
        }
    }
}, interfacet: function() {
    let mutable a_140 = (str(0) as any)
    let mutable f_1 = function(mutable a_141: string) -> string {
        return a_141
    }
    {
        let mutable i_196 = 0
        while i_196 < MODS {
            a_140 = str(i_196)
            a_140 = f_1(assert_as<string>(a_140))
            runtime::gosched()
            i_196 += 1
        }
    }
} }, Modifier { name: "structT", t: function() {
    let mutable s_1 = new_structt()
    {
        let mutable i_197 = 0
        while i_197 < MODS {
            s_1.u8 += 1
            s_1.u16 += 1
            s_1.u32 += 1
            s_1.u64 += 1
            s_1.i8 += 1
            s_1.i16 += 1
            s_1.i32 += 1
            s_1.i64 += 1
            s_1.f32 *= 1.01
            s_1.f64 *= 1.01
            s_1.c64 = complex((s_1.c64 as Real) * 1.01, imag(s_1.c64) * 1.01)
            s_1.c128 = complex((s_1.c128 as Real) * 1.01, imag(s_1.c128) * 1.01)
            s_1.b += 1
            s_1.r += 1
            s_1.u += 1
            s_1.in += 1
            s_1.uip += 1
            s_1.s = str(i_197)
            runtime::gosched()
            i_197 += 1
        }
    }
}, pointert: function() {
    let mutable s_2 = function() -> &StructT {
        let mutable t = new_structt()
        return &t
    }()
    {
        let mutable i_198 = 0
        while i_198 < MODS {
            s_2.u8 += 1
            s_2.u16 += 1
            s_2.u32 += 1
            s_2.u64 += 1
            s_2.i8 += 1
            s_2.i16 += 1
            s_2.i32 += 1
            s_2.i64 += 1
            s_2.f32 *= 1.01
            s_2.f64 *= 1.01
            s_2.c64 = complex((s_2.c64 as Real) * 1.01, imag(s_2.c64) * 1.01)
            s_2.c128 = complex((s_2.c128 as Real) * 1.01, imag(s_2.c128) * 1.01)
            s_2.b += 1
            s_2.r += 1
            s_2.u += 1
            s_2.in += 1
            s_2.uip += 1
            s_2.s = str(i_198)
            runtime::gosched()
            i_198 += 1
        }
    }
}, arrayt: function() {
    let mutable a_142 = ([StructT; LENGTH])::zero()
    {
        let mutable i_199 = 0
        while i_199 < a_142.length() {
            a_142[i_199] = new_structt()
            i_199 += 1
        }
    }
    {
        let mutable i_200 = 0
        while i_200 < MODS {
            {
                let mutable j_38 = 0
                while j_38 < a_142.length() {
                    a_142[j_38].u8 += 1
                    a_142[j_38].u16 += 1
                    a_142[j_38].u32 += 1
                    a_142[j_38].u64 += 1
                    a_142[j_38].i8 += 1
                    a_142[j_38].i16 += 1
                    a_142[j_38].i32 += 1
                    a_142[j_38].i64 += 1
                    a_142[j_38].f32 *= 1.01
                    a_142[j_38].f64 *= 1.01
                    a_142[j_38].c64 = complex((a_142[j_38].c64 as Real) * 1.01, imag(a_142[j_38].c64) * 1.01)
                    a_142[j_38].c128 = complex((a_142[j_38].c128 as Real) * 1.01, imag(a_142[j_38].c128) * 1.01)
                    a_142[j_38].b += 1
                    a_142[j_38].r += 1
                    a_142[j_38].u += 1
                    a_142[j_38].in += 1
                    a_142[j_38].uip += 1
                    a_142[j_38].s = str(i_200)
                    runtime::gosched()
                    j_38 += 1
                }
            }
            i_200 += 1
        }
    }
}, slicet: function() {
    let mutable a_143 = ([StructT])::with_length(LENGTH)
    {
        let mutable i_201 = 0
        while i_201 < a_143.length() {
            a_143[i_201] = new_structt()
            i_201 += 1
        }
    }
    {
        let mutable i_202 = 0
        while i_202 < MODS {
            {
                let mutable j_39 = 0
                while j_39 < a_143.length() {
                    a_143[j_39].u8 += 1
                    a_143[j_39].u16 += 1
                    a_143[j_39].u32 += 1
                    a_143[j_39].u64 += 1
                    a_143[j_39].i8 += 1
                    a_143[j_39].i16 += 1
                    a_143[j_39].i32 += 1
                    a_143[j_39].i64 += 1
                    a_143[j_39].f32 *= 1.01
                    a_143[j_39].f64 *= 1.01
                    a_143[j_39].c64 = complex((a_143[j_39].c64 as Real) * 1.01, imag(a_143[j_39].c64) * 1.01)
                    a_143[j_39].c128 = complex((a_143[j_39].c128 as Real) * 1.01, imag(a_143[j_39].c128) * 1.01)
                    a_143[j_39].b += 1
                    a_143[j_39].r += 1
                    a_143[j_39].u += 1
                    a_143[j_39].in += 1
                    a_143[j_39].uip += 1
                    a_143[j_39].s = str(i_202)
                    runtime::gosched()
                    j_39 += 1
                }
            }
            i_202 += 1
        }
    }
}, mapt: function() {
    let mutable a_144 = ({StructT: StructT})::new()
    {
        let mutable i_203 = 0
        while i_203 < LENGTH {
            let mutable m_1 = new_structt()
            m_1.in = i_203
            a_144[m_1] = new_structt()
            runtime::gosched()
            i_203 += 1
        }
    }
    {
        let mutable i_204 = 0
        while i_204 < MODS {
            for j_40 in a_144.keys() {
                let mutable m_2 = a_144[j_40]
                m_2.u8 += 1
                m_2.u16 += 1
                m_2.u32 += 1
                m_2.u64 += 1
                m_2.i8 += 1
                m_2.i16 += 1
                m_2.i32 += 1
                m_2.i64 += 1
                m_2.f32 *= 1.01
                m_2.f64 *= 1.01
                m_2.c64 = complex((a_144[j_40].c64 as Real) * 1.01, imag(a_144[j_40].c64) * 1.01)
                m_2.c128 = complex((a_144[j_40].c128 as Real) * 1.01, imag(a_144[j_40].c128) * 1.01)
                m_2.b += 1
                m_2.r += 1
                m_2.u += 1
                m_2.in += 1
                m_2.uip += 1
                m_2.s = str(i_204)
                a_144[j_40] = m_2
                runtime::gosched()
            }
            runtime::gosched()
            i_204 += 1
        }
    }
}, map_pointer_keyt: function() {
    let mutable a_145 = ({&StructT: StructT})::new()
    let mutable f_2 = function() -> &StructT {
        let mutable m_3 = new_structt()
        return &m_3
    }
    {
        let mutable i_205 = 0
        while i_205 < LENGTH {
            let mutable m_4 = f_2()
            m_4.in = i_205
            a_145[m_4] = new_structt()
            runtime::gosched()
            i_205 += 1
        }
    }
    {
        let mutable i_206 = 0
        while i_206 < MODS {
            for j_41 in a_145.keys() {
                let mutable m_5 = a_145[j_41]
                m_5.u8 += 1
                m_5.u16 += 1
                m_5.u32 += 1
                m_5.u64 += 1
                m_5.i8 += 1
                m_5.i16 += 1
                m_5.i32 += 1
                m_5.i64 += 1
                m_5.f32 *= 1.01
                m_5.f64 *= 1.01
                m_5.c64 = complex((a_145[j_41].c64 as Real) * 1.01, imag(a_145[j_41].c64) * 1.01)
                m_5.c128 = complex((a_145[j_41].c128 as Real) * 1.01, imag(a_145[j_41].c128) * 1.01)
                m_5.b += 1
                m_5.r += 1
                m_5.u += 1
                m_5.in += 1
                m_5.uip += 1
                m_5.s = str(i_206)
                a_145[j_41] = m_5
                runtime::gosched()
            }
            runtime::gosched()
            i_206 += 1
        }
    }
}, chant: function() {
    let mutable a_146 = Channel<StructT>::new()
    {
        let mutable i_207 = 0
        while i_207 < MODS {
            concurrently { function() {
                    a_146.send(new_structt())
                }() }
            a_146.receive()
            runtime::gosched()
            i_207 += 1
        }
    }
}, interfacet: function() {
    let mutable a_147 = (new_structt() as any)
    {
        let mutable i_208 = 0
        while i_208 < MODS {
            a_147 = assert_as<StructT>(a_147)
            runtime::gosched()
            i_208 += 1
        }
    }
} } }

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

function new_structt() -> StructT {
    return StructT { f32: 1.01, f64: 1.01, c64: complex((1.01 as float32), (1.01 as float32)), c128: complex((1.01 as float), (1.01 as float)) }
}

function str(mutable in: integer) -> string {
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
