// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/archive/tar/reader_test.x
module tar

import bytes
import compress.bzip2
import errors
import fmt
import hash.crc32
import internal.obscuretestdata
import io
import maps
import math
import os
import path
import reflect
import slices
import strconv
import strings
import testing
import time

export function test_reader(mutable t: &testing::T) {
    let vectors: [struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error }] = [struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/gnu.tar", headers: [&Header {
        name: "small.txt",
        mode: 0o640,
        uid: 73025,
        gid: 5000,
        size: 5,
        mod_time: time::unix(1244428340, 0),
        typeflag: '0',
        uname: "dsymonds",
        gname: "eng",
        format: FORMAT_GNU,
    }, &Header {
        name: "small2.txt",
        mode: 0o640,
        uid: 73025,
        gid: 5000,
        size: 11,
        mod_time: time::unix(1244436044, 0),
        typeflag: '0',
        uname: "dsymonds",
        gname: "eng",
        format: FORMAT_GNU,
    }], chksums: ["6cbd88fc", "ddac04b3"] }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/sparse-formats.tar", headers: [&Header {
        name: "sparse-gnu",
        mode: 420,
        uid: 1000,
        gid: 1000,
        size: 200,
        mod_time: time::unix(1392395740, 0),
        typeflag: 0x53,
        linkname: "",
        uname: "david",
        gname: "david",
        devmajor: 0,
        devminor: 0,
        format: FORMAT_GNU,
    }, &Header {
        name: "sparse-posix-0.0",
        mode: 420,
        uid: 1000,
        gid: 1000,
        size: 200,
        mod_time: time::unix(1392342187, 0),
        typeflag: 0x30,
        linkname: "",
        uname: "david",
        gname: "david",
        devmajor: 0,
        devminor: 0,
        pax_records: {
            "GNU.sparse.size": "200",
            "GNU.sparse.numblocks": "95",
            "GNU.sparse.map": "1,1,3,1,5,1,7,1,9,1,11,1,13,1,15,1,17,1,19,1,21,1,23,1,25,1,27,1,29,1,31,1,33,1,35,1,37,1,39,1,41,1,43,1,45,1,47,1,49,1,51,1,53,1,55,1,57,1,59,1,61,1,63,1,65,1,67,1,69,1,71,1,73,1,75,1,77,1,79,1,81,1,83,1,85,1,87,1,89,1,91,1,93,1,95,1,97,1,99,1,101,1,103,1,105,1,107,1,109,1,111,1,113,1,115,1,117,1,119,1,121,1,123,1,125,1,127,1,129,1,131,1,133,1,135,1,137,1,139,1,141,1,143,1,145,1,147,1,149,1,151,1,153,1,155,1,157,1,159,1,161,1,163,1,165,1,167,1,169,1,171,1,173,1,175,1,177,1,179,1,181,1,183,1,185,1,187,1,189,1",
        },
        format: FORMAT_PAX,
    }, &Header {
        name: "sparse-posix-0.1",
        mode: 420,
        uid: 1000,
        gid: 1000,
        size: 200,
        mod_time: time::unix(1392340456, 0),
        typeflag: 0x30,
        linkname: "",
        uname: "david",
        gname: "david",
        devmajor: 0,
        devminor: 0,
        pax_records: {
            "GNU.sparse.size": "200",
            "GNU.sparse.numblocks": "95",
            "GNU.sparse.map": "1,1,3,1,5,1,7,1,9,1,11,1,13,1,15,1,17,1,19,1,21,1,23,1,25,1,27,1,29,1,31,1,33,1,35,1,37,1,39,1,41,1,43,1,45,1,47,1,49,1,51,1,53,1,55,1,57,1,59,1,61,1,63,1,65,1,67,1,69,1,71,1,73,1,75,1,77,1,79,1,81,1,83,1,85,1,87,1,89,1,91,1,93,1,95,1,97,1,99,1,101,1,103,1,105,1,107,1,109,1,111,1,113,1,115,1,117,1,119,1,121,1,123,1,125,1,127,1,129,1,131,1,133,1,135,1,137,1,139,1,141,1,143,1,145,1,147,1,149,1,151,1,153,1,155,1,157,1,159,1,161,1,163,1,165,1,167,1,169,1,171,1,173,1,175,1,177,1,179,1,181,1,183,1,185,1,187,1,189,1",
            "GNU.sparse.name": "sparse-posix-0.1",
        },
        format: FORMAT_PAX,
    }, &Header {
        name: "sparse-posix-1.0",
        mode: 420,
        uid: 1000,
        gid: 1000,
        size: 200,
        mod_time: time::unix(1392337404, 0),
        typeflag: 0x30,
        linkname: "",
        uname: "david",
        gname: "david",
        devmajor: 0,
        devminor: 0,
        pax_records: {
            "GNU.sparse.major": "1",
            "GNU.sparse.minor": "0",
            "GNU.sparse.realsize": "200",
            "GNU.sparse.name": "sparse-posix-1.0",
        },
        format: FORMAT_PAX,
    }, &Header {
        name: "end",
        mode: 420,
        uid: 1000,
        gid: 1000,
        size: 4,
        mod_time: time::unix(1392398319, 0),
        typeflag: 0x30,
        linkname: "",
        uname: "david",
        gname: "david",
        devmajor: 0,
        devminor: 0,
        format: FORMAT_GNU,
    }], chksums: ["5375e1d2", "5375e1d2", "5375e1d2", "5375e1d2", "8eb179ba"] }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/star.tar", headers: [&Header {
        name: "small.txt",
        mode: 0o640,
        uid: 73025,
        gid: 5000,
        size: 5,
        mod_time: time::unix(1244592783, 0),
        typeflag: '0',
        uname: "dsymonds",
        gname: "eng",
        access_time: time::unix(1244592783, 0),
        change_time: time::unix(1244592783, 0),
    }, &Header {
        name: "small2.txt",
        mode: 0o640,
        uid: 73025,
        gid: 5000,
        size: 11,
        mod_time: time::unix(1244592783, 0),
        typeflag: '0',
        uname: "dsymonds",
        gname: "eng",
        access_time: time::unix(1244592783, 0),
        change_time: time::unix(1244592783, 0),
    }] }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/v7.tar", headers: [&Header {
        name: "small.txt",
        mode: 0o444,
        uid: 73025,
        gid: 5000,
        size: 5,
        mod_time: time::unix(1244593104, 0),
        typeflag: '0',
    }, &Header {
        name: "small2.txt",
        mode: 0o444,
        uid: 73025,
        gid: 5000,
        size: 11,
        mod_time: time::unix(1244593104, 0),
        typeflag: '0',
    }] }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/pax.tar", headers: [&Header {
        name: "a/123456789101112131415161718192021222324252627282930313233343536373839404142434445464748495051525354555657585960616263646566676869707172737475767778798081828384858687888990919293949596979899100",
        mode: 0o664,
        uid: 1000,
        gid: 1000,
        uname: "shane",
        gname: "shane",
        size: 7,
        mod_time: time::unix(1350244992, 23960108),
        change_time: time::unix(1350244992, 23960108),
        access_time: time::unix(1350244992, 23960108),
        typeflag: TYPE_REG,
        pax_records: {
            "path": "a/123456789101112131415161718192021222324252627282930313233343536373839404142434445464748495051525354555657585960616263646566676869707172737475767778798081828384858687888990919293949596979899100",
            "mtime": "1350244992.023960108",
            "atime": "1350244992.023960108",
            "ctime": "1350244992.023960108",
        },
        format: FORMAT_PAX,
    }, &Header {
        name: "a/b",
        mode: 0o777,
        uid: 1000,
        gid: 1000,
        uname: "shane",
        gname: "shane",
        size: 0,
        mod_time: time::unix(1350266320, 910238425),
        change_time: time::unix(1350266320, 910238425),
        access_time: time::unix(1350266320, 910238425),
        typeflag: TYPE_SYMLINK,
        linkname: "123456789101112131415161718192021222324252627282930313233343536373839404142434445464748495051525354555657585960616263646566676869707172737475767778798081828384858687888990919293949596979899100",
        pax_records: {
            "linkpath": "123456789101112131415161718192021222324252627282930313233343536373839404142434445464748495051525354555657585960616263646566676869707172737475767778798081828384858687888990919293949596979899100",
            "mtime": "1350266320.910238425",
            "atime": "1350266320.910238425",
            "ctime": "1350266320.910238425",
        },
        format: FORMAT_PAX,
    }] }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/pax-bad-hdr-file.tar", err: err_header }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/pax-bad-hdr-large.tar.bz2", err: err_field_too_long }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/pax-bad-mtime-file.tar", err: err_header }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/pax-pos-size-file.tar", headers: [&Header {
        name: "foo",
        mode: 0o640,
        uid: 319973,
        gid: 5000,
        size: 999,
        mod_time: time::unix(1442282516, 0),
        typeflag: '0',
        uname: "joetsai",
        gname: "eng",
        pax_records: { "size": "000000000000000000000999" },
        format: FORMAT_PAX,
    }], chksums: ["5fd7e86a"] }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/pax-records.tar", headers: [&Header {
        typeflag: TYPE_REG,
        name: "file",
        uname: strings::repeat("long", 10),
        mod_time: time::unix(0, 0),
        pax_records: { "GOLANG.pkg": "tar", "comment": "Hello, 世界", "uname": strings::repeat("long", 10) },
        format: FORMAT_PAX,
    }] }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/pax-global-records.tar", headers: [&Header {
        typeflag: TYPE_X_GLOBAL_HEADER,
        name: "global1",
        pax_records: { "path": "global1", "mtime": "1500000000.0" },
        format: FORMAT_PAX,
    }, &Header { typeflag: TYPE_REG, name: "file1", mod_time: time::unix(0, 0), format: FORMAT_USTAR }, &Header {
        typeflag: TYPE_REG,
        name: "file2",
        pax_records: { "path": "file2" },
        mod_time: time::unix(0, 0),
        format: FORMAT_PAX,
    }, &Header { typeflag: TYPE_X_GLOBAL_HEADER, name: "GlobalHead.0.0", pax_records: { "path": "" }, format: FORMAT_PAX }, &Header { typeflag: TYPE_REG, name: "file3", mod_time: time::unix(0, 0), format: FORMAT_USTAR }, &Header {
        typeflag: TYPE_REG,
        name: "file4",
        mod_time: time::unix(1400000000, 0),
        pax_records: { "mtime": "1400000000" },
        format: FORMAT_PAX,
    }] }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/nil-uid.tar", headers: [&Header {
        name: "P1050238.JPG.log",
        mode: 0o664,
        uid: 0,
        gid: 0,
        size: 14,
        mod_time: time::unix(1365454838, 0),
        typeflag: TYPE_REG,
        linkname: "",
        uname: "eyefi",
        gname: "eyefi",
        devmajor: 0,
        devminor: 0,
        format: FORMAT_GNU,
    }] }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/xattrs.tar", headers: [&Header {
        name: "small.txt",
        mode: 0o644,
        uid: 1000,
        gid: 10,
        size: 5,
        mod_time: time::unix(1386065770, 448252320),
        typeflag: '0',
        uname: "alex",
        gname: "wheel",
        access_time: time::unix(1389782991, 419875220),
        change_time: time::unix(1389782956, 794414986),
        xattrs: {
            "user.key": "value",
            "user.key2": "value2",
            "security.selinux": "unconfined_u:object_r:default_t:s0\x00",
        },
        pax_records: {
            "mtime": "1386065770.44825232",
            "atime": "1389782991.41987522",
            "ctime": "1389782956.794414986",
            "SCHILY.xattr.user.key": "value",
            "SCHILY.xattr.user.key2": "value2",
            "SCHILY.xattr.security.selinux": "unconfined_u:object_r:default_t:s0\x00",
        },
        format: FORMAT_PAX,
    }, &Header {
        name: "small2.txt",
        mode: 0o644,
        uid: 1000,
        gid: 10,
        size: 11,
        mod_time: time::unix(1386065770, 449252304),
        typeflag: '0',
        uname: "alex",
        gname: "wheel",
        access_time: time::unix(1389782991, 419875220),
        change_time: time::unix(1386065770, 449252304),
        xattrs: { "security.selinux": "unconfined_u:object_r:default_t:s0\x00" },
        pax_records: {
            "mtime": "1386065770.449252304",
            "atime": "1389782991.41987522",
            "ctime": "1386065770.449252304",
            "SCHILY.xattr.security.selinux": "unconfined_u:object_r:default_t:s0\x00",
        },
        format: FORMAT_PAX,
    }] }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/gnu-multi-hdrs.tar", headers: [&Header {
        name: "GNU2/GNU2/long-path-name",
        linkname: "GNU4/GNU4/long-linkpath-name",
        mod_time: time::unix(0, 0),
        typeflag: '2',
        format: FORMAT_GNU,
    }] }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/gnu-incremental.tar", headers: [&Header {
        name: "test2/",
        mode: 16877,
        uid: 1000,
        gid: 1000,
        size: 14,
        mod_time: time::unix(1441973427, 0),
        typeflag: 'D',
        uname: "rawr",
        gname: "dsnet",
        access_time: time::unix(1441974501, 0),
        change_time: time::unix(1441973436, 0),
        format: FORMAT_GNU,
    }, &Header {
        name: "test2/foo",
        mode: 33188,
        uid: 1000,
        gid: 1000,
        size: 64,
        mod_time: time::unix(1441973363, 0),
        typeflag: '0',
        uname: "rawr",
        gname: "dsnet",
        access_time: time::unix(1441974501, 0),
        change_time: time::unix(1441973436, 0),
        format: FORMAT_GNU,
    }, &Header {
        name: "test2/sparse",
        mode: 33188,
        uid: 1000,
        gid: 1000,
        size: 536870912,
        mod_time: time::unix(1441973427, 0),
        typeflag: 'S',
        uname: "rawr",
        gname: "dsnet",
        access_time: time::unix(1441991948, 0),
        change_time: time::unix(1441973436, 0),
        format: FORMAT_GNU,
    }] }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/pax-multi-hdrs.tar", headers: [&Header {
        name: "bar",
        linkname: "PAX4/PAX4/long-linkpath-name",
        mod_time: time::unix(0, 0),
        typeflag: '2',
        pax_records: { "linkpath": "PAX4/PAX4/long-linkpath-name" },
        format: FORMAT_PAX,
    }] }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/gnu-long-nul.tar", headers: [&Header {
        name: "0123456789",
        mode: 0o644,
        uid: 1000,
        gid: 1000,
        mod_time: time::unix(1486082191, 0),
        typeflag: '0',
        uname: "rawr",
        gname: "dsnet",
        format: FORMAT_GNU,
    }] }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/gnu-utf8.tar", headers: [&Header {
        name: "☺☻☹☺☻☹☺☻☹☺☻☹☺☻☹☺☻☹☺☻☹☺☻☹☺☻☹☺☻☹☺☻☹☺☻☹☺☻☹☺☻☹☺☻☹☺☻☹☺☻☹☺☻☹",
        mode: 0o644,
        uid: 1000,
        gid: 1000,
        mod_time: time::unix(0, 0),
        typeflag: '0',
        uname: "☺",
        gname: "⚹",
        format: FORMAT_GNU,
    }] }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/gnu-not-utf8.tar", headers: [&Header {
        name: "hi\x80\x81\x82\x83bye",
        mode: 0o644,
        uid: 1000,
        gid: 1000,
        mod_time: time::unix(0, 0),
        typeflag: '0',
        uname: "rawr",
        gname: "dsnet",
        format: FORMAT_GNU,
    }] }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/pax-nul-xattrs.tar", err: err_header }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/pax-nul-path.tar", err: err_header }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/neg-size.tar.base64", obscured: true, err: err_header }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/issue10968.tar", err: err_header }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/issue11169.tar", err: err_header }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/issue12435.tar", err: err_header }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/invalid-go17.tar", headers: [&Header {
        name: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/foo",
        uid: 0o10000000,
        mod_time: time::unix(0, 0),
        typeflag: '0',
    }] }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/ustar-file-devs.tar", headers: [&Header {
        name: "file",
        mode: 0o644,
        typeflag: '0',
        mod_time: time::unix(0, 0),
        devmajor: 1,
        devminor: 1,
        format: FORMAT_USTAR,
    }] }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/gnu-nil-sparse-data.tar", headers: [&Header { name: "sparse.db", typeflag: TYPE_GNU_SPARSE, size: 1000, mod_time: time::unix(0, 0), format: FORMAT_GNU }] }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/gnu-nil-sparse-hole.tar", headers: [&Header { name: "sparse.db", typeflag: TYPE_GNU_SPARSE, size: 1000, mod_time: time::unix(0, 0), format: FORMAT_GNU }] }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/pax-nil-sparse-data.tar", headers: [&Header {
        name: "sparse.db",
        typeflag: TYPE_REG,
        size: 1000,
        mod_time: time::unix(0, 0),
        pax_records: {
            "size": "1512",
            "GNU.sparse.major": "1",
            "GNU.sparse.minor": "0",
            "GNU.sparse.realsize": "1000",
            "GNU.sparse.name": "sparse.db",
        },
        format: FORMAT_PAX,
    }] }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/pax-nil-sparse-hole.tar", headers: [&Header {
        name: "sparse.db",
        typeflag: TYPE_REG,
        size: 1000,
        mod_time: time::unix(0, 0),
        pax_records: {
            "size": "512",
            "GNU.sparse.major": "1",
            "GNU.sparse.minor": "0",
            "GNU.sparse.realsize": "1000",
            "GNU.sparse.name": "sparse.db",
        },
        format: FORMAT_PAX,
    }] }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/trailing-slash.tar", headers: [&Header {
        typeflag: TYPE_DIR,
        name: strings::repeat("123456789/", 30),
        mod_time: time::unix(0, 0),
        pax_records: { "path": strings::repeat("123456789/", 30) },
        format: FORMAT_PAX,
    }] }, struct { file: string, obscured: boolean, headers: [&Header], chksums: [string], err: Error } { file: "testdata/gnu-sparse-many-zeros.tar.bz2", err: err_sparse_too_long }]
    for v in vectors {
        t.run(strings::trim_suffix(path::base(v.file), ".base64"), function(mutable t: &testing::T) {
            let mutable path = v.file
            if v.obscured {
                let (tf, err) = obscuretestdata::decode_to_temp_file(path)
                if err != nil {
                    t.fatalf("obscuredtestdata.DecodeToTempFile(%s): %v", path, err)
                }
                path = tf
            }
            let (mutable f, mutable err) = os::open(path)
            if err != nil {
                t.fatalf("unexpected error: %v", err)
            }
            defer f.close()
            let mutable fr: io::Reader = f
            if strings::has_suffix(v.file, ".bz2") or strings::has_suffix(v.file, ".bz2.base64") {
                fr = bzip2::new_reader(fr)
            }
            let mutable tr = new_reader(fr)
            let mutable hdrs: [&Header] = nil
            let mutable chksums: [string] = nil
            let rdbuf = ([byte])::with_length(8)
            loop {
                let mutable hdr: &Header = nil
                (hdr, err) = tr.next()
                if err != nil {
                    if err == io::eof {
                        err = nil
                    }
                    break
                }
                hdrs = hdrs.appending(hdr)
                if v.chksums == nil {
                    continue
                }
                let h = crc32::new_ieee()
                (_, err) = io::copy_buffer(h, tr, rdbuf)
                if err != nil {
                    break
                }
                chksums = chksums.appending(fmt::sprintf("%x", h.sum(nil)))
            }
            for (i, hdr) in hdrs {
                if i >= v.headers.length() {
                    t.fatalf("entry %d: unexpected header:\ngot %+v", i, *hdr)
                }
                if not reflect::deep_equal(*hdr, *v.headers[i]) {
                    t.fatalf("entry %d: incorrect header:\ngot  %+v\nwant %+v", i, *hdr, *v.headers[i])
                }
            }
            if hdrs.length() != v.headers.length() {
                t.fatalf("got %d headers, want %d headers", hdrs.length(), v.headers.length())
            }
            for (i, sum) in chksums {
                if i >= v.chksums.length() {
                    t.fatalf("entry %d: unexpected sum: got %s", i, sum)
                }
                if sum != v.chksums[i] {
                    t.fatalf("entry %d: incorrect checksum: got %s, want %s", i, sum, v.chksums[i])
                }
            }
            if err != v.err {
                t.fatalf("unexpected error: got %v, want %v", err, v.err)
            }
            f.close()
        })
    }
}

