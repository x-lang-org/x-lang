// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/loader/symbolbuilder.go
module loader

import cmd.internal.goobj
import cmd.internal.objabi
import cmd.internal.sys
import cmd.link.internal.sym
import cmp
import slices

// SymbolBuilder is a helper designed to help with the construction
// of new symbol contents.
export struct SymbolBuilder {
    ext_sym_payload: &ExtSymPayload,
    sym_idx: Sym,
    l: &Loader,
}

export function (self_recv: SymbolBuilder).grow(siz: int64) {
    self_recv.ext_sym_payload.grow(siz)
}

// Loader.make_symbol_builder creates a symbol builder for use in constructing
// an entirely new symbol.
export function (mutable l: &Loader).make_symbol_builder(name: string) -> &SymbolBuilder {
    let sym_idx = l.create_static_sym(name)
    let mutable sb = &SymbolBuilder { l: l, sym_idx: sym_idx }
    sb.ext_sym_payload = l.get_payload(sym_idx)
    return sb
}

// Loader.make_symbol_updater creates a symbol builder helper for an existing
// symbol 'symIdx'. If 'symIdx' is not an external symbol, then create
// a clone of it (copy name, properties, etc) fix things up so that
// the lookup tables and caches point to the new version, not the old
// version.
export function (mutable l: &Loader).make_symbol_updater(sym_idx: Sym) -> &SymbolBuilder {
    if sym_idx == 0 {
        panic("can't update the null symbol")
    }
    if not l.is_external(sym_idx) {
        l.clone_to_external(sym_idx)
    }
    let mutable sb = &SymbolBuilder { l: l, sym_idx: sym_idx }
    sb.ext_sym_payload = l.get_payload(sym_idx)
    return sb
}

// Loader.create_sym_for_update creates a symbol with given name and version,
// returns a CreateSymForUpdate for update. If the symbol already
// exists, it will update in-place.
export function (mutable l: &Loader).create_sym_for_update(name: string, version: integer) -> &SymbolBuilder {
    let s = l.lookup_or_create_sym(name, version)
    l.set_attr_reachable(s, true)
    return l.make_symbol_updater(s)
}

export function (sb: &SymbolBuilder).sym() -> Sym {
    return sb.sym_idx
}

export function (sb: &SymbolBuilder).name() -> string {
    return sb.ext_sym_payload.name
}

export function (sb: &SymbolBuilder).version() -> integer {
    return sb.ext_sym_payload.ver
}

export function (sb: &SymbolBuilder).type() -> sym::SymKind {
    return sb.ext_sym_payload.kind
}

export function (sb: &SymbolBuilder).size() -> int64 {
    return sb.ext_sym_payload.size
}

export function (sb: &SymbolBuilder).data() -> [byte] {
    return sb.ext_sym_payload.data
}

export function (mutable sb: &SymbolBuilder).value() -> int64 {
    return sb.l.sym_value(sb.sym_idx)
}

export function (mutable sb: &SymbolBuilder).align() -> int32 {
    return sb.l.sym_align(sb.sym_idx)
}

export function (mutable sb: &SymbolBuilder).localentry() -> uint8 {
    return sb.l.sym_localentry(sb.sym_idx)
}

export function (mutable sb: &SymbolBuilder).on_list() -> boolean {
    return sb.l.attr_on_list(sb.sym_idx)
}

export function (mutable sb: &SymbolBuilder).external() -> boolean {
    return sb.l.attr_external(sb.sym_idx)
}

export function (mutable sb: &SymbolBuilder).extname() -> string {
    return sb.l.sym_extname(sb.sym_idx)
}

export function (mutable sb: &SymbolBuilder).cgo_export_dynamic() -> boolean {
    return sb.l.attr_cgo_export_dynamic(sb.sym_idx)
}

export function (mutable sb: &SymbolBuilder).dynimplib() -> string {
    return sb.l.sym_dynimplib(sb.sym_idx)
}

export function (mutable sb: &SymbolBuilder).dynimpvers() -> string {
    return sb.l.sym_dynimpvers(sb.sym_idx)
}

export function (mutable sb: &SymbolBuilder).sub_sym() -> Sym {
    return sb.l.sub_sym(sb.sym_idx)
}

export function (mutable sb: &SymbolBuilder).go_type() -> Sym {
    return sb.l.sym_go_type(sb.sym_idx)
}

export function (mutable sb: &SymbolBuilder).visibility_hidden() -> boolean {
    return sb.l.attr_visibility_hidden(sb.sym_idx)
}

export function (mutable sb: &SymbolBuilder).sect() -> &sym::Section {
    return sb.l.sym_sect(sb.sym_idx)
}

