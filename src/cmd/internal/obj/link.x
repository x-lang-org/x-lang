// Derived from Inferno utils/6l/l.h and related files.
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/6l/l.h
//
//	Copyright © 1994-1999 Lucent Technologies Inc.  All rights reserved.
//	Portions Copyright © 1995-1997 C H Forsyth (forsyth@terzarima.net)
//	Portions Copyright © 1997-1999 Vita Nuova Limited
//	Portions Copyright © 2000-2007 Vita Nuova Holdings Limited (www.vitanuova.com)
//	Portions Copyright © 2004,2006 Bruce Ellis
//	Portions Copyright © 2005-2007 C H Forsyth (forsyth@terzarima.net)
//	Revisions Copyright © 2000-2007 Lucent Technologies Inc. and others
//	Portions Copyright © 2009 The Go Authors. All rights reserved.
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.  IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.

// Translated from go1.27.5 src/cmd/internal/obj/link.go
module obj

import bufio
import bytes
import cmd.internal.dwarf
import cmd.internal.goobj
import cmd.internal.objabi
import cmd.internal.src
import cmd.internal.sys
import encoding.binary
import fmt
import internal.abi
import strings
import sync
import sync.atomic
import io

export struct Addr {
    export reg: int16,
    export index: int16,
    export scale: int16,
    export type: AddrType,
    export name: AddrName,
    export class: int8,
    export offset: int64,
    export sym: &LSym,
    export val: any,
}

export type AddrName = int8

export const NAME_NONE: AddrName = 0

export const NAME_EXTERN: AddrName = 1

export const NAME_STATIC: AddrName = 2

export const NAME_AUTO: AddrName = 3

export const NAME_PARAM: AddrName = 4

// A reference to name@GOT(SB) is a reference to the entry in the global offset
// table for 'name'.
export const NAME_GOTREF: AddrName = 5

// Indicates that this is a reference to a TOC anchor.
export const NAME_TOCREF: AddrName = 6

export type AddrType = uint8

export const TYPE_NONE: AddrType = 0

export const TYPE_BRANCH: AddrType = 1

export const TYPE_TEXTSIZE: AddrType = 2

export const TYPE_MEM: AddrType = 3

export const TYPE_CONST: AddrType = 4

export const TYPE_FCONST: AddrType = 5

export const TYPE_SCONST: AddrType = 6

export const TYPE_REG: AddrType = 7

export const TYPE_ADDR: AddrType = 8

export const TYPE_SHIFT: AddrType = 9

export const TYPE_REGREG: AddrType = 10

export const TYPE_REGREG2: AddrType = 11

export const TYPE_INDIR: AddrType = 12

export const TYPE_REGLIST: AddrType = 13

export const TYPE_SPECIAL: AddrType = 14

export function (a: &Addr).target() -> &Prog {
    if a.type == TYPE_BRANCH and a.val != nil {
        return assert_as<&Prog>(a.val)
    }
    return nil
}

export function (mutable a: &Addr).set_target(t: &Prog) {
    if a.type != TYPE_BRANCH {
        panic("setting branch target when type is not TYPE_BRANCH")
    }
    a.val = t
}

export function (mutable a: &Addr).set_const(v: int64) {
    a.sym = nil
    a.type = TYPE_CONST
    a.offset = v
}

// Prog describes a single machine instruction.
// The general instruction form is:
// (1) As.Scond From [, ...RestArgs], To
// (2) As.Scond From, Reg [, ...RestArgs], To, RegTo2
// where As is an opcode and the others are arguments:
// From, Reg are sources, and To, RegTo2 are destinations.
// RestArgs can hold additional sources and destinations.
// Usually, not all arguments are present.
// For example, MOVL R1, R2 encodes using only As=MOVL, From=R1, To=R2.
// The Scond field holds additional condition bits for systems (like arm)
// that have generalized conditional execution.
// (2) form is present for compatibility with older code,
// to avoid too much changes in a single swing.
// (1) scheme is enough to express any kind of operand combination.
// Jump instructions use the To.Val field to point to the target *Prog,
// which must be in the same linked list as the jump instruction.
// The Progs for a given function are arranged in a list linked through the Link field.
// Each Prog is charged to a specific source line in the debug information,
// specified by Pos.Line().
// Every Prog has a Ctxt field that defines its context.
// For performance reasons, Progs are usually bulk allocated, cached, and reused;
// those bulk allocators should always be used, rather than new(Prog).
// The other fields not yet mentioned are for use by the back ends and should
// be left zeroed by creators of Prog lists.
export struct Prog {
    export ctxt: &Link,
    export link: &Prog,
    export from: Addr,
    export rest_args: [AddrPos],
    export to: Addr,
    export pool: &Prog,
    export forwd: &Prog,
    export rel: &Prog,
    export pc: int64,
    export pos: src::XPos,
    export spadj: int32,
    export as: As,
    export reg: int16,
    export reg_to2: int16,
    export mark: uint16,
    export optab: uint16,
    export scond: uint8,
    export back: uint8,
    export ft: uint8,
    export tt: uint8,
    export isize: uint8,
}

// AddrPos indicates whether the operand is the source or the destination.
export struct AddrPos {
    export addr: Addr,
    export pos: OperandPos,
}

export function (self_recv: &AddrPos).set_const(v: int64) {
    self_recv.addr.set_const(v)
}

