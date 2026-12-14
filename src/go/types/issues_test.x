// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements tests for various issues.

// Translated from go1.27.5 src/go/types/issues_test.go
module types_test

import fmt
import go.ast
import go.parser
import go.token
import internal.testenv
import regexp
import slices
import strings
import testing
import go.types as .

export function test_issue5770(mutable t: &testing::T) {
    let (_, err) = typecheck("package p; type S struct{T}", nil, nil)
    const WANT = "undefined: T"
    if err == nil or not strings::contains(err.error(), WANT) {
        t.common.errorf("got: %v; want: %s", err, WANT)
    }
}

export function test_issue5849(mutable t: &testing::T) {
    let src = "\npackage p\nvar (\n\ts uint\n\t_ = uint8(8)\n\t_ = uint16(16) << s\n\t_ = uint32(32 << s)\n\t_ = uint64(64 << s + s)\n\t_ = (interface{})(\"foo\")\n\t_ = (interface{})(nil)\n)"
    let types = ({ast::Expr: TypeAndValue})::new()
    must_typecheck(src, nil, &Info { types: types })
    for (x, tv) in types {
        let mutable want: Type = nil
        when x is {
            &ast::BasicLit as x => {
                when x.value is {
                    "8" => {
                        want = typ[UINT8]
                    }
                    "16" => {
                        want = typ[UINT16]
                    }
                    "32" => {
                        want = typ[UINT32]
                    }
                    "64" => {
                        want = typ[UINT]
                    }
                    "\"foo\"" => {
                        want = typ[STRING]
                    }
                }
            }
            &ast::Ident as x => {
                if x.name == "nil" {
                    want = typ[UNTYPED_NIL]
                }
            }
        }
        if want != nil and not identical(tv.type, want) {
            t.common.errorf("got %s; want %s", tv.type, want)
        }
    }
}

export function test_issue6413(mutable t: &testing::T) {
    let src = "\npackage p\nfunc f() int {\n\tdefer f()\n\tgo f()\n\treturn 0\n}\n"
    let types = ({ast::Expr: TypeAndValue})::new()
    must_typecheck(src, nil, &Info { types: types })
    let want = typ[INT]
    let mutable n = 0
    for (x, tv) in types {
        {
            let (_, ok) = try_as<&ast::CallExpr>(x)
            if ok {
                if tv.type != want {
                    t.common.errorf("%s: got %s; want %s", fset.position(x.pos()), tv.type, want)
                }
                n += 1
            }
        }
    }
    if n != 2 {
        t.common.errorf("got %d CallExprs; want 2", n)
    }
}

export function test_issue7245(mutable t: &testing::T) {
    let src = "\npackage p\nfunc (T) m() (res bool) { return }\ntype T struct{} // receiver type after method declaration\n"
    let f = must_parse(fset, src)
    let mutable conf: Config = types::Config {}
    let defs = ({&ast::Ident: Object})::new()
    let (_, err) = conf.check(f.name.name, fset, [f], &Info { defs: defs })
    if err != nil {
        t.common.fatal(err)
    }
    let m = assert_as<&ast::FuncDecl>(f.decls[0])
    let res1 = (assert_as<&Func>(defs[m.name])).signature().results().at(0)
    let res2 = assert_as<&Var>(defs[m.type.results.list[0].names[0]])
    if res1 != res2 {
        t.common.errorf("got %s (%p) != %s (%p)", res1, res2, res1, res2)
    }
}

// This tests that uses of existing vars on the LHS of an assignment
// are Uses, not Defs; and also that the (illegal) use of a non-var on
// the LHS of an assignment is a Use nonetheless.
export function test_issue7827(mutable t: &testing::T) {
    const SRC = "\npackage p\nfunc _() {\n\tconst w = 1        // defs w\n        x, y := 2, 3       // defs x, y\n        w, x, z := 4, 5, 6 // uses w, x, defs z; error: cannot assign to w\n        _, _, _ = x, y, z  // uses x, y, z\n}\n"
    let mutable fset = token::new_file_set()
    let f = must_parse(fset, SRC)
    const WANT = "L3 defs func p._()\nL4 defs const w untyped int\nL5 defs var x int\nL5 defs var y int\nL6 defs var z int\nL6 uses const w untyped int\nL6 uses var x int\nL7 uses var x int\nL7 uses var y int\nL7 uses var z int"
    let mutable conf = Config { error: function(err: Error) {
        t.common.log(err)
    } }
    let defs = ({&ast::Ident: Object})::new()
    let uses = ({&ast::Ident: Object})::new()
    let (_, err) = conf.check(f.name.name, fset, [f], &Info { defs: defs, uses: uses })
    {
        let s = err.error()
        if not strings::has_suffix(s, "cannot assign to w") {
            t.common.errorf("Check: unexpected error: %s", s)
        }
    }
    let mutable facts: [string] = nil
    for (id, obj) in defs {
        if obj != nil {
            let fact = fmt::sprintf("L%d defs %s", fset.position(id.pos()).line, obj)
            facts = facts.appending(fact)
        }
    }
    for (id, obj) in uses {
        let fact = fmt::sprintf("L%d uses %s", fset.position(id.pos()).line, obj)
        facts = facts.appending(fact)
    }
    slices::sort(facts)
    let got = strings::join(facts, "\n")
    if got != WANT {
        t.common.errorf("Unexpected defs/uses\ngot:\n%s\nwant:\n%s", got, WANT)
    }
}

