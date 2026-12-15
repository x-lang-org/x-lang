// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/encoding/binary/example_test.x
module binary_test

import bytes
import encoding.binary
import fmt
import math

export function example_write() {
    let mutable buf = &bytes::Buffer {}
    let pi: float = math::PI
    let err = binary::write(buf, binary::little_endian, pi)
    if err != nil {
        fmt::println("binary.Write failed:", err)
    }
    fmt::printf("% x", buf.bytes())
}

export function example_write_multi() {
    let mutable buf = &bytes::Buffer {}
    let data: [any] = [61374 as uint16, (-54) as int8, 254 as uint8]
    for v in data {
        let err = binary::write(buf, binary::little_endian, v)
        if err != nil {
            fmt::println("binary.Write failed:", err)
        }
    }
    fmt::printf("%x", buf.bytes())
}

export function example_read() {
    let mutable pi: float = 0.0
    let b: [byte] = [0x18, 0x2d, 0x44, 0x54, 0xfb, 0x21, 0x09, 0x40]
    let buf = bytes::new_reader(b)
    let err = binary::read(buf, binary::little_endian, &pi)
    if err != nil {
        fmt::println("binary.Read failed:", err)
    }
    fmt::print(pi)
}

export function example_read_multi() {
    let b: [byte] = [0x18, 0x2d, 0x44, 0x54, 0xfb, 0x21, 0x09, 0x40, 0xff, 0x01, 0x02, 0x03, 0xbe, 0xef]
    let r = bytes::new_reader(b)
    let mutable data: struct { export pi: float, export uate: uint8, export mine: [byte; 3], export too: uint16 } = struct { export pi: float, export uate: byte, export mine: [byte; 3], export too: uint16 } {}
    {
        let err = binary::read(r, binary::little_endian, &data)
        if err != nil {
            fmt::println("binary.Read failed:", err)
        }
    }
    fmt::println(data.pi)
    fmt::println(data.uate)
    fmt::printf("% x\n", data.mine)
    fmt::println(data.too)
}

export function example_byte_order_put() {
    let b = ([byte])::with_length(4)
    binary::little_endian.put_uint16(b[0..], 0x03e8)
    binary::little_endian.put_uint16(b[2..], 0x07d0)
    fmt::printf("% x\n", b)
}

export function example_byte_order_get() {
    let b: [byte] = [0xe8, 0x03, 0xd0, 0x07]
    let x1 = binary::little_endian.uint16(b[0..])
    let x2 = binary::little_endian.uint16(b[2..])
    fmt::printf("%#04x %#04x\n", x1, x2)
}

export function example_put_uvarint() {
    let buf = ([byte])::with_length(binary::MAX_VARINT_LEN64)
    for x in (([uint64]) { 1, 2, 127, 128, 255, 256 }) {
        let n = binary::put_uvarint(buf, x)
        fmt::printf("%x\n", buf[..<n])
    }
}

export function example_put_varint() {
    let buf = ([byte])::with_length(binary::MAX_VARINT_LEN64)
    for x in (([int64]) { -65, -64, -2, -1, 0, 1, 2, 63, 64 }) {
        let n = binary::put_varint(buf, x)
        fmt::printf("%x\n", buf[..<n])
    }
}

export function example_uvarint() {
    let inputs: [[byte]] = [[0x01], [0x02], [0x7f], [0x80, 0x01], [0xff, 0x01], [0x80, 0x02]]
    for b in inputs {
        let (x, n) = binary::uvarint(b)
        if n != b.length() {
            fmt::println("Uvarint did not consume all of in")
        }
        fmt::println(x)
    }
}

export function example_varint() {
    let inputs: [[byte]] = [[0x81, 0x01], [0x7f], [0x03], [0x01], [0x00], [0x02], [0x04], [0x7e], [0x80, 0x01]]
    for b in inputs {
        let (x, n) = binary::varint(b)
        if n != b.length() {
            fmt::println("Varint did not consume all of in")
        }
        fmt::println(x)
    }
}