export function (self_recv: &AddrPos).set_target(t: &Prog) {
    self_recv.addr.set_target(t)
}

export function (self_recv: &AddrPos).target() -> &Prog {
    return self_recv.addr.target()
}

export function (self_recv: &AddrPos).write_name_to(w: io::Writer) {
    self_recv.addr.write_name_to(w)
}

function (self_recv: &AddrPos).write_name_to_inner(w: io::Writer, abi_detail: boolean) {
    self_recv.addr.write_name_to_inner(w, abi_detail)
}

export type OperandPos = int8

export const SOURCE: OperandPos = 0

export const DESTINATION: OperandPos = 1

// Prog.from3_type returns p.GetFrom3().Type, or TYPE_NONE when
// p.GetFrom3() returns nil.
export function (mutable p: &Prog).from3_type() -> AddrType {
    let from3 = p.get_from3()
    if from3 == nil {
        return TYPE_NONE
    }
    return from3.type
}

// Prog.get_from3 returns second source operand (the first is Prog.From).
// The same kinds of operands are saved in order so GetFrom3 actually
// return the first source operand in p.RestArgs.
// In combination with Prog.From and Prog.To it makes common 3 operand
// case easier to use.
export function (mutable p: &Prog).get_from3() -> &Addr {
    for i in 0..<p.rest_args.length() {
        if p.rest_args[i].pos == SOURCE {
            return &p.rest_args[i].addr
        }
    }
    return nil
}

// Prog.add_rest_source assigns []Args{{a, Source}} to p.RestArgs.
export function (mutable p: &Prog).add_rest_source(a: Addr) {
    p.rest_args = p.rest_args.appending(AddrPos { addr: a, pos: SOURCE })
}

// Prog.add_rest_source_reg calls p.AddRestSource with a register Addr containing reg.
export function (mutable p: &Prog).add_rest_source_reg(reg: int16) {
    p.add_rest_source(Addr { type: TYPE_REG, reg: reg })
}

// Prog.add_rest_source_const calls p.AddRestSource with a const Addr containing off.
export function (mutable p: &Prog).add_rest_source_const(off: int64) {
    p.add_rest_source(Addr { type: TYPE_CONST, offset: off })
}

// Prog.add_rest_dest assigns []Args{{a, Destination}} to p.RestArgs when the second destination
// operand does not fit into prog.RegTo2.
export function (mutable p: &Prog).add_rest_dest(a: Addr) {
    p.rest_args = p.rest_args.appending(AddrPos { addr: a, pos: DESTINATION })
}

// Prog.get_to2 returns the second destination operand.
// The same kinds of operands are saved in order so GetTo2 actually
// return the first destination operand in Prog.RestArgs[]
export function (mutable p: &Prog).get_to2() -> &Addr {
    for i in 0..<p.rest_args.length() {
        if p.rest_args[i].pos == DESTINATION {
            return &p.rest_args[i].addr
        }
    }
    return nil
}

// Prog.add_rest_source_args assigns more than one source operands to p.RestArgs.
export function (mutable p: &Prog).add_rest_source_args(args: [Addr]) {
    for i in 0..<args.length() {
        p.rest_args = p.rest_args.appending(AddrPos { addr: args[i], pos: SOURCE })
    }
}

// An As denotes an assembler opcode.
// There are some portable opcodes, declared here in package obj,
// that are common to all architectures.
// However, the majority of opcodes are arch-specific
// and are declared in their respective architecture's subpackage.
export type As = int16

export const AXXX: As = 0

export const ACALL: As = 1

export const ADUFFCOPY: As = 2

export const ADUFFZERO: As = 3

export const AEND: As = 4

export const AFUNCDATA: As = 5

export const AJMP: As = 6

export const ANOP: As = 7

export const APCALIGN: As = 8

export const APCALIGNMAX: As = 9

export const APCDATA: As = 10

export const ARET: As = 11

export const AGETCALLERPC: As = 12

export const ATEXT: As = 13

export const AUNDEF: As = 14

export const A_ARCHSPECIFIC: As = 15

export const A_BASE386 = 2048

export const A_BASE_ARM = 4096

export const A_BASE_AMD64 = 6144

export const A_BASE_PPC64 = 8192

export const A_BASE_ARM64 = 10240

export const A_BASE_MIPS = 12288

export const A_BASE_LOONG64 = 14336

export const A_BASE_RISCV = 16384

export const A_BASE_S390_X = 18432

export const A_BASE_WASM = 20480

export const ALLOWED_OP_CODES = 1 << 11

export const A_MASK = ALLOWED_OP_CODES - 1

// An LSym is the sort of symbol that is written to an object file.
// It represents Go symbols in a flat pkg+"."+name namespace.
export struct LSym {
    export name: string,
    export attribute: Attribute,
    export type: objabi::SymKind,
    export align: int16,
    export size: int64,
    export gotype: &LSym,
    export p: [byte],
    export r: [Reloc],
    export extra: &any,
    export pkg: string,
    export pkg_idx: int32,
    export sym_idx: int32,
}

export function (self_recv: &LSym).abi() -> ABI {
    return self_recv.attribute.abi()
}

export function (self_recv: &LSym).abi_wrapper() -> boolean {
    return self_recv.attribute.abi_wrapper()
}

export function (self_recv: &LSym).c_func() -> boolean {
    return self_recv.attribute.c_func()
}

