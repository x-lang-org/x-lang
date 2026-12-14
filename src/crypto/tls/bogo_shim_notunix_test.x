// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !unix || wasm

// Translated from go1.27.5 src/crypto/tls/bogo_shim_notunix_test.go
module tls

function pause_process() {
    panic("-wait-for-debugger not supported on this OS")
}
