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
// Package elfexec provides utility routines to examine ELF binaries.

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/internal/elfexec/elfexec.go
module elfexec

import bufio
import debug.elf
import encoding.binary
import fmt
import io

const MAX_NOTE_SIZE = 1 << 20

const NOTE_TYPE_GNU_BUILD_ID = 3

// ElfNote is the payload of a Note Section in an ELF file.
struct ElfNote {
    export name: string,
    export desc: [byte],
    export type: uint32,
}

// parse_notes returns the notes from a SHT_NOTE section or PT_NOTE segment.
function parse_notes(reader: io::Reader, alignment: integer, order: binary::ByteOrder) -> ([ElfNote], Error) {
    let mutable r = bufio::new_reader(reader)
    let padding = function(size: integer) -> integer {
        return ((size + alignment - 1) & ~(alignment - 1)) - size
    }
    let mutable notes: [ElfNote] = nil
    loop {
        let note_header = ([byte])::with_length(12)
        {
            let (_, err) = io::read_full(r, note_header)
            if err == io::eof {
                break
            } else if err != nil {
                return (nil, err)
            }
        }
        let mutable namesz = order.uint32(note_header[0..<4])
        let descsz = order.uint32(note_header[4..<8])
        let typ = order.uint32(note_header[8..<12])
        if namesz as uint64 > MAX_NOTE_SIZE as uint64 {
            return (nil, fmt::errorf("note name too long (%d bytes)", namesz))
        }
        let mutable name: string = ""
        if namesz > 0 {
            let mutable err: Error = nil
            (name, err) = r.read_string('\x00')
            if err == io::eof {
                return (nil, fmt::errorf("missing note name (want %d bytes)", namesz))
            } else if err != nil {
                return (nil, err)
            }
            namesz = name.length() as uint32
            name = name[..<name.length() - 1]
        }
        {
            let mutable n = padding(note_header.length() + (namesz as integer))
            while n > 0 {
                {
                    let (_, err) = r.read_byte()
                    if err == io::eof {
                        return (nil, fmt::errorf("missing %d bytes of padding after note name", n))
                    } else if err != nil {
                        return (nil, err)
                    }
                }
                n -= 1
            }
        }
        if descsz as uint64 > MAX_NOTE_SIZE as uint64 {
            return (nil, fmt::errorf("note desc too long (%d bytes)", descsz))
        }
        let desc = ([byte])::with_length(descsz as integer)
        {
            let (_, err) = io::read_full(r, desc)
            if err == io::eof {
                return (nil, fmt::errorf("missing desc (want %d bytes)", desc.length()))
            } else if err != nil {
                return (nil, err)
            }
        }
        notes = notes.appending(ElfNote { name: name, desc: desc, type: typ })
        {
            let mutable n = padding(desc.length())
            while n > 0 {
                {
                    let (_, err) = r.read_byte()
                    if err == io::eof {
                        break
                    } else if err != nil {
                        return (nil, err)
                    }
                }
                n -= 1
            }
        }
    }
    return (notes, nil)
}

// get_build_id returns the GNU build-ID for an ELF binary.
// If no build-ID was found but the binary was read without error, it returns
// (nil, nil).
export function get_build_id(f: &elf::File) -> ([byte], Error) {
    let find_build_id = function(notes: [ElfNote]) -> ([byte], Error) {
        let mutable build_id: [byte] = nil
        for note in notes {
            if note.name == "GNU" and note.type == NOTE_TYPE_GNU_BUILD_ID {
                if build_id == nil {
                    build_id = note.desc
                } else {
                    return (nil, fmt::errorf("multiple build ids found, don't know which to use"))
                }
            }
        }
        return (build_id, nil)
    }
    for p in f.progs {
        if p.prog_header.type != elf::PT_NOTE {
            continue
        }
        let (notes, err) = parse_notes(p.open(), p.prog_header.align as integer, f.file_header.byte_order)
        if err != nil {
            return (nil, err)
        }
        {
            let (b, err) = find_build_id(notes)
            if b != nil or err != nil {
                return (b, err)
            }
        }
    }
    for s in f.sections {
        if s.section_header.type != elf::SHT_NOTE {
            continue
        }
        let (notes, err) = parse_notes(s.open(), s.section_header.addralign as integer, f.file_header.byte_order)
        if err != nil {
            return (nil, err)
        }
        {
            let (b, err) = find_build_id(notes)
            if b != nil or err != nil {
                return (b, err)
            }
        }
    }
    return (nil, nil)
}

// kernel_base calculates the base for kernel mappings, which usually require
// special handling. For kernel mappings, tools (like perf) use the address of
// the kernel relocation symbol (_text or _stext) as the mmap start. Additionally,
// for obfuscation, ChromeOS profiles have the kernel image remapped to the 0-th page.
function kernel_base(load_segment: &elf::ProgHeader, stext_offset: &uint64, start: uint64, limit: uint64, offset: uint64) -> (uint64, boolean) {
    // PAGE_OFFSET for PowerPC64, see arch/powerpc/Kconfig in the kernel sources.
    const PAGE_OFFSET_PPC64 = 0xc000000000000000
    const PAGE_SIZE = 4096
    if load_segment.vaddr == start - offset {
        return (offset, true)
    }
    if start == 0 and limit != 0 and stext_offset != nil {
        return (start - *stext_offset, true)
    }
    if start >= 0x8000000000000000 and limit > start and (offset == 0 or offset == PAGE_OFFSET_PPC64 or offset == start) {
        if stext_offset != nil and start % PAGE_SIZE == *stext_offset % PAGE_SIZE {
            return (start - *stext_offset, true)
        }
        return (start - load_segment.vaddr, true)
    }
    if start % PAGE_SIZE != 0 and stext_offset != nil and *stext_offset % PAGE_SIZE == start % PAGE_SIZE {
        return (start - *stext_offset, true)
    }
    return (0, false)
}

