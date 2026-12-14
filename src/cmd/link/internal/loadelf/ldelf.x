// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package loadelf implements an ELF file reader.

// Translated from go1.27.5 src/cmd/link/internal/loadelf/ldelf.go
module loadelf

import bytes
import cmd.internal.bio
import cmd.internal.objabi
import cmd.internal.sys
import cmd.link.internal.loader
import cmd.link.internal.sym
import debug.elf
import encoding.binary
import fmt
import io
import log
import strings

export const SHT_ARM_ATTRIBUTES = 0x70000003

export struct ElfSect {
    name: string,
    nameoff: uint32,
    type_: elf::SectionType,
    flags: elf::SectionFlag,
    addr: uint64,
    off: uint64,
    size: uint64,
    link: uint32,
    info: uint32,
    align: uint64,
    entsize: uint64,
    base: [byte],
    read_only_mem: boolean,
    sym: loader::Sym,
}

export struct ElfObj {
    f: &bio::Reader,
    base: int64,
    length: int64,
    is64: integer,
    name: string,
    e: binary::ByteOrder,
    sect: [ElfSect],
    nsect: uint,
    nsymtab: integer,
    symtab: &ElfSect,
    symstr: &ElfSect,
    type_: uint32,
    machine: uint32,
    version: uint32,
    entry: uint64,
    phoff: uint64,
    shoff: uint64,
    flags: uint32,
    ehsize: uint32,
    phentsize: uint32,
    phnum: uint32,
    shentsize: uint32,
    shnum: uint32,
    shstrndx: uint32,
}

export struct ElfSym {
    name: string,
    value: uint64,
    size: uint64,
    bind: elf::SymBind,
    type_: elf::SymType,
    other: uint8,
    shndx: elf::SectionIndex,
    sym: loader::Sym,
}

export const TAG_FILE = 1

export const TAG_CPU_NAME = 4

export const TAG_CPU_RAW_NAME = 5

export const TAG_COMPATIBILITY = 32

export const TAG_NO_DEFAULTS = 64

export const TAG_ALSO_COMPATIBLE_WITH = 65

export const TAG_ABIVFP_ARGS = 28

struct ElfAttribute {
    tag: uint64,
    sval: string,
    ival: uint64,
}

struct ElfAttributeList {
    data: [byte],
    err: Error,
}

function (mutable a: &ElfAttributeList).string() -> string {
    if a.err != nil {
        return ""
    }
    let nul = bytes::index_byte(a.data, 0)
    if nul < 0 {
        a.err = io::eof
        return ""
    }
    let s = a.data[..<nul] as string
    a.data = a.data[nul + 1..]
    return s
}

function (mutable a: &ElfAttributeList).uleb128() -> uint64 {
    if a.err != nil {
        return 0
    }
    let (v, size) = binary::uvarint(a.data)
    a.data = a.data[size..]
    return v
}

// Read an elfAttribute from the list following the rules used on ARM systems.
function (mutable a: &ElfAttributeList).arm_attr() -> ElfAttribute {
    let mutable attr = ElfAttribute { tag: a.uleb128() }
    when {
        attr.tag == TAG_COMPATIBILITY => {
            attr.ival = a.uleb128()
            attr.sval = a.string()
        }
        attr.tag == TAG_NO_DEFAULTS => {
        }
        attr.tag == TAG_ALSO_COMPATIBLE_WITH => {
            attr.sval = a.string()
        }
        attr.tag == TAG_CPU_NAME or attr.tag == TAG_CPU_RAW_NAME or (attr.tag >= 32 and attr.tag & 1 != 0) => {
            attr.sval = a.string()
        }
        _ => {
            attr.ival = a.uleb128()
        }
    }
    return attr
}

function (a: &ElfAttributeList).done() -> boolean {
    if a.err != nil or a.data.length() == 0 {
        return true
    }
    return false
}

// Look for the attribute that indicates the object uses the hard-float ABI (a
// file-level attribute with tag Tag_VFP_arch and value 1). Unfortunately the
// format used means that we have to parse all of the file-level attributes to
// find the one we are looking for. This format is slightly documented in "ELF
// for the ARM Architecture" but mostly this is derived from reading the source
// to gold and readelf.
function parse_arm_attributes(e: binary::ByteOrder, mutable data: [byte]) -> (boolean, uint32, Error) {
    let mutable found: boolean = false
    let mutable ehdr_flags: uint32 = 0
    found = false
    if data[0] != 'A' {
        return (false, 0, fmt::errorf(".ARM.attributes has unexpected format %c\n", data[0]))
    }
    data = data[1..]
    while data.length() != 0 {
        let sectionlength = e.uint32(data)
        let mutable sectiondata = data[4..<sectionlength]
        data = data[sectionlength..]
        let nul_index = bytes::index_byte(sectiondata, 0)
        if nul_index < 0 {
            return (false, 0, fmt::errorf("corrupt .ARM.attributes (section name not NUL-terminated)\n"))
        }
        let name = sectiondata[..<nul_index] as string
        sectiondata = sectiondata[nul_index + 1..]
        if name != "aeabi" {
            continue
        }
        while sectiondata.length() != 0 {
            let (subsectiontag, sz) = binary::uvarint(sectiondata)
            let subsectionsize = e.uint32(sectiondata[sz..])
            let subsectiondata = sectiondata[sz + 4..<subsectionsize]
            sectiondata = sectiondata[subsectionsize..]
            if subsectiontag != TAG_FILE {
                continue
            }
            let mutable attr_list = ElfAttributeList { data: subsectiondata }
            while not attr_list.done() {
                let attr = attr_list.arm_attr()
                if attr.tag == TAG_ABIVFP_ARGS and attr.ival == 1 {
                    found = true
                    ehdr_flags = 0x5000402
                }
            }
            if attr_list.err != nil {
                return (false, 0, fmt::errorf("could not parse .ARM.attributes\n"))
            }
        }
    }
    return (found, ehdr_flags, nil)
}