export function (mutable sb: &SymbolBuilder).set_type(kind: sym::SymKind) {
    sb.ext_sym_payload.kind = kind
}

export function (mutable sb: &SymbolBuilder).set_size(size: int64) {
    sb.ext_sym_payload.size = size
}

export function (mutable sb: &SymbolBuilder).set_data(data: [byte]) {
    sb.ext_sym_payload.data = data
}

export function (mutable sb: &SymbolBuilder).set_on_list(v: boolean) {
    sb.l.set_attr_on_list(sb.sym_idx, v)
}

export function (mutable sb: &SymbolBuilder).set_external(v: boolean) {
    sb.l.set_attr_external(sb.sym_idx, v)
}

export function (mutable sb: &SymbolBuilder).set_value(v: int64) {
    sb.l.set_sym_value(sb.sym_idx, v)
}

export function (mutable sb: &SymbolBuilder).set_align(align: int32) {
    sb.l.set_sym_align(sb.sym_idx, align)
}

export function (mutable sb: &SymbolBuilder).set_localentry(value: uint8) {
    sb.l.set_sym_localentry(sb.sym_idx, value)
}

export function (mutable sb: &SymbolBuilder).set_extname(value: string) {
    sb.l.set_sym_extname(sb.sym_idx, value)
}

export function (mutable sb: &SymbolBuilder).set_dynimplib(value: string) {
    sb.l.set_sym_dynimplib(sb.sym_idx, value)
}

export function (mutable sb: &SymbolBuilder).set_dynimpvers(value: string) {
    sb.l.set_sym_dynimpvers(sb.sym_idx, value)
}

export function (mutable sb: &SymbolBuilder).set_plt(value: int32) {
    sb.l.set_plt(sb.sym_idx, value)
}

export function (mutable sb: &SymbolBuilder).set_got(value: int32) {
    sb.l.set_got(sb.sym_idx, value)
}

export function (mutable sb: &SymbolBuilder).set_special(value: boolean) {
    sb.l.set_attr_special(sb.sym_idx, value)
}

export function (mutable sb: &SymbolBuilder).set_local(value: boolean) {
    sb.l.set_attr_local(sb.sym_idx, value)
}

export function (mutable sb: &SymbolBuilder).set_visibility_hidden(value: boolean) {
    sb.l.set_attr_visibility_hidden(sb.sym_idx, value)
}

export function (mutable sb: &SymbolBuilder).set_not_in_symbol_table(value: boolean) {
    sb.l.set_attr_not_in_symbol_table(sb.sym_idx, value)
}

export function (mutable sb: &SymbolBuilder).set_sect(sect: &sym::Section) {
    sb.l.set_sym_sect(sb.sym_idx, sect)
}

export function (mutable sb: &SymbolBuilder).add_bytes(data: [byte]) {
    if sb.ext_sym_payload.kind == 0 {
        sb.ext_sym_payload.kind = sym::SDATA
    }
    sb.ext_sym_payload.data = sb.ext_sym_payload.data.extend(data)
    sb.ext_sym_payload.size = sb.ext_sym_payload.data.length() as int64
}

export function (mutable sb: &SymbolBuilder).relocs() -> Relocs {
    return sb.l.relocs(sb.sym_idx)
}

// SymbolBuilder.reset_relocs removes all relocations on this symbol.
export function (mutable sb: &SymbolBuilder).reset_relocs() {
    sb.ext_sym_payload.relocs = sb.ext_sym_payload.relocs[..<0]
}

// SymbolBuilder.set_reloc_type sets the type of the 'i'-th relocation on this sym to 't'
export function (mutable sb: &SymbolBuilder).set_reloc_type(i: integer, t: objabi::RelocType) {
    sb.ext_sym_payload.relocs[i].set_type(t as uint16)
}

// SymbolBuilder.set_reloc_sym sets the target sym of the 'i'-th relocation on this sym to 's'
export function (mutable sb: &SymbolBuilder).set_reloc_sym(i: integer, tgt: Sym) {
    sb.ext_sym_payload.relocs[i].set_sym(goobj::SymRef { pkg_idx: 0, sym_idx: tgt as uint32 })
}

// SymbolBuilder.set_reloc_add sets the addend of the 'i'-th relocation on this sym to 'a'
export function (mutable sb: &SymbolBuilder).set_reloc_add(i: integer, a: int64) {
    sb.ext_sym_payload.relocs[i].set_add(a)
}