export function test_partial_read(mutable t: &testing::T) {
    struct TestCase {
        cnt: integer,
        output: string,
    }
    let vectors: [struct { file: string, cases: [TestCase] }] = [struct { file: string, cases: [TestCase] } { file: "testdata/gnu.tar", cases: [TestCase { cnt: 4, output: "Kilt" }, TestCase { cnt: 6, output: "Google" }] }, struct { file: string, cases: [TestCase] } { file: "testdata/sparse-formats.tar", cases: [
        TestCase { cnt: 2, output: "\x00G" }, TestCase { cnt: 4, output: "\x00G\x00o" },
        TestCase { cnt: 6, output: "\x00G\x00o\x00G" },
        TestCase { cnt: 8, output: "\x00G\x00o\x00G\x00o" }, TestCase { cnt: 4, output: "end\n" }
    ] }]
    for v in vectors {
        t.run(path::base(v.file), function(mutable t: &testing::T) {
            let (mutable f, err) = os::open(v.file)
            if err != nil {
                t.fatalf("Open() error: %v", err)
            }
            defer f.close()
            let mutable tr = new_reader(f)
            for (i, tc) in v.cases {
                let (hdr, err) = tr.next()
                if err != nil or hdr == nil {
                    t.fatalf("entry %d, Next(): got %v, want %v", i, err, nil)
                }
                let buf = ([byte])::with_length(tc.cnt)
                {
                    let (_, err) = io::read_full(tr, buf)
                    if err != nil {
                        t.fatalf("entry %d, ReadFull(): got %v, want %v", i, err, nil)
                    }
                }
                if buf as string != tc.output {
                    t.fatalf("entry %d, ReadFull(): got %q, want %q", i, buf as string, tc.output)
                }
            }
            {
                let (_, err) = tr.next()
                if err != io::eof {
                    t.fatalf("Next(): got %v, want EOF", err)
                }
            }
        })
    }
}

