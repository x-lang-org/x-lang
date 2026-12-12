module std.encoding.binary

// Package binary implements simple translation between numbers and byte
// sequences and encoding and decoding of varints.
//
// Numbers are translated by reading and writing fixed-size values; the
// varint functions encode and decode single integer values using a
// variable-length encoding where smaller values require fewer bytes.
// See https://developers.google.com/protocol-buffers/docs/encoding.
//
// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c
//         src/encoding/binary/binary.go
//         src/encoding/binary/varint.go
//         (test tables: src/encoding/binary/binary_test.go TestByteOrder,
//          src/encoding/binary/varint_test.go)
// API map:
//   LittleEndian, BigEndian      -> binary.LittleEndian, binary.BigEndian
//   NativeEndian                 -> binary.NativeEndian (little-endian host)
//   ByteOrder.Uint16/32/64       -> binary.ByteOrder.uint16/uint32/uint64
//                                   (buf, off)
//   ByteOrder.PutUint16/32/64    -> binary.ByteOrder.put_uint16/put_uint32/
//                                   put_uint64  (buf, off, v)
//   ByteOrder.String             -> binary.ByteOrder.string()
//   AppendUint16/32/64           -> binary.ByteOrder.append_uint16/
//                                   append_uint32/append_uint64  (buf, v)
//   Size (constants 1, 2, 4, 8)  -> binary.Size_Int8 (=binary.Size_Byte) /
//                                   Size_Uint8 / Size_Int16 / Size_Uint16 /
//                                   Size_Int32 / Size_Uint32 / Size_Int64 /
//                                   Size_Uint64
//   MaxVarintLen16/32/64         -> binary.MaxVarintLen16/32/64
//   PutUvarint / PutVarint       -> binary.put_uvarint / binary.put_varint
//   Uvarint / Varint             -> binary.uvarint / binary.varint
//   AppendUvarint / AppendVarint -> binary.append_uvarint / binary.append_varint
//   ReadUvarint / ReadVarint     -> binary.read_uvarint / binary.read_varint
//   errOverflow                  -> binary.ErrOverflow
//   Read, Write, Decode, Encode, Size(v any), Append
//                                -> deferred: reflection / any, see below
//
// Deviations:
//   * Go's ByteOrder and AppendByteOrder interfaces do not exist in X.  One
//     class, binary_ByteOrder, holds the six operation function fields plus a
//     label; binary.LittleEndian / binary.BigEndian / binary.NativeEndian are
//     the exported instances.  Calls take an offset because X arrays cannot be
//     sliced without a copy: Go's order.Uint16(b[off:]) is
//     binary.LittleEndian.uint16(b, off).  append_uint16/32/64 push onto the
//     array and return it, the way append works.
//   * Go's uint16/uint32/uint64 have no X counterpart (one signed 64-bit
//     `integer`), so readers return the unsigned bit pattern in an integer
//     (always 0..2^32-1 for 16/32-bit values; 64-bit values at or above 2^63
//     come back negative) and Put only writes the low 16/32/64 bits, exactly
//     Go's byte(v) truncation.  Go's early bounds checks (testUint64Small-
//     SliceLengthPanics) become unchecked array accesses: X does not bounds
//     check array reads/writes, so a short buffer is undefined, as with a Go
//     panic.
//   * Go's []byte is `[integer]` (one element per byte, 0..255).
//   * Put*/Append* write through the array; Put returns the number of bytes
//     written (Go returns nothing, but the count is useful and lets a test
//     assert it) and Append returns the extended array.
//   * Go's (T, int) and (T, error) returns have no X tuples.  Uvarint/Varint
//     return binary_VarintResult {value, n, err}; on success err is null and
//     n > 0.  n == 0 means buf too small; n < 0 means overflow and -n is the
//     number of bytes read (Go's encoding, kept verbatim).
//   * ReadUvarint/ReadVarint take an io_ByteReader (std.io), not io.ByteReader;
//     ReadUvarint stops after MaxVarintLen64 bytes and never reads past the
//     last byte on success, so at most MaxVarintLen64 bytes are consumed.
//     Unlike Go, a reader error after some bytes returns n == 0 (not the
//     number of bytes read) because Go's ReadUvarint has no n to report;
//     the `value` field is the partially accumulated value exactly as Go
//     returns it.
//   * `Size` as a function is deferred with Read/Write/Decode/Encode: its
//     reflection-driven cases need `any` and reflect over arbitrary fixed-size
//     values and structs.  The only part expressible without either is the
//     set of fixed sizes, exported as binary.Size_Int8..binary.Size_Uint64
//     (Go returns 1, 1, 2, 2, 4, 4, 8, 8).
//   * Read/Write/Decode/Encode/Append and ByteOrder's reflection-based forms
//     are deferred: they switch on `any` and use reflect to walk structs,
//     slices and arrays of fixed-size types, which X has neither `any` nor
//     reflection for.  Go's errBufferTooSmall belongs to that machinery and
//     is not exported.
//   * The AppendByteOrder interface is folded into binary_ByteOrder
//     (append_uint16/32/64), which is what TestByteOrder exercises.
//   * `Size` in Go returns the byte count of one value; the constants here are
//     the fixed widths, named as Go's Size doc lists them rather than as a Go
//     symbol (Go has no Size_Int8).  This is the documented substitute for the
//     deferred Size function.

