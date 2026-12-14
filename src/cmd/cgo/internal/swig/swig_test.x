// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/swig/swig_test.go
module swig

import cmd.internal.quoted
import internal.testenv
import os
import os.exec
import path.filepath
import regexp
import strconv
import strings
import sync
import testing

export function test_stdio(t: &testing::T) {
    testenv::must_have_cgo(t)
    must_have_swig(t)
    run(t, "testdata/stdio", false)
}

export function test_call(mutable t: &testing::T) {
    testenv::must_have_cgo(t)
    must_have_swig(t)
    must_have_cxx(t)
    run(t, "testdata/callback", false, "Call")
    t.run("lto", function(t: &testing::T) {
        run(t, "testdata/callback", true, "Call")
    })
}

export function test_callback(mutable t: &testing::T) {
    testenv::must_have_cgo(t)
    must_have_swig(t)
    must_have_cxx(t)
    run(t, "testdata/callback", false, "Callback")
    t.run("lto", function(t: &testing::T) {
        run(t, "testdata/callback", true, "Callback")
    })
}

function run(mutable t: &testing::T, dir: string, lto: boolean, args: [string]...) {
    testenv::must_have_go_run(t)
    let run_args = ["run", "."].extend(args)
    let mutable cmd = exec::command(testenv::go_tool_path(t), run_args...)
    cmd.dir = dir
    if lto {
        let mutable extra_ld_flags = ""
        if strings::contains(testenv::builder(), "clang") {
            extra_ld_flags += " -fuse-ld=lld"
        }
        const CFLAGS = "-flto -Wno-lto-type-mismatch -Wno-unknown-warning-option"
        cmd.env = cmd.environ().appending_all(["CGO_CFLAGS=" + CFLAGS, "CGO_CXXFLAGS=" + CFLAGS, "CGO_LDFLAGS=" + CFLAGS + extra_ld_flags])
    }
    let (out, err) = cmd.combined_output()
    if out as string != "OK\n" {
        t.common.errorf("%s", out as string)
    }
    if err != nil {
        t.common.errorf("%s", err)
    }
}

function must_have_cxx(mutable t: &testing::T) {
    let (cxx, mutable err) = exec::command(testenv::go_tool_path(t), "env", "CXX").combined_output()
    if err != nil {
        t.common.fatalf("go env CXX failed: %s", err)
    }
    let mutable args: [string] = nil
    (args, err) = quoted::split(cxx as string)
    if err != nil {
        t.common.skipf("could not parse 'go env CXX' output %q: %s", cxx as string, err)
    }
    if args.length() == 0 {
        t.common.skip("no C++ compiler")
    }
    testenv::must_have_exec_path(t, args[0])
}

let mutable swig_once = sync::Once {}

let mutable have_swig: boolean = false

function must_have_swig(mutable t: &testing::T) {
    swig_once.do(function() {
        must_have_swig_once(t)
        have_swig = true
    })
    if not have_swig {
        t.common.skip("swig not found")
    }
}

function must_have_swig_once(mutable t: &testing::T) {
    let (swig, mutable err) = exec::look_path("swig")
    if err != nil {
        t.common.skipf("swig not in PATH: %s", err)
    }
    let mutable output: [byte] = nil
    (output, err) = exec::command(swig, "-go", "-swiglib").output()
    if err != nil {
        t.common.skip("swig is missing Go support")
    }
    let swig_dir = strings::trim_space(output as string)
    (_, err) = os::stat(filepath::join(swig_dir, "go"))
    if err != nil {
        t.common.skip("swig is missing Go support")
    }
    let mutable out: [byte] = nil
    (out, err) = exec::command(swig, "-version").combined_output()
    if err != nil {
        t.common.skipf("failed to get swig version:%s\n%s", err, out as string)
    }
    let mutable re = regexp::must_compile("[vV]ersion +(\\d+)([.]\\d+)?([.]\\d+)?")
    let matches = re.find_submatch(out)
    if matches == nil {
        t.common.logf("failed to find swig version, continuing")
        return
    }
    let mutable parse_error: Error = nil
    let atoi = function(s: string) -> integer {
        let (x, err) = strconv::atoi(s)
        if err != nil and parse_error == nil {
            parse_error = err
        }
        return x
    }
    let mutable major: integer = 0
    let mutable minor: integer = 0
    let mutable patch: integer = 0
    major = atoi(matches[1] as string)
    if matches[2].length() > 0 {
        minor = atoi(matches[2][1..] as string)
    }
    if matches[3].length() > 0 {
        patch = atoi(matches[3][1..] as string)
    }
    if parse_error != nil {
        t.common.logf("error parsing swig version %q, continuing anyway: %s", matches[0] as string, parse_error)
        return
    }
    t.common.logf("found swig version %d.%d.%d", major, minor, patch)
    if major < 3 or (major == 3 and minor == 0 and patch < 6) {
        t.common.skip("test requires swig 3.0.6 or later")
    }
}