// SymbolBuilder.set_reloc_siz sets the size of the 'i'-th relocation on this sym to 'sz'
export function (mutable sb: &SymbolBuilder).set_reloc_siz(i: integer, sz: uint8) {
    sb.ext_sym_payload.relocs[i].set_siz(sz)
}

// Add n relocations, return a handle to the relocations.
export function (mutable sb: &SymbolBuilder).add_relocs(n: integer) -> Relocs {
    sb.ext_sym_payload.relocs = sb.ext_sym_payload.relocs.extend(([goobj::Reloc])::with_length(n))
    return sb.l.relocs(sb.sym_idx)
}

// Add a relocation with given type, return its handle and index
// (to set other fields).
export function (mutable sb: &SymbolBuilder).add_rel(typ: objabi::RelocType) -> (Reloc, integer) {
    let j = sb.ext_sym_payload.relocs.length()
    sb.ext_sym_payload.relocs = sb.ext_sym_payload.relocs.appending(goobj::Reloc::zero())
    sb.ext_sym_payload.relocs[j].set_type(typ as uint16)
    let mutable relocs = sb.relocs()
    return (relocs.at(j), j)
}

// SymbolBuilder.sort_relocs Sort relocations by offset.
export function (sb: &SymbolBuilder).sort_relocs() {
    slices::sort_func(sb.ext_sym_payload.relocs, function(mutable a: goobj::Reloc, mutable b: goobj::Reloc) -> integer {
        return cmp::compare(a.off(), b.off())
    })
}

export function (mutable sb: &SymbolBuilder).reachable() -> boolean {
    return sb.l.attr_reachable(sb.sym_idx)
}

export function (mutable sb: &SymbolBuilder).set_reachable(v: boolean) {
    sb.l.set_attr_reachable(sb.sym_idx, v)
}

export function (mutable sb: &SymbolBuilder).read_only() -> boolean {
    return sb.l.attr_read_only(sb.sym_idx)
}

export function (mutable sb: &SymbolBuilder).set_read_only(v: boolean) {
    sb.l.set_attr_read_only(sb.sym_idx, v)
}

export function (mutable sb: &SymbolBuilder).duplicate_ok() -> boolean {
    return sb.l.attr_duplicate_ok(sb.sym_idx)
}

export function (mutable sb: &SymbolBuilder).set_duplicate_ok(v: boolean) {
    sb.l.set_attr_duplicate_ok(sb.sym_idx, v)
}

export function (mutable sb: &SymbolBuilder).outer() -> Sym {
    return sb.l.outer_sym(sb.sym_idx)
}

export function (mutable sb: &SymbolBuilder).sub() -> Sym {
    return sb.l.sub_sym(sb.sym_idx)
}

export function (mutable sb: &SymbolBuilder).sort_sub() {
    sb.l.sort_sub(sb.sym_idx)
}

export function (mutable sb: &SymbolBuilder).add_interior_sym(sub: Sym) {
    sb.l.add_interior_sym(sb.sym_idx, sub)
}

export function (mutable sb: &SymbolBuilder).add_uint8(v: uint8) -> int64 {
    let off = sb.ext_sym_payload.size
    if sb.ext_sym_payload.kind == 0 {
        sb.ext_sym_payload.kind = sym::SDATA
    }
    sb.ext_sym_payload.size += 1
    sb.ext_sym_payload.data = sb.ext_sym_payload.data.appending(v)
    return off
}

export function (mutable sb: &SymbolBuilder).add_uint_xx(arch: &sys::Arch, v: uint64, wid: integer) -> int64 {
    let off = sb.ext_sym_payload.size
    sb.set_uint_xx(arch, off, v, wid as int64)
    return off
}

function (mutable sb: &SymbolBuilder).set_uint_xx(arch: &sys::Arch, off: int64, v: uint64, wid: int64) -> int64 {
    if sb.ext_sym_payload.kind == 0 {
        sb.ext_sym_payload.kind = sym::SDATA
    }
    if sb.ext_sym_payload.size < off + wid {
        sb.ext_sym_payload.size = off + wid
        sb.ext_sym_payload.grow(sb.ext_sym_payload.size)
    }
    when wid is {
        1 => {
            sb.ext_sym_payload.data[off] = v as uint8
        }
        2 => {
            arch.byte_order.put_uint16(sb.ext_sym_payload.data[off..], v as uint16)
        }
        4 => {
            arch.byte_order.put_uint32(sb.ext_sym_payload.data[off..], v as uint32)
        }
        8 => {
            arch.byte_order.put_uint64(sb.ext_sym_payload.data[off..], v)
        }
    }
    return off + wid
}

