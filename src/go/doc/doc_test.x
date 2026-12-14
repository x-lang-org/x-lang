// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/doc/doc_test.go
module doc

import bytes
import flag
import fmt
import go.ast
import go.parser
import go.printer
import go.token
import io.fs
import os
import path.filepath
import regexp
import strings
import testing
import text.template
import go.doc.comment

let update = flag::bool_val("update", false, "update golden (.out) files")

let files = flag::string_val("files", "", "consider only Go test files matching this regular expression")

const DATA_DIR = "testdata"

let mutable template_txt = read_template("template.txt")

function read_template(filename: string) -> &template::Template {
    let mutable t = template::new(filename)
    t.funcs({ "node": node_fmt, "synopsis": synopsis_fmt, "indent": indent_fmt })
    return template::must(t.parse_files(filepath::join(DATA_DIR, filename)))
}

function node_fmt(node: any, fset: &token::FileSet) -> string {
    let mutable buf = bytes::Buffer {}
    printer::fprint(&buf, fset, node)
    return strings::replace_all(strings::trim_space(buf.string()), "\n", "\n\t")
}

function synopsis_fmt(mutable s: string) -> string {
    const N = 64
    if s.length() > N {
        s = s[0..<N]
        {
            let i = strings::last_index_any(s, "\t\n ")
            if i >= 0 {
                s = s[0..<i]
            }
        }
        s = strings::trim_space(s) + " ..."
    }
    return "// " + strings::replace_all(s, "\n", " ")
}

function indent_fmt(indent: string, mutable s: string) -> string {
    let mutable end = ""
    if strings::has_suffix(s, "\n") {
        end = "\n"
        s = s[..<s.length() - 1]
    }
    return indent + strings::replace_all(s, "\n", "\n" + indent) + end
}

function is_go_file(fi: fs::FileInfo) -> boolean {
    let name = fi.name()
    return not fi.is_dir() and name.length() > 0 and name[0] != '.' and filepath::ext(name) == ".go"
}

struct Bundle {
    export package: &Package,
    export f_set: &token::FileSet,
}

export function (self_recv: Bundle).filter(f: Filter) {
    self_recv.package.filter(f)
}

export function (self_recv: Bundle).html(text: string) -> [byte] {
    return self_recv.package.html(text)
}

export function (self_recv: Bundle).markdown(text: string) -> [byte] {
    return self_recv.package.markdown(text)
}

export function (self_recv: Bundle).parser() -> &comment::Parser {
    return self_recv.package.parser()
}

export function (self_recv: Bundle).printer() -> &comment::Printer {
    return self_recv.package.printer()
}

export function (self_recv: Bundle).synopsis(text: string) -> string {
    return self_recv.package.synopsis(text)
}

export function (self_recv: Bundle).text(text: string) -> [byte] {
    return self_recv.package.text(text)
}

function (self_recv: Bundle).collect_funcs(funcs: [&Func]) {
    self_recv.package.collect_funcs(funcs)
}

function (self_recv: Bundle).collect_interface_methods(t: &Type) {
    self_recv.package.collect_interface_methods(t)
}

function (self_recv: Bundle).collect_struct_fields(t: &Type) {
    self_recv.package.collect_struct_fields(t)
}

function (self_recv: Bundle).collect_types(types: [&Type]) {
    self_recv.package.collect_types(types)
}

function (self_recv: Bundle).collect_values(values: [&Value]) {
    self_recv.package.collect_values(values)
}

function (self_recv: Bundle).lookup_package(name: string) -> (string, boolean) {
    return self_recv.package.lookup_package(name)
}

function (self_recv: Bundle).lookup_sym(recv: string, name: string) -> boolean {
    return self_recv.package.lookup_sym(recv, name)
}

function test_inner(mutable t: &testing::T, mode: Mode) {
    let mutable filter = is_go_file
    if *files != "" {
        let (mutable rx, err) = regexp::compile(*files)
        if err != nil {
            t.fatal(err)
        }
        filter = function(fi: fs::FileInfo) -> boolean {
            return is_go_file(fi) and rx.match_string(fi.name())
        }
    }
    let fset = token::new_file_set()
    let (pkgs, err) = parser::parse_dir(fset, DATA_DIR, filter, parser::PARSE_COMMENTS)
    if err != nil {
        t.fatal(err)
    }
    for pkg in pkgs.values() {
        t.run(pkg.name, function(mutable t: &testing::T) {
            let import_path = DATA_DIR + "/" + pkg.name
            let mutable files_1: [&ast::File] = nil
            for f in pkg.files.values() {
                files_1 = files_1.appending(f)
            }
            let (mutable doc, mutable err) = new_from_files(fset, files_1, import_path, mode)
            if err != nil {
                t.fatal(err)
            }
            for (i, filename) in doc.filenames {
                doc.filenames[i] = filepath::to_slash(filename)
            }
            let mutable buf = bytes::Buffer {}
            {
                let err = template_txt.execute(&buf, Bundle { package: doc, f_set: fset })
                if err != nil {
                    t.fatal(err)
                }
            }
            let got = buf.bytes()
            let golden = filepath::join(DATA_DIR, fmt::sprintf("%s.%d.golden", pkg.name, mode))
            if *update {
                let err = os::write_file(golden, got, 0o644)
                if err != nil {
                    t.fatal(err)
                }
            }
            let mutable want: [byte] = nil
            (want, err) = os::read_file(golden)
            if err != nil {
                t.fatal(err)
            }
            if not bytes::equal(got, want) {
                t.errorf("package %s\n\tgot:\n%s\n\twant:\n%s", pkg.name, got, want)
            }
        })
    }
}

