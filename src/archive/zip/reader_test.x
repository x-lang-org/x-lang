// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/archive/zip/reader_test.go
module zip

import bytes
import encoding.binary
import encoding.hex
import errors
import fmt
import internal.obscuretestdata
import io
import io.fs
import os
import path.filepath
import regexp
import slices
import strings
import testing
import testing.fstest
import time

export struct ZipTest {
    export name: string,
    export source: () -> (io::ReaderAt, int64),
    export comment: string,
    export file: [ZipTestFile],
    export obscured: boolean,
    export error: Error,
}

export struct ZipTestFile {
    export name: string,
    export mode: fs::FileMode,
    export non_utf8: boolean,
    export mod_time: time::Time,
    export modified: time::Time,
    export content_err: Error,
    export content: [byte],
    export file: string,
    export size: uint64,
}

let tests: [ZipTest] = [ZipTest { name: "test.zip", comment: "This is a zipfile comment.", file: [ZipTestFile {
    name: "test.txt",
    content: "This is a test text file.\n" as [byte],
    modified: time::date(2010, 9, 5, 12, 12, 1, 0, time_zone(+10 * time::HOUR)),
    mode: 0o644,
}, ZipTestFile {
    name: "gophercolor16x16.png",
    file: "gophercolor16x16.png",
    modified: time::date(2010, 9, 5, 15, 52, 58, 0, time_zone(+10 * time::HOUR)),
    mode: 0o644,
}] }, ZipTest { name: "test-trailing-junk.zip", comment: "This is a zipfile comment.", file: [ZipTestFile {
    name: "test.txt",
    content: "This is a test text file.\n" as [byte],
    modified: time::date(2010, 9, 5, 12, 12, 1, 0, time_zone(+10 * time::HOUR)),
    mode: 0o644,
}, ZipTestFile {
    name: "gophercolor16x16.png",
    file: "gophercolor16x16.png",
    modified: time::date(2010, 9, 5, 15, 52, 58, 0, time_zone(+10 * time::HOUR)),
    mode: 0o644,
}] }, ZipTest { name: "test-prefix.zip", comment: "This is a zipfile comment.", file: [ZipTestFile {
    name: "test.txt",
    content: "This is a test text file.\n" as [byte],
    modified: time::date(2010, 9, 5, 12, 12, 1, 0, time_zone(+10 * time::HOUR)),
    mode: 0o644,
}, ZipTestFile {
    name: "gophercolor16x16.png",
    file: "gophercolor16x16.png",
    modified: time::date(2010, 9, 5, 15, 52, 58, 0, time_zone(+10 * time::HOUR)),
    mode: 0o644,
}] }, ZipTest { name: "test-baddirsz.zip", comment: "This is a zipfile comment.", file: [ZipTestFile {
    name: "test.txt",
    content: "This is a test text file.\n" as [byte],
    modified: time::date(2010, 9, 5, 12, 12, 1, 0, time_zone(+10 * time::HOUR)),
    mode: 0o644,
}, ZipTestFile {
    name: "gophercolor16x16.png",
    file: "gophercolor16x16.png",
    modified: time::date(2010, 9, 5, 15, 52, 58, 0, time_zone(+10 * time::HOUR)),
    mode: 0o644,
}] }, ZipTest { name: "test-badbase.zip", comment: "This is a zipfile comment.", file: [ZipTestFile {
    name: "test.txt",
    content: "This is a test text file.\n" as [byte],
    modified: time::date(2010, 9, 5, 12, 12, 1, 0, time_zone(+10 * time::HOUR)),
    mode: 0o644,
}, ZipTestFile {
    name: "gophercolor16x16.png",
    file: "gophercolor16x16.png",
    modified: time::date(2010, 9, 5, 15, 52, 58, 0, time_zone(+10 * time::HOUR)),
    mode: 0o644,
}] }, ZipTest { name: "r.zip", source: return_recursive_zip, file: [ZipTestFile {
    name: "r/r.zip",
    content: r_zip_bytes(),
    modified: time::date(2010, 3, 4, 0, 24, 16, 0, time::utc),
    mode: 0o666,
}] }, ZipTest { name: "symlink.zip", file: [ZipTestFile {
    name: "symlink",
    content: "../target" as [byte],
    modified: time::date(2012, 2, 3, 19, 56, 48, 0, time_zone(-2 * time::HOUR)),
    mode: 0o777 | fs::MODE_SYMLINK,
}] }, ZipTest { name: "readme.zip" }, ZipTest { name: "readme.notzip", error: err_format }, ZipTest { name: "dd.zip", file: [ZipTestFile {
    name: "filename",
    content: "This is a test textfile.\n" as [byte],
    modified: time::date(2011, 2, 2, 13, 6, 20, 0, time::utc),
    mode: 0o666,
}] }, ZipTest { name: "winxp.zip", file: [ZipTestFile {
    name: "hello",
    content: "world \r\n" as [byte],
    modified: time::date(2011, 12, 8, 10, 4, 24, 0, time::utc),
    mode: 0o666,
}, ZipTestFile {
    name: "dir/bar",
    content: "foo \r\n" as [byte],
    modified: time::date(2011, 12, 8, 10, 4, 50, 0, time::utc),
    mode: 0o666,
}, ZipTestFile {
    name: "dir/empty/",
    content: [],
    modified: time::date(2011, 12, 8, 10, 8, 6, 0, time::utc),
    mode: fs::MODE_DIR | 0o777,
}, ZipTestFile {
    name: "readonly",
    content: "important \r\n" as [byte],
    modified: time::date(2011, 12, 8, 10, 6, 8, 0, time::utc),
    mode: 0o444,
}] }, ZipTest { name: "unix.zip", file: [ZipTestFile {
    name: "hello",
    content: "world \r\n" as [byte],
    modified: time::date(2011, 12, 8, 10, 4, 24, 0, time_zone(0)),
    mode: 0o666,
}, ZipTestFile {
    name: "dir/bar",
    content: "foo \r\n" as [byte],
    modified: time::date(2011, 12, 8, 10, 4, 50, 0, time_zone(0)),
    mode: 0o666,
}, ZipTestFile {
    name: "dir/empty/",
    content: [],
    modified: time::date(2011, 12, 8, 10, 8, 6, 0, time_zone(0)),
    mode: fs::MODE_DIR | 0o777,
}, ZipTestFile {
    name: "readonly",
    content: "important \r\n" as [byte],
    modified: time::date(2011, 12, 8, 10, 6, 8, 0, time_zone(0)),
    mode: 0o444,
}] }, ZipTest { name: "go-no-datadesc-sig.zip.base64", obscured: true, file: [ZipTestFile {
    name: "foo.txt",
    content: "foo\n" as [byte],
    modified: time::date(2012, 3, 8, 16, 59, 10, 0, time_zone(-8 * time::HOUR)),
    mode: 0o644,
}, ZipTestFile {
    name: "bar.txt",
    content: "bar\n" as [byte],
    modified: time::date(2012, 3, 8, 16, 59, 12, 0, time_zone(-8 * time::HOUR)),
    mode: 0o644,
}] }, ZipTest { name: "go-with-datadesc-sig.zip", file: [ZipTestFile {
    name: "foo.txt",
    content: "foo\n" as [byte],
    modified: time::date(1979, 11, 30, 0, 0, 0, 0, time::utc),
    mode: 0o666,
}, ZipTestFile {
    name: "bar.txt",
    content: "bar\n" as [byte],
    modified: time::date(1979, 11, 30, 0, 0, 0, 0, time::utc),
    mode: 0o666,
}] }, ZipTest { name: "Bad-CRC32-in-data-descriptor", source: return_corrupt_crc32_zip, file: [ZipTestFile {
    name: "foo.txt",
    content: "foo\n" as [byte],
    modified: time::date(1979, 11, 30, 0, 0, 0, 0, time::utc),
    mode: 0o666,
    content_err: err_checksum,
}, ZipTestFile {
    name: "bar.txt",
    content: "bar\n" as [byte],
    modified: time::date(1979, 11, 30, 0, 0, 0, 0, time::utc),
    mode: 0o666,
}] }, ZipTest { name: "crc32-not-streamed.zip", file: [ZipTestFile {
    name: "foo.txt",
    content: "foo\n" as [byte],
    modified: time::date(2012, 3, 8, 16, 59, 10, 0, time_zone(-8 * time::HOUR)),
    mode: 0o644,
}, ZipTestFile {
    name: "bar.txt",
    content: "bar\n" as [byte],
    modified: time::date(2012, 3, 8, 16, 59, 12, 0, time_zone(-8 * time::HOUR)),
    mode: 0o644,
}] }, ZipTest { name: "crc32-not-streamed.zip", source: return_corrupt_not_streamed_zip, file: [ZipTestFile {
    name: "foo.txt",
    content: "foo\n" as [byte],
    modified: time::date(2012, 3, 8, 16, 59, 10, 0, time_zone(-8 * time::HOUR)),
    mode: 0o644,
    content_err: err_checksum,
}, ZipTestFile {
    name: "bar.txt",
    content: "bar\n" as [byte],
    modified: time::date(2012, 3, 8, 16, 59, 12, 0, time_zone(-8 * time::HOUR)),
    mode: 0o644,
}] }, ZipTest { name: "zip64.zip", file: [ZipTestFile {
    name: "README",
    content: "This small file is in ZIP64 format.\n" as [byte],
    modified: time::date(2012, 8, 10, 14, 33, 32, 0, time::utc),
    mode: 0o644,
}] }, ZipTest { name: "zip64-2.zip", file: [ZipTestFile {
    name: "README",
    content: "This small file is in ZIP64 format.\n" as [byte],
    modified: time::date(2012, 8, 10, 14, 33, 32, 0, time_zone(-4 * time::HOUR)),
    mode: 0o644,
}] }, ZipTest { name: "big.zip", source: return_big_zip_bytes, file: [ZipTestFile {
    name: "big.file",
    content: nil,
    size: (1 << 32) - 1,
    modified: time::date(1979, 11, 30, 0, 0, 0, 0, time::utc),
    mode: 0o666,
}] }, ZipTest { name: "utf8-7zip.zip", file: [ZipTestFile {
    name: "世界",
    content: [],
    mode: 0o666,
    modified: time::date(2017, 11, 6, 13, 9, 27, 867862500, time_zone(-8 * time::HOUR)),
}] }, ZipTest { name: "utf8-infozip.zip", file: [ZipTestFile {
    name: "世界",
    content: [],
    mode: 0o644,
    non_utf8: true,
    modified: time::date(2017, 11, 6, 13, 9, 27, 0, time_zone(-8 * time::HOUR)),
}] }, ZipTest { name: "utf8-osx.zip", file: [ZipTestFile {
    name: "世界",
    content: [],
    mode: 0o644,
    non_utf8: true,
    modified: time::date(2017, 11, 6, 13, 9, 27, 0, time_zone(-8 * time::HOUR)),
}] }, ZipTest { name: "utf8-winrar.zip", file: [ZipTestFile {
    name: "世界",
    content: [],
    mode: 0o666,
    modified: time::date(2017, 11, 6, 13, 9, 27, 867862500, time_zone(-8 * time::HOUR)),
}] }, ZipTest { name: "utf8-winzip.zip", file: [ZipTestFile {
    name: "世界",
    content: [],
    mode: 0o666,
    modified: time::date(2017, 11, 6, 13, 9, 27, 867000000, time_zone(-8 * time::HOUR)),
}] }, ZipTest { name: "time-7zip.zip", file: [ZipTestFile {
    name: "test.txt",
    content: [],
    size: (1 << 32) - 1,
    modified: time::date(2017, 10, 31, 21, 11, 57, 244817900, time_zone(-7 * time::HOUR)),
    mode: 0o666,
}] }, ZipTest { name: "time-infozip.zip", file: [ZipTestFile {
    name: "test.txt",
    content: [],
    size: (1 << 32) - 1,
    modified: time::date(2017, 10, 31, 21, 11, 57, 0, time_zone(-7 * time::HOUR)),
    mode: 0o644,
}] }, ZipTest { name: "time-osx.zip", file: [ZipTestFile {
    name: "test.txt",
    content: [],
    size: (1 << 32) - 1,
    modified: time::date(2017, 10, 31, 21, 11, 57, 0, time_zone(-7 * time::HOUR)),
    mode: 0o644,
}] }, ZipTest { name: "time-win7.zip", file: [ZipTestFile {
    name: "test.txt",
    content: [],
    size: (1 << 32) - 1,
    modified: time::date(2017, 10, 31, 21, 11, 58, 0, time::utc),
    mode: 0o666,
}] }, ZipTest { name: "time-winrar.zip", file: [ZipTestFile {
    name: "test.txt",
    content: [],
    size: (1 << 32) - 1,
    modified: time::date(2017, 10, 31, 21, 11, 57, 244817900, time_zone(-7 * time::HOUR)),
    mode: 0o666,
}] }, ZipTest { name: "time-winzip.zip", file: [ZipTestFile {
    name: "test.txt",
    content: [],
    size: (1 << 32) - 1,
    modified: time::date(2017, 10, 31, 21, 11, 57, 244000000, time_zone(-7 * time::HOUR)),
    mode: 0o666,
}] }, ZipTest { name: "time-go.zip", file: [ZipTestFile {
    name: "test.txt",
    content: [],
    size: (1 << 32) - 1,
    modified: time::date(2017, 10, 31, 21, 11, 57, 0, time_zone(-7 * time::HOUR)),
    mode: 0o666,
}] }, ZipTest { name: "time-22738.zip", file: [ZipTestFile {
    name: "file",
    content: [],
    mode: 0o666,
    modified: time::date(1999, 12, 31, 19, 0, 0, 0, time_zone(-5 * time::HOUR)),
    mod_time: time::date(1999, 12, 31, 19, 0, 0, 0, time::utc),
}] }, ZipTest { name: "dupdir.zip", file: [ZipTestFile {
    name: "a/",
    content: [],
    mode: fs::MODE_DIR | 0o666,
    modified: time::date(2021, 12, 29, 0, 0, 0, 0, time_zone(0)),
}, ZipTestFile { name: "a/b", content: [], mode: 0o666, modified: time::date(2021, 12, 29, 0, 0, 0, 0, time_zone(0)) }, ZipTestFile {
    name: "a/b/",
    content: [],
    mode: fs::MODE_DIR | 0o666,
    modified: time::date(2021, 12, 29, 0, 0, 0, 0, time_zone(0)),
}, ZipTestFile { name: "a/b/c", content: [], mode: 0o666, modified: time::date(2021, 12, 29, 0, 0, 0, 0, time_zone(0)) }] }, ZipTest { name: "comment-truncated.zip", error: err_format }]

