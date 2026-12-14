// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.runtimesecret && !arm64 && !amd64

// Translated from go1.27.5 src/runtime/secret/stubs_noasm.go
module secret

import unsafe

function load_registers(p: unsafe::Pointer) {
}

function spill_registers(p: unsafe::Pointer) -> uintptr {
    return 0
}

function use_secret(secret: [byte]) {
}
