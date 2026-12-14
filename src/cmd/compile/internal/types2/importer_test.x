// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements the (temporary) plumbing to get importing to work.

// Translated from go1.27.5 src/cmd/compile/internal/types2/importer_test.go
module types2_test

import cmd.compile.internal.importer as gcimporter
import cmd.compile.internal.types2
import io

function default_importer() -> types2::Importer {
    return &Gcimports { packages: ({string: &types2::Package})::new() }
}

struct Gcimports {
    packages: {string: &types2::Package},
    lookup: (string) -> (io::ReadCloser, Error),
}

export function (mutable m: &Gcimports).import(path: string) -> (&types2::Package, Error) {
    return m.import_from(path, "", 0)
}

export function (m: &Gcimports).import_from(path: string, src_dir: string, mode: types2::ImportMode) -> (&types2::Package, Error) {
    if mode != 0 {
        panic("mode must be 0")
    }
    return gcimporter::import_item(m.packages, path, src_dir, m.lookup)
}
