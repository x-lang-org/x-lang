// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/gofmt/gofmt_test.go
module main

import bytes
import flag
import internal.diff
import os
import path.filepath
import strings
import testing
import text.scanner

let update = flag::bool("update", false, "update .golden files")

// gofmt_flags looks for a comment of the form
// //gofmt flags
// within the first maxLines lines of the given file,
// and returns the flags string, if any. Otherwise it
// returns the empty string.
function gofmt_flags(filename: string, max_lines: integer) -> string {
    let (mutable f, err) = os::open(filename)
    if err != nil {
        return ""
    }
    defer f.close()
    let mutable s = scanner::Scanner {}
    s.init(f)
    s.error = function(_: &scanner::Scanner, _: string) {
    }
    s.mode = scanner::GO_TOKENS & ~(scanner::SKIP_COMMENTS as integer)
    while s.position.line <= max_lines {
        when s.scan() is {
            scanner::COMMENT => {
                const PREFIX = "//gofmt "
                {
                    let t = s.token_text()
                    if strings::has_prefix(t, PREFIX) {
                        return strings::trim_space(t[PREFIX.length()..])
                    }
                }
            }
            scanner::EOF => {
                return ""
            }
        }
    }
    return ""
}

// Reset global variables for all flags to their default value.
function reset_flags() {
    *list = false
    *write = false
    *rewrite_rule = ""
    *simplify_ast = false
    *do_diff = false
    *all_errors = false
    *cpuprofile = ""
}

function run_test(mutable t: &testing::T, in: string, out: string) {
    reset_flags()
    let (mutable info, mutable err) = os::lstat(in)
    if err != nil {
        t.common.error(err)
        return
    }
    for flag in strings::split(gofmt_flags(in, 20), " ") {
        let elts = strings::split_n(flag, "=", 2)
        let name = elts[0]
        let mutable value = ""
        if elts.length() == 2 {
            value = elts[1]
        }
        when name is {
            "" => {
            }
            "-r" => {
                *rewrite_rule = value
            }
            "-s" => {
                *simplify_ast = true
            }
            "-stdin" => {
                info = nil
            }
            _ => {
                t.common.errorf("unrecognized flag name: %s", name)
            }
        }
    }
    init_parser_mode()
    init_rewrite()
    const MAX_WEIGHT = 2 << 20
    let mutable buf = bytes::Buffer {}
    let mutable err_buf = bytes::Buffer {}
    let mutable s = new_sequencer(MAX_WEIGHT, &buf, &err_buf)
    s.add(file_weight(in, info), function(r: &Reporter) -> Error {
        return process_file(in, info, nil, r)
    })
    if err_buf.len() > 0 {
        t.common.logf("%q", err_buf.bytes())
    }
    if s.get_exit_code() != 0 {
        t.common.fail()
    }
    let mutable expected: [byte] = nil
    (expected, err) = os::read_file(out)
    if err != nil {
        t.common.error(err)
        return
    }
    {
        let got = buf.bytes()
        if not bytes::equal(got, expected) {
            if *update {
                if in != out {
                    {
                        let err = os::write_file(out, got, 0o666)
                        if err != nil {
                            t.common.error(err)
                        }
                    }
                    return
                }
                t.common.errorf("WARNING: -update did not rewrite input file %s", in)
            }
            t.common.errorf("(gofmt %s) != %s (see %s.gofmt)\n%s", in, out, in, diff::diff("expected", expected, "got", got))
            {
                let err = os::write_file(in + ".gofmt", got, 0o666)
                if err != nil {
                    t.common.error(err)
                }
            }
        }
    }
}

// test_rewrite processes testdata/*.input files and compares them to the
// corresponding testdata/*.golden files. The gofmt flags used to process
// a file must be provided via a comment of the form
// //gofmt flags
// in the processed file within the first 20 lines, if any.
export function test_rewrite(mutable t: &testing::T) {
    let (mutable match, err) = filepath::glob("testdata/*.input")
    if err != nil {
        t.common.fatal(err)
    }
    match = match.appending_all(["gofmt.go", "gofmt_test.go"])
    for in in match {
        let name = filepath::base(in)
        t.run(name, function(mutable t: &testing::T) {
            let mutable out = in
            if strings::has_suffix(in, ".input") {
                out = in[..<in.length() - ".input".length()] + ".golden"
            }
            run_test(t, in, out)
            if in != out and not t.common.failed() {
                run_test(t, out, out)
            }
        })
    }
}

// test_diff runs gofmt with the -d flag on the input files and checks that the
// expected exit code is set.
export function test_diff(mutable t: &testing::T) {
    let tests: [struct { in: string, exit_code: integer }] = [struct { in: string, exit_code: integer } { in: "testdata/exitcode.input", exit_code: 1 }, struct { in: string, exit_code: integer } { in: "testdata/exitcode.golden", exit_code: 0 }]
    for tt in tests {
        reset_flags()
        *do_diff = true
        init_parser_mode()
        init_rewrite()
        let (info, err) = os::lstat(tt.in)
        if err != nil {
            t.common.error(err)
            return
        }
        const MAX_WEIGHT = 2 << 20
        let mutable buf = bytes::Buffer {}
        let mutable err_buf = bytes::Buffer {}
        let mutable s = new_sequencer(MAX_WEIGHT, &buf, &err_buf)
        s.add(file_weight(tt.in, info), function(r: &Reporter) -> Error {
            return process_file(tt.in, info, nil, r)
        })
        if err_buf.len() > 0 {
            t.common.logf("%q", err_buf.bytes())
        }
        if s.get_exit_code() != tt.exit_code {
            t.common.errorf("%s: expected exit code %d, got %d", tt.in, tt.exit_code, s.get_exit_code())
        }
    }
}

// Test case for issue 3961.
export function test_crlf(mutable t: &testing::T) {
    const INPUT = "testdata/crlf.input"
    const GOLDEN = "testdata/crlf.golden"
    let (mutable data, mutable err) = os::read_file(INPUT)
    if err != nil {
        t.common.error(err)
    }
    if not bytes::contains(data, "\r\n" as [byte]) {
        t.common.errorf("%s contains no CR/LF's", INPUT)
    }
    (data, err) = os::read_file(GOLDEN)
    if err != nil {
        t.common.error(err)
    }
    if bytes::contains(data, "\r" as [byte]) {
        t.common.errorf("%s contains CR's", GOLDEN)
    }
}

export function test_backup_file(mutable t: &testing::T) {
    let (dir, mutable err) = os::mkdir_temp("", "gofmt_test")
    if err != nil {
        t.common.fatal(err)
    }
    defer os::remove_all(dir)
    let mutable name: string = ""
    (name, err) = backup_file(filepath::join(dir, "foo.go"), "  package main" as [byte], 0o644)
    if err != nil {
        t.common.fatal(err)
    }
    t.common.logf("Created: %s", name)
}
