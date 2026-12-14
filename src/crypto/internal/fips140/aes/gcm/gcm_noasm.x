// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (!amd64 && !s390x && !ppc64 && !ppc64le && !arm64) || purego

// Translated from go1.27.5 src/crypto/internal/fips140/aes/gcm/gcm_noasm.go
module gcm

function check_generic_is_expected() {
}

struct GcmPlatformData {}

function init_gcm(g: &GCM) {
}

function seal(out: [byte], g: &GCM, nonce: [byte], plaintext: [byte], data: [byte]) {
    seal_generic(out, g, nonce, plaintext, data)
}

function open(out: [byte], g: &GCM, nonce: [byte], ciphertext: [byte], data: [byte]) -> Error {
    return open_generic(out, g, nonce, ciphertext, data)
}
