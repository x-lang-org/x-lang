// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package loadpe implements a PE/COFF file reader.

// Translated from go1.27.5 src/cmd/link/internal/loadpe/ldpe.go
module loadpe

import bytes
import cmd.internal.bio
import cmd.internal.objabi
import cmd.internal.sys
import cmd.link.internal.loader
import cmd.link.internal.sym
import debug.pe
import encoding.binary
import errors
import fmt
import io
import strconv
import strings

export const IMAGE_SYM_UNDEFINED = 0

export const IMAGE_SYM_ABSOLUTE = -1

export const IMAGE_SYM_DEBUG = -2

export const IMAGE_SYM_TYPE_NULL = 0

export const IMAGE_SYM_TYPE_VOID = 1

export const IMAGE_SYM_TYPE_CHAR = 2

export const IMAGE_SYM_TYPE_SHORT = 3

export const IMAGE_SYM_TYPE_INT = 4

export const IMAGE_SYM_TYPE_LONG = 5

export const IMAGE_SYM_TYPE_FLOAT = 6

export const IMAGE_SYM_TYPE_DOUBLE = 7

export const IMAGE_SYM_TYPE_STRUCT = 8

export const IMAGE_SYM_TYPE_UNION = 9

export const IMAGE_SYM_TYPE_ENUM = 10

export const IMAGE_SYM_TYPE_MOE = 11

export const IMAGE_SYM_TYPE_BYTE = 12

export const IMAGE_SYM_TYPE_WORD = 13

export const IMAGE_SYM_TYPE_UINT = 14

export const IMAGE_SYM_TYPE_DWORD = 15

export const IMAGE_SYM_TYPE_PCODE = 32768

export const IMAGE_SYM_DTYPE_NULL = 0

export const IMAGE_SYM_DTYPE_POINTER = 1

export const IMAGE_SYM_DTYPE_FUNCTION = 2

export const IMAGE_SYM_DTYPE_ARRAY = 3

export const IMAGE_SYM_CLASS_END_OF_FUNCTION = -1

export const IMAGE_SYM_CLASS_NULL = 0

export const IMAGE_SYM_CLASS_AUTOMATIC = 1

export const IMAGE_SYM_CLASS_EXTERNAL = 2

export const IMAGE_SYM_CLASS_STATIC = 3

export const IMAGE_SYM_CLASS_REGISTER = 4

export const IMAGE_SYM_CLASS_EXTERNAL_DEF = 5

export const IMAGE_SYM_CLASS_LABEL = 6

export const IMAGE_SYM_CLASS_UNDEFINED_LABEL = 7

export const IMAGE_SYM_CLASS_MEMBER_OF_STRUCT = 8

export const IMAGE_SYM_CLASS_ARGUMENT = 9

export const IMAGE_SYM_CLASS_STRUCT_TAG = 10

export const IMAGE_SYM_CLASS_MEMBER_OF_UNION = 11

export const IMAGE_SYM_CLASS_UNION_TAG = 12

export const IMAGE_SYM_CLASS_TYPE_DEFINITION = 13

export const IMAGE_SYM_CLASS_UNDEFINED_STATIC = 14

export const IMAGE_SYM_CLASS_ENUM_TAG = 15

export const IMAGE_SYM_CLASS_MEMBER_OF_ENUM = 16

export const IMAGE_SYM_CLASS_REGISTER_PARAM = 17

export const IMAGE_SYM_CLASS_BIT_FIELD = 18

export const IMAGE_SYM_CLASS_FAR_EXTERNAL = 68

export const IMAGE_SYM_CLASS_BLOCK = 100

export const IMAGE_SYM_CLASS_FUNCTION = 101

export const IMAGE_SYM_CLASS_END_OF_STRUCT = 102

export const IMAGE_SYM_CLASS_FILE = 103

export const IMAGE_SYM_CLASS_SECTION = 104

export const IMAGE_SYM_CLASS_WEAK_EXTERNAL = 105

export const IMAGE_SYM_CLASS_CLR_TOKEN = 107

export const IMAGE_REL_I386_ABSOLUTE = 0x0000

export const IMAGE_REL_I386_DIR16 = 0x0001

export const IMAGE_REL_I386_REL16 = 0x0002

export const IMAGE_REL_I386_DIR32 = 0x0006

export const IMAGE_REL_I386_DIR32_NB = 0x0007

