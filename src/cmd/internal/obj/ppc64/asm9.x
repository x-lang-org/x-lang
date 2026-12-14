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

// Translated from go1.27.5 src/cmd/internal/obj/ppc64/asm9.go
module ppc64

import cmd.internal.obj
import cmd.internal.objabi
import encoding.binary
import fmt
import internal.buildcfg
import log
import math
import math.bits
import sort

// Ctxt9 holds state while assembling a single function.
// Each function gets a fresh ctxt9.
// This allows for multiple functions to be safely concurrently assembled.
struct Ctxt9 {
    ctxt: &obj::Link,
    newprog: obj::ProgAlloc,
    cursym: &obj::LSym,
    autosize: int32,
    instoffset: int64,
    pc: int64,
}

const R0ISZERO = 1

// R bit option in prefixed load/store/add D-form operations
export const PFX_R_ABS = 0

export const PFX_R_PCREL = 1

// The preferred hardware nop instruction.
export const NOP = 0x60000000

export struct Optab {
    as: obj::As,
    a1: uint8,
    a2: uint8,
    a3: uint8,
    a4: uint8,
    a5: uint8,
    a6: uint8,
    type_: int8,
    size: int8,
    ispfx: boolean,
    asmout: (&Ctxt9, &obj::Prog, &Optab, &[uint32; 5]) -> unit,
}

// optab contains an array to be sliced of accepted operand combinations for an
// instruction. Unused arguments and fields are not explicitly enumerated, and
// should not be listed for clarity. Unused arguments and values should always
// assume the default value for the given type.
// optab does not list every valid ppc64 opcode, it enumerates representative
// operand combinations for a class of instruction.  The variable oprange indexes
// all valid ppc64 opcodes.
// oprange is initialized to point a slice within optab which contains the valid
// operand combinations for a given instruction.  This is initialized from buildop.
// Likewise, each slice of optab is dynamically sorted using the ocmp Sort interface
// to arrange entries to minimize text size of each opcode.
// optab is the sorted result of combining optabBase, optabGen, and prefixableOptab.
let mutable optab: [Optab] = nil

let optab_base: [Optab] = [
    Optab { as: obj::ATEXT, a1: C_LOREG, a6: C_TEXTSIZE, type_: 0, size: 0 },
    Optab { as: obj::ATEXT, a1: C_LOREG, a3: C_32_CON, a6: C_TEXTSIZE, type_: 0, size: 0 },
    Optab { as: obj::ATEXT, a1: C_ADDR, a6: C_TEXTSIZE, type_: 0, size: 0 },
    Optab { as: obj::ATEXT, a1: C_ADDR, a3: C_32_CON, a6: C_TEXTSIZE, type_: 0, size: 0 },
    Optab { as: AADD, a1: C_REG, a2: C_REG, a6: C_REG, type_: 2, size: 4 },
    Optab { as: AADD, a1: C_REG, a6: C_REG, type_: 2, size: 4 },
    Optab { as: AADD, a1: C_S16_CON, a2: C_REG, a6: C_REG, type_: 4, size: 4 },
    Optab { as: AADD, a1: C_S16_CON, a6: C_REG, type_: 4, size: 4 },
    Optab { as: AADD, a1: C_U16_CON, a2: C_REG, a6: C_REG, type_: 22, size: 8 },
    Optab { as: AADD, a1: C_U16_CON, a6: C_REG, type_: 22, size: 8 },
    Optab { as: AADDIS, a1: C_S16_CON, a2: C_REG, a6: C_REG, type_: 20, size: 4 },
    Optab { as: AADDIS, a1: C_S16_CON, a6: C_REG, type_: 20, size: 4 },
    Optab { as: AADDC, a1: C_REG, a2: C_REG, a6: C_REG, type_: 2, size: 4 },
    Optab { as: AADDC, a1: C_REG, a6: C_REG, type_: 2, size: 4 },
    Optab { as: AADDC, a1: C_S16_CON, a2: C_REG, a6: C_REG, type_: 4, size: 4 },
    Optab { as: AADDC, a1: C_S16_CON, a6: C_REG, type_: 4, size: 4 },
    Optab { as: AADDC, a1: C_32_CON, a2: C_REG, a6: C_REG, type_: 22, size: 12 },
    Optab { as: AADDC, a1: C_32_CON, a6: C_REG, type_: 22, size: 12 },
    Optab { as: AAND, a1: C_REG, a2: C_REG, a6: C_REG, type_: 6, size: 4 },
    Optab { as: AAND, a1: C_REG, a6: C_REG, type_: 6, size: 4 },
    Optab { as: AANDCC, a1: C_REG, a2: C_REG, a6: C_REG, type_: 6, size: 4 },
    Optab { as: AANDCC, a1: C_REG, a6: C_REG, type_: 6, size: 4 },
    Optab { as: AANDCC, a1: C_U16_CON, a6: C_REG, type_: 58, size: 4 },
    Optab { as: AANDCC, a1: C_U16_CON, a2: C_REG, a6: C_REG, type_: 58, size: 4 },
    Optab { as: AANDCC, a1: C_S16_CON, a6: C_REG, type_: 23, size: 8 },
    Optab { as: AANDCC, a1: C_S16_CON, a2: C_REG, a6: C_REG, type_: 23, size: 8 },
    Optab { as: AANDCC, a1: C_32_CON, a6: C_REG, type_: 23, size: 12 },
    Optab { as: AANDCC, a1: C_32_CON, a2: C_REG, a6: C_REG, type_: 23, size: 12 },
    Optab { as: AANDISCC, a1: C_U16_CON, a6: C_REG, type_: 58, size: 4 },
    Optab { as: AANDISCC, a1: C_U16_CON, a2: C_REG, a6: C_REG, type_: 58, size: 4 },
    Optab { as: AMULLW, a1: C_REG, a2: C_REG, a6: C_REG, type_: 2, size: 4 },
    Optab { as: AMULLW, a1: C_REG, a6: C_REG, type_: 2, size: 4 },
    Optab { as: AMULLW, a1: C_S16_CON, a2: C_REG, a6: C_REG, type_: 4, size: 4 },
    Optab { as: AMULLW, a1: C_S16_CON, a6: C_REG, type_: 4, size: 4 },
    Optab { as: AMULLW, a1: C_32_CON, a2: C_REG, a6: C_REG, type_: 22, size: 12 },
    Optab { as: AMULLW, a1: C_32_CON, a6: C_REG, type_: 22, size: 12 },
    Optab { as: ASUBC, a1: C_REG, a2: C_REG, a6: C_REG, type_: 10, size: 4 },
    Optab { as: ASUBC, a1: C_REG, a6: C_REG, type_: 10, size: 4 },
    Optab { as: ASUBC, a1: C_REG, a3: C_S16_CON, a6: C_REG, type_: 27, size: 4 },
    Optab { as: ASUBC, a1: C_REG, a3: C_32_CON, a6: C_REG, type_: 28, size: 12 },
    Optab { as: AOR, a1: C_REG, a2: C_REG, a6: C_REG, type_: 6, size: 4 },
    Optab { as: AOR, a1: C_REG, a6: C_REG, type_: 6, size: 4 },
    Optab { as: AOR, a1: C_U16_CON, a6: C_REG, type_: 58, size: 4 },
    Optab { as: AOR, a1: C_U16_CON, a2: C_REG, a6: C_REG, type_: 58, size: 4 },
    Optab { as: AOR, a1: C_S16_CON, a6: C_REG, type_: 23, size: 8 },
    Optab { as: AOR, a1: C_S16_CON, a2: C_REG, a6: C_REG, type_: 23, size: 8 },
    Optab { as: AOR, a1: C_U32_CON, a2: C_REG, a6: C_REG, type_: 21, size: 8 },
    Optab { as: AOR, a1: C_U32_CON, a6: C_REG, type_: 21, size: 8 },
    Optab { as: AOR, a1: C_32_CON, a6: C_REG, type_: 23, size: 12 },
    Optab { as: AOR, a1: C_32_CON, a2: C_REG, a6: C_REG, type_: 23, size: 12 },
    Optab { as: AORIS, a1: C_U16_CON, a6: C_REG, type_: 58, size: 4 },
    Optab { as: AORIS, a1: C_U16_CON, a2: C_REG, a6: C_REG, type_: 58, size: 4 },
    Optab { as: ADIVW, a1: C_REG, a2: C_REG, a6: C_REG, type_: 2, size: 4 },
    Optab { as: ADIVW, a1: C_REG, a6: C_REG, type_: 2, size: 4 },
    Optab { as: ASUB, a1: C_REG, a2: C_REG, a6: C_REG, type_: 10, size: 4 },
    Optab { as: ASUB, a1: C_REG, a6: C_REG, type_: 10, size: 4 },
    Optab { as: ASLW, a1: C_REG, a6: C_REG, type_: 6, size: 4 },
    Optab { as: ASLW, a1: C_REG, a2: C_REG, a6: C_REG, type_: 6, size: 4 },
    Optab { as: ASLD, a1: C_REG, a6: C_REG, type_: 6, size: 4 },
    Optab { as: ASLD, a1: C_REG, a2: C_REG, a6: C_REG, type_: 6, size: 4 },
    Optab { as: ASLD, a1: C_U15_CON, a2: C_REG, a6: C_REG, type_: 25, size: 4 },
    Optab { as: ASLD, a1: C_U15_CON, a6: C_REG, type_: 25, size: 4 },
    Optab { as: AEXTSWSLI, a1: C_U15_CON, a6: C_REG, type_: 25, size: 4 },
    Optab { as: AEXTSWSLI, a1: C_U15_CON, a2: C_REG, a6: C_REG, type_: 25, size: 4 },
    Optab { as: ASLW, a1: C_U15_CON, a2: C_REG, a6: C_REG, type_: 57, size: 4 },
    Optab { as: ASLW, a1: C_U15_CON, a6: C_REG, type_: 57, size: 4 },
    Optab { as: ASRAW, a1: C_REG, a6: C_REG, type_: 6, size: 4 },
    Optab { as: ASRAW, a1: C_REG, a2: C_REG, a6: C_REG, type_: 6, size: 4 },
    Optab { as: ASRAW, a1: C_U15_CON, a2: C_REG, a6: C_REG, type_: 56, size: 4 },
    Optab { as: ASRAW, a1: C_U15_CON, a6: C_REG, type_: 56, size: 4 },
    Optab { as: ASRAD, a1: C_REG, a6: C_REG, type_: 6, size: 4 },
    Optab { as: ASRAD, a1: C_REG, a2: C_REG, a6: C_REG, type_: 6, size: 4 },
    Optab { as: ASRAD, a1: C_U15_CON, a2: C_REG, a6: C_REG, type_: 56, size: 4 },
    Optab { as: ASRAD, a1: C_U15_CON, a6: C_REG, type_: 56, size: 4 },
    Optab { as: ARLWNM, a1: C_U15_CON, a2: C_REG, a3: C_32_CON, a6: C_REG, type_: 63, size: 4 },
    Optab { as: ARLWNM, a1: C_U15_CON, a2: C_REG, a3: C_U15_CON, a4: C_U15_CON, a6: C_REG, type_: 63, size: 4 },
    Optab { as: ARLWNM, a1: C_REG, a2: C_REG, a3: C_32_CON, a6: C_REG, type_: 63, size: 4 },
    Optab { as: ARLWNM, a1: C_REG, a2: C_REG, a3: C_U15_CON, a4: C_U15_CON, a6: C_REG, type_: 63, size: 4 },
    Optab { as: ACLRLSLWI, a1: C_U15_CON, a2: C_REG, a3: C_32_CON, a6: C_REG, type_: 62, size: 4 },
    Optab { as: ARLDMI, a1: C_U15_CON, a2: C_REG, a3: C_32_CON, a6: C_REG, type_: 30, size: 4 },
    Optab { as: ARLDC, a1: C_U15_CON, a2: C_REG, a3: C_32_CON, a6: C_REG, type_: 29, size: 4 },
    Optab { as: ARLDC, a1: C_REG, a3: C_U8_CON, a4: C_U8_CON, a6: C_REG, type_: 9, size: 4 },
    Optab { as: ARLDCL, a1: C_U15_CON, a2: C_REG, a3: C_32_CON, a6: C_REG, type_: 29, size: 4 },
    Optab { as: ARLDCL, a1: C_REG, a2: C_REG, a3: C_32_CON, a6: C_REG, type_: 14, size: 4 },
    Optab { as: ARLDICL, a1: C_REG, a2: C_REG, a3: C_32_CON, a6: C_REG, type_: 14, size: 4 },
    Optab { as: ARLDICL, a1: C_U15_CON, a2: C_REG, a3: C_32_CON, a6: C_REG, type_: 14, size: 4 },
    Optab { as: ARLDCL, a1: C_REG, a3: C_32_CON, a6: C_REG, type_: 14, size: 4 },
    Optab { as: AFADD, a1: C_FREG, a6: C_FREG, type_: 2, size: 4 },
    Optab { as: AFADD, a1: C_FREG, a2: C_FREG, a6: C_FREG, type_: 2, size: 4 },
    Optab { as: ADADDQ, a1: C_FREGP, a6: C_FREGP, type_: 2, size: 4 },
    Optab { as: ADADDQ, a1: C_FREGP, a2: C_FREGP, a6: C_FREGP, type_: 2, size: 4 },
    Optab { as: AFABS, a1: C_FREG, a6: C_FREG, type_: 33, size: 4 },
    Optab { as: AFABS, a6: C_FREG, type_: 33, size: 4 },
    Optab { as: AFMADD, a1: C_FREG, a2: C_FREG, a3: C_FREG, a6: C_FREG, type_: 34, size: 4 },
    Optab { as: AFMUL, a1: C_FREG, a6: C_FREG, type_: 32, size: 4 },
    Optab { as: AFMUL, a1: C_FREG, a2: C_FREG, a6: C_FREG, type_: 32, size: 4 },
    Optab { as: ADMULQ, a1: C_FREGP, a6: C_FREGP, type_: 32, size: 4 },
    Optab { as: ADMULQ, a1: C_FREGP, a2: C_FREGP, a6: C_FREGP, type_: 32, size: 4 },
    Optab { as: AMOVBU, a1: C_REG, a6: C_SOREG, type_: 7, size: 4 },
    Optab { as: AMOVBU, a1: C_REG, a6: C_XOREG, type_: 108, size: 4 },
    Optab { as: AMOVBU, a1: C_SOREG, a6: C_REG, type_: 8, size: 8 },
    Optab { as: AMOVBU, a1: C_XOREG, a6: C_REG, type_: 109, size: 8 },
    Optab { as: AMOVBZU, a1: C_REG, a6: C_SOREG, type_: 7, size: 4 },
    Optab { as: AMOVBZU, a1: C_REG, a6: C_XOREG, type_: 108, size: 4 },
    Optab { as: AMOVBZU, a1: C_SOREG, a6: C_REG, type_: 8, size: 4 },
    Optab { as: AMOVBZU, a1: C_XOREG, a6: C_REG, type_: 109, size: 4 },
    Optab { as: AMOVHBR, a1: C_REG, a6: C_XOREG, type_: 44, size: 4 },
    Optab { as: AMOVHBR, a1: C_XOREG, a6: C_REG, type_: 45, size: 4 },
    Optab { as: AMOVB, a1: C_SOREG, a6: C_REG, type_: 8, size: 8 },
    Optab { as: AMOVB, a1: C_XOREG, a6: C_REG, type_: 109, size: 8 },
    Optab { as: AMOVB, a1: C_REG, a6: C_SOREG, type_: 7, size: 4 },
    Optab { as: AMOVB, a1: C_REG, a6: C_XOREG, type_: 108, size: 4 },
    Optab { as: AMOVB, a1: C_REG, a6: C_REG, type_: 13, size: 4 },
    Optab { as: AMOVBZ, a1: C_SOREG, a6: C_REG, type_: 8, size: 4 },
    Optab { as: AMOVBZ, a1: C_XOREG, a6: C_REG, type_: 109, size: 4 },
    Optab { as: AMOVBZ, a1: C_REG, a6: C_SOREG, type_: 7, size: 4 },
    Optab { as: AMOVBZ, a1: C_REG, a6: C_XOREG, type_: 108, size: 4 },
    Optab { as: AMOVBZ, a1: C_REG, a6: C_REG, type_: 13, size: 4 },
    Optab { as: AMOVD, a1: C_16_CON, a6: C_REG, type_: 3, size: 4 },
    Optab { as: AMOVD, a1: C_SACON, a6: C_REG, type_: 3, size: 4 },
    Optab { as: AMOVD, a1: C_SOREG, a6: C_REG, type_: 8, size: 4 },
    Optab { as: AMOVD, a1: C_XOREG, a6: C_REG, type_: 109, size: 4 },
    Optab { as: AMOVD, a1: C_SOREG, a6: C_SPR, type_: 107, size: 8 },
    Optab { as: AMOVD, a1: C_SPR, a6: C_REG, type_: 66, size: 4 },
    Optab { as: AMOVD, a1: C_REG, a6: C_SOREG, type_: 7, size: 4 },
    Optab { as: AMOVD, a1: C_REG, a6: C_XOREG, type_: 108, size: 4 },
    Optab { as: AMOVD, a1: C_SPR, a6: C_SOREG, type_: 106, size: 8 },
    Optab { as: AMOVD, a1: C_REG, a6: C_SPR, type_: 66, size: 4 },
    Optab { as: AMOVD, a1: C_REG, a6: C_REG, type_: 13, size: 4 },
    Optab { as: AMOVW, a1: C_16_CON, a6: C_REG, type_: 3, size: 4 },
    Optab { as: AMOVW, a1: C_SACON, a6: C_REG, type_: 3, size: 4 },
    Optab { as: AMOVW, a1: C_CREG, a6: C_REG, type_: 68, size: 4 },
    Optab { as: AMOVW, a1: C_SOREG, a6: C_REG, type_: 8, size: 4 },
    Optab { as: AMOVW, a1: C_XOREG, a6: C_REG, type_: 109, size: 4 },
    Optab { as: AMOVW, a1: C_SPR, a6: C_REG, type_: 66, size: 4 },
    Optab { as: AMOVW, a1: C_REG, a6: C_CREG, type_: 69, size: 4 },
    Optab { as: AMOVW, a1: C_REG, a6: C_SOREG, type_: 7, size: 4 },
    Optab { as: AMOVW, a1: C_REG, a6: C_XOREG, type_: 108, size: 4 },
    Optab { as: AMOVW, a1: C_REG, a6: C_SPR, type_: 66, size: 4 },
    Optab { as: AMOVW, a1: C_REG, a6: C_REG, type_: 13, size: 4 },
    Optab { as: AFMOVD, a1: C_S16_CON, a6: C_FREG, type_: 24, size: 8 },
    Optab { as: AFMOVD, a1: C_SOREG, a6: C_FREG, type_: 8, size: 4 },
    Optab { as: AFMOVD, a1: C_XOREG, a6: C_FREG, type_: 109, size: 4 },
    Optab { as: AFMOVD, a1: C_ZCON, a6: C_FREG, type_: 24, size: 4 },
    Optab { as: AFMOVD, a1: C_FREG, a6: C_FREG, type_: 33, size: 4 },
    Optab { as: AFMOVD, a1: C_FREG, a6: C_SOREG, type_: 7, size: 4 },
    Optab { as: AFMOVD, a1: C_FREG, a6: C_XOREG, type_: 108, size: 4 },
    Optab { as: AFMOVSX, a1: C_XOREG, a6: C_FREG, type_: 45, size: 4 },
    Optab { as: AFMOVSX, a1: C_FREG, a6: C_XOREG, type_: 44, size: 4 },
    Optab { as: AFMOVSZ, a1: C_ZOREG, a6: C_FREG, type_: 45, size: 4 },
    Optab { as: AFMOVSZ, a1: C_XOREG, a6: C_FREG, type_: 45, size: 4 },
    Optab { as: AMOVFL, a1: C_CREG, a6: C_CREG, type_: 67, size: 4 },
    Optab { as: AMOVFL, a1: C_FPSCR, a6: C_CREG, type_: 73, size: 4 },
    Optab { as: AMOVFL, a1: C_FPSCR, a6: C_FREG, type_: 53, size: 4 },
    Optab { as: AMOVFL, a1: C_FREG, a3: C_32_CON, a6: C_FPSCR, type_: 64, size: 4 },
    Optab { as: AMOVFL, a1: C_FREG, a6: C_FPSCR, type_: 64, size: 4 },
    Optab { as: AMOVFL, a1: C_32_CON, a6: C_FPSCR, type_: 65, size: 4 },
    Optab { as: AMOVFL, a1: C_REG, a6: C_CREG, type_: 69, size: 4 },
    Optab { as: AMOVFL, a1: C_REG, a6: C_32_CON, type_: 69, size: 4 },
    Optab { as: ASYSCALL, type_: 5, size: 4 },
    Optab { as: ASYSCALL, a1: C_REG, type_: 77, size: 12 },
    Optab { as: ASYSCALL, a1: C_U15_CON, type_: 77, size: 12 },
    Optab { as: ABEQ, a6: C_BRA, type_: 16, size: 4 },
    Optab { as: ABEQ, a1: C_CREG, a6: C_BRA, type_: 16, size: 4 },
    Optab { as: ABEQ, a1: C_CREG, a6: C_LR, type_: 17, size: 4 },
    Optab { as: ABR, a6: C_BRA, type_: 11, size: 4 },
    Optab { as: ABR, a6: C_BRAPIC, type_: 11, size: 8 },
    Optab { as: ABR, a6: C_LR, type_: 18, size: 4 },
    Optab { as: ABR, a6: C_CTR, type_: 18, size: 4 },
    Optab { as: ABC, a1: C_U15_CON, a2: C_CRBIT, a6: C_BRA, type_: 16, size: 4 },
    Optab { as: ABC, a1: C_U15_CON, a2: C_CRBIT, a6: C_LR, type_: 18, size: 4 },
    Optab { as: ABC, a1: C_U15_CON, a2: C_CRBIT, a3: C_U15_CON, a6: C_LR, type_: 18, size: 4 },
    Optab { as: ABC, a1: C_U15_CON, a2: C_CRBIT, a6: C_CTR, type_: 18, size: 4 },
    Optab { as: ABDNZ, a6: C_BRA, type_: 16, size: 4 },
    Optab { as: ASYNC, type_: 46, size: 4 },
    Optab { as: AWORD, a1: C_32_CON, type_: 40, size: 4 },
    Optab { as: ADWORD, a1: C_64_CON, type_: 31, size: 8 },
    Optab { as: ADWORD, a1: C_LACON, type_: 31, size: 8 },
    Optab { as: AADDME, a1: C_REG, a6: C_REG, type_: 47, size: 4 },
    Optab { as: AEXTSB, a1: C_REG, a6: C_REG, type_: 48, size: 4 },
    Optab { as: AEXTSB, a6: C_REG, type_: 48, size: 4 },
    Optab { as: AISEL, a1: C_U5_CON, a2: C_REG, a3: C_REG, a6: C_REG, type_: 84, size: 4 },
    Optab { as: AISEL, a1: C_CRBIT, a2: C_REG, a3: C_REG, a6: C_REG, type_: 84, size: 4 },
    Optab { as: ANEG, a1: C_REG, a6: C_REG, type_: 47, size: 4 },
    Optab { as: ANEG, a6: C_REG, type_: 47, size: 4 },
    Optab { as: AREM, a1: C_REG, a6: C_REG, type_: 50, size: 12 },
    Optab { as: AREM, a1: C_REG, a2: C_REG, a6: C_REG, type_: 50, size: 12 },
    Optab { as: AREMU, a1: C_REG, a6: C_REG, type_: 50, size: 16 },
    Optab { as: AREMU, a1: C_REG, a2: C_REG, a6: C_REG, type_: 50, size: 16 },
    Optab { as: AREMD, a1: C_REG, a6: C_REG, type_: 51, size: 12 },
    Optab { as: AREMD, a1: C_REG, a2: C_REG, a6: C_REG, type_: 51, size: 12 },
    Optab { as: AMTFSB0, a1: C_U15_CON, type_: 52, size: 4 },
    Optab { as: APOPCNTD, a1: C_REG, a6: C_REG, type_: 93, size: 4 },
    Optab { as: ACMPB, a1: C_REG, a2: C_REG, a6: C_REG, type_: 92, size: 4 },
    Optab { as: ACMPEQB, a1: C_REG, a2: C_REG, a6: C_CREG, type_: 92, size: 4 },
    Optab { as: ACMPEQB, a1: C_REG, a6: C_REG, type_: 70, size: 4 },
    Optab { as: AFTDIV, a1: C_FREG, a2: C_FREG, a6: C_U15_CON, type_: 92, size: 4 },
    Optab { as: AFTSQRT, a1: C_FREG, a6: C_U15_CON, type_: 93, size: 4 },
    Optab { as: ACOPY, a1: C_REG, a6: C_REG, type_: 92, size: 4 },
    Optab { as: ADARN, a1: C_U15_CON, a6: C_REG, type_: 92, size: 4 },
    Optab { as: AMADDHD, a1: C_REG, a2: C_REG, a3: C_REG, a6: C_REG, type_: 83, size: 4 },
    Optab { as: AADDEX, a1: C_REG, a2: C_REG, a3: C_U15_CON, a6: C_REG, type_: 94, size: 4 },
    Optab { as: ACRAND, a1: C_CRBIT, a2: C_CRBIT, a6: C_CRBIT, type_: 2, size: 4 },
    Optab { as: ASETB, a1: C_CREG, a6: C_REG, type_: 110, size: 4 },
    Optab { as: AVCLZLSBB, a1: C_VREG, a6: C_REG, type_: 85, size: 4 },
    Optab { as: ALVEBX, a1: C_XOREG, a6: C_VREG, type_: 45, size: 4 },
    Optab { as: ASTVEBX, a1: C_VREG, a6: C_XOREG, type_: 44, size: 4 },
    Optab { as: AVAND, a1: C_VREG, a2: C_VREG, a6: C_VREG, type_: 82, size: 4 },
    Optab { as: AVOR, a1: C_VREG, a2: C_VREG, a6: C_VREG, type_: 82, size: 4 },
    Optab { as: AVADDUM, a1: C_VREG, a2: C_VREG, a6: C_VREG, type_: 82, size: 4 },
    Optab { as: AVADDCU, a1: C_VREG, a2: C_VREG, a6: C_VREG, type_: 82, size: 4 },
    Optab { as: AVADDUS, a1: C_VREG, a2: C_VREG, a6: C_VREG, type_: 82, size: 4 },
    Optab { as: AVADDSS, a1: C_VREG, a2: C_VREG, a6: C_VREG, type_: 82, size: 4 },
    Optab { as: AVADDE, a1: C_VREG, a2: C_VREG, a3: C_VREG, a6: C_VREG, type_: 83, size: 4 },
    Optab { as: AVSUBUM, a1: C_VREG, a2: C_VREG, a6: C_VREG, type_: 82, size: 4 },
    Optab { as: AVSUBCU, a1: C_VREG, a2: C_VREG, a6: C_VREG, type_: 82, size: 4 },
    Optab { as: AVSUBUS, a1: C_VREG, a2: C_VREG, a6: C_VREG, type_: 82, size: 4 },
    Optab { as: AVSUBSS, a1: C_VREG, a2: C_VREG, a6: C_VREG, type_: 82, size: 4 },
    Optab { as: AVSUBE, a1: C_VREG, a2: C_VREG, a3: C_VREG, a6: C_VREG, type_: 83, size: 4 },
    Optab { as: AVMULESB, a1: C_VREG, a2: C_VREG, a6: C_VREG, type_: 82, size: 4 },
    Optab { as: AVPMSUM, a1: C_VREG, a2: C_VREG, a6: C_VREG, type_: 82, size: 4 },
    Optab { as: AVMSUMUDM, a1: C_VREG, a2: C_VREG, a3: C_VREG, a6: C_VREG, type_: 83, size: 4 },
    Optab { as: AVR, a1: C_VREG, a2: C_VREG, a6: C_VREG, type_: 82, size: 4 },
    Optab { as: AVS, a1: C_VREG, a2: C_VREG, a6: C_VREG, type_: 82, size: 4 },
    Optab { as: AVSA, a1: C_VREG, a2: C_VREG, a6: C_VREG, type_: 82, size: 4 },
    Optab { as: AVSOI, a1: C_U16_CON, a2: C_VREG, a3: C_VREG, a6: C_VREG, type_: 83, size: 4 },
    Optab { as: AVCLZ, a1: C_VREG, a6: C_VREG, type_: 85, size: 4 },
    Optab { as: AVPOPCNT, a1: C_VREG, a6: C_VREG, type_: 85, size: 4 },
    Optab { as: AVCMPEQ, a1: C_VREG, a2: C_VREG, a6: C_VREG, type_: 82, size: 4 },
    Optab { as: AVCMPGT, a1: C_VREG, a2: C_VREG, a6: C_VREG, type_: 82, size: 4 },
    Optab { as: AVCMPNEZB, a1: C_VREG, a2: C_VREG, a6: C_VREG, type_: 82, size: 4 },
    Optab { as: AVMRGOW, a1: C_VREG, a2: C_VREG, a6: C_VREG, type_: 82, size: 4 },
    Optab { as: AVPERM, a1: C_VREG, a2: C_VREG, a3: C_VREG, a6: C_VREG, type_: 83, size: 4 },
    Optab { as: AVBPERMQ, a1: C_VREG, a2: C_VREG, a6: C_VREG, type_: 82, size: 4 },
    Optab { as: AVSEL, a1: C_VREG, a2: C_VREG, a3: C_VREG, a6: C_VREG, type_: 83, size: 4 },
    Optab { as: AVSPLTB, a1: C_S16_CON, a2: C_VREG, a6: C_VREG, type_: 82, size: 4 },
    Optab { as: AVSPLTISB, a1: C_S16_CON, a6: C_VREG, type_: 82, size: 4 },
    Optab { as: AVCIPH, a1: C_VREG, a2: C_VREG, a6: C_VREG, type_: 82, size: 4 },
    Optab { as: AVNCIPH, a1: C_VREG, a2: C_VREG, a6: C_VREG, type_: 82, size: 4 },
    Optab { as: AVSBOX, a1: C_VREG, a6: C_VREG, type_: 82, size: 4 },
    Optab { as: AVSHASIGMA, a1: C_U16_CON, a2: C_VREG, a3: C_U16_CON, a6: C_VREG, type_: 82, size: 4 },
    Optab { as: ALXVD2_X, a1: C_XOREG, a6: C_VSREG, type_: 87, size: 4 },
    Optab { as: ALXV, a1: C_SOREG, a6: C_VSREG, type_: 96, size: 4 },
    Optab { as: ALXVL, a1: C_REG, a2: C_REG, a6: C_VSREG, type_: 98, size: 4 },
    Optab { as: ASTXVD2_X, a1: C_VSREG, a6: C_XOREG, type_: 86, size: 4 },
    Optab { as: ASTXV, a1: C_VSREG, a6: C_SOREG, type_: 97, size: 4 },
    Optab { as: ASTXVL, a1: C_VSREG, a2: C_REG, a6: C_REG, type_: 99, size: 4 },
    Optab { as: ALXSDX, a1: C_XOREG, a6: C_VSREG, type_: 87, size: 4 },
    Optab { as: ASTXSDX, a1: C_VSREG, a6: C_XOREG, type_: 86, size: 4 },
    Optab { as: ALXSIWAX, a1: C_XOREG, a6: C_VSREG, type_: 87, size: 4 },
    Optab { as: ASTXSIWX, a1: C_VSREG, a6: C_XOREG, type_: 86, size: 4 },
    Optab { as: AMFVSRD, a1: C_VSREG, a6: C_REG, type_: 88, size: 4 },
    Optab { as: AMFVSRD, a1: C_FREG, a6: C_REG, type_: 88, size: 4 },
    Optab { as: AMTVSRD, a1: C_REG, a6: C_VSREG, type_: 104, size: 4 },
    Optab { as: AMTVSRD, a1: C_REG, a6: C_FREG, type_: 104, size: 4 },
    Optab { as: AMTVSRDD, a1: C_REG, a2: C_REG, a6: C_VSREG, type_: 104, size: 4 },
    Optab { as: AXXLAND, a1: C_FREG, a2: C_FREG, a6: C_FREG, type_: 90, size: 4 },
    Optab { as: AXXLAND, a1: C_VSREG, a2: C_VSREG, a6: C_VSREG, type_: 90, size: 4 },
    Optab { as: AXXSEL, a1: C_VSREG, a2: C_VSREG, a3: C_VSREG, a6: C_VSREG, type_: 91, size: 4 },
    Optab { as: AXXMRGHW, a1: C_VSREG, a2: C_VSREG, a6: C_VSREG, type_: 90, size: 4 },
    Optab { as: AXXSPLTW, a1: C_VSREG, a3: C_U15_CON, a6: C_VSREG, type_: 89, size: 4 },
    Optab { as: AXXSPLTIB, a1: C_U15_CON, a6: C_VSREG, type_: 100, size: 4 },
    Optab { as: AXXPERM, a1: C_VSREG, a2: C_VSREG, a6: C_VSREG, type_: 90, size: 4 },
    Optab { as: AXXSLDWI, a1: C_VSREG, a2: C_VSREG, a3: C_U15_CON, a6: C_VSREG, type_: 90, size: 4 },
    Optab { as: AXXBRQ, a1: C_VSREG, a6: C_VSREG, type_: 101, size: 4 },
    Optab { as: AXSCVDPSP, a1: C_VSREG, a6: C_VSREG, type_: 89, size: 4 },
    Optab { as: AXVCVDPSP, a1: C_VSREG, a6: C_VSREG, type_: 89, size: 4 },
    Optab { as: AXSCVDPSXDS, a1: C_VSREG, a6: C_VSREG, type_: 89, size: 4 },
    Optab { as: AXSCVSXDDP, a1: C_VSREG, a6: C_VSREG, type_: 89, size: 4 },
    Optab { as: AXVCVDPSXDS, a1: C_VSREG, a6: C_VSREG, type_: 89, size: 4 },
    Optab { as: AXVCVSXDDP, a1: C_VSREG, a6: C_VSREG, type_: 89, size: 4 },
    Optab { as: ACMP, a1: C_REG, a6: C_REG, type_: 70, size: 4 },
    Optab { as: ACMP, a1: C_REG, a2: C_CREG, a6: C_REG, type_: 70, size: 4 },
    Optab { as: ACMP, a1: C_REG, a6: C_S16_CON, type_: 70, size: 4 },
    Optab { as: ACMP, a1: C_REG, a2: C_CREG, a6: C_S16_CON, type_: 70, size: 4 },
    Optab { as: ACMPU, a1: C_REG, a6: C_REG, type_: 70, size: 4 },
    Optab { as: ACMPU, a1: C_REG, a2: C_CREG, a6: C_REG, type_: 70, size: 4 },
    Optab { as: ACMPU, a1: C_REG, a6: C_U16_CON, type_: 70, size: 4 },
    Optab { as: ACMPU, a1: C_REG, a2: C_CREG, a6: C_U16_CON, type_: 70, size: 4 },
    Optab { as: AFCMPO, a1: C_FREG, a6: C_FREG, type_: 70, size: 4 },
    Optab { as: AFCMPO, a1: C_FREG, a2: C_CREG, a6: C_FREG, type_: 70, size: 4 },
    Optab { as: ADCMPOQ, a1: C_FREGP, a6: C_FREGP, type_: 70, size: 4 },
    Optab { as: ADCMPOQ, a1: C_FREGP, a2: C_CREG, a6: C_FREGP, type_: 70, size: 4 },
    Optab { as: ATW, a1: C_32_CON, a2: C_REG, a6: C_REG, type_: 60, size: 4 },
    Optab { as: ATW, a1: C_32_CON, a2: C_REG, a6: C_S16_CON, type_: 61, size: 4 },
    Optab { as: ADCBF, a1: C_SOREG, type_: 43, size: 4 },
    Optab { as: ADCBF, a1: C_XOREG, type_: 43, size: 4 },
    Optab { as: ADCBF, a1: C_XOREG, a2: C_REG, a6: C_U15_CON, type_: 43, size: 4 },
    Optab { as: ADCBF, a1: C_SOREG, a6: C_U15_CON, type_: 43, size: 4 },
    Optab { as: ADCBF, a1: C_XOREG, a6: C_U15_CON, type_: 43, size: 4 },
    Optab { as: ASTDCCC, a1: C_REG, a2: C_REG, a6: C_XOREG, type_: 44, size: 4 },
    Optab { as: ASTDCCC, a1: C_REG, a6: C_XOREG, type_: 44, size: 4 },
    Optab { as: ALDAR, a1: C_XOREG, a6: C_REG, type_: 45, size: 4 },
    Optab { as: ALDAR, a1: C_XOREG, a3: C_U16_CON, a6: C_REG, type_: 45, size: 4 },
    Optab { as: AEIEIO, type_: 46, size: 4 },
    Optab { as: ATLBIE, a1: C_REG, type_: 49, size: 4 },
    Optab { as: ATLBIE, a1: C_U15_CON, a6: C_REG, type_: 49, size: 4 },
    Optab { as: ASLBMFEE, a1: C_REG, a6: C_REG, type_: 55, size: 4 },
    Optab { as: ASLBMTE, a1: C_REG, a6: C_REG, type_: 55, size: 4 },
    Optab { as: ASTSW, a1: C_REG, a6: C_XOREG, type_: 44, size: 4 },
    Optab { as: ASTSW, a1: C_REG, a3: C_32_CON, a6: C_ZOREG, type_: 41, size: 4 },
    Optab { as: ALSW, a1: C_XOREG, a6: C_REG, type_: 45, size: 4 },
    Optab { as: ALSW, a1: C_ZOREG, a3: C_32_CON, a6: C_REG, type_: 42, size: 4 },
    Optab { as: obj::AUNDEF, type_: 78, size: 4 },
    Optab { as: obj::APCDATA, a1: C_32_CON, a6: C_32_CON, type_: 0, size: 0 },
    Optab { as: obj::AFUNCDATA, a1: C_U15_CON, a6: C_ADDR, type_: 0, size: 0 },
    Optab { as: obj::ANOP, type_: 0, size: 0 },
    Optab { as: obj::ANOP, a1: C_32_CON, type_: 0, size: 0 },
    Optab { as: obj::ANOP, a1: C_REG, type_: 0, size: 0 },
    Optab { as: obj::ANOP, a1: C_FREG, type_: 0, size: 0 },
    Optab { as: obj::ADUFFZERO, a6: C_BRA, type_: 11, size: 4 },
    Optab { as: obj::ADUFFCOPY, a6: C_BRA, type_: 11, size: 4 },
    Optab { as: obj::APCALIGN, a1: C_32_CON, type_: 0, size: 0 }
]

