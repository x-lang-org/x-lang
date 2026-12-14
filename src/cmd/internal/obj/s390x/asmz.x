// Based on cmd/internal/obj/ppc64/asm9.go.
//
//    Copyright © 1994-1999 Lucent Technologies Inc.  All rights reserved.
//    Portions Copyright © 1995-1997 C H Forsyth (forsyth@terzarima.net)
//    Portions Copyright © 1997-1999 Vita Nuova Limited
//    Portions Copyright © 2000-2008 Vita Nuova Holdings Limited (www.vitanuova.com)
//    Portions Copyright © 2004,2006 Bruce Ellis
//    Portions Copyright © 2005-2007 C H Forsyth (forsyth@terzarima.net)
//    Revisions Copyright © 2000-2008 Lucent Technologies Inc. and others
//    Portions Copyright © 2009 The Go Authors. All rights reserved.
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

// Translated from go1.27.5 src/cmd/internal/obj/s390x/asmz.go
module s390x

import cmd.internal.obj
import cmd.internal.objabi
import fmt
import log
import math
import slices

// Ctxtz holds state while assembling a single function.
// Each function gets a fresh ctxtz.
// This allows for multiple functions to be safely concurrently assembled.
struct Ctxtz {
    ctxt: &obj::Link,
    newprog: obj::ProgAlloc,
    cursym: &obj::LSym,
    autosize: int32,
    instoffset: int64,
    pc: int64,
}

// instruction layout.
const FUNC_ALIGN = 16

export struct Optab {
    as: obj::As,
    i: uint8,
    a1: uint8,
    a2: uint8,
    a3: uint8,
    a4: uint8,
    a5: uint8,
    a6: uint8,
}

let mutable optab: [Optab] = [
    Optab { i: 0, as: obj::ATEXT, a1: C_ADDR, a6: C_TEXTSIZE },
    Optab { i: 0, as: obj::ATEXT, a1: C_ADDR, a3: C_LCON, a6: C_TEXTSIZE },
    Optab { i: 0, as: obj::APCDATA, a1: C_LCON, a6: C_LCON },
    Optab { i: 0, as: obj::AFUNCDATA, a1: C_SCON, a6: C_ADDR }, Optab { i: 0, as: obj::ANOP },
    Optab { i: 0, as: obj::ANOP, a1: C_SAUTO },
    Optab { i: 1, as: AMOVD, a1: C_REG, a6: C_REG },
    Optab { i: 1, as: AMOVB, a1: C_REG, a6: C_REG },
    Optab { i: 1, as: AMOVBZ, a1: C_REG, a6: C_REG },
    Optab { i: 1, as: AMOVW, a1: C_REG, a6: C_REG },
    Optab { i: 1, as: AMOVWZ, a1: C_REG, a6: C_REG },
    Optab { i: 1, as: AFMOVD, a1: C_FREG, a6: C_FREG },
    Optab { i: 1, as: AMOVDBR, a1: C_REG, a6: C_REG },
    Optab { i: 26, as: AMOVD, a1: C_LACON, a6: C_REG },
    Optab { i: 26, as: AMOVW, a1: C_LACON, a6: C_REG },
    Optab { i: 26, as: AMOVWZ, a1: C_LACON, a6: C_REG },
    Optab { i: 3, as: AMOVD, a1: C_DCON, a6: C_REG },
    Optab { i: 3, as: AMOVW, a1: C_DCON, a6: C_REG },
    Optab { i: 3, as: AMOVWZ, a1: C_DCON, a6: C_REG },
    Optab { i: 3, as: AMOVB, a1: C_DCON, a6: C_REG },
    Optab { i: 3, as: AMOVBZ, a1: C_DCON, a6: C_REG },
    Optab { i: 72, as: AMOVD, a1: C_SCON, a6: C_LAUTO },
    Optab { i: 72, as: AMOVD, a1: C_ADDCON, a6: C_LAUTO },
    Optab { i: 72, as: AMOVW, a1: C_SCON, a6: C_LAUTO },
    Optab { i: 72, as: AMOVW, a1: C_ADDCON, a6: C_LAUTO },
    Optab { i: 72, as: AMOVWZ, a1: C_SCON, a6: C_LAUTO },
    Optab { i: 72, as: AMOVWZ, a1: C_ADDCON, a6: C_LAUTO },
    Optab { i: 72, as: AMOVB, a1: C_SCON, a6: C_LAUTO },
    Optab { i: 72, as: AMOVB, a1: C_ADDCON, a6: C_LAUTO },
    Optab { i: 72, as: AMOVBZ, a1: C_SCON, a6: C_LAUTO },
    Optab { i: 72, as: AMOVBZ, a1: C_ADDCON, a6: C_LAUTO },
    Optab { i: 72, as: AMOVD, a1: C_SCON, a6: C_LOREG },
    Optab { i: 72, as: AMOVD, a1: C_ADDCON, a6: C_LOREG },
    Optab { i: 72, as: AMOVW, a1: C_SCON, a6: C_LOREG },
    Optab { i: 72, as: AMOVW, a1: C_ADDCON, a6: C_LOREG },
    Optab { i: 72, as: AMOVWZ, a1: C_SCON, a6: C_LOREG },
    Optab { i: 72, as: AMOVWZ, a1: C_ADDCON, a6: C_LOREG },
    Optab { i: 72, as: AMOVB, a1: C_SCON, a6: C_LOREG },
    Optab { i: 72, as: AMOVB, a1: C_ADDCON, a6: C_LOREG },
    Optab { i: 72, as: AMOVBZ, a1: C_SCON, a6: C_LOREG },
    Optab { i: 72, as: AMOVBZ, a1: C_ADDCON, a6: C_LOREG },
    Optab { i: 35, as: AMOVD, a1: C_REG, a6: C_LAUTO },
    Optab { i: 35, as: AMOVW, a1: C_REG, a6: C_LAUTO },
    Optab { i: 35, as: AMOVWZ, a1: C_REG, a6: C_LAUTO },
    Optab { i: 35, as: AMOVBZ, a1: C_REG, a6: C_LAUTO },
    Optab { i: 35, as: AMOVB, a1: C_REG, a6: C_LAUTO },
    Optab { i: 35, as: AMOVDBR, a1: C_REG, a6: C_LAUTO },
    Optab { i: 35, as: AMOVHBR, a1: C_REG, a6: C_LAUTO },
    Optab { i: 35, as: AMOVD, a1: C_REG, a6: C_LOREG },
    Optab { i: 35, as: AMOVW, a1: C_REG, a6: C_LOREG },
    Optab { i: 35, as: AMOVWZ, a1: C_REG, a6: C_LOREG },
    Optab { i: 35, as: AMOVBZ, a1: C_REG, a6: C_LOREG },
    Optab { i: 35, as: AMOVB, a1: C_REG, a6: C_LOREG },
    Optab { i: 35, as: AMOVDBR, a1: C_REG, a6: C_LOREG },
    Optab { i: 35, as: AMOVHBR, a1: C_REG, a6: C_LOREG },
    Optab { i: 74, as: AMOVD, a1: C_REG, a6: C_ADDR },
    Optab { i: 74, as: AMOVW, a1: C_REG, a6: C_ADDR },
    Optab { i: 74, as: AMOVWZ, a1: C_REG, a6: C_ADDR },
    Optab { i: 74, as: AMOVBZ, a1: C_REG, a6: C_ADDR },
    Optab { i: 74, as: AMOVB, a1: C_REG, a6: C_ADDR },
    Optab { i: 36, as: AMOVD, a1: C_LAUTO, a6: C_REG },
    Optab { i: 36, as: AMOVW, a1: C_LAUTO, a6: C_REG },
    Optab { i: 36, as: AMOVWZ, a1: C_LAUTO, a6: C_REG },
    Optab { i: 36, as: AMOVBZ, a1: C_LAUTO, a6: C_REG },
    Optab { i: 36, as: AMOVB, a1: C_LAUTO, a6: C_REG },
    Optab { i: 36, as: AMOVDBR, a1: C_LAUTO, a6: C_REG },
    Optab { i: 36, as: AMOVHBR, a1: C_LAUTO, a6: C_REG },
    Optab { i: 36, as: AMOVD, a1: C_LOREG, a6: C_REG },
    Optab { i: 36, as: AMOVW, a1: C_LOREG, a6: C_REG },
    Optab { i: 36, as: AMOVWZ, a1: C_LOREG, a6: C_REG },
    Optab { i: 36, as: AMOVBZ, a1: C_LOREG, a6: C_REG },
    Optab { i: 36, as: AMOVB, a1: C_LOREG, a6: C_REG },
    Optab { i: 36, as: AMOVDBR, a1: C_LOREG, a6: C_REG },
    Optab { i: 36, as: AMOVHBR, a1: C_LOREG, a6: C_REG },
    Optab { i: 75, as: AMOVD, a1: C_ADDR, a6: C_REG },
    Optab { i: 75, as: AMOVW, a1: C_ADDR, a6: C_REG },
    Optab { i: 75, as: AMOVWZ, a1: C_ADDR, a6: C_REG },
    Optab { i: 75, as: AMOVBZ, a1: C_ADDR, a6: C_REG },
    Optab { i: 75, as: AMOVB, a1: C_ADDR, a6: C_REG },
    Optab { i: 99, as: ALAAG, a1: C_REG, a2: C_REG, a6: C_LOREG },
    Optab { i: 2, as: AADD, a1: C_REG, a2: C_REG, a6: C_REG },
    Optab { i: 2, as: AADD, a1: C_REG, a6: C_REG },
    Optab { i: 22, as: AADD, a1: C_LCON, a2: C_REG, a6: C_REG },
    Optab { i: 22, as: AADD, a1: C_LCON, a6: C_REG },
    Optab { i: 12, as: AADD, a1: C_LOREG, a6: C_REG },
    Optab { i: 12, as: AADD, a1: C_LAUTO, a6: C_REG },
    Optab { i: 21, as: ASUB, a1: C_LCON, a2: C_REG, a6: C_REG },
    Optab { i: 21, as: ASUB, a1: C_LCON, a6: C_REG },
    Optab { i: 12, as: ASUB, a1: C_LOREG, a6: C_REG },
    Optab { i: 12, as: ASUB, a1: C_LAUTO, a6: C_REG },
    Optab { i: 4, as: AMULHD, a1: C_REG, a6: C_REG },
    Optab { i: 4, as: AMULHD, a1: C_REG, a2: C_REG, a6: C_REG },
    Optab { i: 62, as: AMLGR, a1: C_REG, a6: C_REG },
    Optab { i: 2, as: ADIVW, a1: C_REG, a2: C_REG, a6: C_REG },
    Optab { i: 2, as: ADIVW, a1: C_REG, a6: C_REG },
    Optab { i: 10, as: ASUB, a1: C_REG, a2: C_REG, a6: C_REG },
    Optab { i: 10, as: ASUB, a1: C_REG, a6: C_REG },
    Optab { i: 47, as: ANEG, a1: C_REG, a6: C_REG }, Optab { i: 47, as: ANEG, a6: C_REG },
    Optab { i: 6, as: AAND, a1: C_REG, a2: C_REG, a6: C_REG },
    Optab { i: 6, as: AAND, a1: C_REG, a6: C_REG },
    Optab { i: 23, as: AAND, a1: C_LCON, a6: C_REG },
    Optab { i: 12, as: AAND, a1: C_LOREG, a6: C_REG },
    Optab { i: 12, as: AAND, a1: C_LAUTO, a6: C_REG },
    Optab { i: 6, as: AANDW, a1: C_REG, a2: C_REG, a6: C_REG },
    Optab { i: 6, as: AANDW, a1: C_REG, a6: C_REG },
    Optab { i: 24, as: AANDW, a1: C_LCON, a6: C_REG },
    Optab { i: 12, as: AANDW, a1: C_LOREG, a6: C_REG },
    Optab { i: 12, as: AANDW, a1: C_LAUTO, a6: C_REG },
    Optab { i: 7, as: ASLD, a1: C_REG, a6: C_REG },
    Optab { i: 7, as: ASLD, a1: C_REG, a2: C_REG, a6: C_REG },
    Optab { i: 7, as: ASLD, a1: C_SCON, a2: C_REG, a6: C_REG },
    Optab { i: 7, as: ASLD, a1: C_SCON, a6: C_REG },
    Optab { i: 13, as: ARNSBG, a1: C_SCON, a3: C_SCON, a4: C_SCON, a5: C_REG, a6: C_REG },
    Optab { i: 79, as: ACSG, a1: C_REG, a2: C_REG, a6: C_SOREG },
    Optab { i: 32, as: AFADD, a1: C_FREG, a6: C_FREG },
    Optab { i: 33, as: AFABS, a1: C_FREG, a6: C_FREG }, Optab { i: 33, as: AFABS, a6: C_FREG },
    Optab { i: 34, as: AFMADD, a1: C_FREG, a2: C_FREG, a6: C_FREG },
    Optab { i: 32, as: AFMUL, a1: C_FREG, a6: C_FREG },
    Optab { i: 36, as: AFMOVD, a1: C_LAUTO, a6: C_FREG },
    Optab { i: 36, as: AFMOVD, a1: C_LOREG, a6: C_FREG },
    Optab { i: 75, as: AFMOVD, a1: C_ADDR, a6: C_FREG },
    Optab { i: 35, as: AFMOVD, a1: C_FREG, a6: C_LAUTO },
    Optab { i: 35, as: AFMOVD, a1: C_FREG, a6: C_LOREG },
    Optab { i: 74, as: AFMOVD, a1: C_FREG, a6: C_ADDR },
    Optab { i: 67, as: AFMOVD, a1: C_ZCON, a6: C_FREG },
    Optab { i: 81, as: ALDGR, a1: C_REG, a6: C_FREG },
    Optab { i: 81, as: ALGDR, a1: C_FREG, a6: C_REG },
    Optab { i: 82, as: ACEFBRA, a1: C_REG, a6: C_FREG },
    Optab { i: 83, as: ACFEBRA, a1: C_FREG, a6: C_REG },
    Optab { i: 48, as: AFIEBR, a1: C_SCON, a2: C_FREG, a6: C_FREG },
    Optab { i: 49, as: ACPSDR, a1: C_FREG, a2: C_FREG, a6: C_FREG },
    Optab { i: 50, as: ALTDBR, a1: C_FREG, a6: C_FREG },
    Optab { i: 51, as: ATCDB, a1: C_FREG, a6: C_SCON },
    Optab { i: 19, as: AMOVD, a1: C_SYMADDR, a6: C_REG },
    Optab { i: 93, as: AMOVD, a1: C_GOTADDR, a6: C_REG },
    Optab { i: 94, as: AMOVD, a1: C_TLS_LE, a6: C_REG },
    Optab { i: 95, as: AMOVD, a1: C_TLS_IE, a6: C_REG }, Optab { i: 5, as: ASYSCALL },
    Optab { i: 77, as: ASYSCALL, a1: C_SCON }, Optab { i: 16, as: ABEQ, a6: C_SBRA },
    Optab { i: 16, as: ABRC, a1: C_SCON, a6: C_SBRA }, Optab { i: 11, as: ABR, a6: C_LBRA },
    Optab { i: 16, as: ABC, a1: C_SCON, a2: C_REG, a6: C_LBRA },
    Optab { i: 18, as: ABR, a6: C_REG }, Optab { i: 18, as: ABR, a1: C_REG, a6: C_REG },
    Optab { i: 15, as: ABR, a6: C_ZOREG }, Optab { i: 15, as: ABC, a6: C_ZOREG },
    Optab { i: 89, as: ACGRJ, a1: C_SCON, a2: C_REG, a3: C_REG, a6: C_SBRA },
    Optab { i: 89, as: ACMPBEQ, a1: C_REG, a2: C_REG, a6: C_SBRA },
    Optab { i: 89, as: ACLGRJ, a1: C_SCON, a2: C_REG, a3: C_REG, a6: C_SBRA },
    Optab { i: 89, as: ACMPUBEQ, a1: C_REG, a2: C_REG, a6: C_SBRA },
    Optab { i: 90, as: ACGIJ, a1: C_SCON, a2: C_REG, a3: C_ADDCON, a6: C_SBRA },
    Optab { i: 90, as: ACGIJ, a1: C_SCON, a2: C_REG, a3: C_SCON, a6: C_SBRA },
    Optab { i: 90, as: ACMPBEQ, a1: C_REG, a3: C_ADDCON, a6: C_SBRA },
    Optab { i: 90, as: ACMPBEQ, a1: C_REG, a3: C_SCON, a6: C_SBRA },
    Optab { i: 90, as: ACLGIJ, a1: C_SCON, a2: C_REG, a3: C_ADDCON, a6: C_SBRA },
    Optab { i: 90, as: ACMPUBEQ, a1: C_REG, a3: C_ANDCON, a6: C_SBRA },
    Optab { i: 41, as: ABRCT, a1: C_REG, a6: C_SBRA },
    Optab { i: 41, as: ABRCTG, a1: C_REG, a6: C_SBRA },
    Optab { i: 17, as: AMOVDEQ, a1: C_REG, a6: C_REG },
    Optab { i: 25, as: ALOCGR, a1: C_SCON, a2: C_REG, a6: C_REG },
    Optab { i: 8, as: AFLOGR, a1: C_REG, a6: C_REG },
    Optab { i: 9, as: APOPCNT, a1: C_REG, a6: C_REG },
    Optab { i: 70, as: ACMP, a1: C_REG, a6: C_REG },
    Optab { i: 71, as: ACMP, a1: C_REG, a6: C_LCON },
    Optab { i: 70, as: ACMPU, a1: C_REG, a6: C_REG },
    Optab { i: 71, as: ACMPU, a1: C_REG, a6: C_LCON },
    Optab { i: 70, as: AFCMPO, a1: C_FREG, a6: C_FREG },
    Optab { i: 70, as: AFCMPO, a1: C_FREG, a2: C_REG, a6: C_FREG },
    Optab { i: 91, as: ATMHH, a1: C_REG, a6: C_ANDCON }, Optab { i: 92, as: AIPM, a1: C_REG },
    Optab { i: 76, as: ASPM, a1: C_REG }, Optab { i: 68, as: AMOVW, a1: C_AREG, a6: C_REG },
    Optab { i: 68, as: AMOVWZ, a1: C_AREG, a6: C_REG },
    Optab { i: 69, as: AMOVW, a1: C_REG, a6: C_AREG },
    Optab { i: 69, as: AMOVWZ, a1: C_REG, a6: C_AREG },
    Optab { i: 96, as: ACLEAR, a1: C_LCON, a6: C_LOREG },
    Optab { i: 96, as: ACLEAR, a1: C_LCON, a6: C_LAUTO },
    Optab { i: 97, as: ASTMG, a1: C_REG, a2: C_REG, a6: C_LOREG },
    Optab { i: 97, as: ASTMG, a1: C_REG, a2: C_REG, a6: C_LAUTO },
    Optab { i: 98, as: ALMG, a1: C_LOREG, a2: C_REG, a6: C_REG },
    Optab { i: 98, as: ALMG, a1: C_LAUTO, a2: C_REG, a6: C_REG },
    Optab { i: 40, as: ABYTE, a1: C_SCON }, Optab { i: 40, as: AWORD, a1: C_LCON },
    Optab { i: 31, as: ADWORD, a1: C_LCON }, Optab { i: 31, as: ADWORD, a1: C_DCON },
    Optab { i: 80, as: ASYNC }, Optab { i: 88, as: ASTCK, a6: C_SAUTO },
    Optab { i: 88, as: ASTCK, a6: C_SOREG },
    Optab { i: 84, as: AMVC, a1: C_SCON, a3: C_LOREG, a6: C_LOREG },
    Optab { i: 84, as: AMVC, a1: C_SCON, a3: C_LOREG, a6: C_LAUTO },
    Optab { i: 84, as: AMVC, a1: C_SCON, a3: C_LAUTO, a6: C_LAUTO },
    Optab { i: 85, as: ALARL, a1: C_LCON, a6: C_REG },
    Optab { i: 85, as: ALARL, a1: C_SYMADDR, a6: C_REG },
    Optab { i: 86, as: ALA, a1: C_SOREG, a6: C_REG },
    Optab { i: 86, as: ALA, a1: C_SAUTO, a6: C_REG },
    Optab { i: 87, as: AEXRL, a1: C_SYMADDR, a6: C_REG }, Optab { i: 78, as: obj::AUNDEF },
    Optab { i: 73, as: ABRRK }, Optab { i: 66, as: ANOPH },
    Optab { i: 124, as: AKM, a1: C_REG, a6: C_REG },
    Optab { i: 125, as: AKDSA, a1: C_REG, a6: C_REG },
    Optab { i: 126, as: AKMA, a1: C_REG, a2: C_REG, a6: C_REG },
    Optab { i: 100, as: AVST, a1: C_VREG, a6: C_SOREG },
    Optab { i: 100, as: AVST, a1: C_VREG, a6: C_SAUTO },
    Optab { i: 100, as: AVSTEG, a1: C_SCON, a2: C_VREG, a6: C_SOREG },
    Optab { i: 100, as: AVSTEG, a1: C_SCON, a2: C_VREG, a6: C_SAUTO },
    Optab { i: 101, as: AVL, a1: C_SOREG, a6: C_VREG },
    Optab { i: 101, as: AVL, a1: C_SAUTO, a6: C_VREG },
    Optab { i: 101, as: AVLEG, a1: C_SCON, a3: C_SOREG, a6: C_VREG },
    Optab { i: 101, as: AVLEG, a1: C_SCON, a3: C_SAUTO, a6: C_VREG },
    Optab { i: 102, as: AVSCEG, a1: C_SCON, a2: C_VREG, a6: C_SOREG },
    Optab { i: 102, as: AVSCEG, a1: C_SCON, a2: C_VREG, a6: C_SAUTO },
    Optab { i: 103, as: AVGEG, a1: C_SCON, a3: C_SOREG, a6: C_VREG },
    Optab { i: 103, as: AVGEG, a1: C_SCON, a3: C_SAUTO, a6: C_VREG },
    Optab { i: 104, as: AVESLG, a1: C_SCON, a2: C_VREG, a6: C_VREG },
    Optab { i: 104, as: AVESLG, a1: C_REG, a2: C_VREG, a6: C_VREG },
    Optab { i: 104, as: AVESLG, a1: C_SCON, a6: C_VREG },
    Optab { i: 104, as: AVESLG, a1: C_REG, a6: C_VREG },
    Optab { i: 104, as: AVLGVG, a1: C_SCON, a2: C_VREG, a6: C_REG },
    Optab { i: 104, as: AVLGVG, a1: C_REG, a2: C_VREG, a6: C_REG },
    Optab { i: 104, as: AVLVGG, a1: C_SCON, a2: C_REG, a6: C_VREG },
    Optab { i: 104, as: AVLVGG, a1: C_REG, a2: C_REG, a6: C_VREG },
    Optab { i: 105, as: AVSTM, a1: C_VREG, a2: C_VREG, a6: C_SOREG },
    Optab { i: 105, as: AVSTM, a1: C_VREG, a2: C_VREG, a6: C_SAUTO },
    Optab { i: 106, as: AVLM, a1: C_SOREG, a2: C_VREG, a6: C_VREG },
    Optab { i: 106, as: AVLM, a1: C_SAUTO, a2: C_VREG, a6: C_VREG },
    Optab { i: 107, as: AVSTL, a1: C_REG, a2: C_VREG, a6: C_SOREG },
    Optab { i: 107, as: AVSTL, a1: C_REG, a2: C_VREG, a6: C_SAUTO },
    Optab { i: 108, as: AVLL, a1: C_REG, a3: C_SOREG, a6: C_VREG },
    Optab { i: 108, as: AVLL, a1: C_REG, a3: C_SAUTO, a6: C_VREG },
    Optab { i: 109, as: AVGBM, a1: C_ANDCON, a6: C_VREG },
    Optab { i: 109, as: AVZERO, a6: C_VREG },
    Optab { i: 109, as: AVREPIG, a1: C_ADDCON, a6: C_VREG },
    Optab { i: 109, as: AVREPIG, a1: C_SCON, a6: C_VREG },
    Optab { i: 109, as: AVLEIG, a1: C_SCON, a3: C_ADDCON, a6: C_VREG },
    Optab { i: 109, as: AVLEIG, a1: C_SCON, a3: C_SCON, a6: C_VREG },
    Optab { i: 110, as: AVGMG, a1: C_SCON, a3: C_SCON, a6: C_VREG },
    Optab { i: 111, as: AVREPG, a1: C_UCON, a2: C_VREG, a6: C_VREG },
    Optab { i: 112, as: AVERIMG, a1: C_SCON, a2: C_VREG, a3: C_VREG, a6: C_VREG },
    Optab { i: 112, as: AVSLDB, a1: C_SCON, a2: C_VREG, a3: C_VREG, a6: C_VREG },
    Optab { i: 113, as: AVFTCIDB, a1: C_SCON, a2: C_VREG, a6: C_VREG },
    Optab { i: 114, as: AVLR, a1: C_VREG, a6: C_VREG },
    Optab { i: 115, as: AVECG, a1: C_VREG, a6: C_VREG },
    Optab { i: 117, as: AVCEQG, a1: C_VREG, a2: C_VREG, a6: C_VREG },
    Optab { i: 117, as: AVFAEF, a1: C_VREG, a2: C_VREG, a6: C_VREG },
    Optab { i: 117, as: AVPKSG, a1: C_VREG, a2: C_VREG, a6: C_VREG },
    Optab { i: 118, as: AVAQ, a1: C_VREG, a2: C_VREG, a6: C_VREG },
    Optab { i: 118, as: AVAQ, a1: C_VREG, a6: C_VREG },
    Optab { i: 118, as: AVNOT, a1: C_VREG, a6: C_VREG },
    Optab { i: 123, as: AVPDI, a1: C_SCON, a2: C_VREG, a3: C_VREG, a6: C_VREG },
    Optab { i: 119, as: AVERLLVG, a1: C_VREG, a2: C_VREG, a6: C_VREG },
    Optab { i: 119, as: AVERLLVG, a1: C_VREG, a6: C_VREG },
    Optab { i: 128, as: AVFMAXDB, a1: C_SCON, a2: C_VREG, a3: C_VREG, a6: C_VREG },
    Optab { i: 128, as: AWFMAXDB, a1: C_SCON, a2: C_VREG, a3: C_VREG, a6: C_VREG },
    Optab { i: 128, as: AWFMAXDB, a1: C_SCON, a2: C_FREG, a3: C_FREG, a6: C_FREG },
    Optab { i: 120, as: AVACQ, a1: C_VREG, a2: C_VREG, a3: C_VREG, a6: C_VREG },
    Optab { i: 121, as: AVSEL, a1: C_VREG, a2: C_VREG, a3: C_VREG, a6: C_VREG },
    Optab { i: 122, as: AVLVGP, a1: C_REG, a2: C_REG, a6: C_VREG },
    Optab { i: 127, as: AMVCLE, a1: C_LOREG, a2: C_REG, a6: C_REG },
    Optab { i: 127, as: AMVCLE, a1: C_SCON, a2: C_REG, a6: C_REG },
    Optab { i: 129, as: AVSTRL, a1: C_VREG, a3: C_SCON, a6: C_SOREG },
    Optab { i: 129, as: AVSTRL, a1: C_VREG, a3: C_SCON, a6: C_SAUTO }
]