export const IMAGE_REL_I386_SEG12 = 0x0009

export const IMAGE_REL_I386_SECTION = 0x000A

export const IMAGE_REL_I386_SECREL = 0x000B

export const IMAGE_REL_I386_TOKEN = 0x000C

export const IMAGE_REL_I386_SECREL7 = 0x000D

export const IMAGE_REL_I386_REL32 = 0x0014

export const IMAGE_REL_AMD64_ABSOLUTE = 0x0000

export const IMAGE_REL_AMD64_ADDR64 = 0x0001

export const IMAGE_REL_AMD64_ADDR32 = 0x0002

export const IMAGE_REL_AMD64_ADDR32_NB = 0x0003

export const IMAGE_REL_AMD64_REL32 = 0x0004

export const IMAGE_REL_AMD64_REL32_1 = 0x0005

export const IMAGE_REL_AMD64_REL32_2 = 0x0006

export const IMAGE_REL_AMD64_REL32_3 = 0x0007

export const IMAGE_REL_AMD64_REL32_4 = 0x0008

export const IMAGE_REL_AMD64_REL32_5 = 0x0009

export const IMAGE_REL_AMD64_SECTION = 0x000A

export const IMAGE_REL_AMD64_SECREL = 0x000B

export const IMAGE_REL_AMD64_SECREL7 = 0x000C

export const IMAGE_REL_AMD64_TOKEN = 0x000D

export const IMAGE_REL_AMD64_SREL32 = 0x000E

export const IMAGE_REL_AMD64_PAIR = 0x000F

export const IMAGE_REL_AMD64_SSPAN32 = 0x0010

export const IMAGE_REL_ARM_ABSOLUTE = 0x0000

export const IMAGE_REL_ARM_ADDR32 = 0x0001

export const IMAGE_REL_ARM_ADDR32_NB = 0x0002

export const IMAGE_REL_ARM_BRANCH24 = 0x0003

export const IMAGE_REL_ARM_BRANCH11 = 0x0004

export const IMAGE_REL_ARM_SECTION = 0x000E

export const IMAGE_REL_ARM_SECREL = 0x000F

export const IMAGE_REL_ARM_MOV32 = 0x0010

export const IMAGE_REL_THUMB_MOV32 = 0x0011

export const IMAGE_REL_THUMB_BRANCH20 = 0x0012

export const IMAGE_REL_THUMB_BRANCH24 = 0x0014

export const IMAGE_REL_THUMB_BLX23 = 0x0015

export const IMAGE_REL_ARM_PAIR = 0x0016

export const IMAGE_REL_ARM64_ABSOLUTE = 0x0000

export const IMAGE_REL_ARM64_ADDR32 = 0x0001

export const IMAGE_REL_ARM64_ADDR32_NB = 0x0002

export const IMAGE_REL_ARM64_BRANCH26 = 0x0003

export const IMAGE_REL_ARM64_PAGEBASE_REL21 = 0x0004

export const IMAGE_REL_ARM64_REL21 = 0x0005

export const IMAGE_REL_ARM64_PAGEOFFSET_12_A = 0x0006

export const IMAGE_REL_ARM64_PAGEOFFSET_12_L = 0x0007

export const IMAGE_REL_ARM64_SECREL = 0x0008

export const IMAGE_REL_ARM64_SECREL_LOW12_A = 0x0009

export const IMAGE_REL_ARM64_SECREL_HIGH12_A = 0x000A

export const IMAGE_REL_ARM64_SECREL_LOW12_L = 0x000B

export const IMAGE_REL_ARM64_TOKEN = 0x000C

export const IMAGE_REL_ARM64_SECTION = 0x000D

export const IMAGE_REL_ARM64_ADDR64 = 0x000E

export const IMAGE_REL_ARM64_BRANCH19 = 0x000F

export const IMAGE_REL_ARM64_BRANCH14 = 0x0010

export const IMAGE_REL_ARM64_REL32 = 0x0011

// When stored into the PLT value for a symbol, this token tells
// windynrelocsym to redirect direct references to this symbol to a stub
// that loads from the corresponding import symbol and then does
// a jump to the loaded value.
export const CREATE_IMPORT_STUB_PLT_TOKEN = -2

