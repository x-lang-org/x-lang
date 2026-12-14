// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Writing Go object files.

// Translated from go1.27.5 src/cmd/internal/obj/objfile.go
module obj

import bytes
import cmd.internal.bio
import cmd.internal.goobj
import cmd.internal.hash
import cmd.internal.objabi
import cmd.internal.sys
import cmp
import encoding.base64
import encoding.binary
import fmt
import internal.abi
import io
import log
import os
import path.filepath
import slices
import sort
import strings

export const UNLINKABLE_PKG = "<unlinkable>"

// Entry point of writing new object file.
export function write_obj_file(mutable ctxt: &Link, mutable b: &bio::Writer) {
    debug_asm_emit(ctxt)
    gen_func_info_syms(ctxt)
    let mutable w = Writer { writer: goobj::new_writer(b), ctxt: ctxt, pkgpath: objabi::path_to_prefix(ctxt.pkgpath) }
    let start = b.offset()
    w.init()
    let mutable flags = 0 as uint32
    if ctxt.flag_shared {
        flags |= goobj::OBJ_FLAG_SHARED
    }
    if w.pkgpath == UNLINKABLE_PKG {
        flags |= goobj::OBJ_FLAG_UNLINKABLE
    }
    if w.pkgpath == "" {
        log::fatal("empty package path")
    }
    if ctxt.is_asm {
        flags |= goobj::OBJ_FLAG_FROM_ASSEMBLY
    }
    if ctxt.std {
        flags |= goobj::OBJ_FLAG_STD
    }
    let mutable h = goobj::Header { magic: goobj::MAGIC, fingerprint: ctxt.fingerprint, flags: flags }
    h.write(w.writer)
    w.string_table()
    h.offsets[goobj::BLK_AUTOLIB] = w.writer.offset()
    for i in 0..<ctxt.imports.length() {
        ctxt.imports[i].write(w.writer)
    }
    h.offsets[goobj::BLK_PKG_IDX] = w.writer.offset()
    for pkg in w.pkglist {
        w.writer.string_ref(pkg)
    }
    h.offsets[goobj::BLK_FILE] = w.writer.offset()
    for f in ctxt.pos_table.file_table() {
        w.writer.string_ref(filepath::to_slash(f))
    }
    h.offsets[goobj::BLK_SYMDEF] = w.writer.offset()
    for s in ctxt.defs {
        w.sym(s)
    }
    h.offsets[goobj::BLK_HASHED64DEF] = w.writer.offset()
    for s in ctxt.hashed64defs {
        w.sym(s)
    }
    h.offsets[goobj::BLK_HASHEDDEF] = w.writer.offset()
    for s in ctxt.hasheddefs {
        w.sym(s)
    }
    h.offsets[goobj::BLK_NONPKGDEF] = w.writer.offset()
    for s in ctxt.nonpkgdefs {
        w.sym(s)
    }
    h.offsets[goobj::BLK_NONPKGREF] = w.writer.offset()
    for s in ctxt.nonpkgrefs {
        w.sym(s)
    }
    h.offsets[goobj::BLK_REF_FLAGS] = w.writer.offset()
    w.ref_flags()
    h.offsets[goobj::BLK_HASH64] = w.writer.offset()
    for s in ctxt.hashed64defs {
        w.hash64(s)
    }
    h.offsets[goobj::BLK_HASH] = w.writer.offset()
    for s in ctxt.hasheddefs {
        w.hash(s)
    }
    h.offsets[goobj::BLK_RELOC_IDX] = w.writer.offset()
    let mutable nreloc = 0 as uint32
    let lists: [[&LSym]] = [ctxt.defs, ctxt.hashed64defs, ctxt.hasheddefs, ctxt.nonpkgdefs]
    for list in lists {
        for s in list {
            w.writer.uint32(nreloc)
            nreloc += s.r.length() as uint32
        }
    }
    w.writer.uint32(nreloc)
    h.offsets[goobj::BLK_AUX_IDX] = w.writer.offset()
    let mutable naux = 0 as uint32
    for list in lists {
        for s in list {
            w.writer.uint32(naux)
            naux += n_aux_sym(s) as uint32
        }
    }
    w.writer.uint32(naux)
    h.offsets[goobj::BLK_DATA_IDX] = w.writer.offset()
    let mutable data_off = 0 as int64
    for list in lists {
        for s in list {
            w.writer.uint32(data_off as uint32)
            data_off += s.p.length() as int64
            {
                let file = s.file()
                if file != nil {
                    data_off += file.size
                }
            }
        }
    }
    if data_off as uint32 as int64 != data_off {
        log::fatalf("data too large")
    }
    w.writer.uint32(data_off as uint32)
    h.offsets[goobj::BLK_RELOC] = w.writer.offset()
    for list in lists {
        for s in list {
            slices::sort_func(s.r, reloc_by_off_cmp)
            for i in 0..<s.r.length() {
                w.reloc(&s.r[i])
            }
        }
    }
    h.offsets[goobj::BLK_AUX] = w.writer.offset()
    for list in lists {
        for s in list {
            w.aux(s)
        }
    }
    h.offsets[goobj::BLK_DATA] = w.writer.offset()
    for list in lists {
        for s in list {
            w.writer.bytes(s.p)
            {
                let file = s.file()
                if file != nil {
                    w.write_file(ctxt, file)
                }
            }
        }
    }
    h.offsets[goobj::BLK_REF_NAME] = w.writer.offset()
    w.ref_names()
    h.offsets[goobj::BLK_END] = w.writer.offset()
    let end = start + (w.writer.offset() as int64)
    b.must_seek(start, 0)
    h.write(w.writer)
    b.must_seek(end, 0)
}

