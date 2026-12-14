// Derived from Inferno utils/6l/l.h and related files.
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/6l/l.h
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

// Translated from go1.27.5 src/cmd/internal/objabi/reloctype.go
module objabi

export type RelocType = int16

export const R_ADDR: RelocType = 1

// R_ADDRPOWER relocates a pair of "D-form" instructions (instructions with 16-bit
// immediates in the low half of the instruction word), usually addis followed by
// another add or a load, inserting the "high adjusted" 16 bits of the address of
// the referenced symbol into the immediate field of the first instruction and the
// low 16 bits into that of the second instruction.
export const R_ADDRPOWER: RelocType = 2

// R_ADDRARM64 relocates an adrp, add pair to compute the address of the
// referenced symbol.
export const R_ADDRARM64: RelocType = 3

// R_ADDRMIPS (only used on mips/mips64) resolves to the low 16 bits of an external
// address, by encoding it into the instruction.
export const R_ADDRMIPS: RelocType = 4

// R_ADDROFF resolves to a 32-bit offset from the beginning of the section
// holding the data being relocated to the referenced symbol.
export const R_ADDROFF: RelocType = 5

export const R_SIZE: RelocType = 6

export const R_CALL: RelocType = 7

export const R_CALLARM: RelocType = 8

export const R_CALLARM64: RelocType = 9

export const R_CALLIND: RelocType = 10

export const R_CALLPOWER: RelocType = 11

// R_CALLMIPS (only used on mips64) resolves to non-PC-relative target address
// of a CALL (JAL) instruction, by encoding the address into the instruction.
export const R_CALLMIPS: RelocType = 12

export const R_CONST: RelocType = 13

export const R_PCREL: RelocType = 14

// R_TLS_LE, used on 386, amd64, and ARM, resolves to the offset of the
// thread-local symbol from the thread local base and is used to implement the
// "local exec" model for tls access (r.Sym is not set on intel platforms but is
// set to a TLS symbol -- runtime.tlsg -- in the linker when externally linking).
export const R_TLS_LE: RelocType = 15

// R_TLS_IE, used 386, amd64, and ARM resolves to the PC-relative offset to a GOT
// slot containing the offset from the thread-local symbol from the thread local
// base and is used to implemented the "initial exec" model for tls access (r.Sym
// is not set on intel platforms but is set to a TLS symbol -- runtime.tlsg -- in
// the linker when externally linking).
export const R_TLS_IE: RelocType = 16

export const R_GOTOFF: RelocType = 17

export const R_PLT0: RelocType = 18

export const R_PLT1: RelocType = 19

export const R_PLT2: RelocType = 20

export const R_USEFIELD: RelocType = 21

// R_USETYPE resolves to an *rtype, but no relocation is created. The
// linker uses this as a signal that the pointed-to type information
// should be linked into the final binary, even if there are no other
// direct references. (This is used for types reachable by reflection.)
export const R_USETYPE: RelocType = 22

// R_USEIFACE marks a type is converted to an interface in the function this
// relocation is applied to. The target is a type descriptor or an itab
// (in the latter case it refers to the concrete type contained in the itab).
// This is a marker relocation (0-sized), for the linker's reachabililty
// analysis.
export const R_USEIFACE: RelocType = 23

// R_USEIFACEMETHOD marks an interface method that is used in the function
// this relocation is applied to. The target is an interface type descriptor.
// The addend is the offset of the method in the type descriptor.
// This is a marker relocation (0-sized), for the linker's reachabililty
// analysis.
export const R_USEIFACEMETHOD: RelocType = 24

// R_USENAMEDMETHOD marks that methods with a specific name must not be eliminated.
// The target is a symbol containing the name of a method called via a generic
// interface or looked up via MethodByName("F").
export const R_USENAMEDMETHOD: RelocType = 25

// R_METHODOFF resolves to a 32-bit offset from the beginning of the section
// holding the data being relocated to the referenced symbol.
// It is a variant of R_ADDROFF used when linking from the uncommonType of a
// *rtype, and may be set to zero by the linker if it determines the method
// text is unreachable by the linked program.
export const R_METHODOFF: RelocType = 26

// R_KEEP tells the linker to keep the referred-to symbol in the final binary
// if the symbol containing the R_KEEP relocation is in the final binary.
export const R_KEEP: RelocType = 27

