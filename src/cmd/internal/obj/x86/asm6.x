// Inferno utils/6l/span.c
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/6l/span.c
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

// Translated from go1.27.5 src/cmd/internal/obj/x86/asm6.go
module x86

import cmd.internal.obj
import cmd.internal.objabi
import cmd.internal.sys
import encoding.binary
import fmt
import internal.buildcfg
import log
import strings

let mutable plan9privates: &obj::LSym

const LOOP_ALIGN = 16

const MAX_LOOP_PAD = 0

// BRANCH_BACKWARDS marks targets that are located behind.
// Used to express jumps to loop headers.
const BRANCH_BACKWARDS = 1

// BRANCH_SHORT marks branches those target is close,
// with offset is in -128..127 range.
const BRANCH_SHORT = 2

// BRANCH_LOOP_HEAD marks loop entry.
// Used to insert padding for misaligned loops.
const BRANCH_LOOP_HEAD = 4

// OpBytes holds optab encoding bytes.
// Each ytab reserves fixed amount of bytes in this array.
// The size should be the minimal number of bytes that
// are enough to hold biggest optab op lines.
type OpBytes = [uint8; 31]

export struct Optab {
    as: obj::As,
    ytab: [Ytab],
    prefix: uint8,
    op: OpBytes,
}

struct Movtab {
    as: obj::As,
    ft: uint8,
    f3t: uint8,
    tt: uint8,
    code: uint8,
    op: [uint8; 4],
}

export const YXXX = 0

export const YNONE = 1

export const YI0 = 2

export const YI1 = 3

export const YU2 = 4

export const YI8 = 5

export const YU8 = 6

export const YU7 = 7

export const YS32 = 8

export const YI32 = 9

export const YI64 = 10

export const YIAUTO = 11

export const YAL = 12

export const YCL = 13

export const YAX = 14

export const YCX = 15

export const YRB = 16

export const YRL = 17

export const YRL32 = 18

export const YRF = 19

export const YF0 = 20

export const YRX = 21

export const YMB = 22

export const YML = 23

export const YM = 24

export const YBR = 25

export const YCS = 26

export const YSS = 27

export const YDS = 28

export const YES = 29

export const YFS = 30

export const YGS = 31

export const YGDTR = 32

export const YIDTR = 33

export const YLDTR = 34

export const YMSW = 35

export const YTASK = 36

export const YCR0 = 37

export const YCR1 = 38

export const YCR2 = 39

export const YCR3 = 40

export const YCR4 = 41

export const YCR5 = 42

export const YCR6 = 43

export const YCR7 = 44

export const YCR8 = 45

export const YDR0 = 46

export const YDR1 = 47

export const YDR2 = 48

export const YDR3 = 49

export const YDR4 = 50

export const YDR5 = 51

export const YDR6 = 52

export const YDR7 = 53

export const YTR0 = 54

export const YTR1 = 55

export const YTR2 = 56

export const YTR3 = 57

export const YTR4 = 58

export const YTR5 = 59

export const YTR6 = 60

export const YTR7 = 61

export const YMR = 62

export const YMM = 63

export const YXR0 = 64

export const YXR_EVEX_MULTI4 = 65

export const YXR = 66

export const YXR_EVEX = 67

export const YXM = 68

export const YXM_EVEX = 69

export const YXVM = 70

export const YXVM_EVEX = 71

export const YYR_EVEX_MULTI4 = 72

export const YYR = 73

export const YYR_EVEX = 74

export const YYM = 75

export const YYM_EVEX = 76

export const YYVM = 77

export const YYVM_EVEX = 78

export const YZR_MULTI4 = 79

export const YZR = 80

export const YZM = 81

export const YZVM = 82

export const YK0 = 83

export const YKNOT0 = 84

export const YK = 85

export const YKM = 86

export const YTLS = 87

export const YTEXTSIZE = 88

export const YINDIR = 89

export const YMAX = 90

export const ZXXX = 0

export const ZLIT = 1

export const ZLITM_R = 2

export const ZLITR_M = 3

export const ZLIT_M_R = 4

export const Z_RP = 5

export const ZBR = 6

export const ZCALL = 7

export const ZCALLCON = 8

export const ZCALLDUFF = 9

export const ZCALLIND = 10

export const ZCALLINDREG = 11

export const ZIB_ = 12

export const ZIB_RP = 13

export const ZIBO_M = 14

export const ZIBO_M_XM = 15

export const ZIL_ = 16

export const ZIL_RP = 17

export const ZIQ_RP = 18

export const ZILO_M = 19

export const ZJMP = 20

export const ZJMPCON = 21

export const ZLOOP = 22

export const ZO_IW = 23

export const ZM_O = 24

export const ZM_R = 25

export const Z_M_R = 26

export const ZM2_R = 27

export const ZM_R_XM = 28

export const ZM_R_I_XM = 29

export const ZM_R_XM_NR = 30

export const ZR_M_XM_NR = 31

export const ZIBM_R = 32

export const ZIBR_M = 33

export const ZMB_R = 34

export const ZAUT_R = 35

export const ZO_M = 36

export const ZO_M64 = 37

export const ZPSEUDO = 38

export const ZR_M = 39

export const ZR_M_XM = 40

export const ZRP_ = 41

export const Z_IB = 42

export const Z_IL = 43

export const ZM_IBO = 44

export const ZM_ILO = 45

export const ZIB_RR = 46

export const ZIL_RR = 47

export const ZBYTE = 48

export const ZVEX_RM_V_R = 49

export const ZVEX_RM_V_RO = 50

export const ZVEX_R_V_RM = 51

export const ZVEX_I_RM_VO = 52

export const ZVEX_V_RM_R = 53

export const ZVEX_I_RM_R = 54

export const ZVEX_I_R_V = 55

export const ZVEX_I_RM_V_R = 56

export const ZVEX = 57

export const ZVEX_RM_R_VO = 58

export const ZVEX_I_R_RM = 59

export const ZVEX_HR_RM_V_R = 60

export const ZEVEX_FIRST = 61

export const ZEVEX_I_R_K_RM = 62

export const ZEVEX_I_R_RM = 63

export const ZEVEX_I_RM_K_R = 64

export const ZEVEX_I_RM_K_VO = 65

export const ZEVEX_I_RM_R = 66

export const ZEVEX_I_RM_V_K_R = 67

export const ZEVEX_I_RM_V_R = 68

export const ZEVEX_I_RM_VO = 69

export const ZEVEX_K_RMO = 70

export const ZEVEX_R_K_RM = 71

export const ZEVEX_R_V_K_RM = 72

export const ZEVEX_R_V_RM = 73

export const ZEVEX_RM_K_R = 74

export const ZEVEX_RM_V_K_R = 75

export const ZEVEX_RM_V_R = 76

export const ZEVEX_LAST = 77

export const ZMAX = 78

export const PX = 0

export const PX1 = 1

export const P32 = 0x32

export const PE = 0x66

export const PM = 0x0f

export const PQ = 0xff

export const PB = 0xfe

export const PF2 = 0xf2

export const PF3 = 0xf3

export const PEF3 = 0xf5

export const PQ3 = 0x67

export const PQ4 = 0x68

export const PQ4W = 0x69

export const PQ5 = 0x6a

export const PQ5W = 0x6b

export const PFW = 0xf4

export const PW = 0x48

export const PW8 = 0x90

export const PY = 0x80

export const PY1 = 0x81

export const PY3 = 0x83

export const PAVX = 0x84

export const RXR_EVEX = 1 << 4

export const RXW = 1 << 3

export const RXR = 1 << 2

export const RXX = 1 << 1

export const RXB = 1 << 0

// Using spare bit to make leading [E]VEX encoding byte different from
// 0x0f even if all other VEX fields are 0.
const AVX_ESCAPE = 1 << 6

// P field - 2 bits
const VEX66 = 1 << 0

const VEX_F3 = 2 << 0

const VEX_F2 = 3 << 0

// L field - 1 bit
const VEX_LZ = 0 << 2

const VEX_LIG = 0 << 2

const VEX128 = 0 << 2

const VEX256 = 1 << 2

// W field - 1 bit
const VEX_WIG = 0 << 7

const VEX_W0 = 0 << 7

const VEX_W1 = 1 << 7

// M field - 5 bits, but mostly reserved; we can store up to 3
const VEX0_F = 1 << 3

const VEX0_F38 = 2 << 3

const VEX0_F3_A = 3 << 3

let mutable ycover: [uint8; YMAX * YMAX]

let mutable reg: [integer; MAXREG]

let mutable regrex: [integer; MAXREG + 1]

let ynone: [Ytab] = [Ytab { zcase: ZLIT, zoffset: 1, args: ArgList::zero() }]

let ytext: [Ytab] = [Ytab { zcase: ZPSEUDO, zoffset: 0, args: ArgList { YMB, YTEXTSIZE } }, Ytab { zcase: ZPSEUDO, zoffset: 1, args: ArgList { YMB, YI32, YTEXTSIZE } }]

let ynop: [Ytab] = [
    Ytab { zcase: ZPSEUDO, zoffset: 0, args: ArgList::zero() },
    Ytab { zcase: ZPSEUDO, zoffset: 0, args: ArgList { YIAUTO } },
    Ytab { zcase: ZPSEUDO, zoffset: 0, args: ArgList { YML } },
    Ytab { zcase: ZPSEUDO, zoffset: 0, args: ArgList { YRF } },
    Ytab { zcase: ZPSEUDO, zoffset: 0, args: ArgList { YXR } },
    Ytab { zcase: ZPSEUDO, zoffset: 0, args: ArgList { YIAUTO } },
    Ytab { zcase: ZPSEUDO, zoffset: 0, args: ArgList { YML } },
    Ytab { zcase: ZPSEUDO, zoffset: 0, args: ArgList { YRF } },
    Ytab { zcase: ZPSEUDO, zoffset: 1, args: ArgList { YXR } }
]

let yfuncdata: [Ytab] = [Ytab { zcase: ZPSEUDO, zoffset: 0, args: ArgList { YI32, YM } }]

let ypcdata: [Ytab] = [Ytab { zcase: ZPSEUDO, zoffset: 0, args: ArgList { YI32, YI32 } }]

let yxorb: [Ytab] = [Ytab { zcase: ZIB_, zoffset: 1, args: ArgList { YI32, YAL } }, Ytab { zcase: ZIBO_M, zoffset: 2, args: ArgList { YI32, YMB } }, Ytab { zcase: ZR_M, zoffset: 1, args: ArgList { YRB, YMB } }, Ytab { zcase: ZM_R, zoffset: 1, args: ArgList { YMB, YRB } }]

let yaddl: [Ytab] = [
    Ytab { zcase: ZIBO_M, zoffset: 2, args: ArgList { YI8, YML } },
    Ytab { zcase: ZIL_, zoffset: 1, args: ArgList { YI32, YAX } },
    Ytab { zcase: ZILO_M, zoffset: 2, args: ArgList { YI32, YML } },
    Ytab { zcase: ZR_M, zoffset: 1, args: ArgList { YRL, YML } },
    Ytab { zcase: ZM_R, zoffset: 1, args: ArgList { YML, YRL } }
]

let yincl: [Ytab] = [Ytab { zcase: Z_RP, zoffset: 1, args: ArgList { YRL } }, Ytab { zcase: ZO_M, zoffset: 2, args: ArgList { YML } }]

let yincq: [Ytab] = [Ytab { zcase: ZO_M, zoffset: 2, args: ArgList { YML } }]

let ycmpb: [Ytab] = [Ytab { zcase: Z_IB, zoffset: 1, args: ArgList { YAL, YI32 } }, Ytab { zcase: ZM_IBO, zoffset: 2, args: ArgList { YMB, YI32 } }, Ytab { zcase: ZM_R, zoffset: 1, args: ArgList { YMB, YRB } }, Ytab { zcase: ZR_M, zoffset: 1, args: ArgList { YRB, YMB } }]

let ycmpl: [Ytab] = [
    Ytab { zcase: ZM_IBO, zoffset: 2, args: ArgList { YML, YI8 } },
    Ytab { zcase: Z_IL, zoffset: 1, args: ArgList { YAX, YI32 } },
    Ytab { zcase: ZM_ILO, zoffset: 2, args: ArgList { YML, YI32 } },
    Ytab { zcase: ZM_R, zoffset: 1, args: ArgList { YML, YRL } },
    Ytab { zcase: ZR_M, zoffset: 1, args: ArgList { YRL, YML } }
]

let yshb: [Ytab] = [Ytab { zcase: ZO_M, zoffset: 2, args: ArgList { YI1, YMB } }, Ytab { zcase: ZIBO_M, zoffset: 2, args: ArgList { YU8, YMB } }, Ytab { zcase: ZO_M, zoffset: 2, args: ArgList { YCX, YMB } }]

let yshl: [Ytab] = [Ytab { zcase: ZO_M, zoffset: 2, args: ArgList { YI1, YML } }, Ytab { zcase: ZIBO_M, zoffset: 2, args: ArgList { YU8, YML } }, Ytab { zcase: ZO_M, zoffset: 2, args: ArgList { YCL, YML } }, Ytab { zcase: ZO_M, zoffset: 2, args: ArgList { YCX, YML } }]

let ytestl: [Ytab] = [Ytab { zcase: ZIL_, zoffset: 1, args: ArgList { YI32, YAX } }, Ytab { zcase: ZILO_M, zoffset: 2, args: ArgList { YI32, YML } }, Ytab { zcase: ZR_M, zoffset: 1, args: ArgList { YRL, YML } }, Ytab { zcase: ZM_R, zoffset: 1, args: ArgList { YML, YRL } }]

let ymovb: [Ytab] = [Ytab { zcase: ZR_M, zoffset: 1, args: ArgList { YRB, YMB } }, Ytab { zcase: ZM_R, zoffset: 1, args: ArgList { YMB, YRB } }, Ytab { zcase: ZIB_RP, zoffset: 1, args: ArgList { YI32, YRB } }, Ytab { zcase: ZIBO_M, zoffset: 2, args: ArgList { YI32, YMB } }]

let ybtl: [Ytab] = [Ytab { zcase: ZIBO_M, zoffset: 2, args: ArgList { YI8, YML } }, Ytab { zcase: ZR_M, zoffset: 1, args: ArgList { YRL, YML } }]

let ymovw: [Ytab] = [
    Ytab { zcase: ZR_M, zoffset: 1, args: ArgList { YRL, YML } },
    Ytab { zcase: ZM_R, zoffset: 1, args: ArgList { YML, YRL } },
    Ytab { zcase: ZIL_RP, zoffset: 1, args: ArgList { YI32, YRL } },
    Ytab { zcase: ZILO_M, zoffset: 2, args: ArgList { YI32, YML } },
    Ytab { zcase: ZAUT_R, zoffset: 2, args: ArgList { YIAUTO, YRL } }
]

let ymovl: [Ytab] = [
    Ytab { zcase: ZR_M, zoffset: 1, args: ArgList { YRL, YML } },
    Ytab { zcase: ZM_R, zoffset: 1, args: ArgList { YML, YRL } },
    Ytab { zcase: ZIL_RP, zoffset: 1, args: ArgList { YI32, YRL } },
    Ytab { zcase: ZILO_M, zoffset: 2, args: ArgList { YI32, YML } },
    Ytab { zcase: ZM_R_XM, zoffset: 1, args: ArgList { YML, YMR } },
    Ytab { zcase: ZR_M_XM, zoffset: 1, args: ArgList { YMR, YML } },
    Ytab { zcase: ZM_R_XM, zoffset: 2, args: ArgList { YML, YXR } },
    Ytab { zcase: ZR_M_XM, zoffset: 2, args: ArgList { YXR, YML } },
    Ytab { zcase: ZAUT_R, zoffset: 2, args: ArgList { YIAUTO, YRL } }
]

let yret: [Ytab] = [Ytab { zcase: ZO_IW, zoffset: 1, args: ArgList::zero() }, Ytab { zcase: ZO_IW, zoffset: 1, args: ArgList { YI32 } }]

let ymovq: [Ytab] = [
    Ytab { zcase: ZM_R_XM_NR, zoffset: 1, args: ArgList { YM, YMR } },
    Ytab { zcase: ZR_M_XM_NR, zoffset: 1, args: ArgList { YMR, YM } },
    Ytab { zcase: ZM_R_XM_NR, zoffset: 2, args: ArgList { YXR, YMR } },
    Ytab { zcase: ZM_R_XM_NR, zoffset: 2, args: ArgList { YXM, YXR } },
    Ytab { zcase: ZR_M_XM_NR, zoffset: 2, args: ArgList { YXR, YXM } },
    Ytab { zcase: ZR_M, zoffset: 1, args: ArgList { YRL, YML } },
    Ytab { zcase: ZM_R, zoffset: 1, args: ArgList { YML, YRL } },
    Ytab { zcase: ZIQ_RP, zoffset: 1, args: ArgList { YI64, YRL } },
    Ytab { zcase: ZILO_M, zoffset: 2, args: ArgList { YI32, YML } },
    Ytab { zcase: ZM_R_XM, zoffset: 1, args: ArgList { YMM, YMR } },
    Ytab { zcase: ZR_M_XM, zoffset: 1, args: ArgList { YMR, YMM } },
    Ytab { zcase: ZM_R_XM, zoffset: 2, args: ArgList { YML, YXR } },
    Ytab { zcase: ZR_M_XM, zoffset: 2, args: ArgList { YXR, YML } },
    Ytab { zcase: ZAUT_R, zoffset: 1, args: ArgList { YIAUTO, YRL } }
]

let ymovbe: [Ytab] = [Ytab { zcase: ZLITM_R, zoffset: 3, args: ArgList { YM, YRL } }, Ytab { zcase: ZLITR_M, zoffset: 3, args: ArgList { YRL, YM } }]

let ym_rl: [Ytab] = [Ytab { zcase: ZM_R, zoffset: 1, args: ArgList { YM, YRL } }]

let yrl_m: [Ytab] = [Ytab { zcase: ZR_M, zoffset: 1, args: ArgList { YRL, YM } }]

let ymb_rl: [Ytab] = [Ytab { zcase: ZMB_R, zoffset: 1, args: ArgList { YMB, YRL } }]

let yml_rl: [Ytab] = [Ytab { zcase: ZM_R, zoffset: 1, args: ArgList { YML, YRL } }]

let yrl_ml: [Ytab] = [Ytab { zcase: ZR_M, zoffset: 1, args: ArgList { YRL, YML } }]

let yml_mb: [Ytab] = [Ytab { zcase: ZR_M, zoffset: 1, args: ArgList { YRB, YMB } }, Ytab { zcase: ZM_R, zoffset: 1, args: ArgList { YMB, YRB } }]

let yrb_mb: [Ytab] = [Ytab { zcase: ZR_M, zoffset: 1, args: ArgList { YRB, YMB } }]

let yxchg: [Ytab] = [Ytab { zcase: Z_RP, zoffset: 1, args: ArgList { YAX, YRL } }, Ytab { zcase: ZRP_, zoffset: 1, args: ArgList { YRL, YAX } }, Ytab { zcase: ZR_M, zoffset: 1, args: ArgList { YRL, YML } }, Ytab { zcase: ZM_R, zoffset: 1, args: ArgList { YML, YRL } }]

let ydivl: [Ytab] = [Ytab { zcase: ZM_O, zoffset: 2, args: ArgList { YML } }]

let ydivb: [Ytab] = [Ytab { zcase: ZM_O, zoffset: 2, args: ArgList { YMB } }]

let yimul: [Ytab] = [Ytab { zcase: ZM_O, zoffset: 2, args: ArgList { YML } }, Ytab { zcase: ZIB_RR, zoffset: 1, args: ArgList { YI8, YRL } }, Ytab { zcase: ZIL_RR, zoffset: 1, args: ArgList { YI32, YRL } }, Ytab { zcase: ZM_R, zoffset: 2, args: ArgList { YML, YRL } }]

let yimul3: [Ytab] = [Ytab { zcase: ZIBM_R, zoffset: 2, args: ArgList { YI8, YML, YRL } }, Ytab { zcase: ZIBM_R, zoffset: 2, args: ArgList { YI32, YML, YRL } }]

let ybyte: [Ytab] = [Ytab { zcase: ZBYTE, zoffset: 1, args: ArgList { YI64 } }]

let yin: [Ytab] = [Ytab { zcase: ZIB_, zoffset: 1, args: ArgList { YI32 } }, Ytab { zcase: ZLIT, zoffset: 1, args: ArgList::zero() }]

let yint: [Ytab] = [Ytab { zcase: ZIB_, zoffset: 1, args: ArgList { YI32 } }]

let ypushl: [Ytab] = [Ytab { zcase: ZRP_, zoffset: 1, args: ArgList { YRL } }, Ytab { zcase: ZM_O, zoffset: 2, args: ArgList { YM } }, Ytab { zcase: ZIB_, zoffset: 1, args: ArgList { YI8 } }, Ytab { zcase: ZIL_, zoffset: 1, args: ArgList { YI32 } }]

let ypopl: [Ytab] = [Ytab { zcase: Z_RP, zoffset: 1, args: ArgList { YRL } }, Ytab { zcase: ZO_M, zoffset: 2, args: ArgList { YM } }]

let ywrfsbase: [Ytab] = [Ytab { zcase: ZM_O, zoffset: 2, args: ArgList { YRL } }]

let yrdrand: [Ytab] = [Ytab { zcase: ZO_M, zoffset: 2, args: ArgList { YRL } }]

let yclflush: [Ytab] = [Ytab { zcase: ZO_M, zoffset: 2, args: ArgList { YM } }]

let ybswap: [Ytab] = [Ytab { zcase: Z_RP, zoffset: 2, args: ArgList { YRL } }]

let yscond: [Ytab] = [Ytab { zcase: ZO_M, zoffset: 2, args: ArgList { YMB } }]

let yjcond: [Ytab] = [Ytab { zcase: ZBR, zoffset: 0, args: ArgList { YBR } }, Ytab { zcase: ZBR, zoffset: 0, args: ArgList { YI0, YBR } }, Ytab { zcase: ZBR, zoffset: 1, args: ArgList { YI1, YBR } }]

let yloop: [Ytab] = [Ytab { zcase: ZLOOP, zoffset: 1, args: ArgList { YBR } }]

let ycall: [Ytab] = [
    Ytab { zcase: ZCALLINDREG, zoffset: 0, args: ArgList { YML } },
    Ytab { zcase: ZCALLINDREG, zoffset: 2, args: ArgList { YRX, YRX } },
    Ytab { zcase: ZCALLIND, zoffset: 2, args: ArgList { YINDIR } },
    Ytab { zcase: ZCALL, zoffset: 0, args: ArgList { YBR } },
    Ytab { zcase: ZCALLCON, zoffset: 1, args: ArgList { YI32 } }
]

let yduff: [Ytab] = [Ytab { zcase: ZCALLDUFF, zoffset: 1, args: ArgList { YI32 } }]

let yjmp: [Ytab] = [Ytab { zcase: ZO_M64, zoffset: 2, args: ArgList { YML } }, Ytab { zcase: ZJMP, zoffset: 0, args: ArgList { YBR } }, Ytab { zcase: ZJMPCON, zoffset: 1, args: ArgList { YI32 } }]

let yfmvd: [Ytab] = [Ytab { zcase: ZM_O, zoffset: 2, args: ArgList { YM, YF0 } }, Ytab { zcase: ZO_M, zoffset: 2, args: ArgList { YF0, YM } }, Ytab { zcase: ZM_O, zoffset: 2, args: ArgList { YRF, YF0 } }, Ytab { zcase: ZO_M, zoffset: 2, args: ArgList { YF0, YRF } }]

let yfmvdp: [Ytab] = [Ytab { zcase: ZO_M, zoffset: 2, args: ArgList { YF0, YM } }, Ytab { zcase: ZO_M, zoffset: 2, args: ArgList { YF0, YRF } }]

let yfmvf: [Ytab] = [Ytab { zcase: ZM_O, zoffset: 2, args: ArgList { YM, YF0 } }, Ytab { zcase: ZO_M, zoffset: 2, args: ArgList { YF0, YM } }]

let yfmvx: [Ytab] = [Ytab { zcase: ZM_O, zoffset: 2, args: ArgList { YM, YF0 } }]

let yfmvp: [Ytab] = [Ytab { zcase: ZO_M, zoffset: 2, args: ArgList { YF0, YM } }]

let yfcmv: [Ytab] = [Ytab { zcase: ZM_O, zoffset: 2, args: ArgList { YRF, YF0 } }]

let yfadd: [Ytab] = [Ytab { zcase: ZM_O, zoffset: 2, args: ArgList { YM, YF0 } }, Ytab { zcase: ZM_O, zoffset: 2, args: ArgList { YRF, YF0 } }, Ytab { zcase: ZO_M, zoffset: 2, args: ArgList { YF0, YRF } }]

let yfxch: [Ytab] = [Ytab { zcase: ZO_M, zoffset: 2, args: ArgList { YF0, YRF } }, Ytab { zcase: ZM_O, zoffset: 2, args: ArgList { YRF, YF0 } }]

let ycompp: [Ytab] = [Ytab { zcase: ZO_M, zoffset: 2, args: ArgList { YF0, YRF } }]

let ystsw: [Ytab] = [Ytab { zcase: ZO_M, zoffset: 2, args: ArgList { YM } }, Ytab { zcase: ZLIT, zoffset: 1, args: ArgList { YAX } }]

let ysvrs_mo: [Ytab] = [Ytab { zcase: ZM_O, zoffset: 2, args: ArgList { YM } }]

// unaryDst version of "ysvrs_mo".
let ysvrs_om: [Ytab] = [Ytab { zcase: ZO_M, zoffset: 2, args: ArgList { YM } }]

let ymm: [Ytab] = [Ytab { zcase: ZM_R_XM, zoffset: 1, args: ArgList { YMM, YMR } }, Ytab { zcase: ZM_R_XM, zoffset: 2, args: ArgList { YXM, YXR } }]

let yxm: [Ytab] = [Ytab { zcase: ZM_R_XM, zoffset: 1, args: ArgList { YXM, YXR } }]

let yxm_q4: [Ytab] = [Ytab { zcase: ZM_R, zoffset: 1, args: ArgList { YXM, YXR } }]

let yxcvm1: [Ytab] = [Ytab { zcase: ZM_R_XM, zoffset: 2, args: ArgList { YXM, YXR } }, Ytab { zcase: ZM_R_XM, zoffset: 2, args: ArgList { YXM, YMR } }]

let yxcvm2: [Ytab] = [Ytab { zcase: ZM_R_XM, zoffset: 2, args: ArgList { YXM, YXR } }, Ytab { zcase: ZM_R_XM, zoffset: 2, args: ArgList { YMM, YXR } }]

let yxr: [Ytab] = [Ytab { zcase: ZM_R_XM, zoffset: 1, args: ArgList { YXR, YXR } }]

let yxr_ml: [Ytab] = [Ytab { zcase: ZR_M_XM, zoffset: 1, args: ArgList { YXR, YML } }]

let ymr: [Ytab] = [Ytab { zcase: ZM_R, zoffset: 1, args: ArgList { YMR, YMR } }]

let ymr_ml: [Ytab] = [Ytab { zcase: ZR_M_XM, zoffset: 1, args: ArgList { YMR, YML } }]

let yxcmpi: [Ytab] = [Ytab { zcase: ZM_R_I_XM, zoffset: 2, args: ArgList { YXM, YXR, YI8 } }]

let yxmov: [Ytab] = [Ytab { zcase: ZM_R_XM, zoffset: 1, args: ArgList { YXM, YXR } }, Ytab { zcase: ZR_M_XM, zoffset: 1, args: ArgList { YXR, YXM } }]

let yxcvfl: [Ytab] = [Ytab { zcase: ZM_R_XM, zoffset: 1, args: ArgList { YXM, YRL } }]

let yxcvlf: [Ytab] = [Ytab { zcase: ZM_R_XM, zoffset: 1, args: ArgList { YML, YXR } }]

let yxcvfq: [Ytab] = [Ytab { zcase: ZM_R_XM, zoffset: 2, args: ArgList { YXM, YRL } }]

let yxcvqf: [Ytab] = [Ytab { zcase: ZM_R_XM, zoffset: 2, args: ArgList { YML, YXR } }]

let yps: [Ytab] = [Ytab { zcase: ZM_R_XM, zoffset: 1, args: ArgList { YMM, YMR } }, Ytab { zcase: ZIBO_M_XM, zoffset: 2, args: ArgList { YI8, YMR } }, Ytab { zcase: ZM_R_XM, zoffset: 2, args: ArgList { YXM, YXR } }, Ytab { zcase: ZIBO_M_XM, zoffset: 3, args: ArgList { YI8, YXR } }]

let yxrrl: [Ytab] = [Ytab { zcase: ZM_R, zoffset: 1, args: ArgList { YXR, YRL } }]

let ymrxr: [Ytab] = [Ytab { zcase: ZM_R, zoffset: 1, args: ArgList { YMR, YXR } }, Ytab { zcase: ZM_R_XM, zoffset: 1, args: ArgList { YXM, YXR } }]

let ymshuf: [Ytab] = [Ytab { zcase: ZIBM_R, zoffset: 2, args: ArgList { YI8, YMM, YMR } }]

let ymshufb: [Ytab] = [Ytab { zcase: ZM2_R, zoffset: 2, args: ArgList { YXM, YXR } }]

// It should never have more than 1 entry,
// because some optab entries have opcode sequences that
// are longer than 2 bytes (zoffset=2 here),
// ROUNDPD and ROUNDPS and recently added BLENDPD,
// to name a few.
let yxshuf: [Ytab] = [Ytab { zcase: ZIBM_R, zoffset: 2, args: ArgList { YU8, YXM, YXR } }]

let yextrw: [Ytab] = [Ytab { zcase: ZIBM_R, zoffset: 2, args: ArgList { YU8, YXR, YRL } }, Ytab { zcase: ZIBR_M, zoffset: 2, args: ArgList { YU8, YXR, YML } }]

let yextr: [Ytab] = [Ytab { zcase: ZIBR_M, zoffset: 3, args: ArgList { YU8, YXR, YMM } }]

let yinsrw: [Ytab] = [Ytab { zcase: ZIBM_R, zoffset: 2, args: ArgList { YU8, YML, YXR } }]

let yinsr: [Ytab] = [Ytab { zcase: ZIBM_R, zoffset: 3, args: ArgList { YU8, YMM, YXR } }]

let ypsdq: [Ytab] = [Ytab { zcase: ZIBO_M, zoffset: 2, args: ArgList { YI8, YXR } }]

let ymskb: [Ytab] = [Ytab { zcase: ZM_R_XM, zoffset: 2, args: ArgList { YXR, YRL } }, Ytab { zcase: ZM_R_XM, zoffset: 1, args: ArgList { YMR, YRL } }]

let ycrc32l: [Ytab] = [Ytab { zcase: ZLITM_R, zoffset: 0, args: ArgList { YML, YRL } }]

let ycrc32b: [Ytab] = [Ytab { zcase: ZLITM_R, zoffset: 0, args: ArgList { YMB, YRL } }]

let yprefetch: [Ytab] = [Ytab { zcase: ZM_O, zoffset: 2, args: ArgList { YM } }]

let yaes: [Ytab] = [Ytab { zcase: ZLITM_R, zoffset: 2, args: ArgList { YXM, YXR } }]

let yxbegin: [Ytab] = [Ytab { zcase: ZJMP, zoffset: 1, args: ArgList { YBR } }]

let yxabort: [Ytab] = [Ytab { zcase: ZIB_, zoffset: 1, args: ArgList { YU8 } }]

let ylddqu: [Ytab] = [Ytab { zcase: ZM_R, zoffset: 1, args: ArgList { YM, YXR } }]

let ypalignr: [Ytab] = [Ytab { zcase: ZIBM_R, zoffset: 2, args: ArgList { YU8, YXM, YXR } }]

let ysha256rnds2: [Ytab] = [Ytab { zcase: ZLIT_M_R, zoffset: 0, args: ArgList { YXR0, YXM, YXR } }]

let yblendvpd: [Ytab] = [Ytab { zcase: Z_M_R, zoffset: 1, args: ArgList { YXR0, YXM, YXR } }]

let ymmxmm0f38: [Ytab] = [Ytab { zcase: ZLITM_R, zoffset: 3, args: ArgList { YMM, YMR } }, Ytab { zcase: ZLITM_R, zoffset: 5, args: ArgList { YXM, YXR } }]

let yextractps: [Ytab] = [Ytab { zcase: ZIBR_M, zoffset: 2, args: ArgList { YU2, YXR, YML } }]

let ysha1rnds4: [Ytab] = [Ytab { zcase: ZIBM_R, zoffset: 2, args: ArgList { YU2, YXM, YXR } }]

