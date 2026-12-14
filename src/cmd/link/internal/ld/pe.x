// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// PE (Portable Executable) file writing
// https://docs.microsoft.com/en-us/windows/win32/debug/pe-format

// Translated from go1.27.5 src/cmd/link/internal/ld/pe.go
module ld

import bytes
import cmd.internal.objabi
import cmd.internal.sys
import cmd.link.internal.loader
import cmd.link.internal.sym
import debug.pe
import encoding.binary
import fmt
import internal.buildcfg
import math
import os
import path.filepath
import slices
import sort
import strconv
import strings

export struct IMAGE_IMPORT_DESCRIPTOR {
    export original_first_thunk: uint32,
    export time_date_stamp: uint32,
    export forwarder_chain: uint32,
    export name: uint32,
    export first_thunk: uint32,
}

export struct IMAGE_EXPORT_DIRECTORY {
    export characteristics: uint32,
    export time_date_stamp: uint32,
    export major_version: uint16,
    export minor_version: uint16,
    export name: uint32,
    export base: uint32,
    export number_of_functions: uint32,
    export number_of_names: uint32,
    export address_of_functions: uint32,
    export address_of_names: uint32,
    export address_of_name_ordinals: uint32,
}

// pebase is the base address for the executable.
// It is small for 32-bit and large for 64-bit.
export let mutable pebase: int64 = 0

// SectionAlignment must be greater than or equal to FileAlignment.
// The default is the page size for the architecture.
export let mutable pesectalign: int64 = 0x1000

// FileAlignment should be a power of 2 between 512 and 64 K, inclusive.
// The default is 512. If the SectionAlignment is less than
// the architecture's page size, then FileAlignment must match SectionAlignment.
export let mutable pefilealign: int64 = 2 << 8

export const IMAGE_SCN_CNT_CODE = 0x00000020

export const IMAGE_SCN_CNT_INITIALIZED_DATA = 0x00000040

export const IMAGE_SCN_CNT_UNINITIALIZED_DATA = 0x00000080

export const IMAGE_SCN_LNK_OTHER = 0x00000100

export const IMAGE_SCN_LNK_INFO = 0x00000200

export const IMAGE_SCN_LNK_REMOVE = 0x00000800

export const IMAGE_SCN_LNK_COMDAT = 0x00001000

export const IMAGE_SCN_GPREL = 0x00008000

export const IMAGE_SCN_MEM_PURGEABLE = 0x00020000

export const IMAGE_SCN_MEM_16_BIT = 0x00020000

export const IMAGE_SCN_MEM_LOCKED = 0x00040000

export const IMAGE_SCN_MEM_PRELOAD = 0x00080000

export const IMAGE_SCN_ALIGN_1_BYTES = 0x00100000

export const IMAGE_SCN_ALIGN_2_BYTES = 0x00200000

export const IMAGE_SCN_ALIGN_4_BYTES = 0x00300000

export const IMAGE_SCN_ALIGN_8_BYTES = 0x00400000

export const IMAGE_SCN_ALIGN_16_BYTES = 0x00500000

export const IMAGE_SCN_ALIGN_32_BYTES = 0x00600000

export const IMAGE_SCN_ALIGN_64_BYTES = 0x00700000

export const IMAGE_SCN_ALIGN_128_BYTES = 0x00800000

export const IMAGE_SCN_ALIGN_256_BYTES = 0x00900000

export const IMAGE_SCN_ALIGN_512_BYTES = 0x00A00000

export const IMAGE_SCN_ALIGN_1024_BYTES = 0x00B00000

export const IMAGE_SCN_ALIGN_2048_BYTES = 0x00C00000

export const IMAGE_SCN_ALIGN_4096_BYTES = 0x00D00000

export const IMAGE_SCN_ALIGN_8192_BYTES = 0x00E00000

export const IMAGE_SCN_LNK_NRELOC_OVFL = 0x01000000

export const IMAGE_SCN_MEM_DISCARDABLE = 0x02000000

export const IMAGE_SCN_MEM_NOT_CACHED = 0x04000000

export const IMAGE_SCN_MEM_NOT_PAGED = 0x08000000

export const IMAGE_SCN_MEM_SHARED = 0x10000000

export const IMAGE_SCN_MEM_EXECUTE = 0x20000000

export const IMAGE_SCN_MEM_READ = 0x40000000

export const IMAGE_SCN_MEM_WRITE = 0x80000000

export const IMAGE_SYM_TYPE_NULL = 0

export const IMAGE_SYM_TYPE_STRUCT = 8

export const IMAGE_SYM_DTYPE_FUNCTION = 2

export const IMAGE_SYM_DTYPE_ARRAY = 3

export const IMAGE_SYM_CLASS_EXTERNAL = 2

export const IMAGE_SYM_CLASS_STATIC = 3

export const IMAGE_REL_I386_DIR32 = 0x0006

export const IMAGE_REL_I386_DIR32_NB = 0x0007

export const IMAGE_REL_I386_SECREL = 0x000B

export const IMAGE_REL_I386_REL32 = 0x0014

export const IMAGE_REL_AMD64_ADDR64 = 0x0001

export const IMAGE_REL_AMD64_ADDR32 = 0x0002

export const IMAGE_REL_AMD64_ADDR32_NB = 0x0003

export const IMAGE_REL_AMD64_REL32 = 0x0004

export const IMAGE_REL_AMD64_SECREL = 0x000B

export const IMAGE_REL_ARM_ABSOLUTE = 0x0000

export const IMAGE_REL_ARM_ADDR32 = 0x0001

export const IMAGE_REL_ARM_ADDR32_NB = 0x0002

export const IMAGE_REL_ARM_BRANCH24 = 0x0003

export const IMAGE_REL_ARM_BRANCH11 = 0x0004

export const IMAGE_REL_ARM_SECREL = 0x000F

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

export const IMAGE_REL_BASED_HIGHLOW = 3

export const IMAGE_REL_BASED_DIR64 = 10

export const IMAGE_GUARD_CF_INSTRUMENTED = 0x00000100

export const IMAGE_GUARD_CFW_INSTRUMENTED = 0x00000200

export const IMAGE_GUARD_CF_FUNCTION_TABLE_PRESENT = 0x00000400

export const IMAGE_GUARD_SECURITY_COOKIE_UNUSED = 0x00000800

export const IMAGE_GUARD_PROTECT_DELAYLOAD_IAT = 0x00001000

export const IMAGE_GUARD_DELAYLOAD_IAT_IN_ITS_OWN_SECTION = 0x00002000

export const IMAGE_GUARD_CF_EXPORT_SUPPRESSION_INFO_PRESENT = 0x00004000

export const IMAGE_GUARD_CF_ENABLE_EXPORT_SUPPRESSION = 0x00008000

export const IMAGE_GUARD_CF_LONGJUMP_TABLE_PRESENT = 0x00010000

export const IMAGE_GUARD_RF_INSTRUMENTED = 0x00020000

export const IMAGE_GUARD_RF_ENABLE = 0x00040000

export const IMAGE_GUARD_RF_STRICT = 0x00080000

export const IMAGE_GUARD_CF_FUNCTION_TABLE_SIZE_MASK = 0xF0000000

export const IMAGE_GUARD_CF_FUNCTION_TABLE_SIZE_SHIFT = 28

export struct IMAGE_LOAD_CONFIG_CODE_INTEGRITY {
    export flags: uint16,
    export catalog: uint16,
    export catalog_offset: uint32,
    export reserved: uint32,
}