struct Writer {
    export writer: &goobj::Writer,
    filebuf: [byte],
    ctxt: &Link,
    pkgpath: string,
    pkglist: [string],
    tmp_sym: goobj::Sym,
    tmp_reloc: goobj::Reloc,
    tmp_aux: goobj::Aux,
    tmp_hash64: goobj::Hash64Type,
    tmp_hash: goobj::HashType,
    tmp_ref_flags: goobj::RefFlags,
    tmp_ref_name: goobj::RefName,
}

export function (self_recv: Writer).add_string(s: string) {
    self_recv.writer.add_string(s)
}

export function (self_recv: Writer).bytes(s: [byte]) {
    self_recv.writer.bytes(s)
}

export function (self_recv: Writer).offset() -> uint32 {
    return self_recv.writer.offset()
}

export function (self_recv: Writer).raw_string(s: string) {
    self_recv.writer.raw_string(s)
}

export function (self_recv: Writer).string_ref(s: string) {
    self_recv.writer.string_ref(s)
}

export function (self_recv: Writer).uint16(x: uint16) {
    self_recv.writer.uint16(x)
}

export function (self_recv: Writer).uint32(x: uint32) {
    self_recv.writer.uint32(x)
}

export function (self_recv: Writer).uint64(x: uint64) {
    self_recv.writer.uint64(x)
}

export function (self_recv: Writer).uint8(x: byte) {
    self_recv.writer.uint8(x)
}

// prepare package index list
function (mutable w: &Writer).init() {
    w.pkglist = ([string])::with_length(w.ctxt.pkg_idx.length() + 1)
    w.pkglist[0] = ""
    for (pkg, i) in w.ctxt.pkg_idx {
        w.pkglist[i] = pkg
    }
}

function (mutable w: &Writer).write_file(mutable ctxt: &Link, file: &FileInfo) {
    let (mutable f, err) = os::open(file.name)
    if err != nil {
        ctxt.diag("%v", err)
        return
    }
    defer f.close()
    if w.filebuf == nil {
        w.filebuf = ([byte])::with_length(1024)
    }
    let buf = w.filebuf
    let mutable written = 0 as int64
    loop {
        let (n, err) = f.read(buf)
        w.writer.bytes(buf[..<n])
        written += n as int64
        if err == io::eof {
            break
        }
        if err != nil {
            ctxt.diag("%v", err)
            return
        }
    }
    if written != file.size {
        ctxt.diag("copy %s: unexpected length %d != %d", file.name, written, file.size)
    }
}

let inl_hash_len = base64::std_encoding.encoded_len(8)

// trim_inline_hash strips the content hash of inlined call stacks from a symbol name.
export function trim_inline_hash(name: string) -> string {
    let (a, b, ok) = strings::cut(name, "#")
    if not ok {
        return name
    }
    if b.length() < inl_hash_len + 1 or b[inl_hash_len] != '#' {
        return name
    }
    return a + b[inl_hash_len + 1..]
}

