// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// 
// * Line tables
// 

// Translated from go1.27.5 src/debug/gosym/pclntab.go
module gosym

import bytes
import encoding.binary
import internal.abi
import sort
import sync

// Version of the pclntab
type Version = integer

const VER_UNKNOWN: Version = 0

const VER11: Version = 1

const VER12: Version = 2

const VER116: Version = 3

const VER118: Version = 4

const VER120: Version = 5

// A LineTable is a data structure mapping program counters to line numbers.
// In Go 1.1 and earlier, each function (represented by a `Func`) had its own LineTable,
// and the line number corresponded to a numbering of all source lines in the
// program, across all files. That absolute line number would then have to be
// converted separately to a file name and line number within the file.
// In Go 1.2, the format of the data changed so that there is a single LineTable
// for the entire program, shared by all Funcs, and there are no absolute line
// numbers, just line numbers within specific files.
// For the most part, LineTable's methods should be treated as an internal
// detail of the package; callers should use the methods on `Table` instead.
export struct LineTable {
    export data: [byte],
    export pc: uint64,
    export line: integer,
    mu: sync::Mutex,
    version: Version,
    binary: binary::ByteOrder,
    quantum: uint32,
    ptrsize: uint32,
    text_start: uint64,
    funcnametab: [byte],
    cutab: [byte],
    funcdata: [byte],
    functab: [byte],
    nfunctab: uint32,
    filetab: [byte],
    pctab: [byte],
    nfiletab: uint32,
    func_names: {uint32: string},
    strings: {uint32: string},
    file_map: {string: uint32},
}

// NOTE(rsc): This is wrong for GOARCH=arm, which uses a quantum of 4,
// but we have no idea whether we're using arm or not. This only
// matters in the old (pre-Go 1.2) symbol table format, so it's not worth
// fixing.
const OLD_QUANTUM = 1

function (t: &LineTable).parse(target_pc: uint64, target_line: integer) -> ([byte], uint64, integer) {
    let mutable b: [byte] = nil
    let mutable pc: uint64 = 0
    let mutable line: integer = 0
    (b, pc, line) = (t.data, t.pc, t.line)
    while pc <= target_pc and line != target_line and b.length() > 0 {
        let code = b[0]
        b = b[1..]
        when {
            code == 0 => {
                if b.length() < 4 {
                    b = b[0..<0]
                    break
                }
                let val = binary::big_endian.uint32(b)
                b = b[4..]
                line += val as integer
            }
            code <= 64 => {
                line += code as integer
            }
            code <= 128 => {
                line -= (code - 64) as integer
            }
            _ => {
                pc += OLD_QUANTUM * ((code - 128) as uint64)
                continue
            }
        }
        pc += OLD_QUANTUM
    }
    return (b, pc, line)
}

function (mutable t: &LineTable).slice(mutable pc: uint64) -> &LineTable {
    let mutable data: [byte] = nil
    let mutable line: integer = 0
    (data, pc, line) = t.parse(pc, -1)
    return &LineTable { data: data, pc: pc, line: line }
}

// LineTable.pc_to_line returns the line number for the given program counter.
// Deprecated: Use Table's PCToLine method instead.
export function (mutable t: &LineTable).pc_to_line(pc: uint64) -> integer {
    if t.is_go12() {
        return t.go12_pc_to_line(pc)
    }
    let (_, _, line) = t.parse(pc, -1)
    return line
}

// LineTable.line_to_pc returns the program counter for the given line number,
// considering only program counters before maxpc.
// Deprecated: Use Table's LineToPC method instead.
export function (mutable t: &LineTable).line_to_pc(line: integer, maxpc: uint64) -> uint64 {
    if t.is_go12() {
        return 0
    }
    let (_, pc, line1) = t.parse(maxpc, line)
    if line1 != line {
        return 0
    }
    return pc - OLD_QUANTUM
}

// new_line_table returns a new PC/line table
// corresponding to the encoded data.
// Text must be the start address of the
// corresponding text segment, with the exact
// value stored in the 'runtime.text' symbol.
// This value may differ from the start
// address of the text segment if
// binary was built with cgo enabled.
export function new_line_table(data: [byte], text: uint64) -> &LineTable {
    return &LineTable { data: data, pc: text, line: 0, func_names: ({uint32: string})::new(), strings: ({uint32: string})::new() }
}

