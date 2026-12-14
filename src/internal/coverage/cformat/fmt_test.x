// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/coverage/cformat/fmt_test.go
module cformat_test

import internal.coverage
import internal.coverage.cformat
import slices
import strings
import testing

export function test_basics(mutable t: &testing::T) {
    let mutable fm = cformat::new_formatter(coverage::CTR_MODE_ATOMIC)
    let mku = function(stl: uint32, enl: uint32, nx: uint32) -> coverage::CoverableUnit {
        return coverage::CoverableUnit { st_line: stl, en_line: enl, nx_stmts: nx }
    }
    let fn1units: [coverage::CoverableUnit] = [mku(10, 11, 2), mku(15, 11, 1)]
    let fn2units: [coverage::CoverableUnit] = [mku(20, 25, 3), mku(30, 31, 2), mku(33, 40, 7)]
    let fn3units: [coverage::CoverableUnit] = [mku(99, 100, 1)]
    fm.set_package("my/pack1")
    for (k, u) in fn1units {
        fm.add_unit("p.go", "f1", false, u, k as uint32)
    }
    for (k, u) in fn2units {
        fm.add_unit("q.go", "f2", false, u, 0)
        fm.add_unit("q.go", "f2", false, u, k as uint32)
    }
    fm.set_package("my/pack2")
    for u in fn3units {
        fm.add_unit("lit.go", "f3", true, u, 0)
    }
    let mutable b1 = strings::Builder {}
    let mutable b2 = strings::Builder {}
    let mutable b3 = strings::Builder {}
    let mutable b4 = strings::Builder {}
    let mutable b5 = strings::Builder {}
    {
        let err = fm.emit_textual(nil, &b1)
        if err != nil {
            t.common.fatalf("EmitTextual returned %v", err)
        }
    }
    let mutable want_text = strings::trim_space("\nmode: atomic\np.go:10.0,11.0 2 0\np.go:15.0,11.0 1 1\nq.go:20.0,25.0 3 0\nq.go:30.0,31.0 2 1\nq.go:33.0,40.0 7 2\nlit.go:99.0,100.0 1 0")
    let mutable got_text = strings::trim_space(b1.string())
    if want_text != got_text {
        t.common.errorf("emit text: got:\n%s\nwant:\n%s\n", got_text, want_text)
    }
    let selected = ["my/pack2"]
    {
        let err = fm.emit_textual(selected, &b5)
        if err != nil {
            t.common.fatalf("EmitTextual returned %v", err)
        }
    }
    want_text = strings::trim_space("\nmode: atomic\nlit.go:99.0,100.0 1 0")
    got_text = strings::trim_space(b5.string())
    if want_text != got_text {
        t.common.errorf("emit text: got:\n%s\nwant:\n%s\n", got_text, want_text)
    }
    let no_cover_pkg = ""
    {
        let err = fm.emit_percent(&b2, nil, no_cover_pkg, false, false)
        if err != nil {
            t.common.fatalf("EmitPercent returned %v", err)
        }
    }
    let mutable want_percent = strings::fields("\n       \tmy/pack1\t\tcoverage: 66.7% of statements\n        my/pack2\t\tcoverage: 0.0% of statements\n")
    let mutable got_percent = strings::fields(b2.string())
    if not slices::equal(want_percent, got_percent) {
        t.common.errorf("emit percent: got:\n%+v\nwant:\n%+v\n", got_percent, want_percent)
    }
    let with_cover_pkg = " in ./..."
    {
        let err = fm.emit_percent(&b3, nil, with_cover_pkg, false, true)
        if err != nil {
            t.common.fatalf("EmitPercent returned %v", err)
        }
    }
    want_percent = strings::fields("\n\t\tcoverage: 62.5% of statements in ./...\n")
    got_percent = strings::fields(b3.string())
    if not slices::equal(want_percent, got_percent) {
        t.common.errorf("emit percent: got:\n%+v\nwant:\n%+v\n", got_percent, want_percent)
    }
    {
        let err = fm.emit_funcs(&b4)
        if err != nil {
            t.common.fatalf("EmitFuncs returned %v", err)
        }
    }
    let want_funcs = strings::trim_space("\np.go:10:\tf1\t\t33.3%\nq.go:20:\tf2\t\t75.0%\ntotal\t\t(statements)\t62.5%")
    let got_funcs = strings::trim_space(b4.string())
    if want_funcs != got_funcs {
        t.common.errorf("emit funcs: got:\n%s\nwant:\n%s\n", got_funcs, want_funcs)
    }
    if false {
        t.common.logf("text is %s\n", b1.string())
        t.common.logf("perc is %s\n", b2.string())
        t.common.logf("perc2 is %s\n", b3.string())
        t.common.logf("funcs is %s\n", b4.string())
    }
    {
        let mutable b = strings::Builder {}
        let selpkgs = ["foo/bar", "my/pack1"]
        {
            let err = fm.emit_percent(&b, selpkgs, no_cover_pkg, false, false)
            if err != nil {
                t.common.fatalf("EmitPercent returned %v", err)
            }
        }
        let want_percent = strings::fields("\n       \tmy/pack1\t\tcoverage: 66.7% of statements\n")
        let got_percent = strings::fields(b.string())
        if not slices::equal(want_percent, got_percent) {
            t.common.errorf("emit percent: got:\n%+v\nwant:\n%+v\n", got_percent, want_percent)
        }
    }
}

export function test_empty_packages(mutable t: &testing::T) {
    let mutable fm = cformat::new_formatter(coverage::CTR_MODE_ATOMIC)
    fm.set_package("my/pack1")
    fm.set_package("my/pack2")
    {
        let mutable b = strings::Builder {}
        let no_cover_pkg = ""
        {
            let err = fm.emit_percent(&b, nil, no_cover_pkg, true, false)
            if err != nil {
                t.common.fatalf("EmitPercent returned %v", err)
            }
        }
        let want_percent = strings::fields("\n       \tmy/pack1 coverage:\t[no statements]\n        my/pack2 coverage:\t[no statements]\n")
        let got_percent = strings::fields(b.string())
        if not slices::equal(want_percent, got_percent) {
            t.common.errorf("emit percent: got:\n%+v\nwant:\n%+v\n", got_percent, want_percent)
        }
    }
    {
        let mutable b = strings::Builder {}
        let no_cover_pkg = ""
        {
            let err = fm.emit_percent(&b, nil, no_cover_pkg, true, true)
            if err != nil {
                t.common.fatalf("EmitPercent returned %v", err)
            }
        }
        let want_percent = strings::fields("\n       \tcoverage:\t[no statements]\n")
        let got_percent = strings::fields(b.string())
        if not slices::equal(want_percent, got_percent) {
            t.common.errorf("emit percent: got:\n%+v\nwant:\n%+v\n", got_percent, want_percent)
        }
    }
}
