// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/coverage/slicereader/slicereader.go
module slicereader

import encoding.binary
import fmt
import io
import unsafe

export struct Reader {
    b: [byte],
    readonly: boolean,
    off: int64,
}

export function new_reader(b: [byte], readonly: boolean) -> &Reader {
    let mutable r = Reader { b: b, readonly: readonly }
    return &r
}

export function (mutable r: &Reader).read(b: [byte]) -> (integer, Error) {
    let mutable amt = b.length()
    let toread = r.b[r.off..]
    if toread.length() < amt {
        amt = toread.length()
    }
    b.copy_from(toread)
    r.off += amt as int64
    return (amt, nil)
}

export function (mutable r: &Reader).seek(offset: int64, whence: integer) -> (int64, Error) {
    when whence is {
        io::SEEK_START => {
            if offset < 0 or offset > r.b.length() as int64 {
                return (0, fmt::errorf("invalid seek: new offset %d (out of range [0 %d]", offset, r.b.length()))
            }
            r.off = offset
            return (offset, nil)
        }
        io::SEEK_CURRENT => {
            let newoff = r.off + offset
            if newoff < 0 or newoff > r.b.length() as int64 {
                return (0, fmt::errorf("invalid seek: new offset %d (out of range [0 %d]", newoff, r.b.length()))
            }
            r.off = newoff
            return (r.off, nil)
        }
        io::SEEK_END => {
            let newoff = (r.b.length() as int64) + offset
            if newoff < 0 or newoff > r.b.length() as int64 {
                return (0, fmt::errorf("invalid seek: new offset %d (out of range [0 %d]", newoff, r.b.length()))
            }
            r.off = newoff
            return (r.off, nil)
        }
    }
    return (0, fmt::errorf("unsupported seek mode %d", whence))
}

export function (r: &Reader).offset() -> int64 {
    return r.off
}

export function (mutable r: &Reader).read_uint8() -> uint8 {
    let rv = r.b[r.off as integer] as uint8
    r.off += 1
    return rv
}

export function (mutable r: &Reader).read_uint32() -> uint32 {
    let end = (r.off as integer) + 4
    let rv = binary::little_endian.uint32(r.b[r.off as integer..<end].clip())
    r.off += 4
    return rv
}

export function (mutable r: &Reader).read_uint64() -> uint64 {
    let end = (r.off as integer) + 8
    let rv = binary::little_endian.uint64(r.b[r.off as integer..<end].clip())
    r.off += 8
    return rv
}

export function (mutable r: &Reader).read_uleb128() -> uint64 {
    let mutable value: uint64 = 0
    let mutable shift: uint = 0
    loop {
        let b = r.b[r.off]
        r.off += 1
        value |= ((b & 0x7F) as uint64) << shift
        if b & 0x80 == 0 {
            break
        }
        shift += 7
    }
    return value
}

export function (mutable r: &Reader).read_string(len: int64) -> string {
    let b = r.b[r.off..<r.off + len]
    r.off += len
    if r.readonly {
        return to_string(b)
    }
    return b as string
}

function to_string(mutable b: [byte]) -> string {
    if b.length() == 0 {
        return ""
    }
    return unsafe::string(&b[0], b.length())
}