export function (self_recv: &LSym).content_addressable() -> boolean {
    return self_recv.attribute.content_addressable()
}

export function (self_recv: &LSym).duplicate_ok() -> boolean {
    return self_recv.attribute.duplicate_ok()
}

export function (self_recv: &LSym).indexed() -> boolean {
    return self_recv.attribute.indexed()
}

export function (self_recv: &LSym).is_linkname() -> boolean {
    return self_recv.attribute.is_linkname()
}

export function (self_recv: &LSym).is_linkname_std() -> boolean {
    return self_recv.attribute.is_linkname_std()
}

export function (self_recv: &LSym).is_pcdata() -> boolean {
    return self_recv.attribute.is_pcdata()
}

export function (self_recv: &LSym).is_pkg_init() -> boolean {
    return self_recv.attribute.is_pkg_init()
}

export function (self_recv: &LSym).leaf() -> boolean {
    return self_recv.attribute.leaf()
}

export function (self_recv: &LSym).local() -> boolean {
    return self_recv.attribute.local()
}

export function (self_recv: &LSym).make_typelink() -> boolean {
    return self_recv.attribute.make_typelink()
}

export function (self_recv: &LSym).need_ctxt() -> boolean {
    return self_recv.attribute.need_ctxt()
}

export function (self_recv: &LSym).no_frame() -> boolean {
    return self_recv.attribute.no_frame()
}

export function (self_recv: &LSym).no_split() -> boolean {
    return self_recv.attribute.no_split()
}

export function (self_recv: &LSym).on_list() -> boolean {
    return self_recv.attribute.on_list()
}

export function (self_recv: &LSym).reflect_method() -> boolean {
    return self_recv.attribute.reflect_method()
}

export function (self_recv: &LSym).set(flag: Attribute, value: boolean) {
    self_recv.attribute.set(flag, value)
}

export function (self_recv: &LSym).set_abi(abi: ABI) {
    self_recv.attribute.set_abi(abi)
}

export function (self_recv: &LSym).static() -> boolean {
    return self_recv.attribute.static()
}

export function (self_recv: &LSym).used_in_iface() -> boolean {
    return self_recv.attribute.used_in_iface()
}

export function (self_recv: &LSym).was_inlined() -> boolean {
    return self_recv.attribute.was_inlined()
}

export function (self_recv: &LSym).wrapper() -> boolean {
    return self_recv.attribute.wrapper()
}

function (self_recv: &LSym).load() -> Attribute {
    return self_recv.attribute.load()
}

// A FuncInfo contains extra fields for STEXT symbols.
export struct FuncInfo {
    export args: int32,
    export locals: int32,
    export func_id: abi::FuncID,
    export func_flag: abi::FuncFlag,
    export start_line: int32,
    export text: &Prog,
    export autot: {&LSym: struct {}},
    export pcln: Pcln,
    export inl_marks: [InlMark],
    spills: [RegSpill],
    dwarf_info_sym: &LSym,
    dwarf_loc_sym: &LSym,
    dwarf_ranges_sym: &LSym,
    dwarf_abs_fn_sym: &LSym,
    dwarf_debug_lines_sym: &LSym,
    export gc_args: &LSym,
    export gc_locals: &LSym,
    export stack_objects: &LSym,
    export open_coded_defer_info: &LSym,
    export arg_info: &LSym,
    export arg_live_info: &LSym,
    export wrap_info: &LSym,
    export jump_tables: [JumpTable],
    export func_info_sym: &LSym,
    export wasm_import: &WasmImport,
    export wasm_export: &WasmExport,
    seh_unwind_info_sym: &LSym,
}

// JumpTable represents a table used for implementing multi-way
// computed branching, used typically for implementing switches.
// Sym is the table itself, and Targets is a list of target
// instructions to go to for the computed branch index.
export struct JumpTable {
    export sym: &LSym,
    export targets: [&Prog],
}

// LSym.new_func_info allocates and returns a FuncInfo for LSym.
export function (mutable s: &LSym).new_func_info() -> &FuncInfo {
    if s.extra != nil {
        panic(fmt::sprintf("invalid use of LSym - NewFuncInfo with Extra of type %T", *s.extra))
    }
    let f = &FuncInfo {}
    s.extra = &any::zero()
    *s.extra = f
    return f
}

// LSym.func returns the *FuncInfo associated with s, or else nil.
export function (s: &LSym).func() -> &FuncInfo {
    if s.extra == nil {
        return nil
    }
    let (f, _) = try_as<&FuncInfo>(*s.extra)
    return f
}

export struct VarInfo {
    dwarf_info_sym: &LSym,
}

// LSym.new_var_info allocates and returns a VarInfo for LSym.
export function (mutable s: &LSym).new_var_info() -> &VarInfo {
    if s.extra != nil {
        panic(fmt::sprintf("invalid use of LSym - NewVarInfo with Extra of type %T", *s.extra))
    }
    let f = &VarInfo {}
    s.extra = &any::zero()
    *s.extra = f
    return f
}

// LSym.var_info returns the *VarInfo associated with s, or else nil.
export function (s: &LSym).var_info() -> &VarInfo {
    if s.extra == nil {
        return nil
    }
    let (f, _) = try_as<&VarInfo>(*s.extra)
    return f
}

// A FileInfo contains extra fields for SDATA symbols backed by files.
// (If LSym.Extra is a *FileInfo, LSym.P == nil.)
export struct FileInfo {
    export name: string,
    export size: int64,
}

