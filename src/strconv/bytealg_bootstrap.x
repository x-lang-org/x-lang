// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build compiler_bootstrap

// Translated from go1.27.5 src/strconv/bytealg_bootstrap.go
module strconv

// index returns the index of the first instance of c in s, or -1 if missing.
function index(s: string, c: byte) -> integer {
    {
        let mutable i = 0
        while i < s.length() {
            if s[i] == c {
                return i
            }
            i += 1
        }
    }
    return -1
}
