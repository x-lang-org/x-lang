// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements a parser test harness. The files in the testdata
// directory are parsed and the errors reported are compared against the
// error messages expected in the test files. The test files must end in
// .src rather than .go so that they are not disturbed by gofmt runs.
//
// Expected errors are indicated in the test files by putting a comment
// of the form /* ERROR "rx" */ immediately following an offending token.
// The harness will verify that an error matching the regular expression
// rx is reported at that source position.
//
// For instance, the following test file indicates that a "not declared"
// error should be reported for the undeclared variable x:
//
//	package p
//	func f() {
//		_ = x /* ERROR "not declared" */ + 1
//	}

// Translated from go1.27.5 src/go/parser/error_test.go
module parser

import flag
import go.scanner
import go.token
import os
import path.filepath
import regexp
import strings
import testing

let trace_errs = flag::bool("trace_errs", false, "whether to enable tracing for error tests")

const TESTDATA = "testdata"

// get_file assumes that each filename occurs at most once
function get_file(mutable fset: &token::FileSet, filename: string) -> &token::File {
    let mutable file: &token::File = nil
    fset.iterate(function(mutable f: &token::File) -> boolean {
        if f.name() == filename {
            if file != nil {
                panic(filename + " used multiple times")
            }
            file = f
        }
        return true
    })
    return file
}

function get_pos(fset: &token::FileSet, filename: string, offset: integer) -> token::Pos {
    {
        let mutable f = get_file(fset, filename)
        if f != nil {
            return f.pos(offset)
        }
    }
    return token::NO_POS
}

// ERROR comments must be of the form /* ERROR "rx" */ and rx is
// a regular expression that matches the expected error message.
// The special form /* ERROR HERE "rx" */ must be used for error
// messages that appear immediately after a token, rather than at
// a token's position, and ERROR AFTER means after the comment
// (e.g. at end of line).
let mutable err_rx = regexp::must_compile("^/\\* *ERROR *(HERE|AFTER)? *\"([^\"]*)\" *\\*/$")

// expected_errors collects the regular expressions of ERROR comments found
// in files and returns them as a map of error positions to error messages.
function expected_errors(fset: &token::FileSet, filename: string, src: [byte]) -> {token::Pos: string} {
    let mutable errors = ({token::Pos: string})::new()
    let mutable s = scanner::Scanner {}
    s.init(get_file(fset, filename), src, nil, scanner::SCAN_COMMENTS)
    let mutable prev: token::Pos = 0
    let mutable here: token::Pos = 0
    loop {
        let (mutable pos, tok, lit) = s.scan()
        let end = s.end()
        when tok is {
            token::EOF => {
                return errors
            }
            token::COMMENT => {
                let s = err_rx.find_string_submatch(lit)
                if s.length() == 3 {
                    if s[1] == "HERE" {
                        pos = here
                    } else if s[1] == "AFTER" {
                        pos += lit.length() as token::Pos
                    } else {
                        pos = prev
                    }
                    errors[pos] = s[2]
                }
            }
            token::SEMICOLON => {
                if lit != ";" {
                    break
                }
                {
                    prev = pos
                    here = end
                }
            }
            _ => {
                prev = pos
                here = end
            }
        }
    }
}

// compare_errors compares the map of expected error messages with the list
// of found errors and reports discrepancies.
function compare_errors(mutable t: &testing::T, mutable fset: &token::FileSet, expected: {token::Pos: string}, found: scanner::ErrorList) {
    t.common.helper()
    for error in found {
        let pos = get_pos(fset, error.pos.filename, error.pos.offset)
        {
            let (msg, found) = expected[pos]
            if found {
                let (mutable rx, err) = regexp::compile(msg)
                if err != nil {
                    t.common.errorf("%s: %v", error.pos, err)
                    continue
                }
                {
                    let match = rx.match_string(error.msg)
                    if not match {
                        t.common.errorf("%s: %q does not match %q", error.pos, error.msg, msg)
                        continue
                    }
                }
                expected.remove(pos)
            } else {
                t.common.errorf("%s: unexpected error: %s", error.pos, error.msg)
            }
        }
    }
    if expected.length() > 0 {
        t.common.errorf("%d errors not reported:", expected.length())
        for (pos, msg) in expected {
            t.common.errorf("%s: %s\n", fset.position(pos), msg)
        }
    }
}

function check_errors(mutable t: &testing::T, filename: string, input: any, mode: Mode, expect_errors: boolean) {
    t.common.helper()
    let (src, mutable err) = read_source(filename, input)
    if err != nil {
        t.common.error(err)
        return
    }
    let fset = token::new_file_set()
    (_, err) = parse_file(fset, filename, src, mode)
    let (mutable found, ok) = try_as<scanner::ErrorList>(err)
    if err != nil and not ok {
        t.common.error(err)
        return
    }
    found.remove_multiples()
    let mutable expected = ({token::Pos: string})::new()
    if expect_errors {
        expected = expected_errors(fset, filename, src)
    }
    compare_errors(t, fset, expected, found)
}

export function test_errors(mutable t: &testing::T) {
    let (list, err) = os::read_dir(TESTDATA)
    if err != nil {
        t.common.fatal(err)
    }
    for d in list {
        let name = d.name()
        t.run(name, function(t: &testing::T) {
            if not d.is_dir() and not strings::has_prefix(name, ".") and (strings::has_suffix(name, ".src") or strings::has_suffix(name, ".go2")) {
                let mutable mode = DECLARATION_ERRORS | ALL_ERRORS
                if *trace_errs {
                    mode |= TRACE
                }
                check_errors(t, filepath::join(TESTDATA, name), nil, mode, true)
            }
        })
    }
}
