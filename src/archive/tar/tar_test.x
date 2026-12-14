// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/archive/tar/tar_test.go
module tar

import bytes
import errors
import fmt
import internal.testenv
import io
import io.fs
import maps
import math
import os
import path
import path.filepath
import reflect
import slices
import strings
import testing
import time

struct TestError {
    error: Error,
}

export function (self_recv: TestError).error() -> string {
    return self_recv.error.error()
}

type FileOps = [any]

// TestFile is an io.ReadWriteSeeker where the IO operations performed
// on it must match the list of operations in ops.
struct TestFile {
    ops: FileOps,
    pos: int64,
}

export function (mutable f: &TestFile).read(b: [byte]) -> (integer, Error) {
    if b.length() == 0 {
        return (0, nil)
    }
    if f.ops.length() == 0 {
        return (0, io::eof)
    }
    let (s, ok) = try_as<string>(f.ops[0])
    if not ok {
        return (0, errors::new("unexpected Read operation"))
    }
    let n = b.copy_from(s)
    if s.length() > n {
        f.ops[0] = s[n..]
    } else {
        f.ops = f.ops[1..]
    }
    f.pos += b.length() as int64
    return (n, nil)
}

export function (mutable f: &TestFile).write(b: [byte]) -> (integer, Error) {
    if b.length() == 0 {
        return (0, nil)
    }
    if f.ops.length() == 0 {
        return (0, errors::new("unexpected Write operation"))
    }
    let (s, ok) = try_as<string>(f.ops[0])
    if not ok {
        return (0, errors::new("unexpected Write operation"))
    }
    if not strings::has_prefix(s, b as string) {
        return (0, TestError { error: fmt::errorf("got Write(%q), want Write(%q)", b, s) })
    }
    if s.length() > b.length() {
        f.ops[0] = s[b.length()..]
    } else {
        f.ops = f.ops[1..]
    }
    f.pos += b.length() as int64
    return (b.length(), nil)
}

export function (mutable f: &TestFile).seek(pos: int64, whence: integer) -> (int64, Error) {
    if pos == 0 and whence == io::SEEK_CURRENT {
        return (f.pos, nil)
    }
    if f.ops.length() == 0 {
        return (0, errors::new("unexpected Seek operation"))
    }
    let (s, ok) = try_as<int64>(f.ops[0])
    if not ok {
        return (0, errors::new("unexpected Seek operation"))
    }
    if s != pos or whence != io::SEEK_CURRENT {
        return (0, TestError { error: fmt::errorf("got Seek(%d, %d), want Seek(%d, %d)", pos, whence, s, io::SEEK_CURRENT) })
    }
    f.pos += s
    f.ops = f.ops[1..]
    return (f.pos, nil)
}

