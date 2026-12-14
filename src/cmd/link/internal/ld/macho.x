// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/ld/macho.go
module ld

import bytes
import cmd.internal.codesign
import cmd.internal.hash
import cmd.internal.macho as imacho
import cmd.internal.objabi
import cmd.internal.sys
import cmd.link.internal.loader
import cmd.link.internal.sym
import debug.macho
import encoding.binary
import fmt
import internal.buildcfg
import io
import os
import sort
import strconv
import strings
import unsafe

export struct MachoHdr {
    cpu: uint32,
    subcpu: uint32,
}

export struct MachoSect {
    name: string,
    segname: string,
    addr: uint64,
    size: uint64,
    off: uint32,
    align: uint32,
    reloc: uint32,
    nreloc: uint32,
    flag: uint32,
    res1: uint32,
    res2: uint32,
}

export struct MachoSeg {
    name: string,
    vsize: uint64,
    vaddr: uint64,
    fileoffset: uint64,
    filesize: uint64,
    prot1: uint32,
    prot2: uint32,
    nsect: uint32,
    msect: uint32,
    sect: [MachoSect],
    flag: uint32,
}

// MachoPlatformLoad represents a LC_VERSION_MIN_* or
// LC_BUILD_VERSION load command.
export struct MachoPlatformLoad {
    platform: MachoPlatform,
    cmd: MachoLoad,
}

export struct MachoLoad {
    type_: uint32,
    data: [uint32],
}

export type MachoPlatform = integer

// Total amount of space to reserve at the start of the file
// for Header, PHeaders, and SHeaders.
// May waste some.
export const INITIAL_MACHO_HEADR = 4 * 1024

export const MACHO_CPU_AMD64 = (1 << 24) | 7

export const MACHO_CPU_386 = 7

export const MACHO_SUBCPU_X86 = 3

export const MACHO_CPU_ARM = 12

export const MACHO_SUBCPU_ARM = 0

export const MACHO_SUBCPU_ARMV7 = 9

export const MACHO_CPU_ARM64 = (1 << 24) | 12

export const MACHO_SUBCPU_ARM64_ALL = 0

export const MACHO_SUBCPU_ARM64_V8 = 1

export const MACHO_SUBCPU_ARM64_E = 2

export const MACHO32_SYMSIZE = 12

export const MACHO64_SYMSIZE = 16

export const MACHO_X86_64_RELOC_UNSIGNED = 0

export const MACHO_X86_64_RELOC_SIGNED = 1

export const MACHO_X86_64_RELOC_BRANCH = 2

export const MACHO_X86_64_RELOC_GOT_LOAD = 3

export const MACHO_X86_64_RELOC_GOT = 4

export const MACHO_X86_64_RELOC_SUBTRACTOR = 5

export const MACHO_X86_64_RELOC_SIGNED_1 = 6

export const MACHO_X86_64_RELOC_SIGNED_2 = 7

export const MACHO_X86_64_RELOC_SIGNED_4 = 8

export const MACHO_ARM_RELOC_VANILLA = 0

export const MACHO_ARM_RELOC_PAIR = 1

export const MACHO_ARM_RELOC_SECTDIFF = 2

export const MACHO_ARM_RELOC_BR24 = 5

export const MACHO_ARM64_RELOC_UNSIGNED = 0

export const MACHO_ARM64_RELOC_SUBTRACTOR = 1

export const MACHO_ARM64_RELOC_BRANCH26 = 2

export const MACHO_ARM64_RELOC_PAGE21 = 3

export const MACHO_ARM64_RELOC_PAGEOFF12 = 4

export const MACHO_ARM64_RELOC_GOT_LOAD_PAGE21 = 5

export const MACHO_ARM64_RELOC_GOT_LOAD_PAGEOFF12 = 6

export const MACHO_ARM64_RELOC_POINTER_TO_GOT = 7

export const MACHO_ARM64_RELOC_ADDEND = 10

export const MACHO_GENERIC_RELOC_VANILLA = 0

export const MACHO_FAKE_GOTPCREL = 100

export const MH_MAGIC = 0xfeedface

export const MH_MAGIC_64 = 0xfeedfacf

export const MH_OBJECT = 0x1

export const MH_EXECUTE = 0x2

export const MH_NOUNDEFS = 0x1

export const MH_DYLDLINK = 0x4

export const MH_PIE = 0x200000

export const S_REGULAR = 0x0

export const S_ZEROFILL = 0x1

export const S_NON_LAZY_SYMBOL_POINTERS = 0x6

export const S_SYMBOL_STUBS = 0x8

export const S_MOD_INIT_FUNC_POINTERS = 0x9

export const S_ATTR_PURE_INSTRUCTIONS = 0x80000000

export const S_ATTR_DEBUG = 0x02000000

export const S_ATTR_SOME_INSTRUCTIONS = 0x00000400

export const PLATFORM_MACOS: MachoPlatform = 1

export const PLATFORM_IOS: MachoPlatform = 2

export const PLATFORM_TVOS: MachoPlatform = 3

export const PLATFORM_WATCHOS: MachoPlatform = 4

export const PLATFORM_BRIDGEOS: MachoPlatform = 5

export const PLATFORM_MACCATALYST: MachoPlatform = 6

export const REBASE_TYPE_POINTER = 1

export const REBASE_TYPE_TEXT_ABSOLUTE32 = 2

export const REBASE_TYPE_TEXT_PCREL32 = 3

export const REBASE_OPCODE_MASK = 0xF0

export const REBASE_IMMEDIATE_MASK = 0x0F

export const REBASE_OPCODE_DONE = 0x00

export const REBASE_OPCODE_SET_TYPE_IMM = 0x10

export const REBASE_OPCODE_SET_SEGMENT_AND_OFFSET_ULEB = 0x20

export const REBASE_OPCODE_ADD_ADDR_ULEB = 0x30

export const REBASE_OPCODE_ADD_ADDR_IMM_SCALED = 0x40

export const REBASE_OPCODE_DO_REBASE_IMM_TIMES = 0x50

export const REBASE_OPCODE_DO_REBASE_ULEB_TIMES = 0x60

export const REBASE_OPCODE_DO_REBASE_ADD_ADDR_ULEB = 0x70

export const REBASE_OPCODE_DO_REBASE_ULEB_TIMES_SKIPPING_ULEB = 0x80

export const BIND_TYPE_POINTER = 1

export const BIND_TYPE_TEXT_ABSOLUTE32 = 2

export const BIND_TYPE_TEXT_PCREL32 = 3

export const BIND_SPECIAL_DYLIB_SELF = 0

export const BIND_SPECIAL_DYLIB_MAIN_EXECUTABLE = -1

export const BIND_SPECIAL_DYLIB_FLAT_LOOKUP = -2

export const BIND_SPECIAL_DYLIB_WEAK_LOOKUP = -3

export const BIND_SYMBOL_FLAGS_WEAK_IMPORT = 0x1

export const BIND_OPCODE_MASK = 0xF0

