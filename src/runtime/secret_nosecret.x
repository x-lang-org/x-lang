// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !(amd64 || arm64) || !linux

// Translated from go1.27.5 src/runtime/secret_nosecret.go
module runtime

import unsafe

//go:linkname secret_count runtime/secret.count
function secret_count() -> int32 {
    return 0
}

//go:linkname secret_inc runtime/secret.inc
function secret_inc() {
}

//go:linkname secret_dec runtime/secret.dec
function secret_dec() {
}

//go:linkname secret_erase_secrets runtime/secret.eraseSecrets
function secret_erase_secrets() {
}

//go:linkname add_secret runtime.addSecret
function add_secret(p: unsafe::Pointer, size: uintptr) {
}

//go:linkname secret_get_stack runtime/secret.getStack
function secret_get_stack() -> (uintptr, uintptr) {
    return (0, 0)
}

//go:linkname erase_secrets_signal_stk runtime.eraseSecretsSignalStk
function erase_secrets_signal_stk() {
}