// These are opcodes above which may generate different sequences depending on whether prefix opcode support
// is available
export struct PrefixableOptab {
    export optab: Optab,
    min_goppc64: integer,
    pfxsize: int8,
}

// The prefixable optab entry contains the pseudo-opcodes which generate relocations, or may generate
// a more efficient sequence of instructions if a prefixed version exists (ex. paddi instead of oris/ori/add).
// This table is meant to transform all sequences which might be TOC-relative into an equivalent PC-relative
// sequence. It also encompasses several transformations which do not involve relocations, those could be
// separated and applied to AIX and other non-ELF targets. Likewise, the prefixed forms do not have encoding
// restrictions on the offset, so they are also used for static binary to allow better code generation. e.x
// MOVD something-byte-aligned(Rx), Ry
// MOVD 3(Rx), Ry
// is allowed when the prefixed forms are used.
// This requires an ISA 3.1 compatible cpu (e.g Power10), and when linking externally an ELFv2 1.5 compliant.
let prefixable_optab: [PrefixableOptab] = [
    PrefixableOptab { optab: Optab { as: AMOVD, a1: C_S34_CON, a6: C_REG, type_: 19, size: 8 }, min_goppc64: 10, pfxsize: 8 },
    PrefixableOptab { optab: Optab { as: AMOVD, a1: C_ADDR, a6: C_REG, type_: 75, size: 8 }, min_goppc64: 10, pfxsize: 8 },
    PrefixableOptab { optab: Optab { as: AMOVD, a1: C_TLS_LE, a6: C_REG, type_: 79, size: 8 }, min_goppc64: 10, pfxsize: 8 },
    PrefixableOptab { optab: Optab { as: AMOVD, a1: C_TLS_IE, a6: C_REG, type_: 80, size: 12 }, min_goppc64: 10, pfxsize: 12 },
    PrefixableOptab { optab: Optab { as: AMOVD, a1: C_LACON, a6: C_REG, type_: 26, size: 8 }, min_goppc64: 10, pfxsize: 8 },
    PrefixableOptab { optab: Optab { as: AMOVD, a1: C_LOREG, a6: C_REG, type_: 36, size: 8 }, min_goppc64: 10, pfxsize: 8 },
    PrefixableOptab { optab: Optab { as: AMOVD, a1: C_REG, a6: C_LOREG, type_: 35, size: 8 }, min_goppc64: 10, pfxsize: 8 },
    PrefixableOptab { optab: Optab { as: AMOVD, a1: C_REG, a6: C_ADDR, type_: 74, size: 8 }, min_goppc64: 10, pfxsize: 8 },
    PrefixableOptab { optab: Optab { as: AMOVW, a1: C_32_CON, a6: C_REG, type_: 19, size: 8 }, min_goppc64: 10, pfxsize: 8 },
    PrefixableOptab { optab: Optab { as: AMOVW, a1: C_LACON, a6: C_REG, type_: 26, size: 8 }, min_goppc64: 10, pfxsize: 8 },
    PrefixableOptab { optab: Optab { as: AMOVW, a1: C_LOREG, a6: C_REG, type_: 36, size: 8 }, min_goppc64: 10, pfxsize: 8 },
    PrefixableOptab { optab: Optab { as: AMOVW, a1: C_ADDR, a6: C_REG, type_: 75, size: 8 }, min_goppc64: 10, pfxsize: 8 },
    PrefixableOptab { optab: Optab { as: AMOVW, a1: C_REG, a6: C_LOREG, type_: 35, size: 8 }, min_goppc64: 10, pfxsize: 8 },
    PrefixableOptab { optab: Optab { as: AMOVW, a1: C_REG, a6: C_ADDR, type_: 74, size: 8 }, min_goppc64: 10, pfxsize: 8 },
    PrefixableOptab { optab: Optab { as: AMOVB, a1: C_REG, a6: C_LOREG, type_: 35, size: 8 }, min_goppc64: 10, pfxsize: 8 },
    PrefixableOptab { optab: Optab { as: AMOVB, a1: C_LOREG, a6: C_REG, type_: 36, size: 12 }, min_goppc64: 10, pfxsize: 12 },
    PrefixableOptab { optab: Optab { as: AMOVB, a1: C_ADDR, a6: C_REG, type_: 75, size: 12 }, min_goppc64: 10, pfxsize: 12 },
    PrefixableOptab { optab: Optab { as: AMOVB, a1: C_REG, a6: C_ADDR, type_: 74, size: 8 }, min_goppc64: 10, pfxsize: 8 },
    PrefixableOptab { optab: Optab { as: AMOVBZ, a1: C_LOREG, a6: C_REG, type_: 36, size: 8 }, min_goppc64: 10, pfxsize: 8 },
    PrefixableOptab { optab: Optab { as: AMOVBZ, a1: C_ADDR, a6: C_REG, type_: 75, size: 8 }, min_goppc64: 10, pfxsize: 8 },
    PrefixableOptab { optab: Optab { as: AMOVBZ, a1: C_REG, a6: C_LOREG, type_: 35, size: 8 }, min_goppc64: 10, pfxsize: 8 },
    PrefixableOptab { optab: Optab { as: AMOVBZ, a1: C_REG, a6: C_ADDR, type_: 74, size: 8 }, min_goppc64: 10, pfxsize: 8 },
    PrefixableOptab { optab: Optab { as: AFMOVD, a1: C_LOREG, a6: C_FREG, type_: 36, size: 8 }, min_goppc64: 10, pfxsize: 8 },
    PrefixableOptab { optab: Optab { as: AFMOVD, a1: C_ADDR, a6: C_FREG, type_: 75, size: 8 }, min_goppc64: 10, pfxsize: 8 },
    PrefixableOptab { optab: Optab { as: AFMOVD, a1: C_FREG, a6: C_LOREG, type_: 35, size: 8 }, min_goppc64: 10, pfxsize: 8 },
    PrefixableOptab { optab: Optab { as: AFMOVD, a1: C_FREG, a6: C_ADDR, type_: 74, size: 8 }, min_goppc64: 10, pfxsize: 8 },
    PrefixableOptab { optab: Optab { as: AADD, a1: C_32_CON, a2: C_REG, a6: C_REG, type_: 22, size: 12 }, min_goppc64: 10, pfxsize: 8 },
    PrefixableOptab { optab: Optab { as: AADD, a1: C_32_CON, a6: C_REG, type_: 22, size: 12 }, min_goppc64: 10, pfxsize: 8 },
    PrefixableOptab { optab: Optab { as: AADD, a1: C_S34_CON, a2: C_REG, a6: C_REG, type_: 22, size: 20 }, min_goppc64: 10, pfxsize: 8 },
    PrefixableOptab { optab: Optab { as: AADD, a1: C_S34_CON, a6: C_REG, type_: 22, size: 20 }, min_goppc64: 10, pfxsize: 8 }
]

let mutable oprange: [[Optab]; 882] = ([[Optab]; 882])::zero()

let mutable xcmp: [[boolean; 47]; 47] = ([[boolean; 47]; 47])::zero()

let mutable pfx_enabled = false

let mutable build_op_cfg = ""

// padding bytes to add to align code as requested.
function addpad(pc: int64, a: int64, mutable ctxt: &obj::Link, mutable cursym: &obj::LSym) -> integer {
    when a is {
        8 | 16 | 32 | 64 => {
            if ctxt.headtype != objabi::HAIX and cursym.align < a as int16 {
                cursym.align = a as int16
            }
            if pc & (a - 1) != 0 {
                return (a - (pc & (a - 1))) as integer
            }
        }
        _ => {
            ctxt.diag("Unexpected alignment: %d for PCALIGN directive\n", a)
        }
    }
    return 0
}

function span9(mutable ctxt: &obj::Link, mutable cursym: &obj::LSym, newprog: obj::ProgAlloc) {
    let mutable p = cursym.func().text
    if p == nil or p.link == nil {
        return
    }
    if oprange[AANDN & obj::A_MASK] == nil {
        ctxt.diag("ppc64 ops not initialized, call ppc64.buildop first")
    }
    let mutable c = Ctxt9 { ctxt: ctxt, newprog: newprog, cursym: cursym, autosize: p.to.offset as int32 }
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
                if p.as == obj::APCALIGN {
                    let a = c.vregoff(&p.from)
                    m = addpad(pc, a, ctxt, cursym)
                } else {
                    if p.as != obj::ANOP and p.as != obj::AFUNCDATA and p.as != obj::APCDATA {
                        ctxt.diag("zero-width instruction\n%v", p)
                    }
                    p = p.link
                    continue
                }
            }
            pc += m as int64
            p = p.link
        }
    }
    c.cursym.size = pc
    let mutable bflag = 1
    let mutable otxt: int64 = 0
    let mutable q: &obj::Prog = nil
    let mutable out: [uint32; 5] = ([uint32; 5])::zero()
    let mutable falign: int32 = 0
    while bflag != 0 {
        bflag = 0
        pc = 0
        falign = 0
        {
            p = c.cursym.func().text.link
            while p != nil {
                p.pc = pc
                o = c.oplook(p)
                if (o.type_ == 16 or o.type_ == 17) and p.to.target() != nil {
                    otxt = p.to.target().pc - pc
                    if otxt < -(1 << 15) + 10 or otxt >= (1 << 15) - 10 {
                        let tgt = p.to.target()
                        p.to.set_target(p.link)
                        o.asmout(&c, p, o, &out)
                        p.to.set_target(tgt)
                        let mutable bo = ((out[0] >> 21) as int64) & 31
                        let bi = ((out[0] >> 16) & 31) as int16
                        let mutable invertible = false
                        if bo & 0x14 == 0x14 {
                        } else if bo & 0x10 == 0x10 {
                            bo ^= 0x2
                            invertible = true
                        } else if bo & 0x04 == 0x04 {
                            bo ^= 0x8
                            invertible = true
                        }
                        if invertible {
                            p.as = ABC
                            p.from = obj::Addr { type: obj::TYPE_CONST, name: obj::NAME_NONE, offset: bo }
                            q = c.newprog()
                            q.as = ABR
                            q.to.type = obj::TYPE_BRANCH
                            q.to.set_target(p.to.target())
                            q.link = p.link
                            p.to.set_target(p.link)
                            p.link = q
                            p.reg = REG_CRBIT0 + bi
                        } else {
                            q = c.newprog()
                            q.link = p.link
                            p.link = q
                            q.as = ABR
                            q.to.type = obj::TYPE_BRANCH
                            q.to.set_target(p.to.target())
                            p.to.set_target(q)
                            q = c.newprog()
                            q.link = p.link
                            p.link = q
                            q.as = ABR
                            q.to.type = obj::TYPE_BRANCH
                            q.to.set_target(q.link.link)
                        }
                        bflag = 1
                    }
                }
                m = o.size as integer
                if m == 0 {
                    if p.as == obj::APCALIGN {
                        let a = c.vregoff(&p.from)
                        m = addpad(pc, a, ctxt, cursym)
                    } else {
                        if p.as != obj::ANOP and p.as != obj::AFUNCDATA and p.as != obj::APCDATA {
                            ctxt.diag("zero-width instruction\n%v", p)
                        }
                        p = p.link
                        continue
                    }
                }
                if o.ispfx {
                    let mutable mark = p.mark & ~(PFX_X64_B as uint16)
                    if pc & 63 == 60 {
                        p.pc += 4
                        m += 4
                        mark |= PFX_X64_B
                    }
                    if mark != p.mark {
                        bflag = 1
                        p.mark = mark
                    }
                    when p.pc & 31 is {
                        28 => {
                            falign = 64
                        }
                        12 => {
                            if falign < 64 {
                                falign = 32
                            }
                        }
                    }
                }
                pc += m as int64
                p = p.link
            }
        }
        c.cursym.size = pc
    }
    c.cursym.size = pc
    c.cursym.align = falign as int16
    c.cursym.grow(c.cursym.size)
    let mutable bp = c.cursym.p
    let mutable i: int32 = 0
    {
        let mutable p = c.cursym.func().text.link
        while p != nil {
            c.pc = p.pc
            o = c.oplook(p)
            if o.size as integer > 4 * out.length() {
                log::fatalf("out array in span9 is too small, need at least %d for %v", o.size / 4, p)
            }
            if o.type_ == 0 and p.as == obj::APCALIGN {
                let aln = c.vregoff(&p.from)
                let v = addpad(p.pc, aln, c.ctxt, c.cursym)
                if v > 0 {
                    {
                        i = 0
                        while i < (v / 4) as int32 {
                            c.ctxt.arch.arch.byte_order.put_uint32(bp, NOP)
                            bp = bp[4..]
                            i += 1
                        }
                    }
                }
            } else {
                if p.mark & PFX_X64_B != 0 {
                    c.ctxt.arch.arch.byte_order.put_uint32(bp, NOP)
                    bp = bp[4..]
                }
                o.asmout(&c, p, o, &out)
                {
                    i = 0
                    while i < (o.size / 4) as int32 {
                        c.ctxt.arch.arch.byte_order.put_uint32(bp, out[i])
                        bp = bp[4..]
                        i += 1
                    }
                }
            }
            p = p.link
        }
    }
}

function isint32(v: int64) -> boolean {
    return v as int32 as int64 == v
}

function isuint32(v: uint64) -> boolean {
    return v as uint32 as uint64 == v
}

function (c: &Ctxt9).aclassreg(reg: int16) -> integer {
    if REG_R0 <= reg and reg <= REG_R31 {
        return C_REGP + ((reg & 1) as integer)
    }
    if REG_F0 <= reg and reg <= REG_F31 {
        return C_FREGP + ((reg & 1) as integer)
    }
    if REG_V0 <= reg and reg <= REG_V31 {
        return C_VREG
    }
    if REG_VS0 <= reg and reg <= REG_VS63 {
        return C_VSREGP + ((reg & 1) as integer)
    }
    if (REG_CR0 <= reg and reg <= REG_CR7) or reg == REG_CR {
        return C_CREG
    }
    if REG_CR0_LT <= reg and reg <= REG_CR7_SO {
        return C_CRBIT
    }
    if REG_SPR0 <= reg and reg <= REG_SPR0 + 1023 {
        when reg is {
            REG_LR => {
                return C_LR
            }
            REG_CTR => {
                return C_CTR
            }
        }
        return C_SPR
    }
    if REG_A0 <= reg and reg <= REG_A7 {
        return C_AREG
    }
    if reg == REG_FPSCR {
        return C_FPSCR
    }
    return C_GOK
}

