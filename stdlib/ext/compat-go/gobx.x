// X standard library: encoding/gob capability (module gobx)
//
// X has no reflection or struct tags, so gob values are represented as a
// dynamic field tree (GobValue) with type-name registration and a streaming
// GobxEncoder/GobxDecoder over a byte buffer using a length-prefixed binary wire
// encoding.  GobEncoder/GobDecoder callback interfaces let types provide
// custom encodings; CommonType carries the registered type id and name.

module gobx

import bytes
import errors
import binary
import parse

record GobCommonType {
    id: integer,
    name: string,
}

choice GobValue {
    gob_null,
    gob_bool(value: boolean),
    gob_int(value: integer),
    gob_float(value: float),
    gob_string(value: string),
    gob_bytes(value: Bytes),
    gob_list(value: [GobValue]),
    gob_fields(value: [(string, GobValue)]),
}

record GobEncoder {
    encode: function() -> Result<Bytes, Error>,
}

record GobDecoder {
    decode: function(Bytes) -> Result<unit, Error>,
}

record GobTypeRegistry {
    next_id: integer,
    names: {string: integer},
    ids: {integer: string},
}

constant GOBX_REGISTRY = GobTypeRegistry(next_id: 65, names: {}, ids: {})

function gobx_registry_store(mutable registry: GobTypeRegistry, next_id: integer, names: {string: integer}, ids: {integer: string}) {
    registry.next_id = next_id
    registry.names = names
    registry.ids = ids
}

function gobx_register_name(name: string) -> integer {
    let registry = GOBX_REGISTRY
    if name in registry.names then {
        return registry.names[name]
    }
    let id = registry.next_id
    let mutable names = registry.names
    let mutable ids = registry.ids
    names[name] = id
    ids[id] = name
    gobx_registry_store(registry, id + 1, names, ids)
    return id
}

function gobx_register(name: string) -> integer {
    return gobx_register_name(name)
}

function gobx_common_type(id: integer) -> Option<GobCommonType> {
    let registry = GOBX_REGISTRY
    if id in registry.ids then {
        return Option.some(value: GobCommonType(id: id, name: registry.ids[id]))
    }
    return Option.none
}

function gobx_common_type_for(name: string) -> Option<GobCommonType> {
    let registry = GOBX_REGISTRY
    if name in registry.names then {
        return Option.some(value: GobCommonType(id: registry.names[name], name: name))
    }
    return Option.none
}

// ---- wire format: tag byte, length-prefixed payload ----

record GobBuffer {
    data: Bytes,
    pos: integer,
}

record GobCursor {
    offset: integer,
}

record GobxDecoder {
    buffer: GobBuffer,
}

record GobxEncoder {
    buffer: GobBuffer,
}

function gobx_write_uvarint(mutable out: Bytes, value: integer) {
    let encoded = binary.encode_varint(value)
    bytes.append_bytes(out, encoded)
}

