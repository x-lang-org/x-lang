// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Tests that involve both reading and writing.

// Translated from go1.27.5 src/archive/zip/zip_test.go
module zip

import bytes
import cmp
import errors
import fmt
import hash
import internal.testenv
import io
import math.bits
import slices
import strings
import testing
import time

export function test_over65k_files(mutable t: &testing::T) {
    if testing::short() and testenv::builder() == "" {
        t.common.skip("skipping in short mode")
    }
    let mutable buf = &strings::Builder {}
    let mutable w = new_writer(buf)
    const N_FILES = (1 << 16) + 42
    {
        let mutable i = 0
        while i < N_FILES {
            let (_, err) = w.create_header(&FileHeader { name: fmt::sprintf("%d.dat", i), method: STORE })
            if err != nil {
                t.common.fatalf("creating file %d: %v", i, err)
            }
            i += 1
        }
    }
    {
        let err = w.close()
        if err != nil {
            t.common.fatalf("Writer.Close: %v", err)
        }
    }
    let s = buf.string()
    let (zr, err) = new_reader(strings::new_reader(s), s.length() as int64)
    if err != nil {
        t.common.fatalf("NewReader: %v", err)
    }
    {
        let got = zr.file.length()
        if got != N_FILES {
            t.common.fatalf("File contains %d files, want %d", got, N_FILES)
        }
    }
    {
        let mutable i = 0
        while i < N_FILES {
            let want = fmt::sprintf("%d.dat", i)
            if zr.file[i].file_header.name != want {
                t.common.fatalf("File(%d) = %q, want %q", i, zr.file[i].file_header.name, want)
            }
            i += 1
        }
    }
}

export function test_mod_time(mutable t: &testing::T) {
    let test_time = time::date(2009, time::NOVEMBER, 10, 23, 45, 58, 0, time::utc)
    let mutable fh = &FileHeader {}
    fh.set_mod_time(test_time)
    let out_time = fh.mod_time()
    if not out_time.equal(test_time) {
        t.common.errorf("times don't match: got %s, want %s", out_time, test_time)
    }
}

function test_header_round_trip(mutable fh: &FileHeader, want_uncompressed_size: uint32, want_uncompressed_size64: uint64, mutable t: &testing::T) {
    let fi = fh.file_info()
    let (fh2, err) = file_info_header(fi)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let got = fh2.name
        let want = fh.name
        if got != want {
            t.common.errorf("Name: got %s, want %s\n", got, want)
        }
    }
    {
        let got = fh2.uncompressed_size
        let want = want_uncompressed_size
        if got != want {
            t.common.errorf("UncompressedSize: got %d, want %d\n", got, want)
        }
    }
    {
        let got = fh2.uncompressed_size64
        let want = want_uncompressed_size64
        if got != want {
            t.common.errorf("UncompressedSize64: got %d, want %d\n", got, want)
        }
    }
    {
        let got = fh2.modified_time
        let want = fh.modified_time
        if got != want {
            t.common.errorf("ModifiedTime: got %d, want %d\n", got, want)
        }
    }
    {
        let got = fh2.modified_date
        let want = fh.modified_date
        if got != want {
            t.common.errorf("ModifiedDate: got %d, want %d\n", got, want)
        }
    }
    {
        let (sysfh, ok) = try_as<&FileHeader>(fi.sys())
        if not ok and sysfh != fh {
            t.common.errorf("Sys didn't return original *FileHeader")
        }
    }
}

export function test_file_header_round_trip(t: &testing::T) {
    let fh = &FileHeader { name: "foo.txt", uncompressed_size: 987654321, modified_time: 1234, modified_date: 5678 }
    test_header_round_trip(fh, fh.uncompressed_size, fh.uncompressed_size as uint64, t)
}

export function test_file_header_round_trip64(t: &testing::T) {
    let fh = &FileHeader { name: "foo.txt", uncompressed_size64: 9876543210, modified_time: 1234, modified_date: 5678 }
    test_header_round_trip(fh, UINT32MAX, fh.uncompressed_size64, t)
}

