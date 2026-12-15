// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/encoding/hex/hex_test.x
module hex

import bytes
import fmt
import io
import strings
import testing

struct EncDecTest {
    enc: string,
    dec: [byte],
}

let enc_dec_tests: [EncDecTest] = [
    EncDecTest { enc: "", dec: ([byte])::with_length(0) },
    EncDecTest { enc: "0001020304050607", dec: [0, 1, 2, 3, 4, 5, 6, 7] },
    EncDecTest { enc: "08090a0b0c0d0e0f", dec: [8, 9, 10, 11, 12, 13, 14, 15] },
    EncDecTest { enc: "f0f1f2f3f4f5f6f7", dec: [0xf0, 0xf1, 0xf2, 0xf3, 0xf4, 0xf5, 0xf6, 0xf7] },
    EncDecTest { enc: "f8f9fafbfcfdfeff", dec: [0xf8, 0xf9, 0xfa, 0xfb, 0xfc, 0xfd, 0xfe, 0xff] },
    EncDecTest { enc: "67", dec: ['g'] }, EncDecTest { enc: "e3a1", dec: [0xe3, 0xa1] }
]

export function test_encode(mutable t: &testing::T) {
    for (i, test) in enc_dec_tests {
        let mutable dst = ([byte])::with_length(encoded_len(test.dec.length()))
        let n = encode(dst, test.dec)
        if n != dst.length() {
            t.errorf("#%d: bad return value: got: %d want: %d", i, n, dst.length())
        }
        if dst as string != test.enc {
            t.errorf("#%d: got: %#v want: %#v", i, dst, test.enc)
        }
        dst = "lead" as [byte]
        dst = append_encode(dst, test.dec)
        if dst as string != "lead" + test.enc {
            t.errorf("#%d: got: %#v want: %#v", i, dst, "lead" + test.enc)
        }
    }
}

export function test_decode(mutable t: &testing::T) {
    let dec_tests = enc_dec_tests.appending(EncDecTest { enc: "F8F9FAFBFCFDFEFF", dec: [0xf8, 0xf9, 0xfa, 0xfb, 0xfc, 0xfd, 0xfe, 0xff] })
    for (i, test) in dec_tests {
        let mutable dst = ([byte])::with_length(decoded_len(test.enc.length()))
        let (n, mutable err) = decode(dst, test.enc as [byte])
        if err != nil {
            t.errorf("#%d: bad return value: got:%d want:%d", i, n, dst.length())
        } else if not bytes::equal(dst, test.dec) {
            t.errorf("#%d: got: %#v want: %#v", i, dst, test.dec)
        }
        dst = "lead" as [byte]
        (dst, err) = append_decode(dst, test.enc as [byte])
        if err != nil {
            t.errorf("#%d: AppendDecode error: %v", i, err)
        } else if dst as string != "lead" + (test.dec as string) {
            t.errorf("#%d: got: %#v want: %#v", i, dst, "lead" + (test.dec as string))
        }
    }
}

export function test_encode_to_string(mutable t: &testing::T) {
    for (i, test) in enc_dec_tests {
        let s = encode_to_string(test.dec)
        if s != test.enc {
            t.errorf("#%d got:%s want:%s", i, s, test.enc)
        }
    }
}

export function test_decode_string(mutable t: &testing::T) {
    for (i, test) in enc_dec_tests {
        let (dst, err) = decode_string(test.enc)
        if err != nil {
            t.errorf("#%d: unexpected err value: %s", i, err)
            continue
        }
        if not bytes::equal(dst, test.dec) {
            t.errorf("#%d: got: %#v want: #%v", i, dst, test.dec)
        }
    }
}

let err_tests: [struct { in: string, out: string, err: Error }] = [
    struct { in: string, out: string, err: Error } { in: "", out: "", err: nil },
    struct { in: string, out: string, err: Error } { in: "0", out: "", err: err_length },
    struct { in: string, out: string, err: Error } { in: "zd4aa", out: "", err: 'z' as InvalidByteError },
    struct { in: string, out: string, err: Error } { in: "d4aaz", out: "\xd4\xaa", err: 'z' as InvalidByteError },
    struct { in: string, out: string, err: Error } { in: "30313", out: "01", err: err_length },
    struct { in: string, out: string, err: Error } { in: "0g", out: "", err: 'g' as InvalidByteError },
    struct { in: string, out: string, err: Error } { in: "00gg", out: "\x00", err: 'g' as InvalidByteError },
    struct { in: string, out: string, err: Error } { in: "0\x01", out: "", err: '\x01' as InvalidByteError },
    struct { in: string, out: string, err: Error } { in: "ffeed", out: "\xff\xee", err: err_length }
]

