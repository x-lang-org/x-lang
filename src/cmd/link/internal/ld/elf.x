// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/ld/elf.go
module ld

import cmd.internal.hash
import cmd.internal.objabi
import cmd.internal.sys
import cmd.link.internal.loader
import cmd.link.internal.sym
import cmp
import debug.elf
import encoding.binary
import encoding.hex
import fmt
import internal.buildcfg
import os
import path.filepath
import runtime
import slices
import strings

// ElfEhdr is the ELF file header.
export type ElfEhdr = elf::Header64

// ElfShdr is an ELF section table entry.
export struct ElfShdr {
    export section64: elf::Section64,
    name_string: string,
    shnum: elf::SectionIndex,
    link: &ElfShdr,
    info: &ElfShdr,
    reloc_sect: &sym::Section,
}

// ElfPhdr is the ELF program, or segment, header.
export type ElfPhdr = elf::ProgHeader

export const ELF64_HDRSIZE = 64

export const ELF64_PHDRSIZE = 56

export const ELF64_SHDRSIZE = 64

export const ELF64_RELSIZE = 16

export const ELF64_RELASIZE = 24

export const ELF64_SYMSIZE = 24

export const ELF32_HDRSIZE = 52

export const ELF32_PHDRSIZE = 32

export const ELF32_SHDRSIZE = 40

export const ELF32_SYMSIZE = 16

export const ELF32_RELSIZE = 8

let mutable elfstrdat: [byte] = nil

// ELFRESERVE is the total amount of space to reserve at the
// start of the file for Header, PHeaders, SHeaders, and interp.
// May waste some space.
// On FreeBSD, cannot be larger than a page.
export const ELFRESERVE = 4096

export let mutable nelfsym = 1

let mutable elf64: boolean = false

// Either ".rel" or ".rela" depending on which type of relocation the
// target platform uses.
let mutable elf_rel_type: string = ""

let mutable ehdr = ElfEhdr {}

let mutable phdr = ([&ElfPhdr])::with_capacity(8)

let mutable shdr = ([&ElfShdr])::with_capacity(64)

let mutable shdr_sorted: boolean = false

let mutable interp: string = ""

// ELFArch includes target-specific hooks for ELF targets.
// This is initialized by the target-specific Init function
// called by the linker's main function in cmd/link/main.go.
export struct ELFArch {
    export androiddynld: string,
    export linuxdynld: string,
    export linuxdynld_musl: string,
    export freebsddynld: string,
    export netbsddynld: string,
    export openbsddynld: string,
    export dragonflydynld: string,
    export solarisdynld: string,
    export reloc1: (&Link, &OutBuf, &loader::Loader, loader::Sym, loader::ExtReloc, integer, int64) -> boolean,
    export reloc_size: uint32,
    export setup_plt: (&Link, &loader::Loader, &loader::SymbolBuilder, &loader::SymbolBuilder, loader::Sym) -> unit,
    export dynamic_read_only: boolean,
}

let mutable buildinfo: [byte] = nil

// elfinit initializes the global ehdr variable that holds the ELF header.
// It will be updated as write section and program headers.
export function elfinit(mutable ctxt: &Link) {
    ctxt.target.is_elf = true
    if ctxt.target.arch.in_family(sys::AMD64, sys::ARM64, sys::LOONG64, sys::MIPS64, sys::PPC64, sys::RISCV64, sys::S390_X) {
        elf_rel_type = ".rela"
    } else {
        elf_rel_type = ".rel"
    }
    when ctxt.target.arch.family is {
        sys::AMD64 | sys::ARM64 | sys::LOONG64 | sys::MIPS64 | sys::PPC64 | sys::RISCV64 | sys::S390_X => {
            if ctxt.target.arch.family == sys::MIPS64 {
                ehdr.flags = 0x20000004
            }
            if ctxt.target.arch.family == sys::LOONG64 {
                ehdr.flags = 0x43
            }
            if ctxt.target.arch.family == sys::RISCV64 {
                ehdr.flags = 0x4
            }
            if ctxt.target.arch.family == sys::S390_X {
                ehdr.flags = 1
            }
            if ctxt.target.arch.family == sys::PPC64 {
                ehdr.flags = 2
            }
            elf64 = true
            ehdr.phoff = ELF64_HDRSIZE
            ehdr.shoff = ELF64_HDRSIZE
            ehdr.ehsize = ELF64_HDRSIZE
            ehdr.phentsize = ELF64_PHDRSIZE
            ehdr.shentsize = ELF64_SHDRSIZE
        }
        sys::ARM | sys::MIPS => {
            if ctxt.target.arch.family == sys::ARM {
                if ctxt.target.head_type == objabi::HLINUX or ctxt.target.head_type == objabi::HFREEBSD or ctxt.target.head_type == objabi::HNETBSD {
                    ehdr.flags = 0x5000002
                }
            } else if ctxt.target.arch.family == sys::MIPS {
                ehdr.flags = 0x50001004
            }
            {
                ehdr.phoff = ELF32_HDRSIZE
                ehdr.shoff = ELF32_HDRSIZE
                ehdr.ehsize = ELF32_HDRSIZE
                ehdr.phentsize = ELF32_PHDRSIZE
                ehdr.shentsize = ELF32_SHDRSIZE
            }
        }
        _ => {
            ehdr.phoff = ELF32_HDRSIZE
            ehdr.shoff = ELF32_HDRSIZE
            ehdr.ehsize = ELF32_HDRSIZE
            ehdr.phentsize = ELF32_PHDRSIZE
            ehdr.shentsize = ELF32_SHDRSIZE
        }
    }
}

// fix_elf_phdr makes sure PT_LOAD is aligned properly and that there is no gap.
// Correct ELF loaders will do this implicitly,
// but buggy ELF loaders like the one in some
// versions of QEMU and UPX won't.
function fix_elf_phdr(mutable e: &ElfPhdr) {
    let frag = (e.vaddr & (e.align - 1)) as integer
    e.off -= frag as uint64
    e.vaddr -= frag as uint64
    e.paddr -= frag as uint64
    e.filesz += frag as uint64
    e.memsz += frag as uint64
}

function elf64phdr(mutable out: &OutBuf, e: &ElfPhdr) {
    if e.type == elf::PT_LOAD {
        fix_elf_phdr(e)
    }
    out.write32(e.type as uint32)
    out.write32(e.flags as uint32)
    out.write64(e.off)
    out.write64(e.vaddr)
    out.write64(e.paddr)
    out.write64(e.filesz)
    out.write64(e.memsz)
    out.write64(e.align)
}

function elf32phdr(mutable out: &OutBuf, e: &ElfPhdr) {
    if e.type == elf::PT_LOAD {
        fix_elf_phdr(e)
    }
    out.write32(e.type as uint32)
    out.write32(e.off as uint32)
    out.write32(e.vaddr as uint32)
    out.write32(e.paddr as uint32)
    out.write32(e.filesz as uint32)
    out.write32(e.memsz as uint32)
    out.write32(e.flags as uint32)
    out.write32(e.align as uint32)
}

// elf_shdr_shnum returns the section index of an ElfShdr.
function elf_shdr_shnum(e: &ElfShdr) -> elf::SectionIndex {
    if e.shnum == -1 {
        errorf("internal error: retrieved section index before it is set")
        errorexit()
    }
    return e.shnum
}

// elf_shdr_off returns the section offset for an ElfShdr.
function elf_shdr_off(e: &ElfShdr) -> uint64 {
    if e.reloc_sect != nil {
        if e.section64.off != 0 {
            errorf("internal error: ElfShdr relocSect == %p Off == %d", e.reloc_sect, e.section64.off)
            errorexit()
        }
        return e.reloc_sect.reloff
    }
    return e.section64.off
}

// elf_shdr_size returns the section size for an ElfShdr.
function elf_shdr_size(e: &ElfShdr) -> uint64 {
    if e.reloc_sect != nil {
        if e.section64.size != 0 {
            errorf("internal error: ElfShdr relocSect == %p Size == %d", e.reloc_sect, e.section64.size)
            errorexit()
        }
        return e.reloc_sect.rellen
    }
    return e.section64.size
}

// elf_shdr_link returns the link value for an ElfShdr.
function elf_shdr_link(e: &ElfShdr) -> uint32 {
    if e.link != nil {
        if e.section64.link != 0 {
            errorf("internal error: ElfShdr link == %p Link == %d", e.link, e.section64.link)
            errorexit()
        }
        return elf_shdr_shnum(e.link) as uint32
    }
    return e.section64.link
}

// elf_shdr_info returns the info value for an ElfShdr.
function elf_shdr_info(e: &ElfShdr) -> uint32 {
    if e.info != nil {
        if e.section64.info != 0 {
            errorf("internal error: ElfShdr info == %p Info == %d", e.info, e.section64.info)
            errorexit()
        }
        return elf_shdr_shnum(e.info) as uint32
    }
    return e.section64.info
}

function elf64shdr(mutable out: &OutBuf, e: &ElfShdr) {
    out.write32(e.section64.name)
    out.write32(e.section64.type)
    out.write64(e.section64.flags)
    out.write64(e.section64.addr)
    out.write64(elf_shdr_off(e))
    out.write64(elf_shdr_size(e))
    out.write32(elf_shdr_link(e))
    out.write32(elf_shdr_info(e))
    out.write64(e.section64.addralign)
    out.write64(e.section64.entsize)
}

function elf32shdr(mutable out: &OutBuf, e: &ElfShdr) {
    out.write32(e.section64.name)
    out.write32(e.section64.type)
    out.write32(e.section64.flags as uint32)
    out.write32(e.section64.addr as uint32)
    out.write32(elf_shdr_off(e) as uint32)
    out.write32(elf_shdr_size(e) as uint32)
    out.write32(elf_shdr_link(e))
    out.write32(elf_shdr_info(e))
    out.write32(e.section64.addralign as uint32)
    out.write32(e.section64.entsize as uint32)
}

function elfwriteshdrs(out: &OutBuf) -> uint32 {
    if elf64 {
        for sh in shdr {
            elf64shdr(out, sh)
        }
        return (shdr.length() as uint32) * ELF64_SHDRSIZE
    }
    for sh in shdr {
        elf32shdr(out, sh)
    }
    return (shdr.length() as uint32) * ELF32_SHDRSIZE
}