export function test_file_header_round_trip_modified(mutable t: &testing::T) {
    let mutable fh = &FileHeader {
        name: "foo.txt",
        uncompressed_size: 987654321,
        modified: time::now().local(),
        modified_time: 1234,
        modified_date: 5678,
    }
    let fi = fh.file_info()
    let (fh2, err) = file_info_header(fi)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let got = fh2.modified
        let want = fh.modified.utc()
        if got != want {
            t.common.errorf("Modified: got %s, want %s\n", got, want)
        }
    }
    {
        let got = fi.mod_time()
        let want = fh.modified.utc()
        if got != want {
            t.common.errorf("Modified: got %s, want %s\n", got, want)
        }
    }
}

export function test_file_header_round_trip_without_modified(mutable t: &testing::T) {
    let mutable fh = &FileHeader { name: "foo.txt", uncompressed_size: 987654321, modified_time: 1234, modified_date: 5678 }
    let fi = fh.file_info()
    let (mutable fh2, err) = file_info_header(fi)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let got = fh2.mod_time()
        let want = fh.mod_time()
        if got != want {
            t.common.errorf("Modified: got %s, want %s\n", got, want)
        }
    }
    {
        let got = fi.mod_time()
        let want = fh.mod_time()
        if got != want {
            t.common.errorf("Modified: got %s, want %s\n", got, want)
        }
    }
}

struct RepeatedByte {
    off: int64,
    b: byte,
    n: int64,
}

// RleBuffer is a run-length-encoded byte buffer.
// It's an io.Writer (like a bytes.Buffer) and also an io.ReaderAt,
// allowing random-access reads.
struct RleBuffer {
    buf: [RepeatedByte],
}

export function (mutable r: &RleBuffer).size() -> int64 {
    if r.buf.length() == 0 {
        return 0
    }
    let last = &r.buf[r.buf.length() - 1]
    return last.off + last.n
}

export function (mutable r: &RleBuffer).write(p: [byte]) -> (integer, Error) {
    let mutable rp: &RepeatedByte = nil
    if r.buf.length() > 0 {
        rp = &r.buf[r.buf.length() - 1]
        {
            let last_byte = rp.b
            if p.length() > 0 and p[0] == last_byte {
                if bytes::count(p, [last_byte]) == p.length() {
                    rp.n += p.length() as int64
                    return (p.length(), nil)
                }
            }
        }
    }
    for b in p {
        if rp == nil or rp.b != b {
            r.buf = r.buf.appending(RepeatedByte { off: r.size(), b: b, n: 1 })
            rp = &r.buf[r.buf.length() - 1]
        } else {
            rp.n += 1
        }
    }
    return (p.length(), nil)
}

function memset(mutable a: [byte], b: byte) {
    if a.length() == 0 {
        return
    }
    a[0] = b
    {
        let mutable i = 1
        let l = a.length()
        while i < l {
            a[i..].copy_from(a[..<i])
            i *= 2
        }
    }
}

export function (r: &RleBuffer).read_at(p: [byte], off: int64) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if p.length() == 0 {
        return (n, err)
    }
    let (skip_parts, _) = slices::binary_search_func(r.buf, off, function(rb: RepeatedByte, off: int64) -> integer {
        return cmp::compare(rb.off + rb.n, off)
    })
    let parts = r.buf[skip_parts..]
    if parts.length() > 0 {
        let mutable skip_bytes = off - parts[0].off
        for part in parts {
            let repeat = min(part.n - skip_bytes, (p.length() - n) as int64) as integer
            memset(p[n..<n + repeat], part.b)
            n += repeat
            if n == p.length() {
                return (n, err)
            }
            skip_bytes = 0
        }
    }
    if n != p.length() {
        err = io::err_unexpected_eof
    }
    return (n, err)
}