import std.io
import std.errors

// ---- constants ------------------------------------------------------------

/// MaxVarintLen16 is the maximum length of a varint-encoded 16-bit integer.
export const binary_MaxVarintLen16: integer = 3

/// MaxVarintLen32 is the maximum length of a varint-encoded 32-bit integer.
export const binary_MaxVarintLen32: integer = 5

/// MaxVarintLen64 is the maximum length of a varint-encoded 64-bit integer.
export const binary_MaxVarintLen64: integer = 10

// Size is the number of bytes Go's Size returns for the fixed-size scalar
// types (bool/int8/uint8, int16/uint16, int32/uint32, int64/uint64).
export const binary_Size_Byte: integer = 1
export const binary_Size_Int8: integer = 1
export const binary_Size_Uint8: integer = 1
export const binary_Size_Int16: integer = 2
export const binary_Size_Uint16: integer = 2
export const binary_Size_Int32: integer = 4
export const binary_Size_Uint32: integer = 4
export const binary_Size_Int64: integer = 8
export const binary_Size_Uint64: integer = 8

/// ErrOverflow reports a varint that overflows a 64-bit integer, Go's
/// unexported errOverflow.  Compare by identity: `res.err == binary.ErrOverflow`.
export let binary_ErrOverflow = errors_Error("binary: varint overflows a 64-bit integer")

// ---- byte helpers ---------------------------------------------------------

// Go's uints are logical-shift types; X integers are signed, where `>>` is
// arithmetic, so masking after the shift gives the unsigned result.
const binary_MIN_INT: integer = -9223372036854775807 - 1

function binary_ubyte(v: integer, shift: integer) -> integer {
    if shift <= 0 {
        return v & 0xFF
    }
    if shift >= 64 {
        return 0
    }
    return ((v >> shift) & ((1 << (64 - shift)) - 1)) & 0xFF
}

// binary_u_ge is the unsigned `a >= b` comparison, used by the varint writers
// where Go compares uint64 against 0x80.
function binary_u_ge(a: integer, b: integer) -> boolean {
    return (a ^ binary_MIN_INT) >= (b ^ binary_MIN_INT)
}

function binary_lshr(u: integer, k: integer) -> integer {
    if k <= 0 {
        return u
    }
    if k >= 64 {
        return 0
    }
    return (u >> k) & ((1 << (64 - k)) - 1)
}

// ---- byte order -----------------------------------------------------------

/// ByteOrder specifies how to convert byte slices into 16-, 32-, or 64-bit
/// unsigned integers, and how to write them back.  It replaces Go's ByteOrder
/// and AppendByteOrder interfaces; the operations are function fields so that
/// LittleEndian, BigEndian and NativeEndian share one class.
export class binary_ByteOrder {
    public let mutable u16_fn: ([integer], integer) -> integer
    public let mutable u32_fn: ([integer], integer) -> integer
    public let mutable u64_fn: ([integer], integer) -> integer
    public let mutable p16_fn: ([integer], integer, integer) -> integer
    public let mutable p32_fn: ([integer], integer, integer) -> integer
    public let mutable p64_fn: ([integer], integer, integer) -> integer
    public let mutable label: string

    public new(u16_fn: ([integer], integer) -> integer,
               u32_fn: ([integer], integer) -> integer,
               u64_fn: ([integer], integer) -> integer,
               p16_fn: ([integer], integer, integer) -> integer,
               p32_fn: ([integer], integer, integer) -> integer,
               p64_fn: ([integer], integer, integer) -> integer,
               label: string) {
        this.u16_fn = u16_fn
        this.u32_fn = u32_fn
        this.u64_fn = u64_fn
        this.p16_fn = p16_fn
        this.p32_fn = p32_fn
        this.p64_fn = p64_fn
        this.label = label
    }

