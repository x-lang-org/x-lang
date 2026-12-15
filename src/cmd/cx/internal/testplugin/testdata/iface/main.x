// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import log
import plugin
import testplugin.iface_i

function main() {
    let (mutable a, mutable err) = plugin::open("iface_a.so")
    if err != nil {
        log::fatalf("plugin.Open(\"iface_a.so\"): %v", err)
    }
    let (mutable b, _tmp) = plugin::open("iface_b.so")
    err = _tmp
    if err != nil {
        log::fatalf("plugin.Open(\"iface_b.so\"): %v", err)
    }
    let (mutable af, _tmp_1) = a.lookup("F")
    err = _tmp_1
    if err != nil {
        log::fatalf("a.Lookup(\"F\") failed: %v", err)
    }
    let (mutable bf, _tmp_2) = b.lookup("F")
    err = _tmp_2
    if err != nil {
        log::fatalf("b.Lookup(\"F\") failed: %v", err)
    }
    if assert_as<() -> any>(af)() != assert_as<() -> any>(bf)() {
        panic("empty interfaces not equal")
    }
    let (mutable ag, _tmp_3) = a.lookup("G")
    err = _tmp_3
    if err != nil {
        log::fatalf("a.Lookup(\"G\") failed: %v", err)
    }
    let (mutable bg, _tmp_4) = b.lookup("G")
    err = _tmp_4
    if err != nil {
        log::fatalf("b.Lookup(\"G\") failed: %v", err)
    }
    if assert_as<() -> iface_i::I>(ag)() != assert_as<() -> iface_i::I>(bg)() {
        panic("nonempty interfaces not equal")
    }
}
