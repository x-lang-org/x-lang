// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/abi/iface.go
module abi

import internal.goarch
import unsafe

// The first word of every non-empty interface type contains an *ITab.
// It records the underlying concrete type (Type), the interface type it
// is implementing (Inter), and some ancillary information.
// allocated in non-garbage-collected memory
export struct ITab {
    export inter: &InterfaceType,
    export type: &Type,
    export hash: uint32,
    export fun: [uintptr; 1],
}

// ITab.size returns the size of the itab in memory.
export function (it: &ITab).size() -> integer {
    let size = unsafe::sizeof(ITab {}) as integer
    if it.fun[0] == 0 {
        return size
    }
    return size + (it.inter.methods.length() - 1) * goarch::PTR_SIZE
}

// EmptyInterface describes the layout of a "interface{}" or a "any."
// These are represented differently than non-empty interface, as the first
// word always points to an abi.Type.
export struct EmptyInterface {
    export type: &Type,
    export data: unsafe::Pointer,
}

// NonEmptyInterface describes the layout of an interface that contains any methods.
export struct NonEmptyInterface {
    export i_tab: &ITab,
    export data: unsafe::Pointer,
}

// CommonInterface describes the layout of both `EmptyInterface` and `NonEmptyInterface`.
export struct CommonInterface {
    _pointer: unsafe::Pointer,
    export data: unsafe::Pointer,
}
