// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/coverage/defs.go
module coverage

// cov_meta_magic holds the magic string for a meta-data file.
export let cov_meta_magic = ([byte; 4]) { '\x00', '\x63', '\x76', '\x6d' }

// META_FILE_PREF is a prefix used when emitting meta-data files; these
// files are of the form "covmeta.<hash>", where hash is a hash
// computed from the hashes of all the package meta-data symbols in
// the program.
export const META_FILE_PREF = "covmeta"

// META_FILE_VERSION contains the current (most recent) meta-data file version.
export const META_FILE_VERSION = 1

// MetaFileHeader stores file header information for a meta-data file.
export struct MetaFileHeader {
    export magic: [byte; 4],
    export version: uint32,
    export total_length: uint64,
    export entries: uint64,
    export meta_file_hash: [byte; 16],
    export str_tab_offset: uint32,
    export str_tab_length: uint32,
    export c_mode: CounterMode,
    export c_granularity: CounterGranularity,
    _pad0: [byte; 6],
}

// MetaSymbolHeader stores header information for a single
// meta-data blob, e.g. the coverage meta-data payload
// computed for a given Go package.
export struct MetaSymbolHeader {
    export length: uint32,
    export pkg_name: uint32,
    export pkg_path: uint32,
    export module_path: uint32,
    export meta_hash: [byte; 16],
    _byte: byte,
    _pad1: [byte; 3],
    export num_files: uint32,
    export num_funcs: uint32,
}

export const COV_META_HEADER_SIZE = 16 + 4 + 4 + 4 + 4 + 4 + 4 + 4

// FuncDesc encapsulates the meta-data definitions for a single Go function.
// This version assumes that we're looking at a function before inlining;
// if we want to capture a post-inlining view of the world, the
// representations of source positions would need to be a good deal more
// complicated.
export struct FuncDesc {
    export funcname: string,
    export srcfile: string,
    export units: [CoverableUnit],
    export lit: boolean,
}

// CoverableUnit describes the source characteristics of a single
// program unit for which we want to gather coverage info. Coverable
// units are either "simple" or "intraline"; a "simple" coverable unit
// corresponds to a basic block (region of straight-line code with no
// jumps or control transfers). An "intraline" unit corresponds to a
// logical clause nested within some other simple unit. A simple unit
// will have a zero Parent value; for an intraline unit NxStmts will
// be zero and Parent will be set to 1 plus the index of the
// containing simple statement. Example:
// L7:   q := 1
// L8:   x := (y == 101 || launch() == false)
// L9:   r := x * 2
// For the code above we would have three simple units (one for each
// line), then an intraline unit describing the "launch() == false"
// clause in line 8, with Parent pointing to the index of the line 8
// unit in the units array.
// Note: in the initial version of the coverage revamp, only simple
// units will be in use.
export struct CoverableUnit {
    export st_line: uint32,
    export st_col: uint32,
    export en_line: uint32,
    export en_col: uint32,
    export nx_stmts: uint32,
    export parent: uint32,
}

// CounterMode tracks the "flavor" of the coverage counters being
// used in a given coverage-instrumented program.
export type CounterMode = uint8

export const CTR_MODE_INVALID: CounterMode = 0

export const CTR_MODE_SET: CounterMode = 1

export const CTR_MODE_COUNT: CounterMode = 2

export const CTR_MODE_ATOMIC: CounterMode = 3

export const CTR_MODE_REG_ONLY: CounterMode = 4

export const CTR_MODE_TEST_MAIN: CounterMode = 5

export function (cm: CounterMode).string() -> string {
    when cm is {
        CTR_MODE_SET => {
            return "set"
        }
        CTR_MODE_COUNT => {
            return "count"
        }
        CTR_MODE_ATOMIC => {
            return "atomic"
        }
        CTR_MODE_REG_ONLY => {
            return "regonly"
        }
        CTR_MODE_TEST_MAIN => {
            return "testmain"
        }
    }
    return "<invalid>"
}

export function parse_counter_mode(mode: string) -> CounterMode {
    let mutable cm: CounterMode = 0
    when mode is {
        "set" => {
            cm = CTR_MODE_SET
        }
        "count" => {
            cm = CTR_MODE_COUNT
        }
        "atomic" => {
            cm = CTR_MODE_ATOMIC
        }
        "regonly" => {
            cm = CTR_MODE_REG_ONLY
        }
        "testmain" => {
            cm = CTR_MODE_TEST_MAIN
        }
        _ => {
            cm = CTR_MODE_INVALID
        }
    }
    return cm
}

