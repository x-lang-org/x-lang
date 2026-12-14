// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/coverage/decodecounter/decodecounterfile.go
module decodecounter

import encoding.binary
import fmt
import internal.coverage
import internal.coverage.slicereader
import internal.coverage.stringtab
import io
import os
import strconv
import unsafe

export struct CounterDataReader {
    stab: &stringtab::Reader,
    args: {string: string},
    osargs: [string],
    goarch_field: string,
    goos_field: string,
    mr: io::ReadSeeker,
    hdr: coverage::CounterFileHeader,
    ftr: coverage::CounterFileFooter,
    shdr: coverage::CounterSegmentHeader,
    u32b: [byte],
    u8b: [byte],
    fcn_count: uint32,
    seg_count: uint32,
    debug: boolean,
}

export function new_counter_data_reader(fn: string, rs: io::ReadSeeker) -> (&CounterDataReader, Error) {
    let mutable cdr = &CounterDataReader { mr: rs, u32b: ([byte])::with_length(4), u8b: ([byte])::with_length(1) }
    {
        let err = binary::read(rs, binary::little_endian, &cdr.hdr)
        if err != nil {
            return (nil, err)
        }
    }
    if cdr.debug {
        fmt::fprintf(os::stderr, "=-= counter file header: %+v\n", cdr.hdr)
    }
    if not check_magic(cdr.hdr.magic) {
        return (nil, fmt::errorf("invalid magic string: not a counter data file"))
    }
    if cdr.hdr.version > coverage::COUNTER_FILE_VERSION {
        return (nil, fmt::errorf("version data incompatibility: reader is %d data is %d", coverage::COUNTER_FILE_VERSION, cdr.hdr.version))
    }
    {
        let err = cdr.read_footer()
        if err != nil {
            return (nil, err)
        }
    }
    let hsz = unsafe::sizeof(cdr.hdr) as int64
    {
        let (_, err) = cdr.mr.seek(hsz, io::SEEK_START)
        if err != nil {
            return (nil, err)
        }
    }
    {
        let err = cdr.read_segment_preamble()
        if err != nil {
            return (nil, err)
        }
    }
    return (cdr, nil)
}

function check_magic(v: [byte; 4]) -> boolean {
    let g = coverage::cov_counter_magic
    return v[0] == g[0] and v[1] == g[1] and v[2] == g[2] and v[3] == g[3]
}

function (mutable cdr: &CounterDataReader).read_footer() -> Error {
    let ftr_size = unsafe::sizeof(cdr.ftr) as int64
    {
        let (_, err) = cdr.mr.seek(-ftr_size, io::SEEK_END)
        if err != nil {
            return err
        }
    }
    {
        let err = binary::read(cdr.mr, binary::little_endian, &cdr.ftr)
        if err != nil {
            return err
        }
    }
    if not check_magic(cdr.ftr.magic) {
        return fmt::errorf("invalid magic string (not a counter data file)")
    }
    if cdr.ftr.num_segments == 0 {
        return fmt::errorf("invalid counter data file (no segments)")
    }
    return nil
}

// CounterDataReader.read_segment_preamble reads and consumes the segment header, segment string
// table, and segment args table.
function (mutable cdr: &CounterDataReader).read_segment_preamble() -> Error {
    {
        let err = binary::read(cdr.mr, binary::little_endian, &cdr.shdr)
        if err != nil {
            return err
        }
    }
    if cdr.debug {
        fmt::fprintf(os::stderr, "=-= read counter segment header: %+v", cdr.shdr)
        fmt::fprintf(os::stderr, " FcnEntries=0x%x StrTabLen=0x%x ArgsLen=0x%x\n", cdr.shdr.fcn_entries, cdr.shdr.str_tab_len, cdr.shdr.args_len)
    }
    {
        let err = cdr.read_string_table()
        if err != nil {
            return err
        }
    }
    {
        let err = cdr.read_args()
        if err != nil {
            return err
        }
    }
    {
        let (of, err) = cdr.mr.seek(0, io::SEEK_CURRENT)
        if err != nil {
            return err
        } else {
            let rem = of % 4
            if rem != 0 {
                let pad = 4 - rem
                {
                    let (_, err) = cdr.mr.seek(pad, io::SEEK_CURRENT)
                    if err != nil {
                        return err
                    }
                }
            }
        }
    }
    return nil
}

