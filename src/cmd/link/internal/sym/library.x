// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/sym/library.go
module sym

import cmd.internal.goobj

export struct Library {
    export objref: string,
    export srcref: string,
    export file: string,
    export pkg: string,
    export shlib: string,
    export fingerprint: goobj::FingerprintType,
    export autolib: [goobj::ImportedPkg],
    export imports: [&Library],
    export main: boolean,
    export units: [&CompilationUnit],
    export textp: [LoaderSym],
    export dup_text_syms: [LoaderSym],
}

export function (l: Library).string() -> string {
    return l.pkg
}
