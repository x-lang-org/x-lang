// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !amd64 || !gc || purego

// Translated from go1.27.5 src/vendor/golang.org/x/crypto/chacha20poly1305/chacha20poly1305_noasm.go
module chacha20poly1305

function (mutable c: &Chacha20poly1305).seal_inner(dst: [byte], nonce: [byte], plaintext: [byte], additional_data: [byte]) -> [byte] {
    return c.seal_generic(dst, nonce, plaintext, additional_data)
}

function (mutable c: &Chacha20poly1305).open_inner(dst: [byte], nonce: [byte], ciphertext: [byte], additional_data: [byte]) -> ([byte], Error) {
    return c.open_generic(dst, nonce, ciphertext, additional_data)
}