// LineTable.is_go12 reports whether this is a Go 1.2 (or later) symbol table.
function (mutable t: &LineTable).is_go12() -> boolean {
    t.parse_pcln_tab()
    return t.version >= VER12
}

// LineTable.uintptr returns the pointer-sized value encoded at b.
// The pointer size is dictated by the table being read.
function (t: &LineTable).uintptr(b: [byte]) -> uint64 {
    if t.ptrsize == 4 {
        return t.binary.uint32(b) as uint64
    }
    return t.binary.uint64(b)
}

// LineTable.parse_pcln_tab parses the pclntab, setting the version.
function (mutable t: &LineTable).parse_pcln_tab() {
    t.mu.lock()
    defer t.mu.unlock()
    if t.version != VER_UNKNOWN {
        return
    }
    t.version = VER11
    if not DISABLE_RECOVER {
        defer function() {
            recover()
        }()
    }
    if t.data.length() < 16 or t.data[4] != 0 or t.data[5] != 0 or (t.data[6] != 1 and t.data[6] != 2 and t.data[6] != 4) or (t.data[7] != 4 and t.data[7] != 8) {
        return
    }
    let mutable possible_version: Version = 0
    let le_magic = binary::little_endian.uint32(t.data) as abi::PCLnTabMagic
    let be_magic = binary::big_endian.uint32(t.data) as abi::PCLnTabMagic
    when {
        le_magic == abi::GO12_PC_LN_TAB_MAGIC => {
            (t.binary, possible_version) = (binary::little_endian, VER12)
        }
        be_magic == abi::GO12_PC_LN_TAB_MAGIC => {
            (t.binary, possible_version) = (binary::big_endian, VER12)
        }
        le_magic == abi::GO116_PC_LN_TAB_MAGIC => {
            (t.binary, possible_version) = (binary::little_endian, VER116)
        }
        be_magic == abi::GO116_PC_LN_TAB_MAGIC => {
            (t.binary, possible_version) = (binary::big_endian, VER116)
        }
        le_magic == abi::GO118_PC_LN_TAB_MAGIC => {
            (t.binary, possible_version) = (binary::little_endian, VER118)
        }
        be_magic == abi::GO118_PC_LN_TAB_MAGIC => {
            (t.binary, possible_version) = (binary::big_endian, VER118)
        }
        le_magic == abi::GO120_PC_LN_TAB_MAGIC => {
            (t.binary, possible_version) = (binary::little_endian, VER120)
        }
        be_magic == abi::GO120_PC_LN_TAB_MAGIC => {
            (t.binary, possible_version) = (binary::big_endian, VER120)
        }
        _ => {
            return
        }
    }
    t.version = possible_version
    t.quantum = t.data[6] as uint32
    t.ptrsize = t.data[7] as uint32
    let offset = function(word: uint32) -> uint64 {
        return t.uintptr(t.data[8 + word * t.ptrsize..])
    }
    let data = function(word: uint32) -> [byte] {
        return t.data[offset(word)..]
    }
    when possible_version is {
        VER118 | VER120 => {
            t.nfunctab = offset(0) as uint32
            t.nfiletab = offset(1) as uint32
            t.text_start = t.pc
            t.funcnametab = data(3)
            t.cutab = data(4)
            t.filetab = data(5)
            t.pctab = data(6)
            t.funcdata = data(7)
            t.functab = data(7)
            let functabsize = ((t.nfunctab as integer) * 2 + 1) * t.functab_field_size()
            t.functab = t.functab[..<functabsize]
        }
        VER116 => {
            t.nfunctab = offset(0) as uint32
            t.nfiletab = offset(1) as uint32
            t.funcnametab = data(2)
            t.cutab = data(3)
            t.filetab = data(4)
            t.pctab = data(5)
            t.funcdata = data(6)
            t.functab = data(6)
            let functabsize = ((t.nfunctab as integer) * 2 + 1) * t.functab_field_size()
            t.functab = t.functab[..<functabsize]
        }
        VER12 => {
            t.nfunctab = t.uintptr(t.data[8..]) as uint32
            t.funcdata = t.data
            t.funcnametab = t.data
            t.functab = t.data[8 + t.ptrsize..]
            t.pctab = t.data
            let functabsize = ((t.nfunctab as integer) * 2 + 1) * t.functab_field_size()
            let fileoff = t.binary.uint32(t.functab[functabsize..])
            t.functab = t.functab[..<functabsize]
            t.filetab = t.data[fileoff..]
            t.nfiletab = t.binary.uint32(t.filetab)
            t.filetab = t.filetab[..<t.nfiletab * 4]
        }
        _ => {
            panic("unreachable")
        }
    }
}