// LSym.new_file_info allocates and returns a FileInfo for LSym.
export function (mutable s: &LSym).new_file_info() -> &FileInfo {
    if s.extra != nil {
        panic(fmt::sprintf("invalid use of LSym - NewFileInfo with Extra of type %T", *s.extra))
    }
    let f = &FileInfo {}
    s.extra = &any::zero()
    *s.extra = f
    return f
}

// LSym.file returns the *FileInfo associated with s, or else nil.
export function (s: &LSym).file() -> &FileInfo {
    if s.extra == nil {
        return nil
    }
    let (f, _) = try_as<&FileInfo>(*s.extra)
    return f
}

// A TypeInfo contains information for a symbol
// that contains a runtime._type.
export struct TypeInfo {
    export type: any,
}

export function (mutable s: &LSym).new_type_info() -> &TypeInfo {
    if s.extra != nil {
        panic(fmt::sprintf("invalid use of LSym - NewTypeInfo with Extra of type %T", *s.extra))
    }
    let t = &TypeInfo {}
    s.extra = &any::zero()
    *s.extra = t
    return t
}

// LSym.type_info returns the *TypeInfo associated with s, or else nil.
export function (s: &LSym).type_info() -> &TypeInfo {
    if s.extra == nil {
        return nil
    }
    let (t, _) = try_as<&TypeInfo>(*s.extra)
    return t
}

// An ItabInfo contains information for a symbol
// that contains a runtime.itab.
export struct ItabInfo {
    export type: any,
}

export function (mutable s: &LSym).new_itab_info() -> &ItabInfo {
    if s.extra != nil {
        panic(fmt::sprintf("invalid use of LSym - NewItabInfo with Extra of type %T", *s.extra))
    }
    let t = &ItabInfo {}
    s.extra = &any::zero()
    *s.extra = t
    return t
}

// LSym.itab_info returns the *ItabInfo associated with s, or else nil.
export function (s: &LSym).itab_info() -> &ItabInfo {
    if s.extra == nil {
        return nil
    }
    let (i, _) = try_as<&ItabInfo>(*s.extra)
    return i
}

// WasmImport represents a WebAssembly (WASM) imported function with
// parameters and results translated into WASM types based on the Go function
// declaration.
export struct WasmImport {
    export module: string,
    export name: string,
    export wasm_func_type: WasmFuncType,
    export aux_sym: &LSym,
}

export function (mutable wi: &WasmImport).create_aux_sym() {
    let mutable b = bytes::Buffer {}
    wi.write(&b)
    let p = b.bytes()
    wi.aux_sym = &LSym { type: objabi::SDATA, p: (nil as [byte]).extend(p), size: p.length() as int64 }
}

export function (mutable wi: &WasmImport).write(mutable w: &bytes::Buffer) {
    let b: [byte; 8] = ([byte; 8])::zero()
    let write_uint32 = function(x: uint32) {
        binary::little_endian.put_uint32(b[..], x)
        w.write(b[..<4])
    }
    let write_string = function(s: string) {
        write_uint32(s.length() as uint32)
        w.write_string(s)
    }
    write_string(wi.module)
    write_string(wi.name)
    wi.wasm_func_type.write(w)
}

export function (mutable wi: &WasmImport).read(mutable b: [byte]) {
    let read_uint32 = function() -> uint32 {
        let x = binary::little_endian.uint32(b)
        b = b[4..]
        return x
    }
    let read_string = function() -> string {
        let n = read_uint32()
        let s = b[..<n] as string
        b = b[n..]
        return s
    }
    wi.module = read_string()
    wi.name = read_string()
    wi.wasm_func_type.read(b)
}

// WasmFuncType represents a WebAssembly (WASM) function type with
// parameters and results translated into WASM types based on the Go function
// declaration.
export struct WasmFuncType {
    export params: [WasmField],
    export results: [WasmField],
}

export function (ft: &WasmFuncType).write(mutable w: &bytes::Buffer) {
    let b: [byte; 8] = ([byte; 8])::zero()
    let write_byte = function(x: byte) {
        w.write_byte(x)
    }
    let write_uint32 = function(x: uint32) {
        binary::little_endian.put_uint32(b[..], x)
        w.write(b[..<4])
    }
    let write_int64 = function(x: int64) {
        binary::little_endian.put_uint64(b[..], x as uint64)
        w.write(b[..])
    }
    write_uint32(ft.params.length() as uint32)
    for f in ft.params {
        write_byte(f.type as byte)
        write_int64(f.offset)
    }
    write_uint32(ft.results.length() as uint32)
    for f in ft.results {
        write_byte(f.type as byte)
        write_int64(f.offset)
    }
}

export function (mutable ft: &WasmFuncType).read(mutable b: [byte]) {
    let read_byte = function() -> byte {
        let x = b[0]
        b = b[1..]
        return x
    }
    let read_uint32 = function() -> uint32 {
        let x = binary::little_endian.uint32(b)
        b = b[4..]
        return x
    }
    let read_int64 = function() -> int64 {
        let x = binary::little_endian.uint64(b)
        b = b[8..]
        return x as int64
    }
    ft.params = ([WasmField])::with_length(read_uint32())
    for i in 0..<ft.params.length() {
        ft.params[i].type = read_byte() as WasmFieldType
        ft.params[i].offset = read_int64()
    }
    ft.results = ([WasmField])::with_length(read_uint32())
    for i in 0..<ft.results.length() {
        ft.results[i].type = read_byte() as WasmFieldType
        ft.results[i].offset = read_int64()
    }
}

