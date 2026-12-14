// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/util.go
module obj

import bytes
import cmd.internal.objabi
import fmt
import internal.abi
import internal.buildcfg
import io
import strings

export const REG_NONE = 0

// Prog.line returns a string containing the filename and line number for p
export function (mutable p: &Prog).line() -> string {
    return p.ctxt.outermost_pos(p.pos).format(false, true)
}

export function (mutable p: &Prog).innermost_line(w: io::Writer) {
    p.ctxt.innermost_pos(p.pos).write_to(w, false, true)
}

// Prog.innermost_line_number returns a string containing the line number for the
// innermost inlined function (if any inlining) at p's position
export function (mutable p: &Prog).innermost_line_number() -> string {
    return p.ctxt.innermost_pos(p.pos).line_number()
}

// Prog.innermost_line_number_html returns a string containing the line number for the
// innermost inlined function (if any inlining) at p's position
export function (mutable p: &Prog).innermost_line_number_html() -> string {
    return p.ctxt.innermost_pos(p.pos).line_number_html()
}

// Prog.innermost_filename returns a string containing the innermost
// (in inlining) filename at p's position
export function (mutable p: &Prog).innermost_filename() -> string {
    let pos = p.ctxt.innermost_pos(p.pos)
    if not pos.is_known() {
        return "<unknown file name>"
    }
    return pos.filename()
}

let arm_cond_code = [
    ".EQ", ".NE", ".CS", ".CC", ".MI", ".PL", ".VS", ".VC", ".HI", ".LS", ".GE", ".LT", ".GT",
    ".LE", "", ".NV"
]

export const C_SCOND = (1 << 4) - 1

export const C_SBIT = 1 << 4

export const C_PBIT = 1 << 5

export const C_WBIT = 1 << 6

export const C_FBIT = 1 << 7

export const C_UBIT = 1 << 7

export const C_SCOND_XOR = 14

// c_conv formats opcode suffix bits (Prog.Scond).
export function c_conv(s: uint8) -> string {
    if s == 0 {
        return ""
    }
    for i in 0..<op_suffix_space.length() {
        let sset = &op_suffix_space[i]
        if sset.arch == buildcfg::goarch {
            return sset.cconv(s)
        }
    }
    return fmt::sprintf("SC???%d", s)
}

// c_conv_arm formats ARM opcode suffix bits (mostly condition codes).
export function c_conv_arm(s: uint8) -> string {
    let mutable sc = arm_cond_code[(s & C_SCOND) ^ C_SCOND_XOR]
    if s & C_SBIT != 0 {
        sc += ".S"
    }
    if s & C_PBIT != 0 {
        sc += ".P"
    }
    if s & C_WBIT != 0 {
        sc += ".W"
    }
    if s & C_UBIT != 0 {
        sc += ".U"
    }
    return sc
}

export function (mutable p: &Prog).string() -> string {
    if p == nil {
        return "<nil Prog>"
    }
    if p.ctxt == nil {
        return "<Prog without ctxt>"
    }
    return fmt::sprintf("%.5d (%v)\t%s", p.pc, p.line(), p.instruction_string())
}

export function (mutable p: &Prog).innermost_string(w: io::Writer) {
    if p == nil {
        io::write_string(w, "<nil Prog>")
        return
    }
    if p.ctxt == nil {
        io::write_string(w, "<Prog without ctxt>")
        return
    }
    fmt::fprintf(w, "%.5d (", p.pc)
    p.innermost_line(w)
    io::write_string(w, ")\t")
    p.write_instruction_string(w)
}

// Prog.instruction_string returns a string representation of the instruction without preceding
// program counter or file and line number.
export function (mutable p: &Prog).instruction_string() -> string {
    let mutable buf = &bytes::Buffer {}
    p.write_instruction_string(buf)
    return buf.string()
}

