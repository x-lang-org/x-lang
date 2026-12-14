// 
// * ELF constants and data structures
// *
// * Derived from:
// * $FreeBSD: src/sys/sys/elf32.h,v 1.8.14.1 2005/12/30 22:13:58 marcel Exp $
// * $FreeBSD: src/sys/sys/elf64.h,v 1.10.14.1 2005/12/30 22:13:58 marcel Exp $
// * $FreeBSD: src/sys/sys/elf_common.h,v 1.15.8.1 2005/12/30 22:13:58 marcel Exp $
// * $FreeBSD: src/sys/alpha/include/elf.h,v 1.14 2003/09/25 01:10:22 peter Exp $
// * $FreeBSD: src/sys/amd64/include/elf.h,v 1.18 2004/08/03 08:21:48 dfr Exp $
// * $FreeBSD: src/sys/arm/include/elf.h,v 1.5.2.1 2006/06/30 21:42:52 cognet Exp $
// * $FreeBSD: src/sys/i386/include/elf.h,v 1.16 2004/08/02 19:12:17 dfr Exp $
// * $FreeBSD: src/sys/powerpc/include/elf.h,v 1.7 2004/11/02 09:47:01 ssouhlal Exp $
// * $FreeBSD: src/sys/sparc64/include/elf.h,v 1.12 2003/09/25 01:10:26 peter Exp $
// * "System V ABI" (http://www.sco.com/developers/gabi/latest/ch4.eheader.html)
// * "ELF for the ARM® 64-bit Architecture (AArch64)" (ARM IHI 0056B)
// * "RISC-V ELF psABI specification" (https://github.com/riscv-non-isa/riscv-elf-psabi-doc/blob/master/riscv-elf.adoc)
// * llvm/BinaryFormat/ELF.h - ELF constants and structures
// *
// * Copyright (c) 1996-1998 John D. Polstra.  All rights reserved.
// * Copyright (c) 2001 David E. O'Brien
// * Portions Copyright 2009 The Go Authors. All rights reserved.
// *
// * Redistribution and use in source and binary forms, with or without
// * modification, are permitted provided that the following conditions
// * are met:
// * 1. Redistributions of source code must retain the above copyright
// *    notice, this list of conditions and the following disclaimer.
// * 2. Redistributions in binary form must reproduce the above copyright
// *    notice, this list of conditions and the following disclaimer in the
// *    documentation and/or other materials provided with the distribution.
// *
// * THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
// * ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
// * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
// * ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
// * FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
// * DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
// * OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
// * HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
// * LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
// * OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
// * SUCH DAMAGE.
// 

// Translated from go1.27.5 src/debug/elf/elf.go
module elf

import strconv

export const EI_CLASS = 4

export const EI_DATA = 5

export const EI_VERSION = 6

export const EI_OSABI = 7

export const EI_ABIVERSION = 8

export const EI_PAD = 9

export const EI_NIDENT = 16

// Initial magic number for ELF files.
export const ELFMAG = "\177ELF"

// Version is found in Header.Ident`EI_VERSION` and Header.Version.
export type Version = byte

export const EV_NONE: Version = 0

export const EV_CURRENT: Version = 1

let version_strings: [IntName] = [IntName { i: 0, s: "EV_NONE" }, IntName { i: 1, s: "EV_CURRENT" }]

export function (i: Version).string() -> string {
    return string_name(i as uint32, version_strings, false)
}

export function (i: Version).go_string() -> string {
    return string_name(i as uint32, version_strings, true)
}

// Class is found in Header.Ident`EI_CLASS` and Header.Class.
export type Class = byte

export const ELFCLASSNONE: Class = 0

export const ELFCLASS32: Class = 1

export const ELFCLASS64: Class = 2

let class_strings: [IntName] = [IntName { i: 0, s: "ELFCLASSNONE" }, IntName { i: 1, s: "ELFCLASS32" }, IntName { i: 2, s: "ELFCLASS64" }]

export function (i: Class).string() -> string {
    return string_name(i as uint32, class_strings, false)
}

export function (i: Class).go_string() -> string {
    return string_name(i as uint32, class_strings, true)
}

// Data is found in Header.Ident`EI_DATA` and Header.Data.
export type Data = byte

export const ELFDATANONE: Data = 0

export const ELFDATA2_LSB: Data = 1

export const ELFDATA2_MSB: Data = 2

let data_strings: [IntName] = [IntName { i: 0, s: "ELFDATANONE" }, IntName { i: 1, s: "ELFDATA2LSB" }, IntName { i: 2, s: "ELFDATA2MSB" }]

export function (i: Data).string() -> string {
    return string_name(i as uint32, data_strings, false)
}

export function (i: Data).go_string() -> string {
    return string_name(i as uint32, data_strings, true)
}

// OSABI is found in Header.Ident`EI_OSABI` and Header.OSABI.
export type OSABI = byte

export const ELFOSABI_NONE: OSABI = 0

export const ELFOSABI_HPUX: OSABI = 1

export const ELFOSABI_NETBSD: OSABI = 2

export const ELFOSABI_LINUX: OSABI = 3

export const ELFOSABI_HURD: OSABI = 4

export const ELFOSABI_86_OPEN: OSABI = 5

export const ELFOSABI_SOLARIS: OSABI = 6

export const ELFOSABI_AIX: OSABI = 7

export const ELFOSABI_IRIX: OSABI = 8

export const ELFOSABI_FREEBSD: OSABI = 9

export const ELFOSABI_TRU64: OSABI = 10

export const ELFOSABI_MODESTO: OSABI = 11

export const ELFOSABI_OPENBSD: OSABI = 12

export const ELFOSABI_OPENVMS: OSABI = 13

export const ELFOSABI_NSK: OSABI = 14

export const ELFOSABI_AROS: OSABI = 15

export const ELFOSABI_FENIXOS: OSABI = 16

export const ELFOSABI_CLOUDABI: OSABI = 17

export const ELFOSABI_ARM: OSABI = 97

export const ELFOSABI_STANDALONE: OSABI = 255

let osabi_strings: [IntName] = [
    IntName { i: 0, s: "ELFOSABI_NONE" }, IntName { i: 1, s: "ELFOSABI_HPUX" },
    IntName { i: 2, s: "ELFOSABI_NETBSD" }, IntName { i: 3, s: "ELFOSABI_LINUX" },
    IntName { i: 4, s: "ELFOSABI_HURD" }, IntName { i: 5, s: "ELFOSABI_86OPEN" },
    IntName { i: 6, s: "ELFOSABI_SOLARIS" }, IntName { i: 7, s: "ELFOSABI_AIX" },
    IntName { i: 8, s: "ELFOSABI_IRIX" }, IntName { i: 9, s: "ELFOSABI_FREEBSD" },
    IntName { i: 10, s: "ELFOSABI_TRU64" }, IntName { i: 11, s: "ELFOSABI_MODESTO" },
    IntName { i: 12, s: "ELFOSABI_OPENBSD" }, IntName { i: 13, s: "ELFOSABI_OPENVMS" },
    IntName { i: 14, s: "ELFOSABI_NSK" }, IntName { i: 15, s: "ELFOSABI_AROS" },
    IntName { i: 16, s: "ELFOSABI_FENIXOS" }, IntName { i: 17, s: "ELFOSABI_CLOUDABI" },
    IntName { i: 97, s: "ELFOSABI_ARM" }, IntName { i: 255, s: "ELFOSABI_STANDALONE" }
]

export function (i: OSABI).string() -> string {
    return string_name(i as uint32, osabi_strings, false)
}

export function (i: OSABI).go_string() -> string {
    return string_name(i as uint32, osabi_strings, true)
}

// Type is found in Header.Type.
export type Type = uint16

export const ET_NONE: Type = 0

export const ET_REL: Type = 1

export const ET_EXEC: Type = 2

export const ET_DYN: Type = 3

export const ET_CORE: Type = 4

export const ET_LOOS: Type = 0xfe00

export const ET_HIOS: Type = 0xfeff

export const ET_LOPROC: Type = 0xff00

export const ET_HIPROC: Type = 0xffff

let type_strings: [IntName] = [
    IntName { i: 0, s: "ET_NONE" }, IntName { i: 1, s: "ET_REL" },
    IntName { i: 2, s: "ET_EXEC" }, IntName { i: 3, s: "ET_DYN" },
    IntName { i: 4, s: "ET_CORE" }, IntName { i: 0xfe00, s: "ET_LOOS" },
    IntName { i: 0xfeff, s: "ET_HIOS" }, IntName { i: 0xff00, s: "ET_LOPROC" },
    IntName { i: 0xffff, s: "ET_HIPROC" }
]

export function (i: Type).string() -> string {
    return string_name(i as uint32, type_strings, false)
}

export function (i: Type).go_string() -> string {
    return string_name(i as uint32, type_strings, true)
}

// Machine is found in Header.Machine.
export type Machine = uint16

export const EM_NONE: Machine = 0

export const EM_M32: Machine = 1

export const EM_SPARC: Machine = 2

export const EM_386: Machine = 3

export const EM_68_K: Machine = 4

export const EM_88_K: Machine = 5

export const EM_860: Machine = 7

export const EM_MIPS: Machine = 8

export const EM_S370: Machine = 9

export const EM_MIPS_RS3_LE: Machine = 10

export const EM_PARISC: Machine = 15

export const EM_VPP500: Machine = 17

export const EM_SPARC32_PLUS: Machine = 18

export const EM_960: Machine = 19

export const EM_PPC: Machine = 20

export const EM_PPC64: Machine = 21

export const EM_S390: Machine = 22

export const EM_V800: Machine = 36

export const EM_FR20: Machine = 37

export const EM_RH32: Machine = 38

export const EM_RCE: Machine = 39

export const EM_ARM: Machine = 40

export const EM_SH: Machine = 42

export const EM_SPARCV9: Machine = 43

export const EM_TRICORE: Machine = 44

export const EM_ARC: Machine = 45

export const EM_H8_300: Machine = 46

export const EM_H8_300_H: Machine = 47

export const EM_H8_S: Machine = 48

export const EM_H8_500: Machine = 49

export const EM_IA_64: Machine = 50

export const EM_MIPS_X: Machine = 51

export const EM_COLDFIRE: Machine = 52

export const EM_68_HC12: Machine = 53

export const EM_MMA: Machine = 54

export const EM_PCP: Machine = 55

export const EM_NCPU: Machine = 56

export const EM_NDR1: Machine = 57

export const EM_STARCORE: Machine = 58

export const EM_ME16: Machine = 59

export const EM_ST100: Machine = 60

export const EM_TINYJ: Machine = 61

export const EM_X86_64: Machine = 62

export const EM_PDSP: Machine = 63

export const EM_PDP10: Machine = 64

export const EM_PDP11: Machine = 65

export const EM_FX66: Machine = 66

export const EM_ST9_PLUS: Machine = 67

export const EM_ST7: Machine = 68

export const EM_68_HC16: Machine = 69

export const EM_68_HC11: Machine = 70

export const EM_68_HC08: Machine = 71

export const EM_68_HC05: Machine = 72

export const EM_SVX: Machine = 73

export const EM_ST19: Machine = 74

export const EM_VAX: Machine = 75

export const EM_CRIS: Machine = 76

export const EM_JAVELIN: Machine = 77

export const EM_FIREPATH: Machine = 78

export const EM_ZSP: Machine = 79

export const EM_MMIX: Machine = 80

export const EM_HUANY: Machine = 81

export const EM_PRISM: Machine = 82

export const EM_AVR: Machine = 83

export const EM_FR30: Machine = 84

export const EM_D10_V: Machine = 85

export const EM_D30_V: Machine = 86

export const EM_V850: Machine = 87

export const EM_M32_R: Machine = 88

export const EM_MN10300: Machine = 89

export const EM_MN10200: Machine = 90

export const EM_PJ: Machine = 91

export const EM_OPENRISC: Machine = 92

export const EM_ARC_COMPACT: Machine = 93

export const EM_XTENSA: Machine = 94

export const EM_VIDEOCORE: Machine = 95

export const EM_TMM_GPP: Machine = 96

export const EM_NS32_K: Machine = 97

export const EM_TPC: Machine = 98

export const EM_SNP1_K: Machine = 99

export const EM_ST200: Machine = 100

export const EM_IP2_K: Machine = 101

export const EM_MAX: Machine = 102

export const EM_CR: Machine = 103

export const EM_F2_MC16: Machine = 104

export const EM_MSP430: Machine = 105

export const EM_BLACKFIN: Machine = 106

export const EM_SE_C33: Machine = 107

export const EM_SEP: Machine = 108

export const EM_ARCA: Machine = 109

export const EM_UNICORE: Machine = 110

export const EM_EXCESS: Machine = 111

export const EM_DXP: Machine = 112

export const EM_ALTERA_NIOS2: Machine = 113

export const EM_CRX: Machine = 114

export const EM_XGATE: Machine = 115

export const EM_C166: Machine = 116

export const EM_M16_C: Machine = 117

export const EM_DSPIC30_F: Machine = 118

export const EM_CE: Machine = 119

export const EM_M32_C: Machine = 120

export const EM_TSK3000: Machine = 131

export const EM_RS08: Machine = 132

export const EM_SHARC: Machine = 133

export const EM_ECOG2: Machine = 134

export const EM_SCORE7: Machine = 135

export const EM_DSP24: Machine = 136

export const EM_VIDEOCORE3: Machine = 137

export const EM_LATTICEMICO32: Machine = 138

export const EM_SE_C17: Machine = 139

export const EM_TI_C6000: Machine = 140

export const EM_TI_C2000: Machine = 141

export const EM_TI_C5500: Machine = 142

export const EM_TI_ARP32: Machine = 143

export const EM_TI_PRU: Machine = 144

export const EM_MMDSP_PLUS: Machine = 160

export const EM_CYPRESS_M8_C: Machine = 161

export const EM_R32_C: Machine = 162

export const EM_TRIMEDIA: Machine = 163

export const EM_QDSP6: Machine = 164

export const EM_8051: Machine = 165

export const EM_STXP7_X: Machine = 166

export const EM_NDS32: Machine = 167

export const EM_ECOG1: Machine = 168

export const EM_ECOG1_X: Machine = 168

export const EM_MAXQ30: Machine = 169

export const EM_XIMO16: Machine = 170

export const EM_MANIK: Machine = 171

export const EM_CRAYNV2: Machine = 172

export const EM_RX: Machine = 173

export const EM_METAG: Machine = 174

export const EM_MCST_ELBRUS: Machine = 175

export const EM_ECOG16: Machine = 176

export const EM_CR16: Machine = 177

export const EM_ETPU: Machine = 178

export const EM_SLE9_X: Machine = 179

export const EM_L10_M: Machine = 180

export const EM_K10_M: Machine = 181

export const EM_AARCH64: Machine = 183

export const EM_AVR32: Machine = 185

export const EM_STM8: Machine = 186

export const EM_TILE64: Machine = 187

export const EM_TILEPRO: Machine = 188

export const EM_MICROBLAZE: Machine = 189

export const EM_CUDA: Machine = 190

export const EM_TILEGX: Machine = 191

export const EM_CLOUDSHIELD: Machine = 192

export const EM_COREA_1_ST: Machine = 193

export const EM_COREA_2_ND: Machine = 194

export const EM_ARC_COMPACT2: Machine = 195

export const EM_OPEN8: Machine = 196

export const EM_RL78: Machine = 197

export const EM_VIDEOCORE5: Machine = 198

export const EM_78_KOR: Machine = 199

export const EM_56800_EX: Machine = 200

export const EM_BA1: Machine = 201

export const EM_BA2: Machine = 202

export const EM_XCORE: Machine = 203

export const EM_MCHP_PIC: Machine = 204

export const EM_INTEL205: Machine = 205

export const EM_INTEL206: Machine = 206

export const EM_INTEL207: Machine = 207

export const EM_INTEL208: Machine = 208

export const EM_INTEL209: Machine = 209

export const EM_KM32: Machine = 210

export const EM_KMX32: Machine = 211

export const EM_KMX16: Machine = 212

export const EM_KMX8: Machine = 213

export const EM_KVARC: Machine = 214

export const EM_CDP: Machine = 215

export const EM_COGE: Machine = 216

export const EM_COOL: Machine = 217

export const EM_NORC: Machine = 218

export const EM_CSR_KALIMBA: Machine = 219

export const EM_Z80: Machine = 220

export const EM_VISIUM: Machine = 221

export const EM_FT32: Machine = 222

export const EM_MOXIE: Machine = 223

export const EM_AMDGPU: Machine = 224

export const EM_RISCV: Machine = 243

export const EM_LANAI: Machine = 244

export const EM_BPF: Machine = 247

export const EM_LOONGARCH: Machine = 258

// Non-standard or deprecated.
export const EM_486: Machine = 6

export const EM_MIPS_RS4_BE: Machine = 10

export const EM_ALPHA_STD: Machine = 41

export const EM_ALPHA: Machine = 0x9026

let machine_strings: [IntName] = [
    IntName { i: 0, s: "EM_NONE" }, IntName { i: 1, s: "EM_M32" },
    IntName { i: 2, s: "EM_SPARC" }, IntName { i: 3, s: "EM_386" },
    IntName { i: 4, s: "EM_68K" }, IntName { i: 5, s: "EM_88K" },
    IntName { i: 7, s: "EM_860" }, IntName { i: 8, s: "EM_MIPS" },
    IntName { i: 9, s: "EM_S370" }, IntName { i: 10, s: "EM_MIPS_RS3_LE" },
    IntName { i: 15, s: "EM_PARISC" }, IntName { i: 17, s: "EM_VPP500" },
    IntName { i: 18, s: "EM_SPARC32PLUS" }, IntName { i: 19, s: "EM_960" },
    IntName { i: 20, s: "EM_PPC" }, IntName { i: 21, s: "EM_PPC64" },
    IntName { i: 22, s: "EM_S390" }, IntName { i: 36, s: "EM_V800" },
    IntName { i: 37, s: "EM_FR20" }, IntName { i: 38, s: "EM_RH32" },
    IntName { i: 39, s: "EM_RCE" }, IntName { i: 40, s: "EM_ARM" },
    IntName { i: 42, s: "EM_SH" }, IntName { i: 43, s: "EM_SPARCV9" },
    IntName { i: 44, s: "EM_TRICORE" }, IntName { i: 45, s: "EM_ARC" },
    IntName { i: 46, s: "EM_H8_300" }, IntName { i: 47, s: "EM_H8_300H" },
    IntName { i: 48, s: "EM_H8S" }, IntName { i: 49, s: "EM_H8_500" },
    IntName { i: 50, s: "EM_IA_64" }, IntName { i: 51, s: "EM_MIPS_X" },
    IntName { i: 52, s: "EM_COLDFIRE" }, IntName { i: 53, s: "EM_68HC12" },
    IntName { i: 54, s: "EM_MMA" }, IntName { i: 55, s: "EM_PCP" },
    IntName { i: 56, s: "EM_NCPU" }, IntName { i: 57, s: "EM_NDR1" },
    IntName { i: 58, s: "EM_STARCORE" }, IntName { i: 59, s: "EM_ME16" },
    IntName { i: 60, s: "EM_ST100" }, IntName { i: 61, s: "EM_TINYJ" },
    IntName { i: 62, s: "EM_X86_64" }, IntName { i: 63, s: "EM_PDSP" },
    IntName { i: 64, s: "EM_PDP10" }, IntName { i: 65, s: "EM_PDP11" },
    IntName { i: 66, s: "EM_FX66" }, IntName { i: 67, s: "EM_ST9PLUS" },
    IntName { i: 68, s: "EM_ST7" }, IntName { i: 69, s: "EM_68HC16" },
    IntName { i: 70, s: "EM_68HC11" }, IntName { i: 71, s: "EM_68HC08" },
    IntName { i: 72, s: "EM_68HC05" }, IntName { i: 73, s: "EM_SVX" },
    IntName { i: 74, s: "EM_ST19" }, IntName { i: 75, s: "EM_VAX" },
    IntName { i: 76, s: "EM_CRIS" }, IntName { i: 77, s: "EM_JAVELIN" },
    IntName { i: 78, s: "EM_FIREPATH" }, IntName { i: 79, s: "EM_ZSP" },
    IntName { i: 80, s: "EM_MMIX" }, IntName { i: 81, s: "EM_HUANY" },
    IntName { i: 82, s: "EM_PRISM" }, IntName { i: 83, s: "EM_AVR" },
    IntName { i: 84, s: "EM_FR30" }, IntName { i: 85, s: "EM_D10V" },
    IntName { i: 86, s: "EM_D30V" }, IntName { i: 87, s: "EM_V850" },
    IntName { i: 88, s: "EM_M32R" }, IntName { i: 89, s: "EM_MN10300" },
    IntName { i: 90, s: "EM_MN10200" }, IntName { i: 91, s: "EM_PJ" },
    IntName { i: 92, s: "EM_OPENRISC" }, IntName { i: 93, s: "EM_ARC_COMPACT" },
    IntName { i: 94, s: "EM_XTENSA" }, IntName { i: 95, s: "EM_VIDEOCORE" },
    IntName { i: 96, s: "EM_TMM_GPP" }, IntName { i: 97, s: "EM_NS32K" },
    IntName { i: 98, s: "EM_TPC" }, IntName { i: 99, s: "EM_SNP1K" },
    IntName { i: 100, s: "EM_ST200" }, IntName { i: 101, s: "EM_IP2K" },
    IntName { i: 102, s: "EM_MAX" }, IntName { i: 103, s: "EM_CR" },
    IntName { i: 104, s: "EM_F2MC16" }, IntName { i: 105, s: "EM_MSP430" },
    IntName { i: 106, s: "EM_BLACKFIN" }, IntName { i: 107, s: "EM_SE_C33" },
    IntName { i: 108, s: "EM_SEP" }, IntName { i: 109, s: "EM_ARCA" },
    IntName { i: 110, s: "EM_UNICORE" }, IntName { i: 111, s: "EM_EXCESS" },
    IntName { i: 112, s: "EM_DXP" }, IntName { i: 113, s: "EM_ALTERA_NIOS2" },
    IntName { i: 114, s: "EM_CRX" }, IntName { i: 115, s: "EM_XGATE" },
    IntName { i: 116, s: "EM_C166" }, IntName { i: 117, s: "EM_M16C" },
    IntName { i: 118, s: "EM_DSPIC30F" }, IntName { i: 119, s: "EM_CE" },
    IntName { i: 120, s: "EM_M32C" }, IntName { i: 131, s: "EM_TSK3000" },
    IntName { i: 132, s: "EM_RS08" }, IntName { i: 133, s: "EM_SHARC" },
    IntName { i: 134, s: "EM_ECOG2" }, IntName { i: 135, s: "EM_SCORE7" },
    IntName { i: 136, s: "EM_DSP24" }, IntName { i: 137, s: "EM_VIDEOCORE3" },
    IntName { i: 138, s: "EM_LATTICEMICO32" }, IntName { i: 139, s: "EM_SE_C17" },
    IntName { i: 140, s: "EM_TI_C6000" }, IntName { i: 141, s: "EM_TI_C2000" },
    IntName { i: 142, s: "EM_TI_C5500" }, IntName { i: 143, s: "EM_TI_ARP32" },
    IntName { i: 144, s: "EM_TI_PRU" }, IntName { i: 160, s: "EM_MMDSP_PLUS" },
    IntName { i: 161, s: "EM_CYPRESS_M8C" }, IntName { i: 162, s: "EM_R32C" },
    IntName { i: 163, s: "EM_TRIMEDIA" }, IntName { i: 164, s: "EM_QDSP6" },
    IntName { i: 165, s: "EM_8051" }, IntName { i: 166, s: "EM_STXP7X" },
    IntName { i: 167, s: "EM_NDS32" }, IntName { i: 168, s: "EM_ECOG1" },
    IntName { i: 168, s: "EM_ECOG1X" }, IntName { i: 169, s: "EM_MAXQ30" },
    IntName { i: 170, s: "EM_XIMO16" }, IntName { i: 171, s: "EM_MANIK" },
    IntName { i: 172, s: "EM_CRAYNV2" }, IntName { i: 173, s: "EM_RX" },
    IntName { i: 174, s: "EM_METAG" }, IntName { i: 175, s: "EM_MCST_ELBRUS" },
    IntName { i: 176, s: "EM_ECOG16" }, IntName { i: 177, s: "EM_CR16" },
    IntName { i: 178, s: "EM_ETPU" }, IntName { i: 179, s: "EM_SLE9X" },
    IntName { i: 180, s: "EM_L10M" }, IntName { i: 181, s: "EM_K10M" },
    IntName { i: 183, s: "EM_AARCH64" }, IntName { i: 185, s: "EM_AVR32" },
    IntName { i: 186, s: "EM_STM8" }, IntName { i: 187, s: "EM_TILE64" },
    IntName { i: 188, s: "EM_TILEPRO" }, IntName { i: 189, s: "EM_MICROBLAZE" },
    IntName { i: 190, s: "EM_CUDA" }, IntName { i: 191, s: "EM_TILEGX" },
    IntName { i: 192, s: "EM_CLOUDSHIELD" }, IntName { i: 193, s: "EM_COREA_1ST" },
    IntName { i: 194, s: "EM_COREA_2ND" }, IntName { i: 195, s: "EM_ARC_COMPACT2" },
    IntName { i: 196, s: "EM_OPEN8" }, IntName { i: 197, s: "EM_RL78" },
    IntName { i: 198, s: "EM_VIDEOCORE5" }, IntName { i: 199, s: "EM_78KOR" },
    IntName { i: 200, s: "EM_56800EX" }, IntName { i: 201, s: "EM_BA1" },
    IntName { i: 202, s: "EM_BA2" }, IntName { i: 203, s: "EM_XCORE" },
    IntName { i: 204, s: "EM_MCHP_PIC" }, IntName { i: 205, s: "EM_INTEL205" },
    IntName { i: 206, s: "EM_INTEL206" }, IntName { i: 207, s: "EM_INTEL207" },
    IntName { i: 208, s: "EM_INTEL208" }, IntName { i: 209, s: "EM_INTEL209" },
    IntName { i: 210, s: "EM_KM32" }, IntName { i: 211, s: "EM_KMX32" },
    IntName { i: 212, s: "EM_KMX16" }, IntName { i: 213, s: "EM_KMX8" },
    IntName { i: 214, s: "EM_KVARC" }, IntName { i: 215, s: "EM_CDP" },
    IntName { i: 216, s: "EM_COGE" }, IntName { i: 217, s: "EM_COOL" },
    IntName { i: 218, s: "EM_NORC" }, IntName { i: 219, s: "EM_CSR_KALIMBA " },
    IntName { i: 220, s: "EM_Z80 " }, IntName { i: 221, s: "EM_VISIUM " },
    IntName { i: 222, s: "EM_FT32 " }, IntName { i: 223, s: "EM_MOXIE" },
    IntName { i: 224, s: "EM_AMDGPU" }, IntName { i: 243, s: "EM_RISCV" },
    IntName { i: 244, s: "EM_LANAI" }, IntName { i: 247, s: "EM_BPF" },
    IntName { i: 258, s: "EM_LOONGARCH" }, IntName { i: 6, s: "EM_486" },
    IntName { i: 10, s: "EM_MIPS_RS4_BE" }, IntName { i: 41, s: "EM_ALPHA_STD" },
    IntName { i: 0x9026, s: "EM_ALPHA" }
]

