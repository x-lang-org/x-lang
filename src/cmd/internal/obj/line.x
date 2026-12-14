// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/line.go
module obj

import cmd.internal.goobj
import cmd.internal.src

// Link.add_import adds a package to the list of imported packages.
export function (mutable ctxt: &Link).add_import(pkg: string, fingerprint: goobj::FingerprintType) {
    ctxt.imports = ctxt.imports.appending(goobj::ImportedPkg { pkg: pkg, fingerprint: fingerprint })
}

// Link.get_file_index_and_line returns the relative file index (local to the CU), and
// the relative line number for a position (i.e., as adjusted by a //line
// directive). This is the file/line visible in the final binary (pcfile, pcln,
// etc).
function (mutable ctxt: &Link).get_file_index_and_line(xpos: src::XPos) -> (integer, int32) {
    let mutable pos = ctxt.innermost_pos(xpos)
    if not pos.is_known() {
        pos = src::Pos {}
    }
    return (pos.file_index(), pos.rel_line() as int32)
}
