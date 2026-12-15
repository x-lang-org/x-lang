// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package arch defines architecture-specific information and support functions.

// X 0.0.1 — src/cmd/asm/internal/arch/arch.x
module arch

import cmd.internal.obj
import cmd.internal.obj.arm
import cmd.internal.obj.arm64
import cmd.internal.obj.loong64
import cmd.internal.obj.mips
import cmd.internal.obj.ppc64
import cmd.internal.obj.riscv
import cmd.internal.obj.s390x
import cmd.internal.obj.wasm
import cmd.internal.obj.x86
import fmt
import strings
import cmd.internal.sys

export const RFP = -1

export const RSB = -2

export const RSP = -3

export const RPC = -4

// Arch wraps the link architecture object with more architecture-specific information.
export struct Arch {
    export link_arch: &obj::LinkArch,
    export instructions: {string: obj::As},
    export register: {string: int16},
    export register_prefix: {string: boolean},
    export register_number: (string, int16) -> (int16, boolean),
    export is_jump: (string) -> boolean,
}

export function (self_recv: Arch).in_family(xs: sys::ArchFamily...) -> boolean {
    return self_recv.link_arch.arch.in_family(xs...)
}

// nil_register_number is the register number function for architectures
// that do not accept the R(N) notation. It always returns failure.
function nil_register_number(name: string, n: int16) -> (int16, boolean) {
    return (0, false)
}

// set configures the architecture specified by GOARCH and returns its representation.
// It returns nil if GOARCH is not recognized.
export function set(goarch: string, shared: boolean) -> &Arch {
    when goarch is {
        "386" => {
            return arch_x86(&x86::link386)
        }
        "amd64" => {
            return arch_x86(&x86::linkamd64)
        }
        "arm" => {
            return arch_arm()
        }
        "arm64" => {
            return arch_arm64()
        }
        "loong64" => {
            return arch_loong64(&loong64::linkloong64)
        }
        "mips" => {
            return arch_mips(&mips::linkmips)
        }
        "mipsle" => {
            return arch_mips(&mips::linkmipsle)
        }
        "mips64" => {
            return arch_mips64(&mips::linkmips64)
        }
        "mips64le" => {
            return arch_mips64(&mips::linkmips64le)
        }
        "ppc64" => {
            return arch_ppc64(&ppc64::linkppc64)
        }
        "ppc64le" => {
            return arch_ppc64(&ppc64::linkppc64le)
        }
        "riscv64" => {
            return arch_riscv64(shared)
        }
        "s390x" => {
            return arch_s390x()
        }
        "wasm" => {
            return arch_wasm()
        }
    }
    return nil
}

function jump_x86(word: string) -> boolean {
    return word[0] == 'J' or word == "CALL" or strings::has_prefix(word, "LOOP") or word == "XBEGIN"
}

function jump_riscv(word: string) -> boolean {
    when word is {
        "BEQ" | "BEQZ" | "BGE" | "BGEU" | "BGEZ" | "BGT" | "BGTU" | "BGTZ" | "BLE" | "BLEU" | "BLEZ" | "BLT" | "BLTU" | "BLTZ" | "BNE" | "BNEZ" | "CALL" | "CBEQZ" | "CBNEZ" | "CJ" | "CJALR" | "CJR" | "JAL" | "JALR" | "JMP" => {
            return true
        }
    }
    return false
}

function jump_wasm(word: string) -> boolean {
    return word == "JMP" or word == "CALL" or word == "Call" or word == "Br" or word == "BrIf"
}