let mutable oprange: [[Optab]; 745] = ([[Optab]; 745])::zero()

let mutable xcmp: [[boolean; 30]; 30] = ([[boolean; 30]; 30])::zero()

function spanz(mutable ctxt: &obj::Link, mutable cursym: &obj::LSym, newprog: obj::ProgAlloc) {
    if ctxt.retpoline {
        ctxt.diag("-spectre=ret not supported on s390x")
        ctxt.retpoline = false
    }
    let p = cursym.func().text
    if p == nil or p.link == nil {
        return
    }
    if oprange[AORW & obj::A_MASK] == nil {
        ctxt.diag("s390x ops not initialized, call s390x.buildop first")
    }
    let mutable c = Ctxtz { ctxt: ctxt, newprog: newprog, cursym: cursym, autosize: p.to.offset as int32 }
    let mutable buffer = ([byte])::with_length(0)
    let mutable changed = true
    let mutable loop_count = 0
    let nrelocs0 = c.cursym.r.length()
    while changed {
        if loop_count > 100 {
            c.ctxt.diag("stuck in spanz loop")
            break
        }
        changed = false
        buffer = buffer[..<0]
        for i in 0..<c.cursym.r[nrelocs0..].length() {
            c.cursym.r[nrelocs0 + i] = obj::Reloc {}
        }
        c.cursym.r = c.cursym.r[..<nrelocs0]
        {
            let mutable p = c.cursym.func().text
            while p != nil {
                let pc = buffer.length() as int64
                if pc != p.pc {
                    changed = true
                }
                p.pc = pc
                c.pc = p.pc
                c.asmout(p, &buffer)
                if pc == buffer.length() as int64 {
                    when p.as is {
                        obj::ANOP | obj::AFUNCDATA | obj::APCDATA | obj::ATEXT => {
                        }
                        _ => {
                            c.ctxt.diag("zero-width instruction\n%v", p)
                        }
                    }
                }
                p = p.link
            }
        }
        loop_count += 1
    }
    c.cursym.size = buffer.length() as int64
    if c.cursym.size % FUNC_ALIGN != 0 {
        c.cursym.size += FUNC_ALIGN - c.cursym.size % FUNC_ALIGN
    }
    c.cursym.grow(c.cursym.size)
    c.cursym.p.copy_from(buffer)
    obj::mark_unsafe_points(c.ctxt, c.cursym.func().text, c.newprog, c.is_unsafe_point, nil)
}

// Return whether p is an unsafe point.
function (c: &Ctxtz).is_unsafe_point(p: &obj::Prog) -> boolean {
    if p.from.reg == REGTMP or p.to.reg == REGTMP or p.reg == REGTMP {
        return true
    }
    for a in p.rest_args {
        if a.addr.reg == REGTMP {
            return true
        }
    }
    return p.mark & USETMP != 0
}

function isint32(v: int64) -> boolean {
    return v as int32 as int64 == v
}

function isuint32(v: uint64) -> boolean {
    return v as uint32 as uint64 == v
}

