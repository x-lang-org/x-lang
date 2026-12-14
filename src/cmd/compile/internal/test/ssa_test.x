// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/ssa_test.go
module test

import bytes
import fmt
import go.ast
import go.parser
import go.token
import internal.testenv
import os
import path.filepath
import runtime
import strings
import testing

// run_gen_test runs a test-generator, then runs the generated test.
// Generated test can either fail in compilation or execution.
// The environment variable parameter(s) is passed to the run
// of the generated test.
function run_gen_test(mutable t: &testing::T, filename: string, tmpname: string, ev: [string]...) {
    testenv::must_have_go_run(t)
    let gotool = testenv::go_tool_path(t)
    let mutable stdout = bytes::Buffer {}
    let mutable stderr = bytes::Buffer {}
    let mutable cmd = testenv::command(t, gotool, "run", filepath::join("testdata", filename))
    cmd.stdout = &stdout
    cmd.stderr = &stderr
    {
        let err = cmd.run()
        if err != nil {
            t.common.fatalf("Failed: %v:\nOut: %s\nStderr: %s\n", err, &stdout, &stderr)
        }
    }
    let rungo = filepath::join(t.common.temp_dir(), "run.go")
    let ok = os::write_file(rungo, stdout.bytes(), 0o600)
    if ok != nil {
        t.common.fatalf("Failed to create temporary file %s", rungo)
    }
    stdout.reset()
    stderr.reset()
    cmd = testenv::command(t, gotool, "run", "-gcflags=-d=ssa/check/on", rungo)
    cmd.stdout = &stdout
    cmd.stderr = &stderr
    cmd.env = cmd.env.extend(ev)
    let err = cmd.run()
    if err != nil {
        t.common.fatalf("Failed: %v:\nOut: %s\nStderr: %s\n", err, &stdout, &stderr)
    }
    {
        let s = stderr.string()
        if s != "" {
            t.common.errorf("Stderr = %s\nWant empty", s)
        }
    }
    {
        let s = stdout.string()
        if s != "" {
            t.common.errorf("Stdout = %s\nWant empty", s)
        }
    }
}

export function test_gen_flow_graph(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("not run in short mode.")
    }
    run_gen_test(t, "flowgraph_generator1.go", "ssa_fg_tmp1")
}

// test_code runs all the tests in the testdata directory as subtests.
// These tests are special because we want to run them with different
// compiler flags set (and thus they can't just be _test.go files in
// this directory).
export function test_code(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let gotool = testenv::go_tool_path(t)
    let tmpdir = t.common.temp_dir()
    let mutable srcs: [string] = nil
    struct Test {
        name: string,
        uses_float: boolean,
    }
    let mutable tests: [Test] = nil
    let (files, err) = os::read_dir("testdata")
    if err != nil {
        t.common.fatalf("can't read testdata directory: %v", err)
    }
    for f in files {
        if not strings::has_suffix(f.name(), "_test.go") {
            continue
        }
        let (text, mutable err) = os::read_file(filepath::join("testdata", f.name()))
        if err != nil {
            t.common.fatalf("can't read testdata/%s: %v", f.name(), err)
        }
        let fset = token::new_file_set()
        let mutable code: &ast::File = nil
        (code, err) = parser::parse_file(fset, f.name(), text, parser::SKIP_OBJECT_RESOLUTION)
        if err != nil {
            t.common.fatalf("can't parse testdata/%s: %v", f.name(), err)
        }
        srcs = srcs.appending(filepath::join("testdata", f.name()))
        let mutable found_test = false
        for d in code.decls {
            let (fd, mutable ok) = try_as<&ast::FuncDecl>(d)
            if not ok {
                continue
            }
            if not strings::has_prefix(fd.name.name, "Test") {
                continue
            }
            if fd.recv != nil {
                continue
            }
            if fd.type.results != nil {
                continue
            }
            if fd.type.params.list.length() != 1 {
                continue
            }
            let p = fd.type.params.list[0]
            if p.names.length() != 1 {
                continue
            }
            let mutable s: &ast::StarExpr = nil
            (s, ok) = try_as<&ast::StarExpr>(p.type)
            if not ok {
                continue
            }
            let mutable sel: &ast::SelectorExpr = nil
            (sel, ok) = try_as<&ast::SelectorExpr>(s.x)
            if not ok {
                continue
            }
            let mutable base: &ast::Ident = nil
            (base, ok) = try_as<&ast::Ident>(sel.x)
            if not ok {
                continue
            }
            if base.name != "testing" {
                continue
            }
            if sel.sel.name != "T" {
                continue
            }
            tests = tests.appending(Test { name: fd.name.name, uses_float: bytes::contains(text, "float" as [byte]) })
            found_test = true
        }
        if not found_test {
            t.common.fatalf("test file testdata/%s has no tests in it", f.name())
        }
    }
    let mutable flags = [""]
    if runtime::GOARCH == "arm" or runtime::GOARCH == "mips" or runtime::GOARCH == "mips64" or runtime::GOARCH == "386" {
        flags = flags.appending(",softfloat")
    }
    for flag in flags {
        let mutable args = ["test", "-c", "-gcflags=-d=ssa/check/on" + flag, "-o", filepath::join(tmpdir, "code.test")]
        args = args.extend(srcs)
        let (out, err) = testenv::command(t, gotool, args...).combined_output()
        if err != nil or out.length() != 0 {
            t.common.fatalf("Build failed: %v\n%s\n", err, out)
        }
        for test in tests {
            if flag == ",softfloat" and not test.uses_float {
                continue
            }
            t.run(fmt::sprintf("%s%s", test.name[4..], flag), function(mutable t: &testing::T) {
                let (out, err) = testenv::command(t, filepath::join(tmpdir, "code.test"), "-test.run=^" + test.name + "$").combined_output()
                if err != nil or out as string != "PASS\n" {
                    t.common.errorf("Failed:\n%s\n", out)
                }
            })
        }
    }
}
