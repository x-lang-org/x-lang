// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/x86/evex.go
module x86

import cmd.internal.obj
import errors
import fmt
import strings

// EvexBits stores EVEX prefix info that is used during instruction encoding.
struct EvexBits {
    b1: byte,
    b2: byte,
    opcode: byte,
}

// new_evex_bits creates evexBits object from enc bytes at z position.
function new_evex_bits(z: integer, enc: &OpBytes) -> EvexBits {
    return EvexBits { b1: enc[z + 0], b2: enc[z + 1], opcode: enc[z + 2] }
}

// EvexBits.p returns EVEX.pp value.
export function (evex: EvexBits).p() -> byte {
    return (evex.b1 & EVEX_P) >> 0
}

// EvexBits.l returns EVEX.L'L value.
export function (evex: EvexBits).l() -> byte {
    return (evex.b1 & EVEX_L) >> 2
}

// EvexBits.m returns EVEX.mm value.
export function (evex: EvexBits).m() -> byte {
    return (evex.b1 & EVEX_M) >> 4
}

// EvexBits.w returns EVEX.W value.
export function (evex: EvexBits).w() -> byte {
    return (evex.b1 & EVEX_W) >> 7
}

// EvexBits.broadcast_enabled reports whether BCST suffix is permitted.
export function (evex: EvexBits).broadcast_enabled() -> boolean {
    return evex.b2 & EVEX_BCST != 0
}

// EvexBits.zeroing_enabled reports whether Z suffix is permitted.
export function (evex: EvexBits).zeroing_enabled() -> boolean {
    return (evex.b2 & EVEX_ZEROING) >> 2 != 0
}

// EvexBits.rounding_enabled reports whether RN_SAE, RZ_SAE, RD_SAE and RU_SAE suffixes
// are permitted.
export function (evex: EvexBits).rounding_enabled() -> boolean {
    return (evex.b2 & EVEX_ROUNDING) >> 1 != 0
}

// EvexBits.sae_enabled reports whether SAE suffix is permitted.
export function (evex: EvexBits).sae_enabled() -> boolean {
    return (evex.b2 & EVEX_SAE) >> 0 != 0
}

// EvexBits.disp_multiplier returns displacement multiplier that is calculated
// based on tuple type, EVEX.W and input size.
// If embedded broadcast is used, bcst should be true.
export function (evex: EvexBits).disp_multiplier(bcst: boolean) -> int32 {
    if bcst {
        when evex.b2 & EVEX_BCST is {
            EVEX_BCST_N4 => {
                return 4
            }
            EVEX_BCST_N8 => {
                return 8
            }
        }
        return 1
    }
    when evex.b2 & EVEX_N is {
        EVEX_N1 => {
            return 1
        }
        EVEX_N2 => {
            return 2
        }
        EVEX_N4 => {
            return 4
        }
        EVEX_N8 => {
            return 8
        }
        EVEX_N16 => {
            return 16
        }
        EVEX_N32 => {
            return 32
        }
        EVEX_N64 => {
            return 64
        }
        EVEX_N128 => {
            return 128
        }
    }
    return 1
}

const EVEX_W = 0x80

const EVEX_WIG = 0 << 7

const EVEX_W0 = 0 << 7

const EVEX_W1 = 1 << 7

const EVEX_M = 0x30

const EVEX0_F = 1 << 4

const EVEX0_F38 = 2 << 4

const EVEX0_F3_A = 3 << 4

const EVEX_L = 0x0C

const EVEX_LIG = 0 << 2

const EVEX128 = 0 << 2

const EVEX256 = 1 << 2

const EVEX512 = 2 << 2

const EVEX_P = 0x03

const EVEX66 = 1 << 0

const EVEX_F3 = 2 << 0

const EVEX_F2 = 3 << 0

// Precalculated Disp8 N value.
// N acts like a multiplier for 8bit displacement.
// Note that some N are not used, but their bits are reserved.
const EVEX_N = 0xE0

const EVEX_N1 = 0 << 5

const EVEX_N2 = 1 << 5

const EVEX_N4 = 2 << 5

const EVEX_N8 = 3 << 5

