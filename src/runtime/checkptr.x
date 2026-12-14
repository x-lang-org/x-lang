// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/checkptr.go
module runtime

import unsafe

//go:linkname checkptr_alignment runtime.checkptrAlignment
function checkptr_alignment(p: unsafe::Pointer, mutable elem: &Type, n: uintptr) {
    if p == nil {
        return
    }
    if elem.pointers() and (p as uintptr) & ((elem.align_ as uintptr) - 1) != 0 {
        throw("checkptr: misaligned pointer conversion")
    }
    if checkptr_straddles(p, n * elem.size_) {
        throw("checkptr: converted pointer straddles multiple allocations")
    }
}

//go:linkname checkptr_straddles runtime.checkptrStraddles
// checkptr_straddles reports whether the first size-bytes of memory
// addressed by ptr is known to straddle more than one Go allocation.
function checkptr_straddles(ptr: unsafe::Pointer, size: uintptr) -> boolean {
    if size <= 1 {
        return false
    }
    if ptr as uintptr >= -(size - 1) {
        return true
    }
    let end = add(ptr, size - 1)
    return checkptr_base(ptr) != checkptr_base(end)
}

//go:linkname checkptr_arithmetic runtime.checkptrArithmetic
function checkptr_arithmetic(p: unsafe::Pointer, originals: [unsafe::Pointer]) {
    if 0 < p as uintptr and p as uintptr < MIN_LEGAL_POINTER {
        throw("checkptr: pointer arithmetic computed bad pointer value")
    }
    let base = checkptr_base(p)
    if base == 0 {
        return
    }
    for original in originals {
        if base == checkptr_base(original) {
            return
        }
    }
    throw("checkptr: pointer arithmetic result points to invalid allocation")
}

// checkptr_base returns the base address for the allocation containing
// the address p.
// Importantly, if p1 and p2 point into the same variable, then
// checkptrBase(p1) == checkptrBase(p2). However, the converse/inverse
// is not necessarily true as allocations can have trailing padding,
// and multiple variables may be packed into a single allocation.
// checkptrBase should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/sonic
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname checkptr_base runtime.checkptrBase
function checkptr_base(p: unsafe::Pointer) -> uintptr {
    {
        let gp = getg()
        if gp.stack.lo <= p as uintptr and p as uintptr < gp.stack.hi {
            return 1
        }
    }
    {
        let (base, _, _) = find_object(p as uintptr, 0, 0)
        if base != 0 {
            return base
        }
    }
    for datap in active_modules() {
        if datap.data <= p as uintptr and p as uintptr < datap.edata {
            return datap.data
        }
        if datap.bss <= p as uintptr and p as uintptr < datap.ebss {
            return datap.bss
        }
    }
    return 0
}
