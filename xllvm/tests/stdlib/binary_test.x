// encoding/binary acceptance test.
//
// Drive tables from Go's src/encoding/binary/binary_test.go and
// varint_test.go:
//
//   TestByteOrder        the seven uint64 values (0, 0x0123456789abcdef,
//                        0xfedcba9876543210, 0xffffffffffffffff,
//                        0xaaaaaaaaaaaaaaaa, Float64bits(Pi),
//                        Float64bits(E)) under LittleEndian and BigEndian,
//                        with the 16/32/64-bit truncations and the appended
//                        byte layout.
//   TestNativeEndian     0x12345678 through NativeEndian.
//   TestConstants        PutUvarint(2^16-1, 2^32-1, 2^64-1) lengths.
//   TestVarint / TestUvarint
//                        the `tests` table and the 0x7 doubling loop through
//                        Put*/Append*/Read*.
//   TestBufferTooSmall   the {0x80,0x80,0x80,0x80} prefixes.
//   TestBufferTooBigWithOverflow
//                        the 1000-byte, MaxUint64-40, 11-byte and 0x7f tails.
//   TestOverflow         the three overflowing inputs.
//   TestNonCanonicalZero {0x80,0x80,0x80,0x00}.
//
// Go has no TestUint16s/TestUint32s/TestUint64s/TestPutUint16s/
// TestPutUint32s/TestPutUint64s/TestLittleEndian/TestBigEndian in any
// release checked (go1.0.3, go1.2.2, go1.5.4, go1.9, go1.10, go1.12.17,
// current): every uint16/32/64 and PutUint* assertion in Go lives in
// TestByteOrder, so its value table is what is driven here.  The Go test
// reads and writes at offset 0 and appends after a 3-byte prefix; the same
// is done below, and the appended bytes are printed so the layout is pinned
// to the little/big-endian definitions rather than only to a round trip.
//
// Deviations forced by this port: Go reuses one 8-byte buf, so its append
// prefix holds leftovers from earlier operations; here the prefix is filled
// with 0xEE, which changes nothing Go asserts (it checks only the length and
// the bytes appended after offset 3).  Varint results are printed as hex of
// the unsigned bit pattern.  Reader errors are named by their sentinels.

import std.encoding.binary
import std.strconv
import std.bytes
import std.io
import std.errors

// ---- helpers --------------------------------------------------------------

function zeros(n: integer) -> [integer] {
    let b: [integer] = []
    let i = 0
    while i < n {
        b.push(0)
        i = i + 1
    }
    return b
}

function filler(n: integer, v: integer) -> [integer] {
    let b: [integer] = []
    let i = 0
    while i < n {
        b.push(v)
        i = i + 1
    }
    return b
}

function prefix_of(a: [integer], n: integer) -> [integer] {
    let b: [integer] = []
    let i = 0
    while i < n {
        b.push(a[i])
        i = i + 1
    }
    return b
}

function pad_hex(v: integer, width: integer) -> string {
    let s = strconv.format_uint(v, 16)
    while string_length(s) < width {
        s = "0" + s
    }
    return s
}

function hexdump(b: [integer], from: integer, to: integer) -> string {
    let s = ""
    let i = from
    while i < to {
        if i > from {
            s = s + " "
        }
        s = s + pad_hex(b[i] & 0xFF, 2)
        i = i + 1
    }
    return s
}

function bytes_equal_at(a: [integer], ai: integer, b: [integer], bi: integer, n: integer) -> boolean {
    let i = 0
    while i < n {
        if (a[ai + i] & 0xFF) != (b[bi + i] & 0xFF) {
            return false
        }
        i = i + 1
    }
    return true
}

function err_name(e: errors_Error) -> string {
    if e == null {
        return "nil"
    }
    if e == io.EOF {
        return "EOF"
    }
    if e == io.ErrUnexpectedEOF {
        return "ErrUnexpectedEOF"
    }
    if e == binary.ErrOverflow {
        return "ErrOverflow"
    }
    return e.message
}

function yes(b: boolean) -> string {
    if b {
        return "ok"
    }
    return "bad"
}