function gobx_read_uvarint(data: Bytes, offset: integer) -> Result<(integer, integer), Error> {
    let decoded = binary.decode_varint(data, offset)
    when decoded is {
        Result.ok(value: result) => { return Result.ok(value: (result.value, result.next_offset)) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function gobx_append_value(out: Bytes, value: GobValue) {
    when value is {
        GobValue.gob_null => { bytes.append(out, 0) }
        GobValue.gob_bool(v) => {
            bytes.append(out, 1)
            if v then { bytes.append(out, 1) } else { bytes.append(out, 0) }
        }
        GobValue.gob_int(v) => {
            bytes.append(out, 2)
            let mut = 0
            let mutable text = string(v)
            let data = bytes.from_string(text)
            gobx_write_uvarint(out, bytes.length(data))
            bytes.append_bytes(out, data)
        }
        GobValue.gob_float(v) => {
            bytes.append(out, 3)
            let data = binary.encode_f64(v)
            bytes.append_bytes(out, data)
        }
        GobValue.gob_string(v) => {
            bytes.append(out, 4)
            let data = bytes.from_string(v)
            gobx_write_uvarint(out, bytes.length(data))
            bytes.append_bytes(out, data)
        }
        GobValue.gob_bytes(v) => {
            bytes.append(out, 5)
            gobx_write_uvarint(out, bytes.length(v))
            bytes.append_bytes(out, v)
        }
        GobValue.gob_list(items) => {
            bytes.append(out, 6)
            gobx_write_uvarint(out, items.length())
            let mutable i = 0
            while i < items.length() {
                gobx_append_value(out, items[i])
                i += 1
            }
        }
        GobValue.gob_fields(fields) => {
            bytes.append(out, 7)
            gobx_write_uvarint(out, fields.length())
            let mutable i = 0
            while i < fields.length() {
                let (key, item_value) = fields[i]
                let key_bytes = bytes.from_string(key)
                gobx_write_uvarint(out, bytes.length(key_bytes))
                bytes.append_bytes(out, key_bytes)
                gobx_append_value(out, item_value)
                i += 1
            }
        }
    }
}

function gobx_parse_value(data: Bytes, mutable cursor: GobCursor) -> Result<GobValue, Error> {
    if cursor.offset >= bytes.length(data) then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "gob: unexpected end of stream"))
    }
    let tag = _runtime_bytes_get(data, cursor.offset) & 255
    cursor.offset += 1
    if tag == 0 then { return Result.ok(value: GobValue.gob_null) }
    if tag == 1 then {
        let b = _runtime_bytes_get(data, cursor.offset) & 255
        cursor.offset += 1
        return Result.ok(value: GobValue.gob_bool(value: b != 0))
    }
    if tag == 2 then {
        let len_result = gobx_read_uvarint(data, cursor.offset)
        when len_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: pair) => {
                let (len, next) = pair
                cursor.offset = next
                let text_bytes = bytes.slice(data, cursor.offset, cursor.offset + len)
                cursor.offset += len
                when bytes.to_string(text_bytes) is {
                    Result.error(problem: e) => { return Result.error(problem: e) }
                    Result.ok(value: text) => {
                        when parse.integer(text) is {
                            Result.ok(value: number) => { return Result.ok(value: GobValue.gob_int(value: number)) }
                            Result.error(problem: e) => { return Result.error(problem: e) }
                        }
                    }
                }
            }
        }
    }
    if tag == 3 then {
        let decoded = binary.decode_f64(data, cursor.offset, ByteOrder.little)
        cursor.offset += 8
        when decoded is {
            Result.ok(value: v) => { return Result.ok(value: GobValue.gob_float(value: v)) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    if tag == 4 then {
        let len_result = gobx_read_uvarint(data, cursor.offset)
        when len_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: pair) => {
                let (len, next) = pair
                cursor.offset = next
                let text_bytes = bytes.slice(data, cursor.offset, cursor.offset + len)
                cursor.offset += len
                when bytes.to_string(text_bytes) is {
                    Result.ok(value: text) => { return Result.ok(value: GobValue.gob_string(value: text)) }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
        }
    }
    if tag == 5 then {
        let len_result = gobx_read_uvarint(data, cursor.offset)
        when len_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: pair) => {
                let (len, next) = pair
                cursor.offset = next
                let payload = bytes.slice(data, cursor.offset, cursor.offset + len)
                cursor.offset += len
                return Result.ok(value: GobValue.gob_bytes(value: payload))
            }
        }
    }
    if tag == 6 then {
        let count_result = gobx_read_uvarint(data, cursor.offset)
        when count_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: pair) => {
                let (count, next) = pair
                cursor.offset = next
                let mutable items: [GobValue] = []
                let mutable i = 0
                let mutable stopped = false
                while i < count and not stopped {
                    let item = gobx_parse_value(data, cursor)
                    when item is {
                        Result.ok(value: parsed) => { items.push(parsed) }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                    i += 1
                }
                return Result.ok(value: GobValue.gob_list(value: items))
            }
        }
    }
    if tag == 7 then {
        let count_result = gobx_read_uvarint(data, cursor.offset)
        when count_result is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: pair) => {
                let (count, next) = pair
                cursor.offset = next
                let mutable fields: [(string, GobValue)] = []
                let mutable i = 0
                while i < count {
                    let key_len_result = gobx_read_uvarint(data, cursor.offset)
                    when key_len_result is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: kp) => {
                            let (key_len, after_key_len) = kp
                            cursor.offset = after_key_len
                            let key_bytes = bytes.slice(data, cursor.offset, cursor.offset + key_len)
                            cursor.offset += key_len
                            when bytes.to_string(key_bytes) is {
                                Result.error(problem: e) => { return Result.error(problem: e) }
                                Result.ok(value: key_text) => {
                                    let parsed = gobx_parse_value(data, cursor)
                                    when parsed is {
                                        Result.ok(value: item_value) => { fields.push((key_text, item_value)) }
                                        Result.error(problem: e) => { return Result.error(problem: e) }
                                    }
                                }
                            }
                        }
                    }
                    i += 1
                }
                return Result.ok(value: GobValue.gob_fields(value: fields))
            }
        }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "gob: unknown type tag"))
}

