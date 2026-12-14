// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/coverage/slicewriter/slicewriter.go
module slicewriter

import fmt
import io

// WriteSeeker is a helper object that implements the io.WriteSeeker
// interface. Clients can create a WriteSeeker, make a series of Write
// calls to add data to it (and possibly Seek calls to update
// previously written portions), then finally invoke BytesWritten() to
// get a pointer to the constructed byte slice.
export struct WriteSeeker {
    payload: [byte],
    off: int64,
}

export function (mutable sws: &WriteSeeker).write(p: [byte]) -> (integer, Error) {
    let amt = p.length()
    let mutable towrite = sws.payload[sws.off..]
    if towrite.length() < amt {
        sws.payload = sws.payload.extend(([byte])::with_length(amt - towrite.length()))
        towrite = sws.payload[sws.off..]
    }
    towrite.copy_from(p)
    sws.off += amt as int64
    return (amt, nil)
}

// WriteSeeker.seek repositions the read/write position of the WriteSeeker within
// its internally maintained slice. Note that it is not possible to
// expand the size of the slice using SEEK_SET; trying to seek outside
// the slice will result in an error.
export function (mutable sws: &WriteSeeker).seek(offset: int64, whence: integer) -> (int64, Error) {
    when whence is {
        io::SEEK_START => {
            if sws.off != offset and (offset < 0 or offset > sws.payload.length() as int64) {
                return (0, fmt::errorf("invalid seek: new offset %d (out of range [0 %d]", offset, sws.payload.length()))
            }
            sws.off = offset
            return (offset, nil)
        }
        io::SEEK_CURRENT => {
            let newoff = sws.off + offset
            if newoff != sws.off and (newoff < 0 or newoff > sws.payload.length() as int64) {
                return (0, fmt::errorf("invalid seek: new offset %d (out of range [0 %d]", newoff, sws.payload.length()))
            }
            sws.off += offset
            return (sws.off, nil)
        }
        io::SEEK_END => {
            let newoff = (sws.payload.length() as int64) + offset
            if newoff != sws.off and (newoff < 0 or newoff > sws.payload.length() as int64) {
                return (0, fmt::errorf("invalid seek: new offset %d (out of range [0 %d]", newoff, sws.payload.length()))
            }
            sws.off = newoff
            return (sws.off, nil)
        }
    }
    return (0, fmt::errorf("unsupported seek mode %d", whence))
}

// WriteSeeker.bytes_written returns the underlying byte slice for the WriteSeeker,
// containing the data written to it via Write/Seek calls.
export function (sws: &WriteSeeker).bytes_written() -> [byte] {
    return sws.payload
}

export function (mutable sws: &WriteSeeker).read(p: [byte]) -> (integer, Error) {
    let mutable amt = p.length()
    let toread = sws.payload[sws.off..]
    if toread.length() < amt {
        amt = toread.length()
    }
    p.copy_from(toread)
    sws.off += amt as int64
    return (amt, nil)
}
