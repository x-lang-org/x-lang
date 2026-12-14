// skip
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This is built by issue10607.go with a -B option.
// Verify that we have one build-id note with the expected value.

// X 0.0.1 — test/fixedbugs/issue10607a.x
module main

import bytes
import debug.elf
import fmt
import os

function main() {
    let (f, err) = elf::open("/proc/self/exe")
    if err != nil {
        if os::is_not_exist(err) {
            return
        }
        fmt::fprintln(os::stderr, "opening /proc/self/exe:", err)
        os::exit(1)
    }
    let mutable c = 0
    let mutable fail = false
    for (i, s) in f.sections {
        if s.section_header.type != elf::SHT_NOTE {
            continue
        }
        let (mutable d, err) = s.data()
        if err != nil {
            fmt::fprintf(os::stderr, "reading data of note section %d: %v\n", i, err)
            continue
        }
        while d.length() > 0 {
            let namesz = f.file_header.byte_order.uint32(d)
            let descsz = f.file_header.byte_order.uint32(d[4..])
            let typ = f.file_header.byte_order.uint32(d[8..])
            let an = (namesz + 3) & ~(3 as uint32)
            let ad = (descsz + 3) & ~(3 as uint32)
            if (12 + an + ad) as integer > d.length() {
                fmt::fprintf(os::stderr, "note section %d too short for header (%d < 12 + align(%d,4) + align(%d,4))\n", i, d.length(), namesz, descsz)
                break
            }
            if typ == 3 and namesz == 4 and bytes::equal(d[12..<16], "GNU\000" as [byte]) {
                let id = d[12 + an..<12 + an + descsz] as string
                if id == "\x12\x34\x56\x78" {
                    c += 1
                } else {
                    fmt::fprintf(os::stderr, "wrong build ID data: %q\n", id)
                    fail = true
                }
            }
            d = d[12 + an + ad..]
        }
    }
    if c == 0 {
        fmt::fprintln(os::stderr, "no build-id note")
        fail = true
    } else if c > 1 {
        fmt::fprintln(os::stderr, c, "build-id notes")
        fail = true
    }
    if fail {
        os::exit(1)
    }
}
