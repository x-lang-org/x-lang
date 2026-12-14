// cmd/9l/optab.c, cmd/9l/asmout.c from Vita Nuova.
//
//	Copyright © 1994-1999 Lucent Technologies Inc.  All rights reserved.
//	Portions Copyright © 1995-1997 C H Forsyth (forsyth@terzarima.net)
//	Portions Copyright © 1997-1999 Vita Nuova Limited
//	Portions Copyright © 2000-2008 Vita Nuova Holdings Limited (www.vitanuova.com)
//	Portions Copyright © 2004,2006 Bruce Ellis
//	Portions Copyright © 2005-2007 C H Forsyth (forsyth@terzarima.net)
//	Revisions Copyright © 2000-2008 Lucent Technologies Inc. and others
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

// Translated from go1.27.5 src/cmd/internal/obj/mips/asm0.go
module mips

import cmd.internal.obj
import cmd.internal.objabi
import cmd.internal.sys
import fmt
import log
import slices

// Ctxt0 holds state while assembling a single function.
// Each function gets a fresh ctxt0.
// This allows for multiple functions to be safely concurrently assembled.
struct Ctxt0 {
    ctxt: &obj::Link,
    newprog: obj::ProgAlloc,
    cursym: &obj::LSym,
    autosize: int32,
    instoffset: int64,
    pc: int64,
}

const MIPS64_FUNC_ALIGN = 8

const R0ISZERO = 1

export struct Optab {
    as: obj::As,
    a1: uint8,
    a2: uint8,
    a3: uint8,
    type_: int8,
    size: int8,
    param: int16,
    family: sys::ArchFamily,
    flag: uint8,
}

// Optab.flag
export const NOTUSETMP = 1

