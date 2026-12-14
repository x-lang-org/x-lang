// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/logopt/logopt_test.go
module logopt

import internal.testenv
import os
import path.filepath
import runtime
import strings
import testing

const SRC_CODE = "package x\ntype pair struct {a,b int}\nfunc bar(y *pair) *int {\n\treturn &y.b\n}\nvar a []int\nfunc foo(w, z *pair) *int {\n\tif *bar(w) > 0 {\n\t\treturn bar(z)\n\t}\n\tif a[1] > 0 {\n\t\ta = a[:2]\n\t}\n\treturn &a[0]\n}\n\n// address taking prevents closure inlining\nfunc n() int {\n\tfoo := func() int { return 1 }\n\tbar := &foo\n\tx := (*bar)() + foo()\n\treturn x\n}\n"

function want(mutable t: &testing::T, out: string, desired: string) {
    let s = strings::replace_all(desired, os::PATH_SEPARATOR as string, "/")
    if not strings::contains(out, s) {
        t.common.errorf("did not see phrase %s in \n%s", s, out)
    }
}

function want_n(mutable t: &testing::T, out: string, desired: string, n: integer) {
    if strings::count(out, desired) != n {
        t.common.errorf("expected exactly %d occurrences of %s in \n%s", n, desired, out)
    }
}

export function test_path_stuff(mutable t: &testing::T) {
    let sep = filepath::SEPARATOR as string
    {
        let (path, whine) = parse_log_path("file:///c:foo")
        if path != "c:foo" or whine != "" {
            t.common.errorf("path='%s', whine='%s'", path, whine)
        }
    }
    {
        let (path, whine) = parse_log_path("file:///foo")
        if path != sep + "foo" or whine != "" {
            t.common.errorf("path='%s', whine='%s'", path, whine)
        }
    }
    {
        let (path, whine) = parse_log_path("foo")
        if path != "" or whine == "" {
            t.common.errorf("path='%s', whine='%s'", path, whine)
        }
    }
    if sep == "\\" {
        {
            let (path, whine) = parse_log_path("C:/foo")
            if path != "C:\\foo" or whine != "" {
                t.common.errorf("path='%s', whine='%s'", path, whine)
            }
        }
        {
            let (path, whine) = parse_log_path("c:foo")
            if path != "" or whine == "" {
                t.common.errorf("path='%s', whine='%s'", path, whine)
            }
        }
        {
            let (path, whine) = parse_log_path("/foo")
            if path != "" or whine == "" {
                t.common.errorf("path='%s', whine='%s'", path, whine)
            }
        }
    } else {
        {
            let (path, whine) = parse_log_path("/foo")
            if path != sep + "foo" or whine != "" {
                t.common.errorf("path='%s', whine='%s'", path, whine)
            }
        }
    }
}

