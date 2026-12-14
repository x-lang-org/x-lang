// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Mach-O header data structures
// Originally at:
// http://developer.apple.com/mac/library/documentation/DeveloperTools/Conceptual/MachORuntime/Reference/reference.html (since deleted by Apple)
// Archived copy at:
// https://web.archive.org/web/20090819232456/http://developer.apple.com/documentation/DeveloperTools/Conceptual/MachORuntime/index.html
// For cloned PDF see:
// https://github.com/aidansteele/osx-abi-macho-file-format-reference

// Translated from go1.27.5 src/debug/macho/macho.go
module macho

import strconv

// A FileHeader represents a Mach-O file header.
export struct FileHeader {
    export magic: uint32,
    export cpu: Cpu,
    export sub_cpu: uint32,
    export type: Type,
    export ncmd: uint32,
    export cmdsz: uint32,
    export flags: uint32,
}

const FILE_HEADER_SIZE32 = 7 * 4

const FILE_HEADER_SIZE64 = 8 * 4

export const MAGIC32: uint32 = 0xfeedface

export const MAGIC64: uint32 = 0xfeedfacf

export const MAGIC_FAT: uint32 = 0xcafebabe

// A Type is the Mach-O file type, e.g. an object file, executable, or dynamic library.
export type Type = uint32

export const TYPE_OBJ: Type = 1

export const TYPE_EXEC: Type = 2

export const TYPE_DYLIB: Type = 6

export const TYPE_BUNDLE: Type = 8

let type_strings: [IntName] = [IntName { i: TYPE_OBJ as uint32, s: "Obj" }, IntName { i: TYPE_EXEC as uint32, s: "Exec" }, IntName { i: TYPE_DYLIB as uint32, s: "Dylib" }, IntName { i: TYPE_BUNDLE as uint32, s: "Bundle" }]

export function (t: Type).string() -> string {
    return string_name(t as uint32, type_strings, false)
}

export function (t: Type).go_string() -> string {
    return string_name(t as uint32, type_strings, true)
}

// A Cpu is a Mach-O cpu type.
export type Cpu = uint32

const CPU_ARCH64 = 0x01000000

export const CPU386: Cpu = 7

export const CPU_AMD64: Cpu = CPU386 | CPU_ARCH64

export const CPU_ARM: Cpu = 12

export const CPU_ARM64: Cpu = CPU_ARM | CPU_ARCH64

export const CPU_PPC: Cpu = 18

export const CPU_PPC64: Cpu = CPU_PPC | CPU_ARCH64

let cpu_strings: [IntName] = [
    IntName { i: CPU386 as uint32, s: "Cpu386" },
    IntName { i: CPU_AMD64 as uint32, s: "CpuAmd64" },
    IntName { i: CPU_ARM as uint32, s: "CpuArm" },
    IntName { i: CPU_ARM64 as uint32, s: "CpuArm64" },
    IntName { i: CPU_PPC as uint32, s: "CpuPpc" },
    IntName { i: CPU_PPC64 as uint32, s: "CpuPpc64" }
]

export function (i: Cpu).string() -> string {
    return string_name(i as uint32, cpu_strings, false)
}

export function (i: Cpu).go_string() -> string {
    return string_name(i as uint32, cpu_strings, true)
}

// A LoadCmd is a Mach-O load command.
export type LoadCmd = uint32

export const LOAD_CMD_SEGMENT: LoadCmd = 0x1

export const LOAD_CMD_SYMTAB: LoadCmd = 0x2

export const LOAD_CMD_THREAD: LoadCmd = 0x4

export const LOAD_CMD_UNIX_THREAD: LoadCmd = 0x5

export const LOAD_CMD_DYSYMTAB: LoadCmd = 0xb

export const LOAD_CMD_DYLIB: LoadCmd = 0xc

export const LOAD_CMD_DYLINKER: LoadCmd = 0xf

export const LOAD_CMD_SEGMENT64: LoadCmd = 0x19

export const LOAD_CMD_RPATH: LoadCmd = 0x8000001c