export function (i: Machine).string() -> string {
    return string_name(i as uint32, machine_strings, false)
}

export function (i: Machine).go_string() -> string {
    return string_name(i as uint32, machine_strings, true)
}

// Special section indices.
export type SectionIndex = integer

export const SHN_UNDEF: SectionIndex = 0

export const SHN_LORESERVE: SectionIndex = 0xff00

export const SHN_LOPROC: SectionIndex = 0xff00

export const SHN_HIPROC: SectionIndex = 0xff1f

export const SHN_LOOS: SectionIndex = 0xff20

export const SHN_HIOS: SectionIndex = 0xff3f

export const SHN_ABS: SectionIndex = 0xfff1

export const SHN_COMMON: SectionIndex = 0xfff2

export const SHN_XINDEX: SectionIndex = 0xffff

export const SHN_HIRESERVE: SectionIndex = 0xffff

let shn_strings: [IntName] = [
    IntName { i: 0, s: "SHN_UNDEF" }, IntName { i: 0xff00, s: "SHN_LOPROC" },
    IntName { i: 0xff20, s: "SHN_LOOS" }, IntName { i: 0xfff1, s: "SHN_ABS" },
    IntName { i: 0xfff2, s: "SHN_COMMON" }, IntName { i: 0xffff, s: "SHN_XINDEX" }
]

export function (i: SectionIndex).string() -> string {
    return string_name(i as uint32, shn_strings, false)
}

export function (i: SectionIndex).go_string() -> string {
    return string_name(i as uint32, shn_strings, true)
}

// Section type.
export type SectionType = uint32

export const SHT_NULL: SectionType = 0

export const SHT_PROGBITS: SectionType = 1

export const SHT_SYMTAB: SectionType = 2

export const SHT_STRTAB: SectionType = 3

export const SHT_RELA: SectionType = 4

export const SHT_HASH: SectionType = 5

export const SHT_DYNAMIC: SectionType = 6

export const SHT_NOTE: SectionType = 7

export const SHT_NOBITS: SectionType = 8

export const SHT_REL: SectionType = 9

export const SHT_SHLIB: SectionType = 10

export const SHT_DYNSYM: SectionType = 11

export const SHT_INIT_ARRAY: SectionType = 14

export const SHT_FINI_ARRAY: SectionType = 15

export const SHT_PREINIT_ARRAY: SectionType = 16

export const SHT_GROUP: SectionType = 17

export const SHT_SYMTAB_SHNDX: SectionType = 18

export const SHT_LOOS: SectionType = 0x60000000

export const SHT_GNU_ATTRIBUTES: SectionType = 0x6ffffff5

export const SHT_GNU_HASH: SectionType = 0x6ffffff6

export const SHT_GNU_LIBLIST: SectionType = 0x6ffffff7

export const SHT_GNU_VERDEF: SectionType = 0x6ffffffd

export const SHT_GNU_VERNEED: SectionType = 0x6ffffffe

export const SHT_GNU_VERSYM: SectionType = 0x6fffffff

export const SHT_HIOS: SectionType = 0x6fffffff

export const SHT_LOPROC: SectionType = 0x70000000

export const SHT_RISCV_ATTRIBUTES: SectionType = 0x70000003

export const SHT_MIPS_ABIFLAGS: SectionType = 0x7000002a

export const SHT_HIPROC: SectionType = 0x7fffffff

export const SHT_LOUSER: SectionType = 0x80000000

export const SHT_HIUSER: SectionType = 0xffffffff

let sht_strings: [IntName] = [
    IntName { i: 0, s: "SHT_NULL" }, IntName { i: 1, s: "SHT_PROGBITS" },
    IntName { i: 2, s: "SHT_SYMTAB" }, IntName { i: 3, s: "SHT_STRTAB" },
    IntName { i: 4, s: "SHT_RELA" }, IntName { i: 5, s: "SHT_HASH" },
    IntName { i: 6, s: "SHT_DYNAMIC" }, IntName { i: 7, s: "SHT_NOTE" },
    IntName { i: 8, s: "SHT_NOBITS" }, IntName { i: 9, s: "SHT_REL" },
    IntName { i: 10, s: "SHT_SHLIB" }, IntName { i: 11, s: "SHT_DYNSYM" },
    IntName { i: 14, s: "SHT_INIT_ARRAY" }, IntName { i: 15, s: "SHT_FINI_ARRAY" },
    IntName { i: 16, s: "SHT_PREINIT_ARRAY" }, IntName { i: 17, s: "SHT_GROUP" },
    IntName { i: 18, s: "SHT_SYMTAB_SHNDX" }, IntName { i: 0x60000000, s: "SHT_LOOS" },
    IntName { i: 0x6ffffff5, s: "SHT_GNU_ATTRIBUTES" },
    IntName { i: 0x6ffffff6, s: "SHT_GNU_HASH" },
    IntName { i: 0x6ffffff7, s: "SHT_GNU_LIBLIST" },
    IntName { i: 0x6ffffffd, s: "SHT_GNU_VERDEF" },
    IntName { i: 0x6ffffffe, s: "SHT_GNU_VERNEED" },
    IntName { i: 0x6fffffff, s: "SHT_GNU_VERSYM" }, IntName { i: 0x70000000, s: "SHT_LOPROC" },
    IntName { i: 0x7000002a, s: "SHT_MIPS_ABIFLAGS" },
    IntName { i: 0x7fffffff, s: "SHT_HIPROC" }, IntName { i: 0x80000000, s: "SHT_LOUSER" },
    IntName { i: 0xffffffff, s: "SHT_HIUSER" }
]

export function (i: SectionType).string() -> string {
    return string_name(i as uint32, sht_strings, false)
}

export function (i: SectionType).go_string() -> string {
    return string_name(i as uint32, sht_strings, true)
}

// Section flags.
export type SectionFlag = uint32

export const SHF_WRITE: SectionFlag = 0x1

export const SHF_ALLOC: SectionFlag = 0x2

export const SHF_EXECINSTR: SectionFlag = 0x4

export const SHF_MERGE: SectionFlag = 0x10

export const SHF_STRINGS: SectionFlag = 0x20

export const SHF_INFO_LINK: SectionFlag = 0x40

export const SHF_LINK_ORDER: SectionFlag = 0x80

export const SHF_OS_NONCONFORMING: SectionFlag = 0x100

export const SHF_GROUP: SectionFlag = 0x200

export const SHF_TLS: SectionFlag = 0x400

export const SHF_COMPRESSED: SectionFlag = 0x800

export const SHF_MASKOS: SectionFlag = 0x0ff00000

export const SHF_MASKPROC: SectionFlag = 0xf0000000

let shf_strings: [IntName] = [
    IntName { i: 0x1, s: "SHF_WRITE" }, IntName { i: 0x2, s: "SHF_ALLOC" },
    IntName { i: 0x4, s: "SHF_EXECINSTR" }, IntName { i: 0x10, s: "SHF_MERGE" },
    IntName { i: 0x20, s: "SHF_STRINGS" }, IntName { i: 0x40, s: "SHF_INFO_LINK" },
    IntName { i: 0x80, s: "SHF_LINK_ORDER" }, IntName { i: 0x100, s: "SHF_OS_NONCONFORMING" },
    IntName { i: 0x200, s: "SHF_GROUP" }, IntName { i: 0x400, s: "SHF_TLS" },
    IntName { i: 0x800, s: "SHF_COMPRESSED" }
]

export function (i: SectionFlag).string() -> string {
    return flag_name(i as uint32, shf_strings, false)
}

export function (i: SectionFlag).go_string() -> string {
    return flag_name(i as uint32, shf_strings, true)
}

// Section compression type.
export type CompressionType = integer

export const COMPRESS_ZLIB: CompressionType = 1

export const COMPRESS_ZSTD: CompressionType = 2

export const COMPRESS_LOOS: CompressionType = 0x60000000

export const COMPRESS_HIOS: CompressionType = 0x6fffffff

export const COMPRESS_LOPROC: CompressionType = 0x70000000

export const COMPRESS_HIPROC: CompressionType = 0x7fffffff

let compression_strings: [IntName] = [
    IntName { i: 1, s: "COMPRESS_ZLIB" }, IntName { i: 2, s: "COMPRESS_ZSTD" },
    IntName { i: 0x60000000, s: "COMPRESS_LOOS" },
    IntName { i: 0x6fffffff, s: "COMPRESS_HIOS" },
    IntName { i: 0x70000000, s: "COMPRESS_LOPROC" },
    IntName { i: 0x7fffffff, s: "COMPRESS_HIPROC" }
]

export function (i: CompressionType).string() -> string {
    return string_name(i as uint32, compression_strings, false)
}

export function (i: CompressionType).go_string() -> string {
    return string_name(i as uint32, compression_strings, true)
}

// Prog.Type
export type ProgType = integer

export const PT_NULL: ProgType = 0

export const PT_LOAD: ProgType = 1

export const PT_DYNAMIC: ProgType = 2

export const PT_INTERP: ProgType = 3

export const PT_NOTE: ProgType = 4

export const PT_SHLIB: ProgType = 5

export const PT_PHDR: ProgType = 6

export const PT_TLS: ProgType = 7

export const PT_LOOS: ProgType = 0x60000000

export const PT_GNU_EH_FRAME: ProgType = 0x6474e550

export const PT_GNU_STACK: ProgType = 0x6474e551

export const PT_GNU_RELRO: ProgType = 0x6474e552

export const PT_GNU_PROPERTY: ProgType = 0x6474e553

export const PT_GNU_MBIND_LO: ProgType = 0x6474e555

export const PT_GNU_MBIND_HI: ProgType = 0x6474f554

export const PT_PAX_FLAGS: ProgType = 0x65041580

export const PT_OPENBSD_RANDOMIZE: ProgType = 0x65a3dbe6

export const PT_OPENBSD_WXNEEDED: ProgType = 0x65a3dbe7

export const PT_OPENBSD_NOBTCFI: ProgType = 0x65a3dbe8

export const PT_OPENBSD_BOOTDATA: ProgType = 0x65a41be6

export const PT_SUNW_EH_FRAME: ProgType = 0x6474e550

export const PT_SUNWSTACK: ProgType = 0x6ffffffb

export const PT_HIOS: ProgType = 0x6fffffff

export const PT_LOPROC: ProgType = 0x70000000

export const PT_ARM_ARCHEXT: ProgType = 0x70000000

export const PT_ARM_EXIDX: ProgType = 0x70000001

export const PT_AARCH64_ARCHEXT: ProgType = 0x70000000

export const PT_AARCH64_UNWIND: ProgType = 0x70000001

export const PT_MIPS_REGINFO: ProgType = 0x70000000

export const PT_MIPS_RTPROC: ProgType = 0x70000001

export const PT_MIPS_OPTIONS: ProgType = 0x70000002

export const PT_MIPS_ABIFLAGS: ProgType = 0x70000003

export const PT_RISCV_ATTRIBUTES: ProgType = 0x70000003

export const PT_S390_PGSTE: ProgType = 0x70000000

export const PT_HIPROC: ProgType = 0x7fffffff

let pt_strings: [IntName] = [
    IntName { i: 0, s: "PT_NULL" }, IntName { i: 1, s: "PT_LOAD" },
    IntName { i: 2, s: "PT_DYNAMIC" }, IntName { i: 3, s: "PT_INTERP" },
    IntName { i: 4, s: "PT_NOTE" }, IntName { i: 5, s: "PT_SHLIB" },
    IntName { i: 6, s: "PT_PHDR" }, IntName { i: 7, s: "PT_TLS" },
    IntName { i: 0x60000000, s: "PT_LOOS" }, IntName { i: 0x6474e550, s: "PT_GNU_EH_FRAME" },
    IntName { i: 0x6474e551, s: "PT_GNU_STACK" }, IntName { i: 0x6474e552, s: "PT_GNU_RELRO" },
    IntName { i: 0x6474e553, s: "PT_GNU_PROPERTY" },
    IntName { i: 0x65041580, s: "PT_PAX_FLAGS" },
    IntName { i: 0x65a3dbe6, s: "PT_OPENBSD_RANDOMIZE" },
    IntName { i: 0x65a3dbe7, s: "PT_OPENBSD_WXNEEDED" },
    IntName { i: 0x65a41be6, s: "PT_OPENBSD_BOOTDATA" },
    IntName { i: 0x6ffffffb, s: "PT_SUNWSTACK" }, IntName { i: 0x6fffffff, s: "PT_HIOS" },
    IntName { i: 0x70000000, s: "PT_LOPROC" }, IntName { i: 0x7fffffff, s: "PT_HIPROC" }
]

export function (i: ProgType).string() -> string {
    return string_name(i as uint32, pt_strings, false)
}

export function (i: ProgType).go_string() -> string {
    return string_name(i as uint32, pt_strings, true)
}

// Prog.Flag
export type ProgFlag = uint32

export const PF_X: ProgFlag = 0x1

export const PF_W: ProgFlag = 0x2

export const PF_R: ProgFlag = 0x4

export const PF_MASKOS: ProgFlag = 0x0ff00000

export const PF_MASKPROC: ProgFlag = 0xf0000000

let pf_strings: [IntName] = [IntName { i: 0x1, s: "PF_X" }, IntName { i: 0x2, s: "PF_W" }, IntName { i: 0x4, s: "PF_R" }]

export function (i: ProgFlag).string() -> string {
    return flag_name(i as uint32, pf_strings, false)
}

export function (i: ProgFlag).go_string() -> string {
    return flag_name(i as uint32, pf_strings, true)
}

// Dyn.Tag
export type DynTag = integer

export const DT_NULL: DynTag = 0

export const DT_NEEDED: DynTag = 1

export const DT_PLTRELSZ: DynTag = 2

export const DT_PLTGOT: DynTag = 3

export const DT_HASH: DynTag = 4

export const DT_STRTAB: DynTag = 5

export const DT_SYMTAB: DynTag = 6

export const DT_RELA: DynTag = 7

export const DT_RELASZ: DynTag = 8

export const DT_RELAENT: DynTag = 9

export const DT_STRSZ: DynTag = 10

export const DT_SYMENT: DynTag = 11

export const DT_INIT: DynTag = 12

export const DT_FINI: DynTag = 13

export const DT_SONAME: DynTag = 14

export const DT_RPATH: DynTag = 15

export const DT_SYMBOLIC: DynTag = 16

export const DT_REL: DynTag = 17

export const DT_RELSZ: DynTag = 18

export const DT_RELENT: DynTag = 19

export const DT_PLTREL: DynTag = 20

export const DT_DEBUG: DynTag = 21

export const DT_TEXTREL: DynTag = 22

export const DT_JMPREL: DynTag = 23

export const DT_BIND_NOW: DynTag = 24

export const DT_INIT_ARRAY: DynTag = 25

export const DT_FINI_ARRAY: DynTag = 26

export const DT_INIT_ARRAYSZ: DynTag = 27

export const DT_FINI_ARRAYSZ: DynTag = 28

export const DT_RUNPATH: DynTag = 29

export const DT_FLAGS: DynTag = 30

export const DT_ENCODING: DynTag = 32

export const DT_PREINIT_ARRAY: DynTag = 32

export const DT_PREINIT_ARRAYSZ: DynTag = 33

export const DT_SYMTAB_SHNDX: DynTag = 34

export const DT_LOOS: DynTag = 0x6000000d

export const DT_HIOS: DynTag = 0x6ffff000

export const DT_VALRNGLO: DynTag = 0x6ffffd00

export const DT_GNU_PRELINKED: DynTag = 0x6ffffdf5

export const DT_GNU_CONFLICTSZ: DynTag = 0x6ffffdf6

export const DT_GNU_LIBLISTSZ: DynTag = 0x6ffffdf7

export const DT_CHECKSUM: DynTag = 0x6ffffdf8

export const DT_PLTPADSZ: DynTag = 0x6ffffdf9

export const DT_MOVEENT: DynTag = 0x6ffffdfa

export const DT_MOVESZ: DynTag = 0x6ffffdfb

export const DT_FEATURE: DynTag = 0x6ffffdfc

export const DT_POSFLAG_1: DynTag = 0x6ffffdfd

export const DT_SYMINSZ: DynTag = 0x6ffffdfe

export const DT_SYMINENT: DynTag = 0x6ffffdff

export const DT_VALRNGHI: DynTag = 0x6ffffdff

export const DT_ADDRRNGLO: DynTag = 0x6ffffe00

export const DT_GNU_HASH: DynTag = 0x6ffffef5

export const DT_TLSDESC_PLT: DynTag = 0x6ffffef6

export const DT_TLSDESC_GOT: DynTag = 0x6ffffef7

export const DT_GNU_CONFLICT: DynTag = 0x6ffffef8

export const DT_GNU_LIBLIST: DynTag = 0x6ffffef9

export const DT_CONFIG: DynTag = 0x6ffffefa

export const DT_DEPAUDIT: DynTag = 0x6ffffefb

export const DT_AUDIT: DynTag = 0x6ffffefc

export const DT_PLTPAD: DynTag = 0x6ffffefd

export const DT_MOVETAB: DynTag = 0x6ffffefe

export const DT_SYMINFO: DynTag = 0x6ffffeff

export const DT_ADDRRNGHI: DynTag = 0x6ffffeff

export const DT_VERSYM: DynTag = 0x6ffffff0

export const DT_RELACOUNT: DynTag = 0x6ffffff9

export const DT_RELCOUNT: DynTag = 0x6ffffffa

export const DT_FLAGS_1: DynTag = 0x6ffffffb

export const DT_VERDEF: DynTag = 0x6ffffffc

export const DT_VERDEFNUM: DynTag = 0x6ffffffd

export const DT_VERNEED: DynTag = 0x6ffffffe

export const DT_VERNEEDNUM: DynTag = 0x6fffffff

export const DT_LOPROC: DynTag = 0x70000000

export const DT_MIPS_RLD_VERSION: DynTag = 0x70000001

export const DT_MIPS_TIME_STAMP: DynTag = 0x70000002

export const DT_MIPS_ICHECKSUM: DynTag = 0x70000003

export const DT_MIPS_IVERSION: DynTag = 0x70000004

export const DT_MIPS_FLAGS: DynTag = 0x70000005

export const DT_MIPS_BASE_ADDRESS: DynTag = 0x70000006

export const DT_MIPS_MSYM: DynTag = 0x70000007

export const DT_MIPS_CONFLICT: DynTag = 0x70000008

export const DT_MIPS_LIBLIST: DynTag = 0x70000009

export const DT_MIPS_LOCAL_GOTNO: DynTag = 0x7000000a

export const DT_MIPS_CONFLICTNO: DynTag = 0x7000000b

export const DT_MIPS_LIBLISTNO: DynTag = 0x70000010

export const DT_MIPS_SYMTABNO: DynTag = 0x70000011

export const DT_MIPS_UNREFEXTNO: DynTag = 0x70000012

export const DT_MIPS_GOTSYM: DynTag = 0x70000013

export const DT_MIPS_HIPAGENO: DynTag = 0x70000014

export const DT_MIPS_RLD_MAP: DynTag = 0x70000016

export const DT_MIPS_DELTA_CLASS: DynTag = 0x70000017

export const DT_MIPS_DELTA_CLASS_NO: DynTag = 0x70000018

export const DT_MIPS_DELTA_INSTANCE: DynTag = 0x70000019

export const DT_MIPS_DELTA_INSTANCE_NO: DynTag = 0x7000001a

export const DT_MIPS_DELTA_RELOC: DynTag = 0x7000001b

export const DT_MIPS_DELTA_RELOC_NO: DynTag = 0x7000001c

export const DT_MIPS_DELTA_SYM: DynTag = 0x7000001d

export const DT_MIPS_DELTA_SYM_NO: DynTag = 0x7000001e

export const DT_MIPS_DELTA_CLASSSYM: DynTag = 0x70000020

export const DT_MIPS_DELTA_CLASSSYM_NO: DynTag = 0x70000021

export const DT_MIPS_CXX_FLAGS: DynTag = 0x70000022

export const DT_MIPS_PIXIE_INIT: DynTag = 0x70000023

export const DT_MIPS_SYMBOL_LIB: DynTag = 0x70000024

export const DT_MIPS_LOCALPAGE_GOTIDX: DynTag = 0x70000025

export const DT_MIPS_LOCAL_GOTIDX: DynTag = 0x70000026

export const DT_MIPS_HIDDEN_GOTIDX: DynTag = 0x70000027

export const DT_MIPS_PROTECTED_GOTIDX: DynTag = 0x70000028

export const DT_MIPS_OPTIONS: DynTag = 0x70000029

export const DT_MIPS_INTERFACE: DynTag = 0x7000002a

export const DT_MIPS_DYNSTR_ALIGN: DynTag = 0x7000002b

export const DT_MIPS_INTERFACE_SIZE: DynTag = 0x7000002c

export const DT_MIPS_RLD_TEXT_RESOLVE_ADDR: DynTag = 0x7000002d

export const DT_MIPS_PERF_SUFFIX: DynTag = 0x7000002e

export const DT_MIPS_COMPACT_SIZE: DynTag = 0x7000002f

export const DT_MIPS_GP_VALUE: DynTag = 0x70000030

export const DT_MIPS_AUX_DYNAMIC: DynTag = 0x70000031

export const DT_MIPS_PLTGOT: DynTag = 0x70000032

export const DT_MIPS_RWPLT: DynTag = 0x70000034

export const DT_MIPS_RLD_MAP_REL: DynTag = 0x70000035

export const DT_PPC_GOT: DynTag = 0x70000000

export const DT_PPC_OPT: DynTag = 0x70000001

export const DT_PPC64_GLINK: DynTag = 0x70000000

export const DT_PPC64_OPD: DynTag = 0x70000001

export const DT_PPC64_OPDSZ: DynTag = 0x70000002

export const DT_PPC64_OPT: DynTag = 0x70000003

export const DT_SPARC_REGISTER: DynTag = 0x70000001

export const DT_AUXILIARY: DynTag = 0x7ffffffd

export const DT_USED: DynTag = 0x7ffffffe

export const DT_FILTER: DynTag = 0x7fffffff

export const DT_HIPROC: DynTag = 0x7fffffff

let dt_strings: [IntName] = [
    IntName { i: 0, s: "DT_NULL" }, IntName { i: 1, s: "DT_NEEDED" },
    IntName { i: 2, s: "DT_PLTRELSZ" }, IntName { i: 3, s: "DT_PLTGOT" },
    IntName { i: 4, s: "DT_HASH" }, IntName { i: 5, s: "DT_STRTAB" },
    IntName { i: 6, s: "DT_SYMTAB" }, IntName { i: 7, s: "DT_RELA" },
    IntName { i: 8, s: "DT_RELASZ" }, IntName { i: 9, s: "DT_RELAENT" },
    IntName { i: 10, s: "DT_STRSZ" }, IntName { i: 11, s: "DT_SYMENT" },
    IntName { i: 12, s: "DT_INIT" }, IntName { i: 13, s: "DT_FINI" },
    IntName { i: 14, s: "DT_SONAME" }, IntName { i: 15, s: "DT_RPATH" },
    IntName { i: 16, s: "DT_SYMBOLIC" }, IntName { i: 17, s: "DT_REL" },
    IntName { i: 18, s: "DT_RELSZ" }, IntName { i: 19, s: "DT_RELENT" },
    IntName { i: 20, s: "DT_PLTREL" }, IntName { i: 21, s: "DT_DEBUG" },
    IntName { i: 22, s: "DT_TEXTREL" }, IntName { i: 23, s: "DT_JMPREL" },
    IntName { i: 24, s: "DT_BIND_NOW" }, IntName { i: 25, s: "DT_INIT_ARRAY" },
    IntName { i: 26, s: "DT_FINI_ARRAY" }, IntName { i: 27, s: "DT_INIT_ARRAYSZ" },
    IntName { i: 28, s: "DT_FINI_ARRAYSZ" }, IntName { i: 29, s: "DT_RUNPATH" },
    IntName { i: 30, s: "DT_FLAGS" }, IntName { i: 32, s: "DT_ENCODING" },
    IntName { i: 32, s: "DT_PREINIT_ARRAY" }, IntName { i: 33, s: "DT_PREINIT_ARRAYSZ" },
    IntName { i: 34, s: "DT_SYMTAB_SHNDX" }, IntName { i: 0x6000000d, s: "DT_LOOS" },
    IntName { i: 0x6ffff000, s: "DT_HIOS" }, IntName { i: 0x6ffffd00, s: "DT_VALRNGLO" },
    IntName { i: 0x6ffffdf5, s: "DT_GNU_PRELINKED" },
    IntName { i: 0x6ffffdf6, s: "DT_GNU_CONFLICTSZ" },
    IntName { i: 0x6ffffdf7, s: "DT_GNU_LIBLISTSZ" },
    IntName { i: 0x6ffffdf8, s: "DT_CHECKSUM" }, IntName { i: 0x6ffffdf9, s: "DT_PLTPADSZ" },
    IntName { i: 0x6ffffdfa, s: "DT_MOVEENT" }, IntName { i: 0x6ffffdfb, s: "DT_MOVESZ" },
    IntName { i: 0x6ffffdfc, s: "DT_FEATURE" }, IntName { i: 0x6ffffdfd, s: "DT_POSFLAG_1" },
    IntName { i: 0x6ffffdfe, s: "DT_SYMINSZ" }, IntName { i: 0x6ffffdff, s: "DT_SYMINENT" },
    IntName { i: 0x6ffffdff, s: "DT_VALRNGHI" }, IntName { i: 0x6ffffe00, s: "DT_ADDRRNGLO" },
    IntName { i: 0x6ffffef5, s: "DT_GNU_HASH" },
    IntName { i: 0x6ffffef6, s: "DT_TLSDESC_PLT" },
    IntName { i: 0x6ffffef7, s: "DT_TLSDESC_GOT" },
    IntName { i: 0x6ffffef8, s: "DT_GNU_CONFLICT" },
    IntName { i: 0x6ffffef9, s: "DT_GNU_LIBLIST" }, IntName { i: 0x6ffffefa, s: "DT_CONFIG" },
    IntName { i: 0x6ffffefb, s: "DT_DEPAUDIT" }, IntName { i: 0x6ffffefc, s: "DT_AUDIT" },
    IntName { i: 0x6ffffefd, s: "DT_PLTPAD" }, IntName { i: 0x6ffffefe, s: "DT_MOVETAB" },
    IntName { i: 0x6ffffeff, s: "DT_SYMINFO" }, IntName { i: 0x6ffffeff, s: "DT_ADDRRNGHI" },
    IntName { i: 0x6ffffff0, s: "DT_VERSYM" }, IntName { i: 0x6ffffff9, s: "DT_RELACOUNT" },
    IntName { i: 0x6ffffffa, s: "DT_RELCOUNT" }, IntName { i: 0x6ffffffb, s: "DT_FLAGS_1" },
    IntName { i: 0x6ffffffc, s: "DT_VERDEF" }, IntName { i: 0x6ffffffd, s: "DT_VERDEFNUM" },
    IntName { i: 0x6ffffffe, s: "DT_VERNEED" }, IntName { i: 0x6fffffff, s: "DT_VERNEEDNUM" },
    IntName { i: 0x70000000, s: "DT_LOPROC" }, IntName { i: 0x7ffffffd, s: "DT_AUXILIARY" },
    IntName { i: 0x7ffffffe, s: "DT_USED" }, IntName { i: 0x7fffffff, s: "DT_FILTER" }
]