export const R_POWER_TOC: RelocType = 28

export const R_GOTPCREL: RelocType = 29

// R_JMPMIPS (only used on mips64) resolves to non-PC-relative target address
// of a JMP instruction, by encoding the address into the instruction.
// The stack nosplit check ignores this since it is not a function call.
export const R_JMPMIPS: RelocType = 30

// R_DWARFSECREF resolves to the offset of the symbol from its section.
// Target of relocation must be size 4 (in current implementation).
export const R_DWARFSECREF: RelocType = 31

// Set a MOV[NZ] immediate field to bits [15:0] of the offset from the thread
// local base to the thread local variable defined by the referenced (thread
// local) symbol. Error if the offset does not fit into 16 bits.
export const R_ARM64_TLS_LE: RelocType = 32

// Relocates an ADRP; LD64 instruction sequence to load the offset between
// the thread local base and the thread local variable defined by the
// referenced (thread local) symbol from the GOT.
export const R_ARM64_TLS_IE: RelocType = 33

// R_ARM64_GOTPCREL relocates an adrp, ld64 pair to compute the address of the GOT
// slot of the referenced symbol.
export const R_ARM64_GOTPCREL: RelocType = 34

// R_ARM64_GOT resolves a GOT-relative instruction sequence, usually an adrp
// followed by another ld instruction.
export const R_ARM64_GOT: RelocType = 35

// R_ARM64_PCREL resolves a PC-relative addresses instruction sequence, usually an
// adrp followed by another add instruction.
export const R_ARM64_PCREL: RelocType = 36

// R_ARM64_PCREL_LDST8 resolves a PC-relative addresses instruction sequence, usually an
// adrp followed by a LD8 or ST8 instruction.
export const R_ARM64_PCREL_LDST8: RelocType = 37

// R_ARM64_PCREL_LDST16 resolves a PC-relative addresses instruction sequence, usually an
// adrp followed by a LD16 or ST16 instruction.
export const R_ARM64_PCREL_LDST16: RelocType = 38

// R_ARM64_PCREL_LDST32 resolves a PC-relative addresses instruction sequence, usually an
// adrp followed by a LD32 or ST32 instruction.
export const R_ARM64_PCREL_LDST32: RelocType = 39

// R_ARM64_PCREL_LDST64 resolves a PC-relative addresses instruction sequence, usually an
// adrp followed by a LD64 or ST64 instruction.
export const R_ARM64_PCREL_LDST64: RelocType = 40

// R_ARM64_LDST8 sets a LD/ST immediate value to bits [11:0] of a local address.
export const R_ARM64_LDST8: RelocType = 41

// R_ARM64_LDST16 sets a LD/ST immediate value to bits [11:1] of a local address.
export const R_ARM64_LDST16: RelocType = 42

// R_ARM64_LDST32 sets a LD/ST immediate value to bits [11:2] of a local address.
export const R_ARM64_LDST32: RelocType = 43

// R_ARM64_LDST64 sets a LD/ST immediate value to bits [11:3] of a local address.
export const R_ARM64_LDST64: RelocType = 44

// R_ARM64_LDST128 sets a LD/ST immediate value to bits [11:4] of a local address.
export const R_ARM64_LDST128: RelocType = 45

// R_POWER_TLS_LE is used to implement the "local exec" model for tls
// access. It resolves to the offset of the thread-local symbol from the
// thread pointer (R13) and is split against a pair of instructions to
// support a 32 bit displacement.
export const R_POWER_TLS_LE: RelocType = 46

// R_POWER_TLS_IE is used to implement the "initial exec" model for tls access. It
// relocates a D-form, DS-form instruction sequence like R_ADDRPOWER_DS. It
// inserts to the offset of GOT slot for the thread-local symbol from the TOC (the
// GOT slot is filled by the dynamic linker with the offset of the thread-local
// symbol from the thread pointer (R13)).
export const R_POWER_TLS_IE: RelocType = 47

// R_POWER_TLS marks an X-form instruction such as "ADD R3,R13,R4" as completing
// a sequence of GOT-relative relocations to compute a TLS address. This can be
// used by the system linker to rewrite the GOT-relative TLS relocation into a
// simpler thread-pointer relative relocation. See table 3.26 and 3.28 in the
// ppc64 elfv2 1.4 ABI on this transformation.  Likewise, the second argument
// (usually called RB in X-form instructions) is assumed to be R13.
export const R_POWER_TLS: RelocType = 48

