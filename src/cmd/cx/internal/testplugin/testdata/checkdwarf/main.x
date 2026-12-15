// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Usage:
//
//  checkdwarf <exe> <suffix>
//
// Opens <exe>, which must be an executable or a library and checks that
// there is an entry in .debug_info whose name ends in <suffix>

module main

import debug.dwarf
import debug.elf
import debug.macho
import debug.pe
import fmt
import os
import strings

function usage() {
    fmt::fprintf(os::stderr, "checkdwarf executable-or-library DIE-suffix\n")
}

interface Dwarfer {
    function dwarf() -> (&dwarf::Data, Error)
}

function open_elf(mutable path: string) -> Dwarfer {
    let (mutable exe, mutable err) = elf::open(path)
    if err != nil {
        return nil
    }
    return exe
}

function open_macho(mutable path: string) -> Dwarfer {
    let (mutable exe, mutable err) = macho::open(path)
    if err != nil {
        return nil
    }
    return exe
}

function open_pe(mutable path: string) -> Dwarfer {
    let (mutable exe, mutable err) = pe::open(path)
    if err != nil {
        return nil
    }
    return exe
}

function main() {
    if os::args.length() != 3 {
        usage()
    }
    let mutable exe_path = os::args[1]
    let mutable die_suffix = os::args[2]
    let mutable exe: Dwarfer = nil
    for openfn in ([(string) -> Dwarfer]) { open_macho, open_pe, open_elf } {
        exe = openfn(exe_path)
        if exe != nil {
            break
        }
    }
    if exe == nil {
        fmt::fprintf(os::stderr, "could not open %s\n", exe_path)
        os::exit(1)
    }
    let (mutable data, mutable err) = exe.dwarf()
    if err != nil {
        fmt::fprintf(os::stderr, "%s: error opening DWARF: %v\n", exe_path, err)
        os::exit(1)
    }
    let mutable rdr = data.reader()
    loop {
        let (mutable e, mutable err_1) = rdr.next()
        if err_1 != nil {
            fmt::fprintf(os::stderr, "%s: error reading DWARF: %v\n", exe_path, err_1)
            os::exit(1)
        }
        if e == nil {
            break
        }
        let (mutable name, mutable hasname) = try_as<string>(e.val(dwarf::ATTR_NAME))
        if not hasname {
            continue
        }
        if strings::has_suffix(name, die_suffix) {
            os::exit(0)
        }
    }
    fmt::fprintf(os::stderr, "%s: no entry with a name ending in %q was found\n", exe_path, die_suffix)
    os::exit(1)
}