function arch_x86(link_arch: &obj::LinkArch) -> &Arch {
    let mutable register = ({string: int16})::new()
    for (i, s) in x86::register {
        register[s] = (i + x86::REG_AL) as int16
    }
    register["SB"] = RSB
    register["FP"] = RFP
    register["PC"] = RPC
    if link_arch == &x86::linkamd64 {
        register["g"] = x86::REGG
    }
    let mutable instructions = ({string: obj::As})::new()
    for (i, s) in obj::anames {
        instructions[s] = i as obj::As
    }
    for (i, s) in x86::anames {
        if i as obj::As >= obj::A_ARCHSPECIFIC {
            instructions[s] = (i as obj::As) + obj::A_BASE_AMD64
        }
    }
    instructions["JA"] = x86::AJHI
    instructions["JAE"] = x86::AJCC
    instructions["JB"] = x86::AJCS
    instructions["JBE"] = x86::AJLS
    instructions["JC"] = x86::AJCS
    instructions["JCC"] = x86::AJCC
    instructions["JCS"] = x86::AJCS
    instructions["JE"] = x86::AJEQ
    instructions["JEQ"] = x86::AJEQ
    instructions["JG"] = x86::AJGT
    instructions["JGE"] = x86::AJGE
    instructions["JGT"] = x86::AJGT
    instructions["JHI"] = x86::AJHI
    instructions["JHS"] = x86::AJCC
    instructions["JL"] = x86::AJLT
    instructions["JLE"] = x86::AJLE
    instructions["JLO"] = x86::AJCS
    instructions["JLS"] = x86::AJLS
    instructions["JLT"] = x86::AJLT
    instructions["JMI"] = x86::AJMI
    instructions["JNA"] = x86::AJLS
    instructions["JNAE"] = x86::AJCS
    instructions["JNB"] = x86::AJCC
    instructions["JNBE"] = x86::AJHI
    instructions["JNC"] = x86::AJCC
    instructions["JNE"] = x86::AJNE
    instructions["JNG"] = x86::AJLE
    instructions["JNGE"] = x86::AJLT
    instructions["JNL"] = x86::AJGE
    instructions["JNLE"] = x86::AJGT
    instructions["JNO"] = x86::AJOC
    instructions["JNP"] = x86::AJPC
    instructions["JNS"] = x86::AJPL
    instructions["JNZ"] = x86::AJNE
    instructions["JO"] = x86::AJOS
    instructions["JOC"] = x86::AJOC
    instructions["JOS"] = x86::AJOS
    instructions["JP"] = x86::AJPS
    instructions["JPC"] = x86::AJPC
    instructions["JPE"] = x86::AJPS
    instructions["JPL"] = x86::AJPL
    instructions["JPO"] = x86::AJPC
    instructions["JPS"] = x86::AJPS
    instructions["JS"] = x86::AJMI
    instructions["JZ"] = x86::AJEQ
    instructions["MASKMOVDQU"] = x86::AMASKMOVOU
    instructions["MOVD"] = x86::AMOVQ
    instructions["MOVDQ2Q"] = x86::AMOVQ
    instructions["MOVNTDQ"] = x86::AMOVNTO
    instructions["MOVOA"] = x86::AMOVO
    instructions["PSLLDQ"] = x86::APSLLO
    instructions["PSRLDQ"] = x86::APSRLO
    instructions["PADDD"] = x86::APADDL
    instructions["MOVBELL"] = x86::AMOVBEL
    instructions["MOVBEQQ"] = x86::AMOVBEQ
    instructions["MOVBEWW"] = x86::AMOVBEW
    return &Arch {
        link_arch: link_arch,
        instructions: instructions,
        register: register,
        register_prefix: nil,
        register_number: nil_register_number,
        is_jump: jump_x86,
    }
}

