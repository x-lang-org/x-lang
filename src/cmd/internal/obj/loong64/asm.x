// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/loong64/asm.go
module loong64

import cmd.internal.obj
import cmd.internal.objabi
import fmt
import log
import math.bits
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

export const FUNC_ALIGN = 4

const LOOP_ALIGN = 16

export struct Optab {
    as: obj::As,
    from1: uint8,
    reg: uint8,
    from3: uint8,
    to1: uint8,
    to2: uint8,
    type_: int8,
    size: int8,
    param: int16,
    flag: uint8,
}

export const NOTUSETMP = 1

// BRANCH_LOOP_HEAD marks loop entry.
// Used to insert padding for under-aligned loops.
const BRANCH_LOOP_HEAD = 2

let mutable optab: [Optab] = [Optab {
    as: obj::ATEXT,
    from1: C_ADDR,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_TEXTSIZE,
    to2: C_NONE,
    type_: 0,
    size: 0,
    param: 0,
    flag: 0,
}, Optab {
    as: ASUB,
    from1: C_REG,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: ASUB,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AADD,
    from1: C_REG,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AADD,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AADD,
    from1: C_US12_CON,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 4,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AADD,
    from1: C_US12_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 4,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AADD,
    from1: C_U12_CON,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 10,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: AADD,
    from1: C_U12_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 10,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: AADD,
    from1: C_32_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 24,
    size: 12,
    param: 0,
    flag: 0,
}, Optab {
    as: AADD,
    from1: C_32_CON,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 24,
    size: 12,
    param: 0,
    flag: 0,
}, Optab {
    as: AADD,
    from1: C_32_CON20_0,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 26,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: AADD,
    from1: C_32_CON20_0,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 26,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: AADDV,
    from1: C_REG,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AADDV,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AADDV,
    from1: C_US12_CON,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 4,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AADDV,
    from1: C_US12_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 4,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AADDV,
    from1: C_U12_CON,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 10,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: AADDV,
    from1: C_U12_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 10,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: AADDV,
    from1: C_32_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 24,
    size: 12,
    param: 0,
    flag: 0,
}, Optab {
    as: AADDV,
    from1: C_32_CON,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 24,
    size: 12,
    param: 0,
    flag: 0,
}, Optab {
    as: AADDV,
    from1: C_32_CON20_0,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 26,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: AADDV,
    from1: C_32_CON20_0,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 26,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: AADDV,
    from1: C_DCON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 60,
    size: 20,
    param: 0,
    flag: 0,
}, Optab {
    as: AADDV,
    from1: C_DCON,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 60,
    size: 20,
    param: 0,
    flag: 0,
}, Optab {
    as: AADDV,
    from1: C_DCON12_0,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 70,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: AADDV,
    from1: C_DCON12_0,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 70,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: AADDV,
    from1: C_DCON12_20_S,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 71,
    size: 12,
    param: 0,
    flag: 0,
}, Optab {
    as: AADDV,
    from1: C_DCON12_20_S,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 71,
    size: 12,
    param: 0,
    flag: 0,
}, Optab {
    as: AADDV,
    from1: C_DCON32_12_S,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 72,
    size: 16,
    param: 0,
    flag: 0,
}, Optab {
    as: AADDV,
    from1: C_DCON32_12_S,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 72,
    size: 16,
    param: 0,
    flag: 0,
}, Optab {
    as: AAND,
    from1: C_REG,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AAND,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AAND,
    from1: C_UU12_CON,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 4,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AAND,
    from1: C_UU12_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 4,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AAND,
    from1: C_S12_CON,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 10,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: AAND,
    from1: C_S12_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 10,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: AAND,
    from1: C_32_CON,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 24,
    size: 12,
    param: 0,
    flag: 0,
}, Optab {
    as: AAND,
    from1: C_32_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 24,
    size: 12,
    param: 0,
    flag: 0,
}, Optab {
    as: AAND,
    from1: C_32_CON20_0,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 26,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: AAND,
    from1: C_32_CON20_0,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 26,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: AAND,
    from1: C_DCON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 60,
    size: 20,
    param: 0,
    flag: 0,
}, Optab {
    as: AAND,
    from1: C_DCON,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 60,
    size: 20,
    param: 0,
    flag: 0,
}, Optab {
    as: AAND,
    from1: C_DCON12_0,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 70,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: AAND,
    from1: C_DCON12_0,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 70,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: AAND,
    from1: C_DCON12_20_S,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 71,
    size: 12,
    param: 0,
    flag: 0,
}, Optab {
    as: AAND,
    from1: C_DCON12_20_S,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 71,
    size: 12,
    param: 0,
    flag: 0,
}, Optab {
    as: AAND,
    from1: C_DCON32_12_S,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 72,
    size: 16,
    param: 0,
    flag: 0,
}, Optab {
    as: AAND,
    from1: C_DCON32_12_S,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 72,
    size: 16,
    param: 0,
    flag: 0,
}, Optab {
    as: ASLL,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: ASLL,
    from1: C_REG,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: ASLL,
    from1: C_U5_CON,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 16,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: ASLL,
    from1: C_U5_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 16,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: ASLLV,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: ASLLV,
    from1: C_REG,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: ASLLV,
    from1: C_U6_CON,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 16,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: ASLLV,
    from1: C_U6_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 16,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AADDV16,
    from1: C_32_CON,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 4,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AADDV16,
    from1: C_32_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 4,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVB,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_SAUTO,
    to2: C_NONE,
    type_: 7,
    size: 4,
    param: REGSP,
    flag: 0,
}, Optab {
    as: AMOVB,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_LAUTO,
    to2: C_NONE,
    type_: 35,
    size: 12,
    param: REGSP,
    flag: 0,
}, Optab {
    as: AMOVB,
    from1: C_SAUTO,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 8,
    size: 4,
    param: REGSP,
    flag: 0,
}, Optab {
    as: AMOVB,
    from1: C_LAUTO,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 36,
    size: 12,
    param: REGSP,
    flag: 0,
}, Optab {
    as: AMOVB,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_SOREG_12,
    to2: C_NONE,
    type_: 7,
    size: 4,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AMOVB,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_LOREG_32,
    to2: C_NONE,
    type_: 35,
    size: 12,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AMOVB,
    from1: C_SOREG_12,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 8,
    size: 4,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AMOVB,
    from1: C_LOREG_32,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 36,
    size: 12,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AMOVB,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_ROFF,
    to2: C_NONE,
    type_: 20,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVB,
    from1: C_ROFF,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 21,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVB,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_ADDR,
    to2: C_NONE,
    type_: 50,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVB,
    from1: C_ADDR,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 51,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVB,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_TLS_LE,
    to2: C_NONE,
    type_: 53,
    size: 16,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVB,
    from1: C_TLS_LE,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 54,
    size: 16,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVB,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_TLS_IE,
    to2: C_NONE,
    type_: 56,
    size: 16,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVB,
    from1: C_TLS_IE,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 57,
    size: 16,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVB,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 1,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVBU,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_SAUTO,
    to2: C_NONE,
    type_: 7,
    size: 4,
    param: REGSP,
    flag: 0,
}, Optab {
    as: AMOVBU,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_SOREG_12,
    to2: C_NONE,
    type_: 7,
    size: 4,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AMOVBU,
    from1: C_SAUTO,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 8,
    size: 4,
    param: REGSP,
    flag: 0,
}, Optab {
    as: AMOVBU,
    from1: C_SOREG_12,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 8,
    size: 4,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AMOVBU,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_LAUTO,
    to2: C_NONE,
    type_: 35,
    size: 12,
    param: REGSP,
    flag: 0,
}, Optab {
    as: AMOVBU,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_LOREG_32,
    to2: C_NONE,
    type_: 35,
    size: 12,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AMOVBU,
    from1: C_LAUTO,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 36,
    size: 12,
    param: REGSP,
    flag: 0,
}, Optab {
    as: AMOVBU,
    from1: C_LOREG_32,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 36,
    size: 12,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AMOVBU,
    from1: C_ROFF,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 21,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVBU,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_ADDR,
    to2: C_NONE,
    type_: 50,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVBU,
    from1: C_ADDR,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 51,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVBU,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_TLS_LE,
    to2: C_NONE,
    type_: 53,
    size: 16,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVBU,
    from1: C_TLS_LE,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 54,
    size: 16,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVBU,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_TLS_IE,
    to2: C_NONE,
    type_: 56,
    size: 16,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVBU,
    from1: C_TLS_IE,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 57,
    size: 16,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVBU,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 1,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVW,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_SAUTO,
    to2: C_NONE,
    type_: 7,
    size: 4,
    param: REGSP,
    flag: 0,
}, Optab {
    as: AMOVW,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_LAUTO,
    to2: C_NONE,
    type_: 35,
    size: 12,
    param: REGSP,
    flag: 0,
}, Optab {
    as: AMOVW,
    from1: C_SAUTO,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 8,
    size: 4,
    param: REGSP,
    flag: 0,
}, Optab {
    as: AMOVW,
    from1: C_LAUTO,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 36,
    size: 12,
    param: REGSP,
    flag: 0,
}, Optab {
    as: AMOVW,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_SOREG_12,
    to2: C_NONE,
    type_: 7,
    size: 4,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AMOVW,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_LOREG_32,
    to2: C_NONE,
    type_: 35,
    size: 12,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AMOVW,
    from1: C_SOREG_12,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 8,
    size: 4,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AMOVW,
    from1: C_LOREG_32,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 36,
    size: 12,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AMOVW,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_ROFF,
    to2: C_NONE,
    type_: 20,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVW,
    from1: C_ROFF,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 21,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVW,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_ADDR,
    to2: C_NONE,
    type_: 50,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVW,
    from1: C_ADDR,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 51,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVW,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_TLS_LE,
    to2: C_NONE,
    type_: 53,
    size: 16,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVW,
    from1: C_TLS_LE,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 54,
    size: 16,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVW,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_TLS_IE,
    to2: C_NONE,
    type_: 56,
    size: 16,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVW,
    from1: C_TLS_IE,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 57,
    size: 16,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVW,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 1,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVW,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_FREG,
    to2: C_NONE,
    type_: 30,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVW,
    from1: C_FREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 30,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVW,
    from1: C_12_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 3,
    size: 4,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AMOVW,
    from1: C_32_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 19,
    size: 8,
    param: 0,
    flag: NOTUSETMP,
}, Optab {
    as: AMOVW,
    from1: C_32_CON20_0,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 25,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVW,
    from1: C_12_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_FREG,
    to2: C_NONE,
    type_: 34,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVW,
    from1: C_SACON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 3,
    size: 4,
    param: REGSP,
    flag: 0,
}, Optab {
    as: AMOVW,
    from1: C_LACON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 27,
    size: 12,
    param: REGSP,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_SAUTO,
    to2: C_NONE,
    type_: 7,
    size: 4,
    param: REGSP,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_LAUTO,
    to2: C_NONE,
    type_: 35,
    size: 12,
    param: REGSP,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_SAUTO,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 8,
    size: 4,
    param: REGSP,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_LAUTO,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 36,
    size: 12,
    param: REGSP,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_SOREG_12,
    to2: C_NONE,
    type_: 7,
    size: 4,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_LOREG_32,
    to2: C_NONE,
    type_: 35,
    size: 12,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_SOREG_12,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 8,
    size: 4,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_LOREG_32,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 36,
    size: 12,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_ROFF,
    to2: C_NONE,
    type_: 20,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_ROFF,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 21,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_ADDR,
    to2: C_NONE,
    type_: 50,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_ADDR,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 51,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_TLS_LE,
    to2: C_NONE,
    type_: 53,
    size: 16,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_TLS_LE,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 54,
    size: 16,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_TLS_IE,
    to2: C_NONE,
    type_: 56,
    size: 16,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_TLS_IE,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 57,
    size: 16,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 1,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_FCCREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 30,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_FCSRREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 30,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_FCCREG,
    to2: C_NONE,
    type_: 30,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_FREG,
    to2: C_NONE,
    type_: 30,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_FREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 30,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_FCSRREG,
    to2: C_NONE,
    type_: 30,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_FREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_FCCREG,
    to2: C_NONE,
    type_: 30,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_FCCREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_FREG,
    to2: C_NONE,
    type_: 30,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_12_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 3,
    size: 4,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_32_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 19,
    size: 8,
    param: 0,
    flag: NOTUSETMP,
}, Optab {
    as: AMOVV,
    from1: C_32_CON20_0,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 25,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_DCON12_0,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 67,
    size: 4,
    param: 0,
    flag: NOTUSETMP,
}, Optab {
    as: AMOVV,
    from1: C_DCON12_20_S,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 68,
    size: 8,
    param: 0,
    flag: NOTUSETMP,
}, Optab {
    as: AMOVV,
    from1: C_DCON32_12_S,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 69,
    size: 12,
    param: 0,
    flag: NOTUSETMP,
}, Optab {
    as: AMOVV,
    from1: C_DCON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 59,
    size: 16,
    param: 0,
    flag: NOTUSETMP,
}, Optab {
    as: AMOVV,
    from1: C_SACON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 3,
    size: 4,
    param: REGSP,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_LACON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 27,
    size: 12,
    param: REGSP,
    flag: 0,
}, Optab {
    as: AMOVV,
    from1: C_EXTADDR,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 52,
    size: 8,
    param: 0,
    flag: NOTUSETMP,
}, Optab {
    as: AMOVV,
    from1: C_GOTADDR,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 65,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: AVMOVQ,
    from1: C_VREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_SAUTO,
    to2: C_NONE,
    type_: 7,
    size: 4,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AVMOVQ,
    from1: C_VREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_SOREG_12,
    to2: C_NONE,
    type_: 7,
    size: 4,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AVMOVQ,
    from1: C_SAUTO,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 8,
    size: 4,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AVMOVQ,
    from1: C_SOREG_12,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 8,
    size: 4,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AVMOVQ,
    from1: C_VREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_ROFF,
    to2: C_NONE,
    type_: 20,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVMOVQ,
    from1: C_ROFF,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 21,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVMOVQ,
    from1: C_SOREG_12,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_ARNG,
    to2: C_NONE,
    type_: 42,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVMOVQ,
    from1: C_VREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 1,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVMOVQ,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_ELEM,
    to2: C_NONE,
    type_: 39,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVMOVQ,
    from1: C_ELEM,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 40,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVMOVQ,
    from1: C_ELEM,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_ARNG,
    to2: C_NONE,
    type_: 40,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVMOVQ,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_ARNG,
    to2: C_NONE,
    type_: 41,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVMOVQ,
    from1: C_XREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_SOREG_12,
    to2: C_NONE,
    type_: 7,
    size: 4,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AXVMOVQ,
    from1: C_XREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_SAUTO,
    to2: C_NONE,
    type_: 7,
    size: 4,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AXVMOVQ,
    from1: C_SOREG_12,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 8,
    size: 4,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AXVMOVQ,
    from1: C_SAUTO,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 8,
    size: 4,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AXVMOVQ,
    from1: C_XREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_ROFF,
    to2: C_NONE,
    type_: 20,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVMOVQ,
    from1: C_ROFF,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 21,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVMOVQ,
    from1: C_SOREG_12,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_ARNG,
    to2: C_NONE,
    type_: 42,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVMOVQ,
    from1: C_XREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 1,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVMOVQ,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_ELEM,
    to2: C_NONE,
    type_: 39,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVMOVQ,
    from1: C_XREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_ELEM,
    to2: C_NONE,
    type_: 39,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVMOVQ,
    from1: C_ELEM,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 40,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVMOVQ,
    from1: C_ELEM,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 40,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVMOVQ,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_ARNG,
    to2: C_NONE,
    type_: 41,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVMOVQ,
    from1: C_XREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_ARNG,
    to2: C_NONE,
    type_: 41,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVWP,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_SOREG_16,
    to2: C_NONE,
    type_: 73,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVWP,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_LOREG_32,
    to2: C_NONE,
    type_: 73,
    size: 12,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVWP,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_LOREG_64,
    to2: C_NONE,
    type_: 73,
    size: 24,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVWP,
    from1: C_SOREG_16,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 74,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVWP,
    from1: C_LOREG_32,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 74,
    size: 12,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVWP,
    from1: C_LOREG_64,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 74,
    size: 24,
    param: 0,
    flag: 0,
}, Optab {
    as: ABEQ,
    from1: C_REG,
    reg: C_REG,
    from3: C_NONE,
    to1: C_BRAN,
    to2: C_NONE,
    type_: 6,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: ABEQ,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_BRAN,
    to2: C_NONE,
    type_: 6,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: ABLEZ,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_BRAN,
    to2: C_NONE,
    type_: 6,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: ABFPT,
    from1: C_NONE,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_BRAN,
    to2: C_NONE,
    type_: 6,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: ABFPT,
    from1: C_FCCREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_BRAN,
    to2: C_NONE,
    type_: 6,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AJMP,
    from1: C_NONE,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_BRAN,
    to2: C_NONE,
    type_: 11,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AJAL,
    from1: C_NONE,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_BRAN,
    to2: C_NONE,
    type_: 11,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AJMP,
    from1: C_NONE,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_ZOREG,
    to2: C_NONE,
    type_: 18,
    size: 4,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AJAL,
    from1: C_NONE,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_ZOREG,
    to2: C_NONE,
    type_: 18,
    size: 4,
    param: REGLINK,
    flag: 0,
}, Optab {
    as: ABSTRPICKW,
    from1: C_U6_CON,
    reg: C_REG,
    from3: C_U6_CON,
    to1: C_REG,
    to2: C_NONE,
    type_: 17,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: ABSTRPICKW,
    from1: C_U6_CON,
    reg: C_REG,
    from3: C_ZCON,
    to1: C_REG,
    to2: C_NONE,
    type_: 17,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: ABSTRPICKW,
    from1: C_ZCON,
    reg: C_REG,
    from3: C_ZCON,
    to1: C_REG,
    to2: C_NONE,
    type_: 17,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: APRELD,
    from1: C_SOREG_12,
    reg: C_U5_CON,
    from3: C_NONE,
    to1: C_NONE,
    to2: C_NONE,
    type_: 47,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: APRELDX,
    from1: C_SOREG_16,
    reg: C_DCON,
    from3: C_U5_CON,
    to1: C_NONE,
    to2: C_NONE,
    type_: 48,
    size: 20,
    param: 0,
    flag: 0,
}, Optab {
    as: AMASKEQZ,
    from1: C_REG,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: ACMPEQF,
    from1: C_FREG,
    reg: C_FREG,
    from3: C_NONE,
    to1: C_FCCREG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: ARDTIMELW,
    from1: C_NONE,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_REG,
    type_: 62,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AALSLV,
    from1: C_U3_CON,
    reg: C_REG,
    from3: C_REG,
    to1: C_REG,
    to2: C_NONE,
    type_: 64,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AAMSWAPW,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_ZOREG,
    to2: C_REG,
    type_: 66,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: ASCQ,
    from1: C_REG,
    reg: C_REG,
    from3: C_NONE,
    to1: C_ZOREG,
    to2: C_NONE,
    type_: 45,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: ALLACQW,
    from1: C_ZOREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 46,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: ASCRELW,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_ZOREG,
    to2: C_NONE,
    type_: 46,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: ASYSCALL,
    from1: C_NONE,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_NONE,
    to2: C_NONE,
    type_: 5,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: ASYSCALL,
    from1: C_U15_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_NONE,
    to2: C_NONE,
    type_: 5,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AFMADDF,
    from1: C_FREG,
    reg: C_FREG,
    from3: C_NONE,
    to1: C_FREG,
    to2: C_NONE,
    type_: 37,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AFMADDF,
    from1: C_FREG,
    reg: C_FREG,
    from3: C_FREG,
    to1: C_FREG,
    to2: C_NONE,
    type_: 37,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AADDF,
    from1: C_FREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_FREG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AADDF,
    from1: C_FREG,
    reg: C_FREG,
    from3: C_NONE,
    to1: C_FREG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AFSEL,
    from1: C_FCCREG,
    reg: C_FREG,
    from3: C_FREG,
    to1: C_FREG,
    to2: C_NONE,
    type_: 33,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AFSEL,
    from1: C_FCCREG,
    reg: C_FREG,
    from3: C_NONE,
    to1: C_FREG,
    to2: C_NONE,
    type_: 33,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: ACLOW,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 9,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AABSF,
    from1: C_FREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_FREG,
    to2: C_NONE,
    type_: 9,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVSETEQV,
    from1: C_VREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_FCCREG,
    to2: C_NONE,
    type_: 9,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVSETEQV,
    from1: C_XREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_FCCREG,
    to2: C_NONE,
    type_: 9,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVPCNTB,
    from1: C_VREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 9,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVPCNTB,
    from1: C_XREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 9,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVF,
    from1: C_SOREG_12,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_FREG,
    to2: C_NONE,
    type_: 28,
    size: 4,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AMOVF,
    from1: C_LOREG_32,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_FREG,
    to2: C_NONE,
    type_: 28,
    size: 12,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AMOVF,
    from1: C_FREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_SOREG_12,
    to2: C_NONE,
    type_: 29,
    size: 4,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AMOVF,
    from1: C_FREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_LOREG_32,
    to2: C_NONE,
    type_: 29,
    size: 12,
    param: REGZERO,
    flag: 0,
}, Optab {
    as: AMOVF,
    from1: C_FREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_ROFF,
    to2: C_NONE,
    type_: 20,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVF,
    from1: C_ROFF,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_FREG,
    to2: C_NONE,
    type_: 21,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVF,
    from1: C_FREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_ADDR,
    to2: C_NONE,
    type_: 50,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVF,
    from1: C_ADDR,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_FREG,
    to2: C_NONE,
    type_: 51,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVF,
    from1: C_FREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_FREG,
    to2: C_NONE,
    type_: 9,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AMOVF,
    from1: C_SAUTO,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_FREG,
    to2: C_NONE,
    type_: 28,
    size: 4,
    param: REGSP,
    flag: 0,
}, Optab {
    as: AMOVF,
    from1: C_LAUTO,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_FREG,
    to2: C_NONE,
    type_: 28,
    size: 12,
    param: REGSP,
    flag: 0,
}, Optab {
    as: AMOVF,
    from1: C_FREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_SAUTO,
    to2: C_NONE,
    type_: 29,
    size: 4,
    param: REGSP,
    flag: 0,
}, Optab {
    as: AMOVF,
    from1: C_FREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_LAUTO,
    to2: C_NONE,
    type_: 29,
    size: 12,
    param: REGSP,
    flag: 0,
}, Optab {
    as: AVSHUFB,
    from1: C_VREG,
    reg: C_VREG,
    from3: C_VREG,
    to1: C_VREG,
    to2: C_NONE,
    type_: 37,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVSHUFB,
    from1: C_XREG,
    reg: C_XREG,
    from3: C_XREG,
    to1: C_XREG,
    to2: C_NONE,
    type_: 37,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVSEQB,
    from1: C_VREG,
    reg: C_VREG,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVSEQB,
    from1: C_S5_CON,
    reg: C_VREG,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 22,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVSEQB,
    from1: C_XREG,
    reg: C_XREG,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVSEQB,
    from1: C_S5_CON,
    reg: C_XREG,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 22,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVSLTBU,
    from1: C_VREG,
    reg: C_VREG,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVSLTBU,
    from1: C_U5_CON,
    reg: C_VREG,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 31,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVSLTBU,
    from1: C_XREG,
    reg: C_XREG,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVSLTBU,
    from1: C_U5_CON,
    reg: C_XREG,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 31,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVANDB,
    from1: C_U8_CON,
    reg: C_VREG,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 23,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVANDB,
    from1: C_U8_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 23,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVANDB,
    from1: C_U8_CON,
    reg: C_XREG,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 23,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVANDB,
    from1: C_U8_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 23,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVADDB,
    from1: C_VREG,
    reg: C_VREG,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVADDB,
    from1: C_VREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVADDB,
    from1: C_XREG,
    reg: C_XREG,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVADDB,
    from1: C_XREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVADDBU,
    from1: C_U5_CON,
    reg: C_VREG,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 31,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVADDBU,
    from1: C_U5_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 31,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVADDBU,
    from1: C_U5_CON,
    reg: C_XREG,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 31,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVADDBU,
    from1: C_U5_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 31,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVSLLB,
    from1: C_VREG,
    reg: C_VREG,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVSLLB,
    from1: C_VREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVSLLB,
    from1: C_U3_CON,
    reg: C_VREG,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 13,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVSLLB,
    from1: C_U3_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 13,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVSLLB,
    from1: C_XREG,
    reg: C_XREG,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVSLLB,
    from1: C_XREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVSLLB,
    from1: C_U3_CON,
    reg: C_XREG,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 13,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVSLLB,
    from1: C_U3_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 13,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVSLLH,
    from1: C_VREG,
    reg: C_VREG,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVSLLH,
    from1: C_VREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVSLLH,
    from1: C_U4_CON,
    reg: C_VREG,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 14,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVSLLH,
    from1: C_U4_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 14,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVSLLH,
    from1: C_XREG,
    reg: C_XREG,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVSLLH,
    from1: C_XREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVSLLH,
    from1: C_U4_CON,
    reg: C_XREG,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 14,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVSLLH,
    from1: C_U4_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 14,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVSLLW,
    from1: C_VREG,
    reg: C_VREG,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVSLLW,
    from1: C_VREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVSLLW,
    from1: C_U5_CON,
    reg: C_VREG,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 31,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVSLLW,
    from1: C_U5_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 31,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVSLLW,
    from1: C_XREG,
    reg: C_XREG,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVSLLW,
    from1: C_XREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVSLLW,
    from1: C_U5_CON,
    reg: C_XREG,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 31,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVSLLW,
    from1: C_U5_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 31,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVSLLV,
    from1: C_VREG,
    reg: C_VREG,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVSLLV,
    from1: C_VREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVSLLV,
    from1: C_U6_CON,
    reg: C_VREG,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 32,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AVSLLV,
    from1: C_U6_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_VREG,
    to2: C_NONE,
    type_: 32,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVSLLV,
    from1: C_XREG,
    reg: C_XREG,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVSLLV,
    from1: C_XREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVSLLV,
    from1: C_U6_CON,
    reg: C_XREG,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 32,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AXVSLLV,
    from1: C_U6_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_XREG,
    to2: C_NONE,
    type_: 32,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AWORD,
    from1: C_32_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_NONE,
    to2: C_NONE,
    type_: 38,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: AWORD,
    from1: C_DCON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_NONE,
    to2: C_NONE,
    type_: 61,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: ANOOP,
    from1: C_NONE,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_NONE,
    to2: C_NONE,
    type_: 49,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: ANEGW,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 2,
    size: 4,
    param: 0,
    flag: 0,
}, Optab {
    as: ATEQ,
    from1: C_US12_CON,
    reg: C_REG,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 15,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: ATEQ,
    from1: C_US12_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_REG,
    to2: C_NONE,
    type_: 15,
    size: 8,
    param: 0,
    flag: 0,
}, Optab {
    as: obj::APCALIGN,
    from1: C_U12_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_NONE,
    to2: C_NONE,
    type_: 0,
    size: 0,
    param: 0,
    flag: 0,
}, Optab {
    as: obj::APCDATA,
    from1: C_32_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_32_CON,
    to2: C_NONE,
    type_: 0,
    size: 0,
    param: 0,
    flag: 0,
}, Optab {
    as: obj::APCDATA,
    from1: C_DCON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_DCON,
    to2: C_NONE,
    type_: 0,
    size: 0,
    param: 0,
    flag: 0,
}, Optab {
    as: obj::AFUNCDATA,
    from1: C_U12_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_ADDR,
    to2: C_NONE,
    type_: 0,
    size: 0,
    param: 0,
    flag: 0,
}, Optab {
    as: obj::ANOP,
    from1: C_NONE,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_NONE,
    to2: C_NONE,
    type_: 0,
    size: 0,
    param: 0,
    flag: 0,
}, Optab {
    as: obj::ANOP,
    from1: C_32_CON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_NONE,
    to2: C_NONE,
    type_: 0,
    size: 0,
    param: 0,
    flag: 0,
}, Optab {
    as: obj::ANOP,
    from1: C_DCON,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_NONE,
    to2: C_NONE,
    type_: 0,
    size: 0,
    param: 0,
    flag: 0,
}, Optab {
    as: obj::ANOP,
    from1: C_REG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_NONE,
    to2: C_NONE,
    type_: 0,
    size: 0,
    param: 0,
    flag: 0,
}, Optab {
    as: obj::ANOP,
    from1: C_FREG,
    reg: C_NONE,
    from3: C_NONE,
    to1: C_NONE,
    to2: C_NONE,
    type_: 0,
    size: 0,
    param: 0,
    flag: 0,
}]