export function test_reader(mutable t: &testing::T) {
    for zt in tests {
        t.run(zt.name, function(t: &testing::T) {
            read_test_zip(t, zt)
        })
    }
}

function read_test_zip(mutable t: &testing::T, zt: ZipTest) {
    let mutable z: &Reader = nil
    let mutable err: Error = nil
    let mutable raw: [byte] = nil
    if zt.source != nil {
        let (rat, size) = zt.source()
        (z, err) = new_reader(rat, size)
        raw = ([byte])::with_length(size)
        {
            let (_, err) = rat.read_at(raw, 0)
            if err != nil {
                t.common.errorf("ReadAt error=%v", err)
                return
            }
        }
    } else {
        let mutable path = filepath::join("testdata", zt.name)
        if zt.obscured {
            let (tf, err) = obscuretestdata::decode_to_temp_file(path)
            if err != nil {
                t.common.errorf("obscuretestdata.DecodeToTempFile(%s): %v", path, err)
                return
            }
            defer os::remove(tf)
            path = tf
        }
        let mutable rc: &ReadCloser = nil
        (rc, err) = open_reader(path)
        if err == nil {
            defer rc.close()
            z = &rc.reader
        }
        let mutable err2: Error = nil
        (raw, err2) = os::read_file(path)
        if err2 != nil {
            t.common.errorf("ReadFile(%s) error=%v", path, err2)
            return
        }
    }
    if err != zt.error {
        t.common.errorf("error=%v, want %v", err, zt.error)
        return
    }
    if err == err_format {
        return
    }
    if zt.file == nil {
        return
    }
    if z.comment != zt.comment {
        t.common.errorf("comment=%q, want %q", z.comment, zt.comment)
    }
    if z.file.length() != zt.file.length() {
        t.common.fatalf("file count=%d, want %d", z.file.length(), zt.file.length())
    }
    for (i, ft) in zt.file {
        read_test_file(t, zt, ft, z.file[i], raw)
    }
    if t.common.failed() {
        return
    }
    let mutable n = 0
    let done = Channel<boolean>::new()
    {
        let mutable i = 0
        while i < 5 {
            for (j, ft) in zt.file {
                concurrently { function(j: integer, ft: ZipTestFile) {
                    read_test_file(t, zt, ft, z.file[j], raw)
                    done.send(true)
                }(j, ft) }
                n += 1
            }
            i += 1
        }
    }
    while n > 0 {
        done.receive()
        n -= 1
    }
}

function equal_time_and_zone(t1: time::Time, t2: time::Time) -> boolean {
    let (name1, offset1) = t1.zone()
    let (name2, offset2) = t2.zone()
    return t1.equal(t2) and name1 == name2 and offset1 == offset2
}

function read_test_file(mutable t: &testing::T, zt: ZipTest, ft: ZipTestFile, mutable f: &File, raw: [byte]) {
    if f.file_header.name != ft.name {
        t.common.errorf("name=%q, want %q", f.file_header.name, ft.name)
    }
    if not ft.modified.is_zero() and not equal_time_and_zone(f.file_header.modified, ft.modified) {
        t.common.errorf("%s: Modified=%s, want %s", f.file_header.name, f.file_header.modified, ft.modified)
    }
    if not ft.mod_time.is_zero() and not equal_time_and_zone(f.file_header.mod_time(), ft.mod_time) {
        t.common.errorf("%s: ModTime=%s, want %s", f.file_header.name, f.file_header.mod_time(), ft.mod_time)
    }
    test_file_mode(t, f, ft.mode)
    let mutable size = f.file_header.uncompressed_size as uint64
    if size == UINT32MAX {
        size = f.file_header.uncompressed_size64
    } else if size != f.file_header.uncompressed_size64 {
        t.common.errorf("%v: UncompressedSize=%#x does not match UncompressedSize64=%#x", f.file_header.name, size, f.file_header.uncompressed_size64)
    }
    let (rw, mutable err) = f.open_raw()
    if err != nil {
        t.common.errorf("%v: OpenRaw error=%v", f.file_header.name, err)
        return
    }
    let mutable start: int64 = 0
    (start, err) = f.data_offset()
    if err != nil {
        t.common.errorf("%v: DataOffset error=%v", f.file_header.name, err)
        return
    }
    let mutable got: [byte] = nil
    (got, err) = io::read_all(rw)
    if err != nil {
        t.common.errorf("%v: OpenRaw ReadAll error=%v", f.file_header.name, err)
        return
    }
    let end = (start as uint64) + f.file_header.compressed_size64
    let want = raw[start..<end]
    if not bytes::equal(got, want) {
        t.common.logf("got %q", got)
        t.common.logf("want %q", want)
        t.common.errorf("%v: OpenRaw returned unexpected bytes", f.file_header.name)
        return
    }
    let mutable r: io::ReadCloser = nil
    (r, err) = f.open()
    if err != nil {
        t.common.errorf("%v", err)
        return
    }
    if ft.content == nil and ft.file == "" and ft.size > 0 {
        if size != ft.size {
            t.common.errorf("%v: uncompressed size %#x, want %#x", ft.name, size, ft.size)
        }
        r.close()
        return
    }
    let mutable b = bytes::Buffer {}
    (_, err) = io::copy(&b, r)
    if err != ft.content_err {
        t.common.errorf("copying contents: %v (want %v)", err, ft.content_err)
    }
    if err != nil {
        return
    }
    r.close()
    {
        let g = b.len() as uint64
        if g != size {
            t.common.errorf("%v: read %v bytes but f.UncompressedSize == %v", f.file_header.name, g, size)
        }
    }
    let mutable c: [byte] = nil
    if ft.content != nil {
        c = ft.content
    } else {
        {
            (c, err) = os::read_file("testdata/" + ft.file)
            if err != nil {
                t.common.error(err)
                return
            }
        }
    }
    if b.len() != c.length() {
        t.common.errorf("%s: len=%d, want %d", f.file_header.name, b.len(), c.length())
        return
    }
    for (i, b) in b.bytes() {
        if b != c[i] {
            t.common.errorf("%s: content[%d]=%q want %q", f.file_header.name, i, b, c[i])
            return
        }
    }
}

