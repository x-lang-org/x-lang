// cmd/9l/list.c from Vita Nuova.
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

// Translated from go1.27.5 src/cmd/internal/obj/ppc64/list9.go
module ppc64

import cmd.internal.obj
import fmt

function init() {
    obj::register_register(obj::R_BASE_PPC64, REG_SPR0 + 1024, rconv)
    obj::register_opcode(obj::A_BASE_PPC64, anames[..<anames.length() - 1])
    obj::register_opcode(AFIRSTGEN, gen_anames)
}

function rconv(r: integer) -> string {
    if r == 0 {
        return "NONE"
    }
    if r == REGG {
        return "g"
    }
    if REG_R0 <= r and r <= REG_R31 {
        return fmt::sprintf("R%d", r - REG_R0)
    }
    if REG_F0 <= r and r <= REG_F31 {
        return fmt::sprintf("F%d", r - REG_F0)
    }
    if REG_V0 <= r and r <= REG_V31 {
        return fmt::sprintf("V%d", r - REG_V0)
    }
    if REG_VS0 <= r and r <= REG_VS63 {
        return fmt::sprintf("VS%d", r - REG_VS0)
    }
    if REG_CR0 <= r and r <= REG_CR7 {
        return fmt::sprintf("CR%d", r - REG_CR0)
    }
    if REG_CR0_LT <= r and r <= REG_CR7_SO {
        let bits = ([string; 4]) { "LT", "GT", "EQ", "SO" }
        let crf = (r - REG_CR0_LT) / 4
        return fmt::sprintf("CR%d%s", crf, bits[r % 4])
    }
    if REG_A0 <= r and r <= REG_A7 {
        return fmt::sprintf("A%d", r - REG_A0)
    }
    if r == REG_CR {
        return "CR"
    }
    if REG_SPR0 <= r and r <= REG_SPR0 + 1023 {
        when r is {
            REG_XER => {
                return "XER"
            }
            REG_LR => {
                return "LR"
            }
            REG_CTR => {
                return "CTR"
            }
        }
        return fmt::sprintf("SPR(%d)", r - REG_SPR0)
    }
    if r == REG_FPSCR {
        return "FPSCR"
    }
    if r == REG_MSR {
        return "MSR"
    }
    return fmt::sprintf("Rgok(%d)", r - obj::R_BASE_PPC64)
}

export function d_rconv(a: integer) -> string {
    let mutable s = "C_??"
    if a >= C_NONE and a <= C_NCLASS {
        s = cnames9[a]
    }
    let mutable fp: string = ""
    fp += s
    return fp
}

export function constant_to_c_rbit(c: int64) -> (int16, boolean) {
    let reg64 = REG_CRBIT0 + c
    let success = reg64 >= REG_CR0_LT and reg64 <= REG_CR7_SO
    return (reg64 as int16, success)
}
