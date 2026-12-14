// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/debug/elf/file_test.go
module elf

import bufio
import bytes
import compress.gzip
import debug.dwarf
import encoding.binary
import errors
import fmt
import io
import math.rand
import net
import os
import os.exec
import path
import path.filepath
import reflect
import runtime
import slices
import strings
import testing

struct FileTest {
    file: string,
    hdr: FileHeader,
    sections: [SectionHeader],
    progs: [ProgHeader],
    needed: [string],
    symbols: [Symbol],
}

let mutable file_tests: [FileTest] = [FileTest {
    file: "testdata/gcc-386-freebsd-exec",
    hdr: FileHeader {
        class: ELFCLASS32,
        data: ELFDATA2_LSB,
        version: EV_CURRENT,
        osabi: ELFOSABI_FREEBSD,
        abi_version: 0,
        byte_order: binary::little_endian,
        type: ET_EXEC,
        machine: EM_386,
        entry: 0x80483cc,
    },
    sections: [SectionHeader {
        name: "",
        type: SHT_NULL,
        flags: 0x0,
        addr: 0x0,
        offset: 0x0,
        size: 0x0,
        link: 0x0,
        info: 0x0,
        addralign: 0x0,
        entsize: 0x0,
        file_size: 0x0,
    }, SectionHeader {
        name: ".interp",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC,
        addr: 0x80480d4,
        offset: 0xd4,
        size: 0x15,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x15,
    }, SectionHeader {
        name: ".hash",
        type: SHT_HASH,
        flags: SHF_ALLOC,
        addr: 0x80480ec,
        offset: 0xec,
        size: 0x90,
        link: 0x3,
        info: 0x0,
        addralign: 0x4,
        entsize: 0x4,
        file_size: 0x90,
    }, SectionHeader {
        name: ".dynsym",
        type: SHT_DYNSYM,
        flags: SHF_ALLOC,
        addr: 0x804817c,
        offset: 0x17c,
        size: 0x110,
        link: 0x4,
        info: 0x1,
        addralign: 0x4,
        entsize: 0x10,
        file_size: 0x110,
    }, SectionHeader {
        name: ".dynstr",
        type: SHT_STRTAB,
        flags: SHF_ALLOC,
        addr: 0x804828c,
        offset: 0x28c,
        size: 0xbb,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0xbb,
    }, SectionHeader {
        name: ".rel.plt",
        type: SHT_REL,
        flags: SHF_ALLOC,
        addr: 0x8048348,
        offset: 0x348,
        size: 0x20,
        link: 0x3,
        info: 0x7,
        addralign: 0x4,
        entsize: 0x8,
        file_size: 0x20,
    }, SectionHeader {
        name: ".init",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC + SHF_EXECINSTR,
        addr: 0x8048368,
        offset: 0x368,
        size: 0x11,
        link: 0x0,
        info: 0x0,
        addralign: 0x4,
        entsize: 0x0,
        file_size: 0x11,
    }, SectionHeader {
        name: ".plt",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC + SHF_EXECINSTR,
        addr: 0x804837c,
        offset: 0x37c,
        size: 0x50,
        link: 0x0,
        info: 0x0,
        addralign: 0x4,
        entsize: 0x4,
        file_size: 0x50,
    }, SectionHeader {
        name: ".text",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC + SHF_EXECINSTR,
        addr: 0x80483cc,
        offset: 0x3cc,
        size: 0x180,
        link: 0x0,
        info: 0x0,
        addralign: 0x4,
        entsize: 0x0,
        file_size: 0x180,
    }, SectionHeader {
        name: ".fini",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC + SHF_EXECINSTR,
        addr: 0x804854c,
        offset: 0x54c,
        size: 0xc,
        link: 0x0,
        info: 0x0,
        addralign: 0x4,
        entsize: 0x0,
        file_size: 0xc,
    }, SectionHeader {
        name: ".rodata",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC,
        addr: 0x8048558,
        offset: 0x558,
        size: 0xa3,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0xa3,
    }, SectionHeader {
        name: ".data",
        type: SHT_PROGBITS,
        flags: SHF_WRITE + SHF_ALLOC,
        addr: 0x80495fc,
        offset: 0x5fc,
        size: 0xc,
        link: 0x0,
        info: 0x0,
        addralign: 0x4,
        entsize: 0x0,
        file_size: 0xc,
    }, SectionHeader {
        name: ".eh_frame",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC,
        addr: 0x8049608,
        offset: 0x608,
        size: 0x4,
        link: 0x0,
        info: 0x0,
        addralign: 0x4,
        entsize: 0x0,
        file_size: 0x4,
    }, SectionHeader {
        name: ".dynamic",
        type: SHT_DYNAMIC,
        flags: SHF_WRITE + SHF_ALLOC,
        addr: 0x804960c,
        offset: 0x60c,
        size: 0x98,
        link: 0x4,
        info: 0x0,
        addralign: 0x4,
        entsize: 0x8,
        file_size: 0x98,
    }, SectionHeader {
        name: ".ctors",
        type: SHT_PROGBITS,
        flags: SHF_WRITE + SHF_ALLOC,
        addr: 0x80496a4,
        offset: 0x6a4,
        size: 0x8,
        link: 0x0,
        info: 0x0,
        addralign: 0x4,
        entsize: 0x0,
        file_size: 0x8,
    }, SectionHeader {
        name: ".dtors",
        type: SHT_PROGBITS,
        flags: SHF_WRITE + SHF_ALLOC,
        addr: 0x80496ac,
        offset: 0x6ac,
        size: 0x8,
        link: 0x0,
        info: 0x0,
        addralign: 0x4,
        entsize: 0x0,
        file_size: 0x8,
    }, SectionHeader {
        name: ".jcr",
        type: SHT_PROGBITS,
        flags: SHF_WRITE + SHF_ALLOC,
        addr: 0x80496b4,
        offset: 0x6b4,
        size: 0x4,
        link: 0x0,
        info: 0x0,
        addralign: 0x4,
        entsize: 0x0,
        file_size: 0x4,
    }, SectionHeader {
        name: ".got",
        type: SHT_PROGBITS,
        flags: SHF_WRITE + SHF_ALLOC,
        addr: 0x80496b8,
        offset: 0x6b8,
        size: 0x1c,
        link: 0x0,
        info: 0x0,
        addralign: 0x4,
        entsize: 0x4,
        file_size: 0x1c,
    }, SectionHeader {
        name: ".bss",
        type: SHT_NOBITS,
        flags: SHF_WRITE + SHF_ALLOC,
        addr: 0x80496d4,
        offset: 0x6d4,
        size: 0x20,
        link: 0x0,
        info: 0x0,
        addralign: 0x4,
        entsize: 0x0,
        file_size: 0x20,
    }, SectionHeader {
        name: ".comment",
        type: SHT_PROGBITS,
        flags: 0x0,
        addr: 0x0,
        offset: 0x6d4,
        size: 0x12d,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x12d,
    }, SectionHeader {
        name: ".debug_aranges",
        type: SHT_PROGBITS,
        flags: 0x0,
        addr: 0x0,
        offset: 0x801,
        size: 0x20,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x20,
    }, SectionHeader {
        name: ".debug_pubnames",
        type: SHT_PROGBITS,
        flags: 0x0,
        addr: 0x0,
        offset: 0x821,
        size: 0x1b,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x1b,
    }, SectionHeader {
        name: ".debug_info",
        type: SHT_PROGBITS,
        flags: 0x0,
        addr: 0x0,
        offset: 0x83c,
        size: 0x11d,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x11d,
    }, SectionHeader {
        name: ".debug_abbrev",
        type: SHT_PROGBITS,
        flags: 0x0,
        addr: 0x0,
        offset: 0x959,
        size: 0x41,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x41,
    }, SectionHeader {
        name: ".debug_line",
        type: SHT_PROGBITS,
        flags: 0x0,
        addr: 0x0,
        offset: 0x99a,
        size: 0x35,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x35,
    }, SectionHeader {
        name: ".debug_frame",
        type: SHT_PROGBITS,
        flags: 0x0,
        addr: 0x0,
        offset: 0x9d0,
        size: 0x30,
        link: 0x0,
        info: 0x0,
        addralign: 0x4,
        entsize: 0x0,
        file_size: 0x30,
    }, SectionHeader {
        name: ".debug_str",
        type: SHT_PROGBITS,
        flags: 0x0,
        addr: 0x0,
        offset: 0xa00,
        size: 0xd,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0xd,
    }, SectionHeader {
        name: ".shstrtab",
        type: SHT_STRTAB,
        flags: 0x0,
        addr: 0x0,
        offset: 0xa0d,
        size: 0xf8,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0xf8,
    }, SectionHeader {
        name: ".symtab",
        type: SHT_SYMTAB,
        flags: 0x0,
        addr: 0x0,
        offset: 0xfb8,
        size: 0x4b0,
        link: 0x1d,
        info: 0x38,
        addralign: 0x4,
        entsize: 0x10,
        file_size: 0x4b0,
    }, SectionHeader {
        name: ".strtab",
        type: SHT_STRTAB,
        flags: 0x0,
        addr: 0x0,
        offset: 0x1468,
        size: 0x206,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x206,
    }],
    progs: [ProgHeader {
        type: PT_PHDR,
        flags: PF_R + PF_X,
        off: 0x34,
        vaddr: 0x8048034,
        paddr: 0x8048034,
        filesz: 0xa0,
        memsz: 0xa0,
        align: 0x4,
    }, ProgHeader {
        type: PT_INTERP,
        flags: PF_R,
        off: 0xd4,
        vaddr: 0x80480d4,
        paddr: 0x80480d4,
        filesz: 0x15,
        memsz: 0x15,
        align: 0x1,
    }, ProgHeader {
        type: PT_LOAD,
        flags: PF_R + PF_X,
        off: 0x0,
        vaddr: 0x8048000,
        paddr: 0x8048000,
        filesz: 0x5fb,
        memsz: 0x5fb,
        align: 0x1000,
    }, ProgHeader {
        type: PT_LOAD,
        flags: PF_R + PF_W,
        off: 0x5fc,
        vaddr: 0x80495fc,
        paddr: 0x80495fc,
        filesz: 0xd8,
        memsz: 0xf8,
        align: 0x1000,
    }, ProgHeader {
        type: PT_DYNAMIC,
        flags: PF_R + PF_W,
        off: 0x60c,
        vaddr: 0x804960c,
        paddr: 0x804960c,
        filesz: 0x98,
        memsz: 0x98,
        align: 0x4,
    }],
    needed: ["libc.so.6"],
    symbols: [Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 1,
        value: 134512852,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 2,
        value: 134512876,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 3,
        value: 134513020,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 4,
        value: 134513292,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 5,
        value: 134513480,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 6,
        value: 134513512,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 7,
        value: 134513532,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 8,
        value: 134513612,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 9,
        value: 134513996,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 10,
        value: 134514008,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 11,
        value: 134518268,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 12,
        value: 134518280,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 13,
        value: 134518284,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 14,
        value: 134518436,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 15,
        value: 134518444,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 16,
        value: 134518452,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 17,
        value: 134518456,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 18,
        value: 134518484,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 19,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 20,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 21,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 22,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 23,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 24,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 25,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 26,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 27,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 28,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 29,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "crt1.c",
        info: 4,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "/usr/src/lib/csu/i386-elf/crti.S",
        info: 4,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "<command line>",
        info: 4,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "<built-in>",
        info: 4,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "/usr/src/lib/csu/i386-elf/crti.S",
        info: 4,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "crtstuff.c",
        info: 4,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "__CTOR_LIST__",
        info: 1,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 14,
        value: 134518436,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "__DTOR_LIST__",
        info: 1,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 15,
        value: 134518444,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "__EH_FRAME_BEGIN__",
        info: 1,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 12,
        value: 134518280,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "__JCR_LIST__",
        info: 1,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 16,
        value: 134518452,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "p.0",
        info: 1,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 11,
        value: 134518276,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "completed.1",
        info: 1,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 18,
        value: 134518484,
        size: 1,
        version: "",
        library: "",
    }, Symbol {
        name: "__do_global_dtors_aux",
        info: 2,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 8,
        value: 134513760,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "object.2",
        info: 1,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 18,
        value: 134518488,
        size: 24,
        version: "",
        library: "",
    }, Symbol {
        name: "frame_dummy",
        info: 2,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 8,
        value: 134513836,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "crtstuff.c",
        info: 4,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "__CTOR_END__",
        info: 1,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 14,
        value: 134518440,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "__DTOR_END__",
        info: 1,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 15,
        value: 134518448,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "__FRAME_END__",
        info: 1,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 12,
        value: 134518280,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "__JCR_END__",
        info: 1,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 16,
        value: 134518452,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "__do_global_ctors_aux",
        info: 2,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 8,
        value: 134513960,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "/usr/src/lib/csu/i386-elf/crtn.S",
        info: 4,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "<command line>",
        info: 4,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "<built-in>",
        info: 4,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "/usr/src/lib/csu/i386-elf/crtn.S",
        info: 4,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "hello.c",
        info: 4,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "printf",
        info: 18,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 0,
        value: 0,
        size: 44,
        version: "",
        library: "",
    }, Symbol {
        name: "_DYNAMIC",
        info: 17,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 134518284,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "__dso_handle",
        info: 17,
        other: 2,
        has_version: false,
        version_index: 0,
        section: 11,
        value: 134518272,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "_init",
        info: 18,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 6,
        value: 134513512,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "environ",
        info: 17,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 18,
        value: 134518512,
        size: 4,
        version: "",
        library: "",
    }, Symbol {
        name: "__deregister_frame_info",
        info: 32,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 0,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "__progname",
        info: 17,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 11,
        value: 134518268,
        size: 4,
        version: "",
        library: "",
    }, Symbol {
        name: "_start",
        info: 18,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 8,
        value: 134513612,
        size: 145,
        version: "",
        library: "",
    }, Symbol {
        name: "__bss_start",
        info: 16,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 134518484,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "main",
        info: 18,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 8,
        value: 134513912,
        size: 46,
        version: "",
        library: "",
    }, Symbol {
        name: "_init_tls",
        info: 18,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 0,
        value: 0,
        size: 5,
        version: "",
        library: "",
    }, Symbol {
        name: "_fini",
        info: 18,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 9,
        value: 134513996,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "atexit",
        info: 18,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 0,
        value: 0,
        size: 43,
        version: "",
        library: "",
    }, Symbol {
        name: "_edata",
        info: 16,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 134518484,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "_GLOBAL_OFFSET_TABLE_",
        info: 17,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 134518456,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "_end",
        info: 16,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 134518516,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "exit",
        info: 18,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 0,
        value: 0,
        size: 68,
        version: "",
        library: "",
    }, Symbol {
        name: "_Jv_RegisterClasses",
        info: 32,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 0,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "__register_frame_info",
        info: 32,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 0,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }],
}, FileTest {
    file: "testdata/gcc-amd64-linux-exec",
    hdr: FileHeader {
        class: ELFCLASS64,
        data: ELFDATA2_LSB,
        version: EV_CURRENT,
        osabi: ELFOSABI_NONE,
        abi_version: 0,
        byte_order: binary::little_endian,
        type: ET_EXEC,
        machine: EM_X86_64,
        entry: 0x4003e0,
    },
    sections: [SectionHeader {
        name: "",
        type: SHT_NULL,
        flags: 0x0,
        addr: 0x0,
        offset: 0x0,
        size: 0x0,
        link: 0x0,
        info: 0x0,
        addralign: 0x0,
        entsize: 0x0,
        file_size: 0x0,
    }, SectionHeader {
        name: ".interp",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC,
        addr: 0x400200,
        offset: 0x200,
        size: 0x1c,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x1c,
    }, SectionHeader {
        name: ".note.ABI-tag",
        type: SHT_NOTE,
        flags: SHF_ALLOC,
        addr: 0x40021c,
        offset: 0x21c,
        size: 0x20,
        link: 0x0,
        info: 0x0,
        addralign: 0x4,
        entsize: 0x0,
        file_size: 0x20,
    }, SectionHeader {
        name: ".hash",
        type: SHT_HASH,
        flags: SHF_ALLOC,
        addr: 0x400240,
        offset: 0x240,
        size: 0x24,
        link: 0x5,
        info: 0x0,
        addralign: 0x8,
        entsize: 0x4,
        file_size: 0x24,
    }, SectionHeader {
        name: ".gnu.hash",
        type: SHT_LOOS + 268435446,
        flags: SHF_ALLOC,
        addr: 0x400268,
        offset: 0x268,
        size: 0x1c,
        link: 0x5,
        info: 0x0,
        addralign: 0x8,
        entsize: 0x0,
        file_size: 0x1c,
    }, SectionHeader {
        name: ".dynsym",
        type: SHT_DYNSYM,
        flags: SHF_ALLOC,
        addr: 0x400288,
        offset: 0x288,
        size: 0x60,
        link: 0x6,
        info: 0x1,
        addralign: 0x8,
        entsize: 0x18,
        file_size: 0x60,
    }, SectionHeader {
        name: ".dynstr",
        type: SHT_STRTAB,
        flags: SHF_ALLOC,
        addr: 0x4002e8,
        offset: 0x2e8,
        size: 0x3d,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x3d,
    }, SectionHeader {
        name: ".gnu.version",
        type: SHT_HIOS,
        flags: SHF_ALLOC,
        addr: 0x400326,
        offset: 0x326,
        size: 0x8,
        link: 0x5,
        info: 0x0,
        addralign: 0x2,
        entsize: 0x2,
        file_size: 0x8,
    }, SectionHeader {
        name: ".gnu.version_r",
        type: SHT_LOOS + 268435454,
        flags: SHF_ALLOC,
        addr: 0x400330,
        offset: 0x330,
        size: 0x20,
        link: 0x6,
        info: 0x1,
        addralign: 0x8,
        entsize: 0x0,
        file_size: 0x20,
    }, SectionHeader {
        name: ".rela.dyn",
        type: SHT_RELA,
        flags: SHF_ALLOC,
        addr: 0x400350,
        offset: 0x350,
        size: 0x18,
        link: 0x5,
        info: 0x0,
        addralign: 0x8,
        entsize: 0x18,
        file_size: 0x18,
    }, SectionHeader {
        name: ".rela.plt",
        type: SHT_RELA,
        flags: SHF_ALLOC,
        addr: 0x400368,
        offset: 0x368,
        size: 0x30,
        link: 0x5,
        info: 0xc,
        addralign: 0x8,
        entsize: 0x18,
        file_size: 0x30,
    }, SectionHeader {
        name: ".init",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC + SHF_EXECINSTR,
        addr: 0x400398,
        offset: 0x398,
        size: 0x18,
        link: 0x0,
        info: 0x0,
        addralign: 0x4,
        entsize: 0x0,
        file_size: 0x18,
    }, SectionHeader {
        name: ".plt",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC + SHF_EXECINSTR,
        addr: 0x4003b0,
        offset: 0x3b0,
        size: 0x30,
        link: 0x0,
        info: 0x0,
        addralign: 0x4,
        entsize: 0x10,
        file_size: 0x30,
    }, SectionHeader {
        name: ".text",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC + SHF_EXECINSTR,
        addr: 0x4003e0,
        offset: 0x3e0,
        size: 0x1b4,
        link: 0x0,
        info: 0x0,
        addralign: 0x10,
        entsize: 0x0,
        file_size: 0x1b4,
    }, SectionHeader {
        name: ".fini",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC + SHF_EXECINSTR,
        addr: 0x400594,
        offset: 0x594,
        size: 0xe,
        link: 0x0,
        info: 0x0,
        addralign: 0x4,
        entsize: 0x0,
        file_size: 0xe,
    }, SectionHeader {
        name: ".rodata",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC,
        addr: 0x4005a4,
        offset: 0x5a4,
        size: 0x11,
        link: 0x0,
        info: 0x0,
        addralign: 0x4,
        entsize: 0x0,
        file_size: 0x11,
    }, SectionHeader {
        name: ".eh_frame_hdr",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC,
        addr: 0x4005b8,
        offset: 0x5b8,
        size: 0x24,
        link: 0x0,
        info: 0x0,
        addralign: 0x4,
        entsize: 0x0,
        file_size: 0x24,
    }, SectionHeader {
        name: ".eh_frame",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC,
        addr: 0x4005e0,
        offset: 0x5e0,
        size: 0xa4,
        link: 0x0,
        info: 0x0,
        addralign: 0x8,
        entsize: 0x0,
        file_size: 0xa4,
    }, SectionHeader {
        name: ".ctors",
        type: SHT_PROGBITS,
        flags: SHF_WRITE + SHF_ALLOC,
        addr: 0x600688,
        offset: 0x688,
        size: 0x10,
        link: 0x0,
        info: 0x0,
        addralign: 0x8,
        entsize: 0x0,
        file_size: 0x10,
    }, SectionHeader {
        name: ".dtors",
        type: SHT_PROGBITS,
        flags: SHF_WRITE + SHF_ALLOC,
        addr: 0x600698,
        offset: 0x698,
        size: 0x10,
        link: 0x0,
        info: 0x0,
        addralign: 0x8,
        entsize: 0x0,
        file_size: 0x10,
    }, SectionHeader {
        name: ".jcr",
        type: SHT_PROGBITS,
        flags: SHF_WRITE + SHF_ALLOC,
        addr: 0x6006a8,
        offset: 0x6a8,
        size: 0x8,
        link: 0x0,
        info: 0x0,
        addralign: 0x8,
        entsize: 0x0,
        file_size: 0x8,
    }, SectionHeader {
        name: ".dynamic",
        type: SHT_DYNAMIC,
        flags: SHF_WRITE + SHF_ALLOC,
        addr: 0x6006b0,
        offset: 0x6b0,
        size: 0x1a0,
        link: 0x6,
        info: 0x0,
        addralign: 0x8,
        entsize: 0x10,
        file_size: 0x1a0,
    }, SectionHeader {
        name: ".got",
        type: SHT_PROGBITS,
        flags: SHF_WRITE + SHF_ALLOC,
        addr: 0x600850,
        offset: 0x850,
        size: 0x8,
        link: 0x0,
        info: 0x0,
        addralign: 0x8,
        entsize: 0x8,
        file_size: 0x8,
    }, SectionHeader {
        name: ".got.plt",
        type: SHT_PROGBITS,
        flags: SHF_WRITE + SHF_ALLOC,
        addr: 0x600858,
        offset: 0x858,
        size: 0x28,
        link: 0x0,
        info: 0x0,
        addralign: 0x8,
        entsize: 0x8,
        file_size: 0x28,
    }, SectionHeader {
        name: ".data",
        type: SHT_PROGBITS,
        flags: SHF_WRITE + SHF_ALLOC,
        addr: 0x600880,
        offset: 0x880,
        size: 0x18,
        link: 0x0,
        info: 0x0,
        addralign: 0x8,
        entsize: 0x0,
        file_size: 0x18,
    }, SectionHeader {
        name: ".bss",
        type: SHT_NOBITS,
        flags: SHF_WRITE + SHF_ALLOC,
        addr: 0x600898,
        offset: 0x898,
        size: 0x8,
        link: 0x0,
        info: 0x0,
        addralign: 0x4,
        entsize: 0x0,
        file_size: 0x8,
    }, SectionHeader {
        name: ".comment",
        type: SHT_PROGBITS,
        flags: 0x0,
        addr: 0x0,
        offset: 0x898,
        size: 0x126,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x126,
    }, SectionHeader {
        name: ".debug_aranges",
        type: SHT_PROGBITS,
        flags: 0x0,
        addr: 0x0,
        offset: 0x9c0,
        size: 0x90,
        link: 0x0,
        info: 0x0,
        addralign: 0x10,
        entsize: 0x0,
        file_size: 0x90,
    }, SectionHeader {
        name: ".debug_pubnames",
        type: SHT_PROGBITS,
        flags: 0x0,
        addr: 0x0,
        offset: 0xa50,
        size: 0x25,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x25,
    }, SectionHeader {
        name: ".debug_info",
        type: SHT_PROGBITS,
        flags: 0x0,
        addr: 0x0,
        offset: 0xa75,
        size: 0x1a7,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x1a7,
    }, SectionHeader {
        name: ".debug_abbrev",
        type: SHT_PROGBITS,
        flags: 0x0,
        addr: 0x0,
        offset: 0xc1c,
        size: 0x6f,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x6f,
    }, SectionHeader {
        name: ".debug_line",
        type: SHT_PROGBITS,
        flags: 0x0,
        addr: 0x0,
        offset: 0xc8b,
        size: 0x13f,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x13f,
    }, SectionHeader {
        name: ".debug_str",
        type: SHT_PROGBITS,
        flags: SHF_MERGE + SHF_STRINGS,
        addr: 0x0,
        offset: 0xdca,
        size: 0xb1,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x1,
        file_size: 0xb1,
    }, SectionHeader {
        name: ".debug_ranges",
        type: SHT_PROGBITS,
        flags: 0x0,
        addr: 0x0,
        offset: 0xe80,
        size: 0x90,
        link: 0x0,
        info: 0x0,
        addralign: 0x10,
        entsize: 0x0,
        file_size: 0x90,
    }, SectionHeader {
        name: ".shstrtab",
        type: SHT_STRTAB,
        flags: 0x0,
        addr: 0x0,
        offset: 0xf10,
        size: 0x149,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x149,
    }, SectionHeader {
        name: ".symtab",
        type: SHT_SYMTAB,
        flags: 0x0,
        addr: 0x0,
        offset: 0x19a0,
        size: 0x6f0,
        link: 0x24,
        info: 0x39,
        addralign: 0x8,
        entsize: 0x18,
        file_size: 0x6f0,
    }, SectionHeader {
        name: ".strtab",
        type: SHT_STRTAB,
        flags: 0x0,
        addr: 0x0,
        offset: 0x2090,
        size: 0x1fc,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x1fc,
    }],
    progs: [ProgHeader {
        type: PT_PHDR,
        flags: PF_R + PF_X,
        off: 0x40,
        vaddr: 0x400040,
        paddr: 0x400040,
        filesz: 0x1c0,
        memsz: 0x1c0,
        align: 0x8,
    }, ProgHeader {
        type: PT_INTERP,
        flags: PF_R,
        off: 0x200,
        vaddr: 0x400200,
        paddr: 0x400200,
        filesz: 0x1c,
        memsz: 0x1c,
        align: 1,
    }, ProgHeader {
        type: PT_LOAD,
        flags: PF_R + PF_X,
        off: 0x0,
        vaddr: 0x400000,
        paddr: 0x400000,
        filesz: 0x684,
        memsz: 0x684,
        align: 0x200000,
    }, ProgHeader {
        type: PT_LOAD,
        flags: PF_R + PF_W,
        off: 0x688,
        vaddr: 0x600688,
        paddr: 0x600688,
        filesz: 0x210,
        memsz: 0x218,
        align: 0x200000,
    }, ProgHeader {
        type: PT_DYNAMIC,
        flags: PF_R + PF_W,
        off: 0x6b0,
        vaddr: 0x6006b0,
        paddr: 0x6006b0,
        filesz: 0x1a0,
        memsz: 0x1a0,
        align: 0x8,
    }, ProgHeader {
        type: PT_NOTE,
        flags: PF_R,
        off: 0x21c,
        vaddr: 0x40021c,
        paddr: 0x40021c,
        filesz: 0x20,
        memsz: 0x20,
        align: 0x4,
    }, ProgHeader {
        type: PT_LOOS + 0x474E550,
        flags: PF_R,
        off: 0x5b8,
        vaddr: 0x4005b8,
        paddr: 0x4005b8,
        filesz: 0x24,
        memsz: 0x24,
        align: 0x4,
    }, ProgHeader {
        type: PT_LOOS + 0x474E551,
        flags: PF_R + PF_W,
        off: 0x0,
        vaddr: 0x0,
        paddr: 0x0,
        filesz: 0x0,
        memsz: 0x0,
        align: 0x8,
    }],
    needed: ["libc.so.6"],
    symbols: [Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 1,
        value: 4194816,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 2,
        value: 4194844,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 3,
        value: 4194880,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 4,
        value: 4194920,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 5,
        value: 4194952,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 6,
        value: 4195048,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 7,
        value: 4195110,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 8,
        value: 4195120,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 9,
        value: 4195152,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 10,
        value: 4195176,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 11,
        value: 4195224,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 12,
        value: 4195248,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 13,
        value: 4195296,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 14,
        value: 4195732,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 15,
        value: 4195748,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 16,
        value: 4195768,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 17,
        value: 4195808,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 18,
        value: 6293128,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 19,
        value: 6293144,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 20,
        value: 6293160,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 21,
        value: 6293168,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 22,
        value: 6293584,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 23,
        value: 6293592,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 24,
        value: 6293632,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 25,
        value: 6293656,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 26,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 27,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 28,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 29,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 30,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 31,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 32,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 33,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "init.c",
        info: 4,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "initfini.c",
        info: 4,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "call_gmon_start",
        info: 2,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 13,
        value: 4195340,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "crtstuff.c",
        info: 4,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "__CTOR_LIST__",
        info: 1,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 18,
        value: 6293128,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "__DTOR_LIST__",
        info: 1,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 19,
        value: 6293144,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "__JCR_LIST__",
        info: 1,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 20,
        value: 6293160,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "__do_global_dtors_aux",
        info: 2,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 13,
        value: 4195376,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "completed.6183",
        info: 1,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 25,
        value: 6293656,
        size: 1,
        version: "",
        library: "",
    }, Symbol {
        name: "p.6181",
        info: 1,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 24,
        value: 6293648,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "frame_dummy",
        info: 2,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 13,
        value: 4195440,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "crtstuff.c",
        info: 4,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "__CTOR_END__",
        info: 1,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 18,
        value: 6293136,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "__DTOR_END__",
        info: 1,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 19,
        value: 6293152,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "__FRAME_END__",
        info: 1,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 17,
        value: 4195968,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "__JCR_END__",
        info: 1,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 20,
        value: 6293160,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "__do_global_ctors_aux",
        info: 2,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 13,
        value: 4195680,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "initfini.c",
        info: 4,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "hello.c",
        info: 4,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "_GLOBAL_OFFSET_TABLE_",
        info: 1,
        other: 2,
        has_version: false,
        version_index: 0,
        section: 23,
        value: 6293592,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "__init_array_end",
        info: 0,
        other: 2,
        has_version: false,
        version_index: 0,
        section: 18,
        value: 6293124,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "__init_array_start",
        info: 0,
        other: 2,
        has_version: false,
        version_index: 0,
        section: 18,
        value: 6293124,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "_DYNAMIC",
        info: 1,
        other: 2,
        has_version: false,
        version_index: 0,
        section: 21,
        value: 6293168,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "data_start",
        info: 32,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 24,
        value: 6293632,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "__libc_csu_fini",
        info: 18,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 13,
        value: 4195520,
        size: 2,
        version: "",
        library: "",
    }, Symbol {
        name: "_start",
        info: 18,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 13,
        value: 4195296,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "__gmon_start__",
        info: 32,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 0,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "_Jv_RegisterClasses",
        info: 32,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 0,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "puts@@GLIBC_2.2.5",
        info: 18,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 0,
        value: 0,
        size: 396,
        version: "",
        library: "",
    }, Symbol {
        name: "_fini",
        info: 18,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 14,
        value: 4195732,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "__libc_start_main@@GLIBC_2.2.5",
        info: 18,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 0,
        value: 0,
        size: 450,
        version: "",
        library: "",
    }, Symbol {
        name: "_IO_stdin_used",
        info: 17,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 15,
        value: 4195748,
        size: 4,
        version: "",
        library: "",
    }, Symbol {
        name: "__data_start",
        info: 16,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 24,
        value: 6293632,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "__dso_handle",
        info: 17,
        other: 2,
        has_version: false,
        version_index: 0,
        section: 24,
        value: 6293640,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "__libc_csu_init",
        info: 18,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 13,
        value: 4195536,
        size: 137,
        version: "",
        library: "",
    }, Symbol {
        name: "__bss_start",
        info: 16,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 6293656,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "_end",
        info: 16,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 6293664,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "_edata",
        info: 16,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 6293656,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "main",
        info: 18,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 13,
        value: 4195480,
        size: 27,
        version: "",
        library: "",
    }, Symbol {
        name: "_init",
        info: 18,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 11,
        value: 4195224,
        size: 0,
        version: "",
        library: "",
    }],
}, FileTest {
    file: "testdata/hello-world-core.gz",
    hdr: FileHeader {
        class: ELFCLASS64,
        data: ELFDATA2_LSB,
        version: EV_CURRENT,
        osabi: ELFOSABI_NONE,
        abi_version: 0x0,
        byte_order: binary::little_endian,
        type: ET_CORE,
        machine: EM_X86_64,
        entry: 0x0,
    },
    sections: [],
    progs: [ProgHeader { type: PT_NOTE, flags: 0x0, off: 0x3f8, vaddr: 0x0, paddr: 0x0, filesz: 0x8ac, memsz: 0x0, align: 0x0 }, ProgHeader {
        type: PT_LOAD,
        flags: PF_X + PF_R,
        off: 0x1000,
        vaddr: 0x400000,
        paddr: 0x0,
        filesz: 0x0,
        memsz: 0x1000,
        align: 0x1000,
    }, ProgHeader {
        type: PT_LOAD,
        flags: PF_R,
        off: 0x1000,
        vaddr: 0x401000,
        paddr: 0x0,
        filesz: 0x1000,
        memsz: 0x1000,
        align: 0x1000,
    }, ProgHeader {
        type: PT_LOAD,
        flags: PF_W + PF_R,
        off: 0x2000,
        vaddr: 0x402000,
        paddr: 0x0,
        filesz: 0x1000,
        memsz: 0x1000,
        align: 0x1000,
    }, ProgHeader {
        type: PT_LOAD,
        flags: PF_X + PF_R,
        off: 0x3000,
        vaddr: 0x7f54078b8000,
        paddr: 0x0,
        filesz: 0x0,
        memsz: 0x1b5000,
        align: 0x1000,
    }, ProgHeader {
        type: PT_LOAD,
        flags: 0x0,
        off: 0x3000,
        vaddr: 0x7f5407a6d000,
        paddr: 0x0,
        filesz: 0x0,
        memsz: 0x1ff000,
        align: 0x1000,
    }, ProgHeader {
        type: PT_LOAD,
        flags: PF_R,
        off: 0x3000,
        vaddr: 0x7f5407c6c000,
        paddr: 0x0,
        filesz: 0x4000,
        memsz: 0x4000,
        align: 0x1000,
    }, ProgHeader {
        type: PT_LOAD,
        flags: PF_W + PF_R,
        off: 0x7000,
        vaddr: 0x7f5407c70000,
        paddr: 0x0,
        filesz: 0x2000,
        memsz: 0x2000,
        align: 0x1000,
    }, ProgHeader {
        type: PT_LOAD,
        flags: PF_W + PF_R,
        off: 0x9000,
        vaddr: 0x7f5407c72000,
        paddr: 0x0,
        filesz: 0x5000,
        memsz: 0x5000,
        align: 0x1000,
    }, ProgHeader {
        type: PT_LOAD,
        flags: PF_X + PF_R,
        off: 0xe000,
        vaddr: 0x7f5407c77000,
        paddr: 0x0,
        filesz: 0x0,
        memsz: 0x22000,
        align: 0x1000,
    }, ProgHeader {
        type: PT_LOAD,
        flags: PF_W + PF_R,
        off: 0xe000,
        vaddr: 0x7f5407e81000,
        paddr: 0x0,
        filesz: 0x3000,
        memsz: 0x3000,
        align: 0x1000,
    }, ProgHeader {
        type: PT_LOAD,
        flags: PF_W + PF_R,
        off: 0x11000,
        vaddr: 0x7f5407e96000,
        paddr: 0x0,
        filesz: 0x3000,
        memsz: 0x3000,
        align: 0x1000,
    }, ProgHeader {
        type: PT_LOAD,
        flags: PF_R,
        off: 0x14000,
        vaddr: 0x7f5407e99000,
        paddr: 0x0,
        filesz: 0x1000,
        memsz: 0x1000,
        align: 0x1000,
    }, ProgHeader {
        type: PT_LOAD,
        flags: PF_W + PF_R,
        off: 0x15000,
        vaddr: 0x7f5407e9a000,
        paddr: 0x0,
        filesz: 0x2000,
        memsz: 0x2000,
        align: 0x1000,
    }, ProgHeader {
        type: PT_LOAD,
        flags: PF_W + PF_R,
        off: 0x17000,
        vaddr: 0x7fff79972000,
        paddr: 0x0,
        filesz: 0x23000,
        memsz: 0x23000,
        align: 0x1000,
    }, ProgHeader {
        type: PT_LOAD,
        flags: PF_X + PF_R,
        off: 0x3a000,
        vaddr: 0x7fff799f8000,
        paddr: 0x0,
        filesz: 0x1000,
        memsz: 0x1000,
        align: 0x1000,
    }, ProgHeader {
        type: PT_LOAD,
        flags: PF_X + PF_R,
        off: 0x3b000,
        vaddr: 0xffffffffff600000,
        paddr: 0x0,
        filesz: 0x1000,
        memsz: 0x1000,
        align: 0x1000,
    }],
    needed: nil,
    symbols: nil,
}, FileTest {
    file: "testdata/compressed-32.obj",
    hdr: FileHeader {
        class: ELFCLASS32,
        data: ELFDATA2_LSB,
        version: EV_CURRENT,
        osabi: ELFOSABI_NONE,
        abi_version: 0x0,
        byte_order: binary::little_endian,
        type: ET_REL,
        machine: EM_386,
        entry: 0x0,
    },
    sections: [SectionHeader {
        name: "",
        type: SHT_NULL,
        flags: 0x0,
        addr: 0x0,
        offset: 0x0,
        size: 0x0,
        link: 0x0,
        info: 0x0,
        addralign: 0x0,
        entsize: 0x0,
        file_size: 0x0,
    }, SectionHeader {
        name: ".text",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC | SHF_EXECINSTR,
        addr: 0x0,
        offset: 0x34,
        size: 0x17,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x17,
    }, SectionHeader {
        name: ".rel.text",
        type: SHT_REL,
        flags: SHF_INFO_LINK,
        addr: 0x0,
        offset: 0x3dc,
        size: 0x10,
        link: 0x13,
        info: 0x1,
        addralign: 0x4,
        entsize: 0x8,
        file_size: 0x10,
    }, SectionHeader {
        name: ".data",
        type: SHT_PROGBITS,
        flags: SHF_WRITE | SHF_ALLOC,
        addr: 0x0,
        offset: 0x4b,
        size: 0x0,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x0,
    }, SectionHeader {
        name: ".bss",
        type: SHT_NOBITS,
        flags: SHF_WRITE | SHF_ALLOC,
        addr: 0x0,
        offset: 0x4b,
        size: 0x0,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x0,
    }, SectionHeader {
        name: ".rodata",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC,
        addr: 0x0,
        offset: 0x4b,
        size: 0xd,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0xd,
    }, SectionHeader {
        name: ".debug_info",
        type: SHT_PROGBITS,
        flags: SHF_COMPRESSED,
        addr: 0x0,
        offset: 0x58,
        size: 0xb4,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x84,
    }, SectionHeader {
        name: ".rel.debug_info",
        type: SHT_REL,
        flags: SHF_INFO_LINK,
        addr: 0x0,
        offset: 0x3ec,
        size: 0xa0,
        link: 0x13,
        info: 0x6,
        addralign: 0x4,
        entsize: 0x8,
        file_size: 0xa0,
    }, SectionHeader {
        name: ".debug_abbrev",
        type: SHT_PROGBITS,
        flags: 0x0,
        addr: 0x0,
        offset: 0xdc,
        size: 0x5a,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x5a,
    }, SectionHeader {
        name: ".debug_aranges",
        type: SHT_PROGBITS,
        flags: 0x0,
        addr: 0x0,
        offset: 0x136,
        size: 0x20,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x20,
    }, SectionHeader {
        name: ".rel.debug_aranges",
        type: SHT_REL,
        flags: SHF_INFO_LINK,
        addr: 0x0,
        offset: 0x48c,
        size: 0x10,
        link: 0x13,
        info: 0x9,
        addralign: 0x4,
        entsize: 0x8,
        file_size: 0x10,
    }, SectionHeader {
        name: ".debug_line",
        type: SHT_PROGBITS,
        flags: 0x0,
        addr: 0x0,
        offset: 0x156,
        size: 0x5c,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x5c,
    }, SectionHeader {
        name: ".rel.debug_line",
        type: SHT_REL,
        flags: SHF_INFO_LINK,
        addr: 0x0,
        offset: 0x49c,
        size: 0x8,
        link: 0x13,
        info: 0xb,
        addralign: 0x4,
        entsize: 0x8,
        file_size: 0x8,
    }, SectionHeader {
        name: ".debug_str",
        type: SHT_PROGBITS,
        flags: SHF_MERGE | SHF_STRINGS | SHF_COMPRESSED,
        addr: 0x0,
        offset: 0x1b2,
        size: 0x10f,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x1,
        file_size: 0xb3,
    }, SectionHeader {
        name: ".comment",
        type: SHT_PROGBITS,
        flags: SHF_MERGE | SHF_STRINGS,
        addr: 0x0,
        offset: 0x265,
        size: 0x2a,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x1,
        file_size: 0x2a,
    }, SectionHeader {
        name: ".note.GNU-stack",
        type: SHT_PROGBITS,
        flags: 0x0,
        addr: 0x0,
        offset: 0x28f,
        size: 0x0,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x0,
    }, SectionHeader {
        name: ".eh_frame",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC,
        addr: 0x0,
        offset: 0x290,
        size: 0x38,
        link: 0x0,
        info: 0x0,
        addralign: 0x4,
        entsize: 0x0,
        file_size: 0x38,
    }, SectionHeader {
        name: ".rel.eh_frame",
        type: SHT_REL,
        flags: SHF_INFO_LINK,
        addr: 0x0,
        offset: 0x4a4,
        size: 0x8,
        link: 0x13,
        info: 0x10,
        addralign: 0x4,
        entsize: 0x8,
        file_size: 0x8,
    }, SectionHeader {
        name: ".shstrtab",
        type: SHT_STRTAB,
        flags: 0x0,
        addr: 0x0,
        offset: 0x4ac,
        size: 0xab,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0xab,
    }, SectionHeader {
        name: ".symtab",
        type: SHT_SYMTAB,
        flags: 0x0,
        addr: 0x0,
        offset: 0x2c8,
        size: 0x100,
        link: 0x14,
        info: 0xe,
        addralign: 0x4,
        entsize: 0x10,
        file_size: 0x100,
    }, SectionHeader {
        name: ".strtab",
        type: SHT_STRTAB,
        flags: 0x0,
        addr: 0x0,
        offset: 0x3c8,
        size: 0x13,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x13,
    }],
    progs: [],
    needed: nil,
    symbols: [Symbol {
        name: "hello.c",
        info: 4,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 1,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 3,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 4,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 5,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 6,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 8,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 9,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 11,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 13,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 15,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 16,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 14,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "main",
        info: 18,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 1,
        value: 0,
        size: 23,
        version: "",
        library: "",
    }, Symbol {
        name: "puts",
        info: 16,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 0,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }],
}, FileTest {
    file: "testdata/compressed-64.obj",
    hdr: FileHeader {
        class: ELFCLASS64,
        data: ELFDATA2_LSB,
        version: EV_CURRENT,
        osabi: ELFOSABI_NONE,
        abi_version: 0x0,
        byte_order: binary::little_endian,
        type: ET_REL,
        machine: EM_X86_64,
        entry: 0x0,
    },
    sections: [SectionHeader {
        name: "",
        type: SHT_NULL,
        flags: 0x0,
        addr: 0x0,
        offset: 0x0,
        size: 0x0,
        link: 0x0,
        info: 0x0,
        addralign: 0x0,
        entsize: 0x0,
        file_size: 0x0,
    }, SectionHeader {
        name: ".text",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC | SHF_EXECINSTR,
        addr: 0x0,
        offset: 0x40,
        size: 0x1b,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x1b,
    }, SectionHeader {
        name: ".rela.text",
        type: SHT_RELA,
        flags: SHF_INFO_LINK,
        addr: 0x0,
        offset: 0x488,
        size: 0x30,
        link: 0x13,
        info: 0x1,
        addralign: 0x8,
        entsize: 0x18,
        file_size: 0x30,
    }, SectionHeader {
        name: ".data",
        type: SHT_PROGBITS,
        flags: SHF_WRITE | SHF_ALLOC,
        addr: 0x0,
        offset: 0x5b,
        size: 0x0,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x0,
    }, SectionHeader {
        name: ".bss",
        type: SHT_NOBITS,
        flags: SHF_WRITE | SHF_ALLOC,
        addr: 0x0,
        offset: 0x5b,
        size: 0x0,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x0,
    }, SectionHeader {
        name: ".rodata",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC,
        addr: 0x0,
        offset: 0x5b,
        size: 0xd,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0xd,
    }, SectionHeader {
        name: ".debug_info",
        type: SHT_PROGBITS,
        flags: SHF_COMPRESSED,
        addr: 0x0,
        offset: 0x68,
        size: 0xba,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x72,
    }, SectionHeader {
        name: ".rela.debug_info",
        type: SHT_RELA,
        flags: SHF_INFO_LINK,
        addr: 0x0,
        offset: 0x4b8,
        size: 0x1c8,
        link: 0x13,
        info: 0x6,
        addralign: 0x8,
        entsize: 0x18,
        file_size: 0x1c8,
    }, SectionHeader {
        name: ".debug_abbrev",
        type: SHT_PROGBITS,
        flags: 0x0,
        addr: 0x0,
        offset: 0xda,
        size: 0x5c,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x5c,
    }, SectionHeader {
        name: ".debug_aranges",
        type: SHT_PROGBITS,
        flags: SHF_COMPRESSED,
        addr: 0x0,
        offset: 0x136,
        size: 0x30,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x2f,
    }, SectionHeader {
        name: ".rela.debug_aranges",
        type: SHT_RELA,
        flags: SHF_INFO_LINK,
        addr: 0x0,
        offset: 0x680,
        size: 0x30,
        link: 0x13,
        info: 0x9,
        addralign: 0x8,
        entsize: 0x18,
        file_size: 0x30,
    }, SectionHeader {
        name: ".debug_line",
        type: SHT_PROGBITS,
        flags: 0x0,
        addr: 0x0,
        offset: 0x165,
        size: 0x60,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x60,
    }, SectionHeader {
        name: ".rela.debug_line",
        type: SHT_RELA,
        flags: SHF_INFO_LINK,
        addr: 0x0,
        offset: 0x6b0,
        size: 0x18,
        link: 0x13,
        info: 0xb,
        addralign: 0x8,
        entsize: 0x18,
        file_size: 0x18,
    }, SectionHeader {
        name: ".debug_str",
        type: SHT_PROGBITS,
        flags: SHF_MERGE | SHF_STRINGS | SHF_COMPRESSED,
        addr: 0x0,
        offset: 0x1c5,
        size: 0x104,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x1,
        file_size: 0xc3,
    }, SectionHeader {
        name: ".comment",
        type: SHT_PROGBITS,
        flags: SHF_MERGE | SHF_STRINGS,
        addr: 0x0,
        offset: 0x288,
        size: 0x2a,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x1,
        file_size: 0x2a,
    }, SectionHeader {
        name: ".note.GNU-stack",
        type: SHT_PROGBITS,
        flags: 0x0,
        addr: 0x0,
        offset: 0x2b2,
        size: 0x0,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x0,
    }, SectionHeader {
        name: ".eh_frame",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC,
        addr: 0x0,
        offset: 0x2b8,
        size: 0x38,
        link: 0x0,
        info: 0x0,
        addralign: 0x8,
        entsize: 0x0,
        file_size: 0x38,
    }, SectionHeader {
        name: ".rela.eh_frame",
        type: SHT_RELA,
        flags: SHF_INFO_LINK,
        addr: 0x0,
        offset: 0x6c8,
        size: 0x18,
        link: 0x13,
        info: 0x10,
        addralign: 0x8,
        entsize: 0x18,
        file_size: 0x18,
    }, SectionHeader {
        name: ".shstrtab",
        type: SHT_STRTAB,
        flags: 0x0,
        addr: 0x0,
        offset: 0x6e0,
        size: 0xb0,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0xb0,
    }, SectionHeader {
        name: ".symtab",
        type: SHT_SYMTAB,
        flags: 0x0,
        addr: 0x0,
        offset: 0x2f0,
        size: 0x180,
        link: 0x14,
        info: 0xe,
        addralign: 0x8,
        entsize: 0x18,
        file_size: 0x180,
    }, SectionHeader {
        name: ".strtab",
        type: SHT_STRTAB,
        flags: 0x0,
        addr: 0x0,
        offset: 0x470,
        size: 0x13,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x13,
    }],
    progs: [],
    needed: nil,
    symbols: [Symbol {
        name: "hello.c",
        info: 4,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 1,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 3,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 4,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 5,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 6,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 8,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 9,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 11,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 13,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 15,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 16,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 14,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "main",
        info: 18,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 1,
        value: 0,
        size: 27,
        version: "",
        library: "",
    }, Symbol {
        name: "puts",
        info: 16,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 0,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }],
}, FileTest {
    file: "testdata/go-relocation-test-gcc620-sparc64.obj",
    hdr: FileHeader {
        class: ELFCLASS64,
        data: ELFDATA2_MSB,
        version: EV_CURRENT,
        osabi: ELFOSABI_NONE,
        abi_version: 0x0,
        byte_order: binary::big_endian,
        type: ET_REL,
        machine: EM_SPARCV9,
        entry: 0x0,
    },
    sections: [SectionHeader {
        name: "",
        type: SHT_NULL,
        flags: 0x0,
        addr: 0x0,
        offset: 0x0,
        size: 0x0,
        link: 0x0,
        info: 0x0,
        addralign: 0x0,
        entsize: 0x0,
        file_size: 0x0,
    }, SectionHeader {
        name: ".text",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC + SHF_EXECINSTR,
        addr: 0x0,
        offset: 0x40,
        size: 0x2c,
        link: 0x0,
        info: 0x0,
        addralign: 0x4,
        entsize: 0x0,
        file_size: 0x2c,
    }, SectionHeader {
        name: ".rela.text",
        type: SHT_RELA,
        flags: SHF_INFO_LINK,
        addr: 0x0,
        offset: 0xa58,
        size: 0x48,
        link: 0x13,
        info: 0x1,
        addralign: 0x8,
        entsize: 0x18,
        file_size: 0x48,
    }, SectionHeader {
        name: ".data",
        type: SHT_PROGBITS,
        flags: SHF_WRITE + SHF_ALLOC,
        addr: 0x0,
        offset: 0x6c,
        size: 0x0,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x0,
    }, SectionHeader {
        name: ".bss",
        type: SHT_NOBITS,
        flags: SHF_WRITE + SHF_ALLOC,
        addr: 0x0,
        offset: 0x6c,
        size: 0x0,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x0,
    }, SectionHeader {
        name: ".rodata",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC,
        addr: 0x0,
        offset: 0x70,
        size: 0xd,
        link: 0x0,
        info: 0x0,
        addralign: 0x8,
        entsize: 0x0,
        file_size: 0xd,
    }, SectionHeader {
        name: ".debug_info",
        type: SHT_PROGBITS,
        flags: 0x0,
        addr: 0x0,
        offset: 0x7d,
        size: 0x346,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x346,
    }, SectionHeader {
        name: ".rela.debug_info",
        type: SHT_RELA,
        flags: SHF_INFO_LINK,
        addr: 0x0,
        offset: 0xaa0,
        size: 0x630,
        link: 0x13,
        info: 0x6,
        addralign: 0x8,
        entsize: 0x18,
        file_size: 0x630,
    }, SectionHeader {
        name: ".debug_abbrev",
        type: SHT_PROGBITS,
        flags: 0x0,
        addr: 0x0,
        offset: 0x3c3,
        size: 0xf1,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0xf1,
    }, SectionHeader {
        name: ".debug_aranges",
        type: SHT_PROGBITS,
        flags: 0x0,
        addr: 0x0,
        offset: 0x4b4,
        size: 0x30,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x30,
    }, SectionHeader {
        name: ".rela.debug_aranges",
        type: SHT_RELA,
        flags: SHF_INFO_LINK,
        addr: 0x0,
        offset: 0x10d0,
        size: 0x30,
        link: 0x13,
        info: 0x9,
        addralign: 0x8,
        entsize: 0x18,
        file_size: 0x30,
    }, SectionHeader {
        name: ".debug_line",
        type: SHT_PROGBITS,
        flags: 0x0,
        addr: 0x0,
        offset: 0x4e4,
        size: 0xd3,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0xd3,
    }, SectionHeader {
        name: ".rela.debug_line",
        type: SHT_RELA,
        flags: SHF_INFO_LINK,
        addr: 0x0,
        offset: 0x1100,
        size: 0x18,
        link: 0x13,
        info: 0xb,
        addralign: 0x8,
        entsize: 0x18,
        file_size: 0x18,
    }, SectionHeader {
        name: ".debug_str",
        type: SHT_PROGBITS,
        flags: SHF_MERGE + SHF_STRINGS,
        addr: 0x0,
        offset: 0x5b7,
        size: 0x2a3,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x1,
        file_size: 0x2a3,
    }, SectionHeader {
        name: ".comment",
        type: SHT_PROGBITS,
        flags: SHF_MERGE + SHF_STRINGS,
        addr: 0x0,
        offset: 0x85a,
        size: 0x2e,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x1,
        file_size: 0x2e,
    }, SectionHeader {
        name: ".note.GNU-stack",
        type: SHT_PROGBITS,
        flags: 0x0,
        addr: 0x0,
        offset: 0x888,
        size: 0x0,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x0,
    }, SectionHeader {
        name: ".debug_frame",
        type: SHT_PROGBITS,
        flags: 0x0,
        addr: 0x0,
        offset: 0x888,
        size: 0x38,
        link: 0x0,
        info: 0x0,
        addralign: 0x8,
        entsize: 0x0,
        file_size: 0x38,
    }, SectionHeader {
        name: ".rela.debug_frame",
        type: SHT_RELA,
        flags: SHF_INFO_LINK,
        addr: 0x0,
        offset: 0x1118,
        size: 0x30,
        link: 0x13,
        info: 0x10,
        addralign: 0x8,
        entsize: 0x18,
        file_size: 0x30,
    }, SectionHeader {
        name: ".shstrtab",
        type: SHT_STRTAB,
        flags: 0x0,
        addr: 0x0,
        offset: 0x1148,
        size: 0xb3,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0xb3,
    }, SectionHeader {
        name: ".symtab",
        type: SHT_SYMTAB,
        flags: 0x0,
        addr: 0x0,
        offset: 0x8c0,
        size: 0x180,
        link: 0x14,
        info: 0xe,
        addralign: 0x8,
        entsize: 0x18,
        file_size: 0x180,
    }, SectionHeader {
        name: ".strtab",
        type: SHT_STRTAB,
        flags: 0x0,
        addr: 0x0,
        offset: 0xa40,
        size: 0x13,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x13,
    }],
    progs: [],
    needed: nil,
    symbols: [Symbol {
        name: "hello.c",
        info: 4,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 65521,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 1,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 3,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 4,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 5,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 6,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 8,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 9,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 11,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 13,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 15,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 16,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "",
        info: 3,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 14,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }, Symbol {
        name: "main",
        info: 18,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 1,
        value: 0,
        size: 44,
        version: "",
        library: "",
    }, Symbol {
        name: "puts",
        info: 16,
        other: 0,
        has_version: false,
        version_index: 0,
        section: 0,
        value: 0,
        size: 0,
        version: "",
        library: "",
    }],
}, FileTest {
    file: "testdata/gcc-riscv64-linux-exec",
    hdr: FileHeader {
        class: ELFCLASS64,
        data: ELFDATA2_LSB,
        version: EV_CURRENT,
        osabi: ELFOSABI_NONE,
        abi_version: 0,
        byte_order: binary::little_endian,
        type: ET_EXEC,
        machine: EM_RISCV,
        entry: 0x10460,
    },
    sections: [SectionHeader {
        name: "",
        type: SHT_NULL,
        flags: 0x0,
        addr: 0x0,
        offset: 0x0,
        size: 0x0,
        link: 0x0,
        info: 0x0,
        addralign: 0x0,
        entsize: 0x0,
        file_size: 0x0,
    }, SectionHeader {
        name: ".interp",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC,
        addr: 0x10270,
        offset: 0x270,
        size: 0x21,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x21,
    }, SectionHeader {
        name: ".note.gnu.build-id",
        type: SHT_NOTE,
        flags: SHF_ALLOC,
        addr: 0x10294,
        offset: 0x294,
        size: 0x24,
        link: 0x0,
        info: 0x0,
        addralign: 0x4,
        entsize: 0x0,
        file_size: 0x24,
    }, SectionHeader {
        name: ".note.ABI-tag",
        type: SHT_NOTE,
        flags: SHF_ALLOC,
        addr: 0x102b8,
        offset: 0x2b8,
        size: 0x20,
        link: 0x0,
        info: 0x0,
        addralign: 0x4,
        entsize: 0x0,
        file_size: 0x20,
    }, SectionHeader {
        name: ".gnu.hash",
        type: SHT_GNU_HASH,
        flags: SHF_ALLOC,
        addr: 0x102d8,
        offset: 0x2d8,
        size: 0x30,
        link: 0x5,
        info: 0x0,
        addralign: 0x8,
        entsize: 0x0,
        file_size: 0x30,
    }, SectionHeader {
        name: ".dynsym",
        type: SHT_DYNSYM,
        flags: SHF_ALLOC,
        addr: 0x10308,
        offset: 0x308,
        size: 0x60,
        link: 0x6,
        info: 0x1,
        addralign: 0x8,
        entsize: 0x18,
        file_size: 0x60,
    }, SectionHeader {
        name: ".dynstr",
        type: SHT_STRTAB,
        flags: SHF_ALLOC,
        addr: 0x10368,
        offset: 0x368,
        size: 0x4a,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x4a,
    }, SectionHeader {
        name: ".gnu.version",
        type: SHT_GNU_VERSYM,
        flags: SHF_ALLOC,
        addr: 0x103b2,
        offset: 0x3b2,
        size: 0x8,
        link: 0x5,
        info: 0x0,
        addralign: 0x2,
        entsize: 0x2,
        file_size: 0x8,
    }, SectionHeader {
        name: ".gnu.version_r",
        type: SHT_GNU_VERNEED,
        flags: SHF_ALLOC,
        addr: 0x103c0,
        offset: 0x3c0,
        size: 0x30,
        link: 0x6,
        info: 0x1,
        addralign: 0x8,
        entsize: 0x0,
        file_size: 0x30,
    }, SectionHeader {
        name: ".rela.plt",
        type: SHT_RELA,
        flags: SHF_ALLOC + SHF_INFO_LINK,
        addr: 0x103f0,
        offset: 0x3f0,
        size: 0x30,
        link: 0x5,
        info: 0x14,
        addralign: 0x8,
        entsize: 0x18,
        file_size: 0x30,
    }, SectionHeader {
        name: ".plt",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC + SHF_EXECINSTR,
        addr: 0x10420,
        offset: 0x420,
        size: 0x40,
        link: 0x0,
        info: 0x0,
        addralign: 0x10,
        entsize: 0x10,
        file_size: 0x40,
    }, SectionHeader {
        name: ".text",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC + SHF_EXECINSTR,
        addr: 0x10460,
        offset: 0x460,
        size: 0xd8,
        link: 0x0,
        info: 0x0,
        addralign: 0x4,
        entsize: 0x0,
        file_size: 0xd8,
    }, SectionHeader {
        name: ".rodata",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC,
        addr: 0x10538,
        offset: 0x538,
        size: 0x15,
        link: 0x0,
        info: 0x0,
        addralign: 0x8,
        entsize: 0x0,
        file_size: 0x15,
    }, SectionHeader {
        name: ".eh_frame_hdr",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC,
        addr: 0x10550,
        offset: 0x550,
        size: 0x24,
        link: 0x0,
        info: 0x0,
        addralign: 0x4,
        entsize: 0x0,
        file_size: 0x24,
    }, SectionHeader {
        name: ".eh_frame",
        type: SHT_PROGBITS,
        flags: SHF_ALLOC,
        addr: 0x10578,
        offset: 0x578,
        size: 0x6c,
        link: 0x0,
        info: 0x0,
        addralign: 0x8,
        entsize: 0x0,
        file_size: 0x6c,
    }, SectionHeader {
        name: ".preinit_array",
        type: SHT_PREINIT_ARRAY,
        flags: SHF_WRITE + SHF_ALLOC,
        addr: 0x11e00,
        offset: 0xe00,
        size: 0x8,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x8,
        file_size: 0x8,
    }, SectionHeader {
        name: ".init_array",
        type: SHT_INIT_ARRAY,
        flags: SHF_WRITE + SHF_ALLOC,
        addr: 0x11e08,
        offset: 0xe08,
        size: 0x8,
        link: 0x0,
        info: 0x0,
        addralign: 0x8,
        entsize: 0x8,
        file_size: 0x8,
    }, SectionHeader {
        name: ".fini_array",
        type: SHT_FINI_ARRAY,
        flags: SHF_WRITE + SHF_ALLOC,
        addr: 0x11e10,
        offset: 0xe10,
        size: 0x8,
        link: 0x0,
        info: 0x0,
        addralign: 0x8,
        entsize: 0x8,
        file_size: 0x8,
    }, SectionHeader {
        name: ".dynamic",
        type: SHT_DYNAMIC,
        flags: SHF_WRITE + SHF_ALLOC,
        addr: 0x11e18,
        offset: 0xe18,
        size: 0x1d0,
        link: 0x6,
        info: 0x0,
        addralign: 0x8,
        entsize: 0x10,
        file_size: 0x1d0,
    }, SectionHeader {
        name: ".got",
        type: SHT_PROGBITS,
        flags: SHF_WRITE + SHF_ALLOC,
        addr: 0x11fe8,
        offset: 0xfe8,
        size: 0x8,
        link: 0x0,
        info: 0x0,
        addralign: 0x8,
        entsize: 0x8,
        file_size: 0x8,
    }, SectionHeader {
        name: ".got.plt",
        type: SHT_PROGBITS,
        flags: SHF_WRITE + SHF_ALLOC,
        addr: 0x11ff0,
        offset: 0xff0,
        size: 0x20,
        link: 0x0,
        info: 0x0,
        addralign: 0x8,
        entsize: 0x8,
        file_size: 0x20,
    }, SectionHeader {
        name: ".sdata",
        type: SHT_PROGBITS,
        flags: SHF_WRITE + SHF_ALLOC,
        addr: 0x12010,
        offset: 0x1010,
        size: 0x8,
        link: 0x0,
        info: 0x0,
        addralign: 0x8,
        entsize: 0x0,
        file_size: 0x8,
    }, SectionHeader {
        name: ".bss",
        type: SHT_NOBITS,
        flags: SHF_WRITE + SHF_ALLOC,
        addr: 0x12018,
        offset: 0x1018,
        size: 0x8,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x8,
    }, SectionHeader {
        name: ".comment",
        type: SHT_PROGBITS,
        flags: SHF_MERGE + SHF_STRINGS,
        addr: 0x0,
        offset: 0x1018,
        size: 0x26,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x1,
        file_size: 0x26,
    }, SectionHeader {
        name: ".riscv.attributes",
        type: SHT_RISCV_ATTRIBUTES,
        flags: 0x0,
        addr: 0x0,
        offset: 0x103e,
        size: 0x66,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0x66,
    }, SectionHeader {
        name: ".shstrtab",
        type: SHT_STRTAB,
        flags: 0x0,
        addr: 0x0,
        offset: 0x10a4,
        size: 0xff,
        link: 0x0,
        info: 0x0,
        addralign: 0x1,
        entsize: 0x0,
        file_size: 0xff,
    }],
    progs: [ProgHeader {
        type: PT_PHDR,
        flags: PF_R,
        off: 0x40,
        vaddr: 0x10040,
        paddr: 0x10040,
        filesz: 0x230,
        memsz: 0x230,
        align: 0x8,
    }, ProgHeader {
        type: PT_INTERP,
        flags: PF_R,
        off: 0x270,
        vaddr: 0x10270,
        paddr: 0x10270,
        filesz: 0x21,
        memsz: 0x21,
        align: 0x1,
    }, ProgHeader {
        type: PT_RISCV_ATTRIBUTES,
        flags: PF_R,
        off: 0x103e,
        vaddr: 0x0,
        paddr: 0x0,
        filesz: 0x66,
        memsz: 0x0,
        align: 0x1,
    }, ProgHeader {
        type: PT_LOAD,
        flags: PF_X + PF_R,
        off: 0x0,
        vaddr: 0x10000,
        paddr: 0x10000,
        filesz: 0x5e4,
        memsz: 0x5e4,
        align: 0x1000,
    }, ProgHeader {
        type: PT_LOAD,
        flags: PF_W + PF_R,
        off: 0xe00,
        vaddr: 0x11e00,
        paddr: 0x11e00,
        filesz: 0x218,
        memsz: 0x220,
        align: 0x1000,
    }, ProgHeader {
        type: PT_DYNAMIC,
        flags: PF_W + PF_R,
        off: 0xe18,
        vaddr: 0x11e18,
        paddr: 0x11e18,
        filesz: 0x1d0,
        memsz: 0x1d0,
        align: 0x8,
    }, ProgHeader {
        type: PT_NOTE,
        flags: PF_R,
        off: 0x294,
        vaddr: 0x10294,
        paddr: 0x10294,
        filesz: 0x44,
        memsz: 0x44,
        align: 0x4,
    }, ProgHeader {
        type: PT_GNU_EH_FRAME,
        flags: PF_R,
        off: 0x550,
        vaddr: 0x10550,
        paddr: 0x10550,
        filesz: 0x24,
        memsz: 0x24,
        align: 0x4,
    }, ProgHeader {
        type: PT_GNU_STACK,
        flags: PF_W + PF_R,
        off: 0x0,
        vaddr: 0x0,
        paddr: 0x0,
        filesz: 0x0,
        memsz: 0x0,
        align: 0x10,
    }, ProgHeader {
        type: PT_GNU_RELRO,
        flags: PF_R,
        off: 0xe00,
        vaddr: 0x11e00,
        paddr: 0x11e00,
        filesz: 0x200,
        memsz: 0x200,
        align: 0x1,
    }],
    needed: ["libc.so.6"],
    symbols: nil,
}]