// Prog.write_instruction_string writes a string representation of the instruction without preceding
// program counter or file and line number.
export function (mutable p: &Prog).write_instruction_string(w: io::Writer) {
    if p == nil {
        io::write_string(w, "<nil Prog>")
        return
    }
    if p.ctxt == nil {
        io::write_string(w, "<Prog without ctxt>")
        return
    }
    let sc = c_conv(p.scond)
    io::write_string(w, p.as.string())
    io::write_string(w, sc)
    let mutable sep = "\t"
    if p.from.type != TYPE_NONE {
        io::write_string(w, sep)
        write_dconv(w, p, &p.from)
        sep = ", "
    }
    if p.reg != REG_NONE {
        fmt::fprintf(w, "%s%v", sep, rconv(p.reg as integer))
        sep = ", "
    }
    for i in 0..<p.rest_args.length() {
        if p.rest_args[i].pos == SOURCE {
            io::write_string(w, sep)
            write_dconv(w, p, &p.rest_args[i].addr)
            sep = ", "
        }
    }
    if p.as == ATEXT {
        let s = p.from.sym.text_attr_string()
        if s != "" {
            fmt::fprintf(w, "%s%s", sep, s)
            sep = ", "
        }
    }
    if p.to.type != TYPE_NONE {
        io::write_string(w, sep)
        write_dconv(w, p, &p.to)
        sep = ", "
    }
    if p.reg_to2 != REG_NONE {
        fmt::fprintf(w, "%s%v", sep, rconv(p.reg_to2 as integer))
    }
    for i in 0..<p.rest_args.length() {
        if p.rest_args[i].pos == DESTINATION {
            io::write_string(w, sep)
            write_dconv(w, p, &p.rest_args[i].addr)
            sep = ", "
        }
    }
}

export function (ctxt: &Link).new_prog() -> &Prog {
    let mutable p = &Prog {}
    p.ctxt = ctxt
    return p
}

export function (ctxt: &Link).can_reuse_progs() -> boolean {
    return ctxt.debugasm == 0
}

function is_z_reg(r: integer) -> boolean {
    return (r >= R_BASE_ARM64 + 96 and r <= R_BASE_ARM64 + 127) or (r >= R_BASE_ARM64 + 2048 and r < R_BASE_ARM64 + 3072)
}

// dconv accepts an argument 'a' within a prog 'p' and returns a string
// with a formatted version of the argument.
export function dconv(p: &Prog, a: &Addr) -> string {
    let mutable buf = &bytes::Buffer {}
    write_dconv_inner(buf, p, a, false)
    return buf.string()
}

// dconv_with_abi_detail accepts an argument 'a' within a prog 'p'
// and returns a string with a formatted version of the argument, in
// which text symbols are rendered with explicit ABI selectors.
export function dconv_with_abi_detail(p: &Prog, a: &Addr) -> string {
    let mutable buf = &bytes::Buffer {}
    write_dconv_inner(buf, p, a, true)
    return buf.string()
}

// write_dconv accepts an argument 'a' within a prog 'p'
// and writes a formatted version of the arg to the writer.
export function write_dconv(w: io::Writer, p: &Prog, a: &Addr) {
    write_dconv_inner(w, p, a, false)
}

