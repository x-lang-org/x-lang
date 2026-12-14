// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that //line directives with filenames
// containing ':' (Windows) are correctly parsed.
// (For a related issue, see test/fixedbugs/bug305.go)

// X 0.0.1 — test/fixedbugs/issue18149.x
module main

import fmt
import runtime
import strings

// Since go.dev/issue/70478, the compiler resolves a relative filename in a
//line directive against the directory of the source file, so the expected
// path may be a suffix of the actual filename rather than equal to it.
// Accept either an exact match or the file as a path-component suffix.
// Compiler-emitted paths are always slash-normalized (cmd/internal/objabi.AbsFile).
function check(file: string, line: integer) {
    let (_, f, l, ok) = runtime::caller(1)
    if not ok {
        panic("runtime.Caller(1) failed")
    }
    let want = "/" + strings::trim_prefix(file, "/")
    if (f != file and not strings::has_suffix(f, want)) or l != line {
        panic(fmt::sprintf("got %s:%d; want %s:%d (or suffix %s)", f, l, file, line, want))
    }
}

function main() {
    check("/foo/bar.go", 123)
    check("c:/foo/bar.go", 987)
}
