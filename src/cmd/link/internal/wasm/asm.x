// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/link/internal/wasm/asm.x
module wasm

import bytes
import cmd.internal.obj
import cmd.internal.obj.wasm
import cmd.internal.objabi
import cmd.link.internal.ld
import cmd.link.internal.loader
import cmd.link.internal.sym
import fmt
import internal.abi
import internal.buildcfg
import io
import regexp

export const I32 = 0x7F

export const I64 = 0x7E

export const F32 = 0x7D

export const F64 = 0x7C

export const V128 = 0x7B

const SECTION_CUSTOM = 0

const SECTION_TYPE = 1

const SECTION_IMPORT = 2

const SECTION_FUNCTION = 3

const SECTION_TABLE = 4

const SECTION_MEMORY = 5

const SECTION_GLOBAL = 6

const SECTION_EXPORT = 7

const SECTION_START = 8

const SECTION_ELEMENT = 9

const SECTION_CODE = 10

const SECTION_DATA = 11

// FUNC_VALUE_OFFSET is the offset between the PC_F value of a function and the index of the function in WebAssembly
const FUNC_VALUE_OFFSET = 0x1000

function gentext(ctxt: &ld::Link, ldr: &loader::Loader) {
}

struct WasmFunc {
    export module: string,
    export name: string,
    export type: uint32,
    export code: [byte],
}

struct WasmFuncType {
    export params: [byte],
    export results: [byte],
}

function read_wasm_import(mutable ldr: &loader::Loader, s: loader::Sym) -> obj::WasmImport {
    let mutable wi = obj::WasmImport {}
    wi.read(ldr.data(s))
    return wi
}

let wasm_func_types: {string: &WasmFuncType} = {
    "_rt0_wasm_js": &WasmFuncType { params: ([byte])::with_length(0) },
    "_rt0_wasm_wasip1": &WasmFuncType { params: ([byte])::with_length(0) },
    "_rt0_wasm_wasip1_lib": &WasmFuncType { params: ([byte])::with_length(0) },
    "wasm_export__start": &WasmFuncType {},
    "wasm_export_run": &WasmFuncType { params: [I32, I32] },
    "wasm_export_resume": &WasmFuncType { params: ([byte])::with_length(0) },
    "wasm_export_getsp": &WasmFuncType { results: [I32] },
    "wasm_pc_f_loop": &WasmFuncType { params: ([byte])::with_length(0) },
    "wasm_pc_f_loop_export": &WasmFuncType { params: [I32] },
    "runtime.wasmDiv": &WasmFuncType { params: [I64, I64], results: [I64] },
    "runtime.wasmTruncS": &WasmFuncType { params: [F64], results: [I64] },
    "runtime.wasmTruncU": &WasmFuncType { params: [F64], results: [I64] },
    "gcWriteBarrier": &WasmFuncType { params: [I64], results: [I64] },
    "runtime.gcWriteBarrier1": &WasmFuncType { results: [I64] },
    "runtime.gcWriteBarrier2": &WasmFuncType { results: [I64] },
    "runtime.gcWriteBarrier3": &WasmFuncType { results: [I64] },
    "runtime.gcWriteBarrier4": &WasmFuncType { results: [I64] },
    "runtime.gcWriteBarrier5": &WasmFuncType { results: [I64] },
    "runtime.gcWriteBarrier6": &WasmFuncType { results: [I64] },
    "runtime.gcWriteBarrier7": &WasmFuncType { results: [I64] },
    "runtime.gcWriteBarrier8": &WasmFuncType { results: [I64] },
    "runtime.notInitialized": &WasmFuncType {},
    "cmpbody": &WasmFuncType { params: [I64, I64, I64, I64], results: [I64] },
    "memeqbody": &WasmFuncType { params: [I64, I64, I64], results: [I64] },
    "memcmp": &WasmFuncType { params: [I32, I32, I32], results: [I32] },
    "memchr": &WasmFuncType { params: [I32, I32, I32], results: [I32] },
}

function assign_address(mutable ldr: &loader::Loader, sect: &sym::Section, n: integer, s: loader::Sym, mutable va: uint64, is_tramp: boolean) -> (&sym::Section, integer, uint64) {
    ldr.set_sym_sect(s, sect)
    ldr.set_sym_value(s, ((FUNC_VALUE_OFFSET + va / abi::MINFUNC) as int64) << 16)
    va += abi::MINFUNC as uint64
    return (sect, n, va)
}