const EVEX_N16 = 4 << 5

const EVEX_N32 = 5 << 5

const EVEX_N64 = 6 << 5

const EVEX_N128 = 7 << 5

// Disp8 for broadcasts.
const EVEX_BCST = 0x18

const EVEX_BCST_N4 = 1 << 3

const EVEX_BCST_N8 = 2 << 3

// Flags that permit certain AVX512 features.
// It's semantically illegal to combine evexZeroing and evexSae.
const EVEX_ZEROING = 0x4

const EVEX_ZEROING_ENABLED = 1 << 2

const EVEX_ROUNDING = 0x2

const EVEX_ROUNDING_ENABLED = 1 << 1

const EVEX_SAE = 0x1

const EVEX_SAE_ENABLED = 1 << 0

// compressed_disp8 calculates EVEX compressed displacement, if applicable.
function compressed_disp8(disp: int32, elem_size: int32) -> (byte, boolean) {
    if disp % elem_size == 0 {
        let v = disp / elem_size
        if v >= -128 and v <= 127 {
            return (v as byte, true)
        }
    }
    return (0, false)
}

// evex_zcase reports whether given Z-case belongs to EVEX group.
function evex_zcase(zcase: uint8) -> boolean {
    return zcase > ZEVEX_FIRST and zcase < ZEVEX_LAST
}

// EvexSuffix carries instruction EVEX suffix set flags.
// Examples:
// "RU_SAE.Z" => {rounding: 3, zeroing: true}
// "Z" => {zeroing: true}
// "BCST" => {broadcast: true}
// "SAE.Z" => {sae: true, zeroing: true}
struct EvexSuffix {
    rounding: byte,
    sae: boolean,
    zeroing: boolean,
    broadcast: boolean,
}

const RC_RNSAE = 0

const RC_RDSAE = 1

const RC_RUSAE = 2

const RC_RZSAE = 3

const RC_UNSET = 4

// new_evex_suffix returns proper zero value for evexSuffix.
function new_evex_suffix() -> EvexSuffix {
    return EvexSuffix { rounding: RC_UNSET }
}

// evex_suffix_map maps obj.X86suffix to its decoded version.
// Filled during init().
let mutable evex_suffix_map: [EvexSuffix; 255] = ([EvexSuffix; 255])::zero()

function init() {
    for i in 0..<op_suffix_table.length() {
        let mutable suffix = new_evex_suffix()
        let parts = strings::split(op_suffix_table[i], ".")
        for j in 0..<parts.length() {
            when parts[j] is {
                "Z" => {
                    suffix.zeroing = true
                }
                "BCST" => {
                    suffix.broadcast = true
                }
                "SAE" => {
                    suffix.sae = true
                }
                "RN_SAE" => {
                    suffix.rounding = RC_RNSAE
                }
                "RD_SAE" => {
                    suffix.rounding = RC_RDSAE
                }
                "RU_SAE" => {
                    suffix.rounding = RC_RUSAE
                }
                "RZ_SAE" => {
                    suffix.rounding = RC_RZSAE
                }
            }
        }
        evex_suffix_map[i] = suffix
    }
}

// to_disp8 tries to convert disp to proper 8-bit displacement value.
function to_disp8(disp: int32, p: &obj::Prog, asmbuf: &AsmBuf) -> (byte, boolean) {
    if asmbuf.evexflag {
        let bcst = evex_suffix_map[p.scond].broadcast
        let elem_size = asmbuf.evex.disp_multiplier(bcst)
        return compressed_disp8(disp, elem_size)
    }
    return (disp as byte, disp >= -128 and disp < 128)
}

// encode_register_range packs [reg0-reg1] list into 64-bit value that
// is intended to be stored inside obj.Addr.Offset with TYPE_REGLIST.
export function encode_register_range(reg0: int16, reg1: int16) -> int64 {
    return ((reg0 as int64) << 0) | ((reg1 as int64) << 16) | obj::REG_LIST_X86_LO
}

// decode_register_range unpacks [reg0-reg1] list from 64-bit value created by EncodeRegisterRange.
function decode_register_range(list: int64) -> (integer, integer) {
    return (((list >> 0) & 0xFFFF) as integer, ((list >> 16) & 0xFFFF) as integer)
}