export struct IMAGE_LOAD_CONFIG_DIRECTORY32 {
    export size: uint32,
    export time_date_stamp: uint32,
    export major_version: uint16,
    export minor_version: uint16,
    export global_flags_clear: uint32,
    export global_flags_set: uint32,
    export critical_section_default_timeout: uint32,
    export de_commit_free_block_threshold: uint32,
    export de_commit_total_free_threshold: uint32,
    export lock_prefix_table: uint32,
    export maximum_allocation_size: uint32,
    export virtual_memory_threshold: uint32,
    export process_heap_flags: uint32,
    export process_affinity_mask: uint32,
    export csd_version: uint16,
    export dependent_load_flags: uint16,
    export edit_list: uint32,
    export security_cookie: uint32,
    export se_handler_table: uint32,
    export se_handler_count: uint32,
    export guard_cf_check_function_pointer: uint32,
    export guard_cf_dispatch_function_pointer: uint32,
    export guard_cf_function_table: uint32,
    export guard_cf_function_count: uint32,
    export guard_flags: uint32,
    export code_integrity: IMAGE_LOAD_CONFIG_CODE_INTEGRITY,
    export guard_address_taken_iat_entry_table: uint32,
    export guard_address_taken_iat_entry_count: uint32,
    export guard_long_jump_target_table: uint32,
    export guard_long_jump_target_count: uint32,
    export dynamic_value_reloc_table: uint32,
    export chpe_metadata_pointer: uint32,
    export guard_rf_failure_routine: uint32,
    export guard_rf_failure_routine_function_pointer: uint32,
    export dynamic_value_reloc_table_offset: uint32,
    export dynamic_value_reloc_table_section: uint16,
    export reserved2: uint16,
    export guard_rf_verify_stack_pointer_function_pointer: uint32,
    export hot_patch_table_offset: uint32,
    export reserved3: uint32,
    export enclave_configuration_pointer: uint32,
    export volatile_metadata_pointer: uint32,
    export guard_eh_continuation_table: uint32,
    export guard_eh_continuation_count: uint32,
    export guard_xfg_check_function_pointer: uint32,
    export guard_xfg_dispatch_function_pointer: uint32,
    export guard_xfg_table_dispatch_function_pointer: uint32,
    export cast_guard_os_determined_failure_mode: uint32,
    export guard_memcpy_function_pointer: uint32,
}

export struct IMAGE_LOAD_CONFIG_DIRECTORY64 {
    export size: uint32,
    export time_date_stamp: uint32,
    export major_version: uint16,
    export minor_version: uint16,
    export global_flags_clear: uint32,
    export global_flags_set: uint32,
    export critical_section_default_timeout: uint32,
    export de_commit_free_block_threshold: uint64,
    export de_commit_total_free_threshold: uint64,
    export lock_prefix_table: uint64,
    export maximum_allocation_size: uint64,
    export virtual_memory_threshold: uint64,
    export process_affinity_mask: uint64,
    export process_heap_flags: uint32,
    export csd_version: uint16,
    export dependent_load_flags: uint16,
    export edit_list: uint64,
    export security_cookie: uint64,
    export se_handler_table: uint64,
    export se_handler_count: uint64,
    export guard_cf_check_function_pointer: uint64,
    export guard_cf_dispatch_function_pointer: uint64,
    export guard_cf_function_table: uint64,
    export guard_cf_function_count: uint64,
    export guard_flags: uint32,
    export code_integrity: IMAGE_LOAD_CONFIG_CODE_INTEGRITY,
    export guard_address_taken_iat_entry_table: uint64,
    export guard_address_taken_iat_entry_count: uint64,
    export guard_long_jump_target_table: uint64,
    export guard_long_jump_target_count: uint64,
    export dynamic_value_reloc_table: uint64,
    export chpe_metadata_pointer: uint64,
    export guard_rf_failure_routine: uint64,
    export guard_rf_failure_routine_function_pointer: uint64,
    export dynamic_value_reloc_table_offset: uint32,
    export dynamic_value_reloc_table_section: uint16,
    export reserved2: uint16,
    export guard_rf_verify_stack_pointer_function_pointer: uint64,
    export hot_patch_table_offset: uint32,
    export reserved3: uint32,
    export enclave_configuration_pointer: uint64,
    export volatile_metadata_pointer: uint64,
    export guard_eh_continuation_table: uint64,
    export guard_eh_continuation_count: uint64,
    export guard_xfg_check_function_pointer: uint64,
    export guard_xfg_dispatch_function_pointer: uint64,
    export guard_xfg_table_dispatch_function_pointer: uint64,
    export cast_guard_os_determined_failure_mode: uint64,
    export guard_memcpy_function_pointer: uint64,
}

export const PE_MINIMUM_TARGET_MAJOR_VERSION = 10

export const PE_MINIMUM_TARGET_MINOR_VERSION = 0

// DOS stub that prints out
// "This program cannot be run in DOS mode."
// See IMAGE_DOS_HEADER in the Windows SDK for the format of the header used here.
let dosstub: [uint8] = [
    0x4d, 0x5a, 0x90, 0x00, 0x03, 0x00, 0x00, 0x00, 0x04, 0x00, 0x00, 0x00, 0xff, 0xff, 0x00,
    0x00, 0x8b, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x40, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x80, 0x00, 0x00, 0x00, 0x0e, 0x1f, 0xba, 0x0e, 0x00, 0xb4, 0x09, 0xcd, 0x21, 0xb8, 0x01,
    0x4c, 0xcd, 0x21, 0x54, 0x68, 0x69, 0x73, 0x20, 0x70, 0x72, 0x6f, 0x67, 0x72, 0x61, 0x6d,
    0x20, 0x63, 0x61, 0x6e, 0x6e, 0x6f, 0x74, 0x20, 0x62, 0x65, 0x20, 0x72, 0x75, 0x6e, 0x20,
    0x69, 0x6e, 0x20, 0x44, 0x4f, 0x53, 0x20, 0x6d, 0x6f, 0x64, 0x65, 0x2e, 0x0d, 0x0d, 0x0a,
    0x24, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
]

export struct Imp {
    s: loader::Sym,
    off: uint64,
    next: &Imp,
    argsize: integer,
}

export struct Dll {
    name: string,
    nameoff: uint64,
    thunkoff: uint64,
    ms: &Imp,
    next: &Dll,
}

let mutable rsrcsyms: [loader::Sym] = nil

export let mutable pesectheadr: int32 = 0

export let mutable pefileheadr: int32 = 0

let mutable pe64: boolean = false

let mutable dr: &Dll = nil

let mutable dexport: [loader::Sym] = nil

// PeStringTable is a COFF string table.
struct PeStringTable {
    strings: [string],
    strings_len: integer,
}

// PeStringTable.size returns size of string table t.
function (t: &PeStringTable).size() -> integer {
    return t.strings_len + 4
}

// PeStringTable.add adds string str to string table t.
function (mutable t: &PeStringTable).add(str: string) -> integer {
    let off = t.size()
    t.strings = t.strings.appending(str)
    t.strings_len += str.length() + 1
    return off
}

// PeStringTable.write writes string table t into the output file.
function (mutable t: &PeStringTable).write(mutable out: &OutBuf) {
    out.write32(t.size() as uint32)
    for s in t.strings {
        out.write_string(s)
        out.write8(0)
    }
}

// PeSection represents section from COFF section table.
struct PeSection {
    name: string,
    short_name: string,
    index: integer,
    virtual_size: uint32,
    virtual_address: uint32,
    size_of_raw_data: uint32,
    pointer_to_raw_data: uint32,
    pointer_to_relocations: uint32,
    number_of_relocations: uint16,
    characteristics: uint32,
}

// PeSection.check_offset verifies COFF section sect offset in the file.
function (sect: &PeSection).check_offset(off: int64) {
    if off != sect.pointer_to_raw_data as int64 {
        errorf("%s.PointerToRawData = %#x, want %#x", sect.name, sect.pointer_to_raw_data as int64 as uint64, off as uint64)
        errorexit()
    }
}

// PeSection.check_segment verifies COFF section sect matches address
// and file offset provided in segment seg.
function (sect: &PeSection).check_segment(seg: &sym::Segment) {
    if seg.vaddr - (pebase as uint64) != sect.virtual_address as uint64 {
        errorf("%s.VirtualAddress = %#x, want %#x", sect.name, sect.virtual_address as int64 as uint64, (seg.vaddr - (pebase as uint64)) as int64 as uint64)
        errorexit()
    }
    if seg.fileoff != sect.pointer_to_raw_data as uint64 {
        errorf("%s.PointerToRawData = %#x, want %#x", sect.name, sect.pointer_to_raw_data as int64 as uint64, seg.fileoff as int64 as uint64)
        errorexit()
    }
}

// PeSection.pad adds zeros to the section sect. It writes as many bytes
// as necessary to make section sect.SizeOfRawData bytes long.
// It assumes that n bytes are already written to the file.
function (sect: &PeSection).pad(mutable out: &OutBuf, n: uint32) {
    out.write_string_n("", (sect.size_of_raw_data - n) as integer)
}

// PeSection.write writes COFF section sect into the output file.
function (sect: &PeSection).write(out: &OutBuf, linkmode: LinkMode) -> Error {
    let mutable h = pe::SectionHeader32 {
        virtual_size: sect.virtual_size,
        size_of_raw_data: sect.size_of_raw_data,
        pointer_to_raw_data: sect.pointer_to_raw_data,
        pointer_to_relocations: sect.pointer_to_relocations,
        number_of_relocations: sect.number_of_relocations,
        characteristics: sect.characteristics,
    }
    if linkmode != LINK_EXTERNAL {
        h.virtual_address = sect.virtual_address
    }
    h.name[..].copy_from(sect.short_name)
    return binary::write(out, binary::little_endian, h)
}

