// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/archive/tar/writer_test.x
module tar

import bytes
import encoding.hex
import errors
import internal.obscuretestdata
import io
import io.fs
import maps
import os
import path
import slices
import sort
import strings
import testing
import testing.fstest
import testing.iotest
import time

function bytediff(a: [byte], b: [byte]) -> string {
    const UNIQUE_A = "-  "
    const UNIQUE_B = "+  "
    const IDENTITY = "   "
    let mutable ss: [string] = nil
    let mutable sa = strings::split(strings::trim_space(hex::dump(a)), "\n")
    let mutable sb = strings::split(strings::trim_space(hex::dump(b)), "\n")
    while sa.length() > 0 and sb.length() > 0 {
        if sa[0] == sb[0] {
            ss = ss.appending(IDENTITY + sa[0])
        } else {
            ss = ss.appending(UNIQUE_A + sa[0])
            ss = ss.appending(UNIQUE_B + sb[0])
        }
        (sa, sb) = (sa[1..], sb[1..])
    }
    while sa.length() > 0 {
        ss = ss.appending(UNIQUE_A + sa[0])
        sa = sa[1..]
    }
    while sb.length() > 0 {
        ss = ss.appending(UNIQUE_B + sb[0])
        sb = sb[1..]
    }
    return strings::join(ss, "\n")
}

