// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/internal/asmgen/arch.go
module asmgen

import fmt
import strings

// An Arch defines how to generate assembly for a specific architecture.
export struct Arch {
    export name: string,
    export build: string,
    export word_bits: integer,
    export word_bytes: integer,
    export carry_safe_loop: boolean,
    regs: [string],
    reg0: string,
    reg_carry: string,
    reg_alt_carry: string,
    reg_tmp: string,
    reg_shift: boolean,
    setup: (&Func) -> unit,
    hint: (&Asm, Hint) -> string,
    op3: (string) -> boolean,
    mem_ok: boolean,
    max_columns: integer,
    mov: string,
    add: string,
    adds: string,
    adc: string,
    adcs: string,
    sub: string,
    subs: string,
    sbc: string,
    sbcs: string,
    mul: string,
    mulhi: string,
    lsh: string,
    lshd: string,
    rsh: string,
    rshd: string,
    and: string,
    or: string,
    xor: string,
    neg: string,
    rsb: string,
    sltu: string,
    sgtu: string,
    lea: string,
    add_f: (&Asm, Reg, Reg, Reg, Carry) -> boolean,
    sub_f: (&Asm, Reg, Reg, Reg, Carry) -> boolean,
    mul_wide_f: (&Asm, Reg, Reg, Reg, Reg) -> unit,
    add_words: string,
    sub_carry_is_borrow: boolean,
    jmp_zero: string,
    jmp_non_zero: string,
    loop_top: string,
    loop_bottom: string,
    loop_bottom_neg: string,
    mem_index: (&Asm, integer, Reg, RegPtr) -> Reg,
    load_inc_n: (&Asm, RegPtr, [Reg]) -> unit,
    load_dec_n: (&Asm, RegPtr, [Reg]) -> unit,
    store_inc_n: (&Asm, RegPtr, [Reg]) -> unit,
    store_dec_n: (&Asm, RegPtr, [Reg]) -> unit,
    options: {Option: (&Asm, string) -> unit},
}

// Arch.has_shift_wide reports whether the Arch has working LshWide/RshWide instructions.
// If not, calling them will panic.
export function (a: &Arch).has_shift_wide() -> boolean {
    return a.lshd != ""
}

// A Hint is a hint about what a register will be used for,
// so that an appropriate one can be selected.
export type Hint = uint

export const HINT_NONE: Hint = 0

export const HINT_SHIFT_COUNT: Hint = 1

export const HINT_MUL_SRC: Hint = 2

export const HINT_MUL_HI: Hint = 3

export const HINT_MEM_OK: Hint = 4

export const HINT_CARRY: Hint = 5

export const HINT_ALT_CARRY: Hint = 6

// A Reg is an allocated register or other assembly operand.
// (For example, a constant might have name "$123"
// and a memory reference might have name "0(R8)".)
export struct Reg {
    name: string,
}

// Reg.is_imm reports whether r is an immediate value.
export function (r: Reg).is_imm() -> boolean {
    return strings::has_prefix(r.name, "$")
}

// Reg.is_mem reports whether r is a memory value.
export function (r: Reg).is_mem() -> boolean {
    return strings::has_suffix(r.name, ")")
}

// Reg.string returns the assembly syntax for r.
export function (r: Reg).string() -> string {
    return r.name
}

// Reg.valid reports whether is valid, meaning r is not the zero value of Reg (a register with no name).
export function (r: Reg).valid() -> boolean {
    return r.name != ""
}

// A RegPtr is like a Reg but expected to hold a pointer.
// The separate Go type helps keeps pointers and scalars separate and avoid mistakes;
// it is okay to convert to Reg as needed to use specific routines.
export struct RegPtr {
    name: string,
}

// RegPtr.string returns the assembly syntax for r.
export function (r: RegPtr).string() -> string {
    return r.name
}

// RegPtr.valid reports whether is valid, meaning r is not the zero value of RegPtr (a register with no name).
export function (r: RegPtr).valid() -> boolean {
    return r.name != ""
}

// RegPtr.mem returns a memory reference to off bytes from the pointer r.
function (r: &RegPtr).mem(off: integer) -> Reg {
    return Reg { name: fmt::sprintf("%d(%s)", off, r) }
}

// A Carry is a flag field explaining how an instruction sets and uses the carry flags.
// Different operations expect different sets of bits.
// Add and Sub expect: UseCarry or 0, SetCarry, KeepCarry, or SmashCarry; and AltCarry or 0.
// ClearCarry, SaveCarry, and ConvertCarry expect: AddCarry or SubCarry; and AltCarry or 0.
export type Carry = uint

export const SET_CARRY: Carry = 1

export const USE_CARRY: Carry = 2

export const KEEP_CARRY: Carry = 4

export const SMASH_CARRY: Carry = 8

export const ALT_CARRY: Carry = 16

export const ADD_CARRY: Carry = 32

export const SUB_CARRY: Carry = 64

// An Option denotes an optional CPU feature that can be tested at runtime.
export type Option = integer

// OPTION_ALT_CARRY checks whether there is an add instruction
// that uses a secondary carry flag, so that two different sums
// can be accumulated in parallel with independent carry flags.
// Some architectures (MIPS, Loong64, RISC-V) provide this
// functionality natively, indicated by asm.Carry().Valid() being true.
export const OPTION_ALT_CARRY: Option = 1