// load loads the ELF file pn from f.
// Symbols are installed into the loader, and a slice of the text symbols is returned.
// On ARM systems, Load will attempt to determine what ELF header flags to
// emit by scanning the attributes in the ELF file being loaded. The
// parameter initEhdrFlags contains the current header flags for the output
// object, and the returned ehdrFlags contains what this Load function computes.
// TODO: find a better place for this logic.
export function load(mutable l: &loader::Loader, arch: &sys::Arch, local_sym_version: integer, mutable f: &bio::Reader, pkg: string, length: int64, pn: string, init_ehdr_flags: uint32) -> ([loader::Sym], uint32, Error) {
    let mutable textp: [loader::Sym] = nil
    let mutable ehdr_flags: uint32 = 0
    let err: Error = nil
    let errorf = function(str: string, args: [any]...) -> ([loader::Sym], uint32, Error) {
        return (nil, 0, fmt::errorf("loadelf: %s: %v", pn, fmt::sprintf(str, args...)))
    }
    ehdr_flags = init_ehdr_flags
    let base = f.offset()
    let hdrbuf: [byte; 64] = ([byte; 64])::zero()
    {
        let (_, err) = io::read_full(f, hdrbuf[..])
        if err != nil {
            return errorf("malformed elf file: %v", err)
        }
    }
    let mutable e: binary::ByteOrder = nil
    when hdrbuf[elf::EI_DATA] as elf::Data is {
        elf::ELFDATA2_LSB => {
            e = binary::little_endian
        }
        elf::ELFDATA2_MSB => {
            e = binary::big_endian
        }
        _ => {
            return errorf("malformed elf file, unknown header")
        }
    }
    let hdr = &elf::Header32 {}
    binary::read(bytes::new_reader(hdrbuf[..]), e, hdr)
    if hdr.ident[..<elf::EI_CLASS] as string != elf::ELFMAG {
        return errorf("malformed elf file, bad header")
    }
    let mutable elfobj = &ElfObj {}
    elfobj.e = e
    elfobj.f = f
    elfobj.base = base
    elfobj.length = length
    elfobj.name = pn
    let mutable is64 = 0
    let class_val = hdrbuf[elf::EI_CLASS] as elf::Class
    if class_val == elf::ELFCLASS64 {
        is64 = 1
        let hdr = &elf::Header64 {}
        binary::read(bytes::new_reader(hdrbuf[..]), e, hdr)
        elfobj.type_ = hdr.type as uint32
        elfobj.machine = hdr.machine as uint32
        elfobj.version = hdr.version
        elfobj.entry = hdr.entry
        elfobj.phoff = hdr.phoff
        elfobj.shoff = hdr.shoff
        elfobj.flags = hdr.flags
        elfobj.ehsize = hdr.ehsize as uint32
        elfobj.phentsize = hdr.phentsize as uint32
        elfobj.phnum = hdr.phnum as uint32
        elfobj.shentsize = hdr.shentsize as uint32
        elfobj.shnum = hdr.shnum as uint32
        elfobj.shstrndx = hdr.shstrndx as uint32
    } else {
        elfobj.type_ = hdr.type as uint32
        elfobj.machine = hdr.machine as uint32
        elfobj.version = hdr.version
        elfobj.entry = hdr.entry as uint64
        elfobj.phoff = hdr.phoff as uint64
        elfobj.shoff = hdr.shoff as uint64
        elfobj.flags = hdr.flags
        elfobj.ehsize = hdr.ehsize as uint32
        elfobj.phentsize = hdr.phentsize as uint32
        elfobj.phnum = hdr.phnum as uint32
        elfobj.shentsize = hdr.shentsize as uint32
        elfobj.shnum = hdr.shnum as uint32
        elfobj.shstrndx = hdr.shstrndx as uint32
    }
    elfobj.is64 = is64
    {
        let v = hdrbuf[elf::EI_VERSION] as uint32
        if v != elfobj.version {
            return errorf("malformed elf version: got %d, want %d", v, elfobj.version)
        }
    }
    if elfobj.type_ as elf::Type != elf::ET_REL {
        return errorf("elf but not elf relocatable object")
    }
    let mach = elfobj.machine as elf::Machine
    when arch.family is {
        sys::MIPS => {
            if mach != elf::EM_MIPS or class_val != elf::ELFCLASS32 {
                return errorf("elf object but not mips")
            }
        }
        sys::MIPS64 => {
            if mach != elf::EM_MIPS or class_val != elf::ELFCLASS64 {
                return errorf("elf object but not mips64")
            }
        }
        sys::LOONG64 => {
            if mach != elf::EM_LOONGARCH or class_val != elf::ELFCLASS64 {
                return errorf("elf object but not loong64")
            }
        }
        sys::ARM => {
            if e != binary::little_endian or mach != elf::EM_ARM or class_val != elf::ELFCLASS32 {
                return errorf("elf object but not arm")
            }
        }
        sys::AMD64 => {
            if e != binary::little_endian or mach != elf::EM_X86_64 or class_val != elf::ELFCLASS64 {
                return errorf("elf object but not amd64")
            }
        }
        sys::ARM64 => {
            if e != binary::little_endian or mach != elf::EM_AARCH64 or class_val != elf::ELFCLASS64 {
                return errorf("elf object but not arm64")
            }
        }
        sys::I386 => {
            if e != binary::little_endian or mach != elf::EM_386 or class_val != elf::ELFCLASS32 {
                return errorf("elf object but not 386")
            }
        }
        sys::PPC64 => {
            if mach != elf::EM_PPC64 or class_val != elf::ELFCLASS64 {
                return errorf("elf object but not ppc64")
            }
        }
        sys::RISCV64 => {
            if mach != elf::EM_RISCV or class_val != elf::ELFCLASS64 {
                return errorf("elf object but not riscv64")
            }
        }
        sys::S390_X => {
            if mach != elf::EM_S390 or class_val != elf::ELFCLASS64 {
                return errorf("elf object but not s390x")
            }
        }
        _ => {
            return errorf("elf %s unimplemented", arch.name)
        }
    }
    elfobj.sect = ([ElfSect])::with_length(elfobj.shnum)
    elfobj.nsect = elfobj.shnum as uint
    {
        let mutable i = 0
        while i as uint < elfobj.nsect {
            f.must_seek(((base as uint64) + elfobj.shoff + (((i as int64) * (elfobj.shentsize as int64)) as uint64)) as int64, 0)
            let mutable sect = &elfobj.sect[i]
            if is64 != 0 {
                let mutable b = elf::Section64 {}
                {
                    let err = binary::read(f, e, &b)
                    if err != nil {
                        return errorf("malformed elf file: %v", err)
                    }
                }
                sect.nameoff = b.name
                sect.type_ = b.type as elf::SectionType
                sect.flags = b.flags as elf::SectionFlag
                sect.addr = b.addr
                sect.off = b.off
                sect.size = b.size
                sect.link = b.link
                sect.info = b.info
                sect.align = b.addralign
                sect.entsize = b.entsize
            } else {
                let mutable b = elf::Section32 {}
                {
                    let err = binary::read(f, e, &b)
                    if err != nil {
                        return errorf("malformed elf file: %v", err)
                    }
                }
                sect.nameoff = b.name
                sect.type_ = b.type as elf::SectionType
                sect.flags = b.flags as elf::SectionFlag
                sect.addr = b.addr as uint64
                sect.off = b.off as uint64
                sect.size = b.size as uint64
                sect.link = b.link
                sect.info = b.info
                sect.align = b.addralign as uint64
                sect.entsize = b.entsize as uint64
            }
            i += 1
        }
    }
    if elfobj.shstrndx >= elfobj.nsect as uint32 {
        return errorf("malformed elf file: shstrndx out of range %d >= %d", elfobj.shstrndx, elfobj.nsect)
    }
    let mutable sect = &elfobj.sect[elfobj.shstrndx]
    {
        let err = elfmap(elfobj, sect)
        if err != nil {
            return errorf("malformed elf file: %v", err)
        }
    }
    {
        let mutable i = 0
        while i as uint < elfobj.nsect {
            if elfobj.sect[i].nameoff != 0 {
                elfobj.sect[i].name = cstring(sect.base[elfobj.sect[i].nameoff..])
            }
            i += 1
        }
    }
    elfobj.symtab = section(elfobj, ".symtab")
    if elfobj.symtab == nil {
        return (textp, ehdr_flags, err)
    }
    if elfobj.symtab.link <= 0 or elfobj.symtab.link >= elfobj.nsect as uint32 {
        return errorf("elf object has symbol table with invalid string table link")
    }
    elfobj.symstr = &elfobj.sect[elfobj.symtab.link]
    if is64 != 0 {
        elfobj.nsymtab = (elfobj.symtab.size / elf::SYM64_SIZE) as integer
    } else {
        elfobj.nsymtab = (elfobj.symtab.size / elf::SYM32_SIZE) as integer
    }
    {
        let err = elfmap(elfobj, elfobj.symtab)
        if err != nil {
            return errorf("malformed elf file: %v", err)
        }
    }
    {
        let err = elfmap(elfobj, elfobj.symstr)
        if err != nil {
            return errorf("malformed elf file: %v", err)
        }
    }
    let mutable sectsym_names = ({string: boolean})::new()
    let mutable counter = 0
    {
        let mutable i = 0
        while i as uint < elfobj.nsect {
            sect = &elfobj.sect[i]
            if sect.type_ == SHT_ARM_ATTRIBUTES and sect.name == ".ARM.attributes" {
                {
                    let err = elfmap(elfobj, sect)
                    if err != nil {
                        return errorf("%s: malformed elf file: %v", pn, err)
                    }
                }
                if init_ehdr_flags == 0x5000002 {
                    ehdr_flags = 0x5000202
                } else {
                    ehdr_flags = init_ehdr_flags
                }
                let (found, new_ehdr_flags, err) = parse_arm_attributes(e, sect.base[..<sect.size])
                if err != nil {
                    log::printf("%s: %v", pn, err)
                }
                if found {
                    ehdr_flags = new_ehdr_flags
                }
            }
            if (sect.type_ != elf::SHT_PROGBITS and sect.type_ != elf::SHT_NOBITS) or sect.flags & elf::SHF_ALLOC == 0 {
                i += 1
                continue
            }
            if sect.type_ != elf::SHT_NOBITS {
                {
                    let err = elfmap(elfobj, sect)
                    if err != nil {
                        return errorf("%s: malformed elf file: %v", pn, err)
                    }
                }
            }
            let mutable name = fmt::sprintf("%s(%s)", pkg, sect.name)
            while sectsym_names[name] {
                counter += 1
                name = fmt::sprintf("%s(%s%d)", pkg, sect.name, counter)
            }
            sectsym_names[name] = true
            let mutable sb = l.make_symbol_updater(l.lookup_or_create_cgo_export(name, local_sym_version))
            when sect.flags & (elf::SHF_ALLOC | elf::SHF_WRITE | elf::SHF_EXECINSTR) is {
                elf::SHF_ALLOC => {
                    sb.set_type(sym::SRODATA)
                }
                elf::SHF_ALLOC + elf::SHF_WRITE => {
                    if sect.type_ == elf::SHT_NOBITS {
                        sb.set_type(sym::SNOPTRBSS)
                    } else {
                        sb.set_type(sym::SNOPTRDATA)
                    }
                }
                elf::SHF_ALLOC + elf::SHF_EXECINSTR => {
                    sb.set_type(sym::STEXT)
                }
                _ => {
                    return errorf("%s: unexpected flags for ELF section %s", pn, sect.name)
                }
            }
            if sect.name == ".got" or sect.name == ".toc" {
                sb.set_type(sym::SELFGOT)
            }
            if sect.type_ == elf::SHT_PROGBITS {
                sb.set_data(sect.base[..<sect.size])
                sb.set_external(true)
            }
            sb.set_size(sect.size as int64)
            sb.set_align(sect.align as int32)
            sb.set_read_only(sect.read_only_mem)
            sect.sym = sb.sym()
            i += 1
        }
    }
    let mutable symbols = ([loader::Sym])::with_length(elfobj.nsymtab)
    {
        let mutable i = 1
        while i < elfobj.nsymtab {
            let mutable elfsym = ElfSym {}
            {
                let err = readelfsym(l, arch, elfobj, i, &elfsym, 1, local_sym_version)
                if err != nil {
                    return errorf("%s: malformed elf file: %v", pn, err)
                }
            }
            symbols[i] = elfsym.sym
            if elfsym.type_ != elf::STT_FUNC and elfsym.type_ != elf::STT_OBJECT and elfsym.type_ != elf::STT_NOTYPE and elfsym.type_ != elf::STT_COMMON {
                i += 1
                continue
            }
            if elfsym.shndx == elf::SHN_COMMON or elfsym.type_ == elf::STT_COMMON {
                let mutable sb = l.make_symbol_updater(elfsym.sym)
                if sb.size() as uint64 < elfsym.size {
                    sb.set_size(elfsym.size as int64)
                }
                if sb.type() == 0 or sb.type() == sym::SXREF {
                    sb.set_type(sym::SNOPTRBSS)
                }
                i += 1
                continue
            }
            if elfsym.shndx as uint >= elfobj.nsect or elfsym.shndx == 0 {
                i += 1
                continue
            }
            if elfsym.sym == 0 {
                i += 1
                continue
            }
            sect = &elfobj.sect[elfsym.shndx]
            if sect.sym == 0 {
                if elfsym.type_ == 0 {
                    if strings::has_prefix(sect.name, ".debug_") and elfsym.name == "" {
                        i += 1
                        continue
                    }
                    if strings::has_prefix(elfsym.name, ".Ldebug_") or elfsym.name == ".L0 " {
                        i += 1
                        continue
                    }
                    if elfsym.name == ".Lline_table_start0" {
                        i += 1
                        continue
                    }
                    if strings::has_prefix(elfsym.name, "$d") and sect.name == ".debug_frame" {
                        i += 1
                        continue
                    }
                    if arch.family == sys::RISCV64 and (strings::has_prefix(elfsym.name, "$d") or strings::has_prefix(elfsym.name, "$x")) {
                        i += 1
                        continue
                    }
                    if arch.family == sys::LOONG64 and (strings::has_prefix(elfsym.name, ".L") or elfsym.name == "L0\001") {
                        i += 1
                        continue
                    }
                    if strings::has_prefix(elfsym.name, "wm4.") or strings::has_prefix(elfsym.name, "wm8.") {
                        i += 1
                        continue
                    }
                }
                if strings::has_prefix(elfsym.name, ".Linfo_string") {
                    i += 1
                    continue
                }
                if strings::has_prefix(elfsym.name, ".LASF") or strings::has_prefix(elfsym.name, ".LLRL") or strings::has_prefix(elfsym.name, ".LLST") or strings::has_prefix(elfsym.name, ".LVUS") {
                    i += 1
                    continue
                }
                return errorf("%v: sym#%d (%q): unrecognized symbol in section %d (%q) (type %d)", elfsym.sym, i, elfsym.name, elfsym.shndx, sect.name, elfsym.type_)
            }
            let s = elfsym.sym
            if l.outer_sym(s) != 0 {
                if l.attr_duplicate_ok(s) {
                    i += 1
                    continue
                }
                return errorf("duplicate symbol reference: %s in both %s and %s", l.sym_name(s), l.sym_name(l.outer_sym(s)), l.sym_name(sect.sym))
            }
            let mutable sectsb = l.make_symbol_updater(sect.sym)
            let mutable sb = l.make_symbol_updater(s)
            sb.set_type(sectsb.type())
            sectsb.add_interior_sym(s)
            if not l.attr_cgo_export_dynamic(s) {
                sb.set_dynimplib("")
            }
            sb.set_value(elfsym.value as int64)
            sb.set_size(elfsym.size as int64)
            if sectsb.type().is_text() {
                if l.attr_external(s) and not l.attr_duplicate_ok(s) {
                    return errorf("%s: duplicate symbol definition", sb.name())
                }
                l.set_attr_external(s, true)
            }
            if elfobj.machine as elf::Machine == elf::EM_PPC64 {
                let flag = (elfsym.other as integer) >> 5
                when flag is {
                    0 => {
                    }
                    1 => {
                        l.set_sym_localentry(s, 1)
                    }
                    7 => {
                        return errorf("%s: invalid sym.other 0x%x", sb.name(), elfsym.other)
                    }
                    _ => {
                        l.set_sym_localentry(s, 4 << ((flag - 2) as uint))
                    }
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0 as uint
        while i < elfobj.nsect {
            let s = elfobj.sect[i].sym
            if s == 0 {
                i += 1
                continue
            }
            let mutable sb = l.make_symbol_updater(s)
            if l.sub_sym(s) != 0 {
                sb.sort_sub()
            }
            if sb.type().is_text() {
                if l.attr_on_list(s) {
                    return errorf("symbol %s listed multiple times", l.sym_name(s))
                }
                l.set_attr_on_list(s, true)
                textp = textp.appending(s)
                {
                    let mutable ss = l.sub_sym(s)
                    while ss != 0 {
                        if arch.family == sys::LOONG64 and (strings::has_prefix(l.sym_name(ss), ".L") or l.sym_name(ss) == "L0\001") {
                            ss = l.sub_sym(ss)
                            continue
                        }
                        if l.attr_on_list(ss) {
                            return errorf("symbol %s listed multiple times", l.sym_name(ss))
                        }
                        l.set_attr_on_list(ss, true)
                        textp = textp.appending(ss)
                        ss = l.sub_sym(ss)
                    }
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0 as uint
        while i < elfobj.nsect {
            let rsect = &elfobj.sect[i]
            if rsect.type_ != elf::SHT_RELA and rsect.type_ != elf::SHT_REL {
                i += 1
                continue
            }
            if rsect.info >= elfobj.nsect as uint32 or elfobj.sect[rsect.info].base == nil {
                i += 1
                continue
            }
            sect = &elfobj.sect[rsect.info]
            {
                let err = elfmap(elfobj, rsect)
                if err != nil {
                    return errorf("malformed elf file: %v", err)
                }
            }
            let mutable rela = 0
            if rsect.type_ == elf::SHT_RELA {
                rela = 1
            }
            let mutable n = (rsect.size / ((4 + 4 * is64) as uint64) / ((2 + rela) as uint64)) as integer
            let mutable p = rsect.base
            let mutable sb = l.make_symbol_updater(sect.sym)
            {
                let mutable j = 0
                while j < n {
                    let mutable add: uint64 = 0
                    let mutable sym_idx: integer = 0
                    let mutable reloc_type: uint64 = 0
                    let mutable r_off: int32 = 0
                    let mutable r_add: int64 = 0
                    let mutable r_sym: loader::Sym = 0
                    if is64 != 0 {
                        r_off = e.uint64(p) as int32
                        p = p[8..]
                        when arch.family is {
                            sys::MIPS64 => {
                                sym_idx = e.uint32(p) as integer
                                reloc_type = p[7] as uint64
                            }
                            _ => {
                                let info = e.uint64(p)
                                reloc_type = info & 0xffffffff
                                sym_idx = (info >> 32) as integer
                            }
                        }
                        p = p[8..]
                        if rela != 0 {
                            add = e.uint64(p)
                            p = p[8..]
                        }
                    } else {
                        r_off = e.uint32(p) as int32
                        p = p[4..]
                        let info = e.uint32(p)
                        reloc_type = (info & 0xff) as uint64
                        sym_idx = (info >> 8) as integer
                        p = p[4..]
                        if rela != 0 {
                            add = e.uint32(p) as uint64
                            p = p[4..]
                        }
                    }
                    if reloc_type == 0 {
                        j -= 1
                        n -= 1
                        j += 1
                        continue
                    }
                    if sym_idx == 0 {
                        r_sym = 0
                    } else {
                        let mutable elfsym = ElfSym {}
                        {
                            let err = readelfsym(l, arch, elfobj, sym_idx, &elfsym, 0, 0)
                            if err != nil {
                                return errorf("malformed elf file: %v", err)
                            }
                        }
                        elfsym.sym = symbols[sym_idx]
                        if elfsym.sym == 0 {
                            return errorf("malformed elf file: %s#%d: reloc of invalid sym #%d %s shndx=%d type=%d", l.sym_name(sect.sym), j, sym_idx, elfsym.name, elfsym.shndx, elfsym.type_)
                        }
                        r_sym = elfsym.sym
                    }
                    let r_type = objabi::ELF_RELOC_OFFSET + (reloc_type as objabi::RelocType)
                    let (r_size, addend_size, err) = rel_size(arch, pn, reloc_type as uint32)
                    if err != nil {
                        return (nil, 0, err)
                    }
                    if rela != 0 {
                        r_add = add as int64
                    } else {
                        if r_size == 4 {
                            r_add = e.uint32(sect.base[r_off..]) as int64
                        } else if r_size == 8 {
                            r_add = e.uint64(sect.base[r_off..]) as int64
                        } else {
                            return errorf("invalid rela size %d", r_size)
                        }
                    }
                    if addend_size == 2 {
                        r_add = r_add as int16 as int64
                    }
                    if addend_size == 4 {
                        r_add = r_add as int32 as int64
                    }
                    let (mutable r, _) = sb.add_rel(r_type)
                    r.reloc.set_off(r_off)
                    r.reloc.set_siz(r_size)
                    r.set_sym(r_sym)
                    r.reloc.set_add(r_add)
                    j += 1
                }
            }
            sb.sort_relocs()
            i += 1
        }
    }
    return (textp, ehdr_flags, nil)
}

function section(mutable elfobj: &ElfObj, name: string) -> &ElfSect {
    {
        let mutable i = 0
        while i as uint < elfobj.nsect {
            if elfobj.sect[i].name != "" and name != "" and elfobj.sect[i].name == name {
                return &elfobj.sect[i]
            }
            i += 1
        }
    }
    return nil
}

function elfmap(mutable elfobj: &ElfObj, mutable sect: &ElfSect) -> Error {
    let mutable err: Error = nil
    if sect.base != nil {
        return nil
    }
    if sect.off + sect.size > elfobj.length as uint64 {
        err = fmt::errorf("elf section past end of file")
        return err
    }
    elfobj.f.must_seek(((elfobj.base as uint64) + sect.off) as int64, 0)
    (sect.base, sect.read_only_mem, err) = elfobj.f.slice(sect.size)
    if err != nil {
        return fmt::errorf("short read: %v", err)
    }
    return nil
}

function readelfsym(mutable l: &loader::Loader, arch: &sys::Arch, elfobj: &ElfObj, i: integer, mutable elfsym: &ElfSym, need_sym: integer, local_sym_version: integer) -> Error {
    let mutable err: Error = nil
    if i >= elfobj.nsymtab or i < 0 {
        err = fmt::errorf("invalid elf symbol index")
        return err
    }
    if i == 0 {
        return fmt::errorf("readym: read null symbol!")
    }
    if elfobj.is64 != 0 {
        let b = &elf::Sym64 {}
        binary::read(bytes::new_reader(elfobj.symtab.base[i * elf::SYM64_SIZE..<(i + 1) * elf::SYM64_SIZE]), elfobj.e, b)
        elfsym.name = cstring(elfobj.symstr.base[b.name..])
        elfsym.value = b.value
        elfsym.size = b.size
        elfsym.shndx = b.shndx as elf::SectionIndex
        elfsym.bind = elf::st_bind(b.info)
        elfsym.type_ = elf::st_type(b.info)
        elfsym.other = b.other
    } else {
        let b = &elf::Sym32 {}
        binary::read(bytes::new_reader(elfobj.symtab.base[i * elf::SYM32_SIZE..<(i + 1) * elf::SYM32_SIZE]), elfobj.e, b)
        elfsym.name = cstring(elfobj.symstr.base[b.name..])
        elfsym.value = b.value as uint64
        elfsym.size = b.size as uint64
        elfsym.shndx = b.shndx as elf::SectionIndex
        elfsym.bind = elf::st_bind(b.info)
        elfsym.type_ = elf::st_type(b.info)
        elfsym.other = b.other
    }
    let mutable s: loader::Sym = 0
    if elfsym.name == "_GLOBAL_OFFSET_TABLE_" {
        elfsym.name = ".got"
    }
    if elfsym.name == ".TOC." {
        elfsym.bind = elf::STB_LOCAL
    }
    when elfsym.type_ is {
        elf::STT_SECTION => {
            s = elfobj.sect[elfsym.shndx].sym
        }
        elf::STT_OBJECT | elf::STT_FUNC | elf::STT_NOTYPE | elf::STT_COMMON => {
            when elfsym.bind is {
                elf::STB_GLOBAL => {
                    if need_sym != 0 {
                        s = l.lookup_or_create_cgo_export(elfsym.name, 0)
                        if s != 0 and elfsym.other == 2 {
                            if not l.is_external(s) {
                                l.make_symbol_updater(s)
                            }
                            l.set_attr_duplicate_ok(s, true)
                            l.set_attr_visibility_hidden(s, true)
                        }
                    }
                }
                elf::STB_LOCAL => {
                    if (arch.family == sys::ARM or arch.family == sys::ARM64) and (strings::has_prefix(elfsym.name, "$a") or strings::has_prefix(elfsym.name, "$d") or strings::has_prefix(elfsym.name, "$x")) {
                        break
                    }
                    if elfsym.name == ".TOC." {
                        if need_sym != 0 {
                            s = l.lookup_or_create_cgo_export(elfsym.name, local_sym_version)
                            l.set_attr_visibility_hidden(s, true)
                        }
                        break
                    }
                    if need_sym != 0 {
                        s = l.create_static_sym(elfsym.name)
                        l.set_attr_visibility_hidden(s, true)
                    }
                }
                elf::STB_WEAK => {
                    if need_sym != 0 {
                        s = l.lookup_or_create_cgo_export(elfsym.name, 0)
                        if elfsym.other == 2 {
                            l.set_attr_visibility_hidden(s, true)
                        }
                        if l.outer_sym(s) != 0 {
                            l.set_attr_duplicate_ok(s, true)
                        }
                    }
                }
                _ => {
                    err = fmt::errorf("%s: invalid symbol binding %d", elfsym.name, elfsym.bind)
                    return err
                }
            }
        }
    }
    if s != 0 and l.sym_type(s) == 0 and elfsym.type_ != elf::STT_SECTION {
        let mutable sb = l.make_symbol_updater(s)
        sb.set_type(sym::SXREF)
    }
    elfsym.sym = s
    return nil
}

// Return the size of the relocated field, and the size of the addend as the first
// and second values. Note, the addend may be larger than the relocation field in
// some cases when a relocated value is split across multiple relocations.
function rel_size(arch: &sys::Arch, pn: string, elftype: uint32) -> (uint8, uint8, Error) {
    const AMD64 = sys::AMD64 as uint32
    const ARM = sys::ARM as uint32
    const ARM64 = sys::ARM64 as uint32
    const I386 = sys::I386 as uint32
    const LOONG64 = sys::LOONG64 as uint32
    const MIPS = sys::MIPS as uint32
    const MIPS64 = sys::MIPS64 as uint32
    const PPC64 = sys::PPC64 as uint32
    const RISCV64 = sys::RISCV64 as uint32
    const S390_X = sys::S390_X as uint32
    when (arch.family as uint32) | (elftype << 16) is {
        (MIPS | ((elf::R_MIPS_HI16 as uint32) << 16)) | (MIPS | ((elf::R_MIPS_LO16 as uint32) << 16)) | (MIPS | ((elf::R_MIPS_GOT16 as uint32) << 16)) | (MIPS | ((elf::R_MIPS_GOT_HI16 as uint32) << 16)) | (MIPS | ((elf::R_MIPS_GOT_LO16 as uint32) << 16)) | (MIPS | ((elf::R_MIPS_GPREL16 as uint32) << 16)) | (MIPS | ((elf::R_MIPS_GOT_PAGE as uint32) << 16)) | (MIPS | ((elf::R_MIPS_JALR as uint32) << 16)) | (MIPS | ((elf::R_MIPS_GOT_OFST as uint32) << 16)) | (MIPS64 | ((elf::R_MIPS_HI16 as uint32) << 16)) | (MIPS64 | ((elf::R_MIPS_LO16 as uint32) << 16)) | (MIPS64 | ((elf::R_MIPS_GOT16 as uint32) << 16)) | (MIPS64 | ((elf::R_MIPS_GOT_HI16 as uint32) << 16)) | (MIPS64 | ((elf::R_MIPS_GOT_LO16 as uint32) << 16)) | (MIPS64 | ((elf::R_MIPS_GPREL16 as uint32) << 16)) | (MIPS64 | ((elf::R_MIPS_GOT_PAGE as uint32) << 16)) | (MIPS64 | ((elf::R_MIPS_JALR as uint32) << 16)) | (MIPS64 | ((elf::R_MIPS_GOT_OFST as uint32) << 16)) | (MIPS64 | ((elf::R_MIPS_CALL16 as uint32) << 16)) | (MIPS64 | ((elf::R_MIPS_GPREL32 as uint32) << 16)) | (MIPS64 | ((elf::R_MIPS_64 as uint32) << 16)) | (MIPS64 | ((elf::R_MIPS_GOT_DISP as uint32) << 16)) | (MIPS64 | ((elf::R_MIPS_PC32 as uint32) << 16)) => {
            return (4, 4, nil)
        }
        (LOONG64 | ((elf::R_LARCH_ALIGN as uint32) << 16)) | (LOONG64 | ((elf::R_LARCH_RELAX as uint32) << 16)) => {
            return (0, 0, nil)
        }
        (LOONG64 | ((elf::R_LARCH_ADD8 as uint32) << 16)) | (LOONG64 | ((elf::R_LARCH_ADD6 as uint32) << 16)) | (LOONG64 | ((elf::R_LARCH_SUB6 as uint32) << 16)) | (LOONG64 | ((elf::R_LARCH_SUB8 as uint32) << 16)) => {
            return (1, 1, nil)
        }
        (LOONG64 | ((elf::R_LARCH_ADD16 as uint32) << 16)) | (LOONG64 | ((elf::R_LARCH_SUB16 as uint32) << 16)) => {
            return (2, 2, nil)
        }
        (LOONG64 | ((elf::R_LARCH_MARK_LA as uint32) << 16)) | (LOONG64 | ((elf::R_LARCH_MARK_PCREL as uint32) << 16)) | (LOONG64 | ((elf::R_LARCH_ADD24 as uint32) << 16)) | (LOONG64 | ((elf::R_LARCH_ADD32 as uint32) << 16)) | (LOONG64 | ((elf::R_LARCH_SUB24 as uint32) << 16)) | (LOONG64 | ((elf::R_LARCH_SUB32 as uint32) << 16)) | (LOONG64 | ((elf::R_LARCH_B16 as uint32) << 16)) | (LOONG64 | ((elf::R_LARCH_B21 as uint32) << 16)) | (LOONG64 | ((elf::R_LARCH_B26 as uint32) << 16)) | (LOONG64 | ((elf::R_LARCH_PCALA_HI20 as uint32) << 16)) | (LOONG64 | ((elf::R_LARCH_PCALA_LO12 as uint32) << 16)) | (LOONG64 | ((elf::R_LARCH_PCALA64_HI12 as uint32) << 16)) | (LOONG64 | ((elf::R_LARCH_PCALA64_LO20 as uint32) << 16)) | (LOONG64 | ((elf::R_LARCH_GOT_PC_HI20 as uint32) << 16)) | (LOONG64 | ((elf::R_LARCH_GOT_PC_LO12 as uint32) << 16)) | (LOONG64 | ((elf::R_LARCH_GOT64_PC_LO20 as uint32) << 16)) | (LOONG64 | ((elf::R_LARCH_GOT64_PC_HI12 as uint32) << 16)) | (LOONG64 | ((elf::R_LARCH_32_PCREL as uint32) << 16)) | (LOONG64 | ((elf::R_LARCH_PCREL20_S2 as uint32) << 16)) => {
            return (4, 4, nil)
        }
        (LOONG64 | ((elf::R_LARCH_64 as uint32) << 16)) | (LOONG64 | ((elf::R_LARCH_ADD64 as uint32) << 16)) | (LOONG64 | ((elf::R_LARCH_SUB64 as uint32) << 16)) | (LOONG64 | ((elf::R_LARCH_64_PCREL as uint32) << 16)) | (LOONG64 | ((elf::R_LARCH_CALL36 as uint32) << 16)) => {
            return (8, 8, nil)
        }
        (S390_X | ((elf::R_390_8 as uint32) << 16)) => {
            return (1, 1, nil)
        }
        (PPC64 | ((elf::R_PPC64_TOC16 as uint32) << 16)) | (S390_X | ((elf::R_390_16 as uint32) << 16)) | (S390_X | ((elf::R_390_GOT16 as uint32) << 16)) | (S390_X | ((elf::R_390_PC16 as uint32) << 16)) | (S390_X | ((elf::R_390_PC16_DBL as uint32) << 16)) | (S390_X | ((elf::R_390_PLT16_DBL as uint32) << 16)) => {
            return (2, 2, nil)
        }
        (ARM | ((elf::R_ARM_ABS32 as uint32) << 16)) | (ARM | ((elf::R_ARM_GOT32 as uint32) << 16)) | (ARM | ((elf::R_ARM_PLT32 as uint32) << 16)) | (ARM | ((elf::R_ARM_GOTOFF as uint32) << 16)) | (ARM | ((elf::R_ARM_GOTPC as uint32) << 16)) | (ARM | ((elf::R_ARM_THM_PC22 as uint32) << 16)) | (ARM | ((elf::R_ARM_REL32 as uint32) << 16)) | (ARM | ((elf::R_ARM_CALL as uint32) << 16)) | (ARM | ((elf::R_ARM_V4_BX as uint32) << 16)) | (ARM | ((elf::R_ARM_GOT_PREL as uint32) << 16)) | (ARM | ((elf::R_ARM_PC24 as uint32) << 16)) | (ARM | ((elf::R_ARM_JUMP24 as uint32) << 16)) | (ARM64 | ((elf::R_AARCH64_CALL26 as uint32) << 16)) | (ARM64 | ((elf::R_AARCH64_ADR_GOT_PAGE as uint32) << 16)) | (ARM64 | ((elf::R_AARCH64_LD64_GOT_LO12_NC as uint32) << 16)) | (ARM64 | ((elf::R_AARCH64_ADR_PREL_PG_HI21 as uint32) << 16)) | (ARM64 | ((elf::R_AARCH64_ADD_ABS_LO12_NC as uint32) << 16)) | (ARM64 | ((elf::R_AARCH64_LDST8_ABS_LO12_NC as uint32) << 16)) | (ARM64 | ((elf::R_AARCH64_LDST16_ABS_LO12_NC as uint32) << 16)) | (ARM64 | ((elf::R_AARCH64_LDST32_ABS_LO12_NC as uint32) << 16)) | (ARM64 | ((elf::R_AARCH64_LDST64_ABS_LO12_NC as uint32) << 16)) | (ARM64 | ((elf::R_AARCH64_LDST128_ABS_LO12_NC as uint32) << 16)) | (ARM64 | ((elf::R_AARCH64_PREL32 as uint32) << 16)) | (ARM64 | ((elf::R_AARCH64_JUMP26 as uint32) << 16)) | (AMD64 | ((elf::R_X86_64_PC32 as uint32) << 16)) | (AMD64 | ((elf::R_X86_64_PLT32 as uint32) << 16)) | (AMD64 | ((elf::R_X86_64_GOTPCREL as uint32) << 16)) | (AMD64 | ((elf::R_X86_64_GOTPCRELX as uint32) << 16)) | (AMD64 | ((elf::R_X86_64_REX_GOTPCRELX as uint32) << 16)) | (I386 | ((elf::R_386_32 as uint32) << 16)) | (I386 | ((elf::R_386_PC32 as uint32) << 16)) | (I386 | ((elf::R_386_GOT32 as uint32) << 16)) | (I386 | ((elf::R_386_PLT32 as uint32) << 16)) | (I386 | ((elf::R_386_GOTOFF as uint32) << 16)) | (I386 | ((elf::R_386_GOTPC as uint32) << 16)) | (I386 | ((elf::R_386_GOT32_X as uint32) << 16)) | (PPC64 | ((elf::R_PPC64_REL24 as uint32) << 16)) | (PPC64 | ((elf::R_PPC64_REL24_NOTOC as uint32) << 16)) | (PPC64 | ((elf::R_PPC64_REL24_P9_NOTOC as uint32) << 16)) | (PPC64 | ((elf::R_PPC_REL32 as uint32) << 16)) | (S390_X | ((elf::R_390_32 as uint32) << 16)) | (S390_X | ((elf::R_390_PC32 as uint32) << 16)) | (S390_X | ((elf::R_390_GOT32 as uint32) << 16)) | (S390_X | ((elf::R_390_PLT32 as uint32) << 16)) | (S390_X | ((elf::R_390_PC32_DBL as uint32) << 16)) | (S390_X | ((elf::R_390_PLT32_DBL as uint32) << 16)) | (S390_X | ((elf::R_390_GOTPCDBL as uint32) << 16)) | (S390_X | ((elf::R_390_GOTENT as uint32) << 16)) => {
            return (4, 4, nil)
        }
        (AMD64 | ((elf::R_X86_64_64 as uint32) << 16)) | (AMD64 | ((elf::R_X86_64_PC64 as uint32) << 16)) | (ARM64 | ((elf::R_AARCH64_ABS64 as uint32) << 16)) | (ARM64 | ((elf::R_AARCH64_PREL64 as uint32) << 16)) | (PPC64 | ((elf::R_PPC64_ADDR64 as uint32) << 16)) | (PPC64 | ((elf::R_PPC64_PCREL34 as uint32) << 16)) | (PPC64 | ((elf::R_PPC64_GOT_PCREL34 as uint32) << 16)) | (PPC64 | ((elf::R_PPC64_PLT_PCREL34_NOTOC as uint32) << 16)) | (S390_X | ((elf::R_390_GLOB_DAT as uint32) << 16)) | (S390_X | ((elf::R_390_RELATIVE as uint32) << 16)) | (S390_X | ((elf::R_390_GOTOFF as uint32) << 16)) | (S390_X | ((elf::R_390_GOTPC as uint32) << 16)) | (S390_X | ((elf::R_390_64 as uint32) << 16)) | (S390_X | ((elf::R_390_PC64 as uint32) << 16)) | (S390_X | ((elf::R_390_GOT64 as uint32) << 16)) | (S390_X | ((elf::R_390_PLT64 as uint32) << 16)) => {
            return (8, 8, nil)
        }
        (RISCV64 | ((elf::R_RISCV_SET6 as uint32) << 16)) | (RISCV64 | ((elf::R_RISCV_SUB6 as uint32) << 16)) | (RISCV64 | ((elf::R_RISCV_SET8 as uint32) << 16)) | (RISCV64 | ((elf::R_RISCV_SUB8 as uint32) << 16)) => {
            return (1, 1, nil)
        }
        (RISCV64 | ((elf::R_RISCV_RVC_BRANCH as uint32) << 16)) | (RISCV64 | ((elf::R_RISCV_RVC_JUMP as uint32) << 16)) | (RISCV64 | ((elf::R_RISCV_SET16 as uint32) << 16)) | (RISCV64 | ((elf::R_RISCV_SUB16 as uint32) << 16)) => {
            return (2, 2, nil)
        }
        (RISCV64 | ((elf::R_RISCV_32 as uint32) << 16)) | (RISCV64 | ((elf::R_RISCV_BRANCH as uint32) << 16)) | (RISCV64 | ((elf::R_RISCV_HI20 as uint32) << 16)) | (RISCV64 | ((elf::R_RISCV_LO12_I as uint32) << 16)) | (RISCV64 | ((elf::R_RISCV_LO12_S as uint32) << 16)) | (RISCV64 | ((elf::R_RISCV_GOT_HI20 as uint32) << 16)) | (RISCV64 | ((elf::R_RISCV_PCREL_HI20 as uint32) << 16)) | (RISCV64 | ((elf::R_RISCV_PCREL_LO12_I as uint32) << 16)) | (RISCV64 | ((elf::R_RISCV_PCREL_LO12_S as uint32) << 16)) | (RISCV64 | ((elf::R_RISCV_ADD32 as uint32) << 16)) | (RISCV64 | ((elf::R_RISCV_SET32 as uint32) << 16)) | (RISCV64 | ((elf::R_RISCV_SUB32 as uint32) << 16)) | (RISCV64 | ((elf::R_RISCV_32_PCREL as uint32) << 16)) | (RISCV64 | ((elf::R_RISCV_JAL as uint32) << 16)) | (RISCV64 | ((elf::R_RISCV_RELAX as uint32) << 16)) => {
            return (4, 4, nil)
        }
        (RISCV64 | ((elf::R_RISCV_64 as uint32) << 16)) | (RISCV64 | ((elf::R_RISCV_CALL as uint32) << 16)) | (RISCV64 | ((elf::R_RISCV_CALL_PLT as uint32) << 16)) => {
            return (8, 8, nil)
        }
        (PPC64 | ((elf::R_PPC64_TOC16_LO as uint32) << 16)) | (PPC64 | ((elf::R_PPC64_TOC16_HI as uint32) << 16)) | (PPC64 | ((elf::R_PPC64_TOC16_HA as uint32) << 16)) | (PPC64 | ((elf::R_PPC64_TOC16_DS as uint32) << 16)) | (PPC64 | ((elf::R_PPC64_TOC16_LO_DS as uint32) << 16)) | (PPC64 | ((elf::R_PPC64_REL16_LO as uint32) << 16)) | (PPC64 | ((elf::R_PPC64_REL16_HI as uint32) << 16)) | (PPC64 | ((elf::R_PPC64_REL16_HA as uint32) << 16)) | (PPC64 | ((elf::R_PPC64_PLT16_HA as uint32) << 16)) | (PPC64 | ((elf::R_PPC64_PLT16_LO_DS as uint32) << 16)) => {
            return (2, 4, nil)
        }
        (PPC64 | ((elf::R_PPC64_PLTSEQ as uint32) << 16)) | (PPC64 | ((elf::R_PPC64_PLTCALL as uint32) << 16)) | (PPC64 | ((elf::R_PPC64_PLTCALL_NOTOC as uint32) << 16)) | (PPC64 | ((elf::R_PPC64_PLTSEQ_NOTOC as uint32) << 16)) => {
            return (0, 0, nil)
        }
        _ => {
            return (0, 0, fmt::errorf("%s: unknown relocation type %d; compiled without -fpic?", pn, elftype))
        }
    }
}

function cstring(mutable x: [byte]) -> string {
    let i = bytes::index_byte(x, '\x00')
    if i >= 0 {
        x = x[..<i]
    }
    return x as string
}