struct WasmDataSect {
    sect: &sym::Section,
    data: [byte],
}

let mutable data_sects: [WasmDataSect]

function asmb(ctxt: &ld::Link, mutable ldr: &loader::Loader) {
    let sections: [&sym::Section] = [
        ldr.sym_sect(ldr.lookup("runtime.rodata", 0)),
        ldr.sym_sect(ldr.lookup("runtime.types", 0)), ldr.sym_sect(ldr.lookup("go:funcdesc", 0)),
        ldr.sym_sect(ldr.lookup("runtime.firstmoduledata", 0)),
        ldr.sym_sect(ldr.lookup("runtime.pclntab", 0)),
        ldr.sym_sect(ldr.lookup("runtime.noptrdata", 0)),
        ldr.sym_sect(ldr.lookup("runtime.data", 0))
    ]
    data_sects = ([WasmDataSect])::with_length(sections.length())
    for (i, sect) in sections {
        let data = ld::datblk_bytes(ctxt, sect.vaddr as int64, sect.length as int64)
        data_sects[i] = WasmDataSect { sect: sect, data: data }
    }
}

// asmb writes the final WebAssembly module binary.
// Spec: https://webassembly.github.io/spec/core/binary/modules.html
function asmb2(mutable ctxt: &ld::Link, mutable ldr: &loader::Loader) {
    let mutable types: [&WasmFuncType] = [&WasmFuncType { params: [I32], results: [I32] }]
    let mutable host_imports: [&WasmFunc] = nil
    let mutable host_import_map = ({loader::Sym: int64})::new()
    for fn in ctxt.textp {
        let mutable relocs = ldr.relocs(fn)
        {
            let mutable ri = 0
            while ri < relocs.count() {
                let r = relocs.at(ri)
                if r.type() == objabi::R_WASMIMPORT {
                    {
                        let wsym = ldr.wasm_import_sym(fn)
                        if wsym != 0 {
                            let wi = read_wasm_import(ldr, wsym)
                            host_import_map[fn] = host_imports.length() as int64
                            host_imports = host_imports.appending(&WasmFunc { module: wi.module, name: wi.name, type: lookup_type(&WasmFuncType { params: fields_to_types(wi.wasm_func_type.params), results: fields_to_types(wi.wasm_func_type.results) }, &types) })
                        } else {
                            panic(fmt::sprintf("missing wasm symbol for %s", ldr.sym_name(r.sym())))
                        }
                    }
                }
                ri += 1
            }
        }
    }
    let mutable buildid: [byte] = nil
    let mutable fns = ([&WasmFunc])::with_length(ctxt.textp.length())
    for (i, fn) in ctxt.textp {
        let mutable wfn = &bytes::Buffer {}
        if ldr.sym_name(fn) == "go:buildid" {
            write_uleb128(wfn, 0)
            write_i32_const(wfn, 0)
            wfn.write_byte(0x0b)
            buildid = ldr.data(fn)
        } else {
            let mutable relocs = ldr.relocs(fn)
            let p = ldr.data(fn)
            let mutable off = 0 as int32
            {
                let mutable ri = 0
                while ri < relocs.count() {
                    let mutable r = relocs.at(ri)
                    if r.reloc.siz() == 0 {
                        ri += 1
                        continue
                    }
                    wfn.write(p[off..<r.reloc.off()])
                    off = r.reloc.off()
                    let rs = r.sym()
                    when r.type() is {
                        objabi::R_ADDR => {
                            write_sleb128(wfn, ldr.sym_value(rs) + r.reloc.add())
                        }
                        objabi::R_CALL => {
                            write_sleb128(wfn, (host_imports.length() as int64) + (ldr.sym_value(rs) >> 16) - FUNC_VALUE_OFFSET)
                        }
                        objabi::R_WASMIMPORT => {
                            write_sleb128(wfn, host_import_map[rs])
                        }
                        _ => {
                            ldr.errorf(fn, "bad reloc type %d (%s)", r.type(), sym::reloc_name(ctxt.target.arch, r.type()))
                            ri += 1
                            continue
                        }
                    }
                    ri += 1
                }
            }
            wfn.write(p[off..])
        }
        let mutable typ = 0 as uint32
        {
            let (sig, ok) = wasm_func_types[ldr.sym_name(fn)]
            if ok {
                typ = lookup_type(sig, &types)
            }
        }
        {
            let s = ldr.wasm_type_sym(fn)
            if s != 0 {
                let mutable o = obj::WasmFuncType {}
                o.read(ldr.data(s))
                let t = &WasmFuncType { params: fields_to_types(o.params), results: fields_to_types(o.results) }
                typ = lookup_type(t, &types)
            }
        }
        let name = name_regexp.replace_all_string(ldr.sym_name(fn), "_")
        fns[i] = &WasmFunc { name: name, type: typ, code: wfn.bytes() }
    }
    ctxt.out.write([0x00, 0x61, 0x73, 0x6d])
    ctxt.out.write([0x01, 0x00, 0x00, 0x00])
    if buildid.length() != 0 {
        write_build_id(ctxt, buildid)
    }
    write_type_sec(ctxt, types)
    write_import_sec(ctxt, host_imports)
    write_function_sec(ctxt, fns)
    write_table_sec(ctxt, fns)
    write_memory_sec(ctxt, ldr)
    write_global_sec(ctxt)
    write_export_sec(ctxt, ldr, host_imports.length())
    write_element_sec(ctxt, host_imports.length() as uint64, fns.length() as uint64)
    write_code_sec(ctxt, fns)
    write_data_sec(ctxt)
    write_producer_sec(ctxt)
    if not (*ld::flag_s) {
        write_name_sec(ctxt, host_imports.length(), fns)
    }
}

