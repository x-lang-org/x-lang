// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This package defines the Go object file format, and provide "low-level" functions
// for reading and writing object files.
// The object file is understood by the compiler, assembler, linker, and tools. They
// have "high level" code that operates on object files, handling application-specific
// logics, and use this package for the actual reading and writing. Specifically, the
// code below:
//
// - cmd/internal/obj/objfile.go (used by cmd/asm and cmd/compile)
// - cmd/internal/objfile/goobj.go (used cmd/nm, cmd/objdump)
// - cmd/link/internal/loader package (used by cmd/link)
//
// If the object file format changes, they may (or may not) need to change.

// Translated from go1.27.5 src/cmd/internal/goobj/objfile.go
module goobj

import cmd.internal.bio
import encoding.binary
import errors
import fmt
import unsafe

const STRING_REF_SIZE = 8

export type FingerprintType = [byte; 8]

export function (fp: FingerprintType).is_zero() -> boolean {
    return fp == FingerprintType::zero()
}

export const PKG_IDX_NONE = 2147483647

export const PKG_IDX_HASHED64 = 2147483646

export const PKG_IDX_HASHED = 2147483645

export const PKG_IDX_BUILTIN = 2147483644

export const PKG_IDX_SELF = 2147483643

export const PKG_IDX_SPECIAL = PKG_IDX_SELF

export const PKG_IDX_INVALID = 0

export const BLK_AUTOLIB = 0

export const BLK_PKG_IDX = 1

export const BLK_FILE = 2

export const BLK_SYMDEF = 3

export const BLK_HASHED64DEF = 4

export const BLK_HASHEDDEF = 5

export const BLK_NONPKGDEF = 6

export const BLK_NONPKGREF = 7

export const BLK_REF_FLAGS = 8

export const BLK_HASH64 = 9

export const BLK_HASH = 10

export const BLK_RELOC_IDX = 11

export const BLK_AUX_IDX = 12

export const BLK_DATA_IDX = 13

export const BLK_RELOC = 14

export const BLK_AUX = 15

export const BLK_DATA = 16

export const BLK_REF_NAME = 17

export const BLK_END = 18

export const N_BLK = 19

// File header.
// TODO: probably no need to export this.
export struct Header {
    export magic: string,
    export fingerprint: FingerprintType,
    export flags: uint32,
    export offsets: [uint32; N_BLK],
}

export const MAGIC = "\x00go120ld"

export function (h: &Header).write(mutable w: &Writer) {
    w.raw_string(h.magic)
    w.bytes(h.fingerprint[..])
    w.uint32(h.flags)
    for x in h.offsets {
        w.uint32(x)
    }
}

export function (mutable h: &Header).read(mutable r: &Reader) -> Error {
    let b = r.bytes_at(0, MAGIC.length())
    h.magic = b as string
    if h.magic != MAGIC {
        return errors::new("wrong magic, not a Go object file")
    }
    let mutable off = h.magic.length() as uint32
    h.fingerprint[..].copy_from(r.bytes_at(off, h.fingerprint.length()))
    off += 8
    h.flags = r.uint32_at(off)
    off += 4
    for i in 0..<h.offsets.length() {
        h.offsets[i] = r.uint32_at(off)
        off += 4
    }
    return nil
}

export function (h: &Header).size() -> integer {
    return h.magic.length() + h.fingerprint.length() + 4 + 4 * h.offsets.length()
}

// Autolib
export struct ImportedPkg {
    export pkg: string,
    export fingerprint: FingerprintType,
}

const IMPORTED_PKG_SIZE = STRING_REF_SIZE + 8

export function (p: &ImportedPkg).write(mutable w: &Writer) {
    w.string_ref(p.pkg)
    w.bytes(p.fingerprint[..])
}

// Symbol definition.
// Serialized format:
// Sym struct {
// Name  string
// ABI   uint16
// Type  uint8
// Flag  uint8
// Flag2 uint8
// Siz   uint32
// Align uint32
// }
export type Sym = [byte; SYM_SIZE]

export const SYM_SIZE = STRING_REF_SIZE + 2 + 1 + 1 + 1 + 4 + 4

export const SYM_AB_ISTATIC = ~(0 as uint16)

export const OBJ_FLAG_SHARED = 1

export const OBJ_FLAG_FROM_ASSEMBLY = 4

export const OBJ_FLAG_UNLINKABLE = 8

