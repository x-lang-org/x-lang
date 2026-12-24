// X standard library: Go encoding marshaler interfaces (module encx)
//
// Callback-based capability records mirroring encoding.BinaryMarshaler,
// BinaryUnmarshaler, BinaryAppender, TextMarshaler, TextUnmarshaler,
// TextAppender and the JSON/XML marshaler interfaces used by encoding/json
// v1/v2 and encoding/xml.

module encx

import bytes
import errors

record BinaryMarshaler {
    marshal: function() -> Result<Bytes, Error>,
}

record BinaryUnmarshaler {
    unmarshal: function(Bytes) -> Result<unit, Error>,
}

record BinaryAppender {
    append: function(Bytes) -> Result<Bytes, Error>,
}

record TextMarshaler {
    marshal: function() -> Result<string, Error>,
}

record TextUnmarshaler {
    unmarshal: function(string) -> Result<unit, Error>,
}

record TextAppender {
    append: function(Bytes) -> Result<Bytes, Error>,
}

record JSONMarshaler {
    marshal: function() -> Result<string, Error>,
}

record JSONMarshalerTo {
    marshal: function() -> Result<string, Error>,
}

record JSONUnmarshaler {
    unmarshal: function(string) -> Result<unit, Error>,
}

record JSONUnmarshalerFrom {
    unmarshal: function(string) -> Result<unit, Error>,
}

record XMLMarshaler {
    marshal: function() -> Result<string, Error>,
}

record XMLUnmarshaler {
    unmarshal: function(string) -> Result<unit, Error>,
}

function encx_binary_marshaler_marshal(m: BinaryMarshaler) -> Result<Bytes, Error> {
    let callback = m.marshal
    return callback()
}

function encx_binary_unmarshaler_unmarshal(m: BinaryUnmarshaler, data: Bytes) -> Result<unit, Error> {
    let callback = m.unmarshal
    return callback(data)
}

function encx_binary_appender_append(m: BinaryAppender, prefix: Bytes) -> Result<Bytes, Error> {
    let callback = m.append
    return callback(prefix)
}

function encx_text_marshaler_marshal(m: TextMarshaler) -> Result<string, Error> {
    let callback = m.marshal
    return callback()
}

function encx_text_unmarshaler_unmarshal(m: TextUnmarshaler, text: string) -> Result<unit, Error> {
    let callback = m.unmarshal
    return callback(text)
}

function encx_text_appender_append(m: TextAppender, prefix: Bytes) -> Result<Bytes, Error> {
    let callback = m.append
    return callback(prefix)
}

function encx_json_marshaler_marshal(m: JSONMarshaler) -> Result<string, Error> {
    let callback = m.marshal
    return callback()
}

function encx_json_marshaler_to_marshal(m: JSONMarshalerTo) -> Result<string, Error> {
    let callback = m.marshal
    return callback()
}

function encx_json_unmarshaler_unmarshal(m: JSONUnmarshaler, text: string) -> Result<unit, Error> {
    let callback = m.unmarshal
    return callback(text)
}

function encx_json_unmarshaler_from_unmarshal(m: JSONUnmarshalerFrom, text: string) -> Result<unit, Error> {
    let callback = m.unmarshal
    return callback(text)
}

function encx_marshaler_new(f: function() -> Result<Bytes, Error>) -> BinaryMarshaler {
    return BinaryMarshaler(marshal: f)
}

function encx_unmarshaler_new(f: function(Bytes) -> Result<unit, Error>) -> BinaryUnmarshaler {
    return BinaryUnmarshaler(unmarshal: f)
}

function encx_marshaler_dummy() -> BinaryMarshaler {
    return BinaryMarshaler(marshal: function () -> Result<Bytes, Error> { return Result.ok(value: bytes.new()) })
}

function encx_json_dummy() -> JSONMarshaler {
    return JSONMarshaler(marshal: function () -> Result<string, Error> { return Result.ok(value: "null") })
}