    /// uint16 returns the uint16 representation of buf[off:off+2].
    public function uint16(buf: [integer], off: integer) -> integer {
        let f = this.u16_fn
        return f(buf, off)
    }

    /// uint32 returns the uint32 representation of buf[off:off+4].
    public function uint32(buf: [integer], off: integer) -> integer {
        let f = this.u32_fn
        return f(buf, off)
    }

    /// uint64 returns the uint64 representation of buf[off:off+8].
    public function uint64(buf: [integer], off: integer) -> integer {
        let f = this.u64_fn
        return f(buf, off)
    }

    /// put_uint16 stores v into buf[off:off+2] and returns 2.
    public function put_uint16(buf: [integer], off: integer, v: integer) -> integer {
        let f = this.p16_fn
        return f(buf, off, v)
    }

    /// put_uint32 stores v into buf[off:off+4] and returns 4.
    public function put_uint32(buf: [integer], off: integer, v: integer) -> integer {
        let f = this.p32_fn
        return f(buf, off, v)
    }

    /// put_uint64 stores v into buf[off:off+8] and returns 8.
    public function put_uint64(buf: [integer], off: integer, v: integer) -> integer {
        let f = this.p64_fn
        return f(buf, off, v)
    }

    /// append_uint16 appends the bytes of v to buf and returns the extended
    /// array.  The bytes are produced by the order's own put_uint16, so the
    /// layout is exactly Go's AppendUint16 for each byte order.
    public function append_uint16(buf: [integer], v: integer) -> [integer] {
        let n = buf.length()
        buf.push(0)
        buf.push(0)
        let f = this.p16_fn
        f(buf, n, v)
        return buf
    }

    /// append_uint32 appends the bytes of v to buf and returns the extended
    /// array.
    public function append_uint32(buf: [integer], v: integer) -> [integer] {
        let n = buf.length()
        buf.push(0)
        buf.push(0)
        buf.push(0)
        buf.push(0)
        let f = this.p32_fn
        f(buf, n, v)
        return buf
    }

    /// append_uint64 appends the bytes of v to buf and returns the extended
    /// array.
    public function append_uint64(buf: [integer], v: integer) -> [integer] {
        let n = buf.length()
        buf.push(0)
        buf.push(0)
        buf.push(0)
        buf.push(0)
        buf.push(0)
        buf.push(0)
        buf.push(0)
        buf.push(0)
        let f = this.p64_fn
        f(buf, n, v)
        return buf
    }

    /// string returns the name of the byte order, Go's ByteOrder.String.
    public function string() -> string {
        return this.label
    }
}

// ---- little endian --------------------------------------------------------

function binary_le_uint16(b: [integer], off: integer) -> integer {
    return (b[off] & 0xFF) | ((b[off + 1] & 0xFF) << 8)
}

function binary_le_uint32(b: [integer], off: integer) -> integer {
    return (b[off] & 0xFF) | ((b[off + 1] & 0xFF) << 8) |
           ((b[off + 2] & 0xFF) << 16) | ((b[off + 3] & 0xFF) << 24)
}

function binary_le_uint64(b: [integer], off: integer) -> integer {
    return (b[off] & 0xFF) | ((b[off + 1] & 0xFF) << 8) |
           ((b[off + 2] & 0xFF) << 16) | ((b[off + 3] & 0xFF) << 24) |
           ((b[off + 4] & 0xFF) << 32) | ((b[off + 5] & 0xFF) << 40) |
           ((b[off + 6] & 0xFF) << 48) | ((b[off + 7] & 0xFF) << 56)
}

function binary_le_put16(b: [integer], off: integer, v: integer) -> integer {
    b[off] = v & 0xFF
    b[off + 1] = binary_ubyte(v, 8)
    return 2
}

function binary_le_put32(b: [integer], off: integer, v: integer) -> integer {
    b[off] = v & 0xFF
    b[off + 1] = binary_ubyte(v, 8)
    b[off + 2] = binary_ubyte(v, 16)
    b[off + 3] = binary_ubyte(v, 24)
    return 4
}

function binary_le_put64(b: [integer], off: integer, v: integer) -> integer {
    b[off] = v & 0xFF
    b[off + 1] = binary_ubyte(v, 8)
    b[off + 2] = binary_ubyte(v, 16)
    b[off + 3] = binary_ubyte(v, 24)
    b[off + 4] = binary_ubyte(v, 32)
    b[off + 5] = binary_ubyte(v, 40)
    b[off + 6] = binary_ubyte(v, 48)
    b[off + 7] = binary_ubyte(v, 56)
    return 8
}