function test_file_mode(mutable t: &testing::T, mutable f: &File, want: fs::FileMode) {
    let mode = f.file_header.mode()
    if want == 0 {
        t.common.errorf("%s mode: got %v, want none", f.file_header.name, mode)
    } else if mode != want {
        t.common.errorf("%s mode: want %v, got %v", f.file_header.name, want, mode)
    }
}

export function test_invalid_files(mutable t: &testing::T) {
    const SIZE = 1024 * 70
    let b = ([byte])::with_length(SIZE)
    let (_, mutable err) = new_reader(bytes::new_reader(b), SIZE)
    if err != err_format {
        t.common.errorf("zeroes: error=%v, want %v", err, err_format)
    }
    let sig = ([byte])::with_length(4)
    binary::little_endian.put_uint32(sig, DIRECTORY_END_SIGNATURE)
    {
        let mutable i = 0
        while i < SIZE - 4 {
            b[i..<i + 4].copy_from(sig)
            i += 4
        }
    }
    (_, err) = new_reader(bytes::new_reader(b), SIZE)
    if err != err_format {
        t.common.errorf("sigs: error=%v, want %v", err, err_format)
    }
    (_, err) = new_reader(bytes::new_reader("foobar" as [byte]), -1)
    if err == nil {
        t.common.errorf("archive/zip.NewReader: expected error when negative size is passed")
    }
}

function mess_with(file_name: string, corrupter: ([byte]) -> unit) -> (io::ReaderAt, int64) {
    let (data, err) = os::read_file(filepath::join("testdata", file_name))
    if err != nil {
        panic("Error reading " + file_name + ": " + err.error())
    }
    corrupter(data)
    return (bytes::new_reader(data), data.length() as int64)
}

function return_corrupt_crc32_zip() -> (io::ReaderAt, int64) {
    return mess_with("go-with-datadesc-sig.zip", function(mutable b: [byte]) {
        b[0x2d] += 1
    })
}

function return_corrupt_not_streamed_zip() -> (io::ReaderAt, int64) {
    return mess_with("crc32-not-streamed.zip", function(mutable b: [byte]) {
        b[0x11] += 1
        b[0x9d] += 1
    })
}

// r_zip_bytes returns the bytes of a recursive zip file, without
// putting it on disk and triggering certain virus scanners.
function r_zip_bytes() -> [byte] {
    let mutable s = "\n0000000 50 4b 03 04 14 00 00 00 08 00 08 03 64 3c f9 f4\n0000010 89 64 48 01 00 00 b8 01 00 00 07 00 00 00 72 2f\n0000020 72 2e 7a 69 70 00 25 00 da ff 50 4b 03 04 14 00\n0000030 00 00 08 00 08 03 64 3c f9 f4 89 64 48 01 00 00\n0000040 b8 01 00 00 07 00 00 00 72 2f 72 2e 7a 69 70 00\n0000050 2f 00 d0 ff 00 25 00 da ff 50 4b 03 04 14 00 00\n0000060 00 08 00 08 03 64 3c f9 f4 89 64 48 01 00 00 b8\n0000070 01 00 00 07 00 00 00 72 2f 72 2e 7a 69 70 00 2f\n0000080 00 d0 ff c2 54 8e 57 39 00 05 00 fa ff c2 54 8e\n0000090 57 39 00 05 00 fa ff 00 05 00 fa ff 00 14 00 eb\n00000a0 ff c2 54 8e 57 39 00 05 00 fa ff 00 05 00 fa ff\n00000b0 00 14 00 eb ff 42 88 21 c4 00 00 14 00 eb ff 42\n00000c0 88 21 c4 00 00 14 00 eb ff 42 88 21 c4 00 00 14\n00000d0 00 eb ff 42 88 21 c4 00 00 14 00 eb ff 42 88 21\n00000e0 c4 00 00 00 00 ff ff 00 00 00 ff ff 00 34 00 cb\n00000f0 ff 42 88 21 c4 00 00 00 00 ff ff 00 00 00 ff ff\n0000100 00 34 00 cb ff 42 e8 21 5e 0f 00 00 00 ff ff 0a\n0000110 f0 66 64 12 61 c0 15 dc e8 a0 48 bf 48 af 2a b3\n0000120 20 c0 9b 95 0d c4 67 04 42 53 06 06 06 40 00 06\n0000130 00 f9 ff 6d 01 00 00 00 00 42 e8 21 5e 0f 00 00\n0000140 00 ff ff 0a f0 66 64 12 61 c0 15 dc e8 a0 48 bf\n0000150 48 af 2a b3 20 c0 9b 95 0d c4 67 04 42 53 06 06\n0000160 06 40 00 06 00 f9 ff 6d 01 00 00 00 00 50 4b 01\n0000170 02 14 00 14 00 00 00 08 00 08 03 64 3c f9 f4 89\n0000180 64 48 01 00 00 b8 01 00 00 07 00 00 00 00 00 00\n0000190 00 00 00 00 00 00 00 00 00 00 00 72 2f 72 2e 7a\n00001a0 69 70 50 4b 05 06 00 00 00 00 01 00 01 00 35 00\n00001b0 00 00 6d 01 00 00 00 00"
    s = regexp::must_compile("[0-9a-f]{7}").replace_all_string(s, "")
    s = regexp::must_compile("\\s+").replace_all_string(s, "")
    let (b, err) = hex::decode_string(s)
    if err != nil {
        panic(err)
    }
    return b
}

function return_recursive_zip() -> (io::ReaderAt, int64) {
    let b = r_zip_bytes()
    return (bytes::new_reader(b), b.length() as int64)
}