export function test_open(mutable t: &testing::T) {
    for i in 0..<file_tests.length() {
        let tt = &file_tests[i]
        let mutable f: &File = nil
        let mutable err: Error = nil
        if path::ext(tt.file) == ".gz" {
            let mutable r: io::ReaderAt = nil
            {
                (r, err) = decompress(tt.file)
                if err == nil {
                    (f, err) = new_file(r)
                }
            }
        } else {
            (f, err) = open(tt.file)
        }
        if err != nil {
            t.common.errorf("cannot open file %s: %v", tt.file, err)
            continue
        }
        defer f.close()
        if f.file_header != tt.hdr {
            t.common.errorf("open %s:\n\thave %#v\n\twant %#v\n", tt.file, f.file_header, tt.hdr)
            continue
        }
        for (i, s) in f.sections {
            if i >= tt.sections.length() {
                break
            }
            let sh = tt.sections[i]
            if s.section_header != sh {
                t.common.errorf("open %s, section %d:\n\thave %#v\n\twant %#v\n", tt.file, i, s.section_header, sh)
            }
        }
        for (i, p) in f.progs {
            if i >= tt.progs.length() {
                break
            }
            let ph = tt.progs[i]
            if p.prog_header != ph {
                t.common.errorf("open %s, program %d:\n\thave %#v\n\twant %#v\n", tt.file, i, p.prog_header, ph)
            }
        }
        let mutable tn = tt.sections.length()
        let mutable fn = f.sections.length()
        if tn != fn {
            t.common.errorf("open %s: len(Sections) = %d, want %d", tt.file, fn, tn)
        }
        tn = tt.progs.length()
        fn = f.progs.length()
        if tn != fn {
            t.common.errorf("open %s: len(Progs) = %d, want %d", tt.file, fn, tn)
        }
        let tl = tt.needed
        let mutable fl: [string] = nil
        (fl, err) = f.imported_libraries()
        if err != nil {
            t.common.error(err)
        }
        if not reflect::deep_equal(tl, fl) {
            t.common.errorf("open %s: DT_NEEDED = %v, want %v", tt.file, tl, fl)
        }
        let mutable symbols: [Symbol] = nil
        (symbols, err) = f.symbols()
        if tt.symbols == nil {
            if not errors::is(err, err_no_symbols) {
                t.common.errorf("open %s: Symbols() expected ErrNoSymbols, have nil", tt.file)
            }
            if symbols != nil {
                t.common.errorf("open %s: Symbols() expected no symbols, have %v", tt.file, symbols)
            }
        } else {
            if err != nil {
                t.common.errorf("open %s: Symbols() unexpected error %v", tt.file, err)
            }
            if not slices::equal(symbols, tt.symbols) {
                t.common.errorf("open %s: Symbols() = %v, want %v", tt.file, symbols, tt.symbols)
            }
        }
    }
}

