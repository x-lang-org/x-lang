// Copyright 2014 Google Inc. All Rights Reserved.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.
// Package binutils provides access to the GNU binutils.

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/internal/binutils/binutils.go
module binutils

import debug.elf
import debug.macho
import debug.pe
import encoding.binary
import errors
import fmt
import io
import os
import os.exec
import path.filepath
import regexp
import runtime
import strconv
import strings
import sync
import "github.com/google/pprof/internal/elfexec"
import "github.com/google/pprof/internal/plugin"

// A Binutils implements plugin.ObjTool by invoking the GNU binutils.
export struct Binutils {
    mu: sync::Mutex,
    rep: &Binrep,
}

let mutable objdump_llvm_ver_re = regexp::must_compile("LLVM version (?:(\\d*)\\.(\\d*)\\.(\\d*)|.*(trunk).*)")

// Defined for testing
let elf_open = elf::open

// Binrep is an immutable representation for Binutils.  It is atomically
// replaced on every mutation to provide thread-safe access.
struct Binrep {
    llvm_symbolizer: string,
    llvm_symbolizer_found: boolean,
    addr2line: string,
    addr2line_found: boolean,
    nm: string,
    nm_found: boolean,
    objdump: string,
    objdump_found: boolean,
    is_llvm_objdump: boolean,
    fast: boolean,
}

// Binutils.get returns the current representation for bu, initializing it if necessary.
function (mutable bu: &Binutils).get() -> &Binrep {
    bu.mu.lock()
    let mutable r = bu.rep
    if r == nil {
        r = &Binrep {}
        init_tools(r, "")
        bu.rep = r
    }
    bu.mu.unlock()
    return r
}

// Binutils.update modifies the rep for bu via the supplied function.
function (mutable bu: &Binutils).update(fn: (&Binrep) -> unit) {
    let mutable r = &Binrep {}
    bu.mu.lock()
    defer bu.mu.unlock()
    if bu.rep == nil {
        init_tools(r, "")
    } else {
        *r = *bu.rep
    }
    fn(r)
    bu.rep = r
}

// Binutils.string returns string representation of the binutils state for debug logging.
export function (mutable bu: &Binutils).string() -> string {
    let r = bu.get()
    let mutable llvm_symbolizer: string = ""
    let mutable addr2line: string = ""
    let mutable nm: string = ""
    let mutable objdump: string = ""
    if r.llvm_symbolizer_found {
        llvm_symbolizer = r.llvm_symbolizer
    }
    if r.addr2line_found {
        addr2line = r.addr2line
    }
    if r.nm_found {
        nm = r.nm
    }
    if r.objdump_found {
        objdump = r.objdump
    }
    return fmt::sprintf("llvm-symbolizer=%q addr2line=%q nm=%q objdump=%q fast=%t", llvm_symbolizer, addr2line, nm, objdump, r.fast)
}

// Binutils.set_fast_symbolization sets a toggle that makes binutils use fast
// symbolization (using nm), which is much faster than addr2line but
// provides only symbol name information (no file/line).
export function (mutable bu: &Binutils).set_fast_symbolization(fast: boolean) {
    bu.update(function(mutable r: &Binrep) {
        r.fast = fast
    })
}

// Binutils.set_tools processes the contents of the tools option. It
// expects a set of entries separated by commas; each entry is a pair
// of the form t:path, where cmd will be used to look only for the
// tool named t. If t is not specified, the path is searched for all
// tools.
export function (mutable bu: &Binutils).set_tools(config: string) {
    bu.update(function(r: &Binrep) {
        init_tools(r, config)
    })
}

function init_tools(mutable b: &Binrep, config: string) {
    let mutable paths = ({string: [string]})::new()
    for t in strings::split(config, ",") {
        let mutable name = ""
        let mutable path = t
        {
            let ct = strings::split_n(t, ":", 2)
            if ct.length() == 2 {
                (name, path) = (ct[0], ct[1])
            }
        }
        paths[name] = paths[name].appending(path)
    }
    let default_path = paths[""]
    (b.llvm_symbolizer, b.llvm_symbolizer_found) = choose_exe(["llvm-symbolizer"], [], paths["llvm-symbolizer"].extend(default_path))
    (b.addr2line, b.addr2line_found) = choose_exe(["addr2line"], ["gaddr2line"], paths["addr2line"].extend(default_path))
    (b.nm, b.nm_found) = choose_exe(["llvm-nm", "nm"], ["gnm"], paths["nm"].extend(default_path))
    (b.objdump, b.objdump_found, b.is_llvm_objdump) = find_objdump(paths["objdump"].extend(default_path))
}