function write_dconv_inner(w: io::Writer, p: &Prog, mutable a: &Addr, abi_detail: boolean) {
    when a.type is {
        TYPE_NONE => {
            if a.name != NAME_NONE or a.reg != 0 or a.sym != nil {
                a.write_name_to(w)
                fmt::fprintf(w, "(%v)(NONE)", rconv(a.reg as integer))
            }
        }
        TYPE_REG => {
            if buildcfg::goarch == "arm64" and a.offset & ((1 as int64) << 62) != 0 {
                let preg = ((a.offset & 31) as integer) + R_BASE_ARM64 + 128
                let arng2 = (a.offset >> 5) & 15
                let selreg = (((a.offset >> 9) & 31) as integer) + R_BASE_ARM64
                let idximm = (a.offset >> 14) & 63
                let mutable arng_str = ""
                when arng2 is {
                    9 => {
                        arng_str = ".B"
                    }
                    10 => {
                        arng_str = ".H"
                    }
                    11 => {
                        arng_str = ".S"
                    }
                    12 => {
                        arng_str = ".D"
                    }
                    13 => {
                        arng_str = ".Q"
                    }
                }
                fmt::fprintf(w, "[%s,$%d](%s%s)", rconv(selreg), idximm, rconv(preg), arng_str)
                return
            }
            if a.offset != 0 and (a.reg < R_BASE_ARM64 or a.reg >= R_BASE_MIPS) {
                fmt::fprintf(w, "$%d,%v", a.offset, rconv(a.reg as integer))
                return
            }
            if a.name != NAME_NONE or a.sym != nil {
                a.write_name_to(w)
                fmt::fprintf(w, "(%v)(REG)", rconv(a.reg as integer))
            } else {
                io::write_string(w, rconv(a.reg as integer))
            }
            if (R_BASE_ARM64 + (1 << 10) + (1 << 9) <= a.reg and a.reg < R_BASE_ARM64 + (1 << 11)) or (R_BASE_ARM64 + (1 << 11) + (1 << 9) <= a.reg and a.reg < R_BASE_ARM64 + (1 << 11) + (1 << 10) + (1 << 9)) {
                fmt::fprintf(w, "[%d]", a.index)
            }
            if R_BASE_LOONG64 + (1 << 10) + (1 << 11) <= a.reg and a.reg < R_BASE_LOONG64 + (1 << 10) + (2 << 11) {
                fmt::fprintf(w, "[%d]", a.index)
            }
        }
        TYPE_BRANCH => {
            if a.sym != nil {
                fmt::fprintf(w, "%s%s(SB)", a.sym.name, abi_decorate(a, abi_detail))
            } else if a.target() != nil {
                fmt::fprint(w, a.target().pc)
            } else {
                fmt::fprintf(w, "%d(PC)", a.offset)
            }
        }
        TYPE_INDIR => {
            io::write_string(w, "*")
            a.write_name_to_inner(w, abi_detail)
        }
        TYPE_MEM => {
            if buildcfg::goarch == "arm64" and (a.scale < 0 or (a.index != REG_NONE and (is_z_reg(a.reg as integer) or is_z_reg(a.index as integer)))) {
                if a.index == REG_NONE {
                    if a.offset < 0 {
                        fmt::fprintf(w, "(-VL*%d)(%v)", -a.offset, rconv(a.reg as integer))
                    } else {
                        fmt::fprintf(w, "(VL*%d)(%v)", a.offset, rconv(a.reg as integer))
                    }
                } else {
                    let mutable amount = 0
                    let mutable mod = 0
                    if a.scale < 0 {
                        amount = ((a.scale >> 12) & 0x7) as integer
                        mod = ((a.scale >> 9) & 0x7) as integer
                    }
                    let mutable mod_str = ""
                    when mod is {
                        1 => {
                            mod_str = ".UXTW"
                        }
                        2 => {
                            mod_str = ".SXTW"
                        }
                    }
                    let mutable amount_str = ""
                    if amount != 0 {
                        amount_str = fmt::sprintf("<<%d", amount)
                    }
                    fmt::fprintf(w, "(%v%s%s)(%v)", rconv(a.reg as integer), mod_str, amount_str, rconv(a.index as integer))
                }
            } else {
                a.write_name_to(w)
                if a.index != REG_NONE {
                    if a.scale == 0 {
                        fmt::fprintf(w, "(%v)", rconv(a.index as integer))
                    } else {
                        fmt::fprintf(w, "(%v*%d)", rconv(a.index as integer), a.scale as integer)
                    }
                }
            }
        }
        TYPE_CONST => {
            io::write_string(w, "$")
            a.write_name_to(w)
            if a.reg != 0 {
                fmt::fprintf(w, "(%v)", rconv(a.reg as integer))
            }
        }
        TYPE_TEXTSIZE => {
            if assert_as<int32>(a.val) == abi::ARGS_SIZE_UNKNOWN {
                fmt::fprintf(w, "$%d", a.offset)
            } else {
                fmt::fprintf(w, "$%d-%d", a.offset, assert_as<int32>(a.val))
            }
        }
        TYPE_FCONST => {
            let mutable str = fmt::sprintf("%.17g", assert_as<float>(a.val))
            if not strings::contains_any(str, ".e") {
                str += ".0"
            }
            fmt::fprintf(w, "$(%s)", str)
        }
        TYPE_SCONST => {
            fmt::fprintf(w, "$%q", assert_as<string>(a.val))
        }
        TYPE_ADDR => {
            io::write_string(w, "$")
            a.write_name_to_inner(w, abi_detail)
        }
        TYPE_SHIFT => {
            let v = a.offset as integer
            let ops = "<<>>->@>"
            when buildcfg::goarch is {
                "arm" => {
                    let op = ops[((v >> 5) & 3) << 1..]
                    if v & (1 << 4) != 0 {
                        fmt::fprintf(w, "R%d%c%cR%d", v & 15, op[0], op[1], (v >> 8) & 15)
                    } else {
                        fmt::fprintf(w, "R%d%c%c%d", v & 15, op[0], op[1], (v >> 7) & 31)
                    }
                    if a.reg != 0 {
                        fmt::fprintf(w, "(%v)", rconv(a.reg as integer))
                    }
                }
                "arm64" => {
                    let op = ops[((v >> 22) & 3) << 1..]
                    let r = (v >> 16) & 31
                    fmt::fprintf(w, "%s%c%c%d", rconv(r + R_BASE_ARM64), op[0], op[1], (v >> 10) & 63)
                }
                _ => {
                    panic("TYPE_SHIFT is not supported on " + buildcfg::goarch)
                }
            }
        }
        TYPE_REGREG => {
            fmt::fprintf(w, "(%v, %v)", rconv(a.reg as integer), rconv(a.offset as integer))
        }
        TYPE_REGREG2 => {
            fmt::fprintf(w, "%v, %v", rconv(a.offset as integer), rconv(a.reg as integer))
        }
        TYPE_REGLIST => {
            io::write_string(w, r_lconv(a.offset))
        }
        TYPE_SPECIAL => {
            io::write_string(w, sp_cconv(a.offset))
        }
        _ => {
            fmt::fprintf(w, "type=%d", a.type)
        }
    }
}

