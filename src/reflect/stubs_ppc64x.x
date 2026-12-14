// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build ppc64le || ppc64

// X 0.0.1 — src/reflect/stubs_ppc64x.x
module reflect

import unsafe as _

//x:linkname arch_float32_from_reg reflect.archFloat32FromReg
extern function arch_float32_from_reg(reg: uint64) -> float32

//x:linkname arch_float32_to_reg reflect.archFloat32ToReg
extern function arch_float32_to_reg(val: float32) -> uint64
