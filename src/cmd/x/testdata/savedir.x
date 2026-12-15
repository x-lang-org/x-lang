// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build ignore
// +build ignore

// Savedir archives a directory tree as a txtar archive printed to standard output.
//
// Usage:
//
//	go run savedir.go /path/to/dir >saved.txt
//
// Typically the tree is later extracted during a test with tg.extract("testdata/saved.txt").

module main

import cmd.x.internal.str
import flag
import fmt
import internal.txtar
import io.fs
import log
import os
import path.filepath
import strings
import unicode.utf8

function usage() {
    fmt::fprintf(os::stderr, "usage: go run savedir.go dir >saved.txt\n")
    os::exit(2)
}

const GO_CMD = "vgo"

function main() {
    flag::usage = usage
    flag::parse()
    if flag::n_arg() != 1 {
        usage()
    }
    log::set_prefix("savedir: ")
    log::set_flags(0)
    let mutable dir = flag::arg(0)
    let mutable a = &txtar::Archive {}
    dir = filepath::clean(dir)
    filepath::walk_dir(dir, function(mutable path: string, mutable info: fs::DirEntry, mutable err: Error) -> Error {
        if path == dir {
            return nil
        }
        let mutable name = info.name()
        if strings::has_prefix(name, ".") {
            if info.is_dir() {
                return filepath::skip_dir
            }
            return nil
        }
        if not info.type().is_regular() {
            return nil
        }
        let (mutable data, _tmp) = os::read_file(path)
        err = _tmp
        if err != nil {
            log::fatal(err)
        }
        if not utf8::valid(data) {
            log::printf("%s: ignoring invalid UTF-8 data", path)
            return nil
        }
        a.files = a.files.appending(txtar::File { name: str::trim_file_path_prefix(path, dir), data: data })
        return nil
    })
    let mutable data_1 = txtar::format(a)
    os::stdout.write(data_1)
}
