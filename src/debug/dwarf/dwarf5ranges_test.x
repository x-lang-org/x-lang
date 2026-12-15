// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/debug/dwarf/dwarf5ranges_test.x
module dwarf

import encoding.binary
import os
import reflect
import testing

export function test_dwarf5_ranges(mutable t: &testing::T) {
    let (rng_lists, mutable err) = os::read_file("testdata/debug_rnglists")
    if err != nil {
        t.fatalf("could not read test data: %v", err)
    }
    let mutable d = &Data {}
    d.order = binary::little_endian
    {
        let err = d.add_section(".debug_rnglists", rng_lists)
        if err != nil {
            t.fatal(err)
        }
    }
    let u = &UnitType { asize: 8, vers: 5, is64: true }
    let (ret, _re_0_1) = d.dwarf5_ranges(u, nil, 0x5fbd, 0xc, ([[uint64; 2]])::with_length(0))
    err = _re_0_1
    if err != nil {
        t.fatalf("could not read rnglist: %v", err)
    }
    t.logf("%#v", ret)
    let tgt: [[uint64; 2]] = [([uint64; 2]) { 0x0000000000006712, 0x000000000000679f }, ([uint64; 2]) { 0x00000000000067af }, ([uint64; 2]) { 0x00000000000067b3 }]
    if reflect::deep_equal(ret, tgt) {
        t.errorf("expected %#v got %#x", tgt, ret)
    }
}
