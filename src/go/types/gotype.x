// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore
// Build this command explicitly: go build gotype.go
// 
// The gotype command, like the front-end of a Go compiler, parses and
// type-checks a single Go package. Errors are reported if the analysis
// fails; otherwise gotype is quiet (unless -v is set).
// 
// Without a list of paths, gotype reads from standard input, which
// must provide a single Go source file defining a complete package.
// 
// With a single directory argument, gotype checks the Go files in
// that directory, comprising a single package. Use -t to include the
// (in-package) _test.go files. Use -x to type check only external
// test files.
// 
// Otherwise, each path must be the filename of a Go file belonging
// to the same package.
// 
// Imports are processed by importing directly from the source of
// imported packages (default), or by importing from compiled and
// installed packages (by setting -c to the respective compiler).
// 
// The -c flag must be set to a compiler ("gc", "gccgo") when type-
// checking packages containing imports with relative import paths
// (import "./mypkg") because the source importer cannot know which
// files to include for such packages.
// 
// Usage:
// 
// gotype [flags] [path...]
// 
// The flags are:
// 
// -t
// include local test files in a directory (ignored if -x is provided)
// -x
// consider only external test files in a directory
// -e
// report all errors (not just the first 10)
// -v
// verbose mode
// -c
// compiler used for installed packages (gc, gccgo, or source); default: source
// 
// Flags controlling additional output:
// 
// -ast
// print AST
// -trace
// print parse trace
// -comments
// parse comments (ignored unless -ast or -trace is provided)
// -panic
// panic on first error
// 
// Examples:
// 
// To check the files a.go, b.go, and c.go:
// 
// gotype a.go b.go c.go
// 
// To check an entire package including (in-package) tests in the directory dir and print the processed files:
// 
// gotype -t -v dir
// 
// To check the external test package (if any) in the current directory, based on installed packages compiled with
// cmd/compile:
// 
// gotype -c=gc -x .
// 
// To verify the output of a pipe:
// 
// echo "package foo" | gotype
// 

// Translated from go1.27.5 src/go/types/gotype.go
module main

import flag
import fmt
import go.ast
import go.build
import go.importer
import go.parser
import go.scanner
import go.token
import go.types
import io
import os
import path.filepath
import sync
import time

// main operation modes
let test_files = flag::bool_val("t", false, "include in-package test files in a directory")

let xtest_files = flag::bool_val("x", false, "consider only external test files in a directory")

let all_errors = flag::bool_val("e", false, "report all errors, not just the first 10")

let verbose = flag::bool_val("v", false, "verbose mode")

let compiler = flag::string_val("c", "source", "compiler used for installed packages (gc, gccgo, or source)")

// additional output control
let print_ast = flag::bool_val("ast", false, "print AST")

let print_trace = flag::bool_val("trace", false, "print parse trace")

let parse_comments = flag::bool_val("comments", false, "parse comments (ignored unless -ast or -trace is provided)")

let panic_on_error = flag::bool_val("panic", false, "panic on first error")

let fset = token::new_file_set()

let error_count = 0

let sequential = false

let mutable parser_mode: parser::Mode

function init_parser_mode() {
    parser_mode = parser::SKIP_OBJECT_RESOLUTION
    if *all_errors {
        parser_mode |= parser::ALL_ERRORS
    }
    if *print_ast {
        sequential = true
    }
    if *print_trace {
        parser_mode |= parser::TRACE
        sequential = true
    }
    if *parse_comments and (*print_ast or *print_trace) {
        parser_mode |= parser::PARSE_COMMENTS
    }
}

const USAGE_STRING = "usage: gotype [flags] [path ...]\n\nThe gotype command, like the front-end of a Go compiler, parses and\ntype-checks a single Go package. Errors are reported if the analysis\nfails; otherwise gotype is quiet (unless -v is set).\n\nWithout a list of paths, gotype reads from standard input, which\nmust provide a single Go source file defining a complete package.\n\nWith a single directory argument, gotype checks the Go files in\nthat directory, comprising a single package. Use -t to include the\n(in-package) _test.go files. Use -x to type check only external\ntest files.\n\nOtherwise, each path must be the filename of a Go file belonging\nto the same package.\n\nImports are processed by importing directly from the source of\nimported packages (default), or by importing from compiled and\ninstalled packages (by setting -c to the respective compiler).\n\nThe -c flag must be set to a compiler (\"gc\", \"gccgo\") when type-\nchecking packages containing imports with relative import paths\n(import \"./mypkg\") because the source importer cannot know which\nfiles to include for such packages.\n"