// When stored into the GOT value for an import symbol __imp_X this
// token tells windynrelocsym to redirect references to the
// underlying DYNIMPORT symbol X.
export const REDIRECT_TO_DYN_IMPORT_GOT_TOKEN = -2

// PeBiobuf makes bio.Reader look like io.ReaderAt.
type PeBiobuf = bio::Reader

export function (mutable f: &PeBiobuf).read_at(p: [byte], off: int64) -> (integer, Error) {
    let ret = (f as &bio::Reader).must_seek(off, 0)
    if ret < 0 {
        return (0, errors::new("fail to seek"))
    }
    let (n, err) = f.reader.read(p)
    if err != nil {
        return (0, err)
    }
    return (n, nil)
}

// make_updater creates a loader.SymbolBuilder if one hasn't been created previously.
// We use this to lazily make SymbolBuilders as we don't always need a builder, and creating them for all symbols might be an error.
function make_updater(mutable l: &loader::Loader, mutable bld: &loader::SymbolBuilder, s: loader::Sym) -> &loader::SymbolBuilder {
    if bld != nil {
        return bld
    }
    bld = l.make_symbol_updater(s)
    return bld
}

// PeImportSymsState tracks the set of DLL import symbols we've seen
// while reading host objects. We create a singleton instance of this
// type, which will persist across multiple host objects.
struct PeImportSymsState {
    sec_syms: [loader::Sym],
    l: &loader::Loader,
    arch: &sys::Arch,
}

let mutable import_syms_state: &PeImportSymsState

function create_import_syms_state(l: &loader::Loader, arch: &sys::Arch) {
    if import_syms_state != nil {
        return
    }
    import_syms_state = &PeImportSymsState { l: l, arch: arch }
}

// PeLoaderState holds various bits of useful state information needed
// while loading a single PE object file.
struct PeLoaderState {
    l: &loader::Loader,
    arch: &sys::Arch,
    f: &pe::File,
    pn: string,
    sectsyms: {&pe::Section: loader::Sym},
    comdats: {uint16: int64},
    sectdata: {&pe::Section: [byte]},
    local_sym_version: integer,
}

// comdat_definitions records the names of symbols for which we've
// previously seen a definition in COMDAT. Key is symbol name, value
// is symbol size (or -1 if we're using the "any" strategy).
let mutable comdat_definitions: {string: int64}

// Symbols contains the symbols that can be loaded from a PE file.
export struct Symbols {
    export textp: [loader::Sym],
    export resources: [loader::Sym],
    export p_data: [loader::Sym],
    export x_data: loader::Sym,
}

