// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file tests types.Check by using it to
// typecheck the standard library and tests.

// Translated from go1.27.5 src/go/types/stdlib_test.go
module types_test

import errors
import fmt
import go.ast
import go.build
import go.importer
import go.parser
import go.scanner
import go.token
import internal.testenv
import os
import path.filepath
import runtime
import slices
import strings
import sync
import testing
import time
import go.types as .

// The cmd/*/internal packages may have been deleted as part of a binary
// release. Import from source instead.
// (See https://golang.org/issue/43232 and
// https://github.com/golang/build/blob/df58bbac082bc87c4a3cdfe336d1ffe60bbaa916/cmd/release/release.go#L533-L545.)
// Use the same importer for all std lib tests to
// avoid repeated importing of the same packages.
let std_lib_importer = importer::for_compiler(token::new_file_set(), "source", nil)

export function test_stdlib(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping in short mode")
    }
    testenv::must_have_go_build(t)
    let mutable dir_files = ({string: [string]})::new()
    let root = filepath::join(testenv::goroot(t), "src")
    walk_pkg_dirs(root, function(dir: string, filenames: [string]) {
        dir_files[dir] = filenames
    }, t.common.error)
    let mutable c = &StdlibChecker { dir_files: dir_files, pkgs: ({string: &FuturePackage})::new() }
    let start = time::now()
    let cpulimit = Channel<struct {}>::new(runtime::gomaxprocs(0))
    let mutable wg = sync::WaitGroup {}
    for dir in dir_files.keys() {
        cpulimit.send(struct {})
        wg.add(1)
        concurrently { function() {
            defer function() {
                wg.done()
                cpulimit.receive()
            }()
            let (_, err) = c.get_dir_package(dir)
            if err != nil {
                t.common.errorf("error checking %s: %v", dir, err)
            }
        }() }
    }
    wg.wait()
    if testing::verbose() {
        fmt::println(dir_files.length(), "packages typechecked in", time::since(start))
    }
}

// StdlibChecker implements concurrent type-checking of the packages defined by
// dirFiles, which must define a closed set of packages (such as GOROOT/src).
struct StdlibChecker {
    dir_files: {string: [string]},
    mu: sync::Mutex,
    pkgs: {string: &FuturePackage},
}

// A futurePackage is a future result of type-checking.
struct FuturePackage {
    done: Channel<struct {}>,
    pkg: &Package,
    err: Error,
}

export function (c: &StdlibChecker).import(path: string) -> (&Package, Error) {
    panic("unimplemented: use ImportFrom")
}

export function (mutable c: &StdlibChecker).import_from(path: string, dir: string, _: ImportMode) -> (&Package, Error) {
    if path == "unsafe" {
        return (unsafe, nil)
    }
    let (p, mutable err) = build::default.import(path, dir, build::FIND_ONLY)
    if err != nil {
        return (nil, err)
    }
    let mutable pkg: &types::Package = nil
    (pkg, err) = c.get_dir_package(p.dir)
    if pkg != nil {
        return (pkg, nil)
    }
    return (nil, err)
}

// StdlibChecker.get_dir_package gets the package defined in dir from the future cache.
// If this is the first task requesting the package, getDirPackage
// type-checks.
function (mutable c: &StdlibChecker).get_dir_package(dir: string) -> (&Package, Error) {
    c.mu.lock()
    let (mutable fut, ok) = c.pkgs[dir]
    if not ok {
        fut = &FuturePackage { done: Channel<struct {}>::new() }
        c.pkgs[dir] = fut
        let (files, ok) = c.dir_files[dir]
        c.mu.unlock()
        if not ok {
            fut.err = fmt::errorf("no files for %s", dir)
        } else {
            (fut.pkg, fut.err) = typecheck_files(dir, files, c)
        }
        fut.done.close()
    } else {
        c.mu.unlock()
        fut.done.receive()
    }
    return (fut.pkg, fut.err)
}