// WasmExport represents a WebAssembly (WASM) exported function with
// parameters and results translated into WASM types based on the Go function
// declaration.
export struct WasmExport {
    export wasm_func_type: WasmFuncType,
    export wrapped_sym: &LSym,
    export aux_sym: &LSym,
}

export function (self_recv: &WasmExport).read(b: [byte]) {
    self_recv.wasm_func_type.read(b)
}

export function (self_recv: &WasmExport).write(w: &bytes::Buffer) {
    self_recv.wasm_func_type.write(w)
}

export function (mutable we: &WasmExport).create_aux_sym() {
    let mutable b = bytes::Buffer {}
    we.wasm_func_type.write(&b)
    let p = b.bytes()
    we.aux_sym = &LSym { type: objabi::SDATA, p: (nil as [byte]).extend(p), size: p.length() as int64 }
}

export struct WasmField {
    export type: WasmFieldType,
    export offset: int64,
}

export type WasmFieldType = byte

export const WASM_I32: WasmFieldType = 0

export const WASM_I64: WasmFieldType = 1

export const WASM_F32: WasmFieldType = 2

export const WASM_F64: WasmFieldType = 3

export const WASM_PTR: WasmFieldType = 4

export const WASM_V128: WasmFieldType = 5

// bool is not really a wasm type, but we allow it on wasmimport/wasmexport
// function parameters/results. 32-bit on Wasm side, 8-bit on Go side.
export const WASM_BOOL: WasmFieldType = 6

export struct InlMark {
    p: &Prog,
    id: int32,
}

// Mark p as the instruction to set as the pc when
// "unwinding" the inlining global frame id. Usually it should be
// instruction with a file:line at the callsite, and occur
// just before the body of the inlined function.
export function (mutable fi: &FuncInfo).add_inl_mark(p: &Prog, id: int32) {
    fi.inl_marks = fi.inl_marks.appending(InlMark { p: p, id: id })
}

// FuncInfo.add_spill appends a spill record to the list for FuncInfo fi
export function (mutable fi: &FuncInfo).add_spill(s: RegSpill) {
    fi.spills = fi.spills.appending(s)
}

// Record the type symbol for an auto variable so that the linker
// an emit DWARF type information for the type.
export function (mutable fi: &FuncInfo).record_auto_type(gotype: &LSym) {
    if fi.autot == nil {
        fi.autot = ({&LSym: struct {}})::new()
    }
    fi.autot[gotype] = struct {}
}

// ABI is the calling convention of a text symbol.
export type ABI = uint8

// ABI0 is the stable stack-based ABI. It's important that the
// value of this is "0": we can't distinguish between
// references to data and ABI0 text symbols in assembly code,
// and hence this doesn't distinguish between symbols without
// an ABI and text symbols with ABI0.
export const ABI0: ABI = 0

// ABI_INTERNAL is the internal ABI that may change between Go
// versions. All Go functions use the internal ABI and the
// compiler generates wrappers for calls to and from other
// ABIs.
export const ABI_INTERNAL: ABI = 1

export const ABI_COUNT: ABI = 2

// parse_abi converts from a string representation in 'abistr' to the
// corresponding ABI value. Second return value is TRUE if the
// abi string is recognized, FALSE otherwise.
export function parse_abi(abistr: string) -> (ABI, boolean) {
    when abistr is {
        "ABI0" => {
            return (ABI0, true)
        }
        "ABIInternal" => {
            return (ABI_INTERNAL, true)
        }
        _ => {
            return (ABI0, false)
        }
    }
}

// ABISet is a bit set of ABI values.
export type ABISet = uint8

// ABI_SET_CALLABLE is the set of all ABIs any function could
// potentially be called using.
export const ABI_SET_CALLABLE: ABISet = (1 << ABI0) | (1 << ABI_INTERNAL)

export function abi_set_of(abi: ABI) -> ABISet {
    return 1 << abi
}

export function (mutable a: &ABISet).set(abi: ABI, value: boolean) {
    if value {
        *a |= 1 << abi
    } else {
        *a &= ~(1 << abi)
    }
}

export function (a: &ABISet).get(abi: ABI) -> boolean {
    return (*a >> abi) & 1 != 0
}

export function (mutable a: ABISet).string() -> string {
    let mutable s = "{"
    {
        let mutable i = 0 as ABI
        while a != 0 {
            if a & (1 << i) != 0 {
                if s != "{" {
                    s += ","
                }
                s += i.string()
                a &= ~(1 << i)
            }
            i += 1
        }
    }
    return s + "}"
}

// Attribute is a set of symbol attributes.
export type Attribute = uint32

export const ATTR_DUPLICATE_OK: Attribute = 1

export const ATTR_C_FUNC: Attribute = 2

export const ATTR_NO_SPLIT: Attribute = 4

export const ATTR_LEAF: Attribute = 8

export const ATTR_WRAPPER: Attribute = 16

export const ATTR_NEED_CTXT: Attribute = 32

export const ATTR_NO_FRAME: Attribute = 64

export const ATTR_ON_LIST: Attribute = 128

export const ATTR_STATIC: Attribute = 256