export function test_uninitialized_read(mutable t: &testing::T) {
    let (mutable f, mutable err) = os::open("testdata/gnu.tar")
    if err != nil {
        t.fatalf("Unexpected error: %v", err)
    }
    defer f.close()
    let mutable tr = new_reader(f)
    (_, err) = tr.read(([byte])::with_length(0))
    if err == nil or err != io::eof {
        t.errorf("Unexpected error: %v, wanted %v", err, io::eof)
    }
}

struct Reader_inner {
    export reader: io::Reader,
}

export function (self_recv: Reader_inner).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}

struct ReadSeeker {
    export read_seeker: io::ReadSeeker,
}

export function (self_recv: ReadSeeker).read(p: [byte]) -> (integer, Error) {
    return self_recv.read_seeker.read(p)
}

export function (self_recv: ReadSeeker).seek(offset: int64, whence: integer) -> (int64, Error) {
    return self_recv.read_seeker.seek(offset, whence)
}

struct ReadBadSeeker {
    export read_seeker: io::ReadSeeker,
}

export function (self_recv: ReadBadSeeker).read(p: [byte]) -> (integer, Error) {
    return self_recv.read_seeker.read(p)
}

export function (rbs: &ReadBadSeeker).seek(_: int64, _: integer) -> (int64, Error) {
    return (0, fmt::errorf("illegal seek"))
}

// test_read_truncation tests the ending condition on various truncated files and
// that truncated files are still detected even if the underlying io.Reader
// satisfies io.Seeker.
export function test_read_truncation(mutable t: &testing::T) {
    let mutable ss: [string] = nil
    for p in (([string]) { "testdata/gnu.tar", "testdata/ustar-file-reg.tar", "testdata/pax-path-hdr.tar", "testdata/sparse-formats.tar" }) {
        let (buf, err) = os::read_file(p)
        if err != nil {
            t.fatalf("unexpected error: %v", err)
        }
        ss = ss.appending(buf as string)
    }
    let data1 = ss[0]
    let mutable data2 = ss[1]
    let pax = ss[2]
    let sparse = ss[3]
    data2 += strings::repeat("\x00", 10 * 512)
    let trash = strings::repeat("garbage ", 64)
    let vectors: [struct { input: string, cnt: integer, err: Error }] = [
        struct { input: string, cnt: integer, err: Error } { input: "", cnt: 0, err: io::eof },
        struct { input: string, cnt: integer, err: Error } { input: data1[..<511], cnt: 0, err: io::err_unexpected_eof },
        struct { input: string, cnt: integer, err: Error } { input: data1[..<512], cnt: 1, err: io::err_unexpected_eof },
        struct { input: string, cnt: integer, err: Error } { input: data1[..<1024], cnt: 1, err: io::eof },
        struct { input: string, cnt: integer, err: Error } { input: data1[..<1536], cnt: 2, err: io::err_unexpected_eof },
        struct { input: string, cnt: integer, err: Error } { input: data1[..<2048], cnt: 2, err: io::eof },
        struct { input: string, cnt: integer, err: Error } { input: data1, cnt: 2, err: io::eof },
        struct { input: string, cnt: integer, err: Error } { input: data1[..<2048] + data2[..<1536], cnt: 3, err: io::eof },
        struct { input: string, cnt: integer, err: Error } { input: data2[..<511], cnt: 0, err: io::err_unexpected_eof },
        struct { input: string, cnt: integer, err: Error } { input: data2[..<512], cnt: 1, err: io::err_unexpected_eof },
        struct { input: string, cnt: integer, err: Error } { input: data2[..<1195], cnt: 1, err: io::err_unexpected_eof },
        struct { input: string, cnt: integer, err: Error } { input: data2[..<1196], cnt: 1, err: io::eof },
        struct { input: string, cnt: integer, err: Error } { input: data2[..<1200], cnt: 1, err: io::eof },
        struct { input: string, cnt: integer, err: Error } { input: data2[..<1535], cnt: 1, err: io::eof },
        struct { input: string, cnt: integer, err: Error } { input: data2[..<1536], cnt: 1, err: io::eof },
        struct { input: string, cnt: integer, err: Error } { input: data2[..<1536] + trash[..<1], cnt: 1, err: io::err_unexpected_eof },
        struct { input: string, cnt: integer, err: Error } { input: data2[..<1536] + trash[..<511], cnt: 1, err: io::err_unexpected_eof },
        struct { input: string, cnt: integer, err: Error } { input: data2[..<1536] + trash, cnt: 1, err: err_header },
        struct { input: string, cnt: integer, err: Error } { input: data2[..<2048], cnt: 1, err: io::eof },
        struct { input: string, cnt: integer, err: Error } { input: data2[..<2048] + trash[..<1], cnt: 1, err: io::err_unexpected_eof },
        struct { input: string, cnt: integer, err: Error } { input: data2[..<2048] + trash[..<511], cnt: 1, err: io::err_unexpected_eof },
        struct { input: string, cnt: integer, err: Error } { input: data2[..<2048] + trash, cnt: 1, err: err_header },
        struct { input: string, cnt: integer, err: Error } { input: data2[..<2560], cnt: 1, err: io::eof },
        struct { input: string, cnt: integer, err: Error } { input: data2[..<2560] + trash[..<1], cnt: 1, err: io::eof },
        struct { input: string, cnt: integer, err: Error } { input: data2[..<2560] + trash[..<511], cnt: 1, err: io::eof },
        struct { input: string, cnt: integer, err: Error } { input: data2[..<2560] + trash, cnt: 1, err: io::eof },
        struct { input: string, cnt: integer, err: Error } { input: data2[..<3072], cnt: 1, err: io::eof },
        struct { input: string, cnt: integer, err: Error } { input: pax, cnt: 0, err: io::eof },
        struct { input: string, cnt: integer, err: Error } { input: pax + trash[..<1], cnt: 0, err: io::err_unexpected_eof },
        struct { input: string, cnt: integer, err: Error } { input: pax + trash[..<511], cnt: 0, err: io::err_unexpected_eof },
        struct { input: string, cnt: integer, err: Error } { input: sparse[..<511], cnt: 0, err: io::err_unexpected_eof },
        struct { input: string, cnt: integer, err: Error } { input: sparse[..<512], cnt: 0, err: io::err_unexpected_eof },
        struct { input: string, cnt: integer, err: Error } { input: sparse[..<3584], cnt: 1, err: io::eof },
        struct { input: string, cnt: integer, err: Error } { input: sparse[..<9200], cnt: 1, err: io::eof },
        struct { input: string, cnt: integer, err: Error } { input: sparse[..<9216], cnt: 1, err: io::eof },
        struct { input: string, cnt: integer, err: Error } { input: sparse[..<9728], cnt: 2, err: io::err_unexpected_eof },
        struct { input: string, cnt: integer, err: Error } { input: sparse[..<10240], cnt: 2, err: io::eof },
        struct { input: string, cnt: integer, err: Error } { input: sparse[..<11264], cnt: 2, err: io::err_unexpected_eof },
        struct { input: string, cnt: integer, err: Error } { input: sparse, cnt: 5, err: io::eof },
        struct { input: string, cnt: integer, err: Error } { input: sparse + trash, cnt: 5, err: io::eof }
    ]
    for (i, v) in vectors {
        {
            let mutable j = 0
            while j < 6 {
                let mutable tr: &Reader = nil
                let mutable s1: string = ""
                let mutable s2: string = ""
                when j is {
                    0 => {
                        tr = new_reader(&Reader_inner { reader: strings::new_reader(v.input) })
                        (s1, s2) = ("io.Reader", "auto")
                    }
                    1 => {
                        tr = new_reader(&Reader_inner { reader: strings::new_reader(v.input) })
                        (s1, s2) = ("io.Reader", "manual")
                    }
                    2 => {
                        tr = new_reader(&ReadSeeker { read_seeker: strings::new_reader(v.input) })
                        (s1, s2) = ("io.ReadSeeker", "auto")
                    }
                    3 => {
                        tr = new_reader(&ReadSeeker { read_seeker: strings::new_reader(v.input) })
                        (s1, s2) = ("io.ReadSeeker", "manual")
                    }
                    4 => {
                        tr = new_reader(&ReadBadSeeker { read_seeker: strings::new_reader(v.input) })
                        (s1, s2) = ("ReadBadSeeker", "auto")
                    }
                    5 => {
                        tr = new_reader(&ReadBadSeeker { read_seeker: strings::new_reader(v.input) })
                        (s1, s2) = ("ReadBadSeeker", "manual")
                    }
                }
                let mutable cnt: integer = 0
                let mutable err: Error = nil
                loop {
                    {
                        (_, err) = tr.next()
                        if err != nil {
                            break
                        }
                    }
                    cnt += 1
                    if s2 == "manual" {
                        {
                            (_, err) = tr.write_to(io::discard)
                            if err != nil {
                                break
                            }
                        }
                    }
                }
                if err != v.err {
                    t.errorf("test %d, NewReader(%s) with %s discard: got %v, want %v", i, s1, s2, err, v.err)
                }
                if cnt != v.cnt {
                    t.errorf("test %d, NewReader(%s) with %s discard: got %d headers, want %d headers", i, s1, s2, cnt, v.cnt)
                }
                j += 1
            }
        }
    }
}

