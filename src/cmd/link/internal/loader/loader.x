// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/link/internal/loader/loader.x
module loader

import bytes
import cmd.internal.bio
import cmd.internal.goobj
import cmd.internal.obj
import cmd.internal.objabi
import cmd.internal.sys
import cmd.link.internal.sym
import debug.elf
import fmt
import internal.abi
import internal.buildcfg
import io
import iter
import log
import math.bits
import os
import sort
import strings
import unsafe as _

// Sym encapsulates a global symbol index, used to identify a specific
// Go symbol. The 0-valued Sym is corresponds to an invalid symbol.
export alias Sym = sym::LoaderSym

// Relocs encapsulates the set of relocations on a given symbol; an
// instance of this type is returned by the Loader Relocs() method.
export struct Relocs {
    rs: [goobj::Reloc],
    li: uint32,
    r: &OReader,
    l: &Loader,
}

// ExtReloc contains the payload for an external relocation.
export struct ExtReloc {
    export xsym: Sym,
    export xadd: int64,
    export type: objabi::RelocType,
    export size: uint8,
}

// Reloc holds a "handle" to access a relocation record from an
// object file.
export struct Reloc {
    export reloc: &goobj::Reloc,
    r: &OReader,
    l: &Loader,
}

export function (self_recv: Reloc).add() -> int64 {
    return self_recv.reloc.add()
}

export function (self_recv: Reloc).off() -> int32 {
    return self_recv.reloc.off()
}

export function (self_recv: Reloc).set(off: int32, size: byte, typ: uint16, add: int64, sym: goobj::SymRef) {
    self_recv.reloc.set(off, size, typ, add, sym)
}

export function (self_recv: Reloc).set_add(x: int64) {
    self_recv.reloc.set_add(x)
}

export function (self_recv: Reloc).set_off(x: int32) {
    self_recv.reloc.set_off(x)
}

export function (self_recv: Reloc).set_siz(x: byte) {
    self_recv.reloc.set_siz(x)
}

export function (self_recv: Reloc).siz() -> byte {
    return self_recv.reloc.siz()
}

export function (self_recv: Reloc).write(w: &goobj::Writer) {
    self_recv.reloc.write(w)
}

export function (mutable rel: Reloc).type() -> objabi::RelocType {
    return (rel.reloc.type() as objabi::RelocType) & ~objabi::R_WEAK
}

export function (mutable rel: Reloc).weak() -> boolean {
    return (rel.reloc.type() as objabi::RelocType) & objabi::R_WEAK != 0
}

export function (mutable rel: Reloc).set_type(t: objabi::RelocType) {
    rel.reloc.set_type(t as uint16)
}

export function (mutable rel: Reloc).sym() -> Sym {
    return rel.l.resolve(rel.r, rel.reloc.sym())
}

export function (mutable rel: Reloc).set_sym(s: Sym) {
    rel.reloc.set_sym(goobj::SymRef { pkg_idx: 0, sym_idx: s as uint32 })
}

export function (mutable rel: Reloc).is_marker() -> boolean {
    return rel.reloc.siz() == 0
}

// Aux holds a "handle" to access an aux symbol record from an
// object file.
export struct Aux {
    export aux: &goobj::Aux,
    r: &OReader,
    l: &Loader,
}

export function (self_recv: Aux).set_sym(x: goobj::SymRef) {
    self_recv.aux.set_sym(x)
}

export function (self_recv: Aux).set_type(x: byte) {
    self_recv.aux.set_type(x)
}

export function (self_recv: Aux).type() -> byte {
    return self_recv.aux.type()
}

export function (self_recv: Aux).write(w: &goobj::Writer) {
    self_recv.aux.write(w)
}

export function (mutable a: Aux).sym() -> Sym {
    return a.l.resolve(a.r, a.aux.sym())
}

// OReader is a wrapper type of obj.Reader, along with some
// extra information.
struct OReader {
    export reader: &goobj::Reader,
    unit: &sym::CompilationUnit,
    version: integer,
    pkgprefix: string,
    syms: [Sym],
    pkg_field: [uint32],
    ndef: integer,
    nhashed64def: integer,
    nhasheddef: integer,
    objidx: uint32,
}

export function (self_recv: OReader).autolib() -> [goobj::ImportedPkg] {
    return self_recv.reader.autolib()
}

export function (self_recv: OReader).aux(i: uint32, j: integer) -> &goobj::Aux {
    return self_recv.reader.aux(i, j)
}

export function (self_recv: OReader).aux_off(i: uint32, j: integer) -> uint32 {
    return self_recv.reader.aux_off(i, j)
}

export function (self_recv: OReader).auxs(i: uint32) -> [goobj::Aux] {
    return self_recv.reader.auxs(i)
}

export function (self_recv: OReader).bytes_at(off: uint32, len: integer) -> [byte] {
    return self_recv.reader.bytes_at(off, len)
}

export function (self_recv: OReader).data(i: uint32) -> [byte] {
    return self_recv.reader.data(i)
}

export function (self_recv: OReader).data_off(i: uint32) -> uint32 {
    return self_recv.reader.data_off(i)
}

export function (self_recv: OReader).data_size(i: uint32) -> integer {
    return self_recv.reader.data_size(i)
}

export function (self_recv: OReader).data_string(i: uint32) -> string {
    return self_recv.reader.data_string(i)
}

export function (self_recv: OReader).file(i: integer) -> string {
    return self_recv.reader.file(i)
}

export function (self_recv: OReader).fingerprint() -> goobj::FingerprintType {
    return self_recv.reader.fingerprint()
}

export function (self_recv: OReader).flags() -> uint32 {
    return self_recv.reader.flags()
}

export function (self_recv: OReader).from_assembly() -> boolean {
    return self_recv.reader.from_assembly()
}

export function (self_recv: OReader).hash(i: uint32) -> &goobj::HashType {
    return self_recv.reader.hash(i)
}

export function (self_recv: OReader).hash64(i: uint32) -> uint64 {
    return self_recv.reader.hash64(i)
}

export function (self_recv: OReader).n_aux(i: uint32) -> integer {
    return self_recv.reader.n_aux(i)
}

export function (self_recv: OReader).n_file() -> integer {
    return self_recv.reader.n_file()
}

export function (self_recv: OReader).n_hashed64def() -> integer {
    return self_recv.reader.n_hashed64def()
}

export function (self_recv: OReader).n_hasheddef() -> integer {
    return self_recv.reader.n_hasheddef()
}

export function (self_recv: OReader).n_nonpkgdef() -> integer {
    return self_recv.reader.n_nonpkgdef()
}

export function (self_recv: OReader).n_nonpkgref() -> integer {
    return self_recv.reader.n_nonpkgref()
}

export function (self_recv: OReader).n_pkg() -> integer {
    return self_recv.reader.n_pkg()
}

export function (self_recv: OReader).n_ref_flags() -> integer {
    return self_recv.reader.n_ref_flags()
}

export function (self_recv: OReader).n_ref_name() -> integer {
    return self_recv.reader.n_ref_name()
}

export function (self_recv: OReader).n_reloc(i: uint32) -> integer {
    return self_recv.reader.n_reloc(i)
}

export function (self_recv: OReader).n_sym() -> integer {
    return self_recv.reader.n_sym()
}

export function (self_recv: OReader).pkg(i: integer) -> string {
    return self_recv.reader.pkg(i)
}

export function (self_recv: OReader).pkglist() -> [string] {
    return self_recv.reader.pkglist()
}

export function (self_recv: OReader).read_only() -> boolean {
    return self_recv.reader.read_only()
}

export function (self_recv: OReader).ref_flags(i: integer) -> &goobj::RefFlags {
    return self_recv.reader.ref_flags(i)
}

export function (self_recv: OReader).ref_name(i: integer) -> &goobj::RefName {
    return self_recv.reader.ref_name(i)
}

export function (self_recv: OReader).reloc(i: uint32, j: integer) -> &goobj::Reloc {
    return self_recv.reader.reloc(i, j)
}

export function (self_recv: OReader).reloc_off(i: uint32, j: integer) -> uint32 {
    return self_recv.reader.reloc_off(i, j)
}

export function (self_recv: OReader).relocs(i: uint32) -> [goobj::Reloc] {
    return self_recv.reader.relocs(i)
}

export function (self_recv: OReader).shared() -> boolean {
    return self_recv.reader.shared()
}

export function (self_recv: OReader).std() -> boolean {
    return self_recv.reader.std()
}

export function (self_recv: OReader).string_at(off: uint32, len: uint32) -> string {
    return self_recv.reader.string_at(off, len)
}

export function (self_recv: OReader).string_ref(off: uint32) -> string {
    return self_recv.reader.string_ref(off)
}

export function (self_recv: OReader).sym(i: uint32) -> &goobj::Sym {
    return self_recv.reader.sym(i)
}

export function (self_recv: OReader).sym_off(i: uint32) -> uint32 {
    return self_recv.reader.sym_off(i)
}

export function (self_recv: OReader).unlinkable() -> boolean {
    return self_recv.reader.unlinkable()
}

// Total number of defined symbols (package symbols, hashed symbols, and
// non-package symbols).
export function (mutable r: &OReader).n_alldef() -> integer {
    return r.ndef + r.nhashed64def + r.nhasheddef + r.reader.n_nonpkgdef()
}

// whether the symbol at local index li is a content hashed symbol
export function (r: &OReader).is_content_hashed(li: uint32) -> boolean {
    let start = (r.ndef + r.nhashed64def) as uint32
    let end = start + (r.nhasheddef as uint32)
    return start <= li and li < end
}

// ObjSym represents a symbol in an object file. It is a tuple of
// the object and the symbol's local index.
// For external symbols, objidx is the index of l.extReader (extObj),
// s is its index into the payload array.
// {0, 0} represents the nil symbol.
struct ObjSym {
    objidx: uint32,
    s: uint32,
}

struct NameVer {
    name: string,
    v: integer,
}

export type Bitmap = [uint32]

// set the i-th bit.
export function (mutable bm: Bitmap).set(i: Sym) {
    let n = (i as uint) / 32
    let r = (i as uint) % 32
    bm[n] |= 1 << r
}

// unset the i-th bit.
export function (mutable bm: Bitmap).unset(i: Sym) {
    let n = (i as uint) / 32
    let r = (i as uint) % 32
    bm[n] &= ~(1 << r)
}

// whether the i-th bit is set.
export function (bm: Bitmap).has(i: Sym) -> boolean {
    let n = (i as uint) / 32
    let r = (i as uint) % 32
    return bm[n] & (1 << r) != 0
}

// return current length of bitmap in bits.
export function (bm: Bitmap).len() -> integer {
    return bm.length() * 32
}

// return the number of bits set.
export function (bm: Bitmap).count() -> integer {
    let mutable s = 0
    for x in bm {
        s += bits::ones_count32(x)
    }
    return s
}

export function make_bitmap(n: integer) -> Bitmap {
    return Bitmap::with_length((n + 31) / 32)
}

// grow_bitmap insures that the specified bitmap has enough capacity,
// reallocating (doubling the size) if needed.
function grow_bitmap(req_len: integer, mutable b: Bitmap) -> Bitmap {
    let cur_len = b.len()
    if req_len > cur_len {
        b = b.extend(make_bitmap(req_len + 1 - cur_len))
    }
    return b
}

struct SymAndSize {
    sym: Sym,
    size: uint32,
}

// A Loader loads new object files and resolves indexed symbol references.
// Notes on the layout of global symbol index space:
// - Go object files are read before host object files; each Go object
// read adds its defined package symbols to the global index space.
// Nonpackage symbols are not yet added.
// - In loader.LoadNonpkgSyms, add non-package defined symbols and
// references in all object files to the global index space.
// - Host object file loading happens; the host object loader does a
// name/version lookup for each symbol it finds; this can wind up
// extending the external symbol index space range. The host object
// loader stores symbol payloads in loader.payloads using SymbolBuilder.
// - Each symbol gets a unique global index. For duplicated and
// overwriting/overwritten symbols, the second (or later) appearance
// of the symbol gets the same global index as the first appearance.
export struct Loader {
    objs: [&OReader],
    ext_start: Sym,
    builtin_syms: [Sym],
    obj_syms: [ObjSym],
    syms_by_name: [{string: Sym}; 2],
    ext_static_syms: {NameVer: Sym},
    ext_reader: &OReader,
    payload_batch: [ExtSymPayload],
    payloads: [&ExtSymPayload],
    values: [int64],
    sects: [&sym::Section],
    sym_sects: [uint16],
    align: [uint8],
    defer_return_tramp: {Sym: boolean},
    obj_by_pkg: {string: uint32},
    anon_version: integer,
    attr_reachable_field: Bitmap,
    attr_on_list_field: Bitmap,
    attr_local_field: Bitmap,
    attr_not_in_symbol_table_field: Bitmap,
    attr_used_in_iface_field: Bitmap,
    attr_special_field: Bitmap,
    attr_visibility_hidden_field: Bitmap,
    attr_duplicate_ok_field: Bitmap,
    attr_shared_field: Bitmap,
    attr_external_field: Bitmap,
    generated_syms: Bitmap,
    attr_read_only_field: {Sym: boolean},
    attr_cgo_export_dynamic_field: {Sym: struct {}},
    attr_cgo_export_static_field: {Sym: struct {}},
    outer: [Sym],
    sub: {Sym: Sym},
    dynimplib: {Sym: string},
    dynimpvers: {Sym: string},
    localentry: {Sym: uint8},
    extname: {Sym: string},
    elf_type: {Sym: elf::SymType},
    elf_sym: {Sym: int32},
    local_elf_sym: {Sym: int32},
    sym_pkg_field: {Sym: string},
    plt: {Sym: int32},
    got: {Sym: int32},
    dynid: {Sym: int32},
    weak_binding: {Sym: boolean},
    content_hashed: {Sym: boolean},
    reloc_variant_field: {RelocId: sym::RelocVariant},
    export reachparent: [Sym],
    export cgo_exports: {string: Sym},
    export wasm_exports: [Sym],
    size_fixups: [SymAndSize],
    flags: uint32,
    strict_dup_msgs: integer,
    error_reporter: &ErrorReporter,
    npkgsyms: integer,
    nhashedsyms: integer,
}