export function test_sparse_entries(mutable t: &testing::T) {
    let vectors: [struct { in: [SparseEntry], size: int64, want_valid: boolean, want_aligned: [SparseEntry], want_inverted: [SparseEntry] }] = [struct { in: [SparseEntry], size: int64, want_valid: boolean, want_aligned: [SparseEntry], want_inverted: [SparseEntry] } {
        in: [],
        size: 0,
        want_valid: true,
        want_inverted: [SparseEntry { offset: 0, length: 0 }],
    }, struct { in: [SparseEntry], size: int64, want_valid: boolean, want_aligned: [SparseEntry], want_inverted: [SparseEntry] } {
        in: [],
        size: 5000,
        want_valid: true,
        want_inverted: [SparseEntry { offset: 0, length: 5000 }],
    }, struct { in: [SparseEntry], size: int64, want_valid: boolean, want_aligned: [SparseEntry], want_inverted: [SparseEntry] } {
        in: [SparseEntry { offset: 0, length: 5000 }],
        size: 5000,
        want_valid: true,
        want_aligned: [SparseEntry { offset: 0, length: 5000 }],
        want_inverted: [SparseEntry { offset: 5000, length: 0 }],
    }, struct { in: [SparseEntry], size: int64, want_valid: boolean, want_aligned: [SparseEntry], want_inverted: [SparseEntry] } {
        in: [SparseEntry { offset: 1000, length: 4000 }],
        size: 5000,
        want_valid: true,
        want_aligned: [SparseEntry { offset: 1024, length: 3976 }],
        want_inverted: [SparseEntry { offset: 0, length: 1000 }, SparseEntry { offset: 5000, length: 0 }],
    }, struct { in: [SparseEntry], size: int64, want_valid: boolean, want_aligned: [SparseEntry], want_inverted: [SparseEntry] } {
        in: [SparseEntry { offset: 0, length: 3000 }],
        size: 5000,
        want_valid: true,
        want_aligned: [SparseEntry { offset: 0, length: 2560 }],
        want_inverted: [SparseEntry { offset: 3000, length: 2000 }],
    }, struct { in: [SparseEntry], size: int64, want_valid: boolean, want_aligned: [SparseEntry], want_inverted: [SparseEntry] } {
        in: [SparseEntry { offset: 3000, length: 2000 }],
        size: 5000,
        want_valid: true,
        want_aligned: [SparseEntry { offset: 3072, length: 1928 }],
        want_inverted: [SparseEntry { offset: 0, length: 3000 }, SparseEntry { offset: 5000, length: 0 }],
    }, struct { in: [SparseEntry], size: int64, want_valid: boolean, want_aligned: [SparseEntry], want_inverted: [SparseEntry] } {
        in: [SparseEntry { offset: 2000, length: 2000 }],
        size: 5000,
        want_valid: true,
        want_aligned: [SparseEntry { offset: 2048, length: 1536 }],
        want_inverted: [SparseEntry { offset: 0, length: 2000 }, SparseEntry { offset: 4000, length: 1000 }],
    }, struct { in: [SparseEntry], size: int64, want_valid: boolean, want_aligned: [SparseEntry], want_inverted: [SparseEntry] } {
        in: [SparseEntry { offset: 0, length: 2000 }, SparseEntry { offset: 8000, length: 2000 }],
        size: 10000,
        want_valid: true,
        want_aligned: [SparseEntry { offset: 0, length: 1536 }, SparseEntry { offset: 8192, length: 1808 }],
        want_inverted: [SparseEntry { offset: 2000, length: 6000 }, SparseEntry { offset: 10000, length: 0 }],
    }, struct { in: [SparseEntry], size: int64, want_valid: boolean, want_aligned: [SparseEntry], want_inverted: [SparseEntry] } {
        in: [
            SparseEntry { offset: 0, length: 2000 }, SparseEntry { offset: 2000, length: 2000 },
            SparseEntry { offset: 4000, length: 0 }, SparseEntry { offset: 4000, length: 3000 },
            SparseEntry { offset: 7000, length: 1000 }, SparseEntry { offset: 8000, length: 0 },
            SparseEntry { offset: 8000, length: 2000 }
        ],
        size: 10000,
        want_valid: true,
        want_aligned: [
            SparseEntry { offset: 0, length: 1536 }, SparseEntry { offset: 2048, length: 1536 },
            SparseEntry { offset: 4096, length: 2560 }, SparseEntry { offset: 7168, length: 512 },
            SparseEntry { offset: 8192, length: 1808 }
        ],
        want_inverted: [SparseEntry { offset: 10000, length: 0 }],
    }, struct { in: [SparseEntry], size: int64, want_valid: boolean, want_aligned: [SparseEntry], want_inverted: [SparseEntry] } {
        in: [
            SparseEntry { offset: 0, length: 0 }, SparseEntry { offset: 1000, length: 0 },
            SparseEntry { offset: 2000, length: 0 }, SparseEntry { offset: 3000, length: 0 },
            SparseEntry { offset: 4000, length: 0 }, SparseEntry { offset: 5000, length: 0 }
        ],
        size: 5000,
        want_valid: true,
        want_inverted: [SparseEntry { offset: 0, length: 5000 }],
    }, struct { in: [SparseEntry], size: int64, want_valid: boolean, want_aligned: [SparseEntry], want_inverted: [SparseEntry] } { in: [SparseEntry { offset: 1, length: 0 }], size: 0, want_valid: false }, struct { in: [SparseEntry], size: int64, want_valid: boolean, want_aligned: [SparseEntry], want_inverted: [SparseEntry] } { in: [SparseEntry { offset: -1, length: 0 }], size: 100, want_valid: false }, struct { in: [SparseEntry], size: int64, want_valid: boolean, want_aligned: [SparseEntry], want_inverted: [SparseEntry] } { in: [SparseEntry { offset: 0, length: -1 }], size: 100, want_valid: false }, struct { in: [SparseEntry], size: int64, want_valid: boolean, want_aligned: [SparseEntry], want_inverted: [SparseEntry] } { in: [SparseEntry { offset: 0, length: 0 }], size: -100, want_valid: false }, struct { in: [SparseEntry], size: int64, want_valid: boolean, want_aligned: [SparseEntry], want_inverted: [SparseEntry] } { in: [SparseEntry { offset: math::MAX_INT64, length: 3 }, SparseEntry { offset: 6, length: -5 }], size: 35, want_valid: false }, struct { in: [SparseEntry], size: int64, want_valid: boolean, want_aligned: [SparseEntry], want_inverted: [SparseEntry] } { in: [SparseEntry { offset: 1, length: 3 }, SparseEntry { offset: 6, length: -5 }], size: 35, want_valid: false }, struct { in: [SparseEntry], size: int64, want_valid: boolean, want_aligned: [SparseEntry], want_inverted: [SparseEntry] } { in: [SparseEntry { offset: math::MAX_INT64, length: math::MAX_INT64 }], size: math::MAX_INT64, want_valid: false }, struct { in: [SparseEntry], size: int64, want_valid: boolean, want_aligned: [SparseEntry], want_inverted: [SparseEntry] } { in: [SparseEntry { offset: 3, length: 3 }], size: 5, want_valid: false }, struct { in: [SparseEntry], size: int64, want_valid: boolean, want_aligned: [SparseEntry], want_inverted: [SparseEntry] } { in: [SparseEntry { offset: 2, length: 0 }, SparseEntry { offset: 1, length: 0 }, SparseEntry { offset: 0, length: 0 }], size: 3, want_valid: false }, struct { in: [SparseEntry], size: int64, want_valid: boolean, want_aligned: [SparseEntry], want_inverted: [SparseEntry] } { in: [SparseEntry { offset: 1, length: 3 }, SparseEntry { offset: 2, length: 2 }], size: 10, want_valid: false }]
    for (i, v) in vectors {
        let got_valid = validate_sparse_entries(v.in, v.size)
        if got_valid != v.want_valid {
            t.common.errorf("test %d, validateSparseEntries() = %v, want %v", i, got_valid, v.want_valid)
        }
        if not v.want_valid {
            continue
        }
        let got_aligned = align_sparse_entries(([SparseEntry])::with_length(0).extend(v.in), v.size)
        if not slices::equal(got_aligned, v.want_aligned) {
            t.common.errorf("test %d, alignSparseEntries():\ngot  %v\nwant %v", i, got_aligned, v.want_aligned)
        }
        let got_inverted = invert_sparse_entries(([SparseEntry])::with_length(0).extend(v.in), v.size)
        if not slices::equal(got_inverted, v.want_inverted) {
            t.common.errorf("test %d, inverseSparseEntries():\ngot  %v\nwant %v", i, got_inverted, v.want_inverted)
        }
    }
}

