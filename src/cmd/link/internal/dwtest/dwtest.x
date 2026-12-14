// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/dwtest/dwtest.go
module dwtest

import debug.dwarf
import errors
import fmt
import os

export struct Examiner {
    dies: [&dwarf::Entry],
    idx_by_offset: {dwarf::Offset: integer},
    kids: {integer: [integer]},
    parent_field: {integer: integer},
    byname: {string: [integer]},
}

// Examiner.populate the Examiner using the DIEs read from rdr.
export function (mutable ex: &Examiner).populate(mutable rdr: &dwarf::Reader) -> Error {
    ex.idx_by_offset = ({dwarf::Offset: integer})::new()
    ex.kids = ({integer: [integer]})::new()
    ex.parent_field = ({integer: integer})::new()
    ex.byname = ({string: [integer]})::new()
    let mutable nesting: [integer] = nil
    {
        let (mutable entry, mutable err) = rdr.next()
        while entry != nil {
            if err != nil {
                return err
            }
            if entry.tag == 0 {
                if nesting.length() == 0 {
                    return errors::new("nesting stack underflow")
                }
                nesting = nesting[..<nesting.length() - 1]
                (entry, err) = rdr.next()
                continue
            }
            let idx = ex.dies.length()
            ex.dies = ex.dies.appending(entry)
            {
                let (_, found) = ex.idx_by_offset[entry.offset]
                if found {
                    return errors::new("DIE clash on offset")
                }
            }
            ex.idx_by_offset[entry.offset] = idx
            {
                let (name, ok) = try_as<string>(entry.val(dwarf::ATTR_NAME))
                if ok {
                    ex.byname[name] = ex.byname[name].appending(idx)
                }
            }
            if nesting.length() > 0 {
                let parent = nesting[nesting.length() - 1]
                ex.kids[parent] = ex.kids[parent].appending(idx)
                ex.parent_field[idx] = parent
            }
            if entry.children {
                nesting = nesting.appending(idx)
            }
            (entry, err) = rdr.next()
        }
    }
    if nesting.length() > 0 {
        return errors::new("unterminated child sequence")
    }
    return nil
}

export function (ex: &Examiner).di_es() -> [&dwarf::Entry] {
    return ex.dies
}

function indent(ilevel: integer) {
    {
        let mutable i = 0
        while i < ilevel {
            fmt::printf("  ")
            i += 1
        }
    }
}

// For debugging new tests
export function (mutable ex: &Examiner).dump_entry(idx: integer, dump_kids: boolean, ilevel: integer) {
    if idx >= ex.dies.length() {
        fmt::fprintf(os::stderr, "DumpEntry: bad DIE %d: index out of range\n", idx)
        return
    }
    let entry = ex.dies[idx]
    indent(ilevel)
    fmt::printf("0x%x: %v\n", idx, entry.tag)
    for f in entry.field {
        indent(ilevel)
        fmt::printf("at=%v val=%v\n", f.attr, f.val)
    }
    if dump_kids {
        let ksl = ex.kids[idx]
        for k in ksl {
            ex.dump_entry(k, true, ilevel + 2)
        }
    }
}

// Given a DIE offset, return the previously read dwarf.Entry, or nil
export function (mutable ex: &Examiner).entry_from_offset(off: dwarf::Offset) -> &dwarf::Entry {
    {
        let (idx, found) = ex.idx_by_offset[off]
        if found and idx != -1 {
            return ex.entry_from_idx(idx)
        }
    }
    return nil
}

// Return the ID that Examiner uses to refer to the DIE at offset off
export function (ex: &Examiner).idx_from_offset(off: dwarf::Offset) -> integer {
    {
        let (idx, found) = ex.idx_by_offset[off]
        if found {
            return idx
        }
    }
    return -1
}

// Return the dwarf.Entry pointer for the DIE with id 'idx'
function (ex: &Examiner).entry_from_idx(idx: integer) -> &dwarf::Entry {
    if idx >= ex.dies.length() or idx < 0 {
        return nil
    }
    return ex.dies[idx]
}

// Returns a list of child entries for a die with ID 'idx'
export function (mutable ex: &Examiner).children(idx: integer) -> [&dwarf::Entry] {
    let sl = ex.kids[idx]
    let mutable ret = ([&dwarf::Entry])::with_length(sl.length())
    for (i, k) in sl {
        ret[i] = ex.entry_from_idx(k)
    }
    return ret
}

// Returns parent DIE for DIE 'idx', or nil if the DIE is top level
export function (mutable ex: &Examiner).parent(idx: integer) -> &dwarf::Entry {
    let (p, found) = ex.parent_field[idx]
    if not found {
        return nil
    }
    return ex.entry_from_idx(p)
}