export const BIND_IMMEDIATE_MASK = 0x0F

export const BIND_OPCODE_DONE = 0x00

export const BIND_OPCODE_SET_DYLIB_ORDINAL_IMM = 0x10

export const BIND_OPCODE_SET_DYLIB_ORDINAL_ULEB = 0x20

export const BIND_OPCODE_SET_DYLIB_SPECIAL_IMM = 0x30

export const BIND_OPCODE_SET_SYMBOL_TRAILING_FLAGS_IMM = 0x40

export const BIND_OPCODE_SET_TYPE_IMM = 0x50

export const BIND_OPCODE_SET_ADDEND_SLEB = 0x60

export const BIND_OPCODE_SET_SEGMENT_AND_OFFSET_ULEB = 0x70

export const BIND_OPCODE_ADD_ADDR_ULEB = 0x80

export const BIND_OPCODE_DO_BIND = 0x90

export const BIND_OPCODE_DO_BIND_ADD_ADDR_ULEB = 0xA0

export const BIND_OPCODE_DO_BIND_ADD_ADDR_IMM_SCALED = 0xB0

export const BIND_OPCODE_DO_BIND_ULEB_TIMES_SKIPPING_ULEB = 0xC0

export const BIND_OPCODE_THREADED = 0xD0

export const BIND_SUBOPCODE_THREADED_SET_BIND_ORDINAL_TABLE_SIZE_ULEB = 0x00

export const BIND_SUBOPCODE_THREADED_APPLY = 0x01

const MACHO_HEADER_SIZE64 = 8 * 4

let mutable machohdr = MachoHdr {}

let mutable load: [MachoLoad] = nil

let mutable macho_platform: MachoPlatform = 0

let mutable seg: [MachoSeg; 16] = ([MachoSeg; 16])::zero()

let mutable nseg: integer = 0

let mutable ndebug: integer = 0

let mutable nsect: integer = 0

export const SYM_KIND_LOCAL = 0

export const SYM_KIND_EXTDEF = 1

export const SYM_KIND_UNDEF = 2

export const NUM_SYM_KIND = 3

let mutable nkind: [integer; 3] = ([integer; 3])::zero()

let mutable sortsym: [loader::Sym] = nil

let mutable nsortsym: integer = 0

// Amount of space left for adding load commands
// that refer to dynamic libraries. Because these have
// to go in the Mach-O header, we can't just pick a
// "big enough" header size. The initial header is
// one page, the non-dynamic library stuff takes
// up about 1300 bytes; we overestimate that as 2k.
let mutable load_budget = INITIAL_MACHO_HEADR - 2 * 1024

function get_macho_hdr() -> &MachoHdr {
    return &machohdr
}

// Create a new Mach-O load command. ndata is the number of 32-bit words for
// the data (not including the load command header).
function new_macho_load(arch: &sys::Arch, type_: uint32, mutable ndata: uint32) -> &MachoLoad {
    if arch.ptr_size == 8 and ndata & 1 != 0 {
        ndata += 1
    }
    load = load.appending(MachoLoad {})
    let mutable l = &load[load.length() - 1]
    l.type_ = type_
    l.data = ([uint32])::with_length(ndata)
    return l
}

function new_macho_seg(name: string, msect: integer) -> &MachoSeg {
    if nseg >= seg.length() {
        exitf("too many segs")
    }
    let mutable s = &seg[nseg]
    nseg += 1
    s.name = name
    s.msect = msect as uint32
    s.sect = ([MachoSect])::with_length(msect)
    return s
}

function new_macho_sect(mutable seg: &MachoSeg, name: string, segname: string) -> &MachoSect {
    if seg.nsect >= seg.msect {
        exitf("too many sects in segment %s", seg.name)
    }
    let mutable s = &seg.sect[seg.nsect]
    seg.nsect += 1
    s.name = name
    s.segname = segname
    nsect += 1
    return s
}

let mutable dylib: [string] = nil

let mutable linkoff: int64 = 0

function machowrite(mutable ctxt: &Link, arch: &sys::Arch, mutable out: &OutBuf, linkmode: LinkMode) -> integer {
    let o1 = out.offset()
    let mutable loadsize = 4 * 4 * ndebug
    for i in 0..<load.length() {
        loadsize += 4 * (load[i].data.length() + 2)
    }
    if arch.ptr_size == 8 {
        loadsize += 18 * 4 * nseg
        loadsize += 20 * 4 * nsect
    } else {
        loadsize += 14 * 4 * nseg
        loadsize += 17 * 4 * nsect
    }
    if arch.ptr_size == 8 {
        out.write32(MH_MAGIC_64)
    } else {
        out.write32(MH_MAGIC)
    }
    out.write32(machohdr.cpu)
    out.write32(machohdr.subcpu)
    if linkmode == LINK_EXTERNAL {
        out.write32(MH_OBJECT)
    } else {
        out.write32(MH_EXECUTE)
    }
    out.write32((load.length() as uint32) + (nseg as uint32) + (ndebug as uint32))
    out.write32(loadsize as uint32)
    let mutable flags = 0 as uint32
    if nkind[SYM_KIND_UNDEF] == 0 {
        flags |= MH_NOUNDEFS
    }
    if ctxt.target.is_pie() and linkmode == LINK_INTERNAL {
        flags |= MH_PIE | MH_DYLDLINK
    }
    out.write32(flags)
    if arch.ptr_size == 8 {
        out.write32(0)
    }
    {
        let mutable i = 0
        while i < nseg {
            let mutable s = &seg[i]
            if arch.ptr_size == 8 {
                out.write32(imacho::LC_SEGMENT_64)
                out.write32(72 + 80 * s.nsect)
                out.write_string_n(s.name, 16)
                out.write64(s.vaddr)
                out.write64(s.vsize)
                out.write64(s.fileoffset)
                out.write64(s.filesize)
                out.write32(s.prot1)
                out.write32(s.prot2)
                out.write32(s.nsect)
                out.write32(s.flag)
            } else {
                out.write32(imacho::LC_SEGMENT)
                out.write32(56 + 68 * s.nsect)
                out.write_string_n(s.name, 16)
                out.write32(s.vaddr as uint32)
                out.write32(s.vsize as uint32)
                out.write32(s.fileoffset as uint32)
                out.write32(s.filesize as uint32)
                out.write32(s.prot1)
                out.write32(s.prot2)
                out.write32(s.nsect)
                out.write32(s.flag)
            }
            {
                let mutable j = 0 as uint32
                while j < s.nsect {
                    let t = &s.sect[j]
                    if arch.ptr_size == 8 {
                        out.write_string_n(t.name, 16)
                        out.write_string_n(t.segname, 16)
                        out.write64(t.addr)
                        out.write64(t.size)
                        out.write32(t.off)
                        out.write32(t.align)
                        out.write32(t.reloc)
                        out.write32(t.nreloc)
                        out.write32(t.flag)
                        out.write32(t.res1)
                        out.write32(t.res2)
                        out.write32(0)
                    } else {
                        out.write_string_n(t.name, 16)
                        out.write_string_n(t.segname, 16)
                        out.write32(t.addr as uint32)
                        out.write32(t.size as uint32)
                        out.write32(t.off)
                        out.write32(t.align)
                        out.write32(t.reloc)
                        out.write32(t.nreloc)
                        out.write32(t.flag)
                        out.write32(t.res1)
                        out.write32(t.res2)
                    }
                    j += 1
                }
            }
            i += 1
        }
    }
    for i in 0..<load.length() {
        let l = &load[i]
        out.write32(l.type_)
        out.write32(4 * ((l.data.length() as uint32) + 2))
        {
            let mutable j = 0
            while j < l.data.length() {
                out.write32(l.data[j])
                j += 1
            }
        }
    }
    return (out.offset() - o1) as integer
}

