// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !ppc64 && !ppc64le && !riscv64 && !s390x

// X 0.0.1 — src/reflect/float32reg_generic.x
module reflect

import unsafe

//x:linkname arch_float32_from_reg reflect.archFloat32FromReg
function arch_float32_from_reg(reg: uint64) -> float32 {
    let mutable i = reg as uint32
    return *((&i) as unsafe::Pointer as &float32)
}

//x:linkname arch_float32_to_reg reflect.archFloat32ToReg
function arch_float32_to_reg(mutable val: float32) -> uint64 {
    return (*((&val) as unsafe::Pointer as &uint32)) as uint64
}