function (mutable c: &Ctxt9).aclass(mutable a: &obj::Addr) -> integer {
    when a.type is {
        obj::TYPE_NONE => {
            return C_NONE
        }
        obj::TYPE_REG => {
            return c.aclassreg(a.reg)
        }
        obj::TYPE_MEM => {
            if a.index != 0 {
                if a.name != obj::NAME_NONE or a.offset != 0 {
                    c.ctxt.logf("Unexpected Instruction operand index %d offset %d class %d \n", a.index, a.offset, a.class)
                }
                return C_XOREG
            }
            when a.name is {
                obj::NAME_GOTREF | obj::NAME_TOCREF => {
                    return C_ADDR
                }
                obj::NAME_EXTERN | obj::NAME_STATIC => {
                    c.instoffset = a.offset
                    if a.sym == nil {
                        break
                    } else if a.sym.type == objabi::STLSBSS {
                        if c.ctxt.flag_shared {
                            return C_TLS_IE
                        }
                        return C_TLS_LE
                    } else {
                        return C_ADDR
                    }
                }
                obj::NAME_AUTO => {
                    a.reg = REGSP
                    c.instoffset = (c.autosize as int64) + a.offset
                    if c.instoffset >= -BIG and c.instoffset < BIG {
                        return C_SOREG
                    }
                    return C_LOREG
                }
                obj::NAME_PARAM => {
                    a.reg = REGSP
                    c.instoffset = (c.autosize as int64) + a.offset + c.ctxt.arch.arch.fixed_frame_size
                    if c.instoffset >= -BIG and c.instoffset < BIG {
                        return C_SOREG
                    }
                    return C_LOREG
                }
                obj::NAME_NONE => {
                    c.instoffset = a.offset
                    if a.offset == 0 and a.index == 0 {
                        return C_ZOREG
                    } else if c.instoffset >= -BIG and c.instoffset < BIG {
                        return C_SOREG
                    } else {
                        return C_LOREG
                    }
                }
            }
            return C_GOK
        }
        obj::TYPE_TEXTSIZE => {
            return C_TEXTSIZE
        }
        obj::TYPE_FCONST => {
            let f64 = assert_as<float>(a.val)
            if f64 == 0 {
                if math::signbit(f64) {
                    return C_S16_CON
                }
                return C_ZCON
            }
            log::fatalf("Unexpected nonzero FCONST operand %v", a)
        }
        obj::TYPE_CONST | obj::TYPE_ADDR => {
            when a.name is {
                obj::NAME_NONE => {
                    c.instoffset = a.offset
                    if a.reg != 0 {
                        if -BIG <= c.instoffset and c.instoffset < BIG {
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
                    return C_LACON
                }
                obj::NAME_AUTO => {
                    a.reg = REGSP
                    c.instoffset = (c.autosize as int64) + a.offset
                    if c.instoffset >= -BIG and c.instoffset < BIG {
                        return C_SACON
                    }
                    return C_LACON
                }
                obj::NAME_PARAM => {
                    a.reg = REGSP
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
                let sbits = bits::len64(c.instoffset as uint64)
                when {
                    sbits <= 5 => {
                        return C_ZCON + sbits
                    }
                    sbits <= 8 => {
                        return C_U8_CON
                    }
                    sbits <= 15 => {
                        return C_U15_CON
                    }
                    sbits <= 16 => {
                        return C_U16_CON
                    }
                    sbits <= 31 => {
                        return C_U31_CON
                    }
                    sbits <= 32 => {
                        return C_U32_CON
                    }
                    sbits <= 33 => {
                        return C_S34_CON
                    }
                    _ => {
                        return C_64_CON
                    }
                }
            } else {
                let sbits = bits::len64((~c.instoffset) as uint64)
                when {
                    sbits <= 15 => {
                        return C_S16_CON
                    }
                    sbits <= 31 => {
                        return C_S32_CON
                    }
                    sbits <= 33 => {
                        return C_S34_CON
                    }
                    _ => {
                        return C_64_CON
                    }
                }
            }
        }
        obj::TYPE_BRANCH => {
            if a.sym != nil and c.ctxt.flag_dynlink and not pfx_enabled {
                return C_BRAPIC
            }
            return C_BRA
        }
    }
    return C_GOK
}

function prasm(p: &obj::Prog) {
    fmt::printf("%v\n", p)
}

function (mutable c: &Ctxt9).oplook(mutable p: &obj::Prog) -> &Optab {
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
    let mutable argsv: [integer; 3] = [C_NONE + 1, C_NONE + 1, C_NONE + 1]
    for (i, ap) in p.rest_args {
        argsv[i] = ap.addr.class as integer
        if argsv[i] == 0 {
            argsv[i] = c.aclass(&ap.addr) + 1
            ap.addr.class = argsv[i] as int8
        }
    }
    let a3 = argsv[0] - 1
    let a4 = argsv[1] - 1
    let a5 = argsv[2] - 1
    let mutable a6 = p.to.class as integer
    if a6 == 0 {
        a6 = c.aclass(&p.to) + 1
        p.to.class = a6 as int8
    }
    a6 -= 1
    let mutable a2 = C_NONE
    if p.reg != 0 {
        a2 = c.aclassreg(p.reg)
    }
    let mutable ops = oprange[p.as & obj::A_MASK]
    let c1 = &xcmp[a1]
    let c2 = &xcmp[a2]
    let c3 = &xcmp[a3]
    let c4 = &xcmp[a4]
    let c5 = &xcmp[a5]
    let c6 = &xcmp[a6]
    for i in 0..<ops.length() {
        let op = &ops[i]
        if c1[op.a1] and c2[op.a2] and c3[op.a3] and c4[op.a4] and c5[op.a5] and c6[op.a6] {
            p.optab = (optab.capacity() - ops.capacity() + i + 1) as uint16
            return op
        }
    }
    c.ctxt.diag("illegal combination %v %v %v %v %v %v %v", p.as, d_rconv(a1), d_rconv(a2), d_rconv(a3), d_rconv(a4), d_rconv(a5), d_rconv(a6))
    prasm(p)
    if ops == nil {
        ops = optab
    }
    return &ops[0]
}

// Compare two operand types (ex C_REG, or C_U15CON)
// and return true if b is compatible with a.
// Argument comparison isn't reflexitive, so care must be taken.
// a is the argument type as found in optab, b is the argument as
// fitted by aclass.
function cmp(a: integer, b: integer) -> boolean {
    if a == b {
        return true
    }
    when a is {
        C_SPR => {
            if b == C_LR or b == C_CTR {
                return true
            }
        }
        C_U1_CON => {
            return cmp(C_ZCON, b)
        }
        C_U2_CON => {
            return cmp(C_U1_CON, b)
        }
        C_U3_CON => {
            return cmp(C_U2_CON, b)
        }
        C_U4_CON => {
            return cmp(C_U3_CON, b)
        }
        C_U5_CON => {
            return cmp(C_U4_CON, b)
        }
        C_U8_CON => {
            return cmp(C_U5_CON, b)
        }
        C_U15_CON => {
            return cmp(C_U8_CON, b)
        }
        C_S16_CON => {
            return cmp(C_U15_CON, b)
        }
        C_U16_CON => {
            return cmp(C_U15_CON, b)
        }
        C_16_CON => {
            return cmp(C_S16_CON, b) or cmp(C_U16_CON, b)
        }
        C_U31_CON => {
            return cmp(C_U16_CON, b)
        }
        C_U32_CON => {
            return cmp(C_U31_CON, b)
        }
        C_S32_CON => {
            return cmp(C_U31_CON, b) or cmp(C_S16_CON, b)
        }
        C_32_CON => {
            return cmp(C_S32_CON, b) or cmp(C_U32_CON, b)
        }
        C_S34_CON => {
            return cmp(C_32_CON, b)
        }
        C_64_CON => {
            return cmp(C_S34_CON, b)
        }
        C_LACON => {
            return cmp(C_SACON, b)
        }
        C_SOREG => {
            return cmp(C_ZOREG, b)
        }
        C_LOREG => {
            return cmp(C_SOREG, b)
        }
        C_XOREG => {
            return cmp(C_REG, b) or cmp(C_ZOREG, b)
        }
        C_REG => {
            return cmp(C_REGP, b) or (b == C_ZCON and R0ISZERO != 0)
        }
        C_FREG => {
            return cmp(C_FREGP, b)
        }
        C_VSREG => {
            return cmp(C_VSREGP, b) or cmp(C_VREG, b)
        }
        C_ANY => {
            return true
        }
    }
    return false
}

// Used when sorting the optab. Sorting is
// done in a way so that the best choice of
// opcode/operand combination is considered first.
function optab_less(i: integer, j: integer) -> boolean {
    let p1 = &optab[i]
    let p2 = &optab[j]
    let mutable n = (p1.as as integer) - (p2.as as integer)
    if n != 0 {
        return n < 0
    }
    n = (p1.size as integer) - (p2.size as integer)
    if n != 0 {
        return n < 0
    }
    n = (p1.a1 as integer) - (p2.a1 as integer)
    if n != 0 {
        return n < 0
    }
    n = (p1.a2 as integer) - (p2.a2 as integer)
    if n != 0 {
        return n < 0
    }
    n = (p1.a3 as integer) - (p2.a3 as integer)
    if n != 0 {
        return n < 0
    }
    n = (p1.a4 as integer) - (p2.a4 as integer)
    if n != 0 {
        return n < 0
    }
    n = (p1.a5 as integer) - (p2.a5 as integer)
    if n != 0 {
        return n < 0
    }
    n = (p1.a6 as integer) - (p2.a6 as integer)
    if n != 0 {
        return n < 0
    }
    return false
}

// Add an entry to the opcode table for
// a new opcode b0 with the same operand combinations
// as opcode a.
function opset(a: obj::As, b0: obj::As) {
    oprange[a & obj::A_MASK] = oprange[b0]
}

// Determine if the build configuration requires a TOC pointer.
// It is assumed this always called after buildop.
export function need_to_cpointer(ctxt: &obj::Link) -> boolean {
    return not pfx_enabled and ctxt.flag_shared
}

// Build the opcode table
function buildop(mutable ctxt: &obj::Link) {
    pfx_enabled = buildcfg::goppc64 >= 10 and buildcfg::goos == "linux"
    let cfg = fmt::sprintf("power%d/%s/%s", buildcfg::goppc64, buildcfg::goarch, buildcfg::goos)
    if cfg == build_op_cfg {
        return
    }
    build_op_cfg = cfg
    let mutable prefix_optab = ([Optab])::with_capacity(prefixable_optab.length())
    for entry in prefixable_optab {
        let mutable entry = entry
        if pfx_enabled and buildcfg::goppc64 >= entry.min_goppc64 {
            entry.optab.ispfx = true
            entry.optab.size = entry.pfxsize
        }
        prefix_optab = prefix_optab.appending(entry.optab)
    }
    {
        let mutable i = 0
        while i < C_NCLASS {
            {
                let mutable n = 0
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
    optab = ([Optab])::with_capacity(optab_base.length() + optab_gen.length() + prefix_optab.length())
    optab = optab.extend(optab_base)
    optab = optab.extend(optab_gen)
    optab = optab.extend(prefix_optab)
    sort::slice(optab, optab_less)
    for i in 0..<optab.length() {
        if optab[i].asmout == nil {
            optab[i].asmout = asmout
        }
    }
    {
        let mutable i = 0
        while i < optab.length() {
            let r = optab[i].as
            let r0 = r & obj::A_MASK
            let start = i
            while i < optab.length() and optab[i].as == r {
                i += 1
            }
            oprange[r0] = optab[start..<i]
            when r is {
                ADCBF => {
                    opset(ADCBI, r0)
                    opset(ADCBST, r0)
                    opset(ADCBT, r0)
                    opset(ADCBTST, r0)
                    opset(ADCBZ, r0)
                    opset(AICBI, r0)
                }
                ASTDCCC => {
                    opset(ASTWCCC, r0)
                    opset(ASTHCCC, r0)
                    opset(ASTBCCC, r0)
                }
                AREM => {
                    opset(AREM, r0)
                }
                AREMU => {
                    opset(AREMU, r0)
                }
                AREMD => {
                    opset(AREMDU, r0)
                }
                AMULLW => {
                    opset(AMULLD, r0)
                }
                ADIVW => {
                    opset(AMULHW, r0)
                    opset(AMULHWCC, r0)
                    opset(AMULHWU, r0)
                    opset(AMULHWUCC, r0)
                    opset(AMULLWCC, r0)
                    opset(AMULLWVCC, r0)
                    opset(AMULLWV, r0)
                    opset(ADIVWCC, r0)
                    opset(ADIVWV, r0)
                    opset(ADIVWVCC, r0)
                    opset(ADIVWU, r0)
                    opset(ADIVWUCC, r0)
                    opset(ADIVWUV, r0)
                    opset(ADIVWUVCC, r0)
                    opset(AMODUD, r0)
                    opset(AMODUW, r0)
                    opset(AMODSD, r0)
                    opset(AMODSW, r0)
                    opset(AADDCC, r0)
                    opset(AADDCV, r0)
                    opset(AADDCVCC, r0)
                    opset(AADDV, r0)
                    opset(AADDVCC, r0)
                    opset(AADDE, r0)
                    opset(AADDECC, r0)
                    opset(AADDEV, r0)
                    opset(AADDEVCC, r0)
                    opset(AMULHD, r0)
                    opset(AMULHDCC, r0)
                    opset(AMULHDU, r0)
                    opset(AMULHDUCC, r0)
                    opset(AMULLDCC, r0)
                    opset(AMULLDVCC, r0)
                    opset(AMULLDV, r0)
                    opset(ADIVD, r0)
                    opset(ADIVDCC, r0)
                    opset(ADIVDE, r0)
                    opset(ADIVDEU, r0)
                    opset(ADIVDECC, r0)
                    opset(ADIVDEUCC, r0)
                    opset(ADIVDVCC, r0)
                    opset(ADIVDV, r0)
                    opset(ADIVDU, r0)
                    opset(ADIVDUV, r0)
                    opset(ADIVDUVCC, r0)
                    opset(ADIVDUCC, r0)
                }
                ACRAND => {
                    opset(ACRANDN, r0)
                    opset(ACREQV, r0)
                    opset(ACRNAND, r0)
                    opset(ACRNOR, r0)
                    opset(ACROR, r0)
                    opset(ACRORN, r0)
                    opset(ACRXOR, r0)
                }
                APOPCNTD => {
                    opset(APOPCNTW, r0)
                    opset(APOPCNTB, r0)
                    opset(ACNTTZW, r0)
                    opset(ACNTTZWCC, r0)
                    opset(ACNTTZD, r0)
                    opset(ACNTTZDCC, r0)
                }
                ACOPY => {
                    opset(APASTECC, r0)
                }
                AMADDHD => {
                    opset(AMADDHDU, r0)
                    opset(AMADDLD, r0)
                }
                AMOVBZ => {
                    opset(AMOVH, r0)
                    opset(AMOVHZ, r0)
                }
                AMOVBZU => {
                    opset(AMOVHU, r0)
                    opset(AMOVHZU, r0)
                    opset(AMOVWU, r0)
                    opset(AMOVWZU, r0)
                    opset(AMOVDU, r0)
                    opset(AMOVMW, r0)
                }
                ALVEBX => {
                    opset(ALVEHX, r0)
                    opset(ALVEWX, r0)
                    opset(ALVX, r0)
                    opset(ALVXL, r0)
                    opset(ALVSL, r0)
                    opset(ALVSR, r0)
                }
                ASTVEBX => {
                    opset(ASTVEHX, r0)
                    opset(ASTVEWX, r0)
                    opset(ASTVX, r0)
                    opset(ASTVXL, r0)
                }
                AVAND => {
                    opset(AVAND, r0)
                    opset(AVANDC, r0)
                    opset(AVNAND, r0)
                }
                AVMRGOW => {
                    opset(AVMRGEW, r0)
                }
                AVOR => {
                    opset(AVOR, r0)
                    opset(AVORC, r0)
                    opset(AVXOR, r0)
                    opset(AVNOR, r0)
                    opset(AVEQV, r0)
                }
                AVADDUM => {
                    opset(AVADDUBM, r0)
                    opset(AVADDUHM, r0)
                    opset(AVADDUWM, r0)
                    opset(AVADDUDM, r0)
                    opset(AVADDUQM, r0)
                }
                AVADDCU => {
                    opset(AVADDCUQ, r0)
                    opset(AVADDCUW, r0)
                }
                AVADDUS => {
                    opset(AVADDUBS, r0)
                    opset(AVADDUHS, r0)
                    opset(AVADDUWS, r0)
                }
                AVADDSS => {
                    opset(AVADDSBS, r0)
                    opset(AVADDSHS, r0)
                    opset(AVADDSWS, r0)
                }
                AVADDE => {
                    opset(AVADDEUQM, r0)
                    opset(AVADDECUQ, r0)
                }
                AVSUBUM => {
                    opset(AVSUBUBM, r0)
                    opset(AVSUBUHM, r0)
                    opset(AVSUBUWM, r0)
                    opset(AVSUBUDM, r0)
                    opset(AVSUBUQM, r0)
                }
                AVSUBCU => {
                    opset(AVSUBCUQ, r0)
                    opset(AVSUBCUW, r0)
                }
                AVSUBUS => {
                    opset(AVSUBUBS, r0)
                    opset(AVSUBUHS, r0)
                    opset(AVSUBUWS, r0)
                }
                AVSUBSS => {
                    opset(AVSUBSBS, r0)
                    opset(AVSUBSHS, r0)
                    opset(AVSUBSWS, r0)
                }
                AVSUBE => {
                    opset(AVSUBEUQM, r0)
                    opset(AVSUBECUQ, r0)
                }
                AVMULESB => {
                    opset(AVMULOSB, r0)
                    opset(AVMULEUB, r0)
                    opset(AVMULOUB, r0)
                    opset(AVMULESH, r0)
                    opset(AVMULOSH, r0)
                    opset(AVMULEUH, r0)
                    opset(AVMULOUH, r0)
                    opset(AVMULESW, r0)
                    opset(AVMULOSW, r0)
                    opset(AVMULEUW, r0)
                    opset(AVMULOUW, r0)
                    opset(AVMULUWM, r0)
                }
                AVPMSUM => {
                    opset(AVPMSUMB, r0)
                    opset(AVPMSUMH, r0)
                    opset(AVPMSUMW, r0)
                    opset(AVPMSUMD, r0)
                }
                AVR => {
                    opset(AVRLB, r0)
                    opset(AVRLH, r0)
                    opset(AVRLW, r0)
                    opset(AVRLD, r0)
                }
                AVS => {
                    opset(AVSLB, r0)
                    opset(AVSLH, r0)
                    opset(AVSLW, r0)
                    opset(AVSL, r0)
                    opset(AVSLO, r0)
                    opset(AVSRB, r0)
                    opset(AVSRH, r0)
                    opset(AVSRW, r0)
                    opset(AVSR, r0)
                    opset(AVSRO, r0)
                    opset(AVSLD, r0)
                    opset(AVSRD, r0)
                }
                AVSA => {
                    opset(AVSRAB, r0)
                    opset(AVSRAH, r0)
                    opset(AVSRAW, r0)
                    opset(AVSRAD, r0)
                }
                AVSOI => {
                    opset(AVSLDOI, r0)
                }
                AVCLZ => {
                    opset(AVCLZB, r0)
                    opset(AVCLZH, r0)
                    opset(AVCLZW, r0)
                    opset(AVCLZD, r0)
                }
                AVPOPCNT => {
                    opset(AVPOPCNTB, r0)
                    opset(AVPOPCNTH, r0)
                    opset(AVPOPCNTW, r0)
                    opset(AVPOPCNTD, r0)
                }
                AVCMPEQ => {
                    opset(AVCMPEQUB, r0)
                    opset(AVCMPEQUBCC, r0)
                    opset(AVCMPEQUH, r0)
                    opset(AVCMPEQUHCC, r0)
                    opset(AVCMPEQUW, r0)
                    opset(AVCMPEQUWCC, r0)
                    opset(AVCMPEQUD, r0)
                    opset(AVCMPEQUDCC, r0)
                }
                AVCMPGT => {
                    opset(AVCMPGTUB, r0)
                    opset(AVCMPGTUBCC, r0)
                    opset(AVCMPGTUH, r0)
                    opset(AVCMPGTUHCC, r0)
                    opset(AVCMPGTUW, r0)
                    opset(AVCMPGTUWCC, r0)
                    opset(AVCMPGTUD, r0)
                    opset(AVCMPGTUDCC, r0)
                    opset(AVCMPGTSB, r0)
                    opset(AVCMPGTSBCC, r0)
                    opset(AVCMPGTSH, r0)
                    opset(AVCMPGTSHCC, r0)
                    opset(AVCMPGTSW, r0)
                    opset(AVCMPGTSWCC, r0)
                    opset(AVCMPGTSD, r0)
                    opset(AVCMPGTSDCC, r0)
                }
                AVCMPNEZB => {
                    opset(AVCMPNEZBCC, r0)
                    opset(AVCMPNEB, r0)
                    opset(AVCMPNEBCC, r0)
                    opset(AVCMPNEH, r0)
                    opset(AVCMPNEHCC, r0)
                    opset(AVCMPNEW, r0)
                    opset(AVCMPNEWCC, r0)
                }
                AVPERM => {
                    opset(AVPERMXOR, r0)
                    opset(AVPERMR, r0)
                }
                AVBPERMQ => {
                    opset(AVBPERMD, r0)
                }
                AVSEL => {
                    opset(AVSEL, r0)
                }
                AVSPLTB => {
                    opset(AVSPLTH, r0)
                    opset(AVSPLTW, r0)
                }
                AVSPLTISB => {
                    opset(AVSPLTISH, r0)
                    opset(AVSPLTISW, r0)
                }
                AVCIPH => {
                    opset(AVCIPHER, r0)
                    opset(AVCIPHERLAST, r0)
                }
                AVNCIPH => {
                    opset(AVNCIPHER, r0)
                    opset(AVNCIPHERLAST, r0)
                }
                AVSBOX => {
                    opset(AVSBOX, r0)
                }
                AVSHASIGMA => {
                    opset(AVSHASIGMAW, r0)
                    opset(AVSHASIGMAD, r0)
                }
                ALXVD2_X => {
                    opset(ALXVDSX, r0)
                    opset(ALXVW4_X, r0)
                    opset(ALXVH8_X, r0)
                    opset(ALXVB16_X, r0)
                }
                ALXV => {
                    opset(ALXV, r0)
                }
                ALXVL => {
                    opset(ALXVLL, r0)
                    opset(ALXVX, r0)
                }
                ASTXVD2_X => {
                    opset(ASTXVW4_X, r0)
                    opset(ASTXVH8_X, r0)
                    opset(ASTXVB16_X, r0)
                }
                ASTXV => {
                    opset(ASTXV, r0)
                }
                ASTXVL => {
                    opset(ASTXVLL, r0)
                    opset(ASTXVX, r0)
                }
                ALXSDX => {
                    opset(ALXSDX, r0)
                }
                ASTXSDX => {
                    opset(ASTXSDX, r0)
                }
                ALXSIWAX => {
                    opset(ALXSIWZX, r0)
                }
                ASTXSIWX => {
                    opset(ASTXSIWX, r0)
                }
                AMFVSRD => {
                    opset(AMFFPRD, r0)
                    opset(AMFVRD, r0)
                    opset(AMFVSRWZ, r0)
                    opset(AMFVSRLD, r0)
                }
                AMTVSRD => {
                    opset(AMTFPRD, r0)
                    opset(AMTVRD, r0)
                    opset(AMTVSRWA, r0)
                    opset(AMTVSRWZ, r0)
                    opset(AMTVSRWS, r0)
                }
                AXXLAND => {
                    opset(AXXLANDC, r0)
                    opset(AXXLEQV, r0)
                    opset(AXXLNAND, r0)
                    opset(AXXLORC, r0)
                    opset(AXXLNOR, r0)
                    opset(AXXLORQ, r0)
                    opset(AXXLXOR, r0)
                    opset(AXXLOR, r0)
                    opset(AXSMAXJDP, r0)
                    opset(AXSMINJDP, r0)
                }
                AXXSEL => {
                    opset(AXXSEL, r0)
                }
                AXXMRGHW => {
                    opset(AXXMRGLW, r0)
                }
                AXXSPLTW => {
                    opset(AXXSPLTW, r0)
                }
                AXXSPLTIB => {
                    opset(AXXSPLTIB, r0)
                }
                AXXPERM => {
                    opset(AXXPERM, r0)
                }
                AXXSLDWI => {
                    opset(AXXPERMDI, r0)
                    opset(AXXSLDWI, r0)
                }
                AXXBRQ => {
                    opset(AXXBRD, r0)
                    opset(AXXBRW, r0)
                    opset(AXXBRH, r0)
                }
                AXSCVDPSP => {
                    opset(AXSCVSPDP, r0)
                    opset(AXSCVDPSPN, r0)
                    opset(AXSCVSPDPN, r0)
                }
                AXVCVDPSP => {
                    opset(AXVCVSPDP, r0)
                }
                AXSCVDPSXDS => {
                    opset(AXSCVDPSXWS, r0)
                    opset(AXSCVDPUXDS, r0)
                    opset(AXSCVDPUXWS, r0)
                }
                AXSCVSXDDP => {
                    opset(AXSCVUXDDP, r0)
                    opset(AXSCVSXDSP, r0)
                    opset(AXSCVUXDSP, r0)
                }
                AXVCVDPSXDS => {
                    opset(AXVCVDPSXDS, r0)
                    opset(AXVCVDPSXWS, r0)
                    opset(AXVCVDPUXDS, r0)
                    opset(AXVCVDPUXWS, r0)
                    opset(AXVCVSPSXDS, r0)
                    opset(AXVCVSPSXWS, r0)
                    opset(AXVCVSPUXDS, r0)
                    opset(AXVCVSPUXWS, r0)
                }
                AXVCVSXDDP => {
                    opset(AXVCVSXWDP, r0)
                    opset(AXVCVUXDDP, r0)
                    opset(AXVCVUXWDP, r0)
                    opset(AXVCVSXDSP, r0)
                    opset(AXVCVSXWSP, r0)
                    opset(AXVCVUXDSP, r0)
                    opset(AXVCVUXWSP, r0)
                }
                AAND => {
                    opset(AANDN, r0)
                    opset(AANDNCC, r0)
                    opset(AEQV, r0)
                    opset(AEQVCC, r0)
                    opset(ANAND, r0)
                    opset(ANANDCC, r0)
                    opset(ANOR, r0)
                    opset(ANORCC, r0)
                    opset(AORCC, r0)
                    opset(AORN, r0)
                    opset(AORNCC, r0)
                    opset(AXORCC, r0)
                }
                AADDME => {
                    opset(AADDMECC, r0)
                    opset(AADDMEV, r0)
                    opset(AADDMEVCC, r0)
                    opset(AADDZE, r0)
                    opset(AADDZECC, r0)
                    opset(AADDZEV, r0)
                    opset(AADDZEVCC, r0)
                    opset(ASUBME, r0)
                    opset(ASUBMECC, r0)
                    opset(ASUBMEV, r0)
                    opset(ASUBMEVCC, r0)
                    opset(ASUBZE, r0)
                    opset(ASUBZECC, r0)
                    opset(ASUBZEV, r0)
                    opset(ASUBZEVCC, r0)
                }
                AADDC => {
                    opset(AADDCCC, r0)
                }
                ABEQ => {
                    opset(ABGE, r0)
                    opset(ABGT, r0)
                    opset(ABLE, r0)
                    opset(ABLT, r0)
                    opset(ABNE, r0)
                    opset(ABVC, r0)
                    opset(ABVS, r0)
                }
                ABR => {
                    opset(ABL, r0)
                }
                ABC => {
                    opset(ABCL, r0)
                }
                ABDNZ => {
                    opset(ABDZ, r0)
                }
                AEXTSB => {
                    opset(AEXTSBCC, r0)
                    opset(AEXTSH, r0)
                    opset(AEXTSHCC, r0)
                    opset(ACNTLZW, r0)
                    opset(ACNTLZWCC, r0)
                    opset(ACNTLZD, r0)
                    opset(AEXTSW, r0)
                    opset(AEXTSWCC, r0)
                    opset(ACNTLZDCC, r0)
                }
                AFABS => {
                    opset(AFABSCC, r0)
                    opset(AFNABS, r0)
                    opset(AFNABSCC, r0)
                    opset(AFNEG, r0)
                    opset(AFNEGCC, r0)
                    opset(AFRSP, r0)
                    opset(AFRSPCC, r0)
                    opset(AFCTIW, r0)
                    opset(AFCTIWCC, r0)
                    opset(AFCTIWZ, r0)
                    opset(AFCTIWZCC, r0)
                    opset(AFCTID, r0)
                    opset(AFCTIDCC, r0)
                    opset(AFCTIDZ, r0)
                    opset(AFCTIDZCC, r0)
                    opset(AFCFID, r0)
                    opset(AFCFIDCC, r0)
                    opset(AFCFIDU, r0)
                    opset(AFCFIDUCC, r0)
                    opset(AFCFIDS, r0)
                    opset(AFCFIDSCC, r0)
                    opset(AFRES, r0)
                    opset(AFRESCC, r0)
                    opset(AFRIM, r0)
                    opset(AFRIMCC, r0)
                    opset(AFRIP, r0)
                    opset(AFRIPCC, r0)
                    opset(AFRIZ, r0)
                    opset(AFRIZCC, r0)
                    opset(AFRIN, r0)
                    opset(AFRINCC, r0)
                    opset(AFRSQRTE, r0)
                    opset(AFRSQRTECC, r0)
                    opset(AFSQRT, r0)
                    opset(AFSQRTCC, r0)
                    opset(AFSQRTS, r0)
                    opset(AFSQRTSCC, r0)
                }
                AFADD => {
                    opset(AFADDS, r0)
                    opset(AFADDCC, r0)
                    opset(AFADDSCC, r0)
                    opset(AFCPSGN, r0)
                    opset(AFCPSGNCC, r0)
                    opset(AFDIV, r0)
                    opset(AFDIVS, r0)
                    opset(AFDIVCC, r0)
                    opset(AFDIVSCC, r0)
                    opset(AFSUB, r0)
                    opset(AFSUBS, r0)
                    opset(AFSUBCC, r0)
                    opset(AFSUBSCC, r0)
                    opset(ADADD, r0)
                    opset(ADDIV, r0)
                    opset(ADSUB, r0)
                }
                ADADDQ => {
                    opset(ADDIVQ, r0)
                    opset(ADSUBQ, r0)
                }
                AFMADD => {
                    opset(AFMADDCC, r0)
                    opset(AFMADDS, r0)
                    opset(AFMADDSCC, r0)
                    opset(AFMSUB, r0)
                    opset(AFMSUBCC, r0)
                    opset(AFMSUBS, r0)
                    opset(AFMSUBSCC, r0)
                    opset(AFNMADD, r0)
                    opset(AFNMADDCC, r0)
                    opset(AFNMADDS, r0)
                    opset(AFNMADDSCC, r0)
                    opset(AFNMSUB, r0)
                    opset(AFNMSUBCC, r0)
                    opset(AFNMSUBS, r0)
                    opset(AFNMSUBSCC, r0)
                    opset(AFSEL, r0)
                    opset(AFSELCC, r0)
                }
                AFMUL => {
                    opset(AFMULS, r0)
                    opset(AFMULCC, r0)
                    opset(AFMULSCC, r0)
                    opset(ADMUL, r0)
                }
                ADMULQ => {
                    opset(ADMULQ, r0)
                }
                AFCMPO => {
                    opset(AFCMPU, r0)
                    opset(ADCMPU, r0)
                    opset(ADCMPO, r0)
                }
                ADCMPOQ => {
                    opset(ADCMPUQ, r0)
                }
                AMTFSB0 => {
                    opset(AMTFSB0_CC, r0)
                    opset(AMTFSB1, r0)
                    opset(AMTFSB1_CC, r0)
                }
                ANEG => {
                    opset(ANEGCC, r0)
                    opset(ANEGV, r0)
                    opset(ANEGVCC, r0)
                }
                AOR => {
                    opset(AXOR, r0)
                }
                AORIS => {
                    opset(AXORIS, r0)
                }
                ASLW => {
                    opset(ASLWCC, r0)
                    opset(ASRW, r0)
                    opset(ASRWCC, r0)
                    opset(AROTLW, r0)
                }
                ASLD => {
                    opset(ASLDCC, r0)
                    opset(ASRD, r0)
                    opset(ASRDCC, r0)
                    opset(AROTL, r0)
                }
                ASRAW => {
                    opset(ASRAWCC, r0)
                }
                AEXTSWSLI => {
                    opset(AEXTSWSLICC, r0)
                }
                ASRAD => {
                    opset(ASRADCC, r0)
                }
                ASUB => {
                    opset(ASUB, r0)
                    opset(ASUBCC, r0)
                    opset(ASUBV, r0)
                    opset(ASUBVCC, r0)
                    opset(ASUBCCC, r0)
                    opset(ASUBCV, r0)
                    opset(ASUBCVCC, r0)
                    opset(ASUBE, r0)
                    opset(ASUBECC, r0)
                    opset(ASUBEV, r0)
                    opset(ASUBEVCC, r0)
                }
                ASYNC => {
                    opset(AISYNC, r0)
                    opset(ALWSYNC, r0)
                    opset(APTESYNC, r0)
                    opset(ATLBSYNC, r0)
                }
                ARLWNM => {
                    opset(ARLWNMCC, r0)
                    opset(ARLWMI, r0)
                    opset(ARLWMICC, r0)
                }
                ARLDMI => {
                    opset(ARLDMICC, r0)
                    opset(ARLDIMI, r0)
                    opset(ARLDIMICC, r0)
                }
                ARLDC => {
                    opset(ARLDCCC, r0)
                }
                ARLDCL => {
                    opset(ARLDCR, r0)
                    opset(ARLDCLCC, r0)
                    opset(ARLDCRCC, r0)
                }
                ARLDICL => {
                    opset(ARLDICLCC, r0)
                    opset(ARLDICR, r0)
                    opset(ARLDICRCC, r0)
                    opset(ARLDIC, r0)
                    opset(ARLDICCC, r0)
                    opset(ACLRLSLDI, r0)
                }
                AFMOVD => {
                    opset(AFMOVDCC, r0)
                    opset(AFMOVDU, r0)
                    opset(AFMOVS, r0)
                    opset(AFMOVSU, r0)
                }
                ALDAR => {
                    opset(ALBAR, r0)
                    opset(ALHAR, r0)
                    opset(ALWAR, r0)
                }
                ASYSCALL => {
                    opset(ARFI, r0)
                    opset(ARFCI, r0)
                    opset(ARFID, r0)
                    opset(AHRFID, r0)
                }
                AMOVHBR => {
                    opset(AMOVWBR, r0)
                    opset(AMOVDBR, r0)
                }
                ASLBMFEE => {
                    opset(ASLBMFEV, r0)
                }
                ATW => {
                    opset(ATD, r0)
                }
                ATLBIE => {
                    opset(ASLBIE, r0)
                    opset(ATLBIEL, r0)
                }
                AEIEIO => {
                    opset(ASLBIA, r0)
                }
                ACMP => {
                    opset(ACMPW, r0)
                }
                ACMPU => {
                    opset(ACMPWU, r0)
                }
                ACMPB => {
                    opset(ACMPB, r0)
                }
                AFTDIV => {
                    opset(AFTDIV, r0)
                }
                AFTSQRT => {
                    opset(AFTSQRT, r0)
                }
                AMOVW => {
                    opset(AMOVWZ, r0)
                }
                AVCLZLSBB => {
                    opset(AVCTZLSBB, r0)
                }
                AADD | AADDIS | AANDCC | AANDISCC | AFMOVSX | AFMOVSZ | ALSW | AMOVD | AMOVB | AMOVBU | AMOVFL | ASUBC | ASTSW | ASLBMTE | AWORD | ADWORD | ADARN | AVMSUMUDM | AADDEX | ACMPEQB | ACLRLSLWI | AMTVSRDD | APNOP | AISEL | ASETB | obj::ANOP | obj::ATEXT | obj::AUNDEF | obj::AFUNCDATA | obj::APCALIGN | obj::APCDATA | obj::ADUFFZERO | obj::ADUFFCOPY => {
                    break
                }
                _ => {
                    if not opset_gen(r) {
                        ctxt.diag("unknown op in build: %v", r)
                        log::fatalf("instruction missing from switch in asm9.go:buildop: %v", r)
                    }
                }
            }
        }
    }
}

export function opvxx1(o: uint32, xo: uint32, oe: uint32) -> uint32 {
    return (o << 26) | (xo << 1) | (oe << 11)
}

export function opvxx2(o: uint32, xo: uint32, oe: uint32) -> uint32 {
    return (o << 26) | (xo << 2) | (oe << 11)
}

export function opvxx2_va(o: uint32, xo: uint32, oe: uint32) -> uint32 {
    return (o << 26) | (xo << 2) | (oe << 16)
}

export function opvxx3(o: uint32, xo: uint32, oe: uint32) -> uint32 {
    return (o << 26) | (xo << 3) | (oe << 11)
}

export function opvxx4(o: uint32, xo: uint32, oe: uint32) -> uint32 {
    return (o << 26) | (xo << 4) | (oe << 11)
}

export function opdq(o: uint32, xo: uint32, oe: uint32) -> uint32 {
    return (o << 26) | xo | (oe << 4)
}

export function opvx(o: uint32, xo: uint32, oe: uint32, rc: uint32) -> uint32 {
    return (o << 26) | xo | (oe << 11) | (rc & 1)
}

export function opvc(o: uint32, xo: uint32, oe: uint32, rc: uint32) -> uint32 {
    return (o << 26) | xo | (oe << 11) | ((rc & 1) << 10)
}

export function opvcc(o: uint32, xo: uint32, oe: uint32, rc: uint32) -> uint32 {
    return (o << 26) | (xo << 1) | (oe << 10) | (rc & 1)
}

// Generate MD-form opcode
export function opmd(o: uint32, xo: uint32, rc: uint32) -> uint32 {
    return (o << 26) | (xo << 2) | (rc & 1)
}

// the order is dest, a/s, b/imm for both arithmetic and logical operations.
export function aop_rrr(op: uint32, d: uint32, a: uint32, b: uint32) -> uint32 {
    return op | ((d & 31) << 21) | ((a & 31) << 16) | ((b & 31) << 11)
}

// VX-form 2-register operands, r/none/r
export function aop_rr(op: uint32, d: uint32, a: uint32) -> uint32 {
    return op | ((d & 31) << 21) | ((a & 31) << 11)
}

// VA-form 4-register operands
export function aop_rrrr(op: uint32, d: uint32, a: uint32, b: uint32, c: uint32) -> uint32 {
    return op | ((d & 31) << 21) | ((a & 31) << 16) | ((b & 31) << 11) | ((c & 31) << 6)
}

export function aop_irr(op: uint32, d: uint32, a: uint32, simm: uint32) -> uint32 {
    return op | ((d & 31) << 21) | ((a & 31) << 16) | (simm & 0xFFFF)
}

// VX-form 2-register + UIM operands
export function aop_virr(op: uint32, d: uint32, a: uint32, simm: uint32) -> uint32 {
    return op | ((d & 31) << 21) | ((simm & 0xFFFF) << 16) | ((a & 31) << 11)
}

// VX-form 2-register + ST + SIX operands
export function aop_iirr(op: uint32, d: uint32, a: uint32, sbit: uint32, simm: uint32) -> uint32 {
    return op | ((d & 31) << 21) | ((a & 31) << 16) | ((sbit & 1) << 15) | ((simm & 0xF) << 11)
}

// VA-form 3-register + SHB operands
export function aop_irrr(op: uint32, d: uint32, a: uint32, b: uint32, simm: uint32) -> uint32 {
    return op | ((d & 31) << 21) | ((a & 31) << 16) | ((b & 31) << 11) | ((simm & 0xF) << 6)
}

// VX-form 1-register + SIM operands
export function aop_ir(op: uint32, d: uint32, simm: uint32) -> uint32 {
    return op | ((d & 31) << 21) | ((simm & 31) << 16)
}

// XX1-form 3-register operands, 1 VSR operand
export function aop_xx1(op: uint32, r: uint32, a: uint32, b: uint32) -> uint32 {
    return op | ((r & 31) << 21) | ((a & 31) << 16) | ((b & 31) << 11) | ((r & 32) >> 5)
}

// XX2-form 3-register operands, 2 VSR operands
export function aop_xx2(op: uint32, xt: uint32, a: uint32, xb: uint32) -> uint32 {
    return op | ((xt & 31) << 21) | ((a & 3) << 16) | ((xb & 31) << 11) | ((xb & 32) >> 4) | ((xt & 32) >> 5)
}

// XX3-form 3 VSR operands
export function aop_xx3(op: uint32, xt: uint32, xa: uint32, xb: uint32) -> uint32 {
    return op | ((xt & 31) << 21) | ((xa & 31) << 16) | ((xb & 31) << 11) | ((xa & 32) >> 3) | ((xb & 32) >> 4) | ((xt & 32) >> 5)
}

// XX3-form 3 VSR operands + immediate
export function aop_xx3_i(op: uint32, xt: uint32, xa: uint32, xb: uint32, c: uint32) -> uint32 {
    return op | ((xt & 31) << 21) | ((xa & 31) << 16) | ((xb & 31) << 11) | ((c & 3) << 8) | ((xa & 32) >> 3) | ((xb & 32) >> 4) | ((xt & 32) >> 5)
}

// XX4-form, 4 VSR operands
export function aop_xx4(op: uint32, xt: uint32, xa: uint32, xb: uint32, xc: uint32) -> uint32 {
    return op | ((xt & 31) << 21) | ((xa & 31) << 16) | ((xb & 31) << 11) | ((xc & 31) << 6) | ((xc & 32) >> 2) | ((xa & 32) >> 3) | ((xb & 32) >> 4) | ((xt & 32) >> 5)
}

// DQ-form, VSR register, register + offset operands
export function aop_dq(op: uint32, xt: uint32, a: uint32, b: uint32) -> uint32 {
    let dq = b >> 4
    return op | ((xt & 31) << 21) | ((a & 31) << 16) | ((dq & 4095) << 4) | ((xt & 32) >> 2)
}

// Z23-form, 3-register operands + CY field
export function aop_z23_i(op: uint32, d: uint32, a: uint32, b: uint32, c: uint32) -> uint32 {
    return op | ((d & 31) << 21) | ((a & 31) << 16) | ((b & 31) << 11) | ((c & 3) << 9)
}

// X-form, 3-register operands + EH field
export function aop_rrri(op: uint32, d: uint32, a: uint32, b: uint32, c: uint32) -> uint32 {
    return op | ((d & 31) << 21) | ((a & 31) << 16) | ((b & 31) << 11) | (c & 1)
}

export function lop_rrr(op: uint32, a: uint32, s: uint32, b: uint32) -> uint32 {
    return op | ((s & 31) << 21) | ((a & 31) << 16) | ((b & 31) << 11)
}

export function lop_irr(op: uint32, a: uint32, s: uint32, uimm: uint32) -> uint32 {
    return op | ((s & 31) << 21) | ((a & 31) << 16) | (uimm & 0xFFFF)
}

export function op_br(op: uint32, li: uint32, aa: uint32) -> uint32 {
    return op | (li & 0x03FFFFFC) | (aa << 1)
}

export function op_bc(op: uint32, bo: uint32, bi: uint32, bd: uint32, aa: uint32) -> uint32 {
    return op | ((bo & 0x1F) << 21) | ((bi & 0x1F) << 16) | (bd & 0xFFFC) | (aa << 1)
}

export function op_bcr(op: uint32, bo: uint32, bi: uint32) -> uint32 {
    return op | ((bo & 0x1F) << 21) | ((bi & 0x1F) << 16)
}

export function op_rlw(op: uint32, a: uint32, s: uint32, sh: uint32, mb: uint32, me: uint32) -> uint32 {
    return op | ((s & 31) << 21) | ((a & 31) << 16) | ((sh & 31) << 11) | ((mb & 31) << 6) | ((me & 31) << 1)
}

export function aop_extswsli(op: uint32, a: uint32, s: uint32, sh: uint32) -> uint32 {
    return op | ((a & 31) << 21) | ((s & 31) << 16) | ((sh & 31) << 11) | (((sh & 32) >> 5) << 1)
}

export function aop_isel(op: uint32, t: uint32, a: uint32, b: uint32, bc: uint32) -> uint32 {
    return op | ((t & 31) << 21) | ((a & 31) << 16) | ((b & 31) << 11) | ((bc & 0x1F) << 6)
}

// MD-form 2-register, 2 6-bit immediate operands
export function aop_md(op: uint32, a: uint32, s: uint32, sh: uint32, m: uint32) -> uint32 {
    return op | ((s & 31) << 21) | ((a & 31) << 16) | ((sh & 31) << 11) | (((sh & 32) >> 5) << 1) | ((m & 31) << 6) | (((m & 32) >> 5) << 5)
}

// MDS-form 3-register, 1 6-bit immediate operands. rsh argument is a register.
export function aop_mds(op: uint32, to: uint32, from: uint32, rsh: uint32, m: uint32) -> uint32 {
    return aop_md(op, to, from, rsh & 31, m)
}

export function aop_pfx_00_8_ls(r: uint32, ie: uint32) -> uint32 {
    return (1 << 26) | (0 << 24) | (0 << 23) | ((r & 1) << 20) | (ie & 0x3FFFF)
}

export function aop_pfx_10_mls(r: uint32, ie: uint32) -> uint32 {
    return (1 << 26) | (2 << 24) | (0 << 23) | ((r & 1) << 20) | (ie & 0x3FFFF)
}

// each rhs is OPVCC(_, _, _, _)
export const OP_ADD = (31 << 26) | (266 << 1) | (0 << 10) | 0

export const OP_ADDI = (14 << 26) | (0 << 1) | (0 << 10) | 0

export const OP_ADDIS = (15 << 26) | (0 << 1) | (0 << 10) | 0

export const OP_ANDI = (28 << 26) | (0 << 1) | (0 << 10) | 0

export const OP_EXTSB = (31 << 26) | (954 << 1) | (0 << 10) | 0

export const OP_EXTSH = (31 << 26) | (922 << 1) | (0 << 10) | 0

export const OP_EXTSW = (31 << 26) | (986 << 1) | (0 << 10) | 0

export const OP_ISEL = (31 << 26) | (15 << 1) | (0 << 10) | 0

export const OP_MCRF = (19 << 26) | (0 << 1) | (0 << 10) | 0

export const OP_MCRFS = (63 << 26) | (64 << 1) | (0 << 10) | 0

export const OP_MCRXR = (31 << 26) | (512 << 1) | (0 << 10) | 0

export const OP_MFCR = (31 << 26) | (19 << 1) | (0 << 10) | 0

export const OP_MFFS = (63 << 26) | (583 << 1) | (0 << 10) | 0

export const OP_MFSPR = (31 << 26) | (339 << 1) | (0 << 10) | 0

export const OP_MFSR = (31 << 26) | (595 << 1) | (0 << 10) | 0

export const OP_MFSRIN = (31 << 26) | (659 << 1) | (0 << 10) | 0

export const OP_MTCRF = (31 << 26) | (144 << 1) | (0 << 10) | 0

export const OP_MTFSF = (63 << 26) | (711 << 1) | (0 << 10) | 0

export const OP_MTFSFI = (63 << 26) | (134 << 1) | (0 << 10) | 0

export const OP_MTSPR = (31 << 26) | (467 << 1) | (0 << 10) | 0

export const OP_MTSR = (31 << 26) | (210 << 1) | (0 << 10) | 0

export const OP_MTSRIN = (31 << 26) | (242 << 1) | (0 << 10) | 0

export const OP_MULLW = (31 << 26) | (235 << 1) | (0 << 10) | 0

export const OP_MULLD = (31 << 26) | (233 << 1) | (0 << 10) | 0

export const OP_OR = (31 << 26) | (444 << 1) | (0 << 10) | 0

export const OP_ORI = (24 << 26) | (0 << 1) | (0 << 10) | 0

export const OP_ORIS = (25 << 26) | (0 << 1) | (0 << 10) | 0

export const OP_XORI = (26 << 26) | (0 << 1) | (0 << 10) | 0

export const OP_XORIS = (27 << 26) | (0 << 1) | (0 << 10) | 0

export const OP_RLWINM = (21 << 26) | (0 << 1) | (0 << 10) | 0

export const OP_RLWNM = (23 << 26) | (0 << 1) | (0 << 10) | 0

export const OP_SUBF = (31 << 26) | (40 << 1) | (0 << 10) | 0

export const OP_RLDIC = (30 << 26) | (4 << 1) | (0 << 10) | 0

export const OP_RLDICR = (30 << 26) | (2 << 1) | (0 << 10) | 0

export const OP_RLDICL = (30 << 26) | (0 << 1) | (0 << 10) | 0

export const OP_RLDCL = (30 << 26) | (8 << 1) | (0 << 10) | 0

export const OP_EXTSWSLI = (31 << 26) | (445 << 2)

export const OP_SETB = (31 << 26) | (128 << 1)

function pfxadd(rt: int16, ra: int16, r: uint32, imm32: int64) -> (uint32, uint32) {
    return (aop_pfx_10_mls(r, (imm32 >> 16) as uint32), aop_irr(14 << 26, rt as uint32, ra as uint32, imm32 as uint32))
}

function pfxload(a: obj::As, reg: int16, base: int16, r: uint32) -> (uint32, uint32) {
    when a is {
        AMOVH => {
            return (aop_pfx_10_mls(r, 0), aop_irr(42 << 26, reg as uint32, base as uint32, 0))
        }
        AMOVW => {
            return (aop_pfx_00_8_ls(r, 0), aop_irr(41 << 26, reg as uint32, base as uint32, 0))
        }
        AMOVD => {
            return (aop_pfx_00_8_ls(r, 0), aop_irr(57 << 26, reg as uint32, base as uint32, 0))
        }
        AMOVBZ | AMOVB => {
            return (aop_pfx_10_mls(r, 0), aop_irr(34 << 26, reg as uint32, base as uint32, 0))
        }
        AMOVHZ => {
            return (aop_pfx_10_mls(r, 0), aop_irr(40 << 26, reg as uint32, base as uint32, 0))
        }
        AMOVWZ => {
            return (aop_pfx_10_mls(r, 0), aop_irr(32 << 26, reg as uint32, base as uint32, 0))
        }
        AFMOVS => {
            return (aop_pfx_10_mls(r, 0), aop_irr(48 << 26, reg as uint32, base as uint32, 0))
        }
        AFMOVD => {
            return (aop_pfx_10_mls(r, 0), aop_irr(50 << 26, reg as uint32, base as uint32, 0))
        }
    }
    log::fatalf("Error no pfxload for %v\n", a)
    return (0, 0)
}

function pfxstore(a: obj::As, reg: int16, base: int16, r: uint32) -> (uint32, uint32) {
    when a is {
        AMOVD => {
            return (aop_pfx_00_8_ls(r, 0), aop_irr(61 << 26, reg as uint32, base as uint32, 0))
        }
        AMOVBZ | AMOVB => {
            return (aop_pfx_10_mls(r, 0), aop_irr(38 << 26, reg as uint32, base as uint32, 0))
        }
        AMOVHZ | AMOVH => {
            return (aop_pfx_10_mls(r, 0), aop_irr(44 << 26, reg as uint32, base as uint32, 0))
        }
        AMOVWZ | AMOVW => {
            return (aop_pfx_10_mls(r, 0), aop_irr(36 << 26, reg as uint32, base as uint32, 0))
        }
        AFMOVS => {
            return (aop_pfx_10_mls(r, 0), aop_irr(52 << 26, reg as uint32, base as uint32, 0))
        }
        AFMOVD => {
            return (aop_pfx_10_mls(r, 0), aop_irr(54 << 26, reg as uint32, base as uint32, 0))
        }
    }
    log::fatalf("Error no pfxstore for %v\n", a)
    return (0, 0)
}

function oclass(a: &obj::Addr) -> integer {
    return (a.class as integer) - 1
}

export const D_FORM = 0

export const DS_FORM = 1

// This function determines when a non-indexed load or store is D or
// DS form for use in finding the size of the offset field in the instruction.
// The size is needed when setting the offset value in the instruction
// and when generating relocation for that field.
// DS form instructions include: ld, ldu, lwa, std, stdu.  All other
// loads and stores with an offset field are D form.  This function should
// only be called with the same opcodes as are handled by opstore and opload.
function (mutable c: &Ctxt9).opform(insn: uint32) -> integer {
    when insn is {
        opvcc(58, 0, 0, 0) | opvcc(58, 0, 0, 1) | opvcc(58, 0, 0, 0) | (1 << 1) | opvcc(62, 0, 0, 0) | opvcc(62, 0, 0, 1) => {
            return DS_FORM
        }
        OP_ADDI | opvcc(32, 0, 0, 0) | opvcc(33, 0, 0, 0) | opvcc(34, 0, 0, 0) | opvcc(35, 0, 0, 0) | opvcc(40, 0, 0, 0) | opvcc(41, 0, 0, 0) | opvcc(42, 0, 0, 0) | opvcc(43, 0, 0, 0) | opvcc(46, 0, 0, 0) | opvcc(48, 0, 0, 0) | opvcc(49, 0, 0, 0) | opvcc(50, 0, 0, 0) | opvcc(51, 0, 0, 0) | opvcc(36, 0, 0, 0) | opvcc(37, 0, 0, 0) | opvcc(38, 0, 0, 0) | opvcc(39, 0, 0, 0) | opvcc(44, 0, 0, 0) | opvcc(45, 0, 0, 0) | opvcc(47, 0, 0, 0) | opvcc(52, 0, 0, 0) | opvcc(53, 0, 0, 0) | opvcc(54, 0, 0, 0) | opvcc(55, 0, 0, 0) => {
            return D_FORM
        }
        _ => {
            c.ctxt.diag("bad insn in loadform: %x", insn)
        }
    }
    return 0
}

// Encode instructions and create relocation for accessing s+d according to the
// instruction op with source or destination (as appropriate) register reg.
// The caller must call c.cursym.AddRel(c.ctxt, rel) when finished editing rel.
function (mutable c: &Ctxt9).symbol_access(s: &obj::LSym, d: int64, reg: int16, op: uint32, reuse: boolean) -> (uint32, uint32, obj::Reloc) {
    let mutable o1: uint32 = 0
    let mutable o2: uint32 = 0
    let mutable rel = obj::Reloc {}
    if c.ctxt.headtype == objabi::HAIX {
        c.ctxt.diag("symbolAccess called for %s", s.name)
    }
    let mutable base: uint32 = 0
    let form = c.opform(op)
    if c.ctxt.flag_shared {
        base = REG_R2
    } else {
        base = REG_R0
    }
    if not reuse {
        o1 = aop_irr(OP_ADDIS, REGTMP, base, 0)
        o2 = aop_irr(op, reg as uint32, REGTMP, 0)
    } else {
        o1 = aop_irr(OP_ADDIS, reg as uint32, base, 0)
        o2 = aop_irr(op, reg as uint32, reg as uint32, 0)
    }
    let mutable typ: objabi::RelocType = 0
    if c.ctxt.flag_shared {
        when form is {
            D_FORM => {
                typ = objabi::R_ADDRPOWER_TOCREL
            }
            DS_FORM => {
                typ = objabi::R_ADDRPOWER_TOCREL_DS
            }
        }
    } else {
        when form is {
            D_FORM => {
                typ = objabi::R_ADDRPOWER
            }
            DS_FORM => {
                typ = objabi::R_ADDRPOWER_DS
            }
        }
    }
    rel = obj::Reloc { type: typ, off: c.pc as int32, siz: 8, sym: s, add: d }
    return (o1, o2, rel)
}

// Determine the mask begin (mb) and mask end (me) values
// for a valid word rotate mask. A valid 32 bit mask is of
// the form 1+0*1+ or 0*1+0*.
// Note, me is inclusive.
function decode_mask32(mask: uint32) -> (uint32, uint32, boolean) {
    let mutable mb: uint32 = 0
    let mutable me: uint32 = 0
    mb = bits::leading_zeros32(mask) as uint32
    me = (32 - bits::trailing_zeros32(mask)) as uint32
    let mbn = bits::leading_zeros32(~mask) as uint32
    let men = (32 - bits::trailing_zeros32(~mask)) as uint32
    if mb == 0 and me == 32 {
        (mb, me) = (men, mbn)
    }
    let v = mask
    let vp = (v & -v) + v
    let vn = ~v
    let vpn = (vn & -vn) + vn
    return (mb, (me - 1) & 31, (v & vp == 0 or vn & vpn == 0) and v != 0)
}

// Decompose a mask of contiguous bits into a begin (mb) and
// end (me) value.
// 64b mask values cannot wrap on any valid PPC64 instruction.
// Only masks of the form 0*1+0* are valid.
// Note, me is inclusive.
function decode_mask64(mask: int64) -> (uint32, uint32, boolean) {
    let mutable mb: uint32 = 0
    let mutable me: uint32 = 0
    let mutable valid: boolean = false
    let m = mask as uint64
    mb = bits::leading_zeros64(m) as uint32
    me = (64 - bits::trailing_zeros64(m)) as uint32
    valid = ((m & -m) + m) & m == 0 and m != 0
    return (mb, (me - 1) & 63, valid)
}

// Load the lower 16 bits of a constant into register r.
function loadl16(r: integer, d: int64) -> uint32 {
    let v = d as uint16
    if v == 0 {
        return NOP
    }
    return lop_irr(OP_ORI, r as uint32, r as uint32, v as uint32)
}

// Load the upper 16 bits of a 32b constant into register r.
function loadu32(r: integer, d: int64) -> uint32 {
    let v = (d >> 16) as int32
    if isuint32(d as uint64) {
        return lop_irr(OP_ORIS, r as uint32, REGZERO, v as uint32)
    }
    return aop_irr(OP_ADDIS, r as uint32, REGZERO, v as uint32)
}

function high16adjusted(d: int32) -> uint16 {
    if d & 0x8000 != 0 {
        return ((d >> 16) + 1) as uint16
    }
    return (d >> 16) as uint16
}

function asmout(mutable c: &Ctxt9, mutable p: &obj::Prog, o: &Optab, mutable out: &[uint32; 5]) {
    let mutable o1 = 0 as uint32
    let mutable o2 = 0 as uint32
    let mutable o3 = 0 as uint32
    let mutable o4 = 0 as uint32
    let mutable o5 = 0 as uint32
    when o.type_ is {
        0 => {
            break
        }
        2 => {
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            o1 = aop_rrr(c.oprrr(p.as), p.to.reg as uint32, r as uint32, p.from.reg as uint32)
        }
        3 => {
            let d = c.vregoff(&p.from)
            let v = d as int32
            let r = p.from.reg as integer
            if R0ISZERO != 0 and p.to.reg == 0 and (r != 0 or v != 0) {
                c.ctxt.diag("literal operation on R0\n%v", p)
            }
            if d as int16 as int64 == d {
                o1 = aop_irr(OP_ADDI as uint32, p.to.reg as uint32, r as uint32, v as uint32)
            } else {
                if d as uint16 as int64 != d or (r != 0 and r != REGZERO) {
                    c.ctxt.diag("Rule expects a uint16 constant load. got:\n%v", p)
                }
                o1 = lop_irr(OP_ORI as uint32, p.to.reg as uint32, 0 as uint32, v as uint32)
            }
        }
        4 => {
            let v = c.regoff(&p.from)
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            if R0ISZERO != 0 and p.to.reg == 0 {
                c.ctxt.diag("literal operation on R0\n%v", p)
            }
            if v as int16 as int32 != v {
                log::fatalf("mishandled instruction %v", p)
            }
            o1 = aop_irr(c.opirr(p.as), p.to.reg as uint32, r as uint32, v as uint32)
        }
        5 => {
            o1 = c.oprrr(p.as)
        }
        6 => {
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            when p.as is {
                AROTL => {
                    o1 = aop_md(OP_RLDCL, p.to.reg as uint32, r as uint32, p.from.reg as uint32, 0 as uint32)
                }
                AROTLW => {
                    o1 = op_rlw(OP_RLWNM, p.to.reg as uint32, r as uint32, p.from.reg as uint32, 0, 31)
                }
                _ => {
                    if p.as == AOR and p.from.type == obj::TYPE_CONST and p.from.offset == 0 {
                        o1 = lop_irr(OP_ORI, p.to.reg as uint32, r as uint32, 0)
                    } else {
                        o1 = lop_rrr(c.oprrr(p.as), p.to.reg as uint32, r as uint32, p.from.reg as uint32)
                    }
                }
            }
        }
        7 => {
            let r = p.to.reg as integer
            let v = c.regoff(&p.to)
            if v as int16 as int32 != v {
                log::fatalf("mishandled instruction %v", p)
            }
            let inst = c.opstore(p.as)
            if c.opform(inst) == DS_FORM and v & 0x3 != 0 {
                log::fatalf("invalid offset for DS form load/store %v", p)
            }
            o1 = aop_irr(inst, p.from.reg as uint32, r as uint32, v as uint32)
        }
        8 => {
            let r = p.from.reg as integer
            let v = c.regoff(&p.from)
            if v as int16 as int32 != v {
                log::fatalf("mishandled instruction %v", p)
            }
            let inst = c.opload(p.as)
            if c.opform(inst) == DS_FORM and v & 0x3 != 0 {
                log::fatalf("invalid offset for DS form load/store %v", p)
            }
            o1 = aop_irr(inst, p.to.reg as uint32, r as uint32, v as uint32)
            o2 = lop_rrr(OP_EXTSB, p.to.reg as uint32, p.to.reg as uint32, 0)
        }
        9 => {
            let sh = (p.rest_args[0].addr.offset as uint32) & 0x3F
            let mb = (p.rest_args[1].addr.offset as uint32) & 0x3F
            o1 = aop_rrr(c.opirr(p.as), p.from.reg as uint32, p.to.reg as uint32, sh & 0x1F)
            o1 |= (sh & 0x20) >> 4
            o1 |= (mb & 0x1F) << 6
            o1 |= mb & 0x20
        }
        10 => {
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            o1 = aop_rrr(c.oprrr(p.as), p.to.reg as uint32, p.from.reg as uint32, r as uint32)
        }
        11 => {
            let mutable v = 0 as int32
            if p.to.target() != nil {
                v = (p.to.target().pc - p.pc) as int32
                if v & 0o3 != 0 {
                    c.ctxt.diag("odd branch target address\n%v", p)
                    v &= ~0o3
                }
                if v < -(1 << 25) or v >= 1 << 24 {
                    c.ctxt.diag("branch too far\n%v", p)
                }
            }
            o1 = op_br(c.opirr(p.as), v as uint32, 0)
            if p.to.sym != nil {
                v += p.to.offset as int32
                if v & 0o3 != 0 {
                    c.ctxt.diag("odd branch target address\n%v", p)
                    v &= ~0o3
                }
                c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_CALLPOWER, off: c.pc as int32, siz: 4, sym: p.to.sym, add: v as int64 })
            }
            o2 = NOP
        }
        13 => {
            if p.from.type == obj::TYPE_CONST {
                o1 = lop_irr(OP_ADDI, REGZERO, p.to.reg as uint32, 0)
                break
            }
            if p.to.type == obj::TYPE_CONST {
                c.ctxt.diag("cannot move into constant 0\n%v", p)
            }
            when p.as is {
                AMOVB => {
                    o1 = lop_rrr(OP_EXTSB, p.to.reg as uint32, p.from.reg as uint32, 0)
                }
                AMOVBZ => {
                    o1 = op_rlw(OP_RLWINM, p.to.reg as uint32, p.from.reg as uint32, 0, 24, 31)
                }
                AMOVH => {
                    o1 = lop_rrr(OP_EXTSH, p.to.reg as uint32, p.from.reg as uint32, 0)
                }
                AMOVHZ => {
                    o1 = op_rlw(OP_RLWINM, p.to.reg as uint32, p.from.reg as uint32, 0, 16, 31)
                }
                AMOVW => {
                    o1 = lop_rrr(OP_EXTSW, p.to.reg as uint32, p.from.reg as uint32, 0)
                }
                AMOVWZ => {
                    o1 = op_rlw(OP_RLDIC, p.to.reg as uint32, p.from.reg as uint32, 0, 0, 0) | (1 << 5)
                }
                AMOVD => {
                    o1 = lop_rrr(OP_OR, p.to.reg as uint32, p.from.reg as uint32, p.from.reg as uint32)
                }
                _ => {
                    c.ctxt.diag("internal: bad register move/truncation\n%v", p)
                }
            }
        }
        14 => {
            let mutable r = p.reg as uint32
            if r == 0 {
                r = p.to.reg as uint32
            }
            let d = c.vregoff(p.get_from3())
            when p.as is {
                ARLDCL | ARLDCLCC => {
                    let (mb, me, valid) = decode_mask64(d)
                    if me != 63 or not valid {
                        c.ctxt.diag("invalid mask for rotate: %x (end != bit 63)\n%v", d as uint64, p)
                    }
                    o1 = aop_mds(c.oprrr(p.as), p.to.reg as uint32, r, p.from.reg as uint32, mb)
                }
                ARLDCR | ARLDCRCC => {
                    let (mb, me, valid) = decode_mask64(d)
                    if mb != 0 or not valid {
                        c.ctxt.diag("invalid mask for rotate: %x (start != 0)\n%v", d as uint64, p)
                    }
                    o1 = aop_mds(c.oprrr(p.as), p.to.reg as uint32, r, p.from.reg as uint32, me)
                }
                ARLDICR | ARLDICRCC => {
                    let me = d as uint32
                    let sh = c.regoff(&p.from)
                    if me < 0 or me > 63 or sh > 63 {
                        c.ctxt.diag("Invalid me or sh for RLDICR: %x %x\n%v", d as integer, sh, p)
                    }
                    o1 = aop_md(c.oprrr(p.as), p.to.reg as uint32, r, sh as uint32, me)
                }
                ARLDICL | ARLDICLCC | ARLDIC | ARLDICCC => {
                    let mb = d as uint32
                    let sh = c.regoff(&p.from)
                    if mb < 0 or mb > 63 or sh > 63 {
                        c.ctxt.diag("Invalid mb or sh for RLDIC, RLDICL: %x %x\n%v", mb, sh, p)
                    }
                    o1 = aop_md(c.oprrr(p.as), p.to.reg as uint32, r, sh as uint32, mb)
                }
                ACLRLSLDI => {
                    let n = d as int32
                    let b = c.regoff(&p.from)
                    if n > b or b > 63 {
                        c.ctxt.diag("Invalid n or b for CLRLSLDI: %x %x\n%v", n, b, p)
                    }
                    o1 = aop_md(OP_RLDIC, p.to.reg as uint32, r, n as uint32, (b as uint32) - (n as uint32))
                }
                _ => {
                    c.ctxt.diag("unexpected op in rldc case\n%v", p)
                }
            }
        }
        16 => {
            let mutable a = 0
            let mutable r = p.reg as integer
            if p.from.type == obj::TYPE_CONST {
                a = c.regoff(&p.from) as integer
            } else if p.from.type == obj::TYPE_REG {
                if r != 0 {
                    c.ctxt.diag("unexpected register setting for branch with CR: %d\n", r)
                }
                when p.from.reg is {
                    REG_CR0 => {
                        r = BI_CR0
                    }
                    REG_CR1 => {
                        r = BI_CR1
                    }
                    REG_CR2 => {
                        r = BI_CR2
                    }
                    REG_CR3 => {
                        r = BI_CR3
                    }
                    REG_CR4 => {
                        r = BI_CR4
                    }
                    REG_CR5 => {
                        r = BI_CR5
                    }
                    REG_CR6 => {
                        r = BI_CR6
                    }
                    REG_CR7 => {
                        r = BI_CR7
                    }
                    _ => {
                        c.ctxt.diag("unrecognized register: expecting CR\n")
                    }
                }
            }
            let mutable v = 0 as int32
            if p.to.target() != nil {
                v = (p.to.target().pc - p.pc) as int32
            }
            if v & 0o3 != 0 {
                c.ctxt.diag("odd branch target address\n%v", p)
                v &= ~0o3
            }
            if v < -(1 << 16) or v >= 1 << 15 {
                c.ctxt.diag("branch too far\n%v", p)
            }
            o1 = op_bc(c.opirr(p.as), a as uint32, r as uint32, v as uint32, 0)
        }
        17 => {
            let mutable bo: int32 = 0
            let mutable bi = p.reg as integer
            if p.from.reg == REG_CR {
                c.ctxt.diag("unrecognized register: expected CR0-CR7\n")
            }
            bi = ((p.from.reg & 0x7) as integer) * 4
            bo = BO_BCR
            when p.as is {
                ABLT => {
                    bi += BI_LT
                }
                ABGT => {
                    bi += BI_GT
                }
                ABEQ => {
                    bi += BI_EQ
                }
                ABNE => {
                    bo = BO_NOTBCR
                    bi += BI_EQ
                }
                ABLE => {
                    bo = BO_NOTBCR
                    bi += BI_GT
                }
                ABGE => {
                    bo = BO_NOTBCR
                    bi += BI_LT
                }
                ABVS => {
                    bi += BI_FU
                }
                ABVC => {
                    bo = BO_NOTBCR
                    bi += BI_FU
                }
                _ => {
                    c.ctxt.diag("unexpected instruction: expecting BGT, BEQ, BNE, BLE, BGE, BVS, BVC \n%v", p)
                }
            }
            if oclass(&p.to) == C_LR {
                o1 = opvcc(19, 16, 0, 0)
            } else {
                c.ctxt.diag("bad optab entry (17): %d\n%v", p.to.class, p)
            }
            o1 = op_bcr(o1, bo as uint32, bi as uint32)
        }
        18 => {
            let mutable v: int32 = 0
            let mutable bh: uint32 = 0
            if p.as == ABC or p.as == ABCL {
                v = c.regoff(&p.from) & 31
            } else {
                v = 20
            }
            let mutable r = p.reg as integer
            if r == 0 {
                r = 0
            }
            when oclass(&p.to) is {
                C_CTR => {
                    o1 = opvcc(19, 528, 0, 0)
                }
                C_LR => {
                    o1 = opvcc(19, 16, 0, 0)
                }
                _ => {
                    c.ctxt.diag("bad optab entry (18): %d\n%v", p.to.class, p)
                    v = 0
                }
            }
            if p.from3_type() != obj::TYPE_NONE {
                bh = p.get_from3().offset as uint32
                if bh == 2 or bh > 3 {
                    log::fatalf("BH must be 0,1,3 for %v", p)
                }
                o1 |= bh << 11
            }
            if p.as == ABL or p.as == ABCL {
                o1 |= 1
            }
            o1 = op_bcr(o1, v as uint32, r as uint32)
        }
        19 => {
            let d = c.vregoff(&p.from)
            if o.ispfx {
                (o1, o2) = pfxadd(p.to.reg, REG_R0, PFX_R_ABS, d)
            } else {
                o1 = loadu32(p.to.reg as integer, d)
                o2 = lop_irr(OP_ORI, p.to.reg as uint32, p.to.reg as uint32, d as int32 as uint32)
            }
        }
        20 => {
            let v = c.regoff(&p.from)
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            o1 = aop_irr(c.opirr(p.as), p.to.reg as uint32, r as uint32, v as uint32)
        }
        21 => {
            let mutable opu: uint32 = 0
            let mutable opl: uint32 = 0
            let mutable r = p.reg as uint32
            if r == 0 {
                r = p.to.reg as uint32
            }
            when p.as is {
                AOR => {
                    (opu, opl) = (OP_ORIS, OP_ORI)
                }
                AXOR => {
                    (opu, opl) = (OP_XORIS, OP_XORI)
                }
                _ => {
                    c.ctxt.diag("unhandled opcode.\n%v", p)
                }
            }
            o1 = lop_irr(opu, p.to.reg as uint32, r, (p.from.offset >> 16) as uint32)
            o2 = lop_irr(opl, p.to.reg as uint32, p.to.reg as uint32, (p.from.offset as uint32) & 0xFFFF)
        }
        22 => {
            if p.to.reg == REGTMP or p.reg == REGTMP {
                c.ctxt.diag("can't synthesize large constant\n%v", p)
            }
            let d = c.vregoff(&p.from)
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            if p.from.sym != nil {
                c.ctxt.diag("%v is not supported", p)
            }
            if o.ispfx {
                (o1, o2) = pfxadd(p.to.reg, r as int16, PFX_R_ABS, d)
            } else if o.size == 8 {
                o1 = lop_irr(OP_ORI, REGTMP, REGZERO, d as int32 as uint32)
                o2 = aop_rrr(c.oprrr(p.as), p.to.reg as uint32, REGTMP, r as uint32)
            } else if o.size == 12 {
                o1 = loadu32(REGTMP, d)
                o2 = loadl16(REGTMP, d)
                o3 = aop_rrr(c.oprrr(p.as), p.to.reg as uint32, REGTMP, r as uint32)
            } else {
                o1 = lop_irr(OP_ADDIS, REGZERO, REGTMP, (d >> 32) as uint32)
                o2 = loadl16(REGTMP, d >> 16)
                o3 = aop_md(OP_RLDICR, REGTMP, REGTMP, 16, 63 - 16)
                o4 = loadl16(REGTMP, d as uint16 as int64)
                o5 = aop_rrr(c.oprrr(p.as), p.to.reg as uint32, REGTMP, r as uint32)
            }
        }
        23 => {
            if p.to.reg == REGTMP or p.reg == REGTMP {
                c.ctxt.diag("can't synthesize large constant\n%v", p)
            }
            let d = c.vregoff(&p.from)
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            if o.size == 8 {
                o1 = lop_irr(OP_ADDI, REGZERO, REGTMP, d as int32 as uint32)
                o2 = lop_rrr(c.oprrr(p.as), p.to.reg as uint32, REGTMP, r as uint32)
            } else {
                o1 = loadu32(REGTMP, d)
                o2 = loadl16(REGTMP, d)
                o3 = lop_rrr(c.oprrr(p.as), p.to.reg as uint32, REGTMP, r as uint32)
            }
            if p.from.sym != nil {
                c.ctxt.diag("%v is not supported", p)
            }
        }
        24 => {
            o1 = aop_xx3_i(c.oprrr(AXXLXOR), p.to.reg as uint32, p.to.reg as uint32, p.to.reg as uint32, 0 as uint32)
            if o.size == 8 {
                o2 = aop_rrr(c.oprrr(AFNEG), p.to.reg as uint32, 0, p.to.reg as uint32)
            }
        }
        25 => {
            let mutable v = c.regoff(&p.from)
            if v < 0 {
                v = 0
            } else if v > 63 {
                v = 63
            }
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            let mutable a: integer = 0
            let mutable op = 0 as uint32
            when p.as is {
                ASLD | ASLDCC => {
                    a = (63 - v) as integer
                    op = OP_RLDICR
                }
                ASRD | ASRDCC => {
                    a = v as integer
                    v = 64 - v
                    op = OP_RLDICL
                }
                AROTL => {
                    a = 0 as integer
                    op = OP_RLDICL
                }
                AEXTSWSLI | AEXTSWSLICC => {
                    a = v as integer
                }
                _ => {
                    c.ctxt.diag("unexpected op in sldi case\n%v", p)
                    a = 0
                    o1 = 0
                }
            }
            if p.as == AEXTSWSLI or p.as == AEXTSWSLICC {
                o1 = aop_extswsli(OP_EXTSWSLI, r as uint32, p.to.reg as uint32, v as uint32)
            } else {
                o1 = aop_md(op, p.to.reg as uint32, r as uint32, v as uint32, a as uint32)
            }
            if p.as == ASLDCC or p.as == ASRDCC or p.as == AEXTSWSLICC {
                o1 |= 1
            }
        }
        26 => {
            let v = c.vregoff(&p.from)
            let r = p.from.reg as integer
            let mutable rel: &obj::Reloc = nil
            when p.from.name is {
                obj::NAME_EXTERN | obj::NAME_STATIC => {
                    let mutable rel1 = obj::Reloc {}
                    (o1, o2, rel1) = c.symbol_access(p.from.sym, v, p.to.reg, OP_ADDI, true)
                    rel = &rel1
                }
                _ => {
                    o1 = aop_irr(OP_ADDIS, p.to.reg as uint32, r as uint32, high16adjusted(v as int32) as uint32)
                    o2 = aop_irr(OP_ADDI, p.to.reg as uint32, p.to.reg as uint32, v as uint32)
                }
            }
            if o.ispfx {
                if rel == nil {
                    (o1, o2) = pfxadd(p.to.reg, r as int16, PFX_R_ABS, v)
                } else {
                    (o1, o2) = pfxadd(p.to.reg, REG_R0, PFX_R_PCREL, 0)
                    rel.type = objabi::R_ADDRPOWER_PCREL34
                }
            }
            if rel != nil {
                c.cursym.add_rel(c.ctxt, *rel)
            }
        }
        27 => {
            let v = c.regoff(p.get_from3())
            let r = p.from.reg as integer
            o1 = aop_irr(c.opirr(p.as), p.to.reg as uint32, r as uint32, v as uint32)
        }
        28 => {
            if p.to.reg == REGTMP or p.from.reg == REGTMP {
                c.ctxt.diag("can't synthesize large constant\n%v", p)
            }
            let v = c.vregoff(p.get_from3())
            o1 = aop_irr(OP_ADDIS, REGTMP, REGZERO, (v as uint32) >> 16)
            o2 = loadl16(REGTMP, v)
            o3 = aop_rrr(c.oprrr(p.as), p.to.reg as uint32, p.from.reg as uint32, REGTMP)
            if p.from.sym != nil {
                c.ctxt.diag("%v is not supported", p)
            }
        }
        29 => {
            let sh = c.regoff(&p.from) as uint32
            let d = c.vregoff(p.get_from3())
            let (mb, me, valid) = decode_mask64(d)
            let mutable a: uint32 = 0
            when p.as is {
                ARLDC | ARLDCCC => {
                    a = mb
                    if me != 63 - sh or not valid {
                        c.ctxt.diag("invalid mask for shift: %016x (mb=%d,me=%d) (shift %d)\n%v", d as uint64, mb, me, sh, p)
                    }
                }
                ARLDCL | ARLDCLCC => {
                    a = mb
                    if mb != 63 or not valid {
                        c.ctxt.diag("invalid mask for shift: %016x (mb=%d,me=%d) (shift %d)\n%v", d as uint64, mb, me, sh, p)
                    }
                }
                ARLDCR | ARLDCRCC => {
                    a = me
                    if mb != 0 or not valid {
                        c.ctxt.diag("invalid mask for shift: %016x (mb=%d,me=%d) (shift %d)\n%v", d as uint64, mb, me, sh, p)
                    }
                }
                _ => {
                    c.ctxt.diag("unexpected op in rldic case\n%v", p)
                }
            }
            o1 = aop_md(c.opirr(p.as), p.to.reg as uint32, p.reg as uint32, sh, a)
        }
        30 => {
            let sh = c.regoff(&p.from) as uint32
            let d = c.vregoff(p.get_from3())
            when p.as is {
                ARLDMI | ARLDMICC => {
                    let (mb, me, valid) = decode_mask64(d)
                    if me != 63 - sh or not valid {
                        c.ctxt.diag("invalid mask for shift: %x %x (shift %d)\n%v", d as uint64, me, sh, p)
                    }
                    o1 = aop_md(c.opirr(p.as), p.to.reg as uint32, p.reg as uint32, sh, mb)
                }
                ARLDIMI | ARLDIMICC => {
                    o1 = aop_md(c.opirr(p.as), p.to.reg as uint32, p.reg as uint32, sh, d as uint32)
                }
            }
        }
        31 => {
            let d = c.vregoff(&p.from)
            if c.ctxt.arch.arch.byte_order == binary::big_endian {
                o1 = (d >> 32) as uint32
                o2 = d as uint32
            } else {
                o1 = d as uint32
                o2 = (d >> 32) as uint32
            }
            if p.from.sym != nil {
                c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_ADDR, off: c.pc as int32, siz: 8, sym: p.from.sym, add: p.from.offset })
                o2 = 0
                o1 = o2
            }
        }
        32 => {
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            o1 = aop_rrr(c.oprrr(p.as), p.to.reg as uint32, r as uint32, 0) | (((p.from.reg as uint32) & 31) << 6)
        }
        33 => {
            let mutable r = p.from.reg as integer
            if oclass(&p.from) == C_NONE {
                r = p.to.reg as integer
            }
            o1 = aop_rrr(c.oprrr(p.as), p.to.reg as uint32, 0, r as uint32)
        }
        34 => {
            o1 = aop_rrr(c.oprrr(p.as), p.to.reg as uint32, p.from.reg as uint32, p.reg as uint32) | (((p.get_from3().reg as uint32) & 31) << 6)
        }
        35 => {
            let v = c.regoff(&p.to)
            let r = p.to.reg as integer
            if o.ispfx {
                (o1, o2) = pfxstore(p.as, p.from.reg, r as int16, PFX_R_ABS)
                o1 |= ((v >> 16) & 0x3FFFF) as uint32
                o2 |= (v & 0xFFFF) as uint32
            } else {
                let inst = c.opstore(p.as)
                if c.opform(inst) == DS_FORM and v & 0x3 != 0 {
                    log::fatalf("invalid offset for DS form load/store %v", p)
                }
                o1 = aop_irr(OP_ADDIS, REGTMP, r as uint32, high16adjusted(v) as uint32)
                o2 = aop_irr(inst, p.from.reg as uint32, REGTMP, v as uint32)
            }
        }
        36 => {
            let v = c.regoff(&p.from)
            let r = p.from.reg as integer
            if o.ispfx {
                (o1, o2) = pfxload(p.as, p.to.reg, r as int16, PFX_R_ABS)
                o1 |= ((v >> 16) & 0x3FFFF) as uint32
                o2 |= (v & 0xFFFF) as uint32
            } else {
                if o.a6 == C_REG {
                    o1 = aop_irr(OP_ADDIS, p.to.reg as uint32, r as uint32, high16adjusted(v) as uint32)
                    o2 = aop_irr(c.opload(p.as), p.to.reg as uint32, p.to.reg as uint32, v as uint32)
                } else {
                    o1 = aop_irr(OP_ADDIS, REGTMP as uint32, r as uint32, high16adjusted(v) as uint32)
                    o2 = aop_irr(c.opload(p.as), p.to.reg as uint32, REGTMP as uint32, v as uint32)
                }
            }
            o3 = lop_rrr(OP_EXTSB, p.to.reg as uint32, p.to.reg as uint32, 0)
        }
        40 => {
            o1 = c.regoff(&p.from) as uint32
        }
        41 => {
            if p.to.type == obj::TYPE_MEM and p.to.index == 0 and p.to.offset != 0 {
                c.ctxt.diag("Invalid addressing mode used in index type instruction: %v", p.as)
            }
            o1 = aop_rrr(c.opirr(p.as), p.from.reg as uint32, p.to.reg as uint32, 0) | (((c.regoff(p.get_from3()) as uint32) & 0x7F) << 11)
        }
        42 => {
            if p.from.type == obj::TYPE_MEM and p.from.index == 0 and p.from.offset != 0 {
                c.ctxt.diag("Invalid addressing mode used in index type instruction: %v", p.as)
            }
            o1 = aop_rrr(c.opirr(p.as), p.to.reg as uint32, p.from.reg as uint32, 0) | (((c.regoff(p.get_from3()) as uint32) & 0x7F) << 11)
        }
        43 => {
            if p.to.type == obj::TYPE_NONE {
                o1 = aop_rrr(c.oprrr(p.as), 0, p.from.index as uint32, p.from.reg as uint32)
            } else {
                let th = c.regoff(&p.to)
                o1 = aop_rrr(c.oprrr(p.as), th as uint32, p.from.index as uint32, p.from.reg as uint32)
            }
        }
        44 => {
            o1 = aop_rrr(c.opstorex(p.as), p.from.reg as uint32, p.to.index as uint32, p.to.reg as uint32)
        }
        45 => {
            when p.as is {
                ALBAR | ALHAR | ALWAR | ALDAR => {
                    if p.from3_type() != obj::TYPE_NONE {
                        let eh = c.regoff(p.get_from3()) as integer
                        if eh > 1 {
                            c.ctxt.diag("illegal EH field\n%v", p)
                        }
                        o1 = aop_rrri(c.oploadx(p.as), p.to.reg as uint32, p.from.index as uint32, p.from.reg as uint32, eh as uint32)
                    } else {
                        o1 = aop_rrr(c.oploadx(p.as), p.to.reg as uint32, p.from.index as uint32, p.from.reg as uint32)
                    }
                }
                _ => {
                    o1 = aop_rrr(c.oploadx(p.as), p.to.reg as uint32, p.from.index as uint32, p.from.reg as uint32)
                }
            }
        }
        46 => {
            o1 = c.oprrr(p.as)
        }
        47 => {
            let mutable r = p.from.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            o1 = aop_rrr(c.oprrr(p.as), p.to.reg as uint32, r as uint32, 0)
        }
        48 => {
            let mutable r = p.from.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            o1 = lop_rrr(c.oprrr(p.as), p.to.reg as uint32, r as uint32, 0)
        }
        49 => {
            if p.from.type != obj::TYPE_REG {
                let v = c.regoff(&p.from) & 1
                o1 = aop_rrr(c.oprrr(p.as), 0, 0, p.to.reg as uint32) | ((v as uint32) << 21)
            } else {
                o1 = aop_rrr(c.oprrr(p.as), 0, 0, p.from.reg as uint32)
            }
        }
        50 => {
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            let v = c.oprrr(p.as)
            let t = v & ((1 << 10) | 1)
            o1 = aop_rrr(v & ~t, REGTMP, r as uint32, p.from.reg as uint32)
            o2 = aop_rrr(OP_MULLW, REGTMP, REGTMP, p.from.reg as uint32)
            o3 = aop_rrr(OP_SUBF | t, p.to.reg as uint32, REGTMP, r as uint32)
            if p.as == AREMU {
                o4 = o3
                o3 = op_rlw(OP_RLDIC, REGTMP, REGTMP, 0, 0, 0) | (1 << 5)
            }
        }
        51 => {
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            let v = c.oprrr(p.as)
            let t = v & ((1 << 10) | 1)
            o1 = aop_rrr(v & ~t, REGTMP, r as uint32, p.from.reg as uint32)
            o2 = aop_rrr(OP_MULLD, REGTMP, REGTMP, p.from.reg as uint32)
            o3 = aop_rrr(OP_SUBF | t, p.to.reg as uint32, REGTMP, r as uint32)
        }
        52 => {
            let v = c.regoff(&p.from) & 31
            o1 = aop_rrr(c.oprrr(p.as), v as uint32, 0, 0)
        }
        53 => {
            o1 = aop_rrr(OP_MFFS, p.to.reg as uint32, 0, 0)
        }
        55 => {
            o1 = aop_rrr(c.oprrr(p.as), p.to.reg as uint32, 0, p.from.reg as uint32)
        }
        56 => {
            let v = c.regoff(&p.from)
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            o1 = aop_rrr(c.opirr(p.as), r as uint32, p.to.reg as uint32, (v as uint32) & 31)
            if (p.as == ASRAD or p.as == ASRADCC) and v & 0x20 != 0 {
                o1 |= 1 << 1
            }
        }
        57 => {
            let mutable v = c.regoff(&p.from)
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            if v < 0 {
                v = 0
            } else if v > 32 {
                v = 32
            }
            let mutable mask: [uint8; 2] = ([byte; 2])::zero()
            when p.as is {
                AROTLW => {
                    (mask[0], mask[1]) = (0, 31)
                }
                ASRW | ASRWCC => {
                    (mask[0], mask[1]) = (v as uint8, 31)
                    v = 32 - v
                }
                _ => {
                    (mask[0], mask[1]) = (0, (31 - v) as uint8)
                }
            }
            o1 = op_rlw(OP_RLWINM, p.to.reg as uint32, r as uint32, v as uint32, mask[0] as uint32, mask[1] as uint32)
            if p.as == ASLWCC or p.as == ASRWCC {
                o1 |= 1
            }
        }
        58 => {
            let v = c.regoff(&p.from)
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            o1 = lop_irr(c.opirr(p.as), p.to.reg as uint32, r as uint32, v as uint32)
        }
        60 => {
            let r = (c.regoff(&p.from) & 31) as integer
            o1 = aop_rrr(c.oprrr(p.as), r as uint32, p.reg as uint32, p.to.reg as uint32)
        }
        61 => {
            let r = (c.regoff(&p.from) & 31) as integer
            let v = c.regoff(&p.to)
            o1 = aop_irr(c.opirr(p.as), r as uint32, p.reg as uint32, v as uint32)
        }
        62 => {
            let v = c.regoff(&p.from)
            let n = c.regoff(p.get_from3())
            if n > v or v >= 32 {
                c.ctxt.diag("Invalid n or b for CLRLSLWI: %x %x\n%v", v, n, p)
            }
            o1 = op_rlw(OP_RLWINM, p.to.reg as uint32, p.reg as uint32, n as uint32, (v - n) as uint32, (31 - n) as uint32)
        }
        63 => {
            let mutable mb: uint32 = 0
            let mutable me: uint32 = 0
            if p.rest_args.length() == 1 {
                let mutable valid: boolean = false
                (mb, me, valid) = decode_mask32(p.rest_args[0].addr.offset as uint32)
                if not valid {
                    c.ctxt.diag("cannot generate mask #%x\n%v", p.rest_args[0].addr.offset as uint64, p)
                }
            } else {
                (mb, me) = (p.rest_args[0].addr.offset as uint32, p.rest_args[1].addr.offset as uint32)
            }
            if p.from.type == obj::TYPE_CONST {
                o1 = op_rlw(c.opirr(p.as), p.to.reg as uint32, p.reg as uint32, p.from.offset as uint32, mb, me)
            } else {
                o1 = op_rlw(c.oprrr(p.as), p.to.reg as uint32, p.reg as uint32, p.from.reg as uint32, mb, me)
            }
        }
        64 => {
            let mutable v: int32 = 0
            if p.from3_type() != obj::TYPE_NONE {
                v = c.regoff(p.get_from3()) & 255
            } else {
                v = 255
            }
            o1 = OP_MTFSF | ((v as uint32) << 17) | ((p.from.reg as uint32) << 11)
        }
        65 => {
            if p.to.reg == 0 {
                c.ctxt.diag("must specify FPSCR(n)\n%v", p)
            }
            o1 = OP_MTFSFI | (((p.to.reg as uint32) & 15) << 23) | (((c.regoff(&p.from) as uint32) & 31) << 12)
        }
        66 => {
            let mutable r: integer = 0
            let mutable v: int32 = 0
            if REG_R0 <= p.from.reg and p.from.reg <= REG_R31 {
                r = p.from.reg as integer
                v = p.to.reg as int32
                o1 = opvcc(31, 467, 0, 0)
            } else {
                r = p.to.reg as integer
                v = p.from.reg as int32
                o1 = opvcc(31, 339, 0, 0)
            }
            o1 = aop_rrr(o1, r as uint32, 0, 0) | (((v as uint32) & 0x1f) << 16) | ((((v as uint32) >> 5) & 0x1f) << 11)
        }
        67 => {
            if p.from.reg == REG_CR or p.to.reg == REG_CR {
                c.ctxt.diag("CR argument must be a conditional register field (CR0-CR7)\n%v", p)
            }
            o1 = aop_rrr(OP_MCRF, ((p.to.reg as uint32) & 7) << 2, ((p.from.reg as uint32) & 7) << 2, 0)
        }
        68 => {
            o1 = aop_rrr(OP_MFCR, p.to.reg as uint32, 0, 0)
            if p.from.reg != REG_CR {
                let v = (1 as uint32) << ((7 - (p.from.reg & 7)) as uint)
                o1 |= (1 << 20) | (v << 12)
            }
        }
        69 => {
            let mutable v: uint32 = 0
            if p.to.reg == REG_CR {
                v = 0xff
            } else if p.to.offset != 0 {
                v = p.to.offset as uint32
            } else {
                v = 1 << ((7 - (p.to.reg & 7)) as uint)
            }
            if bits::ones_count32(v) == 1 {
                v |= 1 << 8
            }
            o1 = aop_rrr(OP_MTCRF, p.from.reg as uint32, 0, 0) | (v << 12)
        }
        70 => {
            let r = ((p.reg & 7) as uint32) << 2
            if p.to.type == obj::TYPE_CONST {
                o1 = aop_irr(c.opirr(p.as), r, p.from.reg as uint32, p.to.offset as uint16 as uint32)
            } else {
                o1 = aop_rrr(c.oprrr(p.as), r, p.from.reg as uint32, p.to.reg as uint32)
            }
        }
        72 => {
            o1 = aop_rrr(c.oprrr(p.as), p.from.reg as uint32, 0, p.to.reg as uint32)
        }
        73 => {
            if p.from.type != obj::TYPE_REG or p.from.reg != REG_FPSCR or p.to.type != obj::TYPE_REG or p.to.reg < REG_CR0 or REG_CR7 < p.to.reg {
                c.ctxt.diag("illegal FPSCR/CR field number\n%v", p)
            }
            o1 = aop_rrr(OP_MCRFS, ((p.to.reg as uint32) & 7) << 2, (0 & 7) << 2, 0)
        }
        77 => {
            if p.from.type == obj::TYPE_CONST {
                if p.from.offset > BIG or p.from.offset < -BIG {
                    c.ctxt.diag("illegal syscall, sysnum too large: %v", p)
                }
                o1 = aop_irr(OP_ADDI, REGZERO, REGZERO, p.from.offset as uint32)
            } else if p.from.type == obj::TYPE_REG {
                o1 = lop_rrr(OP_OR, REGZERO, p.from.reg as uint32, p.from.reg as uint32)
            } else {
                c.ctxt.diag("illegal syscall: %v", p)
                o1 = 0x7fe00008
            }
            o2 = c.oprrr(p.as)
            o3 = aop_rrr(c.oprrr(AXOR), REGZERO, REGZERO, REGZERO)
        }
        78 => {
            o1 = 0
        }
        74 => {
            let v = c.vregoff(&p.to)
            let inst = c.opstore(p.as)
            let mutable rel = obj::Reloc {}
            (o1, o2, rel) = c.symbol_access(p.to.sym, v, p.from.reg, inst, false)
            if o.ispfx {
                (o1, o2) = pfxstore(p.as, p.from.reg, REG_R0, PFX_R_PCREL)
                rel.type = objabi::R_ADDRPOWER_PCREL34
            } else if c.opform(inst) == DS_FORM and v & 0x3 != 0 {
                log::fatalf("invalid offset for DS form load/store %v", p)
            }
            c.cursym.add_rel(c.ctxt, rel)
        }
        75 => {
            let v = p.from.offset
            let inst = c.opload(p.as)
            let mutable rel = obj::Reloc {}
            when p.from.name is {
                obj::NAME_GOTREF | obj::NAME_TOCREF => {
                    if v != 0 {
                        c.ctxt.diag("invalid offset for GOT/TOC access %v", p)
                    }
                    o1 = aop_irr(OP_ADDIS, p.to.reg as uint32, REG_R2, 0)
                    o2 = aop_irr(inst, p.to.reg as uint32, p.to.reg as uint32, 0)
                    rel.off = c.pc as int32
                    rel.siz = 8
                    rel.sym = p.from.sym
                    when p.from.name is {
                        obj::NAME_GOTREF => {
                            rel.type = objabi::R_ADDRPOWER_GOT
                        }
                        obj::NAME_TOCREF => {
                            rel.type = objabi::R_ADDRPOWER_TOCREL_DS
                        }
                    }
                }
                _ => {
                    let reuse_base_reg = o.a6 == C_REG
                    (o1, o2, rel) = c.symbol_access(p.from.sym, v, p.to.reg, inst, reuse_base_reg)
                }
            }
            if o.ispfx {
                when rel.type is {
                    objabi::R_ADDRPOWER | objabi::R_ADDRPOWER_DS | objabi::R_ADDRPOWER_TOCREL | objabi::R_ADDRPOWER_TOCREL_DS => {
                        (o1, o2) = pfxload(p.as, p.to.reg, REG_R0, PFX_R_PCREL)
                        rel.type = objabi::R_ADDRPOWER_PCREL34
                    }
                    objabi::R_POWER_TLS_IE => {
                        (o1, o2) = pfxload(p.as, p.to.reg, REG_R0, PFX_R_PCREL)
                        rel.type = objabi::R_POWER_TLS_IE_PCREL34
                    }
                    objabi::R_ADDRPOWER_GOT => {
                        (o1, o2) = pfxload(p.as, p.to.reg, REG_R0, PFX_R_PCREL)
                        rel.type = objabi::R_ADDRPOWER_GOT_PCREL34
                    }
                    _ => {
                        log::fatalf("Unable convert TOC-relative relocation %v to PC-relative", rel.type)
                    }
                }
            } else if c.opform(inst) == DS_FORM and v & 0x3 != 0 {
                log::fatalf("invalid offset for DS form load/store %v", p)
            }
            c.cursym.add_rel(c.ctxt, rel)
            o3 = lop_rrr(OP_EXTSB, p.to.reg as uint32, p.to.reg as uint32, 0)
        }
        79 => {
            if p.from.offset != 0 {
                c.ctxt.diag("invalid offset against tls var %v", p)
            }
            let mutable typ: objabi::RelocType = 0
            if not o.ispfx {
                o1 = aop_irr(OP_ADDIS, p.to.reg as uint32, REG_R13, 0)
                o2 = aop_irr(OP_ADDI, p.to.reg as uint32, p.to.reg as uint32, 0)
                typ = objabi::R_POWER_TLS_LE
            } else {
                (o1, o2) = pfxadd(p.to.reg, REG_R13, PFX_R_ABS, 0)
                typ = objabi::R_POWER_TLS_LE_TPREL34
            }
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: typ, off: c.pc as int32, siz: 8, sym: p.from.sym })
        }
        80 => {
            if p.from.offset != 0 {
                c.ctxt.diag("invalid offset against tls var %v", p)
            }
            let mutable typ = objabi::R_POWER_TLS_IE
            if not o.ispfx {
                o1 = aop_irr(OP_ADDIS, p.to.reg as uint32, REG_R2, 0)
                o2 = aop_irr(c.opload(AMOVD), p.to.reg as uint32, p.to.reg as uint32, 0)
            } else {
                (o1, o2) = pfxload(p.as, p.to.reg, REG_R0, PFX_R_PCREL)
                typ = objabi::R_POWER_TLS_IE_PCREL34
            }
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: typ, off: c.pc as int32, siz: 8, sym: p.from.sym })
            o3 = aop_rrr(OP_ADD, p.to.reg as uint32, p.to.reg as uint32, REG_R13)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_POWER_TLS, off: (c.pc as int32) + 8, siz: 4, sym: p.from.sym })
        }
        82 => {
            if p.from.type == obj::TYPE_REG {
                o1 = aop_rrr(c.oprrr(p.as), p.to.reg as uint32, p.from.reg as uint32, p.reg as uint32)
            } else if p.from3_type() == obj::TYPE_CONST {
                let six = c.regoff(&p.from) as integer
                let st = c.regoff(p.get_from3()) as integer
                o1 = aop_iirr(c.opiirr(p.as), p.to.reg as uint32, p.reg as uint32, st as uint32, six as uint32)
            } else if p.from3_type() == obj::TYPE_NONE and p.reg != 0 {
                let uim = c.regoff(&p.from) as integer
                o1 = aop_virr(c.opirr(p.as), p.to.reg as uint32, p.reg as uint32, uim as uint32)
            } else {
                let sim = c.regoff(&p.from) as integer
                o1 = aop_ir(c.opirr(p.as), p.to.reg as uint32, sim as uint32)
            }
        }
        83 => {
            if p.from.type == obj::TYPE_REG {
                o1 = aop_rrrr(c.oprrr(p.as), p.to.reg as uint32, p.from.reg as uint32, p.reg as uint32, p.get_from3().reg as uint32)
            } else if p.from.type == obj::TYPE_CONST {
                let shb = c.regoff(&p.from) as integer
                o1 = aop_irrr(c.opirrr(p.as), p.to.reg as uint32, p.reg as uint32, p.get_from3().reg as uint32, shb as uint32)
            }
        }
        84 => {
            let mutable bc = c.vregoff(&p.from)
            if o.a1 == C_CRBIT {
                bc = p.from.reg as int64
            }
            o1 = aop_isel(OP_ISEL, p.to.reg as uint32, p.reg as uint32, p.get_from3().reg as uint32, bc as uint32)
        }
        85 => {
            o1 = aop_rr(c.oprrr(p.as), p.to.reg as uint32, p.from.reg as uint32)
        }
        86 => {
            o1 = aop_xx1(c.opstorex(p.as), p.from.reg as uint32, p.to.index as uint32, p.to.reg as uint32)
        }
        87 => {
            o1 = aop_xx1(c.oploadx(p.as), p.to.reg as uint32, p.from.index as uint32, p.from.reg as uint32)
        }
        88 => {
            o1 = aop_xx1(c.oprrr(p.as), p.from.reg as uint32, p.to.reg as uint32, p.reg as uint32)
        }
        89 => {
            let uim = c.regoff(p.get_from3()) as integer
            o1 = aop_xx2(c.oprrr(p.as), p.to.reg as uint32, uim as uint32, p.from.reg as uint32)
        }
        90 => {
            if p.from3_type() == obj::TYPE_NONE {
                o1 = aop_xx3(c.oprrr(p.as), p.to.reg as uint32, p.from.reg as uint32, p.reg as uint32)
            } else if p.from3_type() == obj::TYPE_CONST {
                let dm = c.regoff(p.get_from3()) as integer
                o1 = aop_xx3_i(c.oprrr(p.as), p.to.reg as uint32, p.from.reg as uint32, p.reg as uint32, dm as uint32)
            }
        }
        91 => {
            o1 = aop_xx4(c.oprrr(p.as), p.to.reg as uint32, p.from.reg as uint32, p.reg as uint32, p.get_from3().reg as uint32)
        }
        92 => {
            if p.to.type == obj::TYPE_CONST {
                let xf = p.from.reg as int32
                if REG_F0 <= xf and xf <= REG_F31 {
                    let bf = (c.regoff(&p.to) as integer) << 2
                    o1 = aop_rrr(c.opirr(p.as), bf as uint32, p.from.reg as uint32, p.reg as uint32)
                } else {
                    let l = c.regoff(&p.to) as integer
                    o1 = aop_rrr(c.opirr(p.as), l as uint32, p.from.reg as uint32, p.reg as uint32)
                }
            } else if p.from3_type() == obj::TYPE_CONST {
                let l = c.regoff(p.get_from3()) as integer
                o1 = aop_rrr(c.opirr(p.as), l as uint32, p.to.reg as uint32, p.from.reg as uint32)
            } else if p.to.type == obj::TYPE_REG {
                let cr = p.to.reg as int32
                if REG_CR0 <= cr and cr <= REG_CR7 {
                    let bf = ((p.to.reg as integer) & 7) << 2
                    o1 = aop_rrr(c.opirr(p.as), bf as uint32, p.from.reg as uint32, p.reg as uint32)
                } else if p.from.type == obj::TYPE_CONST {
                    let l = c.regoff(&p.from) as integer
                    o1 = aop_rrr(c.opirr(p.as), p.to.reg as uint32, l as uint32, p.reg as uint32)
                } else {
                    when p.as is {
                        ACOPY | APASTECC => {
                            o1 = aop_rrr(c.opirr(p.as), 1 as uint32, p.from.reg as uint32, p.to.reg as uint32)
                        }
                        _ => {
                            o1 = aop_rrr(c.oprrr(p.as), p.from.reg as uint32, p.to.reg as uint32, p.reg as uint32)
                        }
                    }
                }
            }
        }
        93 => {
            if p.to.type == obj::TYPE_CONST {
                let bf = (c.regoff(&p.to) as integer) << 2
                o1 = aop_rr(c.opirr(p.as), bf as uint32, p.from.reg as uint32)
            } else if p.reg == 0 {
                o1 = aop_rrr(c.oprrr(p.as), p.from.reg as uint32, p.to.reg as uint32, p.reg as uint32)
            }
        }
        94 => {
            let cy = c.regoff(p.get_from3()) as integer
            o1 = aop_z23_i(c.oprrr(p.as), p.to.reg as uint32, p.from.reg as uint32, p.reg as uint32, cy as uint32)
        }
        96 => {
            let dq = c.regoff(&p.from) as int16
            if dq & 15 != 0 {
                c.ctxt.diag("invalid offset for DQ form load/store %v", dq)
            }
            o1 = aop_dq(c.opload(p.as), p.to.reg as uint32, p.from.reg as uint32, dq as uint32)
        }
        97 => {
            let dq = c.regoff(&p.to) as int16
            if dq & 15 != 0 {
                c.ctxt.diag("invalid offset for DQ form load/store %v", dq)
            }
            o1 = aop_dq(c.opstore(p.as), p.from.reg as uint32, p.to.reg as uint32, dq as uint32)
        }
        98 => {
            o1 = aop_xx1(c.opload(p.as), p.to.reg as uint32, p.from.reg as uint32, p.reg as uint32)
        }
        99 => {
            o1 = aop_xx1(c.opstore(p.as), p.from.reg as uint32, p.reg as uint32, p.to.reg as uint32)
        }
        100 => {
            if p.from.type == obj::TYPE_CONST {
                let uim = c.regoff(&p.from) as integer
                o1 = aop_xx1(c.oprrr(p.as), p.to.reg as uint32, 0 as uint32, uim as uint32)
            } else {
                c.ctxt.diag("invalid ops for %v", p.as)
            }
        }
        101 => {
            o1 = aop_xx2(c.oprrr(p.as), p.to.reg as uint32, 0 as uint32, p.from.reg as uint32)
        }
        104 => {
            o1 = aop_xx1(c.oprrr(p.as), p.to.reg as uint32, p.from.reg as uint32, p.reg as uint32)
        }
        106 => {
            let v = p.from.reg as int32
            o1 = opvcc(31, 339, 0, 0)
            o1 = aop_rrr(o1, REGTMP as uint32, 0, 0) | (((v as uint32) & 0x1f) << 16) | ((((v as uint32) >> 5) & 0x1f) << 11)
            let so = c.regoff(&p.to)
            o2 = aop_irr(c.opstore(AMOVD), REGTMP as uint32, p.to.reg as uint32, so as uint32)
            if so & 0x3 != 0 {
                log::fatalf("invalid offset for DS form load/store %v", p)
            }
            if p.to.reg == REGTMP {
                log::fatalf("SPR move to memory will clobber R31 %v", p)
            }
        }
        107 => {
            let mutable v = p.from.reg as int32
            let so = c.regoff(&p.from)
            o1 = aop_irr(c.opload(AMOVD), REGTMP as uint32, v as uint32, so as uint32)
            o2 = opvcc(31, 467, 0, 0)
            v = p.to.reg as int32
            o2 = aop_rrr(o2, REGTMP as uint32, 0, 0) | (((v as uint32) & 0x1f) << 16) | ((((v as uint32) >> 5) & 0x1f) << 11)
            if so & 0x3 != 0 {
                log::fatalf("invalid offset for DS form load/store %v", p)
            }
        }
        108 => {
            let r = p.to.reg as integer
            o1 = aop_rrr(c.opstorex(p.as), p.from.reg as uint32, p.to.index as uint32, r as uint32)
        }
        109 => {
            let r = p.from.reg as integer
            o1 = aop_rrr(c.oploadx(p.as), p.to.reg as uint32, p.from.index as uint32, r as uint32)
            o2 = lop_rrr(OP_EXTSB, p.to.reg as uint32, p.to.reg as uint32, 0)
        }
        110 => {
            let bfa = (p.from.reg as uint32) << 2
            let rt = p.to.reg as uint32
            o1 = lop_rrr(OP_SETB, bfa, rt, 0)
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
    out[4] = o5
}

