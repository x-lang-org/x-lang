// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/buildid/note.go
module buildid

import bytes
import debug.elf
import debug.macho
import encoding.binary
import fmt
import io
import io.fs
import os

function read_aligned4(r: io::Reader, sz: int32) -> ([byte], Error) {
    let full = (sz + 3) & ~3
    let mutable data = ([byte])::with_length(full)
    let (_, err) = io::read_full(r, data)
    if err != nil {
        return (nil, err)
    }
    data = data[..<sz]
    return (data, nil)
}

export function read_elf_note(filename: string, name: string, typ: int32) -> ([byte], Error) {
    let (mutable f, mutable err) = elf::open(filename)
    if err != nil {
        return (nil, err)
    }
    defer f.close()
    for sect in f.sections {
        if sect.section_header.type != elf::SHT_NOTE {
            continue
        }
        let r = sect.open()
        loop {
            let mutable namesize: int32 = 0
            let mutable descsize: int32 = 0
            let mutable note_type: int32 = 0
            err = binary::read(r, f.file_header.byte_order, &namesize)
            if err != nil {
                if err == io::eof {
                    break
                }
                return (nil, fmt::errorf("read namesize failed: %v", err))
            }
            err = binary::read(r, f.file_header.byte_order, &descsize)
            if err != nil {
                return (nil, fmt::errorf("read descsize failed: %v", err))
            }
            err = binary::read(r, f.file_header.byte_order, &note_type)
            if err != nil {
                return (nil, fmt::errorf("read type failed: %v", err))
            }
            let (note_name, mutable err) = read_aligned4(r, namesize)
            if err != nil {
                return (nil, fmt::errorf("read name failed: %v", err))
            }
            let mutable desc: [byte] = nil
            (desc, err) = read_aligned4(r, descsize)
            if err != nil {
                return (nil, fmt::errorf("read desc failed: %v", err))
            }
            if name == note_name as string and typ == note_type {
                return (desc, nil)
            }
        }
    }
    return (nil, nil)
}

let elf_go_note = "Go\x00\x00" as [byte]

let elf_gnu_note = "GNU\x00" as [byte]

// The Go build ID is stored in a note described by an ELF PT_NOTE prog
// header. The caller has already opened filename, to get f, and read
// at least 4 kB out, in data.
function read_elf(name: string, mutable f: &os::File, mutable data: [byte]) -> (string, Error) {
    let mutable err: Error = nil
    when data[elf::EI_CLASS] as elf::Class is {
        elf::ELFCLASS32 => {
            (data[32], data[33], data[34], data[35]) = (0, 0, 0, 0)
            data[48] = 0
            data[49] = 0
        }
        elf::ELFCLASS64 => {
            (data[40], data[41], data[42], data[43]) = (0, 0, 0, 0)
            (data[44], data[45], data[46], data[47]) = (0, 0, 0, 0)
            data[60] = 0
            data[61] = 0
        }
    }
    const ELF_GO_BUILD_ID_TAG = 4
    const GNU_BUILD_ID_TAG = 3
    let mutable ef: &elf::File = nil
    (ef, err) = elf::new_file(bytes::new_reader(data))
    if err != nil {
        return ("", &fs::PathError { path: name, op: "parse", err: err })
    }
    let mutable gnu: string = ""
    for p in ef.progs {
        if p.prog_header.type != elf::PT_NOTE or p.prog_header.filesz < 16 {
            continue
        }
        let mutable note: [byte] = nil
        if p.prog_header.off + p.prog_header.filesz < data.length() as uint64 {
            note = data[p.prog_header.off..<p.prog_header.off + p.prog_header.filesz]
        } else {
            (_, err) = f.seek(p.prog_header.off as int64, io::SEEK_START)
            if err != nil {
                return ("", err)
            }
            note = ([byte])::with_length(p.prog_header.filesz)
            (_, err) = io::read_full(f, note)
            if err != nil {
                return ("", err)
            }
        }
        let mutable filesz = p.prog_header.filesz
        let mutable off = p.prog_header.off
        while filesz >= 16 {
            let mutable name_size = ef.file_header.byte_order.uint32(note)
            let mutable val_size = ef.file_header.byte_order.uint32(note[4..])
            let tag = ef.file_header.byte_order.uint32(note[8..])
            let nname = note[12..<16]
            if name_size == 4 and 16 + val_size <= note.length() as uint32 and tag == ELF_GO_BUILD_ID_TAG and bytes::equal(nname, elf_go_note) {
                return (note[16..<16 + val_size] as string, nil)
            }
            if name_size == 4 and 16 + val_size <= note.length() as uint32 and tag == GNU_BUILD_ID_TAG and bytes::equal(nname, elf_gnu_note) {
                gnu = note[16..<16 + val_size] as string
            }
            name_size = (name_size + 3) & ~(3 as uint32)
            val_size = (val_size + 3) & ~(3 as uint32)
            let mutable notesz = (12 + name_size + val_size) as uint64
            if filesz <= notesz {
                break
            }
            off += notesz
            let align = p.prog_header.align
            if align != 0 {
                let aligned_off = (off + align - 1) & ~(align - 1)
                notesz += aligned_off - off
                off = aligned_off
            }
            filesz -= notesz
            note = note[notesz..]
        }
    }
    if gnu != "" {
        return (gnu, nil)
    }
    return ("", nil)
}

// The Go build ID is stored at the beginning of the Mach-O __text segment.
// The caller has already opened filename, to get f, and read a few kB out, in data.
// Sadly, that's not guaranteed to hold the note, because there is an arbitrary amount
// of other junk placed in the file ahead of the main text.
function read_macho(name: string, mutable f: &os::File, data: [byte]) -> (string, Error) {
    let mutable err: Error = nil
    {
        let (b, err) = read_raw(name, data)
        if b != "" and err == nil {
            return (b, err)
        }
    }
    let mutable mf: &macho::File = nil
    (mf, err) = macho::new_file(f)
    if err != nil {
        return ("", &fs::PathError { path: name, op: "parse", err: err })
    }
    let sect = mf.section("__text")
    if sect == nil {
        return ("", &fs::PathError { path: name, op: "parse", err: fmt::errorf("cannot find __text section") })
    }
    let mutable n = sect.section_header.size
    if n > read_size as uint64 {
        n = read_size as uint64
    }
    let buf = ([byte])::with_length(n)
    {
        let (_, err) = f.read_at(buf, sect.section_header.offset as int64)
        if err != nil {
            return ("", err)
        }
    }
    return read_raw(name, buf)
}
