// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// 
// FIPS-140 Verification Support
// 
// See ../../../internal/obj/fips.go for a basic overview.
// This file is concerned with computing the hash of the FIPS code+data.
// Package obj has taken care of marking the FIPS symbols with the
// special types STEXTFIPS, SRODATAFIPS, SNOPTRDATAFIPS, and SDATAFIPS.
// 
// # FIPS Symbol Layout
// 
// The first order of business is collecting the FIPS symbols into
// contiguous sections of the final binary and identifying the start and
// end of those sections. The linker already tracks the start and end of
// the text section as runtime.text and runtime.etext, and similarly for
// other sections, but the implementation of those symbols is tricky and
// platform-specific. The problem is that they are zero-length
// pseudo-symbols that share addresses with other symbols, which makes
// everything harder. For the FIPS sections, we avoid that subtlety by
// defining actual non-zero-length symbols bracketing each section and
// use those symbols as the boundaries.
// 
// Specifically, we define a 1-byte symbol go:textfipsstart of type
// STEXTFIPSSTART and a 1-byte symbol go:textfipsend of type STEXTFIPSEND,
// and we place those two symbols immediately before and after the
// STEXTFIPS symbols. We do the same for SRODATAFIPS, SNOPTRDATAFIPS,
// and SDATAFIPS. Because the symbols are real (but otherwise unused) data,
// they can be treated as normal symbols for symbol table purposes and
// don't need the same kind of special handling that runtime.text and
// friends do.
// 
// Note that treating the FIPS text as starting at &go:textfipsstart and
// ending at &go:textfipsend means that go:textfipsstart is included in
// the verified data while go:textfipsend is not. That's fine: they are
// only framing and neither strictly needs to be in the hash.
// 
// The new special symbols are created by [loadfips].
// 
// # FIPS Info Layout
// 
// Having collated the FIPS symbols, we need to compute the hash
// and then leave both the expected hash and the FIPS address ranges
// for the run-time check in crypto/internal/fips140/check.
// We do that by creating a special symbol named go:fipsinfo of the form
// 
// struct {
// sum   [32]byte
// self  uintptr // points to start of struct
// sects [4]struct{
// start uintptr
// end   uintptr
// }
// }
// 
// The crypto/internal/fips140/check uses linkname to access this symbol,
// which is of course not included in the hash.
// 
// # FIPS Info Calculation
// 
// When using internal linking, [asmbfips] runs after writing the output
// binary but before code-signing it. It reads the relevant sections
// back from the output file, hashes them, and then writes the go:fipsinfo
// content into the output file.
// 
// When using external linking, especially with -buildmode=pie, we cannot
// predict the specific PLT index references that the linker will insert
// into the FIPS code sections, so we must read the final linked executable
// after external linking, compute the hash, and then write it back to the
// executable in the go:fipsinfo sum field. [hostlinkfips] does this.
// It finds go:fipsinfo easily because that symbol is given its own section
// (.go.fipsinfo on ELF, __go_fipsinfo on Mach-O), and then it can use the
// sections field to find the relevant parts of the executable, hash them,
// and fill in sum.
// 
// Both [asmbfips] and [hostlinkfips] need the same hash calculation code.
// The [fipsObj] type provides that calculation.
// 
// # Debugging
// 
// It is of course impossible to debug a mismatched hash directly:
// two random 32-byte strings differ. For debugging, the linker flag
// -fipso can be set to the name of a file (such as /tmp/fips.o)
// where the linker will write the “FIPS object” that is being hashed.
// 
// There is also commented-out code in crypto/internal/fips140/check that
// will write /tmp/fipscheck.o during the run-time verification.
// 
// When the hashes differ, the first step is to uncomment the
// /tmp/fipscheck.o-writing code and then rebuild with
// -ldflags=-fipso=/tmp/fips.o. Then when the hash check fails,
// compare /tmp/fips.o and /tmp/fipscheck.o to find the differences.
// 

// Translated from go1.27.5 src/cmd/link/internal/ld/fips140.go
module ld

import bufio
import bytes
import cmd.internal.obj
import cmd.internal.objabi
import cmd.link.internal.loader
import cmd.link.internal.sym
import crypto.hmac
import crypto.sha256
import debug.elf
import debug.macho
import debug.pe
import encoding.binary
import fmt
import hash
import io
import os

