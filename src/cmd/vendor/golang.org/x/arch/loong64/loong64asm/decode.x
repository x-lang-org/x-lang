// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/arch/loong64/loong64asm/decode.go
module loong64asm

import encoding.binary
import fmt

type InstArgs = [InstArg; 5]

// An instFormat describes the format of an instruction encoding.
struct InstFormat {
    mask: uint32,
    value: uint32,
    op: Op,
    args: InstArgs,
}

let err_short = fmt::errorf("truncated instruction")

let err_unknown = fmt::errorf("unknown instruction")

let mutable decoder_cover: [boolean] = nil

function init() {
    decoder_cover = ([boolean])::with_length(inst_formats.length())
}

// decode decodes the 4 bytes in src as a single instruction.
export function decode(src: [byte]) -> (Inst, Error) {
    let mutable inst = Inst {}
    if src.length() < 4 {
        return (Inst {}, err_short)
    }
    let x = binary::little_endian.uint32(src)
    label 'search:
    for i in 0..<inst_formats.length() {
        let f = &inst_formats[i]
        if x & f.mask != f.value {
            continue
        }
        let mutable args: Args = Args::zero()
        for (j, aop) in f.args {
            if aop == 0 {
                break
            }
            let arg = decode_arg(aop, x, i)
            if arg == nil {
                continue 'search
            }
            args[j] = arg
        }
        decoder_cover[i] = true
        inst = Inst { op: f.op, args: args, enc: x }
        return (inst, nil)
    }
    return (Inst {}, err_unknown)
}