// elf.NewFile requires io.ReaderAt, which compress/gzip cannot
// provide. Decompress the file to a bytes.Reader.
function decompress(gz: string) -> (io::ReaderAt, Error) {
    let (mutable in, mutable err) = os::open(gz)
    if err != nil {
        return (nil, err)
    }
    defer in.close()
    let mutable r: &gzip::Reader = nil
    (r, err) = gzip::new_reader(in)
    if err != nil {
        return (nil, err)
    }
    let mutable out = bytes::Buffer {}
    (_, err) = io::copy(&out, r)
    return (bytes::new_reader(out.bytes()), err)
}

struct RelocationTestEntry {
    entry_number: integer,
    entry: &dwarf::Entry,
    pc_ranges: [[uint64; 2]],
}

struct RelocationTest {
    file: string,
    entries: [RelocationTestEntry],
}

let relocation_tests: [RelocationTest] = [RelocationTest { file: "testdata/go-relocation-test-gcc441-x86-64.obj", entries: [RelocationTestEntry { entry: &dwarf::Entry {
    offset: 0xb,
    tag: dwarf::TAG_COMPILE_UNIT,
    children: true,
    field: [
        dwarf::Field { attr: dwarf::ATTR_PRODUCER, val: "GNU C 4.4.1", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LANGUAGE, val: 1 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_NAME, val: "go-relocation-test.c", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_COMP_DIR, val: "/tmp", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LOWPC, val: 0x0 as uint64, class: dwarf::CLASS_ADDRESS },
        dwarf::Field { attr: dwarf::ATTR_HIGHPC, val: 0x6 as uint64, class: dwarf::CLASS_ADDRESS },
        dwarf::Field { attr: dwarf::ATTR_STMT_LIST, val: 0 as int64, class: dwarf::CLASS_LINE_PTR }
    ],
}, pc_ranges: [[0x0, 0x6]] }] }, RelocationTest { file: "testdata/go-relocation-test-gcc441-x86.obj", entries: [RelocationTestEntry { entry: &dwarf::Entry {
    offset: 0xb,
    tag: dwarf::TAG_COMPILE_UNIT,
    children: true,
    field: [
        dwarf::Field { attr: dwarf::ATTR_PRODUCER, val: "GNU C 4.4.1", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LANGUAGE, val: 1 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_NAME, val: "t.c", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_COMP_DIR, val: "/tmp", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LOWPC, val: 0x0 as uint64, class: dwarf::CLASS_ADDRESS },
        dwarf::Field { attr: dwarf::ATTR_HIGHPC, val: 0x5 as uint64, class: dwarf::CLASS_ADDRESS },
        dwarf::Field { attr: dwarf::ATTR_STMT_LIST, val: 0 as int64, class: dwarf::CLASS_LINE_PTR }
    ],
}, pc_ranges: [[0x0, 0x5]] }] }, RelocationTest { file: "testdata/go-relocation-test-gcc424-x86-64.obj", entries: [RelocationTestEntry { entry: &dwarf::Entry {
    offset: 0xb,
    tag: dwarf::TAG_COMPILE_UNIT,
    children: true,
    field: [
        dwarf::Field { attr: dwarf::ATTR_PRODUCER, val: "GNU C 4.2.4 (Ubuntu 4.2.4-1ubuntu4)", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LANGUAGE, val: 1 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_NAME, val: "go-relocation-test-gcc424.c", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_COMP_DIR, val: "/tmp", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LOWPC, val: 0x0 as uint64, class: dwarf::CLASS_ADDRESS },
        dwarf::Field { attr: dwarf::ATTR_HIGHPC, val: 0x6 as uint64, class: dwarf::CLASS_ADDRESS },
        dwarf::Field { attr: dwarf::ATTR_STMT_LIST, val: 0 as int64, class: dwarf::CLASS_LINE_PTR }
    ],
}, pc_ranges: [[0x0, 0x6]] }] }, RelocationTest { file: "testdata/go-relocation-test-gcc482-aarch64.obj", entries: [RelocationTestEntry { entry: &dwarf::Entry {
    offset: 0xb,
    tag: dwarf::TAG_COMPILE_UNIT,
    children: true,
    field: [
        dwarf::Field { attr: dwarf::ATTR_PRODUCER, val: "GNU C 4.8.2 -g -fstack-protector", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LANGUAGE, val: 1 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_NAME, val: "go-relocation-test-gcc482.c", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_COMP_DIR, val: "/tmp", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LOWPC, val: 0x0 as uint64, class: dwarf::CLASS_ADDRESS },
        dwarf::Field { attr: dwarf::ATTR_HIGHPC, val: 0x24 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_STMT_LIST, val: 0 as int64, class: dwarf::CLASS_LINE_PTR }
    ],
}, pc_ranges: [[0x0, 0x24]] }] }, RelocationTest { file: "testdata/go-relocation-test-gcc492-arm.obj", entries: [RelocationTestEntry { entry: &dwarf::Entry {
    offset: 0xb,
    tag: dwarf::TAG_COMPILE_UNIT,
    children: true,
    field: [
        dwarf::Field { attr: dwarf::ATTR_PRODUCER, val: "GNU C 4.9.2 20141224 (prerelease) -march=armv7-a -mfloat-abi=hard -mfpu=vfpv3-d16 -mtls-dialect=gnu -g", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LANGUAGE, val: 1 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_NAME, val: "go-relocation-test-gcc492.c", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_COMP_DIR, val: "/root/go/src/debug/elf/testdata", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LOWPC, val: 0x0 as uint64, class: dwarf::CLASS_ADDRESS },
        dwarf::Field { attr: dwarf::ATTR_HIGHPC, val: 0x28 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_STMT_LIST, val: 0 as int64, class: dwarf::CLASS_LINE_PTR }
    ],
}, pc_ranges: [[0x0, 0x28]] }] }, RelocationTest { file: "testdata/go-relocation-test-clang-arm.obj", entries: [RelocationTestEntry { entry: &dwarf::Entry {
    offset: 0xb,
    tag: dwarf::TAG_COMPILE_UNIT,
    children: true,
    field: [
        dwarf::Field { attr: dwarf::ATTR_PRODUCER, val: "Debian clang version 3.5.0-10 (tags/RELEASE_350/final) (based on LLVM 3.5.0)", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LANGUAGE, val: 12 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_NAME, val: "hello.c", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_STMT_LIST, val: 0x0 as int64, class: dwarf::CLASS_LINE_PTR },
        dwarf::Field { attr: dwarf::ATTR_COMP_DIR, val: "/tmp", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LOWPC, val: 0x0 as uint64, class: dwarf::CLASS_ADDRESS },
        dwarf::Field { attr: dwarf::ATTR_HIGHPC, val: 0x30 as int64, class: dwarf::CLASS_CONSTANT }
    ],
}, pc_ranges: [[0x0, 0x30]] }] }, RelocationTest { file: "testdata/go-relocation-test-gcc5-ppc.obj", entries: [RelocationTestEntry { entry: &dwarf::Entry {
    offset: 0xb,
    tag: dwarf::TAG_COMPILE_UNIT,
    children: true,
    field: [
        dwarf::Field { attr: dwarf::ATTR_PRODUCER, val: "GNU C11 5.0.0 20150116 (experimental) -Asystem=linux -Asystem=unix -Asystem=posix -g", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LANGUAGE, val: 12 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_NAME, val: "go-relocation-test-gcc5-ppc.c", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_COMP_DIR, val: "/tmp", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LOWPC, val: 0x0 as uint64, class: dwarf::CLASS_ADDRESS },
        dwarf::Field { attr: dwarf::ATTR_HIGHPC, val: 0x44 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_STMT_LIST, val: 0 as int64, class: dwarf::CLASS_LINE_PTR }
    ],
}, pc_ranges: [[0x0, 0x44]] }] }, RelocationTest { file: "testdata/go-relocation-test-gcc482-ppc64le.obj", entries: [RelocationTestEntry { entry: &dwarf::Entry {
    offset: 0xb,
    tag: dwarf::TAG_COMPILE_UNIT,
    children: true,
    field: [
        dwarf::Field { attr: dwarf::ATTR_PRODUCER, val: "GNU C 4.8.2 -Asystem=linux -Asystem=unix -Asystem=posix -msecure-plt -mtune=power8 -mcpu=power7 -gdwarf-2 -fstack-protector", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LANGUAGE, val: 1 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_NAME, val: "go-relocation-test-gcc482-ppc64le.c", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_COMP_DIR, val: "/tmp", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LOWPC, val: 0x0 as uint64, class: dwarf::CLASS_ADDRESS },
        dwarf::Field { attr: dwarf::ATTR_HIGHPC, val: 0x24 as uint64, class: dwarf::CLASS_ADDRESS },
        dwarf::Field { attr: dwarf::ATTR_STMT_LIST, val: 0 as int64, class: dwarf::CLASS_LINE_PTR }
    ],
}, pc_ranges: [[0x0, 0x24]] }] }, RelocationTest { file: "testdata/go-relocation-test-gcc492-mips64.obj", entries: [RelocationTestEntry { entry: &dwarf::Entry {
    offset: 0xb,
    tag: dwarf::TAG_COMPILE_UNIT,
    children: true,
    field: [
        dwarf::Field { attr: dwarf::ATTR_PRODUCER, val: "GNU C 4.9.2 -meb -mabi=64 -march=mips3 -mtune=mips64 -mllsc -mno-shared -g", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LANGUAGE, val: 1 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_NAME, val: "hello.c", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_COMP_DIR, val: "/tmp", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LOWPC, val: 0x0 as uint64, class: dwarf::CLASS_ADDRESS },
        dwarf::Field { attr: dwarf::ATTR_HIGHPC, val: 0x64 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_STMT_LIST, val: 0 as int64, class: dwarf::CLASS_LINE_PTR }
    ],
}, pc_ranges: [[0x0, 0x64]] }] }, RelocationTest { file: "testdata/go-relocation-test-gcc531-s390x.obj", entries: [RelocationTestEntry { entry: &dwarf::Entry {
    offset: 0xb,
    tag: dwarf::TAG_COMPILE_UNIT,
    children: true,
    field: [
        dwarf::Field { attr: dwarf::ATTR_PRODUCER, val: "GNU C11 5.3.1 20160316 -march=zEC12 -m64 -mzarch -g -fstack-protector-strong", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LANGUAGE, val: 12 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_NAME, val: "hello.c", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_COMP_DIR, val: "/tmp", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LOWPC, val: 0x0 as uint64, class: dwarf::CLASS_ADDRESS },
        dwarf::Field { attr: dwarf::ATTR_HIGHPC, val: 0x3a as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_STMT_LIST, val: 0 as int64, class: dwarf::CLASS_LINE_PTR }
    ],
}, pc_ranges: [[0x0, 0x3a]] }] }, RelocationTest { file: "testdata/go-relocation-test-gcc620-sparc64.obj", entries: [RelocationTestEntry { entry: &dwarf::Entry {
    offset: 0xb,
    tag: dwarf::TAG_COMPILE_UNIT,
    children: true,
    field: [
        dwarf::Field { attr: dwarf::ATTR_PRODUCER, val: "GNU C11 6.2.0 20160914 -mcpu=v9 -g -fstack-protector-strong", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LANGUAGE, val: 12 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_NAME, val: "hello.c", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_COMP_DIR, val: "/tmp", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LOWPC, val: 0x0 as uint64, class: dwarf::CLASS_ADDRESS },
        dwarf::Field { attr: dwarf::ATTR_HIGHPC, val: 0x2c as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_STMT_LIST, val: 0 as int64, class: dwarf::CLASS_LINE_PTR }
    ],
}, pc_ranges: [[0x0, 0x2c]] }] }, RelocationTest { file: "testdata/go-relocation-test-gcc492-mipsle.obj", entries: [RelocationTestEntry { entry: &dwarf::Entry {
    offset: 0xb,
    tag: dwarf::TAG_COMPILE_UNIT,
    children: true,
    field: [
        dwarf::Field { attr: dwarf::ATTR_PRODUCER, val: "GNU C 4.9.2 -mel -march=mips2 -mtune=mips32 -mllsc -mno-shared -mabi=32 -g", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LANGUAGE, val: 1 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_NAME, val: "hello.c", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_COMP_DIR, val: "/tmp", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LOWPC, val: 0x0 as uint64, class: dwarf::CLASS_ADDRESS },
        dwarf::Field { attr: dwarf::ATTR_HIGHPC, val: 0x58 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_STMT_LIST, val: 0 as int64, class: dwarf::CLASS_LINE_PTR }
    ],
}, pc_ranges: [[0x0, 0x58]] }] }, RelocationTest { file: "testdata/go-relocation-test-gcc540-mips.obj", entries: [RelocationTestEntry { entry: &dwarf::Entry {
    offset: 0xb,
    tag: dwarf::TAG_COMPILE_UNIT,
    children: true,
    field: [
        dwarf::Field { attr: dwarf::ATTR_PRODUCER, val: "GNU C11 5.4.0 20160609 -meb -mips32 -mtune=mips32r2 -mfpxx -mllsc -mno-shared -mabi=32 -g -gdwarf-2", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LANGUAGE, val: 12 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_NAME, val: "hello.c", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_COMP_DIR, val: "/tmp", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LOWPC, val: 0x0 as uint64, class: dwarf::CLASS_ADDRESS },
        dwarf::Field { attr: dwarf::ATTR_HIGHPC, val: 0x5c as uint64, class: dwarf::CLASS_ADDRESS },
        dwarf::Field { attr: dwarf::ATTR_STMT_LIST, val: 0 as int64, class: dwarf::CLASS_LINE_PTR }
    ],
}, pc_ranges: [[0x0, 0x5c]] }] }, RelocationTest { file: "testdata/go-relocation-test-gcc493-mips64le.obj", entries: [RelocationTestEntry { entry: &dwarf::Entry {
    offset: 0xb,
    tag: dwarf::TAG_COMPILE_UNIT,
    children: true,
    field: [
        dwarf::Field { attr: dwarf::ATTR_PRODUCER, val: "GNU C 4.9.3 -mel -mabi=64 -mllsc -mno-shared -g -fstack-protector-strong", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LANGUAGE, val: 1 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_NAME, val: "hello.c", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_COMP_DIR, val: "/tmp", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LOWPC, val: 0x0 as uint64, class: dwarf::CLASS_ADDRESS },
        dwarf::Field { attr: dwarf::ATTR_HIGHPC, val: 0x64 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_STMT_LIST, val: 0 as int64, class: dwarf::CLASS_LINE_PTR }
    ],
}, pc_ranges: [[0x0, 0x64]] }] }, RelocationTest { file: "testdata/go-relocation-test-gcc720-riscv64.obj", entries: [RelocationTestEntry { entry: &dwarf::Entry {
    offset: 0xb,
    tag: dwarf::TAG_COMPILE_UNIT,
    children: true,
    field: [
        dwarf::Field { attr: dwarf::ATTR_PRODUCER, val: "GNU C11 7.2.0 -march=rv64imafdc -mabi=lp64d -g -gdwarf-2", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LANGUAGE, val: 12 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_NAME, val: "hello.c", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_COMP_DIR, val: "/tmp", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LOWPC, val: 0x0 as uint64, class: dwarf::CLASS_ADDRESS },
        dwarf::Field { attr: dwarf::ATTR_HIGHPC, val: 0x2c as uint64, class: dwarf::CLASS_ADDRESS },
        dwarf::Field { attr: dwarf::ATTR_STMT_LIST, val: 0 as int64, class: dwarf::CLASS_LINE_PTR }
    ],
}, pc_ranges: [[0x0, 0x2c]] }] }, RelocationTest { file: "testdata/go-relocation-test-clang-x86.obj", entries: [RelocationTestEntry { entry: &dwarf::Entry {
    offset: 0xb,
    tag: dwarf::TAG_COMPILE_UNIT,
    children: true,
    field: [
        dwarf::Field { attr: dwarf::ATTR_PRODUCER, val: "clang version google3-trunk (trunk r209387)", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LANGUAGE, val: 12 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_NAME, val: "go-relocation-test-clang.c", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_STMT_LIST, val: 0 as int64, class: dwarf::CLASS_LINE_PTR },
        dwarf::Field { attr: dwarf::ATTR_COMP_DIR, val: "/tmp", class: dwarf::CLASS_STRING }
    ],
} }] }, RelocationTest { file: "testdata/gcc-amd64-openbsd-debug-with-rela.obj", entries: [RelocationTestEntry { entry_number: 203, entry: &dwarf::Entry {
    offset: 0xc62,
    tag: dwarf::TAG_MEMBER,
    children: false,
    field: [
        dwarf::Field { attr: dwarf::ATTR_NAME, val: "it_interval", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_DECL_FILE, val: 7 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_DECL_LINE, val: 236 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_TYPE, val: 0xb7f as dwarf::Offset, class: dwarf::CLASS_REFERENCE },
        dwarf::Field { attr: dwarf::ATTR_DATA_MEMBER_LOC, val: [0x23, 0x0], class: dwarf::CLASS_EXPR_LOC }
    ],
} }, RelocationTestEntry { entry_number: 204, entry: &dwarf::Entry {
    offset: 0xc70,
    tag: dwarf::TAG_MEMBER,
    children: false,
    field: [
        dwarf::Field { attr: dwarf::ATTR_NAME, val: "it_value", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_DECL_FILE, val: 7 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_DECL_LINE, val: 237 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_TYPE, val: 0xb7f as dwarf::Offset, class: dwarf::CLASS_REFERENCE },
        dwarf::Field { attr: dwarf::ATTR_DATA_MEMBER_LOC, val: [0x23, 0x10], class: dwarf::CLASS_EXPR_LOC }
    ],
} }] }, RelocationTest { file: "testdata/go-relocation-test-gcc930-ranges-no-rela-x86-64", entries: [RelocationTestEntry { entry: &dwarf::Entry {
    offset: 0xb,
    tag: dwarf::TAG_COMPILE_UNIT,
    children: true,
    field: [
        dwarf::Field { attr: dwarf::ATTR_PRODUCER, val: "GNU C17 9.3.0 -mtune=generic -march=x86-64 -g -fno-asynchronous-unwind-tables", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LANGUAGE, val: 12 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_NAME, val: "multiple-code-sections.c", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_COMP_DIR, val: "/tmp", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_RANGES, val: 0 as int64, class: dwarf::CLASS_RANGE_LIST_PTR },
        dwarf::Field { attr: dwarf::ATTR_LOWPC, val: 0 as uint64, class: dwarf::CLASS_ADDRESS },
        dwarf::Field { attr: dwarf::ATTR_STMT_LIST, val: 0 as int64, class: dwarf::CLASS_LINE_PTR }
    ],
}, pc_ranges: [[0x765, 0x777], [0x7e1, 0x7ec]] }] }, RelocationTest { file: "testdata/go-relocation-test-gcc930-ranges-with-rela-x86-64", entries: [RelocationTestEntry { entry: &dwarf::Entry {
    offset: 0xb,
    tag: dwarf::TAG_COMPILE_UNIT,
    children: true,
    field: [
        dwarf::Field { attr: dwarf::ATTR_PRODUCER, val: "GNU C17 9.3.0 -mtune=generic -march=x86-64 -g -fno-asynchronous-unwind-tables", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LANGUAGE, val: 12 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_NAME, val: "multiple-code-sections.c", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_COMP_DIR, val: "/tmp", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_RANGES, val: 0 as int64, class: dwarf::CLASS_RANGE_LIST_PTR },
        dwarf::Field { attr: dwarf::ATTR_LOWPC, val: 0 as uint64, class: dwarf::CLASS_ADDRESS },
        dwarf::Field { attr: dwarf::ATTR_STMT_LIST, val: 0 as int64, class: dwarf::CLASS_LINE_PTR }
    ],
}, pc_ranges: [[0x765, 0x777], [0x7e1, 0x7ec]] }] }, RelocationTest { file: "testdata/go-relocation-test-gcc133-ppc.obj", entries: [RelocationTestEntry { entry: &dwarf::Entry {
    offset: 0xc,
    tag: dwarf::TAG_COMPILE_UNIT,
    children: true,
    field: [
        dwarf::Field { attr: dwarf::ATTR_PRODUCER, val: "GNU C17 13.3.0 -msecure-plt -g2 -fstack-protector-strong", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LANGUAGE, val: 29 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_NAME, val: "hello.c", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_COMP_DIR, val: "/home/exedev", class: dwarf::CLASS_STRING },
        dwarf::Field { attr: dwarf::ATTR_LOWPC, val: 0x0 as uint64, class: dwarf::CLASS_ADDRESS },
        dwarf::Field { attr: dwarf::ATTR_HIGHPC, val: 68 as int64, class: dwarf::CLASS_CONSTANT },
        dwarf::Field { attr: dwarf::ATTR_STMT_LIST, val: 0 as int64, class: dwarf::CLASS_LINE_PTR }
    ],
}, pc_ranges: [[0, 0x44]] }] }]

