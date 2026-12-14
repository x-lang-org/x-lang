// Inferno utils/5l/span.c
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/5l/span.c
//
//	Copyright © 1994-1999 Lucent Technologies Inc.  All rights reserved.
//	Portions Copyright © 1995-1997 C H Forsyth (forsyth@terzarima.net)
//	Portions Copyright © 1997-1999 Vita Nuova Limited
//	Portions Copyright © 2000-2007 Vita Nuova Holdings Limited (www.vitanuova.com)
//	Portions Copyright © 2004,2006 Bruce Ellis
//	Portions Copyright © 2005-2007 C H Forsyth (forsyth@terzarima.net)
//	Revisions Copyright © 2000-2007 Lucent Technologies Inc. and others
//	Portions Copyright © 2009 The Go Authors. All rights reserved.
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

// Translated from go1.27.5 src/cmd/internal/obj/arm/asm5.go
module arm

import cmd.internal.obj
import cmd.internal.objabi
import fmt
import internal.buildcfg
import log
import math
import slices

// Ctxt5 holds state while assembling a single function.
// Each function gets a fresh ctxt5.
// This allows for multiple functions to be safely concurrently assembled.
struct Ctxt5 {
    ctxt: &obj::Link,
    newprog: obj::ProgAlloc,
    cursym: &obj::LSym,
    printp: &obj::Prog,
    blitrl: &obj::Prog,
    elitrl: &obj::Prog,
    autosize: int64,
    instoffset: int64,
    pc: int64,
    pool: struct { start: uint32, size: uint32, extra: uint32 },
}

export struct Optab {
    as: obj::As,
    a1: uint8,
    a2: int8,
    a3: uint8,
    type_: uint8,
    size: int8,
    param: int16,
    flag: int8,
    pcrelsiz: uint8,
    scond: uint8,
}

export type Opcross = [[[uint8; 32]; 2]; 32]

export const LFROM = 1 << 0

export const LTO = 1 << 1

export const LPOOL = 1 << 2

export const LPCREL = 1 << 3