export function test_writer(mutable t: &testing::T) {
    struct TestHeader {
        hdr: Header,
        want_err: Error,
    }
    struct TestWrite {
        str: string,
        want_cnt: integer,
        want_err: Error,
    }
    struct TestReadFrom {
        ops: FileOps,
        want_cnt: int64,
        want_err: Error,
    }
    struct TestClose {
        want_err: Error,
    }
    type TestFnc = any
    let vectors: [struct { file: string, obscured: boolean, tests: [TestFnc] }] = [struct { file: string, obscured: boolean, tests: [TestFnc] } { file: "testdata/writer.tar", tests: [TestHeader { hdr: Header {
        typeflag: TYPE_REG,
        name: "small.txt",
        size: 5,
        mode: 0o640,
        uid: 73025,
        gid: 5000,
        uname: "dsymonds",
        gname: "eng",
        mod_time: time::unix(1246508266, 0),
    }, want_err: nil }, TestWrite { str: "Kilts", want_cnt: 5, want_err: nil }, TestHeader { hdr: Header {
        typeflag: TYPE_REG,
        name: "small2.txt",
        size: 11,
        mode: 0o640,
        uid: 73025,
        uname: "dsymonds",
        gname: "eng",
        gid: 5000,
        mod_time: time::unix(1245217492, 0),
    }, want_err: nil }, TestWrite { str: "Google.com\n", want_cnt: 11, want_err: nil }, TestHeader { hdr: Header {
        typeflag: TYPE_SYMLINK,
        name: "link.txt",
        linkname: "small.txt",
        mode: 0o777,
        uid: 1000,
        gid: 1000,
        uname: "strings",
        gname: "strings",
        mod_time: time::unix(1314603082, 0),
    }, want_err: nil }, TestWrite { str: "", want_cnt: 0, want_err: nil }, TestClose { want_err: nil }] }, struct { file: string, obscured: boolean, tests: [TestFnc] } { file: "testdata/writer-big.tar", tests: [TestHeader { hdr: Header {
        typeflag: TYPE_REG,
        name: "tmp/16gig.txt",
        size: 16 << 30,
        mode: 0o640,
        uid: 73025,
        gid: 5000,
        uname: "dsymonds",
        gname: "eng",
        mod_time: time::unix(1254699560, 0),
        format: FORMAT_GNU,
    }, want_err: nil }] }, struct { file: string, obscured: boolean, tests: [TestFnc] } { file: "testdata/writer-big-long.tar.base64", obscured: true, tests: [TestHeader { hdr: Header {
        typeflag: TYPE_REG,
        name: strings::repeat("longname/", 15) + "16gig.txt",
        size: 16 << 30,
        mode: 0o644,
        uid: 1000,
        gid: 1000,
        uname: "guillaume",
        gname: "guillaume",
        mod_time: time::unix(1399583047, 0),
    }, want_err: nil }] }, struct { file: string, obscured: boolean, tests: [TestFnc] } { file: "testdata/ustar.tar", tests: [TestHeader { hdr: Header {
        typeflag: TYPE_REG,
        name: strings::repeat("longname/", 15) + "file.txt",
        size: 6,
        mode: 0o644,
        uid: 501,
        gid: 20,
        uname: "shane",
        gname: "staff",
        mod_time: time::unix(1360135598, 0),
    }, want_err: nil }, TestWrite { str: "hello\n", want_cnt: 6, want_err: nil }, TestClose { want_err: nil }] }, struct { file: string, obscured: boolean, tests: [TestFnc] } { file: "testdata/hardlink.tar", tests: [TestHeader { hdr: Header {
        typeflag: TYPE_REG,
        name: "file.txt",
        size: 15,
        mode: 0o644,
        uid: 1000,
        gid: 100,
        uname: "vbatts",
        gname: "users",
        mod_time: time::unix(1425484303, 0),
    }, want_err: nil }, TestWrite { str: "Slartibartfast\n", want_cnt: 15, want_err: nil }, TestHeader { hdr: Header {
        typeflag: TYPE_LINK,
        name: "hard.txt",
        linkname: "file.txt",
        mode: 0o644,
        uid: 1000,
        gid: 100,
        uname: "vbatts",
        gname: "users",
        mod_time: time::unix(1425484303, 0),
    }, want_err: nil }, TestWrite { str: "", want_cnt: 0, want_err: nil }, TestClose { want_err: nil }] }, struct { file: string, obscured: boolean, tests: [TestFnc] } { tests: [TestHeader { hdr: Header { typeflag: TYPE_REG, name: "bad-null.txt", xattrs: { "null\x00null\x00": "fizzbuzz" } }, want_err: HeaderError::with_length(0) }] }, struct { file: string, obscured: boolean, tests: [TestFnc] } { tests: [TestHeader { hdr: Header { typeflag: TYPE_REG, name: "null\x00.txt" }, want_err: HeaderError::with_length(0) }] }, struct { file: string, obscured: boolean, tests: [TestFnc] } { file: "testdata/pax-records.tar", tests: [TestHeader { hdr: Header {
        typeflag: TYPE_REG,
        name: "file",
        uname: strings::repeat("long", 10),
        pax_records: { "path": "FILE", "GNU.sparse.map": "0,0", "comment": "Hello, 世界", "GOLANG.pkg": "tar" },
    }, want_err: nil }, TestClose { want_err: nil }] }, struct { file: string, obscured: boolean, tests: [TestFnc] } { file: "testdata/pax-global-records.tar", tests: [TestHeader { hdr: Header { typeflag: TYPE_X_GLOBAL_HEADER, pax_records: { "path": "global1", "mtime": "1500000000.0" } }, want_err: nil }, TestHeader { hdr: Header { typeflag: TYPE_REG, name: "file1" }, want_err: nil }, TestHeader { hdr: Header { typeflag: TYPE_REG, name: "file2", pax_records: { "path": "file2" } }, want_err: nil }, TestHeader { hdr: Header { typeflag: TYPE_X_GLOBAL_HEADER, pax_records: { "path": "" } }, want_err: nil }, TestHeader { hdr: Header { typeflag: TYPE_REG, name: "file3" }, want_err: nil }, TestHeader { hdr: Header {
        typeflag: TYPE_REG,
        name: "file4",
        mod_time: time::unix(1400000000, 0),
        pax_records: { "mtime": "1400000000" },
    }, want_err: nil }, TestClose { want_err: nil }] }, struct { file: string, obscured: boolean, tests: [TestFnc] } { file: "testdata/gnu-utf8.tar", tests: [TestHeader { hdr: Header {
        typeflag: TYPE_REG,
        name: "☺☻☹☺☻☹☺☻☹☺☻☹☺☻☹☺☻☹☺☻☹☺☻☹☺☻☹☺☻☹☺☻☹☺☻☹☺☻☹☺☻☹☺☻☹☺☻☹☺☻☹☺☻☹",
        mode: 0o644,
        uid: 1000,
        gid: 1000,
        uname: "☺",
        gname: "⚹",
        mod_time: time::unix(0, 0),
        format: FORMAT_GNU,
    }, want_err: nil }, TestClose { want_err: nil }] }, struct { file: string, obscured: boolean, tests: [TestFnc] } { file: "testdata/gnu-not-utf8.tar", tests: [TestHeader { hdr: Header {
        typeflag: TYPE_REG,
        name: "hi\x80\x81\x82\x83bye",
        mode: 0o644,
        uid: 1000,
        gid: 1000,
        uname: "rawr",
        gname: "dsnet",
        mod_time: time::unix(0, 0),
        format: FORMAT_GNU,
    }, want_err: nil }, TestClose { want_err: nil }] }, struct { file: string, obscured: boolean, tests: [TestFnc] } { file: "testdata/trailing-slash.tar", tests: [TestHeader { hdr: Header { name: strings::repeat("123456789/", 30) }, want_err: nil }, TestClose { want_err: nil }] }, struct { file: string, obscured: boolean, tests: [TestFnc] } { file: "testdata/file-and-dir.tar", tests: [TestHeader { hdr: Header { name: "small.txt", size: 5 }, want_err: nil }, TestWrite { str: "Kilts", want_cnt: 5, want_err: nil }, TestHeader { hdr: Header { name: "dir/" }, want_err: nil }, TestClose { want_err: nil }] }]
    let equal_error = function(x: Error, y: Error) -> boolean {
        let (_, ok1) = try_as<HeaderError>(x)
        let (_, ok2) = try_as<HeaderError>(y)
        if ok1 or ok2 {
            return ok1 and ok2
        }
        return x == y
    }
    for v in vectors {
        t.run(strings::trim_suffix(path::base(v.file), ".base64"), function(mutable t: &testing::T) {
            const MAX_SIZE = 10 << 10
            let mutable buf = &bytes::Buffer {}
            let mutable tw = new_writer(iotest::truncate_writer(buf, MAX_SIZE))
            for (i, tf) in v.tests {
                {
                    let tf = tf
                    when tf is {
                        TestHeader as tf => {
                            let err = tw.write_header(&tf.hdr)
                            if not equal_error(err, tf.want_err) {
                                t.fatalf("test %d, WriteHeader() = %v, want %v", i, err, tf.want_err)
                            }
                        }
                        TestWrite as tf => {
                            let (got, err) = tw.write(tf.str as [byte])
                            if got != tf.want_cnt or not equal_error(err, tf.want_err) {
                                t.fatalf("test %d, Write() = (%d, %v), want (%d, %v)", i, got, err, tf.want_cnt, tf.want_err)
                            }
                        }
                        TestReadFrom as tf => {
                            let f = &TestFile { ops: tf.ops }
                            let (got, err) = tw.read_from(f)
                            {
                                let (_, ok) = try_as<TestError>(err)
                                if ok {
                                    t.errorf("test %d, ReadFrom(): %v", i, err)
                                } else if got != tf.want_cnt or not equal_error(err, tf.want_err) {
                                    t.errorf("test %d, ReadFrom() = (%d, %v), want (%d, %v)", i, got, err, tf.want_cnt, tf.want_err)
                                }
                            }
                            if f.ops.length() > 0 {
                                t.errorf("test %d, expected %d more operations", i, f.ops.length())
                            }
                        }
                        TestClose as tf => {
                            let err = tw.close()
                            if not equal_error(err, tf.want_err) {
                                t.fatalf("test %d, Close() = %v, want %v", i, err, tf.want_err)
                            }
                        }
                        _ => {
                            t.fatalf("test %d, unknown test operation: %T", i, tf)
                        }
                    }
                }
            }
            if v.file != "" {
                let mutable path = v.file
                if v.obscured {
                    let (tf, err) = obscuretestdata::decode_to_temp_file(path)
                    if err != nil {
                        t.fatalf("obscuretestdata.DecodeToTempFile(%s): %v", path, err)
                    }
                    path = tf
                }
                let (want, err) = os::read_file(path)
                if err != nil {
                    t.fatalf("ReadFile() = %v, want nil", err)
                }
                let got = buf.bytes()
                if not bytes::equal(want, got) {
                    t.fatalf("incorrect result: (-got +want)\n%v", bytediff(got, want))
                }
            }
        })
    }
}