// find_objdump finds and returns path to preferred objdump binary.
// Order of preference is: llvm-objdump, objdump.
// On MacOS only, also looks for gobjdump with least preference.
// Accepts a list of paths and returns:
// a string with path to the preferred objdump binary if found,
// or an empty string if not found;
// a boolean if any acceptable objdump was found;
// a boolean indicating if it is an LLVM objdump.
function find_objdump(paths: [string]) -> (string, boolean, boolean) {
    let mutable objdump_names = ["llvm-objdump", "objdump"]
    if runtime::GOOS == "darwin" {
        objdump_names = objdump_names.appending("gobjdump")
    }
    for objdump_name in objdump_names {
        {
            let (objdump, objdump_found) = find_exe(objdump_name, paths)
            if objdump_found {
                let (cmd_out, err) = exec::command(objdump, "--version").output()
                if err != nil {
                    continue
                }
                if is_llvm_objdump(cmd_out as string) {
                    return (objdump, true, true)
                }
                if is_bu_objdump(cmd_out as string) {
                    return (objdump, true, false)
                }
            }
        }
    }
    return ("", false, false)
}

// choose_exe finds and returns path to preferred binary. names is a list of
// names to search on both Linux and OSX. osxNames is a list of names specific
// to OSX. names always has a higher priority than osxNames. The order of
// the name within each list decides its priority (e.g. the first name has a
// higher priority than the second name in the list).
// It returns a string with path to the binary and a boolean indicating if any
// acceptable binary was found.
function choose_exe(mutable names: [string], osx_names: [string], paths: [string]) -> (string, boolean) {
    if runtime::GOOS == "darwin" {
        names = names.extend(osx_names)
    }
    for name in names {
        {
            let (binary, found) = find_exe(name, paths)
            if found {
                return (binary, true)
            }
        }
    }
    return ("", false)
}

// is_llvm_objdump accepts a string with path to an objdump binary,
// and returns a boolean indicating if the given binary is an LLVM
// objdump binary of an acceptable version.
function is_llvm_objdump(output: string) -> boolean {
    let fields = objdump_llvm_ver_re.find_string_submatch(output)
    if fields.length() != 5 {
        return false
    }
    if fields[4] == "trunk" {
        return true
    }
    let (ver_major, mutable err) = strconv::atoi(fields[1])
    if err != nil {
        return false
    }
    let mutable ver_patch: integer = 0
    (ver_patch, err) = strconv::atoi(fields[3])
    if err != nil {
        return false
    }
    if runtime::GOOS == "linux" and ver_major >= 8 {
        return true
    }
    if runtime::GOOS == "darwin" {
        return ver_major > 10 or (ver_major == 10 and ver_patch >= 1)
    }
    return false
}

// is_bu_objdump accepts a string with path to an objdump binary,
// and returns a boolean indicating if the given binary is a GNU
// binutils objdump binary. No version check is performed.
function is_bu_objdump(output: string) -> boolean {
    return strings::contains(output, "GNU objdump")
}

// find_exe looks for an executable command on a set of paths.
// If it cannot find it, returns cmd.
function find_exe(cmd: string, paths: [string]) -> (string, boolean) {
    for p in paths {
        let cp = filepath::join(p, cmd)
        {
            let (c, err) = exec::look_path(cp)
            if err == nil {
                return (c, true)
            }
        }
    }
    return (cmd, false)
}

// Binutils.disasm returns the assembly instructions for the specified address range
// of a binary.
export function (mutable bu: &Binutils).disasm(file: string, start: uint64, end: uint64, intel_syntax: boolean) -> ([plugin::Inst], Error) {
    let b = bu.get()
    if not b.objdump_found {
        return (nil, errors::new("cannot disasm: no objdump tool available"))
    }
    let mutable args = [
        "--disassemble", "--demangle", "--no-show-raw-insn", "--line-numbers",
        fmt::sprintf("--start-address=%#x", start), fmt::sprintf("--stop-address=%#x", end)
    ]
    if intel_syntax {
        if b.is_llvm_objdump {
            args = args.appending("--x86-asm-syntax=intel")
        } else {
            args = args.appending_all(["-M", "intel"])
        }
    }
    args = args.appending(file)
    let mutable cmd = exec::command(b.objdump, args...)
    let (out, err) = cmd.output()
    if err != nil {
        return (nil, fmt::errorf("%v: %v", cmd.args, err))
    }
    return disassemble(out)
}