// first_comment returns the contents of the first non-empty comment in
// the given file, "skip", or the empty string. No matter the present
// comments, if any of them contains a build tag, the result is always
// "skip". Only comments before the "package" token and within the first
// 4K of the file are considered.
function first_comment(filename: string) -> string {
    let (mutable f, err) = os::open(filename)
    if err != nil {
        return ""
    }
    defer f.close()
    let src: [byte; 4096] = ([byte; 4096])::zero()
    let (n, _) = f.read(src[..])
    let mutable first: string = ""
    let mutable s = scanner::Scanner {}
    s.init(fset.add_file("", fset.base(), n), src[..<n], nil, scanner::SCAN_COMMENTS)
    loop {
        let (_, tok, mutable lit) = s.scan()
        when tok is {
            token::COMMENT => {
                if lit[1] == '*' {
                    lit = lit[..<lit.length() - 2]
                }
                let contents = strings::trim_space(lit[2..])
                if strings::has_prefix(contents, "go:build ") {
                    return "skip"
                }
                if first == "" {
                    first = contents
                }
            }
            token::PACKAGE | token::EOF => {
                return first
            }
        }
    }
}

function test_test_dir(mutable t: &testing::T, path: string, ignore: [string]...) {
    let (files, err) = os::read_dir(path)
    if err != nil {
        {
            let (_, err) = os::stat(filepath::join(testenv::goroot(t), "test"))
            if os::is_not_exist(err) {
                {
                    let (_, err) = os::stat(filepath::join(testenv::goroot(t), "VERSION"))
                    if err == nil {
                        t.common.skipf("skipping: GOROOT/test not present")
                    }
                }
            }
        }
        t.common.fatal(err)
    }
    let mutable excluded = ({string: boolean})::new()
    for filename in ignore {
        excluded[filename] = true
    }
    let fset = token::new_file_set()
    for f in files {
        if f.is_dir() or not strings::has_suffix(f.name(), ".go") or excluded[f.name()] {
            continue
        }
        let mutable expect_errors = false
        let filename = filepath::join(path, f.name())
        let mutable go_version = ""
        {
            let comment = first_comment(filename)
            if comment != "" {
                if strings::contains(comment, "-goexperiment") {
                    continue
                }
                let fields = strings::fields(comment)
                when fields[0] is {
                    "skip" | "compiledir" => {
                        continue
                    }
                    "errorcheck" => {
                        expect_errors = true
                        for arg in fields[1..] {
                            if arg == "-0" or arg == "-+" or arg == "-std" {
                                expect_errors = false
                                break
                            }
                            const PREFIX = "-lang="
                            if strings::has_prefix(arg, PREFIX) {
                                go_version = arg[PREFIX.length()..]
                            }
                        }
                    }
                }
            }
        }
        let (file, mutable err) = parser::parse_file(fset, filename, nil, parser::SKIP_OBJECT_RESOLUTION)
        if err == nil {
            let mutable conf = Config { go_version: go_version, importer: std_lib_importer }
            (_, err) = conf.check(filename, fset, [file], nil)
        }
        if expect_errors {
            if err == nil {
                t.common.errorf("expected errors but found none in %s", filename)
            }
        } else {
            if err != nil {
                t.common.error(err)
            }
        }
    }
}

export function test_std_test(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if testing::short() and testenv::builder() == "" {
        t.common.skip("skipping in short mode")
    }
    test_test_dir(t, filepath::join(testenv::goroot(t), "test"), "cmplxdivide.go", "directive.go", "directive2.go", "embedfunc.go", "embedvers.go", "linkname2.go", "linkname3.go")
}

export function test_std_fixed(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    if testing::short() and testenv::builder() == "" {
        t.common.skip("skipping in short mode")
    }
    test_test_dir(t, filepath::join(testenv::goroot(t), "test", "fixedbugs"), "bug248.go", "bug302.go", "bug369.go", "bug398.go", "issue6889.go", "issue11362.go", "issue16369.go", "issue18459.go", "issue18882.go", "issue20027.go", "issue20529.go", "issue22200.go", "issue22200b.go", "issue25507.go", "issue20780.go", "bug251.go", "issue42058a.go", "issue42058b.go", "issue48097.go", "issue48230.go", "issue49767.go", "issue49814.go", "issue78355.go", "issue56103.go", "issue52697.go", "bug514.go", "issue40954.go", "issue42032.go", "issue42076.go", "issue46903.go", "issue51733.go", "notinheap2.go", "notinheap3.go")
}

export function test_std_ken(t: &testing::T) {
    testenv::must_have_go_build(t)
    test_test_dir(t, filepath::join(testenv::goroot(t), "test", "ken"))
}