const PKG_DEF = 0

const HASHED64_DEF = 1

const HASHED_DEF = 2

const NON_PKG_DEF = 3

const NON_PKG_REF = 4

const NIL_OBJ = 0

const EXT_OBJ = 1

const GO_OBJ_START = 2

// ExtSymPayload holds the payload (data + relocations) for linker-synthesized
// external symbols (note that symbol value is stored in a separate slice).
struct ExtSymPayload {
    name: string,
    size: int64,
    ver: integer,
    kind: sym::SymKind,
    objidx: uint32,
    relocs: [goobj::Reloc],
    data: [byte],
    auxs: [goobj::Aux],
}

// Loader.flags
export const FLAG_STRICT_DUPS = 1

export const FLAG_CHECK_LINKNAME = 2

export function new_loader(flags: uint32, mutable reporter: &ErrorReporter) -> &Loader {
    let nbuiltin = goobj::n_builtin()
    let ext_reader = &OReader { objidx: EXT_OBJ }
    let ldr = &Loader {
        objs: [nil, ext_reader],
        obj_syms: ([ObjSym])::with_length_and_capacity(1, 1),
        ext_reader: ext_reader,
        syms_by_name: ([{string: Sym}; 2]) { ({string: Sym})::with_capacity(80000), ({string: Sym})::with_capacity(50000) },
        obj_by_pkg: ({string: uint32})::new(),
        sub: ({Sym: Sym})::new(),
        dynimplib: ({Sym: string})::new(),
        dynimpvers: ({Sym: string})::new(),
        localentry: ({Sym: uint8})::new(),
        extname: ({Sym: string})::new(),
        attr_read_only_field: ({Sym: boolean})::new(),
        elf_type: ({Sym: elf::SymType})::new(),
        elf_sym: ({Sym: int32})::new(),
        local_elf_sym: ({Sym: int32})::new(),
        sym_pkg_field: ({Sym: string})::new(),
        plt: ({Sym: int32})::new(),
        got: ({Sym: int32})::new(),
        dynid: ({Sym: int32})::new(),
        weak_binding: ({Sym: boolean})::new(),
        attr_cgo_export_dynamic_field: ({Sym: struct {}})::new(),
        attr_cgo_export_static_field: ({Sym: struct {}})::new(),
        defer_return_tramp: ({Sym: boolean})::new(),
        content_hashed: ({Sym: boolean})::new(),
        ext_static_syms: ({NameVer: Sym})::new(),
        builtin_syms: ([Sym])::with_length(nbuiltin),
        flags: flags,
        error_reporter: reporter,
        sects: [nil],
    }
    reporter.ldr = ldr
    return ldr
}

// Add object file r
function (mutable l: &Loader).add_obj(mutable pkg: string, r: &OReader) {
    pkg = objabi::path_to_prefix(pkg)
    {
        let (_, ok) = l.obj_by_pkg[pkg]
        if not ok {
            l.obj_by_pkg[pkg] = r.objidx
        }
    }
    l.objs = l.objs.appending(r)
}

// Add a symbol from an object file, return the global index.
// If the symbol already exist, it returns the index of that symbol.
function (mutable st: &LoadState).add_sym(name: string, ver: integer, mutable r: &OReader, li: uint32, kind: integer, mutable osym: &goobj::Sym) -> Sym {
    let mutable l = st.l
    if l.ext_start != 0 {
        panic("addSym called after external symbol is created")
    }
    let i = l.obj_syms.length() as Sym
    if i as integer != l.obj_syms.length() {
        panic("too many symbols")
    }
    let add_to_global = function() {
        l.obj_syms = l.obj_syms.appending(ObjSym { objidx: r.objidx, s: li })
    }
    if name == "" and kind != HASHED64_DEF and kind != HASHED_DEF {
        add_to_global()
        return i
    }
    if ver == r.version {
        add_to_global()
        return i
    }
    when kind is {
        PKG_DEF => {
            l.syms_by_name[ver][name] = i
            add_to_global()
            return i
        }
        HASHED64_DEF | HASHED_DEF => {
            let mutable check_hash: () -> (SymAndSize, boolean) = nil
            let mutable add_to_hash_map: (SymAndSize) -> unit = nil
            let mutable h64: uint64 = 0
            let mutable h: &goobj::HashType = nil
            if kind == HASHED64_DEF {
                check_hash = function() -> (SymAndSize, boolean) {
                    h64 = r.reader.hash64(li - (r.ndef as uint32))
                    let (s, existed) = st.hashed64_syms[h64]
                    return (s, existed)
                }
                add_to_hash_map = function(ss: SymAndSize) {
                    st.hashed64_syms[h64] = ss
                }
            } else {
                check_hash = function() -> (SymAndSize, boolean) {
                    h = r.reader.hash(li - ((r.ndef + r.nhashed64def) as uint32))
                    let (s, existed) = st.hashed_syms[*h]
                    return (s, existed)
                }
                add_to_hash_map = function(ss: SymAndSize) {
                    st.hashed_syms[*h] = ss
                }
            }
            let siz = osym.siz()
            {
                let (s, existed) = check_hash()
                if existed {
                    if siz > s.size {
                        l.obj_syms[s.sym] = ObjSym { objidx: r.objidx, s: li }
                        add_to_hash_map(SymAndSize { sym: s.sym, size: siz })
                    }
                    return s.sym
                }
            }
            add_to_hash_map(SymAndSize { sym: i, size: siz })
            add_to_global()
            return i
        }
    }
    let (oldi, existed) = l.syms_by_name[ver][name]
    if not existed {
        l.syms_by_name[ver][name] = i
        add_to_global()
        return i
    }
    let oldsz = l.sym_size(oldi)
    let sz = r.reader.sym(li).siz() as int64
    let (mutable oldr, oldli) = l.to_local(oldi)
    let mutable oldsym = oldr.reader.sym(oldli)
    if osym.dupok() {
        if oldsym.dupok() {
            if l.flags & FLAG_STRICT_DUPS != 0 {
                l.checkdup(name, r, li, oldi)
            }
            if oldsz < sz {
                l.obj_syms[oldi] = ObjSym { objidx: r.objidx, s: li }
            }
        }
        return oldi
    }
    if oldsym.dupok() {
        l.obj_syms[oldi] = ObjSym { objidx: r.objidx, s: li }
        return oldi
    }
    let oldtyp = sym::abi_sym_kind_to_sym_kind[oldsym.type() as objabi::SymKind]
    let newtyp = sym::abi_sym_kind_to_sym_kind[osym.type() as objabi::SymKind]
    let new_is_text = newtyp.is_text()
    let old_has_content = oldr.reader.data_size(oldli) != 0
    let new_has_content = r.reader.data_size(li) != 0
    let old_is_bss = oldtyp.is_data_inner() and not old_has_content
    let new_is_bss = newtyp.is_data_inner() and not new_has_content
    when {
        new_is_text and old_is_bss | new_has_content and old_is_bss | new_is_bss and old_is_bss and sz > oldsz => {
            l.obj_syms[oldi] = ObjSym { objidx: r.objidx, s: li }
            if oldsz > sz {
                l.size_fixups = l.size_fixups.appending(SymAndSize { sym: oldi, size: oldsz as uint32 })
            }
        }
        new_is_bss => {
            if sz > oldsz {
                l.size_fixups = l.size_fixups.appending(SymAndSize { sym: oldi, size: sz as uint32 })
            }
        }
        _ => {
            log::fatalf("duplicated definition of symbol %s, from %s (type %s size %d) and %s (type %s size %d)", name, r.unit.lib.pkg, newtyp, sz, oldr.unit.lib.pkg, oldtyp, oldsz)
        }
    }
    return oldi
}

// Loader.new_ext_sym creates a new external sym with the specified
// name/version.
function (mutable l: &Loader).new_ext_sym(name: string, ver: integer) -> Sym {
    let i = l.obj_syms.length() as Sym
    if i as integer != l.obj_syms.length() {
        panic("too many symbols")
    }
    if l.ext_start == 0 {
        l.ext_start = i
    }
    l.grow_values((i as integer) + 1)
    l.grow_outer((i as integer) + 1)
    l.grow_attr_bitmaps((i as integer) + 1)
    let pi = l.new_payload(name, ver)
    l.obj_syms = l.obj_syms.appending(ObjSym { objidx: l.ext_reader.objidx, s: pi as uint32 })
    l.ext_reader.syms = l.ext_reader.syms.appending(i)
    return i
}

// Loader.lookup_or_create_sym looks up the symbol with the specified name/version,
// returning its Sym index if found. If the lookup fails, a new external
// Sym will be created, entered into the lookup tables, and returned.
export function (mutable l: &Loader).lookup_or_create_sym(name: string, ver: integer) -> Sym {
    let mutable i = l.lookup(name, ver)
    if i != 0 {
        return i
    }
    i = l.new_ext_sym(name, ver)
    let static = ver >= sym::SYM_VER_STATIC or ver < 0
    if static {
        l.ext_static_syms[NameVer { name: name, v: ver }] = i
    } else {
        l.syms_by_name[ver][name] = i
    }
    return i
}

// Loader.add_cgo_export records a cgo-exported symbol in l.CgoExports.
// This table is used to identify the correct Go symbol ABI to use
// to resolve references from host objects (which don't have ABIs).
export function (mutable l: &Loader).add_cgo_export(s: Sym) {
    if l.cgo_exports == nil {
        l.cgo_exports = ({string: Sym})::new()
    }
    l.cgo_exports[l.sym_name(s)] = s
}

// Loader.lookup_or_create_cgo_export is like LookupOrCreateSym, but if ver
// indicates a global symbol, it uses the CgoExport table to determine
// the appropriate symbol version (ABI) to use. ver must be either 0
// or a static symbol version.
export function (mutable l: &Loader).lookup_or_create_cgo_export(name: string, ver: integer) -> Sym {
    if ver >= sym::SYM_VER_STATIC {
        return l.lookup_or_create_sym(name, ver)
    }
    if ver != 0 {
        panic("ver must be 0 or a static version")
    }
    {
        let (s, ok) = l.cgo_exports[name]
        if ok {
            return s
        }
    }
    return l.lookup_or_create_sym(name, 0)
}

export function (mutable l: &Loader).is_external(i: Sym) -> boolean {
    let (r, _) = l.to_local(i)
    return l.is_ext_reader(r)
}

function (l: &Loader).is_ext_reader(r: &OReader) -> boolean {
    return r == l.ext_reader
}

// For external symbol, return its index in the payloads array.
// XXX result is actually not a global index. We (ab)use the Sym type
// so we don't need conversion for accessing bitmaps.
function (mutable l: &Loader).ext_index(i: Sym) -> Sym {
    let (_, li) = l.to_local(i)
    return li as Sym
}

// Get a new payload for external symbol, return its index in
// the payloads array.
function (mutable l: &Loader).new_payload(name: string, ver: integer) -> integer {
    let pi = l.payloads.length()
    let mutable pp = l.alloc_payload()
    pp.name = name
    pp.ver = ver
    l.payloads = l.payloads.appending(pp)
    l.grow_ext_attr_bitmaps()
    return pi
}

// Loader.get_payload returns a pointer to the extSymPayload struct for an
// external symbol if the symbol has a payload. Will panic if the
// symbol in question is bogus (zero or not an external sym).
function (mutable l: &Loader).get_payload(i: Sym) -> &ExtSymPayload {
    if not l.is_external(i) {
        panic(fmt::sprintf("bogus symbol index %d in getPayload", i))
    }
    let pi = l.ext_index(i)
    return l.payloads[pi]
}

// Loader.alloc_payload allocates a new payload.
function (mutable l: &Loader).alloc_payload() -> &ExtSymPayload {
    let mutable batch = l.payload_batch
    if batch.length() == 0 {
        batch = ([ExtSymPayload])::with_length(1000)
    }
    let p = &batch[0]
    l.payload_batch = batch[1..]
    return p
}

export function (mutable ms: &ExtSymPayload).grow(siz: int64) {
    if siz as integer as int64 != siz {
        log::fatalf("symgrow size %d too long", siz)
    }
    if ms.data.length() as int64 >= siz {
        return
    }
    if ms.data.capacity() < siz as integer {
        let cl = ms.data.length()
        ms.data = ms.data.extend(([byte])::with_length((siz as integer) + 1 - cl))
        ms.data = ms.data[0..<cl]
    }
    ms.data = ms.data[..<siz]
}

// Convert a local index to a global index.
function (l: &Loader).to_global(r: &OReader, i: uint32) -> Sym {
    return r.syms[i]
}

// Convert a global index to a local index.
function (l: &Loader).to_local(i: Sym) -> (&OReader, uint32) {
    return (l.objs[l.obj_syms[i].objidx], l.obj_syms[i].s)
}