// Binutils.open satisfies the plugin.ObjTool interface.
export function (mutable bu: &Binutils).open(name: string, start: uint64, limit: uint64, offset: uint64, relocation_symbol: string) -> (plugin::ObjFile, Error) {
    let mutable b = bu.get()
    {
        let (_, err) = os::stat(name)
        if err != nil {
            if strings::contains(b.addr2line, "testdata/") {
                return (&FileAddr2Line { file: File { b: b, name_field: name } }, nil)
            }
            return (nil, err)
        }
    }
    let (mutable f, mutable err) = os::open(name)
    if err != nil {
        return (nil, fmt::errorf("error opening %s: %v", name, err))
    }
    defer f.close()
    let header: [byte; 4] = ([byte; 4])::zero()
    {
        (_, err) = io::read_full(f, header[..])
        if err != nil {
            return (nil, fmt::errorf("error reading magic number from %s: %v", name, err))
        }
    }
    let elf_magic = header[..] as string
    if elf_magic == elf::ELFMAG {
        let (f, err) = b.open_elf(name, start, limit, offset, relocation_symbol)
        if err != nil {
            return (nil, fmt::errorf("error reading ELF file %s: %v", name, err))
        }
        return (f, nil)
    }
    let macho_magic_little = binary::little_endian.uint32(header[..])
    let macho_magic_big = binary::big_endian.uint32(header[..])
    if macho_magic_little == macho::MAGIC32 or macho_magic_little == macho::MAGIC64 or macho_magic_big == macho::MAGIC32 or macho_magic_big == macho::MAGIC64 {
        let (f, err) = b.open_mach_o(name, start, limit, offset)
        if err != nil {
            return (nil, fmt::errorf("error reading Mach-O file %s: %v", name, err))
        }
        return (f, nil)
    }
    if macho_magic_little == macho::MAGIC_FAT or macho_magic_big == macho::MAGIC_FAT {
        let (f, err) = b.open_fat_mach_o(name, start, limit, offset)
        if err != nil {
            return (nil, fmt::errorf("error reading fat Mach-O file %s: %v", name, err))
        }
        return (f, nil)
    }
    let pe_magic = header[..<2] as string
    if pe_magic == "MZ" {
        let (f, err) = b.open_pe(name, start, limit, offset)
        if err != nil {
            return (nil, fmt::errorf("error reading PE file %s: %v", name, err))
        }
        return (f, nil)
    }
    return (nil, fmt::errorf("unrecognized binary format: %s", name))
}

function (b: &Binrep).open_mach_o_common(name: string, mutable of: &macho::File, start: uint64, limit: uint64, offset: uint64) -> (plugin::ObjFile, Error) {
    let text_segment = of.segment("__TEXT")
    if text_segment == nil {
        return (nil, fmt::errorf("could not identify base for %s: no __TEXT segment", name))
    }
    if text_segment.segment_header.addr > start {
        return (nil, fmt::errorf("could not identify base for %s: __TEXT segment address (0x%x) > mapping start address (0x%x)", name, text_segment.segment_header.addr, start))
    }
    let base = start - text_segment.segment_header.addr
    if b.fast or (not b.addr2line_found and not b.llvm_symbolizer_found) {
        return (&FileNM { file: File { b: b, name_field: name, base: base } }, nil)
    }
    return (&FileAddr2Line { file: File { b: b, name_field: name, base: base } }, nil)
}

