// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package doc implements the “go doc” command.

// Translated from go1.27.5 src/cmd/go/internal/doc/doc.go
module doc

import bytes
import context
import flag
import fmt
import go.build
import go.token
import io
import log
import os
import os.exec
import path
import path.filepath
import strings
import cmd.go.internal.base
import cmd.go.internal.cfg
import cmd.go.internal.load
import cmd.go.internal.modload
import cmd.go.internal.search
import cmd.internal.telemetry.counter

export let cmd_doc = &base::Command {
    run: run_doc,
    usage_line: "go doc [doc flags] [package|[package.]symbol[.methodOrField]]",
    custom_flags: true,
    short: "show documentation for package or symbol",
    long: "\nDoc prints the documentation comments associated with the item identified by its\narguments (a package, const, func, type, var, method, or struct field)\nfollowed by a one-line summary of each of the first-level items \"under\"\nthat item (package-level declarations for a package, methods for a type,\netc.).\n\nDoc accepts zero, one, or two arguments.\n\nGiven no arguments, that is, when run as\n\n\tgo doc\n\nit prints the package documentation for the package in the current directory.\nIf the package is a command (package main), the exported symbols of the package\nare elided from the presentation unless the -cmd flag is provided.\n\nWhen run with one argument, the argument is treated as a Go-syntax-like\nrepresentation of the item to be documented. What the argument selects depends\non what is installed in GOROOT and GOPATH, as well as the form of the argument,\nwhich is schematically one of these:\n\n\tgo doc <pkg>\n\tgo doc <sym>[.<methodOrField>]\n\tgo doc [<pkg>.]<sym>[.<methodOrField>]\n\tgo doc [<pkg>.][<sym>.]<methodOrField>\n\nThe first item in this list matched by the argument is the one whose documentation\nis printed. (See the examples below.) However, if the argument starts with a capital\nletter it is assumed to identify a symbol or method in the current directory.\n\nFor packages, the order of scanning is determined lexically in breadth-first order.\nThat is, the package presented is the one that matches the search and is nearest\nthe root and lexically first at its level of the hierarchy. The GOROOT tree is\nalways scanned in its entirety before GOPATH.\n\nIf there is no package specified or matched, the package in the current\ndirectory is selected, so \"go doc Foo\" shows the documentation for symbol Foo in\nthe current package.\n\nThe package path must be either a qualified path or a proper suffix of a\npath. The go tool's usual package mechanism does not apply: package path\nelements like . and ... are not implemented by go doc.\n\nWhen run with two arguments, the first is a package path (full path or suffix),\nand the second is a symbol, or symbol with method or struct field:\n\n\tgo doc <pkg> <sym>[.<methodOrField>]\n\nIn all forms, when matching symbols, lower-case letters in the argument match\neither case but upper-case letters match exactly. This means that there may be\nmultiple matches of a lower-case argument in a package if different symbols have\ndifferent cases. If this occurs, documentation for all matches is printed.\n\nExamples:\n\tgo doc\n\t\tShow documentation for current package.\n\tgo doc -http\n\t\tServe HTML documentation over HTTP for the current package.\n\tgo doc Foo\n\t\tShow documentation for Foo in the current package.\n\t\t(Foo starts with a capital letter so it cannot match\n\t\ta package path.)\n\tgo doc encoding/json\n\t\tShow documentation for the encoding/json package.\n\tgo doc json\n\t\tShorthand for encoding/json.\n\tgo doc json.Number (or go doc json.number)\n\t\tShow documentation and method summary for json.Number.\n\tgo doc json.Number.Int64 (or go doc json.number.int64)\n\t\tShow documentation for json.Number's Int64 method.\n\tgo doc cmd/doc\n\t\tShow package docs for the doc command.\n\tgo doc -cmd cmd/doc\n\t\tShow package docs and exported symbols within the doc command.\n\tgo doc template.new\n\t\tShow documentation for html/template's New function.\n\t\t(html/template is lexically before text/template)\n\tgo doc text/template.new # One argument\n\t\tShow documentation for text/template's New function.\n\tgo doc text/template new # Two arguments\n\t\tShow documentation for text/template's New function.\n\n\tAt least in the current tree, these invocations all print the\n\tdocumentation for json.Decoder's Decode method:\n\n\tgo doc json.Decoder.Decode\n\tgo doc json.decoder.decode\n\tgo doc json.decode\n\tcd go/src/encoding/json; go doc decode\n\nFlags:\n\t-all\n\t\tShow all the documentation for the package.\n\t-c\n\t\tRespect case when matching symbols.\n\t-cmd\n\t\tTreat a command (package main) like a regular package.\n\t\tOtherwise package main's exported symbols are hidden\n\t\twhen showing the package's top-level documentation.\n\t-ex\n\t\tInclude executable examples.\n  \t-http\n\t\tServe HTML docs over HTTP.\n\t-short\n\t\tOne-line representation for each symbol. Cannot be\n\t\tcombined with -all.\n\t-src\n\t\tShow the full source code for the symbol. This will\n\t\tdisplay the full Go source of its declaration and\n\t\tdefinition, such as a function definition (including\n\t\tthe body), type declaration or enclosing const\n\t\tblock. The output may therefore include unexported\n\t\tdetails.\n\t-u\n\t\tShow documentation for unexported as well as exported\n\t\tsymbols, methods, and fields.\n",
}

