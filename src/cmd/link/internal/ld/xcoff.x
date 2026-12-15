// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/link/internal/ld/xcoff.x
module ld

import bytes
import encoding.binary
import fmt
import math.bits
import os
import path.filepath
import sort
import strings
import sync
import cmd.internal.objabi
import cmd.link.internal.loader
import cmd.link.internal.sym

// Total amount of space to reserve at the start of the file
// for File Header, Auxiliary Header, and Section Headers.
// May waste some.
export const XCOFFHDRRESERVE = FILHSZ_64 + AOUTHSZ_EXEC64 + SCNHSZ_64 * 23

// base on dump -o, then rounded from 32B to 64B to
// match worst case elf text section alignment on ppc64.
export const XCOFFSECTALIGN: int64 = 64

// XCOFF binaries should normally have all its sections position-independent.
// However, this is not yet possible for .text because of some R_ADDR relocations
// inside RODATA symbols.
// .data and .bss are position-independent so their address start inside an unreachable
// segment during execution to force segfault if something is wrong.
export const XCOFFTEXTBASE = 0x100000000

export const XCOFFDATABASE = 0x200000000

// File Header
export struct XcoffFileHdr64 {
    export fmagic: uint16,
    export fnscns: uint16,
    export ftimedat: int32,
    export fsymptr: uint64,
    export fopthdr: uint16,
    export fflags: uint16,
    export fnsyms: int32,
}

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

// Auxiliary Header
export struct XcoffAoutHdr64 {
    export omagic: int16,
    export ovstamp: int16,
    export odebugger: uint32,
    export otextstart: uint64,
    export odatastart: uint64,
    export otoc: uint64,
    export osnentry: int16,
    export osntext: int16,
    export osndata: int16,
    export osntoc: int16,
    export osnloader: int16,
    export osnbss: int16,
    export oalgntext: int16,
    export oalgndata: int16,
    export omodtype: [byte; 2],
    export ocpuflag: uint8,
    export ocputype: uint8,
    export otextpsize: uint8,
    export odatapsize: uint8,
    export ostackpsize: uint8,
    export oflags: uint8,
    export otsize: uint64,
    export odsize: uint64,
    export obsize: uint64,
    export oentry: uint64,
    export omaxstack: uint64,
    export omaxdata: uint64,
    export osntdata: int16,
    export osntbss: int16,
    export ox64flags: uint16,
    export oresv3a: int16,
    export oresv3: [int32; 2],
}