function (mutable c: &Ctxt9).vregoff(a: &obj::Addr) -> int64 {
    c.instoffset = 0
    if a != nil {
        c.aclass(a)
    }
    return c.instoffset
}

function (mutable c: &Ctxt9).regoff(a: &obj::Addr) -> int32 {
    return c.vregoff(a) as int32
}

function (mutable c: &Ctxt9).oprrr(a: obj::As) -> uint32 {
    when a is {
        AADD => {
            return opvcc(31, 266, 0, 0)
        }
        AADDCC => {
            return opvcc(31, 266, 0, 1)
        }
        AADDV => {
            return opvcc(31, 266, 1, 0)
        }
        AADDVCC => {
            return opvcc(31, 266, 1, 1)
        }
        AADDC => {
            return opvcc(31, 10, 0, 0)
        }
        AADDCCC => {
            return opvcc(31, 10, 0, 1)
        }
        AADDCV => {
            return opvcc(31, 10, 1, 0)
        }
        AADDCVCC => {
            return opvcc(31, 10, 1, 1)
        }
        AADDE => {
            return opvcc(31, 138, 0, 0)
        }
        AADDECC => {
            return opvcc(31, 138, 0, 1)
        }
        AADDEV => {
            return opvcc(31, 138, 1, 0)
        }
        AADDEVCC => {
            return opvcc(31, 138, 1, 1)
        }
        AADDME => {
            return opvcc(31, 234, 0, 0)
        }
        AADDMECC => {
            return opvcc(31, 234, 0, 1)
        }
        AADDMEV => {
            return opvcc(31, 234, 1, 0)
        }
        AADDMEVCC => {
            return opvcc(31, 234, 1, 1)
        }
        AADDZE => {
            return opvcc(31, 202, 0, 0)
        }
        AADDZECC => {
            return opvcc(31, 202, 0, 1)
        }
        AADDZEV => {
            return opvcc(31, 202, 1, 0)
        }
        AADDZEVCC => {
            return opvcc(31, 202, 1, 1)
        }
        AADDEX => {
            return opvcc(31, 170, 0, 0)
        }
        AAND => {
            return opvcc(31, 28, 0, 0)
        }
        AANDCC => {
            return opvcc(31, 28, 0, 1)
        }
        AANDN => {
            return opvcc(31, 60, 0, 0)
        }
        AANDNCC => {
            return opvcc(31, 60, 0, 1)
        }
        ACMP => {
            return opvcc(31, 0, 0, 0) | (1 << 21)
        }
        ACMPU => {
            return opvcc(31, 32, 0, 0) | (1 << 21)
        }
        ACMPW => {
            return opvcc(31, 0, 0, 0)
        }
        ACMPWU => {
            return opvcc(31, 32, 0, 0)
        }
        ACMPB => {
            return opvcc(31, 508, 0, 0)
        }
        ACMPEQB => {
            return opvcc(31, 224, 0, 0)
        }
        ACNTLZW => {
            return opvcc(31, 26, 0, 0)
        }
        ACNTLZWCC => {
            return opvcc(31, 26, 0, 1)
        }
        ACNTLZD => {
            return opvcc(31, 58, 0, 0)
        }
        ACNTLZDCC => {
            return opvcc(31, 58, 0, 1)
        }
        ACRAND => {
            return opvcc(19, 257, 0, 0)
        }
        ACRANDN => {
            return opvcc(19, 129, 0, 0)
        }
        ACREQV => {
            return opvcc(19, 289, 0, 0)
        }
        ACRNAND => {
            return opvcc(19, 225, 0, 0)
        }
        ACRNOR => {
            return opvcc(19, 33, 0, 0)
        }
        ACROR => {
            return opvcc(19, 449, 0, 0)
        }
        ACRORN => {
            return opvcc(19, 417, 0, 0)
        }
        ACRXOR => {
            return opvcc(19, 193, 0, 0)
        }
        ADADD => {
            return opvcc(59, 2, 0, 0)
        }
        ADDIV => {
            return opvcc(59, 546, 0, 0)
        }
        ADMUL => {
            return opvcc(59, 34, 0, 0)
        }
        ADSUB => {
            return opvcc(59, 514, 0, 0)
        }
        ADADDQ => {
            return opvcc(63, 2, 0, 0)
        }
        ADDIVQ => {
            return opvcc(63, 546, 0, 0)
        }
        ADMULQ => {
            return opvcc(63, 34, 0, 0)
        }
        ADSUBQ => {
            return opvcc(63, 514, 0, 0)
        }
        ADCMPU => {
            return opvcc(59, 642, 0, 0)
        }
        ADCMPUQ => {
            return opvcc(63, 642, 0, 0)
        }
        ADCMPO => {
            return opvcc(59, 130, 0, 0)
        }
        ADCMPOQ => {
            return opvcc(63, 130, 0, 0)
        }
        ADCBF => {
            return opvcc(31, 86, 0, 0)
        }
        ADCBI => {
            return opvcc(31, 470, 0, 0)
        }
        ADCBST => {
            return opvcc(31, 54, 0, 0)
        }
        ADCBT => {
            return opvcc(31, 278, 0, 0)
        }
        ADCBTST => {
            return opvcc(31, 246, 0, 0)
        }
        ADCBZ => {
            return opvcc(31, 1014, 0, 0)
        }
        AMODUD => {
            return opvcc(31, 265, 0, 0)
        }
        AMODUW => {
            return opvcc(31, 267, 0, 0)
        }
        AMODSD => {
            return opvcc(31, 777, 0, 0)
        }
        AMODSW => {
            return opvcc(31, 779, 0, 0)
        }
        ADIVW | AREM => {
            return opvcc(31, 491, 0, 0)
        }
        ADIVWCC => {
            return opvcc(31, 491, 0, 1)
        }
        ADIVWV => {
            return opvcc(31, 491, 1, 0)
        }
        ADIVWVCC => {
            return opvcc(31, 491, 1, 1)
        }
        ADIVWU | AREMU => {
            return opvcc(31, 459, 0, 0)
        }
        ADIVWUCC => {
            return opvcc(31, 459, 0, 1)
        }
        ADIVWUV => {
            return opvcc(31, 459, 1, 0)
        }
        ADIVWUVCC => {
            return opvcc(31, 459, 1, 1)
        }
        ADIVD | AREMD => {
            return opvcc(31, 489, 0, 0)
        }
        ADIVDCC => {
            return opvcc(31, 489, 0, 1)
        }
        ADIVDE => {
            return opvcc(31, 425, 0, 0)
        }
        ADIVDECC => {
            return opvcc(31, 425, 0, 1)
        }
        ADIVDEU => {
            return opvcc(31, 393, 0, 0)
        }
        ADIVDEUCC => {
            return opvcc(31, 393, 0, 1)
        }
        ADIVDV => {
            return opvcc(31, 489, 1, 0)
        }
        ADIVDVCC => {
            return opvcc(31, 489, 1, 1)
        }
        ADIVDU | AREMDU => {
            return opvcc(31, 457, 0, 0)
        }
        ADIVDUCC => {
            return opvcc(31, 457, 0, 1)
        }
        ADIVDUV => {
            return opvcc(31, 457, 1, 0)
        }
        ADIVDUVCC => {
            return opvcc(31, 457, 1, 1)
        }
        AEIEIO => {
            return opvcc(31, 854, 0, 0)
        }
        AEQV => {
            return opvcc(31, 284, 0, 0)
        }
        AEQVCC => {
            return opvcc(31, 284, 0, 1)
        }
        AEXTSB => {
            return opvcc(31, 954, 0, 0)
        }
        AEXTSBCC => {
            return opvcc(31, 954, 0, 1)
        }
        AEXTSH => {
            return opvcc(31, 922, 0, 0)
        }
        AEXTSHCC => {
            return opvcc(31, 922, 0, 1)
        }
        AEXTSW => {
            return opvcc(31, 986, 0, 0)
        }
        AEXTSWCC => {
            return opvcc(31, 986, 0, 1)
        }
        AFABS => {
            return opvcc(63, 264, 0, 0)
        }
        AFABSCC => {
            return opvcc(63, 264, 0, 1)
        }
        AFADD => {
            return opvcc(63, 21, 0, 0)
        }
        AFADDCC => {
            return opvcc(63, 21, 0, 1)
        }
        AFADDS => {
            return opvcc(59, 21, 0, 0)
        }
        AFADDSCC => {
            return opvcc(59, 21, 0, 1)
        }
        AFCMPO => {
            return opvcc(63, 32, 0, 0)
        }
        AFCMPU => {
            return opvcc(63, 0, 0, 0)
        }
        AFCFID => {
            return opvcc(63, 846, 0, 0)
        }
        AFCFIDCC => {
            return opvcc(63, 846, 0, 1)
        }
        AFCFIDU => {
            return opvcc(63, 974, 0, 0)
        }
        AFCFIDUCC => {
            return opvcc(63, 974, 0, 1)
        }
        AFCFIDS => {
            return opvcc(59, 846, 0, 0)
        }
        AFCFIDSCC => {
            return opvcc(59, 846, 0, 1)
        }
        AFCTIW => {
            return opvcc(63, 14, 0, 0)
        }
        AFCTIWCC => {
            return opvcc(63, 14, 0, 1)
        }
        AFCTIWZ => {
            return opvcc(63, 15, 0, 0)
        }
        AFCTIWZCC => {
            return opvcc(63, 15, 0, 1)
        }
        AFCTID => {
            return opvcc(63, 814, 0, 0)
        }
        AFCTIDCC => {
            return opvcc(63, 814, 0, 1)
        }
        AFCTIDZ => {
            return opvcc(63, 815, 0, 0)
        }
        AFCTIDZCC => {
            return opvcc(63, 815, 0, 1)
        }
        AFDIV => {
            return opvcc(63, 18, 0, 0)
        }
        AFDIVCC => {
            return opvcc(63, 18, 0, 1)
        }
        AFDIVS => {
            return opvcc(59, 18, 0, 0)
        }
        AFDIVSCC => {
            return opvcc(59, 18, 0, 1)
        }
        AFMADD => {
            return opvcc(63, 29, 0, 0)
        }
        AFMADDCC => {
            return opvcc(63, 29, 0, 1)
        }
        AFMADDS => {
            return opvcc(59, 29, 0, 0)
        }
        AFMADDSCC => {
            return opvcc(59, 29, 0, 1)
        }
        AFMOVS | AFMOVD => {
            return opvcc(63, 72, 0, 0)
        }
        AFMOVDCC => {
            return opvcc(63, 72, 0, 1)
        }
        AFMSUB => {
            return opvcc(63, 28, 0, 0)
        }
        AFMSUBCC => {
            return opvcc(63, 28, 0, 1)
        }
        AFMSUBS => {
            return opvcc(59, 28, 0, 0)
        }
        AFMSUBSCC => {
            return opvcc(59, 28, 0, 1)
        }
        AFMUL => {
            return opvcc(63, 25, 0, 0)
        }
        AFMULCC => {
            return opvcc(63, 25, 0, 1)
        }
        AFMULS => {
            return opvcc(59, 25, 0, 0)
        }
        AFMULSCC => {
            return opvcc(59, 25, 0, 1)
        }
        AFNABS => {
            return opvcc(63, 136, 0, 0)
        }
        AFNABSCC => {
            return opvcc(63, 136, 0, 1)
        }
        AFNEG => {
            return opvcc(63, 40, 0, 0)
        }
        AFNEGCC => {
            return opvcc(63, 40, 0, 1)
        }
        AFNMADD => {
            return opvcc(63, 31, 0, 0)
        }
        AFNMADDCC => {
            return opvcc(63, 31, 0, 1)
        }
        AFNMADDS => {
            return opvcc(59, 31, 0, 0)
        }
        AFNMADDSCC => {
            return opvcc(59, 31, 0, 1)
        }
        AFNMSUB => {
            return opvcc(63, 30, 0, 0)
        }
        AFNMSUBCC => {
            return opvcc(63, 30, 0, 1)
        }
        AFNMSUBS => {
            return opvcc(59, 30, 0, 0)
        }
        AFNMSUBSCC => {
            return opvcc(59, 30, 0, 1)
        }
        AFCPSGN => {
            return opvcc(63, 8, 0, 0)
        }
        AFCPSGNCC => {
            return opvcc(63, 8, 0, 1)
        }
        AFRES => {
            return opvcc(59, 24, 0, 0)
        }
        AFRESCC => {
            return opvcc(59, 24, 0, 1)
        }
        AFRIM => {
            return opvcc(63, 488, 0, 0)
        }
        AFRIMCC => {
            return opvcc(63, 488, 0, 1)
        }
        AFRIP => {
            return opvcc(63, 456, 0, 0)
        }
        AFRIPCC => {
            return opvcc(63, 456, 0, 1)
        }
        AFRIZ => {
            return opvcc(63, 424, 0, 0)
        }
        AFRIZCC => {
            return opvcc(63, 424, 0, 1)
        }
        AFRIN => {
            return opvcc(63, 392, 0, 0)
        }
        AFRINCC => {
            return opvcc(63, 392, 0, 1)
        }
        AFRSP => {
            return opvcc(63, 12, 0, 0)
        }
        AFRSPCC => {
            return opvcc(63, 12, 0, 1)
        }
        AFRSQRTE => {
            return opvcc(63, 26, 0, 0)
        }
        AFRSQRTECC => {
            return opvcc(63, 26, 0, 1)
        }
        AFSEL => {
            return opvcc(63, 23, 0, 0)
        }
        AFSELCC => {
            return opvcc(63, 23, 0, 1)
        }
        AFSQRT => {
            return opvcc(63, 22, 0, 0)
        }
        AFSQRTCC => {
            return opvcc(63, 22, 0, 1)
        }
        AFSQRTS => {
            return opvcc(59, 22, 0, 0)
        }
        AFSQRTSCC => {
            return opvcc(59, 22, 0, 1)
        }
        AFSUB => {
            return opvcc(63, 20, 0, 0)
        }
        AFSUBCC => {
            return opvcc(63, 20, 0, 1)
        }
        AFSUBS => {
            return opvcc(59, 20, 0, 0)
        }
        AFSUBSCC => {
            return opvcc(59, 20, 0, 1)
        }
        AICBI => {
            return opvcc(31, 982, 0, 0)
        }
        AISYNC => {
            return opvcc(19, 150, 0, 0)
        }
        AMTFSB0 => {
            return opvcc(63, 70, 0, 0)
        }
        AMTFSB0_CC => {
            return opvcc(63, 70, 0, 1)
        }
        AMTFSB1 => {
            return opvcc(63, 38, 0, 0)
        }
        AMTFSB1_CC => {
            return opvcc(63, 38, 0, 1)
        }
        AMULHW => {
            return opvcc(31, 75, 0, 0)
        }
        AMULHWCC => {
            return opvcc(31, 75, 0, 1)
        }
        AMULHWU => {
            return opvcc(31, 11, 0, 0)
        }
        AMULHWUCC => {
            return opvcc(31, 11, 0, 1)
        }
        AMULLW => {
            return opvcc(31, 235, 0, 0)
        }
        AMULLWCC => {
            return opvcc(31, 235, 0, 1)
        }
        AMULLWV => {
            return opvcc(31, 235, 1, 0)
        }
        AMULLWVCC => {
            return opvcc(31, 235, 1, 1)
        }
        AMULHD => {
            return opvcc(31, 73, 0, 0)
        }
        AMULHDCC => {
            return opvcc(31, 73, 0, 1)
        }
        AMULHDU => {
            return opvcc(31, 9, 0, 0)
        }
        AMULHDUCC => {
            return opvcc(31, 9, 0, 1)
        }
        AMULLD => {
            return opvcc(31, 233, 0, 0)
        }
        AMULLDCC => {
            return opvcc(31, 233, 0, 1)
        }
        AMULLDV => {
            return opvcc(31, 233, 1, 0)
        }
        AMULLDVCC => {
            return opvcc(31, 233, 1, 1)
        }
        ANAND => {
            return opvcc(31, 476, 0, 0)
        }
        ANANDCC => {
            return opvcc(31, 476, 0, 1)
        }
        ANEG => {
            return opvcc(31, 104, 0, 0)
        }
        ANEGCC => {
            return opvcc(31, 104, 0, 1)
        }
        ANEGV => {
            return opvcc(31, 104, 1, 0)
        }
        ANEGVCC => {
            return opvcc(31, 104, 1, 1)
        }
        ANOR => {
            return opvcc(31, 124, 0, 0)
        }
        ANORCC => {
            return opvcc(31, 124, 0, 1)
        }
        AOR => {
            return opvcc(31, 444, 0, 0)
        }
        AORCC => {
            return opvcc(31, 444, 0, 1)
        }
        AORN => {
            return opvcc(31, 412, 0, 0)
        }
        AORNCC => {
            return opvcc(31, 412, 0, 1)
        }
        APOPCNTD => {
            return opvcc(31, 506, 0, 0)
        }
        APOPCNTW => {
            return opvcc(31, 378, 0, 0)
        }
        APOPCNTB => {
            return opvcc(31, 122, 0, 0)
        }
        ACNTTZW => {
            return opvcc(31, 538, 0, 0)
        }
        ACNTTZWCC => {
            return opvcc(31, 538, 0, 1)
        }
        ACNTTZD => {
            return opvcc(31, 570, 0, 0)
        }
        ACNTTZDCC => {
            return opvcc(31, 570, 0, 1)
        }
        ARFI => {
            return opvcc(19, 50, 0, 0)
        }
        ARFCI => {
            return opvcc(19, 51, 0, 0)
        }
        ARFID => {
            return opvcc(19, 18, 0, 0)
        }
        AHRFID => {
            return opvcc(19, 274, 0, 0)
        }
        ARLWNM => {
            return opvcc(23, 0, 0, 0)
        }
        ARLWNMCC => {
            return opvcc(23, 0, 0, 1)
        }
        ARLDCL => {
            return opvcc(30, 8, 0, 0)
        }
        ARLDCLCC => {
            return opvcc(30, 0, 0, 1)
        }
        ARLDCR => {
            return opvcc(30, 9, 0, 0)
        }
        ARLDCRCC => {
            return opvcc(30, 9, 0, 1)
        }
        ARLDICL => {
            return opvcc(30, 0, 0, 0)
        }
        ARLDICLCC => {
            return opvcc(30, 0, 0, 1)
        }
        ARLDICR => {
            return opmd(30, 1, 0)
        }
        ARLDICRCC => {
            return opmd(30, 1, 1)
        }
        ARLDIC => {
            return opmd(30, 2, 0)
        }
        ARLDICCC => {
            return opmd(30, 2, 1)
        }
        ASYSCALL => {
            return opvcc(17, 1, 0, 0)
        }
        ASLW => {
            return opvcc(31, 24, 0, 0)
        }
        ASLWCC => {
            return opvcc(31, 24, 0, 1)
        }
        ASLD => {
            return opvcc(31, 27, 0, 0)
        }
        ASLDCC => {
            return opvcc(31, 27, 0, 1)
        }
        ASRAW => {
            return opvcc(31, 792, 0, 0)
        }
        ASRAWCC => {
            return opvcc(31, 792, 0, 1)
        }
        ASRAD => {
            return opvcc(31, 794, 0, 0)
        }
        ASRADCC => {
            return opvcc(31, 794, 0, 1)
        }
        AEXTSWSLI => {
            return opvcc(31, 445, 0, 0)
        }
        AEXTSWSLICC => {
            return opvcc(31, 445, 0, 1)
        }
        ASRW => {
            return opvcc(31, 536, 0, 0)
        }
        ASRWCC => {
            return opvcc(31, 536, 0, 1)
        }
        ASRD => {
            return opvcc(31, 539, 0, 0)
        }
        ASRDCC => {
            return opvcc(31, 539, 0, 1)
        }
        ASUB => {
            return opvcc(31, 40, 0, 0)
        }
        ASUBCC => {
            return opvcc(31, 40, 0, 1)
        }
        ASUBV => {
            return opvcc(31, 40, 1, 0)
        }
        ASUBVCC => {
            return opvcc(31, 40, 1, 1)
        }
        ASUBC => {
            return opvcc(31, 8, 0, 0)
        }
        ASUBCCC => {
            return opvcc(31, 8, 0, 1)
        }
        ASUBCV => {
            return opvcc(31, 8, 1, 0)
        }
        ASUBCVCC => {
            return opvcc(31, 8, 1, 1)
        }
        ASUBE => {
            return opvcc(31, 136, 0, 0)
        }
        ASUBECC => {
            return opvcc(31, 136, 0, 1)
        }
        ASUBEV => {
            return opvcc(31, 136, 1, 0)
        }
        ASUBEVCC => {
            return opvcc(31, 136, 1, 1)
        }
        ASUBME => {
            return opvcc(31, 232, 0, 0)
        }
        ASUBMECC => {
            return opvcc(31, 232, 0, 1)
        }
        ASUBMEV => {
            return opvcc(31, 232, 1, 0)
        }
        ASUBMEVCC => {
            return opvcc(31, 232, 1, 1)
        }
        ASUBZE => {
            return opvcc(31, 200, 0, 0)
        }
        ASUBZECC => {
            return opvcc(31, 200, 0, 1)
        }
        ASUBZEV => {
            return opvcc(31, 200, 1, 0)
        }
        ASUBZEVCC => {
            return opvcc(31, 200, 1, 1)
        }
        ASYNC => {
            return opvcc(31, 598, 0, 0)
        }
        ALWSYNC => {
            return opvcc(31, 598, 0, 0) | (1 << 21)
        }
        APTESYNC => {
            return opvcc(31, 598, 0, 0) | (2 << 21)
        }
        ATLBIE => {
            return opvcc(31, 306, 0, 0)
        }
        ATLBIEL => {
            return opvcc(31, 274, 0, 0)
        }
        ATLBSYNC => {
            return opvcc(31, 566, 0, 0)
        }
        ASLBIA => {
            return opvcc(31, 498, 0, 0)
        }
        ASLBIE => {
            return opvcc(31, 434, 0, 0)
        }
        ASLBMFEE => {
            return opvcc(31, 915, 0, 0)
        }
        ASLBMFEV => {
            return opvcc(31, 851, 0, 0)
        }
        ASLBMTE => {
            return opvcc(31, 402, 0, 0)
        }
        ATW => {
            return opvcc(31, 4, 0, 0)
        }
        ATD => {
            return opvcc(31, 68, 0, 0)
        }
        AVAND => {
            return opvx(4, 1028, 0, 0)
        }
        AVANDC => {
            return opvx(4, 1092, 0, 0)
        }
        AVNAND => {
            return opvx(4, 1412, 0, 0)
        }
        AVOR => {
            return opvx(4, 1156, 0, 0)
        }
        AVORC => {
            return opvx(4, 1348, 0, 0)
        }
        AVNOR => {
            return opvx(4, 1284, 0, 0)
        }
        AVXOR => {
            return opvx(4, 1220, 0, 0)
        }
        AVEQV => {
            return opvx(4, 1668, 0, 0)
        }
        AVADDUBM => {
            return opvx(4, 0, 0, 0)
        }
        AVADDUHM => {
            return opvx(4, 64, 0, 0)
        }
        AVADDUWM => {
            return opvx(4, 128, 0, 0)
        }
        AVADDUDM => {
            return opvx(4, 192, 0, 0)
        }
        AVADDUQM => {
            return opvx(4, 256, 0, 0)
        }
        AVADDCUQ => {
            return opvx(4, 320, 0, 0)
        }
        AVADDCUW => {
            return opvx(4, 384, 0, 0)
        }
        AVADDUBS => {
            return opvx(4, 512, 0, 0)
        }
        AVADDUHS => {
            return opvx(4, 576, 0, 0)
        }
        AVADDUWS => {
            return opvx(4, 640, 0, 0)
        }
        AVADDSBS => {
            return opvx(4, 768, 0, 0)
        }
        AVADDSHS => {
            return opvx(4, 832, 0, 0)
        }
        AVADDSWS => {
            return opvx(4, 896, 0, 0)
        }
        AVADDEUQM => {
            return opvx(4, 60, 0, 0)
        }
        AVADDECUQ => {
            return opvx(4, 61, 0, 0)
        }
        AVMULESB => {
            return opvx(4, 776, 0, 0)
        }
        AVMULOSB => {
            return opvx(4, 264, 0, 0)
        }
        AVMULEUB => {
            return opvx(4, 520, 0, 0)
        }
        AVMULOUB => {
            return opvx(4, 8, 0, 0)
        }
        AVMULESH => {
            return opvx(4, 840, 0, 0)
        }
        AVMULOSH => {
            return opvx(4, 328, 0, 0)
        }
        AVMULEUH => {
            return opvx(4, 584, 0, 0)
        }
        AVMULOUH => {
            return opvx(4, 72, 0, 0)
        }
        AVMULESW => {
            return opvx(4, 904, 0, 0)
        }
        AVMULOSW => {
            return opvx(4, 392, 0, 0)
        }
        AVMULEUW => {
            return opvx(4, 648, 0, 0)
        }
        AVMULOUW => {
            return opvx(4, 136, 0, 0)
        }
        AVMULUWM => {
            return opvx(4, 137, 0, 0)
        }
        AVPMSUMB => {
            return opvx(4, 1032, 0, 0)
        }
        AVPMSUMH => {
            return opvx(4, 1096, 0, 0)
        }
        AVPMSUMW => {
            return opvx(4, 1160, 0, 0)
        }
        AVPMSUMD => {
            return opvx(4, 1224, 0, 0)
        }
        AVMSUMUDM => {
            return opvx(4, 35, 0, 0)
        }
        AVSUBUBM => {
            return opvx(4, 1024, 0, 0)
        }
        AVSUBUHM => {
            return opvx(4, 1088, 0, 0)
        }
        AVSUBUWM => {
            return opvx(4, 1152, 0, 0)
        }
        AVSUBUDM => {
            return opvx(4, 1216, 0, 0)
        }
        AVSUBUQM => {
            return opvx(4, 1280, 0, 0)
        }
        AVSUBCUQ => {
            return opvx(4, 1344, 0, 0)
        }
        AVSUBCUW => {
            return opvx(4, 1408, 0, 0)
        }
        AVSUBUBS => {
            return opvx(4, 1536, 0, 0)
        }
        AVSUBUHS => {
            return opvx(4, 1600, 0, 0)
        }
        AVSUBUWS => {
            return opvx(4, 1664, 0, 0)
        }
        AVSUBSBS => {
            return opvx(4, 1792, 0, 0)
        }
        AVSUBSHS => {
            return opvx(4, 1856, 0, 0)
        }
        AVSUBSWS => {
            return opvx(4, 1920, 0, 0)
        }
        AVSUBEUQM => {
            return opvx(4, 62, 0, 0)
        }
        AVSUBECUQ => {
            return opvx(4, 63, 0, 0)
        }
        AVRLB => {
            return opvx(4, 4, 0, 0)
        }
        AVRLH => {
            return opvx(4, 68, 0, 0)
        }
        AVRLW => {
            return opvx(4, 132, 0, 0)
        }
        AVRLD => {
            return opvx(4, 196, 0, 0)
        }
        AVMRGOW => {
            return opvx(4, 1676, 0, 0)
        }
        AVMRGEW => {
            return opvx(4, 1932, 0, 0)
        }
        AVSLB => {
            return opvx(4, 260, 0, 0)
        }
        AVSLH => {
            return opvx(4, 324, 0, 0)
        }
        AVSLW => {
            return opvx(4, 388, 0, 0)
        }
        AVSL => {
            return opvx(4, 452, 0, 0)
        }
        AVSLO => {
            return opvx(4, 1036, 0, 0)
        }
        AVSRB => {
            return opvx(4, 516, 0, 0)
        }
        AVSRH => {
            return opvx(4, 580, 0, 0)
        }
        AVSRW => {
            return opvx(4, 644, 0, 0)
        }
        AVSR => {
            return opvx(4, 708, 0, 0)
        }
        AVSRO => {
            return opvx(4, 1100, 0, 0)
        }
        AVSLD => {
            return opvx(4, 1476, 0, 0)
        }
        AVSRD => {
            return opvx(4, 1732, 0, 0)
        }
        AVSRAB => {
            return opvx(4, 772, 0, 0)
        }
        AVSRAH => {
            return opvx(4, 836, 0, 0)
        }
        AVSRAW => {
            return opvx(4, 900, 0, 0)
        }
        AVSRAD => {
            return opvx(4, 964, 0, 0)
        }
        AVBPERMQ => {
            return opvc(4, 1356, 0, 0)
        }
        AVBPERMD => {
            return opvc(4, 1484, 0, 0)
        }
        AVCLZB => {
            return opvx(4, 1794, 0, 0)
        }
        AVCLZH => {
            return opvx(4, 1858, 0, 0)
        }
        AVCLZW => {
            return opvx(4, 1922, 0, 0)
        }
        AVCLZD => {
            return opvx(4, 1986, 0, 0)
        }
        AVCLZLSBB => {
            return opvx(4, 1538, 0, 0)
        }
        AVCTZLSBB => {
            return opvx(4, 1538, 0, 0) | (1 << 16)
        }
        AVPOPCNTB => {
            return opvx(4, 1795, 0, 0)
        }
        AVPOPCNTH => {
            return opvx(4, 1859, 0, 0)
        }
        AVPOPCNTW => {
            return opvx(4, 1923, 0, 0)
        }
        AVPOPCNTD => {
            return opvx(4, 1987, 0, 0)
        }
        AVCMPEQUB => {
            return opvc(4, 6, 0, 0)
        }
        AVCMPEQUBCC => {
            return opvc(4, 6, 0, 1)
        }
        AVCMPEQUH => {
            return opvc(4, 70, 0, 0)
        }
        AVCMPEQUHCC => {
            return opvc(4, 70, 0, 1)
        }
        AVCMPEQUW => {
            return opvc(4, 134, 0, 0)
        }
        AVCMPEQUWCC => {
            return opvc(4, 134, 0, 1)
        }
        AVCMPEQUD => {
            return opvc(4, 199, 0, 0)
        }
        AVCMPEQUDCC => {
            return opvc(4, 199, 0, 1)
        }
        AVCMPGTUB => {
            return opvc(4, 518, 0, 0)
        }
        AVCMPGTUBCC => {
            return opvc(4, 518, 0, 1)
        }
        AVCMPGTUH => {
            return opvc(4, 582, 0, 0)
        }
        AVCMPGTUHCC => {
            return opvc(4, 582, 0, 1)
        }
        AVCMPGTUW => {
            return opvc(4, 646, 0, 0)
        }
        AVCMPGTUWCC => {
            return opvc(4, 646, 0, 1)
        }
        AVCMPGTUD => {
            return opvc(4, 711, 0, 0)
        }
        AVCMPGTUDCC => {
            return opvc(4, 711, 0, 1)
        }
        AVCMPGTSB => {
            return opvc(4, 774, 0, 0)
        }
        AVCMPGTSBCC => {
            return opvc(4, 774, 0, 1)
        }
        AVCMPGTSH => {
            return opvc(4, 838, 0, 0)
        }
        AVCMPGTSHCC => {
            return opvc(4, 838, 0, 1)
        }
        AVCMPGTSW => {
            return opvc(4, 902, 0, 0)
        }
        AVCMPGTSWCC => {
            return opvc(4, 902, 0, 1)
        }
        AVCMPGTSD => {
            return opvc(4, 967, 0, 0)
        }
        AVCMPGTSDCC => {
            return opvc(4, 967, 0, 1)
        }
        AVCMPNEZB => {
            return opvc(4, 263, 0, 0)
        }
        AVCMPNEZBCC => {
            return opvc(4, 263, 0, 1)
        }
        AVCMPNEB => {
            return opvc(4, 7, 0, 0)
        }
        AVCMPNEBCC => {
            return opvc(4, 7, 0, 1)
        }
        AVCMPNEH => {
            return opvc(4, 71, 0, 0)
        }
        AVCMPNEHCC => {
            return opvc(4, 71, 0, 1)
        }
        AVCMPNEW => {
            return opvc(4, 135, 0, 0)
        }
        AVCMPNEWCC => {
            return opvc(4, 135, 0, 1)
        }
        AVPERM => {
            return opvx(4, 43, 0, 0)
        }
        AVPERMXOR => {
            return opvx(4, 45, 0, 0)
        }
        AVPERMR => {
            return opvx(4, 59, 0, 0)
        }
        AVSEL => {
            return opvx(4, 42, 0, 0)
        }
        AVCIPHER => {
            return opvx(4, 1288, 0, 0)
        }
        AVCIPHERLAST => {
            return opvx(4, 1289, 0, 0)
        }
        AVNCIPHER => {
            return opvx(4, 1352, 0, 0)
        }
        AVNCIPHERLAST => {
            return opvx(4, 1353, 0, 0)
        }
        AVSBOX => {
            return opvx(4, 1480, 0, 0)
        }
        AMFVSRD | AMFVRD | AMFFPRD => {
            return opvxx1(31, 51, 0)
        }
        AMFVSRWZ => {
            return opvxx1(31, 115, 0)
        }
        AMFVSRLD => {
            return opvxx1(31, 307, 0)
        }
        AMTVSRD | AMTFPRD | AMTVRD => {
            return opvxx1(31, 179, 0)
        }
        AMTVSRWA => {
            return opvxx1(31, 211, 0)
        }
        AMTVSRWZ => {
            return opvxx1(31, 243, 0)
        }
        AMTVSRDD => {
            return opvxx1(31, 435, 0)
        }
        AMTVSRWS => {
            return opvxx1(31, 403, 0)
        }
        AXXLAND => {
            return opvxx3(60, 130, 0)
        }
        AXXLANDC => {
            return opvxx3(60, 138, 0)
        }
        AXXLEQV => {
            return opvxx3(60, 186, 0)
        }
        AXXLNAND => {
            return opvxx3(60, 178, 0)
        }
        AXXLORC => {
            return opvxx3(60, 170, 0)
        }
        AXXLNOR => {
            return opvxx3(60, 162, 0)
        }
        AXXLOR | AXXLORQ => {
            return opvxx3(60, 146, 0)
        }
        AXXLXOR => {
            return opvxx3(60, 154, 0)
        }
        AXSMINJDP => {
            return opvxx3(60, 152, 0)
        }
        AXSMAXJDP => {
            return opvxx3(60, 144, 0)
        }
        AXXSEL => {
            return opvxx4(60, 3, 0)
        }
        AXXMRGHW => {
            return opvxx3(60, 18, 0)
        }
        AXXMRGLW => {
            return opvxx3(60, 50, 0)
        }
        AXXSPLTW => {
            return opvxx2(60, 164, 0)
        }
        AXXSPLTIB => {
            return opvcc(60, 360, 0, 0)
        }
        AXXPERM => {
            return opvxx3(60, 26, 0)
        }
        AXXPERMDI => {
            return opvxx3(60, 10, 0)
        }
        AXXSLDWI => {
            return opvxx3(60, 2, 0)
        }
        AXXBRQ => {
            return opvxx2_va(60, 475, 31)
        }
        AXXBRD => {
            return opvxx2_va(60, 475, 23)
        }
        AXXBRW => {
            return opvxx2_va(60, 475, 15)
        }
        AXXBRH => {
            return opvxx2_va(60, 475, 7)
        }
        AXSCVDPSP => {
            return opvxx2(60, 265, 0)
        }
        AXSCVSPDP => {
            return opvxx2(60, 329, 0)
        }
        AXSCVDPSPN => {
            return opvxx2(60, 267, 0)
        }
        AXSCVSPDPN => {
            return opvxx2(60, 331, 0)
        }
        AXVCVDPSP => {
            return opvxx2(60, 393, 0)
        }
        AXVCVSPDP => {
            return opvxx2(60, 457, 0)
        }
        AXSCVDPSXDS => {
            return opvxx2(60, 344, 0)
        }
        AXSCVDPSXWS => {
            return opvxx2(60, 88, 0)
        }
        AXSCVDPUXDS => {
            return opvxx2(60, 328, 0)
        }
        AXSCVDPUXWS => {
            return opvxx2(60, 72, 0)
        }
        AXSCVSXDDP => {
            return opvxx2(60, 376, 0)
        }
        AXSCVUXDDP => {
            return opvxx2(60, 360, 0)
        }
        AXSCVSXDSP => {
            return opvxx2(60, 312, 0)
        }
        AXSCVUXDSP => {
            return opvxx2(60, 296, 0)
        }
        AXVCVDPSXDS => {
            return opvxx2(60, 472, 0)
        }
        AXVCVDPSXWS => {
            return opvxx2(60, 216, 0)
        }
        AXVCVDPUXDS => {
            return opvxx2(60, 456, 0)
        }
        AXVCVDPUXWS => {
            return opvxx2(60, 200, 0)
        }
        AXVCVSPSXDS => {
            return opvxx2(60, 408, 0)
        }
        AXVCVSPSXWS => {
            return opvxx2(60, 152, 0)
        }
        AXVCVSPUXDS => {
            return opvxx2(60, 392, 0)
        }
        AXVCVSPUXWS => {
            return opvxx2(60, 136, 0)
        }
        AXVCVSXDDP => {
            return opvxx2(60, 504, 0)
        }
        AXVCVSXWDP => {
            return opvxx2(60, 248, 0)
        }
        AXVCVUXDDP => {
            return opvxx2(60, 488, 0)
        }
        AXVCVUXWDP => {
            return opvxx2(60, 232, 0)
        }
        AXVCVSXDSP => {
            return opvxx2(60, 440, 0)
        }
        AXVCVSXWSP => {
            return opvxx2(60, 184, 0)
        }
        AXVCVUXDSP => {
            return opvxx2(60, 424, 0)
        }
        AXVCVUXWSP => {
            return opvxx2(60, 168, 0)
        }
        AMADDHD => {
            return opvx(4, 48, 0, 0)
        }
        AMADDHDU => {
            return opvx(4, 49, 0, 0)
        }
        AMADDLD => {
            return opvx(4, 51, 0, 0)
        }
        AXOR => {
            return opvcc(31, 316, 0, 0)
        }
        AXORCC => {
            return opvcc(31, 316, 0, 1)
        }
    }
    c.ctxt.diag("bad r/r, r/r/r or r/r/r/r opcode %v", a)
    return 0
}