let mutable optab: [Optab] = [Optab {
    as: obj::ATEXT,
    a1: C_LEXT,
    a2: C_NONE,
    a3: C_TEXTSIZE,
    type_: 0,
    size: 0,
    param: 0,
    family: sys::MIPS64,
    flag: 0,
}, Optab { as: obj::ATEXT, a1: C_ADDR, a2: C_NONE, a3: C_TEXTSIZE, type_: 0, size: 0, param: 0, family: 0, flag: 0 }, Optab { as: AMOVW, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 1, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AMOVV, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 1, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVB, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 12, size: 8, param: 0, family: 0, flag: NOTUSETMP }, Optab { as: AMOVBU, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 13, size: 4, param: 0, family: 0, flag: 0 }, Optab {
    as: AMOVWU,
    a1: C_REG,
    a2: C_NONE,
    a3: C_REG,
    type_: 14,
    size: 8,
    param: 0,
    family: sys::MIPS64,
    flag: NOTUSETMP,
}, Optab { as: ASUB, a1: C_REG, a2: C_REG, a3: C_REG, type_: 2, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: ASUBV, a1: C_REG, a2: C_REG, a3: C_REG, type_: 2, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AADD, a1: C_REG, a2: C_REG, a3: C_REG, type_: 2, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AADDV, a1: C_REG, a2: C_REG, a3: C_REG, type_: 2, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AAND, a1: C_REG, a2: C_REG, a3: C_REG, type_: 2, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: ASUB, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 2, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: ASUBV, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 2, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AADD, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 2, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AADDV, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 2, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AAND, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 2, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: ACMOVN, a1: C_REG, a2: C_REG, a3: C_REG, type_: 2, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: ANEGW, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 2, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: ANEGV, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 2, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: ASLL, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 9, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: ASLL, a1: C_REG, a2: C_REG, a3: C_REG, type_: 9, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: ASLLV, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 9, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: ASLLV, a1: C_REG, a2: C_REG, a3: C_REG, type_: 9, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: ACLO, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 9, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AADDF, a1: C_FREG, a2: C_NONE, a3: C_FREG, type_: 32, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AADDF, a1: C_FREG, a2: C_REG, a3: C_FREG, type_: 32, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: ACMPEQF, a1: C_FREG, a2: C_REG, a3: C_NONE, type_: 32, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AABSF, a1: C_FREG, a2: C_NONE, a3: C_FREG, type_: 33, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AMOVVF, a1: C_FREG, a2: C_NONE, a3: C_FREG, type_: 33, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVF, a1: C_FREG, a2: C_NONE, a3: C_FREG, type_: 33, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AMOVD, a1: C_FREG, a2: C_NONE, a3: C_FREG, type_: 33, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AMOVW, a1: C_REG, a2: C_NONE, a3: C_SEXT, type_: 7, size: 4, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVWU, a1: C_REG, a2: C_NONE, a3: C_SEXT, type_: 7, size: 4, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVV, a1: C_REG, a2: C_NONE, a3: C_SEXT, type_: 7, size: 4, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVB, a1: C_REG, a2: C_NONE, a3: C_SEXT, type_: 7, size: 4, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVBU, a1: C_REG, a2: C_NONE, a3: C_SEXT, type_: 7, size: 4, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVWL, a1: C_REG, a2: C_NONE, a3: C_SEXT, type_: 7, size: 4, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVVL, a1: C_REG, a2: C_NONE, a3: C_SEXT, type_: 7, size: 4, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVW, a1: C_REG, a2: C_NONE, a3: C_SAUTO, type_: 7, size: 4, param: REGSP, family: 0, flag: 0 }, Optab { as: AMOVWU, a1: C_REG, a2: C_NONE, a3: C_SAUTO, type_: 7, size: 4, param: REGSP, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVV, a1: C_REG, a2: C_NONE, a3: C_SAUTO, type_: 7, size: 4, param: REGSP, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVB, a1: C_REG, a2: C_NONE, a3: C_SAUTO, type_: 7, size: 4, param: REGSP, family: 0, flag: 0 }, Optab { as: AMOVBU, a1: C_REG, a2: C_NONE, a3: C_SAUTO, type_: 7, size: 4, param: REGSP, family: 0, flag: 0 }, Optab { as: AMOVWL, a1: C_REG, a2: C_NONE, a3: C_SAUTO, type_: 7, size: 4, param: REGSP, family: 0, flag: 0 }, Optab { as: AMOVVL, a1: C_REG, a2: C_NONE, a3: C_SAUTO, type_: 7, size: 4, param: REGSP, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVW, a1: C_REG, a2: C_NONE, a3: C_SOREG, type_: 7, size: 4, param: REGZERO, family: 0, flag: 0 }, Optab {
    as: AMOVWU,
    a1: C_REG,
    a2: C_NONE,
    a3: C_SOREG,
    type_: 7,
    size: 4,
    param: REGZERO,
    family: sys::MIPS64,
    flag: 0,
}, Optab { as: AMOVV, a1: C_REG, a2: C_NONE, a3: C_SOREG, type_: 7, size: 4, param: REGZERO, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVB, a1: C_REG, a2: C_NONE, a3: C_SOREG, type_: 7, size: 4, param: REGZERO, family: 0, flag: 0 }, Optab { as: AMOVBU, a1: C_REG, a2: C_NONE, a3: C_SOREG, type_: 7, size: 4, param: REGZERO, family: 0, flag: 0 }, Optab { as: AMOVWL, a1: C_REG, a2: C_NONE, a3: C_SOREG, type_: 7, size: 4, param: REGZERO, family: 0, flag: 0 }, Optab {
    as: AMOVVL,
    a1: C_REG,
    a2: C_NONE,
    a3: C_SOREG,
    type_: 7,
    size: 4,
    param: REGZERO,
    family: sys::MIPS64,
    flag: 0,
}, Optab { as: ASC, a1: C_REG, a2: C_NONE, a3: C_SOREG, type_: 7, size: 4, param: REGZERO, family: 0, flag: 0 }, Optab { as: ASCV, a1: C_REG, a2: C_NONE, a3: C_SOREG, type_: 7, size: 4, param: REGZERO, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVW, a1: C_SEXT, a2: C_NONE, a3: C_REG, type_: 8, size: 4, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVWU, a1: C_SEXT, a2: C_NONE, a3: C_REG, type_: 8, size: 4, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVV, a1: C_SEXT, a2: C_NONE, a3: C_REG, type_: 8, size: 4, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVB, a1: C_SEXT, a2: C_NONE, a3: C_REG, type_: 8, size: 4, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVBU, a1: C_SEXT, a2: C_NONE, a3: C_REG, type_: 8, size: 4, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVWL, a1: C_SEXT, a2: C_NONE, a3: C_REG, type_: 8, size: 4, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVVL, a1: C_SEXT, a2: C_NONE, a3: C_REG, type_: 8, size: 4, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVW, a1: C_SAUTO, a2: C_NONE, a3: C_REG, type_: 8, size: 4, param: REGSP, family: 0, flag: 0 }, Optab { as: AMOVWU, a1: C_SAUTO, a2: C_NONE, a3: C_REG, type_: 8, size: 4, param: REGSP, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVV, a1: C_SAUTO, a2: C_NONE, a3: C_REG, type_: 8, size: 4, param: REGSP, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVB, a1: C_SAUTO, a2: C_NONE, a3: C_REG, type_: 8, size: 4, param: REGSP, family: 0, flag: 0 }, Optab { as: AMOVBU, a1: C_SAUTO, a2: C_NONE, a3: C_REG, type_: 8, size: 4, param: REGSP, family: 0, flag: 0 }, Optab { as: AMOVWL, a1: C_SAUTO, a2: C_NONE, a3: C_REG, type_: 8, size: 4, param: REGSP, family: 0, flag: 0 }, Optab { as: AMOVVL, a1: C_SAUTO, a2: C_NONE, a3: C_REG, type_: 8, size: 4, param: REGSP, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVW, a1: C_SOREG, a2: C_NONE, a3: C_REG, type_: 8, size: 4, param: REGZERO, family: 0, flag: 0 }, Optab {
    as: AMOVWU,
    a1: C_SOREG,
    a2: C_NONE,
    a3: C_REG,
    type_: 8,
    size: 4,
    param: REGZERO,
    family: sys::MIPS64,
    flag: 0,
}, Optab { as: AMOVV, a1: C_SOREG, a2: C_NONE, a3: C_REG, type_: 8, size: 4, param: REGZERO, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVB, a1: C_SOREG, a2: C_NONE, a3: C_REG, type_: 8, size: 4, param: REGZERO, family: 0, flag: 0 }, Optab { as: AMOVBU, a1: C_SOREG, a2: C_NONE, a3: C_REG, type_: 8, size: 4, param: REGZERO, family: 0, flag: 0 }, Optab { as: AMOVWL, a1: C_SOREG, a2: C_NONE, a3: C_REG, type_: 8, size: 4, param: REGZERO, family: 0, flag: 0 }, Optab {
    as: AMOVVL,
    a1: C_SOREG,
    a2: C_NONE,
    a3: C_REG,
    type_: 8,
    size: 4,
    param: REGZERO,
    family: sys::MIPS64,
    flag: 0,
}, Optab { as: ALL, a1: C_SOREG, a2: C_NONE, a3: C_REG, type_: 8, size: 4, param: REGZERO, family: 0, flag: 0 }, Optab { as: ALLV, a1: C_SOREG, a2: C_NONE, a3: C_REG, type_: 8, size: 4, param: REGZERO, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVW, a1: C_REG, a2: C_NONE, a3: C_LEXT, type_: 35, size: 12, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVWU, a1: C_REG, a2: C_NONE, a3: C_LEXT, type_: 35, size: 12, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVV, a1: C_REG, a2: C_NONE, a3: C_LEXT, type_: 35, size: 12, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVB, a1: C_REG, a2: C_NONE, a3: C_LEXT, type_: 35, size: 12, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVBU, a1: C_REG, a2: C_NONE, a3: C_LEXT, type_: 35, size: 12, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVW, a1: C_REG, a2: C_NONE, a3: C_LAUTO, type_: 35, size: 12, param: REGSP, family: 0, flag: 0 }, Optab {
    as: AMOVWU,
    a1: C_REG,
    a2: C_NONE,
    a3: C_LAUTO,
    type_: 35,
    size: 12,
    param: REGSP,
    family: sys::MIPS64,
    flag: 0,
}, Optab { as: AMOVV, a1: C_REG, a2: C_NONE, a3: C_LAUTO, type_: 35, size: 12, param: REGSP, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVB, a1: C_REG, a2: C_NONE, a3: C_LAUTO, type_: 35, size: 12, param: REGSP, family: 0, flag: 0 }, Optab { as: AMOVBU, a1: C_REG, a2: C_NONE, a3: C_LAUTO, type_: 35, size: 12, param: REGSP, family: 0, flag: 0 }, Optab { as: AMOVW, a1: C_REG, a2: C_NONE, a3: C_LOREG, type_: 35, size: 12, param: REGZERO, family: 0, flag: 0 }, Optab {
    as: AMOVWU,
    a1: C_REG,
    a2: C_NONE,
    a3: C_LOREG,
    type_: 35,
    size: 12,
    param: REGZERO,
    family: sys::MIPS64,
    flag: 0,
}, Optab {
    as: AMOVV,
    a1: C_REG,
    a2: C_NONE,
    a3: C_LOREG,
    type_: 35,
    size: 12,
    param: REGZERO,
    family: sys::MIPS64,
    flag: 0,
}, Optab { as: AMOVB, a1: C_REG, a2: C_NONE, a3: C_LOREG, type_: 35, size: 12, param: REGZERO, family: 0, flag: 0 }, Optab { as: AMOVBU, a1: C_REG, a2: C_NONE, a3: C_LOREG, type_: 35, size: 12, param: REGZERO, family: 0, flag: 0 }, Optab { as: ASC, a1: C_REG, a2: C_NONE, a3: C_LOREG, type_: 35, size: 12, param: REGZERO, family: 0, flag: 0 }, Optab { as: AMOVW, a1: C_REG, a2: C_NONE, a3: C_ADDR, type_: 50, size: 8, param: 0, family: sys::MIPS, flag: 0 }, Optab { as: AMOVW, a1: C_REG, a2: C_NONE, a3: C_ADDR, type_: 50, size: 12, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVWU, a1: C_REG, a2: C_NONE, a3: C_ADDR, type_: 50, size: 12, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVV, a1: C_REG, a2: C_NONE, a3: C_ADDR, type_: 50, size: 12, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVB, a1: C_REG, a2: C_NONE, a3: C_ADDR, type_: 50, size: 8, param: 0, family: sys::MIPS, flag: 0 }, Optab { as: AMOVB, a1: C_REG, a2: C_NONE, a3: C_ADDR, type_: 50, size: 12, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVBU, a1: C_REG, a2: C_NONE, a3: C_ADDR, type_: 50, size: 8, param: 0, family: sys::MIPS, flag: 0 }, Optab { as: AMOVBU, a1: C_REG, a2: C_NONE, a3: C_ADDR, type_: 50, size: 12, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVW, a1: C_REG, a2: C_NONE, a3: C_TLS, type_: 53, size: 8, param: 0, family: 0, flag: NOTUSETMP }, Optab {
    as: AMOVWU,
    a1: C_REG,
    a2: C_NONE,
    a3: C_TLS,
    type_: 53,
    size: 8,
    param: 0,
    family: sys::MIPS64,
    flag: NOTUSETMP,
}, Optab {
    as: AMOVV,
    a1: C_REG,
    a2: C_NONE,
    a3: C_TLS,
    type_: 53,
    size: 8,
    param: 0,
    family: sys::MIPS64,
    flag: NOTUSETMP,
}, Optab { as: AMOVB, a1: C_REG, a2: C_NONE, a3: C_TLS, type_: 53, size: 8, param: 0, family: 0, flag: NOTUSETMP }, Optab { as: AMOVBU, a1: C_REG, a2: C_NONE, a3: C_TLS, type_: 53, size: 8, param: 0, family: 0, flag: NOTUSETMP }, Optab { as: AMOVW, a1: C_LEXT, a2: C_NONE, a3: C_REG, type_: 36, size: 12, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVWU, a1: C_LEXT, a2: C_NONE, a3: C_REG, type_: 36, size: 12, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVV, a1: C_LEXT, a2: C_NONE, a3: C_REG, type_: 36, size: 12, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVB, a1: C_LEXT, a2: C_NONE, a3: C_REG, type_: 36, size: 12, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVBU, a1: C_LEXT, a2: C_NONE, a3: C_REG, type_: 36, size: 12, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVW, a1: C_LAUTO, a2: C_NONE, a3: C_REG, type_: 36, size: 12, param: REGSP, family: 0, flag: 0 }, Optab {
    as: AMOVWU,
    a1: C_LAUTO,
    a2: C_NONE,
    a3: C_REG,
    type_: 36,
    size: 12,
    param: REGSP,
    family: sys::MIPS64,
    flag: 0,
}, Optab { as: AMOVV, a1: C_LAUTO, a2: C_NONE, a3: C_REG, type_: 36, size: 12, param: REGSP, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVB, a1: C_LAUTO, a2: C_NONE, a3: C_REG, type_: 36, size: 12, param: REGSP, family: 0, flag: 0 }, Optab { as: AMOVBU, a1: C_LAUTO, a2: C_NONE, a3: C_REG, type_: 36, size: 12, param: REGSP, family: 0, flag: 0 }, Optab { as: AMOVW, a1: C_LOREG, a2: C_NONE, a3: C_REG, type_: 36, size: 12, param: REGZERO, family: 0, flag: 0 }, Optab {
    as: AMOVWU,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_REG,
    type_: 36,
    size: 12,
    param: REGZERO,
    family: sys::MIPS64,
    flag: 0,
}, Optab {
    as: AMOVV,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_REG,
    type_: 36,
    size: 12,
    param: REGZERO,
    family: sys::MIPS64,
    flag: 0,
}, Optab { as: AMOVB, a1: C_LOREG, a2: C_NONE, a3: C_REG, type_: 36, size: 12, param: REGZERO, family: 0, flag: 0 }, Optab { as: AMOVBU, a1: C_LOREG, a2: C_NONE, a3: C_REG, type_: 36, size: 12, param: REGZERO, family: 0, flag: 0 }, Optab { as: AMOVW, a1: C_ADDR, a2: C_NONE, a3: C_REG, type_: 51, size: 8, param: 0, family: sys::MIPS, flag: 0 }, Optab { as: AMOVW, a1: C_ADDR, a2: C_NONE, a3: C_REG, type_: 51, size: 12, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVWU, a1: C_ADDR, a2: C_NONE, a3: C_REG, type_: 51, size: 12, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVV, a1: C_ADDR, a2: C_NONE, a3: C_REG, type_: 51, size: 12, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVB, a1: C_ADDR, a2: C_NONE, a3: C_REG, type_: 51, size: 8, param: 0, family: sys::MIPS, flag: 0 }, Optab { as: AMOVB, a1: C_ADDR, a2: C_NONE, a3: C_REG, type_: 51, size: 12, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVBU, a1: C_ADDR, a2: C_NONE, a3: C_REG, type_: 51, size: 8, param: 0, family: sys::MIPS, flag: 0 }, Optab { as: AMOVBU, a1: C_ADDR, a2: C_NONE, a3: C_REG, type_: 51, size: 12, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVW, a1: C_TLS, a2: C_NONE, a3: C_REG, type_: 54, size: 8, param: 0, family: 0, flag: NOTUSETMP }, Optab {
    as: AMOVWU,
    a1: C_TLS,
    a2: C_NONE,
    a3: C_REG,
    type_: 54,
    size: 8,
    param: 0,
    family: sys::MIPS64,
    flag: NOTUSETMP,
}, Optab {
    as: AMOVV,
    a1: C_TLS,
    a2: C_NONE,
    a3: C_REG,
    type_: 54,
    size: 8,
    param: 0,
    family: sys::MIPS64,
    flag: NOTUSETMP,
}, Optab { as: AMOVB, a1: C_TLS, a2: C_NONE, a3: C_REG, type_: 54, size: 8, param: 0, family: 0, flag: NOTUSETMP }, Optab { as: AMOVBU, a1: C_TLS, a2: C_NONE, a3: C_REG, type_: 54, size: 8, param: 0, family: 0, flag: NOTUSETMP }, Optab { as: AMOVW, a1: C_SECON, a2: C_NONE, a3: C_REG, type_: 3, size: 4, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVV, a1: C_SECON, a2: C_NONE, a3: C_REG, type_: 3, size: 4, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVW, a1: C_SACON, a2: C_NONE, a3: C_REG, type_: 3, size: 4, param: REGSP, family: 0, flag: 0 }, Optab { as: AMOVV, a1: C_SACON, a2: C_NONE, a3: C_REG, type_: 3, size: 4, param: REGSP, family: sys::MIPS64, flag: 0 }, Optab {
    as: AMOVW,
    a1: C_LECON,
    a2: C_NONE,
    a3: C_REG,
    type_: 52,
    size: 8,
    param: REGSB,
    family: sys::MIPS,
    flag: NOTUSETMP,
}, Optab {
    as: AMOVW,
    a1: C_LECON,
    a2: C_NONE,
    a3: C_REG,
    type_: 52,
    size: 12,
    param: REGSB,
    family: sys::MIPS64,
    flag: NOTUSETMP,
}, Optab {
    as: AMOVV,
    a1: C_LECON,
    a2: C_NONE,
    a3: C_REG,
    type_: 52,
    size: 12,
    param: REGSB,
    family: sys::MIPS64,
    flag: NOTUSETMP,
}, Optab { as: AMOVW, a1: C_LACON, a2: C_NONE, a3: C_REG, type_: 26, size: 12, param: REGSP, family: 0, flag: 0 }, Optab { as: AMOVV, a1: C_LACON, a2: C_NONE, a3: C_REG, type_: 26, size: 12, param: REGSP, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVW, a1: C_ADDCON, a2: C_NONE, a3: C_REG, type_: 3, size: 4, param: REGZERO, family: 0, flag: 0 }, Optab {
    as: AMOVV,
    a1: C_ADDCON,
    a2: C_NONE,
    a3: C_REG,
    type_: 3,
    size: 4,
    param: REGZERO,
    family: sys::MIPS64,
    flag: 0,
}, Optab { as: AMOVW, a1: C_ANDCON, a2: C_NONE, a3: C_REG, type_: 3, size: 4, param: REGZERO, family: 0, flag: 0 }, Optab {
    as: AMOVV,
    a1: C_ANDCON,
    a2: C_NONE,
    a3: C_REG,
    type_: 3,
    size: 4,
    param: REGZERO,
    family: sys::MIPS64,
    flag: 0,
}, Optab { as: AMOVW, a1: C_STCON, a2: C_NONE, a3: C_REG, type_: 55, size: 8, param: 0, family: 0, flag: NOTUSETMP }, Optab {
    as: AMOVV,
    a1: C_STCON,
    a2: C_NONE,
    a3: C_REG,
    type_: 55,
    size: 8,
    param: 0,
    family: sys::MIPS64,
    flag: NOTUSETMP,
}, Optab { as: AMOVW, a1: C_UCON, a2: C_NONE, a3: C_REG, type_: 24, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AMOVV, a1: C_UCON, a2: C_NONE, a3: C_REG, type_: 24, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVW, a1: C_LCON, a2: C_NONE, a3: C_REG, type_: 19, size: 8, param: 0, family: 0, flag: NOTUSETMP }, Optab {
    as: AMOVV,
    a1: C_LCON,
    a2: C_NONE,
    a3: C_REG,
    type_: 19,
    size: 8,
    param: 0,
    family: sys::MIPS64,
    flag: NOTUSETMP,
}, Optab { as: AMOVW, a1: C_HI, a2: C_NONE, a3: C_REG, type_: 20, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AMOVV, a1: C_HI, a2: C_NONE, a3: C_REG, type_: 20, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVW, a1: C_LO, a2: C_NONE, a3: C_REG, type_: 20, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AMOVV, a1: C_LO, a2: C_NONE, a3: C_REG, type_: 20, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVW, a1: C_REG, a2: C_NONE, a3: C_HI, type_: 21, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AMOVV, a1: C_REG, a2: C_NONE, a3: C_HI, type_: 21, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVW, a1: C_REG, a2: C_NONE, a3: C_LO, type_: 21, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AMOVV, a1: C_REG, a2: C_NONE, a3: C_LO, type_: 21, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AMUL, a1: C_REG, a2: C_REG, a3: C_NONE, type_: 22, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AMUL, a1: C_REG, a2: C_REG, a3: C_REG, type_: 22, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AMULV, a1: C_REG, a2: C_REG, a3: C_NONE, type_: 22, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AADD, a1: C_ADD0_CON, a2: C_REG, a3: C_REG, type_: 4, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AADD, a1: C_ADD0_CON, a2: C_NONE, a3: C_REG, type_: 4, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AADD, a1: C_ANDCON, a2: C_REG, a3: C_REG, type_: 10, size: 8, param: 0, family: 0, flag: 0 }, Optab { as: AADD, a1: C_ANDCON, a2: C_NONE, a3: C_REG, type_: 10, size: 8, param: 0, family: 0, flag: 0 }, Optab { as: AADDV, a1: C_ADD0_CON, a2: C_REG, a3: C_REG, type_: 4, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AADDV, a1: C_ADD0_CON, a2: C_NONE, a3: C_REG, type_: 4, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AADDV, a1: C_ANDCON, a2: C_REG, a3: C_REG, type_: 10, size: 8, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AADDV, a1: C_ANDCON, a2: C_NONE, a3: C_REG, type_: 10, size: 8, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AAND, a1: C_AND0_CON, a2: C_REG, a3: C_REG, type_: 4, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AAND, a1: C_AND0_CON, a2: C_NONE, a3: C_REG, type_: 4, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AAND, a1: C_ADDCON, a2: C_REG, a3: C_REG, type_: 10, size: 8, param: 0, family: 0, flag: 0 }, Optab { as: AAND, a1: C_ADDCON, a2: C_NONE, a3: C_REG, type_: 10, size: 8, param: 0, family: 0, flag: 0 }, Optab { as: AADD, a1: C_UCON, a2: C_REG, a3: C_REG, type_: 25, size: 8, param: 0, family: 0, flag: 0 }, Optab { as: AADD, a1: C_UCON, a2: C_NONE, a3: C_REG, type_: 25, size: 8, param: 0, family: 0, flag: 0 }, Optab { as: AADDV, a1: C_UCON, a2: C_REG, a3: C_REG, type_: 25, size: 8, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AADDV, a1: C_UCON, a2: C_NONE, a3: C_REG, type_: 25, size: 8, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AAND, a1: C_UCON, a2: C_REG, a3: C_REG, type_: 25, size: 8, param: 0, family: 0, flag: 0 }, Optab { as: AAND, a1: C_UCON, a2: C_NONE, a3: C_REG, type_: 25, size: 8, param: 0, family: 0, flag: 0 }, Optab { as: AADD, a1: C_LCON, a2: C_NONE, a3: C_REG, type_: 23, size: 12, param: 0, family: 0, flag: 0 }, Optab { as: AADDV, a1: C_LCON, a2: C_NONE, a3: C_REG, type_: 23, size: 12, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AAND, a1: C_LCON, a2: C_NONE, a3: C_REG, type_: 23, size: 12, param: 0, family: 0, flag: 0 }, Optab { as: AADD, a1: C_LCON, a2: C_REG, a3: C_REG, type_: 23, size: 12, param: 0, family: 0, flag: 0 }, Optab { as: AADDV, a1: C_LCON, a2: C_REG, a3: C_REG, type_: 23, size: 12, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AAND, a1: C_LCON, a2: C_REG, a3: C_REG, type_: 23, size: 12, param: 0, family: 0, flag: 0 }, Optab { as: ASLL, a1: C_SCON, a2: C_REG, a3: C_REG, type_: 16, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: ASLL, a1: C_SCON, a2: C_NONE, a3: C_REG, type_: 16, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: ASLLV, a1: C_SCON, a2: C_REG, a3: C_REG, type_: 16, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: ASLLV, a1: C_SCON, a2: C_NONE, a3: C_REG, type_: 16, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: ASYSCALL, a1: C_NONE, a2: C_NONE, a3: C_NONE, type_: 5, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: ABEQ, a1: C_REG, a2: C_REG, a3: C_SBRA, type_: 6, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: ABEQ, a1: C_REG, a2: C_NONE, a3: C_SBRA, type_: 6, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: ABLEZ, a1: C_REG, a2: C_NONE, a3: C_SBRA, type_: 6, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: ABFPT, a1: C_NONE, a2: C_NONE, a3: C_SBRA, type_: 6, size: 8, param: 0, family: 0, flag: NOTUSETMP }, Optab { as: AJMP, a1: C_NONE, a2: C_NONE, a3: C_LBRA, type_: 11, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AJAL, a1: C_NONE, a2: C_NONE, a3: C_LBRA, type_: 11, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AJMP, a1: C_NONE, a2: C_NONE, a3: C_ZOREG, type_: 18, size: 4, param: REGZERO, family: 0, flag: 0 }, Optab { as: AJAL, a1: C_NONE, a2: C_NONE, a3: C_ZOREG, type_: 18, size: 4, param: REGLINK, family: 0, flag: 0 }, Optab { as: AMOVW, a1: C_SEXT, a2: C_NONE, a3: C_FREG, type_: 27, size: 4, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVF, a1: C_SEXT, a2: C_NONE, a3: C_FREG, type_: 27, size: 4, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVD, a1: C_SEXT, a2: C_NONE, a3: C_FREG, type_: 27, size: 4, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVW, a1: C_SAUTO, a2: C_NONE, a3: C_FREG, type_: 27, size: 4, param: REGSP, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVF, a1: C_SAUTO, a2: C_NONE, a3: C_FREG, type_: 27, size: 4, param: REGSP, family: 0, flag: 0 }, Optab { as: AMOVD, a1: C_SAUTO, a2: C_NONE, a3: C_FREG, type_: 27, size: 4, param: REGSP, family: 0, flag: 0 }, Optab {
    as: AMOVW,
    a1: C_SOREG,
    a2: C_NONE,
    a3: C_FREG,
    type_: 27,
    size: 4,
    param: REGZERO,
    family: sys::MIPS64,
    flag: 0,
}, Optab { as: AMOVF, a1: C_SOREG, a2: C_NONE, a3: C_FREG, type_: 27, size: 4, param: REGZERO, family: 0, flag: 0 }, Optab { as: AMOVD, a1: C_SOREG, a2: C_NONE, a3: C_FREG, type_: 27, size: 4, param: REGZERO, family: 0, flag: 0 }, Optab { as: AMOVW, a1: C_LEXT, a2: C_NONE, a3: C_FREG, type_: 27, size: 12, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVF, a1: C_LEXT, a2: C_NONE, a3: C_FREG, type_: 27, size: 12, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVD, a1: C_LEXT, a2: C_NONE, a3: C_FREG, type_: 27, size: 12, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab {
    as: AMOVW,
    a1: C_LAUTO,
    a2: C_NONE,
    a3: C_FREG,
    type_: 27,
    size: 12,
    param: REGSP,
    family: sys::MIPS64,
    flag: 0,
}, Optab { as: AMOVF, a1: C_LAUTO, a2: C_NONE, a3: C_FREG, type_: 27, size: 12, param: REGSP, family: 0, flag: 0 }, Optab { as: AMOVD, a1: C_LAUTO, a2: C_NONE, a3: C_FREG, type_: 27, size: 12, param: REGSP, family: 0, flag: 0 }, Optab {
    as: AMOVW,
    a1: C_LOREG,
    a2: C_NONE,
    a3: C_FREG,
    type_: 27,
    size: 12,
    param: REGZERO,
    family: sys::MIPS64,
    flag: 0,
}, Optab { as: AMOVF, a1: C_LOREG, a2: C_NONE, a3: C_FREG, type_: 27, size: 12, param: REGZERO, family: 0, flag: 0 }, Optab { as: AMOVD, a1: C_LOREG, a2: C_NONE, a3: C_FREG, type_: 27, size: 12, param: REGZERO, family: 0, flag: 0 }, Optab { as: AMOVF, a1: C_ADDR, a2: C_NONE, a3: C_FREG, type_: 51, size: 8, param: 0, family: sys::MIPS, flag: 0 }, Optab { as: AMOVF, a1: C_ADDR, a2: C_NONE, a3: C_FREG, type_: 51, size: 12, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVD, a1: C_ADDR, a2: C_NONE, a3: C_FREG, type_: 51, size: 8, param: 0, family: sys::MIPS, flag: 0 }, Optab { as: AMOVD, a1: C_ADDR, a2: C_NONE, a3: C_FREG, type_: 51, size: 12, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVW, a1: C_FREG, a2: C_NONE, a3: C_SEXT, type_: 28, size: 4, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVF, a1: C_FREG, a2: C_NONE, a3: C_SEXT, type_: 28, size: 4, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVD, a1: C_FREG, a2: C_NONE, a3: C_SEXT, type_: 28, size: 4, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVW, a1: C_FREG, a2: C_NONE, a3: C_SAUTO, type_: 28, size: 4, param: REGSP, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVF, a1: C_FREG, a2: C_NONE, a3: C_SAUTO, type_: 28, size: 4, param: REGSP, family: 0, flag: 0 }, Optab { as: AMOVD, a1: C_FREG, a2: C_NONE, a3: C_SAUTO, type_: 28, size: 4, param: REGSP, family: 0, flag: 0 }, Optab {
    as: AMOVW,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_SOREG,
    type_: 28,
    size: 4,
    param: REGZERO,
    family: sys::MIPS64,
    flag: 0,
}, Optab { as: AMOVF, a1: C_FREG, a2: C_NONE, a3: C_SOREG, type_: 28, size: 4, param: REGZERO, family: 0, flag: 0 }, Optab { as: AMOVD, a1: C_FREG, a2: C_NONE, a3: C_SOREG, type_: 28, size: 4, param: REGZERO, family: 0, flag: 0 }, Optab { as: AMOVW, a1: C_FREG, a2: C_NONE, a3: C_LEXT, type_: 28, size: 12, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVF, a1: C_FREG, a2: C_NONE, a3: C_LEXT, type_: 28, size: 12, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVD, a1: C_FREG, a2: C_NONE, a3: C_LEXT, type_: 28, size: 12, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab {
    as: AMOVW,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_LAUTO,
    type_: 28,
    size: 12,
    param: REGSP,
    family: sys::MIPS64,
    flag: 0,
}, Optab { as: AMOVF, a1: C_FREG, a2: C_NONE, a3: C_LAUTO, type_: 28, size: 12, param: REGSP, family: 0, flag: 0 }, Optab { as: AMOVD, a1: C_FREG, a2: C_NONE, a3: C_LAUTO, type_: 28, size: 12, param: REGSP, family: 0, flag: 0 }, Optab {
    as: AMOVW,
    a1: C_FREG,
    a2: C_NONE,
    a3: C_LOREG,
    type_: 28,
    size: 12,
    param: REGZERO,
    family: sys::MIPS64,
    flag: 0,
}, Optab { as: AMOVF, a1: C_FREG, a2: C_NONE, a3: C_LOREG, type_: 28, size: 12, param: REGZERO, family: 0, flag: 0 }, Optab { as: AMOVD, a1: C_FREG, a2: C_NONE, a3: C_LOREG, type_: 28, size: 12, param: REGZERO, family: 0, flag: 0 }, Optab { as: AMOVF, a1: C_FREG, a2: C_NONE, a3: C_ADDR, type_: 50, size: 8, param: 0, family: sys::MIPS, flag: 0 }, Optab { as: AMOVF, a1: C_FREG, a2: C_NONE, a3: C_ADDR, type_: 50, size: 12, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVD, a1: C_FREG, a2: C_NONE, a3: C_ADDR, type_: 50, size: 8, param: 0, family: sys::MIPS, flag: 0 }, Optab { as: AMOVD, a1: C_FREG, a2: C_NONE, a3: C_ADDR, type_: 50, size: 12, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVW, a1: C_REG, a2: C_NONE, a3: C_FREG, type_: 30, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AMOVW, a1: C_FREG, a2: C_NONE, a3: C_REG, type_: 31, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AMOVV, a1: C_REG, a2: C_NONE, a3: C_FREG, type_: 47, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVV, a1: C_FREG, a2: C_NONE, a3: C_REG, type_: 48, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVW, a1: C_ADDCON, a2: C_NONE, a3: C_FREG, type_: 34, size: 8, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVW, a1: C_ANDCON, a2: C_NONE, a3: C_FREG, type_: 34, size: 8, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVW, a1: C_REG, a2: C_NONE, a3: C_MREG, type_: 37, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AMOVV, a1: C_REG, a2: C_NONE, a3: C_MREG, type_: 37, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVW, a1: C_MREG, a2: C_NONE, a3: C_REG, type_: 38, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AMOVV, a1: C_MREG, a2: C_NONE, a3: C_REG, type_: 38, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AWORD, a1: C_LCON, a2: C_NONE, a3: C_NONE, type_: 40, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AMOVW, a1: C_REG, a2: C_NONE, a3: C_FCREG, type_: 41, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AMOVV, a1: C_REG, a2: C_NONE, a3: C_FCREG, type_: 41, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AMOVW, a1: C_FCREG, a2: C_NONE, a3: C_REG, type_: 42, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AMOVV, a1: C_FCREG, a2: C_NONE, a3: C_REG, type_: 42, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: ATEQ, a1: C_SCON, a2: C_REG, a3: C_REG, type_: 15, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: ATEQ, a1: C_SCON, a2: C_NONE, a3: C_REG, type_: 15, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: ACMOVT, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 17, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: AVMOVB, a1: C_SCON, a2: C_NONE, a3: C_WREG, type_: 56, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AVMOVB, a1: C_ADDCON, a2: C_NONE, a3: C_WREG, type_: 56, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AVMOVB, a1: C_SOREG, a2: C_NONE, a3: C_WREG, type_: 57, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AVMOVB, a1: C_WREG, a2: C_NONE, a3: C_SOREG, type_: 58, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: AWSBH, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 59, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: ADSBH, a1: C_REG, a2: C_NONE, a3: C_REG, type_: 59, size: 4, param: 0, family: sys::MIPS64, flag: 0 }, Optab { as: ABREAK, a1: C_REG, a2: C_NONE, a3: C_SEXT, type_: 7, size: 4, param: REGSB, family: sys::MIPS64, flag: 0 }, Optab { as: ABREAK, a1: C_REG, a2: C_NONE, a3: C_SAUTO, type_: 7, size: 4, param: REGSP, family: sys::MIPS64, flag: 0 }, Optab {
    as: ABREAK,
    a1: C_REG,
    a2: C_NONE,
    a3: C_SOREG,
    type_: 7,
    size: 4,
    param: REGZERO,
    family: sys::MIPS64,
    flag: 0,
}, Optab { as: ABREAK, a1: C_NONE, a2: C_NONE, a3: C_NONE, type_: 5, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: obj::AUNDEF, a1: C_NONE, a2: C_NONE, a3: C_NONE, type_: 49, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: obj::APCDATA, a1: C_LCON, a2: C_NONE, a3: C_LCON, type_: 0, size: 0, param: 0, family: 0, flag: 0 }, Optab { as: obj::AFUNCDATA, a1: C_SCON, a2: C_NONE, a3: C_ADDR, type_: 0, size: 0, param: 0, family: 0, flag: 0 }, Optab { as: obj::ANOP, a1: C_NONE, a2: C_NONE, a3: C_NONE, type_: 0, size: 0, param: 0, family: 0, flag: 0 }, Optab { as: obj::ANOP, a1: C_LCON, a2: C_NONE, a3: C_NONE, type_: 0, size: 0, param: 0, family: 0, flag: 0 }, Optab { as: obj::ANOP, a1: C_REG, a2: C_NONE, a3: C_NONE, type_: 0, size: 0, param: 0, family: 0, flag: 0 }, Optab { as: obj::ANOP, a1: C_FREG, a2: C_NONE, a3: C_NONE, type_: 0, size: 0, param: 0, family: 0, flag: 0 }, Optab { as: obj::ADUFFZERO, a1: C_NONE, a2: C_NONE, a3: C_LBRA, type_: 11, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: obj::ADUFFCOPY, a1: C_NONE, a2: C_NONE, a3: C_LBRA, type_: 11, size: 4, param: 0, family: 0, flag: 0 }, Optab { as: obj::AXXX, a1: C_NONE, a2: C_NONE, a3: C_NONE, type_: 0, size: 4, param: 0, family: 0, flag: 0 }]

let mutable oprange: [[Optab]; 148] = ([[Optab]; 148])::zero()

let mutable xcmp: [[boolean; 36]; 36] = ([[boolean; 36]; 36])::zero()

function span0(mutable ctxt: &obj::Link, mutable cursym: &obj::LSym, newprog: obj::ProgAlloc) {
    if ctxt.retpoline {
        ctxt.diag("-spectre=ret not supported on mips")
        ctxt.retpoline = false
    }
    let mutable p = cursym.func().text
    if p == nil or p.link == nil {
        return
    }
    let mutable c = Ctxt0 {
        ctxt: ctxt,
        newprog: newprog,
        cursym: cursym,
        autosize: (p.to.offset + ctxt.arch.arch.fixed_frame_size) as int32,
    }
    if oprange[AOR & obj::A_MASK] == nil {
        c.ctxt.diag("mips ops not initialized, call mips.buildop first")
    }
    let mutable pc = 0 as int64
    p.pc = pc
    let mutable m: integer = 0
    let mutable o: &Optab = nil
    {
        p = p.link
        while p != nil {
            p.pc = pc
            o = c.oplook(p)
            m = o.size as integer
            if m == 0 {
                if p.as != obj::ANOP and p.as != obj::AFUNCDATA and p.as != obj::APCDATA {
                    c.ctxt.diag("zero-width instruction\n%v", p)
                }
                p = p.link
                continue
            }
            pc += m as int64
            p = p.link
        }
    }
    c.cursym.size = pc
    let mutable bflag = 1
    let mutable otxt: int64 = 0
    let mutable q: &obj::Prog = nil
    while bflag != 0 {
        bflag = 0
        pc = 0
        {
            p = c.cursym.func().text.link
            while p != nil {
                p.pc = pc
                o = c.oplook(p)
                if o.type_ == 6 and p.to.target() != nil {
                    otxt = p.to.target().pc - pc
                    if otxt < -(1 << 17) + 10 or otxt >= (1 << 17) - 10 {
                        q = c.newprog()
                        q.link = p.link
                        p.link = q
                        q.as = AJMP
                        q.pos = p.pos
                        q.to.type = obj::TYPE_BRANCH
                        q.to.set_target(p.to.target())
                        p.to.set_target(q)
                        q = c.newprog()
                        q.link = p.link
                        p.link = q
                        q.as = AJMP
                        q.pos = p.pos
                        q.to.type = obj::TYPE_BRANCH
                        q.to.set_target(q.link.link)
                        c.addnop(p.link)
                        c.addnop(p)
                        bflag = 1
                    }
                }
                m = o.size as integer
                if m == 0 {
                    if p.as != obj::ANOP and p.as != obj::AFUNCDATA and p.as != obj::APCDATA {
                        c.ctxt.diag("zero-width instruction\n%v", p)
                    }
                    p = p.link
                    continue
                }
                pc += m as int64
                p = p.link
            }
        }
        c.cursym.size = pc
    }
    if c.ctxt.arch.arch.family == sys::MIPS64 {
        pc += -pc & (MIPS64_FUNC_ALIGN - 1)
    }
    c.cursym.size = pc
    c.cursym.grow(c.cursym.size)
    let mutable bp = c.cursym.p
    let mutable i: int32 = 0
    let out: [uint32; 4] = ([uint32; 4])::zero()
    {
        let mutable p = c.cursym.func().text.link
        while p != nil {
            c.pc = p.pc
            o = c.oplook(p)
            if o.size as integer > 4 * out.length() {
                log::fatalf("out array in span0 is too small, need at least %d for %v", o.size / 4, p)
            }
            c.asmout(p, o, out[..])
            {
                i = 0
                while i < (o.size / 4) as int32 {
                    c.ctxt.arch.arch.byte_order.put_uint32(bp, out[i])
                    bp = bp[4..]
                    i += 1
                }
            }
            p = p.link
        }
    }
    obj::mark_unsafe_points(c.ctxt, c.cursym.func().text, c.newprog, c.is_unsafe_point, c.is_restartable)
}

// Ctxt0.is_unsafe_point returns whether p is an unsafe point.
function (c: &Ctxt0).is_unsafe_point(p: &obj::Prog) -> boolean {
    return p.from.reg == REGTMP or p.to.reg == REGTMP or p.reg == REGTMP
}

// Ctxt0.is_restartable returns whether p is a multi-instruction sequence that,
// if preempted, can be restarted.
function (mutable c: &Ctxt0).is_restartable(p: &obj::Prog) -> boolean {
    if c.is_unsafe_point(p) {
        return false
    }
    let o = c.oplook(p)
    return o.size > 4 and o.flag & NOTUSETMP == 0
}

function isint32(v: int64) -> boolean {
    return v as int32 as int64 == v
}

function isuint32(v: uint64) -> boolean {
    return v as uint32 as uint64 == v
}

function (mutable c: &Ctxt0).aclass(mutable a: &obj::Addr) -> integer {
    when a.type is {
        obj::TYPE_NONE => {
            return C_NONE
        }
        obj::TYPE_REG => {
            if REG_R0 <= a.reg and a.reg <= REG_R31 {
                return C_REG
            }
            if REG_F0 <= a.reg and a.reg <= REG_F31 {
                return C_FREG
            }
            if REG_M0 <= a.reg and a.reg <= REG_M31 {
                return C_MREG
            }
            if REG_FCR0 <= a.reg and a.reg <= REG_FCR31 {
                return C_FCREG
            }
            if REG_W0 <= a.reg and a.reg <= REG_W31 {
                return C_WREG
            }
            if a.reg == REG_LO {
                return C_LO
            }
            if a.reg == REG_HI {
                return C_HI
            }
            return C_GOK
        }
        obj::TYPE_MEM => {
            when a.name is {
                obj::NAME_EXTERN | obj::NAME_STATIC => {
                    if a.sym == nil {
                        break
                    }
                    c.instoffset = a.offset
                    if a.sym != nil {
                        if a.sym.type == objabi::STLSBSS {
                            return C_TLS
                        }
                        return C_ADDR
                    }
                    return C_LEXT
                }
                obj::NAME_AUTO => {
                    if a.reg == REGSP {
                        a.reg = obj::REG_NONE
                    }
                    c.instoffset = (c.autosize as int64) + a.offset
                    if c.instoffset >= -BIG and c.instoffset < BIG {
                        return C_SAUTO
                    }
                    return C_LAUTO
                }
                obj::NAME_PARAM => {
                    if a.reg == REGSP {
                        a.reg = obj::REG_NONE
                    }
                    c.instoffset = (c.autosize as int64) + a.offset + c.ctxt.arch.arch.fixed_frame_size
                    if c.instoffset >= -BIG and c.instoffset < BIG {
                        return C_SAUTO
                    }
                    return C_LAUTO
                }
                obj::NAME_NONE => {
                    c.instoffset = a.offset
                    if c.instoffset == 0 {
                        return C_ZOREG
                    }
                    if c.instoffset >= -BIG and c.instoffset < BIG {
                        return C_SOREG
                    }
                    return C_LOREG
                }
            }
            return C_GOK
        }
        obj::TYPE_TEXTSIZE => {
            return C_TEXTSIZE
        }
        obj::TYPE_CONST | obj::TYPE_ADDR => {
            when a.name is {
                obj::NAME_NONE => {
                    c.instoffset = a.offset
                    if a.reg != obj::REG_NONE {
                        if -BIG <= c.instoffset and c.instoffset <= BIG {
                            return C_SACON
                        }
                        if isint32(c.instoffset) {
                            return C_LACON
                        }
                        return C_DACON
                    }
                }
                obj::NAME_EXTERN | obj::NAME_STATIC => {
                    let s = a.sym
                    if s == nil {
                        return C_GOK
                    }
                    c.instoffset = a.offset
                    if s.type == objabi::STLSBSS {
                        return C_STCON
                    }
                    return C_LECON
                }
                obj::NAME_AUTO => {
                    if a.reg == REGSP {
                        a.reg = obj::REG_NONE
                    }
                    c.instoffset = (c.autosize as int64) + a.offset
                    if c.instoffset >= -BIG and c.instoffset < BIG {
                        return C_SACON
                    }
                    return C_LACON
                }
                obj::NAME_PARAM => {
                    if a.reg == REGSP {
                        a.reg = obj::REG_NONE
                    }
                    c.instoffset = (c.autosize as int64) + a.offset + c.ctxt.arch.arch.fixed_frame_size
                    if c.instoffset >= -BIG and c.instoffset < BIG {
                        return C_SACON
                    }
                    return C_LACON
                }
                _ => {
                    return C_GOK
                }
            }
            if c.instoffset >= 0 {
                if c.instoffset == 0 {
                    return C_ZCON
                }
                if c.instoffset <= 0x7fff {
                    return C_SCON
                }
                if c.instoffset <= 0xffff {
                    return C_ANDCON
                }
                if c.instoffset & 0xffff == 0 and isuint32(c.instoffset as uint64) {
                    return C_UCON
                }
                if isint32(c.instoffset) or isuint32(c.instoffset as uint64) {
                    return C_LCON
                }
                return C_LCON
            }
            if c.instoffset >= -0x8000 {
                return C_ADDCON
            }
            if c.instoffset & 0xffff == 0 and isint32(c.instoffset) {
                return C_UCON
            }
            if isint32(c.instoffset) {
                return C_LCON
            }
            return C_LCON
        }
        obj::TYPE_BRANCH => {
            return C_SBRA
        }
    }
    return C_GOK
}

function prasm(p: &obj::Prog) {
    fmt::printf("%v\n", p)
}

function (mutable c: &Ctxt0).oplook(mutable p: &obj::Prog) -> &Optab {
    if oprange[AOR & obj::A_MASK] == nil {
        c.ctxt.diag("mips ops not initialized, call mips.buildop first")
    }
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
    if p.reg != obj::REG_NONE {
        a2 = C_REG
    }
    let mutable ops = oprange[p.as & obj::A_MASK]
    let c1 = &xcmp[a1]
    let c3 = &xcmp[a3]
    for i in 0..<ops.length() {
        let op = &ops[i]
        if op.a2 as integer == a2 and c1[op.a1] and c3[op.a3] and (op.family == 0 or c.ctxt.arch.arch.family == op.family) {
            p.optab = (optab.capacity() - ops.capacity() + i + 1) as uint16
            return op
        }
    }
    c.ctxt.diag("illegal combination %v %v %v %v", p.as, d_rconv(a1), d_rconv(a2), d_rconv(a3))
    prasm(p)
    return &Optab { as: obj::AUNDEF, a1: C_NONE, a2: C_NONE, a3: C_NONE, type_: 49, size: 4, param: 0, family: 0, flag: 0 }
}

function cmp(a: integer, b: integer) -> boolean {
    if a == b {
        return true
    }
    when a is {
        C_LCON => {
            if b == C_ZCON or b == C_SCON or b == C_UCON or b == C_ADDCON or b == C_ANDCON {
                return true
            }
        }
        C_ADD0_CON => {
            if b == C_ADDCON {
                return true
            }
            {
                if b == C_ZCON or b == C_SCON {
                    return true
                }
            }
        }
        C_ADDCON => {
            if b == C_ZCON or b == C_SCON {
                return true
            }
        }
        C_AND0_CON => {
            if b == C_ANDCON {
                return true
            }
            {
                if b == C_ZCON or b == C_SCON {
                    return true
                }
            }
        }
        C_ANDCON => {
            if b == C_ZCON or b == C_SCON {
                return true
            }
        }
        C_UCON => {
            if b == C_ZCON {
                return true
            }
        }
        C_SCON => {
            if b == C_ZCON {
                return true
            }
        }
        C_LACON => {
            if b == C_SACON {
                return true
            }
        }
        C_LBRA => {
            if b == C_SBRA {
                return true
            }
        }
        C_LEXT => {
            if b == C_SEXT {
                return true
            }
        }
        C_LAUTO => {
            if b == C_SAUTO {
                return true
            }
        }
        C_REG => {
            if b == C_ZCON {
                return R0ISZERO != 0
            }
        }
        C_LOREG => {
            if b == C_ZOREG or b == C_SOREG {
                return true
            }
        }
        C_SOREG => {
            if b == C_ZOREG {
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
    return 0
}

function opset(a: obj::As, b0: obj::As) {
    oprange[a & obj::A_MASK] = oprange[b0]
}

function buildop(mutable ctxt: &obj::Link) {
    if oprange[AOR & obj::A_MASK] != nil {
        return
    }
    let mutable n: integer = 0
    {
        let mutable i = 0
        while i < C_NCLASS {
            {
                n = 0
                while n < C_NCLASS {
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
                AABSF => {
                    opset(AMOVFD, r0)
                    opset(AMOVDF, r0)
                    opset(AMOVWF, r0)
                    opset(AMOVFW, r0)
                    opset(AMOVWD, r0)
                    opset(AMOVDW, r0)
                    opset(ANEGF, r0)
                    opset(ANEGD, r0)
                    opset(AABSD, r0)
                    opset(ATRUNCDW, r0)
                    opset(ATRUNCFW, r0)
                    opset(ASQRTF, r0)
                    opset(ASQRTD, r0)
                }
                AMOVVF => {
                    opset(AMOVVD, r0)
                    opset(AMOVFV, r0)
                    opset(AMOVDV, r0)
                    opset(ATRUNCDV, r0)
                    opset(ATRUNCFV, r0)
                }
                AADD => {
                    opset(ASGT, r0)
                    opset(ASGTU, r0)
                    opset(AADDU, r0)
                }
                AADDV => {
                    opset(AADDVU, r0)
                }
                AADDF => {
                    opset(ADIVF, r0)
                    opset(ADIVD, r0)
                    opset(AMULF, r0)
                    opset(AMULD, r0)
                    opset(ASUBF, r0)
                    opset(ASUBD, r0)
                    opset(AADDD, r0)
                }
                AAND => {
                    opset(AOR, r0)
                    opset(AXOR, r0)
                }
                ABEQ => {
                    opset(ABNE, r0)
                }
                ABLEZ => {
                    opset(ABGEZ, r0)
                    opset(ABGEZAL, r0)
                    opset(ABLTZ, r0)
                    opset(ABLTZAL, r0)
                    opset(ABGTZ, r0)
                }
                AMOVB => {
                    opset(AMOVH, r0)
                }
                AMOVBU => {
                    opset(AMOVHU, r0)
                }
                AMUL => {
                    opset(AREM, r0)
                    opset(AREMU, r0)
                    opset(ADIVU, r0)
                    opset(AMULU, r0)
                    opset(ADIV, r0)
                    opset(AMADD, r0)
                    opset(AMSUB, r0)
                }
                AMULV => {
                    opset(ADIVV, r0)
                    opset(ADIVVU, r0)
                    opset(AMULVU, r0)
                    opset(AREMV, r0)
                    opset(AREMVU, r0)
                }
                ASLL => {
                    opset(ASRL, r0)
                    opset(ASRA, r0)
                    opset(AROTR, r0)
                }
                ASLLV => {
                    opset(ASRAV, r0)
                    opset(ASRLV, r0)
                    opset(AROTRV, r0)
                }
                ASUB => {
                    opset(ASUBU, r0)
                    opset(ANOR, r0)
                }
                ASUBV => {
                    opset(ASUBVU, r0)
                }
                ASYSCALL => {
                    opset(ASYNC, r0)
                    opset(ANOOP, r0)
                    opset(ATLBP, r0)
                    opset(ATLBR, r0)
                    opset(ATLBWI, r0)
                    opset(ATLBWR, r0)
                }
                ACMPEQF => {
                    opset(ACMPGTF, r0)
                    opset(ACMPGTD, r0)
                    opset(ACMPGEF, r0)
                    opset(ACMPGED, r0)
                    opset(ACMPEQD, r0)
                }
                ABFPT => {
                    opset(ABFPF, r0)
                }
                AMOVWL => {
                    opset(AMOVWR, r0)
                }
                AMOVVL => {
                    opset(AMOVVR, r0)
                }
                AVMOVB => {
                    opset(AVMOVH, r0)
                    opset(AVMOVW, r0)
                    opset(AVMOVD, r0)
                }
                AMOVW | AMOVD | AMOVF | AMOVV | ABREAK | ARFE | AJAL | AJMP | AMOVWU | ALL | ALLV | ASC | ASCV | ANEGW | ANEGV | AWORD | obj::ANOP | obj::ATEXT | obj::AUNDEF | obj::AFUNCDATA | obj::APCDATA | obj::ADUFFZERO | obj::ADUFFCOPY => {
                    break
                }
                ACMOVN => {
                    opset(ACMOVZ, r0)
                }
                ACMOVT => {
                    opset(ACMOVF, r0)
                }
                ACLO => {
                    opset(ACLZ, r0)
                }
                ATEQ => {
                    opset(ATNE, r0)
                }
                AWSBH => {
                    opset(ASEB, r0)
                    opset(ASEH, r0)
                }
                ADSBH => {
                    opset(ADSHD, r0)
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

export function op(x: uint32, y: uint32) -> uint32 {
    return (x << 3) | (y << 0)
}

export function sp(x: uint32, y: uint32) -> uint32 {
    return (x << 29) | (y << 26)
}

export function bcond(x: uint32, y: uint32) -> uint32 {
    return (x << 19) | (y << 16)
}

export function mmu(x: uint32, y: uint32) -> uint32 {
    return sp(2, 0) | (16 << 21) | (x << 3) | (y << 0)
}

export function fpf(x: uint32, y: uint32) -> uint32 {
    return sp(2, 1) | (16 << 21) | (x << 3) | (y << 0)
}

export function fpd(x: uint32, y: uint32) -> uint32 {
    return sp(2, 1) | (17 << 21) | (x << 3) | (y << 0)
}

export function fpw(x: uint32, y: uint32) -> uint32 {
    return sp(2, 1) | (20 << 21) | (x << 3) | (y << 0)
}

export function fpv(x: uint32, y: uint32) -> uint32 {
    return sp(2, 1) | (21 << 21) | (x << 3) | (y << 0)
}

export function op_rrr(op: uint32, r1: int16, r2: int16, r3: int16) -> uint32 {
    return op | (((r1 & 31) as uint32) << 16) | (((r2 & 31) as uint32) << 21) | (((r3 & 31) as uint32) << 11)
}

export function op_irr(op: uint32, i: uint32, r2: int16, r3: int16) -> uint32 {
    return op | (i & 0xFFFF) | (((r2 & 31) as uint32) << 21) | (((r3 & 31) as uint32) << 16)
}

export function op_srr(op: uint32, s: uint32, r2: int16, r3: int16) -> uint32 {
    return op | ((s & 31) << 6) | (((r2 & 31) as uint32) << 16) | (((r3 & 31) as uint32) << 11)
}

export function op_frrr(op: uint32, r1: int16, r2: int16, r3: int16) -> uint32 {
    return op | (((r1 & 31) as uint32) << 16) | (((r2 & 31) as uint32) << 11) | (((r3 & 31) as uint32) << 6)
}

export function op_jmp(op: uint32, i: uint32) -> uint32 {
    return op | (i & 0x3FFFFFF)
}

export function op_vi10(op: uint32, df: uint32, s10: int32, wd: uint32, minor: uint32) -> uint32 {
    return (0x1e << 26) | ((op & 7) << 23) | ((df & 3) << 21) | (((s10 & 0x3FF) as uint32) << 11) | ((wd & 31) << 6) | (minor & 0x3F)
}

export function op_vmi10(s10: int32, rs: uint32, wd: uint32, minor: uint32, df: uint32) -> uint32 {
    return (0x1e << 26) | (((s10 & 0x3FF) as uint32) << 16) | ((rs & 31) << 11) | ((wd & 31) << 6) | ((minor & 15) << 2) | (df & 3)
}

function (mutable c: &Ctxt0).asmout(mutable p: &obj::Prog, o: &Optab, mutable out: [uint32]) {
    let mutable o1 = 0 as uint32
    let mutable o2 = 0 as uint32
    let mutable o3 = 0 as uint32
    let o4 = 0 as uint32
    let mutable add = AADDU
    if c.ctxt.arch.arch.family == sys::MIPS64 {
        add = AADDVU
    }
    when o.type_ is {
        0 => {
            break
        }
        1 => {
            let mutable a = AOR
            if p.as == AMOVW and c.ctxt.arch.arch.family == sys::MIPS64 {
                a = ASLL
            }
            o1 = op_rrr(c.oprrr(a), p.from.reg, REGZERO, p.to.reg)
        }
        2 => {
            let mutable r = p.reg
            if p.as == ANEGW or p.as == ANEGV {
                r = REGZERO
            }
            if r == obj::REG_NONE {
                r = p.to.reg
            }
            o1 = op_rrr(c.oprrr(p.as), p.from.reg, r, p.to.reg)
        }
        3 => {
            let mutable a = add
            if o.a1 == C_ANDCON {
                a = AOR
            }
            let mutable r = p.from.reg
            if r == obj::REG_NONE {
                r = o.param
            }
            let v = c.regoff(&p.from)
            o1 = op_irr(c.opirr(a), v as uint32, r, p.to.reg)
        }
        4 => {
            let mutable r = p.reg
            if r == obj::REG_NONE {
                r = p.to.reg
            }
            let v = c.regoff(&p.from)
            o1 = op_irr(c.opirr(p.as), v as uint32, r, p.to.reg)
        }
        5 => {
            o1 = c.oprrr(p.as)
        }
        6 => {
            let mutable v = 0 as int32
            if p.to.target() == nil {
                v = ((-4) as int32) >> 2
            } else {
                v = ((p.to.target().pc - p.pc - 4) as int32) >> 2
            }
            if (v << 16) >> 16 != v {
                c.ctxt.diag("short branch too far\n%v", p)
            }
            o1 = op_irr(c.opirr(p.as), v as uint32, p.from.reg, p.reg)
            o2 = 0
        }
        7 => {
            let mutable r = p.to.reg
            if r == obj::REG_NONE {
                r = o.param
            }
            let v = c.regoff(&p.to)
            o1 = op_irr(c.opirr(p.as), v as uint32, r, p.from.reg)
        }
        8 => {
            let mutable r = p.from.reg
            if r == obj::REG_NONE {
                r = o.param
            }
            let v = c.regoff(&p.from)
            o1 = op_irr(c.opirr(-p.as), v as uint32, r, p.to.reg)
        }
        9 => {
            let mutable r = p.reg
            if r == obj::REG_NONE {
                r = p.to.reg
            }
            o1 = op_rrr(c.oprrr(p.as), r, p.from.reg, p.to.reg)
        }
        10 => {
            let v = c.regoff(&p.from)
            let mutable a = AOR
            if v < 0 {
                a = AADDU
            }
            o1 = op_irr(c.opirr(a), v as uint32, obj::REG_NONE, REGTMP)
            let mutable r = p.reg
            if r == obj::REG_NONE {
                r = p.to.reg
            }
            o2 = op_rrr(c.oprrr(p.as), REGTMP, r, p.to.reg)
        }
        11 => {
            let mutable v = 0 as int32
            if c.aclass(&p.to) == C_SBRA and p.to.sym == nil and p.as == AJMP {
                if p.to.target() == nil {
                    v = ((-4) as int32) >> 2
                } else {
                    v = ((p.to.target().pc - p.pc - 4) as int32) >> 2
                }
                if (v << 16) >> 16 == v {
                    o1 = op_irr(c.opirr(ABEQ), v as uint32, REGZERO, REGZERO)
                    break
                }
            }
            if p.to.target() == nil {
                v = (p.pc as int32) >> 2
            } else {
                v = (p.to.target().pc as int32) >> 2
            }
            o1 = op_jmp(c.opirr(p.as), v as uint32)
            if p.to.sym == nil {
                p.to.sym = c.cursym.func().text.from.sym
                p.to.offset = p.to.target().pc
            }
            let mutable typ = objabi::R_JMPMIPS
            if p.as == AJAL {
                typ = objabi::R_CALLMIPS
            }
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: typ, off: c.pc as int32, siz: 4, sym: p.to.sym, add: p.to.offset })
        }
        12 => {
            let mutable v = 16
            if p.as == AMOVB {
                v = 24
            }
            o1 = op_srr(c.opirr(ASLL), v as uint32, p.from.reg, p.to.reg)
            o2 = op_srr(c.opirr(ASRA), v as uint32, p.to.reg, p.to.reg)
        }
        13 => {
            if p.as == AMOVBU {
                o1 = op_irr(c.opirr(AAND), 0xff as uint32, p.from.reg, p.to.reg)
            } else {
                o1 = op_irr(c.opirr(AAND), 0xffff as uint32, p.from.reg, p.to.reg)
            }
        }
        14 => {
            o1 = op_srr(c.opirr(-ASLLV), 0, p.from.reg, p.to.reg)
            o2 = op_srr(c.opirr(-ASRLV), 0, p.to.reg, p.to.reg)
        }
        15 => {
            let mutable r = p.reg
            if r == obj::REG_NONE {
                r = REGZERO
            }
            let v = c.regoff(&p.from)
            o1 = op_irr(c.opirr(p.as), ((v as uint32) & 0x3FF) << 6, r, p.to.reg)
        }
        16 => {
            let mutable r = p.reg
            if r == obj::REG_NONE {
                r = p.to.reg
            }
            let v = c.regoff(&p.from)
            if v >= 32 and vshift(p.as) {
                o1 = op_srr(c.opirr(-p.as), (v - 32) as uint32, r, p.to.reg)
            } else {
                o1 = op_srr(c.opirr(p.as), v as uint32, r, p.to.reg)
            }
        }
        17 => {
            o1 = op_rrr(c.oprrr(p.as), REGZERO, p.from.reg, p.to.reg)
        }
        18 => {
            let mutable r = p.reg
            if r == obj::REG_NONE {
                r = o.param
            }
            o1 = op_rrr(c.oprrr(p.as), obj::REG_NONE, p.to.reg, r)
            if p.as == obj::ACALL {
                c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_CALLIND, off: c.pc as int32 })
            }
        }
        19 => {
            let v = c.regoff(&p.from)
            o1 = op_irr(c.opirr(ALUI), (v >> 16) as uint32, REGZERO, p.to.reg)
            o2 = op_irr(c.opirr(AOR), v as uint32, p.to.reg, p.to.reg)
        }
        20 => {
            let mutable a = op(2, 0)
            if p.from.reg == REG_LO {
                a = op(2, 2)
            }
            o1 = op_rrr(a, REGZERO, REGZERO, p.to.reg)
        }
        21 => {
            let mutable a = op(2, 1)
            if p.to.reg == REG_LO {
                a = op(2, 3)
            }
            o1 = op_rrr(a, REGZERO, p.from.reg, REGZERO)
        }
        22 => {
            if p.to.reg != obj::REG_NONE {
                let mutable r = p.reg
                if r == obj::REG_NONE {
                    r = p.to.reg
                }
                let a = sp(3, 4) | 2
                o1 = op_rrr(a, p.from.reg, r, p.to.reg)
            } else {
                o1 = op_rrr(c.oprrr(p.as), p.from.reg, p.reg, REGZERO)
            }
        }
        23 => {
            let v = c.regoff(&p.from)
            o1 = op_irr(c.opirr(ALUI), (v >> 16) as uint32, REGZERO, REGTMP)
            o2 = op_irr(c.opirr(AOR), v as uint32, REGTMP, REGTMP)
            let mutable r = p.reg
            if r == obj::REG_NONE {
                r = p.to.reg
            }
            o3 = op_rrr(c.oprrr(p.as), REGTMP, r, p.to.reg)
        }
        24 => {
            let v = c.regoff(&p.from)
            o1 = op_irr(c.opirr(ALUI), (v >> 16) as uint32, REGZERO, p.to.reg)
        }
        25 => {
            let v = c.regoff(&p.from)
            o1 = op_irr(c.opirr(ALUI), (v >> 16) as uint32, REGZERO, REGTMP)
            let mutable r = p.reg
            if r == obj::REG_NONE {
                r = p.to.reg
            }
            o2 = op_rrr(c.oprrr(p.as), REGTMP, r, p.to.reg)
        }
        26 => {
            let v = c.regoff(&p.from)
            o1 = op_irr(c.opirr(ALUI), (v >> 16) as uint32, REGZERO, REGTMP)
            o2 = op_irr(c.opirr(AOR), v as uint32, REGTMP, REGTMP)
            let mutable r = p.from.reg
            if r == obj::REG_NONE {
                r = o.param
            }
            o3 = op_rrr(c.oprrr(add), REGTMP, r, p.to.reg)
        }
        27 => {
            let mutable a = -AMOVF
            if p.as == AMOVD {
                a = -AMOVD
            }
            let mutable r = p.from.reg
            if r == obj::REG_NONE {
                r = o.param
            }
            let v = c.regoff(&p.from)
            when o.size is {
                12 => {
                    o1 = op_irr(c.opirr(ALUI), ((v + (1 << 15)) >> 16) as uint32, REGZERO, REGTMP)
                    o2 = op_rrr(c.oprrr(add), r, REGTMP, REGTMP)
                    o3 = op_irr(c.opirr(a), v as uint32, REGTMP, p.to.reg)
                }
                4 => {
                    o1 = op_irr(c.opirr(a), v as uint32, r, p.to.reg)
                }
            }
        }
        28 => {
            let mutable a = AMOVF
            if p.as == AMOVD {
                a = AMOVD
            }
            let mutable r = p.to.reg
            if r == obj::REG_NONE {
                r = o.param
            }
            let v = c.regoff(&p.to)
            when o.size is {
                12 => {
                    o1 = op_irr(c.opirr(ALUI), ((v + (1 << 15)) >> 16) as uint32, REGZERO, REGTMP)
                    o2 = op_rrr(c.oprrr(add), r, REGTMP, REGTMP)
                    o3 = op_irr(c.opirr(a), v as uint32, REGTMP, p.from.reg)
                }
                4 => {
                    o1 = op_irr(c.opirr(a), v as uint32, r, p.from.reg)
                }
            }
        }
        30 => {
            let a = sp(2, 1) | (4 << 21)
            o1 = op_rrr(a, p.from.reg, obj::REG_NONE, p.to.reg)
        }
        31 => {
            let a = sp(2, 1) | (0 << 21)
            o1 = op_rrr(a, p.to.reg, obj::REG_NONE, p.from.reg)
        }
        32 => {
            let mutable r = p.reg
            if r == obj::REG_NONE {
                r = p.to.reg
            }
            o1 = op_frrr(c.oprrr(p.as), p.from.reg, r, p.to.reg)
        }
        33 => {
            o1 = op_frrr(c.oprrr(p.as), obj::REG_NONE, p.from.reg, p.to.reg)
        }
        34 => {
            let mutable a = AADDU
            if o.a1 == C_ANDCON {
                a = AOR
            }
            let v = c.regoff(&p.from)
            o1 = op_irr(c.opirr(a), v as uint32, obj::REG_NONE, REGTMP)
            o2 = op_rrr(sp(2, 1) | (4 << 21), REGTMP, obj::REG_NONE, p.to.reg)
        }
        35 => {
            let mutable r = p.to.reg
            if r == obj::REG_NONE {
                r = o.param
            }
            if p.from.reg == REGTMP {
                c.ctxt.diag("cannot store REGTMP to large offset (REGTMP needed for address materialization): %v", p)
            }
            let v = c.regoff(&p.to)
            o1 = op_irr(c.opirr(ALUI), ((v + (1 << 15)) >> 16) as uint32, REGZERO, REGTMP)
            o2 = op_rrr(c.oprrr(add), r, REGTMP, REGTMP)
            o3 = op_irr(c.opirr(p.as), v as uint32, REGTMP, p.from.reg)
        }
        36 => {
            let mutable r = p.from.reg
            if r == obj::REG_NONE {
                r = o.param
            }
            let v = c.regoff(&p.from)
            o1 = op_irr(c.opirr(ALUI), ((v + (1 << 15)) >> 16) as uint32, REGZERO, REGTMP)
            o2 = op_rrr(c.oprrr(add), r, REGTMP, REGTMP)
            o3 = op_irr(c.opirr(-p.as), v as uint32, REGTMP, p.to.reg)
        }
        37 => {
            let mutable a = sp(2, 0) | (4 << 21)
            if p.as == AMOVV {
                a = sp(2, 0) | (5 << 21)
            }
            o1 = op_rrr(a, p.from.reg, obj::REG_NONE, p.to.reg)
        }
        38 => {
            let mutable a = sp(2, 0) | (0 << 21)
            if p.as == AMOVV {
                a = sp(2, 0) | (1 << 21)
            }
            o1 = op_rrr(a, p.to.reg, obj::REG_NONE, p.from.reg)
        }
        40 => {
            o1 = c.regoff(&p.from) as uint32
        }
        41 => {
            o1 = op_rrr(sp(2, 1) | (6 << 21), p.from.reg, obj::REG_NONE, p.to.reg)
        }
        42 => {
            o1 = op_rrr(sp(2, 1) | (2 << 21), p.to.reg, obj::REG_NONE, p.from.reg)
        }
        47 => {
            let a = sp(2, 1) | (5 << 21)
            o1 = op_rrr(a, p.from.reg, obj::REG_NONE, p.to.reg)
        }
        48 => {
            let a = sp(2, 1) | (1 << 21)
            o1 = op_rrr(a, p.to.reg, obj::REG_NONE, p.from.reg)
        }
        49 => {
            o1 = 52
        }
        50 => {
            o1 = op_irr(c.opirr(ALUI), 0, REGZERO, REGTMP)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_ADDRMIPSU, off: c.pc as int32, siz: 4, sym: p.to.sym, add: p.to.offset })
            o2 = op_irr(c.opirr(p.as), 0, REGTMP, p.from.reg)
            let mutable off = (c.pc + 4) as int32
            if o.size == 12 {
                o3 = o2
                o2 = op_rrr(c.oprrr(AADDVU), REGSB, REGTMP, REGTMP)
                off += 4
            }
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_ADDRMIPS, off: off, siz: 4, sym: p.to.sym, add: p.to.offset })
        }
        51 => {
            o1 = op_irr(c.opirr(ALUI), 0, REGZERO, REGTMP)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_ADDRMIPSU, off: c.pc as int32, siz: 4, sym: p.from.sym, add: p.from.offset })
            o2 = op_irr(c.opirr(-p.as), 0, REGTMP, p.to.reg)
            let mutable off = (c.pc + 4) as int32
            if o.size == 12 {
                o3 = o2
                o2 = op_rrr(c.oprrr(AADDVU), REGSB, REGTMP, REGTMP)
                off += 4
            }
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_ADDRMIPS, off: off, siz: 4, sym: p.from.sym, add: p.from.offset })
        }
        52 => {
            o1 = op_irr(c.opirr(ALUI), 0, REGZERO, p.to.reg)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_ADDRMIPSU, off: c.pc as int32, siz: 4, sym: p.from.sym, add: p.from.offset })
            o2 = op_irr(c.opirr(add), 0, p.to.reg, p.to.reg)
            let mutable off = (c.pc + 4) as int32
            if o.size == 12 {
                o3 = o2
                o2 = op_rrr(c.oprrr(AADDVU), REGSB, p.to.reg, p.to.reg)
                off += 4
            }
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_ADDRMIPS, off: off, siz: 4, sym: p.from.sym, add: p.from.offset })
        }
        53 => {
            o1 = ((0o37 << 26) + 0o73) | (29 << 11) | (3 << 16)
            o2 = op_irr(c.opirr(p.as), 0, REG_R3, p.from.reg)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_ADDRMIPSTLS, off: (c.pc + 4) as int32, siz: 4, sym: p.to.sym, add: p.to.offset })
        }
        54 => {
            o1 = ((0o37 << 26) + 0o73) | (29 << 11) | (3 << 16)
            o2 = op_irr(c.opirr(-p.as), 0, REG_R3, p.to.reg)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_ADDRMIPSTLS, off: (c.pc + 4) as int32, siz: 4, sym: p.from.sym, add: p.from.offset })
        }
        55 => {
            o1 = ((0o37 << 26) + 0o73) | (29 << 11) | (3 << 16)
            o2 = op_irr(c.opirr(add), 0, REG_R3, p.to.reg)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_ADDRMIPSTLS, off: (c.pc + 4) as int32, siz: 4, sym: p.from.sym, add: p.from.offset })
        }
        56 => {
            let v = c.regoff(&p.from)
            o1 = op_vi10(110, c.twobitdf(p.as), v, p.to.reg as uint32, 7)
        }
        57 => {
            let v = c.lsoffset(p.as, c.regoff(&p.from))
            o1 = op_vmi10(v, p.from.reg as uint32, p.to.reg as uint32, 8, c.twobitdf(p.as))
        }
        58 => {
            let v = c.lsoffset(p.as, c.regoff(&p.to))
            o1 = op_vmi10(v, p.to.reg as uint32, p.from.reg as uint32, 9, c.twobitdf(p.as))
        }
        59 => {
            o1 = op_rrr(c.oprrr(p.as), p.from.reg, REGZERO, p.to.reg)
        }
        _ => {
            c.ctxt.diag("unknown type %d", o.type_)
            prasm(p)
        }
    }
    out[0] = o1
    out[1] = o2
    out[2] = o3
    out[3] = o4
}

