// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Cgo; see doc.go for an overview.
// TODO(rsc):
//	Emit correct line number annotations.
//	Make gc understand the annotations.

// X 0.0.1 — src/cmd/cgo/main.x
module main

import flag
import fmt
import go.ast
import go.printer
import go.token
import internal.buildcfg
import io
import maps
import os
import path.filepath
import reflect
import runtime
import sort
import strings
import sync
import cmd.internal.edit
import cmd.internal.hash
import cmd.internal.objabi
import cmd.internal.par
import cmd.internal.telemetry.counter

// A Package collects information about the package we're going to write.
export struct Package {
    export package_name: string,
    export package_path: string,
    export ptr_size: int64,
    export int_size: int64,
    export gcc_options: [string],
    export gcc_is_clang: boolean,
    export ld_flags: [string],
    export written: {string: boolean},
    export name: {string: &Name},
    export exp_func: [&ExpFunc],
    export decl: [ast::Decl],
    export go_files: [string],
    export gcc_files: [string],
    export preamble: string,
    no_callbacks: {string: boolean},
    no_escapes: {string: boolean},
}

// A typedefInfo is an element on Package.typedefList: a typedef name
// and the position where it was required.
struct TypedefInfo {
    typedef: string,
    pos: token::Pos,
}

// A File collects information about a single Go input file.
export struct File {
    export ast: &ast::File,
    export comments: [&ast::CommentGroup],
    export package: string,
    export preamble: string,
    export ref: [&Ref],
    export calls: [&Call],
    export exp_func: [&ExpFunc],
    export name: {string: &Name},
    export name_pos: {&Name: token::Pos},
    export no_callbacks: {string: boolean},
    export no_escapes: {string: boolean},
    export edit: &edit::Buffer,
    debugs: [&Debug],
}

function (f: &File).offset(p: token::Pos) -> integer {
    return fset.position(p).offset
}

function name_keys(m: {string: &Name}) -> [string] {
    let mutable ks = ([string])::with_capacity(m.length())
    for k in m.keys() {
        ks = ks.appending(k)
    }
    sort::strings(ks)
    return ks
}

// A Call refers to a call of a C.xxx function in the AST.
export struct Call {
    export call: &ast::CallExpr,
    export deferred: boolean,
    export done: boolean,
}

// A Ref refers to an expression of the form C.xxx in the AST.
export struct Ref {
    export name: &Name,
    export expr: &ast::Expr,
    export context: AstContext,
    export done: boolean,
}

export function (r: &Ref).pos() -> token::Pos {
    return (*r.expr).pos()
}

let name_kinds = ["iconst", "fconst", "sconst", "type", "var", "fpvar", "func", "macro", "not-type"]

// A Name collects information about C.xxx.
export struct Name {
    export go: string,
    export mangle: string,
    export c: string,
    export define: string,
    export kind: string,
    export type: &Type,
    export func_type: &FuncType,
    export add_error: boolean,
    export const: string,
}

// Name.is_var reports whether Kind is either "var" or "fpvar"
export function (n: &Name).is_var() -> boolean {
    return n.kind == "var" or n.kind == "fpvar"
}

// Name.is_const reports whether Kind is either "iconst", "fconst" or "sconst"
export function (n: &Name).is_const() -> boolean {
    return strings::has_suffix(n.kind, "const")
}

// An ExpFunc is an exported function, callable from C.
// Such functions are identified in the Go input file
// by doc comments containing the line //export ExpName
export struct ExpFunc {
    export func: &ast::FuncDecl,
    export exp_name: string,
    export doc: string,
}

// A TypeRepr contains the string representation of a type.
export struct TypeRepr {
    export repr: string,
    export format_args: [any],
}

// A Type collects information about a type in both the C and Go worlds.
export struct Type {
    export size: int64,
    export align: int64,
    export c: &TypeRepr,
    export go: ast::Expr,
    export enum_values: {string: int64},
    export typedef: string,
    export bad_pointer: boolean,
}

function (t: &Type).fuzzy_match(t2: &Type) -> boolean {
    if t == nil or t2 == nil {
        return false
    }
    return t.size == t2.size and t.align == t2.align
}

