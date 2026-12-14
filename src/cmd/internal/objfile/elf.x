// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Parsing of ELF executables (Linux, FreeBSD, and so on).

// Translated from go1.27.5 src/cmd/internal/objfile/elf.go
module objfile

import debug.dwarf
import debug.elf
import encoding.binary
import fmt
import io

struct ElfFile {
    elf: &elf::File,
}

function open_elf(r: io::ReaderAt) -> (RawFile, Error) {
    let (f, err) = elf::new_file(r)
    if err != nil {
        return (nil, err)
    }
    return (&ElfFile { elf: f }, nil)
}

function (mutable f: &ElfFile).symbols() -> ([Sym], Error) {
    let (elf_syms, err) = f.elf.symbols()
    if err != nil {
        return (nil, err)
    }
    let mutable syms: [Sym] = nil
    for s in elf_syms {
        let mutable sym = Sym { addr: s.value, name: s.name, size: s.size as int64, code: '?' }
        when s.section is {
            elf::SHN_UNDEF => {
                sym.code = 'U'
            }
            elf::SHN_COMMON => {
                sym.code = 'B'
            }
            _ => {
                let i = s.section as integer
                if i < 0 or i >= f.elf.sections.length() {
                    break
                }
                let sect = f.elf.sections[i]
                when sect.section_header.flags & (elf::SHF_WRITE | elf::SHF_ALLOC | elf::SHF_EXECINSTR) is {
                    (elf::SHF_ALLOC | elf::SHF_EXECINSTR) => {
                        sym.code = 'T'
                    }
                    elf::SHF_ALLOC => {
                        sym.code = 'R'
                    }
                    (elf::SHF_ALLOC | elf::SHF_WRITE) => {
                        if sect.section_header.type == elf::SHT_NOBITS {
                            sym.code = 'B'
                        } else {
                            sym.code = 'D'
                        }
                    }
                }
            }
        }
        if elf::st_bind(s.info) == elf::STB_LOCAL {
            sym.code += 'a' - 'A'
        }
        syms = syms.appending(sym)
    }
    return (syms, nil)
}

function (mutable f: &ElfFile).pcln() -> (uint64, [byte], Error) {
    let mutable text_start: uint64 = 0
    let mutable pclntab: [byte] = nil
    let mutable err: Error = nil
    {
        let sect = f.elf.section(".text")
        if sect != nil {
            text_start = sect.section_header.addr
        }
    }
    let mutable sect = f.elf.section(".gopclntab")
    if sect == nil {
        sect = f.elf.section(".data.rel.ro.gopclntab")
    }
    if sect != nil {
        {
            (pclntab, err) = sect.data()
            if err != nil {
                return (0, nil, err)
            }
        }
    } else {
        pclntab = f.symbol_data("runtime.pclntab", "runtime.epclntab")
    }
    return (text_start, pclntab, nil)
}

function (mutable f: &ElfFile).text() -> (uint64, [byte], Error) {
    let mutable text_start: uint64 = 0
    let mutable text: [byte] = nil
    let mutable err: Error = nil
    let mutable sect = f.elf.section(".text")
    if sect == nil {
        return (0, nil, fmt::errorf("text section not found"))
    }
    text_start = sect.section_header.addr
    (text, err) = sect.data()
    return (text_start, text, err)
}

function (f: &ElfFile).goarch() -> string {
    when f.elf.file_header.machine is {
        elf::EM_386 => {
            return "386"
        }
        elf::EM_X86_64 => {
            return "amd64"
        }
        elf::EM_ARM => {
            return "arm"
        }
        elf::EM_AARCH64 => {
            return "arm64"
        }
        elf::EM_LOONGARCH => {
            return "loong64"
        }
        elf::EM_PPC64 => {
            if f.elf.file_header.byte_order == binary::little_endian {
                return "ppc64le"
            }
            return "ppc64"
        }
        elf::EM_RISCV => {
            if f.elf.file_header.class == elf::ELFCLASS64 {
                return "riscv64"
            }
        }
        elf::EM_S390 => {
            return "s390x"
        }
    }
    return ""
}

function (f: &ElfFile).load_address() -> (uint64, Error) {
    for p in f.elf.progs {
        if p.prog_header.type == elf::PT_LOAD and p.prog_header.flags & elf::PF_X != 0 {
            return (p.prog_header.vaddr - p.prog_header.vaddr % p.prog_header.align, nil)
        }
    }
    return (0, fmt::errorf("unknown load address"))
}

function (mutable f: &ElfFile).dwarf() -> (&dwarf::Data, Error) {
    return f.elf.dwarf()
}

function (mutable f: &ElfFile).symbol_data(start: string, end: string) -> [byte] {
    let (elf_syms, err) = f.elf.symbols()
    if err != nil {
        return nil
    }
    let mutable addr: uint64 = 0
    let mutable eaddr: uint64 = 0
    for s in elf_syms {
        if s.name == start {
            addr = s.value
        } else if s.name == end {
            eaddr = s.value
        }
        if addr != 0 and eaddr != 0 {
            break
        }
    }
    if addr == 0 or eaddr < addr {
        return nil
    }
    let size = eaddr - addr
    let data = ([byte])::with_length(size)
    for prog in f.elf.progs {
        if prog.prog_header.vaddr <= addr and addr + size - 1 <= prog.prog_header.vaddr + prog.prog_header.filesz - 1 {
            {
                let (_, err) = prog.reader_at.read_at(data, (addr - prog.prog_header.vaddr) as int64)
                if err != nil {
                    return nil
                }
            }
            return data
        }
    }
    return nil
}