// elf_sort_shdrs sorts the section headers so that allocated sections
// are first, in address order. This isn't required for correctness,
// but it makes the ELF file easier for humans to read.
// We only do this for an executable, not an object file.
function elf_sort_shdrs(ctxt: &Link) {
    if ctxt.target.link_mode != LINK_EXTERNAL {
        slices::sort_stable_func(shdr[1..], function(a: &ElfShdr, b: &ElfShdr) -> integer {
            let is_allocated = function(h: &ElfShdr) -> boolean {
                return (h.section64.flags as elf::SectionFlag) & elf::SHF_ALLOC != 0
            }
            if is_allocated(a) {
                if is_allocated(b) {
                    {
                        let r = cmp::compare(a.section64.addr, b.section64.addr)
                        if r != 0 {
                            return r
                        }
                    }
                    return cmp::compare(a.section64.size, b.section64.size)
                }
                return -1
            }
            if is_allocated(b) {
                return 1
            }
            return 0
        })
    }
    for (i, h) in shdr {
        h.shnum = i as elf::SectionIndex
    }
    shdr_sorted = true
}

// elf_write_shstrtab writes out the ELF section string table.
// It also sets the Name field of the section headers.
// It returns the length of the string table.
function elf_write_shstrtab(mutable ctxt: &Link) -> uint32 {
    let mutable m = ({string: uint32})::with_capacity(shdr.length())
    m[""] = 0
    ctxt.out.write_byte(0)
    let mutable off = 1 as uint32
    let write_string = function(s: string) {
        m[s] = off
        ctxt.out.write_string(s)
        ctxt.out.write_byte(0)
        off += (s.length() as uint32) + 1
    }
    for sh in shdr {
        {
            let (suffix, ok) = strings::cut_prefix(sh.name_string, elf_rel_type)
            if ok {
                {
                    let (_, found) = m[suffix]
                    if not found {
                        m[suffix] = off + (elf_rel_type.length() as uint32)
                    }
                }
                write_string(sh.name_string)
            }
        }
    }
    for sh in shdr {
        {
            let (sh_off, ok) = m[sh.name_string]
            if ok {
                sh.section64.name = sh_off
            } else {
                sh.section64.name = off
                write_string(sh.name_string)
            }
        }
    }
    return off
}

function elfwritephdrs(out: &OutBuf) -> uint32 {
    if elf64 {
        {
            let mutable i = 0
            while i < ehdr.phnum as integer {
                elf64phdr(out, phdr[i])
                i += 1
            }
        }
        return (ehdr.phnum as uint32) * ELF64_PHDRSIZE
    }
    {
        let mutable i = 0
        while i < ehdr.phnum as integer {
            elf32phdr(out, phdr[i])
            i += 1
        }
    }
    return (ehdr.phnum as uint32) * ELF32_PHDRSIZE
}

function new_elf_phdr() -> &ElfPhdr {
    let e = &ElfPhdr {}
    phdr = phdr.appending(e)
    ehdr.phnum += 1
    if elf64 {
        ehdr.shoff += ELF64_PHDRSIZE
    } else {
        ehdr.shoff += ELF32_PHDRSIZE
    }
    return e
}

function new_elf_shdr(name: string) -> &ElfShdr {
    if shdr_sorted {
        errorf("internal error: creating a section header after they were sorted")
        errorexit()
    }
    let e = &ElfShdr { name_string: name, shnum: -1 }
    shdr = shdr.appending(e)
    return e
}

function get_elf_ehdr() -> &ElfEhdr {
    return &ehdr
}

function elf64writehdr(mutable out: &OutBuf) -> uint32 {
    out.write(ehdr.ident[..])
    out.write16(ehdr.type)
    out.write16(ehdr.machine)
    out.write32(ehdr.version)
    out.write64(ehdr.entry)
    out.write64(ehdr.phoff)
    out.write64(ehdr.shoff)
    out.write32(ehdr.flags)
    out.write16(ehdr.ehsize)
    out.write16(ehdr.phentsize)
    out.write16(ehdr.phnum)
    out.write16(ehdr.shentsize)
    out.write16(ehdr.shnum)
    out.write16(ehdr.shstrndx)
    return ELF64_HDRSIZE
}

function elf32writehdr(mutable out: &OutBuf) -> uint32 {
    out.write(ehdr.ident[..])
    out.write16(ehdr.type)
    out.write16(ehdr.machine)
    out.write32(ehdr.version)
    out.write32(ehdr.entry as uint32)
    out.write32(ehdr.phoff as uint32)
    out.write32(ehdr.shoff as uint32)
    out.write32(ehdr.flags)
    out.write16(ehdr.ehsize)
    out.write16(ehdr.phentsize)
    out.write16(ehdr.phnum)
    out.write16(ehdr.shentsize)
    out.write16(ehdr.shnum)
    out.write16(ehdr.shstrndx)
    return ELF32_HDRSIZE
}

function elfwritehdr(out: &OutBuf) -> uint32 {
    if elf64 {
        return elf64writehdr(out)
    }
    return elf32writehdr(out)
}

// elfhash is the dynamic symbol hash function .
// This is taken directly from the definition document for ELF,
// except that instead of finishing with "h &^= g" we just write
// "h &= 0xfffffff", which results in the same value.
function elfhash(name: string) -> uint32 {
    let mutable h: uint32 = 0
    {
        let mutable i = 0
        while i < name.length() {
            h = (h << 4) + (name[i] as uint32)
            {
                let g = h & 0xf0000000
                if g != 0 {
                    h ^= g >> 24
                }
            }
            h &= 0x0fffffff
            i += 1
        }
    }
    return h
}

function elf_write_dyn_ent_sym(ctxt: &Link, s: &loader::SymbolBuilder, tag: elf::DynTag, t: loader::Sym) {
    elfwritedynentsymplus(ctxt, s, tag, t, 0)
}

export function elfwritedynent(arch: &sys::Arch, mutable s: &loader::SymbolBuilder, tag: elf::DynTag, val: uint64) {
    if elf64 {
        s.add_uint64(arch, tag as uint64)
        s.add_uint64(arch, val)
    } else {
        s.add_uint32(arch, tag as uint32)
        s.add_uint32(arch, val as uint32)
    }
}

export function elfwritedynentsymplus(ctxt: &Link, mutable s: &loader::SymbolBuilder, tag: elf::DynTag, t: loader::Sym, add: int64) {
    if elf64 {
        s.add_uint64(ctxt.target.arch, tag as uint64)
    } else {
        s.add_uint32(ctxt.target.arch, tag as uint32)
    }
    s.add_addr_plus(ctxt.target.arch, t, add)
}

function elfwritedynentsymsize(ctxt: &Link, mutable s: &loader::SymbolBuilder, tag: elf::DynTag, t: loader::Sym) {
    if elf64 {
        s.add_uint64(ctxt.target.arch, tag as uint64)
    } else {
        s.add_uint32(ctxt.target.arch, tag as uint32)
    }
    s.add_size(ctxt.target.arch, t)
}

function elfinterp(mutable sh: &ElfShdr, startva: uint64, resoff: uint64, p: string) -> integer {
    interp = p
    let n = interp.length() + 1
    sh.section64.addr = startva + resoff - (n as uint64)
    sh.section64.off = resoff - (n as uint64)
    sh.section64.size = n as uint64
    return n
}

function elfwriteinterp(mutable out: &OutBuf) -> integer {
    let sh = elfshname(".interp")
    out.seek_set(sh.section64.off as int64)
    out.write_string(interp)
    out.write8(0)
    return sh.section64.size as integer
}

// No floating point is present in the module (default)
export const MIPS_FPABI_NONE = 0

// FP code in the module uses the FP32 ABI for a 32-bit ABI
export const MIPS_FPABI_ANY = 1

// FP code in the module only uses single precision ABI
export const MIPS_FPABI_SINGLE = 2

// FP code in the module uses soft-float ABI
export const MIPS_FPABI_SOFT = 3

// FP code in the module assumes an FPU with FR=1 and has 12
// callee-saved doubles. Historic, no longer supported.
export const MIPS_FPABI_HIST = 4

// FP code in the module uses the FPXX  ABI
export const MIPS_FPABI_FPXX = 5

// FP code in the module uses the FP64  ABI
export const MIPS_FPABI_FP64 = 6

// FP code in the module uses the FP64A ABI
export const MIPS_FPABI_FP64_A = 7

function elf_mips_abi_flags(mutable sh: &ElfShdr, startva: uint64, resoff: uint64) -> integer {
    let n = 24
    sh.section64.addr = startva + resoff - (n as uint64)
    sh.section64.off = resoff - (n as uint64)
    sh.section64.size = n as uint64
    sh.section64.type = elf::SHT_MIPS_ABIFLAGS as uint32
    sh.section64.flags = elf::SHF_ALLOC as uint64
    return n
}

// elf_write_mips_abi_flags writes the .MIPS.abiflags section.
// Layout is given by this C definition:
// typedef struct
// {
// /* Version of flags structure.  */
// uint16_t version;
// /* The level of the ISA: 1-5, 32, 64.  */
// uint8_t isa_level;
// /* The revision of ISA: 0 for MIPS V and below, 1-n otherwise.  */
// uint8_t isa_rev;
// /* The size of general purpose registers.  */
// uint8_t gpr_size;
// /* The size of co-processor 1 registers.  */
// uint8_t cpr1_size;
// /* The size of co-processor 2 registers.  */
// uint8_t cpr2_size;
// /* The floating-point ABI.  */
// uint8_t fp_abi;
// /* Processor-specific extension.  */
// uint32_t isa_ext;
// /* Mask of ASEs used.  */
// uint32_t ases;
// /* Mask of general flags.  */
// uint32_t flags1;
// uint32_t flags2;
// } Elf_Internal_ABIFlags_v0;
function elf_write_mips_abi_flags(mutable ctxt: &Link) -> integer {
    let sh = elfshname(".MIPS.abiflags")
    ctxt.out.seek_set(sh.section64.off as int64)
    ctxt.out.write16(0)
    ctxt.out.write8(32)
    ctxt.out.write8(1)
    ctxt.out.write8(1)
    ctxt.out.write8(1)
    ctxt.out.write8(0)
    if buildcfg::gomips == "softfloat" {
        ctxt.out.write8(MIPS_FPABI_SOFT)
    } else {
        ctxt.out.write8(MIPS_FPABI_ANY)
    }
    ctxt.out.write32(0)
    ctxt.out.write32(0)
    ctxt.out.write32(0)
    ctxt.out.write32(0)
    return sh.section64.size as integer
}