export function test_pax(mutable t: &testing::T) {
    let (fileinfo, mutable err) = os::stat("testdata/small.txt")
    if err != nil {
        t.fatal(err)
    }
    let (mutable hdr, _re_0_1) = file_info_header(fileinfo, "")
    err = _re_0_1
    if err != nil {
        t.fatalf("os.Stat: %v", err)
    }
    let long_name = strings::repeat("ab", 100)
    let contents = strings::repeat(" ", hdr.size as integer)
    hdr.name = long_name
    let mutable buf = bytes::Buffer {}
    let mutable writer = new_writer(&buf)
    {
        let err = writer.write_header(hdr)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        (_, err) = writer.write(contents as [byte])
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let err = writer.close()
        if err != nil {
            t.fatal(err)
        }
    }
    if not bytes::contains(buf.bytes(), "PaxHeaders.0" as [byte]) {
        t.fatal("Expected at least one PAX header to be written.")
    }
    let mutable reader = new_reader(&buf)
    (hdr, err) = reader.next()
    if err != nil {
        t.fatal(err)
    }
    if hdr.name != long_name {
        t.fatal("Couldn't recover long file name")
    }
}

export function test_pax_symlink(mutable t: &testing::T) {
    let (fileinfo, mutable err) = os::stat("testdata/small.txt")
    if err != nil {
        t.fatal(err)
    }
    let (mutable hdr, _re_1_1) = file_info_header(fileinfo, "")
    err = _re_1_1
    if err != nil {
        t.fatalf("os.Stat:1 %v", err)
    }
    hdr.typeflag = TYPE_SYMLINK
    let long_linkname = strings::repeat("1234567890/1234567890", 10)
    hdr.linkname = long_linkname
    hdr.size = 0
    let mutable buf = bytes::Buffer {}
    let mutable writer = new_writer(&buf)
    {
        let err = writer.write_header(hdr)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let err = writer.close()
        if err != nil {
            t.fatal(err)
        }
    }
    if not bytes::contains(buf.bytes(), "PaxHeaders.0" as [byte]) {
        t.fatal("Expected at least one PAX header to be written.")
    }
    let mutable reader = new_reader(&buf)
    (hdr, err) = reader.next()
    if err != nil {
        t.fatal(err)
    }
    if hdr.linkname != long_linkname {
        t.fatal("Couldn't recover long link name")
    }
}

export function test_pax_non_ascii(mutable t: &testing::T) {
    let (fileinfo, mutable err) = os::stat("testdata/small.txt")
    if err != nil {
        t.fatal(err)
    }
    let (mutable hdr, _re_2_1) = file_info_header(fileinfo, "")
    err = _re_2_1
    if err != nil {
        t.fatalf("os.Stat:1 %v", err)
    }
    let chinese_filename = "文件名"
    let chinese_groupname = "組"
    let chinese_username = "用戶名"
    hdr.name = chinese_filename
    hdr.gname = chinese_groupname
    hdr.uname = chinese_username
    let contents = strings::repeat(" ", hdr.size as integer)
    let mutable buf = bytes::Buffer {}
    let mutable writer = new_writer(&buf)
    {
        let err = writer.write_header(hdr)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        (_, err) = writer.write(contents as [byte])
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let err = writer.close()
        if err != nil {
            t.fatal(err)
        }
    }
    if not bytes::contains(buf.bytes(), "PaxHeaders.0" as [byte]) {
        t.fatal("Expected at least one PAX header to be written.")
    }
    let mutable reader = new_reader(&buf)
    (hdr, err) = reader.next()
    if err != nil {
        t.fatal(err)
    }
    if hdr.name != chinese_filename {
        t.fatal("Couldn't recover unicode name")
    }
    if hdr.gname != chinese_groupname {
        t.fatal("Couldn't recover unicode group")
    }
    if hdr.uname != chinese_username {
        t.fatal("Couldn't recover unicode user")
    }
}

export function test_pax_xattrs(mutable t: &testing::T) {
    let xattrs: {string: string} = { "user.key": "value" }
    let (fileinfo, mutable err) = os::stat("testdata/small.txt")
    if err != nil {
        t.fatal(err)
    }
    let (mutable hdr, _re_3_1) = file_info_header(fileinfo, "")
    err = _re_3_1
    if err != nil {
        t.fatalf("os.Stat: %v", err)
    }
    let contents = "Kilts"
    hdr.xattrs = xattrs
    let mutable buf = bytes::Buffer {}
    let mutable writer = new_writer(&buf)
    {
        let err = writer.write_header(hdr)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        (_, err) = writer.write(contents as [byte])
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let err = writer.close()
        if err != nil {
            t.fatal(err)
        }
    }
    let mutable reader = new_reader(&buf)
    (hdr, err) = reader.next()
    if err != nil {
        t.fatal(err)
    }
    if not maps::equal(hdr.xattrs, xattrs) {
        t.fatalf("xattrs did not survive round trip: got %+v, want %+v", hdr.xattrs, xattrs)
    }
}

export function test_pax_headers_sorted(mutable t: &testing::T) {
    let (fileinfo, mutable err) = os::stat("testdata/small.txt")
    if err != nil {
        t.fatal(err)
    }
    let (mutable hdr, _re_4_1) = file_info_header(fileinfo, "")
    err = _re_4_1
    if err != nil {
        t.fatalf("os.Stat: %v", err)
    }
    let contents = strings::repeat(" ", hdr.size as integer)
    hdr.xattrs = { "foo": "foo", "bar": "bar", "baz": "baz", "qux": "qux" }
    let mutable buf = bytes::Buffer {}
    let mutable writer = new_writer(&buf)
    {
        let err = writer.write_header(hdr)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        (_, err) = writer.write(contents as [byte])
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let err = writer.close()
        if err != nil {
            t.fatal(err)
        }
    }
    if not bytes::contains(buf.bytes(), "PaxHeaders.0" as [byte]) {
        t.fatal("Expected at least one PAX header to be written.")
    }
    let indices = [bytes::index(buf.bytes(), "bar=bar" as [byte]), bytes::index(buf.bytes(), "baz=baz" as [byte]), bytes::index(buf.bytes(), "foo=foo" as [byte]), bytes::index(buf.bytes(), "qux=qux" as [byte])]
    if not slices::is_sorted(indices) {
        t.fatal("PAX headers are not sorted")
    }
}