function (mutable c: &Ctxt9).opirrr(a: obj::As) -> uint32 {
    when a is {
        AVSLDOI => {
            return opvx(4, 44, 0, 0)
        }
    }
    c.ctxt.diag("bad i/r/r/r opcode %v", a)
    return 0
}

function (mutable c: &Ctxt9).opiirr(a: obj::As) -> uint32 {
    when a is {
        AVSHASIGMAW => {
            return opvx(4, 1666, 0, 0)
        }
        AVSHASIGMAD => {
            return opvx(4, 1730, 0, 0)
        }
    }
    c.ctxt.diag("bad i/i/r/r opcode %v", a)
    return 0
}

function (mutable c: &Ctxt9).opirr(a: obj::As) -> uint32 {
    when a is {
        AADD => {
            return opvcc(14, 0, 0, 0)
        }
        AADDC => {
            return opvcc(12, 0, 0, 0)
        }
        AADDCCC => {
            return opvcc(13, 0, 0, 0)
        }
        AADDIS => {
            return opvcc(15, 0, 0, 0)
        }
        AANDCC => {
            return opvcc(28, 0, 0, 0)
        }
        AANDISCC => {
            return opvcc(29, 0, 0, 0)
        }
        ABR => {
            return opvcc(18, 0, 0, 0)
        }
        ABL => {
            return opvcc(18, 0, 0, 0) | 1
        }
        obj::ADUFFZERO => {
            return opvcc(18, 0, 0, 0) | 1
        }
        obj::ADUFFCOPY => {
            return opvcc(18, 0, 0, 0) | 1
        }
        ABC => {
            return opvcc(16, 0, 0, 0)
        }
        ABCL => {
            return opvcc(16, 0, 0, 0) | 1
        }
        ABEQ => {
            return aop_rrr(16 << 26, BO_BCR, BI_EQ, 0)
        }
        ABGE => {
            return aop_rrr(16 << 26, BO_NOTBCR, BI_LT, 0)
        }
        ABGT => {
            return aop_rrr(16 << 26, BO_BCR, BI_GT, 0)
        }
        ABLE => {
            return aop_rrr(16 << 26, BO_NOTBCR, BI_GT, 0)
        }
        ABLT => {
            return aop_rrr(16 << 26, BO_BCR, BI_LT, 0)
        }
        ABNE => {
            return aop_rrr(16 << 26, BO_NOTBCR, BI_EQ, 0)
        }
        ABVC => {
            return aop_rrr(16 << 26, BO_NOTBCR, BI_FU, 0)
        }
        ABVS => {
            return aop_rrr(16 << 26, BO_BCR, BI_FU, 0)
        }
        ABDZ => {
            return aop_rrr(16 << 26, BO_NOTBCTR, 0, 0)
        }
        ABDNZ => {
            return aop_rrr(16 << 26, BO_BCTR, 0, 0)
        }
        ACMP => {
            return opvcc(11, 0, 0, 0) | (1 << 21)
        }
        ACMPU => {
            return opvcc(10, 0, 0, 0) | (1 << 21)
        }
        ACMPW => {
            return opvcc(11, 0, 0, 0)
        }
        ACMPWU => {
            return opvcc(10, 0, 0, 0)
        }
        ACMPEQB => {
            return opvcc(31, 224, 0, 0)
        }
        ALSW => {
            return opvcc(31, 597, 0, 0)
        }
        ACOPY => {
            return opvcc(31, 774, 0, 0)
        }
        APASTECC => {
            return opvcc(31, 902, 0, 1)
        }
        ADARN => {
            return opvcc(31, 755, 0, 0)
        }
        AMULLW | AMULLD => {
            return opvcc(7, 0, 0, 0)
        }
        AOR => {
            return opvcc(24, 0, 0, 0)
        }
        AORIS => {
            return opvcc(25, 0, 0, 0)
        }
        ARLWMI => {
            return opvcc(20, 0, 0, 0)
        }
        ARLWMICC => {
            return opvcc(20, 0, 0, 1)
        }
        ARLDMI => {
            return opmd(30, 3, 0)
        }
        ARLDMICC => {
            return opmd(30, 3, 1)
        }
        ARLDIMI => {
            return opmd(30, 3, 0)
        }
        ARLDIMICC => {
            return opmd(30, 3, 1)
        }
        ARLWNM => {
            return opvcc(21, 0, 0, 0)
        }
        ARLWNMCC => {
            return opvcc(21, 0, 0, 1)
        }
        ARLDCL => {
            return opmd(30, 0, 0)
        }
        ARLDCLCC => {
            return opmd(30, 0, 1)
        }
        ARLDCR => {
            return opmd(30, 1, 0)
        }
        ARLDCRCC => {
            return opmd(30, 1, 1)
        }
        ARLDC => {
            return opmd(30, 2, 0)
        }
        ARLDCCC => {
            return opmd(30, 2, 1)
        }
        ASRAW => {
            return opvcc(31, 824, 0, 0)
        }
        ASRAWCC => {
            return opvcc(31, 824, 0, 1)
        }
        ASRAD => {
            return opvcc(31, 413 << 1, 0, 0)
        }
        ASRADCC => {
            return opvcc(31, 413 << 1, 0, 1)
        }
        AEXTSWSLI => {
            return opvcc(31, 445, 0, 0)
        }
        AEXTSWSLICC => {
            return opvcc(31, 445, 0, 1)
        }
        ASTSW => {
            return opvcc(31, 725, 0, 0)
        }
        ASUBC => {
            return opvcc(8, 0, 0, 0)
        }
        ATW => {
            return opvcc(3, 0, 0, 0)
        }
        ATD => {
            return opvcc(2, 0, 0, 0)
        }
        AVSPLTB => {
            return opvx(4, 524, 0, 0)
        }
        AVSPLTH => {
            return opvx(4, 588, 0, 0)
        }
        AVSPLTW => {
            return opvx(4, 652, 0, 0)
        }
        AVSPLTISB => {
            return opvx(4, 780, 0, 0)
        }
        AVSPLTISH => {
            return opvx(4, 844, 0, 0)
        }
        AVSPLTISW => {
            return opvx(4, 908, 0, 0)
        }
        AFTDIV => {
            return opvcc(63, 128, 0, 0)
        }
        AFTSQRT => {
            return opvcc(63, 160, 0, 0)
        }
        AXOR => {
            return opvcc(26, 0, 0, 0)
        }
        AXORIS => {
            return opvcc(27, 0, 0, 0)
        }
    }
    c.ctxt.diag("bad opcode i/r or i/r/r %v", a)
    return 0
}