// ---- big endian -----------------------------------------------------------

function binary_be_uint16(b: [integer], off: integer) -> integer {
    return ((b[off] & 0xFF) << 8) | (b[off + 1] & 0xFF)
}

function binary_be_uint32(b: [integer], off: integer) -> integer {
    return ((b[off] & 0xFF) << 24) | ((b[off + 1] & 0xFF) << 16) |
           ((b[off + 2] & 0xFF) << 8) | (b[off + 3] & 0xFF)
}

function binary_be_uint64(b: [integer], off: integer) -> integer {
    return ((b[off] & 0xFF) << 56) | ((b[off + 1] & 0xFF) << 48) |
           ((b[off + 2] & 0xFF) << 40) | ((b[off + 3] & 0xFF) << 32) |
           ((b[off + 4] & 0xFF) << 24) | ((b[off + 5] & 0xFF) << 16) |
           ((b[off + 6] & 0xFF) << 8) | (b[off + 7] & 0xFF)
}

function binary_be_put16(b: [integer], off: integer, v: integer) -> integer {
    b[off] = binary_ubyte(v, 8)
    b[off + 1] = v & 0xFF
    return 2
}

function binary_be_put32(b: [integer], off: integer, v: integer) -> integer {
    b[off] = binary_ubyte(v, 24)
    b[off + 1] = binary_ubyte(v, 16)
    b[off + 2] = binary_ubyte(v, 8)
    b[off + 3] = v & 0xFF
    return 4
}

function binary_be_put64(b: [integer], off: integer, v: integer) -> integer {
    b[off] = binary_ubyte(v, 56)
    b[off + 1] = binary_ubyte(v, 48)
    b[off + 2] = binary_ubyte(v, 40)
    b[off + 3] = binary_ubyte(v, 32)
    b[off + 4] = binary_ubyte(v, 24)
    b[off + 5] = binary_ubyte(v, 16)
    b[off + 6] = binary_ubyte(v, 8)
    b[off + 7] = v & 0xFF
    return 8
}

// ---- exported orders ------------------------------------------------------

/// LittleEndian is the little-endian implementation of ByteOrder and
/// AppendByteOrder.
export let binary_LittleEndian: binary_ByteOrder = binary_ByteOrder(
    binary_le_uint16, binary_le_uint32, binary_le_uint64,
    binary_le_put16, binary_le_put32, binary_le_put64, "LittleEndian")

/// BigEndian is the big-endian implementation of ByteOrder and
/// AppendByteOrder.
export let binary_BigEndian: binary_ByteOrder = binary_ByteOrder(
    binary_be_uint16, binary_be_uint32, binary_be_uint64,
    binary_be_put16, binary_be_put32, binary_be_put64, "BigEndian")

/// NativeEndian is the native-endian implementation of ByteOrder and
/// AppendByteOrder.  The hosts this compiles for are little-endian, which is
/// also what Go's nativeEndian_little.go selects on amd64/arm64/etc.
export let binary_NativeEndian: binary_ByteOrder = binary_ByteOrder(
    binary_le_uint16, binary_le_uint32, binary_le_uint64,
    binary_le_put16, binary_le_put32, binary_le_put64, "NativeEndian")

// ---- varint results -------------------------------------------------------

/// VarintResult carries Go's (value, n) and the io error in one class.
/// On success err is null and n > 0.  n == 0 means the buffer is too small;
/// n < 0 means the value overflowed 64 bits and -n is the number of bytes read.
export class binary_VarintResult {
    public let mutable value: integer
    public let mutable n: integer
    public let mutable err: errors_Error
    public new(value: integer, n: integer, err: errors_Error) {
        this.value = value
        this.n = n
        this.err = err
    }
}

// ---- varint writers -------------------------------------------------------

/// append_uvarint appends the varint-encoded form of x to buf, as generated
/// by put_uvarint, and returns the extended buffer.
export function binary_append_uvarint(buf: [integer], x: integer) -> [integer] {
    let v = x
    while binary_u_ge(v, 0x80) {
        buf.push((v & 0xFF) | 0x80)
        v = binary_lshr(v, 7)
    }
    buf.push(v & 0xFF)
    return buf
}