export function (mutable a: &Addr).write_name_to(w: io::Writer) {
    a.write_name_to_inner(w, false)
}

function (a: &Addr).write_name_to_inner(w: io::Writer, abi_detail: boolean) {
    when a.name is {
        NAME_NONE => {
            when {
                a.reg == REG_NONE => {
                    fmt::fprint(w, a.offset)
                }
                a.offset == 0 => {
                    fmt::fprintf(w, "(%v)", rconv(a.reg as integer))
                }
                a.offset != 0 => {
                    fmt::fprintf(w, "%d(%v)", a.offset, rconv(a.reg as integer))
                }
            }
        }
        NAME_EXTERN => {
            let mutable reg = "SB"
            if a.reg != REG_NONE {
                reg = rconv(a.reg as integer)
            }
            if a.sym != nil {
                fmt::fprintf(w, "%s%s%s(%s)", a.sym.name, abi_decorate(a, abi_detail), off_conv(a.offset), reg)
            } else {
                fmt::fprintf(w, "%s(%s)", off_conv(a.offset), reg)
            }
        }
        NAME_GOTREF => {
            let mutable reg = "SB"
            if a.reg != REG_NONE {
                reg = rconv(a.reg as integer)
            }
            if a.sym != nil {
                fmt::fprintf(w, "%s%s@GOT(%s)", a.sym.name, off_conv(a.offset), reg)
            } else {
                fmt::fprintf(w, "%s@GOT(%s)", off_conv(a.offset), reg)
            }
        }
        NAME_STATIC => {
            let mutable reg = "SB"
            if a.reg != REG_NONE {
                reg = rconv(a.reg as integer)
            }
            if a.sym != nil {
                fmt::fprintf(w, "%s<>%s(%s)", a.sym.name, off_conv(a.offset), reg)
            } else {
                fmt::fprintf(w, "<>%s(%s)", off_conv(a.offset), reg)
            }
        }
        NAME_AUTO => {
            let mutable reg = "SP"
            if a.reg != REG_NONE {
                reg = rconv(a.reg as integer)
            }
            if a.sym != nil {
                fmt::fprintf(w, "%s%s(%s)", a.sym.name, off_conv(a.offset), reg)
            } else {
                fmt::fprintf(w, "%s(%s)", off_conv(a.offset), reg)
            }
        }
        NAME_PARAM => {
            let mutable reg = "FP"
            if a.reg != REG_NONE {
                reg = rconv(a.reg as integer)
            }
            if a.sym != nil {
                fmt::fprintf(w, "%s%s(%s)", a.sym.name, off_conv(a.offset), reg)
            } else {
                fmt::fprintf(w, "%s(%s)", off_conv(a.offset), reg)
            }
        }
        NAME_TOCREF => {
            let mutable reg = "SB"
            if a.reg != REG_NONE {
                reg = rconv(a.reg as integer)
            }
            if a.sym != nil {
                fmt::fprintf(w, "%s%s(%s)", a.sym.name, off_conv(a.offset), reg)
            } else {
                fmt::fprintf(w, "%s(%s)", off_conv(a.offset), reg)
            }
        }
        _ => {
            fmt::fprintf(w, "name=%d", a.name)
        }
    }
}