export const OBJ_FLAG_STD = 16

export const SYM_FLAG_DUPOK = 1

export const SYM_FLAG_LOCAL = 2

export const SYM_FLAG_TYPELINK = 4

export const SYM_FLAG_LEAF = 8

export const SYM_FLAG_NO_SPLIT = 16

export const SYM_FLAG_REFLECT_METHOD = 32

export const SYM_FLAG_GO_TYPE = 64

export const SYM_FLAG_USED_IN_IFACE = 1

export const SYM_FLAG_ITAB = 2

export const SYM_FLAG_DICT = 4

export const SYM_FLAG_PKG_INIT = 8

export const SYM_FLAG_LINKNAME = 16

export const SYM_FLAG_LINKNAME_STD = 32

export const SYM_FLAG_ABI_WRAPPER = 64

export const SYM_FLAG_WASM_EXPORT = 128

// Returns the length of the name of the symbol.
export function (s: &Sym).name_len(r: &Reader) -> integer {
    return binary::little_endian.uint32(s[..]) as integer
}

export function (s: &Sym).name(mutable r: &Reader) -> string {
    let len = binary::little_endian.uint32(s[..])
    let off = binary::little_endian.uint32(s[4..])
    return r.string_at(off, len)
}

export function (s: &Sym).abi() -> uint16 {
    return binary::little_endian.uint16(s[8..])
}

export function (s: &Sym).type() -> uint8 {
    return s[10]
}

export function (s: &Sym).flag() -> uint8 {
    return s[11]
}

export function (s: &Sym).flag2() -> uint8 {
    return s[12]
}

export function (s: &Sym).siz() -> uint32 {
    return binary::little_endian.uint32(s[13..])
}

export function (s: &Sym).align() -> uint32 {
    return binary::little_endian.uint32(s[17..])
}

export function (mutable s: &Sym).dupok() -> boolean {
    return s.flag() & SYM_FLAG_DUPOK != 0
}

export function (mutable s: &Sym).local() -> boolean {
    return s.flag() & SYM_FLAG_LOCAL != 0
}

export function (mutable s: &Sym).typelink() -> boolean {
    return s.flag() & SYM_FLAG_TYPELINK != 0
}

export function (mutable s: &Sym).leaf() -> boolean {
    return s.flag() & SYM_FLAG_LEAF != 0
}

export function (mutable s: &Sym).no_split() -> boolean {
    return s.flag() & SYM_FLAG_NO_SPLIT != 0
}

export function (mutable s: &Sym).reflect_method() -> boolean {
    return s.flag() & SYM_FLAG_REFLECT_METHOD != 0
}

export function (mutable s: &Sym).is_go_type() -> boolean {
    return s.flag() & SYM_FLAG_GO_TYPE != 0
}

export function (mutable s: &Sym).used_in_iface() -> boolean {
    return s.flag2() & SYM_FLAG_USED_IN_IFACE != 0
}

export function (mutable s: &Sym).is_itab() -> boolean {
    return s.flag2() & SYM_FLAG_ITAB != 0
}

export function (mutable s: &Sym).is_dict() -> boolean {
    return s.flag2() & SYM_FLAG_DICT != 0
}

export function (mutable s: &Sym).is_pkg_init() -> boolean {
    return s.flag2() & SYM_FLAG_PKG_INIT != 0
}

export function (mutable s: &Sym).is_linkname() -> boolean {
    return s.flag2() & SYM_FLAG_LINKNAME != 0
}

export function (mutable s: &Sym).is_linkname_std() -> boolean {
    return s.flag2() & SYM_FLAG_LINKNAME_STD != 0
}

export function (mutable s: &Sym).abi_wrapper() -> boolean {
    return s.flag2() & SYM_FLAG_ABI_WRAPPER != 0
}

export function (mutable s: &Sym).wasm_export() -> boolean {
    return s.flag2() & SYM_FLAG_WASM_EXPORT != 0
}

export function (s: &Sym).set_name(x: string, mutable w: &Writer) {
    binary::little_endian.put_uint32(s[..], x.length() as uint32)
    binary::little_endian.put_uint32(s[4..], w.string_off(x))
}

export function (s: &Sym).set_abi(x: uint16) {
    binary::little_endian.put_uint16(s[8..], x)
}

export function (mutable s: &Sym).set_type(x: uint8) {
    s[10] = x
}

