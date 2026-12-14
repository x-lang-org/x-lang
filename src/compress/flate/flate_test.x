// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This test tests some internals of the flate package.
// The tests in package compress/gzip serve as the
// end-to-end test of the decompressor.

// Translated from go1.27.5 src/compress/flate/flate_test.go
module flate

import bytes
import encoding.hex
import io
import strings
import testing

// The following test should not panic.
export function test_issue5915(mutable t: &testing::T) {
    let bits = [
        4, 0, 0, 6, 4, 3, 2, 3, 3, 4, 4, 5, 0, 0, 0, 0, 5, 5, 6, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 11,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 7, 8, 6, 0, 11, 0, 8, 0, 6,
        6, 10, 8
    ]
    let mutable h = HuffmanDecoder {}
    if h.init(bits) {
        t.common.fatalf("Given sequence of bits is bad, and should not succeed.")
    }
}

// The following test should not panic.
export function test_issue5962(mutable t: &testing::T) {
    let bits = [4, 0, 0, 6, 4, 3, 2, 3, 3, 4, 4, 5, 0, 0, 0, 0, 5, 5, 6, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 11]
    let mutable h = HuffmanDecoder {}
    if h.init(bits) {
        t.common.fatalf("Given sequence of bits is bad, and should not succeed.")
    }
}

// The following test should not panic.
export function test_issue6255(mutable t: &testing::T) {
    let bits1 = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 11]
    let bits2 = [11, 13]
    let mutable h = HuffmanDecoder {}
    if not h.init(bits1) {
        t.common.fatalf("Given sequence of bits is good and should succeed.")
    }
    if h.init(bits2) {
        t.common.fatalf("Given sequence of bits is bad and should not succeed.")
    }
}

export function test_invalid_encoding(mutable t: &testing::T) {
    let mutable h = HuffmanDecoder {}
    if not h.init([1]) {
        t.common.fatal("Failed to initialize Huffman decoder")
    }
    let mutable f = Decompressor {}
    f.r = bytes::new_reader([0xff])
    let (_, err) = f.huff_sym(&h)
    if err == nil {
        t.common.fatal("Should have rejected invalid bit sequence")
    }
}

export function test_invalid_bits(mutable t: &testing::T) {
    let oversubscribed = [1, 2, 3, 4, 4, 5]
    let incomplete = [1, 2, 4, 4]
    let mutable h = HuffmanDecoder {}
    if h.init(oversubscribed) {
        t.common.fatal("Should reject oversubscribed bit-length set")
    }
    if h.init(incomplete) {
        t.common.fatal("Should reject incomplete bit-length set")
    }
}