export function is_atomic_inst(as: obj::As) -> boolean {
    let (_, ok) = atomic_inst[as]
    return ok
}

// pc_align_pad_length returns the number of bytes required to align pc to alignedValue,
// reporting an error if alignedValue is not a power of two or is out of range.
function pc_align_pad_length(mutable ctxt: &obj::Link, pc: int64, aligned_value: int64) -> integer {
    if not (aligned_value & (aligned_value - 1) == 0 and 8 <= aligned_value and aligned_value <= 2048) {
        ctxt.diag("alignment value of an instruction must be a power of two and in the range [8, 2048], got %d\n", aligned_value)
    }
    return (-pc & (aligned_value - 1)) as integer
}

let mutable oprange: [[Optab]; 823] = ([[Optab]; 823])::zero()

let mutable xcmp: [[boolean; 71]; 71] = ([[boolean; 71]; 71])::zero()

function span0(mutable ctxt: &obj::Link, mutable cursym: &obj::LSym, newprog: obj::ProgAlloc) {
    if ctxt.retpoline {
        ctxt.diag("-spectre=ret not supported on loong64")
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
        c.ctxt.diag("loong64 ops not initialized, call loong64.buildop first")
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
                when p.as is {
                    obj::APCALIGN => {
                        let aligned_value = p.from.offset
                        m = pc_align_pad_length(ctxt, pc, aligned_value)
                        if aligned_value as int16 > cursym.align {
                            cursym.align = aligned_value as int16
                        }
                        break
                    }
                    obj::ANOP | obj::AFUNCDATA | obj::APCDATA => {
                        p = p.link
                        continue
                    }
                    _ => {
                        c.ctxt.diag("zero-width instruction\n%v", p)
                    }
                }
            }
            pc += m as int64
            p = p.link
        }
    }
    c.cursym.size = pc
    {
        p = c.cursym.func().text.link
        while p != nil {
            {
                let mutable q = p.to.target()
                if q != nil and q.pc < p.pc {
                    q.mark |= BRANCH_LOOP_HEAD
                }
            }
            p = p.link
        }
    }
    loop {
        let mutable rescan = false
        pc = 0
        let mutable prev = c.cursym.func().text
        {
            p = prev.link
            while p != nil {
                p.pc = pc
                o = c.oplook(p)
                if p.mark & BRANCH_LOOP_HEAD != 0 and pc & (LOOP_ALIGN - 1) != 0 and not (prev.as == obj::APCALIGN and prev.from.offset >= LOOP_ALIGN) {
                    let mutable q = c.newprog()
                    prev.link = q
                    q.link = p
                    q.pc = pc
                    q.as = obj::APCALIGN
                    q.from.type = obj::TYPE_CONST
                    q.from.offset = LOOP_ALIGN
                    pc += pc_align_pad_length(ctxt, pc, LOOP_ALIGN) as int64
                    p.pc = pc
                    rescan = true
                }
                if o.type_ == 6 and p.to.target() != nil {
                    let otxt = p.to.target().pc - pc
                    let mutable bound = (1 << (18 - 1)) as int64
                    when p.as is {
                        ABFPT | ABFPF => {
                            bound = (1 << (23 - 1)) as int64
                        }
                    }
                    if otxt < -bound or otxt >= bound {
                        let mutable q = c.newprog()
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
                        rescan = true
                    }
                }
                m = o.size as integer
                if m == 0 {
                    when p.as is {
                        obj::APCALIGN => {
                            let aligned_value = p.from.offset
                            m = pc_align_pad_length(ctxt, pc, aligned_value)
                            break
                        }
                        obj::ANOP | obj::AFUNCDATA | obj::APCDATA => {
                            (prev, p) = (p, p.link)
                            continue
                        }
                        _ => {
                            c.ctxt.diag("zero-width instruction\n%v", p)
                        }
                    }
                }
                pc += m as int64
                (prev, p) = (p, p.link)
            }
        }
        c.cursym.size = pc
        if not rescan {
            break
        }
    }
    pc += -pc & (FUNC_ALIGN - 1)
    c.cursym.size = pc
    c.cursym.grow(c.cursym.size)
    let mutable bp = c.cursym.p
    let mutable i: int32 = 0
    let out: [uint32; 6] = ([uint32; 6])::zero()
    {
        let mutable p = c.cursym.func().text.link
        while p != nil {
            c.pc = p.pc
            o = c.oplook(p)
            if o.size as integer > 4 * out.length() {
                log::fatalf("out array in span0 is too small, need at least %d for %v", o.size / 4, p)
            }
            if p.as == obj::APCALIGN {
                let aligned_value = p.from.offset
                let v = pc_align_pad_length(c.ctxt, p.pc, aligned_value)
                {
                    i = 0
                    while i < (v / 4) as int32 {
                        c.ctxt.arch.arch.byte_order.put_uint32(bp, op_12_irr(c.opirr(AAND), 0, 0, 0))
                        bp = bp[4..]
                        i += 1
                    }
                }
                p = p.link
                continue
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
    for jt in cursym.func().jump_tables {
        for (i, p) in jt.targets {
            jt.sym.write_addr(ctxt, (i as int64) * 8, 8, cursym, p.pc)
        }
    }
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

function (mutable c: &Ctxt0).aclass(mutable a: &obj::Addr) -> integer {
    when a.type is {
        obj::TYPE_NONE => {
            return C_NONE
        }
        obj::TYPE_REG => {
            return c.rclass(a.reg)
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
                    c.instoffset = (c.autosize as int64) + a.offset
                    if c.instoffset >= -BIG_12 and c.instoffset < BIG_12 {
                        return C_SAUTO
                    }
                    return C_LAUTO
                }
                obj::NAME_PARAM => {
                    if a.reg == REGSP {
                        a.reg = obj::REG_NONE
                    }
                    c.instoffset = (c.autosize as int64) + a.offset + c.ctxt.arch.arch.fixed_frame_size
                    if c.instoffset >= -BIG_12 and c.instoffset < BIG_12 {
                        return C_SAUTO
                    }
                    return C_LAUTO
                }
                obj::NAME_NONE => {
                    if a.index != 0 {
                        if a.offset != 0 {
                            return C_GOK
                        }
                        return C_ROFF
                    }
                    c.instoffset = a.offset
                    if c.instoffset == 0 {
                        return C_ZOREG
                    }
                    if c.instoffset >= -BIG_8 and c.instoffset < BIG_8 {
                        return C_SOREG_8
                    } else if c.instoffset >= -BIG_9 and c.instoffset < BIG_9 {
                        return C_SOREG_9
                    } else if c.instoffset >= -BIG_10 and c.instoffset < BIG_10 {
                        return C_SOREG_10
                    } else if c.instoffset >= -BIG_11 and c.instoffset < BIG_11 {
                        return C_SOREG_11
                    } else if c.instoffset >= -BIG_12 and c.instoffset < BIG_12 {
                        return C_SOREG_12
                    } else if c.instoffset >= -BIG_16 and c.instoffset < BIG_16 {
                        return C_SOREG_16
                    } else if c.instoffset >= -BIG_32 and c.instoffset < BIG_32 {
                        return C_LOREG_32
                    } else {
                        return C_LOREG_64
                    }
                }
                obj::NAME_GOTREF => {
                    return C_GOTADDR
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
                    if a.reg != 0 {
                        if -BIG_12 <= c.instoffset and c.instoffset <= BIG_12 {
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
                        c.ctxt.diag("taking address of TLS variable is not supported")
                    }
                    return C_EXTADDR
                }
                obj::NAME_AUTO => {
                    if a.reg == REGSP {
                        a.reg = obj::REG_NONE
                    }
                    c.instoffset = (c.autosize as int64) + a.offset
                    if c.instoffset >= -BIG_12 and c.instoffset < BIG_12 {
                        return C_SACON
                    }
                    return C_LACON
                }
                obj::NAME_PARAM => {
                    if a.reg == REGSP {
                        a.reg = obj::REG_NONE
                    }
                    c.instoffset = (c.autosize as int64) + a.offset + c.ctxt.arch.arch.fixed_frame_size
                    if c.instoffset >= -BIG_12 and c.instoffset < BIG_12 {
                        return C_SACON
                    }
                    return C_LACON
                }
                _ => {
                    return C_GOK
                }
            }
            if c.instoffset != c.instoffset as int32 as int64 {
                return dcon_class(c.instoffset)
            }
            if c.instoffset >= 0 {
                let sbits = bits::len64(c.instoffset as uint64)
                when {
                    sbits <= 8 => {
                        return C_ZCON + sbits
                    }
                    sbits <= 12 => {
                        if c.instoffset <= 0x7ff {
                            return C_US12_CON
                        }
                        return C_U12_CON
                    }
                    sbits <= 13 => {
                        if c.instoffset & 0xfff == 0 {
                            return C_U13_CON20_0
                        }
                        return C_U13_CON
                    }
                    sbits <= 15 => {
                        if c.instoffset & 0xfff == 0 {
                            return C_U15_CON20_0
                        }
                        return C_U15_CON
                    }
                }
            } else {
                let sbits = bits::len64((~c.instoffset) as uint64)
                when {
                    sbits < 5 => {
                        return C_S5_CON
                    }
                    sbits < 12 => {
                        return C_S12_CON
                    }
                    sbits < 13 => {
                        if c.instoffset & 0xfff == 0 {
                            return C_S13_CON20_0
                        }
                        return C_S13_CON
                    }
                }
            }
            if c.instoffset & 0xfff == 0 {
                return C_32_CON20_0
            }
            return C_32_CON
        }
        obj::TYPE_BRANCH => {
            return C_BRAN
        }
    }
    return C_GOK
}

export const ALL1 = 0

export const ALL0 = 1

export const ST1 = 2

export const ST0 = 3

// mask returns the mask of the specified bit field, which is used to help determine
// the data characteristics of the immediate value at the specified bit.
function mask(suf: int8, len: int8) -> (uint64, uint64) {
    if len == 12 {
        if suf == 0 {
            return (0xfff, 0x800)
        } else {
            return (0xfff0000000000000, 0x8000000000000000)
        }
    } else {
        if suf == 12 {
            return (0xfffff000, 0x80000000)
        } else {
            return (0xfffff00000000, 0x8000000000000)
        }
    }
}

// bit_field return a number represent status of val in bit field
// suf: The starting bit of the bit field
// len: The length of the bit field
function bit_field(val: int64, suf: int8, len: int8) -> int8 {
    let (mask1, mask2) = mask(suf, len)
    if (val as uint64) & mask1 == mask1 {
        return ALL1
    } else if (val as uint64) & mask1 == 0x0 {
        return ALL0
    } else if (val as uint64) & mask2 == mask2 {
        return ST1
    } else {
        return ST0
    }
}

// Loading an immediate value larger than 32 bits requires four instructions
// on loong64 (lu12i.w + ori + lu32i.d + lu52i.d), but in some special cases,
// we can use the sign extension and zero extension features of the instruction
// to fill in the high-order data (all 0 or all 1), which can save one to
// three instructions.
// | 63 ~ 52 | 51 ~ 32 | 31 ~ 12 | 11 ~ 0 |
// | lu52i.d | lu32i.d | lu12i.w |   ori  |
function dcon_class(offset: int64) -> integer {
    let tzb = bits::trailing_zeros64(offset as uint64)
    let hi12 = bit_field(offset, 52, 12)
    let hi20 = bit_field(offset, 32, 20)
    let lo20 = bit_field(offset, 12, 20)
    let lo12 = bit_field(offset, 0, 12)
    if tzb >= 52 {
        return C_DCON12_0
    }
    if tzb >= 32 {
        if ((hi20 == ALL1 or hi20 == ST1) and hi12 == ALL1) or ((hi20 == ALL0 or hi20 == ST0) and hi12 == ALL0) {
            return C_DCON20_S_0
        }
        return C_DCON32_0
    }
    if tzb >= 12 {
        if lo20 == ST1 or lo20 == ALL1 {
            if hi20 == ALL1 {
                return C_DCON12_20_S
            }
            if (hi20 == ST1 and hi12 == ALL1) or ((hi20 == ST0 or hi20 == ALL0) and hi12 == ALL0) {
                return C_DCON20_S_20
            }
            return C_DCON32_20
        }
        if hi20 == ALL0 {
            return C_DCON12_20_S
        }
        if (hi20 == ST0 and hi12 == ALL0) or ((hi20 == ST1 or hi20 == ALL1) and hi12 == ALL1) {
            return C_DCON20_S_20
        }
        return C_DCON32_20
    }
    if lo12 == ST1 or lo12 == ALL1 {
        if lo20 == ALL1 {
            if hi20 == ALL1 {
                return C_DCON12_12_S
            }
            if (hi20 == ST1 and hi12 == ALL1) or ((hi20 == ST0 or hi20 == ALL0) and hi12 == ALL0) {
                return C_DCON20_S_12_S
            }
            return C_DCON32_12_S
        }
        if lo20 == ST1 {
            if hi20 == ALL1 {
                return C_DCON12_32_S
            }
            if (hi20 == ST1 and hi12 == ALL1) or ((hi20 == ST0 or hi20 == ALL0) and hi12 == ALL0) {
                return C_DCON20_S_32
            }
            return C_DCON
        }
        if lo20 == ALL0 {
            if hi20 == ALL0 {
                return C_DCON12_12_U
            }
            if ((hi20 == ST1 or hi20 == ALL1) and hi12 == ALL1) or (hi20 == ST0 and hi12 == ALL0) {
                return C_DCON20_S_12_U
            }
            return C_DCON32_12_U
        }
        if hi20 == ALL0 {
            return C_DCON12_32_S
        }
        if ((hi20 == ST1 or hi20 == ALL1) and hi12 == ALL1) or (hi20 == ST0 and hi12 == ALL0) {
            return C_DCON20_S_32
        }
        return C_DCON
    }
    if lo20 == ALL0 {
        if hi20 == ALL0 {
            return C_DCON12_12_U
        }
        if ((hi20 == ST1 or hi20 == ALL1) and hi12 == ALL1) or (hi20 == ST0 and hi12 == ALL0) {
            return C_DCON20_S_12_U
        }
        return C_DCON32_12_U
    }
    if lo20 == ST1 or lo20 == ALL1 {
        if hi20 == ALL1 {
            return C_DCON12_32_S
        }
        if (hi20 == ST1 and hi12 == ALL1) or ((hi20 == ST0 or hi20 == ALL0) and hi12 == ALL0) {
            return C_DCON20_S_32
        }
        return C_DCON
    }
    if hi20 == ALL0 {
        return C_DCON12_32_S
    }
    if ((hi20 == ST1 or hi20 == ALL1) and hi12 == ALL1) or (hi20 == ST0 and hi12 == ALL0) {
        return C_DCON20_S_32
    }
    return C_DCON
}

// In Loong64，there are 8 CFRs, denoted as fcc0-fcc7.
// There are 4 FCSRs, denoted as fcsr0-fcsr3.
function (c: &Ctxt0).rclass(r: int16) -> integer {
    when {
        REG_R0 <= r and r <= REG_R31 => {
            return C_REG
        }
        REG_F0 <= r and r <= REG_F31 => {
            return C_FREG
        }
        REG_FCC0 <= r and r <= REG_FCC7 => {
            return C_FCCREG
        }
        REG_FCSR0 <= r and r <= REG_FCSR3 => {
            return C_FCSRREG
        }
        REG_V0 <= r and r <= REG_V31 => {
            return C_VREG
        }
        REG_X0 <= r and r <= REG_X31 => {
            return C_XREG
        }
        r >= REG_ARNG and r < REG_ELEM => {
            return C_ARNG
        }
        r >= REG_ELEM and r < REG_ELEM_END => {
            return C_ELEM
        }
    }
    return C_GOK
}

function oclass(a: &obj::Addr) -> integer {
    return (a.class as integer) - 1
}

function prasm(p: &obj::Prog) {
    fmt::printf("%v\n", p)
}

function (mutable c: &Ctxt0).oplook(mutable p: &obj::Prog) -> &Optab {
    if oprange[AOR & obj::A_MASK] == nil {
        c.ctxt.diag("loong64 ops not initialized, call loong64.buildop first")
    }
    let mutable rest_args_index = 0
    let rest_args_len = p.rest_args.length()
    if rest_args_len > 2 {
        c.ctxt.diag("too many RestArgs: got %v, maximum is 2\n", rest_args_len)
        return nil
    }
    let mutable rest_argsv: [integer; 2] = [C_NONE + 1, C_NONE + 1]
    for (i, ap) in p.rest_args {
        rest_argsv[i] = ap.addr.class as integer
        if rest_argsv[i] == 0 {
            rest_argsv[i] = c.aclass(&ap.addr) + 1
            ap.addr.class = rest_argsv[i] as int8
        }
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
    let mutable a4 = p.to.class as integer
    if a4 == 0 {
        a4 = c.aclass(&p.to) + 1
        p.to.class = a4 as int8
    }
    a4 -= 1
    let mutable a2 = C_NONE
    if p.reg != 0 {
        a2 = c.rclass(p.reg)
    } else if rest_args_len > 0 {
        a2 = rest_argsv[rest_args_index] - 1
        rest_args_index += 1
    }
    let mutable a5 = C_NONE
    if p.reg_to2 != 0 {
        a5 = C_REG
    }
    let mutable a3 = C_NONE
    if rest_args_len > 0 and rest_args_index < rest_args_len {
        a3 = rest_argsv[rest_args_index] - 1
        rest_args_index += 1
    }
    let mutable ops = oprange[p.as & obj::A_MASK]
    let c1 = &xcmp[a1]
    let c2 = &xcmp[a2]
    let c3 = &xcmp[a3]
    let c4 = &xcmp[a4]
    let c5 = &xcmp[a5]
    for i in 0..<ops.length() {
        let op = &ops[i]
        if c1[op.from1] and c2[op.reg] and c3[op.from3] and c4[op.to1] and c5[op.to2] {
            p.optab = (optab.capacity() - ops.capacity() + i + 1) as uint16
            return op
        }
    }
    c.ctxt.diag("illegal combination %v %v %v %v %v %v", p.as, d_rconv(a1), d_rconv(a2), d_rconv(a3), d_rconv(a4), d_rconv(a5))
    prasm(p)
    return &Optab {
        as: obj::AUNDEF,
        from1: C_NONE,
        reg: C_NONE,
        from3: C_NONE,
        to1: C_NONE,
        to2: C_NONE,
        type_: 49,
        size: 4,
        param: 0,
        flag: 0,
    }
}

function cmp(a: integer, b: integer) -> boolean {
    if a == b {
        return true
    }
    when a is {
        C_DCON => {
            return cmp(C_32_CON, b) or cmp(C_DCON12_20_S, b) or cmp(C_DCON32_12_S, b) or b == C_DCON12_0
        }
        C_32_CON => {
            return cmp(C_32_CON20_0, b) or cmp(C_U15_CON, b) or cmp(C_13_CON, b) or cmp(C_12_CON, b)
        }
        C_32_CON20_0 => {
            return b == C_U15_CON20_0 or b == C_U13_CON20_0 or b == C_S13_CON20_0 or b == C_ZCON
        }
        C_U15_CON => {
            return cmp(C_U12_CON, b) or b == C_U15_CON20_0 or b == C_U13_CON20_0 or b == C_U13_CON
        }
        C_13_CON => {
            return cmp(C_U13_CON, b) or cmp(C_S13_CON, b)
        }
        C_U13_CON => {
            return cmp(C_12_CON, b) or b == C_U13_CON20_0
        }
        C_S13_CON => {
            return cmp(C_12_CON, b) or b == C_S13_CON20_0
        }
        C_12_CON => {
            return cmp(C_U12_CON, b) or cmp(C_S12_CON, b)
        }
        C_UU12_CON => {
            return cmp(C_U12_CON, b)
        }
        C_U12_CON => {
            return cmp(C_U8_CON, b) or b == C_US12_CON
        }
        C_U8_CON => {
            return cmp(C_U7_CON, b)
        }
        C_U7_CON => {
            return cmp(C_U6_CON, b)
        }
        C_U6_CON => {
            return cmp(C_U5_CON, b)
        }
        C_U5_CON => {
            return cmp(C_U4_CON, b)
        }
        C_U4_CON => {
            return cmp(C_U3_CON, b)
        }
        C_U3_CON => {
            return cmp(C_U2_CON, b)
        }
        C_U2_CON => {
            return cmp(C_U1_CON, b)
        }
        C_U1_CON => {
            return cmp(C_ZCON, b)
        }
        C_US12_CON => {
            return cmp(C_S12_CON, b)
        }
        C_S12_CON => {
            return cmp(C_S5_CON, b) or cmp(C_U8_CON, b) or b == C_US12_CON
        }
        C_S5_CON => {
            return cmp(C_ZCON, b) or cmp(C_U4_CON, b)
        }
        C_DCON12_20_S => {
            if b == C_DCON20_S_20 or b == C_DCON12_12_S or b == C_DCON20_S_12_S or b == C_DCON12_12_U or b == C_DCON20_S_12_U or b == C_DCON20_S_0 {
                return true
            }
        }
        C_DCON32_12_S => {
            if b == C_DCON32_20 or b == C_DCON12_32_S or b == C_DCON20_S_32 or b == C_DCON32_12_U or b == C_DCON32_0 {
                return true
            }
        }
        C_LACON => {
            return b == C_SACON
        }
        C_LAUTO => {
            return b == C_SAUTO
        }
        C_REG => {
            return b == C_ZCON
        }
        C_LOREG_64 => {
            if b == C_ZOREG or b == C_SOREG_8 or b == C_SOREG_9 or b == C_SOREG_10 or b == C_SOREG_11 or b == C_SOREG_12 or b == C_SOREG_16 or b == C_LOREG_32 {
                return true
            }
        }
        C_LOREG_32 => {
            return cmp(C_SOREG_16, b)
        }
        C_SOREG_16 => {
            return cmp(C_SOREG_12, b)
        }
        C_SOREG_12 => {
            return cmp(C_SOREG_11, b)
        }
        C_SOREG_11 => {
            return cmp(C_SOREG_10, b)
        }
        C_SOREG_10 => {
            return cmp(C_SOREG_9, b)
        }
        C_SOREG_9 => {
            return cmp(C_SOREG_8, b)
        }
        C_SOREG_8 => {
            return b == C_ZOREG
        }
    }
    return false
}

function ocmp(p1: Optab, p2: Optab) -> integer {
    if p1.as != p2.as {
        return (p1.as as integer) - (p2.as as integer)
    }
    if p1.from1 != p2.from1 {
        return (p1.from1 as integer) - (p2.from1 as integer)
    }
    if p1.reg != p2.reg {
        return (p1.reg as integer) - (p2.reg as integer)
    }
    if p1.to1 != p2.to1 {
        return (p1.to1 as integer) - (p2.to1 as integer)
    }
    return 0
}

function opset(a: obj::As, b0: obj::As) {
    oprange[a & obj::A_MASK] = oprange[b0]
}

function buildop(mutable ctxt: &obj::Link) {
    if ctxt.diag_func == nil {
        ctxt.diag_func = function(format: string, args: [any]...) {
            log::printf(format, args...)
        }
    }
    if oprange[AOR & obj::A_MASK] != nil {
        return
    }
    for i in 0..<C_NCLASS {
        for j in 0..<C_NCLASS {
            if cmp(j, i) {
                xcmp[i][j] = true
            }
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
            let r0 = as & obj::A_MASK
            oprange[r0] = optab[start..<i + 1]
            when as is {
                AABSF => {
                    opset(AMOVFD, r0)
                    opset(AMOVDF, r0)
                    opset(AMOVWF, r0)
                    opset(AMOVFW, r0)
                    opset(AMOVWD, r0)
                    opset(AMOVDW, r0)
                    opset(AMOVVF, r0)
                    opset(AMOVVD, r0)
                    opset(AMOVFV, r0)
                    opset(AMOVDV, r0)
                    opset(AFFINTFW, r0)
                    opset(AFFINTFV, r0)
                    opset(AFFINTDW, r0)
                    opset(AFFINTDV, r0)
                    opset(AFTINTWF, r0)
                    opset(AFTINTWD, r0)
                    opset(AFTINTVF, r0)
                    opset(AFTINTVD, r0)
                    opset(AFRINTF, r0)
                    opset(AFRINTD, r0)
                    opset(ANEGF, r0)
                    opset(ANEGD, r0)
                    opset(AABSD, r0)
                    opset(ATRUNCDW, r0)
                    opset(ATRUNCFW, r0)
                    opset(ASQRTF, r0)
                    opset(ASQRTD, r0)
                    opset(AFCLASSF, r0)
                    opset(AFCLASSD, r0)
                    opset(AFLOGBF, r0)
                    opset(AFLOGBD, r0)
                    opset(ATRUNCDV, r0)
                    opset(ATRUNCFV, r0)
                    opset(AFTINTRPWF, r0)
                    opset(AFTINTRPWD, r0)
                    opset(AFTINTRPVF, r0)
                    opset(AFTINTRPVD, r0)
                    opset(AFTINTRMWF, r0)
                    opset(AFTINTRMWD, r0)
                    opset(AFTINTRMVF, r0)
                    opset(AFTINTRMVD, r0)
                    opset(AFTINTRZWF, r0)
                    opset(AFTINTRZWD, r0)
                    opset(AFTINTRZVF, r0)
                    opset(AFTINTRZVD, r0)
                    opset(AFTINTRNEWF, r0)
                    opset(AFTINTRNEWD, r0)
                    opset(AFTINTRNEVF, r0)
                    opset(AFTINTRNEVD, r0)
                }
                AADD => {
                    opset(AADDW, r0)
                    opset(ASGT, r0)
                    opset(ASGTU, r0)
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
                    opset(AFMINF, r0)
                    opset(AFMIND, r0)
                    opset(AFMAXF, r0)
                    opset(AFMAXD, r0)
                    opset(AFCOPYSGF, r0)
                    opset(AFCOPYSGD, r0)
                    opset(AFSCALEBF, r0)
                    opset(AFSCALEBD, r0)
                    opset(AFMAXAF, r0)
                    opset(AFMAXAD, r0)
                    opset(AFMINAF, r0)
                    opset(AFMINAD, r0)
                }
                AFMADDF => {
                    opset(AFMADDD, r0)
                    opset(AFMSUBF, r0)
                    opset(AFMSUBD, r0)
                    opset(AFNMADDF, r0)
                    opset(AFNMADDD, r0)
                    opset(AFNMSUBF, r0)
                    opset(AFNMSUBD, r0)
                }
                AAND => {
                    opset(AOR, r0)
                    opset(AXOR, r0)
                    opset(AORN, r0)
                    opset(AANDN, r0)
                }
                ABEQ => {
                    opset(ABNE, r0)
                    opset(ABLT, r0)
                    opset(ABGE, r0)
                    opset(ABGEU, r0)
                    opset(ABLTU, r0)
                }
                ABLEZ => {
                    opset(ABGEZ, r0)
                    opset(ABLTZ, r0)
                    opset(ABGTZ, r0)
                }
                AMOVB => {
                    opset(AMOVH, r0)
                }
                AMOVBU => {
                    opset(AMOVHU, r0)
                    opset(AMOVWU, r0)
                }
                AMOVWP => {
                    opset(AMOVVP, r0)
                    opset(ASC, r0)
                    opset(ASCW, r0)
                    opset(ASCV, r0)
                    opset(ALL, r0)
                    opset(ALLW, r0)
                    opset(ALLV, r0)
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
                ABSTRPICKW => {
                    opset(ABSTRPICKV, r0)
                    opset(ABSTRINSW, r0)
                    opset(ABSTRINSV, r0)
                }
                ASUB => {
                    opset(ASUBW, r0)
                    opset(ANOR, r0)
                    opset(ASUBV, r0)
                    opset(ASUBVU, r0)
                    opset(AMUL, r0)
                    opset(AMULW, r0)
                    opset(AMULH, r0)
                    opset(AMULHU, r0)
                    opset(AREM, r0)
                    opset(AREMW, r0)
                    opset(AREMU, r0)
                    opset(AREMWU, r0)
                    opset(ADIV, r0)
                    opset(ADIVW, r0)
                    opset(ADIVU, r0)
                    opset(ADIVWU, r0)
                    opset(AMULV, r0)
                    opset(AMULVU, r0)
                    opset(AMULHV, r0)
                    opset(AMULHVU, r0)
                    opset(AREMV, r0)
                    opset(AREMVU, r0)
                    opset(ADIVV, r0)
                    opset(ADIVVU, r0)
                    opset(AMULWVW, r0)
                    opset(AMULWVWU, r0)
                }
                ASYSCALL => {
                    opset(ADBAR, r0)
                    opset(ABREAK, r0)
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
                AALSLV => {
                    opset(AALSLW, r0)
                    opset(AALSLWU, r0)
                }
                ANEGW => {
                    opset(ANEGV, r0)
                }
                AMOVF => {
                    opset(AMOVD, r0)
                }
                AMOVW | AMOVV | ARFE | AJAL | AJMP | AVMOVQ | AXVMOVQ | AVSHUFB | AXVSHUFB | AWORD | APRELD | APRELDX | AFSEL | AADDV16 | ASCQ | obj::ANOP | obj::ATEXT | obj::AFUNCDATA | obj::APCALIGN | obj::APCDATA => {
                    break
                }
                ARDTIMELW => {
                    opset(ARDTIMEHW, r0)
                    opset(ARDTIMED, r0)
                }
                ACLOW => {
                    opset(ACLZW, r0)
                    opset(ACTOW, r0)
                    opset(ACTZW, r0)
                    opset(ACLOV, r0)
                    opset(ACLZV, r0)
                    opset(ACTOV, r0)
                    opset(ACTZV, r0)
                    opset(AREVB2_H, r0)
                    opset(AREVB4_H, r0)
                    opset(AREVB2_W, r0)
                    opset(AREVBV, r0)
                    opset(AREVH2_W, r0)
                    opset(AREVHV, r0)
                    opset(ABITREV4_B, r0)
                    opset(ABITREV8_B, r0)
                    opset(ABITREVW, r0)
                    opset(ABITREVV, r0)
                    opset(AEXTWB, r0)
                    opset(AEXTWH, r0)
                    opset(ACPUCFG, r0)
                }
                ATEQ => {
                    opset(ATNE, r0)
                }
                AMASKEQZ => {
                    opset(AMASKNEZ, r0)
                    opset(ACRCWBW, r0)
                    opset(ACRCWHW, r0)
                    opset(ACRCWWW, r0)
                    opset(ACRCWVW, r0)
                    opset(ACRCCWBW, r0)
                    opset(ACRCCWHW, r0)
                    opset(ACRCCWWW, r0)
                    opset(ACRCCWVW, r0)
                }
                ANOOP => {
                    opset(obj::AUNDEF, r0)
                }
                AAMSWAPW => {
                    for i in atomic_inst.keys() {
                        if i == AAMSWAPW {
                            continue
                        }
                        opset(i, r0)
                    }
                }
                ALLACQW => {
                    opset(ALLACQV, r0)
                }
                ASCRELW => {
                    opset(ASCRELV, r0)
                }
                AVSEQB => {
                    opset(AVSEQH, r0)
                    opset(AVSEQW, r0)
                    opset(AVSEQV, r0)
                    opset(AVSLTB, r0)
                    opset(AVSLTH, r0)
                    opset(AVSLTW, r0)
                    opset(AVSLTV, r0)
                }
                AXVSEQB => {
                    opset(AXVSEQH, r0)
                    opset(AXVSEQW, r0)
                    opset(AXVSEQV, r0)
                    opset(AXVSLTB, r0)
                    opset(AXVSLTH, r0)
                    opset(AXVSLTW, r0)
                    opset(AXVSLTV, r0)
                }
                AVSLTBU => {
                    opset(AVSLTHU, r0)
                    opset(AVSLTWU, r0)
                    opset(AVSLTVU, r0)
                }
                AXVSLTBU => {
                    opset(AXVSLTHU, r0)
                    opset(AXVSLTWU, r0)
                    opset(AXVSLTVU, r0)
                }
                AVANDB => {
                    opset(AVORB, r0)
                    opset(AVXORB, r0)
                    opset(AVNORB, r0)
                    opset(AVSHUF4_IB, r0)
                    opset(AVSHUF4_IH, r0)
                    opset(AVSHUF4_IW, r0)
                    opset(AVSHUF4_IV, r0)
                    opset(AVPERMIW, r0)
                    opset(AVEXTRINSB, r0)
                    opset(AVEXTRINSH, r0)
                    opset(AVEXTRINSW, r0)
                    opset(AVEXTRINSV, r0)
                }
                AXVANDB => {
                    opset(AXVORB, r0)
                    opset(AXVXORB, r0)
                    opset(AXVNORB, r0)
                    opset(AXVSHUF4_IB, r0)
                    opset(AXVSHUF4_IH, r0)
                    opset(AXVSHUF4_IW, r0)
                    opset(AXVSHUF4_IV, r0)
                    opset(AXVPERMIW, r0)
                    opset(AXVPERMIV, r0)
                    opset(AXVPERMIQ, r0)
                    opset(AXVEXTRINSB, r0)
                    opset(AXVEXTRINSH, r0)
                    opset(AXVEXTRINSW, r0)
                    opset(AXVEXTRINSV, r0)
                }
                AVADDB => {
                    opset(AVADDH, r0)
                    opset(AVADDW, r0)
                    opset(AVADDV, r0)
                    opset(AVADDQ, r0)
                    opset(AVSUBB, r0)
                    opset(AVSUBH, r0)
                    opset(AVSUBW, r0)
                    opset(AVSUBV, r0)
                    opset(AVSUBQ, r0)
                    opset(AVSADDB, r0)
                    opset(AVSADDH, r0)
                    opset(AVSADDW, r0)
                    opset(AVSADDV, r0)
                    opset(AVSSUBB, r0)
                    opset(AVSSUBH, r0)
                    opset(AVSSUBW, r0)
                    opset(AVSSUBV, r0)
                    opset(AVSADDBU, r0)
                    opset(AVSADDHU, r0)
                    opset(AVSADDWU, r0)
                    opset(AVSADDVU, r0)
                    opset(AVSSUBBU, r0)
                    opset(AVSSUBHU, r0)
                    opset(AVSSUBWU, r0)
                    opset(AVSSUBVU, r0)
                    opset(AVANDV, r0)
                    opset(AVORV, r0)
                    opset(AVXORV, r0)
                    opset(AVNORV, r0)
                    opset(AVANDNV, r0)
                    opset(AVORNV, r0)
                    opset(AVILVLB, r0)
                    opset(AVILVLH, r0)
                    opset(AVILVLW, r0)
                    opset(AVILVLV, r0)
                    opset(AVILVHB, r0)
                    opset(AVILVHH, r0)
                    opset(AVILVHW, r0)
                    opset(AVILVHV, r0)
                    opset(AVMULB, r0)
                    opset(AVMULH, r0)
                    opset(AVMULW, r0)
                    opset(AVMULV, r0)
                    opset(AVMUHB, r0)
                    opset(AVMUHH, r0)
                    opset(AVMUHW, r0)
                    opset(AVMUHV, r0)
                    opset(AVMUHBU, r0)
                    opset(AVMUHHU, r0)
                    opset(AVMUHWU, r0)
                    opset(AVMUHVU, r0)
                    opset(AVDIVB, r0)
                    opset(AVDIVH, r0)
                    opset(AVDIVW, r0)
                    opset(AVDIVV, r0)
                    opset(AVMODB, r0)
                    opset(AVMODH, r0)
                    opset(AVMODW, r0)
                    opset(AVMODV, r0)
                    opset(AVDIVBU, r0)
                    opset(AVDIVHU, r0)
                    opset(AVDIVWU, r0)
                    opset(AVDIVVU, r0)
                    opset(AVMODBU, r0)
                    opset(AVMODHU, r0)
                    opset(AVMODWU, r0)
                    opset(AVMODVU, r0)
                    opset(AVMULWEVHB, r0)
                    opset(AVMULWEVWH, r0)
                    opset(AVMULWEVVW, r0)
                    opset(AVMULWEVQV, r0)
                    opset(AVMULWODHB, r0)
                    opset(AVMULWODWH, r0)
                    opset(AVMULWODVW, r0)
                    opset(AVMULWODQV, r0)
                    opset(AVMULWEVHBU, r0)
                    opset(AVMULWEVWHU, r0)
                    opset(AVMULWEVVWU, r0)
                    opset(AVMULWEVQVU, r0)
                    opset(AVMULWODHBU, r0)
                    opset(AVMULWODWHU, r0)
                    opset(AVMULWODVWU, r0)
                    opset(AVMULWODQVU, r0)
                    opset(AVMULWEVHBUB, r0)
                    opset(AVMULWEVWHUH, r0)
                    opset(AVMULWEVVWUW, r0)
                    opset(AVMULWEVQVUV, r0)
                    opset(AVMULWODHBUB, r0)
                    opset(AVMULWODWHUH, r0)
                    opset(AVMULWODVWUW, r0)
                    opset(AVMULWODQVUV, r0)
                    opset(AVADDF, r0)
                    opset(AVADDD, r0)
                    opset(AVSUBF, r0)
                    opset(AVSUBD, r0)
                    opset(AVMULF, r0)
                    opset(AVMULD, r0)
                    opset(AVDIVF, r0)
                    opset(AVDIVD, r0)
                    opset(AVSHUFH, r0)
                    opset(AVSHUFW, r0)
                    opset(AVSHUFV, r0)
                    opset(AVADDWEVHB, r0)
                    opset(AVADDWEVWH, r0)
                    opset(AVADDWEVVW, r0)
                    opset(AVADDWEVQV, r0)
                    opset(AVSUBWEVHB, r0)
                    opset(AVSUBWEVWH, r0)
                    opset(AVSUBWEVVW, r0)
                    opset(AVSUBWEVQV, r0)
                    opset(AVADDWODHB, r0)
                    opset(AVADDWODWH, r0)
                    opset(AVADDWODVW, r0)
                    opset(AVADDWODQV, r0)
                    opset(AVSUBWODHB, r0)
                    opset(AVSUBWODWH, r0)
                    opset(AVSUBWODVW, r0)
                    opset(AVSUBWODQV, r0)
                    opset(AVADDWEVHBU, r0)
                    opset(AVADDWEVWHU, r0)
                    opset(AVADDWEVVWU, r0)
                    opset(AVADDWEVQVU, r0)
                    opset(AVSUBWEVHBU, r0)
                    opset(AVSUBWEVWHU, r0)
                    opset(AVSUBWEVVWU, r0)
                    opset(AVSUBWEVQVU, r0)
                    opset(AVADDWODHBU, r0)
                    opset(AVADDWODWHU, r0)
                    opset(AVADDWODVWU, r0)
                    opset(AVADDWODQVU, r0)
                    opset(AVSUBWODHBU, r0)
                    opset(AVSUBWODWHU, r0)
                    opset(AVSUBWODVWU, r0)
                    opset(AVSUBWODQVU, r0)
                    opset(AVMADDB, r0)
                    opset(AVMADDH, r0)
                    opset(AVMADDW, r0)
                    opset(AVMADDV, r0)
                    opset(AVMSUBB, r0)
                    opset(AVMSUBH, r0)
                    opset(AVMSUBW, r0)
                    opset(AVMSUBV, r0)
                    opset(AVMADDWEVHB, r0)
                    opset(AVMADDWEVWH, r0)
                    opset(AVMADDWEVVW, r0)
                    opset(AVMADDWEVQV, r0)
                    opset(AVMADDWODHB, r0)
                    opset(AVMADDWODWH, r0)
                    opset(AVMADDWODVW, r0)
                    opset(AVMADDWODQV, r0)
                    opset(AVMADDWEVHBU, r0)
                    opset(AVMADDWEVWHU, r0)
                    opset(AVMADDWEVVWU, r0)
                    opset(AVMADDWEVQVU, r0)
                    opset(AVMADDWODHBU, r0)
                    opset(AVMADDWODWHU, r0)
                    opset(AVMADDWODVWU, r0)
                    opset(AVMADDWODQVU, r0)
                    opset(AVMADDWEVHBUB, r0)
                    opset(AVMADDWEVWHUH, r0)
                    opset(AVMADDWEVVWUW, r0)
                    opset(AVMADDWEVQVUV, r0)
                    opset(AVMADDWODHBUB, r0)
                    opset(AVMADDWODWHUH, r0)
                    opset(AVMADDWODVWUW, r0)
                    opset(AVMADDWODQVUV, r0)
                }
                AXVADDB => {
                    opset(AXVADDH, r0)
                    opset(AXVADDW, r0)
                    opset(AXVADDV, r0)
                    opset(AXVADDQ, r0)
                    opset(AXVSUBB, r0)
                    opset(AXVSUBH, r0)
                    opset(AXVSUBW, r0)
                    opset(AXVSUBV, r0)
                    opset(AXVSUBQ, r0)
                    opset(AXVSADDB, r0)
                    opset(AXVSADDH, r0)
                    opset(AXVSADDW, r0)
                    opset(AXVSADDV, r0)
                    opset(AXVSSUBB, r0)
                    opset(AXVSSUBH, r0)
                    opset(AXVSSUBW, r0)
                    opset(AXVSSUBV, r0)
                    opset(AXVSADDBU, r0)
                    opset(AXVSADDHU, r0)
                    opset(AXVSADDWU, r0)
                    opset(AXVSADDVU, r0)
                    opset(AXVSSUBBU, r0)
                    opset(AXVSSUBHU, r0)
                    opset(AXVSSUBWU, r0)
                    opset(AXVSSUBVU, r0)
                    opset(AXVANDV, r0)
                    opset(AXVORV, r0)
                    opset(AXVXORV, r0)
                    opset(AXVNORV, r0)
                    opset(AXVANDNV, r0)
                    opset(AXVORNV, r0)
                    opset(AXVILVLB, r0)
                    opset(AXVILVLH, r0)
                    opset(AXVILVLW, r0)
                    opset(AXVILVLV, r0)
                    opset(AXVILVHB, r0)
                    opset(AXVILVHH, r0)
                    opset(AXVILVHW, r0)
                    opset(AXVILVHV, r0)
                    opset(AXVMULB, r0)
                    opset(AXVMULH, r0)
                    opset(AXVMULW, r0)
                    opset(AXVMULV, r0)
                    opset(AXVMUHB, r0)
                    opset(AXVMUHH, r0)
                    opset(AXVMUHW, r0)
                    opset(AXVMUHV, r0)
                    opset(AXVMUHBU, r0)
                    opset(AXVMUHHU, r0)
                    opset(AXVMUHWU, r0)
                    opset(AXVMUHVU, r0)
                    opset(AXVDIVB, r0)
                    opset(AXVDIVH, r0)
                    opset(AXVDIVW, r0)
                    opset(AXVDIVV, r0)
                    opset(AXVMODB, r0)
                    opset(AXVMODH, r0)
                    opset(AXVMODW, r0)
                    opset(AXVMODV, r0)
                    opset(AXVDIVBU, r0)
                    opset(AXVDIVHU, r0)
                    opset(AXVDIVWU, r0)
                    opset(AXVDIVVU, r0)
                    opset(AXVMODBU, r0)
                    opset(AXVMODHU, r0)
                    opset(AXVMODWU, r0)
                    opset(AXVMODVU, r0)
                    opset(AXVMULWEVHB, r0)
                    opset(AXVMULWEVWH, r0)
                    opset(AXVMULWEVVW, r0)
                    opset(AXVMULWEVQV, r0)
                    opset(AXVMULWODHB, r0)
                    opset(AXVMULWODWH, r0)
                    opset(AXVMULWODVW, r0)
                    opset(AXVMULWODQV, r0)
                    opset(AXVMULWEVHBU, r0)
                    opset(AXVMULWEVWHU, r0)
                    opset(AXVMULWEVVWU, r0)
                    opset(AXVMULWEVQVU, r0)
                    opset(AXVMULWODHBU, r0)
                    opset(AXVMULWODWHU, r0)
                    opset(AXVMULWODVWU, r0)
                    opset(AXVMULWODQVU, r0)
                    opset(AXVMULWEVHBUB, r0)
                    opset(AXVMULWEVWHUH, r0)
                    opset(AXVMULWEVVWUW, r0)
                    opset(AXVMULWEVQVUV, r0)
                    opset(AXVMULWODHBUB, r0)
                    opset(AXVMULWODWHUH, r0)
                    opset(AXVMULWODVWUW, r0)
                    opset(AXVMULWODQVUV, r0)
                    opset(AXVADDF, r0)
                    opset(AXVADDD, r0)
                    opset(AXVSUBF, r0)
                    opset(AXVSUBD, r0)
                    opset(AXVMULF, r0)
                    opset(AXVMULD, r0)
                    opset(AXVDIVF, r0)
                    opset(AXVDIVD, r0)
                    opset(AXVSHUFH, r0)
                    opset(AXVSHUFW, r0)
                    opset(AXVSHUFV, r0)
                    opset(AXVADDWEVHB, r0)
                    opset(AXVADDWEVWH, r0)
                    opset(AXVADDWEVVW, r0)
                    opset(AXVADDWEVQV, r0)
                    opset(AXVSUBWEVHB, r0)
                    opset(AXVSUBWEVWH, r0)
                    opset(AXVSUBWEVVW, r0)
                    opset(AXVSUBWEVQV, r0)
                    opset(AXVADDWODHB, r0)
                    opset(AXVADDWODWH, r0)
                    opset(AXVADDWODVW, r0)
                    opset(AXVADDWODQV, r0)
                    opset(AXVSUBWODHB, r0)
                    opset(AXVSUBWODWH, r0)
                    opset(AXVSUBWODVW, r0)
                    opset(AXVSUBWODQV, r0)
                    opset(AXVADDWEVHBU, r0)
                    opset(AXVADDWEVWHU, r0)
                    opset(AXVADDWEVVWU, r0)
                    opset(AXVADDWEVQVU, r0)
                    opset(AXVSUBWEVHBU, r0)
                    opset(AXVSUBWEVWHU, r0)
                    opset(AXVSUBWEVVWU, r0)
                    opset(AXVSUBWEVQVU, r0)
                    opset(AXVADDWODHBU, r0)
                    opset(AXVADDWODWHU, r0)
                    opset(AXVADDWODVWU, r0)
                    opset(AXVADDWODQVU, r0)
                    opset(AXVSUBWODHBU, r0)
                    opset(AXVSUBWODWHU, r0)
                    opset(AXVSUBWODVWU, r0)
                    opset(AXVSUBWODQVU, r0)
                    opset(AXVMADDB, r0)
                    opset(AXVMADDH, r0)
                    opset(AXVMADDW, r0)
                    opset(AXVMADDV, r0)
                    opset(AXVMSUBB, r0)
                    opset(AXVMSUBH, r0)
                    opset(AXVMSUBW, r0)
                    opset(AXVMSUBV, r0)
                    opset(AXVMADDWEVHB, r0)
                    opset(AXVMADDWEVWH, r0)
                    opset(AXVMADDWEVVW, r0)
                    opset(AXVMADDWEVQV, r0)
                    opset(AXVMADDWODHB, r0)
                    opset(AXVMADDWODWH, r0)
                    opset(AXVMADDWODVW, r0)
                    opset(AXVMADDWODQV, r0)
                    opset(AXVMADDWEVHBU, r0)
                    opset(AXVMADDWEVWHU, r0)
                    opset(AXVMADDWEVVWU, r0)
                    opset(AXVMADDWEVQVU, r0)
                    opset(AXVMADDWODHBU, r0)
                    opset(AXVMADDWODWHU, r0)
                    opset(AXVMADDWODVWU, r0)
                    opset(AXVMADDWODQVU, r0)
                    opset(AXVMADDWEVHBUB, r0)
                    opset(AXVMADDWEVWHUH, r0)
                    opset(AXVMADDWEVVWUW, r0)
                    opset(AXVMADDWEVQVUV, r0)
                    opset(AXVMADDWODHBUB, r0)
                    opset(AXVMADDWODWHUH, r0)
                    opset(AXVMADDWODVWUW, r0)
                    opset(AXVMADDWODQVUV, r0)
                }
                AVPCNTB => {
                    opset(AVPCNTH, r0)
                    opset(AVPCNTW, r0)
                    opset(AVPCNTV, r0)
                    opset(AVFSQRTF, r0)
                    opset(AVFSQRTD, r0)
                    opset(AVFRECIPF, r0)
                    opset(AVFRECIPD, r0)
                    opset(AVFRSQRTF, r0)
                    opset(AVFRSQRTD, r0)
                    opset(AVNEGB, r0)
                    opset(AVNEGH, r0)
                    opset(AVNEGW, r0)
                    opset(AVNEGV, r0)
                    opset(AVFRINTRNEF, r0)
                    opset(AVFRINTRNED, r0)
                    opset(AVFRINTRZF, r0)
                    opset(AVFRINTRZD, r0)
                    opset(AVFRINTRPF, r0)
                    opset(AVFRINTRPD, r0)
                    opset(AVFRINTRMF, r0)
                    opset(AVFRINTRMD, r0)
                    opset(AVFRINTF, r0)
                    opset(AVFRINTD, r0)
                    opset(AVFCLASSF, r0)
                    opset(AVFCLASSD, r0)
                }
                AXVPCNTB => {
                    opset(AXVPCNTH, r0)
                    opset(AXVPCNTW, r0)
                    opset(AXVPCNTV, r0)
                    opset(AXVFSQRTF, r0)
                    opset(AXVFSQRTD, r0)
                    opset(AXVFRECIPF, r0)
                    opset(AXVFRECIPD, r0)
                    opset(AXVFRSQRTF, r0)
                    opset(AXVFRSQRTD, r0)
                    opset(AXVNEGB, r0)
                    opset(AXVNEGH, r0)
                    opset(AXVNEGW, r0)
                    opset(AXVNEGV, r0)
                    opset(AXVFRINTRNEF, r0)
                    opset(AXVFRINTRNED, r0)
                    opset(AXVFRINTRZF, r0)
                    opset(AXVFRINTRZD, r0)
                    opset(AXVFRINTRPF, r0)
                    opset(AXVFRINTRPD, r0)
                    opset(AXVFRINTRMF, r0)
                    opset(AXVFRINTRMD, r0)
                    opset(AXVFRINTF, r0)
                    opset(AXVFRINTD, r0)
                    opset(AXVFCLASSF, r0)
                    opset(AXVFCLASSD, r0)
                }
                AVSLLB => {
                    opset(AVSRLB, r0)
                    opset(AVSRAB, r0)
                    opset(AVROTRB, r0)
                    opset(AVBITCLRB, r0)
                    opset(AVBITSETB, r0)
                    opset(AVBITREVB, r0)
                }
                AXVSLLB => {
                    opset(AXVSRLB, r0)
                    opset(AXVSRAB, r0)
                    opset(AXVROTRB, r0)
                    opset(AXVBITCLRB, r0)
                    opset(AXVBITSETB, r0)
                    opset(AXVBITREVB, r0)
                }
                AVSLLH => {
                    opset(AVSRLH, r0)
                    opset(AVSRAH, r0)
                    opset(AVROTRH, r0)
                    opset(AVBITCLRH, r0)
                    opset(AVBITSETH, r0)
                    opset(AVBITREVH, r0)
                }
                AXVSLLH => {
                    opset(AXVSRLH, r0)
                    opset(AXVSRAH, r0)
                    opset(AXVROTRH, r0)
                    opset(AXVBITCLRH, r0)
                    opset(AXVBITSETH, r0)
                    opset(AXVBITREVH, r0)
                }
                AVSLLW => {
                    opset(AVSRLW, r0)
                    opset(AVSRAW, r0)
                    opset(AVROTRW, r0)
                    opset(AVBITCLRW, r0)
                    opset(AVBITSETW, r0)
                    opset(AVBITREVW, r0)
                }
                AXVSLLW => {
                    opset(AXVSRLW, r0)
                    opset(AXVSRAW, r0)
                    opset(AXVROTRW, r0)
                    opset(AXVBITCLRW, r0)
                    opset(AXVBITSETW, r0)
                    opset(AXVBITREVW, r0)
                }
                AVSLLV => {
                    opset(AVSRLV, r0)
                    opset(AVSRAV, r0)
                    opset(AVROTRV, r0)
                    opset(AVBITCLRV, r0)
                    opset(AVBITSETV, r0)
                    opset(AVBITREVV, r0)
                }
                AXVSLLV => {
                    opset(AXVSRLV, r0)
                    opset(AXVSRAV, r0)
                    opset(AXVROTRV, r0)
                    opset(AXVBITCLRV, r0)
                    opset(AXVBITSETV, r0)
                    opset(AXVBITREVV, r0)
                }
                AVADDBU => {
                    opset(AVADDHU, r0)
                    opset(AVADDWU, r0)
                    opset(AVADDVU, r0)
                    opset(AVSUBBU, r0)
                    opset(AVSUBHU, r0)
                    opset(AVSUBWU, r0)
                    opset(AVSUBVU, r0)
                }
                AXVADDBU => {
                    opset(AXVADDHU, r0)
                    opset(AXVADDWU, r0)
                    opset(AXVADDVU, r0)
                    opset(AXVSUBBU, r0)
                    opset(AXVSUBHU, r0)
                    opset(AXVSUBWU, r0)
                    opset(AXVSUBVU, r0)
                }
                AVSETEQV => {
                    opset(AVSETNEV, r0)
                    opset(AVSETANYEQB, r0)
                    opset(AVSETANYEQH, r0)
                    opset(AVSETANYEQW, r0)
                    opset(AVSETANYEQV, r0)
                    opset(AVSETALLNEB, r0)
                    opset(AVSETALLNEH, r0)
                    opset(AVSETALLNEW, r0)
                    opset(AVSETALLNEV, r0)
                }
                AXVSETEQV => {
                    opset(AXVSETNEV, r0)
                    opset(AXVSETANYEQB, r0)
                    opset(AXVSETANYEQH, r0)
                    opset(AXVSETANYEQW, r0)
                    opset(AXVSETANYEQV, r0)
                    opset(AXVSETALLNEB, r0)
                    opset(AXVSETALLNEH, r0)
                    opset(AXVSETALLNEW, r0)
                    opset(AXVSETALLNEV, r0)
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

export function op_rrrr(op: uint32, r1: uint32, r2: uint32, r3: uint32, r4: uint32) -> uint32 {
    return op | ((r1 & 0x1F) << 15) | ((r2 & 0x1F) << 10) | ((r3 & 0x1F) << 5) | (r4 & 0x1F)
}

// r1 -> rk
// r2 -> rj
// r3 -> rd
export function op_rrr(op: uint32, r1: uint32, r2: uint32, r3: uint32) -> uint32 {
    return op | ((r1 & 0x1F) << 10) | ((r2 & 0x1F) << 5) | ((r3 & 0x1F) << 0)
}

// r2 -> rj
// r3 -> rd
export function op_rr(op: uint32, r2: uint32, r3: uint32) -> uint32 {
    return op | ((r2 & 0x1F) << 5) | ((r3 & 0x1F) << 0)
}

export function op_2_irrr(op: uint32, i: uint32, r2: uint32, r3: uint32, r4: uint32) -> uint32 {
    return op | ((i & 0x3) << 15) | ((r2 & 0x1F) << 10) | ((r3 & 0x1F) << 5) | ((r4 & 0x1F) << 0)
}

export function op_16_ir_5_i(op: uint32, i: uint32, r2: uint32) -> uint32 {
    return op | ((i & 0xFFFF) << 10) | ((r2 & 0x1F) << 5) | ((i >> 16) & 0x1F)
}

export function op_16_irr(op: uint32, i: uint32, r2: uint32, r3: uint32) -> uint32 {
    return op | ((i & 0xFFFF) << 10) | ((r2 & 0x1F) << 5) | ((r3 & 0x1F) << 0)
}

export function op_14_irr(op: uint32, i: uint32, r2: uint32, r3: uint32) -> uint32 {
    return op | ((i & 0x3FFF) << 10) | ((r2 & 0x1F) << 5) | ((r3 & 0x1F) << 0)
}

export function op_12_ir_5_i(op: uint32, i1: uint32, r2: uint32, i2: uint32) -> uint32 {
    return op | ((i1 & 0xFFF) << 10) | ((r2 & 0x1F) << 5) | ((i2 & 0x1F) << 0)
}

export function op_12_irr(op: uint32, i: uint32, r2: uint32, r3: uint32) -> uint32 {
    return op | ((i & 0xFFF) << 10) | ((r2 & 0x1F) << 5) | ((r3 & 0x1F) << 0)
}

export function op_11_irr(op: uint32, i: uint32, r2: uint32, r3: uint32) -> uint32 {
    return op | ((i & 0x7FF) << 10) | ((r2 & 0x1F) << 5) | ((r3 & 0x1F) << 0)
}

export function op_10_irr(op: uint32, i: uint32, r2: uint32, r3: uint32) -> uint32 {
    return op | ((i & 0x3FF) << 10) | ((r2 & 0x1F) << 5) | ((r3 & 0x1F) << 0)
}

export function op_9_irr(op: uint32, i: uint32, r2: uint32, r3: uint32) -> uint32 {
    return op | ((i & 0x1FF) << 10) | ((r2 & 0x1F) << 5) | ((r3 & 0x1F) << 0)
}

export function op_8_irr(op: uint32, i: uint32, r2: uint32, r3: uint32) -> uint32 {
    return op | ((i & 0xFF) << 10) | ((r2 & 0x1F) << 5) | ((r3 & 0x1F) << 0)
}

export function op_6_irr(op: uint32, i: uint32, r2: uint32, r3: uint32) -> uint32 {
    return op | ((i & 0x3F) << 10) | ((r2 & 0x1F) << 5) | ((r3 & 0x1F) << 0)
}

export function op_5_irr(op: uint32, i: uint32, r2: uint32, r3: uint32) -> uint32 {
    return op | ((i & 0x1F) << 10) | ((r2 & 0x1F) << 5) | ((r3 & 0x1F) << 0)
}

export function op_4_irr(op: uint32, i: uint32, r2: uint32, r3: uint32) -> uint32 {
    return op | ((i & 0xF) << 10) | ((r2 & 0x1F) << 5) | ((r3 & 0x1F) << 0)
}

export function op_3_irr(op: uint32, i: uint32, r2: uint32, r3: uint32) -> uint32 {
    return op | ((i & 0x7) << 10) | ((r2 & 0x1F) << 5) | ((r3 & 0x1F) << 0)
}

export function op_ir(op: uint32, i: uint32, r2: uint32) -> uint32 {
    return op | ((i & 0xFFFFF) << 5) | ((r2 & 0x1F) << 0)
}

export function op_15_i(op: uint32, i: uint32) -> uint32 {
    return op | ((i & 0x7FFF) << 0)
}

// i1 -> msb
// r2 -> rj
// i3 -> lsb
// r4 -> rd
export function op_irir(op: uint32, i1: uint32, r2: uint32, i3: uint32, r4: uint32) -> uint32 {
    return op | (i1 << 16) | ((r2 & 0x1F) << 5) | (i3 << 10) | ((r4 & 0x1F) << 0)
}

// Encoding for the 'b' or 'bl' instruction.
export function op_b_bl(op: uint32, i: uint32) -> uint32 {
    return op | ((i & 0xFFFF) << 10) | ((i >> 16) & 0x3FF)
}

function (mutable c: &Ctxt0).asmout(mutable p: &obj::Prog, o: &Optab, mutable out: [uint32]) {
    let mutable o1 = 0 as uint32
    let mutable o2 = 0 as uint32
    let mutable o3 = 0 as uint32
    let mutable o4 = 0 as uint32
    let mutable o5 = 0 as uint32
    let mutable o6 = 0 as uint32
    let add = AADDVU
    when o.type_ is {
        0 => {
            break
        }
        1 => {
            when p.as is {
                AMOVB => {
                    o1 = op_rr(c.oprr(AEXTWB), p.from.reg as uint32, p.to.reg as uint32)
                }
                AMOVH => {
                    o1 = op_rr(c.oprr(AEXTWH), p.from.reg as uint32, p.to.reg as uint32)
                }
                AMOVW => {
                    o1 = op_rrr(c.oprrr(ASLL), REGZERO as uint32, p.from.reg as uint32, p.to.reg as uint32)
                }
                AMOVV => {
                    o1 = op_rrr(c.oprrr(AOR), REGZERO as uint32, p.from.reg as uint32, p.to.reg as uint32)
                }
                AMOVBU => {
                    o1 = op_12_irr(c.opirr(AAND), 0xff as uint32, p.from.reg as uint32, p.to.reg as uint32)
                }
                AMOVHU => {
                    o1 = op_irir(c.opirir(ABSTRPICKV), 15, p.from.reg as uint32, 0, p.to.reg as uint32)
                }
                AMOVWU => {
                    o1 = op_irir(c.opirir(ABSTRPICKV), 31, p.from.reg as uint32, 0, p.to.reg as uint32)
                }
                AVMOVQ => {
                    o1 = op_6_irr(c.opirr(AVSLLV), 0 as uint32, p.from.reg as uint32, p.to.reg as uint32)
                }
                AXVMOVQ => {
                    o1 = op_6_irr(c.opirr(AXVSLLV), 0 as uint32, p.from.reg as uint32, p.to.reg as uint32)
                }
                _ => {
                    c.ctxt.diag("unexpected encoding\n%v", p)
                }
            }
        }
        2 => {
            let mutable r = p.reg as integer
            if p.as == ANEGW or p.as == ANEGV {
                r = REGZERO
            }
            if r == 0 {
                r = p.to.reg as integer
            }
            o1 = op_rrr(c.oprrr(p.as), p.from.reg as uint32, r as uint32, p.to.reg as uint32)
        }
        3 => {
            let v = c.regoff(&p.from)
            let mutable r = p.from.reg as integer
            if r == 0 {
                r = o.param as integer
            }
            let mutable a = add
            if o.from1 == C_12_CON and v > 0 {
                a = AOR
            }
            o1 = op_12_irr(c.opirr(a), v as uint32, r as uint32, p.to.reg as uint32)
        }
        4 => {
            let v = c.regoff(&p.from)
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            if p.as == AADDV16 {
                if v & 65535 != 0 {
                    c.ctxt.diag("%v: the constant must be a multiple of 65536.\n", p)
                }
                o1 = op_16_irr(c.opirr(p.as), (v >> 16) as uint32, r as uint32, p.to.reg as uint32)
            } else {
                o1 = op_12_irr(c.opirr(p.as), v as uint32, r as uint32, p.to.reg as uint32)
            }
        }
        5 => {
            let v = c.regoff(&p.from)
            o1 = op_15_i(c.opi(p.as), v as uint32)
        }
        6 => {
            let mutable v = 0 as int32
            if p.to.target() != nil {
                v = ((p.to.target().pc - p.pc) as int32) >> 2
            }
            let mutable as = p.as
            let mutable rd = p.reg
            let mutable rj = p.from.reg
            let mutable width = 16
            when as is {
                ABGTZ | ABLEZ => {
                    (rd, rj) = (rj, rd)
                }
                ABFPT | ABFPF => {
                    width = 21
                    if rj == 0 {
                        rj = REG_FCC0
                    }
                }
                ABEQ | ABNE => {
                    if rd == 0 or rd == REGZERO or rj == REGZERO {
                        width = 21
                        as = -as
                        if rj == 0 or rj == REGZERO {
                            rj = rd
                        }
                    }
                }
            }
            when width is {
                21 => {
                    if (v << 11) >> 11 != v {
                        c.ctxt.diag("21 bit-width, short branch too far\n%v", p)
                    }
                    o1 = op_16_ir_5_i(c.opirr(as), v as uint32, rj as uint32)
                }
                16 => {
                    if (v << 16) >> 16 != v {
                        c.ctxt.diag("16 bit-width, short branch too far\n%v", p)
                    }
                    o1 = op_16_irr(c.opirr(as), v as uint32, rj as uint32, rd as uint32)
                }
                _ => {
                    c.ctxt.diag("unexpected branch encoding\n%v", p)
                }
            }
        }
        7 => {
            let mutable r = p.to.reg as integer
            if r == 0 {
                r = o.param as integer
            }
            let v = c.regoff(&p.to)
            o1 = op_12_irr(c.opirr(p.as), v as uint32, r as uint32, p.from.reg as uint32)
        }
        8 => {
            let mutable r = p.from.reg as integer
            if r == 0 {
                r = o.param as integer
            }
            let v = c.regoff(&p.from)
            o1 = op_12_irr(c.opirr(-p.as), v as uint32, r as uint32, p.to.reg as uint32)
        }
        9 => {
            o1 = op_rr(c.oprr(p.as), p.from.reg as uint32, p.to.reg as uint32)
        }
        10 => {
            let v = c.regoff(&p.from)
            let mutable a = AOR
            if v < 0 {
                a = AADD
            }
            o1 = op_12_irr(c.opirr(a), v as uint32, 0 as uint32, REGTMP as uint32)
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            o2 = op_rrr(c.oprrr(p.as), REGTMP as uint32, r as uint32, p.to.reg as uint32)
        }
        11 => {
            let mutable v = 0 as int32
            if p.to.target() != nil {
                v = ((p.to.target().pc - p.pc) as int32) >> 2
                if v < -1 << 25 or v >= 1 << 25 {
                    c.ctxt.diag("branch too far \n%v", p)
                }
            }
            o1 = op_b_bl(c.opirr(p.as), v as uint32)
            if p.to.sym != nil {
                c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_CALLLOONG64, off: c.pc as int32, siz: 4, sym: p.to.sym, add: p.to.offset })
            }
        }
        13 => {
            let v = c.regoff(&p.from)
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            o1 = op_3_irr(c.opirr(p.as), v as uint32, r as uint32, p.to.reg as uint32)
        }
        14 => {
            let v = c.regoff(&p.from)
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            o1 = op_4_irr(c.opirr(p.as), v as uint32, r as uint32, p.to.reg as uint32)
        }
        15 => {
            let v = c.regoff(&p.from)
            let mutable r = p.reg as integer
            if r == 0 {
                r = REGZERO
            }
            if p.as == ATEQ {
                o1 = op_16_irr(c.opirr(ABNE), 2 as uint32, r as uint32, p.to.reg as uint32)
            } else {
                o1 = op_16_irr(c.opirr(ABEQ), 2 as uint32, r as uint32, p.to.reg as uint32)
            }
            o2 = op_15_i(c.opi(ABREAK), v as uint32)
        }
        16 => {
            let v = c.regoff(&p.from)
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            if v >= 32 and vshift(p.as) {
                o1 = op_16_irr(c.opirr(p.as), (v as uint32) & 0x3f, r as uint32, p.to.reg as uint32)
            } else {
                o1 = op_16_irr(c.opirr(p.as), (v as uint32) & 0x1f, r as uint32, p.to.reg as uint32)
            }
        }
        17 => {
            let rd = p.to.reg
            let mutable rj = p.reg
            if rj == obj::REG_NONE {
                rj = rd
            }
            let msb = p.from.offset
            let lsb = p.get_from3().offset
            let mutable b: uint32 = 0
            if p.as == ABSTRPICKW or p.as == ABSTRINSW {
                b = 32
            } else {
                b = 64
            }
            if lsb < 0 or lsb as uint32 >= b or msb < 0 or msb as uint32 >= b or lsb as uint32 > msb as uint32 {
                c.ctxt.diag("illegal bit number\n%v", p)
            }
            o1 = op_irir(c.opirir(p.as), msb as uint32, rj as uint32, lsb as uint32, rd as uint32)
        }
        18 => {
            let mutable r = p.reg as integer
            if r == 0 {
                r = o.param as integer
            }
            o1 = op_rrr(c.oprrr(p.as), 0 as uint32, p.to.reg as uint32, r as uint32)
            if p.as == obj::ACALL {
                c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_CALLIND, off: c.pc as int32 })
            }
        }
        19 => {
            let v = c.regoff(&p.from)
            o1 = op_ir(c.opir(ALU12_IW), (v >> 12) as uint32, p.to.reg as uint32)
            o2 = op_12_irr(c.opirr(AOR), v as uint32, p.to.reg as uint32, p.to.reg as uint32)
        }
        20 => {
            o1 = op_rrr(c.oprrr(p.as), p.to.index as uint32, p.to.reg as uint32, p.from.reg as uint32)
        }
        21 => {
            o1 = op_rrr(c.oprrr(-p.as), p.from.index as uint32, p.from.reg as uint32, p.to.reg as uint32)
        }
        22 => {
            let v = c.regoff(&p.from)
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            o1 = op_5_irr(c.opirr(p.as), v as uint32, r as uint32, p.to.reg as uint32)
        }
        23 => {
            let v = c.regoff(&p.from)
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            if p.as == AVSHUF4_IV or p.as == AXVSHUF4_IV {
                let operand = v as uint32
                c.checkoperand(p, operand, 15)
            }
            o1 = op_8_irr(c.opirr(p.as), v as uint32, r as uint32, p.to.reg as uint32)
        }
        24 => {
            let v = c.regoff(&p.from)
            o1 = op_ir(c.opir(ALU12_IW), (v >> 12) as uint32, REGTMP as uint32)
            o2 = op_12_irr(c.opirr(AOR), v as uint32, REGTMP as uint32, REGTMP as uint32)
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            o3 = op_rrr(c.oprrr(p.as), REGTMP as uint32, r as uint32, p.to.reg as uint32)
        }
        25 => {
            let v = c.regoff(&p.from)
            o1 = op_ir(c.opir(ALU12_IW), (v >> 12) as uint32, p.to.reg as uint32)
        }
        26 => {
            let v = c.regoff(&p.from)
            o1 = op_ir(c.opir(ALU12_IW), (v >> 12) as uint32, REGTMP as uint32)
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            o2 = op_rrr(c.oprrr(p.as), REGTMP as uint32, r as uint32, p.to.reg as uint32)
        }
        27 => {
            let v = c.regoff(&p.from)
            o1 = op_ir(c.opir(ALU12_IW), (v >> 12) as uint32, REGTMP as uint32)
            o2 = op_12_irr(c.opirr(AOR), v as uint32, REGTMP as uint32, REGTMP as uint32)
            let mutable r = p.from.reg as integer
            if r == 0 {
                r = o.param as integer
            }
            o3 = op_rrr(c.oprrr(add), REGTMP as uint32, r as uint32, p.to.reg as uint32)
        }
        28 => {
            let v = c.regoff(&p.from)
            let mutable r = p.from.reg as integer
            if r == 0 {
                r = o.param as integer
            }
            when o.size is {
                12 => {
                    o1 = op_ir(c.opir(ALU12_IW), ((v + (1 << 11)) >> 12) as uint32, REGTMP as uint32)
                    o2 = op_rrr(c.oprrr(add), r as uint32, REGTMP as uint32, REGTMP as uint32)
                    o3 = op_12_irr(c.opirr(-p.as), v as uint32, REGTMP as uint32, p.to.reg as uint32)
                }
                4 => {
                    o1 = op_12_irr(c.opirr(-p.as), v as uint32, r as uint32, p.to.reg as uint32)
                }
            }
        }
        29 => {
            let v = c.regoff(&p.to)
            let mutable r = p.to.reg as integer
            if r == 0 {
                r = o.param as integer
            }
            when o.size is {
                12 => {
                    o1 = op_ir(c.opir(ALU12_IW), ((v + (1 << 11)) >> 12) as uint32, REGTMP as uint32)
                    o2 = op_rrr(c.oprrr(add), r as uint32, REGTMP as uint32, REGTMP as uint32)
                    o3 = op_12_irr(c.opirr(p.as), v as uint32, REGTMP as uint32, p.from.reg as uint32)
                }
                4 => {
                    o1 = op_12_irr(c.opirr(p.as), v as uint32, r as uint32, p.from.reg as uint32)
                }
            }
        }
        30 => {
            let a = c.special_fp_mov_inst(p.as, oclass(&p.from), oclass(&p.to))
            o1 = op_rr(a, p.from.reg as uint32, p.to.reg as uint32)
        }
        31 => {
            let v = c.regoff(&p.from)
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            o1 = op_5_irr(c.opirr(p.as), v as uint32, r as uint32, p.to.reg as uint32)
        }
        32 => {
            let v = c.regoff(&p.from)
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            o1 = op_6_irr(c.opirr(p.as), v as uint32, r as uint32, p.to.reg as uint32)
        }
        33 => {
            let ca = p.from.reg as uint32
            let fk = p.reg as uint32
            let fd = p.to.reg as uint32
            let mutable fj = fd
            if p.rest_args.length() > 0 {
                fj = p.get_from3().reg as uint32
            }
            o1 = (0x340 << 18) | ((ca & 0x7) << 15) | ((fk & 0x1F) << 10) | ((fj & 0x1F) << 5) | (fd & 0x1F)
        }
        34 => {
            let v = c.regoff(&p.from)
            let mutable a = AADD
            if v > 0 {
                a = AOR
            }
            let a2 = c.special_fp_mov_inst(p.as, C_REG, oclass(&p.to))
            o1 = op_12_irr(c.opirr(a), v as uint32, 0 as uint32, REGTMP as uint32)
            o2 = op_rr(a2, REGTMP as uint32, p.to.reg as uint32)
        }
        35 => {
            let v = c.regoff(&p.to)
            let mutable r = p.to.reg as integer
            if r == 0 {
                r = o.param as integer
            }
            o1 = op_ir(c.opir(ALU12_IW), ((v + (1 << 11)) >> 12) as uint32, REGTMP as uint32)
            o2 = op_rrr(c.oprrr(add), r as uint32, REGTMP as uint32, REGTMP as uint32)
            o3 = op_12_irr(c.opirr(p.as), v as uint32, REGTMP as uint32, p.from.reg as uint32)
        }
        36 => {
            let v = c.regoff(&p.from)
            let mutable r = p.from.reg as integer
            if r == 0 {
                r = o.param as integer
            }
            o1 = op_ir(c.opir(ALU12_IW), ((v + (1 << 11)) >> 12) as uint32, REGTMP as uint32)
            o2 = op_rrr(c.oprrr(add), r as uint32, REGTMP as uint32, REGTMP as uint32)
            o3 = op_12_irr(c.opirr(-p.as), v as uint32, REGTMP as uint32, p.to.reg as uint32)
        }
        37 => {
            let mutable r = p.to.reg as integer
            if p.rest_args.length() > 0 {
                r = p.get_from3().reg as integer
            }
            o1 = op_rrrr(c.oprrrr(p.as), p.from.reg as uint32, p.reg as uint32, r as uint32, p.to.reg as uint32)
        }
        38 => {
            o1 = c.regoff(&p.from) as uint32
        }
        39 => {
            let (v, m) = c.special_lsx_mov_inst(p.as, p.from.reg, p.to.reg, false)
            if v == 0 {
                c.ctxt.diag("illegal arng type combination: %v\n", p)
            }
            let rj = (p.from.reg & EXT_REG_MASK) as uint32
            let rd = (p.to.reg & EXT_REG_MASK) as uint32
            let index = p.to.index as uint32
            c.checkindex(p, index, m)
            o1 = v | (index << 10) | (rj << 5) | rd
        }
        40 => {
            let (v, m) = c.special_lsx_mov_inst(p.as, p.from.reg, p.to.reg, false)
            if v == 0 {
                c.ctxt.diag("illegal arng type combination: %v\n", p)
            }
            let rj = (p.from.reg & EXT_REG_MASK) as uint32
            let rd = (p.to.reg & EXT_REG_MASK) as uint32
            let index = p.from.index as uint32
            c.checkindex(p, index, m)
            o1 = v | (index << 10) | (rj << 5) | rd
        }
        41 => {
            let (v, _) = c.special_lsx_mov_inst(p.as, p.from.reg, p.to.reg, false)
            if v == 0 {
                c.ctxt.diag("illegal arng type combination: %v\n", p)
            }
            let rj = (p.from.reg & EXT_REG_MASK) as uint32
            let rd = (p.to.reg & EXT_REG_MASK) as uint32
            o1 = v | (rj << 5) | rd
        }
        42 => {
            let (v, _) = c.special_lsx_mov_inst(p.as, p.from.reg, p.to.reg, true)
            if v == 0 {
                c.ctxt.diag("illegal arng type combination: %v\n", p)
            }
            let si = c.regoff(&p.from)
            let rj_1 = (p.from.reg & EXT_REG_MASK) as uint32
            let vd = (p.to.reg & EXT_REG_MASK) as uint32
            when v & 0xc00000 is {
                0x800000 => {
                    o1 = op_12_irr(v, si as uint32, rj_1, vd)
                }
                0x400000 => {
                    if si & 1 != 0 {
                        c.ctxt.diag("%v: offset must be a multiple of 2.\n", p)
                    }
                    o1 = op_11_irr(v, (si >> 1) as uint32, rj_1, vd)
                }
                0x0 => {
                    when v & 0x300000 is {
                        0x200000 => {
                            if si & 3 != 0 {
                                c.ctxt.diag("%v: offset must be a multiple of 4.\n", p)
                            }
                            o1 = op_10_irr(v, (si >> 2) as uint32, rj_1, vd)
                        }
                        0x100000 => {
                            if si & 7 != 0 {
                                c.ctxt.diag("%v: offset must be a multiple of 8.\n", p)
                            }
                            o1 = op_9_irr(v, (si >> 3) as uint32, rj_1, vd)
                        }
                    }
                }
            }
        }
        45 => {
            o1 = op_rrr(c.oprrr(p.as), p.reg as uint32, p.to.reg as uint32, p.from.reg as uint32)
        }
        46 => {
            let mutable rj = p.from.reg as uint32
            let mutable rd = p.to.reg as uint32
            when p.as is {
                ASCRELW | ASCRELV => {
                    rj = p.to.reg as uint32
                    rd = p.from.reg as uint32
                }
            }
            o1 = op_rr(c.oprr(p.as), rj, rd)
        }
        47 => {
            let offs = c.regoff(&p.from)
            let hint = p.get_from3().offset
            o1 = op_12_ir_5_i(c.opiir(p.as), offs as uint32, p.from.reg as uint32, hint as uint32)
        }
        48 => {
            let offs = c.regoff(&p.from)
            let hint = p.rest_args[1].addr.offset
            let n = p.get_from3().offset as uint64
            let addr_seq = (n >> 0) & 0x1
            let blk_size = (n >> 1) & 0x7ff
            let blk_nums = (n >> 12) & 0x1ff
            let stride = (n >> 21) & 0xffff
            if blk_size > 1024 {
                c.ctxt.diag("%v: block_size amount out of range[16, 1024]: %v\n", p, blk_size)
            }
            if blk_nums > 256 {
                c.ctxt.diag("%v: block_nums amount out of range[1, 256]: %v\n", p, blk_nums)
            }
            let mutable v = (offs as uint64) & 0xffff
            v += addr_seq << 16
            v += (blk_size / 16 - 1) << 20
            v += (blk_nums - 1) << 32
            v += stride << 44
            o1 = op_ir(c.opir(ALU12_IW), (v >> 12) as uint32, REGTMP as uint32)
            o2 = op_12_irr(c.opirr(AOR), v as uint32, REGTMP as uint32, REGTMP as uint32)
            o3 = op_ir(c.opir(ALU32_ID), (v >> 32) as uint32, REGTMP as uint32)
            o4 = op_12_irr(c.opirr(ALU52_ID), (v >> 52) as uint32, REGTMP as uint32, REGTMP as uint32)
            o5 = op_5_irr(c.opirr(p.as), REGTMP as uint32, p.from.reg as uint32, hint as uint32)
        }
        49 => {
            if p.as == ANOOP {
                o1 = op_12_irr(c.opirr(AAND), 0, 0, 0)
            } else {
                o1 = op_15_i(c.opi(ABREAK), 0)
            }
        }
        50 => {
            o1 = op_ir(c.opir(APCALAU12_I), 0 as uint32, REGTMP as uint32)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_LOONG64_ADDR_HI, off: c.pc as int32, siz: 4, sym: p.to.sym, add: p.to.offset })
            o2 = op_12_irr(c.opirr(p.as), 0 as uint32, REGTMP as uint32, p.from.reg as uint32)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_LOONG64_ADDR_LO, off: (c.pc + 4) as int32, siz: 4, sym: p.to.sym, add: p.to.offset })
        }
        51 => {
            o1 = op_ir(c.opir(APCALAU12_I), 0 as uint32, REGTMP as uint32)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_LOONG64_ADDR_HI, off: c.pc as int32, siz: 4, sym: p.from.sym, add: p.from.offset })
            o2 = op_12_irr(c.opirr(-p.as), 0 as uint32, REGTMP as uint32, p.to.reg as uint32)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_LOONG64_ADDR_LO, off: (c.pc + 4) as int32, siz: 4, sym: p.from.sym, add: p.from.offset })
        }
        52 => {
            o1 = op_ir(c.opir(APCALAU12_I), 0 as uint32, p.to.reg as uint32)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_LOONG64_ADDR_HI, off: c.pc as int32, siz: 4, sym: p.from.sym, add: p.from.offset })
            o2 = op_12_irr(c.opirr(add), 0 as uint32, p.to.reg as uint32, p.to.reg as uint32)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_LOONG64_ADDR_LO, off: (c.pc + 4) as int32, siz: 4, sym: p.from.sym, add: p.from.offset })
        }
        53 => {
            o1 = op_ir(c.opir(ALU12_IW), 0 as uint32, REGTMP as uint32)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_LOONG64_TLS_LE_HI, off: c.pc as int32, siz: 4, sym: p.to.sym, add: p.to.offset })
            o2 = op_12_irr(c.opirr(AOR), 0 as uint32, REGTMP as uint32, REGTMP as uint32)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_LOONG64_TLS_LE_LO, off: (c.pc + 4) as int32, siz: 4, sym: p.to.sym, add: p.to.offset })
            o3 = op_rrr(c.oprrr(AADDV), REG_R2 as uint32, REGTMP as uint32, REGTMP as uint32)
            o4 = op_12_irr(c.opirr(p.as), 0 as uint32, REGTMP as uint32, p.from.reg as uint32)
        }
        54 => {
            o1 = op_ir(c.opir(ALU12_IW), 0 as uint32, REGTMP as uint32)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_LOONG64_TLS_LE_HI, off: c.pc as int32, siz: 4, sym: p.from.sym, add: p.from.offset })
            o2 = op_12_irr(c.opirr(AOR), 0 as uint32, REGTMP as uint32, REGTMP as uint32)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_LOONG64_TLS_LE_LO, off: (c.pc + 4) as int32, siz: 4, sym: p.from.sym, add: p.from.offset })
            o3 = op_rrr(c.oprrr(AADDV), REG_R2 as uint32, REGTMP as uint32, REGTMP as uint32)
            o4 = op_12_irr(c.opirr(-p.as), 0 as uint32, REGTMP as uint32, p.to.reg as uint32)
        }
        56 => {
            o1 = op_ir(c.opir(APCALAU12_I), 0 as uint32, REGTMP as uint32)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_LOONG64_TLS_IE_HI, off: c.pc as int32, siz: 4, sym: p.to.sym })
            o2 = op_12_irr(c.opirr(-p.as), 0 as uint32, REGTMP as uint32, REGTMP as uint32)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_LOONG64_TLS_IE_LO, off: (c.pc + 4) as int32, siz: 4, sym: p.to.sym })
            o3 = op_rrr(c.oprrr(AADDVU), REGTMP as uint32, REG_R2 as uint32, REGTMP as uint32)
            o4 = op_12_irr(c.opirr(p.as), 0 as uint32, REGTMP as uint32, p.from.reg as uint32)
        }
        57 => {
            o1 = op_ir(c.opir(APCALAU12_I), 0 as uint32, REGTMP as uint32)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_LOONG64_TLS_IE_HI, off: c.pc as int32, siz: 4, sym: p.from.sym })
            o2 = op_12_irr(c.opirr(-p.as), 0 as uint32, REGTMP as uint32, REGTMP as uint32)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_LOONG64_TLS_IE_LO, off: (c.pc + 4) as int32, siz: 4, sym: p.from.sym })
            o3 = op_rrr(c.oprrr(AADDVU), REGTMP as uint32, REG_R2 as uint32, REGTMP as uint32)
            o4 = op_12_irr(c.opirr(-p.as), 0 as uint32, REGTMP as uint32, p.to.reg as uint32)
        }
        59 => {
            let v = c.vregoff(&p.from)
            o1 = op_ir(c.opir(ALU12_IW), (v >> 12) as uint32, p.to.reg as uint32)
            o2 = op_12_irr(c.opirr(AOR), v as uint32, p.to.reg as uint32, p.to.reg as uint32)
            o3 = op_ir(c.opir(ALU32_ID), (v >> 32) as uint32, p.to.reg as uint32)
            o4 = op_12_irr(c.opirr(ALU52_ID), (v >> 52) as uint32, p.to.reg as uint32, p.to.reg as uint32)
        }
        60 => {
            let v = c.vregoff(&p.from)
            o1 = op_ir(c.opir(ALU12_IW), (v >> 12) as uint32, REGTMP as uint32)
            o2 = op_12_irr(c.opirr(AOR), v as uint32, REGTMP as uint32, REGTMP as uint32)
            o3 = op_ir(c.opir(ALU32_ID), (v >> 32) as uint32, REGTMP as uint32)
            o4 = op_12_irr(c.opirr(ALU52_ID), (v >> 52) as uint32, REGTMP as uint32, REGTMP as uint32)
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            o5 = op_rrr(c.oprrr(p.as), REGTMP as uint32, r as uint32, p.to.reg as uint32)
        }
        61 => {
            o1 = c.vregoff(&p.from) as uint32
            o2 = (c.vregoff(&p.from) >> 32) as uint32
        }
        62 => {
            o1 = op_rr(c.oprr(p.as), p.to.reg as uint32, p.reg_to2 as uint32)
        }
        64 => {
            let sa = p.from.offset - 1
            if sa < 0 or sa > 3 {
                c.ctxt.diag("%v: shift amount out of range[1, 4].\n", p)
            }
            let r = p.get_from3().reg
            o1 = op_2_irrr(c.opirrr(p.as), sa as uint32, r as uint32, p.reg as uint32, p.to.reg as uint32)
        }
        65 => {
            o1 = op_ir(c.opir(APCALAU12_I), 0 as uint32, p.to.reg as uint32)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_LOONG64_GOT_HI, off: c.pc as int32, siz: 4, sym: p.from.sym })
            o2 = op_12_irr(c.opirr(-p.as), 0 as uint32, p.to.reg as uint32, p.to.reg as uint32)
            c.cursym.add_rel(c.ctxt, obj::Reloc { type: objabi::R_LOONG64_GOT_LO, off: (c.pc + 4) as int32, siz: 4, sym: p.from.sym })
        }
        66 => {
            let rk = p.from.reg
            let rj = p.to.reg
            let rd = p.reg_to2
            if rd == rj or rd == rk {
                c.ctxt.diag("illegal register combination: %v\n", p)
            }
            o1 = op_rrr(atomic_inst[p.as], rk as uint32, rj as uint32, rd as uint32)
        }
        67 => {
            let v = c.vregoff(&p.from)
            o1 = op_12_irr(c.opirr(ALU52_ID), (v >> 52) as uint32, 0 as uint32, p.to.reg as uint32)
        }
        68 => {
            let v = c.vregoff(&p.from)
            let contype = c.aclass(&p.from)
            when contype is {
                C_DCON20_S_20 => {
                    o1 = op_ir(c.opir(ALU12_IW), (v >> 12) as uint32, p.to.reg as uint32)
                    o2 = op_ir(c.opir(ALU32_ID), (v >> 32) as uint32, p.to.reg as uint32)
                }
                C_DCON12_12_S => {
                    o1 = op_12_irr(c.opirr(AADDV), v as uint32, 0 as uint32, p.to.reg as uint32)
                    o2 = op_12_irr(c.opirr(ALU52_ID), (v >> 52) as uint32, p.to.reg as uint32, p.to.reg as uint32)
                }
                C_DCON20_S_12_S | C_DCON20_S_0 => {
                    o1 = op_12_irr(c.opirr(AADD), v as uint32, 0 as uint32, p.to.reg as uint32)
                    o2 = op_ir(c.opir(ALU32_ID), (v >> 32) as uint32, p.to.reg as uint32)
                }
                C_DCON12_12_U => {
                    o1 = op_12_irr(c.opirr(AOR), v as uint32, 0 as uint32, p.to.reg as uint32)
                    o2 = op_12_irr(c.opirr(ALU52_ID), (v >> 52) as uint32, p.to.reg as uint32, p.to.reg as uint32)
                }
                C_DCON20_S_12_U => {
                    o1 = op_12_irr(c.opirr(AOR), v as uint32, 0 as uint32, p.to.reg as uint32)
                    o2 = op_ir(c.opir(ALU32_ID), (v >> 32) as uint32, p.to.reg as uint32)
                }
                _ => {
                    o1 = op_ir(c.opir(ALU12_IW), (v >> 12) as uint32, p.to.reg as uint32)
                    o2 = op_12_irr(c.opirr(ALU52_ID), (v >> 52) as uint32, p.to.reg as uint32, p.to.reg as uint32)
                }
            }
        }
        69 => {
            let v = c.vregoff(&p.from)
            let contype = c.aclass(&p.from)
            when contype is {
                C_DCON32_20 => {
                    o1 = op_ir(c.opir(ALU12_IW), (v >> 12) as uint32, p.to.reg as uint32)
                    o2 = op_ir(c.opir(ALU32_ID), (v >> 32) as uint32, p.to.reg as uint32)
                    o3 = op_12_irr(c.opirr(ALU52_ID), (v >> 52) as uint32, p.to.reg as uint32, p.to.reg as uint32)
                }
                C_DCON12_32_S => {
                    o1 = op_ir(c.opir(ALU12_IW), (v >> 12) as uint32, p.to.reg as uint32)
                    o2 = op_12_irr(c.opirr(AOR), v as uint32, p.to.reg as uint32, p.to.reg as uint32)
                    o3 = op_12_irr(c.opirr(ALU52_ID), (v >> 52) as uint32, p.to.reg as uint32, p.to.reg as uint32)
                }
                C_DCON20_S_32 => {
                    o1 = op_ir(c.opir(ALU12_IW), (v >> 12) as uint32, p.to.reg as uint32)
                    o2 = op_12_irr(c.opirr(AOR), v as uint32, p.to.reg as uint32, p.to.reg as uint32)
                    o3 = op_ir(c.opir(ALU32_ID), (v >> 32) as uint32, p.to.reg as uint32)
                }
                C_DCON32_12_U => {
                    o1 = op_12_irr(c.opirr(AOR), v as uint32, 0 as uint32, p.to.reg as uint32)
                    o2 = op_ir(c.opir(ALU32_ID), (v >> 32) as uint32, p.to.reg as uint32)
                    o3 = op_12_irr(c.opirr(ALU52_ID), (v >> 52) as uint32, p.to.reg as uint32, p.to.reg as uint32)
                }
                _ => {
                    o1 = op_12_irr(c.opirr(AADD), v as uint32, 0 as uint32, p.to.reg as uint32)
                    o2 = op_ir(c.opir(ALU32_ID), (v >> 32) as uint32, p.to.reg as uint32)
                    o3 = op_12_irr(c.opirr(ALU52_ID), (v >> 52) as uint32, p.to.reg as uint32, p.to.reg as uint32)
                }
            }
        }
        70 => {
            let v = c.vregoff(&p.from)
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            o1 = op_12_irr(c.opirr(ALU52_ID), (v >> 52) as uint32, 0 as uint32, REGTMP as uint32)
            o2 = op_rrr(c.oprrr(p.as), REGTMP as uint32, r as uint32, p.to.reg as uint32)
        }
        71 => {
            let v = c.vregoff(&p.from)
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            let contype = c.aclass(&p.from)
            when contype is {
                C_DCON20_S_20 => {
                    o1 = op_ir(c.opir(ALU12_IW), (v >> 12) as uint32, REGTMP as uint32)
                    o2 = op_ir(c.opir(ALU32_ID), (v >> 32) as uint32, REGTMP as uint32)
                }
                C_DCON12_12_S => {
                    o1 = op_12_irr(c.opirr(AADDV), v as uint32, 0 as uint32, REGTMP as uint32)
                    o2 = op_12_irr(c.opirr(ALU52_ID), (v >> 52) as uint32, REGTMP as uint32, REGTMP as uint32)
                }
                C_DCON20_S_12_S | C_DCON20_S_0 => {
                    o1 = op_12_irr(c.opirr(AADD), v as uint32, 0 as uint32, REGTMP as uint32)
                    o2 = op_ir(c.opir(ALU32_ID), (v >> 32) as uint32, REGTMP as uint32)
                }
                C_DCON12_12_U => {
                    o1 = op_12_irr(c.opirr(AOR), v as uint32, 0 as uint32, REGTMP as uint32)
                    o2 = op_12_irr(c.opirr(ALU52_ID), (v >> 52) as uint32, REGTMP as uint32, REGTMP as uint32)
                }
                C_DCON20_S_12_U => {
                    o1 = op_12_irr(c.opirr(AOR), v as uint32, 0 as uint32, REGTMP as uint32)
                    o2 = op_ir(c.opir(ALU32_ID), (v >> 32) as uint32, REGTMP as uint32)
                }
                _ => {
                    o1 = op_ir(c.opir(ALU12_IW), (v >> 12) as uint32, REGTMP as uint32)
                    o2 = op_12_irr(c.opirr(ALU52_ID), (v >> 52) as uint32, REGTMP as uint32, REGTMP as uint32)
                }
            }
            o3 = op_rrr(c.oprrr(p.as), REGTMP as uint32, r as uint32, p.to.reg as uint32)
        }
        72 => {
            let v = c.vregoff(&p.from)
            let mutable r = p.reg as integer
            if r == 0 {
                r = p.to.reg as integer
            }
            let contype = c.aclass(&p.from)
            when contype is {
                C_DCON32_20 => {
                    o1 = op_ir(c.opir(ALU12_IW), (v >> 12) as uint32, REGTMP as uint32)
                    o2 = op_ir(c.opir(ALU32_ID), (v >> 32) as uint32, REGTMP as uint32)
                    o3 = op_12_irr(c.opirr(ALU52_ID), (v >> 52) as uint32, REGTMP as uint32, REGTMP as uint32)
                }
                C_DCON12_32_S => {
                    o1 = op_ir(c.opir(ALU12_IW), (v >> 12) as uint32, REGTMP as uint32)
                    o2 = op_12_irr(c.opirr(AOR), v as uint32, REGTMP as uint32, REGTMP as uint32)
                    o3 = op_12_irr(c.opirr(ALU52_ID), (v >> 52) as uint32, REGTMP as uint32, REGTMP as uint32)
                }
                C_DCON20_S_32 => {
                    o1 = op_ir(c.opir(ALU12_IW), (v >> 12) as uint32, REGTMP as uint32)
                    o2 = op_12_irr(c.opirr(AOR), v as uint32, REGTMP as uint32, REGTMP as uint32)
                    o3 = op_ir(c.opir(ALU32_ID), (v >> 32) as uint32, REGTMP as uint32)
                }
                C_DCON32_12_U => {
                    o1 = op_12_irr(c.opirr(AOR), v as uint32, 0 as uint32, REGTMP as uint32)
                    o2 = op_ir(c.opir(ALU32_ID), (v >> 32) as uint32, REGTMP as uint32)
                    o3 = op_12_irr(c.opirr(ALU52_ID), (v >> 52) as uint32, REGTMP as uint32, REGTMP as uint32)
                }
                _ => {
                    o1 = op_12_irr(c.opirr(AADD), v as uint32, 0 as uint32, REGTMP as uint32)
                    o2 = op_ir(c.opir(ALU32_ID), (v >> 32) as uint32, REGTMP as uint32)
                    o3 = op_12_irr(c.opirr(ALU52_ID), (v >> 52) as uint32, REGTMP as uint32, REGTMP as uint32)
                }
            }
            o4 = op_rrr(c.oprrr(p.as), REGTMP as uint32, r as uint32, p.to.reg as uint32)
        }
        73 => {
            let v = c.vregoff(&p.to)
            let r = p.to.reg
            if v & 3 != 0 {
                c.ctxt.diag("%v: offset must be a multiple of 4.\n", p)
            }
            when o.size is {
                4 => {
                    o1 = op_14_irr(c.opirr(p.as), (v >> 2) as uint32, r as uint32, p.from.reg as uint32)
                }
                12 => {
                    o1 = op_16_irr(c.opirr(AADDV16), (v >> 16) as uint32, REG_R0 as uint32, REGTMP as uint32)
                    o2 = op_rrr(c.oprrr(add), r as uint32, REGTMP as uint32, REGTMP as uint32)
                    o3 = op_14_irr(c.opirr(p.as), (v >> 2) as uint32, REGTMP as uint32, p.from.reg as uint32)
                }
                24 => {
                    o1 = op_ir(c.opir(ALU12_IW), (v >> 12) as uint32, REGTMP as uint32)
                    o2 = op_12_irr(c.opirr(AOR), v as uint32, REGTMP as uint32, REGTMP as uint32)
                    o3 = op_ir(c.opir(ALU32_ID), (v >> 32) as uint32, REGTMP as uint32)
                    o4 = op_12_irr(c.opirr(ALU52_ID), (v >> 52) as uint32, REGTMP as uint32, REGTMP as uint32)
                    o5 = op_rrr(c.oprrr(add), REGTMP as uint32, r as uint32, r as uint32)
                    o6 = op_14_irr(c.opirr(p.as), 0 as uint32, r as uint32, p.from.reg as uint32)
                }
            }
        }
        74 => {
            let v = c.vregoff(&p.from)
            let r = p.from.reg
            if v & 3 != 0 {
                c.ctxt.diag("%v: offset must be a multiple of 4.\n", p)
            }
            when o.size is {
                4 => {
                    o1 = op_14_irr(c.opirr(-p.as), (v >> 2) as uint32, r as uint32, p.to.reg as uint32)
                }
                12 => {
                    o1 = op_16_irr(c.opirr(AADDV16), (v >> 16) as uint32, REG_R0 as uint32, REGTMP as uint32)
                    o2 = op_rrr(c.oprrr(add), r as uint32, REGTMP as uint32, REGTMP as uint32)
                    o3 = op_14_irr(c.opirr(-p.as), (v >> 2) as uint32, REGTMP as uint32, p.to.reg as uint32)
                }
                24 => {
                    o1 = op_ir(c.opir(ALU12_IW), (v >> 12) as uint32, REGTMP as uint32)
                    o2 = op_12_irr(c.opirr(AOR), v as uint32, REGTMP as uint32, REGTMP as uint32)
                    o3 = op_ir(c.opir(ALU32_ID), (v >> 32) as uint32, REGTMP as uint32)
                    o4 = op_12_irr(c.opirr(ALU52_ID), (v >> 52) as uint32, REGTMP as uint32, REGTMP as uint32)
                    o5 = op_rrr(c.oprrr(add), REGTMP as uint32, r as uint32, r as uint32)
                    o6 = op_14_irr(c.opirr(p.as), 0 as uint32, r as uint32, p.to.reg as uint32)
                }
            }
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
    out[5] = o6
}

