// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package disasm provides disassembly routines.
//
// It is broken out from cmd/internal/objfile so tools that don't need
// disassembling don't need to depend on x/arch disassembler code.

// Translated from go1.27.5 src/cmd/internal/disasm/disasm.go
module disasm

import bufio
import bytes
import container.list
import encoding.binary
import fmt
import io
import os
import path.filepath
import regexp
import sort
import strings
import text.tabwriter
import cmd.internal.objfile
import cmd.internal.src
import "golang.org/x/arch/arm/armasm"
import "golang.org/x/arch/arm64/arm64asm"
import "golang.org/x/arch/loong64/loong64asm"
import "golang.org/x/arch/ppc64/ppc64asm"
import "golang.org/x/arch/riscv64/riscv64asm"
import "golang.org/x/arch/s390x/s390xasm"
import "golang.org/x/arch/x86/x86asm"

// Disasm is a disassembler for a given File.
export struct Disasm {
    syms: [objfile::Sym],
    pcln: objfile::Liner,
    text: [byte],
    text_start: uint64,
    text_end: uint64,
    goarch: string,
    disasm: DisasmFunc,
    byte_order: binary::ByteOrder,
}

// disasm_for_file returns a disassembler for the file f.
export function disasm_for_file(mutable f: &objfile::File) -> (&Disasm, Error) {
    return disasm_for_entry(f.entries()[0])
}

function disasm_for_entry(mutable e: &objfile::Entry) -> (&Disasm, Error) {
    let (mutable syms, mutable err) = e.symbols()
    if err != nil {
        return (nil, err)
    }
    let mutable pcln: objfile::Liner = nil
    (pcln, err) = e.pc_line_table()
    if err != nil {
        return (nil, err)
    }
    let mutable text_start: uint64 = 0
    let mutable text_bytes: [byte] = nil
    (text_start, text_bytes, err) = e.text()
    if err != nil {
        return (nil, err)
    }
    let goarch = e.goarch()
    let disasm = disasms[goarch]
    let byte_order = byte_orders[goarch]
    if disasm == nil or byte_order == nil {
        return (nil, fmt::errorf("unsupported architecture %q", goarch))
    }
    let mutable keep = syms[..<0]
    for sym in syms {
        when sym.name is {
            "runtime.text" | "text" | "_text" | "runtime.etext" | "etext" | "_etext" => {
            }
            _ => {
                keep = keep.appending(sym)
            }
        }
    }
    syms = keep
    let d = &Disasm {
        syms: syms,
        pcln: pcln,
        text: text_bytes,
        text_start: text_start,
        text_end: text_start + (text_bytes.length() as uint64),
        goarch: goarch,
        disasm: disasm,
        byte_order: byte_order,
    }
    return (d, nil)
}

// Disasm.lookup finds the symbol name containing addr.
function (d: &Disasm).lookup(addr: uint64) -> (string, uint64) {
    let i = sort::search(d.syms.length(), function(i: integer) -> boolean {
        return addr < d.syms[i].addr
    })
    if i > 0 {
        let s = d.syms[i - 1]
        if s.addr != 0 and s.addr <= addr and addr < s.addr + (s.size as uint64) {
            return (s.name, s.addr)
        }
    }
    return ("", 0)
}

// base returns the final element in the path.
// It works on both Windows and Unix paths,
// regardless of host operating system.
function base(mutable path: string) -> string {
    path = path[strings::last_index(path, "/") + 1..]
    path = path[strings::last_index(path, "\\") + 1..]
    return path
}

// CachedFile contains the content of a file split into lines.
export struct CachedFile {
    export file_name: string,
    export lines: [[byte]],
}

// FileCache is a simple LRU cache of file contents.
export struct FileCache {
    files: &list::List,
    max_len: integer,
}

// new_file_cache returns a FileCache which can contain up to maxLen cached file contents.
export function new_file_cache(max_len: integer) -> &FileCache {
    return &FileCache { files: list::new(), max_len: max_len }
}

