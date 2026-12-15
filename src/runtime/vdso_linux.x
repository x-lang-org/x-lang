// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build linux && (386 || amd64 || arm || arm64 || loong64 || mips64 || mips64le || ppc64 || ppc64le || riscv64 || s390x)

// X 0.0.1 — src/runtime/vdso_linux.x
module runtime

import unsafe

const AT_SYSINFO_EHDR = 33

const PT_LOAD = 1

const PT_DYNAMIC = 2

const DT_NULL = 0

const DT_HASH = 4

const DT_STRTAB = 5

const DT_SYMTAB = 6

const DT_GNU_HASH = 0x6ffffef5

const DT_VERSYM = 0x6ffffff0

const DT_VERDEF = 0x6ffffffc

const VER_FLG_BASE = 0x1

const SHN_UNDEF = 0

const SHT_DYNSYM = 11

const STT_FUNC = 2

const STT_NOTYPE = 0

const STB_GLOBAL = 1

const STB_WEAK = 2

const EI_NIDENT = 16

// Maximum indices for the array types used when traversing the vDSO ELF structures.
// Computed from architecture-specific max provided by vdso_linux_*.go
const VDSO_SYM_TAB_SIZE = VDSO_ARRAY_MAX / unsafe::sizeof(ElfSym {})

const VDSO_DYN_SIZE = VDSO_ARRAY_MAX / unsafe::sizeof(ElfDyn {})

const VDSO_SYM_STRINGS_SIZE = VDSO_ARRAY_MAX

const VDSO_VER_SYM_SIZE = VDSO_ARRAY_MAX / 2

const VDSO_HASH_SIZE = VDSO_ARRAY_MAX / 4

// VDSO_BLOOM_SIZE_SCALE is a scaling factor for gnuhash tables which are uint32 indexed,
// but contain uintptrs
const VDSO_BLOOM_SIZE_SCALE = unsafe::sizeof(0 as uintptr) / 4

//x:linkname elf_st_bind runtime._ELF_ST_BIND
// How to extract and insert information held in the st_info field.
function elf_st_bind(val: byte) -> byte {
    return val >> 4
}

//x:linkname elf_st_type runtime._ELF_ST_TYPE
function elf_st_type(val: byte) -> byte {
    return val & 0xf
}

struct VdsoSymbolKey {
    name_field: string,
    sym_hash_field: uint32,
    gnu_hash_field: uint32,
    ptr: &uintptr,
}

struct VdsoVersionKey {
    version: string,
    ver_hash: uint32,
}

struct VdsoInfo {
    valid: boolean,
    load_addr: uintptr,
    load_offset: uintptr,
    symtab: &[ElfSym; VDSO_SYM_TAB_SIZE],
    symstrings: &[byte; VDSO_SYM_STRINGS_SIZE],
    chain: [uint32],
    bucket: [uint32],
    sym_off: uint32,
    is_gnu_hash: boolean,
    versym: &[uint16; VDSO_VER_SYM_SIZE],
    verdef: &ElfVerdef,
}

//x:linkname vdso_load_start runtime.vdsoLoadStart
let mutable vdso_load_start: uintptr

//x:linkname vdso_load_end runtime.vdsoLoadEnd
let mutable vdso_load_end: uintptr

//x:linkname vdso_init_from_sysinfo_ehdr runtime.vdsoInitFromSysinfoEhdr
function vdso_init_from_sysinfo_ehdr(mutable info: &VdsoInfo, hdr: &ElfEhdr) {
    info.valid = false
    info.load_addr = hdr as unsafe::Pointer as uintptr
    let pt = (info.load_addr + (hdr.e_phoff as uintptr)) as unsafe::Pointer
    let mutable found_vaddr: boolean = false
    let mutable dyn: &[ElfDyn; VDSO_DYN_SIZE] = nil
    {
        let mutable i = 0 as uint16
        while i < hdr.e_phnum {
            let pt = add(pt, (i as uintptr) * unsafe::sizeof(ElfPhdr {})) as &ElfPhdr
            when pt.p_type is {
                PT_LOAD => {
                    if not found_vaddr {
                        found_vaddr = true
                        info.load_offset = info.load_addr + ((pt.p_offset - pt.p_vaddr) as uintptr)
                        vdso_load_start = info.load_offset
                        vdso_load_end = info.load_offset + (pt.p_memsz as uintptr)
                    }
                }
                PT_DYNAMIC => {
                    dyn = (info.load_addr + (pt.p_offset as uintptr)) as unsafe::Pointer as &[ElfDyn; VDSO_DYN_SIZE]
                }
            }
            i += 1
        }
    }
    if not found_vaddr or dyn == nil {
        return
    }
    let mutable hash: &[uint32; VDSO_HASH_SIZE] = nil
    let mutable gnuhash: &[uint32; VDSO_HASH_SIZE] = nil
    info.symstrings = nil
    info.symtab = nil
    info.versym = nil
    info.verdef = nil
    {
        let mutable i = 0
        while dyn[i].d_tag != DT_NULL {
            let dt = &dyn[i]
            let p = info.load_offset + (dt.d_val as uintptr)
            when dt.d_tag is {
                DT_STRTAB => {
                    info.symstrings = p as unsafe::Pointer as &[byte; VDSO_SYM_STRINGS_SIZE]
                }
                DT_SYMTAB => {
                    info.symtab = p as unsafe::Pointer as &[ElfSym; VDSO_SYM_TAB_SIZE]
                }
                DT_HASH => {
                    hash = p as unsafe::Pointer as &[uint32; VDSO_HASH_SIZE]
                }
                DT_GNU_HASH => {
                    gnuhash = p as unsafe::Pointer as &[uint32; VDSO_HASH_SIZE]
                }
                DT_VERSYM => {
                    info.versym = p as unsafe::Pointer as &[uint16; VDSO_VER_SYM_SIZE]
                }
                DT_VERDEF => {
                    info.verdef = p as unsafe::Pointer as &ElfVerdef
                }
            }
            i += 1
        }
    }
    if info.symstrings == nil or info.symtab == nil or (hash == nil and gnuhash == nil) {
        return
    }
    if info.verdef == nil {
        info.versym = nil
    }
    if gnuhash != nil {
        let nbucket = gnuhash[0]
        info.sym_off = gnuhash[1]
        let bloom_size = gnuhash[2]
        info.bucket = gnuhash[4 + bloom_size * (VDSO_BLOOM_SIZE_SCALE as uint32)..][..<nbucket]
        info.chain = gnuhash[4 + bloom_size * (VDSO_BLOOM_SIZE_SCALE as uint32) + nbucket..]
        info.is_gnu_hash = true
    } else {
        let nbucket = hash[0]
        let nchain = hash[1]
        info.bucket = hash[2..<2 + nbucket]
        info.chain = hash[2 + nbucket..<2 + nbucket + nchain]
    }
    info.valid = true
}

