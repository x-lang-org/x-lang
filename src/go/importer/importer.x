// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package importer provides access to export data importers.
//
// These functions, which are mostly deprecated, date from before the
// introduction of modules in release Go 1.11. They should no longer
// be relied on except for use in test cases using small programs that
// depend only on the standard library. For reliable module-aware
// loading of type information, use the packages.Load function from
// golang.org/x/tools/go/packages.

// Translated from go1.27.5 src/go/importer/importer.go
module importer

import go.build
import go.internal.gccgoimporter
import go.internal.gcimporter
import go.internal.srcimporter
import go.token
import go.types
import io
import runtime

// A Lookup function returns a reader to access package data for
// a given import path, or an error if no matching package is found.
export type Lookup = (string) -> (io::ReadCloser, Error)

// for_compiler returns an Importer for importing from installed packages
// for the compilers "gc" and "gccgo", or for importing directly
// from the source if the compiler argument is "source". In this
// latter case, importing may fail under circumstances where the
// exported API is not entirely defined in pure Go source code
// (if the package API depends on cgo-defined entities, the type
// checker won't have access to those).
// The lookup function is called each time the resulting importer needs
// to resolve an import path. In this mode the importer can only be
// invoked with canonical import paths (not relative or absolute ones);
// it is assumed that the translation to canonical import paths is being
// done by the client of the importer.
// A lookup function must be provided for correct module-aware
// operation. Providing a nil value for lookup is deprecated but, for
// backwards-compatibility, the importer will in this case attempt to
// resolve imports in the $GOPATH workspace.
export function for_compiler(fset: &token::FileSet, compiler: string, lookup: Lookup) -> types::Importer {
    when compiler is {
        "gc" => {
            return &Gcimports { fset: fset, packages: ({string: &types::Package})::new(), lookup: lookup }
        }
        "gccgo" => {
            let mutable inst = gccgoimporter::GccgoInstallation {}
            {
                let err = inst.init_from_driver("gccgo")
                if err != nil {
                    return nil
                }
            }
            return &Gccgoimports { packages: ({string: &types::Package})::new(), importer: inst.get_importer(nil, nil), lookup: lookup }
        }
        "source" => {
            if lookup != nil {
                panic("source importer for custom import path lookup not supported (issue #13847).")
            }
            return srcimporter::new(&build::default, fset, ({string: &types::Package})::new())
        }
    }
    return nil
}

// for_item calls `for_compiler` with a new FileSet.
// Deprecated: Use `for_compiler`, which populates a FileSet
// with the positions of objects created by the importer.
//go:fix inline
export function for_item(compiler: string, lookup: Lookup) -> types::Importer {
    return for_compiler(token::new_file_set(), compiler, lookup)
}

// default returns an Importer for the compiler that built the running binary.
// If available, the result implements `types::ImporterFrom`.
// Default may be convenient for use in the simplest of cases, but
// most clients should instead use `for_compiler`, which accepts a
// `token::FileSet` from the caller; without it, all position
// information derived from the Importer will be incorrect and
// misleading. See also the package documentation.
export function default() -> types::Importer {
    return for_item(runtime::COMPILER, nil)
}

struct Gcimports {
    fset: &token::FileSet,
    packages: {string: &types::Package},
    lookup: Lookup,
}

export function (mutable m: &Gcimports).import(path: string) -> (&types::Package, Error) {
    return m.import_from(path, "", 0)
}

export function (m: &Gcimports).import_from(path: string, src_dir: string, mode: types::ImportMode) -> (&types::Package, Error) {
    if mode != 0 {
        panic("mode must be 0")
    }
    return gcimporter::import_item(m.fset, m.packages, path, src_dir, m.lookup)
}

struct Gccgoimports {
    packages: {string: &types::Package},
    importer: gccgoimporter::Importer,
    lookup: Lookup,
}

export function (mutable m: &Gccgoimports).import(path: string) -> (&types::Package, Error) {
    return m.import_from(path, "", 0)
}

export function (m: &Gccgoimports).import_from(path: string, src_dir: string, mode: types::ImportMode) -> (&types::Package, Error) {
    if mode != 0 {
        panic("mode must be 0")
    }
    return m.importer(m.packages, path, src_dir, m.lookup)
}
