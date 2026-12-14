// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/testerrors/errors_test.go
module errorstest

import bytes
import fmt
import internal.testenv
import os
import os.exec
import path.filepath
import regexp
import strconv
import strings
import testing

function path(file: string) -> string {
    return filepath::join("testdata", file)
}

function check(mutable t: &testing::T, file: string) {
    t.run(file, function(mutable t: &testing::T) {
        testenv::must_have_go_build(t)
        testenv::must_have_cgo(t)
        t.parallel()
        let (contents, err) = os::read_file(path(file))
        if err != nil {
            t.common.fatal(err)
        }
        let mutable errors: [&regexp::Regexp] = nil
        for (i, line) in bytes::split(contents, "\n" as [byte]) {
            if bytes::has_suffix(line, "ERROR HERE" as [byte]) {
                let re = regexp::must_compile(regexp::quote_meta(fmt::sprintf("%s:%d:", file, i + 1)))
                errors = errors.appending(re)
                continue
            }
            {
                let (_, frag, ok) = bytes::cut(line, "ERROR HERE: " as [byte])
                if ok {
                    let (re, err) = regexp::compile(fmt::sprintf(":%d:.*%s", i + 1, frag))
                    if err != nil {
                        t.common.errorf("Invalid regexp after `ERROR HERE: `: %#q", frag)
                        continue
                    }
                    errors = errors.appending(re)
                }
            }
            {
                let (_, frag, ok) = bytes::cut(line, "ERROR MESSAGE: " as [byte])
                if ok {
                    let (re, err) = regexp::compile(frag as string)
                    if err != nil {
                        t.common.errorf("Invalid regexp after `ERROR MESSAGE: `: %#q", frag)
                        continue
                    }
                    errors = errors.appending(re)
                }
            }
        }
        if errors.length() == 0 {
            t.common.fatalf("cannot find ERROR HERE")
        }
        expect(t, errors, file)
    })
}

function expect(mutable t: &testing::T, errors: [&regexp::Regexp], files: [string]...) {
    let (dir, mutable err) = os::mkdir_temp("", filepath::base(t.common.name()))
    if err != nil {
        t.common.fatal(err)
    }
    defer os::remove_all(dir)
    let dst = filepath::join(dir, strings::trim_suffix(files[0], ".go"))
    let mutable args = ["build", "-gcflags=-e", "-o=" + dst]
    for file in files {
        args = args.appending(path(file))
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), args...)
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if err == nil {
        t.common.errorf("expected cgo to fail but it succeeded")
    }
    let lines = bytes::split(out, "\n" as [byte])
    for re in errors {
        let mutable found = false
        for line in lines {
            if re.match(line) {
                t.common.logf("found match for %#q: %q", re, line)
                found = true
                break
            }
        }
        if not found {
            t.common.errorf("expected error output to contain %#q", re)
        }
    }
    if t.common.failed() {
        t.common.logf("actual output:\n%s", out)
    }
}

function sizeof_long_double(mutable t: &testing::T) -> integer {
    testenv::must_have_go_run(t)
    testenv::must_have_cgo(t)
    let mutable cmd = exec::command(testenv::go_tool_path(t), "run", path("long_double_size.go"))
    let (out, mutable err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("%#q: %v:\n%s", cmd, err, out)
    }
    let mutable i: integer = 0
    (i, err) = strconv::atoi(strings::trim_space(out as string))
    if err != nil {
        t.common.fatalf("long_double_size.go printed invalid size: %s", out)
    }
    return i
}

export function test_reports_type_errors(t: &testing::T) {
    for file in [
        "err1.go", "err2.go", "err5.go", "issue11097a.go", "issue11097b.go", "issue18452.go",
        "issue18889.go", "issue28721.go", "issue33061.go", "issue50710.go", "issue67517.go",
        "issue67707.go", "issue69176.go"
    ] {
        check(t, file)
    }
    if sizeof_long_double(t) > 8 {
        for file in ["err4.go", "issue28069.go"] {
            check(t, file)
        }
    }
}

export function test_tolerates_optimization_flag(mutable t: &testing::T) {
    for cflags in ["", "-O"] {
        t.run(cflags, function(mutable t: &testing::T) {
            testenv::must_have_go_build(t)
            testenv::must_have_cgo(t)
            t.parallel()
            let mutable cmd = exec::command(testenv::go_tool_path(t), "build", path("issue14669.go"))
            cmd.env = os::environ().appending("CGO_CFLAGS=" + cflags)
            let (out, err) = cmd.combined_output()
            if err != nil {
                t.common.errorf("%#q: %v:\n%s", cmd, err, out)
            }
        })
    }
}

export function test_malloc_crashes_on_nil(mutable t: &testing::T) {
    testenv::must_have_cgo(t)
    testenv::must_have_go_run(t)
    t.parallel()
    let mutable cmd = exec::command(testenv::go_tool_path(t), "run", path("malloc.go"))
    let (out, err) = cmd.combined_output()
    if err == nil {
        t.common.logf("%#q:\n%s", cmd, out)
        t.common.fatalf("succeeded unexpectedly")
    }
}

export function test_not_matched_c_function(t: &testing::T) {
    let file = "notmatchedcfunction.go"
    check(t, file)
}

export function test_incompatible_declarations(mutable t: &testing::T) {
    testenv::must_have_cgo(t)
    testenv::must_have_go_run(t)
    t.parallel()
    expect(t, [regexp::must_compile("inconsistent definitions for C[.]f"), regexp::must_compile("inconsistent definitions for C[.]g")], "issue67699a.go", "issue67699b.go")
}