/// put_uvarint encodes x into buf and returns the number of bytes written.
/// Writes past the end of buf are unchecked, as with Go's panic.
export function binary_put_uvarint(buf: [integer], x: integer) -> integer {
    let v = x
    let i = 0
    while binary_u_ge(v, 0x80) {
        buf[i] = (v & 0xFF) | 0x80
        v = binary_lshr(v, 7)
        i = i + 1
    }
    buf[i] = v & 0xFF
    return i + 1
}

/// append_varint appends the varint-encoded form of x to buf, as generated by
/// put_varint, and returns the extended buffer.  Signed values use zig-zag
/// encoding: 2*x for non-negative x, 2*(^x)+1 for negative x.
export function binary_append_varint(buf: [integer], x: integer) -> [integer] {
    let ux = x << 1
    if x < 0 {
        ux = ~ux
    }
    return binary_append_uvarint(buf, ux)
}

/// put_varint encodes x into buf and returns the number of bytes written.
export function binary_put_varint(buf: [integer], x: integer) -> integer {
    let ux = x << 1
    if x < 0 {
        ux = ~ux
    }
    return binary_put_uvarint(buf, ux)
}

// ---- varint readers over a byte slice -------------------------------------

/// uvarint decodes a uint64 from buf[off:] and returns it with the number of
/// bytes read.  On error the value is 0 and n <= 0:
///   n == 0  buf too small;
///   n < 0   value larger than 64 bits (overflow), -n bytes read.
/// Go's Uvarint(buf) is binary.uvarint(buf, 0).
export function binary_uvarint(buf: [integer], off: integer) -> binary_VarintResult {
    let end = buf.length()
    let x = 0
    let s = 0
    let i = off
    while i < end {
        let idx = i - off
        if idx == binary_MaxVarintLen64 {
            return binary_VarintResult(0, 0 - (idx + 1), null)
        }
        let b = buf[i] & 0xFF
        if b < 0x80 {
            if idx == binary_MaxVarintLen64 - 1 && b > 1 {
                return binary_VarintResult(0, 0 - (idx + 1), null)
            }
            return binary_VarintResult(x | (b << s), idx + 1, null)
        }
        x = x | ((b & 0x7F) << s)
        s = s + 7
        i = i + 1
    }
    return binary_VarintResult(0, 0, null)
}

/// varint decodes a signed integer from buf[off:] with the same n encoding as
/// uvarint.  Go's Varint(buf) is binary.varint(buf, 0).
export function binary_varint(buf: [integer], off: integer) -> binary_VarintResult {
    let r = binary_uvarint(buf, off)
    let ux = r.value
    let x = binary_lshr(ux, 1)
    if (ux & 1) != 0 {
        x = ~x
    }
    return binary_VarintResult(x, r.n, null)
}

// ---- varint readers over an io.ByteReader --------------------------------

/// read_uvarint reads an encoded unsigned integer from r.  The error is
/// io.EOF only if no bytes were read; if EOF happens after some but not all
/// bytes, it is io.ErrUnexpectedEOF.  A 10th byte greater than 1 or an 11th
/// continuation byte reports binary.ErrOverflow.  The returned n is 0 on any
/// error (Go's ReadUvarint reports no n; value is the partial accumulation).
export function binary_read_uvarint(r: io_ByteReader) -> binary_VarintResult {
    let x = 0
    let s = 0
    let i = 0
    while i < binary_MaxVarintLen64 {
        let br = r.read_byte()
        if br.err != null {
            let e = br.err
            if i > 0 && e == io_EOF {
                e = io_ErrUnexpectedEOF
            }
            return binary_VarintResult(x, 0, e)
        }
        let b = br.value & 0xFF
        if b < 0x80 {
            if i == binary_MaxVarintLen64 - 1 && b > 1 {
                return binary_VarintResult(x, 0, binary_ErrOverflow)
            }
            return binary_VarintResult(x | (b << s), i + 1, null)
        }
        x = x | ((b & 0x7F) << s)
        s = s + 7
        i = i + 1
    }
    return binary_VarintResult(x, 0, binary_ErrOverflow)
}

/// read_varint reads an encoded signed integer from r, with the same error
/// rules as read_uvarint.
export function binary_read_varint(r: io_ByteReader) -> binary_VarintResult {
    let r0 = binary_read_uvarint(r)
    let ux = r0.value
    let x = binary_lshr(ux, 1)
    if (ux & 1) != 0 {
        x = ~x
    }
    let e = r0.err
    return binary_VarintResult(x, r0.n, e)
}