// get_base determines the base address to subtract from virtual
// address to get symbol table address. For an executable, the base
// is 0. Otherwise, it's a shared library, and the base is the
// address where the mapping starts. The kernel needs special handling.
export function get_base(fh: &elf::FileHeader, load_segment: &elf::ProgHeader, stext_offset: &uint64, start: uint64, limit: uint64, offset: uint64) -> (uint64, Error) {
    if start == 0 and offset == 0 and (limit == ~(0 as uint64) or limit == 0) {
        return (0, nil)
    }
    when fh.type is {
        elf::ET_EXEC => {
            if load_segment == nil {
                return (0, nil)
            }
            if stext_offset == nil and start > 0 and start < 0x8000000000000000 {
                return (start - offset + load_segment.off - load_segment.vaddr, nil)
            }
            {
                let (base, match) = kernel_base(load_segment, stext_offset, start, limit, offset)
                if match {
                    return (base, nil)
                }
            }
            if start == 0 and limit != 0 and stext_offset == nil {
                return (start - load_segment.vaddr, nil)
            }
            return (0, fmt::errorf("don't know how to handle EXEC segment: %v start=0x%x limit=0x%x offset=0x%x", *load_segment, start, limit, offset))
        }
        elf::ET_REL => {
            if offset != 0 {
                return (0, fmt::errorf("don't know how to handle mapping.Offset"))
            }
            return (start, nil)
        }
        elf::ET_DYN => {
            if load_segment == nil {
                return (start - offset, nil)
            }
            {
                let (base, match) = kernel_base(load_segment, stext_offset, start, limit, offset)
                if match {
                    return (base, nil)
                }
            }
            return (start - offset + load_segment.off - load_segment.vaddr, nil)
        }
    }
    return (0, fmt::errorf("don't know how to handle FileHeader.Type %v", fh.type))
}

// find_text_prog_header finds the program segment header containing the .text
// section or nil if the segment cannot be found.
export function find_text_prog_header(f: &elf::File) -> &elf::ProgHeader {
    for s in f.sections {
        if s.section_header.name == ".text" {
            for p in f.progs {
                if p.prog_header.type == elf::PT_LOAD and p.prog_header.flags & elf::PF_X != 0 and s.section_header.addr >= p.prog_header.vaddr and s.section_header.addr < p.prog_header.vaddr + p.prog_header.memsz {
                    return &p.prog_header
                }
            }
        }
    }
    return nil
}

// program_headers_for_mapping returns the program segment headers that overlap
// the runtime mapping with file offset mapOff and memory size mapSz. We skip
// over segments zero file size because their file offset values are unreliable.
// Even if overlapping, a segment is not selected if its aligned file offset is
// greater than the mapping file offset, or if the mapping includes the last
// page of the segment, but not the full segment and the mapping includes
// additional pages after the segment end.
// The function returns a slice of pointers to the headers in the input
// slice, which are valid only while phdrs is not modified or discarded.
export function program_headers_for_mapping(mutable phdrs: [elf::ProgHeader], map_off: uint64, map_sz: uint64) -> [&elf::ProgHeader] {
    // PAGE_SIZE defines the virtual memory page size used by the loader. This
    // value is dependent on the memory management unit of the CPU. The page
    // size is 4KB virtually on all the architectures that we care about, so we
    // define this metric as a constant. If we encounter architectures where
    // page size is not 4KB, we must try to guess the page size on the system
    // where the profile was collected, possibly using the architecture
    // specified in the ELF file header.
    const PAGE_SIZE = 4096
    let map_limit = map_off + map_sz
    let mutable headers: [&elf::ProgHeader] = nil
    for i in 0..<phdrs.length() {
        let p = &phdrs[i]
        if p.filesz == 0 {
            continue
        }
        let seg_limit = p.off + p.memsz
        if p.type == elf::PT_LOAD and map_off < seg_limit and p.off < map_limit {
            let mutable aligned_seg_offset = 0 as uint64
            if p.off > p.vaddr & (p.align - 1) {
                aligned_seg_offset = p.off - (p.vaddr & (p.align - 1))
            }
            if map_off < aligned_seg_offset {
                continue
            }
            if map_off > p.off and seg_limit < map_off + PAGE_SIZE and map_limit >= seg_limit + PAGE_SIZE {
                continue
            }
            headers = headers.appending(p)
        }
    }
    return headers
}

// header_for_file_offset attempts to identify a unique program header that
// includes the given file offset. It returns an error if it cannot identify a
// unique header.
export function header_for_file_offset(headers: [&elf::ProgHeader], file_offset: uint64) -> (&elf::ProgHeader, Error) {
    let mutable ph: &elf::ProgHeader = nil
    for h in headers {
        if file_offset >= h.off and file_offset < h.off + h.memsz {
            if ph != nil {
                return (nil, fmt::errorf("found second program header (%#v) that matches file offset %x, first program header is %#v. Is this a stripped binary, or does the first program segment contain uninitialized data?", *h, file_offset, *ph))
            }
            ph = h
        }
    }
    if ph == nil {
        return (nil, fmt::errorf("no program header matches file offset %x", file_offset))
    }
    return (ph, nil)
}