// Just testing the rleBuffer used in the Zip64 test above. Not used by the zip code.
export function test_rle_buffer(mutable t: &testing::T) {
    let mutable b = &RleBuffer {}
    let mutable all: [byte] = nil
    let writes = ["abcdeee", "eeeeeee", "eeeefghaaiii"]
    for w in writes {
        b.write(w as [byte])
        all = all.extend(w)
    }
    if b.buf.length() != 10 {
        t.common.fatalf("len(b.buf) = %d; want 10", b.buf.length())
    }
    {
        let mutable i = 0
        while i < all.length() {
            {
                let mutable j = 0
                while j < all.length() - i {
                    let buf = ([byte])::with_length(j)
                    let (n, err) = b.read_at(buf, i as int64)
                    if err != nil or n != buf.length() {
                        t.common.errorf("ReadAt(%d, %d) = %d, %v; want %d, nil", i, j, n, err, buf.length())
                    }
                    if not bytes::equal(buf, all[i..<i + j]) {
                        t.common.errorf("ReadAt(%d, %d) = %q; want %q", i, j, buf, all[i..<i + j])
                    }
                    j += 1
                }
            }
            i += 1
        }
    }
}

// FakeHash32 is a dummy Hash32 that always returns 0.
struct FakeHash32 {
    export hash32: hash::Hash32,
}

export function (self_recv: FakeHash32).block_size() -> integer {
    return self_recv.hash32.block_size()
}

export function (self_recv: FakeHash32).reset() {
    self_recv.hash32.reset()
}

export function (self_recv: FakeHash32).size() -> integer {
    return self_recv.hash32.size()
}

export function (self_recv: FakeHash32).sum(b: [byte]) -> [byte] {
    return self_recv.hash32.sum(b)
}

export function (FakeHash32).write(p: [byte]) -> (integer, Error) {
    return (p.length(), nil)
}

export function (FakeHash32).sum32() -> uint32 {
    return 0
}

export function test_zip64(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("slow test; skipping")
    }
    t.parallel()
    const SIZE = 1 << 32
    let buf = test_zip64_inner(t, SIZE)
    test_zip64_directory_record_length(buf, t)
}

export function test_zip64_edge_case(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("slow test; skipping")
    }
    t.parallel()
    // Test a zip file with uncompressed size 0xFFFFFFFF.
    // That's the magic marker for a 64-bit file, so even though
    // it fits in a 32-bit field we must use the 64-bit field.
    // Go 1.5 and earlier got this wrong,
    // writing an invalid zip file.
    const SIZE = (1 << 32) - 1 - ("END\n".length() as int64)
    let buf = test_zip64_inner(t, SIZE)
    test_zip64_directory_record_length(buf, t)
}

// Tests that we generate a zip64 file if the directory at offset
// 0xFFFFFFFF, but not before.
export function test_zip64_directory_offset(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping in short mode")
    }
    t.parallel()
    const FILENAME = "huge.txt"
    let gen = function(want_off: uint64) -> (&Writer) -> unit {
        return function(mutable w: &Writer) {
            w.test_hook_close_size_offset = function(size: uint64, off: uint64) {
                if off != want_off {
                    t.common.errorf("central directory offset = %d (%x); want %d", off, off, want_off)
                }
            }
            let (f, err) = w.create_header(&FileHeader { name: FILENAME, method: STORE })
            if err != nil {
                t.common.fatal(err)
            }
            (assert_as<&FileWriter>(f)).crc32 = FakeHash32 {}
            let size = want_off - FILE_HEADER_LEN - (FILENAME.length() as uint64) - DATA_DESCRIPTOR_LEN
            {
                let (_, err) = io::copy_n(f, Zeros {}, size as int64)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            {
                let err = w.close()
                if err != nil {
                    t.common.fatal(err)
                }
            }
        }
    }
    t.run("uint32max-2_NoZip64", function(mutable t: &testing::T) {
        t.parallel()
        if generates_zip64(t, gen(0xfffffffe)) {
            t.common.error("unexpected zip64")
        }
    })
    t.run("uint32max-1_Zip64", function(mutable t: &testing::T) {
        t.parallel()
        if not generates_zip64(t, gen(0xffffffff)) {
            t.common.error("expected zip64")
        }
    })
}

