// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build race

// Translated from go1.27.5 src/internal/race/race.go
module race

import internal.abi
import unsafe

export const ENABLED = true

//go:linkname acquire internal/race.Acquire
export extern function acquire(addr: unsafe::Pointer)

//go:linkname release internal/race.Release
export extern function release(addr: unsafe::Pointer)

//go:linkname release_merge internal/race.ReleaseMerge
export extern function release_merge(addr: unsafe::Pointer)

//go:linkname disable internal/race.Disable
export extern function disable()

//go:linkname enable internal/race.Enable
export extern function enable()

//go:linkname read internal/race.Read
export extern function read(addr: unsafe::Pointer)

//go:linkname read_pc internal/race.ReadPC
export extern function read_pc(addr: unsafe::Pointer, callerpc: uintptr, pc: uintptr)

//go:linkname read_object_pc internal/race.ReadObjectPC
export extern function read_object_pc(t: &abi::Type, addr: unsafe::Pointer, callerpc: uintptr, pc: uintptr)

//go:linkname write internal/race.Write
export extern function write(addr: unsafe::Pointer)

//go:linkname write_pc internal/race.WritePC
export extern function write_pc(addr: unsafe::Pointer, callerpc: uintptr, pc: uintptr)

//go:linkname write_object_pc internal/race.WriteObjectPC
export extern function write_object_pc(t: &abi::Type, addr: unsafe::Pointer, callerpc: uintptr, pc: uintptr)

//go:linkname read_range internal/race.ReadRange
export extern function read_range(addr: unsafe::Pointer, len: integer)

//go:linkname write_range internal/race.WriteRange
export extern function write_range(addr: unsafe::Pointer, len: integer)

//go:linkname errors internal/race.Errors
export extern function errors() -> integer