export function test_streams(mutable t: &testing::T) {
    let test_cases: [struct { desc: string, stream: string, want: string }] = [
        struct { desc: string, stream: string, want: string } { desc: "degenerate HCLenTree", stream: "05e0010000000000100000000000000000000000000000000000000000000000" + "00000000000000000004", want: "fail" },
        struct { desc: string, stream: string, want: string } { desc: "complete HCLenTree, empty HLitTree, empty HDistTree", stream: "05e0010400000000000000000000000000000000000000000000000000000000" + "00000000000000000010", want: "fail" },
        struct { desc: string, stream: string, want: string } { desc: "empty HCLenTree", stream: "05e0010000000000000000000000000000000000000000000000000000000000" + "00000000000000000010", want: "fail" },
        struct { desc: string, stream: string, want: string } { desc: "complete HCLenTree, complete HLitTree, empty HDistTree, use missing HDist symbol", stream: "000100feff000de0010400000000100000000000000000000000000000000000" + "0000000000000000000000000000002c", want: "fail" },
        struct { desc: string, stream: string, want: string } { desc: "complete HCLenTree, complete HLitTree, degenerate HDistTree, use missing HDist symbol", stream: "000100feff000de0010000000000000000000000000000000000000000000000" + "00000000000000000610000000004070", want: "fail" },
        struct { desc: string, stream: string, want: string } { desc: "complete HCLenTree, empty HLitTree, empty HDistTree", stream: "05e0010400000000100400000000000000000000000000000000000000000000" + "0000000000000000000000000008", want: "fail" },
        struct { desc: string, stream: string, want: string } { desc: "complete HCLenTree, empty HLitTree, degenerate HDistTree", stream: "05e0010400000000100400000000000000000000000000000000000000000000" + "0000000000000000000800000008", want: "fail" },
        struct { desc: string, stream: string, want: string } { desc: "complete HCLenTree, degenerate HLitTree, degenerate HDistTree, use missing HLit symbol", stream: "05e0010400000000100000000000000000000000000000000000000000000000" + "0000000000000000001c", want: "fail" },
        struct { desc: string, stream: string, want: string } { desc: "complete HCLenTree, complete HLitTree, too large HDistTree", stream: "edff870500000000200400000000000000000000000000000000000000000000" + "000000000000000000080000000000000004", want: "fail" },
        struct { desc: string, stream: string, want: string } { desc: "complete HCLenTree, complete HLitTree, empty HDistTree, excessive repeater code", stream: "edfd870500000000200400000000000000000000000000000000000000000000" + "000000000000000000e8b100", want: "fail" },
        struct { desc: string, stream: string, want: string } { desc: "complete HCLenTree, complete HLitTree, empty HDistTree of normal length 30", stream: "05fd01240000000000f8ffffffffffffffffffffffffffffffffffffffffffff" + "ffffffffffffffffff07000000fe01", want: "" },
        struct { desc: string, stream: string, want: string } { desc: "complete HCLenTree, complete HLitTree, empty HDistTree of excessive length 31", stream: "05fe01240000000000f8ffffffffffffffffffffffffffffffffffffffffffff" + "ffffffffffffffffff07000000fc03", want: "fail" },
        struct { desc: string, stream: string, want: string } { desc: "complete HCLenTree, over-subscribed HLitTree, empty HDistTree", stream: "05e001240000000000fcffffffffffffffffffffffffffffffffffffffffffff" + "ffffffffffffffffff07f00f", want: "fail" },
        struct { desc: string, stream: string, want: string } { desc: "complete HCLenTree, under-subscribed HLitTree, empty HDistTree", stream: "05e001240000000000fcffffffffffffffffffffffffffffffffffffffffffff" + "fffffffffcffffffff07f00f", want: "fail" },
        struct { desc: string, stream: string, want: string } { desc: "complete HCLenTree, complete HLitTree with single code, empty HDistTree", stream: "05e001240000000000f8ffffffffffffffffffffffffffffffffffffffffffff" + "ffffffffffffffffff07f00f", want: "01" },
        struct { desc: string, stream: string, want: string } { desc: "complete HCLenTree, complete HLitTree with multiple codes, empty HDistTree", stream: "05e301240000000000f8ffffffffffffffffffffffffffffffffffffffffffff" + "ffffffffffffffffff07807f", want: "01" },
        struct { desc: string, stream: string, want: string } { desc: "complete HCLenTree, complete HLitTree, degenerate HDistTree, use valid HDist symbol", stream: "000100feff000de0010400000000100000000000000000000000000000000000" + "0000000000000000000000000000003c", want: "00000000" },
        struct { desc: string, stream: string, want: string } { desc: "complete HCLenTree, degenerate HLitTree, degenerate HDistTree", stream: "05e0010400000000100000000000000000000000000000000000000000000000" + "0000000000000000000c", want: "" },
        struct { desc: string, stream: string, want: string } { desc: "complete HCLenTree, degenerate HLitTree, empty HDistTree", stream: "05e0010400000000100000000000000000000000000000000000000000000000" + "00000000000000000004", want: "" },
        struct { desc: string, stream: string, want: string } { desc: "complete HCLenTree, complete HLitTree, empty HDistTree, spanning repeater code", stream: "edfd870500000000200400000000000000000000000000000000000000000000" + "000000000000000000e8b000", want: "" },
        struct { desc: string, stream: string, want: string } { desc: "complete HCLenTree with length codes, complete HLitTree, empty HDistTree", stream: "ede0010400000000100000000000000000000000000000000000000000000000" + "0000000000000000000400004000", want: "" },
        struct { desc: string, stream: string, want: string } { desc: "complete HCLenTree, complete HLitTree, degenerate HDistTree, use valid HLit symbol 284 with count 31", stream: "000100feff00ede0010400000000100000000000000000000000000000000000" + "000000000000000000000000000000040000407f00", want: "0000000000000000000000000000000000000000000000000000000000000000" + "0000000000000000000000000000000000000000000000000000000000000000" + "0000000000000000000000000000000000000000000000000000000000000000" + "0000000000000000000000000000000000000000000000000000000000000000" + "0000000000000000000000000000000000000000000000000000000000000000" + "0000000000000000000000000000000000000000000000000000000000000000" + "0000000000000000000000000000000000000000000000000000000000000000" + "0000000000000000000000000000000000000000000000000000000000000000" + "000000" },
        struct { desc: string, stream: string, want: string } { desc: "complete HCLenTree, complete HLitTree, degenerate HDistTree, use valid HLit and HDist symbols", stream: "0cc2010d00000082b0ac4aff0eb07d27060000ffff", want: "616263616263" },
        struct { desc: string, stream: string, want: string } { desc: "fixed block, use reserved symbol 287", stream: "33180700", want: "fail" },
        struct { desc: string, stream: string, want: string } { desc: "raw block", stream: "010100feff11", want: "11" },
        struct { desc: string, stream: string, want: string } { desc: "issue 10426 - over-subscribed HCLenTree causes a hang", stream: "344c4a4e494d4b070000ff2e2eff2e2e2e2e2eff", want: "fail" },
        struct { desc: string, stream: string, want: string } { desc: "issue 11030 - empty HDistTree unexpectedly leads to error", stream: "05c0070600000080400fff37a0ca", want: "" },
        struct { desc: string, stream: string, want: string } { desc: "issue 11033 - empty HDistTree unexpectedly leads to error", stream: "050fb109c020cca5d017dcbca044881ee1034ec149c8980bbc413c2ab35be9dc" + "b1473449922449922411202306ee97b0383a521b4ffdcf3217f9f7d3adb701", want: "3130303634342068652e706870005d05355f7ed957ff084a90925d19e3ebc6d0" + "c6d7" }
    ]
    for (i, tc) in test_cases {
        let (mutable data, mutable err) = hex::decode_string(tc.stream)
        if err != nil {
            t.common.fatal(err)
        }
        (data, err) = io::read_all(new_reader(bytes::new_reader(data)))
        if tc.want == "fail" {
            if err == nil {
                t.common.errorf("#%d (%s): got nil error, want non-nil", i, tc.desc)
            }
        } else {
            if err != nil {
                t.common.errorf("#%d (%s): %v", i, tc.desc, err)
                continue
            }
            {
                let got = hex::encode_to_string(data)
                if got != tc.want {
                    t.common.errorf("#%d (%s):\ngot  %q\nwant %q", i, tc.desc, got, tc.want)
                }
            }
        }
    }
}