export function test_file_info_header(mutable t: &testing::T) {
    let (fi, mutable err) = os::stat("testdata/small.txt")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable h: &Header = nil
    (h, err) = file_info_header(fi, "")
    if err != nil {
        t.common.fatalf("FileInfoHeader: %v", err)
    }
    {
        let g = h.name
        let e = "small.txt"
        if g != e {
            t.common.errorf("Name = %q; want %q", g, e)
        }
    }
    {
        let g = h.mode
        let e = fi.mode().perm() as int64
        if g != e {
            t.common.errorf("Mode = %#o; want %#o", g, e)
        }
    }
    {
        let g = h.size
        let e = 5 as int64
        if g != e {
            t.common.errorf("Size = %v; want %v", g, e)
        }
    }
    {
        let g = h.mod_time
        let e = fi.mod_time()
        if not g.equal(e) {
            t.common.errorf("ModTime = %v; want %v", g, e)
        }
    }
    {
        let (_, err) = file_info_header(nil, "")
        if err == nil {
            t.common.fatalf("Expected error when passing nil to FileInfoHeader")
        }
    }
}

export function test_file_info_header_dir(mutable t: &testing::T) {
    let (fi, mutable err) = os::stat("testdata")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable h: &Header = nil
    (h, err) = file_info_header(fi, "")
    if err != nil {
        t.common.fatalf("FileInfoHeader: %v", err)
    }
    {
        let g = h.name
        let e = "testdata/"
        if g != e {
            t.common.errorf("Name = %q; want %q", g, e)
        }
    }
    {
        let g = h.mode & ~C_ISGID
        let e = fi.mode().perm() as int64
        if g != e {
            t.common.errorf("Mode = %#o; want %#o", g, e)
        }
    }
    {
        let g = h.size
        let e = 0 as int64
        if g != e {
            t.common.errorf("Size = %v; want %v", g, e)
        }
    }
    {
        let g = h.mod_time
        let e = fi.mod_time()
        if not g.equal(e) {
            t.common.errorf("ModTime = %v; want %v", g, e)
        }
    }
}

