// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/arch/loong64/loong64asm/inst.go
module loong64asm

import fmt
import strings

// An Inst is a single instruction.
export struct Inst {
    export op: Op,
    export enc: uint32,
    export args: Args,
}

export function (i: Inst).string() -> string {
    let mutable op: string = i.op.string()
    let mutable args: [string] = nil
    for arg in i.args {
        if arg == nil {
            break
        }
        args = args.appending(arg.string())
    }
    when i.op is {
        OR => {
            if assert_as<Reg>(i.args[2]) == R0 {
                op = "move"
                args = args[0..<2]
            }
        }
        ANDI => {
            if assert_as<Reg>(i.args[0]) == R0 and assert_as<Reg>(i.args[1]) == R0 {
                return "nop"
            }
        }
        JIRL => {
            if assert_as<Reg>(i.args[0]) == R0 and assert_as<Reg>(i.args[1]) == R1 and (assert_as<OffsetSimm>(i.args[2])).imm == 0 {
                return "ret"
            } else if assert_as<Reg>(i.args[0]) == R0 and (assert_as<OffsetSimm>(i.args[2])).imm == 0 {
                return "jr " + args[1]
            }
        }
        BLT => {
            if assert_as<Reg>(i.args[0]) == R0 {
                op = "bgtz"
                args = args[1..]
            } else if assert_as<Reg>(i.args[1]) == R0 {
                op = "bltz"
                args = args[..<1].extend(args[2..])
            }
        }
        BGE => {
            if assert_as<Reg>(i.args[0]) == R0 {
                op = "blez"
                args = args[1..]
            } else if assert_as<Reg>(i.args[1]) == R0 {
                op = "bgez"
                args = args[..<1].extend(args[2..])
            }
        }
    }
    if args.length() == 0 {
        return op
    } else {
        return op + " " + strings::join(args, ", ")
    }
}

// An Op is an Loong64 opcode.
export type Op = uint16

// NOTE: The actual Op values are defined in tables.go.
// They are chosen to simplify instruction decoding and
// are not a dense packing from 0 to N, although the
// density is high, probably at least 90%.
export function (op: Op).string() -> string {
    if op >= opstr.length() as Op or opstr[op] == "" {
        return fmt::sprintf("Op(%d)", op as integer)
    }
    return opstr[op]
}

// An Args holds the instruction arguments.
// If an instruction has fewer than 5 arguments,
// the final elements in the array are nil.
export type Args = [Arg; 5]

// An Arg is a single instruction argument
export interface Arg {
    function string() -> string
}

// A Reg is a single register.
// The zero value denotes R0, not the absence of a register.
export type Reg = uint16

// General-purpose register
export const R0: Reg = 0

export const R1: Reg = 1

export const R2: Reg = 2

export const R3: Reg = 3

export const R4: Reg = 4

export const R5: Reg = 5

export const R6: Reg = 6

export const R7: Reg = 7

export const R8: Reg = 8

export const R9: Reg = 9

export const R10: Reg = 10

export const R11: Reg = 11

export const R12: Reg = 12

export const R13: Reg = 13

export const R14: Reg = 14

export const R15: Reg = 15

export const R16: Reg = 16

export const R17: Reg = 17

export const R18: Reg = 18

export const R19: Reg = 19

export const R20: Reg = 20

export const R21: Reg = 21

export const R22: Reg = 22

export const R23: Reg = 23

export const R24: Reg = 24

export const R25: Reg = 25

export const R26: Reg = 26

export const R27: Reg = 27

export const R28: Reg = 28

export const R29: Reg = 29

export const R30: Reg = 30

export const R31: Reg = 31

// Float point register
export const F0: Reg = 32

export const F1: Reg = 33

export const F2: Reg = 34

export const F3: Reg = 35

export const F4: Reg = 36

export const F5: Reg = 37

export const F6: Reg = 38

export const F7: Reg = 39

export const F8: Reg = 40

export const F9: Reg = 41

export const F10: Reg = 42

export const F11: Reg = 43

export const F12: Reg = 44

export const F13: Reg = 45

export const F14: Reg = 46

export const F15: Reg = 47

export const F16: Reg = 48

export const F17: Reg = 49

export const F18: Reg = 50

export const F19: Reg = 51

export const F20: Reg = 52

export const F21: Reg = 53

export const F22: Reg = 54

export const F23: Reg = 55

export const F24: Reg = 56

export const F25: Reg = 57

export const F26: Reg = 58

export const F27: Reg = 59

export const F28: Reg = 60

export const F29: Reg = 61

export const F30: Reg = 62

export const F31: Reg = 63

export function (r: Reg).string() -> string {
    when {
        r == R0 => {
            return "$zero"
        }
        r == R1 => {
            return "$ra"
        }
        r == R2 => {
            return "$tp"
        }
        r == R3 => {
            return "$sp"
        }
        r >= R4 and r <= R11 => {
            return fmt::sprintf("$a%d", (r - R4) as integer)
        }
        r >= R12 and r <= R20 => {
            return fmt::sprintf("$t%d", (r - R12) as integer)
        }
        r == R21 => {
            return "$r21"
        }
        r == R22 => {
            return "$fp"
        }
        r >= R23 and r <= R31 => {
            return fmt::sprintf("$s%d", (r - R23) as integer)
        }
        r >= F0 and r <= F7 => {
            return fmt::sprintf("$fa%d", (r - F0) as integer)
        }
        r >= F8 and r <= F23 => {
            return fmt::sprintf("$ft%d", (r - F8) as integer)
        }
        r >= F24 and r <= F31 => {
            return fmt::sprintf("$fs%d", (r - F24) as integer)
        }
        _ => {
            return fmt::sprintf("Unknown(%d)", r as integer)
        }
    }
}

// float control status register
export type Fcsr = uint8

export const FCSR0: Fcsr = 0

export const FCSR1: Fcsr = 1

export const FCSR2: Fcsr = 2

export const FCSR3: Fcsr = 3

export function (f: Fcsr).string() -> string {
    return fmt::sprintf("$fcsr%d", f as uint8)
}

// float condition flags register
export type Fcc = uint8

export const FCC0: Fcc = 0

export const FCC1: Fcc = 1

export const FCC2: Fcc = 2

export const FCC3: Fcc = 3

export const FCC4: Fcc = 4

export const FCC5: Fcc = 5

export const FCC6: Fcc = 6

export const FCC7: Fcc = 7

export function (f: Fcc).string() -> string {
    return fmt::sprintf("$fcc%d", f as uint8)
}

// An Imm is an integer constant.
export struct Uimm {
    export imm: uint32,
    export decimal: boolean,
}

export function (i: Uimm).string() -> string {
    if i.decimal == true {
        return fmt::sprintf("%d", i.imm)
    } else {
        return fmt::sprintf("%#x", i.imm)
    }
}

export struct Simm16 {
    export imm: int16,
    export width: uint8,
}

export function (si: Simm16).string() -> string {
    return fmt::sprintf("%d", si.imm as int32)
}

export struct Simm32 {
    export imm: int32,
    export width: uint8,
}

export function (si: Simm32).string() -> string {
    return fmt::sprintf("%d", si.imm as int32)
}

export struct OffsetSimm {
    export imm: int32,
    export width: uint8,
}

export function (o: OffsetSimm).string() -> string {
    return fmt::sprintf("%d", o.imm as int32)
}

export type SaSimm = int16

export function (s: SaSimm).string() -> string {
    return fmt::sprintf("%#x", s as integer)
}

export type CodeSimm = int16

export function (c: CodeSimm).string() -> string {
    return fmt::sprintf("%#x", c as integer)
}