// biggest_zip_bytes returns the bytes of a zip file biggest.zip
// that contains a zip file bigger.zip that contains a zip file
// big.zip that contains big.file, which contains 2³²-1 zeros.
// The big.zip file is interesting because it has no zip64 header,
// much like the innermost zip files in the well-known 42.zip.
// biggest.zip was generated by changing isZip64 to use > uint32max
// instead of >= uint32max and then running this program:
// package main
// import (
// "archive/zip"
// "bytes"
// "io"
// "log"
// "os"
// )
// type zeros struct{}
// func (zeros) Read(b [byte]) (int, error) {
// clear(b)
// return b.length(), nil
// }
// func main() {
// bigZip := makeZip("big.file", io.LimitReader(zeros{}, 1<<32-1))
// if err := os.WriteFile("/tmp/big.zip", bigZip, 0666); err != nil {
// log.Fatal(err)
// }
// biggerZip := makeZip("big.zip", bytes.NewReader(bigZip))
// if err := os.WriteFile("/tmp/bigger.zip", biggerZip, 0666); err != nil {
// log.Fatal(err)
// }
// biggestZip := makeZip("bigger.zip", bytes.NewReader(biggerZip))
// if err := os.WriteFile("/tmp/biggest.zip", biggestZip, 0666); err != nil {
// log.Fatal(err)
// }
// }
// func makeZip(name string, r io.Reader) [byte] {
// var buf bytes.Buffer
// w := zip.NewWriter(&buf)
// wf, err := w.Create(name)
// if err != nil {
// log.Fatal(err)
// }
// if _, err = io.Copy(wf, r); err != nil {
// log.Fatal(err)
// }
// if err := w.Close(); err != nil {
// log.Fatal(err)
// }
// return buf.Bytes()
// }
// The 4 GB of zeros compresses to 4 MB, which compresses to 20 kB,
// which compresses to 1252 bytes (in the hex dump below).
// It's here in hex for the same reason as rZipBytes above: to avoid
// problems with on-disk virus scanners or other zip processors.
function biggest_zip_bytes() -> [byte] {
    let mutable s = "\n0000000 50 4b 03 04 14 00 08 00 08 00 00 00 00 00 00 00\n0000010 00 00 00 00 00 00 00 00 00 00 0a 00 00 00 62 69\n0000020 67 67 65 72 2e 7a 69 70 ec dc 6b 4c 53 67 18 07\n0000030 f0 16 c5 ca 65 2e cb b8 94 20 61 1f 44 33 c7 cd\n0000040 c0 86 4a b5 c0 62 8a 61 05 c6 cd 91 b2 54 8c 1b\n0000050 63 8b 03 9c 1b 95 52 5a e3 a0 19 6c b2 05 59 44\n0000060 64 9d 73 83 71 11 46 61 14 b9 1d 14 09 4a c3 60\n0000070 2e 4c 6e a5 60 45 02 62 81 95 b6 94 9e 9e 77 e7\n0000080 d0 43 b6 f8 71 df 96 3c e7 a4 69 ce bf cf e9 79\n0000090 ce ef 79 3f bf f1 31 db b6 bb 31 76 92 e7 f3 07\n00000a0 8b fc 9c ca cc 08 cc cb cc 5e d2 1c 88 d9 7e bb\n00000b0 4f bb 3a 3f 75 f1 5d 7f 8f c2 68 67 77 8f 25 ff\n00000c0 84 e2 93 2d ef a4 95 3d 71 4e 2c b9 b0 87 c3 be\n00000d0 3d f8 a7 60 24 61 c5 ef ae 9e c8 6c 6d 4e 69 c8\n00000e0 67 65 34 f8 37 76 2d 76 5c 54 f3 95 65 49 c7 0f\n00000f0 18 71 4b 7e 5b 6a d1 79 47 61 41 b0 4e 2a 74 45\n0000100 43 58 12 b2 5a a5 c6 7d 68 55 88 d4 98 75 18 6d\n0000110 08 d1 1f 8f 5a 9e 96 ee 45 cf a4 84 4e 4b e8 50\n0000120 a7 13 d9 06 de 52 81 97 36 b2 d7 b8 fc 2b 5f 55\n0000130 23 1f 32 59 cf 30 27 fb e2 8a b9 de 45 dd 63 9c\n0000140 4b b5 8b 96 4c 7a 62 62 cc a1 a7 cf fa f1 fe dd\n0000150 54 62 11 bf 36 78 b3 c7 b1 b5 f2 61 4d 4e dd 66\n0000160 32 2e e6 70 34 5f f4 c9 e6 6c 43 6f da 6b c6 c3\n0000170 09 2c ce 09 57 7f d2 7e b4 23 ba 7c 1b 99 bc 22\n0000180 3e f1 de 91 2f e3 9c 1b 82 cc c2 84 39 aa e6 de\n0000190 b4 69 fc cc cb 72 a6 61 45 f0 d3 1d 26 19 7c 8d\n00001a0 29 c8 66 02 be 77 6a f9 3d 34 79 17 19 c8 96 24\n00001b0 a3 ac e4 dd 3b 1a 8e c6 fe 96 38 6b bf 67 5a 23\n00001c0 f4 16 f4 e6 8a b4 fc c2 cd bf 95 66 1d bb 35 aa\n00001d0 92 7d 66 d8 08 8d a5 1f 54 2a af 09 cf 61 ff d2\n00001e0 85 9d 8f b6 d7 88 07 4a 86 03 db 64 f3 d9 92 73\n00001f0 df ec a7 fc 23 4c 8d 83 79 63 2a d9 fd 8d b3 c8\n0000200 8f 7e d4 19 85 e6 8d 1c 76 f0 8b 58 32 fd 9a d6\n0000210 85 e2 48 ad c3 d5 60 6f 7e 22 dd ef 09 49 7c 7f\n0000220 3a 45 c3 71 b7 df f3 4c 63 fb b5 d9 31 5f 6e d6\n0000230 24 1d a4 4a fe 32 a7 5c 16 48 5c 3e 08 6b 8a d3\n0000240 25 1d a2 12 a5 59 24 ea 20 5f 52 6d ad 94 db 6b\n0000250 94 b9 5d eb 4b a7 5c 44 bb 1e f2 3c 6b cf 52 c9\n0000260 e9 e5 ba 06 b9 c4 e5 0a d0 00 0d d0 00 0d d0 00\n0000270 0d d0 00 0d d0 00 0d d0 00 0d d0 00 0d d0 00 0d\n0000280 d0 00 0d d0 00 0d d0 00 0d d0 00 0d d0 00 0d d0\n0000290 00 0d d0 00 0d d0 00 0d d0 00 0d d0 00 0d d0 00\n00002a0 0d d0 00 cd ff 9e 46 86 fa a7 7d 3a 43 d7 8e 10\n00002b0 52 e9 be e6 6e cf eb 9e 85 4d 65 ce cc 30 c1 44\n00002c0 c0 4e af bc 9c 6c 4b a0 d7 54 ff 1d d5 5c 89 fb\n00002d0 b5 34 7e c4 c2 9e f5 a0 f6 5b 7e 6e ca 73 c7 ef\n00002e0 5d be de f9 e8 81 eb a5 0a a5 63 54 2c d7 1c d1\n00002f0 89 17 85 f8 16 94 f2 8a b2 a3 f5 b6 6d df 75 cd\n0000300 90 dd 64 bd 5d 55 4e f2 55 19 1b b7 cc ef 1b ea\n0000310 2e 05 9c f4 aa 1e a8 cd a6 82 c7 59 0f 5e 9d e0\n0000320 bb fc 6c d6 99 23 eb 36 ad c6 c5 e1 d8 e1 e2 3e\n0000330 d9 90 5a f7 91 5d 6f bc 33 6d 98 47 d2 7c 2e 2f\n0000340 99 a4 25 72 85 49 2c be 0b 5b af 8f e5 6e 81 a6\n0000350 a3 5a 6f 39 53 3a ab 7a 8b 1e 26 f7 46 6c 7d 26\n0000360 53 b3 22 31 94 d3 83 f2 18 4d f5 92 33 27 53 97\n0000370 0f d3 e6 55 9c a6 c5 31 87 6f d3 f3 ae 39 6f 56\n0000380 10 7b ab 7e d0 b4 ca f2 b8 05 be 3f 0e 6e 5a 75\n0000390 ab 0c f5 37 0e ba 8e 75 71 7a aa ed 7a dd 6a 63\n00003a0 be 9b a0 97 27 6a 6f e7 d3 8b c4 7c ec d3 91 56\n00003b0 d9 ac 5e bf 16 42 2f 00 1f 93 a2 23 87 bd e2 59\n00003c0 a0 de 1a 66 c8 62 eb 55 8f 91 17 b4 61 42 7a 50\n00003d0 40 03 34 40 03 34 40 03 34 40 03 34 40 03 34 40\n00003e0 03 34 40 03 34 40 03 34 40 03 34 40 03 34 40 03\n00003f0 34 40 03 34 40 03 34 ff 85 86 90 8b ea 67 90 0d\n0000400 e1 42 1b d2 61 d6 79 ec fd 3e 44 28 a4 51 6c 5c\n0000410 fc d2 72 ca ba 82 18 46 16 61 cd 93 a9 0f d1 24\n0000420 17 99 e2 2c 71 16 84 0c c8 7a 13 0f 9a 5e c5 f0\n0000430 79 64 e2 12 4d c8 82 a1 81 19 2d aa 44 6d 87 54\n0000440 84 71 c1 f6 d4 ca 25 8c 77 b9 08 c7 c8 5e 10 8a\n0000450 8f 61 ed 8c ba 30 1f 79 9a c7 60 34 2b b9 8c f8\n0000460 18 a6 83 1b e3 9f ad 79 fe fd 1b 8b f1 fc 41 6f\n0000470 d4 13 1f e3 b8 83 ba 64 92 e7 eb e4 77 05 8f ba\n0000480 fa 3b 00 00 ff ff 50 4b 07 08 a6 18 b1 91 5e 04\n0000490 00 00 e4 47 00 00 50 4b 01 02 14 00 14 00 08 00\n00004a0 08 00 00 00 00 00 a6 18 b1 91 5e 04 00 00 e4 47\n00004b0 00 00 0a 00 00 00 00 00 00 00 00 00 00 00 00 00\n00004c0 00 00 00 00 62 69 67 67 65 72 2e 7a 69 70 50 4b\n00004d0 05 06 00 00 00 00 01 00 01 00 38 00 00 00 96 04\n00004e0 00 00 00 00"
    s = regexp::must_compile("[0-9a-f]{7}").replace_all_string(s, "")
    s = regexp::must_compile("\\s+").replace_all_string(s, "")
    let (b, err) = hex::decode_string(s)
    if err != nil {
        panic(err)
    }
    return b
}

function return_big_zip_bytes() -> (io::ReaderAt, int64) {
    let mutable b = biggest_zip_bytes()
    {
        let mutable i = 0
        while i < 2 {
            let (mutable r, mutable err) = new_reader(bytes::new_reader(b), b.length() as int64)
            if err != nil {
                panic(err)
            }
            let mutable f: io::ReadCloser = nil
            (f, err) = r.file[0].open()
            if err != nil {
                panic(err)
            }
            (b, err) = io::read_all(f)
            if err != nil {
                panic(err)
            }
            i += 1
        }
    }
    return (bytes::new_reader(b), b.length() as int64)
}

