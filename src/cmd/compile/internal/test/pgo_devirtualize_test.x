// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/pgo_devirtualize_test.go
module test

import bufio
import fmt
import internal.testenv
import os
import path.filepath
import regexp
import testing

struct Devirtualization {
    pos: string,
    callee: string,
}

const PROF_FILE_NAME = "devirt.pprof"

const PRE_PROF_FILE_NAME = "devirt.pprof.node_map"

// test_pgo_devirtualize_inner tests that specific PGO devirtualize rewrites are performed.
function test_pgo_devirtualize_inner(mutable t: &testing::T, dir: string, want: [Devirtualization], nowant: [Devirtualization], pgo_profile_name: string) {
    testenv::must_have_go_run(t)
    t.parallel()
    const PKG = "example.com/pgo/devirtualize"
    let go_mod = fmt::sprintf("module %s\ngo 1.21\n", PKG)
    {
        let err = os::write_file(filepath::join(dir, "go.mod"), go_mod as [byte], 0o644)
        if err != nil {
            t.common.fatalf("error writing go.mod: %v", err)
        }
    }
    let mutable cmd = testenv::clean_cmd_env(testenv::command(t, testenv::go_tool_path(t), "test", "."))
    cmd.dir = dir
    let (mutable b, mutable err) = cmd.combined_output()
    t.common.logf("Test without PGO:\n%s", b)
    if err != nil {
        t.common.fatalf("Test failed without PGO: %v", err)
    }
    let pprof = filepath::join(dir, pgo_profile_name)
    let gcflag = fmt::sprintf("-gcflags=-m=2 -pgoprofile=%s -d=pgodebug=3", pprof)
    let out = filepath::join(dir, "test.exe")
    cmd = testenv::clean_cmd_env(testenv::command(t, testenv::go_tool_path(t), "test", "-o", out, gcflag, "."))
    cmd.dir = dir
    let mutable pr: &os::File = nil
    let mutable pw: &os::File = nil
    (pr, pw, err) = os::pipe()
    if err != nil {
        t.common.fatalf("error creating pipe: %v", err)
    }
    defer pr.close()
    cmd.stdout = pw
    cmd.stderr = pw
    err = cmd.start()
    pw.close()
    if err != nil {
        t.common.fatalf("error starting go test: %v", err)
    }
    let mutable got = ({Devirtualization: struct {}})::new()
    let mutable got_no_hot = ({Devirtualization: struct {}})::new()
    let mutable devirtualized_line = regexp::must_compile("(.*): PGO devirtualizing \\w+ call .* to (.*)")
    let mutable no_hot_line = regexp::must_compile("(.*): call .*: no hot callee")
    let mutable scanner = bufio::new_scanner(pr)
    while scanner.scan() {
        let line = scanner.text()
        t.common.logf("child: %s", line)
        let mutable m = devirtualized_line.find_string_submatch(line)
        if m != nil {
            let d = Devirtualization { pos: m[1], callee: m[2] }
            got[d] = struct {}
            continue
        }
        m = no_hot_line.find_string_submatch(line)
        if m != nil {
            let d = Devirtualization { pos: m[1] }
            got_no_hot[d] = struct {}
        }
    }
    {
        let err = cmd.wait()
        if err != nil {
            t.common.fatalf("error running go test: %v", err)
        }
    }
    {
        let err = scanner.err()
        if err != nil {
            t.common.fatalf("error reading go test output: %v", err)
        }
    }
    if got.length() != want.length() {
        t.common.errorf("mismatched devirtualization count; got %v want %v", got, want)
    }
    for w in want {
        {
            let (_, ok) = got[w]
            if ok {
                continue
            }
        }
        t.common.errorf("devirtualization %v missing; got %v", w, got)
    }
    for nw in nowant {
        {
            let (_, ok) = got_no_hot[nw]
            if not ok {
                t.common.errorf("unwanted devirtualization %v; got %v", nw, got)
            }
        }
    }
    cmd = testenv::clean_cmd_env(testenv::command(t, out))
    cmd.dir = dir
    (b, err) = cmd.combined_output()
    t.common.logf("Test with PGO:\n%s", b)
    if err != nil {
        t.common.fatalf("Test failed without PGO: %v", err)
    }
}

// test_pgo_devirtualize tests that specific functions are devirtualized when PGO
// is applied to the exact source that was profiled.
export function test_pgo_devirtualize(mutable t: &testing::T) {
    let (wd, err) = os::getwd()
    if err != nil {
        t.common.fatalf("error getting wd: %v", err)
    }
    let src_dir = filepath::join(wd, "testdata", "pgo", "devirtualize")
    let dir = t.common.temp_dir()
    {
        let err = os::mkdir(filepath::join(dir, "mult.pkg"), 0o755)
        if err != nil {
            t.common.fatalf("error creating dir: %v", err)
        }
    }
    for file in ["devirt.go", "devirt_test.go", PROF_FILE_NAME, filepath::join("mult.pkg", "mult.go")] {
        {
            let err = copy_file(filepath::join(dir, file), filepath::join(src_dir, file))
            if err != nil {
                t.common.fatalf("error copying %s: %v", file, err)
            }
        }
    }
    let want: [Devirtualization] = [
        Devirtualization { pos: "./devirt.go:101:20", callee: "mult.Mult.Multiply" },
        Devirtualization { pos: "./devirt.go:101:39", callee: "Add.Add" },
        Devirtualization { pos: "./devirt.go:173:36", callee: "AddFn" },
        Devirtualization { pos: "./devirt.go:173:15", callee: "mult.MultFn" },
        Devirtualization { pos: "./devirt.go:207:35", callee: "AddFn" },
        Devirtualization { pos: "./devirt.go:207:19", callee: "mult.MultFn" }
    ]
    let nowant: [Devirtualization] = [Devirtualization { pos: "./devirt.go:256:29" }, Devirtualization { pos: "./devirt.go:282:37" }]
    test_pgo_devirtualize_inner(t, dir, want, nowant, PROF_FILE_NAME)
}