function lookup_type(sig: &WasmFuncType, mutable types: &[&WasmFuncType]) -> uint32 {
    for (i, t) in *types {
        if bytes::equal(sig.params, t.params) and bytes::equal(sig.results, t.results) {
            return i as uint32
        }
    }
    *types = (*types).appending(sig)
    return ((*types).length() - 1) as uint32
}

function write_sec_header(mutable ctxt: &ld::Link, id: uint8) -> int64 {
    ctxt.out.write_byte(id)
    let size_offset = ctxt.out.offset()
    ctxt.out.write(([byte])::with_length(5))
    return size_offset
}

function write_sec_size(mutable ctxt: &ld::Link, size_offset: int64) {
    let end_offset = ctxt.out.offset()
    ctxt.out.seek_set(size_offset)
    write_uleb128_fixed_length(ctxt.out, (end_offset - size_offset - 5) as uint64, 5)
    ctxt.out.seek_set(end_offset)
}

function write_build_id(mutable ctxt: &ld::Link, buildid: [byte]) {
    let size_offset = write_sec_header(ctxt, SECTION_CUSTOM)
    write_name(ctxt.out, "go:buildid")
    ctxt.out.write(buildid)
    write_sec_size(ctxt, size_offset)
}

// write_type_sec writes the section that declares all function types
// so they can be referenced by index.
function write_type_sec(mutable ctxt: &ld::Link, types: [&WasmFuncType]) {
    let size_offset = write_sec_header(ctxt, SECTION_TYPE)
    write_uleb128(ctxt.out, types.length() as uint64)
    for t in types {
        ctxt.out.write_byte(0x60)
        write_uleb128(ctxt.out, t.params.length() as uint64)
        for v in t.params {
            ctxt.out.write_byte(v)
        }
        write_uleb128(ctxt.out, t.results.length() as uint64)
        for v in t.results {
            ctxt.out.write_byte(v)
        }
    }
    write_sec_size(ctxt, size_offset)
}

// write_import_sec writes the section that lists the functions that get
// imported from the WebAssembly host, usually JavaScript.
function write_import_sec(mutable ctxt: &ld::Link, host_imports: [&WasmFunc]) {
    let size_offset = write_sec_header(ctxt, SECTION_IMPORT)
    write_uleb128(ctxt.out, host_imports.length() as uint64)
    for fn in host_imports {
        if fn.module != "" {
            write_name(ctxt.out, fn.module)
        } else {
            write_name(ctxt.out, wasm::GOJS_MODULE)
        }
        write_name(ctxt.out, fn.name)
        ctxt.out.write_byte(0x00)
        write_uleb128(ctxt.out, fn.type as uint64)
    }
    write_sec_size(ctxt, size_offset)
}

// write_function_sec writes the section that declares the types of functions.
// The bodies of these functions will later be provided in the "code" section.
function write_function_sec(ctxt: &ld::Link, fns: [&WasmFunc]) {
    let size_offset = write_sec_header(ctxt, SECTION_FUNCTION)
    write_uleb128(ctxt.out, fns.length() as uint64)
    for fn in fns {
        write_uleb128(ctxt.out, fn.type as uint64)
    }
    write_sec_size(ctxt, size_offset)
}