export function test_decode_err(mutable t: &testing::T) {
    for tt in err_tests {
        let out = ([byte])::with_length(tt.in.length() + 10)
        let (n, err) = decode(out, tt.in as [byte])
        if out[..<n] as string != tt.out or err != tt.err {
            t.errorf("Decode(%q) = %q, %v, want %q, %v", tt.in, out[..<n] as string, err, tt.out, tt.err)
        }
    }
}

export function test_decode_string_err(mutable t: &testing::T) {
    for tt in err_tests {
        let (out, err) = decode_string(tt.in)
        if out as string != tt.out or err != tt.err {
            t.errorf("DecodeString(%q) = %q, %v, want %q, %v", tt.in, out, err, tt.out, tt.err)
        }
    }
}

export function test_encoder_decoder(mutable t: &testing::T) {
    for multiplier in (([integer]) { 1, 128, 192 }) {
        for test in enc_dec_tests {
            let input = bytes::repeat(test.dec, multiplier)
            let output = strings::repeat(test.enc, multiplier)
            let mutable buf = bytes::Buffer {}
            let enc = new_encoder(&buf)
            let r = Anon_hex_test_0 { reader: bytes::new_reader(input) }
            {
                let (n, err) = io::copy_buffer(enc, r, ([byte])::with_length(7))
                if n != input.length() as int64 or err != nil {
                    t.errorf("encoder.Write(%q*%d) = (%d, %v), want (%d, nil)", test.dec, multiplier, n, err, input.length())
                    continue
                }
            }
            {
                let enc_dst = buf.string()
                if enc_dst != output {
                    t.errorf("buf(%q*%d) = %v, want %v", test.dec, multiplier, enc_dst, output)
                    continue
                }
            }
            let dec = new_decoder(&buf)
            let mutable dec_buf = bytes::Buffer {}
            let w = Anon_hex_test_1 { writer: &dec_buf }
            {
                let (_, err) = io::copy_buffer(w, dec, ([byte])::with_length(7))
                if err != nil or dec_buf.len() != input.length() {
                    t.errorf("decoder.Read(%q*%d) = (%d, %v), want (%d, nil)", test.enc, multiplier, dec_buf.len(), err, input.length())
                }
            }
            if not bytes::equal(dec_buf.bytes(), input) {
                t.errorf("decBuf(%q*%d) = %v, want %v", test.dec, multiplier, dec_buf.bytes(), input)
                continue
            }
        }
    }
}

export function test_decoder_err(mutable t: &testing::T) {
    for tt in err_tests {
        let dec = new_decoder(strings::new_reader(tt.in))
        let (out, err) = io::read_all(dec)
        let mutable want_err = tt.err
        if want_err == err_length {
            want_err = io::err_unexpected_eof
        }
        if out as string != tt.out or err != want_err {
            t.errorf("NewDecoder(%q) = %q, %v, want %q, %v", tt.in, out, err, tt.out, want_err)
        }
    }
}

export function test_dumper(mutable t: &testing::T) {
    let mutable in: [byte; 40] = ([byte; 40])::zero()
    for i in 0..<in.length() {
        in[i] = (i + 30) as byte
    }
    {
        let mutable stride = 1
        while stride < in.length() {
            let mutable out = bytes::Buffer {}
            let dumper_1 = dumper(&out)
            let mutable done = 0
            while done < in.length() {
                let mutable todo = done + stride
                if todo > in.length() {
                    todo = in.length()
                }
                dumper_1.write(in[done..<todo])
                done = todo
            }
            dumper_1.close()
            if not bytes::equal(out.bytes(), expected_hex_dump) {
                t.errorf("stride: %d failed. got:\n%s\nwant:\n%s", stride, out.bytes(), expected_hex_dump)
            }
            stride += 1
        }
    }
}