export function test_issue8186(mutable t: &testing::T) {
    let dir_ents = [
        "PK\x01\x02\n\x00\n\x00\x00\b\x00\x004\x9d3?\xaa\x1b\x06\xf0\x81\x02\x00\x00\x81\x02\x00\x00-\x00\x05\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00res/drawable-xhdpi-v4/ic_actionbar_accept.png\xfe\xca\x00\x00\x00",
        "PK\x01\x02\n\x00\n\x00\x00\b\x00\x004\x9d3?\x90K\x89\xc7t\n\x00\x00t\n\x00\x00\x0e\x00\x03\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\xd1\x02\x00\x00resources.arsc\x00\x00\x00",
        "PK\x01\x02\x14\x00\x14\x00\b\b\b\x004\x9d3?\xff$\x18\xed3\x03\x00\x00\xb4\b\x00\x00\x13\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00t\r\x00\x00AndroidManifest.xml",
        "PK\x01\x02\x14\x00\x14\x00\b\b\b\x004\x9d3?\x14\xc5K\xab\x192\x02\x00\xc8\xcd\x04\x00\v\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\xe8\x10\x00\x00classes.dex",
        "PK\x01\x02\x14\x00\x14\x00\b\b\b\x004\x9d3?E\x96\nD\xac\x01\x00\x00P\x03\x00\x00&\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00:C\x02\x00res/layout/actionbar_set_wallpaper.xml",
        "PK\x01\x02\x14\x00\x14\x00\b\b\b\x004\x9d3?Ļ\x14\xe3\xd8\x01\x00\x00\xd8\x03\x00\x00 \x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00:E\x02\x00res/layout/wallpaper_cropper.xml",
        "PK\x01\x02\x14\x00\x14\x00\b\b\b\x004\x9d3?}\xc1\x15\x9eZ\x01\x00\x00!\x02\x00\x00\x14\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00`G\x02\x00META-INF/MANIFEST.MF",
        "PK\x01\x02\x14\x00\x14\x00\b\b\b\x004\x9d3?\xe6\x98Ьo\x01\x00\x00\x84\x02\x00\x00\x10\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\xfcH\x02\x00META-INF/CERT.SF",
        "PK\x01\x02\x14\x00\x14\x00\b\b\b\x004\x9d3?\xbfP\x96b\x86\x04\x00\x00\xb2\x06\x00\x00\x11\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\xa9J\x02\x00META-INF/CERT.RSA"
    ]
    for (i, s) in dir_ents {
        let mutable f = File {}
        let err = read_directory_header(&f, strings::new_reader(s))
        if err != nil {
            t.common.errorf("error reading #%d: %v", i, err)
        }
    }
}

// Verify we return ErrUnexpectedEOF when length is short.
export function test_issue10957(mutable t: &testing::T) {
    let data = ("PK\x03\x040000000PK\x01\x0200000" + "0000000000000000000\x00" + "\x00\x00\x00\x00\x00000000000000PK\x01" + "\x020000000000000000000" + "00000\v\x00\x00\x00\x00\x00000000000" + "00000000000000PK\x01\x0200" + "00000000000000000000" + "00\v\x00\x00\x00\x00\x00000000000000" + "00000000000PK\x01\x020000<" + "0\x00\x0000000000000000\v\x00\v" + "\x00\x00\x00\x00\x0000000000\x00\x00\x00\x00000" + "00000000PK\x01\x0200000000" + "0000000000000000\v\x00\x00\x00" + "\x00\x0000PK\x05\x06000000\x05\x00\xfd\x00\x00\x00" + "\v\x00\x00\x00\x00\x00") as [byte]
    let (z, err) = new_reader(bytes::new_reader(data), data.length() as int64)
    if err != nil {
        t.common.fatal(err)
    }
    for (i, f) in z.file {
        let (r, err) = f.open()
        if err != nil {
            continue
        }
        if f.file_header.uncompressed_size64 < 1e6 {
            let (n, err) = io::copy(io::discard, r)
            if i == 3 and err != io::err_unexpected_eof {
                t.common.errorf("File[3] error = %v; want io.ErrUnexpectedEOF", err)
            }
            if err == nil and n as uint64 != f.file_header.uncompressed_size64 {
                t.common.errorf("file %d: bad size: copied=%d; want=%d", i, n, f.file_header.uncompressed_size64)
            }
        }
        r.close()
    }
}

// Verify that this particular malformed zip file is rejected.
export function test_issue10956(mutable t: &testing::T) {
    let data = ("PK\x06\x06PK\x06\a0000\x00\x00\x00\x00\x00\x00\x00\x00" + "0000PK\x05\x06000000000000" + "0000\v\x00000\x00\x00\x00\x00\x00\x00\x000") as [byte]
    let (r, err) = new_reader(bytes::new_reader(data), data.length() as int64)
    if err == nil {
        t.common.errorf("got nil error, want ErrFormat")
    }
    if r != nil {
        t.common.errorf("got non-nil Reader, want nil")
    }
}

// Verify we return ErrUnexpectedEOF when reading truncated data descriptor.
export function test_issue11146(mutable t: &testing::T) {
    let data = ("PK\x03\x040000000000000000" + "000000\x01\x00\x00\x000\x01\x00\x00\xff\xff0000" + "0000000000000000PK\x01\x02" + "0000\b0\b\x00000000000000" + "\x00\x00\x00\x00\x00\x00\x00\x00\x00\x000000PK\x05\x06\x00\x00" + "\x00\x0000\x01\x00\x26\x00\x00\x008\x00\x00\x00\x00\x00") as [byte]
    let (mutable z, mutable err) = new_reader(bytes::new_reader(data), data.length() as int64)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable r: io::ReadCloser = nil
    (r, err) = z.file[0].open()
    if err != nil {
        t.common.fatal(err)
    }
    (_, err) = io::read_all(r)
    if err != io::err_unexpected_eof {
        t.common.errorf("File[0] error = %v; want io.ErrUnexpectedEOF", err)
    }
    r.close()
}

// Verify we do not treat non-zip64 archives as zip64
export function test_issue12449(mutable t: &testing::T) {
    let data: [byte] = [
        0x50, 0x4b, 0x03, 0x04, 0x14, 0x00, 0x08, 0x00, 0x00, 0x00, 0x6b, 0xb4, 0xba, 0x46, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x03, 0x00, 0x18, 0x00,
        0xca, 0x64, 0x55, 0x75, 0x78, 0x0b, 0x00, 0x50, 0x4b, 0x05, 0x06, 0x00, 0x00, 0x00, 0x00,
        0x01, 0x00, 0x01, 0x00, 0x49, 0x00, 0x00, 0x00, 0x44, 0x00, 0x00, 0x00, 0x31, 0x31, 0x31,
        0x32, 0x32, 0x32, 0x0a, 0x50, 0x4b, 0x07, 0x08, 0x1d, 0x88, 0x77, 0xb0, 0x07, 0x00, 0x00,
        0x00, 0x07, 0x00, 0x00, 0x00, 0x50, 0x4b, 0x01, 0x02, 0x14, 0x03, 0x14, 0x00, 0x08, 0x00,
        0x00, 0x00, 0x6b, 0xb4, 0xba, 0x46, 0x1d, 0x88, 0x77, 0xb0, 0x07, 0x00, 0x00, 0x00, 0x07,
        0x00, 0x00, 0x00, 0x03, 0x00, 0x18, 0x00, 0x20, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
        0xa0, 0x81, 0x00, 0x00, 0x00, 0x00, 0xca, 0x64, 0x55, 0x75, 0x78, 0x0b, 0x00, 0x50, 0x4b,
        0x05, 0x06, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x49, 0x00, 0x00, 0x00, 0x44,
        0x00, 0x00, 0x00, 0x97, 0x2b, 0x49, 0x23, 0x05, 0xc5, 0x0b, 0xa7, 0xd1, 0x52, 0xa2, 0x9c,
        0x50, 0x4b, 0x06, 0x07, 0xc8, 0x19, 0xc1, 0xaf, 0x94, 0x9c, 0x61, 0x44, 0xbe, 0x94, 0x19,
        0x42, 0x58, 0x12, 0xc6, 0x5b, 0x50, 0x4b, 0x05, 0x06, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00,
        0x01, 0x00, 0x69, 0x00, 0x00, 0x00, 0x50, 0x00, 0x00, 0x00, 0x00, 0x00
    ]
    let (_, err) = new_reader(bytes::new_reader(data), data.length() as int64)
    if err != nil {
        t.common.errorf("Error reading the archive: %v", err)
    }
}

export function test_fs(mutable t: &testing::T) {
    for test in [struct { file: string, want: [string] } { file: "testdata/unix.zip", want: ["hello", "dir/bar", "readonly"] }, struct { file: string, want: [string] } { file: "testdata/subdir.zip", want: ["a/b/c"] }] {
        t.run(test.file, function(mutable t: &testing::T) {
            t.parallel()
            let (mutable z, err) = open_reader(test.file)
            if err != nil {
                t.common.fatal(err)
            }
            defer z.close()
            {
                let err = fstest::test_fs(z, test.want...)
                if err != nil {
                    t.common.error(err)
                }
            }
        })
    }
}

export function test_fs_walk(mutable t: &testing::T) {
    for test in [struct { file: string, want: [string], want_err: boolean } { file: "testdata/unix.zip", want: [".", "dir", "dir/bar", "dir/empty", "hello", "readonly"] }, struct { file: string, want: [string], want_err: boolean } { file: "testdata/subdir.zip", want: [".", "a", "a/b", "a/b/c"] }, struct { file: string, want: [string], want_err: boolean } { file: "testdata/dupdir.zip", want_err: true }] {
        t.run(test.file, function(mutable t: &testing::T) {
            t.parallel()
            let (z, mutable err) = open_reader(test.file)
            if err != nil {
                t.common.fatal(err)
            }
            let mutable files: [string] = nil
            let mutable saw_err = false
            err = fs::walk_dir(z, ".", function(path: string, d: fs::DirEntry, err: Error) -> Error {
                if err != nil {
                    if not test.want_err {
                        t.common.errorf("%s: %v", path, err)
                    }
                    saw_err = true
                    return nil
                }
                files = files.appending(path)
                return nil
            })
            if err != nil {
                t.common.errorf("fs.WalkDir error: %v", err)
            }
            if test.want_err and not saw_err {
                t.common.error("succeeded but want error")
            } else if not test.want_err and saw_err {
                t.common.error("unexpected error")
            }
            if test.want != nil and not slices::equal(files, test.want) {
                t.common.errorf("got %v want %v", files, test.want)
            }
        })
    }
}

