// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package loadmacho implements a Mach-O file reader.

// Translated from go1.27.5 src/cmd/link/internal/loadmacho/ldmacho.go
module loadmacho

import bytes
import cmd.internal.bio
import cmd.internal.objabi
import cmd.internal.sys
import cmd.link.internal.loader
import cmd.link.internal.sym
import encoding.binary
import fmt

export const MACHO_X86_64_RELOC_UNSIGNED = 0

export const MACHO_X86_64_RELOC_SIGNED = 1

export const MACHO_ARM64_RELOC_ADDEND = 10

struct LdMachoObj {
    f: &bio::Reader,
    base: int64,
    length: int64,
    is64: boolean,
    name: string,
    e: binary::ByteOrder,
    cputype: uint,
    subcputype: uint,
    filetype: uint32,
    flags: uint32,
    cmd: [LdMachoCmd],
    ncmd: uint,
}

struct LdMachoCmd {
    type_: integer,
    off: uint32,
    size: uint32,
    seg: LdMachoSeg,
    sym: LdMachoSymtab,
    dsym: LdMachoDysymtab,
}

struct LdMachoSeg {
    name: string,
    vmaddr: uint64,
    vmsize: uint64,
    fileoff: uint32,
    filesz: uint32,
    maxprot: uint32,
    initprot: uint32,
    nsect: uint32,
    flags: uint32,
    sect: [LdMachoSect],
}

struct LdMachoSect {
    name: string,
    segname: string,
    addr: uint64,
    size: uint64,
    off: uint32,
    align: uint32,
    reloff: uint32,
    nreloc: uint32,
    flags: uint32,
    res1: uint32,
    res2: uint32,
    sym: loader::Sym,
    rel: [LdMachoRel],
}

struct LdMachoRel {
    addr: uint32,
    symnum: uint32,
    pcrel: uint8,
    length: uint8,
    extrn: uint8,
    type_: uint8,
    scattered: uint8,
    value: uint32,
}

struct LdMachoSymtab {
    symoff: uint32,
    nsym: uint32,
    stroff: uint32,
    strsize: uint32,
    str: [byte],
    sym: [LdMachoSym],
}

struct LdMachoSym {
    name: string,
    type_: uint8,
    sectnum: uint8,
    desc: uint16,
    kind: int8,
    value: uint64,
    sym: loader::Sym,
}

struct LdMachoDysymtab {
    ilocalsym: uint32,
    nlocalsym: uint32,
    iextdefsym: uint32,
    nextdefsym: uint32,
    iundefsym: uint32,
    nundefsym: uint32,
    tocoff: uint32,
    ntoc: uint32,
    modtaboff: uint32,
    nmodtab: uint32,
    extrefsymoff: uint32,
    nextrefsyms: uint32,
    indirectsymoff: uint32,
    nindirectsyms: uint32,
    extreloff: uint32,
    nextrel: uint32,
    locreloff: uint32,
    nlocrel: uint32,
    indir: [uint32],
}

export const N_EXT = 0x01

export const N_TYPE = 0x1e

export const N_STAB = 0xe0

export const N_WEAK_REF = 0x40

export const N_WEAK_DEF = 0x80

export const LD_MACHO_CPU_VAX = 1

export const LD_MACHO_CPU68000 = 6

export const LD_MACHO_CPU386 = 7

export const LD_MACHO_CPU_AMD64 = (1 << 24) | 7

export const LD_MACHO_CPU_MIPS = 8

export const LD_MACHO_CPU98000 = 10

export const LD_MACHO_CPU_HPPA = 11

export const LD_MACHO_CPU_ARM = 12

export const LD_MACHO_CPU_ARM64 = (1 << 24) | 12

export const LD_MACHO_CPU88000 = 13

export const LD_MACHO_CPU_SPARC = 14

export const LD_MACHO_CPU860 = 15

export const LD_MACHO_CPU_ALPHA = 16

export const LD_MACHO_CPU_POWER = 18

export const LD_MACHO_CMD_SEGMENT = 1

export const LD_MACHO_CMD_SYMTAB = 2

export const LD_MACHO_CMD_SYMSEG = 3

export const LD_MACHO_CMD_THREAD = 4

export const LD_MACHO_CMD_DYSYMTAB = 11

export const LD_MACHO_CMD_SEGMENT64 = 25

