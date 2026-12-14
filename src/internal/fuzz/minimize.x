// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/fuzz/minimize.go
module fuzz

import reflect

function is_minimizable(t: reflect::Type) -> boolean {
    return t == reflect::type_of("") or t == reflect::type_of(nil as [byte])
}

function minimize_bytes(mutable v: [byte], try: ([byte]) -> boolean, should_stop: () -> boolean) {
    let tmp = ([byte])::with_length(v.length())
    defer tmp.copy_from(v)
    {
        let mutable n = 1024
        while n != 0 {
            while v.length() > n {
                if should_stop() {
                    return
                }
                let candidate = v[..<v.length() - n]
                if not try(candidate) {
                    break
                }
                v = candidate
            }
            n /= 2
        }
    }
    {
        let mutable i = 0
        while i < v.length() - 1 {
            if should_stop() {
                return
            }
            let candidate = tmp[..<v.length() - 1]
            candidate[..<i].copy_from(v[..<i])
            candidate[i..].copy_from(v[i + 1..])
            if not try(candidate) {
                i += 1
                continue
            }
            v[i..].copy_from(v[i + 1..])
            v = v[..<candidate.length()]
            i -= 1
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < v.length() - 1 {
            tmp.copy_from(v[..<i])
            {
                let mutable j = v.length()
                while j > i + 1 {
                    if should_stop() {
                        return
                    }
                    let candidate = tmp[..<v.length() - j + i]
                    candidate[i..].copy_from(v[j..])
                    if not try(candidate) {
                        j -= 1
                        continue
                    }
                    v[i..].copy_from(v[j..])
                    v = v[..<candidate.length()]
                    j = v.length()
                    j -= 1
                }
            }
            i += 1
        }
    }
    let printable_chars = "012789ABCXYZabcxyz !\"#$%&'()*+,." as [byte]
    for (i, b) in v {
        if should_stop() {
            return
        }
        for pc in printable_chars {
            v[i] = pc
            if try(v) {
                break
            }
            v[i] = b
        }
    }
}