// This tests that the package associated with the types.Object.Pkg method
// is the type's package independent of the order in which the imports are
// listed in the sources src1, src2 below.
// The actual issue is in go/internal/gcimporter which has a corresponding
// test; we leave this test here to verify correct behavior at the go/types
// level.
export function test_issue13898(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    const SRC0 = "\npackage main\n\nimport \"go/types\"\n\nfunc main() {\n\tvar info types.Info\n\tfor _, obj := range info.Uses {\n\t\t_ = obj.Pkg()\n\t}\n}\n"
    // like src0, but also imports go/importer
    const SRC1 = "\npackage main\n\nimport (\n\t\"go/types\"\n\t_ \"go/importer\"\n)\n\nfunc main() {\n\tvar info types.Info\n\tfor _, obj := range info.Uses {\n\t\t_ = obj.Pkg()\n\t}\n}\n"
    // like src1 but with different import order
    // (used to fail with this issue)
    const SRC2 = "\npackage main\n\nimport (\n\t_ \"go/importer\"\n\t\"go/types\"\n)\n\nfunc main() {\n\tvar info types.Info\n\tfor _, obj := range info.Uses {\n\t\t_ = obj.Pkg()\n\t}\n}\n"
    let f = function(test: string, src: string) {
        let info = &Info { uses: ({&ast::Ident: Object})::new() }
        must_typecheck(src, nil, info)
        let mutable pkg: &Package = nil
        let mutable count = 0
        for (id, obj) in info.uses {
            if id.name == "Pkg" {
                pkg = obj.pkg()
                count += 1
            }
        }
        if count != 1 {
            t.common.fatalf("%s: got %d entries named Pkg; want 1", test, count)
        }
        if pkg.name() != "types" {
            t.common.fatalf("%s: got %v; want package types", test, pkg)
        }
    }
    f("src0", SRC0)
    f("src1", SRC1)
    f("src2", SRC2)
}

export function test_issue22525(mutable t: &testing::T) {
    const SRC = "package p; func f() { var a, b, c, d, e int }"
    let mutable got = "\n"
    let mutable conf = Config { error: function(err: Error) {
        got += err.error() + "\n"
    } }
    typecheck(SRC, &conf, nil)
    let want = "\n" + "p:1:27: declared and not used: a\n" + "p:1:30: declared and not used: b\n" + "p:1:33: declared and not used: c\n" + "p:1:36: declared and not used: d\n" + "p:1:39: declared and not used: e\n"
    if got != want {
        t.common.errorf("got: %swant: %s", got, want)
    }
}

export function test_issue25627(mutable t: &testing::T) {
    const PREFIX = "package p; import \"unsafe\"; type P *struct{}; type I interface{}; type T "
    for src in [
        "struct { x Missing }", "struct { Missing }", "struct { *Missing }",
        "struct { unsafe.Pointer }", "struct { P }", "struct { *I }",
        "struct { a int; b Missing; *Missing }"
    ] {
        let f = must_parse(fset, PREFIX + src)
        let mutable cfg = Config { importer: default_importer(fset), error: function(err: Error) {
        } }
        let info = &Info { types: ({ast::Expr: TypeAndValue})::new() }
        let (_, err) = cfg.check(f.name.name, fset, [f], info)
        if err != nil {
            {
                let (_, ok) = try_as<ErrorValue>(err)
                if not ok {
                    t.common.fatal(err)
                }
            }
        }
        ast::inspect(f, function(n: ast::Node) -> boolean {
            {
                let (spec, _) = try_as<&ast::TypeSpec>(n)
                if spec != nil {
                    {
                        let (tv, ok) = info.types[spec.type]
                        if ok and spec.name.name == "T" {
                            let want = strings::count(src, ";") + 1
                            {
                                let got = (assert_as<&Struct>(tv.type)).num_fields()
                                if got != want {
                                    t.common.errorf("%s: got %d fields; want %d", src, got, want)
                                }
                            }
                        }
                    }
                }
            }
            return true
        })
    }
}