// R_POWER_TLS_IE_PCREL34 is similar to R_POWER_TLS_IE, but marks a single MOVD
// which has been assembled as a single prefixed load doubleword without using the
// TOC.
export const R_POWER_TLS_IE_PCREL34: RelocType = 49

// R_POWER_TLS_LE_TPREL34 is similar to R_POWER_TLS_LE, but computes an offset from
// the thread pointer in one prefixed instruction.
export const R_POWER_TLS_LE_TPREL34: RelocType = 50

// R_ADDRPOWER_DS is similar to R_ADDRPOWER above, but assumes the second
// instruction is a "DS-form" instruction, which has an immediate field occupying
// bits [15:2] of the instruction word. Bits [15:2] of the address of the
// relocated symbol are inserted into this field; it is an error if the last two
// bits of the address are not 0.
export const R_ADDRPOWER_DS: RelocType = 51

// R_ADDRPOWER_GOT relocates a D-form + DS-form instruction sequence by inserting
// a relative displacement of referenced symbol's GOT entry to the TOC pointer.
export const R_ADDRPOWER_GOT: RelocType = 52

// R_ADDRPOWER_GOT_PCREL34 is identical to R_ADDRPOWER_GOT, but uses a PC relative
// sequence to generate a GOT symbol addresses.
export const R_ADDRPOWER_GOT_PCREL34: RelocType = 53

// R_ADDRPOWER_PCREL relocates two D-form instructions like R_ADDRPOWER, but
// inserts the displacement from the place being relocated to the address of the
// relocated symbol instead of just its address.
export const R_ADDRPOWER_PCREL: RelocType = 54

// R_ADDRPOWER_TOCREL relocates two D-form instructions like R_ADDRPOWER, but
// inserts the offset from the TOC to the address of the relocated symbol
// rather than the symbol's address.
export const R_ADDRPOWER_TOCREL: RelocType = 55

// R_ADDRPOWER_TOCREL_DS relocates a D-form, DS-form instruction sequence like
// R_ADDRPOWER_DS but inserts the offset from the TOC to the address of the
// relocated symbol rather than the symbol's address.
export const R_ADDRPOWER_TOCREL_DS: RelocType = 56

// R_ADDRPOWER_D34 relocates a single prefixed D-form load/store operation.  All
// prefixed forms are D form. The high 18 bits are stored in the prefix,
// and the low 16 are stored in the suffix. The address is absolute.
export const R_ADDRPOWER_D34: RelocType = 57

// R_ADDRPOWER_PCREL34 relates a single prefixed D-form load/store/add operation.
// All prefixed forms are D form. The resulting address is relative to the
// PC. It is a signed 34 bit offset.
export const R_ADDRPOWER_PCREL34: RelocType = 58

// R_RISCV_JAL resolves a 20 bit offset for a J-type instruction.
export const R_RISCV_JAL: RelocType = 59

// R_RISCV_JAL_TRAMP is the same as R_RISCV_JAL but denotes the use of a
// trampoline, which we may be able to avoid during relocation. These are
// only used by the linker and are not emitted by the compiler or assembler.
export const R_RISCV_JAL_TRAMP: RelocType = 60

// R_RISCV_CALL resolves a 32 bit PC-relative address for an AUIPC + JALR
// instruction pair.
export const R_RISCV_CALL: RelocType = 61

// R_RISCV_PCREL_ITYPE resolves a 32 bit PC-relative address for an
// AUIPC + I-type instruction pair.
export const R_RISCV_PCREL_ITYPE: RelocType = 62

// R_RISCV_PCREL_STYPE resolves a 32 bit PC-relative address for an
// AUIPC + S-type instruction pair.
export const R_RISCV_PCREL_STYPE: RelocType = 63

// R_RISCV_TLS_IE resolves a 32 bit TLS initial-exec address for an
// AUIPC + I-type instruction pair.
export const R_RISCV_TLS_IE: RelocType = 64

// R_RISCV_TLS_LE resolves a 32 bit TLS local-exec address for a
// LUI + I-type instruction sequence.
export const R_RISCV_TLS_LE: RelocType = 65

