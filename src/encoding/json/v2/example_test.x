// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.jsonv2

// X 0.0.2 — src/encoding/json/v2/example_test.x
module json_test

import bytes
import errors
import fmt
import io
import log
import net.http
import net.netip
import os
import reflect
import strconv
import strings
import sync.atomic
import time
import encoding.json.jsontext
import encoding.json.v2 as json

// If a type implements [encoding.TextMarshaler] and/or [encoding.TextUnmarshaler],
// then the MarshalText and UnmarshalText methods are used to encode/decode
// the value to/from a JSON string.
export function example_text_marshal() {
    let mutable want: {netip::Addr: string} = {
        netip::must_parse_addr("192.168.0.100"): "carbonite",
        netip::must_parse_addr("192.168.0.101"): "obsidian",
        netip::must_parse_addr("192.168.0.102"): "diamond",
    }
    let (b, mutable err) = json::marshal(&want, json::deterministic(true))
    if err != nil {
        log::fatal(err)
    }
    let mutable got: {netip::Addr: string} = nil
    err = json::unmarshal(b, &got)
    if err != nil {
        log::fatal(err)
    }
    if not reflect::deep_equal(got, want) {
        log::fatalf("roundtrip mismatch: got %v, want %v", got, want)
    }
    let mutable v = b as jsontext::Value
    v.indent()
    fmt::println(v as string)
}

// By default, JSON object names for Go struct fields are derived from
// the Go field name, but may be specified in the `json` tag.
// Due to JSON's heritage in JavaScript, the most common naming convention
// used for JSON object names is camelCase.
export function example_field_names() {
    let value: struct { export ignored: any `json:"-"`, export go_name: any `json:"GoName"`, export json_name: any `json:"jsonName"`, export option: any `json:"Option,case:ignore"`, unexported: any } = struct { export ignored: any `json:"-"`, export go_name: any `json:"GoName"`, export json_name: any `json:"jsonName"`, export option: any `json:"Option,case:ignore"`, unexported: any } {}
    let (b, err) = json::marshal(value)
    if err != nil {
        log::fatal(err)
    }
    let mutable v = b as jsontext::Value
    v.indent()
    fmt::println(v as string)
}

// Unmarshal matches JSON object names with Go struct fields using
// a case-sensitive match, but can be configured to use a case-insensitive
// match with the "case:ignore" option. This permits unmarshaling from inputs
// that use naming conventions such as camelCase, snake_case, or kebab-case.
export function example_case_sensitivity() {
    // JSON input using various naming conventions.
    const INPUT = "[\n\t\t{\"firstname\": true},\n\t\t{\"firstName\": true},\n\t\t{\"FirstName\": true},\n\t\t{\"FIRSTNAME\": true},\n\t\t{\"first_name\": true},\n\t\t{\"FIRST_NAME\": true},\n\t\t{\"first-name\": true},\n\t\t{\"FIRST-NAME\": true},\n\t\t{\"unknown\": true}\n\t]"
    let mutable case_strict: [struct { export x: boolean `json:"firstName"` }] = nil
    {
        let err = json::unmarshal(INPUT as [byte], &case_strict)
        if err != nil {
            log::fatal(err)
        }
    }
    fmt::println(case_strict)
    let mutable case_ignore: [struct { export x: boolean `json:"firstName,case:ignore"` }] = nil
    {
        let err = json::unmarshal(INPUT as [byte], &case_ignore)
        if err != nil {
            log::fatal(err)
        }
    }
    fmt::println(case_ignore)
}