export function test_dumper_doubleclose(mutable t: &testing::T) {
    let mutable out = strings::Builder {}
    let dumper_1 = dumper(&out)
    dumper_1.write("gopher" as [byte])
    dumper_1.close()
    dumper_1.close()
    dumper_1.write("gopher" as [byte])
    dumper_1.close()
    let expected = "00000000  67 6f 70 68 65 72                                 |gopher|\n"
    if out.string() != expected {
        t.fatalf("got:\n%#v\nwant:\n%#v", out.string(), expected)
    }
}

export function test_dumper_earlyclose(mutable t: &testing::T) {
    let mutable out = strings::Builder {}
    let dumper_1 = dumper(&out)
    dumper_1.close()
    dumper_1.write("gopher" as [byte])
    let expected = ""
    if out.string() != expected {
        t.fatalf("got:\n%#v\nwant:\n%#v", out.string(), expected)
    }
}

export function test_dump(mutable t: &testing::T) {
    let mutable in: [byte; 40] = ([byte; 40])::zero()
    for i in 0..<in.length() {
        in[i] = (i + 30) as byte
    }
    let out = dump(in[..]) as [byte]
    if not bytes::equal(out, expected_hex_dump) {
        t.errorf("got:\n%s\nwant:\n%s", out, expected_hex_dump)
    }
}

let expected_hex_dump = "00000000  1e 1f 20 21 22 23 24 25  26 27 28 29 2a 2b 2c 2d  |.. !\"#$%&'()*+,-|\n00000010  2e 2f 30 31 32 33 34 35  36 37 38 39 3a 3b 3c 3d  |./0123456789:;<=|\n00000020  3e 3f 40 41 42 43 44 45                           |>?@ABCDE|\n" as [byte]

let mutable sink: [byte]

export function benchmark_encode(mutable b: &testing::B) {
    for size in (([integer]) { 256, 1024, 4096, 16384 }) {
        let src = bytes::repeat([2, 3, 5, 7, 9, 11, 13, 17], size / 8)
        sink = ([byte])::with_length(2 * size)
        b.run(fmt::sprintf("%v", size), function(mutable b: &testing::B) {
            b.set_bytes(size as int64)
            {
                let mutable i = 0
                while i < b.n {
                    encode(sink, src)
                    i += 1
                }
            }
        })
    }
}

export function benchmark_decode(mutable b: &testing::B) {
    for size in (([integer]) { 256, 1024, 4096, 16384 }) {
        let src = bytes::repeat(['2', 'b', '7', '4', '4', 'f', 'a', 'a'], size / 8)
        sink = ([byte])::with_length(size / 2)
        b.run(fmt::sprintf("%v", size), function(mutable b: &testing::B) {
            b.set_bytes(size as int64)
            {
                let mutable i = 0
                while i < b.n {
                    decode(sink, src)
                    i += 1
                }
            }
        })
    }
}

export function benchmark_decode_string(mutable b: &testing::B) {
    for size in (([integer]) { 256, 1024, 4096, 16384 }) {
        let src = strings::repeat("2b744faa", size / 8)
        b.run(fmt::sprintf("%v", size), function(mutable b: &testing::B) {
            b.set_bytes(size as int64)
            {
                let mutable i = 0
                while i < b.n {
                    (sink, _) = decode_string(src)
                    i += 1
                }
            }
        })
    }
}

export function benchmark_dump(mutable b: &testing::B) {
    for size in (([integer]) { 256, 1024, 4096, 16384 }) {
        let src = bytes::repeat([2, 3, 5, 7, 9, 11, 13, 17], size / 8)
        b.run(fmt::sprintf("%v", size), function(mutable b: &testing::B) {
            b.set_bytes(size as int64)
            {
                let mutable i = 0
                while i < b.n {
                    dump(src)
                    i += 1
                }
            }
        })
    }
}

struct Anon_hex_test_0 {
    export reader: io::Reader,
}

export function (self_recv: Anon_hex_test_0).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}

struct Anon_hex_test_1 {
    export writer: io::Writer,
}

export function (self_recv: Anon_hex_test_1).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}