function mark(acc: [integer], b: boolean) {
    if b {
        acc[0] = acc[0] + 1
    }
}

// ---- TestByteOrder --------------------------------------------------------

function bo_row(order: binary_ByteOrder, name: string, idx: integer, v: integer, acc: [integer]) {
    let w16 = v & 0xFFFF
    let w32 = v & 0xFFFFFFFF

    let b16 = zeros(8)
    order.put_uint16(b16, 0, w16)
    let r16 = order.uint16(b16, 0)

    let b32 = zeros(8)
    order.put_uint32(b32, 0, w32)
    let r32 = order.uint32(b32, 0)

    let b64 = zeros(8)
    order.put_uint64(b64, 0, v)
    let r64 = order.uint64(b64, 0)

    let a16 = filler(3, 0xEE)
    a16 = order.append_uint16(a16, w16)
    let ar16 = order.uint16(a16, 3)

    let a32 = filler(3, 0xEE)
    a32 = order.append_uint32(a32, w32)
    let ar32 = order.uint32(a32, 3)

    let a64 = filler(3, 0xEE)
    a64 = order.append_uint64(a64, v)
    let ar64 = order.uint64(a64, 3)

    mark(acc, r16 == w16)
    mark(acc, ar16 == w16)
    mark(acc, r32 == w32)
    mark(acc, ar32 == w32)
    mark(acc, r64 == v)
    mark(acc, ar64 == v)

    println("bo " + name + " " + strconv.itoa(idx) + " v " + pad_hex(v, 16)
            + " p16 " + hexdump(b16, 0, 2) + " r16 " + pad_hex(r16, 4)
            + " p32 " + hexdump(b32, 0, 4) + " r32 " + pad_hex(r32, 8)
            + " p64 " + hexdump(b64, 0, 8) + " r64 " + pad_hex(r64, 16)
            + " a16 " + hexdump(a16, 3, 5) + " ar16 " + pad_hex(ar16, 4)
            + " a32 " + hexdump(a32, 3, 7) + " ar32 " + pad_hex(ar32, 8)
            + " a64 " + hexdump(a64, 3, 11) + " ar64 " + pad_hex(ar64, 16)
            + " len " + strconv.itoa(a16.length()) + " " + strconv.itoa(a32.length())
            + " " + strconv.itoa(a64.length()))
}

function bo_offset(name: string, order: binary_ByteOrder, acc: [integer]) {
    // The X API takes an offset, so exercise a put/read at offset 3.  Go's
    // test covers the same bytes through its 3-byte append prefix.
    let v = 0x0123456789abcdef
    let b = zeros(12)
    order.put_uint16(b, 3, v & 0xFFFF)
    mark(acc, order.uint16(b, 3) == (v & 0xFFFF))
    let b2 = zeros(12)
    order.put_uint32(b2, 3, v & 0xFFFFFFFF)
    mark(acc, order.uint32(b2, 3) == (v & 0xFFFFFFFF))
    let b3 = zeros(12)
    order.put_uint64(b3, 3, v)
    mark(acc, order.uint64(b3, 3) == v)
    println("off3 " + name + " 16 " + hexdump(b, 3, 5)
            + " 32 " + hexdump(b2, 3, 7) + " 64 " + hexdump(b3, 3, 11))
}

// ---- varint rows ----------------------------------------------------------

function varint_row_signed(x: integer, idx: integer, acc: [integer]) {
    let buf = zeros(binary.MaxVarintLen64)
    let n = binary.put_varint(buf, x)
    let r = binary.varint(buf, 0)

    let pre: [integer] = [112, 114, 101, 102, 105, 120]
    let ap = binary.append_varint(pre, x)
    let app_n = ap.length() - 6
    let app_ok = bytes_equal_at(ap, 6, buf, 0, n)

    let br = bytes.new_reader(buf)
    let rr = binary.read_varint(bytes.reader_as_byte_reader(br))

    mark(acc, r.value == x)
    mark(acc, r.n == n)
    mark(acc, app_n == n)
    mark(acc, app_ok)
    mark(acc, rr.value == x)
    mark(acc, rr.err == null)
    mark(acc, rr.n == n)

    println("varint " + strconv.itoa(idx) + " x " + pad_hex(x, 16)
            + " n " + strconv.itoa(n) + " b " + hexdump(buf, 0, n)
            + " dec " + pad_hex(r.value, 16) + " nok " + yes(r.n == n)
            + " app " + hexdump(ap, 6, ap.length()) + " appn " + strconv.itoa(app_n)
            + " appok " + yes(app_ok)
            + " rd " + pad_hex(rr.value, 16) + " rdn " + strconv.itoa(rr.n)
            + " rderr " + err_name(rr.err))
}

