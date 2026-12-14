// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/debug/pe/symbol.go
module pe

import encoding.binary
import errors
import fmt
import internal.saferio
import io
import unsafe

export const COFF_SYMBOL_SIZE = 18

// COFFSymbol represents single COFF symbol table record.
export struct COFFSymbol {
    export name: [uint8; 8],
    export value: uint32,
    export section_number: int16,
    export type: uint16,
    export storage_class: uint8,
    export number_of_aux_symbols: uint8,
}

// read_coff_symbols reads in the symbol table for a PE file, returning
// a slice of COFFSymbol objects. The PE format includes both primary
// symbols (whose fields are described by COFFSymbol above) and
// auxiliary symbols; all symbols are 18 bytes in size. The auxiliary
// symbols for a given primary symbol are placed following it in the
// array, e.g.
// ...
// k+0:  regular sym k
// k+1:    1st aux symbol for k
// k+2:    2nd aux symbol for k
// k+3:  regular sym k+3
// k+4:    1st aux symbol for k+3
// k+5:  regular sym k+5
// k+6:  regular sym k+6
// The PE format allows for several possible aux symbol formats. For
// more info see:
// https://docs.microsoft.com/en-us/windows/win32/debug/pe-format#auxiliary-symbol-records
// At the moment this package only provides APIs for looking at
// aux symbols of format 5 (associated with section definition symbols).
function read_coff_symbols(fh: &FileHeader, r: io::ReadSeeker) -> ([COFFSymbol], Error) {
    if fh.pointer_to_symbol_table == 0 {
        return (nil, nil)
    }
    if fh.number_of_symbols <= 0 {
        return (nil, nil)
    }
    let (_, mutable err) = r.seek(fh.pointer_to_symbol_table as int64, io::SEEK_START)
    if err != nil {
        return (nil, fmt::errorf("fail to seek to symbol table: %v", err))
    }
    let c = saferio::slice_cap<COFFSymbol>(fh.number_of_symbols as uint64)
    if c < 0 {
        return (nil, errors::new("too many symbols; file may be corrupt"))
    }
    let mutable syms = ([COFFSymbol])::with_capacity(c)
    let mutable naux = 0
    {
        let mutable k = 0 as uint32
        while k < fh.number_of_symbols {
            let mutable sym = COFFSymbol {}
            if naux == 0 {
                err = binary::read(r, binary::little_endian, &sym)
                if err != nil {
                    return (nil, fmt::errorf("fail to read symbol table: %v", err))
                }
                naux = sym.number_of_aux_symbols as integer
            } else {
                naux -= 1
                let aux = (&sym) as unsafe::Pointer as &COFFSymbolAuxFormat5
                err = binary::read(r, binary::little_endian, aux)
                if err != nil {
                    return (nil, fmt::errorf("fail to read symbol table: %v", err))
                }
            }
            syms = syms.appending(sym)
            k += 1
        }
    }
    if naux != 0 {
        return (nil, fmt::errorf("fail to read symbol table: %d aux symbols unread", naux))
    }
    return (syms, nil)
}

// is_sym_name_offset checks symbol name if it is encoded as offset into string table.
function is_sym_name_offset(name: [byte; 8]) -> (boolean, uint32) {
    if name[0] == 0 and name[1] == 0 and name[2] == 0 and name[3] == 0 {
        let offset = binary::little_endian.uint32(name[4..])
        if offset == 0 {
            return (false, 0)
        }
        return (true, offset)
    }
    return (false, 0)
}

// COFFSymbol.full_name finds real name of symbol sym. Normally name is stored
// in sym.Name, but if it is longer then 8 characters, it is stored
// in COFF string table st instead.
export function (sym: &COFFSymbol).full_name(st: StringTable) -> (string, Error) {
    {
        let (ok, offset) = is_sym_name_offset(sym.name)
        if ok {
            return st.string(offset)
        }
    }
    return (cstring(sym.name[..]), nil)
}