function (mutable cdr: &CounterDataReader).read_string_table() -> Error {
    let b = ([byte])::with_length(cdr.shdr.str_tab_len)
    let (nr, err) = cdr.mr.read(b)
    if err != nil {
        return err
    }
    if nr != cdr.shdr.str_tab_len as integer {
        return fmt::errorf("error: short read on string table")
    }
    let slr = slicereader::new_reader(b, false)
    cdr.stab = stringtab::new_reader(slr)
    cdr.stab.read()
    return nil
}

function (mutable cdr: &CounterDataReader).read_args() -> Error {
    let b = ([byte])::with_length(cdr.shdr.args_len)
    let (nr, err) = cdr.mr.read(b)
    if err != nil {
        return err
    }
    if nr != cdr.shdr.args_len as integer {
        return fmt::errorf("error: short read on args table")
    }
    let mutable slr = slicereader::new_reader(b, false)
    let sget = function() -> (string, Error) {
        let kidx = slr.read_uleb128()
        if kidx as integer >= cdr.stab.entries() {
            return ("", fmt::errorf("malformed string table ref"))
        }
        return (cdr.stab.get(kidx as uint32), nil)
    }
    let nents = slr.read_uleb128()
    cdr.args = ({string: string})::with_capacity(nents as integer)
    {
        let mutable i = 0 as uint64
        while i < nents {
            let (k, errk) = sget()
            if errk != nil {
                return errk
            }
            let (v, errv) = sget()
            if errv != nil {
                return errv
            }
            {
                let (_, ok) = cdr.args[k]
                if ok {
                    return fmt::errorf("malformed args table")
                }
            }
            cdr.args[k] = v
            i += 1
        }
    }
    {
        let (argcs, ok) = cdr.args["argc"]
        if ok {
            let (argc, err) = strconv::atoi(argcs)
            if err != nil {
                return fmt::errorf("malformed argc in counter data file args section")
            }
            cdr.osargs = ([string])::with_capacity(argc)
            {
                let mutable i = 0
                while i < argc {
                    let arg = cdr.args[fmt::sprintf("argv%d", i)]
                    cdr.osargs = cdr.osargs.appending(arg)
                    i += 1
                }
            }
        }
    }
    {
        let (goos, ok) = cdr.args["GOOS"]
        if ok {
            cdr.goos_field = goos
        }
    }
    {
        let (goarch, ok) = cdr.args["GOARCH"]
        if ok {
            cdr.goarch_field = goarch
        }
    }
    return nil
}

// CounterDataReader.os_args returns the program arguments (saved from os.Args during
// the run of the instrumented binary) read from the counter
// data file. Not all coverage data files will have os.Args values;
// for example, if a data file is produced by merging coverage
// data from two distinct runs, no os args will be available (an
// empty list is returned).
export function (cdr: &CounterDataReader).os_args() -> [string] {
    return cdr.osargs
}

// CounterDataReader.goos returns the GOOS setting in effect for the "-cover" binary
// that produced this counter data file. The GOOS value may be
// empty in the case where the counter data file was produced
// from a merge in which more than one GOOS value was present.
export function (cdr: &CounterDataReader).goos() -> string {
    return cdr.goos_field
}

// CounterDataReader.goarch returns the GOARCH setting in effect for the "-cover" binary
// that produced this counter data file. The GOARCH value may be
// empty in the case where the counter data file was produced
// from a merge in which more than one GOARCH value was present.
export function (cdr: &CounterDataReader).goarch() -> string {
    return cdr.goarch_field
}

// FuncPayload encapsulates the counter data payload for a single
// function as read from a counter data file.
export struct FuncPayload {
    export pkg_idx: uint32,
    export func_idx: uint32,
    export counters: [uint32],
}

// CounterDataReader.num_segments returns the number of execution segments in the file.
export function (cdr: &CounterDataReader).num_segments() -> uint32 {
    return cdr.ftr.num_segments
}