// At 16k records, we need to generate a zip64 file.
export function test_zip64_many_records(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping in short mode")
    }
    t.parallel()
    let gen = function(num_rec: integer) -> (&Writer) -> unit {
        return function(mutable w: &Writer) {
            {
                let mutable i = 0
                while i < num_rec {
                    let (_, err) = w.create_header(&FileHeader { name: "a.txt", method: STORE })
                    if err != nil {
                        t.common.fatal(err)
                    }
                    i += 1
                }
            }
            {
                let err = w.close()
                if err != nil {
                    t.common.fatal(err)
                }
            }
        }
    }
    t.run("uint16max-1_NoZip64", function(mutable t: &testing::T) {
        t.parallel()
        if generates_zip64(t, gen(0xfffe)) {
            t.common.error("unexpected zip64")
        }
    })
    t.run("uint16max_Zip64", function(mutable t: &testing::T) {
        t.parallel()
        if not generates_zip64(t, gen(0xffff)) {
            t.common.error("expected zip64")
        }
    })
}

// SuffixSaver is an io.Writer & io.ReaderAt that remembers the last 0
// to 'keep' bytes of data written to it. Call Suffix to get the
// suffix bytes.
struct SuffixSaver {
    keep: integer,
    buf: [byte],
    start: integer,
    size_field: int64,
}

export function (ss: &SuffixSaver).size() -> int64 {
    return ss.size_field
}

let err_discarded_bytes = errors::new("ReadAt of discarded bytes")

export function (mutable ss: &SuffixSaver).read_at(p: [byte], off: int64) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let back = ss.size_field - off
    if back > ss.keep as int64 {
        return (0, err_discarded_bytes)
    }
    let suf = ss.suffix()
    n = p.copy_from(suf[suf.length() - (back as integer)..])
    if n != p.length() {
        err = io::eof
    }
    return (n, err)
}

export function (ss: &SuffixSaver).suffix() -> [byte] {
    if ss.buf.length() < ss.keep {
        return ss.buf
    }
    let buf = ([byte])::with_length(ss.keep)
    let n = buf.copy_from(ss.buf[ss.start..])
    buf[n..].copy_from(ss.buf[..])
    return buf
}

export function (mutable ss: &SuffixSaver).write(mutable p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let err: Error = nil
    n = p.length()
    ss.size_field += p.length() as int64
    if ss.buf.length() < ss.keep {
        let space = ss.keep - ss.buf.length()
        let mutable add = p.length()
        if add > space {
            add = space
        }
        ss.buf = ss.buf.extend(p[..<add])
        p = p[add..]
    }
    while p.length() > 0 {
        let n = ss.buf[ss.start..].copy_from(p)
        p = p[n..]
        ss.start += n
        if ss.start == ss.keep {
            ss.start = 0
        }
    }
    return (n, err)
}

// generates_zip64 reports whether f wrote a zip64 file.
// f is also responsible for closing w.
function generates_zip64(t: &testing::T, f: (&Writer) -> unit) -> boolean {
    let ss = &SuffixSaver { keep: 10 << 20 }
    let w = new_writer(ss)
    f(w)
    return suffix_is_zip64(t, ss)
}

interface SizedReaderAt extends io::ReaderAt {
    function size() -> int64
}

function suffix_is_zip64(mutable t: &testing::T, zip: SizedReaderAt) -> boolean {
    let mutable d = ([byte])::with_length(1024)
    {
        let (_, err) = zip.read_at(d, zip.size() - (d.length() as int64))
        if err != nil {
            t.common.fatalf("ReadAt: %v", err)
        }
    }
    let sig_off = find_signature_in_block(d)
    if sig_off == -1 {
        t.common.errorf("failed to find signature in block")
        return false
    }
    let (dir_off, err) = find_directory64_end(zip, zip.size() - (d.length() as int64) + (sig_off as int64))
    if err != nil {
        t.common.fatalf("findDirectory64End: %v", err)
    }
    if dir_off == -1 {
        return false
    }
    d = ([byte])::with_length(DIRECTORY64_END_LEN)
    {
        let (_, err) = zip.read_at(d, dir_off)
        if err != nil {
            t.common.fatalf("ReadAt(off=%d): %v", dir_off, err)
        }
    }
    let mutable b = d as ReadBuf
    {
        let sig = b.uint32()
        if sig != DIRECTORY64_END_SIGNATURE {
            return false
        }
    }
    let size = b.uint64()
    if size != DIRECTORY64_END_LEN - 12 {
        t.common.errorf("expected length of %d, got %d", DIRECTORY64_END_LEN - 12, size)
    }
    return true
}