export function test_log_opt(mutable t: &testing::T) {
    t.parallel()
    testenv::must_have_go_build(t)
    let dir = fix_slash(t.common.temp_dir())
    let src = filepath::join(dir, "file.go")
    {
        let err = os::write_file(src, SRC_CODE as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let outfile = filepath::join(dir, "file.o")
    t.run("JSON_fails", function(mutable t: &testing::T) {
        let (mutable out, mutable err) = test_log_opt_inner(t, "-json=foo", src, outfile)
        if err == nil {
            t.common.error("-json=foo succeeded unexpectedly")
        }
        want(t, out, "option should be")
        want(t, out, "number")
        (out, err) = test_log_opt_inner(t, "-json=9,foo", src, outfile)
        if err == nil {
            t.common.error("-json=0,foo succeeded unexpectedly")
        }
        want(t, out, "version must be")
    })
    let normalize = function(out: [byte], d: string, t: string) -> string {
        let mutable s = out as string
        s = strings::replace_all(s, d, t)
        s = strings::replace_all(s, os::PATH_SEPARATOR as string, "/")
        return s
    }
    t.run("Copy", function(mutable t: &testing::T) {
        const COPY_CODE = "package x\nfunc s128a1(x *[128]int8) [128]int8 {\n\treturn *x\n}\nfunc s127a1(x *[127]int8) [127]int8 {\n\treturn *x\n}\nfunc s16a8(x *[16]int64) [16]int64 {\n\treturn *x\n}\nfunc s15a8(x *[15]int64) [15]int64 {\n\treturn *x\n}\n"
        let copy = filepath::join(dir, "copy.go")
        {
            let err = os::write_file(copy, COPY_CODE as [byte], 0o644)
            if err != nil {
                t.common.fatal(err)
            }
        }
        let outcopy = filepath::join(dir, "copy.o")
        let mutable arches = [runtime::GOARCH]
        let mutable goos0 = runtime::GOOS
        if runtime::GOARCH == "amd64" {
            arches = ["arm", "arm64", "386", "amd64", "mips", "mips64", "loong64", "ppc64le", "riscv64", "s390x", "wasm"]
            goos0 = "linux"
        }
        for arch in arches {
            t.run(arch, function(mutable t: &testing::T) {
                let mutable goos = goos0
                if arch == "wasm" {
                    goos = "js"
                }
                let (_, mutable err) = test_copy(t, dir, arch, goos, copy, outcopy)
                if err != nil {
                    t.common.error("-json=0,file://log/opt should have succeeded")
                }
                let mutable logged: [byte] = nil
                (logged, err) = os::read_file(filepath::join(dir, "log", "opt", "x", "copy.json"))
                if err != nil {
                    t.common.error("-json=0,file://log/opt missing expected log file")
                }
                let slogged = normalize(logged, uri_ify(dir) as string, uri_ify("tmpdir") as string)
                t.common.logf("%s", slogged)
                want(t, slogged, "{\"range\":{\"start\":{\"line\":3,\"character\":2},\"end\":{\"line\":3,\"character\":2}},\"severity\":3,\"code\":\"copy\",\"source\":\"go compiler\",\"message\":\"128 bytes\"}")
                want(t, slogged, "{\"range\":{\"start\":{\"line\":9,\"character\":2},\"end\":{\"line\":9,\"character\":2}},\"severity\":3,\"code\":\"copy\",\"source\":\"go compiler\",\"message\":\"128 bytes\"}")
                want_n(t, slogged, "\"code\":\"copy\"", 2)
            })
        }
    })
    if runtime::GOARCH != "amd64" {
        return
    }
    t.run("Success", function(mutable t: &testing::T) {
        let (_, mutable err) = test_log_opt_dir(t, dir, "-json=0,file://log/opt", src, outfile)
        if err != nil {
            t.common.error("-json=0,file://log/opt should have succeeded")
        }
        let mutable logged: [byte] = nil
        (logged, err) = os::read_file(filepath::join(dir, "log", "opt", "x", "file.json"))
        if err != nil {
            t.common.error("-json=0,file://log/opt missing expected log file")
        }
        let slogged = normalize(logged, uri_ify(dir) as string, uri_ify("tmpdir") as string)
        t.common.logf("%s", slogged)
        want(t, slogged, "{\"range\":{\"start\":{\"line\":9,\"character\":13},\"end\":{\"line\":9,\"character\":13}},\"severity\":3,\"code\":\"nilcheck\",\"source\":\"go compiler\",\"message\":\"\"," + "\"relatedInformation\":[{\"location\":{\"uri\":\"file://tmpdir/file.go\",\"range\":{\"start\":{\"line\":4,\"character\":11},\"end\":{\"line\":4,\"character\":11}}},\"message\":\"inlineLoc\"}]}")
        want(t, slogged, "{\"range\":{\"start\":{\"line\":11,\"character\":6},\"end\":{\"line\":11,\"character\":6}},\"severity\":3,\"code\":\"isInBounds\",\"source\":\"go compiler\",\"message\":\"\"}")
        want(t, slogged, "{\"range\":{\"start\":{\"line\":7,\"character\":6},\"end\":{\"line\":7,\"character\":6}},\"severity\":3,\"code\":\"canInlineFunction\",\"source\":\"go compiler\",\"message\":\"cost: 35\"}")
        want(t, slogged, "{\"range\":{\"start\":{\"line\":7,\"character\":13},\"end\":{\"line\":7,\"character\":13}},\"severity\":3,\"code\":\"leak\",\"source\":\"go compiler\",\"message\":\"parameter z leaks to ~r0 with derefs=0\"," + "\"relatedInformation\":[" + "{\"location\":{\"uri\":\"file://tmpdir/file.go\",\"range\":{\"start\":{\"line\":9,\"character\":13},\"end\":{\"line\":9,\"character\":13}}},\"message\":\"escflow:    flow: y ← z:\"}," + "{\"location\":{\"uri\":\"file://tmpdir/file.go\",\"range\":{\"start\":{\"line\":9,\"character\":13},\"end\":{\"line\":9,\"character\":13}}},\"message\":\"escflow:      from y := z (assign-pair)\"}," + "{\"location\":{\"uri\":\"file://tmpdir/file.go\",\"range\":{\"start\":{\"line\":9,\"character\":13},\"end\":{\"line\":9,\"character\":13}}},\"message\":\"escflow:    flow: ~r0 ← y:\"}," + "{\"location\":{\"uri\":\"file://tmpdir/file.go\",\"range\":{\"start\":{\"line\":4,\"character\":11},\"end\":{\"line\":4,\"character\":11}}},\"message\":\"inlineLoc\"}," + "{\"location\":{\"uri\":\"file://tmpdir/file.go\",\"range\":{\"start\":{\"line\":9,\"character\":13},\"end\":{\"line\":9,\"character\":13}}},\"message\":\"escflow:      from y.b (dot of pointer)\"}," + "{\"location\":{\"uri\":\"file://tmpdir/file.go\",\"range\":{\"start\":{\"line\":4,\"character\":11},\"end\":{\"line\":4,\"character\":11}}},\"message\":\"inlineLoc\"}," + "{\"location\":{\"uri\":\"file://tmpdir/file.go\",\"range\":{\"start\":{\"line\":9,\"character\":13},\"end\":{\"line\":9,\"character\":13}}},\"message\":\"escflow:      from \\u0026y.b (address-of)\"}," + "{\"location\":{\"uri\":\"file://tmpdir/file.go\",\"range\":{\"start\":{\"line\":4,\"character\":9},\"end\":{\"line\":4,\"character\":9}}},\"message\":\"inlineLoc\"}," + "{\"location\":{\"uri\":\"file://tmpdir/file.go\",\"range\":{\"start\":{\"line\":9,\"character\":13},\"end\":{\"line\":9,\"character\":13}}},\"message\":\"escflow:      from ~r0 = \\u0026y.b (assign-pair)\"}," + "{\"location\":{\"uri\":\"file://tmpdir/file.go\",\"range\":{\"start\":{\"line\":9,\"character\":3},\"end\":{\"line\":9,\"character\":3}}},\"message\":\"escflow:    flow: ~r0 ← ~r0:\"}," + "{\"location\":{\"uri\":\"file://tmpdir/file.go\",\"range\":{\"start\":{\"line\":9,\"character\":3},\"end\":{\"line\":9,\"character\":3}}},\"message\":\"escflow:      from return ~r0 (return)\"}]}")
    })
}

function test_log_opt_inner(mutable t: &testing::T, flag: string, src: string, outfile: string) -> (string, Error) {
    let run = [testenv::go_tool_path(t), "tool", "compile", "-p=p", flag, "-o", outfile, src]
    t.common.log(run)
    let mutable cmd = testenv::command(t, run[0], run[1..]...)
    let (out, err) = cmd.combined_output()
    t.common.logf("%s", out)
    return (out as string, err)
}

function test_log_opt_dir(mutable t: &testing::T, dir: string, flag: string, src: string, outfile: string) -> (string, Error) {
    let run = [testenv::go_tool_path(t), "tool", "compile", "-p=x", flag, "-o", outfile, src]
    t.common.log(run)
    let mutable cmd = testenv::command(t, run[0], run[1..]...)
    cmd.dir = dir
    let (out, err) = cmd.combined_output()
    t.common.logf("%s", out)
    return (out as string, err)
}

function test_copy(mutable t: &testing::T, dir: string, goarch: string, goos: string, src: string, outfile: string) -> (string, Error) {
    let run = [testenv::go_tool_path(t), "tool", "compile", "-p=x", "-json=0,file://log/opt", "-o", outfile, src]
    t.common.log(run)
    let mutable cmd = testenv::command(t, run[0], run[1..]...)
    cmd.dir = dir
    cmd.env = os::environ().appending_all(["GOARCH=" + goarch, "GOOS=" + goos])
    let (out, err) = cmd.combined_output()
    t.common.logf("%s", out)
    return (out as string, err)
}