// PeSection.emit_relocations emits the relocation entries for the sect.
// The actual relocations are emitted by relocfn.
// This updates the corresponding PE section table entry
// with the relocation offset and count.
function (mutable sect: &PeSection).emit_relocations(mutable out: &OutBuf, relocfn: () -> integer) {
    sect.pointer_to_relocations = out.offset() as uint32
    out.write32(0)
    out.write32(0)
    out.write16(0)
    let mutable n = relocfn() + 1
    let cpos = out.offset()
    out.seek_set(sect.pointer_to_relocations as int64)
    out.write32(n as uint32)
    out.seek_set(cpos)
    if n > 0x10000 {
        n = 0x10000
        sect.characteristics |= IMAGE_SCN_LNK_NRELOC_OVFL
    } else {
        sect.pointer_to_relocations += 10
    }
    sect.number_of_relocations = (n - 1) as uint16
}

// PeFile is used to build COFF file.
struct PeFile {
    sections: [&PeSection],
    string_table: PeStringTable,
    text_sect: &PeSection,
    rdata_sect: &PeSection,
    data_sect: &PeSection,
    bss_sect: &PeSection,
    ctors_sect: &PeSection,
    pdata_sect: &PeSection,
    xdata_sect: &PeSection,
    next_sect_offset: uint32,
    next_file_offset: uint32,
    symtab_offset: int64,
    symbol_count: integer,
    data_directory: [pe::DataDirectory; 16],
}

// PeFile.add_section adds section to the COFF file f.
function (mutable f: &PeFile).add_section(name: string, sectsize: integer, filesize: integer) -> &PeSection {
    let mutable sect = &PeSection {
        name: name,
        short_name: name,
        index: f.sections.length() + 1,
        virtual_address: f.next_sect_offset,
        pointer_to_raw_data: f.next_file_offset,
    }
    f.next_sect_offset = rnd((f.next_sect_offset as int64) + (sectsize as int64), pesectalign) as uint32
    if filesize > 0 {
        sect.virtual_size = sectsize as uint32
        sect.size_of_raw_data = rnd(filesize as int64, pefilealign) as uint32
        f.next_file_offset += sect.size_of_raw_data
    } else {
        sect.size_of_raw_data = sectsize as uint32
    }
    f.sections = f.sections.appending(sect)
    return sect
}

// PeFile.add_dwarf_section adds DWARF section to the COFF file f.
// This function is similar to addSection, but DWARF section names are
// longer than 8 characters, so they need to be stored in the string table.
function (mutable f: &PeFile).add_dwarf_section(name: string, size: integer) -> &PeSection {
    if size == 0 {
        exitf("DWARF section %q is empty", name)
    }
    let off = f.string_table.add(name)
    let mutable h = f.add_section(name, size, size)
    h.short_name = fmt::sprintf("/%d", off)
    h.characteristics = IMAGE_SCN_ALIGN_1_BYTES | IMAGE_SCN_MEM_READ | IMAGE_SCN_MEM_DISCARDABLE | IMAGE_SCN_CNT_INITIALIZED_DATA
    return h
}

// PeFile.add_dwarf adds DWARF information to the COFF file f.
function (mutable f: &PeFile).add_dwarf() {
    if *flag_w {
        return
    }
    for sect in segdwarf.sections {
        let h = f.add_dwarf_section(sect.name, sect.length as integer)
        let fileoff = sect.vaddr - segdwarf.vaddr + segdwarf.fileoff
        if h.pointer_to_raw_data as uint64 != fileoff {
            exitf("%s.PointerToRawData = %#x, want %#x", sect.name, h.pointer_to_raw_data, fileoff)
        }
    }
}

// PeFile.add_seh adds SEH information to the COFF file f.
function (f: &PeFile).add_seh(ctxt: &Link) {
    if segpdata.length == 0 {
        return
    }
    let mutable d = pefile.add_section(".pdata", segpdata.length as integer, segpdata.length as integer)
    d.characteristics = IMAGE_SCN_CNT_INITIALIZED_DATA | IMAGE_SCN_MEM_READ
    if ctxt.target.link_mode == LINK_EXTERNAL {
        d.characteristics |= IMAGE_SCN_ALIGN_4_BYTES
    }
    pefile.pdata_sect = d
    d.check_segment(&segpdata)
    pefile.data_directory[pe::IMAGE_DIRECTORY_ENTRY_EXCEPTION].virtual_address = d.virtual_address
    pefile.data_directory[pe::IMAGE_DIRECTORY_ENTRY_EXCEPTION].size = d.virtual_size
    if segxdata.length > 0 {
        d = pefile.add_section(".xdata", segxdata.length as integer, segxdata.length as integer)
        d.characteristics = IMAGE_SCN_CNT_INITIALIZED_DATA | IMAGE_SCN_MEM_READ
        if ctxt.target.link_mode == LINK_EXTERNAL {
            d.characteristics |= IMAGE_SCN_ALIGN_4_BYTES
        }
        pefile.xdata_sect = d
        d.check_segment(&segxdata)
    }
}

// PeFile.add_init_array adds .ctors COFF section to the file f.
function (mutable f: &PeFile).add_init_array(mutable ctxt: &Link) -> &PeSection {
    let mutable size: integer = 0
    let mutable alignment: uint32 = 0
    if pe64 {
        size = 8
        alignment = IMAGE_SCN_ALIGN_8_BYTES
    } else {
        size = 4
        alignment = IMAGE_SCN_ALIGN_4_BYTES
    }
    let mutable sect = f.add_section(".ctors", size, size)
    sect.characteristics = IMAGE_SCN_CNT_INITIALIZED_DATA | IMAGE_SCN_MEM_READ | IMAGE_SCN_MEM_WRITE | alignment
    sect.size_of_raw_data = size as uint32
    ctxt.out.seek_set(sect.pointer_to_raw_data as int64)
    sect.check_offset(ctxt.out.offset())
    let init_entry = ctxt.loader.lookup(*flag_entry_symbol, 0)
    let addr = (ctxt.loader.sym_value(init_entry) as uint64) - ctxt.loader.sym_sect(init_entry).vaddr
    if pe64 {
        ctxt.out.write64(addr)
    } else {
        ctxt.out.write32(addr as uint32)
    }
    return sect
}

// PeFile.emit_relocations emits relocation entries for go.o in external linking.
function (mutable f: &PeFile).emit_relocations(mutable ctxt: &Link) {
    while ctxt.out.offset() & 7 != 0 {
        ctxt.out.write8(0)
    }
    let mutable ldr = ctxt.loader
    let relocsect = function(mutable sect: &sym::Section, mutable syms: [loader::Sym], base: uint64) -> integer {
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
            {
                let mutable ri = 0
                while ri < relocs.count() {
                    let mutable r = relocs.at(ri)
                    let (rr, ok) = extreloc(ctxt, ldr, s, r)
                    if not ok {
                        ri += 1
                        continue
                    }
                    if rr.xsym == 0 {
                        ctxt.errorf(s, "missing xsym in relocation")
                        ri += 1
                        continue
                    }
                    if ldr.sym_dynid(rr.xsym) < 0 {
                        ctxt.errorf(s, "reloc %d to non-coff symbol %s (outer=%s) %d", r.type(), ldr.sym_name(r.sym()), ldr.sym_name(rr.xsym), ldr.sym_type(r.sym()))
                    }
                    if not thearch.p_ereloc1(ctxt.target.arch, ctxt.out, ldr, s, rr, (((ldr.sym_value(s) + (r.reloc.off() as int64)) as uint64) - base) as int64) {
                        ctxt.errorf(s, "unsupported obj reloc %v/%d to %s", r.type(), r.reloc.siz(), ldr.sym_name(r.sym()))
                    }
                    ri += 1
                }
            }
        }
        sect.rellen = (ctxt.out.offset() as uint64) - sect.reloff
        const RELOC_LEN = 4 + 4 + 2
        return (sect.rellen / RELOC_LEN) as integer
    }
    struct Relsect {
        pe_sect: &PeSection,
        seg: &sym::Segment,
        syms: [loader::Sym],
    }
    let mutable sects: [Relsect] = [Relsect { pe_sect: f.text_sect, seg: &segtext, syms: ctxt.textp }, Relsect { pe_sect: f.rdata_sect, seg: &segrodata, syms: ctxt.datap }, Relsect { pe_sect: f.data_sect, seg: &segdata, syms: ctxt.datap }]
    if sehp.pdata.length() != 0 {
        sects = sects.appending(Relsect { pe_sect: f.pdata_sect, seg: &segpdata, syms: sehp.pdata })
    }
    if sehp.xdata.length() != 0 {
        sects = sects.appending(Relsect { pe_sect: f.xdata_sect, seg: &segxdata, syms: sehp.xdata })
    }
    for s in sects {
        s.pe_sect.emit_relocations(ctxt.out, function() -> integer {
            let mutable n: integer = 0
            for sect in s.seg.sections {
                n += relocsect(sect, s.syms, s.seg.vaddr)
            }
            return n
        })
    }
    label 'dwarf_loop:
    let mutable i = 0
    while i < segdwarf.sections.length() {
        let sect = segdwarf.sections[i]
        let mutable si = dwarfp[i]
        if si.sec_sym() != sect.sym or ldr.sym_sect(si.sec_sym()) != sect {
            panic("inconsistency between dwarfp and Segdwarf")
        }
        for pesect in f.sections {
            if sect.name == pesect.name {
                pesect.emit_relocations(ctxt.out, function() -> integer {
                    return relocsect(sect, si.syms, sect.vaddr)
                })
                continue 'dwarf_loop
            }
        }
        errorf("emitRelocations: could not find %q section", sect.name)
        i += 1
    }
    if f.ctors_sect == nil {
        return
    }
    f.ctors_sect.emit_relocations(ctxt.out, function() -> integer {
        let dottext = ldr.lookup(".text", 0)
        ctxt.out.write32(0)
        ctxt.out.write32(ldr.sym_dynid(dottext) as uint32)
        when buildcfg::goarch is {
            "386" => {
                ctxt.out.write16(IMAGE_REL_I386_DIR32)
            }
            "amd64" => {
                ctxt.out.write16(IMAGE_REL_AMD64_ADDR64)
            }
            "arm" => {
                ctxt.out.write16(IMAGE_REL_ARM_ADDR32)
            }
            "arm64" => {
                ctxt.out.write16(IMAGE_REL_ARM64_ADDR64)
            }
            _ => {
                ctxt.errorf(dottext, "unknown architecture for PE: %q\n", buildcfg::goarch)
            }
        }
        return 1
    })
}