// Resolve a local symbol reference. Return global index.
function (mutable l: &Loader).resolve(r: &OReader, s: goobj::SymRef) -> Sym {
    let mutable rr: &OReader = nil
    {
        let p = s.pkg_idx
        when p is {
            goobj::PKG_IDX_INVALID => {
                if l.is_ext_reader(r) {
                    return s.sym_idx as Sym
                }
                if s.sym_idx != 0 {
                    panic("bad sym ref")
                }
                return 0
            }
            goobj::PKG_IDX_HASHED64 => {
                let i = (s.sym_idx as integer) + r.ndef
                return r.syms[i]
            }
            goobj::PKG_IDX_HASHED => {
                let i = (s.sym_idx as integer) + r.ndef + r.nhashed64def
                return r.syms[i]
            }
            goobj::PKG_IDX_NONE => {
                let i = (s.sym_idx as integer) + r.ndef + r.nhashed64def + r.nhasheddef
                return r.syms[i]
            }
            goobj::PKG_IDX_BUILTIN => {
                {
                    let bi = l.builtin_syms[s.sym_idx]
                    if bi != 0 {
                        return bi
                    }
                }
                l.report_missing_builtin(s.sym_idx as integer, r.unit.lib.pkg)
                return 0
            }
            goobj::PKG_IDX_SELF => {
                rr = r
            }
            _ => {
                rr = l.objs[r.pkg_field[p]]
            }
        }
    }
    return l.to_global(rr, s.sym_idx)
}

// Loader.report_missing_builtin issues an error in the case where we have a
// relocation against a runtime builtin whose definition is not found
// when the runtime package is built. The canonical example is
// "runtime.racefuncenter" -- currently if you do something like
// go build -gcflags=-race myprogram.go
// the compiler will insert calls to the builtin runtime.racefuncenter,
// but the version of the runtime used for linkage won't actually contain
// definitions of that symbol. See issue #42396 for details.
// As currently implemented, this is a fatal error. This has drawbacks
// in that if there are multiple missing builtins, the error will only
// cite the first one. On the plus side, terminating the link here has
// advantages in that we won't run the risk of panics or crashes later
// on in the linker due to R_CALL relocations with 0-valued target
// symbols.
function (l: &Loader).report_missing_builtin(bsym: integer, reflib: string) {
    let (bname, _) = goobj::builtin_name(bsym)
    log::fatalf("reference to undefined builtin %q from package %q", bname, reflib)
}

// Look up a symbol by name, return global index, or 0 if not found.
// This is more like Syms.ROLookup than Lookup -- it doesn't create
// new symbol.
export function (l: &Loader).lookup(name: string, ver: integer) -> Sym {
    if ver >= sym::SYM_VER_STATIC or ver < 0 {
        return l.ext_static_syms[NameVer { name: name, v: ver }]
    }
    return l.syms_by_name[ver][name]
}

// Check that duplicate symbols have same contents.
function (mutable l: &Loader).checkdup(name: string, mutable r: &OReader, li: uint32, dup: Sym) {
    let p = r.reader.data(li)
    let (mutable rdup, ldup) = l.to_local(dup)
    let pdup = rdup.reader.data(ldup)
    let mutable reason = "same length but different contents"
    if p.length() != pdup.length() {
        reason = fmt::sprintf("new length %d != old length %d", p.length(), pdup.length())
    } else if bytes::equal(p, pdup) {
        let szdup = l.sym_size(dup)
        let sz = r.reader.sym(li).siz() as int64
        if szdup == sz {
            return
        }
        reason = fmt::sprintf("different sizes: new size %d != old size %d", sz, szdup)
    }
    fmt::fprintf(os::stderr, "cmd/link: while reading object for '%v': duplicate symbol '%s', previous def at '%v', with mismatched payload: %s\n", r.unit.lib, name, rdup.unit.lib, reason)
    let allowed = strings::has_prefix(name, "go:info.go.interface") or strings::has_prefix(name, "go:info.go.builtin") or strings::has_prefix(name, "go:debuglines")
    if not allowed {
        l.strict_dup_msgs += 1
    }
}

export function (l: &Loader).n_strict_dup_msgs() -> integer {
    return l.strict_dup_msgs
}

// Number of total symbols.
export function (l: &Loader).n_sym() -> integer {
    return l.obj_syms.length()
}

// Number of defined Go symbols.
export function (l: &Loader).n_def() -> integer {
    return l.ext_start as integer
}

// Number of reachable symbols.
export function (l: &Loader).n_reachable_sym() -> integer {
    return l.attr_reachable_field.count()
}

// Returns the name of the i-th symbol.
export function (mutable l: &Loader).sym_name(i: Sym) -> string {
    if l.is_external(i) {
        let pp = l.get_payload(i)
        return pp.name
    }
    let (mutable r, li) = l.to_local(i)
    if r == nil {
        return "?"
    }
    return r.reader.sym(li).name(r.reader)
}

// Returns the version of the i-th symbol.
export function (mutable l: &Loader).sym_version(i: Sym) -> integer {
    if l.is_external(i) {
        let pp = l.get_payload(i)
        return pp.ver
    }
    let (mutable r, li) = l.to_local(i)
    return abi_to_ver(r.reader.sym(li).abi(), r.version)
}

export function (mutable l: &Loader).is_content_hashed(i: Sym) -> boolean {
    if l.is_external(i) {
        return l.content_hashed[i]
    }
    let (mutable r, li) = l.to_local(i)
    return r.is_content_hashed(li)
}

export function (mutable l: &Loader).is_file_local(i: Sym) -> boolean {
    return l.sym_version(i) >= sym::SYM_VER_STATIC
}

// Loader.is_from_assembly returns true if this symbol is derived from an
// object file generated by the Go assembler.
export function (mutable l: &Loader).is_from_assembly(i: Sym) -> boolean {
    if l.is_external(i) {
        let pp = l.get_payload(i)
        if pp.objidx != 0 {
            let mutable r = l.objs[pp.objidx]
            return r.reader.from_assembly()
        }
        return false
    }
    let (mutable r, _) = l.to_local(i)
    return r.reader.from_assembly()
}

// Returns the type of the i-th symbol.
export function (mutable l: &Loader).sym_type(i: Sym) -> sym::SymKind {
    if l.is_external(i) {
        let pp = l.get_payload(i)
        if pp != nil {
            return pp.kind
        }
        return 0
    }
    let (mutable r, li) = l.to_local(i)
    return sym::abi_sym_kind_to_sym_kind[r.reader.sym(li).type() as objabi::SymKind]
}

// Returns the attributes of the i-th symbol.
export function (mutable l: &Loader).sym_attr(i: Sym) -> uint8 {
    if l.is_external(i) {
        return 0
    }
    let (mutable r, li) = l.to_local(i)
    return r.reader.sym(li).flag()
}

// Returns the size of the i-th symbol.
export function (mutable l: &Loader).sym_size(i: Sym) -> int64 {
    if l.is_external(i) {
        let pp = l.get_payload(i)
        return pp.size
    }
    let (mutable r, li) = l.to_local(i)
    return r.reader.sym(li).siz() as int64
}

// Loader.attr_reachable returns true for symbols that are transitively
// referenced from the entry points. Unreachable symbols are not
// written to the output.
export function (l: &Loader).attr_reachable(i: Sym) -> boolean {
    return l.attr_reachable_field.has(i)
}

// Loader.set_attr_reachable sets the reachability property for a symbol (see
// AttrReachable).
export function (l: &Loader).set_attr_reachable(i: Sym, v: boolean) {
    if v {
        l.attr_reachable_field.set(i)
    } else {
        l.attr_reachable_field.unset(i)
    }
}

// Loader.attr_on_list returns true for symbols that are on some list (such as
// the list of all text symbols, or one of the lists of data symbols)
// and is consulted to avoid bugs where a symbol is put on a list
// twice.
export function (l: &Loader).attr_on_list(i: Sym) -> boolean {
    return l.attr_on_list_field.has(i)
}

// Loader.set_attr_on_list sets the "on list" property for a symbol (see
// AttrOnList).
export function (l: &Loader).set_attr_on_list(i: Sym, v: boolean) {
    if v {
        l.attr_on_list_field.set(i)
    } else {
        l.attr_on_list_field.unset(i)
    }
}

// Loader.attr_local returns true for symbols that are only visible within the
// module (executable or shared library) being linked. This attribute
// is applied to thunks and certain other linker-generated symbols.
export function (l: &Loader).attr_local(i: Sym) -> boolean {
    return l.attr_local_field.has(i)
}

// Loader.set_attr_local the "local" property for a symbol (see AttrLocal above).
export function (l: &Loader).set_attr_local(i: Sym, v: boolean) {
    if v {
        l.attr_local_field.set(i)
    } else {
        l.attr_local_field.unset(i)
    }
}

// Loader.attr_used_in_iface returns true for a type symbol that is used in
// an interface.
export function (l: &Loader).attr_used_in_iface(i: Sym) -> boolean {
    return l.attr_used_in_iface_field.has(i)
}

export function (l: &Loader).set_attr_used_in_iface(i: Sym, v: boolean) {
    if v {
        l.attr_used_in_iface_field.set(i)
    } else {
        l.attr_used_in_iface_field.unset(i)
    }
}

// Loader.sym_addr checks that a symbol is reachable, and returns its value.
export function (mutable l: &Loader).sym_addr(i: Sym) -> int64 {
    if not l.attr_reachable(i) {
        panic("unreachable symbol in symaddr")
    }
    return l.values[i]
}

// Loader.attr_not_in_symbol_table returns true for symbols that should not be
// added to the symbol table of the final generated load module.
export function (l: &Loader).attr_not_in_symbol_table(i: Sym) -> boolean {
    return l.attr_not_in_symbol_table_field.has(i)
}

// Loader.set_attr_not_in_symbol_table the "not in symtab" property for a symbol
// (see AttrNotInSymbolTable above).
export function (l: &Loader).set_attr_not_in_symbol_table(i: Sym, v: boolean) {
    if v {
        l.attr_not_in_symbol_table_field.set(i)
    } else {
        l.attr_not_in_symbol_table_field.unset(i)
    }
}

// Loader.attr_visibility_hidden symbols returns true for ELF symbols with
// visibility set to STV_HIDDEN. They become local symbols in
// the final executable. Only relevant when internally linking
// on an ELF platform.
export function (mutable l: &Loader).attr_visibility_hidden(i: Sym) -> boolean {
    if not l.is_external(i) {
        return false
    }
    return l.attr_visibility_hidden_field.has(l.ext_index(i))
}

// Loader.set_attr_visibility_hidden sets the "hidden visibility" property for a
// symbol (see AttrVisibilityHidden).
export function (mutable l: &Loader).set_attr_visibility_hidden(i: Sym, v: boolean) {
    if not l.is_external(i) {
        panic("tried to set visibility attr on non-external symbol")
    }
    if v {
        l.attr_visibility_hidden_field.set(l.ext_index(i))
    } else {
        l.attr_visibility_hidden_field.unset(l.ext_index(i))
    }
}

// Loader.attr_duplicate_ok returns true for a symbol that can be present in
// multiple object files.
export function (mutable l: &Loader).attr_duplicate_ok(i: Sym) -> boolean {
    if not l.is_external(i) {
        let (mutable r, li) = l.to_local(i)
        return r.reader.sym(li).dupok()
    }
    return l.attr_duplicate_ok_field.has(l.ext_index(i))
}

// Loader.set_attr_duplicate_ok sets the "duplicate OK" property for an external
// symbol (see AttrDuplicateOK).
export function (mutable l: &Loader).set_attr_duplicate_ok(i: Sym, v: boolean) {
    if not l.is_external(i) {
        panic("tried to set dupok attr on non-external symbol")
    }
    if v {
        l.attr_duplicate_ok_field.set(l.ext_index(i))
    } else {
        l.attr_duplicate_ok_field.unset(l.ext_index(i))
    }
}

// Loader.attr_shared returns true for symbols compiled with the -shared option.
export function (mutable l: &Loader).attr_shared(i: Sym) -> boolean {
    if not l.is_external(i) {
        let (mutable r, _) = l.to_local(i)
        return r.reader.shared()
    }
    return l.attr_shared_field.has(l.ext_index(i))
}

// Loader.set_attr_shared sets the "shared" property for an external
// symbol (see AttrShared).
export function (mutable l: &Loader).set_attr_shared(i: Sym, v: boolean) {
    if not l.is_external(i) {
        panic(fmt::sprintf("tried to set shared attr on non-external symbol %d %s", i, l.sym_name(i)))
    }
    if v {
        l.attr_shared_field.set(l.ext_index(i))
    } else {
        l.attr_shared_field.unset(l.ext_index(i))
    }
}

// Loader.attr_external returns true for function symbols loaded from host
// object files.
export function (mutable l: &Loader).attr_external(i: Sym) -> boolean {
    if not l.is_external(i) {
        return false
    }
    return l.attr_external_field.has(l.ext_index(i))
}

// Loader.set_attr_external sets the "external" property for a host object
// symbol (see AttrExternal).
export function (mutable l: &Loader).set_attr_external(i: Sym, v: boolean) {
    if not l.is_external(i) {
        panic(fmt::sprintf("tried to set external attr on non-external symbol %q", l.sym_name(i)))
    }
    if v {
        l.attr_external_field.set(l.ext_index(i))
    } else {
        l.attr_external_field.unset(l.ext_index(i))
    }
}

// Loader.attr_special returns true for a symbols that do not have their
// address (i.e. Value) computed by the usual mechanism of
// data.go:dodata() & data.go:address().
export function (l: &Loader).attr_special(i: Sym) -> boolean {
    return l.attr_special_field.has(i)
}

// Loader.set_attr_special sets the "special" property for a symbol (see
// AttrSpecial).
export function (l: &Loader).set_attr_special(i: Sym, v: boolean) {
    if v {
        l.attr_special_field.set(i)
    } else {
        l.attr_special_field.unset(i)
    }
}