export function test(mutable t: &testing::T) {
    t.run("default", function(t: &testing::T) {
        test_inner(t, 0)
    })
    t.run("AllDecls", function(t: &testing::T) {
        test_inner(t, ALL_DECLS)
    })
    t.run("AllMethods", function(t: &testing::T) {
        test_inner(t, ALL_METHODS)
    })
}

export function test_funcs(mutable t: &testing::T) {
    let fset = token::new_file_set()
    let (file, mutable err) = parser::parse_file(fset, "funcs.go", strings::new_reader(FUNCS_TEST_FILE), parser::PARSE_COMMENTS | parser::SKIP_OBJECT_RESOLUTION)
    if err != nil {
        t.fatal(err)
    }
    let mutable doc: &Package = nil
    (doc, err) = new_from_files(fset, [file], "importPath", 0 as Mode)
    if err != nil {
        t.fatal(err)
    }
    for f in doc.funcs {
        f.decl = nil
    }
    for ty in doc.types {
        for f in ty.funcs {
            f.decl = nil
        }
        for m in ty.methods {
            m.decl = nil
        }
    }
    let compare_funcs = function(mutable t: &testing::T, msg: string, mutable got: &Func, want: &Func) {
        got.decl = nil
        got.examples = nil
        if not (got.doc == want.doc and got.name == want.name and got.recv == want.recv and got.orig == want.orig and got.level == want.level) {
            t.errorf("%s:\ngot  %+v\nwant %+v", msg, got, want)
        }
    }
    compare_slices(t, "Funcs", doc.funcs, funcs_package.funcs, compare_funcs)
    compare_slices(t, "Types", doc.types, funcs_package.types, function(mutable t: &testing::T, msg: string, got: &Type, want: &Type) {
        if got.name != want.name {
            t.errorf("%s.Name: got %q, want %q", msg, got.name, want.name)
        } else {
            compare_slices(t, got.name + ".Funcs", got.funcs, want.funcs, compare_funcs)
            compare_slices(t, got.name + ".Methods", got.methods, want.methods, compare_funcs)
        }
    })
}

function compare_slices<E>(mutable t: &testing::T, name: string, got: [E], want: [E], compare_elem: (&testing::T, string, E, E) -> unit) {
    if got.length() != want.length() {
        t.errorf("%s: got %d, want %d", name, got.length(), want.length())
    }
    {
        let mutable i = 0
        while i < got.length() and i < want.length() {
            compare_elem(t, fmt::sprintf("%s[%d]", name, i), got[i], want[i])
            i += 1
        }
    }
}

const FUNCS_TEST_FILE = "\npackage funcs\n\nfunc F() {}\n\ntype S1 struct {\n\tS2  // embedded, exported\n\ts3  // embedded, unexported\n}\n\nfunc NewS1()  S1 {return S1{} }\nfunc NewS1p() *S1 { return &S1{} }\n\nfunc (S1) M1() {}\nfunc (r S1) M2() {}\nfunc(S1) m3() {}\t\t// unexported not shown\nfunc (*S1) P1() {}\t\t// pointer receiver\n\ntype S2 int\nfunc (S2) M3() {}\t\t// shown on S2\n\ntype s3 int\nfunc (s3) M4() {}\t\t// shown on S1\n\ntype G1[T any] struct {\n\t*s3\n}\n\nfunc NewG1[T any]() G1[T] { return G1[T]{} }\n\nfunc (G1[T]) MG1() {}\nfunc (*G1[U]) MG2() {}\n\ntype G2[T, U any] struct {}\n\nfunc NewG2[T, U any]() G2[T, U] { return G2[T, U]{} }\n\nfunc (G2[T, U]) MG3() {}\nfunc (*G2[A, B]) MG4() {}\n\n\n"

let funcs_package = &Package { funcs: [&Func { name: "F" }], types: [&Type { name: "G1", funcs: [&Func { name: "NewG1" }], methods: [&Func { name: "M4", recv: "G1", orig: "s3", level: 1 }, &Func { name: "MG1", recv: "G1[T]", orig: "G1[T]", level: 0 }, &Func { name: "MG2", recv: "*G1[U]", orig: "*G1[U]", level: 0 }] }, &Type { name: "G2", funcs: [&Func { name: "NewG2" }], methods: [&Func { name: "MG3", recv: "G2[T, U]", orig: "G2[T, U]", level: 0 }, &Func { name: "MG4", recv: "*G2[A, B]", orig: "*G2[A, B]", level: 0 }] }, &Type { name: "S1", funcs: [&Func { name: "NewS1" }, &Func { name: "NewS1p" }], methods: [&Func { name: "M1", recv: "S1", orig: "S1", level: 0 }, &Func { name: "M2", recv: "S1", orig: "S1", level: 0 }, &Func { name: "M4", recv: "S1", orig: "s3", level: 1 }, &Func { name: "P1", recv: "*S1", orig: "*S1", level: 0 }] }, &Type { name: "S2", methods: [&Func { name: "M3", recv: "S2", orig: "S2", level: 0 }] }] }
