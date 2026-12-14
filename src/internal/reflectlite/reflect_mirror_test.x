// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/reflectlite/reflect_mirror_test.go
module reflectlite_test

import fmt
import go.ast
import go.parser
import go.token
import io.fs
import os
import path.filepath
import runtime
import slices
import strings
import sync
import testing
import unsafe as _

//go:linkname type_names internal/reflectlite.typeNames
let type_names = [
    "uncommonType", "arrayType", "chanType", "funcType", "interfaceType", "ptrType",
    "sliceType", "structType"
]

struct Visitor {
    m: {string: {string: boolean}},
}

//go:linkname new_visitor internal/reflectlite.newVisitor
function new_visitor() -> Visitor {
    let mutable v = Visitor {}
    v.m = ({string: {string: boolean}})::new()
    return v
}

function (v: Visitor).filter(name: string) -> boolean {
    return slices::contains(type_names, name)
}

export function (mutable v: Visitor).visit(n: ast::Node) -> ast::Visitor {
    when n is {
        &ast::TypeSpec as x => {
            if v.filter(x.name.string()) {
                {
                    let (st, ok) = try_as<&ast::StructType>(x.type)
                    if ok {
                        v.m[x.name.string()] = ({string: boolean})::new()
                        for field in st.fields.list {
                            let mutable k = fmt::sprintf("%s", field.type)
                            if field.names.length() > 0 {
                                k = field.names[0].name
                            }
                            v.m[x.name.string()][k] = true
                        }
                    }
                }
            }
        }
    }
    return v
}

//go:linkname load_types internal/reflectlite.loadTypes
function load_types(path: string, pkg_name: string, v: Visitor) {
    let fset = token::new_file_set()
    let filter = function(fi: fs::FileInfo) -> boolean {
        return strings::has_suffix(fi.name(), ".go")
    }
    let (pkgs, err) = parser::parse_dir(fset, path, filter, 0)
    if err != nil {
        panic(err)
    }
    let pkg = pkgs[pkg_name]
    for f in pkg.files.values() {
        ast::walk(v, f)
    }
}

//go:linkname test_mirror_with_reflect internal/reflectlite.TestMirrorWithReflect
export function test_mirror_with_reflect(mutable t: &testing::T) {
    t.skipf("reflect and reflectlite are out of sync for now")
    let reflect_dir = filepath::join(runtime::goroot(), "src", "reflect")
    {
        let (_, err) = os::stat(reflect_dir)
        if os::is_not_exist(err) {
            t.skipf("GOROOT source not present")
        }
    }
    let mutable wg = sync::WaitGroup {}
    let rl = new_visitor()
    let r = new_visitor()
    for tc in [struct { path: string, pkg: string, v: Visitor } { path: ".", pkg: "reflectlite", v: rl }, struct { path: string, pkg: string, v: Visitor } { path: reflect_dir, pkg: "reflect", v: r }] {
        wg.add(1)
        concurrently { function() {
            defer wg.done()
            load_types(tc.path, tc.pkg, tc.v)
        }() }
    }
    wg.wait()
    if rl.m.length() != r.m.length() {
        t.fatalf("number of types mismatch, reflect: %d, reflectlite: %d (%+v, %+v)", r.m.length(), rl.m.length(), r.m, rl.m)
    }
    for typ_name in r.m.keys() {
        if r.m[typ_name].length() != rl.m[typ_name].length() {
            t.errorf("type %s number of fields mismatch, reflect: %d, reflectlite: %d", typ_name, r.m[typ_name].length(), rl.m[typ_name].length())
            continue
        }
        for field in r.m[typ_name].keys() {
            {
                let (_, ok) = rl.m[typ_name][field]
                if not ok {
                    t.errorf("Field mismatch, reflect have \"%s\", relectlite does not.", field)
                }
            }
        }
    }
}