// load o(a),d
function (mutable c: &Ctxt9).opload(a: obj::As) -> uint32 {
    when a is {
        AMOVD => {
            return opvcc(58, 0, 0, 0)
        }
        AMOVDU => {
            return opvcc(58, 0, 0, 1)
        }
        AMOVWZ => {
            return opvcc(32, 0, 0, 0)
        }
        AMOVWZU => {
            return opvcc(33, 0, 0, 0)
        }
        AMOVW => {
            return opvcc(58, 0, 0, 0) | (1 << 1)
        }
        ALXV => {
            return opdq(61, 1, 0)
        }
        ALXVL => {
            return opvxx1(31, 269, 0)
        }
        ALXVLL => {
            return opvxx1(31, 301, 0)
        }
        ALXVX => {
            return opvxx1(31, 268, 0)
        }
        AMOVB | AMOVBZ => {
            return opvcc(34, 0, 0, 0)
        }
        AMOVBU | AMOVBZU => {
            return opvcc(35, 0, 0, 0)
        }
        AFMOVD => {
            return opvcc(50, 0, 0, 0)
        }
        AFMOVDU => {
            return opvcc(51, 0, 0, 0)
        }
        AFMOVS => {
            return opvcc(48, 0, 0, 0)
        }
        AFMOVSU => {
            return opvcc(49, 0, 0, 0)
        }
        AMOVH => {
            return opvcc(42, 0, 0, 0)
        }
        AMOVHU => {
            return opvcc(43, 0, 0, 0)
        }
        AMOVHZ => {
            return opvcc(40, 0, 0, 0)
        }
        AMOVHZU => {
            return opvcc(41, 0, 0, 0)
        }
        AMOVMW => {
            return opvcc(46, 0, 0, 0)
        }
    }
    c.ctxt.diag("bad load opcode %v", a)
    return 0
}