// LineTable.go12_funcs returns a slice of Funcs derived from the Go 1.2+ pcln table.
function (mutable t: &LineTable).go12_funcs() -> [Func] {
    if not DISABLE_RECOVER {
        defer function() {
            recover()
        }()
    }
    let ft = t.func_tab()
    let mutable funcs = ([Func])::with_length(ft.count())
    let mutable syms = ([Sym])::with_length(funcs.length())
    for i in 0..<funcs.length() {
        let mutable f = &funcs[i]
        f.entry = ft.pc(i)
        f.end = ft.pc(i + 1)
        let info = t.func_data(i as uint32)
        f.line_table = t
        f.frame_size = info.deferreturn() as integer
        syms[i] = Sym { value: f.entry, type: 'T', name: t.func_name(info.name_off()), go_type: 0, func: f, go_version: t.version }
        f.sym = &syms[i]
    }
    return funcs
}

// LineTable.find_func returns the funcData corresponding to the given program counter.
function (mutable t: &LineTable).find_func(pc: uint64) -> FuncData {
    let ft = t.func_tab()
    if pc < ft.pc(0) or pc >= ft.pc(ft.count()) {
        return FuncData {}
    }
    let mutable idx = sort::search(t.nfunctab as integer, function(i: integer) -> boolean {
        return ft.pc(i) > pc
    })
    idx -= 1
    return t.func_data(idx as uint32)
}

// LineTable.readvarint reads, removes, and returns a varint from *pp.
function (t: &LineTable).readvarint(mutable pp: &[byte]) -> uint32 {
    let mutable v: uint32 = 0
    let mutable shift: uint32 = 0
    let mutable p = *pp
    {
        shift = 0
        loop {
            let b = p[0]
            p = p[1..]
            v |= ((b as uint32) & 0x7F) << shift
            if b & 0x80 == 0 {
                break
            }
            shift += 7
        }
    }
    *pp = p
    return v
}

// LineTable.func_name returns the name of the function found at off.
function (mutable t: &LineTable).func_name(off: uint32) -> string {
    {
        let (s, ok) = t.func_names[off]
        if ok {
            return s
        }
    }
    let i = bytes::index_byte(t.funcnametab[off..], 0)
    let s = t.funcnametab[off..<off + (i as uint32)] as string
    t.func_names[off] = s
    return s
}

// LineTable.string_from returns a Go string found at off from a position.
function (mutable t: &LineTable).string_from(arr: [byte], off: uint32) -> string {
    {
        let (s, ok) = t.strings[off]
        if ok {
            return s
        }
    }
    let i = bytes::index_byte(arr[off..], 0)
    let s = arr[off..<off + (i as uint32)] as string
    t.strings[off] = s
    return s
}

// LineTable.string returns a Go string found at off.
function (mutable t: &LineTable).string(off: uint32) -> string {
    return t.string_from(t.funcdata, off)
}

// LineTable.functab_field_size returns the size in bytes of a single functab field.
function (t: &LineTable).functab_field_size() -> integer {
    if t.version >= VER118 {
        return 4
    }
    return t.ptrsize as integer
}

// LineTable.func_tab returns t's funcTab.
function (mutable t: &LineTable).func_tab() -> FuncTab {
    return FuncTab { line_table: t, sz: t.functab_field_size() }
}

// FuncTab is memory corresponding to a slice of functab structs, followed by an invalid PC.
// A functab struct is a PC and a func offset.
struct FuncTab {
    export line_table: &LineTable,
    sz: integer,
}

export function (self_recv: FuncTab).line_to_pc(line: integer, maxpc: uint64) -> uint64 {
    return self_recv.line_table.line_to_pc(line, maxpc)
}

export function (self_recv: FuncTab).pc_to_line(pc: uint64) -> integer {
    return self_recv.line_table.pc_to_line(pc)
}

