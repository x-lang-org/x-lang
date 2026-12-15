// cmd/7l/asm.c, cmd/7l/asmout.c, cmd/7l/optab.c, cmd/7l/span.c, cmd/ld/sub.c, cmd/ld/mod.c, from Vita Nuova.
// https://bitbucket.org/plan9-from-bell-labs/9-cc/src/master/
//
// 	Copyright © 1994-1999 Lucent Technologies Inc. All rights reserved.
// 	Portions Copyright © 1995-1997 C H Forsyth (forsyth@terzarima.net)
// 	Portions Copyright © 1997-1999 Vita Nuova Limited
// 	Portions Copyright © 2000-2007 Vita Nuova Holdings Limited (www.vitanuova.com)
// 	Portions Copyright © 2004,2006 Bruce Ellis
// 	Portions Copyright © 2005-2007 C H Forsyth (forsyth@terzarima.net)
// 	Revisions Copyright © 2000-2007 Lucent Technologies Inc. and others
// 	Portions Copyright © 2009 The Go Authors. All rights reserved.
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.  IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.

// X 0.0.3 — src/cmd/internal/obj/arm64/asm7.x
module arm64

import cmd.internal.obj
import cmd.internal.objabi
import encoding.binary
import errors
import fmt
import internal.buildcfg
import log
import math
import math.bits
import slices
import unsafe as _

// Ctxt7 holds state while assembling a single function.
// Each function gets a fresh ctxt7.
// This allows for multiple functions to be safely concurrently assembled.
struct Ctxt7 {
    ctxt: &obj::Link,
    newprog: obj::ProgAlloc,
    cursym: &obj::LSym,
    blitrl: &obj::Prog,
    elitrl: &obj::Prog,
    autosize: int32,
    extrasize: int32,
    instoffset: int64,
    pc: int64,
    pool: struct { start: uint32, size: uint32 },
}

const FUNC_ALIGN = 16

export const REGFROM = 1

export struct Optab {
    as: obj::As,
    a1: uint8,
    a2: uint8,
    a3: uint8,
    a4: uint8,
    a5: uint8,
    type_: int8,
    size_: int8,
    param: int16,
    flag: int8,
    scond: uint8,
}

//x:linkname is_atomic_instruction cmd/internal/obj/arm64.IsAtomicInstruction
export function is_atomic_instruction(as: obj::As) -> boolean {
    {
        let (_, ok) = atomic_ldadd[as]
        if ok {
            return true
        }
    }
    {
        let (_, ok) = atomic_swp[as]
        if ok {
            return true
        }
    }
    return false
}

//x:linkname atomic_ldadd cmd/internal/obj/arm64.atomicLDADD
// known field values of an instruction.
let atomic_ldadd: {obj::As: uint32} = {
    ALDADDAD: (3 << 30) | (0x1c5 << 21) | (0x00 << 10),
    ALDADDAW: (2 << 30) | (0x1c5 << 21) | (0x00 << 10),
    ALDADDAH: (1 << 30) | (0x1c5 << 21) | (0x00 << 10),
    ALDADDAB: (0 << 30) | (0x1c5 << 21) | (0x00 << 10),
    ALDADDALD: (3 << 30) | (0x1c7 << 21) | (0x00 << 10),
    ALDADDALW: (2 << 30) | (0x1c7 << 21) | (0x00 << 10),
    ALDADDALH: (1 << 30) | (0x1c7 << 21) | (0x00 << 10),
    ALDADDALB: (0 << 30) | (0x1c7 << 21) | (0x00 << 10),
    ALDADDD: (3 << 30) | (0x1c1 << 21) | (0x00 << 10),
    ALDADDW: (2 << 30) | (0x1c1 << 21) | (0x00 << 10),
    ALDADDH: (1 << 30) | (0x1c1 << 21) | (0x00 << 10),
    ALDADDB: (0 << 30) | (0x1c1 << 21) | (0x00 << 10),
    ALDADDLD: (3 << 30) | (0x1c3 << 21) | (0x00 << 10),
    ALDADDLW: (2 << 30) | (0x1c3 << 21) | (0x00 << 10),
    ALDADDLH: (1 << 30) | (0x1c3 << 21) | (0x00 << 10),
    ALDADDLB: (0 << 30) | (0x1c3 << 21) | (0x00 << 10),
    ALDCLRAD: (3 << 30) | (0x1c5 << 21) | (0x04 << 10),
    ALDCLRAW: (2 << 30) | (0x1c5 << 21) | (0x04 << 10),
    ALDCLRAH: (1 << 30) | (0x1c5 << 21) | (0x04 << 10),
    ALDCLRAB: (0 << 30) | (0x1c5 << 21) | (0x04 << 10),
    ALDCLRALD: (3 << 30) | (0x1c7 << 21) | (0x04 << 10),
    ALDCLRALW: (2 << 30) | (0x1c7 << 21) | (0x04 << 10),
    ALDCLRALH: (1 << 30) | (0x1c7 << 21) | (0x04 << 10),
    ALDCLRALB: (0 << 30) | (0x1c7 << 21) | (0x04 << 10),
    ALDCLRD: (3 << 30) | (0x1c1 << 21) | (0x04 << 10),
    ALDCLRW: (2 << 30) | (0x1c1 << 21) | (0x04 << 10),
    ALDCLRH: (1 << 30) | (0x1c1 << 21) | (0x04 << 10),
    ALDCLRB: (0 << 30) | (0x1c1 << 21) | (0x04 << 10),
    ALDCLRLD: (3 << 30) | (0x1c3 << 21) | (0x04 << 10),
    ALDCLRLW: (2 << 30) | (0x1c3 << 21) | (0x04 << 10),
    ALDCLRLH: (1 << 30) | (0x1c3 << 21) | (0x04 << 10),
    ALDCLRLB: (0 << 30) | (0x1c3 << 21) | (0x04 << 10),
    ALDEORAD: (3 << 30) | (0x1c5 << 21) | (0x08 << 10),
    ALDEORAW: (2 << 30) | (0x1c5 << 21) | (0x08 << 10),
    ALDEORAH: (1 << 30) | (0x1c5 << 21) | (0x08 << 10),
    ALDEORAB: (0 << 30) | (0x1c5 << 21) | (0x08 << 10),
    ALDEORALD: (3 << 30) | (0x1c7 << 21) | (0x08 << 10),
    ALDEORALW: (2 << 30) | (0x1c7 << 21) | (0x08 << 10),
    ALDEORALH: (1 << 30) | (0x1c7 << 21) | (0x08 << 10),
    ALDEORALB: (0 << 30) | (0x1c7 << 21) | (0x08 << 10),
    ALDEORD: (3 << 30) | (0x1c1 << 21) | (0x08 << 10),
    ALDEORW: (2 << 30) | (0x1c1 << 21) | (0x08 << 10),
    ALDEORH: (1 << 30) | (0x1c1 << 21) | (0x08 << 10),
    ALDEORB: (0 << 30) | (0x1c1 << 21) | (0x08 << 10),
    ALDEORLD: (3 << 30) | (0x1c3 << 21) | (0x08 << 10),
    ALDEORLW: (2 << 30) | (0x1c3 << 21) | (0x08 << 10),
    ALDEORLH: (1 << 30) | (0x1c3 << 21) | (0x08 << 10),
    ALDEORLB: (0 << 30) | (0x1c3 << 21) | (0x08 << 10),
    ALDORAD: (3 << 30) | (0x1c5 << 21) | (0x0c << 10),
    ALDORAW: (2 << 30) | (0x1c5 << 21) | (0x0c << 10),
    ALDORAH: (1 << 30) | (0x1c5 << 21) | (0x0c << 10),
    ALDORAB: (0 << 30) | (0x1c5 << 21) | (0x0c << 10),
    ALDORALD: (3 << 30) | (0x1c7 << 21) | (0x0c << 10),
    ALDORALW: (2 << 30) | (0x1c7 << 21) | (0x0c << 10),
    ALDORALH: (1 << 30) | (0x1c7 << 21) | (0x0c << 10),
    ALDORALB: (0 << 30) | (0x1c7 << 21) | (0x0c << 10),
    ALDORD: (3 << 30) | (0x1c1 << 21) | (0x0c << 10),
    ALDORW: (2 << 30) | (0x1c1 << 21) | (0x0c << 10),
    ALDORH: (1 << 30) | (0x1c1 << 21) | (0x0c << 10),
    ALDORB: (0 << 30) | (0x1c1 << 21) | (0x0c << 10),
    ALDORLD: (3 << 30) | (0x1c3 << 21) | (0x0c << 10),
    ALDORLW: (2 << 30) | (0x1c3 << 21) | (0x0c << 10),
    ALDORLH: (1 << 30) | (0x1c3 << 21) | (0x0c << 10),
    ALDORLB: (0 << 30) | (0x1c3 << 21) | (0x0c << 10),
}

//x:linkname atomic_swp cmd/internal/obj/arm64.atomicSWP
let atomic_swp: {obj::As: uint32} = {
    ASWPAD: (3 << 30) | (0x1c5 << 21) | (0x20 << 10),
    ASWPAW: (2 << 30) | (0x1c5 << 21) | (0x20 << 10),
    ASWPAH: (1 << 30) | (0x1c5 << 21) | (0x20 << 10),
    ASWPAB: (0 << 30) | (0x1c5 << 21) | (0x20 << 10),
    ASWPALD: (3 << 30) | (0x1c7 << 21) | (0x20 << 10),
    ASWPALW: (2 << 30) | (0x1c7 << 21) | (0x20 << 10),
    ASWPALH: (1 << 30) | (0x1c7 << 21) | (0x20 << 10),
    ASWPALB: (0 << 30) | (0x1c7 << 21) | (0x20 << 10),
    ASWPD: (3 << 30) | (0x1c1 << 21) | (0x20 << 10),
    ASWPW: (2 << 30) | (0x1c1 << 21) | (0x20 << 10),
    ASWPH: (1 << 30) | (0x1c1 << 21) | (0x20 << 10),
    ASWPB: (0 << 30) | (0x1c1 << 21) | (0x20 << 10),
    ASWPLD: (3 << 30) | (0x1c3 << 21) | (0x20 << 10),
    ASWPLW: (2 << 30) | (0x1c3 << 21) | (0x20 << 10),
    ASWPLH: (1 << 30) | (0x1c3 << 21) | (0x20 << 10),
    ASWPLB: (0 << 30) | (0x1c3 << 21) | (0x20 << 10),
    ACASD: (3 << 30) | (0x45 << 21) | (0x1f << 10),
    ACASW: (2 << 30) | (0x45 << 21) | (0x1f << 10),
    ACASH: (1 << 30) | (0x45 << 21) | (0x1f << 10),
    ACASB: (0 << 30) | (0x45 << 21) | (0x1f << 10),
    ACASAD: (3 << 30) | (0x47 << 21) | (0x1f << 10),
    ACASAW: (2 << 30) | (0x47 << 21) | (0x1f << 10),
    ACASLD: (3 << 30) | (0x45 << 21) | (0x3f << 10),
    ACASLW: (2 << 30) | (0x45 << 21) | (0x3f << 10),
    ACASALD: (3 << 30) | (0x47 << 21) | (0x3f << 10),
    ACASALW: (2 << 30) | (0x47 << 21) | (0x3f << 10),
    ACASALH: (1 << 30) | (0x47 << 21) | (0x3f << 10),
    ACASALB: (0 << 30) | (0x47 << 21) | (0x3f << 10),
}

//x:linkname atomic_casp cmd/internal/obj/arm64.atomicCASP
let atomic_casp: {obj::As: uint32} = { ACASPD: (1 << 30) | (0x41 << 21) | (0x1f << 10), ACASPW: (0 << 30) | (0x41 << 21) | (0x1f << 10) }

let mutable oprange: [[Optab]; obj::ALLOWED_OP_CODES]

let mutable xcmp: [[boolean; C_NCLASS]; C_NCLASS]

export const S32 = 0 << 31

export const S64 = 1 << 31

export const SBIT = 1 << 29

export const LSL0_32 = 2 << 13

export const LSL0_64 = 3 << 13

//x:linkname opdp2 cmd/internal/obj/arm64.OPDP2
export function opdp2(x: uint32) -> uint32 {
    return (0 << 30) | (0 << 29) | (0xd6 << 21) | (x << 10)
}

//x:linkname opdp3 cmd/internal/obj/arm64.OPDP3
export function opdp3(sf: uint32, op54: uint32, op31: uint32, o0: uint32) -> uint32 {
    return (sf << 31) | (op54 << 29) | (0x1B << 24) | (op31 << 21) | (o0 << 15)
}

//x:linkname op_bcc cmd/internal/obj/arm64.OPBcc
export function op_bcc(x: uint32) -> uint32 {
    return (0x2A << 25) | (0 << 24) | (0 << 4) | (x & 15)
}

//x:linkname opblr cmd/internal/obj/arm64.OPBLR
export function opblr(x: uint32) -> uint32 {
    return (0x6B << 25) | (0 << 23) | (x << 21) | (0x1F << 16) | (0 << 10)
}

//x:linkname sysop cmd/internal/obj/arm64.SYSOP
export function sysop(l: uint32, op0: uint32, op1: uint32, crn: uint32, crm: uint32, op2: uint32, rt: uint32) -> uint32 {
    return (0x354 << 22) | (l << 21) | (op0 << 19) | (op1 << 16) | ((crn & 15) << 12) | ((crm & 15) << 8) | (op2 << 5) | rt
}

//x:linkname syshint cmd/internal/obj/arm64.SYSHINT
export function syshint(x: uint32) -> uint32 {
    return sysop(0, 0, 3, 2, 0, x, 0x1F)
}

//x:linkname ldstr cmd/internal/obj/arm64.LDSTR
export function ldstr(sz: uint32, v: uint32, opc: uint32) -> uint32 {
    return (sz << 30) | (7 << 27) | (v << 26) | (opc << 22)
}

//x:linkname ld2_str cmd/internal/obj/arm64.LD2STR
export function ld2_str(o: uint32) -> uint32 {
    return o & ~((3 << 22) as uint32)
}

//x:linkname ldstx cmd/internal/obj/arm64.LDSTX
export function ldstx(sz: uint32, o2: uint32, l: uint32, o1: uint32, o0: uint32) -> uint32 {
    return (sz << 30) | (0x8 << 24) | (o2 << 23) | (l << 22) | (o1 << 21) | (o0 << 15)
}

//x:linkname fpcmp cmd/internal/obj/arm64.FPCMP
export function fpcmp(m: uint32, s: uint32, type_: uint32, op: uint32, op2: uint32) -> uint32 {
    return (m << 31) | (s << 29) | (0x1E << 24) | (type_ << 22) | (1 << 21) | (op << 14) | (8 << 10) | op2
}

//x:linkname fpccmp cmd/internal/obj/arm64.FPCCMP
export function fpccmp(m: uint32, s: uint32, type_: uint32, op: uint32) -> uint32 {
    return (m << 31) | (s << 29) | (0x1E << 24) | (type_ << 22) | (1 << 21) | (1 << 10) | (op << 4)
}

//x:linkname fpop1_s cmd/internal/obj/arm64.FPOP1S
export function fpop1_s(m: uint32, s: uint32, type_: uint32, op: uint32) -> uint32 {
    return (m << 31) | (s << 29) | (0x1E << 24) | (type_ << 22) | (1 << 21) | (op << 15) | (0x10 << 10)
}

//x:linkname fpop2_s cmd/internal/obj/arm64.FPOP2S
export function fpop2_s(m: uint32, s: uint32, type_: uint32, op: uint32) -> uint32 {
    return (m << 31) | (s << 29) | (0x1E << 24) | (type_ << 22) | (1 << 21) | (op << 12) | (2 << 10)
}

//x:linkname fpop3_s cmd/internal/obj/arm64.FPOP3S
export function fpop3_s(m: uint32, s: uint32, type_: uint32, op: uint32, op2: uint32) -> uint32 {
    return (m << 31) | (s << 29) | (0x1F << 24) | (type_ << 22) | (op << 21) | (op2 << 15)
}

//x:linkname fpcvti cmd/internal/obj/arm64.FPCVTI
export function fpcvti(sf: uint32, s: uint32, type_: uint32, rmode: uint32, op: uint32) -> uint32 {
    return (sf << 31) | (s << 29) | (0x1E << 24) | (type_ << 22) | (1 << 21) | (rmode << 19) | (op << 16) | (0 << 10)
}

//x:linkname adr cmd/internal/obj/arm64.ADR
export function adr(p: uint32, o: uint32, rt: uint32) -> uint32 {
    return (p << 31) | ((o & 3) << 29) | (0x10 << 24) | (((o >> 2) & 0x7FFFF) << 5) | (rt & 31)
}

//x:linkname opbit cmd/internal/obj/arm64.OPBIT
export function opbit(x: uint32) -> uint32 {
    return (1 << 30) | (0 << 29) | (0xD6 << 21) | (0 << 16) | (x << 10)
}

//x:linkname movconst cmd/internal/obj/arm64.MOVCONST
export function movconst(d: int64, s: integer, rt: integer) -> uint32 {
    return ((((d >> ((s * 16) as uint)) & 0xFFFF) << 5) as uint32) | (((s as uint32) & 3) << 21) | ((rt & 31) as uint32)
}

//x:linkname asimdall cmd/internal/obj/arm64.ASIMDALL
export function asimdall(u: uint32, size: uint32, opcode: uint32) -> uint32 {
    return (u << 29) | (0x7 << 25) | (size << 22) | (3 << 20) | (opcode << 12) | (1 << 11)
}

//x:linkname asimddiff cmd/internal/obj/arm64.ASIMDDIFF
export function asimddiff(u: uint32, opcode: uint32) -> uint32 {
    return (u << 29) | (0x7 << 25) | (1 << 21) | (opcode << 12)
}

//x:linkname asimdmisc cmd/internal/obj/arm64.ASIMDMISC
export function asimdmisc(u: uint32, size: uint32, opcode: uint32) -> uint32 {
    return (u << 29) | (0x7 << 25) | (size << 22) | (1 << 21) | (opcode << 12) | (1 << 11)
}

//x:linkname asimdperm cmd/internal/obj/arm64.ASIMDPERM
export function asimdperm(opcode: uint32) -> uint32 {
    return (0x7 << 25) | (opcode << 12) | (1 << 11)
}

//x:linkname asimdsame cmd/internal/obj/arm64.ASIMDSAME
export function asimdsame(u: uint32, size: uint32, opcode: uint32) -> uint32 {
    return (u << 29) | (0x7 << 25) | (size << 22) | (1 << 21) | (opcode << 11) | (1 << 10)
}

//x:linkname asimdshf cmd/internal/obj/arm64.ASIMDSHF
export function asimdshf(u: uint32, opcode: uint32) -> uint32 {
    return (u << 29) | (0xF << 24) | (opcode << 11) | (1 << 10)
}

// Optab.flag
export const LFROM = 1

export const LTO = 2

export const NOTUSETMP = 4

export const BRANCH14_BITS = 8

export const BRANCH19_BITS = 16

let mutable optab: [Optab] = [Optab {
    as: obj::ATEXT,
    a1: C_ADDR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_TEXTSIZE,
    a5: C_NONE,
    type_: 0,
    size_: 0,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AADD,
    a1: C_ZREG,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 1,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AADD,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 1,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AADC,
    a1: C_ZREG,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 1,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AADC,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 1,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ANEG,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 25,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ANEG,
    a1: C_NONE,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 25,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ANGC,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 17,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ACMP,
    a1: C_ZREG,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 1,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AADD,
    a1: C_ADDCON,
    a2: C_RSP,
    a3: C_NONE,
    a4: C_RSP,
    a5: C_NONE,
    type_: 2,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AADD,
    a1: C_ADDCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_RSP,
    a5: C_NONE,
    type_: 2,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ACMP,
    a1: C_ADDCON,
    a2: C_RSP,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 2,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AADD,
    a1: C_MOVCON,
    a2: C_RSP,
    a3: C_NONE,
    a4: C_RSP,
    a5: C_NONE,
    type_: 62,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AADD,
    a1: C_MOVCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_RSP,
    a5: C_NONE,
    type_: 62,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ACMP,
    a1: C_MOVCON,
    a2: C_RSP,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 62,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AADD,
    a1: C_BITCON,
    a2: C_RSP,
    a3: C_NONE,
    a4: C_RSP,
    a5: C_NONE,
    type_: 62,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AADD,
    a1: C_BITCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_RSP,
    a5: C_NONE,
    type_: 62,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ACMP,
    a1: C_BITCON,
    a2: C_RSP,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 62,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AADD,
    a1: C_ADDCON2,
    a2: C_RSP,
    a3: C_NONE,
    a4: C_RSP,
    a5: C_NONE,
    type_: 48,
    size_: 8,
    param: 0,
    flag: NOTUSETMP,
    scond: 0,
}, Optab {
    as: AADD,
    a1: C_ADDCON2,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_RSP,
    a5: C_NONE,
    type_: 48,
    size_: 8,
    param: 0,
    flag: NOTUSETMP,
    scond: 0,
}, Optab {
    as: AADD,
    a1: C_MOVCON2,
    a2: C_RSP,
    a3: C_NONE,
    a4: C_RSP,
    a5: C_NONE,
    type_: 13,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AADD,
    a1: C_MOVCON2,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_RSP,
    a5: C_NONE,
    type_: 13,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AADD,
    a1: C_MOVCON3,
    a2: C_RSP,
    a3: C_NONE,
    a4: C_RSP,
    a5: C_NONE,
    type_: 13,
    size_: 16,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AADD,
    a1: C_MOVCON3,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_RSP,
    a5: C_NONE,
    type_: 13,
    size_: 16,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AADD,
    a1: C_VCON,
    a2: C_RSP,
    a3: C_NONE,
    a4: C_RSP,
    a5: C_NONE,
    type_: 13,
    size_: 20,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AADD,
    a1: C_VCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_RSP,
    a5: C_NONE,
    type_: 13,
    size_: 20,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ACMP,
    a1: C_MOVCON2,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 13,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ACMP,
    a1: C_MOVCON3,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 13,
    size_: 16,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ACMP,
    a1: C_VCON,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 13,
    size_: 20,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AADD,
    a1: C_SHIFT,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 3,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AADD,
    a1: C_SHIFT,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 3,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMVN,
    a1: C_SHIFT,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 3,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ACMP,
    a1: C_SHIFT,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 3,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ANEG,
    a1: C_SHIFT,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 3,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AADD,
    a1: C_ZREG,
    a2: C_RSP,
    a3: C_NONE,
    a4: C_RSP,
    a5: C_NONE,
    type_: 27,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AADD,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_RSP,
    a5: C_NONE,
    type_: 27,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ACMP,
    a1: C_ZREG,
    a2: C_RSP,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 27,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AADD,
    a1: C_EXTREG,
    a2: C_RSP,
    a3: C_NONE,
    a4: C_RSP,
    a5: C_NONE,
    type_: 27,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AADD,
    a1: C_EXTREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_RSP,
    a5: C_NONE,
    type_: 27,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ACMP,
    a1: C_EXTREG,
    a2: C_RSP,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 27,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AADD,
    a1: C_ZREG,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 1,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AADD,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 1,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMUL,
    a1: C_ZREG,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 15,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMUL,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 15,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMADD,
    a1: C_ZREG,
    a2: C_ZREG,
    a3: C_ZREG,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 15,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AREM,
    a1: C_ZREG,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 16,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AREM,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 16,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASDIV,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 1,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASDIV,
    a1: C_ZREG,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 1,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFADDS,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 54,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFADDS,
    a1: C_FREG,
    a2: C_FREG,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 54,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMSUBD,
    a1: C_FREG,
    a2: C_FREG,
    a3: C_FREG,
    a4: C_FREG,
    a5: C_NONE,
    type_: 15,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFCMPS,
    a1: C_FREG,
    a2: C_FREG,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 56,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFCMPS,
    a1: C_FCON,
    a2: C_FREG,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 56,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVADDP,
    a1: C_ARNG,
    a2: C_ARNG,
    a3: C_NONE,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 72,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVCMEQ,
    a1: C_ARNG,
    a2: C_ARNG,
    a3: C_NONE,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 72,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVCMEQ,
    a1: C_ZCON,
    a2: C_ARNG,
    a3: C_NONE,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 109,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVCMLE,
    a1: C_ZCON,
    a2: C_ARNG,
    a3: C_NONE,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 109,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVFCMEQ,
    a1: C_ARNG,
    a2: C_ARNG,
    a3: C_NONE,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 72,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVFCMEQ,
    a1: C_FCON,
    a2: C_ARNG,
    a3: C_NONE,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 109,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVFCMLE,
    a1: C_FCON,
    a2: C_ARNG,
    a3: C_NONE,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 109,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVADD,
    a1: C_ARNG,
    a2: C_ARNG,
    a3: C_NONE,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 72,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVADD,
    a1: C_VREG,
    a2: C_VREG,
    a3: C_NONE,
    a4: C_VREG,
    a5: C_NONE,
    type_: 89,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVADD,
    a1: C_VREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_VREG,
    a5: C_NONE,
    type_: 89,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVADDV,
    a1: C_ARNG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_VREG,
    a5: C_NONE,
    type_: 85,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AAND,
    a1: C_ZREG,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 1,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AAND,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 1,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AANDS,
    a1: C_ZREG,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 1,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AANDS,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 1,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ATST,
    a1: C_ZREG,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 1,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AAND,
    a1: C_MBCON,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_RSP,
    a5: C_NONE,
    type_: 53,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AAND,
    a1: C_MBCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_RSP,
    a5: C_NONE,
    type_: 53,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AANDS,
    a1: C_MBCON,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 53,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AANDS,
    a1: C_MBCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 53,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ATST,
    a1: C_MBCON,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 53,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AAND,
    a1: C_BITCON,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_RSP,
    a5: C_NONE,
    type_: 53,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AAND,
    a1: C_BITCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_RSP,
    a5: C_NONE,
    type_: 53,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AANDS,
    a1: C_BITCON,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 53,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AANDS,
    a1: C_BITCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 53,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ATST,
    a1: C_BITCON,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 53,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AAND,
    a1: C_MOVCON,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 62,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AAND,
    a1: C_MOVCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 62,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AANDS,
    a1: C_MOVCON,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 62,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AANDS,
    a1: C_MOVCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 62,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ATST,
    a1: C_MOVCON,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 62,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AAND,
    a1: C_MOVCON2,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 28,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AAND,
    a1: C_MOVCON2,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 28,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AAND,
    a1: C_MOVCON3,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 28,
    size_: 16,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AAND,
    a1: C_MOVCON3,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 28,
    size_: 16,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AAND,
    a1: C_VCON,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 28,
    size_: 20,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AAND,
    a1: C_VCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 28,
    size_: 20,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AANDS,
    a1: C_MOVCON2,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 28,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AANDS,
    a1: C_MOVCON2,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 28,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AANDS,
    a1: C_MOVCON3,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 28,
    size_: 16,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AANDS,
    a1: C_MOVCON3,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 28,
    size_: 16,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AANDS,
    a1: C_VCON,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 28,
    size_: 20,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AANDS,
    a1: C_VCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 28,
    size_: 20,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ATST,
    a1: C_MOVCON2,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 28,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ATST,
    a1: C_MOVCON3,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 28,
    size_: 16,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ATST,
    a1: C_VCON,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 28,
    size_: 20,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AAND,
    a1: C_SHIFT,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 3,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AAND,
    a1: C_SHIFT,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 3,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AANDS,
    a1: C_SHIFT,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 3,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AANDS,
    a1: C_SHIFT,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 3,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ATST,
    a1: C_SHIFT,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 3,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_RSP,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_RSP,
    a5: C_NONE,
    type_: 24,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 24,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMVN,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 24,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVB,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 45,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVH,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 45,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVW,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 45,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVW,
    a1: C_MBCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 32,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_MBCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 32,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVW,
    a1: C_MOVCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 32,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_MOVCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 32,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVW,
    a1: C_BITCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_RSP,
    a5: C_NONE,
    type_: 32,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_BITCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_RSP,
    a5: C_NONE,
    type_: 32,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVW,
    a1: C_MOVCON2,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 12,
    size_: 8,
    param: 0,
    flag: NOTUSETMP,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_MOVCON2,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 12,
    size_: 8,
    param: 0,
    flag: NOTUSETMP,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_MOVCON3,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 12,
    size_: 12,
    param: 0,
    flag: NOTUSETMP,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_VCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 12,
    size_: 16,
    param: 0,
    flag: NOTUSETMP,
    scond: 0,
}, Optab {
    as: AMOVK,
    a1: C_VCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 33,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_AACON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_RSP,
    a5: C_NONE,
    type_: 4,
    size_: 4,
    param: REGFROM,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_AACON2,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_RSP,
    a5: C_NONE,
    type_: 4,
    size_: 8,
    param: REGFROM,
    flag: NOTUSETMP,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_LACON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_RSP,
    a5: C_NONE,
    type_: 34,
    size_: 8,
    param: REGSP,
    flag: LFROM,
    scond: 0,
}, Optab {
    as: AVMOVS,
    a1: C_ADDR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_VREG,
    a5: C_NONE,
    type_: 65,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVMOVD,
    a1: C_ADDR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_VREG,
    a5: C_NONE,
    type_: 65,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVMOVQ,
    a1: C_ADDR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_VREG,
    a5: C_NONE,
    type_: 65,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AB,
    a1: C_NONE,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_SBRA,
    a5: C_NONE,
    type_: 5,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ABL,
    a1: C_NONE,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_SBRA,
    a5: C_NONE,
    type_: 5,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AB,
    a1: C_NONE,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZOREG,
    a5: C_NONE,
    type_: 6,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ABL,
    a1: C_NONE,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 6,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ABL,
    a1: C_NONE,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZOREG,
    a5: C_NONE,
    type_: 6,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: obj::ARET,
    a1: C_NONE,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 6,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: obj::ARET,
    a1: C_NONE,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZOREG,
    a5: C_NONE,
    type_: 6,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ABEQ,
    a1: C_NONE,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_SBRA,
    a5: C_NONE,
    type_: 7,
    size_: 4,
    param: 0,
    flag: BRANCH19_BITS,
    scond: 0,
}, Optab {
    as: ACBZ,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_SBRA,
    a5: C_NONE,
    type_: 39,
    size_: 4,
    param: 0,
    flag: BRANCH19_BITS,
    scond: 0,
}, Optab {
    as: ATBZ,
    a1: C_VCON,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_SBRA,
    a5: C_NONE,
    type_: 40,
    size_: 4,
    param: 0,
    flag: BRANCH14_BITS,
    scond: 0,
}, Optab {
    as: AERET,
    a1: C_NONE,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 41,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AADRP,
    a1: C_SBRA,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 60,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AADR,
    a1: C_SBRA,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 61,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ACLREX,
    a1: C_NONE,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_VCON,
    a5: C_NONE,
    type_: 38,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ACLREX,
    a1: C_NONE,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 38,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ABFM,
    a1: C_VCON,
    a2: C_ZREG,
    a3: C_VCON,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 42,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ABFI,
    a1: C_VCON,
    a2: C_ZREG,
    a3: C_VCON,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 43,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AEXTR,
    a1: C_VCON,
    a2: C_ZREG,
    a3: C_ZREG,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 44,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASXTB,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 45,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ACLS,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 46,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALSL,
    a1: C_VCON,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 8,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALSL,
    a1: C_VCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 8,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALSL,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 9,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALSL,
    a1: C_ZREG,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 9,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASVC,
    a1: C_VCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 10,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASVC,
    a1: C_NONE,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 10,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ADWORD,
    a1: C_NONE,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_VCON,
    a5: C_NONE,
    type_: 11,
    size_: 8,
    param: 0,
    flag: NOTUSETMP,
    scond: 0,
}, Optab {
    as: ADWORD,
    a1: C_NONE,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LEXT,
    a5: C_NONE,
    type_: 11,
    size_: 8,
    param: 0,
    flag: NOTUSETMP,
    scond: 0,
}, Optab {
    as: ADWORD,
    a1: C_NONE,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ADDR,
    a5: C_NONE,
    type_: 11,
    size_: 8,
    param: 0,
    flag: NOTUSETMP,
    scond: 0,
}, Optab {
    as: ADWORD,
    a1: C_NONE,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LACON,
    a5: C_NONE,
    type_: 11,
    size_: 8,
    param: 0,
    flag: NOTUSETMP,
    scond: 0,
}, Optab {
    as: AWORD,
    a1: C_NONE,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LCON,
    a5: C_NONE,
    type_: 14,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AWORD,
    a1: C_NONE,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LEXT,
    a5: C_NONE,
    type_: 14,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AWORD,
    a1: C_NONE,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ADDR,
    a5: C_NONE,
    type_: 14,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVW,
    a1: C_VCONADDR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 68,
    size_: 8,
    param: 0,
    flag: NOTUSETMP,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_VCONADDR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 68,
    size_: 8,
    param: 0,
    flag: NOTUSETMP,
    scond: 0,
}, Optab {
    as: AMOVB,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ADDR,
    a5: C_NONE,
    type_: 64,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVH,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ADDR,
    a5: C_NONE,
    type_: 64,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVW,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ADDR,
    a5: C_NONE,
    type_: 64,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ADDR,
    a5: C_NONE,
    type_: 64,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVB,
    a1: C_ADDR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 65,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVH,
    a1: C_ADDR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 65,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVW,
    a1: C_ADDR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 65,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_ADDR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 65,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_GOTADDR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 71,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_TLS_LE,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 69,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_TLS_IE,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 70,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVS,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ADDR,
    a5: C_NONE,
    type_: 64,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVS,
    a1: C_ADDR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 65,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVD,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ADDR,
    a5: C_NONE,
    type_: 64,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVD,
    a1: C_ADDR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 65,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVQ,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ADDR,
    a5: C_NONE,
    type_: 64,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVQ,
    a1: C_ADDR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 65,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVS,
    a1: C_FCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 55,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVS,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 54,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVD,
    a1: C_FCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 55,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVD,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 54,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVS,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 29,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVS,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 29,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVD,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 29,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVD,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 29,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFCVTZSD,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 29,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASCVTFD,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 29,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFCVTSD,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 29,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVMOV,
    a1: C_ELEM,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 73,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVMOV,
    a1: C_ELEM,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ELEM,
    a5: C_NONE,
    type_: 92,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVMOV,
    a1: C_ELEM,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_VREG,
    a5: C_NONE,
    type_: 80,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVMOV,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 82,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVMOV,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ELEM,
    a5: C_NONE,
    type_: 78,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVMOV,
    a1: C_ARNG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 83,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVDUP,
    a1: C_ELEM,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 79,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVDUP,
    a1: C_ELEM,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_VREG,
    a5: C_NONE,
    type_: 80,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVDUP,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 82,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVMOVI,
    a1: C_ADDCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 86,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVFMLA,
    a1: C_ARNG,
    a2: C_ARNG,
    a3: C_NONE,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 72,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVEXT,
    a1: C_VCON,
    a2: C_ARNG,
    a3: C_ARNG,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 94,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVTBL,
    a1: C_ARNG,
    a2: C_NONE,
    a3: C_LIST,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 100,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVUSHR,
    a1: C_VCON,
    a2: C_ARNG,
    a3: C_NONE,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 95,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVXTN,
    a1: C_ARNG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 95,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVSQSHL,
    a1: C_VCON,
    a2: C_ARNG,
    a3: C_NONE,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 95,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVZIP1,
    a1: C_ARNG,
    a2: C_ARNG,
    a3: C_NONE,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 72,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVSQSHL,
    a1: C_ARNG,
    a2: C_ARNG,
    a3: C_NONE,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 72,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVUSHLL,
    a1: C_VCON,
    a2: C_ARNG,
    a3: C_NONE,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 102,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVUXTL,
    a1: C_ARNG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 102,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVUADDW,
    a1: C_ARNG,
    a2: C_ARNG,
    a3: C_NONE,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 105,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ACSEL,
    a1: C_COND,
    a2: C_ZREG,
    a3: C_ZREG,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 18,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ACINC,
    a1: C_COND,
    a2: C_ZREG,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 18,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ACSET,
    a1: C_COND,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 18,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFCSELD,
    a1: C_COND,
    a2: C_FREG,
    a3: C_FREG,
    a4: C_FREG,
    a5: C_NONE,
    type_: 18,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ACCMN,
    a1: C_COND,
    a2: C_ZREG,
    a3: C_ZREG,
    a4: C_VCON,
    a5: C_NONE,
    type_: 19,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ACCMN,
    a1: C_COND,
    a2: C_ZREG,
    a3: C_VCON,
    a4: C_VCON,
    a5: C_NONE,
    type_: 19,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFCCMPS,
    a1: C_COND,
    a2: C_FREG,
    a3: C_FREG,
    a4: C_VCON,
    a5: C_NONE,
    type_: 57,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVB,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_UAUTO4_K,
    a5: C_NONE,
    type_: 20,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVB,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_UOREG4_K,
    a5: C_NONE,
    type_: 20,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVH,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_UAUTO8_K,
    a5: C_NONE,
    type_: 20,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVH,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_UOREG8_K,
    a5: C_NONE,
    type_: 20,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVW,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_UAUTO16_K,
    a5: C_NONE,
    type_: 20,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVW,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_UOREG16_K,
    a5: C_NONE,
    type_: 20,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_UAUTO32_K,
    a5: C_NONE,
    type_: 20,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_UOREG32_K,
    a5: C_NONE,
    type_: 20,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVS,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_UAUTO16_K,
    a5: C_NONE,
    type_: 20,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVS,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_UOREG16_K,
    a5: C_NONE,
    type_: 20,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVD,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_UAUTO32_K,
    a5: C_NONE,
    type_: 20,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVD,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_UOREG32_K,
    a5: C_NONE,
    type_: 20,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVQ,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_UAUTO64_K,
    a5: C_NONE,
    type_: 20,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVQ,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_UOREG64_K,
    a5: C_NONE,
    type_: 20,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVB,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NSAUTO,
    a5: C_NONE,
    type_: 20,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVB,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NSOREG,
    a5: C_NONE,
    type_: 20,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVH,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NSAUTO,
    a5: C_NONE,
    type_: 20,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVH,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NSOREG,
    a5: C_NONE,
    type_: 20,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVW,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NSAUTO,
    a5: C_NONE,
    type_: 20,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVW,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NSOREG,
    a5: C_NONE,
    type_: 20,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NSAUTO,
    a5: C_NONE,
    type_: 20,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NSOREG,
    a5: C_NONE,
    type_: 20,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVS,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NSAUTO,
    a5: C_NONE,
    type_: 20,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVS,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NSOREG,
    a5: C_NONE,
    type_: 20,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVD,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NSAUTO,
    a5: C_NONE,
    type_: 20,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVD,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NSOREG,
    a5: C_NONE,
    type_: 20,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVQ,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NSAUTO,
    a5: C_NONE,
    type_: 20,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVQ,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NSOREG,
    a5: C_NONE,
    type_: 20,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVB,
    a1: C_UAUTO4_K,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 21,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVB,
    a1: C_UOREG4_K,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 21,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVH,
    a1: C_UAUTO8_K,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 21,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVH,
    a1: C_UOREG8_K,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 21,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVW,
    a1: C_UAUTO16_K,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 21,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVW,
    a1: C_UOREG16_K,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 21,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_UAUTO32_K,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 21,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_UOREG32_K,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 21,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVS,
    a1: C_UAUTO16_K,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 21,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVS,
    a1: C_UOREG16_K,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 21,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVD,
    a1: C_UAUTO32_K,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 21,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVD,
    a1: C_UOREG32_K,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 21,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVQ,
    a1: C_UAUTO64_K,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 21,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVQ,
    a1: C_UOREG64_K,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 21,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVB,
    a1: C_NSAUTO,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 21,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVB,
    a1: C_NSOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 21,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVH,
    a1: C_NSAUTO,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 21,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVH,
    a1: C_NSOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 21,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVW,
    a1: C_NSAUTO,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 21,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVW,
    a1: C_NSOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 21,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_NSAUTO,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 21,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_NSOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 21,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVS,
    a1: C_NSAUTO,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 21,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVS,
    a1: C_NSOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 21,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVD,
    a1: C_NSAUTO,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 21,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVD,
    a1: C_NSOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 21,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVQ,
    a1: C_NSAUTO,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 21,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVQ,
    a1: C_NSOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 21,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVB,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LAUTO,
    a5: C_NONE,
    type_: 30,
    size_: 8,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVB,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LAUTOPOOL,
    a5: C_NONE,
    type_: 30,
    size_: 8,
    param: REGSP,
    flag: LTO,
    scond: 0,
}, Optab {
    as: AMOVB,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 30,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVB,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREGPOOL,
    a5: C_NONE,
    type_: 30,
    size_: 8,
    param: 0,
    flag: LTO,
    scond: 0,
}, Optab {
    as: AMOVH,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LAUTO,
    a5: C_NONE,
    type_: 30,
    size_: 8,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVH,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LAUTOPOOL,
    a5: C_NONE,
    type_: 30,
    size_: 8,
    param: REGSP,
    flag: LTO,
    scond: 0,
}, Optab {
    as: AMOVH,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 30,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVH,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREGPOOL,
    a5: C_NONE,
    type_: 30,
    size_: 8,
    param: 0,
    flag: LTO,
    scond: 0,
}, Optab {
    as: AMOVW,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LAUTO,
    a5: C_NONE,
    type_: 30,
    size_: 8,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVW,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LAUTOPOOL,
    a5: C_NONE,
    type_: 30,
    size_: 8,
    param: REGSP,
    flag: LTO,
    scond: 0,
}, Optab {
    as: AMOVW,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 30,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVW,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREGPOOL,
    a5: C_NONE,
    type_: 30,
    size_: 8,
    param: 0,
    flag: LTO,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LAUTO,
    a5: C_NONE,
    type_: 30,
    size_: 8,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LAUTOPOOL,
    a5: C_NONE,
    type_: 30,
    size_: 8,
    param: REGSP,
    flag: LTO,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 30,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREGPOOL,
    a5: C_NONE,
    type_: 30,
    size_: 8,
    param: 0,
    flag: LTO,
    scond: 0,
}, Optab {
    as: AFMOVS,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LAUTO,
    a5: C_NONE,
    type_: 30,
    size_: 8,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVS,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LAUTOPOOL,
    a5: C_NONE,
    type_: 30,
    size_: 8,
    param: REGSP,
    flag: LTO,
    scond: 0,
}, Optab {
    as: AFMOVS,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 30,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVS,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREGPOOL,
    a5: C_NONE,
    type_: 30,
    size_: 8,
    param: 0,
    flag: LTO,
    scond: 0,
}, Optab {
    as: AFMOVD,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LAUTO,
    a5: C_NONE,
    type_: 30,
    size_: 8,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVD,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LAUTOPOOL,
    a5: C_NONE,
    type_: 30,
    size_: 8,
    param: REGSP,
    flag: LTO,
    scond: 0,
}, Optab {
    as: AFMOVD,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 30,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVD,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREGPOOL,
    a5: C_NONE,
    type_: 30,
    size_: 8,
    param: 0,
    flag: LTO,
    scond: 0,
}, Optab {
    as: AFMOVQ,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LAUTO,
    a5: C_NONE,
    type_: 30,
    size_: 8,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVQ,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LAUTOPOOL,
    a5: C_NONE,
    type_: 30,
    size_: 8,
    param: REGSP,
    flag: LTO,
    scond: 0,
}, Optab {
    as: AFMOVQ,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 30,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVQ,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREGPOOL,
    a5: C_NONE,
    type_: 30,
    size_: 8,
    param: 0,
    flag: LTO,
    scond: 0,
}, Optab {
    as: AMOVB,
    a1: C_LAUTO,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 31,
    size_: 8,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVB,
    a1: C_LAUTOPOOL,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 31,
    size_: 8,
    param: REGSP,
    flag: LFROM,
    scond: 0,
}, Optab {
    as: AMOVB,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 31,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVB,
    a1: C_LOREGPOOL,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 31,
    size_: 8,
    param: 0,
    flag: LFROM,
    scond: 0,
}, Optab {
    as: AMOVH,
    a1: C_LAUTO,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 31,
    size_: 8,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVH,
    a1: C_LAUTOPOOL,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 31,
    size_: 8,
    param: REGSP,
    flag: LFROM,
    scond: 0,
}, Optab {
    as: AMOVH,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 31,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVH,
    a1: C_LOREGPOOL,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 31,
    size_: 8,
    param: 0,
    flag: LFROM,
    scond: 0,
}, Optab {
    as: AMOVW,
    a1: C_LAUTO,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 31,
    size_: 8,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVW,
    a1: C_LAUTOPOOL,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 31,
    size_: 8,
    param: REGSP,
    flag: LFROM,
    scond: 0,
}, Optab {
    as: AMOVW,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 31,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVW,
    a1: C_LOREGPOOL,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 31,
    size_: 8,
    param: 0,
    flag: LFROM,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_LAUTO,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 31,
    size_: 8,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_LAUTOPOOL,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 31,
    size_: 8,
    param: REGSP,
    flag: LFROM,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 31,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_LOREGPOOL,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 31,
    size_: 8,
    param: 0,
    flag: LFROM,
    scond: 0,
}, Optab {
    as: AFMOVS,
    a1: C_LAUTO,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 31,
    size_: 8,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVS,
    a1: C_LAUTOPOOL,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 31,
    size_: 8,
    param: REGSP,
    flag: LFROM,
    scond: 0,
}, Optab {
    as: AFMOVS,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 31,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVS,
    a1: C_LOREGPOOL,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 31,
    size_: 8,
    param: 0,
    flag: LFROM,
    scond: 0,
}, Optab {
    as: AFMOVD,
    a1: C_LAUTO,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 31,
    size_: 8,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVD,
    a1: C_LAUTOPOOL,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 31,
    size_: 8,
    param: REGSP,
    flag: LFROM,
    scond: 0,
}, Optab {
    as: AFMOVD,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 31,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVD,
    a1: C_LOREGPOOL,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 31,
    size_: 8,
    param: 0,
    flag: LFROM,
    scond: 0,
}, Optab {
    as: AFMOVQ,
    a1: C_LAUTO,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 31,
    size_: 8,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVQ,
    a1: C_LAUTOPOOL,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 31,
    size_: 8,
    param: REGSP,
    flag: LFROM,
    scond: 0,
}, Optab {
    as: AFMOVQ,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 31,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVQ,
    a1: C_LOREGPOOL,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 31,
    size_: 8,
    param: 0,
    flag: LFROM,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 22,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AMOVW,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 22,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AMOVH,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 22,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AMOVB,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 22,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AFMOVS,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 22,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AFMOVD,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 22,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AFMOVQ,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 22,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AMOVD,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 22,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPRE,
}, Optab {
    as: AMOVW,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 22,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPRE,
}, Optab {
    as: AMOVH,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 22,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPRE,
}, Optab {
    as: AMOVB,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 22,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPRE,
}, Optab {
    as: AFMOVS,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 22,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPRE,
}, Optab {
    as: AFMOVD,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 22,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPRE,
}, Optab {
    as: AFMOVQ,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 22,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPRE,
}, Optab {
    as: AMOVD,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 23,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AMOVW,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 23,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AMOVH,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 23,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AMOVB,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 23,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AFMOVS,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 23,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AFMOVD,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 23,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AFMOVQ,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 23,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AMOVD,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 23,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPRE,
}, Optab {
    as: AMOVW,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 23,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPRE,
}, Optab {
    as: AMOVH,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 23,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPRE,
}, Optab {
    as: AMOVB,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 23,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPRE,
}, Optab {
    as: AFMOVS,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 23,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPRE,
}, Optab {
    as: AFMOVD,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 23,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPRE,
}, Optab {
    as: AFMOVQ,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 23,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPRE,
}, Optab {
    as: AMOVD,
    a1: C_ROFF,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 98,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVW,
    a1: C_ROFF,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 98,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVH,
    a1: C_ROFF,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 98,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVB,
    a1: C_ROFF,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 98,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVS,
    a1: C_ROFF,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 98,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVD,
    a1: C_ROFF,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_FREG,
    a5: C_NONE,
    type_: 98,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ROFF,
    a5: C_NONE,
    type_: 99,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVW,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ROFF,
    a5: C_NONE,
    type_: 99,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVH,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ROFF,
    a5: C_NONE,
    type_: 99,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVB,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ROFF,
    a5: C_NONE,
    type_: 99,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVS,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ROFF,
    a5: C_NONE,
    type_: 99,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFMOVD,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ROFF,
    a5: C_NONE,
    type_: 99,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFLDPQ,
    a1: C_NQAUTO_16,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 66,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFLDPQ,
    a1: C_PQAUTO_16,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 66,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFLDPQ,
    a1: C_UAUTO4_K,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 74,
    size_: 8,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFLDPQ,
    a1: C_NAUTO4_K,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 74,
    size_: 8,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFLDPQ,
    a1: C_LAUTO,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 75,
    size_: 12,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFLDPQ,
    a1: C_LAUTOPOOL,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 75,
    size_: 12,
    param: REGSP,
    flag: LFROM,
    scond: 0,
}, Optab {
    as: AFLDPQ,
    a1: C_NQOREG_16,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 66,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFLDPQ,
    a1: C_NQOREG_16,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 66,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPRE,
}, Optab {
    as: AFLDPQ,
    a1: C_NQOREG_16,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 66,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AFLDPQ,
    a1: C_PQOREG_16,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 66,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFLDPQ,
    a1: C_PQOREG_16,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 66,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPRE,
}, Optab {
    as: AFLDPQ,
    a1: C_PQOREG_16,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 66,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AFLDPQ,
    a1: C_UOREG4_K,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 74,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFLDPQ,
    a1: C_NOREG4_K,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 74,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFLDPQ,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 75,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFLDPQ,
    a1: C_LOREGPOOL,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 75,
    size_: 12,
    param: 0,
    flag: LFROM,
    scond: 0,
}, Optab {
    as: AFLDPQ,
    a1: C_ADDR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 88,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFSTPQ,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NQAUTO_16,
    a5: C_NONE,
    type_: 67,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFSTPQ,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PQAUTO_16,
    a5: C_NONE,
    type_: 67,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFSTPQ,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_UAUTO4_K,
    a5: C_NONE,
    type_: 76,
    size_: 8,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFSTPQ,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NAUTO4_K,
    a5: C_NONE,
    type_: 76,
    size_: 8,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFSTPQ,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LAUTO,
    a5: C_NONE,
    type_: 77,
    size_: 12,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFSTPQ,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LAUTOPOOL,
    a5: C_NONE,
    type_: 77,
    size_: 12,
    param: REGSP,
    flag: LTO,
    scond: 0,
}, Optab {
    as: AFSTPQ,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NQOREG_16,
    a5: C_NONE,
    type_: 67,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFSTPQ,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NQOREG_16,
    a5: C_NONE,
    type_: 67,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPRE,
}, Optab {
    as: AFSTPQ,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NQOREG_16,
    a5: C_NONE,
    type_: 67,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AFSTPQ,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PQOREG_16,
    a5: C_NONE,
    type_: 67,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFSTPQ,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PQOREG_16,
    a5: C_NONE,
    type_: 67,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPRE,
}, Optab {
    as: AFSTPQ,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PQOREG_16,
    a5: C_NONE,
    type_: 67,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AFSTPQ,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_UOREG4_K,
    a5: C_NONE,
    type_: 76,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFSTPQ,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NOREG4_K,
    a5: C_NONE,
    type_: 76,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFSTPQ,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 77,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AFSTPQ,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREGPOOL,
    a5: C_NONE,
    type_: 77,
    size_: 12,
    param: 0,
    flag: LTO,
    scond: 0,
}, Optab {
    as: AFSTPQ,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ADDR,
    a5: C_NONE,
    type_: 87,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALDP,
    a1: C_NPAUTO,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 66,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALDP,
    a1: C_PPAUTO,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 66,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALDP,
    a1: C_UAUTO4_K,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 74,
    size_: 8,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALDP,
    a1: C_NAUTO4_K,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 74,
    size_: 8,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALDP,
    a1: C_LAUTO,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 75,
    size_: 12,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALDP,
    a1: C_LAUTOPOOL,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 75,
    size_: 12,
    param: REGSP,
    flag: LFROM,
    scond: 0,
}, Optab {
    as: ALDP,
    a1: C_NPOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 66,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALDP,
    a1: C_NPOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 66,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPRE,
}, Optab {
    as: ALDP,
    a1: C_NPOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 66,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: ALDP,
    a1: C_PPOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 66,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALDP,
    a1: C_PPOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 66,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPRE,
}, Optab {
    as: ALDP,
    a1: C_PPOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 66,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: ALDP,
    a1: C_UOREG4_K,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 74,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALDP,
    a1: C_NOREG4_K,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 74,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALDP,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 75,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALDP,
    a1: C_LOREGPOOL,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 75,
    size_: 12,
    param: 0,
    flag: LFROM,
    scond: 0,
}, Optab {
    as: ALDP,
    a1: C_ADDR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 88,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASTP,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NPAUTO,
    a5: C_NONE,
    type_: 67,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASTP,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PPAUTO,
    a5: C_NONE,
    type_: 67,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASTP,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_UAUTO4_K,
    a5: C_NONE,
    type_: 76,
    size_: 8,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASTP,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NAUTO4_K,
    a5: C_NONE,
    type_: 76,
    size_: 8,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASTP,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LAUTO,
    a5: C_NONE,
    type_: 77,
    size_: 12,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASTP,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LAUTOPOOL,
    a5: C_NONE,
    type_: 77,
    size_: 12,
    param: REGSP,
    flag: LTO,
    scond: 0,
}, Optab {
    as: ASTP,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NPOREG,
    a5: C_NONE,
    type_: 67,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASTP,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NPOREG,
    a5: C_NONE,
    type_: 67,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPRE,
}, Optab {
    as: ASTP,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NPOREG,
    a5: C_NONE,
    type_: 67,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: ASTP,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PPOREG,
    a5: C_NONE,
    type_: 67,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASTP,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PPOREG,
    a5: C_NONE,
    type_: 67,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPRE,
}, Optab {
    as: ASTP,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PPOREG,
    a5: C_NONE,
    type_: 67,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: ASTP,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_UOREG4_K,
    a5: C_NONE,
    type_: 76,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASTP,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NOREG4_K,
    a5: C_NONE,
    type_: 76,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASTP,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 77,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASTP,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREGPOOL,
    a5: C_NONE,
    type_: 77,
    size_: 12,
    param: 0,
    flag: LTO,
    scond: 0,
}, Optab {
    as: ASTP,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ADDR,
    a5: C_NONE,
    type_: 87,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALDPW,
    a1: C_NSAUTO_4,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 66,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALDPW,
    a1: C_PSAUTO_4,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 66,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALDPW,
    a1: C_UAUTO4_K,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 74,
    size_: 8,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALDPW,
    a1: C_NAUTO4_K,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 74,
    size_: 8,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALDPW,
    a1: C_LAUTO,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 75,
    size_: 12,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALDPW,
    a1: C_LAUTOPOOL,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 75,
    size_: 12,
    param: REGSP,
    flag: LFROM,
    scond: 0,
}, Optab {
    as: ALDPW,
    a1: C_NSOREG_4,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 66,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALDPW,
    a1: C_NSOREG_4,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 66,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPRE,
}, Optab {
    as: ALDPW,
    a1: C_NSOREG_4,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 66,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: ALDPW,
    a1: C_PSOREG_4,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 66,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALDPW,
    a1: C_PSOREG_4,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 66,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPRE,
}, Optab {
    as: ALDPW,
    a1: C_PSOREG_4,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 66,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: ALDPW,
    a1: C_UOREG4_K,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 74,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALDPW,
    a1: C_NOREG4_K,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 74,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALDPW,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 75,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALDPW,
    a1: C_LOREGPOOL,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 75,
    size_: 12,
    param: 0,
    flag: LFROM,
    scond: 0,
}, Optab {
    as: ALDPW,
    a1: C_ADDR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 88,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASTPW,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NSAUTO_4,
    a5: C_NONE,
    type_: 67,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASTPW,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PSAUTO_4,
    a5: C_NONE,
    type_: 67,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASTPW,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_UAUTO4_K,
    a5: C_NONE,
    type_: 76,
    size_: 8,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASTPW,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NAUTO4_K,
    a5: C_NONE,
    type_: 76,
    size_: 8,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASTPW,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LAUTO,
    a5: C_NONE,
    type_: 77,
    size_: 12,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASTPW,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LAUTOPOOL,
    a5: C_NONE,
    type_: 77,
    size_: 12,
    param: REGSP,
    flag: LTO,
    scond: 0,
}, Optab {
    as: ASTPW,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NSOREG_4,
    a5: C_NONE,
    type_: 67,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASTPW,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NSOREG_4,
    a5: C_NONE,
    type_: 67,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPRE,
}, Optab {
    as: ASTPW,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NSOREG_4,
    a5: C_NONE,
    type_: 67,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: ASTPW,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PSOREG_4,
    a5: C_NONE,
    type_: 67,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASTPW,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PSOREG_4,
    a5: C_NONE,
    type_: 67,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPRE,
}, Optab {
    as: ASTPW,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PSOREG_4,
    a5: C_NONE,
    type_: 67,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: ASTPW,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_UOREG4_K,
    a5: C_NONE,
    type_: 76,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASTPW,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NOREG4_K,
    a5: C_NONE,
    type_: 76,
    size_: 8,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASTPW,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 77,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASTPW,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREGPOOL,
    a5: C_NONE,
    type_: 77,
    size_: 12,
    param: 0,
    flag: LTO,
    scond: 0,
}, Optab {
    as: ASTPW,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ADDR,
    a5: C_NONE,
    type_: 87,
    size_: 12,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASWPD,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZOREG,
    a5: C_ZREG,
    type_: 47,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASWPD,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZAUTO,
    a5: C_ZREG,
    type_: 47,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: ACASPD,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZOREG,
    a5: C_PAIR,
    type_: 106,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ACASPD,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZAUTO,
    a5: C_PAIR,
    type_: 106,
    size_: 4,
    param: REGSP,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALDAR,
    a1: C_ZOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 58,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALDXR,
    a1: C_ZOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 58,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALDAXR,
    a1: C_ZOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 58,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ALDXP,
    a1: C_ZOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_PAIR,
    a5: C_NONE,
    type_: 58,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASTLR,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZOREG,
    a5: C_NONE,
    type_: 59,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASTXR,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZOREG,
    a5: C_ZREG,
    type_: 59,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASTLXR,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZOREG,
    a5: C_ZREG,
    type_: 59,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASTXP,
    a1: C_PAIR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZOREG,
    a5: C_ZREG,
    type_: 59,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVLD1,
    a1: C_ZOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LIST,
    a5: C_NONE,
    type_: 81,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVLD1,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LIST,
    a5: C_NONE,
    type_: 81,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AVLD1,
    a1: C_ROFF,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LIST,
    a5: C_NONE,
    type_: 81,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AVLD1_R,
    a1: C_ZOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LIST,
    a5: C_NONE,
    type_: 81,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVLD1_R,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LIST,
    a5: C_NONE,
    type_: 81,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AVLD1_R,
    a1: C_ROFF,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LIST,
    a5: C_NONE,
    type_: 81,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AVLD1,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ELEM,
    a5: C_NONE,
    type_: 97,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AVLD1,
    a1: C_ROFF,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ELEM,
    a5: C_NONE,
    type_: 97,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AVLD1,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ELEM,
    a5: C_NONE,
    type_: 97,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVST1,
    a1: C_LIST,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZOREG,
    a5: C_NONE,
    type_: 84,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVST1,
    a1: C_LIST,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 84,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AVST1,
    a1: C_LIST,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ROFF,
    a5: C_NONE,
    type_: 84,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AVST2,
    a1: C_LIST,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZOREG,
    a5: C_NONE,
    type_: 84,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVST2,
    a1: C_LIST,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 84,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AVST2,
    a1: C_LIST,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ROFF,
    a5: C_NONE,
    type_: 84,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AVST3,
    a1: C_LIST,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZOREG,
    a5: C_NONE,
    type_: 84,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVST3,
    a1: C_LIST,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 84,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AVST3,
    a1: C_LIST,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ROFF,
    a5: C_NONE,
    type_: 84,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AVST4,
    a1: C_LIST,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZOREG,
    a5: C_NONE,
    type_: 84,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVST4,
    a1: C_LIST,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 84,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AVST4,
    a1: C_LIST,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ROFF,
    a5: C_NONE,
    type_: 84,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AVST1,
    a1: C_ELEM,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 96,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AVST1,
    a1: C_ELEM,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ROFF,
    a5: C_NONE,
    type_: 96,
    size_: 4,
    param: 0,
    flag: 0,
    scond: C_XPOST,
}, Optab {
    as: AVST1,
    a1: C_ELEM,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LOREG,
    a5: C_NONE,
    type_: 96,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_SPR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 35,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMRS,
    a1: C_SPR,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 35,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_SPR,
    a5: C_NONE,
    type_: 36,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMSR,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_SPR,
    a5: C_NONE,
    type_: 36,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMOVD,
    a1: C_VCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_SPR,
    a5: C_NONE,
    type_: 37,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMSR,
    a1: C_VCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_SPR,
    a5: C_NONE,
    type_: 37,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AMSR,
    a1: C_VCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_SPOP,
    a5: C_NONE,
    type_: 37,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: APRFM,
    a1: C_UOREG32_K,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_SPOP,
    a5: C_NONE,
    type_: 91,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: APRFM,
    a1: C_UOREG32_K,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LCON,
    a5: C_NONE,
    type_: 91,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ARPRFM,
    a1: C_ZOREG,
    a2: C_REG,
    a3: C_NONE,
    a4: C_SPOP,
    a5: C_NONE,
    type_: 110,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ARPRFM,
    a1: C_ZOREG,
    a2: C_REG,
    a3: C_NONE,
    a4: C_LCON,
    a5: C_NONE,
    type_: 110,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ADMB,
    a1: C_VCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 51,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AHINT,
    a1: C_VCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 52,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASYS,
    a1: C_VCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 50,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASYS,
    a1: C_VCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 50,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASYSL,
    a1: C_VCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 50,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ATLBI,
    a1: C_SPOP,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 107,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ATLBI,
    a1: C_SPOP,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ZREG,
    a5: C_NONE,
    type_: 107,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ABTI,
    a1: C_NONE,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 108,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ABTI,
    a1: C_SPOP,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 108,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASB,
    a1: C_NONE,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 10,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AAESD,
    a1: C_VREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_VREG,
    a5: C_NONE,
    type_: 26,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AAESD,
    a1: C_ARNG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 26,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASHA1_C,
    a1: C_VREG,
    a2: C_VREG,
    a3: C_NONE,
    a4: C_VREG,
    a5: C_NONE,
    type_: 49,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASHA1_C,
    a1: C_ARNG,
    a2: C_VREG,
    a3: C_NONE,
    a4: C_VREG,
    a5: C_NONE,
    type_: 49,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: ASHA1_SU0,
    a1: C_ARNG,
    a2: C_ARNG,
    a3: C_NONE,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 63,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVREV32,
    a1: C_ARNG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 83,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVPMULL,
    a1: C_ARNG,
    a2: C_ARNG,
    a3: C_NONE,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 93,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVEOR3,
    a1: C_ARNG,
    a2: C_ARNG,
    a3: C_ARNG,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 103,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: AVXAR,
    a1: C_VCON,
    a2: C_ARNG,
    a3: C_ARNG,
    a4: C_ARNG,
    a5: C_NONE,
    type_: 104,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: obj::AUNDEF,
    a1: C_NONE,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 90,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: obj::APCDATA,
    a1: C_VCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_VCON,
    a5: C_NONE,
    type_: 0,
    size_: 0,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: obj::AFUNCDATA,
    a1: C_VCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_ADDR,
    a5: C_NONE,
    type_: 0,
    size_: 0,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: obj::ANOP,
    a1: C_NONE,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 0,
    size_: 0,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: obj::ANOP,
    a1: C_LCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 0,
    size_: 0,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: obj::ANOP,
    a1: C_ZREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 0,
    size_: 0,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: obj::ANOP,
    a1: C_VREG,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 0,
    size_: 0,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: obj::APCALIGN,
    a1: C_LCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_NONE,
    a5: C_NONE,
    type_: 0,
    size_: 0,
    param: 0,
    flag: 0,
    scond: 0,
}, Optab {
    as: obj::APCALIGNMAX,
    a1: C_LCON,
    a2: C_NONE,
    a3: C_NONE,
    a4: C_LCON,
    a5: C_NONE,
    type_: 0,
    size_: 0,
    param: 0,
    flag: 0,
    scond: 0,
}]

// Valid pstate field values, and value to use in instruction.
// Doesn't include special registers.
let pstatefield: [struct { opd: SpecialOperand, enc: uint32 }] = [struct { opd: SpecialOperand, enc: uint32 } { opd: SPOP_DAIF_SET, enc: (3 << 16) | (4 << 12) | (6 << 5) }, struct { opd: SpecialOperand, enc: uint32 } { opd: SPOP_DAIF_CLR, enc: (3 << 16) | (4 << 12) | (7 << 5) }]

let rprfopfield: {SpecialOperand: uint32} = { SPOP_PLDKEEP: 0, SPOP_PSTKEEP: 1, SPOP_PLDSTRM: 4, SPOP_PSTSTRM: 5 }

let prfopfield: {SpecialOperand: uint32} = {
    SPOP_PLDL1_KEEP: 0,
    SPOP_PLDL1_STRM: 1,
    SPOP_PLDL2_KEEP: 2,
    SPOP_PLDL2_STRM: 3,
    SPOP_PLDL3_KEEP: 4,
    SPOP_PLDL3_STRM: 5,
    SPOP_PLIL1_KEEP: 8,
    SPOP_PLIL1_STRM: 9,
    SPOP_PLIL2_KEEP: 10,
    SPOP_PLIL2_STRM: 11,
    SPOP_PLIL3_KEEP: 12,
    SPOP_PLIL3_STRM: 13,
    SPOP_PSTL1_KEEP: 16,
    SPOP_PSTL1_STRM: 17,
    SPOP_PSTL2_KEEP: 18,
    SPOP_PSTL2_STRM: 19,
    SPOP_PSTL3_KEEP: 20,
    SPOP_PSTL3_STRM: 21,
}

//x:linkname sys_inst_fields cmd/internal/obj/arm64.sysInstFields
// sys_inst_fields helps convert SYS alias instructions to SYS instructions.
// For example, the format of TLBI is: TLBI <tlbi_op>{, <Xt>}.
// It's equivalent to: SYS #<op1>, C8, <Cm>, #<op2>{, <Xt>}.
// The field hasOperand2 indicates whether Xt is required. It helps to check
// some combinations that may be undefined, such as TLBI VMALLE1IS, R0.
let sys_inst_fields: {SpecialOperand: struct { op1: uint8, cn: uint8, cm: uint8, op2: uint8, has_operand2: boolean }} = {
    SPOP_VMALLE1_IS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 3,
        op2: 0,
        has_operand2: false,
    },
    SPOP_VAE1_IS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 3,
        op2: 1,
        has_operand2: true,
    },
    SPOP_ASIDE1_IS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 3,
        op2: 2,
        has_operand2: true,
    },
    SPOP_VAAE1_IS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 3,
        op2: 3,
        has_operand2: true,
    },
    SPOP_VALE1_IS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 3,
        op2: 5,
        has_operand2: true,
    },
    SPOP_VAALE1_IS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 3,
        op2: 7,
        has_operand2: true,
    },
    SPOP_VMALLE1: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 7,
        op2: 0,
        has_operand2: false,
    },
    SPOP_VAE1: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 7,
        op2: 1,
        has_operand2: true,
    },
    SPOP_ASIDE1: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 7,
        op2: 2,
        has_operand2: true,
    },
    SPOP_VAAE1: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 7,
        op2: 3,
        has_operand2: true,
    },
    SPOP_VALE1: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 7,
        op2: 5,
        has_operand2: true,
    },
    SPOP_VAALE1: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 7,
        op2: 7,
        has_operand2: true,
    },
    SPOP_IPAS2_E1_IS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 0,
        op2: 1,
        has_operand2: true,
    },
    SPOP_IPAS2_LE1_IS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 0,
        op2: 5,
        has_operand2: true,
    },
    SPOP_ALLE2_IS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 3,
        op2: 0,
        has_operand2: false,
    },
    SPOP_VAE2_IS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 3,
        op2: 1,
        has_operand2: true,
    },
    SPOP_ALLE1_IS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 3,
        op2: 4,
        has_operand2: false,
    },
    SPOP_VALE2_IS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 3,
        op2: 5,
        has_operand2: true,
    },
    SPOP_VMALLS12_E1_IS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 3,
        op2: 6,
        has_operand2: false,
    },
    SPOP_IPAS2_E1: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 4,
        op2: 1,
        has_operand2: true,
    },
    SPOP_IPAS2_LE1: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 4,
        op2: 5,
        has_operand2: true,
    },
    SPOP_ALLE2: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 7,
        op2: 0,
        has_operand2: false,
    },
    SPOP_VAE2: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 7,
        op2: 1,
        has_operand2: true,
    },
    SPOP_ALLE1: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 7,
        op2: 4,
        has_operand2: false,
    },
    SPOP_VALE2: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 7,
        op2: 5,
        has_operand2: true,
    },
    SPOP_VMALLS12_E1: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 7,
        op2: 6,
        has_operand2: false,
    },
    SPOP_ALLE3_IS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 6,
        cn: 8,
        cm: 3,
        op2: 0,
        has_operand2: false,
    },
    SPOP_VAE3_IS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 6,
        cn: 8,
        cm: 3,
        op2: 1,
        has_operand2: true,
    },
    SPOP_VALE3_IS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 6,
        cn: 8,
        cm: 3,
        op2: 5,
        has_operand2: true,
    },
    SPOP_ALLE3: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 6,
        cn: 8,
        cm: 7,
        op2: 0,
        has_operand2: false,
    },
    SPOP_VAE3: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 6,
        cn: 8,
        cm: 7,
        op2: 1,
        has_operand2: true,
    },
    SPOP_VALE3: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 6,
        cn: 8,
        cm: 7,
        op2: 5,
        has_operand2: true,
    },
    SPOP_VMALLE1_OS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 1,
        op2: 0,
        has_operand2: false,
    },
    SPOP_VAE1_OS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 1,
        op2: 1,
        has_operand2: true,
    },
    SPOP_ASIDE1_OS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 1,
        op2: 2,
        has_operand2: true,
    },
    SPOP_VAAE1_OS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 1,
        op2: 3,
        has_operand2: true,
    },
    SPOP_VALE1_OS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 1,
        op2: 5,
        has_operand2: true,
    },
    SPOP_VAALE1_OS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 1,
        op2: 7,
        has_operand2: true,
    },
    SPOP_RVAE1_IS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 2,
        op2: 1,
        has_operand2: true,
    },
    SPOP_RVAAE1_IS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 2,
        op2: 3,
        has_operand2: true,
    },
    SPOP_RVALE1_IS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 2,
        op2: 5,
        has_operand2: true,
    },
    SPOP_RVAALE1_IS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 2,
        op2: 7,
        has_operand2: true,
    },
    SPOP_RVAE1_OS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 5,
        op2: 1,
        has_operand2: true,
    },
    SPOP_RVAAE1_OS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 5,
        op2: 3,
        has_operand2: true,
    },
    SPOP_RVALE1_OS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 5,
        op2: 5,
        has_operand2: true,
    },
    SPOP_RVAALE1_OS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 5,
        op2: 7,
        has_operand2: true,
    },
    SPOP_RVAE1: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 6,
        op2: 1,
        has_operand2: true,
    },
    SPOP_RVAAE1: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 6,
        op2: 3,
        has_operand2: true,
    },
    SPOP_RVALE1: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 6,
        op2: 5,
        has_operand2: true,
    },
    SPOP_RVAALE1: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 8,
        cm: 6,
        op2: 7,
        has_operand2: true,
    },
    SPOP_RIPAS2_E1_IS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 0,
        op2: 2,
        has_operand2: true,
    },
    SPOP_RIPAS2_LE1_IS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 0,
        op2: 6,
        has_operand2: true,
    },
    SPOP_ALLE2_OS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 1,
        op2: 0,
        has_operand2: false,
    },
    SPOP_VAE2_OS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 1,
        op2: 1,
        has_operand2: true,
    },
    SPOP_ALLE1_OS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 1,
        op2: 4,
        has_operand2: false,
    },
    SPOP_VALE2_OS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 1,
        op2: 5,
        has_operand2: true,
    },
    SPOP_VMALLS12_E1_OS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 1,
        op2: 6,
        has_operand2: false,
    },
    SPOP_RVAE2_IS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 2,
        op2: 1,
        has_operand2: true,
    },
    SPOP_RVALE2_IS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 2,
        op2: 5,
        has_operand2: true,
    },
    SPOP_IPAS2_E1_OS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 4,
        op2: 0,
        has_operand2: true,
    },
    SPOP_RIPAS2_E1: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 4,
        op2: 2,
        has_operand2: true,
    },
    SPOP_RIPAS2_E1_OS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 4,
        op2: 3,
        has_operand2: true,
    },
    SPOP_IPAS2_LE1_OS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 4,
        op2: 4,
        has_operand2: true,
    },
    SPOP_RIPAS2_LE1: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 4,
        op2: 6,
        has_operand2: true,
    },
    SPOP_RIPAS2_LE1_OS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 4,
        op2: 7,
        has_operand2: true,
    },
    SPOP_RVAE2_OS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 5,
        op2: 1,
        has_operand2: true,
    },
    SPOP_RVALE2_OS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 5,
        op2: 5,
        has_operand2: true,
    },
    SPOP_RVAE2: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 6,
        op2: 1,
        has_operand2: true,
    },
    SPOP_RVALE2: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 4,
        cn: 8,
        cm: 6,
        op2: 5,
        has_operand2: true,
    },
    SPOP_ALLE3_OS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 6,
        cn: 8,
        cm: 1,
        op2: 0,
        has_operand2: false,
    },
    SPOP_VAE3_OS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 6,
        cn: 8,
        cm: 1,
        op2: 1,
        has_operand2: true,
    },
    SPOP_VALE3_OS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 6,
        cn: 8,
        cm: 1,
        op2: 5,
        has_operand2: true,
    },
    SPOP_RVAE3_IS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 6,
        cn: 8,
        cm: 2,
        op2: 1,
        has_operand2: true,
    },
    SPOP_RVALE3_IS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 6,
        cn: 8,
        cm: 2,
        op2: 5,
        has_operand2: true,
    },
    SPOP_RVAE3_OS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 6,
        cn: 8,
        cm: 5,
        op2: 1,
        has_operand2: true,
    },
    SPOP_RVALE3_OS: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 6,
        cn: 8,
        cm: 5,
        op2: 5,
        has_operand2: true,
    },
    SPOP_RVAE3: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 6,
        cn: 8,
        cm: 6,
        op2: 1,
        has_operand2: true,
    },
    SPOP_RVALE3: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 6,
        cn: 8,
        cm: 6,
        op2: 5,
        has_operand2: true,
    },
    SPOP_IVAC: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 7,
        cm: 6,
        op2: 1,
        has_operand2: true,
    },
    SPOP_ISW: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 7,
        cm: 6,
        op2: 2,
        has_operand2: true,
    },
    SPOP_CSW: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 7,
        cm: 10,
        op2: 2,
        has_operand2: true,
    },
    SPOP_CISW: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 7,
        cm: 14,
        op2: 2,
        has_operand2: true,
    },
    SPOP_ZVA: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 3,
        cn: 7,
        cm: 4,
        op2: 1,
        has_operand2: true,
    },
    SPOP_CVAC: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 3,
        cn: 7,
        cm: 10,
        op2: 1,
        has_operand2: true,
    },
    SPOP_CVAU: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 3,
        cn: 7,
        cm: 11,
        op2: 1,
        has_operand2: true,
    },
    SPOP_CIVAC: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 3,
        cn: 7,
        cm: 14,
        op2: 1,
        has_operand2: true,
    },
    SPOP_IGVAC: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 7,
        cm: 6,
        op2: 3,
        has_operand2: true,
    },
    SPOP_IGSW: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 7,
        cm: 6,
        op2: 4,
        has_operand2: true,
    },
    SPOP_IGDVAC: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 7,
        cm: 6,
        op2: 5,
        has_operand2: true,
    },
    SPOP_IGDSW: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 7,
        cm: 6,
        op2: 6,
        has_operand2: true,
    },
    SPOP_CGSW: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 7,
        cm: 10,
        op2: 4,
        has_operand2: true,
    },
    SPOP_CGDSW: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 7,
        cm: 10,
        op2: 6,
        has_operand2: true,
    },
    SPOP_CIGSW: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 7,
        cm: 14,
        op2: 4,
        has_operand2: true,
    },
    SPOP_CIGDSW: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 0,
        cn: 7,
        cm: 14,
        op2: 6,
        has_operand2: true,
    },
    SPOP_GVA: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 3,
        cn: 7,
        cm: 4,
        op2: 3,
        has_operand2: true,
    },
    SPOP_GZVA: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 3,
        cn: 7,
        cm: 4,
        op2: 4,
        has_operand2: true,
    },
    SPOP_CGVAC: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 3,
        cn: 7,
        cm: 10,
        op2: 3,
        has_operand2: true,
    },
    SPOP_CGDVAC: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 3,
        cn: 7,
        cm: 10,
        op2: 5,
        has_operand2: true,
    },
    SPOP_CGVAP: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 3,
        cn: 7,
        cm: 12,
        op2: 3,
        has_operand2: true,
    },
    SPOP_CGDVAP: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 3,
        cn: 7,
        cm: 12,
        op2: 5,
        has_operand2: true,
    },
    SPOP_CGVADP: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 3,
        cn: 7,
        cm: 13,
        op2: 3,
        has_operand2: true,
    },
    SPOP_CGDVADP: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 3,
        cn: 7,
        cm: 13,
        op2: 5,
        has_operand2: true,
    },
    SPOP_CIGVAC: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 3,
        cn: 7,
        cm: 14,
        op2: 3,
        has_operand2: true,
    },
    SPOP_CIGDVAC: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 3,
        cn: 7,
        cm: 14,
        op2: 5,
        has_operand2: true,
    },
    SPOP_CVAP: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 3,
        cn: 7,
        cm: 12,
        op2: 1,
        has_operand2: true,
    },
    SPOP_CVADP: struct { op1: byte, cn: byte, cm: byte, op2: byte, has_operand2: boolean } {
        op1: 3,
        cn: 7,
        cm: 13,
        op2: 1,
        has_operand2: true,
    },
}

// Used for padding NOOP instruction
export const OP_NOOP = 0xd503201f

// Optab.size returns the size of the sequence of machine instructions when p is encoded with o.
// Usually it just returns o.size directly, in some cases it checks whether the optimization
// conditions are met, and if so returns the size of the optimized instruction sequence.
// These optimizations need to be synchronized with the asmout function.
function (o: &Optab).size(ctxt: &obj::Link, mutable p: &obj::Prog) -> integer {
    let sz = movesize(p.as)
    if 0 <= sz and sz <= 3 {
        let align = (1 << sz) as int64
        let ok = function(a: &obj::Addr) -> boolean {
            if a.offset % align != 0 {
                return false
            }
            let s = a.sym
            if s.align != 0 {
                return s.align as int64 >= align
            }
            return true
        }
        if (o.a1 == C_ADDR and ok(&p.from)) or (o.a4 == C_ADDR and ok(&p.to)) {
            return 8
        }
    }
    return o.size_ as integer
}

function span7(mutable ctxt: &obj::Link, mutable cursym: &obj::LSym, newprog: obj::ProgAlloc) {
    if ctxt.retpoline {
        ctxt.diag("-spectre=ret not supported on arm64")
        ctxt.retpoline = false
    }
    let mutable p = cursym.func().text
    if p == nil or p.link == nil {
        return
    }
    if oprange[AAND & obj::A_MASK] == nil {
        ctxt.diag("arm64 ops not initialized, call arm64.buildop first")
    }
    let mutable c = Ctxt7 {
        ctxt: ctxt,
        newprog: newprog,
        cursym: cursym,
        autosize: (p.to.offset & 0xffffffff) as int32,
        extrasize: (p.to.offset >> 32) as int32,
    }
    p.to.offset &= 0xffffffff
    let mutable pc = 0 as int64
    p.pc = pc
    {
        p = p.link
        while p != nil {
            p.pc = pc
            c.add_literals_to_pool(p)
            pc += c.asmsize_bytes(p) as int64
            p = p.link
        }
    }
    let mutable changed = true
    while changed {
        changed = false
        pc = 0
        {
            p = c.cursym.func().text.link
            while p != nil {
                p.pc = pc
                changed = changed or c.fix_up_long_branch(p)
                pc += c.asmsize_bytes(p) as int64
                p = p.link
            }
        }
    }
    let mutable buf = CodeBuffer { data: &c.cursym.p }
    {
        let mutable p = c.cursym.func().text.link
        while p != nil {
            c.pc = p.pc
            when p.as is {
                obj::APCALIGN | obj::APCALIGNMAX => {
                    let v = obj::alignment_padding_length(p.pc as int32, p, c.ctxt)
                    {
                        let mutable i = 0
                        while i < v / 4 {
                            buf.emit(OP_NOOP)
                            i += 1
                        }
                    }
                }
                obj::ANOP | obj::AFUNCDATA | obj::APCDATA => {
                    p = p.link
                    continue
                }
                _ => {
                    let out: [uint32; 6] = ([uint32; 6])::zero()
                    let count = c.asmout(p, out[..])
                    buf.emit(out[..<count]...)
                }
            }
            p = p.link
        }
    }
    buf.finish()
    c.cursym.size = c.cursym.p.length() as int64
    obj::mark_unsafe_points(c.ctxt, c.cursym.func().text, c.newprog, c.is_unsafe_point, c.is_restartable)
    for jt in cursym.func().jump_tables {
        for (i, p) in jt.targets {
            jt.sym.write_addr(ctxt, (i as int64) * 8, 8, cursym, p.pc)
        }
    }
}

struct CodeBuffer {
    data: &[byte],
}

// Write a sequence of opcodes into the code buffer.
function (mutable cb: &CodeBuffer).emit(op: [uint32]...) {
    for o in op {
        *cb.data = binary::little_endian.append_uint32(*cb.data, o)
    }
}

// Completes the code buffer for the function by padding the buffer to function alignment
// with zero values.
function (mutable cb: &CodeBuffer).finish() {
    while (*cb.data).length() % FUNC_ALIGN > 0 {
        *cb.data = (*cb.data).appending(0)
    }
}

// Return the size of the assembled Prog, in bytes.
function (mutable c: &Ctxt7).asmsize_bytes(p: &obj::Prog) -> integer {
    when p.as is {
        obj::APCALIGN | obj::APCALIGNMAX => {
            return obj::alignment_padding(p.pc as int32, p, c.ctxt, c.cursym)
        }
        obj::ANOP | obj::AFUNCDATA | obj::APCDATA => {
            return 0
        }
        _ => {
            let mutable o = c.oplook(p)
            return o.size(c.ctxt, p)
        }
    }
}

// Modify the Prog list if the Prog is a branch with a large offset that cannot be
// encoded in the instruction. Return true if a modification was made, false if not.
function (mutable c: &Ctxt7).fix_up_long_branch(mutable p: &obj::Prog) -> boolean {
    let mutable toofar: boolean = false
    let o = c.oplook(p)
    if (o.flag & BRANCH14_BITS != 0 or o.flag & BRANCH19_BITS != 0) and p.to.target() != nil {
        let otxt = p.to.target().pc - p.pc
        if o.flag & BRANCH14_BITS != 0 {
            toofar = otxt <= -(1 << 15) + 10 or otxt >= (1 << 15) - 10
        } else if o.flag & BRANCH19_BITS != 0 {
            toofar = otxt <= -(1 << 20) + 10 or otxt >= (1 << 20) - 10
        }
        if toofar {
            let mutable q = c.newprog()
            q.link = p.link
            p.link = q
            q.as = AB
            q.to.type = obj::TYPE_BRANCH
            q.to.set_target(p.to.target())
            p.to.set_target(q)
            q = c.newprog()
            q.link = p.link
            p.link = q
            q.as = AB
            q.to.type = obj::TYPE_BRANCH
            q.to.set_target(q.link.link)
        }
    }
    return toofar
}

// Adds literal values from the Prog into the literal pool if necessary.
function (mutable c: &Ctxt7).add_literals_to_pool(mutable p: &obj::Prog) {
    let o = c.oplook(p)
    if o.flag & LFROM != 0 {
        c.addpool(p, &p.from)
    }
    if o.flag & LTO != 0 {
        c.addpool(p, &p.to)
    }
    if c.blitrl != nil {
        c.checkpool(p)
    }
}

// Ctxt7.is_unsafe_point returns whether p is an unsafe point.
function (c: &Ctxt7).is_unsafe_point(p: &obj::Prog) -> boolean {
    return p.from.reg == REGTMP or p.to.reg == REGTMP or p.reg == REGTMP or (p.from.type == obj::TYPE_REGREG and p.from.offset == REGTMP) or (p.to.type == obj::TYPE_REGREG and p.to.offset == REGTMP)
}

// Ctxt7.is_restartable returns whether p is a multi-instruction sequence that,
// if preempted, can be restarted.
function (mutable c: &Ctxt7).is_restartable(p: &obj::Prog) -> boolean {
    if c.is_unsafe_point(p) {
        return false
    }
    let mutable o = c.oplook(p)
    return o.size(c.ctxt, p) > 4 and o.flag & NOTUSETMP == 0
}

// when the first reference to the literal pool threatens
// to go out of range of a 1Mb PC-relative offset
// drop the pool now.
function (mutable c: &Ctxt7).checkpool(p: &obj::Prog) {
    if c.pool.size >= 0xffff0 or not ispcdisp((p.pc + 4 + (c.pool.size as int64) - (c.pool.start as int64) + 8) as int32) or p.link == nil {
        c.flushpool(p)
    }
}

function (mutable c: &Ctxt7).flushpool(mutable p: &obj::Prog) {
    if not (p.as == AB or p.as == obj::ARET or p.as == AERET) {
        if c.ctxt.debugvlog {
            fmt::printf("note: flush literal pool at %#x: len=%d ref=%x\n", (p.pc + 4) as uint64, c.pool.size, c.pool.start)
        }
        let mutable q = c.newprog()
        if p.link == nil {
            q.as = obj::AUNDEF
        } else {
            q.as = AB
            q.to.type = obj::TYPE_BRANCH
            q.to.set_target(p.link)
        }
        q.link = c.blitrl
        q.pos = p.pos
        c.blitrl = q
    }
    {
        let mutable q = c.blitrl
        while q != nil {
            q.pos = p.pos
            q = q.link
        }
    }
    c.elitrl.link = p.link
    p.link = c.blitrl
    c.blitrl = nil
    c.elitrl = nil
    c.pool.size = 0
    c.pool.start = 0
}

// MOVD foo(SB), R is actually
// MOVD addr, REGTMP
// MOVD REGTMP, R
// where addr is the address of the DWORD containing the address of foo.
// TODO: hash
function (mutable c: &Ctxt7).addpool(mutable p: &obj::Prog, a: &obj::Addr) {
    let cls = c.aclass(a)
    let lit = c.instoffset
    let mutable t = c.newprog()
    t.as = AWORD
    let mutable sz = 4
    if a.type == obj::TYPE_CONST {
        if lit != lit as int32 as int64 and lit as uint64 != lit as uint32 as uint64 {
            t.as = ADWORD
            sz = 8
        }
    } else if (p.as == AMOVD and a.type != obj::TYPE_MEM) or cls == C_ADDR or cls == C_VCON or lit != lit as int32 as int64 or lit as uint64 != lit as uint32 as uint64 {
        t.as = ADWORD
        sz = 8
    }
    t.to.type = obj::TYPE_CONST
    t.to.offset = lit
    {
        let mutable q = c.blitrl
        while q != nil {
            if q.to == t.to {
                p.pool = q
                return
            }
            q = q.link
        }
    }
    if c.blitrl == nil {
        c.blitrl = t
        c.pool.start = p.pc as uint32
    } else {
        c.elitrl.link = t
    }
    c.elitrl = t
    if t.as == ADWORD {
        c.pool.size = round_up(c.pool.size, 8)
    }
    c.pool.size += sz as uint32
    p.pool = t
}

//x:linkname round_up cmd/internal/obj/arm64.roundUp
// round_up rounds up x to "to".
function round_up(x: uint32, to: uint32) -> uint32 {
    if to == 0 or to & (to - 1) != 0 {
        log::fatalf("rounded up to a value that is not a power of 2: %d\n", to)
    }
    return (x + to - 1) & ~(to - 1)
}

//x:linkname split_imm24u_scaled cmd/internal/obj/arm64.splitImm24uScaled
// split_imm24u_scaled returns hi, lo such that v == hi + lo<<shift.
// Always 0 <= lo <= 0xfff, and hi is either 0 <= hi <= 0xfff, or (hi&0xfff == 0 && 0 <= hi <= 0xfff000).
function split_imm24u_scaled(v: int32, shift: integer) -> (int32, int32, Error) {
    if v < 0 {
        return (0, 0, fmt::errorf("%d is not a 24 bit unsigned immediate", v))
    }
    if v > 0xfff000 + (0xfff << shift) {
        return (0, 0, fmt::errorf("%d is too large for a scaled 24 bit unsigned immediate", v))
    }
    let mutable hi = max(v - (0xfff << shift), v & ((1 << shift) - 1))
    if hi <= 0xfff {
        let lo = (v - hi) >> shift
        if lo <= 0xfff {
            return (hi, lo, nil)
        }
    }
    let mutable lo = (v >> shift) & 0xfff
    hi = v - (lo << shift)
    if hi > 0xfff000 {
        hi = 0xfff000
        lo = (v - hi) >> shift
    }
    if hi & ~0xfff000 == 0 and hi + (lo << shift) == v {
        return (hi, lo, nil)
    }
    return (0, 0, fmt::errorf("%d cannot be split into valid hi/lo", v))
}

function (mutable c: &Ctxt7).regoff(a: &obj::Addr) -> int32 {
    c.instoffset = 0
    c.aclass(a)
    return c.instoffset as int32
}

//x:linkname is_stlx_rop cmd/internal/obj/arm64.isSTLXRop
function is_stlx_rop(op: obj::As) -> boolean {
    when op is {
        ASTLXR | ASTLXRW | ASTLXRB | ASTLXRH | ASTXR | ASTXRW | ASTXRB | ASTXRH => {
            return true
        }
    }
    return false
}

//x:linkname is_stx_pop cmd/internal/obj/arm64.isSTXPop
function is_stx_pop(op: obj::As) -> boolean {
    when op is {
        ASTXP | ASTLXP | ASTXPW | ASTLXPW => {
            return true
        }
    }
    return false
}

//x:linkname is_an_dop cmd/internal/obj/arm64.isANDop
function is_an_dop(op: obj::As) -> boolean {
    when op is {
        AAND | AORR | AEOR | AANDS | ATST | ABIC | AEON | AORN | ABICS => {
            return true
        }
    }
    return false
}

//x:linkname is_and_wop cmd/internal/obj/arm64.isANDWop
function is_and_wop(op: obj::As) -> boolean {
    when op is {
        AANDW | AORRW | AEORW | AANDSW | ATSTW | ABICW | AEONW | AORNW | ABICSW => {
            return true
        }
    }
    return false
}

//x:linkname is_ad_dop cmd/internal/obj/arm64.isADDop
function is_ad_dop(op: obj::As) -> boolean {
    when op is {
        AADD | AADDS | ASUB | ASUBS | ACMN | ACMP => {
            return true
        }
    }
    return false
}

//x:linkname is_add_wop cmd/internal/obj/arm64.isADDWop
function is_add_wop(op: obj::As) -> boolean {
    when op is {
        AADDW | AADDSW | ASUBW | ASUBSW | ACMNW | ACMPW => {
            return true
        }
    }
    return false
}

//x:linkname is_add_sop cmd/internal/obj/arm64.isADDSop
function is_add_sop(op: obj::As) -> boolean {
    when op is {
        AADDS | AADDSW | ASUBS | ASUBSW => {
            return true
        }
    }
    return false
}

//x:linkname is_ne_gop cmd/internal/obj/arm64.isNEGop
function is_ne_gop(op: obj::As) -> boolean {
    when op is {
        ANEG | ANEGW | ANEGS | ANEGSW => {
            return true
        }
    }
    return false
}

//x:linkname is_load_store_pair_op cmd/internal/obj/arm64.isLoadStorePairOp
function is_load_store_pair_op(op: obj::As) -> boolean {
    when op is {
        AFLDPQ | AFSTPQ | ALDP | ASTP | ALDPW | ASTPW => {
            return true
        }
    }
    return false
}

//x:linkname is_mo_vop cmd/internal/obj/arm64.isMOVop
function is_mo_vop(op: obj::As) -> boolean {
    when op is {
        AMOVB | AMOVBU | AMOVH | AMOVHU | AMOVW | AMOVWU | AMOVD | AFMOVS | AFMOVD | AFMOVQ => {
            return true
        }
    }
    return false
}

//x:linkname is_reg_shift_or_ext cmd/internal/obj/arm64.isRegShiftOrExt
function is_reg_shift_or_ext(a: &obj::Addr) -> boolean {
    return (a.index - obj::R_BASE_ARM64) & REG_EXT != 0 or (a.index - obj::R_BASE_ARM64) & REG_LSL != 0
}

// Maximum PC-relative displacement.
// The actual limit is ±2²⁰, but we are conservative
// to avoid needing to recompute the literal pool flush points
// as span-dependent jumps are enlarged.
const MAX_PC_DISP = 512 * 1024

// ispcdisp reports whether v is a valid PC-relative displacement.
function ispcdisp(v: int32) -> boolean {
    return -MAX_PC_DISP < v and v < MAX_PC_DISP and v & 3 == 0
}

function isaddcon(mutable v: int64) -> boolean {
    if v < 0 {
        return false
    }
    if v & 0xFFF == 0 {
        v >>= 12
    }
    return v <= 0xFFF
}

function isaddcon2(v: int64) -> boolean {
    return 0 <= v and v <= 0xFFFFFF
}

// isbitcon reports whether a constant can be encoded into a logical instruction.
// bitcon has a binary form of repetition of a bit sequence of length 2, 4, 8, 16, 32, or 64,
// which itself is a rotate (w.r.t. the length of the unit) of a sequence of ones.
// special cases: 0 and -1 are not bitcon.
// this function needs to run against virtually all the constants, so it needs to be fast.
// for this reason, bitcon testing and bitcon encoding are separate functions.
function isbitcon(mutable x: uint64) -> boolean {
    if x == (1 << 64) - 1 or x == 0 {
        return false
    }
    when {
        x != ((x >> 32) | (x << 32)) => {
        }
        x != ((x >> 16) | (x << 48)) => {
            x = x as int32 as int64 as uint64
        }
        x != ((x >> 8) | (x << 56)) => {
            x = x as int16 as int64 as uint64
        }
        x != ((x >> 4) | (x << 60)) => {
            x = x as int8 as int64 as uint64
        }
        _ => {
            return true
        }
    }
    return sequence_of_ones(x) or sequence_of_ones(~x)
}

//x:linkname sequence_of_ones cmd/internal/obj/arm64.sequenceOfOnes
// sequence_of_ones tests whether a constant is a sequence of ones in binary, with leading and trailing zeros.
function sequence_of_ones(x: uint64) -> boolean {
    let mutable y = x & -x
    y += x
    return (y - 1) & y == 0
}

//x:linkname bitcon_encode cmd/internal/obj/arm64.bitconEncode
// bitcon_encode returns the encoding of a bitcon used in logical instructions
// x is known to be a bitcon
// a bitcon is a sequence of n ones at low bits (i.e. 1<<n-1), right rotated
// by R bits, and repeated with period of 64, 32, 16, 8, 4, or 2.
// it is encoded in logical instructions with 3 bitfields
// N (1 bit) : R (6 bits) : S (6 bits), where
// N=1           -- period=64
// N=0, S=0xxxxx -- period=32
// N=0, S=10xxxx -- period=16
// N=0, S=110xxx -- period=8
// N=0, S=1110xx -- period=4
// N=0, S=11110x -- period=2
// R is the shift amount, low bits of S = n-1
function bitcon_encode(mutable x: uint64, mode: integer) -> uint32 {
    if mode == 32 {
        x &= 0xffffffff
        x = (x << 32) | x
    }
    let mutable period: uint32 = 0
    when {
        x != ((x >> 32) | (x << 32)) => {
            period = 64
        }
        x != ((x >> 16) | (x << 48)) => {
            period = 32
            x = x as int32 as int64 as uint64
        }
        x != ((x >> 8) | (x << 56)) => {
            period = 16
            x = x as int16 as int64 as uint64
        }
        x != ((x >> 4) | (x << 60)) => {
            period = 8
            x = x as int8 as int64 as uint64
        }
        x != ((x >> 2) | (x << 62)) => {
            period = 4
            x = (((x << 60) as int64) >> 60) as uint64
        }
        _ => {
            period = 2
            x = (((x << 62) as int64) >> 62) as uint64
        }
    }
    let mutable neg = false
    if x as int64 < 0 {
        x = ~x
        neg = true
    }
    let y = x & -x
    let mutable s = log2(y)
    let mutable n = log2(x + y) - s
    if neg {
        s = n + s
        n = period - n
    }
    let mutable n_1 = 0 as uint32
    if mode == 64 and period == 64 {
        n_1 = 1
    }
    let r = (period - s) & (period - 1) & ((mode - 1) as uint32)
    let s_1 = (n - 1) | (63 & ~((period << 1) - 1))
    return (n_1 << 22) | (r << 16) | (s_1 << 10)
}

function log2(x: uint64) -> uint32 {
    if x == 0 {
        panic("log2 of 0")
    }
    return (bits::len64(x) - 1) as uint32
}

function autoclass(l: int64) -> integer {
    if l == 0 {
        return C_ZAUTO
    }
    if l < 0 {
        if l >= -256 and l & 15 == 0 {
            return C_NSAUTO_16
        }
        if l >= -256 and l & 7 == 0 {
            return C_NSAUTO_8
        }
        if l >= -256 and l & 3 == 0 {
            return C_NSAUTO_4
        }
        if l >= -256 {
            return C_NSAUTO
        }
        if l >= -512 and l & 15 == 0 {
            return C_NPAUTO_16
        }
        if l >= -512 and l & 7 == 0 {
            return C_NPAUTO
        }
        if l >= -1024 and l & 15 == 0 {
            return C_NQAUTO_16
        }
        if l >= -4095 {
            return C_NAUTO4_K
        }
        return C_LAUTO
    }
    if l <= 255 {
        if l & 15 == 0 {
            return C_PSAUTO_16
        }
        if l & 7 == 0 {
            return C_PSAUTO_8
        }
        if l & 3 == 0 {
            return C_PSAUTO_4
        }
        return C_PSAUTO
    }
    if l <= 504 {
        if l & 15 == 0 {
            return C_PPAUTO_16
        }
        if l & 7 == 0 {
            return C_PPAUTO
        }
    }
    if l <= 1008 {
        if l & 15 == 0 {
            return C_PQAUTO_16
        }
    }
    if l <= 4095 {
        if l & 15 == 0 {
            return C_UAUTO4_K_16
        }
        if l & 7 == 0 {
            return C_UAUTO4_K_8
        }
        if l & 3 == 0 {
            return C_UAUTO4_K_4
        }
        if l & 1 == 0 {
            return C_UAUTO4_K_2
        }
        return C_UAUTO4_K
    }
    if l <= 8190 {
        if l & 15 == 0 {
            return C_UAUTO8_K_16
        }
        if l & 7 == 0 {
            return C_UAUTO8_K_8
        }
        if l & 3 == 0 {
            return C_UAUTO8_K_4
        }
        if l & 1 == 0 {
            return C_UAUTO8_K
        }
    }
    if l <= 16380 {
        if l & 15 == 0 {
            return C_UAUTO16_K_16
        }
        if l & 7 == 0 {
            return C_UAUTO16_K_8
        }
        if l & 3 == 0 {
            return C_UAUTO16_K
        }
    }
    if l <= 32760 {
        if l & 15 == 0 {
            return C_UAUTO32_K_16
        }
        if l & 7 == 0 {
            return C_UAUTO32_K
        }
    }
    if l <= 65520 and l & 15 == 0 {
        return C_UAUTO64_K
    }
    return C_LAUTO
}

function oregclass(l: int64) -> integer {
    return autoclass(l) - C_ZAUTO + C_ZOREG
}

// given an offset v and a class c (see above)
// return the offset value to use in the instruction,
// scaled if necessary
function (mutable c: &Ctxt7).offsetshift(p: &obj::Prog, v: int64, cls: integer) -> int64 {
    let mutable s = 0
    if cls >= C_SEXT1 and cls <= C_SEXT16 {
        s = cls - C_SEXT1
    } else {
        when cls is {
            C_UAUTO4_K | C_UOREG4_K | C_ZOREG => {
                s = 0
            }
            C_UAUTO8_K | C_UOREG8_K => {
                s = 1
            }
            C_UAUTO16_K | C_UOREG16_K => {
                s = 2
            }
            C_UAUTO32_K | C_UOREG32_K => {
                s = 3
            }
            C_UAUTO64_K | C_UOREG64_K => {
                s = 4
            }
            _ => {
                c.ctxt.diag("bad class: %v\n%v", d_rconv(cls), p)
            }
        }
    }
    let vs = v >> (s as uint)
    if vs << (s as uint) != v {
        c.ctxt.diag("odd offset: %d\n%v", v, p)
    }
    return vs
}

// movcon checks if v contains a single 16 bit value that is aligned on
// a 16 bit boundary, suitable for use with a movk/movn instruction. The
// field offset in bits is returned (being a multiple 16), otherwise -1 is
// returned indicating an unsuitable value.
function movcon(v: int64) -> integer {
    {
        let mutable s = 0
        while s < 64 {
            if (v as uint64) & ~((0xFFFF as uint64) << (s as uint)) == 0 {
                return s
            }
            s += 16
        }
    }
    return -1
}

function rclass(r: int16) -> integer {
    when {
        REG_R0 <= r and r <= REG_R30 => {
            return C_REG
        }
        r == REGZERO => {
            return C_ZREG
        }
        REG_F0 <= r and r <= REG_F31 => {
            return C_FREG
        }
        REG_V0 <= r and r <= REG_V31 => {
            return C_VREG
        }
        r == REGSP => {
            return C_RSP
        }
        r >= REG_ARNG and r < REG_ELEM => {
            return C_ARNG
        }
        r >= REG_ELEM and r < REG_ZARNG => {
            return C_ELEM
        }
        r >= REG_UXTB and r < REG_SPECIAL | r >= REG_LSL and r < REG_ARNG => {
            return C_EXTREG
        }
        r >= REG_SPECIAL => {
            return C_SPR
        }
    }
    return C_GOK
}

// conclass classifies a constant.
function conclass(v: int64, mode: integer) -> integer {
    let mutable vbitcon = v as uint64
    if mode == 32 {
        vbitcon = ((v as uint64) << 32) | (v as uint64)
    }
    let mutable vnotcon = ~v
    if mode == 32 {
        vnotcon = vnotcon as uint32 as int64
    }
    if v == 0 {
        return C_ZCON
    }
    if isaddcon(v) {
        if v <= 0xFFF {
            if isbitcon(vbitcon) {
                return C_ABCON0
            }
            return C_ADDCON0
        }
        if isbitcon(vbitcon) {
            return C_ABCON
        }
        if movcon(v) >= 0 {
            return C_AMCON
        }
        if movcon(vnotcon) >= 0 {
            return C_AMCON
        }
        return C_ADDCON
    }
    {
        let t = movcon(v)
        if t >= 0 {
            if isbitcon(vbitcon) {
                return C_MBCON
            }
            return C_MOVCON
        }
    }
    {
        let t = movcon(vnotcon)
        if t >= 0 {
            if isbitcon(vbitcon) {
                return C_MBCON
            }
            return C_MOVCON
        }
    }
    if isbitcon(vbitcon) {
        return C_BITCON
    }
    if isaddcon2(v) {
        return C_ADDCON2
    }
    if v as uint64 == v as uint32 as uint64 or v == v as int32 as int64 {
        return C_LCON
    }
    return C_VCON
}

// Ctxt7.con32class reclassifies the constant used with an instruction that produces
// a 32 bit result. The constant is at most 32 bits but is saved in Offset as
// a int64. con32class treats it as uint32 type and reclassifies it.
function (c: &Ctxt7).con32class(a: &obj::Addr) -> integer {
    return conclass(a.offset as uint32 as int64, 32)
}

// Ctxt7.con64class reclassifies the constant of C_VCON and C_LCON class.
function (c: &Ctxt7).con64class(a: &obj::Addr) -> integer {
    let mutable zero_count = 0
    let mutable neg_count = 0
    {
        let mutable i = 0 as uint
        while i < 4 {
            let immh = ((a.offset >> (i * 16)) & 0xffff) as uint32
            if immh == 0 {
                zero_count += 1
            } else if immh == 0xffff {
                neg_count += 1
            }
            i += 1
        }
    }
    if zero_count >= 3 or neg_count >= 3 {
        return C_MOVCON
    } else if zero_count == 2 or neg_count == 2 {
        return C_MOVCON2
    }
    {
        let mutable i = 0
        while i < 4 {
            let mask = (0xffff as uint64) << (i * 16)
            {
                let mutable period = 2
                while period <= 32 {
                    let x = ((a.offset as uint64) & ~mask) | (bits::rotate_left64(a.offset as uint64, max(period, 16)) & mask)
                    if isbitcon(x) {
                        return C_MOVCON2
                    }
                    period *= 2
                }
            }
            i += 1
        }
    }
    if zero_count == 1 or neg_count == 1 {
        return C_MOVCON3
    } else {
        return C_VCON
    }
}

// Ctxt7.load_store_class reclassifies a load or store operation based on its offset.
function (c: &Ctxt7).load_store_class(p: &obj::Prog, lsc: integer, v: int64) -> integer {
    if p.scond == C_XPRE or p.scond == C_XPOST {
        return lsc
    }
    if cmp(C_NSAUTO, lsc) or cmp(C_NSOREG, lsc) {
        return lsc
    }
    let mutable needs_pool = true
    if v >= -4095 and v <= 4095 {
        needs_pool = false
    }
    when p.as is {
        AMOVB | AMOVBU => {
            if cmp(C_UAUTO4_K, lsc) or cmp(C_UOREG4_K, lsc) {
                return lsc
            }
            if v >= 0 and v <= 0xffffff {
                needs_pool = false
            }
        }
        AMOVH | AMOVHU => {
            if cmp(C_UAUTO8_K, lsc) or cmp(C_UOREG8_K, lsc) {
                return lsc
            }
            if v >= 0 and v <= 0xfff000 + (0xfff << 1) and (v & 1 == 0 or v <= 0xfff + (0xfff << 1)) {
                needs_pool = false
            }
        }
        AMOVW | AMOVWU | AFMOVS => {
            if cmp(C_UAUTO16_K, lsc) or cmp(C_UOREG16_K, lsc) {
                return lsc
            }
            if v >= 0 and v <= 0xfff000 + (0xfff << 2) and (v & 3 == 0 or v <= 0xfff + (0xfff << 2)) {
                needs_pool = false
            }
        }
        AMOVD | AFMOVD => {
            if cmp(C_UAUTO32_K, lsc) or cmp(C_UOREG32_K, lsc) {
                return lsc
            }
            if v >= 0 and v <= 0xfff000 + (0xfff << 3) and (v & 7 == 0 or v <= 0xfff + (0xfff << 3)) {
                needs_pool = false
            }
        }
        AFMOVQ => {
            if cmp(C_UAUTO64_K, lsc) or cmp(C_UOREG64_K, lsc) {
                return lsc
            }
            if v >= 0 and v <= 0xfff000 + (0xfff << 4) and (v & 15 == 0 or v <= 0xfff + (0xfff << 4)) {
                needs_pool = false
            }
        }
    }
    if needs_pool and cmp(C_LAUTO, lsc) {
        return C_LAUTOPOOL
    }
    if needs_pool and cmp(C_LOREG, lsc) {
        return C_LOREGPOOL
    }
    return lsc
}

// Ctxt7.load_store_pair_class reclassifies a load or store pair operation based on its offset.
function (c: &Ctxt7).load_store_pair_class(p: &obj::Prog, lsc: integer, v: int64) -> integer {
    if p.scond == C_XPRE or p.scond == C_XPOST {
        return lsc
    }
    if cmp(C_NAUTO4_K, lsc) or cmp(C_NOREG4_K, lsc) {
        return lsc
    }
    if cmp(C_UAUTO4_K, lsc) or cmp(C_UOREG4_K, lsc) {
        return lsc
    }
    let mutable needs_pool = true
    if v >= 0 and v <= 0xffffff {
        needs_pool = false
    }
    if needs_pool and cmp(C_LAUTO, lsc) {
        return C_LAUTOPOOL
    }
    if needs_pool and cmp(C_LOREG, lsc) {
        return C_LOREGPOOL
    }
    return lsc
}

function (mutable c: &Ctxt7).aclass(mutable a: &obj::Addr) -> integer {
    when a.type is {
        obj::TYPE_NONE => {
            return C_NONE
        }
        obj::TYPE_REG => {
            return rclass(a.reg)
        }
        obj::TYPE_REGREG => {
            return C_PAIR
        }
        obj::TYPE_SHIFT => {
            return C_SHIFT
        }
        obj::TYPE_REGLIST => {
            return C_LIST
        }
        obj::TYPE_MEM => {
            if REG_F0 as int16 <= a.reg and a.reg <= REG_V31 as int16 {
                break
            }
            when a.name is {
                obj::NAME_EXTERN | obj::NAME_STATIC => {
                    if a.sym == nil {
                        break
                    }
                    c.instoffset = a.offset
                    if a.sym != nil {
                        if a.sym.type == objabi::STLSBSS {
                            if c.ctxt.flag_shared {
                                return C_TLS_IE
                            } else {
                                return C_TLS_LE
                            }
                        }
                        return C_ADDR
                    }
                    return C_LEXT
                }
                obj::NAME_GOTREF => {
                    return C_GOTADDR
                }
                obj::NAME_AUTO => {
                    if a.reg == REGSP {
                        a.reg = obj::REG_NONE
                    }
                    c.instoffset = (c.autosize as int64) + a.offset - (c.extrasize as int64)
                    return autoclass(c.instoffset)
                }
                obj::NAME_PARAM => {
                    if a.reg == REGSP {
                        a.reg = obj::REG_NONE
                    }
                    c.instoffset = (c.autosize as int64) + a.offset + 8
                    return autoclass(c.instoffset)
                }
                obj::NAME_NONE => {
                    if a.index != 0 {
                        if a.offset != 0 {
                            if is_reg_shift_or_ext(a) {
                                return C_ROFF
                            }
                            return C_GOK
                        }
                        return C_ROFF
                    }
                    c.instoffset = a.offset
                    return oregclass(c.instoffset)
                }
            }
            return C_GOK
        }
        obj::TYPE_FCONST => {
            return C_FCON
        }
        obj::TYPE_TEXTSIZE => {
            return C_TEXTSIZE
        }
        obj::TYPE_CONST | obj::TYPE_ADDR => {
            when a.name is {
                obj::NAME_NONE => {
                    c.instoffset = a.offset
                    if a.reg != 0 and a.reg != REGZERO {
                        break
                    }
                    return conclass(c.instoffset, 64)
                }
                obj::NAME_EXTERN | obj::NAME_STATIC => {
                    if a.sym == nil {
                        return C_GOK
                    }
                    if a.sym.type == objabi::STLSBSS {
                        c.ctxt.diag("taking address of TLS variable is not supported")
                    }
                    c.instoffset = a.offset
                    return C_VCONADDR
                }
                obj::NAME_AUTO => {
                    if a.reg == REGSP {
                        a.reg = obj::REG_NONE
                    }
                    c.instoffset = (c.autosize as int64) + a.offset - (c.extrasize as int64)
                }
                obj::NAME_PARAM => {
                    if a.reg == REGSP {
                        a.reg = obj::REG_NONE
                    }
                    c.instoffset = (c.autosize as int64) + a.offset + 8
                }
                _ => {
                    return C_GOK
                }
            }
            let cf = c.instoffset
            if isaddcon(cf) or isaddcon(-cf) {
                return C_AACON
            }
            if isaddcon2(cf) {
                return C_AACON2
            }
            return C_LACON
        }
        obj::TYPE_BRANCH => {
            return C_SBRA
        }
        obj::TYPE_SPECIAL => {
            let opd = a.offset as SpecialOperand
            if SPOP_EQ <= opd and opd <= SPOP_NV {
                return C_COND
            }
            return C_SPOP
        }
    }
    return C_GOK
}

//x:linkname sve_optab cmd/internal/obj/arm64.sveOptab
// SVE instructions, type 127 is reserved for SVE instructions.
// All SVE instructions are sized 4 bytes.
let mutable sve_optab = Optab {
    as: 0,
    a1: C_GOK,
    a2: C_GOK,
    a3: C_GOK,
    a4: C_GOK,
    a5: C_GOK,
    type_: 127,
    size_: 4,
    param: 0,
    flag: 0,
    scond: 0,
}

//x:linkname is_sve cmd/internal/obj/arm64.isSVE
function is_sve(as: obj::As) -> boolean {
    return as > ASVESTART
}

function (mutable c: &Ctxt7).oplook(mutable p: &obj::Prog) -> &Optab {
    if buildcfg::experiment.flags.simd and is_sve(p.as) {
        return &sve_optab
    }
    let mutable a1 = p.optab as integer
    if a1 != 0 {
        return &optab[a1 - 1]
    }
    a1 = p.from.class as integer
    if a1 == 0 {
        a1 = c.aclass(&p.from)
        if (p.as == AADDS or p.as == AADDSW or p.as == ASUBS or p.as == ASUBSW) and a1 == C_ADDCON2 {
            a1 = C_LCON
        }
        if p.from.type == obj::TYPE_CONST and p.from.name == obj::NAME_NONE {
            if p.as == AMOVW or is_add_wop(p.as) or is_and_wop(p.as) {
                a1 = c.con32class(&p.from)
                if (p.as == AADDSW or p.as == ASUBSW) and a1 == C_ADDCON2 {
                    a1 = C_LCON
                }
            }
            if (p.as == AMOVD or is_an_dop(p.as) or is_ad_dop(p.as)) and (a1 == C_LCON or a1 == C_VCON) {
                a1 = c.con64class(&p.from)
            }
        }
        if p.from.type == obj::TYPE_MEM {
            if is_mo_vop(p.as) and (cmp(C_LAUTO, a1) or cmp(C_LOREG, a1)) {
                a1 = c.load_store_class(p, a1, c.instoffset)
            }
            if is_load_store_pair_op(p.as) and (cmp(C_LAUTO, a1) or cmp(C_LOREG, a1)) {
                a1 = c.load_store_pair_class(p, a1, c.instoffset)
            }
        }
        p.from.class = a1 as int8
    }
    let mutable a2 = C_NONE
    if p.reg != 0 {
        a2 = rclass(p.reg)
    }
    let mutable a3 = C_NONE
    if p.get_from3() != nil {
        a3 = p.get_from3().class as integer
        if a3 == 0 {
            a3 = c.aclass(p.get_from3())
            p.get_from3().class = a3 as int8
        }
    }
    let mutable a4 = p.to.class as integer
    if a4 == 0 {
        a4 = c.aclass(&p.to)
        if p.to.type == obj::TYPE_MEM {
            if is_mo_vop(p.as) and (cmp(C_LAUTO, a4) or cmp(C_LOREG, a4)) {
                a4 = c.load_store_class(p, a4, c.instoffset)
            }
            if is_load_store_pair_op(p.as) and (cmp(C_LAUTO, a4) or cmp(C_LOREG, a4)) {
                a4 = c.load_store_pair_class(p, a4, c.instoffset)
            }
        }
        p.to.class = a4 as int8
    }
    let mutable a5 = C_NONE
    if p.reg_to2 != 0 {
        a5 = rclass(p.reg_to2)
    } else if p.get_to2() != nil {
        a5 = p.get_to2().class as integer
        if a5 == 0 {
            a5 = c.aclass(p.get_to2())
            p.get_to2().class = a5 as int8
        }
    }
    if false {
        fmt::printf("oplook %v %d %d %d %d %d\n", p.as, a1, a2, a3, a4, a5)
        fmt::printf("\t\t%d %d\n", p.from.type, p.to.type)
    }
    let mutable ops = oprange[p.as & obj::A_MASK]
    let c1 = &xcmp[a1]
    let c2 = &xcmp[a2]
    let c3 = &xcmp[a3]
    let c4 = &xcmp[a4]
    let c5 = &xcmp[a5]
    for i in 0..<ops.length() {
        let op = &ops[i]
        if c1[op.a1] and c2[op.a2] and c3[op.a3] and c4[op.a4] and c5[op.a5] and p.scond == op.scond {
            p.optab = (optab.capacity() - ops.capacity() + i + 1) as uint16
            return op
        }
    }
    c.ctxt.diag("illegal combination: %v %v %v %v %v %v, %d %d", p, d_rconv(a1), d_rconv(a2), d_rconv(a3), d_rconv(a4), d_rconv(a5), p.from.type, p.to.type)
    return &Optab {
        as: obj::AUNDEF,
        a1: C_NONE,
        a2: C_NONE,
        a3: C_NONE,
        a4: C_NONE,
        a5: C_NONE,
        type_: 90,
        size_: 4,
        param: 0,
        flag: 0,
        scond: 0,
    }
}

function cmp(a: integer, b: integer) -> boolean {
    if a == b {
        return true
    }
    when a is {
        C_RSP => {
            if b == C_REG {
                return true
            }
        }
        C_ZREG => {
            if b == C_REG {
                return true
            }
        }
        C_ADDCON0 => {
            if b == C_ZCON or b == C_ABCON0 {
                return true
            }
        }
        C_ADDCON => {
            if b == C_ZCON or b == C_ABCON0 or b == C_ADDCON0 or b == C_ABCON or b == C_AMCON {
                return true
            }
        }
        C_MBCON => {
            if b == C_ABCON0 {
                return true
            }
        }
        C_BITCON => {
            if b == C_ABCON0 or b == C_ABCON or b == C_MBCON {
                return true
            }
        }
        C_MOVCON => {
            if b == C_MBCON or b == C_ZCON or b == C_ADDCON0 or b == C_ABCON0 or b == C_AMCON {
                return true
            }
        }
        C_ADDCON2 => {
            if b == C_ZCON or b == C_ADDCON or b == C_ADDCON0 {
                return true
            }
        }
        C_LCON => {
            if b == C_ZCON or b == C_BITCON or b == C_ADDCON or b == C_ADDCON0 or b == C_ABCON or b == C_ABCON0 or b == C_MBCON or b == C_MOVCON or b == C_ADDCON2 or b == C_AMCON {
                return true
            }
        }
        C_MOVCON2 => {
            return cmp(C_LCON, b)
        }
        C_VCON => {
            return cmp(C_LCON, b)
        }
        C_LACON => {
            if b == C_AACON or b == C_AACON2 {
                return true
            }
        }
        C_SEXT2 => {
            if b == C_SEXT1 {
                return true
            }
        }
        C_SEXT4 => {
            if b == C_SEXT1 or b == C_SEXT2 {
                return true
            }
        }
        C_SEXT8 => {
            if b >= C_SEXT1 and b <= C_SEXT4 {
                return true
            }
        }
        C_SEXT16 => {
            if b >= C_SEXT1 and b <= C_SEXT8 {
                return true
            }
        }
        C_LEXT => {
            if b >= C_SEXT1 and b <= C_SEXT16 {
                return true
            }
        }
        C_NSAUTO_8 => {
            if b == C_NSAUTO_16 {
                return true
            }
        }
        C_NSAUTO_4 => {
            if b == C_NSAUTO_16 or b == C_NSAUTO_8 {
                return true
            }
        }
        C_NSAUTO => {
            when b is {
                C_NSAUTO_4 | C_NSAUTO_8 | C_NSAUTO_16 => {
                    return true
                }
            }
        }
        C_NPAUTO_16 => {
            when b is {
                C_NSAUTO_16 => {
                    return true
                }
            }
        }
        C_NPAUTO => {
            when b is {
                C_NSAUTO_16 | C_NSAUTO_8 | C_NPAUTO_16 => {
                    return true
                }
            }
        }
        C_NQAUTO_16 => {
            when b is {
                C_NSAUTO_16 | C_NPAUTO_16 => {
                    return true
                }
            }
        }
        C_NAUTO4_K => {
            when b is {
                C_NSAUTO_16 | C_NSAUTO_8 | C_NSAUTO_4 | C_NSAUTO | C_NPAUTO_16 | C_NPAUTO | C_NQAUTO_16 => {
                    return true
                }
            }
        }
        C_PSAUTO_16 => {
            if b == C_ZAUTO {
                return true
            }
        }
        C_PSAUTO_8 => {
            if b == C_ZAUTO or b == C_PSAUTO_16 {
                return true
            }
        }
        C_PSAUTO_4 => {
            when b is {
                C_ZAUTO | C_PSAUTO_16 | C_PSAUTO_8 => {
                    return true
                }
            }
        }
        C_PSAUTO => {
            when b is {
                C_ZAUTO | C_PSAUTO_16 | C_PSAUTO_8 | C_PSAUTO_4 => {
                    return true
                }
            }
        }
        C_PPAUTO_16 => {
            when b is {
                C_ZAUTO | C_PSAUTO_16 => {
                    return true
                }
            }
        }
        C_PPAUTO => {
            when b is {
                C_ZAUTO | C_PSAUTO_16 | C_PSAUTO_8 | C_PPAUTO_16 => {
                    return true
                }
            }
        }
        C_PQAUTO_16 => {
            when b is {
                C_ZAUTO | C_PSAUTO_16 | C_PPAUTO_16 => {
                    return true
                }
            }
        }
        C_UAUTO4_K => {
            when b is {
                C_ZAUTO | C_PSAUTO | C_PSAUTO_4 | C_PSAUTO_8 | C_PSAUTO_16 | C_PPAUTO | C_PPAUTO_16 | C_PQAUTO_16 | C_UAUTO4_K_2 | C_UAUTO4_K_4 | C_UAUTO4_K_8 | C_UAUTO4_K_16 => {
                    return true
                }
            }
        }
        C_UAUTO8_K => {
            when b is {
                C_ZAUTO | C_PSAUTO | C_PSAUTO_4 | C_PSAUTO_8 | C_PSAUTO_16 | C_PPAUTO | C_PPAUTO_16 | C_PQAUTO_16 | C_UAUTO4_K_2 | C_UAUTO4_K_4 | C_UAUTO4_K_8 | C_UAUTO4_K_16 | C_UAUTO8_K_4 | C_UAUTO8_K_8 | C_UAUTO8_K_16 => {
                    return true
                }
            }
        }
        C_UAUTO16_K => {
            when b is {
                C_ZAUTO | C_PSAUTO | C_PSAUTO_4 | C_PSAUTO_8 | C_PSAUTO_16 | C_PPAUTO | C_PPAUTO_16 | C_PQAUTO_16 | C_UAUTO4_K_4 | C_UAUTO4_K_8 | C_UAUTO4_K_16 | C_UAUTO8_K_4 | C_UAUTO8_K_8 | C_UAUTO8_K_16 | C_UAUTO16_K_8 | C_UAUTO16_K_16 => {
                    return true
                }
            }
        }
        C_UAUTO32_K => {
            when b is {
                C_ZAUTO | C_PSAUTO | C_PSAUTO_4 | C_PSAUTO_8 | C_PSAUTO_16 | C_PPAUTO | C_PPAUTO_16 | C_PQAUTO_16 | C_UAUTO4_K_8 | C_UAUTO4_K_16 | C_UAUTO8_K_8 | C_UAUTO8_K_16 | C_UAUTO16_K_8 | C_UAUTO16_K_16 | C_UAUTO32_K_16 => {
                    return true
                }
            }
        }
        C_UAUTO64_K => {
            when b is {
                C_ZAUTO | C_PSAUTO | C_PSAUTO_4 | C_PSAUTO_8 | C_PSAUTO_16 | C_PPAUTO_16 | C_PQAUTO_16 | C_UAUTO4_K_16 | C_UAUTO8_K_16 | C_UAUTO16_K_16 | C_UAUTO32_K_16 => {
                    return true
                }
            }
        }
        C_LAUTO => {
            when b is {
                C_ZAUTO | C_NSAUTO | C_NSAUTO_4 | C_NSAUTO_8 | C_NSAUTO_16 | C_NPAUTO_16 | C_NPAUTO | C_NQAUTO_16 | C_NAUTO4_K | C_PSAUTO | C_PSAUTO_4 | C_PSAUTO_8 | C_PSAUTO_16 | C_PPAUTO | C_PPAUTO_16 | C_PQAUTO_16 | C_UAUTO4_K | C_UAUTO4_K_2 | C_UAUTO4_K_4 | C_UAUTO4_K_8 | C_UAUTO4_K_16 | C_UAUTO8_K | C_UAUTO8_K_4 | C_UAUTO8_K_8 | C_UAUTO8_K_16 | C_UAUTO16_K | C_UAUTO16_K_8 | C_UAUTO16_K_16 | C_UAUTO32_K | C_UAUTO32_K_16 | C_UAUTO64_K => {
                    return true
                }
            }
        }
        C_NSOREG_8 => {
            if b == C_NSOREG_16 {
                return true
            }
        }
        C_NSOREG_4 => {
            if b == C_NSOREG_8 or b == C_NSOREG_16 {
                return true
            }
        }
        C_NSOREG => {
            when b is {
                C_NSOREG_4 | C_NSOREG_8 | C_NSOREG_16 => {
                    return true
                }
            }
        }
        C_NPOREG_16 => {
            when b is {
                C_NSOREG_16 => {
                    return true
                }
            }
        }
        C_NPOREG => {
            when b is {
                C_NSOREG_16 | C_NSOREG_8 | C_NPOREG_16 => {
                    return true
                }
            }
        }
        C_NQOREG_16 => {
            when b is {
                C_NSOREG_16 | C_NPOREG_16 => {
                    return true
                }
            }
        }
        C_NOREG4_K => {
            when b is {
                C_NSOREG_16 | C_NSOREG_8 | C_NSOREG_4 | C_NSOREG | C_NPOREG_16 | C_NPOREG | C_NQOREG_16 => {
                    return true
                }
            }
        }
        C_PSOREG_16 => {
            if b == C_ZOREG {
                return true
            }
        }
        C_PSOREG_8 => {
            if b == C_ZOREG or b == C_PSOREG_16 {
                return true
            }
        }
        C_PSOREG_4 => {
            when b is {
                C_ZOREG | C_PSOREG_16 | C_PSOREG_8 => {
                    return true
                }
            }
        }
        C_PSOREG => {
            when b is {
                C_ZOREG | C_PSOREG_16 | C_PSOREG_8 | C_PSOREG_4 => {
                    return true
                }
            }
        }
        C_PPOREG_16 => {
            when b is {
                C_ZOREG | C_PSOREG_16 => {
                    return true
                }
            }
        }
        C_PPOREG => {
            when b is {
                C_ZOREG | C_PSOREG_16 | C_PSOREG_8 | C_PPOREG_16 => {
                    return true
                }
            }
        }
        C_PQOREG_16 => {
            when b is {
                C_ZOREG | C_PSOREG_16 | C_PPOREG_16 => {
                    return true
                }
            }
        }
        C_UOREG4_K => {
            when b is {
                C_ZOREG | C_PSOREG | C_PSOREG_4 | C_PSOREG_8 | C_PSOREG_16 | C_PPOREG | C_PPOREG_16 | C_PQOREG_16 | C_UOREG4_K_2 | C_UOREG4_K_4 | C_UOREG4_K_8 | C_UOREG4_K_16 => {
                    return true
                }
            }
        }
        C_UOREG8_K => {
            when b is {
                C_ZOREG | C_PSOREG | C_PSOREG_4 | C_PSOREG_8 | C_PSOREG_16 | C_PPOREG | C_PPOREG_16 | C_PQOREG_16 | C_UOREG4_K_2 | C_UOREG4_K_4 | C_UOREG4_K_8 | C_UOREG4_K_16 | C_UOREG8_K_4 | C_UOREG8_K_8 | C_UOREG8_K_16 => {
                    return true
                }
            }
        }
        C_UOREG16_K => {
            when b is {
                C_ZOREG | C_PSOREG | C_PSOREG_4 | C_PSOREG_8 | C_PSOREG_16 | C_PPOREG | C_PPOREG_16 | C_PQOREG_16 | C_UOREG4_K_4 | C_UOREG4_K_8 | C_UOREG4_K_16 | C_UOREG8_K_4 | C_UOREG8_K_8 | C_UOREG8_K_16 | C_UOREG16_K_8 | C_UOREG16_K_16 => {
                    return true
                }
            }
        }
        C_UOREG32_K => {
            when b is {
                C_ZOREG | C_PSOREG | C_PSOREG_4 | C_PSOREG_8 | C_PSOREG_16 | C_PPOREG | C_PPOREG_16 | C_PQOREG_16 | C_UOREG4_K_8 | C_UOREG4_K_16 | C_UOREG8_K_8 | C_UOREG8_K_16 | C_UOREG16_K_8 | C_UOREG16_K_16 | C_UOREG32_K_16 => {
                    return true
                }
            }
        }
        C_UOREG64_K => {
            when b is {
                C_ZOREG | C_PSOREG | C_PSOREG_4 | C_PSOREG_8 | C_PSOREG_16 | C_PPOREG_16 | C_PQOREG_16 | C_UOREG4_K_16 | C_UOREG8_K_16 | C_UOREG16_K_16 | C_UOREG32_K_16 => {
                    return true
                }
            }
        }
        C_LOREG => {
            when b is {
                C_ZOREG | C_NSOREG | C_NSOREG_4 | C_NSOREG_8 | C_NSOREG_16 | C_NPOREG | C_NPOREG_16 | C_NQOREG_16 | C_NOREG4_K | C_PSOREG | C_PSOREG_4 | C_PSOREG_8 | C_PSOREG_16 | C_PPOREG | C_PPOREG_16 | C_PQOREG_16 | C_UOREG4_K | C_UOREG4_K_2 | C_UOREG4_K_4 | C_UOREG4_K_8 | C_UOREG4_K_16 | C_UOREG8_K | C_UOREG8_K_4 | C_UOREG8_K_8 | C_UOREG8_K_16 | C_UOREG16_K | C_UOREG16_K_8 | C_UOREG16_K_16 | C_UOREG32_K | C_UOREG32_K_16 | C_UOREG64_K => {
                    return true
                }
            }
        }
        C_LBRA => {
            if b == C_SBRA {
                return true
            }
        }
    }
    return false
}

function ocmp(p1: Optab, p2: Optab) -> integer {
    if p1.as != p2.as {
        return (p1.as as integer) - (p2.as as integer)
    }
    if p1.a1 != p2.a1 {
        return (p1.a1 as integer) - (p2.a1 as integer)
    }
    if p1.a2 != p2.a2 {
        return (p1.a2 as integer) - (p2.a2 as integer)
    }
    if p1.a3 != p2.a3 {
        return (p1.a3 as integer) - (p2.a3 as integer)
    }
    if p1.a4 != p2.a4 {
        return (p1.a4 as integer) - (p2.a4 as integer)
    }
    if p1.scond != p2.scond {
        return (p1.scond as integer) - (p2.scond as integer)
    }
    return 0
}

function oprangeset(a: obj::As, t: [Optab]) {
    oprange[a & obj::A_MASK] = t
}

function buildop(mutable ctxt: &obj::Link) {
    if oprange[AAND & obj::A_MASK] != nil {
        return
    }
    {
        let mutable i = 0
        while i < C_GOK {
            {
                let mutable j = 0
                while j < C_GOK {
                    if cmp(j, i) {
                        xcmp[i][j] = true
                    }
                    j += 1
                }
            }
            i += 1
        }
    }
    slices::sort_func(optab, ocmp)
    {
        let mutable i = 0
        while i < optab.length() {
            let as = optab[i].as
            let start = i
            while i < optab.length() - 1 {
                if optab[i + 1].as != as {
                    break
                }
                i += 1
            }
            let t = optab[start..<i + 1]
            oprangeset(as, t)
            when as is {
                AADD => {
                    oprangeset(AADDS, t)
                    oprangeset(ASUB, t)
                    oprangeset(ASUBS, t)
                    oprangeset(AADDW, t)
                    oprangeset(AADDSW, t)
                    oprangeset(ASUBW, t)
                    oprangeset(ASUBSW, t)
                }
                AAND => {
                    oprangeset(AANDW, t)
                    oprangeset(AEOR, t)
                    oprangeset(AEORW, t)
                    oprangeset(AORR, t)
                    oprangeset(AORRW, t)
                    oprangeset(ABIC, t)
                    oprangeset(ABICW, t)
                    oprangeset(AEON, t)
                    oprangeset(AEONW, t)
                    oprangeset(AORN, t)
                    oprangeset(AORNW, t)
                }
                AANDS => {
                    oprangeset(AANDSW, t)
                    oprangeset(ABICS, t)
                    oprangeset(ABICSW, t)
                }
                ANEG => {
                    oprangeset(ANEGS, t)
                    oprangeset(ANEGSW, t)
                    oprangeset(ANEGW, t)
                }
                AADC => {
                    oprangeset(AADCW, t)
                    oprangeset(AADCS, t)
                    oprangeset(AADCSW, t)
                    oprangeset(ASBC, t)
                    oprangeset(ASBCW, t)
                    oprangeset(ASBCS, t)
                    oprangeset(ASBCSW, t)
                }
                ANGC => {
                    oprangeset(ANGCW, t)
                    oprangeset(ANGCS, t)
                    oprangeset(ANGCSW, t)
                }
                ACMP => {
                    oprangeset(ACMPW, t)
                    oprangeset(ACMN, t)
                    oprangeset(ACMNW, t)
                }
                ATST => {
                    oprangeset(ATSTW, t)
                }
                AMVN => {
                    oprangeset(AMVNW, t)
                }
                AMOVK => {
                    oprangeset(AMOVKW, t)
                    oprangeset(AMOVN, t)
                    oprangeset(AMOVNW, t)
                    oprangeset(AMOVZ, t)
                    oprangeset(AMOVZW, t)
                }
                ASWPD => {
                    for i in atomic_ldadd.keys() {
                        oprangeset(i, t)
                    }
                    for i in atomic_swp.keys() {
                        if i == ASWPD {
                            continue
                        }
                        oprangeset(i, t)
                    }
                }
                ACASPD => {
                    oprangeset(ACASPW, t)
                }
                ABEQ => {
                    oprangeset(ABNE, t)
                    oprangeset(ABCS, t)
                    oprangeset(ABHS, t)
                    oprangeset(ABCC, t)
                    oprangeset(ABLO, t)
                    oprangeset(ABMI, t)
                    oprangeset(ABPL, t)
                    oprangeset(ABVS, t)
                    oprangeset(ABVC, t)
                    oprangeset(ABHI, t)
                    oprangeset(ABLS, t)
                    oprangeset(ABGE, t)
                    oprangeset(ABLT, t)
                    oprangeset(ABGT, t)
                    oprangeset(ABLE, t)
                }
                ALSL => {
                    oprangeset(ALSLW, t)
                    oprangeset(ALSR, t)
                    oprangeset(ALSRW, t)
                    oprangeset(AASR, t)
                    oprangeset(AASRW, t)
                    oprangeset(AROR, t)
                    oprangeset(ARORW, t)
                }
                ACLS => {
                    oprangeset(ACLSW, t)
                    oprangeset(ACLZ, t)
                    oprangeset(ACLZW, t)
                    oprangeset(ARBIT, t)
                    oprangeset(ARBITW, t)
                    oprangeset(AREV, t)
                    oprangeset(AREVW, t)
                    oprangeset(AREV16, t)
                    oprangeset(AREV16_W, t)
                    oprangeset(AREV32, t)
                }
                ASDIV => {
                    oprangeset(ASDIVW, t)
                    oprangeset(AUDIV, t)
                    oprangeset(AUDIVW, t)
                    oprangeset(ACRC32_B, t)
                    oprangeset(ACRC32_CB, t)
                    oprangeset(ACRC32_CH, t)
                    oprangeset(ACRC32_CW, t)
                    oprangeset(ACRC32_CX, t)
                    oprangeset(ACRC32_H, t)
                    oprangeset(ACRC32_W, t)
                    oprangeset(ACRC32_X, t)
                }
                AMADD => {
                    oprangeset(AMADDW, t)
                    oprangeset(AMSUB, t)
                    oprangeset(AMSUBW, t)
                    oprangeset(ASMADDL, t)
                    oprangeset(ASMSUBL, t)
                    oprangeset(AUMADDL, t)
                    oprangeset(AUMSUBL, t)
                }
                AREM => {
                    oprangeset(AREMW, t)
                    oprangeset(AUREM, t)
                    oprangeset(AUREMW, t)
                }
                AMUL => {
                    oprangeset(AMULW, t)
                    oprangeset(AMNEG, t)
                    oprangeset(AMNEGW, t)
                    oprangeset(ASMNEGL, t)
                    oprangeset(ASMULL, t)
                    oprangeset(ASMULH, t)
                    oprangeset(AUMNEGL, t)
                    oprangeset(AUMULH, t)
                    oprangeset(AUMULL, t)
                }
                AMOVB => {
                    oprangeset(AMOVBU, t)
                }
                AMOVH => {
                    oprangeset(AMOVHU, t)
                }
                AMOVW => {
                    oprangeset(AMOVWU, t)
                }
                ABFM => {
                    oprangeset(ABFMW, t)
                    oprangeset(ASBFM, t)
                    oprangeset(ASBFMW, t)
                    oprangeset(AUBFM, t)
                    oprangeset(AUBFMW, t)
                }
                ABFI => {
                    oprangeset(ABFIW, t)
                    oprangeset(ABFXIL, t)
                    oprangeset(ABFXILW, t)
                    oprangeset(ASBFIZ, t)
                    oprangeset(ASBFIZW, t)
                    oprangeset(ASBFX, t)
                    oprangeset(ASBFXW, t)
                    oprangeset(AUBFIZ, t)
                    oprangeset(AUBFIZW, t)
                    oprangeset(AUBFX, t)
                    oprangeset(AUBFXW, t)
                }
                AEXTR => {
                    oprangeset(AEXTRW, t)
                }
                ASXTB => {
                    oprangeset(ASXTBW, t)
                    oprangeset(ASXTH, t)
                    oprangeset(ASXTHW, t)
                    oprangeset(ASXTW, t)
                    oprangeset(AUXTB, t)
                    oprangeset(AUXTH, t)
                    oprangeset(AUXTW, t)
                    oprangeset(AUXTBW, t)
                    oprangeset(AUXTHW, t)
                }
                ACCMN => {
                    oprangeset(ACCMNW, t)
                    oprangeset(ACCMP, t)
                    oprangeset(ACCMPW, t)
                }
                ACSEL => {
                    oprangeset(ACSELW, t)
                    oprangeset(ACSINC, t)
                    oprangeset(ACSINCW, t)
                    oprangeset(ACSINV, t)
                    oprangeset(ACSINVW, t)
                    oprangeset(ACSNEG, t)
                    oprangeset(ACSNEGW, t)
                }
                ACINC => {
                    oprangeset(ACINCW, t)
                    oprangeset(ACINV, t)
                    oprangeset(ACINVW, t)
                    oprangeset(ACNEG, t)
                    oprangeset(ACNEGW, t)
                }
                ACSET => {
                    oprangeset(ACSETW, t)
                    oprangeset(ACSETM, t)
                    oprangeset(ACSETMW, t)
                }
                AMOVD | AB | ABL | AWORD | ADWORD | ABTI | obj::ARET | obj::ATEXT => {
                    break
                }
                AFLDPQ => {
                    break
                }
                AFSTPQ => {
                    break
                }
                ALDP => {
                    oprangeset(AFLDPD, t)
                }
                ASTP => {
                    oprangeset(AFSTPD, t)
                }
                ASTPW => {
                    oprangeset(AFSTPS, t)
                }
                ALDPW => {
                    oprangeset(ALDPSW, t)
                    oprangeset(AFLDPS, t)
                }
                AERET => {
                    oprangeset(AWFE, t)
                    oprangeset(AWFI, t)
                    oprangeset(AYIELD, t)
                    oprangeset(ASEV, t)
                    oprangeset(ASEVL, t)
                    oprangeset(ANOOP, t)
                    oprangeset(ADRPS, t)
                    oprangeset(APACIASP, t)
                    oprangeset(AAUTIASP, t)
                    oprangeset(APACIBSP, t)
                    oprangeset(AAUTIBSP, t)
                    oprangeset(AAUTIA1716, t)
                    oprangeset(AAUTIB1716, t)
                }
                ACBZ => {
                    oprangeset(ACBZW, t)
                    oprangeset(ACBNZ, t)
                    oprangeset(ACBNZW, t)
                }
                ATBZ => {
                    oprangeset(ATBNZ, t)
                }
                AADR | AADRP => {
                    break
                }
                ACLREX => {
                    break
                }
                ASVC => {
                    oprangeset(AHVC, t)
                    oprangeset(AHLT, t)
                    oprangeset(ASMC, t)
                    oprangeset(ABRK, t)
                    oprangeset(ADCPS1, t)
                    oprangeset(ADCPS2, t)
                    oprangeset(ADCPS3, t)
                }
                AFADDS => {
                    oprangeset(AFADDD, t)
                    oprangeset(AFSUBS, t)
                    oprangeset(AFSUBD, t)
                    oprangeset(AFMULS, t)
                    oprangeset(AFMULD, t)
                    oprangeset(AFNMULS, t)
                    oprangeset(AFNMULD, t)
                    oprangeset(AFDIVS, t)
                    oprangeset(AFMAXD, t)
                    oprangeset(AFMAXS, t)
                    oprangeset(AFMIND, t)
                    oprangeset(AFMINS, t)
                    oprangeset(AFMAXNMD, t)
                    oprangeset(AFMAXNMS, t)
                    oprangeset(AFMINNMD, t)
                    oprangeset(AFMINNMS, t)
                    oprangeset(AFDIVD, t)
                }
                AFMSUBD => {
                    oprangeset(AFMSUBS, t)
                    oprangeset(AFMADDS, t)
                    oprangeset(AFMADDD, t)
                    oprangeset(AFNMSUBS, t)
                    oprangeset(AFNMSUBD, t)
                    oprangeset(AFNMADDS, t)
                    oprangeset(AFNMADDD, t)
                }
                AFCVTSD => {
                    oprangeset(AFCVTDS, t)
                    oprangeset(AFABSD, t)
                    oprangeset(AFABSS, t)
                    oprangeset(AFNEGD, t)
                    oprangeset(AFNEGS, t)
                    oprangeset(AFSQRTD, t)
                    oprangeset(AFSQRTS, t)
                    oprangeset(AFRINTNS, t)
                    oprangeset(AFRINTND, t)
                    oprangeset(AFRINTPS, t)
                    oprangeset(AFRINTPD, t)
                    oprangeset(AFRINTMS, t)
                    oprangeset(AFRINTMD, t)
                    oprangeset(AFRINTZS, t)
                    oprangeset(AFRINTZD, t)
                    oprangeset(AFRINTAS, t)
                    oprangeset(AFRINTAD, t)
                    oprangeset(AFRINTXS, t)
                    oprangeset(AFRINTXD, t)
                    oprangeset(AFRINTIS, t)
                    oprangeset(AFRINTID, t)
                    oprangeset(AFCVTDH, t)
                    oprangeset(AFCVTHS, t)
                    oprangeset(AFCVTHD, t)
                    oprangeset(AFCVTSH, t)
                }
                AFCMPS => {
                    oprangeset(AFCMPD, t)
                    oprangeset(AFCMPES, t)
                    oprangeset(AFCMPED, t)
                }
                AFCCMPS => {
                    oprangeset(AFCCMPD, t)
                    oprangeset(AFCCMPES, t)
                    oprangeset(AFCCMPED, t)
                }
                AFCSELD => {
                    oprangeset(AFCSELS, t)
                }
                AFMOVQ | AFMOVD | AFMOVS | AVMOVQ | AVMOVD | AVMOVS => {
                    break
                }
                AFCVTZSD => {
                    oprangeset(AFCVTZSDW, t)
                    oprangeset(AFCVTZSS, t)
                    oprangeset(AFCVTZSSW, t)
                    oprangeset(AFCVTZUD, t)
                    oprangeset(AFCVTZUDW, t)
                    oprangeset(AFCVTZUS, t)
                    oprangeset(AFCVTZUSW, t)
                }
                ASCVTFD => {
                    oprangeset(ASCVTFS, t)
                    oprangeset(ASCVTFWD, t)
                    oprangeset(ASCVTFWS, t)
                    oprangeset(AUCVTFD, t)
                    oprangeset(AUCVTFS, t)
                    oprangeset(AUCVTFWD, t)
                    oprangeset(AUCVTFWS, t)
                }
                ASYS => {
                    oprangeset(AAT, t)
                    oprangeset(AIC, t)
                }
                ATLBI => {
                    oprangeset(ADC, t)
                }
                ASYSL | AHINT => {
                    break
                }
                ADMB => {
                    oprangeset(ADSB, t)
                    oprangeset(AISB, t)
                }
                AMRS | AMSR => {
                    break
                }
                ALDAR => {
                    oprangeset(ALDARW, t)
                    oprangeset(ALDARB, t)
                    oprangeset(ALDARH, t)
                    {
                        oprangeset(ALDXRB, t)
                        oprangeset(ALDXRH, t)
                        oprangeset(ALDXRW, t)
                    }
                }
                ALDXR => {
                    oprangeset(ALDXRB, t)
                    oprangeset(ALDXRH, t)
                    oprangeset(ALDXRW, t)
                }
                ALDAXR => {
                    oprangeset(ALDAXRB, t)
                    oprangeset(ALDAXRH, t)
                    oprangeset(ALDAXRW, t)
                }
                ALDXP => {
                    oprangeset(ALDXPW, t)
                    oprangeset(ALDAXP, t)
                    oprangeset(ALDAXPW, t)
                }
                ASTLR => {
                    oprangeset(ASTLRB, t)
                    oprangeset(ASTLRH, t)
                    oprangeset(ASTLRW, t)
                }
                ASTXR => {
                    oprangeset(ASTXRB, t)
                    oprangeset(ASTXRH, t)
                    oprangeset(ASTXRW, t)
                }
                ASTLXR => {
                    oprangeset(ASTLXRB, t)
                    oprangeset(ASTLXRH, t)
                    oprangeset(ASTLXRW, t)
                }
                ASTXP => {
                    oprangeset(ASTLXP, t)
                    oprangeset(ASTLXPW, t)
                    oprangeset(ASTXPW, t)
                }
                AVADDP => {
                    oprangeset(AVAND, t)
                    oprangeset(AVORR, t)
                    oprangeset(AVEOR, t)
                    oprangeset(AVBIC, t)
                    oprangeset(AVORN, t)
                    oprangeset(AVBSL, t)
                    oprangeset(AVBIT, t)
                    oprangeset(AVCMTST, t)
                    oprangeset(AVCMHI, t)
                    oprangeset(AVSQADD, t)
                    oprangeset(AVUQADD, t)
                    oprangeset(AVSQSUB, t)
                    oprangeset(AVUQSUB, t)
                    oprangeset(AVMUL, t)
                    oprangeset(AVMLA, t)
                    oprangeset(AVMLS, t)
                    oprangeset(AVSHADD, t)
                    oprangeset(AVSRHADD, t)
                    oprangeset(AVSSHL, t)
                    oprangeset(AVUSHL, t)
                    oprangeset(AVUHADD, t)
                    oprangeset(AVURHADD, t)
                    oprangeset(AVCMHS, t)
                    oprangeset(AVUMAX, t)
                    oprangeset(AVUMIN, t)
                    oprangeset(AVSMAX, t)
                    oprangeset(AVSMIN, t)
                    oprangeset(AVSMAXP, t)
                    oprangeset(AVSMINP, t)
                    oprangeset(AVUMAXP, t)
                    oprangeset(AVUMINP, t)
                    oprangeset(AVUZP1, t)
                    oprangeset(AVUZP2, t)
                    oprangeset(AVBIF, t)
                }
                AVCMEQ => {
                    oprangeset(AVCMGE, t)
                    oprangeset(AVCMGT, t)
                }
                AVCMLE => {
                    oprangeset(AVCMLT, t)
                }
                AVFCMEQ => {
                    oprangeset(AVFCMGE, t)
                    oprangeset(AVFCMGT, t)
                }
                AVFCMLE => {
                    oprangeset(AVFCMLT, t)
                }
                AVADD => {
                    oprangeset(AVSUB, t)
                    oprangeset(AVRAX1, t)
                }
                AAESD => {
                    oprangeset(AAESE, t)
                    oprangeset(AAESMC, t)
                    oprangeset(AAESIMC, t)
                    oprangeset(ASHA1_SU1, t)
                    oprangeset(ASHA256_SU0, t)
                    oprangeset(ASHA512_SU0, t)
                    oprangeset(ASHA1_H, t)
                }
                ASHA1_C => {
                    oprangeset(ASHA1_P, t)
                    oprangeset(ASHA1_M, t)
                    oprangeset(ASHA256_H, t)
                    oprangeset(ASHA256_H2, t)
                    oprangeset(ASHA512_H, t)
                    oprangeset(ASHA512_H2, t)
                }
                ASHA1_SU0 => {
                    oprangeset(ASHA256_SU1, t)
                    oprangeset(ASHA512_SU1, t)
                }
                AVADDV => {
                    oprangeset(AVUADDLV, t)
                    oprangeset(AVFMAXV, t)
                    oprangeset(AVFMAXNMV, t)
                    oprangeset(AVFMINV, t)
                    oprangeset(AVFMINNMV, t)
                    oprangeset(AVSMAXV, t)
                    oprangeset(AVSMINV, t)
                    oprangeset(AVUMAXV, t)
                    oprangeset(AVUMINV, t)
                }
                AVFMLA => {
                    oprangeset(AVFMLS, t)
                    oprangeset(AVFADD, t)
                    oprangeset(AVFSUB, t)
                    oprangeset(AVFMUL, t)
                    oprangeset(AVFDIV, t)
                    oprangeset(AVFMAX, t)
                    oprangeset(AVFMAXNM, t)
                    oprangeset(AVFMAXP, t)
                    oprangeset(AVFADDP, t)
                    oprangeset(AVFMIN, t)
                    oprangeset(AVFMINNM, t)
                    oprangeset(AVFMINP, t)
                    oprangeset(AVFMAXNMP, t)
                    oprangeset(AVFMINNMP, t)
                }
                AVPMULL => {
                    oprangeset(AVPMULL2, t)
                    oprangeset(AVSMLAL, t)
                    oprangeset(AVSMLAL2, t)
                    oprangeset(AVSMLSL, t)
                    oprangeset(AVSMLSL2, t)
                    oprangeset(AVSMULL, t)
                    oprangeset(AVSMULL2, t)
                    oprangeset(AVUMLAL, t)
                    oprangeset(AVUMLAL2, t)
                    oprangeset(AVUMLSL, t)
                    oprangeset(AVUMLSL2, t)
                    oprangeset(AVUMULL, t)
                    oprangeset(AVUMULL2, t)
                }
                AVUSHR => {
                    oprangeset(AVSHL, t)
                    oprangeset(AVSRI, t)
                    oprangeset(AVSLI, t)
                    oprangeset(AVUSRA, t)
                    oprangeset(AVSSHR, t)
                    oprangeset(AVSRSHR, t)
                    oprangeset(AVSHRN, t)
                    oprangeset(AVSHRN2, t)
                }
                AVXTN => {
                    oprangeset(AVXTN2, t)
                    oprangeset(AVSQXTN, t)
                    oprangeset(AVSQXTN2, t)
                    oprangeset(AVSQXTUN, t)
                    oprangeset(AVSQXTUN2, t)
                    oprangeset(AVUQXTN, t)
                    oprangeset(AVUQXTN2, t)
                    oprangeset(AVFCVTN, t)
                    oprangeset(AVFCVTN2, t)
                }
                AVSQSHL => {
                    oprangeset(AVUQSHL, t)
                }
                AVREV32 => {
                    oprangeset(AVCNT, t)
                    oprangeset(AVCLS, t)
                    oprangeset(AVCLZ, t)
                    oprangeset(AVRBIT, t)
                    oprangeset(AVREV64, t)
                    oprangeset(AVREV16, t)
                    oprangeset(AVABS, t)
                    oprangeset(AVNEG, t)
                    oprangeset(AVFABS, t)
                    oprangeset(AVFNEG, t)
                    oprangeset(AVFSQRT, t)
                    oprangeset(AVFRINTN, t)
                    oprangeset(AVFRINTP, t)
                    oprangeset(AVFRINTM, t)
                    oprangeset(AVFRINTZ, t)
                    oprangeset(AVSQABS, t)
                    oprangeset(AVSQNEG, t)
                    oprangeset(AVNOT, t)
                    oprangeset(AVFCVTZS, t)
                    oprangeset(AVFCVTZU, t)
                    oprangeset(AVSCVTF, t)
                    oprangeset(AVUCVTF, t)
                }
                AVZIP1 => {
                    oprangeset(AVZIP2, t)
                    oprangeset(AVTRN1, t)
                    oprangeset(AVTRN2, t)
                }
                AVUXTL => {
                    oprangeset(AVUXTL2, t)
                    oprangeset(AVSXTL, t)
                    oprangeset(AVSXTL2, t)
                    oprangeset(AVFCVTL, t)
                    oprangeset(AVFCVTL2, t)
                }
                AVUSHLL => {
                    oprangeset(AVUSHLL2, t)
                    oprangeset(AVSSHLL, t)
                    oprangeset(AVSSHLL2, t)
                }
                AVLD1_R => {
                    oprangeset(AVLD2, t)
                    oprangeset(AVLD2_R, t)
                    oprangeset(AVLD3, t)
                    oprangeset(AVLD3_R, t)
                    oprangeset(AVLD4, t)
                    oprangeset(AVLD4_R, t)
                }
                AVEOR3 => {
                    oprangeset(AVBCAX, t)
                }
                AVUADDW => {
                    oprangeset(AVUADDW2, t)
                }
                AVTBL => {
                    oprangeset(AVTBX, t)
                }
                ASB => {
                    break
                }
                AVCNT | AVMOV | AVLD1 | AVST1 | AVST2 | AVST3 | AVST4 | AVDUP | AVMOVI | APRFM | ARPRFM | AVEXT | AVXAR => {
                    break
                }
                obj::ANOP | obj::AUNDEF | obj::AFUNCDATA | obj::APCALIGN | obj::APCALIGNMAX | obj::APCDATA => {
                    break
                }
                _ => {
                    ctxt.diag("unknown op in build: %v", as)
                    ctxt.diag_flush()
                    log::fatalf("bad code")
                }
            }
            i += 1
        }
    }
}

// chipfloat7() checks if the immediate constants available in  FMOVS/FMOVD instructions.
// For details of the range of constants available, see
// http://infocenter.arm.com/help/topic/com.arm.doc.dui0473m/dom1359731199385.html.
function (c: &Ctxt7).chipfloat7(e: float) -> integer {
    let ei = math::float64bits(e)
    let l = ei as int32 as uint32
    let h = (ei >> 32) as int32 as uint32
    if l != 0 or h & 0xffff != 0 {
        return -1
    }
    let h1 = h & 0x7fc00000
    if h1 != 0x40000000 and h1 != 0x3fc00000 {
        return -1
    }
    let mutable n = 0
    if h & 0x80000000 != 0 {
        n |= 1 << 7
    }
    if h1 == 0x3fc00000 {
        n |= 1 << 6
    }
    n |= ((h >> 16) & 0x3f) as integer
    return n
}

//x:linkname sysarg5 cmd/internal/obj/arm64.SYSARG5
// form offset parameter to SYS; special register number
export function sysarg5(op0: integer, op1: integer, cn: integer, cm: integer, op2: integer) -> integer {
    return (op0 << 19) | (op1 << 16) | (cn << 12) | (cm << 8) | (op2 << 5)
}

//x:linkname sysarg4 cmd/internal/obj/arm64.SYSARG4
export function sysarg4(op1: integer, cn: integer, cm: integer, op2: integer) -> integer {
    return sysarg5(0, op1, cn, cm, op2)
}

// Ctxt7.check_unpredictable checks if the source and transfer registers are the same register.
// ARM64 manual says it is "constrained unpredictable" if the src and dst registers of STP/LDP are same.
function (mutable c: &Ctxt7).check_unpredictable(p: &obj::Prog, isload: boolean, wback: boolean, rn: int16, rt1: int16, rt2: int16) {
    if wback and rn != REGSP and (rn == rt1 or rn == rt2) {
        c.ctxt.diag("constrained unpredictable behavior: %v", p)
    }
    if isload and rt1 == rt2 {
        c.ctxt.diag("constrained unpredictable behavior: %v", p)
    }
}

// Ctxt7.checkindex checks if index >= 0 && index <= maxindex
function (mutable c: &Ctxt7).checkindex(p: &obj::Prog, index: integer, maxindex: integer) {
    if index < 0 or index > maxindex {
        c.ctxt.diag("register element index out of range 0 to %d: %v", maxindex, p)
    }
}

// Ctxt7.checkoffset checks whether the immediate offset is valid for VLD[1-4].P and VST[1-4].P
function (mutable c: &Ctxt7).checkoffset(p: &obj::Prog, as: obj::As) {
    let mutable offset: int64 = 0
    let mutable list: int64 = 0
    let mutable n: int64 = 0
    let mutable expect: int64 = 0
    when as is {
        AVLD1 | AVLD2 | AVLD3 | AVLD4 | AVLD1_R | AVLD2_R | AVLD3_R | AVLD4_R => {
            offset = p.from.offset
            list = p.to.offset
        }
        AVST1 | AVST2 | AVST3 | AVST4 => {
            offset = p.to.offset
            list = p.from.offset
        }
        _ => {
            c.ctxt.diag("invalid operation on op %v", p.as)
        }
    }
    let opcode = (list >> 12) & 15
    let q = (list >> 30) & 1
    let size = (list >> 10) & 3
    if offset == 0 {
        return
    }
    when opcode is {
        0x7 => {
            n = 1
        }
        0xa => {
            n = 2
        }
        0x6 => {
            n = 3
        }
        0x2 => {
            n = 4
        }
        _ => {
            c.ctxt.diag("invalid register numbers in ARM64 register list: %v", p)
        }
    }
    when as is {
        AVLD1_R | AVLD2_R | AVLD3_R | AVLD4_R => {
            if offset != n * (1 << (size as uint)) {
                c.ctxt.diag("invalid post-increment offset: %v", p)
            }
        }
        _ => {
            if not (q == 0 and offset == n * 8) and not (q == 1 and offset == n * 16) {
                c.ctxt.diag("invalid post-increment offset: %v", p)
            }
        }
    }
    when as is {
        AVLD1 | AVST1 => {
            return
        }
        AVLD1_R => {
            expect = 1
        }
        AVLD2 | AVST2 | AVLD2_R => {
            expect = 2
        }
        AVLD3 | AVST3 | AVLD3_R => {
            expect = 3
        }
        AVLD4 | AVST4 | AVLD4_R => {
            expect = 4
        }
    }
    if expect != n {
        c.ctxt.diag("expected %d registers, got %d: %v.", expect, n, p)
    }
}

// Ctxt7.check_shift_amount checks whether the index shift amount is valid
// for load with register offset instructions
function (mutable c: &Ctxt7).check_shift_amount(p: &obj::Prog, a: &obj::Addr) {
    let mutable amount: int16 = 0
    amount = (a.index >> 5) & 7
    when p.as is {
        AMOVB | AMOVBU => {
            if amount != 0 {
                c.ctxt.diag("invalid index shift amount: %v", p)
            }
        }
        AMOVH | AMOVHU => {
            if amount != 1 and amount != 0 {
                c.ctxt.diag("invalid index shift amount: %v", p)
            }
        }
        AMOVW | AMOVWU | AFMOVS => {
            if amount != 2 and amount != 0 {
                c.ctxt.diag("invalid index shift amount: %v", p)
            }
        }
        AMOVD | AFMOVD => {
            if amount != 3 and amount != 0 {
                c.ctxt.diag("invalid index shift amount: %v", p)
            }
        }
        _ => {
            panic("invalid operation")
        }
    }
}

function (mutable c: &Ctxt7).asmout(mutable p: &obj::Prog, mutable out: [uint32]) -> integer {
    let mutable o = c.oplook(p)
    let mutable os: [uint32; 5] = ([uint32; 5])::zero()
    let mutable o1 = 0 as uint32
    let mutable o2 = 0 as uint32
    let mutable o3 = 0 as uint32
    let mutable o4 = 0 as uint32
    let mutable o5 = 0 as uint32
    if false {
        fmt::printf("%x: %v\ttype %d\n", p.pc as uint32, p, o.type_)
    }
    when o.type_ is {
        0 => {
            break
        }
        1 => {
            let mutable rt = p.to.reg
            let mutable r = p.reg
            let rf = p.from.reg
            if p.to.type == obj::TYPE_NONE {
                rt = REGZERO
            }
            if r == obj::REG_NONE {
                r = rt
            }
            o1 = c.oprrr(p, p.as, rt, r, rf)
        }
        2 => {
            if p.to.reg == REG_RSP and is_add_sop(p.as) {
                c.ctxt.diag("illegal destination register: %v\n", p)
            }
            o1 = c.opirr(p, p.as)
            let mutable rt = p.to.reg
            let mutable r = p.reg
            if p.to.type == obj::TYPE_NONE {
                if o1 & SBIT == 0 {
                    c.ctxt.diag("ineffective ZR destination\n%v", p)
                }
                rt = REGZERO
            }
            if r == obj::REG_NONE {
                r = rt
            }
            let v = c.regoff(&p.from)
            o1 = c.oaddi(p, p.as, v, rt, r)
        }
        3 => {
            let mutable rt = p.to.reg
            let mutable r = p.reg
            if p.to.type == obj::TYPE_NONE {
                rt = REGZERO
            }
            if p.as == AMVN or p.as == AMVNW or is_ne_gop(p.as) {
                r = REGZERO
            } else if r == obj::REG_NONE {
                r = rt
            }
            o1 = c.oprrr(p, p.as, rt, r, obj::REG_NONE)
            let amount = (p.from.offset >> 10) & 63
            let is64bit = o1 & (1 << 31)
            if is64bit == 0 and amount >= 32 {
                c.ctxt.diag("shift amount out of range 0 to 31: %v", p)
            }
            let shift = (p.from.offset >> 22) & 3
            if (shift > 2 or shift < 0) and (is_ad_dop(p.as) or is_add_wop(p.as) or is_ne_gop(p.as)) {
                c.ctxt.diag("unsupported shift operator: %v", p)
            }
            o1 |= p.from.offset as uint32
        }
        4 => {
            let rt = p.to.reg
            let mutable r = o.param
            if r == obj::REG_NONE {
                r = REGZERO
            } else if r == REGFROM {
                r = p.from.reg
            }
            if r == obj::REG_NONE {
                r = REGSP
            }
            let mutable v = c.regoff(&p.from)
            let mutable a = AADD
            if v < 0 {
                a = ASUB
                v = -v
            }
            if o.size(c.ctxt, p) == 8 {
                o1 = c.oaddi(p, a, v & 0xfff000, rt, r)
                o2 = c.oaddi(p, a, v & 0x000fff, rt, rt)
                break
            }
            o1 = c.oaddi(p, a, v, rt, r)
        }
        5 => {
            o1 = c.opbra(p, p.as)
            if p.to.sym == nil {
                o1 |= c.brdist(p, 0, 26, 2) as uint32
                break
            }
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_CALLARM64, off: c.pc as int32, siz: 4, sym: p.to.sym, add: p.to.offset })
        }
        6 => {
            o1 = c.opbrr(p, p.as)
            o1 |= ((p.to.reg & 31) as uint32) << 5
            if p.as == obj::ACALL {
                c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_CALLIND, off: c.pc as int32 })
            }
        }
        7 => {
            o1 = c.opbra(p, p.as)
            o1 |= (c.brdist(p, 0, 19, 2) << 5) as uint32
        }
        8 => {
            let rt = p.to.reg
            let mutable rf = p.reg
            if rf == obj::REG_NONE {
                rf = rt
            }
            let v = p.from.offset
            when p.as is {
                AASR => {
                    o1 = c.opbfm(p, ASBFM, v, 63, rf, rt)
                }
                AASRW => {
                    o1 = c.opbfm(p, ASBFMW, v, 31, rf, rt)
                }
                ALSL => {
                    o1 = c.opbfm(p, AUBFM, (64 - v) & 63, 63 - v, rf, rt)
                }
                ALSLW => {
                    o1 = c.opbfm(p, AUBFMW, (32 - v) & 31, 31 - v, rf, rt)
                }
                ALSR => {
                    o1 = c.opbfm(p, AUBFM, v, 63, rf, rt)
                }
                ALSRW => {
                    o1 = c.opbfm(p, AUBFMW, v, 31, rf, rt)
                }
                AROR => {
                    o1 = c.opextr(p, AEXTR, v, rf, rf, rt)
                }
                ARORW => {
                    o1 = c.opextr(p, AEXTRW, v, rf, rf, rt)
                }
                _ => {
                    c.ctxt.diag("bad shift $con\n%v", p)
                    break
                }
            }
        }
        9 => {
            let rt = p.to.reg
            let mutable r = p.reg
            let rf = p.from.reg
            if r == obj::REG_NONE {
                r = rt
            }
            o1 = c.oprrr(p, p.as, rt, r, rf)
        }
        10 => {
            o1 = c.opimm(p, p.as)
            if p.from.type != obj::TYPE_NONE {
                o1 |= ((p.from.offset & 0xffff) << 5) as uint32
            }
        }
        11 => {
            c.aclass(&p.to)
            o1 = c.instoffset as uint32
            o2 = (c.instoffset >> 32) as uint32
            if p.to.sym != nil {
                c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_ADDR, off: c.pc as int32, siz: 8, sym: p.to.sym, add: p.to.offset })
                o2 = 0
                o1 = o2
            }
        }
        12 => {
            let num = c.omovlconst(p.as, p, &p.from, p.to.reg as integer, os[..])
            if num == 0 {
                c.ctxt.diag("invalid constant: %v", p)
            }
            o1 = os[0]
            o2 = os[1]
            o3 = os[2]
            o4 = os[3]
        }
        13 => {
            if p.reg == REGTMP {
                c.ctxt.diag("cannot use REGTMP as source: %v\n", p)
            }
            if p.to.reg == REG_RSP and is_add_sop(p.as) {
                c.ctxt.diag("illegal destination register: %v\n", p)
            }
            let mutable o = 0 as uint32
            let mutable num = 0 as uint8
            let cls = p.from.class as integer
            if is_add_wop(p.as) {
                if not cmp(C_LCON, cls) {
                    c.ctxt.diag("illegal combination: %v", p)
                }
                num = c.omovlconst(AMOVW, p, &p.from, REGTMP, os[..])
            } else {
                num = c.omovlconst(AMOVD, p, &p.from, REGTMP, os[..])
            }
            if num == 0 {
                c.ctxt.diag("invalid constant: %v", p)
            }
            let mutable rt = p.to.reg
            let mutable r = p.reg
            let rf = REGTMP as int16
            if p.to.type == obj::TYPE_NONE {
                rt = REGZERO
            }
            if r == obj::REG_NONE {
                r = rt
            }
            if p.to.type != obj::TYPE_NONE and (rt == REGSP or r == REGSP) {
                o = c.opxrrr(p, p.as, rt, r, rf, false)
                o |= LSL0_64
            } else {
                o = c.oprrr(p, p.as, rt, r, rf)
            }
            os[num] = o
            o1 = os[0]
            o2 = os[1]
            o3 = os[2]
            o4 = os[3]
            o5 = os[4]
        }
        14 => {
            if c.aclass(&p.to) == C_ADDR {
                c.ctxt.diag("address constant needs DWORD\n%v", p)
            }
            o1 = c.instoffset as uint32
            if p.to.sym != nil {
                c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_ADDR, off: c.pc as int32, siz: 4, sym: p.to.sym, add: p.to.offset })
                o1 = 0
            }
        }
        15 => {
            let rt = p.to.reg
            let mutable r = p.reg
            let rf = p.from.reg
            let mutable ra = REGZERO as int16
            if r == obj::REG_NONE {
                r = rt
            }
            if p.from3_type() == obj::TYPE_REG {
                (r, ra) = (p.get_from3().reg, p.reg)
                if ra == obj::REG_NONE {
                    ra = REGZERO
                }
            }
            o1 = c.oprrrr(p, p.as, rt, r, rf, ra)
        }
        16 => {
            let rt = p.to.reg
            let mutable r = p.reg
            let rf = p.from.reg
            if r == obj::REG_NONE {
                r = rt
            }
            o1 = c.oprrr(p, p.as, REGTMP, r, rf)
            o2 = c.oprrrr(p, AMSUBW, rt, REGTMP, rf, r)
            o2 |= o1 & (1 << 31)
        }
        17 => {
            let mutable rt = p.to.reg
            let mutable r = p.reg
            let rf = p.from.reg
            if p.to.type == obj::TYPE_NONE {
                rt = REGZERO
            }
            if r == obj::REG_NONE {
                r = REGZERO
            }
            o1 = c.oprrr(p, p.as, rt, r, rf)
        }
        18 => {
            let mutable cond = p.from.offset as SpecialOperand
            if cond < SPOP_EQ or cond > SPOP_NV or ((cond == SPOP_AL or cond == SPOP_NV) and p.from3_type() == obj::TYPE_NONE) {
                c.ctxt.diag("invalid condition: %v", p)
            } else {
                cond -= SPOP_EQ
            }
            let rt = p.to.reg
            let mutable r = p.reg
            let mutable rf = p.reg
            if p.from3_type() == obj::TYPE_NONE {
                if r == obj::REG_NONE {
                    (r, rf) = (REGZERO, REGZERO)
                }
                cond ^= 1
            } else {
                rf = p.get_from3().reg
            }
            o1 = c.oprrr(p, p.as, rt, r, rf)
            o1 |= ((cond & 15) as uint32) << 12
        }
        19 => {
            let nzcv = p.to.offset as integer
            let mutable cond = p.from.offset as SpecialOperand
            if cond < SPOP_EQ or cond > SPOP_NV {
                c.ctxt.diag("invalid condition\n%v", p)
            } else {
                cond -= SPOP_EQ
            }
            if p.get_from3().type == obj::TYPE_REG {
                let r = p.reg
                let rf = p.get_from3().reg
                o1 = c.oprrr(p, p.as, obj::REG_NONE, r, rf)
                o1 |= (((cond & 15) as uint32) << 12) | (nzcv as uint32)
            } else {
                let rf = (p.get_from3().offset & 0x1F) as integer
                o1 = c.opirr(p, p.as)
                o1 |= (((rf & 31) as uint32) << 16) | (((cond & 15) as uint32) << 12) | (((p.reg & 31) as uint32) << 5) | (nzcv as uint32)
            }
        }
        20 => {
            let mutable v = c.regoff(&p.to)
            let sz = (1 << (movesize(p.as) as uint)) as int32
            let mutable rt = p.to.reg
            let rf = p.from.reg
            if rt == obj::REG_NONE {
                rt = o.param
            }
            if v < 0 or v % sz != 0 {
                o1 = c.olsr9s(p, c.opstr(p, p.as), v, rt, rf)
            } else {
                v = c.offsetshift(p, v as int64, o.a4 as integer) as int32
                o1 = c.olsr12u(p, c.opstr(p, p.as), v, rt, rf)
            }
        }
        21 => {
            let mutable v = c.regoff(&p.from)
            let sz = (1 << (movesize(p.as) as uint)) as int32
            let rt = p.to.reg
            let mutable rf = p.from.reg
            if rf == obj::REG_NONE {
                rf = o.param
            }
            if v < 0 or v % sz != 0 {
                o1 = c.olsr9s(p, c.opldr(p, p.as), v, rf, rt)
            } else {
                v = c.offsetshift(p, v as int64, o.a1 as integer) as int32
                o1 = c.olsr12u(p, c.opldr(p, p.as), v, rf, rt)
            }
        }
        22 => {
            if p.from.reg != REGSP and p.from.reg == p.to.reg {
                c.ctxt.diag("constrained unpredictable behavior: %v", p)
            }
            let v = p.from.offset as int32
            if v < -256 or v > 255 {
                c.ctxt.diag("offset out of range [-256,255]: %v", p)
            }
            o1 = c.opldr(p, p.as)
            if o.scond == C_XPOST {
                o1 |= 1 << 10
            } else {
                o1 |= 3 << 10
            }
            o1 |= (((v as uint32) & 0x1FF) << 12) | (((p.from.reg & 31) as uint32) << 5) | ((p.to.reg & 31) as uint32)
        }
        23 => {
            if p.to.reg != REGSP and p.from.reg == p.to.reg {
                c.ctxt.diag("constrained unpredictable behavior: %v", p)
            }
            let v = p.to.offset as int32
            if v < -256 or v > 255 {
                c.ctxt.diag("offset out of range [-256,255]: %v", p)
            }
            o1 = c.opstr(p, p.as)
            if o.scond == C_XPOST {
                o1 |= 1 << 10
            } else {
                o1 |= 3 << 10
            }
            o1 |= (((v as uint32) & 0x1FF) << 12) | (((p.to.reg & 31) as uint32) << 5) | ((p.from.reg & 31) as uint32)
        }
        24 => {
            let rt = p.to.reg
            let r = REGZERO as int16
            let rf = p.from.reg
            if rt == REGSP or rf == REGSP {
                if p.as == AMVN or p.as == AMVNW {
                    c.ctxt.diag("illegal SP reference\n%v", p)
                }
                o1 = c.opirr(p, p.as)
                o1 |= (((rf & 31) as uint32) << 5) | ((rt & 31) as uint32)
            } else {
                o1 = c.oprrr(p, p.as, rt, r, rf)
            }
        }
        25 => {
            let rt = p.to.reg
            let r = REGZERO as int16
            let mutable rf = p.from.reg
            if rf == obj::REG_NONE {
                rf = rt
            }
            o1 = c.oprrr(p, p.as, rt, r, rf)
        }
        26 => {
            let rt = p.to.reg
            let rf = p.from.reg
            let af = (rf >> 5) & 15
            let at = (rt >> 5) & 15
            let cf = c.aclass(&p.from)
            let mutable sz: int16 = 0
            when p.as is {
                AAESD | AAESE | AAESIMC | AAESMC => {
                    sz = ARNG_16_B
                }
                ASHA1_SU1 | ASHA256_SU0 => {
                    sz = ARNG_4_S
                }
                ASHA512_SU0 => {
                    sz = ARNG_2_D
                }
            }
            if cf == C_ARNG {
                if p.as == ASHA1_H {
                    c.ctxt.diag("invalid operands: %v", p)
                } else {
                    if af != sz or af != at {
                        c.ctxt.diag("invalid arrangement: %v", p)
                    }
                }
            }
            o1 = c.oprrr(p, p.as, rt, rf, obj::REG_NONE)
        }
        27 => {
            if p.to.reg == REG_RSP and is_add_sop(p.as) {
                c.ctxt.diag("illegal destination register: %v\n", p)
            }
            let mutable rt = p.to.reg
            let mutable r = p.reg
            let rf = p.from.reg
            if p.to.type == obj::TYPE_NONE {
                rt = REGZERO
            }
            if r == obj::REG_NONE {
                r = rt
            }
            if (p.from.reg - obj::R_BASE_ARM64) & REG_EXT != 0 or (p.from.reg >= REG_LSL and p.from.reg < REG_ARNG) {
                let amount = (p.from.reg >> 5) & 7
                if amount > 4 {
                    c.ctxt.diag("shift amount out of range 0 to 4: %v", p)
                }
                o1 = c.opxrrr(p, p.as, rt, r, obj::REG_NONE, true)
                o1 |= c.enc_reg_shift_or_ext(p, &p.from, p.from.reg)
            } else {
                o1 = c.opxrrr(p, p.as, rt, r, rf, false)
            }
        }
        28 => {
            if p.reg == REGTMP {
                c.ctxt.diag("cannot use REGTMP as source: %v\n", p)
            }
            let mutable o = 0 as uint32
            let mutable num = 0 as uint8
            let cls = p.from.class as integer
            if is_and_wop(p.as) {
                if not cmp(C_LCON, cls) {
                    c.ctxt.diag("illegal combination: %v", p)
                }
                num = c.omovlconst(AMOVW, p, &p.from, REGTMP, os[..])
            } else {
                num = c.omovlconst(AMOVD, p, &p.from, REGTMP, os[..])
            }
            if num == 0 {
                c.ctxt.diag("invalid constant: %v", p)
            }
            let mutable rt = p.to.reg
            let mutable r = p.reg
            let rf = REGTMP as int16
            if p.to.type == obj::TYPE_NONE {
                rt = REGZERO
            }
            if r == obj::REG_NONE {
                r = rt
            }
            o = c.oprrr(p, p.as, rt, r, rf)
            os[num] = o
            o1 = os[0]
            o2 = os[1]
            o3 = os[2]
            o4 = os[3]
            o5 = os[4]
        }
        29 => {
            let fc = c.aclass(&p.from)
            let tc = c.aclass(&p.to)
            if (p.as == AFMOVD or p.as == AFMOVS) and (fc == C_REG or fc == C_ZREG or tc == C_REG or tc == C_ZREG) {
                o1 = fpcvti(0, 0, 0, 0, 6)
                if p.as == AFMOVD {
                    o1 |= (1 << 31) | (1 << 22)
                }
                if fc == C_REG or fc == C_ZREG {
                    o1 |= 1 << 16
                }
                o1 |= (((p.from.reg & 31) as uint32) << 5) | ((p.to.reg & 31) as uint32)
            } else {
                o1 = c.oprrr(p, p.as, p.to.reg, p.from.reg, obj::REG_NONE)
            }
        }
        30 => {
            let s = movesize(o.as)
            if s < 0 {
                c.ctxt.diag("unexpected long move, op %v tab %v\n%v", p.as, o.as, p)
            }
            let mutable rt = p.to.reg
            let rf = p.from.reg
            if rt == obj::REG_NONE {
                rt = o.param
            }
            let v = c.regoff(&p.to)
            if v >= -256 and v <= 256 {
                c.ctxt.diag("%v: bad type for offset %d (should be 9 bit signed immediate store)", p, v)
            }
            if v >= 0 and v <= 4095 and v & ((1 << (s as int32)) - 1) == 0 {
                c.ctxt.diag("%v: bad type for offset %d (should be 12 bit unsigned immediate store)", p, v)
            }
            if v >= -4095 and v <= 4095 {
                o1 = c.oaddi12(p, v, REGTMP, rt)
                o2 = c.olsr12u(p, c.opstr(p, p.as), 0, REGTMP, rf)
                break
            }
            let (hi, lo, err) = split_imm24u_scaled(v, s)
            if err != nil {
                jump 'storeusepool
            }
            if p.pool != nil {
                c.ctxt.diag("%v: unused constant in pool (%v)\n", p, v)
            }
            o1 = c.oaddi(p, AADD, hi, REGTMP, rt)
            o2 = c.olsr12u(p, c.opstr(p, p.as), lo, REGTMP, rf)
            break
            label 'storeusepool:
            if p.pool == nil {
                c.ctxt.diag("%v: constant is not in pool", p)
            }
            if rt == REGTMP or rf == REGTMP {
                c.ctxt.diag("REGTMP used in large offset store: %v", p)
            }
            o1 = c.omovlit(AMOVD, p, &p.to, REGTMP)
            o2 = c.opstrr(p, p.as, rf, rt, REGTMP, false)
        }
        31 => {
            let s = movesize(o.as)
            if s < 0 {
                c.ctxt.diag("unexpected long move, op %v tab %v\n%v", p.as, o.as, p)
            }
            let rt = p.to.reg
            let mutable rf = p.from.reg
            if rf == obj::REG_NONE {
                rf = o.param
            }
            let v = c.regoff(&p.from)
            if v >= -256 and v <= 256 {
                c.ctxt.diag("%v: bad type for offset %d (should be 9 bit signed immediate load)", p, v)
            }
            if v >= 0 and v <= 4095 and v & ((1 << (s as int32)) - 1) == 0 {
                c.ctxt.diag("%v: bad type for offset %d (should be 12 bit unsigned immediate load)", p, v)
            }
            if v >= -4095 and v <= 4095 {
                o1 = c.oaddi12(p, v, REGTMP, rf)
                o2 = c.olsr12u(p, c.opldr(p, p.as), 0, REGTMP, rt)
                break
            }
            let (hi, lo, err) = split_imm24u_scaled(v, s)
            if err != nil {
                jump 'loadusepool
            }
            if p.pool != nil {
                c.ctxt.diag("%v: unused constant in pool (%v)\n", p, v)
            }
            o1 = c.oaddi(p, AADD, hi, REGTMP, rf)
            o2 = c.olsr12u(p, c.opldr(p, p.as), lo, REGTMP, rt)
            break
            label 'loadusepool:
            if p.pool == nil {
                c.ctxt.diag("%v: constant is not in pool", p)
            }
            if rt == REGTMP or rf == REGTMP {
                c.ctxt.diag("REGTMP used in large offset load: %v", p)
            }
            o1 = c.omovlit(AMOVD, p, &p.from, REGTMP)
            o2 = c.opldrr(p, p.as, rt, rf, REGTMP, false)
        }
        32 => {
            o1 = c.omovconst(p.as, p, &p.from, p.to.reg as integer)
        }
        33 => {
            o1 = c.opirr(p, p.as)
            let d = p.from.offset
            if d == 0 {
                c.ctxt.diag("zero shifts cannot be handled correctly: %v", p)
            }
            let s = movcon(d)
            if s < 0 or s >= 64 {
                c.ctxt.diag("bad constant for MOVK: %#x\n%v", d as uint64, p)
            }
            if o1 & S64 == 0 and s >= 32 {
                c.ctxt.diag("illegal bit position\n%v", p)
            }
            if (d as uint64) >> (s as uint) >> 16 != 0 {
                c.ctxt.diag("requires uimm16\n%v", p)
            }
            let rt = p.to.reg as integer
            o1 |= ((((d >> (s as uint)) & 0xFFFF) << 5) | (((((s >> 4) as uint32) & 3) << 21) as int64) | ((rt & 31) as int64)) as uint32
        }
        34 => {
            let rt = p.to.reg
            let mutable r = p.from.reg
            let rf = REGTMP as int16
            if r == obj::REG_NONE {
                r = o.param
            }
            o1 = c.omovlit(AMOVD, p, &p.from, REGTMP)
            o2 = c.opxrrr(p, AADD, rt, r, rf, false)
            o2 |= LSL0_64
        }
        35 => {
            o1 = c.oprrr(p, AMRS, p.to.reg, obj::REG_NONE, obj::REG_NONE)
            let (_, v, access_flags) = sys_reg_enc(p.from.reg)
            if v == 0 {
                c.ctxt.diag("illegal system register:\n%v", p)
            }
            if o1 & (v & ~((3 << 19) as uint32)) != 0 {
                c.ctxt.diag("MRS register value overlap\n%v", p)
            }
            if access_flags & SR_READ == 0 {
                c.ctxt.diag("system register is not readable: %v", p)
            }
            o1 |= v
        }
        36 => {
            o1 = c.oprrr(p, AMSR, p.from.reg, obj::REG_NONE, obj::REG_NONE)
            let (_, v, access_flags) = sys_reg_enc(p.to.reg)
            if v == 0 {
                c.ctxt.diag("illegal system register:\n%v", p)
            }
            if o1 & (v & ~((3 << 19) as uint32)) != 0 {
                c.ctxt.diag("MSR register value overlap\n%v", p)
            }
            if access_flags & SR_WRITE == 0 {
                c.ctxt.diag("system register is not writable: %v", p)
            }
            o1 |= v
        }
        37 => {
            if (p.from.offset as uint64) & ~(0xF as uint64 as uint64) != 0 {
                c.ctxt.diag("illegal immediate for PSTATE field\n%v", p)
            }
            o1 = c.opirr(p, AMSR)
            o1 |= ((p.from.offset & 0xF) << 8) as uint32
            let mutable v = 0 as uint32
            if p.to.type == obj::TYPE_REG and p.to.reg == REG_SP_SEL {
                v = (0 << 16) | (4 << 12) | (5 << 5)
            } else if p.to.type == obj::TYPE_REG and p.to.reg == REG_DIT {
                v = (3 << 16) | (2 << 5)
            } else if p.to.type == obj::TYPE_SPECIAL {
                let opd = p.to.offset as SpecialOperand
                for pf in pstatefield {
                    if pf.opd == opd {
                        v = pf.enc
                        break
                    }
                }
            }
            if v == 0 {
                c.ctxt.diag("illegal PSTATE field for immediate move\n%v", p)
            }
            o1 |= v
        }
        38 => {
            o1 = c.opimm(p, p.as)
            if p.to.type == obj::TYPE_NONE {
                o1 |= 0xF << 8
            } else {
                o1 |= ((p.to.offset & 0xF) << 8) as uint32
            }
        }
        39 => {
            o1 = c.opirr(p, p.as)
            o1 |= (p.from.reg & 31) as uint32
            o1 |= (c.brdist(p, 0, 19, 2) << 5) as uint32
        }
        40 => {
            o1 = c.opirr(p, p.as)
            let v = p.from.offset as int32
            if v < 0 or v > 63 {
                c.ctxt.diag("illegal bit number\n%v", p)
            }
            o1 |= (((v as uint32) & 0x20) << (31 - 5)) | (((v as uint32) & 0x1F) << 19)
            o1 |= (c.brdist(p, 0, 14, 2) << 5) as uint32
            o1 |= (p.reg & 31) as uint32
        }
        41 => {
            o1 = c.op0(p, p.as)
        }
        42 => {
            o1 = c.opbfm(p, p.as, p.from.offset, p.get_from3().offset, p.reg, p.to.reg)
        }
        43 => {
            let rt = p.to.reg
            let mutable rf = p.reg
            if rf == obj::REG_NONE {
                rf = rt
            }
            let mutable r = p.from.offset
            let s = p.get_from3().offset
            when p.as is {
                ABFI => {
                    if r != 0 {
                        r = 64 - r
                    }
                    o1 = c.opbfm(p, ABFM, r, s - 1, rf, rt)
                }
                ABFIW => {
                    if r != 0 {
                        r = 32 - r
                    }
                    o1 = c.opbfm(p, ABFMW, r, s - 1, rf, rt)
                }
                ABFXIL => {
                    o1 = c.opbfm(p, ABFM, r, r + s - 1, rf, rt)
                }
                ABFXILW => {
                    o1 = c.opbfm(p, ABFMW, r, r + s - 1, rf, rt)
                }
                ASBFIZ => {
                    if r != 0 {
                        r = 64 - r
                    }
                    o1 = c.opbfm(p, ASBFM, r, s - 1, rf, rt)
                }
                ASBFIZW => {
                    if r != 0 {
                        r = 32 - r
                    }
                    o1 = c.opbfm(p, ASBFMW, r, s - 1, rf, rt)
                }
                ASBFX => {
                    o1 = c.opbfm(p, ASBFM, r, r + s - 1, rf, rt)
                }
                ASBFXW => {
                    o1 = c.opbfm(p, ASBFMW, r, r + s - 1, rf, rt)
                }
                AUBFIZ => {
                    if r != 0 {
                        r = 64 - r
                    }
                    o1 = c.opbfm(p, AUBFM, r, s - 1, rf, rt)
                }
                AUBFIZW => {
                    if r != 0 {
                        r = 32 - r
                    }
                    o1 = c.opbfm(p, AUBFMW, r, s - 1, rf, rt)
                }
                AUBFX => {
                    o1 = c.opbfm(p, AUBFM, r, r + s - 1, rf, rt)
                }
                AUBFXW => {
                    o1 = c.opbfm(p, AUBFMW, r, r + s - 1, rf, rt)
                }
                _ => {
                    c.ctxt.diag("bad bfm alias\n%v", p)
                    break
                }
            }
        }
        44 => {
            o1 = c.opextr(p, p.as, p.from.offset, p.get_from3().reg, p.reg, p.to.reg)
        }
        45 => {
            let mutable as = p.as
            let rt = p.to.reg
            let rf = p.from.reg
            if rf == REGZERO {
                as = AMOVWU
            }
            when as is {
                AMOVB | ASXTB => {
                    o1 = c.opbfm(p, ASBFM, 0, 7, rf, rt)
                }
                AMOVH | ASXTH => {
                    o1 = c.opbfm(p, ASBFM, 0, 15, rf, rt)
                }
                AMOVW | ASXTW => {
                    o1 = c.opbfm(p, ASBFM, 0, 31, rf, rt)
                }
                AMOVBU | AUXTB => {
                    o1 = c.opbfm(p, AUBFM, 0, 7, rf, rt)
                }
                AMOVHU | AUXTH => {
                    o1 = c.opbfm(p, AUBFM, 0, 15, rf, rt)
                }
                AMOVWU => {
                    o1 = c.oprrr(p, as, p.to.reg, REGZERO, p.from.reg)
                }
                AUXTW => {
                    o1 = c.opbfm(p, AUBFM, 0, 31, rf, rt)
                }
                ASXTBW => {
                    o1 = c.opbfm(p, ASBFMW, 0, 7, rf, rt)
                }
                ASXTHW => {
                    o1 = c.opbfm(p, ASBFMW, 0, 15, rf, rt)
                }
                AUXTBW => {
                    o1 = c.opbfm(p, AUBFMW, 0, 7, rf, rt)
                }
                AUXTHW => {
                    o1 = c.opbfm(p, AUBFMW, 0, 15, rf, rt)
                }
                _ => {
                    c.ctxt.diag("bad sxt %v", as)
                    break
                }
            }
        }
        46 => {
            o1 = c.opbit(p, p.as)
            o1 |= ((p.from.reg & 31) as uint32) << 5
            o1 |= (p.to.reg & 31) as uint32
        }
        47 => {
            let rs = p.from.reg
            let rt = p.reg_to2
            let rb = p.to.reg
            if rt == REG_RSP {
                c.ctxt.diag("illegal destination register: %v\n", p)
            }
            o1 = atomic_ldadd[p.as] | atomic_swp[p.as]
            o1 |= (((rs & 31) as uint32) << 16) | (((rb & 31) as uint32) << 5) | ((rt & 31) as uint32)
        }
        48 => {
            let op = c.opirr(p, p.as)
            if op & SBIT != 0 {
                c.ctxt.diag("can not break addition/subtraction when S bit is set (%v)", p)
            }
            let rt = p.to.reg
            let mutable r = p.reg
            if r == obj::REG_NONE {
                r = rt
            }
            o1 = c.oaddi(p, p.as, c.regoff(&p.from) & 0x000fff, rt, r)
            o2 = c.oaddi(p, p.as, c.regoff(&p.from) & 0xfff000, rt, rt)
        }
        49 => {
            let rt = p.to.reg
            let r = p.reg
            let rf = p.from.reg
            let cf = c.aclass(&p.from)
            let af = (rf >> 5) & 15
            let mutable sz = ARNG_4_S
            if p.as == ASHA512_H or p.as == ASHA512_H2 {
                sz = ARNG_2_D
            }
            if cf == C_ARNG and af != sz as int16 {
                c.ctxt.diag("invalid arrangement: %v", p)
            }
            o1 = c.oprrr(p, p.as, rt, r, rf)
        }
        50 => {
            o1 = c.opirr(p, p.as)
            if p.from.offset & ~(sysarg4(0x7, 0xF, 0xF, 0x7) as int64) != 0 {
                c.ctxt.diag("illegal SYS argument\n%v", p)
            }
            o1 |= p.from.offset as uint32
            if p.to.type == obj::TYPE_REG {
                o1 |= (p.to.reg & 31) as uint32
            } else {
                o1 |= 0x1F
            }
        }
        51 => {
            o1 = c.opirr(p, p.as)
            if p.from.type == obj::TYPE_CONST {
                o1 |= ((p.from.offset & 0xF) << 8) as uint32
            }
        }
        52 => {
            o1 = c.opirr(p, p.as)
            o1 |= ((p.from.offset & 0x7F) << 5) as uint32
        }
        53 => {
            let a = p.as
            let mutable rt = p.to.reg as integer
            if p.to.type == obj::TYPE_NONE {
                rt = REGZERO
            }
            let mutable r = p.reg as integer
            if r == obj::REG_NONE {
                r = rt
            }
            if r == REG_RSP {
                c.ctxt.diag("illegal source register: %v", p)
                break
            }
            let mutable mode = 64
            let mutable v = p.from.offset as uint64
            when p.as is {
                AANDW | AORRW | AEORW | AANDSW | ATSTW => {
                    mode = 32
                }
                ABIC | AORN | AEON | ABICS => {
                    v = ~v
                }
                ABICW | AORNW | AEONW | ABICSW => {
                    v = ~v
                    mode = 32
                }
            }
            o1 = c.opirr(p, a)
            o1 |= bitcon_encode(v, mode) | (((r & 31) as uint32) << 5) | ((rt & 31) as uint32)
        }
        54 => {
            let rt = p.to.reg
            let mutable r = p.reg
            let mutable rf = p.from.reg
            o1 = c.oprrr(p, p.as, obj::REG_NONE, obj::REG_NONE, obj::REG_NONE)
            if o1 & (0x1F << 24) == 0x1E << 24 and o1 & (1 << 11) == 0 {
                (r, rf) = (rf, obj::REG_NONE)
            } else if r == obj::REG_NONE {
                r = rt
            }
            o1 = c.oprrr(p, p.as, rt, r, rf)
        }
        55 => {
            let mutable rf: integer = 0
            o1 = (0xf << 25) | (1 << 21) | (1 << 12)
            rf = c.chipfloat7(assert_as<float>(p.from.val))
            if rf < 0 {
                c.ctxt.diag("invalid floating-point immediate\n%v", p)
            }
            if p.as == AFMOVD {
                o1 |= 1 << 22
            }
            o1 |= (((rf & 0xff) as uint32) << 13) | ((p.to.reg & 31) as uint32)
        }
        56 => {
            let r = p.reg
            let mutable rf = p.from.reg
            if p.from.type == obj::TYPE_FCONST {
                o1 |= 8
                rf = obj::REG_NONE
            }
            o1 |= c.oprrr(p, p.as, obj::REG_NONE, r, rf)
        }
        57 => {
            let mutable cond = p.from.offset as SpecialOperand
            if cond < SPOP_EQ or cond > SPOP_NV {
                c.ctxt.diag("invalid condition\n%v", p)
            } else {
                cond -= SPOP_EQ
            }
            let nzcv = p.to.offset as integer
            if nzcv & ~0xF != 0 {
                c.ctxt.diag("implausible condition\n%v", p)
            }
            if p.get_from3() == nil or p.get_from3().reg < REG_F0 or p.get_from3().reg > REG_F31 {
                c.ctxt.diag("illegal FCCMP\n%v", p)
                break
            }
            o1 = c.oprrr(p, p.as, obj::REG_NONE, p.get_from3().reg, p.reg)
            o1 |= (((cond & 15) as uint32) << 12) | (nzcv as uint32)
        }
        58 => {
            o1 = c.opload(p, p.as)
            o1 |= 0x1F << 16
            o1 |= ((p.from.reg & 31) as uint32) << 5
            if p.as == ALDXP or p.as == ALDXPW or p.as == ALDAXP or p.as == ALDAXPW {
                if p.to.reg as integer == p.to.offset as integer {
                    c.ctxt.diag("constrained unpredictable behavior: %v", p)
                }
                o1 |= ((p.to.offset & 31) as uint32) << 10
            } else {
                o1 |= 0x1F << 10
            }
            o1 |= (p.to.reg & 31) as uint32
        }
        59 => {
            let s = p.reg_to2
            let n = p.to.reg
            let t = p.from.reg
            if is_stlx_rop(p.as) {
                if s == t or (s == n and n != REGSP) {
                    c.ctxt.diag("constrained unpredictable behavior: %v", p)
                }
            } else if is_stx_pop(p.as) {
                let t2 = p.from.offset as int16
                if s == t or s == t2 or (s == n and n != REGSP) {
                    c.ctxt.diag("constrained unpredictable behavior: %v", p)
                }
            }
            if s == REG_RSP {
                c.ctxt.diag("illegal destination register: %v\n", p)
            }
            o1 = c.opstore(p, p.as)
            if p.reg_to2 != obj::REG_NONE {
                o1 |= ((p.reg_to2 & 31) as uint32) << 16
            } else {
                o1 |= 0x1F << 16
            }
            if is_stx_pop(p.as) {
                o1 |= ((p.from.offset & 31) as uint32) << 10
            }
            o1 |= (((p.to.reg & 31) as uint32) << 5) | ((p.from.reg & 31) as uint32)
        }
        60 => {
            let d = c.brdist(p, 12, 21, 0)
            o1 = adr(1, d as uint32, p.to.reg as uint32)
        }
        61 => {
            let d = c.brdist(p, 0, 21, 0)
            o1 = adr(0, d as uint32, p.to.reg as uint32)
        }
        62 => {
            if p.reg == REGTMP {
                c.ctxt.diag("cannot use REGTMP as source: %v\n", p)
            }
            if p.to.reg == REG_RSP and is_add_sop(p.as) {
                c.ctxt.diag("illegal destination register: %v\n", p)
            }
            let mutable lsl0 = LSL0_64
            if is_add_wop(p.as) or is_and_wop(p.as) {
                o1 = c.omovconst(AMOVW, p, &p.from, REGTMP)
                lsl0 = LSL0_32
            } else {
                o1 = c.omovconst(AMOVD, p, &p.from, REGTMP)
            }
            let mutable rt = p.to.reg
            let mutable r = p.reg
            let rf = REGTMP as int16
            if p.to.type == obj::TYPE_NONE {
                rt = REGZERO
            }
            if r == obj::REG_NONE {
                r = rt
            }
            if rt == REGSP or r == REGSP {
                o2 = c.opxrrr(p, p.as, rt, r, rf, false)
                o2 |= lsl0 as uint32
            } else {
                o2 = c.oprrr(p, p.as, rt, r, rf)
            }
        }
        63 => {
            let rt = p.to.reg
            let r = p.reg
            let rf = p.from.reg
            let af = (rf >> 5) & 15
            let at = (rt >> 5) & 15
            let ar = (r >> 5) & 15
            let mutable sz = ARNG_4_S
            if p.as == ASHA512_SU1 {
                sz = ARNG_2_D
            }
            if af != at or af != ar or af != sz as int16 {
                c.ctxt.diag("invalid arrangement: %v", p)
            }
            o1 |= c.oprrr(p, p.as, rt, r, rf)
        }
        64 => {
            if p.from.reg == REGTMP {
                c.ctxt.diag("cannot use REGTMP as source: %v\n", p)
            }
            o1 = adr(1, 0, REGTMP)
            let mutable typ: objabi::RelocType = 0
            if o.size(c.ctxt, p) != 8 {
                o2 = c.opirr(p, AADD) | ((REGTMP & 31) << 5) | (REGTMP & 31)
                o3 = c.olsr12u(p, c.opstr(p, p.as), 0, REGTMP, p.from.reg)
                typ = objabi::R_ADDRARM64
            } else {
                o2 = c.olsr12u(p, c.opstr(p, p.as), 0, REGTMP, p.from.reg)
                typ = c.addr_reloc_type(p)
            }
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: typ, off: c.pc as int32, siz: 8, sym: p.to.sym, add: p.to.offset })
        }
        65 => {
            o1 = adr(1, 0, REGTMP)
            let mutable typ: objabi::RelocType = 0
            if o.size(c.ctxt, p) != 8 {
                o2 = c.opirr(p, AADD) | ((REGTMP & 31) << 5) | (REGTMP & 31)
                o3 = c.olsr12u(p, c.opldr(p, p.as), 0, REGTMP, p.to.reg)
                typ = objabi::R_ADDRARM64
            } else {
                o2 = c.olsr12u(p, c.opldr(p, p.as), 0, REGTMP, p.to.reg)
                typ = c.addr_reloc_type(p)
            }
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: typ, off: c.pc as int32, siz: 8, sym: p.from.sym, add: p.from.offset })
        }
        66 => {
            let mutable rf = p.from.reg
            let rt1 = p.to.reg
            let rt2 = p.to.offset as int16
            if rf == obj::REG_NONE {
                rf = o.param
            }
            if rf == obj::REG_NONE {
                c.ctxt.diag("invalid ldp source: %v\n", p)
            }
            let v = c.regoff(&p.from)
            o1 = c.opldpstp(p, o, v, rf, rt1, rt2, 1)
        }
        67 => {
            let mutable rt = p.to.reg
            let rf1 = p.from.reg
            let rf2 = p.from.offset as int16
            if rt == obj::REG_NONE {
                rt = o.param
            }
            if rt == obj::REG_NONE {
                c.ctxt.diag("invalid stp destination: %v\n", p)
            }
            let v = c.regoff(&p.to)
            o1 = c.opldpstp(p, o, v, rt, rf1, rf2, 0)
        }
        68 => {
            if p.as == AMOVW {
                c.ctxt.diag("invalid load of 32-bit address: %v", p)
            }
            o1 = adr(1, 0, p.to.reg as uint32)
            o2 = c.opirr(p, AADD) | (((p.to.reg & 31) as uint32) << 5) | ((p.to.reg & 31) as uint32)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_ADDRARM64, off: c.pc as int32, siz: 8, sym: p.from.sym, add: p.from.offset })
        }
        69 => {
            o1 = c.opirr(p, AMOVZ)
            o1 |= (p.to.reg & 31) as uint32
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_ARM64_TLS_LE, off: c.pc as int32, siz: 4, sym: p.from.sym })
            if p.from.offset != 0 {
                c.ctxt.diag("invalid offset on MOVW $tlsvar")
            }
        }
        70 => {
            o1 = adr(1, 0, REGTMP)
            o2 = c.olsr12u(p, c.opldr(p, AMOVD), 0, REGTMP, p.to.reg)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_ARM64_TLS_IE, off: c.pc as int32, siz: 8, sym: p.from.sym })
            if p.from.offset != 0 {
                c.ctxt.diag("invalid offset on MOVW $tlsvar")
            }
        }
        71 => {
            o1 = adr(1, 0, REGTMP)
            o2 = c.olsr12u(p, c.opldr(p, AMOVD), 0, REGTMP, p.to.reg)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_ARM64_GOTPCREL, off: c.pc as int32, siz: 8, sym: p.from.sym })
        }
        72 => {
            let af = ((p.from.reg >> 5) & 15) as integer
            let af3 = ((p.reg >> 5) & 15) as integer
            let at = ((p.to.reg >> 5) & 15) as integer
            if af != af3 or af != at {
                c.ctxt.diag("operand mismatch: %v", p)
                break
            }
            let mutable q_1 = 0
            let mutable size = 0
            when af is {
                ARNG_16_B => {
                    q_1 = 1
                    size = 0
                }
                ARNG_2_D => {
                    q_1 = 1
                    size = 3
                }
                ARNG_2_S => {
                    q_1 = 0
                    size = 2
                }
                ARNG_4_H => {
                    q_1 = 0
                    size = 1
                }
                ARNG_4_S => {
                    q_1 = 1
                    size = 2
                }
                ARNG_8_B => {
                    q_1 = 0
                    size = 0
                }
                ARNG_8_H => {
                    q_1 = 1
                    size = 1
                }
                _ => {
                    c.ctxt.diag("invalid arrangement: %v", p)
                }
            }
            when p.as is {
                AVORR | AVAND | AVEOR | AVBIT | AVBSL | AVBIF | AVBIC | AVORN => {
                    if af != ARNG_16_B and af != ARNG_8_B {
                        c.ctxt.diag("invalid arrangement: %v", p)
                    }
                }
                AVFMLA | AVFMLS | AVFCMEQ | AVFCMGE | AVFCMGT | AVFADD | AVFSUB | AVFMUL | AVFDIV | AVFMAX | AVFMAXNM | AVFMAXP | AVFADDP | AVFMIN | AVFMINNM | AVFMINP | AVFMAXNMP | AVFMINNMP => {
                    if af != ARNG_2_D and af != ARNG_2_S and af != ARNG_4_S {
                        c.ctxt.diag("invalid arrangement: %v", p)
                    }
                }
                AVUMAX | AVUMIN | AVUMAXP | AVUMINP | AVMUL | AVMLA | AVMLS | AVSMAX | AVSMIN | AVSMAXP | AVSMINP => {
                    if af == ARNG_2_D {
                        c.ctxt.diag("invalid arrangement: %v", p)
                    }
                }
            }
            when p.as is {
                AVAND | AVEOR | AVBIC | AVORN => {
                    size = 0
                }
                AVBSL => {
                    size = 1
                }
                AVORR | AVBIT | AVBIF => {
                    size = 2
                }
                AVFMLA | AVFMLS | AVFCMEQ | AVFCMGE | AVFCMGT | AVFADD | AVFSUB | AVFMUL | AVFDIV | AVFMAX | AVFMAXNM | AVFMAXP | AVFADDP | AVFMIN | AVFMINNM | AVFMINP | AVFMAXNMP | AVFMINNMP => {
                    if af == ARNG_2_D {
                        size = 1
                    } else {
                        size = 0
                    }
                }
                AVRAX1 => {
                    if af != ARNG_2_D {
                        c.ctxt.diag("invalid arrangement: %v", p)
                    }
                    size = 0
                    q_1 = 0
                }
            }
            o1 = c.oprrr(p, p.as, p.to.reg, p.reg, p.from.reg)
            o1 |= (((q_1 & 1) as uint32) << 30) | (((size & 3) as uint32) << 22)
        }
        73 => {
            let rf = p.from.reg as integer
            let rt = p.to.reg as integer
            let mutable imm5 = 0
            o1 = (7 << 25) | (0xf << 10)
            let index = p.from.index as integer
            when (p.from.reg >> 5) & 15 is {
                ARNG_B => {
                    c.checkindex(p, index, 15)
                    imm5 |= 1
                    imm5 |= index << 1
                }
                ARNG_H => {
                    c.checkindex(p, index, 7)
                    imm5 |= 2
                    imm5 |= index << 2
                }
                ARNG_S => {
                    c.checkindex(p, index, 3)
                    imm5 |= 4
                    imm5 |= index << 3
                }
                ARNG_D => {
                    c.checkindex(p, index, 1)
                    imm5 |= 8
                    imm5 |= index << 4
                    o1 |= 1 << 30
                }
                _ => {
                    c.ctxt.diag("invalid arrangement: %v", p)
                }
            }
            o1 |= (((imm5 & 0x1f) as uint32) << 16) | (((rf & 31) as uint32) << 5) | ((rt & 31) as uint32)
        }
        74 => {
            let mutable rf = p.from.reg
            let rt1 = p.to.reg
            let rt2 = p.to.offset as int16
            if rf == obj::REG_NONE {
                rf = o.param
            }
            if rf == obj::REG_NONE {
                c.ctxt.diag("invalid ldp source: %v", p)
            }
            let v = c.regoff(&p.from)
            o1 = c.oaddi12(p, v, REGTMP, rf)
            o2 = c.opldpstp(p, o, 0, REGTMP, rt1, rt2, 1)
        }
        75 => {
            let mutable rf = p.from.reg
            let rt1 = p.to.reg
            let rt2 = p.to.offset as int16
            if rf == REGTMP {
                c.ctxt.diag("REGTMP used in large offset load: %v", p)
            }
            if rf == obj::REG_NONE {
                rf = o.param
            }
            if rf == obj::REG_NONE {
                c.ctxt.diag("invalid ldp source: %v", p)
            }
            let v = c.regoff(&p.from)
            if v >= -4095 and v <= 4095 {
                c.ctxt.diag("%v: bad type for offset %d (should be add/sub+ldp)", p, v)
            }
            let (hi, lo, err) = split_imm24u_scaled(v, 0)
            if err != nil {
                jump 'loadpairusepool
            }
            if p.pool != nil {
                c.ctxt.diag("%v: unused constant in pool (%v)\n", p, v)
            }
            o1 = c.oaddi(p, AADD, lo, REGTMP, rf)
            o2 = c.oaddi(p, AADD, hi, REGTMP, REGTMP)
            o3 = c.opldpstp(p, o, 0, REGTMP, rt1, rt2, 1)
            break
            label 'loadpairusepool:
            if p.pool == nil {
                c.ctxt.diag("%v: constant is not in pool", p)
            }
            if rf == REGTMP or p.from.reg == REGTMP {
                c.ctxt.diag("REGTMP used in large offset load: %v", p)
            }
            o1 = c.omovlit(AMOVD, p, &p.from, REGTMP)
            o2 = c.opxrrr(p, AADD, REGTMP, rf, REGTMP, false)
            o3 = c.opldpstp(p, o, 0, REGTMP, rt1, rt2, 1)
        }
        76 => {
            let mutable rt = p.to.reg
            let rf1 = p.from.reg
            let rf2 = p.from.offset as int16
            if rf1 == REGTMP or rf2 == REGTMP {
                c.ctxt.diag("cannot use REGTMP as source: %v", p)
            }
            if rt == obj::REG_NONE {
                rt = o.param
            }
            if rt == obj::REG_NONE {
                c.ctxt.diag("invalid stp destination: %v", p)
            }
            let v = c.regoff(&p.to)
            o1 = c.oaddi12(p, v, REGTMP, rt)
            o2 = c.opldpstp(p, o, 0, REGTMP, rf1, rf2, 0)
        }
        77 => {
            let mutable rt = p.to.reg
            let rf1 = p.from.reg
            let rf2 = p.from.offset as int16
            if rt == REGTMP or rf1 == REGTMP or rf2 == REGTMP {
                c.ctxt.diag("REGTMP used in large offset store: %v", p)
            }
            if rt == obj::REG_NONE {
                rt = o.param
            }
            if rt == obj::REG_NONE {
                c.ctxt.diag("invalid stp destination: %v", p)
            }
            let v = c.regoff(&p.to)
            if v >= -4095 and v <= 4095 {
                c.ctxt.diag("%v: bad type for offset %d (should be add/sub+stp)", p, v)
            }
            let (hi, lo, err) = split_imm24u_scaled(v, 0)
            if err != nil {
                jump 'storepairusepool
            }
            if p.pool != nil {
                c.ctxt.diag("%v: unused constant in pool (%v)\n", p, v)
            }
            o1 = c.oaddi(p, AADD, lo, REGTMP, rt)
            o2 = c.oaddi(p, AADD, hi, REGTMP, REGTMP)
            o3 = c.opldpstp(p, o, 0, REGTMP, rf1, rf2, 0)
            break
            label 'storepairusepool:
            if p.pool == nil {
                c.ctxt.diag("%v: constant is not in pool", p)
            }
            if rt == REGTMP or p.from.reg == REGTMP {
                c.ctxt.diag("REGTMP used in large offset store: %v", p)
            }
            o1 = c.omovlit(AMOVD, p, &p.to, REGTMP)
            o2 = c.opxrrr(p, AADD, REGTMP, rt, REGTMP, false)
            o3 = c.opldpstp(p, o, 0, REGTMP, rf1, rf2, 0)
        }
        78 => {
            let rf = p.from.reg as integer
            let rt = p.to.reg as integer
            let mutable imm5 = 0
            o1 = (1 << 30) | (7 << 25) | (7 << 10)
            let index = p.to.index as integer
            when (p.to.reg >> 5) & 15 is {
                ARNG_B => {
                    c.checkindex(p, index, 15)
                    imm5 |= 1
                    imm5 |= index << 1
                }
                ARNG_H => {
                    c.checkindex(p, index, 7)
                    imm5 |= 2
                    imm5 |= index << 2
                }
                ARNG_S => {
                    c.checkindex(p, index, 3)
                    imm5 |= 4
                    imm5 |= index << 3
                }
                ARNG_D => {
                    c.checkindex(p, index, 1)
                    imm5 |= 8
                    imm5 |= index << 4
                }
                _ => {
                    c.ctxt.diag("invalid arrangement: %v", p)
                }
            }
            o1 |= (((imm5 & 0x1f) as uint32) << 16) | (((rf & 31) as uint32) << 5) | ((rt & 31) as uint32)
        }
        79 => {
            let rf = p.from.reg as integer
            let rt = p.to.reg as integer
            o1 = (7 << 25) | (1 << 10)
            let mutable imm5: integer = 0
            let mutable q_1: integer = 0
            let index = p.from.index as integer
            when (p.to.reg >> 5) & 15 is {
                ARNG_16_B => {
                    c.checkindex(p, index, 15)
                    q_1 = 1
                    imm5 = 1
                    imm5 |= index << 1
                }
                ARNG_2_D => {
                    c.checkindex(p, index, 1)
                    q_1 = 1
                    imm5 = 8
                    imm5 |= index << 4
                }
                ARNG_2_S => {
                    c.checkindex(p, index, 3)
                    q_1 = 0
                    imm5 = 4
                    imm5 |= index << 3
                }
                ARNG_4_H => {
                    c.checkindex(p, index, 7)
                    q_1 = 0
                    imm5 = 2
                    imm5 |= index << 2
                }
                ARNG_4_S => {
                    c.checkindex(p, index, 3)
                    q_1 = 1
                    imm5 = 4
                    imm5 |= index << 3
                }
                ARNG_8_B => {
                    c.checkindex(p, index, 15)
                    q_1 = 0
                    imm5 = 1
                    imm5 |= index << 1
                }
                ARNG_8_H => {
                    c.checkindex(p, index, 7)
                    q_1 = 1
                    imm5 = 2
                    imm5 |= index << 2
                }
                _ => {
                    c.ctxt.diag("invalid arrangement: %v", p)
                }
            }
            o1 |= (((q_1 & 1) as uint32) << 30) | (((imm5 & 0x1f) as uint32) << 16)
            o1 |= (((rf & 31) as uint32) << 5) | ((rt & 31) as uint32)
        }
        80 => {
            let rf = p.from.reg as integer
            let rt = p.to.reg as integer
            let mutable imm5 = 0
            let index = p.from.index as integer
            when p.as is {
                AVMOV | AVDUP => {
                    o1 = (1 << 30) | (15 << 25) | (1 << 10)
                    when (p.from.reg >> 5) & 15 is {
                        ARNG_B => {
                            c.checkindex(p, index, 15)
                            imm5 |= 1
                            imm5 |= index << 1
                        }
                        ARNG_H => {
                            c.checkindex(p, index, 7)
                            imm5 |= 2
                            imm5 |= index << 2
                        }
                        ARNG_S => {
                            c.checkindex(p, index, 3)
                            imm5 |= 4
                            imm5 |= index << 3
                        }
                        ARNG_D => {
                            c.checkindex(p, index, 1)
                            imm5 |= 8
                            imm5 |= index << 4
                        }
                        _ => {
                            c.ctxt.diag("invalid arrangement: %v", p)
                        }
                    }
                }
                _ => {
                    c.ctxt.diag("unsupported op %v", p.as)
                }
            }
            o1 |= (((imm5 & 0x1f) as uint32) << 16) | (((rf & 31) as uint32) << 5) | ((rt & 31) as uint32)
        }
        81 => {
            c.checkoffset(p, p.as)
            let rn = p.from.reg
            o1 = c.oprrr(p, p.as, obj::REG_NONE, rn, obj::REG_NONE)
            if o.scond == C_XPOST {
                o1 |= 1 << 23
                if p.from.index == 0 {
                    o1 |= 0x1f << 16
                } else {
                    if is_reg_shift_or_ext(&p.from) {
                        c.ctxt.diag("invalid extended register op: %v\n", p)
                    }
                    o1 |= ((p.from.index & 0x1f) as uint32) << 16
                }
            }
            o1 |= p.to.offset as uint32
            o1 = c.mask_opvldvst(p, o1)
        }
        82 => {
            let rf = p.from.reg as integer
            let rt = p.to.reg as integer
            o1 = (7 << 25) | (3 << 10)
            let mutable imm5: uint32 = 0
            let mutable q_1: uint32 = 0
            when (p.to.reg >> 5) & 15 is {
                ARNG_16_B => {
                    q_1 = 1
                    imm5 = 1
                }
                ARNG_2_D => {
                    q_1 = 1
                    imm5 = 8
                }
                ARNG_2_S => {
                    q_1 = 0
                    imm5 = 4
                }
                ARNG_4_H => {
                    q_1 = 0
                    imm5 = 2
                }
                ARNG_4_S => {
                    q_1 = 1
                    imm5 = 4
                }
                ARNG_8_B => {
                    q_1 = 0
                    imm5 = 1
                }
                ARNG_8_H => {
                    q_1 = 1
                    imm5 = 2
                }
                _ => {
                    c.ctxt.diag("invalid arrangement: %v\n", p)
                }
            }
            o1 |= ((q_1 & 1) << 30) | ((imm5 & 0x1f) << 16)
            o1 |= (((rf & 31) as uint32) << 5) | ((rt & 31) as uint32)
        }
        83 => {
            let af = ((p.from.reg >> 5) & 15) as integer
            let at = ((p.to.reg >> 5) & 15) as integer
            if af != at {
                c.ctxt.diag("invalid arrangement: %v\n", p)
            }
            let mutable q_1: uint32 = 0
            let mutable size: uint32 = 0
            when af is {
                ARNG_8_B => {
                    q_1 = 0
                    size = 0
                }
                ARNG_16_B => {
                    q_1 = 1
                    size = 0
                }
                ARNG_4_H => {
                    q_1 = 0
                    size = 1
                }
                ARNG_8_H => {
                    q_1 = 1
                    size = 1
                }
                ARNG_2_S => {
                    q_1 = 0
                    size = 2
                }
                ARNG_4_S => {
                    q_1 = 1
                    size = 2
                }
                ARNG_2_D => {
                    q_1 = 1
                    size = 3
                }
                _ => {
                    c.ctxt.diag("invalid arrangement: %v\n", p)
                }
            }
            if (p.as == AVMOV or p.as == AVRBIT or p.as == AVCNT) and (af != ARNG_16_B and af != ARNG_8_B) {
                c.ctxt.diag("invalid arrangement: %v", p)
            }
            if p.as == AVREV32 and (af == ARNG_2_S or af == ARNG_4_S) {
                c.ctxt.diag("invalid arrangement: %v", p)
            }
            if p.as == AVREV16 and af != ARNG_8_B and af != ARNG_16_B {
                c.ctxt.diag("invalid arrangement: %v", p)
            }
            if p.as == AVNOT and (af != ARNG_8_B and af != ARNG_16_B) {
                c.ctxt.diag("invalid arrangement: %v", p)
            }
            if (p.as == AVCLS or p.as == AVCLZ) and (af == ARNG_1_D or af == ARNG_2_D) {
                c.ctxt.diag("invalid arrangement: %v", p)
            }
            if p.as == AVFABS or p.as == AVFNEG or p.as == AVFSQRT or p.as == AVFRINTN or p.as == AVFRINTP or p.as == AVFRINTM or p.as == AVFRINTZ or p.as == AVFCVTZS or p.as == AVFCVTZU or p.as == AVSCVTF or p.as == AVUCVTF {
                if af != ARNG_2_S and af != ARNG_4_S and af != ARNG_2_D {
                    c.ctxt.diag("invalid arrangement: %v", p)
                }
                if af == ARNG_2_S or af == ARNG_4_S {
                    size = 0
                } else if af == ARNG_2_D {
                    size = 1
                }
            }
            if p.as == AVRBIT {
                size = 1
            }
            let rt = p.to.reg
            let mutable r = obj::REG_NONE as int16
            let rf = p.from.reg
            if p.as == AVMOV {
                r = rf
            }
            o1 = c.oprrr(p, p.as, rt, rf, r)
            o1 |= ((q_1 & 1) << 30) | ((size & 3) << 22)
        }
        84 => {
            c.checkoffset(p, p.as)
            let r = p.to.reg as integer
            o1 = 3 << 26
            if o.scond == C_XPOST {
                o1 |= 1 << 23
                if p.to.index == 0 {
                    o1 |= 0x1f << 16
                } else {
                    if is_reg_shift_or_ext(&p.to) {
                        c.ctxt.diag("invalid extended register: %v\n", p)
                    }
                    o1 |= ((p.to.index & 31) as uint32) << 16
                }
            }
            o1 |= p.from.offset as uint32
            o1 = c.mask_opvldvst(p, o1)
            o1 |= ((r & 31) as uint32) << 5
        }
        85 => {
            let af = ((p.from.reg >> 5) & 15) as integer
            let mutable q_1 = 0
            let mutable size = 0
            when af is {
                ARNG_8_B => {
                    q_1 = 0
                    size = 0
                }
                ARNG_16_B => {
                    q_1 = 1
                    size = 0
                }
                ARNG_4_H => {
                    q_1 = 0
                    size = 1
                }
                ARNG_8_H => {
                    q_1 = 1
                    size = 1
                }
                ARNG_4_S => {
                    q_1 = 1
                    size = 2
                }
                _ => {
                    c.ctxt.diag("invalid arrangement: %v\n", p)
                }
            }
            when p.as is {
                AVFMAXV | AVFMINV | AVFMAXNMV | AVFMINNMV => {
                    if af != ARNG_4_S {
                        c.ctxt.diag("invalid arrangement: %v\n", p)
                    }
                    size = 0
                }
            }
            o1 = c.oprrr(p, p.as, p.to.reg, p.from.reg, obj::REG_NONE)
            o1 |= (((q_1 & 1) as uint32) << 30) | (((size & 3) as uint32) << 22)
        }
        86 => {
            let at = ((p.to.reg >> 5) & 15) as integer
            let r = p.from.offset as integer
            if r > 255 or r < 0 {
                c.ctxt.diag("immediate constant out of range: %v\n", p)
            }
            let rt = (p.to.reg & 31) as integer
            let mutable q_1 = 0
            when at is {
                ARNG_8_B => {
                    q_1 = 0
                }
                ARNG_16_B => {
                    q_1 = 1
                }
                _ => {
                    c.ctxt.diag("invalid arrangement: %v\n", p)
                }
            }
            o1 = (0xf << 24) | (0xe << 12) | (1 << 10)
            o1 |= (((q_1 & 1) as uint32) << 30) | ((((r >> 5) & 7) as uint32) << 16) | (((r & 0x1f) as uint32) << 5) | ((rt & 31) as uint32)
        }
        87 => {
            let rf1 = p.from.reg
            let rf2 = p.from.offset as int16
            if rf1 == REGTMP or rf2 == REGTMP {
                c.ctxt.diag("cannot use REGTMP as source: %v", p)
            }
            o1 = adr(1, 0, REGTMP)
            o2 = c.opirr(p, AADD) | ((REGTMP & 31) << 5) | (REGTMP & 31)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_ADDRARM64, off: c.pc as int32, siz: 8, sym: p.to.sym, add: p.to.offset })
            o3 = c.opldpstp(p, o, 0, REGTMP, rf1, rf2, 0)
        }
        88 => {
            let rt1 = p.to.reg
            let rt2 = p.to.offset as int16
            o1 = adr(1, 0, REGTMP)
            o2 = c.opirr(p, AADD) | ((REGTMP & 31) << 5) | (REGTMP & 31)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_ADDRARM64, off: c.pc as int32, siz: 8, sym: p.from.sym, add: p.from.offset })
            o3 = c.opldpstp(p, o, 0, REGTMP, rt1, rt2, 1)
        }
        89 => {
            when p.as is {
                AVADD => {
                    o1 = (5 << 28) | (7 << 25) | (7 << 21) | (1 << 15) | (1 << 10)
                }
                AVSUB => {
                    o1 = (7 << 28) | (7 << 25) | (7 << 21) | (1 << 15) | (1 << 10)
                }
                _ => {
                    c.ctxt.diag("bad opcode: %v\n", p)
                    break
                }
            }
            let rf = p.from.reg as integer
            let rt = p.to.reg as integer
            let mutable r = p.reg as integer
            if r == obj::REG_NONE {
                r = rt
            }
            o1 |= (((rf & 31) as uint32) << 16) | (((r & 31) as uint32) << 5) | ((rt & 31) as uint32)
        }
        90 => {
            o1 = 0x0
        }
        91 => {
            let imm = p.from.offset as uint32
            let r = p.from.reg
            let mutable v: uint32 = 0
            let mutable ok: boolean = false
            if p.to.type == obj::TYPE_CONST {
                v = p.to.offset as uint32
                ok = v <= 31
            } else {
                (v, ok) = prfopfield[p.to.offset as SpecialOperand]
            }
            if not ok {
                c.ctxt.diag("illegal prefetch operation:\n%v", p)
            }
            o1 = c.opirr(p, p.as)
            o1 |= (((r & 31) as uint32) << 5) | (((imm >> 3) & 0xfff) << 10) | (v & 31)
        }
        92 => {
            let rf = p.from.reg as integer
            let rt = p.to.reg as integer
            let mutable imm4 = 0
            let mutable imm5 = 0
            o1 = (3 << 29) | (7 << 25) | (1 << 10)
            let index1 = p.to.index as integer
            let index2 = p.from.index as integer
            if (p.to.reg >> 5) & 15 != (p.from.reg >> 5) & 15 {
                c.ctxt.diag("operand mismatch: %v", p)
            }
            when (p.to.reg >> 5) & 15 is {
                ARNG_B => {
                    c.checkindex(p, index1, 15)
                    c.checkindex(p, index2, 15)
                    imm5 |= 1
                    imm5 |= index1 << 1
                    imm4 |= index2
                }
                ARNG_H => {
                    c.checkindex(p, index1, 7)
                    c.checkindex(p, index2, 7)
                    imm5 |= 2
                    imm5 |= index1 << 2
                    imm4 |= index2 << 1
                }
                ARNG_S => {
                    c.checkindex(p, index1, 3)
                    c.checkindex(p, index2, 3)
                    imm5 |= 4
                    imm5 |= index1 << 3
                    imm4 |= index2 << 2
                }
                ARNG_D => {
                    c.checkindex(p, index1, 1)
                    c.checkindex(p, index2, 1)
                    imm5 |= 8
                    imm5 |= index1 << 4
                    imm4 |= index2 << 3
                }
                _ => {
                    c.ctxt.diag("invalid arrangement: %v", p)
                }
            }
            o1 |= (((imm5 & 0x1f) as uint32) << 16) | (((imm4 & 0xf) as uint32) << 11) | (((rf & 31) as uint32) << 5) | ((rt & 31) as uint32)
        }
        93 => {
            let af = ((p.from.reg >> 5) & 15) as uint8
            let at = ((p.to.reg >> 5) & 15) as uint8
            let a = ((p.reg >> 5) & 15) as uint8
            if af != a {
                c.ctxt.diag("invalid arrangement: %v", p)
            }
            let mutable q_1: uint32 = 0
            let mutable size: uint32 = 0
            when p.as is {
                AVPMULL2 | AVSMLAL2 | AVSMLSL2 | AVSMULL2 | AVUMLAL2 | AVUMLSL2 | AVUMULL2 => {
                    q_1 = 1
                }
            }
            when pack(q_1, at, af) is {
                pack(0, ARNG_8_H, ARNG_8_B) | pack(1, ARNG_8_H, ARNG_16_B) => {
                    size = 0
                }
                pack(0, ARNG_4_S, ARNG_4_H) | pack(1, ARNG_4_S, ARNG_8_H) => {
                    size = 1
                }
                pack(0, ARNG_2_D, ARNG_2_S) | pack(1, ARNG_2_D, ARNG_4_S) => {
                    size = 2
                }
                pack(0, ARNG_1_Q, ARNG_1_D) | pack(1, ARNG_1_Q, ARNG_2_D) => {
                    size = 3
                }
                _ => {
                    c.ctxt.diag("operand mismatch: %v\n", p)
                }
            }
            if p.as == AVPMULL or p.as == AVPMULL2 {
                if size != 0 and size != 3 {
                    c.ctxt.diag("invalid arrangement: %v", p)
                }
            } else if size == 3 {
                c.ctxt.diag("invalid arrangement: %v", p)
            }
            o1 = c.oprrr(p, p.as, p.to.reg, p.reg, p.from.reg)
            o1 |= ((q_1 & 1) << 30) | ((size & 3) << 22)
        }
        94 => {
            let af = ((p.get_from3().reg >> 5) & 15) as integer
            let at = ((p.to.reg >> 5) & 15) as integer
            let a = ((p.reg >> 5) & 15) as integer
            let index = p.from.offset as integer
            if af != a or af != at {
                c.ctxt.diag("invalid arrangement: %v", p)
                break
            }
            let mutable q_1: uint32 = 0
            let mutable b: integer = 0
            if af == ARNG_8_B {
                q_1 = 0
                b = 7
            } else if af == ARNG_16_B {
                q_1 = 1
                b = 15
            } else {
                c.ctxt.diag("invalid arrangement, should be B8 or B16: %v", p)
                break
            }
            if index < 0 or index > b {
                c.ctxt.diag("illegal offset: %v", p)
            }
            o1 = c.opirr(p, p.as)
            let rf = (p.get_from3().reg & 31) as integer
            let rt = (p.to.reg & 31) as integer
            let r = (p.reg & 31) as integer
            o1 |= ((q_1 & 1) << 30) | (((r & 31) as uint32) << 16) | (((index & 15) as uint32) << 11) | (((rf & 31) as uint32) << 5) | ((rt & 31) as uint32)
        }
        95 => {
            let mutable at = ((p.to.reg >> 5) & 15) as integer
            let rt = (p.to.reg & 31) as integer
            let mutable af: integer = 0
            let mutable rf: integer = 0
            let mutable shift: integer = 0
            let trunc = p.as == AVXTN or p.as == AVXTN2 or p.as == AVSQXTN or p.as == AVSQXTN2 or p.as == AVSQXTUN or p.as == AVSQXTUN2 or p.as == AVUQXTN or p.as == AVUQXTN2 or p.as == AVFCVTN or p.as == AVFCVTN2
            if trunc {
                af = ((p.from.reg >> 5) & 15) as integer
                rf = (p.from.reg & 31) as integer
                shift = 0
            } else {
                af = ((p.reg >> 5) & 15) as integer
                rf = (p.reg & 31) as integer
                shift = p.from.offset as integer
            }
            let narrow = trunc or p.as == AVSHRN or p.as == AVSHRN2
            if af != at and not narrow {
                c.ctxt.diag("invalid arrangement on op Vn.<T>, Vd.<T>: %v", p)
                at = af
            }
            let mutable q_1: uint32 = 0
            let mutable imax: integer = 0
            let mutable esize: integer = 0
            when at is {
                ARNG_8_B | ARNG_4_H | ARNG_2_S => {
                    q_1 = 0
                }
                ARNG_16_B | ARNG_8_H | ARNG_4_S | ARNG_2_D => {
                    q_1 = 1
                }
                _ => {
                    c.ctxt.diag("invalid arrangement on op Vn.<T>, Vd.<T>: %v", p)
                }
            }
            let mutable atwice = -1
            when at is {
                ARNG_8_B | ARNG_16_B => {
                    imax = 15
                    esize = 8
                    atwice = ARNG_8_H
                }
                ARNG_4_H | ARNG_8_H => {
                    imax = 31
                    esize = 16
                    atwice = ARNG_4_S
                }
                ARNG_2_S | ARNG_4_S => {
                    imax = 63
                    esize = 32
                    atwice = ARNG_2_D
                }
                ARNG_2_D => {
                    imax = 127
                    esize = 64
                }
            }
            if narrow {
                let mutable want_q = 0 as uint32
                if p.as == AVXTN2 or p.as == AVSQXTN2 or p.as == AVSQXTUN2 or p.as == AVUQXTN2 or p.as == AVFCVTN2 or p.as == AVSHRN2 {
                    want_q = 1
                }
                if q_1 != want_q or atwice != af {
                    c.ctxt.diag("invalid arrangement on op: %v", p)
                }
            }
            o1 = c.opirr(p, p.as)
            if trunc and p.as != AVFCVTN and p.as != AVFCVTN2 {
                let size = (esize >> 4) as uint32
                o1 |= size << 22
            }
            when p.as is {
                AVUSHR | AVSRI | AVUSRA | AVSSHR | AVSRSHR | AVSHRN | AVSHRN2 => {
                    let imm = esize * 2 - shift
                    if imm < esize or imm > imax {
                        c.ctxt.diag("shift out of range: %v", p)
                    }
                    o1 |= ((imm & 0x7f) as uint32) << 16
                }
                AVSHL | AVSLI | AVSQSHL | AVUQSHL => {
                    let imm = esize + shift
                    if imm > imax {
                        c.ctxt.diag("shift out of range: %v", p)
                    }
                    o1 |= ((imm & 0x7f) as uint32) << 16
                }
            }
            o1 |= ((q_1 & 1) << 30) | (((rf & 31) as uint32) << 5) | ((rt & 31) as uint32)
        }
        96 => {
            let af = ((p.from.reg >> 5) & 15) as integer
            let rt = (p.from.reg & 31) as integer
            let rf = (p.to.reg & 31) as integer
            let mutable r = (p.to.index & 31) as integer
            let index = p.from.index as integer
            let offset = c.regoff(&p.to)
            if o.scond == C_XPOST {
                if p.to.index != 0 and offset != 0 {
                    c.ctxt.diag("invalid offset: %v", p)
                }
                if p.to.index == 0 and offset == 0 {
                    c.ctxt.diag("invalid offset: %v", p)
                }
            }
            if offset != 0 {
                r = 31
            }
            let mutable q_1: integer = 0
            let mutable s_1: integer = 0
            let mutable size: integer = 0
            let mutable opcode: uint32 = 0
            when af is {
                ARNG_B => {
                    c.checkindex(p, index, 15)
                    if o.scond == C_XPOST and offset != 0 and offset != 1 {
                        c.ctxt.diag("invalid offset: %v", p)
                    }
                    q_1 = index >> 3
                    s_1 = (index >> 2) & 1
                    size = index & 3
                    opcode = 0
                }
                ARNG_H => {
                    c.checkindex(p, index, 7)
                    if o.scond == C_XPOST and offset != 0 and offset != 2 {
                        c.ctxt.diag("invalid offset: %v", p)
                    }
                    q_1 = index >> 2
                    s_1 = (index >> 1) & 1
                    size = (index & 1) << 1
                    opcode = 2
                }
                ARNG_S => {
                    c.checkindex(p, index, 3)
                    if o.scond == C_XPOST and offset != 0 and offset != 4 {
                        c.ctxt.diag("invalid offset: %v", p)
                    }
                    q_1 = index >> 1
                    s_1 = index & 1
                    size = 0
                    opcode = 4
                }
                ARNG_D => {
                    c.checkindex(p, index, 1)
                    if o.scond == C_XPOST and offset != 0 and offset != 8 {
                        c.ctxt.diag("invalid offset: %v", p)
                    }
                    q_1 = index
                    s_1 = 0
                    size = 1
                    opcode = 4
                }
                _ => {
                    c.ctxt.diag("invalid arrangement: %v", p)
                }
            }
            if o.scond == C_XPOST {
                o1 |= 27 << 23
            } else {
                o1 |= 26 << 23
            }
            o1 |= (((q_1 & 1) as uint32) << 30) | (((r & 31) as uint32) << 16) | ((opcode & 7) << 13) | (((s_1 & 1) as uint32) << 12) | (((size & 3) as uint32) << 10) | (((rf & 31) as uint32) << 5) | ((rt & 31) as uint32)
        }
        97 => {
            let at = ((p.to.reg >> 5) & 15) as integer
            let rt = (p.to.reg & 31) as integer
            let rf = (p.from.reg & 31) as integer
            let mutable r = (p.from.index & 31) as integer
            let index = p.to.index as integer
            let offset = c.regoff(&p.from)
            if o.scond == C_XPOST {
                if p.from.index != 0 and offset != 0 {
                    c.ctxt.diag("invalid offset: %v", p)
                }
                if p.from.index == 0 and offset == 0 {
                    c.ctxt.diag("invalid offset: %v", p)
                }
            }
            if offset != 0 {
                r = 31
            }
            let mutable q_1 = 0
            let mutable s_1 = 0
            let mutable size = 0
            let mutable opcode: uint32 = 0
            when at is {
                ARNG_B => {
                    c.checkindex(p, index, 15)
                    if o.scond == C_XPOST and offset != 0 and offset != 1 {
                        c.ctxt.diag("invalid offset: %v", p)
                    }
                    q_1 = index >> 3
                    s_1 = (index >> 2) & 1
                    size = index & 3
                    opcode = 0
                }
                ARNG_H => {
                    c.checkindex(p, index, 7)
                    if o.scond == C_XPOST and offset != 0 and offset != 2 {
                        c.ctxt.diag("invalid offset: %v", p)
                    }
                    q_1 = index >> 2
                    s_1 = (index >> 1) & 1
                    size = (index & 1) << 1
                    opcode = 2
                }
                ARNG_S => {
                    c.checkindex(p, index, 3)
                    if o.scond == C_XPOST and offset != 0 and offset != 4 {
                        c.ctxt.diag("invalid offset: %v", p)
                    }
                    q_1 = index >> 1
                    s_1 = index & 1
                    size = 0
                    opcode = 4
                }
                ARNG_D => {
                    c.checkindex(p, index, 1)
                    if o.scond == C_XPOST and offset != 0 and offset != 8 {
                        c.ctxt.diag("invalid offset: %v", p)
                    }
                    q_1 = index
                    s_1 = 0
                    size = 1
                    opcode = 4
                }
                _ => {
                    c.ctxt.diag("invalid arrangement: %v", p)
                }
            }
            if o.scond == C_XPOST {
                o1 |= 110 << 21
            } else {
                o1 |= 106 << 21
            }
            o1 |= (((q_1 & 1) as uint32) << 30) | (((r & 31) as uint32) << 16) | ((opcode & 7) << 13) | (((s_1 & 1) as uint32) << 12) | (((size & 3) as uint32) << 10) | (((rf & 31) as uint32) << 5) | ((rt & 31) as uint32)
        }
        98 => {
            let rt = p.to.reg
            let rf = p.from.reg
            if is_reg_shift_or_ext(&p.from) {
                c.check_shift_amount(p, &p.from)
                o1 = c.opldrr(p, p.as, rt, rf, obj::REG_NONE, true)
                o1 |= c.enc_reg_shift_or_ext(p, &p.from, p.from.index)
            } else {
                o1 = c.opldrr(p, p.as, rt, rf, obj::REG_NONE, false)
                o1 |= ((p.from.index & 31) as uint32) << 16
            }
        }
        99 => {
            let rt = p.to.reg
            let rf = p.from.reg
            if is_reg_shift_or_ext(&p.to) {
                c.check_shift_amount(p, &p.to)
                o1 = c.opstrr(p, p.as, rf, rt, obj::REG_NONE, true)
                o1 |= c.enc_reg_shift_or_ext(p, &p.to, p.to.index)
            } else {
                o1 = c.opstrr(p, p.as, rf, rt, obj::REG_NONE, false)
                o1 |= ((p.to.index & 31) as uint32) << 16
            }
        }
        100 => {
            let af = ((p.from.reg >> 5) & 15) as integer
            let at = ((p.to.reg >> 5) & 15) as integer
            if af != at {
                c.ctxt.diag("invalid arrangement: %v\n", p)
            }
            let mutable q: uint32 = 0
            let mutable len: uint32 = 0
            when af is {
                ARNG_8_B => {
                    q = 0
                }
                ARNG_16_B => {
                    q = 1
                }
                _ => {
                    c.ctxt.diag("invalid arrangement: %v", p)
                }
            }
            let rf = p.from.reg as integer
            let rt = p.to.reg as integer
            let offset = p.get_from3().offset as integer
            let opcode = (offset >> 12) & 15
            when opcode is {
                0x7 => {
                    len = 0
                }
                0xa => {
                    len = 1
                }
                0x6 => {
                    len = 2
                }
                0x2 => {
                    len = 3
                }
                _ => {
                    c.ctxt.diag("invalid register numbers in ARM64 register list: %v", p)
                }
            }
            let mutable op: uint32 = 0
            when p.as is {
                AVTBL => {
                    op = 0
                }
                AVTBX => {
                    op = 1
                }
            }
            o1 = (q << 30) | (0xe << 24) | (len << 13) | (op << 12)
            o1 |= (((rf & 31) as uint32) << 16) | (((offset & 31) as uint32) << 5) | ((rt & 31) as uint32)
        }
        102 => {
            o1 = c.opirr(p, p.as)
            let mutable rf = p.reg
            let mutable af = ((p.reg >> 5) & 15) as uint8
            let at = ((p.to.reg >> 5) & 15) as uint8
            let mutable shift = p.from.offset as integer
            if p.as == AVUXTL or p.as == AVUXTL2 or p.as == AVSXTL or p.as == AVSXTL2 or p.as == AVFCVTL or p.as == AVFCVTL2 {
                rf = p.from.reg
                af = ((p.from.reg >> 5) & 15) as uint8
                shift = 0
            }
            let mutable q_1: uint32 = 0
            if p.as == AVUXTL2 or p.as == AVSXTL2 or p.as == AVUSHLL2 or p.as == AVSSHLL2 or p.as == AVFCVTL2 {
                q_1 = 1
            }
            if p.as == AVFCVTL or p.as == AVFCVTL2 {
                if (af != ARNG_2_S and af != ARNG_4_S) or at != ARNG_2_D {
                    c.ctxt.diag("operand mismatch: %v\n", p)
                }
                o1 |= (q_1 << 30) | (((rf & 31) as uint32) << 5) | ((p.to.reg & 31) as uint32)
                break
            }
            let mutable immh: uint8 = 0
            let mutable width: uint8 = 0
            when pack(q_1, af, at) is {
                pack(0, ARNG_8_B, ARNG_8_H) => {
                    (immh, width) = (1, 8)
                }
                pack(1, ARNG_16_B, ARNG_8_H) => {
                    (immh, width) = (1, 8)
                }
                pack(0, ARNG_4_H, ARNG_4_S) => {
                    (immh, width) = (2, 16)
                }
                pack(1, ARNG_8_H, ARNG_4_S) => {
                    (immh, width) = (2, 16)
                }
                pack(0, ARNG_2_S, ARNG_2_D) => {
                    (immh, width) = (4, 32)
                }
                pack(1, ARNG_4_S, ARNG_2_D) => {
                    (immh, width) = (4, 32)
                }
                _ => {
                    c.ctxt.diag("operand mismatch: %v\n", p)
                }
            }
            if not (0 <= shift and shift <= (width - 1) as integer) {
                c.ctxt.diag("shift amount out of range: %v\n", p)
            }
            o1 |= (q_1 << 30) | ((immh as uint32) << 19) | ((shift as uint32) << 16) | (((rf & 31) as uint32) << 5) | ((p.to.reg & 31) as uint32)
        }
        103 => {
            let ta = (p.from.reg >> 5) & 15
            let tm = (p.reg >> 5) & 15
            let td = (p.to.reg >> 5) & 15
            let tn = (p.get_from3().reg >> 5) & 15
            if ta != tm or ta != tn or ta != td or ta != ARNG_16_B {
                c.ctxt.diag("invalid arrangement: %v", p)
                break
            }
            o1 = c.oprrrr(p, p.as, p.to.reg, p.get_from3().reg, p.reg, p.from.reg)
        }
        104 => {
            let af = (p.get_from3().reg >> 5) & 15
            let at = (p.to.reg >> 5) & 15
            let a = (p.reg >> 5) & 15
            let index = p.from.offset as integer
            if af != a or af != at {
                c.ctxt.diag("invalid arrangement: %v", p)
                break
            }
            if af != ARNG_2_D {
                c.ctxt.diag("invalid arrangement, should be D2: %v", p)
                break
            }
            if index < 0 or index > 63 {
                c.ctxt.diag("illegal offset: %v", p)
            }
            o1 = c.opirr(p, p.as)
            let rf = p.get_from3().reg & 31
            let rt = p.to.reg & 31
            let r = p.reg & 31
            o1 |= (((r & 31) as uint32) << 16) | (((index & 63) as uint32) << 10) | (((rf & 31) as uint32) << 5) | ((rt & 31) as uint32)
        }
        105 => {
            let af = ((p.from.reg >> 5) & 15) as uint8
            let at = ((p.to.reg >> 5) & 15) as uint8
            let a = ((p.reg >> 5) & 15) as uint8
            if at != a {
                c.ctxt.diag("invalid arrangement: %v", p)
                break
            }
            let mutable q_1: uint32 = 0
            let mutable size: uint32 = 0
            if p.as == AVUADDW2 {
                q_1 = 1
            }
            when pack(q_1, at, af) is {
                pack(0, ARNG_8_H, ARNG_8_B) | pack(1, ARNG_8_H, ARNG_16_B) => {
                    size = 0
                }
                pack(0, ARNG_4_S, ARNG_4_H) | pack(1, ARNG_4_S, ARNG_8_H) => {
                    size = 1
                }
                pack(0, ARNG_2_D, ARNG_2_S) | pack(1, ARNG_2_D, ARNG_4_S) => {
                    size = 2
                }
                _ => {
                    c.ctxt.diag("operand mismatch: %v\n", p)
                }
            }
            o1 = c.oprrr(p, p.as, p.to.reg, p.reg, p.from.reg)
            o1 |= ((q_1 & 1) << 30) | ((size & 3) << 22)
        }
        106 => {
            let rs = p.from.reg
            let rt = p.get_to2().reg
            let rb = p.to.reg
            let rs1 = p.from.offset as int16
            let rt1 = p.get_to2().offset as int16
            let (enc, ok) = atomic_casp[p.as]
            if not ok {
                c.ctxt.diag("invalid CASP-like atomic instructions: %v\n", p)
            }
            when {
                rs & 1 != 0 => {
                    c.ctxt.diag("source register pair must start from even register: %v\n", p)
                    break
                }
                rt & 1 != 0 => {
                    c.ctxt.diag("destination register pair must start from even register: %v\n", p)
                    break
                }
                rs != rs1 - 1 => {
                    c.ctxt.diag("source register pair must be contiguous: %v\n", p)
                    break
                }
                rt != rt1 - 1 => {
                    c.ctxt.diag("destination register pair must be contiguous: %v\n", p)
                    break
                }
            }
            if rt == REG_RSP {
                c.ctxt.diag("illegal destination register: %v\n", p)
            }
            o1 |= enc | (((rs & 31) as uint32) << 16) | (((rb & 31) as uint32) << 5) | ((rt & 31) as uint32)
        }
        107 => {
            let (op, ok) = sys_inst_fields[p.from.offset as SpecialOperand]
            if not ok or (p.as == ATLBI and op.cn != 8) or (p.as == ADC and op.cn != 7) {
                c.ctxt.diag("illegal argument: %v\n", p)
                break
            }
            o1 = c.opirr(p, p.as)
            if op.has_operand2 {
                if p.to.reg == obj::REG_NONE {
                    c.ctxt.diag("missing register at operand 2: %v\n", p)
                }
                o1 |= (p.to.reg & 0x1F) as uint32
            } else {
                if p.to.reg != obj::REG_NONE or p.reg != obj::REG_NONE {
                    c.ctxt.diag("extraneous register at operand 2: %v\n", p)
                }
                o1 |= 0x1F as uint32
            }
            o1 |= sysarg4(op.op1 as integer, op.cn as integer, op.cm as integer, op.op2 as integer) as uint32
        }
        108 => {
            o1 = syshint(32)
            if p.from.type != obj::TYPE_SPECIAL {
                c.ctxt.diag("missing operand: %v\n", p)
                break
            }
            when p.from.offset as SpecialOperand is {
                SPOP_C => {
                    o1 |= 1 << 6
                }
                SPOP_J => {
                    o1 |= 2 << 6
                }
                SPOP_JC => {
                    o1 |= 3 << 6
                }
                _ => {
                    c.ctxt.diag("illegal argument: %v\n", p)
                    break
                }
            }
        }
        109 => {
            if not (p.from.type == obj::TYPE_CONST and p.from.offset == 0) and not (p.from.type == obj::TYPE_FCONST and assert_as<float>(p.from.val) == 0.0) {
                c.ctxt.diag("expected a constant zero immediate operand: %v\n", p)
            }
            let an = ((p.reg >> 5) & 15) as integer
            let ad = ((p.to.reg >> 5) & 15) as integer
            if an != ad {
                c.ctxt.diag("operand mismatch: %v", p)
                break
            }
            let mutable q_1: uint32 = 0
            let mutable size: uint32 = 0
            if p.from.type == obj::TYPE_FCONST {
                when an is {
                    ARNG_2_D => {
                        q_1 = 1
                        size = 1
                    }
                    ARNG_2_S => {
                        q_1 = 0
                        size = 0
                    }
                    ARNG_4_S => {
                        q_1 = 1
                        size = 0
                    }
                    _ => {
                        c.ctxt.diag("invalid arrangement: %v", p)
                    }
                }
            } else {
                when an is {
                    ARNG_16_B => {
                        q_1 = 1
                        size = 0
                    }
                    ARNG_2_D => {
                        q_1 = 1
                        size = 3
                    }
                    ARNG_2_S => {
                        q_1 = 0
                        size = 2
                    }
                    ARNG_4_H => {
                        q_1 = 0
                        size = 1
                    }
                    ARNG_4_S => {
                        q_1 = 1
                        size = 2
                    }
                    ARNG_8_B => {
                        q_1 = 0
                        size = 0
                    }
                    ARNG_8_H => {
                        q_1 = 1
                        size = 1
                    }
                    _ => {
                        c.ctxt.diag("invalid arrangement: %v", p)
                    }
                }
            }
            o1 = c.opirr(p, p.as)
            let rd = (p.to.reg & 31) as uint32
            let rn = (p.reg & 31) as uint32
            o1 |= (q_1 << 30) | (size << 22) | (rn << 5) | rd
        }
        110 => {
            let rn = p.from.reg
            let rm = p.reg
            let mutable operation: uint32 = 0
            let mutable ok: boolean = false
            if p.to.type == obj::TYPE_CONST {
                operation = p.to.offset as uint32
                if operation > 63 {
                    c.ctxt.diag("range prefetch immediate must be 0 to 63: %v", p)
                }
            } else {
                (operation, ok) = rprfopfield[p.to.offset as SpecialOperand]
                if not ok {
                    c.ctxt.diag("illegal range prefetch operand, expected PLDKEEP, PSTKEEP, PLDSTRM or PSTSTRM: %v", p)
                }
            }
            let option2 = (operation & (1 << 5)) << 10
            let option0 = (operation & (1 << 4)) << 9
            let s = (operation & (1 << 3)) << 9
            let rt = operation & 0x7
            let encoded_operation = option2 | option0 | s | rt
            o1 = c.opirr(p, p.as)
            o1 |= (((rm & 31) as uint32) << 16) | (((rn & 31) as uint32) << 5) | (encoded_operation as uint32)
        }
        127 => {
            let mutable matched = false
            let group_idx = (p.as - ASVESTART - 1) as integer
            if group_idx >= 0 and group_idx < insts.length() {
                for inst in insts[group_idx] {
                    {
                        let (bin, ok) = inst.try_encode(p)
                        if ok {
                            o1 = bin
                            matched = true
                            break
                        }
                    }
                }
            }
            if not matched {
                c.ctxt.diag("illegal combination from SVE: %v", p)
            }
        }
        _ => {
            c.ctxt.diag("%v: unknown asm %d", p, o.type_)
        }
    }
    out[0] = o1
    out[1] = o2
    out[2] = o3
    out[3] = o4
    out[4] = o5
    return o.size(c.ctxt, p) / 4
}

function (mutable c: &Ctxt7).addr_reloc_type(p: &obj::Prog) -> objabi::RelocType {
    when movesize(p.as) is {
        0 => {
            return objabi::R_ARM64_PCREL_LDST8
        }
        1 => {
            return objabi::R_ARM64_PCREL_LDST16
        }
        2 => {
            return objabi::R_ARM64_PCREL_LDST32
        }
        3 => {
            return objabi::R_ARM64_PCREL_LDST64
        }
        _ => {
            c.ctxt.diag("use R_ADDRARM64 relocation type for: %v\n", p)
        }
    }
    return -1
}

// basic Rm op Rn -> Rd (using shifted register with 0)
// also op Rn -> Rt
// also Rm*Rn op Ra -> Rd
// also Vm op Vn -> Vd
function (mutable c: &Ctxt7).oprrr(p: &obj::Prog, a: obj::As, rd: int16, rn: int16, rm: int16) -> uint32 {
    let mutable op: uint32 = 0
    when a is {
        AADC => {
            op = S64 | (0 << 30) | (0 << 29) | (0xd0 << 21) | (0 << 10)
        }
        AADCW => {
            op = S32 | (0 << 30) | (0 << 29) | (0xd0 << 21) | (0 << 10)
        }
        AADCS => {
            op = S64 | (0 << 30) | (1 << 29) | (0xd0 << 21) | (0 << 10)
        }
        AADCSW => {
            op = S32 | (0 << 30) | (1 << 29) | (0xd0 << 21) | (0 << 10)
        }
        ANGC | ASBC => {
            op = S64 | (1 << 30) | (0 << 29) | (0xd0 << 21) | (0 << 10)
        }
        ANGCS | ASBCS => {
            op = S64 | (1 << 30) | (1 << 29) | (0xd0 << 21) | (0 << 10)
        }
        ANGCW | ASBCW => {
            op = S32 | (1 << 30) | (0 << 29) | (0xd0 << 21) | (0 << 10)
        }
        ANGCSW | ASBCSW => {
            op = S32 | (1 << 30) | (1 << 29) | (0xd0 << 21) | (0 << 10)
        }
        AADD => {
            op = S64 | (0 << 30) | (0 << 29) | (0x0b << 24) | (0 << 22) | (0 << 21) | (0 << 10)
        }
        AADDW => {
            op = S32 | (0 << 30) | (0 << 29) | (0x0b << 24) | (0 << 22) | (0 << 21) | (0 << 10)
        }
        ACMN | AADDS => {
            op = S64 | (0 << 30) | (1 << 29) | (0x0b << 24) | (0 << 22) | (0 << 21) | (0 << 10)
        }
        ACMNW | AADDSW => {
            op = S32 | (0 << 30) | (1 << 29) | (0x0b << 24) | (0 << 22) | (0 << 21) | (0 << 10)
        }
        ASUB => {
            op = S64 | (1 << 30) | (0 << 29) | (0x0b << 24) | (0 << 22) | (0 << 21) | (0 << 10)
        }
        ASUBW => {
            op = S32 | (1 << 30) | (0 << 29) | (0x0b << 24) | (0 << 22) | (0 << 21) | (0 << 10)
        }
        ACMP | ASUBS => {
            op = S64 | (1 << 30) | (1 << 29) | (0x0b << 24) | (0 << 22) | (0 << 21) | (0 << 10)
        }
        ACMPW | ASUBSW => {
            op = S32 | (1 << 30) | (1 << 29) | (0x0b << 24) | (0 << 22) | (0 << 21) | (0 << 10)
        }
        AAND => {
            op = S64 | (0 << 29) | (0xA << 24)
        }
        AANDW => {
            op = S32 | (0 << 29) | (0xA << 24)
        }
        AMOVD | AORR => {
            op = S64 | (1 << 29) | (0xA << 24)
        }
        AMOVWU | AORRW => {
            op = S32 | (1 << 29) | (0xA << 24)
        }
        AEOR => {
            op = S64 | (2 << 29) | (0xA << 24)
        }
        AEORW => {
            op = S32 | (2 << 29) | (0xA << 24)
        }
        AANDS | ATST => {
            op = S64 | (3 << 29) | (0xA << 24)
        }
        AANDSW | ATSTW => {
            op = S32 | (3 << 29) | (0xA << 24)
        }
        ABIC => {
            op = S64 | (0 << 29) | (0xA << 24) | (1 << 21)
        }
        ABICW => {
            op = S32 | (0 << 29) | (0xA << 24) | (1 << 21)
        }
        ABICS => {
            op = S64 | (3 << 29) | (0xA << 24) | (1 << 21)
        }
        ABICSW => {
            op = S32 | (3 << 29) | (0xA << 24) | (1 << 21)
        }
        AEON => {
            op = S64 | (2 << 29) | (0xA << 24) | (1 << 21)
        }
        AEONW => {
            op = S32 | (2 << 29) | (0xA << 24) | (1 << 21)
        }
        AMVN | AORN => {
            op = S64 | (1 << 29) | (0xA << 24) | (1 << 21)
        }
        AMVNW | AORNW => {
            op = S32 | (1 << 29) | (0xA << 24) | (1 << 21)
        }
        AASR => {
            op = S64 | opdp2(10)
        }
        AASRW => {
            op = S32 | opdp2(10)
        }
        ALSL => {
            op = S64 | opdp2(8)
        }
        ALSLW => {
            op = S32 | opdp2(8)
        }
        ALSR => {
            op = S64 | opdp2(9)
        }
        ALSRW => {
            op = S32 | opdp2(9)
        }
        AROR => {
            op = S64 | opdp2(11)
        }
        ARORW => {
            op = S32 | opdp2(11)
        }
        ACCMN => {
            op = S64 | (0 << 30) | (1 << 29) | (0xD2 << 21) | (0 << 11) | (0 << 10) | (0 << 4)
        }
        ACCMNW => {
            op = S32 | (0 << 30) | (1 << 29) | (0xD2 << 21) | (0 << 11) | (0 << 10) | (0 << 4)
        }
        ACCMP => {
            op = S64 | (1 << 30) | (1 << 29) | (0xD2 << 21) | (0 << 11) | (0 << 10) | (0 << 4)
        }
        ACCMPW => {
            op = S32 | (1 << 30) | (1 << 29) | (0xD2 << 21) | (0 << 11) | (0 << 10) | (0 << 4)
        }
        ACRC32_B => {
            op = S32 | opdp2(16)
        }
        ACRC32_H => {
            op = S32 | opdp2(17)
        }
        ACRC32_W => {
            op = S32 | opdp2(18)
        }
        ACRC32_X => {
            op = S64 | opdp2(19)
        }
        ACRC32_CB => {
            op = S32 | opdp2(20)
        }
        ACRC32_CH => {
            op = S32 | opdp2(21)
        }
        ACRC32_CW => {
            op = S32 | opdp2(22)
        }
        ACRC32_CX => {
            op = S64 | opdp2(23)
        }
        ACSEL => {
            op = S64 | (0 << 30) | (0 << 29) | (0xD4 << 21) | (0 << 11) | (0 << 10)
        }
        ACSELW => {
            op = S32 | (0 << 30) | (0 << 29) | (0xD4 << 21) | (0 << 11) | (0 << 10)
        }
        ACSET => {
            op = S64 | (0 << 30) | (0 << 29) | (0xD4 << 21) | (0 << 11) | (1 << 10)
        }
        ACSETW => {
            op = S32 | (0 << 30) | (0 << 29) | (0xD4 << 21) | (0 << 11) | (1 << 10)
        }
        ACSETM => {
            op = S64 | (1 << 30) | (0 << 29) | (0xD4 << 21) | (0 << 11) | (0 << 10)
        }
        ACSETMW => {
            op = S32 | (1 << 30) | (0 << 29) | (0xD4 << 21) | (0 << 11) | (0 << 10)
        }
        ACINC | ACSINC => {
            op = S64 | (0 << 30) | (0 << 29) | (0xD4 << 21) | (0 << 11) | (1 << 10)
        }
        ACINCW | ACSINCW => {
            op = S32 | (0 << 30) | (0 << 29) | (0xD4 << 21) | (0 << 11) | (1 << 10)
        }
        ACINV | ACSINV => {
            op = S64 | (1 << 30) | (0 << 29) | (0xD4 << 21) | (0 << 11) | (0 << 10)
        }
        ACINVW | ACSINVW => {
            op = S32 | (1 << 30) | (0 << 29) | (0xD4 << 21) | (0 << 11) | (0 << 10)
        }
        ACNEG | ACSNEG => {
            op = S64 | (1 << 30) | (0 << 29) | (0xD4 << 21) | (0 << 11) | (1 << 10)
        }
        ACNEGW | ACSNEGW => {
            op = S32 | (1 << 30) | (0 << 29) | (0xD4 << 21) | (0 << 11) | (1 << 10)
        }
        AMUL | AMADD => {
            op = S64 | (0 << 29) | (0x1B << 24) | (0 << 21) | (0 << 15)
        }
        AMULW | AMADDW => {
            op = S32 | (0 << 29) | (0x1B << 24) | (0 << 21) | (0 << 15)
        }
        AMNEG | AMSUB => {
            op = S64 | (0 << 29) | (0x1B << 24) | (0 << 21) | (1 << 15)
        }
        AMNEGW | AMSUBW => {
            op = S32 | (0 << 29) | (0x1B << 24) | (0 << 21) | (1 << 15)
        }
        AMRS => {
            op = sysop(1, 2, 0, 0, 0, 0, 0)
        }
        AMSR => {
            op = sysop(0, 2, 0, 0, 0, 0, 0)
        }
        ANEG => {
            op = S64 | (1 << 30) | (0 << 29) | (0xB << 24) | (0 << 21)
        }
        ANEGW => {
            op = S32 | (1 << 30) | (0 << 29) | (0xB << 24) | (0 << 21)
        }
        ANEGS => {
            op = S64 | (1 << 30) | (1 << 29) | (0xB << 24) | (0 << 21)
        }
        ANEGSW => {
            op = S32 | (1 << 30) | (1 << 29) | (0xB << 24) | (0 << 21)
        }
        AREM | ASDIV => {
            op = S64 | opdp2(3)
        }
        AREMW | ASDIVW => {
            op = S32 | opdp2(3)
        }
        ASMULL | ASMADDL => {
            op = opdp3(1, 0, 1, 0)
        }
        ASMNEGL | ASMSUBL => {
            op = opdp3(1, 0, 1, 1)
        }
        ASMULH => {
            op = opdp3(1, 0, 2, 0)
        }
        AUMULL | AUMADDL => {
            op = opdp3(1, 0, 5, 0)
        }
        AUMNEGL | AUMSUBL => {
            op = opdp3(1, 0, 5, 1)
        }
        AUMULH => {
            op = opdp3(1, 0, 6, 0)
        }
        AUREM | AUDIV => {
            op = S64 | opdp2(2)
        }
        AUREMW | AUDIVW => {
            op = S32 | opdp2(2)
        }
        AAESE => {
            op = (0x4E << 24) | (2 << 20) | (8 << 16) | (4 << 12) | (2 << 10)
        }
        AAESD => {
            op = (0x4E << 24) | (2 << 20) | (8 << 16) | (5 << 12) | (2 << 10)
        }
        AAESMC => {
            op = (0x4E << 24) | (2 << 20) | (8 << 16) | (6 << 12) | (2 << 10)
        }
        AAESIMC => {
            op = (0x4E << 24) | (2 << 20) | (8 << 16) | (7 << 12) | (2 << 10)
        }
        ASHA1_C => {
            op = (0x5E << 24) | (0 << 12)
        }
        ASHA1_P => {
            op = (0x5E << 24) | (1 << 12)
        }
        ASHA1_M => {
            op = (0x5E << 24) | (2 << 12)
        }
        ASHA1_SU0 => {
            op = (0x5E << 24) | (3 << 12)
        }
        ASHA256_H => {
            op = (0x5E << 24) | (4 << 12)
        }
        ASHA256_H2 => {
            op = (0x5E << 24) | (5 << 12)
        }
        ASHA256_SU1 => {
            op = (0x5E << 24) | (6 << 12)
        }
        ASHA1_H => {
            op = (0x5E << 24) | (2 << 20) | (8 << 16) | (0 << 12) | (2 << 10)
        }
        ASHA1_SU1 => {
            op = (0x5E << 24) | (2 << 20) | (8 << 16) | (1 << 12) | (2 << 10)
        }
        ASHA256_SU0 => {
            op = (0x5E << 24) | (2 << 20) | (8 << 16) | (2 << 12) | (2 << 10)
        }
        ASHA512_H => {
            op = (0xCE << 24) | (3 << 21) | (8 << 12)
        }
        ASHA512_H2 => {
            op = (0xCE << 24) | (3 << 21) | (8 << 12) | (4 << 8)
        }
        ASHA512_SU1 => {
            op = (0xCE << 24) | (3 << 21) | (8 << 12) | (8 << 8)
        }
        ASHA512_SU0 => {
            op = (0xCE << 24) | (3 << 22) | (8 << 12)
        }
        AFCVTZSD => {
            op = fpcvti(1, 0, 1, 3, 0)
        }
        AFCVTZSDW => {
            op = fpcvti(0, 0, 1, 3, 0)
        }
        AFCVTZSS => {
            op = fpcvti(1, 0, 0, 3, 0)
        }
        AFCVTZSSW => {
            op = fpcvti(0, 0, 0, 3, 0)
        }
        AFCVTZUD => {
            op = fpcvti(1, 0, 1, 3, 1)
        }
        AFCVTZUDW => {
            op = fpcvti(0, 0, 1, 3, 1)
        }
        AFCVTZUS => {
            op = fpcvti(1, 0, 0, 3, 1)
        }
        AFCVTZUSW => {
            op = fpcvti(0, 0, 0, 3, 1)
        }
        ASCVTFD => {
            op = fpcvti(1, 0, 1, 0, 2)
        }
        ASCVTFS => {
            op = fpcvti(1, 0, 0, 0, 2)
        }
        ASCVTFWD => {
            op = fpcvti(0, 0, 1, 0, 2)
        }
        ASCVTFWS => {
            op = fpcvti(0, 0, 0, 0, 2)
        }
        AUCVTFD => {
            op = fpcvti(1, 0, 1, 0, 3)
        }
        AUCVTFS => {
            op = fpcvti(1, 0, 0, 0, 3)
        }
        AUCVTFWD => {
            op = fpcvti(0, 0, 1, 0, 3)
        }
        AUCVTFWS => {
            op = fpcvti(0, 0, 0, 0, 3)
        }
        AFADDS => {
            op = fpop2_s(0, 0, 0, 2)
        }
        AFADDD => {
            op = fpop2_s(0, 0, 1, 2)
        }
        AFSUBS => {
            op = fpop2_s(0, 0, 0, 3)
        }
        AFSUBD => {
            op = fpop2_s(0, 0, 1, 3)
        }
        AFMADDD => {
            op = fpop3_s(0, 0, 1, 0, 0)
        }
        AFMADDS => {
            op = fpop3_s(0, 0, 0, 0, 0)
        }
        AFMSUBD => {
            op = fpop3_s(0, 0, 1, 0, 1)
        }
        AFMSUBS => {
            op = fpop3_s(0, 0, 0, 0, 1)
        }
        AFNMADDD => {
            op = fpop3_s(0, 0, 1, 1, 0)
        }
        AFNMADDS => {
            op = fpop3_s(0, 0, 0, 1, 0)
        }
        AFNMSUBD => {
            op = fpop3_s(0, 0, 1, 1, 1)
        }
        AFNMSUBS => {
            op = fpop3_s(0, 0, 0, 1, 1)
        }
        AFMULS => {
            op = fpop2_s(0, 0, 0, 0)
        }
        AFMULD => {
            op = fpop2_s(0, 0, 1, 0)
        }
        AFDIVS => {
            op = fpop2_s(0, 0, 0, 1)
        }
        AFDIVD => {
            op = fpop2_s(0, 0, 1, 1)
        }
        AFMAXS => {
            op = fpop2_s(0, 0, 0, 4)
        }
        AFMINS => {
            op = fpop2_s(0, 0, 0, 5)
        }
        AFMAXD => {
            op = fpop2_s(0, 0, 1, 4)
        }
        AFMIND => {
            op = fpop2_s(0, 0, 1, 5)
        }
        AFMAXNMS => {
            op = fpop2_s(0, 0, 0, 6)
        }
        AFMAXNMD => {
            op = fpop2_s(0, 0, 1, 6)
        }
        AFMINNMS => {
            op = fpop2_s(0, 0, 0, 7)
        }
        AFMINNMD => {
            op = fpop2_s(0, 0, 1, 7)
        }
        AFNMULS => {
            op = fpop2_s(0, 0, 0, 8)
        }
        AFNMULD => {
            op = fpop2_s(0, 0, 1, 8)
        }
        AFCMPS => {
            op = fpcmp(0, 0, 0, 0, 0)
        }
        AFCMPD => {
            op = fpcmp(0, 0, 1, 0, 0)
        }
        AFCMPES => {
            op = fpcmp(0, 0, 0, 0, 16)
        }
        AFCMPED => {
            op = fpcmp(0, 0, 1, 0, 16)
        }
        AFCCMPS => {
            op = fpccmp(0, 0, 0, 0)
        }
        AFCCMPD => {
            op = fpccmp(0, 0, 1, 0)
        }
        AFCCMPES => {
            op = fpccmp(0, 0, 0, 1)
        }
        AFCCMPED => {
            op = fpccmp(0, 0, 1, 1)
        }
        AFCSELS => {
            op = (0x1E << 24) | (0 << 22) | (1 << 21) | (3 << 10)
        }
        AFCSELD => {
            op = (0x1E << 24) | (1 << 22) | (1 << 21) | (3 << 10)
        }
        AFMOVS => {
            op = fpop1_s(0, 0, 0, 0)
        }
        AFABSS => {
            op = fpop1_s(0, 0, 0, 1)
        }
        AFNEGS => {
            op = fpop1_s(0, 0, 0, 2)
        }
        AFSQRTS => {
            op = fpop1_s(0, 0, 0, 3)
        }
        AFCVTSD => {
            op = fpop1_s(0, 0, 0, 5)
        }
        AFCVTSH => {
            op = fpop1_s(0, 0, 0, 7)
        }
        AFRINTNS => {
            op = fpop1_s(0, 0, 0, 8)
        }
        AFRINTPS => {
            op = fpop1_s(0, 0, 0, 9)
        }
        AFRINTMS => {
            op = fpop1_s(0, 0, 0, 10)
        }
        AFRINTZS => {
            op = fpop1_s(0, 0, 0, 11)
        }
        AFRINTAS => {
            op = fpop1_s(0, 0, 0, 12)
        }
        AFRINTXS => {
            op = fpop1_s(0, 0, 0, 14)
        }
        AFRINTIS => {
            op = fpop1_s(0, 0, 0, 15)
        }
        AFMOVD => {
            op = fpop1_s(0, 0, 1, 0)
        }
        AFABSD => {
            op = fpop1_s(0, 0, 1, 1)
        }
        AFNEGD => {
            op = fpop1_s(0, 0, 1, 2)
        }
        AFSQRTD => {
            op = fpop1_s(0, 0, 1, 3)
        }
        AFCVTDS => {
            op = fpop1_s(0, 0, 1, 4)
        }
        AFCVTDH => {
            op = fpop1_s(0, 0, 1, 7)
        }
        AFRINTND => {
            op = fpop1_s(0, 0, 1, 8)
        }
        AFRINTPD => {
            op = fpop1_s(0, 0, 1, 9)
        }
        AFRINTMD => {
            op = fpop1_s(0, 0, 1, 10)
        }
        AFRINTZD => {
            op = fpop1_s(0, 0, 1, 11)
        }
        AFRINTAD => {
            op = fpop1_s(0, 0, 1, 12)
        }
        AFRINTXD => {
            op = fpop1_s(0, 0, 1, 14)
        }
        AFRINTID => {
            op = fpop1_s(0, 0, 1, 15)
        }
        AFCVTHS => {
            op = fpop1_s(0, 0, 3, 4)
        }
        AFCVTHD => {
            op = fpop1_s(0, 0, 3, 5)
        }
        AVADD => {
            op = asimdsame(0, 0, 0x10)
        }
        AVSUB => {
            op = asimdsame(1, 0, 0x10)
        }
        AVSHADD => {
            op = asimdsame(0, 0, 0x0)
        }
        AVSRHADD => {
            op = asimdsame(0, 0, 0x2)
        }
        AVSSHL => {
            op = asimdsame(0, 0, 0x8)
        }
        AVUSHL => {
            op = asimdsame(1, 0, 0x8)
        }
        AVUHADD => {
            op = asimdsame(1, 0, 0x0)
        }
        AVURHADD => {
            op = asimdsame(1, 0, 0x2)
        }
        AVADDP => {
            op = asimdsame(0, 0, 0x17)
        }
        AVSQADD => {
            op = asimdsame(0, 0, 0x1)
        }
        AVUQADD => {
            op = asimdsame(1, 0, 0x1)
        }
        AVSQSHL => {
            op = asimdsame(0, 0, 0x9)
        }
        AVUQSHL => {
            op = asimdsame(1, 0, 0x9)
        }
        AVSQSUB => {
            op = asimdsame(0, 0, 0x5)
        }
        AVUQSUB => {
            op = asimdsame(1, 0, 0x5)
        }
        AVMUL => {
            op = asimdsame(0, 0, 0x13)
        }
        AVMLA => {
            op = asimdsame(0, 0, 0x12)
        }
        AVMLS => {
            op = asimdsame(1, 0, 0x12)
        }
        AVAND => {
            op = asimdsame(0, 0, 0x03)
        }
        AVBIC => {
            op = asimdsame(0, 1, 0x03)
        }
        AVBCAX => {
            op = (0xCE << 24) | (1 << 21)
        }
        AVCMEQ => {
            op = asimdsame(1, 0, 0x11)
        }
        AVCMGE => {
            op = asimdsame(0, 0, 0x07)
        }
        AVCMGT => {
            op = asimdsame(0, 0, 0x06)
        }
        AVCMHI => {
            op = asimdsame(1, 0, 0x06)
        }
        AVCMHS => {
            op = asimdsame(1, 0, 0x07)
        }
        AVFCMEQ => {
            op = asimdsame(0, 0, 0x1C)
        }
        AVFCMGE => {
            op = asimdsame(1, 0, 0x1C)
        }
        AVFCMGT => {
            op = asimdsame(1, 2, 0x1C)
        }
        AVCNT => {
            op = asimdmisc(0, 0, 0x05)
        }
        AVCLS => {
            op = asimdmisc(0, 0, 0x04)
        }
        AVCLZ => {
            op = asimdmisc(1, 0, 0x04)
        }
        AVZIP1 => {
            op = asimdperm(0x3)
        }
        AVZIP2 => {
            op = asimdperm(0x7)
        }
        AVEOR => {
            op = asimdsame(1, 0, 0x03)
        }
        AVEOR3 => {
            op = 0xCE << 24
        }
        AVORR => {
            op = asimdsame(0, 2, 0x03)
        }
        AVORN => {
            op = asimdsame(0, 3, 0x03)
        }
        AVRAX1 => {
            op = (0xCE << 24) | (3 << 21) | (1 << 15) | (3 << 10)
        }
        AVREV16 => {
            op = asimdmisc(0, 0, 0x01)
        }
        AVREV32 => {
            op = asimdmisc(1, 0, 0x00)
        }
        AVREV64 => {
            op = asimdmisc(0, 0, 0x00)
        }
        AVABS => {
            op = asimdmisc(0, 0, 0xB)
        }
        AVNEG => {
            op = asimdmisc(1, 0, 0xB)
        }
        AVFABS => {
            op = asimdmisc(0, 2, 0xF)
        }
        AVFNEG => {
            op = asimdmisc(1, 2, 0xF)
        }
        AVFSQRT => {
            op = asimdmisc(1, 2, 0x1F)
        }
        AVFRINTN => {
            op = asimdmisc(0, 0, 0x18)
        }
        AVFRINTP => {
            op = asimdmisc(0, 2, 0x18)
        }
        AVFRINTM => {
            op = asimdmisc(0, 0, 0x19)
        }
        AVFRINTZ => {
            op = asimdmisc(0, 2, 0x19)
        }
        AVFCVTZS => {
            op = asimdmisc(0, 2, 0x1B)
        }
        AVFCVTZU => {
            op = asimdmisc(1, 2, 0x1B)
        }
        AVSCVTF => {
            op = asimdmisc(0, 0, 0x1D)
        }
        AVUCVTF => {
            op = asimdmisc(1, 0, 0x1D)
        }
        AVSQABS => {
            op = asimdmisc(0, 0, 0x7)
        }
        AVSQNEG => {
            op = asimdmisc(1, 0, 0x7)
        }
        AVNOT => {
            op = asimdmisc(1, 0, 0x5)
        }
        AVMOV => {
            op = (7 << 25) | (5 << 21) | (7 << 10)
        }
        AVADDV => {
            op = asimdall(0, 0, 0x1B)
        }
        AVFMAXV => {
            op = asimdall(1, 0, 0xF)
        }
        AVFMAXNMV => {
            op = asimdall(1, 0, 0xC)
        }
        AVFMINV => {
            op = asimdall(1, 2, 0xF)
        }
        AVFMINNMV => {
            op = asimdall(1, 2, 0xC)
        }
        AVSMAXV => {
            op = asimdall(0, 0, 0xA)
        }
        AVSMINV => {
            op = asimdall(0, 0, 0x1A)
        }
        AVUMAXV => {
            op = asimdall(1, 0, 0xA)
        }
        AVUMINV => {
            op = asimdall(1, 0, 0x1A)
        }
        AVUADDLV => {
            op = asimdall(1, 0, 0x03)
        }
        AVFMLA => {
            op = asimdsame(0, 0, 0x19)
        }
        AVFMLS => {
            op = asimdsame(0, 2, 0x19)
        }
        AVFADD => {
            op = asimdsame(0, 0, 0x1A)
        }
        AVFSUB => {
            op = asimdsame(0, 2, 0x1A)
        }
        AVFMUL => {
            op = asimdsame(1, 0, 0x1B)
        }
        AVFDIV => {
            op = asimdsame(1, 0, 0x1F)
        }
        AVFMAX => {
            op = asimdsame(0, 0, 0x1E)
        }
        AVFMAXNM => {
            op = asimdsame(0, 0, 0x18)
        }
        AVFMAXP => {
            op = asimdsame(1, 0, 0x1E)
        }
        AVFADDP => {
            op = asimdsame(1, 0, 0x1A)
        }
        AVFMIN => {
            op = asimdsame(0, 2, 0x1E)
        }
        AVFMINNM => {
            op = asimdsame(0, 2, 0x18)
        }
        AVFMINP => {
            op = asimdsame(1, 2, 0x1E)
        }
        AVFMAXNMP => {
            op = asimdsame(1, 0, 0x18)
        }
        AVFMINNMP => {
            op = asimdsame(1, 2, 0x18)
        }
        AVPMULL | AVPMULL2 => {
            op = asimddiff(0, 0xE)
        }
        AVSMLAL | AVSMLAL2 => {
            op = asimddiff(0, 0x8)
        }
        AVSMLSL | AVSMLSL2 => {
            op = asimddiff(0, 0xA)
        }
        AVSMULL | AVSMULL2 => {
            op = asimddiff(0, 0xC)
        }
        AVUMLAL | AVUMLAL2 => {
            op = asimddiff(1, 0x8)
        }
        AVUMLSL | AVUMLSL2 => {
            op = asimddiff(1, 0xA)
        }
        AVUMULL | AVUMULL2 => {
            op = asimddiff(1, 0xC)
        }
        AVRBIT => {
            op = asimdmisc(1, 1, 0x05)
        }
        AVLD1 | AVLD2 | AVLD3 | AVLD4 => {
            op = (3 << 26) | (1 << 22)
        }
        AVLD1_R | AVLD3_R => {
            op = (0xD << 24) | (1 << 22)
        }
        AVLD2_R | AVLD4_R => {
            op = (0xD << 24) | (3 << 21)
        }
        AVBIF => {
            op = asimdsame(1, 3, 0x03)
        }
        AVBIT => {
            op = asimdsame(1, 2, 0x03)
        }
        AVBSL => {
            op = asimdsame(1, 1, 0x03)
        }
        AVCMTST => {
            op = asimdsame(0, 0, 0x11)
        }
        AVUMAX => {
            op = asimdsame(1, 0, 0x0C)
        }
        AVUMIN => {
            op = asimdsame(1, 0, 0x0D)
        }
        AVUMAXP => {
            op = asimdsame(1, 0, 0x14)
        }
        AVUMINP => {
            op = asimdsame(1, 0, 0x15)
        }
        AVSMAX => {
            op = asimdsame(0, 0, 0x0C)
        }
        AVSMIN => {
            op = asimdsame(0, 0, 0x0D)
        }
        AVSMAXP => {
            op = asimdsame(0, 0, 0x14)
        }
        AVSMINP => {
            op = asimdsame(0, 0, 0x15)
        }
        AVUZP1 => {
            op = asimdperm(0x1)
        }
        AVUZP2 => {
            op = asimdperm(0x5)
        }
        AVUADDW | AVUADDW2 => {
            op = asimddiff(1, 0x1)
        }
        AVTRN1 => {
            op = asimdperm(0x2)
        }
        AVTRN2 => {
            op = asimdperm(0x6)
        }
        _ => {
            c.ctxt.diag("%v: bad rrr %d %v", p, a, a)
            return 0
        }
    }
    op |= (((rm & 0x1f) as uint32) << 16) | (((rn & 0x1f) as uint32) << 5) | ((rd & 0x1f) as uint32)
    return op
}

function (mutable c: &Ctxt7).oprrrr(p: &obj::Prog, a: obj::As, rd: int16, rn: int16, rm: int16, ra: int16) -> uint32 {
    return c.oprrr(p, a, rd, rn, rm) | (((ra & 0x1f) as uint32) << 10)
}

// imm -> Rd
// imm op Rn -> Rd
function (mutable c: &Ctxt7).opirr(p: &obj::Prog, a: obj::As) -> uint32 {
    when a is {
        AMOVD | AADD => {
            return S64 | (0 << 30) | (0 << 29) | (0x11 << 24)
        }
        ACMN | AADDS => {
            return S64 | (0 << 30) | (1 << 29) | (0x11 << 24)
        }
        AMOVW | AADDW => {
            return S32 | (0 << 30) | (0 << 29) | (0x11 << 24)
        }
        ACMNW | AADDSW => {
            return S32 | (0 << 30) | (1 << 29) | (0x11 << 24)
        }
        ASUB => {
            return S64 | (1 << 30) | (0 << 29) | (0x11 << 24)
        }
        ACMP | ASUBS => {
            return S64 | (1 << 30) | (1 << 29) | (0x11 << 24)
        }
        ASUBW => {
            return S32 | (1 << 30) | (0 << 29) | (0x11 << 24)
        }
        ACMPW | ASUBSW => {
            return S32 | (1 << 30) | (1 << 29) | (0x11 << 24)
        }
        AADR => {
            return (0 << 31) | (0x10 << 24)
        }
        AADRP => {
            return (1 << 31) | (0x10 << 24)
        }
        AAND | ABIC => {
            return S64 | (0 << 29) | (0x24 << 23)
        }
        AANDW | ABICW => {
            return S32 | (0 << 29) | (0x24 << 23) | (0 << 22)
        }
        AORR | AORN => {
            return S64 | (1 << 29) | (0x24 << 23)
        }
        AORRW | AORNW => {
            return S32 | (1 << 29) | (0x24 << 23) | (0 << 22)
        }
        AEOR | AEON => {
            return S64 | (2 << 29) | (0x24 << 23)
        }
        AEORW | AEONW => {
            return S32 | (2 << 29) | (0x24 << 23) | (0 << 22)
        }
        AANDS | ABICS | ATST => {
            return S64 | (3 << 29) | (0x24 << 23)
        }
        AANDSW | ABICSW | ATSTW => {
            return S32 | (3 << 29) | (0x24 << 23) | (0 << 22)
        }
        AASR => {
            return S64 | (0 << 29) | (0x26 << 23)
        }
        AASRW => {
            return S32 | (0 << 29) | (0x26 << 23) | (0 << 22)
        }
        ABFI => {
            return S64 | (2 << 29) | (0x26 << 23) | (1 << 22)
        }
        ABFIW => {
            return S32 | (2 << 29) | (0x26 << 23) | (0 << 22)
        }
        ABFM => {
            return S64 | (1 << 29) | (0x26 << 23) | (1 << 22)
        }
        ABFMW => {
            return S32 | (1 << 29) | (0x26 << 23) | (0 << 22)
        }
        ASBFM => {
            return S64 | (0 << 29) | (0x26 << 23) | (1 << 22)
        }
        ASBFMW => {
            return S32 | (0 << 29) | (0x26 << 23) | (0 << 22)
        }
        AUBFM => {
            return S64 | (2 << 29) | (0x26 << 23) | (1 << 22)
        }
        AUBFMW => {
            return S32 | (2 << 29) | (0x26 << 23) | (0 << 22)
        }
        ABFXIL => {
            return S64 | (1 << 29) | (0x26 << 23) | (1 << 22)
        }
        ABFXILW => {
            return S32 | (1 << 29) | (0x26 << 23) | (0 << 22)
        }
        AEXTR => {
            return S64 | (0 << 29) | (0x27 << 23) | (1 << 22) | (0 << 21)
        }
        AEXTRW => {
            return S32 | (0 << 29) | (0x27 << 23) | (0 << 22) | (0 << 21)
        }
        ACBNZ => {
            return S64 | (0x1A << 25) | (1 << 24)
        }
        ACBNZW => {
            return S32 | (0x1A << 25) | (1 << 24)
        }
        ACBZ => {
            return S64 | (0x1A << 25) | (0 << 24)
        }
        ACBZW => {
            return S32 | (0x1A << 25) | (0 << 24)
        }
        ACCMN => {
            return S64 | (0 << 30) | (1 << 29) | (0xD2 << 21) | (1 << 11) | (0 << 10) | (0 << 4)
        }
        ACCMNW => {
            return S32 | (0 << 30) | (1 << 29) | (0xD2 << 21) | (1 << 11) | (0 << 10) | (0 << 4)
        }
        ACCMP => {
            return S64 | (1 << 30) | (1 << 29) | (0xD2 << 21) | (1 << 11) | (0 << 10) | (0 << 4)
        }
        ACCMPW => {
            return S32 | (1 << 30) | (1 << 29) | (0xD2 << 21) | (1 << 11) | (0 << 10) | (0 << 4)
        }
        AMOVK => {
            return S64 | (3 << 29) | (0x25 << 23)
        }
        AMOVKW => {
            return S32 | (3 << 29) | (0x25 << 23)
        }
        AMOVN => {
            return S64 | (0 << 29) | (0x25 << 23)
        }
        AMOVNW => {
            return S32 | (0 << 29) | (0x25 << 23)
        }
        AMOVZ => {
            return S64 | (2 << 29) | (0x25 << 23)
        }
        AMOVZW => {
            return S32 | (2 << 29) | (0x25 << 23)
        }
        AMSR => {
            return sysop(0, 0, 0, 4, 0, 0, 0x1F)
        }
        AAT | ADC | AIC | ATLBI | ASYS => {
            return sysop(0, 1, 0, 0, 0, 0, 0)
        }
        ASYSL => {
            return sysop(1, 1, 0, 0, 0, 0, 0)
        }
        ATBZ => {
            return 0x36 << 24
        }
        ATBNZ => {
            return 0x37 << 24
        }
        ADSB => {
            return sysop(0, 0, 3, 3, 0, 4, 0x1F)
        }
        ADMB => {
            return sysop(0, 0, 3, 3, 0, 5, 0x1F)
        }
        AISB => {
            return sysop(0, 0, 3, 3, 0, 6, 0x1F)
        }
        AHINT => {
            return syshint(0)
        }
        AVCMEQ => {
            return asimdmisc(0, 0, 0x09)
        }
        AVCMGE => {
            return asimdmisc(1, 0, 0x08)
        }
        AVCMGT => {
            return asimdmisc(0, 0, 0x08)
        }
        AVCMLE => {
            return asimdmisc(1, 0, 0x09)
        }
        AVCMLT => {
            return asimdmisc(0, 0, 0x0A)
        }
        AVFCMEQ => {
            return asimdmisc(0, 2, 0x0D)
        }
        AVFCMGE => {
            return asimdmisc(1, 2, 0x0C)
        }
        AVFCMGT => {
            return asimdmisc(0, 2, 0x0C)
        }
        AVFCMLE => {
            return asimdmisc(1, 2, 0x0D)
        }
        AVFCMLT => {
            return asimdmisc(0, 2, 0x0E)
        }
        AVEXT => {
            return (0x2E << 24) | (0 << 23) | (0 << 21) | (0 << 15)
        }
        AVUSHR => {
            return asimdshf(1, 0x00)
        }
        AVSSHR => {
            return asimdshf(0, 0x00)
        }
        AVSRSHR => {
            return asimdshf(0, 0x04)
        }
        AVSHL => {
            return asimdshf(0, 0x0A)
        }
        AVSQSHL => {
            return asimdshf(0, 0xE)
        }
        AVUQSHL => {
            return asimdshf(1, 0xE)
        }
        AVSHRN | AVSHRN2 => {
            return asimdshf(0, 0x10)
        }
        AVXTN | AVXTN2 => {
            return asimdmisc(0, 0, 0x12)
        }
        AVSQXTN | AVSQXTN2 => {
            return asimdmisc(0, 0, 0x14)
        }
        AVSQXTUN | AVSQXTUN2 => {
            return asimdmisc(1, 0, 0x12)
        }
        AVUQXTN | AVUQXTN2 => {
            return asimdmisc(1, 0, 0x14)
        }
        AVFCVTN | AVFCVTN2 => {
            return asimdmisc(0, 1, 0x16)
        }
        AVFCVTL | AVFCVTL2 => {
            return asimdmisc(0, 1, 0x17)
        }
        AVSRI => {
            return asimdshf(1, 0x08)
        }
        AVSLI => {
            return asimdshf(1, 0x0A)
        }
        AVUSHLL | AVUXTL | AVUSHLL2 | AVUXTL2 => {
            return asimdshf(1, 0x14)
        }
        AVSSHLL | AVSSHLL2 | AVSXTL | AVSXTL2 => {
            return asimdshf(0, 0x14)
        }
        AVXAR => {
            return (0xCE << 24) | (1 << 23)
        }
        AVUSRA => {
            return asimdshf(1, 0x02)
        }
        APRFM => {
            return (0xf9 << 24) | (2 << 22)
        }
        ARPRFM => {
            return (0xf8 << 24) | (5 << 21) | (18 << 10) | (3 << 3)
        }
    }
    c.ctxt.diag("%v: bad irr %v", p, a)
    return 0
}

function (mutable c: &Ctxt7).opbit(p: &obj::Prog, a: obj::As) -> uint32 {
    when a is {
        ACLS => {
            return S64 | opbit(5)
        }
        ACLSW => {
            return S32 | opbit(5)
        }
        ACLZ => {
            return S64 | opbit(4)
        }
        ACLZW => {
            return S32 | opbit(4)
        }
        ARBIT => {
            return S64 | opbit(0)
        }
        ARBITW => {
            return S32 | opbit(0)
        }
        AREV => {
            return S64 | opbit(3)
        }
        AREVW => {
            return S32 | opbit(2)
        }
        AREV16 => {
            return S64 | opbit(1)
        }
        AREV16_W => {
            return S32 | opbit(1)
        }
        AREV32 => {
            return S64 | opbit(2)
        }
        _ => {
            c.ctxt.diag("bad bit op\n%v", p)
            return 0
        }
    }
}

// add/subtract sign or zero-extended register
function (mutable c: &Ctxt7).opxrrr(p: &obj::Prog, a: obj::As, rd: int16, rn: int16, rm: int16, extend: boolean) -> uint32 {
    let mutable extension = 0 as uint32
    if not extend {
        if is_ad_dop(a) {
            extension = LSL0_64
        }
        if is_add_wop(a) {
            extension = LSL0_32
        }
    }
    let mutable op: uint32 = 0
    when a is {
        AADD => {
            op = S64 | (0 << 30) | (0 << 29) | (0x0b << 24) | (0 << 22) | (1 << 21) | extension
        }
        AADDW => {
            op = S32 | (0 << 30) | (0 << 29) | (0x0b << 24) | (0 << 22) | (1 << 21) | extension
        }
        ACMN | AADDS => {
            op = S64 | (0 << 30) | (1 << 29) | (0x0b << 24) | (0 << 22) | (1 << 21) | extension
        }
        ACMNW | AADDSW => {
            op = S32 | (0 << 30) | (1 << 29) | (0x0b << 24) | (0 << 22) | (1 << 21) | extension
        }
        ASUB => {
            op = S64 | (1 << 30) | (0 << 29) | (0x0b << 24) | (0 << 22) | (1 << 21) | extension
        }
        ASUBW => {
            op = S32 | (1 << 30) | (0 << 29) | (0x0b << 24) | (0 << 22) | (1 << 21) | extension
        }
        ACMP | ASUBS => {
            op = S64 | (1 << 30) | (1 << 29) | (0x0b << 24) | (0 << 22) | (1 << 21) | extension
        }
        ACMPW | ASUBSW => {
            op = S32 | (1 << 30) | (1 << 29) | (0x0b << 24) | (0 << 22) | (1 << 21) | extension
        }
        _ => {
            c.ctxt.diag("bad opxrrr %v\n%v", a, p)
            return 0
        }
    }
    op |= (((rm & 0x1f) as uint32) << 16) | (((rn & 0x1f) as uint32) << 5) | ((rd & 0x1f) as uint32)
    return op
}

function (mutable c: &Ctxt7).opimm(p: &obj::Prog, a: obj::As) -> uint32 {
    when a is {
        ASVC => {
            return (0xD4 << 24) | (0 << 21) | 1
        }
        AHVC => {
            return (0xD4 << 24) | (0 << 21) | 2
        }
        ASMC => {
            return (0xD4 << 24) | (0 << 21) | 3
        }
        ABRK => {
            return (0xD4 << 24) | (1 << 21) | 0
        }
        AHLT => {
            return (0xD4 << 24) | (2 << 21) | 0
        }
        ADCPS1 => {
            return (0xD4 << 24) | (5 << 21) | 1
        }
        ADCPS2 => {
            return (0xD4 << 24) | (5 << 21) | 2
        }
        ADCPS3 => {
            return (0xD4 << 24) | (5 << 21) | 3
        }
        ACLREX => {
            return sysop(0, 0, 3, 3, 0, 2, 0x1F)
        }
        ASB => {
            return sysop(0, 0, 3, 3, 0, 0, 0xFF)
        }
    }
    c.ctxt.diag("%v: bad imm %v", p, a)
    return 0
}

function (mutable c: &Ctxt7).brdist(mutable p: &obj::Prog, preshift: integer, flen: integer, shift: integer) -> int64 {
    let mutable v = 0 as int64
    let mutable t = 0 as int64
    let mutable q: &obj::Prog = nil
    if p.to.type == obj::TYPE_BRANCH {
        q = p.to.target()
    } else if p.from.type == obj::TYPE_BRANCH {
        q = p.from.target()
    }
    if q == nil {
        q = p.pool
    }
    if q != nil {
        v = (q.pc >> (preshift as uint)) - (c.pc >> (preshift as uint))
        if v & ((1 << (shift as uint)) - 1) != 0 {
            c.ctxt.diag("misaligned label\n%v", p)
        }
        v >>= shift as uint
        t = (1 as int64) << ((flen - 1) as uint)
        if v < -t or v >= t {
            c.ctxt.diag("branch too far %#x vs %#x [%p]\n%v\n%v", v, t, c.blitrl, p, q)
            panic("branch too far")
        }
    }
    return v & ((t << 1) - 1)
}

// pc-relative branches
function (mutable c: &Ctxt7).opbra(p: &obj::Prog, a: obj::As) -> uint32 {
    when a is {
        ABEQ => {
            return op_bcc(0x0)
        }
        ABNE => {
            return op_bcc(0x1)
        }
        ABCS => {
            return op_bcc(0x2)
        }
        ABHS => {
            return op_bcc(0x2)
        }
        ABCC => {
            return op_bcc(0x3)
        }
        ABLO => {
            return op_bcc(0x3)
        }
        ABMI => {
            return op_bcc(0x4)
        }
        ABPL => {
            return op_bcc(0x5)
        }
        ABVS => {
            return op_bcc(0x6)
        }
        ABVC => {
            return op_bcc(0x7)
        }
        ABHI => {
            return op_bcc(0x8)
        }
        ABLS => {
            return op_bcc(0x9)
        }
        ABGE => {
            return op_bcc(0xa)
        }
        ABLT => {
            return op_bcc(0xb)
        }
        ABGT => {
            return op_bcc(0xc)
        }
        ABLE => {
            return op_bcc(0xd)
        }
        AB => {
            return (0 << 31) | (5 << 26)
        }
        ABL => {
            return (1 << 31) | (5 << 26)
        }
    }
    c.ctxt.diag("%v: bad bra %v", p, a)
    return 0
}

function (mutable c: &Ctxt7).opbrr(p: &obj::Prog, a: obj::As) -> uint32 {
    when a is {
        ABL => {
            return opblr(1)
        }
        AB => {
            return opblr(0)
        }
        obj::ARET => {
            return opblr(2)
        }
    }
    c.ctxt.diag("%v: bad brr %v", p, a)
    return 0
}

function (mutable c: &Ctxt7).op0(p: &obj::Prog, a: obj::As) -> uint32 {
    when a is {
        ADRPS => {
            return (0x6B << 25) | (5 << 21) | (0x1F << 16) | (0x1F << 5)
        }
        AERET => {
            return (0x6B << 25) | (4 << 21) | (0x1F << 16) | (0 << 10) | (0x1F << 5)
        }
        ANOOP => {
            return syshint(0)
        }
        AYIELD => {
            return syshint(1)
        }
        AWFE => {
            return syshint(2)
        }
        AWFI => {
            return syshint(3)
        }
        ASEV => {
            return syshint(4)
        }
        ASEVL => {
            return syshint(5)
        }
        APACIASP => {
            return syshint(25)
        }
        AAUTIASP => {
            return syshint(29)
        }
        APACIBSP => {
            return syshint(27)
        }
        AAUTIBSP => {
            return syshint(31)
        }
        AAUTIA1716 => {
            return syshint(12)
        }
        AAUTIB1716 => {
            return syshint(14)
        }
    }
    c.ctxt.diag("%v: bad op0 %v", p, a)
    return 0
}

// register offset
function (mutable c: &Ctxt7).opload(p: &obj::Prog, a: obj::As) -> uint32 {
    when a is {
        ALDAR => {
            return ldstx(3, 1, 1, 0, 1) | (0x1F << 10)
        }
        ALDARW => {
            return ldstx(2, 1, 1, 0, 1) | (0x1F << 10)
        }
        ALDARB => {
            return ldstx(0, 1, 1, 0, 1) | (0x1F << 10)
        }
        ALDARH => {
            return ldstx(1, 1, 1, 0, 1) | (0x1F << 10)
        }
        ALDAXP => {
            return ldstx(3, 0, 1, 1, 1)
        }
        ALDAXPW => {
            return ldstx(2, 0, 1, 1, 1)
        }
        ALDAXR => {
            return ldstx(3, 0, 1, 0, 1) | (0x1F << 10)
        }
        ALDAXRW => {
            return ldstx(2, 0, 1, 0, 1) | (0x1F << 10)
        }
        ALDAXRB => {
            return ldstx(0, 0, 1, 0, 1) | (0x1F << 10)
        }
        ALDAXRH => {
            return ldstx(1, 0, 1, 0, 1) | (0x1F << 10)
        }
        ALDXR => {
            return ldstx(3, 0, 1, 0, 0) | (0x1F << 10)
        }
        ALDXRB => {
            return ldstx(0, 0, 1, 0, 0) | (0x1F << 10)
        }
        ALDXRH => {
            return ldstx(1, 0, 1, 0, 0) | (0x1F << 10)
        }
        ALDXRW => {
            return ldstx(2, 0, 1, 0, 0) | (0x1F << 10)
        }
        ALDXP => {
            return ldstx(3, 0, 1, 1, 0)
        }
        ALDXPW => {
            return ldstx(2, 0, 1, 1, 0)
        }
    }
    c.ctxt.diag("bad opload %v\n%v", a, p)
    return 0
}

function (mutable c: &Ctxt7).opstore(p: &obj::Prog, a: obj::As) -> uint32 {
    when a is {
        ASTLR => {
            return ldstx(3, 1, 0, 0, 1) | (0x1F << 10)
        }
        ASTLRB => {
            return ldstx(0, 1, 0, 0, 1) | (0x1F << 10)
        }
        ASTLRH => {
            return ldstx(1, 1, 0, 0, 1) | (0x1F << 10)
        }
        ASTLRW => {
            return ldstx(2, 1, 0, 0, 1) | (0x1F << 10)
        }
        ASTLXP => {
            return ldstx(3, 0, 0, 1, 1)
        }
        ASTLXPW => {
            return ldstx(2, 0, 0, 1, 1)
        }
        ASTLXR => {
            return ldstx(3, 0, 0, 0, 1) | (0x1F << 10)
        }
        ASTLXRB => {
            return ldstx(0, 0, 0, 0, 1) | (0x1F << 10)
        }
        ASTLXRH => {
            return ldstx(1, 0, 0, 0, 1) | (0x1F << 10)
        }
        ASTLXRW => {
            return ldstx(2, 0, 0, 0, 1) | (0x1F << 10)
        }
        ASTXR => {
            return ldstx(3, 0, 0, 0, 0) | (0x1F << 10)
        }
        ASTXRB => {
            return ldstx(0, 0, 0, 0, 0) | (0x1F << 10)
        }
        ASTXRH => {
            return ldstx(1, 0, 0, 0, 0) | (0x1F << 10)
        }
        ASTXP => {
            return ldstx(3, 0, 0, 1, 0)
        }
        ASTXPW => {
            return ldstx(2, 0, 0, 1, 0)
        }
        ASTXRW => {
            return ldstx(2, 0, 0, 0, 0) | (0x1F << 10)
        }
    }
    c.ctxt.diag("bad opstore %v\n%v", a, p)
    return 0
}

// load/store register (scaled 12-bit unsigned immediate) C3.3.13
// these produce 64-bit values (when there's an option)
function (mutable c: &Ctxt7).olsr12u(p: &obj::Prog, mutable o: uint32, v: int32, rn: int16, rt: int16) -> uint32 {
    if v < 0 or v >= 1 << 12 {
        c.ctxt.diag("offset out of range: %d\n%v", v, p)
    }
    o |= ((v & 0xFFF) as uint32) << 10
    o |= ((rn & 31) as uint32) << 5
    o |= (rt & 31) as uint32
    o |= 1 << 24
    return o
}

// load/store register (unscaled 9-bit signed immediate) C3.3.12
function (mutable c: &Ctxt7).olsr9s(p: &obj::Prog, mutable o: uint32, v: int32, rn: int16, rt: int16) -> uint32 {
    if v < -256 or v > 255 {
        c.ctxt.diag("offset out of range: %d\n%v", v, p)
    }
    o |= ((v & 0x1FF) << 12) as uint32
    o |= ((rn & 31) as uint32) << 5
    o |= (rt & 31) as uint32
    return o
}

// store(immediate)
// scaled 12-bit unsigned immediate offset.
// unscaled 9-bit signed immediate offset.
// pre/post-indexed store.
// and the 12-bit and 9-bit are distinguished in olsr12u and oslr9s.
function (mutable c: &Ctxt7).opstr(p: &obj::Prog, a: obj::As) -> uint32 {
    let mutable enc = c.opldr(p, a)
    when p.as is {
        AFMOVQ => {
            enc = enc & ~((1 << 22) as uint32)
        }
        _ => {
            enc = ld2_str(enc)
        }
    }
    return enc
}

// load(immediate)
// scaled 12-bit unsigned immediate offset.
// unscaled 9-bit signed immediate offset.
// pre/post-indexed load.
// and the 12-bit and 9-bit are distinguished in olsr12u and oslr9s.
function (mutable c: &Ctxt7).opldr(p: &obj::Prog, a: obj::As) -> uint32 {
    when a is {
        AMOVD => {
            return ldstr(3, 0, 1)
        }
        AMOVW => {
            return ldstr(2, 0, 2)
        }
        AMOVWU => {
            return ldstr(2, 0, 1)
        }
        AMOVH => {
            return ldstr(1, 0, 2)
        }
        AMOVHU => {
            return ldstr(1, 0, 1)
        }
        AMOVB => {
            return ldstr(0, 0, 2)
        }
        AMOVBU => {
            return ldstr(0, 0, 1)
        }
        AFMOVS | AVMOVS => {
            return ldstr(2, 1, 1)
        }
        AFMOVD | AVMOVD => {
            return ldstr(3, 1, 1)
        }
        AFMOVQ | AVMOVQ => {
            return ldstr(0, 1, 3)
        }
    }
    c.ctxt.diag("bad opldr %v\n%v", a, p)
    return 0
}

// Ctxt7.opldrr returns the ARM64 opcode encoding corresponding to the obj.As opcode
// for load instruction with register offset.
// The offset register can be (Rn)(Rm.UXTW<<2) or (Rn)(Rm<<2) or (Rn)(Rm).
function (mutable c: &Ctxt7).opldrr(p: &obj::Prog, a: obj::As, rt: int16, rn: int16, rm: int16, extension: boolean) -> uint32 {
    let mutable op: uint32 = 0
    let mutable option_s = 0x1a as uint32
    if extension {
        option_s = 0 as uint32
    }
    when a is {
        AMOVD => {
            op = (option_s << 10) | (0x3 << 21) | (0x1f << 27)
        }
        AMOVW => {
            op = (option_s << 10) | (0x5 << 21) | (0x17 << 27)
        }
        AMOVWU => {
            op = (option_s << 10) | (0x3 << 21) | (0x17 << 27)
        }
        AMOVH => {
            op = (option_s << 10) | (0x5 << 21) | (0x0f << 27)
        }
        AMOVHU => {
            op = (option_s << 10) | (0x3 << 21) | (0x0f << 27)
        }
        AMOVB => {
            op = (option_s << 10) | (0x5 << 21) | (0x07 << 27)
        }
        AMOVBU => {
            op = (option_s << 10) | (0x3 << 21) | (0x07 << 27)
        }
        AFMOVS => {
            op = (option_s << 10) | (0x3 << 21) | (0x17 << 27) | (1 << 26)
        }
        AFMOVD => {
            op = (option_s << 10) | (0x3 << 21) | (0x1f << 27) | (1 << 26)
        }
        AFMOVQ => {
            op = (option_s << 10) | (0x7 << 21) | (0x07 << 27) | (1 << 26)
        }
        _ => {
            c.ctxt.diag("bad opldrr %v\n%v", a, p)
            return 0
        }
    }
    op |= (((rm & 31) as uint32) << 16) | (((rn & 31) as uint32) << 5) | ((rt & 31) as uint32)
    return op
}

// Ctxt7.opstrr returns the ARM64 opcode encoding corresponding to the obj.As opcode
// for store instruction with register offset.
// The offset register can be (Rn)(Rm.UXTW<<2) or (Rn)(Rm<<2) or (Rn)(Rm).
function (mutable c: &Ctxt7).opstrr(p: &obj::Prog, a: obj::As, rt: int16, rn: int16, rm: int16, extension: boolean) -> uint32 {
    let mutable op: uint32 = 0
    let mutable option_s = 0x1a as uint32
    if extension {
        option_s = 0 as uint32
    }
    when a is {
        AMOVD => {
            op = (option_s << 10) | (0x1 << 21) | (0x1f << 27)
        }
        AMOVW | AMOVWU => {
            op = (option_s << 10) | (0x1 << 21) | (0x17 << 27)
        }
        AMOVH | AMOVHU => {
            op = (option_s << 10) | (0x1 << 21) | (0x0f << 27)
        }
        AMOVB | AMOVBU => {
            op = (option_s << 10) | (0x1 << 21) | (0x07 << 27)
        }
        AFMOVS => {
            op = (option_s << 10) | (0x1 << 21) | (0x17 << 27) | (1 << 26)
        }
        AFMOVD => {
            op = (option_s << 10) | (0x1 << 21) | (0x1f << 27) | (1 << 26)
        }
        AFMOVQ => {
            op = (option_s << 10) | (0x5 << 21) | (0x07 << 27) | (1 << 26)
        }
        _ => {
            c.ctxt.diag("bad opstrr %v\n%v", a, p)
            return 0
        }
    }
    op |= (((rm & 31) as uint32) << 16) | (((rn & 31) as uint32) << 5) | ((rt & 31) as uint32)
    return op
}

function (mutable c: &Ctxt7).oaddi(p: &obj::Prog, a: obj::As, mutable v: int32, rd: int16, rn: int16) -> uint32 {
    let mutable op = c.opirr(p, a)
    if v & 0xFFF000 != 0 {
        if v & 0xFFF != 0 {
            c.ctxt.diag("%v misuses oaddi", p)
        }
        v >>= 12
        op |= 1 << 22
    }
    op |= (((v & 0xFFF) as uint32) << 10) | (((rn & 31) as uint32) << 5) | ((rd & 31) as uint32)
    return op
}

function (mutable c: &Ctxt7).oaddi12(p: &obj::Prog, mutable v: int32, rd: int16, rn: int16) -> uint32 {
    if v < -4095 or v > 4095 {
        c.ctxt.diag("%v is not a 12 bit immediate: %v", v, p)
        return 0
    }
    let mutable a = AADD
    if v < 0 {
        a = ASUB
        v = -v
    }
    return c.oaddi(p, a, v, rd, rn)
}

// load a literal value into dr
function (mutable c: &Ctxt7).omovlit(as: obj::As, p: &obj::Prog, a: &obj::Addr, dr: integer) -> uint32 {
    let mutable o1: int32 = 0
    if p.pool == nil {
        c.aclass(a)
        c.ctxt.logf("omovlit add %d (%#x)\n", c.instoffset, c.instoffset as uint64)
        o1 = c.opirr(p, AADD) as int32
        let mutable v = c.instoffset as int32
        if v != 0 and v & 0xFFF == 0 {
            v >>= 12
            o1 |= 1 << 22
        }
        o1 |= ((v & 0xFFF) << 10) | ((REGZERO & 31) << 5) | ((dr & 31) as int32)
    } else {
        let mutable fp = 0
        let mutable w = 0
        when as is {
            AFMOVS | AVMOVS => {
                fp = 1
                w = 0
            }
            AFMOVD | AVMOVD => {
                fp = 1
                w = 1
            }
            AVMOVQ => {
                fp = 1
                w = 2
            }
            AMOVD => {
                if p.pool.as == ADWORD {
                    w = 1
                } else if p.pool.to.offset < 0 {
                    w = 2
                } else if p.pool.to.offset >= 0 {
                    w = 0
                } else {
                    c.ctxt.diag("invalid operand %v in %v", a, p)
                }
            }
            AMOVBU | AMOVHU | AMOVWU => {
                w = 0
            }
            AMOVB | AMOVH | AMOVW => {
                w = 2
            }
            _ => {
                c.ctxt.diag("invalid operation %v in %v", as, p)
            }
        }
        let v = c.brdist(p, 0, 19, 2) as int32
        o1 = ((w as int32) << 30) | ((fp as int32) << 26) | (3 << 27)
        o1 |= (v & 0x7FFFF) << 5
        o1 |= (dr & 31) as int32
    }
    return o1 as uint32
}

// load a constant (MOVCON or BITCON) in a into rt
function (mutable c: &Ctxt7).omovconst(as: obj::As, p: &obj::Prog, a: &obj::Addr, rt: integer) -> uint32 {
    let mutable o1: uint32 = 0
    {
        let cls = a.class as integer
        if (cls == C_BITCON or cls == C_ABCON or cls == C_ABCON0) and rt != REGZERO {
            let mutable mode = 64
            let mutable as1: obj::As = 0
            when as is {
                AMOVW => {
                    as1 = AORRW
                    mode = 32
                }
                AMOVD => {
                    as1 = AORR
                }
            }
            o1 = c.opirr(p, as1)
            o1 |= bitcon_encode(a.offset as uint64, mode) | (((REGZERO & 31) as uint32) << 5) | ((rt & 31) as uint32)
            return o1
        }
    }
    if as == AMOVW {
        let mutable d = a.offset as uint32
        let mutable s = movcon(d as int64)
        if s < 0 or s >= 32 {
            d = ~d
            s = movcon(d as int64)
            if s < 0 or s >= 32 {
                c.ctxt.diag("impossible 32-bit move wide: %#x\n%v", a.offset as uint32, p)
            }
            o1 = c.opirr(p, AMOVNW)
        } else {
            o1 = c.opirr(p, AMOVZW)
        }
        o1 |= movconst(d as int64, s >> 4, rt)
    }
    if as == AMOVD {
        let mutable d = a.offset
        let mutable s = movcon(d)
        if s < 0 or s >= 64 {
            d = ~d
            s = movcon(d)
            if s < 0 or s >= 64 {
                c.ctxt.diag("impossible 64-bit move wide: %#x\n%v", a.offset as uint64, p)
            }
            o1 = c.opirr(p, AMOVN)
        } else {
            o1 = c.opirr(p, AMOVZ)
        }
        o1 |= movconst(d, s >> 4, rt)
    }
    return o1
}

// load a 32-bit/64-bit large constant (LCON or VCON) in a.Offset into rt
// put the instruction sequence in os and return the number of instructions.
function (mutable c: &Ctxt7).omovlconst(as: obj::As, p: &obj::Prog, a: &obj::Addr, rt: integer, mutable os: [uint32]) -> uint8 {
    when as is {
        AMOVW => {
            let d = a.offset as uint32
            os[0] = c.opirr(p, AMOVZW)
            os[0] |= movconst(d as int64, 0, rt)
            os[1] = c.opirr(p, AMOVKW)
            os[1] |= movconst(d as int64, 1, rt)
            return 2
        }
        AMOVD => {
            let d = a.offset
            let dn = ~d
            let mutable immh: [uint64; 4] = ([uint64; 4])::zero()
            let mutable i: integer = 0
            let mutable zero_count = 0 as integer
            let mutable neg_count = 0 as integer
            {
                i = 0
                while i < 4 {
                    immh[i] = ((d >> ((i * 16) as uint)) & 0xffff) as uint64
                    if immh[i] == 0 {
                        zero_count += 1
                    } else if immh[i] == 0xffff {
                        neg_count += 1
                    }
                    i += 1
                }
            }
            if zero_count == 4 or neg_count == 4 {
                c.ctxt.diag("the immediate should be MOVCON: %v", p)
            }
            when {
                zero_count == 3 => {
                    {
                        i = 0
                        while i < 4 {
                            if immh[i] != 0 {
                                os[0] = c.opirr(p, AMOVZ)
                                os[0] |= movconst(d, i, rt)
                                break
                            }
                            i += 1
                        }
                    }
                    return 1
                }
                neg_count == 3 => {
                    {
                        i = 0
                        while i < 4 {
                            if immh[i] != 0xffff {
                                os[0] = c.opirr(p, AMOVN)
                                os[0] |= movconst(dn, i, rt)
                                break
                            }
                            i += 1
                        }
                    }
                    return 1
                }
                zero_count == 2 => {
                    {
                        i = 0
                        while i < 4 {
                            if immh[i] != 0 {
                                os[0] = c.opirr(p, AMOVZ)
                                os[0] |= movconst(d, i, rt)
                                i += 1
                                break
                            }
                            i += 1
                        }
                    }
                    while i < 4 {
                        if immh[i] != 0 {
                            os[1] = c.opirr(p, AMOVK)
                            os[1] |= movconst(d, i, rt)
                        }
                        i += 1
                    }
                    return 2
                }
                neg_count == 2 => {
                    {
                        i = 0
                        while i < 4 {
                            if immh[i] != 0xffff {
                                os[0] = c.opirr(p, AMOVN)
                                os[0] |= movconst(dn, i, rt)
                                i += 1
                                break
                            }
                            i += 1
                        }
                    }
                    while i < 4 {
                        if immh[i] != 0xffff {
                            os[1] = c.opirr(p, AMOVK)
                            os[1] |= movconst(d, i, rt)
                        }
                        i += 1
                    }
                    return 2
                }
            }
            {
                i = 0
                while i < 4 {
                    let mask = (0xffff as uint64) << (i * 16)
                    {
                        let mutable period = 2
                        while period <= 32 {
                            let x = ((d as uint64) & ~mask) | (bits::rotate_left64(d as uint64, max(period, 16)) & mask)
                            if isbitcon(x) {
                                os[0] = c.opirr(p, AORR)
                                os[0] |= bitcon_encode(x, 64) | (((REGZERO & 31) as uint32) << 5) | ((rt & 31) as uint32)
                                os[1] = c.opirr(p, AMOVK)
                                os[1] |= movconst(d, i, rt)
                                return 2
                            }
                            period *= 2
                        }
                    }
                    i += 1
                }
            }
            when {
                zero_count == 1 => {
                    {
                        i = 0
                        while i < 4 {
                            if immh[i] != 0 {
                                os[0] = c.opirr(p, AMOVZ)
                                os[0] |= movconst(d, i, rt)
                                i += 1
                                break
                            }
                            i += 1
                        }
                    }
                    {
                        let mutable j = 1
                        while i < 4 {
                            if immh[i] != 0 {
                                os[j] = c.opirr(p, AMOVK)
                                os[j] |= movconst(d, i, rt)
                                j += 1
                            }
                            i += 1
                        }
                    }
                    return 3
                }
                neg_count == 1 => {
                    {
                        i = 0
                        while i < 4 {
                            if immh[i] != 0xffff {
                                os[0] = c.opirr(p, AMOVN)
                                os[0] |= movconst(dn, i, rt)
                                i += 1
                                break
                            }
                            i += 1
                        }
                    }
                    {
                        let mutable j = 1
                        while i < 4 {
                            if immh[i] != 0xffff {
                                os[j] = c.opirr(p, AMOVK)
                                os[j] |= movconst(d, i, rt)
                                j += 1
                            }
                            i += 1
                        }
                    }
                    return 3
                }
                _ => {
                    os[0] = c.opirr(p, AMOVZ)
                    os[0] |= movconst(d, 0, rt)
                    {
                        i = 1
                        while i < 4 {
                            os[i] = c.opirr(p, AMOVK)
                            os[i] |= movconst(d, i, rt)
                            i += 1
                        }
                    }
                    return 4
                }
            }
        }
        _ => {
            return 0
        }
    }
}

function (mutable c: &Ctxt7).opbfm(p: &obj::Prog, a: obj::As, r: int64, s: int64, rf: int16, rt: int16) -> uint32 {
    let mutable b: uint32 = 0
    let mutable o = c.opirr(p, a)
    if o & (1 << 31) == 0 {
        b = 32
    } else {
        b = 64
    }
    if r < 0 or r as uint32 >= b {
        c.ctxt.diag("illegal bit number\n%v", p)
    }
    o |= ((r as uint32) & 0x3F) << 16
    if s < 0 or s as uint32 >= b {
        c.ctxt.diag("illegal bit number\n%v", p)
    }
    o |= ((s as uint32) & 0x3F) << 10
    o |= (((rf & 31) as uint32) << 5) | ((rt & 31) as uint32)
    return o
}

function (mutable c: &Ctxt7).opextr(p: &obj::Prog, a: obj::As, v: int64, rn: int16, rm: int16, rt: int16) -> uint32 {
    let mutable b: uint32 = 0
    let mutable o = c.opirr(p, a)
    if o & (1 << 31) != 0 {
        b = 63
    } else {
        b = 31
    }
    if v < 0 or v as uint32 > b {
        c.ctxt.diag("illegal bit number\n%v", p)
    }
    o |= (v as uint32) << 10
    o |= ((rn & 31) as uint32) << 5
    o |= ((rm & 31) as uint32) << 16
    o |= (rt & 31) as uint32
    return o
}

// generate instruction encoding for ldp and stp series
function (mutable c: &Ctxt7).opldpstp(p: &obj::Prog, o: &Optab, mutable vo: int32, rbase: int16, rl: int16, rh: int16, ldp: uint32) -> uint32 {
    let mutable wback = false
    if o.scond == C_XPOST or o.scond == C_XPRE {
        wback = true
    }
    when p.as is {
        ALDP | ALDPW | ALDPSW => {
            c.check_unpredictable(p, true, wback, p.from.reg, p.to.reg, p.to.offset as int16)
        }
        ASTP | ASTPW => {
            if wback {
                c.check_unpredictable(p, false, true, p.to.reg, p.from.reg, p.from.offset as int16)
            }
        }
        AFLDPD | AFLDPQ | AFLDPS => {
            c.check_unpredictable(p, true, false, p.from.reg, p.to.reg, p.to.offset as int16)
        }
    }
    let mutable ret: uint32 = 0
    when p.as is {
        AFLDPQ | AFSTPQ => {
            if vo < -1024 or vo > 1008 or vo % 16 != 0 {
                c.ctxt.diag("invalid offset %v\n", p)
            }
            vo /= 16
            ret = (2 << 30) | (1 << 26)
        }
        AFLDPD | AFSTPD => {
            if vo < -512 or vo > 504 or vo % 8 != 0 {
                c.ctxt.diag("invalid offset %v\n", p)
            }
            vo /= 8
            ret = (1 << 30) | (1 << 26)
        }
        AFLDPS | AFSTPS => {
            if vo < -256 or vo > 252 or vo % 4 != 0 {
                c.ctxt.diag("invalid offset %v\n", p)
            }
            vo /= 4
            ret = 1 << 26
        }
        ALDP | ASTP => {
            if vo < -512 or vo > 504 or vo % 8 != 0 {
                c.ctxt.diag("invalid offset %v\n", p)
            }
            vo /= 8
            ret = 2 << 30
        }
        ALDPW | ASTPW => {
            if vo < -256 or vo > 252 or vo % 4 != 0 {
                c.ctxt.diag("invalid offset %v\n", p)
            }
            vo /= 4
            ret = 0
        }
        ALDPSW => {
            if vo < -256 or vo > 252 or vo % 4 != 0 {
                c.ctxt.diag("invalid offset %v\n", p)
            }
            vo /= 4
            ret = 1 << 30
        }
        _ => {
            c.ctxt.diag("invalid instruction %v\n", p)
        }
    }
    when p.as is {
        AFLDPQ | AFLDPD | AFLDPS | AFSTPQ | AFSTPD | AFSTPS => {
            if rl < REG_F0 or REG_F31 < rl or rh < REG_F0 or REG_F31 < rh {
                c.ctxt.diag("invalid register pair %v\n", p)
            }
        }
        ALDP | ALDPW | ALDPSW => {
            if rl < REG_R0 or REG_R31 < rl or rh < REG_R0 or REG_R31 < rh {
                c.ctxt.diag("invalid register pair %v\n", p)
            }
        }
        ASTP | ASTPW => {
            if rl < REG_R0 or REG_R31 < rl or rh < REG_R0 or REG_R31 < rh {
                c.ctxt.diag("invalid register pair %v\n", p)
            }
        }
    }
    when o.scond is {
        C_XPOST => {
            ret |= 1 << 23
        }
        C_XPRE => {
            ret |= 3 << 23
        }
        _ => {
            ret |= 2 << 23
        }
    }
    ret |= (5 << 27) | ((ldp & 1) << 22) | (((vo & 0x7f) as uint32) << 15) | (((rh & 31) as uint32) << 10) | (((rbase & 31) as uint32) << 5) | ((rl & 31) as uint32)
    return ret
}

function (mutable c: &Ctxt7).mask_opvldvst(p: &obj::Prog, mutable o1: uint32) -> uint32 {
    if p.as == AVLD1 or p.as == AVST1 {
        return o1
    }
    o1 &= ~(0xf000 as uint32)
    when p.as is {
        AVLD1_R | AVLD2_R => {
            o1 |= 0xC << 12
        }
        AVLD3_R | AVLD4_R => {
            o1 |= 0xE << 12
        }
        AVLD2 | AVST2 => {
            o1 |= 8 << 12
        }
        AVLD3 | AVST3 => {
            o1 |= 4 << 12
        }
        AVLD4 | AVST4 => {
        }
        _ => {
            c.ctxt.diag("unsupported instruction:%v\n", p.as)
        }
    }
    return o1
}

// size in log2(bytes)
function movesize(a: obj::As) -> integer {
    when a is {
        AFMOVQ => {
            return 4
        }
        AMOVD | AFMOVD => {
            return 3
        }
        AMOVW | AMOVWU | AFMOVS => {
            return 2
        }
        AMOVH | AMOVHU => {
            return 1
        }
        AMOVB | AMOVBU => {
            return 0
        }
        _ => {
            return -1
        }
    }
}

// rm is the Rm register value, o is the extension, amount is the left shift value.
function roff(rm: int16, o: uint32, amount: int16) -> uint32 {
    return (((rm & 31) as uint32) << 16) | (o << 13) | ((amount as uint32) << 10)
}

// Ctxt7.enc_reg_shift_or_ext returns the encoding of shifted/extended register, Rx<<n and Rx.UXTW<<n, etc.
function (mutable c: &Ctxt7).enc_reg_shift_or_ext(p: &obj::Prog, a: &obj::Addr, r: int16) -> uint32 {
    let mutable num: int16 = 0
    let mutable rm: int16 = 0
    num = (r >> 5) & 7
    rm = r & 31
    when {
        REG_UXTB <= r and r < REG_UXTH => {
            return roff(rm, 0, num)
        }
        REG_UXTH <= r and r < REG_UXTW => {
            return roff(rm, 1, num)
        }
        REG_UXTW <= r and r < REG_UXTX => {
            if a.type == obj::TYPE_MEM {
                if num == 0 {
                    return roff(rm, 2, 2)
                } else {
                    return roff(rm, 2, 6)
                }
            } else {
                return roff(rm, 2, num)
            }
        }
        REG_UXTX <= r and r < REG_SXTB => {
            return roff(rm, 3, num)
        }
        REG_SXTB <= r and r < REG_SXTH => {
            return roff(rm, 4, num)
        }
        REG_SXTH <= r and r < REG_SXTW => {
            return roff(rm, 5, num)
        }
        REG_SXTW <= r and r < REG_SXTX => {
            if a.type == obj::TYPE_MEM {
                if num == 0 {
                    return roff(rm, 6, 2)
                } else {
                    return roff(rm, 6, 6)
                }
            } else {
                return roff(rm, 6, num)
            }
        }
        REG_SXTX <= r and r < REG_SPECIAL => {
            if a.type == obj::TYPE_MEM {
                if num == 0 {
                    return roff(rm, 7, 2)
                } else {
                    return roff(rm, 7, 6)
                }
            } else {
                return roff(rm, 7, num)
            }
        }
        REG_LSL <= r and r < REG_ARNG => {
            if a.type == obj::TYPE_MEM {
                if num == 0 {
                    return roff(rm, 3, 2)
                } else {
                    return roff(rm, 3, 6)
                }
            } else if is_add_wop(p.as) {
                return roff(rm, 2, num)
            }
            return roff(rm, 3, num)
        }
        _ => {
            c.ctxt.diag("unsupported register extension type.")
        }
    }
    return 0
}

// pack returns the encoding of the "Q" field and two arrangement specifiers.
function pack(q: uint32, arng_a: uint8, arng_b: uint8) -> uint32 {
    return (q << 16) | ((arng_a as uint32) << 8) | (arng_b as uint32)
}

//x:linkname encode_register_extension cmd/internal/obj/arm64.EncodeRegisterExtension
// encode_register_extension constructs an ARM64 register with extension or arrangement in the argument a.
export function encode_register_extension(mutable a: &obj::Addr, ext: string, mutable reg: int16, num: int16, is_amount: boolean, is_index: boolean) -> Error {
    let rnum = (reg & 31) + (num << 5)
    if is_amount {
        if num < 0 or num > 7 {
            return errors::new("index shift amount is out of range")
        }
    }
    if reg <= REG_R31 and reg >= REG_R0 {
        if not is_amount {
            return errors::new("invalid register extension")
        }
        when ext is {
            "UXTB" => {
                if a.type == obj::TYPE_MEM {
                    return errors::new("invalid shift for the register offset addressing mode")
                }
                a.reg = REG_UXTB + rnum
            }
            "UXTH" => {
                if a.type == obj::TYPE_MEM {
                    return errors::new("invalid shift for the register offset addressing mode")
                }
                a.reg = REG_UXTH + rnum
            }
            "UXTW" => {
                if a.type == obj::TYPE_MEM {
                    a.index = REG_UXTW + rnum
                } else {
                    a.reg = REG_UXTW + rnum
                }
            }
            "UXTX" => {
                if a.type == obj::TYPE_MEM {
                    return errors::new("invalid shift for the register offset addressing mode")
                }
                a.reg = REG_UXTX + rnum
            }
            "SXTB" => {
                if a.type == obj::TYPE_MEM {
                    return errors::new("invalid shift for the register offset addressing mode")
                }
                a.reg = REG_SXTB + rnum
            }
            "SXTH" => {
                if a.type == obj::TYPE_MEM {
                    return errors::new("invalid shift for the register offset addressing mode")
                }
                a.reg = REG_SXTH + rnum
            }
            "SXTW" => {
                if a.type == obj::TYPE_MEM {
                    a.index = REG_SXTW + rnum
                } else {
                    a.reg = REG_SXTW + rnum
                }
            }
            "SXTX" => {
                if a.type == obj::TYPE_MEM {
                    a.index = REG_SXTX + rnum
                } else {
                    a.reg = REG_SXTX + rnum
                }
            }
            "LSL" => {
                a.index = REG_LSL + rnum
            }
            _ => {
                return errors::new("unsupported general register extension type: " + ext)
            }
        }
    } else if REG_Z0 <= reg and reg <= REG_Z31 {
        let mutable arng: integer = 0
        when ext is {
            "B" => {
                if is_index {
                    a.reg = REG_ZARNGELEM + (reg & 31) + (((ARNG_B & 15) << 5) as int16)
                    a.index = num
                    return nil
                }
                arng = ARNG_B
            }
            "H" => {
                if is_index {
                    a.reg = REG_ZARNGELEM + (reg & 31) + (((ARNG_H & 15) << 5) as int16)
                    a.index = num
                    return nil
                }
                arng = ARNG_H
            }
            "S" => {
                if is_index {
                    a.reg = REG_ZARNGELEM + (reg & 31) + (((ARNG_S & 15) << 5) as int16)
                    a.index = num
                    return nil
                }
                arng = ARNG_S
            }
            "D" => {
                if is_index {
                    a.reg = REG_ZARNGELEM + (reg & 31) + (((ARNG_D & 15) << 5) as int16)
                    a.index = num
                    return nil
                }
                arng = ARNG_D
            }
            "Q" => {
                if is_index {
                    a.reg = REG_ZARNGELEM + (reg & 31) + (((ARNG_Q & 15) << 5) as int16)
                    a.index = num
                    return nil
                }
                arng = ARNG_Q
            }
            _ => {
                if is_index and ext == "" {
                    a.reg = REG_PZELEM + (reg & 31)
                    a.index = num
                    return nil
                }
                return errors::new("invalid Z register arrangement: " + ext)
            }
        }
        if is_index {
            a.reg = REG_ZARNGELEM + (reg & 31) + (((arng & 15) << 5) as int16)
            a.index = num
        } else {
            if a.type == obj::TYPE_MEM {
                a.index = REG_ZARNG + (reg & 31) + (((arng & 15) << 5) as int16)
            } else {
                a.reg = REG_ZARNG + (reg & 31) + (((arng & 15) << 5) as int16)
            }
        }
    } else if REG_P0 <= reg and reg <= REG_PN15 {
        let mutable arng: integer = 0
        when ext is {
            "B" => {
                arng = ARNG_B
            }
            "H" => {
                arng = ARNG_H
            }
            "S" => {
                arng = ARNG_S
            }
            "D" => {
                arng = ARNG_D
            }
            "Q" => {
                arng = ARNG_Q
            }
            "Z" => {
                arng = PRED_Z
            }
            "M" => {
                arng = PRED_M
            }
            _ => {
                if is_index and ext == "" {
                    a.reg = REG_PZELEM + (reg & 31) + (1 << 5)
                    a.index = num
                    return nil
                }
                return errors::new("invalid P register arrangement: " + ext)
            }
        }
        a.reg = REG_PARNGZM + (reg & 31) + (((arng & 15) << 5) as int16)
    } else if reg <= REG_V31 and reg >= REG_V0 {
        let (arng, elem) = read_arrangement(ext)
        if arng == -1 {
            return errors::new("unsupported simd register extension type: " + ext)
        }
        if elem and not is_index {
            return nil
        }
        let mutable err: Error = nil
        {
            (reg, err) = register_arrangement(reg, arng, is_index)
            if err != nil {
                return err
            }
        }
        a.reg = reg
        if is_index {
            a.index = num
        }
    } else {
        return errors::new("invalid register and extension combination")
    }
    return nil
}

//x:linkname read_arrangement cmd/internal/obj/arm64.readArrangement
// read_arrangement returns arrangement constant (or -1 for unknown arrangement)
// and a boolean flag specifying whether it refers to a vector element.
function read_arrangement(name: string) -> (int16, boolean) {
    when name is {
        "B8" => {
            return (ARNG_8_B, false)
        }
        "B16" => {
            return (ARNG_16_B, false)
        }
        "H4" => {
            return (ARNG_4_H, false)
        }
        "H8" => {
            return (ARNG_8_H, false)
        }
        "S2" => {
            return (ARNG_2_S, false)
        }
        "S4" => {
            return (ARNG_4_S, false)
        }
        "D1" => {
            return (ARNG_1_D, false)
        }
        "D2" => {
            return (ARNG_2_D, false)
        }
        "B" => {
            return (ARNG_B, true)
        }
        "H" => {
            return (ARNG_H, true)
        }
        "S" => {
            return (ARNG_S, true)
        }
        "D" => {
            return (ARNG_D, true)
        }
        "Q1" => {
            return (ARNG_1_Q, false)
        }
        _ => {
            return (-1, false)
        }
    }
}

//x:linkname register_arrangement cmd/internal/obj/arm64.RegisterArrangement
// register_arrangement encodes specified simd register number and arrangement.
export function register_arrangement(reg: int16, mutable arng: int16, is_index: boolean) -> (int16, Error) {
    arng &= 15
    let arrangement = arng << 5
    when arng is {
        ARNG_B | ARNG_H | ARNG_S | ARNG_D => {
            if not is_index {
                return (reg, nil)
            }
            return (REG_ELEM + (reg & 31) + arrangement, nil)
        }
        ARNG_16_B | ARNG_8_H | ARNG_4_S | ARNG_2_D | ARNG_8_B | ARNG_4_H | ARNG_2_S | ARNG_1_D | ARNG_1_Q => {
            if is_index {
                return (0, errors::new("invalid register extension"))
            }
            return (REG_ARNG + (reg & 31) + arrangement, nil)
        }
    }
    return (0, errors::new("unsupported simd register arrangement: " + fmt::sprint(arng)))
}

//x:linkname register_list_offset cmd/internal/obj/arm64.RegisterListOffset
// register_list_offset generates offset encoding according to AArch64 specification.
export function register_list_offset(first_reg: integer, reg_cnt: integer, arrangement: int64, scale: int16) -> (int64, Error) {
    let mutable offset = first_reg as int64
    if scale == 0 {
        when reg_cnt is {
            1 => {
                offset |= 0x7 << 12
            }
            2 => {
                offset |= 0xa << 12
            }
            3 => {
                offset |= 0x6 << 12
            }
            4 => {
                offset |= 0x2 << 12
            }
            _ => {
                return (0, errors::new("invalid register numbers in ARM64 register list"))
            }
        }
    } else {
        offset |= (scale as int64) << 12
    }
    offset |= arrangement
    offset |= obj::REG_LIST_ARM64_LO
    return (offset, nil)
}