// PeFile.write_symbol appends symbol s to file f symbol table.
// It also sets s.Dynid to written symbol number.
function (mutable f: &PeFile).write_symbol(mutable out: &OutBuf, mutable ldr: &loader::Loader, s: loader::Sym, name: string, value: int64, sectidx: integer, typ: uint16, class_val: uint8) {
    if name.length() > 8 {
        out.write32(0)
        out.write32(f.string_table.add(name) as uint32)
    } else {
        out.write_string_n(name, 8)
    }
    out.write32(value as uint32)
    out.write16(sectidx as uint16)
    out.write16(typ)
    out.write8(class_val)
    out.write8(0)
    ldr.set_sym_dynid(s, f.symbol_count as int32)
    f.symbol_count += 1
}

// PeFile.map_to_pe_section searches peFile f for s symbol's location.
// It returns PE section index, and offset within that section.
function (f: &PeFile).map_to_pe_section(mutable ldr: &loader::Loader, s: loader::Sym, linkmode: LinkMode) -> (integer, int64, Error) {
    let sect = ldr.sym_sect(s)
    if sect == nil {
        return (0, 0, fmt::errorf("could not map %s symbol with no section", ldr.sym_name(s)))
    }
    if sect.seg == &segtext {
        return (f.text_sect.index, ((ldr.sym_value(s) as uint64) - segtext.vaddr) as int64, nil)
    }
    if sect.seg == &segrodata {
        return (f.rdata_sect.index, ((ldr.sym_value(s) as uint64) - segrodata.vaddr) as int64, nil)
    }
    if sect.seg != &segdata {
        return (0, 0, fmt::errorf("could not map %s symbol with non .text or .rdata or .data section", ldr.sym_name(s)))
    }
    let v = (ldr.sym_value(s) as uint64) - segdata.vaddr
    if linkmode != LINK_EXTERNAL {
        return (f.data_sect.index, v as int64, nil)
    }
    if ldr.sym_type(s).is_data() {
        return (f.data_sect.index, v as int64, nil)
    }
    if v < segdata.filelen {
        return (f.data_sect.index, v as int64, nil)
    }
    return (f.bss_sect.index, (v - segdata.filelen) as int64, nil)
}

let mutable is_label = ({loader::Sym: boolean})::new()

export function add_pe_label_sym(ldr: &loader::Loader, s: loader::Sym) {
    is_label[s] = true
}

// PeFile.write_symbols writes all COFF symbol table records.
function (mutable f: &PeFile).write_symbols(mutable ctxt: &Link) {
    let mutable ldr = ctxt.loader
    let addsym = function(s: loader::Sym) {
        let t = ldr.sym_type(s)
        if ldr.sym_sect(s) == nil and t != sym::SDYNIMPORT and t != sym::SHOSTOBJ and t != sym::SUNDEFEXT {
            return
        }
        let mutable name = ldr.sym_name(s)
        if ctxt.target.is386() and ctxt.target.is_external() and (t == sym::SHOSTOBJ or t == sym::SUNDEFEXT or ldr.attr_cgo_export(s) or name == "go:buildid" or name == "type:*") {
            name = "_" + name
        }
        name = mangle_abi_name(ctxt, ldr, s, name)
        let mutable pe_sym_type: uint16 = IMAGE_SYM_TYPE_NULL
        when {
            t.is_text() | t == sym::SDYNIMPORT | t == sym::SHOSTOBJ | t == sym::SUNDEFEXT => {
                pe_sym_type = (IMAGE_SYM_DTYPE_FUNCTION << 4) + IMAGE_SYM_TYPE_NULL
            }
        }
        let (sect, value, err) = f.map_to_pe_section(ldr, s, ctxt.target.link_mode)
        if err != nil {
            when t is {
                sym::SDYNIMPORT | sym::SHOSTOBJ | sym::SUNDEFEXT => {
                }
                _ => {
                    ctxt.errorf(s, "addpesym: %v", err)
                }
            }
        }
        let mutable class_val = IMAGE_SYM_CLASS_EXTERNAL
        if ldr.is_file_local(s) or ldr.attr_visibility_hidden(s) or ldr.attr_local(s) or (ldr.is_content_hashed(s) and ldr.sym_type(s).is_text()) {
            class_val = IMAGE_SYM_CLASS_STATIC
        }
        f.write_symbol(ctxt.out, ldr, s, name, value, sect, pe_sym_type, class_val as uint8)
    }
    if ctxt.target.link_mode == LINK_EXTERNAL {
        for pesect in f.sections {
            let s = ldr.lookup_or_create_sym(pesect.name, 0)
            f.write_symbol(ctxt.out, ldr, s, pesect.name, 0, pesect.index, IMAGE_SYM_TYPE_NULL, IMAGE_SYM_CLASS_STATIC)
        }
    }
    let mutable s = ldr.lookup("runtime.text", 0)
    if ldr.sym_type(s).is_text() {
        addsym(s)
    }
    s = ldr.lookup("runtime.etext", 0)
    if ldr.sym_type(s).is_text() {
        addsym(s)
    }
    for s in ctxt.textp {
        addsym(s)
    }
    let should_be_in_symbol_table = function(s: loader::Sym) -> boolean {
        if ldr.attr_not_in_symbol_table(s) {
            return false
        }
        let name = ldr.sym_name(s)
        if name == "" or name[0] == '.' {
            return false
        }
        return true
    }
    {
        let mutable s = 1 as loader::Sym
        while s < ldr.n_sym() as loader::Sym {
            if not ldr.attr_reachable(s) {
                s += 1
                continue
            }
            let t = ldr.sym_type(s)
            if t >= sym::SELFRXSECT and t < sym::S_FIRST_UNALLOCATED {
                if t == sym::STLSBSS {
                    s += 1
                    continue
                }
                if not should_be_in_symbol_table(s) {
                    s += 1
                    continue
                }
                addsym(s)
            }
            when t is {
                sym::SDYNIMPORT | sym::SHOSTOBJ | sym::SUNDEFEXT => {
                    addsym(s)
                }
                _ => {
                    if is_label.length() > 0 and is_label[s] {
                        addsym(s)
                    }
                }
            }
            s += 1
        }
    }
}