// load loads the PE file pn from input.
// Symbols from the object file are created via the loader 'l'.
export function load(mutable l: &loader::Loader, arch: &sys::Arch, local_sym_version: integer, mutable input: &bio::Reader, pkg: string, length: int64, pn: string) -> (&Symbols, Error) {
    let mutable state = &PeLoaderState {
        l: l,
        arch: arch,
        sectsyms: ({&pe::Section: loader::Sym})::new(),
        sectdata: ({&pe::Section: [byte]})::new(),
        local_sym_version: local_sym_version,
        pn: pn,
    }
    create_import_syms_state(state.l, state.arch)
    if comdat_definitions == nil {
        comdat_definitions = ({string: int64})::new()
    }
    let sr = io::new_section_reader(input as &PeBiobuf, input.offset(), (1 << 63) - 1)
    let (mutable f, err) = pe::new_file(sr)
    if err != nil {
        return (nil, err)
    }
    defer f.close()
    state.f = f
    let mutable ls = Symbols {}
    let mutable pdata: loader::Sym = 0
    for sect in f.sections {
        if sect.section_header.characteristics & pe::IMAGE_SCN_MEM_DISCARDABLE != 0 {
            continue
        }
        if sect.section_header.characteristics & (pe::IMAGE_SCN_CNT_CODE | pe::IMAGE_SCN_CNT_INITIALIZED_DATA | pe::IMAGE_SCN_CNT_UNINITIALIZED_DATA) == 0 {
            continue
        }
        let name = fmt::sprintf("%s(%s)", pkg, sect.section_header.name)
        let s = state.l.lookup_or_create_cgo_export(name, local_sym_version)
        let mutable bld = l.make_symbol_updater(s)
        when sect.section_header.characteristics & (pe::IMAGE_SCN_CNT_UNINITIALIZED_DATA | pe::IMAGE_SCN_CNT_INITIALIZED_DATA | pe::IMAGE_SCN_MEM_READ | pe::IMAGE_SCN_MEM_WRITE | pe::IMAGE_SCN_CNT_CODE | pe::IMAGE_SCN_MEM_EXECUTE) is {
            (pe::IMAGE_SCN_CNT_INITIALIZED_DATA | pe::IMAGE_SCN_MEM_READ) => {
                if issehsect(arch, sect) {
                    bld.set_type(sym::SSEHSECT)
                    bld.set_align(4)
                } else {
                    bld.set_type(sym::SRODATA)
                }
            }
            ((pe::IMAGE_SCN_CNT_UNINITIALIZED_DATA | pe::IMAGE_SCN_MEM_READ) | pe::IMAGE_SCN_MEM_WRITE) => {
                bld.set_type(sym::SNOPTRBSS)
            }
            ((pe::IMAGE_SCN_CNT_INITIALIZED_DATA | pe::IMAGE_SCN_MEM_READ) | pe::IMAGE_SCN_MEM_WRITE) => {
                bld.set_type(sym::SNOPTRDATA)
            }
            ((pe::IMAGE_SCN_CNT_CODE | pe::IMAGE_SCN_MEM_EXECUTE) | pe::IMAGE_SCN_MEM_READ) => {
                bld.set_type(sym::STEXT)
            }
            _ => {
                return (nil, fmt::errorf("unexpected flags %#06x for PE section %s", sect.section_header.characteristics, sect.section_header.name))
            }
        }
        if bld.type() != sym::SNOPTRBSS {
            let (data, err) = sect.data()
            if err != nil {
                return (nil, err)
            }
            state.sectdata[sect] = data
            bld.set_data(data)
        }
        bld.set_size(sect.section_header.size as int64)
        state.sectsyms[sect] = s
        if sect.section_header.name == ".rsrc" or strings::has_prefix(sect.section_header.name, ".rsrc$") {
            ls.resources = ls.resources.appending(s)
        } else if bld.type() == sym::SSEHSECT {
            if sect.section_header.name == ".pdata" {
                pdata = s
            } else if sect.section_header.name == ".xdata" {
                ls.x_data = s
            }
        }
    }
    {
        let err = state.preprocess_symbols()
        if err != nil {
            return (nil, err)
        }
    }
    for rsect in f.sections {
        {
            let (_, found) = state.sectsyms[rsect]
            if not found {
                continue
            }
        }
        if rsect.section_header.number_of_relocations == 0 {
            continue
        }
        if rsect.section_header.characteristics & pe::IMAGE_SCN_MEM_DISCARDABLE != 0 {
            continue
        }
        if rsect.section_header.characteristics & (pe::IMAGE_SCN_CNT_CODE | pe::IMAGE_SCN_CNT_INITIALIZED_DATA | pe::IMAGE_SCN_CNT_UNINITIALIZED_DATA) == 0 {
            continue
        }
        let split_resources = strings::has_prefix(rsect.section_header.name, ".rsrc$")
        let issehsect_1 = issehsect(arch, rsect)
        let mutable sb = l.make_symbol_updater(state.sectsyms[rsect])
        for (j, r) in rsect.relocs {
            if r.symbol_table_index as integer >= f.coff_symbols.length() {
                return (nil, fmt::errorf("relocation number %d symbol index idx=%d cannot be large then number of symbols %d", j, r.symbol_table_index, f.coff_symbols.length()))
            }
            let mutable pesym = &f.coff_symbols[r.symbol_table_index]
            let (_, r_sym, err) = state.readpesym(pesym)
            if err != nil {
                return (nil, err)
            }
            if r_sym == 0 {
                let (mutable name, err) = pesym.full_name(f.string_table)
                if err != nil {
                    name = pesym.name[..] as string
                }
                return (nil, fmt::errorf("reloc of invalid sym %s idx=%d type=%d", name, r.symbol_table_index, pesym.type))
            }
            let mutable r_size = 4 as uint8
            let r_off = r.virtual_address as int32
            let mutable r_type: objabi::RelocType = 0
            when arch.family is {
                sys::I386 => {
                    when r.type is {
                        IMAGE_REL_I386_REL32 => {
                            r_type = objabi::R_PCREL
                        }
                        IMAGE_REL_I386_DIR32 => {
                            r_type = objabi::R_ADDR
                        }
                        IMAGE_REL_I386_DIR32_NB => {
                            r_type = objabi::R_PEIMAGEOFF
                        }
                    }
                }
                sys::AMD64 => {
                    when r.type is {
                        IMAGE_REL_AMD64_REL32 => {
                            r_type = objabi::R_PCREL
                        }
                        IMAGE_REL_AMD64_ADDR32 => {
                            r_type = objabi::R_ADDR
                        }
                        IMAGE_REL_AMD64_ADDR64 => {
                            r_type = objabi::R_ADDR
                            r_size = 8
                        }
                        IMAGE_REL_AMD64_ADDR32_NB => {
                            r_type = objabi::R_PEIMAGEOFF
                        }
                    }
                }
                sys::ARM64 => {
                    when r.type is {
                        IMAGE_REL_ARM64_ADDR32 => {
                            r_type = objabi::R_ADDR
                        }
                        IMAGE_REL_ARM64_ADDR64 => {
                            r_type = objabi::R_ADDR
                            r_size = 8
                        }
                        IMAGE_REL_ARM64_ADDR32_NB => {
                            r_type = objabi::R_PEIMAGEOFF
                        }
                        IMAGE_REL_ARM64_BRANCH26 => {
                            r_type = objabi::R_CALLARM64
                        }
                        IMAGE_REL_ARM64_PAGEBASE_REL21 | IMAGE_REL_ARM64_PAGEOFFSET_12_A | IMAGE_REL_ARM64_PAGEOFFSET_12_L => {
                            r_type = objabi::R_ARM64_PCREL
                        }
                    }
                }
                _ => {
                    return (nil, fmt::errorf("%s: unsupported arch %v", pn, arch.family))
                }
            }
            if r_type == 0 {
                return (nil, fmt::errorf("%s: %v: unknown relocation type %v", pn, state.sectsyms[rsect], r.type))
            }
            let mutable val: int64 = 0
            when r_size is {
                4 => {
                    val = binary::little_endian.uint32(state.sectdata[rsect][r_off..]) as int32 as int64
                }
                8 => {
                    val = binary::little_endian.uint64(state.sectdata[rsect][r_off..]) as int64
                }
                _ => {
                    panic("unexpected relocation size " + strconv::itoa(r_size as integer))
                }
            }
            let mutable r_add: int64 = 0
            if arch.family == sys::ARM64 {
                when r.type is {
                    IMAGE_REL_ARM64_BRANCH26 => {
                    }
                    IMAGE_REL_ARM64_PAGEOFFSET_12_A => {
                        r_add = (val >> 10) & 0xfff
                    }
                    IMAGE_REL_ARM64_PAGEOFFSET_12_L => {
                        let mutable shift = (val as uint32) >> 30
                        if shift == 0 and (val >> 20) & 0x048 == 0x048 {
                            shift = 4
                        }
                        r_add = ((val >> 10) & 0xfff) << shift
                    }
                    IMAGE_REL_ARM64_PAGEBASE_REL21 => {
                        let immlo = (val >> 29) & 3
                        let immhi = (val >> 5) & 0x7ffff
                        r_add = (immhi << 2) | immlo
                    }
                    _ => {
                        r_add = val
                    }
                }
            } else {
                r_add = val
            }
            if issect(pesym) or split_resources {
                r_add += pesym.value as int64
            }
            if issehsect_1 {
                r_type |= objabi::R_WEAK
            }
            let (mutable rel, _) = sb.add_rel(r_type)
            rel.reloc.set_off(r_off)
            rel.reloc.set_siz(r_size)
            rel.set_sym(r_sym)
            rel.reloc.set_add(r_add)
        }
        sb.sort_relocs()
    }
    {
        let mutable i = 0
        let mutable numaux = 0
        while i < f.coff_symbols.length() {
            let mutable pesym = &f.coff_symbols[i]
            numaux = pesym.number_of_aux_symbols as integer
            let (name, mutable err) = pesym.full_name(f.string_table)
            if err != nil {
                return (nil, err)
            }
            if name == "" {
                i += numaux + 1
                continue
            }
            if issect(pesym) {
                i += numaux + 1
                continue
            }
            if pesym.section_number as integer > f.sections.length() {
                i += numaux + 1
                continue
            }
            if pesym.section_number == IMAGE_SYM_DEBUG {
                i += numaux + 1
                continue
            }
            if pesym.section_number == IMAGE_SYM_ABSOLUTE and bytes::equal(pesym.name[..], "@feat.00" as [byte]) {
                i += numaux + 1
                continue
            }
            let mutable sect: &pe::Section = nil
            if pesym.section_number > 0 {
                sect = f.sections[pesym.section_number - 1]
                {
                    let (_, found) = state.sectsyms[sect]
                    if not found {
                        i += numaux + 1
                        continue
                    }
                }
            }
            let mutable bld: &loader::SymbolBuilder = nil
            let mutable s: loader::Sym = 0
            (bld, s, err) = state.readpesym(pesym)
            if err != nil {
                return (nil, err)
            }
            if pesym.section_number == 0 {
                if l.sym_type(s) == sym::SXREF and pesym.value > 0 {
                    bld = make_updater(l, bld, s)
                    bld.set_type(sym::SNOPTRDATA)
                    bld.set_size(pesym.value as int64)
                }
                i += numaux + 1
                continue
            } else if pesym.section_number > 0 and pesym.section_number as integer <= f.sections.length() {
                sect = f.sections[pesym.section_number - 1]
                {
                    let (_, found) = state.sectsyms[sect]
                    if not found {
                        return (nil, fmt::errorf("%s: %v: missing sect.sym", pn, s))
                    }
                }
            } else {
                return (nil, fmt::errorf("%s: %v: sectnum < 0!", pn, s))
            }
            if sect == nil {
                return (nil, nil)
            }
            {
                let (sz, ok1) = state.comdats[(pesym.section_number - 1) as uint16]
                if ok1 {
                    {
                        let (psz, ok2) = comdat_definitions[l.sym_name(s)]
                        if ok2 {
                            if sz == psz {
                                i += numaux + 1
                                continue
                            }
                        }
                    }
                }
            }
            if l.outer_sym(s) != 0 {
                if l.attr_duplicate_ok(s) {
                    i += numaux + 1
                    continue
                }
                let outer_name = l.sym_name(l.outer_sym(s))
                let sect_name = l.sym_name(state.sectsyms[sect])
                return (nil, fmt::errorf("%s: duplicate symbol reference: %s in both %s and %s", pn, l.sym_name(s), outer_name, sect_name))
            }
            bld = make_updater(l, bld, s)
            let sectsym = state.sectsyms[sect]
            bld.set_type(l.sym_type(sectsym))
            l.add_interior_sym(sectsym, s)
            bld.set_value(pesym.value as int64)
            bld.set_size(4)
            if l.sym_type(sectsym).is_text() {
                if bld.external() and not bld.duplicate_ok() {
                    return (nil, fmt::errorf("%s: duplicate symbol definition", l.sym_name(s)))
                }
                bld.set_external(true)
            }
            {
                let (sz, ok) = state.comdats[(pesym.section_number - 1) as uint16]
                if ok {
                    {
                        let (_, ok) = comdat_definitions[l.sym_name(s)]
                        if ok {
                            return (nil, fmt::errorf("internal error: preexisting COMDAT definition for %q", name))
                        }
                    }
                    comdat_definitions[l.sym_name(s)] = sz
                }
            }
            i += numaux + 1
        }
    }
    for sect in f.sections {
        let mutable s = state.sectsyms[sect]
        if s == 0 {
            continue
        }
        l.sort_sub(s)
        import_syms_state.sec_syms = import_syms_state.sec_syms.appending(s)
        if l.sym_type(s).is_text() {
            while s != 0 {
                if l.attr_on_list(s) {
                    return (nil, fmt::errorf("symbol %s listed multiple times", l.sym_name(s)))
                }
                l.set_attr_on_list(s, true)
                ls.textp = ls.textp.appending(s)
                s = l.sub_sym(s)
            }
        }
    }
    if pdata != 0 {
        let (subs, err) = process_seh(l, arch, pdata)
        if err != nil {
            return (nil, err)
        }
        ls.p_data = subs
    }
    return (&ls, nil)
}