// Section Header
export struct XcoffScnHdr64 {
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

export const FILHSZ_32 = 20

export const FILHSZ_64 = 24

export const AOUTHSZ_EXEC32 = 72

export const AOUTHSZ_EXEC64 = 120

export const SCNHSZ_32 = 40

export const SCNHSZ_64 = 72

export const LDHDRSZ_32 = 32

export const LDHDRSZ_64 = 56

export const LDSYMSZ_64 = 24

export const RELSZ_64 = 14

// Type representing all XCOFF symbols.
type XcoffSym = any

// Symbol Table Entry
export struct XcoffSymEnt64 {
    export nvalue: uint64,
    export noffset: uint32,
    export nscnum: int16,
    export ntype: uint16,
    export nsclass: uint8,
    export nnumaux: int8,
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
export struct XcoffAuxFile64 {
    export xzeroes: uint32,
    export xoffset: uint32,
    export x_pad1: [byte; 6],
    export xftype: uint8,
    export x_pad2: [byte; 2],
    export xauxtype: uint8,
}

// Function Auxiliary Entry
export struct XcoffAuxFcn64 {
    export xlnnoptr: uint64,
    export xfsize: uint32,
    export xendndx: uint32,
    export xpad: uint8,
    export xauxtype: uint8,
}

// csect Auxiliary Entry.
export struct XcoffAuxCSect64 {
    export xscnlenlo: uint32,
    export xparmhash: uint32,
    export xsnhash: uint16,
    export xsmtyp: uint8,
    export xsmclas: uint8,
    export xscnlenhi: uint32,
    export xpad: uint8,
    export xauxtype: uint8,
}

// DWARF Auxiliary Entry
export struct XcoffAuxDWARF64 {
    export xscnlen: uint64,
    export x_pad: [byte; 9],
    export xauxtype: uint8,
}

const AUX_EXCEPT = 255

const AUX_FCN = 254

const AUX_SYM = 253

const AUX_FILE = 252

const AUX_CSECT = 251

const AUX_SECT = 250

export const XFT_FN = 0

export const XFT_CT = 1

export const XFT_CV = 2

export const XFT_CD = 128

export const XTY_ER = 0

export const XTY_SD = 1

export const XTY_LD = 2

export const XTY_CM = 3

export const XTY_WK = 0x8

export const XTY_EXP = 0x10

export const XTY_ENT = 0x20

export const XTY_IMP = 0x40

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

// Loader Header
export struct XcoffLdHdr64 {
    export lversion: int32,
    export lnsyms: int32,
    export lnreloc: int32,
    export listlen: uint32,
    export lnimpid: int32,
    export lstlen: uint32,
    export limpoff: uint64,
    export lstoff: uint64,
    export lsymoff: uint64,
    export lrldoff: uint64,
}

// Loader Symbol
export struct XcoffLdSym64 {
    export lvalue: uint64,
    export loffset: uint32,
    export lscnum: int16,
    export lsmtype: int8,
    export lsmclas: int8,
    export lifile: int32,
    export lparm: uint32,
}

struct XcoffLoaderSymbol {
    sym: loader::Sym,
    smtype: int8,
    smclas: int8,
}

export struct XcoffLdImportFile64 {
    export limpidpath: string,
    export limpidbase: string,
    export limpidmem: string,
}

export struct XcoffLdRel64 {
    export lvaddr: uint64,
    export lrtype: uint16,
    export lrsecnm: int16,
    export lsymndx: int32,
}

// XcoffLoaderReloc holds information about a relocation made by the loader.
struct XcoffLoaderReloc {
    sym: loader::Sym,
    roff: int32,
    rtype: uint16,
    symndx: int32,
}

export const XCOFF_R_POS = 0x00

export const XCOFF_R_NEG = 0x01

export const XCOFF_R_REL = 0x02

export const XCOFF_R_TOC = 0x03

export const XCOFF_R_TRL = 0x12

export const XCOFF_R_TRLA = 0x13

export const XCOFF_R_GL = 0x05

export const XCOFF_R_TCL = 0x06

export const XCOFF_R_RL = 0x0C

export const XCOFF_R_RLA = 0x0D

export const XCOFF_R_REF = 0x0F

export const XCOFF_R_BA = 0x08

export const XCOFF_R_RBA = 0x18

export const XCOFF_R_BR = 0x0A

export const XCOFF_R_RBR = 0x1A

export const XCOFF_R_TLS = 0x20

export const XCOFF_R_TLS_IE = 0x21

export const XCOFF_R_TLS_LD = 0x22

export const XCOFF_R_TLS_LE = 0x23

export const XCOFF_R_TLSM = 0x24

export const XCOFF_R_TLSML = 0x25

export const XCOFF_R_TOCU = 0x30

export const XCOFF_R_TOCL = 0x31

export struct XcoffLdStr64 {
    size: uint16,
    name: string,
}

// XcoffFile is used to build XCOFF file.
struct XcoffFile {
    xfhdr: XcoffFileHdr64,
    xahdr: XcoffAoutHdr64,
    sections: [&XcoffScnHdr64],
    sect_text: &XcoffScnHdr64,
    sect_data: &XcoffScnHdr64,
    sect_bss: &XcoffScnHdr64,
    string_table: XcoffStringTable,
    sect_name_to_scnum: {string: int16},
    loader_size: uint64,
    symtab_offset: int64,
    symbol_count: uint32,
    symtab_sym: [XcoffSym],
    dyn_libraries: {string: integer},
    loader_symbols: [&XcoffLoaderSymbol],
    loader_reloc: [&XcoffLoaderReloc],
    export mutex: sync::Mutex,
}

export function (self_recv: &XcoffFile).lock() {
    self_recv.mutex.lock()
}

export function (self_recv: &XcoffFile).try_lock() -> boolean {
    return self_recv.mutex.try_lock()
}

export function (self_recv: &XcoffFile).unlock() {
    self_recv.mutex.unlock()
}

// Var used by XCOFF Generation algorithms
let mutable xfile: XcoffFile

// XcoffStringTable is a XCOFF string table.
struct XcoffStringTable {
    strings: [string],
    strings_len: integer,
}

// XcoffStringTable.size returns size of string table t.
function (t: &XcoffStringTable).size() -> integer {
    return t.strings_len + 4
}

// XcoffStringTable.add adds string str to string table t.
function (mutable t: &XcoffStringTable).add(str: string) -> integer {
    let off = t.size()
    t.strings = t.strings.appending(str)
    t.strings_len += str.length() + 1
    return off
}

// XcoffStringTable.write writes string table t into the output file.
function (mutable t: &XcoffStringTable).write(mutable out: &OutBuf) {
    out.write32(t.size() as uint32)
    for s in t.strings {
        out.write_string(s)
        out.write8(0)
    }
}

// XcoffScnHdr64.write writes XCOFF section sect into the output file.
function (sect: &XcoffScnHdr64).write(mutable ctxt: &Link) {
    binary::write(ctxt.out, binary::big_endian, sect)
    ctxt.out.write32(0)
}

// XcoffFile.add_section adds section to the XCOFF file f.
function (mutable f: &XcoffFile).add_section(name: string, addr: uint64, size: uint64, fileoff: uint64, flags: uint32) -> &XcoffScnHdr64 {
    let sect = &XcoffScnHdr64 { spaddr: addr, svaddr: addr, ssize: size, sscnptr: fileoff, sflags: flags }
    sect.sname[..].copy_from(name)
    f.sections = f.sections.appending(sect)
    f.sect_name_to_scnum[name] = f.sections.length() as int16
    return sect
}

// XcoffFile.add_dwarf_section adds a dwarf section to the XCOFF file f.
// This function is similar to addSection, but Dwarf section names
// must be modified to conventional names and they are various subtypes.
function (mutable f: &XcoffFile).add_dwarf_section(s: &sym::Section) -> &XcoffScnHdr64 {
    let (new_name, subtype) = xcoff_get_dwarf_subtype(s.name)
    return f.add_section(new_name, 0, s.length, s.seg.fileoff + s.vaddr - s.seg.vaddr, STYP_DWARF | subtype)
}

// xcoff_get_dwarf_subtype returns the XCOFF name of the DWARF section str
// and its subtype constant.
function xcoff_get_dwarf_subtype(str: string) -> (string, uint32) {
    when str is {
        ".debug_abbrev" => {
            return (".dwabrev", SSUBTYP_DWABREV)
        }
        ".debug_info" => {
            return (".dwinfo", SSUBTYP_DWINFO)
        }
        ".debug_frame" => {
            return (".dwframe", SSUBTYP_DWFRAME)
        }
        ".debug_line" => {
            return (".dwline", SSUBTYP_DWLINE)
        }
        ".debug_loc" => {
            return (".dwloc", SSUBTYP_DWLOC)
        }
        ".debug_pubnames" => {
            return (".dwpbnms", SSUBTYP_DWPBNMS)
        }
        ".debug_pubtypes" => {
            return (".dwpbtyp", SSUBTYP_DWPBTYP)
        }
        ".debug_ranges" => {
            return (".dwrnges", SSUBTYP_DWRNGES)
        }
        _ => {
            exitf("unknown DWARF section name for XCOFF: %s", str)
        }
    }
    return ("", 0)
}

// XcoffFile.get_xcof_fscnum returns the XCOFF section number of a Go section.
function (f: &XcoffFile).get_xcof_fscnum(sect: &sym::Section) -> int16 {
    when sect.seg is {
        &segtext => {
            return f.sect_name_to_scnum[".text"]
        }
        &segdata => {
            if sect.name == ".noptrbss" or sect.name == ".bss" {
                return f.sect_name_to_scnum[".bss"]
            }
            if sect.name == ".tbss" {
                return f.sect_name_to_scnum[".tbss"]
            }
            return f.sect_name_to_scnum[".data"]
        }
        &segdwarf => {
            let (name, _) = xcoff_get_dwarf_subtype(sect.name)
            return f.sect_name_to_scnum[name]
        }
        &segrelrodata => {
            return f.sect_name_to_scnum[".data"]
        }
    }
    errorf("getXCOFFscnum not implemented for section %s", sect.name)
    return -1
}

// xcoffinit initialised some internal value and setups
// already known header information.
export function xcoffinit(ctxt: &Link) {
    xfile.dyn_libraries = ({string: integer})::new()
    headr = rnd(XCOFFHDRRESERVE, XCOFFSECTALIGN) as int32
    if *flag_round != -1 {
        errorf("-R not available on AIX")
    }
    *flag_round = XCOFFSECTALIGN
    if *flag_text_addr != -1 {
        errorf("-T not available on AIX")
    }
    *flag_text_addr = rnd(XCOFFTEXTBASE, *flag_round) + (headr as int64)
}

// type records C_FILE information needed for genasmsym in XCOFF.
struct XcoffSymSrcFile {
    name: string,
    file: &XcoffSymEnt64,
    csect_aux: &XcoffAuxCSect64,
    csect_sym_nb: uint64,
    csect_va_start: int64,
    csect_va_end: int64,
}

let mutable curr_dwscnoff = ({string: uint64})::new()

let mutable curr_sym_src_file: XcoffSymSrcFile

let mutable outer_sym_size = ({string: int64})::new()

// xcoff_update_outer_size stores the size of outer symbols in order to have it
// in the symbol table.
function xcoff_update_outer_size(mutable ctxt: &Link, size: int64, stype: sym::SymKind) {
    if size == 0 {
        return
    }
    let mutable ldr = ctxt.loader
    when stype is {
        sym::SRODATA | sym::SRODATARELRO | sym::SSTRING => {
        }
        sym::STYPE => {
            let tsize = ldr.sym_size(ldr.lookup("runtime.types", 0))
            outer_sym_size["type:*"] = size - tsize
        }
        sym::SGOSTRING => {
            outer_sym_size["go:string.*"] = size
        }
        sym::SGOFUNC => {
            if not ctxt.dynlinking_go() {
                outer_sym_size["go:funcdesc"] = size
            }
        }
        sym::SGCBITS => {
            outer_sym_size["runtime.gcbits.*"] = size
        }
        sym::SPCLNTAB => {
            let mutable fsize = ldr.sym_size(ldr.lookup("go:func.*", 0))
            let fft = ldr.lookup("runtime.findfunctab", 0)
            fsize = rnd(fsize, symalign(ldr, fft) as int64)
            let tsize = ldr.sym_size(fft)
            outer_sym_size["runtime.pclntab"] = size - (fsize + tsize)
        }
        sym::SGCMASK => {
            outer_sym_size["runtime.gcmask.*"] = size
        }
        _ => {
            errorf("unknown XCOFF outer symbol for type %s", stype.string())
        }
    }
}

// XcoffFile.add_symbol writes a symbol or an auxiliary symbol entry on ctxt.out.
function (mutable f: &XcoffFile).add_symbol(sym: XcoffSym) {
    f.symtab_sym = f.symtab_sym.appending(sym)
    f.symbol_count += 1
}

// xcoff_align returns the log base 2 of the symbol's alignment.
function xcoff_align(mutable ldr: &loader::Loader, x: loader::Sym, t: SymbolType) -> uint8 {
    let mutable align = ldr.sym_align(x)
    if align == 0 {
        if t == TEXT_SYM {
            align = funcalign as int32
        } else {
            align = symalign(ldr, x)
        }
    }
    return log_base2(align as integer)
}

// log_base2 returns the log in base 2 of a.
function log_base2(a: integer) -> uint8 {
    return (bits::len(a as uint) - 1) as uint8
}

// Write symbols needed when a new file appeared:
// - a C_FILE with one auxiliary entry for its name
// - C_DWARF symbols to provide debug information
// - a C_HIDEXT which will be a csect containing all of its functions
// It needs several parameters to create .csect symbols such as its entry point and its section number.
// Currently, a new file is in fact a new package. It seems to be OK, but it might change
// in the future.
function (mutable f: &XcoffFile).write_symbol_new_file(ctxt: &Link, name: string, first_entry: uint64, extnum: int16) {
    let mutable ldr = ctxt.loader
    let mutable s = &XcoffSymEnt64 { noffset: f.string_table.add(".file") as uint32, nsclass: C_FILE, nscnum: N_DEBUG, ntype: 0, nnumaux: 1 }
    f.add_symbol(s)
    curr_sym_src_file.file = s
    let auxf = &XcoffAuxFile64 { xoffset: f.string_table.add(name) as uint32, xftype: XFT_FN, xauxtype: AUX_FILE }
    f.add_symbol(auxf)
    for sect in segdwarf.sections {
        let mutable dwsize: uint64 = 0
        if ctxt.target.link_mode == LINK_INTERNAL {
            dwsize = get_dwsect_cu_size(sect.name, name)
            if sect.name == ".debug_abbrev" {
                dwsize = ldr.sym_size(sect.sym) as uint64
            }
        } else {
            dwsize = sect.length
        }
        let (name, _) = xcoff_get_dwarf_subtype(sect.name)
        let s = &XcoffSymEnt64 {
            nvalue: curr_dwscnoff[sect.name],
            noffset: f.string_table.add(name) as uint32,
            nsclass: C_DWARF,
            nscnum: f.get_xcof_fscnum(sect),
            nnumaux: 1,
        }
        if curr_sym_src_file.csect_aux == nil {
            ldr.set_sym_dynid(sect.sym, f.symbol_count as int32)
            if sect.name == ".debug_frame" and ctxt.target.link_mode != LINK_EXTERNAL {
                dwsize += 48
            }
        }
        f.add_symbol(s)
        if sect.name != ".debug_abbrev" {
            curr_dwscnoff[sect.name] += dwsize
        }
        let auxd = &XcoffAuxDWARF64 { xscnlen: dwsize, xauxtype: AUX_SECT }
        f.add_symbol(auxd)
    }
    if extnum != 1 {
        exitf("XCOFF symtab: A new file was detected with its first symbol not in .text")
    }
    curr_sym_src_file.csect_sym_nb = f.symbol_count as uint64
    s = &XcoffSymEnt64 { nvalue: first_entry, nscnum: extnum, nsclass: C_HIDEXT, ntype: 0, nnumaux: 1 }
    f.add_symbol(s)
    let aux = &XcoffAuxCSect64 { xsmclas: XMC_PR, xsmtyp: XTY_SD | (log_base2(funcalign) << 3), xauxtype: AUX_CSECT }
    f.add_symbol(aux)
    curr_sym_src_file.csect_aux = aux
    curr_sym_src_file.csect_va_start = first_entry as int64
    curr_sym_src_file.csect_va_end = first_entry as int64
}

// Update values for the previous package.
// - Svalue of the C_FILE symbol: if it is the last one, this Svalue must be -1
// - Xsclen of the csect symbol.
function (f: &XcoffFile).update_previous_file(ctxt: &Link, last: boolean) {
    if curr_sym_src_file.file == nil {
        return
    }
    let mutable cfile = curr_sym_src_file.file
    if last {
        cfile.nvalue = 0xFFFFFFFFFFFFFFFF
    } else {
        cfile.nvalue = f.symbol_count as uint64
    }
    let mutable aux = curr_sym_src_file.csect_aux
    let csect_size = curr_sym_src_file.csect_va_end - curr_sym_src_file.csect_va_start
    aux.xscnlenlo = (csect_size & 0xFFFFFFFF) as uint32
    aux.xscnlenhi = (csect_size >> 32) as uint32
}

// Write symbol representing a .text function.
// The symbol table is split with C_FILE corresponding to each package
// and not to each source file as it should be.
function (mutable f: &XcoffFile).write_symbol_func(ctxt: &Link, x: loader::Sym) -> [XcoffSym] {
    let mutable syms = ([XcoffSym])::with_length(0)
    let mutable ldr = ctxt.loader
    let mutable name = ldr.sym_name(x)
    if strings::contains(name, "-tramp") or strings::has_prefix(name, "runtime.text.") {
    } else if ldr.sym_pkg(x) == "" {
        if curr_sym_src_file.name != "" {
            exitf("undefined global symbol found inside another file")
        }
    } else {
        if curr_sym_src_file.name != ldr.sym_pkg(x) {
            if ctxt.target.link_mode == LINK_INTERNAL {
                xfile.update_previous_file(ctxt, false)
                curr_sym_src_file.name = ldr.sym_pkg(x)
                f.write_symbol_new_file(ctxt, ldr.sym_pkg(x), ldr.sym_value(x) as uint64, xfile.get_xcof_fscnum(ldr.sym_sect(x)))
            } else {
                if curr_sym_src_file.name == "" {
                    curr_sym_src_file.name = ldr.sym_pkg(x)
                    f.write_symbol_new_file(ctxt, "go_functions", ldr.sym_value(x) as uint64, xfile.get_xcof_fscnum(ldr.sym_sect(x)))
                }
            }
        }
    }
    name = ldr.sym_extname(x)
    name = mangle_abi_name(ctxt, ldr, x, name)
    let mutable s = &XcoffSymEnt64 {
        nsclass: C_EXT,
        noffset: xfile.string_table.add(name) as uint32,
        nvalue: ldr.sym_value(x) as uint64,
        nscnum: f.get_xcof_fscnum(ldr.sym_sect(x)),
        ntype: SYM_TYPE_FUNC,
        nnumaux: 2,
    }
    if ldr.is_file_local(x) or ldr.attr_visibility_hidden(x) or ldr.attr_local(x) or ldr.is_content_hashed(x) {
        s.nsclass = C_HIDEXT
    }
    ldr.set_sym_dynid(x, xfile.symbol_count as int32)
    syms = syms.appending(s)
    let sv = ldr.sym_value(x) + ldr.sym_size(x)
    if curr_sym_src_file.csect_va_end < sv {
        curr_sym_src_file.csect_va_end = sv
    }
    let a2 = &XcoffAuxFcn64 { xfsize: ldr.sym_size(x) as uint32, xlnnoptr: 0, xendndx: xfile.symbol_count + 3, xauxtype: AUX_FCN }
    syms = syms.appending(a2)
    let mutable a4 = &XcoffAuxCSect64 {
        xscnlenlo: (curr_sym_src_file.csect_sym_nb & 0xFFFFFFFF) as uint32,
        xscnlenhi: (curr_sym_src_file.csect_sym_nb >> 32) as uint32,
        xsmclas: XMC_PR,
        xsmtyp: XTY_LD,
        xauxtype: AUX_CSECT,
    }
    a4.xsmtyp |= xcoff_align(ldr, x, TEXT_SYM) << 3
    syms = syms.appending(a4)
    return syms
}

// put function used by genasmsym to write symbol table.
function putaixsym(mutable ctxt: &Link, x: loader::Sym, t: SymbolType) {
    let mutable syms = ([XcoffSym])::with_length(0)
    let mutable ldr = ctxt.loader
    let mutable name = ldr.sym_name(x)
    if t == UNDEFINED_SYM {
        name = ldr.sym_extname(x)
    }
    when t is {
        TEXT_SYM => {
            if ldr.sym_pkg(x) != "" or strings::contains(name, "-tramp") or strings::has_prefix(name, "runtime.text.") {
                syms = xfile.write_symbol_func(ctxt, x)
            } else {
                if name != "runtime.text" and name != "runtime.etext" and name != "go:buildid" {
                    exitf("putaixsym: unknown text symbol %s", name)
                }
                let s = &XcoffSymEnt64 {
                    nsclass: C_HIDEXT,
                    noffset: xfile.string_table.add(name) as uint32,
                    nvalue: ldr.sym_value(x) as uint64,
                    nscnum: xfile.get_xcof_fscnum(ldr.sym_sect(x)),
                    ntype: SYM_TYPE_FUNC,
                    nnumaux: 1,
                }
                ldr.set_sym_dynid(x, xfile.symbol_count as int32)
                syms = syms.appending(s)
                let size = ldr.sym_size(x) as uint64
                let mutable a4 = &XcoffAuxCSect64 {
                    xauxtype: AUX_CSECT,
                    xscnlenlo: (size & 0xFFFFFFFF) as uint32,
                    xscnlenhi: (size >> 32) as uint32,
                    xsmclas: XMC_PR,
                    xsmtyp: XTY_SD,
                }
                a4.xsmtyp |= xcoff_align(ldr, x, TEXT_SYM) << 3
                syms = syms.appending(a4)
            }
        }
        DATA_SYM | BSS_SYM => {
            let mutable s = &XcoffSymEnt64 {
                nsclass: C_EXT,
                noffset: xfile.string_table.add(name) as uint32,
                nvalue: ldr.sym_value(x) as uint64,
                nscnum: xfile.get_xcof_fscnum(ldr.sym_sect(x)),
                nnumaux: 1,
            }
            if ldr.is_file_local(x) or ldr.attr_visibility_hidden(x) or ldr.attr_local(x) {
                s.nsclass = C_HIDEXT
            }
            ldr.set_sym_dynid(x, xfile.symbol_count as int32)
            syms = syms.appending(s)
            let size = ldr.sym_size(x) as uint64
            let mutable a4 = &XcoffAuxCSect64 { xauxtype: AUX_CSECT, xscnlenlo: (size & 0xFFFFFFFF) as uint32, xscnlenhi: (size >> 32) as uint32 }
            {
                let ty = ldr.sym_type(x)
                if ty >= sym::SSTRING and ty <= sym::SPCLNTAB {
                    if ctxt.target.is_external() and strings::has_prefix(ldr.sym_sect(x).name, ".data.rel.ro") {
                        a4.xsmclas = XMC_RW
                    } else {
                        a4.xsmclas = XMC_RO
                    }
                } else if strings::has_prefix(ldr.sym_name(x), "TOC.") and ctxt.target.is_external() {
                    a4.xsmclas = XMC_TC
                } else if ldr.sym_name(x) == "TOC" {
                    a4.xsmclas = XMC_TC0
                } else {
                    a4.xsmclas = XMC_RW
                }
            }
            if t == DATA_SYM {
                a4.xsmtyp |= XTY_SD
            } else {
                a4.xsmtyp |= XTY_CM
            }
            a4.xsmtyp |= xcoff_align(ldr, x, t) << 3
            syms = syms.appending(a4)
        }
        UNDEFINED_SYM => {
            {
                let ty = ldr.sym_type(x)
                if ty != sym::SDYNIMPORT and ty != sym::SHOSTOBJ and ty != sym::SUNDEFEXT {
                    return
                }
            }
            let s = &XcoffSymEnt64 { nsclass: C_EXT, noffset: xfile.string_table.add(name) as uint32, nnumaux: 1 }
            ldr.set_sym_dynid(x, xfile.symbol_count as int32)
            syms = syms.appending(s)
            let mutable a4 = &XcoffAuxCSect64 { xauxtype: AUX_CSECT, xsmclas: XMC_DS, xsmtyp: XTY_ER | XTY_IMP }
            if ldr.sym_name(x) == "__n_pthreads" {
                a4.xsmclas = XMC_RW
            }
            syms = syms.appending(a4)
        }
        TLS_SYM => {
            let s = &XcoffSymEnt64 {
                nsclass: C_EXT,
                noffset: xfile.string_table.add(name) as uint32,
                nscnum: xfile.get_xcof_fscnum(ldr.sym_sect(x)),
                nvalue: ldr.sym_value(x) as uint64,
                nnumaux: 1,
            }
            ldr.set_sym_dynid(x, xfile.symbol_count as int32)
            syms = syms.appending(s)
            let size = ldr.sym_size(x) as uint64
            let a4 = &XcoffAuxCSect64 {
                xauxtype: AUX_CSECT,
                xsmclas: XMC_UL,
                xsmtyp: XTY_CM,
                xscnlenlo: (size & 0xFFFFFFFF) as uint32,
                xscnlenhi: (size >> 32) as uint32,
            }
            syms = syms.appending(a4)
        }
        _ => {
            return
        }
    }
    for s in syms {
        xfile.add_symbol(s)
    }
}

// Generate XCOFF Symbol table.
// It will be written in out file in Asmbxcoff, because it must be
// at the very end, especially after relocation sections which needs symbols' index.
function (f: &XcoffFile).asmaixsym(mutable ctxt: &Link) {
    let mutable ldr = ctxt.loader
    for (name, size) in outer_sym_size {
        let sym = ldr.lookup(name, 0)
        if sym == 0 {
            errorf("unknown outer symbol with name %s", name)
        } else {
            let mutable s = ldr.make_symbol_updater(sym)
            s.set_size(size)
        }
    }
    let mutable s = ldr.lookup("runtime.text", 0)
    if ldr.sym_type(s).is_text() {
        if not ctxt.target.is_external() {
            putaixsym(ctxt, s, TEXT_SYM)
        }
    }
    let mutable n = 1
    for sect in segtext.sections[1..] {
        if sect.name != ".text" or ctxt.target.is_external() {
            break
        }
        s = ldr.lookup(fmt::sprintf("runtime.text.%d", n), 0)
        if s == 0 {
            break
        }
        if ldr.sym_type(s).is_text() {
            putaixsym(ctxt, s, TEXT_SYM)
        }
        n += 1
    }
    s = ldr.lookup("runtime.etext", 0)
    if ldr.sym_type(s).is_text() {
        if not ctxt.target.is_external() {
            putaixsym(ctxt, s, TEXT_SYM)
        }
    }
    let should_be_in_symbol_table = function(s: loader::Sym, name: string) -> boolean {
        if ldr.attr_not_in_symbol_table(s) {
            return false
        }
        if (name == "" or name[0] == '.') and not ldr.is_file_local(s) and name != ".TOC." {
            return false
        }
        return true
    }
    {
        let mutable s = 1 as loader::Sym
        let nsym = ldr.n_sym() as loader::Sym
        while s < nsym {
            if not should_be_in_symbol_table(s, ldr.sym_name(s)) {
                s += 1
                continue
            }
            let st = ldr.sym_type(s)
            when {
                st == sym::STLSBSS => {
                    if ctxt.target.is_external() {
                        putaixsym(ctxt, s, TLS_SYM)
                    }
                }
                st == sym::SBSS | st == sym::SNOPTRBSS | st == sym::SGCMASK | st == sym::SLIBFUZZER_8_BIT_COUNTER | st == sym::SCOVERAGE_COUNTER => {
                    if ldr.attr_reachable(s) {
                        let data = ldr.data(s)
                        if data.length() > 0 {
                            ldr.errorf(s, "should not be bss (size=%d type=%v special=%v)", data.length(), ldr.sym_type(s), ldr.attr_special(s))
                        }
                        putaixsym(ctxt, s, BSS_SYM)
                    }
                }
                st >= sym::SELFRXSECT and st < sym::S_FIRST_UNALLOCATED => {
                    if ldr.attr_reachable(s) {
                        putaixsym(ctxt, s, DATA_SYM)
                    }
                }
                st == sym::SUNDEFEXT => {
                    putaixsym(ctxt, s, UNDEFINED_SYM)
                }
                st == sym::SDYNIMPORT => {
                    if ldr.attr_reachable(s) {
                        putaixsym(ctxt, s, UNDEFINED_SYM)
                    }
                }
            }
            s += 1
        }
    }
    for s in ctxt.textp {
        putaixsym(ctxt, s, TEXT_SYM)
    }
    if ctxt.debugvlog != 0 {
        ctxt.logf("symsize = %d\n", sym_size as uint32)
    }
    xfile.update_previous_file(ctxt, true)
}

function (mutable f: &XcoffFile).gen_dyn_sym(ctxt: &Link) {
    let mutable ldr = ctxt.loader
    let mutable dynsyms: [loader::Sym] = nil
    {
        let mutable s = 1 as loader::Sym
        while s < ldr.n_sym() as loader::Sym {
            if not ldr.attr_reachable(s) {
                s += 1
                continue
            }
            {
                let t = ldr.sym_type(s)
                if t != sym::SHOSTOBJ and t != sym::SDYNIMPORT {
                    s += 1
                    continue
                }
            }
            dynsyms = dynsyms.appending(s)
            s += 1
        }
    }
    for s in dynsyms {
        f.adddynimpsym(ctxt, s)
        {
            let (_, ok) = f.dyn_libraries[ldr.sym_dynimplib(s)]
            if not ok {
                f.dyn_libraries[ldr.sym_dynimplib(s)] = f.dyn_libraries.length()
            }
        }
    }
}

// (*xcoffFile)adddynimpsym adds the dynamic symbol "s" to a XCOFF file.
// A new symbol named s.Extname() is created to be the actual dynamic symbol
// in the .loader section and in the symbol table as an External Reference.
// The symbol "s" is transformed to SXCOFFTOC to end up in .data section.
// However, there is no writing protection on those symbols and
// it might need to be added.
// TODO(aix): Handles dynamic symbols without library.
function (mutable f: &XcoffFile).adddynimpsym(mutable ctxt: &Link, s: loader::Sym) {
    let mutable ldr = ctxt.loader
    if ctxt.target.is_internal() and ldr.sym_dynimplib(s) == "" {
        ctxt.errorf(s, "imported symbol must have a given library")
    }
    let mutable sb = ldr.make_symbol_updater(s)
    sb.set_reachable(true)
    sb.set_type(sym::SXCOFFTOC)
    let mutable extsym = ldr.create_sym_for_update(ldr.sym_extname(s), 0)
    extsym.set_type(sym::SDYNIMPORT)
    extsym.set_dynimplib(ldr.sym_dynimplib(s))
    extsym.set_extname(ldr.sym_extname(s))
    extsym.set_dynimpvers(ldr.sym_dynimpvers(s))
    let mutable lds = &XcoffLoaderSymbol { sym: extsym.sym(), smtype: XTY_IMP, smclas: XMC_DS }
    if ldr.sym_name(s) == "__n_pthreads" {
        lds.smclas = XMC_RW
    }
    f.loader_symbols = f.loader_symbols.appending(lds)
    sb.add_bytes(([byte])::with_length(8))
    let (mutable r, _) = sb.add_rel(objabi::R_ADDR)
    r.set_sym(extsym.sym())
    r.reloc.set_siz(ctxt.target.arch.ptr_size as uint8)
}

// xcoffadddynrel adds a dynamic relocation in a XCOFF file.
// This relocation will be made by the loader.
export function xcoffadddynrel(mutable target: &Target, mutable ldr: &loader::Loader, syms: &ArchSyms, s: loader::Sym, mutable r: loader::Reloc, r_idx: integer) -> boolean {
    if target.is_external() {
        return true
    }
    if ldr.sym_type(s) <= sym::SPCLNTAB {
        ldr.errorf(s, "cannot have a relocation to %s in a text section symbol", ldr.sym_name(r.sym()))
        return false
    }
    let mutable xldr = &XcoffLoaderReloc { sym: s, roff: r.reloc.off() }
    let targ = r.sym()
    let mutable targ_type: sym::SymKind = 0
    if targ != 0 {
        targ_type = ldr.sym_type(targ)
    }
    when r.type() is {
        objabi::R_ADDR => {
            if ldr.sym_type(s) == sym::SXCOFFTOC and targ_type == sym::SDYNIMPORT {
                for (i, dynsym) in xfile.loader_symbols {
                    if ldr.sym_name(dynsym.sym) == ldr.sym_name(targ) {
                        xldr.symndx = (i + 3) as int32
                        break
                    }
                }
            } else {
                {
                    let t = ldr.sym_type(s)
                    if t.is_data() or t.is_noptrdata() or t == sym::SBUILDINFO or t == sym::SXCOFFTOC or t == sym::SMODULEDATA {
                        when ldr.sym_sect(targ).seg is {
                            &segtext => {
                            }
                            &segrodata => {
                                xldr.symndx = 0
                            }
                            &segdata => {
                                if targ_type == sym::SBSS or targ_type == sym::SNOPTRBSS or targ_type == sym::SGCMASK {
                                    xldr.symndx = 2
                                } else {
                                    xldr.symndx = 1
                                }
                            }
                            _ => {
                                ldr.errorf(s, "unknown segment for .loader relocation with symbol %s", ldr.sym_name(targ))
                            }
                        }
                    } else {
                        ldr.errorf(s, "unexpected type for .loader relocation R_ADDR for symbol %s: %s to %s", ldr.sym_name(targ), ldr.sym_type(s), ldr.sym_type(targ))
                        return false
                    }
                }
            }
            xldr.rtype = (0x3F << 8) + XCOFF_R_POS
        }
        _ => {
            ldr.errorf(s, "unexpected .loader relocation to symbol: %s (type: %s)", ldr.sym_name(targ), r.type().string())
            return false
        }
    }
    xfile.mutex.lock()
    xfile.loader_reloc = xfile.loader_reloc.appending(xldr)
    xfile.mutex.unlock()
    return true
}

function (mutable ctxt: &Link).doxcoff() {
    let mutable ldr = ctxt.loader
    let mutable toc = ldr.create_sym_for_update("TOC", 0)
    toc.set_type(sym::SXCOFFTOC)
    toc.set_visibility_hidden(true)
    let ep = ldr.lookup(*flag_entry_symbol, 0)
    if ep == 0 or not ldr.attr_reachable(ep) {
        exitf("wrong entry point")
    }
    xfile.loader_symbols = xfile.loader_symbols.appending(&XcoffLoaderSymbol { sym: ep, smtype: XTY_ENT | XTY_SD, smclas: XMC_DS })
    xfile.gen_dyn_sym(ctxt)
    {
        let mutable s = 1 as loader::Sym
        while s < ldr.n_sym() as loader::Sym {
            if strings::has_prefix(ldr.sym_name(s), "TOC.") {
                let mutable sb = ldr.make_symbol_updater(s)
                sb.set_type(sym::SXCOFFTOC)
            }
            s += 1
        }
    }
    if ctxt.target.is_external() {
        let rt0 = ldr.lookup("runtime.rt0_go", 0)
        ldr.set_sym_extname(rt0, "runtime_rt0_go")
        let nsym = ldr.n_sym() as loader::Sym
        {
            let mutable s = 1 as loader::Sym
            while s < nsym {
                if not ldr.attr_cgo_export(s) {
                    s += 1
                    continue
                }
                if ldr.is_file_local(s) {
                    panic("cgo_export on static symbol")
                }
                if ldr.sym_type(s).is_text() {
                    let name = ldr.sym_extname(s)
                    ldr.set_sym_extname(s, "." + name)
                    let mutable desc = ldr.make_symbol_updater(ldr.create_ext_sym(name, 0))
                    desc.set_reachable(true)
                    desc.set_type(sym::SNOPTRDATA)
                    desc.add_addr(ctxt.target.arch, s)
                    desc.add_addr(ctxt.target.arch, toc.sym())
                    desc.add_uint64(ctxt.target.arch, 0)
                }
                s += 1
            }
        }
    }
}

// Create loader section and returns its size.
export function loaderblk(ctxt: &Link, off: uint64) {
    xfile.write_ldr_scn(ctxt, off)
}

function (mutable f: &XcoffFile).write_ldr_scn(mutable ctxt: &Link, global_off: uint64) {
    let mutable symtab: [&XcoffLdSym64] = nil
    let mutable strtab: [&XcoffLdStr64] = nil
    let mutable importtab: [&XcoffLdImportFile64] = nil
    let mutable reloctab: [&XcoffLdRel64] = nil
    let dynimpreloc: [&XcoffLdRel64] = nil
    let mutable stlen = 0 as uint32
    let mutable hdr = &XcoffLdHdr64 { lversion: 2, lsymoff: LDHDRSZ_64 }
    let mutable ldr = ctxt.loader
    for s in f.loader_symbols {
        let mutable lds = &XcoffLdSym64 { loffset: stlen + 2, lsmtype: s.smtype, lsmclas: s.smclas }
        let sym = s.sym
        when s.smtype is {
            (XTY_ENT | XTY_SD) => {
                lds.lvalue = ldr.sym_value(sym) as uint64
                lds.lscnum = f.get_xcof_fscnum(ldr.sym_sect(sym))
            }
            XTY_IMP => {
                lds.lifile = (f.dyn_libraries[ldr.sym_dynimplib(sym)] + 1) as int32
            }
            _ => {
                ldr.errorf(sym, "unexpected loader symbol type: 0x%x", s.smtype)
            }
        }
        let ldstr = &XcoffLdStr64 { size: (ldr.sym_name(sym).length() + 1) as uint16, name: ldr.sym_name(sym) }
        stlen += (2 + ldstr.size) as uint32
        symtab = symtab.appending(lds)
        strtab = strtab.appending(ldstr)
    }
    hdr.lnsyms = symtab.length() as int32
    hdr.lrldoff = hdr.lsymoff + ((24 * hdr.lnsyms) as uint64)
    let mutable off = hdr.lrldoff
    sort::slice(f.loader_reloc, function(i: integer, j: integer) -> boolean {
        let r1 = f.loader_reloc[i]
        let r2 = f.loader_reloc[j]
        if r1.sym != r2.sym {
            return r1.sym < r2.sym
        }
        if r1.roff != r2.roff {
            return r1.roff < r2.roff
        }
        if r1.rtype != r2.rtype {
            return r1.rtype < r2.rtype
        }
        return r1.symndx < r2.symndx
    })
    let ep = ldr.lookup(*flag_entry_symbol, 0)
    let mutable xldr = &XcoffLdRel64 {
        lvaddr: ldr.sym_value(ep) as uint64,
        lrtype: 0x3F00,
        lrsecnm: f.get_xcof_fscnum(ldr.sym_sect(ep)),
        lsymndx: 0,
    }
    off += 16
    reloctab = reloctab.appending(xldr)
    off += (16 * f.loader_reloc.length()) as uint64
    for r in f.loader_reloc {
        let symp = r.sym
        if symp == 0 {
            panic("unexpected 0 sym value")
        }
        xldr = &XcoffLdRel64 { lvaddr: (ldr.sym_value(symp) + (r.roff as int64)) as uint64, lrtype: r.rtype, lsymndx: r.symndx }
        if ldr.sym_sect(symp) != nil {
            xldr.lrsecnm = f.get_xcof_fscnum(ldr.sym_sect(symp))
        }
        reloctab = reloctab.appending(xldr)
    }
    off += (16 * dynimpreloc.length()) as uint64
    reloctab = reloctab.extend(dynimpreloc)
    hdr.lnreloc = reloctab.length() as int32
    hdr.limpoff = off
    let mutable ldimpf = &XcoffLdImportFile64 { limpidpath: "/usr/lib:/lib" }
    off += (ldimpf.limpidpath.length() + ldimpf.limpidbase.length() + ldimpf.limpidmem.length() + 3) as uint64
    importtab = importtab.appending(ldimpf)
    let mutable libs_ordered = ([string])::with_length(f.dyn_libraries.length())
    for (key, val) in f.dyn_libraries {
        if libs_ordered[val] != "" {
            continue
        }
        libs_ordered[val] = key
    }
    for lib in libs_ordered {
        let n = strings::split(lib, "/")
        let mutable path = ""
        let base = n[n.length() - 2]
        let mem = n[n.length() - 1]
        if n.length() > 2 {
            path = lib[..<lib.length() - base.length() - mem.length() - 2]
        }
        ldimpf = &XcoffLdImportFile64 { limpidpath: path, limpidbase: base, limpidmem: mem }
        off += (ldimpf.limpidpath.length() + ldimpf.limpidbase.length() + ldimpf.limpidmem.length() + 3) as uint64
        importtab = importtab.appending(ldimpf)
    }
    hdr.lnimpid = importtab.length() as int32
    hdr.listlen = (off - hdr.limpoff) as uint32
    hdr.lstoff = off
    hdr.lstlen = stlen
    ctxt.out.seek_set(global_off as int64)
    binary::write(ctxt.out, ctxt.target.arch.byte_order, hdr)
    for s in symtab {
        binary::write(ctxt.out, ctxt.target.arch.byte_order, s)
    }
    for r in reloctab {
        binary::write(ctxt.out, ctxt.target.arch.byte_order, r)
    }
    for f in importtab {
        ctxt.out.write_string(f.limpidpath)
        ctxt.out.write8(0)
        ctxt.out.write_string(f.limpidbase)
        ctxt.out.write8(0)
        ctxt.out.write_string(f.limpidmem)
        ctxt.out.write8(0)
    }
    for s in strtab {
        ctxt.out.write16(s.size)
        ctxt.out.write_string(s.name)
        ctxt.out.write8(0)
    }
    f.loader_size = off + (stlen as uint64)
}

function (mutable f: &XcoffFile).write_file_header(ctxt: &Link) {
    f.xfhdr.fmagic = U64_TOCMAGIC
    f.xfhdr.fnscns = f.sections.length() as uint16
    f.xfhdr.ftimedat = 0
    if not (*flag_s) {
        f.xfhdr.fsymptr = f.symtab_offset as uint64
        f.xfhdr.fnsyms = f.symbol_count as int32
    }
    if ctxt.target.build_mode == BUILD_MODE_EXE and ctxt.target.link_mode == LINK_INTERNAL {
        let mutable ldr = ctxt.loader
        f.xfhdr.fopthdr = AOUTHSZ_EXEC64
        f.xfhdr.fflags = F_EXEC
        f.xahdr.ovstamp = 1
        f.xahdr.omagic = 0x10b
        f.xahdr.omodtype[..].copy_from("1L")
        let entry = ldr.lookup(*flag_entry_symbol, 0)
        f.xahdr.oentry = ldr.sym_value(entry) as uint64
        f.xahdr.osnentry = f.get_xcof_fscnum(ldr.sym_sect(entry))
        let toc = ldr.lookup("TOC", 0)
        f.xahdr.otoc = ldr.sym_value(toc) as uint64
        f.xahdr.osntoc = f.get_xcof_fscnum(ldr.sym_sect(toc))
        f.xahdr.oalgntext = log_base2(XCOFFSECTALIGN as integer) as int16
        f.xahdr.oalgndata = 0x5
        binary::write(ctxt.out, binary::big_endian, &f.xfhdr)
        binary::write(ctxt.out, binary::big_endian, &f.xahdr)
    } else {
        f.xfhdr.fopthdr = 0
        binary::write(ctxt.out, binary::big_endian, &f.xfhdr)
    }
}

function xcoffwrite(mutable ctxt: &Link) {
    ctxt.out.seek_set(0)
    xfile.write_file_header(ctxt)
    for sect in xfile.sections {
        sect.write(ctxt)
    }
}

// Generate XCOFF assembly file.
function asmb_xcoff(mutable ctxt: &Link) {
    ctxt.out.seek_set(0)
    let mutable fileoff = (segdwarf.fileoff + segdwarf.filelen) as int64
    fileoff = rnd(fileoff, *flag_round)
    xfile.sect_name_to_scnum = ({string: int16})::new()
    let mutable s = xfile.add_section(".text", segtext.vaddr, segtext.length, segtext.fileoff, STYP_TEXT)
    xfile.xahdr.otextstart = s.svaddr
    xfile.xahdr.osntext = xfile.sect_name_to_scnum[".text"]
    xfile.xahdr.otsize = s.ssize
    xfile.sect_text = s
    let mutable segdata_vaddr = segdata.vaddr
    let mutable segdata_filelen = segdata.filelen
    let mutable segdata_fileoff = segdata.fileoff
    let segbss_filelen = segdata.length - segdata.filelen
    if segrelrodata.sections.length() > 0 {
        segdata_vaddr = segrelrodata.vaddr
        segdata_fileoff = segrelrodata.fileoff
        segdata_filelen = segdata.vaddr + segdata.filelen - segrelrodata.vaddr
    }
    s = xfile.add_section(".data", segdata_vaddr, segdata_filelen, segdata_fileoff, STYP_DATA)
    xfile.xahdr.odatastart = s.svaddr
    xfile.xahdr.osndata = xfile.sect_name_to_scnum[".data"]
    xfile.xahdr.odsize = s.ssize
    xfile.sect_data = s
    s = xfile.add_section(".bss", segdata_vaddr + segdata_filelen, segbss_filelen, 0, STYP_BSS)
    xfile.xahdr.osnbss = xfile.sect_name_to_scnum[".bss"]
    xfile.xahdr.obsize = s.ssize
    xfile.sect_bss = s
    if ctxt.target.link_mode == LINK_EXTERNAL {
        let mutable tbss: &sym::Section = nil
        for s in segdata.sections {
            if s.name == ".tbss" {
                tbss = s
                break
            }
        }
        s = xfile.add_section(".tbss", tbss.vaddr, tbss.length, 0, STYP_TBSS)
    }
    for sect in segdwarf.sections {
        xfile.add_dwarf_section(sect)
    }
    if ctxt.target.link_mode == LINK_INTERNAL {
        if ctxt.target.build_mode == BUILD_MODE_EXE {
            loaderblk(ctxt, fileoff as uint64)
            s = xfile.add_section(".loader", 0, xfile.loader_size, fileoff as uint64, STYP_LOADER)
            xfile.xahdr.osnloader = xfile.sect_name_to_scnum[".loader"]
            fileoff += xfile.loader_size as int64
        }
    }
    xfile.asmaixsym(ctxt)
    if ctxt.target.link_mode == LINK_EXTERNAL {
        xfile.emit_relocations(ctxt, fileoff)
    }
    xfile.symtab_offset = ctxt.out.offset()
    for s in xfile.symtab_sym {
        binary::write(ctxt.out, ctxt.target.arch.byte_order, s)
    }
    xfile.string_table.write(ctxt.out)
    xcoffwrite(ctxt)
}

// XcoffFile.emit_relocations emits relocation entries for go.o in external linking.
function (f: &XcoffFile).emit_relocations(mutable ctxt: &Link, fileoff: int64) {
    ctxt.out.seek_set(fileoff)
    while ctxt.out.offset() & 7 != 0 {
        ctxt.out.write8(0)
    }
    let mutable ldr = ctxt.loader
    let relocsect = function(mutable sect: &sym::Section, mutable syms: [loader::Sym], base: uint64) -> uint32 {
        if sect.vaddr >= sect.seg.vaddr + sect.seg.filelen {
            return 0
        }
        sect.reloff = ctxt.out.offset() as uint64
        for (i, s) in syms {
            if not ldr.attr_reachable(s) {
                continue
            }
            if ldr.sym_value(s) as uint64 >= sect.vaddr {
                syms = syms[i..]
                break
            }
        }
        let eaddr = (sect.vaddr + sect.length) as int64
        for s in syms {
            if not ldr.attr_reachable(s) {
                continue
            }
            if ldr.sym_value(s) >= eaddr {
                break
            }
            let mutable relocs = ldr.relocs(s)
            let mutable sorted = ([integer])::with_length(relocs.count())
            {
                let mutable i = 0
                while i < relocs.count() {
                    sorted[i] = i
                    i += 1
                }
            }
            sort::slice(sorted, function(i: integer, j: integer) -> boolean {
                return relocs.at(sorted[i]).reloc.off() < relocs.at(sorted[j]).reloc.off()
            })
            for ri in sorted {
                let mutable r = relocs.at(ri)
                let (rr, ok) = extreloc(ctxt, ldr, s, r)
                if not ok {
                    continue
                }
                if rr.xsym == 0 {
                    ldr.errorf(s, "missing xsym in relocation")
                    continue
                }
                if ldr.sym_dynid(rr.xsym) < 0 {
                    ldr.errorf(s, "reloc %s to non-coff symbol %s (outer=%s) %d %d", r.type(), ldr.sym_name(r.sym()), ldr.sym_name(rr.xsym), ldr.sym_type(r.sym()), ldr.sym_dynid(rr.xsym))
                }
                if not thearch.xcoffreloc1(ctxt.target.arch, ctxt.out, ldr, s, rr, (((ldr.sym_value(s) + (r.reloc.off() as int64)) as uint64) - base) as int64) {
                    ldr.errorf(s, "unsupported obj reloc %d(%s)/%d to %s", r.type(), r.type(), r.reloc.siz(), ldr.sym_name(r.sym()))
                }
            }
        }
        sect.rellen = (ctxt.out.offset() as uint64) - sect.reloff
        return (sect.rellen as uint32) / RELSZ_64
    }
    let sects: [struct { xcoff_sect: &XcoffScnHdr64, segs: [&sym::Segment] }] = [struct { xcoff_sect: &XcoffScnHdr64, segs: [&sym::Segment] } { xcoff_sect: f.sect_text, segs: [&segtext] }, struct { xcoff_sect: &XcoffScnHdr64, segs: [&sym::Segment] } { xcoff_sect: f.sect_data, segs: [&segrelrodata, &segdata] }]
    for s in sects {
        s.xcoff_sect.srelptr = ctxt.out.offset() as uint64
        let mutable n = 0 as uint32
        for seg in s.segs {
            for sect in seg.sections {
                if sect.name == ".text" {
                    n += relocsect(sect, ctxt.textp, 0)
                } else {
                    n += relocsect(sect, ctxt.datap, 0)
                }
            }
        }
        s.xcoff_sect.snreloc += n
    }
    label 'dwarf_loop:
    let mutable i = 0
    while i < segdwarf.sections.length() {
        let sect = segdwarf.sections[i]
        let mutable si = dwarfp[i]
        if si.sec_sym() != sect.sym or ldr.sym_sect(si.sec_sym()) != sect {
            panic("inconsistency between dwarfp and Segdwarf")
        }
        for xcoff_sect in f.sections {
            let (_, subtyp) = xcoff_get_dwarf_subtype(sect.name)
            if xcoff_sect.sflags & 0xF0000 == subtyp {
                xcoff_sect.srelptr = ctxt.out.offset() as uint64
                xcoff_sect.snreloc = relocsect(sect, si.syms, sect.vaddr)
                i += 1
                continue 'dwarf_loop
            }
        }
        errorf("emitRelocations: could not find %q section", sect.name)
        i += 1
    }
}

// xcoff_create_export_file creates a file with exported symbols for
// -Wl,-bE option.
// ld won't export symbols unless they are listed in an export file.
function xcoff_create_export_file(ctxt: &Link) -> string {
    let mutable fname: string = ""
    fname = filepath::join(*flag_tmpdir, "export_file.exp")
    let mutable buf = bytes::Buffer {}
    let mutable ldr = ctxt.loader
    for s in ldr.for_all_cgo_export_static() {
        let extname = ldr.sym_extname(s)
        if not strings::has_prefix(extname, "._cgoexp_") {
            continue
        }
        if ldr.is_file_local(s) {
            continue
        }
        let name = strings::split_n(extname, "_", 4)[3]
        buf.write((name + "\n") as [byte])
    }
    let err = os::write_file(fname, buf.bytes(), 0o666)
    if err != nil {
        errorf("WriteFile %s failed: %v", fname, err)
    }
    return fname
}
