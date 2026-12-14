// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/api/api_test.go
module main

import flag
import fmt
import go.build
import internal.testenv
import os
import path.filepath
import slices
import strings
import sync
import testing

let flag_check = flag::bool("check", false, "run API checks")

export function test_main(mutable m: &testing::M) {
    flag::parse()
    for c in contexts {
        c.compiler = build::default.compiler
    }
    build::default.goroot = testenv::goroot(nil)
    os::exit(m.run())
}

let update_golden = flag::bool("updategolden", false, "update golden files")

export function test_golden(mutable t: &testing::T) {
    if *flag_check {
        t.common.skip("skipping with -check set")
    }
    testenv::must_have_go_build(t)
    let (mutable td, mutable err) = os::open("testdata/src/pkg")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable fis: [os::FileInfo] = nil
    (fis, err) = td.readdir(0)
    if err != nil {
        t.common.fatal(err)
    }
    for fi in fis {
        if not fi.is_dir() {
            continue
        }
        let golden_file = filepath::join("testdata", "src", "pkg", fi.name(), "golden.txt")
        let mutable w = new_walker(nil, "testdata/src/pkg")
        let (pkg, mutable err) = w.import_(fi.name())
        if err != nil {
            t.common.fatalf("import %s: %v", fi.name(), err)
        }
        w.export(pkg)
        if *update_golden {
            os::remove(golden_file)
            let (mutable f, err) = os::create(golden_file)
            if err != nil {
                t.common.fatal(err)
            }
            for feat in w.features() {
                fmt::fprintf(f, "%s\n", feat)
            }
            f.close()
        }
        let mutable bs: [byte] = nil
        (bs, err) = os::read_file(golden_file)
        if err != nil {
            t.common.fatalf("opening golden.txt for package %q: %v", fi.name(), err)
        }
        let wanted = strings::split(bs as string, "\n")
        slices::sort(wanted)
        for feature in wanted {
            if feature == "" {
                continue
            }
            let (_, ok) = w.features_field[feature]
            if not ok {
                t.common.errorf("package %s: missing feature %q", fi.name(), feature)
            }
            w.features_field.remove(feature)
        }
        for feature in w.features() {
            t.common.errorf("package %s: extra feature not in golden file: %q", fi.name(), feature)
        }
    }
}

export function test_compare_api(mutable t: &testing::T) {
    if *flag_check {
        t.common.skip("skipping with -check set")
    }
    let tests: [struct { name: string, features: [string], required: [string], exception: [string], ok: boolean, out: string }] = [struct { name: string, features: [string], required: [string], exception: [string], ok: boolean, out: string } {
        name: "equal",
        features: ["A", "B", "C"],
        required: ["A", "B", "C"],
        ok: true,
        out: "",
    }, struct { name: string, features: [string], required: [string], exception: [string], ok: boolean, out: string } {
        name: "feature added",
        features: ["A", "B", "C", "D", "E", "F"],
        required: ["B", "D"],
        ok: false,
        out: "+A\n+C\n+E\n+F\n",
    }, struct { name: string, features: [string], required: [string], exception: [string], ok: boolean, out: string } {
        name: "feature removed",
        features: ["C", "A"],
        required: ["A", "B", "C"],
        ok: false,
        out: "-B\n",
    }, struct { name: string, features: [string], required: [string], exception: [string], ok: boolean, out: string } {
        name: "exception removal",
        features: ["A", "C"],
        required: ["A", "B", "C"],
        exception: ["B"],
        ok: true,
        out: "",
    }, struct { name: string, features: [string], required: [string], exception: [string], ok: boolean, out: string } {
        name: "contexts reconverging after api/next/* update",
        features: ["A", "pkg syscall, type RawSockaddrInet6 struct"],
        required: ["A", "pkg syscall (darwin-amd64), type RawSockaddrInet6 struct", "pkg syscall, type RawSockaddrInet6 struct"],
        ok: true,
        out: "",
    }, struct { name: string, features: [string], required: [string], exception: [string], ok: boolean, out: string } {
        name: "contexts reconverging before api/next/* update",
        features: ["A", "pkg syscall, type RawSockaddrInet6 struct"],
        required: ["A", "pkg syscall (darwin-amd64), type RawSockaddrInet6 struct"],
        ok: false,
        out: "+pkg syscall, type RawSockaddrInet6 struct\n",
    }]
    for tt in tests {
        let mutable buf = &strings::Builder {}
        let got_ok = compare_api(buf, tt.features, tt.required, tt.exception)
        if got_ok != tt.ok {
            t.common.errorf("%s: ok = %v; want %v", tt.name, got_ok, tt.ok)
        }
        {
            let got = buf.string()
            if got != tt.out {
                t.common.errorf("%s: output differs\nGOT:\n%s\nWANT:\n%s", tt.name, got, tt.out)
            }
        }
    }
}

