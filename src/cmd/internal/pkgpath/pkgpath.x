// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package pkgpath determines the package path used by gccgo/GoLLVM symbols.
// This package is not used for the gc compiler.

// Translated from go1.27.5 src/cmd/internal/pkgpath/pkgpath.go
module pkgpath

import bytes
import errors
import fmt
import os
import os.exec
import strings

// to_symbol_func returns a function that may be used to convert a
// package path into a string suitable for use as a symbol.
// cmd is the gccgo/GoLLVM compiler in use, and tmpdir is a temporary
// directory to pass to os.CreateTemp().
// For example, this returns a function that converts "net/http"
// into a string like "net..z2fhttp". The actual string varies for
// different gccgo/GoLLVM versions, which is why this returns a function
// that does the conversion appropriate for the compiler in use.
export function to_symbol_func(cmd: string, tmpdir: string) -> ((string) -> string, Error) {
    // To determine the scheme used by cmd, we compile a small
    // file and examine the assembly code. Older versions of gccgo
    // use a simple mangling scheme where there can be collisions
    // between packages whose paths are different but mangle to
    // the same string. More recent versions use a new mangler
    // that avoids these collisions.
    const FILEPAT = "*_gccgo_manglechck.go"
    let (mutable f, mutable err) = os::create_temp(tmpdir, FILEPAT)
    if err != nil {
        return (nil, err)
    }
    let gofilename = f.name()
    f.close()
    defer os::remove(gofilename)
    {
        let err = os::write_file(gofilename, MANGLE_CHECK_CODE as [byte], 0o644)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable command = exec::command(cmd, "-S", "-o", "-", gofilename)
    let mutable buf: [byte] = nil
    (buf, err) = command.output()
    if err != nil {
        return (nil, err)
    }
    if bytes::contains(buf, "go_0l_u00e4ufer.Run" as [byte]) {
        return (to_symbol_v3, nil)
    } else if bytes::contains(buf, "go.l..u00e4ufer.Run" as [byte]) {
        return (to_symbol_v2, nil)
    } else if bytes::contains(buf, "go.l__ufer.Run" as [byte]) {
        return (to_symbol_v1, nil)
    } else {
        return (nil, errors::new(cmd + ": unrecognized mangling scheme"))
    }
}

// MANGLE_CHECK_CODE is the package we compile to determine the mangling scheme.
const MANGLE_CHECK_CODE = "\npackage läufer\nfunc Run(x int) int {\n  return 1\n}\n"

// to_symbol_v1 converts a package path using the original mangling scheme.
function to_symbol_v1(ppath: string) -> string {
    let clean = function(r: character) -> character {
        when {
            'A' <= r and r <= 'Z' | 'a' <= r and r <= 'z' | '0' <= r and r <= '9' => {
                return r
            }
        }
        return '_'
    }
    return strings::map(clean, ppath)
}

// to_symbol_v2 converts a package path using the second mangling scheme.
function to_symbol_v2(ppath: string) -> string {
    let mutable bsl = strings::Builder {}
    let mutable changed = false
    for c in ppath {
        if ('A' <= c and c <= 'Z') or ('a' <= c and c <= 'z') or ('0' <= c and c <= '9') or c == '_' {
            bsl.write_byte(c as byte)
            continue
        }
        let mutable enc: string = ""
        when {
            c == '.' => {
                enc = ".x2e"
            }
            c < 0x80 => {
                enc = fmt::sprintf("..z%02x", c)
            }
            c < 0x10000 => {
                enc = fmt::sprintf("..u%04x", c)
            }
            _ => {
                enc = fmt::sprintf("..U%08x", c)
            }
        }
        bsl.write_string(enc)
        changed = true
    }
    if not changed {
        return ppath
    }
    return bsl.string()
}

// v3_underscore_codes maps from a character that supports an underscore
// encoding to the underscore encoding character.
let v3_underscore_codes = {
    '_': '_',
    '.': '0',
    '/': '1',
    '*': '2',
    ',': '3',
    '{': '4',
    '}': '5',
    '[': '6',
    ']': '7',
    '(': '8',
    ')': '9',
    '"': 'a',
    ' ': 'b',
    ';': 'c',
}

// to_symbol_v3 converts a package path using the third mangling scheme.
function to_symbol_v3(ppath: string) -> string {
    let mutable bsl = strings::Builder {}
    let mutable changed = false
    for c in ppath {
        if ('A' <= c and c <= 'Z') or ('a' <= c and c <= 'z') or ('0' <= c and c <= '9') {
            bsl.write_byte(c as byte)
            continue
        }
        if c < 0x80 {
            {
                let (u, ok) = v3_underscore_codes[c as byte]
                if ok {
                    bsl.write_byte('_')
                    bsl.write_byte(u)
                    changed = true
                    continue
                }
            }
        }
        let mutable enc: string = ""
        when {
            c < 0x80 => {
                enc = fmt::sprintf("_x%02x", c)
            }
            c < 0x10000 => {
                enc = fmt::sprintf("_u%04x", c)
            }
            _ => {
                enc = fmt::sprintf("_U%08x", c)
            }
        }
        bsl.write_string(enc)
        changed = true
    }
    if not changed {
        return ppath
    }
    return bsl.string()
}