// FileCache.line returns the source code line for the given file and line number.
// If the file is not already cached, reads it, inserts it into the cache,
// and removes the least recently used file if necessary.
// If the file is in cache, it is moved to the front of the list.
export function (mutable fc: &FileCache).line(mutable filename: string, line: integer) -> ([byte], Error) {
    if filepath::ext(filename) != ".go" {
        return (nil, nil)
    }
    filename = strings::trim_prefix(filename, src::FILE_SYM_PREFIX)
    filename = filepath::clean(os::expand_env(filename))
    let mutable cf: &CachedFile = nil
    let mutable e: &list::Element = nil
    {
        e = fc.files.front()
        while e != nil {
            cf = assert_as<&CachedFile>(e.value)
            if cf.file_name == filename {
                break
            }
            e = e.next()
        }
    }
    if e == nil {
        let (content, err) = os::read_file(filename)
        if err != nil {
            return (nil, err)
        }
        cf = &CachedFile { file_name: filename, lines: bytes::split(content, ['\n']) }
        fc.files.push_front(cf)
        if fc.files.len() >= fc.max_len {
            fc.files.remove(fc.files.back())
        }
    } else {
        fc.files.move_to_front(e)
    }
    if line - 1 >= cf.lines.length() or line - 1 < 0 {
        return (nil, nil)
    }
    return (cf.lines[line - 1], nil)
}

// Disasm.print prints a disassembly of the file to w.
// If filter is non-nil, the disassembly only includes functions with names matching filter.
// If printCode is true, the disassembly includes corresponding source lines.
// The disassembly only includes functions that overlap the range [start, end).
export function (mutable d: &Disasm).print(w: io::Writer, mutable filter: &regexp::Regexp, mutable start: uint64, mutable end: uint64, print_code: boolean, gnu_asm: boolean) {
    if start < d.text_start {
        start = d.text_start
    }
    if end > d.text_end {
        end = d.text_end
    }
    let mutable printed = false
    let mutable bw = bufio::new_writer(w)
    let mutable fc: &FileCache = nil
    if print_code {
        fc = new_file_cache(8)
    }
    let mutable tw = tabwriter::new_writer(bw, 18, 8, 1, '\t', tabwriter::STRIP_ESCAPE)
    for sym in d.syms {
        let sym_start = sym.addr
        let mutable sym_end = sym.addr + (sym.size as uint64)
        let relocs = sym.relocs
        if (sym.code != 'T' and sym.code != 't') or sym_start < d.text_start or sym_end <= start or end <= sym_start or (filter != nil and not filter.match_string(sym.name)) {
            continue
        }
        if printed {
            fmt::fprintf(bw, "\n")
        }
        printed = true
        let (file, _, _) = d.pcln.pc_to_line(sym.addr)
        fmt::fprintf(bw, "TEXT %s(SB) %s\n", sym.name, file)
        if sym_end > end {
            sym_end = end
        }
        let code = d.text[..<end - d.text_start]
        let mutable last_file: string = ""
        let mutable last_line: integer = 0
        d.decode(sym_start, sym_end, relocs, gnu_asm, function(pc: uint64, size: uint64, file: string, line: integer, text: string) {
            let i = pc - d.text_start
            if print_code {
                if file != last_file or line != last_line {
                    {
                        let (src_line, err) = fc.line(file, line)
                        if err == nil {
                            fmt::fprintf(tw, "%s%s%s\n", ([byte]) { tabwriter::ESCAPE }, src_line, ([byte]) { tabwriter::ESCAPE })
                        }
                    }
                    (last_file, last_line) = (file, line)
                }
                fmt::fprintf(tw, "  %#x\t", pc)
            } else {
                fmt::fprintf(tw, "  %s:%d\t%#x\t", base(file), line, pc)
            }
            if size % 4 != 0 or d.goarch == "386" or d.goarch == "amd64" {
                fmt::fprintf(tw, "%x", code[i..<i + size])
            } else {
                {
                    let mutable j = 0 as uint64
                    while j < size {
                        if j > 0 {
                            fmt::fprintf(tw, " ")
                        }
                        fmt::fprintf(tw, "%08x", d.byte_order.uint32(code[i + j..]))
                        j += 4
                    }
                }
            }
            fmt::fprintf(tw, "\t%s\t\n", text)
        })
        tw.flush()
    }
    bw.flush()
}

