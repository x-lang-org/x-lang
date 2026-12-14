// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/xcoff/xcoff.go
module xcoff

// File Header.
export struct FileHeader32 {
    export fmagic: uint16,
    export fnscns: uint16,
    export ftimedat: uint32,
    export fsymptr: uint32,
    export fnsyms: uint32,
    export fopthdr: uint16,
    export fflags: uint16,
}

export struct FileHeader64 {
    export fmagic: uint16,
    export fnscns: uint16,
    export ftimedat: uint32,
    export fsymptr: uint64,
    export fopthdr: uint16,
    export fflags: uint16,
    export fnsyms: uint32,
}

export const FILHSZ_32 = 20

export const FILHSZ_64 = 24

export const U802_TOCMAGIC = 0o737

export const U64_TOCMAGIC = 0o767

export const F_RELFLG = 0x0001

export const F_EXEC = 0x0002

export const F_LNNO = 0x0004

export const F_FDPR_PROF = 0x0010

export const F_FDPR_OPTI = 0x0020

export const F_DSA = 0x0040

export const F_VARPG = 0x0100

export const F_DYNLOAD = 0x1000

export const F_SHROBJ = 0x2000

export const F_LOADONLY = 0x4000

// Section Header.
export struct SectionHeader32 {
    export sname: [byte; 8],
    export spaddr: uint32,
    export svaddr: uint32,
    export ssize: uint32,
    export sscnptr: uint32,
    export srelptr: uint32,
    export slnnoptr: uint32,
    export snreloc: uint16,
    export snlnno: uint16,
    export sflags: uint32,
}

export struct SectionHeader64 {
    export sname: [byte; 8],
    export spaddr: uint64,
    export svaddr: uint64,
    export ssize: uint64,
    export sscnptr: uint64,
    export srelptr: uint64,
    export slnnoptr: uint64,
    export snreloc: uint32,
    export snlnno: uint32,
    export sflags: uint32,
    export spad: uint32,
}

export const STYP_DWARF = 0x0010

export const STYP_TEXT = 0x0020

export const STYP_DATA = 0x0040

export const STYP_BSS = 0x0080

export const STYP_EXCEPT = 0x0100

export const STYP_INFO = 0x0200

export const STYP_TDATA = 0x0400

export const STYP_TBSS = 0x0800

export const STYP_LOADER = 0x1000

export const STYP_DEBUG = 0x2000

export const STYP_TYPCHK = 0x4000

export const STYP_OVRFLO = 0x8000

export const SSUBTYP_DWINFO = 0x10000

export const SSUBTYP_DWLINE = 0x20000

export const SSUBTYP_DWPBNMS = 0x30000

export const SSUBTYP_DWPBTYP = 0x40000

export const SSUBTYP_DWARNGE = 0x50000

export const SSUBTYP_DWABREV = 0x60000

export const SSUBTYP_DWSTR = 0x70000

export const SSUBTYP_DWRNGES = 0x80000

export const SSUBTYP_DWLOC = 0x90000

export const SSUBTYP_DWFRAME = 0xA0000

export const SSUBTYP_DWMAC = 0xB0000

// Symbol Table Entry.
export struct SymEnt32 {
    export nname: [byte; 8],
    export nvalue: uint32,
    export nscnum: uint16,
    export ntype: uint16,
    export nsclass: uint8,
    export nnumaux: uint8,
}

export struct SymEnt64 {
    export nvalue: uint64,
    export noffset: uint32,
    export nscnum: uint16,
    export ntype: uint16,
    export nsclass: uint8,
    export nnumaux: uint8,
}

export const SYMESZ = 18

// Nscnum
export const N_DEBUG = -2

export const N_ABS = -1

export const N_UNDEF = 0

// Ntype
export const SYM_V_INTERNAL = 0x1000

export const SYM_V_HIDDEN = 0x2000

export const SYM_V_PROTECTED = 0x3000

export const SYM_V_EXPORTED = 0x4000

export const SYM_TYPE_FUNC = 0x0020

export const C_NULL = 0

export const C_EXT = 2

export const C_STAT = 3

export const C_BLOCK = 100

export const C_FCN = 101

export const C_FILE = 103

export const C_HIDEXT = 107

export const C_BINCL = 108

export const C_EINCL = 109

export const C_WEAKEXT = 111

export const C_DWARF = 112

export const C_GSYM = 128

export const C_LSYM = 129

export const C_PSYM = 130

export const C_RSYM = 131

export const C_RPSYM = 132

export const C_STSYM = 133

export const C_BCOMM = 135

export const C_ECOML = 136

export const C_ECOMM = 137

export const C_DECL = 140

export const C_ENTRY = 141

export const C_FUN = 142

export const C_BSTAT = 143

export const C_ESTAT = 144

