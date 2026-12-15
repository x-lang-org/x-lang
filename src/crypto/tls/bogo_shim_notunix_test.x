// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !unix || wasm

// X 0.0.2 — src/crypto/tls/bogo_shim_notunix_test.x
module tls

function pause_process() {
    panic("-wait-for-debugger not supported on this OS")
}