export function (i: DynTag).string() -> string {
    return string_name(i as uint32, dt_strings, false)
}

export function (i: DynTag).go_string() -> string {
    return string_name(i as uint32, dt_strings, true)
}

// DT_FLAGS values.
export type DynFlag = integer

export const DF_ORIGIN: DynFlag = 0x0001

export const DF_SYMBOLIC: DynFlag = 0x0002

export const DF_TEXTREL: DynFlag = 0x0004

export const DF_BIND_NOW: DynFlag = 0x0008

export const DF_STATIC_TLS: DynFlag = 0x0010

let dflag_strings: [IntName] = [
    IntName { i: 0x0001, s: "DF_ORIGIN" }, IntName { i: 0x0002, s: "DF_SYMBOLIC" },
    IntName { i: 0x0004, s: "DF_TEXTREL" }, IntName { i: 0x0008, s: "DF_BIND_NOW" },
    IntName { i: 0x0010, s: "DF_STATIC_TLS" }
]

export function (i: DynFlag).string() -> string {
    return flag_name(i as uint32, dflag_strings, false)
}

export function (i: DynFlag).go_string() -> string {
    return flag_name(i as uint32, dflag_strings, true)
}

// DT_FLAGS_1 values.
export type DynFlag1 = uint32

// Indicates that all relocations for this object must be processed before
// returning control to the program.
export const DF_1_NOW: DynFlag1 = 0x00000001

// Unused.
export const DF_1_GLOBAL: DynFlag1 = 0x00000002

// Indicates that the object is a member of a group.
export const DF_1_GROUP: DynFlag1 = 0x00000004

// Indicates that the object cannot be deleted from a process.
export const DF_1_NODELETE: DynFlag1 = 0x00000008

// Meaningful only for filters. Indicates that all associated filtees be
// processed immediately.
export const DF_1_LOADFLTR: DynFlag1 = 0x00000010

// Indicates that this object's initialization section be run before any other
// objects loaded.
export const DF_1_INITFIRST: DynFlag1 = 0x00000020

// Indicates that the object cannot be added to a running process with dlopen.
export const DF_1_NOOPEN: DynFlag1 = 0x00000040

// Indicates the object requires $ORIGIN processing.
export const DF_1_ORIGIN: DynFlag1 = 0x00000080

// Indicates that the object should use direct binding information.
export const DF_1_DIRECT: DynFlag1 = 0x00000100

// Unused.
export const DF_1_TRANS: DynFlag1 = 0x00000200

// Indicates that the objects symbol table is to interpose before all symbols
// except the primary load object, which is typically the executable.
export const DF_1_INTERPOSE: DynFlag1 = 0x00000400

// Indicates that the search for dependencies of this object ignores any
// default library search paths.
export const DF_1_NODEFLIB: DynFlag1 = 0x00000800

// Indicates that this object is not dumped by dldump. Candidates are objects
// with no relocations that might get included when generating alternative
// objects using.
export const DF_1_NODUMP: DynFlag1 = 0x00001000

// Identifies this object as a configuration alternative object generated by
// crle. Triggers the runtime linker to search for a configuration file $ORIGIN/ld.config.app-name.
export const DF_1_CONFALT: DynFlag1 = 0x00002000

// Meaningful only for filtees. Terminates a filters search for any
// further filtees.
export const DF_1_ENDFILTEE: DynFlag1 = 0x00004000

// Indicates that this object has displacement relocations applied.
export const DF_1_DISPRELDNE: DynFlag1 = 0x00008000

// Indicates that this object has displacement relocations pending.
export const DF_1_DISPRELPND: DynFlag1 = 0x00010000

// Indicates that this object contains symbols that cannot be directly
// bound to.
export const DF_1_NODIRECT: DynFlag1 = 0x00020000

// Reserved for internal use by the kernel runtime-linker.
export const DF_1_IGNMULDEF: DynFlag1 = 0x00040000

// Reserved for internal use by the kernel runtime-linker.
export const DF_1_NOKSYMS: DynFlag1 = 0x00080000

// Reserved for internal use by the kernel runtime-linker.
export const DF_1_NOHDR: DynFlag1 = 0x00100000

// Indicates that this object has been edited or has been modified since the
// objects original construction by the link-editor.
export const DF_1_EDITED: DynFlag1 = 0x00200000

// Reserved for internal use by the kernel runtime-linker.
export const DF_1_NORELOC: DynFlag1 = 0x00400000

// Indicates that the object contains individual symbols that should interpose
// before all symbols except the primary load object, which is typically the
// executable.
export const DF_1_SYMINTPOSE: DynFlag1 = 0x00800000

// Indicates that the executable requires global auditing.
export const DF_1_GLOBAUDIT: DynFlag1 = 0x01000000

// Indicates that the object defines, or makes reference to singleton symbols.
export const DF_1_SINGLETON: DynFlag1 = 0x02000000

// Indicates that the object is a stub.
export const DF_1_STUB: DynFlag1 = 0x04000000

// Indicates that the object is a position-independent executable.
export const DF_1_PIE: DynFlag1 = 0x08000000

// Indicates that the object is a kernel module.
export const DF_1_KMOD: DynFlag1 = 0x10000000

// Indicates that the object is a weak standard filter.
export const DF_1_WEAKFILTER: DynFlag1 = 0x20000000

// Unused.
export const DF_1_NOCOMMON: DynFlag1 = 0x40000000

let dflag1_strings: [IntName] = [
    IntName { i: 0x00000001, s: "DF_1_NOW" }, IntName { i: 0x00000002, s: "DF_1_GLOBAL" },
    IntName { i: 0x00000004, s: "DF_1_GROUP" }, IntName { i: 0x00000008, s: "DF_1_NODELETE" },
    IntName { i: 0x00000010, s: "DF_1_LOADFLTR" },
    IntName { i: 0x00000020, s: "DF_1_INITFIRST" },
    IntName { i: 0x00000040, s: "DF_1_NOOPEN" }, IntName { i: 0x00000080, s: "DF_1_ORIGIN" },
    IntName { i: 0x00000100, s: "DF_1_DIRECT" }, IntName { i: 0x00000200, s: "DF_1_TRANS" },
    IntName { i: 0x00000400, s: "DF_1_INTERPOSE" },
    IntName { i: 0x00000800, s: "DF_1_NODEFLIB" }, IntName { i: 0x00001000, s: "DF_1_NODUMP" },
    IntName { i: 0x00002000, s: "DF_1_CONFALT" },
    IntName { i: 0x00004000, s: "DF_1_ENDFILTEE" },
    IntName { i: 0x00008000, s: "DF_1_DISPRELDNE" },
    IntName { i: 0x00010000, s: "DF_1_DISPRELPND" },
    IntName { i: 0x00020000, s: "DF_1_NODIRECT" },
    IntName { i: 0x00040000, s: "DF_1_IGNMULDEF" },
    IntName { i: 0x00080000, s: "DF_1_NOKSYMS" }, IntName { i: 0x00100000, s: "DF_1_NOHDR" },
    IntName { i: 0x00200000, s: "DF_1_EDITED" }, IntName { i: 0x00400000, s: "DF_1_NORELOC" },
    IntName { i: 0x00800000, s: "DF_1_SYMINTPOSE" },
    IntName { i: 0x01000000, s: "DF_1_GLOBAUDIT" },
    IntName { i: 0x02000000, s: "DF_1_SINGLETON" }, IntName { i: 0x04000000, s: "DF_1_STUB" },
    IntName { i: 0x08000000, s: "DF_1_PIE" }, IntName { i: 0x10000000, s: "DF_1_KMOD" },
    IntName { i: 0x20000000, s: "DF_1_WEAKFILTER" },
    IntName { i: 0x40000000, s: "DF_1_NOCOMMON" }
]

export function (i: DynFlag1).string() -> string {
    return flag_name(i as uint32, dflag1_strings, false)
}

export function (i: DynFlag1).go_string() -> string {
    return flag_name(i as uint32, dflag1_strings, true)
}

// NType values; used in core files.
export type NType = integer

export const NT_PRSTATUS: NType = 1

export const NT_FPREGSET: NType = 2

export const NT_PRPSINFO: NType = 3

let ntype_strings: [IntName] = [IntName { i: 1, s: "NT_PRSTATUS" }, IntName { i: 2, s: "NT_FPREGSET" }, IntName { i: 3, s: "NT_PRPSINFO" }]

export function (i: NType).string() -> string {
    return string_name(i as uint32, ntype_strings, false)
}

export function (i: NType).go_string() -> string {
    return string_name(i as uint32, ntype_strings, true)
}

// Symbol Binding - ELFNN_ST_BIND - st_info
export type SymBind = integer

export const STB_LOCAL: SymBind = 0

export const STB_GLOBAL: SymBind = 1

export const STB_WEAK: SymBind = 2

export const STB_LOOS: SymBind = 10

export const STB_HIOS: SymBind = 12

export const STB_LOPROC: SymBind = 13

export const STB_HIPROC: SymBind = 15

let stb_strings: [IntName] = [
    IntName { i: 0, s: "STB_LOCAL" }, IntName { i: 1, s: "STB_GLOBAL" },
    IntName { i: 2, s: "STB_WEAK" }, IntName { i: 10, s: "STB_LOOS" },
    IntName { i: 12, s: "STB_HIOS" }, IntName { i: 13, s: "STB_LOPROC" },
    IntName { i: 15, s: "STB_HIPROC" }
]

export function (i: SymBind).string() -> string {
    return string_name(i as uint32, stb_strings, false)
}

export function (i: SymBind).go_string() -> string {
    return string_name(i as uint32, stb_strings, true)
}

// Symbol type - ELFNN_ST_TYPE - st_info
export type SymType = integer

export const STT_NOTYPE: SymType = 0

export const STT_OBJECT: SymType = 1

export const STT_FUNC: SymType = 2

export const STT_SECTION: SymType = 3

export const STT_FILE: SymType = 4

export const STT_COMMON: SymType = 5

export const STT_TLS: SymType = 6

export const STT_LOOS: SymType = 10

export const STT_HIOS: SymType = 12

export const STT_LOPROC: SymType = 13

export const STT_HIPROC: SymType = 15

// Non-standard symbol types.
export const STT_RELC: SymType = 8

export const STT_SRELC: SymType = 9

export const STT_GNU_IFUNC: SymType = 10

let stt_strings: [IntName] = [
    IntName { i: 0, s: "STT_NOTYPE" }, IntName { i: 1, s: "STT_OBJECT" },
    IntName { i: 2, s: "STT_FUNC" }, IntName { i: 3, s: "STT_SECTION" },
    IntName { i: 4, s: "STT_FILE" }, IntName { i: 5, s: "STT_COMMON" },
    IntName { i: 6, s: "STT_TLS" }, IntName { i: 8, s: "STT_RELC" },
    IntName { i: 9, s: "STT_SRELC" }, IntName { i: 10, s: "STT_LOOS" },
    IntName { i: 12, s: "STT_HIOS" }, IntName { i: 13, s: "STT_LOPROC" },
    IntName { i: 15, s: "STT_HIPROC" }
]

export function (i: SymType).string() -> string {
    return string_name(i as uint32, stt_strings, false)
}

export function (i: SymType).go_string() -> string {
    return string_name(i as uint32, stt_strings, true)
}

// Symbol visibility - ELFNN_ST_VISIBILITY - st_other
export type SymVis = integer

export const STV_DEFAULT: SymVis = 0x0

export const STV_INTERNAL: SymVis = 0x1

export const STV_HIDDEN: SymVis = 0x2

export const STV_PROTECTED: SymVis = 0x3

let stv_strings: [IntName] = [IntName { i: 0x0, s: "STV_DEFAULT" }, IntName { i: 0x1, s: "STV_INTERNAL" }, IntName { i: 0x2, s: "STV_HIDDEN" }, IntName { i: 0x3, s: "STV_PROTECTED" }]

export function (i: SymVis).string() -> string {
    return string_name(i as uint32, stv_strings, false)
}

export function (i: SymVis).go_string() -> string {
    return string_name(i as uint32, stv_strings, true)
}

// Relocation types for x86-64.
export type R_X86_64 = integer

export const R_X86_64_NONE: R_X86_64 = 0

export const R_X86_64_64: R_X86_64 = 1

export const R_X86_64_PC32: R_X86_64 = 2

export const R_X86_64_GOT32: R_X86_64 = 3

export const R_X86_64_PLT32: R_X86_64 = 4

export const R_X86_64_COPY: R_X86_64 = 5

export const R_X86_64_GLOB_DAT: R_X86_64 = 6

export const R_X86_64_JMP_SLOT: R_X86_64 = 7

export const R_X86_64_RELATIVE: R_X86_64 = 8

export const R_X86_64_GOTPCREL: R_X86_64 = 9

export const R_X86_64_32: R_X86_64 = 10

export const R_X86_64_32_S: R_X86_64 = 11

export const R_X86_64_16: R_X86_64 = 12

export const R_X86_64_PC16: R_X86_64 = 13

export const R_X86_64_8: R_X86_64 = 14

export const R_X86_64_PC8: R_X86_64 = 15

export const R_X86_64_DTPMOD64: R_X86_64 = 16

export const R_X86_64_DTPOFF64: R_X86_64 = 17

export const R_X86_64_TPOFF64: R_X86_64 = 18

export const R_X86_64_TLSGD: R_X86_64 = 19

export const R_X86_64_TLSLD: R_X86_64 = 20

export const R_X86_64_DTPOFF32: R_X86_64 = 21

export const R_X86_64_GOTTPOFF: R_X86_64 = 22

export const R_X86_64_TPOFF32: R_X86_64 = 23

export const R_X86_64_PC64: R_X86_64 = 24

export const R_X86_64_GOTOFF64: R_X86_64 = 25

export const R_X86_64_GOTPC32: R_X86_64 = 26

export const R_X86_64_GOT64: R_X86_64 = 27

export const R_X86_64_GOTPCREL64: R_X86_64 = 28

export const R_X86_64_GOTPC64: R_X86_64 = 29

export const R_X86_64_GOTPLT64: R_X86_64 = 30

export const R_X86_64_PLTOFF64: R_X86_64 = 31

export const R_X86_64_SIZE32: R_X86_64 = 32

export const R_X86_64_SIZE64: R_X86_64 = 33

export const R_X86_64_GOTPC32_TLSDESC: R_X86_64 = 34

export const R_X86_64_TLSDESC_CALL: R_X86_64 = 35

export const R_X86_64_TLSDESC: R_X86_64 = 36

export const R_X86_64_IRELATIVE: R_X86_64 = 37

export const R_X86_64_RELATIVE64: R_X86_64 = 38

export const R_X86_64_PC32_BND: R_X86_64 = 39

export const R_X86_64_PLT32_BND: R_X86_64 = 40

export const R_X86_64_GOTPCRELX: R_X86_64 = 41

export const R_X86_64_REX_GOTPCRELX: R_X86_64 = 42

let rx86_64_strings: [IntName] = [
    IntName { i: 0, s: "R_X86_64_NONE" }, IntName { i: 1, s: "R_X86_64_64" },
    IntName { i: 2, s: "R_X86_64_PC32" }, IntName { i: 3, s: "R_X86_64_GOT32" },
    IntName { i: 4, s: "R_X86_64_PLT32" }, IntName { i: 5, s: "R_X86_64_COPY" },
    IntName { i: 6, s: "R_X86_64_GLOB_DAT" }, IntName { i: 7, s: "R_X86_64_JMP_SLOT" },
    IntName { i: 8, s: "R_X86_64_RELATIVE" }, IntName { i: 9, s: "R_X86_64_GOTPCREL" },
    IntName { i: 10, s: "R_X86_64_32" }, IntName { i: 11, s: "R_X86_64_32S" },
    IntName { i: 12, s: "R_X86_64_16" }, IntName { i: 13, s: "R_X86_64_PC16" },
    IntName { i: 14, s: "R_X86_64_8" }, IntName { i: 15, s: "R_X86_64_PC8" },
    IntName { i: 16, s: "R_X86_64_DTPMOD64" }, IntName { i: 17, s: "R_X86_64_DTPOFF64" },
    IntName { i: 18, s: "R_X86_64_TPOFF64" }, IntName { i: 19, s: "R_X86_64_TLSGD" },
    IntName { i: 20, s: "R_X86_64_TLSLD" }, IntName { i: 21, s: "R_X86_64_DTPOFF32" },
    IntName { i: 22, s: "R_X86_64_GOTTPOFF" }, IntName { i: 23, s: "R_X86_64_TPOFF32" },
    IntName { i: 24, s: "R_X86_64_PC64" }, IntName { i: 25, s: "R_X86_64_GOTOFF64" },
    IntName { i: 26, s: "R_X86_64_GOTPC32" }, IntName { i: 27, s: "R_X86_64_GOT64" },
    IntName { i: 28, s: "R_X86_64_GOTPCREL64" }, IntName { i: 29, s: "R_X86_64_GOTPC64" },
    IntName { i: 30, s: "R_X86_64_GOTPLT64" }, IntName { i: 31, s: "R_X86_64_PLTOFF64" },
    IntName { i: 32, s: "R_X86_64_SIZE32" }, IntName { i: 33, s: "R_X86_64_SIZE64" },
    IntName { i: 34, s: "R_X86_64_GOTPC32_TLSDESC" },
    IntName { i: 35, s: "R_X86_64_TLSDESC_CALL" }, IntName { i: 36, s: "R_X86_64_TLSDESC" },
    IntName { i: 37, s: "R_X86_64_IRELATIVE" }, IntName { i: 38, s: "R_X86_64_RELATIVE64" },
    IntName { i: 39, s: "R_X86_64_PC32_BND" }, IntName { i: 40, s: "R_X86_64_PLT32_BND" },
    IntName { i: 41, s: "R_X86_64_GOTPCRELX" }, IntName { i: 42, s: "R_X86_64_REX_GOTPCRELX" }
]

export function (i: R_X86_64).string() -> string {
    return string_name(i as uint32, rx86_64_strings, false)
}

export function (i: R_X86_64).go_string() -> string {
    return string_name(i as uint32, rx86_64_strings, true)
}

// Relocation types for AArch64 (aka arm64)
export type R_AARCH64 = integer

export const R_AARCH64_NONE: R_AARCH64 = 0

export const R_AARCH64_P32_ABS32: R_AARCH64 = 1

export const R_AARCH64_P32_ABS16: R_AARCH64 = 2

export const R_AARCH64_P32_PREL32: R_AARCH64 = 3

export const R_AARCH64_P32_PREL16: R_AARCH64 = 4

export const R_AARCH64_P32_MOVW_UABS_G0: R_AARCH64 = 5

export const R_AARCH64_P32_MOVW_UABS_G0_NC: R_AARCH64 = 6

export const R_AARCH64_P32_MOVW_UABS_G1: R_AARCH64 = 7

export const R_AARCH64_P32_MOVW_SABS_G0: R_AARCH64 = 8

export const R_AARCH64_P32_LD_PREL_LO19: R_AARCH64 = 9

export const R_AARCH64_P32_ADR_PREL_LO21: R_AARCH64 = 10

export const R_AARCH64_P32_ADR_PREL_PG_HI21: R_AARCH64 = 11

export const R_AARCH64_P32_ADD_ABS_LO12_NC: R_AARCH64 = 12

export const R_AARCH64_P32_LDST8_ABS_LO12_NC: R_AARCH64 = 13

export const R_AARCH64_P32_LDST16_ABS_LO12_NC: R_AARCH64 = 14

export const R_AARCH64_P32_LDST32_ABS_LO12_NC: R_AARCH64 = 15

export const R_AARCH64_P32_LDST64_ABS_LO12_NC: R_AARCH64 = 16

export const R_AARCH64_P32_LDST128_ABS_LO12_NC: R_AARCH64 = 17

export const R_AARCH64_P32_TSTBR14: R_AARCH64 = 18

export const R_AARCH64_P32_CONDBR19: R_AARCH64 = 19

export const R_AARCH64_P32_JUMP26: R_AARCH64 = 20

export const R_AARCH64_P32_CALL26: R_AARCH64 = 21

export const R_AARCH64_P32_GOT_LD_PREL19: R_AARCH64 = 25

export const R_AARCH64_P32_ADR_GOT_PAGE: R_AARCH64 = 26

export const R_AARCH64_P32_LD32_GOT_LO12_NC: R_AARCH64 = 27

export const R_AARCH64_P32_TLSGD_ADR_PAGE21: R_AARCH64 = 81

export const R_AARCH64_P32_TLSGD_ADD_LO12_NC: R_AARCH64 = 82

export const R_AARCH64_P32_TLSIE_ADR_GOTTPREL_PAGE21: R_AARCH64 = 103

export const R_AARCH64_P32_TLSIE_LD32_GOTTPREL_LO12_NC: R_AARCH64 = 104

export const R_AARCH64_P32_TLSIE_LD_GOTTPREL_PREL19: R_AARCH64 = 105

export const R_AARCH64_P32_TLSLE_MOVW_TPREL_G1: R_AARCH64 = 106

export const R_AARCH64_P32_TLSLE_MOVW_TPREL_G0: R_AARCH64 = 107

export const R_AARCH64_P32_TLSLE_MOVW_TPREL_G0_NC: R_AARCH64 = 108

export const R_AARCH64_P32_TLSLE_ADD_TPREL_HI12: R_AARCH64 = 109

export const R_AARCH64_P32_TLSLE_ADD_TPREL_LO12: R_AARCH64 = 110

export const R_AARCH64_P32_TLSLE_ADD_TPREL_LO12_NC: R_AARCH64 = 111

export const R_AARCH64_P32_TLSDESC_LD_PREL19: R_AARCH64 = 122

export const R_AARCH64_P32_TLSDESC_ADR_PREL21: R_AARCH64 = 123

export const R_AARCH64_P32_TLSDESC_ADR_PAGE21: R_AARCH64 = 124

export const R_AARCH64_P32_TLSDESC_LD32_LO12_NC: R_AARCH64 = 125

export const R_AARCH64_P32_TLSDESC_ADD_LO12_NC: R_AARCH64 = 126

export const R_AARCH64_P32_TLSDESC_CALL: R_AARCH64 = 127

export const R_AARCH64_P32_COPY: R_AARCH64 = 180

export const R_AARCH64_P32_GLOB_DAT: R_AARCH64 = 181

export const R_AARCH64_P32_JUMP_SLOT: R_AARCH64 = 182

export const R_AARCH64_P32_RELATIVE: R_AARCH64 = 183

export const R_AARCH64_P32_TLS_DTPMOD: R_AARCH64 = 184

export const R_AARCH64_P32_TLS_DTPREL: R_AARCH64 = 185

export const R_AARCH64_P32_TLS_TPREL: R_AARCH64 = 186

export const R_AARCH64_P32_TLSDESC: R_AARCH64 = 187

export const R_AARCH64_P32_IRELATIVE: R_AARCH64 = 188

export const R_AARCH64_NULL: R_AARCH64 = 256

export const R_AARCH64_ABS64: R_AARCH64 = 257

export const R_AARCH64_ABS32: R_AARCH64 = 258

export const R_AARCH64_ABS16: R_AARCH64 = 259

export const R_AARCH64_PREL64: R_AARCH64 = 260

export const R_AARCH64_PREL32: R_AARCH64 = 261

export const R_AARCH64_PREL16: R_AARCH64 = 262

export const R_AARCH64_MOVW_UABS_G0: R_AARCH64 = 263

export const R_AARCH64_MOVW_UABS_G0_NC: R_AARCH64 = 264

export const R_AARCH64_MOVW_UABS_G1: R_AARCH64 = 265

export const R_AARCH64_MOVW_UABS_G1_NC: R_AARCH64 = 266

export const R_AARCH64_MOVW_UABS_G2: R_AARCH64 = 267

export const R_AARCH64_MOVW_UABS_G2_NC: R_AARCH64 = 268

export const R_AARCH64_MOVW_UABS_G3: R_AARCH64 = 269

export const R_AARCH64_MOVW_SABS_G0: R_AARCH64 = 270

export const R_AARCH64_MOVW_SABS_G1: R_AARCH64 = 271

export const R_AARCH64_MOVW_SABS_G2: R_AARCH64 = 272

export const R_AARCH64_LD_PREL_LO19: R_AARCH64 = 273

export const R_AARCH64_ADR_PREL_LO21: R_AARCH64 = 274

export const R_AARCH64_ADR_PREL_PG_HI21: R_AARCH64 = 275

export const R_AARCH64_ADR_PREL_PG_HI21_NC: R_AARCH64 = 276

export const R_AARCH64_ADD_ABS_LO12_NC: R_AARCH64 = 277

export const R_AARCH64_LDST8_ABS_LO12_NC: R_AARCH64 = 278

export const R_AARCH64_TSTBR14: R_AARCH64 = 279

export const R_AARCH64_CONDBR19: R_AARCH64 = 280

export const R_AARCH64_JUMP26: R_AARCH64 = 282

export const R_AARCH64_CALL26: R_AARCH64 = 283

export const R_AARCH64_LDST16_ABS_LO12_NC: R_AARCH64 = 284

export const R_AARCH64_LDST32_ABS_LO12_NC: R_AARCH64 = 285

export const R_AARCH64_LDST64_ABS_LO12_NC: R_AARCH64 = 286

export const R_AARCH64_LDST128_ABS_LO12_NC: R_AARCH64 = 299

export const R_AARCH64_GOT_LD_PREL19: R_AARCH64 = 309

export const R_AARCH64_LD64_GOTOFF_LO15: R_AARCH64 = 310

export const R_AARCH64_ADR_GOT_PAGE: R_AARCH64 = 311

export const R_AARCH64_LD64_GOT_LO12_NC: R_AARCH64 = 312

export const R_AARCH64_LD64_GOTPAGE_LO15: R_AARCH64 = 313

export const R_AARCH64_TLSGD_ADR_PREL21: R_AARCH64 = 512