// write_table_sec writes the section that declares tables. Currently there is only a single table
// that is used by the CallIndirect operation to dynamically call any function.
// The contents of the table get initialized by the "element" section.
function write_table_sec(mutable ctxt: &ld::Link, fns: [&WasmFunc]) {
    let size_offset = write_sec_header(ctxt, SECTION_TABLE)
    let num_elements = (FUNC_VALUE_OFFSET + fns.length()) as uint64
    write_uleb128(ctxt.out, 1)
    ctxt.out.write_byte(0x70)
    ctxt.out.write_byte(0x00)
    write_uleb128(ctxt.out, num_elements)
    write_sec_size(ctxt, size_offset)
}

// write_memory_sec writes the section that declares linear memories. Currently one linear memory is being used.
// Linear memory always starts at address zero. More memory can be requested with the GrowMemory instruction.
function write_memory_sec(mutable ctxt: &ld::Link, mutable ldr: &loader::Loader) {
    let size_offset = write_sec_header(ctxt, SECTION_MEMORY)
    let data_end = ldr.sym_value(ldr.lookup("runtime.end", 0)) as uint64
    let initial_size = data_end + (1 << 20)
    const WASM_PAGE_SIZE = 64 << 10
    write_uleb128(ctxt.out, 1)
    ctxt.out.write_byte(0x00)
    write_uleb128(ctxt.out, initial_size / WASM_PAGE_SIZE)
    write_sec_size(ctxt, size_offset)
}

// write_global_sec writes the section that declares global variables.
function write_global_sec(mutable ctxt: &ld::Link) {
    let size_offset = write_sec_header(ctxt, SECTION_GLOBAL)
    let global_regs: [byte] = [I32, I64, I64, I64, I64, I64, I64, I32]
    write_uleb128(ctxt.out, global_regs.length() as uint64)
    for typ in global_regs {
        ctxt.out.write_byte(typ)
        ctxt.out.write_byte(0x01)
        when typ is {
            I32 => {
                write_i32_const(ctxt.out, 0)
            }
            I64 => {
                write_i64_const(ctxt.out, 0)
            }
        }
        ctxt.out.write_byte(0x0b)
    }
    write_sec_size(ctxt, size_offset)
}

// write_export_sec writes the section that declares exports.
// Exports can be accessed by the WebAssembly host, usually JavaScript.
// The wasm_export_* functions and the linear memory get exported.
function write_export_sec(mutable ctxt: &ld::Link, mutable ldr: &loader::Loader, len_host_imports: integer) {
    let size_offset = write_sec_header(ctxt, SECTION_EXPORT)
    when buildcfg::goos is {
        "wasip1" => {
            write_uleb128(ctxt.out, (2 + ldr.wasm_exports.length()) as uint64)
            let mutable entry: string = ""
            let mutable entry_exp_name: string = ""
            when ctxt.target.build_mode is {
                ld::BUILD_MODE_EXE => {
                    entry = "_rt0_wasm_wasip1"
                    entry_exp_name = "_start"
                }
                ld::BUILD_MODE_C_SHARED => {
                    entry = "_rt0_wasm_wasip1_lib"
                    entry_exp_name = "_initialize"
                }
            }
            let s = ldr.lookup(entry, 0)
            if s == 0 {
                ld::errorf("export symbol %s not defined", entry)
            }
            let idx = (len_host_imports as uint32) + ((ldr.sym_value(s) >> 16) as uint32) - FUNC_VALUE_OFFSET
            write_name(ctxt.out, entry_exp_name)
            ctxt.out.write_byte(0x00)
            write_uleb128(ctxt.out, idx as uint64)
            for s in ldr.wasm_exports {
                let idx = (len_host_imports as uint32) + ((ldr.sym_value(s) >> 16) as uint32) - FUNC_VALUE_OFFSET
                write_name(ctxt.out, ldr.sym_name(s))
                ctxt.out.write_byte(0x00)
                write_uleb128(ctxt.out, idx as uint64)
            }
            write_name(ctxt.out, "memory")
            ctxt.out.write_byte(0x02)
            write_uleb128(ctxt.out, 0)
        }
        "js" => {
            write_uleb128(ctxt.out, (4 + ldr.wasm_exports.length()) as uint64)
            for name in (([string]) { "run", "resume", "getsp" }) {
                let s = ldr.lookup("wasm_export_" + name, 0)
                if s == 0 {
                    ld::errorf("export symbol %s not defined", "wasm_export_" + name)
                }
                let idx = (len_host_imports as uint32) + ((ldr.sym_value(s) >> 16) as uint32) - FUNC_VALUE_OFFSET
                write_name(ctxt.out, name)
                ctxt.out.write_byte(0x00)
                write_uleb128(ctxt.out, idx as uint64)
            }
            for s in ldr.wasm_exports {
                let idx = (len_host_imports as uint32) + ((ldr.sym_value(s) >> 16) as uint32) - FUNC_VALUE_OFFSET
                write_name(ctxt.out, ldr.sym_name(s))
                ctxt.out.write_byte(0x00)
                write_uleb128(ctxt.out, idx as uint64)
            }
            write_name(ctxt.out, "mem")
            ctxt.out.write_byte(0x02)
            write_uleb128(ctxt.out, 0)
        }
        _ => {
            ld::exitf("internal error: writeExportSec: unrecognized GOOS %s", buildcfg::goos)
        }
    }
    write_sec_size(ctxt, size_offset)
}

