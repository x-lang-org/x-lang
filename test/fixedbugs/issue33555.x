// run
//x:build !nacl && !js && !wasip1 && !gccgo
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that the linker permits long call sequences.

// X 0.0.1 — test/fixedbugs/issue33555.x
module main

import bytes
import fmt
import io.ioutil
import os
import os.exec
import path.filepath
import strconv

const START = "\npackage main\n\nfunc main() {\n\tprintln(f0() + 1)\n}\n"

const FN = "\n//go:noinline\nfunc f%d() int {\n\treturn f%d() + 1\n}"

const FNLAST = "\n//go:noinline\nfunc f%d() int {\n\treturn 0\n}\n"

const COUNT = 400

function main() {
    {
        let err = test()
        if err != nil {
            fmt::fprintln(os::stderr, err)
            os::exit(1)
        }
    }
}

function test() -> Error {
    let mutable buf = bytes::Buffer {}
    buf.write_string(START)
    {
        let mutable i = 0
        while i < COUNT {
            fmt::fprintf(&buf, FN, i, i + 1)
            i += 1
        }
    }
    fmt::fprintf(&buf, FNLAST, COUNT)
    let (dir, mutable err) = ioutil::temp_dir("", "issue33555")
    if err != nil {
        return err
    }
    defer os::remove_all(dir)
    let fn = filepath::join(dir, "x.go")
    {
        let err = ioutil::write_file(fn, buf.bytes(), 0o644)
        if err != nil {
            return err
        }
    }
    let mutable out: [byte] = nil
    (out, err) = exec::command("go", "run", fn).combined_output()
    if err != nil {
        return err
    }
    let want = strconv::itoa(COUNT + 1)
    {
        let got = bytes::trim_space(out) as string
        if got != want {
            return fmt::errorf("got %q want %q", got, want)
        }
    }
    return nil
}