// MakeTypelink means that the type should have an entry in the typelink table.
export const ATTR_MAKE_TYPELINK: Attribute = 512

// ReflectMethod means the function may call reflect.Type.Method or
// reflect.Type.MethodByName. Matching is imprecise (as reflect.Type
// can be used through a custom interface), so ReflectMethod may be
// set in some cases when the reflect package is not called.
// Used by the linker to determine what methods can be pruned.
export const ATTR_REFLECT_METHOD: Attribute = 1024

// Local means make the symbol local even when compiling Go code to reference Go
// symbols in other shared libraries, as in this mode symbols are global by
// default. "local" here means in the sense of the dynamic linker, i.e. not
// visible outside of the module (shared library or executable) that contains its
// definition. (When not compiling to support Go shared libraries, all symbols are
// local in this sense unless there is a cgo_export_* directive).
export const ATTR_LOCAL: Attribute = 2048

// For function symbols; indicates that the specified function was the
// target of an inline during compilation
export const ATTR_WAS_INLINED: Attribute = 4096

// Indexed indicates this symbol has been assigned with an index (when using the
// new object file format).
export const ATTR_INDEXED: Attribute = 8192

// Only applied on type descriptor symbols, UsedInIface indicates this type is
// converted to an interface.
// Used by the linker to determine what methods can be pruned.
export const ATTR_USED_IN_IFACE: Attribute = 16384

// ContentAddressable indicates this is a content-addressable symbol.
export const ATTR_CONTENT_ADDRESSABLE: Attribute = 32768

// ABI wrapper is set for compiler-generated text symbols that
// convert between ABI0 and ABIInternal calling conventions.
export const ATTR_ABI_WRAPPER: Attribute = 65536

// IsPcdata indicates this is a pcdata symbol.
export const ATTR_PCDATA: Attribute = 131072

// PkgInit indicates this is a compiler-generated package init func.
export const ATTR_PKG_INIT: Attribute = 262144

// Linkname indicates this is a go:linkname'd symbol.
export const ATTR_LINKNAME: Attribute = 524288

// LinknameStd indicates this is a go:linknamestd'd symbol.
export const ATTR_LINKNAME_STD: Attribute = 1048576

// ATTR_ABI_BASE is the value at which the ABI is encoded in
// Attribute. This must be last; all bits after this are
// assumed to be an ABI value.
// MUST BE LAST since all bits above this comprise the ABI.
const ATTR_ABI_BASE: Attribute = 2097152

function (a: &Attribute).load() -> Attribute {
    return atomic::load_uint32(a as &uint32) as Attribute
}

export function (mutable a: &Attribute).duplicate_ok() -> boolean {
    return a.load() & ATTR_DUPLICATE_OK != 0
}

export function (mutable a: &Attribute).make_typelink() -> boolean {
    return a.load() & ATTR_MAKE_TYPELINK != 0
}

export function (mutable a: &Attribute).c_func() -> boolean {
    return a.load() & ATTR_C_FUNC != 0
}

export function (mutable a: &Attribute).no_split() -> boolean {
    return a.load() & ATTR_NO_SPLIT != 0
}

export function (mutable a: &Attribute).leaf() -> boolean {
    return a.load() & ATTR_LEAF != 0
}

export function (mutable a: &Attribute).on_list() -> boolean {
    return a.load() & ATTR_ON_LIST != 0
}

export function (mutable a: &Attribute).reflect_method() -> boolean {
    return a.load() & ATTR_REFLECT_METHOD != 0
}

export function (mutable a: &Attribute).local() -> boolean {
    return a.load() & ATTR_LOCAL != 0
}

export function (mutable a: &Attribute).wrapper() -> boolean {
    return a.load() & ATTR_WRAPPER != 0
}

export function (mutable a: &Attribute).need_ctxt() -> boolean {
    return a.load() & ATTR_NEED_CTXT != 0
}

export function (mutable a: &Attribute).no_frame() -> boolean {
    return a.load() & ATTR_NO_FRAME != 0
}

export function (mutable a: &Attribute).static() -> boolean {
    return a.load() & ATTR_STATIC != 0
}

export function (mutable a: &Attribute).was_inlined() -> boolean {
    return a.load() & ATTR_WAS_INLINED != 0
}

export function (mutable a: &Attribute).indexed() -> boolean {
    return a.load() & ATTR_INDEXED != 0
}

export function (mutable a: &Attribute).used_in_iface() -> boolean {
    return a.load() & ATTR_USED_IN_IFACE != 0
}

export function (mutable a: &Attribute).content_addressable() -> boolean {
    return a.load() & ATTR_CONTENT_ADDRESSABLE != 0
}

export function (mutable a: &Attribute).abi_wrapper() -> boolean {
    return a.load() & ATTR_ABI_WRAPPER != 0
}

export function (mutable a: &Attribute).is_pcdata() -> boolean {
    return a.load() & ATTR_PCDATA != 0
}

export function (mutable a: &Attribute).is_pkg_init() -> boolean {
    return a.load() & ATTR_PKG_INIT != 0
}

export function (mutable a: &Attribute).is_linkname() -> boolean {
    return a.load() & ATTR_LINKNAME != 0
}

export function (mutable a: &Attribute).is_linkname_std() -> boolean {
    return a.load() & ATTR_LINKNAME_STD != 0
}

