// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/zlib/reader_test.go
module zlib

import bytes
import io
import testing

struct ZlibTest {
    desc: string,
    raw: string,
    compressed: [byte],
    dict: [byte],
    err: Error,
}

let zlib_tests: [ZlibTest] = [ZlibTest { desc: "truncated empty", raw: "", compressed: [], dict: nil, err: io::err_unexpected_eof }, ZlibTest { desc: "truncated dict", raw: "", compressed: [0x78, 0xbb], dict: [0x00], err: io::err_unexpected_eof }, ZlibTest {
    desc: "truncated checksum",
    raw: "",
    compressed: [
        0x78, 0xbb, 0x00, 0x01, 0x00, 0x01, 0xca, 0x48, 0xcd, 0xc9, 0xc9, 0xd7, 0x51, 0x28, 0xcf,
        0x2f, 0xca, 0x49, 0x01, 0x04, 0x00, 0x00, 0xff, 0xff
    ],
    dict: [0x00],
    err: io::err_unexpected_eof,
}, ZlibTest { desc: "empty", raw: "", compressed: [0x78, 0x9c, 0x03, 0x00, 0x00, 0x00, 0x00, 0x01], dict: nil, err: nil }, ZlibTest {
    desc: "goodbye",
    raw: "goodbye, world",
    compressed: [
        0x78, 0x9c, 0x4b, 0xcf, 0xcf, 0x4f, 0x49, 0xaa, 0x4c, 0xd5, 0x51, 0x28, 0xcf, 0x2f, 0xca,
        0x49, 0x01, 0x00, 0x28, 0xa5, 0x05, 0x5e
    ],
    dict: nil,
    err: nil,
}, ZlibTest {
    desc: "bad header (CINFO)",
    raw: "",
    compressed: [0x88, 0x98, 0x03, 0x00, 0x00, 0x00, 0x00, 0x01],
    dict: nil,
    err: err_header,
}, ZlibTest {
    desc: "bad header (FCHECK)",
    raw: "",
    compressed: [0x78, 0x9f, 0x03, 0x00, 0x00, 0x00, 0x00, 0x01],
    dict: nil,
    err: err_header,
}, ZlibTest {
    desc: "bad checksum",
    raw: "",
    compressed: [0x78, 0x9c, 0x03, 0x00, 0x00, 0x00, 0x00, 0xff],
    dict: nil,
    err: err_checksum,
}, ZlibTest {
    desc: "not enough data",
    raw: "",
    compressed: [0x78, 0x9c, 0x03, 0x00, 0x00, 0x00],
    dict: nil,
    err: io::err_unexpected_eof,
}, ZlibTest {
    desc: "excess data is silently ignored",
    raw: "",
    compressed: [0x78, 0x9c, 0x03, 0x00, 0x00, 0x00, 0x00, 0x01, 0x78, 0x9c, 0xff],
    dict: nil,
    err: nil,
}, ZlibTest {
    desc: "dictionary",
    raw: "Hello, World!\n",
    compressed: [
        0x78, 0xbb, 0x1c, 0x32, 0x04, 0x27, 0xf3, 0x00, 0xb1, 0x75, 0x20, 0x1c, 0x45, 0x2e, 0x00,
        0x24, 0x12, 0x04, 0x74
    ],
    dict: [0x48, 0x65, 0x6c, 0x6c, 0x6f, 0x20, 0x57, 0x6f, 0x72, 0x6c, 0x64, 0x0a],
    err: nil,
}, ZlibTest {
    desc: "wrong dictionary",
    raw: "",
    compressed: [
        0x78, 0xbb, 0x1c, 0x32, 0x04, 0x27, 0xf3, 0x00, 0xb1, 0x75, 0x20, 0x1c, 0x45, 0x2e, 0x00,
        0x24, 0x12, 0x04, 0x74
    ],
    dict: [0x48, 0x65, 0x6c, 0x6c],
    err: err_dictionary,
}, ZlibTest {
    desc: "truncated zlib stream amid raw-block",
    raw: "hello",
    compressed: [0x78, 0x9c, 0x00, 0x0c, 0x00, 0xf3, 0xff, 0x68, 0x65, 0x6c, 0x6c, 0x6f],
    dict: nil,
    err: io::err_unexpected_eof,
}, ZlibTest {
    desc: "truncated zlib stream amid fixed-block",
    raw: "He",
    compressed: [0x78, 0x9c, 0xf2, 0x48, 0xcd],
    dict: nil,
    err: io::err_unexpected_eof,
}]

export function test_decompressor(mutable t: &testing::T) {
    let mutable b = &bytes::Buffer {}
    for tt in zlib_tests {
        let in = bytes::new_reader(tt.compressed)
        let (zr, mutable err) = new_reader_dict(in, tt.dict)
        if err != nil {
            if err != tt.err {
                t.common.errorf("%s: NewReader: %s", tt.desc, err)
            }
            continue
        }
        defer zr.close()
        b.reset()
        let mutable n: int64 = 0
        (n, err) = io::copy(b, zr)
        if err != nil {
            if err != tt.err {
                t.common.errorf("%s: io.Copy: %v want %v", tt.desc, err, tt.err)
            }
            continue
        }
        let s = b.string()
        if s != tt.raw {
            t.common.errorf("%s: got %d-byte %q want %d-byte %q", tt.desc, n, s, tt.raw.length(), tt.raw)
        }
        {
            let (n, err) = zr.read([0])
            if n != 0 or err != io::eof {
                t.common.errorf("%s: Read() = (%d, %v), want (0, io.EOF)", tt.desc, n, err)
            }
        }
        {
            let err = zr.close()
            if err != nil {
                t.common.errorf("%s: Close() = %v, want nil", tt.desc, err)
            }
        }
    }
}
