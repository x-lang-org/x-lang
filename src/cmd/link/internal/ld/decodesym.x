// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/link/internal/ld/decodesym.x
module ld

import cmd.internal.sys
import cmd.link.internal.loader
import cmd.link.internal.sym
import debug.elf
import encoding.binary
import internal.abi
import log

function decode_inuxi(arch: &sys::Arch, p: [byte], sz: integer) -> uint64 {
    when sz is {
        2 => {
            return arch.byte_order.uint16(p) as uint64
        }
        4 => {
            return arch.byte_order.uint32(p) as uint64
        }
        8 => {
            return arch.byte_order.uint64(p)
        }
        _ => {
            exitf("dwarf: decode inuxi %d", sz)
            panic("unreachable")
        }
    }
}

function commonsize(arch: &sys::Arch) -> integer {
    return abi::common_size(arch.ptr_size)
}

function structfield_size(arch: &sys::Arch) -> integer {
    return abi::struct_field_size(arch.ptr_size)
}

function uncommon_size(arch: &sys::Arch) -> integer {
    return abi::uncommon_size() as integer
}

// Type.commonType.kind
function decodetype_kind(arch: &sys::Arch, p: [byte]) -> abi::Kind {
    return p[2 * arch.ptr_size + 7] as abi::Kind
}

// Type.commonType.size
function decodetype_size(arch: &sys::Arch, p: [byte]) -> int64 {
    return decode_inuxi(arch, p, arch.ptr_size) as int64
}

// Type.commonType.ptrdata
function decodetype_ptrdata(arch: &sys::Arch, p: [byte]) -> int64 {
    return decode_inuxi(arch, p[arch.ptr_size..], arch.ptr_size) as int64
}

// Type.commonType.tflag
function decodetype_has_uncommon(arch: &sys::Arch, p: [byte]) -> boolean {
    return (p[abi::t_flag_off(arch.ptr_size)] as abi::TFlag) & abi::T_FLAG_UNCOMMON != 0
}

// Type.commonType.tflag
function decodetype_gc_mask_on_demand(arch: &sys::Arch, p: [byte]) -> boolean {
    return (p[abi::t_flag_off(arch.ptr_size)] as abi::TFlag) & abi::T_FLAG_GC_MASK_ON_DEMAND != 0
}

// Type.FuncType.dotdotdot
function decodetype_func_dotdotdot(arch: &sys::Arch, p: [byte]) -> boolean {
    return (decode_inuxi(arch, p[commonsize(arch) + 2..], 2) as uint16) & (1 << 15) != 0
}

// Type.FuncType.inCount
function decodetype_func_in_count(arch: &sys::Arch, p: [byte]) -> integer {
    return decode_inuxi(arch, p[commonsize(arch)..], 2) as integer
}

function decodetype_func_out_count(arch: &sys::Arch, p: [byte]) -> integer {
    return ((decode_inuxi(arch, p[commonsize(arch) + 2..], 2) as uint16) & ((1 << 15) - 1)) as integer
}

// InterfaceType.methods.length
function decodetype_iface_method_count(arch: &sys::Arch, p: [byte]) -> int64 {
    return decode_inuxi(arch, p[commonsize(arch) + 2 * arch.ptr_size..], arch.ptr_size) as int64
}

function decode_reloc(ldr: &loader::Loader, sym_idx: loader::Sym, mutable relocs: &loader::Relocs, off: int32) -> loader::Reloc {
    {
        let mutable j = 0
        while j < relocs.count() {
            let mutable rel = relocs.at(j)
            if rel.reloc.off() == off {
                return rel
            }
            j += 1
        }
    }
    return loader::Reloc {}
}

function decode_reloc_sym(ldr: &loader::Loader, sym_idx: loader::Sym, relocs: &loader::Relocs, off: int32) -> loader::Sym {
    return decode_reloc(ldr, sym_idx, relocs, off).sym()
}

// decodetype_name decodes the name from a reflect.name.
function decodetype_name(mutable ldr: &loader::Loader, sym_idx: loader::Sym, relocs: &loader::Relocs, off: integer) -> string {
    let r = decode_reloc_sym(ldr, sym_idx, relocs, off as int32)
    if r == 0 {
        return ""
    }
    let data = ldr.data_string(r)
    let mutable n = 1 + binary::MAX_VARINT_LEN64
    if data.length() < n {
        n = data.length()
    }
    let (name_len, name_len_len) = binary::uvarint(data[1..<n] as [byte])
    return data[1 + name_len_len..<1 + name_len_len + (name_len as integer)]
}

function decodetype_name_embedded(mutable ldr: &loader::Loader, sym_idx: loader::Sym, relocs: &loader::Relocs, off: integer) -> boolean {
    let r = decode_reloc_sym(ldr, sym_idx, relocs, off as int32)
    if r == 0 {
        return false
    }
    let data = ldr.data(r)
    return data[0] & (1 << 3) != 0
}