// PeFile.write_symbol_table_and_string_table writes out symbol and string tables for peFile f.
function (mutable f: &PeFile).write_symbol_table_and_string_table(mutable ctxt: &Link) {
    f.symtab_offset = ctxt.out.offset()
    if not (*flag_s) or ctxt.target.link_mode == LINK_EXTERNAL {
        f.write_symbols(ctxt)
    }
    let size = f.string_table.size() + 18 * f.symbol_count
    let mutable h: &PeSection = nil
    if ctxt.target.link_mode != LINK_EXTERNAL {
        h = f.add_section(".symtab", size, size)
        h.characteristics = IMAGE_SCN_MEM_READ | IMAGE_SCN_MEM_DISCARDABLE
        h.check_offset(f.symtab_offset)
    }
    f.string_table.write(ctxt.out)
    if ctxt.target.link_mode != LINK_EXTERNAL {
        h.pad(ctxt.out, size as uint32)
    }
}

// PeFile.write_file_header writes COFF file header for peFile f.
function (f: &PeFile).write_file_header(ctxt: &Link) {
    let mutable fh = pe::FileHeader {}
    when ctxt.target.arch.family is {
        sys::AMD64 => {
            fh.machine = pe::IMAGE_FILE_MACHINE_AMD64
        }
        sys::I386 => {
            fh.machine = pe::IMAGE_FILE_MACHINE_I386
        }
        sys::ARM64 => {
            fh.machine = pe::IMAGE_FILE_MACHINE_ARM64
        }
        _ => {
            exitf("unknown PE architecture: %v", ctxt.target.arch.family)
        }
    }
    fh.number_of_sections = f.sections.length() as uint16
    fh.time_date_stamp = 0
    if ctxt.target.link_mode != LINK_EXTERNAL {
        fh.characteristics = pe::IMAGE_FILE_EXECUTABLE_IMAGE
        when ctxt.target.arch.family is {
            sys::AMD64 | sys::I386 => {
                if ctxt.target.build_mode != BUILD_MODE_PIE {
                    fh.characteristics |= pe::IMAGE_FILE_RELOCS_STRIPPED
                }
            }
        }
    }
    if pe64 {
        let mutable oh64 = pe::OptionalHeader64 {}
        fh.size_of_optional_header = binary::size(&oh64) as uint16
        fh.characteristics |= pe::IMAGE_FILE_LARGE_ADDRESS_AWARE
    } else {
        let mutable oh = pe::OptionalHeader32 {}
        fh.size_of_optional_header = binary::size(&oh) as uint16
        fh.characteristics |= pe::IMAGE_FILE_32_BIT_MACHINE
    }
    fh.pointer_to_symbol_table = f.symtab_offset as uint32
    fh.number_of_symbols = f.symbol_count as uint32
    binary::write(ctxt.out, binary::little_endian, &fh)
}

// PeFile.write_optional_header writes COFF optional header for peFile f.
function (f: &PeFile).write_optional_header(ctxt: &Link) {
    let mutable oh = pe::OptionalHeader32 {}
    let mutable oh64 = pe::OptionalHeader64 {}
    if pe64 {
        oh64.magic = 0x20b
    } else {
        oh.magic = 0x10b
        oh.base_of_data = f.data_sect.virtual_address
    }
    oh64.major_linker_version = 3
    oh.major_linker_version = 3
    oh64.minor_linker_version = 0
    oh.minor_linker_version = 0
    oh64.size_of_code = f.text_sect.size_of_raw_data
    oh.size_of_code = f.text_sect.size_of_raw_data
    oh64.size_of_initialized_data = f.data_sect.size_of_raw_data
    oh.size_of_initialized_data = f.data_sect.size_of_raw_data
    oh64.size_of_uninitialized_data = 0
    oh.size_of_uninitialized_data = 0
    if ctxt.target.link_mode != LINK_EXTERNAL {
        oh64.address_of_entry_point = (entryvalue(ctxt) - pebase) as uint32
        oh.address_of_entry_point = (entryvalue(ctxt) - pebase) as uint32
    }
    oh64.base_of_code = f.text_sect.virtual_address
    oh.base_of_code = f.text_sect.virtual_address
    oh64.image_base = pebase as uint64
    oh.image_base = pebase as uint32
    oh64.section_alignment = pesectalign as uint32
    oh.section_alignment = pesectalign as uint32
    oh64.file_alignment = pefilealign as uint32
    oh.file_alignment = pefilealign as uint32
    oh64.major_operating_system_version = PE_MINIMUM_TARGET_MAJOR_VERSION
    oh.major_operating_system_version = PE_MINIMUM_TARGET_MAJOR_VERSION
    oh64.minor_operating_system_version = PE_MINIMUM_TARGET_MINOR_VERSION
    oh.minor_operating_system_version = PE_MINIMUM_TARGET_MINOR_VERSION
    oh64.major_image_version = 1
    oh.major_image_version = 1
    oh64.minor_image_version = 0
    oh.minor_image_version = 0
    oh64.major_subsystem_version = PE_MINIMUM_TARGET_MAJOR_VERSION
    oh.major_subsystem_version = PE_MINIMUM_TARGET_MAJOR_VERSION
    oh64.minor_subsystem_version = PE_MINIMUM_TARGET_MINOR_VERSION
    oh.minor_subsystem_version = PE_MINIMUM_TARGET_MINOR_VERSION
    oh64.size_of_image = f.next_sect_offset
    oh.size_of_image = f.next_sect_offset
    oh64.size_of_headers = pefileheadr as uint32
    oh.size_of_headers = pefileheadr as uint32
    if windowsgui {
        oh64.subsystem = pe::IMAGE_SUBSYSTEM_WINDOWS_GUI
        oh.subsystem = pe::IMAGE_SUBSYSTEM_WINDOWS_GUI
    } else {
        oh64.subsystem = pe::IMAGE_SUBSYSTEM_WINDOWS_CUI
        oh.subsystem = pe::IMAGE_SUBSYSTEM_WINDOWS_CUI
    }
    oh64.dll_characteristics |= pe::IMAGE_DLLCHARACTERISTICS_TERMINAL_SERVER_AWARE
    oh.dll_characteristics |= pe::IMAGE_DLLCHARACTERISTICS_TERMINAL_SERVER_AWARE
    oh64.dll_characteristics |= pe::IMAGE_DLLCHARACTERISTICS_NX_COMPAT
    oh.dll_characteristics |= pe::IMAGE_DLLCHARACTERISTICS_NX_COMPAT
    if need_pe_base_reloc(ctxt) {
        oh64.dll_characteristics |= pe::IMAGE_DLLCHARACTERISTICS_DYNAMIC_BASE
        oh.dll_characteristics |= pe::IMAGE_DLLCHARACTERISTICS_DYNAMIC_BASE
    }
    if ctxt.target.build_mode == BUILD_MODE_PIE {
        oh64.dll_characteristics |= pe::IMAGE_DLLCHARACTERISTICS_HIGH_ENTROPY_VA
    }
    oh64.size_of_stack_reserve = 0x00200000
    if not iscgo {
        oh64.size_of_stack_commit = 0x00001000
    } else {
        oh64.size_of_stack_commit = 0x00200000 - 0x2000
    }
    oh.size_of_stack_reserve = 0x00100000
    if not iscgo {
        oh.size_of_stack_commit = 0x00001000
    } else {
        oh.size_of_stack_commit = 0x00100000 - 0x2000
    }
    oh64.size_of_heap_reserve = 0x00100000
    oh.size_of_heap_reserve = 0x00100000
    oh64.size_of_heap_commit = 0x00001000
    oh.size_of_heap_commit = 0x00001000
    oh64.number_of_rva_and_sizes = 16
    oh.number_of_rva_and_sizes = 16
    if pe64 {
        oh64.data_directory = f.data_directory
    } else {
        oh.data_directory = f.data_directory
    }
    if pe64 {
        binary::write(ctxt.out, binary::little_endian, &oh64)
    } else {
        binary::write(ctxt.out, binary::little_endian, &oh)
    }
}

let mutable pefile = PeFile {}

