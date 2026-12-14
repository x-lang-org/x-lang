// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/package.go
module types2

import fmt

// A Package describes a Go package.
export struct Package {
    path_field: string,
    name_field: string,
    scope_field: &Scope,
    imports_field: [&Package],
    complete_field: boolean,
    fake: boolean,
    cgo: boolean,
    go_version_field: string,
}

// new_package returns a new Package for the given package path and name.
// The package is not complete and contains no explicit imports.
export function new_package(path: string, name: string) -> &Package {
    let scope = new_scope(universe, nopos, nopos, fmt::sprintf("package %q", path))
    return &Package { path_field: path, name_field: name, scope_field: scope }
}

// Package.path returns the package path.
export function (pkg: &Package).path() -> string {
    return pkg.path_field
}

// Package.name returns the package name.
export function (pkg: &Package).name() -> string {
    return pkg.name_field
}

// Package.set_name sets the package name.
export function (mutable pkg: &Package).set_name(name: string) {
    pkg.name_field = name
}

// Package.go_version returns the minimum Go version required by this package.
// If the minimum version is unknown, GoVersion returns the empty string.
// Individual source files may specify a different minimum Go version,
// as reported in the [go/ast.File.GoVersion] field.
export function (pkg: &Package).go_version() -> string {
    return pkg.go_version_field
}

// Package.scope returns the (complete or incomplete) package scope
// holding the objects declared at package level (TypeNames,
// Consts, Vars, and Funcs).
// For a nil pkg receiver, Scope returns the Universe scope.
export function (pkg: &Package).scope() -> &Scope {
    if pkg != nil {
        return pkg.scope_field
    }
    return universe
}

// A package is complete if its scope contains (at least) all
// exported objects; otherwise it is incomplete.
export function (pkg: &Package).complete() -> boolean {
    return pkg.complete_field
}

// Package.mark_complete marks a package as complete.
export function (mutable pkg: &Package).mark_complete() {
    pkg.complete_field = true
}

// Package.imports returns the list of packages directly imported by
// pkg; the list is in source order.
// If pkg was loaded from export data, Imports includes packages that
// provide package-level objects referenced by pkg. This may be more or
// less than the set of packages directly imported by pkg's source code.
// If pkg uses cgo and the FakeImportC configuration option
// was enabled, the imports list may contain a fake "C" package.
export function (pkg: &Package).imports() -> [&Package] {
    return pkg.imports_field
}

// Package.set_imports sets the list of explicitly imported packages to list.
// It is the caller's responsibility to make sure list elements are unique.
export function (mutable pkg: &Package).set_imports(list: [&Package]) {
    pkg.imports_field = list
}

export function (pkg: &Package).string() -> string {
    return fmt::sprintf("package %s (%q)", pkg.name_field, pkg.path_field)
}