function (self_recv: FuncTab).find_file_line(entry: uint64, filetab: uint32, linetab: uint32, filenum: int32, line: int32, cutab: [byte]) -> uint64 {
    return self_recv.line_table.find_file_line(entry, filetab, linetab, filenum, line, cutab)
}

function (self_recv: FuncTab).find_func(pc: uint64) -> FuncData {
    return self_recv.line_table.find_func(pc)
}

function (self_recv: FuncTab).func_data(i: uint32) -> FuncData {
    return self_recv.line_table.func_data(i)
}

function (self_recv: FuncTab).func_name(off: uint32) -> string {
    return self_recv.line_table.func_name(off)
}

function (self_recv: FuncTab).func_tab() -> FuncTab {
    return self_recv.line_table.func_tab()
}

function (self_recv: FuncTab).functab_field_size() -> integer {
    return self_recv.line_table.functab_field_size()
}

function (self_recv: FuncTab).go12_funcs() -> [Func] {
    return self_recv.line_table.go12_funcs()
}

function (self_recv: FuncTab).go12_line_to_pc(file: string, line: integer) -> uint64 {
    return self_recv.line_table.go12_line_to_pc(file, line)
}

function (self_recv: FuncTab).go12_map_files(m: {string: &Obj}, obj: &Obj) {
    self_recv.line_table.go12_map_files(m, obj)
}

function (self_recv: FuncTab).go12_pc_to_file(pc: uint64) -> string {
    return self_recv.line_table.go12_pc_to_file(pc)
}

function (self_recv: FuncTab).go12_pc_to_line(pc: uint64) -> integer {
    return self_recv.line_table.go12_pc_to_line(pc)
}

function (self_recv: FuncTab).init_file_map() {
    self_recv.line_table.init_file_map()
}

function (self_recv: FuncTab).is_go12() -> boolean {
    return self_recv.line_table.is_go12()
}

function (self_recv: FuncTab).parse(target_pc: uint64, target_line: integer) -> ([byte], uint64, integer) {
    return self_recv.line_table.parse(target_pc, target_line)
}

function (self_recv: FuncTab).parse_pcln_tab() {
    self_recv.line_table.parse_pcln_tab()
}

function (self_recv: FuncTab).pcvalue(off: uint32, entry: uint64, targetpc: uint64) -> int32 {
    return self_recv.line_table.pcvalue(off, entry, targetpc)
}

function (self_recv: FuncTab).readvarint(pp: &[byte]) -> uint32 {
    return self_recv.line_table.readvarint(pp)
}

function (self_recv: FuncTab).slice(pc: uint64) -> &LineTable {
    return self_recv.line_table.slice(pc)
}

function (self_recv: FuncTab).step(p: &[byte], pc: &uint64, val: &int32, first: boolean) -> boolean {
    return self_recv.line_table.step(p, pc, val, first)
}

function (self_recv: FuncTab).string(off: uint32) -> string {
    return self_recv.line_table.string(off)
}

function (self_recv: FuncTab).string_from(arr: [byte], off: uint32) -> string {
    return self_recv.line_table.string_from(arr, off)
}

function (self_recv: FuncTab).uintptr(b: [byte]) -> uint64 {
    return self_recv.line_table.uintptr(b)
}

// FuncTab.count returns the number of func entries in f.
export function (f: FuncTab).count() -> integer {
    return f.line_table.nfunctab as integer
}

// FuncTab.pc returns the PC of the i'th func in f.
function (f: FuncTab).pc(i: integer) -> uint64 {
    let mutable u = f.uint(f.line_table.functab[2 * i * f.sz..])
    if f.line_table.version >= VER118 {
        u += f.line_table.text_start
    }
    return u
}

// FuncTab.func_off returns the funcdata offset of the i'th func in f.
function (f: FuncTab).func_off(i: integer) -> uint64 {
    return f.uint(f.line_table.functab[(2 * i + 1) * f.sz..])
}

// FuncTab.uint returns the uint stored at b.
function (f: FuncTab).uint(b: [byte]) -> uint64 {
    if f.sz == 4 {
        return f.line_table.binary.uint32(b) as uint64
    }
    return f.line_table.binary.uint64(b)
}

// FuncData is memory corresponding to an _func struct.
struct FuncData {
    t: &LineTable,
    data: [byte],
}