type MacVersionFlag = [byte; 3]

export function (f: &MacVersionFlag).string() -> string {
    return fmt::sprintf("%d.%d.%d", f[0], f[1], f[2])
}

export function (mutable f: &MacVersionFlag).set(s: string) -> Error {
    let mutable parsed: MacVersionFlag = MacVersionFlag::zero()
    let nums = strings::split(s, ".")
    if nums.length() > 3 {
        jump 'error
    }
    for (i, num) in nums {
        let (n, err) = strconv::atoi(num)
        if err != nil or n < 0 or n > 0xFF {
            jump 'error
        }
        parsed[i] = n as byte
    }
    *f = parsed
    return nil
    label 'error:
    return fmt::errorf("invalid version %q", s)
}

function (f: &MacVersionFlag).version() -> uint32 {
    return ((f[0] as uint32) << 16) | ((f[1] as uint32) << 8) | (f[2] as uint32)
}

// On advice from Apple engineers, we keep macOS set to the
// oldest supported macOS version but keep macSDK to the newest
// tested OS/SDK version. If these defaults are not good enough,
// the -macos and -macsdk linker flags can override them.
// For past problems involving these values, see
// go.dev/issue/30488
// go.dev/issue/56784
// go.dev/issue/77917
let mutable mac_os: MacVersionFlag = [13, 0, 0]

let mutable mac_sdk: MacVersionFlag = [26, 2, 0]

function (mutable ctxt: &Link).domacho() {
    if *flag_d {
        return
    }
    for h in hostobj {
        let (load, err) = hostobj_macho_platform(&h)
        if err != nil {
            exitf("%v", err)
        }
        if load != nil and load.platform != PLATFORM_MACOS {
            let ml = new_macho_load(ctxt.target.arch, load.cmd.type_, load.cmd.data.length() as uint32)
            ml.data.copy_from(load.cmd.data)
            break
        }
    }
    if macho_platform == 0 {
        macho_platform = PLATFORM_MACOS
        if buildcfg::goos == "ios" {
            macho_platform = PLATFORM_IOS
        }
        if load == nil and macho_platform == PLATFORM_MACOS {
            let mutable ml = new_macho_load(ctxt.target.arch, imacho::LC_BUILD_VERSION, 4)
            ml.data[0] = macho_platform as uint32
            ml.data[1] = mac_os.version()
            ml.data[2] = mac_sdk.version()
            ml.data[3] = 0
        }
    }
    let mutable s = ctxt.loader.lookup_or_create_sym(".machosymstr", 0)
    let mutable sb = ctxt.loader.make_symbol_updater(s)
    sb.set_type(sym::SMACHOSYMSTR)
    sb.set_reachable(true)
    sb.add_uint8(' ')
    sb.add_uint8('\x00')
    s = ctxt.loader.lookup_or_create_sym(".machosymtab", 0)
    sb = ctxt.loader.make_symbol_updater(s)
    sb.set_type(sym::SMACHOSYMTAB)
    sb.set_reachable(true)
    if ctxt.target.is_internal() {
        s = ctxt.loader.lookup_or_create_sym(".plt", 0)
        sb = ctxt.loader.make_symbol_updater(s)
        sb.set_type(sym::SMACHOPLT)
        sb.set_reachable(true)
        s = ctxt.loader.lookup_or_create_sym(".got", 0)
        sb = ctxt.loader.make_symbol_updater(s)
        if ctxt.target.use_relro() {
            sb.set_type(sym::SMACHORELROSECT)
        } else {
            sb.set_type(sym::SMACHOGOT)
        }
        sb.set_reachable(true)
        sb.set_align(4)
        s = ctxt.loader.lookup_or_create_sym(".linkedit.plt", 0)
        sb = ctxt.loader.make_symbol_updater(s)
        sb.set_type(sym::SMACHOINDIRECTPLT)
        sb.set_reachable(true)
        s = ctxt.loader.lookup_or_create_sym(".linkedit.got", 0)
        sb = ctxt.loader.make_symbol_updater(s)
        sb.set_type(sym::SMACHOINDIRECTGOT)
        sb.set_reachable(true)
    }
    if ctxt.target.is_external() {
        s = ctxt.loader.lookup_or_create_sym(".llvmasm", 0)
        sb = ctxt.loader.make_symbol_updater(s)
        sb.set_type(sym::SMACHO)
        sb.set_reachable(true)
        sb.add_uint8(0)
    }
    if ctxt.target.build_mode == BUILD_MODE_PLUGIN {
        for name in ["_cgo_topofstack", "__cgo_topofstack", "_cgo_panic", "crosscall2"] {
            let mutable ver = 0
            if name == "_cgo_panic" {
                ver = abi_internal_ver
            }
            let s = ctxt.loader.lookup(name, ver)
            if s != 0 {
                ctxt.loader.set_attr_cgo_export_dynamic(s, false)
            }
        }
    }
}

function machoadddynlib(lib: string, linkmode: LinkMode) {
    if seenlib[lib] or linkmode == LINK_EXTERNAL {
        return
    }
    seenlib[lib] = true
    load_budget -= (lib.length() + 7) / 8 * 8 + 24
    if load_budget < 0 {
        headr += 4096
        *flag_text_addr += 4096
        load_budget += 4096
    }
    dylib = dylib.appending(lib)
}