function (mutable c: &Ctxtz).aclass(mutable a: &obj::Addr) -> integer {
    when a.type is {
        obj::TYPE_NONE => {
            return C_NONE
        }
        obj::TYPE_REG => {
            if REG_R0 <= a.reg and a.reg <= REG_R15 {
                return C_REG
            }
            if REG_F0 <= a.reg and a.reg <= REG_F15 {
                return C_FREG
            }
            if REG_AR0 <= a.reg and a.reg <= REG_AR15 {
                return C_AREG
            }
            if REG_V0 <= a.reg and a.reg <= REG_V31 {
                return C_VREG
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
                    if a.sym.type == objabi::STLSBSS {
                        if c.ctxt.flag_shared {
                            return C_TLS_IE
                        }
                        return C_TLS_LE
                    }
                    return C_ADDR
                }
                obj::NAME_GOTREF => {
                    return C_GOTADDR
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
        obj::TYPE_FCONST => {
            {
                let (f64, ok) = try_as<float>(a.val)
                if ok and math::float64bits(f64) == 0 {
                    return C_ZCON
                }
            }
            c.ctxt.diag("cannot handle the floating point constant %v", a.val)
        }
        obj::TYPE_CONST | obj::TYPE_ADDR => {
            when a.name is {
                obj::NAME_NONE => {
                    c.instoffset = a.offset
                    if a.reg != 0 {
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
                    return C_SYMADDR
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
            if c.instoffset == 0 {
                return C_ZCON
            }
            if c.instoffset >= 0 {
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
                return C_DCON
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
            return C_DCON
        }
        obj::TYPE_BRANCH => {
            return C_SBRA
        }
    }
    return C_GOK
}

function (mutable c: &Ctxtz).oplook(mutable p: &obj::Prog) -> &Optab {
    if p.optab != 0 {
        return &optab[p.optab - 1]
    }
    if p.rest_args.length() > 3 {
        c.ctxt.diag("too many RestArgs: got %v, maximum is 3\n", p.rest_args.length())
        return nil
    }
    p.from.class = (c.aclass(&p.from) + 1) as int8
    p.to.class = (c.aclass(&p.to) + 1) as int8
    for i in 0..<p.rest_args.length() {
        p.rest_args[i].addr.class = (c.aclass(&p.rest_args[i].addr) + 1) as int8
    }
    let mutable args: [int8; 6] = [p.from.class - 1, C_NONE, C_NONE, C_NONE, C_NONE, p.to.class - 1]
    when {
        REG_R0 <= p.reg and p.reg <= REG_R15 => {
            args[1] = C_REG
        }
        REG_V0 <= p.reg and p.reg <= REG_V31 => {
            args[1] = C_VREG
        }
        REG_F0 <= p.reg and p.reg <= REG_F15 => {
            args[1] = C_FREG
        }
        REG_AR0 <= p.reg and p.reg <= REG_AR15 => {
            args[1] = C_AREG
        }
    }
    for (i, a) in p.rest_args {
        args[2 + i] = a.addr.class - 1
    }
    let mutable ops = oprange[p.as & obj::A_MASK]
    let mutable cmp = ([&[boolean; 30]; 6])::zero()
    for i in 0..<cmp.length() {
        cmp[i] = &xcmp[args[i]]
    }
    for i in 0..<ops.length() {
        let op = &ops[i]
        if cmp[0][op.a1] and cmp[1][op.a2] and cmp[2][op.a3] and cmp[3][op.a4] and cmp[4][op.a5] and cmp[5][op.a6] {
            p.optab = (optab.capacity() - ops.capacity() + i + 1) as uint16
            return op
        }
    }
    let mutable s = ""
    for a in args {
        s += fmt::sprintf(" %v", d_rconv(a as integer))
    }
    c.ctxt.diag("illegal combination %v%v\n", p.as, s)
    c.ctxt.diag("prog: %v\n", p)
    return nil
}

function cmp(a: integer, b: integer) -> boolean {
    if a == b {
        return true
    }
    when a is {
        C_DCON => {
            if b == C_LCON {
                return true
            }
            {
                if b == C_ZCON or b == C_SCON or b == C_UCON or b == C_ADDCON or b == C_ANDCON {
                    return true
                }
            }
        }
        C_LCON => {
            if b == C_ZCON or b == C_SCON or b == C_UCON or b == C_ADDCON or b == C_ANDCON {
                return true
            }
        }
        C_ADDCON => {
            if b == C_ZCON or b == C_SCON {
                return true
            }
        }
        C_ANDCON => {
            if b == C_ZCON or b == C_SCON {
                return true
            }
        }
        C_UCON => {
            if b == C_ZCON or b == C_SCON {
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
        C_LAUTO => {
            if b == C_SAUTO {
                return true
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
        C_ANY => {
            return true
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
    return 0
}

function opset(a: obj::As, b: obj::As) {
    oprange[a & obj::A_MASK] = oprange[b & obj::A_MASK]
}

function buildop(ctxt: &obj::Link) {
    if oprange[AORW & obj::A_MASK] != nil {
        return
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
    slices::sort_func(optab, ocmp)
    {
        let mutable i = 0
        while i < optab.length() {
            let r = optab[i].as
            let start = i
            while i + 1 < optab.length() {
                if optab[i + 1].as != r {
                    break
                }
                i += 1
            }
            oprange[r & obj::A_MASK] = optab[start..<i + 1]
            when r is {
                AADD => {
                    opset(AADDC, r)
                    opset(AADDW, r)
                    opset(AADDE, r)
                    opset(AMULLD, r)
                    opset(AMULLW, r)
                }
                ADIVW => {
                    opset(ADIVD, r)
                    opset(ADIVDU, r)
                    opset(ADIVWU, r)
                    opset(AMODD, r)
                    opset(AMODDU, r)
                    opset(AMODW, r)
                    opset(AMODWU, r)
                }
                AMULHD => {
                    opset(AMULHDU, r)
                }
                AMOVBZ => {
                    opset(AMOVH, r)
                    opset(AMOVHZ, r)
                }
                ALA => {
                    opset(ALAY, r)
                }
                AMVC => {
                    opset(AMVCIN, r)
                    opset(ACLC, r)
                    opset(AXC, r)
                    opset(AOC, r)
                    opset(ANC, r)
                }
                ASTCK => {
                    opset(ASTCKC, r)
                    opset(ASTCKE, r)
                    opset(ASTCKF, r)
                }
                ALAAG => {
                    opset(ALAA, r)
                    opset(ALAAL, r)
                    opset(ALAALG, r)
                    opset(ALAN, r)
                    opset(ALANG, r)
                    opset(ALAX, r)
                    opset(ALAXG, r)
                    opset(ALAO, r)
                    opset(ALAOG, r)
                }
                ASTMG => {
                    opset(ASTMY, r)
                }
                ALMG => {
                    opset(ALMY, r)
                }
                ABEQ => {
                    opset(ABGE, r)
                    opset(ABGT, r)
                    opset(ABLE, r)
                    opset(ABLT, r)
                    opset(ABNE, r)
                    opset(ABVC, r)
                    opset(ABVS, r)
                    opset(ABLEU, r)
                    opset(ABLTU, r)
                }
                ABR => {
                    opset(ABL, r)
                }
                ABC => {
                    opset(ABCL, r)
                }
                AFABS => {
                    opset(AFNABS, r)
                    opset(ALPDFR, r)
                    opset(ALNDFR, r)
                    opset(AFNEG, r)
                    opset(AFNEGS, r)
                    opset(ALCDBR, r)
                    opset(ALEDBR, r)
                    opset(ALDEBR, r)
                    opset(AFSQRT, r)
                    opset(AFSQRTS, r)
                }
                AFADD => {
                    opset(AFADDS, r)
                    opset(AFDIV, r)
                    opset(AFDIVS, r)
                    opset(AFSUB, r)
                    opset(AFSUBS, r)
                }
                AFMADD => {
                    opset(AFMADDS, r)
                    opset(AFMSUB, r)
                    opset(AFMSUBS, r)
                }
                AFMUL => {
                    opset(AFMULS, r)
                }
                AFCMPO => {
                    opset(AFCMPU, r)
                    opset(ACEBR, r)
                }
                AAND => {
                    opset(AOR, r)
                    opset(AXOR, r)
                }
                AANDW => {
                    opset(AORW, r)
                    opset(AXORW, r)
                }
                ASLD => {
                    opset(ASRD, r)
                    opset(ASLW, r)
                    opset(ASRW, r)
                    opset(ASRAD, r)
                    opset(ASRAW, r)
                    opset(ARLL, r)
                    opset(ARLLG, r)
                }
                ARNSBG => {
                    opset(ARXSBG, r)
                    opset(AROSBG, r)
                    opset(ARNSBGT, r)
                    opset(ARXSBGT, r)
                    opset(AROSBGT, r)
                    opset(ARISBG, r)
                    opset(ARISBGN, r)
                    opset(ARISBGZ, r)
                    opset(ARISBGNZ, r)
                    opset(ARISBHG, r)
                    opset(ARISBLG, r)
                    opset(ARISBHGZ, r)
                    opset(ARISBLGZ, r)
                }
                ACSG => {
                    opset(ACS, r)
                }
                ASUB => {
                    opset(ASUBC, r)
                    opset(ASUBE, r)
                    opset(ASUBW, r)
                }
                ANEG => {
                    opset(ANEGW, r)
                }
                AFMOVD => {
                    opset(AFMOVS, r)
                }
                AMOVDBR => {
                    opset(AMOVWBR, r)
                }
                ACMP => {
                    opset(ACMPW, r)
                }
                ACMPU => {
                    opset(ACMPWU, r)
                }
                ATMHH => {
                    opset(ATMHL, r)
                    opset(ATMLH, r)
                    opset(ATMLL, r)
                }
                ACEFBRA => {
                    opset(ACDFBRA, r)
                    opset(ACEGBRA, r)
                    opset(ACDGBRA, r)
                    opset(ACELFBR, r)
                    opset(ACDLFBR, r)
                    opset(ACELGBR, r)
                    opset(ACDLGBR, r)
                }
                ACFEBRA => {
                    opset(ACFDBRA, r)
                    opset(ACGEBRA, r)
                    opset(ACGDBRA, r)
                    opset(ACLFEBR, r)
                    opset(ACLFDBR, r)
                    opset(ACLGEBR, r)
                    opset(ACLGDBR, r)
                }
                AFIEBR => {
                    opset(AFIDBR, r)
                }
                ACMPBEQ => {
                    opset(ACMPBGE, r)
                    opset(ACMPBGT, r)
                    opset(ACMPBLE, r)
                    opset(ACMPBLT, r)
                    opset(ACMPBNE, r)
                }
                ACMPUBEQ => {
                    opset(ACMPUBGE, r)
                    opset(ACMPUBGT, r)
                    opset(ACMPUBLE, r)
                    opset(ACMPUBLT, r)
                    opset(ACMPUBNE, r)
                }
                ACGRJ => {
                    opset(ACRJ, r)
                }
                ACLGRJ => {
                    opset(ACLRJ, r)
                }
                ACGIJ => {
                    opset(ACIJ, r)
                }
                ACLGIJ => {
                    opset(ACLIJ, r)
                }
                AMOVDEQ => {
                    opset(AMOVDGE, r)
                    opset(AMOVDGT, r)
                    opset(AMOVDLE, r)
                    opset(AMOVDLT, r)
                    opset(AMOVDNE, r)
                }
                ALOCGR => {
                    opset(ALOCR, r)
                }
                ALTDBR => {
                    opset(ALTEBR, r)
                }
                ATCDB => {
                    opset(ATCEB, r)
                }
                AVL => {
                    opset(AVLLEZB, r)
                    opset(AVLLEZH, r)
                    opset(AVLLEZF, r)
                    opset(AVLLEZG, r)
                    opset(AVLREPB, r)
                    opset(AVLREPH, r)
                    opset(AVLREPF, r)
                    opset(AVLREPG, r)
                }
                AVLEG => {
                    opset(AVLBB, r)
                    opset(AVLEB, r)
                    opset(AVLEH, r)
                    opset(AVLEF, r)
                    opset(AVLEG, r)
                    opset(AVLREP, r)
                }
                AVSTEG => {
                    opset(AVSTEB, r)
                    opset(AVSTEH, r)
                    opset(AVSTEF, r)
                }
                AVSCEG => {
                    opset(AVSCEF, r)
                }
                AVGEG => {
                    opset(AVGEF, r)
                }
                AVESLG => {
                    opset(AVESLB, r)
                    opset(AVESLH, r)
                    opset(AVESLF, r)
                    opset(AVERLLB, r)
                    opset(AVERLLH, r)
                    opset(AVERLLF, r)
                    opset(AVERLLG, r)
                    opset(AVESRAB, r)
                    opset(AVESRAH, r)
                    opset(AVESRAF, r)
                    opset(AVESRAG, r)
                    opset(AVESRLB, r)
                    opset(AVESRLH, r)
                    opset(AVESRLF, r)
                    opset(AVESRLG, r)
                }
                AVLGVG => {
                    opset(AVLGVB, r)
                    opset(AVLGVH, r)
                    opset(AVLGVF, r)
                }
                AVLVGG => {
                    opset(AVLVGB, r)
                    opset(AVLVGH, r)
                    opset(AVLVGF, r)
                }
                AVZERO => {
                    opset(AVONE, r)
                }
                AVREPIG => {
                    opset(AVREPIB, r)
                    opset(AVREPIH, r)
                    opset(AVREPIF, r)
                }
                AVLEIG => {
                    opset(AVLEIB, r)
                    opset(AVLEIH, r)
                    opset(AVLEIF, r)
                }
                AVGMG => {
                    opset(AVGMB, r)
                    opset(AVGMH, r)
                    opset(AVGMF, r)
                }
                AVREPG => {
                    opset(AVREPB, r)
                    opset(AVREPH, r)
                    opset(AVREPF, r)
                }
                AVERIMG => {
                    opset(AVERIMB, r)
                    opset(AVERIMH, r)
                    opset(AVERIMF, r)
                }
                AVFTCIDB => {
                    opset(AWFTCIDB, r)
                }
                AVLR => {
                    opset(AVUPHB, r)
                    opset(AVUPHH, r)
                    opset(AVUPHF, r)
                    opset(AVUPLHB, r)
                    opset(AVUPLHH, r)
                    opset(AVUPLHF, r)
                    opset(AVUPLB, r)
                    opset(AVUPLHW, r)
                    opset(AVUPLF, r)
                    opset(AVUPLLB, r)
                    opset(AVUPLLH, r)
                    opset(AVUPLLF, r)
                    opset(AVCLZB, r)
                    opset(AVCLZH, r)
                    opset(AVCLZF, r)
                    opset(AVCLZG, r)
                    opset(AVCTZB, r)
                    opset(AVCTZH, r)
                    opset(AVCTZF, r)
                    opset(AVCTZG, r)
                    opset(AVLDEB, r)
                    opset(AWLDEB, r)
                    opset(AVFLCDB, r)
                    opset(AWFLCDB, r)
                    opset(AVFLNDB, r)
                    opset(AWFLNDB, r)
                    opset(AVFLPDB, r)
                    opset(AWFLPDB, r)
                    opset(AVFSQDB, r)
                    opset(AWFSQDB, r)
                    opset(AVISTRB, r)
                    opset(AVISTRH, r)
                    opset(AVISTRF, r)
                    opset(AVISTRBS, r)
                    opset(AVISTRHS, r)
                    opset(AVISTRFS, r)
                    opset(AVLCB, r)
                    opset(AVLCH, r)
                    opset(AVLCF, r)
                    opset(AVLCG, r)
                    opset(AVLPB, r)
                    opset(AVLPH, r)
                    opset(AVLPF, r)
                    opset(AVLPG, r)
                    opset(AVPOPCT, r)
                    opset(AVSEGB, r)
                    opset(AVSEGH, r)
                    opset(AVSEGF, r)
                }
                AVECG => {
                    opset(AVECB, r)
                    opset(AVECH, r)
                    opset(AVECF, r)
                    opset(AVECLB, r)
                    opset(AVECLH, r)
                    opset(AVECLF, r)
                    opset(AVECLG, r)
                    opset(AWFCDB, r)
                    opset(AWFKDB, r)
                }
                AVCEQG => {
                    opset(AVCEQB, r)
                    opset(AVCEQH, r)
                    opset(AVCEQF, r)
                    opset(AVCEQBS, r)
                    opset(AVCEQHS, r)
                    opset(AVCEQFS, r)
                    opset(AVCEQGS, r)
                    opset(AVCHB, r)
                    opset(AVCHH, r)
                    opset(AVCHF, r)
                    opset(AVCHG, r)
                    opset(AVCHBS, r)
                    opset(AVCHHS, r)
                    opset(AVCHFS, r)
                    opset(AVCHGS, r)
                    opset(AVCHLB, r)
                    opset(AVCHLH, r)
                    opset(AVCHLF, r)
                    opset(AVCHLG, r)
                    opset(AVCHLBS, r)
                    opset(AVCHLHS, r)
                    opset(AVCHLFS, r)
                    opset(AVCHLGS, r)
                }
                AVFAEF => {
                    opset(AVFAEB, r)
                    opset(AVFAEH, r)
                    opset(AVFAEBS, r)
                    opset(AVFAEHS, r)
                    opset(AVFAEFS, r)
                    opset(AVFAEZB, r)
                    opset(AVFAEZH, r)
                    opset(AVFAEZF, r)
                    opset(AVFAEZBS, r)
                    opset(AVFAEZHS, r)
                    opset(AVFAEZFS, r)
                    opset(AVFEEB, r)
                    opset(AVFEEH, r)
                    opset(AVFEEF, r)
                    opset(AVFEEBS, r)
                    opset(AVFEEHS, r)
                    opset(AVFEEFS, r)
                    opset(AVFEEZB, r)
                    opset(AVFEEZH, r)
                    opset(AVFEEZF, r)
                    opset(AVFEEZBS, r)
                    opset(AVFEEZHS, r)
                    opset(AVFEEZFS, r)
                    opset(AVFENEB, r)
                    opset(AVFENEH, r)
                    opset(AVFENEF, r)
                    opset(AVFENEBS, r)
                    opset(AVFENEHS, r)
                    opset(AVFENEFS, r)
                    opset(AVFENEZB, r)
                    opset(AVFENEZH, r)
                    opset(AVFENEZF, r)
                    opset(AVFENEZBS, r)
                    opset(AVFENEZHS, r)
                    opset(AVFENEZFS, r)
                }
                AVPKSG => {
                    opset(AVPKSH, r)
                    opset(AVPKSF, r)
                    opset(AVPKSHS, r)
                    opset(AVPKSFS, r)
                    opset(AVPKSGS, r)
                    opset(AVPKLSH, r)
                    opset(AVPKLSF, r)
                    opset(AVPKLSG, r)
                    opset(AVPKLSHS, r)
                    opset(AVPKLSFS, r)
                    opset(AVPKLSGS, r)
                }
                AVAQ => {
                    opset(AVAB, r)
                    opset(AVAH, r)
                    opset(AVAF, r)
                    opset(AVAG, r)
                    opset(AVACCB, r)
                    opset(AVACCH, r)
                    opset(AVACCF, r)
                    opset(AVACCG, r)
                    opset(AVACCQ, r)
                    opset(AVN, r)
                    opset(AVNC, r)
                    opset(AVAVGB, r)
                    opset(AVAVGH, r)
                    opset(AVAVGF, r)
                    opset(AVAVGG, r)
                    opset(AVAVGLB, r)
                    opset(AVAVGLH, r)
                    opset(AVAVGLF, r)
                    opset(AVAVGLG, r)
                    opset(AVCKSM, r)
                    opset(AVX, r)
                    opset(AVFADB, r)
                    opset(AWFADB, r)
                    opset(AVFCEDB, r)
                    opset(AVFCEDBS, r)
                    opset(AWFCEDB, r)
                    opset(AWFCEDBS, r)
                    opset(AVFCHDB, r)
                    opset(AVFCHDBS, r)
                    opset(AWFCHDB, r)
                    opset(AWFCHDBS, r)
                    opset(AVFCHEDB, r)
                    opset(AVFCHEDBS, r)
                    opset(AWFCHEDB, r)
                    opset(AWFCHEDBS, r)
                    opset(AVFMDB, r)
                    opset(AWFMDB, r)
                    opset(AVGFMB, r)
                    opset(AVGFMH, r)
                    opset(AVGFMF, r)
                    opset(AVGFMG, r)
                    opset(AVMXB, r)
                    opset(AVMXH, r)
                    opset(AVMXF, r)
                    opset(AVMXG, r)
                    opset(AVMXLB, r)
                    opset(AVMXLH, r)
                    opset(AVMXLF, r)
                    opset(AVMXLG, r)
                    opset(AVMNB, r)
                    opset(AVMNH, r)
                    opset(AVMNF, r)
                    opset(AVMNG, r)
                    opset(AVMNLB, r)
                    opset(AVMNLH, r)
                    opset(AVMNLF, r)
                    opset(AVMNLG, r)
                    opset(AVMRHB, r)
                    opset(AVMRHH, r)
                    opset(AVMRHF, r)
                    opset(AVMRHG, r)
                    opset(AVMRLB, r)
                    opset(AVMRLH, r)
                    opset(AVMRLF, r)
                    opset(AVMRLG, r)
                    opset(AVMEB, r)
                    opset(AVMEH, r)
                    opset(AVMEF, r)
                    opset(AVMLEB, r)
                    opset(AVMLEH, r)
                    opset(AVMLEF, r)
                    opset(AVMOB, r)
                    opset(AVMOH, r)
                    opset(AVMOF, r)
                    opset(AVMLOB, r)
                    opset(AVMLOH, r)
                    opset(AVMLOF, r)
                    opset(AVMHB, r)
                    opset(AVMHH, r)
                    opset(AVMHF, r)
                    opset(AVMLHB, r)
                    opset(AVMLHH, r)
                    opset(AVMLHF, r)
                    opset(AVMLH, r)
                    opset(AVMLHW, r)
                    opset(AVMLF, r)
                    opset(AVNO, r)
                    opset(AVO, r)
                    opset(AVPKH, r)
                    opset(AVPKF, r)
                    opset(AVPKG, r)
                    opset(AVSUMGH, r)
                    opset(AVSUMGF, r)
                    opset(AVSUMQF, r)
                    opset(AVSUMQG, r)
                    opset(AVSUMB, r)
                    opset(AVSUMH, r)
                }
                AVERLLVG => {
                    opset(AVERLLVB, r)
                    opset(AVERLLVH, r)
                    opset(AVERLLVF, r)
                    opset(AVESLVB, r)
                    opset(AVESLVH, r)
                    opset(AVESLVF, r)
                    opset(AVESLVG, r)
                    opset(AVESRAVB, r)
                    opset(AVESRAVH, r)
                    opset(AVESRAVF, r)
                    opset(AVESRAVG, r)
                    opset(AVESRLVB, r)
                    opset(AVESRLVH, r)
                    opset(AVESRLVF, r)
                    opset(AVESRLVG, r)
                    opset(AVFDDB, r)
                    opset(AWFDDB, r)
                    opset(AVFSDB, r)
                    opset(AWFSDB, r)
                    opset(AVSL, r)
                    opset(AVSLB, r)
                    opset(AVSRA, r)
                    opset(AVSRAB, r)
                    opset(AVSRL, r)
                    opset(AVSRLB, r)
                    opset(AVSB, r)
                    opset(AVSH, r)
                    opset(AVSF, r)
                    opset(AVSG, r)
                    opset(AVSQ, r)
                    opset(AVSCBIB, r)
                    opset(AVSCBIH, r)
                    opset(AVSCBIF, r)
                    opset(AVSCBIG, r)
                    opset(AVSCBIQ, r)
                }
                AVACQ => {
                    opset(AVACCCQ, r)
                    opset(AVGFMAB, r)
                    opset(AVGFMAH, r)
                    opset(AVGFMAF, r)
                    opset(AVGFMAG, r)
                    opset(AVMALB, r)
                    opset(AVMALHW, r)
                    opset(AVMALF, r)
                    opset(AVMAHB, r)
                    opset(AVMAHH, r)
                    opset(AVMAHF, r)
                    opset(AVMALHB, r)
                    opset(AVMALHH, r)
                    opset(AVMALHF, r)
                    opset(AVMAEB, r)
                    opset(AVMAEH, r)
                    opset(AVMAEF, r)
                    opset(AVMALEB, r)
                    opset(AVMALEH, r)
                    opset(AVMALEF, r)
                    opset(AVMAOB, r)
                    opset(AVMAOH, r)
                    opset(AVMAOF, r)
                    opset(AVMALOB, r)
                    opset(AVMALOH, r)
                    opset(AVMALOF, r)
                    opset(AVSTRC, r)
                    opset(AVSTRCB, r)
                    opset(AVSTRCH, r)
                    opset(AVSTRCF, r)
                    opset(AVSTRCBS, r)
                    opset(AVSTRCHS, r)
                    opset(AVSTRCFS, r)
                    opset(AVSTRCZB, r)
                    opset(AVSTRCZH, r)
                    opset(AVSTRCZF, r)
                    opset(AVSTRCZBS, r)
                    opset(AVSTRCZHS, r)
                    opset(AVSTRCZFS, r)
                    opset(AVSBCBIQ, r)
                    opset(AVSBIQ, r)
                    opset(AVMSLG, r)
                    opset(AVMSLEG, r)
                    opset(AVMSLOG, r)
                    opset(AVMSLEOG, r)
                }
                AVSEL => {
                    opset(AVFMADB, r)
                    opset(AWFMADB, r)
                    opset(AVFMSDB, r)
                    opset(AWFMSDB, r)
                    opset(AVPERM, r)
                }
                AVFMAXDB => {
                    opset(AVFMAXSB, r)
                    opset(AVFMINDB, r)
                    opset(AVFMINSB, r)
                }
                AWFMAXDB => {
                    opset(AWFMAXSB, r)
                    opset(AWFMINDB, r)
                    opset(AWFMINSB, r)
                }
                AKM => {
                    opset(AKMC, r)
                    opset(AKLMD, r)
                    opset(AKIMD, r)
                }
                AKMA => {
                    opset(AKMCTR, r)
                }
            }
            i += 1
        }
    }
}

const OP_A: uint32 = 0x5A00

const OP_AD: uint32 = 0x6A00

const OP_ADB: uint32 = 0xED1A

const OP_ADBR: uint32 = 0xB31A

const OP_ADR: uint32 = 0x2A00

const OP_ADTR: uint32 = 0xB3D2

const OP_ADTRA: uint32 = 0xB3D2

const OP_AE: uint32 = 0x7A00

const OP_AEB: uint32 = 0xED0A

const OP_AEBR: uint32 = 0xB30A

const OP_AER: uint32 = 0x3A00

const OP_AFI: uint32 = 0xC209

const OP_AG: uint32 = 0xE308

const OP_AGF: uint32 = 0xE318

const OP_AGFI: uint32 = 0xC208

const OP_AGFR: uint32 = 0xB918

const OP_AGHI: uint32 = 0xA70B

const OP_AGHIK: uint32 = 0xECD9

const OP_AGR: uint32 = 0xB908

const OP_AGRK: uint32 = 0xB9E8

const OP_AGSI: uint32 = 0xEB7A

const OP_AH: uint32 = 0x4A00

const OP_AHHHR: uint32 = 0xB9C8

const OP_AHHLR: uint32 = 0xB9D8

const OP_AHI: uint32 = 0xA70A

const OP_AHIK: uint32 = 0xECD8

const OP_AHY: uint32 = 0xE37A

const OP_AIH: uint32 = 0xCC08

const OP_AL: uint32 = 0x5E00

const OP_ALC: uint32 = 0xE398

const OP_ALCG: uint32 = 0xE388

const OP_ALCGR: uint32 = 0xB988

const OP_ALCR: uint32 = 0xB998

const OP_ALFI: uint32 = 0xC20B

const OP_ALG: uint32 = 0xE30A

const OP_ALGF: uint32 = 0xE31A

const OP_ALGFI: uint32 = 0xC20A

const OP_ALGFR: uint32 = 0xB91A

const OP_ALGHSIK: uint32 = 0xECDB

const OP_ALGR: uint32 = 0xB90A

const OP_ALGRK: uint32 = 0xB9EA

const OP_ALGSI: uint32 = 0xEB7E

const OP_ALHHHR: uint32 = 0xB9CA

const OP_ALHHLR: uint32 = 0xB9DA

const OP_ALHSIK: uint32 = 0xECDA

const OP_ALR: uint32 = 0x1E00

const OP_ALRK: uint32 = 0xB9FA

const OP_ALSI: uint32 = 0xEB6E

const OP_ALSIH: uint32 = 0xCC0A

const OP_ALSIHN: uint32 = 0xCC0B

const OP_ALY: uint32 = 0xE35E

const OP_AP: uint32 = 0xFA00

const OP_AR: uint32 = 0x1A00

const OP_ARK: uint32 = 0xB9F8

const OP_ASI: uint32 = 0xEB6A

const OP_AU: uint32 = 0x7E00

const OP_AUR: uint32 = 0x3E00

const OP_AW: uint32 = 0x6E00

const OP_AWR: uint32 = 0x2E00

const OP_AXBR: uint32 = 0xB34A

const OP_AXR: uint32 = 0x3600

const OP_AXTR: uint32 = 0xB3DA

const OP_AXTRA: uint32 = 0xB3DA

const OP_AY: uint32 = 0xE35A

const OP_BAKR: uint32 = 0xB240

const OP_BAL: uint32 = 0x4500

const OP_BALR: uint32 = 0x0500

const OP_BAS: uint32 = 0x4D00

const OP_BASR: uint32 = 0x0D00

const OP_BASSM: uint32 = 0x0C00

const OP_BC: uint32 = 0x4700

const OP_BCR: uint32 = 0x0700

const OP_BCT: uint32 = 0x4600

const OP_BCTG: uint32 = 0xE346

const OP_BCTGR: uint32 = 0xB946

const OP_BCTR: uint32 = 0x0600

const OP_BPP: uint32 = 0xC700

const OP_BPRP: uint32 = 0xC500

const OP_BRAS: uint32 = 0xA705

const OP_BRASL: uint32 = 0xC005

const OP_BRC: uint32 = 0xA704

const OP_BRCL: uint32 = 0xC004

const OP_BRCT: uint32 = 0xA706

const OP_BRCTG: uint32 = 0xA707

const OP_BRCTH: uint32 = 0xCC06

const OP_BRXH: uint32 = 0x8400

const OP_BRXHG: uint32 = 0xEC44

const OP_BRXLE: uint32 = 0x8500

const OP_BRXLG: uint32 = 0xEC45

const OP_BSA: uint32 = 0xB25A

const OP_BSG: uint32 = 0xB258

const OP_BSM: uint32 = 0x0B00

const OP_BXH: uint32 = 0x8600

const OP_BXHG: uint32 = 0xEB44

const OP_BXLE: uint32 = 0x8700

const OP_BXLEG: uint32 = 0xEB45

const OP_C: uint32 = 0x5900

const OP_CD: uint32 = 0x6900

const OP_CDB: uint32 = 0xED19

const OP_CDBR: uint32 = 0xB319

const OP_CDFBR: uint32 = 0xB395

const OP_CDFBRA: uint32 = 0xB395

const OP_CDFR: uint32 = 0xB3B5

const OP_CDFTR: uint32 = 0xB951

const OP_CDGBR: uint32 = 0xB3A5

const OP_CDGBRA: uint32 = 0xB3A5

const OP_CDGR: uint32 = 0xB3C5

const OP_CDGTR: uint32 = 0xB3F1

const OP_CDGTRA: uint32 = 0xB3F1

const OP_CDLFBR: uint32 = 0xB391

const OP_CDLFTR: uint32 = 0xB953

const OP_CDLGBR: uint32 = 0xB3A1

const OP_CDLGTR: uint32 = 0xB952

const OP_CDR: uint32 = 0x2900

const OP_CDS: uint32 = 0xBB00

const OP_CDSG: uint32 = 0xEB3E

const OP_CDSTR: uint32 = 0xB3F3

const OP_CDSY: uint32 = 0xEB31

const OP_CDTR: uint32 = 0xB3E4

const OP_CDUTR: uint32 = 0xB3F2

const OP_CDZT: uint32 = 0xEDAA

const OP_CE: uint32 = 0x7900

const OP_CEB: uint32 = 0xED09

const OP_CEBR: uint32 = 0xB309

const OP_CEDTR: uint32 = 0xB3F4

const OP_CEFBR: uint32 = 0xB394

const OP_CEFBRA: uint32 = 0xB394

const OP_CEFR: uint32 = 0xB3B4

const OP_CEGBR: uint32 = 0xB3A4

const OP_CEGBRA: uint32 = 0xB3A4

const OP_CEGR: uint32 = 0xB3C4

const OP_CELFBR: uint32 = 0xB390

const OP_CELGBR: uint32 = 0xB3A0

const OP_CER: uint32 = 0x3900

const OP_CEXTR: uint32 = 0xB3FC

const OP_CFC: uint32 = 0xB21A

const OP_CFDBR: uint32 = 0xB399

const OP_CFDBRA: uint32 = 0xB399

const OP_CFDR: uint32 = 0xB3B9

const OP_CFDTR: uint32 = 0xB941

const OP_CFEBR: uint32 = 0xB398

const OP_CFEBRA: uint32 = 0xB398

const OP_CFER: uint32 = 0xB3B8

const OP_CFI: uint32 = 0xC20D

const OP_CFXBR: uint32 = 0xB39A

const OP_CFXBRA: uint32 = 0xB39A

const OP_CFXR: uint32 = 0xB3BA

const OP_CFXTR: uint32 = 0xB949

const OP_CG: uint32 = 0xE320

const OP_CGDBR: uint32 = 0xB3A9

const OP_CGDBRA: uint32 = 0xB3A9

const OP_CGDR: uint32 = 0xB3C9

const OP_CGDTR: uint32 = 0xB3E1

const OP_CGDTRA: uint32 = 0xB3E1

const OP_CGEBR: uint32 = 0xB3A8

const OP_CGEBRA: uint32 = 0xB3A8

const OP_CGER: uint32 = 0xB3C8

const OP_CGF: uint32 = 0xE330

const OP_CGFI: uint32 = 0xC20C

const OP_CGFR: uint32 = 0xB930

const OP_CGFRL: uint32 = 0xC60C

const OP_CGH: uint32 = 0xE334

const OP_CGHI: uint32 = 0xA70F

const OP_CGHRL: uint32 = 0xC604

const OP_CGHSI: uint32 = 0xE558

const OP_CGIB: uint32 = 0xECFC

const OP_CGIJ: uint32 = 0xEC7C

const OP_CGIT: uint32 = 0xEC70

const OP_CGR: uint32 = 0xB920

const OP_CGRB: uint32 = 0xECE4

const OP_CGRJ: uint32 = 0xEC64

const OP_CGRL: uint32 = 0xC608

const OP_CGRT: uint32 = 0xB960

const OP_CGXBR: uint32 = 0xB3AA

const OP_CGXBRA: uint32 = 0xB3AA

const OP_CGXR: uint32 = 0xB3CA

const OP_CGXTR: uint32 = 0xB3E9

const OP_CGXTRA: uint32 = 0xB3E9

const OP_CH: uint32 = 0x4900

const OP_CHF: uint32 = 0xE3CD

const OP_CHHR: uint32 = 0xB9CD

const OP_CHHSI: uint32 = 0xE554

const OP_CHI: uint32 = 0xA70E

const OP_CHLR: uint32 = 0xB9DD

const OP_CHRL: uint32 = 0xC605

const OP_CHSI: uint32 = 0xE55C

const OP_CHY: uint32 = 0xE379

const OP_CIB: uint32 = 0xECFE

const OP_CIH: uint32 = 0xCC0D

const OP_CIJ: uint32 = 0xEC7E

const OP_CIT: uint32 = 0xEC72

const OP_CKSM: uint32 = 0xB241

const OP_CL: uint32 = 0x5500

const OP_CLC: uint32 = 0xD500

const OP_CLCL: uint32 = 0x0F00

const OP_CLCLE: uint32 = 0xA900

const OP_CLCLU: uint32 = 0xEB8F

const OP_CLFDBR: uint32 = 0xB39D

const OP_CLFDTR: uint32 = 0xB943

const OP_CLFEBR: uint32 = 0xB39C

const OP_CLFHSI: uint32 = 0xE55D

const OP_CLFI: uint32 = 0xC20F

const OP_CLFIT: uint32 = 0xEC73

const OP_CLFXBR: uint32 = 0xB39E

const OP_CLFXTR: uint32 = 0xB94B

const OP_CLG: uint32 = 0xE321

const OP_CLGDBR: uint32 = 0xB3AD

const OP_CLGDTR: uint32 = 0xB942

const OP_CLGEBR: uint32 = 0xB3AC

const OP_CLGF: uint32 = 0xE331

const OP_CLGFI: uint32 = 0xC20E

const OP_CLGFR: uint32 = 0xB931

const OP_CLGFRL: uint32 = 0xC60E

const OP_CLGHRL: uint32 = 0xC606

const OP_CLGHSI: uint32 = 0xE559

const OP_CLGIB: uint32 = 0xECFD

const OP_CLGIJ: uint32 = 0xEC7D

const OP_CLGIT: uint32 = 0xEC71

const OP_CLGR: uint32 = 0xB921

const OP_CLGRB: uint32 = 0xECE5

const OP_CLGRJ: uint32 = 0xEC65

const OP_CLGRL: uint32 = 0xC60A

const OP_CLGRT: uint32 = 0xB961

const OP_CLGT: uint32 = 0xEB2B

const OP_CLGXBR: uint32 = 0xB3AE

const OP_CLGXTR: uint32 = 0xB94A

const OP_CLHF: uint32 = 0xE3CF

const OP_CLHHR: uint32 = 0xB9CF

const OP_CLHHSI: uint32 = 0xE555

const OP_CLHLR: uint32 = 0xB9DF

const OP_CLHRL: uint32 = 0xC607

const OP_CLI: uint32 = 0x9500

const OP_CLIB: uint32 = 0xECFF

const OP_CLIH: uint32 = 0xCC0F

const OP_CLIJ: uint32 = 0xEC7F

const OP_CLIY: uint32 = 0xEB55

const OP_CLM: uint32 = 0xBD00

const OP_CLMH: uint32 = 0xEB20

const OP_CLMY: uint32 = 0xEB21

const OP_CLR: uint32 = 0x1500

const OP_CLRB: uint32 = 0xECF7

const OP_CLRJ: uint32 = 0xEC77

const OP_CLRL: uint32 = 0xC60F

const OP_CLRT: uint32 = 0xB973

const OP_CLST: uint32 = 0xB25D

const OP_CLT: uint32 = 0xEB23

const OP_CLY: uint32 = 0xE355

const OP_CMPSC: uint32 = 0xB263

const OP_CP: uint32 = 0xF900

const OP_CPSDR: uint32 = 0xB372

const OP_CPYA: uint32 = 0xB24D

const OP_CR: uint32 = 0x1900

const OP_CRB: uint32 = 0xECF6

const OP_CRDTE: uint32 = 0xB98F

const OP_CRJ: uint32 = 0xEC76

const OP_CRL: uint32 = 0xC60D

const OP_CRT: uint32 = 0xB972

const OP_CS: uint32 = 0xBA00

const OP_CSCH: uint32 = 0xB230

const OP_CSDTR: uint32 = 0xB3E3

const OP_CSG: uint32 = 0xEB30

const OP_CSP: uint32 = 0xB250

const OP_CSPG: uint32 = 0xB98A

const OP_CSST: uint32 = 0xC802

const OP_CSXTR: uint32 = 0xB3EB

const OP_CSY: uint32 = 0xEB14

const OP_CU12: uint32 = 0xB2A7

const OP_CU14: uint32 = 0xB9B0

const OP_CU21: uint32 = 0xB2A6

const OP_CU24: uint32 = 0xB9B1

const OP_CU41: uint32 = 0xB9B2

const OP_CU42: uint32 = 0xB9B3

const OP_CUDTR: uint32 = 0xB3E2

const OP_CUSE: uint32 = 0xB257

const OP_CUTFU: uint32 = 0xB2A7

const OP_CUUTF: uint32 = 0xB2A6

const OP_CUXTR: uint32 = 0xB3EA

const OP_CVB: uint32 = 0x4F00

const OP_CVBG: uint32 = 0xE30E

const OP_CVBY: uint32 = 0xE306

const OP_CVD: uint32 = 0x4E00

const OP_CVDG: uint32 = 0xE32E

const OP_CVDY: uint32 = 0xE326

const OP_CXBR: uint32 = 0xB349

const OP_CXFBR: uint32 = 0xB396

const OP_CXFBRA: uint32 = 0xB396

const OP_CXFR: uint32 = 0xB3B6

const OP_CXFTR: uint32 = 0xB959

const OP_CXGBR: uint32 = 0xB3A6

const OP_CXGBRA: uint32 = 0xB3A6

const OP_CXGR: uint32 = 0xB3C6

const OP_CXGTR: uint32 = 0xB3F9

const OP_CXGTRA: uint32 = 0xB3F9

const OP_CXLFBR: uint32 = 0xB392

const OP_CXLFTR: uint32 = 0xB95B

const OP_CXLGBR: uint32 = 0xB3A2

const OP_CXLGTR: uint32 = 0xB95A

const OP_CXR: uint32 = 0xB369

const OP_CXSTR: uint32 = 0xB3FB

const OP_CXTR: uint32 = 0xB3EC

const OP_CXUTR: uint32 = 0xB3FA

const OP_CXZT: uint32 = 0xEDAB

const OP_CY: uint32 = 0xE359

const OP_CZDT: uint32 = 0xEDA8

const OP_CZXT: uint32 = 0xEDA9

const OP_D: uint32 = 0x5D00

const OP_DD: uint32 = 0x6D00

const OP_DDB: uint32 = 0xED1D

const OP_DDBR: uint32 = 0xB31D

const OP_DDR: uint32 = 0x2D00

const OP_DDTR: uint32 = 0xB3D1

const OP_DDTRA: uint32 = 0xB3D1

const OP_DE: uint32 = 0x7D00

const OP_DEB: uint32 = 0xED0D

const OP_DEBR: uint32 = 0xB30D

const OP_DER: uint32 = 0x3D00

const OP_DIDBR: uint32 = 0xB35B

const OP_DIEBR: uint32 = 0xB353

const OP_DL: uint32 = 0xE397

const OP_DLG: uint32 = 0xE387

const OP_DLGR: uint32 = 0xB987

const OP_DLR: uint32 = 0xB997

const OP_DP: uint32 = 0xFD00

const OP_DR: uint32 = 0x1D00

const OP_DSG: uint32 = 0xE30D

const OP_DSGF: uint32 = 0xE31D

const OP_DSGFR: uint32 = 0xB91D

const OP_DSGR: uint32 = 0xB90D

const OP_DXBR: uint32 = 0xB34D

const OP_DXR: uint32 = 0xB22D

const OP_DXTR: uint32 = 0xB3D9

const OP_DXTRA: uint32 = 0xB3D9

const OP_EAR: uint32 = 0xB24F

const OP_ECAG: uint32 = 0xEB4C

const OP_ECTG: uint32 = 0xC801

const OP_ED: uint32 = 0xDE00

const OP_EDMK: uint32 = 0xDF00

const OP_EEDTR: uint32 = 0xB3E5

const OP_EEXTR: uint32 = 0xB3ED

const OP_EFPC: uint32 = 0xB38C

const OP_EPAIR: uint32 = 0xB99A

const OP_EPAR: uint32 = 0xB226

const OP_EPSW: uint32 = 0xB98D

const OP_EREG: uint32 = 0xB249

const OP_EREGG: uint32 = 0xB90E

const OP_ESAIR: uint32 = 0xB99B

const OP_ESAR: uint32 = 0xB227

const OP_ESDTR: uint32 = 0xB3E7

const OP_ESEA: uint32 = 0xB99D

const OP_ESTA: uint32 = 0xB24A

const OP_ESXTR: uint32 = 0xB3EF

const OP_ETND: uint32 = 0xB2EC

const OP_EX: uint32 = 0x4400

const OP_EXRL: uint32 = 0xC600

const OP_FIDBR: uint32 = 0xB35F

const OP_FIDBRA: uint32 = 0xB35F

const OP_FIDR: uint32 = 0xB37F

const OP_FIDTR: uint32 = 0xB3D7

const OP_FIEBR: uint32 = 0xB357

const OP_FIEBRA: uint32 = 0xB357

const OP_FIER: uint32 = 0xB377

const OP_FIXBR: uint32 = 0xB347

const OP_FIXBRA: uint32 = 0xB347

const OP_FIXR: uint32 = 0xB367

const OP_FIXTR: uint32 = 0xB3DF

const OP_FLOGR: uint32 = 0xB983

const OP_HDR: uint32 = 0x2400

const OP_HER: uint32 = 0x3400

const OP_HSCH: uint32 = 0xB231

const OP_IAC: uint32 = 0xB224

const OP_IC: uint32 = 0x4300

const OP_ICM: uint32 = 0xBF00

const OP_ICMH: uint32 = 0xEB80

const OP_ICMY: uint32 = 0xEB81

const OP_ICY: uint32 = 0xE373

const OP_IDTE: uint32 = 0xB98E

const OP_IEDTR: uint32 = 0xB3F6

const OP_IEXTR: uint32 = 0xB3FE

const OP_IIHF: uint32 = 0xC008

const OP_IIHH: uint32 = 0xA500

const OP_IIHL: uint32 = 0xA501

const OP_IILF: uint32 = 0xC009

const OP_IILH: uint32 = 0xA502

const OP_IILL: uint32 = 0xA503

const OP_IPK: uint32 = 0xB20B

const OP_IPM: uint32 = 0xB222

const OP_IPTE: uint32 = 0xB221

const OP_ISKE: uint32 = 0xB229

const OP_IVSK: uint32 = 0xB223

const OP_KDB: uint32 = 0xED18

const OP_KDBR: uint32 = 0xB318

const OP_KDTR: uint32 = 0xB3E0

const OP_KEB: uint32 = 0xED08

const OP_KEBR: uint32 = 0xB308

const OP_KIMD: uint32 = 0xB93E

const OP_KLMD: uint32 = 0xB93F

const OP_KM: uint32 = 0xB92E

const OP_KMAC: uint32 = 0xB91E

const OP_KMC: uint32 = 0xB92F

const OP_KMA: uint32 = 0xB929

const OP_KMCTR: uint32 = 0xB92D

const OP_KMF: uint32 = 0xB92A

const OP_KMO: uint32 = 0xB92B

const OP_KXBR: uint32 = 0xB348

const OP_KXTR: uint32 = 0xB3E8

const OP_L: uint32 = 0x5800

const OP_LA: uint32 = 0x4100

const OP_LAA: uint32 = 0xEBF8

const OP_LAAG: uint32 = 0xEBE8

const OP_LAAL: uint32 = 0xEBFA

const OP_LAALG: uint32 = 0xEBEA

const OP_LAE: uint32 = 0x5100

const OP_LAEY: uint32 = 0xE375

const OP_LAM: uint32 = 0x9A00

const OP_LAMY: uint32 = 0xEB9A

const OP_LAN: uint32 = 0xEBF4

const OP_LANG: uint32 = 0xEBE4

const OP_LAO: uint32 = 0xEBF6

const OP_LAOG: uint32 = 0xEBE6

const OP_LARL: uint32 = 0xC000

const OP_LASP: uint32 = 0xE500

const OP_LAT: uint32 = 0xE39F

const OP_LAX: uint32 = 0xEBF7

const OP_LAXG: uint32 = 0xEBE7

const OP_LAY: uint32 = 0xE371

const OP_LB: uint32 = 0xE376

const OP_LBH: uint32 = 0xE3C0

const OP_LBR: uint32 = 0xB926

const OP_LCDBR: uint32 = 0xB313

const OP_LCDFR: uint32 = 0xB373

const OP_LCDR: uint32 = 0x2300

const OP_LCEBR: uint32 = 0xB303

const OP_LCER: uint32 = 0x3300

const OP_LCGFR: uint32 = 0xB913

const OP_LCGR: uint32 = 0xB903

const OP_LCR: uint32 = 0x1300

const OP_LCTL: uint32 = 0xB700

const OP_LCTLG: uint32 = 0xEB2F

const OP_LCXBR: uint32 = 0xB343

const OP_LCXR: uint32 = 0xB363

const OP_LD: uint32 = 0x6800

const OP_LDE: uint32 = 0xED24

const OP_LDEB: uint32 = 0xED04

const OP_LDEBR: uint32 = 0xB304

const OP_LDER: uint32 = 0xB324

const OP_LDETR: uint32 = 0xB3D4

const OP_LDGR: uint32 = 0xB3C1

const OP_LDR: uint32 = 0x2800

const OP_LDXBR: uint32 = 0xB345

const OP_LDXBRA: uint32 = 0xB345

const OP_LDXR: uint32 = 0x2500

const OP_LDXTR: uint32 = 0xB3DD

const OP_LDY: uint32 = 0xED65

const OP_LE: uint32 = 0x7800

const OP_LEDBR: uint32 = 0xB344

const OP_LEDBRA: uint32 = 0xB344

const OP_LEDR: uint32 = 0x3500

const OP_LEDTR: uint32 = 0xB3D5

const OP_LER: uint32 = 0x3800

const OP_LEXBR: uint32 = 0xB346

const OP_LEXBRA: uint32 = 0xB346

const OP_LEXR: uint32 = 0xB366

const OP_LEY: uint32 = 0xED64

const OP_LFAS: uint32 = 0xB2BD

const OP_LFH: uint32 = 0xE3CA

const OP_LFHAT: uint32 = 0xE3C8

const OP_LFPC: uint32 = 0xB29D

const OP_LG: uint32 = 0xE304

const OP_LGAT: uint32 = 0xE385

const OP_LGB: uint32 = 0xE377

const OP_LGBR: uint32 = 0xB906

const OP_LGDR: uint32 = 0xB3CD

const OP_LGF: uint32 = 0xE314

const OP_LGFI: uint32 = 0xC001

const OP_LGFR: uint32 = 0xB914

const OP_LGFRL: uint32 = 0xC40C

const OP_LGH: uint32 = 0xE315

const OP_LGHI: uint32 = 0xA709

const OP_LGHR: uint32 = 0xB907

const OP_LGHRL: uint32 = 0xC404

const OP_LGR: uint32 = 0xB904

const OP_LGRL: uint32 = 0xC408

const OP_LH: uint32 = 0x4800

const OP_LHH: uint32 = 0xE3C4

const OP_LHI: uint32 = 0xA708

const OP_LHR: uint32 = 0xB927

const OP_LHRL: uint32 = 0xC405

const OP_LHY: uint32 = 0xE378

const OP_LLC: uint32 = 0xE394

const OP_LLCH: uint32 = 0xE3C2

const OP_LLCR: uint32 = 0xB994

const OP_LLGC: uint32 = 0xE390

const OP_LLGCR: uint32 = 0xB984

const OP_LLGF: uint32 = 0xE316

const OP_LLGFAT: uint32 = 0xE39D

const OP_LLGFR: uint32 = 0xB916

const OP_LLGFRL: uint32 = 0xC40E

const OP_LLGH: uint32 = 0xE391

const OP_LLGHR: uint32 = 0xB985

const OP_LLGHRL: uint32 = 0xC406

const OP_LLGT: uint32 = 0xE317

const OP_LLGTAT: uint32 = 0xE39C

const OP_LLGTR: uint32 = 0xB917

const OP_LLH: uint32 = 0xE395

const OP_LLHH: uint32 = 0xE3C6

const OP_LLHR: uint32 = 0xB995

const OP_LLHRL: uint32 = 0xC402

const OP_LLIHF: uint32 = 0xC00E

const OP_LLIHH: uint32 = 0xA50C

const OP_LLIHL: uint32 = 0xA50D

const OP_LLILF: uint32 = 0xC00F

const OP_LLILH: uint32 = 0xA50E

const OP_LLILL: uint32 = 0xA50F

const OP_LM: uint32 = 0x9800

const OP_LMD: uint32 = 0xEF00

const OP_LMG: uint32 = 0xEB04

const OP_LMH: uint32 = 0xEB96

const OP_LMY: uint32 = 0xEB98

const OP_LNDBR: uint32 = 0xB311

const OP_LNDFR: uint32 = 0xB371

const OP_LNDR: uint32 = 0x2100

const OP_LNEBR: uint32 = 0xB301

const OP_LNER: uint32 = 0x3100

const OP_LNGFR: uint32 = 0xB911

const OP_LNGR: uint32 = 0xB901

const OP_LNR: uint32 = 0x1100

const OP_LNXBR: uint32 = 0xB341

const OP_LNXR: uint32 = 0xB361

const OP_LOC: uint32 = 0xEBF2

const OP_LOCG: uint32 = 0xEBE2

const OP_LOCGR: uint32 = 0xB9E2

const OP_LOCR: uint32 = 0xB9F2

const OP_LPD: uint32 = 0xC804

const OP_LPDBR: uint32 = 0xB310

const OP_LPDFR: uint32 = 0xB370

const OP_LPDG: uint32 = 0xC805

const OP_LPDR: uint32 = 0x2000

const OP_LPEBR: uint32 = 0xB300

const OP_LPER: uint32 = 0x3000

const OP_LPGFR: uint32 = 0xB910

const OP_LPGR: uint32 = 0xB900

const OP_LPQ: uint32 = 0xE38F

const OP_LPR: uint32 = 0x1000

const OP_LPSW: uint32 = 0x8200

const OP_LPSWE: uint32 = 0xB2B2

const OP_LPTEA: uint32 = 0xB9AA

const OP_LPXBR: uint32 = 0xB340

const OP_LPXR: uint32 = 0xB360

const OP_LR: uint32 = 0x1800

const OP_LRA: uint32 = 0xB100

const OP_LRAG: uint32 = 0xE303

const OP_LRAY: uint32 = 0xE313

const OP_LRDR: uint32 = 0x2500

const OP_LRER: uint32 = 0x3500

const OP_LRL: uint32 = 0xC40D

const OP_LRV: uint32 = 0xE31E

const OP_LRVG: uint32 = 0xE30F

const OP_LRVGR: uint32 = 0xB90F

const OP_LRVH: uint32 = 0xE31F

const OP_LRVR: uint32 = 0xB91F

const OP_LT: uint32 = 0xE312

const OP_LTDBR: uint32 = 0xB312

const OP_LTDR: uint32 = 0x2200

const OP_LTDTR: uint32 = 0xB3D6

const OP_LTEBR: uint32 = 0xB302

const OP_LTER: uint32 = 0x3200

const OP_LTG: uint32 = 0xE302

const OP_LTGF: uint32 = 0xE332

const OP_LTGFR: uint32 = 0xB912

const OP_LTGR: uint32 = 0xB902

const OP_LTR: uint32 = 0x1200

const OP_LTXBR: uint32 = 0xB342

const OP_LTXR: uint32 = 0xB362

const OP_LTXTR: uint32 = 0xB3DE

const OP_LURA: uint32 = 0xB24B

const OP_LURAG: uint32 = 0xB905

const OP_LXD: uint32 = 0xED25

const OP_LXDB: uint32 = 0xED05

const OP_LXDBR: uint32 = 0xB305

const OP_LXDR: uint32 = 0xB325

const OP_LXDTR: uint32 = 0xB3DC

const OP_LXE: uint32 = 0xED26

const OP_LXEB: uint32 = 0xED06

const OP_LXEBR: uint32 = 0xB306

const OP_LXER: uint32 = 0xB326

const OP_LXR: uint32 = 0xB365

const OP_LY: uint32 = 0xE358

const OP_LZDR: uint32 = 0xB375

const OP_LZER: uint32 = 0xB374

const OP_LZXR: uint32 = 0xB376

const OP_M: uint32 = 0x5C00

const OP_MAD: uint32 = 0xED3E

const OP_MADB: uint32 = 0xED1E

const OP_MADBR: uint32 = 0xB31E

const OP_MADR: uint32 = 0xB33E

const OP_MAE: uint32 = 0xED2E

const OP_MAEB: uint32 = 0xED0E

const OP_MAEBR: uint32 = 0xB30E

const OP_MAER: uint32 = 0xB32E

const OP_MAY: uint32 = 0xED3A

const OP_MAYH: uint32 = 0xED3C

const OP_MAYHR: uint32 = 0xB33C

const OP_MAYL: uint32 = 0xED38

const OP_MAYLR: uint32 = 0xB338

const OP_MAYR: uint32 = 0xB33A

const OP_MC: uint32 = 0xAF00

const OP_MD: uint32 = 0x6C00

const OP_MDB: uint32 = 0xED1C

const OP_MDBR: uint32 = 0xB31C

const OP_MDE: uint32 = 0x7C00

const OP_MDEB: uint32 = 0xED0C

const OP_MDEBR: uint32 = 0xB30C

const OP_MDER: uint32 = 0x3C00

const OP_MDR: uint32 = 0x2C00

const OP_MDTR: uint32 = 0xB3D0

const OP_MDTRA: uint32 = 0xB3D0

const OP_ME: uint32 = 0x7C00

const OP_MEE: uint32 = 0xED37

const OP_MEEB: uint32 = 0xED17

const OP_MEEBR: uint32 = 0xB317

const OP_MEER: uint32 = 0xB337

const OP_MER: uint32 = 0x3C00

const OP_MFY: uint32 = 0xE35C

const OP_MGHI: uint32 = 0xA70D

const OP_MH: uint32 = 0x4C00

const OP_MHI: uint32 = 0xA70C

const OP_MHY: uint32 = 0xE37C

const OP_ML: uint32 = 0xE396

const OP_MLG: uint32 = 0xE386

const OP_MLGR: uint32 = 0xB986

const OP_MLR: uint32 = 0xB996

const OP_MP: uint32 = 0xFC00

const OP_MR: uint32 = 0x1C00

const OP_MS: uint32 = 0x7100

const OP_MSCH: uint32 = 0xB232

const OP_MSD: uint32 = 0xED3F

const OP_MSDB: uint32 = 0xED1F

const OP_MSDBR: uint32 = 0xB31F

const OP_MSDR: uint32 = 0xB33F

const OP_MSE: uint32 = 0xED2F

const OP_MSEB: uint32 = 0xED0F

const OP_MSEBR: uint32 = 0xB30F

const OP_MSER: uint32 = 0xB32F

const OP_MSFI: uint32 = 0xC201

const OP_MSG: uint32 = 0xE30C

const OP_MSGF: uint32 = 0xE31C

const OP_MSGFI: uint32 = 0xC200

const OP_MSGFR: uint32 = 0xB91C

const OP_MSGR: uint32 = 0xB90C

const OP_MSR: uint32 = 0xB252

const OP_MSTA: uint32 = 0xB247

const OP_MSY: uint32 = 0xE351

const OP_MVC: uint32 = 0xD200

const OP_MVCDK: uint32 = 0xE50F

const OP_MVCIN: uint32 = 0xE800

const OP_MVCK: uint32 = 0xD900

const OP_MVCL: uint32 = 0x0E00

const OP_MVCLE: uint32 = 0xA800

const OP_MVCLU: uint32 = 0xEB8E

const OP_MVCOS: uint32 = 0xC800

const OP_MVCP: uint32 = 0xDA00

const OP_MVCS: uint32 = 0xDB00

const OP_MVCSK: uint32 = 0xE50E

const OP_MVGHI: uint32 = 0xE548

const OP_MVHHI: uint32 = 0xE544

const OP_MVHI: uint32 = 0xE54C

const OP_MVI: uint32 = 0x9200

const OP_MVIY: uint32 = 0xEB52

const OP_MVN: uint32 = 0xD100

const OP_MVO: uint32 = 0xF100

const OP_MVPG: uint32 = 0xB254

const OP_MVST: uint32 = 0xB255

const OP_MVZ: uint32 = 0xD300

const OP_MXBR: uint32 = 0xB34C

const OP_MXD: uint32 = 0x6700

const OP_MXDB: uint32 = 0xED07

const OP_MXDBR: uint32 = 0xB307

const OP_MXDR: uint32 = 0x2700

const OP_MXR: uint32 = 0x2600

const OP_MXTR: uint32 = 0xB3D8

const OP_MXTRA: uint32 = 0xB3D8

const OP_MY: uint32 = 0xED3B

const OP_MYH: uint32 = 0xED3D

const OP_MYHR: uint32 = 0xB33D

const OP_MYL: uint32 = 0xED39

const OP_MYLR: uint32 = 0xB339

const OP_MYR: uint32 = 0xB33B

const OP_N: uint32 = 0x5400

const OP_NC: uint32 = 0xD400

const OP_NG: uint32 = 0xE380

const OP_NGR: uint32 = 0xB980

const OP_NGRK: uint32 = 0xB9E4

const OP_NI: uint32 = 0x9400

const OP_NIAI: uint32 = 0xB2FA

const OP_NIHF: uint32 = 0xC00A

const OP_NIHH: uint32 = 0xA504

const OP_NIHL: uint32 = 0xA505

const OP_NILF: uint32 = 0xC00B

const OP_NILH: uint32 = 0xA506

const OP_NILL: uint32 = 0xA507

const OP_NIY: uint32 = 0xEB54

const OP_NR: uint32 = 0x1400

const OP_NRK: uint32 = 0xB9F4

const OP_NTSTG: uint32 = 0xE325

const OP_NY: uint32 = 0xE354

const OP_O: uint32 = 0x5600

const OP_OC: uint32 = 0xD600

const OP_OG: uint32 = 0xE381

const OP_OGR: uint32 = 0xB981

const OP_OGRK: uint32 = 0xB9E6

const OP_OI: uint32 = 0x9600

const OP_OIHF: uint32 = 0xC00C

const OP_OIHH: uint32 = 0xA508

const OP_OIHL: uint32 = 0xA509

const OP_OILF: uint32 = 0xC00D

const OP_OILH: uint32 = 0xA50A

const OP_OILL: uint32 = 0xA50B

const OP_OIY: uint32 = 0xEB56

const OP_OR: uint32 = 0x1600

const OP_ORK: uint32 = 0xB9F6

const OP_OY: uint32 = 0xE356

const OP_PACK: uint32 = 0xF200

const OP_PALB: uint32 = 0xB248

const OP_PC: uint32 = 0xB218

const OP_PCC: uint32 = 0xB92C

const OP_PCKMO: uint32 = 0xB928

const OP_PFD: uint32 = 0xE336

const OP_PFDRL: uint32 = 0xC602

const OP_PFMF: uint32 = 0xB9AF

const OP_PFPO: uint32 = 0x010A

const OP_PGIN: uint32 = 0xB22E

const OP_PGOUT: uint32 = 0xB22F

const OP_PKA: uint32 = 0xE900

const OP_PKU: uint32 = 0xE100

const OP_PLO: uint32 = 0xEE00

const OP_POPCNT: uint32 = 0xB9E1

const OP_PPA: uint32 = 0xB2E8

const OP_PR: uint32 = 0x0101

const OP_PT: uint32 = 0xB228

const OP_PTF: uint32 = 0xB9A2

const OP_PTFF: uint32 = 0x0104

const OP_PTI: uint32 = 0xB99E

const OP_PTLB: uint32 = 0xB20D

const OP_QADTR: uint32 = 0xB3F5

const OP_QAXTR: uint32 = 0xB3FD

const OP_RCHP: uint32 = 0xB23B

const OP_RISBG: uint32 = 0xEC55

const OP_RISBGN: uint32 = 0xEC59

const OP_RISBHG: uint32 = 0xEC5D

const OP_RISBLG: uint32 = 0xEC51

const OP_RLL: uint32 = 0xEB1D

const OP_RLLG: uint32 = 0xEB1C

const OP_RNSBG: uint32 = 0xEC54

const OP_ROSBG: uint32 = 0xEC56

const OP_RP: uint32 = 0xB277

const OP_RRBE: uint32 = 0xB22A

const OP_RRBM: uint32 = 0xB9AE

const OP_RRDTR: uint32 = 0xB3F7

const OP_RRXTR: uint32 = 0xB3FF

const OP_RSCH: uint32 = 0xB238

const OP_RXSBG: uint32 = 0xEC57

const OP_S: uint32 = 0x5B00

const OP_SAC: uint32 = 0xB219

const OP_SACF: uint32 = 0xB279

const OP_SAL: uint32 = 0xB237

const OP_SAM24: uint32 = 0x010C

const OP_SAM31: uint32 = 0x010D

const OP_SAM64: uint32 = 0x010E

const OP_SAR: uint32 = 0xB24E

const OP_SCHM: uint32 = 0xB23C

const OP_SCK: uint32 = 0xB204

const OP_SCKC: uint32 = 0xB206

const OP_SCKPF: uint32 = 0x0107

const OP_SD: uint32 = 0x6B00

const OP_SDB: uint32 = 0xED1B

const OP_SDBR: uint32 = 0xB31B

const OP_SDR: uint32 = 0x2B00

const OP_SDTR: uint32 = 0xB3D3

const OP_SDTRA: uint32 = 0xB3D3

const OP_SE: uint32 = 0x7B00

const OP_SEB: uint32 = 0xED0B

const OP_SEBR: uint32 = 0xB30B

const OP_SER: uint32 = 0x3B00

const OP_SFASR: uint32 = 0xB385

const OP_SFPC: uint32 = 0xB384

const OP_SG: uint32 = 0xE309

const OP_SGF: uint32 = 0xE319

const OP_SGFR: uint32 = 0xB919

const OP_SGR: uint32 = 0xB909

const OP_SGRK: uint32 = 0xB9E9

const OP_SH: uint32 = 0x4B00

const OP_SHHHR: uint32 = 0xB9C9

const OP_SHHLR: uint32 = 0xB9D9

const OP_SHY: uint32 = 0xE37B

const OP_SIGP: uint32 = 0xAE00

const OP_SL: uint32 = 0x5F00

const OP_SLA: uint32 = 0x8B00

const OP_SLAG: uint32 = 0xEB0B

const OP_SLAK: uint32 = 0xEBDD

const OP_SLB: uint32 = 0xE399

const OP_SLBG: uint32 = 0xE389

const OP_SLBGR: uint32 = 0xB989

const OP_SLBR: uint32 = 0xB999

const OP_SLDA: uint32 = 0x8F00

const OP_SLDL: uint32 = 0x8D00

const OP_SLDT: uint32 = 0xED40

const OP_SLFI: uint32 = 0xC205

const OP_SLG: uint32 = 0xE30B

const OP_SLGF: uint32 = 0xE31B

const OP_SLGFI: uint32 = 0xC204

const OP_SLGFR: uint32 = 0xB91B

const OP_SLGR: uint32 = 0xB90B

const OP_SLGRK: uint32 = 0xB9EB

const OP_SLHHHR: uint32 = 0xB9CB

const OP_SLHHLR: uint32 = 0xB9DB

const OP_SLL: uint32 = 0x8900

const OP_SLLG: uint32 = 0xEB0D

const OP_SLLK: uint32 = 0xEBDF

const OP_SLR: uint32 = 0x1F00

const OP_SLRK: uint32 = 0xB9FB

const OP_SLXT: uint32 = 0xED48

const OP_SLY: uint32 = 0xE35F

const OP_SP: uint32 = 0xFB00

const OP_SPKA: uint32 = 0xB20A

const OP_SPM: uint32 = 0x0400

const OP_SPT: uint32 = 0xB208

const OP_SPX: uint32 = 0xB210

const OP_SQD: uint32 = 0xED35

const OP_SQDB: uint32 = 0xED15

const OP_SQDBR: uint32 = 0xB315

const OP_SQDR: uint32 = 0xB244

const OP_SQE: uint32 = 0xED34

const OP_SQEB: uint32 = 0xED14

const OP_SQEBR: uint32 = 0xB314

const OP_SQER: uint32 = 0xB245

const OP_SQXBR: uint32 = 0xB316

const OP_SQXR: uint32 = 0xB336

const OP_SR: uint32 = 0x1B00

const OP_SRA: uint32 = 0x8A00

const OP_SRAG: uint32 = 0xEB0A

const OP_SRAK: uint32 = 0xEBDC

const OP_SRDA: uint32 = 0x8E00

const OP_SRDL: uint32 = 0x8C00

const OP_SRDT: uint32 = 0xED41

const OP_SRK: uint32 = 0xB9F9

const OP_SRL: uint32 = 0x8800

const OP_SRLG: uint32 = 0xEB0C

const OP_SRLK: uint32 = 0xEBDE

const OP_SRNM: uint32 = 0xB299

const OP_SRNMB: uint32 = 0xB2B8

const OP_SRNMT: uint32 = 0xB2B9

const OP_SRP: uint32 = 0xF000

const OP_SRST: uint32 = 0xB25E

const OP_SRSTU: uint32 = 0xB9BE

const OP_SRXT: uint32 = 0xED49

const OP_SSAIR: uint32 = 0xB99F

const OP_SSAR: uint32 = 0xB225

const OP_SSCH: uint32 = 0xB233

const OP_SSKE: uint32 = 0xB22B

const OP_SSM: uint32 = 0x8000

const OP_ST: uint32 = 0x5000

const OP_STAM: uint32 = 0x9B00

const OP_STAMY: uint32 = 0xEB9B

const OP_STAP: uint32 = 0xB212

const OP_STC: uint32 = 0x4200

const OP_STCH: uint32 = 0xE3C3

const OP_STCK: uint32 = 0xB205

const OP_STCKC: uint32 = 0xB207

const OP_STCKE: uint32 = 0xB278

const OP_STCKF: uint32 = 0xB27C

const OP_STCM: uint32 = 0xBE00

const OP_STCMH: uint32 = 0xEB2C

const OP_STCMY: uint32 = 0xEB2D

const OP_STCPS: uint32 = 0xB23A

const OP_STCRW: uint32 = 0xB239

const OP_STCTG: uint32 = 0xEB25

const OP_STCTL: uint32 = 0xB600

const OP_STCY: uint32 = 0xE372

const OP_STD: uint32 = 0x6000

const OP_STDY: uint32 = 0xED67

const OP_STE: uint32 = 0x7000

const OP_STEY: uint32 = 0xED66

const OP_STFH: uint32 = 0xE3CB

const OP_STFL: uint32 = 0xB2B1

const OP_STFLE: uint32 = 0xB2B0

const OP_STFPC: uint32 = 0xB29C

const OP_STG: uint32 = 0xE324

const OP_STGRL: uint32 = 0xC40B

const OP_STH: uint32 = 0x4000

const OP_STHH: uint32 = 0xE3C7

const OP_STHRL: uint32 = 0xC407

const OP_STHY: uint32 = 0xE370

const OP_STIDP: uint32 = 0xB202

const OP_STM: uint32 = 0x9000

const OP_STMG: uint32 = 0xEB24

const OP_STMH: uint32 = 0xEB26

const OP_STMY: uint32 = 0xEB90

const OP_STNSM: uint32 = 0xAC00

const OP_STOC: uint32 = 0xEBF3

const OP_STOCG: uint32 = 0xEBE3

const OP_STOSM: uint32 = 0xAD00

const OP_STPQ: uint32 = 0xE38E

const OP_STPT: uint32 = 0xB209

const OP_STPX: uint32 = 0xB211

const OP_STRAG: uint32 = 0xE502

const OP_STRL: uint32 = 0xC40F

const OP_STRV: uint32 = 0xE33E

const OP_STRVG: uint32 = 0xE32F

const OP_STRVH: uint32 = 0xE33F

const OP_STSCH: uint32 = 0xB234

const OP_STSI: uint32 = 0xB27D

const OP_STURA: uint32 = 0xB246

const OP_STURG: uint32 = 0xB925

const OP_STY: uint32 = 0xE350

const OP_SU: uint32 = 0x7F00

const OP_SUR: uint32 = 0x3F00

const OP_SVC: uint32 = 0x0A00

const OP_SW: uint32 = 0x6F00

const OP_SWR: uint32 = 0x2F00

const OP_SXBR: uint32 = 0xB34B

const OP_SXR: uint32 = 0x3700

const OP_SXTR: uint32 = 0xB3DB

const OP_SXTRA: uint32 = 0xB3DB

const OP_SY: uint32 = 0xE35B

const OP_TABORT: uint32 = 0xB2FC

const OP_TAM: uint32 = 0x010B

const OP_TAR: uint32 = 0xB24C

const OP_TB: uint32 = 0xB22C

const OP_TBDR: uint32 = 0xB351

const OP_TBEDR: uint32 = 0xB350

const OP_TBEGIN: uint32 = 0xE560

const OP_TBEGINC: uint32 = 0xE561

const OP_TCDB: uint32 = 0xED11

const OP_TCEB: uint32 = 0xED10

const OP_TCXB: uint32 = 0xED12

const OP_TDCDT: uint32 = 0xED54

const OP_TDCET: uint32 = 0xED50

const OP_TDCXT: uint32 = 0xED58

const OP_TDGDT: uint32 = 0xED55

const OP_TDGET: uint32 = 0xED51

const OP_TDGXT: uint32 = 0xED59

const OP_TEND: uint32 = 0xB2F8

const OP_THDER: uint32 = 0xB358

const OP_THDR: uint32 = 0xB359

const OP_TM: uint32 = 0x9100

const OP_TMH: uint32 = 0xA700

const OP_TMHH: uint32 = 0xA702

const OP_TMHL: uint32 = 0xA703

const OP_TML: uint32 = 0xA701

const OP_TMLH: uint32 = 0xA700

const OP_TMLL: uint32 = 0xA701

const OP_TMY: uint32 = 0xEB51

const OP_TP: uint32 = 0xEBC0

const OP_TPI: uint32 = 0xB236

const OP_TPROT: uint32 = 0xE501

const OP_TR: uint32 = 0xDC00

const OP_TRACE: uint32 = 0x9900

const OP_TRACG: uint32 = 0xEB0F

const OP_TRAP2: uint32 = 0x01FF

const OP_TRAP4: uint32 = 0xB2FF

const OP_TRE: uint32 = 0xB2A5

const OP_TROO: uint32 = 0xB993

const OP_TROT: uint32 = 0xB992

const OP_TRT: uint32 = 0xDD00

const OP_TRTE: uint32 = 0xB9BF

const OP_TRTO: uint32 = 0xB991

const OP_TRTR: uint32 = 0xD000

const OP_TRTRE: uint32 = 0xB9BD

const OP_TRTT: uint32 = 0xB990

const OP_TS: uint32 = 0x9300

const OP_TSCH: uint32 = 0xB235

const OP_UNPK: uint32 = 0xF300

const OP_UNPKA: uint32 = 0xEA00

const OP_UNPKU: uint32 = 0xE200

const OP_UPT: uint32 = 0x0102

const OP_X: uint32 = 0x5700

const OP_XC: uint32 = 0xD700

const OP_XG: uint32 = 0xE382

const OP_XGR: uint32 = 0xB982

const OP_XGRK: uint32 = 0xB9E7

const OP_XI: uint32 = 0x9700

const OP_XIHF: uint32 = 0xC006

const OP_XILF: uint32 = 0xC007

const OP_XIY: uint32 = 0xEB57

const OP_XR: uint32 = 0x1700

const OP_XRK: uint32 = 0xB9F7

const OP_XSCH: uint32 = 0xB276

const OP_XY: uint32 = 0xE357

const OP_ZAP: uint32 = 0xF800

const OP_BRRK: uint32 = 0x0001

// added in z13
const OP_CXPT: uint32 = 0xEDAF

const OP_CDPT: uint32 = 0xEDAE

const OP_CPXT: uint32 = 0xEDAD

const OP_CPDT: uint32 = 0xEDAC

const OP_LZRF: uint32 = 0xE33B

const OP_LZRG: uint32 = 0xE32A

const OP_LCCB: uint32 = 0xE727

const OP_LOCHHI: uint32 = 0xEC4E

const OP_LOCHI: uint32 = 0xEC42

const OP_LOCGHI: uint32 = 0xEC46

const OP_LOCFH: uint32 = 0xEBE0

const OP_LOCFHR: uint32 = 0xB9E0

const OP_LLZRGF: uint32 = 0xE33A

const OP_STOCFH: uint32 = 0xEBE1

const OP_VA: uint32 = 0xE7F3

const OP_VACC: uint32 = 0xE7F1

const OP_VAC: uint32 = 0xE7BB

const OP_VACCC: uint32 = 0xE7B9

const OP_VN: uint32 = 0xE768

const OP_VNC: uint32 = 0xE769

const OP_VAVG: uint32 = 0xE7F2

const OP_VAVGL: uint32 = 0xE7F0

const OP_VCKSM: uint32 = 0xE766

const OP_VCEQ: uint32 = 0xE7F8

const OP_VCH: uint32 = 0xE7FB

const OP_VCHL: uint32 = 0xE7F9

const OP_VCLZ: uint32 = 0xE753

const OP_VCTZ: uint32 = 0xE752

const OP_VEC: uint32 = 0xE7DB

const OP_VECL: uint32 = 0xE7D9

const OP_VERIM: uint32 = 0xE772

const OP_VERLL: uint32 = 0xE733

const OP_VERLLV: uint32 = 0xE773

const OP_VESLV: uint32 = 0xE770

const OP_VESL: uint32 = 0xE730

const OP_VESRA: uint32 = 0xE73A

const OP_VESRAV: uint32 = 0xE77A

const OP_VESRL: uint32 = 0xE738

const OP_VESRLV: uint32 = 0xE778

const OP_VX: uint32 = 0xE76D

const OP_VFAE: uint32 = 0xE782

const OP_VFEE: uint32 = 0xE780

const OP_VFENE: uint32 = 0xE781

const OP_VFA: uint32 = 0xE7E3

const OP_WFK: uint32 = 0xE7CA

const OP_VFCE: uint32 = 0xE7E8

const OP_VFCH: uint32 = 0xE7EB

const OP_VFCHE: uint32 = 0xE7EA

const OP_WFC: uint32 = 0xE7CB

const OP_VCDG: uint32 = 0xE7C3

const OP_VCDLG: uint32 = 0xE7C1

const OP_VCGD: uint32 = 0xE7C2

const OP_VCLGD: uint32 = 0xE7C0

const OP_VFD: uint32 = 0xE7E5

const OP_VLDE: uint32 = 0xE7C4

const OP_VLED: uint32 = 0xE7C5

const OP_VFM: uint32 = 0xE7E7

const OP_VFMA: uint32 = 0xE78F

const OP_VFMS: uint32 = 0xE78E

const OP_VFPSO: uint32 = 0xE7CC

const OP_VFSQ: uint32 = 0xE7CE

const OP_VFS: uint32 = 0xE7E2

const OP_VFTCI: uint32 = 0xE74A

const OP_VGFM: uint32 = 0xE7B4

const OP_VGFMA: uint32 = 0xE7BC

const OP_VGEF: uint32 = 0xE713

const OP_VGEG: uint32 = 0xE712

const OP_VGBM: uint32 = 0xE744

const OP_VGM: uint32 = 0xE746

const OP_VISTR: uint32 = 0xE75C

const OP_VL: uint32 = 0xE706

const OP_VLR: uint32 = 0xE756

const OP_VLREP: uint32 = 0xE705

const OP_VLC: uint32 = 0xE7DE

const OP_VLEH: uint32 = 0xE701

const OP_VLEF: uint32 = 0xE703

const OP_VLEG: uint32 = 0xE702

const OP_VLEB: uint32 = 0xE700

const OP_VLEIH: uint32 = 0xE741

const OP_VLEIF: uint32 = 0xE743

const OP_VLEIG: uint32 = 0xE742

const OP_VLEIB: uint32 = 0xE740

const OP_VFI: uint32 = 0xE7C7

const OP_VLGV: uint32 = 0xE721

const OP_VLLEZ: uint32 = 0xE704

const OP_VLM: uint32 = 0xE736

const OP_VLP: uint32 = 0xE7DF

const OP_VLBB: uint32 = 0xE707

const OP_VLVG: uint32 = 0xE722

const OP_VLVGP: uint32 = 0xE762

const OP_VLL: uint32 = 0xE737

const OP_VMX: uint32 = 0xE7FF

const OP_VMXL: uint32 = 0xE7FD

const OP_VMRH: uint32 = 0xE761

const OP_VMRL: uint32 = 0xE760

const OP_VMN: uint32 = 0xE7FE

const OP_VMNL: uint32 = 0xE7FC

const OP_VMAE: uint32 = 0xE7AE

const OP_VMAH: uint32 = 0xE7AB

const OP_VMALE: uint32 = 0xE7AC

const OP_VMALH: uint32 = 0xE7A9

const OP_VMALO: uint32 = 0xE7AD

const OP_VMAL: uint32 = 0xE7AA

const OP_VMAO: uint32 = 0xE7AF

const OP_VME: uint32 = 0xE7A6

const OP_VMH: uint32 = 0xE7A3

const OP_VMLE: uint32 = 0xE7A4

const OP_VMLH: uint32 = 0xE7A1

const OP_VMLO: uint32 = 0xE7A5

const OP_VML: uint32 = 0xE7A2

const OP_VMO: uint32 = 0xE7A7

const OP_VNO: uint32 = 0xE76B

const OP_VO: uint32 = 0xE76A

const OP_VPK: uint32 = 0xE794

const OP_VPKLS: uint32 = 0xE795

const OP_VPKS: uint32 = 0xE797

const OP_VPERM: uint32 = 0xE78C

const OP_VPDI: uint32 = 0xE784

const OP_VPOPCT: uint32 = 0xE750

const OP_VREP: uint32 = 0xE74D

const OP_VREPI: uint32 = 0xE745

const OP_VSCEF: uint32 = 0xE71B

const OP_VSCEG: uint32 = 0xE71A

const OP_VSEL: uint32 = 0xE78D

const OP_VSL: uint32 = 0xE774

const OP_VSLB: uint32 = 0xE775

const OP_VSLDB: uint32 = 0xE777

const OP_VSRA: uint32 = 0xE77E

const OP_VSRAB: uint32 = 0xE77F

const OP_VSRL: uint32 = 0xE77C

const OP_VSRLB: uint32 = 0xE77D

const OP_VSEG: uint32 = 0xE75F

const OP_VST: uint32 = 0xE70E

const OP_VSTEH: uint32 = 0xE709

const OP_VSTEF: uint32 = 0xE70B

const OP_VSTEG: uint32 = 0xE70A

const OP_VSTEB: uint32 = 0xE708

const OP_VSTM: uint32 = 0xE73E

const OP_VSTRL: uint32 = 0xE63D

const OP_VSTL: uint32 = 0xE73F

const OP_VSTRC: uint32 = 0xE78A

const OP_VS: uint32 = 0xE7F7

const OP_VSCBI: uint32 = 0xE7F5

const OP_VSBCBI: uint32 = 0xE7BD

const OP_VSBI: uint32 = 0xE7BF

const OP_VSUMG: uint32 = 0xE765

const OP_VSUMQ: uint32 = 0xE767

const OP_VSUM: uint32 = 0xE764

const OP_VTM: uint32 = 0xE7D8

const OP_VUPH: uint32 = 0xE7D7

const OP_VUPLH: uint32 = 0xE7D5

const OP_VUPLL: uint32 = 0xE7D4

const OP_VUPL: uint32 = 0xE7D6

const OP_VMSL: uint32 = 0xE7B8

const OP_VFMAX: uint32 = 0xE7EF

const OP_VFMIN: uint32 = 0xE7EE

// added in z15
const OP_KDSA: uint32 = 0xB93A

function oclass(a: &obj::Addr) -> integer {
    return (a.class as integer) - 1
}

// Add a relocation for the immediate in a RIL style instruction.
// The addend will be adjusted as required.
function (mutable c: &Ctxtz).addrilreloc(sym: &obj::LSym, add: int64) {
    if sym == nil {
        c.ctxt.diag("require symbol to apply relocation")
    }
    let offset = 2 as int64
    c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_PCRELDBL, off: (c.pc + offset) as int32, siz: 4, sym: sym, add: add + offset + 4 })
}

// Add a CALL relocation for the immediate in a RIL style instruction.
// The addend will be adjusted as required.
function (mutable c: &Ctxtz).addcallreloc(sym: &obj::LSym, add: int64) {
    if sym == nil {
        c.ctxt.diag("require symbol to apply relocation")
    }
    let offset = 2 as int64
    c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_CALL, off: (c.pc + offset) as int32, siz: 4, sym: sym, add: add + offset + (4 as int64) })
}

function (mutable c: &Ctxtz).branch_mask(p: &obj::Prog) -> CCMask {
    when p.as is {
        ABRC | ALOCR | ALOCGR | ACRJ | ACGRJ | ACIJ | ACGIJ | ACLRJ | ACLGRJ | ACLIJ | ACLGIJ => {
            return p.from.offset as CCMask
        }
        ABEQ | ACMPBEQ | ACMPUBEQ | AMOVDEQ => {
            return EQUAL
        }
        ABGE | ACMPBGE | ACMPUBGE | AMOVDGE => {
            return GREATER_OR_EQUAL
        }
        ABGT | ACMPBGT | ACMPUBGT | AMOVDGT => {
            return GREATER
        }
        ABLE | ACMPBLE | ACMPUBLE | AMOVDLE => {
            return LESS_OR_EQUAL
        }
        ABLT | ACMPBLT | ACMPUBLT | AMOVDLT => {
            return LESS
        }
        ABNE | ACMPBNE | ACMPUBNE | AMOVDNE => {
            return NOT_EQUAL
        }
        ABLEU => {
            return NOT_GREATER
        }
        ABLTU => {
            return LESS_OR_UNORDERED
        }
        ABVC => {
            return NEVER
        }
        ABVS => {
            return UNORDERED
        }
    }
    c.ctxt.diag("unknown conditional branch %v", p.as)
    return ALWAYS
}

function regtmp(mutable p: &obj::Prog) -> uint32 {
    p.mark |= USETMP
    return REGTMP
}

function (mutable c: &Ctxtz).asmout(mutable p: &obj::Prog, mutable asm: &[byte]) {
    let o = c.oplook(p)
    if o == nil {
        return
    }
    when o.i is {
        0 => {
            break
        }
        1 => {
            when p.as is {
                AMOVD => {
                    z_rre(OP_LGR, p.to.reg as uint32, p.from.reg as uint32, asm)
                }
                AMOVW => {
                    z_rre(OP_LGFR, p.to.reg as uint32, p.from.reg as uint32, asm)
                }
                AMOVH => {
                    z_rre(OP_LGHR, p.to.reg as uint32, p.from.reg as uint32, asm)
                }
                AMOVB => {
                    z_rre(OP_LGBR, p.to.reg as uint32, p.from.reg as uint32, asm)
                }
                AMOVWZ => {
                    z_rre(OP_LLGFR, p.to.reg as uint32, p.from.reg as uint32, asm)
                }
                AMOVHZ => {
                    z_rre(OP_LLGHR, p.to.reg as uint32, p.from.reg as uint32, asm)
                }
                AMOVBZ => {
                    z_rre(OP_LLGCR, p.to.reg as uint32, p.from.reg as uint32, asm)
                }
                AMOVDBR => {
                    z_rre(OP_LRVGR, p.to.reg as uint32, p.from.reg as uint32, asm)
                }
                AMOVWBR => {
                    z_rre(OP_LRVR, p.to.reg as uint32, p.from.reg as uint32, asm)
                }
                AFMOVD | AFMOVS => {
                    z_rr(OP_LDR, p.to.reg as uint32, p.from.reg as uint32, asm)
                }
                _ => {
                    c.ctxt.diag("unhandled operation: %v", p.as)
                }
            }
        }
        2 => {
            let mutable r = p.reg
            if r == 0 {
                r = p.to.reg
            }
            let mutable opcode: uint32 = 0
            when p.as is {
                AADD => {
                    opcode = OP_AGRK
                }
                AADDC => {
                    opcode = OP_ALGRK
                }
                AADDE => {
                    opcode = OP_ALCGR
                }
                AADDW => {
                    opcode = OP_ARK
                }
                AMULLW => {
                    opcode = OP_MSGFR
                }
                AMULLD => {
                    opcode = OP_MSGR
                }
                ADIVW | AMODW => {
                    opcode = OP_DSGFR
                }
                ADIVWU | AMODWU => {
                    opcode = OP_DLR
                }
                ADIVD | AMODD => {
                    opcode = OP_DSGR
                }
                ADIVDU | AMODDU => {
                    opcode = OP_DLGR
                }
                _ => {
                    c.ctxt.diag("invalid opcode")
                }
            }
            when p.as is {
                AADD | AADDC | AADDW => {
                    if p.as == AADDW and r == p.to.reg {
                        z_rr(OP_AR, p.to.reg as uint32, p.from.reg as uint32, asm)
                    } else {
                        z_rrf(opcode, p.from.reg as uint32, 0, p.to.reg as uint32, r as uint32, asm)
                    }
                }
                AADDE | AMULLW | AMULLD => {
                    if r == p.to.reg {
                        z_rre(opcode, p.to.reg as uint32, p.from.reg as uint32, asm)
                    } else if p.from.reg == p.to.reg {
                        z_rre(opcode, p.to.reg as uint32, r as uint32, asm)
                    } else {
                        z_rre(OP_LGR, p.to.reg as uint32, r as uint32, asm)
                        z_rre(opcode, p.to.reg as uint32, p.from.reg as uint32, asm)
                    }
                }
                ADIVW | ADIVWU | ADIVD | ADIVDU => {
                    if p.as == ADIVWU or p.as == ADIVDU {
                        z_ri(OP_LGHI, regtmp(p), 0, asm)
                    }
                    z_rre(OP_LGR, REGTMP2, r as uint32, asm)
                    z_rre(opcode, regtmp(p), p.from.reg as uint32, asm)
                    z_rre(OP_LGR, p.to.reg as uint32, REGTMP2, asm)
                }
                AMODW | AMODWU | AMODD | AMODDU => {
                    if p.as == AMODWU or p.as == AMODDU {
                        z_ri(OP_LGHI, regtmp(p), 0, asm)
                    }
                    z_rre(OP_LGR, REGTMP2, r as uint32, asm)
                    z_rre(opcode, regtmp(p), p.from.reg as uint32, asm)
                    z_rre(OP_LGR, p.to.reg as uint32, regtmp(p), asm)
                }
                _ => {
                }
            }
        }
        3 => {
            let mutable v = c.vregoff(&p.from)
            when p.as is {
                AMOVBZ => {
                    v = v as uint8 as int64
                }
                AMOVHZ => {
                    v = v as uint16 as int64
                }
                AMOVWZ => {
                    v = v as uint32 as int64
                }
                AMOVB => {
                    v = v as int8 as int64
                }
                AMOVH => {
                    v = v as int16 as int64
                }
                AMOVW => {
                    v = v as int32 as int64
                }
            }
            if v as int16 as int64 == v {
                z_ri(OP_LGHI, p.to.reg as uint32, v as uint32, asm)
            } else if v & 0xffff0000 == v {
                z_ri(OP_LLILH, p.to.reg as uint32, (v >> 16) as uint32, asm)
            } else if v & 0xffff00000000 == v {
                z_ri(OP_LLIHL, p.to.reg as uint32, (v >> 32) as uint32, asm)
            } else if (v as uint64) & 0xffff000000000000 == v as uint64 {
                z_ri(OP_LLIHH, p.to.reg as uint32, (v >> 48) as uint32, asm)
            } else if v as int32 as int64 == v {
                z_ril(A, OP_LGFI, p.to.reg as uint32, v as uint32, asm)
            } else if v as uint32 as int64 == v {
                z_ril(A, OP_LLILF, p.to.reg as uint32, v as uint32, asm)
            } else if (v as uint64) & 0xffffffff00000000 == v as uint64 {
                z_ril(A, OP_LLIHF, p.to.reg as uint32, (v >> 32) as uint32, asm)
            } else {
                z_ril(A, OP_LLILF, p.to.reg as uint32, v as uint32, asm)
                z_ril(A, OP_IIHF, p.to.reg as uint32, (v >> 32) as uint32, asm)
            }
        }
        4 => {
            let mutable r = p.reg
            if r == 0 {
                r = p.to.reg
            }
            z_rre(OP_LGR, REGTMP2, r as uint32, asm)
            z_rre(OP_MLGR, regtmp(p), p.from.reg as uint32, asm)
            when p.as is {
                AMULHDU => {
                    z_rre(OP_LGR, p.to.reg as uint32, regtmp(p), asm)
                }
                AMULHD => {
                    z_rsy(OP_SRAG, REGTMP2, p.from.reg as uint32, 0, 63, asm)
                    z_rre(OP_NGR, REGTMP2, r as uint32, asm)
                    z_rre(OP_SGR, regtmp(p), REGTMP2, asm)
                    z_rsy(OP_SRAG, REGTMP2, r as uint32, 0, 63, asm)
                    z_rre(OP_NGR, REGTMP2, p.from.reg as uint32, asm)
                    z_rrf(OP_SGRK, REGTMP2, 0, p.to.reg as uint32, regtmp(p), asm)
                }
            }
        }
        5 => {
            z_i(OP_SVC, 0, asm)
        }
        6 => {
            let mutable oprr: uint32 = 0
            let mutable oprre: uint32 = 0
            let mutable oprrf: uint32 = 0
            when p.as is {
                AAND => {
                    oprre = OP_NGR
                    oprrf = OP_NGRK
                }
                AANDW => {
                    oprr = OP_NR
                    oprrf = OP_NRK
                }
                AOR => {
                    oprre = OP_OGR
                    oprrf = OP_OGRK
                }
                AORW => {
                    oprr = OP_OR
                    oprrf = OP_ORK
                }
                AXOR => {
                    oprre = OP_XGR
                    oprrf = OP_XGRK
                }
                AXORW => {
                    oprr = OP_XR
                    oprrf = OP_XRK
                }
            }
            if p.reg == 0 {
                if oprr != 0 {
                    z_rr(oprr, p.to.reg as uint32, p.from.reg as uint32, asm)
                } else {
                    z_rre(oprre, p.to.reg as uint32, p.from.reg as uint32, asm)
                }
            } else {
                z_rrf(oprrf, p.reg as uint32, 0, p.to.reg as uint32, p.from.reg as uint32, asm)
            }
        }
        7 => {
            let d2 = c.vregoff(&p.from)
            let b2 = p.from.reg
            let mutable r3 = p.reg
            if r3 == 0 {
                r3 = p.to.reg
            }
            let r1 = p.to.reg
            let mutable opcode: uint32 = 0
            when p.as is {
                ASLD => {
                    opcode = OP_SLLG
                }
                ASRD => {
                    opcode = OP_SRLG
                }
                ASLW => {
                    opcode = OP_SLLK
                }
                ASRW => {
                    opcode = OP_SRLK
                }
                ARLL => {
                    opcode = OP_RLL
                }
                ARLLG => {
                    opcode = OP_RLLG
                }
                ASRAW => {
                    opcode = OP_SRAK
                }
                ASRAD => {
                    opcode = OP_SRAG
                }
                _ => {
                }
            }
            z_rsy(opcode, r1 as uint32, r3 as uint32, b2 as uint32, d2 as uint32, asm)
        }
        8 => {
            if p.to.reg & 1 != 0 {
                c.ctxt.diag("target must be an even-numbered register")
            }
            z_rre(OP_FLOGR, p.to.reg as uint32, p.from.reg as uint32, asm)
        }
        9 => {
            z_rre(OP_POPCNT, p.to.reg as uint32, p.from.reg as uint32, asm)
        }
        10 => {
            let mutable r = p.reg as integer
            when p.as is {
                ASUB => {
                    if r == 0 {
                        z_rre(OP_SGR, p.to.reg as uint32, p.from.reg as uint32, asm)
                    } else {
                        z_rrf(OP_SGRK, p.from.reg as uint32, 0, p.to.reg as uint32, r as uint32, asm)
                    }
                }
                ASUBC => {
                    if r == 0 {
                        z_rre(OP_SLGR, p.to.reg as uint32, p.from.reg as uint32, asm)
                    } else {
                        z_rrf(OP_SLGRK, p.from.reg as uint32, 0, p.to.reg as uint32, r as uint32, asm)
                    }
                }
                ASUBE => {
                    if r == 0 {
                        r = p.to.reg as integer
                    }
                    if r == p.to.reg as integer {
                        z_rre(OP_SLBGR, p.to.reg as uint32, p.from.reg as uint32, asm)
                    } else if p.from.reg == p.to.reg {
                        z_rre(OP_LGR, regtmp(p), p.from.reg as uint32, asm)
                        z_rre(OP_LGR, p.to.reg as uint32, r as uint32, asm)
                        z_rre(OP_SLBGR, p.to.reg as uint32, regtmp(p), asm)
                    } else {
                        z_rre(OP_LGR, p.to.reg as uint32, r as uint32, asm)
                        z_rre(OP_SLBGR, p.to.reg as uint32, p.from.reg as uint32, asm)
                    }
                }
                ASUBW => {
                    if r == 0 {
                        z_rr(OP_SR, p.to.reg as uint32, p.from.reg as uint32, asm)
                    } else {
                        z_rrf(OP_SRK, p.from.reg as uint32, 0, p.to.reg as uint32, r as uint32, asm)
                    }
                }
                _ => {
                }
            }
        }
        11 => {
            let mutable v = 0 as int32
            if p.to.target() != nil {
                v = ((p.to.target().pc - p.pc) >> 1) as int32
            }
            if p.as == ABR and p.to.sym == nil and v as int16 as int32 == v {
                z_ri(OP_BRC, 0xF, v as uint32, asm)
            } else {
                if p.as == ABL {
                    z_ril(B, OP_BRASL, REG_LR as uint32, v as uint32, asm)
                } else {
                    z_ril(C, OP_BRCL, 0xF, v as uint32, asm)
                }
                if p.to.sym != nil {
                    c.addcallreloc(p.to.sym, p.to.offset)
                }
            }
        }
        12 => {
            let r1 = p.to.reg
            let mutable d2 = c.vregoff(&p.from)
            let mutable b2 = p.from.reg
            if b2 == 0 {
                b2 = REGSP
            }
            let mutable x2 = p.from.index
            if -DISP20 / 2 > d2 or d2 >= DISP20 / 2 {
                z_ril(A, OP_LGFI, regtmp(p), d2 as uint32, asm)
                if x2 != 0 {
                    z_rx(OP_LA, regtmp(p), regtmp(p), x2 as uint32, 0, asm)
                }
                x2 = regtmp(p) as int16
                d2 = 0
            }
            let mutable opx: uint32 = 0
            let mutable opxy: uint32 = 0
            when p.as is {
                AADD => {
                    opxy = OP_AG
                }
                AADDC => {
                    opxy = OP_ALG
                }
                AADDE => {
                    opxy = OP_ALCG
                }
                AADDW => {
                    opx = OP_A
                    opxy = OP_AY
                }
                AMULLW => {
                    opx = OP_MS
                    opxy = OP_MSY
                }
                AMULLD => {
                    opxy = OP_MSG
                }
                ASUB => {
                    opxy = OP_SG
                }
                ASUBC => {
                    opxy = OP_SLG
                }
                ASUBE => {
                    opxy = OP_SLBG
                }
                ASUBW => {
                    opx = OP_S
                    opxy = OP_SY
                }
                AAND => {
                    opxy = OP_NG
                }
                AANDW => {
                    opx = OP_N
                    opxy = OP_NY
                }
                AOR => {
                    opxy = OP_OG
                }
                AORW => {
                    opx = OP_O
                    opxy = OP_OY
                }
                AXOR => {
                    opxy = OP_XG
                }
                AXORW => {
                    opx = OP_X
                    opxy = OP_XY
                }
            }
            if opx != 0 and 0 <= d2 and d2 < DISP12 {
                z_rx(opx, r1 as uint32, x2 as uint32, b2 as uint32, d2 as uint32, asm)
            } else {
                z_rxy(opxy, r1 as uint32, x2 as uint32, b2 as uint32, d2 as uint32, asm)
            }
        }
        13 => {
            let r1 = p.to.reg
            let r2 = p.rest_args[2].addr.reg
            let mutable i3 = p.from.offset as uint8
            let mutable i4 = p.rest_args[0].addr.offset as uint8
            let i5 = p.rest_args[1].addr.offset as uint8
            when p.as is {
                ARNSBGT | ARXSBGT | AROSBGT => {
                    i3 |= 0x80
                }
                ARISBGZ | ARISBGNZ | ARISBHGZ | ARISBLGZ => {
                    i4 |= 0x80
                }
            }
            let mutable opcode: uint32 = 0
            when p.as is {
                ARNSBG | ARNSBGT => {
                    opcode = OP_RNSBG
                }
                ARXSBG | ARXSBGT => {
                    opcode = OP_RXSBG
                }
                AROSBG | AROSBGT => {
                    opcode = OP_ROSBG
                }
                ARISBG | ARISBGZ => {
                    opcode = OP_RISBG
                }
                ARISBGN | ARISBGNZ => {
                    opcode = OP_RISBGN
                }
                ARISBHG | ARISBHGZ => {
                    opcode = OP_RISBHG
                }
                ARISBLG | ARISBLGZ => {
                    opcode = OP_RISBLG
                }
            }
            z_rie(F, opcode, r1 as uint32, r2 as uint32, 0, i3 as uint32, i4 as uint32, 0, i5 as uint32, asm)
        }
        15 => {
            let r = p.to.reg
            if p.as == ABCL or p.as == ABL {
                z_rr(OP_BASR, REG_LR as uint32, r as uint32, asm)
            } else {
                z_rr(OP_BCR, ALWAYS as uint32, r as uint32, asm)
            }
        }
        16 => {
            let mutable v = 0 as int32
            if p.to.target() != nil {
                v = ((p.to.target().pc - p.pc) >> 1) as int32
            }
            let mask = c.branch_mask(p) as uint32
            if p.to.sym == nil and v as int16 as int32 == v {
                z_ri(OP_BRC, mask, v as uint32, asm)
            } else {
                z_ril(C, OP_BRCL, mask, v as uint32, asm)
            }
            if p.to.sym != nil {
                c.addrilreloc(p.to.sym, p.to.offset)
            }
        }
        17 => {
            let m3 = c.branch_mask(p) as uint32
            z_rrf(OP_LOCGR, m3, 0, p.to.reg as uint32, p.from.reg as uint32, asm)
        }
        18 => {
            if p.as == ABL {
                z_rr(OP_BASR, REG_LR as uint32, p.to.reg as uint32, asm)
            } else {
                z_rr(OP_BCR, ALWAYS as uint32, p.to.reg as uint32, asm)
            }
        }
        19 => {
            let mutable d = c.vregoff(&p.from)
            z_ril(B, OP_LARL, p.to.reg as uint32, 0, asm)
            if d & 1 != 0 {
                z_rx(OP_LA, p.to.reg as uint32, p.to.reg as uint32, 0, 1, asm)
                d -= 1
            }
            c.addrilreloc(p.from.sym, d)
        }
        21 => {
            let v = c.vregoff(&p.from)
            let mutable r = p.reg
            if r == 0 {
                r = p.to.reg
            }
            when p.as is {
                ASUB => {
                    z_ril(A, OP_LGFI, regtmp(p), v as uint32, asm)
                    z_rrf(OP_SLGRK, regtmp(p), 0, p.to.reg as uint32, r as uint32, asm)
                }
                ASUBC => {
                    if r != p.to.reg {
                        z_rre(OP_LGR, p.to.reg as uint32, r as uint32, asm)
                    }
                    z_ril(A, OP_SLGFI, p.to.reg as uint32, v as uint32, asm)
                }
                ASUBW => {
                    if r != p.to.reg {
                        z_rr(OP_LR, p.to.reg as uint32, r as uint32, asm)
                    }
                    z_ril(A, OP_SLFI, p.to.reg as uint32, v as uint32, asm)
                }
            }
        }
        22 => {
            let v = c.vregoff(&p.from)
            let mutable r = p.reg
            if r == 0 {
                r = p.to.reg
            }
            let mutable opri: uint32 = 0
            let mutable opril: uint32 = 0
            let mutable oprie: uint32 = 0
            when p.as is {
                AADD => {
                    opri = OP_AGHI
                    opril = OP_AGFI
                    oprie = OP_AGHIK
                }
                AADDC => {
                    opril = OP_ALGFI
                    oprie = OP_ALGHSIK
                }
                AADDW => {
                    opri = OP_AHI
                    opril = OP_AFI
                    oprie = OP_AHIK
                }
                AMULLW => {
                    opri = OP_MHI
                    opril = OP_MSFI
                }
                AMULLD => {
                    opri = OP_MGHI
                    opril = OP_MSGFI
                }
            }
            if r != p.to.reg and (oprie == 0 or v as int16 as int64 != v) {
                when p.as is {
                    AADD | AADDC | AMULLD => {
                        z_rre(OP_LGR, p.to.reg as uint32, r as uint32, asm)
                    }
                    AADDW | AMULLW => {
                        z_rr(OP_LR, p.to.reg as uint32, r as uint32, asm)
                    }
                }
                r = p.to.reg
            }
            if opri != 0 and r == p.to.reg and v as int16 as int64 == v {
                z_ri(opri, p.to.reg as uint32, v as uint32, asm)
            } else if oprie != 0 and v as int16 as int64 == v {
                z_rie(D, oprie, p.to.reg as uint32, r as uint32, v as uint32, 0, 0, 0, 0, asm)
            } else {
                z_ril(A, opril, p.to.reg as uint32, v as uint32, asm)
            }
        }
        23 => {
            let v = c.vregoff(&p.from)
            when p.as is {
                AAND => {
                    if v >= 0 {
                        z_ril(A, OP_LGFI, regtmp(p), v as uint32, asm)
                        z_rre(OP_NGR, p.to.reg as uint32, regtmp(p), asm)
                    } else if v as int16 as int64 == v {
                        z_ri(OP_NILL, p.to.reg as uint32, v as uint32, asm)
                    } else {
                        z_ril(A, OP_NILF, p.to.reg as uint32, v as uint32, asm)
                    }
                }
                AOR => {
                    if v as uint32 as int64 != v {
                        z_ril(A, OP_LGFI, regtmp(p), v as uint32, asm)
                        z_rre(OP_OGR, p.to.reg as uint32, regtmp(p), asm)
                    } else if v as uint16 as int64 == v {
                        z_ri(OP_OILL, p.to.reg as uint32, v as uint32, asm)
                    } else {
                        z_ril(A, OP_OILF, p.to.reg as uint32, v as uint32, asm)
                    }
                }
                AXOR => {
                    if v as uint32 as int64 != v {
                        z_ril(A, OP_LGFI, regtmp(p), v as uint32, asm)
                        z_rre(OP_XGR, p.to.reg as uint32, regtmp(p), asm)
                    } else {
                        z_ril(A, OP_XILF, p.to.reg as uint32, v as uint32, asm)
                    }
                }
                _ => {
                    c.ctxt.diag("%v is not supported", p)
                }
            }
        }
        24 => {
            let v = c.vregoff(&p.from)
            when p.as is {
                AANDW => {
                    if (v & 0xffff0000) as uint32 == 0xffff0000 {
                        z_ri(OP_NILL, p.to.reg as uint32, v as uint32, asm)
                    } else if (v & 0x0000ffff) as uint32 == 0x0000ffff {
                        z_ri(OP_NILH, p.to.reg as uint32, (v as uint32) >> 16, asm)
                    } else {
                        z_ril(A, OP_NILF, p.to.reg as uint32, v as uint32, asm)
                    }
                }
                AORW => {
                    if (v & 0xffff0000) as uint32 == 0 {
                        z_ri(OP_OILL, p.to.reg as uint32, v as uint32, asm)
                    } else if (v & 0x0000ffff) as uint32 == 0 {
                        z_ri(OP_OILH, p.to.reg as uint32, (v as uint32) >> 16, asm)
                    } else {
                        z_ril(A, OP_OILF, p.to.reg as uint32, v as uint32, asm)
                    }
                }
                AXORW => {
                    z_ril(A, OP_XILF, p.to.reg as uint32, v as uint32, asm)
                }
            }
        }
        25 => {
            let m3 = c.branch_mask(p) as uint32
            let mutable opcode: uint32 = 0
            when p.as is {
                ALOCR => {
                    opcode = OP_LOCR
                }
                ALOCGR => {
                    opcode = OP_LOCGR
                }
            }
            z_rrf(opcode, m3, 0, p.to.reg as uint32, p.reg as uint32, asm)
        }
        26 => {
            let v = c.regoff(&p.from)
            let mutable r = p.from.reg
            if r == 0 {
                r = REGSP
            }
            let i = p.from.index
            if v >= 0 and v < DISP12 {
                z_rx(OP_LA, p.to.reg as uint32, r as uint32, i as uint32, v as uint32, asm)
            } else if v >= -DISP20 / 2 and v < DISP20 / 2 {
                z_rxy(OP_LAY, p.to.reg as uint32, r as uint32, i as uint32, v as uint32, asm)
            } else {
                z_ril(A, OP_LGFI, regtmp(p), v as uint32, asm)
                z_rx(OP_LA, p.to.reg as uint32, r as uint32, regtmp(p), i as uint32, asm)
            }
        }
        31 => {
            let wd = c.vregoff(&p.from) as uint64
            *asm = (*asm).appending_all([
                (wd >> 56) as uint8, (wd >> 48) as uint8, (wd >> 40) as uint8, (wd >> 32) as uint8,
                (wd >> 24) as uint8, (wd >> 16) as uint8, (wd >> 8) as uint8, wd as uint8
            ])
        }
        32 => {
            let mutable opcode: uint32 = 0
            when p.as is {
                AFADD => {
                    opcode = OP_ADBR
                }
                AFADDS => {
                    opcode = OP_AEBR
                }
                AFDIV => {
                    opcode = OP_DDBR
                }
                AFDIVS => {
                    opcode = OP_DEBR
                }
                AFMUL => {
                    opcode = OP_MDBR
                }
                AFMULS => {
                    opcode = OP_MEEBR
                }
                AFSUB => {
                    opcode = OP_SDBR
                }
                AFSUBS => {
                    opcode = OP_SEBR
                }
                _ => {
                    c.ctxt.diag("invalid opcode")
                }
            }
            z_rre(opcode, p.to.reg as uint32, p.from.reg as uint32, asm)
        }
        33 => {
            let mutable r = p.from.reg
            if oclass(&p.from) == C_NONE {
                r = p.to.reg
            }
            let mutable opcode: uint32 = 0
            when p.as is {
                AFABS => {
                    opcode = OP_LPDBR
                }
                AFNABS => {
                    opcode = OP_LNDBR
                }
                ALPDFR => {
                    opcode = OP_LPDFR
                }
                ALNDFR => {
                    opcode = OP_LNDFR
                }
                AFNEG => {
                    opcode = OP_LCDFR
                }
                AFNEGS => {
                    opcode = OP_LCEBR
                }
                ALCDBR => {
                    opcode = OP_LCDBR
                }
                ALEDBR => {
                    opcode = OP_LEDBR
                }
                ALDEBR => {
                    opcode = OP_LDEBR
                }
                AFSQRT => {
                    opcode = OP_SQDBR
                }
                AFSQRTS => {
                    opcode = OP_SQEBR
                }
                _ => {
                }
            }
            z_rre(opcode, p.to.reg as uint32, r as uint32, asm)
        }
        34 => {
            let mutable opcode: uint32 = 0
            when p.as is {
                AFMADD => {
                    opcode = OP_MADBR
                }
                AFMADDS => {
                    opcode = OP_MAEBR
                }
                AFMSUB => {
                    opcode = OP_MSDBR
                }
                AFMSUBS => {
                    opcode = OP_MSEBR
                }
                _ => {
                    c.ctxt.diag("invalid opcode")
                }
            }
            z_rrd(opcode, p.to.reg as uint32, p.from.reg as uint32, p.reg as uint32, asm)
        }
        35 => {
            let mutable d2 = c.regoff(&p.to)
            let mutable b2 = p.to.reg
            if b2 == 0 {
                b2 = REGSP
            }
            let mutable x2 = p.to.index
            if d2 < -DISP20 / 2 or d2 >= DISP20 / 2 {
                z_ril(A, OP_LGFI, regtmp(p), d2 as uint32, asm)
                if x2 != 0 {
                    z_rx(OP_LA, regtmp(p), regtmp(p), x2 as uint32, 0, asm)
                }
                x2 = regtmp(p) as int16
                d2 = 0
            }
            {
                let (op, ok) = c.zopstore12(p.as)
                if ok and is_u12(d2) {
                    z_rx(op, p.from.reg as uint32, x2 as uint32, b2 as uint32, d2 as uint32, asm)
                } else {
                    z_rxy(c.zopstore(p.as), p.from.reg as uint32, x2 as uint32, b2 as uint32, d2 as uint32, asm)
                }
            }
        }
        36 => {
            let mutable d2 = c.regoff(&p.from)
            let mutable b2 = p.from.reg
            if b2 == 0 {
                b2 = REGSP
            }
            let mutable x2 = p.from.index
            if d2 < -DISP20 / 2 or d2 >= DISP20 / 2 {
                z_ril(A, OP_LGFI, regtmp(p), d2 as uint32, asm)
                if x2 != 0 {
                    z_rx(OP_LA, regtmp(p), regtmp(p), x2 as uint32, 0, asm)
                }
                x2 = regtmp(p) as int16
                d2 = 0
            }
            {
                let (op, ok) = c.zopload12(p.as)
                if ok and is_u12(d2) {
                    z_rx(op, p.to.reg as uint32, x2 as uint32, b2 as uint32, d2 as uint32, asm)
                } else {
                    z_rxy(c.zopload(p.as), p.to.reg as uint32, x2 as uint32, b2 as uint32, d2 as uint32, asm)
                }
            }
        }
        40 => {
            let wd = c.regoff(&p.from) as uint32
            if p.as == AWORD {
                *asm = (*asm).appending_all([(wd >> 24) as uint8, (wd >> 16) as uint8, (wd >> 8) as uint8, wd as uint8])
            } else {
                *asm = (*asm).appending(wd as uint8)
            }
        }
        41 => {
            let r1 = p.from.reg
            let ri2 = (p.to.target().pc - p.pc) >> 1
            if ri2 as int16 as int64 != ri2 {
                c.ctxt.diag("branch target too far away")
            }
            let mutable opcode: uint32 = 0
            when p.as is {
                ABRCT => {
                    opcode = OP_BRCT
                }
                ABRCTG => {
                    opcode = OP_BRCTG
                }
            }
            z_ri(opcode, r1 as uint32, ri2 as uint32, asm)
        }
        47 => {
            let mutable r = p.from.reg
            if r == 0 {
                r = p.to.reg
            }
            when p.as is {
                ANEG => {
                    z_rre(OP_LCGR, p.to.reg as uint32, r as uint32, asm)
                }
                ANEGW => {
                    z_rre(OP_LCGFR, p.to.reg as uint32, r as uint32, asm)
                }
            }
        }
        48 => {
            let m3 = c.vregoff(&p.from)
            if 0 > m3 or m3 > 7 {
                c.ctxt.diag("mask (%v) must be in the range [0, 7]", m3)
            }
            let mutable opcode: uint32 = 0
            when p.as is {
                AFIEBR => {
                    opcode = OP_FIEBR
                }
                AFIDBR => {
                    opcode = OP_FIDBR
                }
            }
            z_rrf(opcode, m3 as uint32, 0, p.to.reg as uint32, p.reg as uint32, asm)
        }
        49 => {
            z_rrf(OP_CPSDR, p.from.reg as uint32, 0, p.to.reg as uint32, p.reg as uint32, asm)
        }
        50 => {
            let mutable opcode: uint32 = 0
            when p.as is {
                ALTEBR => {
                    opcode = OP_LTEBR
                }
                ALTDBR => {
                    opcode = OP_LTDBR
                }
            }
            z_rre(opcode, p.to.reg as uint32, p.from.reg as uint32, asm)
        }
        51 => {
            let mutable opcode: uint32 = 0
            when p.as is {
                ATCEB => {
                    opcode = OP_TCEB
                }
                ATCDB => {
                    opcode = OP_TCDB
                }
            }
            let d2 = c.regoff(&p.to)
            z_rxe(opcode, p.from.reg as uint32, 0, 0, d2 as uint32, 0, asm)
        }
        62 => {
            z_rre(OP_MLGR, p.to.reg as uint32, p.from.reg as uint32, asm)
        }
        66 => {
            z_rr(OP_BCR, NEVER as uint32, 0, asm)
        }
        67 => {
            let mutable opcode: uint32 = 0
            when p.as is {
                AFMOVS => {
                    opcode = OP_LZER
                }
                AFMOVD => {
                    opcode = OP_LZDR
                }
            }
            z_rre(opcode, p.to.reg as uint32, 0, asm)
        }
        68 => {
            z_rre(OP_EAR, p.to.reg as uint32, (p.from.reg - REG_AR0) as uint32, asm)
        }
        69 => {
            z_rre(OP_SAR, (p.to.reg - REG_AR0) as uint32, p.from.reg as uint32, asm)
        }
        70 => {
            if p.as == ACMPW or p.as == ACMPWU {
                z_rr(c.zoprr(p.as), p.from.reg as uint32, p.to.reg as uint32, asm)
            } else {
                z_rre(c.zoprre(p.as), p.from.reg as uint32, p.to.reg as uint32, asm)
            }
        }
        71 => {
            let v = c.vregoff(&p.to)
            when p.as is {
                ACMP | ACMPW => {
                    if v as int32 as int64 != v {
                        c.ctxt.diag("%v overflows an int32", v)
                    }
                }
                ACMPU | ACMPWU => {
                    if v as uint32 as int64 != v {
                        c.ctxt.diag("%v overflows a uint32", v)
                    }
                }
            }
            if p.as == ACMP and v as int16 as int64 == v {
                z_ri(OP_CGHI, p.from.reg as uint32, v as uint32, asm)
            } else if p.as == ACMPW and v as int16 as int64 == v {
                z_ri(OP_CHI, p.from.reg as uint32, v as uint32, asm)
            } else {
                z_ril(A, c.zopril(p.as), p.from.reg as uint32, v as uint32, asm)
            }
        }
        72 => {
            let v = c.regoff(&p.from)
            let mutable d = c.regoff(&p.to)
            let mutable r = p.to.reg
            if p.to.index != 0 {
                c.ctxt.diag("cannot use index register")
            }
            if r == 0 {
                r = REGSP
            }
            let mutable opcode: uint32 = 0
            when p.as is {
                AMOVD => {
                    opcode = OP_MVGHI
                }
                AMOVW | AMOVWZ => {
                    opcode = OP_MVHI
                }
                AMOVH | AMOVHZ => {
                    opcode = OP_MVHHI
                }
                AMOVB | AMOVBZ => {
                    opcode = OP_MVI
                }
            }
            if d < 0 or d >= DISP12 {
                if r == regtmp(p) as int16 {
                    c.ctxt.diag("displacement must be in range [0, 4096) to use %v", r)
                }
                if d >= -DISP20 / 2 and d < DISP20 / 2 {
                    if opcode == OP_MVI {
                        opcode = OP_MVIY
                    } else {
                        z_rxy(OP_LAY, regtmp(p), 0, r as uint32, d as uint32, asm)
                        r = regtmp(p) as int16
                        d = 0
                    }
                } else {
                    z_ril(A, OP_LGFI, regtmp(p), d as uint32, asm)
                    z_rx(OP_LA, regtmp(p), regtmp(p), r as uint32, 0, asm)
                    r = regtmp(p) as int16
                    d = 0
                }
            }
            when opcode is {
                OP_MVI => {
                    z_si(opcode, v as uint32, r as uint32, d as uint32, asm)
                }
                OP_MVIY => {
                    z_siy(opcode, v as uint32, r as uint32, d as uint32, asm)
                }
                _ => {
                    z_sil(opcode, r as uint32, d as uint32, v as uint32, asm)
                }
            }
        }
        73 => {
            z_e(OP_BRRK, asm)
        }
        74 => {
            let mutable i2 = c.regoff(&p.to)
            when p.as is {
                AMOVD => {
                    z_ril(B, OP_STGRL, p.from.reg as uint32, 0, asm)
                }
                AMOVW | AMOVWZ => {
                    z_ril(B, OP_STRL, p.from.reg as uint32, 0, asm)
                }
                AMOVH | AMOVHZ => {
                    z_ril(B, OP_STHRL, p.from.reg as uint32, 0, asm)
                }
                AMOVB | AMOVBZ => {
                    z_ril(B, OP_LARL, regtmp(p), 0, asm)
                    let mutable adj = 0 as uint32
                    if i2 & 1 != 0 {
                        i2 -= 1
                        adj = 1
                    }
                    z_rx(OP_STC, p.from.reg as uint32, 0, regtmp(p), adj, asm)
                }
                AFMOVD => {
                    z_ril(B, OP_LARL, regtmp(p), 0, asm)
                    z_rx(OP_STD, p.from.reg as uint32, 0, regtmp(p), 0, asm)
                }
                AFMOVS => {
                    z_ril(B, OP_LARL, regtmp(p), 0, asm)
                    z_rx(OP_STE, p.from.reg as uint32, 0, regtmp(p), 0, asm)
                }
            }
            c.addrilreloc(p.to.sym, i2 as int64)
        }
        75 => {
            let mutable i2 = c.regoff(&p.from)
            when p.as is {
                AMOVD => {
                    if i2 & 1 != 0 {
                        z_ril(B, OP_LARL, regtmp(p), 0, asm)
                        z_rxy(OP_LG, p.to.reg as uint32, regtmp(p), 0, 1, asm)
                        i2 -= 1
                    } else {
                        z_ril(B, OP_LGRL, p.to.reg as uint32, 0, asm)
                    }
                }
                AMOVW => {
                    z_ril(B, OP_LGFRL, p.to.reg as uint32, 0, asm)
                }
                AMOVWZ => {
                    z_ril(B, OP_LLGFRL, p.to.reg as uint32, 0, asm)
                }
                AMOVH => {
                    z_ril(B, OP_LGHRL, p.to.reg as uint32, 0, asm)
                }
                AMOVHZ => {
                    z_ril(B, OP_LLGHRL, p.to.reg as uint32, 0, asm)
                }
                AMOVB | AMOVBZ => {
                    z_ril(B, OP_LARL, regtmp(p), 0, asm)
                    let mutable adj = 0 as uint32
                    if i2 & 1 != 0 {
                        i2 -= 1
                        adj = 1
                    }
                    when p.as is {
                        AMOVB => {
                            z_rxy(OP_LGB, p.to.reg as uint32, 0, regtmp(p), adj, asm)
                        }
                        AMOVBZ => {
                            z_rxy(OP_LLGC, p.to.reg as uint32, 0, regtmp(p), adj, asm)
                        }
                    }
                }
                AFMOVD => {
                    z_ril(A, OP_LARL, regtmp(p), 0, asm)
                    z_rx(OP_LD, p.to.reg as uint32, 0, regtmp(p), 0, asm)
                }
                AFMOVS => {
                    z_ril(A, OP_LARL, regtmp(p), 0, asm)
                    z_rx(OP_LE, p.to.reg as uint32, 0, regtmp(p), 0, asm)
                }
            }
            c.addrilreloc(p.from.sym, i2 as int64)
        }
        76 => {
            z_rr(OP_SPM, p.from.reg as uint32, 0, asm)
        }
        77 => {
            if p.from.offset > 255 or p.from.offset < 1 {
                c.ctxt.diag("illegal system call; system call number out of range: %v", p)
                z_e(OP_TRAP2, asm)
            } else {
                z_i(OP_SVC, p.from.offset as uint32, asm)
            }
        }
        78 => {
            *asm = (*asm).appending_all([0, 0, 0, 0])
        }
        79 => {
            let mutable v = c.regoff(&p.to)
            if v < 0 {
                v = 0
            }
            if p.as == ACS {
                z_rs(OP_CS, p.from.reg as uint32, p.reg as uint32, p.to.reg as uint32, v as uint32, asm)
            } else if p.as == ACSG {
                z_rsy(OP_CSG, p.from.reg as uint32, p.reg as uint32, p.to.reg as uint32, v as uint32, asm)
            }
        }
        80 => {
            z_rr(OP_BCR, 14, 0, asm)
        }
        81 => {
            when p.as is {
                ALDGR => {
                    z_rre(OP_LDGR, p.to.reg as uint32, p.from.reg as uint32, asm)
                }
                ALGDR => {
                    z_rre(OP_LGDR, p.to.reg as uint32, p.from.reg as uint32, asm)
                }
            }
        }
        82 => {
            let mutable opcode: uint32 = 0
            when p.as is {
                ACEFBRA => {
                    opcode = OP_CEFBRA
                }
                ACDFBRA => {
                    opcode = OP_CDFBRA
                }
                ACEGBRA => {
                    opcode = OP_CEGBRA
                }
                ACDGBRA => {
                    opcode = OP_CDGBRA
                }
                ACELFBR => {
                    opcode = OP_CELFBR
                }
                ACDLFBR => {
                    opcode = OP_CDLFBR
                }
                ACELGBR => {
                    opcode = OP_CELGBR
                }
                ACDLGBR => {
                    opcode = OP_CDLGBR
                }
                _ => {
                    log::fatalf("unexpected opcode %v", p.as)
                }
            }
            z_rrf(opcode, 0, 0, p.to.reg as uint32, p.from.reg as uint32, asm)
        }
        83 => {
            let mutable opcode: uint32 = 0
            when p.as is {
                ACFEBRA => {
                    opcode = OP_CFEBRA
                }
                ACFDBRA => {
                    opcode = OP_CFDBRA
                }
                ACGEBRA => {
                    opcode = OP_CGEBRA
                }
                ACGDBRA => {
                    opcode = OP_CGDBRA
                }
                ACLFEBR => {
                    opcode = OP_CLFEBR
                }
                ACLFDBR => {
                    opcode = OP_CLFDBR
                }
                ACLGEBR => {
                    opcode = OP_CLGEBR
                }
                ACLGDBR => {
                    opcode = OP_CLGDBR
                }
                _ => {
                    log::fatalf("unexpected opcode %v", p.as)
                }
            }
            z_rrf(opcode, 5, 0, p.to.reg as uint32, p.from.reg as uint32, asm)
        }
        84 => {
            let l = c.regoff(&p.from)
            if l < 1 or l > 256 {
                c.ctxt.diag("number of bytes (%v) not in range [1,256]", l)
            }
            if p.get_from3().index != 0 or p.to.index != 0 {
                c.ctxt.diag("cannot use index reg")
            }
            let mutable b1 = p.to.reg
            let mutable b2 = p.get_from3().reg
            if b1 == 0 {
                b1 = REGSP
            }
            if b2 == 0 {
                b2 = REGSP
            }
            let mutable d1 = c.regoff(&p.to)
            let mutable d2 = c.regoff(p.get_from3())
            if d1 < 0 or d1 >= DISP12 {
                if b2 == regtmp(p) as int16 {
                    c.ctxt.diag("regtmp(p) conflict")
                }
                if b1 != regtmp(p) as int16 {
                    z_rre(OP_LGR, regtmp(p), b1 as uint32, asm)
                }
                z_ril(A, OP_AGFI, regtmp(p), d1 as uint32, asm)
                if d1 == d2 and b1 == b2 {
                    d2 = 0
                    b2 = regtmp(p) as int16
                }
                d1 = 0
                b1 = regtmp(p) as int16
            }
            if d2 < 0 or d2 >= DISP12 {
                if b1 == REGTMP2 {
                    c.ctxt.diag("REGTMP2 conflict")
                }
                if b2 != REGTMP2 {
                    z_rre(OP_LGR, REGTMP2, b2 as uint32, asm)
                }
                z_ril(A, OP_AGFI, REGTMP2, d2 as uint32, asm)
                d2 = 0
                b2 = REGTMP2
            }
            let mutable opcode: uint32 = 0
            when p.as is {
                AMVC => {
                    opcode = OP_MVC
                }
                AMVCIN => {
                    opcode = OP_MVCIN
                }
                ACLC => {
                    opcode = OP_CLC
                    (b1, b2) = (b2, b1)
                    (d1, d2) = (d2, d1)
                }
                AXC => {
                    opcode = OP_XC
                }
                AOC => {
                    opcode = OP_OC
                }
                ANC => {
                    opcode = OP_NC
                }
                _ => {
                    c.ctxt.diag("unexpected opcode %v", p.as)
                }
            }
            z_ss(A, opcode, (l - 1) as uint32, 0, b1 as uint32, d1 as uint32, b2 as uint32, d2 as uint32, asm)
        }
        85 => {
            let mutable v = c.regoff(&p.from)
            if p.from.sym == nil {
                if v & 1 != 0 {
                    c.ctxt.diag("cannot use LARL with odd offset: %v", v)
                }
            } else {
                c.addrilreloc(p.from.sym, v as int64)
                v = 0
            }
            z_ril(B, OP_LARL, p.to.reg as uint32, (v >> 1) as uint32, asm)
        }
        86 => {
            let d = c.vregoff(&p.from)
            let x = p.from.index
            let mutable b = p.from.reg
            if b == 0 {
                b = REGSP
            }
            when p.as is {
                ALA => {
                    z_rx(OP_LA, p.to.reg as uint32, x as uint32, b as uint32, d as uint32, asm)
                }
                ALAY => {
                    z_rxy(OP_LAY, p.to.reg as uint32, x as uint32, b as uint32, d as uint32, asm)
                }
            }
        }
        87 => {
            let mutable v = c.vregoff(&p.from)
            if p.from.sym == nil {
                if v & 1 != 0 {
                    c.ctxt.diag("cannot use EXRL with odd offset: %v", v)
                }
            } else {
                c.addrilreloc(p.from.sym, v)
                v = 0
            }
            z_ril(B, OP_EXRL, p.to.reg as uint32, (v >> 1) as uint32, asm)
        }
        88 => {
            let mutable opcode: uint32 = 0
            when p.as is {
                ASTCK => {
                    opcode = OP_STCK
                }
                ASTCKC => {
                    opcode = OP_STCKC
                }
                ASTCKE => {
                    opcode = OP_STCKE
                }
                ASTCKF => {
                    opcode = OP_STCKF
                }
            }
            let v = c.vregoff(&p.to)
            let mutable r = p.to.reg
            if r == 0 {
                r = REGSP
            }
            z_s(opcode, r as uint32, v as uint32, asm)
        }
        89 => {
            let mutable v: int32 = 0
            if p.to.target() != nil {
                v = ((p.to.target().pc - p.pc) >> 1) as int32
            }
            let mutable r1 = p.from.reg
            let mutable r2 = p.reg
            if p.from.type == obj::TYPE_CONST {
                (r1, r2) = (p.reg, p.rest_args[0].addr.reg)
            }
            let mutable m3 = c.branch_mask(p) as uint32
            let mutable opcode: uint32 = 0
            when p.as is {
                ACRJ => {
                    opcode = OP_CRJ
                }
                ACGRJ | ACMPBEQ | ACMPBGE | ACMPBGT | ACMPBLE | ACMPBLT | ACMPBNE => {
                    opcode = OP_CGRJ
                }
                ACLRJ => {
                    opcode = OP_CLRJ
                }
                ACLGRJ | ACMPUBEQ | ACMPUBGE | ACMPUBGT | ACMPUBLE | ACMPUBLT | ACMPUBNE => {
                    opcode = OP_CLGRJ
                }
            }
            if v as int16 as int32 != v {
                m3 ^= 0xe
                z_rie(B, opcode, r1 as uint32, r2 as uint32, ((SIZE_RIE + SIZE_RIL) as uint32) / 2, 0, 0, m3, 0, asm)
                z_ril(C, OP_BRCL, ALWAYS as uint32, (v - SIZE_RIE / 2) as uint32, asm)
            } else {
                z_rie(B, opcode, r1 as uint32, r2 as uint32, v as uint32, 0, 0, m3, 0, asm)
            }
        }
        90 => {
            let mutable v: int32 = 0
            if p.to.target() != nil {
                v = ((p.to.target().pc - p.pc) >> 1) as int32
            }
            let mutable r1 = p.from.reg
            let i2 = p.rest_args[0].addr.offset
            if p.from.type == obj::TYPE_CONST {
                r1 = p.reg
            }
            let mutable m3 = c.branch_mask(p) as uint32
            let mutable opcode: uint32 = 0
            when p.as is {
                ACIJ => {
                    opcode = OP_CIJ
                }
                ACGIJ | ACMPBEQ | ACMPBGE | ACMPBGT | ACMPBLE | ACMPBLT | ACMPBNE => {
                    opcode = OP_CGIJ
                }
                ACLIJ => {
                    opcode = OP_CLIJ
                }
                ACLGIJ | ACMPUBEQ | ACMPUBGE | ACMPUBGT | ACMPUBLE | ACMPUBLT | ACMPUBNE => {
                    opcode = OP_CLGIJ
                }
            }
            if v as int16 as int32 != v {
                m3 ^= 0xe
                z_rie(C, opcode, r1 as uint32, m3, ((SIZE_RIE + SIZE_RIL) as uint32) / 2, 0, 0, 0, i2 as uint32, asm)
                z_ril(C, OP_BRCL, ALWAYS as uint32, (v - SIZE_RIE / 2) as uint32, asm)
            } else {
                z_rie(C, opcode, r1 as uint32, m3, v as uint32, 0, 0, 0, i2 as uint32, asm)
            }
        }
        91 => {
            let mutable opcode: uint32 = 0
            when p.as is {
                ATMHH => {
                    opcode = OP_TMHH
                }
                ATMHL => {
                    opcode = OP_TMHL
                }
                ATMLH => {
                    opcode = OP_TMLH
                }
                ATMLL => {
                    opcode = OP_TMLL
                }
            }
            z_ri(opcode, p.from.reg as uint32, c.vregoff(&p.to) as uint32, asm)
        }
        92 => {
            z_rre(OP_IPM, p.from.reg as uint32, 0, asm)
        }
        93 => {
            let v = c.vregoff(&p.to)
            if v != 0 {
                c.ctxt.diag("invalid offset against GOT slot %v", p)
            }
            z_ril(B, OP_LGRL, p.to.reg as uint32, 0, asm)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_GOTPCREL, off: (c.pc + 2) as int32, siz: 4, sym: p.from.sym, add: 2 + 4 })
        }
        94 => {
            z_ril(B, OP_LARL, regtmp(p), (SIZE_RIL + SIZE_RXY + SIZE_RI) >> 1, asm)
            z_rxy(OP_LG, p.to.reg as uint32, regtmp(p), 0, 0, asm)
            z_ri(OP_BRC, 0xF, (SIZE_RI + 8) >> 1, asm)
            *asm = (*asm).appending_all([0, 0, 0, 0, 0, 0, 0, 0])
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_TLS_LE, off: (c.pc + SIZE_RIL + SIZE_RXY + SIZE_RI) as int32, siz: 8, sym: p.from.sym })
        }
        95 => {
            z_ril(B, OP_LARL, regtmp(p), 0, asm)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_TLS_IE, off: (c.pc + 2) as int32, siz: 4, sym: p.from.sym, add: 2 + 4 })
            z_rxy(OP_LGF, p.to.reg as uint32, regtmp(p), 0, 0, asm)
        }
        96 => {
            let mutable length = c.vregoff(&p.from)
            let mutable offset = c.vregoff(&p.to)
            let mutable reg = p.to.reg
            if reg == 0 {
                reg = REGSP
            }
            if length <= 0 {
                c.ctxt.diag("cannot CLEAR %d bytes, must be greater than 0", length)
            }
            while length > 0 {
                if offset < 0 or offset >= DISP12 {
                    if offset >= -DISP20 / 2 and offset < DISP20 / 2 {
                        z_rxy(OP_LAY, regtmp(p), reg as uint32, 0, offset as uint32, asm)
                    } else {
                        if reg != regtmp(p) as int16 {
                            z_rre(OP_LGR, regtmp(p), reg as uint32, asm)
                        }
                        z_ril(A, OP_AGFI, regtmp(p), offset as uint32, asm)
                    }
                    reg = regtmp(p) as int16
                    offset = 0
                }
                let mutable size = length
                if size > 256 {
                    size = 256
                }
                when size is {
                    1 => {
                        z_si(OP_MVI, 0, reg as uint32, offset as uint32, asm)
                    }
                    2 => {
                        z_sil(OP_MVHHI, reg as uint32, offset as uint32, 0, asm)
                    }
                    4 => {
                        z_sil(OP_MVHI, reg as uint32, offset as uint32, 0, asm)
                    }
                    8 => {
                        z_sil(OP_MVGHI, reg as uint32, offset as uint32, 0, asm)
                    }
                    _ => {
                        z_ss(A, OP_XC, (size - 1) as uint32, 0, reg as uint32, offset as uint32, reg as uint32, offset as uint32, asm)
                    }
                }
                length -= size
                offset += size
            }
        }
        97 => {
            let rstart = p.from.reg
            let rend = p.reg
            let mutable offset = c.regoff(&p.to)
            let mutable reg = p.to.reg
            if reg == 0 {
                reg = REGSP
            }
            if offset < -DISP20 / 2 or offset >= DISP20 / 2 {
                if reg != regtmp(p) as int16 {
                    z_rre(OP_LGR, regtmp(p), reg as uint32, asm)
                }
                z_ril(A, OP_AGFI, regtmp(p), offset as uint32, asm)
                reg = regtmp(p) as int16
                offset = 0
            }
            when p.as is {
                ASTMY => {
                    if offset >= 0 and offset < DISP12 {
                        z_rs(OP_STM, rstart as uint32, rend as uint32, reg as uint32, offset as uint32, asm)
                    } else {
                        z_rsy(OP_STMY, rstart as uint32, rend as uint32, reg as uint32, offset as uint32, asm)
                    }
                }
                ASTMG => {
                    z_rsy(OP_STMG, rstart as uint32, rend as uint32, reg as uint32, offset as uint32, asm)
                }
            }
        }
        98 => {
            let rstart = p.reg
            let rend = p.to.reg
            let mutable offset = c.regoff(&p.from)
            let mutable reg = p.from.reg
            if reg == 0 {
                reg = REGSP
            }
            if offset < -DISP20 / 2 or offset >= DISP20 / 2 {
                if reg != regtmp(p) as int16 {
                    z_rre(OP_LGR, regtmp(p), reg as uint32, asm)
                }
                z_ril(A, OP_AGFI, regtmp(p), offset as uint32, asm)
                reg = regtmp(p) as int16
                offset = 0
            }
            when p.as is {
                ALMY => {
                    if offset >= 0 and offset < DISP12 {
                        z_rs(OP_LM, rstart as uint32, rend as uint32, reg as uint32, offset as uint32, asm)
                    } else {
                        z_rsy(OP_LMY, rstart as uint32, rend as uint32, reg as uint32, offset as uint32, asm)
                    }
                }
                ALMG => {
                    z_rsy(OP_LMG, rstart as uint32, rend as uint32, reg as uint32, offset as uint32, asm)
                }
            }
        }
        99 => {
            if p.to.index != 0 {
                c.ctxt.diag("cannot use indexed address")
            }
            let offset = c.regoff(&p.to)
            if offset < -DISP20 / 2 or offset >= DISP20 / 2 {
                c.ctxt.diag("%v does not fit into 20-bit signed integer", offset)
            }
            let mutable opcode: uint32 = 0
            when p.as is {
                ALAA => {
                    opcode = OP_LAA
                }
                ALAAG => {
                    opcode = OP_LAAG
                }
                ALAAL => {
                    opcode = OP_LAAL
                }
                ALAALG => {
                    opcode = OP_LAALG
                }
                ALAN => {
                    opcode = OP_LAN
                }
                ALANG => {
                    opcode = OP_LANG
                }
                ALAX => {
                    opcode = OP_LAX
                }
                ALAXG => {
                    opcode = OP_LAXG
                }
                ALAO => {
                    opcode = OP_LAO
                }
                ALAOG => {
                    opcode = OP_LAOG
                }
            }
            z_rsy(opcode, p.reg as uint32, p.from.reg as uint32, p.to.reg as uint32, offset as uint32, asm)
        }
        100 => {
            let (op, mutable m3, _) = vop(p.as)
            let mutable v1 = p.from.reg
            if p.reg != 0 {
                m3 = c.vregoff(&p.from) as uint32
                v1 = p.reg
            }
            let mutable b2 = p.to.reg
            if b2 == 0 {
                b2 = REGSP
            }
            let d2 = c.vregoff(&p.to) as uint32
            z_vrx(op, v1 as uint32, p.to.index as uint32, b2 as uint32, d2, m3, asm)
        }
        101 => {
            let (op, mutable m3, _) = vop(p.as)
            let mutable src = &p.from
            if p.get_from3() != nil {
                m3 = c.vregoff(&p.from) as uint32
                src = p.get_from3()
            }
            let mutable b2 = src.reg
            if b2 == 0 {
                b2 = REGSP
            }
            let d2 = c.vregoff(src) as uint32
            z_vrx(op, p.to.reg as uint32, src.index as uint32, b2 as uint32, d2, m3, asm)
        }
        102 => {
            let (op, _, _) = vop(p.as)
            let m3 = c.vregoff(&p.from) as uint32
            let mutable b2 = p.to.reg
            if b2 == 0 {
                b2 = REGSP
            }
            let d2 = c.vregoff(&p.to) as uint32
            z_vrv(op, p.reg as uint32, p.to.index as uint32, b2 as uint32, d2, m3, asm)
        }
        103 => {
            let (op, _, _) = vop(p.as)
            let m3 = c.vregoff(&p.from) as uint32
            let mutable b2 = p.get_from3().reg
            if b2 == 0 {
                b2 = REGSP
            }
            let d2 = c.vregoff(p.get_from3()) as uint32
            z_vrv(op, p.to.reg as uint32, p.get_from3().index as uint32, b2 as uint32, d2, m3, asm)
        }
        104 => {
            let (op, m4, _) = vop(p.as)
            let mutable fr = p.reg
            if fr == 0 {
                fr = p.to.reg
            }
            let bits = c.vregoff(&p.from) as uint32
            z_vrs(op, p.to.reg as uint32, fr as uint32, p.from.reg as uint32, bits, m4, asm)
        }
        105 => {
            let (op, _, _) = vop(p.as)
            let offset = c.vregoff(&p.to) as uint32
            let mutable reg = p.to.reg
            if reg == 0 {
                reg = REGSP
            }
            z_vrs(op, p.from.reg as uint32, p.reg as uint32, reg as uint32, offset, 0, asm)
        }
        106 => {
            let (op, _, _) = vop(p.as)
            let offset = c.vregoff(&p.from) as uint32
            let mutable reg = p.from.reg
            if reg == 0 {
                reg = REGSP
            }
            z_vrs(op, p.reg as uint32, p.to.reg as uint32, reg as uint32, offset, 0, asm)
        }
        107 => {
            let (op, _, _) = vop(p.as)
            let offset = c.vregoff(&p.to) as uint32
            let mutable reg = p.to.reg
            if reg == 0 {
                reg = REGSP
            }
            z_vrs(op, p.reg as uint32, p.from.reg as uint32, reg as uint32, offset, 0, asm)
        }
        108 => {
            let (op, _, _) = vop(p.as)
            let offset = c.vregoff(p.get_from3()) as uint32
            let mutable reg = p.get_from3().reg
            if reg == 0 {
                reg = REGSP
            }
            z_vrs(op, p.to.reg as uint32, p.from.reg as uint32, reg as uint32, offset, 0, asm)
        }
        109 => {
            let (op, mutable m3, _) = vop(p.as)
            let mutable i2 = c.vregoff(&p.from) as uint32
            if p.get_from3() != nil {
                m3 = c.vregoff(&p.from) as uint32
                i2 = c.vregoff(p.get_from3()) as uint32
            }
            when p.as is {
                AVZERO => {
                    i2 = 0
                }
                AVONE => {
                    i2 = 0xffff
                }
            }
            z_vr_ia(op, p.to.reg as uint32, i2, m3, asm)
        }
        110 => {
            let (op, m4, _) = vop(p.as)
            let i2 = c.vregoff(&p.from) as uint32
            let i3 = c.vregoff(p.get_from3()) as uint32
            z_vr_ib(op, p.to.reg as uint32, i2, i3, m4, asm)
        }
        111 => {
            let (op, m4, _) = vop(p.as)
            let i2 = c.vregoff(&p.from) as uint32
            z_vr_ic(op, p.to.reg as uint32, p.reg as uint32, i2, m4, asm)
        }
        112 => {
            let (op, m5, _) = vop(p.as)
            let i4 = c.vregoff(&p.from) as uint32
            z_vr_id(op, p.to.reg as uint32, p.reg as uint32, p.get_from3().reg as uint32, i4, m5, asm)
        }
        113 => {
            let (op, m4, _) = vop(p.as)
            let m5 = single_element_mask(p.as)
            let i3 = c.vregoff(&p.from) as uint32
            z_vr_ie(op, p.to.reg as uint32, p.reg as uint32, i3, m5, m4, asm)
        }
        114 => {
            let (op, m3, m5) = vop(p.as)
            let m4 = single_element_mask(p.as)
            z_vr_ra(op, p.to.reg as uint32, p.from.reg as uint32, m5, m4, m3, asm)
        }
        115 => {
            let (op, m3, m5) = vop(p.as)
            let m4 = single_element_mask(p.as)
            z_vr_ra(op, p.from.reg as uint32, p.to.reg as uint32, m5, m4, m3, asm)
        }
        117 => {
            let (op, m4, m5) = vop(p.as)
            z_vr_rb(op, p.to.reg as uint32, p.from.reg as uint32, p.reg as uint32, m5, m4, asm)
        }
        118 => {
            let (op, m4, m6) = vop(p.as)
            let m5 = single_element_mask(p.as)
            let mutable v3 = p.reg
            if v3 == 0 {
                v3 = p.to.reg
            }
            z_vr_rc(op, p.to.reg as uint32, p.from.reg as uint32, v3 as uint32, m6, m5, m4, asm)
        }
        119 => {
            let (op, m4, m6) = vop(p.as)
            let m5 = single_element_mask(p.as)
            let mutable v2 = p.reg
            if v2 == 0 {
                v2 = p.to.reg
            }
            z_vr_rc(op, p.to.reg as uint32, v2 as uint32, p.from.reg as uint32, m6, m5, m4, asm)
        }
        120 => {
            let (op, m6, m5) = vop(p.as)
            let v1 = p.to.reg as uint32
            let v2 = p.from.reg as uint32
            let v3 = p.reg as uint32
            let v4 = p.get_from3().reg as uint32
            z_vr_rd(op, v1, v2, v3, m6, m5, v4, asm)
        }
        121 => {
            let (op, m6, _) = vop(p.as)
            let m5 = single_element_mask(p.as)
            let v1 = p.to.reg as uint32
            let v2 = p.from.reg as uint32
            let v3 = p.reg as uint32
            let v4 = p.get_from3().reg as uint32
            z_vr_re(op, v1, v2, v3, m6, m5, v4, asm)
        }
        122 => {
            let (op, _, _) = vop(p.as)
            z_vr_rf(op, p.to.reg as uint32, p.from.reg as uint32, p.reg as uint32, asm)
        }
        123 => {
            let (op, _, _) = vop(p.as)
            let m4 = c.regoff(&p.from)
            z_vr_rc(op, p.to.reg as uint32, p.reg as uint32, p.get_from3().reg as uint32, 0, 0, m4 as uint32, asm)
        }
        124 => {
            let mutable opcode: uint32 = 0
            when p.as is {
                AKM | AKMC | AKLMD => {
                    if p.from.reg == REG_R0 {
                        c.ctxt.diag("input must not be R0 in %v", p)
                    }
                    if p.from.reg & 1 != 0 {
                        c.ctxt.diag("input must be even register in %v", p)
                    }
                    if p.to.reg == REG_R0 {
                        c.ctxt.diag("second argument must not be R0 in %v", p)
                    }
                    if p.to.reg & 1 != 0 {
                        c.ctxt.diag("second argument must be even register in %v", p)
                    }
                    if p.as == AKM {
                        opcode = OP_KM
                    } else if p.as == AKMC {
                        opcode = OP_KMC
                    } else {
                        opcode = OP_KLMD
                    }
                }
                AKIMD => {
                    if p.to.reg == REG_R0 {
                        c.ctxt.diag("second argument must not be R0 in %v", p)
                    }
                    if p.to.reg & 1 != 0 {
                        c.ctxt.diag("second argument must be even register in %v", p)
                    }
                    opcode = OP_KIMD
                }
                _ => {
                    c.ctxt.diag("unexpected opcode %v", p.as)
                }
            }
            z_rre(opcode, p.from.reg as uint32, p.to.reg as uint32, asm)
        }
        125 => {
            if p.to.reg == REG_R0 {
                c.ctxt.diag("second argument must not be R0 in %v", p)
            }
            if p.to.reg & 1 != 0 {
                c.ctxt.diag("second argument must be an even register in %v", p)
            }
            z_rre(OP_KDSA, p.from.reg as uint32, p.to.reg as uint32, asm)
        }
        126 => {
            let mutable opcode: uint32 = 0
            when p.as is {
                AKMA | AKMCTR => {
                    if p.from.reg == REG_R0 {
                        c.ctxt.diag("input argument must not be R0 in %v", p)
                    }
                    if p.from.reg & 1 != 0 {
                        c.ctxt.diag("input argument must be even register in %v", p)
                    }
                    if p.to.reg == REG_R0 {
                        c.ctxt.diag("output argument must not be R0 in %v", p)
                    }
                    if p.to.reg & 1 != 0 {
                        c.ctxt.diag("output argument must be an even register in %v", p)
                    }
                    if p.reg == REG_R0 {
                        c.ctxt.diag("third argument must not be R0 in %v", p)
                    }
                    if p.reg & 1 != 0 {
                        c.ctxt.diag("third argument must be even register in %v", p)
                    }
                    if p.as == AKMA {
                        opcode = OP_KMA
                    } else if p.as == AKMCTR {
                        opcode = OP_KMCTR
                    }
                }
                _ => {
                    c.ctxt.diag("unexpected opcode %v", p.as)
                }
            }
            z_rrf(opcode, p.reg as uint32, 0, p.from.reg as uint32, p.to.reg as uint32, asm)
        }
        127 => {
            let d2 = c.regoff(&p.from)
            if p.to.reg & 1 != 0 {
                c.ctxt.diag("output argument must be even register in %v", p)
            }
            if p.reg & 1 != 0 {
                c.ctxt.diag("input argument must be an even register in %v", p)
            }
            if p.from.reg == p.to.reg or p.from.reg == p.reg {
                c.ctxt.diag("padding byte register cannot be same as input or output register %v", p)
            }
            z_rs(OP_MVCLE, p.to.reg as uint32, p.reg as uint32, p.from.reg as uint32, d2 as uint32, asm)
        }
        128 => {
            let (op, m4, _) = vop(p.as)
            let m5 = single_element_mask(p.as)
            let m6 = c.vregoff(&p.from) as uint32
            z_vr_rc(op, p.to.reg as uint32, p.reg as uint32, p.get_from3().reg as uint32, m6, m5, m4, asm)
        }
        129 => {
            let (op, _, _) = vop(p.as)
            let v1 = p.from.reg
            let mutable b2 = p.to.reg
            if b2 == 0 {
                b2 = REGSP
            }
            let d2 = c.vregoff(&p.to) as uint32
            let i3 = c.vregoff(p.get_from3()) as uint32
            z_vsi(op, v1 as uint32, b2 as uint32, d2, i3, asm)
        }
        _ => {
            c.ctxt.diag("unknown index %d", o.i)
        }
    }
}

function (mutable c: &Ctxtz).vregoff(a: &obj::Addr) -> int64 {
    c.instoffset = 0
    if a != nil {
        c.aclass(a)
    }
    return c.instoffset
}

function (mutable c: &Ctxtz).regoff(a: &obj::Addr) -> int32 {
    return c.vregoff(a) as int32
}

// find if the displacement is within 12 bit.
function is_u12(displacement: int32) -> boolean {
    return displacement >= 0 and displacement < DISP12
}

// Ctxtz.zopload12 returns the RX op with 12 bit displacement for the given load.
function (c: &Ctxtz).zopload12(a: obj::As) -> (uint32, boolean) {
    when a is {
        AFMOVD => {
            return (OP_LD, true)
        }
        AFMOVS => {
            return (OP_LE, true)
        }
    }
    return (0, false)
}

// Ctxtz.zopload returns the RXY op for the given load.
function (mutable c: &Ctxtz).zopload(a: obj::As) -> uint32 {
    when a is {
        AMOVD => {
            return OP_LG
        }
        AMOVW => {
            return OP_LGF
        }
        AMOVWZ => {
            return OP_LLGF
        }
        AMOVH => {
            return OP_LGH
        }
        AMOVHZ => {
            return OP_LLGH
        }
        AMOVB => {
            return OP_LGB
        }
        AMOVBZ => {
            return OP_LLGC
        }
        AFMOVD => {
            return OP_LDY
        }
        AFMOVS => {
            return OP_LEY
        }
        AMOVDBR => {
            return OP_LRVG
        }
        AMOVWBR => {
            return OP_LRV
        }
        AMOVHBR => {
            return OP_LRVH
        }
    }
    c.ctxt.diag("unknown zopload opcode %v", a)
    return 0
}

// Ctxtz.zopstore12 returns the RX op with 12 bit displacement for the given store.
function (c: &Ctxtz).zopstore12(a: obj::As) -> (uint32, boolean) {
    when a is {
        AFMOVD => {
            return (OP_STD, true)
        }
        AFMOVS => {
            return (OP_STE, true)
        }
        AMOVW | AMOVWZ => {
            return (OP_ST, true)
        }
        AMOVH | AMOVHZ => {
            return (OP_STH, true)
        }
        AMOVB | AMOVBZ => {
            return (OP_STC, true)
        }
    }
    return (0, false)
}

// Ctxtz.zopstore returns the RXY op for the given store.
function (mutable c: &Ctxtz).zopstore(a: obj::As) -> uint32 {
    when a is {
        AMOVD => {
            return OP_STG
        }
        AMOVW | AMOVWZ => {
            return OP_STY
        }
        AMOVH | AMOVHZ => {
            return OP_STHY
        }
        AMOVB | AMOVBZ => {
            return OP_STCY
        }
        AFMOVD => {
            return OP_STDY
        }
        AFMOVS => {
            return OP_STEY
        }
        AMOVDBR => {
            return OP_STRVG
        }
        AMOVWBR => {
            return OP_STRV
        }
        AMOVHBR => {
            return OP_STRVH
        }
    }
    c.ctxt.diag("unknown store opcode %v", a)
    return 0
}

// Ctxtz.zoprre returns the RRE op for the given a.
function (mutable c: &Ctxtz).zoprre(a: obj::As) -> uint32 {
    when a is {
        ACMP => {
            return OP_CGR
        }
        ACMPU => {
            return OP_CLGR
        }
        AFCMPO => {
            return OP_KDBR
        }
        AFCMPU => {
            return OP_CDBR
        }
        ACEBR => {
            return OP_CEBR
        }
    }
    c.ctxt.diag("unknown rre opcode %v", a)
    return 0
}

// Ctxtz.zoprr returns the RR op for the given a.
function (mutable c: &Ctxtz).zoprr(a: obj::As) -> uint32 {
    when a is {
        ACMPW => {
            return OP_CR
        }
        ACMPWU => {
            return OP_CLR
        }
    }
    c.ctxt.diag("unknown rr opcode %v", a)
    return 0
}

// Ctxtz.zopril returns the RIL op for the given a.
function (mutable c: &Ctxtz).zopril(a: obj::As) -> uint32 {
    when a is {
        ACMP => {
            return OP_CGFI
        }
        ACMPU => {
            return OP_CLGFI
        }
        ACMPW => {
            return OP_CFI
        }
        ACMPWU => {
            return OP_CLFI
        }
    }
    c.ctxt.diag("unknown ril opcode %v", a)
    return 0
}

const SIZE_E = 2

const SIZE_I = 2

const SIZE_IE = 4

const SIZE_MII = 6

const SIZE_RI = 4

const SIZE_RI1 = 4

const SIZE_RI2 = 4

const SIZE_RI3 = 4

const SIZE_RIE = 6

const SIZE_RIE1 = 6

const SIZE_RIE2 = 6

const SIZE_RIE3 = 6

const SIZE_RIE4 = 6

const SIZE_RIE5 = 6

const SIZE_RIE6 = 6

const SIZE_RIL = 6

const SIZE_RIL1 = 6

const SIZE_RIL2 = 6

const SIZE_RIL3 = 6

const SIZE_RIS = 6

const SIZE_RR = 2

const SIZE_RRD = 4

const SIZE_RRE = 4

const SIZE_RRF = 4

const SIZE_RRF1 = 4

const SIZE_RRF2 = 4

const SIZE_RRF3 = 4

const SIZE_RRF4 = 4

const SIZE_RRF5 = 4

const SIZE_RRR = 2

const SIZE_RRS = 6

const SIZE_RS = 4

const SIZE_RS1 = 4

const SIZE_RS2 = 4

const SIZE_RSI = 4

const SIZE_RSL = 6

const SIZE_RSY = 6

const SIZE_RSY1 = 6

const SIZE_RSY2 = 6

const SIZE_RX = 4

const SIZE_RX1 = 4

const SIZE_RX2 = 4

const SIZE_RXE = 6

const SIZE_RXF = 6

const SIZE_RXY = 6

const SIZE_RXY1 = 6

const SIZE_RXY2 = 6

const SIZE_S = 4

const SIZE_SI = 4

const SIZE_SIL = 6

const SIZE_SIY = 6

const SIZE_SMI = 6

const SIZE_SS = 6

const SIZE_SS1 = 6

const SIZE_SS2 = 6

const SIZE_SS3 = 6

const SIZE_SS4 = 6

const SIZE_SS5 = 6

const SIZE_SS6 = 6

const SIZE_SSE = 6

const SIZE_SSF = 6

// instruction format variations
type Form = integer

const A: Form = 0

const B: Form = 1

const C: Form = 2

const D: Form = 3

const E: Form = 4

const F: Form = 5

function z_e(op: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([(op >> 8) as uint8, op as uint8])
}

function z_i(op: uint32, i1: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([(op >> 8) as uint8, i1 as uint8])
}

function z_ri(op: uint32, r1_m1: uint32, i2_ri2: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([(op >> 8) as uint8, ((r1_m1 as uint8) << 4) | ((op as uint8) & 0x0F), (i2_ri2 >> 8) as uint8, i2_ri2 as uint8])
}

// Expected argument values for the instruction formats.
// Format    a1  a2   a3  a4  a5  a6  a7
// ------------------------------------
// a         r1,  0,  i2,  0,  0, m3,  0
// b         r1, r2, ri4,  0,  0, m3,  0
// c         r1, m3, ri4,  0,  0,  0, i2
// d         r1, r3,  i2,  0,  0,  0,  0
// e         r1, r3, ri2,  0,  0,  0,  0
// f         r1, r2,   0, i3, i4,  0, i5
// g         r1, m3,  i2,  0,  0,  0,  0
function z_rie(f: Form, op: uint32, r1: uint32, r2_m3_r3: uint32, i2_ri4_ri2: uint32, i3: uint32, i4: uint32, m3: uint32, i2_i5: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([(op >> 8) as uint8, ((r1 as uint8) << 4) | ((r2_m3_r3 & 0x0F) as uint8)])
    when f is {
        F => {
            *asm = (*asm).appending_all([i3 as uint8, i4 as uint8])
        }
        _ => {
            *asm = (*asm).appending_all([(i2_ri4_ri2 >> 8) as uint8, i2_ri4_ri2 as uint8])
        }
    }
    when f is {
        A | B => {
            *asm = (*asm).appending((m3 as uint8) << 4)
        }
        _ => {
            *asm = (*asm).appending(i2_i5 as uint8)
        }
    }
    *asm = (*asm).appending(op as uint8)
}

function z_ril(f: Form, op: uint32, mutable r1_m1: uint32, i2_ri2: uint32, mutable asm: &[byte]) {
    if f == A or f == B {
        r1_m1 = r1_m1 - obj::R_BASE_S390_X
    }
    *asm = (*asm).appending_all([
        (op >> 8) as uint8, ((r1_m1 as uint8) << 4) | ((op as uint8) & 0x0F),
        (i2_ri2 >> 24) as uint8, (i2_ri2 >> 16) as uint8, (i2_ri2 >> 8) as uint8, i2_ri2 as uint8
    ])
}

function z_rr(op: uint32, r1: uint32, r2: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([(op >> 8) as uint8, ((r1 as uint8) << 4) | ((r2 & 0x0F) as uint8)])
}

function z_rrd(op: uint32, r1: uint32, r3: uint32, r2: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([(op >> 8) as uint8, op as uint8, (r1 as uint8) << 4, ((r3 as uint8) << 4) | ((r2 & 0x0F) as uint8)])
}

function z_rre(op: uint32, r1: uint32, r2: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([(op >> 8) as uint8, op as uint8, 0, ((r1 as uint8) << 4) | ((r2 & 0x0F) as uint8)])
}

function z_rrf(op: uint32, r3_m3: uint32, m4: uint32, r1: uint32, r2: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([(op >> 8) as uint8, op as uint8, ((r3_m3 as uint8) << 4) | ((m4 & 0x0F) as uint8), ((r1 as uint8) << 4) | ((r2 & 0x0F) as uint8)])
}

function z_rs(op: uint32, r1: uint32, r3_m3: uint32, b2: uint32, d2: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([(op >> 8) as uint8, ((r1 as uint8) << 4) | ((r3_m3 & 0x0F) as uint8), ((b2 as uint8) << 4) | (((d2 >> 8) & 0x0F) as uint8), d2 as uint8])
}

function z_rsy(op: uint32, r1: uint32, r3_m3: uint32, b2: uint32, d2: uint32, mutable asm: &[byte]) {
    let dl2 = (d2 as uint16) & 0x0FFF
    *asm = (*asm).appending_all([
        (op >> 8) as uint8, ((r1 as uint8) << 4) | ((r3_m3 & 0x0F) as uint8),
        ((b2 as uint8) << 4) | (((dl2 >> 8) as uint8) & 0x0F), dl2 as uint8, (d2 >> 12) as uint8,
        op as uint8
    ])
}

function z_rx(op: uint32, r1_m1: uint32, x2: uint32, b2: uint32, d2: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([(op >> 8) as uint8, ((r1_m1 as uint8) << 4) | ((x2 & 0x0F) as uint8), ((b2 as uint8) << 4) | (((d2 >> 8) & 0x0F) as uint8), d2 as uint8])
}

function z_rxe(op: uint32, r1: uint32, x2: uint32, b2: uint32, d2: uint32, m3: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([
        (op >> 8) as uint8, ((r1 as uint8) << 4) | ((x2 & 0x0F) as uint8),
        ((b2 as uint8) << 4) | (((d2 >> 8) & 0x0F) as uint8), d2 as uint8, (m3 as uint8) << 4,
        op as uint8
    ])
}

function z_rxy(op: uint32, r1_m1: uint32, x2: uint32, b2: uint32, d2: uint32, mutable asm: &[byte]) {
    let dl2 = (d2 as uint16) & 0x0FFF
    *asm = (*asm).appending_all([
        (op >> 8) as uint8, ((r1_m1 as uint8) << 4) | ((x2 & 0x0F) as uint8),
        ((b2 as uint8) << 4) | (((dl2 >> 8) as uint8) & 0x0F), dl2 as uint8, (d2 >> 12) as uint8,
        op as uint8
    ])
}

function z_s(op: uint32, b2: uint32, d2: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([(op >> 8) as uint8, op as uint8, ((b2 as uint8) << 4) | (((d2 >> 8) & 0x0F) as uint8), d2 as uint8])
}

function z_si(op: uint32, i2: uint32, b1: uint32, d1: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([(op >> 8) as uint8, i2 as uint8, ((b1 as uint8) << 4) | (((d1 >> 8) & 0x0F) as uint8), d1 as uint8])
}

function z_sil(op: uint32, b1: uint32, d1: uint32, i2: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([
        (op >> 8) as uint8, op as uint8, ((b1 as uint8) << 4) | (((d1 >> 8) & 0x0F) as uint8),
        d1 as uint8, (i2 >> 8) as uint8, i2 as uint8
    ])
}

function z_siy(op: uint32, i2: uint32, b1: uint32, d1: uint32, mutable asm: &[byte]) {
    let dl1 = (d1 as uint16) & 0x0FFF
    *asm = (*asm).appending_all([
        (op >> 8) as uint8, i2 as uint8, ((b1 as uint8) << 4) | (((dl1 >> 8) as uint8) & 0x0F),
        dl1 as uint8, (d1 >> 12) as uint8, op as uint8
    ])
}

// Expected argument values for the instruction formats.
// Format    a1  a2  a3  a4  a5  a6
// -------------------------------
// a         l1,  0, b1, d1, b2, d2
// b         l1, l2, b1, d1, b2, d2
// c         l1, i3, b1, d1, b2, d2
// d         r1, r3, b1, d1, b2, d2
// e         r1, r3, b2, d2, b4, d4
// f          0, l2, b1, d1, b2, d2
function z_ss(f: Form, op: uint32, l1_r1: uint32, l2_i3_r3: uint32, b1_b2: uint32, d1_d2: uint32, b2_b4: uint32, d2_d4: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending((op >> 8) as uint8)
    when f is {
        A => {
            *asm = (*asm).appending(l1_r1 as uint8)
        }
        B | C | D | E => {
            *asm = (*asm).appending(((l1_r1 as uint8) << 4) | ((l2_i3_r3 & 0x0F) as uint8))
        }
        F => {
            *asm = (*asm).appending(l2_i3_r3 as uint8)
        }
    }
    *asm = (*asm).appending_all([((b1_b2 as uint8) << 4) | (((d1_d2 >> 8) & 0x0F) as uint8), d1_d2 as uint8, ((b2_b4 as uint8) << 4) | (((d2_d4 >> 8) & 0x0F) as uint8), d2_d4 as uint8])
}

function rxb(va: uint32, vb: uint32, vc: uint32, vd: uint32) -> uint8 {
    let mutable mask = 0 as uint8
    if va >= REG_V16 and va <= REG_V31 {
        mask |= 0x8
    }
    if vb >= REG_V16 and vb <= REG_V31 {
        mask |= 0x4
    }
    if vc >= REG_V16 and vc <= REG_V31 {
        mask |= 0x2
    }
    if vd >= REG_V16 and vd <= REG_V31 {
        mask |= 0x1
    }
    return mask
}

function z_vrx(op: uint32, v1: uint32, x2: uint32, b2: uint32, d2: uint32, m3: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([
        (op >> 8) as uint8, ((v1 as uint8) << 4) | ((x2 as uint8) & 0xf),
        ((b2 as uint8) << 4) | (((d2 >> 8) as uint8) & 0xf), d2 as uint8,
        ((m3 as uint8) << 4) | rxb(v1, 0, 0, 0), op as uint8
    ])
}

function z_vrv(op: uint32, v1: uint32, v2: uint32, b2: uint32, d2: uint32, m3: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([
        (op >> 8) as uint8, ((v1 as uint8) << 4) | ((v2 as uint8) & 0xf),
        ((b2 as uint8) << 4) | (((d2 >> 8) as uint8) & 0xf), d2 as uint8,
        ((m3 as uint8) << 4) | rxb(v1, v2, 0, 0), op as uint8
    ])
}

function z_vrs(op: uint32, v1: uint32, v3_r3: uint32, b2: uint32, d2: uint32, m4: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([
        (op >> 8) as uint8, ((v1 as uint8) << 4) | ((v3_r3 as uint8) & 0xf),
        ((b2 as uint8) << 4) | (((d2 >> 8) as uint8) & 0xf), d2 as uint8,
        ((m4 as uint8) << 4) | rxb(v1, v3_r3, 0, 0), op as uint8
    ])
}

function z_vr_ra(op: uint32, v1: uint32, v2: uint32, m5: uint32, m4: uint32, m3: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([
        (op >> 8) as uint8, ((v1 as uint8) << 4) | ((v2 as uint8) & 0xf), 0,
        ((m5 as uint8) << 4) | ((m4 as uint8) & 0xf), ((m3 as uint8) << 4) | rxb(v1, v2, 0, 0),
        op as uint8
    ])
}

function z_vr_rb(op: uint32, v1: uint32, v2: uint32, v3: uint32, m5: uint32, m4: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([
        (op >> 8) as uint8, ((v1 as uint8) << 4) | ((v2 as uint8) & 0xf), (v3 as uint8) << 4,
        (m5 as uint8) << 4, ((m4 as uint8) << 4) | rxb(v1, v2, v3, 0), op as uint8
    ])
}

function z_vr_rc(op: uint32, v1: uint32, v2: uint32, v3: uint32, m6: uint32, m5: uint32, m4: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([
        (op >> 8) as uint8, ((v1 as uint8) << 4) | ((v2 as uint8) & 0xf), (v3 as uint8) << 4,
        ((m6 as uint8) << 4) | ((m5 as uint8) & 0xf), ((m4 as uint8) << 4) | rxb(v1, v2, v3, 0),
        op as uint8
    ])
}

function z_vr_rd(op: uint32, v1: uint32, v2: uint32, v3: uint32, m5: uint32, m6: uint32, v4: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([
        (op >> 8) as uint8, ((v1 as uint8) << 4) | ((v2 as uint8) & 0xf),
        ((v3 as uint8) << 4) | ((m5 as uint8) & 0xf), (m6 as uint8) << 4,
        ((v4 as uint8) << 4) | rxb(v1, v2, v3, v4), op as uint8
    ])
}

function z_vr_re(op: uint32, v1: uint32, v2: uint32, v3: uint32, m6: uint32, m5: uint32, v4: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([
        (op >> 8) as uint8, ((v1 as uint8) << 4) | ((v2 as uint8) & 0xf),
        ((v3 as uint8) << 4) | ((m6 as uint8) & 0xf), m5 as uint8,
        ((v4 as uint8) << 4) | rxb(v1, v2, v3, v4), op as uint8
    ])
}

function z_vr_rf(op: uint32, v1: uint32, r2: uint32, r3: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([
        (op >> 8) as uint8, ((v1 as uint8) << 4) | ((r2 as uint8) & 0xf), (r3 as uint8) << 4, 0,
        rxb(v1, 0, 0, 0), op as uint8
    ])
}

function z_vr_ia(op: uint32, v1: uint32, i2: uint32, m3: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([
        (op >> 8) as uint8, (v1 as uint8) << 4, (i2 >> 8) as uint8, i2 as uint8,
        ((m3 as uint8) << 4) | rxb(v1, 0, 0, 0), op as uint8
    ])
}

function z_vr_ib(op: uint32, v1: uint32, i2: uint32, i3: uint32, m4: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([
        (op >> 8) as uint8, (v1 as uint8) << 4, i2 as uint8, i3 as uint8,
        ((m4 as uint8) << 4) | rxb(v1, 0, 0, 0), op as uint8
    ])
}

function z_vr_ic(op: uint32, v1: uint32, v3: uint32, i2: uint32, m4: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([
        (op >> 8) as uint8, ((v1 as uint8) << 4) | ((v3 as uint8) & 0xf), (i2 >> 8) as uint8,
        i2 as uint8, ((m4 as uint8) << 4) | rxb(v1, v3, 0, 0), op as uint8
    ])
}

function z_vr_id(op: uint32, v1: uint32, v2: uint32, v3: uint32, i4: uint32, m5: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([
        (op >> 8) as uint8, ((v1 as uint8) << 4) | ((v2 as uint8) & 0xf), (v3 as uint8) << 4,
        i4 as uint8, ((m5 as uint8) << 4) | rxb(v1, v2, v3, 0), op as uint8
    ])
}

function z_vr_ie(op: uint32, v1: uint32, v2: uint32, i3: uint32, m5: uint32, m4: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([
        (op >> 8) as uint8, ((v1 as uint8) << 4) | ((v2 as uint8) & 0xf), (i3 >> 4) as uint8,
        ((i3 as uint8) << 4) | ((m5 as uint8) & 0xf), ((m4 as uint8) << 4) | rxb(v1, v2, 0, 0),
        op as uint8
    ])
}

function z_vsi(op: uint32, v1: uint32, b2: uint32, d2: uint32, i3: uint32, mutable asm: &[byte]) {
    *asm = (*asm).appending_all([
        (op >> 8) as uint8, i3 as uint8, ((b2 as uint8) << 4) | (((d2 >> 8) as uint8) & 0xf),
        d2 as uint8, ((v1 as uint8) << 4) | rxb(v1, 0, 0, 0), op as uint8
    ])
}