// LineTable.func_data returns the ith funcData in t.functab.
function (mutable t: &LineTable).func_data(i: uint32) -> FuncData {
    let data = t.funcdata[t.func_tab().func_off(i as integer)..]
    return FuncData { t: t, data: data }
}

// FuncData.is_zero reports whether f is the zero value.
export function (f: FuncData).is_zero() -> boolean {
    return f.t == nil and f.data == nil
}

// FuncData.entry_pc returns the func's entry PC.
function (mutable f: &FuncData).entry_pc() -> uint64 {
    if f.t.version >= VER118 {
        return (f.t.binary.uint32(f.data) as uint64) + f.t.text_start
    }
    return f.t.uintptr(f.data)
}

function (f: FuncData).name_off() -> uint32 {
    return f.field(1)
}

function (f: FuncData).deferreturn() -> uint32 {
    return f.field(3)
}

function (f: FuncData).pcfile() -> uint32 {
    return f.field(5)
}

function (f: FuncData).pcln() -> uint32 {
    return f.field(6)
}

function (f: FuncData).cu_offset() -> uint32 {
    return f.field(8)
}

// FuncData.field returns the nth field of the _func struct.
// It panics if n == 0 or n > 9; for n == 0, call f.entryPC.
// Most callers should use a named field accessor (just above).
function (f: FuncData).field(n: uint32) -> uint32 {
    if n == 0 or n > 9 {
        panic("bad funcdata field")
    }
    let mutable sz0 = f.t.ptrsize
    if f.t.version >= VER118 {
        sz0 = 4
    }
    let off = sz0 + (n - 1) * 4
    let data = f.data[off..]
    return f.t.binary.uint32(data)
}

// LineTable.step advances to the next pc, value pair in the encoded table.
function (mutable t: &LineTable).step(p: &[byte], mutable pc: &uint64, mutable val: &int32, first: boolean) -> boolean {
    let mutable uvdelta = t.readvarint(p)
    if uvdelta == 0 and not first {
        return false
    }
    if uvdelta & 1 != 0 {
        uvdelta = ~(uvdelta >> 1)
    } else {
        uvdelta >>= 1
    }
    let vdelta = uvdelta as int32
    let pcdelta = t.readvarint(p) * t.quantum
    *pc += pcdelta as uint64
    *val += vdelta
    return true
}

// LineTable.pcvalue reports the value associated with the target pc.
// off is the offset to the beginning of the pc-value table,
// and entry is the start PC for the corresponding function.
function (mutable t: &LineTable).pcvalue(off: uint32, entry: uint64, targetpc: uint64) -> int32 {
    let mutable p = t.pctab[off..]
    let mutable val = (-1) as int32
    let mutable pc = entry
    while t.step(&p, &pc, &val, pc == entry) {
        if targetpc < pc {
            return val
        }
    }
    return -1
}

// LineTable.find_file_line scans one function in the binary looking for a
// program counter in the given file on the given line.
// It does so by running the pc-value tables mapping program counter
// to file number. Since most functions come from a single file, these
// are usually short and quick to scan. If a file match is found, then the
// code goes to the expense of looking for a simultaneous line number match.
function (mutable t: &LineTable).find_file_line(entry: uint64, filetab: uint32, linetab: uint32, filenum: int32, line: int32, cutab: [byte]) -> uint64 {
    if filetab == 0 or linetab == 0 {
        return 0
    }
    let mutable fp = t.pctab[filetab..]
    let mutable fl = t.pctab[linetab..]
    let mutable file_val = (-1) as int32
    let mutable file_pc = entry
    let mutable line_val = (-1) as int32
    let mutable line_pc = entry
    let mutable file_start_pc = file_pc
    while t.step(&fp, &file_pc, &file_val, file_pc == entry) {
        let mutable file_index = file_val
        if t.version == VER116 or t.version == VER118 or t.version == VER120 {
            file_index = t.binary.uint32(cutab[file_val * 4..]) as int32
        }
        if file_index == filenum and file_start_pc < file_pc {
            let mutable line_start_pc = line_pc
            while line_pc < file_pc and t.step(&fl, &line_pc, &line_val, line_pc == entry) {
                if line_val == line {
                    if file_start_pc <= line_start_pc {
                        return line_start_pc
                    }
                    if file_start_pc < line_pc {
                        return file_start_pc
                    }
                }
                line_start_pc = line_pc
            }
        }
        file_start_pc = file_pc
    }
    return 0
}