export function (mutable w: &Writer).string_table() {
    w.writer.add_string("")
    for p in w.ctxt.imports {
        w.writer.add_string(p.pkg)
    }
    for pkg in w.pkglist {
        w.writer.add_string(pkg)
    }
    w.ctxt.traverse_syms(TRAVERSE_ALL, function(s: &LSym) {
        if s.pkg_idx == goobj::PKG_IDX_BUILTIN {
            return
        }
        if w.ctxt.flag_no_ref_name and s.pkg_idx < goobj::PKG_IDX_SPECIAL {
            return
        }
        if strings::has_prefix(s.name, "\"\".") {
            w.ctxt.diag("unqualified symbol name: %v", s.name)
        }
        w.writer.add_string(trim_inline_hash(s.name))
    })
    for f in w.ctxt.pos_table.file_table() {
        w.writer.add_string(filepath::to_slash(f))
    }
}

// MAX_SYM_SIZE is the maximum data section size permitted by the linker
// (see issue #9862).
export const MAX_SYM_SIZE = 2e9 as int64

export function (mutable w: &Writer).sym(mutable s: &LSym) {
    let mutable name = s.name
    let mutable abi = s.attribute.abi() as uint16
    if s.attribute.static() {
        abi = goobj::SYM_AB_ISTATIC
    }
    let mutable flag = 0 as uint8
    if s.attribute.duplicate_ok() {
        flag |= goobj::SYM_FLAG_DUPOK
    }
    if s.attribute.local() {
        flag |= goobj::SYM_FLAG_LOCAL
    }
    if s.attribute.make_typelink() {
        flag |= goobj::SYM_FLAG_TYPELINK
    }
    if s.attribute.leaf() {
        flag |= goobj::SYM_FLAG_LEAF
    }
    if s.attribute.no_split() {
        flag |= goobj::SYM_FLAG_NO_SPLIT
    }
    if s.attribute.reflect_method() {
        flag |= goobj::SYM_FLAG_REFLECT_METHOD
    }
    if s.is_go_type() and s.type == objabi::SRODATA {
        flag |= goobj::SYM_FLAG_GO_TYPE
    }
    let mutable flag2 = 0 as uint8
    if s.attribute.used_in_iface() {
        flag2 |= goobj::SYM_FLAG_USED_IN_IFACE
    }
    if strings::has_prefix(s.name, "go:itab.") and s.type == objabi::SRODATA {
        flag2 |= goobj::SYM_FLAG_ITAB
    }
    if strings::has_prefix(s.name, w.ctxt.pkgpath) and strings::has_prefix(s.name[w.ctxt.pkgpath.length()..], ".") and strings::has_prefix(s.name[w.ctxt.pkgpath.length() + 1..], objabi::GLOBAL_DICT_PREFIX) {
        flag2 |= goobj::SYM_FLAG_DICT
    }
    if s.attribute.is_pkg_init() {
        flag2 |= goobj::SYM_FLAG_PKG_INIT
    }
    if s.attribute.is_linkname() or name == "main.main" {
        flag2 |= goobj::SYM_FLAG_LINKNAME
    }
    if s.attribute.is_linkname_std() {
        flag2 |= goobj::SYM_FLAG_LINKNAME_STD
    }
    if s.attribute.abi_wrapper() {
        flag2 |= goobj::SYM_FLAG_ABI_WRAPPER
    }
    if s.func() != nil and s.func().wasm_export != nil {
        flag2 |= goobj::SYM_FLAG_WASM_EXPORT
    }
    if strings::has_prefix(name, "gofile..") {
        name = filepath::to_slash(name)
    }
    let align = s.align as uint32
    if s.attribute.content_addressable() and s.size != 0 and align == 0 and s.type != objabi::STEXT and s.type != objabi::STEXTFIPS {
        w.ctxt.diag("%s: is content-addressable but alignment is not set (size is %d)", s.name, s.size)
    }
    if s.size > MAX_SYM_SIZE {
        w.ctxt.diag("%s: symbol too large (%d bytes > %d bytes)", s.name, s.size, MAX_SYM_SIZE)
    }
    let mutable o = &w.tmp_sym
    o.set_name(trim_inline_hash(name), w.writer)
    o.set_abi(abi)
    o.set_type(s.type as uint8)
    o.set_flag(flag)
    o.set_flag2(flag2)
    o.set_siz(s.size as uint32)
    o.set_align(align)
    o.write(w.writer)
}