// You are doasm, holding in your hand a *obj.Prog with p.As set to, say,
// ACRC32, and p.From and p.To as operands (obj.Addr).  The linker scans optab
// to find the entry with the given p.As and then looks through the ytable for
// that instruction (the second field in the optab struct) for a line whose
// first two values match the Ytypes of the p.From and p.To operands.  The
// function oclass computes the specific Ytype of an operand and then the set
// of more general Ytypes that it satisfies is implied by the ycover table, set
// up in instinit.  For example, oclass distinguishes the constants 0 and 1
// from the more general 8-bit constants, but instinit says
// ycover[Yi0*Ymax+Ys32] = 1
// ycover[Yi1*Ymax+Ys32] = 1
// ycover[Yi8*Ymax+Ys32] = 1
// which means that Yi0, Yi1, and Yi8 all count as Ys32 (signed 32)
// if that's what an instruction can handle.
// In parallel with the scan through the ytable for the appropriate line, there
// is a z pointer that starts out pointing at the strange magic byte list in
// the Optab struct.  With each step past a non-matching ytable line, z
// advances by the 4th entry in the line.  When a matching line is found, that
// z pointer has the extra data to use in laying down the instruction bytes.
// The actual bytes laid down are a function of the 3rd entry in the line (that
// is, the Ztype) and the z bytes.
// For example, let's look at AADDL.  The optab line says:
// {AADDL, yaddl, Px, opBytes{0x83, 00, 0x05, 0x81, 00, 0x01, 0x03}},
// and yaddl says
// var yaddl = []ytab{
// {Yi8, Ynone, Yml, Zibo_m, 2},
// {Yi32, Ynone, Yax, Zil_, 1},
// {Yi32, Ynone, Yml, Zilo_m, 2},
// {Yrl, Ynone, Yml, Zr_m, 1},
// {Yml, Ynone, Yrl, Zm_r, 1},
// }
// so there are 5 possible types of ADDL instruction that can be laid down, and
// possible states used to lay them down (Ztype and z pointer, assuming z
// points at opBytes{0x83, 00, 0x05,0x81, 00, 0x01, 0x03}) are:
// Yi8, Yml -> Zibo_m, z (0x83, 00)
// Yi32, Yax -> Zil_, z+2 (0x05)
// Yi32, Yml -> Zilo_m, z+2+1 (0x81, 0x00)
// Yrl, Yml -> Zr_m, z+2+1+2 (0x01)
// Yml, Yrl -> Zm_r, z+2+1+2+1 (0x03)
// The Pconstant in the optab line controls the prefix bytes to emit.  That's
// relatively straightforward as this program goes.
// The switch on yt.zcase in doasm implements the various Z cases.  Zibo_m, for
// example, is an opcode byte (z[0]) then an asmando (which is some kind of
// encoded addressing mode for the Yml arg), and then a single immediate byte.
// Zilo_m is the same but a long (32-bit) immediate.
let mutable optab = ([Optab; 870]) { Optab { as: obj::AXXX, ytab: nil, prefix: 0, op: OpBytes::zero() }, Optab { as: AAAA, ytab: ynone, prefix: P32, op: OpBytes { 0x37 } }, Optab { as: AAAD, ytab: ynone, prefix: P32, op: OpBytes { 0xd5, 0x0a } }, Optab { as: AAAM, ytab: ynone, prefix: P32, op: OpBytes { 0xd4, 0x0a } }, Optab { as: AAAS, ytab: ynone, prefix: P32, op: OpBytes { 0x3f } }, Optab { as: AADCB, ytab: yxorb, prefix: PB, op: OpBytes { 0x14, 0x80, 0o2, 0x10, 0x12 } }, Optab { as: AADCL, ytab: yaddl, prefix: PX, op: OpBytes { 0x83, 0o2, 0x15, 0x81, 0o2, 0x11, 0x13 } }, Optab { as: AADCQ, ytab: yaddl, prefix: PW, op: OpBytes { 0x83, 0o2, 0x15, 0x81, 0o2, 0x11, 0x13 } }, Optab { as: AADCW, ytab: yaddl, prefix: PE, op: OpBytes { 0x83, 0o2, 0x15, 0x81, 0o2, 0x11, 0x13 } }, Optab { as: AADCXL, ytab: yml_rl, prefix: PQ4, op: OpBytes { 0xf6 } }, Optab { as: AADCXQ, ytab: yml_rl, prefix: PQ4W, op: OpBytes { 0xf6 } }, Optab { as: AADDB, ytab: yxorb, prefix: PB, op: OpBytes { 0x04, 0x80, 0o0, 0x00, 0x02 } }, Optab { as: AADDL, ytab: yaddl, prefix: PX, op: OpBytes { 0x83, 0o0, 0x05, 0x81, 0o0, 0x01, 0x03 } }, Optab { as: AADDPD, ytab: yxm, prefix: PQ, op: OpBytes { 0x58 } }, Optab { as: AADDPS, ytab: yxm, prefix: PM, op: OpBytes { 0x58 } }, Optab { as: AADDQ, ytab: yaddl, prefix: PW, op: OpBytes { 0x83, 0o0, 0x05, 0x81, 0o0, 0x01, 0x03 } }, Optab { as: AADDSD, ytab: yxm, prefix: PF2, op: OpBytes { 0x58 } }, Optab { as: AADDSS, ytab: yxm, prefix: PF3, op: OpBytes { 0x58 } }, Optab { as: AADDSUBPD, ytab: yxm, prefix: PQ, op: OpBytes { 0xd0 } }, Optab { as: AADDSUBPS, ytab: yxm, prefix: PF2, op: OpBytes { 0xd0 } }, Optab { as: AADDW, ytab: yaddl, prefix: PE, op: OpBytes { 0x83, 0o0, 0x05, 0x81, 0o0, 0x01, 0x03 } }, Optab { as: AADOXL, ytab: yml_rl, prefix: PQ5, op: OpBytes { 0xf6 } }, Optab { as: AADOXQ, ytab: yml_rl, prefix: PQ5W, op: OpBytes { 0xf6 } }, Optab { as: AADJSP, ytab: nil, prefix: 0, op: OpBytes::zero() }, Optab { as: AANDB, ytab: yxorb, prefix: PB, op: OpBytes { 0x24, 0x80, 0o4, 0x20, 0x22 } }, Optab { as: AANDL, ytab: yaddl, prefix: PX, op: OpBytes { 0x83, 0o4, 0x25, 0x81, 0o4, 0x21, 0x23 } }, Optab { as: AANDNPD, ytab: yxm, prefix: PQ, op: OpBytes { 0x55 } }, Optab { as: AANDNPS, ytab: yxm, prefix: PM, op: OpBytes { 0x55 } }, Optab { as: AANDPD, ytab: yxm, prefix: PQ, op: OpBytes { 0x54 } }, Optab { as: AANDPS, ytab: yxm, prefix: PM, op: OpBytes { 0x54 } }, Optab { as: AANDQ, ytab: yaddl, prefix: PW, op: OpBytes { 0x83, 0o4, 0x25, 0x81, 0o4, 0x21, 0x23 } }, Optab { as: AANDW, ytab: yaddl, prefix: PE, op: OpBytes { 0x83, 0o4, 0x25, 0x81, 0o4, 0x21, 0x23 } }, Optab { as: AARPL, ytab: yrl_ml, prefix: P32, op: OpBytes { 0x63 } }, Optab { as: ABOUNDL, ytab: yrl_m, prefix: P32, op: OpBytes { 0x62 } }, Optab { as: ABOUNDW, ytab: yrl_m, prefix: PE, op: OpBytes { 0x62 } }, Optab { as: ABSFL, ytab: yml_rl, prefix: PM, op: OpBytes { 0xbc } }, Optab { as: ABSFQ, ytab: yml_rl, prefix: PW, op: OpBytes { 0x0f, 0xbc } }, Optab { as: ABSFW, ytab: yml_rl, prefix: PQ, op: OpBytes { 0xbc } }, Optab { as: ABSRL, ytab: yml_rl, prefix: PM, op: OpBytes { 0xbd } }, Optab { as: ABSRQ, ytab: yml_rl, prefix: PW, op: OpBytes { 0x0f, 0xbd } }, Optab { as: ABSRW, ytab: yml_rl, prefix: PQ, op: OpBytes { 0xbd } }, Optab { as: ABSWAPL, ytab: ybswap, prefix: PX, op: OpBytes { 0x0f, 0xc8 } }, Optab { as: ABSWAPQ, ytab: ybswap, prefix: PW, op: OpBytes { 0x0f, 0xc8 } }, Optab { as: ABTCL, ytab: ybtl, prefix: PM, op: OpBytes { 0xba, 0o7, 0xbb } }, Optab { as: ABTCQ, ytab: ybtl, prefix: PW, op: OpBytes { 0x0f, 0xba, 0o7, 0x0f, 0xbb } }, Optab { as: ABTCW, ytab: ybtl, prefix: PQ, op: OpBytes { 0xba, 0o7, 0xbb } }, Optab { as: ABTL, ytab: ybtl, prefix: PM, op: OpBytes { 0xba, 0o4, 0xa3 } }, Optab { as: ABTQ, ytab: ybtl, prefix: PW, op: OpBytes { 0x0f, 0xba, 0o4, 0x0f, 0xa3 } }, Optab { as: ABTRL, ytab: ybtl, prefix: PM, op: OpBytes { 0xba, 0o6, 0xb3 } }, Optab { as: ABTRQ, ytab: ybtl, prefix: PW, op: OpBytes { 0x0f, 0xba, 0o6, 0x0f, 0xb3 } }, Optab { as: ABTRW, ytab: ybtl, prefix: PQ, op: OpBytes { 0xba, 0o6, 0xb3 } }, Optab { as: ABTSL, ytab: ybtl, prefix: PM, op: OpBytes { 0xba, 0o5, 0xab } }, Optab { as: ABTSQ, ytab: ybtl, prefix: PW, op: OpBytes { 0x0f, 0xba, 0o5, 0x0f, 0xab } }, Optab { as: ABTSW, ytab: ybtl, prefix: PQ, op: OpBytes { 0xba, 0o5, 0xab } }, Optab { as: ABTW, ytab: ybtl, prefix: PQ, op: OpBytes { 0xba, 0o4, 0xa3 } }, Optab { as: ABYTE, ytab: ybyte, prefix: PX, op: OpBytes { 1 } }, Optab { as: obj::ACALL, ytab: ycall, prefix: PX, op: OpBytes { 0xff, 0o2, 0xff, 0x15, 0xe8 } }, Optab { as: ACBW, ytab: ynone, prefix: PE, op: OpBytes { 0x98 } }, Optab { as: ACDQ, ytab: ynone, prefix: PX, op: OpBytes { 0x99 } }, Optab { as: ACDQE, ytab: ynone, prefix: PW, op: OpBytes { 0x98 } }, Optab { as: ACLAC, ytab: ynone, prefix: PM, op: OpBytes { 0o1, 0xca } }, Optab { as: ACLC, ytab: ynone, prefix: PX, op: OpBytes { 0xf8 } }, Optab { as: ACLD, ytab: ynone, prefix: PX, op: OpBytes { 0xfc } }, Optab { as: ACLDEMOTE, ytab: yclflush, prefix: PM, op: OpBytes { 0x1c, 0o0 } }, Optab { as: ACLFLUSH, ytab: yclflush, prefix: PM, op: OpBytes { 0xae, 0o7 } }, Optab { as: ACLFLUSHOPT, ytab: yclflush, prefix: PQ, op: OpBytes { 0xae, 0o7 } }, Optab { as: ACLI, ytab: ynone, prefix: PX, op: OpBytes { 0xfa } }, Optab { as: ACLTS, ytab: ynone, prefix: PM, op: OpBytes { 0x06 } }, Optab { as: ACLWB, ytab: yclflush, prefix: PQ, op: OpBytes { 0xae, 0o6 } }, Optab { as: ACMC, ytab: ynone, prefix: PX, op: OpBytes { 0xf5 } }, Optab { as: ACMOVLCC, ytab: yml_rl, prefix: PM, op: OpBytes { 0x43 } }, Optab { as: ACMOVLCS, ytab: yml_rl, prefix: PM, op: OpBytes { 0x42 } }, Optab { as: ACMOVLEQ, ytab: yml_rl, prefix: PM, op: OpBytes { 0x44 } }, Optab { as: ACMOVLGE, ytab: yml_rl, prefix: PM, op: OpBytes { 0x4d } }, Optab { as: ACMOVLGT, ytab: yml_rl, prefix: PM, op: OpBytes { 0x4f } }, Optab { as: ACMOVLHI, ytab: yml_rl, prefix: PM, op: OpBytes { 0x47 } }, Optab { as: ACMOVLLE, ytab: yml_rl, prefix: PM, op: OpBytes { 0x4e } }, Optab { as: ACMOVLLS, ytab: yml_rl, prefix: PM, op: OpBytes { 0x46 } }, Optab { as: ACMOVLLT, ytab: yml_rl, prefix: PM, op: OpBytes { 0x4c } }, Optab { as: ACMOVLMI, ytab: yml_rl, prefix: PM, op: OpBytes { 0x48 } }, Optab { as: ACMOVLNE, ytab: yml_rl, prefix: PM, op: OpBytes { 0x45 } }, Optab { as: ACMOVLOC, ytab: yml_rl, prefix: PM, op: OpBytes { 0x41 } }, Optab { as: ACMOVLOS, ytab: yml_rl, prefix: PM, op: OpBytes { 0x40 } }, Optab { as: ACMOVLPC, ytab: yml_rl, prefix: PM, op: OpBytes { 0x4b } }, Optab { as: ACMOVLPL, ytab: yml_rl, prefix: PM, op: OpBytes { 0x49 } }, Optab { as: ACMOVLPS, ytab: yml_rl, prefix: PM, op: OpBytes { 0x4a } }, Optab { as: ACMOVQCC, ytab: yml_rl, prefix: PW, op: OpBytes { 0x0f, 0x43 } }, Optab { as: ACMOVQCS, ytab: yml_rl, prefix: PW, op: OpBytes { 0x0f, 0x42 } }, Optab { as: ACMOVQEQ, ytab: yml_rl, prefix: PW, op: OpBytes { 0x0f, 0x44 } }, Optab { as: ACMOVQGE, ytab: yml_rl, prefix: PW, op: OpBytes { 0x0f, 0x4d } }, Optab { as: ACMOVQGT, ytab: yml_rl, prefix: PW, op: OpBytes { 0x0f, 0x4f } }, Optab { as: ACMOVQHI, ytab: yml_rl, prefix: PW, op: OpBytes { 0x0f, 0x47 } }, Optab { as: ACMOVQLE, ytab: yml_rl, prefix: PW, op: OpBytes { 0x0f, 0x4e } }, Optab { as: ACMOVQLS, ytab: yml_rl, prefix: PW, op: OpBytes { 0x0f, 0x46 } }, Optab { as: ACMOVQLT, ytab: yml_rl, prefix: PW, op: OpBytes { 0x0f, 0x4c } }, Optab { as: ACMOVQMI, ytab: yml_rl, prefix: PW, op: OpBytes { 0x0f, 0x48 } }, Optab { as: ACMOVQNE, ytab: yml_rl, prefix: PW, op: OpBytes { 0x0f, 0x45 } }, Optab { as: ACMOVQOC, ytab: yml_rl, prefix: PW, op: OpBytes { 0x0f, 0x41 } }, Optab { as: ACMOVQOS, ytab: yml_rl, prefix: PW, op: OpBytes { 0x0f, 0x40 } }, Optab { as: ACMOVQPC, ytab: yml_rl, prefix: PW, op: OpBytes { 0x0f, 0x4b } }, Optab { as: ACMOVQPL, ytab: yml_rl, prefix: PW, op: OpBytes { 0x0f, 0x49 } }, Optab { as: ACMOVQPS, ytab: yml_rl, prefix: PW, op: OpBytes { 0x0f, 0x4a } }, Optab { as: ACMOVWCC, ytab: yml_rl, prefix: PQ, op: OpBytes { 0x43 } }, Optab { as: ACMOVWCS, ytab: yml_rl, prefix: PQ, op: OpBytes { 0x42 } }, Optab { as: ACMOVWEQ, ytab: yml_rl, prefix: PQ, op: OpBytes { 0x44 } }, Optab { as: ACMOVWGE, ytab: yml_rl, prefix: PQ, op: OpBytes { 0x4d } }, Optab { as: ACMOVWGT, ytab: yml_rl, prefix: PQ, op: OpBytes { 0x4f } }, Optab { as: ACMOVWHI, ytab: yml_rl, prefix: PQ, op: OpBytes { 0x47 } }, Optab { as: ACMOVWLE, ytab: yml_rl, prefix: PQ, op: OpBytes { 0x4e } }, Optab { as: ACMOVWLS, ytab: yml_rl, prefix: PQ, op: OpBytes { 0x46 } }, Optab { as: ACMOVWLT, ytab: yml_rl, prefix: PQ, op: OpBytes { 0x4c } }, Optab { as: ACMOVWMI, ytab: yml_rl, prefix: PQ, op: OpBytes { 0x48 } }, Optab { as: ACMOVWNE, ytab: yml_rl, prefix: PQ, op: OpBytes { 0x45 } }, Optab { as: ACMOVWOC, ytab: yml_rl, prefix: PQ, op: OpBytes { 0x41 } }, Optab { as: ACMOVWOS, ytab: yml_rl, prefix: PQ, op: OpBytes { 0x40 } }, Optab { as: ACMOVWPC, ytab: yml_rl, prefix: PQ, op: OpBytes { 0x4b } }, Optab { as: ACMOVWPL, ytab: yml_rl, prefix: PQ, op: OpBytes { 0x49 } }, Optab { as: ACMOVWPS, ytab: yml_rl, prefix: PQ, op: OpBytes { 0x4a } }, Optab { as: ACMPB, ytab: ycmpb, prefix: PB, op: OpBytes { 0x3c, 0x80, 0o7, 0x38, 0x3a } }, Optab { as: ACMPL, ytab: ycmpl, prefix: PX, op: OpBytes { 0x83, 0o7, 0x3d, 0x81, 0o7, 0x39, 0x3b } }, Optab { as: ACMPPD, ytab: yxcmpi, prefix: PX, op: OpBytes { PE, 0xc2 } }, Optab { as: ACMPPS, ytab: yxcmpi, prefix: PM, op: OpBytes { 0xc2, 0 } }, Optab { as: ACMPQ, ytab: ycmpl, prefix: PW, op: OpBytes { 0x83, 0o7, 0x3d, 0x81, 0o7, 0x39, 0x3b } }, Optab { as: ACMPSB, ytab: ynone, prefix: PB, op: OpBytes { 0xa6 } }, Optab { as: ACMPSD, ytab: yxcmpi, prefix: PX, op: OpBytes { PF2, 0xc2 } }, Optab { as: ACMPSL, ytab: ynone, prefix: PX, op: OpBytes { 0xa7 } }, Optab { as: ACMPSQ, ytab: ynone, prefix: PW, op: OpBytes { 0xa7 } }, Optab { as: ACMPSS, ytab: yxcmpi, prefix: PX, op: OpBytes { PF3, 0xc2 } }, Optab { as: ACMPSW, ytab: ynone, prefix: PE, op: OpBytes { 0xa7 } }, Optab { as: ACMPW, ytab: ycmpl, prefix: PE, op: OpBytes { 0x83, 0o7, 0x3d, 0x81, 0o7, 0x39, 0x3b } }, Optab { as: ACOMISD, ytab: yxm, prefix: PE, op: OpBytes { 0x2f } }, Optab { as: ACOMISS, ytab: yxm, prefix: PM, op: OpBytes { 0x2f } }, Optab { as: ACPUID, ytab: ynone, prefix: PM, op: OpBytes { 0xa2 } }, Optab { as: ACVTPL2_PD, ytab: yxcvm2, prefix: PX, op: OpBytes { PF3, 0xe6, PE, 0x2a } }, Optab { as: ACVTPL2_PS, ytab: yxcvm2, prefix: PM, op: OpBytes { 0x5b, 0, 0x2a, 0 } }, Optab { as: ACVTPD2_PL, ytab: yxcvm1, prefix: PX, op: OpBytes { PF2, 0xe6, PE, 0x2d } }, Optab { as: ACVTPD2_PS, ytab: yxm, prefix: PE, op: OpBytes { 0x5a } }, Optab { as: ACVTPS2_PL, ytab: yxcvm1, prefix: PX, op: OpBytes { PE, 0x5b, PM, 0x2d } }, Optab { as: ACVTPS2_PD, ytab: yxm, prefix: PM, op: OpBytes { 0x5a } }, Optab { as: ACVTSD2_SL, ytab: yxcvfl, prefix: PF2, op: OpBytes { 0x2d } }, Optab { as: ACVTSD2_SQ, ytab: yxcvfq, prefix: PW, op: OpBytes { PF2, 0x2d } }, Optab { as: ACVTSD2_SS, ytab: yxm, prefix: PF2, op: OpBytes { 0x5a } }, Optab { as: ACVTSL2_SD, ytab: yxcvlf, prefix: PF2, op: OpBytes { 0x2a } }, Optab { as: ACVTSQ2_SD, ytab: yxcvqf, prefix: PW, op: OpBytes { PF2, 0x2a } }, Optab { as: ACVTSL2_SS, ytab: yxcvlf, prefix: PF3, op: OpBytes { 0x2a } }, Optab { as: ACVTSQ2_SS, ytab: yxcvqf, prefix: PW, op: OpBytes { PF3, 0x2a } }, Optab { as: ACVTSS2_SD, ytab: yxm, prefix: PF3, op: OpBytes { 0x5a } }, Optab { as: ACVTSS2_SL, ytab: yxcvfl, prefix: PF3, op: OpBytes { 0x2d } }, Optab { as: ACVTSS2_SQ, ytab: yxcvfq, prefix: PW, op: OpBytes { PF3, 0x2d } }, Optab { as: ACVTTPD2_PL, ytab: yxcvm1, prefix: PX, op: OpBytes { PE, 0xe6, PE, 0x2c } }, Optab { as: ACVTTPS2_PL, ytab: yxcvm1, prefix: PX, op: OpBytes { PF3, 0x5b, PM, 0x2c } }, Optab { as: ACVTTSD2_SL, ytab: yxcvfl, prefix: PF2, op: OpBytes { 0x2c } }, Optab { as: ACVTTSD2_SQ, ytab: yxcvfq, prefix: PW, op: OpBytes { PF2, 0x2c } }, Optab { as: ACVTTSS2_SL, ytab: yxcvfl, prefix: PF3, op: OpBytes { 0x2c } }, Optab { as: ACVTTSS2_SQ, ytab: yxcvfq, prefix: PW, op: OpBytes { PF3, 0x2c } }, Optab { as: ACWD, ytab: ynone, prefix: PE, op: OpBytes { 0x99 } }, Optab { as: ACWDE, ytab: ynone, prefix: PX, op: OpBytes { 0x98 } }, Optab { as: ACQO, ytab: ynone, prefix: PW, op: OpBytes { 0x99 } }, Optab { as: ADAA, ytab: ynone, prefix: P32, op: OpBytes { 0x27 } }, Optab { as: ADAS, ytab: ynone, prefix: P32, op: OpBytes { 0x2f } }, Optab { as: ADECB, ytab: yscond, prefix: PB, op: OpBytes { 0xfe, 0o1 } }, Optab { as: ADECL, ytab: yincl, prefix: PX1, op: OpBytes { 0x48, 0xff, 0o1 } }, Optab { as: ADECQ, ytab: yincq, prefix: PW, op: OpBytes { 0xff, 0o1 } }, Optab { as: ADECW, ytab: yincq, prefix: PE, op: OpBytes { 0xff, 0o1 } }, Optab { as: ADIVB, ytab: ydivb, prefix: PB, op: OpBytes { 0xf6, 0o6 } }, Optab { as: ADIVL, ytab: ydivl, prefix: PX, op: OpBytes { 0xf7, 0o6 } }, Optab { as: ADIVPD, ytab: yxm, prefix: PE, op: OpBytes { 0x5e } }, Optab { as: ADIVPS, ytab: yxm, prefix: PM, op: OpBytes { 0x5e } }, Optab { as: ADIVQ, ytab: ydivl, prefix: PW, op: OpBytes { 0xf7, 0o6 } }, Optab { as: ADIVSD, ytab: yxm, prefix: PF2, op: OpBytes { 0x5e } }, Optab { as: ADIVSS, ytab: yxm, prefix: PF3, op: OpBytes { 0x5e } }, Optab { as: ADIVW, ytab: ydivl, prefix: PE, op: OpBytes { 0xf7, 0o6 } }, Optab { as: ADPPD, ytab: yxshuf, prefix: PQ, op: OpBytes { 0x3a, 0x41, 0 } }, Optab { as: ADPPS, ytab: yxshuf, prefix: PQ, op: OpBytes { 0x3a, 0x40, 0 } }, Optab { as: AEMMS, ytab: ynone, prefix: PM, op: OpBytes { 0x77 } }, Optab { as: AENDBR64, ytab: ynone, prefix: PF3, op: OpBytes { 0x1e, 0xfa } }, Optab { as: AEXTRACTPS, ytab: yextractps, prefix: PQ, op: OpBytes { 0x3a, 0x17, 0 } }, Optab { as: AENTER, ytab: nil, prefix: 0, op: OpBytes::zero() }, Optab { as: AFXRSTOR, ytab: ysvrs_mo, prefix: PM, op: OpBytes { 0xae, 0o1, 0xae, 0o1 } }, Optab { as: AFXSAVE, ytab: ysvrs_om, prefix: PM, op: OpBytes { 0xae, 0o0, 0xae, 0o0 } }, Optab { as: AFXRSTOR64, ytab: ysvrs_mo, prefix: PW, op: OpBytes { 0x0f, 0xae, 0o1, 0x0f, 0xae, 0o1 } }, Optab { as: AFXSAVE64, ytab: ysvrs_om, prefix: PW, op: OpBytes { 0x0f, 0xae, 0o0, 0x0f, 0xae, 0o0 } }, Optab { as: AHLT, ytab: ynone, prefix: PX, op: OpBytes { 0xf4 } }, Optab { as: AIDIVB, ytab: ydivb, prefix: PB, op: OpBytes { 0xf6, 0o7 } }, Optab { as: AIDIVL, ytab: ydivl, prefix: PX, op: OpBytes { 0xf7, 0o7 } }, Optab { as: AIDIVQ, ytab: ydivl, prefix: PW, op: OpBytes { 0xf7, 0o7 } }, Optab { as: AIDIVW, ytab: ydivl, prefix: PE, op: OpBytes { 0xf7, 0o7 } }, Optab { as: AIMULB, ytab: ydivb, prefix: PB, op: OpBytes { 0xf6, 0o5 } }, Optab { as: AIMULL, ytab: yimul, prefix: PX, op: OpBytes { 0xf7, 0o5, 0x6b, 0x69, PM, 0xaf } }, Optab { as: AIMULQ, ytab: yimul, prefix: PW, op: OpBytes { 0xf7, 0o5, 0x6b, 0x69, PM, 0xaf } }, Optab { as: AIMULW, ytab: yimul, prefix: PE, op: OpBytes { 0xf7, 0o5, 0x6b, 0x69, PM, 0xaf } }, Optab { as: AIMUL3_W, ytab: yimul3, prefix: PE, op: OpBytes { 0x6b, 0o0, 0x69, 0o0 } }, Optab { as: AIMUL3_L, ytab: yimul3, prefix: PX, op: OpBytes { 0x6b, 0o0, 0x69, 0o0 } }, Optab { as: AIMUL3_Q, ytab: yimul3, prefix: PW, op: OpBytes { 0x6b, 0o0, 0x69, 0o0 } }, Optab { as: AINB, ytab: yin, prefix: PB, op: OpBytes { 0xe4, 0xec } }, Optab { as: AINW, ytab: yin, prefix: PE, op: OpBytes { 0xe5, 0xed } }, Optab { as: AINL, ytab: yin, prefix: PX, op: OpBytes { 0xe5, 0xed } }, Optab { as: AINCB, ytab: yscond, prefix: PB, op: OpBytes { 0xfe, 0o0 } }, Optab { as: AINCL, ytab: yincl, prefix: PX1, op: OpBytes { 0x40, 0xff, 0o0 } }, Optab { as: AINCQ, ytab: yincq, prefix: PW, op: OpBytes { 0xff, 0o0 } }, Optab { as: AINCW, ytab: yincq, prefix: PE, op: OpBytes { 0xff, 0o0 } }, Optab { as: AINSB, ytab: ynone, prefix: PB, op: OpBytes { 0x6c } }, Optab { as: AINSL, ytab: ynone, prefix: PX, op: OpBytes { 0x6d } }, Optab { as: AINSERTPS, ytab: yxshuf, prefix: PQ, op: OpBytes { 0x3a, 0x21, 0 } }, Optab { as: AINSW, ytab: ynone, prefix: PE, op: OpBytes { 0x6d } }, Optab { as: AICEBP, ytab: ynone, prefix: PX, op: OpBytes { 0xf1 } }, Optab { as: AINT, ytab: yint, prefix: PX, op: OpBytes { 0xcd } }, Optab { as: AINTO, ytab: ynone, prefix: P32, op: OpBytes { 0xce } }, Optab { as: AIRETL, ytab: ynone, prefix: PX, op: OpBytes { 0xcf } }, Optab { as: AIRETQ, ytab: ynone, prefix: PW, op: OpBytes { 0xcf } }, Optab { as: AIRETW, ytab: ynone, prefix: PE, op: OpBytes { 0xcf } }, Optab { as: AJCC, ytab: yjcond, prefix: PX, op: OpBytes { 0x73, 0x83, 0o0 } }, Optab { as: AJCS, ytab: yjcond, prefix: PX, op: OpBytes { 0x72, 0x82 } }, Optab { as: AJCXZL, ytab: yloop, prefix: PX, op: OpBytes { 0xe3 } }, Optab { as: AJCXZW, ytab: yloop, prefix: PX, op: OpBytes { 0xe3 } }, Optab { as: AJCXZQ, ytab: yloop, prefix: PX, op: OpBytes { 0xe3 } }, Optab { as: AJEQ, ytab: yjcond, prefix: PX, op: OpBytes { 0x74, 0x84 } }, Optab { as: AJGE, ytab: yjcond, prefix: PX, op: OpBytes { 0x7d, 0x8d } }, Optab { as: AJGT, ytab: yjcond, prefix: PX, op: OpBytes { 0x7f, 0x8f } }, Optab { as: AJHI, ytab: yjcond, prefix: PX, op: OpBytes { 0x77, 0x87 } }, Optab { as: AJLE, ytab: yjcond, prefix: PX, op: OpBytes { 0x7e, 0x8e } }, Optab { as: AJLS, ytab: yjcond, prefix: PX, op: OpBytes { 0x76, 0x86 } }, Optab { as: AJLT, ytab: yjcond, prefix: PX, op: OpBytes { 0x7c, 0x8c } }, Optab { as: AJMI, ytab: yjcond, prefix: PX, op: OpBytes { 0x78, 0x88 } }, Optab { as: obj::AJMP, ytab: yjmp, prefix: PX, op: OpBytes { 0xff, 0o4, 0xeb, 0xe9 } }, Optab { as: AJNE, ytab: yjcond, prefix: PX, op: OpBytes { 0x75, 0x85 } }, Optab { as: AJOC, ytab: yjcond, prefix: PX, op: OpBytes { 0x71, 0x81, 0o0 } }, Optab { as: AJOS, ytab: yjcond, prefix: PX, op: OpBytes { 0x70, 0x80, 0o0 } }, Optab { as: AJPC, ytab: yjcond, prefix: PX, op: OpBytes { 0x7b, 0x8b } }, Optab { as: AJPL, ytab: yjcond, prefix: PX, op: OpBytes { 0x79, 0x89 } }, Optab { as: AJPS, ytab: yjcond, prefix: PX, op: OpBytes { 0x7a, 0x8a } }, Optab { as: AHADDPD, ytab: yxm, prefix: PQ, op: OpBytes { 0x7c } }, Optab { as: AHADDPS, ytab: yxm, prefix: PF2, op: OpBytes { 0x7c } }, Optab { as: AHSUBPD, ytab: yxm, prefix: PQ, op: OpBytes { 0x7d } }, Optab { as: AHSUBPS, ytab: yxm, prefix: PF2, op: OpBytes { 0x7d } }, Optab { as: ALAHF, ytab: ynone, prefix: PX, op: OpBytes { 0x9f } }, Optab { as: ALARL, ytab: yml_rl, prefix: PM, op: OpBytes { 0x02 } }, Optab { as: ALARQ, ytab: yml_rl, prefix: PW, op: OpBytes { 0x0f, 0x02 } }, Optab { as: ALARW, ytab: yml_rl, prefix: PQ, op: OpBytes { 0x02 } }, Optab { as: ALDDQU, ytab: ylddqu, prefix: PF2, op: OpBytes { 0xf0 } }, Optab { as: ALDMXCSR, ytab: ysvrs_mo, prefix: PM, op: OpBytes { 0xae, 0o2, 0xae, 0o2 } }, Optab { as: ALEAL, ytab: ym_rl, prefix: PX, op: OpBytes { 0x8d } }, Optab { as: ALEAQ, ytab: ym_rl, prefix: PW, op: OpBytes { 0x8d } }, Optab { as: ALEAVEL, ytab: ynone, prefix: P32, op: OpBytes { 0xc9 } }, Optab { as: ALEAVEQ, ytab: ynone, prefix: PY, op: OpBytes { 0xc9 } }, Optab { as: ALEAVEW, ytab: ynone, prefix: PE, op: OpBytes { 0xc9 } }, Optab { as: ALEAW, ytab: ym_rl, prefix: PE, op: OpBytes { 0x8d } }, Optab { as: ALOCK, ytab: ynone, prefix: PX, op: OpBytes { 0xf0 } }, Optab { as: ALODSB, ytab: ynone, prefix: PB, op: OpBytes { 0xac } }, Optab { as: ALODSL, ytab: ynone, prefix: PX, op: OpBytes { 0xad } }, Optab { as: ALODSQ, ytab: ynone, prefix: PW, op: OpBytes { 0xad } }, Optab { as: ALODSW, ytab: ynone, prefix: PE, op: OpBytes { 0xad } }, Optab { as: ALONG, ytab: ybyte, prefix: PX, op: OpBytes { 4 } }, Optab { as: ALOOP, ytab: yloop, prefix: PX, op: OpBytes { 0xe2 } }, Optab { as: ALOOPEQ, ytab: yloop, prefix: PX, op: OpBytes { 0xe1 } }, Optab { as: ALOOPNE, ytab: yloop, prefix: PX, op: OpBytes { 0xe0 } }, Optab { as: ALTR, ytab: ydivl, prefix: PM, op: OpBytes { 0x00, 0o3 } }, Optab { as: ALZCNTL, ytab: yml_rl, prefix: PF3, op: OpBytes { 0xbd } }, Optab { as: ALZCNTQ, ytab: yml_rl, prefix: PFW, op: OpBytes { 0xbd } }, Optab { as: ALZCNTW, ytab: yml_rl, prefix: PEF3, op: OpBytes { 0xbd } }, Optab { as: ALSLL, ytab: yml_rl, prefix: PM, op: OpBytes { 0x03 } }, Optab { as: ALSLW, ytab: yml_rl, prefix: PQ, op: OpBytes { 0x03 } }, Optab { as: ALSLQ, ytab: yml_rl, prefix: PW, op: OpBytes { 0x0f, 0x03 } }, Optab { as: AMASKMOVOU, ytab: yxr, prefix: PE, op: OpBytes { 0xf7 } }, Optab { as: AMASKMOVQ, ytab: ymr, prefix: PM, op: OpBytes { 0xf7 } }, Optab { as: AMAXPD, ytab: yxm, prefix: PE, op: OpBytes { 0x5f } }, Optab { as: AMAXPS, ytab: yxm, prefix: PM, op: OpBytes { 0x5f } }, Optab { as: AMAXSD, ytab: yxm, prefix: PF2, op: OpBytes { 0x5f } }, Optab { as: AMAXSS, ytab: yxm, prefix: PF3, op: OpBytes { 0x5f } }, Optab { as: AMINPD, ytab: yxm, prefix: PE, op: OpBytes { 0x5d } }, Optab { as: AMINPS, ytab: yxm, prefix: PM, op: OpBytes { 0x5d } }, Optab { as: AMINSD, ytab: yxm, prefix: PF2, op: OpBytes { 0x5d } }, Optab { as: AMINSS, ytab: yxm, prefix: PF3, op: OpBytes { 0x5d } }, Optab { as: AMONITOR, ytab: ynone, prefix: PX, op: OpBytes { 0x0f, 0x01, 0xc8, 0 } }, Optab { as: AMWAIT, ytab: ynone, prefix: PX, op: OpBytes { 0x0f, 0x01, 0xc9, 0 } }, Optab { as: AMOVAPD, ytab: yxmov, prefix: PE, op: OpBytes { 0x28, 0x29 } }, Optab { as: AMOVAPS, ytab: yxmov, prefix: PM, op: OpBytes { 0x28, 0x29 } }, Optab { as: AMOVB, ytab: ymovb, prefix: PB, op: OpBytes { 0x88, 0x8a, 0xb0, 0xc6, 0o0 } }, Optab { as: AMOVBLSX, ytab: ymb_rl, prefix: PM, op: OpBytes { 0xbe } }, Optab { as: AMOVBLZX, ytab: ymb_rl, prefix: PM, op: OpBytes { 0xb6 } }, Optab { as: AMOVBQSX, ytab: ymb_rl, prefix: PW, op: OpBytes { 0x0f, 0xbe } }, Optab { as: AMOVBQZX, ytab: ymb_rl, prefix: PW, op: OpBytes { 0x0f, 0xb6 } }, Optab { as: AMOVBWSX, ytab: ymb_rl, prefix: PQ, op: OpBytes { 0xbe } }, Optab { as: AMOVSWW, ytab: ymb_rl, prefix: PE, op: OpBytes { 0x0f, 0xbf } }, Optab { as: AMOVBWZX, ytab: ymb_rl, prefix: PQ, op: OpBytes { 0xb6 } }, Optab { as: AMOVZWW, ytab: ymb_rl, prefix: PE, op: OpBytes { 0x0f, 0xb7 } }, Optab { as: AMOVO, ytab: yxmov, prefix: PE, op: OpBytes { 0x6f, 0x7f } }, Optab { as: AMOVOU, ytab: yxmov, prefix: PF3, op: OpBytes { 0x6f, 0x7f } }, Optab { as: AMOVHLPS, ytab: yxr, prefix: PM, op: OpBytes { 0x12 } }, Optab { as: AMOVHPD, ytab: yxmov, prefix: PE, op: OpBytes { 0x16, 0x17 } }, Optab { as: AMOVHPS, ytab: yxmov, prefix: PM, op: OpBytes { 0x16, 0x17 } }, Optab {
    as: AMOVL,
    ytab: ymovl,
    prefix: PX,
    op: OpBytes { 0x89, 0x8b, 0xb8, 0xc7, 0o0, 0x6e, 0x7e, PE, 0x6e, PE, 0x7e, 0 },
}, Optab { as: AMOVLHPS, ytab: yxr, prefix: PM, op: OpBytes { 0x16 } }, Optab { as: AMOVLPD, ytab: yxmov, prefix: PE, op: OpBytes { 0x12, 0x13 } }, Optab { as: AMOVLPS, ytab: yxmov, prefix: PM, op: OpBytes { 0x12, 0x13 } }, Optab { as: AMOVLQSX, ytab: yml_rl, prefix: PW, op: OpBytes { 0x63 } }, Optab { as: AMOVLQZX, ytab: yml_rl, prefix: PX, op: OpBytes { 0x8b } }, Optab { as: AMOVMSKPD, ytab: yxrrl, prefix: PQ, op: OpBytes { 0x50 } }, Optab { as: AMOVMSKPS, ytab: yxrrl, prefix: PM, op: OpBytes { 0x50 } }, Optab { as: AMOVNTO, ytab: yxr_ml, prefix: PE, op: OpBytes { 0xe7 } }, Optab { as: AMOVNTDQA, ytab: ylddqu, prefix: PQ4, op: OpBytes { 0x2a } }, Optab { as: AMOVNTPD, ytab: yxr_ml, prefix: PE, op: OpBytes { 0x2b } }, Optab { as: AMOVNTPS, ytab: yxr_ml, prefix: PM, op: OpBytes { 0x2b } }, Optab { as: AMOVNTQ, ytab: ymr_ml, prefix: PM, op: OpBytes { 0xe7 } }, Optab {
    as: AMOVQ,
    ytab: ymovq,
    prefix: PW8,
    op: OpBytes { 0x6f, 0x7f, PF2, 0xd6, PF3, 0x7e, PE, 0xd6, 0x89, 0x8b, 0xb8, 0xc7, 0o0, 0x6e, 0x7e, PE, 0x6e, PE, 0x7e, 0 },
}, Optab { as: AMOVQOZX, ytab: ymrxr, prefix: PF3, op: OpBytes { 0xd6, 0x7e } }, Optab { as: AMOVSB, ytab: ynone, prefix: PB, op: OpBytes { 0xa4 } }, Optab { as: AMOVSD, ytab: yxmov, prefix: PF2, op: OpBytes { 0x10, 0x11 } }, Optab { as: AMOVSL, ytab: ynone, prefix: PX, op: OpBytes { 0xa5 } }, Optab { as: AMOVSQ, ytab: ynone, prefix: PW, op: OpBytes { 0xa5 } }, Optab { as: AMOVSS, ytab: yxmov, prefix: PF3, op: OpBytes { 0x10, 0x11 } }, Optab { as: AMOVSW, ytab: ynone, prefix: PE, op: OpBytes { 0xa5 } }, Optab { as: AMOVUPD, ytab: yxmov, prefix: PE, op: OpBytes { 0x10, 0x11 } }, Optab { as: AMOVUPS, ytab: yxmov, prefix: PM, op: OpBytes { 0x10, 0x11 } }, Optab { as: AMOVW, ytab: ymovw, prefix: PE, op: OpBytes { 0x89, 0x8b, 0xb8, 0xc7, 0o0, 0 } }, Optab { as: AMOVWLSX, ytab: yml_rl, prefix: PM, op: OpBytes { 0xbf } }, Optab { as: AMOVWLZX, ytab: yml_rl, prefix: PM, op: OpBytes { 0xb7 } }, Optab { as: AMOVWQSX, ytab: yml_rl, prefix: PW, op: OpBytes { 0x0f, 0xbf } }, Optab { as: AMOVWQZX, ytab: yml_rl, prefix: PW, op: OpBytes { 0x0f, 0xb7 } }, Optab { as: AMPSADBW, ytab: yxshuf, prefix: PQ, op: OpBytes { 0x3a, 0x42, 0 } }, Optab { as: AMULB, ytab: ydivb, prefix: PB, op: OpBytes { 0xf6, 0o4 } }, Optab { as: AMULL, ytab: ydivl, prefix: PX, op: OpBytes { 0xf7, 0o4 } }, Optab { as: AMULPD, ytab: yxm, prefix: PE, op: OpBytes { 0x59 } }, Optab { as: AMULPS, ytab: yxm, prefix: YM, op: OpBytes { 0x59 } }, Optab { as: AMULQ, ytab: ydivl, prefix: PW, op: OpBytes { 0xf7, 0o4 } }, Optab { as: AMULSD, ytab: yxm, prefix: PF2, op: OpBytes { 0x59 } }, Optab { as: AMULSS, ytab: yxm, prefix: PF3, op: OpBytes { 0x59 } }, Optab { as: AMULW, ytab: ydivl, prefix: PE, op: OpBytes { 0xf7, 0o4 } }, Optab { as: ANEGB, ytab: yscond, prefix: PB, op: OpBytes { 0xf6, 0o3 } }, Optab { as: ANEGL, ytab: yscond, prefix: PX, op: OpBytes { 0xf7, 0o3 } }, Optab { as: ANEGQ, ytab: yscond, prefix: PW, op: OpBytes { 0xf7, 0o3 } }, Optab { as: ANEGW, ytab: yscond, prefix: PE, op: OpBytes { 0xf7, 0o3 } }, Optab { as: obj::ANOP, ytab: ynop, prefix: PX, op: OpBytes { 0, 0 } }, Optab { as: ANOTB, ytab: yscond, prefix: PB, op: OpBytes { 0xf6, 0o2 } }, Optab { as: ANOTL, ytab: yscond, prefix: PX, op: OpBytes { 0xf7, 0o2 } }, Optab { as: ANOTQ, ytab: yscond, prefix: PW, op: OpBytes { 0xf7, 0o2 } }, Optab { as: ANOTW, ytab: yscond, prefix: PE, op: OpBytes { 0xf7, 0o2 } }, Optab { as: AORB, ytab: yxorb, prefix: PB, op: OpBytes { 0x0c, 0x80, 0o1, 0x08, 0x0a } }, Optab { as: AORL, ytab: yaddl, prefix: PX, op: OpBytes { 0x83, 0o1, 0x0d, 0x81, 0o1, 0x09, 0x0b } }, Optab { as: AORPD, ytab: yxm, prefix: PQ, op: OpBytes { 0x56 } }, Optab { as: AORPS, ytab: yxm, prefix: PM, op: OpBytes { 0x56 } }, Optab { as: AORQ, ytab: yaddl, prefix: PW, op: OpBytes { 0x83, 0o1, 0x0d, 0x81, 0o1, 0x09, 0x0b } }, Optab { as: AORW, ytab: yaddl, prefix: PE, op: OpBytes { 0x83, 0o1, 0x0d, 0x81, 0o1, 0x09, 0x0b } }, Optab { as: AOUTB, ytab: yin, prefix: PB, op: OpBytes { 0xe6, 0xee } }, Optab { as: AOUTL, ytab: yin, prefix: PX, op: OpBytes { 0xe7, 0xef } }, Optab { as: AOUTW, ytab: yin, prefix: PE, op: OpBytes { 0xe7, 0xef } }, Optab { as: AOUTSB, ytab: ynone, prefix: PB, op: OpBytes { 0x6e } }, Optab { as: AOUTSL, ytab: ynone, prefix: PX, op: OpBytes { 0x6f } }, Optab { as: AOUTSW, ytab: ynone, prefix: PE, op: OpBytes { 0x6f } }, Optab { as: APABSB, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x1c } }, Optab { as: APABSD, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x1e } }, Optab { as: APABSW, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x1d } }, Optab { as: APACKSSLW, ytab: ymm, prefix: PY1, op: OpBytes { 0x6b, PE, 0x6b } }, Optab { as: APACKSSWB, ytab: ymm, prefix: PY1, op: OpBytes { 0x63, PE, 0x63 } }, Optab { as: APACKUSDW, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x2b } }, Optab { as: APACKUSWB, ytab: ymm, prefix: PY1, op: OpBytes { 0x67, PE, 0x67 } }, Optab { as: APADDB, ytab: ymm, prefix: PY1, op: OpBytes { 0xfc, PE, 0xfc } }, Optab { as: APADDL, ytab: ymm, prefix: PY1, op: OpBytes { 0xfe, PE, 0xfe } }, Optab { as: APADDQ, ytab: yxm, prefix: PE, op: OpBytes { 0xd4 } }, Optab { as: APADDSB, ytab: ymm, prefix: PY1, op: OpBytes { 0xec, PE, 0xec } }, Optab { as: APADDSW, ytab: ymm, prefix: PY1, op: OpBytes { 0xed, PE, 0xed } }, Optab { as: APADDUSB, ytab: ymm, prefix: PY1, op: OpBytes { 0xdc, PE, 0xdc } }, Optab { as: APADDUSW, ytab: ymm, prefix: PY1, op: OpBytes { 0xdd, PE, 0xdd } }, Optab { as: APADDW, ytab: ymm, prefix: PY1, op: OpBytes { 0xfd, PE, 0xfd } }, Optab { as: APALIGNR, ytab: ypalignr, prefix: PQ, op: OpBytes { 0x3a, 0x0f } }, Optab { as: APAND, ytab: ymm, prefix: PY1, op: OpBytes { 0xdb, PE, 0xdb } }, Optab { as: APANDN, ytab: ymm, prefix: PY1, op: OpBytes { 0xdf, PE, 0xdf } }, Optab { as: APAUSE, ytab: ynone, prefix: PX, op: OpBytes { 0xf3, 0x90 } }, Optab { as: APAVGB, ytab: ymm, prefix: PY1, op: OpBytes { 0xe0, PE, 0xe0 } }, Optab { as: APAVGW, ytab: ymm, prefix: PY1, op: OpBytes { 0xe3, PE, 0xe3 } }, Optab { as: APBLENDW, ytab: yxshuf, prefix: PQ, op: OpBytes { 0x3a, 0x0e, 0 } }, Optab { as: APCMPEQB, ytab: ymm, prefix: PY1, op: OpBytes { 0x74, PE, 0x74 } }, Optab { as: APCMPEQL, ytab: ymm, prefix: PY1, op: OpBytes { 0x76, PE, 0x76 } }, Optab { as: APCMPEQQ, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x29 } }, Optab { as: APCMPEQW, ytab: ymm, prefix: PY1, op: OpBytes { 0x75, PE, 0x75 } }, Optab { as: APCMPGTB, ytab: ymm, prefix: PY1, op: OpBytes { 0x64, PE, 0x64 } }, Optab { as: APCMPGTL, ytab: ymm, prefix: PY1, op: OpBytes { 0x66, PE, 0x66 } }, Optab { as: APCMPGTQ, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x37 } }, Optab { as: APCMPGTW, ytab: ymm, prefix: PY1, op: OpBytes { 0x65, PE, 0x65 } }, Optab { as: APCMPISTRI, ytab: yxshuf, prefix: PQ, op: OpBytes { 0x3a, 0x63, 0 } }, Optab { as: APCMPISTRM, ytab: yxshuf, prefix: PQ, op: OpBytes { 0x3a, 0x62, 0 } }, Optab { as: APEXTRW, ytab: yextrw, prefix: PQ, op: OpBytes { 0xc5, 0, 0x3a, 0x15, 0 } }, Optab { as: APEXTRB, ytab: yextr, prefix: PQ, op: OpBytes { 0x3a, 0x14, 0o0 } }, Optab { as: APEXTRD, ytab: yextr, prefix: PQ, op: OpBytes { 0x3a, 0x16, 0o0 } }, Optab { as: APEXTRQ, ytab: yextr, prefix: PQ3, op: OpBytes { 0x3a, 0x16, 0o0 } }, Optab { as: APHADDD, ytab: ymmxmm0f38, prefix: PX, op: OpBytes { 0x0F, 0x38, 0x02, 0, 0x66, 0x0F, 0x38, 0x02, 0 } }, Optab { as: APHADDSW, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x03 } }, Optab { as: APHADDW, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x01 } }, Optab { as: APHMINPOSUW, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x41 } }, Optab { as: APHSUBD, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x06 } }, Optab { as: APHSUBSW, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x07 } }, Optab { as: APHSUBW, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x05 } }, Optab { as: APINSRW, ytab: yinsrw, prefix: PQ, op: OpBytes { 0xc4, 0o0 } }, Optab { as: APINSRB, ytab: yinsr, prefix: PQ, op: OpBytes { 0x3a, 0x20, 0o0 } }, Optab { as: APINSRD, ytab: yinsr, prefix: PQ, op: OpBytes { 0x3a, 0x22, 0o0 } }, Optab { as: APINSRQ, ytab: yinsr, prefix: PQ3, op: OpBytes { 0x3a, 0x22, 0o0 } }, Optab { as: APMADDUBSW, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x04 } }, Optab { as: APMADDWL, ytab: ymm, prefix: PY1, op: OpBytes { 0xf5, PE, 0xf5 } }, Optab { as: APMAXSB, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x3c } }, Optab { as: APMAXSD, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x3d } }, Optab { as: APMAXSW, ytab: yxm, prefix: PE, op: OpBytes { 0xee } }, Optab { as: APMAXUB, ytab: yxm, prefix: PE, op: OpBytes { 0xde } }, Optab { as: APMAXUD, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x3f } }, Optab { as: APMAXUW, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x3e } }, Optab { as: APMINSB, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x38 } }, Optab { as: APMINSD, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x39 } }, Optab { as: APMINSW, ytab: yxm, prefix: PE, op: OpBytes { 0xea } }, Optab { as: APMINUB, ytab: yxm, prefix: PE, op: OpBytes { 0xda } }, Optab { as: APMINUD, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x3b } }, Optab { as: APMINUW, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x3a } }, Optab { as: APMOVMSKB, ytab: ymskb, prefix: PX, op: OpBytes { PE, 0xd7, 0xd7 } }, Optab { as: APMOVSXBD, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x21 } }, Optab { as: APMOVSXBQ, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x22 } }, Optab { as: APMOVSXBW, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x20 } }, Optab { as: APMOVSXDQ, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x25 } }, Optab { as: APMOVSXWD, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x23 } }, Optab { as: APMOVSXWQ, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x24 } }, Optab { as: APMOVZXBD, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x31 } }, Optab { as: APMOVZXBQ, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x32 } }, Optab { as: APMOVZXBW, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x30 } }, Optab { as: APMOVZXDQ, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x35 } }, Optab { as: APMOVZXWD, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x33 } }, Optab { as: APMOVZXWQ, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x34 } }, Optab { as: APMULDQ, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x28 } }, Optab { as: APMULHRSW, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x0b } }, Optab { as: APMULHUW, ytab: ymm, prefix: PY1, op: OpBytes { 0xe4, PE, 0xe4 } }, Optab { as: APMULHW, ytab: ymm, prefix: PY1, op: OpBytes { 0xe5, PE, 0xe5 } }, Optab { as: APMULLD, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x40 } }, Optab { as: APMULLW, ytab: ymm, prefix: PY1, op: OpBytes { 0xd5, PE, 0xd5 } }, Optab { as: APMULULQ, ytab: ymm, prefix: PY1, op: OpBytes { 0xf4, PE, 0xf4 } }, Optab { as: APOPAL, ytab: ynone, prefix: P32, op: OpBytes { 0x61 } }, Optab { as: APOPAW, ytab: ynone, prefix: PE, op: OpBytes { 0x61 } }, Optab { as: APOPCNTW, ytab: yml_rl, prefix: PEF3, op: OpBytes { 0xb8 } }, Optab { as: APOPCNTL, ytab: yml_rl, prefix: PF3, op: OpBytes { 0xb8 } }, Optab { as: APOPCNTQ, ytab: yml_rl, prefix: PFW, op: OpBytes { 0xb8 } }, Optab { as: APOPFL, ytab: ynone, prefix: P32, op: OpBytes { 0x9d } }, Optab { as: APOPFQ, ytab: ynone, prefix: PY, op: OpBytes { 0x9d } }, Optab { as: APOPFW, ytab: ynone, prefix: PE, op: OpBytes { 0x9d } }, Optab { as: APOPL, ytab: ypopl, prefix: P32, op: OpBytes { 0x58, 0x8f, 0o0 } }, Optab { as: APOPQ, ytab: ypopl, prefix: PY, op: OpBytes { 0x58, 0x8f, 0o0 } }, Optab { as: APOPW, ytab: ypopl, prefix: PE, op: OpBytes { 0x58, 0x8f, 0o0 } }, Optab { as: APOR, ytab: ymm, prefix: PY1, op: OpBytes { 0xeb, PE, 0xeb } }, Optab { as: APSADBW, ytab: yxm, prefix: PQ, op: OpBytes { 0xf6 } }, Optab { as: APSHUFHW, ytab: yxshuf, prefix: PF3, op: OpBytes { 0x70, 0o0 } }, Optab { as: APSHUFL, ytab: yxshuf, prefix: PQ, op: OpBytes { 0x70, 0o0 } }, Optab { as: APSHUFLW, ytab: yxshuf, prefix: PF2, op: OpBytes { 0x70, 0o0 } }, Optab { as: APSHUFW, ytab: ymshuf, prefix: PM, op: OpBytes { 0x70, 0o0 } }, Optab { as: APSHUFB, ytab: ymshufb, prefix: PQ, op: OpBytes { 0x38, 0x00 } }, Optab { as: APSIGNB, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x08 } }, Optab { as: APSIGND, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x0a } }, Optab { as: APSIGNW, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x09 } }, Optab { as: APSLLO, ytab: ypsdq, prefix: PQ, op: OpBytes { 0x73, 0o7 } }, Optab { as: APSLLL, ytab: yps, prefix: PY3, op: OpBytes { 0xf2, 0x72, 0o6, PE, 0xf2, PE, 0x72, 0o6 } }, Optab { as: APSLLQ, ytab: yps, prefix: PY3, op: OpBytes { 0xf3, 0x73, 0o6, PE, 0xf3, PE, 0x73, 0o6 } }, Optab { as: APSLLW, ytab: yps, prefix: PY3, op: OpBytes { 0xf1, 0x71, 0o6, PE, 0xf1, PE, 0x71, 0o6 } }, Optab { as: APSRAL, ytab: yps, prefix: PY3, op: OpBytes { 0xe2, 0x72, 0o4, PE, 0xe2, PE, 0x72, 0o4 } }, Optab { as: APSRAW, ytab: yps, prefix: PY3, op: OpBytes { 0xe1, 0x71, 0o4, PE, 0xe1, PE, 0x71, 0o4 } }, Optab { as: APSRLO, ytab: ypsdq, prefix: PQ, op: OpBytes { 0x73, 0o3 } }, Optab { as: APSRLL, ytab: yps, prefix: PY3, op: OpBytes { 0xd2, 0x72, 0o2, PE, 0xd2, PE, 0x72, 0o2 } }, Optab { as: APSRLQ, ytab: yps, prefix: PY3, op: OpBytes { 0xd3, 0x73, 0o2, PE, 0xd3, PE, 0x73, 0o2 } }, Optab { as: APSRLW, ytab: yps, prefix: PY3, op: OpBytes { 0xd1, 0x71, 0o2, PE, 0xd1, PE, 0x71, 0o2 } }, Optab { as: APSUBB, ytab: yxm, prefix: PE, op: OpBytes { 0xf8 } }, Optab { as: APSUBL, ytab: yxm, prefix: PE, op: OpBytes { 0xfa } }, Optab { as: APSUBQ, ytab: yxm, prefix: PE, op: OpBytes { 0xfb } }, Optab { as: APSUBSB, ytab: yxm, prefix: PE, op: OpBytes { 0xe8 } }, Optab { as: APSUBSW, ytab: yxm, prefix: PE, op: OpBytes { 0xe9 } }, Optab { as: APSUBUSB, ytab: yxm, prefix: PE, op: OpBytes { 0xd8 } }, Optab { as: APSUBUSW, ytab: yxm, prefix: PE, op: OpBytes { 0xd9 } }, Optab { as: APSUBW, ytab: yxm, prefix: PE, op: OpBytes { 0xf9 } }, Optab { as: APTEST, ytab: yxm_q4, prefix: PQ4, op: OpBytes { 0x17 } }, Optab { as: APUNPCKHBW, ytab: ymm, prefix: PY1, op: OpBytes { 0x68, PE, 0x68 } }, Optab { as: APUNPCKHLQ, ytab: ymm, prefix: PY1, op: OpBytes { 0x6a, PE, 0x6a } }, Optab { as: APUNPCKHQDQ, ytab: yxm, prefix: PE, op: OpBytes { 0x6d } }, Optab { as: APUNPCKHWL, ytab: ymm, prefix: PY1, op: OpBytes { 0x69, PE, 0x69 } }, Optab { as: APUNPCKLBW, ytab: ymm, prefix: PY1, op: OpBytes { 0x60, PE, 0x60 } }, Optab { as: APUNPCKLLQ, ytab: ymm, prefix: PY1, op: OpBytes { 0x62, PE, 0x62 } }, Optab { as: APUNPCKLQDQ, ytab: yxm, prefix: PE, op: OpBytes { 0x6c } }, Optab { as: APUNPCKLWL, ytab: ymm, prefix: PY1, op: OpBytes { 0x61, PE, 0x61 } }, Optab { as: APUSHAL, ytab: ynone, prefix: P32, op: OpBytes { 0x60 } }, Optab { as: APUSHAW, ytab: ynone, prefix: PE, op: OpBytes { 0x60 } }, Optab { as: APUSHFL, ytab: ynone, prefix: P32, op: OpBytes { 0x9c } }, Optab { as: APUSHFQ, ytab: ynone, prefix: PY, op: OpBytes { 0x9c } }, Optab { as: APUSHFW, ytab: ynone, prefix: PE, op: OpBytes { 0x9c } }, Optab { as: APUSHL, ytab: ypushl, prefix: P32, op: OpBytes { 0x50, 0xff, 0o6, 0x6a, 0x68 } }, Optab { as: APUSHQ, ytab: ypushl, prefix: PY, op: OpBytes { 0x50, 0xff, 0o6, 0x6a, 0x68 } }, Optab { as: APUSHW, ytab: ypushl, prefix: PE, op: OpBytes { 0x50, 0xff, 0o6, 0x6a, 0x68 } }, Optab { as: APXOR, ytab: ymm, prefix: PY1, op: OpBytes { 0xef, PE, 0xef } }, Optab { as: AQUAD, ytab: ybyte, prefix: PX, op: OpBytes { 8 } }, Optab { as: ARCLB, ytab: yshb, prefix: PB, op: OpBytes { 0xd0, 0o2, 0xc0, 0o2, 0xd2, 0o2 } }, Optab { as: ARCLL, ytab: yshl, prefix: PX, op: OpBytes { 0xd1, 0o2, 0xc1, 0o2, 0xd3, 0o2, 0xd3, 0o2 } }, Optab { as: ARCLQ, ytab: yshl, prefix: PW, op: OpBytes { 0xd1, 0o2, 0xc1, 0o2, 0xd3, 0o2, 0xd3, 0o2 } }, Optab { as: ARCLW, ytab: yshl, prefix: PE, op: OpBytes { 0xd1, 0o2, 0xc1, 0o2, 0xd3, 0o2, 0xd3, 0o2 } }, Optab { as: ARCPPS, ytab: yxm, prefix: PM, op: OpBytes { 0x53 } }, Optab { as: ARCPSS, ytab: yxm, prefix: PF3, op: OpBytes { 0x53 } }, Optab { as: ARCRB, ytab: yshb, prefix: PB, op: OpBytes { 0xd0, 0o3, 0xc0, 0o3, 0xd2, 0o3 } }, Optab { as: ARCRL, ytab: yshl, prefix: PX, op: OpBytes { 0xd1, 0o3, 0xc1, 0o3, 0xd3, 0o3, 0xd3, 0o3 } }, Optab { as: ARCRQ, ytab: yshl, prefix: PW, op: OpBytes { 0xd1, 0o3, 0xc1, 0o3, 0xd3, 0o3, 0xd3, 0o3 } }, Optab { as: ARCRW, ytab: yshl, prefix: PE, op: OpBytes { 0xd1, 0o3, 0xc1, 0o3, 0xd3, 0o3, 0xd3, 0o3 } }, Optab { as: AREP, ytab: ynone, prefix: PX, op: OpBytes { 0xf3 } }, Optab { as: AREPN, ytab: ynone, prefix: PX, op: OpBytes { 0xf2 } }, Optab { as: obj::ARET, ytab: ynone, prefix: PX, op: OpBytes { 0xc3 } }, Optab { as: ARETFW, ytab: yret, prefix: PE, op: OpBytes { 0xcb, 0xca } }, Optab { as: ARETFL, ytab: yret, prefix: PX, op: OpBytes { 0xcb, 0xca } }, Optab { as: ARETFQ, ytab: yret, prefix: PW, op: OpBytes { 0xcb, 0xca } }, Optab { as: AROLB, ytab: yshb, prefix: PB, op: OpBytes { 0xd0, 0o0, 0xc0, 0o0, 0xd2, 0o0 } }, Optab { as: AROLL, ytab: yshl, prefix: PX, op: OpBytes { 0xd1, 0o0, 0xc1, 0o0, 0xd3, 0o0, 0xd3, 0o0 } }, Optab { as: AROLQ, ytab: yshl, prefix: PW, op: OpBytes { 0xd1, 0o0, 0xc1, 0o0, 0xd3, 0o0, 0xd3, 0o0 } }, Optab { as: AROLW, ytab: yshl, prefix: PE, op: OpBytes { 0xd1, 0o0, 0xc1, 0o0, 0xd3, 0o0, 0xd3, 0o0 } }, Optab { as: ARORB, ytab: yshb, prefix: PB, op: OpBytes { 0xd0, 0o1, 0xc0, 0o1, 0xd2, 0o1 } }, Optab { as: ARORL, ytab: yshl, prefix: PX, op: OpBytes { 0xd1, 0o1, 0xc1, 0o1, 0xd3, 0o1, 0xd3, 0o1 } }, Optab { as: ARORQ, ytab: yshl, prefix: PW, op: OpBytes { 0xd1, 0o1, 0xc1, 0o1, 0xd3, 0o1, 0xd3, 0o1 } }, Optab { as: ARORW, ytab: yshl, prefix: PE, op: OpBytes { 0xd1, 0o1, 0xc1, 0o1, 0xd3, 0o1, 0xd3, 0o1 } }, Optab { as: ARSQRTPS, ytab: yxm, prefix: PM, op: OpBytes { 0x52 } }, Optab { as: ARSQRTSS, ytab: yxm, prefix: PF3, op: OpBytes { 0x52 } }, Optab { as: ASAHF, ytab: ynone, prefix: PX, op: OpBytes { 0x9e, 0o0, 0x86, 0xe0, 0x50, 0x9d } }, Optab { as: ASALB, ytab: yshb, prefix: PB, op: OpBytes { 0xd0, 0o4, 0xc0, 0o4, 0xd2, 0o4 } }, Optab { as: ASALL, ytab: yshl, prefix: PX, op: OpBytes { 0xd1, 0o4, 0xc1, 0o4, 0xd3, 0o4, 0xd3, 0o4 } }, Optab { as: ASALQ, ytab: yshl, prefix: PW, op: OpBytes { 0xd1, 0o4, 0xc1, 0o4, 0xd3, 0o4, 0xd3, 0o4 } }, Optab { as: ASALW, ytab: yshl, prefix: PE, op: OpBytes { 0xd1, 0o4, 0xc1, 0o4, 0xd3, 0o4, 0xd3, 0o4 } }, Optab { as: ASARB, ytab: yshb, prefix: PB, op: OpBytes { 0xd0, 0o7, 0xc0, 0o7, 0xd2, 0o7 } }, Optab { as: ASARL, ytab: yshl, prefix: PX, op: OpBytes { 0xd1, 0o7, 0xc1, 0o7, 0xd3, 0o7, 0xd3, 0o7 } }, Optab { as: ASARQ, ytab: yshl, prefix: PW, op: OpBytes { 0xd1, 0o7, 0xc1, 0o7, 0xd3, 0o7, 0xd3, 0o7 } }, Optab { as: ASARW, ytab: yshl, prefix: PE, op: OpBytes { 0xd1, 0o7, 0xc1, 0o7, 0xd3, 0o7, 0xd3, 0o7 } }, Optab { as: ASBBB, ytab: yxorb, prefix: PB, op: OpBytes { 0x1c, 0x80, 0o3, 0x18, 0x1a } }, Optab { as: ASBBL, ytab: yaddl, prefix: PX, op: OpBytes { 0x83, 0o3, 0x1d, 0x81, 0o3, 0x19, 0x1b } }, Optab { as: ASBBQ, ytab: yaddl, prefix: PW, op: OpBytes { 0x83, 0o3, 0x1d, 0x81, 0o3, 0x19, 0x1b } }, Optab { as: ASBBW, ytab: yaddl, prefix: PE, op: OpBytes { 0x83, 0o3, 0x1d, 0x81, 0o3, 0x19, 0x1b } }, Optab { as: ASCASB, ytab: ynone, prefix: PB, op: OpBytes { 0xae } }, Optab { as: ASCASL, ytab: ynone, prefix: PX, op: OpBytes { 0xaf } }, Optab { as: ASCASQ, ytab: ynone, prefix: PW, op: OpBytes { 0xaf } }, Optab { as: ASCASW, ytab: ynone, prefix: PE, op: OpBytes { 0xaf } }, Optab { as: ASETCC, ytab: yscond, prefix: PB, op: OpBytes { 0x0f, 0x93, 0o0 } }, Optab { as: ASETCS, ytab: yscond, prefix: PB, op: OpBytes { 0x0f, 0x92, 0o0 } }, Optab { as: ASETEQ, ytab: yscond, prefix: PB, op: OpBytes { 0x0f, 0x94, 0o0 } }, Optab { as: ASETGE, ytab: yscond, prefix: PB, op: OpBytes { 0x0f, 0x9d, 0o0 } }, Optab { as: ASETGT, ytab: yscond, prefix: PB, op: OpBytes { 0x0f, 0x9f, 0o0 } }, Optab { as: ASETHI, ytab: yscond, prefix: PB, op: OpBytes { 0x0f, 0x97, 0o0 } }, Optab { as: ASETLE, ytab: yscond, prefix: PB, op: OpBytes { 0x0f, 0x9e, 0o0 } }, Optab { as: ASETLS, ytab: yscond, prefix: PB, op: OpBytes { 0x0f, 0x96, 0o0 } }, Optab { as: ASETLT, ytab: yscond, prefix: PB, op: OpBytes { 0x0f, 0x9c, 0o0 } }, Optab { as: ASETMI, ytab: yscond, prefix: PB, op: OpBytes { 0x0f, 0x98, 0o0 } }, Optab { as: ASETNE, ytab: yscond, prefix: PB, op: OpBytes { 0x0f, 0x95, 0o0 } }, Optab { as: ASETOC, ytab: yscond, prefix: PB, op: OpBytes { 0x0f, 0x91, 0o0 } }, Optab { as: ASETOS, ytab: yscond, prefix: PB, op: OpBytes { 0x0f, 0x90, 0o0 } }, Optab { as: ASETPC, ytab: yscond, prefix: PB, op: OpBytes { 0x0f, 0x9b, 0o0 } }, Optab { as: ASETPL, ytab: yscond, prefix: PB, op: OpBytes { 0x0f, 0x99, 0o0 } }, Optab { as: ASETPS, ytab: yscond, prefix: PB, op: OpBytes { 0x0f, 0x9a, 0o0 } }, Optab { as: ASHLB, ytab: yshb, prefix: PB, op: OpBytes { 0xd0, 0o4, 0xc0, 0o4, 0xd2, 0o4 } }, Optab { as: ASHLL, ytab: yshl, prefix: PX, op: OpBytes { 0xd1, 0o4, 0xc1, 0o4, 0xd3, 0o4, 0xd3, 0o4 } }, Optab { as: ASHLQ, ytab: yshl, prefix: PW, op: OpBytes { 0xd1, 0o4, 0xc1, 0o4, 0xd3, 0o4, 0xd3, 0o4 } }, Optab { as: ASHLW, ytab: yshl, prefix: PE, op: OpBytes { 0xd1, 0o4, 0xc1, 0o4, 0xd3, 0o4, 0xd3, 0o4 } }, Optab { as: ASHRB, ytab: yshb, prefix: PB, op: OpBytes { 0xd0, 0o5, 0xc0, 0o5, 0xd2, 0o5 } }, Optab { as: ASHRL, ytab: yshl, prefix: PX, op: OpBytes { 0xd1, 0o5, 0xc1, 0o5, 0xd3, 0o5, 0xd3, 0o5 } }, Optab { as: ASHRQ, ytab: yshl, prefix: PW, op: OpBytes { 0xd1, 0o5, 0xc1, 0o5, 0xd3, 0o5, 0xd3, 0o5 } }, Optab { as: ASHRW, ytab: yshl, prefix: PE, op: OpBytes { 0xd1, 0o5, 0xc1, 0o5, 0xd3, 0o5, 0xd3, 0o5 } }, Optab { as: ASHUFPD, ytab: yxshuf, prefix: PQ, op: OpBytes { 0xc6, 0o0 } }, Optab { as: ASHUFPS, ytab: yxshuf, prefix: PM, op: OpBytes { 0xc6, 0o0 } }, Optab { as: ASQRTPD, ytab: yxm, prefix: PE, op: OpBytes { 0x51 } }, Optab { as: ASQRTPS, ytab: yxm, prefix: PM, op: OpBytes { 0x51 } }, Optab { as: ASQRTSD, ytab: yxm, prefix: PF2, op: OpBytes { 0x51 } }, Optab { as: ASQRTSS, ytab: yxm, prefix: PF3, op: OpBytes { 0x51 } }, Optab { as: ASTC, ytab: ynone, prefix: PX, op: OpBytes { 0xf9 } }, Optab { as: ASTD, ytab: ynone, prefix: PX, op: OpBytes { 0xfd } }, Optab { as: ASTI, ytab: ynone, prefix: PX, op: OpBytes { 0xfb } }, Optab { as: ASTMXCSR, ytab: ysvrs_om, prefix: PM, op: OpBytes { 0xae, 0o3, 0xae, 0o3 } }, Optab { as: ASTOSB, ytab: ynone, prefix: PB, op: OpBytes { 0xaa } }, Optab { as: ASTOSL, ytab: ynone, prefix: PX, op: OpBytes { 0xab } }, Optab { as: ASTOSQ, ytab: ynone, prefix: PW, op: OpBytes { 0xab } }, Optab { as: ASTOSW, ytab: ynone, prefix: PE, op: OpBytes { 0xab } }, Optab { as: ASUBB, ytab: yxorb, prefix: PB, op: OpBytes { 0x2c, 0x80, 0o5, 0x28, 0x2a } }, Optab { as: ASUBL, ytab: yaddl, prefix: PX, op: OpBytes { 0x83, 0o5, 0x2d, 0x81, 0o5, 0x29, 0x2b } }, Optab { as: ASUBPD, ytab: yxm, prefix: PE, op: OpBytes { 0x5c } }, Optab { as: ASUBPS, ytab: yxm, prefix: PM, op: OpBytes { 0x5c } }, Optab { as: ASUBQ, ytab: yaddl, prefix: PW, op: OpBytes { 0x83, 0o5, 0x2d, 0x81, 0o5, 0x29, 0x2b } }, Optab { as: ASUBSD, ytab: yxm, prefix: PF2, op: OpBytes { 0x5c } }, Optab { as: ASUBSS, ytab: yxm, prefix: PF3, op: OpBytes { 0x5c } }, Optab { as: ASUBW, ytab: yaddl, prefix: PE, op: OpBytes { 0x83, 0o5, 0x2d, 0x81, 0o5, 0x29, 0x2b } }, Optab { as: ASWAPGS, ytab: ynone, prefix: PM, op: OpBytes { 0x01, 0xf8 } }, Optab { as: ASYSCALL, ytab: ynone, prefix: PX, op: OpBytes { 0x0f, 0x05 } }, Optab { as: ATESTB, ytab: yxorb, prefix: PB, op: OpBytes { 0xa8, 0xf6, 0o0, 0x84, 0x84 } }, Optab { as: ATESTL, ytab: ytestl, prefix: PX, op: OpBytes { 0xa9, 0xf7, 0o0, 0x85, 0x85 } }, Optab { as: ATESTQ, ytab: ytestl, prefix: PW, op: OpBytes { 0xa9, 0xf7, 0o0, 0x85, 0x85 } }, Optab { as: ATESTW, ytab: ytestl, prefix: PE, op: OpBytes { 0xa9, 0xf7, 0o0, 0x85, 0x85 } }, Optab { as: ATPAUSE, ytab: ywrfsbase, prefix: PQ, op: OpBytes { 0xae, 0o6 } }, Optab { as: obj::ATEXT, ytab: ytext, prefix: PX, op: OpBytes::zero() }, Optab { as: AUCOMISD, ytab: yxm, prefix: PE, op: OpBytes { 0x2e } }, Optab { as: AUCOMISS, ytab: yxm, prefix: PM, op: OpBytes { 0x2e } }, Optab { as: AUNPCKHPD, ytab: yxm, prefix: PE, op: OpBytes { 0x15 } }, Optab { as: AUNPCKHPS, ytab: yxm, prefix: PM, op: OpBytes { 0x15 } }, Optab { as: AUNPCKLPD, ytab: yxm, prefix: PE, op: OpBytes { 0x14 } }, Optab { as: AUNPCKLPS, ytab: yxm, prefix: PM, op: OpBytes { 0x14 } }, Optab { as: AUMONITOR, ytab: ywrfsbase, prefix: PF3, op: OpBytes { 0xae, 0o6 } }, Optab { as: AVERR, ytab: ydivl, prefix: PM, op: OpBytes { 0x00, 0o4 } }, Optab { as: AVERW, ytab: ydivl, prefix: PM, op: OpBytes { 0x00, 0o5 } }, Optab { as: AWAIT, ytab: ynone, prefix: PX, op: OpBytes { 0x9b } }, Optab { as: AWORD, ytab: ybyte, prefix: PX, op: OpBytes { 2 } }, Optab { as: AXCHGB, ytab: yml_mb, prefix: PB, op: OpBytes { 0x86, 0x86 } }, Optab { as: AXCHGL, ytab: yxchg, prefix: PX, op: OpBytes { 0x90, 0x90, 0x87, 0x87 } }, Optab { as: AXCHGQ, ytab: yxchg, prefix: PW, op: OpBytes { 0x90, 0x90, 0x87, 0x87 } }, Optab { as: AXCHGW, ytab: yxchg, prefix: PE, op: OpBytes { 0x90, 0x90, 0x87, 0x87 } }, Optab { as: AXLAT, ytab: ynone, prefix: PX, op: OpBytes { 0xd7 } }, Optab { as: AXORB, ytab: yxorb, prefix: PB, op: OpBytes { 0x34, 0x80, 0o6, 0x30, 0x32 } }, Optab { as: AXORL, ytab: yaddl, prefix: PX, op: OpBytes { 0x83, 0o6, 0x35, 0x81, 0o6, 0x31, 0x33 } }, Optab { as: AXORPD, ytab: yxm, prefix: PE, op: OpBytes { 0x57 } }, Optab { as: AXORPS, ytab: yxm, prefix: PM, op: OpBytes { 0x57 } }, Optab { as: AXORQ, ytab: yaddl, prefix: PW, op: OpBytes { 0x83, 0o6, 0x35, 0x81, 0o6, 0x31, 0x33 } }, Optab { as: AXORW, ytab: yaddl, prefix: PE, op: OpBytes { 0x83, 0o6, 0x35, 0x81, 0o6, 0x31, 0x33 } }, Optab { as: AFMOVB, ytab: yfmvx, prefix: PX, op: OpBytes { 0xdf, 0o4 } }, Optab { as: AFMOVBP, ytab: yfmvp, prefix: PX, op: OpBytes { 0xdf, 0o6 } }, Optab { as: AFMOVD, ytab: yfmvd, prefix: PX, op: OpBytes { 0xdd, 0o0, 0xdd, 0o2, 0xd9, 0o0, 0xdd, 0o2 } }, Optab { as: AFMOVDP, ytab: yfmvdp, prefix: PX, op: OpBytes { 0xdd, 0o3, 0xdd, 0o3 } }, Optab { as: AFMOVF, ytab: yfmvf, prefix: PX, op: OpBytes { 0xd9, 0o0, 0xd9, 0o2 } }, Optab { as: AFMOVFP, ytab: yfmvp, prefix: PX, op: OpBytes { 0xd9, 0o3 } }, Optab { as: AFMOVL, ytab: yfmvf, prefix: PX, op: OpBytes { 0xdb, 0o0, 0xdb, 0o2 } }, Optab { as: AFMOVLP, ytab: yfmvp, prefix: PX, op: OpBytes { 0xdb, 0o3 } }, Optab { as: AFMOVV, ytab: yfmvx, prefix: PX, op: OpBytes { 0xdf, 0o5 } }, Optab { as: AFMOVVP, ytab: yfmvp, prefix: PX, op: OpBytes { 0xdf, 0o7 } }, Optab { as: AFMOVW, ytab: yfmvf, prefix: PX, op: OpBytes { 0xdf, 0o0, 0xdf, 0o2 } }, Optab { as: AFMOVWP, ytab: yfmvp, prefix: PX, op: OpBytes { 0xdf, 0o3 } }, Optab { as: AFMOVX, ytab: yfmvx, prefix: PX, op: OpBytes { 0xdb, 0o5 } }, Optab { as: AFMOVXP, ytab: yfmvp, prefix: PX, op: OpBytes { 0xdb, 0o7 } }, Optab { as: AFCMOVCC, ytab: yfcmv, prefix: PX, op: OpBytes { 0xdb, 0o0 } }, Optab { as: AFCMOVCS, ytab: yfcmv, prefix: PX, op: OpBytes { 0xda, 0o0 } }, Optab { as: AFCMOVEQ, ytab: yfcmv, prefix: PX, op: OpBytes { 0xda, 0o1 } }, Optab { as: AFCMOVHI, ytab: yfcmv, prefix: PX, op: OpBytes { 0xdb, 0o2 } }, Optab { as: AFCMOVLS, ytab: yfcmv, prefix: PX, op: OpBytes { 0xda, 0o2 } }, Optab { as: AFCMOVB, ytab: yfcmv, prefix: PX, op: OpBytes { 0xda, 0o0 } }, Optab { as: AFCMOVBE, ytab: yfcmv, prefix: PX, op: OpBytes { 0xda, 0o2 } }, Optab { as: AFCMOVNB, ytab: yfcmv, prefix: PX, op: OpBytes { 0xdb, 0o0 } }, Optab { as: AFCMOVNBE, ytab: yfcmv, prefix: PX, op: OpBytes { 0xdb, 0o2 } }, Optab { as: AFCMOVE, ytab: yfcmv, prefix: PX, op: OpBytes { 0xda, 0o1 } }, Optab { as: AFCMOVNE, ytab: yfcmv, prefix: PX, op: OpBytes { 0xdb, 0o1 } }, Optab { as: AFCMOVNU, ytab: yfcmv, prefix: PX, op: OpBytes { 0xdb, 0o3 } }, Optab { as: AFCMOVU, ytab: yfcmv, prefix: PX, op: OpBytes { 0xda, 0o3 } }, Optab { as: AFCMOVUN, ytab: yfcmv, prefix: PX, op: OpBytes { 0xda, 0o3 } }, Optab { as: AFCOMD, ytab: yfadd, prefix: PX, op: OpBytes { 0xdc, 0o2, 0xd8, 0o2, 0xdc, 0o2 } }, Optab { as: AFCOMDP, ytab: yfadd, prefix: PX, op: OpBytes { 0xdc, 0o3, 0xd8, 0o3, 0xdc, 0o3 } }, Optab { as: AFCOMDPP, ytab: ycompp, prefix: PX, op: OpBytes { 0xde, 0o3 } }, Optab { as: AFCOMF, ytab: yfmvx, prefix: PX, op: OpBytes { 0xd8, 0o2 } }, Optab { as: AFCOMFP, ytab: yfmvx, prefix: PX, op: OpBytes { 0xd8, 0o3 } }, Optab { as: AFCOMI, ytab: yfcmv, prefix: PX, op: OpBytes { 0xdb, 0o6 } }, Optab { as: AFCOMIP, ytab: yfcmv, prefix: PX, op: OpBytes { 0xdf, 0o6 } }, Optab { as: AFCOML, ytab: yfmvx, prefix: PX, op: OpBytes { 0xda, 0o2 } }, Optab { as: AFCOMLP, ytab: yfmvx, prefix: PX, op: OpBytes { 0xda, 0o3 } }, Optab { as: AFCOMW, ytab: yfmvx, prefix: PX, op: OpBytes { 0xde, 0o2 } }, Optab { as: AFCOMWP, ytab: yfmvx, prefix: PX, op: OpBytes { 0xde, 0o3 } }, Optab { as: AFUCOM, ytab: ycompp, prefix: PX, op: OpBytes { 0xdd, 0o4 } }, Optab { as: AFUCOMI, ytab: ycompp, prefix: PX, op: OpBytes { 0xdb, 0o5 } }, Optab { as: AFUCOMIP, ytab: ycompp, prefix: PX, op: OpBytes { 0xdf, 0o5 } }, Optab { as: AFUCOMP, ytab: ycompp, prefix: PX, op: OpBytes { 0xdd, 0o5 } }, Optab { as: AFUCOMPP, ytab: ycompp, prefix: PX, op: OpBytes { 0xda, 13 } }, Optab { as: AFADDDP, ytab: ycompp, prefix: PX, op: OpBytes { 0xde, 0o0 } }, Optab { as: AFADDW, ytab: yfmvx, prefix: PX, op: OpBytes { 0xde, 0o0 } }, Optab { as: AFADDL, ytab: yfmvx, prefix: PX, op: OpBytes { 0xda, 0o0 } }, Optab { as: AFADDF, ytab: yfmvx, prefix: PX, op: OpBytes { 0xd8, 0o0 } }, Optab { as: AFADDD, ytab: yfadd, prefix: PX, op: OpBytes { 0xdc, 0o0, 0xd8, 0o0, 0xdc, 0o0 } }, Optab { as: AFMULDP, ytab: ycompp, prefix: PX, op: OpBytes { 0xde, 0o1 } }, Optab { as: AFMULW, ytab: yfmvx, prefix: PX, op: OpBytes { 0xde, 0o1 } }, Optab { as: AFMULL, ytab: yfmvx, prefix: PX, op: OpBytes { 0xda, 0o1 } }, Optab { as: AFMULF, ytab: yfmvx, prefix: PX, op: OpBytes { 0xd8, 0o1 } }, Optab { as: AFMULD, ytab: yfadd, prefix: PX, op: OpBytes { 0xdc, 0o1, 0xd8, 0o1, 0xdc, 0o1 } }, Optab { as: AFSUBDP, ytab: ycompp, prefix: PX, op: OpBytes { 0xde, 0o5 } }, Optab { as: AFSUBW, ytab: yfmvx, prefix: PX, op: OpBytes { 0xde, 0o4 } }, Optab { as: AFSUBL, ytab: yfmvx, prefix: PX, op: OpBytes { 0xda, 0o4 } }, Optab { as: AFSUBF, ytab: yfmvx, prefix: PX, op: OpBytes { 0xd8, 0o4 } }, Optab { as: AFSUBD, ytab: yfadd, prefix: PX, op: OpBytes { 0xdc, 0o4, 0xd8, 0o4, 0xdc, 0o5 } }, Optab { as: AFSUBRDP, ytab: ycompp, prefix: PX, op: OpBytes { 0xde, 0o4 } }, Optab { as: AFSUBRW, ytab: yfmvx, prefix: PX, op: OpBytes { 0xde, 0o5 } }, Optab { as: AFSUBRL, ytab: yfmvx, prefix: PX, op: OpBytes { 0xda, 0o5 } }, Optab { as: AFSUBRF, ytab: yfmvx, prefix: PX, op: OpBytes { 0xd8, 0o5 } }, Optab { as: AFSUBRD, ytab: yfadd, prefix: PX, op: OpBytes { 0xdc, 0o5, 0xd8, 0o5, 0xdc, 0o4 } }, Optab { as: AFDIVDP, ytab: ycompp, prefix: PX, op: OpBytes { 0xde, 0o7 } }, Optab { as: AFDIVW, ytab: yfmvx, prefix: PX, op: OpBytes { 0xde, 0o6 } }, Optab { as: AFDIVL, ytab: yfmvx, prefix: PX, op: OpBytes { 0xda, 0o6 } }, Optab { as: AFDIVF, ytab: yfmvx, prefix: PX, op: OpBytes { 0xd8, 0o6 } }, Optab { as: AFDIVD, ytab: yfadd, prefix: PX, op: OpBytes { 0xdc, 0o6, 0xd8, 0o6, 0xdc, 0o7 } }, Optab { as: AFDIVRDP, ytab: ycompp, prefix: PX, op: OpBytes { 0xde, 0o6 } }, Optab { as: AFDIVRW, ytab: yfmvx, prefix: PX, op: OpBytes { 0xde, 0o7 } }, Optab { as: AFDIVRL, ytab: yfmvx, prefix: PX, op: OpBytes { 0xda, 0o7 } }, Optab { as: AFDIVRF, ytab: yfmvx, prefix: PX, op: OpBytes { 0xd8, 0o7 } }, Optab { as: AFDIVRD, ytab: yfadd, prefix: PX, op: OpBytes { 0xdc, 0o7, 0xd8, 0o7, 0xdc, 0o6 } }, Optab { as: AFXCHD, ytab: yfxch, prefix: PX, op: OpBytes { 0xd9, 0o1, 0xd9, 0o1 } }, Optab { as: AFFREE, ytab: nil, prefix: 0, op: OpBytes::zero() }, Optab { as: AFLDCW, ytab: ysvrs_mo, prefix: PX, op: OpBytes { 0xd9, 0o5, 0xd9, 0o5 } }, Optab { as: AFLDENV, ytab: ysvrs_mo, prefix: PX, op: OpBytes { 0xd9, 0o4, 0xd9, 0o4 } }, Optab { as: AFRSTOR, ytab: ysvrs_mo, prefix: PX, op: OpBytes { 0xdd, 0o4, 0xdd, 0o4 } }, Optab { as: AFSAVE, ytab: ysvrs_om, prefix: PX, op: OpBytes { 0xdd, 0o6, 0xdd, 0o6 } }, Optab { as: AFSTCW, ytab: ysvrs_om, prefix: PX, op: OpBytes { 0xd9, 0o7, 0xd9, 0o7 } }, Optab { as: AFSTENV, ytab: ysvrs_om, prefix: PX, op: OpBytes { 0xd9, 0o6, 0xd9, 0o6 } }, Optab { as: AFSTSW, ytab: ystsw, prefix: PX, op: OpBytes { 0xdd, 0o7, 0xdf, 0xe0 } }, Optab { as: AF2_XM1, ytab: ynone, prefix: PX, op: OpBytes { 0xd9, 0xf0 } }, Optab { as: AFABS, ytab: ynone, prefix: PX, op: OpBytes { 0xd9, 0xe1 } }, Optab { as: AFBLD, ytab: ysvrs_mo, prefix: PX, op: OpBytes { 0xdf, 0o4 } }, Optab { as: AFBSTP, ytab: yclflush, prefix: PX, op: OpBytes { 0xdf, 0o6 } }, Optab { as: AFCHS, ytab: ynone, prefix: PX, op: OpBytes { 0xd9, 0xe0 } }, Optab { as: AFCLEX, ytab: ynone, prefix: PX, op: OpBytes { 0xdb, 0xe2 } }, Optab { as: AFCOS, ytab: ynone, prefix: PX, op: OpBytes { 0xd9, 0xff } }, Optab { as: AFDECSTP, ytab: ynone, prefix: PX, op: OpBytes { 0xd9, 0xf6 } }, Optab { as: AFINCSTP, ytab: ynone, prefix: PX, op: OpBytes { 0xd9, 0xf7 } }, Optab { as: AFINIT, ytab: ynone, prefix: PX, op: OpBytes { 0xdb, 0xe3 } }, Optab { as: AFLD1, ytab: ynone, prefix: PX, op: OpBytes { 0xd9, 0xe8 } }, Optab { as: AFLDL2_E, ytab: ynone, prefix: PX, op: OpBytes { 0xd9, 0xea } }, Optab { as: AFLDL2_T, ytab: ynone, prefix: PX, op: OpBytes { 0xd9, 0xe9 } }, Optab { as: AFLDLG2, ytab: ynone, prefix: PX, op: OpBytes { 0xd9, 0xec } }, Optab { as: AFLDLN2, ytab: ynone, prefix: PX, op: OpBytes { 0xd9, 0xed } }, Optab { as: AFLDPI, ytab: ynone, prefix: PX, op: OpBytes { 0xd9, 0xeb } }, Optab { as: AFLDZ, ytab: ynone, prefix: PX, op: OpBytes { 0xd9, 0xee } }, Optab { as: AFNOP, ytab: ynone, prefix: PX, op: OpBytes { 0xd9, 0xd0 } }, Optab { as: AFPATAN, ytab: ynone, prefix: PX, op: OpBytes { 0xd9, 0xf3 } }, Optab { as: AFPREM, ytab: ynone, prefix: PX, op: OpBytes { 0xd9, 0xf8 } }, Optab { as: AFPREM1, ytab: ynone, prefix: PX, op: OpBytes { 0xd9, 0xf5 } }, Optab { as: AFPTAN, ytab: ynone, prefix: PX, op: OpBytes { 0xd9, 0xf2 } }, Optab { as: AFRNDINT, ytab: ynone, prefix: PX, op: OpBytes { 0xd9, 0xfc } }, Optab { as: AFSCALE, ytab: ynone, prefix: PX, op: OpBytes { 0xd9, 0xfd } }, Optab { as: AFSIN, ytab: ynone, prefix: PX, op: OpBytes { 0xd9, 0xfe } }, Optab { as: AFSINCOS, ytab: ynone, prefix: PX, op: OpBytes { 0xd9, 0xfb } }, Optab { as: AFSQRT, ytab: ynone, prefix: PX, op: OpBytes { 0xd9, 0xfa } }, Optab { as: AFTST, ytab: ynone, prefix: PX, op: OpBytes { 0xd9, 0xe4 } }, Optab { as: AFXAM, ytab: ynone, prefix: PX, op: OpBytes { 0xd9, 0xe5 } }, Optab { as: AFXTRACT, ytab: ynone, prefix: PX, op: OpBytes { 0xd9, 0xf4 } }, Optab { as: AFYL2_X, ytab: ynone, prefix: PX, op: OpBytes { 0xd9, 0xf1 } }, Optab { as: AFYL2_XP1, ytab: ynone, prefix: PX, op: OpBytes { 0xd9, 0xf9 } }, Optab { as: ACMPXCHGB, ytab: yrb_mb, prefix: PB, op: OpBytes { 0x0f, 0xb0 } }, Optab { as: ACMPXCHGL, ytab: yrl_ml, prefix: PX, op: OpBytes { 0x0f, 0xb1 } }, Optab { as: ACMPXCHGW, ytab: yrl_ml, prefix: PE, op: OpBytes { 0x0f, 0xb1 } }, Optab { as: ACMPXCHGQ, ytab: yrl_ml, prefix: PW, op: OpBytes { 0x0f, 0xb1 } }, Optab { as: ACMPXCHG8_B, ytab: yscond, prefix: PM, op: OpBytes { 0xc7, 0o1 } }, Optab { as: ACMPXCHG16_B, ytab: yscond, prefix: PW, op: OpBytes { 0x0f, 0xc7, 0o1 } }, Optab { as: AINVD, ytab: ynone, prefix: PM, op: OpBytes { 0x08 } }, Optab { as: AINVLPG, ytab: ydivb, prefix: PM, op: OpBytes { 0x01, 0o7 } }, Optab { as: AINVPCID, ytab: ycrc32l, prefix: PE, op: OpBytes { 0x0f, 0x38, 0x82, 0 } }, Optab { as: ALFENCE, ytab: ynone, prefix: PM, op: OpBytes { 0xae, 0xe8 } }, Optab { as: AMFENCE, ytab: ynone, prefix: PM, op: OpBytes { 0xae, 0xf0 } }, Optab { as: AMOVNTIL, ytab: yrl_ml, prefix: PM, op: OpBytes { 0xc3 } }, Optab { as: AMOVNTIQ, ytab: yrl_ml, prefix: PW, op: OpBytes { 0x0f, 0xc3 } }, Optab { as: ARDPKRU, ytab: ynone, prefix: PM, op: OpBytes { 0x01, 0xee, 0 } }, Optab { as: ARDMSR, ytab: ynone, prefix: PM, op: OpBytes { 0x32 } }, Optab { as: ARDPMC, ytab: ynone, prefix: PM, op: OpBytes { 0x33 } }, Optab { as: ARDTSC, ytab: ynone, prefix: PM, op: OpBytes { 0x31 } }, Optab { as: ARSM, ytab: ynone, prefix: PM, op: OpBytes { 0xaa } }, Optab { as: ASFENCE, ytab: ynone, prefix: PM, op: OpBytes { 0xae, 0xf8 } }, Optab { as: ASYSRET, ytab: ynone, prefix: PM, op: OpBytes { 0x07 } }, Optab { as: AWBINVD, ytab: ynone, prefix: PM, op: OpBytes { 0x09 } }, Optab { as: AWRMSR, ytab: ynone, prefix: PM, op: OpBytes { 0x30 } }, Optab { as: AWRPKRU, ytab: ynone, prefix: PM, op: OpBytes { 0x01, 0xef, 0 } }, Optab { as: AXADDB, ytab: yrb_mb, prefix: PB, op: OpBytes { 0x0f, 0xc0 } }, Optab { as: AXADDL, ytab: yrl_ml, prefix: PX, op: OpBytes { 0x0f, 0xc1 } }, Optab { as: AXADDQ, ytab: yrl_ml, prefix: PW, op: OpBytes { 0x0f, 0xc1 } }, Optab { as: AXADDW, ytab: yrl_ml, prefix: PE, op: OpBytes { 0x0f, 0xc1 } }, Optab { as: ACRC32_B, ytab: ycrc32b, prefix: PX, op: OpBytes { 0xf2, 0x0f, 0x38, 0xf0, 0 } }, Optab { as: ACRC32_L, ytab: ycrc32l, prefix: PX, op: OpBytes { 0xf2, 0x0f, 0x38, 0xf1, 0 } }, Optab { as: ACRC32_Q, ytab: ycrc32l, prefix: PW, op: OpBytes { 0xf2, 0x0f, 0x38, 0xf1, 0 } }, Optab { as: ACRC32_W, ytab: ycrc32l, prefix: PE, op: OpBytes { 0xf2, 0x0f, 0x38, 0xf1, 0 } }, Optab { as: APREFETCHT0, ytab: yprefetch, prefix: PM, op: OpBytes { 0x18, 0o1 } }, Optab { as: APREFETCHT1, ytab: yprefetch, prefix: PM, op: OpBytes { 0x18, 0o2 } }, Optab { as: APREFETCHT2, ytab: yprefetch, prefix: PM, op: OpBytes { 0x18, 0o3 } }, Optab { as: APREFETCHNTA, ytab: yprefetch, prefix: PM, op: OpBytes { 0x18, 0o0 } }, Optab { as: AMOVQL, ytab: yrl_ml, prefix: PX, op: OpBytes { 0x89 } }, Optab { as: obj::AUNDEF, ytab: ynone, prefix: PX, op: OpBytes { 0x0f, 0x0b } }, Optab { as: AAESENC, ytab: yaes, prefix: PQ, op: OpBytes { 0x38, 0xdc, 0 } }, Optab { as: AAESENCLAST, ytab: yaes, prefix: PQ, op: OpBytes { 0x38, 0xdd, 0 } }, Optab { as: AAESDEC, ytab: yaes, prefix: PQ, op: OpBytes { 0x38, 0xde, 0 } }, Optab { as: AAESDECLAST, ytab: yaes, prefix: PQ, op: OpBytes { 0x38, 0xdf, 0 } }, Optab { as: AAESIMC, ytab: yaes, prefix: PQ, op: OpBytes { 0x38, 0xdb, 0 } }, Optab { as: AAESKEYGENASSIST, ytab: yxshuf, prefix: PQ, op: OpBytes { 0x3a, 0xdf, 0 } }, Optab { as: AROUNDPD, ytab: yxshuf, prefix: PQ, op: OpBytes { 0x3a, 0x09, 0 } }, Optab { as: AROUNDPS, ytab: yxshuf, prefix: PQ, op: OpBytes { 0x3a, 0x08, 0 } }, Optab { as: AROUNDSD, ytab: yxshuf, prefix: PQ, op: OpBytes { 0x3a, 0x0b, 0 } }, Optab { as: AROUNDSS, ytab: yxshuf, prefix: PQ, op: OpBytes { 0x3a, 0x0a, 0 } }, Optab { as: APSHUFD, ytab: yxshuf, prefix: PQ, op: OpBytes { 0x70, 0 } }, Optab { as: APCLMULQDQ, ytab: yxshuf, prefix: PQ, op: OpBytes { 0x3a, 0x44, 0 } }, Optab { as: APCMPESTRI, ytab: yxshuf, prefix: PQ, op: OpBytes { 0x3a, 0x61, 0 } }, Optab { as: APCMPESTRM, ytab: yxshuf, prefix: PQ, op: OpBytes { 0x3a, 0x60, 0 } }, Optab { as: AMOVDDUP, ytab: yxm, prefix: PF2, op: OpBytes { 0x12 } }, Optab { as: AMOVSHDUP, ytab: yxm, prefix: PF3, op: OpBytes { 0x16 } }, Optab { as: AMOVSLDUP, ytab: yxm, prefix: PF3, op: OpBytes { 0x12 } }, Optab { as: ARDTSCP, ytab: ynone, prefix: PM, op: OpBytes { 0x01, 0xf9, 0 } }, Optab { as: ASTAC, ytab: ynone, prefix: PM, op: OpBytes { 0x01, 0xcb, 0 } }, Optab { as: AUD1, ytab: ynone, prefix: PM, op: OpBytes { 0xb9, 0 } }, Optab { as: AUD2, ytab: ynone, prefix: PM, op: OpBytes { 0x0b, 0 } }, Optab { as: AUMWAIT, ytab: ywrfsbase, prefix: PF2, op: OpBytes { 0xae, 0o6 } }, Optab { as: ASYSENTER, ytab: ynone, prefix: PX, op: OpBytes { 0x0f, 0x34, 0 } }, Optab { as: ASYSENTER64, ytab: ynone, prefix: PW, op: OpBytes { 0x0f, 0x34, 0 } }, Optab { as: ASYSEXIT, ytab: ynone, prefix: PX, op: OpBytes { 0x0f, 0x35, 0 } }, Optab { as: ASYSEXIT64, ytab: ynone, prefix: PW, op: OpBytes { 0x0f, 0x35, 0 } }, Optab { as: ALMSW, ytab: ydivl, prefix: PM, op: OpBytes { 0x01, 0o6 } }, Optab { as: ALLDT, ytab: ydivl, prefix: PM, op: OpBytes { 0x00, 0o2 } }, Optab { as: ALIDT, ytab: ysvrs_mo, prefix: PM, op: OpBytes { 0x01, 0o3 } }, Optab { as: ALGDT, ytab: ysvrs_mo, prefix: PM, op: OpBytes { 0x01, 0o2 } }, Optab { as: ATZCNTW, ytab: ycrc32l, prefix: PE, op: OpBytes { 0xf3, 0x0f, 0xbc, 0 } }, Optab { as: ATZCNTL, ytab: ycrc32l, prefix: PX, op: OpBytes { 0xf3, 0x0f, 0xbc, 0 } }, Optab { as: ATZCNTQ, ytab: ycrc32l, prefix: PW, op: OpBytes { 0xf3, 0x0f, 0xbc, 0 } }, Optab { as: AXRSTOR, ytab: ydivl, prefix: PX, op: OpBytes { 0x0f, 0xae, 0o5 } }, Optab { as: AXRSTOR64, ytab: ydivl, prefix: PW, op: OpBytes { 0x0f, 0xae, 0o5 } }, Optab { as: AXRSTORS, ytab: ydivl, prefix: PX, op: OpBytes { 0x0f, 0xc7, 0o3 } }, Optab { as: AXRSTORS64, ytab: ydivl, prefix: PW, op: OpBytes { 0x0f, 0xc7, 0o3 } }, Optab { as: AXSAVE, ytab: yclflush, prefix: PX, op: OpBytes { 0x0f, 0xae, 0o4 } }, Optab { as: AXSAVE64, ytab: yclflush, prefix: PW, op: OpBytes { 0x0f, 0xae, 0o4 } }, Optab { as: AXSAVEOPT, ytab: yclflush, prefix: PX, op: OpBytes { 0x0f, 0xae, 0o6 } }, Optab { as: AXSAVEOPT64, ytab: yclflush, prefix: PW, op: OpBytes { 0x0f, 0xae, 0o6 } }, Optab { as: AXSAVEC, ytab: yclflush, prefix: PX, op: OpBytes { 0x0f, 0xc7, 0o4 } }, Optab { as: AXSAVEC64, ytab: yclflush, prefix: PW, op: OpBytes { 0x0f, 0xc7, 0o4 } }, Optab { as: AXSAVES, ytab: yclflush, prefix: PX, op: OpBytes { 0x0f, 0xc7, 0o5 } }, Optab { as: AXSAVES64, ytab: yclflush, prefix: PW, op: OpBytes { 0x0f, 0xc7, 0o5 } }, Optab { as: ASGDT, ytab: yclflush, prefix: PM, op: OpBytes { 0x01, 0o0 } }, Optab { as: ASIDT, ytab: yclflush, prefix: PM, op: OpBytes { 0x01, 0o1 } }, Optab { as: ARDRANDW, ytab: yrdrand, prefix: PE, op: OpBytes { 0x0f, 0xc7, 0o6 } }, Optab { as: ARDRANDL, ytab: yrdrand, prefix: PX, op: OpBytes { 0x0f, 0xc7, 0o6 } }, Optab { as: ARDRANDQ, ytab: yrdrand, prefix: PW, op: OpBytes { 0x0f, 0xc7, 0o6 } }, Optab { as: ARDSEEDW, ytab: yrdrand, prefix: PE, op: OpBytes { 0x0f, 0xc7, 0o7 } }, Optab { as: ARDSEEDL, ytab: yrdrand, prefix: PX, op: OpBytes { 0x0f, 0xc7, 0o7 } }, Optab { as: ARDSEEDQ, ytab: yrdrand, prefix: PW, op: OpBytes { 0x0f, 0xc7, 0o7 } }, Optab { as: ASTRW, ytab: yincq, prefix: PE, op: OpBytes { 0x0f, 0x00, 0o1 } }, Optab { as: ASTRL, ytab: yincq, prefix: PX, op: OpBytes { 0x0f, 0x00, 0o1 } }, Optab { as: ASTRQ, ytab: yincq, prefix: PW, op: OpBytes { 0x0f, 0x00, 0o1 } }, Optab { as: AXSETBV, ytab: ynone, prefix: PM, op: OpBytes { 0x01, 0xd1, 0 } }, Optab { as: AMOVBEW, ytab: ymovbe, prefix: PQ, op: OpBytes { 0x38, 0xf0, 0, 0x38, 0xf1, 0 } }, Optab { as: AMOVBEL, ytab: ymovbe, prefix: PM, op: OpBytes { 0x38, 0xf0, 0, 0x38, 0xf1, 0 } }, Optab { as: AMOVBEQ, ytab: ymovbe, prefix: PW, op: OpBytes { 0x0f, 0x38, 0xf0, 0, 0x0f, 0x38, 0xf1, 0 } }, Optab { as: ANOPW, ytab: ydivl, prefix: PE, op: OpBytes { 0x0f, 0x1f, 0o0 } }, Optab { as: ANOPL, ytab: ydivl, prefix: PX, op: OpBytes { 0x0f, 0x1f, 0o0 } }, Optab { as: ASLDTW, ytab: yincq, prefix: PE, op: OpBytes { 0x0f, 0x00, 0o0 } }, Optab { as: ASLDTL, ytab: yincq, prefix: PX, op: OpBytes { 0x0f, 0x00, 0o0 } }, Optab { as: ASLDTQ, ytab: yincq, prefix: PW, op: OpBytes { 0x0f, 0x00, 0o0 } }, Optab { as: ASMSWW, ytab: yincq, prefix: PE, op: OpBytes { 0x0f, 0x01, 0o4 } }, Optab { as: ASMSWL, ytab: yincq, prefix: PX, op: OpBytes { 0x0f, 0x01, 0o4 } }, Optab { as: ASMSWQ, ytab: yincq, prefix: PW, op: OpBytes { 0x0f, 0x01, 0o4 } }, Optab { as: ABLENDVPS, ytab: yblendvpd, prefix: PQ4, op: OpBytes { 0x14 } }, Optab { as: ABLENDVPD, ytab: yblendvpd, prefix: PQ4, op: OpBytes { 0x15 } }, Optab { as: APBLENDVB, ytab: yblendvpd, prefix: PQ4, op: OpBytes { 0x10 } }, Optab { as: ASHA1_MSG1, ytab: yaes, prefix: PX, op: OpBytes { 0x0f, 0x38, 0xc9, 0 } }, Optab { as: ASHA1_MSG2, ytab: yaes, prefix: PX, op: OpBytes { 0x0f, 0x38, 0xca, 0 } }, Optab { as: ASHA1_NEXTE, ytab: yaes, prefix: PX, op: OpBytes { 0x0f, 0x38, 0xc8, 0 } }, Optab { as: ASHA256_MSG1, ytab: yaes, prefix: PX, op: OpBytes { 0x0f, 0x38, 0xcc, 0 } }, Optab { as: ASHA256_MSG2, ytab: yaes, prefix: PX, op: OpBytes { 0x0f, 0x38, 0xcd, 0 } }, Optab { as: ASHA1_RNDS4, ytab: ysha1rnds4, prefix: PM, op: OpBytes { 0x3a, 0xcc, 0 } }, Optab { as: ASHA256_RNDS2, ytab: ysha256rnds2, prefix: PX, op: OpBytes { 0x0f, 0x38, 0xcb, 0 } }, Optab { as: ARDFSBASEL, ytab: yrdrand, prefix: PF3, op: OpBytes { 0xae, 0o0 } }, Optab { as: ARDFSBASEQ, ytab: yrdrand, prefix: PFW, op: OpBytes { 0xae, 0o0 } }, Optab { as: ARDGSBASEL, ytab: yrdrand, prefix: PF3, op: OpBytes { 0xae, 0o1 } }, Optab { as: ARDGSBASEQ, ytab: yrdrand, prefix: PFW, op: OpBytes { 0xae, 0o1 } }, Optab { as: AWRFSBASEL, ytab: ywrfsbase, prefix: PF3, op: OpBytes { 0xae, 0o2 } }, Optab { as: AWRFSBASEQ, ytab: ywrfsbase, prefix: PFW, op: OpBytes { 0xae, 0o2 } }, Optab { as: AWRGSBASEL, ytab: ywrfsbase, prefix: PF3, op: OpBytes { 0xae, 0o3 } }, Optab { as: AWRGSBASEQ, ytab: ywrfsbase, prefix: PFW, op: OpBytes { 0xae, 0o3 } }, Optab { as: ALFSW, ytab: ym_rl, prefix: PE, op: OpBytes { 0x0f, 0xb4 } }, Optab { as: ALFSL, ytab: ym_rl, prefix: PX, op: OpBytes { 0x0f, 0xb4 } }, Optab { as: ALFSQ, ytab: ym_rl, prefix: PW, op: OpBytes { 0x0f, 0xb4 } }, Optab { as: ALGSW, ytab: ym_rl, prefix: PE, op: OpBytes { 0x0f, 0xb5 } }, Optab { as: ALGSL, ytab: ym_rl, prefix: PX, op: OpBytes { 0x0f, 0xb5 } }, Optab { as: ALGSQ, ytab: ym_rl, prefix: PW, op: OpBytes { 0x0f, 0xb5 } }, Optab { as: ALSSW, ytab: ym_rl, prefix: PE, op: OpBytes { 0x0f, 0xb2 } }, Optab { as: ALSSL, ytab: ym_rl, prefix: PX, op: OpBytes { 0x0f, 0xb2 } }, Optab { as: ALSSQ, ytab: ym_rl, prefix: PW, op: OpBytes { 0x0f, 0xb2 } }, Optab { as: ARDPID, ytab: yrdrand, prefix: PF3, op: OpBytes { 0xc7, 0o7 } }, Optab { as: ABLENDPD, ytab: yxshuf, prefix: PQ, op: OpBytes { 0x3a, 0x0d, 0 } }, Optab { as: ABLENDPS, ytab: yxshuf, prefix: PQ, op: OpBytes { 0x3a, 0x0c, 0 } }, Optab { as: AXACQUIRE, ytab: ynone, prefix: PX, op: OpBytes { 0xf2 } }, Optab { as: AXRELEASE, ytab: ynone, prefix: PX, op: OpBytes { 0xf3 } }, Optab { as: AXBEGIN, ytab: yxbegin, prefix: PX, op: OpBytes { 0xc7, 0xf8 } }, Optab { as: AXABORT, ytab: yxabort, prefix: PX, op: OpBytes { 0xc6, 0xf8 } }, Optab { as: AXEND, ytab: ynone, prefix: PX, op: OpBytes { 0x0f, 0o1, 0xd5 } }, Optab { as: AXTEST, ytab: ynone, prefix: PX, op: OpBytes { 0x0f, 0o1, 0xd6 } }, Optab { as: AXGETBV, ytab: ynone, prefix: PM, op: OpBytes { 0o1, 0xd0 } }, Optab { as: obj::AFUNCDATA, ytab: yfuncdata, prefix: PX, op: OpBytes { 0, 0 } }, Optab { as: obj::APCDATA, ytab: ypcdata, prefix: PX, op: OpBytes { 0, 0 } }, Optab { as: obj::ADUFFCOPY, ytab: yduff, prefix: PX, op: OpBytes { 0xe8 } }, Optab { as: obj::ADUFFZERO, ytab: yduff, prefix: PX, op: OpBytes { 0xe8 } }, Optab { as: obj::AEND, ytab: nil, prefix: 0, op: OpBytes::zero() }, Optab { as: 0, ytab: nil, prefix: 0, op: OpBytes::zero() } }