export function test_issue28005(mutable t: &testing::T) {
    let sources: [string; 3] = ["package p; type A interface{ A() }", "package p; type B interface{ B() }", "package p; type X interface{ A; B }"]
    let mutable orig: [&ast::File; 3] = ([&ast::File; 3])::zero()
    for (i, src) in sources {
        orig[i] = must_parse(fset, src)
    }
    for perm in [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]] {
        let mutable files = ([&ast::File])::with_length(sources.length())
        for i in 0..<perm.length() {
            files[i] = orig[perm[i]]
        }
        let mutable conf: Config = types::Config {}
        let info = &Info { defs: ({&ast::Ident: Object})::new() }
        let (_, err) = conf.check("", fset, files, info)
        if err != nil {
            t.common.fatal(err)
        }
        let mutable obj: Object = nil
        for (name, def) in info.defs {
            if name.name == "X" {
                obj = def
                break
            }
        }
        if obj == nil {
            t.common.fatal("object X not found")
        }
        let mutable iface = assert_as<&Interface>(obj.type().underlying())
        {
            let mutable i = 0
            while i < iface.num_methods() {
                let mutable m = iface.method(i)
                let recv_name = (assert_as<&Named>(m.signature().recv().object.type())).obj().object.name()
                if recv_name != m.object.name() {
                    t.common.errorf("perm %v: got recv %s; want %s", perm, recv_name, m.object.name())
                }
                i += 1
            }
        }
    }
}

export function test_issue28282(mutable t: &testing::T) {
    let et = universe.lookup("error").type()
    let mutable it = new_interface_type(nil, [et])
    it.complete()
    let want = (assert_as<&Interface>(et.underlying())).method(0)
    let got = it.method(0)
    if got != want {
        t.common.fatalf("%s.Method(0): got %q (%p); want %q (%p)", it, got, got, want, want)
    }
    let (mutable obj, _, _) = lookup_field_or_method(et, false, nil, "Error")
    if obj != want {
        t.common.fatalf("%s.Lookup: got %q (%p); want %q (%p)", et, obj, obj, want, want)
    }
    (obj, _, _) = lookup_field_or_method(it, false, nil, "Error")
    if obj != want {
        t.common.fatalf("%s.Lookup: got %q (%p); want %q (%p)", it, obj, obj, want, want)
    }
}

export function test_issue29029(mutable t: &testing::T) {
    let f1 = must_parse(fset, "package p; type A interface { M() }")
    let f2 = must_parse(fset, "package p; var B interface { A }")
    let print_info = function(info: &Info) -> string {
        let mutable buf = strings::Builder {}
        for obj in info.defs.values() {
            {
                let (fn, ok) = try_as<&Func>(obj)
                if ok {
                    fmt::fprintln(&buf, fn)
                }
            }
        }
        return buf.string()
    }
    let mutable conf: Config = types::Config {}
    let mutable info = &Info { defs: ({&ast::Ident: Object})::new() }
    let mutable check = new_checker(&conf, fset, new_package("", "p"), info)
    {
        let err = check.files([f1, f2])
        if err != nil {
            t.common.fatal(err)
        }
    }
    let want = print_info(info)
    info = &Info { defs: ({&ast::Ident: Object})::new() }
    check = new_checker(&conf, fset, new_package("", "p"), info)
    {
        let err = check.files([f1])
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = check.files([f2])
        if err != nil {
            t.common.fatal(err)
        }
    }
    let got = print_info(info)
    if got != want {
        t.common.errorf("\ngot : %swant: %s", got, want)
    }
}

export function test_issue34151(t: &testing::T) {
    const ASRC = "package a; type I interface{ M() }; type T struct { F interface { I } }"
    const BSRC = "package b; import \"a\"; type T struct { F interface { a.I } }; var _ = a.T(T{})"
    let a = must_typecheck(ASRC, nil, nil)
    let mutable conf = Config { importer: ImportHelper { pkg: a } }
    must_typecheck(BSRC, &conf, nil)
}

struct ImportHelper {
    pkg: &Package,
    fallback: Importer,
}

export function (mutable h: ImportHelper).import(path: string) -> (&Package, Error) {
    if path == h.pkg.path() {
        return (h.pkg, nil)
    }
    if h.fallback == nil {
        return (nil, fmt::errorf("got package path %q; want %q", path, h.pkg.path()))
    }
    return h.fallback.import(path)
}

// test_issue34921 verifies that we don't update an imported type's underlying
// type when resolving an underlying type. Specifically, when determining the
// underlying type of b.T (which is the underlying type of a.T, which is int)
// we must not set the underlying type of a.T again since that would lead to
// a race condition if package b is imported elsewhere, in a package that is
// concurrently type-checked.
export function test_issue34921(mutable t: &testing::T) {
    defer function() {
        {
            let r = recover()
            if r != nil {
                t.common.error(r)
            }
        }
    }()
    let sources = ["package a; type T int", "package b; import \"a\"; type T a.T"]
    let mutable pkg: &Package = nil
    for src in sources {
        let mutable conf = Config { importer: ImportHelper { pkg: pkg } }
        pkg = must_typecheck(src, &conf, nil)
    }
}