const ENABLE_FIPS = true

// fips_syms are the special FIPS section bracketing symbols.
let mutable fips_syms: [struct { name: string, kind: sym::SymKind, sym: loader::Sym, seg: &sym::Segment }] = [
    struct { name: string, kind: sym::SymKind, sym: loader::Sym, seg: &sym::Segment } { name: "go:textfipsstart", kind: sym::STEXTFIPSSTART, seg: &segtext },
    struct { name: string, kind: sym::SymKind, sym: loader::Sym, seg: &sym::Segment } { name: "go:textfipsend", kind: sym::STEXTFIPSEND },
    struct { name: string, kind: sym::SymKind, sym: loader::Sym, seg: &sym::Segment } { name: "go:rodatafipsstart", kind: sym::SRODATAFIPSSTART, seg: &segrodata },
    struct { name: string, kind: sym::SymKind, sym: loader::Sym, seg: &sym::Segment } { name: "go:rodatafipsend", kind: sym::SRODATAFIPSEND },
    struct { name: string, kind: sym::SymKind, sym: loader::Sym, seg: &sym::Segment } { name: "go:noptrdatafipsstart", kind: sym::SNOPTRDATAFIPSSTART, seg: &segdata },
    struct { name: string, kind: sym::SymKind, sym: loader::Sym, seg: &sym::Segment } { name: "go:noptrdatafipsend", kind: sym::SNOPTRDATAFIPSEND },
    struct { name: string, kind: sym::SymKind, sym: loader::Sym, seg: &sym::Segment } { name: "go:datafipsstart", kind: sym::SDATAFIPSSTART, seg: &segdata },
    struct { name: string, kind: sym::SymKind, sym: loader::Sym, seg: &sym::Segment } { name: "go:datafipsend", kind: sym::SDATAFIPSEND }
]

// fipsinfo is the loader symbol for go:fipsinfo.
let mutable fipsinfo: loader::Sym

const FIPS_MAGIC = "\xff Go fipsinfo \xff\x00"

const FIPS_MAGIC_LEN = 16

const FIPS_SUM_LEN = 32

// loadfips creates the special bracketing symbols and go:fipsinfo.
function loadfips(mutable ctxt: &Link) {
    if not obj::enable_fips() {
        return
    }
    if ctxt.target.build_mode == BUILD_MODE_PLUGIN {
        return
    }
    let mutable ldr = ctxt.loader
    let mutable info = ldr.create_sym_for_update("go:fipsinfo", 0)
    info.set_type(sym::SFIPSINFO)
    let data = ([byte])::with_length(FIPS_MAGIC_LEN + FIPS_SUM_LEN)
    data.copy_from(FIPS_MAGIC)
    info.set_data(data)
    info.set_size(data.length() as int64)
    info.add_addr(ctxt.target.arch, info.sym())
    for i in 0..<fips_syms.length() {
        let mutable s = &fips_syms[i]
        let mutable sb = ldr.create_sym_for_update(s.name, 0)
        sb.set_type(s.kind)
        sb.set_local(true)
        sb.set_size(1)
        s.sym = sb.sym()
        info.add_addr(ctxt.target.arch, s.sym)
        if s.kind == sym::STEXTFIPSSTART or s.kind == sym::STEXTFIPSEND {
            ctxt.textp = ctxt.textp.appending(s.sym)
        }
    }
    fipsinfo = info.sym()
}

// FipsObj calculates the fips object hash and optionally writes
// the hashed content to a file for debugging.
struct FipsObj {
    r: io::ReaderAt,
    w: io::Writer,
    wf: &os::File,
    h: hash::Hash,
    tmp: [byte; 8],
}

// new_fips_obj creates a fipsObj reading from r and writing to fipso
// (unless fipso is the empty string, in which case it writes nowhere
// and only computes the hash).
function new_fips_obj(r: io::ReaderAt, fipso: string) -> (&FipsObj, Error) {
    let mutable f = &FipsObj { r: r }
    f.h = hmac::new(sha256::new, ([byte])::with_length(32))
    f.w = f.h
    if fipso != "" {
        let (wf, err) = os::create(fipso)
        if err != nil {
            return (nil, err)
        }
        f.wf = wf
        f.w = io::multi_writer(f.h, wf)
    }
    {
        let (_, err) = f.w.write("go fips object v1\n" as [byte])
        if err != nil {
            f.close()
            return (nil, err)
        }
    }
    return (f, nil)
}

