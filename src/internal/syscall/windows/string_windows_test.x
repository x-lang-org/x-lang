// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/windows/string_windows_test.go
module windows_test

import internal.syscall.windows
import math
import strings
import syscall
import testing
import unsafe

//go:linkname test_roundtrip_nt_unicode_string internal/syscall/windows.TestRoundtripNTUnicodeString
export function test_roundtrip_nt_unicode_string(mutable t: &testing::T) {
    let max_string = strings::repeat("*", math::MAX_UINT16 / 2 - 1)
    for test in [
        struct { s: string, want_err: boolean } { s: "" },
        struct { s: string, want_err: boolean } { s: "hello" },
        struct { s: string, want_err: boolean } { s: "Ƀ" },
        struct { s: string, want_err: boolean } { s: max_string },
        struct { s: string, want_err: boolean } { s: max_string + "*", want_err: true },
        struct { s: string, want_err: boolean } { s: "a\x00a", want_err: true }
    ] {
        let (ntus, err) = windows::new_nt_unicode_string(test.s)
        if (err != nil) != test.want_err {
            t.errorf("NewNTUnicodeString(%q): %v, wantErr:%v", test.s, err, test.want_err)
            continue
        }
        if err != nil {
            continue
        }
        let u16 = unsafe::slice(ntus.buffer, ntus.maximum_length / 2)[..<ntus.length / 2]
        let s2 = syscall::utf16_to_string(u16)
        if test.s != s2 {
            t.errorf("round trip of %q = %q, wanted original", test.s, s2)
        }
    }
}