export function test_issue43088(t: &testing::T) {
    let n1 = new_type_name(nopos, nil, "T1", nil)
    let mutable t1 = new_named(n1, nil, nil)
    let n2 = new_type_name(nopos, nil, "T2", nil)
    let mutable t2 = new_named(n2, nil, nil)
    let s1 = new_struct([new_field(nopos, nil, "_", t2, false)], nil)
    t1.set_underlying(s1)
    let s2 = new_struct([new_field(nopos, nil, "_", t2, false)], nil)
    let s3 = new_struct([new_field(nopos, nil, "_", s2, false)], nil)
    t2.set_underlying(s3)
    comparable(t1)
    comparable(t2)
}

export function test_issue44515(mutable t: &testing::T) {
    let typ = unsafe.scope().lookup("Pointer").type()
    let mutable got = type_string(typ, nil)
    let mutable want = "unsafe.Pointer"
    if got != want {
        t.common.errorf("got %q; want %q", got, want)
    }
    let qf = function(pkg: &Package) -> string {
        if pkg == unsafe {
            return "foo"
        }
        return ""
    }
    got = type_string(typ, qf)
    want = "foo.Pointer"
    if got != want {
        t.common.errorf("got %q; want %q", got, want)
    }
}

export function test_issue43124(t: &testing::T) {
    testenv::must_have_go_build(t)
    const ASRC = "package a; import \"text/template\"; func F(template.Template) {}; func G(int) {}"
    const BSRC = "\npackage b\n\nimport (\n\t\"a\"\n\t\"html/template\"\n)\n\nfunc _() {\n\t// Packages should be fully qualified when there is ambiguity within the\n\t// error string itself.\n\ta.F(template /* ERRORx \"cannot use.*html/template.* as .*text/template\" */ .Template{})\n}\n"
    const CSRC = "\npackage c\n\nimport (\n\t\"a\"\n\t\"fmt\"\n\t\"html/template\"\n)\n\n// go.dev/issue/46905: make sure template is not the first package qualified.\nvar _ fmt.Stringer = 1 // ERRORx \"cannot use 1.*as fmt\\\\.Stringer\"\n\n// Packages should be fully qualified when there is ambiguity in reachable\n// packages. In this case both a (and for that matter html/template) import\n// text/template.\nfunc _() { a.G(template /* ERRORx \"cannot use .*html/template.*Template\" */ .Template{}) }\n"
    const TSRC = "\npackage template\n\nimport \"text/template\"\n\ntype T int\n\n// Verify that the current package name also causes disambiguation.\nvar _ T = template /* ERRORx \"cannot use.*text/template.* as T value\" */.Template{}\n"
    let a = must_typecheck(ASRC, nil, nil)
    let imp = ImportHelper { pkg: a, fallback: default_importer(token::new_file_set()) }
    let with_importer = function(mutable cfg: &Config) {
        cfg.importer = imp
    }
    test_files_inner(t, ["b.go"], [BSRC as [byte]], false, with_importer)
    test_files_inner(t, ["c.go"], [CSRC as [byte]], false, with_importer)
    test_files_inner(t, ["t.go"], [TSRC as [byte]], false, with_importer)
}

export function test_issue50646(mutable t: &testing::T) {
    let any_type = universe.lookup("any").type().underlying()
    let comparable_type = universe.lookup("comparable").type()
    if not comparable(any_type) {
        t.common.error("any is not a comparable type")
    }
    if not comparable(comparable_type) {
        t.common.error("comparable is not a comparable type")
    }
    if implements(any_type, assert_as<&Interface>(comparable_type.underlying())) {
        t.common.error("any implements comparable")
    }
    if not implements(comparable_type, assert_as<&Interface>(any_type)) {
        t.common.error("comparable does not implement any")
    }
    if assignable_to(any_type, comparable_type) {
        t.common.error("any assignable to comparable")
    }
    if not assignable_to(comparable_type, any_type) {
        t.common.error("comparable not assignable to any")
    }
}

