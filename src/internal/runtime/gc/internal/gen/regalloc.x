// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/internal/runtime/gc/internal/gen/regalloc.x
module gen

import fmt
import log
import math.bits
import strings
import unsafe as _

const TRACE_REG_ALLOC = true

type RegClass = uint8

const REG_CLASS_FIXED: RegClass = 0

const REG_CLASS_GP: RegClass = 1

const REG_CLASS_Z: RegClass = 2

const REG_CLASS_K: RegClass = 3

const NUM_REG_CLASSES: RegClass = 4

const REG_CLASS_NONE = ~(0 as RegClass)

struct LocReg {
    cls: RegClass,
    reg_field: integer,
}

export function (l: LocReg).loc_string() -> string {
    when l.cls is {
        REG_CLASS_FIXED => {
            return fixed_regs[l.reg_field]
        }
        REG_CLASS_GP => {
            return gp_regs[l.reg_field]
        }
        REG_CLASS_Z => {
            return fmt::sprintf("Z%d", l.reg_field)
        }
        REG_CLASS_K => {
            return fmt::sprintf("K%d", l.reg_field)
        }
    }
    panic("bad register class")
}

export function (l: LocReg).deref(off: integer) -> (Loc, Error) {
    return (LocMem { base: l, off: off, name: "" }, nil)
}

export function (l: LocReg).reg() -> (LocReg, boolean) {
    return (l, true)
}

struct LocMem {
    base: LocReg,
    off: integer,
    name: string,
}

export function (l: LocMem).loc_string() -> string {
    if l.base.cls == REG_CLASS_FIXED and l.base.reg_field == REG_SB and l.off == 0 {
        return l.name + "(SB)"
    }
    if l.name != "" {
        return fmt::sprintf("%s+%d(%s)", l.name, l.off, l.base.loc_string())
    }
    if l.off != 0 {
        return fmt::sprintf("%d(%s)", l.off, l.base.loc_string())
    }
    return "(" + l.base.loc_string() + ")"
}

export function (l: LocMem).deref(off: integer) -> (Loc, Error) {
    return (nil, fmt::errorf("cannot dereference already memory address %s", l.loc_string()))
}

export function (l: LocMem).reg() -> (LocReg, boolean) {
    if l.base.cls == REG_CLASS_FIXED {
        return (LocReg {}, false)
    }
    return (l.base, true)
}

interface Loc {
    function loc_string() -> string
    function deref(off: integer) -> (Loc, Error)
    function reg() -> (LocReg, boolean)
}

//x:linkname op_rmw internal/runtime/gc/internal/gen.opRMW
let op_rmw: {string: integer} = { "VPERMI2B": 2, "VPERMI2B.Z": 3, "VPERMI2B.mask": 3, "VPERMT2B": 1, "VPBROADCASTQ.mask": 2 }

const REG_SB = 0

const REG_FP = 1

//x:linkname fixed_regs internal/runtime/gc/internal/gen.fixedRegs
let fixed_regs = ["SB", "FP"]

//x:linkname gp_regs internal/runtime/gc/internal/gen.gpRegs
let gp_regs = ["AX", "BX", "CX", "DI", "SI", "R8", "R9", "R10", "R11"]

struct RegSet {
    in_use: [uint32; NUM_REG_CLASSES],
}

function (mutable s: &RegSet).used(o: &Op, l: Loc) {
    if l == nil {
        return
    }
    let (reg, ok) = l.reg()
    if not ok {
        return
    }
    if TRACE_REG_ALLOC {
        log::printf("  alloc %s @ v%02d", reg.loc_string(), o.id)
    }
    if s.in_use[reg.cls] & (1 << reg.reg_field) != 0 {
        fatalf("register %s already used", reg.loc_string())
    }
    s.in_use[reg.cls] |= 1 << reg.reg_field
}

function (mutable s: &RegSet).free(l: Loc) {
    if l == nil {
        return
    }
    let (reg, ok) = l.reg()
    if not ok {
        return
    }
    if TRACE_REG_ALLOC {
        log::printf("  free %s", reg.loc_string())
    }
    if s.in_use[reg.cls] & (1 << reg.reg_field) == 0 {
        fatalf("register %s is not in use", reg.loc_string())
    }
    s.in_use[reg.cls] &= ~(1 << reg.reg_field)
}