function usage() {
    fmt::fprintln(os::stderr, USAGE_STRING)
    flag::print_defaults()
    os::exit(2)
}

function report(err: Error) {
    if *panic_on_error {
        panic(err)
    }
    scanner::print_error(os::stderr, err)
    {
        let (list, ok) = try_as<scanner::ErrorList>(err)
        if ok {
            error_count += list.length()
            return
        }
    }
    error_count += 1
}

// parse may be called concurrently.
function parse(filename: string, src: any) -> (&ast::File, Error) {
    if *verbose {
        fmt::println(filename)
    }
    let (file, err) = parser::parse_file(fset, filename, src, parser_mode)
    if *print_ast {
        ast::print(fset, file)
    }
    return (file, err)
}

function parse_stdin() -> (&ast::File, Error) {
    let (src, err) = io::read_all(os::stdin)
    if err != nil {
        return (nil, err)
    }
    return parse("<standard input>", src)
}

function parse_files(dir: string, filenames: [string]) -> ([&ast::File], Error) {
    let mutable files = ([&ast::File])::with_length(filenames.length())
    let mutable errors = ([Error])::with_length(filenames.length())
    let mutable wg = sync::WaitGroup {}
    for (i, filename) in filenames {
        wg.add(1)
        concurrently { function(i: integer, filepath: string) {
            defer wg.done()
            (files[i], errors[i]) = parse(filepath, nil)
        }(i, filepath::join(dir, filename)) }
        if sequential {
            wg.wait()
        }
    }
    wg.wait()
    let mutable first: Error = nil
    for err in errors {
        if err != nil {
            first = err
            let mutable i = 0
            for f in files {
                if f != nil {
                    files[i] = f
                    i += 1
                }
            }
            files = files[..<i]
            break
        }
    }
    return (files, first)
}

function parse_dir(dir: string) -> ([&ast::File], Error) {
    let mutable ctxt = build::default
    let (pkginfo, err) = ctxt.import_dir(dir, 0)
    {
        let (_, nogo) = try_as<&build::NoGoError>(err)
        if err != nil and not nogo {
            return (nil, err)
        }
    }
    if *xtest_files {
        return parse_files(dir, pkginfo.x_test_go_files)
    }
    let mutable filenames = pkginfo.go_files.extend(pkginfo.cgo_files)
    if *test_files {
        filenames = filenames.extend(pkginfo.test_go_files)
    }
    return parse_files(dir, filenames)
}

function get_pkg_files(args: [string]) -> ([&ast::File], Error) {
    if args.length() == 0 {
        let (file, err) = parse_stdin()
        if err != nil {
            return (nil, err)
        }
        return ([file], nil)
    }
    if args.length() == 1 {
        let path = args[0]
        let (info, err) = os::stat(path)
        if err != nil {
            return (nil, err)
        }
        if info.is_dir() {
            return parse_dir(path)
        }
    }
    return parse_files("", args)
}

function check_pkg_files(files: [&ast::File]) {
    struct Bailout {}
    let conf = types::Config {
        fake_import_c: true,
        error: function(err: Error) {
            if not (*all_errors) and error_count >= 10 {
                panic(Bailout {})
            }
            report(err)
        },
        importer: importer::for_compiler(fset, *compiler, nil),
        sizes: types::sizes_for(build::default.compiler, build::default.goarch),
    }
    defer function() {
        {
            let p = recover()
            when p is {
                nil | Bailout => {
                }
                _ => {
                    panic(p)
                }
            }
        }
    }()
    const PATH = "pkg"
    conf.check(PATH, fset, files, nil)
}

function print_stats(d: time::Duration) {
    let mutable file_count = 0
    let mutable line_count = 0
    fset.iterate(function(mutable f: &token::File) -> boolean {
        file_count += 1
        line_count += f.line_count()
        return true
    })
    fmt::printf("%s (%d files, %d lines, %d lines/s)\n", d, file_count, line_count, ((line_count as float) / d.seconds()) as int64)
}

function main() {
    flag::usage = usage
    flag::parse()
    init_parser_mode()
    let start = time::now()
    let (files, err) = get_pkg_files(flag::args())
    if err != nil {
        report(err)
    }
    check_pkg_files(files)
    if error_count > 0 {
        os::exit(2)
    }
    if *verbose {
        print_stats(time::since(start))
    }
}