export function test_ustar_long_name(mutable t: &testing::T) {
    let (fileinfo, mutable err) = os::stat("testdata/small.txt")
    if err != nil {
        t.fatal(err)
    }
    let (mutable hdr, _re_5_1) = file_info_header(fileinfo, "")
    err = _re_5_1
    if err != nil {
        t.fatalf("os.Stat:1 %v", err)
    }
    hdr.typeflag = TYPE_DIR
    let long_name = "/0000_0000000/00000-000000000/0000_0000000/00000-0000000000000/0000_0000000/00000-0000000-00000000/0000_0000000/00000000/0000_0000000/000/0000_0000000/00000000v00/0000_0000000/000000/0000_0000000/0000000/0000_0000000/00000y-00/0000/0000/00000000/0x000000/"
    hdr.name = long_name
    hdr.size = 0
    let mutable buf = bytes::Buffer {}
    let mutable writer = new_writer(&buf)
    {
        let err = writer.write_header(hdr)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let err = writer.close()
        if err != nil {
            t.fatal(err)
        }
    }
    let mutable reader = new_reader(&buf)
    (hdr, err) = reader.next()
    if err != nil and err != err_insecure_path {
        t.fatal(err)
    }
    if hdr.name != long_name {
        t.fatal("Couldn't recover long name")
    }
}

export function test_valid_typeflag_with_pax_header(mutable t: &testing::T) {
    let mutable buffer = bytes::Buffer {}
    let mutable tw = new_writer(&buffer)
    let file_name = strings::repeat("ab", 100)
    let hdr = &Header { name: file_name, size: 4, typeflag: 0 }
    {
        let err = tw.write_header(hdr)
        if err != nil {
            t.fatalf("Failed to write header: %s", err)
        }
    }
    {
        let (_, err) = tw.write("fooo" as [byte])
        if err != nil {
            t.fatalf("Failed to write the file's data: %s", err)
        }
    }
    tw.close()
    let mutable tr = new_reader(&buffer)
    loop {
        let (header, err) = tr.next()
        if err == io::eof {
            break
        }
        if err != nil {
            t.fatalf("Failed to read header: %s", err)
        }
        if header.typeflag != TYPE_REG {
            t.fatalf("Typeflag should've been %d, found %d", TYPE_REG, header.typeflag)
        }
    }
}

// FailOnceWriter fails exactly once and then always reports success.
type FailOnceWriter = boolean

export function (mutable w: &FailOnceWriter).write(b: [byte]) -> (integer, Error) {
    if not (*w) {
        return (0, io::err_short_write)
    }
    *w = true
    return (b.length(), nil)
}

export function test_writer_errors(mutable t: &testing::T) {
    t.run("HeaderOnly", function(mutable t: &testing::T) {
        let mutable tw = new_writer(&bytes::Buffer {})
        let hdr = &Header { name: "dir/", typeflag: TYPE_DIR }
        {
            let err = tw.write_header(hdr)
            if err != nil {
                t.fatalf("WriteHeader() = %v, want nil", err)
            }
        }
        {
            let (_, err) = tw.write([0x00])
            if err != err_write_too_long {
                t.fatalf("Write() = %v, want %v", err, err_write_too_long)
            }
        }
    })
    t.run("NegativeSize", function(mutable t: &testing::T) {
        let mutable tw = new_writer(&bytes::Buffer {})
        let hdr = &Header { name: "small.txt", size: -1 }
        {
            let err = tw.write_header(hdr)
            if err == nil {
                t.fatalf("WriteHeader() = nil, want non-nil error")
            }
        }
    })
    t.run("BeforeHeader", function(mutable t: &testing::T) {
        let mutable tw = new_writer(&bytes::Buffer {})
        {
            let (_, err) = tw.write("Kilts" as [byte])
            if err != err_write_too_long {
                t.fatalf("Write() = %v, want %v", err, err_write_too_long)
            }
        }
    })
    t.run("AfterClose", function(mutable t: &testing::T) {
        let mutable tw = new_writer(&bytes::Buffer {})
        let hdr = &Header { name: "small.txt" }
        {
            let err = tw.write_header(hdr)
            if err != nil {
                t.fatalf("WriteHeader() = %v, want nil", err)
            }
        }
        {
            let err = tw.close()
            if err != nil {
                t.fatalf("Close() = %v, want nil", err)
            }
        }
        {
            let (_, err) = tw.write("Kilts" as [byte])
            if err != err_write_after_close {
                t.fatalf("Write() = %v, want %v", err, err_write_after_close)
            }
        }
        {
            let err = tw.flush()
            if err != err_write_after_close {
                t.fatalf("Flush() = %v, want %v", err, err_write_after_close)
            }
        }
        {
            let err = tw.close()
            if err != nil {
                t.fatalf("Close() = %v, want nil", err)
            }
        }
    })
    t.run("PrematureFlush", function(mutable t: &testing::T) {
        let mutable tw = new_writer(&bytes::Buffer {})
        let hdr = &Header { name: "small.txt", size: 5 }
        {
            let err = tw.write_header(hdr)
            if err != nil {
                t.fatalf("WriteHeader() = %v, want nil", err)
            }
        }
        {
            let err = tw.flush()
            if err == nil {
                t.fatalf("Flush() = %v, want non-nil error", err)
            }
        }
    })
    t.run("PrematureClose", function(mutable t: &testing::T) {
        let mutable tw = new_writer(&bytes::Buffer {})
        let hdr = &Header { name: "small.txt", size: 5 }
        {
            let err = tw.write_header(hdr)
            if err != nil {
                t.fatalf("WriteHeader() = %v, want nil", err)
            }
        }
        {
            let err = tw.close()
            if err == nil {
                t.fatalf("Close() = %v, want non-nil error", err)
            }
        }
    })
    t.run("Persistence", function(mutable t: &testing::T) {
        let mutable tw = new_writer(&FailOnceWriter::zero())
        {
            let err = tw.write_header(&Header {})
            if err != io::err_short_write {
                t.fatalf("WriteHeader() = %v, want %v", err, io::err_short_write)
            }
        }
        {
            let err = tw.write_header(&Header { name: "small.txt" })
            if err == nil {
                t.errorf("WriteHeader() = got %v, want non-nil error", err)
            }
        }
        {
            let (_, err) = tw.write(nil)
            if err == nil {
                t.errorf("Write() = %v, want non-nil error", err)
            }
        }
        {
            let err = tw.flush()
            if err == nil {
                t.errorf("Flush() = %v, want non-nil error", err)
            }
        }
        {
            let err = tw.close()
            if err == nil {
                t.errorf("Close() = %v, want non-nil error", err)
            }
        }
    })
}

