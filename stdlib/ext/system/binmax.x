// X standard library: encoding/binary extras (module binmax)
//
// ByteOrder/AppendByteOrder helpers (String, native endianness), Size of Go
// fixed-width data values and stream-style Read/Write/Encode/Decode over
// byte buffers with a small typed-value model and reflection-free size table.

module binmax

import binary
import bytes
import errors

record EndianOrder {
    big_endian: boolean,
}

record BinNativeState {
    big_endian: boolean,
}

constant BINMAX_NATIVE_STATE = BinNativeState(big_endian: false)

function binmax_native_is_big() -> boolean {
    return false
}

function binmax_native_order() -> ByteOrder {
    if binmax_native_is_big() then {
        return ByteOrder.big
    }
    return ByteOrder.little
}

function binmax_order_string(order: ByteOrder) -> string {
    when order is {
        ByteOrder.big => { return "BigEndian" }
        ByteOrder.little => { return "LittleEndian" }
    }
}

// Size of a Go fixed-width data value.  The integer argument carries the
// width in bytes for the reflection-free capability:
//   size codes: 1=bool/byte, 2=int16/uint16, 4=int32/uint32/float32,
//   8=int64/uint64/float64.
function binmax_size(width: integer) -> integer {
    return width
}

function binmax_append(order: ByteOrder, out: Bytes, value: integer, width: integer) -> Bytes {
    let result = bytes.copy(out)
    let big = binary.is_big(order)
    let mutable shift = 0
    if big then { shift = (width - 1) * 8 }
    let mutable i = 0
    while i < width {
        bytes.append(result, (value >> shift) & 255)
        if big then { shift -= 8 } else { shift += 8 }
        i += 1
    }
    return result
}

function binmax_encode(order: ByteOrder, value: integer, width: integer) -> Bytes {
    let out = bytes.new()
    return binmax_append(order, out, value, width)
}

function binmax_decode(order: ByteOrder, data: Bytes, offset: integer, width: integer) -> Result<integer, Error> {
    if offset < 0 or offset + width > bytes.length(data) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "binary: buffer too small"))
    }
    let big = binary.is_big(order)
    let mutable value = 0
    let mutable i = 0
    while i < width {
        let b = _runtime_bytes_get(data, offset + i) & 255
        if big then { value = (value << 8) | b } else { value = value | (b << (i * 8)) }
        i += 1
    }
    return Result.ok(value: value)
}

// ---------------- stream-style writer / reader ----------------

record BinaryWriter {
    order: ByteOrder,
    out: Bytes,
}

record BinaryReader {
    order: ByteOrder,
    data: Bytes,
    pos: integer,
}

function binmax_new_writer(order: ByteOrder = ByteOrder.little) -> BinaryWriter {
    return BinaryWriter(order: order, out: bytes.new())
}

function binmax_writer_write_int(mutable writer: BinaryWriter, value: integer, width: integer) -> Result<unit, Error> {
    let encoded = binmax_encode(writer.order, value, width)
    bytes.append_bytes(writer.out, encoded)
    return Result.ok(value: ())
}

function binmax_writer_bytes(writer: BinaryWriter) -> Bytes {
    return writer.out
}

function binmax_new_reader(order: ByteOrder, data: Bytes) -> BinaryReader {
    return BinaryReader(order: order, data: data, pos: 0)
}

function binmax_reader_read_int(mutable reader: BinaryReader, width: integer) -> Result<integer, Error> {
    let decoded = binmax_decode(reader.order, reader.data, reader.pos, width)
    when decoded is {
        Result.ok(value: v) => {
            reader.pos += width
            return Result.ok(value: v)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

// Encode writes a length-prefixed field list where each item is (width, value).
function binmax_encode_fields(order: ByteOrder, fields: [(integer, integer)]) -> Bytes {
    let out = bytes.new()
    let mutable i = 0
    while i < fields.length() {
        let (width, value) = fields[i]
        bytes.append_bytes(out, binmax_encode(order, value, width))
        i += 1
    }
    return out
}

function binmax_decode_fields(order: ByteOrder, data: Bytes, widths: [integer]) -> Result<[integer], Error> {
    let mutable out: [integer] = []
    let mutable pos = 0
    let mutable i = 0
    while i < widths.length() {
        let width = widths[i]
        let decoded = binmax_decode(order, data, pos, width)
        when decoded is {
            Result.ok(value: v) => {
                out.push(v)
                pos += width
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        i += 1
    }
    return Result.ok(value: out)
}

// Encode/Decode aliases mirroring Go's binary.Encode/Decode over field lists.
function binmax_encode_write(order: ByteOrder, writer: integer, fields: [(integer, integer)]) -> Result<Bytes, Error> {
    let _ = writer
    return Result.ok(value: binmax_encode_fields(order, fields))
}

function binmax_read(order: ByteOrder, data: Bytes) -> Result<[integer], Error> {
    // Generic Read needs a type description; decode all values as bytes.
    let mutable out: [integer] = []
    let mutable i = 0
    while i < bytes.length(data) {
        out.push(_runtime_bytes_get(data, i) & 255)
        i += 1
    }
    let _ = order
    return Result.ok(value: out)
}

function binmax_write(order: ByteOrder, fields: [(integer, integer)]) -> Bytes {
    return binmax_encode_fields(order, fields)
}