export const R_AARCH64_TLSGD_ADR_PAGE21: R_AARCH64 = 513

export const R_AARCH64_TLSGD_ADD_LO12_NC: R_AARCH64 = 514

export const R_AARCH64_TLSGD_MOVW_G1: R_AARCH64 = 515

export const R_AARCH64_TLSGD_MOVW_G0_NC: R_AARCH64 = 516

export const R_AARCH64_TLSLD_ADR_PREL21: R_AARCH64 = 517

export const R_AARCH64_TLSLD_ADR_PAGE21: R_AARCH64 = 518

export const R_AARCH64_TLSIE_MOVW_GOTTPREL_G1: R_AARCH64 = 539

export const R_AARCH64_TLSIE_MOVW_GOTTPREL_G0_NC: R_AARCH64 = 540

export const R_AARCH64_TLSIE_ADR_GOTTPREL_PAGE21: R_AARCH64 = 541

export const R_AARCH64_TLSIE_LD64_GOTTPREL_LO12_NC: R_AARCH64 = 542

export const R_AARCH64_TLSIE_LD_GOTTPREL_PREL19: R_AARCH64 = 543

export const R_AARCH64_TLSLE_MOVW_TPREL_G2: R_AARCH64 = 544

export const R_AARCH64_TLSLE_MOVW_TPREL_G1: R_AARCH64 = 545

export const R_AARCH64_TLSLE_MOVW_TPREL_G1_NC: R_AARCH64 = 546

export const R_AARCH64_TLSLE_MOVW_TPREL_G0: R_AARCH64 = 547

export const R_AARCH64_TLSLE_MOVW_TPREL_G0_NC: R_AARCH64 = 548

export const R_AARCH64_TLSLE_ADD_TPREL_HI12: R_AARCH64 = 549

export const R_AARCH64_TLSLE_ADD_TPREL_LO12: R_AARCH64 = 550

export const R_AARCH64_TLSLE_ADD_TPREL_LO12_NC: R_AARCH64 = 551

export const R_AARCH64_TLSDESC_LD_PREL19: R_AARCH64 = 560

export const R_AARCH64_TLSDESC_ADR_PREL21: R_AARCH64 = 561

export const R_AARCH64_TLSDESC_ADR_PAGE21: R_AARCH64 = 562

export const R_AARCH64_TLSDESC_LD64_LO12_NC: R_AARCH64 = 563

export const R_AARCH64_TLSDESC_ADD_LO12_NC: R_AARCH64 = 564

export const R_AARCH64_TLSDESC_OFF_G1: R_AARCH64 = 565

export const R_AARCH64_TLSDESC_OFF_G0_NC: R_AARCH64 = 566

export const R_AARCH64_TLSDESC_LDR: R_AARCH64 = 567

export const R_AARCH64_TLSDESC_ADD: R_AARCH64 = 568

export const R_AARCH64_TLSDESC_CALL: R_AARCH64 = 569

export const R_AARCH64_TLSLE_LDST128_TPREL_LO12: R_AARCH64 = 570

export const R_AARCH64_TLSLE_LDST128_TPREL_LO12_NC: R_AARCH64 = 571

export const R_AARCH64_TLSLD_LDST128_DTPREL_LO12: R_AARCH64 = 572

export const R_AARCH64_TLSLD_LDST128_DTPREL_LO12_NC: R_AARCH64 = 573

export const R_AARCH64_COPY: R_AARCH64 = 1024

export const R_AARCH64_GLOB_DAT: R_AARCH64 = 1025

export const R_AARCH64_JUMP_SLOT: R_AARCH64 = 1026

export const R_AARCH64_RELATIVE: R_AARCH64 = 1027

export const R_AARCH64_TLS_DTPMOD64: R_AARCH64 = 1028

export const R_AARCH64_TLS_DTPREL64: R_AARCH64 = 1029

export const R_AARCH64_TLS_TPREL64: R_AARCH64 = 1030

export const R_AARCH64_TLSDESC: R_AARCH64 = 1031

export const R_AARCH64_IRELATIVE: R_AARCH64 = 1032

let raarch64_strings: [IntName] = [
    IntName { i: 0, s: "R_AARCH64_NONE" }, IntName { i: 1, s: "R_AARCH64_P32_ABS32" },
    IntName { i: 2, s: "R_AARCH64_P32_ABS16" }, IntName { i: 3, s: "R_AARCH64_P32_PREL32" },
    IntName { i: 4, s: "R_AARCH64_P32_PREL16" },
    IntName { i: 5, s: "R_AARCH64_P32_MOVW_UABS_G0" },
    IntName { i: 6, s: "R_AARCH64_P32_MOVW_UABS_G0_NC" },
    IntName { i: 7, s: "R_AARCH64_P32_MOVW_UABS_G1" },
    IntName { i: 8, s: "R_AARCH64_P32_MOVW_SABS_G0" },
    IntName { i: 9, s: "R_AARCH64_P32_LD_PREL_LO19" },
    IntName { i: 10, s: "R_AARCH64_P32_ADR_PREL_LO21" },
    IntName { i: 11, s: "R_AARCH64_P32_ADR_PREL_PG_HI21" },
    IntName { i: 12, s: "R_AARCH64_P32_ADD_ABS_LO12_NC" },
    IntName { i: 13, s: "R_AARCH64_P32_LDST8_ABS_LO12_NC" },
    IntName { i: 14, s: "R_AARCH64_P32_LDST16_ABS_LO12_NC" },
    IntName { i: 15, s: "R_AARCH64_P32_LDST32_ABS_LO12_NC" },
    IntName { i: 16, s: "R_AARCH64_P32_LDST64_ABS_LO12_NC" },
    IntName { i: 17, s: "R_AARCH64_P32_LDST128_ABS_LO12_NC" },
    IntName { i: 18, s: "R_AARCH64_P32_TSTBR14" },
    IntName { i: 19, s: "R_AARCH64_P32_CONDBR19" },
    IntName { i: 20, s: "R_AARCH64_P32_JUMP26" }, IntName { i: 21, s: "R_AARCH64_P32_CALL26" },
    IntName { i: 25, s: "R_AARCH64_P32_GOT_LD_PREL19" },
    IntName { i: 26, s: "R_AARCH64_P32_ADR_GOT_PAGE" },
    IntName { i: 27, s: "R_AARCH64_P32_LD32_GOT_LO12_NC" },
    IntName { i: 81, s: "R_AARCH64_P32_TLSGD_ADR_PAGE21" },
    IntName { i: 82, s: "R_AARCH64_P32_TLSGD_ADD_LO12_NC" },
    IntName { i: 103, s: "R_AARCH64_P32_TLSIE_ADR_GOTTPREL_PAGE21" },
    IntName { i: 104, s: "R_AARCH64_P32_TLSIE_LD32_GOTTPREL_LO12_NC" },
    IntName { i: 105, s: "R_AARCH64_P32_TLSIE_LD_GOTTPREL_PREL19" },
    IntName { i: 106, s: "R_AARCH64_P32_TLSLE_MOVW_TPREL_G1" },
    IntName { i: 107, s: "R_AARCH64_P32_TLSLE_MOVW_TPREL_G0" },
    IntName { i: 108, s: "R_AARCH64_P32_TLSLE_MOVW_TPREL_G0_NC" },
    IntName { i: 109, s: "R_AARCH64_P32_TLSLE_ADD_TPREL_HI12" },
    IntName { i: 110, s: "R_AARCH64_P32_TLSLE_ADD_TPREL_LO12" },
    IntName { i: 111, s: "R_AARCH64_P32_TLSLE_ADD_TPREL_LO12_NC" },
    IntName { i: 122, s: "R_AARCH64_P32_TLSDESC_LD_PREL19" },
    IntName { i: 123, s: "R_AARCH64_P32_TLSDESC_ADR_PREL21" },
    IntName { i: 124, s: "R_AARCH64_P32_TLSDESC_ADR_PAGE21" },
    IntName { i: 125, s: "R_AARCH64_P32_TLSDESC_LD32_LO12_NC" },
    IntName { i: 126, s: "R_AARCH64_P32_TLSDESC_ADD_LO12_NC" },
    IntName { i: 127, s: "R_AARCH64_P32_TLSDESC_CALL" },
    IntName { i: 180, s: "R_AARCH64_P32_COPY" },
    IntName { i: 181, s: "R_AARCH64_P32_GLOB_DAT" },
    IntName { i: 182, s: "R_AARCH64_P32_JUMP_SLOT" },
    IntName { i: 183, s: "R_AARCH64_P32_RELATIVE" },
    IntName { i: 184, s: "R_AARCH64_P32_TLS_DTPMOD" },
    IntName { i: 185, s: "R_AARCH64_P32_TLS_DTPREL" },
    IntName { i: 186, s: "R_AARCH64_P32_TLS_TPREL" },
    IntName { i: 187, s: "R_AARCH64_P32_TLSDESC" },
    IntName { i: 188, s: "R_AARCH64_P32_IRELATIVE" }, IntName { i: 256, s: "R_AARCH64_NULL" },
    IntName { i: 257, s: "R_AARCH64_ABS64" }, IntName { i: 258, s: "R_AARCH64_ABS32" },
    IntName { i: 259, s: "R_AARCH64_ABS16" }, IntName { i: 260, s: "R_AARCH64_PREL64" },
    IntName { i: 261, s: "R_AARCH64_PREL32" }, IntName { i: 262, s: "R_AARCH64_PREL16" },
    IntName { i: 263, s: "R_AARCH64_MOVW_UABS_G0" },
    IntName { i: 264, s: "R_AARCH64_MOVW_UABS_G0_NC" },
    IntName { i: 265, s: "R_AARCH64_MOVW_UABS_G1" },
    IntName { i: 266, s: "R_AARCH64_MOVW_UABS_G1_NC" },
    IntName { i: 267, s: "R_AARCH64_MOVW_UABS_G2" },
    IntName { i: 268, s: "R_AARCH64_MOVW_UABS_G2_NC" },
    IntName { i: 269, s: "R_AARCH64_MOVW_UABS_G3" },
    IntName { i: 270, s: "R_AARCH64_MOVW_SABS_G0" },
    IntName { i: 271, s: "R_AARCH64_MOVW_SABS_G1" },
    IntName { i: 272, s: "R_AARCH64_MOVW_SABS_G2" },
    IntName { i: 273, s: "R_AARCH64_LD_PREL_LO19" },
    IntName { i: 274, s: "R_AARCH64_ADR_PREL_LO21" },
    IntName { i: 275, s: "R_AARCH64_ADR_PREL_PG_HI21" },
    IntName { i: 276, s: "R_AARCH64_ADR_PREL_PG_HI21_NC" },
    IntName { i: 277, s: "R_AARCH64_ADD_ABS_LO12_NC" },
    IntName { i: 278, s: "R_AARCH64_LDST8_ABS_LO12_NC" },
    IntName { i: 279, s: "R_AARCH64_TSTBR14" }, IntName { i: 280, s: "R_AARCH64_CONDBR19" },
    IntName { i: 282, s: "R_AARCH64_JUMP26" }, IntName { i: 283, s: "R_AARCH64_CALL26" },
    IntName { i: 284, s: "R_AARCH64_LDST16_ABS_LO12_NC" },
    IntName { i: 285, s: "R_AARCH64_LDST32_ABS_LO12_NC" },
    IntName { i: 286, s: "R_AARCH64_LDST64_ABS_LO12_NC" },
    IntName { i: 299, s: "R_AARCH64_LDST128_ABS_LO12_NC" },
    IntName { i: 309, s: "R_AARCH64_GOT_LD_PREL19" },
    IntName { i: 310, s: "R_AARCH64_LD64_GOTOFF_LO15" },
    IntName { i: 311, s: "R_AARCH64_ADR_GOT_PAGE" },
    IntName { i: 312, s: "R_AARCH64_LD64_GOT_LO12_NC" },
    IntName { i: 313, s: "R_AARCH64_LD64_GOTPAGE_LO15" },
    IntName { i: 512, s: "R_AARCH64_TLSGD_ADR_PREL21" },
    IntName { i: 513, s: "R_AARCH64_TLSGD_ADR_PAGE21" },
    IntName { i: 514, s: "R_AARCH64_TLSGD_ADD_LO12_NC" },
    IntName { i: 515, s: "R_AARCH64_TLSGD_MOVW_G1" },
    IntName { i: 516, s: "R_AARCH64_TLSGD_MOVW_G0_NC" },
    IntName { i: 517, s: "R_AARCH64_TLSLD_ADR_PREL21" },
    IntName { i: 518, s: "R_AARCH64_TLSLD_ADR_PAGE21" },
    IntName { i: 539, s: "R_AARCH64_TLSIE_MOVW_GOTTPREL_G1" },
    IntName { i: 540, s: "R_AARCH64_TLSIE_MOVW_GOTTPREL_G0_NC" },
    IntName { i: 541, s: "R_AARCH64_TLSIE_ADR_GOTTPREL_PAGE21" },
    IntName { i: 542, s: "R_AARCH64_TLSIE_LD64_GOTTPREL_LO12_NC" },
    IntName { i: 543, s: "R_AARCH64_TLSIE_LD_GOTTPREL_PREL19" },
    IntName { i: 544, s: "R_AARCH64_TLSLE_MOVW_TPREL_G2" },
    IntName { i: 545, s: "R_AARCH64_TLSLE_MOVW_TPREL_G1" },
    IntName { i: 546, s: "R_AARCH64_TLSLE_MOVW_TPREL_G1_NC" },
    IntName { i: 547, s: "R_AARCH64_TLSLE_MOVW_TPREL_G0" },
    IntName { i: 548, s: "R_AARCH64_TLSLE_MOVW_TPREL_G0_NC" },
    IntName { i: 549, s: "R_AARCH64_TLSLE_ADD_TPREL_HI12" },
    IntName { i: 550, s: "R_AARCH64_TLSLE_ADD_TPREL_LO12" },
    IntName { i: 551, s: "R_AARCH64_TLSLE_ADD_TPREL_LO12_NC" },
    IntName { i: 560, s: "R_AARCH64_TLSDESC_LD_PREL19" },
    IntName { i: 561, s: "R_AARCH64_TLSDESC_ADR_PREL21" },
    IntName { i: 562, s: "R_AARCH64_TLSDESC_ADR_PAGE21" },
    IntName { i: 563, s: "R_AARCH64_TLSDESC_LD64_LO12_NC" },
    IntName { i: 564, s: "R_AARCH64_TLSDESC_ADD_LO12_NC" },
    IntName { i: 565, s: "R_AARCH64_TLSDESC_OFF_G1" },
    IntName { i: 566, s: "R_AARCH64_TLSDESC_OFF_G0_NC" },
    IntName { i: 567, s: "R_AARCH64_TLSDESC_LDR" },
    IntName { i: 568, s: "R_AARCH64_TLSDESC_ADD" },
    IntName { i: 569, s: "R_AARCH64_TLSDESC_CALL" },
    IntName { i: 570, s: "R_AARCH64_TLSLE_LDST128_TPREL_LO12" },
    IntName { i: 571, s: "R_AARCH64_TLSLE_LDST128_TPREL_LO12_NC" },
    IntName { i: 572, s: "R_AARCH64_TLSLD_LDST128_DTPREL_LO12" },
    IntName { i: 573, s: "R_AARCH64_TLSLD_LDST128_DTPREL_LO12_NC" },
    IntName { i: 1024, s: "R_AARCH64_COPY" }, IntName { i: 1025, s: "R_AARCH64_GLOB_DAT" },
    IntName { i: 1026, s: "R_AARCH64_JUMP_SLOT" },
    IntName { i: 1027, s: "R_AARCH64_RELATIVE" },
    IntName { i: 1028, s: "R_AARCH64_TLS_DTPMOD64" },
    IntName { i: 1029, s: "R_AARCH64_TLS_DTPREL64" },
    IntName { i: 1030, s: "R_AARCH64_TLS_TPREL64" },
    IntName { i: 1031, s: "R_AARCH64_TLSDESC" }, IntName { i: 1032, s: "R_AARCH64_IRELATIVE" }
]

export function (i: R_AARCH64).string() -> string {
    return string_name(i as uint32, raarch64_strings, false)
}

export function (i: R_AARCH64).go_string() -> string {
    return string_name(i as uint32, raarch64_strings, true)
}

// Relocation types for Alpha.
export type R_ALPHA = integer

export const R_ALPHA_NONE: R_ALPHA = 0

export const R_ALPHA_REFLONG: R_ALPHA = 1

export const R_ALPHA_REFQUAD: R_ALPHA = 2

export const R_ALPHA_GPREL32: R_ALPHA = 3

export const R_ALPHA_LITERAL: R_ALPHA = 4

export const R_ALPHA_LITUSE: R_ALPHA = 5

export const R_ALPHA_GPDISP: R_ALPHA = 6

export const R_ALPHA_BRADDR: R_ALPHA = 7

export const R_ALPHA_HINT: R_ALPHA = 8

export const R_ALPHA_SREL16: R_ALPHA = 9

export const R_ALPHA_SREL32: R_ALPHA = 10

export const R_ALPHA_SREL64: R_ALPHA = 11

export const R_ALPHA_OP_PUSH: R_ALPHA = 12

export const R_ALPHA_OP_STORE: R_ALPHA = 13

export const R_ALPHA_OP_PSUB: R_ALPHA = 14

export const R_ALPHA_OP_PRSHIFT: R_ALPHA = 15

export const R_ALPHA_GPVALUE: R_ALPHA = 16

export const R_ALPHA_GPRELHIGH: R_ALPHA = 17

export const R_ALPHA_GPRELLOW: R_ALPHA = 18

export const R_ALPHA_IMMED_GP_16: R_ALPHA = 19

export const R_ALPHA_IMMED_GP_HI32: R_ALPHA = 20

export const R_ALPHA_IMMED_SCN_HI32: R_ALPHA = 21

export const R_ALPHA_IMMED_BR_HI32: R_ALPHA = 22

export const R_ALPHA_IMMED_LO32: R_ALPHA = 23

export const R_ALPHA_COPY: R_ALPHA = 24

export const R_ALPHA_GLOB_DAT: R_ALPHA = 25

export const R_ALPHA_JMP_SLOT: R_ALPHA = 26

export const R_ALPHA_RELATIVE: R_ALPHA = 27

let ralpha_strings: [IntName] = [
    IntName { i: 0, s: "R_ALPHA_NONE" }, IntName { i: 1, s: "R_ALPHA_REFLONG" },
    IntName { i: 2, s: "R_ALPHA_REFQUAD" }, IntName { i: 3, s: "R_ALPHA_GPREL32" },
    IntName { i: 4, s: "R_ALPHA_LITERAL" }, IntName { i: 5, s: "R_ALPHA_LITUSE" },
    IntName { i: 6, s: "R_ALPHA_GPDISP" }, IntName { i: 7, s: "R_ALPHA_BRADDR" },
    IntName { i: 8, s: "R_ALPHA_HINT" }, IntName { i: 9, s: "R_ALPHA_SREL16" },
    IntName { i: 10, s: "R_ALPHA_SREL32" }, IntName { i: 11, s: "R_ALPHA_SREL64" },
    IntName { i: 12, s: "R_ALPHA_OP_PUSH" }, IntName { i: 13, s: "R_ALPHA_OP_STORE" },
    IntName { i: 14, s: "R_ALPHA_OP_PSUB" }, IntName { i: 15, s: "R_ALPHA_OP_PRSHIFT" },
    IntName { i: 16, s: "R_ALPHA_GPVALUE" }, IntName { i: 17, s: "R_ALPHA_GPRELHIGH" },
    IntName { i: 18, s: "R_ALPHA_GPRELLOW" }, IntName { i: 19, s: "R_ALPHA_IMMED_GP_16" },
    IntName { i: 20, s: "R_ALPHA_IMMED_GP_HI32" },
    IntName { i: 21, s: "R_ALPHA_IMMED_SCN_HI32" },
    IntName { i: 22, s: "R_ALPHA_IMMED_BR_HI32" }, IntName { i: 23, s: "R_ALPHA_IMMED_LO32" },
    IntName { i: 24, s: "R_ALPHA_COPY" }, IntName { i: 25, s: "R_ALPHA_GLOB_DAT" },
    IntName { i: 26, s: "R_ALPHA_JMP_SLOT" }, IntName { i: 27, s: "R_ALPHA_RELATIVE" }
]

export function (i: R_ALPHA).string() -> string {
    return string_name(i as uint32, ralpha_strings, false)
}

export function (i: R_ALPHA).go_string() -> string {
    return string_name(i as uint32, ralpha_strings, true)
}

// Relocation types for ARM.
export type R_ARM = integer

export const R_ARM_NONE: R_ARM = 0

export const R_ARM_PC24: R_ARM = 1

export const R_ARM_ABS32: R_ARM = 2

export const R_ARM_REL32: R_ARM = 3

export const R_ARM_PC13: R_ARM = 4

export const R_ARM_ABS16: R_ARM = 5

export const R_ARM_ABS12: R_ARM = 6

export const R_ARM_THM_ABS5: R_ARM = 7

export const R_ARM_ABS8: R_ARM = 8

export const R_ARM_SBREL32: R_ARM = 9

export const R_ARM_THM_PC22: R_ARM = 10

export const R_ARM_THM_PC8: R_ARM = 11

export const R_ARM_AMP_VCALL9: R_ARM = 12

export const R_ARM_SWI24: R_ARM = 13

export const R_ARM_THM_SWI8: R_ARM = 14

export const R_ARM_XPC25: R_ARM = 15

export const R_ARM_THM_XPC22: R_ARM = 16

export const R_ARM_TLS_DTPMOD32: R_ARM = 17

export const R_ARM_TLS_DTPOFF32: R_ARM = 18

export const R_ARM_TLS_TPOFF32: R_ARM = 19

export const R_ARM_COPY: R_ARM = 20

export const R_ARM_GLOB_DAT: R_ARM = 21

export const R_ARM_JUMP_SLOT: R_ARM = 22

export const R_ARM_RELATIVE: R_ARM = 23

export const R_ARM_GOTOFF: R_ARM = 24

export const R_ARM_GOTPC: R_ARM = 25

export const R_ARM_GOT32: R_ARM = 26

export const R_ARM_PLT32: R_ARM = 27

export const R_ARM_CALL: R_ARM = 28

export const R_ARM_JUMP24: R_ARM = 29

export const R_ARM_THM_JUMP24: R_ARM = 30

export const R_ARM_BASE_ABS: R_ARM = 31

export const R_ARM_ALU_PCREL_7_0: R_ARM = 32

export const R_ARM_ALU_PCREL_15_8: R_ARM = 33

export const R_ARM_ALU_PCREL_23_15: R_ARM = 34

export const R_ARM_LDR_SBREL_11_10_NC: R_ARM = 35

export const R_ARM_ALU_SBREL_19_12_NC: R_ARM = 36

export const R_ARM_ALU_SBREL_27_20_CK: R_ARM = 37

export const R_ARM_TARGET1: R_ARM = 38

export const R_ARM_SBREL31: R_ARM = 39

export const R_ARM_V4_BX: R_ARM = 40

export const R_ARM_TARGET2: R_ARM = 41

export const R_ARM_PREL31: R_ARM = 42

export const R_ARM_MOVW_ABS_NC: R_ARM = 43

export const R_ARM_MOVT_ABS: R_ARM = 44

export const R_ARM_MOVW_PREL_NC: R_ARM = 45

export const R_ARM_MOVT_PREL: R_ARM = 46

export const R_ARM_THM_MOVW_ABS_NC: R_ARM = 47

export const R_ARM_THM_MOVT_ABS: R_ARM = 48

export const R_ARM_THM_MOVW_PREL_NC: R_ARM = 49

export const R_ARM_THM_MOVT_PREL: R_ARM = 50

export const R_ARM_THM_JUMP19: R_ARM = 51

export const R_ARM_THM_JUMP6: R_ARM = 52

export const R_ARM_THM_ALU_PREL_11_0: R_ARM = 53

export const R_ARM_THM_PC12: R_ARM = 54

export const R_ARM_ABS32_NOI: R_ARM = 55

export const R_ARM_REL32_NOI: R_ARM = 56

export const R_ARM_ALU_PC_G0_NC: R_ARM = 57

export const R_ARM_ALU_PC_G0: R_ARM = 58

export const R_ARM_ALU_PC_G1_NC: R_ARM = 59

export const R_ARM_ALU_PC_G1: R_ARM = 60

export const R_ARM_ALU_PC_G2: R_ARM = 61

export const R_ARM_LDR_PC_G1: R_ARM = 62

export const R_ARM_LDR_PC_G2: R_ARM = 63

export const R_ARM_LDRS_PC_G0: R_ARM = 64

export const R_ARM_LDRS_PC_G1: R_ARM = 65

export const R_ARM_LDRS_PC_G2: R_ARM = 66

export const R_ARM_LDC_PC_G0: R_ARM = 67

export const R_ARM_LDC_PC_G1: R_ARM = 68

export const R_ARM_LDC_PC_G2: R_ARM = 69

export const R_ARM_ALU_SB_G0_NC: R_ARM = 70

export const R_ARM_ALU_SB_G0: R_ARM = 71

export const R_ARM_ALU_SB_G1_NC: R_ARM = 72

export const R_ARM_ALU_SB_G1: R_ARM = 73

export const R_ARM_ALU_SB_G2: R_ARM = 74

export const R_ARM_LDR_SB_G0: R_ARM = 75

export const R_ARM_LDR_SB_G1: R_ARM = 76

export const R_ARM_LDR_SB_G2: R_ARM = 77

export const R_ARM_LDRS_SB_G0: R_ARM = 78

export const R_ARM_LDRS_SB_G1: R_ARM = 79

export const R_ARM_LDRS_SB_G2: R_ARM = 80

export const R_ARM_LDC_SB_G0: R_ARM = 81

export const R_ARM_LDC_SB_G1: R_ARM = 82

export const R_ARM_LDC_SB_G2: R_ARM = 83

export const R_ARM_MOVW_BREL_NC: R_ARM = 84

export const R_ARM_MOVT_BREL: R_ARM = 85

export const R_ARM_MOVW_BREL: R_ARM = 86

export const R_ARM_THM_MOVW_BREL_NC: R_ARM = 87

export const R_ARM_THM_MOVT_BREL: R_ARM = 88

export const R_ARM_THM_MOVW_BREL: R_ARM = 89

export const R_ARM_TLS_GOTDESC: R_ARM = 90

export const R_ARM_TLS_CALL: R_ARM = 91

export const R_ARM_TLS_DESCSEQ: R_ARM = 92

export const R_ARM_THM_TLS_CALL: R_ARM = 93

export const R_ARM_PLT32_ABS: R_ARM = 94

export const R_ARM_GOT_ABS: R_ARM = 95

export const R_ARM_GOT_PREL: R_ARM = 96

export const R_ARM_GOT_BREL12: R_ARM = 97

