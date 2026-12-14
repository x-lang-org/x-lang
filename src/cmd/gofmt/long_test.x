// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This test applies gofmt to all Go files under -root.
// To test specific files provide a list of comma-separated
// filenames via the -files flag: go test -files=gofmt.go .

// Translated from go1.27.5 src/cmd/gofmt/long_test.go
module main

import bytes
import flag
import fmt
import go.ast
import go.printer
import go.token
import internal.testenv
import io
import io.fs
import os
import path.filepath
import runtime
import strings
import testing

let root = flag::string("root", runtime::goroot(), "test root directory")

let files = flag::string("files", "", "comma-separated list of files to test")

let mutable ngo = flag::int("n", runtime::num_cpu(), "number of goroutines used")

let verbose = flag::bool("verbose", false, "verbose mode")

let mutable nfiles: integer = 0

function gofmt(fset: &token::FileSet, filename: string, mutable src: &bytes::Buffer) -> Error {
    let (f, _, _, err) = parse(fset, filename, src.bytes(), false)
    if err != nil {
        return err
    }
    ast::sort_imports(fset, f)
    src.reset()
    return (&printer::Config { mode: PRINTER_MODE, tabwidth: TAB_WIDTH }).fprint(src, fset, f)
}

function test_file(mutable t: &testing::T, mutable b1: &bytes::Buffer, mutable b2: &bytes::Buffer, filename: string) {
    let (mutable f, mutable err) = os::open(filename)
    if err != nil {
        t.common.error(err)
        return
    }
    b1.reset()
    (_, err) = io::copy(b1, f)
    f.close()
    if err != nil {
        t.common.error(err)
        return
    }
    let fset = token::new_file_set()
    {
        (_, _, _, err) = parse(fset, filename, b1.bytes(), false)
        if err != nil {
            if *verbose {
                fmt::fprintf(os::stderr, "ignoring %s\n", err)
            }
            return
        }
    }
    {
        err = gofmt(fset, filename, b1)
        if err != nil {
            t.common.errorf("1st gofmt failed: %v", err)
            return
        }
    }
    b2.reset()
    b2.write(b1.bytes())
    {
        err = gofmt(fset, filename, b2)
        if err != nil {
            t.common.errorf("2nd gofmt failed: %v", err)
            return
        }
    }
    if not bytes::equal(b1.bytes(), b2.bytes()) {
        if strings::has_suffix(filename, "issue22662.go") {
            t.common.log("known gofmt idempotency bug (Issue #24472)")
            return
        }
        t.common.errorf("gofmt %s not idempotent", filename)
    }
}

function test_files(t: &testing::T, filenames: Channel<string>, done: Channel<integer>) {
    let b1 = &bytes::Buffer {}
    let b2 = &bytes::Buffer {}
    for filename in filenames {
        test_file(t, b1, b2, filename)
    }
    done.send(0)
}

function gen_filenames(mutable t: &testing::T, filenames: Channel<string>) {
    defer filenames.close()
    let handle_file = function(filename: string, d: fs::DirEntry, err: Error) -> Error {
        if err != nil {
            t.common.error(err)
            return nil
        }
        if not d.is_dir() and is_go_filename(d.name()) and not strings::contains(filepath::to_slash(filename), "/testdata/") {
            filenames.send(filename)
            nfiles += 1
        }
        return nil
    }
    if *files != "" {
        for filename in strings::split(*files, ",") {
            let (fi, err) = os::stat(filename)
            handle_file(filename, fs::file_info_to_dir_entry(fi), err)
        }
        return
    }
    let mutable goroot = *root
    if goroot == "" {
        goroot = testenv::goroot(t)
    }
    filepath::walk_dir(goroot, handle_file)
}

export function test_all(t: &testing::T) {
    if testing::short() {
        return
    }
    if *ngo < 1 {
        *ngo = 1
    }
    if *verbose {
        fmt::printf("running test using %d goroutines\n", *ngo)
    }
    let filenames = Channel<string>::new(32)
    concurrently { gen_filenames(t, filenames) }
    let done = Channel<integer>::new()
    {
        let mutable i = 0
        while i < *ngo {
            concurrently { test_files(t, filenames, done) }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < *ngo {
            done.receive()
            i += 1
        }
    }
    if *verbose {
        fmt::printf("processed %d files\n", nfiles)
    }
}
