// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/reflect/stubs_riscv64.go
module reflect

extern function arch_float32_from_reg(reg: uint64) -> float32

extern function arch_float32_to_reg(val: float32) -> uint64
