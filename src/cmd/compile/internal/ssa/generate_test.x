// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/generate_test.go
module ssa

import bytes
import fmt
import internal.testenv
import os
import path.filepath
import testing
import unsafe as _

const EXPECTED_HEADER = "// Code generated from _gen/"

//go:linkname test_generated_files_up_to_date cmd/compile/internal/ssa.TestGeneratedFilesUpToDate
// test_generated_files_up_to_date regenerates all the rewrite and rewrite-related
// files defined in _gen into a temporary directory,
// checks that they match what appears in the source tree,
// verifies that they start with the prefix of a generated header,
// and checks that the only source files with that header were actually generated.
export function test_generated_files_up_to_date(mutable t: &testing::T) {
    testenv::must_have_go_run(t)
    let (wd, mutable err) = os::getwd()
    if err != nil {
        t.fatalf("Failed to get current working directory: %v", err)
    }
    let gen_dir = filepath::join(wd, "_gen")
    {
        let (_, err) = os::stat(gen_dir)
        if os::is_not_exist(err) {
            t.fatalf("_gen directory not found")
        }
    }
    let tmpdir = t.temp_dir()
    let mutable gen_files = ({string: boolean})::new()
    let gen_prefix = EXPECTED_HEADER as [byte]
    let mutable ssa_files: [string] = nil
    (ssa_files, err) = filepath::glob(filepath::join(wd, "*.go"))
    if err != nil {
        t.fatalf("could not glob for .go files in ssa directory: %v", err)
    }
    for f in ssa_files {
        let (contents, err) = os::read_file(f)
        if err != nil {
            t.fatalf("could not read source file from ssa directory: %v", err)
        }
        if bytes::has_prefix(contents, gen_prefix) {
            gen_files[filepath::base(f)] = true
        }
    }
    let mutable go_files: [string] = nil
    (go_files, err) = filepath::glob(filepath::join(gen_dir, "*.go"))
    if err != nil {
        t.fatalf("could not glob for .go files in _gen: %v", err)
    }
    if go_files.length() == 0 {
        t.fatal("no .go files found in _gen")
    }
    let mutable args = ["run", "-C", gen_dir]
    for f in go_files {
        args = args.appending(filepath::base(f))
    }
    args = args.appending_all(["-outdir", tmpdir])
    let mutable log_args = fmt::sprintf("%v", args)
    log_args = log_args[1..<log_args.length() - 2]
    t.logf("%s %v", testenv::go_tool_path(t), log_args)
    let mutable output: [byte] = nil
    (output, err) = testenv::command(t, testenv::go_tool_path(t), args...).combined_output()
    if err != nil {
        t.fatalf("go run in _gen failed: %v\n%s", err, output)
    }
    let mutable files: [os::DirEntry] = nil
    (files, err) = os::read_dir(tmpdir)
    if err != nil {
        t.fatalf("could not read tmpdir %s: %v", tmpdir, err)
    }
    for file in files {
        if file.is_dir() {
            continue
        }
        let filename = file.name()
        if not gen_files[filename] {
            t.errorf("%s does not start with the expected header '%s' (if the header was changed the test needs to be updated)", filename, EXPECTED_HEADER)
        }
        gen_files[filename] = false
        let generated_path = filepath::join(tmpdir, filename)
        let original_path = filepath::join(wd, filename)
        let (generated_data, mutable err) = os::read_file(generated_path)
        if err != nil {
            t.errorf("could not read generated file %s: %v", generated_path, err)
            continue
        }
        let mutable original_data: [byte] = nil
        (original_data, err) = os::read_file(original_path)
        if err != nil {
            if os::is_not_exist(err) {
                t.errorf("generated file %s was created, but does not exist in the ssa directory. It may need to be added to the repository.", filename)
            } else {
                t.errorf("could not read original file %s: %v", original_path, err)
            }
            continue
        }
        if not bytes::equal(original_data, generated_data) {
            t.errorf("%s is out of date. Please run 'go generate'.", filename)
        }
    }
    for (file, not_generated) in gen_files {
        if not_generated {
            t.errorf("%s has the header of a generated file but was not generated", file)
        }
    }
}