function decodetype_name_exported(mutable ldr: &loader::Loader, sym_idx: loader::Sym, relocs: &loader::Relocs, off: integer) -> boolean {
    let r = decode_reloc_sym(ldr, sym_idx, relocs, off as int32)
    if r == 0 {
        return false
    }
    let data = ldr.data(r)
    return data[0] & (1 << 0) != 0
}

function decodetype_func_in_type(mutable ldr: &loader::Loader, arch: &sys::Arch, sym_idx: loader::Sym, relocs: &loader::Relocs, i: integer) -> loader::Sym {
    let mutable uadd = abi::r_type_size(abi::FUNC, arch.ptr_size)
    if decodetype_has_uncommon(arch, ldr.data(sym_idx)) {
        uadd += uncommon_size(arch)
    }
    return decode_reloc_sym(ldr, sym_idx, relocs, (uadd + i * arch.ptr_size) as int32)
}

function decodetype_func_out_type(mutable ldr: &loader::Loader, arch: &sys::Arch, sym_idx: loader::Sym, relocs: &loader::Relocs, i: integer) -> loader::Sym {
    return decodetype_func_in_type(ldr, arch, sym_idx, relocs, i + decodetype_func_in_count(arch, ldr.data(sym_idx)))
}

function decodetype_array_elem(ctxt: &Link, arch: &sys::Arch, sym_idx: loader::Sym) -> loader::Sym {
    return decode_target_sym(ctxt, arch, sym_idx, commonsize(arch) as int64)
}

function decodetype_array_len(mutable ldr: &loader::Loader, arch: &sys::Arch, sym_idx: loader::Sym) -> int64 {
    let data = ldr.data(sym_idx)
    return decode_inuxi(arch, data[commonsize(arch) + 2 * arch.ptr_size..], arch.ptr_size) as int64
}

function decodetype_chan_elem(mutable ldr: &loader::Loader, arch: &sys::Arch, sym_idx: loader::Sym) -> loader::Sym {
    let mutable relocs = ldr.relocs(sym_idx)
    return decode_reloc_sym(ldr, sym_idx, &relocs, commonsize(arch) as int32)
}

function decodetype_map_key(mutable ldr: &loader::Loader, arch: &sys::Arch, sym_idx: loader::Sym) -> loader::Sym {
    let mutable relocs = ldr.relocs(sym_idx)
    return decode_reloc_sym(ldr, sym_idx, &relocs, commonsize(arch) as int32)
}

function decodetype_map_value(mutable ldr: &loader::Loader, arch: &sys::Arch, sym_idx: loader::Sym) -> loader::Sym {
    let mutable relocs = ldr.relocs(sym_idx)
    return decode_reloc_sym(ldr, sym_idx, &relocs, (commonsize(arch) as int32) + (arch.ptr_size as int32))
}

function decodetype_map_group(mutable ldr: &loader::Loader, arch: &sys::Arch, sym_idx: loader::Sym) -> loader::Sym {
    let mutable relocs = ldr.relocs(sym_idx)
    return decode_reloc_sym(ldr, sym_idx, &relocs, (commonsize(arch) as int32) + 2 * (arch.ptr_size as int32))
}

function decodetype_ptr_elem(mutable ldr: &loader::Loader, arch: &sys::Arch, sym_idx: loader::Sym) -> loader::Sym {
    let mutable relocs = ldr.relocs(sym_idx)
    return decode_reloc_sym(ldr, sym_idx, &relocs, commonsize(arch) as int32)
}

function decodetype_struct_field_count(mutable ldr: &loader::Loader, arch: &sys::Arch, sym_idx: loader::Sym) -> integer {
    let data = ldr.data(sym_idx)
    return decode_inuxi(arch, data[commonsize(arch) + 2 * arch.ptr_size..], arch.ptr_size) as integer
}

function decodetype_struct_field_array_off(mutable ldr: &loader::Loader, arch: &sys::Arch, sym_idx: loader::Sym, i: integer) -> integer {
    let data = ldr.data(sym_idx)
    let mutable off = abi::r_type_size(abi::STRUCT, arch.ptr_size)
    if decodetype_has_uncommon(arch, data) {
        off += uncommon_size(arch)
    }
    off += i * structfield_size(arch)
    return off
}

function decodetype_struct_field_name(mutable ldr: &loader::Loader, arch: &sys::Arch, sym_idx: loader::Sym, i: integer) -> string {
    let off = decodetype_struct_field_array_off(ldr, arch, sym_idx, i)
    let mutable relocs = ldr.relocs(sym_idx)
    return decodetype_name(ldr, sym_idx, &relocs, off)
}

function decodetype_struct_field_type(ctxt: &Link, arch: &sys::Arch, sym_idx: loader::Sym, i: integer) -> loader::Sym {
    let ldr = ctxt.loader
    let off = decodetype_struct_field_array_off(ldr, arch, sym_idx, i)
    return decode_target_sym(ctxt, arch, sym_idx, (off + arch.ptr_size) as int64)
}