// Ctxt0.checkoperand checks if operand >= 0 && operand <= maxoperand
function (mutable c: &Ctxt0).checkoperand(p: &obj::Prog, operand: uint32, mask: uint32) {
    if operand & ~mask != 0 {
        c.ctxt.diag("operand out of range 0 to %d: %v", mask, p)
    }
}

// Ctxt0.checkindex checks if index >= 0 && index <= maxindex
function (mutable c: &Ctxt0).checkindex(p: &obj::Prog, index: uint32, mask: uint32) {
    if index & ~mask != 0 {
        c.ctxt.diag("register element index out of range 0 to %d: %v", mask, p)
    }
}

function (mutable c: &Ctxt0).vregoff(a: &obj::Addr) -> int64 {
    c.instoffset = 0
    c.aclass(a)
    return c.instoffset
}

function (mutable c: &Ctxt0).regoff(a: &obj::Addr) -> int32 {
    return c.vregoff(a) as int32
}

function (mutable c: &Ctxt0).oprrrr(a: obj::As) -> uint32 {
    let (op, ok) = oprrrr[a]
    if ok {
        return op
    }
    c.ctxt.diag("bad rrrr opcode %v", a)
    return 0
}

function (mutable c: &Ctxt0).oprrr(a: obj::As) -> uint32 {
    let (op, ok) = oprrr[a]
    if ok {
        return op
    }
    c.ctxt.diag("bad rrr opcode %v", a)
    return 0
}