// post_process_imports works to resolve inconsistencies with DLL import
// symbols; it is needed when building with more "modern" C compilers
// with internal linkage.
// Background: DLL import symbols are data (SNOPTRDATA) symbols whose
// name is of the form "__imp_XXX", which contain a pointer/reference
// to symbol XXX. It's possible to have import symbols for both data
// symbols ("__imp__fmode") and text symbols ("__imp_CreateEventA").
// In some case import symbols are just references to some external
// thing, and in other cases we see actual definitions of import
// symbols when reading host objects.
// Previous versions of the linker would in most cases immediately
// "forward" import symbol references, e.g. treat a references to
// "__imp_XXX" a references to "XXX", however this doesn't work well
// with more modern compilers, where you can sometimes see import
// symbols that are defs (as opposed to external refs).
// The main actions taken below are to search for references to
// SDYNIMPORT symbols in host object text/data sections and flag the
// symbols for later fixup. When we see a reference to an import
// symbol __imp_XYZ where XYZ corresponds to some SDYNIMPORT symbol,
// we flag the symbol (via GOT setting) so that it can be redirected
// to XYZ later in windynrelocsym. When we see a direct reference to
// an SDYNIMPORT symbol XYZ, we also flag the symbol (via PLT setting)
// to indicated that the reference will need to be redirected to a
// stub.
export function post_process_imports() -> Error {
    let mutable ldr = import_syms_state.l
    let arch = import_syms_state.arch
    let mutable keeprelocneeded = ({loader::Sym: loader::Sym})::new()
    for s in import_syms_state.sec_syms {
        let is_text = ldr.sym_type(s).is_text()
        let mutable relocs = ldr.relocs(s)
        {
            let mutable i = 0
            while i < relocs.count() {
                let r = relocs.at(i)
                let rs = r.sym()
                if ldr.sym_type(rs) == sym::SDYNIMPORT {
                    ldr.set_plt(rs, CREATE_IMPORT_STUB_PLT_TOKEN)
                    i += 1
                    continue
                }
                let (isym, err) = lookup_base_from_import(rs, ldr, arch)
                if err != nil {
                    return err
                }
                if isym == 0 {
                    i += 1
                    continue
                }
                if ldr.sym_type(isym) != sym::SDYNIMPORT {
                    i += 1
                    continue
                }
                if not is_text {
                    r.set_sym(isym)
                    i += 1
                    continue
                }
                ldr.set_got(rs, REDIRECT_TO_DYN_IMPORT_GOT_TOKEN)
                let splt = ldr.sym_plt(rs)
                if splt != -1 {
                    return fmt::errorf("internal error: import symbol %q has invalid PLT setting %d", ldr.sym_name(rs), splt)
                }
                keeprelocneeded[rs] = isym
                i += 1
            }
        }
    }
    for (k, v) in keeprelocneeded {
        let mutable sb = ldr.make_symbol_updater(k)
        let (r, _) = sb.add_rel(objabi::R_KEEP)
        r.set_sym(v)
    }
    import_syms_state = nil
    return nil
}

