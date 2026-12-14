// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/orderedmapsimp.dir/main.x
module main

import "./a"
import bytes
import fmt

export function test_map() {
    let m = a::new<[byte], integer>(bytes::compare)
    {
        let (_, found) = m.find("a" as [byte])
        if found {
            panic(fmt::sprintf("unexpectedly found %q in empty map", "a" as [byte]))
        }
    }
    for c in ['a', 'c', 'b'] {
        if not m.insert(c as string as [byte], c) {
            panic(fmt::sprintf("key %q unexpectedly already present", c as string as [byte]))
        }
    }
    if m.insert("c" as [byte], 'x') {
        panic(fmt::sprintf("key %q unexpectedly not present", "c" as [byte]))
    }
    {
        let (v, found) = m.find("a" as [byte])
        if not found {
            panic(fmt::sprintf("did not find %q", "a" as [byte]))
        } else if v != 'a' {
            panic(fmt::sprintf("key %q returned wrong value %c, expected %c", "a" as [byte], v, 'a'))
        }
    }
    {
        let (v, found) = m.find("c" as [byte])
        if not found {
            panic(fmt::sprintf("did not find %q", "c" as [byte]))
        } else if v != 'x' {
            panic(fmt::sprintf("key %q returned wrong value %c, expected %c", "c" as [byte], v, 'x'))
        }
    }
    {
        let (_, found) = m.find("d" as [byte])
        if found {
            panic(fmt::sprintf("unexpectedly found %q", "d" as [byte]))
        }
    }
    let gather = function(it: &a::Iterator<[byte], integer>) -> [integer] {
        let mutable r: [integer] = nil
        loop {
            let (_, v, ok) = it.next()
            if not ok {
                return r
            }
            r = r.appending(v)
        }
    }
    let got = gather(m.iterate())
    let want = ['a', 'b', 'x']
    if not a::slice_equal(got, want) {
        panic(fmt::sprintf("Iterate returned %v, want %v", got, want))
    }
}

function main() {
    test_map()
}