export function (mutable a: &Attribute).set(flag: Attribute, value: boolean) {
    loop {
        let v0 = a.load()
        let mutable v = v0
        if value {
            v |= flag
        } else {
            v &= ~flag
        }
        if atomic::compare_and_swap_uint32(a as &uint32, v0 as uint32, v as uint32) {
            break
        }
    }
}

export function (mutable a: &Attribute).abi() -> ABI {
    return (a.load() / ATTR_ABI_BASE) as ABI
}

export function (mutable a: &Attribute).set_abi(abi: ABI) {
    const MASK = 1
    loop {
        let v0 = a.load()
        let v = (v0 & ~((MASK * ATTR_ABI_BASE) as Attribute)) | ((abi as Attribute) * ATTR_ABI_BASE)
        if atomic::compare_and_swap_uint32(a as &uint32, v0 as uint32, v as uint32) {
            break
        }
    }
}

let text_attr_strings: [struct { bit: Attribute, s: string }; 19] = [
    struct { bit: Attribute, s: string } { bit: ATTR_DUPLICATE_OK, s: "DUPOK" },
    struct { bit: Attribute, s: string } { bit: ATTR_MAKE_TYPELINK, s: "" },
    struct { bit: Attribute, s: string } { bit: ATTR_C_FUNC, s: "CFUNC" },
    struct { bit: Attribute, s: string } { bit: ATTR_NO_SPLIT, s: "NOSPLIT" },
    struct { bit: Attribute, s: string } { bit: ATTR_LEAF, s: "LEAF" },
    struct { bit: Attribute, s: string } { bit: ATTR_ON_LIST, s: "" },
    struct { bit: Attribute, s: string } { bit: ATTR_REFLECT_METHOD, s: "REFLECTMETHOD" },
    struct { bit: Attribute, s: string } { bit: ATTR_LOCAL, s: "LOCAL" },
    struct { bit: Attribute, s: string } { bit: ATTR_WRAPPER, s: "WRAPPER" },
    struct { bit: Attribute, s: string } { bit: ATTR_NEED_CTXT, s: "NEEDCTXT" },
    struct { bit: Attribute, s: string } { bit: ATTR_NO_FRAME, s: "NOFRAME" },
    struct { bit: Attribute, s: string } { bit: ATTR_STATIC, s: "STATIC" },
    struct { bit: Attribute, s: string } { bit: ATTR_WAS_INLINED, s: "" },
    struct { bit: Attribute, s: string } { bit: ATTR_INDEXED, s: "" },
    struct { bit: Attribute, s: string } { bit: ATTR_CONTENT_ADDRESSABLE, s: "" },
    struct { bit: Attribute, s: string } { bit: ATTR_ABI_WRAPPER, s: "ABIWRAPPER" },
    struct { bit: Attribute, s: string } { bit: ATTR_PKG_INIT, s: "PKGINIT" },
    struct { bit: Attribute, s: string } { bit: ATTR_LINKNAME, s: "LINKNAME" },
    struct { bit: Attribute, s: string } { bit: ATTR_LINKNAME_STD, s: "LINKNAMESTD" }
]

// Attribute.string formats a for printing in as part of a TEXT prog.
export function (mutable a: Attribute).string() -> string {
    let mutable s: string = ""
    for x in text_attr_strings {
        if a & x.bit != 0 {
            if x.s != "" {
                s += x.s + "|"
            }
            a &= ~x.bit
        }
    }
    when a.abi() is {
        ABI0 => {
        }
        ABI_INTERNAL => {
            s += "ABIInternal|"
            a.set_abi(0)
        }
    }
    if a != 0 {
        s += fmt::sprintf("UnknownAttribute(%d)|", a)
    }
    if s.length() > 0 {
        s = s[..<s.length() - 1]
    }
    return s
}

// LSym.text_attr_string formats the symbol attributes for printing in as part of a TEXT prog.
export function (mutable s: &LSym).text_attr_string() -> string {
    let mutable attr = s.attribute.string()
    if s.func().func_flag & abi::FUNC_FLAG_TOP_FRAME != 0 {
        if attr != "" {
            attr += "|"
        }
        attr += "TOPFRAME"
    }
    return attr
}

export function (s: &LSym).string() -> string {
    return s.name
}

// LSym.is_go_type reports whether s is a Go type descriptor symbol, based on its name.
// Other kinds of symbol share the "type:" prefix, in particular the closures
// for the generated equality and hash functions, type:.eqfunc.* and
// type:.hashfunc.*. Those are not type descriptors; what tells them apart is
// the "." that follows the prefix.
export function (s: &LSym).is_go_type() -> boolean {
    const PREFIX = "type:"
    return s.name.length() > PREFIX.length() and strings::has_prefix(s.name, PREFIX) and s.name[PREFIX.length()] != '.'
}

// The compiler needs *LSym to be assignable to cmd/compile/internal/ssa.Sym.
export function (&LSym).can_be_an_ssa_sym() {
}

export function (&LSym).can_be_an_ssa_aux() {
}

export struct Pcln {
    export pcsp: &LSym,
    export pcfile: &LSym,
    export pcline: &LSym,
    export pcinline: &LSym,
    export pcdata: [&LSym],
    export funcdata: [&LSym],
    export used_files: {goobj::CUFileIndex: struct {}},
    export inl_tree: InlTree,
}

export struct Reloc {
    export off: int32,
    export siz: uint8,
    export type: objabi::RelocType,
    export add: int64,
    export sym: &LSym,
}

