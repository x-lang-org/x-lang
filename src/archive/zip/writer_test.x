// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/archive/zip/writer_test.go
module zip

import bytes
import compress.flate
import encoding.binary
import fmt
import hash.crc32
import io
import io.fs
import math.rand
import os
import strings
import testing
import testing.fstest
import time

export struct WriteTest {
    export name: string,
    export data: [byte],
    export method: uint16,
    export mode: fs::FileMode,
}

let mutable write_tests: [WriteTest] = [WriteTest {
    name: "foo",
    data: "Rabbits, guinea pigs, gophers, marsupial rats, and quolls." as [byte],
    method: STORE,
    mode: 0o666,
}, WriteTest { name: "bar", data: nil, method: DEFLATE, mode: 0o644 }, WriteTest { name: "setuid", data: "setuid file" as [byte], method: DEFLATE, mode: 0o755 | fs::MODE_SETUID }, WriteTest { name: "setgid", data: "setgid file" as [byte], method: DEFLATE, mode: 0o755 | fs::MODE_SETGID }, WriteTest { name: "symlink", data: "../link/target" as [byte], method: DEFLATE, mode: 0o755 | fs::MODE_SYMLINK }, WriteTest { name: "device", data: "device file" as [byte], method: DEFLATE, mode: 0o755 | fs::MODE_DEVICE }, WriteTest {
    name: "chardevice",
    data: "char device file" as [byte],
    method: DEFLATE,
    mode: 0o755 | fs::MODE_DEVICE | fs::MODE_CHAR_DEVICE,
}]