export function test_issue55030(t: &testing::T) {
    let make_sig = function(typ: Type, valid: boolean) {
        if not valid {
            defer function() {
                let r = recover()
                if r == nil {
                    panic("NewSignatureType panic expected")
                }
                {
                    let (_, ok) = try_as<string>(r)
                    if not ok {
                        panic("NewSignatureType string panic expected")
                    }
                }
            }()
        }
        let par = new_param(nopos, nil, "", typ)
        let params = new_tuple(par)
        new_signature_type(nil, nil, nil, params, nil, true)
    }
    make_sig(new_slice(typ[INT]), true)
    make_sig(typ[STRING], true)
    {
        let p = new_type_name(nopos, nil, "P", nil)
        make_sig(new_type_param(p, new_interface_type(nil, [typ[STRING]])), true)
    }
    {
        let p = new_type_name(nopos, nil, "P", nil)
        make_sig(new_type_param(p, new_interface_type(nil, [new_slice(typ[INT])])), true)
    }
    {
        let t1 = new_term(true, typ[STRING])
        let t2 = new_term(false, new_slice(typ[BYTE]))
        let u = new_union([t1, t2])
        let p = new_type_name(nopos, nil, "P", nil)
        make_sig(new_type_param(p, new_interface_type(nil, [u])), true)
    }
    make_sig(typ[INT], false)
    {
        let p = new_type_name(nopos, nil, "P", nil)
        make_sig(new_type_param(p, new_interface_type(nil, [universe.lookup("any").type()])), false)
    }
    {
        let p = new_type_name(nopos, nil, "P", nil)
        make_sig(new_type_param(p, new_interface_type(nil, [typ[INT]])), false)
    }
}

export function test_issue51093(mutable t: &testing::T) {
    let tests: [struct { typ: string, val: string }] = [
        struct { typ: string, val: string } { typ: "bool", val: "false" },
        struct { typ: string, val: string } { typ: "int", val: "-1" },
        struct { typ: string, val: string } { typ: "uint", val: "1.0" },
        struct { typ: string, val: string } { typ: "rune", val: "'a'" },
        struct { typ: string, val: string } { typ: "float64", val: "3.5" },
        struct { typ: string, val: string } { typ: "complex64", val: "1.25" },
        struct { typ: string, val: string } { typ: "string", val: "\"foo\"" },
        struct { typ: string, val: string } { typ: "~byte", val: "1" },
        struct { typ: string, val: string } { typ: "~int | ~float64 | complex128", val: "1" },
        struct { typ: string, val: string } { typ: "~uint64 | ~rune", val: "'X'" }
    ]
    for test in tests {
        let src = fmt::sprintf("package p; func _[P %s]() { _ = P(%s) }", test.typ, test.val)
        let types = ({ast::Expr: TypeAndValue})::new()
        must_typecheck(src, nil, &Info { types: types })
        let mutable n: integer = 0
        for (x, tv) in types {
            {
                let (x, _) = try_as<&ast::CallExpr>(x)
                if x != nil {
                    n += 1
                    let (mutable tpar, _) = try_as<&TypeParam>(tv.type)
                    if tpar == nil {
                        t.common.fatalf("%s: got type %s, want type parameter", expr_string(x), tv.type)
                    }
                    {
                        let name = tpar.obj().object.name()
                        if name != "P" {
                            t.common.fatalf("%s: got type parameter name %s, want P", expr_string(x), name)
                        }
                    }
                    if tv.value != nil {
                        t.common.errorf("%s: got constant value %s (%s), want no constant", expr_string(x), tv.value, tv.value.string())
                    }
                }
            }
        }
        if n != 1 {
            t.common.fatalf("%s: got %d CallExpr nodes; want 1", src, 1)
        }
    }
}