function (mutable b: &Binrep).open_fat_mach_o(name: string, start: uint64, limit: uint64, offset: uint64) -> (plugin::ObjFile, Error) {
    let (mutable of, err) = macho::open_fat(name)
    if err != nil {
        return (nil, fmt::errorf("error parsing %s: %v", name, err))
    }
    defer of.close()
    if of.arches.length() == 0 {
        return (nil, fmt::errorf("empty fat Mach-O file: %s", name))
    }
    let mutable arch: macho::Cpu = 0
    when runtime::GOARCH is {
        "386" => {
            arch = macho::CPU386
        }
        "amd64" | "amd64p32" => {
            arch = macho::CPU_AMD64
        }
        "arm" | "armbe" | "arm64" | "arm64be" => {
            arch = macho::CPU_ARM
        }
        "ppc" => {
            arch = macho::CPU_PPC
        }
        "ppc64" | "ppc64le" => {
            arch = macho::CPU_PPC64
        }
        _ => {
            return (nil, fmt::errorf("unsupported host architecture for %s: %s", name, runtime::GOARCH))
        }
    }
    for i in 0..<of.arches.length() {
        if of.arches[i].fat_arch_header.cpu == arch {
            return b.open_mach_o_common(name, of.arches[i].file, start, limit, offset)
        }
    }
    return (nil, fmt::errorf("architecture not found in %s: %s", name, runtime::GOARCH))
}

function (mutable b: &Binrep).open_mach_o(name: string, start: uint64, limit: uint64, offset: uint64) -> (plugin::ObjFile, Error) {
    let (mutable of, err) = macho::open(name)
    if err != nil {
        return (nil, fmt::errorf("error parsing %s: %v", name, err))
    }
    defer of.close()
    return b.open_mach_o_common(name, of, start, limit, offset)
}

function (b: &Binrep).open_elf(name: string, start: uint64, limit: uint64, offset: uint64, mutable relocation_symbol: string) -> (plugin::ObjFile, Error) {
    let (mutable ef, err) = elf_open(name)
    if err != nil {
        return (nil, fmt::errorf("error parsing %s: %v", name, err))
    }
    defer ef.close()
    let mutable build_id = ""
    {
        let (id, err) = elfexec::get_build_id(ef)
        if err == nil {
            build_id = fmt::sprintf("%x", id)
        }
    }
    let mutable kernel_offset: &uint64 = nil
    let page_aligned = function(addr: uint64) -> boolean {
        return addr % 4096 == 0
    }
    if strings::contains(name, "vmlinux") or not page_aligned(start) or not page_aligned(limit) or not page_aligned(offset) {
        let (symbols, err) = ef.symbols()
        if err != nil and err != elf::err_no_symbols {
            return (nil, err)
        }
        if relocation_symbol == "" {
            relocation_symbol = "_stext"
        }
        for s in symbols {
            if s.name == relocation_symbol {
                kernel_offset = &s.value
                break
            }
        }
    }
    {
        let (_, err) = elfexec::get_base(&ef.file_header, elfexec::find_text_prog_header(ef), kernel_offset, start, limit, offset)
        if err != nil {
            return (nil, fmt::errorf("could not identify base for %s: %v", name, err))
        }
    }
    if b.fast or (not b.addr2line_found and not b.llvm_symbolizer_found) {
        return (&FileNM { file: File {
            b: b,
            name_field: name,
            build_id_field: build_id,
            m: &ElfMapping { start: start, limit: limit, offset: offset, kernel_offset: kernel_offset },
        } }, nil)
    }
    return (&FileAddr2Line { file: File {
        b: b,
        name_field: name,
        build_id_field: build_id,
        m: &ElfMapping { start: start, limit: limit, offset: offset, kernel_offset: kernel_offset },
    } }, nil)
}

function (b: &Binrep).open_pe(name: string, start: uint64, limit: uint64, offset: uint64) -> (plugin::ObjFile, Error) {
    let (mutable pf, err) = pe::open(name)
    if err != nil {
        return (nil, fmt::errorf("error parsing %s: %v", name, err))
    }
    defer pf.close()
    let mutable image_base: uint64 = 0
    when pf.optional_header is {
        &pe::OptionalHeader32 as h => {
            image_base = h.image_base as uint64
        }
        &pe::OptionalHeader64 as h => {
            image_base = h.image_base as uint64
        }
        _ => {
            return (nil, fmt::errorf("unknown OptionalHeader %T", pf.optional_header))
        }
    }
    let mutable base: uint64 = 0
    if start > 0 {
        base = start - image_base
    }
    if b.fast or (not b.addr2line_found and not b.llvm_symbolizer_found) {
        return (&FileNM { file: File { b: b, name_field: name, base: base } }, nil)
    }
    return (&FileAddr2Line { file: File { b: b, name_field: name, base: base } }, nil)
}