export function (mutable w: &Writer).hash64(mutable s: &LSym) {
    if not s.attribute.content_addressable() or s.r.length() != 0 {
        panic("Hash of non-content-addressable symbol")
    }
    w.tmp_hash64 = content_hash64(s)
    w.writer.bytes(w.tmp_hash64[..])
}

export function (mutable w: &Writer).hash(mutable s: &LSym) {
    if not s.attribute.content_addressable() {
        panic("Hash of non-content-addressable symbol")
    }
    w.tmp_hash = w.content_hash(s)
    w.writer.bytes(w.tmp_hash[..])
}

// content_hash_section returns a mnemonic for s's section.
// The goal is to prevent content-addressability from moving symbols between sections.
// contentHashSection only distinguishes between sets of sections for which this matters.
// Allowing flexibility increases the effectiveness of content-addressability.
// But in some cases, such as doing addressing based on a base symbol,
// we need to ensure that a symbol is always in a particular section.
// Some of these conditions are duplicated in cmd/link/internal/ld.(*Link).symtab.
// TODO: instead of duplicating them, have the compiler decide where symbols go.
function content_hash_section(mutable s: &LSym) -> byte {
    if s.type == objabi::STEXT {
        return 't'
    }
    if s.type == objabi::STEXTFIPS {
        return 'f'
    }
    if s.attribute.is_pcdata() {
        return 'P'
    }
    let name = s.name
    if strings::has_prefix(name, "gcargs.") or strings::has_prefix(name, "gclocals.") or strings::has_prefix(name, "gclocals·") or strings::has_suffix(name, ".opendefer") or strings::has_suffix(name, ".arginfo0") or strings::has_suffix(name, ".arginfo1") or strings::has_suffix(name, ".argliveinfo") or strings::has_suffix(name, ".wrapinfo") or strings::has_suffix(name, ".args_stackmap") or strings::has_suffix(name, ".stkobj") {
        return 'F'
    }
    if strings::has_prefix(name, "type:") {
        return 'T'
    }
    return 0
}

function content_hash64(s: &LSym) -> goobj::Hash64Type {
    if content_hash_section(s) != 0 {
        panic("short hash of non-default-section sym " + s.name)
    }
    let b: goobj::Hash64Type = goobj::Hash64Type::zero()
    b[..].copy_from(s.p)
    return b
}

// Compute the content hash for a content-addressable symbol.
// We build a content hash based on its content and relocations.
// Depending on the category of the referenced symbol, we choose
// different hash algorithms such that the hash is globally
// consistent.
// - For referenced content-addressable symbol, its content hash
// is globally consistent.
// - For package symbol and builtin symbol, its local index is
// globally consistent.
// - For non-package symbol, its fully-expanded name is globally
// consistent. For now, we require we know the current package
// path so we can always expand symbol names. (Otherwise,
// symbols with relocations are not considered hashable.)
// For now, we assume there is no circular dependencies among
// hashed symbols.
function (mutable w: &Writer).content_hash(mutable s: &LSym) -> goobj::HashType {
    let h = hash::new32()
    let mutable tmp: [byte; 14] = ([byte; 14])::zero()
    binary::little_endian.put_uint64(tmp[..<8], s.size as uint64)
    tmp[8] = content_hash_section(s)
    h.write(tmp[..<9])
    if s.type == objabi::STEXT or s.type == objabi::STEXTFIPS {
        io::write_string(h, trim_inline_hash(s.name))
    }
    h.write(bytes::trim_right(s.p, "\x00"))
    for i in 0..<s.r.length() {
        let r = &s.r[i]
        binary::little_endian.put_uint32(tmp[..<4], r.off as uint32)
        tmp[4] = r.siz
        tmp[5] = r.type as uint8
        binary::little_endian.put_uint64(tmp[6..<14], r.add as uint64)
        h.write(tmp[..])
        let rs = r.sym
        if rs == nil {
            io::write_string(h, "nil symbol")
            continue
        }
        if rs == s {
            io::write_string(h, "self symbol")
            continue
        }
        when rs.pkg_idx is {
            goobj::PKG_IDX_HASHED64 => {
                h.write([0])
                let t = content_hash64(rs)
                h.write(t[..])
            }
            goobj::PKG_IDX_HASHED => {
                h.write([1])
                let t = w.content_hash(rs)
                h.write(t[..])
            }
            goobj::PKG_IDX_NONE => {
                h.write([2])
                io::write_string(h, rs.name)
            }
            goobj::PKG_IDX_BUILTIN => {
                h.write([3])
                binary::little_endian.put_uint32(tmp[..<4], rs.sym_idx as uint32)
                h.write(tmp[..<4])
            }
            goobj::PKG_IDX_SELF => {
                io::write_string(h, w.pkgpath)
                binary::little_endian.put_uint32(tmp[..<4], rs.sym_idx as uint32)
                h.write(tmp[..<4])
            }
            _ => {
                io::write_string(h, rs.pkg)
                binary::little_endian.put_uint32(tmp[..<4], rs.sym_idx as uint32)
                h.write(tmp[..<4])
            }
        }
    }
    let b: goobj::HashType = goobj::HashType::zero()
    b[..].copy_from(h.sum(nil))
    return b
}

