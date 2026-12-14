// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !arm64 && !amd64

// Translated from go1.27.5 src/runtime/secret_noasm.go
module runtime

import unsafe as _

//go:linkname secret_erase_registers runtime.secretEraseRegisters
function secret_erase_registers() {
    throw("runtime/secret.Do not supported yet")
}
