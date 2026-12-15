// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.runtimesecret && !arm64 && !amd64

// X 0.0.2 — src/runtime/secret/stubs_noasm.x
module secret

import unsafe

//x:linkname load_registers runtime/secret.loadRegisters
function load_registers(p: unsafe::Pointer) {
}

//x:linkname spill_registers runtime/secret.spillRegisters
function spill_registers(p: unsafe::Pointer) -> uintptr {
    return 0
}

//x:linkname use_secret runtime/secret.useSecret
function use_secret(secret: [byte]) {
}