export function test_issue54258(mutable t: &testing::T) {
    let tests: [struct { main: string, b: string, want: string }] = [
        struct { main: string, b: string, want: string } { main: "package main\nimport \"b\"\ntype I0 interface {\n\tM0(w struct{ f string })\n}\nvar _ I0 = b.S{}\n", b: "package b\ntype S struct{}\nfunc (S) M0(struct{ f string }) {}\n", want: "6:12: cannot use b[.]S{} [(]value of struct type b[.]S[)] as I0 value in variable declaration: b[.]S does not implement I0 [(]wrong type for method M0[)]\n.*have M0[(]struct{f string /[*] package b [*]/ }[)]\n.*want M0[(]struct{f string /[*] package main [*]/ }[)]" },
        struct { main: string, b: string, want: string } { main: "package main\nimport \"b\"\ntype I1 interface {\n\tM1(struct{ string })\n}\nvar _ I1 = b.S{}\n", b: "package b\ntype S struct{}\nfunc (S) M1(struct{ string }) {}\n", want: "6:12: cannot use b[.]S{} [(]value of struct type b[.]S[)] as I1 value in variable declaration: b[.]S does not implement I1 [(]wrong type for method M1[)]\n.*have M1[(]struct{string /[*] package b [*]/ }[)]\n.*want M1[(]struct{string /[*] package main [*]/ }[)]" },
        struct { main: string, b: string, want: string } { main: "package main\nimport \"b\"\ntype I2 interface {\n\tM2(y struct{ f struct{ f string } })\n}\nvar _ I2 = b.S{}\n", b: "package b\ntype S struct{}\nfunc (S) M2(struct{ f struct{ f string } }) {}\n", want: "6:12: cannot use b[.]S{} [(]value of struct type b[.]S[)] as I2 value in variable declaration: b[.]S does not implement I2 [(]wrong type for method M2[)]\n.*have M2[(]struct{f struct{f string} /[*] package b [*]/ }[)]\n.*want M2[(]struct{f struct{f string} /[*] package main [*]/ }[)]" },
        struct { main: string, b: string, want: string } { main: "package main\nimport \"b\"\ntype I3 interface {\n\tM3(z struct{ F struct{ f string } })\n}\nvar _ I3 = b.S{}\n", b: "package b\ntype S struct{}\nfunc (S) M3(struct{ F struct{ f string } }) {}\n", want: "6:12: cannot use b[.]S{} [(]value of struct type b[.]S[)] as I3 value in variable declaration: b[.]S does not implement I3 [(]wrong type for method M3[)]\n.*have M3[(]struct{F struct{f string /[*] package b [*]/ }}[)]\n.*want M3[(]struct{F struct{f string /[*] package main [*]/ }}[)]" },
        struct { main: string, b: string, want: string } { main: "package main\nimport \"b\"\ntype I4 interface {\n\tM4(_ struct { *string })\n}\nvar _ I4 = b.S{}\n", b: "package b\ntype S struct{}\nfunc (S) M4(struct { *string }) {}\n", want: "6:12: cannot use b[.]S{} [(]value of struct type b[.]S[)] as I4 value in variable declaration: b[.]S does not implement I4 [(]wrong type for method M4[)]\n.*have M4[(]struct{[*]string /[*] package b [*]/ }[)]\n.*want M4[(]struct{[*]string /[*] package main [*]/ }[)]" },
        struct { main: string, b: string, want: string } { main: "package main\nimport \"b\"\ntype t struct{ A int }\ntype I5 interface {\n\tM5(_ struct {b.S;t})\n}\nvar _ I5 = b.S{}\n", b: "package b\ntype S struct{}\ntype t struct{ A int }\nfunc (S) M5(struct {S;t}) {}\n", want: "7:12: cannot use b[.]S{} [(]value of struct type b[.]S[)] as I5 value in variable declaration: b[.]S does not implement I5 [(]wrong type for method M5[)]\n.*have M5[(]struct{b[.]S; b[.]t}[)]\n.*want M5[(]struct{b[.]S; t}[)]" }
    ]
    let fset = token::new_file_set()
    let test = function(main: string, b: string, want: string) {
        let mutable re = regexp::must_compile(want)
        let bpkg = must_typecheck(b, nil, nil)
        let mast = must_parse(fset, main)
        let mutable conf = Config { importer: ImportHelper { pkg: bpkg } }
        let (_, err) = conf.check(mast.name.name, fset, [mast], nil)
        if err == nil {
            t.common.error("Expected failure, but it did not")
        } else {
            {
                let got = err.error()
                if not re.match_string(got) {
                    t.common.errorf("Wanted match for\n\t%s\n but got\n\t%s", want, got)
                } else if testing::verbose() {
                    t.common.logf("Saw expected\n\t%s", err.error())
                }
            }
        }
    }
    for t in tests {
        test(t.main, t.b, t.want)
    }
}

export function test_issue59944(t: &testing::T) {
    testenv::must_have_cgo(t)
    // Methods declared on aliases of cgo types are not permitted.
    const SRC = "\npackage p\n\n/*\nstruct layout {};\n*/\nimport \"C\"\n\ntype Layout = C.struct_layout\n\nfunc (*Layout /* ERROR \"cannot define new methods on non-local type Layout\" */) Binding() {}\n"
    // code generated by cmd/cgo for the above source.
    const CGO_TYPES = "\n// Code generated by cmd/cgo; DO NOT EDIT.\n\npackage p\n\nimport \"unsafe\"\n\nimport \"syscall\"\n\nimport _cgopackage \"runtime/cgo\"\n\ntype _ _cgopackage.Incomplete\nvar _ syscall.Errno\nfunc _Cgo_ptr(ptr unsafe.Pointer) unsafe.Pointer { return ptr }\n\n//go:linkname _Cgo_always_false runtime.cgoAlwaysFalse\nvar _Cgo_always_false bool\n//go:linkname _Cgo_use runtime.cgoUse\nfunc _Cgo_use(interface{})\n//go:linkname _Cgo_keepalive runtime.cgoKeepAlive\n//go:noescape\nfunc _Cgo_keepalive(interface{})\n//go:linkname _Cgo_no_callback runtime.cgoNoCallback\nfunc _Cgo_no_callback(bool)\ntype _Ctype_struct_layout struct {\n}\n\ntype _Ctype_void [0]byte\n\n//go:linkname _cgo_runtime_cgocall runtime.cgocall\nfunc _cgo_runtime_cgocall(unsafe.Pointer, uintptr) int32\n\n//go:linkname _cgoCheckPointer runtime.cgoCheckPointer\n//go:noescape\nfunc _cgoCheckPointer(interface{}, interface{})\n\n//go:linkname _cgoCheckResult runtime.cgoCheckResult\n//go:noescape\nfunc _cgoCheckResult(interface{})\n"
    test_files_inner(t, ["p.go", "_cgo_gotypes.go"], [SRC as [byte], CGO_TYPES as [byte]], false, function(cfg: &Config) {
        *bool_field_addr(cfg, "go115UsesCgo") = true
    })
}