export const LD_MACHO_FILE_OBJECT = 1

export const LD_MACHO_FILE_EXECUTABLE = 2

export const LD_MACHO_FILE_FVMLIB = 3

export const LD_MACHO_FILE_CORE = 4

export const LD_MACHO_FILE_PRELOAD = 5

function unpackcmd(mutable p: [byte], m: &LdMachoObj, mutable c: &LdMachoCmd, type_: uint, sz: uint) -> integer {
    let e4 = m.e.uint32
    let e8 = m.e.uint64
    c.type_ = type_ as integer
    c.size = sz as uint32
    when type_ is {
        LD_MACHO_CMD_SEGMENT => {
            if sz < 56 {
                return -1
            }
            c.seg.name = cstring(p[8..<24])
            c.seg.vmaddr = e4(p[24..]) as uint64
            c.seg.vmsize = e4(p[28..]) as uint64
            c.seg.fileoff = e4(p[32..])
            c.seg.filesz = e4(p[36..])
            c.seg.maxprot = e4(p[40..])
            c.seg.initprot = e4(p[44..])
            c.seg.nsect = e4(p[48..])
            c.seg.flags = e4(p[52..])
            c.seg.sect = ([LdMachoSect])::with_length(c.seg.nsect)
            if sz as uint32 < 56 + c.seg.nsect * 68 {
                return -1
            }
            p = p[56..]
            let mutable s: &LdMachoSect = nil
            {
                let mutable i = 0
                while i as uint32 < c.seg.nsect {
                    s = &c.seg.sect[i]
                    s.name = cstring(p[0..<16])
                    s.segname = cstring(p[16..<32])
                    s.addr = e4(p[32..]) as uint64
                    s.size = e4(p[36..]) as uint64
                    s.off = e4(p[40..])
                    s.align = e4(p[44..])
                    s.reloff = e4(p[48..])
                    s.nreloc = e4(p[52..])
                    s.flags = e4(p[56..])
                    s.res1 = e4(p[60..])
                    s.res2 = e4(p[64..])
                    p = p[68..]
                    i += 1
                }
            }
        }
        LD_MACHO_CMD_SEGMENT64 => {
            if sz < 72 {
                return -1
            }
            c.seg.name = cstring(p[8..<24])
            c.seg.vmaddr = e8(p[24..])
            c.seg.vmsize = e8(p[32..])
            c.seg.fileoff = e8(p[40..]) as uint32
            c.seg.filesz = e8(p[48..]) as uint32
            c.seg.maxprot = e4(p[56..])
            c.seg.initprot = e4(p[60..])
            c.seg.nsect = e4(p[64..])
            c.seg.flags = e4(p[68..])
            c.seg.sect = ([LdMachoSect])::with_length(c.seg.nsect)
            if sz as uint32 < 72 + c.seg.nsect * 80 {
                return -1
            }
            p = p[72..]
            let mutable s: &LdMachoSect = nil
            {
                let mutable i = 0
                while i as uint32 < c.seg.nsect {
                    s = &c.seg.sect[i]
                    s.name = cstring(p[0..<16])
                    s.segname = cstring(p[16..<32])
                    s.addr = e8(p[32..])
                    s.size = e8(p[40..])
                    s.off = e4(p[48..])
                    s.align = e4(p[52..])
                    s.reloff = e4(p[56..])
                    s.nreloc = e4(p[60..])
                    s.flags = e4(p[64..])
                    s.res1 = e4(p[68..])
                    s.res2 = e4(p[72..])
                    p = p[80..]
                    i += 1
                }
            }
        }
        LD_MACHO_CMD_SYMTAB => {
            if sz < 24 {
                return -1
            }
            c.sym.symoff = e4(p[8..])
            c.sym.nsym = e4(p[12..])
            c.sym.stroff = e4(p[16..])
            c.sym.strsize = e4(p[20..])
        }
        LD_MACHO_CMD_DYSYMTAB => {
            if sz < 80 {
                return -1
            }
            c.dsym.ilocalsym = e4(p[8..])
            c.dsym.nlocalsym = e4(p[12..])
            c.dsym.iextdefsym = e4(p[16..])
            c.dsym.nextdefsym = e4(p[20..])
            c.dsym.iundefsym = e4(p[24..])
            c.dsym.nundefsym = e4(p[28..])
            c.dsym.tocoff = e4(p[32..])
            c.dsym.ntoc = e4(p[36..])
            c.dsym.modtaboff = e4(p[40..])
            c.dsym.nmodtab = e4(p[44..])
            c.dsym.extrefsymoff = e4(p[48..])
            c.dsym.nextrefsyms = e4(p[52..])
            c.dsym.indirectsymoff = e4(p[56..])
            c.dsym.nindirectsyms = e4(p[60..])
            c.dsym.extreloff = e4(p[64..])
            c.dsym.nextrel = e4(p[68..])
            c.dsym.locreloff = e4(p[72..])
            c.dsym.nlocrel = e4(p[76..])
        }
        _ => {
            return -1
        }
    }
    return 0
}