// Zip64 is required if the total size of the records is uint32max.
export function test_zip64_large_directory(mutable t: &testing::T) {
    if testenv::cpu_is_slow() {
        t.common.skip("too slow")
    }
    if testing::short() {
        t.common.skip("skipping in short mode")
    }
    if bits::UINT_SIZE == 32 {
        t.common.skip("skipping on 32-bit platforms")
    }
    t.parallel()
    let gen = function(want_len: int64) -> (&Writer) -> unit {
        return function(mutable w: &Writer) {
            w.test_hook_close_size_offset = function(size: uint64, off: uint64) {
                if size != want_len as uint64 {
                    t.common.errorf("Close central directory size = %d; want %d", size, want_len)
                }
            }
            let uint16string = strings::repeat(".", UINT16MAX)
            let mutable remain = want_len
            while remain > 0 {
                let mutable comment_len = (UINT16MAX as integer) - DIRECTORY_HEADER_LEN - 1
                let mutable this_rec_len = DIRECTORY_HEADER_LEN + (UINT16MAX as integer) + comment_len
                if this_rec_len as int64 > remain {
                    let remove = this_rec_len - (remain as integer)
                    comment_len -= remove
                    this_rec_len -= remove
                }
                remain -= this_rec_len as int64
                let (f, err) = w.create_header(&FileHeader { name: uint16string, comment: uint16string[..<comment_len] })
                if err != nil {
                    t.common.fatalf("CreateHeader: %v", err)
                }
                (assert_as<&FileWriter>(f)).crc32 = FakeHash32 {}
            }
            {
                let err = w.close()
                if err != nil {
                    t.common.fatalf("Close: %v", err)
                }
            }
        }
    }
    t.run("uint32max-1_NoZip64", function(mutable t: &testing::T) {
        t.parallel()
        let mutable buf = &RleBuffer {}
        let w = new_writer(buf)
        gen(UINT32MAX - 1)(w)
        if suffix_is_zip64(t, buf) {
            t.common.error("unexpected zip64")
        }
        {
            let (_, err) = new_reader(buf, buf.size())
            if err != nil {
                t.common.errorf("NewReader: %v", err)
            }
        }
    })
    t.run("uint32max_HasZip64", function(mutable t: &testing::T) {
        t.parallel()
        let mutable buf = &RleBuffer {}
        let w = new_writer(buf)
        gen(UINT32MAX)(w)
        if not suffix_is_zip64(t, buf) {
            t.common.error("expected zip64")
        }
        {
            let (_, err) = new_reader(buf, buf.size())
            if err != nil {
                t.common.errorf("NewReader: %v", err)
            }
        }
    })
}

