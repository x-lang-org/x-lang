// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/testso/so_test.go
module so_test

import cmd.cgo.internal.cgotest
import internal.testenv
import log
import os
import os.exec
import path.filepath
import runtime
import strings
import testing

export function test_so(t: &testing::T) {
    test_so_inner(t, "so")
}

export function test_so_var(t: &testing::T) {
    test_so_inner(t, "sovar")
}

function test_so_inner(mutable t: &testing::T, dir: string) {
    if runtime::GOOS == "ios" {
        t.common.skip("iOS disallows dynamic loading of user libraries")
    }
    testenv::must_have_go_build(t)
    testenv::must_have_exec(t)
    testenv::must_have_cgo(t)
    let (gopath, mutable err) = os::mkdir_temp("", "cgosotest")
    if err != nil {
        log::fatal(err)
    }
    defer os::remove_all(gopath)
    let mod_root = filepath::join(gopath, "src", "cgosotest")
    {
        let err = cgotest::overlay_dir(mod_root, filepath::join("testdata", dir))
        if err != nil {
            log::panic(err)
        }
    }
    {
        let err = os::write_file(filepath::join(mod_root, "go.mod"), "module cgosotest\n" as [byte], 0o666)
        if err != nil {
            log::panic(err)
        }
    }
    let mutable cmd = exec::command("go", "env", "CC", "GOGCCFLAGS")
    cmd.dir = mod_root
    cmd.stderr = &strings::Builder {}
    cmd.env = os::environ().appending("GOPATH=" + gopath)
    let mutable out: [byte] = nil
    (out, err) = cmd.output()
    if err != nil {
        t.common.fatalf("%#q: %v\n%s", cmd, err, cmd.stderr)
    }
    let lines = strings::split(out as string, "\n")
    if lines.length() != 3 or lines[2] != "" {
        t.common.fatalf("Unexpected output from %q:\n%s", cmd, lines)
    }
    let cc = lines[0]
    if cc == "" {
        t.common.fatal("CC environment variable (go env CC) cannot be empty")
    }
    let gogccflags = strings::split(lines[1], " ")
    let mutable ext = "so"
    let mutable args = gogccflags.appending("-shared")
    when runtime::GOOS is {
        "darwin" | "ios" => {
            ext = "dylib"
            args = args.appending_all(["-undefined", "suppress", "-flat_namespace"])
        }
        "windows" => {
            ext = "dll"
            args = args.appending("-DEXPORT_DLL")
            args = args.appending("-Wl,-out-implib,libcgosotest.a")
        }
        "aix" => {
            ext = "so.1"
        }
    }
    let sofname = "libcgosotest." + ext
    args = args.appending_all(["-o", sofname, "cgoso_c.c"])
    cmd = exec::command(cc, args...)
    cmd.dir = mod_root
    cmd.env = os::environ().appending("GOPATH=" + gopath)
    (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("%#q: %s\n%s", cmd, err, out)
    }
    t.common.logf("%#q:\n%s", cmd, out)
    if runtime::GOOS == "aix" {
        cmd = exec::command("ar", "-X64", "-q", "libcgosotest.a", "libcgosotest.so.1")
        cmd.dir = mod_root
        (out, err) = cmd.combined_output()
        if err != nil {
            t.common.fatalf("%#q: %s\n%s", cmd, err, out)
        }
    }
    cmd = exec::command(testenv::go_tool_path(t), "build", "-o", "main.exe", "main.go")
    cmd.dir = mod_root
    cmd.env = os::environ().appending("GOPATH=" + gopath)
    (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("%#q: %s\n%s", cmd, err, out)
    }
    t.common.logf("%#q:\n%s", cmd, out)
    cmd = exec::command("./main.exe")
    cmd.dir = mod_root
    cmd.env = os::environ().appending("GOPATH=" + gopath)
    if runtime::GOOS != "windows" {
        let mutable s = "LD_LIBRARY_PATH"
        if runtime::GOOS == "darwin" or runtime::GOOS == "ios" {
            s = "DYLD_LIBRARY_PATH"
        }
        cmd.env = os::environ().appending(s + "=.")
        if runtime::GOOS == "freebsd" and runtime::GOARCH == "386" {
            cmd.env = cmd.env.appending("LD_32_LIBRARY_PATH=.")
        }
    }
    (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("%#q: %s\n%s", cmd, err, out)
    }
    t.common.logf("%#q:\n%s", cmd, out)
}
