// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/objfile_test.go
module obj

import bytes
import internal.testenv
import os
import path.filepath
import testing
import unsafe
import cmd.internal.goobj
import cmd.internal.sys

let mutable dummy_arch = LinkArch { arch: sys::arch_amd64 }

export function test_content_hash64(mutable t: &testing::T) {
    let mutable s1 = &LSym { p: "A" as [byte] }
    let mutable s2 = &LSym { p: "A\x00\x00\x00" as [byte] }
    s1.attribute.set(ATTR_CONTENT_ADDRESSABLE, true)
    s2.attribute.set(ATTR_CONTENT_ADDRESSABLE, true)
    let h1 = content_hash64(s1)
    let h2 = content_hash64(s2)
    if h1 != h2 {
        t.common.errorf("contentHash64(s1)=%x, contentHash64(s2)=%x, expect equal", h1, h2)
    }
    let mutable ctxt = linknew(&dummy_arch)
    let s3 = ctxt.int64_sym('A' as int64)
    let h3 = content_hash64(s3)
    if h1 != h3 {
        t.common.errorf("contentHash64(s1)=%x, contentHash64(s3)=%x, expect equal", h1, h3)
    }
}

export function test_content_hash(mutable t: &testing::T) {
    let mutable syms: [&LSym] = [
        &LSym { p: "TestSymbol" as [byte] }, &LSym { p: "TestSymbol" as [byte] },
        &LSym { p: "TestSymbol2" as [byte] }, &LSym { p: "" as [byte] }, &LSym { p: "" as [byte] },
        &LSym { p: "" as [byte] }, &LSym { p: "" as [byte] }
    ]
    for s in syms {
        s.attribute.set(ATTR_CONTENT_ADDRESSABLE, true)
        s.pkg_idx = goobj::PKG_IDX_HASHED
    }
    syms[3].r = [Reloc { sym: syms[0] }]
    syms[4].r = [Reloc { sym: syms[0] }]
    syms[5].r = [Reloc { sym: syms[1] }]
    syms[6].r = [Reloc { sym: syms[2] }]
    let mutable h = ([goobj::HashType])::with_length(syms.length())
    let mutable w = &Writer {}
    for i in 0..<h.length() {
        h[i] = w.content_hash(syms[i])
    }
    let tests: [struct { a: integer, b: integer, equal: boolean }] = [
        struct { a: integer, b: integer, equal: boolean } { a: 0, b: 1, equal: true },
        struct { a: integer, b: integer, equal: boolean } { a: 0, b: 2, equal: false },
        struct { a: integer, b: integer, equal: boolean } { a: 3, b: 4, equal: true },
        struct { a: integer, b: integer, equal: boolean } { a: 3, b: 5, equal: true },
        struct { a: integer, b: integer, equal: boolean } { a: 3, b: 6, equal: false }
    ]
    for test in tests {
        if (h[test.a] == h[test.b]) != test.equal {
            let mutable eq = "equal"
            if not test.equal {
                eq = "not equal"
            }
            t.common.errorf("h%d=%x, h%d=%x, expect %s", test.a, h[test.a], test.b, h[test.b], eq)
        }
    }
}

export function test_symbol_too_large(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if unsafe::sizeof(0 as uintptr) < 8 {
        t.common.skip("skip on 32-bit architectures")
    }
    let tmpdir = t.common.temp_dir()
    let src = filepath::join(tmpdir, "p.go")
    let mutable err = os::write_file(src, "package p; var x [1<<32]byte" as [byte], 0o666)
    if err != nil {
        t.common.fatalf("failed to write source file: %v\n", err)
    }
    let obj = filepath::join(tmpdir, "p.o")
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "tool", "compile", "-p=p", "-o", obj, src)
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if err == nil {
        t.common.fatalf("did not fail\noutput: %s", out)
    }
    const WANT = "symbol too large"
    if not bytes::contains(out, WANT as [byte]) {
        t.common.errorf("unexpected error message: want: %q, got: %s", WANT, out)
    }
}

export function test_no_ref_name(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let tmpdir = t.common.temp_dir()
    let src = filepath::join(tmpdir, "x.go")
    let mutable err = os::write_file(src, "package main; import \"fmt\"; func main() { fmt.Println(123) }\n" as [byte], 0o666)
    if err != nil {
        t.common.fatalf("failed to write source file: %v\n", err)
    }
    let exe = filepath::join(tmpdir, "x.exe")
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "build", "-gcflags=fmt=-d=norefname", "-o", exe, src)
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("build failed: %v, output:\n%s", err, out)
    }
}
