// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/windows/string_windows.go
module windows

import syscall
import unsafe as _

// NTUnicodeString is a UTF-16 string for NT native APIs, corresponding to UNICODE_STRING.
export struct NTUnicodeString {
    export length: uint16,
    export maximum_length: uint16,
    export buffer: &uint16,
}

//go:linkname new_nt_unicode_string internal/syscall/windows.NewNTUnicodeString
// new_nt_unicode_string returns a new NTUnicodeString structure for use with native
// NT APIs that work over the NTUnicodeString type. Note that most Windows APIs
// do not use NTUnicodeString, and instead UTF16PtrFromString should be used for
// the more common *uint16 string type.
export function new_nt_unicode_string(s: string) -> (&NTUnicodeString, Error) {
    let (mutable s16, err) = syscall::utf16_from_string(s)
    if err != nil {
        return (nil, err)
    }
    let n = s16.length() * 2
    if n > (1 << 16) - 1 {
        return (nil, syscall::EINVAL)
    }
    return (&NTUnicodeString { length: (n as uint16) - 2, maximum_length: n as uint16, buffer: &s16[0] }, nil)
}