// Loader.attr_cgo_export_dynamic returns true for a symbol that has been
// specially marked via the "cgo_export_dynamic" compiler directive
// written by cgo (in response to //export directives in the source).
export function (l: &Loader).attr_cgo_export_dynamic(i: Sym) -> boolean {
    let (_, ok) = l.attr_cgo_export_dynamic_field[i]
    return ok
}

// Loader.set_attr_cgo_export_dynamic sets the "cgo_export_dynamic" for a symbol
// (see AttrCgoExportDynamic).
export function (mutable l: &Loader).set_attr_cgo_export_dynamic(i: Sym, v: boolean) {
    if v {
        l.attr_cgo_export_dynamic_field[i] = struct {}
    } else {
        l.attr_cgo_export_dynamic_field.remove(i)
    }
}

// Loader.for_all_cgo_export_dynamic calls f for every symbol that has been
// marked with the "cgo_export_dynamic" compiler directive.
export function (l: &Loader).for_all_cgo_export_dynamic(f: (Sym) -> unit) {
    for s in l.attr_cgo_export_dynamic_field.keys() {
        f(s)
    }
}

// Loader.attr_cgo_export_static returns true for a symbol that has been
// specially marked via the "cgo_export_static" directive
// written by cgo.
export function (l: &Loader).attr_cgo_export_static(i: Sym) -> boolean {
    let (_, ok) = l.attr_cgo_export_static_field[i]
    return ok
}

// Loader.set_attr_cgo_export_static sets the "cgo_export_static" for a symbol
// (see AttrCgoExportStatic).
export function (mutable l: &Loader).set_attr_cgo_export_static(i: Sym, v: boolean) {
    if v {
        l.attr_cgo_export_static_field[i] = struct {}
    } else {
        l.attr_cgo_export_static_field.remove(i)
    }
}

// Loader.for_all_cgo_export_static returns an iterator over all symbols
// marked with the "cgo_export_static" compiler directive.
export function (l: &Loader).for_all_cgo_export_static() -> iter::Seq<Sym> {
    return function(yield: (Sym) -> boolean) {
        for s in l.attr_cgo_export_static_field.keys() {
            if not yield(s) {
                break
            }
        }
    }
}

// Loader.is_generated_sym returns true if a symbol's been previously marked as a
// generator symbol through the SetIsGeneratedSym. The functions for generator
// symbols are kept in the Link context.
export function (mutable l: &Loader).is_generated_sym(i: Sym) -> boolean {
    if not l.is_external(i) {
        return false
    }
    return l.generated_syms.has(l.ext_index(i))
}

// Loader.set_is_generated_sym marks symbols as generated symbols. Data shouldn't be
// stored in generated symbols, and a function is registered and called for
// each of these symbols.
export function (mutable l: &Loader).set_is_generated_sym(i: Sym, v: boolean) {
    if not l.is_external(i) {
        panic("only external symbols can be generated")
    }
    if v {
        l.generated_syms.set(l.ext_index(i))
    } else {
        l.generated_syms.unset(l.ext_index(i))
    }
}

export function (mutable l: &Loader).attr_cgo_export(i: Sym) -> boolean {
    return l.attr_cgo_export_dynamic(i) or l.attr_cgo_export_static(i)
}

// Loader.attr_read_only returns true for a symbol whose underlying data
// is stored via a read-only mmap.
export function (mutable l: &Loader).attr_read_only(i: Sym) -> boolean {
    {
        let (v, ok) = l.attr_read_only_field[i]
        if ok {
            return v
        }
    }
    if l.is_external(i) {
        let pp = l.get_payload(i)
        if pp.objidx != 0 {
            return l.objs[pp.objidx].reader.read_only()
        }
        return false
    }
    let (mutable r, _) = l.to_local(i)
    return r.reader.read_only()
}

// Loader.set_attr_read_only sets the "data is read only" property for a symbol
// (see AttrReadOnly).
export function (mutable l: &Loader).set_attr_read_only(i: Sym, v: boolean) {
    l.attr_read_only_field[i] = v
}

export function (mutable l: &Loader).attr_sub_symbol(i: Sym) -> boolean {
    let o = l.outer_sym(i)
    if o == 0 {
        return false
    }
    return l.sub_sym(o) != 0
}

// Returns whether the i-th symbol has ReflectMethod attribute set.
export function (mutable l: &Loader).is_reflect_method(i: Sym) -> boolean {
    return l.sym_attr(i) & goobj::SYM_FLAG_REFLECT_METHOD != 0
}

// Returns whether the i-th symbol is nosplit.
export function (mutable l: &Loader).is_no_split(i: Sym) -> boolean {
    return l.sym_attr(i) & goobj::SYM_FLAG_NO_SPLIT != 0
}

// Returns whether this is a Go type symbol.
export function (mutable l: &Loader).is_go_type(i: Sym) -> boolean {
    return l.sym_attr(i) & goobj::SYM_FLAG_GO_TYPE != 0
}

// Returns whether this symbol should be included in typelink.
export function (mutable l: &Loader).is_typelink(i: Sym) -> boolean {
    return l.sym_attr(i) & goobj::SYM_FLAG_TYPELINK != 0
}

// Returns whether this symbol is an itab symbol.
export function (mutable l: &Loader).is_itab(i: Sym) -> boolean {
    if l.is_external(i) {
        return false
    }
    let (mutable r, li) = l.to_local(i)
    return r.reader.sym(li).is_itab()
}

// Returns whether this symbol is a dictionary symbol.
export function (mutable l: &Loader).is_dict(i: Sym) -> boolean {
    if l.is_external(i) {
        return false
    }
    let (mutable r, li) = l.to_local(i)
    return r.reader.sym(li).is_dict()
}

// Returns whether this symbol is a compiler-generated package init func.
export function (mutable l: &Loader).is_pkg_init(i: Sym) -> boolean {
    if l.is_external(i) {
        return false
    }
    let (mutable r, li) = l.to_local(i)
    return r.reader.sym(li).is_pkg_init()
}

// Return whether this is a trampoline of a deferreturn call.
export function (l: &Loader).is_defer_return_tramp(i: Sym) -> boolean {
    return l.defer_return_tramp[i]
}

// Set that i is a trampoline of a deferreturn call.
export function (mutable l: &Loader).set_is_defer_return_tramp(i: Sym, v: boolean) {
    l.defer_return_tramp[i] = v
}

// Loader.grow_values grows the slice used to store symbol values.
function (mutable l: &Loader).grow_values(req_len: integer) {
    let cur_len = l.values.length()
    if req_len > cur_len {
        l.values = l.values.extend(([int64])::with_length(req_len + 1 - cur_len))
    }
}

// Loader.sym_value returns the value of the i-th symbol. i is global index.
export function (l: &Loader).sym_value(i: Sym) -> int64 {
    return l.values[i]
}

// Loader.set_sym_value sets the value of the i-th symbol. i is global index.
export function (mutable l: &Loader).set_sym_value(i: Sym, val: int64) {
    l.values[i] = val
}

// Loader.add_to_sym_value adds to the value of the i-th symbol. i is the global index.
export function (mutable l: &Loader).add_to_sym_value(i: Sym, val: int64) {
    l.values[i] += val
}

// Returns the symbol content of the i-th symbol. i is global index.
export function (mutable l: &Loader).data(i: Sym) -> [byte] {
    if l.is_external(i) {
        let pp = l.get_payload(i)
        if pp != nil {
            return pp.data
        }
        return nil
    }
    let (mutable r, li) = l.to_local(i)
    return r.reader.data(li)
}

// Returns the symbol content of the i-th symbol as a string. i is global index.
export function (mutable l: &Loader).data_string(i: Sym) -> string {
    if l.is_external(i) {
        let pp = l.get_payload(i)
        return pp.data as string
    }
    let (mutable r, li) = l.to_local(i)
    return r.reader.data_string(li)
}

// Loader.free_data clears the symbol data of an external symbol, allowing the memory
// to be freed earlier. No-op for non-external symbols.
// i is global index.
export function (mutable l: &Loader).free_data(i: Sym) {
    if l.is_external(i) {
        let mutable pp = l.get_payload(i)
        if pp != nil {
            pp.data = nil
        }
    }
}

// Loader.sym_align returns the alignment for a symbol.
export function (l: &Loader).sym_align(i: Sym) -> int32 {
    if i as integer >= l.align.length() {
        return 0
    }
    let abits = l.align[i]
    if abits == 0 {
        return 0
    }
    return (1 << (abits - 1)) as int32
}

// Loader.set_sym_align sets the alignment for a symbol.
export function (mutable l: &Loader).set_sym_align(i: Sym, align: int32) {
    if align < 0 or align & (align - 1) != 0 {
        panic("bad alignment value")
    }
    if i as integer >= l.align.length() {
        l.align = l.align.extend(([uint8])::with_length(l.n_sym() - l.align.length()))
    }
    l.align[i] = bits::len32(align as uint32) as uint8
}

// Loader.sym_sect returns the section of the i-th symbol. i is global index.
export function (l: &Loader).sym_sect(i: Sym) -> &sym::Section {
    if i as integer >= l.sym_sects.length() {
        return nil
    }
    return l.sects[l.sym_sects[i]]
}

// Loader.set_sym_sect sets the section of the i-th symbol. i is global index.
export function (mutable l: &Loader).set_sym_sect(i: Sym, sect: &sym::Section) {
    if i as integer >= l.sym_sects.length() {
        l.sym_sects = l.sym_sects.extend(([uint16])::with_length(l.n_sym() - l.sym_sects.length()))
    }
    l.sym_sects[i] = sect.index
}

// Loader.new_section creates a new (output) section.
export function (mutable l: &Loader).new_section() -> &sym::Section {
    let mutable sect = &sym::Section {}
    let idx = l.sects.length()
    if idx != idx as uint16 as integer {
        panic("too many sections created")
    }
    sect.index = idx as uint16
    l.sects = l.sects.appending(sect)
    return sect
}

// Loader.sym_dynimplib returns the "dynimplib" attribute for the specified
// symbol, making up a portion of the info for a symbol specified
// on a "cgo_import_dynamic" compiler directive.
export function (l: &Loader).sym_dynimplib(i: Sym) -> string {
    return l.dynimplib[i]
}

// Loader.set_sym_dynimplib sets the "dynimplib" attribute for a symbol.
export function (mutable l: &Loader).set_sym_dynimplib(i: Sym, value: string) {
    if i >= l.obj_syms.length() as Sym or i == 0 {
        panic("bad symbol index in SetDynimplib")
    }
    if value == "" {
        l.dynimplib.remove(i)
    } else {
        l.dynimplib[i] = value
    }
}

// Loader.sym_dynimpvers returns the "dynimpvers" attribute for the specified
// symbol, making up a portion of the info for a symbol specified
// on a "cgo_import_dynamic" compiler directive.
export function (l: &Loader).sym_dynimpvers(i: Sym) -> string {
    return l.dynimpvers[i]
}

// Loader.set_sym_dynimpvers sets the "dynimpvers" attribute for a symbol.
export function (mutable l: &Loader).set_sym_dynimpvers(i: Sym, value: string) {
    if i >= l.obj_syms.length() as Sym or i == 0 {
        panic("bad symbol index in SetDynimpvers")
    }
    if value == "" {
        l.dynimpvers.remove(i)
    } else {
        l.dynimpvers[i] = value
    }
}

// Loader.sym_extname returns the "extname" value for the specified
// symbol.
export function (mutable l: &Loader).sym_extname(i: Sym) -> string {
    {
        let (s, ok) = l.extname[i]
        if ok {
            return s
        }
    }
    return l.sym_name(i)
}

// Loader.set_sym_extname sets the  "extname" attribute for a symbol.
export function (mutable l: &Loader).set_sym_extname(i: Sym, value: string) {
    if i >= l.obj_syms.length() as Sym or i == 0 {
        panic("bad symbol index in SetExtname")
    }
    if value == "" {
        l.extname.remove(i)
    } else {
        l.extname[i] = value
    }
}

export function (l: &Loader).sym_weak_binding(i: Sym) -> boolean {
    return l.weak_binding[i]
}

export function (mutable l: &Loader).set_sym_weak_binding(i: Sym, v: boolean) {
    if i >= l.obj_syms.length() as Sym or i == 0 {
        panic("bad symbol index in SetSymWeakBinding")
    }
    l.weak_binding[i] = v
}

// Loader.sym_elf_type returns the previously recorded ELF type for a symbol
// (used only for symbols read from shared libraries by ldshlibsyms).
// It is not set for symbols defined by the packages being linked or
// by symbols read by ldelf (and so is left as elf.STT_NOTYPE).
export function (l: &Loader).sym_elf_type(i: Sym) -> elf::SymType {
    {
        let (et, ok) = l.elf_type[i]
        if ok {
            return et
        }
    }
    return elf::STT_NOTYPE
}

// Loader.set_sym_elf_type sets the elf type attribute for a symbol.
export function (mutable l: &Loader).set_sym_elf_type(i: Sym, et: elf::SymType) {
    if i >= l.obj_syms.length() as Sym or i == 0 {
        panic("bad symbol index in SetSymElfType")
    }
    if et == elf::STT_NOTYPE {
        l.elf_type.remove(i)
    } else {
        l.elf_type[i] = et
    }
}

// Loader.sym_elf_sym returns the ELF symbol index for a given loader
// symbol, assigned during ELF symtab generation.
export function (l: &Loader).sym_elf_sym(i: Sym) -> int32 {
    return l.elf_sym[i]
}