export function (mutable sb: &SymbolBuilder).add_uint16(arch: &sys::Arch, v: uint16) -> int64 {
    return sb.add_uint_xx(arch, v as uint64, 2)
}

export function (mutable sb: &SymbolBuilder).add_uint32(arch: &sys::Arch, v: uint32) -> int64 {
    return sb.add_uint_xx(arch, v as uint64, 4)
}

export function (mutable sb: &SymbolBuilder).add_uint64(arch: &sys::Arch, v: uint64) -> int64 {
    return sb.add_uint_xx(arch, v, 8)
}

export function (mutable sb: &SymbolBuilder).add_uint(arch: &sys::Arch, v: uint64) -> int64 {
    return sb.add_uint_xx(arch, v, arch.ptr_size)
}

export function (mutable sb: &SymbolBuilder).set_uint8(arch: &sys::Arch, r: int64, v: uint8) -> int64 {
    return sb.set_uint_xx(arch, r, v as uint64, 1)
}

export function (mutable sb: &SymbolBuilder).set_uint16(arch: &sys::Arch, r: int64, v: uint16) -> int64 {
    return sb.set_uint_xx(arch, r, v as uint64, 2)
}

export function (mutable sb: &SymbolBuilder).set_uint32(arch: &sys::Arch, r: int64, v: uint32) -> int64 {
    return sb.set_uint_xx(arch, r, v as uint64, 4)
}

export function (mutable sb: &SymbolBuilder).set_uint(arch: &sys::Arch, r: int64, v: uint64) -> int64 {
    return sb.set_uint_xx(arch, r, v, arch.ptr_size as int64)
}

export function (mutable sb: &SymbolBuilder).set_uintptr(arch: &sys::Arch, r: int64, v: uintptr) -> int64 {
    return sb.set_uint_xx(arch, r, v as uint64, arch.ptr_size as int64)
}

export function (mutable sb: &SymbolBuilder).set_addr_plus(arch: &sys::Arch, off: int64, tgt: Sym, add: int64) -> int64 {
    if sb.type() == 0 {
        sb.set_type(sym::SDATA)
    }
    if off + (arch.ptr_size as int64) > sb.ext_sym_payload.size {
        sb.ext_sym_payload.size = off + (arch.ptr_size as int64)
        sb.ext_sym_payload.grow(sb.ext_sym_payload.size)
    }
    let (mutable r, _) = sb.add_rel(objabi::R_ADDR)
    r.set_sym(tgt)
    r.reloc.set_off(off as int32)
    r.reloc.set_siz(arch.ptr_size as uint8)
    r.reloc.set_add(add)
    return off + (r.reloc.siz() as int64)
}

export function (mutable sb: &SymbolBuilder).set_addr(arch: &sys::Arch, off: int64, tgt: Sym) -> int64 {
    return sb.set_addr_plus(arch, off, tgt, 0)
}

export function (sb: &SymbolBuilder).add_string_at(off: int64, str: string) -> int64 {
    let str_len = str.length() as int64
    if off + str_len > sb.ext_sym_payload.data.length() as int64 {
        panic("attempt to write past end of buffer")
    }
    sb.ext_sym_payload.data[off..<off + str_len].copy_from(str)
    return off + str_len
}

// SymbolBuilder.add_c_string_at adds str plus a null terminating byte.
export function (mutable sb: &SymbolBuilder).add_c_string_at(off: int64, str: string) -> int64 {
    let str_len = str.length() as int64
    if off + str_len + 1 > sb.ext_sym_payload.data.length() as int64 {
        panic("attempt to write past end of buffer")
    }
    sb.ext_sym_payload.data[off..<off + str_len].copy_from(str)
    sb.ext_sym_payload.data[off + str_len] = 0
    return off + str_len + 1
}

export function (mutable sb: &SymbolBuilder).addstring(str: string) -> int64 {
    if sb.ext_sym_payload.kind == 0 {
        sb.ext_sym_payload.kind = sym::SNOPTRDATA
    }
    let r = sb.ext_sym_payload.size
    sb.ext_sym_payload.data = sb.ext_sym_payload.data.extend(str)
    sb.ext_sym_payload.data = sb.ext_sym_payload.data.appending(0)
    sb.ext_sym_payload.size = sb.ext_sym_payload.data.length() as int64
    return r
}

export function (sb: &SymbolBuilder).set_bytes_at(off: int64, b: [byte]) -> int64 {
    let dat_len = b.length() as int64
    if off + dat_len > sb.ext_sym_payload.data.length() as int64 {
        panic("attempt to write past end of buffer")
    }
    sb.ext_sym_payload.data[off..<off + dat_len].copy_from(b)
    return off + dat_len
}

