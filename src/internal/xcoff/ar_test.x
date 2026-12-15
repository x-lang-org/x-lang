// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/internal/xcoff/ar_test.x
module xcoff

import reflect
import testing

struct ArchiveTest {
    file: string,
    hdr: ArchiveHeader,
    members: [&MemberHeader],
    members_file_header: [FileHeader],
}

let mutable arch_test: [ArchiveTest] = [ArchiveTest {
    file: "testdata/bigar-ppc64",
    hdr: ArchiveHeader { magic: AIAMAGBIG },
    members: [&MemberHeader { name: "printbye.o", size: 836 }, &MemberHeader { name: "printhello.o", size: 860 }],
    members_file_header: [FileHeader { target_machine: U64_TOCMAGIC }, FileHeader { target_machine: U64_TOCMAGIC }],
}, ArchiveTest {
    file: "testdata/bigar-empty",
    hdr: ArchiveHeader { magic: AIAMAGBIG },
    members: ([&MemberHeader])::with_length(0),
    members_file_header: ([FileHeader])::with_length(0),
}]

export function test_open_archive(mutable t: &testing::T) {
    for i in 0..<arch_test.length() {
        let tt = &arch_test[i]
        let (mutable arch, err) = open_archive(tt.file)
        if err != nil {
            t.error(err)
            continue
        }
        if not reflect::deep_equal(arch.archive_header, tt.hdr) {
            t.errorf("open archive %s:\n\thave %#v\n\twant %#v\n", tt.file, arch.archive_header, tt.hdr)
            continue
        }
        for (i, mem) in arch.members {
            if i >= tt.members.length() {
                break
            }
            let have = &mem.member_header
            let want = tt.members[i]
            if not reflect::deep_equal(have, want) {
                t.errorf("open %s, member %d:\n\thave %#v\n\twant %#v\n", tt.file, i, have, want)
            }
            let (f, err) = arch.get_file(mem.member_header.name)
            if err != nil {
                t.error(err)
                continue
            }
            if not reflect::deep_equal(f.file_header, tt.members_file_header[i]) {
                t.errorf("open %s, member file header %d:\n\thave %#v\n\twant %#v\n", tt.file, i, f.file_header, tt.members_file_header[i])
            }
        }
        let tn = tt.members.length()
        let an = arch.members.length()
        if tn != an {
            t.errorf("open %s: len(Members) = %d, want %d", tt.file, an, tn)
        }
    }
}