export const R_ARM_GOTOFF12: R_ARM = 98

export const R_ARM_GOTRELAX: R_ARM = 99

export const R_ARM_GNU_VTENTRY: R_ARM = 100

export const R_ARM_GNU_VTINHERIT: R_ARM = 101

export const R_ARM_THM_JUMP11: R_ARM = 102

export const R_ARM_THM_JUMP8: R_ARM = 103

export const R_ARM_TLS_GD32: R_ARM = 104

export const R_ARM_TLS_LDM32: R_ARM = 105

export const R_ARM_TLS_LDO32: R_ARM = 106

export const R_ARM_TLS_IE32: R_ARM = 107

export const R_ARM_TLS_LE32: R_ARM = 108

export const R_ARM_TLS_LDO12: R_ARM = 109

export const R_ARM_TLS_LE12: R_ARM = 110

export const R_ARM_TLS_IE12_GP: R_ARM = 111

export const R_ARM_PRIVATE_0: R_ARM = 112

export const R_ARM_PRIVATE_1: R_ARM = 113

export const R_ARM_PRIVATE_2: R_ARM = 114

export const R_ARM_PRIVATE_3: R_ARM = 115

export const R_ARM_PRIVATE_4: R_ARM = 116

export const R_ARM_PRIVATE_5: R_ARM = 117

export const R_ARM_PRIVATE_6: R_ARM = 118

export const R_ARM_PRIVATE_7: R_ARM = 119

export const R_ARM_PRIVATE_8: R_ARM = 120

export const R_ARM_PRIVATE_9: R_ARM = 121

export const R_ARM_PRIVATE_10: R_ARM = 122

export const R_ARM_PRIVATE_11: R_ARM = 123

export const R_ARM_PRIVATE_12: R_ARM = 124

export const R_ARM_PRIVATE_13: R_ARM = 125

export const R_ARM_PRIVATE_14: R_ARM = 126

export const R_ARM_PRIVATE_15: R_ARM = 127

export const R_ARM_ME_TOO: R_ARM = 128

export const R_ARM_THM_TLS_DESCSEQ16: R_ARM = 129

export const R_ARM_THM_TLS_DESCSEQ32: R_ARM = 130

export const R_ARM_THM_GOT_BREL12: R_ARM = 131

export const R_ARM_THM_ALU_ABS_G0_NC: R_ARM = 132

export const R_ARM_THM_ALU_ABS_G1_NC: R_ARM = 133

export const R_ARM_THM_ALU_ABS_G2_NC: R_ARM = 134

export const R_ARM_THM_ALU_ABS_G3: R_ARM = 135

export const R_ARM_IRELATIVE: R_ARM = 160

export const R_ARM_RXPC25: R_ARM = 249

export const R_ARM_RSBREL32: R_ARM = 250

export const R_ARM_THM_RPC22: R_ARM = 251

export const R_ARM_RREL32: R_ARM = 252

export const R_ARM_RABS32: R_ARM = 253

export const R_ARM_RPC24: R_ARM = 254

export const R_ARM_RBASE: R_ARM = 255

let rarm_strings: [IntName] = [
    IntName { i: 0, s: "R_ARM_NONE" }, IntName { i: 1, s: "R_ARM_PC24" },
    IntName { i: 2, s: "R_ARM_ABS32" }, IntName { i: 3, s: "R_ARM_REL32" },
    IntName { i: 4, s: "R_ARM_PC13" }, IntName { i: 5, s: "R_ARM_ABS16" },
    IntName { i: 6, s: "R_ARM_ABS12" }, IntName { i: 7, s: "R_ARM_THM_ABS5" },
    IntName { i: 8, s: "R_ARM_ABS8" }, IntName { i: 9, s: "R_ARM_SBREL32" },
    IntName { i: 10, s: "R_ARM_THM_PC22" }, IntName { i: 11, s: "R_ARM_THM_PC8" },
    IntName { i: 12, s: "R_ARM_AMP_VCALL9" }, IntName { i: 13, s: "R_ARM_SWI24" },
    IntName { i: 14, s: "R_ARM_THM_SWI8" }, IntName { i: 15, s: "R_ARM_XPC25" },
    IntName { i: 16, s: "R_ARM_THM_XPC22" }, IntName { i: 17, s: "R_ARM_TLS_DTPMOD32" },
    IntName { i: 18, s: "R_ARM_TLS_DTPOFF32" }, IntName { i: 19, s: "R_ARM_TLS_TPOFF32" },
    IntName { i: 20, s: "R_ARM_COPY" }, IntName { i: 21, s: "R_ARM_GLOB_DAT" },
    IntName { i: 22, s: "R_ARM_JUMP_SLOT" }, IntName { i: 23, s: "R_ARM_RELATIVE" },
    IntName { i: 24, s: "R_ARM_GOTOFF" }, IntName { i: 25, s: "R_ARM_GOTPC" },
    IntName { i: 26, s: "R_ARM_GOT32" }, IntName { i: 27, s: "R_ARM_PLT32" },
    IntName { i: 28, s: "R_ARM_CALL" }, IntName { i: 29, s: "R_ARM_JUMP24" },
    IntName { i: 30, s: "R_ARM_THM_JUMP24" }, IntName { i: 31, s: "R_ARM_BASE_ABS" },
    IntName { i: 32, s: "R_ARM_ALU_PCREL_7_0" }, IntName { i: 33, s: "R_ARM_ALU_PCREL_15_8" },
    IntName { i: 34, s: "R_ARM_ALU_PCREL_23_15" },
    IntName { i: 35, s: "R_ARM_LDR_SBREL_11_10_NC" },
    IntName { i: 36, s: "R_ARM_ALU_SBREL_19_12_NC" },
    IntName { i: 37, s: "R_ARM_ALU_SBREL_27_20_CK" }, IntName { i: 38, s: "R_ARM_TARGET1" },
    IntName { i: 39, s: "R_ARM_SBREL31" }, IntName { i: 40, s: "R_ARM_V4BX" },
    IntName { i: 41, s: "R_ARM_TARGET2" }, IntName { i: 42, s: "R_ARM_PREL31" },
    IntName { i: 43, s: "R_ARM_MOVW_ABS_NC" }, IntName { i: 44, s: "R_ARM_MOVT_ABS" },
    IntName { i: 45, s: "R_ARM_MOVW_PREL_NC" }, IntName { i: 46, s: "R_ARM_MOVT_PREL" },
    IntName { i: 47, s: "R_ARM_THM_MOVW_ABS_NC" }, IntName { i: 48, s: "R_ARM_THM_MOVT_ABS" },
    IntName { i: 49, s: "R_ARM_THM_MOVW_PREL_NC" },
    IntName { i: 50, s: "R_ARM_THM_MOVT_PREL" }, IntName { i: 51, s: "R_ARM_THM_JUMP19" },
    IntName { i: 52, s: "R_ARM_THM_JUMP6" }, IntName { i: 53, s: "R_ARM_THM_ALU_PREL_11_0" },
    IntName { i: 54, s: "R_ARM_THM_PC12" }, IntName { i: 55, s: "R_ARM_ABS32_NOI" },
    IntName { i: 56, s: "R_ARM_REL32_NOI" }, IntName { i: 57, s: "R_ARM_ALU_PC_G0_NC" },
    IntName { i: 58, s: "R_ARM_ALU_PC_G0" }, IntName { i: 59, s: "R_ARM_ALU_PC_G1_NC" },
    IntName { i: 60, s: "R_ARM_ALU_PC_G1" }, IntName { i: 61, s: "R_ARM_ALU_PC_G2" },
    IntName { i: 62, s: "R_ARM_LDR_PC_G1" }, IntName { i: 63, s: "R_ARM_LDR_PC_G2" },
    IntName { i: 64, s: "R_ARM_LDRS_PC_G0" }, IntName { i: 65, s: "R_ARM_LDRS_PC_G1" },
    IntName { i: 66, s: "R_ARM_LDRS_PC_G2" }, IntName { i: 67, s: "R_ARM_LDC_PC_G0" },
    IntName { i: 68, s: "R_ARM_LDC_PC_G1" }, IntName { i: 69, s: "R_ARM_LDC_PC_G2" },
    IntName { i: 70, s: "R_ARM_ALU_SB_G0_NC" }, IntName { i: 71, s: "R_ARM_ALU_SB_G0" },
    IntName { i: 72, s: "R_ARM_ALU_SB_G1_NC" }, IntName { i: 73, s: "R_ARM_ALU_SB_G1" },
    IntName { i: 74, s: "R_ARM_ALU_SB_G2" }, IntName { i: 75, s: "R_ARM_LDR_SB_G0" },
    IntName { i: 76, s: "R_ARM_LDR_SB_G1" }, IntName { i: 77, s: "R_ARM_LDR_SB_G2" },
    IntName { i: 78, s: "R_ARM_LDRS_SB_G0" }, IntName { i: 79, s: "R_ARM_LDRS_SB_G1" },
    IntName { i: 80, s: "R_ARM_LDRS_SB_G2" }, IntName { i: 81, s: "R_ARM_LDC_SB_G0" },
    IntName { i: 82, s: "R_ARM_LDC_SB_G1" }, IntName { i: 83, s: "R_ARM_LDC_SB_G2" },
    IntName { i: 84, s: "R_ARM_MOVW_BREL_NC" }, IntName { i: 85, s: "R_ARM_MOVT_BREL" },
    IntName { i: 86, s: "R_ARM_MOVW_BREL" }, IntName { i: 87, s: "R_ARM_THM_MOVW_BREL_NC" },
    IntName { i: 88, s: "R_ARM_THM_MOVT_BREL" }, IntName { i: 89, s: "R_ARM_THM_MOVW_BREL" },
    IntName { i: 90, s: "R_ARM_TLS_GOTDESC" }, IntName { i: 91, s: "R_ARM_TLS_CALL" },
    IntName { i: 92, s: "R_ARM_TLS_DESCSEQ" }, IntName { i: 93, s: "R_ARM_THM_TLS_CALL" },
    IntName { i: 94, s: "R_ARM_PLT32_ABS" }, IntName { i: 95, s: "R_ARM_GOT_ABS" },
    IntName { i: 96, s: "R_ARM_GOT_PREL" }, IntName { i: 97, s: "R_ARM_GOT_BREL12" },
    IntName { i: 98, s: "R_ARM_GOTOFF12" }, IntName { i: 99, s: "R_ARM_GOTRELAX" },
    IntName { i: 100, s: "R_ARM_GNU_VTENTRY" }, IntName { i: 101, s: "R_ARM_GNU_VTINHERIT" },
    IntName { i: 102, s: "R_ARM_THM_JUMP11" }, IntName { i: 103, s: "R_ARM_THM_JUMP8" },
    IntName { i: 104, s: "R_ARM_TLS_GD32" }, IntName { i: 105, s: "R_ARM_TLS_LDM32" },
    IntName { i: 106, s: "R_ARM_TLS_LDO32" }, IntName { i: 107, s: "R_ARM_TLS_IE32" },
    IntName { i: 108, s: "R_ARM_TLS_LE32" }, IntName { i: 109, s: "R_ARM_TLS_LDO12" },
    IntName { i: 110, s: "R_ARM_TLS_LE12" }, IntName { i: 111, s: "R_ARM_TLS_IE12GP" },
    IntName { i: 112, s: "R_ARM_PRIVATE_0" }, IntName { i: 113, s: "R_ARM_PRIVATE_1" },
    IntName { i: 114, s: "R_ARM_PRIVATE_2" }, IntName { i: 115, s: "R_ARM_PRIVATE_3" },
    IntName { i: 116, s: "R_ARM_PRIVATE_4" }, IntName { i: 117, s: "R_ARM_PRIVATE_5" },
    IntName { i: 118, s: "R_ARM_PRIVATE_6" }, IntName { i: 119, s: "R_ARM_PRIVATE_7" },
    IntName { i: 120, s: "R_ARM_PRIVATE_8" }, IntName { i: 121, s: "R_ARM_PRIVATE_9" },
    IntName { i: 122, s: "R_ARM_PRIVATE_10" }, IntName { i: 123, s: "R_ARM_PRIVATE_11" },
    IntName { i: 124, s: "R_ARM_PRIVATE_12" }, IntName { i: 125, s: "R_ARM_PRIVATE_13" },
    IntName { i: 126, s: "R_ARM_PRIVATE_14" }, IntName { i: 127, s: "R_ARM_PRIVATE_15" },
    IntName { i: 128, s: "R_ARM_ME_TOO" }, IntName { i: 129, s: "R_ARM_THM_TLS_DESCSEQ16" },
    IntName { i: 130, s: "R_ARM_THM_TLS_DESCSEQ32" },
    IntName { i: 131, s: "R_ARM_THM_GOT_BREL12" },
    IntName { i: 132, s: "R_ARM_THM_ALU_ABS_G0_NC" },
    IntName { i: 133, s: "R_ARM_THM_ALU_ABS_G1_NC" },
    IntName { i: 134, s: "R_ARM_THM_ALU_ABS_G2_NC" },
    IntName { i: 135, s: "R_ARM_THM_ALU_ABS_G3" }, IntName { i: 160, s: "R_ARM_IRELATIVE" },
    IntName { i: 249, s: "R_ARM_RXPC25" }, IntName { i: 250, s: "R_ARM_RSBREL32" },
    IntName { i: 251, s: "R_ARM_THM_RPC22" }, IntName { i: 252, s: "R_ARM_RREL32" },
    IntName { i: 253, s: "R_ARM_RABS32" }, IntName { i: 254, s: "R_ARM_RPC24" },
    IntName { i: 255, s: "R_ARM_RBASE" }
]

export function (i: R_ARM).string() -> string {
    return string_name(i as uint32, rarm_strings, false)
}

export function (i: R_ARM).go_string() -> string {
    return string_name(i as uint32, rarm_strings, true)
}

// Relocation types for 386.
export type R_386 = integer

export const R_386_NONE: R_386 = 0

export const R_386_32: R_386 = 1

export const R_386_PC32: R_386 = 2

export const R_386_GOT32: R_386 = 3

export const R_386_PLT32: R_386 = 4

export const R_386_COPY: R_386 = 5

export const R_386_GLOB_DAT: R_386 = 6

export const R_386_JMP_SLOT: R_386 = 7

export const R_386_RELATIVE: R_386 = 8

export const R_386_GOTOFF: R_386 = 9

export const R_386_GOTPC: R_386 = 10

export const R_386_32_PLT: R_386 = 11

export const R_386_TLS_TPOFF: R_386 = 14

export const R_386_TLS_IE: R_386 = 15

export const R_386_TLS_GOTIE: R_386 = 16

export const R_386_TLS_LE: R_386 = 17

export const R_386_TLS_GD: R_386 = 18

export const R_386_TLS_LDM: R_386 = 19

export const R_386_16: R_386 = 20

export const R_386_PC16: R_386 = 21

export const R_386_8: R_386 = 22

export const R_386_PC8: R_386 = 23

export const R_386_TLS_GD_32: R_386 = 24

export const R_386_TLS_GD_PUSH: R_386 = 25

export const R_386_TLS_GD_CALL: R_386 = 26

export const R_386_TLS_GD_POP: R_386 = 27

export const R_386_TLS_LDM_32: R_386 = 28

export const R_386_TLS_LDM_PUSH: R_386 = 29

export const R_386_TLS_LDM_CALL: R_386 = 30

export const R_386_TLS_LDM_POP: R_386 = 31

export const R_386_TLS_LDO_32: R_386 = 32

export const R_386_TLS_IE_32: R_386 = 33

export const R_386_TLS_LE_32: R_386 = 34

export const R_386_TLS_DTPMOD32: R_386 = 35

export const R_386_TLS_DTPOFF32: R_386 = 36

export const R_386_TLS_TPOFF32: R_386 = 37

export const R_386_SIZE32: R_386 = 38

export const R_386_TLS_GOTDESC: R_386 = 39

export const R_386_TLS_DESC_CALL: R_386 = 40

export const R_386_TLS_DESC: R_386 = 41

export const R_386_IRELATIVE: R_386 = 42

export const R_386_GOT32_X: R_386 = 43

let r386_strings: [IntName] = [
    IntName { i: 0, s: "R_386_NONE" }, IntName { i: 1, s: "R_386_32" },
    IntName { i: 2, s: "R_386_PC32" }, IntName { i: 3, s: "R_386_GOT32" },
    IntName { i: 4, s: "R_386_PLT32" }, IntName { i: 5, s: "R_386_COPY" },
    IntName { i: 6, s: "R_386_GLOB_DAT" }, IntName { i: 7, s: "R_386_JMP_SLOT" },
    IntName { i: 8, s: "R_386_RELATIVE" }, IntName { i: 9, s: "R_386_GOTOFF" },
    IntName { i: 10, s: "R_386_GOTPC" }, IntName { i: 11, s: "R_386_32PLT" },
    IntName { i: 14, s: "R_386_TLS_TPOFF" }, IntName { i: 15, s: "R_386_TLS_IE" },
    IntName { i: 16, s: "R_386_TLS_GOTIE" }, IntName { i: 17, s: "R_386_TLS_LE" },
    IntName { i: 18, s: "R_386_TLS_GD" }, IntName { i: 19, s: "R_386_TLS_LDM" },
    IntName { i: 20, s: "R_386_16" }, IntName { i: 21, s: "R_386_PC16" },
    IntName { i: 22, s: "R_386_8" }, IntName { i: 23, s: "R_386_PC8" },
    IntName { i: 24, s: "R_386_TLS_GD_32" }, IntName { i: 25, s: "R_386_TLS_GD_PUSH" },
    IntName { i: 26, s: "R_386_TLS_GD_CALL" }, IntName { i: 27, s: "R_386_TLS_GD_POP" },
    IntName { i: 28, s: "R_386_TLS_LDM_32" }, IntName { i: 29, s: "R_386_TLS_LDM_PUSH" },
    IntName { i: 30, s: "R_386_TLS_LDM_CALL" }, IntName { i: 31, s: "R_386_TLS_LDM_POP" },
    IntName { i: 32, s: "R_386_TLS_LDO_32" }, IntName { i: 33, s: "R_386_TLS_IE_32" },
    IntName { i: 34, s: "R_386_TLS_LE_32" }, IntName { i: 35, s: "R_386_TLS_DTPMOD32" },
    IntName { i: 36, s: "R_386_TLS_DTPOFF32" }, IntName { i: 37, s: "R_386_TLS_TPOFF32" },
    IntName { i: 38, s: "R_386_SIZE32" }, IntName { i: 39, s: "R_386_TLS_GOTDESC" },
    IntName { i: 40, s: "R_386_TLS_DESC_CALL" }, IntName { i: 41, s: "R_386_TLS_DESC" },
    IntName { i: 42, s: "R_386_IRELATIVE" }, IntName { i: 43, s: "R_386_GOT32X" }
]

export function (i: R_386).string() -> string {
    return string_name(i as uint32, r386_strings, false)
}

export function (i: R_386).go_string() -> string {
    return string_name(i as uint32, r386_strings, true)
}

// Relocation types for MIPS.
export type R_MIPS = integer

export const R_MIPS_NONE: R_MIPS = 0

export const R_MIPS_16: R_MIPS = 1

export const R_MIPS_32: R_MIPS = 2

export const R_MIPS_REL32: R_MIPS = 3

export const R_MIPS_26: R_MIPS = 4

export const R_MIPS_HI16: R_MIPS = 5

export const R_MIPS_LO16: R_MIPS = 6

export const R_MIPS_GPREL16: R_MIPS = 7

export const R_MIPS_LITERAL: R_MIPS = 8

export const R_MIPS_GOT16: R_MIPS = 9

export const R_MIPS_PC16: R_MIPS = 10

export const R_MIPS_CALL16: R_MIPS = 11

export const R_MIPS_GPREL32: R_MIPS = 12

export const R_MIPS_SHIFT5: R_MIPS = 16

export const R_MIPS_SHIFT6: R_MIPS = 17

export const R_MIPS_64: R_MIPS = 18

export const R_MIPS_GOT_DISP: R_MIPS = 19

export const R_MIPS_GOT_PAGE: R_MIPS = 20

export const R_MIPS_GOT_OFST: R_MIPS = 21

export const R_MIPS_GOT_HI16: R_MIPS = 22

export const R_MIPS_GOT_LO16: R_MIPS = 23

export const R_MIPS_SUB: R_MIPS = 24

export const R_MIPS_INSERT_A: R_MIPS = 25

export const R_MIPS_INSERT_B: R_MIPS = 26

export const R_MIPS_DELETE: R_MIPS = 27

export const R_MIPS_HIGHER: R_MIPS = 28

export const R_MIPS_HIGHEST: R_MIPS = 29

export const R_MIPS_CALL_HI16: R_MIPS = 30

export const R_MIPS_CALL_LO16: R_MIPS = 31

export const R_MIPS_SCN_DISP: R_MIPS = 32

export const R_MIPS_REL16: R_MIPS = 33

export const R_MIPS_ADD_IMMEDIATE: R_MIPS = 34

export const R_MIPS_PJUMP: R_MIPS = 35

export const R_MIPS_RELGOT: R_MIPS = 36

export const R_MIPS_JALR: R_MIPS = 37

export const R_MIPS_TLS_DTPMOD32: R_MIPS = 38

export const R_MIPS_TLS_DTPREL32: R_MIPS = 39

export const R_MIPS_TLS_DTPMOD64: R_MIPS = 40

export const R_MIPS_TLS_DTPREL64: R_MIPS = 41

export const R_MIPS_TLS_GD: R_MIPS = 42

export const R_MIPS_TLS_LDM: R_MIPS = 43

export const R_MIPS_TLS_DTPREL_HI16: R_MIPS = 44

export const R_MIPS_TLS_DTPREL_LO16: R_MIPS = 45

export const R_MIPS_TLS_GOTTPREL: R_MIPS = 46

export const R_MIPS_TLS_TPREL32: R_MIPS = 47

export const R_MIPS_TLS_TPREL64: R_MIPS = 48

export const R_MIPS_TLS_TPREL_HI16: R_MIPS = 49

export const R_MIPS_TLS_TPREL_LO16: R_MIPS = 50

export const R_MIPS_PC32: R_MIPS = 248

let rmips_strings: [IntName] = [
    IntName { i: 0, s: "R_MIPS_NONE" }, IntName { i: 1, s: "R_MIPS_16" },
    IntName { i: 2, s: "R_MIPS_32" }, IntName { i: 3, s: "R_MIPS_REL32" },
    IntName { i: 4, s: "R_MIPS_26" }, IntName { i: 5, s: "R_MIPS_HI16" },
    IntName { i: 6, s: "R_MIPS_LO16" }, IntName { i: 7, s: "R_MIPS_GPREL16" },
    IntName { i: 8, s: "R_MIPS_LITERAL" }, IntName { i: 9, s: "R_MIPS_GOT16" },
    IntName { i: 10, s: "R_MIPS_PC16" }, IntName { i: 11, s: "R_MIPS_CALL16" },
    IntName { i: 12, s: "R_MIPS_GPREL32" }, IntName { i: 16, s: "R_MIPS_SHIFT5" },
    IntName { i: 17, s: "R_MIPS_SHIFT6" }, IntName { i: 18, s: "R_MIPS_64" },
    IntName { i: 19, s: "R_MIPS_GOT_DISP" }, IntName { i: 20, s: "R_MIPS_GOT_PAGE" },
    IntName { i: 21, s: "R_MIPS_GOT_OFST" }, IntName { i: 22, s: "R_MIPS_GOT_HI16" },
    IntName { i: 23, s: "R_MIPS_GOT_LO16" }, IntName { i: 24, s: "R_MIPS_SUB" },
    IntName { i: 25, s: "R_MIPS_INSERT_A" }, IntName { i: 26, s: "R_MIPS_INSERT_B" },
    IntName { i: 27, s: "R_MIPS_DELETE" }, IntName { i: 28, s: "R_MIPS_HIGHER" },
    IntName { i: 29, s: "R_MIPS_HIGHEST" }, IntName { i: 30, s: "R_MIPS_CALL_HI16" },
    IntName { i: 31, s: "R_MIPS_CALL_LO16" }, IntName { i: 32, s: "R_MIPS_SCN_DISP" },
    IntName { i: 33, s: "R_MIPS_REL16" }, IntName { i: 34, s: "R_MIPS_ADD_IMMEDIATE" },
    IntName { i: 35, s: "R_MIPS_PJUMP" }, IntName { i: 36, s: "R_MIPS_RELGOT" },
    IntName { i: 37, s: "R_MIPS_JALR" }, IntName { i: 38, s: "R_MIPS_TLS_DTPMOD32" },
    IntName { i: 39, s: "R_MIPS_TLS_DTPREL32" }, IntName { i: 40, s: "R_MIPS_TLS_DTPMOD64" },
    IntName { i: 41, s: "R_MIPS_TLS_DTPREL64" }, IntName { i: 42, s: "R_MIPS_TLS_GD" },
    IntName { i: 43, s: "R_MIPS_TLS_LDM" }, IntName { i: 44, s: "R_MIPS_TLS_DTPREL_HI16" },
    IntName { i: 45, s: "R_MIPS_TLS_DTPREL_LO16" },
    IntName { i: 46, s: "R_MIPS_TLS_GOTTPREL" }, IntName { i: 47, s: "R_MIPS_TLS_TPREL32" },
    IntName { i: 48, s: "R_MIPS_TLS_TPREL64" }, IntName { i: 49, s: "R_MIPS_TLS_TPREL_HI16" },
    IntName { i: 50, s: "R_MIPS_TLS_TPREL_LO16" }, IntName { i: 248, s: "R_MIPS_PC32" }
]

export function (i: R_MIPS).string() -> string {
    return string_name(i as uint32, rmips_strings, false)
}

export function (i: R_MIPS).go_string() -> string {
    return string_name(i as uint32, rmips_strings, true)
}

// Relocation types for LoongArch.
export type R_LARCH = integer

export const R_LARCH_NONE: R_LARCH = 0

export const R_LARCH_32: R_LARCH = 1

export const R_LARCH_64: R_LARCH = 2

export const R_LARCH_RELATIVE: R_LARCH = 3

export const R_LARCH_COPY: R_LARCH = 4

export const R_LARCH_JUMP_SLOT: R_LARCH = 5

export const R_LARCH_TLS_DTPMOD32: R_LARCH = 6

export const R_LARCH_TLS_DTPMOD64: R_LARCH = 7

export const R_LARCH_TLS_DTPREL32: R_LARCH = 8

export const R_LARCH_TLS_DTPREL64: R_LARCH = 9

export const R_LARCH_TLS_TPREL32: R_LARCH = 10

export const R_LARCH_TLS_TPREL64: R_LARCH = 11

export const R_LARCH_IRELATIVE: R_LARCH = 12

export const R_LARCH_TLS_DESC32: R_LARCH = 13

export const R_LARCH_TLS_DESC64: R_LARCH = 14