export function test_file_info_header_symlink(mutable t: &testing::T) {
    testenv::must_have_symlink(t)
    let tmpdir = t.common.temp_dir()
    let link = filepath::join(tmpdir, "link")
    let target = tmpdir
    {
        let err = os::symlink(target, link)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let (fi, mutable err) = os::lstat(link)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable h: &Header = nil
    (h, err) = file_info_header(fi, target)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let g = h.name
        let e = fi.name()
        if g != e {
            t.common.errorf("Name = %q; want %q", g, e)
        }
    }
    {
        let g = h.linkname
        let e = target
        if g != e {
            t.common.errorf("Linkname = %q; want %q", g, e)
        }
    }
    {
        let g = h.typeflag
        let e = TYPE_SYMLINK as byte
        if g != e {
            t.common.errorf("Typeflag = %v; want %v", g, e)
        }
    }
}

export function test_round_trip(mutable t: &testing::T) {
    let data = "some file contents" as [byte]
    let mutable b = bytes::Buffer {}
    let mutable tw = new_writer(&b)
    let hdr = &Header {
        name: "file.txt",
        uid: 1 << 21,
        size: data.length() as int64,
        mod_time: time::now().round(time::SECOND),
        pax_records: { "uid": "2097152" },
        format: FORMAT_PAX,
        typeflag: TYPE_REG,
    }
    {
        let err = tw.write_header(hdr)
        if err != nil {
            t.common.fatalf("tw.WriteHeader: %v", err)
        }
    }
    {
        let (_, err) = tw.write(data)
        if err != nil {
            t.common.fatalf("tw.Write: %v", err)
        }
    }
    {
        let err = tw.close()
        if err != nil {
            t.common.fatalf("tw.Close: %v", err)
        }
    }
    let mutable tr = new_reader(&b)
    let (r_hdr, mutable err) = tr.next()
    if err != nil {
        t.common.fatalf("tr.Next: %v", err)
    }
    if not reflect::deep_equal(r_hdr, hdr) {
        t.common.errorf("Header mismatch.\n got %+v\nwant %+v", r_hdr, hdr)
    }
    let mutable r_data: [byte] = nil
    (r_data, err) = io::read_all(tr)
    if err != nil {
        t.common.fatalf("Read: %v", err)
    }
    if not bytes::equal(r_data, data) {
        t.common.errorf("Data mismatch.\n got %q\nwant %q", r_data, data)
    }
}

struct HeaderRoundTripTest {
    h: &Header,
    fm: fs::FileMode,
}