function (fn: &Func).assign_locs() -> {&Op: Loc} {
    let name_base = strings::trim_suffix(fn.name, "<>")
    let mutable op_indexes = ({&Op: integer})::with_capacity(fn.ops.length())
    for (i, o) in fn.ops {
        op_indexes[o] = i
    }
    let mutable canon = ({&Op: &Op})::new()
    let mutable overwritten = ({&Op: boolean})::new()
    for o in fn.ops {
        for arg in o.args {
            if overwritten[arg] {
                fatalf("op %+v uses overwritten input %+v", o, arg)
            }
        }
        let (rmw, ok) = op_rmw[o.op]
        if ok {
            canon[o] = canon[o.args[rmw]]
            overwritten[o.args[rmw]] = true
        } else if o.op == "deref" {
            canon[o] = canon[o.args[0]]
        } else {
            canon[o] = o
        }
    }
    let mutable last_uses = ({&Op: &Op})::new()
    for op in fn.ops {
        for arg in op.args {
            last_uses[canon[arg]] = op
        }
    }
    let mutable last_use_map = ({&Op: [&Op]})::new()
    for (def, last_use) in last_uses {
        last_use_map[last_use] = last_use_map[last_use].appending(def)
    }
    let mutable reg_used = ([RegSet])::with_length(fn.ops.length())
    for i in 0..<reg_used.length() {
        reg_used[i].in_use[REG_CLASS_Z] |= 1 << 15
        reg_used[i].in_use[REG_CLASS_K] |= 1 << 0
    }
    let mutable locs = ({&Op: Loc})::new()
    let assign = function(o: &Op, l: Loc) {
        {
            let (have, ok) = locs[o]
            if ok {
                fatalf("op %+v already assigned location %v (new %v)", o, have, l)
                return
            }
        }
        if o == canon[o] {
            {
                let mutable i = op_indexes[o]
                while i < op_indexes[last_uses[o]] {
                    reg_used[i].used(fn.ops[i], l)
                    i += 1
                }
            }
        }
        locs[o] = l
    }
    let mutable id = 0
    for o in fn.ops {
        when o.op is {
            "arg" => {
                if TRACE_REG_ALLOC {
                    log::printf("fixed op %+v", o)
                }
                assign(o, assert_as<LocReg>(o.c))
            }
            "const" => {
                if TRACE_REG_ALLOC {
                    log::printf("fixed op %+v", o)
                }
                let mutable name = o.name
                if name == "" {
                    name = fmt::sprintf("%s_%d<>", name_base, id)
                    id += 1
                } else if name[0] == '*' {
                    name = name_base + name[1..]
                }
                assign(o, LocMem { base: LocReg { cls: REG_CLASS_FIXED, reg_field: REG_SB }, off: 0, name: name })
            }
            "return" => {
                if TRACE_REG_ALLOC {
                    log::printf("fixed op %+v", o)
                }
                assign(o, nil)
                let mutable arg_gp = 0
                let mutable arg_z = 1
                for arg in o.args {
                    when arg.kind.reg is {
                        REG_CLASS_GP => {
                            assign(canon[arg], LocReg { cls: REG_CLASS_GP, reg_field: arg_gp })
                            arg_gp += 1
                        }
                        REG_CLASS_Z => {
                            assign(canon[arg], LocReg { cls: REG_CLASS_Z, reg_field: arg_z })
                            arg_z += 1
                        }
                        _ => {
                            fatalf("bad register class for return value")
                        }
                    }
                }
            }
            "imm" => {
                assign(o, nil)
            }
        }
    }
    for o in fn.ops {
        if TRACE_REG_ALLOC {
            log::printf("assign %+v", o)
        }
        {
            let (_, ok) = locs[o]
            if ok {
                continue
            }
        }
        if o.op == "deref" {
            let (loc, err) = locs[o.args[0]].deref(assert_as<integer>(o.c))
            if err != nil {
                fatalf("%v", err)
            }
            locs[o] = loc
            continue
        }
        if canon[o] != o {
            locs[o] = locs[canon[o]]
            continue
        }
        {
            let (_, ok) = op_rmw[o.op]
            if ok {
                fatalf("read-modify-write op not canonicalized")
            }
        }
        let cls = o.kind.reg
        let mutable used: uint32 = 0
        {
            let mutable i = op_indexes[o]
            while i < op_indexes[last_uses[o]] {
                used |= reg_used[i].in_use[cls]
                i += 1
            }
        }
        let num = bits::trailing_zeros32(~used)
        when cls is {
            REG_CLASS_GP => {
                if num >= gp_regs.length() {
                    panic("out of GP regs")
                }
            }
            REG_CLASS_Z => {
                if num >= 32 {
                    panic("out of Z regs")
                }
            }
            REG_CLASS_K => {
                if num >= 8 {
                    panic("out of K regs")
                }
            }
            _ => {
                fatalf("unknown reg class %v", cls)
            }
        }
        let loc = LocReg { cls: cls, reg_field: num }
        assign(o, loc)
    }
    return locs
}
