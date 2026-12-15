// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import testshared.globallib

//x:noinline
function test_loop() {
    for (i, s) in globallib::data {
        if s != (i as int64) {
            panic("testLoop: mismatch")
        }
    }
}

//x:noinline
function ptr_data() -> &[int64; (1 << 20) + 10] {
    return &globallib::data
}

//x:noinline
function test_medium_offset() {
    for (i, s) in globallib::data[(1 << 16) - 2..] {
        if s != (((i as int64) + (1 << 16)) - 2) {
            panic("testMediumOffset: index mismatch")
        }
    }
    let mutable x = globallib::data[(1 << 16) - 1]
    if x != ((1 << 16) - 1) {
        panic("testMediumOffset: direct mismatch")
    }
    let mutable y = &globallib::data[(1 << 16) - 3]
    if y != &ptr_data()[(1 << 16) - 3] {
        panic("testMediumOffset: address mismatch")
    }
}

//x:noinline
function test_large_offset() {
    for (i, s) in globallib::data[1 << 20..] {
        if s != ((i as int64) + (1 << 20)) {
            panic("testLargeOffset: index mismatch")
        }
    }
    let mutable x = globallib::data[(1 << 20) + 1]
    if x != ((1 << 20) + 1) {
        panic("testLargeOffset: direct mismatch")
    }
    let mutable y = &globallib::data[(1 << 20) + 2]
    if y != &ptr_data()[(1 << 20) + 2] {
        panic("testLargeOffset: address mismatch")
    }
}

function main() {
    test_loop()
    test_medium_offset()
    test_large_offset()
}