function arch_arm() -> &Arch {
    let mutable register = ({string: int16})::new()
    {
        let mutable i = arm::REG_R0
        while i < arm::REG_SPSR {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    register.remove("R10")
    register["g"] = arm::REG_R10
    {
        let mutable i = 0
        while i < 16 {
            register[fmt::sprintf("C%d", i)] = i as int16
            i += 1
        }
    }
    register["SB"] = RSB
    register["FP"] = RFP
    register["PC"] = RPC
    register["SP"] = RSP
    let register_prefix: {string: boolean} = { "F": true, "R": true }
    register["MB_SY"] = arm::REG_MB_SY
    register["MB_ST"] = arm::REG_MB_ST
    register["MB_ISH"] = arm::REG_MB_ISH
    register["MB_ISHST"] = arm::REG_MB_ISHST
    register["MB_NSH"] = arm::REG_MB_NSH
    register["MB_NSHST"] = arm::REG_MB_NSHST
    register["MB_OSH"] = arm::REG_MB_OSH
    register["MB_OSHST"] = arm::REG_MB_OSHST
    let mutable instructions = ({string: obj::As})::new()
    for (i, s) in obj::anames {
        instructions[s] = i as obj::As
    }
    for (i, s) in arm::anames {
        if i as obj::As >= obj::A_ARCHSPECIFIC {
            instructions[s] = (i as obj::As) + obj::A_BASE_ARM
        }
    }
    instructions["B"] = obj::AJMP
    instructions["BL"] = obj::ACALL
    instructions["MCR"] = A_MCR
    return &Arch {
        link_arch: &arm::linkarm,
        instructions: instructions,
        register: register,
        register_prefix: register_prefix,
        register_number: arm_register_number,
        is_jump: jump_arm,
    }
}

function arch_arm64() -> &Arch {
    let mutable register = ({string: int16})::new()
    register[obj::rconv(arm64::REGSP)] = arm64::REGSP as int16
    {
        let mutable i = arm64::REG_R0
        while i <= arm64::REG_R31 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    register["R18_PLATFORM"] = register["R18"]
    register.remove("R18")
    {
        let mutable i = arm64::REG_F0
        while i <= arm64::REG_F31 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    {
        let mutable i = arm64::REG_V0
        while i <= arm64::REG_V31 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    {
        let mutable i = arm64::REG_Z0
        while i <= arm64::REG_Z31 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    {
        let mutable i = arm64::REG_P0
        while i <= arm64::REG_P15 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    {
        let mutable i = arm64::REG_PN0
        while i <= arm64::REG_PN15 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < arm64::system_reg.length() {
            register[arm64::system_reg[i].name] = arm64::system_reg[i].reg
            i += 1
        }
    }
    register["LR"] = arm64::REGLINK
    register["SB"] = RSB
    register["FP"] = RFP
    register["PC"] = RPC
    register["SP"] = RSP
    register.remove("R28")
    register["g"] = arm64::REG_R28
    let register_prefix: {string: boolean} = { "F": true, "R": true, "V": true, "Z": true, "P": true, "PN": true }
    let mutable instructions = ({string: obj::As})::new()
    for (i, s) in obj::anames {
        instructions[s] = i as obj::As
    }
    for (i, s) in arm64::anames {
        if i as obj::As >= obj::A_ARCHSPECIFIC {
            instructions[s] = (i as obj::As) + obj::A_BASE_ARM64
        }
    }
    instructions["B"] = arm64::AB
    instructions["BL"] = arm64::ABL
    return &Arch {
        link_arch: &arm64::linkarm64,
        instructions: instructions,
        register: register,
        register_prefix: register_prefix,
        register_number: arm64_register_number,
        is_jump: jump_arm64,
    }
}

function arch_ppc64(link_arch: &obj::LinkArch) -> &Arch {
    let mutable register = ({string: int16})::new()
    {
        let mutable i = ppc64::REG_R0
        while i <= ppc64::REG_R31 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    {
        let mutable i = ppc64::REG_F0
        while i <= ppc64::REG_F31 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    {
        let mutable i = ppc64::REG_V0
        while i <= ppc64::REG_V31 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    {
        let mutable i = ppc64::REG_VS0
        while i <= ppc64::REG_VS63 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    {
        let mutable i = ppc64::REG_A0
        while i <= ppc64::REG_A7 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    {
        let mutable i = ppc64::REG_CR0
        while i <= ppc64::REG_CR7 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    {
        let mutable i = ppc64::REG_MSR
        while i <= ppc64::REG_CR {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    {
        let mutable i = ppc64::REG_CR0_LT
        while i <= ppc64::REG_CR7_SO {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    register["CR"] = ppc64::REG_CR
    register["XER"] = ppc64::REG_XER
    register["LR"] = ppc64::REG_LR
    register["CTR"] = ppc64::REG_CTR
    register["FPSCR"] = ppc64::REG_FPSCR
    register["MSR"] = ppc64::REG_MSR
    register["SB"] = RSB
    register["FP"] = RFP
    register["PC"] = RPC
    register.remove("R30")
    register["g"] = ppc64::REG_R30
    let register_prefix: {string: boolean} = { "CR": true, "F": true, "R": true, "SPR": true }
    let mutable instructions = ({string: obj::As})::new()
    for (i, s) in obj::anames {
        instructions[s] = i as obj::As
    }
    for (i, s) in ppc64::anames {
        if i as obj::As >= obj::A_ARCHSPECIFIC {
            instructions[s] = (i as obj::As) + obj::A_BASE_PPC64
        }
    }
    for (i, s) in ppc64::gen_anames {
        instructions[s] = (i as obj::As) + ppc64::AFIRSTGEN
    }
    instructions["BR"] = ppc64::ABR
    instructions["BL"] = ppc64::ABL
    return &Arch {
        link_arch: link_arch,
        instructions: instructions,
        register: register,
        register_prefix: register_prefix,
        register_number: ppc64_register_number,
        is_jump: jump_ppc64,
    }
}

function arch_mips(link_arch: &obj::LinkArch) -> &Arch {
    let mutable register = ({string: int16})::new()
    {
        let mutable i = mips::REG_R0
        while i <= mips::REG_R31 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    {
        let mutable i = mips::REG_F0
        while i <= mips::REG_F31 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    {
        let mutable i = mips::REG_M0
        while i <= mips::REG_M31 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    {
        let mutable i = mips::REG_FCR0
        while i <= mips::REG_FCR31 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    register["HI"] = mips::REG_HI
    register["LO"] = mips::REG_LO
    register["SB"] = RSB
    register["FP"] = RFP
    register["PC"] = RPC
    register.remove("R30")
    register["g"] = mips::REG_R30
    let register_prefix: {string: boolean} = { "F": true, "FCR": true, "M": true, "R": true }
    let mutable instructions = ({string: obj::As})::new()
    for (i, s) in obj::anames {
        instructions[s] = i as obj::As
    }
    for (i, s) in mips::anames {
        if i as obj::As >= obj::A_ARCHSPECIFIC {
            instructions[s] = (i as obj::As) + obj::A_BASE_MIPS
        }
    }
    instructions["JAL"] = mips::AJAL
    return &Arch {
        link_arch: link_arch,
        instructions: instructions,
        register: register,
        register_prefix: register_prefix,
        register_number: mips_register_number,
        is_jump: jump_mips,
    }
}

function arch_mips64(link_arch: &obj::LinkArch) -> &Arch {
    let mutable register = ({string: int16})::new()
    {
        let mutable i = mips::REG_R0
        while i <= mips::REG_R31 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    {
        let mutable i = mips::REG_F0
        while i <= mips::REG_F31 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    {
        let mutable i = mips::REG_M0
        while i <= mips::REG_M31 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    {
        let mutable i = mips::REG_FCR0
        while i <= mips::REG_FCR31 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    {
        let mutable i = mips::REG_W0
        while i <= mips::REG_W31 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    register["HI"] = mips::REG_HI
    register["LO"] = mips::REG_LO
    register["SB"] = RSB
    register["FP"] = RFP
    register["PC"] = RPC
    register.remove("R30")
    register["g"] = mips::REG_R30
    register.remove("R28")
    register["RSB"] = mips::REG_R28
    let register_prefix: {string: boolean} = { "F": true, "FCR": true, "M": true, "R": true, "W": true }
    let mutable instructions = ({string: obj::As})::new()
    for (i, s) in obj::anames {
        instructions[s] = i as obj::As
    }
    for (i, s) in mips::anames {
        if i as obj::As >= obj::A_ARCHSPECIFIC {
            instructions[s] = (i as obj::As) + obj::A_BASE_MIPS
        }
    }
    instructions["JAL"] = mips::AJAL
    return &Arch {
        link_arch: link_arch,
        instructions: instructions,
        register: register,
        register_prefix: register_prefix,
        register_number: mips_register_number,
        is_jump: jump_mips,
    }
}

function arch_loong64(link_arch: &obj::LinkArch) -> &Arch {
    let mutable register = ({string: int16})::new()
    {
        let mutable i = loong64::REG_R0
        while i <= loong64::REG_R31 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    {
        let mutable i = loong64::REG_F0
        while i <= loong64::REG_F31 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    {
        let mutable i = loong64::REG_FCSR0
        while i <= loong64::REG_FCSR31 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    {
        let mutable i = loong64::REG_FCC0
        while i <= loong64::REG_FCC31 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    {
        let mutable i = loong64::REG_V0
        while i <= loong64::REG_V31 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    {
        let mutable i = loong64::REG_X0
        while i <= loong64::REG_X31 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    register["SB"] = RSB
    register["FP"] = RFP
    register["PC"] = RPC
    register.remove("R22")
    register["g"] = loong64::REG_R22
    let register_prefix: {string: boolean} = { "F": true, "FCSR": true, "FCC": true, "R": true, "V": true, "X": true }
    let mutable instructions = ({string: obj::As})::new()
    for (i, s) in obj::anames {
        instructions[s] = i as obj::As
    }
    for (i, s) in loong64::anames {
        if i as obj::As >= obj::A_ARCHSPECIFIC {
            instructions[s] = (i as obj::As) + obj::A_BASE_LOONG64
        }
    }
    instructions["JAL"] = loong64::AJAL
    return &Arch {
        link_arch: link_arch,
        instructions: instructions,
        register: register,
        register_prefix: register_prefix,
        register_number: loong64_register_number,
        is_jump: jump_loong64,
    }
}

function arch_riscv64(shared: boolean) -> &Arch {
    let mutable register = ({string: int16})::new()
    {
        let mutable i = riscv::REG_X0
        while i <= riscv::REG_X31 {
            if shared and i == riscv::REG_GP {
                i += 1
                continue
            }
            if i == riscv::REG_TP or i == riscv::REG_G {
                i += 1
                continue
            }
            let name = fmt::sprintf("X%d", i - riscv::REG_X0)
            register[name] = i as int16
            i += 1
        }
    }
    {
        let mutable i = riscv::REG_F0
        while i <= riscv::REG_F31 {
            let name = fmt::sprintf("F%d", i - riscv::REG_F0)
            register[name] = i as int16
            i += 1
        }
    }
    {
        let mutable i = riscv::REG_V0
        while i <= riscv::REG_V31 {
            let name = fmt::sprintf("V%d", i - riscv::REG_V0)
            register[name] = i as int16
            i += 1
        }
    }
    register["ZERO"] = riscv::REG_ZERO
    register["RA"] = riscv::REG_RA
    register["SP"] = riscv::REG_SP
    register["GP"] = riscv::REG_GP
    register["TP"] = riscv::REG_TP
    register["T0"] = riscv::REG_T0
    register["T1"] = riscv::REG_T1
    register["T2"] = riscv::REG_T2
    register["S0"] = riscv::REG_S0
    register["S1"] = riscv::REG_S1
    register["A0"] = riscv::REG_A0
    register["A1"] = riscv::REG_A1
    register["A2"] = riscv::REG_A2
    register["A3"] = riscv::REG_A3
    register["A4"] = riscv::REG_A4
    register["A5"] = riscv::REG_A5
    register["A6"] = riscv::REG_A6
    register["A7"] = riscv::REG_A7
    register["S2"] = riscv::REG_S2
    register["S3"] = riscv::REG_S3
    register["S4"] = riscv::REG_S4
    register["S5"] = riscv::REG_S5
    register["S6"] = riscv::REG_S6
    register["S7"] = riscv::REG_S7
    register["S8"] = riscv::REG_S8
    register["S9"] = riscv::REG_S9
    register["S10"] = riscv::REG_S10
    register["T3"] = riscv::REG_T3
    register["T4"] = riscv::REG_T4
    register["T5"] = riscv::REG_T5
    register["T6"] = riscv::REG_T6
    register["g"] = riscv::REG_G
    register["CTXT"] = riscv::REG_CTXT
    register["TMP"] = riscv::REG_TMP
    register["FT0"] = riscv::REG_FT0
    register["FT1"] = riscv::REG_FT1
    register["FT2"] = riscv::REG_FT2
    register["FT3"] = riscv::REG_FT3
    register["FT4"] = riscv::REG_FT4
    register["FT5"] = riscv::REG_FT5
    register["FT6"] = riscv::REG_FT6
    register["FT7"] = riscv::REG_FT7
    register["FS0"] = riscv::REG_FS0
    register["FS1"] = riscv::REG_FS1
    register["FA0"] = riscv::REG_FA0
    register["FA1"] = riscv::REG_FA1
    register["FA2"] = riscv::REG_FA2
    register["FA3"] = riscv::REG_FA3
    register["FA4"] = riscv::REG_FA4
    register["FA5"] = riscv::REG_FA5
    register["FA6"] = riscv::REG_FA6
    register["FA7"] = riscv::REG_FA7
    register["FS2"] = riscv::REG_FS2
    register["FS3"] = riscv::REG_FS3
    register["FS4"] = riscv::REG_FS4
    register["FS5"] = riscv::REG_FS5
    register["FS6"] = riscv::REG_FS6
    register["FS7"] = riscv::REG_FS7
    register["FS8"] = riscv::REG_FS8
    register["FS9"] = riscv::REG_FS9
    register["FS10"] = riscv::REG_FS10
    register["FS11"] = riscv::REG_FS11
    register["FT8"] = riscv::REG_FT8
    register["FT9"] = riscv::REG_FT9
    register["FT10"] = riscv::REG_FT10
    register["FT11"] = riscv::REG_FT11
    register["SB"] = RSB
    register["FP"] = RFP
    register["PC"] = RPC
    let mutable instructions = ({string: obj::As})::new()
    for (i, s) in obj::anames {
        instructions[s] = i as obj::As
    }
    for (i, s) in riscv::anames {
        if i as obj::As >= obj::A_ARCHSPECIFIC {
            instructions[s] = (i as obj::As) + obj::A_BASE_RISCV
        }
    }
    return &Arch {
        link_arch: &riscv::link_riscv64,
        instructions: instructions,
        register: register,
        register_prefix: nil,
        register_number: nil_register_number,
        is_jump: jump_riscv,
    }
}

function arch_s390x() -> &Arch {
    let mutable register = ({string: int16})::new()
    {
        let mutable i = s390x::REG_R0
        while i <= s390x::REG_R15 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    {
        let mutable i = s390x::REG_F0
        while i <= s390x::REG_F15 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    {
        let mutable i = s390x::REG_V0
        while i <= s390x::REG_V31 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    {
        let mutable i = s390x::REG_AR0
        while i <= s390x::REG_AR15 {
            register[obj::rconv(i)] = i as int16
            i += 1
        }
    }
    register["LR"] = s390x::REG_LR
    register["SB"] = RSB
    register["FP"] = RFP
    register["PC"] = RPC
    register.remove("R13")
    register["g"] = s390x::REG_R13
    let register_prefix: {string: boolean} = { "AR": true, "F": true, "R": true }
    let mutable instructions = ({string: obj::As})::new()
    for (i, s) in obj::anames {
        instructions[s] = i as obj::As
    }
    for (i, s) in s390x::anames {
        if i as obj::As >= obj::A_ARCHSPECIFIC {
            instructions[s] = (i as obj::As) + obj::A_BASE_S390_X
        }
    }
    instructions["BR"] = s390x::ABR
    instructions["BL"] = s390x::ABL
    return &Arch {
        link_arch: &s390x::links390x,
        instructions: instructions,
        register: register,
        register_prefix: register_prefix,
        register_number: s390x_register_number,
        is_jump: jump_s390x,
    }
}

function arch_wasm() -> &Arch {
    let mutable instructions = ({string: obj::As})::new()
    for (i, s) in obj::anames {
        instructions[s] = i as obj::As
    }
    for (i, s) in wasm::anames {
        if i as obj::As >= obj::A_ARCHSPECIFIC {
            instructions[s] = (i as obj::As) + obj::A_BASE_WASM
        }
    }
    return &Arch {
        link_arch: &wasm::linkwasm,
        instructions: instructions,
        register: wasm::register,
        register_prefix: nil,
        register_number: nil_register_number,
        is_jump: jump_wasm,
    }
}