// FipsObj.add_section adds the section of r (passed to newFipsObj)
// starting at byte offset start and ending before byte offset end
// to the fips object file.
function (f: &FipsObj).add_section(start: int64, end: int64) -> Error {
    let n = end - start
    binary::big_endian.put_uint64(f.tmp[..], n as uint64)
    f.w.write(f.tmp[..])
    let (_, err) = io::copy(f.w, io::new_section_reader(f.r, start, n))
    return err
}

// FipsObj.sum returns the hash of the fips object file.
function (f: &FipsObj).sum() -> [byte] {
    return f.h.sum(nil)
}

// FipsObj.close closes the fipsObj. In particular it closes the output
// object file specified by fipso in the call to `new_fips_obj`.
export function (mutable f: &FipsObj).close() -> Error {
    if f.wf != nil {
        return f.wf.close()
    }
    return nil
}

// asmbfips is called from `asmb` to update go:fipsinfo
// when using internal linking.
// See `hostlinkfips` for external linking.
function asmbfips(mutable ctxt: &Link, fipso: string) {
    if not obj::enable_fips() {
        return
    }
    if ctxt.target.link_mode == LINK_EXTERNAL {
        return
    }
    if ctxt.target.build_mode == BUILD_MODE_PLUGIN {
        return
    }
    let (mutable f, err) = new_fips_obj(bytes::new_reader(ctxt.out.data()), fipso)
    if err != nil {
        errorf("asmbfips: %v", err)
        return
    }
    defer f.close()
    let mutable ldr = ctxt.loader
    {
        let mutable i = 0
        while i < fips_syms.length() {
            let start = &fips_syms[i]
            let end = &fips_syms[i + 1]
            let start_addr = ldr.sym_value(start.sym)
            let end_addr = ldr.sym_value(end.sym)
            let mutable seg = start.seg
            if seg.vaddr == 0 and seg == &segrodata {
                seg = &segtext
            }
            let base = (seg.fileoff - seg.vaddr) as int64
            if not (seg.vaddr <= start_addr as uint64 and start_addr <= end_addr and end_addr as uint64 <= seg.vaddr + seg.filelen) {
                errorf("asmbfips: %s not in expected segment (%#x..%#x not in %#x..%#x)", start.name, start_addr, end_addr, seg.vaddr, seg.vaddr + seg.filelen)
                return
            }
            {
                let err = f.add_section(start_addr + base, end_addr + base)
                if err != nil {
                    errorf("asmbfips: %v", err)
                    return
                }
            }
            i += 2
        }
    }
    let addr = ldr.sym_value(fipsinfo) as uint64
    let seg = &segdata
    if not (seg.vaddr <= addr and addr + 32 < seg.vaddr + seg.filelen) {
        errorf("asmbfips: fipsinfo not in expected segment (%#x..%#x not in %#x..%#x)", addr, addr + 32, seg.vaddr, seg.vaddr + seg.filelen)
        return
    }
    ctxt.out.seek_set((seg.fileoff + addr - seg.vaddr + FIPS_MAGIC_LEN) as int64)
    ctxt.out.write(f.sum())
    {
        let err = f.close()
        if err != nil {
            errorf("asmbfips: %v", err)
            return
        }
    }
}

// hostlinkfips is called from [hostlink] to update go:fipsinfo
// when using external linking.
// See `asmbfips` for internal linking.
function hostlinkfips(mutable ctxt: &Link, exe: string, fipso: string) -> Error {
    if not obj::enable_fips() {
        return nil
    }
    if ctxt.target.build_mode == BUILD_MODE_PLUGIN {
        return nil
    }
    when {
        ctxt.target.is_elf_inner() => {
            return elffips(ctxt, exe, fipso)
        }
        ctxt.target.head_type == objabi::HDARWIN => {
            return machofips(ctxt, exe, fipso)
        }
        ctxt.target.head_type == objabi::HWINDOWS => {
            return pefips(ctxt, exe, fipso)
        }
    }
    return fmt::errorf("fips unsupported on %s", ctxt.target.head_type)
}