export function test_dwarf_relocations(mutable t: &testing::T) {
    for test in relocation_tests {
        t.run(test.file, function(mutable t: &testing::T) {
            t.parallel()
            let (mutable f, mutable err) = open(test.file)
            if err != nil {
                t.common.fatal(err)
            }
            let mutable dwarf: &dwarf::Data = nil
            (dwarf, err) = f.dwarf()
            if err != nil {
                t.common.fatal(err)
            }
            let mutable reader = dwarf.reader()
            let mutable idx = 0
            for test_entry in test.entries {
                if test_entry.entry_number < idx {
                    t.common.fatalf("internal test error: %d < %d", test_entry.entry_number, idx)
                }
                while idx < test_entry.entry_number {
                    let (entry, err) = reader.next()
                    if entry == nil or err != nil {
                        t.common.fatalf("Failed to skip to entry %d: %v", test_entry.entry_number, err)
                    }
                    idx += 1
                }
                let (entry, mutable err) = reader.next()
                idx += 1
                if err != nil {
                    t.common.fatal(err)
                }
                if not reflect::deep_equal(test_entry.entry, entry) {
                    t.common.errorf("entry %d mismatch: got:%#v want:%#v", test_entry.entry_number, entry, test_entry.entry)
                }
                let mutable pc_ranges: [[uint64; 2]] = nil
                (pc_ranges, err) = dwarf.ranges(entry)
                if err != nil {
                    t.common.fatal(err)
                }
                if not reflect::deep_equal(test_entry.pc_ranges, pc_ranges) {
                    t.common.errorf("entry %d: PC range mismatch: got:%#v want:%#v", test_entry.entry_number, pc_ranges, test_entry.pc_ranges)
                }
            }
        })
    }
}

