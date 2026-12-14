// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements support functionality for iimport.go.

// Translated from go1.27.5 src/cmd/compile/internal/importer/support.go
module importer

import cmd.compile.internal.base
import cmd.compile.internal.types2
import go.token
import internal.pkgbits

function assert(p: boolean) {
    base::assert(p)
}

const DELTA_NEW_FILE = -64

// Synthesize a token.Pos
struct FakeFileSet {
    fset: &token::FileSet,
    files: {string: &token::File},
}

struct AnyType {}

export function (t: AnyType).underlying() -> types2::Type {
    return t
}

export function (t: AnyType).string() -> string {
    return "any"
}

// See cmd/compile/internal/noder.derivedInfo.
struct DerivedInfo {
    idx: pkgbits::Index,
    needed: boolean,
}

// See cmd/compile/internal/noder.typeInfo.
struct TypeInfo {
    idx: pkgbits::Index,
    derived: boolean,
}
