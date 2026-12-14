// Copyright 2014 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/arch/arm/armasm/decode.go
module armasm

import encoding.binary
import fmt

// An instFormat describes the format of an instruction encoding.
// An instruction with 32-bit value x matches the format if x&mask == value
// and the condition matches.
// The condition matches if x>>28 == 0xF && value>>28==0xF
// or if x>>28 != 0xF and value>>28 == 0.
// If x matches the format, then the rest of the fields describe how to interpret x.
// The opBits describe bits that should be extracted from x and added to the opcode.
// For example opBits = 0x1234 means that the value
// (2 bits at offset 1) followed by (4 bits at offset 3)
// should be added to op.
// Finally the args describe how to decode the instruction arguments.
// args is stored as a fixed-size array; if there are fewer than args.length() arguments,
// args[i] == 0 marks the end of the argument list.
struct InstFormat {
    mask: uint32,
    value: uint32,
    priority: int8,
    op: Op,
    op_bits: uint64,
    args: InstArgs,
}

type InstArgs = [InstArg; 4]

let err_mode = fmt::errorf("unsupported execution mode")

let err_short = fmt::errorf("truncated instruction")

let err_unknown = fmt::errorf("unknown instruction")

let mutable decoder_cover: [boolean] = nil

// decode decodes the leading bytes in src as a single instruction.
export function decode(src: [byte], mode: Mode) -> (Inst, Error) {
    let mutable inst = Inst {}
    if mode != MODE_ARM {
        return (Inst {}, err_mode)
    }
    if src.length() < 4 {
        return (Inst {}, err_short)
    }
    if decoder_cover == nil {
        decoder_cover = ([boolean])::with_length(inst_formats.length())
    }
    let x = binary::little_endian.uint32(src)
    // The instFormat table contains both conditional and unconditional instructions.
    // Considering only the top 4 bits, the conditional instructions use mask=0, value=0,
    // while the unconditional instructions use mask=f, value=f.
    // Prepare a version of x with the condition cleared to 0 in conditional instructions
    // and then assume mask=f during matching.
    const COND_MASK = 0xf0000000
    let mutable x_no_cond = x
    if x & COND_MASK != COND_MASK {
        x_no_cond &= ~(COND_MASK as uint32)
    }
    let mutable priority: int8 = 0
    label 'search:
    for i in 0..<inst_formats.length() {
        let f = &inst_formats[i]
        if x_no_cond & (f.mask | COND_MASK) != f.value or f.priority <= priority {
            continue
        }
        let mutable delta = 0 as uint32
        let mutable delta_shift = 0 as uint
        {
            let mutable op_bits = f.op_bits
            while op_bits != 0 {
                let n = (op_bits & 0xFF) as uint
                let off = ((op_bits >> 8) & 0xFF) as uint
                delta |= ((x >> off) & ((1 << n) - 1)) << delta_shift
                delta_shift += n
                op_bits >>= 16
            }
        }
        let op = f.op + (delta as Op)
        if op & ~(15 as Op) == BKPT_EQ and op != BKPT {
            continue 'search
        }
        let mutable args: Args = Args::zero()
        for (j, aop) in f.args {
            if aop == 0 {
                break
            }
            let arg = decode_arg(aop, x)
            if arg == nil {
                continue 'search
            }
            args[j] = arg
        }
        decoder_cover[i] = true
        inst = Inst { op: op, args: args, enc: x, len: 4 }
        priority = f.priority
        continue 'search
    }
    if inst.op != 0 {
        return (inst, nil)
    }
    return (Inst {}, err_unknown)
}

// An instArg describes the encoding of a single argument.
// In the names used for arguments, _p_ means +, _m_ means -,
// _pm_ means ± (usually keyed by the U bit).
// The _W suffix indicates a general addressing mode based on the P and W bits.
// The _offset and _postindex suffixes force the given addressing mode.
// The rest should be somewhat self-explanatory, at least given
// the decodeArg function.
type InstArg = uint8

const ARG_APSR: InstArg = 1

const ARG_FPSCR: InstArg = 2

const ARG_DN_HALF: InstArg = 3

const ARG_R1_0: InstArg = 4

const ARG_R1_12: InstArg = 5

const ARG_R2_0: InstArg = 6

const ARG_R2_12: InstArg = 7

const ARG_R_0: InstArg = 8

const ARG_R_12: InstArg = 9

const ARG_R_12_NZCV: InstArg = 10

const ARG_R_16: InstArg = 11