function run_doc(ctx: context::Context, cmd: &base::Command, args: [string]) {
    log::set_flags(0)
    log::set_prefix("doc: ")
    dirs_init()
    let mutable flag_set = flag::FlagSet {}
    let err = do(ctx, os::stdout, &flag_set, args)
    if err != nil {
        log::fatal(err)
    }
}

let mutable unexported: boolean = false

let mutable match_case: boolean = false

let mutable chdir: string = ""

let mutable show_all: boolean = false

let mutable show_cmd: boolean = false

let mutable show_ex: boolean = false

let mutable show_src: boolean = false

let mutable short: boolean = false

let mutable serve_http: boolean = false

// usage is a replacement usage function for the flags package.
function usage(flag_set: &flag::FlagSet) {
    fmt::fprintf(os::stderr, "Usage of [go] doc:\n")
    fmt::fprintf(os::stderr, "\tgo doc\n")
    fmt::fprintf(os::stderr, "\tgo doc <pkg>\n")
    fmt::fprintf(os::stderr, "\tgo doc <sym>[.<methodOrField>]\n")
    fmt::fprintf(os::stderr, "\tgo doc [<pkg>.]<sym>[.<methodOrField>]\n")
    fmt::fprintf(os::stderr, "\tgo doc [<pkg>.][<sym>.]<methodOrField>\n")
    fmt::fprintf(os::stderr, "\tgo doc <pkg> <sym>[.<methodOrField>]\n")
    fmt::fprintf(os::stderr, "For more information run\n")
    fmt::fprintf(os::stderr, "\tgo help doc\n\n")
    os::exit(2)
}

// do is the workhorse, broken out of runDoc to make testing easier.
function do(ctx: context::Context, mutable writer: io::Writer, mutable flag_set: &flag::FlagSet, args: [string]) -> Error {
    let mutable err: Error = nil
    flag_set.usage = function() {
        usage(flag_set)
    }
    unexported = false
    match_case = false
    flag_set.string_var(&chdir, "C", "", "change to `dir` before running command")
    flag_set.bool_var(&unexported, "u", false, "show unexported symbols as well as exported")
    flag_set.bool_var(&match_case, "c", false, "symbol matching honors case (paths not affected)")
    flag_set.bool_var(&show_all, "all", false, "show all documentation for package")
    flag_set.bool_var(&show_ex, "ex", false, "show executable examples for symbol or package")
    flag_set.bool_var(&show_cmd, "cmd", false, "show symbols with package docs even if package is a command")
    flag_set.bool_var(&show_src, "src", false, "show source code for symbol")
    flag_set.bool_var(&short, "short", false, "one-line representation for each symbol")
    flag_set.bool_var(&serve_http, "http", false, "serve HTML docs over HTTP")
    flag_set.parse(args)
    counter::count_flags("doc/flag:", *flag_set)
    if chdir != "" {
        {
            let err = os::chdir(chdir)
            if err != nil {
                return err
            }
        }
    }
    if show_all and short {
        return fmt::errorf("cannot combine -all and -short")
    }
    if serve_http {
        if flag_set.args().length() == 0 {
            let (mod, mutable err) = run_cmd(os::environ().appending("GOWORK=off"), "go", "list", "-m")
            if err == nil and mod != "" and mod != "command-line-arguments" {
                return do_pkgsite(ctx, mod, "")
            }
            let mutable gowork: string = ""
            (gowork, err) = run_cmd(nil, "go", "env", "GOWORK")
            if err == nil and gowork != "" {
                return do_pkgsite(ctx, "", "")
            }
            return do_pkgsite(ctx, "std", "")
        }
        writer = io::discard
    }
    let mutable paths: [string] = nil
    let mutable symbol: string = ""
    let mutable method: string = ""
    dirs.reset()
    {
        let mutable i = 0
        loop {
            let (build_package, user_path, sym, more) = parse_args(ctx, flag_set, flag_set.args())
            if i > 0 and not more {
                return fail_message(paths, symbol, method)
            }
            if build_package == nil {
                return fmt::errorf("no such package: %s", user_path)
            }
            if build_package.package_public.import_path == "builtin" {
                unexported = true
            }
            (symbol, method) = parse_symbol(flag_set, sym)
            let mutable pkg = parse_package(writer, build_package, user_path)
            paths = paths.appending(pkg.pretty_path())
            defer function() {
                pkg.flush()
                let e = recover()
                if e == nil {
                    return
                }
                let (pkg_error, ok) = try_as<PackageError>(e)
                if ok {
                    err = pkg_error
                    return
                }
                panic(e)
            }()
            let mutable found: boolean = false
            when {
                symbol == "" => {
                    pkg.package_doc()
                    found = true
                }
                method == "" => {
                    if pkg.symbol_doc(symbol) {
                        found = true
                    }
                }
                pkg.print_method_doc(symbol, method) => {
                    found = true
                }
                pkg.print_field_doc(symbol, method) => {
                    found = true
                }
            }
            if found {
                if serve_http {
                    let (path, fragment, err) = object_path(user_path, pkg, symbol, method)
                    if err != nil {
                        return err
                    }
                    return do_pkgsite(ctx, path, fragment)
                }
                return nil
            }
            i += 1
        }
    }
}

