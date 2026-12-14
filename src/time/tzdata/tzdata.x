// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package tzdata provides an embedded copy of the timezone database.
// If this package is imported anywhere in the program, then if
// the time package cannot find tzdata files on the system,
// it will use this embedded information.
//
// Importing this package will increase the size of a program by about
// 450 KB.
//
// This package should normally be imported by a program's main package,
// not by a library. Libraries normally shouldn't decide whether to
// include the timezone database in a program.
//
// This package will be automatically imported if you build with
// -tags timetzdata.

// Translated from go1.27.5 src/time/tzdata/tzdata.go
module tzdata

import errors
import syscall
import unsafe as _

// register_load_from_embedded_tz_data is defined in package time.
//go:linkname register_load_from_embedded_tz_data time.registerLoadFromEmbeddedTZData
extern function register_load_from_embedded_tz_data(_: (string) -> (string, Error))

function init() {
    register_load_from_embedded_tz_data(load_from_embedded_tz_data)
}

// get4s returns the little-endian 32-bit value at the start of s.
function get4s(s: string) -> integer {
    if s.length() < 4 {
        return 0
    }
    return (s[0] as integer) | ((s[1] as integer) << 8) | ((s[2] as integer) << 16) | ((s[3] as integer) << 24)
}

// get2s returns the little-endian 16-bit value at the start of s.
function get2s(s: string) -> integer {
    if s.length() < 2 {
        return 0
    }
    return (s[0] as integer) | ((s[1] as integer) << 8)
}

//go:linkname load_from_embedded_tz_data time/tzdata.loadFromEmbeddedTZData
// load_from_embedded_tz_data returns the contents of the file with the given
// name in an uncompressed zip file, where the contents of the file can
// be found in embeddedTzdata.
// This is similar to time.loadTzinfoFromZip.
function load_from_embedded_tz_data(name: string) -> (string, Error) {
    const ZECHEADER = 0x06054b50
    const ZCHEADER = 0x02014b50
    const ZTAILSIZE = 22
    const ZHEADERSIZE = 30
    const ZHEADER = 0x04034b50
    let z = zipdata
    let mutable idx = z.length() - ZTAILSIZE
    let n = get2s(z[idx + 10..])
    idx = get4s(z[idx + 16..])
    {
        let mutable i = 0
        while i < n {
            if get4s(z[idx..]) != ZCHEADER {
                break
            }
            let meth = get2s(z[idx + 10..])
            let size = get4s(z[idx + 24..])
            let namelen = get2s(z[idx + 28..])
            let mutable xlen = get2s(z[idx + 30..])
            let fclen = get2s(z[idx + 32..])
            let off = get4s(z[idx + 42..])
            let zname = z[idx + 46..<idx + 46 + namelen]
            idx += 46 + namelen + xlen + fclen
            if zname != name {
                i += 1
                continue
            }
            if meth != 0 {
                return ("", errors::new("unsupported compression for " + name + " in embedded tzdata"))
            }
            idx = off
            if get4s(z[idx..]) != ZHEADER or get2s(z[idx + 8..]) != meth or get2s(z[idx + 26..]) != namelen or z[idx + 30..<idx + 30 + namelen] != name {
                return ("", errors::new("corrupt embedded tzdata"))
            }
            xlen = get2s(z[idx + 28..])
            idx += 30 + namelen + xlen
            return (z[idx..<idx + size], nil)
            i += 1
        }
    }
    return ("", syscall::ENOENT)
}