// decode_arg decodes the arg described by aop from the instruction bits x.
// It returns nil if x cannot be decoded according to aop.
function decode_arg(aop: InstArg, x: uint32, index: integer) -> Arg {
    when aop is {
        ARG_FD => {
            return F0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_FJ => {
            return F0 + (((x >> 5) & ((1 << 5) - 1)) as Reg)
        }
        ARG_FK => {
            return F0 + (((x >> 10) & ((1 << 5) - 1)) as Reg)
        }
        ARG_FA => {
            return F0 + (((x >> 15) & ((1 << 5) - 1)) as Reg)
        }
        ARG_RD => {
            return R0 + ((x & ((1 << 5) - 1)) as Reg)
        }
        ARG_RJ => {
            return R0 + (((x >> 5) & ((1 << 5) - 1)) as Reg)
        }
        ARG_RK => {
            return R0 + (((x >> 10) & ((1 << 5) - 1)) as Reg)
        }
        ARG_FCSR_4_0 => {
            return FCSR0 + ((x & ((1 << 5) - 1)) as Fcsr)
        }
        ARG_FCSR_9_5 => {
            return FCSR0 + (((x >> 5) & ((1 << 5) - 1)) as Fcsr)
        }
        ARG_CD => {
            return FCC0 + ((x & ((1 << 3) - 1)) as Fcc)
        }
        ARG_CJ => {
            return FCC0 + (((x >> 5) & ((1 << 3) - 1)) as Fcc)
        }
        ARG_CA => {
            return FCC0 + (((x >> 15) & ((1 << 3) - 1)) as Fcc)
        }
        ARG_OP_4_0 => {
            let tmp = x & ((1 << 5) - 1)
            return Uimm { imm: tmp, decimal: false }
        }
        ARG_CSR_23_10 => {
            let tmp = (x >> 10) & ((1 << 14) - 1)
            return Uimm { imm: tmp, decimal: false }
        }
        ARG_SA2_16_15 => {
            let f = &inst_formats[index]
            let tmp = ((x >> 15) & ((1 << 2) - 1)) as SaSimm
            if f.op == ALSL_D or f.op == ALSL_W or f.op == ALSL_WU {
                return tmp + 1
            } else {
                return tmp + 0
            }
        }
        ARG_SA3_17_15 => {
            return ((x >> 15) & ((1 << 3) - 1)) as SaSimm
        }
        ARG_CODE_4_0 => {
            return (x & ((1 << 5) - 1)) as CodeSimm
        }
        ARG_CODE_14_0 => {
            return (x & ((1 << 15) - 1)) as CodeSimm
        }
        ARG_UI5_14_10 => {
            let tmp = (x >> 10) & ((1 << 5) - 1)
            return Uimm { imm: tmp, decimal: false }
        }
        ARG_UI6_15_10 => {
            let tmp = (x >> 10) & ((1 << 6) - 1)
            return Uimm { imm: tmp, decimal: false }
        }
        ARG_UI12_21_10 => {
            let tmp = (x >> 10) & ((1 << 12) - 1) & 0xfff
            return Uimm { imm: tmp, decimal: false }
        }
        ARG_LSBW => {
            let tmp = (x >> 10) & ((1 << 5) - 1)
            return Uimm { imm: tmp, decimal: false }
        }
        ARG_MSBW => {
            let tmp = (x >> 16) & ((1 << 5) - 1)
            return Uimm { imm: tmp, decimal: false }
        }
        ARG_LSBD => {
            let tmp = (x >> 10) & ((1 << 6) - 1)
            return Uimm { imm: tmp, decimal: false }
        }
        ARG_MSBD => {
            let tmp = (x >> 16) & ((1 << 6) - 1)
            return Uimm { imm: tmp, decimal: false }
        }
        ARG_HINT_4_0 => {
            let tmp = x & ((1 << 5) - 1)
            return Uimm { imm: tmp, decimal: false }
        }
        ARG_HINT_14_0 => {
            let tmp = x & ((1 << 15) - 1)
            return Uimm { imm: tmp, decimal: false }
        }
        ARG_LEVEL_14_0 => {
            let tmp = x & ((1 << 15) - 1)
            return Uimm { imm: tmp, decimal: false }
        }
        ARG_LEVEL_17_10 => {
            let tmp = (x >> 10) & ((1 << 8) - 1)
            return Uimm { imm: tmp, decimal: false }
        }
        ARG_SEQ_17_10 => {
            let tmp = (x >> 10) & ((1 << 8) - 1)
            return Uimm { imm: tmp, decimal: false }
        }
        ARG_SI12_21_10 => {
            let mutable tmp: int16 = 0
            if x & 0x200000 == 0x200000 {
                tmp = (((x >> 10) & ((1 << 12) - 1)) | 0xf000) as int16
            } else {
                tmp = (((x >> 10) & ((1 << 12) - 1)) | 0x0000) as int16
            }
            return Simm16 { imm: tmp, width: 12 }
        }
        ARG_SI14_23_10 => {
            let mutable tmp: int32 = 0
            if x & 0x800000 == 0x800000 {
                tmp = ((((x >> 10) & ((1 << 14) - 1)) << 2) | 0xffff0000) as int32
            } else {
                tmp = ((((x >> 10) & ((1 << 14) - 1)) << 2) | 0x00000000) as int32
            }
            return Simm32 { imm: tmp, width: 14 }
        }
        ARG_SI16_25_10 => {
            let mutable tmp: int32 = 0
            if x & 0x2000000 == 0x2000000 {
                tmp = (((x >> 10) & ((1 << 16) - 1)) | 0xffff0000) as int32
            } else {
                tmp = (((x >> 10) & ((1 << 16) - 1)) | 0x00000000) as int32
            }
            return Simm32 { imm: tmp, width: 16 }
        }
        ARG_SI20_24_5 => {
            let mutable tmp: int32 = 0
            if x & 0x1000000 == 0x1000000 {
                tmp = (((x >> 5) & ((1 << 20) - 1)) | 0xfff00000) as int32
            } else {
                tmp = (((x >> 5) & ((1 << 20) - 1)) | 0x00000000) as int32
            }
            return Simm32 { imm: tmp, width: 20 }
        }
        ARG_OFFSET_20_0 => {
            let mutable tmp: int32 = 0
            if x & 0x10 == 0x10 {
                tmp = (((((x << 16) | ((x >> 10) & ((1 << 16) - 1))) & ((1 << 21) - 1)) << 2) | 0xff800000) as int32
            } else {
                tmp = ((((x << 16) | ((x >> 10) & ((1 << 16) - 1))) & ((1 << 21) - 1)) << 2) as int32
            }
            return OffsetSimm { imm: tmp, width: 21 }
        }
        ARG_OFFSET_15_0 => {
            let mutable tmp: int32 = 0
            if x & 0x2000000 == 0x2000000 {
                tmp = ((((x >> 10) & ((1 << 16) - 1)) << 2) | 0xfffc0000) as int32
            } else {
                tmp = ((((x >> 10) & ((1 << 16) - 1)) << 2) | 0x00000000) as int32
            }
            return OffsetSimm { imm: tmp, width: 16 }
        }
        ARG_OFFSET_25_0 => {
            let mutable tmp: int32 = 0
            if x & 0x200 == 0x200 {
                tmp = (((((x << 16) | ((x >> 10) & ((1 << 16) - 1))) & ((1 << 26) - 1)) << 2) | 0xf0000000) as int32
            } else {
                tmp = (((((x << 16) | ((x >> 10) & ((1 << 16) - 1))) & ((1 << 26) - 1)) << 2) | 0x00000000) as int32
            }
            return OffsetSimm { imm: tmp, width: 26 }
        }
        _ => {
            return nil
        }
    }
}
