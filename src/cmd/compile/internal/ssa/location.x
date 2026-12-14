// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/location.go
module ssa

import cmd.compile.internal.ir
import cmd.compile.internal.types
import fmt

// A place that an ssa variable can reside.
export interface Location {
    function string() -> string
}

// A Register is a machine register, like AX.
// They are numbered densely from 0 (for each architecture).
export struct Register {
    num: int32,
    obj_num_field: int16,
    name: string,
}

export function (r: &Register).string() -> string {
    return r.name
}

// Register.obj_num returns the register number from cmd/internal/obj/$ARCH that
// corresponds to this register.
export function (r: &Register).obj_num() -> int16 {
    return r.obj_num_field
}

// A LocalSlot is a location in the stack frame, which identifies and stores
// part or all of a PPARAM, PPARAMOUT, or PAUTO ONAME node.
// It can represent a whole variable, part of a larger stack slot, or part of a
// variable that has been decomposed into multiple stack slots.
// As an example, a string could have the following configurations:
// stack layout              LocalSlots
// Optimizations are disabled. s is on the stack and represented in its entirety.
// [ ------- s string ---- ] { N: s, Type: string, Off: 0 }
// s was not decomposed, but the SSA operates on its parts individually, so
// there is a LocalSlot for each of its fields that points into the single stack slot.
// [ ------- s string ---- ] { N: s, Type: *uint8, Off: 0 }, {N: s, Type: int, Off: 8}
// s was decomposed. Each of its fields is in its own stack slot and has its own LocalSLot.
// [ ptr *uint8 ] [ len int] { N: ptr, Type: *uint8, Off: 0, SplitOf: parent, SplitOffset: 0},
// { N: len, Type: int, Off: 0, SplitOf: parent, SplitOffset: 8}
// parent = &{N: s, Type: string}
export struct LocalSlot {
    export n: &ir::Name,
    export type: &types::Type,
    export off: int64,
    export split_of: &LocalSlot,
    export split_offset: int64,
}

export function (s: LocalSlot).string() -> string {
    if s.off == 0 {
        return fmt::sprintf("%v[%v]", s.n, s.type)
    }
    return fmt::sprintf("%v+%d[%v]", s.n, s.off, s.type)
}

export type LocPair = [Location; 2]

export function (t: LocPair).string() -> string {
    let mutable n0 = "nil"
    let mutable n1 = "nil"
    if t[0] != nil {
        n0 = t[0].string()
    }
    if t[1] != nil {
        n1 = t[1].string()
    }
    return fmt::sprintf("<%s,%s>", n0, n1)
}

export type LocResults = [Location]

export function (t: LocResults).string() -> string {
    let mutable s = ""
    let mutable a = "<"
    for r in t {
        a += s
        s = ","
        a += r.string()
    }
    a += ">"
    return a
}

export struct Spill {
    export type: &types::Type,
    export offset: int64,
    export reg: int16,
}
