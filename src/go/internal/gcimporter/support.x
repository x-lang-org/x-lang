// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements support functionality for ureader.go.

// Translated from go1.27.5 src/go/internal/gcimporter/support.go
module gcimporter

import fmt
import go.token
import internal.pkgbits
import sync

function assert(b: boolean) {
    if not b {
        panic("assertion failed")
    }
}

function errorf(format: string, args: [any]...) {
    panic(fmt::sprintf(format, args...))
}

// Synthesize a token.Pos
struct FakeFileSet {
    fset: &token::FileSet,
    files: {string: &FileInfo},
}

struct FileInfo {
    file: &token::File,
    lastline: integer,
}

const MAXLINES = 64 * 1024

function (mutable s: &FakeFileSet).pos(file: string, mutable line: integer, column: integer) -> token::Pos {
    let mutable f = s.files[file]
    if f == nil {
        f = &FileInfo { file: s.fset.add_file(file, -1, MAXLINES) }
        s.files[file] = f
    }
    if line > MAXLINES {
        line = 1
    }
    if line > f.lastline {
        f.lastline = line
    }
    return (f.file.base() + line - 1) as token::Pos
}

function (s: &FakeFileSet).set_lines() {
    fake_lines_once.do(function() {
        fake_lines = ([integer])::with_length(MAXLINES)
        for i in 0..<fake_lines.length() {
            fake_lines[i] = i
        }
    })
    for f in s.files.values() {
        f.file.set_lines(fake_lines[..<f.lastline])
    }
}

let mutable fake_lines: [integer] = nil

let mutable fake_lines_once = sync::Once {}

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

// See cmd/compile/internal/types.SplitVargenSuffix.
function split_vargen_suffix(name: string) -> (string, string) {
    let mutable i = name.length()
    while i > 0 and name[i - 1] >= '0' and name[i - 1] <= '9' {
        i -= 1
    }
    const DOT = "·"
    if i >= DOT.length() and name[i - DOT.length()..<i] == DOT {
        i -= DOT.length()
        return (name[..<i], name[i..])
    }
    return (name, "")
}
