// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/debug/plan9obj/file_test.go
module plan9obj

import reflect
import testing

struct FileTest {
    file: string,
    hdr: FileHeader,
    sections: [&SectionHeader],
}

let mutable file_tests: [FileTest] = [FileTest { file: "testdata/386-plan9-exec", hdr: FileHeader { magic: MAGIC386, bss: 0x324, entry: 0x14, ptr_size: 4, load_address: 0x1000, hdr_size: 32 }, sections: [
    &SectionHeader { "text", 0x4c5f, 0x20 }, &SectionHeader { "data", 0x94c, 0x4c7f },
    &SectionHeader { "syms", 0x2c2b, 0x55cb }, &SectionHeader { "spsz", 0x0, 0x81f6 },
    &SectionHeader { "pcsz", 0xf7a, 0x81f6 }
] }, FileTest { file: "testdata/amd64-plan9-exec", hdr: FileHeader { magic: MAGIC_AMD64, bss: 0x618, entry: 0x13, ptr_size: 8, load_address: 0x200000, hdr_size: 40 }, sections: [
    &SectionHeader { "text", 0x4213, 0x28 }, &SectionHeader { "data", 0xa80, 0x423b },
    &SectionHeader { "syms", 0x2c8c, 0x4cbb }, &SectionHeader { "spsz", 0x0, 0x7947 },
    &SectionHeader { "pcsz", 0xca0, 0x7947 }
] }]

export function test_open(mutable t: &testing::T) {
    for i in 0..<file_tests.length() {
        let tt = &file_tests[i]
        let (f, err) = open(tt.file)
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
    }
}

export function test_open_failure(mutable t: &testing::T) {
    let filename = "file.go"
    let (_, err) = open(filename)
    if err == nil {
        t.common.errorf("open %s: succeeded unexpectedly", filename)
    }
}