let mutable opindex: [&Optab; (ALAST + 1) & obj::A_MASK]

// use_abs reports whether s describes a symbol that must avoid pc-relative addressing.
// This happens on systems like Solaris that call .so functions instead of system calls.
// It does not seem to be necessary for any other systems. This is probably working
// around a Solaris-specific bug that should be fixed differently, but we don't know
// what that bug is. And this does fix it.
function use_abs(ctxt: &obj::Link, s: &obj::LSym) -> boolean {
    if ctxt.headtype == objabi::HSOLARIS {
        return strings::has_prefix(s.name, "libc_")
    }
    return ctxt.arch.arch.family == sys::I386 and not ctxt.flag_shared
}

// single-instruction no-ops of various lengths.
// constructed by hand and disassembled with gdb to verify.
// see http://www.agner.org/optimize/optimizing_assembly.pdf for discussion.
let nop: [[uint8; 16]] = [
    ([byte; 16]) { 0x90 }, ([byte; 16]) { 0x66, 0x90 }, ([byte; 16]) { 0x0F, 0x1F, 0x00 },
    ([byte; 16]) { 0x0F, 0x1F, 0x40, 0x00 }, ([byte; 16]) { 0x0F, 0x1F, 0x44, 0x00, 0x00 },
    ([byte; 16]) { 0x66, 0x0F, 0x1F, 0x44, 0x00, 0x00 },
    ([byte; 16]) { 0x0F, 0x1F, 0x80, 0x00, 0x00, 0x00, 0x00 },
    ([byte; 16]) { 0x0F, 0x1F, 0x84, 0x00, 0x00, 0x00, 0x00, 0x00 },
    ([byte; 16]) { 0x66, 0x0F, 0x1F, 0x84, 0x00, 0x00, 0x00, 0x00, 0x00 }
]