function machoshbits(mutable ctxt: &Link, mseg: &MachoSeg, sect: &sym::Section, segname: string) {
    let buf = "__" + strings::replace_all(sect.name[1..], ".", "_")
    let mutable msect = new_macho_sect(mseg, buf, segname)
    if sect.rellen > 0 {
        msect.reloc = sect.reloff as uint32
        msect.nreloc = (sect.rellen / 8) as uint32
    }
    while 1 << msect.align < sect.align {
        msect.align += 1
    }
    msect.addr = sect.vaddr
    msect.size = sect.length
    if sect.vaddr < sect.seg.vaddr + sect.seg.filelen {
        if sect.length > sect.seg.vaddr + sect.seg.filelen - sect.vaddr {
            errorf("macho cannot represent section %s crossing data and bss", sect.name)
        }
        msect.off = (sect.seg.fileoff + sect.vaddr - sect.seg.vaddr) as uint32
    } else {
        msect.off = 0
        msect.flag |= S_ZEROFILL
    }
    if sect.rwx & 1 != 0 {
        msect.flag |= S_ATTR_SOME_INSTRUCTIONS
    }
    if sect.name == ".text" {
        msect.flag |= S_ATTR_PURE_INSTRUCTIONS
    }
    if sect.name == ".plt" {
        msect.name = "__symbol_stub1"
        msect.flag = S_ATTR_PURE_INSTRUCTIONS | S_ATTR_SOME_INSTRUCTIONS | S_SYMBOL_STUBS
        msect.res1 = 0
        msect.res2 = 6
    }
    if sect.name == ".got" {
        msect.name = "__got"
        msect.flag = S_NON_LAZY_SYMBOL_POINTERS
        msect.res1 = (ctxt.loader.sym_size(ctxt.arch_syms.link_edit_plt) / 4) as uint32
    }
    if sect.name == ".init_array" {
        msect.name = "__mod_init_func"
        msect.flag = S_MOD_INIT_FUNC_POINTERS
    }
    if sect.name == ".llvmasm" {
        msect.name = "__asm"
        msect.segname = "__LLVM"
    }
    if segname == "__DWARF" {
        msect.flag |= S_ATTR_DEBUG
    }
}

function asmb_macho(mutable ctxt: &Link) {
    let machlink = do_macho_link(ctxt)
    if ctxt.target.is_external() {
        let symo = (segdwarf.fileoff + (rnd(segdwarf.filelen as int64, *flag_round) as uint64) + (machlink as uint64)) as int64
        ctxt.out.seek_set(symo)
        macho_emit_reloc(ctxt)
    }
    ctxt.out.seek_set(0)
    let mutable ldr = ctxt.loader
    let va = *flag_text_addr - (headr as int64)
    let mutable mh = get_macho_hdr()
    when ctxt.target.arch.family is {
        sys::AMD64 => {
            mh.cpu = MACHO_CPU_AMD64
            mh.subcpu = MACHO_SUBCPU_X86
        }
        sys::ARM64 => {
            mh.cpu = MACHO_CPU_ARM64
            mh.subcpu = MACHO_SUBCPU_ARM64_ALL
        }
        _ => {
            exitf("unknown macho architecture: %v", ctxt.target.arch.family)
        }
    }
    let mutable ms: &MachoSeg = nil
    if ctxt.target.link_mode == LINK_EXTERNAL {
        ms = new_macho_seg("", 40)
        ms.fileoffset = segtext.fileoff
        ms.filesize = segdwarf.fileoff + segdwarf.filelen - segtext.fileoff
        ms.vsize = segdwarf.vaddr + segdwarf.length - segtext.vaddr
    }
    if ctxt.target.link_mode != LINK_EXTERNAL {
        ms = new_macho_seg("__PAGEZERO", 0)
        ms.vsize = va as uint64
    }
    let v = rnd(((headr as uint64) + segtext.length) as int64, *flag_round)
    let mutable mstext: &MachoSeg = nil
    if ctxt.target.link_mode != LINK_EXTERNAL {
        ms = new_macho_seg("__TEXT", 20)
        ms.vaddr = va as uint64
        ms.vsize = v as uint64
        ms.fileoffset = 0
        ms.filesize = v as uint64
        ms.prot1 = 7
        ms.prot2 = 5
        mstext = ms
    }
    for sect in segtext.sections {
        machoshbits(ctxt, ms, sect, "__TEXT")
    }
    if ctxt.target.link_mode != LINK_EXTERNAL and segrelrodata.length > 0 {
        ms = new_macho_seg("__DATA_CONST", 20)
        ms.vaddr = segrelrodata.vaddr
        ms.vsize = segrelrodata.length
        ms.fileoffset = segrelrodata.fileoff
        ms.filesize = segrelrodata.filelen
        ms.prot1 = 3
        ms.prot2 = 3
        ms.flag = 0x10
    }
    for sect in segrelrodata.sections {
        machoshbits(ctxt, ms, sect, "__DATA_CONST")
    }
    if ctxt.target.link_mode != LINK_EXTERNAL {
        ms = new_macho_seg("__DATA", 20)
        ms.vaddr = segdata.vaddr
        ms.vsize = segdata.length
        ms.fileoffset = segdata.fileoff
        ms.filesize = segdata.filelen
        ms.prot1 = 3
        ms.prot2 = 3
    }
    for sect in segdata.sections {
        machoshbits(ctxt, ms, sect, "__DATA")
    }
    if not (*flag_w) {
        if ctxt.target.link_mode != LINK_EXTERNAL {
            ms = new_macho_seg("__DWARF", 20)
            ms.vaddr = segdwarf.vaddr
            ms.vsize = 0
            ms.fileoffset = segdwarf.fileoff
            ms.filesize = segdwarf.filelen
        }
        for sect in segdwarf.sections {
            machoshbits(ctxt, ms, sect, "__DWARF")
        }
    }
    if ctxt.target.link_mode != LINK_EXTERNAL {
        when ctxt.target.arch.family is {
            sys::AMD64 => {
                let mutable ml = new_macho_load(ctxt.target.arch, imacho::LC_UNIXTHREAD, 42 + 2)
                ml.data[0] = 4
                ml.data[1] = 42
                ml.data[2 + 32] = entryvalue(ctxt) as uint32
                ml.data[2 + 32 + 1] = (entryvalue(ctxt) >> 32) as uint32
            }
            sys::ARM64 => {
                let mutable ml = new_macho_load(ctxt.target.arch, imacho::LC_MAIN, 4)
                ml.data[0] = ((entryvalue(ctxt) as uint64) - (segtext.vaddr - (headr as uint64))) as uint32
                ml.data[1] = (((entryvalue(ctxt) as uint64) - (segtext.vaddr - (headr as uint64))) >> 32) as uint32
            }
            _ => {
                exitf("unknown macho architecture: %v", ctxt.target.arch.family)
            }
        }
    }
    let mutable codesig_off: int64 = 0
    if not (*flag_d) {
        let s1 = ldr.sym_size(ldr.lookup(".machorebase", 0))
        let s2 = ldr.sym_size(ldr.lookup(".machobind", 0))
        let s3 = ldr.sym_size(ldr.lookup(".machosymtab", 0))
        let s4 = ldr.sym_size(ctxt.arch_syms.link_edit_plt)
        let s5 = ldr.sym_size(ctxt.arch_syms.link_edit_got)
        let s6 = ldr.sym_size(ldr.lookup(".machosymstr", 0))
        let s7 = ldr.sym_size(ldr.lookup(".machocodesig", 0))
        if ctxt.target.link_mode != LINK_EXTERNAL {
            let mutable ms = new_macho_seg("__LINKEDIT", 0)
            ms.vaddr = rnd((segdata.vaddr + segdata.length) as int64, *flag_round) as uint64
            ms.vsize = (s1 + s2 + s3 + s4 + s5 + s6 + s7) as uint64
            ms.fileoffset = linkoff as uint64
            ms.filesize = ms.vsize
            ms.prot1 = 1
            ms.prot2 = 1
            codesig_off = linkoff + s1 + s2 + s3 + s4 + s5 + s6
        }
        if ctxt.target.link_mode != LINK_EXTERNAL and ctxt.target.is_pie() {
            let mutable ml = new_macho_load(ctxt.target.arch, imacho::LC_DYLD_INFO_ONLY, 10)
            ml.data[0] = linkoff as uint32
            ml.data[1] = s1 as uint32
            ml.data[2] = (linkoff + s1) as uint32
            ml.data[3] = s2 as uint32
            ml.data[4] = 0
            ml.data[5] = 0
            ml.data[6] = 0
            ml.data[7] = 0
            ml.data[8] = 0
            ml.data[9] = 0
        }
        let mutable ml = new_macho_load(ctxt.target.arch, imacho::LC_SYMTAB, 4)
        ml.data[0] = (linkoff + s1 + s2) as uint32
        ml.data[1] = nsortsym as uint32
        ml.data[2] = (linkoff + s1 + s2 + s3 + s4 + s5) as uint32
        ml.data[3] = s6 as uint32
        if ctxt.target.link_mode != LINK_EXTERNAL {
            machodysymtab(ctxt, linkoff + s1 + s2)
            let mutable ml = new_macho_load(ctxt.target.arch, imacho::LC_LOAD_DYLINKER, 6)
            ml.data[0] = 12
            stringtouint32(ml.data[1..], "/usr/lib/dyld")
            for lib in dylib {
                ml = new_macho_load(ctxt.target.arch, imacho::LC_LOAD_DYLIB, 4 + ((lib.length() as uint32) + 1 + 7) / 8 * 2)
                ml.data[0] = 24
                ml.data[1] = 0
                ml.data[2] = 0
                ml.data[3] = 0
                stringtouint32(ml.data[4..], lib)
            }
        }
        if ctxt.target.is_internal() and *flag_host_buildid != "none" {
            let mutable ml = new_macho_load(ctxt.target.arch, imacho::LC_UUID, 4)
            let uuid: [byte; 16] = ([byte; 16])::zero()
            if buildinfo.length() >= 16 {
                uuid[..].copy_from(buildinfo)
            } else {
                uuid[..].copy_from(uuid_from_hash(hash::sum32(ctxt.out.data())))
            }
            ml.data[0] = ctxt.target.arch.byte_order.uint32(uuid[0..])
            ml.data[1] = ctxt.target.arch.byte_order.uint32(uuid[4..])
            ml.data[2] = ctxt.target.arch.byte_order.uint32(uuid[8..])
            ml.data[3] = ctxt.target.arch.byte_order.uint32(uuid[12..])
        }
        if ctxt.target.is_internal() and ctxt.need_code_sign() {
            let mutable ml = new_macho_load(ctxt.target.arch, imacho::LC_CODE_SIGNATURE, 2)
            ml.data[0] = codesig_off as uint32
            ml.data[1] = s7 as uint32
        }
    }
    let a = machowrite(ctxt, ctxt.target.arch, ctxt.out, ctxt.target.link_mode)
    if a as int32 > headr {
        exitf("HEADR too small: %d > %d", a, headr)
    }
    if ctxt.target.is_internal() and ctxt.need_code_sign() {
        let cs = ldr.lookup(".machocodesig", 0)
        let data = ctxt.out.data()
        if data.length() as int64 != codesig_off {
            panic("wrong size")
        }
        codesign::sign(ldr.data(cs), bytes::new_buffer(data), "a.out", codesig_off, mstext.fileoffset as int64, mstext.filesize as int64, ctxt.target.is_exe() or ctxt.target.is_pie())
        ctxt.out.seek_set(codesig_off)
        ctxt.out.write(ldr.data(cs))
    }
}