export function test_issue61931(mutable t: &testing::T) {
    const SRC = "\npackage p\n\nfunc A(func(any), ...any) {}\nfunc B[T any](T)          {}\n\nfunc _() {\n\tA(B, nil // syntax error: missing ',' before newline in argument list\n}\n"
    let fset = token::new_file_set()
    let (f, err) = parser::parse_file(fset, pkg_name(SRC), SRC, parser::SKIP_OBJECT_RESOLUTION)
    if err == nil {
        t.common.fatal("expected syntax error")
    }
    let mutable conf: Config = types::Config {}
    conf.check(f.name.name, fset, [f], nil)
}

export function test_issue61938(t: &testing::T) {
    const SRC = "\npackage p\n\nfunc f[T any]() {}\nfunc _()        { f() }\n"
    let mutable conf: Config = types::Config {}
    typecheck(SRC, &conf, nil)
    conf.error = function(_: Error) {
    }
    typecheck(SRC, &conf, nil)
}

export function test_issue63260(mutable t: &testing::T) {
    const SRC = "\npackage p\n\nfunc _() {\n        use(f[*string])\n}\n\nfunc use(func()) {}\n\nfunc f[I *T, T any]() {\n        var v T\n        _ = v\n}"
    let mutable info = Info { defs: ({&ast::Ident: Object})::new() }
    let mutable pkg = must_typecheck(SRC, nil, &info)
    let mutable t_1 = (assert_as<&Signature>(pkg.scope().lookup("f").type())).type_params().at(1)
    if t_1.obj().object.name() != "T" {
        t.common.fatalf("got type parameter %s, want T", t_1)
    }
    let mutable v: Object = nil
    for (name, obj) in info.defs {
        if name.name == "v" {
            v = obj
            break
        }
    }
    if v == nil {
        t.common.fatal("variable v not found")
    }
    if v.type() != t_1 {
        t.common.fatalf("types of v and T are not pointer-identical: %p != %p", assert_as<&TypeParam>(v.type()), t_1)
    }
}

export function test_issue44410(mutable t: &testing::T) {
    const SRC = "\npackage p\n\ntype A = []int\ntype S struct{ A }\n"
    let mutable pkg = must_typecheck(SRC, nil, nil)
    let s = pkg.scope().lookup("S")
    if s == nil {
        t.common.fatal("object S not found")
    }
    let got = s.string()
    const WANT = "type p.S struct{p.A}"
    if got != WANT {
        t.common.fatalf("got %q; want %q", got, WANT)
    }
}

export function test_issue59831(mutable t: &testing::T) {
    // Package a exports a type S with an unexported method m;
    // the tests check the error messages when m is not found.
    const ASRC = "package a; type S struct{}; func (S) m() {}"
    let apkg = must_typecheck(ASRC, nil, nil)
    // Package b exports a type S with an exported method m;
    // the tests check the error messages when M is not found.
    const BSRC = "package b; type S struct{}; func (S) M() {}"
    let bpkg = must_typecheck(BSRC, nil, nil)
    let tests: [struct { imported: &Package, src: string, err: string }] = [
        struct { imported: &types::Package, src: string, err: string } { imported: apkg, src: "package a1; import \"a\"; var _ interface { M() } = a.S{}", err: "a.S does not implement interface{M()} (missing method M) have m() want M()" },
        struct { imported: &types::Package, src: string, err: string } { imported: apkg, src: "package a2; import \"a\"; var _ interface { m() } = a.S{}", err: "a.S does not implement interface{m()} (unexported method m)" },
        struct { imported: &types::Package, src: string, err: string } { imported: nil, src: "package a3; type S struct{}; func (S) m(); var _ interface { M() } = S{}", err: "S does not implement interface{M()} (missing method M) have m() want M()" },
        struct { imported: &types::Package, src: string, err: string } { imported: nil, src: "package a4; type S struct{}; func (S) m(); var _ interface { m() } = S{}", err: "" },
        struct { imported: &types::Package, src: string, err: string } { imported: nil, src: "package a5; type S struct{}; func (S) m(); var _ interface { n() } = S{}", err: "S does not implement interface{n()} (missing method n)" },
        struct { imported: &types::Package, src: string, err: string } { imported: bpkg, src: "package b1; import \"b\"; var _ interface { m() } = b.S{}", err: "b.S does not implement interface{m()} (missing method m) have M() want m()" },
        struct { imported: &types::Package, src: string, err: string } { imported: bpkg, src: "package b2; import \"b\"; var _ interface { M() } = b.S{}", err: "" },
        struct { imported: &types::Package, src: string, err: string } { imported: nil, src: "package b3; type S struct{}; func (S) M(); var _ interface { M() } = S{}", err: "" },
        struct { imported: &types::Package, src: string, err: string } { imported: nil, src: "package b4; type S struct{}; func (S) M(); var _ interface { m() } = S{}", err: "S does not implement interface{m()} (missing method m) have M() want m()" },
        struct { imported: &types::Package, src: string, err: string } { imported: nil, src: "package b5; type S struct{}; func (S) M(); var _ interface { n() } = S{}", err: "S does not implement interface{n()} (missing method n)" }
    ]
    for test in tests {
        let mutable conf = Config { importer: ImportHelper { pkg: test.imported } }
        let (mutable pkg, err) = typecheck(test.src, &conf, nil)
        if err == nil {
            if test.err != "" {
                t.common.errorf("package %s: got no error, want %q", pkg.name(), test.err)
            }
            continue
        }
        if test.err == "" {
            t.common.errorf("package %s: got %q, want not error", pkg.name(), err.error())
        }
        let mutable errmsg = strings::replace_all(err.error(), "\n", " ")
        errmsg = strings::replace_all(errmsg, "\t", "")
        if not strings::contains(errmsg, test.err) {
            t.common.errorf("package %s: got %q, want %q", pkg.name(), errmsg, test.err)
        }
    }
}

