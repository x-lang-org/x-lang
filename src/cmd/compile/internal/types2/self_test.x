// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/self_test.go
module types2_test

import cmd.compile.internal.syntax
import internal.testenv
import path
import path.filepath
import runtime
import testing
import time
import cmd.compile.internal.types2 as .

export function test_self(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let (files, mutable err) = pkg_files(".")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable conf = Config { importer: default_importer() }
    (_, err) = conf.check("cmd/compile/internal/types2", files, nil)
    if err != nil {
        t.common.fatal(err)
    }
}

export function benchmark_check(mutable b: &testing::B) {
    testenv::must_have_go_build(b)
    for p in [
        filepath::join("src", "net", "http"), filepath::join("src", "go", "parser"),
        filepath::join("src", "go", "constant"), filepath::join("src", "runtime"),
        filepath::join("src", "go", "internal", "gcimporter")
    ] {
        b.run(path::base(p), function(mutable b: &testing::B) {
            let path = filepath::join(runtime::goroot(), p)
            for ignore_func_bodies in [false, true] {
                let mutable name = "funcbodies"
                if ignore_func_bodies {
                    name = "nofuncbodies"
                }
                b.run(name, function(mutable b: &testing::B) {
                    b.run("info", function(b: &testing::B) {
                        runbench(b, path, ignore_func_bodies, true)
                    })
                    b.run("noinfo", function(b: &testing::B) {
                        runbench(b, path, ignore_func_bodies, false)
                    })
                })
            }
        })
    }
}

function runbench(mutable b: &testing::B, path: string, ignore_func_bodies: boolean, write_info: boolean) {
    let (files, err) = pkg_files(path)
    if err != nil {
        b.common.fatal(err)
    }
    let mutable lines: uint = 0
    for f in files {
        lines += f.eof.line()
    }
    b.reset_timer()
    let start = time::now()
    {
        let mutable i = 0
        while i < b.n {
            let mutable conf = Config { ignore_func_bodies: ignore_func_bodies, importer: default_importer() }
            let mutable info: &Info = nil
            if write_info {
                info = &Info {
                    types: ({syntax::Expr: TypeAndValue})::new(),
                    defs: ({&syntax::Name: Object})::new(),
                    uses: ({&syntax::Name: Object})::new(),
                    implicits: ({syntax::Node: Object})::new(),
                    selections: ({&syntax::SelectorExpr: &Selection})::new(),
                    scopes: ({syntax::Node: &Scope})::new(),
                }
            }
            {
                let (_, err) = conf.check(path, files, info)
                if err != nil {
                    b.common.fatal(err)
                }
            }
            i += 1
        }
    }
    b.stop_timer()
    b.report_metric((lines as float) * (b.n as float) / time::since(start).seconds(), "lines/s")
}

function pkg_files(path: string) -> ([&syntax::File], Error) {
    let (filenames, err) = pkg_filenames(path, true)
    if err != nil {
        return (nil, err)
    }
    let mutable files: [&syntax::File] = nil
    for filename in filenames {
        let (file, err) = syntax::parse_file(filename, nil, nil, 0)
        if err != nil {
            return (nil, err)
        }
        files = files.appending(file)
    }
    return (files, nil)
}