// test_read_header_only tests that Reader does not attempt to read special
// header-only files.
export function test_read_header_only(mutable t: &testing::T) {
    let (mutable f, err) = os::open("testdata/hdr-only.tar")
    if err != nil {
        t.fatalf("unexpected error: %v", err)
    }
    defer f.close()
    let mutable hdrs: [&Header] = nil
    let mutable tr = new_reader(f)
    loop {
        let (hdr, err) = tr.next()
        if err == io::eof {
            break
        }
        if err != nil {
            t.errorf("Next(): got %v, want %v", err, nil)
            continue
        }
        hdrs = hdrs.appending(hdr)
        let (cnt, _) = io::read_full(tr, [0])
        if cnt > 0 and hdr.typeflag != TYPE_REG {
            t.errorf("ReadFull(...): got %d bytes, want 0 bytes", cnt)
        }
    }
    if hdrs.length() != 16 {
        t.fatalf("len(hdrs): got %d, want %d", hdrs.length(), 16)
    }
    {
        let mutable i = 0
        while i < 8 {
            let mutable hdr1 = hdrs[i + 0]
            let mutable hdr2 = hdrs[i + 8]
            (hdr1.size, hdr2.size) = (0, 0)
            if not reflect::deep_equal(*hdr1, *hdr2) {
                t.errorf("incorrect header:\ngot  %+v\nwant %+v", *hdr1, *hdr2)
            }
            i += 1
        }
    }
}

export function test_merge_pax(mutable t: &testing::T) {
    let vectors: [struct { in: {string: string}, want: &Header, ok: boolean }] = [struct { in: {string: string}, want: &Header, ok: boolean } { in: { "path": "a/b/c", "uid": "1000", "mtime": "1350244992.023960108" }, want: &Header {
        name: "a/b/c",
        uid: 1000,
        mod_time: time::unix(1350244992, 23960108),
        pax_records: { "path": "a/b/c", "uid": "1000", "mtime": "1350244992.023960108" },
    }, ok: true }, struct { in: {string: string}, want: &Header, ok: boolean } { in: { "gid": "gtgergergersagersgers" }, ok: false }, struct { in: {string: string}, want: &Header, ok: boolean } { in: { "missing": "missing", "SCHILY.xattr.key": "value" }, want: &Header { xattrs: { "key": "value" }, pax_records: { "missing": "missing", "SCHILY.xattr.key": "value" } }, ok: true }]
    for (i, v) in vectors {
        let got = &Header {}
        let err = merge_pax(got, v.in)
        if v.ok and not reflect::deep_equal(*got, *v.want) {
            t.errorf("test %d, mergePAX(...):\ngot  %+v\nwant %+v", i, *got, *v.want)
        }
        {
            let ok = err == nil
            if ok != v.ok {
                t.errorf("test %d, mergePAX(...): got %v, want %v", i, ok, v.ok)
            }
        }
    }
}

export function test_parse_pax(mutable t: &testing::T) {
    let vectors: [struct { in: string, want: {string: string}, ok: boolean }] = [
        struct { in: string, want: {string: string}, ok: boolean } { in: "", want: nil, ok: true },
        struct { in: string, want: {string: string}, ok: boolean } { in: "6 k=1\n", want: { "k": "1" }, ok: true },
        struct { in: string, want: {string: string}, ok: boolean } { in: "10 a=name\n", want: { "a": "name" }, ok: true },
        struct { in: string, want: {string: string}, ok: boolean } { in: "9 a=name\n", want: { "a": "name" }, ok: true },
        struct { in: string, want: {string: string}, ok: boolean } { in: "30 mtime=1350244992.023960108\n", want: { "mtime": "1350244992.023960108" }, ok: true },
        struct { in: string, want: {string: string}, ok: boolean } { in: "3 somelongkey=\n", want: nil, ok: false },
        struct { in: string, want: {string: string}, ok: boolean } { in: "50 tooshort=\n", want: nil, ok: false },
        struct { in: string, want: {string: string}, ok: boolean } { in: "13 key1=haha\n13 key2=nana\n13 key3=kaka\n", want: { "key1": "haha", "key2": "nana", "key3": "kaka" }, ok: true },
        struct { in: string, want: {string: string}, ok: boolean } { in: "13 key1=val1\n13 key2=val2\n8 key1=\n", want: { "key1": "", "key2": "val2" }, ok: true },
        struct { in: string, want: {string: string}, ok: boolean } { in: "22 GNU.sparse.size=10\n26 GNU.sparse.numblocks=2\n" + "23 GNU.sparse.offset=1\n25 GNU.sparse.numbytes=2\n" + "23 GNU.sparse.offset=3\n25 GNU.sparse.numbytes=4\n", want: { PAX_GNU_SPARSE_SIZE: "10", PAX_GNU_SPARSE_NUM_BLOCKS: "2", PAX_GNU_SPARSE_MAP: "1,2,3,4" }, ok: true },
        struct { in: string, want: {string: string}, ok: boolean } { in: "22 GNU.sparse.size=10\n26 GNU.sparse.numblocks=1\n" + "25 GNU.sparse.numbytes=2\n23 GNU.sparse.offset=1\n", want: nil, ok: false },
        struct { in: string, want: {string: string}, ok: boolean } { in: "22 GNU.sparse.size=10\n26 GNU.sparse.numblocks=1\n" + "25 GNU.sparse.offset=1,2\n25 GNU.sparse.numbytes=2\n", want: nil, ok: false }
    ]
    for (i, v) in vectors {
        let r = strings::new_reader(v.in)
        let (got, err) = parse_pax(r)
        if not maps::equal(got, v.want) and not (got.length() == 0 and v.want.length() == 0) {
            t.errorf("test %d, parsePAX():\ngot  %v\nwant %v", i, got, v.want)
        }
        {
            let ok = err == nil
            if ok != v.ok {
                t.errorf("test %d, parsePAX(): got %v, want %v", i, ok, v.ok)
            }
        }
    }
}