export function test_split_ustar_path(mutable t: &testing::T) {
    let sr = strings::repeat
    let vectors: [struct { input: string, prefix: string, suffix: string, ok: boolean }] = [struct { input: string, prefix: string, suffix: string, ok: boolean } { input: "", prefix: "", suffix: "", ok: false }, struct { input: string, prefix: string, suffix: string, ok: boolean } {
        input: "abc",
        prefix: "",
        suffix: "",
        ok: false,
    }, struct { input: string, prefix: string, suffix: string, ok: boolean } {
        input: "用戶名",
        prefix: "",
        suffix: "",
        ok: false,
    }, struct { input: string, prefix: string, suffix: string, ok: boolean } {
        input: sr("a", NAME_SIZE),
        prefix: "",
        suffix: "",
        ok: false,
    }, struct { input: string, prefix: string, suffix: string, ok: boolean } {
        input: sr("a", NAME_SIZE) + "/",
        prefix: "",
        suffix: "",
        ok: false,
    }, struct { input: string, prefix: string, suffix: string, ok: boolean } {
        input: sr("a", NAME_SIZE) + "/a",
        prefix: sr("a", NAME_SIZE),
        suffix: "a",
        ok: true,
    }, struct { input: string, prefix: string, suffix: string, ok: boolean } {
        input: sr("a", PREFIX_SIZE) + "/",
        prefix: "",
        suffix: "",
        ok: false,
    }, struct { input: string, prefix: string, suffix: string, ok: boolean } {
        input: sr("a", PREFIX_SIZE) + "/a",
        prefix: sr("a", PREFIX_SIZE),
        suffix: "a",
        ok: true,
    }, struct { input: string, prefix: string, suffix: string, ok: boolean } {
        input: sr("a", NAME_SIZE + 1),
        prefix: "",
        suffix: "",
        ok: false,
    }, struct { input: string, prefix: string, suffix: string, ok: boolean } {
        input: sr("/", NAME_SIZE + 1),
        prefix: sr("/", NAME_SIZE - 1),
        suffix: "/",
        ok: true,
    }, struct { input: string, prefix: string, suffix: string, ok: boolean } {
        input: sr("a", PREFIX_SIZE) + "/" + sr("b", NAME_SIZE),
        prefix: sr("a", PREFIX_SIZE),
        suffix: sr("b", NAME_SIZE),
        ok: true,
    }, struct { input: string, prefix: string, suffix: string, ok: boolean } {
        input: sr("a", PREFIX_SIZE) + "//" + sr("b", NAME_SIZE),
        prefix: "",
        suffix: "",
        ok: false,
    }, struct { input: string, prefix: string, suffix: string, ok: boolean } {
        input: sr("a/", NAME_SIZE),
        prefix: sr("a/", 77) + "a",
        suffix: sr("a/", 22),
        ok: true,
    }]
    for v in vectors {
        let (prefix, suffix, ok) = split_ustar_path(v.input)
        if prefix != v.prefix or suffix != v.suffix or ok != v.ok {
            t.errorf("splitUSTARPath(%q):\ngot  (%q, %q, %v)\nwant (%q, %q, %v)", v.input, prefix, suffix, ok, v.prefix, v.suffix, v.ok)
        }
    }
}

// test_issue12594 tests that the Writer does not attempt to populate the prefix
// field when encoding a header in the GNU format. The prefix field is valid
// in USTAR and PAX, but not GNU.
export function test_issue12594(mutable t: &testing::T) {
    let names = [
        "0/1/2/3/4/5/6/7/8/9/10/11/12/13/14/15/16/17/18/19/20/21/22/23/24/25/26/27/28/29/30/file.txt",
        "0/1/2/3/4/5/6/7/8/9/10/11/12/13/14/15/16/17/18/19/20/21/22/23/24/25/26/27/28/29/30/31/32/33/file.txt",
        "0/1/2/3/4/5/6/7/8/9/10/11/12/13/14/15/16/17/18/19/20/21/22/23/24/25/26/27/28/29/30/31/32/333/file.txt",
        "0/1/2/3/4/5/6/7/8/9/10/11/12/13/14/15/16/17/18/19/20/21/22/23/24/25/26/27/28/29/30/31/32/33/34/35/36/37/38/39/40/file.txt",
        "0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000/file.txt",
        "/home/support/.openoffice.org/3/user/uno_packages/cache/registry/com.sun.star.comp.deployment.executable.PackageRegistryBackend"
    ]
    for (i, name) in names {
        let mutable b = bytes::Buffer {}
        let mutable tw = new_writer(&b)
        {
            let err = tw.write_header(&Header { name: name, uid: 1 << 25 })
            if err != nil {
                t.errorf("test %d, unexpected WriteHeader error: %v", i, err)
            }
        }
        {
            let err = tw.close()
            if err != nil {
                t.errorf("test %d, unexpected Close error: %v", i, err)
            }
        }
        let mutable blk: Block = Block::zero()
        blk[..].copy_from(b.bytes())
        let mutable prefix = blk.to_ustar().prefix() as string
        (prefix, _, _) = strings::cut(prefix, "\x00")
        if blk.get_format() == FORMAT_GNU and prefix.length() > 0 and strings::has_prefix(name, prefix) {
            t.errorf("test %d, found prefix in GNU format: %s", i, prefix)
        }
        let mutable tr = new_reader(&b)
        let (hdr, err) = tr.next()
        if err != nil and err != err_insecure_path {
            t.errorf("test %d, unexpected Next error: %v", i, err)
        }
        if hdr.name != name {
            t.errorf("test %d, hdr.Name = %s, want %s", i, hdr.name, name)
        }
    }
}

export function test_write_long_header(mutable t: &testing::T) {
    for test in (([struct { name: string, h: &Header }]) { struct { name: string, h: &Header } { name: "name too long", h: &Header { name: strings::repeat("a", MAX_SPECIAL_FILE_SIZE) } }, struct { name: string, h: &Header } { name: "linkname too long", h: &Header { linkname: strings::repeat("a", MAX_SPECIAL_FILE_SIZE) } }, struct { name: string, h: &Header } { name: "uname too long", h: &Header { uname: strings::repeat("a", MAX_SPECIAL_FILE_SIZE) } }, struct { name: string, h: &Header } { name: "gname too long", h: &Header { gname: strings::repeat("a", MAX_SPECIAL_FILE_SIZE) } }, struct { name: string, h: &Header } { name: "PAX header too long", h: &Header { pax_records: { "GOLANG.x": strings::repeat("a", MAX_SPECIAL_FILE_SIZE) } } } }) {
        let mutable w = new_writer(io::discard)
        {
            let err = w.write_header(test.h)
            if err != err_field_too_long {
                t.errorf("%v: w.WriteHeader() = %v, want ErrFieldTooLong", test.name, err)
            }
        }
    }
}