// Go struct fields can be omitted from the output depending on either
// the input Go value or the output JSON encoding of the value.
// The "omitzero" option omits a field if it is the zero Go value or
// implements a "IsZero() bool" method that reports true.
// The "omitempty" option omits a field if it encodes as an empty JSON value,
// which we define as a JSON null or empty JSON string, object, or array.
// In many cases, the behavior of "omitzero" and "omitempty" are equivalent.
// If both provide the desired effect, then using "omitzero" is preferred.
export function example_omit_fields() {
    struct MyStruct {
        export foo: string `json:"Foo,omitzero"`,
        export bar: [integer] `json:"Bar,omitempty"`,
        export baz: &MyStruct `json:"Baz,omitzero,omitempty"`,
    }
    let (mutable b, mutable err) = json::marshal(struct { export bool: boolean `json:"Bool,omitzero"`, export int: integer `json:"Int,omitzero"`, export string: string `json:"String,omitzero"`, export time: time::Time `json:"Time,omitzero"`, export addr: netip::Addr `json:"Addr,omitzero"`, export struct: MyStruct `json:"Struct,omitzero"`, export slice_nil: [integer] `json:"SliceNil,omitzero"`, export slice: [integer] `json:"Slice,omitzero"`, export map_nil: {integer: integer} `json:"MapNil,omitzero"`, export map: {integer: integer} `json:"Map,omitzero"`, export pointer_nil: &string `json:"PointerNil,omitzero"`, export pointer: &string `json:"Pointer,omitzero"`, export interface_nil: any `json:"InterfaceNil,omitzero"`, export interface: any `json:"Interface,omitzero"` } {
        bool: false,
        int: 0,
        string: "",
        time: time::date(1, 1, 1, 0, 0, 0, 0, time::utc),
        addr: netip::Addr {},
        struct: MyStruct { bar: ([integer])::with_length(0), baz: &MyStruct {} },
        slice_nil: nil,
        slice: ([integer])::with_length(0),
        map_nil: nil,
        map: ({integer: integer})::new(),
        pointer_nil: nil,
        pointer: &string::zero(),
        interface_nil: nil,
        interface: nil as &string,
    })
    if err != nil {
        log::fatal(err)
    }
    let mutable v = b as jsontext::Value
    v.indent()
    fmt::println("OmitZero:", v as string)
    (b, err) = json::marshal(struct { export bool: boolean `json:"Bool,omitempty"`, export int: integer `json:"Int,omitempty"`, export string: string `json:"String,omitempty"`, export time: time::Time `json:"Time,omitempty"`, export addr: netip::Addr `json:"Addr,omitempty"`, export struct: MyStruct `json:"Struct,omitempty"`, export slice: [integer] `json:"Slice,omitempty"`, export map: {integer: integer} `json:"Map,omitempty"`, export pointer_nil: &string `json:"PointerNil,omitempty"`, export pointer: &string `json:"Pointer,omitempty"`, export interface_nil: any `json:"InterfaceNil,omitempty"`, export interface: any `json:"Interface,omitempty"` } {
        bool: false,
        int: 0,
        string: "",
        time: time::date(1, 1, 1, 0, 0, 0, 0, time::utc),
        addr: netip::Addr {},
        struct: MyStruct { bar: ([integer])::with_length(0), baz: &MyStruct {} },
        slice: ([integer])::with_length(0),
        map: ({integer: integer})::new(),
        pointer_nil: nil,
        pointer: &string::zero(),
        interface_nil: nil,
        interface: nil as &string,
    })
    if err != nil {
        log::fatal(err)
    }
    v = b as jsontext::Value
    v.indent()
    fmt::println("OmitEmpty:", v as string)
}

// JSON objects can be embedded within a parent object similar to
// how Go structs can be embedded within a parent struct.
// The JSON embedding rules are similar to those of Go embedding,
// but operates upon the JSON namespace.
export function example_embedded_fields() {
    // Base is embedded within Container.
    struct Base {
        export id: string `json:"ID"`,
        export type: string `json:"Type"`,
        export time: time::Time `json:"Time"`,
    }
    // Other is embedded within Container.
    struct Other {
        export cost: float `json:"Cost"`,
    }
    // Container embeds Base and Other.
    struct Container {
        export Base,
        export type: integer `json:"Type"`,
        export embed: struct { export user: string `json:"User"`, export time: string `json:"Time"` } `json:",embed"`,
        export id: string `json:"uuid"`,
        export Other `json:"other"`,
    }
    let mutable input = Container {}
    let (b, err) = json::marshal(&input)
    if err != nil {
        log::fatal(err)
    }
    let mutable v = b as jsontext::Value
    v.indent()
    fmt::println(v as string)
}