export function (mutable s: &Sym).set_flag(x: uint8) {
    s[11] = x
}

export function (mutable s: &Sym).set_flag2(x: uint8) {
    s[12] = x
}

export function (s: &Sym).set_siz(x: uint32) {
    binary::little_endian.put_uint32(s[13..], x)
}

export function (s: &Sym).set_align(x: uint32) {
    binary::little_endian.put_uint32(s[17..], x)
}

export function (s: &Sym).write(mutable w: &Writer) {
    w.bytes(s[..])
}

// for testing
function (s: &Sym).from_bytes(b: [byte]) {
    s[..].copy_from(b)
}

// Symbol reference.
export struct SymRef {
    export pkg_idx: uint32,
    export sym_idx: uint32,
}

export function (s: SymRef).is_zero() -> boolean {
    return s == SymRef {}
}

// Hash64
export type Hash64Type = [byte; HASH64_SIZE]

export const HASH64_SIZE = 8

// Hash
export type HashType = [byte; HASH_SIZE]

export const HASH_SIZE = 16

// Relocation.
// Serialized format:
// Reloc struct {
// Off  int32
// Siz  uint8
// Type uint16
// Add  int64
// Sym  SymRef
// }
export type Reloc = [byte; RELOC_SIZE]

export const RELOC_SIZE = 4 + 1 + 2 + 8 + 8

export function (r: &Reloc).off() -> int32 {
    return binary::little_endian.uint32(r[..]) as int32
}

export function (r: &Reloc).siz() -> uint8 {
    return r[4]
}

export function (r: &Reloc).type() -> uint16 {
    return binary::little_endian.uint16(r[5..])
}

export function (r: &Reloc).add() -> int64 {
    return binary::little_endian.uint64(r[7..]) as int64
}

export function (r: &Reloc).sym() -> SymRef {
    return SymRef { pkg_idx: binary::little_endian.uint32(r[15..]), sym_idx: binary::little_endian.uint32(r[19..]) }
}

export function (r: &Reloc).set_off(x: int32) {
    binary::little_endian.put_uint32(r[..], x as uint32)
}

export function (mutable r: &Reloc).set_siz(x: uint8) {
    r[4] = x
}

export function (r: &Reloc).set_type(x: uint16) {
    binary::little_endian.put_uint16(r[5..], x)
}

export function (r: &Reloc).set_add(x: int64) {
    binary::little_endian.put_uint64(r[7..], x as uint64)
}

export function (r: &Reloc).set_sym(x: SymRef) {
    binary::little_endian.put_uint32(r[15..], x.pkg_idx)
    binary::little_endian.put_uint32(r[19..], x.sym_idx)
}

export function (mutable r: &Reloc).set(off: int32, size: uint8, typ: uint16, add: int64, sym: SymRef) {
    r.set_off(off)
    r.set_siz(size)
    r.set_type(typ)
    r.set_add(add)
    r.set_sym(sym)
}

export function (r: &Reloc).write(mutable w: &Writer) {
    w.bytes(r[..])
}

// for testing
function (r: &Reloc).from_bytes(b: [byte]) {
    r[..].copy_from(b)
}

// Aux symbol info.
// Serialized format:
// Aux struct {
// Type uint8
// Sym  SymRef
// }
export type Aux = [byte; AUX_SIZE]

export const AUX_SIZE = 1 + 8

export const AUX_GOTYPE = 0

export const AUX_FUNC_INFO = 1

export const AUX_FUNCDATA = 2

export const AUX_DWARF_INFO = 3

export const AUX_DWARF_LOC = 4

export const AUX_DWARF_RANGES = 5

export const AUX_DWARF_LINES = 6

export const AUX_PCSP = 7

export const AUX_PCFILE = 8

export const AUX_PCLINE = 9

export const AUX_PCINLINE = 10

export const AUX_PCDATA = 11

export const AUX_WASM_IMPORT = 12

export const AUX_WASM_TYPE = 13

export const AUX_SEH_UNWIND_INFO = 14

export function (a: &Aux).type() -> uint8 {
    return a[0]
}

export function (a: &Aux).sym() -> SymRef {
    return SymRef { pkg_idx: binary::little_endian.uint32(a[1..]), sym_idx: binary::little_endian.uint32(a[5..]) }
}

export function (mutable a: &Aux).set_type(x: uint8) {
    a[0] = x
}