// write_element_sec writes the section that initializes the tables declared by the "table" section.
// The table for CallIndirect gets initialized in a very simple way so that each table index (PC_F value)
// maps linearly to the function index (numImports + PC_F).
function write_element_sec(mutable ctxt: &ld::Link, num_imports: uint64, num_fns: uint64) {
    let size_offset = write_sec_header(ctxt, SECTION_ELEMENT)
    write_uleb128(ctxt.out, 1)
    write_uleb128(ctxt.out, 0)
    write_i32_const(ctxt.out, FUNC_VALUE_OFFSET)
    ctxt.out.write_byte(0x0b)
    write_uleb128(ctxt.out, num_fns)
    {
        let mutable i = 0 as uint64
        while i < num_fns {
            write_uleb128(ctxt.out, num_imports + i)
            i += 1
        }
    }
    write_sec_size(ctxt, size_offset)
}

// write_code_sec writes the section that provides the function bodies for the functions
// declared by the "func" section.
function write_code_sec(mutable ctxt: &ld::Link, fns: [&WasmFunc]) {
    let size_offset = write_sec_header(ctxt, SECTION_CODE)
    write_uleb128(ctxt.out, fns.length() as uint64)
    for fn in fns {
        write_uleb128(ctxt.out, fn.code.length() as uint64)
        ctxt.out.write(fn.code)
    }
    write_sec_size(ctxt, size_offset)
}

// write_data_sec writes the section that provides data that will be used to initialize the linear memory.
function write_data_sec(mutable ctxt: &ld::Link) {
    let size_offset = write_sec_header(ctxt, SECTION_DATA)
    struct DataSegment {
        offset: int32,
        data: [byte],
    }
    // Omit blocks of zeroes and instead emit data segments with offsets skipping the zeroes.
    // This reduces the size of the WebAssembly binary. We use 8 bytes as an estimate for the
    // overhead of adding a new segment (same as wasm-opt's memory-packing optimization uses).
    const SEGMENT_OVERHEAD = 8
    // Generate at most this many segments. A higher number of segments gets rejected by some WebAssembly runtimes.
    const MAX_NUM_SEGMENTS = 100000
    let mutable segments: [&DataSegment] = nil
    for (sec_index, ds) in data_sects {
        let mutable data = ds.data
        let mutable offset = ds.sect.vaddr as int32
        while data.length() > 0 and data[0] == 0 {
            data = data[1..]
            offset += 1
        }
        while data.length() > 0 {
            let data_len = data.length() as int32
            let mutable segment_end: int32 = 0
            let mutable zero_end: int32 = 0
            if segments.length() + (data_sects.length() - sec_index) == MAX_NUM_SEGMENTS {
                segment_end = data_len
                zero_end = data_len
            } else {
                loop {
                    while segment_end < data_len and data[segment_end] != 0 {
                        segment_end += 1
                    }
                    zero_end = segment_end
                    while zero_end < data_len and data[zero_end] == 0 {
                        zero_end += 1
                    }
                    if zero_end - segment_end >= SEGMENT_OVERHEAD or zero_end == data_len {
                        break
                    }
                    segment_end = zero_end
                }
            }
            segments = segments.appending(&DataSegment { offset: offset, data: data[..<segment_end] })
            data = data[zero_end..]
            offset += zero_end
        }
    }
    write_uleb128(ctxt.out, segments.length() as uint64)
    for seg in segments {
        write_uleb128(ctxt.out, 0)
        write_i32_const(ctxt.out, seg.offset)
        ctxt.out.write_byte(0x0b)
        write_uleb128(ctxt.out, seg.data.length() as uint64)
        ctxt.out.write(seg.data)
    }
    write_sec_size(ctxt, size_offset)
}