function macholoadrel(mutable m: &LdMachoObj, mutable sect: &LdMachoSect) -> integer {
    if sect.rel != nil or sect.nreloc == 0 {
        return 0
    }
    let mutable rel = ([LdMachoRel])::with_length(sect.nreloc)
    m.f.must_seek(m.base + (sect.reloff as int64), 0)
    let (buf, _, err) = m.f.slice((sect.nreloc * 8) as uint64)
    if err != nil {
        return -1
    }
    {
        let mutable i = 0 as uint32
        while i < sect.nreloc {
            let mutable r = &rel[i]
            let p = buf[i * 8..]
            r.addr = m.e.uint32(p)
            if r.addr & 0x80000000 != 0 {
                r.scattered = 1
                let mutable v = r.addr >> 24
                r.addr &= 0xFFFFFF
                r.type_ = (v & 0xF) as uint8
                v >>= 4
                r.length = 1 << (v & 3)
                v >>= 2
                r.pcrel = (v & 1) as uint8
                r.value = m.e.uint32(p[4..])
            } else {
                let mutable v = m.e.uint32(p[4..])
                r.symnum = v & 0xFFFFFF
                v >>= 24
                r.pcrel = (v & 1) as uint8
                v >>= 1
                r.length = 1 << (v & 3)
                v >>= 2
                r.extrn = (v & 1) as uint8
                v >>= 1
                r.type_ = v as uint8
            }
            i += 1
        }
    }
    sect.rel = rel
    return 0
}

function macholoaddsym(mutable m: &LdMachoObj, mutable d: &LdMachoDysymtab) -> integer {
    let n = d.nindirectsyms as integer
    m.f.must_seek(m.base + (d.indirectsymoff as int64), 0)
    let (p, _, err) = m.f.slice((n * 4) as uint64)
    if err != nil {
        return -1
    }
    d.indir = ([uint32])::with_length(n)
    {
        let mutable i = 0
        while i < n {
            d.indir[i] = m.e.uint32(p[4 * i..])
            i += 1
        }
    }
    return 0
}

function macholoadsym(mutable m: &LdMachoObj, mutable symtab: &LdMachoSymtab) -> integer {
    if symtab.sym != nil {
        return 0
    }
    m.f.must_seek(m.base + (symtab.stroff as int64), 0)
    let (strbuf, _, mutable err) = m.f.slice(symtab.strsize as uint64)
    if err != nil {
        return -1
    }
    let mutable symsize = 12
    if m.is64 {
        symsize = 16
    }
    let n = (symtab.nsym * (symsize as uint32)) as integer
    m.f.must_seek(m.base + (symtab.symoff as int64), 0)
    let mutable symbuf: [byte] = nil
    (symbuf, _, err) = m.f.slice(n as uint64)
    if err != nil {
        return -1
    }
    let mutable sym = ([LdMachoSym])::with_length(symtab.nsym)
    let mutable p = symbuf
    {
        let mutable i = 0 as uint32
        while i < symtab.nsym {
            let mutable s = &sym[i]
            let v = m.e.uint32(p)
            if v >= symtab.strsize {
                return -1
            }
            s.name = cstring(strbuf[v..])
            s.type_ = p[4]
            s.sectnum = p[5]
            s.desc = m.e.uint16(p[6..])
            if m.is64 {
                s.value = m.e.uint64(p[8..])
            } else {
                s.value = m.e.uint32(p[8..]) as uint64
            }
            p = p[symsize..]
            i += 1
        }
    }
    symtab.str = strbuf
    symtab.sym = sym
    return 0
}

