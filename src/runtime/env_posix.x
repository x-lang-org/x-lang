// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/env_posix.go
module runtime

import unsafe

function gogetenv(key: string) -> string {
    let env = environ()
    if env == nil {
        throw("getenv before env init")
    }
    for s in env {
        if s.length() > key.length() and s[key.length()] == '=' and env_key_equal(s[..<key.length()], key) {
            return s[key.length() + 1..]
        }
    }
    return ""
}

//go:linkname env_key_equal runtime.envKeyEqual
// env_key_equal reports whether a == b, with ASCII-only case insensitivity
// on Windows. The two strings must have the same length.
function env_key_equal(a: string, b: string) -> boolean {
    if GOOS == "windows" {
        {
            let mutable i = 0
            while i < a.length() {
                let ca = a[i]
                let cb = b[i]
                if ca == cb or lower_ascii(ca) == lower_ascii(cb) {
                    i += 1
                    continue
                }
                return false
                i += 1
            }
        }
        return true
    }
    return a == b
}

//go:linkname lower_ascii runtime.lowerASCII
function lower_ascii(c: byte) -> byte {
    if 'A' <= c and c <= 'Z' {
        return c + 'a' - 'A'
    }
    return c
}

// cgo_setenv should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/ebitengine/purego
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname cgo_setenv runtime._cgo_setenv
let mutable cgo_setenv: unsafe::Pointer

// cgo_unsetenv should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/ebitengine/purego
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname cgo_unsetenv runtime._cgo_unsetenv
let mutable cgo_unsetenv: unsafe::Pointer

// Update the C environment if cgo is loaded.
function setenv_c(k: string, v: string) {
    if cgo_setenv == nil {
        return
    }
    let mutable arg = ([unsafe::Pointer; 2]) { cstring(k), cstring(v) }
    asmcgocall(cgo_setenv, (&arg) as unsafe::Pointer)
}

// Update the C environment if cgo is loaded.
function unsetenv_c(k: string) {
    if cgo_unsetenv == nil {
        return
    }
    let mutable arg = ([unsafe::Pointer; 1]) { cstring(k) }
    asmcgocall(cgo_unsetenv, (&arg) as unsafe::Pointer)
}

function cstring(s: string) -> unsafe::Pointer {
    let mutable p = ([byte])::with_length(s.length() + 1)
    p.copy_from(s)
    return (&p[0]) as unsafe::Pointer
}