export function test_compressed_dwarf(mutable t: &testing::T) {
    let (mutable f, mutable err) = open("testdata/zdebug-test-gcc484-x86-64.obj")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable dwarf: &dwarf::Data = nil
    (dwarf, err) = f.dwarf()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable reader = dwarf.reader()
    let mutable n = 0
    loop {
        let (entry, err) = reader.next()
        if err != nil {
            t.common.fatal(err)
        }
        if entry == nil {
            break
        }
        n += 1
    }
    if n != 18 {
        t.common.fatalf("want %d DWARF entries, got %d", 18, n)
    }
}

export function test_compressed_section(mutable t: &testing::T) {
    let (mutable f, mutable err) = open("testdata/compressed-64.obj")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable sec = f.section(".debug_info")
    let want_data: [byte] = [
        182, 0, 0, 0, 4, 0, 0, 0, 0, 0, 8, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 27, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, 8, 7, 0, 0, 0, 0, 2, 1, 8, 0, 0, 0, 0, 2,
        2, 7, 0, 0, 0, 0, 2, 4, 7, 0, 0, 0, 0, 2, 1, 6, 0, 0, 0, 0, 2, 2, 5, 0, 0, 0, 0, 3, 4, 5,
        105, 110, 116, 0, 2, 8, 5, 0, 0, 0, 0, 2, 8, 7, 0, 0, 0, 0, 4, 8, 114, 0, 0, 0, 2, 1, 6, 0,
        0, 0, 0, 5, 0, 0, 0, 0, 1, 4, 0, 0, 0, 0, 0, 0, 0, 0, 27, 0, 0, 0, 0, 0, 0, 0, 1, 156, 179,
        0, 0, 0, 6, 0, 0, 0, 0, 1, 4, 87, 0, 0, 0, 2, 145, 108, 6, 0, 0, 0, 0, 1, 4, 179, 0, 0, 0,
        2, 145, 96, 0, 4, 8, 108, 0, 0, 0, 0
    ]
    let mutable b: [byte] = nil
    (b, err) = sec.data()
    if err != nil {
        t.common.fatal(err)
    }
    if not bytes::equal(want_data, b) {
        t.common.fatalf("want data %x, got %x", want_data, b)
    }
    let buf = ([byte])::with_length(b.length())
    let mutable have = ([boolean])::with_length(b.length())
    let mutable count = 0
    let sf = sec.open()
    {
        let (got, err) = sf.seek(0, io::SEEK_END)
        if got != b.length() as int64 or err != nil {
            t.common.fatalf("want seek end %d, got %d error %v", b.length(), got, err)
        }
    }
    {
        let (n, err) = sf.read(buf)
        if n != 0 or err != io::eof {
            t.common.fatalf("want EOF with 0 bytes, got %v with %d bytes", err, n)
        }
    }
    let mutable pos = buf.length() as int64
    while count < buf.length() {
        let whence = rand::intn(3)
        let target = rand::int63n(buf.length() as int64)
        let mutable offset: int64 = 0
        when whence is {
            io::SEEK_START => {
                offset = target
            }
            io::SEEK_CURRENT => {
                offset = target - pos
            }
            io::SEEK_END => {
                offset = target - (buf.length() as int64)
            }
        }
        (pos, err) = sf.seek(offset, whence)
        if err != nil {
            t.common.fatal(err)
        }
        if pos != target {
            t.common.fatalf("want position %d, got %d", target, pos)
        }
        let mutable end = pos + 16
        if end > buf.length() as int64 {
            end = buf.length() as int64
        }
        let (n, err) = io::read_full(sf, buf[pos..<end])
        if err != nil {
            t.common.fatal(err)
        }
        {
            let mutable i = 0
            while i < n {
                if not have[pos] {
                    have[pos] = true
                    count += 1
                }
                pos += 1
                i += 1
            }
        }
    }
    if not bytes::equal(want_data, buf) {
        t.common.fatalf("want data %x, got %x", want_data, buf)
    }
}