// Native Client rejects the repeated 0x66 prefix.
// {0x66, 0x66, 0x0F, 0x1F, 0x84, 0x00, 0x00, 0x00, 0x00, 0x00},
function fillnop(mutable p: [byte], mutable n: integer) {
    let mutable m: integer = 0
    while n > 0 {
        m = n
        if m > nop.length() {
            m = nop.length()
        }
        p[..<m].copy_from(nop[m - 1][..<m])
        p = p[m..]
        n -= m
    }
}

function noppad(ctxt: &obj::Link, mutable s: &obj::LSym, c: int32, pad: int32) -> int32 {
    s.grow((c as int64) + (pad as int64))
    fillnop(s.p[c..], pad as integer)
    return c + pad
}

function spadjop(ctxt: &obj::Link, l: obj::As, q: obj::As) -> obj::As {
    if ctxt.arch.arch.family != sys::AMD64 or ctxt.arch.arch.ptr_size == 4 {
        return l
    }
    return q
}

// is_jump returns whether p is a jump instruction.
// It is used to ensure that no standalone or macro-fused jump will straddle
// or end on a 32 byte boundary by inserting NOPs before the jumps.
function is_jump(mutable p: &obj::Prog) -> boolean {
    return p.to.target() != nil or p.as == obj::AJMP or p.as == obj::ACALL or p.as == obj::ARET or p.as == obj::ADUFFCOPY or p.as == obj::ADUFFZERO
}