// indexed load a(b),d
function (mutable c: &Ctxt9).oploadx(a: obj::As) -> uint32 {
    when a is {
        AMOVWZ => {
            return opvcc(31, 23, 0, 0)
        }
        AMOVWZU => {
            return opvcc(31, 55, 0, 0)
        }
        AMOVW => {
            return opvcc(31, 341, 0, 0)
        }
        AMOVWU => {
            return opvcc(31, 373, 0, 0)
        }
        AMOVB | AMOVBZ => {
            return opvcc(31, 87, 0, 0)
        }
        AMOVBU | AMOVBZU => {
            return opvcc(31, 119, 0, 0)
        }
        AFMOVD => {
            return opvcc(31, 599, 0, 0)
        }
        AFMOVDU => {
            return opvcc(31, 631, 0, 0)
        }
        AFMOVS => {
            return opvcc(31, 535, 0, 0)
        }
        AFMOVSU => {
            return opvcc(31, 567, 0, 0)
        }
        AFMOVSX => {
            return opvcc(31, 855, 0, 0)
        }
        AFMOVSZ => {
            return opvcc(31, 887, 0, 0)
        }
        AMOVH => {
            return opvcc(31, 343, 0, 0)
        }
        AMOVHU => {
            return opvcc(31, 375, 0, 0)
        }
        AMOVHBR => {
            return opvcc(31, 790, 0, 0)
        }
        AMOVWBR => {
            return opvcc(31, 534, 0, 0)
        }
        AMOVDBR => {
            return opvcc(31, 532, 0, 0)
        }
        AMOVHZ => {
            return opvcc(31, 279, 0, 0)
        }
        AMOVHZU => {
            return opvcc(31, 311, 0, 0)
        }
        ALBAR => {
            return opvcc(31, 52, 0, 0)
        }
        ALHAR => {
            return opvcc(31, 116, 0, 0)
        }
        ALWAR => {
            return opvcc(31, 20, 0, 0)
        }
        ALDAR => {
            return opvcc(31, 84, 0, 0)
        }
        ALSW => {
            return opvcc(31, 533, 0, 0)
        }
        AMOVD => {
            return opvcc(31, 21, 0, 0)
        }
        AMOVDU => {
            return opvcc(31, 53, 0, 0)
        }
        ALVEBX => {
            return opvcc(31, 7, 0, 0)
        }
        ALVEHX => {
            return opvcc(31, 39, 0, 0)
        }
        ALVEWX => {
            return opvcc(31, 71, 0, 0)
        }
        ALVX => {
            return opvcc(31, 103, 0, 0)
        }
        ALVXL => {
            return opvcc(31, 359, 0, 0)
        }
        ALVSL => {
            return opvcc(31, 6, 0, 0)
        }
        ALVSR => {
            return opvcc(31, 38, 0, 0)
        }
        ALXVX => {
            return opvxx1(31, 268, 0)
        }
        ALXVD2_X => {
            return opvxx1(31, 844, 0)
        }
        ALXVW4_X => {
            return opvxx1(31, 780, 0)
        }
        ALXVH8_X => {
            return opvxx1(31, 812, 0)
        }
        ALXVB16_X => {
            return opvxx1(31, 876, 0)
        }
        ALXVDSX => {
            return opvxx1(31, 332, 0)
        }
        ALXSDX => {
            return opvxx1(31, 588, 0)
        }
        ALXSIWAX => {
            return opvxx1(31, 76, 0)
        }
        ALXSIWZX => {
            return opvxx1(31, 12, 0)
        }
    }
    c.ctxt.diag("bad loadx opcode %v", a)
    return 0
}

