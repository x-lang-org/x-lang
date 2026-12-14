// run
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check that batch files are maintained as CRLF files (consistent
// behavior on all operating systems). See golang.org/issue/37791.

// X 0.0.1 — test/winbatch.x
module main

import bytes
import fmt
import io.ioutil
import log
import os
import path.filepath
import runtime
import strings

function main() {
    enforce_batch_strict_crlf(filepath::join(runtime::goroot(), "src", "all.bat"))
    let err = filepath::walk_dir(runtime::goroot(), function(path: string, d: os::DirEntry, err: Error) -> Error {
        if err != nil {
            return err
        }
        if d.is_dir() and (strings::has_prefix(d.name(), ".") or d.name() == "testdata") {
            return filepath::skip_dir
        }
        if path == filepath::join(runtime::goroot(), "pkg") {
            return filepath::skip_dir
        }
        if filepath::ext(d.name()) == ".bat" {
            enforce_batch_strict_crlf(path)
        }
        return nil
    })
    if err != nil {
        log::fatalln(err)
    }
}

function enforce_batch_strict_crlf(mutable path: string) {
    let (b, err) = ioutil::read_file(path)
    if err != nil {
        log::fatalln(err)
    }
    let cr = bytes::count(b, [13])
    let lf = bytes::count(b, [10])
    let crlf = bytes::count(b, [13, 10])
    if cr != crlf or lf != crlf {
        {
            let (rel, err) = filepath::rel(runtime::goroot(), path)
            if err == nil {
                path = rel
            }
        }
        fmt::printf("Windows batch file %s does not use strict CRLF line termination.\n", path)
        fmt::printf("Please convert it to CRLF before checking it in due to golang.org/issue/37791.\n")
        os::exit(1)
    }
}
