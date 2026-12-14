// Inferno utils/5c/list.c
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/5c/list.c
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

// Translated from go1.27.5 src/cmd/internal/obj/arm/list5.go
module arm

import cmd.internal.obj
import fmt

function init() {
    obj::register_register(obj::R_BASE_ARM, MAXREG, rconv)
    obj::register_opcode(obj::A_BASE_ARM, anames)
    obj::register_register_list(obj::REG_LIST_ARM_LO, obj::REG_LIST_ARM_HI, rlconv)
    obj::register_op_suffix("arm", obj::c_conv_arm)
}

function rconv(r: integer) -> string {
    if r == 0 {
        return "NONE"
    }
    if r == REGG {
        return "g"
    }
    if REG_R0 <= r and r <= REG_R15 {
        return fmt::sprintf("R%d", r - REG_R0)
    }
    if REG_F0 <= r and r <= REG_F15 {
        return fmt::sprintf("F%d", r - REG_F0)
    }
    when r is {
        REG_FPSR => {
            return "FPSR"
        }
        REG_FPCR => {
            return "FPCR"
        }
        REG_CPSR => {
            return "CPSR"
        }
        REG_SPSR => {
            return "SPSR"
        }
        REG_MB_SY => {
            return "MB_SY"
        }
        REG_MB_ST => {
            return "MB_ST"
        }
        REG_MB_ISH => {
            return "MB_ISH"
        }
        REG_MB_ISHST => {
            return "MB_ISHST"
        }
        REG_MB_NSH => {
            return "MB_NSH"
        }
        REG_MB_NSHST => {
            return "MB_NSHST"
        }
        REG_MB_OSH => {
            return "MB_OSH"
        }
        REG_MB_OSHST => {
            return "MB_OSHST"
        }
    }
    return fmt::sprintf("Rgok(%d)", r - obj::R_BASE_ARM)
}

export function d_rconv(a: integer) -> string {
    let mutable s = "C_??"
    if a >= C_NONE and a <= C_NCLASS {
        s = cnames5[a]
    }
    let mutable fp: string = ""
    fp += s
    return fp
}

function rlconv(list: int64) -> string {
    let mutable str = ""
    {
        let mutable i = 0
        while i < 16 {
            if list & (1 << (i as uint)) != 0 {
                if str == "" {
                    str += "["
                } else {
                    str += ","
                }
                if i == REGG - REG_R0 {
                    str += "g"
                } else {
                    str += fmt::sprintf("R%d", i)
                }
            }
            i += 1
        }
    }
    str += "]"
    return str
}