function make_sym_ref(mutable s: &LSym) -> goobj::SymRef {
    if s == nil {
        return goobj::SymRef {}
    }
    if s.pkg_idx == 0 or not s.attribute.indexed() {
        fmt::printf("unindexed symbol reference: %v\n", s)
        panic("unindexed symbol reference")
    }
    return goobj::SymRef { pkg_idx: s.pkg_idx as uint32, sym_idx: s.sym_idx as uint32 }
}

export function (mutable w: &Writer).reloc(r: &Reloc) {
    let mutable o = &w.tmp_reloc
    o.set_off(r.off)
    o.set_siz(r.siz)
    o.set_type(r.type as uint16)
    o.set_add(r.add)
    o.set_sym(make_sym_ref(r.sym))
    o.write(w.writer)
}

function (mutable w: &Writer).aux1(typ: uint8, rs: &LSym) {
    let mutable o = &w.tmp_aux
    o.set_type(typ)
    o.set_sym(make_sym_ref(rs))
    o.write(w.writer)
}

export function (mutable w: &Writer).aux(mutable s: &LSym) {
    if s.gotype != nil {
        w.aux1(goobj::AUX_GOTYPE, s.gotype)
    }
    {
        let fn = s.func()
        if fn != nil {
            w.aux1(goobj::AUX_FUNC_INFO, fn.func_info_sym)
            for d in fn.pcln.funcdata {
                w.aux1(goobj::AUX_FUNCDATA, d)
            }
            if fn.dwarf_info_sym != nil and fn.dwarf_info_sym.size != 0 {
                w.aux1(goobj::AUX_DWARF_INFO, fn.dwarf_info_sym)
            }
            if fn.dwarf_loc_sym != nil and fn.dwarf_loc_sym.size != 0 {
                w.aux1(goobj::AUX_DWARF_LOC, fn.dwarf_loc_sym)
            }
            if fn.dwarf_ranges_sym != nil and fn.dwarf_ranges_sym.size != 0 {
                w.aux1(goobj::AUX_DWARF_RANGES, fn.dwarf_ranges_sym)
            }
            if fn.dwarf_debug_lines_sym != nil and fn.dwarf_debug_lines_sym.size != 0 {
                w.aux1(goobj::AUX_DWARF_LINES, fn.dwarf_debug_lines_sym)
            }
            if fn.pcln.pcsp != nil and fn.pcln.pcsp.size != 0 {
                w.aux1(goobj::AUX_PCSP, fn.pcln.pcsp)
            }
            if fn.pcln.pcfile != nil and fn.pcln.pcfile.size != 0 {
                w.aux1(goobj::AUX_PCFILE, fn.pcln.pcfile)
            }
            if fn.pcln.pcline != nil and fn.pcln.pcline.size != 0 {
                w.aux1(goobj::AUX_PCLINE, fn.pcln.pcline)
            }
            if fn.pcln.pcinline != nil and fn.pcln.pcinline.size != 0 {
                w.aux1(goobj::AUX_PCINLINE, fn.pcln.pcinline)
            }
            if fn.seh_unwind_info_sym != nil and fn.seh_unwind_info_sym.size != 0 {
                w.aux1(goobj::AUX_SEH_UNWIND_INFO, fn.seh_unwind_info_sym)
            }
            for pc_sym in fn.pcln.pcdata {
                w.aux1(goobj::AUX_PCDATA, pc_sym)
            }
            if fn.wasm_import != nil {
                if fn.wasm_import.aux_sym.size == 0 {
                    panic("wasmimport aux sym must have non-zero size")
                }
                w.aux1(goobj::AUX_WASM_IMPORT, fn.wasm_import.aux_sym)
            }
            if fn.wasm_export != nil {
                w.aux1(goobj::AUX_WASM_TYPE, fn.wasm_export.aux_sym)
            }
        } else {
            {
                let v = s.var_info()
                if v != nil {
                    if v.dwarf_info_sym != nil and v.dwarf_info_sym.size != 0 {
                        w.aux1(goobj::AUX_DWARF_INFO, v.dwarf_info_sym)
                    }
                }
            }
        }
    }
}