const ARG_R_16_WB: InstArg = 12

const ARG_R_8: InstArg = 13

const ARG_R_ROTATE: InstArg = 14

const ARG_R_SHIFT_R: InstArg = 15

const ARG_R_SHIFT_IMM: InstArg = 16

const ARG_SP: InstArg = 17

const ARG_SD: InstArg = 18

const ARG_SD_DD: InstArg = 19

const ARG_DD_SD: InstArg = 20

const ARG_SM: InstArg = 21

const ARG_SM_DM: InstArg = 22

const ARG_SN: InstArg = 23

const ARG_SN_DN: InstArg = 24

const ARG_CONST: InstArg = 25

const ARG_ENDIAN: InstArg = 26

const ARG_FBITS: InstArg = 27

const ARG_FP_0: InstArg = 28

const ARG_IMM24: InstArg = 29

const ARG_IMM5: InstArg = 30

const ARG_IMM5_32: InstArg = 31

const ARG_IMM5_NZ: InstArg = 32

const ARG_IMM_12AT8_4AT0: InstArg = 33

const ARG_IMM_4AT16_12AT0: InstArg = 34

const ARG_IMM_VFP: InstArg = 35

const ARG_LABEL24: InstArg = 36

const ARG_LABEL24_H: InstArg = 37

const ARG_LABEL_M_12: InstArg = 38

const ARG_LABEL_P_12: InstArg = 39

const ARG_LABEL_PM_12: InstArg = 40

const ARG_LABEL_PM_4_4: InstArg = 41

const ARG_LSB_WIDTH: InstArg = 42

const ARG_MEM_R: InstArg = 43

const ARG_MEM_R_PM_R_W: InstArg = 44

const ARG_MEM_R_PM_R_POSTINDEX: InstArg = 45

const ARG_MEM_R_PM_R_SHIFT_IMM_W: InstArg = 46

const ARG_MEM_R_PM_R_SHIFT_IMM_OFFSET: InstArg = 47

const ARG_MEM_R_PM_R_SHIFT_IMM_POSTINDEX: InstArg = 48

const ARG_MEM_R_PM_IMM12_W: InstArg = 49

const ARG_MEM_R_PM_IMM12_OFFSET: InstArg = 50

const ARG_MEM_R_PM_IMM12_POSTINDEX: InstArg = 51

const ARG_MEM_R_PM_IMM8_W: InstArg = 52

const ARG_MEM_R_PM_IMM8_POSTINDEX: InstArg = 53

const ARG_MEM_R_PM_IMM8AT0_OFFSET: InstArg = 54

const ARG_OPTION: InstArg = 55

const ARG_REGISTERS: InstArg = 56

const ARG_REGISTERS1: InstArg = 57

const ARG_REGISTERS2: InstArg = 58

const ARG_SATIMM4: InstArg = 59

const ARG_SATIMM5: InstArg = 60

const ARG_SATIMM4M1: InstArg = 61

const ARG_SATIMM5M1: InstArg = 62

const ARG_WIDTHM1: InstArg = 63