function off_conv(off: int64) -> string {
    if off == 0 {
        return ""
    }
    return fmt::sprintf("%+d", off)
}

// OpSuffixSet is like regListSet, but for opcode suffixes.
// Unlike some other similar structures, uint8 space is not
// divided by its own values set (because there are only 256 of them).
// Instead, every arch may interpret/format all 8 bits as they like,
// as long as they register proper cconv function for it.
struct OpSuffixSet {
    arch: string,
    cconv: (uint8) -> string,
}

let mutable op_suffix_space: [OpSuffixSet] = nil

// register_op_suffix assigns cconv function for formatting opcode suffixes
// when compiling for GOARCH=arch.
// cconv is never called with 0 argument.
export function register_op_suffix(arch: string, cconv: (uint8) -> string) {
    op_suffix_space = op_suffix_space.appending(OpSuffixSet { arch: arch, cconv: cconv })
}

struct RegSet {
    lo: integer,
    hi: integer,
    export rconv: (integer) -> string,
}

// Few enough architectures that a linear scan is fastest.
// Not even worth sorting.
let mutable reg_space: [RegSet] = nil

// Because of masking operations in the encodings, each register
// space should start at 0 modulo some power of 2.
export const R_BASE386 = 1 * 1024

export const R_BASE_AMD64 = 2 * 1024

export const R_BASE_ARM = 3 * 1024

export const R_BASE_PPC64 = 4 * 1024

export const R_BASE_ARM64 = 8 * 1024

export const R_BASE_MIPS = 18 * 1024

export const R_BASE_S390_X = 19 * 1024

export const R_BASE_RISCV = 20 * 1024

export const R_BASE_WASM = 21 * 1024

export const R_BASE_LOONG64 = 22 * 1024

// register_register binds a pretty-printer (Rconv) for register
// numbers to a given register number range. Lo is inclusive,
// hi exclusive (valid registers are lo through hi-1).
export function register_register(lo: integer, hi: integer, rconv: (integer) -> string) {
    reg_space = reg_space.appending(RegSet { lo: lo, hi: hi, rconv: rconv })
}

export function rconv(reg: integer) -> string {
    if reg == REG_NONE {
        return "NONE"
    }
    for i in 0..<reg_space.length() {
        let rs = &reg_space[i]
        if rs.lo <= reg and reg < rs.hi {
            return rs.rconv(reg)
        }
    }
    return fmt::sprintf("R???%d", reg)
}

struct RegListSet {
    lo: int64,
    hi: int64,
    export r_lconv: (int64) -> string,
}

let mutable reg_list_space: [RegListSet] = nil

export const REG_LIST_ARM_LO = 0

export const REG_LIST_ARM_HI = 1 << 16

// arm64 uses the 60th bit to differentiate from other archs
export const REG_LIST_ARM64_LO = 1 << 60

export const REG_LIST_ARM64_HI = (1 << 61) - 1

// x86 uses the 61th bit to differentiate from other archs
export const REG_LIST_X86_LO = 1 << 61

export const REG_LIST_X86_HI = (1 << 62) - 1

// register_register_list binds a pretty-printer (RLconv) for register list
// numbers to a given register list number range. Lo is inclusive,
// hi exclusive (valid register list are lo through hi-1).
export function register_register_list(lo: int64, hi: int64, rlconv: (int64) -> string) {
    reg_list_space = reg_list_space.appending(RegListSet { lo: lo, hi: hi, r_lconv: rlconv })
}

export function r_lconv(list: int64) -> string {
    for i in 0..<reg_list_space.length() {
        let rls = &reg_list_space[i]
        if rls.lo <= list and list < rls.hi {
            return rls.r_lconv(list)
        }
    }
    return fmt::sprintf("RL???%d", list)
}

// Special operands
struct SpcSet {
    lo: int64,
    hi: int64,
    export sp_cconv: (int64) -> string,
}

let mutable spc_space: [SpcSet] = nil

export const SPECIAL_OPERAND_ARM64_BASE = 0 << 16

export const SPECIAL_OPERAND_RISCV_BASE = 1 << 16

