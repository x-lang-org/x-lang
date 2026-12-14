// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// 
// Package dwarf provides access to DWARF debugging information loaded from
// executable files, as defined in the DWARF 2.0 Standard at
// http://dwarfstd.org/doc/dwarf-2.0.0.pdf.
// 
// # Security
// 
// This package is not designed to be hardened against adversarial inputs, and is
// outside the scope of https://go.dev/security/policy. In particular, only basic
// validation is done when parsing object files. As such, care should be taken when
// parsing untrusted inputs, as parsing malformed files may consume significant
// resources, or cause panics.
// 

// Translated from go1.27.5 src/debug/dwarf/open.go
module dwarf

import encoding.binary
import errors

// Data represents the DWARF debugging information
// loaded from an executable file (for example, an ELF or Mach-O executable).
export struct Data {
    abbrev: [byte],
    aranges: [byte],
    frame: [byte],
    info: [byte],
    line: [byte],
    pubnames: [byte],
    ranges_field: [byte],
    str: [byte],
    addr: [byte],
    line_str: [byte],
    str_offsets: [byte],
    rng_lists: [byte],
    abbrev_cache: {uint64: AbbrevTable},
    big_endian: boolean,
    order: binary::ByteOrder,
    type_cache: {Offset: Type},
    type_sigs: {uint64: &TypeUnit},
    unit: [UnitType],
}

let err_segment_selector = errors::new("non-zero segment_selector size not supported")

// new returns a new `Data` object initialized from the given parameters.
// Rather than calling this function directly, clients should typically use
// the DWARF method of the File type of the appropriate package [debug/elf],
// [debug/macho], or [debug/pe].
// The [byte] arguments are the data from the corresponding debug section
// in the object file; for example, for an ELF object, abbrev is the contents of
// the ".debug_abbrev" section.
export function new(abbrev: [byte], aranges: [byte], frame: [byte], info: [byte], line: [byte], pubnames: [byte], ranges: [byte], str: [byte]) -> (&Data, Error) {
    let mutable d = &Data {
        abbrev: abbrev,
        aranges: aranges,
        frame: frame,
        info: info,
        line: line,
        pubnames: pubnames,
        ranges_field: ranges,
        str: str,
        abbrev_cache: ({uint64: AbbrevTable})::new(),
        type_cache: ({Offset: Type})::new(),
        type_sigs: ({uint64: &TypeUnit})::new(),
    }
    if d.info.length() < 6 {
        return (nil, DecodeError { name: "info", offset: d.info.length() as Offset, err: "too short" })
    }
    let mutable offset = 4
    if d.info[0] == 0xff and d.info[1] == 0xff and d.info[2] == 0xff and d.info[3] == 0xff {
        if d.info.length() < 14 {
            return (nil, DecodeError { name: "info", offset: d.info.length() as Offset, err: "too short" })
        }
        offset = 12
    }
    let x = d.info[offset]
    let y = d.info[offset + 1]
    when {
        x == 0 and y == 0 => {
            return (nil, DecodeError { name: "info", offset: 4, err: "unsupported version 0" })
        }
        x == 0 => {
            d.big_endian = true
            d.order = binary::big_endian
        }
        y == 0 => {
            d.big_endian = false
            d.order = binary::little_endian
        }
        _ => {
            return (nil, DecodeError { name: "info", offset: 4, err: "cannot determine byte order" })
        }
    }
    let (u, err) = d.parse_units()
    if err != nil {
        return (nil, err)
    }
    d.unit = u
    return (d, nil)
}

// Data.add_types will add one .debug_types section to the DWARF data. A
// typical object with DWARF version 4 debug info will have multiple
// .debug_types sections. The name is used for error reporting only,
// and serves to distinguish one .debug_types section from another.
export function (mutable d: &Data).add_types(name: string, types: [byte]) -> Error {
    return d.parse_types(name, types)
}

// Data.add_section adds another DWARF section by name. The name should be a
// DWARF section name such as ".debug_addr", ".debug_str_offsets", and
// so forth. This approach is used for new DWARF sections added in
// DWARF 5 and later.
export function (mutable d: &Data).add_section(name: string, contents: [byte]) -> Error {
    let err: Error = nil
    when name is {
        ".debug_addr" => {
            d.addr = contents
        }
        ".debug_line_str" => {
            d.line_str = contents
        }
        ".debug_str_offsets" => {
            d.str_offsets = contents
        }
        ".debug_rnglists" => {
            d.rng_lists = contents
        }
    }
    return err
}