// TestNonEmptyWriter wraps an io.Writer and ensures that
// Write is never called with an empty buffer.
struct TestNonEmptyWriter {
    export writer: io::Writer,
}

export function (w: TestNonEmptyWriter).write(b: [byte]) -> (integer, Error) {
    if b.length() == 0 {
        return (0, errors::new("unexpected empty Write call"))
    }
    return w.writer.write(b)
}

export function test_file_writer(mutable t: &testing::T) {
    struct TestWrite {
        str: string,
        want_cnt: integer,
        want_err: Error,
    }
    struct TestReadFrom {
        ops: FileOps,
        want_cnt: int64,
        want_err: Error,
    }
    struct TestRemaining {
        want_l_cnt: int64,
        want_p_cnt: int64,
    }
    type TestFnc = any
    struct MakeReg {
        size: int64,
        want_str: string,
    }
    struct MakeSparse {
        make_reg: MakeReg,
        sph: SparseHoles,
        size: int64,
    }
    type FileMaker = any
    let vectors: [struct { maker: FileMaker, tests: [TestFnc] }] = [struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeReg { size: 0, want_str: "" }, tests: [
        TestRemaining { want_l_cnt: 0, want_p_cnt: 0 },
        TestWrite { str: "", want_cnt: 0, want_err: nil },
        TestWrite { str: "a", want_cnt: 0, want_err: err_write_too_long },
        TestReadFrom { ops: FileOps { "" }, want_cnt: 0, want_err: nil },
        TestReadFrom { ops: FileOps { "a" }, want_cnt: 0, want_err: err_write_too_long },
        TestRemaining { want_l_cnt: 0, want_p_cnt: 0 }
    ] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeReg { size: 1, want_str: "a" }, tests: [
        TestRemaining { want_l_cnt: 1, want_p_cnt: 1 },
        TestWrite { str: "", want_cnt: 0, want_err: nil },
        TestWrite { str: "a", want_cnt: 1, want_err: nil },
        TestWrite { str: "bcde", want_cnt: 0, want_err: err_write_too_long },
        TestWrite { str: "", want_cnt: 0, want_err: nil },
        TestReadFrom { ops: FileOps { "" }, want_cnt: 0, want_err: nil },
        TestReadFrom { ops: FileOps { "a" }, want_cnt: 0, want_err: err_write_too_long },
        TestRemaining { want_l_cnt: 0, want_p_cnt: 0 }
    ] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeReg { size: 5, want_str: "hello" }, tests: [TestRemaining { want_l_cnt: 5, want_p_cnt: 5 }, TestWrite { str: "hello", want_cnt: 5, want_err: nil }, TestRemaining { want_l_cnt: 0, want_p_cnt: 0 }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeReg { size: 5, want_str: "\x00\x00\x00\x00\x00" }, tests: [TestRemaining { want_l_cnt: 5, want_p_cnt: 5 }, TestReadFrom { ops: FileOps { "\x00\x00\x00\x00\x00" }, want_cnt: 5, want_err: nil }, TestRemaining { want_l_cnt: 0, want_p_cnt: 0 }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeReg { size: 5, want_str: "\x00\x00\x00\x00\x00" }, tests: [TestRemaining { want_l_cnt: 5, want_p_cnt: 5 }, TestReadFrom { ops: FileOps { "\x00\x00\x00\x00\x00extra" }, want_cnt: 5, want_err: err_write_too_long }, TestRemaining { want_l_cnt: 0, want_p_cnt: 0 }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeReg { size: 5, want_str: "abc\x00\x00" }, tests: [
        TestRemaining { want_l_cnt: 5, want_p_cnt: 5 },
        TestWrite { str: "abc", want_cnt: 3, want_err: nil },
        TestRemaining { want_l_cnt: 2, want_p_cnt: 2 },
        TestReadFrom { ops: FileOps { "\x00\x00" }, want_cnt: 2, want_err: nil },
        TestRemaining { want_l_cnt: 0, want_p_cnt: 0 }
    ] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeReg { size: 5, want_str: "\x00\x00abc" }, tests: [
        TestRemaining { want_l_cnt: 5, want_p_cnt: 5 },
        TestWrite { str: "\x00\x00", want_cnt: 2, want_err: nil },
        TestRemaining { want_l_cnt: 3, want_p_cnt: 3 },
        TestWrite { str: "abc", want_cnt: 3, want_err: nil },
        TestReadFrom { ops: FileOps { "z" }, want_cnt: 0, want_err: err_write_too_long },
        TestWrite { str: "z", want_cnt: 0, want_err: err_write_too_long },
        TestRemaining { want_l_cnt: 0, want_p_cnt: 0 }
    ] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { size: 5, want_str: "abcde" }, sph: SparseHoles { SparseEntry { offset: 2, length: 3 } }, size: 8 }, tests: [TestRemaining { want_l_cnt: 8, want_p_cnt: 5 }, TestWrite { str: "ab\x00\x00\x00cde", want_cnt: 8, want_err: nil }, TestWrite { str: "a", want_cnt: 0, want_err: err_write_too_long }, TestRemaining { want_l_cnt: 0, want_p_cnt: 0 }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { size: 5, want_str: "abcde" }, sph: SparseHoles { SparseEntry { offset: 2, length: 3 } }, size: 8 }, tests: [TestWrite { str: "ab\x00\x00\x00cdez", want_cnt: 8, want_err: err_write_too_long }, TestRemaining { want_l_cnt: 0, want_p_cnt: 0 }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { size: 5, want_str: "abcde" }, sph: SparseHoles { SparseEntry { offset: 2, length: 3 } }, size: 8 }, tests: [
        TestWrite { str: "ab\x00", want_cnt: 3, want_err: nil },
        TestRemaining { want_l_cnt: 5, want_p_cnt: 3 },
        TestWrite { str: "\x00\x00cde", want_cnt: 5, want_err: nil },
        TestWrite { str: "a", want_cnt: 0, want_err: err_write_too_long },
        TestRemaining { want_l_cnt: 0, want_p_cnt: 0 }
    ] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { size: 5, want_str: "abcde" }, sph: SparseHoles { SparseEntry { offset: 2, length: 3 } }, size: 8 }, tests: [TestWrite { str: "ab", want_cnt: 2, want_err: nil }, TestRemaining { want_l_cnt: 6, want_p_cnt: 3 }, TestReadFrom { ops: FileOps { 3 as int64, "cde" }, want_cnt: 6, want_err: nil }, TestRemaining { want_l_cnt: 0, want_p_cnt: 0 }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { size: 5, want_str: "abcde" }, sph: SparseHoles { SparseEntry { offset: 2, length: 3 } }, size: 8 }, tests: [TestReadFrom { ops: FileOps { "ab", 3 as int64, "cde" }, want_cnt: 8, want_err: nil }, TestRemaining { want_l_cnt: 0, want_p_cnt: 0 }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { size: 5, want_str: "abcde" }, sph: SparseHoles { SparseEntry { offset: 2, length: 3 } }, size: 8 }, tests: [TestReadFrom { ops: FileOps { "ab", 3 as int64, "cdeX" }, want_cnt: 8, want_err: err_write_too_long }, TestRemaining { want_l_cnt: 0, want_p_cnt: 0 }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { size: 4, want_str: "abcd" }, sph: SparseHoles { SparseEntry { offset: 2, length: 3 } }, size: 8 }, tests: [TestReadFrom { ops: FileOps { "ab", 3 as int64, "cd" }, want_cnt: 7, want_err: io::err_unexpected_eof }, TestRemaining { want_l_cnt: 1, want_p_cnt: 0 }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { size: 4, want_str: "abcd" }, sph: SparseHoles { SparseEntry { offset: 2, length: 3 } }, size: 8 }, tests: [TestReadFrom { ops: FileOps { "ab", 3 as int64, "cde" }, want_cnt: 7, want_err: err_miss_data }, TestRemaining { want_l_cnt: 1, want_p_cnt: 0 }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { size: 6, want_str: "abcde" }, sph: SparseHoles { SparseEntry { offset: 2, length: 3 } }, size: 8 }, tests: [TestReadFrom { ops: FileOps { "ab", 3 as int64, "cde" }, want_cnt: 8, want_err: err_unref_data }, TestRemaining { want_l_cnt: 0, want_p_cnt: 1 }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { size: 4, want_str: "abcd" }, sph: SparseHoles { SparseEntry { offset: 2, length: 3 } }, size: 8 }, tests: [
        TestWrite { str: "ab", want_cnt: 2, want_err: nil },
        TestRemaining { want_l_cnt: 6, want_p_cnt: 2 },
        TestWrite { str: "\x00\x00\x00", want_cnt: 3, want_err: nil },
        TestRemaining { want_l_cnt: 3, want_p_cnt: 2 },
        TestWrite { str: "cde", want_cnt: 2, want_err: err_miss_data },
        TestRemaining { want_l_cnt: 1, want_p_cnt: 0 }
    ] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { size: 6, want_str: "abcde" }, sph: SparseHoles { SparseEntry { offset: 2, length: 3 } }, size: 8 }, tests: [
        TestWrite { str: "ab", want_cnt: 2, want_err: nil },
        TestRemaining { want_l_cnt: 6, want_p_cnt: 4 },
        TestWrite { str: "\x00\x00\x00", want_cnt: 3, want_err: nil },
        TestRemaining { want_l_cnt: 3, want_p_cnt: 4 },
        TestWrite { str: "cde", want_cnt: 3, want_err: err_unref_data },
        TestRemaining { want_l_cnt: 0, want_p_cnt: 1 }
    ] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { size: 3, want_str: "abc" }, sph: SparseHoles { SparseEntry { offset: 0, length: 2 }, SparseEntry { offset: 5, length: 2 } }, size: 7 }, tests: [TestRemaining { want_l_cnt: 7, want_p_cnt: 3 }, TestWrite { str: "\x00\x00abc\x00\x00", want_cnt: 7, want_err: nil }, TestRemaining { want_l_cnt: 0, want_p_cnt: 0 }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { size: 3, want_str: "abc" }, sph: SparseHoles { SparseEntry { offset: 0, length: 2 }, SparseEntry { offset: 5, length: 2 } }, size: 7 }, tests: [TestRemaining { want_l_cnt: 7, want_p_cnt: 3 }, TestReadFrom { ops: FileOps { 2 as int64, "abc", 1 as int64, "\x00" }, want_cnt: 7, want_err: nil }, TestRemaining { want_l_cnt: 0, want_p_cnt: 0 }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { size: 3, want_str: "" }, sph: SparseHoles { SparseEntry { offset: 0, length: 2 }, SparseEntry { offset: 5, length: 2 } }, size: 7 }, tests: [TestWrite { str: "abcdefg", want_cnt: 0, want_err: err_write_hole }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { size: 3, want_str: "abc" }, sph: SparseHoles { SparseEntry { offset: 0, length: 2 }, SparseEntry { offset: 5, length: 2 } }, size: 7 }, tests: [TestWrite { str: "\x00\x00abcde", want_cnt: 5, want_err: err_write_hole }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { size: 3, want_str: "abc" }, sph: SparseHoles { SparseEntry { offset: 0, length: 2 }, SparseEntry { offset: 5, length: 2 } }, size: 7 }, tests: [TestWrite { str: "\x00\x00abc\x00\x00z", want_cnt: 7, want_err: err_write_too_long }, TestRemaining { want_l_cnt: 0, want_p_cnt: 0 }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { size: 3, want_str: "abc" }, sph: SparseHoles { SparseEntry { offset: 0, length: 2 }, SparseEntry { offset: 5, length: 2 } }, size: 7 }, tests: [
        TestWrite { str: "\x00\x00", want_cnt: 2, want_err: nil },
        TestRemaining { want_l_cnt: 5, want_p_cnt: 3 },
        TestWrite { str: "abc", want_cnt: 3, want_err: nil },
        TestRemaining { want_l_cnt: 2, want_p_cnt: 0 },
        TestWrite { str: "\x00\x00", want_cnt: 2, want_err: nil },
        TestRemaining { want_l_cnt: 0, want_p_cnt: 0 }
    ] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { size: 2, want_str: "ab" }, sph: SparseHoles { SparseEntry { offset: 0, length: 2 }, SparseEntry { offset: 5, length: 2 } }, size: 7 }, tests: [TestWrite { str: "\x00\x00", want_cnt: 2, want_err: nil }, TestWrite { str: "abc", want_cnt: 2, want_err: err_miss_data }, TestWrite { str: "\x00\x00", want_cnt: 0, want_err: err_miss_data }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { size: 4, want_str: "abc" }, sph: SparseHoles { SparseEntry { offset: 0, length: 2 }, SparseEntry { offset: 5, length: 2 } }, size: 7 }, tests: [TestWrite { str: "\x00\x00", want_cnt: 2, want_err: nil }, TestWrite { str: "abc", want_cnt: 3, want_err: nil }, TestWrite { str: "\x00\x00", want_cnt: 2, want_err: err_unref_data }] }]
    for (i, v) in vectors {
        let mutable want_str: string = ""
        let mutable bb = &strings::Builder {}
        let w = TestNonEmptyWriter { writer: bb }
        let mutable fw: FileWriter = nil
        {
            let maker = v.maker
            when maker is {
                MakeReg as maker => {
                    fw = &RegFileWriter { w: w, nb: maker.size }
                    want_str = maker.want_str
                }
                MakeSparse as maker => {
                    if not validate_sparse_entries(maker.sph, maker.size) {
                        t.fatalf("invalid sparse map: %v", maker.sph)
                    }
                    let spd = invert_sparse_entries(maker.sph, maker.size)
                    fw = &RegFileWriter { w: w, nb: maker.make_reg.size }
                    fw = &SparseFileWriter { fw: fw, sp: spd, pos: 0 }
                    want_str = maker.make_reg.want_str
                }
                _ => {
                    t.fatalf("test %d, unknown make operation: %T", i, maker)
                }
            }
        }
        for (j, tf) in v.tests {
            {
                let tf = tf
                when tf is {
                    TestWrite as tf => {
                        let (got, err) = fw.write(tf.str as [byte])
                        if got != tf.want_cnt or err != tf.want_err {
                            t.errorf("test %d.%d, Write(%s):\ngot  (%d, %v)\nwant (%d, %v)", i, j, tf.str, got, err, tf.want_cnt, tf.want_err)
                        }
                    }
                    TestReadFrom as tf => {
                        let f = &TestFile { ops: tf.ops }
                        let (got, err) = fw.read_from(f)
                        {
                            let (_, ok) = try_as<TestError>(err)
                            if ok {
                                t.errorf("test %d.%d, ReadFrom(): %v", i, j, err)
                            } else if got != tf.want_cnt or err != tf.want_err {
                                t.errorf("test %d.%d, ReadFrom() = (%d, %v), want (%d, %v)", i, j, got, err, tf.want_cnt, tf.want_err)
                            }
                        }
                        if f.ops.length() > 0 {
                            t.errorf("test %d.%d, expected %d more operations", i, j, f.ops.length())
                        }
                    }
                    TestRemaining as tf => {
                        {
                            let got = fw.logical_remaining()
                            if got != tf.want_l_cnt {
                                t.errorf("test %d.%d, logicalRemaining() = %d, want %d", i, j, got, tf.want_l_cnt)
                            }
                        }
                        {
                            let got = fw.physical_remaining()
                            if got != tf.want_p_cnt {
                                t.errorf("test %d.%d, physicalRemaining() = %d, want %d", i, j, got, tf.want_p_cnt)
                            }
                        }
                    }
                    _ => {
                        t.fatalf("test %d.%d, unknown test operation: %T", i, j, tf)
                    }
                }
            }
        }
        {
            let got = bb.string()
            if got != want_str {
                t.fatalf("test %d, String() = %q, want %q", i, got, want_str)
            }
        }
    }
}