// Loader.set_sym_elf_sym sets the elf symbol index for a symbol.
export function (mutable l: &Loader).set_sym_elf_sym(i: Sym, es: int32) {
    if i == 0 {
        panic("bad sym index")
    }
    if es == 0 {
        l.elf_sym.remove(i)
    } else {
        l.elf_sym[i] = es
    }
}

// Loader.sym_local_elf_sym returns the "local" ELF symbol index for a given loader
// symbol, assigned during ELF symtab generation.
export function (l: &Loader).sym_local_elf_sym(i: Sym) -> int32 {
    return l.local_elf_sym[i]
}

// Loader.set_sym_local_elf_sym sets the "local" elf symbol index for a symbol.
export function (mutable l: &Loader).set_sym_local_elf_sym(i: Sym, es: int32) {
    if i == 0 {
        panic("bad sym index")
    }
    if es == 0 {
        l.local_elf_sym.remove(i)
    } else {
        l.local_elf_sym[i] = es
    }
}

// Loader.sym_plt returns the PLT offset of symbol s.
export function (l: &Loader).sym_plt(s: Sym) -> int32 {
    {
        let (v, ok) = l.plt[s]
        if ok {
            return v
        }
    }
    return -1
}

// Loader.set_plt sets the PLT offset of symbol i.
export function (mutable l: &Loader).set_plt(i: Sym, v: int32) {
    if i >= l.obj_syms.length() as Sym or i == 0 {
        panic("bad symbol for SetPlt")
    }
    if v == -1 {
        l.plt.remove(i)
    } else {
        l.plt[i] = v
    }
}

// Loader.sym_got returns the GOT offset of symbol s.
export function (l: &Loader).sym_got(s: Sym) -> int32 {
    {
        let (v, ok) = l.got[s]
        if ok {
            return v
        }
    }
    return -1
}

// Loader.set_got sets the GOT offset of symbol i.
export function (mutable l: &Loader).set_got(i: Sym, v: int32) {
    if i >= l.obj_syms.length() as Sym or i == 0 {
        panic("bad symbol for SetGot")
    }
    if v == -1 {
        l.got.remove(i)
    } else {
        l.got[i] = v
    }
}

// Loader.sym_dynid returns the "dynid" property for the specified symbol.
export function (l: &Loader).sym_dynid(i: Sym) -> int32 {
    {
        let (s, ok) = l.dynid[i]
        if ok {
            return s
        }
    }
    return -1
}

// Loader.set_sym_dynid sets the "dynid" property for a symbol.
export function (mutable l: &Loader).set_sym_dynid(i: Sym, val: int32) {
    if i >= l.obj_syms.length() as Sym or i == 0 {
        panic("bad symbol index in SetSymDynid")
    }
    if val == -1 {
        l.dynid.remove(i)
    } else {
        l.dynid[i] = val
    }
}

// Loader.dynid_syms returns the set of symbols for which dynID is set to an
// interesting (non-default) value. This is expected to be a fairly
// small set.
export function (l: &Loader).dynid_syms() -> [Sym] {
    let mutable sl = ([Sym])::with_capacity(l.dynid.length())
    for s in l.dynid.keys() {
        sl = sl.appending(s)
    }
    sort::slice(sl, function(i: integer, j: integer) -> boolean {
        return sl[i] < sl[j]
    })
    return sl
}

// Loader.sym_go_type returns the 'Gotype' property for a given symbol (set by
// the Go compiler for variable symbols). This version relies on
// reading aux symbols for the target sym -- it could be that a faster
// approach would be to check for gotype during preload and copy the
// results in to a map (might want to try this at some point and see
// if it helps speed things up).
export function (mutable l: &Loader).sym_go_type(i: Sym) -> Sym {
    return l.aux1(i, goobj::AUX_GOTYPE)
}

// Loader.sym_unit returns the compilation unit for a given symbol (which will
// typically be nil for external or linker-manufactured symbols).
export function (mutable l: &Loader).sym_unit(i: Sym) -> &sym::CompilationUnit {
    if l.is_external(i) {
        let pp = l.get_payload(i)
        if pp.objidx != 0 {
            let r = l.objs[pp.objidx]
            return r.unit
        }
        return nil
    }
    let (r, _) = l.to_local(i)
    return r.unit
}

// Loader.sym_pkg returns the package where the symbol came from (for
// regular compiler-generated Go symbols), but in the case of
// building with "-linkshared" (when a symbol is read from a
// shared library), will hold the library name.
// NOTE: this corresponds to sym.Symbol.File field.
export function (mutable l: &Loader).sym_pkg(i: Sym) -> string {
    {
        let (f, ok) = l.sym_pkg_field[i]
        if ok {
            return f
        }
    }
    if l.is_external(i) {
        let pp = l.get_payload(i)
        if pp.objidx != 0 {
            let r = l.objs[pp.objidx]
            return r.unit.lib.pkg
        }
        return ""
    }
    let (r, _) = l.to_local(i)
    return r.unit.lib.pkg
}

// Loader.set_sym_pkg sets the package/library for a symbol. This is
// needed mainly for external symbols, specifically those imported
// from shared libraries.
export function (mutable l: &Loader).set_sym_pkg(i: Sym, pkg: string) {
    if i >= l.obj_syms.length() as Sym or i == 0 {
        panic("bad symbol index in SetSymPkg")
    }
    l.sym_pkg_field[i] = pkg
}

// Loader.sym_localentry returns an offset in bytes of the "local entry" of a symbol.
// On PPC64, a value of 1 indicates the symbol does not use or preserve a TOC
// pointer in R2, nor does it have a distinct local entry.
export function (l: &Loader).sym_localentry(i: Sym) -> uint8 {
    return l.localentry[i]
}

// Loader.set_sym_localentry sets the "local entry" offset attribute for a symbol.
export function (mutable l: &Loader).set_sym_localentry(i: Sym, value: uint8) {
    if i >= l.obj_syms.length() as Sym or i == 0 {
        panic("bad symbol index in SetSymLocalentry")
    }
    if value == 0 {
        l.localentry.remove(i)
    } else {
        l.localentry[i] = value
    }
}

// Returns the number of aux symbols given a global index.
export function (mutable l: &Loader).n_aux(i: Sym) -> integer {
    if l.is_external(i) {
        return 0
    }
    let (mutable r, li) = l.to_local(i)
    return r.reader.n_aux(li)
}

// Returns the "handle" to the j-th aux symbol of the i-th symbol.
export function (mutable l: &Loader).aux(i: Sym, j: integer) -> Aux {
    if l.is_external(i) {
        return Aux {}
    }
    let (mutable r, li) = l.to_local(i)
    if j >= r.reader.n_aux(li) {
        return Aux {}
    }
    return Aux { aux: r.reader.aux(li, j), r: r, l: l }
}

// Loader.wasm_import_sym returns the auxiliary WebAssembly import symbol associated with
// a given function symbol. The aux sym only exists for Go function stubs that
// have been annotated with the //go:wasmimport directive.  The aux sym
// contains the information necessary for the linker to add a WebAssembly
// import statement.
// (https://webassembly.github.io/spec/core/syntax/modules.html#imports)
export function (mutable l: &Loader).wasm_import_sym(fn_sym_idx: Sym) -> Sym {
    if not l.sym_type(fn_sym_idx).is_text() {
        log::fatalf("error: non-function sym %d/%s t=%s passed to WasmImportSym", fn_sym_idx, l.sym_name(fn_sym_idx), l.sym_type(fn_sym_idx).string())
    }
    return l.aux1(fn_sym_idx, goobj::AUX_WASM_IMPORT)
}

export function (mutable l: &Loader).wasm_type_sym(s: Sym) -> Sym {
    return l.aux1(s, goobj::AUX_WASM_TYPE)
}

// Loader.seh_unwind_sym returns the auxiliary SEH unwind symbol associated with
// a given function symbol.
export function (mutable l: &Loader).seh_unwind_sym(fn_sym_idx: Sym) -> Sym {
    if not l.sym_type(fn_sym_idx).is_text() {
        log::fatalf("error: non-function sym %d/%s t=%s passed to SEHUnwindSym", fn_sym_idx, l.sym_name(fn_sym_idx), l.sym_type(fn_sym_idx).string())
    }
    return l.aux1(fn_sym_idx, goobj::AUX_SEH_UNWIND_INFO)
}

// Loader.get_func_dwarf_aux_syms collects and returns the auxiliary DWARF
// symbols associated with a given function symbol.  Prior to the
// introduction of the loader, this was done purely using name
// lookups, e.f. for function with name XYZ we would then look up
// go.info.XYZ, etc.
export function (mutable l: &Loader).get_func_dwarf_aux_syms(fn_sym_idx: Sym) -> (Sym, Sym, Sym, Sym) {
    let mutable aux_dwarf_info: Sym = 0
    let mutable aux_dwarf_loc: Sym = 0
    let mutable aux_dwarf_ranges: Sym = 0
    let mutable aux_dwarf_lines: Sym = 0
    if not l.sym_type(fn_sym_idx).is_text() {
        log::fatalf("error: non-function sym %d/%s t=%s passed to GetFuncDwarfAuxSyms", fn_sym_idx, l.sym_name(fn_sym_idx), l.sym_type(fn_sym_idx).string())
    }
    let (r, mutable auxs) = l.auxs(fn_sym_idx)
    for i in 0..<auxs.length() {
        let mutable a = &auxs[i]
        when a.type() is {
            goobj::AUX_DWARF_INFO => {
                aux_dwarf_info = l.resolve(r, a.sym())
                if l.sym_type(aux_dwarf_info) != sym::SDWARFFCN {
                    panic("aux dwarf info sym with wrong type")
                }
            }
            goobj::AUX_DWARF_LOC => {
                aux_dwarf_loc = l.resolve(r, a.sym())
                if l.sym_type(aux_dwarf_loc) != sym::SDWARFLOC {
                    panic("aux dwarf loc sym with wrong type")
                }
            }
            goobj::AUX_DWARF_RANGES => {
                aux_dwarf_ranges = l.resolve(r, a.sym())
                if l.sym_type(aux_dwarf_ranges) != sym::SDWARFRANGE {
                    panic("aux dwarf ranges sym with wrong type")
                }
            }
            goobj::AUX_DWARF_LINES => {
                aux_dwarf_lines = l.resolve(r, a.sym())
                if l.sym_type(aux_dwarf_lines) != sym::SDWARFLINES {
                    panic("aux dwarf lines sym with wrong type")
                }
            }
        }
    }
    return (aux_dwarf_info, aux_dwarf_loc, aux_dwarf_ranges, aux_dwarf_lines)
}

export function (mutable l: &Loader).get_var_dwarf_aux_sym(i: Sym) -> Sym {
    let aux = l.aux1(i, goobj::AUX_DWARF_INFO)
    if aux != 0 and l.sym_type(aux) != sym::SDWARFVAR {
        fmt::println(l.sym_name(i), l.sym_type(i), l.sym_type(aux), sym::SDWARFVAR)
        panic("aux dwarf info sym with wrong type")
    }
    return aux
}

// Loader.add_interior_sym sets up 'interior' as an interior symbol of
// container/payload symbol 'container'. An interior symbol does not
// itself have data, but gives a name to a subrange of the data in its
// container symbol. The container itself may or may not have a name.
// This method is intended primarily for use in the host object
// loaders, to capture the semantics of symbols and sections in an
// object file. When reading a host object file, we'll typically
// encounter a static section symbol (ex: ".text") containing content
// for a collection of functions, then a series of ELF (or macho, etc)
// symbol table entries each of which points into a sub-section
// (offset and length) of its corresponding container symbol. Within
// the go linker we create a loader.Sym for the container (which is
// expected to have the actual content/payload) and then a set of
// interior loader.Sym's that point into a portion of the container.
export function (mutable l: &Loader).add_interior_sym(container: Sym, interior: Sym) {
    if l.data(interior).length() != 0 {
        panic("unexpected non-empty interior symbol")
    }
    if l.attr_not_in_symbol_table(interior) {
        panic("interior symbol must be in symtab")
    }
    if l.outer_sym(container) != 0 {
        panic("outer has outer itself")
    }
    if l.sub_sym(interior) != 0 {
        panic("sub set for subsym")
    }
    if l.outer_sym(interior) != 0 {
        panic("outer already set for subsym")
    }
    l.sub[interior] = l.sub[container]
    l.sub[container] = interior
    l.outer[interior] = container
}

// Loader.outer_sym gets the outer/container symbol.
export function (l: &Loader).outer_sym(i: Sym) -> Sym {
    return l.outer[i]
}

// Loader.sub_sym gets the subsymbol for host object loaded symbols.
export function (l: &Loader).sub_sym(i: Sym) -> Sym {
    return l.sub[i]
}

// Loader.grow_outer grows the slice used to store outer symbol.
function (mutable l: &Loader).grow_outer(req_len: integer) {
    let cur_len = l.outer.length()
    if req_len > cur_len {
        l.outer = l.outer.extend(([Sym])::with_length(req_len - cur_len))
    }
}

// Loader.set_carrier_sym declares that 'c' is the carrier or container symbol
// for 's'. Carrier symbols are used in the linker to as a container
// for a collection of sub-symbols where the content of the
// sub-symbols is effectively concatenated to form the content of the
// carrier. The carrier is given a name in the output symbol table
// while the sub-symbol names are not. For example, the Go compiler
// emits named string symbols (type SGOSTRING) when compiling a
// package; after being deduplicated, these symbols are collected into
// a single unit by assigning them a new carrier symbol named
// "go:string.*" (which appears in the final symbol table for the
// output load module).
export function (mutable l: &Loader).set_carrier_sym(s: Sym, c: Sym) {
    if c == 0 {
        panic("invalid carrier in SetCarrierSym")
    }
    if s == 0 {
        panic("invalid sub-symbol in SetCarrierSym")
    }
    if l.data(c).length() != 0 {
        panic("unexpected non-empty carrier symbol")
    }
    l.outer[s] = c
    if l.outer[c] != 0 {
        panic("invalid nested carrier sym")
    }
}