export function test_read_old_gnu_sparse_map(mutable t: &testing::T) {
    let populate_sparse_map = function(sa: SparseArray, mutable sps: [string]) -> [string] {
        {
            let mutable i = 0
            while sps.length() > 0 and i < sa.max_entries() {
                sa.entry(i).copy_from(sps[0])
                sps = sps[1..]
                i += 1
            }
        }
        if sps.length() > 0 {
            sa.is_extended().copy_from("\x80")
        }
        return sps
    }
    let make_input = function(format: Format, size: string, mutable sps: [string]...) -> [byte] {
        let mutable out: [byte] = nil
        let mutable blk: Block = Block::zero()
        let mutable gnu = blk.to_gnu()
        let sparse = gnu.sparse()
        gnu.real_size().copy_from(size)
        sps = populate_sparse_map(sparse, sps)
        if format != FORMAT_UNKNOWN {
            blk.set_format(format)
        }
        out = out.extend(blk[..])
        while sps.length() > 0 {
            let mutable blk: Block = Block::zero()
            sps = populate_sparse_map(blk.to_sparse(), sps)
            out = out.extend(blk[..])
        }
        return out
    }
    let make_sparse_strings = function(sp: [SparseEntry]) -> [string] {
        let mutable out: [string] = nil
        let mutable f = Formatter {}
        for s in sp {
            let b: [byte; 24] = ([byte; 24])::zero()
            f.format_numeric(b[..<12], s.offset)
            f.format_numeric(b[12..], s.length)
            out = out.appending(b[..] as string)
        }
        return out
    }
    let vectors: [struct { input: [byte], want_map: SparseDatas, want_size: int64, want_err: Error }] = [struct { input: [byte], want_map: SparseDatas, want_size: int64, want_err: Error } { input: make_input(FORMAT_UNKNOWN, ""), want_err: err_header }, struct { input: [byte], want_map: SparseDatas, want_size: int64, want_err: Error } { input: make_input(FORMAT_GNU, "1234", "fewa"), want_size: 0o1234, want_err: err_header }, struct { input: [byte], want_map: SparseDatas, want_size: int64, want_err: Error } { input: make_input(FORMAT_GNU, "0031"), want_size: 0o31 }, struct { input: [byte], want_map: SparseDatas, want_size: int64, want_err: Error } { input: make_input(FORMAT_GNU, "80"), want_err: err_header }, struct { input: [byte], want_map: SparseDatas, want_size: int64, want_err: Error } { input: make_input(FORMAT_GNU, "1234", make_sparse_strings(SparseDatas { SparseEntry { offset: 0, length: 0 }, SparseEntry { offset: 1, length: 1 } })...), want_map: SparseDatas { SparseEntry { offset: 0, length: 0 }, SparseEntry { offset: 1, length: 1 } }, want_size: 0o1234 }, struct { input: [byte], want_map: SparseDatas, want_size: int64, want_err: Error } { input: make_input(FORMAT_GNU, "1234", make_sparse_strings(SparseDatas { SparseEntry { offset: 0, length: 0 }, SparseEntry { offset: 1, length: 1 } }).extend(([string]) { "", "blah" })...), want_map: SparseDatas { SparseEntry { offset: 0, length: 0 }, SparseEntry { offset: 1, length: 1 } }, want_size: 0o1234 }, struct { input: [byte], want_map: SparseDatas, want_size: int64, want_err: Error } { input: make_input(FORMAT_GNU, "3333", make_sparse_strings(SparseDatas { SparseEntry { offset: 0, length: 1 }, SparseEntry { offset: 2, length: 1 }, SparseEntry { offset: 4, length: 1 }, SparseEntry { offset: 6, length: 1 } })...), want_map: SparseDatas { SparseEntry { offset: 0, length: 1 }, SparseEntry { offset: 2, length: 1 }, SparseEntry { offset: 4, length: 1 }, SparseEntry { offset: 6, length: 1 } }, want_size: 0o3333 }, struct { input: [byte], want_map: SparseDatas, want_size: int64, want_err: Error } { input: make_input(FORMAT_GNU, "", make_sparse_strings(SparseDatas { SparseEntry { offset: 0, length: 1 }, SparseEntry { offset: 2, length: 1 } }).extend(([string]) { "", "" }).extend(make_sparse_strings(SparseDatas { SparseEntry { offset: 4, length: 1 }, SparseEntry { offset: 6, length: 1 } }))...), want_map: SparseDatas { SparseEntry { offset: 0, length: 1 }, SparseEntry { offset: 2, length: 1 }, SparseEntry { offset: 4, length: 1 }, SparseEntry { offset: 6, length: 1 } } }, struct { input: [byte], want_map: SparseDatas, want_size: int64, want_err: Error } { input: make_input(FORMAT_GNU, "", make_sparse_strings(SparseDatas { SparseEntry { offset: 0, length: 1 }, SparseEntry { offset: 2, length: 1 }, SparseEntry { offset: 4, length: 1 }, SparseEntry { offset: 6, length: 1 }, SparseEntry { offset: 8, length: 1 }, SparseEntry { offset: 10, length: 1 } })...)[..<BLOCK_SIZE], want_err: io::err_unexpected_eof }, struct { input: [byte], want_map: SparseDatas, want_size: int64, want_err: Error } { input: make_input(FORMAT_GNU, "", make_sparse_strings(SparseDatas { SparseEntry { offset: 0, length: 1 }, SparseEntry { offset: 2, length: 1 }, SparseEntry { offset: 4, length: 1 }, SparseEntry { offset: 6, length: 1 }, SparseEntry { offset: 8, length: 1 }, SparseEntry { offset: 10, length: 1 } })...)[..<3 * BLOCK_SIZE / 2], want_err: io::err_unexpected_eof }, struct { input: [byte], want_map: SparseDatas, want_size: int64, want_err: Error } { input: make_input(FORMAT_GNU, "", make_sparse_strings(SparseDatas { SparseEntry { offset: 0, length: 1 }, SparseEntry { offset: 2, length: 1 }, SparseEntry { offset: 4, length: 1 }, SparseEntry { offset: 6, length: 1 }, SparseEntry { offset: 8, length: 1 }, SparseEntry { offset: 10, length: 1 } })...), want_map: SparseDatas { SparseEntry { offset: 0, length: 1 }, SparseEntry { offset: 2, length: 1 }, SparseEntry { offset: 4, length: 1 }, SparseEntry { offset: 6, length: 1 }, SparseEntry { offset: 8, length: 1 }, SparseEntry { offset: 10, length: 1 } } }, struct { input: [byte], want_map: SparseDatas, want_size: int64, want_err: Error } { input: make_input(FORMAT_GNU, "", make_sparse_strings(SparseDatas { SparseEntry { offset: 10 << 30, length: 512 }, SparseEntry { offset: 20 << 30, length: 512 } })...), want_map: SparseDatas { SparseEntry { offset: 10 << 30, length: 512 }, SparseEntry { offset: 20 << 30, length: 512 } } }, struct { input: [byte], want_map: SparseDatas, want_size: int64, want_err: Error } { input: make_input(FORMAT_GNU, "", make_sparse_strings(function() -> SparseDatas {
        let mutable datas: SparseDatas = nil
        {
            let mutable i: int64 = 0
            while i < (1 << 20) as int64 {
                datas = datas.appending(SparseEntry { offset: i * 2, length: i * 2 + 1 })
                i += 1
            }
        }
        return datas
    }())...), want_err: err_sparse_too_long }]
    for (i, v) in vectors {
        let mutable blk: Block = Block::zero()
        let mutable hdr = Header {}
        v.input = v.input[blk[..].copy_from(v.input)..]
        let mutable tr = Reader { r: bytes::new_reader(v.input) }
        let (got, err) = tr.read_old_gnu_sparse_map(&hdr, &blk)
        if not slices::equal(got, v.want_map) {
            t.errorf("test %d, readOldGNUSparseMap(): got %v, want %v", i, got, v.want_map)
        }
        if err != v.want_err {
            t.errorf("test %d, readOldGNUSparseMap() = %v, want %v", i, err, v.want_err)
        }
        if hdr.size != v.want_size {
            t.errorf("test %d, Header.Size = %d, want %d", i, hdr.size, v.want_size)
        }
    }
}