// CounterDataReader.begin_next_segment sets up the reader to read the next segment,
// returning TRUE if we do have another segment to read, or FALSE
// if we're done with all the segments (also an error if
// something went wrong).
export function (mutable cdr: &CounterDataReader).begin_next_segment() -> (boolean, Error) {
    if cdr.seg_count >= cdr.ftr.num_segments {
        return (false, nil)
    }
    cdr.seg_count += 1
    cdr.fcn_count = 0
    let ftr_size = unsafe::sizeof(cdr.ftr) as int64
    {
        let (_, err) = cdr.mr.seek(ftr_size, io::SEEK_CURRENT)
        if err != nil {
            return (false, err)
        }
    }
    {
        let err = cdr.read_segment_preamble()
        if err != nil {
            return (false, err)
        }
    }
    return (true, nil)
}

// CounterDataReader.num_functions_in_segment returns the number of live functions
// in the currently selected segment.
export function (cdr: &CounterDataReader).num_functions_in_segment() -> uint32 {
    return cdr.shdr.fcn_entries as uint32
}

const SUPPORT_DEAD_FUNCTIONS_IN_COUNTER_DATA = false

// CounterDataReader.next_func reads data for the next function in this current segment
// into "p", returning TRUE if the read was successful or FALSE
// if we've read all the functions already (also an error if
// something went wrong with the read or we hit a premature
// EOF).
export function (mutable cdr: &CounterDataReader).next_func(mutable p: &FuncPayload) -> (boolean, Error) {
    if cdr.fcn_count >= cdr.shdr.fcn_entries as uint32 {
        return (false, nil)
    }
    cdr.fcn_count += 1
    let mutable rdu32: () -> (uint32, Error) = nil
    if cdr.hdr.c_flavor == coverage::CTR_U_LEB128 {
        rdu32 = function() -> (uint32, Error) {
            let mutable shift: uint = 0
            let mutable value: uint64 = 0
            loop {
                let (_, err) = cdr.mr.read(cdr.u8b)
                if err != nil {
                    return (0, err)
                }
                let b = cdr.u8b[0]
                value |= ((b & 0x7F) as uint64) << shift
                if b & 0x80 == 0 {
                    break
                }
                shift += 7
            }
            return (value as uint32, nil)
        }
    } else if cdr.hdr.c_flavor == coverage::CTR_RAW {
        if cdr.hdr.big_endian {
            rdu32 = function() -> (uint32, Error) {
                let (n, err) = cdr.mr.read(cdr.u32b)
                if err != nil {
                    return (0, err)
                }
                if n != 4 {
                    return (0, io::eof)
                }
                return (binary::big_endian.uint32(cdr.u32b), nil)
            }
        } else {
            rdu32 = function() -> (uint32, Error) {
                let (n, err) = cdr.mr.read(cdr.u32b)
                if err != nil {
                    return (0, err)
                }
                if n != 4 {
                    return (0, io::eof)
                }
                return (binary::little_endian.uint32(cdr.u32b), nil)
            }
        }
    } else {
        panic("internal error: unknown counter flavor")
    }
    let mutable nc: uint32 = 0
    let mutable err: Error = nil
    if SUPPORT_DEAD_FUNCTIONS_IN_COUNTER_DATA {
        loop {
            (nc, err) = rdu32()
            if err == io::eof {
                return (false, io::eof)
            } else if err != nil {
                break
            }
            if nc != 0 {
                break
            }
        }
    } else {
        (nc, err) = rdu32()
    }
    if err != nil {
        return (false, err)
    }
    (p.pkg_idx, err) = rdu32()
    if err != nil {
        return (false, err)
    }
    (p.func_idx, err) = rdu32()
    if err != nil {
        return (false, err)
    }
    if p.counters.capacity() < 1024 {
        p.counters = ([uint32])::with_capacity(1024)
    }
    p.counters = p.counters[..<0]
    {
        let mutable i = 0 as uint32
        while i < nc {
            let (v, err) = rdu32()
            if err != nil {
                return (false, err)
            }
            p.counters = p.counters.appending(v)
            i += 1
        }
    }
    return (true, nil)
}