// look_for_jcc returns the first real instruction starting from p, if that instruction is a conditional
// jump. Otherwise, nil is returned.
function look_for_jcc(p: &obj::Prog) -> &obj::Prog {
    let mutable q: &obj::Prog = nil
    {
        q = p.link
        while q != nil and (q.as == obj::APCDATA or q.as == obj::AFUNCDATA or q.as == obj::ANOP) {
            q = q.link
        }
    }
    if q == nil or q.to.target() == nil or p.as == obj::AJMP or p.as == obj::ACALL {
        return nil
    }
    when q.as is {
        AJOS | AJOC | AJCS | AJCC | AJEQ | AJNE | AJLS | AJHI | AJMI | AJPL | AJPS | AJPC | AJLT | AJGE | AJLE | AJGT => {
        }
        _ => {
            return nil
        }
    }
    return q
}

// fused_jump determines whether p can be fused with a subsequent conditional jump instruction.
// If it can, we return true followed by the total size of the fused jump. If it can't, we return false.
// Macro fusion rules are derived from the Intel Optimization Manual (April 2019) section 3.4.2.2.
function fused_jump(mutable p: &obj::Prog) -> (boolean, uint8) {
    let mutable fused_size: uint8 = 0
    if p.as == AXRELEASE or p.as == AXACQUIRE {
        fused_size += p.isize
        {
            p = p.link
            while p != nil and (p.as == obj::APCDATA or p.as == obj::AFUNCDATA) {
                p = p.link
            }
        }
        if p == nil {
            return (false, 0)
        }
    }
    if p.as == ALOCK {
        fused_size += p.isize
        {
            p = p.link
            while p != nil and (p.as == obj::APCDATA or p.as == obj::AFUNCDATA) {
                p = p.link
            }
        }
        if p == nil {
            return (false, 0)
        }
    }
    let cmp = p.as == ACMPB or p.as == ACMPL or p.as == ACMPQ or p.as == ACMPW
    let cmp_add_sub = p.as == AADDB or p.as == AADDL or p.as == AADDW or p.as == AADDQ or p.as == ASUBB or p.as == ASUBL or p.as == ASUBW or p.as == ASUBQ or cmp
    let test_and = p.as == ATESTB or p.as == ATESTL or p.as == ATESTQ or p.as == ATESTW or p.as == AANDB or p.as == AANDL or p.as == AANDQ or p.as == AANDW
    let inc_dec = p.as == AINCB or p.as == AINCL or p.as == AINCQ or p.as == AINCW or p.as == ADECB or p.as == ADECL or p.as == ADECQ or p.as == ADECW
    if not cmp_add_sub and not test_and and not inc_dec {
        return (false, 0)
    }
    if not inc_dec {
        let mutable arg_one: obj::AddrType = 0
        let mutable arg_two: obj::AddrType = 0
        if cmp {
            arg_one = p.from.type
            arg_two = p.to.type
        } else {
            arg_one = p.to.type
            arg_two = p.from.type
        }
        if arg_one == obj::TYPE_REG {
            if arg_two != obj::TYPE_REG and arg_two != obj::TYPE_CONST and arg_two != obj::TYPE_MEM {
                return (false, 0)
            }
        } else if arg_one == obj::TYPE_MEM {
            if arg_two != obj::TYPE_REG {
                return (false, 0)
            }
        } else {
            return (false, 0)
        }
    }
    fused_size += p.isize
    let jmp = look_for_jcc(p)
    if jmp == nil {
        return (false, 0)
    }
    fused_size += jmp.isize
    if test_and {
        return (true, fused_size)
    }
    if jmp.as == AJOC or jmp.as == AJOS or jmp.as == AJMI or jmp.as == AJPL or jmp.as == AJPS or jmp.as == AJPC {
        return (false, 0)
    }
    if cmp_add_sub {
        return (true, fused_size)
    }
    if jmp.as == AJCS or jmp.as == AJCC or jmp.as == AJHI or jmp.as == AJLS {
        return (false, 0)
    }
    return (true, fused_size)
}

type PadJumpsCtx = int32

function make_pjc_ctx(ctxt: &obj::Link) -> PadJumpsCtx {
    if ctxt.arch.arch.family == sys::I386 {
        return 0 as PadJumpsCtx
    }
    if ctxt.is_asm {
        return 0 as PadJumpsCtx
    }
    return 32 as PadJumpsCtx
}

// PadJumpsCtx.pad_jump detects whether the instruction being assembled is a standalone or a macro-fused
// jump that needs to be padded. If it is, NOPs are inserted to ensure that the jump does
// not cross or end on a 32 byte boundary.
function (pjc: PadJumpsCtx).pad_jump(ctxt: &obj::Link, s: &obj::LSym, p: &obj::Prog, c: int32) -> int32 {
    if pjc == 0 {
        return c
    }
    let mutable to_pad: int32 = 0
    let (fj, fj_size) = fused_jump(p)
    let mask = (pjc - 1) as int32
    if fj {
        if (c & mask) + (fj_size as int32) >= pjc as int32 {
            to_pad = (pjc as int32) - (c & mask)
        }
    } else if is_jump(p) {
        if (c & mask) + (p.isize as int32) >= pjc as int32 {
            to_pad = (pjc as int32) - (c & mask)
        }
    }
    if to_pad <= 0 {
        return c
    }
    return noppad(ctxt, s, c, to_pad)
}

// PadJumpsCtx.re_assemble is called if an instruction's size changes during assembly. If
// it does and the instruction is a standalone or a macro-fused jump we need to
// reassemble.
function (pjc: PadJumpsCtx).re_assemble(p: &obj::Prog) -> boolean {
    if pjc == 0 {
        return false
    }
    let (fj, _) = fused_jump(p)
    return fj or is_jump(p)
}

struct NopPad {
    p: &obj::Prog,
    n: int32,
}

function span6(mutable ctxt: &obj::Link, mutable s: &obj::LSym, newprog: obj::ProgAlloc) {
    if ctxt.retpoline and ctxt.arch.arch.family == sys::I386 {
        ctxt.diag("-spectre=ret not supported on 386")
        ctxt.retpoline = false
    }
    let pjc = make_pjc_ctx(ctxt)
    if s.p != nil {
        return
    }
    if ycover[0] == 0 {
        ctxt.diag("x86 tables not initialized, call x86.instinit first")
    }
    {
        let mutable p = s.func().text
        while p != nil {
            if p.to.type == obj::TYPE_BRANCH and p.to.target() == nil {
                p.to.set_target(p)
            }
            if p.as == AADJSP {
                p.to.type = obj::TYPE_REG
                p.to.reg = REG_SP
                {
                    let v = p.from.offset
                    when {
                        v == 0 => {
                            p.as = obj::ANOP
                        }
                        v == 0x80 or (v < 0 and v != -0x80) => {
                            p.as = spadjop(ctxt, AADDL, AADDQ)
                            p.from.offset *= -1
                        }
                        _ => {
                            p.as = spadjop(ctxt, ASUBL, ASUBQ)
                        }
                    }
                }
            }
            if ctxt.retpoline and (p.as == obj::ACALL or p.as == obj::AJMP) and (p.to.type == obj::TYPE_REG or p.to.type == obj::TYPE_MEM) {
                if p.to.type != obj::TYPE_REG {
                    ctxt.diag("non-retpoline-compatible: %v", p)
                    p = p.link
                    continue
                }
                p.to.type = obj::TYPE_BRANCH
                p.to.name = obj::NAME_EXTERN
                p.to.sym = ctxt.lookup("runtime.retpoline" + obj::rconv(p.to.reg as integer))
                p.to.reg = 0
                p.to.offset = 0
            }
            p = p.link
        }
    }
    let mutable count: int64 = 0
    {
        let mutable p = s.func().text
        while p != nil {
            count += 1
            p.back = BRANCH_SHORT
            {
                let mutable q = p.to.target()
                if q != nil and q.back & BRANCH_SHORT != 0 {
                    p.back |= BRANCH_BACKWARDS
                    q.back |= BRANCH_LOOP_HEAD
                }
            }
            p = p.link
        }
    }
    s.grow_cap(count * 5)
    let mutable ab = AsmBuf {}
    let mutable n: integer = 0
    let mutable c: int32 = 0
    let errors = ctxt.errors
    let mutable nops: [NopPad] = nil
    let nrelocs0 = s.r.length()
    loop {
        let mutable re_assemble = false
        for i in 0..<s.r[nrelocs0..].length() {
            s.r[nrelocs0 + i] = obj::Reloc {}
        }
        s.r = s.r[..<nrelocs0]
        s.p = s.p[..<0]
        c = 0
        let mutable p_prev: &obj::Prog = nil
        nops = nops[..<0]
        {
            let mutable p = s.func().text
            while p != nil {
                let c0 = c
                c = pjc.pad_jump(ctxt, s, p, c)
                if MAX_LOOP_PAD > 0 and p.back & BRANCH_LOOP_HEAD != 0 and c & (LOOP_ALIGN - 1) != 0 {
                    let v = -c & (LOOP_ALIGN - 1)
                    if v <= MAX_LOOP_PAD {
                        s.grow((c as int64) + (v as int64))
                        fillnop(s.p[c..], v as integer)
                        c += v
                    }
                }
                p.pc = c as int64
                {
                    let mutable q = p.rel
                    while q != nil {
                        let v = (p.pc - (q.pc + (q.isize as int64))) as int32
                        if q.back & BRANCH_SHORT != 0 {
                            if v > 127 {
                                re_assemble = true
                                q.back ^= BRANCH_SHORT
                            }
                            if q.as == AJCXZL or q.as == AXBEGIN {
                                s.p[q.pc + 2] = v as byte
                            } else {
                                s.p[q.pc + 1] = v as byte
                            }
                        } else {
                            binary::little_endian.put_uint32(s.p[q.pc + (q.isize as int64) - 4..], v as uint32)
                        }
                        q = q.forwd
                    }
                }
                p.rel = nil
                if p.as == obj::APCALIGN or p.as == obj::APCALIGNMAX {
                    let v = obj::alignment_padding(c, p, ctxt, s)
                    if v > 0 {
                        s.grow((c as int64) + (v as int64))
                        fillnop(s.p[c..], v)
                    }
                    p.pc = c as int64
                    c += v as int32
                    p_prev = p
                    p = p.link
                    continue
                }
                p.pc = c as int64
                ab.asmins(ctxt, s, p)
                let m = ab.len()
                if p.isize as integer != m {
                    p.isize = m as uint8
                    if pjc.re_assemble(p) {
                        re_assemble = true
                    }
                }
                s.grow(p.pc + (m as int64))
                s.p[p.pc..].copy_from(ab.bytes())
                if p_prev != nil and not ctxt.is_asm and c > c0 {
                    nops = nops.appending(NopPad { p: p_prev, n: c - c0 })
                }
                c += m as int32
                p_prev = p
                p = p.link
            }
        }
        n += 1
        if n > 1000 {
            ctxt.diag("span must be looping")
            log::fatalf("loop")
        }
        if not re_assemble {
            break
        }
        if ctxt.errors > errors {
            return
        }
    }
    for n in nops {
        let mutable pp = n.p
        let np = &obj::Prog {
            link: pp.link,
            ctxt: pp.ctxt,
            as: obj::ANOP,
            pos: pp.pos.with_not_stmt(),
            pc: pp.pc + (pp.isize as int64),
            isize: n.n as uint8,
        }
        pp.link = np
    }
    s.size = c as int64
    if false {
        fmt::printf("span1 %s %d (%d tries)\n %.6x", s.name, s.size, n, 0)
        let mutable i: integer = 0
        {
            i = 0
            while i < s.p.length() {
                fmt::printf(" %.2x", s.p[i])
                if i % 16 == 15 {
                    fmt::printf("\n  %.6x", (i + 1) as uint)
                }
                i += 1
            }
        }
        if i % 16 != 0 {
            fmt::printf("\n")
        }
        {
            let mutable i = 0
            while i < s.r.length() {
                let r = &s.r[i]
                fmt::printf(" rel %#.4x/%d %s%+d\n", r.off as uint32, r.siz, r.sym.name, r.add)
                i += 1
            }
        }
    }
    if not can_use1_insn_tls(ctxt) {
        let use_tls = function(p: &obj::Prog) -> boolean {
            return p.from.index == REG_TLS
        }
        obj::mark_unsafe_points(ctxt, s.func().text, newprog, use_tls, nil)
    }
    for jt in s.func().jump_tables {
        for (i, p) in jt.targets {
            jt.sym.write_addr(ctxt, (i as int64) * 8, 8, s, p.pc)
        }
    }
}