// Package paths of excluded packages.
let excluded = {
    "builtin": true,
    "cmd/compile/internal/ssa/_gen": true,
    "crypto/internal/cryptotest/wycheproof/_schema": true,
    "crypto/internal/cryptotest/x509limbo/_schema": true,
    "runtime/_mkmalloc": true,
    "simd/archsimd/_gen/midway": true,
    "simd/archsimd/_gen/sgutil": true,
    "simd/archsimd/_gen/simdgen": true,
    "simd/archsimd/_gen/simdgen/arm64": true,
    "simd/archsimd/_gen/tmplgen": true,
    "simd/archsimd/_gen/unify": true,
    "simd/archsimd/_gen/wasmgen": true,
}

// print_package_mu synchronizes the printing of type-checked package files in
// the typecheckFiles function.
// Without synchronization, package files may be interleaved during concurrent
// type-checking.
let mutable print_package_mu = sync::Mutex {}

// typecheck_files typechecks the given package files.
function typecheck_files(path: string, filenames: [string], importer: Importer) -> (&Package, Error) {
    let mutable fset = token::new_file_set()
    let mutable files: [&ast::File] = nil
    for filename in filenames {
        let (file, err) = parser::parse_file(fset, filename, nil, parser::ALL_ERRORS | parser::SKIP_OBJECT_RESOLUTION)
        if err != nil {
            return (nil, err)
        }
        files = files.appending(file)
    }
    if testing::verbose() {
        print_package_mu.lock()
        fmt::println("package", files[0].name.name)
        for filename in filenames {
            fmt::println("\t", filename)
        }
        print_package_mu.unlock()
    }
    let mutable errs: [Error] = nil
    let mutable conf = Config { error: function(err: Error) {
        errs = errs.appending(err)
    }, importer: importer }
    let mutable info = Info { uses: ({&ast::Ident: Object})::new() }
    let (pkg, _) = conf.check(path, fset, files, &info)
    let err = errors::join(errs...)
    if err != nil {
        return (pkg, err)
    }
    let error_error = (assert_as<&Interface>(universe.lookup("error").type().underlying())).explicit_method(0)
    for (id, obj) in info.uses {
        let predeclared = obj == universe.lookup(obj.name()) or obj == error_error
        if predeclared == (obj.pkg() != nil) {
            let posn = fset.position(id.pos())
            if predeclared {
                return (nil, fmt::errorf("%s: predeclared object with package: %s", posn, obj))
            } else {
                return (nil, fmt::errorf("%s: user-defined object without package: %s", posn, obj))
            }
        }
    }
    return (pkg, nil)
}

// pkg_filenames returns the list of package filenames for the given directory.
function pkg_filenames(dir: string, include_test: boolean) -> ([string], Error) {
    let mutable ctxt = build::default
    ctxt.cgo_enabled = false
    let (pkg, err) = ctxt.import_dir(dir, 0)
    if err != nil {
        {
            let (_, nogo) = try_as<&build::NoGoError>(err)
            if nogo {
                return (nil, nil)
            }
        }
        return (nil, err)
    }
    if excluded[pkg.import_path] {
        return (nil, nil)
    }
    if slices::contains(strings::split(pkg.import_path, "/"), "_asm") {
        return (nil, nil)
    }
    let mutable filenames: [string] = nil
    for name in pkg.go_files {
        filenames = filenames.appending(filepath::join(pkg.dir, name))
    }
    if include_test {
        for name in pkg.test_go_files {
            filenames = filenames.appending(filepath::join(pkg.dir, name))
        }
    }
    return (filenames, nil)
}

function walk_pkg_dirs(dir: string, pkgh: (string, [string]) -> unit, errh: ([any]) -> unit) {
    let mutable w = Walker { pkgh: pkgh, errh: errh }
    w.walk(dir)
}

struct Walker {
    pkgh: (string, [string]) -> unit,
    errh: ([any]) -> unit,
}

function (mutable w: &Walker).walk(dir: string) {
    let (files, mutable err) = os::read_dir(dir)
    if err != nil {
        w.errh(err)
        return
    }
    let mutable pkg_files: [string] = nil
    (pkg_files, err) = pkg_filenames(dir, false)
    if err != nil {
        w.errh(err)
        return
    }
    if pkg_files != nil {
        w.pkgh(dir, pkg_files)
    }
    for f in files {
        if f.is_dir() and f.name() != "testdata" {
            w.walk(filepath::join(dir, f.name()))
        }
    }
}
