// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/abi/abi.go
module abi

import internal.goarch
import unsafe

// RegArgs is a struct that has space for each argument
// and return value register on the current architecture.
// Assembly code knows the layout of the first two fields
// of RegArgs.
// RegArgs also contains additional space to hold pointers
// when it may not be safe to keep them only in the integer
// register space otherwise.
export struct RegArgs {
    export ints: [uintptr; INT_ARG_REGS],
    export floats: [uint64; FLOAT_ARG_REGS],
    export ptrs: [unsafe::Pointer; INT_ARG_REGS],
    export return_is_ptr: IntArgRegBitmap,
}

export function (r: &RegArgs).dump() {
    print("Ints:")
    for x in r.ints {
        print(" ", x)
    }
    println()
    print("Floats:")
    for x in r.floats {
        print(" ", x)
    }
    println()
    print("Ptrs:")
    for x in r.ptrs {
        print(" ", x)
    }
    println()
}

// RegArgs.int_reg_arg_addr returns a pointer inside of r.Ints[reg] that is appropriately
// offset for an argument of size argSize.
// argSize must be non-zero, fit in a register, and a power-of-two.
// This method is a helper for dealing with the endianness of different CPU
// architectures, since sub-word-sized arguments in big endian architectures
// need to be "aligned" to the upper edge of the register to be interpreted
// by the CPU correctly.
export function (mutable r: &RegArgs).int_reg_arg_addr(reg: integer, arg_size: uintptr) -> unsafe::Pointer {
    if arg_size > goarch::PTR_SIZE or arg_size == 0 or arg_size & (arg_size - 1) != 0 {
        panic("invalid argSize")
    }
    let mutable offset = 0 as uintptr
    if goarch::BIG_ENDIAN {
        offset = goarch::PTR_SIZE - arg_size
    }
    return (((&r.ints[reg]) as unsafe::Pointer as uintptr) + offset) as unsafe::Pointer
}

// IntArgRegBitmap is a bitmap large enough to hold one bit per
// integer argument/return register.
export type IntArgRegBitmap = [uint8; (INT_ARG_REGS + 7) / 8]

// IntArgRegBitmap.set sets the i'th bit of the bitmap to 1.
export function (mutable b: &IntArgRegBitmap).set(i: integer) {
    b[i / 8] |= (1 as uint8) << (i % 8)
}

// IntArgRegBitmap.get returns whether the i'th bit of the bitmap is set.
// nosplit because it's called in extremely sensitive contexts, like
// on the reflectcall return path.
//go:nosplit
export function (b: &IntArgRegBitmap).get(i: integer) -> boolean {
    let p = ((b as unsafe::Pointer as uintptr) + ((i / 8) as uintptr)) as unsafe::Pointer as &byte
    return *p & ((1 as uint8) << (i % 8)) != 0
}