export function test_fs_walk_bad_file(mutable t: &testing::T) {
    t.parallel()
    let mutable buf = bytes::Buffer {}
    let mutable zw = new_writer(&buf)
    let mutable hdr = &FileHeader { name: "." }
    hdr.set_mode(fs::MODE_DIR | 0o755)
    let (w, mutable err) = zw.create_header(hdr)
    if err != nil {
        t.common.fatalf("create zip header: %v", err)
    }
    (_, err) = w.write("some data" as [byte])
    if err != nil {
        t.common.fatalf("write zip contents: %v", err)
    }
    err = zw.close()
    if err != nil {
        t.common.fatalf("close zip writer: %v", err)
    }
    let mutable zr: &Reader = nil
    (zr, err) = new_reader(bytes::new_reader(buf.bytes()), buf.len() as int64)
    if err != nil {
        t.common.fatalf("create zip reader: %v", err)
    }
    let mutable count: integer = 0
    let err_repeat = errors::new("repeated call to path")
    err = fs::walk_dir(zr, ".", function(p: string, d: fs::DirEntry, err: Error) -> Error {
        count += 1
        if count > 2 {
            return err_repeat
        }
        return err
    })
    if err == nil {
        t.common.fatalf("expected error from invalid file name")
    } else if errors::is(err, err_repeat) {
        t.common.fatal(err)
    }
}

export function test_fs_mod_time(mutable t: &testing::T) {
    t.parallel()
    let (mutable z, err) = open_reader("testdata/subdir.zip")
    if err != nil {
        t.common.fatal(err)
    }
    defer z.close()
    for test in [struct { name: string, want: time::Time } { name: "a", want: time::date(2021, 4, 19, 12, 29, 56, 0, time_zone(-7 * time::HOUR)).utc() }, struct { name: string, want: time::Time } { name: "a/b/c", want: time::date(2021, 4, 19, 12, 29, 59, 0, time_zone(-7 * time::HOUR)).utc() }] {
        let (fi, err) = fs::stat(z, test.name)
        if err != nil {
            t.common.errorf("%s: %v", test.name, err)
            continue
        }
        {
            let got = fi.mod_time()
            if not got.equal(test.want) {
                t.common.errorf("%s: got modtime %v, want %v", test.name, got, test.want)
            }
        }
    }
}

export function test_cve202127919(mutable t: &testing::T) {
    t.setenv("GODEBUG", "zipinsecurepath=0")
    let data: [byte] = [
        0x50, 0x4b, 0x03, 0x04, 0x14, 0x00, 0x08, 0x00, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x0b, 0x00, 0x00, 0x00,
        0x2e, 0x2e, 0x2f, 0x74, 0x65, 0x73, 0x74, 0x2e, 0x74, 0x78, 0x74, 0x0a, 0xc9, 0xc8, 0x2c,
        0x56, 0xc8, 0x2c, 0x56, 0x48, 0x54, 0x28, 0x49, 0x2d, 0x2e, 0x51, 0x28, 0x49, 0xad, 0x28,
        0x51, 0x48, 0xcb, 0xcc, 0x49, 0xd5, 0xe3, 0x02, 0x04, 0x00, 0x00, 0xff, 0xff, 0x50, 0x4b,
        0x07, 0x08, 0xc0, 0xd7, 0xed, 0xc3, 0x20, 0x00, 0x00, 0x00, 0x1a, 0x00, 0x00, 0x00, 0x50,
        0x4b, 0x01, 0x02, 0x14, 0x00, 0x14, 0x00, 0x08, 0x00, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00,
        0xc0, 0xd7, 0xed, 0xc3, 0x20, 0x00, 0x00, 0x00, 0x1a, 0x00, 0x00, 0x00, 0x0b, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
        0x2e, 0x2e, 0x2f, 0x74, 0x65, 0x73, 0x74, 0x2e, 0x74, 0x78, 0x74, 0x50, 0x4b, 0x05, 0x06,
        0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x39, 0x00, 0x00, 0x00, 0x59, 0x00, 0x00,
        0x00, 0x00, 0x00
    ]
    let (mutable r, mutable err) = new_reader(bytes::new_reader(data), data.length() as int64)
    if err != err_insecure_path {
        t.common.fatalf("Error reading the archive: %v", err)
    }
    (_, err) = r.open("test.txt")
    if err != nil {
        t.common.errorf("Error reading file: %v", err)
    }
    if r.file.length() != 1 {
        t.common.fatalf("No entries in the file list")
    }
    if r.file[0].file_header.name != "../test.txt" {
        t.common.errorf("Unexpected entry name: %s", r.file[0].file_header.name)
    }
    {
        let (_, err) = r.file[0].open()
        if err != nil {
            t.common.errorf("Error opening file: %v", err)
        }
    }
}

export function test_open_reader_insecure_path(mutable t: &testing::T) {
    t.setenv("GODEBUG", "zipinsecurepath=0")
    let data: [byte] = [
        0x50, 0x4b, 0x03, 0x04, 0x14, 0x00, 0x08, 0x00, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x0b, 0x00, 0x00, 0x00,
        0x2e, 0x2e, 0x2f, 0x74, 0x65, 0x73, 0x74, 0x2e, 0x74, 0x78, 0x74, 0x0a, 0xc9, 0xc8, 0x2c,
        0x56, 0xc8, 0x2c, 0x56, 0x48, 0x54, 0x28, 0x49, 0x2d, 0x2e, 0x51, 0x28, 0x49, 0xad, 0x28,
        0x51, 0x48, 0xcb, 0xcc, 0x49, 0xd5, 0xe3, 0x02, 0x04, 0x00, 0x00, 0xff, 0xff, 0x50, 0x4b,
        0x07, 0x08, 0xc0, 0xd7, 0xed, 0xc3, 0x20, 0x00, 0x00, 0x00, 0x1a, 0x00, 0x00, 0x00, 0x50,
        0x4b, 0x01, 0x02, 0x14, 0x00, 0x14, 0x00, 0x08, 0x00, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00,
        0xc0, 0xd7, 0xed, 0xc3, 0x20, 0x00, 0x00, 0x00, 0x1a, 0x00, 0x00, 0x00, 0x0b, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
        0x2e, 0x2e, 0x2f, 0x74, 0x65, 0x73, 0x74, 0x2e, 0x74, 0x78, 0x74, 0x50, 0x4b, 0x05, 0x06,
        0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x39, 0x00, 0x00, 0x00, 0x59, 0x00, 0x00,
        0x00, 0x00, 0x00
    ]
    let name = filepath::join(t.common.temp_dir(), "test.zip")
    let mutable err = os::write_file(name, data, 0o644)
    if err != nil {
        t.common.fatalf("Unable to write out the bugos zip entry")
    }
    let mutable r: &ReadCloser = nil
    (r, err) = open_reader(name)
    if r != nil {
        defer r.close()
    }
    if err != err_insecure_path {
        t.common.fatalf("Error reading the archive, we expected ErrInsecurePath but got: %v", err)
    }
    (_, err) = r.reader.open("test.txt")
    if err != nil {
        t.common.errorf("Error reading file: %v", err)
    }
    if r.reader.file.length() != 1 {
        t.common.fatalf("No entries in the file list")
    }
    if r.reader.file[0].file_header.name != "../test.txt" {
        t.common.errorf("Unexpected entry name: %s", r.reader.file[0].file_header.name)
    }
    {
        let (_, err) = r.reader.file[0].open()
        if err != nil {
            t.common.errorf("Error opening file: %v", err)
        }
    }
}

export function test_cve202133196(mutable t: &testing::T) {
    let data: [byte] = [
        0x50, 0x4b, 0x03, 0x04, 0x14, 0x00, 0x08, 0x08, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x03, 0x00, 0x00, 0x00,
        0x01, 0x02, 0x03, 0x62, 0x61, 0x65, 0x03, 0x04, 0x00, 0x00, 0xff, 0xff, 0x50, 0x4b, 0x07,
        0x08, 0xbe, 0x20, 0x5c, 0x6c, 0x09, 0x00, 0x00, 0x00, 0x03, 0x00, 0x00, 0x00, 0x50, 0x4b,
        0x01, 0x02, 0x14, 0x00, 0x14, 0x00, 0x08, 0x08, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0xbe,
        0x20, 0x5c, 0x6c, 0x09, 0x00, 0x00, 0x00, 0x03, 0x00, 0x00, 0x00, 0x03, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01,
        0x02, 0x03, 0x50, 0x4b, 0x06, 0x06, 0x2c, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x2d,
        0x00, 0x2d, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0x31, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x3a, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x50, 0x4b,
        0x06, 0x07, 0x00, 0x00, 0x00, 0x00, 0x6b, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01,
        0x00, 0x00, 0x00, 0x50, 0x4b, 0x05, 0x06, 0x00, 0x00, 0x00, 0x00, 0xff, 0xff, 0xff, 0xff,
        0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0x00, 0x00
    ]
    let (_, mutable err) = new_reader(bytes::new_reader(data), data.length() as int64)
    if err != err_format {
        t.common.fatalf("unexpected error, got: %v, want: %v", err, err_format)
    }
    let mutable b = bytes::new_buffer(nil)
    let mutable w = new_writer(b)
    {
        let mutable i = 0
        while i < 5 {
            let (_, err) = w.create("")
            if err != nil {
                t.common.fatalf("Writer.Create failed: %s", err)
            }
            i += 1
        }
    }
    {
        let err = w.close()
        if err != nil {
            t.common.fatalf("Writer.Close failed: %s", err)
        }
    }
    let mutable r: &Reader = nil
    (r, err) = new_reader(bytes::new_reader(b.bytes()), b.len() as int64)
    if err != nil {
        t.common.fatalf("NewReader failed: %s", err)
    }
    if r.file.length() != 5 {
        t.common.errorf("Archive has unexpected number of files, got %d, want 5", r.file.length())
    }
}