let mutable optab: [Optab] = [Optab {
    as: obj::ATEXT,
    a1: C_ADDR,
    a2: C_NONE,
    a3: C_TEXTSIZE,
    type_: 0,
    size: 0,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: 0,
}, Optab { as: AADD, a1: C_REG, a2: C_REG, a3: C_REG, type_: 1, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AADD, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 1, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AAND, a1: C_REG, a2: C_REG, a3: C_REG, type_: 1, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AAND, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 1, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AORR, a1: C_REG, a2: C_REG, a3: C_REG, type_: 1, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AORR, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 1, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AMOVW, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 1, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AMVN, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 1, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: ACMP, a1: C_REG, a2: C_REG, a3: C_NONE, type_: 1, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AADD, a1: C_RCON, a2: C_REG, a3: C_REG, type_: 2, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AADD, a1: C_RCON, a2: C_NONE, a3: C_REG, type_: 2, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AAND, a1: C_RCON, a2: C_REG, a3: C_REG, type_: 2, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AAND, a1: C_RCON, a2: C_NONE, a3: C_REG, type_: 2, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AORR, a1: C_RCON, a2: C_REG, a3: C_REG, type_: 2, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AORR, a1: C_RCON, a2: C_NONE, a3: C_REG, type_: 2, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AMOVW, a1: C_RCON, a2: C_NONE, a3: C_REG, type_: 2, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AMVN, a1: C_RCON, a2: C_NONE, a3: C_REG, type_: 2, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: ACMP, a1: C_RCON, a2: C_REG, a3: C_NONE, type_: 2, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AADD, a1: C_SHIFT, a2: C_REG, a3: C_REG, type_: 3, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AADD, a1: C_SHIFT, a2: C_NONE, a3: C_REG, type_: 3, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AAND, a1: C_SHIFT, a2: C_REG, a3: C_REG, type_: 3, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AAND, a1: C_SHIFT, a2: C_NONE, a3: C_REG, type_: 3, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AORR, a1: C_SHIFT, a2: C_REG, a3: C_REG, type_: 3, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AORR, a1: C_SHIFT, a2: C_NONE, a3: C_REG, type_: 3, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AMVN, a1: C_SHIFT, a2: C_NONE, a3: C_REG, type_: 3, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: ACMP, a1: C_SHIFT, a2: C_REG, a3: C_NONE, type_: 3, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab {
    as: AMOVW,
    a1: C_RACON,
    a2: C_NONE,
    a3: C_REG,
    type_: 4,
    size: 4,
    param: REGSP,
    flag: 0,
    pcrelsiz: 0,
    scond: C_SBIT,
}, Optab { as: AB, a1: C_NONE, a2: C_NONE, a3: C_SBRA, type_: 5, size: 4, param: 0, flag: LPOOL, pcrelsiz: 0, scond: 0 }, Optab { as: ABL, a1: C_NONE, a2: C_NONE, a3: C_SBRA, type_: 5, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: ABX, a1: C_NONE, a2: C_NONE, a3: C_SBRA, type_: 74, size: 20, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: ABEQ, a1: C_NONE, a2: C_NONE, a3: C_SBRA, type_: 5, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: ABEQ, a1: C_RCON, a2: C_NONE, a3: C_SBRA, type_: 5, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AB, a1: C_NONE, a2: C_NONE, a3: C_ROREG, type_: 6, size: 4, param: 0, flag: LPOOL, pcrelsiz: 0, scond: 0 }, Optab { as: ABL, a1: C_NONE, a2: C_NONE, a3: C_ROREG, type_: 7, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: ABL, a1: C_REG, a2: C_NONE, a3: C_ROREG, type_: 7, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: ABX, a1: C_NONE, a2: C_NONE, a3: C_ROREG, type_: 75, size: 12, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: ABXRET, a1: C_NONE, a2: C_NONE, a3: C_ROREG, type_: 76, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: ASLL, a1: C_RCON, a2: C_REG, a3: C_REG, type_: 8, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: ASLL, a1: C_RCON, a2: C_NONE, a3: C_REG, type_: 8, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: ASLL, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 9, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: ASLL, a1: C_REG, a2: C_REG, a3: C_REG, type_: 9, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: ASWI, a1: C_NONE, a2: C_NONE, a3: C_NONE, type_: 10, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: ASWI, a1: C_NONE, a2: C_NONE, a3: C_LCON, type_: 10, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AWORD, a1: C_NONE, a2: C_NONE, a3: C_LCON, type_: 11, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab {
    as: AWORD,
    a1: C_NONE,
    a2: C_NONE,
    a3: C_LCONADDR,
    type_: 11,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: 0,
}, Optab { as: AWORD, a1: C_NONE, a2: C_NONE, a3: C_ADDR, type_: 11, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AWORD, a1: C_NONE, a2: C_NONE, a3: C_TLS_LE, type_: 103, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AWORD, a1: C_NONE, a2: C_NONE, a3: C_TLS_IE, type_: 104, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AMOVW, a1: C_NCON, a2: C_NONE, a3: C_REG, type_: 12, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AMOVW, a1: C_SCON, a2: C_NONE, a3: C_REG, type_: 12, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AMOVW, a1: C_LCON, a2: C_NONE, a3: C_REG, type_: 12, size: 4, param: 0, flag: LFROM, pcrelsiz: 0, scond: 0 }, Optab {
    as: AMOVW,
    a1: C_LCONADDR,
    a2: C_NONE,
    a3: C_REG,
    type_: 12,
    size: 4,
    param: 0,
    flag: LFROM | LPCREL,
    pcrelsiz: 4,
    scond: 0,
}, Optab { as: AMVN, a1: C_NCON, a2: C_NONE, a3: C_REG, type_: 12, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AADD, a1: C_NCON, a2: C_REG, a3: C_REG, type_: 13, size: 8, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AADD, a1: C_NCON, a2: C_NONE, a3: C_REG, type_: 13, size: 8, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AAND, a1: C_NCON, a2: C_REG, a3: C_REG, type_: 114, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab {
    as: AAND,
    a1: C_NCON,
    a2: C_NONE,
    a3: C_REG,
    type_: 114,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_SBIT,
}, Optab { as: AORR, a1: C_NCON, a2: C_REG, a3: C_REG, type_: 13, size: 8, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AORR, a1: C_NCON, a2: C_NONE, a3: C_REG, type_: 13, size: 8, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: ACMP, a1: C_NCON, a2: C_REG, a3: C_NONE, type_: 13, size: 8, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AADD, a1: C_SCON, a2: C_REG, a3: C_REG, type_: 13, size: 8, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AADD, a1: C_SCON, a2: C_NONE, a3: C_REG, type_: 13, size: 8, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AAND, a1: C_SCON, a2: C_REG, a3: C_REG, type_: 13, size: 8, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AAND, a1: C_SCON, a2: C_NONE, a3: C_REG, type_: 13, size: 8, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AORR, a1: C_SCON, a2: C_REG, a3: C_REG, type_: 13, size: 8, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AORR, a1: C_SCON, a2: C_NONE, a3: C_REG, type_: 13, size: 8, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AMVN, a1: C_SCON, a2: C_NONE, a3: C_REG, type_: 13, size: 8, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: ACMP, a1: C_SCON, a2: C_REG, a3: C_NONE, type_: 13, size: 8, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AADD, a1: C_RCON2_A, a2: C_REG, a3: C_REG, type_: 106, size: 8, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AADD, a1: C_RCON2_A, a2: C_NONE, a3: C_REG, type_: 106, size: 8, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AORR, a1: C_RCON2_A, a2: C_REG, a3: C_REG, type_: 106, size: 8, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AORR, a1: C_RCON2_A, a2: C_NONE, a3: C_REG, type_: 106, size: 8, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AADD, a1: C_RCON2_S, a2: C_REG, a3: C_REG, type_: 107, size: 8, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AADD, a1: C_RCON2_S, a2: C_NONE, a3: C_REG, type_: 107, size: 8, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab {
    as: AADD,
    a1: C_LCON,
    a2: C_REG,
    a3: C_REG,
    type_: 13,
    size: 8,
    param: 0,
    flag: LFROM,
    pcrelsiz: 0,
    scond: C_SBIT,
}, Optab {
    as: AADD,
    a1: C_LCON,
    a2: C_NONE,
    a3: C_REG,
    type_: 13,
    size: 8,
    param: 0,
    flag: LFROM,
    pcrelsiz: 0,
    scond: C_SBIT,
}, Optab {
    as: AAND,
    a1: C_LCON,
    a2: C_REG,
    a3: C_REG,
    type_: 13,
    size: 8,
    param: 0,
    flag: LFROM,
    pcrelsiz: 0,
    scond: C_SBIT,
}, Optab {
    as: AAND,
    a1: C_LCON,
    a2: C_NONE,
    a3: C_REG,
    type_: 13,
    size: 8,
    param: 0,
    flag: LFROM,
    pcrelsiz: 0,
    scond: C_SBIT,
}, Optab {
    as: AORR,
    a1: C_LCON,
    a2: C_REG,
    a3: C_REG,
    type_: 13,
    size: 8,
    param: 0,
    flag: LFROM,
    pcrelsiz: 0,
    scond: C_SBIT,
}, Optab {
    as: AORR,
    a1: C_LCON,
    a2: C_NONE,
    a3: C_REG,
    type_: 13,
    size: 8,
    param: 0,
    flag: LFROM,
    pcrelsiz: 0,
    scond: C_SBIT,
}, Optab { as: AMVN, a1: C_LCON, a2: C_NONE, a3: C_REG, type_: 13, size: 8, param: 0, flag: LFROM, pcrelsiz: 0, scond: 0 }, Optab { as: ACMP, a1: C_LCON, a2: C_REG, a3: C_NONE, type_: 13, size: 8, param: 0, flag: LFROM, pcrelsiz: 0, scond: 0 }, Optab { as: AMOVB, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 1, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AMOVBS, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 14, size: 8, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AMOVBU, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 58, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AMOVH, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 1, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AMOVHS, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 14, size: 8, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AMOVHU, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 14, size: 8, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AMUL, a1: C_REG, a2: C_REG, a3: C_REG, type_: 15, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: AMUL, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 15, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: C_SBIT }, Optab { as: ADIV, a1: C_REG, a2: C_REG, a3: C_REG, type_: 16, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: ADIV, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 16, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: ADIVHW, a1: C_REG, a2: C_REG, a3: C_REG, type_: 105, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: ADIVHW, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 105, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab {
    as: AMULL,
    a1: C_REG,
    a2: C_REG,
    a3: C_REGREG,
    type_: 17,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_SBIT,
}, Optab { as: ABFX, a1: C_LCON, a2: C_REG, a3: C_REG, type_: 18, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: ABFX, a1: C_LCON, a2: C_NONE, a3: C_REG, type_: 18, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab {
    as: AMOVW,
    a1: C_REG,
    a2: C_NONE,
    a3: C_SAUTO,
    type_: 20,
    size: 4,
    param: REGSP,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVW,
    a1: C_REG,
    a2: C_NONE,
    a3: C_SOREG,
    type_: 20,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVB,
    a1: C_REG,
    a2: C_NONE,
    a3: C_SAUTO,
    type_: 20,
    size: 4,
    param: REGSP,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVB,
    a1: C_REG,
    a2: C_NONE,
    a3: C_SOREG,
    type_: 20,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVBS,
    a1: C_REG,
    a2: C_NONE,
    a3: C_SAUTO,
    type_: 20,
    size: 4,
    param: REGSP,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVBS,
    a1: C_REG,
    a2: C_NONE,
    a3: C_SOREG,
    type_: 20,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVBU,
    a1: C_REG,
    a2: C_NONE,
    a3: C_SAUTO,
    type_: 20,
    size: 4,
    param: REGSP,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVBU,
    a1: C_REG,
    a2: C_NONE,
    a3: C_SOREG,
    type_: 20,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVW,
    a1: C_SAUTO,
    a2: C_NONE,
    a3: C_REG,
    type_: 21,
    size: 4,
    param: REGSP,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVW,
    a1: C_SOREG,
    a2: C_NONE,
    a3: C_REG,
    type_: 21,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVBU,
    a1: C_SAUTO,
    a2: C_NONE,
    a3: C_REG,
    type_: 21,
    size: 4,
    param: REGSP,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVBU,
    a1: C_SOREG,
    a2: C_NONE,
    a3: C_REG,
    type_: 21,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab { as: AXTAB, a1: C_SHIFT, a2: C_REG, a3: C_REG, type_: 22, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AXTAB, a1: C_SHIFT, a2: C_NONE, a3: C_REG, type_: 22, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab {
    as: AMOVW,
    a1: C_SHIFT,
    a2: C_NONE,
    a3: C_REG,
    type_: 23,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_SBIT,
}, Optab { as: AMOVB, a1: C_SHIFT, a2: C_NONE, a3: C_REG, type_: 23, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AMOVBS, a1: C_SHIFT, a2: C_NONE, a3: C_REG, type_: 23, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AMOVBU, a1: C_SHIFT, a2: C_NONE, a3: C_REG, type_: 23, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AMOVH, a1: C_SHIFT, a2: C_NONE, a3: C_REG, type_: 23, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AMOVHS, a1: C_SHIFT, a2: C_NONE, a3: C_REG, type_: 23, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AMOVHU, a1: C_SHIFT, a2: C_NONE, a3: C_REG, type_: 23, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab {
    as: AMOVW,
    a1: C_REG,
    a2: C_NONE,
    a3: C_LAUTO,
    type_: 30,
    size: 8,
    param: REGSP,
    flag: LTO,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVW,
    a1: C_REG,
    a2: C_NONE,
    a3: C_LOREG,
    type_: 30,
    size: 8,
    param: 0,
    flag: LTO,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVW,
    a1: C_REG,
    a2: C_NONE,
    a3: C_ADDR,
    type_: 64,
    size: 8,
    param: 0,
    flag: LTO | LPCREL,
    pcrelsiz: 4,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVB,
    a1: C_REG,
    a2: C_NONE,
    a3: C_LAUTO,
    type_: 30,
    size: 8,
    param: REGSP,
    flag: LTO,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVB,
    a1: C_REG,
    a2: C_NONE,
    a3: C_LOREG,
    type_: 30,
    size: 8,
    param: 0,
    flag: LTO,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVB,
    a1: C_REG,
    a2: C_NONE,
    a3: C_ADDR,
    type_: 64,
    size: 8,
    param: 0,
    flag: LTO | LPCREL,
    pcrelsiz: 4,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVBS,
    a1: C_REG,
    a2: C_NONE,
    a3: C_LAUTO,
    type_: 30,
    size: 8,
    param: REGSP,
    flag: LTO,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVBS,
    a1: C_REG,
    a2: C_NONE,
    a3: C_LOREG,
    type_: 30,
    size: 8,
    param: 0,
    flag: LTO,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVBS,
    a1: C_REG,
    a2: C_NONE,
    a3: C_ADDR,
    type_: 64,
    size: 8,
    param: 0,
    flag: LTO | LPCREL,
    pcrelsiz: 4,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVBU,
    a1: C_REG,
    a2: C_NONE,
    a3: C_LAUTO,
    type_: 30,
    size: 8,
    param: REGSP,
    flag: LTO,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVBU,
    a1: C_REG,
    a2: C_NONE,
    a3: C_LOREG,
    type_: 30,
    size: 8,
    param: 0,
    flag: LTO,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVBU,
    a1: C_REG,
    a2: C_NONE,
    a3: C_ADDR,
    type_: 64,
    size: 8,
    param: 0,
    flag: LTO | LPCREL,
    pcrelsiz: 4,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVW,
    a1: C_TLS_LE,
    a2: C_NONE,
    a3: C_REG,
    type_: 101,
    size: 4,
    param: 0,
    flag: LFROM,
    pcrelsiz: 0,
    scond: 0,
}, Optab {
    as: AMOVW,
    a1: C_TLS_IE,
    a2: C_NONE,
    a3: C_REG,
    type_: 102,
    size: 8,
    param: 0,
    flag: LFROM,
    pcrelsiz: 0,
    scond: 0,
}, Optab {
    as: AMOVW,
    a1: C_LAUTO,
    a2: C_NONE,
    a3: C_REG,
    type_: 31,
    size: 8,
    param: REGSP,
    flag: LFROM,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVW,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_REG,
    type_: 31,
    size: 8,
    param: 0,
    flag: LFROM,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVW,
    a1: C_ADDR,
    a2: C_NONE,
    a3: C_REG,
    type_: 65,
    size: 8,
    param: 0,
    flag: LFROM | LPCREL,
    pcrelsiz: 4,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVBU,
    a1: C_LAUTO,
    a2: C_NONE,
    a3: C_REG,
    type_: 31,
    size: 8,
    param: REGSP,
    flag: LFROM,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVBU,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_REG,
    type_: 31,
    size: 8,
    param: 0,
    flag: LFROM,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVBU,
    a1: C_ADDR,
    a2: C_NONE,
    a3: C_REG,
    type_: 65,
    size: 8,
    param: 0,
    flag: LFROM | LPCREL,
    pcrelsiz: 4,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVW,
    a1: C_LACON,
    a2: C_NONE,
    a3: C_REG,
    type_: 34,
    size: 8,
    param: REGSP,
    flag: LFROM,
    pcrelsiz: 0,
    scond: C_SBIT,
}, Optab { as: AMOVW, a1: C_PSR, a2: C_NONE, a3: C_REG, type_: 35, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AMOVW, a1: C_REG, a2: C_NONE, a3: C_PSR, type_: 36, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AMOVW, a1: C_RCON, a2: C_NONE, a3: C_PSR, type_: 37, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab {
    as: AMOVM,
    a1: C_REGLIST,
    a2: C_NONE,
    a3: C_SOREG,
    type_: 38,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVM,
    a1: C_SOREG,
    a2: C_NONE,
    a3: C_REGLIST,
    type_: 39,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab { as: ASWPW, a1: C_SOREG, a2: C_REG, a3: C_REG, type_: 40, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: ARFE, a1: C_NONE, a2: C_NONE, a3: C_NONE, type_: 41, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab {
    as: AMOVF,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_FAUTO,
    type_: 50,
    size: 4,
    param: REGSP,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVF,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_FOREG,
    type_: 50,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVF,
    a1: C_FAUTO,
    a2: C_NONE,
    a3: C_FREG,
    type_: 51,
    size: 4,
    param: REGSP,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVF,
    a1: C_FOREG,
    a2: C_NONE,
    a3: C_FREG,
    type_: 51,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVF,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_LAUTO,
    type_: 52,
    size: 12,
    param: REGSP,
    flag: LTO,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVF,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_LOREG,
    type_: 52,
    size: 12,
    param: 0,
    flag: LTO,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVF,
    a1: C_LAUTO,
    a2: C_NONE,
    a3: C_FREG,
    type_: 53,
    size: 12,
    param: REGSP,
    flag: LFROM,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVF,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_FREG,
    type_: 53,
    size: 12,
    param: 0,
    flag: LFROM,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVF,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_ADDR,
    type_: 68,
    size: 8,
    param: 0,
    flag: LTO | LPCREL,
    pcrelsiz: 4,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVF,
    a1: C_ADDR,
    a2: C_NONE,
    a3: C_FREG,
    type_: 69,
    size: 8,
    param: 0,
    flag: LFROM | LPCREL,
    pcrelsiz: 4,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab { as: AADDF, a1: C_FREG, a2: C_NONE, a3: C_FREG, type_: 54, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AADDF, a1: C_FREG, a2: C_FREG, a3: C_FREG, type_: 54, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AMOVF, a1: C_FREG, a2: C_NONE, a3: C_FREG, type_: 55, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: ANEGF, a1: C_FREG, a2: C_NONE, a3: C_FREG, type_: 55, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AMOVW, a1: C_REG, a2: C_NONE, a3: C_FCR, type_: 56, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AMOVW, a1: C_FCR, a2: C_NONE, a3: C_REG, type_: 57, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab {
    as: AMOVW,
    a1: C_SHIFTADDR,
    a2: C_NONE,
    a3: C_REG,
    type_: 59,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVBU,
    a1: C_SHIFTADDR,
    a2: C_NONE,
    a3: C_REG,
    type_: 59,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVB,
    a1: C_SHIFTADDR,
    a2: C_NONE,
    a3: C_REG,
    type_: 60,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVBS,
    a1: C_SHIFTADDR,
    a2: C_NONE,
    a3: C_REG,
    type_: 60,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVH,
    a1: C_SHIFTADDR,
    a2: C_NONE,
    a3: C_REG,
    type_: 60,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVHS,
    a1: C_SHIFTADDR,
    a2: C_NONE,
    a3: C_REG,
    type_: 60,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVHU,
    a1: C_SHIFTADDR,
    a2: C_NONE,
    a3: C_REG,
    type_: 60,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVW,
    a1: C_REG,
    a2: C_NONE,
    a3: C_SHIFTADDR,
    type_: 61,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVB,
    a1: C_REG,
    a2: C_NONE,
    a3: C_SHIFTADDR,
    type_: 61,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVBS,
    a1: C_REG,
    a2: C_NONE,
    a3: C_SHIFTADDR,
    type_: 61,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVBU,
    a1: C_REG,
    a2: C_NONE,
    a3: C_SHIFTADDR,
    type_: 61,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVH,
    a1: C_REG,
    a2: C_NONE,
    a3: C_SHIFTADDR,
    type_: 62,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVHS,
    a1: C_REG,
    a2: C_NONE,
    a3: C_SHIFTADDR,
    type_: 62,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVHU,
    a1: C_REG,
    a2: C_NONE,
    a3: C_SHIFTADDR,
    type_: 62,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVH,
    a1: C_REG,
    a2: C_NONE,
    a3: C_HAUTO,
    type_: 70,
    size: 4,
    param: REGSP,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVH,
    a1: C_REG,
    a2: C_NONE,
    a3: C_HOREG,
    type_: 70,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVHS,
    a1: C_REG,
    a2: C_NONE,
    a3: C_HAUTO,
    type_: 70,
    size: 4,
    param: REGSP,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVHS,
    a1: C_REG,
    a2: C_NONE,
    a3: C_HOREG,
    type_: 70,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVHU,
    a1: C_REG,
    a2: C_NONE,
    a3: C_HAUTO,
    type_: 70,
    size: 4,
    param: REGSP,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVHU,
    a1: C_REG,
    a2: C_NONE,
    a3: C_HOREG,
    type_: 70,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVB,
    a1: C_HAUTO,
    a2: C_NONE,
    a3: C_REG,
    type_: 71,
    size: 4,
    param: REGSP,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVB,
    a1: C_HOREG,
    a2: C_NONE,
    a3: C_REG,
    type_: 71,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVBS,
    a1: C_HAUTO,
    a2: C_NONE,
    a3: C_REG,
    type_: 71,
    size: 4,
    param: REGSP,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVBS,
    a1: C_HOREG,
    a2: C_NONE,
    a3: C_REG,
    type_: 71,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVH,
    a1: C_HAUTO,
    a2: C_NONE,
    a3: C_REG,
    type_: 71,
    size: 4,
    param: REGSP,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVH,
    a1: C_HOREG,
    a2: C_NONE,
    a3: C_REG,
    type_: 71,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVHS,
    a1: C_HAUTO,
    a2: C_NONE,
    a3: C_REG,
    type_: 71,
    size: 4,
    param: REGSP,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVHS,
    a1: C_HOREG,
    a2: C_NONE,
    a3: C_REG,
    type_: 71,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVHU,
    a1: C_HAUTO,
    a2: C_NONE,
    a3: C_REG,
    type_: 71,
    size: 4,
    param: REGSP,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVHU,
    a1: C_HOREG,
    a2: C_NONE,
    a3: C_REG,
    type_: 71,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVH,
    a1: C_REG,
    a2: C_NONE,
    a3: C_LAUTO,
    type_: 72,
    size: 8,
    param: REGSP,
    flag: LTO,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVH,
    a1: C_REG,
    a2: C_NONE,
    a3: C_LOREG,
    type_: 72,
    size: 8,
    param: 0,
    flag: LTO,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVH,
    a1: C_REG,
    a2: C_NONE,
    a3: C_ADDR,
    type_: 94,
    size: 8,
    param: 0,
    flag: LTO | LPCREL,
    pcrelsiz: 4,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVHS,
    a1: C_REG,
    a2: C_NONE,
    a3: C_LAUTO,
    type_: 72,
    size: 8,
    param: REGSP,
    flag: LTO,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVHS,
    a1: C_REG,
    a2: C_NONE,
    a3: C_LOREG,
    type_: 72,
    size: 8,
    param: 0,
    flag: LTO,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVHS,
    a1: C_REG,
    a2: C_NONE,
    a3: C_ADDR,
    type_: 94,
    size: 8,
    param: 0,
    flag: LTO | LPCREL,
    pcrelsiz: 4,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVHU,
    a1: C_REG,
    a2: C_NONE,
    a3: C_LAUTO,
    type_: 72,
    size: 8,
    param: REGSP,
    flag: LTO,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVHU,
    a1: C_REG,
    a2: C_NONE,
    a3: C_LOREG,
    type_: 72,
    size: 8,
    param: 0,
    flag: LTO,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVHU,
    a1: C_REG,
    a2: C_NONE,
    a3: C_ADDR,
    type_: 94,
    size: 8,
    param: 0,
    flag: LTO | LPCREL,
    pcrelsiz: 4,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVB,
    a1: C_LAUTO,
    a2: C_NONE,
    a3: C_REG,
    type_: 73,
    size: 8,
    param: REGSP,
    flag: LFROM,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVB,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_REG,
    type_: 73,
    size: 8,
    param: 0,
    flag: LFROM,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVB,
    a1: C_ADDR,
    a2: C_NONE,
    a3: C_REG,
    type_: 93,
    size: 8,
    param: 0,
    flag: LFROM | LPCREL,
    pcrelsiz: 4,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVBS,
    a1: C_LAUTO,
    a2: C_NONE,
    a3: C_REG,
    type_: 73,
    size: 8,
    param: REGSP,
    flag: LFROM,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVBS,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_REG,
    type_: 73,
    size: 8,
    param: 0,
    flag: LFROM,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVBS,
    a1: C_ADDR,
    a2: C_NONE,
    a3: C_REG,
    type_: 93,
    size: 8,
    param: 0,
    flag: LFROM | LPCREL,
    pcrelsiz: 4,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVH,
    a1: C_LAUTO,
    a2: C_NONE,
    a3: C_REG,
    type_: 73,
    size: 8,
    param: REGSP,
    flag: LFROM,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVH,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_REG,
    type_: 73,
    size: 8,
    param: 0,
    flag: LFROM,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVH,
    a1: C_ADDR,
    a2: C_NONE,
    a3: C_REG,
    type_: 93,
    size: 8,
    param: 0,
    flag: LFROM | LPCREL,
    pcrelsiz: 4,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVHS,
    a1: C_LAUTO,
    a2: C_NONE,
    a3: C_REG,
    type_: 73,
    size: 8,
    param: REGSP,
    flag: LFROM,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVHS,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_REG,
    type_: 73,
    size: 8,
    param: 0,
    flag: LFROM,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVHS,
    a1: C_ADDR,
    a2: C_NONE,
    a3: C_REG,
    type_: 93,
    size: 8,
    param: 0,
    flag: LFROM | LPCREL,
    pcrelsiz: 4,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVHU,
    a1: C_LAUTO,
    a2: C_NONE,
    a3: C_REG,
    type_: 73,
    size: 8,
    param: REGSP,
    flag: LFROM,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVHU,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_REG,
    type_: 73,
    size: 8,
    param: 0,
    flag: LFROM,
    pcrelsiz: 0,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab {
    as: AMOVHU,
    a1: C_ADDR,
    a2: C_NONE,
    a3: C_REG,
    type_: 93,
    size: 8,
    param: 0,
    flag: LFROM | LPCREL,
    pcrelsiz: 4,
    scond: C_PBIT | C_WBIT | C_UBIT,
}, Optab { as: ALDREX, a1: C_SOREG, a2: C_NONE, a3: C_REG, type_: 77, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: ASTREX, a1: C_SOREG, a2: C_REG, a3: C_REG, type_: 78, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: ADMB, a1: C_NONE, a2: C_NONE, a3: C_NONE, type_: 110, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: ADMB, a1: C_LCON, a2: C_NONE, a3: C_NONE, type_: 110, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: ADMB, a1: C_SPR, a2: C_NONE, a3: C_NONE, type_: 110, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AMOVF, a1: C_ZFCON, a2: C_NONE, a3: C_FREG, type_: 80, size: 8, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AMOVF, a1: C_SFCON, a2: C_NONE, a3: C_FREG, type_: 81, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: ACMPF, a1: C_FREG, a2: C_FREG, a3: C_NONE, type_: 82, size: 8, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: ACMPF, a1: C_FREG, a2: C_NONE, a3: C_NONE, type_: 83, size: 8, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab {
    as: AMOVFW,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_FREG,
    type_: 84,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_UBIT,
}, Optab {
    as: AMOVWF,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_FREG,
    type_: 85,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_UBIT,
}, Optab {
    as: AMOVFW,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_REG,
    type_: 86,
    size: 8,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_UBIT,
}, Optab {
    as: AMOVWF,
    a1: C_REG,
    a2: C_NONE,
    a3: C_FREG,
    type_: 87,
    size: 8,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_UBIT,
}, Optab { as: AMOVW, a1: C_REG, a2: C_NONE, a3: C_FREG, type_: 88, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AMOVW, a1: C_FREG, a2: C_NONE, a3: C_REG, type_: 89, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: ALDREXD, a1: C_SOREG, a2: C_NONE, a3: C_REG, type_: 91, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: ALDREXB, a1: C_SOREG, a2: C_NONE, a3: C_REG, type_: 91, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: ASTREXD, a1: C_SOREG, a2: C_REG, a3: C_REG, type_: 92, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: ASTREXB, a1: C_SOREG, a2: C_REG, a3: C_REG, type_: 92, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: APLD, a1: C_SOREG, a2: C_NONE, a3: C_NONE, type_: 95, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab {
    as: obj::AUNDEF,
    a1: C_NONE,
    a2: C_NONE,
    a3: C_NONE,
    type_: 96,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: 0,
}, Optab { as: ACLZ, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 97, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: AMULWT, a1: C_REG, a2: C_REG, a3: C_REG, type_: 98, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab {
    as: AMULA,
    a1: C_REG,
    a2: C_REG,
    a3: C_REGREG2,
    type_: 99,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: C_SBIT,
}, Optab { as: AMULAWT, a1: C_REG, a2: C_REG, a3: C_REGREG2, type_: 99, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab {
    as: obj::APCDATA,
    a1: C_LCON,
    a2: C_NONE,
    a3: C_LCON,
    type_: 0,
    size: 0,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: 0,
}, Optab {
    as: obj::AFUNCDATA,
    a1: C_LCON,
    a2: C_NONE,
    a3: C_ADDR,
    type_: 0,
    size: 0,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: 0,
}, Optab { as: obj::ANOP, a1: C_NONE, a2: C_NONE, a3: C_NONE, type_: 0, size: 0, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: obj::ANOP, a1: C_LCON, a2: C_NONE, a3: C_NONE, type_: 0, size: 0, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: obj::ANOP, a1: C_REG, a2: C_NONE, a3: C_NONE, type_: 0, size: 0, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab { as: obj::ANOP, a1: C_FREG, a2: C_NONE, a3: C_NONE, type_: 0, size: 0, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }, Optab {
    as: obj::ADUFFZERO,
    a1: C_NONE,
    a2: C_NONE,
    a3: C_SBRA,
    type_: 5,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: 0,
}, Optab {
    as: obj::ADUFFCOPY,
    a1: C_NONE,
    a2: C_NONE,
    a3: C_SBRA,
    type_: 5,
    size: 4,
    param: 0,
    flag: 0,
    pcrelsiz: 0,
    scond: 0,
}, Optab { as: obj::AXXX, a1: C_NONE, a2: C_NONE, a3: C_NONE, type_: 0, size: 4, param: 0, flag: 0, pcrelsiz: 0, scond: 0 }]

let mb_op: [struct { reg: int16, enc: uint32 }] = [
    struct { reg: int16, enc: uint32 } { reg: REG_MB_SY, enc: 15 },
    struct { reg: int16, enc: uint32 } { reg: REG_MB_ST, enc: 14 },
    struct { reg: int16, enc: uint32 } { reg: REG_MB_ISH, enc: 11 },
    struct { reg: int16, enc: uint32 } { reg: REG_MB_ISHST, enc: 10 },
    struct { reg: int16, enc: uint32 } { reg: REG_MB_NSH, enc: 7 },
    struct { reg: int16, enc: uint32 } { reg: REG_MB_NSHST, enc: 6 },
    struct { reg: int16, enc: uint32 } { reg: REG_MB_OSH, enc: 3 },
    struct { reg: int16, enc: uint32 } { reg: REG_MB_OSHST, enc: 2 }
]

let mutable oprange: [[Optab]; 152] = ([[Optab]; 152])::zero()

let mutable xcmp: [[boolean; 45]; 45] = ([[boolean; 45]; 45])::zero()

let mutable symdiv: &obj::LSym = nil

let mutable symdivu: &obj::LSym = nil

let mutable symmod: &obj::LSym = nil

let mutable symmodu: &obj::LSym = nil

function check_suffix(mutable c: &Ctxt5, p: &obj::Prog, o: &Optab) {
    if p.scond & C_SBIT != 0 and o.scond & C_SBIT == 0 {
        c.ctxt.diag("invalid .S suffix: %v", p)
    }
    if p.scond & C_PBIT != 0 and o.scond & C_PBIT == 0 {
        c.ctxt.diag("invalid .P suffix: %v", p)
    }
    if p.scond & C_WBIT != 0 and o.scond & C_WBIT == 0 {
        c.ctxt.diag("invalid .W suffix: %v", p)
    }
    if p.scond & C_UBIT != 0 and o.scond & C_UBIT == 0 {
        c.ctxt.diag("invalid .U suffix: %v", p)
    }
}

function span5(mutable ctxt: &obj::Link, mutable cursym: &obj::LSym, newprog: obj::ProgAlloc) {
    if ctxt.retpoline {
        ctxt.diag("-spectre=ret not supported on arm")
        ctxt.retpoline = false
    }
    let mutable p: &obj::Prog = nil
    let mutable op: &obj::Prog = nil
    p = cursym.func().text
    if p == nil or p.link == nil {
        return
    }
    if oprange[AAND & obj::A_MASK] == nil {
        ctxt.diag("arm ops not initialized, call arm.buildop first")
    }
    let mutable c = Ctxt5 { ctxt: ctxt, newprog: newprog, cursym: cursym, autosize: p.to.offset + 4 }
    let mutable pc = 0 as int32
    op = p
    p = p.link
    let mutable m: integer = 0
    let mutable o: &Optab = nil
    while p != nil or c.blitrl != nil {
        if p == nil {
            if c.checkpool(op, pc) {
                p = op
                (op, p) = (p, p.link)
                continue
            }
            ctxt.diag("internal inconsistency")
            break
        }
        p.pc = pc as int64
        o = c.oplook(p)
        m = o.size as integer
        if m % 4 != 0 or p.pc % 4 != 0 {
            ctxt.diag("!pc invalid: %v size=%d", p, m)
        }
        if c.blitrl != nil {
            if c.checkpool(op, pc + (m as int32)) {
                p = op
                (op, p) = (p, p.link)
                continue
            }
        }
        if m == 0 and p.as != obj::AFUNCDATA and p.as != obj::APCDATA and p.as != obj::ANOP {
            ctxt.diag("zero-width instruction\n%v", p)
            (op, p) = (p, p.link)
            continue
        }
        when o.flag & (LFROM | LTO | LPOOL) is {
            LFROM => {
                c.addpool(p, &p.from)
            }
            LTO => {
                c.addpool(p, &p.to)
            }
            LPOOL => {
                if p.scond & C_SCOND == C_SCOND_NONE {
                    c.flushpool(p, 0, 0)
                }
            }
        }
        if p.as == AMOVW and p.to.type == obj::TYPE_REG and p.to.reg == REGPC and p.scond & C_SCOND == C_SCOND_NONE {
            c.flushpool(p, 0, 0)
        }
        pc += m as int32
        (op, p) = (p, p.link)
    }
    c.cursym.size = pc as int64
    let mutable times = 0
    let mutable bflag: integer = 0
    let mutable opc: int32 = 0
    let out: [uint32; 9] = ([uint32; 9])::zero()
    loop {
        bflag = 0
        pc = 0
        times += 1
        c.cursym.func().text.pc = 0
        {
            p = c.cursym.func().text
            while p != nil {
                o = c.oplook(p)
                if pc as int64 > p.pc {
                    p.pc = pc as int64
                }
                opc = p.pc as int32
                m = o.size as integer
                if p.pc != opc as int64 {
                    bflag = 1
                }
                pc = (p.pc + (m as int64)) as int32
                if m % 4 != 0 or p.pc % 4 != 0 {
                    ctxt.diag("pc invalid: %v size=%d", p, m)
                }
                if m / 4 > out.length() {
                    ctxt.diag("instruction size too large: %d > %d", m / 4, out.length())
                }
                if m == 0 and p.as != obj::AFUNCDATA and p.as != obj::APCDATA and p.as != obj::ANOP {
                    if p.as == obj::ATEXT {
                        c.autosize = p.to.offset + 4
                        p = p.link
                        continue
                    }
                    ctxt.diag("zero-width instruction\n%v", p)
                    p = p.link
                    continue
                }
                p = p.link
            }
        }
        c.cursym.size = pc as int64
        if bflag == 0 {
            break
        }
    }
    if pc % 4 != 0 {
        ctxt.diag("sym->size=%d, invalid", pc)
    }
    p = c.cursym.func().text
    c.autosize = p.to.offset + 4
    c.cursym.grow(c.cursym.size)
    let mutable bp = c.cursym.p
    pc = p.pc as int32
    let mutable v: integer = 0
    {
        p = p.link
        while p != nil {
            c.pc = p.pc
            o = c.oplook(p)
            opc = p.pc as int32
            c.asmout(p, o, out[..])
            m = o.size as integer
            if m % 4 != 0 or p.pc % 4 != 0 {
                ctxt.diag("final stage: pc invalid: %v size=%d", p, m)
            }
            if pc as int64 > p.pc {
                ctxt.diag("PC padding invalid: want %d, has %d: %v", p.pc, pc, p)
            }
            while pc as int64 != p.pc {
                bp[0] = 0x00
                bp = bp[1..]
                bp[0] = 0x00
                bp = bp[1..]
                bp[0] = 0xa0
                bp = bp[1..]
                bp[0] = 0xe1
                bp = bp[1..]
                pc += 4
            }
            {
                let mutable i = 0
                while i < m / 4 {
                    v = out[i] as integer
                    bp[0] = v as byte
                    bp = bp[1..]
                    bp[0] = (v >> 8) as byte
                    bp = bp[1..]
                    bp[0] = (v >> 16) as byte
                    bp = bp[1..]
                    bp[0] = (v >> 24) as byte
                    bp = bp[1..]
                    i += 1
                }
            }
            pc += m as int32
            p = p.link
        }
    }
}

// Ctxt5.checkpool flushes the literal pool when the first reference to
// it threatens to go out of range of a 12-bit PC-relative offset.
// nextpc is the tentative next PC at which the pool could be emitted.
// checkpool should be called *before* emitting the instruction that
// would cause the PC to reach nextpc.
// If nextpc is too far from the first pool reference, checkpool will
// flush the pool immediately after p.
// The caller should resume processing a p.Link.
function (mutable c: &Ctxt5).checkpool(p: &obj::Prog, nextpc: int32) -> boolean {
    let mutable pool_last = nextpc
    pool_last += 4
    pool_last += (c.pool.size as int32) - 4
    let ref_pc = c.pool.start as int32
    let v = pool_last - ref_pc - 8
    if c.pool.size >= 0xff0 or immaddr(v) == 0 {
        return c.flushpool(p, 1, 0)
    } else if p.link == nil {
        return c.flushpool(p, 2, 0)
    }
    return false
}

function (mutable c: &Ctxt5).flushpool(mutable p: &obj::Prog, skip: integer, force: integer) -> boolean {
    if c.blitrl != nil {
        if skip != 0 {
            if false and skip == 1 {
                fmt::printf("note: flush literal pool at %x: len=%d ref=%x\n", (p.pc + 4) as uint64, c.pool.size, c.pool.start)
            }
            let mutable q = c.newprog()
            q.as = AB
            q.to.type = obj::TYPE_BRANCH
            q.to.set_target(p.link)
            q.link = c.blitrl
            q.pos = p.pos
            c.blitrl = q
        } else if force == 0 and p.pc + (c.pool.size as int64) - (c.pool.start as int64) < 2048 {
            return false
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
        c.pool.extra = 0
        return true
    }
    return false
}

function (mutable c: &Ctxt5).addpool(mutable p: &obj::Prog, a: &obj::Addr) {
    let mutable t = c.newprog()
    t.as = AWORD
    when c.aclass(a) is {
        C_HOREG | C_FOREG | C_HFOREG | C_SOREG | C_ROREG | C_SROREG | C_LOREG | C_HAUTO | C_FAUTO | C_HFAUTO | C_SAUTO | C_LAUTO | C_LACON => {
            t.to.type = obj::TYPE_CONST
            t.to.offset = c.instoffset
        }
        _ => {
            t.to.offset = a.offset
            t.to.sym = a.sym
            t.to.type = a.type
            t.to.name = a.name
            if c.ctxt.flag_shared and t.to.sym != nil {
                t.rel = p
            }
        }
    }
    if t.rel == nil {
        {
            let mutable q = c.blitrl
            while q != nil {
                if q.rel == nil and q.to == t.to {
                    p.pool = q
                    return
                }
                q = q.link
            }
        }
    }
    let mutable q = c.newprog()
    *q = *t
    q.pc = c.pool.size as int64
    if c.blitrl == nil {
        c.blitrl = q
        c.pool.start = p.pc as uint32
    } else {
        c.elitrl.link = q
    }
    c.elitrl = q
    c.pool.size += 4
    p.pool = q
}

function (mutable c: &Ctxt5).regoff(a: &obj::Addr) -> int32 {
    c.instoffset = 0
    c.aclass(a)
    return c.instoffset as int32
}

function immrot(mutable v: uint32) -> int32 {
    {
        let mutable i = 0
        while i < 16 {
            if v & ~(0xff as uint32) == 0 {
                return ((((i as int32) << 8) as uint32) | v | (1 << 25)) as int32
            }
            v = (v << 2) | (v >> 30)
            i += 1
        }
    }
    return 0
}

// immrot2a returns bits encoding the immediate constant fields of two instructions,
// such that the encoded constants x, y satisfy x|y==v, x&y==0.
// Returns 0,0 if no such decomposition of v exists.
function immrot2a(v: uint32) -> (uint32, uint32) {
    {
        let mutable i = 1 as uint
        while i < 32 {
            let m = ((1 << i) - 1) as uint32
            {
                let x = immrot(v & m)
                let y = immrot(v & ~m)
                if x != 0 and y != 0 {
                    return (x as uint32, y as uint32)
                }
            }
            i += 1
        }
    }
    return (0, 0)
}

// immrot2s returns bits encoding the immediate constant fields of two instructions,
// such that the encoded constants y, x satisfy y-x==v, y&x==0.
// Returns 0,0 if no such decomposition of v exists.
function immrot2s(v: uint32) -> (uint32, uint32) {
    if immrot(v) != 0 {
        return (v, 0)
    }
    let mutable i: uint32 = 0
    {
        i = 2
        while i < 32 {
            if v & ((1 << i) - 1) != 0 {
                break
            }
            i += 2
        }
    }
    i += 6
    let mutable x = (1 << i) - (v & ((1 << i) - 1))
    let mutable y = v + x
    {
        (y, x) = (immrot(y) as uint32, immrot(x) as uint32)
        if y != 0 and x != 0 {
            return (y, x)
        }
    }
    return (0, 0)
}

function immaddr(v: int32) -> int32 {
    if v >= 0 and v <= 0xfff {
        return (v & 0xfff) | (1 << 24) | (1 << 23)
    }
    if v >= -0xfff and v < 0 {
        return (-v & 0xfff) | (1 << 24)
    }
    return 0
}

function immfloat(v: int32) -> boolean {
    return v & 0xC03 == 0
}

function immhalf(v: int32) -> boolean {
    if v >= 0 and v <= 0xff {
        return v | (1 << 24) | (1 << 23) != 0
    }
    if v >= -0xff and v < 0 {
        return (-v & 0xff) | (1 << 24) != 0
    }
    return false
}

function (mutable c: &Ctxt5).aclass(mutable a: &obj::Addr) -> integer {
    when a.type is {
        obj::TYPE_NONE => {
            return C_NONE
        }
        obj::TYPE_REG => {
            c.instoffset = 0
            if REG_R0 <= a.reg and a.reg <= REG_R15 {
                return C_REG
            }
            if REG_F0 <= a.reg and a.reg <= REG_F15 {
                return C_FREG
            }
            if a.reg == REG_FPSR or a.reg == REG_FPCR {
                return C_FCR
            }
            if a.reg == REG_CPSR or a.reg == REG_SPSR {
                return C_PSR
            }
            if a.reg >= REG_SPECIAL {
                return C_SPR
            }
            return C_GOK
        }
        obj::TYPE_REGREG => {
            return C_REGREG
        }
        obj::TYPE_REGREG2 => {
            return C_REGREG2
        }
        obj::TYPE_REGLIST => {
            return C_REGLIST
        }
        obj::TYPE_SHIFT => {
            if a.reg == 0 {
                return C_SHIFT
            } else {
                return C_SHIFTADDR
            }
        }
        obj::TYPE_MEM => {
            when a.name is {
                obj::NAME_EXTERN | obj::NAME_GOTREF | obj::NAME_STATIC => {
                    if a.sym == nil or a.sym.name == "" {
                        fmt::printf("null sym external\n")
                        return C_GOK
                    }
                    c.instoffset = 0
                    if a.sym.type == objabi::STLSBSS {
                        if c.ctxt.flag_shared {
                            return C_TLS_IE
                        } else {
                            return C_TLS_LE
                        }
                    }
                    return C_ADDR
                }
                obj::NAME_AUTO => {
                    if a.reg == REGSP {
                        a.reg = obj::REG_NONE
                    }
                    c.instoffset = c.autosize + a.offset
                    {
                        let t = immaddr(c.instoffset as int32)
                        if t != 0 {
                            if immhalf(c.instoffset as int32) {
                                if immfloat(t) {
                                    return C_HFAUTO
                                }
                                return C_HAUTO
                            }
                            if immfloat(t) {
                                return C_FAUTO
                            }
                            return C_SAUTO
                        }
                    }
                    return C_LAUTO
                }
                obj::NAME_PARAM => {
                    if a.reg == REGSP {
                        a.reg = obj::REG_NONE
                    }
                    c.instoffset = c.autosize + a.offset + 4
                    {
                        let t = immaddr(c.instoffset as int32)
                        if t != 0 {
                            if immhalf(c.instoffset as int32) {
                                if immfloat(t) {
                                    return C_HFAUTO
                                }
                                return C_HAUTO
                            }
                            if immfloat(t) {
                                return C_FAUTO
                            }
                            return C_SAUTO
                        }
                    }
                    return C_LAUTO
                }
                obj::NAME_NONE => {
                    c.instoffset = a.offset
                    {
                        let t = immaddr(c.instoffset as int32)
                        if t != 0 {
                            if immhalf(c.instoffset as int32) {
                                if immfloat(t) {
                                    return C_HFOREG
                                }
                                return C_HOREG
                            }
                            if immfloat(t) {
                                return C_FOREG
                            }
                            if immrot(c.instoffset as uint32) != 0 {
                                return C_SROREG
                            }
                            if immhalf(c.instoffset as int32) {
                                return C_HOREG
                            }
                            return C_SOREG
                        }
                    }
                    if immrot(c.instoffset as uint32) != 0 {
                        return C_ROREG
                    }
                    return C_LOREG
                }
            }
            return C_GOK
        }
        obj::TYPE_FCONST => {
            if c.chipzero5(assert_as<float>(a.val)) >= 0 {
                return C_ZFCON
            }
            if c.chipfloat5(assert_as<float>(a.val)) >= 0 {
                return C_SFCON
            }
            return C_LFCON
        }
        obj::TYPE_TEXTSIZE => {
            return C_TEXTSIZE
        }
        obj::TYPE_CONST | obj::TYPE_ADDR => {
            when a.name is {
                obj::NAME_NONE => {
                    c.instoffset = a.offset
                    if a.reg != 0 {
                        return c.aconsize()
                    }
                    if immrot(c.instoffset as uint32) != 0 {
                        return C_RCON
                    }
                    if immrot(~(c.instoffset as uint32)) != 0 {
                        return C_NCON
                    }
                    if c.instoffset as uint32 <= 0xffff and buildcfg::goarm.version == 7 {
                        return C_SCON
                    }
                    {
                        let (x, y) = immrot2a(c.instoffset as uint32)
                        if x != 0 and y != 0 {
                            return C_RCON2_A
                        }
                    }
                    {
                        let (y, x) = immrot2s(c.instoffset as uint32)
                        if x != 0 and y != 0 {
                            return C_RCON2_S
                        }
                    }
                    return C_LCON
                }
                obj::NAME_EXTERN | obj::NAME_GOTREF | obj::NAME_STATIC => {
                    let s = a.sym
                    if s == nil {
                        break
                    }
                    c.instoffset = 0
                    return C_LCONADDR
                }
                obj::NAME_AUTO => {
                    if a.reg == REGSP {
                        a.reg = obj::REG_NONE
                    }
                    c.instoffset = c.autosize + a.offset
                    return c.aconsize()
                }
                obj::NAME_PARAM => {
                    if a.reg == REGSP {
                        a.reg = obj::REG_NONE
                    }
                    c.instoffset = c.autosize + a.offset + 4
                    return c.aconsize()
                }
            }
            return C_GOK
        }
        obj::TYPE_BRANCH => {
            return C_SBRA
        }
    }
    return C_GOK
}

function (c: &Ctxt5).aconsize() -> integer {
    if immrot(c.instoffset as uint32) != 0 {
        return C_RACON
    }
    if immrot((-c.instoffset) as uint32) != 0 {
        return C_RACON
    }
    return C_LACON
}

function (mutable c: &Ctxt5).oplook(mutable p: &obj::Prog) -> &Optab {
    let mutable a1 = p.optab as integer
    if a1 != 0 {
        return &optab[a1 - 1]
    }
    a1 = p.from.class as integer
    if a1 == 0 {
        a1 = c.aclass(&p.from) + 1
        p.from.class = a1 as int8
    }
    a1 -= 1
    let mutable a3 = p.to.class as integer
    if a3 == 0 {
        a3 = c.aclass(&p.to) + 1
        p.to.class = a3 as int8
    }
    a3 -= 1
    let mutable a2 = C_NONE
    if p.reg != 0 {
        when {
            REG_F0 <= p.reg and p.reg <= REG_F15 => {
                a2 = C_FREG
            }
            REG_R0 <= p.reg and p.reg <= REG_R15 => {
                a2 = C_REG
            }
            _ => {
                c.ctxt.diag("invalid register in %v", p)
            }
        }
    }
    when a1 is {
        C_SOREG | C_LOREG | C_HOREG | C_FOREG | C_ROREG | C_HFOREG | C_SROREG | C_SHIFTADDR => {
            if p.from.reg < REG_R0 or REG_R15 < p.from.reg {
                c.ctxt.diag("illegal base register: %v", p)
            }
        }
        _ => {
        }
    }
    when a3 is {
        C_SOREG | C_LOREG | C_HOREG | C_FOREG | C_ROREG | C_HFOREG | C_SROREG | C_SHIFTADDR => {
            if p.to.reg < REG_R0 or REG_R15 < p.to.reg {
                c.ctxt.diag("illegal base register: %v", p)
            }
        }
        _ => {
        }
    }
    if (a1 == C_RCON2_A or a1 == C_RCON2_S) and p.scond & C_SBIT != 0 {
        a1 = C_LCON
    }
    if (a3 == C_RCON2_A or a3 == C_RCON2_S) and p.scond & C_SBIT != 0 {
        a3 = C_LCON
    }
    if false {
        fmt::printf("oplook %v %v %v %v\n", p.as, d_rconv(a1), d_rconv(a2), d_rconv(a3))
        fmt::printf("\t\t%d %d\n", p.from.type, p.to.type)
    }
    if (p.as == ASRL or p.as == ASRA) and p.from.type == obj::TYPE_CONST and p.from.offset == 0 {
        p.as = ASLL
    }
    if p.as != AMOVB and p.as != AMOVBS and p.as != AMOVBU and p.as != AMOVH and p.as != AMOVHS and p.as != AMOVHU and p.as != AXTAB and p.as != AXTABU and p.as != AXTAH and p.as != AXTAHU {
        let fix_shift = function(mutable a: &obj::Addr) {
            if a.type == obj::TYPE_SHIFT {
                let typ = a.offset & SHIFT_RR
                let is_const = a.offset & (1 << 4) == 0
                let amount = (a.offset >> 7) & 0x1f
                if is_const and amount == 0 and (typ == SHIFT_LR or typ == SHIFT_AR or typ == SHIFT_RR) {
                    a.offset -= typ
                    a.offset += SHIFT_LL
                }
            }
        }
        fix_shift(&p.from)
        fix_shift(&p.to)
    }
    let mutable ops = oprange[p.as & obj::A_MASK]
    let c1 = &xcmp[a1]
    let c3 = &xcmp[a3]
    for i in 0..<ops.length() {
        let op = &ops[i]
        if op.a2 as integer == a2 and c1[op.a1] and c3[op.a3] {
            p.optab = (optab.capacity() - ops.capacity() + i + 1) as uint16
            check_suffix(c, p, op)
            return op
        }
    }
    c.ctxt.diag("illegal combination %v; %v %v %v; from %d %d; to %d %d", p, d_rconv(a1), d_rconv(a2), d_rconv(a3), p.from.type, p.from.name, p.to.type, p.to.name)
    if ops == nil {
        ops = optab
    }
    return &ops[0]
}

function cmp(a: integer, b: integer) -> boolean {
    if a == b {
        return true
    }
    when a is {
        C_LCON => {
            if b == C_RCON or b == C_NCON or b == C_SCON or b == C_RCON2_A or b == C_RCON2_S {
                return true
            }
        }
        C_LACON => {
            if b == C_RACON {
                return true
            }
        }
        C_LFCON => {
            if b == C_ZFCON or b == C_SFCON {
                return true
            }
        }
        C_HFAUTO => {
            return b == C_HAUTO or b == C_FAUTO
        }
        C_FAUTO | C_HAUTO => {
            return b == C_HFAUTO
        }
        C_SAUTO => {
            return cmp(C_HFAUTO, b)
        }
        C_LAUTO => {
            return cmp(C_SAUTO, b)
        }
        C_HFOREG => {
            return b == C_HOREG or b == C_FOREG
        }
        C_FOREG | C_HOREG => {
            return b == C_HFOREG
        }
        C_SROREG => {
            return cmp(C_SOREG, b) or cmp(C_ROREG, b)
        }
        C_SOREG | C_ROREG => {
            return b == C_SROREG or cmp(C_HFOREG, b)
        }
        C_LOREG => {
            return cmp(C_SROREG, b)
        }
        C_LBRA => {
            if b == C_SBRA {
                return true
            }
        }
        C_HREG => {
            return cmp(C_SP, b) or cmp(C_PC, b)
        }
    }
    return false
}

function ocmp(a: Optab, b: Optab) -> integer {
    if a.as != b.as {
        return (a.as as integer) - (b.as as integer)
    }
    if a.a1 != b.a1 {
        return (a.a1 as integer) - (b.a1 as integer)
    }
    if a.a2 != b.a2 {
        return (a.a2 as integer) - (b.a2 as integer)
    }
    if a.a3 != b.a3 {
        return (a.a3 as integer) - (b.a3 as integer)
    }
    return 0
}

function opset(a: obj::As, b0: obj::As) {
    oprange[a & obj::A_MASK] = oprange[b0]
}

function buildop(mutable ctxt: &obj::Link) {
    if oprange[AAND & obj::A_MASK] != nil {
        return
    }
    symdiv = ctxt.lookup("runtime._div")
    symdivu = ctxt.lookup("runtime._divu")
    symmod = ctxt.lookup("runtime._mod")
    symmodu = ctxt.lookup("runtime._modu")
    let mutable n: integer = 0
    {
        let mutable i = 0
        while i < C_GOK {
            {
                n = 0
                while n < C_GOK {
                    if cmp(n, i) {
                        xcmp[i][n] = true
                    }
                    n += 1
                }
            }
            i += 1
        }
    }
    {
        n = 0
        while optab[n].as != obj::AXXX {
            if optab[n].flag & LPCREL != 0 {
                if ctxt.flag_shared {
                    optab[n].size += optab[n].pcrelsiz as int8
                } else {
                    optab[n].flag &= ~LPCREL
                }
            }
            n += 1
        }
    }
    slices::sort_func(optab[..<n], ocmp)
    {
        let mutable i = 0
        while i < n {
            let r = optab[i].as
            let r0 = r & obj::A_MASK
            let start = i
            while optab[i].as == r {
                i += 1
            }
            oprange[r0] = optab[start..<i]
            i -= 1
            when r is {
                AADD => {
                    opset(ASUB, r0)
                    opset(ARSB, r0)
                    opset(AADC, r0)
                    opset(ASBC, r0)
                    opset(ARSC, r0)
                }
                AORR => {
                    opset(AEOR, r0)
                    opset(ABIC, r0)
                }
                ACMP => {
                    opset(ATEQ, r0)
                    opset(ACMN, r0)
                    opset(ATST, r0)
                }
                AMVN => {
                    break
                }
                ABEQ => {
                    opset(ABNE, r0)
                    opset(ABCS, r0)
                    opset(ABHS, r0)
                    opset(ABCC, r0)
                    opset(ABLO, r0)
                    opset(ABMI, r0)
                    opset(ABPL, r0)
                    opset(ABVS, r0)
                    opset(ABVC, r0)
                    opset(ABHI, r0)
                    opset(ABLS, r0)
                    opset(ABGE, r0)
                    opset(ABLT, r0)
                    opset(ABGT, r0)
                    opset(ABLE, r0)
                }
                ASLL => {
                    opset(ASRL, r0)
                    opset(ASRA, r0)
                }
                AMUL => {
                    opset(AMULU, r0)
                }
                ADIV => {
                    opset(AMOD, r0)
                    opset(AMODU, r0)
                    opset(ADIVU, r0)
                }
                ADIVHW => {
                    opset(ADIVUHW, r0)
                }
                AMOVW | AMOVB | AMOVBS | AMOVBU | AMOVH | AMOVHS | AMOVHU => {
                    break
                }
                ASWPW => {
                    opset(ASWPBU, r0)
                }
                AB | ABL | ABX | ABXRET | obj::ADUFFZERO | obj::ADUFFCOPY | ASWI | AWORD | AMOVM | ARFE | obj::ATEXT => {
                    break
                }
                AADDF => {
                    opset(AADDD, r0)
                    opset(ASUBF, r0)
                    opset(ASUBD, r0)
                    opset(AMULF, r0)
                    opset(AMULD, r0)
                    opset(ANMULF, r0)
                    opset(ANMULD, r0)
                    opset(AMULAF, r0)
                    opset(AMULAD, r0)
                    opset(AMULSF, r0)
                    opset(AMULSD, r0)
                    opset(ANMULAF, r0)
                    opset(ANMULAD, r0)
                    opset(ANMULSF, r0)
                    opset(ANMULSD, r0)
                    opset(AFMULAF, r0)
                    opset(AFMULAD, r0)
                    opset(AFMULSF, r0)
                    opset(AFMULSD, r0)
                    opset(AFNMULAF, r0)
                    opset(AFNMULAD, r0)
                    opset(AFNMULSF, r0)
                    opset(AFNMULSD, r0)
                    opset(ADIVF, r0)
                    opset(ADIVD, r0)
                }
                ANEGF => {
                    opset(ANEGD, r0)
                    opset(ASQRTF, r0)
                    opset(ASQRTD, r0)
                    opset(AMOVFD, r0)
                    opset(AMOVDF, r0)
                    opset(AABSF, r0)
                    opset(AABSD, r0)
                }
                ACMPF => {
                    opset(ACMPD, r0)
                }
                AMOVF => {
                    opset(AMOVD, r0)
                }
                AMOVFW => {
                    opset(AMOVDW, r0)
                }
                AMOVWF => {
                    opset(AMOVWD, r0)
                }
                AMULL => {
                    opset(AMULAL, r0)
                    opset(AMULLU, r0)
                    opset(AMULALU, r0)
                }
                AMULWT => {
                    opset(AMULWB, r0)
                    opset(AMULBB, r0)
                    opset(AMMUL, r0)
                }
                AMULAWT => {
                    opset(AMULAWB, r0)
                    opset(AMULABB, r0)
                    opset(AMULS, r0)
                    opset(AMMULA, r0)
                    opset(AMMULS, r0)
                }
                ABFX => {
                    opset(ABFXU, r0)
                    opset(ABFC, r0)
                    opset(ABFI, r0)
                }
                ACLZ => {
                    opset(AREV, r0)
                    opset(AREV16, r0)
                    opset(AREVSH, r0)
                    opset(ARBIT, r0)
                }
                AXTAB => {
                    opset(AXTAH, r0)
                    opset(AXTABU, r0)
                    opset(AXTAHU, r0)
                }
                ALDREX | ASTREX | ALDREXD | ALDREXB | ASTREXD | ASTREXB | ADMB | APLD | AAND | AMULA | obj::AUNDEF | obj::AFUNCDATA | obj::APCDATA | obj::ANOP => {
                    break
                }
                _ => {
                    ctxt.diag("unknown op in build: %v", r)
                    ctxt.diag_flush()
                    log::fatalf("bad code")
                }
            }
            i += 1
        }
    }
}

function (mutable c: &Ctxt5).asmout(mutable p: &obj::Prog, o: &Optab, mutable out: [uint32]) {
    c.printp = p
    let mutable o1 = 0 as uint32
    let mutable o2 = 0 as uint32
    let mutable o3 = 0 as uint32
    let o4 = 0 as uint32
    let o5 = 0 as uint32
    let o6 = 0 as uint32
    if false {
        fmt::printf("%x: %v\ttype %d\n", p.pc as uint32, p, o.type_)
    }
    when o.type_ is {
        0 => {
            if false {
                fmt::printf("%x: %s: arm\n", p.pc as uint32, p.from.sym.name)
            }
        }
        1 => {
            o1 = c.oprrr(p, p.as, p.scond as integer)
            let rf = p.from.reg as integer
            let mutable rt = p.to.reg as integer
            let mutable r = p.reg as integer
            if p.to.type == obj::TYPE_NONE {
                rt = 0
            }
            if p.as == AMOVB or p.as == AMOVH or p.as == AMOVW or p.as == AMVN {
                r = 0
            } else if r == 0 {
                r = rt
            }
            o1 |= (((rf as uint32) & 15) << 0) | (((r as uint32) & 15) << 16) | (((rt as uint32) & 15) << 12)
        }
        2 => {
            c.aclass(&p.from)
            o1 = c.oprrr(p, p.as, p.scond as integer)
            o1 |= immrot(c.instoffset as uint32) as uint32
            let mutable rt = p.to.reg as integer
            let mutable r = p.reg as integer
            if p.to.type == obj::TYPE_NONE {
                rt = 0
            }
            if p.as == AMOVW or p.as == AMVN {
                r = 0
            } else if r == 0 {
                r = rt
            }
            o1 |= (((r as uint32) & 15) << 16) | (((rt as uint32) & 15) << 12)
        }
        106 => {
            c.aclass(&p.from)
            let mutable r = p.reg as integer
            let rt = p.to.reg as integer
            if r == 0 {
                r = rt
            }
            let (x, y) = immrot2a(c.instoffset as uint32)
            let mutable as2: obj::As = 0
            when p.as is {
                AADD | ASUB | AORR | AEOR | ABIC => {
                    as2 = p.as
                }
                ARSB => {
                    as2 = AADD
                }
                AADC => {
                    as2 = AADD
                }
                ASBC => {
                    as2 = ASUB
                }
                ARSC => {
                    as2 = AADD
                }
                _ => {
                    c.ctxt.diag("unknown second op for %v", p)
                }
            }
            o1 = c.oprrr(p, p.as, p.scond as integer)
            o2 = c.oprrr(p, as2, p.scond as integer)
            o1 |= (((r as uint32) & 15) << 16) | (((rt as uint32) & 15) << 12)
            o2 |= (((rt as uint32) & 15) << 16) | (((rt as uint32) & 15) << 12)
            o1 |= x
            o2 |= y
        }
        107 => {
            c.aclass(&p.from)
            let mutable r = p.reg as integer
            let rt = p.to.reg as integer
            if r == 0 {
                r = rt
            }
            let (y, x) = immrot2s(c.instoffset as uint32)
            let mutable as2: obj::As = 0
            when p.as is {
                AADD => {
                    as2 = ASUB
                }
                ASUB => {
                    as2 = AADD
                }
                ARSB => {
                    as2 = ASUB
                }
                AADC => {
                    as2 = ASUB
                }
                ASBC => {
                    as2 = AADD
                }
                ARSC => {
                    as2 = ASUB
                }
                _ => {
                    c.ctxt.diag("unknown second op for %v", p)
                }
            }
            o1 = c.oprrr(p, p.as, p.scond as integer)
            o2 = c.oprrr(p, as2, p.scond as integer)
            o1 |= (((r as uint32) & 15) << 16) | (((rt as uint32) & 15) << 12)
            o2 |= (((rt as uint32) & 15) << 16) | (((rt as uint32) & 15) << 12)
            o1 |= y
            o2 |= x
        }
        3 => {
            o1 = c.mov(p)
        }
        4 => {
            c.aclass(&p.from)
            if c.instoffset < 0 {
                o1 = c.oprrr(p, ASUB, p.scond as integer)
                o1 |= immrot((-c.instoffset) as uint32) as uint32
            } else {
                o1 = c.oprrr(p, AADD, p.scond as integer)
                o1 |= immrot(c.instoffset as uint32) as uint32
            }
            let mutable r = p.from.reg as integer
            if r == 0 {
                r = o.param as integer
            }
            o1 |= ((r as uint32) & 15) << 16
            o1 |= ((p.to.reg as uint32) & 15) << 12
        }
        5 => {
            o1 = c.opbra(p, p.as, p.scond as integer)
            let mutable v = (-8) as int32
            if p.to.sym != nil {
                v += p.to.offset as int32
                c.cursym.add_rel(c.ctxt, obj::Reloc {
                    type: objabi::R_CALLARM,
                    off: c.pc as int32,
                    siz: 4,
                    sym: p.to.sym,
                    add: (o1 as int64) | (((v as int64) >> 2) & 0xffffff),
                })
                break
            }
            if p.to.target() != nil {
                v = (p.to.target().pc - c.pc - 8) as int32
            }
            o1 |= ((v as uint32) >> 2) & 0xffffff
        }
        6 => {
            c.aclass(&p.to)
            o1 = c.oprrr(p, AADD, p.scond as integer)
            o1 |= immrot(c.instoffset as uint32) as uint32
            o1 |= ((p.to.reg as uint32) & 15) << 16
            o1 |= (REGPC & 15) << 12
        }
        7 => {
            c.aclass(&p.to)
            if c.instoffset != 0 {
                c.ctxt.diag("%v: doesn't support BL offset(REG) with non-zero offset %d", p, c.instoffset)
            }
            o1 = c.oprrr(p, ABL, p.scond as integer)
            o1 |= ((p.to.reg as uint32) & 15) << 0
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_CALLIND, off: c.pc as int32 })
        }
        8 => {
            c.aclass(&p.from)
            o1 = c.oprrr(p, p.as, p.scond as integer)
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            o1 |= ((r as uint32) & 15) << 0
            o1 |= ((c.instoffset & 31) << 7) as uint32
            o1 |= ((p.to.reg as uint32) & 15) << 12
        }
        9 => {
            o1 = c.oprrr(p, p.as, p.scond as integer)
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            o1 |= ((r as uint32) & 15) << 0
            o1 |= (((p.from.reg as uint32) & 15) << 8) | (1 << 4)
            o1 |= ((p.to.reg as uint32) & 15) << 12
        }
        10 => {
            o1 = c.oprrr(p, p.as, p.scond as integer)
            if p.to.type != obj::TYPE_NONE {
                c.aclass(&p.to)
                o1 |= (c.instoffset & 0xffffff) as uint32
            }
        }
        11 => {
            c.aclass(&p.to)
            o1 = c.instoffset as uint32
            if p.to.sym != nil {
                let mutable typ = objabi::R_ADDR
                let mutable add = p.to.offset
                if c.ctxt.flag_shared {
                    if p.to.name == obj::NAME_GOTREF {
                        typ = objabi::R_GOTPCREL
                    } else {
                        typ = objabi::R_PCREL
                    }
                    add += c.pc - p.rel.pc - 8
                }
                c.cursym.add_rel(c.ctxt, obj::Reloc { type: typ, off: c.pc as int32, siz: 4, sym: p.to.sym, add: add })
                o1 = 0
            }
        }
        12 => {
            if o.a1 == C_SCON {
                o1 = c.omvs(p, &p.from, p.to.reg as integer)
            } else if p.as == AMVN {
                o1 = c.omvr(p, &p.from, p.to.reg as integer)
            } else {
                o1 = c.omvl(p, &p.from, p.to.reg as integer)
            }
            if o.flag & LPCREL != 0 {
                o2 = c.oprrr(p, AADD, p.scond as integer) | (((p.to.reg as uint32) & 15) << 0) | ((REGPC & 15) << 16) | (((p.to.reg as uint32) & 15) << 12)
            }
        }
        13 => {
            if o.a1 == C_SCON {
                o1 = c.omvs(p, &p.from, REGTMP)
            } else {
                o1 = c.omvl(p, &p.from, REGTMP)
            }
            if o1 == 0 {
                break
            }
            o2 = c.oprrr(p, p.as, p.scond as integer)
            o2 |= REGTMP & 15
            let mutable r = p.reg as integer
            if p.as == AMVN {
                r = 0
            } else if r == 0 {
                r = p.to.reg as integer
            }
            o2 |= ((r as uint32) & 15) << 16
            if p.to.type != obj::TYPE_NONE {
                o2 |= ((p.to.reg as uint32) & 15) << 12
            }
        }
        14 => {
            o1 = c.oprrr(p, ASLL, p.scond as integer)
            if p.as == AMOVBU or p.as == AMOVHU {
                o2 = c.oprrr(p, ASRL, p.scond as integer)
            } else {
                o2 = c.oprrr(p, ASRA, p.scond as integer)
            }
            let r = p.to.reg as integer
            o1 |= (((p.from.reg as uint32) & 15) << 0) | (((r as uint32) & 15) << 12)
            o2 |= ((r as uint32) & 15) | (((r as uint32) & 15) << 12)
            if p.as == AMOVB or p.as == AMOVBS or p.as == AMOVBU {
                o1 |= 24 << 7
                o2 |= 24 << 7
            } else {
                o1 |= 16 << 7
                o2 |= 16 << 7
            }
        }
        15 => {
            o1 = c.oprrr(p, p.as, p.scond as integer)
            let rf = p.from.reg as integer
            let rt = p.to.reg as integer
            let mutable r = p.reg as integer
            if r == 0 {
                r = rt
            }
            o1 |= (((rf as uint32) & 15) << 8) | (((r as uint32) & 15) << 0) | (((rt as uint32) & 15) << 16)
        }
        16 => {
            o1 = 0xf << 28
            o2 = 0
        }
        17 => {
            o1 = c.oprrr(p, p.as, p.scond as integer)
            let rf = p.from.reg as integer
            let rt = p.to.reg as integer
            let rt2 = p.to.offset as integer
            let r = p.reg as integer
            o1 |= (((rf as uint32) & 15) << 8) | (((r as uint32) & 15) << 0) | (((rt as uint32) & 15) << 16) | (((rt2 as uint32) & 15) << 12)
        }
        18 => {
            o1 = c.oprrr(p, p.as, p.scond as integer)
            let rt = p.to.reg as integer
            let mutable r = p.reg as integer
            if r == 0 {
                r = rt
            } else if p.as == ABFC {
                c.ctxt.diag("illegal combination: %v", p)
            }
            if p.get_from3() == nil or p.get_from3().type != obj::TYPE_CONST {
                c.ctxt.diag("%v: missing or wrong LSB", p)
                break
            }
            let lsb = p.get_from3().offset
            let width = p.from.offset
            if lsb < 0 or lsb > 31 or width <= 0 or lsb + width > 32 {
                c.ctxt.diag("%v: wrong width or LSB", p)
            }
            when p.as is {
                ABFX | ABFXU => {
                    o1 |= (((r as uint32) & 15) << 0) | (((rt as uint32) & 15) << 12) | ((lsb as uint32) << 7) | (((width - 1) as uint32) << 16)
                }
                ABFC | ABFI => {
                    o1 |= (((r as uint32) & 15) << 0) | (((rt as uint32) & 15) << 12) | ((lsb as uint32) << 7) | (((lsb + width - 1) as uint32) << 16)
                }
                _ => {
                    c.ctxt.diag("illegal combination: %v", p)
                }
            }
        }
        20 => {
            c.aclass(&p.to)
            let mutable r = p.to.reg as integer
            if r == 0 {
                r = o.param as integer
            }
            o1 = c.osr(p.as, p.from.reg as integer, c.instoffset as int32, r, p.scond as integer)
        }
        21 => {
            c.aclass(&p.from)
            let mutable r = p.from.reg as integer
            if r == 0 {
                r = o.param as integer
            }
            o1 = c.olr(c.instoffset as int32, r, p.to.reg as integer, p.scond as integer)
            if p.as != AMOVW {
                o1 |= 1 << 22
            }
        }
        22 => {
            o1 = c.oprrr(p, p.as, p.scond as integer)
            when p.from.offset & ~0xf is {
                SHIFT_RR | SHIFT_RR | (8 << 7) | SHIFT_RR | (16 << 7) | SHIFT_RR | (24 << 7) => {
                    o1 |= (p.from.offset as uint32) & 0xc0f
                }
                _ => {
                    c.ctxt.diag("illegal shift: %v", p)
                }
            }
            let rt = p.to.reg
            let mutable r = p.reg
            if r == 0 {
                r = rt
            }
            o1 |= (((rt as uint32) & 15) << 12) | (((r as uint32) & 15) << 16)
        }
        23 => {
            when p.as is {
                AMOVW => {
                    o1 = c.mov(p)
                }
                AMOVBU | AMOVBS | AMOVB | AMOVHU | AMOVHS | AMOVH => {
                    o1 = c.movxt(p)
                }
                _ => {
                    c.ctxt.diag("illegal combination: %v", p)
                }
            }
        }
        30 => {
            o1 = c.omvl(p, &p.to, REGTMP)
            if o1 == 0 {
                break
            }
            let mutable r = p.to.reg as integer
            if r == 0 {
                r = o.param as integer
            }
            o2 = c.osrr(p.from.reg as integer, REGTMP & 15, r, p.scond as integer)
            if p.as != AMOVW {
                o2 |= 1 << 22
            }
        }
        31 => {
            o1 = c.omvl(p, &p.from, REGTMP)
            if o1 == 0 {
                break
            }
            let mutable r = p.from.reg as integer
            if r == 0 {
                r = o.param as integer
            }
            o2 = c.olrr(REGTMP & 15, r, p.to.reg as integer, p.scond as integer)
            if p.as == AMOVBU or p.as == AMOVBS or p.as == AMOVB {
                o2 |= 1 << 22
            }
        }
        34 => {
            o1 = c.omvl(p, &p.from, REGTMP)
            if o1 == 0 {
                break
            }
            o2 = c.oprrr(p, AADD, p.scond as integer)
            o2 |= REGTMP & 15
            let mutable r = p.from.reg as integer
            if r == 0 {
                r = o.param as integer
            }
            o2 |= ((r as uint32) & 15) << 16
            if p.to.type != obj::TYPE_NONE {
                o2 |= ((p.to.reg as uint32) & 15) << 12
            }
        }
        35 => {
            o1 = (2 << 23) | (0xf << 16) | (0 << 0)
            o1 |= (((p.scond as uint32) & C_SCOND) ^ C_SCOND_XOR) << 28
            o1 |= ((p.from.reg as uint32) & 1) << 22
            o1 |= ((p.to.reg as uint32) & 15) << 12
        }
        36 => {
            o1 = (2 << 23) | (0x2cf << 12) | (0 << 4)
            if p.scond & C_FBIT != 0 {
                o1 ^= 0x010 << 12
            }
            o1 |= (((p.scond as uint32) & C_SCOND) ^ C_SCOND_XOR) << 28
            o1 |= ((p.to.reg as uint32) & 1) << 22
            o1 |= ((p.from.reg as uint32) & 15) << 0
        }
        37 => {
            c.aclass(&p.from)
            o1 = (2 << 23) | (0x2cf << 12) | (0 << 4)
            if p.scond & C_FBIT != 0 {
                o1 ^= 0x010 << 12
            }
            o1 |= (((p.scond as uint32) & C_SCOND) ^ C_SCOND_XOR) << 28
            o1 |= immrot(c.instoffset as uint32) as uint32
            o1 |= ((p.to.reg as uint32) & 1) << 22
            o1 |= ((p.from.reg as uint32) & 15) << 0
        }
        38 | 39 => {
            when o.type_ is {
                38 => {
                    o1 = 0x4 << 25
                    o1 |= (p.from.offset & 0xffff) as uint32
                    o1 |= ((p.to.reg as uint32) & 15) << 16
                    c.aclass(&p.to)
                }
                39 => {
                    o1 = (0x4 << 25) | (1 << 20)
                    o1 |= (p.to.offset & 0xffff) as uint32
                    o1 |= ((p.from.reg as uint32) & 15) << 16
                    c.aclass(&p.from)
                }
            }
            if c.instoffset != 0 {
                c.ctxt.diag("offset must be zero in MOVM; %v", p)
            }
            o1 |= (((p.scond as uint32) & C_SCOND) ^ C_SCOND_XOR) << 28
            if p.scond & C_PBIT != 0 {
                o1 |= 1 << 24
            }
            if p.scond & C_UBIT != 0 {
                o1 |= 1 << 23
            }
            if p.scond & C_WBIT != 0 {
                o1 |= 1 << 21
            }
        }
        40 => {
            c.aclass(&p.from)
            if c.instoffset != 0 {
                c.ctxt.diag("offset must be zero in SWP")
            }
            o1 = (0x2 << 23) | (0x9 << 4)
            if p.as != ASWPW {
                o1 |= 1 << 22
            }
            o1 |= ((p.from.reg as uint32) & 15) << 16
            o1 |= ((p.reg as uint32) & 15) << 0
            o1 |= ((p.to.reg as uint32) & 15) << 12
            o1 |= (((p.scond as uint32) & C_SCOND) ^ C_SCOND_XOR) << 28
        }
        41 => {
            o1 = 0xe8fd8000
        }
        50 => {
            let v = c.regoff(&p.to)
            let mutable r = p.to.reg as integer
            if r == 0 {
                r = o.param as integer
            }
            o1 = c.ofsr(p.as, p.from.reg as integer, v, r, p.scond as integer, p)
        }
        51 => {
            let v = c.regoff(&p.from)
            let mutable r = p.from.reg as integer
            if r == 0 {
                r = o.param as integer
            }
            o1 = c.ofsr(p.as, p.to.reg as integer, v, r, p.scond as integer, p) | (1 << 20)
        }
        52 => {
            o1 = c.omvl(p, &p.to, REGTMP)
            if o1 == 0 {
                break
            }
            let mutable r = p.to.reg as integer
            if r == 0 {
                r = o.param as integer
            }
            o2 = c.oprrr(p, AADD, p.scond as integer) | ((REGTMP & 15) << 12) | ((REGTMP & 15) << 16) | (((r as uint32) & 15) << 0)
            o3 = c.ofsr(p.as, p.from.reg as integer, 0, REGTMP, p.scond as integer, p)
        }
        53 => {
            o1 = c.omvl(p, &p.from, REGTMP)
            if o1 == 0 {
                break
            }
            let mutable r = p.from.reg as integer
            if r == 0 {
                r = o.param as integer
            }
            o2 = c.oprrr(p, AADD, p.scond as integer) | ((REGTMP & 15) << 12) | ((REGTMP & 15) << 16) | (((r as uint32) & 15) << 0)
            o3 = c.ofsr(p.as, p.to.reg as integer, 0, REGTMP & 15, p.scond as integer, p) | (1 << 20)
        }
        54 => {
            o1 = c.oprrr(p, p.as, p.scond as integer)
            let rf = p.from.reg as integer
            let rt = p.to.reg as integer
            let mutable r = p.reg as integer
            if r == 0 {
                when p.as is {
                    AMULAD | AMULAF | AMULSF | AMULSD | ANMULAF | ANMULAD | ANMULSF | ANMULSD | AFMULAD | AFMULAF | AFMULSF | AFMULSD | AFNMULAF | AFNMULAD | AFNMULSF | AFNMULSD => {
                        c.ctxt.diag("illegal combination: %v", p)
                    }
                    _ => {
                        r = rt
                    }
                }
            }
            o1 |= (((rf as uint32) & 15) << 0) | (((r as uint32) & 15) << 16) | (((rt as uint32) & 15) << 12)
        }
        55 => {
            o1 = c.oprrr(p, p.as, p.scond as integer)
            let rf = p.from.reg as integer
            let rt = p.to.reg as integer
            o1 |= (((rf as uint32) & 15) << 0) | (((rt as uint32) & 15) << 12)
        }
        56 => {
            o1 = ((((p.scond as uint32) & C_SCOND) ^ C_SCOND_XOR) << 28) | (0xee1 << 16) | (0xa1 << 4)
            o1 |= ((p.from.reg as uint32) & 15) << 12
        }
        57 => {
            o1 = ((((p.scond as uint32) & C_SCOND) ^ C_SCOND_XOR) << 28) | (0xef1 << 16) | (0xa1 << 4)
            o1 |= ((p.to.reg as uint32) & 15) << 12
        }
        58 => {
            o1 = c.oprrr(p, AAND, p.scond as integer)
            o1 |= immrot(0xff) as uint32
            let mutable rt = p.to.reg as integer
            let mutable r = p.from.reg as integer
            if p.to.type == obj::TYPE_NONE {
                rt = 0
            }
            if r == 0 {
                r = rt
            }
            o1 |= (((r as uint32) & 15) << 16) | (((rt as uint32) & 15) << 12)
        }
        59 => {
            if p.from.reg == 0 {
                c.ctxt.diag("source operand is not a memory address: %v", p)
                break
            }
            if p.from.offset & (1 << 4) != 0 {
                c.ctxt.diag("bad shift in LDR")
                break
            }
            o1 = c.olrr(p.from.offset as integer, p.from.reg as integer, p.to.reg as integer, p.scond as integer)
            if p.as == AMOVBU {
                o1 |= 1 << 22
            }
        }
        60 => {
            if p.from.reg == 0 {
                c.ctxt.diag("source operand is not a memory address: %v", p)
                break
            }
            if p.from.offset & ~0xf != 0 {
                c.ctxt.diag("bad shift: %v", p)
                break
            }
            o1 = c.olhrr(p.from.offset as integer, p.from.reg as integer, p.to.reg as integer, p.scond as integer)
            when p.as is {
                AMOVB | AMOVBS => {
                    o1 ^= (1 << 5) | (1 << 6)
                }
                AMOVH | AMOVHS => {
                    o1 ^= 1 << 6
                }
                _ => {
                }
            }
            if p.scond & C_UBIT != 0 {
                o1 &= ~((1 << 23) as uint32)
            }
        }
        61 => {
            if p.to.reg == 0 {
                c.ctxt.diag("MOV to shifter operand")
            }
            o1 = c.osrr(p.from.reg as integer, p.to.offset as integer, p.to.reg as integer, p.scond as integer)
            if p.as == AMOVB or p.as == AMOVBS or p.as == AMOVBU {
                o1 |= 1 << 22
            }
        }
        62 => {
            if p.to.reg == 0 {
                c.ctxt.diag("MOV to shifter operand")
            }
            if p.to.offset & ~0xf != 0 {
                c.ctxt.diag("bad shift: %v", p)
            }
            o1 = c.olhrr(p.to.offset as integer, p.to.reg as integer, p.from.reg as integer, p.scond as integer)
            o1 ^= 1 << 20
            if p.scond & C_UBIT != 0 {
                o1 &= ~((1 << 23) as uint32)
            }
        }
        64 => {
            o1 = c.omvl(p, &p.to, REGTMP)
            if o1 == 0 {
                break
            }
            o2 = c.osr(p.as, p.from.reg as integer, 0, REGTMP, p.scond as integer)
            if o.flag & LPCREL != 0 {
                o3 = o2
                o2 = c.oprrr(p, AADD, p.scond as integer) | (REGTMP & 15) | ((REGPC & 15) << 16) | ((REGTMP & 15) << 12)
            }
        }
        65 => {
            o1 = c.omvl(p, &p.from, REGTMP)
            if o1 == 0 {
                break
            }
            o2 = c.olr(0, REGTMP, p.to.reg as integer, p.scond as integer)
            if p.as == AMOVBU or p.as == AMOVBS or p.as == AMOVB {
                o2 |= 1 << 22
            }
            if o.flag & LPCREL != 0 {
                o3 = o2
                o2 = c.oprrr(p, AADD, p.scond as integer) | (REGTMP & 15) | ((REGPC & 15) << 16) | ((REGTMP & 15) << 12)
            }
        }
        101 => {
            o1 = c.omvl(p, &p.from, p.to.reg as integer)
        }
        102 => {
            o1 = c.omvl(p, &p.from, p.to.reg as integer)
            o2 = c.olrr((p.to.reg as integer) & 15, REGPC & 15, p.to.reg as integer, p.scond as integer)
        }
        103 => {
            if p.to.sym == nil {
                c.ctxt.diag("nil sym in tls %v", p)
            }
            if p.to.offset != 0 {
                c.ctxt.diag("offset against tls var in %v", p)
            }
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_TLS_LE, off: c.pc as int32, siz: 4, sym: p.to.sym })
            o1 = 0
        }
        104 => {
            if p.to.sym == nil {
                c.ctxt.diag("nil sym in tls %v", p)
            }
            if p.to.offset != 0 {
                c.ctxt.diag("offset against tls var in %v", p)
            }
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_TLS_IE, off: c.pc as int32, siz: 4, sym: p.to.sym, add: c.pc - p.rel.pc - 8 - 4 })
        }
        68 => {
            o1 = c.omvl(p, &p.to, REGTMP)
            if o1 == 0 {
                break
            }
            o2 = c.ofsr(p.as, p.from.reg as integer, 0, REGTMP, p.scond as integer, p)
            if o.flag & LPCREL != 0 {
                o3 = o2
                o2 = c.oprrr(p, AADD, p.scond as integer) | (REGTMP & 15) | ((REGPC & 15) << 16) | ((REGTMP & 15) << 12)
            }
        }
        69 => {
            o1 = c.omvl(p, &p.from, REGTMP)
            if o1 == 0 {
                break
            }
            o2 = c.ofsr(p.as, p.to.reg as integer, 0, REGTMP & 15, p.scond as integer, p) | (1 << 20)
            if o.flag & LPCREL != 0 {
                o3 = o2
                o2 = c.oprrr(p, AADD, p.scond as integer) | (REGTMP & 15) | ((REGPC & 15) << 16) | ((REGTMP & 15) << 12)
            }
        }
        70 => {
            c.aclass(&p.to)
            let mutable r = p.to.reg as integer
            if r == 0 {
                r = o.param as integer
            }
            o1 = c.oshr(p.from.reg as integer, c.instoffset as int32, r, p.scond as integer)
        }
        71 => {
            c.aclass(&p.from)
            let mutable r = p.from.reg as integer
            if r == 0 {
                r = o.param as integer
            }
            o1 = c.olhr(c.instoffset as int32, r, p.to.reg as integer, p.scond as integer)
            if p.as == AMOVB or p.as == AMOVBS {
                o1 ^= (1 << 5) | (1 << 6)
            } else if p.as == AMOVH or p.as == AMOVHS {
                o1 ^= 1 << 6
            }
        }
        72 => {
            o1 = c.omvl(p, &p.to, REGTMP)
            if o1 == 0 {
                break
            }
            let mutable r = p.to.reg as integer
            if r == 0 {
                r = o.param as integer
            }
            o2 = c.oshrr(p.from.reg as integer, REGTMP & 15, r, p.scond as integer)
        }
        73 => {
            o1 = c.omvl(p, &p.from, REGTMP)
            if o1 == 0 {
                break
            }
            let mutable r = p.from.reg as integer
            if r == 0 {
                r = o.param as integer
            }
            o2 = c.olhrr(REGTMP & 15, r, p.to.reg as integer, p.scond as integer)
            if p.as == AMOVB or p.as == AMOVBS {
                o2 ^= (1 << 5) | (1 << 6)
            } else if p.as == AMOVH or p.as == AMOVHS {
                o2 ^= 1 << 6
            }
        }
        74 => {
            c.ctxt.diag("ABX $I")
        }
        75 => {
            c.aclass(&p.to)
            if c.instoffset != 0 {
                c.ctxt.diag("non-zero offset in ABX")
            }
            o1 = c.oprrr(p, AADD, p.scond as integer)
            o1 |= immrot(c.instoffset as uint32) as uint32
            o1 |= ((p.to.reg as uint32) & 15) << 16
            o1 |= (REGTMP & 15) << 12
            o2 = c.oprrr(p, AADD, p.scond as integer) | (immrot(0) as uint32) | ((REGPC & 15) << 16) | ((REGLINK & 15) << 12)
            o3 = ((((p.scond as uint32) & C_SCOND) ^ C_SCOND_XOR) << 28) | (0x12fff << 8) | (1 << 4) | (REGTMP & 15)
        }
        76 => {
            c.ctxt.diag("ABXRET")
        }
        77 => {
            c.aclass(&p.from)
            if c.instoffset != 0 {
                c.ctxt.diag("offset must be zero in LDREX")
            }
            o1 = (0x19 << 20) | 0xf9f
            o1 |= ((p.from.reg as uint32) & 15) << 16
            o1 |= ((p.to.reg as uint32) & 15) << 12
            o1 |= (((p.scond as uint32) & C_SCOND) ^ C_SCOND_XOR) << 28
        }
        78 => {
            c.aclass(&p.from)
            if c.instoffset != 0 {
                c.ctxt.diag("offset must be zero in STREX")
            }
            if p.to.reg == p.from.reg or p.to.reg == p.reg {
                c.ctxt.diag("cannot use same register as both source and destination: %v", p)
            }
            o1 = (0x18 << 20) | 0xf90
            o1 |= ((p.from.reg as uint32) & 15) << 16
            o1 |= ((p.reg as uint32) & 15) << 0
            o1 |= ((p.to.reg as uint32) & 15) << 12
            o1 |= (((p.scond as uint32) & C_SCOND) ^ C_SCOND_XOR) << 28
        }
        80 => {
            if p.as == AMOVD {
                o1 = 0xeeb00b00
                o2 = c.oprrr(p, ASUBD, p.scond as integer)
            } else {
                o1 = 0x0eb00a00
                o2 = c.oprrr(p, ASUBF, p.scond as integer)
            }
            let v = 0x70 as int32
            let r = ((p.to.reg as integer) & 15) << 0
            o1 |= (((p.scond as uint32) & C_SCOND) ^ C_SCOND_XOR) << 28
            o1 |= ((r as uint32) & 15) << 12
            o1 |= ((v as uint32) & 0xf) << 0
            o1 |= ((v as uint32) & 0xf0) << 12
            o2 |= (((r as uint32) & 15) << 0) | (((r as uint32) & 15) << 16) | (((r as uint32) & 15) << 12)
        }
        81 => {
            o1 = 0x0eb00a00
            if p.as == AMOVD {
                o1 = 0xeeb00b00
            }
            o1 |= (((p.scond as uint32) & C_SCOND) ^ C_SCOND_XOR) << 28
            o1 |= ((p.to.reg as uint32) & 15) << 12
            let v = c.chipfloat5(assert_as<float>(p.from.val)) as int32
            o1 |= ((v as uint32) & 0xf) << 0
            o1 |= ((v as uint32) & 0xf0) << 12
        }
        82 => {
            o1 = c.oprrr(p, p.as, p.scond as integer)
            o1 |= (((p.reg as uint32) & 15) << 12) | (((p.from.reg as uint32) & 15) << 0)
            o2 = 0x0ef1fa10
            o2 |= (((p.scond as uint32) & C_SCOND) ^ C_SCOND_XOR) << 28
        }
        83 => {
            o1 = c.oprrr(p, p.as, p.scond as integer)
            o1 |= (((p.from.reg as uint32) & 15) << 12) | (1 << 16)
            o2 = 0x0ef1fa10
            o2 |= (((p.scond as uint32) & C_SCOND) ^ C_SCOND_XOR) << 28
        }
        84 => {
            o1 = c.oprrr(p, p.as, p.scond as integer)
            o1 |= ((p.from.reg as uint32) & 15) << 0
            o1 |= ((p.to.reg as uint32) & 15) << 12
        }
        85 => {
            o1 = c.oprrr(p, p.as, p.scond as integer)
            o1 |= ((p.from.reg as uint32) & 15) << 0
            o1 |= ((p.to.reg as uint32) & 15) << 12
        }
        86 => {
            o1 = c.oprrr(p, p.as, p.scond as integer)
            o1 |= ((p.from.reg as uint32) & 15) << 0
            o1 |= (FREGTMP & 15) << 12
            o2 = c.oprrr(p, -AMOVFW, p.scond as integer)
            o2 |= (FREGTMP & 15) << 16
            o2 |= ((p.to.reg as uint32) & 15) << 12
        }
        87 => {
            o1 = c.oprrr(p, -AMOVWF, p.scond as integer)
            o1 |= ((p.from.reg as uint32) & 15) << 12
            o1 |= (FREGTMP & 15) << 16
            o2 = c.oprrr(p, p.as, p.scond as integer)
            o2 |= (FREGTMP & 15) << 0
            o2 |= ((p.to.reg as uint32) & 15) << 12
        }
        88 => {
            o1 = c.oprrr(p, -AMOVWF, p.scond as integer)
            o1 |= ((p.from.reg as uint32) & 15) << 12
            o1 |= ((p.to.reg as uint32) & 15) << 16
        }
        89 => {
            o1 = c.oprrr(p, -AMOVFW, p.scond as integer)
            o1 |= ((p.from.reg as uint32) & 15) << 16
            o1 |= ((p.to.reg as uint32) & 15) << 12
        }
        91 => {
            c.aclass(&p.from)
            if c.instoffset != 0 {
                c.ctxt.diag("offset must be zero in LDREX")
            }
            when p.as is {
                ALDREXD => {
                    o1 = 0x1b << 20
                }
                ALDREXB => {
                    o1 = 0x1d << 20
                }
            }
            o1 |= 0xf9f
            o1 |= ((p.from.reg as uint32) & 15) << 16
            o1 |= ((p.to.reg as uint32) & 15) << 12
            o1 |= (((p.scond as uint32) & C_SCOND) ^ C_SCOND_XOR) << 28
        }
        92 => {
            c.aclass(&p.from)
            if c.instoffset != 0 {
                c.ctxt.diag("offset must be zero in STREX")
            }
            if p.to.reg == p.from.reg or p.to.reg == p.reg or (p.as == ASTREXD and p.to.reg == p.reg + 1) {
                c.ctxt.diag("cannot use same register as both source and destination: %v", p)
            }
            when p.as is {
                ASTREXD => {
                    if p.reg & 1 != 0 {
                        c.ctxt.diag("source register must be even in STREXD: %v", p)
                    }
                    o1 = 0x1a << 20
                }
                ASTREXB => {
                    o1 = 0x1c << 20
                }
            }
            o1 |= 0xf90
            o1 |= ((p.from.reg as uint32) & 15) << 16
            o1 |= ((p.reg as uint32) & 15) << 0
            o1 |= ((p.to.reg as uint32) & 15) << 12
            o1 |= (((p.scond as uint32) & C_SCOND) ^ C_SCOND_XOR) << 28
        }
        93 => {
            o1 = c.omvl(p, &p.from, REGTMP)
            if o1 == 0 {
                break
            }
            o2 = c.olhr(0, REGTMP, p.to.reg as integer, p.scond as integer)
            if p.as == AMOVB or p.as == AMOVBS {
                o2 ^= (1 << 5) | (1 << 6)
            } else if p.as == AMOVH or p.as == AMOVHS {
                o2 ^= 1 << 6
            }
            if o.flag & LPCREL != 0 {
                o3 = o2
                o2 = c.oprrr(p, AADD, p.scond as integer) | (REGTMP & 15) | ((REGPC & 15) << 16) | ((REGTMP & 15) << 12)
            }
        }
        94 => {
            o1 = c.omvl(p, &p.to, REGTMP)
            if o1 == 0 {
                break
            }
            o2 = c.oshr(p.from.reg as integer, 0, REGTMP, p.scond as integer)
            if o.flag & LPCREL != 0 {
                o3 = o2
                o2 = c.oprrr(p, AADD, p.scond as integer) | (REGTMP & 15) | ((REGPC & 15) << 16) | ((REGTMP & 15) << 12)
            }
        }
        95 => {
            o1 = 0xf5d0f000
            o1 |= ((p.from.reg as uint32) & 15) << 16
            if p.from.offset < 0 {
                o1 &= ~((1 << 23) as uint32)
                o1 |= (-p.from.offset & 0xfff) as uint32
            } else {
                o1 |= (p.from.offset & 0xfff) as uint32
            }
        }
        96 => {
            o1 = 0xf7fabcfd
        }
        97 => {
            o1 = c.oprrr(p, p.as, p.scond as integer)
            o1 |= ((p.to.reg as uint32) & 15) << 12
            o1 |= ((p.from.reg as uint32) & 15) << 0
        }
        98 => {
            o1 = c.oprrr(p, p.as, p.scond as integer)
            o1 |= ((p.to.reg as uint32) & 15) << 16
            o1 |= ((p.from.reg as uint32) & 15) << 8
            o1 |= ((p.reg as uint32) & 15) << 0
        }
        99 => {
            o1 = c.oprrr(p, p.as, p.scond as integer)
            o1 |= ((p.to.reg as uint32) & 15) << 16
            o1 |= ((p.from.reg as uint32) & 15) << 8
            o1 |= ((p.reg as uint32) & 15) << 0
            o1 |= ((p.to.offset & 15) << 12) as uint32
        }
        105 => {
            o1 = c.oprrr(p, p.as, p.scond as integer)
            let rf = p.from.reg as integer
            let rt = p.to.reg as integer
            let mutable r = p.reg as integer
            if r == 0 {
                r = rt
            }
            o1 |= (((rf as uint32) & 15) << 8) | (((r as uint32) & 15) << 0) | (((rt as uint32) & 15) << 16)
        }
        110 => {
            o1 = 0xf57ff050
            let mutable mbop = 0 as uint32
            when c.aclass(&p.from) is {
                C_SPR => {
                    for f in mb_op {
                        if f.reg == p.from.reg {
                            mbop = f.enc
                            break
                        }
                    }
                }
                C_RCON => {
                    for f in mb_op {
                        let enc = c.instoffset as uint32
                        if f.enc == enc {
                            mbop = enc
                            break
                        }
                    }
                }
                C_NONE => {
                    mbop = 0xf
                }
            }
            if mbop == 0 {
                c.ctxt.diag("illegal mb option:\n%v", p)
            }
            o1 |= mbop
        }
        114 => {
            c.aclass(&p.from)
            o1 = c.oprrr(p, ABIC, p.scond as integer)
            o1 |= immrot(~(c.instoffset as uint32)) as uint32
            let rt = p.to.reg as integer
            let mutable r = p.reg as integer
            if r == 0 {
                r = rt
            }
            o1 |= (((r as uint32) & 15) << 16) | (((rt as uint32) & 15) << 12)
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
    out[5] = o6
}

function (mutable c: &Ctxt5).movxt(p: &obj::Prog) -> uint32 {
    let mutable o1 = (((p.scond as uint32) & C_SCOND) ^ C_SCOND_XOR) << 28
    when p.as is {
        AMOVB | AMOVBS => {
            o1 |= (0x6af << 16) | (0x7 << 4)
        }
        AMOVH | AMOVHS => {
            o1 |= (0x6bf << 16) | (0x7 << 4)
        }
        AMOVBU => {
            o1 |= (0x6ef << 16) | (0x7 << 4)
        }
        AMOVHU => {
            o1 |= (0x6ff << 16) | (0x7 << 4)
        }
        _ => {
            c.ctxt.diag("illegal combination: %v", p)
        }
    }
    when p.from.offset & ~0xf is {
        SHIFT_RR | SHIFT_RR | (8 << 7) | SHIFT_RR | (16 << 7) | SHIFT_RR | (24 << 7) => {
            o1 |= (p.from.offset as uint32) & 0xc0f
        }
        _ => {
            c.ctxt.diag("illegal shift: %v", p)
        }
    }
    o1 |= ((p.to.reg as uint32) & 15) << 12
    return o1
}

function (mutable c: &Ctxt5).mov(mutable p: &obj::Prog) -> uint32 {
    c.aclass(&p.from)
    let mutable o1 = c.oprrr(p, p.as, p.scond as integer)
    o1 |= p.from.offset as uint32
    let mutable rt = p.to.reg as integer
    if p.to.type == obj::TYPE_NONE {
        rt = 0
    }
    let mutable r = p.reg as integer
    if p.as == AMOVW or p.as == AMVN {
        r = 0
    } else if r == 0 {
        r = rt
    }
    o1 |= (((r as uint32) & 15) << 16) | (((rt as uint32) & 15) << 12)
    return o1
}

function (mutable c: &Ctxt5).oprrr(p: &obj::Prog, a: obj::As, sc: integer) -> uint32 {
    let mutable o = (((sc as uint32) & C_SCOND) ^ C_SCOND_XOR) << 28
    if sc & C_SBIT != 0 {
        o |= 1 << 20
    }
    when a is {
        ADIVHW => {
            return o | (0x71 << 20) | (0xf << 12) | (0x1 << 4)
        }
        ADIVUHW => {
            return o | (0x73 << 20) | (0xf << 12) | (0x1 << 4)
        }
        AMMUL => {
            return o | (0x75 << 20) | (0xf << 12) | (0x1 << 4)
        }
        AMULS => {
            return o | (0x6 << 20) | (0x9 << 4)
        }
        AMMULA => {
            return o | (0x75 << 20) | (0x1 << 4)
        }
        AMMULS => {
            return o | (0x75 << 20) | (0xd << 4)
        }
        AMULU | AMUL => {
            return o | (0x0 << 21) | (0x9 << 4)
        }
        AMULA => {
            return o | (0x1 << 21) | (0x9 << 4)
        }
        AMULLU => {
            return o | (0x4 << 21) | (0x9 << 4)
        }
        AMULL => {
            return o | (0x6 << 21) | (0x9 << 4)
        }
        AMULALU => {
            return o | (0x5 << 21) | (0x9 << 4)
        }
        AMULAL => {
            return o | (0x7 << 21) | (0x9 << 4)
        }
        AAND => {
            return o | (0x0 << 21)
        }
        AEOR => {
            return o | (0x1 << 21)
        }
        ASUB => {
            return o | (0x2 << 21)
        }
        ARSB => {
            return o | (0x3 << 21)
        }
        AADD => {
            return o | (0x4 << 21)
        }
        AADC => {
            return o | (0x5 << 21)
        }
        ASBC => {
            return o | (0x6 << 21)
        }
        ARSC => {
            return o | (0x7 << 21)
        }
        ATST => {
            return o | (0x8 << 21) | (1 << 20)
        }
        ATEQ => {
            return o | (0x9 << 21) | (1 << 20)
        }
        ACMP => {
            return o | (0xa << 21) | (1 << 20)
        }
        ACMN => {
            return o | (0xb << 21) | (1 << 20)
        }
        AORR => {
            return o | (0xc << 21)
        }
        AMOVB | AMOVH | AMOVW => {
            if sc & (C_PBIT | C_WBIT) != 0 {
                c.ctxt.diag("invalid .P/.W suffix: %v", p)
            }
            return o | (0xd << 21)
        }
        ABIC => {
            return o | (0xe << 21)
        }
        AMVN => {
            return o | (0xf << 21)
        }
        ASLL => {
            return o | (0xd << 21) | (0 << 5)
        }
        ASRL => {
            return o | (0xd << 21) | (1 << 5)
        }
        ASRA => {
            return o | (0xd << 21) | (2 << 5)
        }
        ASWI => {
            return o | (0xf << 24)
        }
        AADDD => {
            return o | (0xe << 24) | (0x3 << 20) | (0xb << 8) | (0 << 4)
        }
        AADDF => {
            return o | (0xe << 24) | (0x3 << 20) | (0xa << 8) | (0 << 4)
        }
        ASUBD => {
            return o | (0xe << 24) | (0x3 << 20) | (0xb << 8) | (4 << 4)
        }
        ASUBF => {
            return o | (0xe << 24) | (0x3 << 20) | (0xa << 8) | (4 << 4)
        }
        AMULD => {
            return o | (0xe << 24) | (0x2 << 20) | (0xb << 8) | (0 << 4)
        }
        AMULF => {
            return o | (0xe << 24) | (0x2 << 20) | (0xa << 8) | (0 << 4)
        }
        ANMULD => {
            return o | (0xe << 24) | (0x2 << 20) | (0xb << 8) | (0x4 << 4)
        }
        ANMULF => {
            return o | (0xe << 24) | (0x2 << 20) | (0xa << 8) | (0x4 << 4)
        }
        AMULAD => {
            return o | (0xe << 24) | (0xb << 8)
        }
        AMULAF => {
            return o | (0xe << 24) | (0xa << 8)
        }
        AMULSD => {
            return o | (0xe << 24) | (0xb << 8) | (0x4 << 4)
        }
        AMULSF => {
            return o | (0xe << 24) | (0xa << 8) | (0x4 << 4)
        }
        ANMULAD => {
            return o | (0xe << 24) | (0x1 << 20) | (0xb << 8) | (0x4 << 4)
        }
        ANMULAF => {
            return o | (0xe << 24) | (0x1 << 20) | (0xa << 8) | (0x4 << 4)
        }
        ANMULSD => {
            return o | (0xe << 24) | (0x1 << 20) | (0xb << 8)
        }
        ANMULSF => {
            return o | (0xe << 24) | (0x1 << 20) | (0xa << 8)
        }
        AFMULAD => {
            return o | (0xe << 24) | (0xa << 20) | (0xb << 8)
        }
        AFMULAF => {
            return o | (0xe << 24) | (0xa << 20) | (0xa << 8)
        }
        AFMULSD => {
            return o | (0xe << 24) | (0xa << 20) | (0xb << 8) | (0x4 << 4)
        }
        AFMULSF => {
            return o | (0xe << 24) | (0xa << 20) | (0xa << 8) | (0x4 << 4)
        }
        AFNMULAD => {
            return o | (0xe << 24) | (0x9 << 20) | (0xb << 8) | (0x4 << 4)
        }
        AFNMULAF => {
            return o | (0xe << 24) | (0x9 << 20) | (0xa << 8) | (0x4 << 4)
        }
        AFNMULSD => {
            return o | (0xe << 24) | (0x9 << 20) | (0xb << 8)
        }
        AFNMULSF => {
            return o | (0xe << 24) | (0x9 << 20) | (0xa << 8)
        }
        ADIVD => {
            return o | (0xe << 24) | (0x8 << 20) | (0xb << 8) | (0 << 4)
        }
        ADIVF => {
            return o | (0xe << 24) | (0x8 << 20) | (0xa << 8) | (0 << 4)
        }
        ASQRTD => {
            return o | (0xe << 24) | (0xb << 20) | (1 << 16) | (0xb << 8) | (0xc << 4)
        }
        ASQRTF => {
            return o | (0xe << 24) | (0xb << 20) | (1 << 16) | (0xa << 8) | (0xc << 4)
        }
        AABSD => {
            return o | (0xe << 24) | (0xb << 20) | (0 << 16) | (0xb << 8) | (0xc << 4)
        }
        AABSF => {
            return o | (0xe << 24) | (0xb << 20) | (0 << 16) | (0xa << 8) | (0xc << 4)
        }
        ANEGD => {
            return o | (0xe << 24) | (0xb << 20) | (1 << 16) | (0xb << 8) | (0x4 << 4)
        }
        ANEGF => {
            return o | (0xe << 24) | (0xb << 20) | (1 << 16) | (0xa << 8) | (0x4 << 4)
        }
        ACMPD => {
            return o | (0xe << 24) | (0xb << 20) | (4 << 16) | (0xb << 8) | (0xc << 4)
        }
        ACMPF => {
            return o | (0xe << 24) | (0xb << 20) | (4 << 16) | (0xa << 8) | (0xc << 4)
        }
        AMOVF => {
            return o | (0xe << 24) | (0xb << 20) | (0 << 16) | (0xa << 8) | (4 << 4)
        }
        AMOVD => {
            return o | (0xe << 24) | (0xb << 20) | (0 << 16) | (0xb << 8) | (4 << 4)
        }
        AMOVDF => {
            return o | (0xe << 24) | (0xb << 20) | (7 << 16) | (0xa << 8) | (0xc << 4) | (1 << 8)
        }
        AMOVFD => {
            return o | (0xe << 24) | (0xb << 20) | (7 << 16) | (0xa << 8) | (0xc << 4) | (0 << 8)
        }
        AMOVWF => {
            if sc & C_UBIT == 0 {
                o |= 1 << 7
            }
            return o | (0xe << 24) | (0xb << 20) | (8 << 16) | (0xa << 8) | (4 << 4) | (0 << 18) | (0 << 8)
        }
        AMOVWD => {
            if sc & C_UBIT == 0 {
                o |= 1 << 7
            }
            return o | (0xe << 24) | (0xb << 20) | (8 << 16) | (0xa << 8) | (4 << 4) | (0 << 18) | (1 << 8)
        }
        AMOVFW => {
            if sc & C_UBIT == 0 {
                o |= 1 << 16
            }
            return o | (0xe << 24) | (0xb << 20) | (8 << 16) | (0xa << 8) | (4 << 4) | (1 << 18) | (0 << 8) | (1 << 7)
        }
        AMOVDW => {
            if sc & C_UBIT == 0 {
                o |= 1 << 16
            }
            return o | (0xe << 24) | (0xb << 20) | (8 << 16) | (0xa << 8) | (4 << 4) | (1 << 18) | (1 << 8) | (1 << 7)
        }
        -AMOVWF => {
            return o | (0xe << 24) | (0x0 << 20) | (0xb << 8) | (1 << 4)
        }
        -AMOVFW => {
            return o | (0xe << 24) | (0x1 << 20) | (0xb << 8) | (1 << 4)
        }
        -ACMP => {
            return o | (0x3 << 24) | (0x5 << 20)
        }
        ABFX => {
            return o | (0x3d << 21) | (0x5 << 4)
        }
        ABFXU => {
            return o | (0x3f << 21) | (0x5 << 4)
        }
        ABFC => {
            return o | (0x3e << 21) | 0x1f
        }
        ABFI => {
            return o | (0x3e << 21) | (0x1 << 4)
        }
        AXTAB => {
            return o | (0x6a << 20) | (0x7 << 4)
        }
        AXTAH => {
            return o | (0x6b << 20) | (0x7 << 4)
        }
        AXTABU => {
            return o | (0x6e << 20) | (0x7 << 4)
        }
        AXTAHU => {
            return o | (0x6f << 20) | (0x7 << 4)
        }
        ACLZ => {
            return (o & (0xf << 28)) | (0x16f << 16) | (0xf1 << 4)
        }
        AREV => {
            return (o & (0xf << 28)) | (0x6bf << 16) | (0xf3 << 4)
        }
        AREV16 => {
            return (o & (0xf << 28)) | (0x6bf << 16) | (0xfb << 4)
        }
        AREVSH => {
            return (o & (0xf << 28)) | (0x6ff << 16) | (0xfb << 4)
        }
        ARBIT => {
            return (o & (0xf << 28)) | (0x6ff << 16) | (0xf3 << 4)
        }
        AMULWT => {
            return (o & (0xf << 28)) | (0x12 << 20) | (0xe << 4)
        }
        AMULWB => {
            return (o & (0xf << 28)) | (0x12 << 20) | (0xa << 4)
        }
        AMULBB => {
            return (o & (0xf << 28)) | (0x16 << 20) | (0x8 << 4)
        }
        AMULAWT => {
            return (o & (0xf << 28)) | (0x12 << 20) | (0xc << 4)
        }
        AMULAWB => {
            return (o & (0xf << 28)) | (0x12 << 20) | (0x8 << 4)
        }
        AMULABB => {
            return (o & (0xf << 28)) | (0x10 << 20) | (0x8 << 4)
        }
        ABL => {
            return (o & (0xf << 28)) | (0x12fff3 << 4)
        }
    }
    c.ctxt.diag("%v: bad rrr %d", p, a)
    return 0
}

function (mutable c: &Ctxt5).opbra(p: &obj::Prog, a: obj::As, mutable sc: integer) -> uint32 {
    sc &= C_SCOND
    sc ^= C_SCOND_XOR
    if a == ABL or a == obj::ADUFFZERO or a == obj::ADUFFCOPY {
        return ((sc as uint32) << 28) | (0x5 << 25) | (0x1 << 24)
    }
    if sc != 0xe {
        c.ctxt.diag("%v: .COND on bcond instruction", p)
    }
    when a is {
        ABEQ => {
            return (0x0 << 28) | (0x5 << 25)
        }
        ABNE => {
            return (0x1 << 28) | (0x5 << 25)
        }
        ABCS => {
            return (0x2 << 28) | (0x5 << 25)
        }
        ABHS => {
            return (0x2 << 28) | (0x5 << 25)
        }
        ABCC => {
            return (0x3 << 28) | (0x5 << 25)
        }
        ABLO => {
            return (0x3 << 28) | (0x5 << 25)
        }
        ABMI => {
            return (0x4 << 28) | (0x5 << 25)
        }
        ABPL => {
            return (0x5 << 28) | (0x5 << 25)
        }
        ABVS => {
            return (0x6 << 28) | (0x5 << 25)
        }
        ABVC => {
            return (0x7 << 28) | (0x5 << 25)
        }
        ABHI => {
            return (0x8 << 28) | (0x5 << 25)
        }
        ABLS => {
            return (0x9 << 28) | (0x5 << 25)
        }
        ABGE => {
            return (0xa << 28) | (0x5 << 25)
        }
        ABLT => {
            return (0xb << 28) | (0x5 << 25)
        }
        ABGT => {
            return (0xc << 28) | (0x5 << 25)
        }
        ABLE => {
            return (0xd << 28) | (0x5 << 25)
        }
        AB => {
            return (0xe << 28) | (0x5 << 25)
        }
    }
    c.ctxt.diag("%v: bad bra %v", p, a)
    return 0
}

function (mutable c: &Ctxt5).olr(mutable v: int32, b: integer, r: integer, sc: integer) -> uint32 {
    let mutable o = (((sc as uint32) & C_SCOND) ^ C_SCOND_XOR) << 28
    if sc & C_PBIT == 0 {
        o |= 1 << 24
    }
    if sc & C_UBIT == 0 {
        o |= 1 << 23
    }
    if sc & C_WBIT != 0 {
        o |= 1 << 21
    }
    o |= (1 << 26) | (1 << 20)
    if v < 0 {
        if sc & C_UBIT != 0 {
            c.ctxt.diag(".U on neg offset")
        }
        v = -v
        o ^= 1 << 23
    }
    if v >= 1 << 12 or v < 0 {
        c.ctxt.diag("literal span too large: %d (R%d)\n%v", v, b, c.printp)
    }
    o |= v as uint32
    o |= ((b as uint32) & 15) << 16
    o |= ((r as uint32) & 15) << 12
    return o
}

function (mutable c: &Ctxt5).olhr(mutable v: int32, b: integer, r: integer, sc: integer) -> uint32 {
    let mutable o = (((sc as uint32) & C_SCOND) ^ C_SCOND_XOR) << 28
    if sc & C_PBIT == 0 {
        o |= 1 << 24
    }
    if sc & C_WBIT != 0 {
        o |= 1 << 21
    }
    o |= (1 << 23) | (1 << 20) | (0xb << 4)
    if v < 0 {
        v = -v
        o ^= 1 << 23
    }
    if v >= 1 << 8 or v < 0 {
        c.ctxt.diag("literal span too large: %d (R%d)\n%v", v, b, c.printp)
    }
    o |= ((v as uint32) & 0xf) | (((v as uint32) >> 4) << 8) | (1 << 22)
    o |= ((b as uint32) & 15) << 16
    o |= ((r as uint32) & 15) << 12
    return o
}

function (mutable c: &Ctxt5).osr(a: obj::As, r: integer, v: int32, b: integer, sc: integer) -> uint32 {
    let mutable o = c.olr(v, b, r, sc) ^ (1 << 20)
    if a != AMOVW {
        o |= 1 << 22
    }
    return o
}

function (mutable c: &Ctxt5).oshr(r: integer, v: int32, b: integer, sc: integer) -> uint32 {
    let o = c.olhr(v, b, r, sc) ^ (1 << 20)
    return o
}

function (mutable c: &Ctxt5).osrr(r: integer, i: integer, b: integer, sc: integer) -> uint32 {
    return c.olr(i as int32, b, r, sc) ^ ((1 << 25) | (1 << 20))
}

function (mutable c: &Ctxt5).oshrr(r: integer, i: integer, b: integer, sc: integer) -> uint32 {
    return c.olhr(i as int32, b, r, sc) ^ ((1 << 22) | (1 << 20))
}

function (mutable c: &Ctxt5).olrr(i: integer, b: integer, r: integer, sc: integer) -> uint32 {
    return c.olr(i as int32, b, r, sc) ^ (1 << 25)
}

function (mutable c: &Ctxt5).olhrr(i: integer, b: integer, r: integer, sc: integer) -> uint32 {
    return c.olhr(i as int32, b, r, sc) ^ (1 << 22)
}

function (mutable c: &Ctxt5).ofsr(a: obj::As, r: integer, mutable v: int32, b: integer, sc: integer, p: &obj::Prog) -> uint32 {
    let mutable o = (((sc as uint32) & C_SCOND) ^ C_SCOND_XOR) << 28
    if sc & C_PBIT == 0 {
        o |= 1 << 24
    }
    if sc & C_WBIT != 0 {
        o |= 1 << 21
    }
    o |= (6 << 25) | (1 << 24) | (1 << 23) | (10 << 8)
    if v < 0 {
        v = -v
        o ^= 1 << 23
    }
    if v & 3 != 0 {
        c.ctxt.diag("odd offset for floating point op: %d\n%v", v, p)
    } else if v >= 1 << 10 or v < 0 {
        c.ctxt.diag("literal span too large: %d\n%v", v, p)
    }
    o |= ((v as uint32) >> 2) & 0xFF
    o |= ((b as uint32) & 15) << 16
    o |= ((r as uint32) & 15) << 12
    when a is {
        AMOVD => {
            o |= 1 << 8
            {
                break
            }
        }
        AMOVF => {
            break
        }
        _ => {
            c.ctxt.diag("bad fst %v", a)
            {
                o |= 1 << 8
            }
            {
                break
            }
        }
    }
    return o
}

// MOVW $"lower 16-bit", Reg
function (c: &Ctxt5).omvs(p: &obj::Prog, a: &obj::Addr, dr: integer) -> uint32 {
    let mutable o1 = (((p.scond as uint32) & C_SCOND) ^ C_SCOND_XOR) << 28
    o1 |= 0x30 << 20
    o1 |= ((dr as uint32) & 15) << 12
    o1 |= (a.offset as uint32) & 0x0fff
    o1 |= ((a.offset as uint32) & 0xf000) << 4
    return o1
}

// MVN $C_NCON, Reg -> MOVW $C_RCON, Reg
function (mutable c: &Ctxt5).omvr(p: &obj::Prog, a: &obj::Addr, dr: integer) -> uint32 {
    let mutable o1 = c.oprrr(p, AMOVW, p.scond as integer)
    o1 |= ((dr as uint32) & 15) << 12
    let v = immrot(~(a.offset as uint32))
    if v == 0 {
        c.ctxt.diag("%v: missing literal", p)
        return 0
    }
    o1 |= v as uint32
    return o1
}

function (mutable c: &Ctxt5).omvl(p: &obj::Prog, a: &obj::Addr, dr: integer) -> uint32 {
    let mutable o1: uint32 = 0
    if p.pool == nil {
        c.aclass(a)
        let v = immrot(~(c.instoffset as uint32))
        if v == 0 {
            c.ctxt.diag("%v: missing literal", p)
            return 0
        }
        o1 = c.oprrr(p, AMVN, (p.scond as integer) & C_SCOND)
        o1 |= v as uint32
        o1 |= ((dr as uint32) & 15) << 12
    } else {
        let v = (p.pool.pc - p.pc - 8) as int32
        o1 = c.olr(v, REGPC, dr, (p.scond as integer) & C_SCOND)
    }
    return o1
}

function (c: &Ctxt5).chipzero5(e: float) -> integer {
    if buildcfg::goarm.version < 7 or buildcfg::goarm.soft_float or math::float64bits(e) != 0 {
        return -1
    }
    return 0
}

function (c: &Ctxt5).chipfloat5(e: float) -> integer {
    if buildcfg::goarm.version < 7 or buildcfg::goarm.soft_float {
        return -1
    }
    let ei = math::float64bits(e)
    let l = ei as uint32
    let h = (ei >> 32) as uint32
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

function nocache(mutable p: &obj::Prog) {
    p.optab = 0
    p.from.class = 0
    if p.get_from3() != nil {
        p.get_from3().class = 0
    }
    p.to.class = 0
}