function symkind(mutable ldr: &loader::Loader, s: loader::Sym) -> integer {
    {
        let t = ldr.sym_type(s)
        if t == sym::SDYNIMPORT or t == sym::SHOSTOBJ or t == sym::SUNDEFEXT {
            return SYM_KIND_UNDEF
        }
    }
    if ldr.attr_cgo_export(s) {
        return SYM_KIND_EXTDEF
    }
    return SYM_KIND_LOCAL
}

function collectmachosyms(mutable ctxt: &Link) {
    let mutable ldr = ctxt.loader
    let addsym = function(s: loader::Sym) {
        sortsym = sortsym.appending(s)
        nkind[symkind(ldr, s)] += 1
    }
    if not (*flag_s) {
        if not ctxt.dynlinking_go() {
            let s = ldr.lookup("runtime.text", 0)
            if ldr.sym_type(s).is_text() {
                addsym(s)
            }
        }
        for n in 0..<segtext.sections[1..].length() {
            let s = ldr.lookup(fmt::sprintf("runtime.text.%d", n + 1), 0)
            if s != 0 {
                addsym(s)
            } else {
                break
            }
        }
        if not ctxt.dynlinking_go() {
            let s = ldr.lookup("runtime.etext", 0)
            if ldr.sym_type(s).is_text() {
                addsym(s)
            }
        }
    }
    for s in ctxt.textp {
        if *flag_s and not ldr.attr_cgo_export_dynamic(s) {
            continue
        }
        addsym(s)
    }
    let should_be_in_symbol_table = function(s: loader::Sym) -> boolean {
        if ldr.attr_not_in_symbol_table(s) {
            return false
        }
        let name = ldr.sym_name(s)
        if name == "" or name[0] == '.' {
            return false
        }
        return true
    }
    {
        let mutable s = 1 as loader::Sym
        while s < ldr.n_sym() as loader::Sym {
            if not ldr.attr_reachable(s) {
                s += 1
                continue
            }
            let t = ldr.sym_type(s)
            if t >= sym::SELFRXSECT and t < sym::S_FIRST_UNALLOCATED {
                if t == sym::STLSBSS {
                    s += 1
                    continue
                }
                if not should_be_in_symbol_table(s) {
                    s += 1
                    continue
                }
                if *flag_s and not ldr.attr_cgo_export_dynamic(s) {
                    s += 1
                    continue
                }
                addsym(s)
                s += 1
                continue
            }
            when t is {
                sym::SDYNIMPORT | sym::SHOSTOBJ | sym::SUNDEFEXT => {
                    addsym(s)
                }
            }
            if t == sym::SDYNIMPORT and ldr.sym_dynimplib(s) == "/usr/lib/libSystem.B.dylib" {
                if macho_platform == PLATFORM_MACOS or macho_platform == PLATFORM_MACCATALYST {
                    {
                        let n = ldr.sym_extname(s)
                        when n is {
                            "fdopendir" => {
                                when buildcfg::goarch is {
                                    "amd64" => {
                                        ldr.set_sym_extname(s, n + "$INODE64")
                                    }
                                }
                            }
                            "readdir_r" | "getfsstat" => {
                                when buildcfg::goarch is {
                                    "amd64" => {
                                        ldr.set_sym_extname(s, n + "$INODE64")
                                    }
                                }
                            }
                        }
                    }
                }
            }
            s += 1
        }
    }
    nsortsym = sortsym.length()
}

