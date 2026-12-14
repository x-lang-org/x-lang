// run
//x:build !nacl && !js && gc && !wasip1
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test the compiler -linkobj flag.

// X 0.0.1 — test/linkobj.x
module main

import fmt
import io.ioutil
import log
import os
import os.exec
import strings

let mutable pwd: string

let mutable tmpdir: string

function main() {
    let (dir, mutable err) = ioutil::temp_dir("", "go-test-linkobj-")
    if err != nil {
        log::fatal(err)
    }
    (pwd, err) = os::getwd()
    if err != nil {
        log::fatal(err)
    }
    {
        let err = os::chdir(dir)
        if err != nil {
            os::remove_all(dir)
            log::fatal(err)
        }
    }
    tmpdir = dir
    write_file("p1.go", "\n\t\tpackage p1\n\n\t\tfunc F() {\n\t\t\tprintln(\"hello from p1\")\n\t\t}\n\t")
    write_file("p2.go", "\n\t\tpackage p2\n\n\t\timport \"./p1\"\n\n\t\tfunc F() {\n\t\t\tp1.F()\n\t\t\tprintln(\"hello from p2\")\n\t\t}\n\n\t\tfunc main() {}\n\t")
    write_file("p3.go", "\n\t\tpackage main\n\n\t\timport \"./p2\"\n\n\t\tfunc main() {\n\t\t\tp2.F()\n\t\t\tprintln(\"hello from main\")\n\t\t}\n\t")
    let mutable stdlibimportcfg: [byte] = nil
    (stdlibimportcfg, err) = os::read_file(os::getenv("STDLIB_IMPORTCFG"))
    if err != nil {
        fatalf("listing stdlib export files: %v", err)
    }
    {
        let mutable round = 0
        while round < 2 {
            let pkg = "-pack=" + fmt::sprint(round)
            let mutable o = "o"
            if round == 1 {
                o = "a"
            }
            let importcfg = (stdlibimportcfg as string) + "\npackagefile p1=p1." + o + "\npackagefile p2=p2." + o
            os::write_file("importcfg", importcfg as [byte], 0o644)
            run("go", "tool", "compile", "-p=p1", pkg, "-D", ".", "-importcfg=importcfg", "-l", "-o", "p1." + o, "-linkobj", "p1.lo", "p1.go")
            run("go", "tool", "compile", "-p=p2", pkg, "-D", ".", "-importcfg=importcfg", "-l", "-o", "p2." + o, "-linkobj", "p2.lo", "p2.go")
            run("go", "tool", "compile", "-p=main", pkg, "-D", ".", "-importcfg=importcfg", "-l", "-o", "p3." + o, "-linkobj", "p3.lo", "p3.go")
            cp("p1." + o, "p1.oo")
            cp("p2." + o, "p2.oo")
            cp("p3." + o, "p3.oo")
            cp("p1.lo", "p1." + o)
            cp("p2.lo", "p2." + o)
            cp("p3.lo", "p3." + o)
            let mutable out = run_fail("go", "tool", "link", "p2." + o)
            if not strings::contains(out, "not package main") {
                fatalf("link p2.o failed but not for package main:\n%s", out)
            }
            run("go", "tool", "link", "-importcfg=importcfg", "-o", "a.out.exe", "p3." + o)
            out = run("./a.out.exe")
            if not strings::contains(out, "hello from p1\nhello from p2\nhello from main\n") {
                fatalf("running main, incorrect output:\n%s", out)
            }
            os::remove("p1.o")
            os::remove("a.out.exe")
            round += 1
        }
    }
    cleanup()
}

function run(args: [string]...) -> string {
    let (out, err) = exec::command(args[0], args[1..]...).combined_output()
    if err != nil {
        fatalf("run %v: %s\n%s", args, err, out)
    }
    return out as string
}

function run_fail(args: [string]...) -> string {
    let (out, err) = exec::command(args[0], args[1..]...).combined_output()
    if err == nil {
        fatalf("runFail %v: unexpected success!\n%s", args, err, out)
    }
    return out as string
}

function cp(src: string, dst: string) {
    let (data, mutable err) = ioutil::read_file(src)
    if err != nil {
        fatalf("%v", err)
    }
    err = ioutil::write_file(dst, data, 0o666)
    if err != nil {
        fatalf("%v", err)
    }
}

function write_file(name: string, data: string) {
    let err = ioutil::write_file(name, data as [byte], 0o666)
    if err != nil {
        fatalf("%v", err)
    }
}

function cleanup() {
    const DEBUG = false
    if DEBUG {
        println("TMPDIR:", tmpdir)
        return
    }
    os::chdir(pwd)
    os::remove_all(tmpdir)
}

function fatalf(format: string, args: [any]...) {
    cleanup()
    log::fatalf(format, args...)
}