export function test_header_round_trip(mutable t: &testing::T) {
    let vectors: [HeaderRoundTripTest] = [HeaderRoundTripTest { h: &Header { name: "test.txt", mode: 0o644, size: 12, mod_time: time::unix(1360600916, 0), typeflag: TYPE_REG }, fm: 0o644 }, HeaderRoundTripTest { h: &Header { name: "link.txt", mode: 0o777, size: 0, mod_time: time::unix(1360600852, 0), typeflag: TYPE_SYMLINK }, fm: 0o777 | fs::MODE_SYMLINK }, HeaderRoundTripTest { h: &Header { name: "dev/null", mode: 0o666, size: 0, mod_time: time::unix(1360578951, 0), typeflag: TYPE_CHAR }, fm: 0o666 | fs::MODE_DEVICE | fs::MODE_CHAR_DEVICE }, HeaderRoundTripTest { h: &Header { name: "dev/sda", mode: 0o660, size: 0, mod_time: time::unix(1360578954, 0), typeflag: TYPE_BLOCK }, fm: 0o660 | fs::MODE_DEVICE }, HeaderRoundTripTest { h: &Header { name: "dir/", mode: 0o755, size: 0, mod_time: time::unix(1360601116, 0), typeflag: TYPE_DIR }, fm: 0o755 | fs::MODE_DIR }, HeaderRoundTripTest { h: &Header { name: "dev/initctl", mode: 0o600, size: 0, mod_time: time::unix(1360578949, 0), typeflag: TYPE_FIFO }, fm: 0o600 | fs::MODE_NAMED_PIPE }, HeaderRoundTripTest { h: &Header { name: "bin/su", mode: 0o755 | C_ISUID, size: 23232, mod_time: time::unix(1355405093, 0), typeflag: TYPE_REG }, fm: 0o755 | fs::MODE_SETUID }, HeaderRoundTripTest { h: &Header { name: "group.txt", mode: 0o750 | C_ISGID, size: 0, mod_time: time::unix(1360602346, 0), typeflag: TYPE_REG }, fm: 0o750 | fs::MODE_SETGID }, HeaderRoundTripTest { h: &Header { name: "sticky.txt", mode: 0o600 | C_ISVTX, size: 7, mod_time: time::unix(1360602540, 0), typeflag: TYPE_REG }, fm: 0o600 | fs::MODE_STICKY }, HeaderRoundTripTest { h: &Header {
        name: "hard.txt",
        mode: 0o644,
        size: 0,
        linkname: "file.txt",
        mod_time: time::unix(1360600916, 0),
        typeflag: TYPE_LINK,
    }, fm: 0o644 }, HeaderRoundTripTest { h: &Header {
        name: "info.txt",
        mode: 0o600,
        size: 0,
        uid: 1000,
        gid: 1000,
        mod_time: time::unix(1360602540, 0),
        uname: "slartibartfast",
        gname: "users",
        typeflag: TYPE_REG,
    }, fm: 0o600 }]
    for (i, v) in vectors {
        let fi = v.h.file_info()
        let (h2, err) = file_info_header(fi, "")
        if err != nil {
            t.common.error(err)
            continue
        }
        if strings::contains(fi.name(), "/") {
            t.common.errorf("FileInfo of %q contains slash: %q", v.h.name, fi.name())
        }
        let mutable name = path::base(v.h.name)
        if fi.is_dir() {
            name += "/"
        }
        {
            let got = h2.name
            let want = name
            if got != want {
                t.common.errorf("i=%d: Name: got %v, want %v", i, got, want)
            }
        }
        {
            let got = h2.size
            let want = v.h.size
            if got != want {
                t.common.errorf("i=%d: Size: got %v, want %v", i, got, want)
            }
        }
        {
            let got = h2.uid
            let want = v.h.uid
            if got != want {
                t.common.errorf("i=%d: Uid: got %d, want %d", i, got, want)
            }
        }
        {
            let got = h2.gid
            let want = v.h.gid
            if got != want {
                t.common.errorf("i=%d: Gid: got %d, want %d", i, got, want)
            }
        }
        {
            let got = h2.uname
            let want = v.h.uname
            if got != want {
                t.common.errorf("i=%d: Uname: got %q, want %q", i, got, want)
            }
        }
        {
            let got = h2.gname
            let want = v.h.gname
            if got != want {
                t.common.errorf("i=%d: Gname: got %q, want %q", i, got, want)
            }
        }
        {
            let got = h2.linkname
            let want = v.h.linkname
            if got != want {
                t.common.errorf("i=%d: Linkname: got %v, want %v", i, got, want)
            }
        }
        {
            let got = h2.typeflag
            let want = v.h.typeflag
            if got != want {
                t.common.logf("%#v %#v", v.h, fi.sys())
                t.common.errorf("i=%d: Typeflag: got %q, want %q", i, got, want)
            }
        }
        {
            let got = h2.mode
            let want = v.h.mode
            if got != want {
                t.common.errorf("i=%d: Mode: got %o, want %o", i, got, want)
            }
        }
        {
            let got = fi.mode()
            let want = v.fm
            if got != want {
                t.common.errorf("i=%d: fi.Mode: got %o, want %o", i, got, want)
            }
        }
        {
            let got = h2.access_time
            let want = v.h.access_time
            if got != want {
                t.common.errorf("i=%d: AccessTime: got %v, want %v", i, got, want)
            }
        }
        {
            let got = h2.change_time
            let want = v.h.change_time
            if got != want {
                t.common.errorf("i=%d: ChangeTime: got %v, want %v", i, got, want)
            }
        }
        {
            let got = h2.mod_time
            let want = v.h.mod_time
            if got != want {
                t.common.errorf("i=%d: ModTime: got %v, want %v", i, got, want)
            }
        }
        {
            let (sysh, ok) = try_as<&Header>(fi.sys())
            if not ok or sysh != v.h {
                t.common.errorf("i=%d: Sys didn't return original *Header", i)
            }
        }
    }
}

