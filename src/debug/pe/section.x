// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/debug/pe/section.go
module pe

import encoding.binary
import fmt
import internal.saferio
import io
import strconv

// SectionHeader32 represents real PE COFF section header.
export struct SectionHeader32 {
    export name: [uint8; 8],
    export virtual_size: uint32,
    export virtual_address: uint32,
    export size_of_raw_data: uint32,
    export pointer_to_raw_data: uint32,
    export pointer_to_relocations: uint32,
    export pointer_to_line_numbers: uint32,
    export number_of_relocations: uint16,
    export number_of_line_numbers: uint16,
    export characteristics: uint32,
}

// SectionHeader32.full_name finds real name of section sh. Normally name is stored
// in sh.Name, but if it is longer then 8 characters, it is stored
// in COFF string table st instead.
function (sh: &SectionHeader32).full_name(st: StringTable) -> (string, Error) {
    if sh.name[0] != '/' {
        return (cstring(sh.name[..]), nil)
    }
    let (i, err) = strconv::atoi(cstring(sh.name[1..]))
    if err != nil {
        return ("", err)
    }
    return st.string(i as uint32)
}

// Reloc represents a PE COFF relocation.
// Each section contains its own relocation list.
export struct Reloc {
    export virtual_address: uint32,
    export symbol_table_index: uint32,
    export type: uint16,
}

function read_relocs(sh: &SectionHeader, r: io::ReadSeeker) -> ([Reloc], Error) {
    if sh.number_of_relocations <= 0 {
        return (nil, nil)
    }
    let (_, mutable err) = r.seek(sh.pointer_to_relocations as int64, io::SEEK_START)
    if err != nil {
        return (nil, fmt::errorf("fail to seek to %q section relocations: %v", sh.name, err))
    }
    let relocs = ([Reloc])::with_length(sh.number_of_relocations)
    err = binary::read(r, binary::little_endian, relocs)
    if err != nil {
        return (nil, fmt::errorf("fail to read section relocations: %v", err))
    }
    return (relocs, nil)
}

// SectionHeader is similar to `SectionHeader32` with Name
// field replaced by Go string.
export struct SectionHeader {
    export name: string,
    export virtual_size: uint32,
    export virtual_address: uint32,
    export size: uint32,
    export offset: uint32,
    export pointer_to_relocations: uint32,
    export pointer_to_line_numbers: uint32,
    export number_of_relocations: uint16,
    export number_of_line_numbers: uint16,
    export characteristics: uint32,
}

// Section provides access to PE COFF section.
export struct Section {
    export section_header: SectionHeader,
    export relocs: [Reloc],
    export reader_at: io::ReaderAt,
    sr: &io::SectionReader,
}

export function (self_recv: Section).read_at(p: [byte], off: int64) -> (integer, Error) {
    return self_recv.reader_at.read_at(p, off)
}

// Section.data reads and returns the contents of the PE section s.
// If s.Offset is 0, the section has no contents,
// and Data will always return a non-nil error.
export function (s: &Section).data() -> ([byte], Error) {
    return saferio::read_data_at(s.sr, s.section_header.size as uint64, 0)
}

// Section.open returns a new ReadSeeker reading the PE section s.
// If s.Offset is 0, the section has no contents, and all calls
// to the returned reader will return a non-nil error.
export function (s: &Section).open() -> io::ReadSeeker {
    return io::new_section_reader(s.sr, 0, (1 << 63) - 1)
}

export const IMAGE_SCN_CNT_CODE = 0x00000020

export const IMAGE_SCN_CNT_INITIALIZED_DATA = 0x00000040

export const IMAGE_SCN_CNT_UNINITIALIZED_DATA = 0x00000080

export const IMAGE_SCN_LNK_COMDAT = 0x00001000

export const IMAGE_SCN_MEM_DISCARDABLE = 0x02000000

export const IMAGE_SCN_MEM_EXECUTE = 0x20000000

export const IMAGE_SCN_MEM_READ = 0x40000000

export const IMAGE_SCN_MEM_WRITE = 0x80000000
