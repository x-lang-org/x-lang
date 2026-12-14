// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/bzip2/move_to_front.go
module bzip2

// MoveToFrontDecoder implements a move-to-front list. Such a list is an
// efficient way to transform a string with repeating elements into one with
// many small valued numbers, which is suitable for entropy encoding. It works
// by starting with an initial list of symbols and references symbols by their
// index into that list. When a symbol is referenced, it's moved to the front
// of the list. Thus, a repeated symbol ends up being encoded with many zeros,
// as the symbol will be at the front of the list after the first access.
type MoveToFrontDecoder = [byte]

// new_mtf_decoder creates a move-to-front decoder with an explicit initial list
// of symbols.
function new_mtf_decoder(symbols: [byte]) -> MoveToFrontDecoder {
    if symbols.length() > 256 {
        panic("too many symbols")
    }
    return symbols as MoveToFrontDecoder
}

// new_mtf_decoder_with_range creates a move-to-front decoder with an initial
// symbol list of 0...n-1.
function new_mtf_decoder_with_range(n: integer) -> MoveToFrontDecoder {
    if n > 256 {
        panic("newMTFDecoderWithRange: cannot have > 256 symbols")
    }
    let mutable m = ([byte])::with_length(n)
    {
        let mutable i = 0
        while i < n {
            m[i] = i as byte
            i += 1
        }
    }
    return m as MoveToFrontDecoder
}

export function (mutable m: MoveToFrontDecoder).decode(n: integer) -> byte {
    let mutable b: byte = 0
    b = m[n]
    m[1..].copy_from(m[..<n])
    m[0] = b
    return b
}

// MoveToFrontDecoder.first returns the symbol at the front of the list.
export function (m: MoveToFrontDecoder).first() -> byte {
    return m[0]
}