export const C_GTLS = 145

export const C_STTLS = 146

// File Auxiliary Entry
export struct AuxFile64 {
    export xfname: [byte; 8],
    export xftype: uint8,
    export xauxtype: uint8,
}

// Function Auxiliary Entry
export struct AuxFcn32 {
    export xexptr: uint32,
    export xfsize: uint32,
    export xlnnoptr: uint32,
    export xendndx: uint32,
    export xpad: uint16,
}

export struct AuxFcn64 {
    export xlnnoptr: uint64,
    export xfsize: uint32,
    export xendndx: uint32,
    export xpad: uint8,
    export xauxtype: uint8,
}

export struct AuxSect64 {
    export xscnlen: uint64,
    export xnreloc: uint64,
    pad: uint8,
    export xauxtype: uint8,
}

// csect Auxiliary Entry.
export struct AuxCSect32 {
    export xscnlen: uint32,
    export xparmhash: uint32,
    export xsnhash: uint16,
    export xsmtyp: uint8,
    export xsmclas: uint8,
    export xstab: uint32,
    export xsnstab: uint16,
}

export struct AuxCSect64 {
    export xscnlenlo: uint32,
    export xparmhash: uint32,
    export xsnhash: uint16,
    export xsmtyp: uint8,
    export xsmclas: uint8,
    export xscnlenhi: uint32,
    export xpad: uint8,
    export xauxtype: uint8,
}

const AUX_EXCEPT = 255

const AUX_FCN = 254

const AUX_SYM = 253

const AUX_FILE = 252

const AUX_CSECT = 251

const AUX_SECT = 250

export const XTY_ER = 0

export const XTY_SD = 1

export const XTY_LD = 2

export const XTY_CM = 3

export const XFT_FN = 0

export const XFT_CT = 1

export const XFT_CV = 2

export const XFT_CD = 128

export const XMC_PR = 0

export const XMC_RO = 1

export const XMC_DB = 2

export const XMC_TC = 3

export const XMC_UA = 4

export const XMC_RW = 5

export const XMC_GL = 6

export const XMC_XO = 7

export const XMC_SV = 8

export const XMC_BS = 9

export const XMC_DS = 10

export const XMC_UC = 11

export const XMC_TC0 = 15

export const XMC_TD = 16

export const XMC_SV64 = 17

export const XMC_SV3264 = 18

export const XMC_TL = 20

export const XMC_UL = 21

export const XMC_TE = 22

// Loader Header.
export struct LoaderHeader32 {
    export lversion: uint32,
    export lnsyms: uint32,
    export lnreloc: uint32,
    export listlen: uint32,
    export lnimpid: uint32,
    export limpoff: uint32,
    export lstlen: uint32,
    export lstoff: uint32,
}

export struct LoaderHeader64 {
    export lversion: uint32,
    export lnsyms: uint32,
    export lnreloc: uint32,
    export listlen: uint32,
    export lnimpid: uint32,
    export lstlen: uint32,
    export limpoff: uint64,
    export lstoff: uint64,
    export lsymoff: uint64,
    export lrldoff: uint64,
}

export const LDHDRSZ_32 = 32

export const LDHDRSZ_64 = 56

// Loader Symbol.
export struct LoaderSymbol32 {
    export lname: [byte; 8],
    export lvalue: uint32,
    export lscnum: uint16,
    export lsmtype: uint8,
    export lsmclas: uint8,
    export lifile: uint32,
    export lparm: uint32,
}

export struct LoaderSymbol64 {
    export lvalue: uint64,
    export loffset: uint32,
    export lscnum: uint16,
    export lsmtype: uint8,
    export lsmclas: uint8,
    export lifile: uint32,
    export lparm: uint32,
}

export struct Reloc32 {
    export rvaddr: uint32,
    export rsymndx: uint32,
    export rsize: uint8,
    export rtype: uint8,
}

export struct Reloc64 {
    export rvaddr: uint64,
    export rsymndx: uint32,
    export rsize: uint8,
    export rtype: uint8,
}

export const R_POS = 0x00

export const R_NEG = 0x01

export const R_REL = 0x02

export const R_TOC = 0x03

export const R_TRL = 0x12

export const R_TRLA = 0x13

export const R_GL = 0x05

export const R_TCL = 0x06

export const R_RL = 0x0C

export const R_RLA = 0x0D

export const R_REF = 0x0F

export const R_BA = 0x08

export const R_RBA = 0x18

export const R_BR = 0x0A

export const R_RBR = 0x1A

export const R_TLS = 0x20

export const R_TLS_IE = 0x21

export const R_TLS_LD = 0x22

export const R_TLS_LE = 0x23

export const R_TLSM = 0x24

export const R_TLSML = 0x25

export const R_TOCU = 0x30

export const R_TOCL = 0x31