let cmd_strings: [IntName] = [
    IntName { i: LOAD_CMD_SEGMENT as uint32, s: "LoadCmdSegment" },
    IntName { i: LOAD_CMD_THREAD as uint32, s: "LoadCmdThread" },
    IntName { i: LOAD_CMD_UNIX_THREAD as uint32, s: "LoadCmdUnixThread" },
    IntName { i: LOAD_CMD_DYLIB as uint32, s: "LoadCmdDylib" },
    IntName { i: LOAD_CMD_SEGMENT64 as uint32, s: "LoadCmdSegment64" },
    IntName { i: LOAD_CMD_RPATH as uint32, s: "LoadCmdRpath" }
]

export function (i: LoadCmd).string() -> string {
    return string_name(i as uint32, cmd_strings, false)
}

export function (i: LoadCmd).go_string() -> string {
    return string_name(i as uint32, cmd_strings, true)
}

// A Segment32 is a 32-bit Mach-O segment load command.
export struct Segment32 {
    export cmd: LoadCmd,
    export len: uint32,
    export name: [byte; 16],
    export addr: uint32,
    export memsz: uint32,
    export offset: uint32,
    export filesz: uint32,
    export maxprot: uint32,
    export prot: uint32,
    export nsect: uint32,
    export flag: uint32,
}

// A Segment64 is a 64-bit Mach-O segment load command.
export struct Segment64 {
    export cmd: LoadCmd,
    export len: uint32,
    export name: [byte; 16],
    export addr: uint64,
    export memsz: uint64,
    export offset: uint64,
    export filesz: uint64,
    export maxprot: uint32,
    export prot: uint32,
    export nsect: uint32,
    export flag: uint32,
}

// A SymtabCmd is a Mach-O symbol table command.
export struct SymtabCmd {
    export cmd: LoadCmd,
    export len: uint32,
    export symoff: uint32,
    export nsyms: uint32,
    export stroff: uint32,
    export strsize: uint32,
}

// A DysymtabCmd is a Mach-O dynamic symbol table command.
export struct DysymtabCmd {
    export cmd: LoadCmd,
    export len: uint32,
    export ilocalsym: uint32,
    export nlocalsym: uint32,
    export iextdefsym: uint32,
    export nextdefsym: uint32,
    export iundefsym: uint32,
    export nundefsym: uint32,
    export tocoffset: uint32,
    export ntoc: uint32,
    export modtaboff: uint32,
    export nmodtab: uint32,
    export extrefsymoff: uint32,
    export nextrefsyms: uint32,
    export indirectsymoff: uint32,
    export nindirectsyms: uint32,
    export extreloff: uint32,
    export nextrel: uint32,
    export locreloff: uint32,
    export nlocrel: uint32,
}

// A DylibCmd is a Mach-O load dynamic library command.
export struct DylibCmd {
    export cmd: LoadCmd,
    export len: uint32,
    export name: uint32,
    export time: uint32,
    export current_version: uint32,
    export compat_version: uint32,
}

// A RpathCmd is a Mach-O rpath command.
export struct RpathCmd {
    export cmd: LoadCmd,
    export len: uint32,
    export path: uint32,
}

// A Thread is a Mach-O thread state command.
export struct Thread {
    export cmd: LoadCmd,
    export len: uint32,
    export type: uint32,
    export data: [uint32],
}

export const FLAG_NO_UNDEFS: uint32 = 0x1

export const FLAG_INCR_LINK: uint32 = 0x2

export const FLAG_DYLD_LINK: uint32 = 0x4

export const FLAG_BIND_AT_LOAD: uint32 = 0x8

export const FLAG_PREBOUND: uint32 = 0x10

export const FLAG_SPLIT_SEGS: uint32 = 0x20

export const FLAG_LAZY_INIT: uint32 = 0x40

export const FLAG_TWO_LEVEL: uint32 = 0x80

export const FLAG_FORCE_FLAT: uint32 = 0x100

