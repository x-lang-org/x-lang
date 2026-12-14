// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/coverage/rtcov/rtcov.go
module rtcov

import unsafe

// CovMetaBlob is a container for holding the meta-data symbol (an
// RODATA variable) for an instrumented Go package. Here "p" points to
// the symbol itself, "len" is the length of the sym in bytes, and
// "hash" is an md5sum for the sym computed by the compiler. When
// the init function for a coverage-instrumented package executes, it
// will make a call into the runtime which will create a covMetaBlob
// object for the package and chain it onto a global list.
export struct CovMetaBlob {
    export p: &byte,
    export len: uint32,
    export hash: [byte; 16],
    export pkg_path: string,
    export pkg_id: integer,
    export counter_mode: uint8,
    export counter_granularity: uint8,
}

// CovCounterBlob is a container for encapsulating a counter section
// (BSS variable) for an instrumented Go module. Here "counters"
// points to the counter payload and "len" is the number of uint32
// entries in the section.
export struct CovCounterBlob {
    export counters: &uint32,
    export len: uint64,
}

// meta is the top-level container for bits of state related to
// code coverage meta-data in the runtime.
export let mutable meta = struct { export list: [CovMetaBlob], export pkg_map: {integer: integer}, hard_coded_list_needs_updating: boolean } {}

// add_meta is invoked during package "init" functions by the
// compiler when compiling for coverage instrumentation; here 'p' is a
// meta-data blob of length 'dlen' for the package in question, 'hash'
// is a compiler-computed md5.sum for the blob, 'pkpath' is the
// package path, 'pkid' is the hard-coded ID that the compiler is
// using for the package (or -1 if the compiler doesn't think a
// hard-coded ID is needed), and 'cmode'/'cgran' are the coverage
// counter mode and granularity requested by the user. Return value is
// the ID for the package for use by the package code itself,
// or 0 for impossible errors.
export function add_meta(p: unsafe::Pointer, dlen: uint32, hash: [byte; 16], pkgpath: string, pkgid: integer, cmode: uint8, cgran: uint8) -> uint32 {
    let slot = meta.list.length()
    meta.list = meta.list.appending(CovMetaBlob {
        p: p as &byte,
        len: dlen,
        hash: hash,
        pkg_path: pkgpath,
        pkg_id: pkgid,
        counter_mode: cmode,
        counter_granularity: cgran,
    })
    if pkgid != -1 {
        if meta.pkg_map == nil {
            meta.pkg_map = ({integer: integer})::new()
        }
        {
            let (_, ok) = meta.pkg_map[pkgid]
            if ok {
                return 0
            }
        }
        meta.pkg_map[pkgid] = slot
    }
    return (slot + 1) as uint32
}
