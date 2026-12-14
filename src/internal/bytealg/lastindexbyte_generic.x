// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/bytealg/lastindexbyte_generic.go
module bytealg

export function last_index_byte(s: [byte], c: byte) -> integer {
    {
        let mutable i = s.length() - 1
        while i >= 0 {
            if s[i] == c {
                return i
            }
            i -= 1
        }
    }
    return -1
}

export function last_index_byte_string(s: string, c: byte) -> integer {
    {
        let mutable i = s.length() - 1
        while i >= 0 {
            if s[i] == c {
                return i
            }
            i -= 1
        }
    }
    return -1
}
