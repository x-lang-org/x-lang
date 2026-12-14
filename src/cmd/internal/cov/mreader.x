// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/cov/mreader.go
module cov

import cmd.internal.bio
import io
import os

export struct MReader {
    f: &os::File,
    rdr: &bio::Reader,
    file_view: [byte],
    off: int64,
}

export function new_mreader(mutable f: &os::File) -> (&MReader, Error) {
    let mutable rdr = bio::new_reader(f)
    let (fi, err) = f.stat()
    if err != nil {
        return (nil, err)
    }
    let mutable r = MReader { f: f, rdr: rdr, file_view: rdr.slice_ro(fi.size() as uint64) }
    return (&r, nil)
}

export function (mutable r: &MReader).read(p: [byte]) -> (integer, Error) {
    if r.file_view != nil {
        let mutable amt = p.length()
        let toread = r.file_view[r.off..]
        if toread.length() < 1 {
            return (0, io::eof)
        }
        if toread.length() < amt {
            amt = toread.length()
        }
        p.copy_from(toread)
        r.off += amt as int64
        return (amt, nil)
    }
    return io::read_full(r.rdr, p)
}

export function (mutable r: &MReader).read_byte() -> (byte, Error) {
    if r.file_view != nil {
        let toread = r.file_view[r.off..]
        if toread.length() < 1 {
            return (0, io::eof)
        }
        let rv = toread[0]
        r.off += 1
        return (rv, nil)
    }
    return r.rdr.reader.read_byte()
}

export function (mutable r: &MReader).seek(offset: int64, whence: integer) -> (int64, Error) {
    if r.file_view == nil {
        return (r.rdr.must_seek(offset, whence), nil)
    }
    when whence is {
        io::SEEK_START => {
            r.off = offset
            return (offset, nil)
        }
        io::SEEK_CURRENT => {
            return (r.off, nil)
        }
        io::SEEK_END => {
            r.off = (r.file_view.length() as int64) + offset
            return (r.off, nil)
        }
    }
    panic("other modes not implemented")
}
