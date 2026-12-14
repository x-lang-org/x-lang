// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !boringcrypto

// Translated from go1.27.5 src/crypto/ecdsa/notboring.go
module ecdsa

import crypto.internal.boring

function boring_public_key(_: &PublicKey) -> (&boring::PublicKeyECDSA, Error) {
    panic("boringcrypto: not available")
}

function boring_private_key(_: &PrivateKey) -> (&boring::PrivateKeyECDSA, Error) {
    panic("boringcrypto: not available")
}