function decodetype_struct_field_offset(mutable ldr: &loader::Loader, arch: &sys::Arch, sym_idx: loader::Sym, i: integer) -> int64 {
    let off = decodetype_struct_field_array_off(ldr, arch, sym_idx, i)
    let data = ldr.data(sym_idx)
    return decode_inuxi(arch, data[off + 2 * arch.ptr_size..], arch.ptr_size) as int64
}

function decodetype_struct_field_embedded(mutable ldr: &loader::Loader, arch: &sys::Arch, sym_idx: loader::Sym, i: integer) -> boolean {
    let off = decodetype_struct_field_array_off(ldr, arch, sym_idx, i)
    let mutable relocs = ldr.relocs(sym_idx)
    return decodetype_name_embedded(ldr, sym_idx, &relocs, off)
}

// decodetype_str returns the contents of an rtype's str field (a nameOff).
function decodetype_str(mutable ldr: &loader::Loader, arch: &sys::Arch, sym_idx: loader::Sym) -> string {
    let mutable relocs = ldr.relocs(sym_idx)
    let str = decodetype_name(ldr, sym_idx, &relocs, 4 * arch.ptr_size + 8)
    let data = ldr.data(sym_idx)
    if data[abi::t_flag_off(arch.ptr_size)] & (abi::T_FLAG_EXTRA_STAR as byte) != 0 {
        return str[1..]
    }
    return str
}

function decodetype_gcmask(mutable ctxt: &Link, s: loader::Sym) -> [byte] {
    if ctxt.loader.sym_type(s) == sym::SDYNIMPORT {
        let sym_data = ctxt.loader.data(s)
        let addr = decodetype_gcprog_shlib(ctxt, sym_data)
        let ptrdata = decodetype_ptrdata(ctxt.target.arch, sym_data)
        let sect = find_shlib_section(ctxt, ctxt.loader.sym_pkg(s), addr)
        if sect != nil {
            let bits = ptrdata / (ctxt.target.arch.ptr_size as int64)
            let r = ([byte])::with_length((bits + 7) / 8)
            let (_, err) = sect.reader_at.read_at(r, (addr - sect.section_header.addr) as int64)
            if err != nil {
                log::fatal(err)
            }
            return r
        }
        exitf("cannot find gcmask for %s", ctxt.loader.sym_name(s))
        return nil
    }
    let mutable relocs = ctxt.loader.relocs(s)
    let mask = decode_reloc_sym(ctxt.loader, s, &relocs, 2 * (ctxt.target.arch.ptr_size as int32) + 8 + 1 * (ctxt.target.arch.ptr_size as int32))
    return ctxt.loader.data(mask)
}

// Find the elf.Section of a given shared library that contains a given address.
function find_shlib_section(ctxt: &Link, path: string, addr: uint64) -> &elf::Section {
    for shlib in ctxt.shlibs {
        if shlib.path == path {
            for sect in shlib.file.sections[1..] {
                if sect.section_header.addr <= addr and addr < sect.section_header.addr + sect.section_header.size {
                    return sect
                }
            }
        }
    }
    return nil
}

function decodetype_gcprog_shlib(ctxt: &Link, data: [byte]) -> uint64 {
    return decode_inuxi(ctxt.target.arch, data[2 * (ctxt.target.arch.ptr_size as int32) + 8 + 1 * (ctxt.target.arch.ptr_size as int32)..], ctxt.target.arch.ptr_size)
}

// decode_itab_type returns the itab.Type field from an itab.
function decode_itab_type(mutable ldr: &loader::Loader, arch: &sys::Arch, sym_idx: loader::Sym) -> loader::Sym {
    let mutable relocs = ldr.relocs(sym_idx)
    return decode_reloc_sym(ldr, sym_idx, &relocs, abi::i_tab_type_off(arch.ptr_size) as int32)
}

// decode_target_sym finds the symbol pointed to by the pointer slot at offset off in s.
function decode_target_sym(ctxt: &Link, arch: &sys::Arch, s: loader::Sym, off: int64) -> loader::Sym {
    let mutable ldr = ctxt.loader
    if ldr.sym_type(s) == sym::SDYNIMPORT {
        let name = ldr.sym_name(s)
        for sh in ctxt.shlibs {
            let (mutable addr, ok) = sh.sym_addr[name]
            if not ok {
                continue
            }
            addr += off as uint64
            let target = sh.reloc_target[addr]
            if target == "" {
                exitf("can't find relocation in %s at offset %d", name, off)
            }
            let t = ldr.lookup(target, 0)
            if t == 0 {
                exitf("can't find target of relocation in %s at offset %d: %s", name, off, target)
            }
            return t
        }
    }
    let mutable relocs = ldr.relocs(s)
    return decode_reloc_sym(ldr, s, &relocs, off as int32)
}
