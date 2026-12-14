// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/stress/maps.x
module main

import math.rand
import runtime
import sync

function map_types() -> [MapType] {
    return [IntMapType {}]
}

export interface MapType {
    function new_map() -> Map
}

export interface Map {
    function add_item()
    function del_item()
    function len() -> integer
    function get_item()
    function range_all()
}

function stress_map_type(mt: MapType, done: () -> unit) {
    defer done()
    let m = mt.new_map()
    while m.len() < 10000 {
        println("map at ", m.len())
        if m.len() % 100 == 0 {
            runtime::gosched()
        }
        m.add_item()
        m.add_item()
        m.del_item()
        let mutable wg = sync::WaitGroup {}
        const NUM_GETS = 10
        wg.add(NUM_GETS)
        {
            let mutable i = 0
            while i < NUM_GETS {
                concurrently { function(i: integer) {
                    if i & 1 == 0 {
                        m.get_item()
                    } else {
                        m.range_all()
                    }
                    wg.done()
                }(i) }
                i += 1
            }
        }
        wg.wait()
    }
    while m.len() > 0 {
        m.del_item()
    }
}

struct IntMapType {}

export function (IntMapType).new_map() -> Map {
    return IntMap::new()
}

let deadcafe = "\xDE\xAD\xCA\xFE" as [byte]

type IntMap = {integer: [byte]}

export function (mutable m: IntMap).add_item() {
    let s0 = m.length()
    while m.length() == s0 {
        let key = rand::intn(s0 + 1)
        m[key] = ([byte])::with_length(rand::intn(64 << 10))
    }
}

export function (m: IntMap).del_item() {
    for k in m.keys() {
        m.remove(k)
        return
    }
}

export function (m: IntMap).get_item() {
    let key = rand::intn(m.length())
    {
        let (s, ok) = m[key]
        if ok {
            s.copy_from(deadcafe)
        }
    }
}

export function (m: IntMap).len() -> integer {
    return m.length()
}

export function (m: IntMap).range_all() {
    for _ in m.keys() {
    }
    for _ in m.keys() {
    }
}

function stress_maps() {
    loop {
        let mutable wg = sync::WaitGroup {}
        for mt in map_types() {
            wg.add(1)
            concurrently { stress_map_type(mt, wg.done) }
        }
        wg.wait()
    }
}