export function test_truncated_streams(mutable t: &testing::T) {
    const DATA = "\x00\f\x00\xf3\xffhello, world\x01\x00\x00\xff\xff"
    {
        let mutable i = 0
        while i < DATA.length() - 1 {
            let r = new_reader(strings::new_reader(DATA[..<i]))
            let (_, err) = io::copy(io::discard, r)
            if err != io::err_unexpected_eof {
                t.common.errorf("io.Copy(%d) on truncated stream: got %v, want %v", i, err, io::err_unexpected_eof)
            }
            i += 1
        }
    }
}

// Verify that flate.Reader.Read returns (n, io.EOF) instead
// of (n, nil) + (0, io.EOF) when possible.
// This helps net/http.Transport reuse HTTP/1 connections more
// aggressively.
// See https://github.com/google/go-github/pull/317 for background.
export function test_reader_early_eof(mutable t: &testing::T) {
    t.parallel()
    let test_sizes = [
        1, 2, 3, 4, 5, 6, 7, 8, 100, 1000, 10000, 100000, 128, 1024, 16384, 131072,
        WINDOW_SIZE * 1, WINDOW_SIZE * 2, WINDOW_SIZE * 3
    ]
    let mutable max_size: integer = 0
    for n in test_sizes {
        if max_size < n {
            max_size = n
        }
    }
    let read_buf = ([byte])::with_length(40)
    let mutable data = ([byte])::with_length(max_size)
    for i in 0..<data.length() {
        data[i] = i as byte
    }
    for sz in test_sizes {
        if testing::short() and sz > WINDOW_SIZE {
            continue
        }
        for flush in [true, false] {
            let mutable early_eof = true
            let mutable buf = bytes::Buffer {}
            let (mutable w, _) = new_writer(&buf, 5)
            w.write(data[..<sz])
            if flush {
                w.flush()
                early_eof = false
            }
            w.close()
            let r = new_reader(&buf)
            loop {
                let (n, err) = r.read(read_buf)
                if err == io::eof {
                    if (assert_as<&Decompressor>(r)).dict.avail_write() == WINDOW_SIZE {
                        early_eof = false
                    }
                    if n == 0 and early_eof {
                        t.common.errorf("On size:%d flush:%v, Read() = (0, io.EOF), want (n, io.EOF)", sz, flush)
                    }
                    if n != 0 and not early_eof {
                        t.common.errorf("On size:%d flush:%v, Read() = (%d, io.EOF), want (0, io.EOF)", sz, flush, n)
                    }
                    break
                }
                if err != nil {
                    t.common.fatal(err)
                }
            }
        }
    }
}