export function test_no_section_overlaps(mutable t: &testing::T) {
    when runtime::GOOS is {
        "aix" | "android" | "darwin" | "ios" | "js" | "plan9" | "windows" | "wasip1" => {
            t.common.skipf("cmd/link doesn't produce ELF binaries on %s", runtime::GOOS)
        }
    }
    _ = net::resolve_ip_addr
    let (f, err) = open(os::args[0])
    if err != nil {
        t.common.error(err)
        return
    }
    for (i, si) in f.sections {
        let sih = si.section_header
        if sih.type == SHT_NOBITS {
            continue
        }
        for (j, sj) in f.sections {
            let sjh = sj.section_header
            if i == j or sjh.type == SHT_NOBITS or (sih.offset == sjh.offset and sih.file_size == 0) {
                continue
            }
            if sih.offset >= sjh.offset and sih.offset < sjh.offset + sjh.file_size {
                t.common.errorf("ld produced ELF with section offset %s within %s: 0x%x <= 0x%x..0x%x < 0x%x", sih.name, sjh.name, sjh.offset, sih.offset, sih.offset + sih.file_size, sjh.offset + sjh.file_size)
            }
        }
        if sih.flags & SHF_ALLOC == 0 {
            continue
        }
        for (j, sj) in f.sections {
            let sjh = sj.section_header
            if i == j or sjh.flags & SHF_ALLOC == 0 or sjh.type == SHT_NOBITS or (sih.addr == sjh.addr and sih.size == 0) {
                continue
            }
            if sih.addr >= sjh.addr and sih.addr < sjh.addr + sjh.size {
                t.common.errorf("ld produced ELF with section address %s within %s: 0x%x <= 0x%x..0x%x < 0x%x", sih.name, sjh.name, sjh.addr, sih.addr, sih.addr + sih.size, sjh.addr + sjh.size)
            }
        }
    }
}

