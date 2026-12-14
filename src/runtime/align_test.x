// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/align_test.go
module runtime_test

import go.ast
import go.build
import go.importer
import go.parser
import go.printer
import go.token
import go.types
import internal.testenv
import os
import regexp
import runtime
import strings
import testing
import unsafe as _

//go:linkname test_atomic_alignment runtime.TestAtomicAlignment
// Check that 64-bit fields on which we apply atomic operations
// are aligned to 8 bytes. This can be a problem on 32-bit systems.
export function test_atomic_alignment(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let mutable checked = ({string: boolean})::new()
    let (x, mutable err) = os::read_file("./align_runtime_test.go")
    if err != nil {
        t.fatalf("read failed: %v", err)
    }
    let mutable field_desc = ({integer: string})::new()
    let mutable r = regexp::must_compile("unsafe[.]Offsetof[(](\\w+){}[.](\\w+)[)]")
    let mutable matches = r.find_all_string_submatch(x as string, -1)
    for (i, v) in matches {
        checked["field runtime." + v[1] + "." + v[2]] = true
        field_desc[i] = v[1] + "." + v[2]
    }
    let mutable var_desc = ({integer: string})::new()
    r = regexp::must_compile("unsafe[.]Pointer[(]&(\\w+)[)]")
    matches = r.find_all_string_submatch(x as string, -1)
    for (i, v) in matches {
        checked["var " + v[1]] = true
        var_desc[i] = v[1]
    }
    for (i, d) in runtime::atomic_fields {
        if d % 8 != 0 {
            t.errorf("field alignment of %s failed: offset is %d", field_desc[i], d)
        }
    }
    for (i, p) in runtime::atomic_variables {
        if (p as uintptr) % 8 != 0 {
            t.errorf("variable alignment of %s failed: address is %x", var_desc[i], p)
        }
    }
    let fset = token::new_file_set()
    let mutable m: {string: &ast::Package} = nil
    (m, err) = parser::parse_dir(fset, ".", nil, 0)
    if err != nil {
        t.fatalf("parsing runtime failed: %v", err)
    }
    let pkg = m["runtime"]
    let mutable file_map = ({string: boolean})::new()
    for f in buildable_files(t, ".") {
        file_map[f] = true
    }
    let mutable files: [&ast::File] = nil
    for (fname, f) in pkg.files {
        if file_map[fname] {
            files = files.appending(f)
        }
    }
    let mutable info = types::Info {}
    info.types = ({ast::Expr: types::TypeAndValue})::new()
    let mutable conf = types::Config { importer: importer::default() }
    (_, err) = conf.check("runtime", fset, files, &info)
    if err != nil {
        t.fatalf("typechecking runtime failed: %v", err)
    }
    let mutable v = Visitor { t: t, fset: fset, types: info.types, checked: checked }
    ast::walk(&v, pkg)
}

export struct Visitor {
    fset: &token::FileSet,
    types: {ast::Expr: types::TypeAndValue},
    checked: {string: boolean},
    t: &testing::T,
}

export function (mutable v: &Visitor).visit(n: ast::Node) -> ast::Visitor {
    let (c, mutable ok) = try_as<&ast::CallExpr>(n)
    if not ok {
        return v
    }
    let mutable f: &ast::SelectorExpr = nil
    (f, ok) = try_as<&ast::SelectorExpr>(c.fun)
    if not ok {
        return v
    }
    let mutable p: &ast::Ident = nil
    (p, ok) = try_as<&ast::Ident>(f.x)
    if not ok {
        return v
    }
    if p.name != "atomic" {
        return v
    }
    if not strings::has_suffix(f.sel.name, "64") {
        return v
    }
    let a = c.args[0]
    {
        let (u, ok) = try_as<&ast::UnaryExpr>(a)
        if ok and u.op == token::AND {
            v.check_addr(u.x)
            return v
        }
    }
    v.t.logf("unchecked atomic operation %s %v", v.fset.position(n.pos()), v.print(n))
    return v
}

// Visitor.check_addr checks to make sure n is a properly aligned address for a 64-bit atomic operation.
function (mutable v: &Visitor).check_addr(n: ast::Node) {
    {
        let n = n
        when n is {
            &ast::IndexExpr as n => {
                v.check_addr(n.x)
                return
            }
            &ast::Ident as n => {
                let key = "var " + v.print(n)
                if not v.checked[key] {
                    v.t.errorf("unchecked variable %s %s", v.fset.position(n.pos()), key)
                }
                return
            }
            &ast::SelectorExpr as n => {
                let mutable t = v.types[n.x].type
                if t == nil {
                    return
                }
                {
                    let (mutable p, ok) = try_as<&types::Pointer>(t)
                    if ok {
                        t = p.elem()
                    } else {
                        v.check_addr(n.x)
                    }
                }
                if t.underlying() == t {
                    v.t.errorf("analysis can't handle unnamed type %s %v", v.fset.position(n.pos()), t)
                }
                let key = "field " + t.string() + "." + n.sel.name
                if not v.checked[key] {
                    v.t.errorf("unchecked field %s %s", v.fset.position(n.pos()), key)
                }
            }
            _ => {
                v.t.errorf("unchecked atomic address %s %v", v.fset.position(n.pos()), v.print(n))
            }
        }
    }
}

function (v: &Visitor).print(n: ast::Node) -> string {
    let mutable b = strings::Builder {}
    printer::fprint(&b, v.fset, n)
    return b.string()
}

//go:linkname buildable_files runtime.buildableFiles
// buildable_files returns the list of files in the given directory
// that are actually used for the build, given GOOS/GOARCH restrictions.
function buildable_files(mutable t: &testing::T, dir: string) -> [string] {
    let mutable ctxt = build::default
    ctxt.cgo_enabled = true
    let (pkg, err) = ctxt.import_dir(dir, 0)
    if err != nil {
        t.fatalf("can't find buildable files: %v", err)
    }
    return pkg.go_files
}