function remove_aux_symbols(allsyms: [COFFSymbol], st: StringTable) -> ([&Symbol], Error) {
    if allsyms.length() == 0 {
        return (nil, nil)
    }
    let mutable syms = ([&Symbol])::with_length(0)
    let mutable aux = 0 as uint8
    for sym in allsyms {
        if aux > 0 {
            aux -= 1
            continue
        }
        let (name, err) = sym.full_name(st)
        if err != nil {
            return (nil, err)
        }
        aux = sym.number_of_aux_symbols
        let s = &Symbol {
            name: name,
            value: sym.value,
            section_number: sym.section_number,
            type: sym.type,
            storage_class: sym.storage_class,
        }
        syms = syms.appending(s)
    }
    return (syms, nil)
}

// Symbol is similar to `COFFSymbol` with Name field replaced
// by Go string. Symbol also does not have NumberOfAuxSymbols.
export struct Symbol {
    export name: string,
    export value: uint32,
    export section_number: int16,
    export type: uint16,
    export storage_class: uint8,
}

// COFFSymbolAuxFormat5 describes the expected form of an aux symbol
// attached to a section definition symbol. The PE format defines a
// number of different aux symbol formats: format 1 for function
// definitions, format 2 for .be and .ef symbols, and so on. Format 5
// holds extra info associated with a section definition, including
// number of relocations + line numbers, as well as COMDAT info. See
// https://docs.microsoft.com/en-us/windows/win32/debug/pe-format#auxiliary-format-5-section-definitions
// for more on what's going on here.
export struct COFFSymbolAuxFormat5 {
    export size: uint32,
    export num_relocs: uint16,
    export num_line_numbers: uint16,
    export checksum: uint32,
    export sec_num: uint16,
    export selection: uint8,
    _pad0: [uint8; 3],
}

export const IMAGE_COMDAT_SELECT_NODUPLICATES = 1

export const IMAGE_COMDAT_SELECT_ANY = 2

export const IMAGE_COMDAT_SELECT_SAME_SIZE = 3

export const IMAGE_COMDAT_SELECT_EXACT_MATCH = 4

export const IMAGE_COMDAT_SELECT_ASSOCIATIVE = 5

export const IMAGE_COMDAT_SELECT_LARGEST = 6

// File.coff_symbol_read_section_def_aux returns a blob of auxiliary information
// (including COMDAT info) for a section definition symbol. Here 'idx'
// is the index of a section symbol in the main `COFFSymbol` array for
// the File. Return value is a pointer to the appropriate aux symbol
// struct. For more info, see:
// auxiliary symbols: https://docs.microsoft.com/en-us/windows/win32/debug/pe-format#auxiliary-symbol-records
// COMDAT sections: https://docs.microsoft.com/en-us/windows/win32/debug/pe-format#comdat-sections-object-only
// auxiliary info for section definitions: https://docs.microsoft.com/en-us/windows/win32/debug/pe-format#auxiliary-format-5-section-definitions
export function (mutable f: &File).coff_symbol_read_section_def_aux(idx: integer) -> (&COFFSymbolAuxFormat5, Error) {
    let mutable rv: &COFFSymbolAuxFormat5 = nil
    if idx < 0 or idx >= f.coff_symbols.length() {
        return (rv, fmt::errorf("invalid symbol index"))
    }
    let pesym = &f.coff_symbols[idx]
    const IMAGE_SYM_CLASS_STATIC = 3
    if pesym.storage_class != IMAGE_SYM_CLASS_STATIC as uint8 {
        return (rv, fmt::errorf("incorrect symbol storage class"))
    }
    if pesym.number_of_aux_symbols == 0 or idx + 1 >= f.coff_symbols.length() {
        return (rv, fmt::errorf("aux symbol unavailable"))
    }
    let pesymn = &f.coff_symbols[idx + 1]
    rv = pesymn as unsafe::Pointer as &COFFSymbolAuxFormat5
    return (rv, nil)
}
