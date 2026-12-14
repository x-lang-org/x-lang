// run
//x:build !nacl && !js && !wasip1 && !gccgo
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// ensure that panic(x) where x is a numeric type displays a readable number

// X 0.0.1 — test/fixedbugs/issue19658.x
module main

import bytes
import fmt
import io.ioutil
import log
import os
import os.exec
import path.filepath

const FN = "\npackage main\n\nimport  \"errors\"\ntype S struct {\n\n}\nfunc (s S) String() string {\n\treturn \"s-stringer\"\n}\nfunc main() {\n \t_ = errors.New\n  panic(%s(%s))\n}\n"

function main() {
    let (temp_dir, mutable err) = ioutil::temp_dir("", "")
    if err != nil {
        log::fatal(err)
    }
    defer os::remove_all(temp_dir)
    let tmp_file = filepath::join(temp_dir, "tmp.go")
    for tc in [
        struct { export type: string, export input: string, export expect: string } { type: "", input: "nil", expect: "panic: runtime error: panic called with nil argument" },
        struct { export type: string, export input: string, export expect: string } { type: "errors.New", input: "\"test\"", expect: "panic: test" },
        struct { export type: string, export input: string, export expect: string } { type: "S", input: "S{}", expect: "panic: s-stringer" },
        struct { export type: string, export input: string, export expect: string } { type: "byte", input: "8", expect: "panic: 8" },
        struct { export type: string, export input: string, export expect: string } { type: "rune", input: "8", expect: "panic: 8" },
        struct { export type: string, export input: string, export expect: string } { type: "int", input: "8", expect: "panic: 8" },
        struct { export type: string, export input: string, export expect: string } { type: "int8", input: "8", expect: "panic: 8" },
        struct { export type: string, export input: string, export expect: string } { type: "int16", input: "8", expect: "panic: 8" },
        struct { export type: string, export input: string, export expect: string } { type: "int32", input: "8", expect: "panic: 8" },
        struct { export type: string, export input: string, export expect: string } { type: "int64", input: "8", expect: "panic: 8" },
        struct { export type: string, export input: string, export expect: string } { type: "uint", input: "8", expect: "panic: 8" },
        struct { export type: string, export input: string, export expect: string } { type: "uint8", input: "8", expect: "panic: 8" },
        struct { export type: string, export input: string, export expect: string } { type: "uint16", input: "8", expect: "panic: 8" },
        struct { export type: string, export input: string, export expect: string } { type: "uint32", input: "8", expect: "panic: 8" },
        struct { export type: string, export input: string, export expect: string } { type: "uint64", input: "8", expect: "panic: 8" },
        struct { export type: string, export input: string, export expect: string } { type: "uintptr", input: "8", expect: "panic: 8" },
        struct { export type: string, export input: string, export expect: string } { type: "bool", input: "true", expect: "panic: true" },
        struct { export type: string, export input: string, export expect: string } { type: "complex64", input: "8 + 16i", expect: "panic: (8+16i)" },
        struct { export type: string, export input: string, export expect: string } { type: "complex128", input: "8+16i", expect: "panic: (8+16i)" },
        struct { export type: string, export input: string, export expect: string } { type: "string", input: "\"test\"", expect: "panic: test" }
    ] {
        let mutable b = bytes::Buffer {}
        fmt::fprintf(&b, FN, tc.type, tc.input)
        err = ioutil::write_file(tmp_file, b.bytes(), 0o644)
        if err != nil {
            log::fatal(err)
        }
        let mutable cmd = exec::command("go", "run", tmp_file)
        let mutable buf = bytes::Buffer {}
        cmd.stdout = &buf
        cmd.stderr = &buf
        cmd.env = os::environ()
        cmd.run()
        let mutable out = buf.bytes()
        let panic_idx = bytes::index(out, "panic: " as [byte])
        if panic_idx == -1 {
            log::fatalf("expected a panic in output for %s, got: %s", tc.type, out)
        }
        let eol_idx = bytes::index_byte(out[panic_idx..], '\n') + panic_idx
        if panic_idx == -1 {
            log::fatalf("expected a newline in output for %s after the panic, got: %s", tc.type, out)
        }
        out = out[0..<eol_idx]
        if out as string != tc.expect {
            log::fatalf("expected '%s' for panic(%s(%s)), got %s", tc.expect, tc.type, tc.input, out)
        }
    }
}