function issehsect(arch: &sys::Arch, s: &pe::Section) -> boolean {
    return arch.family == sys::AMD64 and (s.section_header.name == ".pdata" or s.section_header.name == ".xdata")
}

function issect(s: &pe::COFFSymbol) -> boolean {
    return s.storage_class == IMAGE_SYM_CLASS_STATIC and s.type == 0 and s.name[0] == '.'
}

function (mutable state: &PeLoaderState).readpesym(mutable pesym: &pe::COFFSymbol) -> (&loader::SymbolBuilder, loader::Sym, Error) {
    let (symname, err) = pesym.full_name(state.f.string_table)
    if err != nil {
        return (nil, 0, err)
    }
    let mutable name: string = ""
    if issect(pesym) {
        name = state.l.sym_name(state.sectsyms[state.f.sections[pesym.section_number - 1]])
    } else {
        name = symname
        if state.arch.family == sys::I386 and name[0] == '_' and name != "_main" and not strings::has_prefix(name, "__imp_") {
            name = name[1..]
        }
    }
    {
        let i = strings::last_index(name, "@")
        if i >= 0 {
            name = name[..<i]
        }
    }
    let mutable s: loader::Sym = 0
    let mutable bld: &loader::SymbolBuilder = nil
    when ((pesym.type & 0xf0) as uint8) >> 4 is {
        IMAGE_SYM_DTYPE_FUNCTION | IMAGE_SYM_DTYPE_NULL => {
            when pesym.storage_class is {
                IMAGE_SYM_CLASS_EXTERNAL => {
                    s = state.l.lookup_or_create_cgo_export(name, 0)
                }
                IMAGE_SYM_CLASS_NULL | IMAGE_SYM_CLASS_STATIC | IMAGE_SYM_CLASS_LABEL => {
                    s = state.l.lookup_or_create_cgo_export(name, state.local_sym_version)
                    bld = make_updater(state.l, bld, s)
                    bld.set_duplicate_ok(true)
                }
                _ => {
                    return (nil, 0, fmt::errorf("%s: invalid symbol binding %d", symname, pesym.storage_class))
                }
            }
        }
        _ => {
            return (nil, 0, fmt::errorf("%s: invalid symbol type %d", symname, pesym.type))
        }
    }
    if s != 0 and state.l.sym_type(s) == 0 and (pesym.storage_class != IMAGE_SYM_CLASS_STATIC or pesym.value != 0) {
        bld = make_updater(state.l, bld, s)
        bld.set_type(sym::SXREF)
    }
    return (bld, s, nil)
}