export function peinit(mutable ctxt: &Link) {
    let mutable l: integer = 0
    if ctxt.target.arch.ptr_size == 8 {
        pe64 = true
        let mutable oh64 = pe::OptionalHeader64 {}
        l = binary::size(&oh64)
    } else {
        let mutable oh = pe::OptionalHeader32 {}
        l = binary::size(&oh)
    }
    if ctxt.target.link_mode == LINK_EXTERNAL {
        pesectalign = 32
        pefilealign = 0
        pebase = 0
    } else {
        if pe64 {
            pebase = 0x140000000
        } else {
            pebase = 0x400000
        }
    }
    let mutable sh: [pe::SectionHeader32; 16] = ([pe::SectionHeader32; 16])::zero()
    let mutable fh = pe::FileHeader {}
    pefileheadr = rnd((dosstub.length() + binary::size(&fh) + l + binary::size(&sh)) as int64, pefilealign) as int32
    if ctxt.target.link_mode != LINK_EXTERNAL {
        pesectheadr = rnd(pefileheadr as int64, pesectalign) as int32
    } else {
        pesectheadr = 0
    }
    pefile.next_sect_offset = pesectheadr as uint32
    pefile.next_file_offset = pefileheadr as uint32
    if ctxt.target.link_mode == LINK_INTERNAL {
        for name in ["__image_base__", "_image_base__"] {
            let mutable sb = ctxt.loader.create_sym_for_update(name, 0)
            sb.set_type(sym::SDATA)
            sb.set_value(pebase)
            ctxt.loader.set_attr_special(sb.sym(), true)
            ctxt.loader.set_attr_local(sb.sym(), true)
        }
        let mutable sb = ctxt.loader.create_sym_for_update("_load_config_used", 0)
        sb.set_type(sym::SRODATA)
        sb.set_align(ctxt.target.arch.ptr_size as int32)
        let mutable buf = bytes::Buffer {}
        if pe64 {
            let mutable lc = IMAGE_LOAD_CONFIG_DIRECTORY64 { size: binary::size(&IMAGE_LOAD_CONFIG_DIRECTORY64 {}) as uint32, guard_flags: IMAGE_GUARD_SECURITY_COOKIE_UNUSED }
            binary::write(&buf, binary::little_endian, &lc)
        } else {
            let mutable lc = IMAGE_LOAD_CONFIG_DIRECTORY32 { size: binary::size(&IMAGE_LOAD_CONFIG_DIRECTORY32 {}) as uint32, guard_flags: IMAGE_GUARD_SECURITY_COOKIE_UNUSED }
            binary::write(&buf, binary::little_endian, &lc)
        }
        sb.set_data(buf.bytes())
        sb.set_size(buf.len() as int64)
        ctxt.loader.set_attr_reachable(sb.sym(), true)
    }
    headr = pefileheadr
    if *flag_round == -1 {
        *flag_round = pesectalign
    }
    if *flag_text_addr == -1 {
        *flag_text_addr = rnd(pebase, *flag_round) + (pesectheadr as int64)
    }
}

function pewrite(mutable ctxt: &Link) {
    ctxt.out.seek_set(0)
    if ctxt.target.link_mode != LINK_EXTERNAL {
        ctxt.out.write(dosstub)
        ctxt.out.write_string_n("PE", 4)
    }
    pefile.write_file_header(ctxt)
    pefile.write_optional_header(ctxt)
    for sect in pefile.sections {
        sect.write(ctxt.out, ctxt.target.link_mode)
    }
}

function strput(mutable out: &OutBuf, s: string) {
    out.write_string(s)
    out.write8(0)
    if (s.length() + 1) % 2 != 0 {
        out.write8(0)
    }
}

function initdynimport(mutable ctxt: &Link) -> &Dll {
    let mutable ldr = ctxt.loader
    let mutable d: &Dll = nil
    dr = nil
    let mutable m: &Imp = nil
    {
        let mutable s = 1 as loader::Sym
        while s < ldr.n_sym() as loader::Sym {
            if not ldr.attr_reachable(s) or ldr.sym_type(s) != sym::SDYNIMPORT {
                s += 1
                continue
            }
            let dynlib = ldr.sym_dynimplib(s)
            {
                d = dr
                while d != nil {
                    if d.name == dynlib {
                        m = &Imp {}
                        break
                    }
                    d = d.next
                }
            }
            if d == nil {
                d = &Dll {}
                d.name = dynlib
                d.next = dr
                dr = d
                m = &Imp {}
            }
            m.argsize = -1
            let ext_name = ldr.sym_extname(s)
            {
                let i = strings::index_byte(ext_name, '%')
                if i >= 0 {
                    let mutable err: Error = nil
                    (m.argsize, err) = strconv::atoi(ext_name[i + 1..])
                    if err != nil {
                        ctxt.errorf(s, "failed to parse stdcall decoration: %v", err)
                    }
                    m.argsize *= ctxt.target.arch.ptr_size
                    ldr.set_sym_extname(s, ext_name[..<i])
                }
            }
            m.s = s
            m.next = d.ms
            d.ms = m
            s += 1
        }
    }
    if ctxt.target.is_external() {
        {
            let mutable d = dr
            while d != nil {
                {
                    m = d.ms
                    while m != nil {
                        let mutable sb = ldr.make_symbol_updater(m.s)
                        sb.set_type(sym::SDATA)
                        sb.ext_sym_payload.grow(ctxt.target.arch.ptr_size as int64)
                        let mutable dyn_name = sb.extname()
                        if ctxt.target.is386() and m.argsize >= 0 {
                            dyn_name += fmt::sprintf("@%d", m.argsize)
                        }
                        let mutable dyn_sym = ldr.create_sym_for_update(dyn_name, 0)
                        dyn_sym.set_type(sym::SHOSTOBJ)
                        let (mutable r, _) = sb.add_rel(objabi::R_ADDR)
                        r.set_sym(dyn_sym.sym())
                        r.reloc.set_siz(ctxt.target.arch.ptr_size as uint8)
                        m = m.next
                    }
                }
                d = d.next
            }
        }
    } else {
        let mutable dynamic = ldr.create_sym_for_update(".windynamic", 0)
        dynamic.set_type(sym::SWINDOWS)
        {
            let mutable d = dr
            while d != nil {
                {
                    m = d.ms
                    while m != nil {
                        let mutable sb = ldr.make_symbol_updater(m.s)
                        sb.set_type(sym::SWINDOWS)
                        sb.set_value(dynamic.size())
                        dynamic.set_size(dynamic.size() + (ctxt.target.arch.ptr_size as int64))
                        dynamic.add_interior_sym(m.s)
                        m = m.next
                    }
                }
                dynamic.set_size(dynamic.size() + (ctxt.target.arch.ptr_size as int64))
                d = d.next
            }
        }
    }
    return dr
}

// peimporteddlls returns the gcc command line argument to link all imported
// DLLs.
function peimporteddlls() -> [string] {
    let mutable dlls: [string] = nil
    {
        let mutable d = dr
        while d != nil {
            if strings::contains_any(d.name, "/\\:") or strings::contains(d.name, "..") or strings::has_prefix(d.name, "-") or strings::has_prefix(d.name, "@") {
                errorf("invalid imported DLL name %q", d.name)
                d = d.next
                continue
            }
            dlls = dlls.appending("-l" + strings::trim_suffix(d.name, ".dll"))
            d = d.next
        }
    }
    return dlls
}