// CounterGranularity tracks the granularity of the coverage counters being
// used in a given coverage-instrumented program.
export type CounterGranularity = uint8

export const CTR_GRANULARITY_INVALID: CounterGranularity = 0

export const CTR_GRANULARITY_PER_BLOCK: CounterGranularity = 1

export const CTR_GRANULARITY_PER_FUNC: CounterGranularity = 2

export function (cm: CounterGranularity).string() -> string {
    when cm is {
        CTR_GRANULARITY_PER_BLOCK => {
            return "perblock"
        }
        CTR_GRANULARITY_PER_FUNC => {
            return "perfunc"
        }
    }
    return "<invalid>"
}

// Name of file within the "go test -cover" temp coverdir directory
// containing a list of meta-data files for packages being tested
// in a "go test -coverpkg=... ..." run. This constant is shared
// by the Go command and by the coverage runtime.
export const META_FILES_FILE_NAME = "metafiles.txt"

// MetaFileCollection contains information generated by the Go command and
// the read in by coverage test support functions within an executing
// "go test -cover" binary.
export struct MetaFileCollection {
    export import_paths: [string],
    export meta_file_fragments: [string],
}

// cov_counter_magic holds the magic string for a coverage counter-data file.
export let cov_counter_magic = ([byte; 4]) { '\x00', '\x63', '\x77', '\x6d' }

// COUNTER_FILE_VERSION stores the most recent counter data file version.
export const COUNTER_FILE_VERSION = 1

// CounterFileHeader stores files header information for a counter-data file.
export struct CounterFileHeader {
    export magic: [byte; 4],
    export version: uint32,
    export meta_hash: [byte; 16],
    export c_flavor: CounterFlavor,
    export big_endian: boolean,
    _pad0: [byte; 6],
}

// CounterSegmentHeader encapsulates information about a specific
// segment in a counter data file, which at the moment contains
// counters data from a single execution of a coverage-instrumented
// program. Following the segment header will be the string table and
// args table, and then (possibly) padding bytes to bring the byte
// size of the preamble up to a multiple of 4. Immediately following
// that will be the counter payloads.
// The "args" section of a segment is used to store annotations
// describing where the counter data came from; this section is
// basically a series of key-value pairs (can be thought of as an
// encoded 'map[string]string'). At the moment we only write os.Args()
// data to this section, using pairs of the form "argc=<integer>",
// "argv0=<os.Args[0]>", "argv1=<os.Args[1]>", and so on. In the
// future the args table may also include things like GOOS/GOARCH
// values, and/or tags indicating which tests were run to generate the
// counter data.
export struct CounterSegmentHeader {
    export fcn_entries: uint64,
    export str_tab_len: uint32,
    export args_len: uint32,
}

// CounterFileFooter appears at the tail end of a counter data file,
// and stores the number of segments it contains.
export struct CounterFileFooter {
    export magic: [byte; 4],
    _pad0: [byte; 4],
    export num_segments: uint32,
    _pad1: [byte; 4],
}

// COUNTER_FILE_PREF is the file prefix used when emitting coverage data
// output files. CounterFileTemplate describes the format of the file
// name: prefix followed by meta-file hash followed by process ID
// followed by emit UnixNanoTime.
export const COUNTER_FILE_PREF = "covcounters"

export const COUNTER_FILE_TEMPL = "%s.%x.%d.%d"

export const COUNTER_FILE_REGEXP = "^%s\\.(\\S+)\\.(\\d+)\\.(\\d+)+$"

// CounterFlavor describes how function and counters are
// stored/represented in the counter section of the file.
export type CounterFlavor = uint8

// "Raw" representation: all values (pkg ID, func ID, num counters,
// and counters themselves) are stored as uint32's.
export const CTR_RAW: CounterFlavor = 1

// "ULeb" representation: all values (pkg ID, func ID, num counters,
// and counters themselves) are stored with ULEB128 encoding.
export const CTR_U_LEB128: CounterFlavor = 2

export function round4(x: integer) -> integer {
    return (x + 3) & ~3
}

export const NUM_CTRS_OFFSET = 0

export const PKG_ID_OFFSET = 1

export const FUNC_ID_OFFSET = 2

export const FIRST_CTR_OFFSET = 3