export function (a: &Aux).set_sym(x: SymRef) {
    binary::little_endian.put_uint32(a[1..], x.pkg_idx)
    binary::little_endian.put_uint32(a[5..], x.sym_idx)
}

export function (a: &Aux).write(mutable w: &Writer) {
    w.bytes(a[..])
}

// for testing
function (a: &Aux).from_bytes(b: [byte]) {
    a[..].copy_from(b)
}

// Referenced symbol flags.
// Serialized format:
// RefFlags struct {
// Sym   symRef
// Flag  uint8
// Flag2 uint8
// }
export type RefFlags = [byte; REF_FLAGS_SIZE]

export const REF_FLAGS_SIZE = 8 + 1 + 1

export function (r: &RefFlags).sym() -> SymRef {
    return SymRef { pkg_idx: binary::little_endian.uint32(r[..]), sym_idx: binary::little_endian.uint32(r[4..]) }
}

export function (r: &RefFlags).flag() -> uint8 {
    return r[8]
}

export function (r: &RefFlags).flag2() -> uint8 {
    return r[9]
}

export function (r: &RefFlags).set_sym(x: SymRef) {
    binary::little_endian.put_uint32(r[..], x.pkg_idx)
    binary::little_endian.put_uint32(r[4..], x.sym_idx)
}

export function (mutable r: &RefFlags).set_flag(x: uint8) {
    r[8] = x
}

export function (mutable r: &RefFlags).set_flag2(x: uint8) {
    r[9] = x
}

export function (r: &RefFlags).write(mutable w: &Writer) {
    w.bytes(r[..])
}

// Used to construct an artificially large array type when reading an
// item from the object file relocs section or aux sym section (needs
// to work on 32-bit as well as 64-bit). See issue 41621.
const HUGE = ((1 << 31) - 1) / RELOC_SIZE

// Referenced symbol name.
// Serialized format:
// RefName struct {
// Sym  symRef
// Name string
// }
export type RefName = [byte; REF_NAME_SIZE]

export const REF_NAME_SIZE = 8 + STRING_REF_SIZE

export function (n: &RefName).sym() -> SymRef {
    return SymRef { pkg_idx: binary::little_endian.uint32(n[..]), sym_idx: binary::little_endian.uint32(n[4..]) }
}

export function (n: &RefName).name(mutable r: &Reader) -> string {
    let len = binary::little_endian.uint32(n[8..])
    let off = binary::little_endian.uint32(n[12..])
    return r.string_at(off, len)
}

export function (n: &RefName).set_sym(x: SymRef) {
    binary::little_endian.put_uint32(n[..], x.pkg_idx)
    binary::little_endian.put_uint32(n[4..], x.sym_idx)
}

export function (n: &RefName).set_name(x: string, mutable w: &Writer) {
    binary::little_endian.put_uint32(n[8..], x.length() as uint32)
    binary::little_endian.put_uint32(n[12..], w.string_off(x))
}

export function (n: &RefName).write(mutable w: &Writer) {
    w.bytes(n[..])
}

export struct Writer {
    wr: &bio::Writer,
    string_map: {string: uint32},
    off: uint32,
    b: [byte; 8],
}

export function new_writer(wr: &bio::Writer) -> &Writer {
    return &Writer { wr: wr, string_map: ({string: uint32})::new() }
}

export function (mutable w: &Writer).add_string(s: string) {
    {
        let (_, ok) = w.string_map[s]
        if ok {
            return
        }
    }
    w.string_map[s] = w.off
    w.raw_string(s)
}

function (w: &Writer).string_off(s: string) -> uint32 {
    let (off, ok) = w.string_map[s]
    if not ok {
        panic(fmt::sprintf("writeStringRef: string not added: %q", s))
    }
    return off
}

export function (mutable w: &Writer).string_ref(s: string) {
    w.uint32(s.length() as uint32)
    w.uint32(w.string_off(s))
}

export function (mutable w: &Writer).raw_string(s: string) {
    w.wr.writer.write_string(s)
    w.off += s.length() as uint32
}

export function (mutable w: &Writer).bytes(s: [byte]) {
    w.wr.writer.write(s)
    w.off += s.length() as uint32
}

export function (mutable w: &Writer).uint64(x: uint64) {
    binary::little_endian.put_uint64(w.b[..], x)
    w.wr.writer.write(w.b[..])
    w.off += 8
}