function addimports(mutable ctxt: &Link, datsect: &PeSection) {
    let mutable ldr = ctxt.loader
    let startoff = ctxt.out.offset()
    let dynamic = ldr.lookup_or_create_sym(".windynamic", 0)
    let mutable n = 0 as uint64
    {
        let mutable d = dr
        while d != nil {
            n += 1
            d = d.next
        }
    }
    ctxt.out.seek_set(startoff + (binary::size(&IMAGE_IMPORT_DESCRIPTOR {}) as int64) * ((n + 1) as int64))
    {
        let mutable d = dr
        while d != nil {
            d.nameoff = (ctxt.out.offset() as uint64) - (startoff as uint64)
            strput(ctxt.out, d.name)
            d = d.next
        }
    }
    {
        let mutable d = dr
        while d != nil {
            {
                let mutable m = d.ms
                while m != nil {
                    m.off = (pefile.next_sect_offset as uint64) + (ctxt.out.offset() as uint64) - (startoff as uint64)
                    ctxt.out.write16(0)
                    strput(ctxt.out, ldr.sym_extname(m.s))
                    m = m.next
                }
            }
            d = d.next
        }
    }
    let oftbase = (ctxt.out.offset() as uint64) - (startoff as uint64)
    n = ctxt.out.offset() as uint64
    {
        let mutable d = dr
        while d != nil {
            d.thunkoff = (ctxt.out.offset() as uint64) - n
            {
                let mutable m = d.ms
                while m != nil {
                    if pe64 {
                        ctxt.out.write64(m.off)
                    } else {
                        ctxt.out.write32(m.off as uint32)
                    }
                    m = m.next
                }
            }
            if pe64 {
                ctxt.out.write64(0)
            } else {
                ctxt.out.write32(0)
            }
            d = d.next
        }
    }
    n = (ctxt.out.offset() as uint64) - (startoff as uint64)
    let mutable isect = pefile.add_section(".idata", n as integer, n as integer)
    isect.characteristics = IMAGE_SCN_CNT_INITIALIZED_DATA | IMAGE_SCN_MEM_READ | IMAGE_SCN_MEM_WRITE
    isect.check_offset(startoff)
    isect.pad(ctxt.out, n as uint32)
    let endoff = ctxt.out.offset()
    let ftbase = (ldr.sym_value(dynamic) as uint64) - (datsect.virtual_address as uint64) - (pebase as uint64)
    ctxt.out.seek_set(((datsect.pointer_to_raw_data as uint64) + ftbase) as int64)
    {
        let mutable d = dr
        while d != nil {
            {
                let mutable m = d.ms
                while m != nil {
                    if pe64 {
                        ctxt.out.write64(m.off)
                    } else {
                        ctxt.out.write32(m.off as uint32)
                    }
                    m = m.next
                }
            }
            if pe64 {
                ctxt.out.write64(0)
            } else {
                ctxt.out.write32(0)
            }
            d = d.next
        }
    }
    let mutable out = ctxt.out
    out.seek_set(startoff)
    {
        let mutable d = dr
        while d != nil {
            out.write32(((isect.virtual_address as uint64) + oftbase + d.thunkoff) as uint32)
            out.write32(0)
            out.write32(0)
            out.write32(((isect.virtual_address as uint64) + d.nameoff) as uint32)
            out.write32(((datsect.virtual_address as uint64) + ftbase + d.thunkoff) as uint32)
            d = d.next
        }
    }
    out.write32(0)
    out.write32(0)
    out.write32(0)
    out.write32(0)
    out.write32(0)
    pefile.data_directory[pe::IMAGE_DIRECTORY_ENTRY_IMPORT].virtual_address = isect.virtual_address
    pefile.data_directory[pe::IMAGE_DIRECTORY_ENTRY_IMPORT].size = isect.virtual_size
    pefile.data_directory[pe::IMAGE_DIRECTORY_ENTRY_IAT].virtual_address = (ldr.sym_value(dynamic) - pebase) as uint32
    pefile.data_directory[pe::IMAGE_DIRECTORY_ENTRY_IAT].size = ldr.sym_size(dynamic) as uint32
    out.seek_set(endoff)
}

function initdynexport(mutable ctxt: &Link) {
    let mutable ldr = ctxt.loader
    {
        let mutable s = 1 as loader::Sym
        while s < ldr.n_sym() as loader::Sym {
            if not ldr.attr_reachable(s) or not ldr.attr_cgo_export_dynamic(s) {
                s += 1
                continue
            }
            if dexport.length() >= math::MAX_UINT16 {
                ctxt.errorf(s, "pe dynexport table is full")
                errorexit()
            }
            dexport = dexport.appending(s)
            s += 1
        }
    }
    sort::slice(dexport, function(i: integer, j: integer) -> boolean {
        return ldr.sym_extname(dexport[i]) < ldr.sym_extname(dexport[j])
    })
}

function addexports(mutable ctxt: &Link) {
    let mutable ldr = ctxt.loader
    let mutable e = IMAGE_EXPORT_DIRECTORY {}
    let nexport = dexport.length()
    let mutable size = binary::size(&e) + 10 * nexport + (*flag_outfile).length() + 1
    for s in dexport {
        size += ldr.sym_extname(s).length() + 1
    }
    if nexport == 0 {
        return
    }
    let mutable sect = pefile.add_section(".edata", size, size)
    sect.characteristics = IMAGE_SCN_CNT_INITIALIZED_DATA | IMAGE_SCN_MEM_READ
    sect.check_offset(ctxt.out.offset())
    let va = sect.virtual_address as integer
    pefile.data_directory[pe::IMAGE_DIRECTORY_ENTRY_EXPORT].virtual_address = va as uint32
    pefile.data_directory[pe::IMAGE_DIRECTORY_ENTRY_EXPORT].size = sect.virtual_size
    let va_name = va + binary::size(&e) + nexport * 4
    let va_addr = va + binary::size(&e)
    let va_na = va + binary::size(&e) + nexport * 8
    e.characteristics = 0
    e.major_version = 0
    e.minor_version = 0
    e.number_of_functions = nexport as uint32
    e.number_of_names = nexport as uint32
    e.name = ((va + binary::size(&e)) as uint32) + (nexport as uint32) * 10
    e.base = 1
    e.address_of_functions = va_addr as uint32
    e.address_of_names = va_name as uint32
    e.address_of_name_ordinals = va_na as uint32
    let mutable out = ctxt.out
    binary::write(out, binary::little_endian, &e)
    for s in dexport {
        out.write32((ldr.sym_value(s) - pebase) as uint32)
    }
    let mutable v = (e.name + ((*flag_outfile).length() as uint32) + 1) as integer
    for s in dexport {
        out.write32(v as uint32)
        v += ldr.sym_extname(s).length() + 1
    }
    {
        let mutable i = 0
        while i < nexport {
            out.write16(i as uint16)
            i += 1
        }
    }
    out.write_string_n(*flag_outfile, (*flag_outfile).length() + 1)
    for s in dexport {
        let name = ldr.sym_extname(s)
        out.write_string_n(name, name.length() + 1)
    }
    sect.pad(out, size as uint32)
}

// PeBaseRelocEntry represents a single relocation entry.
struct PeBaseRelocEntry {
    type_off: uint16,
}

// PeBaseRelocBlock represents a Base Relocation Block. A block
// is a collection of relocation entries in a page, where each
// entry describes a single relocation.
// The block page RVA (Relative Virtual Address) is the index
// into peBaseRelocTable.blocks.
struct PeBaseRelocBlock {
    entries: [PeBaseRelocEntry],
}

// PePages is a type used to store the list of pages for which there
// are base relocation blocks. This is defined as a type so that
// it can be sorted.
type PePages = [uint32]

// A PE base relocation table is a list of blocks, where each block
// contains relocation information for a single page. The blocks
// must be emitted in order of page virtual address.
// See https://docs.microsoft.com/en-us/windows/desktop/debug/pe-format#the-reloc-section-image-only
struct PeBaseRelocTable {
    blocks: {uint32: PeBaseRelocBlock},
    pages: PePages,
}

function (mutable rt: &PeBaseRelocTable).init(ctxt: &Link) {
    rt.blocks = ({uint32: PeBaseRelocBlock})::new()
}

function (mutable rt: &PeBaseRelocTable).addentry(mutable ldr: &loader::Loader, s: loader::Sym, mutable r: &loader::Reloc) {
    // PAGE_SIZE is the size in bytes of a page
    // described by a base relocation block.
    const PAGE_SIZE = 0x1000
    const PAGE_MASK = PAGE_SIZE - 1
    let addr = ldr.sym_value(s) + (r.reloc.off() as int64) - pebase
    let page = (addr & ~PAGE_MASK) as uint32
    let off = (addr & PAGE_MASK) as uint32
    let (mutable b, ok) = rt.blocks[page]
    if not ok {
        rt.pages = rt.pages.appending(page)
    }
    let mutable e = PeBaseRelocEntry { type_off: (off & 0xFFF) as uint16 }
    when r.reloc.siz() is {
        4 => {
            e.type_off |= (IMAGE_REL_BASED_HIGHLOW << 12) as uint16
        }
        8 => {
            e.type_off |= (IMAGE_REL_BASED_DIR64 << 12) as uint16
        }
        _ => {
            exitf("unsupported relocation size %d\n", r.reloc.siz)
        }
    }
    b.entries = b.entries.appending(e)
    rt.blocks[page] = b
}

function (rt: &PeBaseRelocTable).write(ctxt: &Link) {
    let mutable out = ctxt.out
    slices::sort(rt.pages)
    if out.offset() & 3 != 0 {
        errorf("internal error, start of .reloc not 32-bit aligned")
    }
    for p in rt.pages {
        let mutable b = rt.blocks[p]
        if b.entries.length() & 1 != 0 {
            b.entries = b.entries.appending(PeBaseRelocEntry {})
        }
        const SIZE_OF_P_EBASE_RELOC_BLOCK = 8
        let block_size = (SIZE_OF_P_EBASE_RELOC_BLOCK + b.entries.length() * 2) as uint32
        out.write32(p)
        out.write32(block_size)
        for e in b.entries {
            out.write16(e.type_off)
        }
    }
}