// load the Mach-O file pn from f.
// Symbols are written into syms, and a slice of the text symbols is returned.
export function load(mutable l: &loader::Loader, arch: &sys::Arch, local_sym_version: integer, mutable f: &bio::Reader, pkg: string, length: int64, pn: string) -> ([loader::Sym], Error) {
    let mutable textp: [loader::Sym] = nil
    let mutable err: Error = nil
    let errorf = function(str: string, args: [any]...) -> ([loader::Sym], Error) {
        return (nil, fmt::errorf("loadmacho: %v: %v", pn, fmt::sprintf(str, args...)))
    }
    let base = f.offset()
    let mutable hdr: [byte] = nil
    (hdr, _, err) = f.slice(7 * 4)
    if err != nil {
        return errorf("reading hdr: %v", err)
    }
    let mutable e: binary::ByteOrder = nil
    if binary::big_endian.uint32(hdr[..]) & ~(1 as uint32) == 0xFEEDFACE {
        e = binary::big_endian
    } else if binary::little_endian.uint32(hdr[..]) & ~(1 as uint32) == 0xFEEDFACE {
        e = binary::little_endian
    } else {
        return errorf("bad magic - not mach-o file")
    }
    let is64 = e.uint32(hdr[..]) == 0xFEEDFACF
    let ncmd = e.uint32(hdr[4 * 4..])
    let cmdsz = e.uint32(hdr[5 * 4..])
    if ncmd > 0x10000 or cmdsz >= 0x01000000 {
        return errorf("implausible mach-o header ncmd=%d cmdsz=%d", ncmd, cmdsz)
    }
    if is64 {
        f.must_seek(4, 1)
    }
    let mutable m = &LdMachoObj {
        f: f,
        e: e,
        cputype: e.uint32(hdr[1 * 4..]) as uint,
        subcputype: e.uint32(hdr[2 * 4..]) as uint,
        filetype: e.uint32(hdr[3 * 4..]),
        ncmd: ncmd as uint,
        flags: e.uint32(hdr[6 * 4..]),
        is64: is64,
        base: base,
        length: length,
        name: pn,
    }
    when arch.family is {
        sys::AMD64 => {
            if e != binary::little_endian or m.cputype != LD_MACHO_CPU_AMD64 {
                return errorf("mach-o object but not amd64")
            }
        }
        sys::ARM64 => {
            if e != binary::little_endian or m.cputype != LD_MACHO_CPU_ARM64 {
                return errorf("mach-o object but not arm64")
            }
        }
        _ => {
            return errorf("mach-o %s unimplemented", arch.name)
        }
    }
    m.cmd = ([LdMachoCmd])::with_length(ncmd)
    let mutable cmdp: [byte] = nil
    (cmdp, _, err) = f.slice(cmdsz as uint64)
    if err != nil {
        return errorf("reading cmds: %v", err)
    }
    let mutable c: &LdMachoCmd = nil
    let mutable symtab: &LdMachoSymtab = nil
    let mutable dsymtab: &LdMachoDysymtab = nil
    let mutable off = hdr.length() as uint32
    {
        let mutable i = 0 as uint32
        while i < ncmd {
            let ty = e.uint32(cmdp)
            let sz = e.uint32(cmdp[4..])
            m.cmd[i].off = off
            unpackcmd(cmdp, m, &m.cmd[i], ty as uint, sz as uint)
            cmdp = cmdp[sz..]
            off += sz
            if ty == LD_MACHO_CMD_SYMTAB {
                if symtab != nil {
                    return errorf("multiple symbol tables")
                }
                symtab = &m.cmd[i].sym
                macholoadsym(m, symtab)
            }
            if ty == LD_MACHO_CMD_DYSYMTAB {
                dsymtab = &m.cmd[i].dsym
                macholoaddsym(m, dsymtab)
            }
            if (is64 and ty == LD_MACHO_CMD_SEGMENT64) or (not is64 and ty == LD_MACHO_CMD_SEGMENT) {
                if c != nil {
                    return errorf("multiple load commands")
                }
                c = &m.cmd[i]
            }
            i += 1
        }
    }
    if c == nil {
        return errorf("no load command")
    }
    if symtab == nil {
        return (textp, err)
    }
    if (c.seg.fileoff + c.seg.filesz) as int64 >= length {
        return errorf("load segment out of range")
    }
    f.must_seek(m.base + (c.seg.fileoff as int64), 0)
    let mutable dat: [byte] = nil
    let mutable read_only: boolean = false
    (dat, read_only, err) = f.slice(c.seg.filesz as uint64)
    if err != nil {
        return errorf("cannot load object data: %v", err)
    }
    {
        let mutable i = 0 as uint32
        while i < c.seg.nsect {
            let mutable sect = &c.seg.sect[i]
            if sect.segname != "__TEXT" and sect.segname != "__DATA" {
                i += 1
                continue
            }
            if sect.name == "__eh_frame" {
                i += 1
                continue
            }
            let name = fmt::sprintf("%s(%s/%s)", pkg, sect.segname, sect.name)
            let s = l.lookup_or_create_sym(name, local_sym_version)
            let mutable bld = l.make_symbol_updater(s)
            if bld.type() != 0 {
                return errorf("duplicate %s/%s", sect.segname, sect.name)
            }
            if sect.flags & 0xff == 1 {
                bld.set_data(([byte])::with_length(sect.size))
            } else {
                bld.set_read_only(read_only)
                bld.set_data(dat[sect.addr - c.seg.vmaddr..][..<sect.size])
            }
            bld.set_size(bld.data().length() as int64)
            if sect.align != 0 {
                bld.set_align(1 << sect.align)
            }
            if sect.segname == "__TEXT" {
                if sect.name == "__text" {
                    bld.set_type(sym::STEXT)
                } else {
                    bld.set_type(sym::SRODATA)
                }
            } else {
                if sect.name == "__bss" {
                    bld.set_type(sym::SNOPTRBSS)
                    bld.set_data(nil)
                } else {
                    bld.set_type(sym::SNOPTRDATA)
                }
            }
            sect.sym = s
            i += 1
        }
    }
    {
        let mutable i = 0 as uint32
        while i < symtab.nsym {
            let mutable machsym = &symtab.sym[i]
            if machsym.type_ & N_STAB != 0 {
                i += 1
                continue
            }
            let mutable name = machsym.name
            if name[0] == '_' and name[1] != '\x00' {
                name = name[1..]
            }
            let mutable v = 0
            if machsym.type_ & N_EXT == 0 {
                v = local_sym_version
            }
            let s = l.lookup_or_create_cgo_export(name, v)
            if machsym.type_ & N_EXT == 0 {
                l.set_attr_duplicate_ok(s, true)
            }
            if machsym.desc & (N_WEAK_REF | N_WEAK_DEF) != 0 {
                l.set_attr_duplicate_ok(s, true)
                if machsym.desc & N_WEAK_REF != 0 {
                    l.set_sym_weak_binding(s, true)
                }
            }
            machsym.sym = s
            if machsym.sectnum == 0 {
                i += 1
                continue
            }
            if machsym.sectnum as uint32 > c.seg.nsect {
                return errorf("reference to invalid section %d", machsym.sectnum)
            }
            let sect = &c.seg.sect[machsym.sectnum - 1]
            let mutable bld = l.make_symbol_updater(s)
            let outer = sect.sym
            if outer == 0 {
                i += 1
                continue
            }
            {
                let osym = l.outer_sym(s)
                if osym != 0 {
                    if l.attr_duplicate_ok(s) {
                        i += 1
                        continue
                    }
                    return errorf("duplicate symbol reference: %s in both %s and %s", l.sym_name(s), l.sym_name(osym), l.sym_name(sect.sym))
                }
            }
            bld.set_type(l.sym_type(outer))
            if l.sym_size(outer) != 0 {
                l.add_interior_sym(outer, s)
            }
            bld.set_value((machsym.value - sect.addr) as int64)
            if not l.attr_cgo_export_dynamic(s) {
                bld.set_dynimplib("")
            }
            if l.sym_type(outer).is_text() {
                if bld.external() and not bld.duplicate_ok() {
                    return errorf("%v: duplicate symbol definition", s)
                }
                bld.set_external(true)
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i as uint32 < c.seg.nsect {
            let sect = &c.seg.sect[i]
            let s = sect.sym
            if s == 0 {
                i += 1
                continue
            }
            let mutable bld = l.make_symbol_updater(s)
            if bld.sub_sym() != 0 {
                bld.sort_sub()
                {
                    let mutable s1 = bld.sub()
                    while s1 != 0 {
                        let mutable s1_bld = l.make_symbol_updater(s1)
                        {
                            let sub = l.sub_sym(s1)
                            if sub != 0 {
                                s1_bld.set_size(l.sym_value(sub) - l.sym_value(s1))
                            } else {
                                let dlen = l.data(s).length() as int64
                                s1_bld.set_size(l.sym_value(s) + dlen - l.sym_value(s1))
                            }
                        }
                        s1 = l.sub_sym(s1)
                    }
                }
            }
            if bld.type().is_text() {
                if bld.on_list() {
                    return errorf("symbol %s listed multiple times", bld.name())
                }
                bld.set_on_list(true)
                textp = textp.appending(s)
                {
                    let mutable s1 = bld.sub()
                    while s1 != 0 {
                        if l.attr_on_list(s1) {
                            return errorf("symbol %s listed multiple times", l.sym_name(s1))
                        }
                        l.set_attr_on_list(s1, true)
                        textp = textp.appending(s1)
                        s1 = l.sub_sym(s1)
                    }
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i as uint32 < c.seg.nsect {
            let mutable sect = &c.seg.sect[i]
            let s = sect.sym
            if s == 0 {
                i += 1
                continue
            }
            macholoadrel(m, sect)
            if sect.rel == nil {
                i += 1
                continue
            }
            let mutable sb = l.make_symbol_updater(sect.sym)
            let mutable r_add: int64 = 0
            {
                let mutable j = 0 as uint32
                while j < sect.nreloc {
                    let mutable r_off: int32 = 0
                    let mutable r_size: uint8 = 0
                    let mutable r_type: objabi::RelocType = 0
                    let mutable r_sym: loader::Sym = 0
                    let rel = &sect.rel[j]
                    if rel.scattered != 0 {
                        return errorf("%v: unexpected scattered relocation", s)
                    }
                    if arch.family == sys::ARM64 and rel.type_ == MACHO_ARM64_RELOC_ADDEND {
                        r_add = ((rel.symnum as int64) << 40) >> 40
                        j += 1
                        continue
                    }
                    r_size = rel.length
                    r_type = objabi::MACHO_RELOC_OFFSET + ((rel.type_ as objabi::RelocType) << 1) + (rel.pcrel as objabi::RelocType)
                    r_off = rel.addr as int32
                    let p = l.data(s)
                    if arch.family == sys::AMD64 {
                        if rel.extrn == 0 and rel.type_ == MACHO_X86_64_RELOC_SIGNED {
                            let secaddr = c.seg.sect[rel.symnum - 1].addr
                            r_add = ((((e.uint32(p[r_off..]) as int32 as int64) + (r_off as int64) + 4) as uint64) - secaddr) as int64
                        } else {
                            r_add = e.uint32(p[r_off..]) as int32 as int64
                        }
                    }
                    if arch.family == sys::AMD64 and rel.extrn == 0 and rel.type_ == MACHO_X86_64_RELOC_UNSIGNED {
                        let secaddr = c.seg.sect[rel.symnum - 1].addr
                        r_add -= secaddr as int64
                    }
                    if rel.extrn == 0 {
                        if rel.symnum < 1 or rel.symnum > c.seg.nsect {
                            return errorf("invalid relocation: section reference out of range %d vs %d", rel.symnum, c.seg.nsect)
                        }
                        r_sym = c.seg.sect[rel.symnum - 1].sym
                        if r_sym == 0 {
                            return errorf("invalid relocation: %s", c.seg.sect[rel.symnum - 1].name)
                        }
                    } else {
                        if rel.symnum >= symtab.nsym {
                            return errorf("invalid relocation: symbol reference out of range")
                        }
                        r_sym = symtab.sym[rel.symnum].sym
                    }
                    let (mutable r, _) = sb.add_rel(r_type)
                    r.reloc.set_off(r_off)
                    r.reloc.set_siz(r_size)
                    r.set_sym(r_sym)
                    r.reloc.set_add(r_add)
                    r_add = 0
                    j += 1
                }
            }
            i += 1
        }
    }
    return (textp, nil)
}

function cstring(mutable x: [byte]) -> string {
    let i = bytes::index_byte(x, '\x00')
    if i >= 0 {
        x = x[..<i]
    }
    return x as string
}