export function test_read_gnu_sparse_pax_headers(mutable t: &testing::T) {
    let pad_input = function(s: string) -> string {
        return s + (zero_block[..<block_padding(s.length() as int64)] as string)
    }
    let vectors: [struct { input_data: string, input_hdrs: {string: string}, want_map: SparseDatas, want_size: int64, want_name: string, want_err: Error }] = [struct { input_data: string, input_hdrs: {string: string}, want_map: SparseDatas, want_size: int64, want_name: string, want_err: Error } { input_hdrs: nil, want_err: nil }, struct { input_data: string, input_hdrs: {string: string}, want_map: SparseDatas, want_size: int64, want_name: string, want_err: Error } { input_hdrs: { PAX_GNU_SPARSE_NUM_BLOCKS: strconv::format_int(math::MAX_INT64, 10), PAX_GNU_SPARSE_MAP: "0,1,2,3" }, want_err: err_header }, struct { input_data: string, input_hdrs: {string: string}, want_map: SparseDatas, want_size: int64, want_name: string, want_err: Error } { input_hdrs: { PAX_GNU_SPARSE_NUM_BLOCKS: "4\x00", PAX_GNU_SPARSE_MAP: "0,1,2,3" }, want_err: err_header }, struct { input_data: string, input_hdrs: {string: string}, want_map: SparseDatas, want_size: int64, want_name: string, want_err: Error } { input_hdrs: { PAX_GNU_SPARSE_NUM_BLOCKS: "4", PAX_GNU_SPARSE_MAP: "0,1,2,3" }, want_err: err_header }, struct { input_data: string, input_hdrs: {string: string}, want_map: SparseDatas, want_size: int64, want_name: string, want_err: Error } { input_hdrs: { PAX_GNU_SPARSE_NUM_BLOCKS: "2", PAX_GNU_SPARSE_MAP: "0,1,2,3" }, want_map: SparseDatas { SparseEntry { offset: 0, length: 1 }, SparseEntry { offset: 2, length: 3 } } }, struct { input_data: string, input_hdrs: {string: string}, want_map: SparseDatas, want_size: int64, want_name: string, want_err: Error } { input_hdrs: { PAX_GNU_SPARSE_NUM_BLOCKS: "2", PAX_GNU_SPARSE_MAP: "0, 1,2,3" }, want_err: err_header }, struct { input_data: string, input_hdrs: {string: string}, want_map: SparseDatas, want_size: int64, want_name: string, want_err: Error } { input_hdrs: { PAX_GNU_SPARSE_NUM_BLOCKS: "2", PAX_GNU_SPARSE_MAP: "0,1,02,3", PAX_GNU_SPARSE_REAL_SIZE: "4321" }, want_map: SparseDatas { SparseEntry { offset: 0, length: 1 }, SparseEntry { offset: 2, length: 3 } }, want_size: 4321 }, struct { input_data: string, input_hdrs: {string: string}, want_map: SparseDatas, want_size: int64, want_name: string, want_err: Error } { input_hdrs: { PAX_GNU_SPARSE_NUM_BLOCKS: "2", PAX_GNU_SPARSE_MAP: "0,one1,2,3" }, want_err: err_header }, struct { input_data: string, input_hdrs: {string: string}, want_map: SparseDatas, want_size: int64, want_name: string, want_err: Error } {
        input_hdrs: {
            PAX_GNU_SPARSE_MAJOR: "0",
            PAX_GNU_SPARSE_MINOR: "0",
            PAX_GNU_SPARSE_NUM_BLOCKS: "2",
            PAX_GNU_SPARSE_MAP: "0,1,2,3",
            PAX_GNU_SPARSE_SIZE: "1234",
            PAX_GNU_SPARSE_REAL_SIZE: "4321",
            PAX_GNU_SPARSE_NAME: "realname",
        },
        want_map: SparseDatas { SparseEntry { offset: 0, length: 1 }, SparseEntry { offset: 2, length: 3 } },
        want_size: 1234,
        want_name: "realname",
    }, struct { input_data: string, input_hdrs: {string: string}, want_map: SparseDatas, want_size: int64, want_name: string, want_err: Error } {
        input_hdrs: {
            PAX_GNU_SPARSE_MAJOR: "0",
            PAX_GNU_SPARSE_MINOR: "0",
            PAX_GNU_SPARSE_NUM_BLOCKS: "1",
            PAX_GNU_SPARSE_MAP: "10737418240,512",
            PAX_GNU_SPARSE_SIZE: "10737418240",
            PAX_GNU_SPARSE_NAME: "realname",
        },
        want_map: SparseDatas { SparseEntry { offset: 10737418240, length: 512 } },
        want_size: 10737418240,
        want_name: "realname",
    }, struct { input_data: string, input_hdrs: {string: string}, want_map: SparseDatas, want_size: int64, want_name: string, want_err: Error } { input_hdrs: {
        PAX_GNU_SPARSE_MAJOR: "0",
        PAX_GNU_SPARSE_MINOR: "0",
        PAX_GNU_SPARSE_NUM_BLOCKS: "0",
        PAX_GNU_SPARSE_MAP: "",
    }, want_map: SparseDatas::with_length(0) }, struct { input_data: string, input_hdrs: {string: string}, want_map: SparseDatas, want_size: int64, want_name: string, want_err: Error } { input_hdrs: {
        PAX_GNU_SPARSE_MAJOR: "0",
        PAX_GNU_SPARSE_MINOR: "1",
        PAX_GNU_SPARSE_NUM_BLOCKS: "4",
        PAX_GNU_SPARSE_MAP: "0,5,10,5,20,5,30,5",
    }, want_map: SparseDatas { SparseEntry { offset: 0, length: 5 }, SparseEntry { offset: 10, length: 5 }, SparseEntry { offset: 20, length: 5 }, SparseEntry { offset: 30, length: 5 } } }, struct { input_data: string, input_hdrs: {string: string}, want_map: SparseDatas, want_size: int64, want_name: string, want_err: Error } { input_hdrs: {
        PAX_GNU_SPARSE_MAJOR: "1",
        PAX_GNU_SPARSE_MINOR: "0",
        PAX_GNU_SPARSE_NUM_BLOCKS: "4",
        PAX_GNU_SPARSE_MAP: "0,5,10,5,20,5,30,5",
    }, want_err: io::err_unexpected_eof }, struct { input_data: string, input_hdrs: {string: string}, want_map: SparseDatas, want_size: int64, want_name: string, want_err: Error } { input_data: pad_input("0\n"), input_hdrs: { PAX_GNU_SPARSE_MAJOR: "1", PAX_GNU_SPARSE_MINOR: "0" }, want_map: SparseDatas::with_length(0) }, struct { input_data: string, input_hdrs: {string: string}, want_map: SparseDatas, want_size: int64, want_name: string, want_err: Error } { input_data: pad_input("0\n")[..<BLOCK_SIZE - 1] + "#", input_hdrs: { PAX_GNU_SPARSE_MAJOR: "1", PAX_GNU_SPARSE_MINOR: "0" }, want_map: SparseDatas::with_length(0) }, struct { input_data: string, input_hdrs: {string: string}, want_map: SparseDatas, want_size: int64, want_name: string, want_err: Error } { input_data: pad_input("0"), input_hdrs: { PAX_GNU_SPARSE_MAJOR: "1", PAX_GNU_SPARSE_MINOR: "0" }, want_err: io::err_unexpected_eof }, struct { input_data: string, input_hdrs: {string: string}, want_map: SparseDatas, want_size: int64, want_name: string, want_err: Error } { input_data: pad_input("ab\n"), input_hdrs: { PAX_GNU_SPARSE_MAJOR: "1", PAX_GNU_SPARSE_MINOR: "0" }, want_err: err_header }, struct { input_data: string, input_hdrs: {string: string}, want_map: SparseDatas, want_size: int64, want_name: string, want_err: Error } { input_data: pad_input("1\n2\n3\n"), input_hdrs: { PAX_GNU_SPARSE_MAJOR: "1", PAX_GNU_SPARSE_MINOR: "0" }, want_map: SparseDatas { SparseEntry { offset: 2, length: 3 } } }, struct { input_data: string, input_hdrs: {string: string}, want_map: SparseDatas, want_size: int64, want_name: string, want_err: Error } { input_data: pad_input("1\n2\n"), input_hdrs: { PAX_GNU_SPARSE_MAJOR: "1", PAX_GNU_SPARSE_MINOR: "0" }, want_err: io::err_unexpected_eof }, struct { input_data: string, input_hdrs: {string: string}, want_map: SparseDatas, want_size: int64, want_name: string, want_err: Error } { input_data: pad_input("1\n2\n\n"), input_hdrs: { PAX_GNU_SPARSE_MAJOR: "1", PAX_GNU_SPARSE_MINOR: "0" }, want_err: err_header }, struct { input_data: string, input_hdrs: {string: string}, want_map: SparseDatas, want_size: int64, want_name: string, want_err: Error } { input_data: (zero_block[..] as string) + pad_input("0\n"), input_hdrs: { PAX_GNU_SPARSE_MAJOR: "1", PAX_GNU_SPARSE_MINOR: "0" }, want_err: err_header }, struct { input_data: string, input_hdrs: {string: string}, want_map: SparseDatas, want_size: int64, want_name: string, want_err: Error } { input_data: strings::repeat("0", BLOCK_SIZE) + pad_input("1\n5\n1\n"), input_hdrs: { PAX_GNU_SPARSE_MAJOR: "1", PAX_GNU_SPARSE_MINOR: "0" }, want_map: SparseDatas { SparseEntry { offset: 5, length: 1 } } }, struct { input_data: string, input_hdrs: {string: string}, want_map: SparseDatas, want_size: int64, want_name: string, want_err: Error } { input_data: pad_input(fmt::sprintf("%d\n", math::MAX_INT64 as int64)), input_hdrs: { PAX_GNU_SPARSE_MAJOR: "1", PAX_GNU_SPARSE_MINOR: "0" }, want_err: err_header }, struct { input_data: string, input_hdrs: {string: string}, want_map: SparseDatas, want_size: int64, want_name: string, want_err: Error } { input_data: pad_input(strings::repeat("0", 300) + "1\n" + strings::repeat("0", 1000) + "5\n" + strings::repeat("0", 800) + "2\n"), input_hdrs: { PAX_GNU_SPARSE_MAJOR: "1", PAX_GNU_SPARSE_MINOR: "0" }, want_map: SparseDatas { SparseEntry { offset: 5, length: 2 } } }, struct { input_data: string, input_hdrs: {string: string}, want_map: SparseDatas, want_size: int64, want_name: string, want_err: Error } { input_data: pad_input("2\n10737418240\n512\n21474836480\n512\n"), input_hdrs: { PAX_GNU_SPARSE_MAJOR: "1", PAX_GNU_SPARSE_MINOR: "0" }, want_map: SparseDatas { SparseEntry { offset: 10737418240, length: 512 }, SparseEntry { offset: 21474836480, length: 512 } } }, struct { input_data: string, input_hdrs: {string: string}, want_map: SparseDatas, want_size: int64, want_name: string, want_err: Error } { input_data: pad_input("100\n" + function() -> string {
        let mutable ss: [string] = nil
        {
            let mutable i = 0
            while i < 100 {
                ss = ss.appending(fmt::sprintf("%d\n%d\n", (i as int64) << 30, 512))
                i += 1
            }
        }
        return strings::join(ss, "")
    }()), input_hdrs: { PAX_GNU_SPARSE_MAJOR: "1", PAX_GNU_SPARSE_MINOR: "0" }, want_map: function() -> SparseDatas {
        let mutable spd: SparseDatas = nil
        {
            let mutable i = 0
            while i < 100 {
                spd = spd.appending(SparseEntry { offset: (i as int64) << 30, length: 512 })
                i += 1
            }
        }
        return spd
    }() }]
    for (i, v) in vectors {
        let mutable hdr = Header {}
        hdr.pax_records = v.input_hdrs
        let mutable r = strings::new_reader(v.input_data + "#")
        let mutable tr = Reader { curr: &RegFileReader { r: r, nb: r.len() as int64 } }
        let (got, err) = tr.read_gnu_sparse_pax_headers(&hdr)
        if not slices::equal(got, v.want_map) {
            t.errorf("test %d, readGNUSparsePAXHeaders(): got %v, want %v", i, got, v.want_map)
        }
        if err != v.want_err {
            t.errorf("test %d, readGNUSparsePAXHeaders() = %v, want %v", i, err, v.want_err)
        }
        if hdr.size != v.want_size {
            t.errorf("test %d, Header.Size = %d, want %d", i, hdr.size, v.want_size)
        }
        if hdr.name != v.want_name {
            t.errorf("test %d, Header.Name = %s, want %s", i, hdr.name, v.want_name)
        }
        if v.want_err == nil and r.len() == 0 {
            t.errorf("test %d, canary byte unexpectedly consumed", i)
        }
    }
}

