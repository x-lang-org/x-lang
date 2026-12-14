// run
//x:build !nacl && !js && !wasip1 && gc
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Run the linkx test.

// X 0.0.1 — test/linkx_run.x
module main

import bytes
import fmt
import os
import os.exec
import strings

function main() {
    test("=")
}

function test(sep: string) {
    let mutable cmd = exec::command("go", "run", "-ldflags=-X main.tbd" + sep + "hello -X main.overwrite" + sep + "trumped -X main.nosuchsymbol" + sep + "neverseen", "linkx.go")
    let mutable out = bytes::Buffer {}
    let mutable errbuf = bytes::Buffer {}
    cmd.stdout = &out
    cmd.stderr = &errbuf
    let mutable err = cmd.run()
    if err != nil {
        fmt::println(errbuf.string())
        fmt::println(out.string())
        fmt::println(err)
        os::exit(1)
    }
    let want = "hello\nhello\nhello\ntrumped\ntrumped\ntrumped\n"
    let got = out.string()
    if got != want {
        fmt::printf("got %q want %q\n", got, want)
        os::exit(1)
    }
    cmd = exec::command("go", "run", "-ldflags=-X main.tbd", "linkx.go")
    (_, err) = cmd.combined_output()
    if err == nil {
        fmt::println("-X linker flag should not accept keys without values")
        os::exit(1)
    }
    cmd = exec::command("go", "run", "-ldflags=-X main.b=false -X main.x=42", "linkx.go")
    let mutable outx: [byte] = nil
    (outx, err) = cmd.combined_output()
    if err == nil {
        fmt::println("-X linker flag should not overwrite non-strings")
        os::exit(1)
    }
    let outstr = outx as string
    if not strings::contains(outstr, "main.b") {
        fmt::printf("-X linker flag did not diagnose overwrite of main.b:\n%s\n", outstr)
        os::exit(1)
    }
    if not strings::contains(outstr, "main.x") {
        fmt::printf("-X linker flag did not diagnose overwrite of main.x:\n%s\n", outstr)
        os::exit(1)
    }
}
