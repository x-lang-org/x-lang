// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements NewPackage.

// Translated from go1.27.5 src/go/ast/resolve.go
module ast

import fmt
import go.scanner
import go.token
import strconv

struct PkgBuilder {
    fset: &token::FileSet,
    errors: scanner::ErrorList,
}

function (mutable p: &PkgBuilder).error(pos: token::Pos, msg: string) {
    p.errors.add(p.fset.position(pos), msg)
}

function (mutable p: &PkgBuilder).errorf(pos: token::Pos, format: string, args: [any]...) {
    p.error(pos, fmt::sprintf(format, args...))
}

function (mutable p: &PkgBuilder).declare(mutable scope: &Scope, mutable alt_scope: &Scope, mutable obj: &Object) {
    let mutable alt = scope.insert(obj)
    if alt == nil and alt_scope != nil {
        alt = alt_scope.lookup(obj.name)
    }
    if alt != nil {
        let mutable prev_decl = ""
        {
            let pos = alt.pos()
            if pos.is_valid() {
                prev_decl = fmt::sprintf("\n\tprevious declaration at %s", p.fset.position(pos))
            }
        }
        p.error(obj.pos(), fmt::sprintf("%s redeclared in this block%s", obj.name, prev_decl))
    }
}

function resolve(mutable scope: &Scope, mutable ident: &Ident) -> boolean {
    while scope != nil {
        {
            let obj = scope.lookup(ident.name)
            if obj != nil {
                ident.obj = obj
                return true
            }
        }
        scope = scope.outer
    }
    return false
}

// An Importer resolves import paths to package Objects.
// The imports map records the packages already imported,
// indexed by package id (canonical import path).
// An Importer must determine the canonical import path and
// check the map to see if it is already present in the imports map.
// If so, the Importer can return the map entry. Otherwise, the
// Importer should load the package data for the given path into
// a new *`Object` (pkg), record pkg in the imports map, and then
// return pkg.
// Deprecated: use the type checker [go/types] instead; see `Object`.
export type Importer = ({string: &Object}, string) -> (&Object, Error)

// new_package creates a new `Package` node from a set of `File` nodes. It resolves
// unresolved identifiers across files and updates each file's Unresolved list
// accordingly. If a non-nil importer and universe scope are provided, they are
// used to resolve identifiers not declared in any of the package files. Any
// remaining unresolved identifiers are reported as undeclared. If the files
// belong to different packages, one package name is selected and files with
// different package names are reported and then ignored.
// The result is a package node and a `scanner::ErrorList` if there were errors.
// Deprecated: use the type checker [go/types] instead; see `Object`.
export function new_package(fset: &token::FileSet, files: {string: &File}, importer: Importer, universe: &Scope) -> (&Package, Error) {
    let mutable p = PkgBuilder {}
    p.fset = fset
    let mutable pkg_name = ""
    let mutable pkg_scope = new_scope(universe)
    for file in files.values() {
        {
            let name = file.name.name
            when {
                pkg_name == "" => {
                    pkg_name = name
                }
                name != pkg_name => {
                    p.errorf(file.package, "package %s; expected %s", name, pkg_name)
                    continue
                }
            }
        }
        for obj in file.scope.objects.values() {
            p.declare(pkg_scope, nil, obj)
        }
    }
    let imports = ({string: &Object})::new()
    for file in files.values() {
        if file.name.name != pkg_name {
            continue
        }
        let mutable import_errors = false
        let file_scope = new_scope(pkg_scope)
        for spec in file.imports {
            if importer == nil {
                import_errors = true
                continue
            }
            let (path, _) = strconv::unquote(spec.path.value)
            let (pkg, err) = importer(imports, path)
            if err != nil {
                p.errorf(spec.path.pos(), "could not import %s (%s)", path, err)
                import_errors = true
                continue
            }
            let mutable name = pkg.name
            if spec.name != nil {
                name = spec.name.name
            }
            if name == "." {
                for obj in (assert_as<&Scope>(pkg.data)).objects.values() {
                    p.declare(file_scope, pkg_scope, obj)
                }
            } else if name != "_" {
                let mutable obj = new_obj(PKG, name)
                obj.decl = spec
                obj.data = pkg.data
                p.declare(file_scope, pkg_scope, obj)
            }
        }
        if import_errors {
            pkg_scope.outer = nil
        }
        let mutable i = 0
        for ident in file.unresolved {
            if not resolve(file_scope, ident) {
                p.errorf(ident.pos(), "undeclared name: %s", ident.name)
                file.unresolved[i] = ident
                i += 1
            }
        }
        file.unresolved = file.unresolved[0..<i]
        pkg_scope.outer = universe
    }
    p.errors.sort()
    return (&Package { name: pkg_name, scope: pkg_scope, imports: imports, files: files }, p.errors.err())
}
