// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/ld/asmb.go
module ld

import cmd.internal.objabi
import cmd.link.internal.loader
import cmd.link.internal.sym
import fmt
import runtime
import sync

// Assembling the binary is broken into two steps:
// - writing out the code/data/dwarf Segments, applying relocations on the fly
// - writing out the architecture specific pieces.
// This function handles the first part.
function asmb(ctxt: &Link) {
    if thearch.asmb != nil {
        thearch.asmb(ctxt, ctxt.loader)
        return
    }
    if ctxt.target.is_elf {
        asmbelfsetup()
    }
    let mutable wg = sync::WaitGroup {}
    let f = function(ctxt: &Link, out: &OutBuf, start: int64, length: int64) {
        let mutable pad = thearch.code_pad
        if pad == nil {
            pad = zeros[..]
        }
        codeblk_pad(ctxt, out, start, length, pad)
    }
    for sect in segtext.sections {
        let offset = sect.vaddr - segtext.vaddr + segtext.fileoff
        if sect.name == ".text" {
            write_parallel(&wg, f, ctxt, offset, sect.vaddr, sect.length)
        } else {
            write_parallel(&wg, datblk, ctxt, offset, sect.vaddr, sect.length)
        }
    }
    if segrodata.filelen > 0 {
        write_parallel(&wg, datblk, ctxt, segrodata.fileoff, segrodata.vaddr, segrodata.filelen)
    }
    if segrelrodata.filelen > 0 {
        write_parallel(&wg, datblk, ctxt, segrelrodata.fileoff, segrelrodata.vaddr, segrelrodata.filelen)
    }
    write_parallel(&wg, datblk, ctxt, segdata.fileoff, segdata.vaddr, segdata.filelen)
    write_parallel(&wg, dwarfblk, ctxt, segdwarf.fileoff, segdwarf.vaddr, segdwarf.filelen)
    if segpdata.filelen > 0 {
        write_parallel(&wg, pdatablk, ctxt, segpdata.fileoff, segpdata.vaddr, segpdata.filelen)
    }
    if segxdata.filelen > 0 {
        write_parallel(&wg, xdatablk, ctxt, segxdata.fileoff, segxdata.vaddr, segxdata.filelen)
    }
    wg.wait()
}

// Assembling the binary is broken into two steps:
// - writing out the code/data/dwarf Segments
// - writing out the architecture specific pieces.
// This function handles the second part.
function asmb2(ctxt: &Link) {
    if thearch.asmb2 != nil {
        thearch.asmb2(ctxt, ctxt.loader)
        return
    }
    sym_size = 0
    sp_size = 0
    lc_size = 0
    when ctxt.target.head_type is {
        objabi::HDARWIN => {
            asmb_macho(ctxt)
        }
        objabi::HPLAN9 => {
            asmb_plan9(ctxt)
        }
        objabi::HWINDOWS => {
            asmb_pe(ctxt)
        }
        objabi::HAIX => {
            asmb_xcoff(ctxt)
        }
        objabi::HDRAGONFLY | objabi::HFREEBSD | objabi::HLINUX | objabi::HNETBSD | objabi::HOPENBSD | objabi::HSOLARIS => {
            asmb_elf(ctxt)
        }
        _ => {
            panic("unknown platform")
        }
    }
    if *flag_c {
        fmt::printf("textsize=%d\n", segtext.filelen)
        fmt::printf("datsize=%d\n", segdata.filelen)
        fmt::printf("bsssize=%d\n", segdata.length - segdata.filelen)
        fmt::printf("symsize=%d\n", sym_size)
        fmt::printf("lcsize=%d\n", lc_size)
        fmt::printf("total=%d\n", segtext.filelen + segdata.length + (sym_size as uint64) + (lc_size as uint64))
    }
}

// write_plan9_header writes out the plan9 header at the present position in the OutBuf.
function write_plan9_header(mutable buf: &OutBuf, mutable magic: uint32, entry: int64, is64_bit: boolean) {
    if is64_bit {
        magic |= 0x00008000
    }
    buf.write32b(magic)
    buf.write32b(segtext.filelen as uint32)
    buf.write32b(segdata.filelen as uint32)
    buf.write32b((segdata.length - segdata.filelen) as uint32)
    buf.write32b(sym_size as uint32)
    if is64_bit {
        buf.write32b((entry & ~0x80000000) as uint32)
    } else {
        buf.write32b(entry as uint32)
    }
    buf.write32b(sp_size as uint32)
    buf.write32b(lc_size as uint32)
    if is64_bit {
        buf.write64b(entry as uint64)
    }
}

// asmb_plan9 assembles a plan 9 binary.
function asmb_plan9(mutable ctxt: &Link) {
    if not (*flag_s) {
        *flag_s = true
        let symo = (segdata.fileoff + segdata.filelen) as int64
        ctxt.out.seek_set(symo)
        asmb_plan9_sym(ctxt)
    }
    ctxt.out.seek_set(0)
    write_plan9_header(ctxt.out, thearch.plan9_magic, entryvalue(ctxt), thearch.plan9_64_bit)
}

// size_ext_relocs precomputes the size needed for the reloc records,
// sets the size and offset for relocation records in each section,
// and mmap the output buffer with the proper size.
function size_ext_relocs(mutable ctxt: &Link, relsize: uint32) {
    if relsize == 0 {
        panic("sizeExtRelocs: relocation size not set")
    }
    let mutable sz: int64 = 0
    for seg in segments {
        for sect in seg.sections {
            sect.reloff = (ctxt.out.offset() + sz) as uint64
            sect.rellen = (relsize * sect.relcount) as uint64
            sz += sect.rellen as int64
        }
    }
    let filesz = ctxt.out.offset() + sz
    let err = ctxt.out.mmap(filesz as uint64)
    if err != nil {
        exitf("mapping output file failed: %v", err)
    }
}

// reloc_sect_fn wraps the function writing relocations of a section
// for parallel execution. Returns the wrapped function and a wait
// group for which the caller should wait.
function reloc_sect_fn(mutable ctxt: &Link, reloc_sect: (&Link, &OutBuf, &sym::Section, [loader::Sym]) -> unit) -> ((&Link, &sym::Section, [loader::Sym]) -> unit, &sync::WaitGroup) {
    let mutable fn: (&Link, &sym::Section, [loader::Sym]) -> unit = nil
    let mutable wg = sync::WaitGroup {}
    let mutable sem: Channel<integer> = nil
    if ctxt.out.is_mmapped() {
        sem = Channel<integer>::new(2 * runtime::gomaxprocs(0))
        fn = function(mutable ctxt: &Link, sect: &sym::Section, syms: [loader::Sym]) {
            wg.add(1)
            sem.send(1)
            let out = ctxt.out.view(sect.reloff)
            concurrently { function() {
                reloc_sect(ctxt, out, sect, syms)
                wg.done()
                sem.receive()
            }() }
        }
    } else {
        fn = function(ctxt: &Link, sect: &sym::Section, syms: [loader::Sym]) {
            reloc_sect(ctxt, ctxt.out, sect, syms)
        }
    }
    return (fn, &wg)
}