// register_special_operands binds a pretty-printer (SPCconv) for special
// operand numbers to a given special operand number range. Lo is inclusive,
// hi is exclusive (valid special operands are lo through hi-1).
export function register_special_operands(lo: int64, hi: int64, rlconv: (int64) -> string) {
    spc_space = spc_space.appending(SpcSet { lo: lo, hi: hi, sp_cconv: rlconv })
}

// sp_cconv returns the string representation of the special operand spc.
export function sp_cconv(spc: int64) -> string {
    for i in 0..<spc_space.length() {
        let spcs = &spc_space[i]
        if spcs.lo <= spc and spc < spcs.hi {
            return spcs.sp_cconv(spc)
        }
    }
    return fmt::sprintf("SPC???%d", spc)
}

struct OpSet {
    lo: As,
    names: [string],
}

// Not even worth sorting
let mutable a_space: [OpSet] = nil

// register_opcode binds a list of instruction names
// to a given instruction number range.
export function register_opcode(lo: As, anames: [string]) {
    if anames.length() > ALLOWED_OP_CODES {
        panic(fmt::sprintf("too many instructions, have %d max %d", anames.length(), ALLOWED_OP_CODES))
    }
    a_space = a_space.appending(OpSet { lo: lo, names: anames })
}

export function (a: As).string() -> string {
    if 0 <= a and a as integer < anames.length() {
        return anames[a]
    }
    for i in 0..<a_space.length() {
        let as = &a_space[i]
        if as.lo <= a and (a - as.lo) as integer < as.names.length() {
            return as.names[a - as.lo]
        }
    }
    return fmt::sprintf("A???%d", a)
}

export let anames = [
    "XXX", "CALL", "DUFFCOPY", "DUFFZERO", "END", "FUNCDATA", "JMP", "NOP", "PCALIGN",
    "PCALIGNMAX", "PCDATA", "RET", "GETCALLERPC", "TEXT", "UNDEF"
]

export function bool2int(b: boolean) -> integer {
    let mutable i: integer = 0
    if b {
        i = 1
    } else {
        i = 0
    }
    return i
}

function abi_decorate(mutable a: &Addr, abi_detail: boolean) -> string {
    if not abi_detail or a.sym == nil {
        return ""
    }
    return fmt::sprintf("<%s>", a.sym.attribute.abi())
}

// alignment_padding bytes to add to align code as requested.
// Alignment is restricted to powers of 2 between 8 and 2048 inclusive.
// pc_: current offset in function, in bytes
// p:  a PCALIGN or PCALIGNMAX prog
// ctxt: the context, for current function
// cursym: current function being assembled
// returns number of bytes of padding needed,
// updates minimum alignment for the function.
export function alignment_padding(pc: int32, p: &Prog, ctxt: &Link, cursym: &LSym) -> integer {
    let v = alignment_padding_length(pc, p, ctxt)
    require_alignment(p.from.offset, ctxt, cursym)
    return v
}

// alignment_padding_length is the number of bytes to add to align code as requested.
// Alignment is restricted to powers of 2 between 8 and 2048 inclusive.
// This only computes the length and does not update the (missing parameter)
// current function's own required alignment.
// pc: current offset in function, in bytes
// p:  a PCALIGN or PCALIGNMAX prog
// ctxt: the context, for current function
// returns number of bytes of padding needed,
export function alignment_padding_length(pc: int32, p: &Prog, mutable ctxt: &Link) -> integer {
    let a = p.from.offset
    if not (a & (a - 1) == 0 and 8 <= a and a <= 2048) {
        ctxt.diag("alignment value of an instruction must be a power of two and in the range [8, 2048], got %d\n", a)
        return 0
    }
    let pc64 = pc as int64
    let lob = pc64 & (a - 1)
    if p.as == APCALIGN {
        if lob != 0 {
            return (a - lob) as integer
        }
        return 0
    }
    let s = p.to.offset
    if s < 0 or s >= a {
        ctxt.diag("PCALIGNMAX 'amount' %d must be non-negative and smaller than the alignment %d\n", s, a)
        return 0
    }
    if s >= a - lob {
        return (a - lob) as integer
    }
    return 0
}

// require_alignment ensures that the function is aligned enough to support
// the required code alignment
function require_alignment(a: int64, ctxt: &Link, mutable cursym: &LSym) {
    if ctxt.headtype != objabi::HAIX and cursym.align < a as int16 {
        cursym.align = a as int16
    }
}
