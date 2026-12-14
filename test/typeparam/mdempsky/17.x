// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that implicit conversions of derived types to interface type
// in range loops work correctly.

// X 0.0.1 — test/typeparam/mdempsky/17.x
module main

import fmt
import reflect

function main() {
    Test { "int", "V" }.match(range_array_any<V>())
    Test { "int", "V" }.match(range_array_iface<V>())
    Test { "V" }.match(range_chan_any<V>())
    Test { "V" }.match(range_chan_iface<V>())
    Test { "K", "V" }.match(range_map_any<K, V>())
    Test { "K", "V" }.match(range_map_iface<K, V>())
    Test { "int", "V" }.match(range_slice_any<V>())
    Test { "int", "V" }.match(range_slice_iface<V>())
}

type Test = [string]

function (t: Test).match(args: [any]...) {
    if t.length() != args.length() {
        fmt::printf("FAIL: want %v values, have %v\n", t.length(), args.length())
        return
    }
    for (i, want) in t {
        {
            let have = reflect::type_of(args[i]).name()
            if want != have {
                fmt::printf("FAIL: %v: want type %v, have %v\n", i, want, have)
            }
        }
    }
}

interface Iface {
    function m() -> integer
}

export type K = integer

export type V = integer

export function (K).m() -> integer {
    return 0
}

export function (V).m() -> integer {
    return 0
}

export function range_array_any<V>() -> (any, any) {
    let mutable k: any = nil
    let mutable v: any = nil
    for (_range_k, _range_v) in ([V; 1]) { zero<V>() } {
        k = _range_k
        v = _range_v
    }
    return (k, v)
}

export function range_array_iface<V: Iface>() -> (any, Iface) {
    let mutable k: any = nil
    let mutable v: Iface = nil
    for (_range_k, _range_v) in ([V; 1]) { zero<V>() } {
        k = _range_k
        v = _range_v
    }
    return (k, v)
}

export function range_chan_any<V>() -> any {
    let mutable v: any = nil
    for _range_k in chan_of(zero<V>()) {
        v = _range_k
    }
    return v
}

export function range_chan_iface<V: Iface>() -> Iface {
    let mutable v: Iface = nil
    for _range_k in chan_of(zero<V>()) {
        v = _range_k
    }
    return v
}

export function range_map_any<K: Comparable, V>() -> (any, any) {
    let mutable k: any = nil
    let mutable v: any = nil
    for (_range_k, _range_v) in { zero<K>(): zero<V>() } {
        k = _range_k
        v = _range_v
    }
    return (k, v)
}

export function range_map_iface<K: interface { Iface; Comparable }, V: Iface>() -> (Iface, Iface) {
    let mutable k: Iface = nil
    let mutable v: Iface = nil
    for (_range_k, _range_v) in { zero<K>(): zero<V>() } {
        k = _range_k
        v = _range_v
    }
    return (k, v)
}

export function range_slice_any<V>() -> (any, any) {
    let mutable k: any = nil
    let mutable v: any = nil
    for (_range_k, _range_v) in [zero<V>()] {
        k = _range_k
        v = _range_v
    }
    return (k, v)
}

export function range_slice_iface<V: Iface>() -> (any, Iface) {
    let mutable k: any = nil
    let mutable v: Iface = nil
    for (_range_k, _range_v) in [zero<V>()] {
        k = _range_k
        v = _range_v
    }
    return (k, v)
}

function chan_of<T>(elems: [T]...) -> Channel<T> {
    let c = Channel<T>::new(elems.length())
    for elem in elems {
        c.send(elem)
    }
    c.close()
    return c
}

function zero<T>() -> T {
    return T::zero()
}