export const R_LARCH_MARK_LA: R_LARCH = 20

export const R_LARCH_MARK_PCREL: R_LARCH = 21

export const R_LARCH_SOP_PUSH_PCREL: R_LARCH = 22

export const R_LARCH_SOP_PUSH_ABSOLUTE: R_LARCH = 23

export const R_LARCH_SOP_PUSH_DUP: R_LARCH = 24

export const R_LARCH_SOP_PUSH_GPREL: R_LARCH = 25

export const R_LARCH_SOP_PUSH_TLS_TPREL: R_LARCH = 26

export const R_LARCH_SOP_PUSH_TLS_GOT: R_LARCH = 27

export const R_LARCH_SOP_PUSH_TLS_GD: R_LARCH = 28

export const R_LARCH_SOP_PUSH_PLT_PCREL: R_LARCH = 29

export const R_LARCH_SOP_ASSERT: R_LARCH = 30

export const R_LARCH_SOP_NOT: R_LARCH = 31

export const R_LARCH_SOP_SUB: R_LARCH = 32

export const R_LARCH_SOP_SL: R_LARCH = 33

export const R_LARCH_SOP_SR: R_LARCH = 34

export const R_LARCH_SOP_ADD: R_LARCH = 35

export const R_LARCH_SOP_AND: R_LARCH = 36

export const R_LARCH_SOP_IF_ELSE: R_LARCH = 37

export const R_LARCH_SOP_POP_32_S_10_5: R_LARCH = 38

export const R_LARCH_SOP_POP_32_U_10_12: R_LARCH = 39

export const R_LARCH_SOP_POP_32_S_10_12: R_LARCH = 40

export const R_LARCH_SOP_POP_32_S_10_16: R_LARCH = 41

export const R_LARCH_SOP_POP_32_S_10_16_S2: R_LARCH = 42

export const R_LARCH_SOP_POP_32_S_5_20: R_LARCH = 43

export const R_LARCH_SOP_POP_32_S_0_5_10_16_S2: R_LARCH = 44

export const R_LARCH_SOP_POP_32_S_0_10_10_16_S2: R_LARCH = 45

export const R_LARCH_SOP_POP_32_U: R_LARCH = 46

export const R_LARCH_ADD8: R_LARCH = 47

export const R_LARCH_ADD16: R_LARCH = 48

export const R_LARCH_ADD24: R_LARCH = 49

export const R_LARCH_ADD32: R_LARCH = 50

export const R_LARCH_ADD64: R_LARCH = 51

export const R_LARCH_SUB8: R_LARCH = 52

export const R_LARCH_SUB16: R_LARCH = 53

export const R_LARCH_SUB24: R_LARCH = 54

export const R_LARCH_SUB32: R_LARCH = 55

export const R_LARCH_SUB64: R_LARCH = 56

export const R_LARCH_GNU_VTINHERIT: R_LARCH = 57

export const R_LARCH_GNU_VTENTRY: R_LARCH = 58

export const R_LARCH_B16: R_LARCH = 64

export const R_LARCH_B21: R_LARCH = 65

export const R_LARCH_B26: R_LARCH = 66

export const R_LARCH_ABS_HI20: R_LARCH = 67

export const R_LARCH_ABS_LO12: R_LARCH = 68

export const R_LARCH_ABS64_LO20: R_LARCH = 69

export const R_LARCH_ABS64_HI12: R_LARCH = 70

export const R_LARCH_PCALA_HI20: R_LARCH = 71

export const R_LARCH_PCALA_LO12: R_LARCH = 72

export const R_LARCH_PCALA64_LO20: R_LARCH = 73

export const R_LARCH_PCALA64_HI12: R_LARCH = 74

export const R_LARCH_GOT_PC_HI20: R_LARCH = 75

export const R_LARCH_GOT_PC_LO12: R_LARCH = 76

export const R_LARCH_GOT64_PC_LO20: R_LARCH = 77

export const R_LARCH_GOT64_PC_HI12: R_LARCH = 78

export const R_LARCH_GOT_HI20: R_LARCH = 79

export const R_LARCH_GOT_LO12: R_LARCH = 80

export const R_LARCH_GOT64_LO20: R_LARCH = 81

export const R_LARCH_GOT64_HI12: R_LARCH = 82

export const R_LARCH_TLS_LE_HI20: R_LARCH = 83

export const R_LARCH_TLS_LE_LO12: R_LARCH = 84

export const R_LARCH_TLS_LE64_LO20: R_LARCH = 85

export const R_LARCH_TLS_LE64_HI12: R_LARCH = 86

export const R_LARCH_TLS_IE_PC_HI20: R_LARCH = 87

export const R_LARCH_TLS_IE_PC_LO12: R_LARCH = 88

export const R_LARCH_TLS_IE64_PC_LO20: R_LARCH = 89

export const R_LARCH_TLS_IE64_PC_HI12: R_LARCH = 90

export const R_LARCH_TLS_IE_HI20: R_LARCH = 91

export const R_LARCH_TLS_IE_LO12: R_LARCH = 92

export const R_LARCH_TLS_IE64_LO20: R_LARCH = 93

export const R_LARCH_TLS_IE64_HI12: R_LARCH = 94

export const R_LARCH_TLS_LD_PC_HI20: R_LARCH = 95

export const R_LARCH_TLS_LD_HI20: R_LARCH = 96

export const R_LARCH_TLS_GD_PC_HI20: R_LARCH = 97

export const R_LARCH_TLS_GD_HI20: R_LARCH = 98

export const R_LARCH_32_PCREL: R_LARCH = 99

export const R_LARCH_RELAX: R_LARCH = 100

export const R_LARCH_DELETE: R_LARCH = 101

export const R_LARCH_ALIGN: R_LARCH = 102

export const R_LARCH_PCREL20_S2: R_LARCH = 103

export const R_LARCH_CFA: R_LARCH = 104

export const R_LARCH_ADD6: R_LARCH = 105

export const R_LARCH_SUB6: R_LARCH = 106

export const R_LARCH_ADD_ULEB128: R_LARCH = 107

export const R_LARCH_SUB_ULEB128: R_LARCH = 108

export const R_LARCH_64_PCREL: R_LARCH = 109

export const R_LARCH_CALL36: R_LARCH = 110

export const R_LARCH_TLS_DESC_PC_HI20: R_LARCH = 111

export const R_LARCH_TLS_DESC_PC_LO12: R_LARCH = 112

export const R_LARCH_TLS_DESC64_PC_LO20: R_LARCH = 113

export const R_LARCH_TLS_DESC64_PC_HI12: R_LARCH = 114

export const R_LARCH_TLS_DESC_HI20: R_LARCH = 115

export const R_LARCH_TLS_DESC_LO12: R_LARCH = 116

export const R_LARCH_TLS_DESC64_LO20: R_LARCH = 117

export const R_LARCH_TLS_DESC64_HI12: R_LARCH = 118

export const R_LARCH_TLS_DESC_LD: R_LARCH = 119

export const R_LARCH_TLS_DESC_CALL: R_LARCH = 120

export const R_LARCH_TLS_LE_HI20_R: R_LARCH = 121

export const R_LARCH_TLS_LE_ADD_R: R_LARCH = 122

export const R_LARCH_TLS_LE_LO12_R: R_LARCH = 123

export const R_LARCH_TLS_LD_PCREL20_S2: R_LARCH = 124

export const R_LARCH_TLS_GD_PCREL20_S2: R_LARCH = 125

export const R_LARCH_TLS_DESC_PCREL20_S2: R_LARCH = 126

let rlarch_strings: [IntName] = [
    IntName { i: 0, s: "R_LARCH_NONE" }, IntName { i: 1, s: "R_LARCH_32" },
    IntName { i: 2, s: "R_LARCH_64" }, IntName { i: 3, s: "R_LARCH_RELATIVE" },
    IntName { i: 4, s: "R_LARCH_COPY" }, IntName { i: 5, s: "R_LARCH_JUMP_SLOT" },
    IntName { i: 6, s: "R_LARCH_TLS_DTPMOD32" }, IntName { i: 7, s: "R_LARCH_TLS_DTPMOD64" },
    IntName { i: 8, s: "R_LARCH_TLS_DTPREL32" }, IntName { i: 9, s: "R_LARCH_TLS_DTPREL64" },
    IntName { i: 10, s: "R_LARCH_TLS_TPREL32" }, IntName { i: 11, s: "R_LARCH_TLS_TPREL64" },
    IntName { i: 12, s: "R_LARCH_IRELATIVE" }, IntName { i: 13, s: "R_LARCH_TLS_DESC32" },
    IntName { i: 14, s: "R_LARCH_TLS_DESC64" }, IntName { i: 20, s: "R_LARCH_MARK_LA" },
    IntName { i: 21, s: "R_LARCH_MARK_PCREL" }, IntName { i: 22, s: "R_LARCH_SOP_PUSH_PCREL" },
    IntName { i: 23, s: "R_LARCH_SOP_PUSH_ABSOLUTE" },
    IntName { i: 24, s: "R_LARCH_SOP_PUSH_DUP" },
    IntName { i: 25, s: "R_LARCH_SOP_PUSH_GPREL" },
    IntName { i: 26, s: "R_LARCH_SOP_PUSH_TLS_TPREL" },
    IntName { i: 27, s: "R_LARCH_SOP_PUSH_TLS_GOT" },
    IntName { i: 28, s: "R_LARCH_SOP_PUSH_TLS_GD" },
    IntName { i: 29, s: "R_LARCH_SOP_PUSH_PLT_PCREL" },
    IntName { i: 30, s: "R_LARCH_SOP_ASSERT" }, IntName { i: 31, s: "R_LARCH_SOP_NOT" },
    IntName { i: 32, s: "R_LARCH_SOP_SUB" }, IntName { i: 33, s: "R_LARCH_SOP_SL" },
    IntName { i: 34, s: "R_LARCH_SOP_SR" }, IntName { i: 35, s: "R_LARCH_SOP_ADD" },
    IntName { i: 36, s: "R_LARCH_SOP_AND" }, IntName { i: 37, s: "R_LARCH_SOP_IF_ELSE" },
    IntName { i: 38, s: "R_LARCH_SOP_POP_32_S_10_5" },
    IntName { i: 39, s: "R_LARCH_SOP_POP_32_U_10_12" },
    IntName { i: 40, s: "R_LARCH_SOP_POP_32_S_10_12" },
    IntName { i: 41, s: "R_LARCH_SOP_POP_32_S_10_16" },
    IntName { i: 42, s: "R_LARCH_SOP_POP_32_S_10_16_S2" },
    IntName { i: 43, s: "R_LARCH_SOP_POP_32_S_5_20" },
    IntName { i: 44, s: "R_LARCH_SOP_POP_32_S_0_5_10_16_S2" },
    IntName { i: 45, s: "R_LARCH_SOP_POP_32_S_0_10_10_16_S2" },
    IntName { i: 46, s: "R_LARCH_SOP_POP_32_U" }, IntName { i: 47, s: "R_LARCH_ADD8" },
    IntName { i: 48, s: "R_LARCH_ADD16" }, IntName { i: 49, s: "R_LARCH_ADD24" },
    IntName { i: 50, s: "R_LARCH_ADD32" }, IntName { i: 51, s: "R_LARCH_ADD64" },
    IntName { i: 52, s: "R_LARCH_SUB8" }, IntName { i: 53, s: "R_LARCH_SUB16" },
    IntName { i: 54, s: "R_LARCH_SUB24" }, IntName { i: 55, s: "R_LARCH_SUB32" },
    IntName { i: 56, s: "R_LARCH_SUB64" }, IntName { i: 57, s: "R_LARCH_GNU_VTINHERIT" },
    IntName { i: 58, s: "R_LARCH_GNU_VTENTRY" }, IntName { i: 64, s: "R_LARCH_B16" },
    IntName { i: 65, s: "R_LARCH_B21" }, IntName { i: 66, s: "R_LARCH_B26" },
    IntName { i: 67, s: "R_LARCH_ABS_HI20" }, IntName { i: 68, s: "R_LARCH_ABS_LO12" },
    IntName { i: 69, s: "R_LARCH_ABS64_LO20" }, IntName { i: 70, s: "R_LARCH_ABS64_HI12" },
    IntName { i: 71, s: "R_LARCH_PCALA_HI20" }, IntName { i: 72, s: "R_LARCH_PCALA_LO12" },
    IntName { i: 73, s: "R_LARCH_PCALA64_LO20" }, IntName { i: 74, s: "R_LARCH_PCALA64_HI12" },
    IntName { i: 75, s: "R_LARCH_GOT_PC_HI20" }, IntName { i: 76, s: "R_LARCH_GOT_PC_LO12" },
    IntName { i: 77, s: "R_LARCH_GOT64_PC_LO20" },
    IntName { i: 78, s: "R_LARCH_GOT64_PC_HI12" }, IntName { i: 79, s: "R_LARCH_GOT_HI20" },
    IntName { i: 80, s: "R_LARCH_GOT_LO12" }, IntName { i: 81, s: "R_LARCH_GOT64_LO20" },
    IntName { i: 82, s: "R_LARCH_GOT64_HI12" }, IntName { i: 83, s: "R_LARCH_TLS_LE_HI20" },
    IntName { i: 84, s: "R_LARCH_TLS_LE_LO12" }, IntName { i: 85, s: "R_LARCH_TLS_LE64_LO20" },
    IntName { i: 86, s: "R_LARCH_TLS_LE64_HI12" },
    IntName { i: 87, s: "R_LARCH_TLS_IE_PC_HI20" },
    IntName { i: 88, s: "R_LARCH_TLS_IE_PC_LO12" },
    IntName { i: 89, s: "R_LARCH_TLS_IE64_PC_LO20" },
    IntName { i: 90, s: "R_LARCH_TLS_IE64_PC_HI12" },
    IntName { i: 91, s: "R_LARCH_TLS_IE_HI20" }, IntName { i: 92, s: "R_LARCH_TLS_IE_LO12" },
    IntName { i: 93, s: "R_LARCH_TLS_IE64_LO20" },
    IntName { i: 94, s: "R_LARCH_TLS_IE64_HI12" },
    IntName { i: 95, s: "R_LARCH_TLS_LD_PC_HI20" },
    IntName { i: 96, s: "R_LARCH_TLS_LD_HI20" },
    IntName { i: 97, s: "R_LARCH_TLS_GD_PC_HI20" },
    IntName { i: 98, s: "R_LARCH_TLS_GD_HI20" }, IntName { i: 99, s: "R_LARCH_32_PCREL" },
    IntName { i: 100, s: "R_LARCH_RELAX" }, IntName { i: 101, s: "R_LARCH_DELETE" },
    IntName { i: 102, s: "R_LARCH_ALIGN" }, IntName { i: 103, s: "R_LARCH_PCREL20_S2" },
    IntName { i: 104, s: "R_LARCH_CFA" }, IntName { i: 105, s: "R_LARCH_ADD6" },
    IntName { i: 106, s: "R_LARCH_SUB6" }, IntName { i: 107, s: "R_LARCH_ADD_ULEB128" },
    IntName { i: 108, s: "R_LARCH_SUB_ULEB128" }, IntName { i: 109, s: "R_LARCH_64_PCREL" },
    IntName { i: 110, s: "R_LARCH_CALL36" }, IntName { i: 111, s: "R_LARCH_TLS_DESC_PC_HI20" },
    IntName { i: 112, s: "R_LARCH_TLS_DESC_PC_LO12" },
    IntName { i: 113, s: "R_LARCH_TLS_DESC64_PC_LO20" },
    IntName { i: 114, s: "R_LARCH_TLS_DESC64_PC_HI12" },
    IntName { i: 115, s: "R_LARCH_TLS_DESC_HI20" },
    IntName { i: 116, s: "R_LARCH_TLS_DESC_LO12" },
    IntName { i: 117, s: "R_LARCH_TLS_DESC64_LO20" },
    IntName { i: 118, s: "R_LARCH_TLS_DESC64_HI12" },
    IntName { i: 119, s: "R_LARCH_TLS_DESC_LD" },
    IntName { i: 120, s: "R_LARCH_TLS_DESC_CALL" },
    IntName { i: 121, s: "R_LARCH_TLS_LE_HI20_R" },
    IntName { i: 122, s: "R_LARCH_TLS_LE_ADD_R" },
    IntName { i: 123, s: "R_LARCH_TLS_LE_LO12_R" },
    IntName { i: 124, s: "R_LARCH_TLS_LD_PCREL20_S2" },
    IntName { i: 125, s: "R_LARCH_TLS_GD_PCREL20_S2" },
    IntName { i: 126, s: "R_LARCH_TLS_DESC_PCREL20_S2" }
]

export function (i: R_LARCH).string() -> string {
    return string_name(i as uint32, rlarch_strings, false)
}

export function (i: R_LARCH).go_string() -> string {
    return string_name(i as uint32, rlarch_strings, true)
}

// Relocation types for PowerPC.
// Values that are shared by both R_PPC and R_PPC64 are prefixed with
// R_POWERPC_ in the ELF standard. For the R_PPC type, the relevant
// shared relocations have been renamed with the prefix R_PPC_.
// The original name follows the value in a comment.
export type R_PPC = integer

export const R_PPC_NONE: R_PPC = 0

export const R_PPC_ADDR32: R_PPC = 1

export const R_PPC_ADDR24: R_PPC = 2

export const R_PPC_ADDR16: R_PPC = 3

export const R_PPC_ADDR16_LO: R_PPC = 4

export const R_PPC_ADDR16_HI: R_PPC = 5

export const R_PPC_ADDR16_HA: R_PPC = 6

export const R_PPC_ADDR14: R_PPC = 7

export const R_PPC_ADDR14_BRTAKEN: R_PPC = 8

export const R_PPC_ADDR14_BRNTAKEN: R_PPC = 9

export const R_PPC_REL24: R_PPC = 10

export const R_PPC_REL14: R_PPC = 11

export const R_PPC_REL14_BRTAKEN: R_PPC = 12

export const R_PPC_REL14_BRNTAKEN: R_PPC = 13

export const R_PPC_GOT16: R_PPC = 14

export const R_PPC_GOT16_LO: R_PPC = 15

export const R_PPC_GOT16_HI: R_PPC = 16

export const R_PPC_GOT16_HA: R_PPC = 17

export const R_PPC_PLTREL24: R_PPC = 18

export const R_PPC_COPY: R_PPC = 19

export const R_PPC_GLOB_DAT: R_PPC = 20

export const R_PPC_JMP_SLOT: R_PPC = 21

export const R_PPC_RELATIVE: R_PPC = 22

export const R_PPC_LOCAL24_PC: R_PPC = 23

export const R_PPC_UADDR32: R_PPC = 24

export const R_PPC_UADDR16: R_PPC = 25

export const R_PPC_REL32: R_PPC = 26

export const R_PPC_PLT32: R_PPC = 27

export const R_PPC_PLTREL32: R_PPC = 28

export const R_PPC_PLT16_LO: R_PPC = 29

export const R_PPC_PLT16_HI: R_PPC = 30

export const R_PPC_PLT16_HA: R_PPC = 31

export const R_PPC_SDAREL16: R_PPC = 32

export const R_PPC_SECTOFF: R_PPC = 33

export const R_PPC_SECTOFF_LO: R_PPC = 34

export const R_PPC_SECTOFF_HI: R_PPC = 35

export const R_PPC_SECTOFF_HA: R_PPC = 36

export const R_PPC_TLS: R_PPC = 67

export const R_PPC_DTPMOD32: R_PPC = 68

export const R_PPC_TPREL16: R_PPC = 69

export const R_PPC_TPREL16_LO: R_PPC = 70

export const R_PPC_TPREL16_HI: R_PPC = 71

export const R_PPC_TPREL16_HA: R_PPC = 72

export const R_PPC_TPREL32: R_PPC = 73

export const R_PPC_DTPREL16: R_PPC = 74

export const R_PPC_DTPREL16_LO: R_PPC = 75

export const R_PPC_DTPREL16_HI: R_PPC = 76

export const R_PPC_DTPREL16_HA: R_PPC = 77

export const R_PPC_DTPREL32: R_PPC = 78

export const R_PPC_GOT_TLSGD16: R_PPC = 79

export const R_PPC_GOT_TLSGD16_LO: R_PPC = 80

export const R_PPC_GOT_TLSGD16_HI: R_PPC = 81

export const R_PPC_GOT_TLSGD16_HA: R_PPC = 82

export const R_PPC_GOT_TLSLD16: R_PPC = 83

export const R_PPC_GOT_TLSLD16_LO: R_PPC = 84

export const R_PPC_GOT_TLSLD16_HI: R_PPC = 85

export const R_PPC_GOT_TLSLD16_HA: R_PPC = 86

export const R_PPC_GOT_TPREL16: R_PPC = 87

export const R_PPC_GOT_TPREL16_LO: R_PPC = 88

export const R_PPC_GOT_TPREL16_HI: R_PPC = 89

export const R_PPC_GOT_TPREL16_HA: R_PPC = 90

export const R_PPC_EMB_NADDR32: R_PPC = 101

export const R_PPC_EMB_NADDR16: R_PPC = 102

export const R_PPC_EMB_NADDR16_LO: R_PPC = 103

export const R_PPC_EMB_NADDR16_HI: R_PPC = 104

export const R_PPC_EMB_NADDR16_HA: R_PPC = 105

export const R_PPC_EMB_SDAI16: R_PPC = 106

export const R_PPC_EMB_SDA2_I16: R_PPC = 107

export const R_PPC_EMB_SDA2_REL: R_PPC = 108

export const R_PPC_EMB_SDA21: R_PPC = 109

export const R_PPC_EMB_MRKREF: R_PPC = 110

export const R_PPC_EMB_RELSEC16: R_PPC = 111

export const R_PPC_EMB_RELST_LO: R_PPC = 112

export const R_PPC_EMB_RELST_HI: R_PPC = 113

export const R_PPC_EMB_RELST_HA: R_PPC = 114

export const R_PPC_EMB_BIT_FLD: R_PPC = 115

export const R_PPC_EMB_RELSDA: R_PPC = 116

let rppc_strings: [IntName] = [
    IntName { i: 0, s: "R_PPC_NONE" }, IntName { i: 1, s: "R_PPC_ADDR32" },
    IntName { i: 2, s: "R_PPC_ADDR24" }, IntName { i: 3, s: "R_PPC_ADDR16" },
    IntName { i: 4, s: "R_PPC_ADDR16_LO" }, IntName { i: 5, s: "R_PPC_ADDR16_HI" },
    IntName { i: 6, s: "R_PPC_ADDR16_HA" }, IntName { i: 7, s: "R_PPC_ADDR14" },
    IntName { i: 8, s: "R_PPC_ADDR14_BRTAKEN" }, IntName { i: 9, s: "R_PPC_ADDR14_BRNTAKEN" },
    IntName { i: 10, s: "R_PPC_REL24" }, IntName { i: 11, s: "R_PPC_REL14" },
    IntName { i: 12, s: "R_PPC_REL14_BRTAKEN" }, IntName { i: 13, s: "R_PPC_REL14_BRNTAKEN" },
    IntName { i: 14, s: "R_PPC_GOT16" }, IntName { i: 15, s: "R_PPC_GOT16_LO" },
    IntName { i: 16, s: "R_PPC_GOT16_HI" }, IntName { i: 17, s: "R_PPC_GOT16_HA" },
    IntName { i: 18, s: "R_PPC_PLTREL24" }, IntName { i: 19, s: "R_PPC_COPY" },
    IntName { i: 20, s: "R_PPC_GLOB_DAT" }, IntName { i: 21, s: "R_PPC_JMP_SLOT" },
    IntName { i: 22, s: "R_PPC_RELATIVE" }, IntName { i: 23, s: "R_PPC_LOCAL24PC" },
    IntName { i: 24, s: "R_PPC_UADDR32" }, IntName { i: 25, s: "R_PPC_UADDR16" },
    IntName { i: 26, s: "R_PPC_REL32" }, IntName { i: 27, s: "R_PPC_PLT32" },
    IntName { i: 28, s: "R_PPC_PLTREL32" }, IntName { i: 29, s: "R_PPC_PLT16_LO" },
    IntName { i: 30, s: "R_PPC_PLT16_HI" }, IntName { i: 31, s: "R_PPC_PLT16_HA" },
    IntName { i: 32, s: "R_PPC_SDAREL16" }, IntName { i: 33, s: "R_PPC_SECTOFF" },
    IntName { i: 34, s: "R_PPC_SECTOFF_LO" }, IntName { i: 35, s: "R_PPC_SECTOFF_HI" },
    IntName { i: 36, s: "R_PPC_SECTOFF_HA" }, IntName { i: 67, s: "R_PPC_TLS" },
    IntName { i: 68, s: "R_PPC_DTPMOD32" }, IntName { i: 69, s: "R_PPC_TPREL16" },
    IntName { i: 70, s: "R_PPC_TPREL16_LO" }, IntName { i: 71, s: "R_PPC_TPREL16_HI" },
    IntName { i: 72, s: "R_PPC_TPREL16_HA" }, IntName { i: 73, s: "R_PPC_TPREL32" },
    IntName { i: 74, s: "R_PPC_DTPREL16" }, IntName { i: 75, s: "R_PPC_DTPREL16_LO" },
    IntName { i: 76, s: "R_PPC_DTPREL16_HI" }, IntName { i: 77, s: "R_PPC_DTPREL16_HA" },
    IntName { i: 78, s: "R_PPC_DTPREL32" }, IntName { i: 79, s: "R_PPC_GOT_TLSGD16" },
    IntName { i: 80, s: "R_PPC_GOT_TLSGD16_LO" }, IntName { i: 81, s: "R_PPC_GOT_TLSGD16_HI" },
    IntName { i: 82, s: "R_PPC_GOT_TLSGD16_HA" }, IntName { i: 83, s: "R_PPC_GOT_TLSLD16" },
    IntName { i: 84, s: "R_PPC_GOT_TLSLD16_LO" }, IntName { i: 85, s: "R_PPC_GOT_TLSLD16_HI" },
    IntName { i: 86, s: "R_PPC_GOT_TLSLD16_HA" }, IntName { i: 87, s: "R_PPC_GOT_TPREL16" },
    IntName { i: 88, s: "R_PPC_GOT_TPREL16_LO" }, IntName { i: 89, s: "R_PPC_GOT_TPREL16_HI" },
    IntName { i: 90, s: "R_PPC_GOT_TPREL16_HA" }, IntName { i: 101, s: "R_PPC_EMB_NADDR32" },
    IntName { i: 102, s: "R_PPC_EMB_NADDR16" }, IntName { i: 103, s: "R_PPC_EMB_NADDR16_LO" },
    IntName { i: 104, s: "R_PPC_EMB_NADDR16_HI" },
    IntName { i: 105, s: "R_PPC_EMB_NADDR16_HA" }, IntName { i: 106, s: "R_PPC_EMB_SDAI16" },
    IntName { i: 107, s: "R_PPC_EMB_SDA2I16" }, IntName { i: 108, s: "R_PPC_EMB_SDA2REL" },
    IntName { i: 109, s: "R_PPC_EMB_SDA21" }, IntName { i: 110, s: "R_PPC_EMB_MRKREF" },
    IntName { i: 111, s: "R_PPC_EMB_RELSEC16" }, IntName { i: 112, s: "R_PPC_EMB_RELST_LO" },
    IntName { i: 113, s: "R_PPC_EMB_RELST_HI" }, IntName { i: 114, s: "R_PPC_EMB_RELST_HA" },
    IntName { i: 115, s: "R_PPC_EMB_BIT_FLD" }, IntName { i: 116, s: "R_PPC_EMB_RELSDA" }
]