// A FuncType collects information about a function type in both the C and Go worlds.
export struct FuncType {
    export params: [&Type],
    export result: &Type,
    export go: &ast::FuncType,
}

function (mutable t: &FuncType).fuzzy_match(t2: &FuncType) -> boolean {
    if t == nil or t2 == nil {
        return false
    }
    if not t.result.fuzzy_match(t2.result) {
        return false
    }
    if t.params.length() != t2.params.length() {
        return false
    }
    for i in 0..<t.params.length() {
        if not t.params[i].fuzzy_match(t2.params[i]) {
            return false
        }
    }
    return true
}

function usage() {
    fmt::fprint(os::stderr, "usage: cgo -- [compiler options] file.go ...\n")
    flag::print_defaults()
    os::exit(2)
}

let ptr_size_map: {string: int64} = {
    "386": 4,
    "alpha": 8,
    "amd64": 8,
    "arm": 4,
    "arm64": 8,
    "loong64": 8,
    "m68k": 4,
    "mips": 4,
    "mipsle": 4,
    "mips64": 8,
    "mips64le": 8,
    "nios2": 4,
    "ppc": 4,
    "ppc64": 8,
    "ppc64le": 8,
    "riscv": 4,
    "riscv64": 8,
    "s390": 4,
    "s390x": 8,
    "sh": 4,
    "shbe": 4,
    "sparc": 4,
    "sparc64": 8,
}

let int_size_map: {string: int64} = {
    "386": 4,
    "alpha": 8,
    "amd64": 8,
    "arm": 4,
    "arm64": 8,
    "loong64": 8,
    "m68k": 4,
    "mips": 4,
    "mipsle": 4,
    "mips64": 8,
    "mips64le": 8,
    "nios2": 4,
    "ppc": 4,
    "ppc64": 8,
    "ppc64le": 8,
    "riscv": 4,
    "riscv64": 8,
    "s390": 4,
    "s390x": 8,
    "sh": 4,
    "shbe": 4,
    "sparc": 4,
    "sparc64": 8,
}

let mutable c_prefix: string

let mutable fset = token::new_file_set()

let dynobj = flag::string_val("dynimport", "", "if non-empty, print dynamic import data for that file")

let dynout = flag::string_val("dynout", "", "write -dynimport output to this file")

let dynpackage = flag::string_val("dynpackage", "main", "set Go package for -dynimport output")

let dynlinker = flag::bool_val("dynlinker", false, "record dynamic linker information in -dynimport mode")

// This flag is for bootstrapping a new Go implementation,
// to generate Go types that match the data layout and
// constant values used in the host's C libraries and system calls.
let godefs = flag::bool_val("godefs", false, "for bootstrap: write Go definitions for C file to standard output")

let src_dir = flag::string_val("srcdir", "", "source directory")

let mutable obj_dir = flag::string_val("objdir", "", "object directory")

let import_path = flag::string_val("importpath", "", "import path of package being built (for comments in generated files)")

let export_header = flag::string_val("exportheader", "", "where to write export header if any exported functions")

let ldflags = flag::string_val("ldflags", "", "flags to pass to C linker")

let gccgo = flag::bool_val("gccgo", false, "generate files for use with gccgo")

let gccgoprefix = flag::string_val("gccgoprefix", "", "-fgo-prefix option used with gccgo")

let gccgopkgpath = flag::string_val("gccgopkgpath", "", "-fgo-pkgpath option used with gccgo")

let mutable gccgo_mangler: (string) -> string

let gccgo_define_cgo_incomplete = flag::bool_val("gccgo_define_cgoincomplete", false, "define cgo.Incomplete for older gccgo/GoLLVM")

let import_runtime_cgo = flag::bool_val("import_runtime_cgo", true, "import runtime/cgo in generated code")

let import_syscall = flag::bool_val("import_syscall", true, "import syscall in generated code")

let trimpath = flag::string_val("trimpath", "", "applies supplied rewrites or trims prefixes to recorded source file paths")

let mutable goarch: string

let mutable goos: string

let mutable gomips: string

let mutable gomips64: string

let mutable gcc_base_cmd: [string]