function run_cmd(env: [string], cmdline: [string]...) -> (string, Error) {
    let mutable stdout = strings::Builder {}
    let mutable stderr = strings::Builder {}
    let mutable cmd = exec::command(cmdline[0], cmdline[1..]...)
    cmd.env = env
    cmd.stdout = &stdout
    cmd.stderr = &stderr
    {
        let err = cmd.run()
        if err != nil {
            return ("", fmt::errorf("go doc: %s: %v\n%s\n", strings::join(cmdline, " "), err, stderr.string()))
        }
    }
    return (strings::trim_space(stdout.string()), nil)
}

// returns a path followed by a fragment (or an error)
function object_path(user_path: string, pkg: &Package, symbol: string, method: string) -> (string, string, Error) {
    let mutable err: Error = nil
    let mutable path = pkg.build.package_public.import_path
    if path == "." {
        (path, err) = run_cmd(nil, "go", "list", user_path)
        if err != nil {
            return ("", "", err)
        }
    }
    let mutable object = symbol
    if symbol != "" and method != "" {
        object = symbol + "." + method
    }
    return (path, object, nil)
}

// fail_message creates a nicely formatted error message when there is no result to show.
function fail_message(paths: [string], symbol: string, method: string) -> Error {
    let mutable b = bytes::Buffer {}
    if paths.length() > 1 {
        b.write_string("s")
    }
    b.write_string(" ")
    for (i, path) in paths {
        if i > 0 {
            b.write_string(", ")
        }
        b.write_string(path)
    }
    if method == "" {
        return fmt::errorf("no symbol %s in package%s", symbol, &b)
    }
    return fmt::errorf("no method or field %s.%s in package%s", symbol, method, &b)
}