export function test_header_allowed_formats(mutable t: &testing::T) {
    let vectors: [struct { header: &Header, pax_hdrs: {string: string}, formats: Format }] = [
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header {}, formats: FORMAT_USTAR | FORMAT_PAX | FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { size: 0o77777777777 }, formats: FORMAT_USTAR | FORMAT_PAX | FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { size: 0o77777777777, format: FORMAT_USTAR }, formats: FORMAT_USTAR },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { size: 0o77777777777, format: FORMAT_PAX }, formats: FORMAT_USTAR | FORMAT_PAX },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { size: 0o77777777777, format: FORMAT_GNU }, formats: FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { size: 0o77777777777 + 1 }, pax_hdrs: { PAX_SIZE: "8589934592" }, formats: FORMAT_PAX | FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { size: 0o77777777777 + 1, format: FORMAT_PAX }, pax_hdrs: { PAX_SIZE: "8589934592" }, formats: FORMAT_PAX },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { size: 0o77777777777 + 1, format: FORMAT_GNU }, pax_hdrs: { PAX_SIZE: "8589934592" }, formats: FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { mode: 0o7777777 }, formats: FORMAT_USTAR | FORMAT_PAX | FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { mode: 0o7777777 + 1 }, formats: FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { devmajor: -123 }, formats: FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { devmajor: (1 << 56) - 1 }, formats: FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { devmajor: 1 << 56 }, formats: FORMAT_UNKNOWN },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { devmajor: -1 << 56 }, formats: FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { devmajor: (-1 << 56) - 1 }, formats: FORMAT_UNKNOWN },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { name: "用戶名", devmajor: -1 << 56 }, formats: FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { size: math::MAX_INT64 }, pax_hdrs: { PAX_SIZE: "9223372036854775807" }, formats: FORMAT_PAX | FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { size: math::MIN_INT64 }, pax_hdrs: { PAX_SIZE: "-9223372036854775808" }, formats: FORMAT_UNKNOWN },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { uname: "0123456789abcdef0123456789abcdef" }, formats: FORMAT_USTAR | FORMAT_PAX | FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { uname: "0123456789abcdef0123456789abcdefx" }, pax_hdrs: { PAX_UNAME: "0123456789abcdef0123456789abcdefx" }, formats: FORMAT_PAX },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { name: "foobar" }, formats: FORMAT_USTAR | FORMAT_PAX | FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { name: strings::repeat("a", NAME_SIZE) }, formats: FORMAT_USTAR | FORMAT_PAX | FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { name: strings::repeat("a", NAME_SIZE + 1) }, pax_hdrs: { PAX_PATH: strings::repeat("a", NAME_SIZE + 1) }, formats: FORMAT_PAX | FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { linkname: "用戶名" }, pax_hdrs: { PAX_LINKPATH: "用戶名" }, formats: FORMAT_PAX | FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { linkname: strings::repeat("用戶名\x00", NAME_SIZE) }, pax_hdrs: { PAX_LINKPATH: strings::repeat("用戶名\x00", NAME_SIZE) }, formats: FORMAT_UNKNOWN },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { linkname: "\x00hello" }, pax_hdrs: { PAX_LINKPATH: "\x00hello" }, formats: FORMAT_UNKNOWN },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { uid: 0o7777777 }, formats: FORMAT_USTAR | FORMAT_PAX | FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { uid: 0o7777777 + 1 }, pax_hdrs: { PAX_UID: "2097152" }, formats: FORMAT_PAX | FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { xattrs: nil }, formats: FORMAT_USTAR | FORMAT_PAX | FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { xattrs: { "foo": "bar" } }, pax_hdrs: { PAX_SCHILY_XATTR + "foo": "bar" }, formats: FORMAT_PAX },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { xattrs: { "foo": "bar" }, format: FORMAT_GNU }, pax_hdrs: { PAX_SCHILY_XATTR + "foo": "bar" }, formats: FORMAT_UNKNOWN },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { xattrs: { "用戶名": "\x00hello" } }, pax_hdrs: { PAX_SCHILY_XATTR + "用戶名": "\x00hello" }, formats: FORMAT_PAX },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { xattrs: { "foo=bar": "baz" } }, formats: FORMAT_UNKNOWN },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { xattrs: { "foo": "" } }, pax_hdrs: { PAX_SCHILY_XATTR + "foo": "" }, formats: FORMAT_PAX },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { mod_time: time::unix(0, 0) }, formats: FORMAT_USTAR | FORMAT_PAX | FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { mod_time: time::unix(0o77777777777, 0) }, formats: FORMAT_USTAR | FORMAT_PAX | FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { mod_time: time::unix(0o77777777777 + 1, 0) }, pax_hdrs: { PAX_MTIME: "8589934592" }, formats: FORMAT_PAX | FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { mod_time: time::unix(math::MAX_INT64, 0) }, pax_hdrs: { PAX_MTIME: "9223372036854775807" }, formats: FORMAT_PAX | FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { mod_time: time::unix(math::MAX_INT64, 0), format: FORMAT_USTAR }, pax_hdrs: { PAX_MTIME: "9223372036854775807" }, formats: FORMAT_UNKNOWN },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { mod_time: time::unix(-1, 0) }, pax_hdrs: { PAX_MTIME: "-1" }, formats: FORMAT_PAX | FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { mod_time: time::unix(1, 500) }, pax_hdrs: { PAX_MTIME: "1.0000005" }, formats: FORMAT_USTAR | FORMAT_PAX | FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { mod_time: time::unix(1, 0) }, formats: FORMAT_USTAR | FORMAT_PAX | FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { mod_time: time::unix(1, 0), format: FORMAT_PAX }, formats: FORMAT_USTAR | FORMAT_PAX },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { mod_time: time::unix(1, 500), format: FORMAT_USTAR }, pax_hdrs: { PAX_MTIME: "1.0000005" }, formats: FORMAT_USTAR },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { mod_time: time::unix(1, 500), format: FORMAT_PAX }, pax_hdrs: { PAX_MTIME: "1.0000005" }, formats: FORMAT_PAX },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { mod_time: time::unix(1, 500), format: FORMAT_GNU }, pax_hdrs: { PAX_MTIME: "1.0000005" }, formats: FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { mod_time: time::unix(-1, 500) }, pax_hdrs: { PAX_MTIME: "-0.9999995" }, formats: FORMAT_PAX | FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { mod_time: time::unix(-1, 500), format: FORMAT_GNU }, pax_hdrs: { PAX_MTIME: "-0.9999995" }, formats: FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { access_time: time::unix(0, 0) }, pax_hdrs: { PAX_ATIME: "0" }, formats: FORMAT_PAX | FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { access_time: time::unix(0, 0), format: FORMAT_USTAR }, pax_hdrs: { PAX_ATIME: "0" }, formats: FORMAT_UNKNOWN },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { access_time: time::unix(0, 0), format: FORMAT_PAX }, pax_hdrs: { PAX_ATIME: "0" }, formats: FORMAT_PAX },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { access_time: time::unix(0, 0), format: FORMAT_GNU }, pax_hdrs: { PAX_ATIME: "0" }, formats: FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { access_time: time::unix(-123, 0) }, pax_hdrs: { PAX_ATIME: "-123" }, formats: FORMAT_PAX | FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { access_time: time::unix(-123, 0), format: FORMAT_PAX }, pax_hdrs: { PAX_ATIME: "-123" }, formats: FORMAT_PAX },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { change_time: time::unix(123, 456) }, pax_hdrs: { PAX_CTIME: "123.000000456" }, formats: FORMAT_PAX | FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { change_time: time::unix(123, 456), format: FORMAT_USTAR }, pax_hdrs: { PAX_CTIME: "123.000000456" }, formats: FORMAT_UNKNOWN },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { change_time: time::unix(123, 456), format: FORMAT_GNU }, pax_hdrs: { PAX_CTIME: "123.000000456" }, formats: FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { change_time: time::unix(123, 456), format: FORMAT_PAX }, pax_hdrs: { PAX_CTIME: "123.000000456" }, formats: FORMAT_PAX },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { name: "foo/", typeflag: TYPE_DIR }, formats: FORMAT_USTAR | FORMAT_PAX | FORMAT_GNU },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { name: "foo/", typeflag: TYPE_REG }, formats: FORMAT_UNKNOWN },
        struct { header: &Header, pax_hdrs: {string: string}, formats: Format } { header: &Header { name: "foo/", typeflag: TYPE_SYMLINK }, formats: FORMAT_USTAR | FORMAT_PAX | FORMAT_GNU }
    ]
    for (i, v) in vectors {
        let (formats, pax_hdrs, err) = v.header.allowed_formats()
        if formats != v.formats {
            t.common.errorf("test %d, allowedFormats(): got %v, want %v", i, formats, v.formats)
        }
        if formats & FORMAT_PAX > 0 and not maps::equal(pax_hdrs, v.pax_hdrs) and not (pax_hdrs.length() == 0 and v.pax_hdrs.length() == 0) {
            t.common.errorf("test %d, allowedFormats():\ngot  %v\nwant %s", i, pax_hdrs, v.pax_hdrs)
        }
        if formats != FORMAT_UNKNOWN and err != nil {
            t.common.errorf("test %d, unexpected error: %v", i, err)
        }
        if formats == FORMAT_UNKNOWN and err == nil {
            t.common.errorf("test %d, got nil-error, want non-nil error", i)
        }
    }
}