export function test_issue64759(t: &testing::T) {
    const SRC = "\n//go:build go1.18\npackage p\n\nfunc f[S ~[]E, E any](S) {}\n\nfunc _() {\n\tf([]string{})\n}\n"
    let mutable conf = Config { go_version: "go1.17" }
    must_typecheck(SRC, &conf, nil)
}

export function test_issue68334(mutable t: &testing::T) {
    const SRC = "\npackage p\n\nfunc f(x int) {\n\tfor i, j := range x {\n\t\t_, _ = i, j\n\t}\n\tvar a, b int\n\tfor a, b = range x {\n\t\t_, _ = a, b\n\t}\n}\n"
    let mutable got = ""
    let mutable conf = Config { go_version: "go1.21", error: function(err: Error) {
        got += err.error() + "\n"
    } }
    typecheck(SRC, &conf, nil)
    let want = "p:5:20: cannot range over x (variable of type int): requires go1.22 or later\n" + "p:9:19: cannot range over x (variable of type int): requires go1.22 or later\n"
    if got != want {
        t.common.errorf("got: %s want: %s", got, want)
    }
}

export function test_issue68877(mutable t: &testing::T) {
    const SRC = "\npackage p\n\ntype (\n\tS struct{}\n\tA = S\n\tT A\n)"
    let mutable pkg = must_typecheck(SRC, nil, nil)
    let mutable t_1 = assert_as<&TypeName>(pkg.scope().lookup("T"))
    let got = t_1.string()
    const WANT = "type p.T struct{}"
    if got != WANT {
        t.common.errorf("got %s, want %s", got, WANT)
    }
}

export function test_issue69092(mutable t: &testing::T) {
    const SRC = "\npackage p\n\nvar _ = T{{x}}\n"
    let fset = token::new_file_set()
    let file = must_parse(fset, SRC)
    let mutable conf = Config { error: function(err: Error) {
    } }
    let mutable info = Info { types: ({ast::Expr: TypeAndValue})::new() }
    conf.check("p", fset, [file], &info)
    let outer = assert_as<&ast::CompositeLit>((assert_as<&ast::ValueSpec>((assert_as<&ast::GenDecl>(file.decls[0])).specs[0])).values[0])
    let inner = outer.elts[0]
    let (tv, ok) = info.types[inner]
    if not ok {
        t.common.fatal("no type found for {x}")
    }
    if tv.type != typ[INVALID] {
        t.common.fatalf("unexpected type for {x}: %s", tv.type)
    }
}

export function test_issue72978(mutable t: &testing::T) {
    const SRC = "\npackage p\n\ntype (\n\tgenericG[T, U any] struct { x T; y U }\n\tG1 genericG[int, string]\n\tG2 = G1\n)\n\nfunc genericF[T, U any]() {}\nvar f = genericF[string, float64]\n"
    let mutable pkg = must_typecheck(SRC, nil, nil)
    for name in ["G1", "G2", "f"] {
        function() {
            let typ = pkg.scope().lookup(name).type()
            let (_, err) = instantiate(nil, typ, [typ[BOOL], typ[INT]], true)
            if err == nil {
                t.common.errorf("%s[bool, int]: got no error", name)
                return
            }
            let want = fmt::sprintf("cannot instantiate non-generic %s: has no type parameters", typ)
            if err.error() != want {
                t.common.errorf("%s[bool, int]: got %q, want %q", name, err.error(), want)
            }
        }()
    }
}
