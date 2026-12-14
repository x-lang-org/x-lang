// run
//x:build !js && !wasip1
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue54542.x
module main

import bytes
import fmt
import os
import os.exec
import path.filepath

const A_SRC = "package a\n\nfunc A() { println(\"a\") }\n"

const MAIN_SRC = "package main\n\nimport \"a\"\n\nfunc main() { a.A() }\n"

let srcs = { "a.go": A_SRC, "main.go": MAIN_SRC }

function main() {
    let (dir, mutable err) = os::mkdir_temp("", "issue54542")
    if err != nil {
        panic(err)
    }
    defer os::remove_all(dir)
    for (fn, src) in srcs {
        {
            let err = os::write_file(filepath::join(dir, fn), src as [byte], 0o644)
            if err != nil {
                panic(err)
            }
        }
    }
    {
        let (_, err) = run_in_dir(dir, "tool", "compile", "-p=lie", "a.go")
        if err != nil {
            panic(err)
        }
    }
    let mutable out: [byte] = nil
    (out, err) = run_in_dir(dir, "tool", "compile", "-I=.", "-p=main", "main.go")
    if err == nil {
        panic("compiling succeed unexpectedly")
    }
    if bytes::contains(out, "internal compiler error:" as [byte]) {
        panic(fmt::sprintf("unexpected ICE:\n%s", out as string))
    }
}

function run_in_dir(dir: string, args: [string]...) -> ([byte], Error) {
    let mutable cmd = exec::command("go", args...)
    cmd.dir = dir
    return cmd.combined_output()
}