export struct Auto {
    export asym: &LSym,
    export aoffset: int32,
    export name: AddrName,
    export gotype: &LSym,
}

// RegSpill provides spill/fill information for a register-resident argument
// to a function.  These need spilling/filling in the safepoint/stackgrowth case.
// At the time of fill/spill, the offset must be adjusted by the architecture-dependent
// adjustment to hardware SP that occurs in a call instruction.  E.g., for AMD64,
// at Offset+8 because the return address was pushed.
export struct RegSpill {
    export addr: Addr,
    export reg: int16,
    export reg2: int16,
    export spill: As,
    export unspill: As,
}

// A Func represents a Go function. If non-nil, it must be a *ir.Func.
export interface Func {
    function pos() -> src::XPos
}

// Link holds the context for writing object code from a compiler
// to be linker input or for reading that input into the linker.
export struct Link {
    export headtype: objabi::HeadType,
    export arch: &LinkArch,
    export compress_instructions: boolean,
    export debugasm: integer,
    export debugvlog: boolean,
    export debugpcln: string,
    export flag_shared: boolean,
    export flag_dynlink: boolean,
    export flag_linkshared: boolean,
    export flag_optimize: boolean,
    export flag_locationlists: boolean,
    export flag_no_ref_name: boolean,
    export retpoline: boolean,
    export flag_maymorestack: string,
    export bso: &bufio::Writer,
    export pathname: string,
    export pkgpath: string,
    hashmu: sync::Mutex,
    hash: sync::Map,
    funchash: sync::Map,
    statichash: {string: &LSym},
    export pos_table: src::PosTable,
    export inl_tree: InlTree,
    export dw_fixups: &DwarfFixupTable,
    export dw_text_count: integer,
    export imports: [goobj::ImportedPkg],
    export diag_func: (string, [any]) -> unit,
    export diag_flush: () -> unit,
    export debug_info: (&Link, &LSym, &LSym, Func) -> ([dwarf::Scope], dwarf::InlCalls),
    export gen_abstract_func: (&LSym) -> unit,
    export errors: integer,
    export in_parallel: boolean,
    export use_bas_entries: boolean,
    export is_asm: boolean,
    export std: boolean,
    export text: [&LSym],
    export data: [&LSym],
    const_syms: [&LSym],
    export seh_syms: [&LSym],
    pkg_idx: {string: int32},
    defs: [&LSym],
    hashed64defs: [&LSym],
    hasheddefs: [&LSym],
    nonpkgdefs: [&LSym],
    nonpkgrefs: [&LSym],
    export fingerprint: goobj::FingerprintType,
}

// SymOnce is a "marker" value for our sync.Maps. We insert it on lookup and
// use the atomic value to check whether initialization has been completed.
struct SymOnce {
    sym: LSym,
    inited: atomic::Bool,
}

// Assert to vet's printf checker that Link.DiagFunc is a printf-like.
function _(mutable ctxt: &Link) {
    ctxt.diag_func = function(format: string, args: [any]...) {
        _ = fmt::sprintf(format, args...)
    }
}

export function (mutable ctxt: &Link).diag(format: string, args: [any]...) {
    ctxt.errors += 1
    ctxt.diag_func(format, args...)
}

export function (mutable ctxt: &Link).logf(format: string, args: [any]...) {
    fmt::fprintf(ctxt.bso, format, args...)
    ctxt.bso.flush()
}

// FuncInfo.spill_register_args emits the code to spill register args into whatever
// locations the spill records specify.
export function (fi: &FuncInfo).spill_register_args(mutable last: &Prog, pa: ProgAlloc) -> &Prog {
    for ra in fi.spills {
        let mutable spill = appendp(last, pa)
        spill.as = ra.spill
        spill.from.type = TYPE_REG
        spill.from.reg = ra.reg
        if ra.reg2 != 0 {
            spill.from.type = TYPE_REGREG
            spill.from.offset = ra.reg2 as int64
        }
        spill.to = ra.addr
        last = spill
    }
    return last
}

// FuncInfo.unspill_register_args emits the code to restore register args from whatever
// locations the spill records specify.
export function (fi: &FuncInfo).unspill_register_args(mutable last: &Prog, pa: ProgAlloc) -> &Prog {
    for ra in fi.spills {
        let mutable unspill = appendp(last, pa)
        unspill.as = ra.unspill
        unspill.from = ra.addr
        unspill.to.type = TYPE_REG
        unspill.to.reg = ra.reg
        if ra.reg2 != 0 {
            unspill.to.type = TYPE_REGREG
            unspill.to.offset = ra.reg2 as int64
        }
        last = unspill
    }
    return last
}

// LinkArch is the definition of a single architecture.
export struct LinkArch {
    export arch: &sys::Arch,
    export init: (&Link) -> unit,
    export error_check: (&Link, &LSym) -> unit,
    export preprocess: (&Link, &LSym, ProgAlloc) -> unit,
    export assemble: (&Link, &LSym, ProgAlloc) -> unit,
    export progedit: (&Link, &Prog, ProgAlloc) -> unit,
    export seh: (&Link, &LSym) -> &LSym,
    export unary_dst: {As: boolean},
    export dwarf_registers: {int16: int16},
}

export function (self_recv: LinkArch).in_family(xs: sys::ArchFamily...) -> boolean {
    return self_recv.arch.in_family(xs...)
}
