// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package srcimporter implements importing directly
// from source files rather than installed packages.

// X 0.0.1 — src/go/internal/srcimporter/srcimporter.x
module srcimporter

import fmt
import go.ast
import go.build
import go.parser
import go.token
import go.types
import io
import os
import os.exec
import path.filepath
import runtime
import strings
import sync
import unsafe as _

// An Importer provides the context for importing packages from source code.
export struct Importer {
    ctxt: &build::Context,
    fset: &token::FileSet,
    sizes: types::Sizes,
    packages: {string: &types::Package},
}

//x:linkname new go/internal/srcimporter.New
// new returns a new Importer for the given context, file set, and map
// of packages. The context is used to resolve import paths to package paths,
// and identifying the files belonging to the package. If the context provides
// non-nil file system functions, they are used instead of the regular package
// os functions. The file set is used to track position information of package
// files; and imported packages are added to the packages map.
export function new(ctxt: &build::Context, fset: &token::FileSet, packages: {string: &types::Package}) -> &Importer {
    return &Importer { ctxt: ctxt, fset: fset, sizes: types::sizes_for(ctxt.compiler, ctxt.goarch), packages: packages }
}

// Importing is a sentinel taking the place in Importer.packages
// for a package that is in the process of being imported.
let mutable importing: types::Package

// Import(path) is a shortcut for ImportFrom(path, ".", 0).
export function (mutable p: &Importer).import(path: string) -> (&types::Package, Error) {
    return p.import_from(path, ".", 0)
}

// Importer.import_from imports the package with the given import path resolved from the given srcDir,
// adds the new package to the set of packages maintained by the importer, and returns the
// package. Package path resolution and file system operations are controlled by the context
// maintained with the importer. The import mode must be zero but is otherwise ignored.
// Packages that are not comprised entirely of pure Go files may fail to import because the
// type checker may not be able to determine all exported entities (e.g. due to cgo dependencies).
export function (mutable p: &Importer).import_from(path: string, mutable src_dir: string, mode: types::ImportMode) -> (&types::Package, Error) {
    if mode != 0 {
        panic("non-zero import mode")
    }
    {
        let (abs, err) = p.abs_path(src_dir)
        if err == nil {
            src_dir = abs
        }
    }
    let (bp, mutable err) = p.ctxt.import(path, src_dir, 0)
    if err != nil {
        return (nil, err)
    }
    if bp.import_path == "unsafe" {
        return (types::unsafe, nil)
    }
    let mutable pkg = p.packages[bp.import_path]
    if pkg != nil {
        if pkg == &importing {
            return (nil, fmt::errorf("import cycle through package %q", bp.import_path))
        }
        if not pkg.complete() {
            return (pkg, fmt::errorf("reimported partially imported package %q", bp.import_path))
        }
        return (pkg, nil)
    }
    p.packages[bp.import_path] = &importing
    defer function() {
        if p.packages[bp.import_path] == &importing {
            p.packages[bp.import_path] = nil
        }
    }()
    let mutable filenames: [string] = nil
    filenames = filenames.extend(bp.go_files)
    filenames = filenames.extend(bp.cgo_files)
    let (mutable files, _re_0_1) = p.parse_files(bp.dir, filenames)
    err = _re_0_1
    if err != nil {
        return (nil, err)
    }
    let mutable first_hard_err: Error = nil
    let mutable conf = types::Config {
        ignore_func_bodies: true,
        error: function(err: Error) {
            if first_hard_err == nil and not (assert_as<types::ErrorValue>(err)).soft {
                first_hard_err = err
            }
        },
        importer: p,
        sizes: p.sizes,
    }
    if bp.cgo_files.length() > 0 {
        if p.ctxt.open_file != nil {
            conf.fake_import_c = true
        } else {
            set_uses_cgo(&conf)
            let (file, err) = p.cgo(bp)
            if err != nil {
                return (nil, fmt::errorf("error processing cgo for package %q: %w", bp.import_path, err))
            }
            files = files.appending(file)
        }
    }
    (pkg, err) = conf.check(bp.import_path, p.fset, files, nil)
    if err != nil {
        if first_hard_err != nil {
            pkg = nil
            err = first_hard_err
        }
        return (pkg, fmt::errorf("type-checking package %q failed (%v)", bp.import_path, err))
    }
    if first_hard_err != nil {
        panic("package is not safe yet no error was returned")
    }
    p.packages[bp.import_path] = pkg
    return (pkg, nil)
}