function test_zip64_inner(t: testing::TB, size: int64) -> &RleBuffer {
    const CHUNK_SIZE = 1024
    let chunks = (size / CHUNK_SIZE) as integer
    let mutable buf = &RleBuffer {}
    let mutable w = new_writer(buf)
    let (f, mutable err) = w.create_header(&FileHeader { name: "huge.txt", method: STORE })
    if err != nil {
        t.fatal(err)
    }
    (assert_as<&FileWriter>(f)).crc32 = FakeHash32 {}
    let mutable chunk = ([byte])::with_length(CHUNK_SIZE)
    for i in 0..<chunk.length() {
        chunk[i] = '.'
    }
    {
        let mutable i = 0
        while i < chunks {
            let (_, err) = f.write(chunk)
            if err != nil {
                t.fatal("write chunk:", err)
            }
            i += 1
        }
    }
    {
        let frag = (size % CHUNK_SIZE) as integer
        if frag > 0 {
            let (_, err) = f.write(chunk[..<frag])
            if err != nil {
                t.fatal("write chunk:", err)
            }
        }
    }
    let end = "END\n" as [byte]
    (_, err) = f.write(end)
    if err != nil {
        t.fatal("write end:", err)
    }
    {
        let err = w.close()
        if err != nil {
            t.fatal(err)
        }
    }
    let mutable r: &Reader = nil
    (r, err) = new_reader(buf, buf.size())
    if err != nil {
        t.fatal("reader:", err)
    }
    let mutable f0 = r.file[0]
    let mutable rc: io::ReadCloser = nil
    (rc, err) = f0.open()
    if err != nil {
        t.fatal("opening:", err)
    }
    (assert_as<&ChecksumReader>(rc)).hash = FakeHash32 {}
    {
        let mutable i = 0
        while i < chunks {
            let (_, err) = io::read_full(rc, chunk)
            if err != nil {
                t.fatal("read:", err)
            }
            i += 1
        }
    }
    {
        let frag = (size % CHUNK_SIZE) as integer
        if frag > 0 {
            let (_, err) = io::read_full(rc, chunk[..<frag])
            if err != nil {
                t.fatal("read:", err)
            }
        }
    }
    let mutable got_end: [byte] = nil
    (got_end, err) = io::read_all(rc)
    if err != nil {
        t.fatal("read end:", err)
    }
    if not bytes::equal(got_end, end) {
        t.errorf("End of zip64 archive %q, want %q", got_end, end)
    }
    err = rc.close()
    if err != nil {
        t.fatal("closing:", err)
    }
    if size + ("END\n".length() as int64) >= (1 << 32) - 1 {
        {
            let got = f0.file_header.uncompressed_size
            let want = UINT32MAX as uint32
            if got != want {
                t.errorf("UncompressedSize %#x, want %#x", got, want)
            }
        }
    }
    {
        let got = f0.file_header.uncompressed_size64
        let want = (size as uint64) + (end.length() as uint64)
        if got != want {
            t.errorf("UncompressedSize64 %#x, want %#x", got, want)
        }
    }
    return buf
}

// Issue 9857
function test_zip64_directory_record_length(buf: &RleBuffer, mutable t: &testing::T) {
    if not suffix_is_zip64(t, buf) {
        t.common.fatal("not a zip64")
    }
}

function test_valid_header(h: &FileHeader, mutable t: &testing::T) {
    let mutable buf = bytes::Buffer {}
    let mutable z = new_writer(&buf)
    let (f, mutable err) = z.create_header(h)
    if err != nil {
        t.common.fatalf("error creating header: %v", err)
    }
    {
        let (_, err) = f.write("hi" as [byte])
        if err != nil {
            t.common.fatalf("error writing content: %v", err)
        }
    }
    {
        let err = z.close()
        if err != nil {
            t.common.fatalf("error closing zip writer: %v", err)
        }
    }
    let b = buf.bytes()
    let mutable zf: &Reader = nil
    (zf, err) = new_reader(bytes::new_reader(b), b.length() as int64)
    if err != nil {
        t.common.fatalf("got %v, expected nil", err)
    }
    let zh = zf.file[0].file_header
    if zh.name != h.name or zh.method != h.method or zh.uncompressed_size64 != "hi".length() as uint64 {
        t.common.fatalf("got %q/%d/%d expected %q/%d/%d", zh.name, zh.method, zh.uncompressed_size64, h.name, h.method, "hi".length())
    }
}

// Issue 4302.
export function test_header_invalid_tag_and_size(t: &testing::T) {
    const TIME_FORMAT = "20060102T150405.000.txt"
    let ts = time::now()
    let filename = ts.format(TIME_FORMAT)
    let mutable h = FileHeader { name: filename, method: DEFLATE, extra: ts.format(time::RFC3339_NANO) as [byte] }
    h.set_mod_time(ts)
    test_valid_header(&h, t)
}

export function test_header_too_short(t: &testing::T) {
    let mutable h = FileHeader { name: "foo.txt", method: DEFLATE, extra: [ZIP64_EXTRA_ID] }
    test_valid_header(&h, t)
}