function elfnote(mutable sh: &ElfShdr, startva: uint64, resoff: uint64, sizes: [integer]...) -> integer {
    let mutable n = resoff % 4
    for sz in sizes {
        n += 3 * 4 + (sz as uint64)
    }
    sh.section64.type = elf::SHT_NOTE as uint32
    sh.section64.flags = elf::SHF_ALLOC as uint64
    sh.section64.addralign = 4
    sh.section64.addr = startva + resoff - n
    sh.section64.off = resoff - n
    sh.section64.size = n - resoff % 4
    return n as integer
}

function elfwritenotehdr(mutable out: &OutBuf, str: string, namesz: uint32, descsz: uint32, tag: uint32) -> &ElfShdr {
    let sh = elfshname(str)
    out.seek_set(sh.section64.off as int64)
    out.write32(namesz)
    out.write32(descsz)
    out.write32(tag)
    return sh
}

export const ELF_NOTE_NETBSD_NAMESZ = 7

export const ELF_NOTE_NETBSD_DESCSZ = 4

export const ELF_NOTE_NETBSD_TAG = 1

export const ELF_NOTE_NETBSD_VERSION = 700000000

export let elf_note_netbsd_name = "NetBSD\x00" as [byte]

function elfnetbsdsig(sh: &ElfShdr, startva: uint64, resoff: uint64) -> integer {
    let n = (rnd(ELF_NOTE_NETBSD_NAMESZ, 4) + rnd(ELF_NOTE_NETBSD_DESCSZ, 4)) as integer
    return elfnote(sh, startva, resoff, n)
}

function elfwritenetbsdsig(mutable out: &OutBuf) -> integer {
    let sh = elfwritenotehdr(out, ".note.netbsd.ident", ELF_NOTE_NETBSD_NAMESZ, ELF_NOTE_NETBSD_DESCSZ, ELF_NOTE_NETBSD_TAG)
    if sh == nil {
        return 0
    }
    out.write(elf_note_netbsd_name)
    out.write8(0)
    out.write32(ELF_NOTE_NETBSD_VERSION)
    return sh.section64.size as integer
}

function elfnetbsdpax(sh: &ElfShdr, startva: uint64, resoff: uint64) -> integer {
    let n = (rnd(4, 4) + rnd(4, 4)) as integer
    return elfnote(sh, startva, resoff, n)
}

function elfwritenetbsdpax(mutable out: &OutBuf) -> integer {
    let sh = elfwritenotehdr(out, ".note.netbsd.pax", 4, 4, 0x03)
    if sh == nil {
        return 0
    }
    out.write("PaX\x00" as [byte])
    out.write32(0x20)
    return sh.section64.size as integer
}

export const ELF_NOTE_OPENBSD_NAMESZ = 8

export const ELF_NOTE_OPENBSD_DESCSZ = 4

export const ELF_NOTE_OPENBSD_TAG = 1

export const ELF_NOTE_OPENBSD_VERSION = 0

export let elf_note_openbsd_name = "OpenBSD\x00" as [byte]

function elfopenbsdsig(sh: &ElfShdr, startva: uint64, resoff: uint64) -> integer {
    let n = ELF_NOTE_OPENBSD_NAMESZ + ELF_NOTE_OPENBSD_DESCSZ
    return elfnote(sh, startva, resoff, n)
}

function elfwriteopenbsdsig(mutable out: &OutBuf) -> integer {
    let sh = elfwritenotehdr(out, ".note.openbsd.ident", ELF_NOTE_OPENBSD_NAMESZ, ELF_NOTE_OPENBSD_DESCSZ, ELF_NOTE_OPENBSD_TAG)
    if sh == nil {
        return 0
    }
    out.write(elf_note_openbsd_name)
    out.write32(ELF_NOTE_OPENBSD_VERSION)
    return sh.section64.size as integer
}

export const ELF_NOTE_FREEBSD_NAMESZ = 8

export const ELF_NOTE_FREEBSD_DESCSZ = 4

export const ELF_NOTE_FREEBSD_ABI_TAG = 1

export const ELF_NOTE_FREEBSD_NOINIT_TAG = 2

export const ELF_NOTE_FREEBSD_FEATURE_CTL_TAG = 4

export const ELF_NOTE_FREEBSD_VERSION = 1203000

export const ELF_NOTE_FREEBSD_FCTL_ASLR_DISABLE = 0x1

export const ELF_NOTE_FREEBSD_NAME = "FreeBSD\x00"

function elffreebsdsig(sh: &ElfShdr, startva: uint64, resoff: uint64) -> integer {
    let n = ELF_NOTE_FREEBSD_NAMESZ + ELF_NOTE_FREEBSD_DESCSZ
    return elfnote(sh, startva, resoff, n, n, n)
}

// elfwritefreebsdsig writes FreeBSD .note section.
// See https://www.netbsd.org/docs/kernel/elf-notes.html for the description of
// a Note element format and
// https://github.com/freebsd/freebsd-src/blob/main/sys/sys/elf_common.h#L790
// for the FreeBSD-specific values.
function elfwritefreebsdsig(mutable out: &OutBuf) -> integer {
    let sh = elfshname(".note.tag")
    if sh == nil {
        return 0
    }
    out.seek_set(sh.section64.off as int64)
    out.write32(ELF_NOTE_FREEBSD_NAMESZ)
    out.write32(ELF_NOTE_FREEBSD_DESCSZ)
    out.write32(ELF_NOTE_FREEBSD_ABI_TAG)
    out.write_string(ELF_NOTE_FREEBSD_NAME)
    out.write32(ELF_NOTE_FREEBSD_VERSION)
    out.write32(ELF_NOTE_FREEBSD_NAMESZ)
    out.write32(ELF_NOTE_FREEBSD_DESCSZ)
    out.write32(ELF_NOTE_FREEBSD_NOINIT_TAG)
    out.write_string(ELF_NOTE_FREEBSD_NAME)
    out.write32(0)
    out.write32(ELF_NOTE_FREEBSD_NAMESZ)
    out.write32(ELF_NOTE_FREEBSD_DESCSZ)
    out.write32(ELF_NOTE_FREEBSD_FEATURE_CTL_TAG)
    out.write_string(ELF_NOTE_FREEBSD_NAME)
    if *flag_race {
        out.write32(ELF_NOTE_FREEBSD_FCTL_ASLR_DISABLE)
    } else {
        out.write32(0)
    }
    return sh.section64.size as integer
}

function addbuildinfo(mutable ctxt: &Link) {
    let mutable val = *flag_host_buildid
    if val == "" or val == "none" {
        return
    }
    if val == "gobuildid" {
        let build_id = *flag_buildid
        if build_id == "" {
            exitf("-B gobuildid requires a Go build ID supplied via -buildid")
        }
        if ctxt.target.is_darwin() {
            buildinfo = uuid_from_hash(hash::sum32(build_id as [byte]))
            return
        }
        let hashed_build_id = hash::sum32(build_id as [byte])
        buildinfo = hashed_build_id[..<20]
        return
    }
    if not strings::has_prefix(val, "0x") {
        exitf("-B argument must start with 0x: %s", val)
    }
    let ov = val
    val = val[2..]
    let mutable max_len = 32
    if ctxt.target.is_darwin() {
        max_len = 16
    }
    if hex::decoded_len(val.length()) > max_len {
        exitf("-B option too long (max %d digits): %s", max_len, ov)
    }
    let (b, err) = hex::decode_string(val)
    if err != nil {
        if err == hex::err_length {
            exitf("-B argument must have even number of digits: %s", ov)
        }
        {
            let (inv, ok) = try_as<hex::InvalidByteError>(err)
            if ok {
                exitf("-B argument contains invalid hex digit %c: %s", inv as byte, ov)
            }
        }
        exitf("-B argument contains invalid hex: %s", ov)
    }
    buildinfo = b
}

export const ELF_NOTE_BUILDINFO_NAMESZ = 4

export const ELF_NOTE_BUILDINFO_TAG = 3

export let elf_note_buildinfo_name = "GNU\x00" as [byte]

function elfbuildinfo(sh: &ElfShdr, startva: uint64, resoff: uint64) -> integer {
    let n = (ELF_NOTE_BUILDINFO_NAMESZ + rnd(buildinfo.length() as int64, 4)) as integer
    return elfnote(sh, startva, resoff, n)
}

function elfgobuildid(sh: &ElfShdr, startva: uint64, resoff: uint64) -> integer {
    let n = elf_note_go_name.length() + (rnd((*flag_buildid).length() as int64, 4) as integer)
    return elfnote(sh, startva, resoff, n)
}

function elfwritebuildinfo(mutable out: &OutBuf) -> integer {
    let sh = elfwritenotehdr(out, ".note.gnu.build-id", ELF_NOTE_BUILDINFO_NAMESZ, buildinfo.length() as uint32, ELF_NOTE_BUILDINFO_TAG)
    if sh == nil {
        return 0
    }
    out.write(elf_note_buildinfo_name)
    out.write(buildinfo)
    let zero = ([byte])::with_length(4)
    out.write(zero[..<(rnd(buildinfo.length() as int64, 4) - (buildinfo.length() as int64)) as integer])
    return sh.section64.size as integer
}

function elfwritegobuildid(mutable out: &OutBuf) -> integer {
    let sh = elfwritenotehdr(out, ".note.go.buildid", elf_note_go_name.length() as uint32, (*flag_buildid).length() as uint32, ELF_NOTE_GOBUILDID_TAG)
    if sh == nil {
        return 0
    }
    out.write(elf_note_go_name)
    out.write((*flag_buildid) as [byte])
    let zero = ([byte])::with_length(4)
    out.write(zero[..<(rnd((*flag_buildid).length() as int64, 4) - ((*flag_buildid).length() as int64)) as integer])
    return sh.section64.size as integer
}

export const ELF_NOTE_GOPKGLIST_TAG = 1

export const ELF_NOTE_GOABIHASH_TAG = 2

export const ELF_NOTE_GODEPS_TAG = 3