// Initialize Reachable bitmap and its siblings for running deadcode pass.
export function (mutable l: &Loader).init_reachable() {
    l.grow_attr_bitmaps(l.n_sym() + 1)
}

struct SymWithVal {
    s: Sym,
    v: int64,
}

type BySymValue = [SymWithVal]

export function (s: BySymValue).len() -> integer {
    return s.length()
}

export function (mutable s: BySymValue).swap(i: integer, j: integer) {
    (s[i], s[j]) = (s[j], s[i])
}

export function (s: BySymValue).less(i: integer, j: integer) -> boolean {
    return s[i].v < s[j].v
}

// Loader.sort_sub walks through the sub-symbols for 's' and sorts them
// in place by increasing value. Return value is the new
// sub symbol for the specified outer symbol.
export function (mutable l: &Loader).sort_sub(s: Sym) -> Sym {
    if s == 0 or l.sub[s] == 0 {
        return s
    }
    let mutable sl = ([SymWithVal])::with_length(0)
    {
        let mutable ss = l.sub[s]
        while ss != 0 {
            sl = sl.appending(SymWithVal { s: ss, v: l.sym_value(ss) })
            ss = l.sub[ss]
        }
    }
    sort::stable(sl as BySymValue)
    let mutable ns = 0 as Sym
    {
        let mutable i = sl.length() - 1
        while i >= 0 {
            let s = sl[i].s
            l.sub[s] = ns
            ns = s
            i -= 1
        }
    }
    l.sub[s] = sl[0].s
    return sl[0].s
}

// Loader.sort_syms sorts a list of symbols by their value.
export function (mutable l: &Loader).sort_syms(ss: [Sym]) {
    sort::slice_stable(ss, function(i: integer, j: integer) -> boolean {
        return l.sym_value(ss[i]) < l.sym_value(ss[j])
    })
}

// Insure that reachable bitmap and its siblings have enough size.
function (mutable l: &Loader).grow_attr_bitmaps(req_len: integer) {
    if req_len > l.attr_reachable_field.len() {
        l.attr_reachable_field = grow_bitmap(req_len, l.attr_reachable_field)
        l.attr_on_list_field = grow_bitmap(req_len, l.attr_on_list_field)
        l.attr_local_field = grow_bitmap(req_len, l.attr_local_field)
        l.attr_not_in_symbol_table_field = grow_bitmap(req_len, l.attr_not_in_symbol_table_field)
        l.attr_used_in_iface_field = grow_bitmap(req_len, l.attr_used_in_iface_field)
        l.attr_special_field = grow_bitmap(req_len, l.attr_special_field)
    }
    l.grow_ext_attr_bitmaps()
}

function (mutable l: &Loader).grow_ext_attr_bitmaps() {
    let ext_req_len = l.payloads.length()
    if ext_req_len > l.attr_visibility_hidden_field.len() {
        l.attr_visibility_hidden_field = grow_bitmap(ext_req_len, l.attr_visibility_hidden_field)
        l.attr_duplicate_ok_field = grow_bitmap(ext_req_len, l.attr_duplicate_ok_field)
        l.attr_shared_field = grow_bitmap(ext_req_len, l.attr_shared_field)
        l.attr_external_field = grow_bitmap(ext_req_len, l.attr_external_field)
        l.generated_syms = grow_bitmap(ext_req_len, l.generated_syms)
    }
}

export function (relocs: &Relocs).count() -> integer {
    return relocs.rs.length()
}

// Relocs.at returns the j-th reloc for a global symbol.
export function (mutable relocs: &Relocs).at(j: integer) -> Reloc {
    if relocs.l.is_ext_reader(relocs.r) {
        return Reloc { reloc: &relocs.rs[j], r: relocs.r, l: relocs.l }
    }
    return Reloc { reloc: &relocs.rs[j], r: relocs.r, l: relocs.l }
}

// Loader.relocs returns a Relocs object for the given global sym.
export function (mutable l: &Loader).relocs(i: Sym) -> Relocs {
    let (r, li) = l.to_local(i)
    if r == nil {
        panic(fmt::sprintf("trying to get oreader for invalid sym %d\n\n", i))
    }
    return l.relocs_inner(r, li)
}

// Loader.relocs_inner returns a Relocs object given a local sym index and reader.
function (mutable l: &Loader).relocs_inner(mutable r: &OReader, li: uint32) -> Relocs {
    let mutable rs: [goobj::Reloc] = nil
    if l.is_ext_reader(r) {
        let pp = l.payloads[li]
        rs = pp.relocs
    } else {
        rs = r.reader.relocs(li)
    }
    return Relocs { rs: rs, li: li, r: r, l: l }
}

function (mutable l: &Loader).auxs(i: Sym) -> (&OReader, [goobj::Aux]) {
    if l.is_external(i) {
        let pp = l.get_payload(i)
        return (l.objs[pp.objidx], pp.auxs)
    } else {
        let (mutable r, li) = l.to_local(i)
        return (r, r.reader.auxs(li))
    }
}

// Returns a specific aux symbol of type t for symbol i.
function (mutable l: &Loader).aux1(i: Sym, t: uint8) -> Sym {
    let (r, mutable auxs) = l.auxs(i)
    for j in 0..<auxs.length() {
        let mutable a = &auxs[j]
        if a.type() == t {
            return l.resolve(r, a.sym())
        }
    }
    return 0
}

export function (mutable l: &Loader).pcsp(i: Sym) -> Sym {
    return l.aux1(i, goobj::AUX_PCSP)
}

// Returns all aux symbols of per-PC data for symbol i.
// tmp is a scratch space for the pcdata slice.
export function (mutable l: &Loader).pcdata_auxs(i: Sym, tmp: [Sym]) -> (Sym, Sym, Sym, Sym, [Sym]) {
    let mutable pcsp: Sym = 0
    let mutable pcfile: Sym = 0
    let mutable pcline: Sym = 0
    let mutable pcinline: Sym = 0
    let mutable pcdata: [Sym] = nil
    pcdata = tmp[..<0]
    let (r, mutable auxs) = l.auxs(i)
    for j in 0..<auxs.length() {
        let mutable a = &auxs[j]
        when a.type() is {
            goobj::AUX_PCSP => {
                pcsp = l.resolve(r, a.sym())
            }
            goobj::AUX_PCLINE => {
                pcline = l.resolve(r, a.sym())
            }
            goobj::AUX_PCFILE => {
                pcfile = l.resolve(r, a.sym())
            }
            goobj::AUX_PCINLINE => {
                pcinline = l.resolve(r, a.sym())
            }
            goobj::AUX_PCDATA => {
                pcdata = pcdata.appending(l.resolve(r, a.sym()))
            }
        }
    }
    return (pcsp, pcfile, pcline, pcinline, pcdata)
}

// Returns the number of pcdata for symbol i.
export function (mutable l: &Loader).num_pcdata(i: Sym) -> integer {
    let mutable n = 0
    let (_, mutable auxs) = l.auxs(i)
    for j in 0..<auxs.length() {
        let mutable a = &auxs[j]
        if a.type() == goobj::AUX_PCDATA {
            n += 1
        }
    }
    return n
}

// Returns all funcdata symbols of symbol i.
// tmp is a scratch space.
export function (mutable l: &Loader).funcdata(i: Sym, tmp: [Sym]) -> [Sym] {
    let mutable fd = tmp[..<0]
    let (r, mutable auxs) = l.auxs(i)
    for j in 0..<auxs.length() {
        let mutable a = &auxs[j]
        if a.type() == goobj::AUX_FUNCDATA {
            fd = fd.appending(l.resolve(r, a.sym()))
        }
    }
    return fd
}

// Returns the number of funcdata for symbol i.
export function (mutable l: &Loader).num_funcdata(i: Sym) -> integer {
    let mutable n = 0
    let (_, mutable auxs) = l.auxs(i)
    for j in 0..<auxs.length() {
        let mutable a = &auxs[j]
        if a.type() == goobj::AUX_FUNCDATA {
            n += 1
        }
    }
    return n
}

// FuncInfo provides hooks to access goobj.FuncInfo in the objects.
export struct FuncInfo {
    l: &Loader,
    r: &OReader,
    data: [byte],
    lengths: goobj::FuncInfoLengths,
}

export function (fi: &FuncInfo).valid() -> boolean {
    return fi.r != nil
}

export function (fi: &FuncInfo).args() -> integer {
    return (nil as &goobj::FuncInfo).read_args(fi.data) as integer
}

export function (fi: &FuncInfo).locals() -> integer {
    return (nil as &goobj::FuncInfo).read_locals(fi.data) as integer
}

export function (fi: &FuncInfo).func_id() -> abi::FuncID {
    return (nil as &goobj::FuncInfo).read_func_id(fi.data)
}

export function (fi: &FuncInfo).func_flag() -> abi::FuncFlag {
    return (nil as &goobj::FuncInfo).read_func_flag(fi.data)
}

export function (fi: &FuncInfo).start_line() -> int32 {
    return (nil as &goobj::FuncInfo).read_start_line(fi.data)
}

// FuncInfo.preload has to be called prior to invoking the various methods
// below related to pcdata, funcdataoff, files, and inltree nodes.
export function (mutable fi: &FuncInfo).preload() {
    fi.lengths = (nil as &goobj::FuncInfo).read_func_info_lengths(fi.data)
}

export function (fi: &FuncInfo).num_file() -> uint32 {
    if not fi.lengths.initialized {
        panic("need to call Preload first")
    }
    return fi.lengths.num_file
}

export function (fi: &FuncInfo).file(k: integer) -> goobj::CUFileIndex {
    if not fi.lengths.initialized {
        panic("need to call Preload first")
    }
    return (nil as &goobj::FuncInfo).read_file(fi.data, fi.lengths.file_off, k as uint32)
}

// FuncInfo.top_frame returns true if the function associated with this FuncInfo
// is an entry point, meaning that unwinders should stop when they hit
// this function.
export function (mutable fi: &FuncInfo).top_frame() -> boolean {
    return fi.func_flag() & abi::FUNC_FLAG_TOP_FRAME != 0
}

export struct InlTreeNode {
    export parent: int32,
    export file: goobj::CUFileIndex,
    export line: int32,
    export func: Sym,
    export parent_pc: int32,
}

export function (fi: &FuncInfo).num_inl_tree() -> uint32 {
    if not fi.lengths.initialized {
        panic("need to call Preload first")
    }
    return fi.lengths.num_inl_tree
}

export function (mutable fi: &FuncInfo).inl_tree(k: integer) -> InlTreeNode {
    if not fi.lengths.initialized {
        panic("need to call Preload first")
    }
    let node = (nil as &goobj::FuncInfo).read_inl_tree(fi.data, fi.lengths.inl_tree_off, k as uint32)
    return InlTreeNode {
        parent: node.parent,
        file: node.file,
        line: node.line,
        func: fi.l.resolve(fi.r, node.func),
        parent_pc: node.parent_pc,
    }
}

export function (mutable l: &Loader).func_info(i: Sym) -> FuncInfo {
    let (mutable r, mutable auxs) = l.auxs(i)
    for j in 0..<auxs.length() {
        let mutable a = &auxs[j]
        if a.type() == goobj::AUX_FUNC_INFO {
            let b = r.reader.data(a.sym().sym_idx)
            return FuncInfo { l: l, r: r, data: b, lengths: goobj::FuncInfoLengths {} }
        }
    }
    return FuncInfo {}
}

// Loader.preload a package: adds autolib.
// Does not add defined package or non-packaged symbols to the symbol table.
// These are done in LoadSyms.
// Does not read symbol data.
// Returns the fingerprint of the object.
export function (mutable l: &Loader).preload(local_sym_version: integer, mutable f: &bio::Reader, mutable lib: &sym::Library, mutable unit_val: &sym::CompilationUnit, length: int64) -> goobj::FingerprintType {
    let (ro_object, readonly, err) = f.slice(length as uint64)
    if err != nil {
        log::fatal("cannot read object file:", err)
    }
    let mutable r = goobj::new_reader_from_bytes(ro_object, readonly)
    if r == nil {
        if ro_object.length() >= 8 and bytes::equal(ro_object[..<8], "\x00go114ld" as [byte]) {
            log::fatalf("found object file %s in old format", f.file().name())
        }
        panic("cannot read object file")
    }
    let pkgprefix = objabi::path_to_prefix(lib.pkg) + "."
    let ndef = r.n_sym()
    let nhashed64def = r.n_hashed64def()
    let nhasheddef = r.n_hasheddef()
    let or_else = &OReader {
        reader: r,
        unit: unit_val,
        version: local_sym_version,
        pkgprefix: pkgprefix,
        syms: ([Sym])::with_length(ndef + nhashed64def + nhasheddef + r.n_nonpkgdef() + r.n_nonpkgref()),
        ndef: ndef,
        nhasheddef: nhasheddef,
        nhashed64def: nhashed64def,
        objidx: l.objs.length() as uint32,
    }
    if r.unlinkable() {
        log::fatalf("link: unlinkable object (from package %s) - compiler requires -p flag", lib.pkg)
    }
    lib.autolib = lib.autolib.extend(r.autolib())
    let nfile = r.n_file()
    unit_val.file_table = ([string])::with_length(nfile)
    for i in 0..<unit_val.file_table.length() {
        unit_val.file_table[i] = r.file(i)
    }
    l.add_obj(lib.pkg, or_else)
    f.must_seek(length, io::SEEK_CURRENT)
    return r.fingerprint()
}

