// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/v2/fold.go
module json

import unicode
import unicode.utf8

// fold_name returns a folded string such that foldName(x) == foldName(y)
// is similar to strings.EqualFold(x, y), but ignores underscore and dashes.
// This allows foldName to match common naming conventions.
function fold_name(in: [byte]) -> [byte] {
    let arr: [byte; 32] = ([byte; 32])::zero()
    return append_folded_name(arr[..<0], in)
}

function append_folded_name(mutable out: [byte], in: [byte]) -> [byte] {
    {
        let mutable i = 0
        while i < in.length() {
            {
                let mutable c = in[i]
                if c < utf8::RUNE_SELF {
                    if c != '_' and c != '-' {
                        if 'a' <= c and c <= 'z' {
                            c -= 'a' - 'A'
                        }
                        out = out.appending(c)
                    }
                    i += 1
                    continue
                }
            }
            let (r, n) = utf8::decode_rune(in[i..])
            out = utf8::append_rune(out, fold_rune(r))
            i += n
        }
    }
    return out
}

// fold_rune is a variation on unicode.SimpleFold that returns the same character
// for all characters in the same fold set.
// Invariant:
// foldRune(x) == foldRune(y) ⇔ strings.EqualFold(string(x), string(y))
function fold_rune(mutable r: character) -> character {
    loop {
        let r2 = unicode::simple_fold(r)
        if r2 <= r {
            return r2
        }
        r = r2
    }
}