export function benchmark(mutable b: &testing::B) {
    struct File {
        hdr: &Header,
        body: [byte],
    }
    let vectors: [struct { label: string, files: [File] }] = [struct { label: string, files: [File] } { label: "USTAR", files: [File { hdr: &Header { name: "bar", mode: 0o640, size: 3 as int64 }, body: "foo" as [byte] }, File { hdr: &Header { name: "world", mode: 0o640, size: 5 as int64 }, body: "hello" as [byte] }] }, struct { label: string, files: [File] } { label: "GNU", files: [File { hdr: &Header { name: "bar", mode: 0o640, size: 3 as int64, devmajor: -1 }, body: "foo" as [byte] }, File { hdr: &Header { name: "world", mode: 0o640, size: 5 as int64, devmajor: -1 }, body: "hello" as [byte] }] }, struct { label: string, files: [File] } { label: "PAX", files: [File { hdr: &Header { name: "bar", mode: 0o640, size: 3 as int64, xattrs: { "foo": "bar" } }, body: "foo" as [byte] }, File { hdr: &Header { name: "world", mode: 0o640, size: 5 as int64, xattrs: { "foo": "bar" } }, body: "hello" as [byte] }] }]
    b.run("Writer", function(mutable b: &testing::B) {
        for v in vectors {
            b.run(v.label, function(mutable b: &testing::B) {
                b.report_allocs()
                {
                    let mutable i = 0
                    while i < b.n {
                        let mutable tw = new_writer(io::discard)
                        for file in v.files {
                            {
                                let err = tw.write_header(file.hdr)
                                if err != nil {
                                    b.common.errorf("unexpected WriteHeader error: %v", err)
                                }
                            }
                            {
                                let (_, err) = tw.write(file.body)
                                if err != nil {
                                    b.common.errorf("unexpected Write error: %v", err)
                                }
                            }
                        }
                        {
                            let err = tw.close()
                            if err != nil {
                                b.common.errorf("unexpected Close error: %v", err)
                            }
                        }
                        i += 1
                    }
                }
            })
        }
    })
    b.run("Reader", function(mutable b: &testing::B) {
        for v in vectors {
            let mutable buf = bytes::Buffer {}
            let mutable r = bytes::Reader {}
            let mutable tw = new_writer(&buf)
            for file in v.files {
                tw.write_header(file.hdr)
                tw.write(file.body)
            }
            tw.close()
            b.run(v.label, function(mutable b: &testing::B) {
                b.report_allocs()
                {
                    let mutable i = 0
                    while i < b.n {
                        r.reset(buf.bytes())
                        let mutable tr = new_reader(&r)
                        {
                            let (_, err) = tr.next()
                            if err != nil {
                                b.common.errorf("unexpected Next error: %v", err)
                            }
                        }
                        {
                            let (_, err) = io::copy(io::discard, tr)
                            if err != nil {
                                b.common.errorf("unexpected Copy error : %v", err)
                            }
                        }
                        i += 1
                    }
                }
            })
        }
    })
}

