// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/arch/arm/armasm/gnu.go
module armasm

import bytes
import fmt
import strings

let mutable save_dot = strings::new_replacer(".F16", "_dot_F16", ".F32", "_dot_F32", ".F64", "_dot_F64", ".S32", "_dot_S32", ".U32", "_dot_U32", ".FXS", "_dot_S", ".FXU", "_dot_U", ".32", "_dot_32")

// gnu_syntax returns the GNU assembler syntax for the instruction, as defined by GNU binutils.
// This form typically matches the syntax defined in the ARM Reference Manual.
export function gnu_syntax(mutable inst: Inst) -> string {
    let mutable buf = bytes::Buffer {}
    let mutable op = inst.op.string()
    op = save_dot.replace(op)
    op = strings::replace(op, ".", "", -1)
    op = strings::replace(op, "_dot_", ".", -1)
    op = strings::to_lower(op)
    buf.write_string(op)
    let mutable sep = " "
    for (i, arg) in inst.args {
        if arg == nil {
            break
        }
        let text = gnu_arg(&inst, i, arg)
        if text == "" {
            continue
        }
        buf.write_string(sep)
        sep = ", "
        buf.write_string(text)
    }
    return buf.string()
}

function gnu_arg(inst: &Inst, arg_index: integer, arg: Arg) -> string {
    when inst.op & ~(15 as Op) is {
        LDRD_EQ | LDREXD_EQ | STRD_EQ => {
            if arg_index == 1 {
                return ""
            }
        }
        STREXD_EQ => {
            if arg_index == 2 {
                return ""
            }
        }
    }
    when arg is {
        Imm as arg => {
            when inst.op & ~(15 as Op) is {
                BKPT_EQ => {
                    return fmt::sprintf("%#04x", arg as uint32)
                }
                SVC_EQ => {
                    return fmt::sprintf("%#08x", arg as uint32)
                }
            }
            return fmt::sprintf("#%d", arg as int32)
        }
        ImmAlt as arg => {
            return fmt::sprintf("#%d, %d", arg.val, arg.rot)
        }
        Mem as arg => {
            let r = gnu_arg(inst, -1, arg.base)
            let mutable x = ""
            if arg.sign != 0 {
                x = ""
                if arg.sign < 0 {
                    x = "-"
                }
                x += gnu_arg(inst, -1, arg.index)
                if arg.shift == SHIFT_LEFT and arg.count == 0 {
                } else if arg.shift == ROTATE_RIGHT_EXT {
                    x += ", rrx"
                } else {
                    x += fmt::sprintf(", %s #%d", strings::to_lower(arg.shift.string()), arg.count)
                }
            } else {
                x = fmt::sprintf("#%d", arg.offset)
            }
            when arg.mode is {
                ADDR_OFFSET => {
                    if x == "#0" {
                        return fmt::sprintf("[%s]", r)
                    }
                    return fmt::sprintf("[%s, %s]", r, x)
                }
                ADDR_PRE_INDEX => {
                    return fmt::sprintf("[%s, %s]!", r, x)
                }
                ADDR_POST_INDEX => {
                    return fmt::sprintf("[%s], %s", r, x)
                }
                ADDR_LDM => {
                    if x == "#0" {
                        return r
                    }
                }
                ADDR_LDM_WB => {
                    if x == "#0" {
                        return r + "!"
                    }
                }
            }
            return fmt::sprintf("[%s Mode(%d) %s]", r, arg.mode as integer, x)
        }
        PCRel as arg => {
            return fmt::sprintf(".%+#x", (arg as int32) + 4)
        }
        Reg as arg => {
            when inst.op & ~(15 as Op) is {
                LDREX_EQ => {
                    if arg_index == 0 {
                        return fmt::sprintf("r%d", arg as int32)
                    }
                }
            }
            when arg is {
                R10 => {
                    return "sl"
                }
                R11 => {
                    return "fp"
                }
                R12 => {
                    return "ip"
                }
            }
        }
        RegList as arg => {
            let mutable buf = bytes::Buffer {}
            fmt::fprintf(&buf, "{")
            let mutable sep = ""
            {
                let mutable i = 0
                while i < 16 {
                    if arg & (1 << (i as uint)) != 0 {
                        fmt::fprintf(&buf, "%s%s", sep, gnu_arg(inst, -1, i as Reg))
                        sep = ", "
                    }
                    i += 1
                }
            }
            fmt::fprintf(&buf, "}")
            return buf.string()
        }
        RegShift as arg => {
            if arg.shift == SHIFT_LEFT and arg.count == 0 {
                return gnu_arg(inst, -1, arg.reg)
            }
            if arg.shift == ROTATE_RIGHT_EXT {
                return gnu_arg(inst, -1, arg.reg) + ", rrx"
            }
            return fmt::sprintf("%s, %s #%d", gnu_arg(inst, -1, arg.reg), strings::to_lower(arg.shift.string()), arg.count)
        }
        RegShiftReg as arg => {
            return fmt::sprintf("%s, %s %s", gnu_arg(inst, -1, arg.reg), strings::to_lower(arg.shift.string()), gnu_arg(inst, -1, arg.reg_count))
        }
    }
    return strings::to_lower(arg.string())
}