// R_RISCV_GOT_HI20 resolves the high 20 bits of a 32-bit PC-relative GOT
// address.
export const R_RISCV_GOT_HI20: RelocType = 66

// R_RISCV_GOT_PCREL_ITYPE resolves a 32-bit PC-relative GOT entry
// address for an AUIPC + I-type instruction pair.
export const R_RISCV_GOT_PCREL_ITYPE: RelocType = 67

// R_RISCV_PCREL_HI20 resolves the high 20 bits of a 32-bit PC-relative
// address.
export const R_RISCV_PCREL_HI20: RelocType = 68

// R_RISCV_PCREL_LO12_I resolves the low 12 bits of a 32-bit PC-relative
// address using an I-type instruction.
export const R_RISCV_PCREL_LO12_I: RelocType = 69

// R_RISCV_PCREL_LO12_S resolves the low 12 bits of a 32-bit PC-relative
// address using an S-type instruction.
export const R_RISCV_PCREL_LO12_S: RelocType = 70

// R_RISCV_BRANCH resolves a 12-bit PC-relative branch offset.
export const R_RISCV_BRANCH: RelocType = 71

// R_RISCV_ADD32 resolves a 32-bit label addition, being the stored value,
// plus the symbol address plus the addend (V + S + A).
export const R_RISCV_ADD32: RelocType = 72

// R_RISCV_SUB32 resolves a 32-bit label subtraction, being the stored value,
// minus the symbol address minus the addend (V - S - A).
export const R_RISCV_SUB32: RelocType = 73

// R_RISCV_RVC_BRANCH resolves an 8-bit PC-relative offset for a CB-type
// instruction.
export const R_RISCV_RVC_BRANCH: RelocType = 74

// R_RISCV_RVC_JUMP resolves an 11-bit PC-relative offset for a CJ-type
// instruction.
export const R_RISCV_RVC_JUMP: RelocType = 75

// R_PCRELDBL relocates s390x 2-byte aligned PC-relative addresses.
// TODO(mundaym): remove once variants can be serialized - see issue 14218.
export const R_PCRELDBL: RelocType = 76

// R_LOONG64_ADDR_HI resolves [31...12]bits of 32/64-bit PC-relative offset of an
// external address, by encoding it into addi.w/addi.d instruction
// R_LOONG64_ADDR_LO resolves to the low 12 bits of an external address, by encoding
// it into pcalau12i instruction.
export const R_LOONG64_ADDR_HI: RelocType = 77

export const R_LOONG64_ADDR_LO: RelocType = 78

// R_LOONG64_ADDR64_HI resolves [63...52]bits of 64-bit PC-relative offset of an
// external address, by encoding it into lu52i.d instruction
// R_LOONG64_ADDR64_LO resolves [51...32]bits of 64-bit PC-relative offset of an
// external address, by encoding it into lu32i.d instruction
export const R_LOONG64_ADDR64_HI: RelocType = 79

export const R_LOONG64_ADDR64_LO: RelocType = 80

// R_LOONG64_ADDR_PCREL20_S2 resolves to the 22-bit, 4-byte aligned offset of an
// external address, by encoding it into a PCADDI instruction.
export const R_LOONG64_ADDR_PCREL20_S2: RelocType = 81

// R_LOONG64_TLS_LE_HI resolves to the high 20 bits of a TLS address (offset from
// thread pointer), by encoding it into the instruction.
// R_LOONG64_TLS_LE_LO resolves to the low 12 bits of a TLS address (offset from
// thread pointer), by encoding it into the instruction.
export const R_LOONG64_TLS_LE_HI: RelocType = 82

export const R_LOONG64_TLS_LE_LO: RelocType = 83

// R_CALLLOONG64 resolves to the 28-bit 4-byte aligned PC-relative target
// address of a BL instruction, by encoding it into the instruction.
export const R_CALLLOONG64: RelocType = 84

// R_LOONG64_CALL36 resolves to the 38-bit 4-byte aligned PC-relative target
// address of a PCADDU18I + JIRL pair, by encoding it into the instructions.
export const R_LOONG64_CALL36: RelocType = 85

// R_LOONG64_TLS_IE_HI and R_LOONG64_TLS_IE_LO relocates a pcalau12i, ld.d
// pair to compute the address of the GOT slot of the tls symbol.
export const R_LOONG64_TLS_IE_HI: RelocType = 86

