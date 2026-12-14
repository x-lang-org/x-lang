// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !go1.27 || fips140v1.0

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/mod/sumdb/note/mldsa_stub.go
module note

function mldsa44_verify(name: string, key: [byte]) -> (([byte], [byte]) -> boolean, Error) {
    return (nil, err_verifier_alg)
}

function mldsa44_sign(name: string, key: [byte]) -> ([byte], ([byte]) -> ([byte], Error), Error) {
    return (nil, nil, err_signer_alg)
}