function machosymorder(ctxt: &Link) {
    let mutable ldr = ctxt.loader
    for s in ctxt.dynexp {
        if not ldr.attr_reachable(s) {
            panic("dynexp symbol is not reachable")
        }
    }
    collectmachosyms(ctxt)
    sort::slice(sortsym[..<nsortsym], function(i: integer, j: integer) -> boolean {
        let s1 = sortsym[i]
        let s2 = sortsym[j]
        let k1 = symkind(ldr, s1)
        let k2 = symkind(ldr, s2)
        if k1 != k2 {
            return k1 < k2
        }
        return ldr.sym_extname(s1) < ldr.sym_extname(s2)
    })
    for (i, s) in sortsym {
        ldr.set_sym_dynid(s, i as int32)
    }
}

// add_macho_sym adds s to Mach-O symbol table, used in GenSymLate.
// Currently only used on ARM64 when external linking.
export function add_macho_sym(mutable ldr: &loader::Loader, s: loader::Sym) {
    ldr.set_sym_dynid(s, nsortsym as int32)
    sortsym = sortsym.appending(s)
    nsortsym += 1
    nkind[symkind(ldr, s)] += 1
}

// macho_should_export reports whether a symbol needs to be exported.
// When dynamically linking, all non-local variables and plugin-exported
// symbols need to be exported.
function macho_should_export(mutable ctxt: &Link, mutable ldr: &loader::Loader, s: loader::Sym) -> boolean {
    if not ctxt.dynlinking_go() or ldr.attr_local(s) or (ldr.is_content_hashed(s) and ldr.sym_type(s).is_text()) {
        return false
    }
    if ctxt.target.build_mode == BUILD_MODE_PLUGIN and strings::has_prefix(ldr.sym_extname(s), objabi::path_to_prefix(*flag_plugin_path)) {
        return true
    }
    let name = ldr.sym_name(s)
    if strings::has_prefix(name, "go:itab.") {
        return true
    }
    if strings::has_prefix(name, "type:") and not strings::has_prefix(name, "type:.") {
        return true
    }
    if strings::has_prefix(name, "go:link.pkghash") {
        return true
    }
    return ldr.sym_type(s) >= sym::S_FIRST_WRITABLE
}

function machosymtab(ctxt: &Link) {
    let mutable ldr = ctxt.loader
    let mutable symtab = ldr.create_sym_for_update(".machosymtab", 0)
    let mutable symstr = ldr.create_sym_for_update(".machosymstr", 0)
    for s in sortsym[..<nsortsym] {
        symtab.add_uint32(ctxt.target.arch, symstr.size() as uint32)
        let export_item = macho_should_export(ctxt, ldr, s)
        symstr.add_uint8('_')
        let mutable name = strings::replace_all(ldr.sym_extname(s), "·", ".")
        name = mangle_abi_name(ctxt, ldr, s, name)
        symstr.addstring(name)
        {
            let t = ldr.sym_type(s)
            if t == sym::SDYNIMPORT or t == sym::SHOSTOBJ or t == sym::SUNDEFEXT {
                symtab.add_uint8(0x01)
                symtab.add_uint8(0)
                symtab.add_uint16(ctxt.target.arch, 0)
                symtab.add_uint_xx(ctxt.target.arch, 0, ctxt.target.arch.ptr_size)
            } else {
                if export_item or ldr.attr_cgo_export_dynamic(s) {
                    symtab.add_uint8(0x0f)
                } else if ldr.attr_cgo_export_static(s) {
                    symtab.add_uint8(0x1f)
                } else {
                    symtab.add_uint8(0x0e)
                }
                let mutable o = s
                {
                    let outer = ldr.outer_sym(o)
                    if outer != 0 {
                        o = outer
                    }
                }
                if ldr.sym_sect(o) == nil {
                    ldr.errorf(s, "missing section for symbol")
                    symtab.add_uint8(0)
                } else {
                    symtab.add_uint8(ldr.sym_sect(o).extnum as uint8)
                }
                symtab.add_uint16(ctxt.target.arch, 0)
                symtab.add_uint_xx(ctxt.target.arch, ldr.sym_addr(s) as uint64, ctxt.target.arch.ptr_size)
            }
        }
    }
}

function machodysymtab(ctxt: &Link, base: int64) {
    let mutable ml = new_macho_load(ctxt.target.arch, imacho::LC_DYSYMTAB, 18)
    let mutable n = 0
    ml.data[0] = n as uint32
    ml.data[1] = nkind[SYM_KIND_LOCAL] as uint32
    n += nkind[SYM_KIND_LOCAL]
    ml.data[2] = n as uint32
    ml.data[3] = nkind[SYM_KIND_EXTDEF] as uint32
    n += nkind[SYM_KIND_EXTDEF]
    ml.data[4] = n as uint32
    ml.data[5] = nkind[SYM_KIND_UNDEF] as uint32
    ml.data[6] = 0
    ml.data[7] = 0
    ml.data[8] = 0
    ml.data[9] = 0
    ml.data[10] = 0
    ml.data[11] = 0
    let mutable ldr = ctxt.loader
    let s1 = ldr.sym_size(ldr.lookup(".machosymtab", 0))
    let s2 = ldr.sym_size(ctxt.arch_syms.link_edit_plt)
    let s3 = ldr.sym_size(ctxt.arch_syms.link_edit_got)
    ml.data[12] = (base + s1) as uint32
    ml.data[13] = ((s2 + s3) / 4) as uint32
    ml.data[14] = 0
    ml.data[15] = 0
    ml.data[16] = 0
    ml.data[17] = 0
}

function do_macho_link(mutable ctxt: &Link) -> int64 {
    machosymtab(ctxt)
    macho_dyld_info(ctxt)
    let mutable ldr = ctxt.loader
    let s1 = ldr.lookup(".machorebase", 0)
    let s2 = ldr.lookup(".machobind", 0)
    let s3 = ldr.lookup(".machosymtab", 0)
    let s4 = ctxt.arch_syms.link_edit_plt
    let s5 = ctxt.arch_syms.link_edit_got
    let s6 = ldr.lookup(".machosymstr", 0)
    let mutable size = ldr.sym_size(s1) + ldr.sym_size(s2) + ldr.sym_size(s3) + ldr.sym_size(s4) + ldr.sym_size(s5) + ldr.sym_size(s6)
    if size % 16 != 0 {
        let n = 16 - size % 16
        let mutable s6b = ldr.make_symbol_updater(s6)
        s6b.ext_sym_payload.grow(s6b.size() + n)
        s6b.set_size(s6b.size() + n)
        size += n
    }
    if size > 0 {
        linkoff = rnd(((headr as uint64) + segtext.length) as int64, *flag_round) + rnd(segrelrodata.filelen as int64, *flag_round) + rnd(segdata.filelen as int64, *flag_round) + rnd(segdwarf.filelen as int64, *flag_round)
        ctxt.out.seek_set(linkoff)
        ctxt.out.write(ldr.data(s1))
        ctxt.out.write(ldr.data(s2))
        ctxt.out.write(ldr.data(s3))
        ctxt.out.write(ldr.data(s4))
        ctxt.out.write(ldr.data(s5))
        ctxt.out.write(ldr.data(s6))
        let s7 = macho_code_sig_sym(ctxt, linkoff + size)
        size += ldr.sym_size(s7)
    }
    return rnd(size, *flag_round)
}