export function (i: R_PPC).string() -> string {
    return string_name(i as uint32, rppc_strings, false)
}

export function (i: R_PPC).go_string() -> string {
    return string_name(i as uint32, rppc_strings, true)
}

// Relocation types for 64-bit PowerPC or Power Architecture processors.
// Values that are shared by both R_PPC and R_PPC64 are prefixed with
// R_POWERPC_ in the ELF standard. For the R_PPC64 type, the relevant
// shared relocations have been renamed with the prefix R_PPC64_.
// The original name follows the value in a comment.
export type R_PPC64 = integer

export const R_PPC64_NONE: R_PPC64 = 0

export const R_PPC64_ADDR32: R_PPC64 = 1

export const R_PPC64_ADDR24: R_PPC64 = 2

export const R_PPC64_ADDR16: R_PPC64 = 3

export const R_PPC64_ADDR16_LO: R_PPC64 = 4

export const R_PPC64_ADDR16_HI: R_PPC64 = 5

export const R_PPC64_ADDR16_HA: R_PPC64 = 6

export const R_PPC64_ADDR14: R_PPC64 = 7

export const R_PPC64_ADDR14_BRTAKEN: R_PPC64 = 8

export const R_PPC64_ADDR14_BRNTAKEN: R_PPC64 = 9

export const R_PPC64_REL24: R_PPC64 = 10

export const R_PPC64_REL14: R_PPC64 = 11

export const R_PPC64_REL14_BRTAKEN: R_PPC64 = 12

export const R_PPC64_REL14_BRNTAKEN: R_PPC64 = 13

export const R_PPC64_GOT16: R_PPC64 = 14

export const R_PPC64_GOT16_LO: R_PPC64 = 15

export const R_PPC64_GOT16_HI: R_PPC64 = 16

export const R_PPC64_GOT16_HA: R_PPC64 = 17

export const R_PPC64_COPY: R_PPC64 = 19

export const R_PPC64_GLOB_DAT: R_PPC64 = 20

export const R_PPC64_JMP_SLOT: R_PPC64 = 21

export const R_PPC64_RELATIVE: R_PPC64 = 22

export const R_PPC64_UADDR32: R_PPC64 = 24

export const R_PPC64_UADDR16: R_PPC64 = 25

export const R_PPC64_REL32: R_PPC64 = 26

export const R_PPC64_PLT32: R_PPC64 = 27

export const R_PPC64_PLTREL32: R_PPC64 = 28

export const R_PPC64_PLT16_LO: R_PPC64 = 29

export const R_PPC64_PLT16_HI: R_PPC64 = 30

export const R_PPC64_PLT16_HA: R_PPC64 = 31

export const R_PPC64_SECTOFF: R_PPC64 = 33

export const R_PPC64_SECTOFF_LO: R_PPC64 = 34

export const R_PPC64_SECTOFF_HI: R_PPC64 = 35

export const R_PPC64_SECTOFF_HA: R_PPC64 = 36

export const R_PPC64_REL30: R_PPC64 = 37

export const R_PPC64_ADDR64: R_PPC64 = 38

export const R_PPC64_ADDR16_HIGHER: R_PPC64 = 39

export const R_PPC64_ADDR16_HIGHERA: R_PPC64 = 40

export const R_PPC64_ADDR16_HIGHEST: R_PPC64 = 41

export const R_PPC64_ADDR16_HIGHESTA: R_PPC64 = 42

export const R_PPC64_UADDR64: R_PPC64 = 43

export const R_PPC64_REL64: R_PPC64 = 44

export const R_PPC64_PLT64: R_PPC64 = 45

export const R_PPC64_PLTREL64: R_PPC64 = 46

export const R_PPC64_TOC16: R_PPC64 = 47

export const R_PPC64_TOC16_LO: R_PPC64 = 48

export const R_PPC64_TOC16_HI: R_PPC64 = 49

export const R_PPC64_TOC16_HA: R_PPC64 = 50

export const R_PPC64_TOC: R_PPC64 = 51

export const R_PPC64_PLTGOT16: R_PPC64 = 52

export const R_PPC64_PLTGOT16_LO: R_PPC64 = 53

export const R_PPC64_PLTGOT16_HI: R_PPC64 = 54

export const R_PPC64_PLTGOT16_HA: R_PPC64 = 55

export const R_PPC64_ADDR16_DS: R_PPC64 = 56

export const R_PPC64_ADDR16_LO_DS: R_PPC64 = 57

export const R_PPC64_GOT16_DS: R_PPC64 = 58

export const R_PPC64_GOT16_LO_DS: R_PPC64 = 59

export const R_PPC64_PLT16_LO_DS: R_PPC64 = 60

export const R_PPC64_SECTOFF_DS: R_PPC64 = 61

export const R_PPC64_SECTOFF_LO_DS: R_PPC64 = 62

export const R_PPC64_TOC16_DS: R_PPC64 = 63

export const R_PPC64_TOC16_LO_DS: R_PPC64 = 64

export const R_PPC64_PLTGOT16_DS: R_PPC64 = 65

export const R_PPC64_PLTGOT_LO_DS: R_PPC64 = 66

export const R_PPC64_TLS: R_PPC64 = 67

export const R_PPC64_DTPMOD64: R_PPC64 = 68

export const R_PPC64_TPREL16: R_PPC64 = 69

export const R_PPC64_TPREL16_LO: R_PPC64 = 70

export const R_PPC64_TPREL16_HI: R_PPC64 = 71

export const R_PPC64_TPREL16_HA: R_PPC64 = 72

export const R_PPC64_TPREL64: R_PPC64 = 73

export const R_PPC64_DTPREL16: R_PPC64 = 74

export const R_PPC64_DTPREL16_LO: R_PPC64 = 75

export const R_PPC64_DTPREL16_HI: R_PPC64 = 76

export const R_PPC64_DTPREL16_HA: R_PPC64 = 77

export const R_PPC64_DTPREL64: R_PPC64 = 78

export const R_PPC64_GOT_TLSGD16: R_PPC64 = 79

export const R_PPC64_GOT_TLSGD16_LO: R_PPC64 = 80

export const R_PPC64_GOT_TLSGD16_HI: R_PPC64 = 81

export const R_PPC64_GOT_TLSGD16_HA: R_PPC64 = 82

export const R_PPC64_GOT_TLSLD16: R_PPC64 = 83

export const R_PPC64_GOT_TLSLD16_LO: R_PPC64 = 84

export const R_PPC64_GOT_TLSLD16_HI: R_PPC64 = 85

export const R_PPC64_GOT_TLSLD16_HA: R_PPC64 = 86

export const R_PPC64_GOT_TPREL16_DS: R_PPC64 = 87

export const R_PPC64_GOT_TPREL16_LO_DS: R_PPC64 = 88

export const R_PPC64_GOT_TPREL16_HI: R_PPC64 = 89

export const R_PPC64_GOT_TPREL16_HA: R_PPC64 = 90

export const R_PPC64_GOT_DTPREL16_DS: R_PPC64 = 91

export const R_PPC64_GOT_DTPREL16_LO_DS: R_PPC64 = 92

export const R_PPC64_GOT_DTPREL16_HI: R_PPC64 = 93

export const R_PPC64_GOT_DTPREL16_HA: R_PPC64 = 94

export const R_PPC64_TPREL16_DS: R_PPC64 = 95

export const R_PPC64_TPREL16_LO_DS: R_PPC64 = 96

export const R_PPC64_TPREL16_HIGHER: R_PPC64 = 97

export const R_PPC64_TPREL16_HIGHERA: R_PPC64 = 98

export const R_PPC64_TPREL16_HIGHEST: R_PPC64 = 99

export const R_PPC64_TPREL16_HIGHESTA: R_PPC64 = 100

export const R_PPC64_DTPREL16_DS: R_PPC64 = 101

export const R_PPC64_DTPREL16_LO_DS: R_PPC64 = 102

export const R_PPC64_DTPREL16_HIGHER: R_PPC64 = 103

export const R_PPC64_DTPREL16_HIGHERA: R_PPC64 = 104

export const R_PPC64_DTPREL16_HIGHEST: R_PPC64 = 105

export const R_PPC64_DTPREL16_HIGHESTA: R_PPC64 = 106

export const R_PPC64_TLSGD: R_PPC64 = 107

export const R_PPC64_TLSLD: R_PPC64 = 108

export const R_PPC64_TOCSAVE: R_PPC64 = 109

export const R_PPC64_ADDR16_HIGH: R_PPC64 = 110

export const R_PPC64_ADDR16_HIGHA: R_PPC64 = 111

export const R_PPC64_TPREL16_HIGH: R_PPC64 = 112

export const R_PPC64_TPREL16_HIGHA: R_PPC64 = 113

export const R_PPC64_DTPREL16_HIGH: R_PPC64 = 114

export const R_PPC64_DTPREL16_HIGHA: R_PPC64 = 115

export const R_PPC64_REL24_NOTOC: R_PPC64 = 116

export const R_PPC64_ADDR64_LOCAL: R_PPC64 = 117

export const R_PPC64_ENTRY: R_PPC64 = 118

export const R_PPC64_PLTSEQ: R_PPC64 = 119

export const R_PPC64_PLTCALL: R_PPC64 = 120

export const R_PPC64_PLTSEQ_NOTOC: R_PPC64 = 121

export const R_PPC64_PLTCALL_NOTOC: R_PPC64 = 122

export const R_PPC64_PCREL_OPT: R_PPC64 = 123

export const R_PPC64_REL24_P9_NOTOC: R_PPC64 = 124

export const R_PPC64_D34: R_PPC64 = 128

export const R_PPC64_D34_LO: R_PPC64 = 129

export const R_PPC64_D34_HI30: R_PPC64 = 130

export const R_PPC64_D34_HA30: R_PPC64 = 131

export const R_PPC64_PCREL34: R_PPC64 = 132

export const R_PPC64_GOT_PCREL34: R_PPC64 = 133

export const R_PPC64_PLT_PCREL34: R_PPC64 = 134

export const R_PPC64_PLT_PCREL34_NOTOC: R_PPC64 = 135

export const R_PPC64_ADDR16_HIGHER34: R_PPC64 = 136

export const R_PPC64_ADDR16_HIGHERA34: R_PPC64 = 137

export const R_PPC64_ADDR16_HIGHEST34: R_PPC64 = 138

export const R_PPC64_ADDR16_HIGHESTA34: R_PPC64 = 139

export const R_PPC64_REL16_HIGHER34: R_PPC64 = 140

export const R_PPC64_REL16_HIGHERA34: R_PPC64 = 141

export const R_PPC64_REL16_HIGHEST34: R_PPC64 = 142

export const R_PPC64_REL16_HIGHESTA34: R_PPC64 = 143

export const R_PPC64_D28: R_PPC64 = 144

export const R_PPC64_PCREL28: R_PPC64 = 145

export const R_PPC64_TPREL34: R_PPC64 = 146

export const R_PPC64_DTPREL34: R_PPC64 = 147

export const R_PPC64_GOT_TLSGD_PCREL34: R_PPC64 = 148

export const R_PPC64_GOT_TLSLD_PCREL34: R_PPC64 = 149

export const R_PPC64_GOT_TPREL_PCREL34: R_PPC64 = 150

export const R_PPC64_GOT_DTPREL_PCREL34: R_PPC64 = 151

export const R_PPC64_REL16_HIGH: R_PPC64 = 240

export const R_PPC64_REL16_HIGHA: R_PPC64 = 241

export const R_PPC64_REL16_HIGHER: R_PPC64 = 242

export const R_PPC64_REL16_HIGHERA: R_PPC64 = 243

export const R_PPC64_REL16_HIGHEST: R_PPC64 = 244

export const R_PPC64_REL16_HIGHESTA: R_PPC64 = 245

export const R_PPC64_REL16_DX_HA: R_PPC64 = 246

export const R_PPC64_JMP_IREL: R_PPC64 = 247

export const R_PPC64_IRELATIVE: R_PPC64 = 248

export const R_PPC64_REL16: R_PPC64 = 249

export const R_PPC64_REL16_LO: R_PPC64 = 250

export const R_PPC64_REL16_HI: R_PPC64 = 251

export const R_PPC64_REL16_HA: R_PPC64 = 252

export const R_PPC64_GNU_VTINHERIT: R_PPC64 = 253

export const R_PPC64_GNU_VTENTRY: R_PPC64 = 254

let rppc64_strings: [IntName] = [
    IntName { i: 0, s: "R_PPC64_NONE" }, IntName { i: 1, s: "R_PPC64_ADDR32" },
    IntName { i: 2, s: "R_PPC64_ADDR24" }, IntName { i: 3, s: "R_PPC64_ADDR16" },
    IntName { i: 4, s: "R_PPC64_ADDR16_LO" }, IntName { i: 5, s: "R_PPC64_ADDR16_HI" },
    IntName { i: 6, s: "R_PPC64_ADDR16_HA" }, IntName { i: 7, s: "R_PPC64_ADDR14" },
    IntName { i: 8, s: "R_PPC64_ADDR14_BRTAKEN" },
    IntName { i: 9, s: "R_PPC64_ADDR14_BRNTAKEN" }, IntName { i: 10, s: "R_PPC64_REL24" },
    IntName { i: 11, s: "R_PPC64_REL14" }, IntName { i: 12, s: "R_PPC64_REL14_BRTAKEN" },
    IntName { i: 13, s: "R_PPC64_REL14_BRNTAKEN" }, IntName { i: 14, s: "R_PPC64_GOT16" },
    IntName { i: 15, s: "R_PPC64_GOT16_LO" }, IntName { i: 16, s: "R_PPC64_GOT16_HI" },
    IntName { i: 17, s: "R_PPC64_GOT16_HA" }, IntName { i: 19, s: "R_PPC64_COPY" },
    IntName { i: 20, s: "R_PPC64_GLOB_DAT" }, IntName { i: 21, s: "R_PPC64_JMP_SLOT" },
    IntName { i: 22, s: "R_PPC64_RELATIVE" }, IntName { i: 24, s: "R_PPC64_UADDR32" },
    IntName { i: 25, s: "R_PPC64_UADDR16" }, IntName { i: 26, s: "R_PPC64_REL32" },
    IntName { i: 27, s: "R_PPC64_PLT32" }, IntName { i: 28, s: "R_PPC64_PLTREL32" },
    IntName { i: 29, s: "R_PPC64_PLT16_LO" }, IntName { i: 30, s: "R_PPC64_PLT16_HI" },
    IntName { i: 31, s: "R_PPC64_PLT16_HA" }, IntName { i: 33, s: "R_PPC64_SECTOFF" },
    IntName { i: 34, s: "R_PPC64_SECTOFF_LO" }, IntName { i: 35, s: "R_PPC64_SECTOFF_HI" },
    IntName { i: 36, s: "R_PPC64_SECTOFF_HA" }, IntName { i: 37, s: "R_PPC64_REL30" },
    IntName { i: 38, s: "R_PPC64_ADDR64" }, IntName { i: 39, s: "R_PPC64_ADDR16_HIGHER" },
    IntName { i: 40, s: "R_PPC64_ADDR16_HIGHERA" },
    IntName { i: 41, s: "R_PPC64_ADDR16_HIGHEST" },
    IntName { i: 42, s: "R_PPC64_ADDR16_HIGHESTA" }, IntName { i: 43, s: "R_PPC64_UADDR64" },
    IntName { i: 44, s: "R_PPC64_REL64" }, IntName { i: 45, s: "R_PPC64_PLT64" },
    IntName { i: 46, s: "R_PPC64_PLTREL64" }, IntName { i: 47, s: "R_PPC64_TOC16" },
    IntName { i: 48, s: "R_PPC64_TOC16_LO" }, IntName { i: 49, s: "R_PPC64_TOC16_HI" },
    IntName { i: 50, s: "R_PPC64_TOC16_HA" }, IntName { i: 51, s: "R_PPC64_TOC" },
    IntName { i: 52, s: "R_PPC64_PLTGOT16" }, IntName { i: 53, s: "R_PPC64_PLTGOT16_LO" },
    IntName { i: 54, s: "R_PPC64_PLTGOT16_HI" }, IntName { i: 55, s: "R_PPC64_PLTGOT16_HA" },
    IntName { i: 56, s: "R_PPC64_ADDR16_DS" }, IntName { i: 57, s: "R_PPC64_ADDR16_LO_DS" },
    IntName { i: 58, s: "R_PPC64_GOT16_DS" }, IntName { i: 59, s: "R_PPC64_GOT16_LO_DS" },
    IntName { i: 60, s: "R_PPC64_PLT16_LO_DS" }, IntName { i: 61, s: "R_PPC64_SECTOFF_DS" },
    IntName { i: 62, s: "R_PPC64_SECTOFF_LO_DS" }, IntName { i: 63, s: "R_PPC64_TOC16_DS" },
    IntName { i: 64, s: "R_PPC64_TOC16_LO_DS" }, IntName { i: 65, s: "R_PPC64_PLTGOT16_DS" },
    IntName { i: 66, s: "R_PPC64_PLTGOT_LO_DS" }, IntName { i: 67, s: "R_PPC64_TLS" },
    IntName { i: 68, s: "R_PPC64_DTPMOD64" }, IntName { i: 69, s: "R_PPC64_TPREL16" },
    IntName { i: 70, s: "R_PPC64_TPREL16_LO" }, IntName { i: 71, s: "R_PPC64_TPREL16_HI" },
    IntName { i: 72, s: "R_PPC64_TPREL16_HA" }, IntName { i: 73, s: "R_PPC64_TPREL64" },
    IntName { i: 74, s: "R_PPC64_DTPREL16" }, IntName { i: 75, s: "R_PPC64_DTPREL16_LO" },
    IntName { i: 76, s: "R_PPC64_DTPREL16_HI" }, IntName { i: 77, s: "R_PPC64_DTPREL16_HA" },
    IntName { i: 78, s: "R_PPC64_DTPREL64" }, IntName { i: 79, s: "R_PPC64_GOT_TLSGD16" },
    IntName { i: 80, s: "R_PPC64_GOT_TLSGD16_LO" },
    IntName { i: 81, s: "R_PPC64_GOT_TLSGD16_HI" },
    IntName { i: 82, s: "R_PPC64_GOT_TLSGD16_HA" },
    IntName { i: 83, s: "R_PPC64_GOT_TLSLD16" },
    IntName { i: 84, s: "R_PPC64_GOT_TLSLD16_LO" },
    IntName { i: 85, s: "R_PPC64_GOT_TLSLD16_HI" },
    IntName { i: 86, s: "R_PPC64_GOT_TLSLD16_HA" },
    IntName { i: 87, s: "R_PPC64_GOT_TPREL16_DS" },
    IntName { i: 88, s: "R_PPC64_GOT_TPREL16_LO_DS" },
    IntName { i: 89, s: "R_PPC64_GOT_TPREL16_HI" },
    IntName { i: 90, s: "R_PPC64_GOT_TPREL16_HA" },
    IntName { i: 91, s: "R_PPC64_GOT_DTPREL16_DS" },
    IntName { i: 92, s: "R_PPC64_GOT_DTPREL16_LO_DS" },
    IntName { i: 93, s: "R_PPC64_GOT_DTPREL16_HI" },
    IntName { i: 94, s: "R_PPC64_GOT_DTPREL16_HA" },
    IntName { i: 95, s: "R_PPC64_TPREL16_DS" }, IntName { i: 96, s: "R_PPC64_TPREL16_LO_DS" },
    IntName { i: 97, s: "R_PPC64_TPREL16_HIGHER" },
    IntName { i: 98, s: "R_PPC64_TPREL16_HIGHERA" },
    IntName { i: 99, s: "R_PPC64_TPREL16_HIGHEST" },
    IntName { i: 100, s: "R_PPC64_TPREL16_HIGHESTA" },
    IntName { i: 101, s: "R_PPC64_DTPREL16_DS" },
    IntName { i: 102, s: "R_PPC64_DTPREL16_LO_DS" },
    IntName { i: 103, s: "R_PPC64_DTPREL16_HIGHER" },
    IntName { i: 104, s: "R_PPC64_DTPREL16_HIGHERA" },
    IntName { i: 105, s: "R_PPC64_DTPREL16_HIGHEST" },
    IntName { i: 106, s: "R_PPC64_DTPREL16_HIGHESTA" }, IntName { i: 107, s: "R_PPC64_TLSGD" },
    IntName { i: 108, s: "R_PPC64_TLSLD" }, IntName { i: 109, s: "R_PPC64_TOCSAVE" },
    IntName { i: 110, s: "R_PPC64_ADDR16_HIGH" },
    IntName { i: 111, s: "R_PPC64_ADDR16_HIGHA" },
    IntName { i: 112, s: "R_PPC64_TPREL16_HIGH" },
    IntName { i: 113, s: "R_PPC64_TPREL16_HIGHA" },
    IntName { i: 114, s: "R_PPC64_DTPREL16_HIGH" },
    IntName { i: 115, s: "R_PPC64_DTPREL16_HIGHA" },
    IntName { i: 116, s: "R_PPC64_REL24_NOTOC" },
    IntName { i: 117, s: "R_PPC64_ADDR64_LOCAL" }, IntName { i: 118, s: "R_PPC64_ENTRY" },
    IntName { i: 119, s: "R_PPC64_PLTSEQ" }, IntName { i: 120, s: "R_PPC64_PLTCALL" },
    IntName { i: 121, s: "R_PPC64_PLTSEQ_NOTOC" },
    IntName { i: 122, s: "R_PPC64_PLTCALL_NOTOC" }, IntName { i: 123, s: "R_PPC64_PCREL_OPT" },
    IntName { i: 124, s: "R_PPC64_REL24_P9NOTOC" }, IntName { i: 128, s: "R_PPC64_D34" },
    IntName { i: 129, s: "R_PPC64_D34_LO" }, IntName { i: 130, s: "R_PPC64_D34_HI30" },
    IntName { i: 131, s: "R_PPC64_D34_HA30" }, IntName { i: 132, s: "R_PPC64_PCREL34" },
    IntName { i: 133, s: "R_PPC64_GOT_PCREL34" }, IntName { i: 134, s: "R_PPC64_PLT_PCREL34" },
    IntName { i: 135, s: "R_PPC64_PLT_PCREL34_NOTOC" },
    IntName { i: 136, s: "R_PPC64_ADDR16_HIGHER34" },
    IntName { i: 137, s: "R_PPC64_ADDR16_HIGHERA34" },
    IntName { i: 138, s: "R_PPC64_ADDR16_HIGHEST34" },
    IntName { i: 139, s: "R_PPC64_ADDR16_HIGHESTA34" },
    IntName { i: 140, s: "R_PPC64_REL16_HIGHER34" },
    IntName { i: 141, s: "R_PPC64_REL16_HIGHERA34" },
    IntName { i: 142, s: "R_PPC64_REL16_HIGHEST34" },
    IntName { i: 143, s: "R_PPC64_REL16_HIGHESTA34" }, IntName { i: 144, s: "R_PPC64_D28" },
    IntName { i: 145, s: "R_PPC64_PCREL28" }, IntName { i: 146, s: "R_PPC64_TPREL34" },
    IntName { i: 147, s: "R_PPC64_DTPREL34" },
    IntName { i: 148, s: "R_PPC64_GOT_TLSGD_PCREL34" },
    IntName { i: 149, s: "R_PPC64_GOT_TLSLD_PCREL34" },
    IntName { i: 150, s: "R_PPC64_GOT_TPREL_PCREL34" },
    IntName { i: 151, s: "R_PPC64_GOT_DTPREL_PCREL34" },
    IntName { i: 240, s: "R_PPC64_REL16_HIGH" }, IntName { i: 241, s: "R_PPC64_REL16_HIGHA" },
    IntName { i: 242, s: "R_PPC64_REL16_HIGHER" },
    IntName { i: 243, s: "R_PPC64_REL16_HIGHERA" },
    IntName { i: 244, s: "R_PPC64_REL16_HIGHEST" },
    IntName { i: 245, s: "R_PPC64_REL16_HIGHESTA" },
    IntName { i: 246, s: "R_PPC64_REL16DX_HA" }, IntName { i: 247, s: "R_PPC64_JMP_IREL" },
    IntName { i: 248, s: "R_PPC64_IRELATIVE" }, IntName { i: 249, s: "R_PPC64_REL16" },
    IntName { i: 250, s: "R_PPC64_REL16_LO" }, IntName { i: 251, s: "R_PPC64_REL16_HI" },
    IntName { i: 252, s: "R_PPC64_REL16_HA" }, IntName { i: 253, s: "R_PPC64_GNU_VTINHERIT" },
    IntName { i: 254, s: "R_PPC64_GNU_VTENTRY" }
]

export function (i: R_PPC64).string() -> string {
    return string_name(i as uint32, rppc64_strings, false)
}

export function (i: R_PPC64).go_string() -> string {
    return string_name(i as uint32, rppc64_strings, true)
}

// Relocation types for RISC-V processors.
export type R_RISCV = integer

export const R_RISCV_NONE: R_RISCV = 0

export const R_RISCV_32: R_RISCV = 1

export const R_RISCV_64: R_RISCV = 2

export const R_RISCV_RELATIVE: R_RISCV = 3

export const R_RISCV_COPY: R_RISCV = 4

export const R_RISCV_JUMP_SLOT: R_RISCV = 5

export const R_RISCV_TLS_DTPMOD32: R_RISCV = 6

export const R_RISCV_TLS_DTPMOD64: R_RISCV = 7

export const R_RISCV_TLS_DTPREL32: R_RISCV = 8

export const R_RISCV_TLS_DTPREL64: R_RISCV = 9

export const R_RISCV_TLS_TPREL32: R_RISCV = 10

export const R_RISCV_TLS_TPREL64: R_RISCV = 11

export const R_RISCV_BRANCH: R_RISCV = 16

export const R_RISCV_JAL: R_RISCV = 17

export const R_RISCV_CALL: R_RISCV = 18

export const R_RISCV_CALL_PLT: R_RISCV = 19

export const R_RISCV_GOT_HI20: R_RISCV = 20

export const R_RISCV_TLS_GOT_HI20: R_RISCV = 21

