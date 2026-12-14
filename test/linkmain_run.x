// run
//x:build !nacl && !js && !wasip1
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Run the sinit test.

// X 0.0.1 — test/linkmain_run.x
module main

import fmt
import io.ioutil
import os
import os.exec
import path.filepath
import strings

let mutable tmp_dir: string

function cleanup() {
    os::remove_all(tmp_dir)
}

function run(cmdline: [string]...) {
    let args = strings::fields(strings::join(cmdline, " "))
    let mutable cmd = exec::command(args[0], args[1..]...)
    let (out, err) = cmd.combined_output()
    if err != nil {
        fmt::printf("$ %s\n", cmdline)
        fmt::println(out as string)
        fmt::println(err)
        cleanup()
        os::exit(1)
    }
}

function run_fail(cmdline: [string]...) {
    let args = strings::fields(strings::join(cmdline, " "))
    let mutable cmd = exec::command(args[0], args[1..]...)
    let (out, err) = cmd.combined_output()
    if err == nil {
        fmt::printf("$ %s\n", cmdline)
        fmt::println(out as string)
        fmt::println("SHOULD HAVE FAILED!")
        cleanup()
        os::exit(1)
    }
}

function main() {
    let mutable err: Error = nil
    (tmp_dir, err) = ioutil::temp_dir("", "")
    if err != nil {
        fmt::println(err)
        os::exit(1)
    }
    let tmp = function(name: string) -> string {
        return filepath::join(tmp_dir, name)
    }
    let mutable importcfg: [byte] = nil
    (importcfg, err) = exec::command("go", "list", "-export", "-f", "{{if .Export}}packagefile {{.ImportPath}}={{.Export}}{{end}}", "std").output()
    if err != nil {
        fmt::println(err)
        os::exit(1)
    }
    os::write_file(tmp("importcfg"), importcfg, 0o644)
    run("go tool compile -p=main -importcfg", tmp("importcfg"), "-o", tmp("linkmain.o"), "helloworld.go")
    run("go tool compile -p=main -importcfg", tmp("importcfg"), " -pack -o", tmp("linkmain.a"), "helloworld.go")
    run("go tool link -importcfg", tmp("importcfg"), "-o", tmp("linkmain.exe"), tmp("linkmain.o"))
    run("go tool link -importcfg", tmp("importcfg"), "-o", tmp("linkmain.exe"), tmp("linkmain.a"))
    run("go tool compile -importcfg", tmp("importcfg"), "-p=notmain -o", tmp("linkmain1.o"), "linkmain.go")
    run("go tool compile -importcfg", tmp("importcfg"), "-p=notmain -pack -o", tmp("linkmain1.a"), "linkmain.go")
    run_fail("go tool link -importcfg", tmp("importcfg"), "-o", tmp("linkmain.exe"), tmp("linkmain1.o"))
    run_fail("go tool link -importcfg", tmp("importcfg"), "-o", tmp("linkmain.exe"), tmp("linkmain1.a"))
    cleanup()
}