export function test_nobits_section(mutable t: &testing::T) {
    const TESTDATA = "testdata/gcc-amd64-linux-exec"
    let (mutable f, mutable err) = open(TESTDATA)
    if err != nil {
        t.common.fatalf("could not read %s: %v", TESTDATA, err)
    }
    defer f.close()
    let want_error = "unexpected read from SHT_NOBITS section"
    let mutable bss = f.section(".bss")
    (_, err) = bss.data()
    if err == nil or err.error() != want_error {
        t.common.fatalf("bss.Data() got error %q, want error %q", err, want_error)
    }
    let r = bss.open()
    let p = ([byte])::with_length(1)
    (_, err) = r.read(p)
    if err == nil or err.error() != want_error {
        t.common.fatalf("r.Read(p) got error %q, want error %q", err, want_error)
    }
}

// test_large_number_of_sections tests the case that a file has greater than or
// equal to 65280 (0xff00) sections.
export function test_large_number_of_sections(mutable t: &testing::T) {
    let mutable buf = bytes::Buffer {}
    {
        buf.grow(0x55AF1C)
        let h = Header32 {
            ident: [0x7F, 'E', 'L', 'F', 0x01, 0x01, 0x01],
            type: 1,
            machine: 3,
            version: 1,
            shoff: 0x2DD44C,
            ehsize: 0x34,
            shentsize: 0x28,
            shnum: 0,
            shstrndx: 0xFFFF,
        }
        binary::write(&buf, binary::little_endian, h)
        buf.write(bytes::repeat([0], 0x13ED1C - binary::size(h)))
        buf.write(bytes::repeat([0], 0x03FC28 - 12 * 4))
        {
            let mutable i = 0
            while i < 12 {
                binary::write(&buf, binary::little_endian, (0xFF00 | i) as uint32)
                i += 1
            }
        }
        buf.write([0])
        buf.write("y.c\x00" as [byte])
        {
            let mutable i = 1
            while i <= 65288 {
                let name = fmt::sprintf("var_%04x", i)
                buf.write(name as [byte])
                buf.write([0])
                i += 1
            }
        }
        buf.write([0])
        buf.write(".symtab\x00" as [byte])
        buf.write(".strtab\x00" as [byte])
        buf.write(".shstrtab\x00" as [byte])
        buf.write(".text\x00" as [byte])
        buf.write(".data\x00" as [byte])
        buf.write(".bss\x00" as [byte])
        {
            let mutable i = 1
            while i <= 65288 {
                let name = fmt::sprintf("section_%04x", i)
                buf.write(name as [byte])
                buf.write([0])
                i += 1
            }
        }
        buf.write(".comment\x00" as [byte])
        buf.write(".note.GNU-stack\x00" as [byte])
        buf.write(".symtab_shndx\x00" as [byte])
        binary::write(&buf, binary::little_endian, Section32 { name: 0, size: 0xFF12, link: 0xFF11 })
        binary::write(&buf, binary::little_endian, Section32 {
            name: 0x1B,
            type: SHT_PROGBITS as uint32,
            flags: (SHF_ALLOC | SHF_EXECINSTR) as uint32,
            off: 0x34,
            addralign: 0x01,
        })
        binary::write(&buf, binary::little_endian, Section32 {
            name: 0x21,
            type: SHT_PROGBITS as uint32,
            flags: (SHF_WRITE | SHF_ALLOC) as uint32,
            off: 0x34,
            addralign: 0x01,
        })
        binary::write(&buf, binary::little_endian, Section32 {
            name: 0x27,
            type: SHT_NOBITS as uint32,
            flags: (SHF_WRITE | SHF_ALLOC) as uint32,
            off: 0x34,
            addralign: 0x01,
        })
        {
            let mutable i = 0
            while i < 65288 {
                let s = Section32 {
                    name: (0x2C + i * 13) as uint32,
                    type: SHT_PROGBITS as uint32,
                    flags: (SHF_WRITE | SHF_ALLOC) as uint32,
                    off: (0x34 + i * 4) as uint32,
                    size: 0x04,
                    addralign: 0x04,
                }
                binary::write(&buf, binary::little_endian, s)
                i += 1
            }
        }
        binary::write(&buf, binary::little_endian, Section32 {
            name: 0x0CF394,
            type: SHT_PROGBITS as uint32,
            flags: (SHF_MERGE | SHF_STRINGS) as uint32,
            off: 0x03FC54,
            size: 0x27,
            addralign: 0x01,
            entsize: 0x01,
        })
        binary::write(&buf, binary::little_endian, Section32 { name: 0x0CF39D, type: SHT_PROGBITS as uint32, off: 0x03FC7B, addralign: 0x01 })
        binary::write(&buf, binary::little_endian, Section32 {
            name: 0x01,
            type: SHT_SYMTAB as uint32,
            off: 0x03FC7C,
            size: 0x0FF0A0,
            link: 0xFF10,
            info: 0x02,
            addralign: 0x04,
            entsize: 0x10,
        })
        binary::write(&buf, binary::little_endian, Section32 {
            name: 0x0CF3AD,
            type: SHT_SYMTAB_SHNDX as uint32,
            off: 0x13ED1C,
            size: 0x03FC28,
            link: 0xFF0E,
            addralign: 0x04,
            entsize: 0x04,
        })
        binary::write(&buf, binary::little_endian, Section32 { name: 0x09, type: SHT_STRTAB as uint32, off: 0x17E944, size: 0x08F74D, addralign: 0x01 })
        binary::write(&buf, binary::little_endian, Section32 { name: 0x11, type: SHT_STRTAB as uint32, off: 0x20E091, size: 0x0CF3BB, addralign: 0x01 })
    }
    let data = buf.bytes()
    let (mutable f, err) = new_file(bytes::new_reader(data))
    if err != nil {
        t.common.errorf("cannot create file from data: %v", err)
    }
    defer f.close()
    let want_file_header = FileHeader {
        class: ELFCLASS32,
        data: ELFDATA2_LSB,
        version: EV_CURRENT,
        osabi: ELFOSABI_NONE,
        byte_order: binary::little_endian,
        type: ET_REL,
        machine: EM_386,
    }
    if f.file_header != want_file_header {
        t.common.errorf("\nhave %#v\nwant %#v\n", f.file_header, want_file_header)
    }
    let want_section_num = 65298
    if f.sections.length() != want_section_num {
        t.common.errorf("len(Sections) = %d, want %d", f.sections.length(), want_section_num)
    }
    let want_section_header = SectionHeader {
        name: "section_0007",
        type: SHT_PROGBITS,
        flags: SHF_WRITE + SHF_ALLOC,
        offset: 0x4c,
        size: 0x4,
        addralign: 0x4,
        file_size: 0x4,
    }
    if f.sections[10].section_header != want_section_header {
        t.common.errorf("\nhave %#v\nwant %#v\n", f.sections[10].section_header, want_section_header)
    }
}