// parse_suffix handles the special suffix for the 386/AMD64.
// Suffix bits are stored into p.Scond.
// Leading "." in cond is ignored.
export function parse_suffix(mutable p: &obj::Prog, mutable cond: string) -> Error {
    cond = strings::trim_prefix(cond, ".")
    let suffix = new_op_suffix(cond)
    if not suffix.is_valid() {
        return infer_suffix_error(cond)
    }
    p.scond = suffix as uint8
    return nil
}

// infer_suffix_error returns non-nil error that describes what could be
// the cause of suffix parse failure.
// At the point this function is executed there is already assembly error,
// so we can burn some clocks to construct good error message.
// Reported issues:
// - duplicated suffixes
// - illegal rounding/SAE+broadcast combinations
// - unknown suffixes
// - misplaced suffix (e.g. wrong Z suffix position)
function infer_suffix_error(cond: string) -> Error {
    let mutable suffix_set = ({string: boolean})::new()
    let mutable unknown_set = ({string: boolean})::new()
    let mutable has_bcst = false
    let mutable has_round_sae = false
    let mutable msg: [string] = nil
    let suffixes = strings::split(cond, ".")
    for (i, suffix) in suffixes {
        when suffix is {
            "Z" => {
                if i != suffixes.length() - 1 {
                    msg = msg.appending("Z suffix should be the last")
                }
            }
            "BCST" => {
                has_bcst = true
            }
            "SAE" | "RN_SAE" | "RZ_SAE" | "RD_SAE" | "RU_SAE" => {
                has_round_sae = true
            }
            _ => {
                if not unknown_set[suffix] {
                    msg = msg.appending(fmt::sprintf("unknown suffix %q", suffix))
                }
                unknown_set[suffix] = true
            }
        }
        if suffix_set[suffix] {
            msg = msg.appending(fmt::sprintf("duplicate suffix %q", suffix))
        }
        suffix_set[suffix] = true
    }
    if has_bcst and has_round_sae {
        msg = msg.appending("can't combine rounding/SAE and broadcast")
    }
    if msg.length() == 0 {
        return errors::new("bad suffix combination")
    }
    return errors::new(strings::join(msg, "; "))
}

// op_suffix_table is a complete list of possible opcode suffix combinations.
// It "maps" uint8 suffix bits to their string representation.
// With the exception of first and last elements, order is not important.
let op_suffix_table: [string; 15] = [
    "", "Z", "SAE", "SAE.Z", "RN_SAE", "RZ_SAE", "RD_SAE", "RU_SAE", "RN_SAE.Z", "RZ_SAE.Z",
    "RD_SAE.Z", "RU_SAE.Z", "BCST", "BCST.Z", "<bad suffix>"
]

// OpSuffix represents instruction opcode suffix.
// Compound (multi-part) suffixes expressed with single opSuffix value.
// uint8 type is used to fit obj.Prog.Scond.
type OpSuffix = uint8

// BAD_OP_SUFFIX is used to represent all invalid suffix combinations.
const BAD_OP_SUFFIX = (op_suffix_table.length() - 1) as OpSuffix

// new_op_suffix returns opSuffix object that matches suffixes string.
// If no matching suffix is found, special "invalid" suffix is returned.
// Use IsValid method to check against this case.
function new_op_suffix(suffixes: string) -> OpSuffix {
    for i in 0..<op_suffix_table.length() {
        if op_suffix_table[i] == suffixes {
            return i as OpSuffix
        }
    }
    return BAD_OP_SUFFIX
}

// OpSuffix.is_valid reports whether suffix is valid.
// Empty suffixes are valid.
export function (suffix: OpSuffix).is_valid() -> boolean {
    return suffix != BAD_OP_SUFFIX
}

// OpSuffix.string returns suffix printed representation.
// It matches the string that was used to create suffix with NewX86Suffix()
// for valid suffixes.
// For all invalid suffixes, special marker is returned.
export function (suffix: OpSuffix).string() -> string {
    return op_suffix_table[suffix]
}