function gobx_new_encoder() -> GobxEncoder {
    return GobxEncoder(buffer: GobBuffer(data: bytes.new(), pos: 0))
}

function gobx_encoder_encode(mutable encoder: GobxEncoder, value: GobValue) -> Result<unit, Error> {
    gobx_append_value(encoder.buffer.data, value)
    return Result.ok(value: ())
}

function gobx_encoder_encode_value(mutable encoder: GobxEncoder, value_type: string, value: GobValue) -> Result<unit, Error> {
    let id = gobx_register_name(value_type)
    let mutable out = encoder.buffer.data
    gobx_write_uvarint(out, id)
    gobx_append_value(out, value)
    return Result.ok(value: ())
}

function gobx_encoder_bytes(encoder: GobxEncoder) -> Bytes {
    return encoder.buffer.data
}

function gobx_new_decoder(data: Bytes) -> GobxDecoder {
    return GobxDecoder(buffer: GobBuffer(data: data, pos: 0))
}

function gobx_decoder_decode(mutable decoder: GobxDecoder) -> Result<GobValue, Error> {
    let mutable cursor = GobCursor(offset: decoder.buffer.pos)
    let value = gobx_parse_value(decoder.buffer.data, cursor)
    when value is {
        Result.ok(value: v) => {
            decoder.buffer.pos = cursor.offset
            return Result.ok(value: v)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function gobx_decoder_remains(decoder: GobxDecoder) -> integer {
    return bytes.length(decoder.buffer.data) - decoder.buffer.pos
}

function gobx_gob_encoder_encode(encoder: GobEncoder) -> Result<Bytes, Error> {
    let callback = encoder.encode
    return callback()
}

function gobx_gob_decoder_decode(decoder: GobDecoder, data: Bytes) -> Result<unit, Error> {
    let callback = decoder.decode
    return callback(data)
}

function gobx_new_gob_encoder(f: function() -> Result<Bytes, Error>) -> GobEncoder {
    return GobEncoder(encode: f)
}

function gobx_new_gob_decoder(f: function(Bytes) -> Result<unit, Error>) -> GobDecoder {
    return GobDecoder(decode: f)
}

function gobx_decoder_decode_value(mutable decoder: GobxDecoder) -> Result<(integer, GobValue), Error> {
    let mutable cursor = GobCursor(offset: decoder.buffer.pos)
    let id_result = gobx_read_uvarint(decoder.buffer.data, cursor.offset)
    when id_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: pair) => {
            let (id, next) = pair
            cursor.offset = next
            let value = gobx_parse_value(decoder.buffer.data, cursor)
            when value is {
                Result.ok(value: v) => {
                    decoder.buffer.pos = cursor.offset
                    return Result.ok(value: (id, v))
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
    }
}