// Emits flags of referenced indexed symbols.
function (mutable w: &Writer).ref_flags() {
    let mutable seen = ({&LSym: boolean})::new()
    w.ctxt.traverse_syms(TRAVERSE_REFS, function(mutable rs: &LSym) {
        when rs.pkg_idx is {
            goobj::PKG_IDX_NONE | goobj::PKG_IDX_HASHED64 | goobj::PKG_IDX_HASHED | goobj::PKG_IDX_BUILTIN | goobj::PKG_IDX_SELF => {
                return
            }
            goobj::PKG_IDX_INVALID => {
                panic("unindexed symbol reference")
            }
        }
        if seen[rs] {
            return
        }
        seen[rs] = true
        let symref = make_sym_ref(rs)
        let mutable flag2 = 0 as uint8
        if rs.attribute.used_in_iface() {
            flag2 |= goobj::SYM_FLAG_USED_IN_IFACE
        }
        if flag2 == 0 {
            return
        }
        let mutable o = &w.tmp_ref_flags
        o.set_sym(symref)
        o.set_flag2(flag2)
        o.write(w.writer)
    })
}

// Emits names of referenced indexed symbols, used by tools (objdump, nm)
// only.
function (mutable w: &Writer).ref_names() {
    if w.ctxt.flag_no_ref_name {
        return
    }
    let mutable seen = ({&LSym: boolean})::new()
    w.ctxt.traverse_syms(TRAVERSE_REFS, function(rs: &LSym) {
        when rs.pkg_idx is {
            goobj::PKG_IDX_NONE | goobj::PKG_IDX_HASHED64 | goobj::PKG_IDX_HASHED | goobj::PKG_IDX_BUILTIN | goobj::PKG_IDX_SELF => {
                return
            }
            goobj::PKG_IDX_INVALID => {
                panic("unindexed symbol reference")
            }
        }
        if seen[rs] {
            return
        }
        seen[rs] = true
        let symref = make_sym_ref(rs)
        let mutable o = &w.tmp_ref_name
        o.set_sym(symref)
        o.set_name(rs.name, w.writer)
        o.write(w.writer)
    })
}

// return the number of aux symbols s have.
function n_aux_sym(mutable s: &LSym) -> integer {
    let mutable n = 0
    if s.gotype != nil {
        n += 1
    }
    {
        let fn = s.func()
        if fn != nil {
            n += 1 + fn.pcln.funcdata.length()
            if fn.dwarf_info_sym != nil and fn.dwarf_info_sym.size != 0 {
                n += 1
            }
            if fn.dwarf_loc_sym != nil and fn.dwarf_loc_sym.size != 0 {
                n += 1
            }
            if fn.dwarf_ranges_sym != nil and fn.dwarf_ranges_sym.size != 0 {
                n += 1
            }
            if fn.dwarf_debug_lines_sym != nil and fn.dwarf_debug_lines_sym.size != 0 {
                n += 1
            }
            if fn.pcln.pcsp != nil and fn.pcln.pcsp.size != 0 {
                n += 1
            }
            if fn.pcln.pcfile != nil and fn.pcln.pcfile.size != 0 {
                n += 1
            }
            if fn.pcln.pcline != nil and fn.pcln.pcline.size != 0 {
                n += 1
            }
            if fn.pcln.pcinline != nil and fn.pcln.pcinline.size != 0 {
                n += 1
            }
            if fn.seh_unwind_info_sym != nil and fn.seh_unwind_info_sym.size != 0 {
                n += 1
            }
            n += fn.pcln.pcdata.length()
            if fn.wasm_import != nil {
                if fn.wasm_import.aux_sym == nil or fn.wasm_import.aux_sym.size == 0 {
                    panic("wasmimport aux sym must exist and have non-zero size")
                }
                n += 1
            }
            if fn.wasm_export != nil {
                n += 1
            }
        } else {
            {
                let v = s.var_info()
                if v != nil {
                    if v.dwarf_info_sym != nil and v.dwarf_info_sym.size != 0 {
                        n += 1
                    }
                }
            }
        }
    }
    return n
}

