// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue56777.x
module p

function fn(mutable set_text: [character], negate: boolean) -> integer {
    let mutable ranges: [SingleRange] = []
    if set_text.length() > 0 {
        let mutable fill_first = false
        let mutable l = set_text.length()
        if negate {
            if set_text[0] == 0 {
                set_text = set_text[1..]
            } else {
                l += 1
                fill_first = true
            }
        }
        if l % 2 == 0 {
            ranges = ([SingleRange])::with_length(l / 2)
        } else {
            ranges = ([SingleRange])::with_length(l / 2 + 1)
        }
        let mutable first = true
        if fill_first {
            ranges[0] = SingleRange { first: 0 }
            first = false
        }
        let mutable i = 0
        for r in set_text {
            if first {
                ranges[i] = SingleRange { first: r }
                first = false
            } else {
                ranges[i].last = r - 1
                i += 1
                first = true
            }
        }
    }
    return ranges.length()
}

struct SingleRange {
    first: character,
    last: character,
}