export function test_writer(mutable t: &testing::T) {
    let large_data = ([byte])::with_length(1 << 17)
    {
        let (_, err) = rand::read(large_data)
        if err != nil {
            t.common.fatal("rand.Read failed:", err)
        }
    }
    write_tests[1].data = large_data
    defer function() {
        write_tests[1].data = nil
    }()
    let mutable buf = &bytes::Buffer {}
    let mutable w = new_writer(buf)
    for wt in write_tests {
        test_create(t, w, &wt)
    }
    {
        let err = w.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    let (r, err) = new_reader(bytes::new_reader(buf.bytes()), buf.len() as int64)
    if err != nil {
        t.common.fatal(err)
    }
    for (i, wt) in write_tests {
        test_read_file(t, r.file[i], &wt)
    }
}

// test_writer_comment is test for EOCD comment read/write.
export function test_writer_comment(mutable t: &testing::T) {
    let tests: [struct { comment: string, ok: boolean }] = [struct { comment: string, ok: boolean } { comment: "hi, hello", ok: true }, struct { comment: string, ok: boolean } { comment: "hi, こんにちわ", ok: true }, struct { comment: string, ok: boolean } { comment: strings::repeat("a", UINT16MAX), ok: true }, struct { comment: string, ok: boolean } { comment: strings::repeat("a", UINT16MAX + 1), ok: false }]
    for test in tests {
        let mutable buf = &bytes::Buffer {}
        let mutable w = new_writer(buf)
        {
            let err = w.set_comment(test.comment)
            if err != nil {
                if test.ok {
                    t.common.fatalf("SetComment: unexpected error %v", err)
                }
                continue
            } else {
                if not test.ok {
                    t.common.fatalf("SetComment: unexpected success, want error")
                }
            }
        }
        {
            let err = w.close()
            if test.ok == (err != nil) {
                t.common.fatal(err)
            }
        }
        if w.closed != test.ok {
            t.common.fatalf("Writer.closed: got %v, want %v", w.closed, test.ok)
        }
        if not test.ok {
            continue
        }
        let (r, err) = new_reader(bytes::new_reader(buf.bytes()), buf.len() as int64)
        if err != nil {
            t.common.fatal(err)
        }
        if r.comment != test.comment {
            t.common.fatalf("Reader.Comment: got %v, want %v", r.comment, test.comment)
        }
    }
}

export function test_writer_utf8(mutable t: &testing::T) {
    let utf8_tests: [struct { name: string, comment: string, non_utf8: boolean, flags: uint16 }] = [struct { name: string, comment: string, non_utf8: boolean, flags: uint16 } { name: "hi, hello", comment: "in the world", flags: 0x8 }, struct { name: string, comment: string, non_utf8: boolean, flags: uint16 } { name: "hi, こんにちわ", comment: "in the world", flags: 0x808 }, struct { name: string, comment: string, non_utf8: boolean, flags: uint16 } {
        name: "hi, こんにちわ",
        comment: "in the world",
        non_utf8: true,
        flags: 0x8,
    }, struct { name: string, comment: string, non_utf8: boolean, flags: uint16 } { name: "hi, hello", comment: "in the 世界", flags: 0x808 }, struct { name: string, comment: string, non_utf8: boolean, flags: uint16 } { name: "hi, こんにちわ", comment: "in the 世界", flags: 0x808 }, struct { name: string, comment: string, non_utf8: boolean, flags: uint16 } { name: "the replacement rune is �", comment: "the replacement rune is �", flags: 0x808 }, struct { name: string, comment: string, non_utf8: boolean, flags: uint16 } { name: "\x93\xfa\x96{\x8c\xea.txt", comment: "in the 世界", flags: 0x008 }]
    let mutable buf = &bytes::Buffer {}
    let mutable w = new_writer(buf)
    for test in utf8_tests {
        let h = &FileHeader { name: test.name, comment: test.comment, non_utf8: test.non_utf8, method: DEFLATE }
        let (w, err) = w.create_header(h)
        if err != nil {
            t.common.fatal(err)
        }
        w.write([])
    }
    {
        let err = w.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    let (r, err) = new_reader(bytes::new_reader(buf.bytes()), buf.len() as int64)
    if err != nil {
        t.common.fatal(err)
    }
    for (i, test) in utf8_tests {
        let flags = r.file[i].file_header.flags
        if flags != test.flags {
            t.common.errorf("CreateHeader(name=%q comment=%q nonUTF8=%v): flags=%#x, want %#x", test.name, test.comment, test.non_utf8, flags, test.flags)
        }
    }
}

export function test_writer_time(mutable t: &testing::T) {
    let mutable buf = bytes::Buffer {}
    let h = &FileHeader { name: "test.txt", modified: time::date(2017, 10, 31, 21, 11, 57, 0, time_zone(-7 * time::HOUR)) }
    let mutable w = new_writer(&buf)
    {
        let (_, err) = w.create_header(h)
        if err != nil {
            t.common.fatalf("unexpected CreateHeader error: %v", err)
        }
    }
    {
        let err = w.close()
        if err != nil {
            t.common.fatalf("unexpected Close error: %v", err)
        }
    }
    let (want, err) = os::read_file("testdata/time-go.zip")
    if err != nil {
        t.common.fatalf("unexpected ReadFile error: %v", err)
    }
    {
        let got = buf.bytes()
        if not bytes::equal(got, want) {
            fmt::printf("%x\n%x\n", got, want)
            t.common.error("contents of time-go.zip differ")
        }
    }
}

export function test_writer_offset(mutable t: &testing::T) {
    let large_data = ([byte])::with_length(1 << 17)
    {
        let (_, err) = rand::read(large_data)
        if err != nil {
            t.common.fatal("rand.Read failed:", err)
        }
    }
    write_tests[1].data = large_data
    defer function() {
        write_tests[1].data = nil
    }()
    let mutable buf = &bytes::Buffer {}
    let existing_data: [byte] = [1, 2, 3, 1, 2, 3, 1, 2, 3]
    let (n, _) = buf.write(existing_data)
    let mutable w = new_writer(buf)
    w.set_offset(n as int64)
    for wt in write_tests {
        test_create(t, w, &wt)
    }
    {
        let err = w.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    let (r, err) = new_reader(bytes::new_reader(buf.bytes()), buf.len() as int64)
    if err != nil {
        t.common.fatal(err)
    }
    for (i, wt) in write_tests {
        test_read_file(t, r.file[i], &wt)
    }
}

export function test_writer_flush(mutable t: &testing::T) {
    let mutable buf = bytes::Buffer {}
    let mutable w = new_writer(struct { export writer: io::Writer } { writer: &buf })
    let (_, err) = w.create("foo")
    if err != nil {
        t.common.fatal(err)
    }
    if buf.len() > 0 {
        t.common.fatalf("Unexpected %d bytes already in buffer", buf.len())
    }
    {
        let err = w.flush()
        if err != nil {
            t.common.fatal(err)
        }
    }
    if buf.len() == 0 {
        t.common.fatal("No bytes written after Flush")
    }
}

export function test_writer_dir(mutable t: &testing::T) {
    let mutable w = new_writer(io::discard)
    let (dw, err) = w.create("dir/")
    if err != nil {
        t.common.fatal(err)
    }
    {
        let (_, err) = dw.write(nil)
        if err != nil {
            t.common.errorf("Write(nil) to directory: got %v, want nil", err)
        }
    }
    {
        let (_, err) = dw.write("hello" as [byte])
        if err == nil {
            t.common.error("Write(\"hello\") to directory: got nil error, want non-nil")
        }
    }
}

export function test_writer_dir_attributes(mutable t: &testing::T) {
    let mutable buf = bytes::Buffer {}
    let mutable w = new_writer(&buf)
    {
        let (_, err) = w.create_header(&FileHeader { name: "dir/", method: DEFLATE, compressed_size64: 1234, uncompressed_size64: 5678 })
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
    let mutable b = buf.bytes()
    let sig: [byte; 4] = ([byte; 4])::zero()
    binary::little_endian.put_uint32(sig[..], FILE_HEADER_SIGNATURE as uint32)
    let idx = bytes::index(b, sig[..])
    if idx == -1 {
        t.common.fatal("file header not found")
    }
    b = b[idx..]
    if not bytes::equal(b[6..<10], [0, 0, 0, 0]) {
        t.common.errorf("unexpected method and flags: %v", b[6..<10])
    }
    if not bytes::equal(b[14..<26], ([byte])::with_length(12)) {
        t.common.errorf("unexpected crc, compress and uncompressed size to be 0 was: %v", b[14..<26])
    }
    binary::little_endian.put_uint32(sig[..], DATA_DESCRIPTOR_SIGNATURE as uint32)
    if bytes::contains(b, sig[..]) {
        t.common.error("there should be no data descriptor")
    }
}

export function test_writer_copy(mutable t: &testing::T) {
    let mutable buf = &bytes::Buffer {}
    let mutable w = new_writer(buf)
    for wt in write_tests {
        test_create(t, w, &wt)
    }
    {
        let err = w.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    let (src, mutable err) = new_reader(bytes::new_reader(buf.bytes()), buf.len() as int64)
    if err != nil {
        t.common.fatal(err)
    }
    for (i, wt) in write_tests {
        test_read_file(t, src.file[i], &wt)
    }
    let mutable buf2 = &bytes::Buffer {}
    let mutable dst = new_writer(buf2)
    for f in src.file {
        {
            let err = dst.copy(f)
            if err != nil {
                t.common.fatal(err)
            }
        }
    }
    {
        let err = dst.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable r: &Reader = nil
    (r, err) = new_reader(bytes::new_reader(buf2.bytes()), buf2.len() as int64)
    if err != nil {
        t.common.fatal(err)
    }
    for (i, wt) in write_tests {
        test_read_file(t, r.file[i], &wt)
    }
}

export function test_writer_create_raw(mutable t: &testing::T) {
    let mutable files: [struct { name: string, content: [byte], method: uint16, flags: uint16, crc32: uint32, uncompressed_size: uint64, compressed_size: uint64 }] = [struct { name: string, content: [byte], method: uint16, flags: uint16, crc32: uint32, uncompressed_size: uint64, compressed_size: uint64 } {
        name: "small store w desc",
        content: "gophers" as [byte],
        method: STORE,
        flags: 0x8,
    }, struct { name: string, content: [byte], method: uint16, flags: uint16, crc32: uint32, uncompressed_size: uint64, compressed_size: uint64 } { name: "small deflate wo desc", content: bytes::repeat("abcdefg" as [byte], 2048), method: DEFLATE }]
    let mutable archive = &bytes::Buffer {}
    let mutable w = new_writer(archive)
    for i in 0..<files.length() {
        let mutable f = &files[i]
        f.crc32 = crc32::checksum_ieee(f.content)
        let size = f.content.length() as uint64
        f.uncompressed_size = size
        f.compressed_size = size
        let mutable compressed_content: [byte] = nil
        if f.method == DEFLATE {
            let mutable buf = bytes::Buffer {}
            let (mutable w, mutable err) = flate::new_writer(&buf, flate::BEST_SPEED)
            if err != nil {
                t.common.fatalf("flate.NewWriter err = %v", err)
            }
            (_, err) = w.write(f.content)
            if err != nil {
                t.common.fatalf("flate Write err = %v", err)
            }
            err = w.close()
            if err != nil {
                t.common.fatalf("flate Writer.Close err = %v", err)
            }
            compressed_content = buf.bytes()
            f.compressed_size = compressed_content.length() as uint64
        }
        let h = &FileHeader {
            name: f.name,
            method: f.method,
            flags: f.flags,
            crc32: f.crc32,
            compressed_size64: f.compressed_size,
            uncompressed_size64: f.uncompressed_size,
        }
        let (w, mutable err) = w.create_raw(h)
        if err != nil {
            t.common.fatal(err)
        }
        if compressed_content != nil {
            (_, err) = w.write(compressed_content)
        } else {
            (_, err) = w.write(f.content)
        }
        if err != nil {
            t.common.fatalf("%s Write got %v; want nil", f.name, err)
        }
    }
    {
        let err = w.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    let (r, err) = new_reader(bytes::new_reader(archive.bytes()), archive.len() as int64)
    if err != nil {
        t.common.fatal(err)
    }
    for (i, want) in files {
        let mutable got = r.file[i]
        if got.file_header.name != want.name {
            t.common.errorf("got Name %s; want %s", got.file_header.name, want.name)
        }
        if got.file_header.method != want.method {
            t.common.errorf("%s: got Method %#x; want %#x", want.name, got.file_header.method, want.method)
        }
        if got.file_header.flags != want.flags {
            t.common.errorf("%s: got Flags %#x; want %#x", want.name, got.file_header.flags, want.flags)
        }
        if got.file_header.crc32 != want.crc32 {
            t.common.errorf("%s: got CRC32 %#x; want %#x", want.name, got.file_header.crc32, want.crc32)
        }
        if got.file_header.compressed_size64 != want.compressed_size {
            t.common.errorf("%s: got CompressedSize64 %d; want %d", want.name, got.file_header.compressed_size64, want.compressed_size)
        }
        if got.file_header.uncompressed_size64 != want.uncompressed_size {
            t.common.errorf("%s: got UncompressedSize64 %d; want %d", want.name, got.file_header.uncompressed_size64, want.uncompressed_size)
        }
        let (r, mutable err) = got.open()
        if err != nil {
            t.common.errorf("%s: Open err = %v", got.file_header.name, err)
            continue
        }
        let mutable buf: [byte] = nil
        (buf, err) = io::read_all(r)
        if err != nil {
            t.common.errorf("%s: ReadAll err = %v", got.file_header.name, err)
            continue
        }
        if not bytes::equal(buf, want.content) {
            t.common.errorf("%v: ReadAll returned unexpected bytes", got.file_header.name)
        }
    }
}

function test_create(mutable t: &testing::T, mutable w: &Writer, wt: &WriteTest) {
    let mutable header = &FileHeader { name: wt.name, method: wt.method }
    if wt.mode != 0 {
        header.set_mode(wt.mode)
    }
    let (f, mutable err) = w.create_header(header)
    if err != nil {
        t.common.fatal(err)
    }
    (_, err) = f.write(wt.data)
    if err != nil {
        t.common.fatal(err)
    }
}

function test_read_file(mutable t: &testing::T, mutable f: &File, wt: &WriteTest) {
    if f.file_header.name != wt.name {
        t.common.fatalf("File name: got %q, want %q", f.file_header.name, wt.name)
    }
    test_file_mode(t, f, wt.mode)
    let (rc, mutable err) = f.open()
    if err != nil {
        t.common.fatalf("opening %s: %v", f.file_header.name, err)
    }
    let mutable b: [byte] = nil
    (b, err) = io::read_all(rc)
    if err != nil {
        t.common.fatalf("reading %s: %v", f.file_header.name, err)
    }
    err = rc.close()
    if err != nil {
        t.common.fatalf("closing %s: %v", f.file_header.name, err)
    }
    if not bytes::equal(b, wt.data) {
        t.common.errorf("File contents %q, want %q", b, wt.data)
    }
}

export function benchmark_compressed_zip_garbage(mutable b: &testing::B) {
    let big_buf = bytes::repeat("a" as [byte], 1 << 20)
    let run_once = function(mutable buf: &bytes::Buffer) {
        buf.reset()
        let mutable zw = new_writer(buf)
        {
            let mutable j = 0
            while j < 3 {
                let (w, _) = zw.create_header(&FileHeader { name: "foo", method: DEFLATE })
                w.write(big_buf)
                j += 1
            }
        }
        zw.close()
    }
    b.report_allocs()
    run_once(&bytes::Buffer {})
    b.reset_timer()
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable buf = bytes::Buffer {}
        while pb.next() {
            run_once(&buf)
        }
    })
}

function write_tests_to_fs(tests: [WriteTest]) -> fs::FS {
    let mutable fsys = fstest::MapFS::new()
    for wt in tests {
        fsys[wt.name] = &fstest::MapFile { data: wt.data, mode: wt.mode }
    }
    return fsys
}

export function test_writer_add_fs(mutable t: &testing::T) {
    let mutable buf = &bytes::Buffer {}
    let mutable w = new_writer(buf)
    let mutable tests: [WriteTest] = [WriteTest { name: "emptyfolder", mode: 0o755 | os::MODE_DIR }, WriteTest { name: "file.go", data: "hello" as [byte], mode: 0o644 }, WriteTest { name: "subfolder/another.go", data: "world" as [byte], mode: 0o644 }]
    let mutable err = w.add_fs(write_tests_to_fs(tests))
    if err != nil {
        t.common.fatal(err)
    }
    {
        let err = w.close()
        if err != nil {
            t.common.fatal(err)
        }
    }
    tests = tests[..<2].clip().appending_all([WriteTest { name: "subfolder", mode: 0o555 | os::MODE_DIR }, tests[2]])
    let mutable r: &Reader = nil
    (r, err) = new_reader(bytes::new_reader(buf.bytes()), buf.len() as int64)
    if err != nil {
        t.common.fatal(err)
    }
    for (i, wt) in tests {
        if wt.mode.is_dir() {
            wt.name += "/"
        }
        test_read_file(t, r.file[i], &wt)
    }
}

export function test_issue61875(mutable t: &testing::T) {
    let buf = &bytes::Buffer {}
    let mutable w = new_writer(buf)
    let tests: [WriteTest] = [WriteTest { name: "symlink", data: "../link/target" as [byte], method: DEFLATE, mode: 0o755 | fs::MODE_SYMLINK }, WriteTest { name: "device", data: "" as [byte], method: DEFLATE, mode: 0o755 | fs::MODE_DEVICE }]
    let err = w.add_fs(write_tests_to_fs(tests))
    if err == nil {
        t.common.errorf("expected error, got nil")
    }
}