function instinit(mutable ctxt: &obj::Link) {
    if ycover[0] != 0 {
        return
    }
    when ctxt.headtype is {
        objabi::HPLAN9 => {
            plan9privates = ctxt.lookup("_privates")
            plan9privates.attribute.set(obj::ATTR_LINKNAME, true)
        }
    }
    for i in 0..<avx_optab.length() {
        let c = avx_optab[i].as
        if opindex[c & obj::A_MASK] != nil {
            ctxt.diag("phase error in avxOptab: %d (%v)", i, c)
        }
        opindex[c & obj::A_MASK] = &avx_optab[i]
    }
    {
        let mutable i = 1
        while optab[i].as != 0 {
            let c = optab[i].as
            if opindex[c & obj::A_MASK] != nil {
                ctxt.diag("phase error in optab: %d (%v)", i, c)
            }
            opindex[c & obj::A_MASK] = &optab[i]
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < YMAX {
            ycover[i * YMAX + i] = 1
            i += 1
        }
    }
    ycover[YI0 * YMAX + YU2] = 1
    ycover[YI1 * YMAX + YU2] = 1
    ycover[YI0 * YMAX + YI8] = 1
    ycover[YI1 * YMAX + YI8] = 1
    ycover[YU2 * YMAX + YI8] = 1
    ycover[YU7 * YMAX + YI8] = 1
    ycover[YI0 * YMAX + YU7] = 1
    ycover[YI1 * YMAX + YU7] = 1
    ycover[YU2 * YMAX + YU7] = 1
    ycover[YI0 * YMAX + YU8] = 1
    ycover[YI1 * YMAX + YU8] = 1
    ycover[YU2 * YMAX + YU8] = 1
    ycover[YU7 * YMAX + YU8] = 1
    ycover[YI0 * YMAX + YS32] = 1
    ycover[YI1 * YMAX + YS32] = 1
    ycover[YU2 * YMAX + YS32] = 1
    ycover[YU7 * YMAX + YS32] = 1
    ycover[YU8 * YMAX + YS32] = 1
    ycover[YI8 * YMAX + YS32] = 1
    ycover[YI0 * YMAX + YI32] = 1
    ycover[YI1 * YMAX + YI32] = 1
    ycover[YU2 * YMAX + YI32] = 1
    ycover[YU7 * YMAX + YI32] = 1
    ycover[YU8 * YMAX + YI32] = 1
    ycover[YI8 * YMAX + YI32] = 1
    ycover[YS32 * YMAX + YI32] = 1
    ycover[YI0 * YMAX + YI64] = 1
    ycover[YI1 * YMAX + YI64] = 1
    ycover[YU7 * YMAX + YI64] = 1
    ycover[YU2 * YMAX + YI64] = 1
    ycover[YU8 * YMAX + YI64] = 1
    ycover[YI8 * YMAX + YI64] = 1
    ycover[YS32 * YMAX + YI64] = 1
    ycover[YI32 * YMAX + YI64] = 1
    ycover[YAL * YMAX + YRB] = 1
    ycover[YCL * YMAX + YRB] = 1
    ycover[YAX * YMAX + YRB] = 1
    ycover[YCX * YMAX + YRB] = 1
    ycover[YRX * YMAX + YRB] = 1
    ycover[YRL * YMAX + YRB] = 1
    ycover[YCL * YMAX + YCX] = 1
    ycover[YAX * YMAX + YRX] = 1
    ycover[YCX * YMAX + YRX] = 1
    ycover[YAX * YMAX + YRL] = 1
    ycover[YCX * YMAX + YRL] = 1
    ycover[YRX * YMAX + YRL] = 1
    ycover[YRL32 * YMAX + YRL] = 1
    ycover[YF0 * YMAX + YRF] = 1
    ycover[YAL * YMAX + YMB] = 1
    ycover[YCL * YMAX + YMB] = 1
    ycover[YAX * YMAX + YMB] = 1
    ycover[YCX * YMAX + YMB] = 1
    ycover[YRX * YMAX + YMB] = 1
    ycover[YRB * YMAX + YMB] = 1
    ycover[YRL * YMAX + YMB] = 1
    ycover[YM * YMAX + YMB] = 1
    ycover[YAX * YMAX + YML] = 1
    ycover[YCX * YMAX + YML] = 1
    ycover[YRX * YMAX + YML] = 1
    ycover[YRL * YMAX + YML] = 1
    ycover[YRL32 * YMAX + YML] = 1
    ycover[YM * YMAX + YML] = 1
    ycover[YAX * YMAX + YMM] = 1
    ycover[YCX * YMAX + YMM] = 1
    ycover[YRX * YMAX + YMM] = 1
    ycover[YRL * YMAX + YMM] = 1
    ycover[YRL32 * YMAX + YMM] = 1
    ycover[YM * YMAX + YMM] = 1
    ycover[YMR * YMAX + YMM] = 1
    ycover[YXR0 * YMAX + YXR] = 1
    ycover[YM * YMAX + YXM] = 1
    ycover[YXR0 * YMAX + YXM] = 1
    ycover[YXR * YMAX + YXM] = 1
    ycover[YM * YMAX + YYM] = 1
    ycover[YYR * YMAX + YYM] = 1
    ycover[YXR0 * YMAX + YXR_EVEX] = 1
    ycover[YXR * YMAX + YXR_EVEX] = 1
    ycover[YM * YMAX + YXM_EVEX] = 1
    ycover[YXR0 * YMAX + YXM_EVEX] = 1
    ycover[YXR * YMAX + YXM_EVEX] = 1
    ycover[YXR_EVEX * YMAX + YXM_EVEX] = 1
    ycover[YYR * YMAX + YYR_EVEX] = 1
    ycover[YM * YMAX + YYM_EVEX] = 1
    ycover[YYR * YMAX + YYM_EVEX] = 1
    ycover[YYR_EVEX * YMAX + YYM_EVEX] = 1
    ycover[YM * YMAX + YZM] = 1
    ycover[YZR * YMAX + YZM] = 1
    ycover[YK0 * YMAX + YK] = 1
    ycover[YKNOT0 * YMAX + YK] = 1
    ycover[YK0 * YMAX + YKM] = 1
    ycover[YKNOT0 * YMAX + YKM] = 1
    ycover[YK * YMAX + YKM] = 1
    ycover[YM * YMAX + YKM] = 1
    ycover[YXVM * YMAX + YXVM_EVEX] = 1
    ycover[YYVM * YMAX + YYVM_EVEX] = 1
    {
        let mutable i = 0
        while i < MAXREG {
            reg[i] = -1
            if i >= REG_AL and i <= REG_R15_B {
                reg[i] = (i - REG_AL) & 7
                if i >= REG_SPB and i <= REG_DIB {
                    regrex[i] = 0x40
                }
                if i >= REG_R8_B and i <= REG_R15_B {
                    regrex[i] = RXR | RXX | RXB
                }
            }
            if i >= REG_AH and i <= REG_BH {
                reg[i] = 4 + ((i - REG_AH) & 7)
            }
            if i >= REG_AX and i <= REG_R15 {
                reg[i] = (i - REG_AX) & 7
                if i >= REG_R8 {
                    regrex[i] = RXR | RXX | RXB
                }
            }
            if i >= REG_F0 and i <= REG_F0 + 7 {
                reg[i] = (i - REG_F0) & 7
            }
            if i >= REG_M0 and i <= REG_M0 + 7 {
                reg[i] = (i - REG_M0) & 7
            }
            if i >= REG_K0 and i <= REG_K0 + 7 {
                reg[i] = (i - REG_K0) & 7
            }
            if i >= REG_X0 and i <= REG_X0 + 15 {
                reg[i] = (i - REG_X0) & 7
                if i >= REG_X0 + 8 {
                    regrex[i] = RXR | RXX | RXB
                }
            }
            if i >= REG_X16 and i <= REG_X16 + 15 {
                reg[i] = (i - REG_X16) & 7
                if i >= REG_X16 + 8 {
                    regrex[i] = RXR | RXX | RXB | RXR_EVEX
                } else {
                    regrex[i] = RXR_EVEX
                }
            }
            if i >= REG_Y0 and i <= REG_Y0 + 15 {
                reg[i] = (i - REG_Y0) & 7
                if i >= REG_Y0 + 8 {
                    regrex[i] = RXR | RXX | RXB
                }
            }
            if i >= REG_Y16 and i <= REG_Y16 + 15 {
                reg[i] = (i - REG_Y16) & 7
                if i >= REG_Y16 + 8 {
                    regrex[i] = RXR | RXX | RXB | RXR_EVEX
                } else {
                    regrex[i] = RXR_EVEX
                }
            }
            if i >= REG_Z0 and i <= REG_Z0 + 15 {
                reg[i] = (i - REG_Z0) & 7
                if i > REG_Z0 + 7 {
                    regrex[i] = RXR | RXX | RXB
                }
            }
            if i >= REG_Z16 and i <= REG_Z16 + 15 {
                reg[i] = (i - REG_Z16) & 7
                if i >= REG_Z16 + 8 {
                    regrex[i] = RXR | RXX | RXB | RXR_EVEX
                } else {
                    regrex[i] = RXR_EVEX
                }
            }
            if i >= REG_CR + 8 and i <= REG_CR + 15 {
                regrex[i] = RXR
            }
            i += 1
        }
    }
}

let is_android = buildcfg::goos == "android"

function prefixof(ctxt: &obj::Link, a: &obj::Addr) -> integer {
    if a.reg < REG_CS and a.index < REG_CS {
        return 0
    }
    if a.type == obj::TYPE_MEM and a.name == obj::NAME_NONE {
        when a.reg is {
            REG_CS => {
                return 0x2e
            }
            REG_DS => {
                return 0x3e
            }
            REG_ES => {
                return 0x26
            }
            REG_FS => {
                return 0x64
            }
            REG_GS => {
                return 0x65
            }
            REG_TLS => {
                if ctxt.arch.arch.family == sys::I386 {
                    when ctxt.headtype is {
                        objabi::HDARWIN | objabi::HDRAGONFLY | objabi::HFREEBSD | objabi::HNETBSD | objabi::HOPENBSD => {
                            return 0x65
                        }
                        _ => {
                            if is_android {
                                return 0x65
                            }
                            log::fatalf("unknown TLS base register for %v", ctxt.headtype)
                        }
                    }
                }
                when ctxt.headtype is {
                    objabi::HLINUX => {
                        if is_android {
                            return 0x64
                        }
                        if ctxt.flag_shared {
                            log::fatalf("unknown TLS base register for linux with -shared")
                        } else {
                            return 0x64
                        }
                    }
                    objabi::HDRAGONFLY | objabi::HFREEBSD | objabi::HNETBSD | objabi::HOPENBSD | objabi::HSOLARIS => {
                        return 0x64
                    }
                    objabi::HDARWIN => {
                        return 0x65
                    }
                    _ => {
                        log::fatalf("unknown TLS base register for %v", ctxt.headtype)
                    }
                }
            }
        }
    }
    when a.index is {
        REG_CS => {
            return 0x2e
        }
        REG_DS => {
            return 0x3e
        }
        REG_ES => {
            return 0x26
        }
        REG_TLS => {
            if ctxt.flag_shared and ctxt.headtype != objabi::HWINDOWS {
                if ctxt.arch.arch.family == sys::I386 {
                    return 0x65
                }
                return 0x64
            }
        }
        REG_FS => {
            return 0x64
        }
        REG_GS => {
            return 0x65
        }
    }
    return 0
}

// oclass_reg_list returns multisource operand class for addr.
function oclass_reg_list(ctxt: &obj::Link, addr: &obj::Addr) -> integer {
    let reg_is_xmm = function(r: integer) -> boolean {
        return r >= REG_X0 and r <= REG_X31
    }
    let reg_is_ymm = function(r: integer) -> boolean {
        return r >= REG_Y0 and r <= REG_Y31
    }
    let reg_is_zmm = function(r: integer) -> boolean {
        return r >= REG_Z0 and r <= REG_Z31
    }
    let (reg0, reg1) = decode_register_range(addr.offset)
    let low = reg_index(reg0 as int16)
    let high = reg_index(reg1 as int16)
    if ctxt.arch.arch.family == sys::I386 {
        if low >= 8 or high >= 8 {
            return YXXX
        }
    }
    when high - low is {
        3 => {
            when {
                reg_is_xmm(reg0) and reg_is_xmm(reg1) => {
                    return YXR_EVEX_MULTI4
                }
                reg_is_ymm(reg0) and reg_is_ymm(reg1) => {
                    return YYR_EVEX_MULTI4
                }
                reg_is_zmm(reg0) and reg_is_zmm(reg1) => {
                    return YZR_MULTI4
                }
                _ => {
                    return YXXX
                }
            }
        }
        _ => {
            return YXXX
        }
    }
}

// oclass_v_mem returns V-mem (vector memory with VSIB) operand class.
// For addr that is not V-mem returns (Yxxx, false).
function oclass_v_mem(ctxt: &obj::Link, addr: &obj::Addr) -> (integer, boolean) {
    when addr.index is {
        REG_X0 + 0 | REG_X0 + 1 | REG_X0 + 2 | REG_X0 + 3 | REG_X0 + 4 | REG_X0 + 5 | REG_X0 + 6 | REG_X0 + 7 => {
            return (YXVM, true)
        }
        REG_X8 + 0 | REG_X8 + 1 | REG_X8 + 2 | REG_X8 + 3 | REG_X8 + 4 | REG_X8 + 5 | REG_X8 + 6 | REG_X8 + 7 => {
            if ctxt.arch.arch.family == sys::I386 {
                return (YXXX, true)
            }
            return (YXVM, true)
        }
        REG_X16 + 0 | REG_X16 + 1 | REG_X16 + 2 | REG_X16 + 3 | REG_X16 + 4 | REG_X16 + 5 | REG_X16 + 6 | REG_X16 + 7 | REG_X16 + 8 | REG_X16 + 9 | REG_X16 + 10 | REG_X16 + 11 | REG_X16 + 12 | REG_X16 + 13 | REG_X16 + 14 | REG_X16 + 15 => {
            if ctxt.arch.arch.family == sys::I386 {
                return (YXXX, true)
            }
            return (YXVM_EVEX, true)
        }
        REG_Y0 + 0 | REG_Y0 + 1 | REG_Y0 + 2 | REG_Y0 + 3 | REG_Y0 + 4 | REG_Y0 + 5 | REG_Y0 + 6 | REG_Y0 + 7 => {
            return (YYVM, true)
        }
        REG_Y8 + 0 | REG_Y8 + 1 | REG_Y8 + 2 | REG_Y8 + 3 | REG_Y8 + 4 | REG_Y8 + 5 | REG_Y8 + 6 | REG_Y8 + 7 => {
            if ctxt.arch.arch.family == sys::I386 {
                return (YXXX, true)
            }
            return (YYVM, true)
        }
        REG_Y16 + 0 | REG_Y16 + 1 | REG_Y16 + 2 | REG_Y16 + 3 | REG_Y16 + 4 | REG_Y16 + 5 | REG_Y16 + 6 | REG_Y16 + 7 | REG_Y16 + 8 | REG_Y16 + 9 | REG_Y16 + 10 | REG_Y16 + 11 | REG_Y16 + 12 | REG_Y16 + 13 | REG_Y16 + 14 | REG_Y16 + 15 => {
            if ctxt.arch.arch.family == sys::I386 {
                return (YXXX, true)
            }
            return (YYVM_EVEX, true)
        }
        REG_Z0 + 0 | REG_Z0 + 1 | REG_Z0 + 2 | REG_Z0 + 3 | REG_Z0 + 4 | REG_Z0 + 5 | REG_Z0 + 6 | REG_Z0 + 7 => {
            return (YZVM, true)
        }
        REG_Z8 + 0 | REG_Z8 + 1 | REG_Z8 + 2 | REG_Z8 + 3 | REG_Z8 + 4 | REG_Z8 + 5 | REG_Z8 + 6 | REG_Z8 + 7 | REG_Z8 + 8 | REG_Z8 + 9 | REG_Z8 + 10 | REG_Z8 + 11 | REG_Z8 + 12 | REG_Z8 + 13 | REG_Z8 + 14 | REG_Z8 + 15 | REG_Z8 + 16 | REG_Z8 + 17 | REG_Z8 + 18 | REG_Z8 + 19 | REG_Z8 + 20 | REG_Z8 + 21 | REG_Z8 + 22 | REG_Z8 + 23 => {
            if ctxt.arch.arch.family == sys::I386 {
                return (YXXX, true)
            }
            return (YZVM, true)
        }
    }
    return (YXXX, false)
}

function oclass(mutable ctxt: &obj::Link, p: &obj::Prog, a: &obj::Addr) -> integer {
    when a.type is {
        obj::TYPE_REGLIST => {
            return oclass_reg_list(ctxt, a)
        }
        obj::TYPE_NONE => {
            return YNONE
        }
        obj::TYPE_BRANCH => {
            return YBR
        }
        obj::TYPE_INDIR => {
            if a.name != obj::NAME_NONE and a.reg == REG_NONE and a.index == REG_NONE and a.scale == 0 {
                return YINDIR
            }
            return YXXX
        }
        obj::TYPE_MEM => {
            if a.index == REG_SP or a.index < 0 {
                return YXXX
            }
            {
                let (vmem, ok) = oclass_v_mem(ctxt, a)
                if ok {
                    return vmem
                }
            }
            if ctxt.arch.arch.family == sys::AMD64 {
                when a.name is {
                    obj::NAME_EXTERN | obj::NAME_STATIC | obj::NAME_GOTREF => {
                        if a.reg != REG_NONE or a.index != REG_NONE or a.scale != 0 {
                            return YXXX
                        }
                    }
                    obj::NAME_AUTO | obj::NAME_PARAM => {
                        if a.reg != REG_SP and a.reg != 0 {
                            return YXXX
                        }
                    }
                    obj::NAME_NONE => {
                    }
                    _ => {
                        return YXXX
                    }
                }
            }
            return YM
        }
        obj::TYPE_ADDR => {
            when a.name is {
                obj::NAME_GOTREF => {
                    ctxt.diag("unexpected TYPE_ADDR with NAME_GOTREF")
                    return YXXX
                }
                obj::NAME_EXTERN | obj::NAME_STATIC => {
                    if a.sym != nil and use_abs(ctxt, a.sym) {
                        return YI32
                    }
                    return YIAUTO
                }
                obj::NAME_AUTO | obj::NAME_PARAM => {
                    return YIAUTO
                }
            }
            if a.sym != nil and strings::has_prefix(a.sym.name, "runtime.duff") {
                return YI32
            }
            if a.sym != nil or a.name != obj::NAME_NONE {
                ctxt.diag("unexpected addr: %v", obj::dconv(p, a))
            }
            {
                if a.sym != nil {
                    ctxt.diag("TYPE_CONST with symbol: %v", obj::dconv(p, a))
                }
                let mutable v = a.offset
                if ctxt.arch.arch.family == sys::I386 {
                    v = v as int32 as int64
                }
                when {
                    v == 0 => {
                        return YI0
                    }
                    v == 1 => {
                        return YI1
                    }
                    v >= 0 and v <= 3 => {
                        return YU2
                    }
                    v >= 0 and v <= 127 => {
                        return YU7
                    }
                    v >= 0 and v <= 255 => {
                        return YU8
                    }
                    v >= -128 and v <= 127 => {
                        return YI8
                    }
                }
                if ctxt.arch.arch.family == sys::I386 {
                    return YI32
                }
                let l = v as int32
                if l as int64 == v {
                    return YS32
                }
                if v >> 32 == 0 {
                    return YI32
                }
                return YI64
            }
        }
        obj::TYPE_CONST => {
            if a.sym != nil {
                ctxt.diag("TYPE_CONST with symbol: %v", obj::dconv(p, a))
            }
            let mutable v = a.offset
            if ctxt.arch.arch.family == sys::I386 {
                v = v as int32 as int64
            }
            when {
                v == 0 => {
                    return YI0
                }
                v == 1 => {
                    return YI1
                }
                v >= 0 and v <= 3 => {
                    return YU2
                }
                v >= 0 and v <= 127 => {
                    return YU7
                }
                v >= 0 and v <= 255 => {
                    return YU8
                }
                v >= -128 and v <= 127 => {
                    return YI8
                }
            }
            if ctxt.arch.arch.family == sys::I386 {
                return YI32
            }
            let l = v as int32
            if l as int64 == v {
                return YS32
            }
            if v >> 32 == 0 {
                return YI32
            }
            return YI64
        }
        obj::TYPE_TEXTSIZE => {
            return YTEXTSIZE
        }
    }
    if a.type != obj::TYPE_REG {
        ctxt.diag("unexpected addr1: type=%d %v", a.type, obj::dconv(p, a))
        return YXXX
    }
    when a.reg is {
        REG_AL => {
            return YAL
        }
        REG_AX => {
            return YAX
        }
        REG_BPB | REG_SIB | REG_DIB | REG_R8_B | REG_R9_B | REG_R10_B | REG_R11_B | REG_R12_B | REG_R13_B | REG_R14_B | REG_R15_B => {
            if ctxt.arch.arch.family == sys::I386 {
                return YXXX
            }
            {
                return YRB
            }
        }
        REG_DL | REG_BL | REG_AH | REG_CH | REG_DH | REG_BH => {
            return YRB
        }
        REG_CL => {
            return YCL
        }
        REG_CX => {
            return YCX
        }
        REG_DX | REG_BX => {
            return YRX
        }
        REG_R8 | REG_R9 | REG_R10 | REG_R11 | REG_R12 | REG_R13 | REG_R14 | REG_R15 => {
            if ctxt.arch.arch.family == sys::I386 {
                return YXXX
            }
            {
                if ctxt.arch.arch.family == sys::I386 {
                    return YRL32
                }
                return YRL
            }
        }
        REG_SP | REG_BP | REG_SI | REG_DI => {
            if ctxt.arch.arch.family == sys::I386 {
                return YRL32
            }
            return YRL
        }
        REG_F0 + 0 => {
            return YF0
        }
        REG_F0 + 1 | REG_F0 + 2 | REG_F0 + 3 | REG_F0 + 4 | REG_F0 + 5 | REG_F0 + 6 | REG_F0 + 7 => {
            return YRF
        }
        REG_M0 + 0 | REG_M0 + 1 | REG_M0 + 2 | REG_M0 + 3 | REG_M0 + 4 | REG_M0 + 5 | REG_M0 + 6 | REG_M0 + 7 => {
            return YMR
        }
        REG_X0 => {
            return YXR0
        }
        REG_X0 + 1 | REG_X0 + 2 | REG_X0 + 3 | REG_X0 + 4 | REG_X0 + 5 | REG_X0 + 6 | REG_X0 + 7 | REG_X0 + 8 | REG_X0 + 9 | REG_X0 + 10 | REG_X0 + 11 | REG_X0 + 12 | REG_X0 + 13 | REG_X0 + 14 | REG_X0 + 15 => {
            return YXR
        }
        REG_X0 + 16 | REG_X0 + 17 | REG_X0 + 18 | REG_X0 + 19 | REG_X0 + 20 | REG_X0 + 21 | REG_X0 + 22 | REG_X0 + 23 | REG_X0 + 24 | REG_X0 + 25 | REG_X0 + 26 | REG_X0 + 27 | REG_X0 + 28 | REG_X0 + 29 | REG_X0 + 30 | REG_X0 + 31 => {
            return YXR_EVEX
        }
        REG_Y0 + 0 | REG_Y0 + 1 | REG_Y0 + 2 | REG_Y0 + 3 | REG_Y0 + 4 | REG_Y0 + 5 | REG_Y0 + 6 | REG_Y0 + 7 | REG_Y0 + 8 | REG_Y0 + 9 | REG_Y0 + 10 | REG_Y0 + 11 | REG_Y0 + 12 | REG_Y0 + 13 | REG_Y0 + 14 | REG_Y0 + 15 => {
            return YYR
        }
        REG_Y0 + 16 | REG_Y0 + 17 | REG_Y0 + 18 | REG_Y0 + 19 | REG_Y0 + 20 | REG_Y0 + 21 | REG_Y0 + 22 | REG_Y0 + 23 | REG_Y0 + 24 | REG_Y0 + 25 | REG_Y0 + 26 | REG_Y0 + 27 | REG_Y0 + 28 | REG_Y0 + 29 | REG_Y0 + 30 | REG_Y0 + 31 => {
            return YYR_EVEX
        }
        REG_Z0 + 0 | REG_Z0 + 1 | REG_Z0 + 2 | REG_Z0 + 3 | REG_Z0 + 4 | REG_Z0 + 5 | REG_Z0 + 6 | REG_Z0 + 7 => {
            return YZR
        }
        REG_Z0 + 8 | REG_Z0 + 9 | REG_Z0 + 10 | REG_Z0 + 11 | REG_Z0 + 12 | REG_Z0 + 13 | REG_Z0 + 14 | REG_Z0 + 15 | REG_Z0 + 16 | REG_Z0 + 17 | REG_Z0 + 18 | REG_Z0 + 19 | REG_Z0 + 20 | REG_Z0 + 21 | REG_Z0 + 22 | REG_Z0 + 23 | REG_Z0 + 24 | REG_Z0 + 25 | REG_Z0 + 26 | REG_Z0 + 27 | REG_Z0 + 28 | REG_Z0 + 29 | REG_Z0 + 30 | REG_Z0 + 31 => {
            if ctxt.arch.arch.family == sys::I386 {
                return YXXX
            }
            return YZR
        }
        REG_K0 => {
            return YK0
        }
        REG_K0 + 1 | REG_K0 + 2 | REG_K0 + 3 | REG_K0 + 4 | REG_K0 + 5 | REG_K0 + 6 | REG_K0 + 7 => {
            return YKNOT0
        }
        REG_CS => {
            return YCS
        }
        REG_SS => {
            return YSS
        }
        REG_DS => {
            return YDS
        }
        REG_ES => {
            return YES
        }
        REG_FS => {
            return YFS
        }
        REG_GS => {
            return YGS
        }
        REG_TLS => {
            return YTLS
        }
        REG_GDTR => {
            return YGDTR
        }
        REG_IDTR => {
            return YIDTR
        }
        REG_LDTR => {
            return YLDTR
        }
        REG_MSW => {
            return YMSW
        }
        REG_TASK => {
            return YTASK
        }
        REG_CR + 0 => {
            return YCR0
        }
        REG_CR + 1 => {
            return YCR1
        }
        REG_CR + 2 => {
            return YCR2
        }
        REG_CR + 3 => {
            return YCR3
        }
        REG_CR + 4 => {
            return YCR4
        }
        REG_CR + 5 => {
            return YCR5
        }
        REG_CR + 6 => {
            return YCR6
        }
        REG_CR + 7 => {
            return YCR7
        }
        REG_CR + 8 => {
            return YCR8
        }
        REG_DR + 0 => {
            return YDR0
        }
        REG_DR + 1 => {
            return YDR1
        }
        REG_DR + 2 => {
            return YDR2
        }
        REG_DR + 3 => {
            return YDR3
        }
        REG_DR + 4 => {
            return YDR4
        }
        REG_DR + 5 => {
            return YDR5
        }
        REG_DR + 6 => {
            return YDR6
        }
        REG_DR + 7 => {
            return YDR7
        }
        REG_TR + 0 => {
            return YTR0
        }
        REG_TR + 1 => {
            return YTR1
        }
        REG_TR + 2 => {
            return YTR2
        }
        REG_TR + 3 => {
            return YTR3
        }
        REG_TR + 4 => {
            return YTR4
        }
        REG_TR + 5 => {
            return YTR5
        }
        REG_TR + 6 => {
            return YTR6
        }
        REG_TR + 7 => {
            return YTR7
        }
    }
    return YXXX
}

// AsmBuf is a simple buffer to assemble variable-length x86 instructions into
// and hold assembly state.
export struct AsmBuf {
    buf: [byte; 100],
    off: integer,
    rexflag: integer,
    vexflag: boolean,
    evexflag: boolean,
    rep: boolean,
    repn: boolean,
    lock: boolean,
    evex: EvexBits,
}

// AsmBuf.put1 appends one byte to the end of the buffer.
export function (mutable ab: &AsmBuf).put1(x: byte) {
    ab.buf[ab.off] = x
    ab.off += 1
}

// AsmBuf.put2 appends two bytes to the end of the buffer.
export function (mutable ab: &AsmBuf).put2(x: byte, y: byte) {
    ab.buf[ab.off + 0] = x
    ab.buf[ab.off + 1] = y
    ab.off += 2
}

// AsmBuf.put3 appends three bytes to the end of the buffer.
export function (mutable ab: &AsmBuf).put3(x: byte, y: byte, z: byte) {
    ab.buf[ab.off + 0] = x
    ab.buf[ab.off + 1] = y
    ab.buf[ab.off + 2] = z
    ab.off += 3
}

// AsmBuf.put4 appends four bytes to the end of the buffer.
export function (mutable ab: &AsmBuf).put4(x: byte, y: byte, z: byte, w: byte) {
    ab.buf[ab.off + 0] = x
    ab.buf[ab.off + 1] = y
    ab.buf[ab.off + 2] = z
    ab.buf[ab.off + 3] = w
    ab.off += 4
}

// AsmBuf.put_int16 writes v into the buffer using little-endian encoding.
export function (mutable ab: &AsmBuf).put_int16(v: int16) {
    ab.buf[ab.off + 0] = v as byte
    ab.buf[ab.off + 1] = (v >> 8) as byte
    ab.off += 2
}

// AsmBuf.put_int32 writes v into the buffer using little-endian encoding.
export function (mutable ab: &AsmBuf).put_int32(v: int32) {
    ab.buf[ab.off + 0] = v as byte
    ab.buf[ab.off + 1] = (v >> 8) as byte
    ab.buf[ab.off + 2] = (v >> 16) as byte
    ab.buf[ab.off + 3] = (v >> 24) as byte
    ab.off += 4
}

// AsmBuf.put_int64 writes v into the buffer using little-endian encoding.
export function (mutable ab: &AsmBuf).put_int64(v: int64) {
    ab.buf[ab.off + 0] = v as byte
    ab.buf[ab.off + 1] = (v >> 8) as byte
    ab.buf[ab.off + 2] = (v >> 16) as byte
    ab.buf[ab.off + 3] = (v >> 24) as byte
    ab.buf[ab.off + 4] = (v >> 32) as byte
    ab.buf[ab.off + 5] = (v >> 40) as byte
    ab.buf[ab.off + 6] = (v >> 48) as byte
    ab.buf[ab.off + 7] = (v >> 56) as byte
    ab.off += 8
}

// AsmBuf.put copies b into the buffer.
export function (mutable ab: &AsmBuf).put(b: [byte]) {
    ab.buf[ab.off..].copy_from(b)
    ab.off += b.length()
}

// AsmBuf.put_op_bytes_lit writes zero terminated sequence of bytes from op,
// starting at specified offset (e.g. z counter value).
// Trailing 0 is not written.
// Intended to be used for literal Z cases.
// Literal Z cases usually have "Zlit" in their name (Zlit, Zlitr_m, Zlitm_r).
export function (mutable ab: &AsmBuf).put_op_bytes_lit(mutable offset: integer, op: &OpBytes) {
    while op[offset] as integer != 0 {
        ab.put1(op[offset])
        offset += 1
    }
}

// AsmBuf.insert inserts b at offset i.
export function (mutable ab: &AsmBuf).insert(i: integer, b: byte) {
    ab.off += 1
    ab.buf[i + 1..<ab.off].copy_from(ab.buf[i..<ab.off - 1])
    ab.buf[i] = b
}

// AsmBuf.last returns the byte at the end of the buffer.
export function (ab: &AsmBuf).last() -> byte {
    return ab.buf[ab.off - 1]
}

// AsmBuf.len returns the length of the buffer.
export function (ab: &AsmBuf).len() -> integer {
    return ab.off
}

// AsmBuf.bytes returns the contents of the buffer.
export function (ab: &AsmBuf).bytes() -> [byte] {
    return ab.buf[..<ab.off]
}

// AsmBuf.reset empties the buffer.
export function (mutable ab: &AsmBuf).reset() {
    ab.off = 0
}

// AsmBuf.at returns the byte at offset i.
export function (ab: &AsmBuf).at(i: integer) -> byte {
    return ab.buf[i]
}

// AsmBuf.asmidx emits SIB byte.
function (mutable ab: &AsmBuf).asmidx(mutable ctxt: &obj::Link, scale: integer, index: integer, base: integer) {
    let mutable i: integer = 0
    when index is {
        REG_NONE => {
            i = 4 << 3
            jump 'bas
        }
        REG_R8 | REG_R9 | REG_R10 | REG_R11 | REG_R12 | REG_R13 | REG_R14 | REG_R15 | REG_X8 | REG_X9 | REG_X10 | REG_X11 | REG_X12 | REG_X13 | REG_X14 | REG_X15 | REG_X16 | REG_X17 | REG_X18 | REG_X19 | REG_X20 | REG_X21 | REG_X22 | REG_X23 | REG_X24 | REG_X25 | REG_X26 | REG_X27 | REG_X28 | REG_X29 | REG_X30 | REG_X31 | REG_Y8 | REG_Y9 | REG_Y10 | REG_Y11 | REG_Y12 | REG_Y13 | REG_Y14 | REG_Y15 | REG_Y16 | REG_Y17 | REG_Y18 | REG_Y19 | REG_Y20 | REG_Y21 | REG_Y22 | REG_Y23 | REG_Y24 | REG_Y25 | REG_Y26 | REG_Y27 | REG_Y28 | REG_Y29 | REG_Y30 | REG_Y31 | REG_Z8 | REG_Z9 | REG_Z10 | REG_Z11 | REG_Z12 | REG_Z13 | REG_Z14 | REG_Z15 | REG_Z16 | REG_Z17 | REG_Z18 | REG_Z19 | REG_Z20 | REG_Z21 | REG_Z22 | REG_Z23 | REG_Z24 | REG_Z25 | REG_Z26 | REG_Z27 | REG_Z28 | REG_Z29 | REG_Z30 | REG_Z31 => {
            if ctxt.arch.arch.family == sys::I386 {
                jump 'bad
            }
            {
                i = reg[index] << 3
            }
        }
        REG_AX | REG_CX | REG_DX | REG_BX | REG_BP | REG_SI | REG_DI | REG_X0 | REG_X1 | REG_X2 | REG_X3 | REG_X4 | REG_X5 | REG_X6 | REG_X7 | REG_Y0 | REG_Y1 | REG_Y2 | REG_Y3 | REG_Y4 | REG_Y5 | REG_Y6 | REG_Y7 | REG_Z0 | REG_Z1 | REG_Z2 | REG_Z3 | REG_Z4 | REG_Z5 | REG_Z6 | REG_Z7 => {
            i = reg[index] << 3
        }
        _ => {
            jump 'bad
        }
    }
    when scale is {
        1 => {
            break
        }
        2 => {
            i |= 1 << 6
        }
        4 => {
            i |= 2 << 6
        }
        8 => {
            i |= 3 << 6
        }
        _ => {
            jump 'bad
        }
    }
    label 'bas:
    when base is {
        REG_NONE => {
            i |= 5
        }
        REG_R8 | REG_R9 | REG_R10 | REG_R11 | REG_R12 | REG_R13 | REG_R14 | REG_R15 => {
            if ctxt.arch.arch.family == sys::I386 {
                jump 'bad
            }
            {
                i |= reg[base]
            }
        }
        REG_AX | REG_CX | REG_DX | REG_BX | REG_SP | REG_BP | REG_SI | REG_DI => {
            i |= reg[base]
        }
        _ => {
            jump 'bad
        }
    }
    ab.put1(i as byte)
    return
    label 'bad:
    ctxt.diag("asmidx: bad address %d/%s/%s", scale, rconv(index), rconv(base))
    ab.put1(0)
}

function (mutable ab: &AsmBuf).relput4(mutable ctxt: &obj::Link, mutable cursym: &obj::LSym, p: &obj::Prog, a: &obj::Addr) {
    let mutable rel = obj::Reloc {}
    let v = vaddr(ctxt, p, a, &rel)
    if rel.siz != 0 {
        if rel.siz != 4 {
            ctxt.diag("bad reloc")
        }
        rel.off = (p.pc + (ab.len() as int64)) as int32
        cursym.add_rel(ctxt, rel)
    }
    ab.put_int32(v as int32)
}

function vaddr(mutable ctxt: &obj::Link, p: &obj::Prog, a: &obj::Addr, mutable r: &obj::Reloc) -> int64 {
    if r != nil {
        *r = obj::Reloc {}
    }
    when a.name is {
        obj::NAME_STATIC | obj::NAME_GOTREF | obj::NAME_EXTERN => {
            let s = a.sym
            if r == nil {
                ctxt.diag("need reloc for %v", obj::dconv(p, a))
                log::fatalf("reloc")
            }
            if a.name == obj::NAME_GOTREF {
                r.siz = 4
                r.type = objabi::R_GOTPCREL
            } else if use_abs(ctxt, s) {
                r.siz = 4
                r.type = objabi::R_ADDR
            } else {
                r.siz = 4
                r.type = objabi::R_PCREL
            }
            r.off = -1
            r.sym = s
            r.add = a.offset
            return 0
        }
    }
    if (a.type == obj::TYPE_MEM or a.type == obj::TYPE_ADDR) and a.reg == REG_TLS {
        if r == nil {
            ctxt.diag("need reloc for %v", obj::dconv(p, a))
            log::fatalf("reloc")
        }
        if not ctxt.flag_shared or is_android or ctxt.headtype == objabi::HDARWIN {
            r.type = objabi::R_TLS_LE
            r.siz = 4
            r.off = -1
            r.add = a.offset
        }
        return 0
    }
    return a.offset
}

function (mutable ab: &AsmBuf).asmandsz(mutable ctxt: &obj::Link, mutable cursym: &obj::LSym, p: &obj::Prog, a: &obj::Addr, r: integer, mutable rex: integer, m64: integer) {
    let mutable base: integer = 0
    let mutable rel = obj::Reloc {}
    rex &= 0x40 | RXR
    if a.offset != a.offset as int32 as int64 {
        let overflow_ok = (ctxt.arch.arch.family == sys::AMD64 and p.as == ALEAL) or (ctxt.arch.arch.family != sys::AMD64 and a.offset as uint32 as int64 == a.offset and ab.rexflag & RXW == 0)
        if not overflow_ok {
            ctxt.diag("offset too large in %s", p)
        }
    }
    let mutable v = a.offset as int32
    rel.siz = 0
    when a.type is {
        obj::TYPE_ADDR => {
            if a.name == obj::NAME_NONE {
                ctxt.diag("unexpected TYPE_ADDR with NAME_NONE")
            }
            if a.index == REG_TLS {
                ctxt.diag("unexpected TYPE_ADDR with index==REG_TLS")
            }
            jump 'bad
        }
        obj::TYPE_REG => {
            const REG_FIRST = REG_AL
            const REG_LAST = REG_Z31
            if a.reg < REG_FIRST or REG_LAST < a.reg {
                jump 'bad
            }
            if v != 0 {
                jump 'bad
            }
            ab.put1(((3 << 6) | (reg[a.reg] << 0) | (r << 3)) as byte)
            ab.rexflag |= (regrex[a.reg] & (0x40 | RXB)) | rex
            return
        }
    }
    if a.type != obj::TYPE_MEM {
        jump 'bad
    }
    if a.index != REG_NONE and a.index != REG_TLS and not (REG_CS <= a.index and a.index <= REG_GS) {
        let mutable base = a.reg as integer
        when a.name is {
            obj::NAME_EXTERN | obj::NAME_GOTREF | obj::NAME_STATIC => {
                if not use_abs(ctxt, a.sym) and ctxt.arch.arch.family == sys::AMD64 {
                    jump 'bad
                }
                if ctxt.arch.arch.family == sys::I386 and ctxt.flag_shared {
                } else {
                    base = REG_NONE
                }
                v = vaddr(ctxt, p, a, &rel) as int32
            }
            obj::NAME_AUTO | obj::NAME_PARAM => {
                base = REG_SP
            }
        }
        ab.rexflag |= (regrex[a.index as integer] & RXX) | (regrex[base] & RXB) | rex
        if base == REG_NONE {
            ab.put1(((0 << 6) | (4 << 0) | (r << 3)) as byte)
            ab.asmidx(ctxt, a.scale as integer, a.index as integer, base)
            jump 'putrelv
        }
        if v == 0 and rel.siz == 0 and base != REG_BP and base != REG_R13 {
            ab.put1(((0 << 6) | (4 << 0) | (r << 3)) as byte)
            ab.asmidx(ctxt, a.scale as integer, a.index as integer, base)
            return
        }
        {
            let (disp8, ok) = to_disp8(v, p, ab)
            if ok and rel.siz == 0 {
                ab.put1(((1 << 6) | (4 << 0) | (r << 3)) as byte)
                ab.asmidx(ctxt, a.scale as integer, a.index as integer, base)
                ab.put1(disp8)
                return
            }
        }
        ab.put1(((2 << 6) | (4 << 0) | (r << 3)) as byte)
        ab.asmidx(ctxt, a.scale as integer, a.index as integer, base)
        jump 'putrelv
    }
    base = a.reg as integer
    when a.name is {
        obj::NAME_STATIC | obj::NAME_GOTREF | obj::NAME_EXTERN => {
            if a.sym == nil {
                ctxt.diag("bad addr: %v", p)
            }
            if ctxt.arch.arch.family == sys::I386 and ctxt.flag_shared {
            } else {
                base = REG_NONE
            }
            v = vaddr(ctxt, p, a, &rel) as int32
        }
        obj::NAME_AUTO | obj::NAME_PARAM => {
            base = REG_SP
        }
    }
    if base == REG_TLS {
        v = vaddr(ctxt, p, a, &rel) as int32
    }
    ab.rexflag |= (regrex[base] & RXB) | rex
    if base == REG_NONE or (REG_CS <= base and base <= REG_GS) or base == REG_TLS {
        if ((a.sym == nil or not use_abs(ctxt, a.sym)) and base == REG_NONE and (a.name == obj::NAME_STATIC or a.name == obj::NAME_EXTERN or a.name == obj::NAME_GOTREF)) or ctxt.arch.arch.family != sys::AMD64 {
            if a.name == obj::NAME_GOTREF and (a.offset != 0 or a.index != 0 or a.scale != 0) {
                ctxt.diag("%v has offset against gotref", p)
            }
            ab.put1(((0 << 6) | (5 << 0) | (r << 3)) as byte)
            jump 'putrelv
        }
        ab.put2(((0 << 6) | (4 << 0) | (r << 3)) as byte, (0 << 6) | (4 << 3) | (5 << 0))
        jump 'putrelv
    }
    if base == REG_SP or base == REG_R12 {
        if v == 0 {
            ab.put1(((0 << 6) | (reg[base] << 0) | (r << 3)) as byte)
            ab.asmidx(ctxt, a.scale as integer, REG_NONE, base)
            return
        }
        {
            let (disp8, ok) = to_disp8(v, p, ab)
            if ok {
                ab.put1(((1 << 6) | (reg[base] << 0) | (r << 3)) as byte)
                ab.asmidx(ctxt, a.scale as integer, REG_NONE, base)
                ab.put1(disp8)
                return
            }
        }
        ab.put1(((2 << 6) | (reg[base] << 0) | (r << 3)) as byte)
        ab.asmidx(ctxt, a.scale as integer, REG_NONE, base)
        jump 'putrelv
    }
    if REG_AX <= base and base <= REG_R15 {
        if a.index == REG_TLS and not ctxt.flag_shared and not is_android and ctxt.headtype != objabi::HWINDOWS {
            rel = obj::Reloc {}
            rel.type = objabi::R_TLS_LE
            rel.siz = 4
            rel.sym = nil
            rel.add = v as int64
            v = 0
        }
        if v == 0 and rel.siz == 0 and base != REG_BP and base != REG_R13 {
            ab.put1(((0 << 6) | (reg[base] << 0) | (r << 3)) as byte)
            return
        }
        {
            let (disp8, ok) = to_disp8(v, p, ab)
            if ok and rel.siz == 0 {
                ab.put2(((1 << 6) | (reg[base] << 0) | (r << 3)) as byte, disp8)
                return
            }
        }
        ab.put1(((2 << 6) | (reg[base] << 0) | (r << 3)) as byte)
        jump 'putrelv
    }
    jump 'bad
    label 'putrelv:
    if rel.siz != 0 {
        if rel.siz != 4 {
            ctxt.diag("bad rel")
            jump 'bad
        }
        rel.off = (p.pc + (ab.len() as int64)) as int32
        cursym.add_rel(ctxt, rel)
    }
    ab.put_int32(v)
    return
    label 'bad:
    ctxt.diag("asmand: bad address %v", obj::dconv(p, a))
}

function (mutable ab: &AsmBuf).asmand(ctxt: &obj::Link, cursym: &obj::LSym, p: &obj::Prog, a: &obj::Addr, ra: &obj::Addr) {
    ab.asmandsz(ctxt, cursym, p, a, reg[ra.reg], regrex[ra.reg], 0)
}

function (mutable ab: &AsmBuf).asmando(ctxt: &obj::Link, cursym: &obj::LSym, p: &obj::Prog, a: &obj::Addr, o: integer) {
    ab.asmandsz(ctxt, cursym, p, a, o, 0, 0)
}

function bytereg(mutable a: &obj::Addr, mutable t: &uint8) {
    if a.type == obj::TYPE_REG and a.index == REG_NONE and REG_AX <= a.reg and a.reg <= REG_R15 {
        a.reg += REG_AL - REG_AX
        *t = 0
    }
}

function unbytereg(mutable a: &obj::Addr, mutable t: &uint8) {
    if a.type == obj::TYPE_REG and a.index == REG_NONE and REG_AL <= a.reg and a.reg <= REG_R15_B {
        a.reg += REG_AX - REG_AL
        *t = 0
    }
}

const MOV_LIT: uint8 = 0

const MOV_REG_MEM: uint8 = 1

const MOV_MEM_REG: uint8 = 2

const MOV_REG_MEM2OP: uint8 = 3

const MOV_MEM_REG2OP: uint8 = 4

const MOV_FULL_PTR: uint8 = 5

const MOV_DOUBLE_SHIFT: uint8 = 6

const MOV_TLS_REG: uint8 = 7

let ymovtab: [Movtab] = [
    Movtab { as: APUSHL, ft: YCS, f3t: YNONE, tt: YNONE, code: MOV_LIT, op: ([uint8; 4]) { 0x0e, 0 } },
    Movtab { as: APUSHL, ft: YSS, f3t: YNONE, tt: YNONE, code: MOV_LIT, op: ([uint8; 4]) { 0x16, 0 } },
    Movtab { as: APUSHL, ft: YDS, f3t: YNONE, tt: YNONE, code: MOV_LIT, op: ([uint8; 4]) { 0x1e, 0 } },
    Movtab { as: APUSHL, ft: YES, f3t: YNONE, tt: YNONE, code: MOV_LIT, op: ([uint8; 4]) { 0x06, 0 } },
    Movtab { as: APUSHL, ft: YFS, f3t: YNONE, tt: YNONE, code: MOV_LIT, op: ([uint8; 4]) { 0x0f, 0xa0, 0 } },
    Movtab { as: APUSHL, ft: YGS, f3t: YNONE, tt: YNONE, code: MOV_LIT, op: ([uint8; 4]) { 0x0f, 0xa8, 0 } },
    Movtab { as: APUSHQ, ft: YFS, f3t: YNONE, tt: YNONE, code: MOV_LIT, op: ([uint8; 4]) { 0x0f, 0xa0, 0 } },
    Movtab { as: APUSHQ, ft: YGS, f3t: YNONE, tt: YNONE, code: MOV_LIT, op: ([uint8; 4]) { 0x0f, 0xa8, 0 } },
    Movtab { as: APUSHW, ft: YCS, f3t: YNONE, tt: YNONE, code: MOV_LIT, op: ([uint8; 4]) { PE, 0x0e, 0 } },
    Movtab { as: APUSHW, ft: YSS, f3t: YNONE, tt: YNONE, code: MOV_LIT, op: ([uint8; 4]) { PE, 0x16, 0 } },
    Movtab { as: APUSHW, ft: YDS, f3t: YNONE, tt: YNONE, code: MOV_LIT, op: ([uint8; 4]) { PE, 0x1e, 0 } },
    Movtab { as: APUSHW, ft: YES, f3t: YNONE, tt: YNONE, code: MOV_LIT, op: ([uint8; 4]) { PE, 0x06, 0 } },
    Movtab { as: APUSHW, ft: YFS, f3t: YNONE, tt: YNONE, code: MOV_LIT, op: ([uint8; 4]) { PE, 0x0f, 0xa0, 0 } },
    Movtab { as: APUSHW, ft: YGS, f3t: YNONE, tt: YNONE, code: MOV_LIT, op: ([uint8; 4]) { PE, 0x0f, 0xa8, 0 } },
    Movtab { as: APOPL, ft: YNONE, f3t: YNONE, tt: YDS, code: MOV_LIT, op: ([uint8; 4]) { 0x1f, 0 } },
    Movtab { as: APOPL, ft: YNONE, f3t: YNONE, tt: YES, code: MOV_LIT, op: ([uint8; 4]) { 0x07, 0 } },
    Movtab { as: APOPL, ft: YNONE, f3t: YNONE, tt: YSS, code: MOV_LIT, op: ([uint8; 4]) { 0x17, 0 } },
    Movtab { as: APOPL, ft: YNONE, f3t: YNONE, tt: YFS, code: MOV_LIT, op: ([uint8; 4]) { 0x0f, 0xa1, 0 } },
    Movtab { as: APOPL, ft: YNONE, f3t: YNONE, tt: YGS, code: MOV_LIT, op: ([uint8; 4]) { 0x0f, 0xa9, 0 } },
    Movtab { as: APOPQ, ft: YNONE, f3t: YNONE, tt: YFS, code: MOV_LIT, op: ([uint8; 4]) { 0x0f, 0xa1, 0 } },
    Movtab { as: APOPQ, ft: YNONE, f3t: YNONE, tt: YGS, code: MOV_LIT, op: ([uint8; 4]) { 0x0f, 0xa9, 0 } },
    Movtab { as: APOPW, ft: YNONE, f3t: YNONE, tt: YDS, code: MOV_LIT, op: ([uint8; 4]) { PE, 0x1f, 0 } },
    Movtab { as: APOPW, ft: YNONE, f3t: YNONE, tt: YES, code: MOV_LIT, op: ([uint8; 4]) { PE, 0x07, 0 } },
    Movtab { as: APOPW, ft: YNONE, f3t: YNONE, tt: YSS, code: MOV_LIT, op: ([uint8; 4]) { PE, 0x17, 0 } },
    Movtab { as: APOPW, ft: YNONE, f3t: YNONE, tt: YFS, code: MOV_LIT, op: ([uint8; 4]) { PE, 0x0f, 0xa1, 0 } },
    Movtab { as: APOPW, ft: YNONE, f3t: YNONE, tt: YGS, code: MOV_LIT, op: ([uint8; 4]) { PE, 0x0f, 0xa9, 0 } },
    Movtab { as: AMOVW, ft: YES, f3t: YNONE, tt: YML, code: MOV_REG_MEM, op: ([uint8; 4]) { 0x8c, 0, 0, 0 } },
    Movtab { as: AMOVW, ft: YCS, f3t: YNONE, tt: YML, code: MOV_REG_MEM, op: ([uint8; 4]) { 0x8c, 1, 0, 0 } },
    Movtab { as: AMOVW, ft: YSS, f3t: YNONE, tt: YML, code: MOV_REG_MEM, op: ([uint8; 4]) { 0x8c, 2, 0, 0 } },
    Movtab { as: AMOVW, ft: YDS, f3t: YNONE, tt: YML, code: MOV_REG_MEM, op: ([uint8; 4]) { 0x8c, 3, 0, 0 } },
    Movtab { as: AMOVW, ft: YFS, f3t: YNONE, tt: YML, code: MOV_REG_MEM, op: ([uint8; 4]) { 0x8c, 4, 0, 0 } },
    Movtab { as: AMOVW, ft: YGS, f3t: YNONE, tt: YML, code: MOV_REG_MEM, op: ([uint8; 4]) { 0x8c, 5, 0, 0 } },
    Movtab { as: AMOVW, ft: YML, f3t: YNONE, tt: YES, code: MOV_MEM_REG, op: ([uint8; 4]) { 0x8e, 0, 0, 0 } },
    Movtab { as: AMOVW, ft: YML, f3t: YNONE, tt: YCS, code: MOV_MEM_REG, op: ([uint8; 4]) { 0x8e, 1, 0, 0 } },
    Movtab { as: AMOVW, ft: YML, f3t: YNONE, tt: YSS, code: MOV_MEM_REG, op: ([uint8; 4]) { 0x8e, 2, 0, 0 } },
    Movtab { as: AMOVW, ft: YML, f3t: YNONE, tt: YDS, code: MOV_MEM_REG, op: ([uint8; 4]) { 0x8e, 3, 0, 0 } },
    Movtab { as: AMOVW, ft: YML, f3t: YNONE, tt: YFS, code: MOV_MEM_REG, op: ([uint8; 4]) { 0x8e, 4, 0, 0 } },
    Movtab { as: AMOVW, ft: YML, f3t: YNONE, tt: YGS, code: MOV_MEM_REG, op: ([uint8; 4]) { 0x8e, 5, 0, 0 } },
    Movtab { as: AMOVL, ft: YCR0, f3t: YNONE, tt: YRL, code: MOV_REG_MEM2OP, op: ([uint8; 4]) { 0x0f, 0x20, 0, 0 } },
    Movtab { as: AMOVL, ft: YCR2, f3t: YNONE, tt: YRL, code: MOV_REG_MEM2OP, op: ([uint8; 4]) { 0x0f, 0x20, 2, 0 } },
    Movtab { as: AMOVL, ft: YCR3, f3t: YNONE, tt: YRL, code: MOV_REG_MEM2OP, op: ([uint8; 4]) { 0x0f, 0x20, 3, 0 } },
    Movtab { as: AMOVL, ft: YCR4, f3t: YNONE, tt: YRL, code: MOV_REG_MEM2OP, op: ([uint8; 4]) { 0x0f, 0x20, 4, 0 } },
    Movtab { as: AMOVL, ft: YCR8, f3t: YNONE, tt: YRL, code: MOV_REG_MEM2OP, op: ([uint8; 4]) { 0x0f, 0x20, 8, 0 } },
    Movtab { as: AMOVQ, ft: YCR0, f3t: YNONE, tt: YRL, code: MOV_REG_MEM2OP, op: ([uint8; 4]) { 0x0f, 0x20, 0, 0 } },
    Movtab { as: AMOVQ, ft: YCR2, f3t: YNONE, tt: YRL, code: MOV_REG_MEM2OP, op: ([uint8; 4]) { 0x0f, 0x20, 2, 0 } },
    Movtab { as: AMOVQ, ft: YCR3, f3t: YNONE, tt: YRL, code: MOV_REG_MEM2OP, op: ([uint8; 4]) { 0x0f, 0x20, 3, 0 } },
    Movtab { as: AMOVQ, ft: YCR4, f3t: YNONE, tt: YRL, code: MOV_REG_MEM2OP, op: ([uint8; 4]) { 0x0f, 0x20, 4, 0 } },
    Movtab { as: AMOVQ, ft: YCR8, f3t: YNONE, tt: YRL, code: MOV_REG_MEM2OP, op: ([uint8; 4]) { 0x0f, 0x20, 8, 0 } },
    Movtab { as: AMOVL, ft: YRL, f3t: YNONE, tt: YCR0, code: MOV_MEM_REG2OP, op: ([uint8; 4]) { 0x0f, 0x22, 0, 0 } },
    Movtab { as: AMOVL, ft: YRL, f3t: YNONE, tt: YCR2, code: MOV_MEM_REG2OP, op: ([uint8; 4]) { 0x0f, 0x22, 2, 0 } },
    Movtab { as: AMOVL, ft: YRL, f3t: YNONE, tt: YCR3, code: MOV_MEM_REG2OP, op: ([uint8; 4]) { 0x0f, 0x22, 3, 0 } },
    Movtab { as: AMOVL, ft: YRL, f3t: YNONE, tt: YCR4, code: MOV_MEM_REG2OP, op: ([uint8; 4]) { 0x0f, 0x22, 4, 0 } },
    Movtab { as: AMOVL, ft: YRL, f3t: YNONE, tt: YCR8, code: MOV_MEM_REG2OP, op: ([uint8; 4]) { 0x0f, 0x22, 8, 0 } },
    Movtab { as: AMOVQ, ft: YRL, f3t: YNONE, tt: YCR0, code: MOV_MEM_REG2OP, op: ([uint8; 4]) { 0x0f, 0x22, 0, 0 } },
    Movtab { as: AMOVQ, ft: YRL, f3t: YNONE, tt: YCR2, code: MOV_MEM_REG2OP, op: ([uint8; 4]) { 0x0f, 0x22, 2, 0 } },
    Movtab { as: AMOVQ, ft: YRL, f3t: YNONE, tt: YCR3, code: MOV_MEM_REG2OP, op: ([uint8; 4]) { 0x0f, 0x22, 3, 0 } },
    Movtab { as: AMOVQ, ft: YRL, f3t: YNONE, tt: YCR4, code: MOV_MEM_REG2OP, op: ([uint8; 4]) { 0x0f, 0x22, 4, 0 } },
    Movtab { as: AMOVQ, ft: YRL, f3t: YNONE, tt: YCR8, code: MOV_MEM_REG2OP, op: ([uint8; 4]) { 0x0f, 0x22, 8, 0 } },
    Movtab { as: AMOVL, ft: YDR0, f3t: YNONE, tt: YRL, code: MOV_REG_MEM2OP, op: ([uint8; 4]) { 0x0f, 0x21, 0, 0 } },
    Movtab { as: AMOVL, ft: YDR6, f3t: YNONE, tt: YRL, code: MOV_REG_MEM2OP, op: ([uint8; 4]) { 0x0f, 0x21, 6, 0 } },
    Movtab { as: AMOVL, ft: YDR7, f3t: YNONE, tt: YRL, code: MOV_REG_MEM2OP, op: ([uint8; 4]) { 0x0f, 0x21, 7, 0 } },
    Movtab { as: AMOVQ, ft: YDR0, f3t: YNONE, tt: YRL, code: MOV_REG_MEM2OP, op: ([uint8; 4]) { 0x0f, 0x21, 0, 0 } },
    Movtab { as: AMOVQ, ft: YDR2, f3t: YNONE, tt: YRL, code: MOV_REG_MEM2OP, op: ([uint8; 4]) { 0x0f, 0x21, 2, 0 } },
    Movtab { as: AMOVQ, ft: YDR3, f3t: YNONE, tt: YRL, code: MOV_REG_MEM2OP, op: ([uint8; 4]) { 0x0f, 0x21, 3, 0 } },
    Movtab { as: AMOVQ, ft: YDR6, f3t: YNONE, tt: YRL, code: MOV_REG_MEM2OP, op: ([uint8; 4]) { 0x0f, 0x21, 6, 0 } },
    Movtab { as: AMOVQ, ft: YDR7, f3t: YNONE, tt: YRL, code: MOV_REG_MEM2OP, op: ([uint8; 4]) { 0x0f, 0x21, 7, 0 } },
    Movtab { as: AMOVL, ft: YRL, f3t: YNONE, tt: YDR0, code: MOV_MEM_REG2OP, op: ([uint8; 4]) { 0x0f, 0x23, 0, 0 } },
    Movtab { as: AMOVL, ft: YRL, f3t: YNONE, tt: YDR6, code: MOV_MEM_REG2OP, op: ([uint8; 4]) { 0x0f, 0x23, 6, 0 } },
    Movtab { as: AMOVL, ft: YRL, f3t: YNONE, tt: YDR7, code: MOV_MEM_REG2OP, op: ([uint8; 4]) { 0x0f, 0x23, 7, 0 } },
    Movtab { as: AMOVQ, ft: YRL, f3t: YNONE, tt: YDR0, code: MOV_MEM_REG2OP, op: ([uint8; 4]) { 0x0f, 0x23, 0, 0 } },
    Movtab { as: AMOVQ, ft: YRL, f3t: YNONE, tt: YDR2, code: MOV_MEM_REG2OP, op: ([uint8; 4]) { 0x0f, 0x23, 2, 0 } },
    Movtab { as: AMOVQ, ft: YRL, f3t: YNONE, tt: YDR3, code: MOV_MEM_REG2OP, op: ([uint8; 4]) { 0x0f, 0x23, 3, 0 } },
    Movtab { as: AMOVQ, ft: YRL, f3t: YNONE, tt: YDR6, code: MOV_MEM_REG2OP, op: ([uint8; 4]) { 0x0f, 0x23, 6, 0 } },
    Movtab { as: AMOVQ, ft: YRL, f3t: YNONE, tt: YDR7, code: MOV_MEM_REG2OP, op: ([uint8; 4]) { 0x0f, 0x23, 7, 0 } },
    Movtab { as: AMOVL, ft: YTR6, f3t: YNONE, tt: YML, code: MOV_REG_MEM2OP, op: ([uint8; 4]) { 0x0f, 0x24, 6, 0 } },
    Movtab { as: AMOVL, ft: YTR7, f3t: YNONE, tt: YML, code: MOV_REG_MEM2OP, op: ([uint8; 4]) { 0x0f, 0x24, 7, 0 } },
    Movtab { as: AMOVL, ft: YML, f3t: YNONE, tt: YTR6, code: MOV_MEM_REG2OP, op: ([uint8; 4]) { 0x0f, 0x26, 6, 0xff } },
    Movtab { as: AMOVL, ft: YML, f3t: YNONE, tt: YTR7, code: MOV_MEM_REG2OP, op: ([uint8; 4]) { 0x0f, 0x26, 7, 0xff } },
    Movtab { as: AMOVL, ft: YM, f3t: YNONE, tt: YGDTR, code: MOV_MEM_REG2OP, op: ([uint8; 4]) { 0x0f, 0x01, 2, 0 } },
    Movtab { as: AMOVL, ft: YGDTR, f3t: YNONE, tt: YM, code: MOV_REG_MEM2OP, op: ([uint8; 4]) { 0x0f, 0x01, 0, 0 } },
    Movtab { as: AMOVL, ft: YM, f3t: YNONE, tt: YIDTR, code: MOV_MEM_REG2OP, op: ([uint8; 4]) { 0x0f, 0x01, 3, 0 } },
    Movtab { as: AMOVL, ft: YIDTR, f3t: YNONE, tt: YM, code: MOV_REG_MEM2OP, op: ([uint8; 4]) { 0x0f, 0x01, 1, 0 } },
    Movtab { as: AMOVQ, ft: YM, f3t: YNONE, tt: YGDTR, code: MOV_MEM_REG2OP, op: ([uint8; 4]) { 0x0f, 0x01, 2, 0 } },
    Movtab { as: AMOVQ, ft: YGDTR, f3t: YNONE, tt: YM, code: MOV_REG_MEM2OP, op: ([uint8; 4]) { 0x0f, 0x01, 0, 0 } },
    Movtab { as: AMOVQ, ft: YM, f3t: YNONE, tt: YIDTR, code: MOV_MEM_REG2OP, op: ([uint8; 4]) { 0x0f, 0x01, 3, 0 } },
    Movtab { as: AMOVQ, ft: YIDTR, f3t: YNONE, tt: YM, code: MOV_REG_MEM2OP, op: ([uint8; 4]) { 0x0f, 0x01, 1, 0 } },
    Movtab { as: AMOVW, ft: YML, f3t: YNONE, tt: YLDTR, code: MOV_MEM_REG2OP, op: ([uint8; 4]) { 0x0f, 0x00, 2, 0 } },
    Movtab { as: AMOVW, ft: YLDTR, f3t: YNONE, tt: YML, code: MOV_REG_MEM2OP, op: ([uint8; 4]) { 0x0f, 0x00, 0, 0 } },
    Movtab { as: AMOVW, ft: YML, f3t: YNONE, tt: YMSW, code: MOV_MEM_REG2OP, op: ([uint8; 4]) { 0x0f, 0x01, 6, 0 } },
    Movtab { as: AMOVW, ft: YMSW, f3t: YNONE, tt: YML, code: MOV_REG_MEM2OP, op: ([uint8; 4]) { 0x0f, 0x01, 4, 0 } },
    Movtab { as: AMOVW, ft: YML, f3t: YNONE, tt: YTASK, code: MOV_MEM_REG2OP, op: ([uint8; 4]) { 0x0f, 0x00, 3, 0 } },
    Movtab { as: AMOVW, ft: YTASK, f3t: YNONE, tt: YML, code: MOV_REG_MEM2OP, op: ([uint8; 4]) { 0x0f, 0x00, 1, 0 } },
    Movtab { as: ASHLL, ft: YI8, f3t: YRL, tt: YML, code: MOV_DOUBLE_SHIFT, op: ([uint8; 4]) { 0xa4, 0xa5, 0, 0 } },
    Movtab { as: ASHLL, ft: YCL, f3t: YRL, tt: YML, code: MOV_DOUBLE_SHIFT, op: ([uint8; 4]) { 0xa4, 0xa5, 0, 0 } },
    Movtab { as: ASHLL, ft: YCX, f3t: YRL, tt: YML, code: MOV_DOUBLE_SHIFT, op: ([uint8; 4]) { 0xa4, 0xa5, 0, 0 } },
    Movtab { as: ASHRL, ft: YI8, f3t: YRL, tt: YML, code: MOV_DOUBLE_SHIFT, op: ([uint8; 4]) { 0xac, 0xad, 0, 0 } },
    Movtab { as: ASHRL, ft: YCL, f3t: YRL, tt: YML, code: MOV_DOUBLE_SHIFT, op: ([uint8; 4]) { 0xac, 0xad, 0, 0 } },
    Movtab { as: ASHRL, ft: YCX, f3t: YRL, tt: YML, code: MOV_DOUBLE_SHIFT, op: ([uint8; 4]) { 0xac, 0xad, 0, 0 } },
    Movtab { as: ASHLQ, ft: YI8, f3t: YRL, tt: YML, code: MOV_DOUBLE_SHIFT, op: ([uint8; 4]) { PW, 0xa4, 0xa5, 0 } },
    Movtab { as: ASHLQ, ft: YCL, f3t: YRL, tt: YML, code: MOV_DOUBLE_SHIFT, op: ([uint8; 4]) { PW, 0xa4, 0xa5, 0 } },
    Movtab { as: ASHLQ, ft: YCX, f3t: YRL, tt: YML, code: MOV_DOUBLE_SHIFT, op: ([uint8; 4]) { PW, 0xa4, 0xa5, 0 } },
    Movtab { as: ASHRQ, ft: YI8, f3t: YRL, tt: YML, code: MOV_DOUBLE_SHIFT, op: ([uint8; 4]) { PW, 0xac, 0xad, 0 } },
    Movtab { as: ASHRQ, ft: YCL, f3t: YRL, tt: YML, code: MOV_DOUBLE_SHIFT, op: ([uint8; 4]) { PW, 0xac, 0xad, 0 } },
    Movtab { as: ASHRQ, ft: YCX, f3t: YRL, tt: YML, code: MOV_DOUBLE_SHIFT, op: ([uint8; 4]) { PW, 0xac, 0xad, 0 } },
    Movtab { as: ASHLW, ft: YI8, f3t: YRL, tt: YML, code: MOV_DOUBLE_SHIFT, op: ([uint8; 4]) { PE, 0xa4, 0xa5, 0 } },
    Movtab { as: ASHLW, ft: YCL, f3t: YRL, tt: YML, code: MOV_DOUBLE_SHIFT, op: ([uint8; 4]) { PE, 0xa4, 0xa5, 0 } },
    Movtab { as: ASHLW, ft: YCX, f3t: YRL, tt: YML, code: MOV_DOUBLE_SHIFT, op: ([uint8; 4]) { PE, 0xa4, 0xa5, 0 } },
    Movtab { as: ASHRW, ft: YI8, f3t: YRL, tt: YML, code: MOV_DOUBLE_SHIFT, op: ([uint8; 4]) { PE, 0xac, 0xad, 0 } },
    Movtab { as: ASHRW, ft: YCL, f3t: YRL, tt: YML, code: MOV_DOUBLE_SHIFT, op: ([uint8; 4]) { PE, 0xac, 0xad, 0 } },
    Movtab { as: ASHRW, ft: YCX, f3t: YRL, tt: YML, code: MOV_DOUBLE_SHIFT, op: ([uint8; 4]) { PE, 0xac, 0xad, 0 } },
    Movtab { as: AMOVL, ft: YTLS, f3t: YNONE, tt: YRL, code: MOV_TLS_REG, op: ([uint8; 4]) { 0, 0, 0, 0 } },
    Movtab { as: AMOVQ, ft: YTLS, f3t: YNONE, tt: YRL, code: MOV_TLS_REG, op: ([uint8; 4]) { 0, 0, 0, 0 } },
    Movtab { as: 0, ft: 0, f3t: 0, tt: 0, code: 0, op: ([uint8; 4])::zero() }
]

function isax(a: &obj::Addr) -> boolean {
    when a.reg is {
        REG_AX | REG_AL | REG_AH => {
            return true
        }
    }
    return a.index == REG_AX
}

function subreg(mutable p: &obj::Prog, from: integer, to: integer) {
    if false {
        fmt::printf("\n%v\ts/%v/%v/\n", p, rconv(from), rconv(to))
    }
    if p.from.reg as integer == from {
        p.from.reg = to as int16
        p.ft = 0
    }
    if p.to.reg as integer == from {
        p.to.reg = to as int16
        p.tt = 0
    }
    if p.from.index as integer == from {
        p.from.index = to as int16
        p.ft = 0
    }
    if p.to.index as integer == from {
        p.to.index = to as int16
        p.tt = 0
    }
    if false {
        fmt::printf("%v\n", p)
    }
}

function (mutable ab: &AsmBuf).mediaop(ctxt: &obj::Link, o: &Optab, mutable op: integer, osize: integer, mutable z: integer) -> integer {
    when op is {
        PM | PE | PF2 | PF3 => {
            if osize != 1 {
                if op != PM {
                    ab.put1(op as byte)
                }
                ab.put1(PM)
                z += 1
                op = o.op[z] as integer
                break
            }
            {
                if ab.len() == 0 or ab.last() != PM {
                    ab.put1(PM)
                }
            }
        }
        _ => {
            if ab.len() == 0 or ab.last() != PM {
                ab.put1(PM)
            }
        }
    }
    ab.put1(op as byte)
    return z
}

// AsmBuf.asmevex emits EVEX pregis and opcode byte.
// In addition to asmvex r/m, vvvv and reg fields also requires optional
// K-masking register.
// Expects asmbuf.evex to be properly initialized.
function (mutable ab: &AsmBuf).asmevex(mutable ctxt: &obj::Link, p: &obj::Prog, rm: &obj::Addr, v: &obj::Addr, r: &obj::Addr, k: &obj::Addr) {
    ab.evexflag = true
    let evex = ab.evex
    let mutable rex_r = 1 as byte
    let mutable evex_r = 1 as byte
    let mutable rex_x = 1 as byte
    let mutable rex_b = 1 as byte
    if r != nil {
        if regrex[r.reg] & RXR != 0 {
            rex_r = 0
        }
        if regrex[r.reg] & RXR_EVEX != 0 {
            evex_r = 0
        }
    }
    if rm != nil {
        if rm.index == REG_NONE and regrex[rm.reg] & RXR_EVEX != 0 {
            rex_x = 0
        } else if regrex[rm.index] & RXX != 0 {
            rex_x = 0
        }
        if regrex[rm.reg] & RXB != 0 {
            rex_b = 0
        }
    }
    let p0 = (rex_r << 7) | (rex_x << 6) | (rex_b << 5) | (evex_r << 4) | (0 << 2) | (evex.m() << 0)
    let mutable vex_v = 0 as byte
    if v != nil {
        vex_v = ((reg[v.reg] | ((regrex[v.reg] & RXR) << 1)) as byte) & 0xF
    }
    vex_v ^= 0x0F
    let p1 = (evex.w() << 7) | (vex_v << 3) | (1 << 2) | (evex.p() << 0)
    let suffix = evex_suffix_map[p.scond]
    let mutable evex_z = 0 as byte
    let mutable evex_ll = evex.l()
    let mutable evex_b = 0 as byte
    let mutable evex_v = 1 as byte
    let mutable evex_a = 0 as byte
    if suffix.zeroing {
        if not evex.zeroing_enabled() {
            ctxt.diag("unsupported zeroing: %v", p)
        }
        if k == nil {
            ctxt.diag("mask register must be specified for .Z instructions: %v", p)
        } else if k.reg == REG_K0 {
            ctxt.diag("mask register must not be K0 for .Z instructions: %v", p)
        }
        evex_z = 1
    }
    when {
        suffix.rounding != RC_UNSET => {
            if rm != nil and rm.type == obj::TYPE_MEM {
                ctxt.diag("illegal rounding with memory argument: %v", p)
            } else if not evex.rounding_enabled() {
                ctxt.diag("unsupported rounding: %v", p)
            }
            evex_b = 1
            evex_ll = suffix.rounding
        }
        suffix.broadcast => {
            if rm == nil or rm.type != obj::TYPE_MEM {
                ctxt.diag("illegal broadcast without memory argument: %v", p)
            } else if not evex.broadcast_enabled() {
                ctxt.diag("unsupported broadcast: %v", p)
            }
            evex_b = 1
        }
        suffix.sae => {
            if rm != nil and rm.type == obj::TYPE_MEM {
                ctxt.diag("illegal SAE with memory argument: %v", p)
            } else if not evex.sae_enabled() {
                ctxt.diag("unsupported SAE: %v", p)
            }
            evex_b = 1
        }
    }
    if rm != nil and regrex[rm.index] & RXR_EVEX != 0 {
        evex_v = 0
    } else if v != nil and regrex[v.reg] & RXR_EVEX != 0 {
        evex_v = 0
    }
    if k != nil {
        evex_a = reg[k.reg] as byte
    }
    let p2 = (evex_z << 7) | (evex_ll << 5) | (evex_b << 4) | (evex_v << 3) | (evex_a << 0)
    const EVEX_ESCAPE_BYTE = 0x62
    ab.put4(EVEX_ESCAPE_BYTE, p0, p1, p2)
    ab.put1(evex.opcode)
}

// Emit VEX prefix and opcode byte.
// The three addresses are the r/m, vvvv, and reg fields.
// The reg and rm arguments appear in the same order as the
// arguments to asmand, which typically follows the call to asmvex.
// The final two arguments are the VEX prefix (see encoding above)
// and the opcode byte.
// For details about vex prefix see:
// https://en.wikipedia.org/wiki/VEX_prefix#Technical_description
function (mutable ab: &AsmBuf).asmvex(ctxt: &obj::Link, rm: &obj::Addr, v: &obj::Addr, r: &obj::Addr, vex: uint8, opcode: uint8) {
    ab.vexflag = true
    let mutable rex_r = 0
    if r != nil {
        rex_r = regrex[r.reg] & RXR
    }
    let mutable rex_b = 0
    let mutable rex_x = 0
    if rm != nil {
        rex_b = regrex[rm.reg] & RXB
        rex_x = regrex[rm.index] & RXX
    }
    let vex_m = (vex >> 3) & 0x7
    let vex_wlp = vex & 0x87
    let mutable vex_v = 0 as byte
    if v != nil {
        vex_v = ((reg[v.reg] | ((regrex[v.reg] & RXR) << 1)) as byte) & 0xF
    }
    vex_v ^= 0xF
    if vex_m == 1 and rex_x | rex_b == 0 and vex & VEX_W1 == 0 {
        ab.put2(0xc5, (((rex_r << 5) as byte) ^ 0x80) | (vex_v << 3) | vex_wlp)
    } else {
        ab.put3(0xc4, ((((rex_r | rex_x | rex_b) as byte) << 5) ^ 0xE0) | vex_m, (vex_v << 3) | vex_wlp)
    }
    ab.put1(opcode)
}

// reg_index returns register index that fits in 5 bits.
// R         : 3 bit | legacy instructions     | N/A
// [R/V]EX.R : 1 bit | REX / VEX extension bit | Rxr
// EVEX.R    : 1 bit | EVEX extension bit      | RxrEvex
// Examples:
// REG_Z30 => 30
// REG_X15 => 15
// REG_R9  => 9
// REG_AX  => 0
function reg_index(r: int16) -> integer {
    let lower3bits = reg[r]
    let high4bit = (regrex[r] & RXR) << 1
    let high5bit = (regrex[r] & RXR_EVEX) << 0
    return lower3bits | high4bit | high5bit
}

// avx2gather_valid reports whether p satisfies AVX2 gather constraints.
// Reports errors via ctxt.
function avx2gather_valid(mutable ctxt: &obj::Link, mutable p: &obj::Prog) -> boolean {
    let index = reg_index(p.get_from3().index)
    let mask = reg_index(p.from.reg)
    let dest = reg_index(p.to.reg)
    if dest == mask or dest == index or mask == index {
        ctxt.diag("mask, index, and destination registers should be distinct: %v", p)
        return false
    }
    return true
}

// avx512gather_valid reports whether p satisfies AVX512 gather constraints.
// Reports errors via ctxt.
function avx512gather_valid(mutable ctxt: &obj::Link, p: &obj::Prog) -> boolean {
    let index = reg_index(p.from.index)
    let dest = reg_index(p.to.reg)
    if dest == index {
        ctxt.diag("index and destination registers should be distinct: %v", p)
        return false
    }
    return true
}

function (mutable ab: &AsmBuf).doasm(mutable ctxt: &obj::Link, mutable cursym: &obj::LSym, mutable p: &obj::Prog) {
    let mutable o = opindex[p.as & obj::A_MASK]
    if o == nil {
        ctxt.diag("asmins: missing op %v", p)
        return
    }
    {
        let pre = prefixof(ctxt, &p.from)
        if pre != 0 {
            ab.put1(pre as byte)
        }
    }
    {
        let pre = prefixof(ctxt, &p.to)
        if pre != 0 {
            ab.put1(pre as byte)
        }
    }
    when p.as is {
        AVGATHERDPD | AVGATHERQPD | AVGATHERDPS | AVGATHERQPS | AVPGATHERDD | AVPGATHERQD | AVPGATHERDQ | AVPGATHERQQ => {
            if p.get_from3() == nil {
                ctxt.diag("need a third arg for gather instruction: %v", p)
                return
            }
            if p.get_from3().reg >= REG_K0 and p.get_from3().reg <= REG_K7 {
                if not avx512gather_valid(ctxt, p) {
                    return
                }
            } else {
                if not avx2gather_valid(ctxt, p) {
                    return
                }
            }
        }
    }
    if p.ft == 0 {
        p.ft = oclass(ctxt, p, &p.from) as uint8
    }
    if p.tt == 0 {
        p.tt = oclass(ctxt, p, &p.to) as uint8
    }
    let ft = (p.ft as integer) * YMAX
    let tt = (p.tt as integer) * YMAX
    let xo = obj::bool2int(o.op[0] == 0x0f)
    let mutable z = 0
    let mutable args = ([integer])::with_capacity(ARG_LIST_MAX)
    if ft != YNONE * YMAX {
        args = args.appending(ft)
    }
    for i in 0..<p.rest_args.length() {
        args = args.appending(oclass(ctxt, p, &p.rest_args[i].addr) * YMAX)
    }
    if tt != YNONE * YMAX {
        args = args.appending(tt)
    }
    let mutable f3t: integer = 0
    for yt in o.ytab {
        if not yt.match(args) {
            z += (yt.zoffset as integer) + xo
        } else {
            if p.scond != 0 and not evex_zcase(yt.zcase) {
                z += yt.zoffset as integer
                continue
            }
            when o.prefix is {
                PX1 => {
                    if ctxt.arch.arch.family == sys::AMD64 and z == 0 {
                        z += (yt.zoffset as integer) + xo
                        continue
                    }
                }
                PQ => {
                    ab.put2(PE, PM)
                }
                PQ3 => {
                    ab.rexflag |= PW
                    ab.put2(PE, PM)
                }
                PQ4 => {
                    ab.put3(0x66, 0x0F, 0x38)
                }
                PQ4W => {
                    ab.rexflag |= PW
                    ab.put3(0x66, 0x0F, 0x38)
                }
                PQ5 => {
                    ab.put3(0xF3, 0x0F, 0x38)
                }
                PQ5W => {
                    ab.rexflag |= PW
                    ab.put3(0xF3, 0x0F, 0x38)
                }
                PF2 | PF3 => {
                    ab.put2(o.prefix, PM)
                }
                PEF3 => {
                    ab.put3(PE, PF3, PM)
                }
                PFW => {
                    ab.rexflag |= PW
                    ab.put2(PF3, PM)
                }
                PM => {
                    ab.put1(PM)
                }
                PE => {
                    ab.put1(PE)
                }
                PW => {
                    if ctxt.arch.arch.family != sys::AMD64 {
                        ctxt.diag("asmins: illegal 64: %v", p)
                    }
                    ab.rexflag |= PW
                }
                PW8 => {
                    if z >= 8 {
                        if ctxt.arch.arch.family != sys::AMD64 {
                            ctxt.diag("asmins: illegal 64: %v", p)
                        }
                        ab.rexflag |= PW
                    }
                }
                PB => {
                    if ctxt.arch.arch.family != sys::AMD64 and (isbadbyte(&p.from) or isbadbyte(&p.to)) {
                        jump 'bad
                    }
                    if ctxt.arch.arch.family == sys::AMD64 {
                        bytereg(&p.from, &p.ft)
                        bytereg(&p.to, &p.tt)
                    }
                }
                P32 => {
                    if ctxt.arch.arch.family == sys::AMD64 {
                        ctxt.diag("asmins: illegal in 64-bit mode: %v", p)
                    }
                }
                PY => {
                    if ctxt.arch.arch.family != sys::AMD64 {
                        ctxt.diag("asmins: illegal in %d-bit mode: %v", ctxt.arch.arch.reg_size * 8, p)
                    }
                }
                PY1 => {
                    if z < 1 and ctxt.arch.arch.family != sys::AMD64 {
                        ctxt.diag("asmins: illegal in %d-bit mode: %v", ctxt.arch.arch.reg_size * 8, p)
                    }
                }
                PY3 => {
                    if z < 3 and ctxt.arch.arch.family != sys::AMD64 {
                        ctxt.diag("asmins: illegal in %d-bit mode: %v", ctxt.arch.arch.reg_size * 8, p)
                    }
                }
            }
            if z >= o.op.length() {
                log::fatalf("asmins bad table %v", p)
            }
            let mutable op = o.op[z] as integer
            if op == 0x0f {
                ab.put1(op as byte)
                z += 1
                op = o.op[z] as integer
            }
            when yt.zcase is {
                ZPSEUDO => {
                    break
                }
                ZLIT => {
                    ab.put_op_bytes_lit(z, &o.op)
                }
                ZLITR_M => {
                    ab.put_op_bytes_lit(z, &o.op)
                    ab.asmand(ctxt, cursym, p, &p.to, &p.from)
                }
                ZLITM_R => {
                    ab.put_op_bytes_lit(z, &o.op)
                    ab.asmand(ctxt, cursym, p, &p.from, &p.to)
                }
                ZLIT_M_R => {
                    ab.put_op_bytes_lit(z, &o.op)
                    ab.asmand(ctxt, cursym, p, p.get_from3(), &p.to)
                }
                ZMB_R => {
                    bytereg(&p.from, &p.ft)
                    {
                        ab.put1(op as byte)
                        ab.asmand(ctxt, cursym, p, &p.from, &p.to)
                    }
                }
                ZM_R => {
                    ab.put1(op as byte)
                    ab.asmand(ctxt, cursym, p, &p.from, &p.to)
                }
                Z_M_R => {
                    ab.put1(op as byte)
                    ab.asmand(ctxt, cursym, p, p.get_from3(), &p.to)
                }
                ZM2_R => {
                    ab.put2(op as byte, o.op[z + 1])
                    ab.asmand(ctxt, cursym, p, &p.from, &p.to)
                }
                ZM_R_XM => {
                    ab.mediaop(ctxt, o, op, yt.zoffset as integer, z)
                    ab.asmand(ctxt, cursym, p, &p.from, &p.to)
                }
                ZM_R_XM_NR => {
                    ab.rexflag = 0
                    ab.mediaop(ctxt, o, op, yt.zoffset as integer, z)
                    ab.asmand(ctxt, cursym, p, &p.from, &p.to)
                }
                ZM_R_I_XM => {
                    ab.mediaop(ctxt, o, op, yt.zoffset as integer, z)
                    ab.asmand(ctxt, cursym, p, &p.from, p.get_from3())
                    ab.put1(p.to.offset as byte)
                }
                ZIBM_R | ZIBR_M => {
                    ab.put_op_bytes_lit(z, &o.op)
                    if yt.zcase == ZIBR_M {
                        ab.asmand(ctxt, cursym, p, &p.to, p.get_from3())
                    } else {
                        ab.asmand(ctxt, cursym, p, p.get_from3(), &p.to)
                    }
                    when {
                        yt.args[0] == YI32 and o.prefix == PE => {
                            ab.put_int16(p.from.offset as int16)
                        }
                        yt.args[0] == YI32 => {
                            ab.put_int32(p.from.offset as int32)
                        }
                        _ => {
                            ab.put1(p.from.offset as byte)
                        }
                    }
                }
                ZAUT_R => {
                    ab.put1(0x8d)
                    if p.from.type != obj::TYPE_ADDR {
                        ctxt.diag("asmins: Zaut sb type ADDR")
                    }
                    p.from.type = obj::TYPE_MEM
                    ab.asmand(ctxt, cursym, p, &p.from, &p.to)
                    p.from.type = obj::TYPE_ADDR
                }
                ZM_O => {
                    ab.put1(op as byte)
                    ab.asmando(ctxt, cursym, p, &p.from, o.op[z + 1] as integer)
                }
                ZR_M => {
                    ab.put1(op as byte)
                    ab.asmand(ctxt, cursym, p, &p.to, &p.from)
                }
                ZVEX => {
                    ab.asmvex(ctxt, &p.from, p.get_from3(), &p.to, o.op[z], o.op[z + 1])
                }
                ZVEX_RM_V_R => {
                    ab.asmvex(ctxt, &p.from, p.get_from3(), &p.to, o.op[z], o.op[z + 1])
                    ab.asmand(ctxt, cursym, p, &p.from, &p.to)
                }
                ZVEX_RM_V_RO => {
                    ab.asmvex(ctxt, &p.from, p.get_from3(), &p.to, o.op[z], o.op[z + 1])
                    ab.asmando(ctxt, cursym, p, &p.from, o.op[z + 2] as integer)
                }
                ZVEX_I_RM_VO => {
                    ab.asmvex(ctxt, p.get_from3(), &p.to, nil, o.op[z], o.op[z + 1])
                    ab.asmando(ctxt, cursym, p, p.get_from3(), o.op[z + 2] as integer)
                    ab.put1(p.from.offset as byte)
                }
                ZVEX_I_R_V => {
                    ab.asmvex(ctxt, p.get_from3(), &p.to, nil, o.op[z], o.op[z + 1])
                    let mutable regnum = 0x7 as byte
                    if p.get_from3().reg >= REG_X0 and p.get_from3().reg <= REG_X15 {
                        regnum &= (p.get_from3().reg - REG_X0) as byte
                    } else {
                        regnum &= (p.get_from3().reg - REG_Y0) as byte
                    }
                    ab.put1(o.op[z + 2] | regnum)
                    ab.put1(p.from.offset as byte)
                }
                ZVEX_I_RM_V_R => {
                    let (imm, from, from3, to) = unpack_ops4(p)
                    ab.asmvex(ctxt, from, from3, to, o.op[z], o.op[z + 1])
                    ab.asmand(ctxt, cursym, p, from, to)
                    ab.put1(imm.offset as byte)
                }
                ZVEX_I_RM_R => {
                    ab.asmvex(ctxt, p.get_from3(), nil, &p.to, o.op[z], o.op[z + 1])
                    ab.asmand(ctxt, cursym, p, p.get_from3(), &p.to)
                    ab.put1(p.from.offset as byte)
                }
                ZVEX_V_RM_R => {
                    ab.asmvex(ctxt, p.get_from3(), &p.from, &p.to, o.op[z], o.op[z + 1])
                    ab.asmand(ctxt, cursym, p, p.get_from3(), &p.to)
                }
                ZVEX_R_V_RM => {
                    ab.asmvex(ctxt, &p.to, p.get_from3(), &p.from, o.op[z], o.op[z + 1])
                    ab.asmand(ctxt, cursym, p, &p.to, &p.from)
                }
                ZVEX_RM_R_VO => {
                    ab.asmvex(ctxt, &p.from, &p.to, p.get_from3(), o.op[z], o.op[z + 1])
                    ab.asmando(ctxt, cursym, p, &p.from, o.op[z + 2] as integer)
                }
                ZVEX_I_R_RM => {
                    ab.asmvex(ctxt, &p.to, nil, p.get_from3(), o.op[z], o.op[z + 1])
                    ab.asmand(ctxt, cursym, p, &p.to, p.get_from3())
                    ab.put1(p.from.offset as byte)
                }
                ZVEX_HR_RM_V_R => {
                    let (hr, from, from3, to) = unpack_ops4(p)
                    ab.asmvex(ctxt, from, from3, to, o.op[z], o.op[z + 1])
                    ab.asmand(ctxt, cursym, p, from, to)
                    ab.put1((reg_index(hr.reg) << 4) as byte)
                }
                ZEVEX_K_RMO => {
                    ab.evex = new_evex_bits(z, &o.op)
                    ab.asmevex(ctxt, p, &p.to, nil, nil, &p.from)
                    ab.asmando(ctxt, cursym, p, &p.to, o.op[z + 3] as integer)
                }
                ZEVEX_I_RM_VO => {
                    ab.evex = new_evex_bits(z, &o.op)
                    ab.asmevex(ctxt, p, p.get_from3(), &p.to, nil, nil)
                    ab.asmando(ctxt, cursym, p, p.get_from3(), o.op[z + 3] as integer)
                    ab.put1(p.from.offset as byte)
                }
                ZEVEX_I_RM_K_VO => {
                    let (imm, from, kmask, to) = unpack_ops4(p)
                    ab.evex = new_evex_bits(z, &o.op)
                    ab.asmevex(ctxt, p, from, to, nil, kmask)
                    ab.asmando(ctxt, cursym, p, from, o.op[z + 3] as integer)
                    ab.put1(imm.offset as byte)
                }
                ZEVEX_I_R_RM => {
                    ab.evex = new_evex_bits(z, &o.op)
                    ab.asmevex(ctxt, p, &p.to, nil, p.get_from3(), nil)
                    ab.asmand(ctxt, cursym, p, &p.to, p.get_from3())
                    ab.put1(p.from.offset as byte)
                }
                ZEVEX_I_R_K_RM => {
                    let (imm, from, kmask, to) = unpack_ops4(p)
                    ab.evex = new_evex_bits(z, &o.op)
                    ab.asmevex(ctxt, p, to, nil, from, kmask)
                    ab.asmand(ctxt, cursym, p, to, from)
                    ab.put1(imm.offset as byte)
                }
                ZEVEX_I_RM_R => {
                    ab.evex = new_evex_bits(z, &o.op)
                    ab.asmevex(ctxt, p, p.get_from3(), nil, &p.to, nil)
                    ab.asmand(ctxt, cursym, p, p.get_from3(), &p.to)
                    ab.put1(p.from.offset as byte)
                }
                ZEVEX_I_RM_K_R => {
                    let (imm, from, kmask, to) = unpack_ops4(p)
                    ab.evex = new_evex_bits(z, &o.op)
                    ab.asmevex(ctxt, p, from, nil, to, kmask)
                    ab.asmand(ctxt, cursym, p, from, to)
                    ab.put1(imm.offset as byte)
                }
                ZEVEX_I_RM_V_R => {
                    let (imm, from, from3, to) = unpack_ops4(p)
                    ab.evex = new_evex_bits(z, &o.op)
                    ab.asmevex(ctxt, p, from, from3, to, nil)
                    ab.asmand(ctxt, cursym, p, from, to)
                    ab.put1(imm.offset as byte)
                }
                ZEVEX_I_RM_V_K_R => {
                    let (imm, from, from3, kmask, to) = unpack_ops5(p)
                    ab.evex = new_evex_bits(z, &o.op)
                    ab.asmevex(ctxt, p, from, from3, to, kmask)
                    ab.asmand(ctxt, cursym, p, from, to)
                    ab.put1(imm.offset as byte)
                }
                ZEVEX_R_V_RM => {
                    ab.evex = new_evex_bits(z, &o.op)
                    ab.asmevex(ctxt, p, &p.to, p.get_from3(), &p.from, nil)
                    ab.asmand(ctxt, cursym, p, &p.to, &p.from)
                }
                ZEVEX_RM_V_R => {
                    ab.evex = new_evex_bits(z, &o.op)
                    ab.asmevex(ctxt, p, &p.from, p.get_from3(), &p.to, nil)
                    ab.asmand(ctxt, cursym, p, &p.from, &p.to)
                }
                ZEVEX_RM_K_R => {
                    ab.evex = new_evex_bits(z, &o.op)
                    ab.asmevex(ctxt, p, &p.from, nil, &p.to, p.get_from3())
                    ab.asmand(ctxt, cursym, p, &p.from, &p.to)
                }
                ZEVEX_R_K_RM => {
                    ab.evex = new_evex_bits(z, &o.op)
                    ab.asmevex(ctxt, p, &p.to, nil, &p.from, p.get_from3())
                    ab.asmand(ctxt, cursym, p, &p.to, &p.from)
                }
                ZEVEX_RM_V_K_R => {
                    let (from, from3, kmask, to) = unpack_ops4(p)
                    ab.evex = new_evex_bits(z, &o.op)
                    ab.asmevex(ctxt, p, from, from3, to, kmask)
                    ab.asmand(ctxt, cursym, p, from, to)
                }
                ZEVEX_R_V_K_RM => {
                    let (from, from3, kmask, to) = unpack_ops4(p)
                    ab.evex = new_evex_bits(z, &o.op)
                    ab.asmevex(ctxt, p, to, from3, from, kmask)
                    ab.asmand(ctxt, cursym, p, to, from)
                }
                ZR_M_XM => {
                    ab.mediaop(ctxt, o, op, yt.zoffset as integer, z)
                    ab.asmand(ctxt, cursym, p, &p.to, &p.from)
                }
                ZR_M_XM_NR => {
                    ab.rexflag = 0
                    ab.mediaop(ctxt, o, op, yt.zoffset as integer, z)
                    ab.asmand(ctxt, cursym, p, &p.to, &p.from)
                }
                ZO_M => {
                    ab.put1(op as byte)
                    ab.asmando(ctxt, cursym, p, &p.to, o.op[z + 1] as integer)
                }
                ZCALLINDREG => {
                    cursym.add_rel(ctxt, obj::Reloc { type: objabi::R_CALLIND, off: p.pc as int32 })
                    {
                        ab.put1(op as byte)
                        ab.asmandsz(ctxt, cursym, p, &p.to, o.op[z + 1] as integer, 0, 1)
                    }
                }
                ZO_M64 => {
                    ab.put1(op as byte)
                    ab.asmandsz(ctxt, cursym, p, &p.to, o.op[z + 1] as integer, 0, 1)
                }
                ZM_IBO => {
                    ab.put1(op as byte)
                    ab.asmando(ctxt, cursym, p, &p.from, o.op[z + 1] as integer)
                    ab.put1(vaddr(ctxt, p, &p.to, nil) as byte)
                }
                ZIBO_M => {
                    ab.put1(op as byte)
                    ab.asmando(ctxt, cursym, p, &p.to, o.op[z + 1] as integer)
                    ab.put1(vaddr(ctxt, p, &p.from, nil) as byte)
                }
                ZIBO_M_XM => {
                    z = ab.mediaop(ctxt, o, op, yt.zoffset as integer, z)
                    ab.asmando(ctxt, cursym, p, &p.to, o.op[z + 1] as integer)
                    ab.put1(vaddr(ctxt, p, &p.from, nil) as byte)
                }
                Z_IB | ZIB_ => {
                    let mutable a: &obj::Addr = nil
                    if yt.zcase == ZIB_ {
                        a = &p.from
                    } else {
                        a = &p.to
                    }
                    ab.put1(op as byte)
                    if p.as == AXABORT {
                        ab.put1(o.op[z + 1])
                    }
                    ab.put1(vaddr(ctxt, p, a, nil) as byte)
                }
                ZIB_RP => {
                    ab.rexflag |= regrex[p.to.reg] & (RXB | 0x40)
                    ab.put2((op + reg[p.to.reg]) as byte, vaddr(ctxt, p, &p.from, nil) as byte)
                }
                ZIL_RP => {
                    ab.rexflag |= regrex[p.to.reg] & RXB
                    ab.put1((op + reg[p.to.reg]) as byte)
                    if o.prefix == PE {
                        let v = vaddr(ctxt, p, &p.from, nil)
                        ab.put_int16(v as int16)
                    } else {
                        ab.relput4(ctxt, cursym, p, &p.from)
                    }
                }
                ZO_IW => {
                    ab.put1(op as byte)
                    if p.from.type != obj::TYPE_NONE {
                        let v = vaddr(ctxt, p, &p.from, nil)
                        ab.put_int16(v as int16)
                    }
                }
                ZIQ_RP => {
                    let mutable rel = obj::Reloc {}
                    let v = vaddr(ctxt, p, &p.from, &rel)
                    let l = (v >> 32) as integer
                    if l == 0 and rel.siz != 8 {
                        ab.rexflag &= ~(0x40 | RXW)
                        ab.rexflag |= regrex[p.to.reg] & RXB
                        ab.put1((0xb8 + reg[p.to.reg]) as byte)
                        if rel.type != 0 {
                            rel.off = (p.pc + (ab.len() as int64)) as int32
                            cursym.add_rel(ctxt, rel)
                        }
                        ab.put_int32(v as int32)
                    } else if l == -1 and (v as uint64) & ((1 as uint64) << 31) != 0 {
                        ab.put1(0xc7)
                        ab.asmando(ctxt, cursym, p, &p.to, 0)
                        ab.put_int32(v as int32)
                    } else {
                        ab.rexflag |= regrex[p.to.reg] & RXB
                        ab.put1((op + reg[p.to.reg]) as byte)
                        if rel.type != 0 {
                            rel.off = (p.pc + (ab.len() as int64)) as int32
                            cursym.add_rel(ctxt, rel)
                        }
                        ab.put_int64(v)
                    }
                }
                ZIB_RR => {
                    ab.put1(op as byte)
                    ab.asmand(ctxt, cursym, p, &p.to, &p.to)
                    ab.put1(vaddr(ctxt, p, &p.from, nil) as byte)
                }
                Z_IL | ZIL_ => {
                    let mutable a: &obj::Addr = nil
                    if yt.zcase == ZIL_ {
                        a = &p.from
                    } else {
                        a = &p.to
                    }
                    ab.put1(op as byte)
                    if o.prefix == PE {
                        let v = vaddr(ctxt, p, a, nil)
                        ab.put_int16(v as int16)
                    } else {
                        ab.relput4(ctxt, cursym, p, a)
                    }
                }
                ZM_ILO | ZILO_M => {
                    let mutable a: &obj::Addr = nil
                    ab.put1(op as byte)
                    if yt.zcase == ZILO_M {
                        a = &p.from
                        ab.asmando(ctxt, cursym, p, &p.to, o.op[z + 1] as integer)
                    } else {
                        a = &p.to
                        ab.asmando(ctxt, cursym, p, &p.from, o.op[z + 1] as integer)
                    }
                    if o.prefix == PE {
                        let v = vaddr(ctxt, p, a, nil)
                        ab.put_int16(v as int16)
                    } else {
                        ab.relput4(ctxt, cursym, p, a)
                    }
                }
                ZIL_RR => {
                    ab.put1(op as byte)
                    ab.asmand(ctxt, cursym, p, &p.to, &p.to)
                    if o.prefix == PE {
                        let v = vaddr(ctxt, p, &p.from, nil)
                        ab.put_int16(v as int16)
                    } else {
                        ab.relput4(ctxt, cursym, p, &p.from)
                    }
                }
                Z_RP => {
                    ab.rexflag |= regrex[p.to.reg] & (RXB | 0x40)
                    ab.put1((op + reg[p.to.reg]) as byte)
                }
                ZRP_ => {
                    ab.rexflag |= regrex[p.from.reg] & (RXB | 0x40)
                    ab.put1((op + reg[p.from.reg]) as byte)
                }
                ZCALLCON | ZJMPCON => {
                    if yt.zcase == ZCALLCON {
                        ab.put1(op as byte)
                    } else {
                        ab.put1(o.op[z + 1])
                    }
                    cursym.add_rel(ctxt, obj::Reloc { type: objabi::R_PCREL, off: (p.pc + (ab.len() as int64)) as int32, siz: 4, add: p.to.offset })
                    ab.put_int32(0)
                }
                ZCALLIND => {
                    ab.put2(op as byte, o.op[z + 1])
                    let mutable typ = objabi::R_ADDR
                    if ctxt.arch.arch.family == sys::AMD64 {
                        typ = objabi::R_PCREL
                    }
                    cursym.add_rel(ctxt, obj::Reloc { type: typ, off: (p.pc + (ab.len() as int64)) as int32, siz: 4, sym: p.to.sym, add: p.to.offset })
                    ab.put_int32(0)
                }
                ZCALL | ZCALLDUFF => {
                    if p.to.sym == nil {
                        ctxt.diag("call without target")
                        ctxt.diag_flush()
                        log::fatalf("bad code")
                    }
                    if yt.zcase == ZCALLDUFF and ctxt.flag_dynlink {
                        ctxt.diag("directly calling duff when dynamically linking Go")
                    }
                    ab.put1(op as byte)
                    cursym.add_rel(ctxt, obj::Reloc { type: objabi::R_CALL, off: (p.pc + (ab.len() as int64)) as int32, siz: 4, sym: p.to.sym, add: p.to.offset })
                    ab.put_int32(0)
                }
                ZBR | ZJMP | ZLOOP => {
                    if p.as == AXBEGIN {
                        ab.put1(op as byte)
                    }
                    if p.to.sym != nil {
                        if yt.zcase != ZJMP {
                            ctxt.diag("branch to ATEXT")
                            ctxt.diag_flush()
                            log::fatalf("bad code")
                        }
                        ab.put1(o.op[z + 1])
                        cursym.add_rel(ctxt, obj::Reloc { type: objabi::R_CALL, off: (p.pc + (ab.len() as int64)) as int32, siz: 4, sym: p.to.sym })
                        ab.put_int32(0)
                        break
                    }
                    let mutable q = p.to.target()
                    if q == nil {
                        ctxt.diag("jmp/branch/loop without target")
                        ctxt.diag_flush()
                        log::fatalf("bad code")
                    }
                    if p.back & BRANCH_BACKWARDS != 0 {
                        let mutable v = q.pc - (p.pc + 2)
                        if v >= -128 and p.as != AXBEGIN {
                            if p.as == AJCXZL {
                                ab.put1(0x67)
                            }
                            ab.put2(op as byte, v as byte)
                        } else if yt.zcase == ZLOOP {
                            ctxt.diag("loop too far: %v", p)
                        } else {
                            v -= 5 - 2
                            if p.as == AXBEGIN {
                                v -= 1
                            }
                            if yt.zcase == ZBR {
                                ab.put1(0x0f)
                                v -= 1
                            }
                            ab.put1(o.op[z + 1])
                            ab.put_int32(v as int32)
                        }
                        break
                    }
                    p.forwd = q.rel
                    q.rel = p
                    if p.back & BRANCH_SHORT != 0 and p.as != AXBEGIN {
                        if p.as == AJCXZL {
                            ab.put1(0x67)
                        }
                        ab.put2(op as byte, 0)
                    } else if yt.zcase == ZLOOP {
                        ctxt.diag("loop too far: %v", p)
                    } else {
                        if yt.zcase == ZBR {
                            ab.put1(0x0f)
                        }
                        ab.put1(o.op[z + 1])
                        ab.put_int32(0)
                    }
                }
                ZBYTE => {
                    let mutable rel = obj::Reloc {}
                    let v = vaddr(ctxt, p, &p.from, &rel)
                    if rel.siz != 0 {
                        rel.siz = op as uint8
                        rel.off = (p.pc + (ab.len() as int64)) as int32
                        cursym.add_rel(ctxt, rel)
                    }
                    ab.put1(v as byte)
                    if op > 1 {
                        ab.put1((v >> 8) as byte)
                        if op > 2 {
                            ab.put_int16((v >> 16) as int16)
                            if op > 4 {
                                ab.put_int32((v >> 32) as int32)
                            }
                        }
                    }
                }
                _ => {
                    ctxt.diag("asmins: unknown z %d %v", yt.zcase, p)
                    return
                }
            }
            return
        }
    }
    f3t = YNONE * YMAX
    if p.get_from3() != nil {
        f3t = oclass(ctxt, p, p.get_from3()) * YMAX
    }
    {
        let mutable mo = ymovtab
        while mo[0].as != 0 {
            let mutable pp = obj::Prog {}
            let mutable t: [byte] = nil
            if p.as == mo[0].as {
                if ycover[ft + (mo[0].ft as integer)] != 0 and ycover[f3t + (mo[0].f3t as integer)] != 0 and ycover[tt + (mo[0].tt as integer)] != 0 {
                    t = mo[0].op[..]
                    when mo[0].code is {
                        MOV_LIT => {
                            {
                                z = 0
                                while t[z] != 0 {
                                    ab.put1(t[z])
                                    z += 1
                                }
                            }
                        }
                        MOV_REG_MEM => {
                            ab.put1(t[0])
                            ab.asmando(ctxt, cursym, p, &p.to, t[1] as integer)
                        }
                        MOV_MEM_REG => {
                            ab.put1(t[0])
                            ab.asmando(ctxt, cursym, p, &p.from, t[1] as integer)
                        }
                        MOV_REG_MEM2OP => {
                            ab.put2(t[0], t[1])
                            ab.asmando(ctxt, cursym, p, &p.to, t[2] as integer)
                            ab.rexflag |= regrex[p.from.reg] & (RXR | 0x40)
                        }
                        MOV_MEM_REG2OP => {
                            ab.put2(t[0], t[1])
                            ab.asmando(ctxt, cursym, p, &p.from, t[2] as integer)
                            ab.rexflag |= regrex[p.to.reg] & (RXR | 0x40)
                        }
                        MOV_FULL_PTR => {
                            if t[0] != 0 {
                                ab.put1(t[0])
                            }
                            when p.to.index is {
                                REG_DS => {
                                    ab.put1(0xc5)
                                }
                                REG_SS => {
                                    ab.put2(0x0f, 0xb2)
                                }
                                REG_ES => {
                                    ab.put1(0xc4)
                                }
                                REG_FS => {
                                    ab.put2(0x0f, 0xb4)
                                }
                                REG_GS => {
                                    ab.put2(0x0f, 0xb5)
                                }
                                _ => {
                                    jump 'bad
                                }
                            }
                            ab.asmand(ctxt, cursym, p, &p.from, &p.to)
                        }
                        MOV_DOUBLE_SHIFT => {
                            if t[0] == PW {
                                if ctxt.arch.arch.family != sys::AMD64 {
                                    ctxt.diag("asmins: illegal 64: %v", p)
                                }
                                ab.rexflag |= PW
                                t = t[1..]
                            } else if t[0] == PE {
                                ab.put1(PE)
                                t = t[1..]
                            }
                            when p.from.type is {
                                obj::TYPE_CONST => {
                                    ab.put2(0x0f, t[0])
                                    ab.asmandsz(ctxt, cursym, p, &p.to, reg[p.get_from3().reg], regrex[p.get_from3().reg], 0)
                                    ab.put1(p.from.offset as byte)
                                }
                                obj::TYPE_REG => {
                                    when p.from.reg is {
                                        REG_CL | REG_CX => {
                                            ab.put2(0x0f, t[1])
                                            ab.asmandsz(ctxt, cursym, p, &p.to, reg[p.get_from3().reg], regrex[p.get_from3().reg], 0)
                                        }
                                        _ => {
                                            jump 'bad
                                        }
                                    }
                                }
                                _ => {
                                    jump 'bad
                                }
                            }
                        }
                        MOV_TLS_REG => {
                            if (ctxt.arch.arch.family == sys::AMD64 and p.as != AMOVQ) or (ctxt.arch.arch.family == sys::I386 and p.as != AMOVL) {
                                ctxt.diag("invalid load of TLS: %v", p)
                            }
                            if ctxt.arch.arch.family == sys::I386 {
                                when ctxt.headtype is {
                                    objabi::HLINUX | objabi::HFREEBSD => {
                                        if ctxt.flag_shared {
                                            let dst = p.to.reg
                                            ab.put1(0xe8)
                                            cursym.add_rel(ctxt, obj::Reloc {
                                                type: objabi::R_CALL,
                                                off: (p.pc + (ab.len() as int64)) as int32,
                                                siz: 4,
                                                sym: ctxt.lookup("__x86.get_pc_thunk." + strings::to_lower(rconv(dst as integer))),
                                            })
                                            ab.put_int32(0)
                                            ab.put2(0x8B, ((2 << 6) | reg[dst] | (reg[dst] << 3)) as byte)
                                            cursym.add_rel(ctxt, obj::Reloc { type: objabi::R_TLS_IE, off: (p.pc + (ab.len() as int64)) as int32, siz: 4, add: 2 })
                                            ab.put_int32(0)
                                        } else {
                                            pp.from = p.from
                                            pp.from.type = obj::TYPE_MEM
                                            pp.from.reg = REG_GS
                                            pp.from.offset = 0
                                            pp.from.index = REG_NONE
                                            pp.from.scale = 0
                                            ab.put2(0x65, 0x8B)
                                            ab.asmand(ctxt, cursym, p, &pp.from, &p.to)
                                        }
                                    }
                                    objabi::HPLAN9 => {
                                        pp.from = obj::Addr {}
                                        pp.from.type = obj::TYPE_MEM
                                        pp.from.name = obj::NAME_EXTERN
                                        pp.from.sym = plan9privates
                                        pp.from.offset = 0
                                        pp.from.index = REG_NONE
                                        ab.put1(0x8B)
                                        ab.asmand(ctxt, cursym, p, &pp.from, &p.to)
                                    }
                                    _ => {
                                        log::fatalf("unknown TLS base location for %v", ctxt.headtype)
                                    }
                                }
                                break
                            }
                            when ctxt.headtype is {
                                objabi::HLINUX | objabi::HFREEBSD => {
                                    if not ctxt.flag_shared {
                                        log::fatalf("unknown TLS base location for linux/freebsd without -shared")
                                    }
                                    ab.rexflag = PW | (regrex[p.to.reg] & RXR)
                                    ab.put2(0x8B, (0x05 | (reg[p.to.reg] << 3)) as byte)
                                    cursym.add_rel(ctxt, obj::Reloc { type: objabi::R_TLS_IE, off: (p.pc + (ab.len() as int64)) as int32, siz: 4, add: -4 })
                                    ab.put_int32(0)
                                }
                                objabi::HPLAN9 => {
                                    pp.from = obj::Addr {}
                                    pp.from.type = obj::TYPE_MEM
                                    pp.from.name = obj::NAME_EXTERN
                                    pp.from.sym = plan9privates
                                    pp.from.offset = 0
                                    pp.from.index = REG_NONE
                                    ab.rexflag |= PW
                                    ab.put1(0x8B)
                                    ab.asmand(ctxt, cursym, p, &pp.from, &p.to)
                                }
                                objabi::HSOLARIS => {
                                    pp.from = p.from
                                    pp.from.type = obj::TYPE_MEM
                                    pp.from.name = obj::NAME_NONE
                                    pp.from.reg = REG_NONE
                                    pp.from.offset = 0
                                    pp.from.index = REG_NONE
                                    pp.from.scale = 0
                                    ab.rexflag |= PW
                                    ab.put2(0x64, 0x8B)
                                    ab.asmand(ctxt, cursym, p, &pp.from, &p.to)
                                }
                                _ => {
                                    log::fatalf("unknown TLS base location for %v", ctxt.headtype)
                                }
                            }
                        }
                        _ => {
                            ctxt.diag("asmins: unknown mov %d %v", mo[0].code, p)
                        }
                    }
                    return
                }
            }
            mo = mo[1..]
        }
    }
    jump 'bad
    label 'bad:
    if ctxt.arch.arch.family != sys::AMD64 {
        let mutable pp = *p
        unbytereg(&pp.from, &pp.ft)
        unbytereg(&pp.to, &pp.tt)
        let mutable z = p.from.reg as integer
        if p.from.type == obj::TYPE_REG and z >= REG_BP and z <= REG_DI {
            if ctxt.arch.arch.family == sys::I386 {
                let breg = byteswapreg(ctxt, &p.to)
                if breg != REG_AX {
                    ab.put1(0x87)
                    ab.asmando(ctxt, cursym, p, &p.from, reg[breg])
                    subreg(&pp, z, breg)
                    ab.doasm(ctxt, cursym, &pp)
                    ab.put1(0x87)
                    ab.asmando(ctxt, cursym, p, &p.from, reg[breg])
                } else {
                    ab.put1((0x90 + reg[z]) as byte)
                    subreg(&pp, z, REG_AX)
                    ab.doasm(ctxt, cursym, &pp)
                    ab.put1((0x90 + reg[z]) as byte)
                }
                return
            }
            if isax(&p.to) or p.to.type == obj::TYPE_NONE {
                ab.put1(0x87)
                ab.asmando(ctxt, cursym, p, &p.from, reg[REG_BX])
                subreg(&pp, z, REG_BX)
                ab.doasm(ctxt, cursym, &pp)
                ab.put1(0x87)
                ab.asmando(ctxt, cursym, p, &p.from, reg[REG_BX])
            } else {
                ab.put1((0x90 + reg[z]) as byte)
                subreg(&pp, z, REG_AX)
                ab.doasm(ctxt, cursym, &pp)
                ab.put1((0x90 + reg[z]) as byte)
            }
            return
        }
        z = p.to.reg as integer
        if p.to.type == obj::TYPE_REG and z >= REG_BP and z <= REG_DI {
            if ctxt.arch.arch.family == sys::I386 {
                let breg = byteswapreg(ctxt, &p.from)
                if breg != REG_AX {
                    ab.put1(0x87)
                    ab.asmando(ctxt, cursym, p, &p.to, reg[breg])
                    subreg(&pp, z, breg)
                    ab.doasm(ctxt, cursym, &pp)
                    ab.put1(0x87)
                    ab.asmando(ctxt, cursym, p, &p.to, reg[breg])
                } else {
                    ab.put1((0x90 + reg[z]) as byte)
                    subreg(&pp, z, REG_AX)
                    ab.doasm(ctxt, cursym, &pp)
                    ab.put1((0x90 + reg[z]) as byte)
                }
                return
            }
            if isax(&p.from) {
                ab.put1(0x87)
                ab.asmando(ctxt, cursym, p, &p.to, reg[REG_BX])
                subreg(&pp, z, REG_BX)
                ab.doasm(ctxt, cursym, &pp)
                ab.put1(0x87)
                ab.asmando(ctxt, cursym, p, &p.to, reg[REG_BX])
            } else {
                ab.put1((0x90 + reg[z]) as byte)
                subreg(&pp, z, REG_AX)
                ab.doasm(ctxt, cursym, &pp)
                ab.put1((0x90 + reg[z]) as byte)
            }
            return
        }
    }
    ctxt.diag("%s: invalid instruction: %v", cursym.name, p)
}

// byteswapreg returns a byte-addressable register (AX, BX, CX, DX)
// which is not referenced in a.
// If a is empty, it returns BX to account for MULB-like instructions
// that might use DX and AX.
function byteswapreg(mutable ctxt: &obj::Link, a: &obj::Addr) -> integer {
    let mutable cana = true
    let mutable canb = true
    let mutable canc = true
    let mutable cand = true
    if a.type == obj::TYPE_NONE {
        (cana, cand) = (false, false)
    }
    if a.type == obj::TYPE_REG or ((a.type == obj::TYPE_MEM or a.type == obj::TYPE_ADDR) and a.name == obj::NAME_NONE) {
        when a.reg is {
            REG_NONE => {
                (cana, cand) = (false, false)
            }
            REG_AX | REG_AL | REG_AH => {
                cana = false
            }
            REG_BX | REG_BL | REG_BH => {
                canb = false
            }
            REG_CX | REG_CL | REG_CH => {
                canc = false
            }
            REG_DX | REG_DL | REG_DH => {
                cand = false
            }
        }
    }
    if a.type == obj::TYPE_MEM or a.type == obj::TYPE_ADDR {
        when a.index is {
            REG_AX => {
                cana = false
            }
            REG_BX => {
                canb = false
            }
            REG_CX => {
                canc = false
            }
            REG_DX => {
                cand = false
            }
        }
    }
    when {
        cana => {
            return REG_AX
        }
        canb => {
            return REG_BX
        }
        canc => {
            return REG_CX
        }
        cand => {
            return REG_DX
        }
        _ => {
            ctxt.diag("impossible byte register")
            ctxt.diag_flush()
            log::fatalf("bad code")
            return 0
        }
    }
}

function isbadbyte(a: &obj::Addr) -> boolean {
    return a.type == obj::TYPE_REG and ((REG_BP <= a.reg and a.reg <= REG_DI) or (REG_BPB <= a.reg and a.reg <= REG_DIB))
}

function (mutable ab: &AsmBuf).asmins(mutable ctxt: &obj::Link, mutable cursym: &obj::LSym, p: &obj::Prog) {
    ab.reset()
    ab.rexflag = 0
    ab.vexflag = false
    ab.evexflag = false
    let mark = ab.len()
    ab.doasm(ctxt, cursym, p)
    if ab.rexflag != 0 and not ab.vexflag and not ab.evexflag {
        if ctxt.arch.arch.family != sys::AMD64 {
            ctxt.diag("asmins: illegal in mode %d: %v (%d %d)", ctxt.arch.arch.reg_size * 8, p, p.ft, p.tt)
        }
        let n = ab.len()
        let mutable np: integer = 0
        {
            np = mark
            while np < n {
                let c = ab.at(np)
                if c != 0xf2 and c != 0xf3 and (c < 0x64 or c > 0x67) and c != 0x2e and c != 0x3e and c != 0x26 {
                    break
                }
                np += 1
            }
        }
        ab.insert(np, (0x40 | ab.rexflag) as byte)
    }
    let n = ab.len()
    {
        let mutable i = cursym.r.length() - 1
        while i >= 0 {
            let mutable r = &cursym.r[i]
            if r.off as int64 < p.pc {
                break
            }
            if ab.rexflag != 0 and not ab.vexflag and not ab.evexflag {
                r.off += 1
            }
            if r.type == objabi::R_PCREL {
                if ctxt.arch.arch.family == sys::AMD64 or p.as == obj::AJMP or p.as == obj::ACALL {
                    r.add -= p.pc + (n as int64) - ((r.off as int64) + (r.siz as int64))
                } else if ctxt.arch.arch.family == sys::I386 {
                    r.add += (r.off as int64) - p.pc + (r.siz as int64)
                }
            }
            if r.type == objabi::R_GOTPCREL and ctxt.arch.arch.family == sys::I386 {
                r.add += (r.off as int64) - p.pc + (r.siz as int64)
            }
            i -= 1
        }
    }
}

// unpack_ops4 extracts 4 operands from p.
function unpack_ops4(mutable p: &obj::Prog) -> (&obj::Addr, &obj::Addr, &obj::Addr, &obj::Addr) {
    return (&p.from, &p.rest_args[0].addr, &p.rest_args[1].addr, &p.to)
}

// unpack_ops5 extracts 5 operands from p.
function unpack_ops5(mutable p: &obj::Prog) -> (&obj::Addr, &obj::Addr, &obj::Addr, &obj::Addr, &obj::Addr) {
    return (&p.from, &p.rest_args[0].addr, &p.rest_args[1].addr, &p.rest_args[2].addr, &p.to)
}
