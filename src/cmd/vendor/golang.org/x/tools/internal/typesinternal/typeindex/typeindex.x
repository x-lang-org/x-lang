// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package typeindex provides an [Index] of type information for a
// package, allowing efficient lookup of, say, whether a given symbol
// is referenced and, if so, where from; or of the [inspector.Cursor] for
// the declaration of a particular [types.Object] symbol.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/typesinternal/typeindex/typeindex.go
module typeindex

import encoding.binary
import go.ast
import go.types
import iter
import "golang.org/x/tools/go/ast/edge"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/typesinternal"

// new constructs an Index for the package of type-annotated syntax
// TODO(adonovan): accept a FileSet too?
// We regret not requiring one in inspector.New.
export function new(mutable inspect: &inspector::Inspector, pkg: &types::Package, mutable info: &types::Info) -> &Index {
    let mutable ix = &Index {
        inspect: inspect,
        info: info,
        packages: ({string: &types::Package})::new(),
        def_field: ({types::Object: inspector::Cursor})::new(),
        uses_field: ({types::Object: &Uses})::new(),
    }
    let add_package = function(mutable pkg2: &types::Package) {
        if pkg2 != nil and pkg2 != pkg {
            ix.packages[pkg2.path()] = pkg2
        }
    }
    for cur in inspect.root().preorder(nil as &ast::ImportSpec, nil as &ast::Ident) {
        when cur.node() is {
            &ast::ImportSpec as n => {
                {
                    let mutable pkgname = info.pkg_name_of(n)
                    if pkgname != nil {
                        add_package(pkgname.imported())
                    }
                }
            }
            &ast::Ident as n => {
                {
                    let obj = info.defs[n]
                    if obj != nil {
                        ix.def_field[obj] = cur
                    }
                }
                {
                    let mutable obj = info.uses[n]
                    if obj != nil {
                        if not typesinternal::is_package_level(obj) {
                            add_package(obj.pkg())
                        }
                        loop {
                            let (mutable us, mutable ok) = ix.uses_field[obj]
                            if not ok {
                                us = &Uses {}
                                us.code = us.initial[..<0]
                                ix.uses_field[obj] = us
                            }
                            let delta = cur.index() - us.last
                            if delta < 0 {
                                panic("non-monotonic")
                            }
                            us.code = binary::append_uvarint(us.code, delta as uint64)
                            us.last = cur.index()
                            (obj, ok) = object_origin(obj)
                            if not ok {
                                break
                            }
                        }
                    }
                }
            }
        }
    }
    return ix
}

// object_origin returns the generic object for obj if it is a field or
// method of an instantied type; zero otherwise.
// (This operation is appropriate only for selections.
// Lexically resolved references always resolve to the generic.
// Although Named and Alias types also use Origin to express
// an instance/generic distinction, that's in the domain
// of Types; their TypeName objects always refer to the generic.)
function object_origin(obj: types::Object) -> (types::Object, boolean) {
    let mutable origin: types::Object = nil
    when obj is {
        &types::Func as obj => {
            if obj.signature().recv() != nil {
                origin = obj.origin()
            }
        }
        &types::Var as obj => {
            if obj.is_field() {
                origin = obj.origin()
            }
        }
    }
    if origin != nil and origin != obj {
        return (origin, true)
    }
    return (nil, false)
}

// An Index holds an index mapping `types::Object` symbols to their syntax.
// In effect, it is the inverse of `types::Info`.
export struct Index {
    inspect: &inspector::Inspector,
    info: &types::Info,
    packages: {string: &types::Package},
    def_field: {types::Object: inspector::Cursor},
    uses_field: {types::Object: &Uses},
}

// A uses holds the list of Cursors of Idents that use a given symbol.
// The Uses map of `types::Info` is substantial, so it pays to compress
// its inverse mapping here, both in space and in CPU due to reduced
// allocation. A Cursor is 2 words; a Cursor.Index is 4 bytes; but
// since Cursors are naturally delivered in ascending order, we can
// use varint-encoded deltas at a cost of only ~1.7-2.2 bytes per use.
// Many variables have only one or two uses, so their encoded uses may
// fit in the 4 bytes of initial, saving further CPU and space
// essentially for free since the struct's size class is 4 words.
struct Uses {
    code: [byte],
    last: int32,
    initial: [byte; 4],
}