// parse_args analyzes the arguments (if any) and returns the package
// it represents, the part of the argument the user used to identify
// the path (or "" if it's the current package) and the symbol
// (possibly with a .method) within that package.
// parseSymbol is used to analyze the symbol itself.
// The boolean final argument reports whether it is possible that
// there may be more directories worth looking at. It will only
// be true if the package path is a partial match for some directory
// and there may be more matches. For example, if the argument
// is rand.Float64, we must scan both crypto/rand and math/rand
// to find the symbol, and the first call will return crypto/rand, true.
function parse_args(ctx: context::Context, flag_set: &flag::FlagSet, args: [string]) -> (&load::Package, string, string, boolean) {
    let mutable pkg: &load::Package = nil
    let (wd, err) = os::getwd()
    if err != nil {
        log::fatal(err)
    }
    let mutable loader = modload::new_loader()
    if test_gopath {
        loader = modload::new_disabled_state()
    }
    if args.length() > 0 and strings::index(args[0], "@") >= 0 {
        loader.force_use_modules = true
        loader.root_mode = modload::NO_ROOT
        modload::init(loader)
    } else if loader.will_be_enabled() {
        loader.init_workfile()
        modload::init(loader)
        modload::load_mod_file(loader, context::todo())
    }
    if args.length() == 0 {
        return (must_load_package(ctx, loader, wd), "", "", false)
    }
    let mutable arg = args[0]
    let mutable version: string = ""
    {
        let i = strings::index(arg, "@")
        if i >= 0 {
            (arg, version) = (arg[..<i], arg[i + 1..])
        }
    }
    if is_dot_slash(arg) {
        arg = filepath::join(wd, arg)
    }
    if version != "" and (build::is_local_import(filepath::to_slash(arg)) or filepath::is_abs(arg)) {
        log::fatal("cannot use @version with local or absolute paths")
    }
    let import_pkg = function(p: string) -> (&load::Package, Error) {
        if version != "" {
            return load_versioned(ctx, loader, p, version)
        }
        return load_package(ctx, loader, p)
    }
    when args.length() is {
        1 => {
        }
        2 => {
            let (mutable pkg, mutable err) = import_pkg(arg)
            if err == nil {
                return (pkg, arg, args[1], false)
            }
            {
                let (p, find_err, ok) = find_package(arg, import_pkg)
                if ok {
                    pkg = p
                    return (pkg, arg, args[1], true)
                } else if find_err != nil {
                    err = find_err
                }
            }
            if version != "" {
                log::fatal(err)
            }
            return (nil, arg, args[1], false)
        }
        _ => {
            usage(flag_set)
        }
    }
    let mutable import_err: Error = nil
    if filepath::is_abs(arg) {
        (pkg, import_err) = load_package(ctx, loader, arg)
        if import_err == nil {
            return (pkg, arg, "", false)
        }
    } else {
        (pkg, import_err) = import_pkg(arg)
        if import_err == nil {
            return (pkg, arg, "", false)
        }
    }
    if not strings::contains_any(arg, "/\\") and token::is_exported(arg) {
        let (pkg, err) = load_package(ctx, loader, ".")
        if err == nil {
            return (pkg, "", arg, false)
        }
    }
    let slash = strings::last_index(arg, "/")
    let mutable period: integer = 0
    {
        let mutable start = slash + 1
        while start < arg.length() {
            period = strings::index(arg[start..], ".")
            let mutable symbol = ""
            if period < 0 {
                period = arg.length()
            } else {
                period += start
                symbol = arg[period + 1..]
            }
            let (pkg, err) = load_package(ctx, loader, arg[0..<period])
            if err == nil {
                return (pkg, arg[0..<period], symbol, false)
            }
            let pkg_name = arg[..<period]
            {
                let (pkg, _, ok) = find_package(pkg_name, import_pkg)
                if ok {
                    return (pkg, arg[0..<period], symbol, true)
                }
            }
            dirs.reset()
            start = period + 1
        }
    }
    if slash < 0 and not is_dot_slash(arg) and not filepath::is_abs(arg) {
        {
            let (pkg_path, v, ok) = infer_version(arg)
            if ok {
                if version == "" {
                    version = v
                }
                let (pkg, err) = load_versioned(ctx, loader, pkg_path, version)
                if err == nil {
                    return (pkg, pkg_path, "", false)
                }
            }
        }
    }
    if version != "" {
        if import_err != nil {
            log::fatal(import_err)
        }
        log::fatalf("no such package %q at version %q", arg, version)
    }
    if slash >= 0 {
        let import_err_str = import_err.error()
        if strings::contains(import_err_str, arg[..<period]) {
            log::fatal(import_err_str)
        } else {
            log::fatalf("no such package %s: %s", arg[..<period], import_err_str)
        }
    }
    return (must_load_package(ctx, loader, wd), "", arg, false)
}

// find_package returns the first successfully imported package matching the query pkg.
// It updates dirs.offset to the candidate's nextOffset so that subsequent searches
// work across retry loops.
// (pkg, nil, true)  => imported a package
// (nil, err, false) => all imports failed (along with last error)
// (nil, nil, false) => no matching packages
function find_package(pkg: string, import_pkg: (string) -> (&load::Package, Error)) -> (&load::Package, Error, boolean) {
    let mutable last_err: Error = nil
    for m in matching_packages(pkg) {
        let (p, err) = import_pkg(m.import_path)
        if err == nil {
            dirs.offset = m.next_offset
            return (p, nil, true)
        }
        last_err = err
    }
    return (nil, last_err, false)
}