// Disasm.decode disassembles the text segment range [start, end), calling f for each instruction.
export function (d: &Disasm).decode(mutable start: uint64, mutable end: uint64, mutable relocs: [objfile::Reloc], gnu_asm: boolean, f: (uint64, uint64, string, integer, string) -> unit) {
    if start < d.text_start {
        start = d.text_start
    }
    if end > d.text_end {
        end = d.text_end
    }
    let code = d.text[..<end - d.text_start]
    let lookup = d.lookup
    {
        let mutable pc = start
        while pc < end {
            let i = pc - d.text_start
            let (mutable text, size) = d.disasm(code[i..], pc, lookup, d.byte_order, gnu_asm)
            let (file, line, _) = d.pcln.pc_to_line(pc)
            let mutable sep = "\t"
            while relocs.length() > 0 and relocs[0].addr < i + (size as uint64) {
                text += sep + relocs[0].stringer.string(pc - start)
                sep = " "
                relocs = relocs[1..]
            }
            f(pc, size as uint64, file, line, text)
            pc += size as uint64
        }
    }
}

alias LookupFunc = (uint64) -> (string, uint64)

type DisasmFunc = ([byte], uint64, LookupFunc, binary::ByteOrder, boolean) -> (string, integer)

function disasm_386(code: [byte], pc: uint64, lookup: LookupFunc, _: binary::ByteOrder, gnu_asm: boolean) -> (string, integer) {
    return disasm_x86(code, pc, lookup, 32, gnu_asm)
}

function disasm_amd64(code: [byte], pc: uint64, lookup: LookupFunc, _: binary::ByteOrder, gnu_asm: boolean) -> (string, integer) {
    return disasm_x86(code, pc, lookup, 64, gnu_asm)
}

function disasm_x86(code: [byte], pc: uint64, lookup: LookupFunc, arch: integer, gnu_asm: boolean) -> (string, integer) {
    let (inst, err) = x86asm::decode(code, arch)
    let mutable text: string = ""
    let mutable size = inst.len
    if err != nil or size == 0 or inst.op == 0 {
        size = 1
        text = "?"
    } else {
        if gnu_asm {
            text = fmt::sprintf("%-36s // %s", x86asm::go_syntax(inst, pc, lookup), x86asm::gnu_syntax(inst, pc, nil))
        } else {
            text = x86asm::go_syntax(inst, pc, lookup)
        }
    }
    return (text, size)
}

struct TextReader {
    code: [byte],
    pc: uint64,
}

export function (r: TextReader).read_at(data: [byte], off: int64) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if off < 0 or off as uint64 < r.pc {
        return (0, io::eof)
    }
    let d = (off as uint64) - r.pc
    if d >= r.code.length() as uint64 {
        return (0, io::eof)
    }
    n = data.copy_from(r.code[d..])
    if n < data.length() {
        err = io::err_unexpected_eof
    }
    return (n, err)
}

function disasm_arm(code: [byte], pc: uint64, lookup: LookupFunc, _: binary::ByteOrder, gnu_asm: boolean) -> (string, integer) {
    let (inst, err) = armasm::decode(code, armasm::MODE_ARM)
    let mutable text: string = ""
    let mutable size = inst.len
    if err != nil or size == 0 or inst.op == 0 {
        size = 4
        text = "?"
    } else if gnu_asm {
        text = fmt::sprintf("%-36s // %s", armasm::go_syntax(inst, pc, lookup, TextReader { code: code, pc: pc }), armasm::gnu_syntax(inst))
    } else {
        text = armasm::go_syntax(inst, pc, lookup, TextReader { code: code, pc: pc })
    }
    return (text, size)
}