export function (mutable w: &Writer).uint32(x: uint32) {
    binary::little_endian.put_uint32(w.b[..<4], x)
    w.wr.writer.write(w.b[..<4])
    w.off += 4
}

export function (mutable w: &Writer).uint16(x: uint16) {
    binary::little_endian.put_uint16(w.b[..<2], x)
    w.wr.writer.write(w.b[..<2])
    w.off += 2
}

export function (mutable w: &Writer).uint8(x: uint8) {
    w.wr.writer.write_byte(x)
    w.off += 1
}

export function (w: &Writer).offset() -> uint32 {
    return w.off
}

export struct Reader {
    b: [byte],
    readonly: boolean,
    start: uint32,
    h: Header,
}

export function new_reader_from_bytes(b: [byte], readonly: boolean) -> &Reader {
    let mutable r = &Reader { b: b, readonly: readonly, start: 0 }
    let err = r.h.read(r)
    if err != nil {
        return nil
    }
    return r
}

export function (r: &Reader).bytes_at(off: uint32, len: integer) -> [byte] {
    if len == 0 {
        return nil
    }
    let end = (off as integer) + len
    return r.b[off as integer..<end].clip()
}

function (mutable r: &Reader).uint64_at(off: uint32) -> uint64 {
    let b = r.bytes_at(off, 8)
    return binary::little_endian.uint64(b)
}

function (mutable r: &Reader).uint32_at(off: uint32) -> uint32 {
    let b = r.bytes_at(off, 4)
    return binary::little_endian.uint32(b)
}

export function (r: &Reader).string_at(off: uint32, len: uint32) -> string {
    let b = r.b[off..<off + len]
    if r.readonly {
        return to_string(b)
    }
    return b as string
}

function to_string(mutable b: [byte]) -> string {
    if b.length() == 0 {
        return ""
    }
    return unsafe::string(&b[0], b.length())
}

export function (mutable r: &Reader).string_ref(off: uint32) -> string {
    let l = r.uint32_at(off)
    return r.string_at(r.uint32_at(off + 4), l)
}

export function (r: &Reader).fingerprint() -> FingerprintType {
    return r.h.fingerprint
}

export function (mutable r: &Reader).autolib() -> [ImportedPkg] {
    let n = (r.h.offsets[BLK_AUTOLIB + 1] - r.h.offsets[BLK_AUTOLIB]) / IMPORTED_PKG_SIZE
    let mutable s = ([ImportedPkg])::with_length(n)
    let mutable off = r.h.offsets[BLK_AUTOLIB]
    for i in 0..<s.length() {
        s[i].pkg = r.string_ref(off)
        s[i].fingerprint[..].copy_from(r.bytes_at(off + STRING_REF_SIZE, s[i].fingerprint.length()))
        off += IMPORTED_PKG_SIZE
    }
    return s
}

export function (mutable r: &Reader).pkglist() -> [string] {
    let n = (r.h.offsets[BLK_PKG_IDX + 1] - r.h.offsets[BLK_PKG_IDX]) / STRING_REF_SIZE
    let mutable s = ([string])::with_length(n)
    let mutable off = r.h.offsets[BLK_PKG_IDX]
    for i in 0..<s.length() {
        s[i] = r.string_ref(off)
        off += STRING_REF_SIZE
    }
    return s
}

export function (r: &Reader).n_pkg() -> integer {
    return ((r.h.offsets[BLK_PKG_IDX + 1] - r.h.offsets[BLK_PKG_IDX]) as integer) / STRING_REF_SIZE
}

export function (mutable r: &Reader).pkg(i: integer) -> string {
    let off = r.h.offsets[BLK_PKG_IDX] + (i as uint32) * STRING_REF_SIZE
    return r.string_ref(off)
}

export function (r: &Reader).n_file() -> integer {
    return ((r.h.offsets[BLK_FILE + 1] - r.h.offsets[BLK_FILE]) as integer) / STRING_REF_SIZE
}

export function (mutable r: &Reader).file(i: integer) -> string {
    let off = r.h.offsets[BLK_FILE] + (i as uint32) * STRING_REF_SIZE
    return r.string_ref(off)
}

export function (r: &Reader).n_sym() -> integer {
    return ((r.h.offsets[BLK_SYMDEF + 1] - r.h.offsets[BLK_SYMDEF]) as integer) / SYM_SIZE
}