function (mutable c: &Ctxt0).vregoff(a: &obj::Addr) -> int64 {
    c.instoffset = 0
    c.aclass(a)
    return c.instoffset
}

function (mutable c: &Ctxt0).regoff(a: &obj::Addr) -> int32 {
    return c.vregoff(a) as int32
}

function (mutable c: &Ctxt0).oprrr(a: obj::As) -> uint32 {
    when a is {
        AADD => {
            return op(4, 0)
        }
        AADDU => {
            return op(4, 1)
        }
        ASGT => {
            return op(5, 2)
        }
        ASGTU => {
            return op(5, 3)
        }
        AAND => {
            return op(4, 4)
        }
        AOR => {
            return op(4, 5)
        }
        AXOR => {
            return op(4, 6)
        }
        ASUB => {
            return op(4, 2)
        }
        ASUBU | ANEGW => {
            return op(4, 3)
        }
        ANOR => {
            return op(4, 7)
        }
        ASLL => {
            return op(0, 4)
        }
        ASRL => {
            return op(0, 6)
        }
        ASRA => {
            return op(0, 7)
        }
        AROTR => {
            return op(8, 6)
        }
        ASLLV => {
            return op(2, 4)
        }
        ASRLV => {
            return op(2, 6)
        }
        ASRAV => {
            return op(2, 7)
        }
        AROTRV => {
            return op(10, 6)
        }
        AADDV => {
            return op(5, 4)
        }
        AADDVU => {
            return op(5, 5)
        }
        ASUBV => {
            return op(5, 6)
        }
        ASUBVU | ANEGV => {
            return op(5, 7)
        }
        AREM | ADIV => {
            return op(3, 2)
        }
        AREMU | ADIVU => {
            return op(3, 3)
        }
        AMUL => {
            return op(3, 0)
        }
        AMULU => {
            return op(3, 1)
        }
        AREMV | ADIVV => {
            return op(3, 6)
        }
        AREMVU | ADIVVU => {
            return op(3, 7)
        }
        AMULV => {
            return op(3, 4)
        }
        AMULVU => {
            return op(3, 5)
        }
        AJMP => {
            return op(1, 0)
        }
        AJAL => {
            return op(1, 1)
        }
        ABREAK => {
            return op(1, 5)
        }
        ASYSCALL => {
            return op(1, 4)
        }
        ATLBP => {
            return mmu(1, 0)
        }
        ATLBR => {
            return mmu(0, 1)
        }
        ATLBWI => {
            return mmu(0, 2)
        }
        ATLBWR => {
            return mmu(0, 6)
        }
        ARFE => {
            return mmu(2, 0)
        }
        ADIVF => {
            return fpf(0, 3)
        }
        ADIVD => {
            return fpd(0, 3)
        }
        AMULF => {
            return fpf(0, 2)
        }
        AMULD => {
            return fpd(0, 2)
        }
        ASUBF => {
            return fpf(0, 1)
        }
        ASUBD => {
            return fpd(0, 1)
        }
        AADDF => {
            return fpf(0, 0)
        }
        AADDD => {
            return fpd(0, 0)
        }
        ATRUNCFV => {
            return fpf(1, 1)
        }
        ATRUNCDV => {
            return fpd(1, 1)
        }
        ATRUNCFW => {
            return fpf(1, 5)
        }
        ATRUNCDW => {
            return fpd(1, 5)
        }
        AMOVFV => {
            return fpf(4, 5)
        }
        AMOVDV => {
            return fpd(4, 5)
        }
        AMOVVF => {
            return fpv(4, 0)
        }
        AMOVVD => {
            return fpv(4, 1)
        }
        AMOVFW => {
            return fpf(4, 4)
        }
        AMOVDW => {
            return fpd(4, 4)
        }
        AMOVWF => {
            return fpw(4, 0)
        }
        AMOVDF => {
            return fpd(4, 0)
        }
        AMOVWD => {
            return fpw(4, 1)
        }
        AMOVFD => {
            return fpf(4, 1)
        }
        AABSF => {
            return fpf(0, 5)
        }
        AABSD => {
            return fpd(0, 5)
        }
        AMOVF => {
            return fpf(0, 6)
        }
        AMOVD => {
            return fpd(0, 6)
        }
        ANEGF => {
            return fpf(0, 7)
        }
        ANEGD => {
            return fpd(0, 7)
        }
        ACMPEQF => {
            return fpf(6, 2)
        }
        ACMPEQD => {
            return fpd(6, 2)
        }
        ACMPGTF => {
            return fpf(7, 4)
        }
        ACMPGTD => {
            return fpd(7, 4)
        }
        ACMPGEF => {
            return fpf(7, 6)
        }
        ACMPGED => {
            return fpd(7, 6)
        }
        ASQRTF => {
            return fpf(0, 4)
        }
        ASQRTD => {
            return fpd(0, 4)
        }
        ASYNC => {
            return op(1, 7)
        }
        ANOOP => {
            return 0
        }
        ACMOVN => {
            return op(1, 3)
        }
        ACMOVZ => {
            return op(1, 2)
        }
        ACMOVT => {
            return op(0, 1) | (1 << 16)
        }
        ACMOVF => {
            return op(0, 1) | (0 << 16)
        }
        ACLO => {
            return sp(3, 4) | op(4, 1)
        }
        ACLZ => {
            return sp(3, 4) | op(4, 0)
        }
        AMADD => {
            return sp(3, 4) | op(0, 0)
        }
        AMSUB => {
            return sp(3, 4) | op(0, 4)
        }
        AWSBH => {
            return sp(3, 7) | op(20, 0)
        }
        ADSBH => {
            return sp(3, 7) | op(20, 4)
        }
        ADSHD => {
            return sp(3, 7) | op(44, 4)
        }
        ASEB => {
            return sp(3, 7) | op(132, 0)
        }
        ASEH => {
            return sp(3, 7) | op(196, 0)
        }
    }
    if a < 0 {
        c.ctxt.diag("bad rrr opcode -%v", -a)
    } else {
        c.ctxt.diag("bad rrr opcode %v", a)
    }
    return 0
}