// When implementing HTTP endpoints, it is common to be operating with an
// `io::Reader` and an `io::Writer`. The [MarshalWrite] and [UnmarshalRead] functions
// assist in operating on such input/output types.
// [UnmarshalRead] reads the entirety of the `io::Reader` to ensure that `io::eof`
// is encountered without any unexpected bytes after the top-level JSON value.
export function example_serve_http() {
    let mutable n: int64 = 0
    http::handle_func("/api/add", function(w: http::ResponseWriter, r: &http::Request) {
        let mutable val = struct { export n: int64 `json:"N"` } {}
        {
            let err = json::unmarshal_read(r.body, &val)
            if err != nil {
                http::error_val(w, err.error(), http::STATUS_BAD_REQUEST)
                return
            }
        }
        val.n = atomic::add_int64(&n, val.n)
        {
            let err = json::marshal_write(w, &val)
            if err != nil {
                http::error_val(w, err.error(), http::STATUS_INTERNAL_SERVER_ERROR)
                return
            }
        }
    })
}

// Some Go types have a custom JSON representation where the implementation
// is delegated to some external package. Consequently, the "json" package
// will not know how to use that external implementation.
// For example, the [google.golang.org/protobuf/encoding/protojson] package
// implements JSON for all [google.golang.org/protobuf/proto.Message] types.
// [WithMarshalers] and [WithUnmarshalers] can be used
// to configure "json" and "protojson" to cooperate together.
export function example_proto_json() {
    // Let protoMessage be "google.golang.org/protobuf/proto".Message.
    interface ProtoMessage {
        function proto_reflect()
    }
    // Let foopbMyMessage be a concrete implementation of proto.Message.
    struct FoopbMyMessage {
        private ProtoMessage,
    }
    let protojson = struct { export marshal: (ProtoMessage) -> ([byte], Error) `json:"Marshal"`, export unmarshal: ([byte], ProtoMessage) -> Error `json:"Unmarshal"` } {}
    let mutable value = struct { export go_struct: struct { export name: string `json:"Name"`, export age: integer `json:"Age"` } `json:"GoStruct"`, export proto_message: &FoopbMyMessage `json:"ProtoMessage"` } {}
    let (b, mutable err) = json::marshal(&value, json::with_marshalers(json::marshal_func(protojson.marshal)))
    if err != nil {
        log::fatal(err)
    }
    err = json::unmarshal(b, &value, json::with_unmarshalers(json::unmarshal_func(protojson.unmarshal)))
    if err != nil {
        log::fatal(err)
    }
}

// Many error types are not serializable since they tend to be Go structs
// without any exported fields (e.g., errors constructed with `errors::new`).
// Some applications, may desire to marshal an error as a JSON string
// even if these errors cannot be unmarshaled.
export function example_with_marshalers_errors() {
    let mutable response: [struct { export result: string `json:"Result,omitzero"`, export error: Error `json:"Error,omitzero"` }] = [struct { export result: string `json:"Result,omitzero"`, export error: Error `json:"Error,omitzero"` } { result: "Oranges are a good source of Vitamin C." }, struct { export result: string `json:"Result,omitzero"`, export error: Error `json:"Error,omitzero"` } { error: &strconv::NumError { func: "ParseUint", num: "-1234", err: strconv::err_syntax } }, struct { export result: string `json:"Result,omitzero"`, export error: Error `json:"Error,omitzero"` } { error: &os::PathError { op: "ReadFile", path: "/path/to/secret/file", err: os::err_permission } }]
    let (b, err) = json::marshal(&response, json::with_marshalers(json::join_marshalers(json::marshal_to_func(function(mutable enc: &jsontext::Encoder, mutable err: &strconv::NumError) -> Error {
        return enc.write_token(jsontext::string_val(err.error()))
    }), json::marshal_func(function(_: Error) -> ([byte], Error) {
        return ("\"internal server error\"" as [byte], nil)
    }))), jsontext::multiline(true))
    if err != nil {
        log::fatal(err)
    }
    fmt::println(b as string)
}