function disasm_arm64(code: [byte], pc: uint64, lookup: LookupFunc, byte_order: binary::ByteOrder, gnu_asm: boolean) -> (string, integer) {
    let (inst, err) = arm64asm::decode(code)
    let mutable text: string = ""
    if err != nil or inst.op == 0 {
        text = "?"
    } else if gnu_asm {
        text = fmt::sprintf("%-36s // %s", arm64asm::go_syntax(inst, pc, lookup, TextReader { code: code, pc: pc }), arm64asm::gnu_syntax(inst))
    } else {
        text = arm64asm::go_syntax(inst, pc, lookup, TextReader { code: code, pc: pc })
    }
    return (text, 4)
}

function disasm_loong64(code: [byte], pc: uint64, lookup: LookupFunc, byte_order: binary::ByteOrder, gnu_asm: boolean) -> (string, integer) {
    let (inst, err) = loong64asm::decode(code)
    let mutable text: string = ""
    if err != nil or inst.op == 0 {
        text = "?"
    } else if gnu_asm {
        text = fmt::sprintf("%-36s // %s", loong64asm::go_syntax(inst, pc, lookup), loong64asm::gnu_syntax(inst))
    } else {
        text = loong64asm::go_syntax(inst, pc, lookup)
    }
    return (text, 4)
}

function disasm_ppc64(code: [byte], pc: uint64, lookup: LookupFunc, byte_order: binary::ByteOrder, gnu_asm: boolean) -> (string, integer) {
    let (inst, err) = ppc64asm::decode(code, byte_order)
    let mutable text: string = ""
    let mutable size = inst.len
    if err != nil or size == 0 {
        size = 4
        text = "?"
    } else {
        if gnu_asm {
            text = fmt::sprintf("%-36s // %s", ppc64asm::go_syntax(inst, pc, lookup), ppc64asm::gnu_syntax(inst, pc))
        } else {
            text = ppc64asm::go_syntax(inst, pc, lookup)
        }
    }
    return (text, size)
}

function disasm_riscv64(code: [byte], pc: uint64, lookup: LookupFunc, byte_order: binary::ByteOrder, gnu_asm: boolean) -> (string, integer) {
    let (inst, err) = riscv64asm::decode(code)
    let mutable text: string = ""
    let mutable size = inst.len
    if err != nil or inst.op == 0 {
        size = 2
        text = "?"
    } else if gnu_asm {
        text = fmt::sprintf("%-36s // %s", riscv64asm::go_syntax(inst, pc, lookup, TextReader { code: code, pc: pc }), riscv64asm::gnu_syntax(inst))
    } else {
        text = riscv64asm::go_syntax(inst, pc, lookup, TextReader { code: code, pc: pc })
    }
    return (text, size)
}

function disasm_s390x(code: [byte], pc: uint64, lookup: LookupFunc, _: binary::ByteOrder, gnu_asm: boolean) -> (string, integer) {
    let (inst, err) = s390xasm::decode(code)
    let mutable text: string = ""
    let mutable size = inst.len
    if err != nil or size == 0 or inst.op == 0 {
        size = 2
        text = "?"
    } else {
        if gnu_asm {
            text = fmt::sprintf("%-36s // %s", s390xasm::go_syntax(inst, pc, lookup), s390xasm::gnu_syntax(inst, pc))
        } else {
            text = s390xasm::go_syntax(inst, pc, lookup)
        }
    }
    return (text, size)
}

let disasms = {
    "386": disasm_386,
    "amd64": disasm_amd64,
    "arm": disasm_arm,
    "arm64": disasm_arm64,
    "loong64": disasm_loong64,
    "ppc64": disasm_ppc64,
    "ppc64le": disasm_ppc64,
    "riscv64": disasm_riscv64,
    "s390x": disasm_s390x,
}

let byte_orders = {
    "386": binary::little_endian,
    "amd64": binary::little_endian,
    "arm": binary::little_endian,
    "arm64": binary::little_endian,
    "loong64": binary::little_endian,
    "ppc64": binary::big_endian,
    "ppc64le": binary::little_endian,
    "riscv64": binary::little_endian,
    "s390x": binary::big_endian,
}