export const FLAG_NO_MULTI_DEFS: uint32 = 0x200

export const FLAG_NO_FIX_PREBINDING: uint32 = 0x400

export const FLAG_PREBINDABLE: uint32 = 0x800

export const FLAG_ALL_MODS_BOUND: uint32 = 0x1000

export const FLAG_SUBSECTIONS_VIA_SYMBOLS: uint32 = 0x2000

export const FLAG_CANONICAL: uint32 = 0x4000

export const FLAG_WEAK_DEFINES: uint32 = 0x8000

export const FLAG_BINDS_TO_WEAK: uint32 = 0x10000

export const FLAG_ALLOW_STACK_EXECUTION: uint32 = 0x20000

export const FLAG_ROOT_SAFE: uint32 = 0x40000

export const FLAG_SETUID_SAFE: uint32 = 0x80000

export const FLAG_NO_REEXPORTED_DYLIBS: uint32 = 0x100000

export const FLAG_PIE: uint32 = 0x200000

export const FLAG_DEAD_STRIPPABLE_DYLIB: uint32 = 0x400000

export const FLAG_HAS_TLV_DESCRIPTORS: uint32 = 0x800000

export const FLAG_NO_HEAP_EXECUTION: uint32 = 0x1000000

export const FLAG_APP_EXTENSION_SAFE: uint32 = 0x2000000

// A Section32 is a 32-bit Mach-O section header.
export struct Section32 {
    export name: [byte; 16],
    export seg: [byte; 16],
    export addr: uint32,
    export size: uint32,
    export offset: uint32,
    export align: uint32,
    export reloff: uint32,
    export nreloc: uint32,
    export flags: uint32,
    export reserve1: uint32,
    export reserve2: uint32,
}

// A Section64 is a 64-bit Mach-O section header.
export struct Section64 {
    export name: [byte; 16],
    export seg: [byte; 16],
    export addr: uint64,
    export size: uint64,
    export offset: uint32,
    export align: uint32,
    export reloff: uint32,
    export nreloc: uint32,
    export flags: uint32,
    export reserve1: uint32,
    export reserve2: uint32,
    export reserve3: uint32,
}

// An Nlist32 is a Mach-O 32-bit symbol table entry.
export struct Nlist32 {
    export name: uint32,
    export type: uint8,
    export sect: uint8,
    export desc: uint16,
    export value: uint32,
}

// An Nlist64 is a Mach-O 64-bit symbol table entry.
export struct Nlist64 {
    export name: uint32,
    export type: uint8,
    export sect: uint8,
    export desc: uint16,
    export value: uint64,
}

// Regs386 is the Mach-O 386 register structure.
export struct Regs386 {
    export ax: uint32,
    export bx: uint32,
    export cx: uint32,
    export dx: uint32,
    export di: uint32,
    export si: uint32,
    export bp: uint32,
    export sp: uint32,
    export ss: uint32,
    export flags: uint32,
    export ip: uint32,
    export cs: uint32,
    export ds: uint32,
    export es: uint32,
    export fs: uint32,
    export gs: uint32,
}

// RegsAMD64 is the Mach-O AMD64 register structure.
export struct RegsAMD64 {
    export ax: uint64,
    export bx: uint64,
    export cx: uint64,
    export dx: uint64,
    export di: uint64,
    export si: uint64,
    export bp: uint64,
    export sp: uint64,
    export r8: uint64,
    export r9: uint64,
    export r10: uint64,
    export r11: uint64,
    export r12: uint64,
    export r13: uint64,
    export r14: uint64,
    export r15: uint64,
    export ip: uint64,
    export flags: uint64,
    export cs: uint64,
    export fs: uint64,
    export gs: uint64,
}

struct IntName {
    i: uint32,
    s: string,
}

function string_name(i: uint32, names: [IntName], go_syntax: boolean) -> string {
    for n in names {
        if n.i == i {
            if go_syntax {
                return "macho." + n.s
            }
            return n.s
        }
    }
    return strconv::format_uint(i as uint64, 10)
}