// Examiner.parent_cu returns the enclosing compilation unit DIE for the DIE
// with a given index, or nil if for some reason we can't establish a
// parent.
export function (mutable ex: &Examiner).parent_cu(mutable idx: integer) -> &dwarf::Entry {
    loop {
        let parent_die = ex.parent(idx)
        if parent_die == nil {
            return nil
        }
        if parent_die.tag == dwarf::TAG_COMPILE_UNIT {
            return parent_die
        }
        idx = ex.idx_from_offset(parent_die.offset)
    }
}

// Examiner.file_ref takes a given DIE by index and a numeric file reference
// (presumably from a decl_file or call_file attribute), looks up the
// reference in the .debug_line file table, and returns the proper
// string for it. We need to know which DIE is making the reference
// so as to find the right compilation unit.
export function (mutable ex: &Examiner).file_ref(mutable dw: &dwarf::Data, die_idx: integer, file_ref: int64) -> (string, Error) {
    let cu_die = ex.parent_cu(die_idx)
    if cu_die == nil {
        return ("", fmt::errorf("no parent CU DIE for DIE with idx %d?", die_idx))
    }
    let (mutable lr, lrerr) = dw.line_reader(cu_die)
    if lrerr != nil {
        return ("", fmt::errorf("d.LineReader: %v", lrerr))
    }
    let files = lr.files()
    if file_ref < 0 or file_ref as integer > files.length() - 1 {
        return ("", fmt::errorf("Examiner.FileRef: malformed file reference %d", file_ref))
    }
    return (files[file_ref].name, nil)
}

// Return a list of all DIEs with name 'name'. When searching for DIEs
// by name, keep in mind that the returned results will include child
// DIEs such as params/variables. For example, asking for all DIEs named
// "p" for even a small program will give you 400-500 entries.
export function (mutable ex: &Examiner).named(name: string) -> [&dwarf::Entry] {
    let sl = ex.byname[name]
    let mutable ret = ([&dwarf::Entry])::with_length(sl.length())
    for (i, k) in sl {
        ret[i] = ex.entry_from_idx(k)
    }
    return ret
}

// subprog_lo_and_high_pc returns the values of the lo_pc and high_pc
// attrs of the DWARF DIE subprogdie.  For DWARF versions 2-3, both of
// these attributes had to be of class address; with DWARF 4 the rules
// were changed, allowing compilers to emit a high PC attr of class
// constant, where the high PC could be computed by starting with the
// low PC address and then adding in the high_pc attr offset.  This
// function accepts both styles of specifying a hi/lo pair, returning
// the values or an error if the attributes are malformed in some way.
export function subprog_lo_and_high_pc(mutable subprogdie: &dwarf::Entry) -> (uint64, uint64, Error) {
    let mutable lo: uint64 = 0
    let mutable hi: uint64 = 0
    let mutable err: Error = nil
    let lofield = subprogdie.attr_field(dwarf::ATTR_LOWPC)
    if lofield == nil {
        err = fmt::errorf("subprogram DIE has no low_pc attr")
        return (lo, hi, err)
    }
    if lofield.class != dwarf::CLASS_ADDRESS {
        err = fmt::errorf("subprogram DIE low_pc attr is not of class address")
        return (lo, hi, err)
    }
    {
        let (lopc, ok) = try_as<uint64>(lofield.val)
        if ok {
            lo = lopc
        } else {
            err = fmt::errorf("subprogram DIE low_pc not convertible to uint64")
            return (lo, hi, err)
        }
    }
    let hifield = subprogdie.attr_field(dwarf::ATTR_HIGHPC)
    if hifield == nil {
        err = fmt::errorf("subprogram DIE has no high_pc attr")
        return (lo, hi, err)
    }
    when hifield.class is {
        dwarf::CLASS_ADDRESS => {
            {
                let (hipc, ok) = try_as<uint64>(hifield.val)
                if ok {
                    hi = hipc
                } else {
                    err = fmt::errorf("subprogram DIE high not convertible to uint64")
                    return (lo, hi, err)
                }
            }
        }
        dwarf::CLASS_CONSTANT => {
            {
                let (hioff, ok) = try_as<int64>(hifield.val)
                if ok {
                    hi = lo + (hioff as uint64)
                } else {
                    err = fmt::errorf("subprogram DIE high_pc not convertible to uint64")
                    return (lo, hi, err)
                }
            }
        }
        _ => {
            err = fmt::errorf("subprogram DIE high_pc unknown value class %s", hifield.class)
        }
    }
    return (lo, hi, err)
}