function varint_row_unsigned(x: integer, idx: integer, acc: [integer]) {
    let buf = zeros(binary.MaxVarintLen64)
    let n = binary.put_uvarint(buf, x)
    let r = binary.uvarint(buf, 0)

    let pre: [integer] = [112, 114, 101, 102, 105, 120]
    let ap = binary.append_uvarint(pre, x)
    let app_n = ap.length() - 6
    let app_ok = bytes_equal_at(ap, 6, buf, 0, n)

    let br = bytes.new_reader(buf)
    let rr = binary.read_uvarint(bytes.reader_as_byte_reader(br))

    mark(acc, r.value == x)
    mark(acc, r.n == n)
    mark(acc, app_n == n)
    mark(acc, app_ok)
    mark(acc, rr.value == x)
    mark(acc, rr.err == null)
    mark(acc, rr.n == n)

    println("uvarint " + strconv.itoa(idx) + " x " + pad_hex(x, 16)
            + " n " + strconv.itoa(n) + " b " + hexdump(buf, 0, n)
            + " dec " + pad_hex(r.value, 16) + " nok " + yes(r.n == n)
            + " app " + hexdump(ap, 6, ap.length()) + " appn " + strconv.itoa(app_n)
            + " appok " + yes(app_ok)
            + " rd " + pad_hex(rr.value, 16) + " rdn " + strconv.itoa(rr.n)
            + " rderr " + err_name(rr.err))
}

// ---- error tables ---------------------------------------------------------

function test_buffer_too_small() {
    let full: [integer] = [0x80, 0x80, 0x80, 0x80]
    let i = 0
    while i <= 4 {
        let buf = prefix_of(full, i)
        let r = binary.uvarint(buf, 0)
        let br = bytes.new_reader(buf)
        let rr = binary.read_uvarint(bytes.reader_as_byte_reader(br))
        println("small " + strconv.itoa(i) + " u " + strconv.itoa(r.value) + " "
                + strconv.itoa(r.n) + " r " + strconv.itoa(rr.value) + " "
                + err_name(rr.err))
        i = i + 1
    }
}

function overflow_row(label: string, buf: [integer]) {
    let r = binary.uvarint(buf, 0)
    let br = bytes.new_reader(buf)
    let before = br.len()
    let rr = binary.read_uvarint(bytes.reader_as_byte_reader(br))
    let consumed = before - br.len()
    println("ovf " + label + " u " + pad_hex(r.value, 16) + " n " + strconv.itoa(r.n)
            + " r " + pad_hex(rr.value, 16) + " " + err_name(rr.err)
            + " rd " + strconv.itoa(consumed))
}

function test_overflow() {
    let a: [integer] = [0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x2]
    overflow_row("ten_80_02", a)

    let b: [integer] = [0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80,
                        0x80, 0x80, 0x80, 0x1, 0, 0]
    overflow_row("twelve_80_01", b)

    let ff11: [integer] = []
    let i = 0
    while i < 11 {
        ff11.push(0xFF)
        i = i + 1
    }
    overflow_row("eleven_ff", ff11)
}

function test_big_with_overflow() {
    let big = filler(1000, 0xFF)
    big[999] = 0
    overflow_row("b1000", big)

    let d: [integer] = [0xD7, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x01]
    overflow_row("maxminus40", d)

    let e: [integer] = [0xD7, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x01]
    overflow_row("eleven_tail01", e)

    let f: [integer] = [0xD7, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x7F]
    overflow_row("ten_7f", f)
}