// write_producer_sec writes an optional section that reports the source language and compiler version.
function write_producer_sec(ctxt: &ld::Link) {
    let size_offset = write_sec_header(ctxt, SECTION_CUSTOM)
    write_name(ctxt.out, "producers")
    write_uleb128(ctxt.out, 2)
    write_name(ctxt.out, "language")
    write_uleb128(ctxt.out, 1)
    write_name(ctxt.out, "Go")
    write_name(ctxt.out, buildcfg::version)
    write_name(ctxt.out, "processed-by")
    write_uleb128(ctxt.out, 1)
    write_name(ctxt.out, "Go cmd/compile")
    write_name(ctxt.out, buildcfg::version)
    write_sec_size(ctxt, size_offset)
}

let mutable name_regexp = regexp::must_compile("[^\\w.]")

// write_name_sec writes an optional section that assigns names to the functions declared by the "func" section.
// The names are only used by WebAssembly stack traces, debuggers and decompilers.
// TODO(neelance): add symbol table of DATA symbols
function write_name_sec(ctxt: &ld::Link, first_fn_index: integer, fns: [&WasmFunc]) {
    let size_offset = write_sec_header(ctxt, SECTION_CUSTOM)
    write_name(ctxt.out, "name")
    let size_offset2 = write_sec_header(ctxt, 0x01)
    write_uleb128(ctxt.out, fns.length() as uint64)
    for (i, fn) in fns {
        write_uleb128(ctxt.out, (first_fn_index + i) as uint64)
        write_name(ctxt.out, fn.name)
    }
    write_sec_size(ctxt, size_offset2)
    write_sec_size(ctxt, size_offset)
}

interface NameWriter extends io::ByteWriter, io::Writer {}

function write_i32_const(w: io::ByteWriter, v: int32) {
    w.write_byte(0x41)
    write_sleb128(w, v as int64)
}

function write_i64_const(w: io::ByteWriter, v: int64) {
    w.write_byte(0x42)
    write_sleb128(w, v)
}

function write_name(w: NameWriter, name: string) {
    write_uleb128(w, name.length() as uint64)
    w.write(name as [byte])
}

function write_uleb128(w: io::ByteWriter, mutable v: uint64) {
    if v < 128 {
        w.write_byte(v as uint8)
        return
    }
    let mutable more = true
    while more {
        let mutable c = (v & 0x7f) as uint8
        v >>= 7
        more = v != 0
        if more {
            c |= 0x80
        }
        w.write_byte(c)
    }
}

function write_uleb128_fixed_length(w: io::ByteWriter, mutable v: uint64, length: integer) {
    {
        let mutable i = 0
        while i < length {
            let mutable c = (v & 0x7f) as uint8
            v >>= 7
            if i < length - 1 {
                c |= 0x80
            }
            w.write_byte(c)
            i += 1
        }
    }
    if v != 0 {
        panic("writeUleb128FixedLength: length too small")
    }
}

function write_sleb128(w: io::ByteWriter, mutable v: int64) {
    let mutable more = true
    while more {
        let mutable c = (v & 0x7f) as uint8
        let s = (v & 0x40) as uint8
        v >>= 7
        more = not ((v == 0 and s == 0) or (v == -1 and s != 0))
        if more {
            c |= 0x80
        }
        w.write_byte(c)
    }
}

function fields_to_types(fields: [obj::WasmField]) -> [byte] {
    let mutable b = ([byte])::with_length(fields.length())
    for (i, f) in fields {
        when f.type is {
            obj::WASM_I32 | obj::WASM_PTR | obj::WASM_BOOL => {
                b[i] = I32
            }
            obj::WASM_I64 => {
                b[i] = I64
            }
            obj::WASM_F32 => {
                b[i] = F32
            }
            obj::WASM_F64 => {
                b[i] = F64
            }
            obj::WASM_V128 => {
                b[i] = V128
            }
            _ => {
                panic(fmt::sprintf("fieldsToTypes: unknown field type: %d", f.type))
            }
        }
    }
    return b
}
