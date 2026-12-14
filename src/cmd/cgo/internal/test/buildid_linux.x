// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/test/buildid_linux.go
module cgotest

import bytes
import debug.elf
import os
import testing

function test_build_id(mutable t: &testing::T) {
    let (mutable f, err) = elf::open("/proc/self/exe")
    if err != nil {
        if os::is_not_exist(err) {
            t.common.skip("no /proc/self/exe")
        }
        t.common.fatal("opening /proc/self/exe: ", err)
    }
    defer f.close()
    let mutable c = 0
    label 'sections:
    for (i, s) in f.sections {
        if s.section_header.type != elf::SHT_NOTE {
            continue
        }
        let (mutable d, err) = s.data()
        if err != nil {
            t.common.logf("reading data of note section %d: %v", i, err)
            continue
        }
        while d.length() > 0 {
            if d.length() < 12 {
                t.common.logf("note section %d too short (%d < 12)", i, d.length())
                continue 'sections
            }
            let namesz = f.file_header.byte_order.uint32(d)
            let descsz = f.file_header.byte_order.uint32(d[4..])
            let typ = f.file_header.byte_order.uint32(d[8..])
            let an = (namesz + 3) & ~(3 as uint32)
            let ad = (descsz + 3) & ~(3 as uint32)
            if (12 + an + ad) as integer > d.length() {
                t.common.logf("note section %d too short for header (%d < 12 + align(%d,4) + align(%d,4))", i, d.length(), namesz, descsz)
                continue 'sections
            }
            if typ == 3 and namesz == 4 and bytes::equal(d[12..<16], "GNU\000" as [byte]) {
                c += 1
            }
            d = d[12 + an + ad..]
        }
    }
    if c > 1 {
        t.common.errorf("found %d build ID notes", c)
    }
}