// ElfMapping stores the parameters of a runtime mapping that are needed to
// identify the ELF segment associated with a mapping.
struct ElfMapping {
    start: uint64,
    limit: uint64,
    offset: uint64,
    kernel_offset: &uint64,
}

// ElfMapping.find_program_header returns the program segment that matches the current
// mapping and the given address, or an error if it cannot find a unique program
// header.
function (m: &ElfMapping).find_program_header(ef: &elf::File, addr: uint64) -> (&elf::ProgHeader, Error) {
    if m.kernel_offset != nil or m.start >= m.limit or m.limit >= (1 as uint64) << 63 {
        return (elfexec::find_text_prog_header(ef), nil)
    }
    let mutable phdrs: [elf::ProgHeader] = nil
    for i in 0..<ef.progs.length() {
        if ef.progs[i].prog_header.type == elf::PT_LOAD {
            phdrs = phdrs.appending(ef.progs[i].prog_header)
        }
    }
    if phdrs.length() == 0 {
        return (nil, nil)
    }
    let headers = elfexec::program_headers_for_mapping(phdrs, m.offset, m.limit - m.start)
    if headers.length() == 0 {
        return (nil, errors::new("no program header matches mapping info"))
    }
    if headers.length() == 1 {
        return (headers[0], nil)
    }
    return elfexec::header_for_file_offset(headers, addr - m.start + m.offset)
}

// File implements the binutils.ObjFile interface.
struct File {
    b: &Binrep,
    name_field: string,
    build_id_field: string,
    base_once: sync::Once,
    base: uint64,
    base_err: Error,
    is_data: boolean,
    m: &ElfMapping,
}

// File.compute_base computes the relocation base for the given binary file only if
// the elfMapping field is set. It populates the base and isData fields and
// returns an error.
function (mutable f: &File).compute_base(addr: uint64) -> Error {
    if f == nil or f.m == nil {
        return nil
    }
    if addr < f.m.start or addr >= f.m.limit {
        return fmt::errorf("specified address %x is outside the mapping range [%x, %x] for file %q", addr, f.m.start, f.m.limit, f.name_field)
    }
    let (mutable ef, mutable err) = elf_open(f.name_field)
    if err != nil {
        return fmt::errorf("error parsing %s: %v", f.name_field, err)
    }
    defer ef.close()
    let mutable ph: &elf::ProgHeader = nil
    (ph, err) = f.m.find_program_header(ef, addr)
    if err != nil {
        return fmt::errorf("failed to find program header for file %q, ELF mapping %#v, address %x: %v", f.name_field, *f.m, addr, err)
    }
    let mutable base: uint64 = 0
    (base, err) = elfexec::get_base(&ef.file_header, ph, f.m.kernel_offset, f.m.start, f.m.limit, f.m.offset)
    if err != nil {
        return err
    }
    f.base = base
    f.is_data = ph != nil and ph.flags & elf::PF_X == 0
    return nil
}

export function (f: &File).name() -> string {
    return f.name_field
}

export function (mutable f: &File).obj_addr(addr: uint64) -> (uint64, Error) {
    f.base_once.do(function() {
        f.base_err = f.compute_base(addr)
    })
    if f.base_err != nil {
        return (0, f.base_err)
    }
    return (addr - f.base, nil)
}

export function (f: &File).build_id() -> string {
    return f.build_id_field
}

export function (mutable f: &File).source_line(addr: uint64) -> ([plugin::Frame], Error) {
    f.base_once.do(function() {
        f.base_err = f.compute_base(addr)
    })
    if f.base_err != nil {
        return (nil, f.base_err)
    }
    return (nil, nil)
}

export function (f: &File).close() -> Error {
    return nil
}

export function (f: &File).symbols(r: &regexp::Regexp, addr: uint64) -> ([&plugin::Sym], Error) {
    let mutable cmd = exec::command(f.b.nm, "-n", f.name_field)
    let (out, err) = cmd.output()
    if err != nil {
        return (nil, fmt::errorf("%v: %v", cmd.args, err))
    }
    return find_symbols(out, f.name_field, r, addr)
}

