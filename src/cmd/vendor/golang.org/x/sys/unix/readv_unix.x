// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build darwin || linux || openbsd

// X 0.0.1 — src/cmd/vendor/golang.org/x/sys/unix/readv_unix.x
module unix

import unsafe

// MIN_IOVEC is the size of the small initial allocation used by
// Readv, Writev, etc.
// This small allocation gets stack allocated, which lets the
// common use case of iovs.length() <= minIovec avoid more expensive
// heap allocations.
const MIN_IOVEC = 8

//x:linkname append_bytes cmd/vendor/golang.org/x/sys/unix.appendBytes
// append_bytes converts bs to Iovecs and appends them to vecs.
function append_bytes(mutable vecs: [Iovec], bs: [[byte]]) -> [Iovec] {
    for b in bs {
        let mutable v = Iovec {}
        v.set_len(b.length())
        if b.length() > 0 {
            v.base = &b[0]
        } else {
            v.base = (&zero) as unsafe::Pointer as &byte
        }
        vecs = vecs.appending(v)
    }
    return vecs
}

//x:linkname writev_race_detect cmd/vendor/golang.org/x/sys/unix.writevRaceDetect
// writev_race_detect tells the race detector that the program
// has read the first n bytes stored in iovecs.
function writev_race_detect(iovecs: [Iovec], mutable n: integer) {
    if not RACEENABLED {
        return
    }
    {
        let mutable i = 0
        while n > 0 and i < iovecs.length() {
            let m = min(iovecs[i].len as integer, n)
            n -= m
            if m > 0 {
                race_read_range(iovecs[i].base as unsafe::Pointer, m)
            }
            i += 1
        }
    }
}

//x:linkname readv_race_detect cmd/vendor/golang.org/x/sys/unix.readvRaceDetect
// readv_race_detect tells the race detector that the program
// has written to the first n bytes stored in iovecs.
function readv_race_detect(iovecs: [Iovec], mutable n: integer, err: Error) {
    if not RACEENABLED {
        return
    }
    {
        let mutable i = 0
        while n > 0 and i < iovecs.length() {
            let m = min(iovecs[i].len as integer, n)
            n -= m
            if m > 0 {
                race_write_range(iovecs[i].base as unsafe::Pointer, m)
            }
            i += 1
        }
    }
    if err == nil {
        race_acquire((&io_sync) as unsafe::Pointer)
    }
}

//x:linkname readv cmd/vendor/golang.org/x/sys/unix.Readv
export function readv(fd: integer, iovs: [[byte]]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable iovecs = ([Iovec])::with_capacity(MIN_IOVEC)
    iovecs = append_bytes(iovecs, iovs)
    (n, err) = readv_inner(fd, iovecs)
    readv_race_detect(iovecs, n, err)
    return (n, err)
}

//x:linkname preadv cmd/vendor/golang.org/x/sys/unix.Preadv
export function preadv(fd: integer, iovs: [[byte]], offset: int64) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable iovecs = ([Iovec])::with_capacity(MIN_IOVEC)
    iovecs = append_bytes(iovecs, iovs)
    (n, err) = preadv_inner(fd, iovecs, offset)
    readv_race_detect(iovecs, n, err)
    return (n, err)
}

//x:linkname writev cmd/vendor/golang.org/x/sys/unix.Writev
export function writev(fd: integer, iovs: [[byte]]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable iovecs = ([Iovec])::with_capacity(MIN_IOVEC)
    iovecs = append_bytes(iovecs, iovs)
    if RACEENABLED {
        race_release_merge((&io_sync) as unsafe::Pointer)
    }
    (n, err) = writev_inner(fd, iovecs)
    writev_race_detect(iovecs, n)
    return (n, err)
}

//x:linkname pwritev cmd/vendor/golang.org/x/sys/unix.Pwritev
export function pwritev(fd: integer, iovs: [[byte]], offset: int64) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable iovecs = ([Iovec])::with_capacity(MIN_IOVEC)
    iovecs = append_bytes(iovecs, iovs)
    if RACEENABLED {
        race_release_merge((&io_sync) as unsafe::Pointer)
    }
    (n, err) = pwritev_inner(fd, iovecs, offset)
    writev_race_detect(iovecs, n)
    return (n, err)
}