// decode_arg decodes the arg described by aop from the instruction bits x.
// It returns nil if x cannot be decoded according to aop.
function decode_arg(aop: InstArg, mutable x: uint32) -> Arg {
    when aop is {
        ARG_APSR => {
            return APSR
        }
        ARG_FPSCR => {
            return FPSCR
        }
        ARG_R_0 => {
            return (x & ((1 << 4) - 1)) as Reg
        }
        ARG_R_8 => {
            return ((x >> 8) & ((1 << 4) - 1)) as Reg
        }
        ARG_R_12 => {
            return ((x >> 12) & ((1 << 4) - 1)) as Reg
        }
        ARG_R_16 => {
            return ((x >> 16) & ((1 << 4) - 1)) as Reg
        }
        ARG_R_12_NZCV => {
            let r = ((x >> 12) & ((1 << 4) - 1)) as Reg
            if r == R15 {
                return APSR_NZCV
            }
            return r
        }
        ARG_R_16_WB => {
            let mutable mode = ADDR_LDM
            if (x >> 21) & 1 != 0 {
                mode = ADDR_LDM_WB
            }
            return Mem { base: ((x >> 16) & ((1 << 4) - 1)) as Reg, mode: mode }
        }
        ARG_R_ROTATE => {
            let rm = (x & ((1 << 4) - 1)) as Reg
            let (typ, count) = decode_shift(x)
            if typ == ROTATE_RIGHT_EXT {
                return rm
            }
            return RegShift { reg: rm, shift: typ, count: count }
        }
        ARG_R_SHIFT_R => {
            let rm = (x & ((1 << 4) - 1)) as Reg
            let rs = ((x >> 8) & ((1 << 4) - 1)) as Reg
            let typ = ((x >> 5) & ((1 << 2) - 1)) as Shift
            return RegShiftReg { reg: rm, shift: typ, reg_count: rs }
        }
        ARG_R_SHIFT_IMM => {
            let rm = (x & ((1 << 4) - 1)) as Reg
            let (typ, count) = decode_shift(x)
            if typ == SHIFT_LEFT and count == 0 {
                return rm as Reg
            }
            return RegShift { reg: rm, shift: typ, count: count }
        }
        ARG_R1_0 => {
            return (x & ((1 << 4) - 1)) as Reg
        }
        ARG_R1_12 => {
            return ((x >> 12) & ((1 << 4) - 1)) as Reg
        }
        ARG_R2_0 => {
            return ((x & ((1 << 4) - 1)) | 1) as Reg
        }
        ARG_R2_12 => {
            return (((x >> 12) & ((1 << 4) - 1)) | 1) as Reg
        }
        ARG_SP => {
            return SP
        }
        ARG_SD_DD => {
            let v = (x >> 12) & ((1 << 4) - 1)
            let vx = (x >> 22) & 1
            let sz = (x >> 8) & 1
            if sz != 0 {
                return D0 + (((vx << 4) + v) as Reg)
            } else {
                return S0 + (((v << 1) + vx) as Reg)
            }
        }
        ARG_DD_SD => {
            return decode_arg(ARG_SD_DD, x ^ (1 << 8))
        }
        ARG_SD => {
            let v = (x >> 12) & ((1 << 4) - 1)
            let vx = (x >> 22) & 1
            return S0 + (((v << 1) + vx) as Reg)
        }
        ARG_SM_DM => {
            let v = (x >> 0) & ((1 << 4) - 1)
            let vx = (x >> 5) & 1
            let sz = (x >> 8) & 1
            if sz != 0 {
                return D0 + (((vx << 4) + v) as Reg)
            } else {
                return S0 + (((v << 1) + vx) as Reg)
            }
        }
        ARG_SM => {
            let v = (x >> 0) & ((1 << 4) - 1)
            let vx = (x >> 5) & 1
            return S0 + (((v << 1) + vx) as Reg)
        }
        ARG_DN_HALF => {
            let v = (x >> 16) & ((1 << 4) - 1)
            let vx = (x >> 7) & 1
            return RegX { reg: D0 + (((vx << 4) + v) as Reg), index: ((x >> 21) & 1) as integer }
        }
        ARG_SN_DN => {
            let v = (x >> 16) & ((1 << 4) - 1)
            let vx = (x >> 7) & 1
            let sz = (x >> 8) & 1
            if sz != 0 {
                return D0 + (((vx << 4) + v) as Reg)
            } else {
                return S0 + (((v << 1) + vx) as Reg)
            }
        }
        ARG_SN => {
            let v = (x >> 16) & ((1 << 4) - 1)
            let vx = (x >> 7) & 1
            return S0 + (((v << 1) + vx) as Reg)
        }
        ARG_CONST => {
            let v = x & ((1 << 8) - 1)
            let rot = ((x >> 8) & ((1 << 4) - 1)) * 2
            if rot > 0 and v & 3 == 0 {
                return ImmAlt { val: v as uint8, rot: rot as uint8 }
            }
            if rot >= 24 and ((v << (32 - rot)) & 0xFF) >> (32 - rot) == v {
                return ImmAlt { val: v as uint8, rot: rot as uint8 }
            }
            return ((v >> rot) | (v << (32 - rot))) as Imm
        }
        ARG_ENDIAN => {
            return ((x >> 9) & 1) as Endian
        }
        ARG_FBITS => {
            return ((16 << ((x >> 7) & 1)) - (((x & ((1 << 4) - 1)) << 1) | ((x >> 5) & 1))) as Imm
        }
        ARG_FP_0 => {
            return 0 as Imm
        }
        ARG_IMM24 => {
            return (x & ((1 << 24) - 1)) as Imm
        }
        ARG_IMM5 => {
            return ((x >> 7) & ((1 << 5) - 1)) as Imm
        }
        ARG_IMM5_32 => {
            x = (x >> 7) & ((1 << 5) - 1)
            if x == 0 {
                x = 32
            }
            return x as Imm
        }
        ARG_IMM5_NZ => {
            x = (x >> 7) & ((1 << 5) - 1)
            if x == 0 {
                return nil
            }
            return x as Imm
        }
        ARG_IMM_4AT16_12AT0 => {
            return ((((x >> 16) & ((1 << 4) - 1)) << 12) | (x & ((1 << 12) - 1))) as Imm
        }
        ARG_IMM_12AT8_4AT0 => {
            return ((((x >> 8) & ((1 << 12) - 1)) << 4) | (x & ((1 << 4) - 1))) as Imm
        }
        ARG_IMM_VFP => {
            x = (((x >> 16) & ((1 << 4) - 1)) << 4) | (x & ((1 << 4) - 1))
            return x as Imm
        }
        ARG_LABEL24 => {
            let imm = (x & ((1 << 24) - 1)) << 2
            return (((imm << 6) as int32) >> 6) as PCRel
        }
        ARG_LABEL24_H => {
            let h = (x >> 24) & 1
            let imm = ((x & ((1 << 24) - 1)) << 2) | (h << 1)
            return (((imm << 6) as int32) >> 6) as PCRel
        }
        ARG_LABEL_M_12 => {
            let d = (x & ((1 << 12) - 1)) as int32
            return Mem { base: PC, mode: ADDR_OFFSET, offset: (-d) as int16 }
        }
        ARG_LABEL_P_12 => {
            let d = (x & ((1 << 12) - 1)) as int32
            return Mem { base: PC, mode: ADDR_OFFSET, offset: d as int16 }
        }
        ARG_LABEL_PM_12 => {
            let mutable d = (x & ((1 << 12) - 1)) as int32
            let u = (x >> 23) & 1
            if u == 0 {
                d = -d
            }
            return Mem { base: PC, mode: ADDR_OFFSET, offset: d as int16 }
        }
        ARG_LABEL_PM_4_4 => {
            let mutable d = ((((x >> 8) & ((1 << 4) - 1)) << 4) | (x & ((1 << 4) - 1))) as int32
            let u = (x >> 23) & 1
            if u == 0 {
                d = -d
            }
            return d as PCRel
        }
        ARG_LSB_WIDTH => {
            let lsb = (x >> 7) & ((1 << 5) - 1)
            let msb = (x >> 16) & ((1 << 5) - 1)
            if msb < lsb or msb >= 32 {
                return nil
            }
            return (msb + 1 - lsb) as Imm
        }
        ARG_MEM_R => {
            let rn = ((x >> 16) & ((1 << 4) - 1)) as Reg
            return Mem { base: rn, mode: ADDR_OFFSET }
        }
        ARG_MEM_R_PM_R_POSTINDEX => {
            return decode_arg(ARG_MEM_R_PM_R_SHIFT_IMM_W, x & ~(((((1 << 7) - 1) << 5) | (1 << 24) | (1 << 21)) as uint32))
        }
        ARG_MEM_R_PM_R_W => {
            return decode_arg(ARG_MEM_R_PM_R_SHIFT_IMM_W, x & ~((((1 << 7) - 1) << 5) as uint32))
        }
        ARG_MEM_R_PM_R_SHIFT_IMM_OFFSET => {
            return decode_arg(ARG_MEM_R_PM_R_SHIFT_IMM_W, (x & ~((1 << 21) as uint32)) | (1 << 24))
        }
        ARG_MEM_R_PM_R_SHIFT_IMM_POSTINDEX => {
            return decode_arg(ARG_MEM_R_PM_R_SHIFT_IMM_W, x & ~(((1 << 24) | (1 << 21)) as uint32))
        }
        ARG_MEM_R_PM_R_SHIFT_IMM_W => {
            let rn = ((x >> 16) & ((1 << 4) - 1)) as Reg
            let rm = (x & ((1 << 4) - 1)) as Reg
            let (typ, count) = decode_shift(x)
            let u = (x >> 23) & 1
            let w = (x >> 21) & 1
            let p = (x >> 24) & 1
            if p == 0 and w == 1 {
                return nil
            }
            let mutable sign = (+1) as int8
            if u == 0 {
                sign = -1
            }
            let mode = (((p << 1) as uint8) | ((w ^ 1) as uint8)) as AddrMode
            return Mem { base: rn, mode: mode, sign: sign, index: rm, shift: typ, count: count }
        }
        ARG_MEM_R_PM_IMM12_OFFSET => {
            return decode_arg(ARG_MEM_R_PM_IMM12_W, (x & ~((1 << 21) as uint32)) | (1 << 24))
        }
        ARG_MEM_R_PM_IMM12_POSTINDEX => {
            return decode_arg(ARG_MEM_R_PM_IMM12_W, x & ~(((1 << 24) | (1 << 21)) as uint32))
        }
        ARG_MEM_R_PM_IMM12_W => {
            let rn = ((x >> 16) & ((1 << 4) - 1)) as Reg
            let u = (x >> 23) & 1
            let w = (x >> 21) & 1
            let p = (x >> 24) & 1
            if p == 0 and w == 1 {
                return nil
            }
            let mutable sign = (+1) as int8
            if u == 0 {
                sign = -1
            }
            let imm = (x & ((1 << 12) - 1)) as int16
            let mode = (((p << 1) as uint8) | ((w ^ 1) as uint8)) as AddrMode
            return Mem { base: rn, mode: mode, offset: (sign as int16) * imm }
        }
        ARG_MEM_R_PM_IMM8_POSTINDEX => {
            return decode_arg(ARG_MEM_R_PM_IMM8_W, x & ~(((1 << 24) | (1 << 21)) as uint32))
        }
        ARG_MEM_R_PM_IMM8_W => {
            let rn = ((x >> 16) & ((1 << 4) - 1)) as Reg
            let u = (x >> 23) & 1
            let w = (x >> 21) & 1
            let p = (x >> 24) & 1
            if p == 0 and w == 1 {
                return nil
            }
            let mutable sign = (+1) as int8
            if u == 0 {
                sign = -1
            }
            let imm = ((((x >> 8) & ((1 << 4) - 1)) << 4) | (x & ((1 << 4) - 1))) as int16
            let mode = (((p << 1) as uint8) | ((w ^ 1) as uint8)) as AddrMode
            return Mem { base: rn, mode: mode, offset: (sign as int16) * imm }
        }
        ARG_MEM_R_PM_IMM8AT0_OFFSET => {
            let rn = ((x >> 16) & ((1 << 4) - 1)) as Reg
            let u = (x >> 23) & 1
            let mutable sign = (+1) as int8
            if u == 0 {
                sign = -1
            }
            let imm = ((x & ((1 << 8) - 1)) as int16) << 2
            return Mem { base: rn, mode: ADDR_OFFSET, offset: (sign as int16) * imm }
        }
        ARG_OPTION => {
            return (x & ((1 << 4) - 1)) as Imm
        }
        ARG_REGISTERS => {
            return (x & ((1 << 16) - 1)) as RegList
        }
        ARG_REGISTERS2 => {
            x &= (1 << 16) - 1
            let mutable n = 0
            {
                let mutable i = 0
                while i < 16 {
                    if (x >> (i as uint)) & 1 != 0 {
                        n += 1
                    }
                    i += 1
                }
            }
            if n < 2 {
                return nil
            }
            return x as RegList
        }
        ARG_REGISTERS1 => {
            let rt = (x >> 12) & ((1 << 4) - 1)
            return (1 << rt) as RegList
        }
        ARG_SATIMM4 => {
            return ((x >> 16) & ((1 << 4) - 1)) as Imm
        }
        ARG_SATIMM5 => {
            return ((x >> 16) & ((1 << 5) - 1)) as Imm
        }
        ARG_SATIMM4M1 => {
            return (((x >> 16) & ((1 << 4) - 1)) + 1) as Imm
        }
        ARG_SATIMM5M1 => {
            return (((x >> 16) & ((1 << 5) - 1)) + 1) as Imm
        }
        ARG_WIDTHM1 => {
            return (((x >> 16) & ((1 << 5) - 1)) + 1) as Imm
        }
        _ => {
            return nil
        }
    }
}

// decode_shift decodes the shift-by-immediate encoded in x.
function decode_shift(x: uint32) -> (Shift, uint8) {
    let mutable count = (x >> 7) & ((1 << 5) - 1)
    let mutable typ = ((x >> 5) & ((1 << 2) - 1)) as Shift
    when typ is {
        SHIFT_RIGHT | SHIFT_RIGHT_SIGNED => {
            if count == 0 {
                count = 32
            }
        }
        ROTATE_RIGHT => {
            if count == 0 {
                typ = ROTATE_RIGHT_EXT
                count = 1
            }
        }
    }
    return (typ, count as uint8)
}