// PeLoaderState.preprocess_symbols walks the COFF symbols for the PE file we're
// reading and looks for cases where we have both a symbol definition
// for "XXX" and an "__imp_XXX" symbol, recording these cases in a map
// in the state struct. This information will be used in readpesym()
// above to give such symbols special treatment. This function also
// gathers information about COMDAT sections/symbols for later use
// in readpesym().
function (mutable state: &PeLoaderState).preprocess_symbols() -> Error {
    state.comdats = ({uint16: int64})::new()
    for (i, s) in state.f.sections {
        if s.section_header.characteristics & (pe::IMAGE_SCN_LNK_COMDAT as uint32) != 0 {
            state.comdats[i as uint16] = s.section_header.size as int64
        }
    }
    {
        let mutable i = 0
        let mutable numaux = 0
        while i < state.f.coff_symbols.length() {
            let mutable pesym = &state.f.coff_symbols[i]
            numaux = pesym.number_of_aux_symbols as integer
            if pesym.section_number == 0 {
                i += numaux + 1
                continue
            }
            let (symname, mutable err) = pesym.full_name(state.f.string_table)
            if err != nil {
                return err
            }
            {
                let (_, isc) = state.comdats[(pesym.section_number - 1) as uint16]
                if not isc {
                    i += numaux + 1
                    continue
                }
            }
            if pesym.storage_class != IMAGE_SYM_CLASS_STATIC as uint8 {
                i += numaux + 1
                continue
            }
            let mutable auxsymp: &pe::COFFSymbolAuxFormat5 = nil
            (auxsymp, err) = state.f.coff_symbol_read_section_def_aux(i)
            if err != nil {
                return fmt::errorf("unable to read aux info for section def symbol %d %s: pe.COFFSymbolReadComdatInfo returns %v", i, symname, err)
            }
            if auxsymp.selection == pe::IMAGE_COMDAT_SELECT_SAME_SIZE {
            } else if auxsymp.selection == pe::IMAGE_COMDAT_SELECT_ANY {
                state.comdats[(pesym.section_number - 1) as uint16] = (-1) as int64
            } else {
                return fmt::errorf("internal error: unsupported COMDAT selection strategy found in path=%s sec=%d strategy=%d idx=%d, please file a bug", state.pn, auxsymp.sec_num, auxsymp.selection, i)
            }
            i += numaux + 1
        }
    }
    return nil
}

// lookup_base_from_import examines the symbol "s" to see if it
// corresponds to an import symbol (name of the form "__imp_XYZ") and
// if so, it looks up the underlying target of the import symbol and
// returns it. An error is returned if the symbol is of the form
// "__imp_XYZ" but no XYZ can be found.
export function lookup_base_from_import(s: loader::Sym, mutable ldr: &loader::Loader, arch: &sys::Arch) -> (loader::Sym, Error) {
    let sname = ldr.sym_name(s)
    if not strings::has_prefix(sname, "__imp_") {
        return (0, nil)
    }
    let mutable basename = sname["__imp_".length()..]
    if arch.family == sys::I386 and basename[0] == '_' {
        basename = basename[1..]
    }
    let isym = ldr.lookup(basename, 0)
    if isym == 0 {
        return (0, fmt::errorf("internal error: import symbol %q with no underlying sym", sname))
    }
    return (isym, nil)
}