export const R_LOONG64_TLS_IE_LO: RelocType = 87

// R_LOONG64_GOT_HI resolves [31...12]bits of 32/64-bit PC-relative offset of
// GOT entry, by encoding it into pcalau12i instruction
// R_LOONG64_GOT_LO resolves [11...0]bits of 32/64-bit PC-relative offset of
// GOT entry, by encoding it into ld.w/ld.d instruction
export const R_LOONG64_GOT_HI: RelocType = 88

export const R_LOONG64_GOT_LO: RelocType = 89

// R_LOONG64_GOT64_HI resolves [63...52]bits of 64-bit PC-relative offset of
// GOT entry, by encoding it into lu52i.d instruction
// R_LOONG64_GOT64_LO resolves [51...32]bits of 64-bit PC-relative offset of
// GOT entry, by encoding it into lu32i.d instruction
export const R_LOONG64_GOT64_HI: RelocType = 90

export const R_LOONG64_GOT64_LO: RelocType = 91

// 64-bit in-place addition.
export const R_LOONG64_ADD64: RelocType = 92

// 64-bit in-place subtraction.
export const R_LOONG64_SUB64: RelocType = 93

// R_JMP16_LOONG64 resolves to the 18-bit 4-byte aligned PC-relative target
// address of a BEQ/BNE/BLT/BGE/BLTU/BGEU instruction, by encoding it into
// the instruction.
export const R_JMP16_LOONG64: RelocType = 94

// R_JMP21_LOONG64 resolves to the 23-bit 4-byte aligned PC-relative target
// address of a BEQZ/BNEZ instruction, by encoding it into the instruction.
export const R_JMP21_LOONG64: RelocType = 95

// R_ADDRMIPSU (only used on mips/mips64) resolves to the sign-adjusted "upper" 16
// bits (bit 16-31) of an external address, by encoding it into the instruction.
export const R_ADDRMIPSU: RelocType = 96

// R_ADDRMIPSTLS (only used on mips64) resolves to the low 16 bits of a TLS
// address (offset from thread pointer), by encoding it into the instruction.
export const R_ADDRMIPSTLS: RelocType = 97

// R_ADDRCUOFF resolves to a pointer-sized offset from the start of the
// symbol's DWARF compile unit.
export const R_ADDRCUOFF: RelocType = 98

// R_WASMIMPORT resolves to the index of the WebAssembly function import.
export const R_WASMIMPORT: RelocType = 99

// R_XCOFFREF (only used on aix/ppc64) prevents garbage collection by ld
// of a symbol. This isn't a real relocation, it can be placed in anywhere
// in a symbol and target any symbols.
export const R_XCOFFREF: RelocType = 100

// R_PEIMAGEOFF resolves to a 32-bit offset from the start address of where
// the executable file is mapped in memory.
export const R_PEIMAGEOFF: RelocType = 101

// R_INITORDER specifies an ordering edge between two inittask records.
// (From one p..inittask record to another one.)
// This relocation does not apply any changes to the actual data, it is
// just used in the linker to order the inittask records appropriately.
export const R_INITORDER: RelocType = 102

// The R_DWTXTADDR_* family of relocations are effectively
// references to the .debug_addr entry for a given TEXT symbol
// corresponding to a Go function. Given a R_DWTXTADDR_* reloc
// applied to dwarf section S at offset O against sym F, the linker
// locates the .debug_addr entry for F (within its package) and
// writes the index of that entry to section S at offset O, using
// ULEB encoding, writing a number of bytes controlled by the
// suffix (e.g. for R_DWTXTADDR_U2 we write two bytes). Note
// also that .debug_addr indices are not finalized until link time;
// when the compiler creates a R_DWTXTADDR_* relocation the
// index payload will be left as zero (to be filled in later).
export const R_DWTXTADDR_U1: RelocType = 103

export const R_DWTXTADDR_U2: RelocType = 104

export const R_DWTXTADDR_U3: RelocType = 105

export const R_DWTXTADDR_U4: RelocType = 106

// R_WEAK marks the relocation as a weak reference.
// A weak relocation does not make the symbol it refers to reachable,
// and is only honored by the linker if the symbol is in some other way
// reachable.
export const R_WEAK = -1 << 15

export const R_WEAKADDR = R_WEAK | R_ADDR

export const R_WEAKADDROFF = R_WEAK | R_ADDROFF