// Holds the loader along with temporary states for loading symbols.
struct LoadState {
    l: &Loader,
    hashed64_syms: {uint64: SymAndSize},
    hashed_syms: {goobj::HashType: SymAndSize},
    linkname_var_refs: [LinknameVarRef],
}

struct LinknameVarRef {
    pkg: &OReader,
    name: string,
    sym: Sym,
}

// Preload symbols of given kind from an object.
function (mutable st: &LoadState).preload_syms(mutable r: &OReader, kind: integer) {
    let mutable l = st.l
    let mutable start: uint32 = 0
    let mutable end: uint32 = 0
    when kind is {
        PKG_DEF => {
            start = 0
            end = r.ndef as uint32
        }
        HASHED64_DEF => {
            start = r.ndef as uint32
            end = (r.ndef + r.nhashed64def) as uint32
        }
        HASHED_DEF => {
            start = (r.ndef + r.nhashed64def) as uint32
            end = (r.ndef + r.nhashed64def + r.nhasheddef) as uint32
        }
        NON_PKG_DEF => {
            start = (r.ndef + r.nhashed64def + r.nhasheddef) as uint32
            end = (r.ndef + r.nhashed64def + r.nhasheddef + r.reader.n_nonpkgdef()) as uint32
        }
        _ => {
            panic("preloadSyms: bad kind")
        }
    }
    l.grow_attr_bitmaps(l.obj_syms.length() + ((end - start) as integer))
    let loading_runtime_pkg = r.unit.lib.pkg == "runtime"
    {
        let mutable i = start
        while i < end {
            let mutable osym = r.reader.sym(i)
            let mutable name: string = ""
            let mutable v: integer = 0
            if kind != HASHED64_DEF and kind != HASHED_DEF {
                name = osym.name(r.reader)
                v = abi_to_ver(osym.abi(), r.version)
            }
            let gi = st.add_sym(name, v, r, i, kind, osym)
            r.syms[i] = gi
            if kind == NON_PKG_DEF and (osym.is_linkname() or osym.is_linkname_std()) and r.reader.data_size(i) == 0 and strings::contains(name, ".") {
                st.linkname_var_refs = st.linkname_var_refs.appending(LinknameVarRef { pkg: r, name: name, sym: gi })
            }
            if osym.local() {
                l.set_attr_local(gi, true)
            }
            if osym.used_in_iface() {
                l.set_attr_used_in_iface(gi, true)
            }
            if strings::has_prefix(name, "runtime.") or (loading_runtime_pkg and strings::has_prefix(name, "type:")) {
                {
                    let bi = goobj::builtin_idx(name, osym.abi() as integer)
                    if bi != -1 {
                        l.builtin_syms[bi] = gi
                    }
                }
            }
            {
                let a = osym.align() as int32
                if a != 0 and a > l.sym_align(gi) {
                    l.set_sym_align(gi, a)
                }
            }
            if osym.wasm_export() {
                l.wasm_exports = l.wasm_exports.appending(gi)
            }
            i += 1
        }
    }
}

// Add syms, hashed (content-addressable) symbols, non-package symbols, and
// references to external symbols (which are always named).
export function (mutable l: &Loader).load_syms(arch: &sys::Arch) {
    let mutable sym_size: integer = 0
    let mutable hashed_size: integer = 0
    let mutable hashed64_size: integer = 0
    for r in l.objs[GO_OBJ_START..] {
        sym_size += r.ndef + r.nhasheddef / 2 + r.nhashed64def / 2 + r.reader.n_nonpkgdef()
        hashed_size += r.nhasheddef / 2
        hashed64_size += r.nhashed64def / 2
    }
    l.obj_syms = ([ObjSym])::with_length_and_capacity(1, sym_size)
    let mutable st = LoadState { l: l, hashed64_syms: ({uint64: SymAndSize})::with_capacity(hashed64_size), hashed_syms: ({goobj::HashType: SymAndSize})::with_capacity(hashed_size) }
    for r in l.objs[GO_OBJ_START..] {
        st.preload_syms(r, PKG_DEF)
    }
    l.npkgsyms = l.n_sym()
    for r in l.objs[GO_OBJ_START..] {
        st.preload_syms(r, HASHED64_DEF)
        st.preload_syms(r, HASHED_DEF)
        st.preload_syms(r, NON_PKG_DEF)
    }
    for vr in st.linkname_var_refs {
        l.check_linkname(vr.pkg, vr.name, vr.sym)
    }
    l.nhashedsyms = st.hashed64_syms.length() + st.hashed_syms.length()
    for r in l.objs[GO_OBJ_START..] {
        load_obj_refs(l, r, arch)
    }
    for sf in l.size_fixups {
        let mutable pp = l.clone_to_external(sf.sym)
        pp.size = sf.size as int64
    }
    l.values = ([int64])::with_length_and_capacity(l.n_sym(), l.n_sym() + 1000)
    l.outer = ([Sym])::with_length_and_capacity(l.n_sym(), l.n_sym() + 1000)
}

function load_obj_refs(mutable l: &Loader, mutable r: &OReader, arch: &sys::Arch) {
    let ndef = r.n_alldef() as uint32
    {
        let mutable i = 0 as uint32
        let n = r.reader.n_nonpkgref() as uint32
        while i < n {
            let mutable osym = r.reader.sym(ndef + i)
            let name = osym.name(r.reader)
            let v = abi_to_ver(osym.abi(), r.version)
            let gi = l.lookup_or_create_sym(name, v)
            r.syms[ndef + i] = gi
            if osym.is_linkname() or osym.is_linkname_std() or r.reader.from_assembly() {
                l.check_linkname(r, name, gi)
            }
            if osym.local() {
                l.set_attr_local(gi, true)
            }
            if osym.used_in_iface() {
                l.set_attr_used_in_iface(gi, true)
            }
            i += 1
        }
    }
    let npkg = r.reader.n_pkg()
    r.pkg_field = ([uint32])::with_length(npkg)
    {
        let mutable i = 1
        while i < npkg {
            let pkg = r.reader.pkg(i)
            let (objidx, ok) = l.obj_by_pkg[pkg]
            if not ok {
                log::fatalf("%v: reference to nonexistent package %s", r.unit.lib, pkg)
            }
            r.pkg_field[i] = objidx
            i += 1
        }
    }
    {
        let mutable i = 0
        let n = r.reader.n_ref_flags()
        while i < n {
            let mutable rf = r.reader.ref_flags(i)
            let gi = l.resolve(r, rf.sym())
            if rf.flag2() & goobj::SYM_FLAG_USED_IN_IFACE != 0 {
                l.set_attr_used_in_iface(gi, true)
            }
            i += 1
        }
    }
}

function abi_to_ver(abi: uint16, local_sym_version: integer) -> integer {
    let mutable v: integer = 0
    if abi == goobj::SYM_AB_ISTATIC {
        v = local_sym_version
    } else {
        {
            let abiver = sym::abi_to_version(abi as obj::ABI)
            if abiver != -1 {
                v = abiver
            } else {
                log::fatalf("invalid symbol ABI: %d", abi)
            }
        }
    }
    return v
}

// A list of blocked linknames. Some linknames are allowed only
// in specific packages. This maps symbol names to allowed packages.
// If a name is not in this map, it is allowed iff the definition
// has a linkname (push).
// If a name is in this map, it is allowed only in listed packages,
// even if it has a linknamed definition.
let blocked_linknames: {string: [string]} = {
    "go:fipsinfo": ["crypto/internal/fips140/check"],
    "crypto/internal/fips140.fatal": ["crypto/internal/fips140"],
    "crypto/internal/fips140.getIndicator": ["crypto/internal/fips140"],
    "crypto/internal/fips140.setIndicator": ["crypto/internal/fips140"],
    "crypto/internal/sysrand.fatal": ["crypto/internal/sysrand"],
    "crypto/rand.fatal": ["crypto/rand"],
    "internal/runtime/maps.errNilAssign": ["internal/runtime/maps"],
    "internal/runtime/maps.fatal": ["internal/runtime/maps"],
    "internal/runtime/maps.newarray": ["internal/runtime/maps"],
    "internal/runtime/maps.newobject": ["internal/runtime/maps"],
    "internal/runtime/maps.rand": ["internal/runtime/maps"],
    "internal/runtime/maps.typedmemclr": ["internal/runtime/maps"],
    "internal/runtime/maps.typedmemmove": ["internal/runtime/maps"],
    "internal/sync.fatal": ["internal/sync"],
    "internal/sync.runtime_canSpin": ["internal/sync"],
    "internal/sync.runtime_doSpin": ["internal/sync"],
    "internal/sync.runtime_nanotime": ["internal/sync"],
    "internal/sync.runtime_Semrelease": ["internal/sync"],
    "internal/sync.runtime_SemacquireMutex": ["internal/sync"],
    "internal/sync.throw": ["internal/sync"],
    "internal/synctest.Run": ["internal/synctest"],
    "internal/synctest.Wait": ["internal/synctest"],
    "internal/synctest.acquire": ["internal/synctest"],
    "internal/synctest.release": ["internal/synctest"],
    "internal/synctest.inBubble": ["internal/synctest"],
    "runtime.getStaticuint64s": ["reflect"],
    "sync.runtime_SemacquireWaitGroup": ["sync"],
    "time.runtimeNow": ["time"],
    "time.runtimeNano": ["time"],
    "runtime.mapaccess1": ["runtime"],
    "runtime.mapaccess1_fast32": ["runtime"],
    "runtime.mapaccess1_fast64": ["runtime"],
    "runtime.mapaccess1_faststr": ["runtime"],
    "runtime.mapdelete_fast32": ["runtime"],
    "runtime.mapdelete_fast64": ["runtime"],
    "runtime.mapdelete_faststr": ["runtime"],
    "internal/cpu.riscvHWProbe": ["internal/cpu"],
    "internal/runtime/cgroup.throw": ["internal/runtime/cgroup"],
    "internal/runtime/maps.typeString": ["internal/runtime/maps"],
    "internal/synctest.IsInBubble": ["internal/synctest"],
    "internal/synctest.associate": ["internal/synctest"],
    "internal/synctest.disassociate": ["internal/synctest"],
    "internal/synctest.isAssociated": ["internal/synctest"],
    "runtime/trace.runtime_readTrace": ["runtime/trace"],
    "runtime/trace.runtime_traceClockUnitsPerSecond": ["runtime/trace"],
    "sync_test.runtime_blockUntilEmptyCleanupQueue": ["sync_test"],
    "time.runtimeIsBubbled": ["time"],
    "unique.runtime_blockUntilEmptyCleanupQueue": ["unique"],
    "net.newWindowsFile": ["net"],
    "testing/synctest.testingSynctestTest": ["testing/synctest"],
    "crypto/fips140.isBypassed": ["crypto/fips140"],
    "crypto/fips140.setBypass": ["crypto/fips140"],
    "crypto/fips140.unsetBypass": ["crypto/fips140"],
    "crypto/subtle.setDITEnabled": ["crypto/subtle"],
    "crypto/subtle.setDITDisabled": ["crypto/subtle"],
    "internal/cpu.sysctlbynameBytes": ["internal/cpu"],
    "internal/cpu.sysctlbynameInt32": ["internal/cpu"],
    "runtime.pprof_goroutineLeakProfileWithLabels": ["runtime/pprof"],
    "runtime/pprof.runtime_goroutineLeakGC": ["runtime/pprof"],
    "runtime/pprof.runtime_goroutineleakcount": ["runtime/pprof"],
    "runtime/secret.appendSignalStacks": ["runtime/secret"],
    "runtime/secret.count": ["runtime/secret"],
    "runtime/secret.dec": ["runtime/secret"],
    "runtime/secret.eraseSecrets": ["runtime/secret"],
    "runtime/secret.getStack": ["runtime/secret"],
    "runtime/secret.inc": ["runtime/secret"],
    "syscall.rawsyscalln": ["syscall"],
    "syscall.runtimeClearenv": ["syscall"],
    "syscall.syscalln": ["syscall"],
    "crypto/internal/rand.SetTestingReader": ["testing/cryptotest"],
    "testing.checkParallel": ["testing/cryptotest"],
    "runtime.addmoduledata": ([string])::with_length(0),
}

// check if a linkname reference to symbol s from refpkg is allowed
function (mutable l: &Loader).check_linkname(mutable refpkg: &OReader, name: string, s: Sym) {
    if l.flags & FLAG_CHECK_LINKNAME == 0 {
        return
    }
    let pkg = refpkg.unit.lib.pkg
    let error_val = function() {
        log::fatalf("%s: invalid reference to %s", pkg, name)
    }
    let (pkgs, ok) = blocked_linknames[name]
    if ok {
        for p in pkgs {
            if pkg == p {
                return
            }
            if strings::has_prefix(pkg, "crypto/internal/fips140/v") {
                let mutable parts = strings::split(pkg, "/")
                parts = parts[..<3].extend(parts[4..])
                let pkg = strings::join(parts, "/")
                if pkg == p {
                    return
                }
            }
        }
        error_val()
    }
    let (mutable r, mutable li) = l.to_local(s)
    if r == l.ext_reader {
        return
    }
    if not r.reader.std() {
        return
    }
    if r.unit.lib.pkg == pkg {
        return
    }
    let mutable osym = r.reader.sym(li)
    if r.reader.from_assembly() and not osym.is_linkname_std() and not osym.is_linkname() {
        if strings::has_prefix(name, pkg) {
            return
        }
        if not strings::contains(name, ".") {
            return
        }
        if not buildcfg::experiment.flags.regabi_wrappers {
            return
        }
        let other_abi = 1 - abi_to_ver(osym.abi(), r.version)
        let w = l.lookup(name, other_abi)
        if w != 0 {
            (r, li) = l.to_local(w)
            osym = r.reader.sym(li)
        }
    }
    if osym.is_linkname_std() {
        if refpkg.reader.std() {
            return
        }
    }
    if osym.is_linkname() {
        return
    }
    error_val()
}

