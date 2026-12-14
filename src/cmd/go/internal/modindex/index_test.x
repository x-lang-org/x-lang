// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/modindex/index_test.go
module modindex

import encoding.hex
import encoding.json
import go.build
import internal.diff
import path.filepath
import reflect
import runtime
import testing

function init() {
    is_test = true
    enabled = true
}

export function test_index(mutable t: &testing::T) {
    let src = filepath::join(runtime::goroot(), "src")
    let check_pkg = function(mutable t: &testing::T, mutable m: &Module, pkg: string, data: [byte]) {
        let mutable p = m.package(pkg)
        let (bp, mutable err) = p.import(build::default, build::IMPORT_COMMENT)
        if err != nil {
            t.common.fatal(err)
        }
        let mutable bp1: &build::Package = nil
        (bp1, err) = build::default.import(".", filepath::join(src, pkg), build::IMPORT_COMMENT)
        if err != nil {
            t.common.fatal(err)
        }
        if not reflect::deep_equal(bp, bp1) {
            t.common.errorf("mismatch")
            t.common.logf("index:\n%s", hex::dump(data))
            let (js, mutable err) = json::marshal_indent(bp, "", "\t")
            if err != nil {
                t.common.fatal(err)
            }
            let mutable js1: [byte] = nil
            (js1, err) = json::marshal_indent(bp1, "", "\t")
            if err != nil {
                t.common.fatal(err)
            }
            t.common.logf("diff:\n%s", diff::diff("index", js, "correct", js1))
            t.common.fail_now()
        }
    }
    let pkgs = ["crypto", "encoding", "unsafe", "encoding/json", "runtime", "net"]
    let mutable raws: [&RawPackage] = nil
    for pkg in pkgs {
        let raw = import_raw(src, pkg)
        raws = raws.appending(raw)
        t.run(pkg, function(mutable t: &testing::T) {
            let data = encode_module_bytes([raw])
            let (m, err) = from_bytes(src, data)
            if err != nil {
                t.common.fatal(err)
            }
            check_pkg(t, m, pkg, data)
        })
    }
    t.run("all", function(mutable t: &testing::T) {
        let data = encode_module_bytes(raws)
        let (m, err) = from_bytes(src, data)
        if err != nil {
            t.common.fatal(err)
        }
        for pkg in pkgs {
            check_pkg(t, m, pkg, data)
        }
    })
}

export function test_import_raw_ignore_non_go(mutable t: &testing::T) {
    let path = filepath::join("testdata", "ignore_non_source")
    let p = import_raw(path, ".")
    let want_files = ["a.syso", "b.go", "c.c"]
    let mutable got_files: [string] = nil
    for i in 0..<p.source_files.length() {
        got_files = got_files.appending(p.source_files[i].name)
    }
    if not reflect::deep_equal(got_files, want_files) {
        t.common.errorf("names of files in importRaw(testdata/ignore_non_source): got %v; want %v", got_files, want_files)
    }
}
