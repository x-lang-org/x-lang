// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build race

// Translated from go1.27.5 src/internal/race/race.go
module race

import internal.abi
import unsafe

export const ENABLED = true

//go:linkname Acquire
export extern function acquire(addr: unsafe::Pointer)

//go:linkname Release
export extern function release(addr: unsafe::Pointer)

//go:linkname ReleaseMerge
export extern function release_merge(addr: unsafe::Pointer)

//go:linkname Disable
export extern function disable()

//go:linkname Enable
export extern function enable()

//go:linkname Read
export extern function read(addr: unsafe::Pointer)

//go:linkname ReadPC
export extern function read_pc(addr: unsafe::Pointer, callerpc: uintptr, pc: uintptr)

//go:linkname ReadObjectPC
export extern function read_object_pc(t: &abi::Type, addr: unsafe::Pointer, callerpc: uintptr, pc: uintptr)

//go:linkname Write
export extern function write(addr: unsafe::Pointer)

//go:linkname WritePC
export extern function write_pc(addr: unsafe::Pointer, callerpc: uintptr, pc: uintptr)

//go:linkname WriteObjectPC
export extern function write_object_pc(t: &abi::Type, addr: unsafe::Pointer, callerpc: uintptr, pc: uintptr)

//go:linkname ReadRange
export extern function read_range(addr: unsafe::Pointer, len: integer)

//go:linkname WriteRange
export extern function write_range(addr: unsafe::Pointer, len: integer)

//go:linkname Errors
export extern function errors() -> integer