//x:linkname vdso_find_version runtime.vdsoFindVersion
function vdso_find_version(mutable info: &VdsoInfo, ver: &VdsoVersionKey) -> int32 {
    if not info.valid {
        return 0
    }
    let mutable def = info.verdef
    loop {
        if def.vd_flags & VER_FLG_BASE == 0 {
            let aux = add(def as unsafe::Pointer, def.vd_aux as uintptr) as &ElfVerdaux
            if def.vd_hash == ver.ver_hash and ver.version == gostringnocopy(&info.symstrings[aux.vda_name]) {
                return (def.vd_ndx & 0x7fff) as int32
            }
        }
        if def.vd_next == 0 {
            break
        }
        def = add(def as unsafe::Pointer, def.vd_next as uintptr) as &ElfVerdef
    }
    return -1
}

//x:linkname vdso_parse_symbols runtime.vdsoParseSymbols
function vdso_parse_symbols(mutable info: &VdsoInfo, version: int32) {
    if not info.valid {
        return
    }
    let apply = function(sym_index: uint32, mutable k: VdsoSymbolKey) -> boolean {
        let sym = &info.symtab[sym_index]
        let typ = elf_st_type(sym.st_info)
        let bind = elf_st_bind(sym.st_info)
        if (typ != STT_FUNC and typ != STT_NOTYPE) or (bind != STB_GLOBAL and bind != STB_WEAK) or sym.st_shndx == SHN_UNDEF {
            return false
        }
        if k.name_field != gostringnocopy(&info.symstrings[sym.st_name]) {
            return false
        }
        if info.versym != nil and version != 0 and (info.versym[sym_index] & 0x7fff) as int32 != version {
            return false
        }
        *k.ptr = info.load_offset + (sym.st_value as uintptr)
        return true
    }
    if not info.is_gnu_hash {
        for k in vdso_symbol_keys_inner {
            if info.bucket.length() > 0 {
                {
                    let mutable chain = info.bucket[k.sym_hash_field % (info.bucket.length() as uint32)]
                    while chain != 0 {
                        if apply(chain, k) {
                            break
                        }
                        chain = info.chain[chain]
                    }
                }
            }
        }
        return
    }
    for k in vdso_symbol_keys_inner {
        let mutable sym_index = info.bucket[k.gnu_hash_field % (info.bucket.length() as uint32)]
        if sym_index < info.sym_off {
            continue
        }
        loop {
            let hash = info.chain[sym_index - info.sym_off]
            if hash | 1 == k.gnu_hash_field | 1 {
                if apply(sym_index, k) {
                    break
                }
            }
            if hash & 1 != 0 {
                break
            }
            sym_index += 1
        }
    }
}

function vdsoauxv(tag: uintptr, val: uintptr) {
    when tag is {
        AT_SYSINFO_EHDR => {
            if val == 0 {
                return
            }
            let mutable info = VdsoInfo {}
            let info1 = noescape((&info) as unsafe::Pointer) as &VdsoInfo
            vdso_init_from_sysinfo_ehdr(info1, val as unsafe::Pointer as &ElfEhdr)
            vdso_parse_symbols(info1, vdso_find_version(info1, &vdso_linux_version))
        }
    }
}

//x:linkname in_vdso_page runtime.inVDSOPage
// in_vdso_page reports whether PC is on the VDSO page.
//x:nosplit
function in_vdso_page(pc: uintptr) -> boolean {
    return pc >= vdso_load_start and pc < vdso_load_end
}