// generate symbols for FuncInfo.
function gen_func_info_syms(mutable ctxt: &Link) {
    let mutable infosyms = ([&LSym])::with_capacity(ctxt.text.length())
    let mutable b = bytes::Buffer {}
    let mutable symidx = ctxt.defs.length() as int32
    for s in ctxt.text {
        let mutable fn = s.func()
        if fn == nil {
            continue
        }
        let mutable o = goobj::FuncInfo {
            args: fn.args as uint32,
            locals: fn.locals as uint32,
            func_id: fn.func_id,
            func_flag: fn.func_flag,
            start_line: fn.start_line,
        }
        let pc = &fn.pcln
        let mutable i = 0
        o.file = ([goobj::CUFileIndex])::with_length(pc.used_files.length())
        for f in pc.used_files.keys() {
            o.file[i] = f
            i += 1
        }
        sort::slice(o.file, function(i: integer, j: integer) -> boolean {
            return o.file[i] < o.file[j]
        })
        o.inl_tree = ([goobj::InlTreeNode])::with_length(pc.inl_tree.nodes.length())
        for (i, inl) in pc.inl_tree.nodes {
            let (f, l) = ctxt.get_file_index_and_line(inl.pos)
            o.inl_tree[i] = goobj::InlTreeNode {
                parent: inl.parent as int32,
                file: f as goobj::CUFileIndex,
                line: l,
                func: make_sym_ref(inl.func),
                parent_pc: inl.parent_pc,
            }
        }
        o.write(&b)
        let p = b.bytes()
        let mutable isym = &LSym {
            type: objabi::SDATA,
            pkg_idx: goobj::PKG_IDX_SELF,
            sym_idx: symidx,
            p: (nil as [byte]).extend(p),
            size: p.length() as int64,
        }
        isym.attribute.set(ATTR_INDEXED, true)
        symidx += 1
        infosyms = infosyms.appending(isym)
        fn.func_info_sym = isym
        b.reset()
        let mutable auxsyms: [&LSym] = [fn.dwarf_ranges_sym, fn.dwarf_loc_sym, fn.dwarf_debug_lines_sym, fn.dwarf_info_sym]
        {
            let wi = fn.wasm_import
            if wi != nil {
                auxsyms = auxsyms.appending(wi.aux_sym)
            }
        }
        {
            let we = fn.wasm_export
            if we != nil {
                auxsyms = auxsyms.appending(we.aux_sym)
            }
        }
        for s in auxsyms {
            if s == nil or s.size == 0 {
                continue
            }
            if s.attribute.on_list() {
                panic("a symbol is added to defs multiple times")
            }
            s.pkg_idx = goobj::PKG_IDX_SELF
            s.sym_idx = symidx
            s.attribute.set(ATTR_INDEXED, true)
            s.attribute.set(ATTR_ON_LIST, true)
            symidx += 1
            infosyms = infosyms.appending(s)
        }
    }
    ctxt.defs = ctxt.defs.extend(infosyms)
}

function write_aux_sym_debug(mutable ctxt: &Link, par: &LSym, aux: &LSym) {
    when aux.type is {
        objabi::SDWARFLOC | objabi::SDWARFFCN | objabi::SDWARFABSFCN | objabi::SDWARFLINES | objabi::SDWARFRANGE | objabi::SDWARFVAR => {
        }
        _ => {
            return
        }
    }
    ctxt.write_sym_debug_named(aux, "aux for " + par.name)
}

function debug_asm_emit(mutable ctxt: &Link) {
    if ctxt.debugasm > 0 {
        ctxt.traverse_syms(TRAVERSE_DEFS, ctxt.write_sym_debug)
        if ctxt.debugasm > 1 {
            let fn = function(par: &LSym, aux: &LSym) {
                write_aux_sym_debug(ctxt, par, aux)
            }
            ctxt.traverse_aux_syms(TRAVERSE_AUX, fn)
        }
    }
}