// RelocType.is_direct_call reports whether r is a relocation for a direct call.
// A direct call is a CALL instruction that takes the target address
// as an immediate. The address is embedded into the instruction(s), possibly
// with limited width. An indirect call is a CALL instruction that takes
// the target address in register or memory.
export function (r: RelocType).is_direct_call() -> boolean {
    when r is {
        R_CALL | R_CALLARM | R_CALLARM64 | R_CALLLOONG64 | R_CALLMIPS | R_CALLPOWER | R_RISCV_CALL | R_RISCV_JAL | R_RISCV_JAL_TRAMP => {
            return true
        }
    }
    return false
}

// RelocType.is_direct_jump reports whether r is a relocation for a direct jump.
// A direct jump is a JMP instruction that takes the target address
// as an immediate. The address is embedded into the instruction, possibly
// with limited width. An indirect jump is a JMP instruction that takes
// the target address in register or memory.
export function (r: RelocType).is_direct_jump() -> boolean {
    when r is {
        R_JMPMIPS => {
            return true
        }
    }
    return false
}

// RelocType.is_direct_call_or_jump reports whether r is a relocation for a direct
// call or a direct jump.
export function (r: RelocType).is_direct_call_or_jump() -> boolean {
    return r.is_direct_call() or r.is_direct_jump()
}

// RelocType.is_dw_txt_addr reports whether r is one of the several DWARF
// .debug_addr section indirect relocations.
export function (r: RelocType).is_dw_txt_addr() -> boolean {
    when r is {
        R_DWTXTADDR_U1 | R_DWTXTADDR_U2 | R_DWTXTADDR_U3 | R_DWTXTADDR_U4 => {
            return true
        }
        _ => {
            return false
        }
    }
}

// func_count_to_dw_txt_addr_flavor returns the correct DWARF .debug_addr
// section relocation to use when compiling a package with a total of
// fncount functions, along with the size of the ULEB128-encoded blob
// needed to store the eventual .debug_addr index.
export function func_count_to_dw_txt_addr_flavor(fncount: integer) -> (RelocType, integer) {
    when {
        fncount <= 127 => {
            return (R_DWTXTADDR_U1, 1)
        }
        fncount <= 16383 => {
            return (R_DWTXTADDR_U2, 2)
        }
        fncount <= 2097151 => {
            return (R_DWTXTADDR_U3, 3)
        }
        fncount <= 268435455 => {
            return (R_DWTXTADDR_U4, 4)
        }
        _ => {
            panic("package has more than 268435455 functions")
        }
    }
}

// dummy_dwarf_function_count_for_assembler returns a dummy value to be
// used for "total number of functions in the package" for use in the
// assembler (compiler does not call this function).
// Background/motivation: let's say we have a package P with some
// assembly functions (in "a.s") and some Go functions (in
// "b.go"). The compilation sequence used by the Go command will be:
// 1. run the assembler on a.s to generate a "symabis" file
// 2. run the compiler on b.go passing it the symabis file and generating a "go_defs.h" asm header
// 3. run the assembler on a.s passing it an include dir with the generated "go_defs.h" file
// When the compiler runs, it can easily determine the total function
// count for the package (for use with FuncCountToDwTxtAddrFlavor
// above) by counting defined Go funcs and looking at the symabis
// file. With the assembler however there is no easy way for it to
// figure out the total number of Go source funcs. To keep things
// simple, we instead just use a dummy total function count while
// running the assembler that will guarantee we pick a relocation
// flavor that will work for any package size.
export function dummy_dwarf_function_count_for_assembler() -> integer {
    return 9999999
}

// RelocType.dw_txt_addr_reloc_params returns the maximum number of functions per
// package supported for the DWARF .debug_addr relocation variant r,
// along with the number of bytes it takes up in encoded form.
export function (r: RelocType).dw_txt_addr_reloc_params() -> (integer, integer) {
    when r is {
        R_DWTXTADDR_U1 => {
            return (0x7f, 1)
        }
        R_DWTXTADDR_U2 => {
            return (0x3fff, 2)
        }
        R_DWTXTADDR_U3 => {
            return (0x1fffff, 3)
        }
        R_DWTXTADDR_U4 => {
            return (0xfffffff, 4)
        }
        _ => {
            panic("not a dwtxtaddr relocation")
        }
    }
}