// ---- main -----------------------------------------------------------------

function main() -> integer {
    println("sizes " + strconv.itoa(binary.Size_Int8) + " " + strconv.itoa(binary.Size_Uint16)
            + " " + strconv.itoa(binary.Size_Uint32) + " " + strconv.itoa(binary.Size_Uint64))
    println("lens " + strconv.itoa(binary.MaxVarintLen16) + " "
            + strconv.itoa(binary.MaxVarintLen32) + " " + strconv.itoa(binary.MaxVarintLen64))

    let acc = zeros(1)
    println("names " + binary.LittleEndian.string() + " " + binary.BigEndian.string()
            + " " + binary.NativeEndian.string())

    // Go's TestByteOrder value list.
    let values: [integer] = [0,
        0x0123456789abcdef,
        0xfedcba9876543210,
        0xffffffffffffffff,
        0xaaaaaaaaaaaaaaaa,
        0x400921FB54442D18,
        0x4005BF0A8B145769]

    let i = 0
    while i < values.length() {
        bo_row(binary.LittleEndian, "LE", i, values[i], acc)
        i = i + 1
    }
    i = 0
    while i < values.length() {
        bo_row(binary.BigEndian, "BE", i, values[i], acc)
        i = i + 1
    }
    bo_offset("LE", binary.LittleEndian, acc)
    bo_offset("BE", binary.BigEndian, acc)
    println("bo_checks " + strconv.itoa(acc[0]))

    // TestNativeEndian: 0x12345678 read back through NativeEndian.
    let nat = zeros(4)
    binary.NativeEndian.put_uint32(nat, 0, 0x12345678)
    println("native " + hexdump(nat, 0, 4) + " "
            + pad_hex(binary.NativeEndian.uint32(nat, 0), 8))

    // TestConstants.
    let cbuf = zeros(binary.MaxVarintLen64)
    println("const16 " + strconv.itoa(binary.put_uvarint(cbuf, 65535)) + " " + hexdump(cbuf, 0, 3))
    let cbuf32 = zeros(binary.MaxVarintLen64)
    println("const32 " + strconv.itoa(binary.put_uvarint(cbuf32, 4294967295)) + " "
            + hexdump(cbuf32, 0, 5))
    let cbuf64 = zeros(binary.MaxVarintLen64)
    println("const64 " + strconv.itoa(binary.put_uvarint(cbuf64, 0 - 1)) + " "
            + hexdump(cbuf64, 0, 10))

    // TestVarint / TestUvarint tables.
    let min_int = (0 - 9223372036854775807) - 1
    let tests: [integer] = [min_int,
        min_int + 1,
        0 - 1,
        0,
        1,
        2,
        10,
        20,
        63,
        64,
        65,
        127,
        128,
        129,
        255,
        256,
        257,
        9223372036854775807]

    let accv = zeros(1)
    i = 0
    while i < tests.length() {
        varint_row_signed(tests[i], i * 2, accv)
        varint_row_signed(0 - tests[i], i * 2 + 1, accv)
        i = i + 1
    }
    let x = 7
    while x != 0 {
        varint_row_signed(x, 100 + x, accv)
        varint_row_signed(0 - x, 100 + x, accv)
        x = x << 1
    }
    println("varint_checks " + strconv.itoa(accv[0]))

    let accu = zeros(1)
    i = 0
    while i < tests.length() {
        varint_row_unsigned(tests[i], i, accu)
        i = i + 1
    }
    let y = 7
    while y != 0 {
        varint_row_unsigned(y, 100 + y, accu)
        y = y << 1
    }
    println("uvarint_checks " + strconv.itoa(accu[0]))

    // TestBufferTooSmall, TestOverflow, TestBufferTooBigWithOverflow.
    test_buffer_too_small()
    test_overflow()
    test_big_with_overflow()

    // TestNonCanonicalZero.
    let nc: [integer] = [0x80, 0x80, 0x80, 0]
    let nr = binary.uvarint(nc, 0)
    println("noncanonical " + strconv.itoa(nr.value) + " " + strconv.itoa(nr.n))
    return 0
}