// LineTable.go12_pc_to_line maps program counter to line number for the Go 1.2+ pcln table.
function (mutable t: &LineTable).go12_pc_to_line(pc: uint64) -> integer {
    let mutable line: integer = 0
    _ = line
    defer function() {
        if not DISABLE_RECOVER and recover() != nil {
            line = -1
        }
    }()
    let mutable f = t.find_func(pc)
    if f.is_zero() {
        return -1
    }
    let entry = f.entry_pc()
    let linetab = f.pcln()
    return t.pcvalue(linetab, entry, pc) as integer
}

// LineTable.go12_pc_to_file maps program counter to file name for the Go 1.2+ pcln table.
function (mutable t: &LineTable).go12_pc_to_file(pc: uint64) -> string {
    let mutable file: string = ""
    _ = file
    defer function() {
        if not DISABLE_RECOVER and recover() != nil {
            file = ""
        }
    }()
    let mutable f = t.find_func(pc)
    if f.is_zero() {
        return ""
    }
    let entry = f.entry_pc()
    let filetab = f.pcfile()
    let fno = t.pcvalue(filetab, entry, pc)
    if t.version == VER12 {
        if fno <= 0 {
            return ""
        }
        return t.string(t.binary.uint32(t.filetab[4 * fno..]))
    }
    if fno < 0 {
        return ""
    }
    let cuoff = f.cu_offset()
    {
        let fnoff = t.binary.uint32(t.cutab[(cuoff + (fno as uint32)) * 4..])
        if fnoff != ~(0 as uint32) {
            return t.string_from(t.filetab, fnoff)
        }
    }
    return ""
}

// LineTable.go12_line_to_pc maps a (file, line) pair to a program counter for the Go 1.2+ pcln table.
function (mutable t: &LineTable).go12_line_to_pc(file: string, line: integer) -> uint64 {
    let mutable pc: uint64 = 0
    _ = pc
    defer function() {
        if not DISABLE_RECOVER and recover() != nil {
            pc = 0
        }
    }()
    t.init_file_map()
    let (filenum, ok) = t.file_map[file]
    if not ok {
        return 0
    }
    let mutable cutab: [byte] = nil
    {
        let mutable i = 0 as uint32
        while i < t.nfunctab {
            let mutable f = t.func_data(i)
            let entry = f.entry_pc()
            let filetab = f.pcfile()
            let linetab = f.pcln()
            if t.version == VER116 or t.version == VER118 or t.version == VER120 {
                if f.cu_offset() == ~(0 as uint32) {
                    i += 1
                    continue
                }
                cutab = t.cutab[f.cu_offset() * 4..]
            }
            let pc = t.find_file_line(entry, filetab, linetab, filenum as int32, line as int32, cutab)
            if pc != 0 {
                return pc
            }
            i += 1
        }
    }
    return 0
}

// LineTable.init_file_map initializes the map from file name to file number.
function (mutable t: &LineTable).init_file_map() {
    t.mu.lock()
    defer t.mu.unlock()
    if t.file_map != nil {
        return
    }
    let mutable m = ({string: uint32})::new()
    if t.version == VER12 {
        {
            let mutable i = 1 as uint32
            while i < t.nfiletab {
                let s = t.string(t.binary.uint32(t.filetab[4 * i..]))
                m[s] = i
                i += 1
            }
        }
    } else {
        let mutable pos: uint32 = 0
        {
            let mutable i = 0 as uint32
            while i < t.nfiletab {
                let s = t.string_from(t.filetab, pos)
                m[s] = pos
                pos += (s.length() + 1) as uint32
                i += 1
            }
        }
    }
    t.file_map = m
}

// LineTable.go12_map_files adds to m a key for every file in the Go 1.2 LineTable.
// Every key maps to obj. That's not a very interesting map, but it provides
// a way for callers to obtain the list of files in the program.
function (mutable t: &LineTable).go12_map_files(mutable m: {string: &Obj}, obj: &Obj) {
    if not DISABLE_RECOVER {
        defer function() {
            recover()
        }()
    }
    t.init_file_map()
    for file in t.file_map.keys() {
        m[file] = obj
    }
}

// DISABLE_RECOVER causes this package not to swallow panics.
// This is useful when making changes.
const DISABLE_RECOVER = false
