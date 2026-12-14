// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package objfile implements portable access to OS-specific executable files.

// Translated from go1.27.5 src/cmd/internal/objfile/objfile.go
module objfile

import cmd.internal.archive
import cmp
import debug.dwarf
import debug.gosym
import fmt
import io
import os
import slices

interface RawFile {
    private function symbols() -> ([Sym], Error)
    private function pcln() -> (uint64, [byte], Error)
    private function text() -> (uint64, [byte], Error)
    private function goarch() -> string
    private function load_address() -> (uint64, Error)
    private function dwarf() -> (&dwarf::Data, Error)
}

// A File is an opened executable file.
export struct File {
    r: &os::File,
    entries_field: [&Entry],
}

export struct Entry {
    name_field: string,
    raw: RawFile,
}

// A Sym is a symbol defined in an executable file.
export struct Sym {
    export name: string,
    export addr: uint64,
    export size: int64,
    export code: character,
    export type: string,
    export relocs: [Reloc],
}

export struct Reloc {
    export addr: uint64,
    export size: uint64,
    export stringer: RelocStringer,
}

export interface RelocStringer {
    function string(insn_offset: uint64) -> string
}

let openers: [(io::ReaderAt) -> (RawFile, Error)] = [open_elf, open_macho, open_pe, open_plan9, open_xcoff]

// open opens the named file.
// The caller must call f.Close when the file is no longer needed.
export function open(name: string) -> (&File, Error) {
    let (mutable r, err) = os::open(name)
    if err != nil {
        return (nil, err)
    }
    {
        let (f, err) = open_go_file(r)
        if err == nil {
            return (f, nil)
        } else {
            {
                let (_, ok) = try_as<archive::ErrGoObjOtherVersion>(err)
                if ok {
                    return (nil, fmt::errorf("open %s: %v", name, err))
                }
            }
        }
    }
    for try in openers {
        {
            let (raw, err) = try(r)
            if err == nil {
                return (&File { r: r, entries_field: [&Entry { raw: raw }] }, nil)
            }
        }
    }
    r.close()
    return (nil, fmt::errorf("open %s: unrecognized object file", name))
}

export function (mutable f: &File).close() -> Error {
    return f.r.close()
}

export function (f: &File).entries() -> [&Entry] {
    return f.entries_field
}

export function (mutable f: &File).symbols() -> ([Sym], Error) {
    return f.entries_field[0].symbols()
}

export function (mutable f: &File).pc_line_table() -> (Liner, Error) {
    return f.entries_field[0].pc_line_table()
}

export function (mutable f: &File).text() -> (uint64, [byte], Error) {
    return f.entries_field[0].text()
}

export function (mutable f: &File).goarch() -> string {
    return f.entries_field[0].goarch()
}

export function (mutable f: &File).load_address() -> (uint64, Error) {
    return f.entries_field[0].load_address()
}

export function (mutable f: &File).dwarf() -> (&dwarf::Data, Error) {
    return f.entries_field[0].dwarf()
}

export function (e: &Entry).name() -> string {
    return e.name_field
}

export function (e: &Entry).symbols() -> ([Sym], Error) {
    let (syms, err) = e.raw.symbols()
    if err != nil {
        return (nil, err)
    }
    slices::sort_func(syms, function(a: Sym, b: Sym) -> integer {
        return cmp::compare(a.addr, b.addr)
    })
    return (syms, nil)
}

export function (e: &Entry).pc_line_table() -> (Liner, Error) {
    {
        let (pcln, ok) = try_as<Liner>(e.raw)
        if ok {
            return (pcln, nil)
        }
    }
    let (mutable text_start, pclntab, mutable err) = e.raw.pcln()
    if err != nil {
        return (nil, err)
    }
    let mutable syms: [Sym] = nil
    (syms, err) = e.raw.symbols()
    if err == nil {
        for s in syms {
            if s.name == "runtime.text" {
                text_start = s.addr
                break
            }
        }
    }
    return gosym::new_table(nil, gosym::new_line_table(pclntab, text_start))
}

export function (e: &Entry).text() -> (uint64, [byte], Error) {
    return e.raw.text()
}

export function (e: &Entry).goarch() -> string {
    return e.raw.goarch()
}

// Entry.load_address returns the expected load address of the file.
// This differs from the actual load address for a position-independent
// executable.
export function (e: &Entry).load_address() -> (uint64, Error) {
    return e.raw.load_address()
}

// Entry.dwarf returns DWARF debug data for the file, if any.
// This is for cmd/pprof to locate cgo functions.
export function (e: &Entry).dwarf() -> (&dwarf::Data, Error) {
    return e.raw.dwarf()
}

export interface Liner {
    function pc_to_line(_: uint64) -> (string, integer, &gosym::Func)
}
