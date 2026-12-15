// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/go/types/self_test.x
module types_test

import go.ast
import go.parser
import go.token
import internal.testenv
import path
import path.filepath
import testing
import time
import go.types as .

export function test_self(mutable t: &testing::T) {
    t.skip("go/types sources are X; go/parser cannot parse .x files")
    testenv::must_have_go_build(t)
    let fset = token::new_file_set()
    let (files, mutable err) = pkg_files(fset, ".")
    if err != nil {
        t.fatal(err)
    }
    let mutable conf = Config { importer: default_importer(fset) }
    (_, err) = conf.check("go/types", fset, files, nil)
    if err != nil {
        t.fatal(err)
    }
}

export function benchmark_check(mutable b: &testing::B) {
    testenv::must_have_go_build(b)
    for p in (([string]) { "net/http", "go/parser", "go/constant", "runtime", filepath::join("go", "internal", "gcimporter") }) {
        b.run(path::base(p), function(mutable b: &testing::B) {
            let path = filepath::join("..", "..", p)
            for ignore_func_bodies in (([boolean]) { false, true }) {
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
    let mutable fset = token::new_file_set()
    let (files, err) = pkg_files(fset, path)
    if err != nil {
        b.fatal(err)
    }
    let mutable lines = 0
    fset.iterate(function(mutable f: &token::File) -> boolean {
        lines += f.line_count()
        return true
    })
    b.reset_timer()
    let start = time::now()
    {
        let mutable i = 0
        while i < b.n {
            let mutable conf = Config { ignore_func_bodies: ignore_func_bodies, importer: default_importer(fset) }
            let mutable info: &Info = nil
            if write_info {
                info = &Info {
                    types: ({ast::Expr: TypeAndValue})::new(),
                    defs: ({&ast::Ident: Object})::new(),
                    uses: ({&ast::Ident: Object})::new(),
                    implicits: ({ast::Node: Object})::new(),
                    selections: ({&ast::SelectorExpr: &Selection})::new(),
                    scopes: ({ast::Node: &Scope})::new(),
                }
            }
            {
                let (_, err) = conf.check(path, fset, files, info)
                if err != nil {
                    b.fatal(err)
                }
            }
            i += 1
        }
    }
    b.stop_timer()
    b.report_metric((lines as float) * (b.n as float) / time::since(start).seconds(), "lines/s")
}

function pkg_files(fset: &token::FileSet, path: string) -> ([&ast::File], Error) {
    let (filenames, err) = pkg_filenames(path, true)
    if err != nil {
        return (nil, err)
    }
    let mutable files: [&ast::File] = nil
    for filename in filenames {
        let (file, err) = parser::parse_file(fset, filename, nil, parser::SKIP_OBJECT_RESOLUTION)
        if err != nil {
            return (nil, err)
        }
        files = files.appending(file)
    }
    return (files, nil)
}