function (mutable ctxt: &Link).write_sym_debug(s: &LSym) {
    ctxt.write_sym_debug_named(s, s.name)
}

function (mutable ctxt: &Link).write_sym_debug_named(mutable s: &LSym, name: string) {
    let mutable ver = ""
    if ctxt.debugasm > 1 {
        ver = fmt::sprintf("<%d>", s.attribute.abi())
        if ctxt.debugasm > 2 {
            ver += fmt::sprintf("<idx %d %d>", s.pkg_idx, s.sym_idx)
        }
    }
    fmt::fprintf(ctxt.bso, "%s%s ", name, ver)
    if s.type != 0 {
        fmt::fprintf(ctxt.bso, "%v ", s.type)
    }
    if s.attribute.static() {
        fmt::fprint(ctxt.bso, "static ")
    }
    if s.attribute.duplicate_ok() {
        fmt::fprintf(ctxt.bso, "dupok ")
    }
    if s.attribute.c_func() {
        fmt::fprintf(ctxt.bso, "cfunc ")
    }
    if s.attribute.no_split() {
        fmt::fprintf(ctxt.bso, "nosplit ")
    }
    if s.func() != nil and s.func().func_flag & abi::FUNC_FLAG_TOP_FRAME != 0 {
        fmt::fprintf(ctxt.bso, "topframe ")
    }
    if s.func() != nil and s.func().func_flag & abi::FUNC_FLAG_ASM != 0 {
        fmt::fprintf(ctxt.bso, "asm ")
    }
    fmt::fprintf(ctxt.bso, "size=%d align=%#x", s.size, s.align)
    if s.type.is_text() {
        let fn = s.func()
        fmt::fprintf(ctxt.bso, " args=%#x locals=%#x funcid=%#x", fn.args as uint64, fn.locals as uint64, fn.func_id as uint64)
        if s.attribute.leaf() {
            fmt::fprintf(ctxt.bso, " leaf")
        }
    }
    fmt::fprintf(ctxt.bso, "\n")
    if s.type.is_text() {
        {
            let mutable p = s.func().text
            while p != nil {
                fmt::fprintf(ctxt.bso, "\t%#04x ", p.pc as integer as uint)
                if ctxt.debugasm > 1 {
                    io::write_string(ctxt.bso, p.string())
                } else {
                    p.innermost_string(ctxt.bso)
                }
                fmt::fprintln(ctxt.bso)
                p = p.link
            }
        }
    }
    {
        let mutable i = 0
        while i < s.p.length() {
            fmt::fprintf(ctxt.bso, "\t%#04x", i as uint)
            let mutable j = i
            while j < i + 16 and j < s.p.length() {
                fmt::fprintf(ctxt.bso, " %02x", s.p[j])
                j += 1
            }
            while j < i + 16 {
                fmt::fprintf(ctxt.bso, "   ")
                j += 1
            }
            fmt::fprintf(ctxt.bso, "  ")
            {
                j = i
                while j < i + 16 and j < s.p.length() {
                    let c = s.p[j] as integer
                    let mutable b = '.' as byte
                    if ' ' <= c and c <= 0x7e {
                        b = c as byte
                    }
                    ctxt.bso.write_byte(b)
                    j += 1
                }
            }
            fmt::fprintf(ctxt.bso, "\n")
            i += 16
        }
    }
    slices::sort_func(s.r, reloc_by_off_cmp)
    for r in s.r {
        let mutable name = ""
        let mutable ver = ""
        if r.sym != nil {
            name = r.sym.name
            if ctxt.debugasm > 1 {
                ver = fmt::sprintf("<%d>", r.sym.attribute.abi())
            }
        } else if r.type == objabi::R_TLS_LE {
            name = "TLS"
        }
        if ctxt.arch.arch.in_family(sys::ARM, sys::PPC64) {
            fmt::fprintf(ctxt.bso, "\trel %d+%d t=%v %s%s+%x\n", r.off as integer, r.siz, r.type, name, ver, r.add as uint64)
        } else {
            fmt::fprintf(ctxt.bso, "\trel %d+%d t=%v %s%s+%d\n", r.off as integer, r.siz, r.type, name, ver, r.add)
        }
    }
}

// reloc_by_off_cmp compare relocations by their offsets.
function reloc_by_off_cmp(x: Reloc, y: Reloc) -> integer {
    return cmp::compare(x.off, y.off)
}