export function test_cve202139293(mutable t: &testing::T) {
    let data: [byte] = [
        0x50, 0x4b, 0x06, 0x06, 0x05, 0x06, 0x31, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x50, 0x4b,
        0x06, 0x07, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01,
        0x00, 0x00, 0x50, 0x4b, 0x05, 0x06, 0x00, 0x1a, 0x00, 0x00, 0x00, 0x00, 0x00, 0x50, 0x4b,
        0x06, 0x07, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01,
        0x00, 0x00, 0x00, 0x50, 0x4b, 0x05, 0x06, 0x00, 0x31, 0x00, 0x00, 0x00, 0x00, 0xff, 0xff,
        0xff, 0x50, 0xfe, 0x00, 0xff, 0x00, 0x3a, 0x00, 0x00, 0x00, 0xff
    ]
    let (_, err) = new_reader(bytes::new_reader(data), data.length() as int64)
    if err != err_format {
        t.common.fatalf("unexpected error, got: %v, want: %v", err, err_format)
    }
}

export function test_cve202141772(mutable t: &testing::T) {
    t.setenv("GODEBUG", "zipinsecurepath=0")
    let data: [byte] = [
        0x50, 0x4b, 0x03, 0x04, 0x0a, 0x00, 0x00, 0x08, 0x00, 0x00, 0x06, 0x94, 0x05, 0x53, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00,
        0x2f, 0x50, 0x4b, 0x03, 0x04, 0x0a, 0x00, 0x00, 0x00, 0x00, 0x00, 0x78, 0x67, 0x2e, 0x53,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x02, 0x00, 0x00,
        0x00, 0x2f, 0x2f, 0x50, 0x4b, 0x03, 0x04, 0x0a, 0x00, 0x00, 0x00, 0x00, 0x00, 0x78, 0x67,
        0x2e, 0x53, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01,
        0x00, 0x00, 0x00, 0x5c, 0x50, 0x4b, 0x03, 0x04, 0x0a, 0x00, 0x00, 0x00, 0x00, 0x00, 0x91,
        0x68, 0x2e, 0x53, 0x85, 0x11, 0x4a, 0x0d, 0x0b, 0x00, 0x00, 0x00, 0x0b, 0x00, 0x00, 0x00,
        0x09, 0x00, 0x00, 0x00, 0x2f, 0x74, 0x65, 0x73, 0x74, 0x2e, 0x74, 0x78, 0x74, 0x68, 0x65,
        0x6c, 0x6c, 0x6f, 0x20, 0x77, 0x6f, 0x72, 0x6c, 0x64, 0x50, 0x4b, 0x01, 0x02, 0x14, 0x03,
        0x0a, 0x00, 0x00, 0x08, 0x00, 0x00, 0x06, 0x94, 0x05, 0x53, 0x00, 0x00, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x10, 0x00, 0xed, 0x41, 0x00, 0x00, 0x00, 0x00, 0x2f, 0x50, 0x4b, 0x01, 0x02,
        0x3f, 0x00, 0x0a, 0x00, 0x00, 0x00, 0x00, 0x00, 0x78, 0x67, 0x2e, 0x53, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x02, 0x00, 0x24, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x20, 0x00, 0x00, 0x00, 0x1f, 0x00, 0x00, 0x00, 0x2f, 0x2f, 0x0a,
        0x00, 0x20, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x18, 0x00, 0x93, 0x98, 0x25, 0x57,
        0x25, 0xa9, 0xd7, 0x01, 0x93, 0x98, 0x25, 0x57, 0x25, 0xa9, 0xd7, 0x01, 0x93, 0x98, 0x25,
        0x57, 0x25, 0xa9, 0xd7, 0x01, 0x50, 0x4b, 0x01, 0x02, 0x3f, 0x00, 0x0a, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x78, 0x67, 0x2e, 0x53, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x01, 0x00, 0x24, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x20, 0x00,
        0x00, 0x00, 0x3f, 0x00, 0x00, 0x00, 0x5c, 0x0a, 0x00, 0x20, 0x00, 0x00, 0x00, 0x00, 0x00,
        0x01, 0x00, 0x18, 0x00, 0x93, 0x98, 0x25, 0x57, 0x25, 0xa9, 0xd7, 0x01, 0x93, 0x98, 0x25,
        0x57, 0x25, 0xa9, 0xd7, 0x01, 0x93, 0x98, 0x25, 0x57, 0x25, 0xa9, 0xd7, 0x01, 0x50, 0x4b,
        0x01, 0x02, 0x3f, 0x00, 0x0a, 0x00, 0x00, 0x00, 0x00, 0x00, 0x91, 0x68, 0x2e, 0x53, 0x85,
        0x11, 0x4a, 0x0d, 0x0b, 0x00, 0x00, 0x00, 0x0b, 0x00, 0x00, 0x00, 0x09, 0x00, 0x24, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x20, 0x00, 0x00, 0x00, 0x5e, 0x00, 0x00, 0x00, 0x2f,
        0x74, 0x65, 0x73, 0x74, 0x2e, 0x74, 0x78, 0x74, 0x0a, 0x00, 0x20, 0x00, 0x00, 0x00, 0x00,
        0x00, 0x01, 0x00, 0x18, 0x00, 0xa9, 0x80, 0x51, 0x01, 0x26, 0xa9, 0xd7, 0x01, 0x31, 0xd1,
        0x57, 0x01, 0x26, 0xa9, 0xd7, 0x01, 0xdf, 0x48, 0x85, 0xf9, 0x25, 0xa9, 0xd7, 0x01, 0x50,
        0x4b, 0x05, 0x06, 0x00, 0x00, 0x00, 0x00, 0x04, 0x00, 0x04, 0x00, 0x31, 0x01, 0x00, 0x00,
        0x90, 0x00, 0x00, 0x00, 0x00, 0x00
    ]
    let (mutable r, mutable err) = new_reader(bytes::new_reader(data), data.length() as int64)
    if err != err_insecure_path {
        t.common.fatalf("Error reading the archive: %v", err)
    }
    let entry_names = ["/", "//", "\\", "/test.txt"]
    let mutable names: [string] = nil
    for f in r.file {
        names = names.appending(f.file_header.name)
        {
            let (_, err) = f.open()
            if err != nil {
                t.common.errorf("Error opening %q: %v", f.file_header.name, err)
            }
        }
        {
            let (_, err) = r.open(f.file_header.name)
            if err == nil {
                t.common.errorf("Opening %q with fs.FS API succeeded", f.file_header.name)
            }
        }
    }
    if not slices::equal(names, entry_names) {
        t.common.errorf("Unexpected file entries: %q", names)
    }
    {
        let (_, err) = r.open("")
        if err == nil {
            t.common.errorf("Opening %q with fs.FS API succeeded", "")
        }
    }
    {
        let (_, err) = r.open("test.txt")
        if err != nil {
            t.common.errorf("Error opening %q with fs.FS API: %v", "test.txt", err)
        }
    }
    let mutable dir_entries: [fs::DirEntry] = nil
    (dir_entries, err) = fs::read_dir(r, ".")
    if err != nil {
        t.common.fatalf("Error reading the root directory: %v", err)
    }
    if dir_entries.length() != 1 or dir_entries[0].name() != "test.txt" {
        t.common.errorf("Unexpected directory entries")
        for dir_entry in dir_entries {
            let (_, err) = r.open(dir_entry.name())
            t.common.logf("%q (Open error: %v)", dir_entry.name(), err)
        }
        t.common.fail_now()
    }
    let mutable info: fs::FileInfo = nil
    (info, err) = dir_entries[0].info()
    if err != nil {
        t.common.fatalf("Error reading info entry: %v", err)
    }
    {
        let name = info.name()
        if name != "test.txt" {
            t.common.errorf("Inconsistent name in info entry: %v", name)
        }
    }
}

export function test_under_size(mutable t: &testing::T) {
    let (mutable z, err) = open_reader("testdata/readme.zip")
    if err != nil {
        t.common.fatal(err)
    }
    defer z.close()
    for f in z.reader.file {
        f.file_header.uncompressed_size64 = 1
    }
    for f in z.reader.file {
        t.run(f.file_header.name, function(mutable t: &testing::T) {
            let (rd, mutable err) = f.open()
            if err != nil {
                t.common.fatal(err)
            }
            defer rd.close()
            (_, err) = io::copy(io::discard, rd)
            if err != err_format {
                t.common.fatalf("Error mismatch\n\tGot:  %v\n\tWant: %v", err, err_format)
            }
        })
    }
}

export function test_issue54801(mutable t: &testing::T) {
    for input in ["testdata/readme.zip", "testdata/dd.zip"] {
        let (mutable z, err) = open_reader(input)
        if err != nil {
            t.common.fatal(err)
        }
        defer z.close()
        for f in z.reader.file {
            f.file_header.name += "/"
            t.run(f.file_header.name, function(mutable t: &testing::T) {
                t.common.logf("CompressedSize64: %d, Flags: %#x", f.file_header.compressed_size64, f.file_header.flags)
                let (rd, err) = f.open()
                if err != nil {
                    t.common.fatal(err)
                }
                defer rd.close()
                let (n, got) = io::copy(io::discard, rd)
                if n != 0 or got != err_format {
                    t.common.fatalf("Error mismatch, got: %d, %v, want: %v", n, got, err_format)
                }
            })
        }
    }
}

