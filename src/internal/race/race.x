// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build race

// X 0.0.1 — src/internal/race/race.x
module race

import internal.abi
import unsafe

export const ENABLED = true

//x:linkname acquire internal/race.Acquire
export extern function acquire(addr: unsafe::Pointer)

//x:linkname release internal/race.Release
export extern function release(addr: unsafe::Pointer)

//x:linkname release_merge internal/race.ReleaseMerge
export extern function release_merge(addr: unsafe::Pointer)

//x:linkname disable internal/race.Disable
export extern function disable()

//x:linkname enable internal/race.Enable
export extern function enable()

//x:linkname read internal/race.Read
export extern function read(addr: unsafe::Pointer)

//x:linkname read_pc internal/race.ReadPC
export extern function read_pc(addr: unsafe::Pointer, callerpc: uintptr, pc: uintptr)

//x:linkname read_object_pc internal/race.ReadObjectPC
export extern function read_object_pc(t: &abi::Type, addr: unsafe::Pointer, callerpc: uintptr, pc: uintptr)

//x:linkname write internal/race.Write
export extern function write(addr: unsafe::Pointer)

//x:linkname write_pc internal/race.WritePC
export extern function write_pc(addr: unsafe::Pointer, callerpc: uintptr, pc: uintptr)

//x:linkname write_object_pc internal/race.WriteObjectPC
export extern function write_object_pc(t: &abi::Type, addr: unsafe::Pointer, callerpc: uintptr, pc: uintptr)

//x:linkname read_range internal/race.ReadRange
export extern function read_range(addr: unsafe::Pointer, len: integer)

//x:linkname write_range internal/race.WriteRange
export extern function write_range(addr: unsafe::Pointer, len: integer)

//x:linkname errors internal/race.Errors
export extern function errors() -> integer