export function test_header_too_long_err(mutable t: &testing::T) {
    let header_tests: [struct { name: string, extra: [byte], wanterr: Error }] = [struct { name: string, extra: [byte], wanterr: Error } { name: strings::repeat("x", 1 << 16), extra: [], wanterr: err_long_name }, struct { name: string, extra: [byte], wanterr: Error } { name: "long_extra", extra: bytes::repeat([0xff], 1 << 16), wanterr: err_long_extra }]
    let buf = &bytes::Buffer {}
    let mutable w = new_writer(buf)
    for test in header_tests {
        let h = &FileHeader { name: test.name, extra: test.extra }
        let (_, err) = w.create_header(h)
        if err != test.wanterr {
            t.common.errorf("error=%v, want %v", err, test.wanterr)
        }
    }
    {
        let err = w.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
}

export function test_header_ignored_size(t: &testing::T) {
    let mutable h = FileHeader { name: "foo.txt", method: DEFLATE, extra: [
        ZIP64_EXTRA_ID & 0xFF, ZIP64_EXTRA_ID >> 8, 24, 0, 1, 2, 3, 4, 5, 6, 7, 8, 1, 2, 3, 4, 5,
        6, 7, 8, 1, 2, 3, 4, 5, 6, 7, 8, 1, 2, 3, 4, 5, 6, 7, 8
    ] }
    test_valid_header(&h, t)
}

// Issue 4393. It is valid to have an extra data header
// which contains no body.
export function test_zero_length_header(t: &testing::T) {
    let mutable h = FileHeader { name: "extadata.txt", method: DEFLATE, extra: [85, 84, 5, 0, 3, 154, 144, 195, 77, 85, 120, 0, 0] }
    test_valid_header(&h, t)
}

// Just benchmarking how fast the Zip64 test above is. Not related to
// our zip performance, since the test above disabled CRC32 and flate.
export function benchmark_zip64_test(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            test_zip64_inner(b, 1 << 26)
            i += 1
        }
    }
}

export function benchmark_zip64_test_sizes(mutable b: &testing::B) {
    for size in [1 << 12, 1 << 20, 1 << 26] {
        b.run(fmt::sprint(size), function(mutable b: &testing::B) {
            b.run_parallel(function(mutable pb: &testing::PB) {
                while pb.next() {
                    test_zip64_inner(b, size)
                }
            })
        })
    }
}

export function test_suffix_saver(mutable t: &testing::T) {
    const KEEP = 10
    let mutable ss = &SuffixSaver { keep: KEEP }
    ss.write("abc" as [byte])
    {
        let got = ss.suffix() as string
        if got != "abc" {
            t.common.errorf("got = %q; want abc", got)
        }
    }
    ss.write("defghijklmno" as [byte])
    {
        let got = ss.suffix() as string
        if got != "fghijklmno" {
            t.common.errorf("got = %q; want fghijklmno", got)
        }
    }
    {
        let got = ss.size()
        let want = ("abc".length() + "defghijklmno".length()) as int64
        if got != want {
            t.common.errorf("Size = %d; want %d", got, want)
        }
    }
    let buf = ([byte])::with_length(ss.size())
    {
        let mutable off = 0 as int64
        while off < ss.size() {
            {
                let mutable size = 1
                while size <= (ss.size() - off) as integer {
                    let read_buf = buf[..<size]
                    let (n, err) = ss.read_at(read_buf, off)
                    if off < ss.size() - KEEP {
                        if err != err_discarded_bytes {
                            t.common.errorf("off %d, size %d = %v, %v (%q); want errDiscardedBytes", off, size, n, err, read_buf[..<n])
                        }
                        size += 1
                        continue
                    }
                    let want = "abcdefghijklmno"[off..<off + (size as int64)]
                    let got = read_buf[..<n] as string
                    if err != nil or got != want {
                        t.common.errorf("off %d, size %d = %v, %v (%q); want %q", off, size, n, err, got, want)
                    }
                    size += 1
                }
            }
            off += 1
        }
    }
}

struct Zeros {}

export function (Zeros).read(p: [byte]) -> (integer, Error) {
    p.clear()
    return (p.length(), nil)
}