// store s,o(d)
function (mutable c: &Ctxt9).opstore(a: obj::As) -> uint32 {
    when a is {
        AMOVB | AMOVBZ => {
            return opvcc(38, 0, 0, 0)
        }
        AMOVBU | AMOVBZU => {
            return opvcc(39, 0, 0, 0)
        }
        AFMOVD => {
            return opvcc(54, 0, 0, 0)
        }
        AFMOVDU => {
            return opvcc(55, 0, 0, 0)
        }
        AFMOVS => {
            return opvcc(52, 0, 0, 0)
        }
        AFMOVSU => {
            return opvcc(53, 0, 0, 0)
        }
        AMOVHZ | AMOVH => {
            return opvcc(44, 0, 0, 0)
        }
        AMOVHZU | AMOVHU => {
            return opvcc(45, 0, 0, 0)
        }
        AMOVMW => {
            return opvcc(47, 0, 0, 0)
        }
        ASTSW => {
            return opvcc(31, 725, 0, 0)
        }
        AMOVWZ | AMOVW => {
            return opvcc(36, 0, 0, 0)
        }
        AMOVWZU | AMOVWU => {
            return opvcc(37, 0, 0, 0)
        }
        AMOVD => {
            return opvcc(62, 0, 0, 0)
        }
        AMOVDU => {
            return opvcc(62, 0, 0, 1)
        }
        ASTXV => {
            return opdq(61, 5, 0)
        }
        ASTXVL => {
            return opvxx1(31, 397, 0)
        }
        ASTXVLL => {
            return opvxx1(31, 429, 0)
        }
        ASTXVX => {
            return opvxx1(31, 396, 0)
        }
    }
    c.ctxt.diag("unknown store opcode %v", a)
    return 0
}

// indexed store s,a(b)
function (mutable c: &Ctxt9).opstorex(a: obj::As) -> uint32 {
    when a is {
        AMOVB | AMOVBZ => {
            return opvcc(31, 215, 0, 0)
        }
        AMOVBU | AMOVBZU => {
            return opvcc(31, 247, 0, 0)
        }
        AFMOVD => {
            return opvcc(31, 727, 0, 0)
        }
        AFMOVDU => {
            return opvcc(31, 759, 0, 0)
        }
        AFMOVS => {
            return opvcc(31, 663, 0, 0)
        }
        AFMOVSU => {
            return opvcc(31, 695, 0, 0)
        }
        AFMOVSX => {
            return opvcc(31, 983, 0, 0)
        }
        AMOVHZ | AMOVH => {
            return opvcc(31, 407, 0, 0)
        }
        AMOVHBR => {
            return opvcc(31, 918, 0, 0)
        }
        AMOVHZU | AMOVHU => {
            return opvcc(31, 439, 0, 0)
        }
        AMOVWZ | AMOVW => {
            return opvcc(31, 151, 0, 0)
        }
        AMOVWZU | AMOVWU => {
            return opvcc(31, 183, 0, 0)
        }
        ASTSW => {
            return opvcc(31, 661, 0, 0)
        }
        AMOVWBR => {
            return opvcc(31, 662, 0, 0)
        }
        AMOVDBR => {
            return opvcc(31, 660, 0, 0)
        }
        ASTBCCC => {
            return opvcc(31, 694, 0, 1)
        }
        ASTHCCC => {
            return opvcc(31, 726, 0, 1)
        }
        ASTWCCC => {
            return opvcc(31, 150, 0, 1)
        }
        ASTDCCC => {
            return opvcc(31, 214, 0, 1)
        }
        AMOVD => {
            return opvcc(31, 149, 0, 0)
        }
        AMOVDU => {
            return opvcc(31, 181, 0, 0)
        }
        ASTVEBX => {
            return opvcc(31, 135, 0, 0)
        }
        ASTVEHX => {
            return opvcc(31, 167, 0, 0)
        }
        ASTVEWX => {
            return opvcc(31, 199, 0, 0)
        }
        ASTVX => {
            return opvcc(31, 231, 0, 0)
        }
        ASTVXL => {
            return opvcc(31, 487, 0, 0)
        }
        ASTXVX => {
            return opvxx1(31, 396, 0)
        }
        ASTXVD2_X => {
            return opvxx1(31, 972, 0)
        }
        ASTXVW4_X => {
            return opvxx1(31, 908, 0)
        }
        ASTXVH8_X => {
            return opvxx1(31, 940, 0)
        }
        ASTXVB16_X => {
            return opvxx1(31, 1004, 0)
        }
        ASTXSDX => {
            return opvxx1(31, 716, 0)
        }
        ASTXSIWX => {
            return opvxx1(31, 140, 0)
        }
    }
    c.ctxt.diag("unknown storex opcode %v", a)
    return 0
}