export const ELF_NOTE_GOBUILDID_TAG = 4

export let elf_note_go_name = "Go\x00\x00" as [byte]

let mutable elfverneed: integer = 0

export struct Elfaux {
    next: &Elfaux,
    num: integer,
    vers: string,
}

export struct Elflib {
    next: &Elflib,
    aux: &Elfaux,
    file: string,
}

function addelflib(mutable list: &&Elflib, file: string, vers: string) -> &Elfaux {
    let mutable lib: &Elflib = nil
    {
        lib = *list
        while lib != nil {
            if lib.file == file {
                jump 'havelib
            }
            lib = lib.next
        }
    }
    lib = &Elflib {}
    lib.next = *list
    lib.file = file
    *list = lib
    label 'havelib:
    let mutable aux = lib.aux
    while aux != nil {
        if aux.vers == vers {
            return aux
        }
        aux = aux.next
    }
    let mutable aux = &Elfaux {}
    aux.next = lib.aux
    aux.vers = vers
    lib.aux = aux
    return aux
}

function elfdynhash(ctxt: &Link) {
    if not ctxt.target.is_elf {
        return
    }
    let nsym = nelfsym
    let mutable ldr = ctxt.loader
    let mutable s = ldr.create_sym_for_update(".hash", 0)
    s.set_type(sym::SELFROSECT)
    let mutable i = nsym
    let mutable nbucket = 1
    while i > 0 {
        nbucket += 1
        i >>= 1
    }
    let mutable needlib: &Elflib = nil
    let mutable need = ([&Elfaux])::with_length(nsym)
    let mutable chain = ([uint32])::with_length(nsym)
    let mutable buckets = ([uint32])::with_length(nbucket)
    for sy in ldr.dynid_syms() {
        let dynid = ldr.sym_dynid(sy)
        if ldr.sym_dynimpvers(sy) != "" {
            need[dynid] = addelflib(&needlib, ldr.sym_dynimplib(sy), ldr.sym_dynimpvers(sy))
        }
        let name = ldr.sym_extname(sy)
        let hc = elfhash(name)
        let b = hc % (nbucket as uint32)
        chain[dynid] = buckets[b]
        buckets[b] = dynid as uint32
    }
    if ctxt.target.arch.family == sys::S390_X {
        s.add_uint64(ctxt.target.arch, nbucket as uint64)
        s.add_uint64(ctxt.target.arch, nsym as uint64)
        {
            let mutable i = 0
            while i < nbucket {
                s.add_uint64(ctxt.target.arch, buckets[i] as uint64)
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < nsym {
                s.add_uint64(ctxt.target.arch, chain[i] as uint64)
                i += 1
            }
        }
    } else {
        s.add_uint32(ctxt.target.arch, nbucket as uint32)
        s.add_uint32(ctxt.target.arch, nsym as uint32)
        {
            let mutable i = 0
            while i < nbucket {
                s.add_uint32(ctxt.target.arch, buckets[i])
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < nsym {
                s.add_uint32(ctxt.target.arch, chain[i])
                i += 1
            }
        }
    }
    let mutable dynstr = ldr.create_sym_for_update(".dynstr", 0)
    let mutable gnu_version_r = ldr.create_sym_for_update(".gnu.version_r", 0)
    s = gnu_version_r
    i = 2
    let mutable nfile = 0
    {
        let mutable l = needlib
        while l != nil {
            nfile += 1
            s.add_uint16(ctxt.target.arch, 1)
            let mutable j = 0
            {
                let mutable x = l.aux
                while x != nil {
                    j += 1
                    x = x.next
                }
            }
            s.add_uint16(ctxt.target.arch, j as uint16)
            s.add_uint32(ctxt.target.arch, dynstr.addstring(l.file) as uint32)
            s.add_uint32(ctxt.target.arch, 16)
            if l.next != nil {
                s.add_uint32(ctxt.target.arch, 16 + (j as uint32) * 16)
            } else {
                s.add_uint32(ctxt.target.arch, 0)
            }
            {
                let mutable x = l.aux
                while x != nil {
                    x.num = i
                    i += 1
                    s.add_uint32(ctxt.target.arch, elfhash(x.vers))
                    s.add_uint16(ctxt.target.arch, 0)
                    s.add_uint16(ctxt.target.arch, x.num as uint16)
                    s.add_uint32(ctxt.target.arch, dynstr.addstring(x.vers) as uint32)
                    if x.next != nil {
                        s.add_uint32(ctxt.target.arch, 16)
                    } else {
                        s.add_uint32(ctxt.target.arch, 0)
                    }
                    x = x.next
                }
            }
            l = l.next
        }
    }
    let mutable gnu_version = ldr.create_sym_for_update(".gnu.version", 0)
    s = gnu_version
    {
        let mutable i = 0
        while i < nsym {
            if i == 0 {
                s.add_uint16(ctxt.target.arch, 0)
            } else if need[i] == nil {
                s.add_uint16(ctxt.target.arch, 1)
            } else {
                s.add_uint16(ctxt.target.arch, need[i].num as uint16)
            }
            i += 1
        }
    }
    s = ldr.create_sym_for_update(".dynamic", 0)
    let mutable dt_flags1: elf::DynFlag1 = 0
    if *flag_bind_now {
        dt_flags1 |= elf::DF_1_NOW
        elfwritedynent(ctxt.target.arch, s, elf::DT_FLAGS, elf::DF_BIND_NOW as uint64)
    }
    if ctxt.target.build_mode == BUILD_MODE_PIE {
        dt_flags1 |= elf::DF_1_PIE
    }
    elfwritedynent(ctxt.target.arch, s, elf::DT_FLAGS_1, dt_flags1 as uint64)
    elfverneed = nfile
    if elfverneed != 0 {
        elf_write_dyn_ent_sym(ctxt, s, elf::DT_VERNEED, gnu_version_r.sym())
        elfwritedynent(ctxt.target.arch, s, elf::DT_VERNEEDNUM, nfile as uint64)
        elf_write_dyn_ent_sym(ctxt, s, elf::DT_VERSYM, gnu_version.sym())
    }
    let mutable sy = ldr.create_sym_for_update(elf_rel_type + ".plt", 0)
    if sy.size() > 0 {
        if elf_rel_type == ".rela" {
            elfwritedynent(ctxt.target.arch, s, elf::DT_PLTREL, elf::DT_RELA as uint64)
        } else {
            elfwritedynent(ctxt.target.arch, s, elf::DT_PLTREL, elf::DT_REL as uint64)
        }
        elfwritedynentsymsize(ctxt, s, elf::DT_PLTRELSZ, sy.sym())
        elf_write_dyn_ent_sym(ctxt, s, elf::DT_JMPREL, sy.sym())
    }
    elfwritedynent(ctxt.target.arch, s, elf::DT_NULL, 0)
}

function elfphload(seg: &sym::Segment) -> &ElfPhdr {
    let mutable ph = new_elf_phdr()
    ph.type = elf::PT_LOAD
    if seg.rwx & 4 != 0 {
        ph.flags |= elf::PF_R
    }
    if seg.rwx & 2 != 0 {
        ph.flags |= elf::PF_W
    }
    if seg.rwx & 1 != 0 {
        ph.flags |= elf::PF_X
    }
    ph.vaddr = seg.vaddr
    ph.paddr = seg.vaddr
    ph.memsz = seg.length
    ph.off = seg.fileoff
    ph.filesz = seg.filelen
    ph.align = (*flag_round) as uint64
    return ph
}

function elfphrelro(seg: &sym::Segment) {
    let mutable ph = new_elf_phdr()
    ph.type = elf::PT_GNU_RELRO
    ph.flags = elf::PF_R
    ph.vaddr = seg.vaddr
    ph.paddr = seg.vaddr
    ph.memsz = seg.length
    ph.off = seg.fileoff
    ph.filesz = seg.filelen
    ph.align = (*flag_round) as uint64
}

// elfshname finds or creates a section given its name.
function elfshname(name: string) -> &ElfShdr {
    for sh in shdr {
        if sh.name_string == name {
            return sh
        }
    }
    return new_elf_shdr(name)
}

// elfshnamedup creates a new section with a given name.
// If there is an existing section with this name, it creates a duplicate.
function elfshnamedup(name: string) -> &ElfShdr {
    return new_elf_shdr(name)
}

function elfshalloc(mutable sect: &sym::Section) -> &ElfShdr {
    let sh = elfshname(sect.name)
    sect.elfsect = sh
    return sh
}

function elfshbits(linkmode: LinkMode, mutable sect: &sym::Section) -> &ElfShdr {
    let mutable sh: &ElfShdr = nil
    if sect.name == ".text" {
        if sect.elfsect == nil {
            sect.elfsect = elfshnamedup(sect.name)
        }
        sh = assert_as<&ElfShdr>(sect.elfsect)
    } else {
        sh = elfshalloc(sect)
    }
    if sh.section64.type == elf::SHT_NOTE as uint32 {
        if linkmode != LINK_EXTERNAL {
            errorf("sh.Type == SHT_NOTE in elfshbits when linking internally")
        }
        sh.section64.addralign = sect.align as uint64
        sh.section64.size = sect.length
        sh.section64.off = sect.seg.fileoff + sect.vaddr - sect.seg.vaddr
        return sh
    }
    if sh.section64.type > 0 {
        return sh
    }
    if sect.vaddr < sect.seg.vaddr + sect.seg.filelen {
        when sect.name is {
            ".init_array" => {
                sh.section64.type = elf::SHT_INIT_ARRAY as uint32
            }
            _ => {
                sh.section64.type = elf::SHT_PROGBITS as uint32
            }
        }
    } else {
        sh.section64.type = elf::SHT_NOBITS as uint32
    }
    sh.section64.flags = elf::SHF_ALLOC as uint64
    if sect.rwx & 1 != 0 {
        sh.section64.flags |= elf::SHF_EXECINSTR as uint64
    }
    if sect.rwx & 2 != 0 {
        sh.section64.flags |= elf::SHF_WRITE as uint64
    }
    if sect.name == ".tbss" {
        sh.section64.flags |= elf::SHF_TLS as uint64
        sh.section64.type = elf::SHT_NOBITS as uint32
    }
    if linkmode != LINK_EXTERNAL {
        sh.section64.addr = sect.vaddr
    }
    if strings::has_prefix(sect.name, ".debug") or strings::has_prefix(sect.name, ".zdebug") {
        sh.section64.flags = 0
        sh.section64.addr = 0
        if sect.compressed {
            sh.section64.flags |= elf::SHF_COMPRESSED as uint64
        }
    }
    sh.section64.addralign = sect.align as uint64
    sh.section64.size = sect.length
    if sect.name != ".tbss" {
        sh.section64.off = sect.seg.fileoff + sect.vaddr - sect.seg.vaddr
    }
    return sh
}

function elfshreloc(arch: &sys::Arch, sect: &sym::Section) -> &ElfShdr {
    if sect.vaddr >= sect.seg.vaddr + sect.seg.filelen {
        return nil
    }
    when sect.name is {
        ".shstrtab" | ".tbss" | ".gopclntab" => {
            return nil
        }
    }
    if (assert_as<&ElfShdr>(sect.elfsect)).section64.type == elf::SHT_NOTE as uint32 {
        return nil
    }
    let mutable typ = elf::SHT_REL
    if elf_rel_type == ".rela" {
        typ = elf::SHT_RELA
    }
    let mutable sh = elfshname(elf_rel_type + sect.name)
    if sect.name == ".text" {
        if sh.info != nil and sh.info != assert_as<&ElfShdr>(sect.elfsect) {
            sh = elfshnamedup(elf_rel_type + sect.name)
        }
    }
    sh.section64.type = typ as uint32
    sh.section64.entsize = (arch.reg_size as uint64) * 2
    if typ == elf::SHT_RELA {
        sh.section64.entsize += arch.reg_size as uint64
    }
    sh.link = elfshname(".symtab")
    sh.info = assert_as<&ElfShdr>(sect.elfsect)
    sh.reloc_sect = sect
    sh.section64.addralign = arch.reg_size as uint64
    return sh
}

function elfrelocsect(ctxt: &Link, mutable out: &OutBuf, sect: &sym::Section, mutable syms: [loader::Sym]) {
    if sect.vaddr >= sect.seg.vaddr + sect.seg.filelen {
        return
    }
    if sect.name == ".shstrtab" {
        return
    }
    let mutable ldr = ctxt.loader
    for (i, s) in syms {
        if not ldr.attr_reachable(s) {
            panic("should never happen")
        }
        if ldr.sym_value(s) as uint64 >= sect.vaddr {
            syms = syms[i..]
            break
        }
    }
    let eaddr = sect.vaddr + sect.length
    for s in syms {
        if not ldr.attr_reachable(s) {
            continue
        }
        if ldr.sym_value(s) >= eaddr as int64 {
            break
        }
        let mutable relocs = ldr.relocs(s)
        {
            let mutable ri = 0
            while ri < relocs.count() {
                let mutable r = relocs.at(ri)
                let (rr, ok) = extreloc(ctxt, ldr, s, r)
                if not ok {
                    ri += 1
                    continue
                }
                if rr.xsym == 0 {
                    ldr.errorf(s, "missing xsym in relocation")
                    ri += 1
                    continue
                }
                let esr = elf_sym_for_reloc(ctxt, rr.xsym)
                if esr == 0 {
                    ldr.errorf(s, "reloc %d (%s) to non-elf symbol %s (outer=%s) %d (%s)", r.type(), sym::reloc_name(ctxt.target.arch, r.type()), ldr.sym_name(r.sym()), ldr.sym_name(rr.xsym), ldr.sym_type(r.sym()), ldr.sym_type(r.sym()).string())
                }
                if not ldr.attr_reachable(rr.xsym) {
                    ldr.errorf(s, "unreachable reloc %d (%s) target %v", r.type(), sym::reloc_name(ctxt.target.arch, r.type()), ldr.sym_name(rr.xsym))
                }
                if not thearch.elf.reloc1(ctxt, out, ldr, s, rr, ri, (((ldr.sym_value(s) + (r.reloc.off() as int64)) as uint64) - sect.vaddr) as int64) {
                    ldr.errorf(s, "unsupported obj reloc %d (%s)/%d to %s", r.type(), sym::reloc_name(ctxt.target.arch, r.type()), r.reloc.siz(), ldr.sym_name(r.sym()))
                }
                ri += 1
            }
        }
    }
    if out.offset() as uint64 != sect.reloff + sect.rellen {
        panic(fmt::sprintf("elfrelocsect: size mismatch %d != %d + %d", out.offset(), sect.reloff, sect.rellen))
    }
}

function elf_emit_reloc(mutable ctxt: &Link) {
    while ctxt.out.offset() & 7 != 0 {
        ctxt.out.write8(0)
    }
    size_ext_relocs(ctxt, thearch.elf.reloc_size)
    let (reloc_sect, mutable wg) = reloc_sect_fn(ctxt, elfrelocsect)
    for sect in segtext.sections {
        if sect.name == ".text" {
            reloc_sect(ctxt, sect, ctxt.textp)
        } else {
            reloc_sect(ctxt, sect, ctxt.datap)
        }
    }
    for sect in segrodata.sections {
        reloc_sect(ctxt, sect, ctxt.datap)
    }
    for sect in segrelrodata.sections {
        reloc_sect(ctxt, sect, ctxt.datap)
    }
    for sect in segdata.sections {
        reloc_sect(ctxt, sect, ctxt.datap)
    }
    {
        let mutable i = 0
        while i < segdwarf.sections.length() {
            let sect = segdwarf.sections[i]
            let mutable si = dwarfp[i]
            if si.sec_sym() != sect.sym or ctxt.loader.sym_sect(si.sec_sym()) != sect {
                panic("inconsistency between dwarfp and Segdwarf")
            }
            reloc_sect(ctxt, sect, si.syms)
            i += 1
        }
    }
    wg.wait()
}

function addgonote(ctxt: &Link, section_name: string, tag: uint32, desc: [byte]) {
    let mutable ldr = ctxt.loader
    let mutable s = ldr.create_sym_for_update(section_name, 0)
    s.set_type(sym::SELFROSECT)
    s.add_uint32(ctxt.target.arch, elf_note_go_name.length() as uint32)
    s.add_uint32(ctxt.target.arch, desc.length() as uint32)
    s.add_uint32(ctxt.target.arch, tag)
    s.add_bytes(elf_note_go_name)
    while s.data().length() % 4 != 0 {
        s.add_uint8(0)
    }
    s.add_bytes(desc)
    while s.data().length() % 4 != 0 {
        s.add_uint8(0)
    }
    s.set_size(s.data().length() as int64)
    s.set_align(4)
}

function (mutable ctxt: &Link).doelf() {
    let mutable ldr = ctxt.loader
    if ctxt.target.is_external() {
        *flag_d = true
    }
    if not (*flag_d) {
        let mutable dynsym = ldr.create_sym_for_update(".dynsym", 0)
        dynsym.set_type(sym::SELFROSECT)
        if elf64 {
            dynsym.set_size(dynsym.size() + ELF64_SYMSIZE)
        } else {
            dynsym.set_size(dynsym.size() + ELF32_SYMSIZE)
        }
        let mutable dynstr = ldr.create_sym_for_update(".dynstr", 0)
        dynstr.set_type(sym::SELFROSECT)
        if dynstr.size() == 0 {
            dynstr.addstring("")
        }
        let mutable s = ldr.create_sym_for_update(elf_rel_type, 0)
        s.set_type(sym::SELFROSECT)
        let mutable got = ldr.create_sym_for_update(".got", 0)
        if ctxt.target.use_relro() {
            got.set_type(sym::SELFRELROSECT)
        } else {
            got.set_type(sym::SELFGOT)
        }
        if ctxt.target.is_ppc64() {
            let mutable s = ldr.create_sym_for_update(".glink", 0)
            s.set_type(sym::SELFRXSECT)
        }
        let mutable hash = ldr.create_sym_for_update(".hash", 0)
        hash.set_type(sym::SELFROSECT)
        let mutable gotplt = ldr.create_sym_for_update(".got.plt", 0)
        if ctxt.target.use_relro() and *flag_bind_now {
            gotplt.set_type(sym::SELFRELROSECT)
        } else {
            gotplt.set_type(sym::SELFSECT)
        }
        let mutable plt = ldr.create_sym_for_update(".plt", 0)
        if ctxt.target.is_ppc64() {
            plt.set_type(sym::SELFSECT)
        } else {
            plt.set_type(sym::SELFRXSECT)
        }
        s = ldr.create_sym_for_update(elf_rel_type + ".plt", 0)
        s.set_type(sym::SELFROSECT)
        s = ldr.create_sym_for_update(".gnu.version", 0)
        s.set_type(sym::SELFROSECT)
        s = ldr.create_sym_for_update(".gnu.version_r", 0)
        s.set_type(sym::SELFROSECT)
        let mutable dynamic = ldr.create_sym_for_update(".dynamic", 0)
        when {
            thearch.elf.dynamic_read_only => {
                dynamic.set_type(sym::SELFROSECT)
            }
            ctxt.target.use_relro() => {
                dynamic.set_type(sym::SELFRELROSECT)
            }
            _ => {
                dynamic.set_type(sym::SELFSECT)
            }
        }
        thearch.elf.setup_plt(ctxt, ctxt.loader, plt, gotplt, dynamic.sym())
        elf_write_dyn_ent_sym(ctxt, dynamic, elf::DT_HASH, hash.sym())
        elf_write_dyn_ent_sym(ctxt, dynamic, elf::DT_SYMTAB, dynsym.sym())
        if elf64 {
            elfwritedynent(ctxt.target.arch, dynamic, elf::DT_SYMENT, ELF64_SYMSIZE)
        } else {
            elfwritedynent(ctxt.target.arch, dynamic, elf::DT_SYMENT, ELF32_SYMSIZE)
        }
        elf_write_dyn_ent_sym(ctxt, dynamic, elf::DT_STRTAB, dynstr.sym())
        elfwritedynentsymsize(ctxt, dynamic, elf::DT_STRSZ, dynstr.sym())
        if elf_rel_type == ".rela" {
            let rela = ldr.lookup_or_create_sym(".rela", 0)
            elf_write_dyn_ent_sym(ctxt, dynamic, elf::DT_RELA, rela)
            elfwritedynentsymsize(ctxt, dynamic, elf::DT_RELASZ, rela)
            elfwritedynent(ctxt.target.arch, dynamic, elf::DT_RELAENT, ELF64_RELASIZE)
        } else {
            let rel = ldr.lookup_or_create_sym(".rel", 0)
            elf_write_dyn_ent_sym(ctxt, dynamic, elf::DT_REL, rel)
            elfwritedynentsymsize(ctxt, dynamic, elf::DT_RELSZ, rel)
            elfwritedynent(ctxt.target.arch, dynamic, elf::DT_RELENT, ELF32_RELSIZE)
        }
        if rpath.val != "" {
            elfwritedynent(ctxt.target.arch, dynamic, elf::DT_RUNPATH, dynstr.addstring(rpath.val) as uint64)
        }
        if ctxt.target.is_ppc64() {
            elf_write_dyn_ent_sym(ctxt, dynamic, elf::DT_PLTGOT, plt.sym())
        } else {
            elf_write_dyn_ent_sym(ctxt, dynamic, elf::DT_PLTGOT, gotplt.sym())
        }
        if ctxt.target.is_ppc64() {
            elfwritedynent(ctxt.target.arch, dynamic, elf::DT_PPC64_OPT, 0)
        }
        elfwritedynent(ctxt.target.arch, dynamic, elf::DT_DEBUG, 0)
    }
    if ctxt.target.is_shared() {
        let s = ldr.lookup_or_create_sym("go:link.abihashbytes", 0)
        let mutable sb = ldr.make_symbol_updater(s)
        ldr.set_attr_local(s, true)
        sb.set_type(sym::SRODATA)
        ldr.set_attr_special(s, true)
        sb.set_reachable(true)
        sb.set_size(hash::SIZE32)
        slices::sort_func(ctxt.library, function(a: &sym::Library, b: &sym::Library) -> integer {
            return strings::compare(a.pkg, b.pkg)
        })
        let h = hash::new32()
        for l in ctxt.library {
            h.write(l.fingerprint[..])
        }
        addgonote(ctxt, ".note.go.abihash", ELF_NOTE_GOABIHASH_TAG, h.sum([]))
        addgonote(ctxt, ".note.go.pkg-list", ELF_NOTE_GOPKGLIST_TAG, pkglistfornote)
        let mutable deplist: [string] = nil
        for shlib in ctxt.shlibs {
            deplist = deplist.appending(filepath::base(shlib.path))
        }
        addgonote(ctxt, ".note.go.deps", ELF_NOTE_GODEPS_TAG, strings::join(deplist, "\n") as [byte])
    }
    if ctxt.target.link_mode == LINK_EXTERNAL and *flag_buildid != "" {
        addgonote(ctxt, ".note.go.buildid", ELF_NOTE_GOBUILDID_TAG, (*flag_buildid) as [byte])
    }
    if ctxt.target.is_mips() {
        let mutable gnuattributes = ldr.create_sym_for_update(".gnu.attributes", 0)
        gnuattributes.set_type(sym::SELFROSECT)
        gnuattributes.set_reachable(true)
        gnuattributes.add_uint8('A')
        gnuattributes.add_uint32(ctxt.target.arch, 15)
        gnuattributes.add_bytes("gnu\x00" as [byte])
        gnuattributes.add_uint8(1)
        gnuattributes.add_uint32(ctxt.target.arch, 7)
        gnuattributes.add_uint8(4)
        if buildcfg::gomips == "softfloat" {
            gnuattributes.add_uint8(MIPS_FPABI_SOFT)
        } else {
            gnuattributes.add_uint8(MIPS_FPABI_ANY)
        }
    }
}

// shsym fills in fields of sh where s contains the contents of the section.
function shsym(mutable sh: &ElfShdr, mutable ldr: &loader::Loader, s: loader::Sym) {
    if s == 0 {
        panic("bad symbol in shsym2")
    }
    let addr = ldr.sym_value(s)
    if sh.section64.flags & (elf::SHF_ALLOC as uint64) != 0 {
        sh.section64.addr = addr as uint64
    }
    sh.section64.off = datoff(ldr, s, addr) as uint64
    sh.section64.size = ldr.sym_size(s) as uint64
}

function phsh(mutable ph: &ElfPhdr, sh: &ElfShdr) {
    ph.vaddr = sh.section64.addr
    ph.paddr = ph.vaddr
    ph.off = sh.section64.off
    ph.filesz = sh.section64.size
    ph.memsz = sh.section64.size
    ph.align = sh.section64.addralign
}

export function asmbelfsetup() {
    elfshname("")
    for sect in segtext.sections {
        if sect.name == ".text" {
            if sect.elfsect == nil {
                sect.elfsect = elfshnamedup(sect.name)
            }
        } else {
            elfshalloc(sect)
        }
    }
    for sect in segrodata.sections {
        elfshalloc(sect)
    }
    for sect in segrelrodata.sections {
        elfshalloc(sect)
    }
    for sect in segdata.sections {
        elfshalloc(sect)
    }
    for sect in segdwarf.sections {
        elfshalloc(sect)
    }
}

function asmb_elf(mutable ctxt: &Link) {
    let mutable symo: int64 = 0
    symo = (segdwarf.fileoff + segdwarf.filelen) as int64
    symo = rnd(symo, ctxt.target.arch.ptr_size as int64)
    let mutable ldr = ctxt.loader
    let mutable eh = get_elf_ehdr()
    when ctxt.target.arch.family is {
        sys::MIPS | sys::MIPS64 => {
            eh.machine = elf::EM_MIPS as uint16
        }
        sys::LOONG64 => {
            eh.machine = elf::EM_LOONGARCH as uint16
        }
        sys::ARM => {
            eh.machine = elf::EM_ARM as uint16
        }
        sys::AMD64 => {
            eh.machine = elf::EM_X86_64 as uint16
        }
        sys::ARM64 => {
            eh.machine = elf::EM_AARCH64 as uint16
        }
        sys::I386 => {
            eh.machine = elf::EM_386 as uint16
        }
        sys::PPC64 => {
            eh.machine = elf::EM_PPC64 as uint16
        }
        sys::RISCV64 => {
            eh.machine = elf::EM_RISCV as uint16
        }
        sys::S390_X => {
            eh.machine = elf::EM_S390 as uint16
        }
        _ => {
            exitf("unknown architecture in asmbelf: %v", ctxt.target.arch.family)
        }
    }
    let mutable elfreserve = ELFRESERVE as int64
    let mutable numtext = 0 as int64
    for sect in segtext.sections {
        if sect.name == ".text" {
            numtext += 1
        }
    }
    if numtext > 4 {
        elfreserve += elfreserve + numtext * 64 * 2
    }
    let startva = *flag_text_addr - (headr as int64)
    let mutable resoff = elfreserve
    let mutable pph: &ElfPhdr = nil
    let mutable pnote: &ElfPhdr = nil
    let getpnote = function() -> &ElfPhdr {
        if pnote == nil {
            pnote = new_elf_phdr()
            pnote.type = elf::PT_NOTE
            pnote.flags = elf::PF_R
        }
        return pnote
    }
    if *flag_race and ctxt.target.is_netbsd() {
        let sh = elfshname(".note.netbsd.pax")
        resoff -= elfnetbsdpax(sh, startva as uint64, resoff as uint64) as int64
        phsh(getpnote(), sh)
    }
    if ctxt.target.link_mode == LINK_EXTERNAL {
        eh.phoff = 0
        eh.phentsize = 0
        if ctxt.target.build_mode == BUILD_MODE_SHARED {
            let mutable sh = elfshname(".note.go.pkg-list")
            sh.section64.type = elf::SHT_NOTE as uint32
            sh = elfshname(".note.go.abihash")
            sh.section64.type = elf::SHT_NOTE as uint32
            sh.section64.flags = elf::SHF_ALLOC as uint64
            sh = elfshname(".note.go.deps")
            sh.section64.type = elf::SHT_NOTE as uint32
        }
        if *flag_buildid != "" {
            let mutable sh = elfshname(".note.go.buildid")
            sh.section64.type = elf::SHT_NOTE as uint32
            sh.section64.flags = elf::SHF_ALLOC as uint64
        }
        jump 'elfobj
    }
    pph = new_elf_phdr()
    pph.type = elf::PT_PHDR
    pph.flags = elf::PF_R
    pph.off = eh.ehsize as uint64
    pph.vaddr = ((*flag_text_addr) as uint64) - (headr as uint64) + pph.off
    pph.paddr = ((*flag_text_addr) as uint64) - (headr as uint64) + pph.off
    pph.align = (*flag_round) as uint64
    {
        let mutable o = (segtext.vaddr - pph.vaddr) as int64
        segtext.vaddr -= o as uint64
        segtext.length += o as uint64
        o = (segtext.fileoff - pph.off) as int64
        segtext.fileoff -= o as uint64
        segtext.filelen += o as uint64
    }
    if not (*flag_d) {
        let mutable sh = elfshname(".interp")
        sh.section64.type = elf::SHT_PROGBITS as uint32
        sh.section64.flags = elf::SHF_ALLOC as uint64
        sh.section64.addralign = 1
        if interpreter == "" and buildcfg::goos == runtime::GOOS and buildcfg::goarch == runtime::GOARCH and buildcfg::go_ldso != "" {
            interpreter = buildcfg::go_ldso
        }
        if interpreter == "" {
            when ctxt.target.head_type is {
                objabi::HLINUX => {
                    if buildcfg::goos == "android" {
                        interpreter = thearch.elf.androiddynld
                        if interpreter == "" {
                            exitf("ELF interpreter not set")
                        }
                    } else {
                        interpreter = thearch.elf.linuxdynld
                        {
                            let (_, err) = os::stat(interpreter)
                            if err != nil {
                                {
                                    let musl = thearch.elf.linuxdynld_musl
                                    if musl != "" {
                                        {
                                            let (_, err) = os::stat(musl)
                                            if err == nil {
                                                interpreter = musl
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                objabi::HFREEBSD => {
                    interpreter = thearch.elf.freebsddynld
                }
                objabi::HNETBSD => {
                    interpreter = thearch.elf.netbsddynld
                }
                objabi::HOPENBSD => {
                    interpreter = thearch.elf.openbsddynld
                }
                objabi::HDRAGONFLY => {
                    interpreter = thearch.elf.dragonflydynld
                }
                objabi::HSOLARIS => {
                    interpreter = thearch.elf.solarisdynld
                }
            }
        }
        resoff -= elfinterp(sh, startva as uint64, resoff as uint64, interpreter) as int64
        let mutable ph = new_elf_phdr()
        ph.type = elf::PT_INTERP
        ph.flags = elf::PF_R
        phsh(ph, sh)
    }
    if ctxt.target.head_type == objabi::HNETBSD or ctxt.target.head_type == objabi::HOPENBSD or ctxt.target.head_type == objabi::HFREEBSD {
        let mutable sh: &ElfShdr = nil
        when ctxt.target.head_type is {
            objabi::HNETBSD => {
                sh = elfshname(".note.netbsd.ident")
                resoff -= elfnetbsdsig(sh, startva as uint64, resoff as uint64) as int64
            }
            objabi::HOPENBSD => {
                sh = elfshname(".note.openbsd.ident")
                resoff -= elfopenbsdsig(sh, startva as uint64, resoff as uint64) as int64
            }
            objabi::HFREEBSD => {
                sh = elfshname(".note.tag")
                resoff -= elffreebsdsig(sh, startva as uint64, resoff as uint64) as int64
            }
        }
        let mutable pnotei = new_elf_phdr()
        pnotei.type = elf::PT_NOTE
        pnotei.flags = elf::PF_R
        phsh(pnotei, sh)
    }
    if buildinfo.length() > 0 {
        let sh = elfshname(".note.gnu.build-id")
        resoff -= elfbuildinfo(sh, startva as uint64, resoff as uint64) as int64
        phsh(getpnote(), sh)
    }
    if *flag_buildid != "" {
        let sh = elfshname(".note.go.buildid")
        resoff -= elfgobuildid(sh, startva as uint64, resoff as uint64) as int64
        phsh(getpnote(), sh)
    }
    elfphload(&segtext)
    if segrodata.sections.length() > 0 {
        elfphload(&segrodata)
    }
    if segrelrodata.sections.length() > 0 {
        elfphload(&segrelrodata)
        elfphrelro(&segrelrodata)
    }
    elfphload(&segdata)
    if not (*flag_d) {
        let mutable sh = elfshname(".dynsym")
        sh.section64.type = elf::SHT_DYNSYM as uint32
        sh.section64.flags = elf::SHF_ALLOC as uint64
        if elf64 {
            sh.section64.entsize = ELF64_SYMSIZE
        } else {
            sh.section64.entsize = ELF32_SYMSIZE
        }
        sh.section64.addralign = ctxt.target.arch.reg_size as uint64
        sh.link = elfshname(".dynstr")
        let s = ldr.lookup(".dynsym", 0)
        let mutable i = 0 as uint32
        {
            let mutable sub = s
            while sub != 0 {
                i += 1
                if not ldr.attr_local(sub) {
                    break
                }
                sub = ldr.sub_sym(sub)
            }
        }
        sh.section64.info = i
        shsym(sh, ldr, s)
        sh = elfshname(".dynstr")
        sh.section64.type = elf::SHT_STRTAB as uint32
        sh.section64.flags = elf::SHF_ALLOC as uint64
        sh.section64.addralign = 1
        shsym(sh, ldr, ldr.lookup(".dynstr", 0))
        if elfverneed != 0 {
            let mutable sh = elfshname(".gnu.version")
            sh.section64.type = elf::SHT_GNU_VERSYM as uint32
            sh.section64.flags = elf::SHF_ALLOC as uint64
            sh.section64.addralign = 2
            sh.link = elfshname(".dynsym")
            sh.section64.entsize = 2
            shsym(sh, ldr, ldr.lookup(".gnu.version", 0))
            sh = elfshname(".gnu.version_r")
            sh.section64.type = elf::SHT_GNU_VERNEED as uint32
            sh.section64.flags = elf::SHF_ALLOC as uint64
            sh.section64.addralign = ctxt.target.arch.reg_size as uint64
            sh.section64.info = elfverneed as uint32
            sh.link = elfshname(".dynstr")
            shsym(sh, ldr, ldr.lookup(".gnu.version_r", 0))
        }
        if elf_rel_type == ".rela" {
            let mutable sh = elfshname(".rela.plt")
            sh.section64.type = elf::SHT_RELA as uint32
            sh.section64.flags = elf::SHF_ALLOC as uint64
            sh.section64.entsize = ELF64_RELASIZE
            sh.section64.addralign = ctxt.target.arch.reg_size as uint64
            sh.link = elfshname(".dynsym")
            sh.info = elfshname(".plt")
            shsym(sh, ldr, ldr.lookup(".rela.plt", 0))
            sh = elfshname(".rela")
            sh.section64.type = elf::SHT_RELA as uint32
            sh.section64.flags = elf::SHF_ALLOC as uint64
            sh.section64.entsize = ELF64_RELASIZE
            sh.section64.addralign = 8
            sh.link = elfshname(".dynsym")
            shsym(sh, ldr, ldr.lookup(".rela", 0))
        } else {
            let mutable sh = elfshname(".rel.plt")
            sh.section64.type = elf::SHT_REL as uint32
            sh.section64.flags = elf::SHF_ALLOC as uint64
            sh.section64.entsize = ELF32_RELSIZE
            sh.section64.addralign = 4
            sh.link = elfshname(".dynsym")
            shsym(sh, ldr, ldr.lookup(".rel.plt", 0))
            sh = elfshname(".rel")
            sh.section64.type = elf::SHT_REL as uint32
            sh.section64.flags = elf::SHF_ALLOC as uint64
            sh.section64.entsize = ELF32_RELSIZE
            sh.section64.addralign = 4
            sh.link = elfshname(".dynsym")
            shsym(sh, ldr, ldr.lookup(".rel", 0))
        }
        if eh.machine as elf::Machine == elf::EM_PPC64 {
            let mutable sh = elfshname(".glink")
            sh.section64.type = elf::SHT_PROGBITS as uint32
            sh.section64.flags = (elf::SHF_ALLOC + elf::SHF_EXECINSTR) as uint64
            sh.section64.addralign = 4
            shsym(sh, ldr, ldr.lookup(".glink", 0))
        }
        sh = elfshname(".plt")
        sh.section64.type = elf::SHT_PROGBITS as uint32
        sh.section64.flags = (elf::SHF_ALLOC + elf::SHF_EXECINSTR) as uint64
        if eh.machine as elf::Machine == elf::EM_X86_64 {
            sh.section64.entsize = 16
        } else if eh.machine as elf::Machine == elf::EM_S390 {
            sh.section64.entsize = 32
        } else if eh.machine as elf::Machine == elf::EM_PPC64 {
            sh.section64.type = elf::SHT_NOBITS as uint32
            sh.section64.flags = (elf::SHF_ALLOC + elf::SHF_WRITE) as uint64
            sh.section64.entsize = 8
        } else {
            sh.section64.entsize = 4
        }
        sh.section64.addralign = sh.section64.entsize
        shsym(sh, ldr, ldr.lookup(".plt", 0))
        if eh.machine as elf::Machine != elf::EM_PPC64 {
            let mutable sh = elfshname(".got")
            sh.section64.type = elf::SHT_PROGBITS as uint32
            sh.section64.flags = (elf::SHF_ALLOC + elf::SHF_WRITE) as uint64
            sh.section64.entsize = ctxt.target.arch.reg_size as uint64
            sh.section64.addralign = ctxt.target.arch.reg_size as uint64
            shsym(sh, ldr, ldr.lookup(".got", 0))
            sh = elfshname(".got.plt")
            sh.section64.type = elf::SHT_PROGBITS as uint32
            sh.section64.flags = (elf::SHF_ALLOC + elf::SHF_WRITE) as uint64
            sh.section64.entsize = ctxt.target.arch.reg_size as uint64
            sh.section64.addralign = ctxt.target.arch.reg_size as uint64
            shsym(sh, ldr, ldr.lookup(".got.plt", 0))
        }
        sh = elfshname(".hash")
        sh.section64.type = elf::SHT_HASH as uint32
        sh.section64.flags = elf::SHF_ALLOC as uint64
        sh.section64.entsize = 4
        sh.section64.addralign = ctxt.target.arch.reg_size as uint64
        sh.link = elfshname(".dynsym")
        shsym(sh, ldr, ldr.lookup(".hash", 0))
        sh = elfshname(".dynamic")
        sh.section64.type = elf::SHT_DYNAMIC as uint32
        sh.section64.flags = (elf::SHF_ALLOC + elf::SHF_WRITE) as uint64
        sh.section64.entsize = 2 * (ctxt.target.arch.reg_size as uint64)
        sh.section64.addralign = ctxt.target.arch.reg_size as uint64
        sh.link = elfshname(".dynstr")
        shsym(sh, ldr, ldr.lookup(".dynamic", 0))
        let mutable ph = new_elf_phdr()
        ph.type = elf::PT_DYNAMIC
        ph.flags = elf::PF_R + elf::PF_W
        phsh(ph, sh)
        let mutable tlssize = 0 as uint64
        for sect in segdata.sections {
            if sect.name == ".tbss" {
                tlssize = sect.length
            }
        }
        if tlssize != 0 {
            let mutable ph = new_elf_phdr()
            ph.type = elf::PT_TLS
            ph.flags = elf::PF_R
            ph.memsz = tlssize
            ph.align = ctxt.target.arch.reg_size as uint64
        }
    }
    if ctxt.target.head_type == objabi::HLINUX or ctxt.target.head_type == objabi::HFREEBSD {
        let mutable ph = new_elf_phdr()
        ph.type = elf::PT_GNU_STACK
        ph.flags = elf::PF_W + elf::PF_R
        ph.align = ctxt.target.arch.reg_size as uint64
    } else if ctxt.target.head_type == objabi::HOPENBSD {
        let mutable ph = new_elf_phdr()
        ph.type = elf::PT_OPENBSD_NOBTCFI
        ph.flags = elf::PF_X
    } else if ctxt.target.head_type == objabi::HSOLARIS {
        let mutable ph = new_elf_phdr()
        ph.type = elf::PT_SUNWSTACK
        ph.flags = elf::PF_W + elf::PF_R
    }
    label 'elfobj:
    if ctxt.target.is_mips() {
        let mutable sh = elfshname(".MIPS.abiflags")
        sh.section64.type = elf::SHT_MIPS_ABIFLAGS as uint32
        sh.section64.flags = elf::SHF_ALLOC as uint64
        sh.section64.addralign = 8
        resoff -= elf_mips_abi_flags(sh, startva as uint64, resoff as uint64) as int64
        let mutable ph = new_elf_phdr()
        ph.type = elf::PT_MIPS_ABIFLAGS
        ph.flags = elf::PF_R
        phsh(ph, sh)
        sh = elfshname(".gnu.attributes")
        sh.section64.type = elf::SHT_GNU_ATTRIBUTES as uint32
        sh.section64.addralign = 1
        let mutable ldr = ctxt.loader
        shsym(sh, ldr, ldr.lookup(".gnu.attributes", 0))
    }
    if not (*flag_s) {
        elfshname(".symtab")
        elfshname(".strtab")
    }
    elfshname(".shstrtab")
    for sect in segtext.sections {
        elfshbits(ctxt.target.link_mode, sect)
    }
    for sect in segrodata.sections {
        elfshbits(ctxt.target.link_mode, sect)
    }
    for sect in segrelrodata.sections {
        elfshbits(ctxt.target.link_mode, sect)
    }
    for sect in segdata.sections {
        elfshbits(ctxt.target.link_mode, sect)
    }
    for sect in segdwarf.sections {
        elfshbits(ctxt.target.link_mode, sect)
    }
    if ctxt.target.link_mode == LINK_EXTERNAL {
        for sect in segtext.sections {
            elfshreloc(ctxt.target.arch, sect)
        }
        for sect in segrodata.sections {
            elfshreloc(ctxt.target.arch, sect)
        }
        for sect in segrelrodata.sections {
            elfshreloc(ctxt.target.arch, sect)
        }
        for sect in segdata.sections {
            elfshreloc(ctxt.target.arch, sect)
        }
        for si in dwarfp {
            let sect = ldr.sym_sect(si.sec_sym())
            elfshreloc(ctxt.target.arch, sect)
        }
        let mutable sh = elfshname(".note.GNU-stack")
        sh.section64.type = elf::SHT_PROGBITS as uint32
        sh.section64.addralign = 1
        sh.section64.flags = 0
    }
    elf_sort_shdrs(ctxt)
    let mutable sh = elfshname(".shstrtab")
    eh.shstrndx = elf_shdr_shnum(sh) as uint16
    let mutable shstrtab_len: uint32 = 0
    ctxt.out.seek_set(symo)
    if *flag_s {
        shstrtab_len = elf_write_shstrtab(ctxt)
    } else {
        asm_elf_sym(ctxt)
        ctxt.out.write(elfstrdat)
        shstrtab_len = elf_write_shstrtab(ctxt)
        if ctxt.target.is_external() {
            elf_emit_reloc(ctxt)
        }
    }
    ctxt.out.seek_set(0)
    let mutable shstroff: uint64 = 0
    if not (*flag_s) {
        let mutable sh = elfshname(".symtab")
        sh.section64.type = elf::SHT_SYMTAB as uint32
        sh.section64.off = symo as uint64
        sh.section64.size = sym_size as uint64
        sh.section64.addralign = ctxt.target.arch.reg_size as uint64
        sh.section64.entsize = 8 + 2 * (ctxt.target.arch.reg_size as uint64)
        sh.link = elfshname(".strtab")
        sh.section64.info = elfglobalsymndx as uint32
        sh = elfshname(".strtab")
        sh.section64.type = elf::SHT_STRTAB as uint32
        sh.section64.off = (symo as uint64) + (sym_size as uint64)
        sh.section64.size = elfstrdat.length() as uint64
        sh.section64.addralign = 1
        shstroff = sh.section64.off + sh.section64.size
    } else {
        shstroff = symo as uint64
    }
    sh = elfshname(".shstrtab")
    sh.section64.type = elf::SHT_STRTAB as uint32
    sh.section64.off = shstroff
    sh.section64.size = shstrtab_len as uint64
    sh.section64.addralign = 1
    eh.ident[..].copy_from(elf::ELFMAG)
    let mutable osabi: elf::OSABI = 0
    when ctxt.target.head_type is {
        objabi::HFREEBSD => {
            osabi = elf::ELFOSABI_FREEBSD
        }
        objabi::HNETBSD => {
            osabi = elf::ELFOSABI_NETBSD
        }
        objabi::HOPENBSD => {
            osabi = elf::ELFOSABI_OPENBSD
        }
        objabi::HDRAGONFLY => {
            osabi = elf::ELFOSABI_NONE
        }
    }
    eh.ident[elf::EI_OSABI] = osabi as byte
    if elf64 {
        eh.ident[elf::EI_CLASS] = elf::ELFCLASS64 as byte
    } else {
        eh.ident[elf::EI_CLASS] = elf::ELFCLASS32 as byte
    }
    if ctxt.target.arch.byte_order == binary::big_endian {
        eh.ident[elf::EI_DATA] = elf::ELFDATA2_MSB as byte
    } else {
        eh.ident[elf::EI_DATA] = elf::ELFDATA2_LSB as byte
    }
    eh.ident[elf::EI_VERSION] = elf::EV_CURRENT as byte
    if ctxt.target.link_mode == LINK_EXTERNAL {
        eh.type = elf::ET_REL as uint16
    } else if ctxt.target.build_mode == BUILD_MODE_PIE {
        eh.type = elf::ET_DYN as uint16
    } else {
        eh.type = elf::ET_EXEC as uint16
    }
    if ctxt.target.link_mode != LINK_EXTERNAL {
        eh.entry = entryvalue(ctxt) as uint64
    }
    eh.version = elf::EV_CURRENT as uint32
    if pph != nil {
        pph.filesz = (eh.phnum as uint64) * (eh.phentsize as uint64)
        pph.memsz = pph.filesz
    }
    if shdr.length() >= 0xffff {
        errorf("too many ELF sections")
    }
    eh.shnum = shdr.length() as uint16
    ctxt.out.seek_set(0)
    let mutable a = 0 as int64
    a += elfwritehdr(ctxt.out) as int64
    a += elfwritephdrs(ctxt.out) as int64
    a += elfwriteshdrs(ctxt.out) as int64
    if not (*flag_d) {
        a += elfwriteinterp(ctxt.out) as int64
    }
    if ctxt.target.is_mips() {
        a += elf_write_mips_abi_flags(ctxt) as int64
    }
    if ctxt.target.link_mode != LINK_EXTERNAL {
        if ctxt.target.head_type == objabi::HNETBSD {
            a += elfwritenetbsdsig(ctxt.out) as int64
        }
        if ctxt.target.head_type == objabi::HOPENBSD {
            a += elfwriteopenbsdsig(ctxt.out) as int64
        }
        if ctxt.target.head_type == objabi::HFREEBSD {
            a += elfwritefreebsdsig(ctxt.out) as int64
        }
        if buildinfo.length() > 0 {
            a += elfwritebuildinfo(ctxt.out) as int64
        }
        if *flag_buildid != "" {
            a += elfwritegobuildid(ctxt.out) as int64
        }
    }
    if *flag_race and ctxt.target.is_netbsd() {
        a += elfwritenetbsdpax(ctxt.out) as int64
    }
    if a > elfreserve {
        errorf("ELFRESERVE too small: %d > %d with %d text sections", a, elfreserve, numtext)
    }
    if a > headr as int64 {
        errorf("HEADR too small: %d > %d with %d text sections", a, headr, numtext)
    }
}

function elfadddynsym(mutable ldr: &loader::Loader, target: &Target, syms: &ArchSyms, s: loader::Sym) {
    ldr.set_sym_dynid(s, nelfsym as int32)
    nelfsym += 1
    let mutable d = ldr.make_symbol_updater(syms.dyn_sym)
    let name = ldr.sym_extname(s)
    let mutable dstru = ldr.make_symbol_updater(syms.dyn_str)
    let st = ldr.sym_type(s)
    let cgoe_static = ldr.attr_cgo_export_static(s)
    let cgoe_dynamic = ldr.attr_cgo_export_dynamic(s)
    let cgoexp = cgoe_static or cgoe_dynamic
    d.add_uint32(target.arch, dstru.addstring(name) as uint32)
    if elf64 {
        let mutable t: uint8 = 0
        if cgoexp and st.is_text() {
            t = elf::st_info(elf::STB_GLOBAL, elf::STT_FUNC)
        } else {
            t = elf::st_info(elf::STB_GLOBAL, elf::STT_OBJECT)
        }
        d.add_uint8(t)
        d.add_uint8(0)
        if st == sym::SDYNIMPORT {
            d.add_uint16(target.arch, elf::SHN_UNDEF as uint16)
        } else {
            d.add_uint16(target.arch, 1)
        }
        if st == sym::SDYNIMPORT {
            d.add_uint64(target.arch, 0)
        } else {
            d.add_addr_plus(target.arch, s, 0)
        }
        d.add_uint64(target.arch, ldr.data(s).length() as uint64)
        let dil = ldr.sym_dynimplib(s)
        if not cgoe_dynamic and dil != "" and not seenlib[dil] {
            let du = ldr.make_symbol_updater(syms.dynamic)
            elfwritedynent(target.arch, du, elf::DT_NEEDED, dstru.addstring(dil) as uint64)
            seenlib[dil] = true
        }
    } else {
        if st == sym::SDYNIMPORT {
            d.add_uint32(target.arch, 0)
        } else {
            d.add_addr_plus(target.arch, s, 0)
        }
        d.add_uint32(target.arch, ldr.data(s).length() as uint32)
        let mutable t: uint8 = 0
        if target.arch.family == sys::I386 and cgoexp and st.is_text() {
            t = elf::st_info(elf::STB_GLOBAL, elf::STT_FUNC)
        } else if target.arch.family == sys::ARM and cgoe_dynamic and st.is_text() {
            t = elf::st_info(elf::STB_GLOBAL, elf::STT_FUNC)
        } else {
            t = elf::st_info(elf::STB_GLOBAL, elf::STT_OBJECT)
        }
        d.add_uint8(t)
        d.add_uint8(0)
        if st == sym::SDYNIMPORT {
            d.add_uint16(target.arch, elf::SHN_UNDEF as uint16)
        } else {
            d.add_uint16(target.arch, 1)
        }
    }
}