// Loader.top_level_sym tests a symbol (by name and kind) to determine whether
// the symbol first class sym (participating in the link) or is an
// anonymous aux or sub-symbol containing some sub-part or payload of
// another symbol.
export function (mutable l: &Loader).top_level_sym(s: Sym) -> boolean {
    return top_level_sym(l.sym_name(s), l.sym_type(s))
}

// top_level_sym tests a symbol name and kind to determine whether
// the symbol first class sym (participating in the link) or is an
// anonymous aux or sub-symbol containing some sub-part or payload of
// another symbol.
function top_level_sym(sname: string, skind: sym::SymKind) -> boolean {
    if sname != "" {
        return true
    }
    when skind is {
        sym::SDWARFFCN | sym::SDWARFABSFCN | sym::SDWARFTYPE | sym::SDWARFCONST | sym::SDWARFCUINFO | sym::SDWARFRANGE | sym::SDWARFLOC | sym::SDWARFLINES | sym::SGOFUNC => {
            return true
        }
        _ => {
            return false
        }
    }
}

// Loader.clone_to_external takes the existing object file symbol (symIdx)
// and creates a new external symbol payload that is a clone with
// respect to name, version, type, relocations, etc. The idea here
// is that if the linker decides it wants to update the contents of
// a symbol originally discovered as part of an object file, it's
// easier to do this if we make the updates to an external symbol
// payload.
function (mutable l: &Loader).clone_to_external(sym_idx: Sym) -> &ExtSymPayload {
    if l.is_external(sym_idx) {
        panic("sym is already external, no need for clone")
    }
    let (mutable r, li) = l.to_local(sym_idx)
    let mutable osym = r.reader.sym(li)
    let sname = osym.name(r.reader)
    let sver = abi_to_ver(osym.abi(), r.version)
    let skind = sym::abi_sym_kind_to_sym_kind[osym.type() as objabi::SymKind]
    let pi = l.new_payload(sname, sver)
    let mutable pp = l.payloads[pi]
    pp.kind = skind
    pp.ver = sver
    pp.size = osym.siz() as int64
    pp.objidx = r.objidx
    if li < r.n_alldef() as uint32 {
        let mutable relocs = l.relocs(sym_idx)
        pp.relocs = ([goobj::Reloc])::with_length(relocs.count())
        for i in 0..<pp.relocs.length() {
            let mutable rel = relocs.at(i)
            pp.relocs[i].set(rel.reloc.off(), rel.reloc.siz(), rel.type() as uint16, rel.reloc.add(), goobj::SymRef { pkg_idx: 0, sym_idx: rel.sym() as uint32 })
        }
        pp.data = r.reader.data(li)
    }
    let auxs = r.reader.auxs(li)
    pp.auxs = auxs
    l.obj_syms[sym_idx] = ObjSym { objidx: l.ext_reader.objidx, s: pi as uint32 }
    l.ext_reader.syms = l.ext_reader.syms.appending(sym_idx)
    l.set_attr_duplicate_ok(sym_idx, r.reader.sym(li).dupok())
    l.set_attr_shared(sym_idx, r.reader.shared())
    if r.is_content_hashed(li) {
        l.content_hashed[sym_idx] = true
    }
    return pp
}

// Copy the payload of symbol src to dst. Both src and dst must be external
// symbols.
// The intended use case is that when building/linking against a shared library,
// where we do symbol name mangling, the Go object file may have reference to
// the original symbol name whereas the shared library provides a symbol with
// the mangled name. When we do mangling, we copy payload of mangled to original.
export function (mutable l: &Loader).copy_sym(src: Sym, dst: Sym) {
    if not l.is_external(dst) {
        panic("dst is not external")
    }
    if not l.is_external(src) {
        panic("src is not external")
    }
    l.payloads[l.ext_index(dst)] = l.payloads[l.ext_index(src)]
    l.set_sym_pkg(dst, l.sym_pkg(src))
}

// Loader.create_ext_sym creates a new external symbol with the specified name
// without adding it to any lookup tables, returning a Sym index for it.
export function (mutable l: &Loader).create_ext_sym(name: string, ver: integer) -> Sym {
    return l.new_ext_sym(name, ver)
}

// Loader.create_static_sym creates a new static symbol with the specified name
// without adding it to any lookup tables, returning a Sym index for it.
export function (mutable l: &Loader).create_static_sym(name: string) -> Sym {
    l.anon_version -= 1
    return l.new_ext_sym(name, l.anon_version)
}

export function (mutable l: &Loader).free_sym(i: Sym) {
    if l.is_external(i) {
        let mutable pp = l.get_payload(i)
        *pp = ExtSymPayload {}
    }
}

// RelocId is essentially a <S,R> tuple identifying the Rth
// relocation of symbol S.
struct RelocId {
    sym: Sym,
    ridx: integer,
}

// Loader.set_reloc_variant sets the 'variant' property of a relocation on
// some specific symbol.
export function (mutable l: &Loader).set_reloc_variant(s: Sym, ri: integer, v: sym::RelocVariant) {
    {
        let mutable relocs = l.relocs(s)
        if ri >= relocs.count() {
            panic("invalid relocation ID")
        }
    }
    if l.reloc_variant_field == nil {
        l.reloc_variant_field = ({RelocId: sym::RelocVariant})::new()
    }
    if v != 0 {
        l.reloc_variant_field[RelocId { sym: s, ridx: ri }] = v
    } else {
        l.reloc_variant_field.remove(RelocId { sym: s, ridx: ri })
    }
}

// Loader.reloc_variant returns the 'variant' property of a relocation on
// some specific symbol.
export function (l: &Loader).reloc_variant(s: Sym, ri: integer) -> sym::RelocVariant {
    return l.reloc_variant_field[RelocId { sym: s, ridx: ri }]
}

// Loader.undefined_reloc_targets iterates through the global symbol index
// space, looking for symbols with relocations targeting undefined
// references. The linker's loadlib method uses this to determine if
// there are unresolved references to functions in system libraries
// (for example, libgcc.a), presumably due to CGO code. Return value
// is a pair of lists of loader.Sym's. First list corresponds to the
// corresponding to the undefined symbols themselves, the second list
// is the symbol that is making a reference to the undef. The "limit"
// param controls the maximum number of results returned; if "limit"
// is -1, then all undefs are returned.
export function (mutable l: &Loader).undefined_reloc_targets(limit: integer) -> ([Sym], [Sym]) {
    let mutable result = ([Sym])::with_length(0)
    let mutable fromr = ([Sym])::with_length(0)
    label 'outerloop:
    let mutable si = 1 as Sym
    while si < l.obj_syms.length() as Sym {
        let mutable relocs = l.relocs(si)
        {
            let mutable ri = 0
            while ri < relocs.count() {
                let r = relocs.at(ri)
                let rs = r.sym()
                if rs != 0 and l.sym_type(rs) == sym::SXREF and l.sym_name(rs) != ".got" {
                    result = result.appending(rs)
                    fromr = fromr.appending(si)
                    if limit != -1 and result.length() >= limit {
                        break 'outerloop
                    }
                }
                ri += 1
            }
        }
        si += 1
    }
    return (result, fromr)
}

// Loader.assign_text_symbol_order populates the Textp slices within each
// library and compilation unit, insuring that packages are laid down
// in dependency order (internal first, then everything else). Return value
// is a slice of all text syms.
export function (mutable l: &Loader).assign_text_symbol_order(libs: [&sym::Library], intlibs: [boolean], extsyms: [Sym]) -> [Sym] {
    for lib in libs {
        if lib.textp.length() != 0 {
            panic("expected empty Textp slice for library")
        }
        if lib.dup_text_syms.length() != 0 {
            panic("expected empty DupTextSyms slice for library")
        }
    }
    let assigned_to_unit = make_bitmap(l.n_sym() + 1)
    let mutable textp = ([Sym])::with_length(0)
    for sym in extsyms {
        if not l.attr_reachable_field.has(sym) {
            continue
        }
        textp = textp.appending(sym)
    }
    for r in l.objs[GO_OBJ_START..] {
        let mutable lib = r.unit.lib
        {
            let mutable i = 0 as uint32
            let n = r.n_alldef() as uint32
            while i < n {
                let gi = l.to_global(r, i)
                if not l.attr_reachable_field.has(gi) {
                    i += 1
                    continue
                }
                let mutable osym = r.reader.sym(i)
                let st = sym::abi_sym_kind_to_sym_kind[osym.type() as objabi::SymKind]
                if not st.is_text() {
                    i += 1
                    continue
                }
                let dupok = osym.dupok()
                {
                    let (r2, i2) = l.to_local(gi)
                    if r2 != r or i2 != i {
                        lib.dup_text_syms = lib.dup_text_syms.appending(gi)
                        i += 1
                        continue
                    }
                }
                if dupok {
                    lib.dup_text_syms = lib.dup_text_syms.appending(gi)
                    i += 1
                    continue
                }
                lib.textp = lib.textp.appending(gi)
                i += 1
            }
        }
    }
    for do_internal in (([boolean; 2]) { true, false }) {
        for (idx, lib) in libs {
            if intlibs[idx] != do_internal {
                continue
            }
            let lists = ([[sym::LoaderSym]; 2]) { lib.textp, lib.dup_text_syms }
            for (i, list) in lists {
                for s in list {
                    let sym = s
                    if not assigned_to_unit.has(sym) {
                        textp = textp.appending(sym)
                        let mutable unit_val = l.sym_unit(sym)
                        if unit_val != nil {
                            unit_val.textp = unit_val.textp.appending(s)
                            assigned_to_unit.set(sym)
                        }
                        if i == 1 and l.sym_pkg(sym) != lib.pkg {
                            l.set_sym_pkg(sym, lib.pkg)
                        }
                    }
                }
            }
            lib.textp = nil
            lib.dup_text_syms = nil
        }
    }
    return textp
}

// ErrorReporter is a helper class for reporting errors.
export struct ErrorReporter {
    ldr: &Loader,
    export after_error_action: () -> unit,
}

// ErrorReporter.errorf method logs an error message.
// After each error, the error actions function will be invoked; this
// will either terminate the link immediately (if -h option given)
// or it will keep a count and exit if more than 20 errors have been printed.
// Logging an error means that on exit cmd/link will delete any
// output file and return a non-zero error code.
export function (mutable reporter: &ErrorReporter).errorf(s: Sym, mutable format: string, args: [any]...) {
    if s != 0 and reporter.ldr.sym_name(s) != "" {
        format = strings::replace_all(reporter.ldr.sym_name(s), "%", "%%") + ": " + format
    } else {
        format = fmt::sprintf("sym %d: %s", s, format)
    }
    format += "\n"
    fmt::fprintf(os::stderr, format, args...)
    reporter.after_error_action()
}

// Loader.get_error_reporter returns the loader's associated error reporter.
export function (l: &Loader).get_error_reporter() -> &ErrorReporter {
    return l.error_reporter
}

// Loader.errorf method logs an error message. See ErrorReporter.Errorf for details.
export function (mutable l: &Loader).errorf(s: Sym, format: string, args: [any]...) {
    l.error_reporter.errorf(s, format, args...)
}

// Symbol statistics.
export function (mutable l: &Loader).stat() -> string {
    let mutable s = fmt::sprintf("%d symbols, %d reachable\n", l.n_sym(), l.n_reachable_sym())
    s += fmt::sprintf("\t%d package symbols, %d hashed symbols, %d non-package symbols, %d external symbols\n", l.npkgsyms, l.nhashedsyms, (l.ext_start as integer) - l.npkgsyms - l.nhashedsyms, l.n_sym() - (l.ext_start as integer))
    return s
}

// For debugging.
export function (mutable l: &Loader).dump() {
    fmt::println("objs")
    for r in l.objs[GO_OBJ_START..] {
        if r != nil {
            fmt::println(r.unit.lib)
        }
    }
    fmt::println("extStart:", l.ext_start)
    fmt::println("Nsyms:", l.obj_syms.length())
    fmt::println("syms")
    {
        let mutable i = 1 as Sym
        while i < l.obj_syms.length() as Sym {
            let mutable pi = ""
            if l.is_external(i) {
                pi = fmt::sprintf("<ext %d>", l.ext_index(i))
            }
            let mutable sect = ""
            if l.sym_sect(i) != nil {
                sect = l.sym_sect(i).name
            }
            fmt::printf("%v %v %v %v %x %v\n", i, l.sym_name(i), l.sym_type(i), pi, l.sym_value(i), sect)
            i += 1
        }
    }
    fmt::println("symsByName")
    for (name, i) in l.syms_by_name[0] {
        fmt::println(i, name, 0)
    }
    for (name, i) in l.syms_by_name[1] {
        fmt::println(i, name, 1)
    }
    fmt::println("payloads:")
    for i in 0..<l.payloads.length() {
        let pp = l.payloads[i]
        fmt::println(i, pp.name, pp.ver, pp.kind)
    }
}