export const R_RISCV_TLS_GD_HI20: R_RISCV = 22

export const R_RISCV_PCREL_HI20: R_RISCV = 23

export const R_RISCV_PCREL_LO12_I: R_RISCV = 24

export const R_RISCV_PCREL_LO12_S: R_RISCV = 25

export const R_RISCV_HI20: R_RISCV = 26

export const R_RISCV_LO12_I: R_RISCV = 27

export const R_RISCV_LO12_S: R_RISCV = 28

export const R_RISCV_TPREL_HI20: R_RISCV = 29

export const R_RISCV_TPREL_LO12_I: R_RISCV = 30

export const R_RISCV_TPREL_LO12_S: R_RISCV = 31

export const R_RISCV_TPREL_ADD: R_RISCV = 32

export const R_RISCV_ADD8: R_RISCV = 33

export const R_RISCV_ADD16: R_RISCV = 34

export const R_RISCV_ADD32: R_RISCV = 35

export const R_RISCV_ADD64: R_RISCV = 36

export const R_RISCV_SUB8: R_RISCV = 37

export const R_RISCV_SUB16: R_RISCV = 38

export const R_RISCV_SUB32: R_RISCV = 39

export const R_RISCV_SUB64: R_RISCV = 40

export const R_RISCV_GNU_VTINHERIT: R_RISCV = 41

export const R_RISCV_GNU_VTENTRY: R_RISCV = 42

export const R_RISCV_ALIGN: R_RISCV = 43

export const R_RISCV_RVC_BRANCH: R_RISCV = 44

export const R_RISCV_RVC_JUMP: R_RISCV = 45

export const R_RISCV_RVC_LUI: R_RISCV = 46

export const R_RISCV_GPREL_I: R_RISCV = 47

export const R_RISCV_GPREL_S: R_RISCV = 48

export const R_RISCV_TPREL_I: R_RISCV = 49

export const R_RISCV_TPREL_S: R_RISCV = 50

export const R_RISCV_RELAX: R_RISCV = 51

export const R_RISCV_SUB6: R_RISCV = 52

export const R_RISCV_SET6: R_RISCV = 53

export const R_RISCV_SET8: R_RISCV = 54

export const R_RISCV_SET16: R_RISCV = 55

export const R_RISCV_SET32: R_RISCV = 56

export const R_RISCV_32_PCREL: R_RISCV = 57

let rriscv_strings: [IntName] = [
    IntName { i: 0, s: "R_RISCV_NONE" }, IntName { i: 1, s: "R_RISCV_32" },
    IntName { i: 2, s: "R_RISCV_64" }, IntName { i: 3, s: "R_RISCV_RELATIVE" },
    IntName { i: 4, s: "R_RISCV_COPY" }, IntName { i: 5, s: "R_RISCV_JUMP_SLOT" },
    IntName { i: 6, s: "R_RISCV_TLS_DTPMOD32" }, IntName { i: 7, s: "R_RISCV_TLS_DTPMOD64" },
    IntName { i: 8, s: "R_RISCV_TLS_DTPREL32" }, IntName { i: 9, s: "R_RISCV_TLS_DTPREL64" },
    IntName { i: 10, s: "R_RISCV_TLS_TPREL32" }, IntName { i: 11, s: "R_RISCV_TLS_TPREL64" },
    IntName { i: 16, s: "R_RISCV_BRANCH" }, IntName { i: 17, s: "R_RISCV_JAL" },
    IntName { i: 18, s: "R_RISCV_CALL" }, IntName { i: 19, s: "R_RISCV_CALL_PLT" },
    IntName { i: 20, s: "R_RISCV_GOT_HI20" }, IntName { i: 21, s: "R_RISCV_TLS_GOT_HI20" },
    IntName { i: 22, s: "R_RISCV_TLS_GD_HI20" }, IntName { i: 23, s: "R_RISCV_PCREL_HI20" },
    IntName { i: 24, s: "R_RISCV_PCREL_LO12_I" }, IntName { i: 25, s: "R_RISCV_PCREL_LO12_S" },
    IntName { i: 26, s: "R_RISCV_HI20" }, IntName { i: 27, s: "R_RISCV_LO12_I" },
    IntName { i: 28, s: "R_RISCV_LO12_S" }, IntName { i: 29, s: "R_RISCV_TPREL_HI20" },
    IntName { i: 30, s: "R_RISCV_TPREL_LO12_I" }, IntName { i: 31, s: "R_RISCV_TPREL_LO12_S" },
    IntName { i: 32, s: "R_RISCV_TPREL_ADD" }, IntName { i: 33, s: "R_RISCV_ADD8" },
    IntName { i: 34, s: "R_RISCV_ADD16" }, IntName { i: 35, s: "R_RISCV_ADD32" },
    IntName { i: 36, s: "R_RISCV_ADD64" }, IntName { i: 37, s: "R_RISCV_SUB8" },
    IntName { i: 38, s: "R_RISCV_SUB16" }, IntName { i: 39, s: "R_RISCV_SUB32" },
    IntName { i: 40, s: "R_RISCV_SUB64" }, IntName { i: 41, s: "R_RISCV_GNU_VTINHERIT" },
    IntName { i: 42, s: "R_RISCV_GNU_VTENTRY" }, IntName { i: 43, s: "R_RISCV_ALIGN" },
    IntName { i: 44, s: "R_RISCV_RVC_BRANCH" }, IntName { i: 45, s: "R_RISCV_RVC_JUMP" },
    IntName { i: 46, s: "R_RISCV_RVC_LUI" }, IntName { i: 47, s: "R_RISCV_GPREL_I" },
    IntName { i: 48, s: "R_RISCV_GPREL_S" }, IntName { i: 49, s: "R_RISCV_TPREL_I" },
    IntName { i: 50, s: "R_RISCV_TPREL_S" }, IntName { i: 51, s: "R_RISCV_RELAX" },
    IntName { i: 52, s: "R_RISCV_SUB6" }, IntName { i: 53, s: "R_RISCV_SET6" },
    IntName { i: 54, s: "R_RISCV_SET8" }, IntName { i: 55, s: "R_RISCV_SET16" },
    IntName { i: 56, s: "R_RISCV_SET32" }, IntName { i: 57, s: "R_RISCV_32_PCREL" }
]

export function (i: R_RISCV).string() -> string {
    return string_name(i as uint32, rriscv_strings, false)
}

export function (i: R_RISCV).go_string() -> string {
    return string_name(i as uint32, rriscv_strings, true)
}

// Relocation types for s390x processors.
export type R_390 = integer

export const R_390_NONE: R_390 = 0

export const R_390_8: R_390 = 1

export const R_390_12: R_390 = 2

export const R_390_16: R_390 = 3

export const R_390_32: R_390 = 4

export const R_390_PC32: R_390 = 5

export const R_390_GOT12: R_390 = 6

export const R_390_GOT32: R_390 = 7

export const R_390_PLT32: R_390 = 8

export const R_390_COPY: R_390 = 9

export const R_390_GLOB_DAT: R_390 = 10

export const R_390_JMP_SLOT: R_390 = 11

export const R_390_RELATIVE: R_390 = 12

export const R_390_GOTOFF: R_390 = 13

export const R_390_GOTPC: R_390 = 14

export const R_390_GOT16: R_390 = 15

export const R_390_PC16: R_390 = 16

export const R_390_PC16_DBL: R_390 = 17

export const R_390_PLT16_DBL: R_390 = 18

export const R_390_PC32_DBL: R_390 = 19

export const R_390_PLT32_DBL: R_390 = 20

export const R_390_GOTPCDBL: R_390 = 21

export const R_390_64: R_390 = 22

export const R_390_PC64: R_390 = 23

export const R_390_GOT64: R_390 = 24

export const R_390_PLT64: R_390 = 25

export const R_390_GOTENT: R_390 = 26

export const R_390_GOTOFF16: R_390 = 27

export const R_390_GOTOFF64: R_390 = 28

export const R_390_GOTPLT12: R_390 = 29

export const R_390_GOTPLT16: R_390 = 30

export const R_390_GOTPLT32: R_390 = 31

export const R_390_GOTPLT64: R_390 = 32

export const R_390_GOTPLTENT: R_390 = 33

export const R_390_GOTPLTOFF16: R_390 = 34

export const R_390_GOTPLTOFF32: R_390 = 35

export const R_390_GOTPLTOFF64: R_390 = 36

export const R_390_TLS_LOAD: R_390 = 37

export const R_390_TLS_GDCALL: R_390 = 38

export const R_390_TLS_LDCALL: R_390 = 39

export const R_390_TLS_GD32: R_390 = 40

export const R_390_TLS_GD64: R_390 = 41

export const R_390_TLS_GOTIE12: R_390 = 42

export const R_390_TLS_GOTIE32: R_390 = 43

export const R_390_TLS_GOTIE64: R_390 = 44

export const R_390_TLS_LDM32: R_390 = 45

export const R_390_TLS_LDM64: R_390 = 46

export const R_390_TLS_IE32: R_390 = 47

export const R_390_TLS_IE64: R_390 = 48

export const R_390_TLS_IEENT: R_390 = 49

export const R_390_TLS_LE32: R_390 = 50

export const R_390_TLS_LE64: R_390 = 51

export const R_390_TLS_LDO32: R_390 = 52

export const R_390_TLS_LDO64: R_390 = 53

export const R_390_TLS_DTPMOD: R_390 = 54

export const R_390_TLS_DTPOFF: R_390 = 55

export const R_390_TLS_TPOFF: R_390 = 56

export const R_390_20: R_390 = 57

export const R_390_GOT20: R_390 = 58

export const R_390_GOTPLT20: R_390 = 59

export const R_390_TLS_GOTIE20: R_390 = 60

let r390_strings: [IntName] = [
    IntName { i: 0, s: "R_390_NONE" }, IntName { i: 1, s: "R_390_8" },
    IntName { i: 2, s: "R_390_12" }, IntName { i: 3, s: "R_390_16" },
    IntName { i: 4, s: "R_390_32" }, IntName { i: 5, s: "R_390_PC32" },
    IntName { i: 6, s: "R_390_GOT12" }, IntName { i: 7, s: "R_390_GOT32" },
    IntName { i: 8, s: "R_390_PLT32" }, IntName { i: 9, s: "R_390_COPY" },
    IntName { i: 10, s: "R_390_GLOB_DAT" }, IntName { i: 11, s: "R_390_JMP_SLOT" },
    IntName { i: 12, s: "R_390_RELATIVE" }, IntName { i: 13, s: "R_390_GOTOFF" },
    IntName { i: 14, s: "R_390_GOTPC" }, IntName { i: 15, s: "R_390_GOT16" },
    IntName { i: 16, s: "R_390_PC16" }, IntName { i: 17, s: "R_390_PC16DBL" },
    IntName { i: 18, s: "R_390_PLT16DBL" }, IntName { i: 19, s: "R_390_PC32DBL" },
    IntName { i: 20, s: "R_390_PLT32DBL" }, IntName { i: 21, s: "R_390_GOTPCDBL" },
    IntName { i: 22, s: "R_390_64" }, IntName { i: 23, s: "R_390_PC64" },
    IntName { i: 24, s: "R_390_GOT64" }, IntName { i: 25, s: "R_390_PLT64" },
    IntName { i: 26, s: "R_390_GOTENT" }, IntName { i: 27, s: "R_390_GOTOFF16" },
    IntName { i: 28, s: "R_390_GOTOFF64" }, IntName { i: 29, s: "R_390_GOTPLT12" },
    IntName { i: 30, s: "R_390_GOTPLT16" }, IntName { i: 31, s: "R_390_GOTPLT32" },
    IntName { i: 32, s: "R_390_GOTPLT64" }, IntName { i: 33, s: "R_390_GOTPLTENT" },
    IntName { i: 34, s: "R_390_GOTPLTOFF16" }, IntName { i: 35, s: "R_390_GOTPLTOFF32" },
    IntName { i: 36, s: "R_390_GOTPLTOFF64" }, IntName { i: 37, s: "R_390_TLS_LOAD" },
    IntName { i: 38, s: "R_390_TLS_GDCALL" }, IntName { i: 39, s: "R_390_TLS_LDCALL" },
    IntName { i: 40, s: "R_390_TLS_GD32" }, IntName { i: 41, s: "R_390_TLS_GD64" },
    IntName { i: 42, s: "R_390_TLS_GOTIE12" }, IntName { i: 43, s: "R_390_TLS_GOTIE32" },
    IntName { i: 44, s: "R_390_TLS_GOTIE64" }, IntName { i: 45, s: "R_390_TLS_LDM32" },
    IntName { i: 46, s: "R_390_TLS_LDM64" }, IntName { i: 47, s: "R_390_TLS_IE32" },
    IntName { i: 48, s: "R_390_TLS_IE64" }, IntName { i: 49, s: "R_390_TLS_IEENT" },
    IntName { i: 50, s: "R_390_TLS_LE32" }, IntName { i: 51, s: "R_390_TLS_LE64" },
    IntName { i: 52, s: "R_390_TLS_LDO32" }, IntName { i: 53, s: "R_390_TLS_LDO64" },
    IntName { i: 54, s: "R_390_TLS_DTPMOD" }, IntName { i: 55, s: "R_390_TLS_DTPOFF" },
    IntName { i: 56, s: "R_390_TLS_TPOFF" }, IntName { i: 57, s: "R_390_20" },
    IntName { i: 58, s: "R_390_GOT20" }, IntName { i: 59, s: "R_390_GOTPLT20" },
    IntName { i: 60, s: "R_390_TLS_GOTIE20" }
]

export function (i: R_390).string() -> string {
    return string_name(i as uint32, r390_strings, false)
}

export function (i: R_390).go_string() -> string {
    return string_name(i as uint32, r390_strings, true)
}

// Relocation types for SPARC.
export type R_SPARC = integer

export const R_SPARC_NONE: R_SPARC = 0

export const R_SPARC_8: R_SPARC = 1

export const R_SPARC_16: R_SPARC = 2

export const R_SPARC_32: R_SPARC = 3

export const R_SPARC_DISP8: R_SPARC = 4

export const R_SPARC_DISP16: R_SPARC = 5

export const R_SPARC_DISP32: R_SPARC = 6

export const R_SPARC_WDISP30: R_SPARC = 7

export const R_SPARC_WDISP22: R_SPARC = 8

export const R_SPARC_HI22: R_SPARC = 9

export const R_SPARC_22: R_SPARC = 10

export const R_SPARC_13: R_SPARC = 11

export const R_SPARC_LO10: R_SPARC = 12

export const R_SPARC_GOT10: R_SPARC = 13

export const R_SPARC_GOT13: R_SPARC = 14

export const R_SPARC_GOT22: R_SPARC = 15

export const R_SPARC_PC10: R_SPARC = 16

export const R_SPARC_PC22: R_SPARC = 17

export const R_SPARC_WPLT30: R_SPARC = 18

export const R_SPARC_COPY: R_SPARC = 19

export const R_SPARC_GLOB_DAT: R_SPARC = 20

export const R_SPARC_JMP_SLOT: R_SPARC = 21

export const R_SPARC_RELATIVE: R_SPARC = 22

export const R_SPARC_UA32: R_SPARC = 23

export const R_SPARC_PLT32: R_SPARC = 24

export const R_SPARC_HIPLT22: R_SPARC = 25

export const R_SPARC_LOPLT10: R_SPARC = 26

export const R_SPARC_PCPLT32: R_SPARC = 27

export const R_SPARC_PCPLT22: R_SPARC = 28

export const R_SPARC_PCPLT10: R_SPARC = 29

export const R_SPARC_10: R_SPARC = 30

export const R_SPARC_11: R_SPARC = 31

export const R_SPARC_64: R_SPARC = 32

export const R_SPARC_OLO10: R_SPARC = 33

export const R_SPARC_HH22: R_SPARC = 34

export const R_SPARC_HM10: R_SPARC = 35

export const R_SPARC_LM22: R_SPARC = 36

export const R_SPARC_PC_HH22: R_SPARC = 37

export const R_SPARC_PC_HM10: R_SPARC = 38

export const R_SPARC_PC_LM22: R_SPARC = 39

export const R_SPARC_WDISP16: R_SPARC = 40

export const R_SPARC_WDISP19: R_SPARC = 41

export const R_SPARC_GLOB_JMP: R_SPARC = 42

export const R_SPARC_7: R_SPARC = 43

export const R_SPARC_5: R_SPARC = 44

export const R_SPARC_6: R_SPARC = 45

export const R_SPARC_DISP64: R_SPARC = 46

export const R_SPARC_PLT64: R_SPARC = 47

export const R_SPARC_HIX22: R_SPARC = 48

export const R_SPARC_LOX10: R_SPARC = 49

export const R_SPARC_H44: R_SPARC = 50

export const R_SPARC_M44: R_SPARC = 51

export const R_SPARC_L44: R_SPARC = 52

export const R_SPARC_REGISTER: R_SPARC = 53

export const R_SPARC_UA64: R_SPARC = 54

export const R_SPARC_UA16: R_SPARC = 55

let rsparc_strings: [IntName] = [
    IntName { i: 0, s: "R_SPARC_NONE" }, IntName { i: 1, s: "R_SPARC_8" },
    IntName { i: 2, s: "R_SPARC_16" }, IntName { i: 3, s: "R_SPARC_32" },
    IntName { i: 4, s: "R_SPARC_DISP8" }, IntName { i: 5, s: "R_SPARC_DISP16" },
    IntName { i: 6, s: "R_SPARC_DISP32" }, IntName { i: 7, s: "R_SPARC_WDISP30" },
    IntName { i: 8, s: "R_SPARC_WDISP22" }, IntName { i: 9, s: "R_SPARC_HI22" },
    IntName { i: 10, s: "R_SPARC_22" }, IntName { i: 11, s: "R_SPARC_13" },
    IntName { i: 12, s: "R_SPARC_LO10" }, IntName { i: 13, s: "R_SPARC_GOT10" },
    IntName { i: 14, s: "R_SPARC_GOT13" }, IntName { i: 15, s: "R_SPARC_GOT22" },
    IntName { i: 16, s: "R_SPARC_PC10" }, IntName { i: 17, s: "R_SPARC_PC22" },
    IntName { i: 18, s: "R_SPARC_WPLT30" }, IntName { i: 19, s: "R_SPARC_COPY" },
    IntName { i: 20, s: "R_SPARC_GLOB_DAT" }, IntName { i: 21, s: "R_SPARC_JMP_SLOT" },
    IntName { i: 22, s: "R_SPARC_RELATIVE" }, IntName { i: 23, s: "R_SPARC_UA32" },
    IntName { i: 24, s: "R_SPARC_PLT32" }, IntName { i: 25, s: "R_SPARC_HIPLT22" },
    IntName { i: 26, s: "R_SPARC_LOPLT10" }, IntName { i: 27, s: "R_SPARC_PCPLT32" },
    IntName { i: 28, s: "R_SPARC_PCPLT22" }, IntName { i: 29, s: "R_SPARC_PCPLT10" },
    IntName { i: 30, s: "R_SPARC_10" }, IntName { i: 31, s: "R_SPARC_11" },
    IntName { i: 32, s: "R_SPARC_64" }, IntName { i: 33, s: "R_SPARC_OLO10" },
    IntName { i: 34, s: "R_SPARC_HH22" }, IntName { i: 35, s: "R_SPARC_HM10" },
    IntName { i: 36, s: "R_SPARC_LM22" }, IntName { i: 37, s: "R_SPARC_PC_HH22" },
    IntName { i: 38, s: "R_SPARC_PC_HM10" }, IntName { i: 39, s: "R_SPARC_PC_LM22" },
    IntName { i: 40, s: "R_SPARC_WDISP16" }, IntName { i: 41, s: "R_SPARC_WDISP19" },
    IntName { i: 42, s: "R_SPARC_GLOB_JMP" }, IntName { i: 43, s: "R_SPARC_7" },
    IntName { i: 44, s: "R_SPARC_5" }, IntName { i: 45, s: "R_SPARC_6" },
    IntName { i: 46, s: "R_SPARC_DISP64" }, IntName { i: 47, s: "R_SPARC_PLT64" },
    IntName { i: 48, s: "R_SPARC_HIX22" }, IntName { i: 49, s: "R_SPARC_LOX10" },
    IntName { i: 50, s: "R_SPARC_H44" }, IntName { i: 51, s: "R_SPARC_M44" },
    IntName { i: 52, s: "R_SPARC_L44" }, IntName { i: 53, s: "R_SPARC_REGISTER" },
    IntName { i: 54, s: "R_SPARC_UA64" }, IntName { i: 55, s: "R_SPARC_UA16" }
]

export function (i: R_SPARC).string() -> string {
    return string_name(i as uint32, rsparc_strings, false)
}

export function (i: R_SPARC).go_string() -> string {
    return string_name(i as uint32, rsparc_strings, true)
}

// Magic number for the elf trampoline, chosen wisely to be an immediate value.
export const ARM_MAGIC_TRAMP_NUMBER = 0x5c000003

// ELF32 File header.
export struct Header32 {
    export ident: [byte; EI_NIDENT],
    export type: uint16,
    export machine: uint16,
    export version: uint32,
    export entry: uint32,
    export phoff: uint32,
    export shoff: uint32,
    export flags: uint32,
    export ehsize: uint16,
    export phentsize: uint16,
    export phnum: uint16,
    export shentsize: uint16,
    export shnum: uint16,
    export shstrndx: uint16,
}

// ELF32 Section header.
export struct Section32 {
    export name: uint32,
    export type: uint32,
    export flags: uint32,
    export addr: uint32,
    export off: uint32,
    export size: uint32,
    export link: uint32,
    export info: uint32,
    export addralign: uint32,
    export entsize: uint32,
}

// ELF32 Program header.
export struct Prog32 {
    export type: uint32,
    export off: uint32,
    export vaddr: uint32,
    export paddr: uint32,
    export filesz: uint32,
    export memsz: uint32,
    export flags: uint32,
    export align: uint32,
}

// ELF32 Dynamic structure. The ".dynamic" section contains an array of them.
export struct Dyn32 {
    export tag: int32,
    export val: uint32,
}

// ELF32 Compression header.
export struct Chdr32 {
    export type: uint32,
    export size: uint32,
    export addralign: uint32,
}

// ELF32 Relocations that don't need an addend field.
export struct Rel32 {
    export off: uint32,
    export info: uint32,
}

// ELF32 Relocations that need an addend field.
export struct Rela32 {
    export off: uint32,
    export info: uint32,
    export addend: int32,
}

export function r_sym32(info: uint32) -> uint32 {
    return info >> 8
}

export function r_type32(info: uint32) -> uint32 {
    return info & 0xff
}

export function r_info32(sym: uint32, typ: uint32) -> uint32 {
    return (sym << 8) | typ
}

// ELF32 Symbol.
export struct Sym32 {
    export name: uint32,
    export value: uint32,
    export size: uint32,
    export info: uint8,
    export other: uint8,
    export shndx: uint16,
}

export const SYM32_SIZE = 16

export function st_bind(info: uint8) -> SymBind {
    return (info >> 4) as SymBind
}

export function st_type(info: uint8) -> SymType {
    return (info & 0xF) as SymType
}

export function st_info(bind: SymBind, typ: SymType) -> uint8 {
    return ((bind as uint8) << 4) | ((typ as uint8) & 0xf)
}

export function st_visibility(other: uint8) -> SymVis {
    return (other & 3) as SymVis
}

// ELF64 file header.
export struct Header64 {
    export ident: [byte; EI_NIDENT],
    export type: uint16,
    export machine: uint16,
    export version: uint32,
    export entry: uint64,
    export phoff: uint64,
    export shoff: uint64,
    export flags: uint32,
    export ehsize: uint16,
    export phentsize: uint16,
    export phnum: uint16,
    export shentsize: uint16,
    export shnum: uint16,
    export shstrndx: uint16,
}

// ELF64 Section header.
export struct Section64 {
    export name: uint32,
    export type: uint32,
    export flags: uint64,
    export addr: uint64,
    export off: uint64,
    export size: uint64,
    export link: uint32,
    export info: uint32,
    export addralign: uint64,
    export entsize: uint64,
}

// ELF64 Program header.
export struct Prog64 {
    export type: uint32,
    export flags: uint32,
    export off: uint64,
    export vaddr: uint64,
    export paddr: uint64,
    export filesz: uint64,
    export memsz: uint64,
    export align: uint64,
}

// ELF64 Dynamic structure. The ".dynamic" section contains an array of them.
export struct Dyn64 {
    export tag: int64,
    export val: uint64,
}

// ELF64 Compression header.
export struct Chdr64 {
    export type: uint32,
    _uint32: uint32,
    export size: uint64,
    export addralign: uint64,
}

// ELF64 relocations that don't need an addend field.
export struct Rel64 {
    export off: uint64,
    export info: uint64,
}

// ELF64 relocations that need an addend field.
export struct Rela64 {
    export off: uint64,
    export info: uint64,
    export addend: int64,
}

export function r_sym64(info: uint64) -> uint32 {
    return (info >> 32) as uint32
}

export function r_type64(info: uint64) -> uint32 {
    return info as uint32
}

export function r_info(sym: uint32, typ: uint32) -> uint64 {
    return ((sym as uint64) << 32) | (typ as uint64)
}

// ELF64 symbol table entries.
export struct Sym64 {
    export name: uint32,
    export info: uint8,
    export other: uint8,
    export shndx: uint16,
    export value: uint64,
    export size: uint64,
}

export const SYM64_SIZE = 24

struct IntName {
    i: uint32,
    s: string,
}

// Dynamic version flags.
export type DynamicVersionFlag = uint16

export const VER_FLG_BASE: DynamicVersionFlag = 0x1

export const VER_FLG_WEAK: DynamicVersionFlag = 0x2

export const VER_FLG_INFO: DynamicVersionFlag = 0x4

function string_name(i: uint32, names: [IntName], go_syntax: boolean) -> string {
    for n in names {
        if n.i == i {
            if go_syntax {
                return "elf." + n.s
            }
            return n.s
        }
    }
    {
        let mutable j = names.length() - 1
        while j >= 0 {
            let n = names[j]
            if n.i < i {
                let mutable s = n.s
                if go_syntax {
                    s = "elf." + s
                }
                return s + "+" + strconv::format_uint((i - n.i) as uint64, 10)
            }
            j -= 1
        }
    }
    return strconv::format_uint(i as uint64, 10)
}

function flag_name(mutable i: uint32, names: [IntName], go_syntax: boolean) -> string {
    let mutable s = ""
    for n in names {
        if n.i & i == n.i {
            if s.length() > 0 {
                s += "+"
            }
            if go_syntax {
                s += "elf."
            }
            s += n.s
            i -= n.i
        }
    }
    if s.length() == 0 {
        return "0x" + strconv::format_uint(i as uint64, 16)
    }
    if i != 0 {
        s += "+0x" + strconv::format_uint(i as uint64, 16)
    }
    return s
}
