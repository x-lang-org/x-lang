// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/types/resolver_test.go
module types_test

import fmt
import go.ast
import go.token
import internal.testenv
import slices
import testing
import go.types as .

struct ResolveTestImporter {
    fset: &token::FileSet,
    importer: ImporterFrom,
    imported: {string: boolean},
}

export function (imp: &ResolveTestImporter).import(_: string) -> (&Package, Error) {
    panic("should not be called")
}

export function (mutable imp: &ResolveTestImporter).import_from(path: string, src_dir: string, mode: ImportMode) -> (&Package, Error) {
    if mode != 0 {
        panic("mode must be 0")
    }
    if imp.importer == nil {
        imp.importer = assert_as<ImporterFrom>(default_importer(fset))
        imp.imported = ({string: boolean})::new()
    }
    let (pkg, err) = imp.importer.import_from(path, src_dir, mode)
    if err != nil {
        return (nil, err)
    }
    imp.imported[path] = true
    return (pkg, nil)
}

export function test_resolve_idents(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let sources = [
        "\n\t\tpackage p\n\t\timport \"fmt\"\n\t\timport \"math\"\n\t\tconst pi = math.Pi\n\t\tfunc sin(x float64) float64 {\n\t\t\treturn math.Sin(x)\n\t\t}\n\t\tvar Println = fmt.Println\n\t\t",
        "\n\t\tpackage p\n\t\timport \"fmt\"\n\t\ttype errorStringer struct { fmt.Stringer; error }\n\t\tfunc f() string {\n\t\t\t_ = \"foo\"\n\t\t\treturn fmt.Sprintf(\"%d\", g())\n\t\t}\n\t\tfunc g() (x int) { return }\n\t\t",
        "\n\t\tpackage p\n\t\timport . \"go/parser\"\n\t\timport \"sync\"\n\t\tfunc h() Mode { return ImportsOnly }\n\t\tvar _, x int = 1, 2\n\t\tfunc init() {}\n\t\ttype T struct{ *sync.Mutex; a, b, c int}\n\t\ttype I interface{ m() }\n\t\tvar _ = T{a: 1, b: 2, c: 3}\n\t\tfunc (_ T) m() {}\n\t\tfunc (T) _() {}\n\t\tvar i I\n\t\tvar _ = i.m\n\t\tfunc _(s []int) { for i, x := range s { _, _ = i, x } }\n\t\tfunc _(x interface{}) {\n\t\t\tswitch x := x.(type) {\n\t\t\tcase int:\n\t\t\t\t_ = x\n\t\t\t}\n\t\t\tswitch {} // implicit 'true' tag\n\t\t}\n\t\t",
        "\n\t\tpackage p\n\t\ttype S struct{}\n\t\tfunc (T) _() {}\n\t\tfunc (T) _() {}\n\t\t",
        "\n\t\tpackage p\n\t\tfunc _() {\n\t\tL0:\n\t\tL1:\n\t\t\tgoto L0\n\t\t\tfor {\n\t\t\t\tgoto L1\n\t\t\t}\n\t\t\tif true {\n\t\t\t\tgoto L2\n\t\t\t}\n\t\tL2:\n\t\t}\n\t\t"
    ]
    let pkgnames = ["fmt", "math"]
    let mutable fset = token::new_file_set()
    let mutable files: [&ast::File] = nil
    for src in sources {
        files = files.appending(must_parse(fset, src))
    }
    let importer = &ResolveTestImporter { fset: fset }
    let mutable conf = Config { importer: importer }
    let uses = ({&ast::Ident: Object})::new()
    let defs = ({&ast::Ident: Object})::new()
    let (_, err) = conf.check("testResolveIdents", fset, files, &Info { defs: defs, uses: uses })
    if err != nil {
        t.common.fatal(err)
    }
    for name in pkgnames {
        if not importer.imported[name] {
            t.common.errorf("package %s not imported", name)
        }
    }
    for f in files {
        ast::inspect(f, function(n: ast::Node) -> boolean {
            {
                let (mutable s, ok) = try_as<&ast::SelectorExpr>(n)
                if ok {
                    {
                        let (mutable x, ok) = try_as<&ast::Ident>(s.x)
                        if ok {
                            let obj = uses[x]
                            if obj == nil {
                                t.common.errorf("%s: unresolved qualified identifier %s", fset.position(x.pos()), x.name)
                                return false
                            }
                            {
                                let (_, ok) = try_as<&PkgName>(obj)
                                if ok and uses[s.sel] == nil {
                                    t.common.errorf("%s: unresolved selector %s", fset.position(s.sel.pos()), s.sel.name)
                                    return false
                                }
                            }
                            return false
                        }
                    }
                    return true
                }
            }
            return true
        })
    }
    for (id, obj) in uses {
        if obj == nil {
            t.common.errorf("%s: Uses[%s] == nil", fset.position(id.pos()), id.name)
        }
    }
    let mutable both: [string] = nil
    for f in files {
        ast::inspect(f, function(n: ast::Node) -> boolean {
            {
                let (mutable x, ok) = try_as<&ast::Ident>(n)
                if ok {
                    let mutable objects: integer = 0
                    {
                        let (_, found) = uses[x]
                        if found {
                            objects |= 1
                            uses.remove(x)
                        }
                    }
                    {
                        let (_, found) = defs[x]
                        if found {
                            objects |= 2
                            defs.remove(x)
                        }
                    }
                    if objects == 0 {
                        t.common.errorf("%s: unresolved identifier %s", fset.position(x.pos()), x.name)
                    } else if objects == 3 {
                        both = both.appending(x.name)
                    }
                    return false
                }
            }
            return true
        })
    }
    slices::sort(both)
    {
        let got = fmt::sprint(both)
        let want = "[Mutex Stringer error]"
        if got != want {
            t.common.errorf("simultaneous uses/defs = %s, want %s", got, want)
        }
    }
    for x in uses.keys() {
        t.common.errorf("%s: identifier %s not present in source", fset.position(x.pos()), x.name)
    }
    for x in defs.keys() {
        t.common.errorf("%s: identifier %s not present in source", fset.position(x.pos()), x.name)
    }
}