// machofips updates go:fipsinfo after external linking
// on systems using Mach-O (GOOS=darwin, GOOS=ios).
function machofips(ctxt: &Link, exe: string, fipso: string) -> Error {
    let (mutable mf, mutable err) = macho::open(exe)
    if err != nil {
        return err
    }
    defer mf.close()
    let mutable wf: &os::File = nil
    (wf, err) = os::open_file(exe, os::O_RDWR, 0)
    if err != nil {
        return err
    }
    defer wf.close()
    let mutable f: &FipsObj = nil
    (f, err) = new_fips_obj(wf, fipso)
    if err != nil {
        return err
    }
    defer f.close()
    let mutable sect = mf.section("__go_fipsinfo")
    if sect == nil {
        return fmt::errorf("cannot find __go_fipsinfo")
    }
    let mutable data: [byte] = nil
    (data, err) = sect.data()
    if err != nil {
        return err
    }
    let mutable uptr = ctxt.target.arch.byte_order.uint64
    if ctxt.target.arch.ptr_size == 4 {
        uptr = function(x: [byte]) -> uint64 {
            return ctxt.target.arch.byte_order.uint32(x) as uint64
        }
    }
    // Add the sections listed in go:fipsinfo to the FIPS object.
    // On Mac, the debug/macho package is not reporting any relocations,
    // but the addends are all in the data already, all relative to
    // the same base.
    // Determine the base used for the self pointer, and then apply
    // that base to the other uintptrs.
    // The very high bits of the uint64s seem to be relocation metadata,
    // so clear them.
    // For non-pie builds, there are no relocations at all:
    // the data holds the actual pointers.
    // This code handles both pie and non-pie binaries.
    const ADDEND_MASK = (1 << 48) - 1
    data = data[FIPS_MAGIC_LEN + FIPS_SUM_LEN..]
    let self = (uptr(data) as int64) & ADDEND_MASK
    let base = (sect.section_header.offset as int64) - self
    data = data[ctxt.target.arch.ptr_size..]
    {
        let mutable i = 0
        while i < 4 {
            let start = ((uptr(data[0..]) as int64) & ADDEND_MASK) + base
            let end = ((uptr(data[ctxt.target.arch.ptr_size..]) as int64) & ADDEND_MASK) + base
            data = data[2 * ctxt.target.arch.ptr_size..]
            {
                let err = f.add_section(start, end)
                if err != nil {
                    return err
                }
            }
            i += 1
        }
    }
    {
        let (_, err) = wf.write_at(f.sum(), (sect.section_header.offset as int64) + FIPS_MAGIC_LEN)
        if err != nil {
            return err
        }
    }
    {
        let err = wf.close()
        if err != nil {
            return err
        }
    }
    return f.close()
}

// elffips updates go:fipsinfo after external linking
// on systems using ELF (most Unix systems).
function elffips(ctxt: &Link, exe: string, fipso: string) -> Error {
    let (mutable ef, mutable err) = elf::open(exe)
    if err != nil {
        return err
    }
    defer ef.close()
    let mutable wf: &os::File = nil
    (wf, err) = os::open_file(exe, os::O_RDWR, 0)
    if err != nil {
        return err
    }
    defer wf.close()
    let mutable f: &FipsObj = nil
    (f, err) = new_fips_obj(wf, fipso)
    if err != nil {
        return err
    }
    defer f.close()
    let mutable sect = ef.section(".go.fipsinfo")
    if sect == nil {
        return fmt::errorf("cannot find .go.fipsinfo")
    }
    let mutable data: [byte] = nil
    (data, err) = sect.data()
    if err != nil {
        return err
    }
    let mutable uptr = ctxt.target.arch.byte_order.uint64
    if ctxt.target.arch.ptr_size == 4 {
        uptr = function(x: [byte]) -> uint64 {
            return ctxt.target.arch.byte_order.uint32(x) as uint64
        }
    }
    data = data[FIPS_MAGIC_LEN + FIPS_SUM_LEN..]
    data = data[ctxt.target.arch.ptr_size..]
    label 'addrs:
    let mutable i = 0
    while i < 4 {
        let start = uptr(data[0..])
        let end = uptr(data[ctxt.target.arch.ptr_size..])
        data = data[2 * ctxt.target.arch.ptr_size..]
        for prog in ef.progs {
            if prog.prog_header.type == elf::PT_LOAD and prog.prog_header.vaddr <= start and start <= end and end <= prog.prog_header.vaddr + prog.prog_header.filesz {
                {
                    let err = f.add_section((start + prog.prog_header.off - prog.prog_header.vaddr) as int64, (end + prog.prog_header.off - prog.prog_header.vaddr) as int64)
                    if err != nil {
                        return err
                    }
                }
                i += 1
                continue 'addrs
            }
        }
        return fmt::errorf("invalid pointers found in .go.fipsinfo")
        i += 1
    }
    {
        let (_, err) = wf.write_at(f.sum(), (sect.section_header.offset as int64) + FIPS_MAGIC_LEN)
        if err != nil {
            return err
        }
    }
    {
        let err = wf.close()
        if err != nil {
            return err
        }
    }
    return f.close()
}