function add_pe_base_reloc_sym(mutable ldr: &loader::Loader, s: loader::Sym, mutable rt: &PeBaseRelocTable) {
    let mutable relocs = ldr.relocs(s)
    {
        let mutable ri = 0
        while ri < relocs.count() {
            let mutable r = relocs.at(ri)
            if r.type() >= objabi::ELF_RELOC_OFFSET {
                ri += 1
                continue
            }
            if r.reloc.siz() == 0 {
                ri += 1
                continue
            }
            let rs = r.sym()
            if rs == 0 {
                ri += 1
                continue
            }
            if not ldr.attr_reachable(s) {
                ri += 1
                continue
            }
            when r.type() is {
                objabi::R_ADDR => {
                    rt.addentry(ldr, s, &r)
                }
                _ => {
                }
            }
            ri += 1
        }
    }
}

function need_pe_base_reloc(ctxt: &Link) -> boolean {
    if (ctxt.target.arch.family == sys::I386 or ctxt.target.arch.family == sys::AMD64) and ctxt.target.build_mode != BUILD_MODE_PIE {
        return false
    }
    return true
}

function add_pe_base_reloc(mutable ctxt: &Link) {
    if not need_pe_base_reloc(ctxt) {
        return
    }
    let mutable rt = PeBaseRelocTable {}
    rt.init(ctxt)
    let ldr = ctxt.loader
    for s in ctxt.textp {
        add_pe_base_reloc_sym(ldr, s, &rt)
    }
    for s in ctxt.datap {
        add_pe_base_reloc_sym(ldr, s, &rt)
    }
    let startoff = ctxt.out.offset()
    rt.write(ctxt)
    let size = ctxt.out.offset() - startoff
    let mutable rsect = pefile.add_section(".reloc", size as integer, size as integer)
    rsect.characteristics = IMAGE_SCN_CNT_INITIALIZED_DATA | IMAGE_SCN_MEM_READ | IMAGE_SCN_MEM_DISCARDABLE
    rsect.check_offset(startoff)
    rsect.pad(ctxt.out, size as uint32)
    pefile.data_directory[pe::IMAGE_DIRECTORY_ENTRY_BASERELOC].virtual_address = rsect.virtual_address
    pefile.data_directory[pe::IMAGE_DIRECTORY_ENTRY_BASERELOC].size = rsect.virtual_size
}

function (ctxt: &Link).dope() {
    initdynimport(ctxt)
    initdynexport(ctxt)
}

function setpersrc(ctxt: &Link, syms: [loader::Sym]) {
    if rsrcsyms.length() != 0 {
        errorf("too many .rsrc sections")
    }
    rsrcsyms = syms
}

function addpersrc(mutable ctxt: &Link) {
    if rsrcsyms.length() == 0 {
        return
    }
    let mutable size: int64 = 0
    for rsrcsym in rsrcsyms {
        size += ctxt.loader.sym_size(rsrcsym)
    }
    let mutable h = pefile.add_section(".rsrc", size as integer, size as integer)
    h.characteristics = IMAGE_SCN_MEM_READ | IMAGE_SCN_CNT_INITIALIZED_DATA
    h.check_offset(ctxt.out.offset())
    for rsrcsym in rsrcsyms {
        let split_resources = strings::contains(ctxt.loader.sym_name(rsrcsym), ".rsrc$")
        let mutable relocs = ctxt.loader.relocs(rsrcsym)
        let data = ctxt.loader.data(rsrcsym)
        {
            let mutable ri = 0
            while ri < relocs.count() {
                let mutable r = relocs.at(ri)
                let p = data[r.reloc.off()..]
                let mutable val = ((h.virtual_address as int64) + r.reloc.add()) as uint32
                if split_resources {
                    val += data.length() as uint32
                }
                binary::little_endian.put_uint32(p, val)
                ri += 1
            }
        }
        ctxt.out.write(data)
    }
    h.pad(ctxt.out, size as uint32)
    pefile.data_directory[pe::IMAGE_DIRECTORY_ENTRY_RESOURCE].virtual_address = h.virtual_address
    pefile.data_directory[pe::IMAGE_DIRECTORY_ENTRY_RESOURCE].size = h.virtual_size
}

function asmb_pe(mutable ctxt: &Link) {
    let mutable t = pefile.add_section(".text", segtext.length as integer, segtext.length as integer)
    t.characteristics = IMAGE_SCN_CNT_CODE | IMAGE_SCN_MEM_EXECUTE | IMAGE_SCN_MEM_READ
    if ctxt.target.link_mode == LINK_EXTERNAL {
        t.characteristics |= IMAGE_SCN_ALIGN_32_BYTES
    }
    t.check_segment(&segtext)
    pefile.text_sect = t
    let mutable ro = pefile.add_section(".rdata", segrodata.length as integer, segrodata.length as integer)
    ro.characteristics = IMAGE_SCN_CNT_INITIALIZED_DATA | IMAGE_SCN_MEM_READ
    if ctxt.target.link_mode == LINK_EXTERNAL {
        ro.characteristics |= IMAGE_SCN_ALIGN_32_BYTES
    }
    ro.check_segment(&segrodata)
    pefile.rdata_sect = ro
    let s = ctxt.loader.lookup("_load_config_used", 0)
    if s != 0 {
        pefile.data_directory[pe::IMAGE_DIRECTORY_ENTRY_LOAD_CONFIG].virtual_address = (ctxt.loader.sym_value(s) - pebase) as uint32
        pefile.data_directory[pe::IMAGE_DIRECTORY_ENTRY_LOAD_CONFIG].size = ctxt.loader.sym_size(s) as uint32
    }
    let mutable d: &PeSection = nil
    if ctxt.target.link_mode != LINK_EXTERNAL {
        d = pefile.add_section(".data", segdata.length as integer, segdata.filelen as integer)
        d.characteristics = IMAGE_SCN_CNT_INITIALIZED_DATA | IMAGE_SCN_MEM_READ | IMAGE_SCN_MEM_WRITE
        d.check_segment(&segdata)
        pefile.data_sect = d
    } else {
        d = pefile.add_section(".data", segdata.filelen as integer, segdata.filelen as integer)
        d.characteristics = IMAGE_SCN_CNT_INITIALIZED_DATA | IMAGE_SCN_MEM_READ | IMAGE_SCN_MEM_WRITE | IMAGE_SCN_ALIGN_32_BYTES
        d.check_segment(&segdata)
        pefile.data_sect = d
        let mutable b = pefile.add_section(".bss", (segdata.length - segdata.filelen) as integer, 0)
        b.characteristics = IMAGE_SCN_CNT_UNINITIALIZED_DATA | IMAGE_SCN_MEM_READ | IMAGE_SCN_MEM_WRITE | IMAGE_SCN_ALIGN_32_BYTES
        b.pointer_to_raw_data = 0
        pefile.bss_sect = b
    }
    pefile.add_seh(ctxt)
    pefile.add_dwarf()
    if ctxt.target.link_mode == LINK_EXTERNAL {
        pefile.ctors_sect = pefile.add_init_array(ctxt)
    }
    ctxt.out.seek_set(pefile.next_file_offset as int64)
    if ctxt.target.link_mode != LINK_EXTERNAL {
        addimports(ctxt, d)
        addexports(ctxt)
        add_pe_base_reloc(ctxt)
    }
    pefile.write_symbol_table_and_string_table(ctxt)
    addpersrc(ctxt)
    if ctxt.target.link_mode == LINK_EXTERNAL {
        pefile.emit_relocations(ctxt)
    }
    pewrite(ctxt)
}

// pe_create_export_file creates a file with exported symbols for Windows .def files.
// ld will export all symbols, even those not marked for export, unless a .def file is provided.
function pe_create_export_file(ctxt: &Link, lib_name: string) -> string {
    let mutable fname: string = ""
    fname = filepath::join(*flag_tmpdir, "export_file.def")
    let mutable buf = bytes::Buffer {}
    if ctxt.target.build_mode == BUILD_MODE_C_SHARED {
        fmt::fprintf(&buf, "LIBRARY %q\n", lib_name)
    }
    buf.write_string("EXPORTS\n")
    let mutable ldr = ctxt.loader
    let mutable exports: [string] = nil
    for s in ldr.for_all_cgo_export_static() {
        let extname = ldr.sym_extname(s)
        if not strings::has_prefix(extname, "_cgoexp_") {
            continue
        }
        if ldr.is_file_local(s) {
            continue
        }
        let name = strings::split_n(extname, "_", 4)[3]
        exports = exports.appending(name)
    }
    if exports.length() == 0 {
        exports = exports.appending("_cgo_stub_export")
    }
    sort::strings(exports)
    buf.write_string(strings::join(exports, "\n"))
    let err = os::write_file(fname, buf.bytes(), 0o666)
    if err != nil {
        errorf("WriteFile %s failed: %v", fname, err)
    }
    return fname
}