function (mutable sb: &SymbolBuilder).add_sym_ref_inner(tgt: Sym, add: int64, typ: objabi::RelocType, rsize: integer) -> int64 {
    if sb.ext_sym_payload.kind == 0 {
        sb.ext_sym_payload.kind = sym::SDATA
    }
    let i = sb.ext_sym_payload.size
    sb.ext_sym_payload.size += rsize as int64
    sb.ext_sym_payload.grow(sb.ext_sym_payload.size)
    let (mutable r, _) = sb.add_rel(typ)
    r.set_sym(tgt)
    r.reloc.set_off(i as int32)
    r.reloc.set_siz(rsize as uint8)
    r.reloc.set_add(add)
    return i + (rsize as int64)
}

// Add a symbol reference (relocation) with given type, addend, and size
// (the most generic form).
export function (mutable sb: &SymbolBuilder).add_sym_ref(arch: &sys::Arch, tgt: Sym, add: int64, typ: objabi::RelocType, rsize: integer) -> int64 {
    return sb.add_sym_ref_inner(tgt, add, typ, rsize)
}

export function (mutable sb: &SymbolBuilder).add_addr_plus(arch: &sys::Arch, tgt: Sym, add: int64) -> int64 {
    return sb.add_sym_ref_inner(tgt, add, objabi::R_ADDR, arch.ptr_size)
}

export function (mutable sb: &SymbolBuilder).add_addr_plus4(arch: &sys::Arch, tgt: Sym, add: int64) -> int64 {
    return sb.add_sym_ref_inner(tgt, add, objabi::R_ADDR, 4)
}

export function (mutable sb: &SymbolBuilder).add_addr(arch: &sys::Arch, tgt: Sym) -> int64 {
    return sb.add_addr_plus(arch, tgt, 0)
}

export function (mutable sb: &SymbolBuilder).add_pe_image_relative_addr_plus(arch: &sys::Arch, tgt: Sym, add: int64) -> int64 {
    return sb.add_sym_ref_inner(tgt, add, objabi::R_PEIMAGEOFF, 4)
}

export function (mutable sb: &SymbolBuilder).add_pc_rel_plus(arch: &sys::Arch, tgt: Sym, add: int64) -> int64 {
    return sb.add_sym_ref_inner(tgt, add, objabi::R_PCREL, 4)
}

export function (mutable sb: &SymbolBuilder).add_cu_relative_addr_plus(arch: &sys::Arch, tgt: Sym, add: int64) -> int64 {
    return sb.add_sym_ref_inner(tgt, add, objabi::R_ADDRCUOFF, arch.ptr_size)
}

export function (mutable sb: &SymbolBuilder).add_size(arch: &sys::Arch, tgt: Sym) -> int64 {
    return sb.add_sym_ref_inner(tgt, 0, objabi::R_SIZE, arch.ptr_size)
}

// gen_add_addr_plus_func returns a function to be called when capturing
// a function symbol's address. In later stages of the link (when
// address assignment is done) when doing internal linking and
// targeting an executable, we can just emit the address of a function
// directly instead of generating a relocation. Clients can call
// this function (setting 'internalExec' based on build mode and target)
// and then invoke the returned function in roughly the same way that
// loader.*SymbolBuilder.AddAddrPlus would be used.
export function gen_add_addr_plus_func(internal_exec: boolean) -> (&SymbolBuilder, &sys::Arch, Sym, int64) -> int64 {
    if internal_exec {
        return function(mutable s: &SymbolBuilder, arch: &sys::Arch, tgt: Sym, add: int64) -> int64 {
            {
                let v = s.l.sym_value(tgt)
                if v != 0 {
                    return s.add_uint(arch, (v + add) as uint64)
                }
            }
            return s.add_addr_plus(arch, tgt, add)
        }
    } else {
        return (&SymbolBuilder)::add_addr_plus
    }
}

export function (mutable sb: &SymbolBuilder).make_writable() {
    if sb.read_only() {
        sb.ext_sym_payload.data = (nil as [byte]).extend(sb.ext_sym_payload.data)
        sb.l.set_attr_read_only(sb.sym_idx, false)
    }
}

export function (mutable sb: &SymbolBuilder).add_uleb(mutable v: uint64) {
    if v < 128 {
        sb.add_uint8(v as uint8)
        return
    }
    loop {
        let mutable c = (v & 0x7f) as uint8
        v >>= 7
        if v != 0 {
            c |= 0x80
        }
        sb.add_uint8(c)
        if c & 0x80 == 0 {
            break
        }
    }
}