function machorelocsect(ctxt: &Link, mutable out: &OutBuf, sect: &sym::Section, mutable syms: [loader::Sym]) {
    if sect.vaddr >= sect.seg.vaddr + sect.seg.filelen {
        return
    }
    let mutable ldr = ctxt.loader
    for (i, s) in syms {
        if not ldr.attr_reachable(s) {
            continue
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
                if not ldr.attr_reachable(rr.xsym) {
                    ldr.errorf(s, "unreachable reloc %d (%s) target %v", r.type(), sym::reloc_name(ctxt.target.arch, r.type()), ldr.sym_name(rr.xsym))
                }
                if not thearch.machoreloc1(ctxt.target.arch, out, ldr, s, rr, (((ldr.sym_value(s) + (r.reloc.off() as int64)) as uint64) - sect.vaddr) as int64) {
                    ldr.errorf(s, "unsupported obj reloc %d (%s)/%d to %s", r.type(), sym::reloc_name(ctxt.target.arch, r.type()), r.reloc.siz(), ldr.sym_name(r.sym()))
                }
                ri += 1
            }
        }
    }
    if out.offset() as uint64 != sect.reloff + sect.rellen {
        panic("machorelocsect: size mismatch")
    }
}

function macho_emit_reloc(mutable ctxt: &Link) {
    while ctxt.out.offset() & 7 != 0 {
        ctxt.out.write8(0)
    }
    size_ext_relocs(ctxt, thearch.machoreloc_size)
    let (reloc_sect, mutable wg) = reloc_sect_fn(ctxt, machorelocsect)
    reloc_sect(ctxt, segtext.sections[0], ctxt.textp)
    for sect in segtext.sections[1..] {
        if sect.name == ".text" {
            reloc_sect(ctxt, sect, ctxt.textp)
        } else {
            reloc_sect(ctxt, sect, ctxt.datap)
        }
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

// hostobj_macho_platform returns the first platform load command found
// in the host object, if any.
function hostobj_macho_platform(h: &Hostobj) -> (&MachoPlatformLoad, Error) {
    let (mutable f, mutable err) = os::open(h.file)
    if err != nil {
        return (nil, fmt::errorf("%s: failed to open host object: %v\n", h.file, err))
    }
    defer f.close()
    let sr = io::new_section_reader(f, h.off, h.length)
    let mutable m: &macho::File = nil
    (m, err) = macho::new_file(sr)
    if err != nil {
        return (nil, nil)
    }
    return peek_macho_platform(m)
}

// peek_macho_platform returns the first LC_VERSION_MIN_* or LC_BUILD_VERSION
// load command found in the Mach-O file, if any.
function peek_macho_platform(m: &macho::File) -> (&MachoPlatformLoad, Error) {
    for cmd in m.loads {
        let raw = cmd.raw()
        let mutable ml = MachoLoad { type_: m.byte_order.uint32(raw) }
        let data = raw[8..]
        let mutable p: MachoPlatform = 0
        when ml.type_ is {
            imacho::LC_VERSION_MIN_IPHONEOS => {
                p = PLATFORM_IOS
            }
            imacho::LC_VERSION_MIN_MACOSX => {
                p = PLATFORM_MACOS
            }
            imacho::LC_VERSION_MIN_WATCHOS => {
                p = PLATFORM_WATCHOS
            }
            imacho::LC_VERSION_MIN_TVOS => {
                p = PLATFORM_TVOS
            }
            imacho::LC_BUILD_VERSION => {
                p = m.byte_order.uint32(data) as MachoPlatform
            }
            _ => {
                continue
            }
        }
        ml.data = ([uint32])::with_length(data.length() / 4)
        let r = bytes::new_reader(data)
        {
            let err = binary::read(r, m.byte_order, &ml.data)
            if err != nil {
                return (nil, err)
            }
        }
        return (&MachoPlatformLoad { platform: p, cmd: ml }, nil)
    }
    return (nil, nil)
}

// A rebase entry tells the dynamic linker the data at sym+off needs to be
// relocated when the in-memory image moves. (This is somewhat like, say,
// ELF R_X86_64_RELATIVE).
// For now, the only kind of entry we support is that the data is an absolute
// address. That seems all we need.
// In the binary it uses a compact stateful bytecode encoding. So we record
// entries as we go and build the table at the end.
struct MachoRebaseRecord {
    sym: loader::Sym,
    off: int64,
}

let mutable machorebase: [MachoRebaseRecord] = nil

export function macho_add_rebase(s: loader::Sym, off: int64) {
    machorebase = machorebase.appending(MachoRebaseRecord { sym: s, off: off })
}

// A bind entry tells the dynamic linker the data at sym+off should be bound
// to the address of the target symbol, which is a dynamic import.
// sym is the symbol containing the pointer (e.g. the GOT or a data symbol),
// off is the offset within that symbol, and targ is the dynamic import target.
// For now, the only kind of entry we support is that the data is an absolute
// address. That seems all we need.
// In the binary it uses a compact stateful bytecode encoding. So we record
// entries as we go and build the table at the end.
struct MachoBindRecord {
    sym: loader::Sym,
    off: int64,
    targ: loader::Sym,
}

let mutable machobind: [MachoBindRecord] = nil

export function macho_add_bind(sym: loader::Sym, off: int64, targ: loader::Sym) {
    machobind = machobind.appending(MachoBindRecord { sym: sym, off: off, targ: targ })
}

// Generate data for the dynamic linker, used in LC_DYLD_INFO_ONLY load command.
// See mach-o/loader.h, struct dyld_info_command, for the encoding.
// e.g. https://opensource.apple.com/source/xnu/xnu-6153.81.5/EXTERNAL_HEADERS/mach-o/loader.h
function macho_dyld_info(mutable ctxt: &Link) {
    let mutable ldr = ctxt.loader
    let mutable rebase = ldr.create_sym_for_update(".machorebase", 0)
    let mutable bind = ldr.create_sym_for_update(".machobind", 0)
    if not (ctxt.target.is_pie() and ctxt.target.is_internal()) {
        return
    }
    let seg_id = function(seg: &sym::Segment) -> uint8 {
        when seg is {
            &segtext => {
                return 1
            }
            &segrelrodata => {
                return 2
            }
            &segdata => {
                if segrelrodata.length > 0 {
                    return 3
                }
                return 2
            }
        }
        panic("unknown segment")
    }
    let dylib_id = function(s: loader::Sym) -> integer {
        let slib = ldr.sym_dynimplib(s)
        for (i, lib) in dylib {
            if lib == slib {
                return i + 1
            }
        }
        return BIND_SPECIAL_DYLIB_FLAT_LOOKUP
    }
    rebase.add_uint8(REBASE_OPCODE_SET_TYPE_IMM | REBASE_TYPE_POINTER)
    for r in machorebase {
        let seg = ldr.sym_sect(r.sym).seg
        let off = ((ldr.sym_value(r.sym) + r.off) as uint64) - seg.vaddr
        rebase.add_uint8(REBASE_OPCODE_SET_SEGMENT_AND_OFFSET_ULEB | seg_id(seg))
        rebase.add_uleb(off)
        rebase.add_uint8(REBASE_OPCODE_DO_REBASE_IMM_TIMES | 1)
    }
    rebase.add_uint8(REBASE_OPCODE_DONE)
    let mutable sz = rnd(rebase.size(), 8)
    rebase.ext_sym_payload.grow(sz)
    rebase.set_size(sz)
    bind.add_uint8(BIND_OPCODE_SET_TYPE_IMM | BIND_TYPE_POINTER)
    for r in machobind {
        let seg = ldr.sym_sect(r.sym).seg
        let off = ((ldr.sym_value(r.sym) + r.off) as uint64) - seg.vaddr
        bind.add_uint8(BIND_OPCODE_SET_SEGMENT_AND_OFFSET_ULEB | seg_id(seg))
        bind.add_uleb(off)
        let d = dylib_id(r.targ)
        if d > 0 and d < 128 {
            bind.add_uint8(BIND_OPCODE_SET_DYLIB_ORDINAL_IMM | ((d as uint8) & 0xf))
        } else if d >= 128 {
            bind.add_uint8(BIND_OPCODE_SET_DYLIB_ORDINAL_ULEB)
            bind.add_uleb(d as uint64)
        } else {
            bind.add_uint8(BIND_OPCODE_SET_DYLIB_SPECIAL_IMM | ((d as uint8) & 0xf))
        }
        let mutable flags = 0 as uint8
        if ldr.sym_weak_binding(r.targ) {
            flags |= BIND_SYMBOL_FLAGS_WEAK_IMPORT
        }
        bind.add_uint8(BIND_OPCODE_SET_SYMBOL_TRAILING_FLAGS_IMM | flags)
        bind.add_uint8('_')
        bind.addstring(ldr.sym_extname(r.targ))
        bind.add_uint8(BIND_OPCODE_DO_BIND)
    }
    bind.add_uint8(BIND_OPCODE_DONE)
    sz = rnd(bind.size(), 16)
    bind.ext_sym_payload.grow(sz)
    bind.set_size(sz)
}

// macho_code_sig_sym creates and returns a symbol for code signature.
// The symbol context is left as zeros, which will be generated at the end
// (as it depends on the rest of the file).
function macho_code_sig_sym(mutable ctxt: &Link, code_size: int64) -> loader::Sym {
    let mutable ldr = ctxt.loader
    let mutable cs = ldr.create_sym_for_update(".machocodesig", 0)
    if not ctxt.need_code_sign() or ctxt.target.is_external() {
        return cs.sym()
    }
    let sz = codesign::size(code_size, "a.out")
    cs.ext_sym_payload.grow(sz)
    cs.set_size(sz)
    return cs.sym()
}

// macho_code_sign code-signs Mach-O file fname with an ad-hoc signature.
// This is used for updating an external linker generated binary.
function macho_code_sign(mutable ctxt: &Link, fname: string) -> Error {
    let (mutable f, mutable err) = os::open_file(fname, os::O_RDWR, 0)
    if err != nil {
        return err
    }
    defer f.close()
    let mutable mf: &macho::File = nil
    (mf, err) = macho::new_file(f)
    if err != nil {
        return err
    }
    if mf.file_header.magic != macho::MAGIC64 {
        exitf("not 64-bit Mach-O file: %s", fname)
    }
    let mutable sig_off: int64 = 0
    let mutable sig_sz: int64 = 0
    let mutable cs_cmd_off: int64 = 0
    let mutable linkedit_off: int64 = 0
    let mutable linkedit_seg: &macho::Segment = nil
    let mutable text_seg: &macho::Segment = nil
    let mutable load_off = MACHO_HEADER_SIZE64 as int64
    let get32 = mf.byte_order.uint32
    for l in mf.loads {
        let data = l.raw()
        let cmd = get32(data)
        let sz = get32(data[4..])
        if cmd == imacho::LC_CODE_SIGNATURE {
            sig_off = get32(data[8..]) as int64
            sig_sz = get32(data[12..]) as int64
            cs_cmd_off = load_off
        }
        {
            let (seg, ok) = try_as<&macho::Segment>(l)
            if ok {
                when seg.segment_header.name is {
                    "__LINKEDIT" => {
                        linkedit_seg = seg
                        linkedit_off = load_off
                    }
                    "__TEXT" => {
                        text_seg = seg
                    }
                }
            }
        }
        load_off += sz as int64
    }
    if sig_off == 0 {
        return nil
    }
    let mutable fi: os::FileInfo = nil
    (fi, err) = f.stat()
    if err != nil {
        return err
    }
    if sig_off + sig_sz != fi.size() {
        return fmt::errorf("unexpected content after code signature")
    }
    let sz = codesign::size(sig_off, "a.out")
    if sz != sig_sz {
        let tmp: [byte; 8] = ([byte; 8])::zero()
        mf.byte_order.put_uint32(tmp[..<4], sz as uint32)
        (_, err) = f.write_at(tmp[..<4], cs_cmd_off + 12)
        if err != nil {
            return err
        }
        let seg_sz = sig_off + sz - (linkedit_seg.segment_header.offset as int64)
        mf.byte_order.put_uint64(tmp[..<8], seg_sz as uint64)
        (_, err) = f.write_at(tmp[..<8], linkedit_off + (unsafe::offsetof(macho::Segment64 {}.memsz) as int64))
        if err != nil {
            return err
        }
        (_, err) = f.write_at(tmp[..<8], linkedit_off + (unsafe::offsetof(macho::Segment64 {}.filesz) as int64))
        if err != nil {
            return err
        }
    }
    let cs = ([byte])::with_length(sz)
    codesign::sign(cs, f, "a.out", sig_off, text_seg.segment_header.offset as int64, text_seg.segment_header.filesz as int64, ctxt.target.is_exe() or ctxt.target.is_pie())
    (_, err) = f.write_at(cs, sig_off)
    if err != nil {
        return err
    }
    err = f.truncate(sig_off + sz)
    return err
}
