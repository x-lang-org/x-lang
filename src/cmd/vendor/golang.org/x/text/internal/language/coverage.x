// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/text/internal/language/coverage.go
module language

// base_languages returns the list of all supported base languages. It generates
// the list by traversing the internal structures.
export function base_languages() -> [Language] {
    let mutable base = ([Language])::with_capacity(NUM_LANGUAGES)
    {
        let mutable i = 0
        while i < LANG_NO_INDEX_OFFSET {
            if i != NON_CANONICAL_UND {
                base = base.appending(i as Language)
            }
            i += 1
        }
    }
    let mutable i = LANG_NO_INDEX_OFFSET
    for v in lang_no_index {
        {
            let mutable k = 0
            while k < 8 {
                if v & 1 == 1 {
                    base = base.appending(i as Language)
                }
                v >>= 1
                i += 1
                k += 1
            }
        }
    }
    return base
}