export function (r: &Reader).n_hashed64def() -> integer {
    return ((r.h.offsets[BLK_HASHED64DEF + 1] - r.h.offsets[BLK_HASHED64DEF]) as integer) / SYM_SIZE
}

export function (r: &Reader).n_hasheddef() -> integer {
    return ((r.h.offsets[BLK_HASHEDDEF + 1] - r.h.offsets[BLK_HASHEDDEF]) as integer) / SYM_SIZE
}

export function (r: &Reader).n_nonpkgdef() -> integer {
    return ((r.h.offsets[BLK_NONPKGDEF + 1] - r.h.offsets[BLK_NONPKGDEF]) as integer) / SYM_SIZE
}

export function (r: &Reader).n_nonpkgref() -> integer {
    return ((r.h.offsets[BLK_NONPKGREF + 1] - r.h.offsets[BLK_NONPKGREF]) as integer) / SYM_SIZE
}

// Reader.sym_off returns the offset of the i-th symbol.
export function (r: &Reader).sym_off(i: uint32) -> uint32 {
    return r.h.offsets[BLK_SYMDEF] + i * SYM_SIZE
}

// Reader.sym returns a pointer to the i-th symbol.
export function (mutable r: &Reader).sym(i: uint32) -> &Sym {
    let off = r.sym_off(i)
    return (&r.b[off]) as unsafe::Pointer as &Sym
}

// Reader.n_ref_flags returns the number of referenced symbol flags.
export function (r: &Reader).n_ref_flags() -> integer {
    return ((r.h.offsets[BLK_REF_FLAGS + 1] - r.h.offsets[BLK_REF_FLAGS]) as integer) / REF_FLAGS_SIZE
}

// Reader.ref_flags returns a pointer to the i-th referenced symbol flags.
// Note: here i is not a local symbol index, just a counter.
export function (mutable r: &Reader).ref_flags(i: integer) -> &RefFlags {
    let off = r.h.offsets[BLK_REF_FLAGS] + ((i * REF_FLAGS_SIZE) as uint32)
    return (&r.b[off]) as unsafe::Pointer as &RefFlags
}

// Reader.hash64 returns the i-th short hashed symbol's hash.
// Note: here i is the index of short hashed symbols, not all symbols
// (unlike other accessors).
export function (mutable r: &Reader).hash64(i: uint32) -> uint64 {
    let off = r.h.offsets[BLK_HASH64] + i * HASH64_SIZE
    return r.uint64_at(off)
}

// Reader.hash returns a pointer to the i-th hashed symbol's hash.
// Note: here i is the index of hashed symbols, not all symbols
// (unlike other accessors).
export function (mutable r: &Reader).hash(i: uint32) -> &HashType {
    let off = r.h.offsets[BLK_HASH] + i * HASH_SIZE
    return (&r.b[off]) as unsafe::Pointer as &HashType
}

// Reader.n_reloc returns the number of relocations of the i-th symbol.
export function (mutable r: &Reader).n_reloc(i: uint32) -> integer {
    let reloc_idx_off = r.h.offsets[BLK_RELOC_IDX] + i * 4
    return (r.uint32_at(reloc_idx_off + 4) - r.uint32_at(reloc_idx_off)) as integer
}

// Reader.reloc_off returns the offset of the j-th relocation of the i-th symbol.
export function (mutable r: &Reader).reloc_off(i: uint32, j: integer) -> uint32 {
    let reloc_idx_off = r.h.offsets[BLK_RELOC_IDX] + i * 4
    let reloc_idx = r.uint32_at(reloc_idx_off)
    return r.h.offsets[BLK_RELOC] + (reloc_idx + (j as uint32)) * (RELOC_SIZE as uint32)
}

// Reader.reloc returns a pointer to the j-th relocation of the i-th symbol.
export function (mutable r: &Reader).reloc(i: uint32, j: integer) -> &Reloc {
    let off = r.reloc_off(i, j)
    return (&r.b[off]) as unsafe::Pointer as &Reloc
}

// Reader.relocs returns a pointer to the relocations of the i-th symbol.
export function (mutable r: &Reader).relocs(i: uint32) -> [Reloc] {
    let off = r.reloc_off(i, 0)
    let n = r.n_reloc(i)
    return ((&r.b[off]) as unsafe::Pointer as &[Reloc; HUGE])[..<n].clip()
}