export function test_issue10996(mutable t: &testing::T) {
    let data = ("\u007fELF\x02\x01\x010000000000000" + "\x010000000000000000000" + "\x00\x00\x00\x00\x00\x00\x00\x0000000000\x00\x00\x00\x00" + "0000") as [byte]
    let (_, err) = new_file(bytes::new_reader(data))
    if err == nil {
        t.common.fatalf("opening invalid ELF file unexpectedly succeeded")
    }
}

export function test_dyn_value(mutable t: &testing::T) {
    const TESTDATA = "testdata/gcc-amd64-linux-exec"
    let (mutable f, mutable err) = open(TESTDATA)
    if err != nil {
        t.common.fatalf("could not read %s: %v", TESTDATA, err)
    }
    defer f.close()
    let mutable vals: [uint64] = nil
    (vals, err) = f.dyn_value(DT_VERNEEDNUM)
    if err != nil {
        t.common.fatalf("DynValue(DT_VERNEEDNUM): got unexpected error %v", err)
    }
    if vals.length() != 1 or vals[0] != 1 {
        t.common.errorf("DynValue(DT_VERNEEDNUM): got %v, want [1]", vals)
    }
}

export function test_issue59208(mutable t: &testing::T) {
    // corrupted dwarf data should raise invalid dwarf data instead of invalid zlib
    const ORIG = "testdata/compressed-64.obj"
    let (mutable f, mutable err) = open(ORIG)
    if err != nil {
        t.common.fatal(err)
    }
    let sec = f.section(".debug_info")
    let mutable data: [byte] = nil
    (data, err) = os::read_file(ORIG)
    if err != nil {
        t.common.fatal(err)
    }
    let dn = ([byte])::with_length(data.length())
    let zoffset = sec.section_header.offset + (sec.compression_offset as uint64)
    dn.copy_from(data[..<zoffset])
    dn[zoffset..].copy_from([
        0x78, 0x9c, 0x5c, 0x4d, 0xb9, 0xd, 0x80, 0x30, 0xc, 0x3c, 0x7, 0x27, 0xdc, 0xe, 0xc, 0x46,
        0x4b, 0x8b, 0x14, 0x51, 0x20, 0x16, 0xa1, 0x67, 0x8b, 0x2c, 0x88, 0xec, 0x44, 0xc2, 0xe2,
        0x8a, 0xdc, 0x1b, 0x59, 0x0, 0x28, 0xc, 0x34, 0x9, 0x7f, 0x22, 0x96, 0xa0, 0x13, 0x67,
        0x27, 0xa1, 0x53, 0xea, 0x4e, 0x47, 0x58, 0x7a, 0x98, 0x8d, 0x26, 0xcd, 0xfb, 0x71, 0x21,
        0x31, 0x87, 0x7f, 0xca, 0xf3, 0x1b, 0x7a, 0x21, 0xfa, 0x3f, 0x23, 0x4f, 0x3, 0x50, 0x7a,
        0xb9, 0xda, 0xfc, 0xae, 0xc3, 0x35, 0x77, 0x1b, 0x94, 0xd5, 0x82, 0x37, 0x0, 0x0, 0xff,
        0xff, 0x65, 0xfb, 0x7, 0x6e
    ])
    dn[sec.section_header.offset + sec.section_header.file_size..].copy_from(data[sec.section_header.offset + sec.section_header.file_size..])
    let mutable nf: &File = nil
    (nf, err) = new_file(bytes::new_reader(dn))
    if err != nil {
        t.common.error(err)
    }
    const WANT = "decoding dwarf section info"
    (_, err) = nf.dwarf()
    if err == nil or not strings::contains(err.error(), WANT) {
        t.common.errorf("DWARF = %v; want %q", err, WANT)
    }
}

export function benchmark_symbols64(mutable b: &testing::B) {
    const TESTDATA = "testdata/gcc-amd64-linux-exec"
    let (mutable f, err) = open(TESTDATA)
    if err != nil {
        b.common.fatalf("could not read %s: %v", TESTDATA, err)
    }
    defer f.close()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            let (symbols, err) = f.symbols()
            if err != nil {
                b.common.fatalf("Symbols(): got unexpected error %v", err)
            }
            if symbols.length() != 73 {
                b.common.errorf("\nhave %d symbols\nwant %d symbols\n", symbols.length(), 73)
            }
            i += 1
        }
    }
}

export function benchmark_symbols32(mutable b: &testing::B) {
    const TESTDATA = "testdata/gcc-386-freebsd-exec"
    let (mutable f, err) = open(TESTDATA)
    if err != nil {
        b.common.fatalf("could not read %s: %v", TESTDATA, err)
    }
    defer f.close()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            let (symbols, err) = f.symbols()
            if err != nil {
                b.common.fatalf("Symbols(): got unexpected error %v", err)
            }
            if symbols.length() != 74 {
                b.common.errorf("\nhave %d symbols\nwant %d symbols\n", symbols.length(), 74)
            }
            i += 1
        }
    }
}

export function test_open_empty_file(mutable t: &testing::T) {
    let name = filepath::join(t.common.temp_dir(), "empty")
    {
        let err = os::write_file(name, nil, 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let (_, err) = open(name)
    if err == nil {
        t.common.fatal("Open on empty file: got nil error, want non-nil")
    }
    let mutable format_err: &FormatError = nil
    if not errors::as(err, &format_err) {
        t.common.errorf("Open on empty file: got %T (%v), want *FormatError", err, err)
    }
}

export function test_new_file_short_reader(mutable t: &testing::T) {
    let tests: [struct { name: string, data: [byte] }] = [struct { name: string, data: [byte] } { name: "empty", data: [] }, struct { name: string, data: [byte] } { name: "one byte", data: [0x7f] }, struct { name: string, data: [byte] } { name: "four bytes", data: [0x7f, 'E', 'L', 'F'] }, struct { name: string, data: [byte] } { name: "fifteen bytes", data: ([byte])::with_length(15) }]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let (_, err) = new_file(bytes::new_reader(tt.data))
            if err == nil {
                t.common.fatal("NewFile with short data: got nil error, want non-nil")
            }
            let mutable format_err: &FormatError = nil
            if not errors::as(err, &format_err) {
                t.common.errorf("NewFile with short data: got %T (%v), want *FormatError", err, err)
            }
        })
    }
}

export function test_large_number_of_segments(mutable t: &testing::T) {
    when runtime::GOOS is {
        "dragonfly" | "freebsd" | "linux" | "netbsd" | "openbsd" | "solaris" => {
        }
        _ => {
            t.common.skipf("ELF binaries not generated on %s", runtime::GOOS)
        }
    }
    if testing::short() {
        t.common.skip("skipping slow test in short mode")
    }
    t.parallel()
    let temp_dir = t.common.temp_dir()
    let script_file = filepath::join(temp_dir, "script")
    let (mutable f, mutable err) = os::create(script_file)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable b = bufio::new_writer(f)
    // These script segments work for GNU ld.
    const SCRIPT_START = "\nPHDRS {\n\theaders PT_PHDR PHDRS;\n\ttext PT_LOAD FILEHDR PHDRS;\n\tdynamic PT_DYNAMIC;\n"
    const SCRIPT_END = "\n}\nSECTIONS {\n\t.sec1 : { *(.sec1) } :hdr1\n}\n"
    fmt::fprintf(b, SCRIPT_START)
    const PHDR_COUNT = 70000
    for i in 0..<PHDR_COUNT {
        fmt::fprintf(b, "\thdr%d PT_LOAD;", i)
    }
    fmt::fprintf(b, SCRIPT_END)
    {
        let err = b.flush()
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = f.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    const C_CODE = "\nint main(int argc, char **argv) { return 0; }\n"
    let c_file = filepath::join(temp_dir, "x.c")
    {
        let err = os::write_file(c_file, C_CODE as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable cc = os::getenv("CC")
    if cc == "" {
        cc = "gcc"
    }
    let o_file = filepath::join(temp_dir, "x.exe")
    let mutable out: [byte] = nil
    (out, err) = exec::command(cc, "-o", o_file, "-T", script_file, c_file).combined_output()
    if out.length() > 0 {
        t.common.logf("%s", out)
    }
    if err != nil {
        t.common.skipf("skipping test because generating test case failed: %v", err)
    }
    let mutable ef: &File = nil
    (ef, err) = open(o_file)
    if err != nil {
        t.common.fatalf("failed to open test file: %v", err)
    }
    let got = ef.progs.length()
    if got < PHDR_COUNT {
        t.common.errorf("got %d program headers, expected at least %d", got, PHDR_COUNT)
    }
    t.common.logf("output file has %d segments", got)
}
