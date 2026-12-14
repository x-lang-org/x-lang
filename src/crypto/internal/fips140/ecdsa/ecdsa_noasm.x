// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !s390x || purego

// Translated from go1.27.5 src/crypto/internal/fips140/ecdsa/ecdsa_noasm.go
module ecdsa

function sign_inner<P: Point<P>>(c: &Curve<P>, priv: &PrivateKey, drbg: &HmacDRBG, hash: [byte]) -> (&Signature, Error) {
    return sign_generic(c, priv, drbg, hash)
}

function verify_inner<P: Point<P>>(c: &Curve<P>, pub: &PublicKey, hash: [byte], sig: &Signature) -> Error {
    return verify_generic(c, pub, hash, sig)
}
