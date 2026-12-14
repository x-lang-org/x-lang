// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/rand/text.go
module rand

const BASE32ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"

// text returns a cryptographically random string using the standard RFC 4648 base32 alphabet
// for use when a secret string, token, password, or other text is needed.
// The result contains at least 128 bits of randomness, enough to prevent brute force
// guessing attacks and to make the likelihood of collisions vanishingly small.
// A future version may return longer texts as needed to maintain those properties.
export function text() -> string {
    let mutable src = ([byte])::with_length(26)
    read(src)
    for i in 0..<src.length() {
        src[i] = BASE32ALPHABET[src[i] % 32]
    }
    return src as string
}