// Index.uses returns the sequence of Cursors of `&ast::Ident`s in this package
// that refer to obj. If obj is nil, the sequence is empty.
// Uses, unlike the Uses field of `types::Info`, records additional
// entries mapping fields and methods of generic types to references
// through their corresponding instantiated objects.
export function (mutable ix: &Index).uses(obj: types::Object) -> iter::Seq<inspector::Cursor> {
    return function(yield: (inspector::Cursor) -> boolean) {
        {
            let uses = ix.uses_field[obj]
            if uses != nil {
                let mutable last: int32 = 0
                {
                    let mutable code = uses.code
                    while code.length() > 0 {
                        let (delta, n) = binary::uvarint(code)
                        last += delta as int32
                        if not yield(ix.inspect.at(last)) {
                            return
                        }
                        code = code[n..]
                    }
                }
            }
        }
    }
}

// Index.used reports whether any of the specified objects are used, in
// other words, obj != nil && Uses(obj) is non-empty for some obj in objs.
// (This treatment of nil allows Used to be called directly on the
// result of `Index.object` so that analyzers can conveniently skip
// packages that don't use a symbol of interest.)
export function (ix: &Index).used(objs: [types::Object]...) -> boolean {
    for obj in objs {
        if obj != nil and ix.uses_field[obj] != nil {
            return true
        }
    }
    return false
}

// Index.def returns the Cursor of the `&ast::Ident` in this package
// that declares the specified object, if any.
export function (ix: &Index).def(obj: types::Object) -> (inspector::Cursor, boolean) {
    let (cur, ok) = ix.def_field[obj]
    return (cur, ok)
}

// Index.package returns the package of the specified path,
// or nil if it is not referenced from this package.
export function (ix: &Index).package(path: string) -> &types::Package {
    return ix.packages[path]
}

// Index.object returns the package-level symbol name within the package of
// the specified path, or nil if the package or symbol does not exist
// or is not visible from this package.
export function (mutable ix: &Index).object(path: string, name: string) -> types::Object {
    {
        let mutable pkg = ix.package(path)
        if pkg != nil {
            return pkg.scope().lookup(name)
        }
    }
    return nil
}

// Index.selection returns the named method or field belonging to the
// package-level type returned by Object(path, typename).
export function (mutable ix: &Index).selection(path: string, typename: string, name: string) -> types::Object {
    {
        let obj = ix.object(path, typename)
        if obj != nil {
            {
                let (mutable tname, ok) = try_as<&types::TypeName>(obj)
                if ok {
                    let (obj, _, _) = types::lookup_field_or_method(tname.object.type(), true, obj.pkg(), name)
                    return obj
                }
            }
        }
    }
    return nil
}

// Index.calls returns the sequence of cursors for *ast.CallExpr nodes that
// call the specified callee, as defined by `typeutil::callee`.
// If callee is nil, the sequence is empty.
export function (mutable ix: &Index).calls(callee: types::Object) -> iter::Seq<inspector::Cursor> {
    return function(yield: (inspector::Cursor) -> boolean) {
        for cur in ix.uses(callee) {
            cur = astutil::unparen_enclosing_cursor(cur)
            if cur.parent_edge_kind() == edge::SELECTOR_EXPR_SEL {
                cur = astutil::unparen_enclosing_cursor(cur.parent())
            }
            {
                let ek = cur.parent_edge_kind()
                if ek == edge::INDEX_EXPR_X or ek == edge::INDEX_LIST_EXPR_X {
                    cur = astutil::unparen_enclosing_cursor(cur.parent())
                }
            }
            if cur.parent_edge_kind() == edge::CALL_EXPR_FUN {
                let cur_call = cur.parent()
                let call = assert_as<&ast::CallExpr>(cur_call.node())
                if typeutil::callee(ix.info, call) == callee {
                    if not yield(cur_call) {
                        return
                    }
                }
            }
        }
    }
}