export function test_writer_add_fs(mutable t: &testing::T) {
    let mutable fsys: fstest::MapFS = {
        "emptyfolder": &fstest::MapFile { mode: 0o755 | os::MODE_DIR },
        "file.go": &fstest::MapFile { data: "hello" as [byte] },
        "subfolder/another.go": &fstest::MapFile { data: "world" as [byte] },
        "symlink.go": &fstest::MapFile { mode: 0o777 | os::MODE_SYMLINK, data: "file.go" as [byte] },
    }
    let mutable buf = bytes::Buffer {}
    let mutable tw = new_writer(&buf)
    {
        let err = tw.add_fs(fsys)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let err = tw.close()
        if err != nil {
            t.fatal(err)
        }
    }
    fsys["subfolder"] = &fstest::MapFile { mode: 0o555 | os::MODE_DIR }
    let mutable tr = new_reader(&buf)
    let mutable names = ([string])::with_capacity(fsys.length())
    for (name, _) in fsys {
        names = names.appending(name)
    }
    sort::strings(names)
    let mutable entries_left = fsys.length()
    for name in names {
        entries_left -= 1
        let (entry_info, mutable err) = fsys.lstat(name)
        if err != nil {
            t.fatalf("getting entry info error: %v", err)
        }
        let (mutable hdr, _re_6_1) = tr.next()
        err = _re_6_1
        if err == io::eof {
            break
        }
        if err != nil {
            t.fatal(err)
        }
        let mutable tmp_name = name
        if entry_info.is_dir() {
            tmp_name += "/"
        }
        if hdr.name != tmp_name {
            t.errorf("test fs has filename %v; archive header has %v", name, hdr.name)
        }
        if entry_info.mode() != hdr.file_info().mode() {
            t.errorf("%s: test fs has mode %v; archive header has %v", name, entry_info.mode(), hdr.file_info().mode())
        }
        when entry_info.mode().type() is {
            fs::MODE_DIR => {
            }
            fs::MODE_SYMLINK => {
                let origtarget = fsys[name].data as string
                if hdr.linkname != origtarget {
                    t.fatalf("test fs has link content %s; archive header %v", origtarget, hdr.linkname)
                }
            }
            _ => {
                let (data, err) = io::read_all(tr)
                if err != nil {
                    t.fatal(err)
                }
                let origdata = fsys[name].data
                if data as string != origdata as string {
                    t.fatalf("test fs has file content %v; archive header has %v", origdata, data)
                }
            }
        }
    }
    if entries_left > 0 {
        t.fatalf("not all entries are in the archive")
    }
}

export function test_writer_add_fs_non_regular_files(mutable t: &testing::T) {
    let fsys: fstest::MapFS = { "device": &fstest::MapFile { data: "hello" as [byte], mode: 0o755 | fs::MODE_DEVICE }, "symlink": &fstest::MapFile { data: "world" as [byte], mode: 0o755 | fs::MODE_SYMLINK } }
    let mutable buf = bytes::Buffer {}
    let mutable tw = new_writer(&buf)
    {
        let err = tw.add_fs(fsys)
        if err == nil {
            t.fatal("expected error, got nil")
        }
    }
}