// pefips updates go:fipsinfo after external linking
// on systems using PE (GOOS=windows).
function pefips(ctxt: &Link, exe: string, fipso: string) -> Error {
    let (mutable pf, mutable err) = pe::open(exe)
    if err != nil {
        return err
    }
    defer pf.close()
    let mutable wf: &os::File = nil
    (wf, err) = os::open_file(exe, os::O_RDWR, 0)
    if err != nil {
        return err
    }
    defer wf.close()
    let mutable f: &FipsObj = nil
    (f, err) = new_fips_obj(wf, fipso)
    if err != nil {
        return err
    }
    defer f.close()
    // Find the go:fipsinfo symbol.
    // PE does not put it in its own section, so we have to scan for it.
    // It is near the start of the data segment, right after go:buildinfo,
    // so we should not have to scan too far.
    const MAX_SCAN = 16 << 20
    let mutable sect = pf.section(".data")
    if sect == nil {
        return fmt::errorf("cannot find .data")
    }
    let b = bufio::new_reader(sect.open())
    let mutable off = 0 as int64
    let mutable data = ([byte])::with_length(FIPS_MAGIC_LEN + FIPS_SUM_LEN + 9 * ctxt.target.arch.ptr_size)
    loop {
        if off >= MAX_SCAN {
            break
        }
        {
            let (_, err) = io::read_full(b, data[..<FIPS_MAGIC_LEN])
            if err != nil {
                return fmt::errorf("scanning PE for FIPS magic: %v", err)
            }
        }
        if data[..<FIPS_MAGIC_LEN] as string == FIPS_MAGIC {
            {
                let (_, err) = io::read_full(b, data[FIPS_MAGIC_LEN..])
                if err != nil {
                    return fmt::errorf("scanning PE for FIPS magic: %v", err)
                }
            }
            break
        }
        off += 16
    }
    let mutable uptr = ctxt.target.arch.byte_order.uint64
    if ctxt.target.arch.ptr_size == 4 {
        uptr = function(x: [byte]) -> uint64 {
            return ctxt.target.arch.byte_order.uint32(x) as uint64
        }
    }
    data = data[FIPS_MAGIC_LEN + FIPS_SUM_LEN..]
    let self = uptr(data) as int64
    data = data[ctxt.target.arch.ptr_size..]
    let peself = (sect.section_header.virtual_address as int64) + off
    if self & 0xfff != off & 0xfff {
        return fmt::errorf("corrupt pointer found in go:fipsinfo")
    }
    let delta = peself - self
    label 'addrs:
    let mutable i = 0
    while i < 4 {
        let start = (uptr(data[0..]) as int64) + delta
        let end = (uptr(data[ctxt.target.arch.ptr_size..]) as int64) + delta
        data = data[2 * ctxt.target.arch.ptr_size..]
        for sect in pf.sections {
            if sect.section_header.virtual_address as int64 <= start and start <= end and end <= (sect.section_header.virtual_address as int64) + (sect.section_header.size as int64) {
                let off = (sect.section_header.offset as int64) - (sect.section_header.virtual_address as int64)
                {
                    let err = f.add_section(start + off, end + off)
                    if err != nil {
                        return err
                    }
                }
                i += 1
                continue 'addrs
            }
        }
        return fmt::errorf("invalid pointers found in go:fipsinfo")
        i += 1
    }
    {
        let (_, err) = wf.write_at(f.sum(), (sect.section_header.offset as int64) + off + FIPS_MAGIC_LEN)
        if err != nil {
            return err
        }
    }
    {
        let err = wf.close()
        if err != nil {
            return err
        }
    }
    return f.close()
}