// TestNonEmptyReader wraps an io.Reader and ensures that
// Read is never called with an empty buffer.
struct TestNonEmptyReader {
    export reader: io::Reader,
}

export function (r: TestNonEmptyReader).read(b: [byte]) -> (integer, Error) {
    if b.length() == 0 {
        return (0, errors::new("unexpected empty Read call"))
    }
    return r.reader.read(b)
}

export function test_file_reader(mutable t: &testing::T) {
    struct TestRead {
        cnt: integer,
        want_str: string,
        want_err: Error,
    }
    struct TestWriteTo {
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
        str: string,
        size: int64,
    }
    struct MakeSparse {
        make_reg: MakeReg,
        spd: SparseDatas,
        size: int64,
    }
    type FileMaker = any
    let vectors: [struct { maker: FileMaker, tests: [TestFnc] }] = [struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeReg { str: "", size: 0 }, tests: [
        TestRemaining { want_l_cnt: 0, want_p_cnt: 0 },
        TestRead { cnt: 0, want_str: "", want_err: io::eof },
        TestRead { cnt: 1, want_str: "", want_err: io::eof },
        TestWriteTo { ops: nil, want_cnt: 0, want_err: nil },
        TestRemaining { want_l_cnt: 0, want_p_cnt: 0 }
    ] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeReg { str: "", size: 1 }, tests: [TestRemaining { want_l_cnt: 1, want_p_cnt: 1 }, TestRead { cnt: 5, want_str: "", want_err: io::err_unexpected_eof }, TestWriteTo { ops: nil, want_cnt: 0, want_err: io::err_unexpected_eof }, TestRemaining { want_l_cnt: 1, want_p_cnt: 1 }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeReg { str: "hello", size: 5 }, tests: [TestRemaining { want_l_cnt: 5, want_p_cnt: 5 }, TestRead { cnt: 5, want_str: "hello", want_err: io::eof }, TestRemaining { want_l_cnt: 0, want_p_cnt: 0 }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeReg { str: "hello, world", size: 50 }, tests: [
        TestRemaining { want_l_cnt: 50, want_p_cnt: 50 },
        TestRead { cnt: 7, want_str: "hello, ", want_err: nil },
        TestRemaining { want_l_cnt: 43, want_p_cnt: 43 },
        TestRead { cnt: 5, want_str: "world", want_err: nil },
        TestRemaining { want_l_cnt: 38, want_p_cnt: 38 },
        TestWriteTo { ops: nil, want_cnt: 0, want_err: io::err_unexpected_eof },
        TestRead { cnt: 1, want_str: "", want_err: io::err_unexpected_eof },
        TestRemaining { want_l_cnt: 38, want_p_cnt: 38 }
    ] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeReg { str: "hello, world", size: 5 }, tests: [
        TestRemaining { want_l_cnt: 5, want_p_cnt: 5 },
        TestRead { cnt: 0, want_str: "", want_err: nil },
        TestRead { cnt: 4, want_str: "hell", want_err: nil },
        TestRemaining { want_l_cnt: 1, want_p_cnt: 1 },
        TestWriteTo { ops: FileOps { "o" }, want_cnt: 1, want_err: nil },
        TestRemaining { want_l_cnt: 0, want_p_cnt: 0 },
        TestWriteTo { ops: nil, want_cnt: 0, want_err: nil },
        TestRead { cnt: 0, want_str: "", want_err: io::eof }
    ] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { str: "abcde", size: 5 }, spd: SparseDatas { SparseEntry { offset: 0, length: 2 }, SparseEntry { offset: 5, length: 3 } }, size: 8 }, tests: [TestRemaining { want_l_cnt: 8, want_p_cnt: 5 }, TestRead { cnt: 3, want_str: "ab\x00", want_err: nil }, TestRead { cnt: 10, want_str: "\x00\x00cde", want_err: io::eof }, TestRemaining { want_l_cnt: 0, want_p_cnt: 0 }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { str: "abcde", size: 5 }, spd: SparseDatas { SparseEntry { offset: 0, length: 2 }, SparseEntry { offset: 5, length: 3 } }, size: 8 }, tests: [TestRemaining { want_l_cnt: 8, want_p_cnt: 5 }, TestWriteTo { ops: FileOps { "ab", 3 as int64, "cde" }, want_cnt: 8, want_err: nil }, TestRemaining { want_l_cnt: 0, want_p_cnt: 0 }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { str: "abcde", size: 5 }, spd: SparseDatas { SparseEntry { offset: 0, length: 2 }, SparseEntry { offset: 5, length: 3 } }, size: 10 }, tests: [TestRemaining { want_l_cnt: 10, want_p_cnt: 5 }, TestRead { cnt: 100, want_str: "ab\x00\x00\x00cde\x00\x00", want_err: io::eof }, TestRemaining { want_l_cnt: 0, want_p_cnt: 0 }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { str: "abc", size: 5 }, spd: SparseDatas { SparseEntry { offset: 0, length: 2 }, SparseEntry { offset: 5, length: 3 } }, size: 10 }, tests: [TestRemaining { want_l_cnt: 10, want_p_cnt: 5 }, TestRead { cnt: 100, want_str: "ab\x00\x00\x00c", want_err: io::err_unexpected_eof }, TestRemaining { want_l_cnt: 4, want_p_cnt: 2 }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { str: "abcde", size: 5 }, spd: SparseDatas { SparseEntry { offset: 1, length: 3 }, SparseEntry { offset: 6, length: 2 } }, size: 8 }, tests: [TestRemaining { want_l_cnt: 8, want_p_cnt: 5 }, TestRead { cnt: 8, want_str: "\x00abc\x00\x00de", want_err: io::eof }, TestRemaining { want_l_cnt: 0, want_p_cnt: 0 }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { str: "abcde", size: 5 }, spd: SparseDatas { SparseEntry { offset: 1, length: 3 }, SparseEntry { offset: 6, length: 0 }, SparseEntry { offset: 6, length: 0 }, SparseEntry { offset: 6, length: 2 } }, size: 8 }, tests: [TestRemaining { want_l_cnt: 8, want_p_cnt: 5 }, TestRead { cnt: 8, want_str: "\x00abc\x00\x00de", want_err: io::eof }, TestRemaining { want_l_cnt: 0, want_p_cnt: 0 }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { str: "abcde", size: 5 }, spd: SparseDatas { SparseEntry { offset: 1, length: 3 }, SparseEntry { offset: 6, length: 0 }, SparseEntry { offset: 6, length: 0 }, SparseEntry { offset: 6, length: 2 } }, size: 8 }, tests: [TestRemaining { want_l_cnt: 8, want_p_cnt: 5 }, TestWriteTo { ops: FileOps { 1 as int64, "abc", 2 as int64, "de" }, want_cnt: 8, want_err: nil }, TestRemaining { want_l_cnt: 0, want_p_cnt: 0 }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { str: "abcde", size: 5 }, spd: SparseDatas { SparseEntry { offset: 1, length: 3 }, SparseEntry { offset: 6, length: 2 } }, size: 10 }, tests: [TestRead { cnt: 100, want_str: "\x00abc\x00\x00de\x00\x00", want_err: io::eof }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { str: "abcde", size: 5 }, spd: SparseDatas { SparseEntry { offset: 1, length: 3 }, SparseEntry { offset: 6, length: 2 } }, size: 10 }, tests: [TestWriteTo { ops: FileOps { 1 as int64, "abc", 2 as int64, "de", 1 as int64, "\x00" }, want_cnt: 10, want_err: nil }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { str: "abcde", size: 5 }, spd: SparseDatas { SparseEntry { offset: 1, length: 3 }, SparseEntry { offset: 6, length: 2 }, SparseEntry { offset: 8, length: 0 }, SparseEntry { offset: 8, length: 0 }, SparseEntry { offset: 8, length: 0 }, SparseEntry { offset: 8, length: 0 } }, size: 10 }, tests: [TestRead { cnt: 100, want_str: "\x00abc\x00\x00de\x00\x00", want_err: io::eof }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { str: "", size: 0 }, spd: SparseDatas::with_length(0), size: 2 }, tests: [TestRead { cnt: 100, want_str: "\x00\x00", want_err: io::eof }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { str: "", size: 8 }, spd: SparseDatas { SparseEntry { offset: 1, length: 3 }, SparseEntry { offset: 6, length: 5 } }, size: 15 }, tests: [TestRead { cnt: 100, want_str: "\x00", want_err: io::err_unexpected_eof }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { str: "ab", size: 2 }, spd: SparseDatas { SparseEntry { offset: 1, length: 3 }, SparseEntry { offset: 6, length: 5 } }, size: 15 }, tests: [TestRead { cnt: 100, want_str: "\x00ab", want_err: err_miss_data }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { str: "ab", size: 8 }, spd: SparseDatas { SparseEntry { offset: 1, length: 3 }, SparseEntry { offset: 6, length: 5 } }, size: 15 }, tests: [TestRead { cnt: 100, want_str: "\x00ab", want_err: io::err_unexpected_eof }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { str: "abc", size: 3 }, spd: SparseDatas { SparseEntry { offset: 1, length: 3 }, SparseEntry { offset: 6, length: 5 } }, size: 15 }, tests: [TestRead { cnt: 100, want_str: "\x00abc\x00\x00", want_err: err_miss_data }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { str: "abc", size: 8 }, spd: SparseDatas { SparseEntry { offset: 1, length: 3 }, SparseEntry { offset: 6, length: 5 } }, size: 15 }, tests: [TestRead { cnt: 100, want_str: "\x00abc\x00\x00", want_err: io::err_unexpected_eof }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { str: "abcde", size: 5 }, spd: SparseDatas { SparseEntry { offset: 1, length: 3 }, SparseEntry { offset: 6, length: 5 } }, size: 15 }, tests: [TestRead { cnt: 100, want_str: "\x00abc\x00\x00de", want_err: err_miss_data }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { str: "abcde", size: 5 }, spd: SparseDatas { SparseEntry { offset: 1, length: 3 }, SparseEntry { offset: 6, length: 5 } }, size: 15 }, tests: [TestWriteTo { ops: FileOps { 1 as int64, "abc", 2 as int64, "de" }, want_cnt: 8, want_err: err_miss_data }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { str: "abcde", size: 8 }, spd: SparseDatas { SparseEntry { offset: 1, length: 3 }, SparseEntry { offset: 6, length: 5 } }, size: 15 }, tests: [TestRead { cnt: 100, want_str: "\x00abc\x00\x00de", want_err: io::err_unexpected_eof }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { str: "abcdefghEXTRA", size: 13 }, spd: SparseDatas { SparseEntry { offset: 1, length: 3 }, SparseEntry { offset: 6, length: 5 } }, size: 15 }, tests: [TestRemaining { want_l_cnt: 15, want_p_cnt: 13 }, TestRead { cnt: 100, want_str: "\x00abc\x00\x00defgh\x00\x00\x00\x00", want_err: err_unref_data }, TestWriteTo { ops: nil, want_cnt: 0, want_err: err_unref_data }, TestRemaining { want_l_cnt: 0, want_p_cnt: 5 }] }, struct { maker: FileMaker, tests: [TestFnc] } { maker: MakeSparse { make_reg: MakeReg { str: "abcdefghEXTRA", size: 13 }, spd: SparseDatas { SparseEntry { offset: 1, length: 3 }, SparseEntry { offset: 6, length: 5 } }, size: 15 }, tests: [TestRemaining { want_l_cnt: 15, want_p_cnt: 13 }, TestWriteTo { ops: FileOps { 1 as int64, "abc", 2 as int64, "defgh", 4 as int64 }, want_cnt: 15, want_err: err_unref_data }, TestRead { cnt: 100, want_str: "", want_err: err_unref_data }, TestRemaining { want_l_cnt: 0, want_p_cnt: 5 }] }]
    for (i, v) in vectors {
        let mutable fr: FileReader = nil
        {
            let maker = v.maker
            when maker is {
                MakeReg as maker => {
                    let r = TestNonEmptyReader { reader: strings::new_reader(maker.str) }
                    fr = &RegFileReader { r: r, nb: maker.size }
                }
                MakeSparse as maker => {
                    if not validate_sparse_entries(maker.spd, maker.size) {
                        t.fatalf("invalid sparse map: %v", maker.spd)
                    }
                    let sph = invert_sparse_entries(maker.spd, maker.size)
                    let r = TestNonEmptyReader { reader: strings::new_reader(maker.make_reg.str) }
                    fr = &RegFileReader { r: r, nb: maker.make_reg.size }
                    fr = &SparseFileReader { fr: fr, sp: sph, pos: 0 }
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
                    TestRead as tf => {
                        let b = ([byte])::with_length(tf.cnt)
                        let (n, err) = fr.read(b)
                        {
                            let got = b[..<n] as string
                            if got != tf.want_str or err != tf.want_err {
                                t.errorf("test %d.%d, Read(%d):\ngot  (%q, %v)\nwant (%q, %v)", i, j, tf.cnt, got, err, tf.want_str, tf.want_err)
                            }
                        }
                    }
                    TestWriteTo as tf => {
                        let f = &TestFile { ops: tf.ops }
                        let (got, err) = fr.write_to(f)
                        {
                            let (_, ok) = try_as<TestError>(err)
                            if ok {
                                t.errorf("test %d.%d, WriteTo(): %v", i, j, err)
                            } else if got != tf.want_cnt or err != tf.want_err {
                                t.errorf("test %d.%d, WriteTo() = (%d, %v), want (%d, %v)", i, j, got, err, tf.want_cnt, tf.want_err)
                            }
                        }
                        if f.ops.length() > 0 {
                            t.errorf("test %d.%d, expected %d more operations", i, j, f.ops.length())
                        }
                    }
                    TestRemaining as tf => {
                        {
                            let got = fr.logical_remaining()
                            if got != tf.want_l_cnt {
                                t.errorf("test %d.%d, logicalRemaining() = %d, want %d", i, j, got, tf.want_l_cnt)
                            }
                        }
                        {
                            let got = fr.physical_remaining()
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
    }
}

export function test_insecure_paths(mutable t: &testing::T) {
    t.setenv("GODEBUG", "tarinsecurepath=0")
    for path in (([string]) { "../foo", "/foo", "a/b/../../../c" }) {
        let mutable buf = bytes::Buffer {}
        let mutable tw = new_writer(&buf)
        tw.write_header(&Header { name: path })
        const SECURE_PATH = "secure"
        tw.write_header(&Header { name: SECURE_PATH })
        tw.close()
        let mutable tr = new_reader(&buf)
        let (mutable h, mutable err) = tr.next()
        if err != err_insecure_path {
            t.errorf("tr.Next for file %q: got err %v, want ErrInsecurePath", path, err)
            continue
        }
        if h.name != path {
            t.errorf("tr.Next for file %q: got name %q, want %q", path, h.name, path)
        }
        (h, err) = tr.next()
        if err != nil {
            t.errorf("tr.Next for file %q: got err %v, want nil", SECURE_PATH, err)
        }
        if h.name != SECURE_PATH {
            t.errorf("tr.Next for file %q: got name %q, want %q", SECURE_PATH, h.name, SECURE_PATH)
        }
    }
}

export function test_disable_insecure_path_check(mutable t: &testing::T) {
    t.setenv("GODEBUG", "tarinsecurepath=1")
    let mutable buf = bytes::Buffer {}
    let mutable tw = new_writer(&buf)
    const NAME = "/foo"
    tw.write_header(&Header { name: NAME })
    tw.close()
    let mutable tr = new_reader(&buf)
    let (h, err) = tr.next()
    if err != nil {
        t.fatalf("tr.Next with tarinsecurepath=1: got err %v, want nil", err)
    }
    if h.name != NAME {
        t.fatalf("tr.Next with tarinsecurepath=1: got name %q, want %q", h.name, NAME)
    }
}
