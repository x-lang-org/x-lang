// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.runtimesecret && !arm64 && !amd64

// Translated from go1.27.5 src/runtime/secret/stubs_noasm.go
module secret

import unsafe

//go:linkname load_registers runtime/secret.loadRegisters
function load_registers(p: unsafe::Pointer) {
}

//go:linkname spill_registers runtime/secret.spillRegisters
function spill_registers(p: unsafe::Pointer) -> uintptr {
    return 0
}

//go:linkname use_secret runtime/secret.useSecret
function use_secret(secret: [byte]) {
}
