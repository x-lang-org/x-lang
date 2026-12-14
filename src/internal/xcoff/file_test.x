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
    sections: [&SectionHeader {
        name: ".text",
        virtual_address: 0x10000290,
        size: 0x00000bbd,
        type: STYP_TEXT,
        relptr: 0x7ae6,
        nreloc: 0x36,
    }, &SectionHeader {
        name: ".data",
        virtual_address: 0x20000e4d,
        size: 0x00000437,
        type: STYP_DATA,
        relptr: 0x7d02,
        nreloc: 0x2b,
    }, &SectionHeader { name: ".bss", virtual_address: 0x20001284, size: 0x0000021c, type: STYP_BSS, relptr: 0, nreloc: 0 }, &SectionHeader {
        name: ".loader",
        virtual_address: 0x00000000,
        size: 0x000004b3,
        type: STYP_LOADER,
        relptr: 0,
        nreloc: 0,
    }, &SectionHeader {
        name: ".dwline",
        virtual_address: 0x00000000,
        size: 0x000000df,
        type: STYP_DWARF | SSUBTYP_DWLINE,
        relptr: 0x7eb0,
        nreloc: 0x7,
    }, &SectionHeader {
        name: ".dwinfo",
        virtual_address: 0x00000000,
        size: 0x00000314,
        type: STYP_DWARF | SSUBTYP_DWINFO,
        relptr: 0x7ef6,
        nreloc: 0xa,
    }, &SectionHeader {
        name: ".dwabrev",
        virtual_address: 0x00000000,
        size: 0x000000d6,
        type: STYP_DWARF | SSUBTYP_DWABREV,
        relptr: 0,
        nreloc: 0,
    }, &SectionHeader {
        name: ".dwarnge",
        virtual_address: 0x00000000,
        size: 0x00000020,
        type: STYP_DWARF | SSUBTYP_DWARNGE,
        relptr: 0x7f5a,
        nreloc: 0x2,
    }, &SectionHeader {
        name: ".dwloc",
        virtual_address: 0x00000000,
        size: 0x00000074,
        type: STYP_DWARF | SSUBTYP_DWLOC,
        relptr: 0,
        nreloc: 0,
    }, &SectionHeader { name: ".debug", virtual_address: 0x00000000, size: 0x00005e4f, type: STYP_DEBUG, relptr: 0, nreloc: 0 }],
    needed: ["libc.a/shr.o"],
}, FileTest {
    file: "testdata/gcc-ppc64-aix-dwarf2-exec",
    hdr: FileHeader { target_machine: U64_TOCMAGIC },
    sections: [&SectionHeader {
        name: ".text",
        virtual_address: 0x10000480,
        size: 0x00000afd,
        type: STYP_TEXT,
        relptr: 0x8322,
        nreloc: 0x34,
    }, &SectionHeader {
        name: ".data",
        virtual_address: 0x20000f7d,
        size: 0x000002f3,
        type: STYP_DATA,
        relptr: 0x85fa,
        nreloc: 0x25,
    }, &SectionHeader { name: ".bss", virtual_address: 0x20001270, size: 0x00000428, type: STYP_BSS, relptr: 0, nreloc: 0 }, &SectionHeader {
        name: ".loader",
        virtual_address: 0x00000000,
        size: 0x00000535,
        type: STYP_LOADER,
        relptr: 0,
        nreloc: 0,
    }, &SectionHeader {
        name: ".dwline",
        virtual_address: 0x00000000,
        size: 0x000000b4,
        type: STYP_DWARF | SSUBTYP_DWLINE,
        relptr: 0x8800,
        nreloc: 0x4,
    }, &SectionHeader {
        name: ".dwinfo",
        virtual_address: 0x00000000,
        size: 0x0000036a,
        type: STYP_DWARF | SSUBTYP_DWINFO,
        relptr: 0x8838,
        nreloc: 0x7,
    }, &SectionHeader {
        name: ".dwabrev",
        virtual_address: 0x00000000,
        size: 0x000000b5,
        type: STYP_DWARF | SSUBTYP_DWABREV,
        relptr: 0,
        nreloc: 0,
    }, &SectionHeader {
        name: ".dwarnge",
        virtual_address: 0x00000000,
        size: 0x00000040,
        type: STYP_DWARF | SSUBTYP_DWARNGE,
        relptr: 0x889a,
        nreloc: 0x2,
    }, &SectionHeader {
        name: ".dwloc",
        virtual_address: 0x00000000,
        size: 0x00000062,
        type: STYP_DWARF | SSUBTYP_DWLOC,
        relptr: 0,
        nreloc: 0,
    }, &SectionHeader { name: ".debug", virtual_address: 0x00000000, size: 0x00006605, type: STYP_DEBUG, relptr: 0, nreloc: 0 }],
    needed: ["libc.a/shr_64.o"],
}]

export function test_open(mutable t: &testing::T) {
    for i in 0..<file_tests.length() {
        let tt = &file_tests[i]
        let (mutable f, mutable err) = open(tt.file)
        if err != nil {
            t.error(err)
            continue
        }
        if not reflect::deep_equal(f.file_header, tt.hdr) {
            t.errorf("open %s:\n\thave %#v\n\twant %#v\n", tt.file, f.file_header, tt.hdr)
            continue
        }
        for (i, sh) in f.sections {
            if i >= tt.sections.length() {
                break
            }
            let have = &sh.section_header
            let want = tt.sections[i]
            if not reflect::deep_equal(have, want) {
                t.errorf("open %s, section %d:\n\thave %#v\n\twant %#v\n", tt.file, i, have, want)
            }
        }
        let tn = tt.sections.length()
        let fn = f.sections.length()
        if tn != fn {
            t.errorf("open %s: len(Sections) = %d, want %d", tt.file, fn, tn)
        }
        let tl = tt.needed
        let mutable fl: [string] = nil
        (fl, err) = f.imported_libraries()
        if err != nil {
            t.error(err)
        }
        if not slices::equal(tl, fl) {
            t.errorf("open %s: loader import = %v, want %v", tt.file, tl, fl)
        }
    }
}

export function test_open_failure(mutable t: &testing::T) {
    let filename = "file.go"
    let (_, err) = open(filename)
    if err == nil {
        t.errorf("open %s: succeeded unexpectedly", filename)
    }
}