struct FileInfoNames_inner {}

export function (f: &FileInfoNames_inner).name() -> string {
    return "tmp"
}

export function (f: &FileInfoNames_inner).size() -> int64 {
    return 0
}

export function (f: &FileInfoNames_inner).mode() -> fs::FileMode {
    return 0o777
}

export function (f: &FileInfoNames_inner).mod_time() -> time::Time {
    return time::Time {}
}

export function (f: &FileInfoNames_inner).is_dir() -> boolean {
    return false
}

export function (f: &FileInfoNames_inner).sys() -> any {
    return nil
}

export function (f: &FileInfoNames_inner).uname() -> (string, Error) {
    return ("Uname", nil)
}

export function (f: &FileInfoNames_inner).gname() -> (string, Error) {
    return ("Gname", nil)
}

export function test_file_info_header_use_file_info_names(mutable t: &testing::T) {
    let info = &FileInfoNames_inner {}
    let (header, err) = file_info_header(info, "")
    if err != nil {
        t.common.fatal(err)
    }
    if header.uname != "Uname" {
        t.common.fatalf("header.Uname: got %s, want %s", header.uname, "Uname")
    }
    if header.gname != "Gname" {
        t.common.fatalf("header.Gname: got %s, want %s", header.gname, "Gname")
    }
}
