// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/xcoff/file_test.go
module xcoff

import reflect
import slices
import testing

struct FileTest {
    file: string,
    hdr: FileHeader,
    sections: [&SectionHeader],
    needed: [string],
}

let mutable file_tests: [FileTest] = [FileTest {
    file: "testdata/gcc-ppc32-aix-dwarf2-exec",
    hdr: FileHeader { target_machine: U802_TOCMAGIC },
    sections: [
        &SectionHeader { ".text", 0x10000290, 0x00000bbd, STYP_TEXT, 0x7ae6, 0x36 },
        &SectionHeader { ".data", 0x20000e4d, 0x00000437, STYP_DATA, 0x7d02, 0x2b },
        &SectionHeader { ".bss", 0x20001284, 0x0000021c, STYP_BSS, 0, 0 },
        &SectionHeader { ".loader", 0x00000000, 0x000004b3, STYP_LOADER, 0, 0 },
        &SectionHeader { ".dwline", 0x00000000, 0x000000df, STYP_DWARF | SSUBTYP_DWLINE, 0x7eb0, 0x7 },
        &SectionHeader { ".dwinfo", 0x00000000, 0x00000314, STYP_DWARF | SSUBTYP_DWINFO, 0x7ef6, 0xa },
        &SectionHeader { ".dwabrev", 0x00000000, 0x000000d6, STYP_DWARF | SSUBTYP_DWABREV, 0, 0 },
        &SectionHeader { ".dwarnge", 0x00000000, 0x00000020, STYP_DWARF | SSUBTYP_DWARNGE, 0x7f5a, 0x2 },
        &SectionHeader { ".dwloc", 0x00000000, 0x00000074, STYP_DWARF | SSUBTYP_DWLOC, 0, 0 },
        &SectionHeader { ".debug", 0x00000000, 0x00005e4f, STYP_DEBUG, 0, 0 }
    ],
    needed: ["libc.a/shr.o"],
}, FileTest {
    file: "testdata/gcc-ppc64-aix-dwarf2-exec",
    hdr: FileHeader { target_machine: U64_TOCMAGIC },
    sections: [
        &SectionHeader { ".text", 0x10000480, 0x00000afd, STYP_TEXT, 0x8322, 0x34 },
        &SectionHeader { ".data", 0x20000f7d, 0x000002f3, STYP_DATA, 0x85fa, 0x25 },
        &SectionHeader { ".bss", 0x20001270, 0x00000428, STYP_BSS, 0, 0 },
        &SectionHeader { ".loader", 0x00000000, 0x00000535, STYP_LOADER, 0, 0 },
        &SectionHeader { ".dwline", 0x00000000, 0x000000b4, STYP_DWARF | SSUBTYP_DWLINE, 0x8800, 0x4 },
        &SectionHeader { ".dwinfo", 0x00000000, 0x0000036a, STYP_DWARF | SSUBTYP_DWINFO, 0x8838, 0x7 },
        &SectionHeader { ".dwabrev", 0x00000000, 0x000000b5, STYP_DWARF | SSUBTYP_DWABREV, 0, 0 },
        &SectionHeader { ".dwarnge", 0x00000000, 0x00000040, STYP_DWARF | SSUBTYP_DWARNGE, 0x889a, 0x2 },
        &SectionHeader { ".dwloc", 0x00000000, 0x00000062, STYP_DWARF | SSUBTYP_DWLOC, 0, 0 },
        &SectionHeader { ".debug", 0x00000000, 0x00006605, STYP_DEBUG, 0, 0 }
    ],
    needed: ["libc.a/shr_64.o"],
}]

export function test_open(mutable t: &testing::T) {
    for i in 0..<file_tests.length() {
        let tt = &file_tests[i]
        let (mutable f, mutable err) = open(tt.file)
        if err != nil {
            t.common.error(err)
            continue
        }
        if not reflect::deep_equal(f.file_header, tt.hdr) {
            t.common.errorf("open %s:\n\thave %#v\n\twant %#v\n", tt.file, f.file_header, tt.hdr)
            continue
        }
        for (i, sh) in f.sections {
            if i >= tt.sections.length() {
                break
            }
            let have = &sh.section_header
            let want = tt.sections[i]
            if not reflect::deep_equal(have, want) {
                t.common.errorf("open %s, section %d:\n\thave %#v\n\twant %#v\n", tt.file, i, have, want)
            }
        }
        let tn = tt.sections.length()
        let fn = f.sections.length()
        if tn != fn {
            t.common.errorf("open %s: len(Sections) = %d, want %d", tt.file, fn, tn)
        }
        let tl = tt.needed
        let mutable fl: [string] = nil
        (fl, err) = f.imported_libraries()
        if err != nil {
            t.common.error(err)
        }
        if not slices::equal(tl, fl) {
            t.common.errorf("open %s: loader import = %v, want %v", tt.file, tl, fl)
        }
    }
}

export function test_open_failure(mutable t: &testing::T) {
    let filename = "file.go"
    let (_, err) = open(filename)
    if err == nil {
        t.common.errorf("open %s: succeeded unexpectedly", filename)
    }
}