export function test_skip_internal(mutable t: &testing::T) {
    if *flag_check {
        t.common.skip("skipping with -check set")
    }
    let tests: [struct { pkg: string, want: boolean }] = [
        struct { pkg: string, want: boolean } { pkg: "net/http", want: true },
        struct { pkg: string, want: boolean } { pkg: "net/http/internal-foo", want: true },
        struct { pkg: string, want: boolean } { pkg: "net/http/internal", want: false },
        struct { pkg: string, want: boolean } { pkg: "net/http/internal/bar", want: false },
        struct { pkg: string, want: boolean } { pkg: "internal/foo", want: false },
        struct { pkg: string, want: boolean } { pkg: "internal", want: false }
    ]
    for tt in tests {
        let got = not internal_pkg.match_string(tt.pkg)
        if got != tt.want {
            t.common.errorf("%s is internal = %v; want %v", tt.pkg, got, tt.want)
        }
    }
}

export function benchmark_all(mutable b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            for context in contexts {
                let mutable w = new_walker(context, filepath::join(testenv::goroot(b), "src"))
                for name in w.std_packages {
                    let (pkg, err) = w.import_(name)
                    {
                        let (_, nogo) = try_as<&build::NoGoError>(err)
                        if nogo {
                            continue
                        }
                    }
                    if err != nil {
                        b.common.fatalf("import %s (%s-%s): %v", name, context.goos, context.goarch, err)
                    }
                    w.export(pkg)
                }
                w.features()
            }
            i += 1
        }
    }
}

let warmup_cache = sync::once_func(function() {
    let mutable wg = sync::WaitGroup {}
    for context in contexts {
        wg.add(1)
        concurrently { function() {
            defer wg.done()
            _ = new_walker(context, filepath::join(testenv::goroot(nil), "src"))
        }() }
    }
    wg.wait()
})

export function test_issue21181(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping with -short")
    }
    if *flag_check {
        t.common.skip("skipping with -check set")
    }
    testenv::must_have_go_build(t)
    warmup_cache()
    for context in contexts {
        let mutable w = new_walker(context, "testdata/src/issue21181")
        let (pkg, err) = w.import_("p")
        if err != nil {
            t.common.fatalf("import %s (%s-%s): %v", "p", context.goos, context.goarch, err)
        }
        w.export(pkg)
    }
}

export function test_issue29837(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping with -short")
    }
    if *flag_check {
        t.common.skip("skipping with -check set")
    }
    testenv::must_have_go_build(t)
    warmup_cache()
    for context in contexts {
        let mutable w = new_walker(context, "testdata/src/issue29837")
        let (_, err) = w.import_from("p", "", 0)
        {
            let (_, nogo) = try_as<&build::NoGoError>(err)
            if not nogo {
                t.common.errorf("expected *build.NoGoError, got %T", err)
            }
        }
    }
}

export function test_issue41358(mutable t: &testing::T) {
    if *flag_check {
        t.common.skip("skipping with -check set")
    }
    testenv::must_have_go_build(t)
    let mutable context = &build::Context {}
    *context = build::default
    context.dir = filepath::join(testenv::goroot(t), "src")
    let w = new_walker(context, context.dir)
    for pkg in w.std_packages {
        if strings::has_prefix(pkg, "vendor/") or strings::has_prefix(pkg, "golang.org/x/") {
            t.common.fatalf("stdPackages contains unexpected package %s", pkg)
        }
    }
}

export function test_issue64958(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping with -short")
    }
    if *flag_check {
        t.common.skip("skipping with -check set")
    }
    testenv::must_have_go_build(t)
    defer function() {
        {
            let x = recover()
            if x != nil {
                t.common.errorf("expected no panic; recovered %v", x)
            }
        }
    }()
    for context in contexts {
        let mutable w = new_walker(context, "testdata/src/issue64958")
        let (pkg, err) = w.import_from_inner("p", "", 0)
        if err != nil {
            t.common.errorf("expected no error importing; got %T", err)
        }
        w.export(pkg)
    }
}

export function test_check(mutable t: &testing::T) {
    if not (*flag_check) {
        t.common.skip("-check not specified")
    }
    testenv::must_have_go_build(t)
    check(t)
}