struct PackageMatch {
    import_path: string,
    next_offset: integer,
}

function matching_packages(mutable pkg: string) -> [PackageMatch] {
    if filepath::is_abs(pkg) {
        if dirs.offset == 0 {
            dirs.offset = -1
            return [PackageMatch { import_path: pkg, next_offset: -1 }]
        }
        return nil
    }
    if pkg == "" or token::is_exported(pkg) {
        return nil
    }
    pkg = path::clean(pkg)
    let pkg_suffix = "/" + pkg
    let defer_internal = not has_path_element(pkg, "internal")
    let mutable matches: [PackageMatch] = nil
    let mutable non_internal: [PackageMatch] = nil
    let mutable internal: [PackageMatch] = nil
    loop {
        let (d, ok) = dirs.next()
        if not ok {
            break
        }
        if d.import_path != pkg and not strings::has_suffix(d.import_path, pkg_suffix) {
            continue
        }
        let m = PackageMatch { import_path: d.import_path, next_offset: dirs.offset }
        if not defer_internal {
            matches = matches.appending(m)
        } else if has_path_element(d.import_path, "internal") {
            internal = internal.appending(m)
        } else {
            non_internal = non_internal.appending(m)
        }
    }
    if not defer_internal {
        return matches
    }
    if non_internal.length() == 0 {
        return internal
    }
    non_internal[non_internal.length() - 1].next_offset = dirs.offset
    return non_internal.extend(internal)
}

function load_package(ctx: context::Context, loader: &modload::Loader, pattern: string) -> (&load::Package, Error) {
    if not search::new_match(pattern).is_literal() {
        return (nil, fmt::errorf("pattern %q does not specify a single package", pattern))
    }
    let pkg_opts = load::PackageOpts { ignore_imports: true, suppress_build_info: true, suppress_embed_files: true }
    let pkgs = load::packages_and_errors(loader, ctx, pkg_opts, [pattern])
    if pkgs.length() != 1 {
        return (nil, fmt::errorf("path %q matched multiple packages", pattern))
    }
    let p = pkgs[0]
    if p.package_public.error != nil {
        return (nil, p.package_public.error)
    }
    return (p, nil)
}

function must_load_package(ctx: context::Context, loader: &modload::Loader, dir: string) -> &load::Package {
    let (pkg, err) = load_package(ctx, loader, dir)
    if err != nil {
        log::fatal(err)
    }
    return pkg
}

// dot_paths lists all the dotted paths legal on Unix-like and
// Windows-like file systems. We check them all, as the chance
// of error is minute and even on Windows people will use ./
// sometimes.
let dot_paths = ["./", "../", ".\\", "..\\"]

// is_dot_slash reports whether the path begins with a reference
// to the local . or .. directory.
function is_dot_slash(arg: string) -> boolean {
    if arg == "." or arg == ".." {
        return true
    }
    for dot_path in dot_paths {
        if strings::has_prefix(arg, dot_path) {
            return true
        }
    }
    return false
}

// parse_symbol breaks str apart into a symbol and method.
// Both may be missing or the method may be missing.
// If present, each must be a valid Go identifier.
function parse_symbol(flag_set: &flag::FlagSet, str: string) -> (string, string) {
    let mutable symbol: string = ""
    let mutable method: string = ""
    if str == "" {
        return (symbol, method)
    }
    let elem = strings::split(str, ".")
    when elem.length() is {
        1 => {
        }
        2 => {
            method = elem[1]
        }
        _ => {
            log::printf("too many periods in symbol specification")
            usage(flag_set)
        }
    }
    symbol = elem[0]
    return (symbol, method)
}

// is_exported reports whether the name is an exported identifier.
// If the unexported flag (-u) is true, isExported returns true because
// it means that we treat the name as if it is exported.
function is_exported(name: string) -> boolean {
    return unexported or token::is_exported(name)
}

function has_path_element(p: string, elem: string) -> boolean {
    for part in strings::split_seq(path::clean(p), "/") {
        if part == elem {
            return true
        }
    }
    return false
}

// split_gopath splits $GOPATH into a list of roots.
function split_gopath() -> [string] {
    return filepath::split_list(cfg::build_context.gopath)
}