// FileNM implements the binutils.ObjFile interface, using 'nm' to map
// addresses to symbols (without file/line number information). It is
// faster than fileAddr2Line.
struct FileNM {
    file: File,
    addr2linernm: &Addr2LinerNM,
}

export function (self_recv: &FileNM).build_id() -> string {
    return self_recv.file.build_id()
}

export function (self_recv: &FileNM).close() -> Error {
    return self_recv.file.close()
}

export function (self_recv: &FileNM).name() -> string {
    return self_recv.file.name()
}

export function (self_recv: &FileNM).obj_addr(addr: uint64) -> (uint64, Error) {
    return self_recv.file.obj_addr(addr)
}

export function (self_recv: &FileNM).symbols(r: &regexp::Regexp, addr: uint64) -> ([&plugin::Sym], Error) {
    return self_recv.file.symbols(r, addr)
}

function (self_recv: &FileNM).compute_base(addr: uint64) -> Error {
    return self_recv.file.compute_base(addr)
}

export function (mutable f: &FileNM).source_line(addr: uint64) -> ([plugin::Frame], Error) {
    f.file.base_once.do(function() {
        f.file.base_err = f.file.compute_base(addr)
    })
    if f.file.base_err != nil {
        return (nil, f.file.base_err)
    }
    if f.addr2linernm == nil {
        let (addr2liner, err) = new_addr2_liner_nm(f.file.b.nm, f.file.name_field, f.file.base)
        if err != nil {
            return (nil, err)
        }
        f.addr2linernm = addr2liner
    }
    return f.addr2linernm.addr_info(addr)
}

// FileAddr2Line implements the binutils.ObjFile interface, using
// llvm-symbolizer, if that's available, or addr2line to map addresses to
// symbols (with file/line number information). It can be slow for large
// binaries with debug information.
struct FileAddr2Line {
    once: sync::Once,
    file: File,
    addr2liner: &Addr2Liner,
    llvm_symbolizer: &LlvmSymbolizer,
    is_data: boolean,
}

export function (self_recv: &FileAddr2Line).build_id() -> string {
    return self_recv.file.build_id()
}

export function (self_recv: &FileAddr2Line).name() -> string {
    return self_recv.file.name()
}

export function (self_recv: &FileAddr2Line).obj_addr(addr: uint64) -> (uint64, Error) {
    return self_recv.file.obj_addr(addr)
}

export function (self_recv: &FileAddr2Line).symbols(r: &regexp::Regexp, addr: uint64) -> ([&plugin::Sym], Error) {
    return self_recv.file.symbols(r, addr)
}

function (self_recv: &FileAddr2Line).compute_base(addr: uint64) -> Error {
    return self_recv.file.compute_base(addr)
}

export function (mutable f: &FileAddr2Line).source_line(addr: uint64) -> ([plugin::Frame], Error) {
    f.file.base_once.do(function() {
        f.file.base_err = f.file.compute_base(addr)
    })
    if f.file.base_err != nil {
        return (nil, f.file.base_err)
    }
    f.once.do(f.init)
    if f.llvm_symbolizer != nil {
        return f.llvm_symbolizer.addr_info(addr)
    }
    if f.addr2liner != nil {
        return f.addr2liner.addr_info(addr)
    }
    return (nil, fmt::errorf("could not find local addr2liner"))
}

function (mutable f: &FileAddr2Line).init() {
    {
        let (llvm_symbolizer, err) = new_llvm_symbolizer(f.file.b.llvm_symbolizer, f.file.name_field, f.file.base, f.is_data)
        if err == nil {
            f.llvm_symbolizer = llvm_symbolizer
            return
        }
    }
    {
        let (addr2liner, err) = new_addr2_liner(f.file.b.addr2line, f.file.name_field, f.file.base)
        if err == nil {
            f.addr2liner = addr2liner
            {
                let (nm, err) = new_addr2_liner_nm(f.file.b.nm, f.file.name_field, f.file.base)
                if err == nil {
                    f.addr2liner.nm = nm
                }
            }
        }
    }
}

export function (mutable f: &FileAddr2Line).close() -> Error {
    if f.llvm_symbolizer != nil {
        f.llvm_symbolizer.rw.close()
        f.llvm_symbolizer = nil
    }
    if f.addr2liner != nil {
        f.addr2liner.rw.close()
        f.addr2liner = nil
    }
    return nil
}