function main() {
    counter::open()
    objabi::add_version_flag()
    objabi::flagparse(usage)
    counter::inc("cgo/invocations")
    counter::count_flags("cgo/flag:", *flag::command_line)
    if *gccgo_define_cgo_incomplete {
        if not (*gccgo) {
            fmt::fprintf(os::stderr, "cgo: -gccgo_define_cgoincomplete without -gccgo\n")
            os::exit(2)
        }
        incomplete = "_cgopackage_Incomplete"
    }
    if *dynobj != "" {
        dynimport(*dynobj)
        return
    }
    if *godefs {
        conf.mode &= ~(printer::SOURCE_POS as printer::Mode)
    }
    if *obj_dir == "" {
        *obj_dir = "_obj"
    }
    let args = flag::args()
    if args.length() < 1 {
        usage()
    }
    let mutable i: integer = 0
    {
        i = args.length()
        while i > 0 {
            if not strings::has_suffix(args[i - 1], ".go") {
                break
            }
            i -= 1
        }
    }
    if i == args.length() {
        usage()
    }
    let os_args = ([string])::with_length(os::args.length())
    os_args.copy_from(os::args[..])
    let mutable go_files = args[i..]
    for arg in args[..<i] {
        if arg == "-fsanitize=thread" {
            tsan_prolog = YES_TSAN_PROLOG
        }
        if arg == "-fsanitize=memory" {
            msan_prolog = YES_MSAN_PROLOG
        }
    }
    let mutable p = new_package(args[..<i])
    let mutable err: Error = nil
    (gcc_base_cmd, err) = check_gcc_base_cmd()
    if err != nil {
        fatalf("%v", err)
        os::exit(2)
    }
    if *ldflags != "" {
        let (args, err) = split_quoted(*ldflags)
        if err != nil {
            fatalf("bad -ldflags option: %q (%s)", *ldflags, err)
        }
        p.add_to_flag("LDFLAGS", args)
    }
    {
        let env_flags = os::getenv("CGO_LDFLAGS")
        if env_flags != "" {
            let (args, err) = split_quoted(env_flags)
            if err != nil {
                fatalf("bad CGO_LDFLAGS: %q (%s)", env_flags, err)
            }
            p.add_to_flag("LDFLAGS", args)
        }
    }
    let h = hash::new32()
    io::write_string(h, *import_path)
    let mutable once = sync::Once {}
    let mutable q = par::new_queue(runtime::gomaxprocs(0))
    let mutable fs = ([&File])::with_length(go_files.length())
    for (i, input) in go_files {
        if *src_dir != "" {
            input = filepath::join(*src_dir, input)
        }
        {
            let (aname, err) = filepath::abs(input)
            if err == nil {
                input = aname
            }
        }
        let (b, mutable err) = os::read_file(input)
        if err != nil {
            fatalf("%s", err)
        }
        {
            (_, err) = h.write(b)
            if err != nil {
                fatalf("%s", err)
            }
        }
        q.add(function() {
            (input, _) = objabi::apply_rewrites(input, *trimpath)
            if strings::contains_any(input, "\r\n") {
                fatalf("input path contains newline character: %q", input)
            }
            go_files[i] = input
            let mutable f = &File {}
            f.edit = edit::new_buffer(b)
            f.parse_go(input, b)
            f.process_cgo_directives()
            let gcc_is_clang = f.load_defines(p.gcc_options)
            once.do(function() {
                p.gcc_is_clang = gcc_is_clang
            })
            fs[i] = f
            f.load_debug(p)
        })
    }
    q.idle().receive()
    c_prefix = fmt::sprintf("_%x", h.sum(nil)[0..<6])
    for (i, input) in go_files {
        let mutable f = fs[i]
        p.translate(f)
        for cref in f.ref {
            when cref.context is {
                CTX_CALL | CTX_CALL2 => {
                    if cref.name.kind != "type" {
                        break
                    }
                    let old = *cref.expr
                    *cref.expr = cref.name.type.go
                    f.edit.replace(f.offset(old.pos()), f.offset(old.end()), gofmt(cref.name.type.go))
                }
            }
        }
        if nerrors > 0 {
            os::exit(2)
        }
        p.package_path = f.package
        p.record(f)
        if *godefs {
            os::stdout.write_string(p.godefs(f, os_args))
        } else {
            p.write_output(f, input)
        }
    }
    let mutable c_functions = ({string: boolean})::new()
    for key in name_keys(p.name) {
        let n = p.name[key]
        if n.func_type != nil {
            c_functions[n.c] = true
        }
    }
    for func_name in p.no_escapes.keys() {
        {
            let (_, found) = c_functions[func_name]
            if not found {
                error_(token::NO_POS, "#cgo noescape %s: no matched C function", func_name)
            }
        }
    }
    for func_name in p.no_callbacks.keys() {
        {
            let (_, found) = c_functions[func_name]
            if not found {
                error_(token::NO_POS, "#cgo nocallback %s: no matched C function", func_name)
            }
        }
    }
    if not (*godefs) {
        p.write_defs()
    }
    if nerrors > 0 {
        os::exit(2)
    }
}

