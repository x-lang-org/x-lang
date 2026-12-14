// run
//x:build !nacl && !js && !wasip1 && gc
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that compiling with optimization turned on produces faster code.

// X 0.0.1 — test/fixedbugs/bug369.x
module main

import fmt
import io.ioutil
import os
import os.exec
import path.filepath

function main() {
    let mutable err = os::chdir(filepath::join(".", "fixedbugs", "bug369.dir"))
    check(err)
    let mutable tmp_dir: string = ""
    (tmp_dir, err) = ioutil::temp_dir("", "bug369")
    check(err)
    defer os::remove_all(tmp_dir)
    let tmp = function(name: string) -> string {
        return filepath::join(tmp_dir, name)
    }
    check(os::mkdir(tmp("test"), 0o777))
    let mutable stdlibimportcfg: [byte] = nil
    (stdlibimportcfg, err) = os::read_file(os::getenv("STDLIB_IMPORTCFG"))
    check(err)
    let importcfg = (stdlibimportcfg as string) + "\npackagefile test/slow=" + tmp("test/slow.o") + "\npackagefile test/fast=" + tmp("test/fast.o")
    os::write_file(tmp("importcfg"), importcfg as [byte], 0o644)
    run("go", "tool", "compile", "-importcfg=" + tmp("importcfg"), "-p=test/slow", "-N", "-o", tmp("test/slow.o"), "pkg.go")
    run("go", "tool", "compile", "-importcfg=" + tmp("importcfg"), "-p=test/fast", "-o", tmp("test/fast.o"), "pkg.go")
    run("go", "tool", "compile", "-importcfg=" + tmp("importcfg"), "-p=main", "-D", "test", "-o", tmp("main.o"), "main.go")
    run("go", "tool", "link", "-importcfg=" + tmp("importcfg"), "-o", tmp("a.exe"), tmp("main.o"))
    run(tmp("a.exe"))
}

function run(name: string, args: [string]...) {
    let mutable cmd = exec::command(name, args...)
    let (out, err) = cmd.combined_output()
    if err != nil {
        fmt::println(out as string)
        fmt::println(err)
        os::exit(1)
    }
}

function check(err: Error) {
    if err != nil {
        fmt::println(err)
        os::exit(1)
    }
}