// Reader.n_aux returns the number of aux symbols of the i-th symbol.
export function (mutable r: &Reader).n_aux(i: uint32) -> integer {
    let aux_idx_off = r.h.offsets[BLK_AUX_IDX] + i * 4
    return (r.uint32_at(aux_idx_off + 4) - r.uint32_at(aux_idx_off)) as integer
}

// Reader.aux_off returns the offset of the j-th aux symbol of the i-th symbol.
export function (mutable r: &Reader).aux_off(i: uint32, j: integer) -> uint32 {
    let aux_idx_off = r.h.offsets[BLK_AUX_IDX] + i * 4
    let aux_idx = r.uint32_at(aux_idx_off)
    return r.h.offsets[BLK_AUX] + (aux_idx + (j as uint32)) * (AUX_SIZE as uint32)
}

// Reader.aux returns a pointer to the j-th aux symbol of the i-th symbol.
export function (mutable r: &Reader).aux(i: uint32, j: integer) -> &Aux {
    let off = r.aux_off(i, j)
    return (&r.b[off]) as unsafe::Pointer as &Aux
}

// Reader.auxs returns the aux symbols of the i-th symbol.
export function (mutable r: &Reader).auxs(i: uint32) -> [Aux] {
    let off = r.aux_off(i, 0)
    let n = r.n_aux(i)
    return ((&r.b[off]) as unsafe::Pointer as &[Aux; HUGE])[..<n].clip()
}

// Reader.data_off returns the offset of the i-th symbol's data.
export function (mutable r: &Reader).data_off(i: uint32) -> uint32 {
    let data_idx_off = r.h.offsets[BLK_DATA_IDX] + i * 4
    return r.h.offsets[BLK_DATA] + r.uint32_at(data_idx_off)
}

// Reader.data_size returns the size of the i-th symbol's data.
export function (mutable r: &Reader).data_size(i: uint32) -> integer {
    let data_idx_off = r.h.offsets[BLK_DATA_IDX] + i * 4
    return (r.uint32_at(data_idx_off + 4) - r.uint32_at(data_idx_off)) as integer
}

// Reader.data returns the i-th symbol's data.
export function (mutable r: &Reader).data(i: uint32) -> [byte] {
    let data_idx_off = r.h.offsets[BLK_DATA_IDX] + i * 4
    let base = r.h.offsets[BLK_DATA]
    let off = r.uint32_at(data_idx_off)
    let end = r.uint32_at(data_idx_off + 4)
    return r.bytes_at(base + off, (end - off) as integer)
}

// Reader.data_string returns the i-th symbol's data as a string.
export function (mutable r: &Reader).data_string(i: uint32) -> string {
    let data_idx_off = r.h.offsets[BLK_DATA_IDX] + i * 4
    let base = r.h.offsets[BLK_DATA]
    let off = r.uint32_at(data_idx_off)
    let end = r.uint32_at(data_idx_off + 4)
    return r.string_at(base + off, end - off)
}

// Reader.n_ref_name returns the number of referenced symbol names.
export function (r: &Reader).n_ref_name() -> integer {
    return ((r.h.offsets[BLK_REF_NAME + 1] - r.h.offsets[BLK_REF_NAME]) as integer) / REF_NAME_SIZE
}

// Reader.ref_name returns a pointer to the i-th referenced symbol name.
// Note: here i is not a local symbol index, just a counter.
export function (mutable r: &Reader).ref_name(i: integer) -> &RefName {
    let off = r.h.offsets[BLK_REF_NAME] + ((i * REF_NAME_SIZE) as uint32)
    return (&r.b[off]) as unsafe::Pointer as &RefName
}

// Reader.read_only returns whether r.BytesAt returns read-only bytes.
export function (r: &Reader).read_only() -> boolean {
    return r.readonly
}

// Reader.flags returns the flag bits read from the object file header.
export function (r: &Reader).flags() -> uint32 {
    return r.h.flags
}

export function (mutable r: &Reader).shared() -> boolean {
    return r.flags() & OBJ_FLAG_SHARED != 0
}

export function (mutable r: &Reader).from_assembly() -> boolean {
    return r.flags() & OBJ_FLAG_FROM_ASSEMBLY != 0
}

export function (mutable r: &Reader).unlinkable() -> boolean {
    return r.flags() & OBJ_FLAG_UNLINKABLE != 0
}

export function (mutable r: &Reader).std() -> boolean {
    return r.flags() & OBJ_FLAG_STD != 0
}
