// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !arm64 && !amd64

// X 0.0.3 — src/runtime/secret_noasm.x
module runtime

import unsafe as _

//x:linkname secret_erase_registers runtime.secretEraseRegisters
function secret_erase_registers() {
    throw("runtime/secret.Do not supported yet")
}