// In some applications, the exact precision of JSON numbers needs to be
// preserved when unmarshaling. This can be accomplished using a type-specific
// unmarshal function that intercepts all any types and pre-populates the
// interface value with a `jsontext::Value`, which can represent a JSON number exactly.
export function example_with_unmarshalers_raw_number() {
    // Input with JSON numbers beyond the representation of a float64.
    const INPUT = "[false, 1e-1000, 3.141592653589793238462643383279, 1e+1000, true]"
    let mutable value: any = nil
    let err = json::unmarshal(INPUT as [byte], &value, json::with_unmarshalers(json::unmarshal_from_func(function(mutable dec: &jsontext::Decoder, mutable val: &any) -> Error {
        if dec.peek_kind() == '0' {
            *val = nil as jsontext::Value
        }
        return errors::err_unsupported
    })))
    if err != nil {
        log::fatal(err)
    }
    fmt::println(value)
    let want: [any] = [
        false, "1e-1000" as jsontext::Value, "3.141592653589793238462643383279" as jsontext::Value,
        "1e+1000" as jsontext::Value, true
    ]
    if not reflect::deep_equal(value, want) {
        log::fatalf("value mismatch:\ngot  %v\nwant %v", value, want)
    }
}

// When using JSON for parsing configuration files,
// the parsing logic often needs to report an error with a line and column
// indicating where in the input an error occurred.
export function example_with_unmarshalers_record_offsets() {
    // Hypothetical configuration file.
    const INPUT = "[\n\t\t{\"Source\": \"192.168.0.100:1234\", \"Destination\": \"192.168.0.1:80\"},\n\t\t{\"Source\": \"192.168.0.251:4004\"},\n\t\t{\"Source\": \"192.168.0.165:8080\", \"Destination\": \"0.0.0.0:80\"}\n\t]"
    struct Tunnel {
        export source: netip::AddrPort `json:"Source"`,
        export destination: netip::AddrPort `json:"Destination"`,
        export byte_offset: int64 `json:"-"`,
    }
    let mutable tunnels: [Tunnel] = nil
    let err = json::unmarshal(INPUT as [byte], &tunnels, json::with_unmarshalers(json::unmarshal_from_func(function(mutable dec: &jsontext::Decoder, mutable tunnel: &Tunnel) -> Error {
        dec.peek_kind()
        let unread = dec.unread_buffer()
        let n = unread.length() - bytes::trim_left(unread, " \n\r\t,:").length()
        tunnel.byte_offset = dec.input_offset() + (n as int64)
        return errors::err_unsupported
    })))
    if err != nil {
        log::fatal(err)
    }
    let line_column = function(input: string, offset: integer) -> (integer, integer) {
        let mutable line: integer = 0
        let mutable column: integer = 0
        line = 1 + strings::count(input[..<offset], "\n")
        column = 1 + offset - (strings::last_index(input[..<offset], "\n") + "\n".length())
        return (line, column)
    }
    for tunnel in tunnels {
        if not tunnel.source.is_valid() or not tunnel.destination.is_valid() {
            let (line, column) = line_column(INPUT, tunnel.byte_offset as integer)
            fmt::printf("%d:%d: source and destination must both be specified", line, column)
        }
    }
}

// UnmarshalDecode can be used to unmarshal a stream of whitespace-delimited
// JSON values.
export function example_unmarshal_decode_stream() {
    const JSON_STREAM = "\n\t{\"Name\": \"Platypus\", \"Order\": \"Monotremata\"}\n\t{\"Name\": \"Quoll\",    \"Order\": \"Dasyuromorphia\"}\n\t{\"Name\": \"Gopher\",   \"Order\": \"Rodentia\"}\n"
    struct Animal {
        export name: string `json:"Name"`,
        export order: string `json:"Order"`,
    }
    let dec = jsontext::new_decoder(strings::new_reader(JSON_STREAM))
    loop {
        let mutable a = Animal {}
        {
            let err = json::unmarshal_decode(dec, &a)
            if err == io::eof {
                break
            } else if err != nil {
                log::fatal(err)
            }
        }
        fmt::printf("%s: %s\n", a.name, a.order)
    }
}

// Use `jsontext::multiline` to create multiline, idented output for more
// readable output for human consumption.
// See `jsontext::multiline` for additional options that customize the multiline
// output.
export function example_marshal_multiline() {
    struct Pet {
        export name: string `json:"Name"`,
        export species: string `json:"Species"`,
        export breed: string `json:"Breed"`,
    }
    let p = Pet { name: "Oliver", species: "Dog", breed: "Goldendoodle" }
    let (b, err) = json::marshal(p, jsontext::multiline(true))
    if err != nil {
        log::fatal(err)
    }
    fmt::println(b as string)
}