// new_package returns a new Package that will invoke
// gcc with the additional arguments specified in args.
function new_package(args: [string]) -> &Package {
    goarch = runtime::GOARCH
    {
        let s = os::getenv("GOARCH")
        if s != "" {
            goarch = s
        }
    }
    goos = runtime::GOOS
    {
        let s = os::getenv("GOOS")
        if s != "" {
            goos = s
        }
    }
    buildcfg::check()
    gomips = buildcfg::gomips
    gomips64 = buildcfg::gomips64
    let ptr_size = ptr_size_map[goarch]
    if ptr_size == 0 {
        fatalf("unknown ptrSize for $GOARCH %q", goarch)
    }
    let int_size = int_size_map[goarch]
    if int_size == 0 {
        fatalf("unknown intSize for $GOARCH %q", goarch)
    }
    os::setenv("LANG", "en_US.UTF-8")
    os::setenv("LC_ALL", "C")
    let mutable p = &Package {
        ptr_size: ptr_size,
        int_size: int_size,
        written: ({string: boolean})::new(),
        no_callbacks: ({string: boolean})::new(),
        no_escapes: ({string: boolean})::new(),
    }
    p.add_to_flag("CFLAGS", args)
    return p
}

// Package.record what needs to be recorded about f.
export function (mutable p: &Package).record(f: &File) {
    if p.package_name == "" {
        p.package_name = f.package
    } else if p.package_name != f.package {
        error_(token::NO_POS, "inconsistent package names: %s, %s", p.package_name, f.package)
    }
    if p.name == nil {
        p.name = f.name
    } else {
        for (k, v) in f.name {
            if p.name[k] == nil {
                p.name[k] = v
            } else if p.incomplete_typedef(p.name[k].type) and p.name[k].func_type == nil {
                p.name[k] = v
            } else if p.incomplete_typedef(v.type) and v.func_type == nil {
            } else {
                {
                    let (_, ok) = name_to_c[k]
                    if ok {
                    } else if not reflect::deep_equal(p.name[k], v) {
                        let mutable ok = false
                        let mutable ft1 = p.name[k].func_type
                        let ft2 = v.func_type
                        if ft1.fuzzy_match(ft2) {
                            let mutable x1 = *p.name[k]
                            let mutable x2 = *v
                            x1.func_type = nil
                            x2.func_type = nil
                            if reflect::deep_equal(&x1, &x2) {
                                ok = true
                            }
                        }
                        if not ok {
                            error_(token::NO_POS, "inconsistent definitions for C.%s", fix_go(k))
                        }
                    }
                }
            }
        }
    }
    maps::copy(p.no_callbacks, f.no_callbacks)
    maps::copy(p.no_escapes, f.no_escapes)
    if f.exp_func != nil {
        p.exp_func = p.exp_func.extend(f.exp_func)
        p.preamble += "\n" + f.preamble
    }
    p.decl = p.decl.extend(f.ast.decls)
}

// Package.incomplete_typedef reports whether t appears to be an incomplete
// typedef definition.
function (p: &Package).incomplete_typedef(t: &Type) -> boolean {
    return t == nil or (t.size == 0 and t.align == -1)
}