function (mutable p: &Importer).parse_files(dir: string, filenames: [string]) -> ([&ast::File], Error) {
    let mutable open = p.ctxt.open_file
    if open == nil {
        open = function(name: string) -> (io::ReadCloser, Error) {
            return os::open(name)
        }
    }
    let mutable files = ([&ast::File])::with_length(filenames.length())
    let mutable errors = ([Error])::with_length(filenames.length())
    let mutable wg = sync::WaitGroup {}
    wg.add(filenames.length())
    for (i, filename) in filenames {
        concurrently { function(i: integer, filepath: string) {
            defer wg.done()
            let (src, err) = open(filepath)
            if err != nil {
                errors[i] = err
                return
            }
            (files[i], errors[i]) = parser::parse_file(p.fset, filepath, src, parser::SKIP_OBJECT_RESOLUTION)
            src.close()
        }(i, p.join_path(dir, filename)) }
    }
    wg.wait()
    for err in errors {
        if err != nil {
            return (nil, err)
        }
    }
    return (files, nil)
}

function (p: &Importer).cgo(bp: &build::Package) -> (&ast::File, Error) {
    let (tmpdir, err) = os::mkdir_temp("", "srcimporter")
    if err != nil {
        return (nil, err)
    }
    defer os::remove_all(tmpdir)
    let mutable go_cmd = "x"
    if runtime::GOOS == "windows" {
        go_cmd = "x.exe"
    }
    if p.ctxt.goroot != "" {
        go_cmd = filepath::join(p.ctxt.goroot, "bin", go_cmd)
    }
    let mutable args = [go_cmd, "tool", "cgo", "-objdir", tmpdir]
    if bp.goroot {
        when bp.import_path is {
            "runtime/cgo" => {
                args = args.appending_all(["-import_runtime_cgo=false", "-import_syscall=false"])
            }
            "runtime/race" => {
                args = args.appending("-import_syscall=false")
            }
        }
    }
    args = args.appending("--")
    args = args.extend(strings::fields(os::getenv("CGO_CPPFLAGS")))
    args = args.extend(bp.cgo_cppflags)
    if bp.cgo_pkg_config.length() > 0 {
        let mutable cmd = exec::command("pkg-config", ([string]) { "--cflags" }.extend(bp.cgo_pkg_config)...)
        let (out, err) = cmd.output()
        if err != nil {
            return (nil, fmt::errorf("pkg-config --cflags: %w", err))
        }
        args = args.extend(strings::fields(out as string))
    }
    args = args.appending_all(["-I", tmpdir])
    args = args.extend(strings::fields(os::getenv("CGO_CFLAGS")))
    args = args.extend(bp.cgo_cflags)
    args = args.extend(bp.cgo_files)
    let mutable cmd = exec::command(args[0], args[1..]...)
    cmd.dir = bp.dir
    {
        let err = cmd.run()
        if err != nil {
            return (nil, fmt::errorf("go tool cgo: %w", err))
        }
    }
    return parser::parse_file(p.fset, filepath::join(tmpdir, "_cgo_gotypes.go"), nil, parser::SKIP_OBJECT_RESOLUTION)
}

function (p: &Importer).abs_path(path: string) -> (string, Error) {
    return filepath::abs(path)
}

function (p: &Importer).is_abs_path(path: string) -> boolean {
    {
        let f = p.ctxt.is_abs_path
        if f != nil {
            return f(path)
        }
    }
    return filepath::is_abs(path)
}

function (p: &Importer).join_path(elem: [string]...) -> string {
    {
        let f = p.ctxt.join_path
        if f != nil {
            return f(elem...)
        }
    }
    return filepath::join(elem...)
}

//x:linkname set_uses_cgo go/types.srcimporter_setUsesCgo
extern function set_uses_cgo(conf: &types::Config)