export function test_insecure_paths(mutable t: &testing::T) {
    t.setenv("GODEBUG", "zipinsecurepath=0")
    for path in ["../foo", "/foo", "a/b/../../../c", "a\\b"] {
        let mutable buf = bytes::Buffer {}
        let mutable zw = new_writer(&buf)
        let (_, mutable err) = zw.create(path)
        if err != nil {
            t.common.errorf("zw.Create(%q) = %v", path, err)
            continue
        }
        zw.close()
        let mutable zr: &Reader = nil
        (zr, err) = new_reader(bytes::new_reader(buf.bytes()), buf.len() as int64)
        if err != err_insecure_path {
            t.common.errorf("NewReader for archive with file %q: got err %v, want ErrInsecurePath", path, err)
            continue
        }
        let mutable got_paths: [string] = nil
        for f in zr.file {
            got_paths = got_paths.appending(f.file_header.name)
        }
        if not slices::equal(got_paths, [path]) {
            t.common.errorf("NewReader for archive with file %q: got files %q", path, got_paths)
            continue
        }
    }
}

export function test_disable_insecure_path_check(mutable t: &testing::T) {
    t.setenv("GODEBUG", "zipinsecurepath=1")
    let mutable buf = bytes::Buffer {}
    let mutable zw = new_writer(&buf)
    const NAME = "/foo"
    let (_, mutable err) = zw.create(NAME)
    if err != nil {
        t.common.fatalf("zw.Create(%q) = %v", NAME, err)
    }
    zw.close()
    let mutable zr: &Reader = nil
    (zr, err) = new_reader(bytes::new_reader(buf.bytes()), buf.len() as int64)
    if err != nil {
        t.common.fatalf("NewReader with zipinsecurepath=1: got err %v, want nil", err)
    }
    let mutable got_paths: [string] = nil
    for f in zr.file {
        got_paths = got_paths.appending(f.file_header.name)
    }
    {
        let want = [NAME]
        if not slices::equal(got_paths, want) {
            t.common.errorf("NewReader with zipinsecurepath=1: got files %q, want %q", got_paths, want)
        }
    }
}

export function test_compressed_directory(mutable t: &testing::T) {
    let data: [byte] = [
        0x50, 0x4b, 0x03, 0x04, 0x14, 0x00, 0x08, 0x08, 0x08, 0x00, 0x49, 0x86, 0x81, 0x55, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x09, 0x00, 0x04, 0x00,
        0x4d, 0x45, 0x54, 0x41, 0x2d, 0x49, 0x4e, 0x46, 0x2f, 0xfe, 0xca, 0x00, 0x00, 0x03, 0x00,
        0x50, 0x4b, 0x07, 0x08, 0x00, 0x00, 0x00, 0x00, 0x02, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
        0x00, 0x50, 0x4b, 0x03, 0x04, 0x14, 0x00, 0x08, 0x08, 0x08, 0x00, 0x49, 0x86, 0x81, 0x55,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x14, 0x00, 0x00,
        0x00, 0x4d, 0x45, 0x54, 0x41, 0x2d, 0x49, 0x4e, 0x46, 0x2f, 0x4d, 0x41, 0x4e, 0x49, 0x46,
        0x45, 0x53, 0x54, 0x2e, 0x4d, 0x46, 0xf3, 0x4d, 0xcc, 0xcb, 0x4c, 0x4b, 0x2d, 0x2e, 0xd1,
        0x0d, 0x4b, 0x2d, 0x2a, 0xce, 0xcc, 0xcf, 0xb3, 0x52, 0x30, 0xd4, 0x33, 0xe0, 0xe5, 0x72,
        0x2e, 0x4a, 0x4d, 0x2c, 0x49, 0x4d, 0xd1, 0x75, 0xaa, 0x04, 0x0a, 0x00, 0x45, 0xf4, 0x0c,
        0x8d, 0x15, 0x34, 0xdc, 0xf3, 0xf3, 0xd3, 0x73, 0x52, 0x15, 0x3c, 0xf3, 0x92, 0xf5, 0x34,
        0x79, 0xb9, 0x78, 0xb9, 0x00, 0x50, 0x4b, 0x07, 0x08, 0x93, 0x7e, 0x93, 0xaf, 0x3b, 0x00,
        0x00, 0x00, 0x3c, 0x00, 0x00, 0x00, 0x50, 0x4b, 0x01, 0x02, 0x14, 0x00, 0x14, 0x00, 0x08,
        0x08, 0x08, 0x00, 0x49, 0x86, 0x81, 0x55, 0x00, 0x00, 0x00, 0x00, 0x02, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x09, 0x00, 0x04, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x4d, 0x45, 0x54, 0x41, 0x2d, 0x49, 0x4e, 0x46,
        0x2f, 0xfe, 0xca, 0x00, 0x00, 0x50, 0x4b, 0x01, 0x02, 0x14, 0x00, 0x14, 0x00, 0x08, 0x08,
        0x08, 0x00, 0x49, 0x86, 0x81, 0x55, 0x93, 0x7e, 0x93, 0xaf, 0x3b, 0x00, 0x00, 0x00, 0x3c,
        0x00, 0x00, 0x00, 0x14, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x3d, 0x00, 0x00, 0x00, 0x4d, 0x45, 0x54, 0x41, 0x2d, 0x49, 0x4e, 0x46, 0x2f,
        0x4d, 0x41, 0x4e, 0x49, 0x46, 0x45, 0x53, 0x54, 0x2e, 0x4d, 0x46, 0x50, 0x4b, 0x05, 0x06,
        0x00, 0x00, 0x00, 0x00, 0x02, 0x00, 0x02, 0x00, 0x7d, 0x00, 0x00, 0x00, 0xba, 0x00, 0x00,
        0x00, 0x00, 0x00
    ]
    let (r, err) = new_reader(bytes::new_reader(data), data.length() as int64)
    if err != nil {
        t.common.fatalf("unexpected error: %v", err)
    }
    for f in r.file {
        let (r, err) = f.open()
        if err != nil {
            t.common.fatalf("unexpected error: %v", err)
        }
        {
            let (_, err) = io::copy(io::discard, r)
            if err != nil {
                t.common.fatalf("unexpected error: %v", err)
            }
        }
    }
}

export function test_base_offset_plus_overflow(mutable t: &testing::T) {
    let data: [byte] = [
        0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20,
        0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20,
        0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0xff, 0xff, 0x20, 0x20, 0x20,
        0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20,
        0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20,
        0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20,
        0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20,
        0x20, 0x20, 0x50, 0x4b, 0x06, 0x06, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20,
        0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20,
        0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0xff, 0xff, 0x20, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x20, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0x80, 0x50, 0x4b,
        0x06, 0x07, 0x00, 0x00, 0x00, 0x00, 0x6b, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01,
        0x00, 0x00, 0x00, 0x50, 0x4b, 0x05, 0x06, 0x20, 0x20, 0x20, 0x20, 0xff, 0xff, 0xff, 0xff,
        0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0x20, 0x00
    ]
    defer function() {
        {
            let r = recover()
            if r != nil {
                t.common.fatalf("NewReader panicked: %s", r)
            }
        }
    }()
    new_reader(bytes::new_reader(data), (data.length() as int64) + 1875)
}

export function benchmark_reader_one_deep_dir(mutable b: &testing::B) {
    let mutable buf = bytes::Buffer {}
    let mutable zw = new_writer(&buf)
    for i in 0..<4000 {
        let name = strings::repeat("a/", i) + "data"
        zw.create_header(&FileHeader { name: name, method: STORE })
    }
    {
        let err = zw.close()
        if err != nil {
            b.common.fatal(err)
        }
    }
    let data = buf.bytes()
    while b.loop() {
        let (mutable zr, err) = new_reader(bytes::new_reader(data), data.length() as int64)
        if err != nil {
            b.common.fatal(err)
        }
        zr.open("does-not-exist")
    }
}

export function benchmark_reader_many_deep_dirs(mutable b: &testing::B) {
    let mutable buf = bytes::Buffer {}
    let mutable zw = new_writer(&buf)
    for i in 0..<2850 {
        let mutable name = fmt::sprintf("%x", i)
        name = strings::repeat("/" + name, i + 1)[1..]
        zw.create_header(&FileHeader { name: name, method: STORE })
    }
    {
        let err = zw.close()
        if err != nil {
            b.common.fatal(err)
        }
    }
    let data = buf.bytes()
    while b.loop() {
        let (mutable zr, err) = new_reader(bytes::new_reader(data), data.length() as int64)
        if err != nil {
            b.common.fatal(err)
        }
        zr.open("does-not-exist")
    }
}

export function benchmark_reader_many_shallow_files(mutable b: &testing::B) {
    let mutable buf = bytes::Buffer {}
    let mutable zw = new_writer(&buf)
    for i in 0..<310000 {
        let name = fmt::sprintf("%v", i)
        zw.create_header(&FileHeader { name: name, method: STORE })
    }
    {
        let err = zw.close()
        if err != nil {
            b.common.fatal(err)
        }
    }
    let data = buf.bytes()
    while b.loop() {
        let (mutable zr, err) = new_reader(bytes::new_reader(data), data.length() as int64)
        if err != nil {
            b.common.fatal(err)
        }
        zr.open("does-not-exist")
    }
}