function (mutable c: &Ctxt0).opirr(a: obj::As) -> uint32 {
    when a is {
        AADD => {
            return sp(1, 0)
        }
        AADDU => {
            return sp(1, 1)
        }
        ASGT => {
            return sp(1, 2)
        }
        ASGTU => {
            return sp(1, 3)
        }
        AAND => {
            return sp(1, 4)
        }
        AOR => {
            return sp(1, 5)
        }
        AXOR => {
            return sp(1, 6)
        }
        ALUI => {
            return sp(1, 7)
        }
        ASLL => {
            return op(0, 0)
        }
        ASRL => {
            return op(0, 2)
        }
        ASRA => {
            return op(0, 3)
        }
        AROTR => {
            return op(0, 2) | (1 << 21)
        }
        AADDV => {
            return sp(3, 0)
        }
        AADDVU => {
            return sp(3, 1)
        }
        AJMP => {
            return sp(0, 2)
        }
        AJAL | obj::ADUFFZERO | obj::ADUFFCOPY => {
            return sp(0, 3)
        }
        ABEQ => {
            return sp(0, 4)
        }
        -ABEQ => {
            return sp(2, 4)
        }
        ABNE => {
            return sp(0, 5)
        }
        -ABNE => {
            return sp(2, 5)
        }
        ABGEZ => {
            return sp(0, 1) | bcond(0, 1)
        }
        -ABGEZ => {
            return sp(0, 1) | bcond(0, 3)
        }
        ABGEZAL => {
            return sp(0, 1) | bcond(2, 1)
        }
        -ABGEZAL => {
            return sp(0, 1) | bcond(2, 3)
        }
        ABGTZ => {
            return sp(0, 7)
        }
        -ABGTZ => {
            return sp(2, 7)
        }
        ABLEZ => {
            return sp(0, 6)
        }
        -ABLEZ => {
            return sp(2, 6)
        }
        ABLTZ => {
            return sp(0, 1) | bcond(0, 0)
        }
        -ABLTZ => {
            return sp(0, 1) | bcond(0, 2)
        }
        ABLTZAL => {
            return sp(0, 1) | bcond(2, 0)
        }
        -ABLTZAL => {
            return sp(0, 1) | bcond(2, 2)
        }
        ABFPT => {
            return sp(2, 1) | (257 << 16)
        }
        -ABFPT => {
            return sp(2, 1) | (259 << 16)
        }
        ABFPF => {
            return sp(2, 1) | (256 << 16)
        }
        -ABFPF => {
            return sp(2, 1) | (258 << 16)
        }
        AMOVB | AMOVBU => {
            return sp(5, 0)
        }
        AMOVH | AMOVHU => {
            return sp(5, 1)
        }
        AMOVW | AMOVWU => {
            return sp(5, 3)
        }
        AMOVV => {
            return sp(7, 7)
        }
        AMOVF => {
            return sp(7, 1)
        }
        AMOVD => {
            return sp(7, 5)
        }
        AMOVWL => {
            return sp(5, 2)
        }
        AMOVWR => {
            return sp(5, 6)
        }
        AMOVVL => {
            return sp(5, 4)
        }
        AMOVVR => {
            return sp(5, 5)
        }
        ABREAK => {
            return sp(5, 7)
        }
        -AMOVWL => {
            return sp(4, 2)
        }
        -AMOVWR => {
            return sp(4, 6)
        }
        -AMOVVL => {
            return sp(3, 2)
        }
        -AMOVVR => {
            return sp(3, 3)
        }
        -AMOVB => {
            return sp(4, 0)
        }
        -AMOVBU => {
            return sp(4, 4)
        }
        -AMOVH => {
            return sp(4, 1)
        }
        -AMOVHU => {
            return sp(4, 5)
        }
        -AMOVW => {
            return sp(4, 3)
        }
        -AMOVWU => {
            return sp(4, 7)
        }
        -AMOVV => {
            return sp(6, 7)
        }
        -AMOVF => {
            return sp(6, 1)
        }
        -AMOVD => {
            return sp(6, 5)
        }
        ASLLV => {
            return op(7, 0)
        }
        ASRLV => {
            return op(7, 2)
        }
        ASRAV => {
            return op(7, 3)
        }
        AROTRV => {
            return op(7, 2) | (1 << 21)
        }
        -ASLLV => {
            return op(7, 4)
        }
        -ASRLV => {
            return op(7, 6)
        }
        -ASRAV => {
            return op(7, 7)
        }
        -AROTRV => {
            return op(7, 6) | (1 << 21)
        }
        ATEQ => {
            return op(6, 4)
        }
        ATNE => {
            return op(6, 6)
        }
        -ALL => {
            return sp(6, 0)
        }
        -ALLV => {
            return sp(6, 4)
        }
        ASC => {
            return sp(7, 0)
        }
        ASCV => {
            return sp(7, 4)
        }
    }
    if a < 0 {
        c.ctxt.diag("bad irr opcode -%v", -a)
    } else {
        c.ctxt.diag("bad irr opcode %v", a)
    }
    return 0
}

function vshift(a: obj::As) -> boolean {
    when a is {
        ASLLV | ASRLV | ASRAV | AROTRV => {
            return true
        }
    }
    return false
}

// MSA Two-bit Data Format Field Encoding
function (mutable c: &Ctxt0).twobitdf(a: obj::As) -> uint32 {
    when a is {
        AVMOVB => {
            return 0
        }
        AVMOVH => {
            return 1
        }
        AVMOVW => {
            return 2
        }
        AVMOVD => {
            return 3
        }
        _ => {
            c.ctxt.diag("unsupported data format %v", a)
        }
    }
    return 0
}

// MSA Load/Store offset have to be multiple of size of data format
function (mutable c: &Ctxt0).lsoffset(a: obj::As, o: int32) -> int32 {
    let mutable mod: int32 = 0
    when a is {
        AVMOVB => {
            mod = 1
        }
        AVMOVH => {
            mod = 2
        }
        AVMOVW => {
            mod = 4
        }
        AVMOVD => {
            mod = 8
        }
        _ => {
            c.ctxt.diag("unsupported instruction:%v", a)
        }
    }
    if o % mod != 0 {
        c.ctxt.diag("invalid offset for %v: %d is not a multiple of %d", a, o, mod)
    }
    return o / mod
}