function (mutable c: &Ctxt0).oprr(a: obj::As) -> uint32 {
    let (op, ok) = oprr[a]
    if ok {
        return op
    }
    c.ctxt.diag("bad rr opcode %v", a)
    return 0
}

function (mutable c: &Ctxt0).opi(a: obj::As) -> uint32 {
    let (op, ok) = opi[a]
    if ok {
        return op
    }
    c.ctxt.diag("bad i opcode %v", a)
    return 0
}

function (mutable c: &Ctxt0).opir(a: obj::As) -> uint32 {
    let (op, ok) = opir[a]
    if ok {
        return op
    }
    c.ctxt.diag("bad ir opcode %v", a)
    return 0
}

function (mutable c: &Ctxt0).opirr(a: obj::As) -> uint32 {
    let (op, ok) = opirr[a]
    if ok {
        return op
    }
    c.ctxt.diag("bad irr opcode %v", a)
    return 0
}

function (mutable c: &Ctxt0).opirrr(a: obj::As) -> uint32 {
    let (op, ok) = opirrr[a]
    if ok {
        return op
    }
    c.ctxt.diag("bad irrr opcode %v", a)
    return 0
}

function (mutable c: &Ctxt0).opirir(a: obj::As) -> uint32 {
    let (op, ok) = opirir[a]
    if ok {
        return op
    }
    c.ctxt.diag("bad irir opcode %v", a)
    return 0
}

function (mutable c: &Ctxt0).opiir(a: obj::As) -> uint32 {
    let (op, ok) = opiir[a]
    if ok {
        return op
    }
    c.ctxt.diag("bad iir opcode %v", a)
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