// test_pgo_preprocess_devirtualize tests that specific functions are devirtualized when PGO
// is applied to the exact source that was profiled. The input profile is PGO preprocessed file.
export function test_pgo_preprocess_devirtualize(mutable t: &testing::T) {
    let (wd, err) = os::getwd()
    if err != nil {
        t.common.fatalf("error getting wd: %v", err)
    }
    let src_dir = filepath::join(wd, "testdata", "pgo", "devirtualize")
    let dir = t.common.temp_dir()
    {
        let err = os::mkdir(filepath::join(dir, "mult.pkg"), 0o755)
        if err != nil {
            t.common.fatalf("error creating dir: %v", err)
        }
    }
    for file in ["devirt.go", "devirt_test.go", PRE_PROF_FILE_NAME, filepath::join("mult.pkg", "mult.go")] {
        {
            let err = copy_file(filepath::join(dir, file), filepath::join(src_dir, file))
            if err != nil {
                t.common.fatalf("error copying %s: %v", file, err)
            }
        }
    }
    let want: [Devirtualization] = [
        Devirtualization { pos: "./devirt.go:101:20", callee: "mult.Mult.Multiply" },
        Devirtualization { pos: "./devirt.go:101:39", callee: "Add.Add" },
        Devirtualization { pos: "./devirt.go:173:36", callee: "AddFn" },
        Devirtualization { pos: "./devirt.go:173:15", callee: "mult.MultFn" },
        Devirtualization { pos: "./devirt.go:207:35", callee: "AddFn" },
        Devirtualization { pos: "./devirt.go:207:19", callee: "mult.MultFn" }
    ]
    let nowant: [Devirtualization] = [Devirtualization { pos: "./devirt.go:256:29" }, Devirtualization { pos: "./devirt.go:282:37" }]
    test_pgo_devirtualize_inner(t, dir, want, nowant, PRE_PROF_FILE_NAME)
}

// Regression test for https://go.dev/issue/65615. If a target function changes
// from non-generic to generic we can't devirtualize it (don't know the type
// parameters), but the compiler should not crash.
export function test_lookup_func_generic(mutable t: &testing::T) {
    let (wd, err) = os::getwd()
    if err != nil {
        t.common.fatalf("error getting wd: %v", err)
    }
    let src_dir = filepath::join(wd, "testdata", "pgo", "devirtualize")
    let dir = t.common.temp_dir()
    {
        let err = os::mkdir(filepath::join(dir, "mult.pkg"), 0o755)
        if err != nil {
            t.common.fatalf("error creating dir: %v", err)
        }
    }
    for file in ["devirt.go", "devirt_test.go", PROF_FILE_NAME, filepath::join("mult.pkg", "mult.go")] {
        {
            let err = copy_file(filepath::join(dir, file), filepath::join(src_dir, file))
            if err != nil {
                t.common.fatalf("error copying %s: %v", file, err)
            }
        }
    }
    {
        let err = convert_mult_to_generic(filepath::join(dir, "mult.pkg", "mult.go"))
        if err != nil {
            t.common.fatalf("error editing mult.go: %v", err)
        }
    }
    let want: [Devirtualization] = [Devirtualization { pos: "./devirt.go:101:20", callee: "mult.Mult.Multiply" }, Devirtualization { pos: "./devirt.go:101:39", callee: "Add.Add" }, Devirtualization { pos: "./devirt.go:173:36", callee: "AddFn" }, Devirtualization { pos: "./devirt.go:207:35", callee: "AddFn" }]
    let nowant: [Devirtualization] = [Devirtualization { pos: "./devirt.go:256:29" }, Devirtualization { pos: "./devirt.go:282:37" }]
    test_pgo_devirtualize_inner(t, dir, want, nowant, PROF_FILE_NAME)
}

let mutable mult_fn_re = regexp::must_compile("func MultFn\\(a, b int64\\) int64")

function convert_mult_to_generic(path: string) -> Error {
    let (mutable content, err) = os::read_file(path)
    if err != nil {
        return fmt::errorf("error opening: %w", err)
    }
    if not mult_fn_re.match(content) {
        return fmt::errorf("MultFn not found; update regexp?")
    }
    content = mult_fn_re.replace_all(content, "func MultFn[T int32|int64](a, b T) T" as [byte])
    return os::write_file(path, content, 0o644)
}
