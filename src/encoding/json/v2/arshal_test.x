// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.jsonv2

// X 0.0.2 — src/encoding/json/v2/arshal_test.x
module json

import bytes
import encoding
import encoding.base32
import encoding.base64
import encoding.hex
import errors
import fmt
import io
import math
import net
import net.netip
import reflect
import strconv
import strings
import testing
import time
import encoding.json.internal
import encoding.json.internal.jsonflags
import encoding.json.internal.jsonopts
import encoding.json.internal.jsontest
import encoding.json.internal.jsonwire
import encoding.json.jsontext

function new_non_string_name_error(offset: int64, pointer: jsontext::Pointer) -> Error {
    return &jsontext::SyntacticError { byte_offset: offset, json_pointer: pointer, err: jsontext::err_non_string_name }
}

function new_invalid_character_error(prefix: string, where: string, offset: int64, pointer: jsontext::Pointer) -> Error {
    return &jsontext::SyntacticError { byte_offset: offset, json_pointer: pointer, err: jsonwire::new_invalid_character_error(prefix, where) }
}

function new_invalid_utf8_error(offset: int64, pointer: jsontext::Pointer) -> Error {
    return &jsontext::SyntacticError { byte_offset: offset, json_pointer: pointer, err: jsonwire::err_invalid_utf8 }
}

function new_parse_time_error(layout: string, value: string, layout_elem: string, value_elem: string, message: string) -> Error {
    return &time::ParseError { layout: layout, value: value, layout_elem: layout_elem, value_elem: value_elem, message: message }
}

export function em(err: Error) -> &SemanticError {
    return &SemanticError { action: "marshal", err: err }
}

export function eu(err: Error) -> &SemanticError {
    return &SemanticError { action: "unmarshal", err: err }
}

function (mutable e: &SemanticError).with_val(val: string) -> &SemanticError {
    e.json_value = val as jsontext::Value
    return e
}

function (mutable e: &SemanticError).with_pos(prefix: string, pointer: jsontext::Pointer) -> &SemanticError {
    e.byte_offset = prefix.length() as int64
    e.json_pointer = pointer
    return e
}

function (mutable e: &SemanticError).with_type(k: jsontext::Kind, t: reflect::Type) -> &SemanticError {
    e.json_kind = k
    e.go_type = t
    return e
}

let err_invalid_format_flag = errors::new("invalid format flag \"invalid\"")

let err_some_error = errors::new("some error")

let err_must_not_call = errors::new("must not call")

export function t<T>() -> reflect::Type {
    return reflect::type_for<T>()
}

alias JsonObject = {string: any}

alias JsonArray = [any]

type NamedAny = any

type NamedBool = boolean

type NamedString_inner = string

export type NamedString = string

type NamedBytes = [byte]

type NamedInt64 = int64

type NamedUint64 = uint64

type NamedFloat64 = float

type NamedByte = byte

alias NetipAddr = netip::Addr

type RecursiveMap = {string: RecursiveMap}

type RecursiveSlice = [RecursiveSlice]

struct RecursivePointer {
    export p: &RecursivePointer `json:"P"`,
}

struct StructEmpty {}

struct StructConflicting {
    export a: string `json:"conflict"`,
    export b: string `json:"conflict"`,
}

struct StructNoneExported {
    unexported: string,
}

struct StructUnexportedIgnored {
    ignored: string `json:"-"`,
}

struct StructMalformedTag {
    export malformed: string `json:"\""`,
}

struct StructUnexportedTag {
    unexported: string `json:"name"`,
}

struct StructExportedEmbedded {
    export NamedString,
}

struct StructExportedEmbeddedTag {
    export NamedString `json:"name"`,
}

struct StructUnexportedEmbedded {
    private NamedString_inner,
}

struct StructUnexportedEmbeddedTag {
    private NamedString_inner `json:"name"`,
}

struct StructUnexportedEmbeddedMethodTag {
    private NetipAddr `json:"name"`,
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).append_binary(b: [byte]) -> ([byte], Error) {
    return self_recv.NetipAddr.append_binary(b)
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).append_to(b: [byte]) -> [byte] {
    return self_recv.NetipAddr.append_to(b)
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).as16() -> [byte; 16] {
    return self_recv.NetipAddr.as16()
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).as4() -> [byte; 4] {
    return self_recv.NetipAddr.as4()
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).as_slice() -> [byte] {
    return self_recv.NetipAddr.as_slice()
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).bit_len() -> integer {
    return self_recv.NetipAddr.bit_len()
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).compare(ip2: netip::Addr) -> integer {
    return self_recv.NetipAddr.compare(ip2)
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).is4() -> boolean {
    return self_recv.NetipAddr.is4()
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).is4_in6() -> boolean {
    return self_recv.NetipAddr.is4_in6()
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).is6() -> boolean {
    return self_recv.NetipAddr.is6()
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).is_global_unicast() -> boolean {
    return self_recv.NetipAddr.is_global_unicast()
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).is_interface_local_multicast() -> boolean {
    return self_recv.NetipAddr.is_interface_local_multicast()
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).is_link_local_multicast() -> boolean {
    return self_recv.NetipAddr.is_link_local_multicast()
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).is_link_local_unicast() -> boolean {
    return self_recv.NetipAddr.is_link_local_unicast()
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).is_loopback() -> boolean {
    return self_recv.NetipAddr.is_loopback()
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).is_multicast() -> boolean {
    return self_recv.NetipAddr.is_multicast()
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).is_private() -> boolean {
    return self_recv.NetipAddr.is_private()
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).is_unspecified() -> boolean {
    return self_recv.NetipAddr.is_unspecified()
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).is_valid() -> boolean {
    return self_recv.NetipAddr.is_valid()
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).less(ip2: netip::Addr) -> boolean {
    return self_recv.NetipAddr.less(ip2)
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).marshal_binary() -> ([byte], Error) {
    return self_recv.NetipAddr.marshal_binary()
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).next() -> netip::Addr {
    return self_recv.NetipAddr.next()
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).prefix(b: integer) -> (netip::Prefix, Error) {
    return self_recv.NetipAddr.prefix(b)
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).prev() -> netip::Addr {
    return self_recv.NetipAddr.prev()
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).string() -> string {
    return self_recv.NetipAddr.string()
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).string_expanded() -> string {
    return self_recv.NetipAddr.string_expanded()
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).unmap() -> netip::Addr {
    return self_recv.NetipAddr.unmap()
}

export function (self_recv: &StructUnexportedEmbeddedMethodTag).unmarshal_binary(b: [byte]) -> Error {
    return self_recv.NetipAddr.unmarshal_binary(b)
}

export function (self_recv: &StructUnexportedEmbeddedMethodTag).unmarshal_text(text: [byte]) -> Error {
    return self_recv.NetipAddr.unmarshal_text(text)
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).with_zone(zone: string) -> netip::Addr {
    return self_recv.NetipAddr.with_zone(zone)
}

export function (self_recv: StructUnexportedEmbeddedMethodTag).zone() -> string {
    return self_recv.NetipAddr.zone()
}

struct StructUnexportedEmbeddedStruct {
    private StructOmitZeroAll,
    export fizz_buzz: integer `json:"FizzBuzz"`,
    private StructNestedAddr,
}

struct StructUnexportedEmbeddedStructPointer {
    private &StructOmitZeroAll,
    export fizz_buzz: integer `json:"FizzBuzz"`,
    private &StructNestedAddr,
}

struct StructNestedAddr {
    export addr: netip::Addr `json:"Addr"`,
}

struct StructIgnoredUnexportedEmbedded {
    private NamedString_inner `json:"-"`,
}

struct StructNoCase {
    export aaa: string `json:"Aaa,case:strict"`,
    export aa_a: string `json:"AA_A"`,
    export aa_a_2: string `json:"AaA,case:ignore"`,
    export a_aa: string `json:"AAa,case:ignore"`,
    export aaa_2: string `json:"AAA"`,
}

struct StructScalars {
    unexported: boolean,
    export ignored: boolean `json:"-"`,
    export bool: boolean `json:"Bool"`,
    export string: string `json:"String"`,
    export bytes: [byte] `json:"Bytes"`,
    export int: int64 `json:"Int"`,
    export uint: uint64 `json:"Uint"`,
    export float: float `json:"Float"`,
}

struct StructSlices {
    unexported: boolean,
    export ignored: boolean `json:"-"`,
    export slice_bool: [boolean] `json:"SliceBool"`,
    export slice_string: [string] `json:"SliceString"`,
    export slice_bytes: [[byte]] `json:"SliceBytes"`,
    export slice_int: [int64] `json:"SliceInt"`,
    export slice_uint: [uint64] `json:"SliceUint"`,
    export slice_float: [float] `json:"SliceFloat"`,
}

struct StructMaps {
    unexported: boolean,
    export ignored: boolean `json:"-"`,
    export map_bool: {string: boolean} `json:"MapBool"`,
    export map_string: {string: string} `json:"MapString"`,
    export map_bytes: {string: [byte]} `json:"MapBytes"`,
    export map_int: {string: int64} `json:"MapInt"`,
    export map_uint: {string: uint64} `json:"MapUint"`,
    export map_float: {string: float} `json:"MapFloat"`,
}

struct StructAll {
    export bool: boolean `json:"Bool"`,
    export string: string `json:"String"`,
    export bytes: [byte] `json:"Bytes"`,
    export int: int64 `json:"Int"`,
    export uint: uint64 `json:"Uint"`,
    export float: float `json:"Float"`,
    export map: {string: string} `json:"Map"`,
    export struct_scalars: StructScalars `json:"StructScalars"`,
    export struct_maps: StructMaps `json:"StructMaps"`,
    export struct_slices: StructSlices `json:"StructSlices"`,
    export slice: [string] `json:"Slice"`,
    export array: [string; 1] `json:"Array"`,
    export pointer: &StructAll `json:"Pointer"`,
    export interface: any `json:"Interface"`,
}

struct StructOmitZeroAll {
    export bool: boolean `json:"Bool,omitzero"`,
    export string: string `json:"String,omitzero"`,
    export bytes: [byte] `json:"Bytes,omitzero"`,
    export int: int64 `json:"Int,omitzero"`,
    export uint: uint64 `json:"Uint,omitzero"`,
    export float: float `json:"Float,omitzero"`,
    export map: {string: string} `json:"Map,omitzero"`,
    export struct_scalars: StructScalars `json:"StructScalars,omitzero"`,
    export struct_maps: StructMaps `json:"StructMaps,omitzero"`,
    export struct_slices: StructSlices `json:"StructSlices,omitzero"`,
    export slice: [string] `json:"Slice,omitzero"`,
    export array: [string; 1] `json:"Array,omitzero"`,
    export pointer: &StructOmitZeroAll `json:"Pointer,omitzero"`,
    export interface: any `json:"Interface,omitzero"`,
}

struct StructOmitZeroMethodAll {
    export value_always_zero: ValueAlwaysZero `json:"ValueAlwaysZero,omitzero"`,
    export value_never_zero: ValueNeverZero `json:"ValueNeverZero,omitzero"`,
    export pointer_always_zero: PointerAlwaysZero `json:"PointerAlwaysZero,omitzero"`,
    export pointer_never_zero: PointerNeverZero `json:"PointerNeverZero,omitzero"`,
    export pointer_value_always_zero: &ValueAlwaysZero `json:"PointerValueAlwaysZero,omitzero"`,
    export pointer_value_never_zero: &ValueNeverZero `json:"PointerValueNeverZero,omitzero"`,
    export pointer_pointer_always_zero: &PointerAlwaysZero `json:"PointerPointerAlwaysZero,omitzero"`,
    export pointer_pointer_never_zero: &PointerNeverZero `json:"PointerPointerNeverZero,omitzero"`,
    export pointer_pointer_value_always_zero: &&ValueAlwaysZero `json:"PointerPointerValueAlwaysZero,omitzero"`,
    export pointer_pointer_value_never_zero: &&ValueNeverZero `json:"PointerPointerValueNeverZero,omitzero"`,
    export pointer_pointer_pointer_always_zero: &&PointerAlwaysZero `json:"PointerPointerPointerAlwaysZero,omitzero"`,
    export pointer_pointer_pointer_never_zero: &&PointerNeverZero `json:"PointerPointerPointerNeverZero,omitzero"`,
}

struct StructOmitZeroMethodInterfaceAll {
    export value_always_zero: IsZeroer `json:"ValueAlwaysZero,omitzero"`,
    export value_never_zero: IsZeroer `json:"ValueNeverZero,omitzero"`,
    export pointer_value_always_zero: IsZeroer `json:"PointerValueAlwaysZero,omitzero"`,
    export pointer_value_never_zero: IsZeroer `json:"PointerValueNeverZero,omitzero"`,
    export pointer_pointer_always_zero: IsZeroer `json:"PointerPointerAlwaysZero,omitzero"`,
    export pointer_pointer_never_zero: IsZeroer `json:"PointerPointerNeverZero,omitzero"`,
}

struct StructOmitEmptyAll {
    export bool: boolean `json:"Bool,omitempty"`,
    export pointer_bool: &boolean `json:"PointerBool,omitempty"`,
    export string: string `json:"String,omitempty"`,
    export string_empty: StringMarshalEmpty `json:"StringEmpty,omitempty"`,
    export string_non_empty: StringMarshalNonEmpty `json:"StringNonEmpty,omitempty"`,
    export pointer_string: &string `json:"PointerString,omitempty"`,
    export pointer_string_empty: &StringMarshalEmpty `json:"PointerStringEmpty,omitempty"`,
    export pointer_string_non_empty: &StringMarshalNonEmpty `json:"PointerStringNonEmpty,omitempty"`,
    export bytes: [byte] `json:"Bytes,omitempty"`,
    export bytes_empty: BytesMarshalEmpty `json:"BytesEmpty,omitempty"`,
    export bytes_non_empty: BytesMarshalNonEmpty `json:"BytesNonEmpty,omitempty"`,
    export pointer_bytes: &[byte] `json:"PointerBytes,omitempty"`,
    export pointer_bytes_empty: &BytesMarshalEmpty `json:"PointerBytesEmpty,omitempty"`,
    export pointer_bytes_non_empty: &BytesMarshalNonEmpty `json:"PointerBytesNonEmpty,omitempty"`,
    export float: float `json:"Float,omitempty"`,
    export pointer_float: &float `json:"PointerFloat,omitempty"`,
    export map: {string: string} `json:"Map,omitempty"`,
    export map_empty: MapMarshalEmpty `json:"MapEmpty,omitempty"`,
    export map_non_empty: MapMarshalNonEmpty `json:"MapNonEmpty,omitempty"`,
    export pointer_map: &{string: string} `json:"PointerMap,omitempty"`,
    export pointer_map_empty: &MapMarshalEmpty `json:"PointerMapEmpty,omitempty"`,
    export pointer_map_non_empty: &MapMarshalNonEmpty `json:"PointerMapNonEmpty,omitempty"`,
    export slice: [string] `json:"Slice,omitempty"`,
    export slice_empty: SliceMarshalEmpty `json:"SliceEmpty,omitempty"`,
    export slice_non_empty: SliceMarshalNonEmpty `json:"SliceNonEmpty,omitempty"`,
    export pointer_slice: &[string] `json:"PointerSlice,omitempty"`,
    export pointer_slice_empty: &SliceMarshalEmpty `json:"PointerSliceEmpty,omitempty"`,
    export pointer_slice_non_empty: &SliceMarshalNonEmpty `json:"PointerSliceNonEmpty,omitempty"`,
    export pointer: &StructOmitZeroEmptyAll `json:"Pointer,omitempty"`,
    export interface: any `json:"Interface,omitempty"`,
}

struct StructOmitZeroEmptyAll {
    export bool: boolean `json:"Bool,omitzero,omitempty"`,
    export string: string `json:"String,omitzero,omitempty"`,
    export bytes: [byte] `json:"Bytes,omitzero,omitempty"`,
    export int: int64 `json:"Int,omitzero,omitempty"`,
    export uint: uint64 `json:"Uint,omitzero,omitempty"`,
    export float: float `json:"Float,omitzero,omitempty"`,
    export map: {string: string} `json:"Map,omitzero,omitempty"`,
    export slice: [string] `json:"Slice,omitzero,omitempty"`,
    export array: [string; 1] `json:"Array,omitzero,omitempty"`,
    export pointer: &StructOmitZeroEmptyAll `json:"Pointer,omitzero,omitempty"`,
    export interface: any `json:"Interface,omitzero,omitempty"`,
}

struct StructStringifiedLegacy {
    export bool: boolean `json:"Bool,string"`,
    export string: string `json:"String,string"`,
    export int: int64 `json:"Int,string"`,
    export uint: uint64 `json:"Uint,string"`,
    export float: float `json:"Float,string"`,
    export pointer_bool: &boolean `json:"PointerBool,string"`,
    export pointer_string: &string `json:"PointerString,string"`,
    export pointer_int: &int64 `json:"PointerInt,string"`,
    export pointer_uint: &uint64 `json:"PointerUint,string"`,
    export pointer_float: &float `json:"PointerFloat,string"`,
}

struct StructStringified {
    export int: int64 `json:"Int,string"`,
    export uint: uint64 `json:"Uint,string"`,
    export float: float `json:"Float,string"`,
    export pointer_int: &int64 `json:"PointerInt,string"`,
    export pointer_uint: &uint64 `json:"PointerUint,string"`,
    export pointer_float: &float `json:"PointerFloat,string"`,
}

struct StructStringifiedBool {
    export bool: boolean `json:"Bool,string"`,
}

struct StructStringifiedString {
    export string: string `json:"String,string"`,
}

struct StructStringifiedBytes {
    export bytes: [byte] `json:"Bytes,string"`,
}

struct StructStringifiedMap {
    export map: {string: string} `json:"Map,string"`,
}

struct StructStringifiedSlice {
    export slice: [string] `json:"Slice,string"`,
}

struct StructStringifiedArray {
    export array: [string; 1] `json:"Array,string"`,
}

struct StructStringifiedStruct {
    export struct: StructAll `json:"Struct,string"`,
}

struct StructStringifiedPointer {
    export pointer: &StructAll `json:"Pointer,string"`,
}

struct StructStringifiedPointerPointerInt {
    export pointer: &&integer `json:"Pointer,string"`,
}

struct StructStringifiedInterface {
    export interface: any `json:"Interface,string"`,
}

struct StructFormatBytes {
    export base16: [byte] `json:"Base16,format:base16"`,
    export base32: [byte] `json:"Base32,format:base32"`,
    export base32_hex: [byte] `json:"Base32Hex,format:base32hex"`,
    export base64: [byte] `json:"Base64,format:base64"`,
    export base64_url: [byte] `json:"Base64URL,format:base64url"`,
    export array: [byte] `json:"Array,format:array"`,
}

struct StructFormatArrayBytes {
    export base16: [byte; 4] `json:"Base16,format:base16"`,
    export base32: [byte; 4] `json:"Base32,format:base32"`,
    export base32_hex: [byte; 4] `json:"Base32Hex,format:base32hex"`,
    export base64: [byte; 4] `json:"Base64,format:base64"`,
    export base64_url: [byte; 4] `json:"Base64URL,format:base64url"`,
    export array: [byte; 4] `json:"Array,format:array"`,
    export default: [byte; 4] `json:"Default"`,
}

struct StructFormatFloats {
    export non_finite: float `json:"NonFinite,format:nonfinite"`,
    export pointer_non_finite: &float `json:"PointerNonFinite,format:nonfinite"`,
}

struct StructFormatMaps {
    export emit_null: {string: string} `json:"EmitNull,format:emitnull"`,
    export pointer_emit_null: &{string: string} `json:"PointerEmitNull,format:emitnull"`,
    export emit_empty: {string: string} `json:"EmitEmpty,format:emitempty"`,
    export pointer_emit_empty: &{string: string} `json:"PointerEmitEmpty,format:emitempty"`,
    export emit_default: {string: string} `json:"EmitDefault"`,
    export pointer_emit_default: &{string: string} `json:"PointerEmitDefault"`,
}

struct StructFormatSlices {
    export emit_null: [string] `json:"EmitNull,format:emitnull"`,
    export pointer_emit_null: &[string] `json:"PointerEmitNull,format:emitnull"`,
    export emit_empty: [string] `json:"EmitEmpty,format:emitempty"`,
    export pointer_emit_empty: &[string] `json:"PointerEmitEmpty,format:emitempty"`,
    export emit_default: [string] `json:"EmitDefault"`,
    export pointer_emit_default: &[string] `json:"PointerEmitDefault"`,
}

struct StructFormatInvalid {
    export bool: boolean `json:"Bool,omitzero,format:invalid"`,
    export string: string `json:"String,omitzero,format:invalid"`,
    export bytes: [byte] `json:"Bytes,omitzero,format:invalid"`,
    export int: int64 `json:"Int,omitzero,format:invalid"`,
    export uint: uint64 `json:"Uint,omitzero,format:invalid"`,
    export float: float `json:"Float,omitzero,format:invalid"`,
    export map: {string: string} `json:"Map,omitzero,format:invalid"`,
    export struct: StructAll `json:"Struct,omitzero,format:invalid"`,
    export slice: [string] `json:"Slice,omitzero,format:invalid"`,
    export array: [string; 1] `json:"Array,omitzero,format:invalid"`,
    export interface: any `json:"Interface,omitzero,format:invalid"`,
}

struct StructDurationFormat {
    export d1: time::Duration `json:"D1,format:units"`,
    export d2: time::Duration `json:"D2,format:units"`,
    export d3: time::Duration `json:"D3,format:sec"`,
    export d4: time::Duration `json:"D4,string,format:sec"`,
    export d5: time::Duration `json:"D5,format:milli"`,
    export d6: time::Duration `json:"D6,string,format:milli"`,
    export d7: time::Duration `json:"D7,format:micro"`,
    export d8: time::Duration `json:"D8,string,format:micro"`,
    export d9: time::Duration `json:"D9,format:nano"`,
    export d10: time::Duration `json:"D10,string,format:nano"`,
    export d11: time::Duration `json:"D11,format:iso8601"`,
}

struct StructTimeFormat {
    export t1: time::Time `json:"T1"`,
    export t2: time::Time `json:"T2,format:ANSIC"`,
    export t3: time::Time `json:"T3,format:UnixDate"`,
    export t4: time::Time `json:"T4,format:RubyDate"`,
    export t5: time::Time `json:"T5,format:RFC822"`,
    export t6: time::Time `json:"T6,format:RFC822Z"`,
    export t7: time::Time `json:"T7,format:RFC850"`,
    export t8: time::Time `json:"T8,format:RFC1123"`,
    export t9: time::Time `json:"T9,format:RFC1123Z"`,
    export t10: time::Time `json:"T10,format:RFC3339"`,
    export t11: time::Time `json:"T11,format:RFC3339Nano"`,
    export t12: time::Time `json:"T12,format:Kitchen"`,
    export t13: time::Time `json:"T13,format:Stamp"`,
    export t14: time::Time `json:"T14,format:StampMilli"`,
    export t15: time::Time `json:"T15,format:StampMicro"`,
    export t16: time::Time `json:"T16,format:StampNano"`,
    export t17: time::Time `json:"T17,format:DateTime"`,
    export t18: time::Time `json:"T18,format:DateOnly"`,
    export t19: time::Time `json:"T19,format:TimeOnly"`,
    export t20: time::Time `json:"T20,format:'2006-01-02'"`,
    export t21: time::Time `json:"T21,format:'\"weird\"2006'"`,
    export t22: time::Time `json:"T22,format:unix"`,
    export t23: time::Time `json:"T23,string,format:unix"`,
    export t24: time::Time `json:"T24,format:unixmilli"`,
    export t25: time::Time `json:"T25,string,format:unixmilli"`,
    export t26: time::Time `json:"T26,format:unixmicro"`,
    export t27: time::Time `json:"T27,string,format:unixmicro"`,
    export t28: time::Time `json:"T28,format:unixnano"`,
    export t29: time::Time `json:"T29,string,format:unixnano"`,
}

struct StructTimeFormatStringInvalid {
    export t: time::Time `json:"T,string,format:RFC3339"`,
}

struct StructEmbedded {
    export x: StructEmbeddedL1 `json:",embed"`,
    export &StructEmbed2,
}

struct StructEmbeddedL1 {
    export x: &StructEmbeddedL2 `json:",embed"`,
    export StructEmbed1 `json:",embed"`,
}

struct StructEmbeddedL2 {
    export a: string `json:"A"`,
    export b: string `json:"B"`,
    export c: string `json:"C"`,
}

export struct StructEmbed1 {
    export c: string `json:"C"`,
    export d: string `json:"D"`,
    export e: string `json:"E"`,
}

export struct StructEmbed2 {
    export e: string `json:"E"`,
    export f: string `json:"F"`,
    export g: string `json:"G"`,
}

struct StructEmbedTextValue {
    export a: integer `json:"A,omitzero"`,
    export x: jsontext::Value `json:",embed"`,
    export b: integer `json:"B,omitzero"`,
}

struct StructEmbedPointerTextValue {
    export a: integer `json:"A,omitzero"`,
    export x: &jsontext::Value `json:",embed"`,
    export b: integer `json:"B,omitzero"`,
}

struct StructEmbedPointerEmbedTextValue {
    export x: &struct { export a: integer `json:"A"`, export x: jsontext::Value `json:",embed"` } `json:",embed"`,
}

struct StructEmbedEmbedPointerTextValue {
    export x: struct { export x: &jsontext::Value `json:",embed"` } `json:",embed"`,
}

struct StructEmbedMapStringAny {
    export a: integer `json:"A,omitzero"`,
    export x: JsonObject `json:",embed"`,
    export b: integer `json:"B,omitzero"`,
}

struct StructEmbedPointerMapStringAny {
    export a: integer `json:"A,omitzero"`,
    export x: &JsonObject `json:",embed"`,
    export b: integer `json:"B,omitzero"`,
}

struct StructEmbedPointerEmbedMapStringAny {
    export x: &struct { export a: integer `json:"A"`, export x: JsonObject `json:",embed"` } `json:",embed"`,
}

struct StructEmbedEmbedPointerMapStringAny {
    export x: struct { export x: &JsonObject `json:",embed"` } `json:",embed"`,
}

struct StructEmbedMapStringInt {
    export x: {string: integer} `json:",embed"`,
}

struct StructEmbedMapNamedStringInt {
    export x: {NamedString_inner: integer} `json:",embed"`,
}

struct StructEmbedMapNamedStringAny {
    export a: integer `json:"A,omitzero"`,
    export x: {NamedString_inner: any} `json:",embed"`,
    export b: integer `json:"B,omitzero"`,
}

struct StructNoCaseEmbedTextValue {
    export aaa: string `json:"AAA,omitempty,case:strict"`,
    export aa_b: string `json:"AA_b,omitempty"`,
    export aa_a: string `json:"AaA,omitempty,case:ignore"`,
    export a_aa: string `json:"AAa,omitempty,case:ignore"`,
    export aaa_2: string `json:"Aaa,omitempty"`,
    export x: jsontext::Value `json:",embed"`,
}

struct StructNoCaseEmbedMapStringAny {
    export aaa: string `json:"AAA,omitempty"`,
    export aa_a: string `json:"AaA,omitempty,case:ignore"`,
    export a_aa: string `json:"AAa,omitempty,case:ignore"`,
    export aaa_2: string `json:"Aaa,omitempty"`,
    export x: JsonObject `json:",embed"`,
}

struct AllMethods {
    method: string,
    value: [byte],
}

struct AllMethodsExceptJSONv2 {
    all_methods: AllMethods,
    export marshal_json_to: struct {} `json:"MarshalJSONTo"`,
    export unmarshal_json_from: struct {} `json:"UnmarshalJSONFrom"`,
}

export function (self_recv: &AllMethodsExceptJSONv2).marshal_json() -> ([byte], Error) {
    return self_recv.all_methods.marshal_json()
}

export function (self_recv: &AllMethodsExceptJSONv2).marshal_text() -> ([byte], Error) {
    return self_recv.all_methods.marshal_text()
}

export function (self_recv: &AllMethodsExceptJSONv2).unmarshal_json(val: [byte]) -> Error {
    return self_recv.all_methods.unmarshal_json(val)
}

export function (self_recv: &AllMethodsExceptJSONv2).unmarshal_text(val: [byte]) -> Error {
    return self_recv.all_methods.unmarshal_text(val)
}

struct AllMethodsExceptJSONv1 {
    all_methods: AllMethods,
    export marshal_json: struct {} `json:"MarshalJSON"`,
    export unmarshal_json: struct {} `json:"UnmarshalJSON"`,
}

export function (self_recv: &AllMethodsExceptJSONv1).marshal_json_to(enc: &jsontext::Encoder) -> Error {
    return self_recv.all_methods.marshal_json_to(enc)
}

export function (self_recv: &AllMethodsExceptJSONv1).marshal_text() -> ([byte], Error) {
    return self_recv.all_methods.marshal_text()
}

export function (self_recv: &AllMethodsExceptJSONv1).unmarshal_json_from(dec: &jsontext::Decoder) -> Error {
    return self_recv.all_methods.unmarshal_json_from(dec)
}

export function (self_recv: &AllMethodsExceptJSONv1).unmarshal_text(val: [byte]) -> Error {
    return self_recv.all_methods.unmarshal_text(val)
}

struct AllMethodsExceptText {
    all_methods: AllMethods,
    export marshal_text: struct {} `json:"MarshalText"`,
    export unmarshal_text: struct {} `json:"UnmarshalText"`,
}

export function (self_recv: &AllMethodsExceptText).marshal_json() -> ([byte], Error) {
    return self_recv.all_methods.marshal_json()
}

export function (self_recv: &AllMethodsExceptText).marshal_json_to(enc: &jsontext::Encoder) -> Error {
    return self_recv.all_methods.marshal_json_to(enc)
}

export function (self_recv: &AllMethodsExceptText).unmarshal_json(val: [byte]) -> Error {
    return self_recv.all_methods.unmarshal_json(val)
}

export function (self_recv: &AllMethodsExceptText).unmarshal_json_from(dec: &jsontext::Decoder) -> Error {
    return self_recv.all_methods.unmarshal_json_from(dec)
}

struct OnlyMethodJSONv2 {
    all_methods: AllMethods,
    export marshal_json: struct {} `json:"MarshalJSON"`,
    export unmarshal_json: struct {} `json:"UnmarshalJSON"`,
    export marshal_text: struct {} `json:"MarshalText"`,
    export unmarshal_text: struct {} `json:"UnmarshalText"`,
}

export function (self_recv: &OnlyMethodJSONv2).marshal_json_to(enc: &jsontext::Encoder) -> Error {
    return self_recv.all_methods.marshal_json_to(enc)
}

export function (self_recv: &OnlyMethodJSONv2).unmarshal_json_from(dec: &jsontext::Decoder) -> Error {
    return self_recv.all_methods.unmarshal_json_from(dec)
}

struct OnlyMethodJSONv1 {
    all_methods: AllMethods,
    export marshal_json_to: struct {} `json:"MarshalJSONTo"`,
    export unmarshal_json_from: struct {} `json:"UnmarshalJSONFrom"`,
    export marshal_text: struct {} `json:"MarshalText"`,
    export unmarshal_text: struct {} `json:"UnmarshalText"`,
}

export function (self_recv: &OnlyMethodJSONv1).marshal_json() -> ([byte], Error) {
    return self_recv.all_methods.marshal_json()
}

export function (self_recv: &OnlyMethodJSONv1).unmarshal_json(val: [byte]) -> Error {
    return self_recv.all_methods.unmarshal_json(val)
}

struct OnlyMethodText {
    all_methods: AllMethods,
    export marshal_json_to: struct {} `json:"MarshalJSONTo"`,
    export unmarshal_json_from: struct {} `json:"UnmarshalJSONFrom"`,
    export marshal_json: struct {} `json:"MarshalJSON"`,
    export unmarshal_json: struct {} `json:"UnmarshalJSON"`,
}

export function (self_recv: &OnlyMethodText).marshal_text() -> ([byte], Error) {
    return self_recv.all_methods.marshal_text()
}

export function (self_recv: &OnlyMethodText).unmarshal_text(val: [byte]) -> Error {
    return self_recv.all_methods.unmarshal_text(val)
}

type UnsupportedMethodJSONv2 = {string: integer}

struct StructMethodJSONv2 {
    value: string,
}

struct StructMethodJSONv1 {
    value: string,
}

struct StructMethodText {
    value: string,
}

type MarshalJSONv2Func = (&jsontext::Encoder) -> Error

type MarshalJSONv1Func = () -> ([byte], Error)

type AppendTextFunc = ([byte]) -> ([byte], Error)

type MarshalTextFunc = () -> ([byte], Error)

type UnmarshalJSONv2Func = (&jsontext::Decoder) -> Error

type UnmarshalJSONv1Func = ([byte]) -> Error

type UnmarshalTextFunc = ([byte]) -> Error

type NocaseString = string

type StringMarshalEmpty = string

type StringMarshalNonEmpty = string

type BytesMarshalEmpty = [byte]

type BytesMarshalNonEmpty = [byte]

type MapMarshalEmpty = {string: string}

type MapMarshalNonEmpty = {string: string}

type SliceMarshalEmpty = [string]

type SliceMarshalNonEmpty = [string]

type ValueAlwaysZero = string

type ValueNeverZero = string

type PointerAlwaysZero = string

type PointerNeverZero = string

struct ValueStringer {}

struct PointerStringer {}

struct CyclicA {
    export b1: CyclicB `json:",embed"`,
    export b2: CyclicB `json:",embed"`,
}

struct CyclicB {
    export f: integer `json:"F"`,
    export a: &CyclicA `json:",embed"`,
}

export function (StructUnexportedEmbeddedMethodTag).marshal_text() {
}

export function (StructUnexportedEmbeddedMethodTag).append_text() {
}

export function (p: &AllMethods).marshal_json_to(mutable enc: &jsontext::Encoder) -> Error {
    {
        let got = "MarshalJSONTo"
        let want = p.method
        if got != want {
            return fmt::errorf("called wrong method: got %v, want %v", got, want)
        }
    }
    return enc.write_value(p.value)
}

export function (p: &AllMethods).marshal_json() -> ([byte], Error) {
    {
        let got = "MarshalJSON"
        let want = p.method
        if got != want {
            return (nil, fmt::errorf("called wrong method: got %v, want %v", got, want))
        }
    }
    return (p.value, nil)
}

export function (p: &AllMethods).marshal_text() -> ([byte], Error) {
    {
        let got = "MarshalText"
        let want = p.method
        if got != want {
            return (nil, fmt::errorf("called wrong method: got %v, want %v", got, want))
        }
    }
    return (p.value, nil)
}

export function (mutable p: &AllMethods).unmarshal_json_from(mutable dec: &jsontext::Decoder) -> Error {
    p.method = "UnmarshalJSONFrom"
    let (val, err) = dec.read_value()
    p.value = val
    return err
}

export function (mutable p: &AllMethods).unmarshal_json(val: [byte]) -> Error {
    p.method = "UnmarshalJSON"
    p.value = val
    return nil
}

export function (mutable p: &AllMethods).unmarshal_text(val: [byte]) -> Error {
    p.method = "UnmarshalText"
    p.value = val
    return nil
}

export function (mutable s: &UnsupportedMethodJSONv2).marshal_json_to(enc: &jsontext::Encoder) -> Error {
    (*s)["called"] += 1
    return errors::err_unsupported
}

export function (mutable s: &UnsupportedMethodJSONv2).unmarshal_json_from(dec: &jsontext::Decoder) -> Error {
    (*s)["called"] += 1
    return errors::err_unsupported
}

export function (s: StructMethodJSONv2).marshal_json_to(mutable enc: &jsontext::Encoder) -> Error {
    return enc.write_token(jsontext::string_val(s.value))
}

export function (mutable s: &StructMethodJSONv2).unmarshal_json_from(mutable dec: &jsontext::Decoder) -> Error {
    let (tok, err) = dec.read_token()
    if err != nil {
        return err
    }
    {
        let k = tok.kind()
        if k != '"' {
            return eu(nil).with_type(k, t<StructMethodJSONv2>())
        }
    }
    s.value = tok.string()
    return nil
}

export function (s: StructMethodJSONv1).marshal_json() -> ([byte], Error) {
    return jsontext::append_quote(nil, s.value)
}

export function (mutable s: &StructMethodJSONv1).unmarshal_json(mutable b: [byte]) -> Error {
    {
        let k = (b as jsontext::Value).kind()
        if k != '"' {
            return eu(nil).with_type(k, t<StructMethodJSONv1>())
        }
    }
    (b, _) = jsontext::append_unquote(nil, b)
    s.value = b as string
    return nil
}

export function (s: StructMethodText).marshal_text() -> ([byte], Error) {
    return (s.value as [byte], nil)
}

export function (mutable s: &StructMethodText).unmarshal_text(b: [byte]) -> Error {
    s.value = b as string
    return nil
}

export function (f: MarshalJSONv2Func).marshal_json_to(enc: &jsontext::Encoder) -> Error {
    return f(enc)
}

export function (f: MarshalJSONv1Func).marshal_json() -> ([byte], Error) {
    return f()
}

export function (f: AppendTextFunc).append_text(b: [byte]) -> ([byte], Error) {
    return f(b)
}

export function (f: MarshalTextFunc).marshal_text() -> ([byte], Error) {
    return f()
}

export function (f: UnmarshalJSONv2Func).unmarshal_json_from(dec: &jsontext::Decoder) -> Error {
    return f(dec)
}

export function (f: UnmarshalJSONv1Func).unmarshal_json(b: [byte]) -> Error {
    return f(b)
}

export function (f: UnmarshalTextFunc).unmarshal_text(b: [byte]) -> Error {
    return f(b)
}

export function (k: NocaseString).marshal_text() -> ([byte], Error) {
    return (strings::to_lower(k as string) as [byte], nil)
}

export function (mutable k: &NocaseString).unmarshal_text(b: [byte]) -> Error {
    *k = strings::to_lower(b as string) as NocaseString
    return nil
}

export function (StringMarshalEmpty).marshal_json() -> ([byte], Error) {
    return ("\"\"" as [byte], nil)
}

export function (StringMarshalNonEmpty).marshal_json() -> ([byte], Error) {
    return ("\"value\"" as [byte], nil)
}

export function (BytesMarshalEmpty).marshal_json() -> ([byte], Error) {
    return ("[]" as [byte], nil)
}

export function (BytesMarshalNonEmpty).marshal_json() -> ([byte], Error) {
    return ("[\"value\"]" as [byte], nil)
}

export function (MapMarshalEmpty).marshal_json() -> ([byte], Error) {
    return ("{}" as [byte], nil)
}

export function (MapMarshalNonEmpty).marshal_json() -> ([byte], Error) {
    return ("{\"key\":\"value\"}" as [byte], nil)
}

export function (SliceMarshalEmpty).marshal_json() -> ([byte], Error) {
    return ("[]" as [byte], nil)
}

export function (SliceMarshalNonEmpty).marshal_json() -> ([byte], Error) {
    return ("[\"value\"]" as [byte], nil)
}

export function (ValueAlwaysZero).is_zero() -> boolean {
    return true
}

export function (ValueNeverZero).is_zero() -> boolean {
    return false
}

export function (&PointerAlwaysZero).is_zero() -> boolean {
    return true
}

export function (&PointerNeverZero).is_zero() -> boolean {
    return false
}

export function (ValueStringer).string() -> string {
    return ""
}

export function (&PointerStringer).string() -> string {
    return ""
}

function addr<T>(mutable v: T) -> &T {
    return &v
}

function must_parse_time(layout: string, value: string) -> time::Time {
    let (t, err) = time::parse(layout, value)
    if err != nil {
        panic(err)
    }
    return t
}

// invalid_format_option is an option where the Format field is set,
// but jsonflags.FormatTag has been cleared. In such a case,
// the Format field should be ignored.
let invalid_format_option = &jsonopts::Struct { arshal_values: jsonopts::ArshalValues { format: "invalid" } }

export function test_marshal(mutable t_1: &testing::T) {
    let tests: [struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean }] = [struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Nil"), in: nil, want: "null" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Bools"), in: ([boolean]) { false, true }, want: "[false,true]" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Bools/Named"), in: ([NamedBool]) { false, true }, want: "[false,true]" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Bools/NotStringified"),
        opts: [stringify_numbers(true)],
        in: ([boolean]) { false, true },
        want: "[false,true]",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Bools/StringifiedBool/False"),
        opts: [jsonflags::STRING_TAG | jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in: false,
        want: "\"false\"",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Bools/StringifiedBool/True"),
        opts: [jsonflags::STRING_TAG | jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in: true,
        want: "\"true\"",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Bools/IgnoreInvalidFormat"),
        opts: [invalid_format_option],
        in: true,
        want: "true",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Strings"), in: ([string]) { "", "hello", "世界" }, want: "[\"\",\"hello\",\"世界\"]" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Strings/Named"), in: ([NamedString_inner]) { "", "hello", "世界" }, want: "[\"\",\"hello\",\"世界\"]" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Strings/StringifiedString"),
        opts: [jsonflags::STRING_TAG | jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in: "hello",
        want: "\"\\\"hello\\\"\"",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Strings/IgnoreInvalidFormat"),
        opts: [invalid_format_option],
        in: "string",
        want: "\"string\"",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Bytes"), in: ([[byte]]) { nil, ([byte])::with_length(0), [1], [1, 2], [1, 2, 3] }, want: "[\"\",\"\",\"AQ==\",\"AQI=\",\"AQID\"]" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Bytes/FormatNilSliceAsNull"),
        opts: [format_nil_slice_as_null(true)],
        in: ([[byte]]) { nil, ([byte])::with_length(0) },
        want: "[null,\"\"]",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Bytes/Large"), in: "the quick brown fox jumped over the lazy dog and ate the homework that I spent so much time on." as [byte], want: "\"dGhlIHF1aWNrIGJyb3duIGZveCBqdW1wZWQgb3ZlciB0aGUgbGF6eSBkb2cgYW5kIGF0ZSB0aGUgaG9tZXdvcmsgdGhhdCBJIHNwZW50IHNvIG11Y2ggdGltZSBvbi4=\"" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Bytes/Named"), in: ([NamedBytes]) { nil, NamedBytes::with_length(0), NamedBytes { 1 }, NamedBytes { 1, 2 }, NamedBytes { 1, 2, 3 } }, want: "[\"\",\"\",\"AQ==\",\"AQI=\",\"AQID\"]" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Bytes/NotStringified"),
        opts: [stringify_numbers(true)],
        in: ([[byte]]) { nil, ([byte])::with_length(0), [1], [1, 2], [1, 2, 3] },
        want: "[\"\",\"\",\"AQ==\",\"AQI=\",\"AQID\"]",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Bytes/Invariant"), in: ([[NamedByte]]) { nil, ([NamedByte])::with_length(0), [1], [1, 2], [1, 2, 3] }, want: "[[],[],[1],[1,2],[1,2,3]]" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Bytes/ByteArray"), in: ([byte; 5]) { 'h', 'e', 'l', 'l', 'o' }, want: "\"aGVsbG8=\"" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Bytes/NamedByteArray"), in: ([NamedByte; 5]) { 'h', 'e', 'l', 'l', 'o' }, want: "[104,101,108,108,111]" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Bytes/IgnoreInvalidFormat"),
        opts: [invalid_format_option],
        in: "hello" as [byte],
        want: "\"aGVsbG8=\"",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Ints"), in: ([any]) { 0 as integer, math::MIN_INT8 as int8, math::MIN_INT16 as int16, math::MIN_INT32 as int32, math::MIN_INT64 as int64, (-6464) as NamedInt64 }, want: "[0,-128,-32768,-2147483648,-9223372036854775808,-6464]" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Ints/Stringified"),
        opts: [stringify_numbers(true)],
        in: ([any]) { 0 as integer, math::MIN_INT8 as int8, math::MIN_INT16 as int16, math::MIN_INT32 as int32, math::MIN_INT64 as int64, (-6464) as NamedInt64 },
        want: "[\"0\",\"-128\",\"-32768\",\"-2147483648\",\"-9223372036854775808\",\"-6464\"]",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Ints/IgnoreInvalidFormat"),
        opts: [invalid_format_option],
        in: 0 as integer,
        want: "0",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Uints"), in: ([any]) { 0 as uint, math::MAX_UINT8 as uint8, math::MAX_UINT16 as uint16, math::MAX_UINT32 as uint32, math::MAX_UINT64 as uint64, 6464 as NamedUint64, 1234 as uintptr }, want: "[0,255,65535,4294967295,18446744073709551615,6464,1234]" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Uints/Stringified"),
        opts: [stringify_numbers(true)],
        in: ([any]) { 0 as uint, math::MAX_UINT8 as uint8, math::MAX_UINT16 as uint16, math::MAX_UINT32 as uint32, math::MAX_UINT64 as uint64, 6464 as NamedUint64 },
        want: "[\"0\",\"255\",\"65535\",\"4294967295\",\"18446744073709551615\",\"6464\"]",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Uints/IgnoreInvalidFormat"),
        opts: [invalid_format_option],
        in: 0 as uint,
        want: "0",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Floats"), in: ([any]) { math::MAX_FLOAT32 as float32, math::MAX_FLOAT64 as float, 64.64 as NamedFloat64 }, want: "[3.4028235e+38,1.7976931348623157e+308,64.64]" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Floats/Stringified"),
        opts: [stringify_numbers(true)],
        in: ([any]) { math::MAX_FLOAT32 as float32, math::MAX_FLOAT64 as float, 64.64 as NamedFloat64 },
        want: "[\"3.4028235e+38\",\"1.7976931348623157e+308\",\"64.64\"]",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Floats/Invalid/NaN"),
        opts: [stringify_numbers(true)],
        in: math::nan(),
        want_err: em(fmt::errorf("unsupported value: %v", math::nan())).with_type(0, float64_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Floats/Invalid/PositiveInfinity"), in: math::inf(+1), want_err: em(fmt::errorf("unsupported value: %v", math::inf(+1))).with_type(0, float64_type) }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Floats/Invalid/NegativeInfinity"), in: math::inf(-1), want_err: em(fmt::errorf("unsupported value: %v", math::inf(-1))).with_type(0, float64_type) }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Floats/IgnoreInvalidFormat"),
        opts: [invalid_format_option],
        in: 0 as float,
        want: "0",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Maps/InvalidKey/Bool"),
        in: ({boolean: string}) { false: "value" },
        want: "{",
        want_err: em(new_non_string_name_error(len64("{"), "")).with_pos("{", "").with_type(0, bool_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Maps/InvalidKey/NamedBool"),
        in: ({NamedBool: string}) { false: "value" },
        want: "{",
        want_err: em(new_non_string_name_error(len64("{"), "")).with_pos("{", "").with_type(0, t<NamedBool>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Maps/InvalidKey/Array"),
        in: ({[string; 1]: string}) { ([string; 1]) { "key" }: "value" },
        want: "{",
        want_err: em(new_non_string_name_error(len64("{"), "")).with_pos("{", "").with_type(0, t<[string; 1]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Maps/InvalidKey/Channel"),
        in: ({Channel<string>: string}) { Channel<string>::new(): "value" },
        want: "{",
        want_err: em(nil).with_pos("{", "").with_type(0, t<Channel<string>>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Maps/ValidKey/Int"),
        in: ({int64: string}) { math::MIN_INT64: "MinInt64", 0: "Zero", math::MAX_INT64: "MaxInt64" },
        canonicalize: true,
        want: "{\"-9223372036854775808\":\"MinInt64\",\"0\":\"Zero\",\"9223372036854775807\":\"MaxInt64\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Maps/ValidKey/PointerInt"),
        in: ({&int64: string}) {
            addr(math::MIN_INT64 as int64): "MinInt64",
            addr(0 as int64): "Zero",
            addr(math::MAX_INT64 as int64): "MaxInt64",
        },
        canonicalize: true,
        want: "{\"-9223372036854775808\":\"MinInt64\",\"0\":\"Zero\",\"9223372036854775807\":\"MaxInt64\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Maps/DuplicateName/PointerInt"),
        in: ({&int64: string}) { addr(0 as int64): "0", addr(0 as int64): "0" },
        canonicalize: true,
        want: "{\"0\":\"0\"",
        want_err: new_duplicate_name_error("", "\"0\"" as [byte], len64("{\"0\":\"0\",")),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Maps/ValidKey/NamedInt"),
        in: ({NamedInt64: string}) { math::MIN_INT64: "MinInt64", 0: "Zero", math::MAX_INT64: "MaxInt64" },
        canonicalize: true,
        want: "{\"-9223372036854775808\":\"MinInt64\",\"0\":\"Zero\",\"9223372036854775807\":\"MaxInt64\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Maps/ValidKey/Uint"),
        in: ({uint64: string}) { 0: "Zero", math::MAX_UINT64: "MaxUint64" },
        canonicalize: true,
        want: "{\"0\":\"Zero\",\"18446744073709551615\":\"MaxUint64\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Maps/ValidKey/NamedUint"),
        in: ({NamedUint64: string}) { 0: "Zero", math::MAX_UINT64: "MaxUint64" },
        canonicalize: true,
        want: "{\"0\":\"Zero\",\"18446744073709551615\":\"MaxUint64\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Maps/ValidKey/Float"), in: ({float: string}) { 3.14159: "value" }, want: "{\"3.14159\":\"value\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Maps/InvalidKey/Float/NaN"),
        in: ({float: string}) { math::nan(): "NaN", math::nan(): "NaN" },
        want: "{",
        want_err: em(errors::new("unsupported value: NaN")).with_pos("{", "").with_type(0, float64_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Maps/ValidKey/Interface"),
        in: ({any: any}) {
            "key": "key",
            (-64) as NamedInt64: (-32) as int32,
            (+64) as NamedUint64: (+32) as uint32,
            64.64 as NamedFloat64: 32.32 as float32,
        },
        canonicalize: true,
        want: "{\"-64\":-32,\"64\":32,\"64.64\":32.32,\"key\":\"key\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Maps/DuplicateName/String/AllowInvalidUTF8+AllowDuplicateNames"),
        opts: [jsontext::allow_invalid_utf8(true), jsontext::allow_duplicate_names(true)],
        in: ({string: string}) { "\x80": "", "\x81": "" },
        want: "{\"�\":\"\",\"�\":\"\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Maps/DuplicateName/String/AllowInvalidUTF8"),
        opts: [jsontext::allow_invalid_utf8(true)],
        in: ({string: string}) { "\x80": "", "\x81": "" },
        want: "{\"�\":\"\"",
        want_err: new_duplicate_name_error("", "\"�\"" as [byte], len64("{\"�\":\"\",")),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Maps/DuplicateName/NoCaseString/AllowDuplicateNames"),
        opts: [jsontext::allow_duplicate_names(true)],
        in: ({NocaseString: string}) { "hello": "", "HELLO": "" },
        want: "{\"hello\":\"\",\"hello\":\"\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Maps/DuplicateName/NoCaseString"),
        in: ({NocaseString: string}) { "hello": "", "HELLO": "" },
        want: "{\"hello\":\"\"",
        want_err: em(new_duplicate_name_error("", "\"hello\"" as [byte], len64("{\"hello\":\"\","))).with_pos("{\"hello\":\"\",", "").with_type(0, t<NocaseString>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Maps/DuplicateName/NaNs/Deterministic+AllowDuplicateNames"),
        opts: [with_marshalers(marshal_func(function(v: float) -> ([byte], Error) {
            return ("\"NaN\"" as [byte], nil)
        })), deterministic(true), jsontext::allow_duplicate_names(true)],
        in: ({float: string}) { math::nan(): "NaN", math::nan(): "NaN" },
        want: "{\"NaN\":\"NaN\",\"NaN\":\"NaN\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Maps/InvalidValue/Channel"),
        in: ({string: Channel<string>}) { "key": nil },
        want: "{\"key\"",
        want_err: em(nil).with_pos("{\"key\":", "/key").with_type(0, t<Channel<string>>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Maps/String/Deterministic"),
        opts: [deterministic(true)],
        in: ({string: integer}) { "a": 0, "b": 1, "c": 2 },
        want: "{\"a\":0,\"b\":1,\"c\":2}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Maps/String/Deterministic+AllowInvalidUTF8+RejectDuplicateNames"),
        opts: [deterministic(true), jsontext::allow_invalid_utf8(true), jsontext::allow_duplicate_names(false)],
        in: ({string: integer}) { "\xff": 0, "\xfe": 1 },
        want: "{\"�\":1",
        want_err: new_duplicate_name_error("", "\"�\"" as [byte], len64("{\"�\":1,")),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Maps/String/Deterministic+AllowInvalidUTF8+AllowDuplicateNames"),
        opts: [deterministic(true), jsontext::allow_invalid_utf8(true), jsontext::allow_duplicate_names(true)],
        in: ({string: integer}) { "\xff": 0, "\xfe": 1 },
        want: "{\"�\":1,\"�\":0}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Maps/String/Deterministic+MarshalFuncs"),
        opts: [deterministic(true), with_marshalers(marshal_to_func(function(mutable enc: &jsontext::Encoder, v: string) -> Error {
            {
                let p = enc.stack_pointer()
                if p != "/X" {
                    return fmt::errorf("invalid stack pointer: got %s, want /X", p)
                }
            }
            when v is {
                "a" => {
                    return enc.write_token(jsontext::string_val("b"))
                }
                "b" => {
                    return enc.write_token(jsontext::string_val("a"))
                }
                _ => {
                    return fmt::errorf("invalid value: %q", v)
                }
            }
        }))],
        in: ({NamedString_inner: {string: integer}}) { "X": { "a": -1, "b": 1 } },
        want: "{\"X\":{\"a\":1,\"b\":-1}}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Maps/String/Deterministic+MarshalFuncs+RejectDuplicateNames"),
        opts: [deterministic(true), with_marshalers(marshal_to_func(function(mutable enc: &jsontext::Encoder, v: string) -> Error {
            {
                let p = enc.stack_pointer()
                if p != "/X" {
                    return fmt::errorf("invalid stack pointer: got %s, want /X", p)
                }
            }
            when v is {
                "a" | "b" => {
                    return enc.write_token(jsontext::string_val("x"))
                }
                _ => {
                    return fmt::errorf("invalid value: %q", v)
                }
            }
        })), jsontext::allow_duplicate_names(false)],
        in: ({NamedString_inner: {string: integer}}) { "X": { "a": 1, "b": 1 } },
        want: "{\"X\":{\"x\":1",
        want_err: new_duplicate_name_error("/X/x", nil, len64("{\"X\":{\"x\":1,")),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Maps/String/Deterministic+MarshalFuncs+AllowDuplicateNames"),
        opts: [deterministic(true), with_marshalers(marshal_to_func(function(mutable enc: &jsontext::Encoder, v: string) -> Error {
            {
                let p = enc.stack_pointer()
                if p != "/X" {
                    return fmt::errorf("invalid stack pointer: got %s, want /0", p)
                }
            }
            when v is {
                "a" | "b" => {
                    return enc.write_token(jsontext::string_val("x"))
                }
                _ => {
                    return fmt::errorf("invalid value: %q", v)
                }
            }
        })), jsontext::allow_duplicate_names(true)],
        in: ({NamedString_inner: {string: integer}}) { "X": { "a": 1, "b": 1 } },
        want: "{\"X\":{\"x\":1,\"x\":1}}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Maps/RecursiveMap"),
        in: RecursiveMap { "fizz": { "foo": RecursiveMap::new(), "bar": nil }, "buzz": nil },
        canonicalize: true,
        want: "{\"buzz\":{},\"fizz\":{\"bar\":{},\"foo\":{}}}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Maps/CyclicMap"),
        in: function() -> RecursiveMap {
            let mutable m: RecursiveMap = { "k": nil }
            m["k"] = m
            return m
        }(),
        want: strings::repeat("{\"k\":", START_DETECTING_CYCLES_AFTER) + "{\"k\"",
        want_err: em(internal::err_cycle).with_pos(strings::repeat("{\"k\":", START_DETECTING_CYCLES_AFTER + 1), strings::repeat("/k", START_DETECTING_CYCLES_AFTER + 1) as jsontext::Pointer).with_type(0, t<RecursiveMap>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Maps/IgnoreInvalidFormat"),
        opts: [invalid_format_option],
        in: ({string: string})::new(),
        want: "{}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/Empty"), in: StructEmpty {}, want: "{}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/UnexportedIgnored"), in: StructUnexportedIgnored { ignored: "ignored" }, want: "{}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/IgnoredUnexportedEmbedded"), in: StructIgnoredUnexportedEmbedded { NamedString_inner: "ignored" }, want: "{}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/NoCase"), in: StructNoCase { aa_a_2: "AaA", a_aa: "AAa", aaa: "Aaa", aaa_2: "AAA", aa_a: "AA_A" }, want: "{\"Aaa\":\"Aaa\",\"AA_A\":\"AA_A\",\"AaA\":\"AaA\",\"AAa\":\"AAa\",\"AAA\":\"AAA\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/NoCase/MatchCaseInsensitiveNames"),
        opts: [match_case_insensitive_names(true)],
        in: StructNoCase { aa_a_2: "AaA", a_aa: "AAa", aaa: "Aaa", aaa_2: "AAA", aa_a: "AA_A" },
        want: "{\"Aaa\":\"Aaa\",\"AA_A\":\"AA_A\",\"AaA\":\"AaA\",\"AAa\":\"AAa\",\"AAA\":\"AAA\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/NoCase/MatchCaseInsensitiveNames+MatchCaseSensitiveDelimiter"),
        opts: [match_case_insensitive_names(true), jsonflags::MATCH_CASE_SENSITIVE_DELIMITER | 1],
        in: StructNoCase { aa_a_2: "AaA", a_aa: "AAa", aaa: "Aaa", aaa_2: "AAA", aa_a: "AA_A" },
        want: "{\"Aaa\":\"Aaa\",\"AA_A\":\"AA_A\",\"AaA\":\"AaA\",\"AAa\":\"AAa\",\"AAA\":\"AAA\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Normal"),
        opts: [jsontext::multiline(true)],
        in: StructAll {
            bool: true,
            string: "hello",
            bytes: [1, 2, 3],
            int: -64,
            uint: +64,
            float: 3.14159,
            map: { "key": "value" },
            struct_scalars: StructScalars { bool: true, string: "hello", bytes: [1, 2, 3], int: -64, uint: +64, float: 3.14159 },
            struct_maps: StructMaps {
                map_bool: { "": true },
                map_string: { "": "hello" },
                map_bytes: { "": [1, 2, 3] },
                map_int: { "": -64 },
                map_uint: { "": +64 },
                map_float: { "": 3.14159 },
            },
            struct_slices: StructSlices {
                slice_bool: [true],
                slice_string: ["hello"],
                slice_bytes: [[1, 2, 3]],
                slice_int: [-64],
                slice_uint: [+64],
                slice_float: [3.14159],
            },
            slice: ["fizz", "buzz"],
            array: ([string; 1]) { "goodbye" },
            pointer: &StructAll {},
            interface: nil as &StructAll,
        },
        want: "{\n\t\"Bool\": true,\n\t\"String\": \"hello\",\n\t\"Bytes\": \"AQID\",\n\t\"Int\": -64,\n\t\"Uint\": 64,\n\t\"Float\": 3.14159,\n\t\"Map\": {\n\t\t\"key\": \"value\"\n\t},\n\t\"StructScalars\": {\n\t\t\"Bool\": true,\n\t\t\"String\": \"hello\",\n\t\t\"Bytes\": \"AQID\",\n\t\t\"Int\": -64,\n\t\t\"Uint\": 64,\n\t\t\"Float\": 3.14159\n\t},\n\t\"StructMaps\": {\n\t\t\"MapBool\": {\n\t\t\t\"\": true\n\t\t},\n\t\t\"MapString\": {\n\t\t\t\"\": \"hello\"\n\t\t},\n\t\t\"MapBytes\": {\n\t\t\t\"\": \"AQID\"\n\t\t},\n\t\t\"MapInt\": {\n\t\t\t\"\": -64\n\t\t},\n\t\t\"MapUint\": {\n\t\t\t\"\": 64\n\t\t},\n\t\t\"MapFloat\": {\n\t\t\t\"\": 3.14159\n\t\t}\n\t},\n\t\"StructSlices\": {\n\t\t\"SliceBool\": [\n\t\t\ttrue\n\t\t],\n\t\t\"SliceString\": [\n\t\t\t\"hello\"\n\t\t],\n\t\t\"SliceBytes\": [\n\t\t\t\"AQID\"\n\t\t],\n\t\t\"SliceInt\": [\n\t\t\t-64\n\t\t],\n\t\t\"SliceUint\": [\n\t\t\t64\n\t\t],\n\t\t\"SliceFloat\": [\n\t\t\t3.14159\n\t\t]\n\t},\n\t\"Slice\": [\n\t\t\"fizz\",\n\t\t\"buzz\"\n\t],\n\t\"Array\": [\n\t\t\"goodbye\"\n\t],\n\t\"Pointer\": {\n\t\t\"Bool\": false,\n\t\t\"String\": \"\",\n\t\t\"Bytes\": \"\",\n\t\t\"Int\": 0,\n\t\t\"Uint\": 0,\n\t\t\"Float\": 0,\n\t\t\"Map\": {},\n\t\t\"StructScalars\": {\n\t\t\t\"Bool\": false,\n\t\t\t\"String\": \"\",\n\t\t\t\"Bytes\": \"\",\n\t\t\t\"Int\": 0,\n\t\t\t\"Uint\": 0,\n\t\t\t\"Float\": 0\n\t\t},\n\t\t\"StructMaps\": {\n\t\t\t\"MapBool\": {},\n\t\t\t\"MapString\": {},\n\t\t\t\"MapBytes\": {},\n\t\t\t\"MapInt\": {},\n\t\t\t\"MapUint\": {},\n\t\t\t\"MapFloat\": {}\n\t\t},\n\t\t\"StructSlices\": {\n\t\t\t\"SliceBool\": [],\n\t\t\t\"SliceString\": [],\n\t\t\t\"SliceBytes\": [],\n\t\t\t\"SliceInt\": [],\n\t\t\t\"SliceUint\": [],\n\t\t\t\"SliceFloat\": []\n\t\t},\n\t\t\"Slice\": [],\n\t\t\"Array\": [\n\t\t\t\"\"\n\t\t],\n\t\t\"Pointer\": null,\n\t\t\"Interface\": null\n\t},\n\t\"Interface\": null\n}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/SpaceAfterColonAndComma"),
        opts: [jsontext::space_after_colon(true), jsontext::space_after_comma(true)],
        in: StructOmitZeroAll { int: 1, uint: 1 },
        want: "{\"Int\": 1, \"Uint\": 1}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/SpaceAfterColon"),
        opts: [jsontext::space_after_colon(true)],
        in: StructOmitZeroAll { int: 1, uint: 1 },
        want: "{\"Int\": 1,\"Uint\": 1}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/SpaceAfterComma"),
        opts: [jsontext::space_after_comma(true)],
        in: StructOmitZeroAll { int: 1, uint: 1, slice: ["a", "b"] },
        want: "{\"Int\":1, \"Uint\":1, \"Slice\":[\"a\", \"b\"]}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Stringified"),
        opts: [jsontext::multiline(true)],
        in: StructStringified {
            int: -64,
            uint: +64,
            float: 3.14159,
            pointer_int: function(v: int64) -> &int64 {
                return &v
            }((-64) as int64),
            pointer_uint: function(v: uint64) -> &uint64 {
                return &v
            }((+64) as uint64),
            pointer_float: function(v: float) -> &float {
                return &v
            }(3.14159 as float),
        },
        want: "{\n\t\"Int\": \"-64\",\n\t\"Uint\": \"64\",\n\t\"Float\": \"3.14159\",\n\t\"PointerInt\": \"-64\",\n\t\"PointerUint\": \"64\",\n\t\"PointerFloat\": \"3.14159\"\n}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/LegacyStringified"),
        opts: [jsontext::multiline(true), jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in: StructStringifiedLegacy {
            bool: true,
            string: "hello",
            int: -64,
            uint: +64,
            float: 3.14159,
            pointer_bool: function(v: boolean) -> &boolean {
                return &v
            }(true),
            pointer_string: function(v: string) -> &string {
                return &v
            }("hello"),
            pointer_int: function(v: int64) -> &int64 {
                return &v
            }((-64) as int64),
            pointer_uint: function(v: uint64) -> &uint64 {
                return &v
            }((+64) as uint64),
            pointer_float: function(v: float) -> &float {
                return &v
            }(3.14159 as float),
        },
        want: "{\n\t\"Bool\": \"true\",\n\t\"String\": \"\\\"hello\\\"\",\n\t\"Int\": \"-64\",\n\t\"Uint\": \"64\",\n\t\"Float\": \"3.14159\",\n\t\"PointerBool\": \"true\",\n\t\"PointerString\": \"\\\"hello\\\"\",\n\t\"PointerInt\": \"-64\",\n\t\"PointerUint\": \"64\",\n\t\"PointerFloat\": \"3.14159\"\n}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Stringified/Invalid/Bool"),
        in: StructStringifiedBool {},
        want: "{\"Bool\"",
        want_err: em(err_invalid_string_tag).with_pos("{\"Bool\":", "/Bool").with_type(0, bool_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Stringified/Ignored/Bool"),
        opts: [jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in: StructStringifiedBool {},
        want: "{\"Bool\":false}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Stringified/Invalid/String"),
        in: StructStringifiedString {},
        want: "{\"String\"",
        want_err: em(err_invalid_string_tag).with_pos("{\"String\":", "/String").with_type(0, string_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Stringified/Ignored/String"),
        opts: [jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in: StructStringifiedString {},
        want: "{\"String\":\"\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Stringified/Invalid/Bytes"),
        in: StructStringifiedBytes {},
        want: "{\"Bytes\"",
        want_err: em(err_invalid_string_tag).with_pos("{\"Bytes\":", "/Bytes").with_type(0, bytes_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Stringified/Ignored/Bytes"),
        opts: [jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in: StructStringifiedBytes {},
        want: "{\"Bytes\":\"\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Stringified/Invalid/Map"),
        in: StructStringifiedMap {},
        want: "{\"Map\"",
        want_err: em(err_invalid_string_tag).with_pos("{\"Map\":", "/Map").with_type(0, reflect::type_for<{string: string}>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Stringified/Ignored/Map"),
        opts: [jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in: StructStringifiedMap {},
        want: "{\"Map\":{}}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Stringified/Invalid/Slice"),
        in: StructStringifiedSlice {},
        want: "{\"Slice\"",
        want_err: em(err_invalid_string_tag).with_pos("{\"Slice\":", "/Slice").with_type(0, reflect::type_for<[string]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Stringified/Ignored/Slice"),
        opts: [jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in: StructStringifiedSlice {},
        want: "{\"Slice\":[]}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Stringified/Invalid/Array"),
        in: StructStringifiedArray {},
        want: "{\"Array\"",
        want_err: em(err_invalid_string_tag).with_pos("{\"Array\":", "/Array").with_type(0, reflect::type_for<[string; 1]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Stringified/Ignored/Array"),
        opts: [jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in: StructStringifiedArray {},
        want: "{\"Array\":[\"\"]}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Stringified/Invalid/Struct"),
        in: StructStringifiedStruct {},
        want: "{\"Struct\"",
        want_err: em(err_invalid_string_tag).with_pos("{\"Struct\":", "/Struct").with_type(0, reflect::type_for<StructAll>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Stringified/Ignored/Struct"),
        opts: [jsontext::multiline(true), jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in: StructStringifiedStruct {},
        want: "{\n\t\"Struct\": {\n\t\t\"Bool\": false,\n\t\t\"String\": \"\",\n\t\t\"Bytes\": \"\",\n\t\t\"Int\": 0,\n\t\t\"Uint\": 0,\n\t\t\"Float\": 0,\n\t\t\"Map\": {},\n\t\t\"StructScalars\": {\n\t\t\t\"Bool\": false,\n\t\t\t\"String\": \"\",\n\t\t\t\"Bytes\": \"\",\n\t\t\t\"Int\": 0,\n\t\t\t\"Uint\": 0,\n\t\t\t\"Float\": 0\n\t\t},\n\t\t\"StructMaps\": {\n\t\t\t\"MapBool\": {},\n\t\t\t\"MapString\": {},\n\t\t\t\"MapBytes\": {},\n\t\t\t\"MapInt\": {},\n\t\t\t\"MapUint\": {},\n\t\t\t\"MapFloat\": {}\n\t\t},\n\t\t\"StructSlices\": {\n\t\t\t\"SliceBool\": [],\n\t\t\t\"SliceString\": [],\n\t\t\t\"SliceBytes\": [],\n\t\t\t\"SliceInt\": [],\n\t\t\t\"SliceUint\": [],\n\t\t\t\"SliceFloat\": []\n\t\t},\n\t\t\"Slice\": [],\n\t\t\"Array\": [\n\t\t\t\"\"\n\t\t],\n\t\t\"Pointer\": null,\n\t\t\"Interface\": null\n\t}\n}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/Stringified/Invalid/Pointer"), in: StructStringifiedPointer {}, want: "{\"Pointer\":null}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Stringified/Ignored/Pointer"),
        opts: [jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in: StructStringifiedPointer {},
        want: "{\"Pointer\":null}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/Stringified/PointerPointerInt"), in: StructStringifiedPointerPointerInt { pointer: function(v: &integer) -> &&integer {
        return &v
    }(function(v: integer) -> &integer {
        return &v
    }(5)) }, want: "{\"Pointer\":\"5\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Stringified/Invalid/Interface"),
        in: StructStringifiedInterface { interface: 1000 },
        want: "{\"Interface\"",
        want_err: em(err_invalid_string_tag).with_pos("{\"Interface\":", "/Interface").with_type(0, any_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Stringified/Ignored/Interface"),
        opts: [jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in: StructStringifiedInterface { interface: 1000 },
        want: "{\"Interface\":\"1000\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Invalid/Bytes"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        want: "{\"Bytes\"",
        want_err: em(err_invalid_string_tag).with_pos("{\"Bytes\":", "/Bytes").with_type(0, bytes_type),
        in: StructStringifiedBytes {},
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Ignored/Bytes"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1, jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in: StructStringifiedBytes {},
        want: "{\"Bytes\":\"\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Invalid/Map"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in: StructStringifiedMap {},
        want: "{\"Map\"",
        want_err: em(err_invalid_string_tag).with_pos("{\"Map\":", "/Map").with_type(0, reflect::type_for<{string: string}>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Ignored/Map"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1, jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in: StructStringifiedMap {},
        want: "{\"Map\":{}}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Invalid/Slice"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in: StructStringifiedSlice {},
        want: "{\"Slice\"",
        want_err: em(err_invalid_string_tag).with_pos("{\"Slice\":", "/Slice").with_type(0, reflect::type_for<[string]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Ignored/Slice"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1, jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in: StructStringifiedSlice {},
        want: "{\"Slice\":[]}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Invalid/Array"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in: StructStringifiedArray {},
        want: "{\"Array\"",
        want_err: em(err_invalid_string_tag).with_pos("{\"Array\":", "/Array").with_type(0, reflect::type_for<[string; 1]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Ignored/Array"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1, jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in: StructStringifiedArray {},
        want: "{\"Array\":[\"\"]}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Invalid/Struct"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in: StructStringifiedStruct {},
        want: "{\"Struct\"",
        want_err: em(err_invalid_string_tag).with_pos("{\"Struct\":", "/Struct").with_type(0, reflect::type_for<StructAll>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Ignored/Struct"),
        opts: [jsontext::multiline(true), jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1, jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in: StructStringifiedStruct {},
        want: "{\n\t\"Struct\": {\n\t\t\"Bool\": false,\n\t\t\"String\": \"\",\n\t\t\"Bytes\": \"\",\n\t\t\"Int\": 0,\n\t\t\"Uint\": 0,\n\t\t\"Float\": 0,\n\t\t\"Map\": {},\n\t\t\"StructScalars\": {\n\t\t\t\"Bool\": false,\n\t\t\t\"String\": \"\",\n\t\t\t\"Bytes\": \"\",\n\t\t\t\"Int\": 0,\n\t\t\t\"Uint\": 0,\n\t\t\t\"Float\": 0\n\t\t},\n\t\t\"StructMaps\": {\n\t\t\t\"MapBool\": {},\n\t\t\t\"MapString\": {},\n\t\t\t\"MapBytes\": {},\n\t\t\t\"MapInt\": {},\n\t\t\t\"MapUint\": {},\n\t\t\t\"MapFloat\": {}\n\t\t},\n\t\t\"StructSlices\": {\n\t\t\t\"SliceBool\": [],\n\t\t\t\"SliceString\": [],\n\t\t\t\"SliceBytes\": [],\n\t\t\t\"SliceInt\": [],\n\t\t\t\"SliceUint\": [],\n\t\t\t\"SliceFloat\": []\n\t\t},\n\t\t\"Slice\": [],\n\t\t\"Array\": [\n\t\t\t\"\"\n\t\t],\n\t\t\"Pointer\": null,\n\t\t\"Interface\": null\n\t}\n}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Invalid/Pointer"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in: StructStringifiedPointer { pointer: &StructAll {} },
        want: "{\"Pointer\"",
        want_err: em(err_invalid_string_tag).with_pos("{\"Pointer\":", "/Pointer").with_type(0, reflect::type_for<StructAll>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Ignored/Pointer"),
        opts: [jsontext::multiline(true), jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1, jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in: StructStringifiedPointer { pointer: &StructAll {} },
        want: "{\n\t\"Pointer\": {\n\t\t\"Bool\": false,\n\t\t\"String\": \"\",\n\t\t\"Bytes\": \"\",\n\t\t\"Int\": 0,\n\t\t\"Uint\": 0,\n\t\t\"Float\": 0,\n\t\t\"Map\": {},\n\t\t\"StructScalars\": {\n\t\t\t\"Bool\": false,\n\t\t\t\"String\": \"\",\n\t\t\t\"Bytes\": \"\",\n\t\t\t\"Int\": 0,\n\t\t\t\"Uint\": 0,\n\t\t\t\"Float\": 0\n\t\t},\n\t\t\"StructMaps\": {\n\t\t\t\"MapBool\": {},\n\t\t\t\"MapString\": {},\n\t\t\t\"MapBytes\": {},\n\t\t\t\"MapInt\": {},\n\t\t\t\"MapUint\": {},\n\t\t\t\"MapFloat\": {}\n\t\t},\n\t\t\"StructSlices\": {\n\t\t\t\"SliceBool\": [],\n\t\t\t\"SliceString\": [],\n\t\t\t\"SliceBytes\": [],\n\t\t\t\"SliceInt\": [],\n\t\t\t\"SliceUint\": [],\n\t\t\t\"SliceFloat\": []\n\t\t},\n\t\t\"Slice\": [],\n\t\t\"Array\": [\n\t\t\t\"\"\n\t\t],\n\t\t\"Pointer\": null,\n\t\t\"Interface\": null\n\t}\n}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Invalid/PointerPointerInt"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in: StructStringifiedPointerPointerInt { pointer: function(v: &integer) -> &&integer {
            return &v
        }(function(v: integer) -> &integer {
            return &v
        }(5)) },
        want: "{\"Pointer\"",
        want_err: em(err_invalid_string_tag).with_pos("{\"Pointer\":", "/Pointer").with_type(0, reflect::type_for<&&integer>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Ignored/PointerPointerInt"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in: StructStringifiedPointerPointerInt { pointer: function(v: &integer) -> &&integer {
            return &v
        }(function(v: integer) -> &integer {
            return &v
        }(5)) },
        want: "{\"Pointer\":5}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Invalid/Interface"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in: StructStringifiedInterface {},
        want: "{\"Interface\"",
        want_err: em(err_invalid_string_tag).with_pos("{\"Interface\":", "/Interface").with_type(0, any_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Ignored/Interface"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1, jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in: StructStringifiedInterface { interface: 1000 },
        want: "{\"Interface\":1000}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/OmitZero/Zero"), in: StructOmitZeroAll {}, want: "{}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/OmitZeroOption/Zero"),
        opts: [omit_zero_struct_fields(true)],
        in: StructAll {},
        want: "{}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/OmitZero/NonZero"),
        opts: [jsontext::multiline(true)],
        in: StructOmitZeroAll {
            bool: true,
            string: " ",
            bytes: ([byte])::with_length(0),
            int: 1,
            uint: 1,
            float: math::SMALLEST_NONZERO_FLOAT64,
            map: ({string: string})::new(),
            struct_scalars: StructScalars { unexported: true },
            struct_slices: StructSlices { ignored: true },
            struct_maps: StructMaps { map_bool: ({string: boolean})::new() },
            slice: ([string])::with_length(0),
            array: ([string; 1]) { " " },
            pointer: &StructOmitZeroAll {},
            interface: nil as &StructOmitZeroAll,
        },
        want: "{\n\t\"Bool\": true,\n\t\"String\": \" \",\n\t\"Bytes\": \"\",\n\t\"Int\": 1,\n\t\"Uint\": 1,\n\t\"Float\": 5e-324,\n\t\"Map\": {},\n\t\"StructScalars\": {\n\t\t\"Bool\": false,\n\t\t\"String\": \"\",\n\t\t\"Bytes\": \"\",\n\t\t\"Int\": 0,\n\t\t\"Uint\": 0,\n\t\t\"Float\": 0\n\t},\n\t\"StructMaps\": {\n\t\t\"MapBool\": {},\n\t\t\"MapString\": {},\n\t\t\"MapBytes\": {},\n\t\t\"MapInt\": {},\n\t\t\"MapUint\": {},\n\t\t\"MapFloat\": {}\n\t},\n\t\"StructSlices\": {\n\t\t\"SliceBool\": [],\n\t\t\"SliceString\": [],\n\t\t\"SliceBytes\": [],\n\t\t\"SliceInt\": [],\n\t\t\"SliceUint\": [],\n\t\t\"SliceFloat\": []\n\t},\n\t\"Slice\": [],\n\t\"Array\": [\n\t\t\" \"\n\t],\n\t\"Pointer\": {},\n\t\"Interface\": null\n}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/OmitZeroOption/NonZero"),
        opts: [omit_zero_struct_fields(true), jsontext::multiline(true)],
        in: StructAll {
            bool: true,
            string: " ",
            bytes: ([byte])::with_length(0),
            int: 1,
            uint: 1,
            float: math::SMALLEST_NONZERO_FLOAT64,
            map: ({string: string})::new(),
            struct_scalars: StructScalars { unexported: true },
            struct_slices: StructSlices { ignored: true },
            struct_maps: StructMaps { map_bool: ({string: boolean})::new() },
            slice: ([string])::with_length(0),
            array: ([string; 1]) { " " },
            pointer: &StructAll {},
            interface: nil as &StructAll,
        },
        want: "{\n\t\"Bool\": true,\n\t\"String\": \" \",\n\t\"Bytes\": \"\",\n\t\"Int\": 1,\n\t\"Uint\": 1,\n\t\"Float\": 5e-324,\n\t\"Map\": {},\n\t\"StructScalars\": {},\n\t\"StructMaps\": {\n\t\t\"MapBool\": {}\n\t},\n\t\"StructSlices\": {},\n\t\"Slice\": [],\n\t\"Array\": [\n\t\t\" \"\n\t],\n\t\"Pointer\": {},\n\t\"Interface\": null\n}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/OmitZeroMethod/Zero"), in: StructOmitZeroMethodAll {}, want: "{\"ValueNeverZero\":\"\",\"PointerNeverZero\":\"\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/OmitZeroMethod/NonZero"),
        opts: [jsontext::multiline(true)],
        in: StructOmitZeroMethodAll {
            value_always_zero: "nonzero" as ValueAlwaysZero,
            value_never_zero: "nonzero" as ValueNeverZero,
            pointer_always_zero: "nonzero" as PointerAlwaysZero,
            pointer_never_zero: "nonzero" as PointerNeverZero,
            pointer_value_always_zero: addr("nonzero" as ValueAlwaysZero),
            pointer_value_never_zero: addr("nonzero" as ValueNeverZero),
            pointer_pointer_always_zero: addr("nonzero" as PointerAlwaysZero),
            pointer_pointer_never_zero: addr("nonzero" as PointerNeverZero),
            pointer_pointer_value_always_zero: addr(addr("nonzero" as ValueAlwaysZero)),
            pointer_pointer_value_never_zero: addr(addr("nonzero" as ValueNeverZero)),
            pointer_pointer_pointer_always_zero: addr(addr("nonzero" as PointerAlwaysZero)),
            pointer_pointer_pointer_never_zero: addr(addr("nonzero" as PointerNeverZero)),
        },
        want: "{\n\t\"ValueNeverZero\": \"nonzero\",\n\t\"PointerNeverZero\": \"nonzero\",\n\t\"PointerValueNeverZero\": \"nonzero\",\n\t\"PointerPointerNeverZero\": \"nonzero\",\n\t\"PointerPointerValueAlwaysZero\": \"nonzero\",\n\t\"PointerPointerValueNeverZero\": \"nonzero\",\n\t\"PointerPointerPointerAlwaysZero\": \"nonzero\",\n\t\"PointerPointerPointerNeverZero\": \"nonzero\"\n}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/OmitZeroMethod/Interface/Zero"),
        opts: [jsontext::multiline(true)],
        in: StructOmitZeroMethodInterfaceAll {},
        want: "{}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/OmitZeroMethod/Interface/PartialZero"),
        opts: [jsontext::multiline(true)],
        in: StructOmitZeroMethodInterfaceAll {
            value_always_zero: "" as ValueAlwaysZero,
            value_never_zero: "" as ValueNeverZero,
            pointer_value_always_zero: nil as &ValueAlwaysZero,
            pointer_value_never_zero: nil as &ValueNeverZero,
            pointer_pointer_always_zero: nil as &PointerAlwaysZero,
            pointer_pointer_never_zero: nil as &PointerNeverZero,
        },
        want: "{\n\t\"ValueNeverZero\": \"\"\n}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/OmitZeroMethod/Interface/NonZero"),
        opts: [jsontext::multiline(true)],
        in: StructOmitZeroMethodInterfaceAll {
            value_always_zero: "nonzero" as ValueAlwaysZero,
            value_never_zero: "nonzero" as ValueNeverZero,
            pointer_value_always_zero: addr("nonzero" as ValueAlwaysZero),
            pointer_value_never_zero: addr("nonzero" as ValueNeverZero),
            pointer_pointer_always_zero: addr("nonzero" as PointerAlwaysZero),
            pointer_pointer_never_zero: addr("nonzero" as PointerNeverZero),
        },
        want: "{\n\t\"ValueNeverZero\": \"nonzero\",\n\t\"PointerValueNeverZero\": \"nonzero\",\n\t\"PointerPointerNeverZero\": \"nonzero\"\n}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/OmitEmpty/Zero"),
        opts: [jsontext::multiline(true)],
        in: StructOmitEmptyAll {},
        want: "{\n\t\"Bool\": false,\n\t\"StringNonEmpty\": \"value\",\n\t\"BytesNonEmpty\": [\n\t\t\"value\"\n\t],\n\t\"Float\": 0,\n\t\"MapNonEmpty\": {\n\t\t\"key\": \"value\"\n\t},\n\t\"SliceNonEmpty\": [\n\t\t\"value\"\n\t]\n}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/OmitEmpty/EmptyNonZero"),
        opts: [jsontext::multiline(true)],
        in: StructOmitEmptyAll {
            string: "" as string,
            string_empty: "" as StringMarshalEmpty,
            string_non_empty: "" as StringMarshalNonEmpty,
            pointer_string: addr("" as string),
            pointer_string_empty: addr("" as StringMarshalEmpty),
            pointer_string_non_empty: addr("" as StringMarshalNonEmpty),
            bytes: "" as [byte],
            bytes_empty: "" as [byte] as BytesMarshalEmpty,
            bytes_non_empty: "" as [byte] as BytesMarshalNonEmpty,
            pointer_bytes: addr("" as [byte]),
            pointer_bytes_empty: addr("" as [byte] as BytesMarshalEmpty),
            pointer_bytes_non_empty: addr("" as [byte] as BytesMarshalNonEmpty),
            map: ({string: string})::new(),
            map_empty: MapMarshalEmpty::new(),
            map_non_empty: MapMarshalNonEmpty::new(),
            pointer_map: addr(({string: string})::new()),
            pointer_map_empty: addr(MapMarshalEmpty::new()),
            pointer_map_non_empty: addr(MapMarshalNonEmpty::new()),
            slice: ([string])::with_length(0),
            slice_empty: SliceMarshalEmpty::with_length(0),
            slice_non_empty: SliceMarshalNonEmpty::with_length(0),
            pointer_slice: addr(([string])::with_length(0)),
            pointer_slice_empty: addr(SliceMarshalEmpty::with_length(0)),
            pointer_slice_non_empty: addr(SliceMarshalNonEmpty::with_length(0)),
            pointer: &StructOmitZeroEmptyAll {},
            interface: ([string])::with_length(0),
        },
        want: "{\n\t\"Bool\": false,\n\t\"StringNonEmpty\": \"value\",\n\t\"PointerStringNonEmpty\": \"value\",\n\t\"BytesNonEmpty\": [\n\t\t\"value\"\n\t],\n\t\"PointerBytesNonEmpty\": [\n\t\t\"value\"\n\t],\n\t\"Float\": 0,\n\t\"MapNonEmpty\": {\n\t\t\"key\": \"value\"\n\t},\n\t\"PointerMapNonEmpty\": {\n\t\t\"key\": \"value\"\n\t},\n\t\"SliceNonEmpty\": [\n\t\t\"value\"\n\t],\n\t\"PointerSliceNonEmpty\": [\n\t\t\"value\"\n\t]\n}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/OmitEmpty/NonEmpty"),
        opts: [jsontext::multiline(true)],
        in: StructOmitEmptyAll {
            bool: true,
            pointer_bool: addr(true),
            string: "value" as string,
            string_empty: "value" as StringMarshalEmpty,
            string_non_empty: "value" as StringMarshalNonEmpty,
            pointer_string: addr("value" as string),
            pointer_string_empty: addr("value" as StringMarshalEmpty),
            pointer_string_non_empty: addr("value" as StringMarshalNonEmpty),
            bytes: "value" as [byte],
            bytes_empty: "value" as [byte] as BytesMarshalEmpty,
            bytes_non_empty: "value" as [byte] as BytesMarshalNonEmpty,
            pointer_bytes: addr("value" as [byte]),
            pointer_bytes_empty: addr("value" as [byte] as BytesMarshalEmpty),
            pointer_bytes_non_empty: addr("value" as [byte] as BytesMarshalNonEmpty),
            float: math::copysign(0, -1),
            pointer_float: addr(math::copysign(0, -1)),
            map: { "": "" },
            map_empty: { "key": "value" },
            map_non_empty: { "key": "value" },
            pointer_map: addr(({string: string}) { "": "" }),
            pointer_map_empty: addr(MapMarshalEmpty { "key": "value" }),
            pointer_map_non_empty: addr(MapMarshalNonEmpty { "key": "value" }),
            slice: [""],
            slice_empty: SliceMarshalEmpty { "value" },
            slice_non_empty: SliceMarshalNonEmpty { "value" },
            pointer_slice: addr(([string]) { "" }),
            pointer_slice_empty: addr(SliceMarshalEmpty { "value" }),
            pointer_slice_non_empty: addr(SliceMarshalNonEmpty { "value" }),
            pointer: &StructOmitZeroEmptyAll { float: math::SMALLEST_NONZERO_FLOAT64 },
            interface: ([string]) { "" },
        },
        want: "{\n\t\"Bool\": true,\n\t\"PointerBool\": true,\n\t\"String\": \"value\",\n\t\"StringNonEmpty\": \"value\",\n\t\"PointerString\": \"value\",\n\t\"PointerStringNonEmpty\": \"value\",\n\t\"Bytes\": \"dmFsdWU=\",\n\t\"BytesNonEmpty\": [\n\t\t\"value\"\n\t],\n\t\"PointerBytes\": \"dmFsdWU=\",\n\t\"PointerBytesNonEmpty\": [\n\t\t\"value\"\n\t],\n\t\"Float\": -0,\n\t\"PointerFloat\": -0,\n\t\"Map\": {\n\t\t\"\": \"\"\n\t},\n\t\"MapNonEmpty\": {\n\t\t\"key\": \"value\"\n\t},\n\t\"PointerMap\": {\n\t\t\"\": \"\"\n\t},\n\t\"PointerMapNonEmpty\": {\n\t\t\"key\": \"value\"\n\t},\n\t\"Slice\": [\n\t\t\"\"\n\t],\n\t\"SliceNonEmpty\": [\n\t\t\"value\"\n\t],\n\t\"PointerSlice\": [\n\t\t\"\"\n\t],\n\t\"PointerSliceNonEmpty\": [\n\t\t\"value\"\n\t],\n\t\"Pointer\": {\n\t\t\"Float\": 5e-324\n\t},\n\t\"Interface\": [\n\t\t\"\"\n\t]\n}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/OmitEmpty/Legacy/Zero"),
        opts: [jsonflags::OMIT_EMPTY_WITH_LEGACY_SEMANTICS | 1],
        in: StructOmitEmptyAll {},
        want: "{}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/OmitEmpty/Legacy/NonEmpty"),
        opts: [jsontext::multiline(true), jsonflags::OMIT_EMPTY_WITH_LEGACY_SEMANTICS | 1],
        in: StructOmitEmptyAll {
            bool: true,
            pointer_bool: addr(true),
            string: "value" as string,
            string_empty: "value" as StringMarshalEmpty,
            string_non_empty: "value" as StringMarshalNonEmpty,
            pointer_string: addr("value" as string),
            pointer_string_empty: addr("value" as StringMarshalEmpty),
            pointer_string_non_empty: addr("value" as StringMarshalNonEmpty),
            bytes: "value" as [byte],
            bytes_empty: "value" as [byte] as BytesMarshalEmpty,
            bytes_non_empty: "value" as [byte] as BytesMarshalNonEmpty,
            pointer_bytes: addr("value" as [byte]),
            pointer_bytes_empty: addr("value" as [byte] as BytesMarshalEmpty),
            pointer_bytes_non_empty: addr("value" as [byte] as BytesMarshalNonEmpty),
            float: math::copysign(0, -1),
            pointer_float: addr(math::copysign(0, -1)),
            map: { "": "" },
            map_empty: { "key": "value" },
            map_non_empty: { "key": "value" },
            pointer_map: addr(({string: string}) { "": "" }),
            pointer_map_empty: addr(MapMarshalEmpty { "key": "value" }),
            pointer_map_non_empty: addr(MapMarshalNonEmpty { "key": "value" }),
            slice: [""],
            slice_empty: SliceMarshalEmpty { "value" },
            slice_non_empty: SliceMarshalNonEmpty { "value" },
            pointer_slice: addr(([string]) { "" }),
            pointer_slice_empty: addr(SliceMarshalEmpty { "value" }),
            pointer_slice_non_empty: addr(SliceMarshalNonEmpty { "value" }),
            pointer: &StructOmitZeroEmptyAll { float: math::copysign(0, -1) },
            interface: ([string]) { "" },
        },
        want: "{\n\t\"Bool\": true,\n\t\"PointerBool\": true,\n\t\"String\": \"value\",\n\t\"StringEmpty\": \"\",\n\t\"StringNonEmpty\": \"value\",\n\t\"PointerString\": \"value\",\n\t\"PointerStringEmpty\": \"\",\n\t\"PointerStringNonEmpty\": \"value\",\n\t\"Bytes\": \"dmFsdWU=\",\n\t\"BytesEmpty\": [],\n\t\"BytesNonEmpty\": [\n\t\t\"value\"\n\t],\n\t\"PointerBytes\": \"dmFsdWU=\",\n\t\"PointerBytesEmpty\": [],\n\t\"PointerBytesNonEmpty\": [\n\t\t\"value\"\n\t],\n\t\"PointerFloat\": -0,\n\t\"Map\": {\n\t\t\"\": \"\"\n\t},\n\t\"MapEmpty\": {},\n\t\"MapNonEmpty\": {\n\t\t\"key\": \"value\"\n\t},\n\t\"PointerMap\": {\n\t\t\"\": \"\"\n\t},\n\t\"PointerMapEmpty\": {},\n\t\"PointerMapNonEmpty\": {\n\t\t\"key\": \"value\"\n\t},\n\t\"Slice\": [\n\t\t\"\"\n\t],\n\t\"SliceEmpty\": [],\n\t\"SliceNonEmpty\": [\n\t\t\"value\"\n\t],\n\t\"PointerSlice\": [\n\t\t\"\"\n\t],\n\t\"PointerSliceEmpty\": [],\n\t\"PointerSliceNonEmpty\": [\n\t\t\"value\"\n\t],\n\t\"Pointer\": {},\n\t\"Interface\": [\n\t\t\"\"\n\t]\n}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/OmitEmpty/NonEmptyString"), in: struct { export x: string `json:"X,omitempty"` } { x: "\"" }, want: "{\"X\":\"\\\"\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/OmitZeroEmpty/Zero"), in: StructOmitZeroEmptyAll {}, want: "{}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/OmitZeroEmpty/Empty"), in: StructOmitZeroEmptyAll {
        bytes: ([byte])::with_length(0),
        map: ({string: string})::new(),
        slice: ([string])::with_length(0),
        pointer: &StructOmitZeroEmptyAll {},
        interface: ([string])::with_length(0),
    }, want: "{}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/OmitEmpty/PathologicalDepth"),
        in: function() -> any {
            struct X {
                export x: &X `json:"X,omitempty"`,
            }
            let mutable make: (integer) -> &X = nil
            make = function(n: integer) -> &X {
                if n == 0 {
                    return nil
                }
                return &X { x: make(n - 1) }
            }
            return make(100)
        }(),
        want: "{}",
        use_writer: true,
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/OmitEmpty/PathologicalBreadth"),
        in: function() -> any {
            let mutable fields: [reflect::StructField] = nil
            for i in 0..<100 {
                fields = fields.appending(reflect::StructField { name: fmt::sprintf("X%d", i), type: t<StringMarshalEmpty>(), tag: "json:\",omitempty\"" })
            }
            return reflect::new(reflect::struct_of(fields)).interface()
        }(),
        want: "{}",
        use_writer: true,
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/OmitEmpty/PathologicalTree"),
        in: function() -> any {
            struct X {
                export xl: &X `json:"XL,omitempty"`,
                export xr: &X `json:"XR,omitempty"`,
            }
            let mutable make: (integer) -> &X = nil
            make = function(n: integer) -> &X {
                if n == 0 {
                    return nil
                }
                return &X { xl: make(n - 1), xr: make(n - 1) }
            }
            return make(8)
        }(),
        want: "{}",
        use_writer: true,
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/OmitZeroEmpty/NonEmpty"), in: StructOmitZeroEmptyAll {
        bytes: "value" as [byte],
        map: { "": "" },
        slice: [""],
        pointer: &StructOmitZeroEmptyAll { bool: true },
        interface: ([string]) { "" },
    }, want: "{\"Bytes\":\"dmFsdWU=\",\"Map\":{\"\":\"\"},\"Slice\":[\"\"],\"Pointer\":{\"Bool\":true},\"Interface\":[\"\"]}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Format/Bytes/Unsupported"),
        opts: [jsontext::multiline(true)],
        in: StructFormatBytes {},
        want_err: em(errors::new("Go struct field base16 has unsupported `format` tag option")).with_type(0, t<StructFormatBytes>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Format/Bytes"),
        opts: [jsonopts::experimental_support_format_tag(true), jsontext::multiline(true)],
        in: StructFormatBytes {
            base16: "\x01\x23\x45\x67\x89\xab\xcd\xef" as [byte],
            base32: "\x00D2\x14\xc7BT\xb65τe:V\xd7\xc6u\xbew\xdf" as [byte],
            base32_hex: "\x00D2\x14\xc7BT\xb65τe:V\xd7\xc6u\xbew\xdf" as [byte],
            base64: "\x00\x10\x83\x10Q\x87 \x92\x8b0ӏA\x14\x93QU\x97a\x96\x9bqן\x82\x18\xa3\x92Y\xa7\xa2\x9a\xab\xb2ۯ\xc3\x1c\xb3\xd3]\xb7㞻\xf3߿" as [byte],
            base64_url: "\x00\x10\x83\x10Q\x87 \x92\x8b0ӏA\x14\x93QU\x97a\x96\x9bqן\x82\x18\xa3\x92Y\xa7\xa2\x9a\xab\xb2ۯ\xc3\x1c\xb3\xd3]\xb7㞻\xf3߿" as [byte],
            array: [1, 2, 3, 4],
        },
        want: "{\n\t\"Base16\": \"0123456789abcdef\",\n\t\"Base32\": \"ABCDEFGHIJKLMNOPQRSTUVWXYZ234567\",\n\t\"Base32Hex\": \"0123456789ABCDEFGHIJKLMNOPQRSTUV\",\n\t\"Base64\": \"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/\",\n\t\"Base64URL\": \"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_\",\n\t\"Array\": [\n\t\t1,\n\t\t2,\n\t\t3,\n\t\t4\n\t]\n}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Format/ArrayBytes"),
        opts: [jsonopts::experimental_support_format_tag(true), jsontext::multiline(true)],
        in: StructFormatArrayBytes {
            base16: ([byte; 4]) { 1, 2, 3, 4 },
            base32: ([byte; 4]) { 1, 2, 3, 4 },
            base32_hex: ([byte; 4]) { 1, 2, 3, 4 },
            base64: ([byte; 4]) { 1, 2, 3, 4 },
            base64_url: ([byte; 4]) { 1, 2, 3, 4 },
            array: ([byte; 4]) { 1, 2, 3, 4 },
            default: ([byte; 4]) { 1, 2, 3, 4 },
        },
        want: "{\n\t\"Base16\": \"01020304\",\n\t\"Base32\": \"AEBAGBA=\",\n\t\"Base32Hex\": \"0410610=\",\n\t\"Base64\": \"AQIDBA==\",\n\t\"Base64URL\": \"AQIDBA==\",\n\t\"Array\": [\n\t\t1,\n\t\t2,\n\t\t3,\n\t\t4\n\t],\n\t\"Default\": \"AQIDBA==\"\n}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Format/ArrayBytes/Legacy"),
        opts: [jsonopts::experimental_support_format_tag(true), jsontext::multiline(true), jsonflags::FORMAT_BYTE_ARRAY_AS_ARRAY | jsonflags::FORMAT_BYTES_WITH_LEGACY_SEMANTICS | 1],
        in: StructFormatArrayBytes {
            base16: ([byte; 4]) { 1, 2, 3, 4 },
            base32: ([byte; 4]) { 1, 2, 3, 4 },
            base32_hex: ([byte; 4]) { 1, 2, 3, 4 },
            base64: ([byte; 4]) { 1, 2, 3, 4 },
            base64_url: ([byte; 4]) { 1, 2, 3, 4 },
            array: ([byte; 4]) { 1, 2, 3, 4 },
            default: ([byte; 4]) { 1, 2, 3, 4 },
        },
        want: "{\n\t\"Base16\": \"01020304\",\n\t\"Base32\": \"AEBAGBA=\",\n\t\"Base32Hex\": \"0410610=\",\n\t\"Base64\": \"AQIDBA==\",\n\t\"Base64URL\": \"AQIDBA==\",\n\t\"Array\": [\n\t\t1,\n\t\t2,\n\t\t3,\n\t\t4\n\t],\n\t\"Default\": [\n\t\t1,\n\t\t2,\n\t\t3,\n\t\t4\n\t]\n}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Format/Bytes/Array"),
        opts: [jsonopts::experimental_support_format_tag(true), with_marshalers(marshal_func(function(in: byte) -> ([byte], Error) {
            if in > 3 {
                return ("true" as [byte], nil)
            } else {
                return ("false" as [byte], nil)
            }
        }))],
        in: struct { export array: [byte] `json:"Array,format:array"` } { array: [1, 6, 2, 5, 3, 4] },
        want: "{\"Array\":[false,true,false,true,false,true]}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Format/Floats"),
        opts: [jsonopts::experimental_support_format_tag(true), jsontext::multiline(true)],
        in: ([StructFormatFloats]) { StructFormatFloats { non_finite: math::PI, pointer_non_finite: addr(math::PI) }, StructFormatFloats { non_finite: math::nan(), pointer_non_finite: addr(math::nan()) }, StructFormatFloats { non_finite: math::inf(-1), pointer_non_finite: addr(math::inf(-1)) }, StructFormatFloats { non_finite: math::inf(+1), pointer_non_finite: addr(math::inf(+1)) } },
        want: "[\n\t{\n\t\t\"NonFinite\": 3.141592653589793,\n\t\t\"PointerNonFinite\": 3.141592653589793\n\t},\n\t{\n\t\t\"NonFinite\": \"NaN\",\n\t\t\"PointerNonFinite\": \"NaN\"\n\t},\n\t{\n\t\t\"NonFinite\": \"-Infinity\",\n\t\t\"PointerNonFinite\": \"-Infinity\"\n\t},\n\t{\n\t\t\"NonFinite\": \"Infinity\",\n\t\t\"PointerNonFinite\": \"Infinity\"\n\t}\n]",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Format/Maps"),
        opts: [jsonopts::experimental_support_format_tag(true), jsontext::multiline(true)],
        in: ([StructFormatMaps]) { StructFormatMaps {
            emit_null: nil as {string: string},
            pointer_emit_null: addr(nil as {string: string}),
            emit_empty: nil as {string: string},
            pointer_emit_empty: addr(nil as {string: string}),
            emit_default: nil as {string: string},
            pointer_emit_default: addr(nil as {string: string}),
        }, StructFormatMaps {
            emit_null: ({string: string})::new(),
            pointer_emit_null: addr(({string: string})::new()),
            emit_empty: ({string: string})::new(),
            pointer_emit_empty: addr(({string: string})::new()),
            emit_default: ({string: string})::new(),
            pointer_emit_default: addr(({string: string})::new()),
        }, StructFormatMaps {
            emit_null: { "k": "v" },
            pointer_emit_null: addr(({string: string}) { "k": "v" }),
            emit_empty: { "k": "v" },
            pointer_emit_empty: addr(({string: string}) { "k": "v" }),
            emit_default: { "k": "v" },
            pointer_emit_default: addr(({string: string}) { "k": "v" }),
        } },
        want: "[\n\t{\n\t\t\"EmitNull\": null,\n\t\t\"PointerEmitNull\": null,\n\t\t\"EmitEmpty\": {},\n\t\t\"PointerEmitEmpty\": {},\n\t\t\"EmitDefault\": {},\n\t\t\"PointerEmitDefault\": {}\n\t},\n\t{\n\t\t\"EmitNull\": {},\n\t\t\"PointerEmitNull\": {},\n\t\t\"EmitEmpty\": {},\n\t\t\"PointerEmitEmpty\": {},\n\t\t\"EmitDefault\": {},\n\t\t\"PointerEmitDefault\": {}\n\t},\n\t{\n\t\t\"EmitNull\": {\n\t\t\t\"k\": \"v\"\n\t\t},\n\t\t\"PointerEmitNull\": {\n\t\t\t\"k\": \"v\"\n\t\t},\n\t\t\"EmitEmpty\": {\n\t\t\t\"k\": \"v\"\n\t\t},\n\t\t\"PointerEmitEmpty\": {\n\t\t\t\"k\": \"v\"\n\t\t},\n\t\t\"EmitDefault\": {\n\t\t\t\"k\": \"v\"\n\t\t},\n\t\t\"PointerEmitDefault\": {\n\t\t\t\"k\": \"v\"\n\t\t}\n\t}\n]",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Format/Maps/FormatNilMapAsNull"),
        opts: [jsonopts::experimental_support_format_tag(true), format_nil_map_as_null(true), jsontext::multiline(true)],
        in: ([StructFormatMaps]) { StructFormatMaps {
            emit_null: nil as {string: string},
            pointer_emit_null: addr(nil as {string: string}),
            emit_empty: nil as {string: string},
            pointer_emit_empty: addr(nil as {string: string}),
            emit_default: nil as {string: string},
            pointer_emit_default: addr(nil as {string: string}),
        }, StructFormatMaps {
            emit_null: ({string: string})::new(),
            pointer_emit_null: addr(({string: string})::new()),
            emit_empty: ({string: string})::new(),
            pointer_emit_empty: addr(({string: string})::new()),
            emit_default: ({string: string})::new(),
            pointer_emit_default: addr(({string: string})::new()),
        }, StructFormatMaps {
            emit_null: { "k": "v" },
            pointer_emit_null: addr(({string: string}) { "k": "v" }),
            emit_empty: { "k": "v" },
            pointer_emit_empty: addr(({string: string}) { "k": "v" }),
            emit_default: { "k": "v" },
            pointer_emit_default: addr(({string: string}) { "k": "v" }),
        } },
        want: "[\n\t{\n\t\t\"EmitNull\": null,\n\t\t\"PointerEmitNull\": null,\n\t\t\"EmitEmpty\": {},\n\t\t\"PointerEmitEmpty\": {},\n\t\t\"EmitDefault\": null,\n\t\t\"PointerEmitDefault\": null\n\t},\n\t{\n\t\t\"EmitNull\": {},\n\t\t\"PointerEmitNull\": {},\n\t\t\"EmitEmpty\": {},\n\t\t\"PointerEmitEmpty\": {},\n\t\t\"EmitDefault\": {},\n\t\t\"PointerEmitDefault\": {}\n\t},\n\t{\n\t\t\"EmitNull\": {\n\t\t\t\"k\": \"v\"\n\t\t},\n\t\t\"PointerEmitNull\": {\n\t\t\t\"k\": \"v\"\n\t\t},\n\t\t\"EmitEmpty\": {\n\t\t\t\"k\": \"v\"\n\t\t},\n\t\t\"PointerEmitEmpty\": {\n\t\t\t\"k\": \"v\"\n\t\t},\n\t\t\"EmitDefault\": {\n\t\t\t\"k\": \"v\"\n\t\t},\n\t\t\"PointerEmitDefault\": {\n\t\t\t\"k\": \"v\"\n\t\t}\n\t}\n]",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Format/Slices"),
        opts: [jsonopts::experimental_support_format_tag(true), jsontext::multiline(true)],
        in: ([StructFormatSlices]) { StructFormatSlices {
            emit_null: nil as [string],
            pointer_emit_null: addr(nil as [string]),
            emit_empty: nil as [string],
            pointer_emit_empty: addr(nil as [string]),
            emit_default: nil as [string],
            pointer_emit_default: addr(nil as [string]),
        }, StructFormatSlices {
            emit_null: ([string])::with_length(0),
            pointer_emit_null: addr(([string])::with_length(0)),
            emit_empty: ([string])::with_length(0),
            pointer_emit_empty: addr(([string])::with_length(0)),
            emit_default: ([string])::with_length(0),
            pointer_emit_default: addr(([string])::with_length(0)),
        }, StructFormatSlices {
            emit_null: ["v"],
            pointer_emit_null: addr(([string]) { "v" }),
            emit_empty: ["v"],
            pointer_emit_empty: addr(([string]) { "v" }),
            emit_default: ["v"],
            pointer_emit_default: addr(([string]) { "v" }),
        } },
        want: "[\n\t{\n\t\t\"EmitNull\": null,\n\t\t\"PointerEmitNull\": null,\n\t\t\"EmitEmpty\": [],\n\t\t\"PointerEmitEmpty\": [],\n\t\t\"EmitDefault\": [],\n\t\t\"PointerEmitDefault\": []\n\t},\n\t{\n\t\t\"EmitNull\": [],\n\t\t\"PointerEmitNull\": [],\n\t\t\"EmitEmpty\": [],\n\t\t\"PointerEmitEmpty\": [],\n\t\t\"EmitDefault\": [],\n\t\t\"PointerEmitDefault\": []\n\t},\n\t{\n\t\t\"EmitNull\": [\n\t\t\t\"v\"\n\t\t],\n\t\t\"PointerEmitNull\": [\n\t\t\t\"v\"\n\t\t],\n\t\t\"EmitEmpty\": [\n\t\t\t\"v\"\n\t\t],\n\t\t\"PointerEmitEmpty\": [\n\t\t\t\"v\"\n\t\t],\n\t\t\"EmitDefault\": [\n\t\t\t\"v\"\n\t\t],\n\t\t\"PointerEmitDefault\": [\n\t\t\t\"v\"\n\t\t]\n\t}\n]",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Format/Invalid/Bool"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in: StructFormatInvalid { bool: true },
        want: "{\"Bool\"",
        want_err: em(err_invalid_format_flag).with_pos("{\"Bool\":", "/Bool").with_type(0, bool_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Format/Invalid/String"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in: StructFormatInvalid { string: "string" },
        want: "{\"String\"",
        want_err: em(err_invalid_format_flag).with_pos("{\"String\":", "/String").with_type(0, string_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Format/Invalid/Bytes"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in: StructFormatInvalid { bytes: "bytes" as [byte] },
        want: "{\"Bytes\"",
        want_err: em(err_invalid_format_flag).with_pos("{\"Bytes\":", "/Bytes").with_type(0, bytes_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Format/Invalid/Int"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in: StructFormatInvalid { int: 1 },
        want: "{\"Int\"",
        want_err: em(err_invalid_format_flag).with_pos("{\"Int\":", "/Int").with_type(0, t<int64>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Format/Invalid/Uint"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in: StructFormatInvalid { uint: 1 },
        want: "{\"Uint\"",
        want_err: em(err_invalid_format_flag).with_pos("{\"Uint\":", "/Uint").with_type(0, t<uint64>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Format/Invalid/Float"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in: StructFormatInvalid { float: 1 },
        want: "{\"Float\"",
        want_err: em(err_invalid_format_flag).with_pos("{\"Float\":", "/Float").with_type(0, t<float>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Format/Invalid/Map"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in: StructFormatInvalid { map: ({string: string})::new() },
        want: "{\"Map\"",
        want_err: em(err_invalid_format_flag).with_pos("{\"Map\":", "/Map").with_type(0, t<{string: string}>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Format/Invalid/Struct"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in: StructFormatInvalid { struct: StructAll { bool: true } },
        want: "{\"Struct\"",
        want_err: em(err_invalid_format_flag).with_pos("{\"Struct\":", "/Struct").with_type(0, t<StructAll>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Format/Invalid/Slice"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in: StructFormatInvalid { slice: ([string])::with_length(0) },
        want: "{\"Slice\"",
        want_err: em(err_invalid_format_flag).with_pos("{\"Slice\":", "/Slice").with_type(0, t<[string]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Format/Invalid/Array"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in: StructFormatInvalid { array: ([string; 1]) { "string" } },
        want: "{\"Array\"",
        want_err: em(err_invalid_format_flag).with_pos("{\"Array\":", "/Array").with_type(0, t<[string; 1]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Format/Invalid/Interface"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in: StructFormatInvalid { interface: "anything" },
        want: "{\"Interface\"",
        want_err: em(err_invalid_format_flag).with_pos("{\"Interface\":", "/Interface").with_type(0, t<any>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/Embed/Zero"), in: StructEmbedded {}, want: "{\"D\":\"\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/Embed/Alloc"), in: StructEmbedded { x: StructEmbeddedL1 { x: &StructEmbeddedL2 {}, StructEmbed1: StructEmbed1 {} }, StructEmbed2: &StructEmbed2 {} }, want: "{\"A\":\"\",\"B\":\"\",\"D\":\"\",\"E\":\"\",\"F\":\"\",\"G\":\"\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/Embed/NonZero"), in: StructEmbedded { x: StructEmbeddedL1 { x: &StructEmbeddedL2 { a: "A1", b: "B1", c: "C1" }, StructEmbed1: StructEmbed1 { c: "C2", d: "D2", e: "E2" } }, StructEmbed2: &StructEmbed2 { e: "E3", f: "F3", g: "G3" } }, want: "{\"A\":\"A1\",\"B\":\"B1\",\"D\":\"D2\",\"E\":\"E3\",\"F\":\"F3\",\"G\":\"G3\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/Embed/DualCycle"), in: CyclicA { b1: CyclicB { f: 1 }, b2: CyclicB { f: 2 } }, want: "{}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/EmbeddedFallback/TextValue/Nil"), in: StructEmbedTextValue { x: nil as jsontext::Value }, want: "{}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/EmbeddedFallback/TextValue/Empty"), in: StructEmbedTextValue { x: "" as jsontext::Value }, want: "{}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/EmbeddedFallback/TextValue/NonEmptyN1"), in: StructEmbedTextValue { x: " { \"fizz\" : \"buzz\" } " as jsontext::Value }, want: "{\"fizz\":\"buzz\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/EmbeddedFallback/TextValue/NonEmptyN2"), in: StructEmbedTextValue { x: " { \"fizz\" : \"buzz\" , \"foo\" : \"bar\" } " as jsontext::Value }, want: "{\"fizz\":\"buzz\",\"foo\":\"bar\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/EmbeddedFallback/TextValue/NonEmptyWithOthers"), in: StructEmbedTextValue { a: 1, x: " { \"fizz\" : \"buzz\" , \"foo\" : \"bar\" } " as jsontext::Value, b: 2 }, want: "{\"A\":1,\"B\":2,\"fizz\":\"buzz\",\"foo\":\"bar\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/TextValue/RejectDuplicateNames"),
        opts: [jsontext::allow_duplicate_names(false)],
        in: StructEmbedTextValue { x: " { \"fizz\" : \"buzz\" , \"fizz\" : \"buzz\" } " as jsontext::Value },
        want: "{\"fizz\":\"buzz\"",
        want_err: new_duplicate_name_error("/fizz", nil, len64("{\"fizz\":\"buzz\"")),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/TextValue/AllowDuplicateNames"),
        opts: [jsontext::allow_duplicate_names(true)],
        in: StructEmbedTextValue { x: " { \"fizz\" : \"buzz\" , \"fizz\" : \"buzz\" } " as jsontext::Value },
        want: "{\"fizz\":\"buzz\",\"fizz\":\"buzz\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/TextValue/RejectInvalidUTF8"),
        opts: [jsontext::allow_invalid_utf8(false)],
        in: StructEmbedTextValue { x: ("{\"" + "\xde\xad\xbe\xef" + "\":\"value\"}") as jsontext::Value },
        want: "{",
        want_err: new_invalid_utf8_error(len64("{\"" + "\xde\xad"), ""),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/TextValue/AllowInvalidUTF8"),
        opts: [jsontext::allow_invalid_utf8(true)],
        in: StructEmbedTextValue { x: ("{\"" + "\xde\xad\xbe\xef" + "\":\"value\"}") as jsontext::Value },
        want: "{\"ޭ��\":\"value\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/TextValue/InvalidWhitespace"),
        in: StructEmbedTextValue { x: "\n\r\t " as jsontext::Value },
        want: "{",
        want_err: em(io::err_unexpected_eof).with_pos("{", "").with_type(0, t<jsontext::Value>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/TextValue/InvalidObject"),
        in: StructEmbedTextValue { x: " true " as jsontext::Value },
        want: "{",
        want_err: em(err_raw_embed_not_object).with_pos("{", "").with_type(0, t<jsontext::Value>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/TextValue/InvalidObjectName"),
        in: StructEmbedTextValue { x: " { true : false } " as jsontext::Value },
        want: "{",
        want_err: em(new_non_string_name_error(len64(" { "), "")).with_pos("{", "").with_type(0, t<jsontext::Value>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/TextValue/InvalidEndObject"),
        in: StructEmbedTextValue { x: " { \"name\" : false , } " as jsontext::Value },
        want: "{\"name\":false",
        want_err: em(new_invalid_character_error(",", "at start of value", len64(" { \"name\" : false "), "")).with_pos("{\"name\":false,", "").with_type(0, t<jsontext::Value>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/TextValue/InvalidDualObject"),
        in: StructEmbedTextValue { x: "{}{}" as jsontext::Value },
        want: "{",
        want_err: em(new_invalid_character_error("{", "after top-level value", len64("{}"), "")).with_pos("{", "").with_type(0, t<jsontext::Value>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/EmbeddedFallback/TextValue/Nested/Nil"), in: StructEmbedPointerEmbedTextValue {}, want: "{}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/EmbeddedFallback/PointerTextValue/Nil"), in: StructEmbedPointerTextValue {}, want: "{}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/EmbeddedFallback/PointerTextValue/NonEmpty"), in: StructEmbedPointerTextValue { x: addr(" { \"fizz\" : \"buzz\" } " as jsontext::Value) }, want: "{\"fizz\":\"buzz\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/EmbeddedFallback/PointerTextValue/Nested/Nil"), in: StructEmbedEmbedPointerTextValue {}, want: "{}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/EmbeddedFallback/MapStringAny/Nil"), in: StructEmbedMapStringAny { x: nil }, want: "{}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/EmbeddedFallback/MapStringAny/Empty"), in: StructEmbedMapStringAny { x: JsonObject::new() }, want: "{}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/EmbeddedFallback/MapStringAny/NonEmptyN1"), in: StructEmbedMapStringAny { x: { "fizz": nil } }, want: "{\"fizz\":null}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringAny/NonEmptyN2"),
        in: StructEmbedMapStringAny { x: { "fizz": time::Time {}, "buzz": math::PI } },
        want: "{\"buzz\":3.141592653589793,\"fizz\":\"0001-01-01T00:00:00Z\"}",
        canonicalize: true,
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/EmbeddedFallback/MapStringAny/NonEmptyWithOthers"), in: StructEmbedMapStringAny { a: 1, x: { "fizz": nil }, b: 2 }, want: "{\"A\":1,\"B\":2,\"fizz\":null}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringAny/RejectInvalidUTF8"),
        opts: [jsontext::allow_invalid_utf8(false)],
        in: StructEmbedMapStringAny { x: { "\xde\xad\xbe\xef": nil } },
        want: "{",
        want_err: em(jsonwire::err_invalid_utf8).with_pos("{", "").with_type(0, string_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringAny/AllowInvalidUTF8"),
        opts: [jsontext::allow_invalid_utf8(true)],
        in: StructEmbedMapStringAny { x: { "\xde\xad\xbe\xef": nil } },
        want: "{\"ޭ��\":null}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringAny/InvalidValue"),
        opts: [jsontext::allow_invalid_utf8(true)],
        in: StructEmbedMapStringAny { x: { "name": Channel<string>::new() } },
        want: "{\"name\"",
        want_err: em(nil).with_pos("{\"name\":", "/name").with_type(0, t<Channel<string>>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/EmbeddedFallback/MapStringAny/Nested/Nil"), in: StructEmbedPointerEmbedMapStringAny {}, want: "{}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringAny/MarshalFunc"),
        opts: [with_marshalers(marshal_func(function(v: float) -> ([byte], Error) {
            return (fmt::sprintf("\"%v\"", v) as [byte], nil)
        }))],
        in: StructEmbedMapStringAny { x: { "fizz": 3.14159 } },
        want: "{\"fizz\":\"3.14159\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/EmbeddedFallback/PointerMapStringAny/Nil"), in: StructEmbedPointerMapStringAny { x: nil }, want: "{}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/EmbeddedFallback/PointerMapStringAny/NonEmpty"), in: StructEmbedPointerMapStringAny { x: addr(JsonObject { "name": "value" }) }, want: "{\"name\":\"value\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/EmbeddedFallback/PointerMapStringAny/Nested/Nil"), in: StructEmbedEmbedPointerMapStringAny {}, want: "{}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringInt"),
        in: StructEmbedMapStringInt { x: { "zero": 0, "one": 1, "two": 2 } },
        want: "{\"one\":1,\"two\":2,\"zero\":0}",
        canonicalize: true,
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringInt/Deterministic"),
        opts: [deterministic(true)],
        in: StructEmbedMapStringInt { x: { "zero": 0, "one": 1, "two": 2 } },
        want: "{\"one\":1,\"two\":2,\"zero\":0}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringInt/Deterministic+AllowInvalidUTF8+RejectDuplicateNames"),
        opts: [deterministic(true), jsontext::allow_invalid_utf8(true), jsontext::allow_duplicate_names(false)],
        in: StructEmbedMapStringInt { x: { "\xff": 0, "\xfe": 1 } },
        want: "{\"�\":1",
        want_err: new_duplicate_name_error("", "\"�\"" as [byte], len64("{\"�\":1")),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringInt/Deterministic+AllowInvalidUTF8+AllowDuplicateNames"),
        opts: [deterministic(true), jsontext::allow_invalid_utf8(true), jsontext::allow_duplicate_names(true)],
        in: StructEmbedMapStringInt { x: { "\xff": 0, "\xfe": 1 } },
        want: "{\"�\":1,\"�\":0}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringInt/StringifiedNumbers"),
        opts: [stringify_numbers(true)],
        in: StructEmbedMapStringInt { x: { "zero": 0, "one": 1, "two": 2 } },
        want: "{\"one\":\"1\",\"two\":\"2\",\"zero\":\"0\"}",
        canonicalize: true,
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringInt/MarshalFunc"),
        opts: [with_marshalers(join_marshalers(marshal_func(function(v: string) -> ([byte], Error) {
            return (fmt::sprintf("\"%q\"", strings::to_upper(v)) as [byte], nil)
        }), marshal_func(function(v: integer) -> ([byte], Error) {
            return (fmt::sprintf("\"%v\"", v) as [byte], nil)
        })))],
        in: StructEmbedMapStringInt { x: { "zero": 0, "one": 1, "two": 2 } },
        want: "{\"one\":\"1\",\"two\":\"2\",\"zero\":\"0\"}",
        canonicalize: true,
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapNamedStringInt"),
        in: StructEmbedMapNamedStringInt { x: { "zero": 0, "one": 1, "two": 2 } },
        want: "{\"one\":1,\"two\":2,\"zero\":0}",
        canonicalize: true,
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapNamedStringInt/Deterministic"),
        opts: [deterministic(true)],
        in: StructEmbedMapNamedStringInt { x: { "zero": 0, "one": 1, "two": 2 } },
        want: "{\"one\":1,\"two\":2,\"zero\":0}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/EmbeddedFallback/MapNamedStringAny/Nil"), in: StructEmbedMapNamedStringAny { x: nil }, want: "{}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/EmbeddedFallback/MapNamedStringAny/Empty"), in: StructEmbedMapNamedStringAny { x: ({NamedString_inner: any})::new() }, want: "{}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/EmbeddedFallback/MapNamedStringAny/NonEmptyN1"), in: StructEmbedMapNamedStringAny { x: { "fizz": nil } }, want: "{\"fizz\":null}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapNamedStringAny/NonEmptyN2"),
        in: StructEmbedMapNamedStringAny { x: { "fizz": time::Time {}, "buzz": math::PI } },
        want: "{\"buzz\":3.141592653589793,\"fizz\":\"0001-01-01T00:00:00Z\"}",
        canonicalize: true,
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/EmbeddedFallback/MapNamedStringAny/NonEmptyWithOthers"), in: StructEmbedMapNamedStringAny { a: 1, x: { "fizz": nil }, b: 2 }, want: "{\"A\":1,\"B\":2,\"fizz\":null}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapNamedStringAny/RejectInvalidUTF8"),
        opts: [jsontext::allow_invalid_utf8(false)],
        in: StructEmbedMapNamedStringAny { x: { "\xde\xad\xbe\xef": nil } },
        want: "{",
        want_err: em(jsonwire::err_invalid_utf8).with_pos("{", "").with_type(0, t<NamedString_inner>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapNamedStringAny/AllowInvalidUTF8"),
        opts: [jsontext::allow_invalid_utf8(true)],
        in: StructEmbedMapNamedStringAny { x: { "\xde\xad\xbe\xef": nil } },
        want: "{\"ޭ��\":null}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapNamedStringAny/InvalidValue"),
        opts: [jsontext::allow_invalid_utf8(true)],
        in: StructEmbedMapNamedStringAny { x: { "name": Channel<string>::new() } },
        want: "{\"name\"",
        want_err: em(nil).with_pos("{\"name\":", "/name").with_type(0, t<Channel<string>>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapNamedStringAny/MarshalFunc"),
        opts: [with_marshalers(marshal_func(function(v: float) -> ([byte], Error) {
            return (fmt::sprintf("\"%v\"", v) as [byte], nil)
        }))],
        in: StructEmbedMapNamedStringAny { x: { "fizz": 3.14159 } },
        want: "{\"fizz\":\"3.14159\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/DuplicateName/NoCaseEmbedTextValue/Other"),
        in: StructNoCaseEmbedTextValue { x: "{\"dupe\":\"\",\"dupe\":\"\"}" as jsontext::Value },
        want: "{\"dupe\":\"\"",
        want_err: new_duplicate_name_error("", "\"dupe\"" as [byte], len64("{\"dupe\":\"\"")),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/DuplicateName/NoCaseEmbedTextValue/Other/AllowDuplicateNames"),
        opts: [jsontext::allow_duplicate_names(true)],
        in: StructNoCaseEmbedTextValue { x: "{\"dupe\": \"\", \"dupe\": \"\"}" as jsontext::Value },
        want: "{\"dupe\":\"\",\"dupe\":\"\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/DuplicateName/NoCaseEmbedTextValue/ExactDifferent"), in: StructNoCaseEmbedTextValue { x: "{\"Aaa\": \"\", \"AaA\": \"\", \"AAa\": \"\", \"AAA\": \"\"}" as jsontext::Value }, want: "{\"Aaa\":\"\",\"AaA\":\"\",\"AAa\":\"\",\"AAA\":\"\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/DuplicateName/NoCaseEmbedTextValue/ExactConflict"),
        in: StructNoCaseEmbedTextValue { x: "{\"Aaa\": \"\", \"Aaa\": \"\"}" as jsontext::Value },
        want: "{\"Aaa\":\"\"",
        want_err: new_duplicate_name_error("", "\"Aaa\"" as [byte], len64("{\"Aaa\":\"\"")),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/DuplicateName/NoCaseEmbedTextValue/ExactConflict/AllowDuplicateNames"),
        opts: [jsontext::allow_duplicate_names(true)],
        in: StructNoCaseEmbedTextValue { x: "{\"Aaa\": \"\", \"Aaa\": \"\"}" as jsontext::Value },
        want: "{\"Aaa\":\"\",\"Aaa\":\"\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/DuplicateName/NoCaseEmbedTextValue/NoCaseConflict"),
        in: StructNoCaseEmbedTextValue { x: "{\"Aaa\": \"\", \"AaA\": \"\", \"aaa\": \"\"}" as jsontext::Value },
        want: "{\"Aaa\":\"\",\"AaA\":\"\"",
        want_err: new_duplicate_name_error("", "\"aaa\"" as [byte], len64("{\"Aaa\":\"\",\"AaA\":\"\"")),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/DuplicateName/NoCaseEmbedTextValue/NoCaseConflict/AllowDuplicateNames"),
        opts: [jsontext::allow_duplicate_names(true)],
        in: StructNoCaseEmbedTextValue { x: "{\"Aaa\": \"\", \"AaA\": \"\", \"aaa\": \"\"}" as jsontext::Value },
        want: "{\"Aaa\":\"\",\"AaA\":\"\",\"aaa\":\"\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/DuplicateName/NoCaseEmbedTextValue/ExactDifferentWithField"), in: StructNoCaseEmbedTextValue { aaa: "x", aa_a: "x", x: "{\"Aaa\": \"\"}" as jsontext::Value }, want: "{\"AAA\":\"x\",\"AaA\":\"x\",\"Aaa\":\"\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/DuplicateName/NoCaseEmbedTextValue/ExactConflictWithField"),
        in: StructNoCaseEmbedTextValue { aaa: "x", aa_a: "x", x: "{\"AAA\": \"\"}" as jsontext::Value },
        want: "{\"AAA\":\"x\",\"AaA\":\"x\"",
        want_err: new_duplicate_name_error("", "\"AAA\"" as [byte], len64("{\"AAA\":\"x\",\"AaA\":\"x\"")),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/DuplicateName/NoCaseEmbedTextValue/NoCaseConflictWithField"),
        in: StructNoCaseEmbedTextValue { aaa: "x", aa_a: "x", x: "{\"aaa\": \"\"}" as jsontext::Value },
        want: "{\"AAA\":\"x\",\"AaA\":\"x\"",
        want_err: new_duplicate_name_error("", "\"aaa\"" as [byte], len64("{\"AAA\":\"x\",\"AaA\":\"x\"")),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/DuplicateName/MatchCaseInsensitiveDelimiter"),
        in: StructNoCaseEmbedTextValue { aa_a: "x", x: "{\"aa_a\": \"\"}" as jsontext::Value },
        want: "{\"AaA\":\"x\"",
        want_err: new_duplicate_name_error("", "\"aa_a\"" as [byte], len64("{\"AaA\":\"x\"")),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/DuplicateName/MatchCaseSensitiveDelimiter"),
        opts: [jsonflags::MATCH_CASE_SENSITIVE_DELIMITER | 1],
        in: StructNoCaseEmbedTextValue { aa_a: "x", x: "{\"aa_a\": \"\"}" as jsontext::Value },
        want: "{\"AaA\":\"x\",\"aa_a\":\"\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/DuplicateName/MatchCaseInsensitiveNames+MatchCaseSensitiveDelimiter"),
        opts: [match_case_insensitive_names(true), jsonflags::MATCH_CASE_SENSITIVE_DELIMITER | 1],
        in: StructNoCaseEmbedTextValue { aa_a: "x", x: "{\"aa_a\": \"\"}" as jsontext::Value },
        want: "{\"AaA\":\"x\",\"aa_a\":\"\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/DuplicateName/MatchCaseInsensitiveNames+MatchCaseSensitiveDelimiter"),
        opts: [match_case_insensitive_names(true), jsonflags::MATCH_CASE_SENSITIVE_DELIMITER | 1],
        in: StructNoCaseEmbedTextValue { aa_b: "x", x: "{\"aa_b\": \"\"}" as jsontext::Value },
        want: "{\"AA_b\":\"x\"",
        want_err: new_duplicate_name_error("", "\"aa_b\"" as [byte], len64("{\"AA_b\":\"x\"")),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/DuplicateName/NoCaseEmbedMapStringAny/ExactDifferent"),
        in: StructNoCaseEmbedMapStringAny { x: { "Aaa": "", "AaA": "", "AAa": "", "AAA": "" } },
        want: "{\"AAA\":\"\",\"AAa\":\"\",\"AaA\":\"\",\"Aaa\":\"\"}",
        canonicalize: true,
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/DuplicateName/NoCaseEmbedMapStringAny/ExactDifferentWithField"), in: StructNoCaseEmbedMapStringAny { aaa: "x", aa_a: "x", x: { "Aaa": "" } }, want: "{\"AAA\":\"x\",\"AaA\":\"x\",\"Aaa\":\"\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/DuplicateName/NoCaseEmbedMapStringAny/ExactConflictWithField"),
        in: StructNoCaseEmbedMapStringAny { aaa: "x", aa_a: "x", x: { "AAA": "" } },
        want: "{\"AAA\":\"x\",\"AaA\":\"x\"",
        want_err: new_duplicate_name_error("", "\"AAA\"" as [byte], len64("{\"AAA\":\"x\",\"AaA\":\"x\"")),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/DuplicateName/NoCaseEmbedMapStringAny/NoCaseConflictWithField"),
        in: StructNoCaseEmbedMapStringAny { aaa: "x", aa_a: "x", x: { "aaa": "" } },
        want: "{\"AAA\":\"x\",\"AaA\":\"x\"",
        want_err: new_duplicate_name_error("", "\"aaa\"" as [byte], len64("{\"AAA\":\"x\",\"AaA\":\"x\"")),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Invalid/Conflicting"),
        in: StructConflicting {},
        want: "",
        want_err: em(errors::new("Go struct fields a and b conflict over JSON object name \"conflict\"")).with_type(0, t<StructConflicting>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Invalid/NoneExported"),
        in: StructNoneExported {},
        want: "",
        want_err: em(err_no_exported_fields).with_type(0, t<StructNoneExported>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Invalid/MalformedTag"),
        in: StructMalformedTag {},
        want: "",
        want_err: em(errors::new("Go struct field malformed has malformed `json` tag: invalid character '\"' at start of option (expecting Unicode letter)")).with_type(0, t<StructMalformedTag>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Invalid/UnexportedTag"),
        in: StructUnexportedTag {},
        want: "",
        want_err: em(errors::new("unexported Go struct field unexported cannot have non-ignored `json:\"name\"` tag")).with_type(0, t<StructUnexportedTag>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Invalid/ExportedEmbedded"),
        in: StructExportedEmbedded { NamedString: "hello" },
        want: "",
        want_err: em(errors::new("embedded Go struct field NamedString of non-struct type must be explicitly given a JSON name")).with_type(0, t<StructExportedEmbedded>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Valid/ExportedEmbedded"),
        opts: [jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in: StructExportedEmbedded { NamedString: "hello" },
        want: "{\"NamedString\":\"hello\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/Valid/ExportedEmbeddedTag"), in: StructExportedEmbeddedTag { NamedString: "hello" }, want: "{\"name\":\"hello\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Invalid/UnexportedEmbedded"),
        in: StructUnexportedEmbedded {},
        want: "",
        want_err: em(errors::new("embedded Go struct field NamedString_inner of non-struct type must be explicitly given a JSON name")).with_type(0, t<StructUnexportedEmbedded>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Valid/UnexportedEmbedded"),
        opts: [jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in: StructUnexportedEmbedded {},
        want: "{}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/Invalid/UnexportedEmbeddedTag"), in: StructUnexportedEmbeddedTag {}, want_err: em(errors::new("Go struct field NamedString_inner is not exported")).with_type(0, t<StructUnexportedEmbeddedTag>()) }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Valid/UnexportedEmbeddedTag"),
        opts: [jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in: StructUnexportedEmbeddedTag {},
        want: "{}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/Invalid/UnexportedEmbeddedMethodTag"),
        opts: [jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in: StructUnexportedEmbeddedMethodTag {},
        want: "{}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/UnexportedEmbeddedStruct/Zero"), in: StructUnexportedEmbeddedStruct {}, want: "{\"FizzBuzz\":0,\"Addr\":\"\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/UnexportedEmbeddedStruct/NonZero"), in: StructUnexportedEmbeddedStruct { StructOmitZeroAll: StructOmitZeroAll { bool: true }, fizz_buzz: 5, StructNestedAddr: StructNestedAddr { addr: netip::addr_from4(([byte; 4]) { 192, 168, 0, 1 }) } }, want: "{\"Bool\":true,\"FizzBuzz\":5,\"Addr\":\"192.168.0.1\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/UnexportedEmbeddedStructPointer/Nil"), in: StructUnexportedEmbeddedStructPointer {}, want: "{\"FizzBuzz\":0}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/UnexportedEmbeddedStructPointer/Zero"), in: StructUnexportedEmbeddedStructPointer { StructOmitZeroAll: &StructOmitZeroAll {}, fizz_buzz: 0, StructNestedAddr: &StructNestedAddr {} }, want: "{\"FizzBuzz\":0,\"Addr\":\"\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Structs/UnexportedEmbeddedStructPointer/NonZero"), in: StructUnexportedEmbeddedStructPointer { StructOmitZeroAll: &StructOmitZeroAll { bool: true }, fizz_buzz: 5, StructNestedAddr: &StructNestedAddr { addr: netip::addr_from4(([byte; 4]) { 192, 168, 0, 1 }) } }, want: "{\"Bool\":true,\"FizzBuzz\":5,\"Addr\":\"192.168.0.1\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Structs/IgnoreInvalidFormat"),
        opts: [invalid_format_option],
        in: struct {},
        want: "{}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Slices/Interface"), in: ([any]) { false, true, "hello", "world" as [byte], (-32) as int32, (-64) as NamedInt64, (+32) as uint32, (+64) as NamedUint64, 32.32 as float32, 64.64 as NamedFloat64 }, want: "[false,true,\"hello\",\"d29ybGQ=\",-32,-64,32,64,32.32,64.64]" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Slices/Invalid/Channel"),
        in: ([Channel<string>]) { nil },
        want: "[",
        want_err: em(nil).with_pos("[", "/0").with_type(0, t<Channel<string>>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Slices/RecursiveSlice"), in: RecursiveSlice { nil, RecursiveSlice::with_length(0), RecursiveSlice { nil }, RecursiveSlice { nil, RecursiveSlice::with_length(0) } }, want: "[[],[],[[]],[[],[]]]" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Slices/CyclicSlice"),
        in: function() -> RecursiveSlice {
            let mutable s = RecursiveSlice { RecursiveSlice::with_length(0) }
            s[0] = s
            return s
        }(),
        want: strings::repeat("[", START_DETECTING_CYCLES_AFTER) + "[",
        want_err: em(internal::err_cycle).with_pos(strings::repeat("[", START_DETECTING_CYCLES_AFTER + 1), strings::repeat("/0", START_DETECTING_CYCLES_AFTER + 1) as jsontext::Pointer).with_type(0, t<RecursiveSlice>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Slices/NonCyclicSlice"), in: function() -> [any] {
        let mutable v: [any] = [nil, nil]
        v[1] = v[..<1]
        {
            let mutable i = 1000
            while i > 0 {
                v = [v]
                i -= 1
            }
        }
        return v
    }(), want: strings::repeat("[", START_DETECTING_CYCLES_AFTER) + "[null,[null]]" + strings::repeat("]", START_DETECTING_CYCLES_AFTER) }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Slices/IgnoreInvalidFormat"),
        opts: [invalid_format_option],
        in: ([string]) { "hello", "goodbye" },
        want: "[\"hello\",\"goodbye\"]",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Arrays/Empty"), in: ([struct {}; 0])::zero(), want: "[]" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Arrays/Bool"), in: ([boolean; 2]) { false, true }, want: "[false,true]" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Arrays/String"), in: ([string; 2]) { "hello", "goodbye" }, want: "[\"hello\",\"goodbye\"]" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Arrays/Bytes"), in: ([[byte]; 2]) { "hello" as [byte], "goodbye" as [byte] }, want: "[\"aGVsbG8=\",\"Z29vZGJ5ZQ==\"]" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Arrays/Int"), in: ([int64; 2]) { math::MIN_INT64, math::MAX_INT64 }, want: "[-9223372036854775808,9223372036854775807]" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Arrays/Uint"), in: ([uint64; 2]) { 0, math::MAX_UINT64 }, want: "[0,18446744073709551615]" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Arrays/Float"), in: ([float; 2]) { -math::MAX_FLOAT64, +math::MAX_FLOAT64 }, want: "[-1.7976931348623157e+308,1.7976931348623157e+308]" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Arrays/Invalid/Channel"),
        in: &([Channel<string>; 1])::zero(),
        want: "[",
        want_err: em(nil).with_pos("[", "/0").with_type(0, t<Channel<string>>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Arrays/IgnoreInvalidFormat"),
        opts: [invalid_format_option],
        in: ([string; 2]) { "hello", "goodbye" },
        want: "[\"hello\",\"goodbye\"]",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Pointers/NilL0"), in: nil as &integer, want: "null" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Pointers/NilL1"), in: &(&integer)::zero(), want: "null" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Pointers/Bool"), in: addr(addr(true as boolean)), want: "true" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Pointers/String"), in: addr(addr("string" as string)), want: "\"string\"" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Pointers/Bytes"), in: addr(addr("bytes" as [byte])), want: "\"Ynl0ZXM=\"" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Pointers/Int"), in: addr(addr((-100) as integer)), want: "-100" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Pointers/Uint"), in: addr(addr(100 as uint)), want: "100" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Pointers/Float"), in: addr(addr(3.14159 as float)), want: "3.14159" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Pointers/CyclicPointer"),
        in: function() -> &RecursivePointer {
            let mutable p = &RecursivePointer {}
            p.p = p
            return p
        }(),
        want: strings::repeat("{\"P\":", START_DETECTING_CYCLES_AFTER) + "{\"P\"",
        want_err: em(internal::err_cycle).with_pos(strings::repeat("{\"P\":", START_DETECTING_CYCLES_AFTER + 1), strings::repeat("/P", START_DETECTING_CYCLES_AFTER + 1) as jsontext::Pointer).with_type(0, t<&RecursivePointer>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Pointers/IgnoreInvalidFormat"),
        opts: [invalid_format_option],
        in: addr(addr(true as boolean)),
        want: "true",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Interfaces/Nil/Empty"), in: ([any; 1]) { nil }, want: "[null]" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Interfaces/Nil/NonEmpty"), in: ([io::Reader; 1]) { nil }, want: "[null]" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Interfaces/IgnoreInvalidFormat"),
        opts: [invalid_format_option],
        in: ([io::Reader; 1]) { nil },
        want: "[null]",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Interfaces/Any"), in: struct { export x: any `json:"X"` } { x: ([any]) { nil, false, "", 0.0, ({string: any})::new(), ([any])::with_length(0), ([byte; 8])::zero() } }, want: "{\"X\":[null,false,\"\",0,{},[],\"AAAAAAAAAAA=\"]}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Interfaces/Any/Named"), in: struct { export x: NamedAny `json:"X"` } { x: ([NamedAny]) { nil, false, "", 0.0, ({string: NamedAny})::new(), ([NamedAny])::with_length(0), ([byte; 8])::zero() } }, want: "{\"X\":[null,false,\"\",0,{},[],\"AAAAAAAAAAA=\"]}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Interfaces/Any/Stringified"),
        opts: [stringify_numbers(true)],
        in: struct { export x: any `json:"X"` } { x: 0.0 },
        want: "{\"X\":\"0\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Interfaces/Any/MarshalFunc/Any"),
        opts: [with_marshalers(marshal_func(function(v: any) -> ([byte], Error) {
            return ("\"called\"" as [byte], nil)
        }))],
        in: struct { export x: any `json:"X"` } { x: ([any]) { nil, false, "", 0.0, ({string: any})::new(), ([any])::with_length(0) } },
        want: "\"called\"",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Interfaces/Any/MarshalFunc/Bool"),
        opts: [with_marshalers(marshal_func(function(v: boolean) -> ([byte], Error) {
            return ("\"called\"" as [byte], nil)
        }))],
        in: struct { export x: any `json:"X"` } { x: ([any]) { nil, false, "", 0.0, ({string: any})::new(), ([any])::with_length(0) } },
        want: "{\"X\":[null,\"called\",\"\",0,{},[]]}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Interfaces/Any/MarshalFunc/String"),
        opts: [with_marshalers(marshal_func(function(v: string) -> ([byte], Error) {
            return ("\"called\"" as [byte], nil)
        }))],
        in: struct { export x: any `json:"X"` } { x: ([any]) { nil, false, "", 0.0, ({string: any})::new(), ([any])::with_length(0) } },
        want: "{\"X\":[null,false,\"called\",0,{},[]]}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Interfaces/Any/MarshalFunc/Float64"),
        opts: [with_marshalers(marshal_func(function(v: float) -> ([byte], Error) {
            return ("\"called\"" as [byte], nil)
        }))],
        in: struct { export x: any `json:"X"` } { x: ([any]) { nil, false, "", 0.0, ({string: any})::new(), ([any])::with_length(0) } },
        want: "{\"X\":[null,false,\"\",\"called\",{},[]]}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Interfaces/Any/MarshalFunc/MapStringAny"),
        opts: [with_marshalers(marshal_func(function(v: {string: any}) -> ([byte], Error) {
            return ("\"called\"" as [byte], nil)
        }))],
        in: struct { export x: any `json:"X"` } { x: ([any]) { nil, false, "", 0.0, ({string: any})::new(), ([any])::with_length(0) } },
        want: "{\"X\":[null,false,\"\",0,\"called\",[]]}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Interfaces/Any/MarshalFunc/SliceAny"),
        opts: [with_marshalers(marshal_func(function(v: [any]) -> ([byte], Error) {
            return ("\"called\"" as [byte], nil)
        }))],
        in: struct { export x: any `json:"X"` } { x: ([any]) { nil, false, "", 0.0, ({string: any})::new(), ([any])::with_length(0) } },
        want: "{\"X\":\"called\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Interfaces/Any/MarshalFunc/Bytes"),
        opts: [with_marshalers(marshal_func(function(v: [byte; 8]) -> ([byte], Error) {
            return ("\"called\"" as [byte], nil)
        }))],
        in: struct { export x: any `json:"X"` } { x: ([byte; 8])::zero() },
        want: "{\"X\":\"called\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Interfaces/Any/Float/NaN"),
        in: struct { export x: any `json:"X"` } { x: math::nan() },
        want: "{\"X\"",
        want_err: em(fmt::errorf("unsupported value: %v", math::nan())).with_type(0, reflect::type_for<float>()).with_pos("{\"X\":", "/X"),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Interfaces/Any/Maps/Nil"), in: struct { export x: any `json:"X"` } { x: nil as {string: any} }, want: "{\"X\":{}}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Interfaces/Any/Maps/Nil/FormatNilMapAsNull"),
        opts: [format_nil_map_as_null(true)],
        in: struct { export x: any `json:"X"` } { x: nil as {string: any} },
        want: "{\"X\":null}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Interfaces/Any/Maps/Empty"), in: struct { export x: any `json:"X"` } { x: ({string: any})::new() }, want: "{\"X\":{}}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Interfaces/Any/Maps/Empty/Multiline"),
        opts: [jsontext::multiline(true), jsontext::with_indent("")],
        in: struct { export x: any `json:"X"` } { x: ({string: any})::new() },
        want: "{\n\"X\": {}\n}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Interfaces/Any/Maps/NonEmpty"), in: struct { export x: any `json:"X"` } { x: ({string: any}) { "fizz": "buzz" } }, want: "{\"X\":{\"fizz\":\"buzz\"}}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Interfaces/Any/Maps/Deterministic"),
        opts: [deterministic(true)],
        in: struct { export x: any `json:"X"` } { x: ({string: any}) { "alpha": "", "bravo": "" } },
        want: "{\"X\":{\"alpha\":\"\",\"bravo\":\"\"}}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Interfaces/Any/Maps/Deterministic+AllowInvalidUTF8+RejectDuplicateNames"),
        opts: [deterministic(true), jsontext::allow_invalid_utf8(true), jsontext::allow_duplicate_names(false)],
        in: struct { export x: any `json:"X"` } { x: ({string: any}) { "\xff": "", "\xfe": "" } },
        want: "{\"X\":{\"�\":\"\"",
        want_err: new_duplicate_name_error("/X", "\"�\"" as [byte], len64("{\"X\":{\"�\":\"\",")),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Interfaces/Any/Maps/Deterministic+AllowInvalidUTF8+AllowDuplicateNames"),
        opts: [deterministic(true), jsontext::allow_invalid_utf8(true), jsontext::allow_duplicate_names(true)],
        in: struct { export x: any `json:"X"` } { x: ({string: any}) { "\xff": "alpha", "\xfe": "bravo" } },
        want: "{\"X\":{\"�\":\"bravo\",\"�\":\"alpha\"}}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Interfaces/Any/Maps/RejectInvalidUTF8"),
        in: struct { export x: any `json:"X"` } { x: ({string: any}) { "\xff": "", "\xfe": "" } },
        want: "{\"X\":{",
        want_err: new_invalid_utf8_error(len64("{\"X\":{"), "/X"),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Interfaces/Any/Maps/AllowInvalidUTF8+RejectDuplicateNames"),
        opts: [jsontext::allow_invalid_utf8(true)],
        in: struct { export x: any `json:"X"` } { x: ({string: any}) { "\xff": "", "\xfe": "" } },
        want: "{\"X\":{\"�\":\"\"",
        want_err: new_duplicate_name_error("/X", "\"�\"" as [byte], len64("{\"X\":{\"�\":\"\",")),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Interfaces/Any/Maps/AllowInvalidUTF8+AllowDuplicateNames"),
        opts: [jsontext::allow_invalid_utf8(true), jsontext::allow_duplicate_names(true)],
        in: struct { export x: any `json:"X"` } { x: ({string: any}) { "\xff": "", "\xfe": "" } },
        want: "{\"X\":{\"�\":\"\",\"�\":\"\"}}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Interfaces/Any/Maps/Cyclic"),
        in: function() -> any {
            let mutable m = ({string: any})::new()
            m[""] = m
            return struct { export x: any `json:"X"` } { x: m }
        }(),
        want: "{\"X\"" + strings::repeat(":{\"\"", START_DETECTING_CYCLES_AFTER),
        want_err: em(internal::err_cycle).with_pos("{\"X\":" + strings::repeat("{\"\":", START_DETECTING_CYCLES_AFTER), "/X" + (strings::repeat("/", START_DETECTING_CYCLES_AFTER) as jsontext::Pointer)).with_type(0, t<{string: any}>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Interfaces/Any/Slices/Nil"), in: struct { export x: any `json:"X"` } { x: nil as [any] }, want: "{\"X\":[]}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Interfaces/Any/Slices/Nil/FormatNilSliceAsNull"),
        opts: [format_nil_slice_as_null(true)],
        in: struct { export x: any `json:"X"` } { x: nil as [any] },
        want: "{\"X\":null}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Interfaces/Any/Slices/Empty"), in: struct { export x: any `json:"X"` } { x: ([any])::with_length(0) }, want: "{\"X\":[]}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Interfaces/Any/Slices/Empty/Multiline"),
        opts: [jsontext::multiline(true), jsontext::with_indent("")],
        in: struct { export x: any `json:"X"` } { x: ([any])::with_length(0) },
        want: "{\n\"X\": []\n}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Interfaces/Any/Slices/NonEmpty"), in: struct { export x: any `json:"X"` } { x: ([any]) { "fizz", "buzz" } }, want: "{\"X\":[\"fizz\",\"buzz\"]}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Interfaces/Any/Slices/Cyclic"),
        in: function() -> any {
            let mutable s = ([any])::with_length(1)
            s[0] = s
            return struct { export x: any `json:"X"` } { x: s }
        }(),
        want: "{\"X\":" + strings::repeat("[", START_DETECTING_CYCLES_AFTER),
        want_err: em(internal::err_cycle).with_pos("{\"X\":" + strings::repeat("[", START_DETECTING_CYCLES_AFTER), "/X" + (strings::repeat("/0", START_DETECTING_CYCLES_AFTER) as jsontext::Pointer)).with_type(0, t<[any]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Methods/NilPointer"), in: struct { export x: &AllMethods `json:"X"` } { x: nil as &AllMethods }, want: "{\"X\":null}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Methods/NilInterface"), in: struct { export x: MarshalerTo `json:"X"` } { x: nil as &AllMethods }, want: "{\"X\":null}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Methods/AllMethods"), in: struct { export x: &AllMethods `json:"X"` } { x: &AllMethods { method: "MarshalJSONTo", value: "\"hello\"" as [byte] } }, want: "{\"X\":\"hello\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Methods/AllMethodsExceptJSONv2"), in: struct { export x: &AllMethodsExceptJSONv2 `json:"X"` } { x: &AllMethodsExceptJSONv2 { all_methods: AllMethods { method: "MarshalJSON", value: "\"hello\"" as [byte] } } }, want: "{\"X\":\"hello\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Methods/AllMethodsExceptJSONv1"), in: struct { export x: &AllMethodsExceptJSONv1 `json:"X"` } { x: &AllMethodsExceptJSONv1 { all_methods: AllMethods { method: "MarshalJSONTo", value: "\"hello\"" as [byte] } } }, want: "{\"X\":\"hello\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Methods/AllMethodsExceptText"), in: struct { export x: &AllMethodsExceptText `json:"X"` } { x: &AllMethodsExceptText { all_methods: AllMethods { method: "MarshalJSONTo", value: "\"hello\"" as [byte] } } }, want: "{\"X\":\"hello\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Methods/OnlyMethodJSONv2"), in: struct { export x: &OnlyMethodJSONv2 `json:"X"` } { x: &OnlyMethodJSONv2 { all_methods: AllMethods { method: "MarshalJSONTo", value: "\"hello\"" as [byte] } } }, want: "{\"X\":\"hello\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Methods/OnlyMethodJSONv1"), in: struct { export x: &OnlyMethodJSONv1 `json:"X"` } { x: &OnlyMethodJSONv1 { all_methods: AllMethods { method: "MarshalJSON", value: "\"hello\"" as [byte] } } }, want: "{\"X\":\"hello\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Methods/OnlyMethodText"), in: struct { export x: &OnlyMethodText `json:"X"` } { x: &OnlyMethodText { all_methods: AllMethods { method: "MarshalText", value: "hello" as [byte] } } }, want: "{\"X\":\"hello\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Methods/IP"), in: net::i_pv4(192, 168, 0, 100), want: "\"192.168.0.100\"" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Methods/NetIP"), in: struct { export addr: netip::Addr `json:"Addr"`, export addr_port: netip::AddrPort `json:"AddrPort"`, export prefix: netip::Prefix `json:"Prefix"` } { addr: netip::addr_from4(([byte; 4]) { 1, 2, 3, 4 }), addr_port: netip::addr_port_from(netip::addr_from4(([byte; 4]) { 1, 2, 3, 4 }), 1234), prefix: netip::prefix_from(netip::addr_from4(([byte; 4]) { 1, 2, 3, 4 }), 24) }, want: "{\"Addr\":\"1.2.3.4\",\"AddrPort\":\"1.2.3.4:1234\",\"Prefix\":\"1.2.3.4/24\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Methods/Anonymous"), in: struct { export x: Anon_arshal_test_0 `json:"X"` } { x: Anon_arshal_test_0 { all_methods: AllMethods { method: "MarshalJSONTo", value: "\"hello\"" as [byte] } } }, want: "{\"X\":\"hello\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Methods/Addressable"), in: struct { export v: AllMethods `json:"V"`, export m: {string: AllMethods} `json:"M"`, export i: any `json:"I"` } { v: AllMethods { method: "MarshalJSONTo", value: "\"hello\"" as [byte] }, m: { "K": AllMethods { method: "MarshalJSONTo", value: "\"hello\"" as [byte] } }, i: AllMethods { method: "MarshalJSONTo", value: "\"hello\"" as [byte] } }, want: "{\"V\":\"hello\",\"M\":{\"K\":\"hello\"},\"I\":\"hello\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Methods/MapKey/JSONv2"),
        in: ({StructMethodJSONv2: string}) { StructMethodJSONv2 { value: "k1" }: "v1", StructMethodJSONv2 { value: "k2" }: "v2" },
        want: "{\"k1\":\"v1\",\"k2\":\"v2\"}",
        canonicalize: true,
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Methods/MapKey/JSONv1"),
        in: ({StructMethodJSONv1: string}) { StructMethodJSONv1 { value: "k1" }: "v1", StructMethodJSONv1 { value: "k2" }: "v2" },
        want: "{\"k1\":\"v1\",\"k2\":\"v2\"}",
        canonicalize: true,
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Methods/MapKey/Text"),
        in: ({StructMethodText: string}) { StructMethodText { value: "k1" }: "v1", StructMethodText { value: "k2" }: "v2" },
        want: "{\"k1\":\"v1\",\"k2\":\"v2\"}",
        canonicalize: true,
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Methods/JSONv2/ErrUnsupported"),
        opts: [deterministic(true)],
        in: UnsupportedMethodJSONv2 { "fizz": 123 },
        want: "{\"called\":1,\"fizz\":123}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Methods/Invalid/JSONv2/Error"), in: function(_: &jsontext::Encoder) -> Error {
        return err_some_error
    } as MarshalJSONv2Func, want_err: em(err_some_error).with_type(0, t<MarshalJSONv2Func>()) }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Methods/Invalid/JSONv2/TooFew"), in: function(_: &jsontext::Encoder) -> Error {
        return nil
    } as MarshalJSONv2Func, want_err: em(err_non_singular_value).with_type(0, t<MarshalJSONv2Func>()) }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Methods/Invalid/JSONv2/TooMany"),
        in: function(mutable enc: &jsontext::Encoder) -> Error {
            enc.write_token(jsontext::null)
            enc.write_token(jsontext::null)
            return nil
        } as MarshalJSONv2Func,
        want: "nullnull",
        want_err: em(err_non_singular_value).with_pos("nullnull", "").with_type(0, t<MarshalJSONv2Func>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Methods/Invalid/JSONv2/ErrUnsupported"), in: function(enc: &jsontext::Encoder) -> Error {
        return errors::err_unsupported
    } as MarshalJSONv2Func, want_err: em(nil).with_type(0, t<MarshalJSONv2Func>()) }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Methods/Invalid/JSONv1/Error"), in: function() -> ([byte], Error) {
        return (nil, err_some_error)
    } as MarshalJSONv1Func, want_err: em(err_some_error).with_type(0, t<MarshalJSONv1Func>()) }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Methods/Invalid/JSONv1/Syntax"), in: function() -> ([byte], Error) {
        return ("invalid" as [byte], nil)
    } as MarshalJSONv1Func, want_err: em(new_invalid_character_error("i", "at start of value", 0, "")).with_type(0, t<MarshalJSONv1Func>()) }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Methods/Invalid/JSONv1/ErrUnsupported"), in: function() -> ([byte], Error) {
        return (nil, errors::err_unsupported)
    } as MarshalJSONv1Func, want_err: em(errors::new("MarshalJSON method may not return errors.ErrUnsupported")).with_type(0, t<MarshalJSONv1Func>()) }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Methods/AppendText"), in: function(b: [byte]) -> ([byte], Error) {
        return (b.extend("hello"), nil)
    } as AppendTextFunc, want: "\"hello\"" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Methods/AppendText/Error"), in: function(b: [byte]) -> ([byte], Error) {
        return (b.extend("hello"), err_some_error)
    } as AppendTextFunc, want_err: em(err_some_error).with_type(0, t<AppendTextFunc>()) }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Methods/AppendText/NeedEscape"), in: function(b: [byte]) -> ([byte], Error) {
        return (b.extend("\""), nil)
    } as AppendTextFunc, want: "\"\\\"\"" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Methods/AppendText/RejectInvalidUTF8"), in: function(b: [byte]) -> ([byte], Error) {
        return (b.extend("\xde\xad\xbe\xef"), nil)
    } as AppendTextFunc, want_err: em(new_invalid_utf8_error(0, "")).with_type(0, t<AppendTextFunc>()) }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Methods/AppendText/AllowInvalidUTF8"),
        opts: [jsontext::allow_invalid_utf8(true)],
        in: function(b: [byte]) -> ([byte], Error) {
            return (b.extend("\xde\xad\xbe\xef"), nil)
        } as AppendTextFunc,
        want: "\"\xde\xad\ufffd\ufffd\"",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Methods/Invalid/Text/Error"), in: function() -> ([byte], Error) {
        return (nil, err_some_error)
    } as MarshalTextFunc, want_err: em(err_some_error).with_type(0, t<MarshalTextFunc>()) }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Methods/Text/RejectInvalidUTF8"), in: function() -> ([byte], Error) {
        return ("\xde\xad\xbe\xef" as [byte], nil)
    } as MarshalTextFunc, want_err: em(new_invalid_utf8_error(0, "")).with_type(0, t<MarshalTextFunc>()) }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Methods/Text/AllowInvalidUTF8"),
        opts: [jsontext::allow_invalid_utf8(true)],
        in: function() -> ([byte], Error) {
            return ("\xde\xad\xbe\xef" as [byte], nil)
        } as MarshalTextFunc,
        want: "\"\xde\xad\ufffd\ufffd\"",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Methods/Invalid/Text/ErrUnsupported"), in: function() -> ([byte], Error) {
        return (nil, errors::err_unsupported)
    } as MarshalTextFunc, want_err: em(wrap_err_unsupported(errors::err_unsupported, "MarshalText method")).with_type(0, t<MarshalTextFunc>()) }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Methods/Invalid/MapKey/JSONv2/Syntax"),
        in: ({any: string}) { addr(function(mutable enc: &jsontext::Encoder) -> Error {
            return enc.write_token(jsontext::null)
        } as MarshalJSONv2Func): "invalid" },
        want: "{",
        want_err: em(new_non_string_name_error(len64("{"), "")).with_pos("{", "").with_type(0, t<MarshalJSONv2Func>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Methods/Invalid/MapKey/JSONv1/Syntax"),
        in: ({any: string}) { addr(function() -> ([byte], Error) {
            return ("null" as [byte], nil)
        } as MarshalJSONv1Func): "invalid" },
        want: "{",
        want_err: em(new_non_string_name_error(len64("{"), "")).with_pos("{", "").with_type(0, t<MarshalJSONv1Func>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Bool/V1"),
        opts: [with_marshalers(marshal_func(function(_: boolean) -> ([byte], Error) {
            return ("\"called\"" as [byte], nil)
        }))],
        in: true,
        want: "\"called\"",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Bool/Empty"),
        opts: [with_marshalers(nil)],
        in: true,
        want: "true",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/NamedBool/V1/NoMatch"),
        opts: [with_marshalers(marshal_func(function(_: NamedBool) -> ([byte], Error) {
            return (nil, err_must_not_call)
        }))],
        in: true,
        want: "true",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/NamedBool/V1/Match"),
        opts: [with_marshalers(marshal_func(function(_: NamedBool) -> ([byte], Error) {
            return ("\"called\"" as [byte], nil)
        }))],
        in: true as NamedBool,
        want: "\"called\"",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/PointerBool/V1/Match"),
        opts: [with_marshalers(marshal_func(function(v: &boolean) -> ([byte], Error) {
            _ = *v
            return ("\"called\"" as [byte], nil)
        }))],
        in: true,
        want: "\"called\"",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Bool/V2"),
        opts: [with_marshalers(marshal_to_func(function(mutable enc: &jsontext::Encoder, v: boolean) -> Error {
            return enc.write_token(jsontext::string_val("called"))
        }))],
        in: true,
        want: "\"called\"",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/NamedBool/V2/NoMatch"),
        opts: [with_marshalers(marshal_to_func(function(enc: &jsontext::Encoder, v: NamedBool) -> Error {
            return err_must_not_call
        }))],
        in: true,
        want: "true",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/NamedBool/V2/Match"),
        opts: [with_marshalers(marshal_to_func(function(mutable enc: &jsontext::Encoder, v: NamedBool) -> Error {
            return enc.write_token(jsontext::string_val("called"))
        }))],
        in: true as NamedBool,
        want: "\"called\"",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/PointerBool/V2/Match"),
        opts: [with_marshalers(marshal_to_func(function(mutable enc: &jsontext::Encoder, v: &boolean) -> Error {
            _ = *v
            return enc.write_token(jsontext::string_val("called"))
        }))],
        in: true,
        want: "\"called\"",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Bool/Empty1/NoMatch"),
        opts: [with_marshalers(&Marshalers {})],
        in: true,
        want: "true",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Bool/Empty2/NoMatch"),
        opts: [with_marshalers(join_marshalers())],
        in: true,
        want: "true",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Bool/V1/DirectError"),
        opts: [with_marshalers(marshal_func(function(_: boolean) -> ([byte], Error) {
            return (nil, err_some_error)
        }))],
        in: true,
        want_err: em(err_some_error).with_type(0, t<boolean>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Bool/V1/SkipError"),
        opts: [with_marshalers(marshal_func(function(_: boolean) -> ([byte], Error) {
            return (nil, errors::err_unsupported)
        }))],
        in: true,
        want_err: em(wrap_err_unsupported(errors::err_unsupported, "marshal function of type func(T) ([]byte, error)")).with_type(0, t<boolean>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Bool/V1/InvalidValue"),
        opts: [with_marshalers(marshal_func(function(_: boolean) -> ([byte], Error) {
            return ("invalid" as [byte], nil)
        }))],
        in: true,
        want_err: em(new_invalid_character_error("i", "at start of value", 0, "")).with_type(0, t<boolean>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Bool/V2/DirectError"),
        opts: [with_marshalers(marshal_to_func(function(enc: &jsontext::Encoder, v: boolean) -> Error {
            return err_some_error
        }))],
        in: true,
        want_err: em(err_some_error).with_type(0, t<boolean>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Bool/V2/TooFew"),
        opts: [with_marshalers(marshal_to_func(function(enc: &jsontext::Encoder, v: boolean) -> Error {
            return nil
        }))],
        in: true,
        want_err: em(err_non_singular_value).with_type(0, t<boolean>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Bool/V2/TooMany"),
        opts: [with_marshalers(marshal_to_func(function(mutable enc: &jsontext::Encoder, v: boolean) -> Error {
            enc.write_value("\"hello\"" as [byte])
            enc.write_value("\"world\"" as [byte])
            return nil
        }))],
        in: true,
        want: "\"hello\"\"world\"",
        want_err: em(err_non_singular_value).with_pos("\"hello\"\"world\"", "").with_type(0, t<boolean>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Bool/V2/Skipped"),
        opts: [with_marshalers(marshal_to_func(function(enc: &jsontext::Encoder, v: boolean) -> Error {
            return errors::err_unsupported
        }))],
        in: true,
        want: "true",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Bool/V2/ProcessBeforeSkip"),
        opts: [with_marshalers(marshal_to_func(function(mutable enc: &jsontext::Encoder, v: boolean) -> Error {
            enc.write_value("\"hello\"" as [byte])
            return errors::err_unsupported
        }))],
        in: true,
        want: "\"hello\"",
        want_err: em(err_unsupported_mutation).with_pos("\"hello\"", "").with_type(0, t<boolean>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Bool/V2/WrappedUnsupportedError"),
        opts: [with_marshalers(marshal_to_func(function(enc: &jsontext::Encoder, v: boolean) -> Error {
            return fmt::errorf("wrap: %w", errors::err_unsupported)
        }))],
        in: true,
        want: "true",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Map/Key/NoCaseString/V1"),
        opts: [with_marshalers(marshal_func(function(v: NocaseString) -> ([byte], Error) {
            return ("\"called\"" as [byte], nil)
        }))],
        in: ({NocaseString: string}) { "hello": "world" },
        want: "{\"called\":\"world\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Map/Key/PointerNoCaseString/V1"),
        opts: [with_marshalers(marshal_func(function(v: &NocaseString) -> ([byte], Error) {
            _ = *v
            return ("\"called\"" as [byte], nil)
        }))],
        in: ({NocaseString: string}) { "hello": "world" },
        want: "{\"called\":\"world\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Map/Key/TextMarshaler/V1"),
        opts: [with_marshalers(marshal_func(function(v: encoding::TextMarshaler) -> ([byte], Error) {
            _ = *assert_as<&NocaseString>(v)
            return ("\"called\"" as [byte], nil)
        }))],
        in: ({NocaseString: string}) { "hello": "world" },
        want: "{\"called\":\"world\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Map/Key/NoCaseString/V1/InvalidValue"),
        opts: [with_marshalers(marshal_func(function(v: NocaseString) -> ([byte], Error) {
            return ("null" as [byte], nil)
        }))],
        in: ({NocaseString: string}) { "hello": "world" },
        want: "{",
        want_err: em(new_non_string_name_error(len64("{"), "")).with_pos("{", "").with_type(0, t<NocaseString>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Map/Key/NoCaseString/V2/InvalidKind"),
        opts: [with_marshalers(marshal_func(function(v: NocaseString) -> ([byte], Error) {
            return ("null" as [byte], nil)
        }))],
        in: ({NocaseString: string}) { "hello": "world" },
        want: "{",
        want_err: em(new_non_string_name_error(len64("{"), "")).with_pos("{", "").with_type(0, t<NocaseString>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Map/Key/String/V1/DuplicateName"),
        opts: [with_marshalers(marshal_func(function(v: string) -> ([byte], Error) {
            return ("\"name\"" as [byte], nil)
        }))],
        in: ({string: string}) { "name1": "value", "name2": "value" },
        want: "{\"name\":\"name\"",
        want_err: em(new_duplicate_name_error("", "\"name\"" as [byte], len64("{\"name\":\"name\","))).with_pos("{\"name\":\"name\",", "").with_type(0, t<string>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Map/Key/NoCaseString/V2"),
        opts: [with_marshalers(marshal_to_func(function(mutable enc: &jsontext::Encoder, v: NocaseString) -> Error {
            return enc.write_value("\"called\"" as [byte])
        }))],
        in: ({NocaseString: string}) { "hello": "world" },
        want: "{\"called\":\"world\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Map/Key/PointerNoCaseString/V2"),
        opts: [with_marshalers(marshal_to_func(function(mutable enc: &jsontext::Encoder, v: &NocaseString) -> Error {
            _ = *v
            return enc.write_value("\"called\"" as [byte])
        }))],
        in: ({NocaseString: string}) { "hello": "world" },
        want: "{\"called\":\"world\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Map/Key/TextMarshaler/V2"),
        opts: [with_marshalers(marshal_to_func(function(mutable enc: &jsontext::Encoder, v: encoding::TextMarshaler) -> Error {
            _ = *assert_as<&NocaseString>(v)
            return enc.write_value("\"called\"" as [byte])
        }))],
        in: ({NocaseString: string}) { "hello": "world" },
        want: "{\"called\":\"world\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Map/Key/NoCaseString/V2/InvalidToken"),
        opts: [with_marshalers(marshal_to_func(function(mutable enc: &jsontext::Encoder, v: NocaseString) -> Error {
            return enc.write_token(jsontext::null)
        }))],
        in: ({NocaseString: string}) { "hello": "world" },
        want: "{",
        want_err: em(new_non_string_name_error(len64("{"), "")).with_pos("{", "").with_type(0, t<NocaseString>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Map/Key/NoCaseString/V2/InvalidValue"),
        opts: [with_marshalers(marshal_to_func(function(mutable enc: &jsontext::Encoder, v: NocaseString) -> Error {
            return enc.write_value("null" as [byte])
        }))],
        in: ({NocaseString: string}) { "hello": "world" },
        want: "{",
        want_err: em(new_non_string_name_error(len64("{"), "")).with_pos("{", "").with_type(0, t<NocaseString>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Map/Value/NoCaseString/V1"),
        opts: [with_marshalers(marshal_func(function(v: NocaseString) -> ([byte], Error) {
            return ("\"called\"" as [byte], nil)
        }))],
        in: ({string: NocaseString}) { "hello": "world" },
        want: "{\"hello\":\"called\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Map/Value/PointerNoCaseString/V1"),
        opts: [with_marshalers(marshal_func(function(v: &NocaseString) -> ([byte], Error) {
            _ = *v
            return ("\"called\"" as [byte], nil)
        }))],
        in: ({string: NocaseString}) { "hello": "world" },
        want: "{\"hello\":\"called\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Map/Value/TextMarshaler/V1"),
        opts: [with_marshalers(marshal_func(function(v: encoding::TextMarshaler) -> ([byte], Error) {
            _ = *assert_as<&NocaseString>(v)
            return ("\"called\"" as [byte], nil)
        }))],
        in: ({string: NocaseString}) { "hello": "world" },
        want: "{\"hello\":\"called\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Map/Value/NoCaseString/V2"),
        opts: [with_marshalers(marshal_to_func(function(mutable enc: &jsontext::Encoder, v: NocaseString) -> Error {
            return enc.write_value("\"called\"" as [byte])
        }))],
        in: ({string: NocaseString}) { "hello": "world" },
        want: "{\"hello\":\"called\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Map/Value/PointerNoCaseString/V2"),
        opts: [with_marshalers(marshal_to_func(function(mutable enc: &jsontext::Encoder, v: &NocaseString) -> Error {
            _ = *v
            return enc.write_value("\"called\"" as [byte])
        }))],
        in: ({string: NocaseString}) { "hello": "world" },
        want: "{\"hello\":\"called\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Map/Value/TextMarshaler/V2"),
        opts: [with_marshalers(marshal_to_func(function(mutable enc: &jsontext::Encoder, v: encoding::TextMarshaler) -> Error {
            _ = *assert_as<&NocaseString>(v)
            return enc.write_value("\"called\"" as [byte])
        }))],
        in: ({string: NocaseString}) { "hello": "world" },
        want: "{\"hello\":\"called\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Funtions/Struct/Fields"),
        opts: [with_marshalers(join_marshalers(marshal_func(function(v: boolean) -> ([byte], Error) {
            return ("\"called1\"" as [byte], nil)
        }), marshal_func(function(v: &string) -> ([byte], Error) {
            return ("\"called2\"" as [byte], nil)
        }), marshal_to_func(function(mutable enc: &jsontext::Encoder, v: [byte]) -> Error {
            return enc.write_value("\"called3\"" as [byte])
        }), marshal_to_func(function(mutable enc: &jsontext::Encoder, v: &int64) -> Error {
            return enc.write_value("\"called4\"" as [byte])
        })))],
        in: StructScalars {},
        want: "{\"Bool\":\"called1\",\"String\":\"called2\",\"Bytes\":\"called3\",\"Int\":\"called4\",\"Uint\":0,\"Float\":0}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Struct/OmitEmpty"),
        opts: [with_marshalers(join_marshalers(marshal_func(function(v: boolean) -> ([byte], Error) {
            return ("null" as [byte], nil)
        }), marshal_func(function(v: string) -> ([byte], Error) {
            return ("\"called1\"" as [byte], nil)
        }), marshal_func(function(v: &StringMarshalNonEmpty) -> ([byte], Error) {
            return ("\"\"" as [byte], nil)
        }), marshal_to_func(function(mutable enc: &jsontext::Encoder, v: BytesMarshalNonEmpty) -> Error {
            return enc.write_value("{}" as [byte])
        }), marshal_to_func(function(mutable enc: &jsontext::Encoder, v: &float) -> Error {
            return enc.write_value("[]" as [byte])
        }), marshal_func(function(v: MapMarshalNonEmpty) -> ([byte], Error) {
            return ("\"called2\"" as [byte], nil)
        }), marshal_func(function(v: [string]) -> ([byte], Error) {
            return ("\"called3\"" as [byte], nil)
        }), marshal_to_func(function(mutable enc: &jsontext::Encoder, v: &SliceMarshalNonEmpty) -> Error {
            return enc.write_value("\"called4\"" as [byte])
        })))],
        in: StructOmitEmptyAll {},
        want: "{\"String\":\"called1\",\"MapNonEmpty\":\"called2\",\"Slice\":\"called3\",\"SliceNonEmpty\":\"called4\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Struct/OmitZero"),
        opts: [with_marshalers(join_marshalers(marshal_func(function(v: boolean) -> ([byte], Error) {
            panic("should not be called")
        }), marshal_func(function(v: &string) -> ([byte], Error) {
            panic("should not be called")
        }), marshal_to_func(function(enc: &jsontext::Encoder, v: [byte]) -> Error {
            panic("should not be called")
        }), marshal_to_func(function(enc: &jsontext::Encoder, v: &int64) -> Error {
            panic("should not be called")
        })))],
        in: StructOmitZeroAll {},
        want: "{}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Struct/Embedded"),
        opts: [with_marshalers(join_marshalers(marshal_func(function(v: StructEmbeddedL1) -> ([byte], Error) {
            panic("should not be called")
        }), marshal_to_func(function(enc: &jsontext::Encoder, v: &StructEmbed2) -> Error {
            panic("should not be called")
        })))],
        in: StructEmbedded {},
        want: "{\"D\":\"\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Slice/Elem"),
        opts: [with_marshalers(marshal_func(function(v: boolean) -> ([byte], Error) {
            return (("\"" + strconv::format_bool(v) + "\"") as [byte], nil)
        }))],
        in: ([boolean]) { true, false },
        want: "[\"true\",\"false\"]",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Array/Elem"),
        opts: [with_marshalers(marshal_to_func(function(mutable enc: &jsontext::Encoder, v: &boolean) -> Error {
            return enc.write_value(("\"" + strconv::format_bool(*v) + "\"") as [byte])
        }))],
        in: ([boolean; 2]) { true, false },
        want: "[\"true\",\"false\"]",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Pointer/Nil"),
        opts: [with_marshalers(marshal_to_func(function(enc: &jsontext::Encoder, v: &boolean) -> Error {
            panic("should not be called")
        }))],
        in: struct { export x: &boolean `json:"X"` } { x: nil },
        want: "{\"X\":null}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Pointer/NonNil"),
        opts: [with_marshalers(marshal_to_func(function(mutable enc: &jsontext::Encoder, v: &boolean) -> Error {
            return enc.write_value("\"called\"" as [byte])
        }))],
        in: struct { export x: &boolean `json:"X"` } { x: addr(false) },
        want: "{\"X\":\"called\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Interface/Nil"),
        opts: [with_marshalers(marshal_to_func(function(enc: &jsontext::Encoder, v: fmt::Stringer) -> Error {
            panic("should not be called")
        }))],
        in: struct { export x: fmt::Stringer `json:"X"` } { x: nil },
        want: "{\"X\":null}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Interface/NonNil/MatchInterface"),
        opts: [with_marshalers(marshal_to_func(function(mutable enc: &jsontext::Encoder, v: fmt::Stringer) -> Error {
            return enc.write_value("\"called\"" as [byte])
        }))],
        in: struct { export x: fmt::Stringer `json:"X"` } { x: ValueStringer {} },
        want: "{\"X\":\"called\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Interface/NonNil/MatchConcrete"),
        opts: [with_marshalers(marshal_to_func(function(mutable enc: &jsontext::Encoder, v: ValueStringer) -> Error {
            return enc.write_value("\"called\"" as [byte])
        }))],
        in: struct { export x: fmt::Stringer `json:"X"` } { x: ValueStringer {} },
        want: "{\"X\":\"called\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Interface/NonNil/MatchPointer"),
        opts: [with_marshalers(marshal_to_func(function(mutable enc: &jsontext::Encoder, v: &ValueStringer) -> Error {
            return enc.write_value("\"called\"" as [byte])
        }))],
        in: struct { export x: fmt::Stringer `json:"X"` } { x: ValueStringer {} },
        want: "{\"X\":\"called\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Interface/Any"),
        opts: [with_marshalers(function() -> &Marshalers {
            struct P {
                export d: integer `json:"D"`,
                export n: int64 `json:"N"`,
            }
            struct PV {
                export p: P `json:"P"`,
                export v: any `json:"V"`,
            }
            let mutable last_checks: [() -> Error] = nil
            let check_last = function() -> Error {
                for fn in last_checks {
                    {
                        let err = fn()
                        if err != nil {
                            return err
                        }
                    }
                }
                return errors::err_unsupported
            }
            let make_value_checker = function(name: string, mutable want: [PV]) -> (&jsontext::Encoder, any) -> Error {
                let check_next = function(e: &jsontext::Encoder, v: any) -> Error {
                    let xe = export_item.encoder(e)
                    let p = P { d: xe.state.tokens.stack.length(), n: xe.state.tokens.last.length() }
                    let rv = reflect::value_of(v)
                    let pv = PV { p: p, v: v }
                    when {
                        want.length() == 0 => {
                            return fmt::errorf("%s: %v: got more values than expected", name, p)
                        }
                        not rv.is_valid() or rv.kind() != reflect::POINTER or rv.is_nil() => {
                            return fmt::errorf("%s: %v: got %#v, want non-nil pointer type", name, p, v)
                        }
                        not reflect::deep_equal(pv, want[0]) => {
                            return fmt::errorf("%s:\n\tgot  %#v\n\twant %#v", name, pv, want[0])
                        }
                        _ => {
                            want = want[1..]
                            return errors::err_unsupported
                        }
                    }
                }
                last_checks = last_checks.appending(function() -> Error {
                    if want.length() > 0 {
                        return fmt::errorf("%s: did not get enough values, want %d more", name, want.length())
                    }
                    return nil
                })
                return check_next
            }
            let make_position_checker = function(name: string, mutable want: [P]) -> (&jsontext::Encoder, any) -> Error {
                let check_next = function(e: &jsontext::Encoder, v: any) -> Error {
                    let xe = export_item.encoder(e)
                    let p = P { d: xe.state.tokens.stack.length(), n: xe.state.tokens.last.length() }
                    when {
                        want.length() == 0 => {
                            return fmt::errorf("%s: %v: got more values than wanted", name, p)
                        }
                        p != want[0] => {
                            return fmt::errorf("%s: got %v, want %v", name, p, want[0])
                        }
                        _ => {
                            want = want[1..]
                            return errors::err_unsupported
                        }
                    }
                }
                last_checks = last_checks.appending(function() -> Error {
                    if want.length() > 0 {
                        return fmt::errorf("%s: did not get enough values, want %d more", name, want.length())
                    }
                    return nil
                })
                return check_next
            }
            let want_any: [PV] = [
                PV { p: P { d: 0, n: 0 }, v: addr(([any]) { nil, ValueStringer {}, nil as &ValueStringer, addr(ValueStringer {}), nil as &&ValueStringer, addr(nil as &ValueStringer), addr(addr(ValueStringer {})), PointerStringer {}, nil as &PointerStringer, addr(PointerStringer {}), nil as &&PointerStringer, addr(nil as &PointerStringer), addr(addr(PointerStringer {})), "LAST" }) },
                PV { p: P { d: 1, n: 0 }, v: addr(nil as any) },
                PV { p: P { d: 1, n: 1 }, v: addr(ValueStringer {} as any) },
                PV { p: P { d: 1, n: 1 }, v: addr(ValueStringer {}) },
                PV { p: P { d: 1, n: 2 }, v: addr(nil as &ValueStringer as any) },
                PV { p: P { d: 1, n: 2 }, v: addr(nil as &ValueStringer) },
                PV { p: P { d: 1, n: 3 }, v: addr(addr(ValueStringer {}) as any) },
                PV { p: P { d: 1, n: 3 }, v: addr(addr(ValueStringer {})) },
                PV { p: P { d: 1, n: 3 }, v: addr(ValueStringer {}) },
                PV { p: P { d: 1, n: 4 }, v: addr(nil as &&ValueStringer as any) },
                PV { p: P { d: 1, n: 4 }, v: addr(nil as &&ValueStringer) },
                PV { p: P { d: 1, n: 5 }, v: addr(addr(nil as &ValueStringer) as any) },
                PV { p: P { d: 1, n: 5 }, v: addr(addr(nil as &ValueStringer)) },
                PV { p: P { d: 1, n: 5 }, v: addr(nil as &ValueStringer) },
                PV { p: P { d: 1, n: 6 }, v: addr(addr(addr(ValueStringer {})) as any) },
                PV { p: P { d: 1, n: 6 }, v: addr(addr(addr(ValueStringer {}))) },
                PV { p: P { d: 1, n: 6 }, v: addr(addr(ValueStringer {})) },
                PV { p: P { d: 1, n: 6 }, v: addr(ValueStringer {}) },
                PV { p: P { d: 1, n: 7 }, v: addr(PointerStringer {} as any) },
                PV { p: P { d: 1, n: 7 }, v: addr(PointerStringer {}) },
                PV { p: P { d: 1, n: 8 }, v: addr(nil as &PointerStringer as any) },
                PV { p: P { d: 1, n: 8 }, v: addr(nil as &PointerStringer) },
                PV { p: P { d: 1, n: 9 }, v: addr(addr(PointerStringer {}) as any) },
                PV { p: P { d: 1, n: 9 }, v: addr(addr(PointerStringer {})) },
                PV { p: P { d: 1, n: 9 }, v: addr(PointerStringer {}) },
                PV { p: P { d: 1, n: 10 }, v: addr(nil as &&PointerStringer as any) },
                PV { p: P { d: 1, n: 10 }, v: addr(nil as &&PointerStringer) },
                PV { p: P { d: 1, n: 11 }, v: addr(addr(nil as &PointerStringer) as any) },
                PV { p: P { d: 1, n: 11 }, v: addr(addr(nil as &PointerStringer)) },
                PV { p: P { d: 1, n: 11 }, v: addr(nil as &PointerStringer) },
                PV { p: P { d: 1, n: 12 }, v: addr(addr(addr(PointerStringer {})) as any) },
                PV { p: P { d: 1, n: 12 }, v: addr(addr(addr(PointerStringer {}))) },
                PV { p: P { d: 1, n: 12 }, v: addr(addr(PointerStringer {})) },
                PV { p: P { d: 1, n: 12 }, v: addr(PointerStringer {}) },
                PV { p: P { d: 1, n: 13 }, v: addr("LAST" as any) },
                PV { p: P { d: 1, n: 13 }, v: addr("LAST") }
            ]
            let check_any = make_value_checker("any", want_any)
            let any_marshaler = marshal_to_func(function(enc: &jsontext::Encoder, v: any) -> Error {
                return check_any(enc, v)
            })
            let mutable want_pointer_any: [PV] = nil
            for v in want_any {
                {
                    let (_, ok) = try_as<&any>(v.v)
                    if ok {
                        want_pointer_any = want_pointer_any.appending(v)
                    }
                }
            }
            let check_pointer_any = make_value_checker("*any", want_pointer_any)
            let pointer_any_marshaler = marshal_to_func(function(enc: &jsontext::Encoder, v: &any) -> Error {
                return check_pointer_any(enc, v)
            })
            let check_named_any = make_value_checker("namedAny", want_any)
            let named_any_marshaler = marshal_to_func(function(enc: &jsontext::Encoder, v: NamedAny) -> Error {
                return check_named_any(enc, v)
            })
            let check_pointer_named_any = make_value_checker("*namedAny", nil)
            let pointer_named_any_marshaler = marshal_to_func(function(enc: &jsontext::Encoder, v: &NamedAny) -> Error {
                return check_pointer_named_any(enc, v)
            })
            alias Stringer = fmt::Stringer
            let mutable want_stringer: [PV] = nil
            for v in want_any {
                {
                    let (_, ok) = try_as<Stringer>(v.v)
                    if ok {
                        want_stringer = want_stringer.appending(v)
                    }
                }
            }
            let check_stringer = make_value_checker("stringer", want_stringer)
            let stringer_marshaler = marshal_to_func(function(enc: &jsontext::Encoder, v: Stringer) -> Error {
                return check_stringer(enc, v)
            })
            let check_pointer_stringer = make_value_checker("*stringer", nil)
            let pointer_stringer_marshaler = marshal_to_func(function(enc: &jsontext::Encoder, v: &Stringer) -> Error {
                return check_pointer_stringer(enc, v)
            })
            let want_value_stringer: [P] = [P { d: 1, n: 1 }, P { d: 1, n: 3 }, P { d: 1, n: 6 }]
            let check_value_value_stringer = make_position_checker("valueStringer", want_value_stringer)
            let value_value_stringer_marshaler = marshal_to_func(function(enc: &jsontext::Encoder, v: ValueStringer) -> Error {
                return check_value_value_stringer(enc, v)
            })
            let check_pointer_value_stringer = make_position_checker("*valueStringer", want_value_stringer)
            let pointer_value_stringer_marshaler = marshal_to_func(function(enc: &jsontext::Encoder, v: &ValueStringer) -> Error {
                return check_pointer_value_stringer(enc, v)
            })
            let want_pointer_stringer: [P] = [P { d: 1, n: 7 }, P { d: 1, n: 9 }, P { d: 1, n: 12 }]
            let check_value_pointer_stringer = make_position_checker("pointerStringer", want_pointer_stringer)
            let value_pointer_stringer_marshaler = marshal_to_func(function(enc: &jsontext::Encoder, v: PointerStringer) -> Error {
                return check_value_pointer_stringer(enc, v)
            })
            let check_pointer_pointer_stringer = make_position_checker("*pointerStringer", want_pointer_stringer)
            let pointer_pointer_stringer_marshaler = marshal_to_func(function(enc: &jsontext::Encoder, v: &PointerStringer) -> Error {
                return check_pointer_pointer_stringer(enc, v)
            })
            let last_marshaler = marshal_to_func(function(enc: &jsontext::Encoder, v: string) -> Error {
                return check_last()
            })
            return join_marshalers(any_marshaler, pointer_any_marshaler, named_any_marshaler, pointer_named_any_marshaler, stringer_marshaler, pointer_stringer_marshaler, value_value_stringer_marshaler, pointer_value_stringer_marshaler, value_pointer_stringer_marshaler, pointer_pointer_stringer_marshaler, last_marshaler)
        }())],
        in: ([any]) { nil, ValueStringer {}, nil as &ValueStringer, addr(ValueStringer {}), nil as &&ValueStringer, addr(nil as &ValueStringer), addr(addr(ValueStringer {})), PointerStringer {}, nil as &PointerStringer, addr(PointerStringer {}), nil as &&PointerStringer, addr(nil as &PointerStringer), addr(addr(PointerStringer {})), "LAST" },
        want: "[null,{},null,{},null,null,{},{},null,{},null,null,{},\"LAST\"]",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Precedence/V1First"),
        opts: [with_marshalers(join_marshalers(marshal_func(function(_: boolean) -> ([byte], Error) {
            return ("\"called\"" as [byte], nil)
        }), marshal_to_func(function(enc: &jsontext::Encoder, v: boolean) -> Error {
            panic("should not be called")
        })))],
        in: true,
        want: "\"called\"",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Precedence/V2First"),
        opts: [with_marshalers(join_marshalers(marshal_to_func(function(mutable enc: &jsontext::Encoder, v: boolean) -> Error {
            return enc.write_token(jsontext::string_val("called"))
        }), marshal_func(function(_: boolean) -> ([byte], Error) {
            panic("should not be called")
        })))],
        in: true,
        want: "\"called\"",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Precedence/V2Skipped"),
        opts: [with_marshalers(join_marshalers(marshal_to_func(function(enc: &jsontext::Encoder, v: boolean) -> Error {
            return errors::err_unsupported
        }), marshal_func(function(_: boolean) -> ([byte], Error) {
            return ("\"called\"" as [byte], nil)
        })))],
        in: true,
        want: "\"called\"",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Precedence/NestedFirst"),
        opts: [with_marshalers(join_marshalers(join_marshalers(marshal_func(function(_: boolean) -> ([byte], Error) {
            return ("\"called\"" as [byte], nil)
        })), marshal_func(function(_: boolean) -> ([byte], Error) {
            panic("should not be called")
        })))],
        in: true,
        want: "\"called\"",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Functions/Precedence/NestedLast"),
        opts: [with_marshalers(join_marshalers(marshal_func(function(_: boolean) -> ([byte], Error) {
            return ("\"called\"" as [byte], nil)
        }), join_marshalers(marshal_func(function(_: boolean) -> ([byte], Error) {
            panic("should not be called")
        }))))],
        in: true,
        want: "\"called\"",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Duration/Zero"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in: struct { export d1: time::Duration `json:"D1,format:units"`, export d2: time::Duration `json:"D2,format:nano"` } { d1: 0, d2: 0 },
        want: "{\"D1\":\"0s\",\"D2\":0}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Duration/Positive"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in: struct { export d1: time::Duration `json:"D1,format:units"`, export d2: time::Duration `json:"D2,format:nano"` } { d1: 123456789123456789, d2: 123456789123456789 },
        want: "{\"D1\":\"34293h33m9.123456789s\",\"D2\":123456789123456789}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Duration/Negative"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in: struct { export d1: time::Duration `json:"D1,format:units"`, export d2: time::Duration `json:"D2,format:nano"` } { d1: -123456789123456789, d2: -123456789123456789 },
        want: "{\"D1\":\"-34293h33m9.123456789s\",\"D2\":-123456789123456789}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Duration/Nanos/String"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in: struct { export d1: time::Duration `json:"D1,string,format:nano"`, export d2: time::Duration `json:"D2,string,format:nano"`, export d3: time::Duration `json:"D3,string,format:nano"` } { d1: math::MIN_INT64, d2: 0, d3: math::MAX_INT64 },
        want: "{\"D1\":\"-9223372036854775808\",\"D2\":\"0\",\"D3\":\"9223372036854775807\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Duration/Format/Invalid"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in: struct { export d: time::Duration `json:"D,format:invalid"` } {},
        want: "{\"D\"",
        want_err: em(err_invalid_format_flag).with_pos("{\"D\":", "/D").with_type(0, t<time::Duration>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Duration/Format"),
        opts: [jsonopts::experimental_support_format_tag(true), jsontext::multiline(true)],
        in: StructDurationFormat {
            d1: 12 * time::HOUR + 34 * time::MINUTE + 56 * time::SECOND + 78 * time::MILLISECOND + 90 * time::MICROSECOND + 12 * time::NANOSECOND,
            d2: 12 * time::HOUR + 34 * time::MINUTE + 56 * time::SECOND + 78 * time::MILLISECOND + 90 * time::MICROSECOND + 12 * time::NANOSECOND,
            d3: 12 * time::HOUR + 34 * time::MINUTE + 56 * time::SECOND + 78 * time::MILLISECOND + 90 * time::MICROSECOND + 12 * time::NANOSECOND,
            d4: 12 * time::HOUR + 34 * time::MINUTE + 56 * time::SECOND + 78 * time::MILLISECOND + 90 * time::MICROSECOND + 12 * time::NANOSECOND,
            d5: 12 * time::HOUR + 34 * time::MINUTE + 56 * time::SECOND + 78 * time::MILLISECOND + 90 * time::MICROSECOND + 12 * time::NANOSECOND,
            d6: 12 * time::HOUR + 34 * time::MINUTE + 56 * time::SECOND + 78 * time::MILLISECOND + 90 * time::MICROSECOND + 12 * time::NANOSECOND,
            d7: 12 * time::HOUR + 34 * time::MINUTE + 56 * time::SECOND + 78 * time::MILLISECOND + 90 * time::MICROSECOND + 12 * time::NANOSECOND,
            d8: 12 * time::HOUR + 34 * time::MINUTE + 56 * time::SECOND + 78 * time::MILLISECOND + 90 * time::MICROSECOND + 12 * time::NANOSECOND,
            d9: 12 * time::HOUR + 34 * time::MINUTE + 56 * time::SECOND + 78 * time::MILLISECOND + 90 * time::MICROSECOND + 12 * time::NANOSECOND,
            d10: 12 * time::HOUR + 34 * time::MINUTE + 56 * time::SECOND + 78 * time::MILLISECOND + 90 * time::MICROSECOND + 12 * time::NANOSECOND,
            d11: 12 * time::HOUR + 34 * time::MINUTE + 56 * time::SECOND + 78 * time::MILLISECOND + 90 * time::MICROSECOND + 12 * time::NANOSECOND,
        },
        want: "{\n\t\"D1\": \"12h34m56.078090012s\",\n\t\"D2\": \"12h34m56.078090012s\",\n\t\"D3\": 45296.078090012,\n\t\"D4\": \"45296.078090012\",\n\t\"D5\": 45296078.090012,\n\t\"D6\": \"45296078.090012\",\n\t\"D7\": 45296078090.012,\n\t\"D8\": \"45296078090.012\",\n\t\"D9\": 45296078090012,\n\t\"D10\": \"45296078090012\",\n\t\"D11\": \"PT12H34M56.078090012S\"\n}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Duration/MapKey/Legacy"),
        opts: [jsonflags::FORMAT_DURATION_AS_NANO | 1],
        in: ({time::Duration: string}) { time::SECOND: "" },
        want: "{\"1000000000\":\"\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Time/Zero"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in: struct { export t1: time::Time `json:"T1"`, export t2: time::Time `json:"T2,format:RFC822"`, export t3: time::Time `json:"T3,format:'2006-01-02'"`, export t4: time::Time `json:"T4,omitzero"`, export t5: time::Time `json:"T5,omitempty"` } {
            t1: time::Time {},
            t2: time::Time {},
            t3: time::Time {},
            t4: time::date(1, 1, 1, 0, 0, 0, 0, time::fixed_zone("UTC", 0)),
            t5: time::Time {},
        },
        want: "{\"T1\":\"0001-01-01T00:00:00Z\",\"T2\":\"01 Jan 01 00:00 UTC\",\"T3\":\"0001-01-01\",\"T5\":\"0001-01-01T00:00:00Z\"}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Time/Format"),
        opts: [jsonopts::experimental_support_format_tag(true), jsontext::multiline(true)],
        in: StructTimeFormat {
            t1: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
            t2: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
            t3: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
            t4: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
            t5: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
            t6: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
            t7: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
            t8: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
            t9: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
            t10: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
            t11: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
            t12: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
            t13: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
            t14: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
            t15: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
            t16: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
            t17: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
            t18: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
            t19: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
            t20: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
            t21: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
            t22: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
            t23: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
            t24: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
            t25: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
            t26: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
            t27: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
            t28: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
            t29: time::date(1234, 1, 2, 3, 4, 5, 6, time::utc),
        },
        want: "{\n\t\"T1\": \"1234-01-02T03:04:05.000000006Z\",\n\t\"T2\": \"Mon Jan  2 03:04:05 1234\",\n\t\"T3\": \"Mon Jan  2 03:04:05 UTC 1234\",\n\t\"T4\": \"Mon Jan 02 03:04:05 +0000 1234\",\n\t\"T5\": \"02 Jan 34 03:04 UTC\",\n\t\"T6\": \"02 Jan 34 03:04 +0000\",\n\t\"T7\": \"Monday, 02-Jan-34 03:04:05 UTC\",\n\t\"T8\": \"Mon, 02 Jan 1234 03:04:05 UTC\",\n\t\"T9\": \"Mon, 02 Jan 1234 03:04:05 +0000\",\n\t\"T10\": \"1234-01-02T03:04:05Z\",\n\t\"T11\": \"1234-01-02T03:04:05.000000006Z\",\n\t\"T12\": \"3:04AM\",\n\t\"T13\": \"Jan  2 03:04:05\",\n\t\"T14\": \"Jan  2 03:04:05.000\",\n\t\"T15\": \"Jan  2 03:04:05.000000\",\n\t\"T16\": \"Jan  2 03:04:05.000000006\",\n\t\"T17\": \"1234-01-02 03:04:05\",\n\t\"T18\": \"1234-01-02\",\n\t\"T19\": \"03:04:05\",\n\t\"T20\": \"1234-01-02\",\n\t\"T21\": \"\\\"weird\\\"1234\",\n\t\"T22\": -23225777754.999999994,\n\t\"T23\": \"-23225777754.999999994\",\n\t\"T24\": -23225777754999.999994,\n\t\"T25\": \"-23225777754999.999994\",\n\t\"T26\": -23225777754999999.994,\n\t\"T27\": \"-23225777754999999.994\",\n\t\"T28\": -23225777754999999994,\n\t\"T29\": \"-23225777754999999994\"\n}",
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Time/Format/Invalid"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in: struct { export t: time::Time `json:"T,format:UndefinedConstant"` } {},
        want: "{\"T\"",
        want_err: em(errors::new("invalid format flag \"UndefinedConstant\"")).with_pos("{\"T\":", "/T").with_type(0, time_time_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Time/Format/String/Invalid"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in: StructTimeFormatStringInvalid {},
        want: "{\"T\"",
        want_err: em(err_invalid_string_tag).with_pos("{\"T\":", "/T").with_type(0, time_time_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Time/Format/YearOverflow"),
        in: struct { export t1: time::Time `json:"T1"`, export t2: time::Time `json:"T2"` } { t1: time::date(10000, 1, 1, 0, 0, 0, 0, time::utc).add(-time::SECOND), t2: time::date(10000, 1, 1, 0, 0, 0, 0, time::utc) },
        want: "{\"T1\":\"9999-12-31T23:59:59Z\",\"T2\"",
        want_err: em(errors::new("year outside of range [0,9999]")).with_pos("{\"T1\":\"9999-12-31T23:59:59Z\",\"T2\":", "/T2").with_type(0, time_time_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Time/Format/YearUnderflow"),
        in: struct { export t1: time::Time `json:"T1"`, export t2: time::Time `json:"T2"` } { t1: time::date(0, 1, 1, 0, 0, 0, 0, time::utc), t2: time::date(0, 1, 1, 0, 0, 0, 0, time::utc).add(-time::SECOND) },
        want: "{\"T1\":\"0000-01-01T00:00:00Z\",\"T2\"",
        want_err: em(errors::new("year outside of range [0,9999]")).with_pos("{\"T1\":\"0000-01-01T00:00:00Z\",\"T2\":", "/T2").with_type(0, time_time_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Time/Format/YearUnderflow"),
        in: struct { export t: time::Time `json:"T"` } { t: time::date(-998, 1, 1, 0, 0, 0, 0, time::utc).add(-time::SECOND) },
        want: "{\"T\"",
        want_err: em(errors::new("year outside of range [0,9999]")).with_pos("{\"T\":", "/T").with_type(0, time_time_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } { name: jsontest::name("Time/Format/ZoneExact"), in: struct { export t: time::Time `json:"T"` } { t: time::date(2020, 1, 1, 0, 0, 0, 0, time::fixed_zone("", 23 * 60 * 60 + 59 * 60)) }, want: "{\"T\":\"2020-01-01T00:00:00+23:59\"}" }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Time/Format/ZoneHourOverflow"),
        in: struct { export t: time::Time `json:"T"` } { t: time::date(2020, 1, 1, 0, 0, 0, 0, time::fixed_zone("", 24 * 60 * 60)) },
        want: "{\"T\"",
        want_err: em(errors::new("timezone hour outside of range [0,23]")).with_pos("{\"T\":", "/T").with_type(0, time_time_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Time/Format/ZoneHourOverflow"),
        in: struct { export t: time::Time `json:"T"` } { t: time::date(2020, 1, 1, 0, 0, 0, 0, time::fixed_zone("", 123 * 60 * 60)) },
        want: "{\"T\"",
        want_err: em(errors::new("timezone hour outside of range [0,23]")).with_pos("{\"T\":", "/T").with_type(0, time_time_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in: any, want: string, want_err: Error, canonicalize: boolean, use_writer: boolean } {
        name: jsontest::name("Time/IgnoreInvalidFormat"),
        opts: [invalid_format_option],
        in: time::date(2000, 1, 1, 0, 0, 0, 0, time::utc),
        want: "\"2000-01-01T00:00:00Z\"",
    }]
    for tt in tests {
        t_1.run(tt.name.name, function(mutable t_1: &testing::T) {
            let mutable got: [byte] = nil
            let mutable got_err: Error = nil
            if tt.use_writer {
                let mutable bb = &Anon_arshal_test_1 {}
                got_err = marshal_write(bb, tt.in, tt.opts...)
                got = bb.buffer.bytes()
            } else {
                (got, got_err) = marshal(tt.in, tt.opts...)
            }
            if tt.canonicalize {
                ((&got) as &jsontext::Value).canonicalize()
            }
            if got as string != tt.want {
                t_1.errorf("%s: Marshal output mismatch:\ngot  %s\nwant %s", tt.name.where, got, tt.want)
            }
            if not reflect::deep_equal(got_err, tt.want_err) {
                t_1.errorf("%s: Marshal error mismatch:\ngot  %v\nwant %v", tt.name.where, got_err, tt.want_err)
            }
        })
    }
}

export function test_unmarshal(mutable t_1: &testing::T) {
    let tests: [struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean }] = [struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } { name: jsontest::name("Nil"), in_buf: "null", want_err: eu(internal::err_non_nil_reference) }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("NilPointer"),
        in_buf: "null",
        in_val: nil as &string,
        want: nil as &string,
        want_err: eu(internal::err_non_nil_reference).with_type(0, t<&string>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("NonPointer"),
        in_buf: "null",
        in_val: "unchanged",
        want: "unchanged",
        want_err: eu(internal::err_non_nil_reference).with_type(0, t<string>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bools/TrailingJunk"),
        in_buf: "falsetrue",
        in_val: addr(true),
        want: addr(false),
        want_err: new_invalid_character_error("t", "after top-level value", len64("false"), ""),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bools/Null"),
        in_buf: "null",
        in_val: addr(true),
        want: addr(false),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bools"),
        in_buf: "[null,false,true]",
        in_val: &([boolean])::zero(),
        want: addr(([boolean]) { false, false, true }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bools/Named"),
        in_buf: "[null,false,true]",
        in_val: &([NamedBool])::zero(),
        want: addr(([NamedBool]) { false, false, true }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bools/Invalid/StringifiedFalse"),
        opts: [stringify_numbers(true)],
        in_buf: "\"false\"",
        in_val: addr(true),
        want: addr(true),
        want_err: eu(nil).with_type('"', bool_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bools/Invalid/StringifiedTrue"),
        opts: [stringify_numbers(true)],
        in_buf: "\"true\"",
        in_val: addr(true),
        want: addr(true),
        want_err: eu(nil).with_type('"', bool_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bools/StringifiedBool/True"),
        opts: [jsonflags::STRING_TAG | jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "\"true\"",
        in_val: addr(false),
        want: addr(true),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bools/StringifiedBool/False"),
        opts: [jsonflags::STRING_TAG | jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "\"false\"",
        in_val: addr(true),
        want: addr(false),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bools/StringifiedBool/InvalidWhitespace"),
        opts: [jsonflags::STRING_TAG | jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "\"false \"",
        in_val: addr(true),
        want: addr(true),
        want_err: eu(strconv::err_syntax).with_val("\"false \"").with_type('"', bool_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bools/StringifiedBool/InvalidBool"),
        opts: [jsonflags::STRING_TAG | jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "false",
        in_val: addr(true),
        want: addr(true),
        want_err: eu(nil).with_type('f', bool_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bools/Invalid/Number"),
        in_buf: "0",
        in_val: addr(true),
        want: addr(true),
        want_err: eu(nil).with_type('0', bool_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bools/Invalid/String"),
        in_buf: "\"\"",
        in_val: addr(true),
        want: addr(true),
        want_err: eu(nil).with_type('"', bool_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bools/Invalid/Object"),
        in_buf: "{}",
        in_val: addr(true),
        want: addr(true),
        want_err: eu(nil).with_type('{', bool_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bools/Invalid/Array"),
        in_buf: "[]",
        in_val: addr(true),
        want: addr(true),
        want_err: eu(nil).with_type('[', bool_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bools/IgnoreInvalidFormat"),
        opts: [invalid_format_option],
        in_buf: "false",
        in_val: addr(true),
        want: addr(false),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Strings/Null"),
        in_buf: "null",
        in_val: addr("something"),
        want: addr(""),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Strings"),
        in_buf: "[null,\"\",\"hello\",\"世界\"]",
        in_val: &([string])::zero(),
        want: addr(([string]) { "", "", "hello", "世界" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Strings/Escaped"),
        in_buf: "[null,\"\",\"\\u0068\\u0065\\u006c\\u006c\\u006f\",\"\\u4e16\\u754c\"]",
        in_val: &([string])::zero(),
        want: addr(([string]) { "", "", "hello", "世界" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Strings/Named"),
        in_buf: "[null,\"\",\"hello\",\"世界\"]",
        in_val: &([NamedString_inner])::zero(),
        want: addr(([NamedString_inner]) { "", "", "hello", "世界" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Strings/Invalid/False"),
        in_buf: "false",
        in_val: addr("nochange"),
        want: addr("nochange"),
        want_err: eu(nil).with_type('f', string_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Strings/Invalid/True"),
        in_buf: "true",
        in_val: addr("nochange"),
        want: addr("nochange"),
        want_err: eu(nil).with_type('t', string_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Strings/Invalid/Object"),
        in_buf: "{}",
        in_val: addr("nochange"),
        want: addr("nochange"),
        want_err: eu(nil).with_type('{', string_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Strings/Invalid/Array"),
        in_buf: "[]",
        in_val: addr("nochange"),
        want: addr("nochange"),
        want_err: eu(nil).with_type('[', string_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Strings/IgnoreInvalidFormat"),
        opts: [invalid_format_option],
        in_buf: "\"hello\"",
        in_val: addr("goodbye"),
        want: addr("hello"),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Strings/StringifiedString"),
        opts: [jsonflags::STRING_TAG | jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "\"\\\"foo\\\"\"",
        in_val: &string::zero(),
        want: addr("foo"),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Strings/StringifiedString/InvalidWhitespace"),
        opts: [jsonflags::STRING_TAG | jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "\"\\\"foo\\\" \"",
        in_val: &string::zero(),
        want: &string::zero(),
        want_err: eu(new_invalid_character_error(" ", "after string value", 0, "")).with_type('"', string_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Strings/StringifiedString/InvalidString"),
        opts: [jsonflags::STRING_TAG | jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "\"\"",
        in_val: &string::zero(),
        want: &string::zero(),
        want_err: eu(&jsontext::SyntacticError { err: io::err_unexpected_eof }).with_type('"', string_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/Null"),
        in_buf: "null",
        in_val: addr("something" as [byte]),
        want: addr(nil as [byte]),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes"),
        in_buf: "[null,\"\",\"AQ==\",\"AQI=\",\"AQID\"]",
        in_val: &([[byte]])::zero(),
        want: addr(([[byte]]) { nil, ([byte])::with_length(0), [1], [1, 2], [1, 2, 3] }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/Large"),
        in_buf: "\"dGhlIHF1aWNrIGJyb3duIGZveCBqdW1wZWQgb3ZlciB0aGUgbGF6eSBkb2cgYW5kIGF0ZSB0aGUgaG9tZXdvcmsgdGhhdCBJIHNwZW50IHNvIG11Y2ggdGltZSBvbi4=\"",
        in_val: &([byte])::zero(),
        want: addr("the quick brown fox jumped over the lazy dog and ate the homework that I spent so much time on." as [byte]),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/Reuse"),
        in_buf: "\"AQID\"",
        in_val: addr("changed" as [byte]),
        want: addr(([byte]) { 1, 2, 3 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/Escaped"),
        in_buf: "[null,\"\",\"\\u0041\\u0051\\u003d\\u003d\",\"\\u0041\\u0051\\u0049\\u003d\",\"\\u0041\\u0051\\u0049\\u0044\"]",
        in_val: &([[byte]])::zero(),
        want: addr(([[byte]]) { nil, ([byte])::with_length(0), [1], [1, 2], [1, 2, 3] }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/Named"),
        in_buf: "[null,\"\",\"AQ==\",\"AQI=\",\"AQID\"]",
        in_val: &([NamedBytes])::zero(),
        want: addr(([NamedBytes]) { nil, NamedBytes::with_length(0), NamedBytes { 1 }, NamedBytes { 1, 2 }, NamedBytes { 1, 2, 3 } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/NotStringified"),
        opts: [stringify_numbers(true)],
        in_buf: "[null,\"\",\"AQ==\",\"AQI=\",\"AQID\"]",
        in_val: &([[byte]])::zero(),
        want: addr(([[byte]]) { nil, ([byte])::with_length(0), [1], [1, 2], [1, 2, 3] }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/Invariant"),
        in_buf: "[null,[],[1],[1,2],[1,2,3]]",
        in_val: &([[NamedByte]])::zero(),
        want: addr(([[NamedByte]]) { nil, ([NamedByte])::with_length(0), [1], [1, 2], [1, 2, 3] }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/ByteArray"),
        in_buf: "\"aGVsbG8=\"",
        in_val: &([byte; 5])::zero(),
        want: addr(([byte; 5]) { 'h', 'e', 'l', 'l', 'o' }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/ByteArray0/Valid"),
        in_buf: "\"\"",
        in_val: &([byte; 0])::zero(),
        want: addr(([byte; 0])::zero()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/ByteArray0/Invalid"),
        in_buf: "\"A\"",
        in_val: &([byte; 0])::zero(),
        want: addr(([byte; 0])::zero()),
        want_err: eu(function() -> Error {
            let (_, err) = base64::std_encoding.decode(([byte])::with_length(0), "A" as [byte])
            return err
        }()).with_type('"', t<[byte; 0]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/ByteArray0/Overflow"),
        in_buf: "\"AA==\"",
        in_val: &([byte; 0])::zero(),
        want: addr(([byte; 0])::zero()),
        want_err: eu(errors::new("decoded length of 1 mismatches array length of 0")).with_type('"', t<[byte; 0]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/ByteArray1/Valid"),
        in_buf: "\"AQ==\"",
        in_val: &([byte; 1])::zero(),
        want: addr(([byte; 1]) { 1 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/ByteArray1/Invalid"),
        in_buf: "\"$$==\"",
        in_val: &([byte; 1])::zero(),
        want: addr(([byte; 1])::zero()),
        want_err: eu(function() -> Error {
            let (_, err) = base64::std_encoding.decode(([byte])::with_length(1), "$$==" as [byte])
            return err
        }()).with_type('"', t<[byte; 1]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/ByteArray1/Underflow"),
        in_buf: "\"\"",
        in_val: &([byte; 1])::zero(),
        want: addr(([byte; 1])::zero()),
        want_err: eu(errors::new("decoded length of 0 mismatches array length of 1")).with_type('"', t<[byte; 1]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/ByteArray1/Overflow"),
        in_buf: "\"AQI=\"",
        in_val: &([byte; 1])::zero(),
        want: addr(([byte; 1]) { 1 }),
        want_err: eu(errors::new("decoded length of 2 mismatches array length of 1")).with_type('"', t<[byte; 1]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/ByteArray2/Valid"),
        in_buf: "\"AQI=\"",
        in_val: &([byte; 2])::zero(),
        want: addr(([byte; 2]) { 1, 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/ByteArray2/Invalid"),
        in_buf: "\"$$$=\"",
        in_val: &([byte; 2])::zero(),
        want: addr(([byte; 2])::zero()),
        want_err: eu(function() -> Error {
            let (_, err) = base64::std_encoding.decode(([byte])::with_length(2), "$$$=" as [byte])
            return err
        }()).with_type('"', t<[byte; 2]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/ByteArray2/Underflow"),
        in_buf: "\"AQ==\"",
        in_val: &([byte; 2])::zero(),
        want: addr(([byte; 2]) { 1, 0 }),
        want_err: eu(errors::new("decoded length of 1 mismatches array length of 2")).with_type('"', t<[byte; 2]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/ByteArray2/Underflow/Allowed"),
        opts: [jsonflags::UNMARSHAL_ARRAY_FROM_ANY_LENGTH | 1],
        in_buf: "\"AQ==\"",
        in_val: &([byte; 2])::zero(),
        want: addr(([byte; 2]) { 1, 0 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/ByteArray2/Overflow"),
        in_buf: "\"AQID\"",
        in_val: &([byte; 2])::zero(),
        want: addr(([byte; 2]) { 1, 2 }),
        want_err: eu(errors::new("decoded length of 3 mismatches array length of 2")).with_type('"', t<[byte; 2]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/ByteArray2/Overflow/Allowed"),
        opts: [jsonflags::UNMARSHAL_ARRAY_FROM_ANY_LENGTH | 1],
        in_buf: "\"AQID\"",
        in_val: &([byte; 2])::zero(),
        want: addr(([byte; 2]) { 1, 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/ByteArray3/Valid"),
        in_buf: "\"AQID\"",
        in_val: &([byte; 3])::zero(),
        want: addr(([byte; 3]) { 1, 2, 3 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/ByteArray3/Invalid"),
        in_buf: "\"$$$$\"",
        in_val: &([byte; 3])::zero(),
        want: addr(([byte; 3])::zero()),
        want_err: eu(function() -> Error {
            let (_, err) = base64::std_encoding.decode(([byte])::with_length(3), "$$$$" as [byte])
            return err
        }()).with_type('"', t<[byte; 3]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/ByteArray3/Underflow"),
        in_buf: "\"AQI=\"",
        in_val: addr(([byte; 3]) { 0xff, 0xff, 0xff }),
        want: addr(([byte; 3]) { 1, 2, 0 }),
        want_err: eu(errors::new("decoded length of 2 mismatches array length of 3")).with_type('"', t<[byte; 3]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/ByteArray3/Overflow"),
        in_buf: "\"AQIDAQ==\"",
        in_val: &([byte; 3])::zero(),
        want: addr(([byte; 3]) { 1, 2, 3 }),
        want_err: eu(errors::new("decoded length of 4 mismatches array length of 3")).with_type('"', t<[byte; 3]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/ByteArray4/Valid"),
        in_buf: "\"AQIDBA==\"",
        in_val: &([byte; 4])::zero(),
        want: addr(([byte; 4]) { 1, 2, 3, 4 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/ByteArray4/Invalid"),
        in_buf: "\"$$$$$$==\"",
        in_val: &([byte; 4])::zero(),
        want: addr(([byte; 4])::zero()),
        want_err: eu(function() -> Error {
            let (_, err) = base64::std_encoding.decode(([byte])::with_length(4), "$$$$$$==" as [byte])
            return err
        }()).with_type('"', t<[byte; 4]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/ByteArray4/Underflow"),
        in_buf: "\"AQID\"",
        in_val: &([byte; 4])::zero(),
        want: addr(([byte; 4]) { 1, 2, 3, 0 }),
        want_err: eu(errors::new("decoded length of 3 mismatches array length of 4")).with_type('"', t<[byte; 4]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/ByteArray4/Overflow"),
        in_buf: "\"AQIDBAU=\"",
        in_val: &([byte; 4])::zero(),
        want: addr(([byte; 4]) { 1, 2, 3, 4 }),
        want_err: eu(errors::new("decoded length of 5 mismatches array length of 4")).with_type('"', t<[byte; 4]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/NamedByteArray"),
        in_buf: "[104,101,108,108,111]",
        in_val: &([NamedByte; 5])::zero(),
        want: addr(([NamedByte; 5]) { 'h', 'e', 'l', 'l', 'o' }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/Valid/Denormalized"),
        in_buf: "\"AR==\"",
        in_val: &([byte])::zero(),
        want: addr(([byte]) { 1 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/Invalid/Unpadded1"),
        in_buf: "\"AQ=\"",
        in_val: addr("nochange" as [byte]),
        want: addr("nochange" as [byte]),
        want_err: eu(function() -> Error {
            let (_, err) = base64::std_encoding.decode(([byte])::with_length(0), "AQ=" as [byte])
            return err
        }()).with_type('"', bytes_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/Invalid/Unpadded2"),
        in_buf: "\"AQ\"",
        in_val: addr("nochange" as [byte]),
        want: addr("nochange" as [byte]),
        want_err: eu(function() -> Error {
            let (_, err) = base64::std_encoding.decode(([byte])::with_length(0), "AQ" as [byte])
            return err
        }()).with_type('"', bytes_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/Invalid/Character"),
        in_buf: "\"@@@@\"",
        in_val: addr("nochange" as [byte]),
        want: addr("nochange" as [byte]),
        want_err: eu(function() -> Error {
            let (_, err) = base64::std_encoding.decode(([byte])::with_length(3), "@@@@" as [byte])
            return err
        }()).with_type('"', bytes_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/Invalid/Bool"),
        in_buf: "true",
        in_val: addr("nochange" as [byte]),
        want: addr("nochange" as [byte]),
        want_err: eu(nil).with_type('t', bytes_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/Invalid/Number"),
        in_buf: "0",
        in_val: addr("nochange" as [byte]),
        want: addr("nochange" as [byte]),
        want_err: eu(nil).with_type('0', bytes_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/Invalid/Object"),
        in_buf: "{}",
        in_val: addr("nochange" as [byte]),
        want: addr("nochange" as [byte]),
        want_err: eu(nil).with_type('{', bytes_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/Invalid/Array"),
        in_buf: "[]",
        in_val: addr("nochange" as [byte]),
        want: addr("nochange" as [byte]),
        want_err: eu(nil).with_type('[', bytes_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Bytes/IgnoreInvalidFormat"),
        opts: [invalid_format_option],
        in_buf: "\"aGVsbG8=\"",
        in_val: &([byte])::zero(),
        want: addr("hello" as [byte]),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Null"),
        in_buf: "null",
        in_val: addr(1 as integer),
        want: addr(0 as integer),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Int"),
        in_buf: "1",
        in_val: addr(0 as integer),
        want: addr(1 as integer),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Int8/MinOverflow"),
        in_buf: "-129",
        in_val: addr((-1) as int8),
        want: addr((-1) as int8),
        want_err: eu(strconv::err_range).with_val("-129").with_type('0', t<int8>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Int8/Min"),
        in_buf: "-128",
        in_val: addr(0 as int8),
        want: addr((-128) as int8),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Int8/Max"),
        in_buf: "127",
        in_val: addr(0 as int8),
        want: addr(127 as int8),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Int8/MaxOverflow"),
        in_buf: "128",
        in_val: addr((-1) as int8),
        want: addr((-1) as int8),
        want_err: eu(strconv::err_range).with_val("128").with_type('0', t<int8>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Int16/MinOverflow"),
        in_buf: "-32769",
        in_val: addr((-1) as int16),
        want: addr((-1) as int16),
        want_err: eu(strconv::err_range).with_val("-32769").with_type('0', t<int16>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Int16/Min"),
        in_buf: "-32768",
        in_val: addr(0 as int16),
        want: addr((-32768) as int16),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Int16/Max"),
        in_buf: "32767",
        in_val: addr(0 as int16),
        want: addr(32767 as int16),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Int16/MaxOverflow"),
        in_buf: "32768",
        in_val: addr((-1) as int16),
        want: addr((-1) as int16),
        want_err: eu(strconv::err_range).with_val("32768").with_type('0', t<int16>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Int32/MinOverflow"),
        in_buf: "-2147483649",
        in_val: addr((-1) as int32),
        want: addr((-1) as int32),
        want_err: eu(strconv::err_range).with_val("-2147483649").with_type('0', t<int32>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Int32/Min"),
        in_buf: "-2147483648",
        in_val: addr(0 as int32),
        want: addr((-2147483648) as int32),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Int32/Max"),
        in_buf: "2147483647",
        in_val: addr(0 as int32),
        want: addr(2147483647 as int32),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Int32/MaxOverflow"),
        in_buf: "2147483648",
        in_val: addr((-1) as int32),
        want: addr((-1) as int32),
        want_err: eu(strconv::err_range).with_val("2147483648").with_type('0', t<int32>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Int64/MinOverflow"),
        in_buf: "-9223372036854775809",
        in_val: addr((-1) as int64),
        want: addr((-1) as int64),
        want_err: eu(strconv::err_range).with_val("-9223372036854775809").with_type('0', t<int64>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Int64/Min"),
        in_buf: "-9223372036854775808",
        in_val: addr(0 as int64),
        want: addr((-9223372036854775808) as int64),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Int64/Max"),
        in_buf: "9223372036854775807",
        in_val: addr(0 as int64),
        want: addr(9223372036854775807 as int64),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Int64/MaxOverflow"),
        in_buf: "9223372036854775808",
        in_val: addr((-1) as int64),
        want: addr((-1) as int64),
        want_err: eu(strconv::err_range).with_val("9223372036854775808").with_type('0', t<int64>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Named"),
        in_buf: "-6464",
        in_val: addr(0 as NamedInt64),
        want: addr((-6464) as NamedInt64),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Stringified"),
        opts: [stringify_numbers(true)],
        in_buf: "\"-6464\"",
        in_val: &integer::zero(),
        want: addr((-6464) as integer),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Stringified/Invalid"),
        opts: [stringify_numbers(true)],
        in_buf: "-6464",
        in_val: &integer::zero(),
        want: &integer::zero(),
        want_err: eu(nil).with_type('0', t<integer>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Stringified/LeadingZero"),
        opts: [stringify_numbers(true)],
        in_buf: "\"00\"",
        in_val: addr((-1) as integer),
        want: addr((-1) as integer),
        want_err: eu(strconv::err_syntax).with_val("\"00\"").with_type('"', t<integer>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Escaped"),
        opts: [stringify_numbers(true)],
        in_buf: "\"\\u002d\\u0036\\u0034\\u0036\\u0034\"",
        in_val: &integer::zero(),
        want: addr((-6464) as integer),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Valid/NegativeZero"),
        in_buf: "-0",
        in_val: addr(1 as integer),
        want: addr(0 as integer),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Invalid/Fraction"),
        in_buf: "1.0",
        in_val: addr((-1) as integer),
        want: addr((-1) as integer),
        want_err: eu(strconv::err_syntax).with_val("1.0").with_type('0', t<integer>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Invalid/Exponent"),
        in_buf: "1e0",
        in_val: addr((-1) as integer),
        want: addr((-1) as integer),
        want_err: eu(strconv::err_syntax).with_val("1e0").with_type('0', t<integer>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Invalid/StringifiedFraction"),
        opts: [stringify_numbers(true)],
        in_buf: "\"1.0\"",
        in_val: addr((-1) as integer),
        want: addr((-1) as integer),
        want_err: eu(strconv::err_syntax).with_val("\"1.0\"").with_type('"', t<integer>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Invalid/StringifiedExponent"),
        opts: [stringify_numbers(true)],
        in_buf: "\"1e0\"",
        in_val: addr((-1) as integer),
        want: addr((-1) as integer),
        want_err: eu(strconv::err_syntax).with_val("\"1e0\"").with_type('"', t<integer>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Invalid/Overflow"),
        in_buf: "100000000000000000000000000000",
        in_val: addr((-1) as integer),
        want: addr((-1) as integer),
        want_err: eu(strconv::err_range).with_val("100000000000000000000000000000").with_type('0', t<integer>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Invalid/OverflowSyntax"),
        opts: [stringify_numbers(true)],
        in_buf: "\"100000000000000000000000000000x\"",
        in_val: addr((-1) as integer),
        want: addr((-1) as integer),
        want_err: eu(strconv::err_syntax).with_val("\"100000000000000000000000000000x\"").with_type('"', t<integer>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Invalid/Whitespace"),
        opts: [stringify_numbers(true)],
        in_buf: "\"0 \"",
        in_val: addr((-1) as integer),
        want: addr((-1) as integer),
        want_err: eu(strconv::err_syntax).with_val("\"0 \"").with_type('"', t<integer>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Invalid/Bool"),
        in_buf: "true",
        in_val: addr((-1) as integer),
        want: addr((-1) as integer),
        want_err: eu(nil).with_type('t', t<integer>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Invalid/String"),
        in_buf: "\"0\"",
        in_val: addr((-1) as integer),
        want: addr((-1) as integer),
        want_err: eu(nil).with_type('"', t<integer>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Invalid/Object"),
        in_buf: "{}",
        in_val: addr((-1) as integer),
        want: addr((-1) as integer),
        want_err: eu(nil).with_type('{', t<integer>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/Invalid/Array"),
        in_buf: "[]",
        in_val: addr((-1) as integer),
        want: addr((-1) as integer),
        want_err: eu(nil).with_type('[', t<integer>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Ints/IgnoreInvalidFormat"),
        opts: [invalid_format_option],
        in_buf: "1",
        in_val: addr(0 as integer),
        want: addr(1 as integer),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Null"),
        in_buf: "null",
        in_val: addr(1 as uint),
        want: addr(0 as uint),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Uint"),
        in_buf: "1",
        in_val: addr(0 as uint),
        want: addr(1 as uint),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Uint8/Min"),
        in_buf: "0",
        in_val: addr(1 as uint8),
        want: addr(0 as uint8),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Uint8/Max"),
        in_buf: "255",
        in_val: addr(0 as uint8),
        want: addr(255 as uint8),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Uint8/MaxOverflow"),
        in_buf: "256",
        in_val: addr(1 as uint8),
        want: addr(1 as uint8),
        want_err: eu(strconv::err_range).with_val("256").with_type('0', t<uint8>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Uint16/Min"),
        in_buf: "0",
        in_val: addr(1 as uint16),
        want: addr(0 as uint16),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Uint16/Max"),
        in_buf: "65535",
        in_val: addr(0 as uint16),
        want: addr(65535 as uint16),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Uint16/MaxOverflow"),
        in_buf: "65536",
        in_val: addr(1 as uint16),
        want: addr(1 as uint16),
        want_err: eu(strconv::err_range).with_val("65536").with_type('0', t<uint16>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Uint32/Min"),
        in_buf: "0",
        in_val: addr(1 as uint32),
        want: addr(0 as uint32),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Uint32/Max"),
        in_buf: "4294967295",
        in_val: addr(0 as uint32),
        want: addr(4294967295 as uint32),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Uint32/MaxOverflow"),
        in_buf: "4294967296",
        in_val: addr(1 as uint32),
        want: addr(1 as uint32),
        want_err: eu(strconv::err_range).with_val("4294967296").with_type('0', t<uint32>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Uint64/Min"),
        in_buf: "0",
        in_val: addr(1 as uint64),
        want: addr(0 as uint64),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Uint64/Max"),
        in_buf: "18446744073709551615",
        in_val: addr(0 as uint64),
        want: addr(18446744073709551615 as uint64),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Uint64/MaxOverflow"),
        in_buf: "18446744073709551616",
        in_val: addr(1 as uint64),
        want: addr(1 as uint64),
        want_err: eu(strconv::err_range).with_val("18446744073709551616").with_type('0', t<uint64>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Uintptr"),
        in_buf: "1",
        in_val: addr(0 as uintptr),
        want: addr(1 as uintptr),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Named"),
        in_buf: "6464",
        in_val: addr(0 as NamedUint64),
        want: addr(6464 as NamedUint64),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Stringified"),
        opts: [stringify_numbers(true)],
        in_buf: "\"6464\"",
        in_val: &uint::zero(),
        want: addr(6464 as uint),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Stringified/Invalid"),
        opts: [stringify_numbers(true)],
        in_buf: "6464",
        in_val: &uint::zero(),
        want: &uint::zero(),
        want_err: eu(nil).with_type('0', t<uint>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Stringified/LeadingZero"),
        opts: [stringify_numbers(true)],
        in_buf: "\"00\"",
        in_val: addr(1 as uint),
        want: addr(1 as uint),
        want_err: eu(strconv::err_syntax).with_val("\"00\"").with_type('"', t<uint>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Escaped"),
        opts: [stringify_numbers(true)],
        in_buf: "\"\\u0036\\u0034\\u0036\\u0034\"",
        in_val: &uint::zero(),
        want: addr(6464 as uint),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Invalid/NegativeOne"),
        in_buf: "-1",
        in_val: addr(1 as uint),
        want: addr(1 as uint),
        want_err: eu(strconv::err_syntax).with_val("-1").with_type('0', t<uint>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Invalid/NegativeZero"),
        in_buf: "-0",
        in_val: addr(1 as uint),
        want: addr(1 as uint),
        want_err: eu(strconv::err_syntax).with_val("-0").with_type('0', t<uint>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Invalid/Fraction"),
        in_buf: "1.0",
        in_val: addr(10 as uint),
        want: addr(10 as uint),
        want_err: eu(strconv::err_syntax).with_val("1.0").with_type('0', t<uint>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Invalid/Exponent"),
        in_buf: "1e0",
        in_val: addr(10 as uint),
        want: addr(10 as uint),
        want_err: eu(strconv::err_syntax).with_val("1e0").with_type('0', t<uint>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Invalid/StringifiedFraction"),
        opts: [stringify_numbers(true)],
        in_buf: "\"1.0\"",
        in_val: addr(10 as uint),
        want: addr(10 as uint),
        want_err: eu(strconv::err_syntax).with_val("\"1.0\"").with_type('"', t<uint>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Invalid/StringifiedExponent"),
        opts: [stringify_numbers(true)],
        in_buf: "\"1e0\"",
        in_val: addr(10 as uint),
        want: addr(10 as uint),
        want_err: eu(strconv::err_syntax).with_val("\"1e0\"").with_type('"', t<uint>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Invalid/Overflow"),
        in_buf: "100000000000000000000000000000",
        in_val: addr(1 as uint),
        want: addr(1 as uint),
        want_err: eu(strconv::err_range).with_val("100000000000000000000000000000").with_type('0', t<uint>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Invalid/OverflowSyntax"),
        opts: [stringify_numbers(true)],
        in_buf: "\"100000000000000000000000000000x\"",
        in_val: addr(1 as uint),
        want: addr(1 as uint),
        want_err: eu(strconv::err_syntax).with_val("\"100000000000000000000000000000x\"").with_type('"', t<uint>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Invalid/Whitespace"),
        opts: [stringify_numbers(true)],
        in_buf: "\"0 \"",
        in_val: addr(1 as uint),
        want: addr(1 as uint),
        want_err: eu(strconv::err_syntax).with_val("\"0 \"").with_type('"', t<uint>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Invalid/Bool"),
        in_buf: "true",
        in_val: addr(1 as uint),
        want: addr(1 as uint),
        want_err: eu(nil).with_type('t', t<uint>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Invalid/String"),
        in_buf: "\"0\"",
        in_val: addr(1 as uint),
        want: addr(1 as uint),
        want_err: eu(nil).with_type('"', t<uint>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Invalid/Object"),
        in_buf: "{}",
        in_val: addr(1 as uint),
        want: addr(1 as uint),
        want_err: eu(nil).with_type('{', t<uint>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/Invalid/Array"),
        in_buf: "[]",
        in_val: addr(1 as uint),
        want: addr(1 as uint),
        want_err: eu(nil).with_type('[', t<uint>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Uints/IgnoreInvalidFormat"),
        opts: [invalid_format_option],
        in_buf: "1",
        in_val: addr(0 as uint),
        want: addr(1 as uint),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Floats/Null"),
        in_buf: "null",
        in_val: addr(64.64 as float),
        want: addr(0 as float),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Floats/Float32/Pi"),
        in_buf: "3.14159265358979323846264338327950288419716939937510582097494459",
        in_val: addr(32.32 as float32),
        want: addr(math::PI as float32),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Floats/Float32/Underflow"),
        in_buf: "1e-1000",
        in_val: addr(32.32 as float32),
        want: addr(0 as float32),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Floats/Float32/Overflow"),
        in_buf: "-1e1000",
        in_val: addr(32.32 as float32),
        want: addr(32.32 as float32),
        want_err: eu(strconv::err_range).with_val("-1e1000").with_type('0', t<float32>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Floats/Float64/Pi"),
        in_buf: "3.14159265358979323846264338327950288419716939937510582097494459",
        in_val: addr(64.64 as float),
        want: addr(math::PI as float),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Floats/Float64/Underflow"),
        in_buf: "1e-1000",
        in_val: addr(64.64 as float),
        want: addr(0 as float),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Floats/Float64/Overflow"),
        in_buf: "-1e1000",
        in_val: addr(64.64 as float),
        want: addr(64.64 as float),
        want_err: eu(strconv::err_range).with_val("-1e1000").with_type('0', t<float>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Floats/Any/Overflow"),
        in_buf: "1e1000",
        in_val: &any::zero(),
        want: addr(0 as float as any),
        want_err: eu(strconv::err_range).with_val("1e1000").with_type('0', t<float>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Floats/Any/ExistingFloat32/Overflow"),
        in_buf: "1e1000",
        in_val: addr(32.32 as float32 as any),
        want: addr(32.32 as float32 as any),
        want_err: eu(strconv::err_range).with_val("1e1000").with_type('0', t<float32>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Floats/Any/ExistingFloat64/Overflow"),
        in_buf: "1e1000",
        in_val: addr(64.64 as float as any),
        want: addr(64.64 as float as any),
        want_err: eu(strconv::err_range).with_val("1e1000").with_type('0', t<float>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Floats/Named"),
        in_buf: "64.64",
        in_val: addr(0 as NamedFloat64),
        want: addr(64.64 as NamedFloat64),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Floats/Stringified"),
        opts: [stringify_numbers(true)],
        in_buf: "\"64.64\"",
        in_val: &float::zero(),
        want: addr(64.64 as float),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Floats/Stringified/Invalid"),
        opts: [stringify_numbers(true)],
        in_buf: "64.64",
        in_val: &float::zero(),
        want: &float::zero(),
        want_err: eu(nil).with_type('0', t<float>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Floats/Escaped"),
        opts: [stringify_numbers(true)],
        in_buf: "\"\\u0036\\u0034\\u002e\\u0036\\u0034\"",
        in_val: &float::zero(),
        want: addr(64.64 as float),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Floats/Invalid/NaN"),
        opts: [stringify_numbers(true)],
        in_buf: "\"NaN\"",
        in_val: addr(64.64 as float),
        want: addr(64.64 as float),
        want_err: eu(strconv::err_syntax).with_val("\"NaN\"").with_type('"', float64_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Floats/Invalid/Infinity"),
        opts: [stringify_numbers(true)],
        in_buf: "\"Infinity\"",
        in_val: addr(64.64 as float),
        want: addr(64.64 as float),
        want_err: eu(strconv::err_syntax).with_val("\"Infinity\"").with_type('"', float64_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Floats/Invalid/Whitespace"),
        opts: [stringify_numbers(true)],
        in_buf: "\"1 \"",
        in_val: addr(64.64 as float),
        want: addr(64.64 as float),
        want_err: eu(strconv::err_syntax).with_val("\"1 \"").with_type('"', float64_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Floats/Invalid/GoSyntax"),
        opts: [stringify_numbers(true)],
        in_buf: "\"1p-2\"",
        in_val: addr(64.64 as float),
        want: addr(64.64 as float),
        want_err: eu(strconv::err_syntax).with_val("\"1p-2\"").with_type('"', float64_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Floats/Invalid/Bool"),
        in_buf: "true",
        in_val: addr(64.64 as float),
        want: addr(64.64 as float),
        want_err: eu(nil).with_type('t', float64_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Floats/Invalid/String"),
        in_buf: "\"0\"",
        in_val: addr(64.64 as float),
        want: addr(64.64 as float),
        want_err: eu(nil).with_type('"', float64_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Floats/Invalid/Object"),
        in_buf: "{}",
        in_val: addr(64.64 as float),
        want: addr(64.64 as float),
        want_err: eu(nil).with_type('{', float64_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Floats/Invalid/Array"),
        in_buf: "[]",
        in_val: addr(64.64 as float),
        want: addr(64.64 as float),
        want_err: eu(nil).with_type('[', float64_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Floats/IgnoreInvalidFormat"),
        opts: [invalid_format_option],
        in_buf: "1",
        in_val: addr(0 as float),
        want: addr(1 as float),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/Null"),
        in_buf: "null",
        in_val: addr(({string: string}) { "key": "value" }),
        want: &({string: string})::zero(),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/InvalidKey/Bool"),
        in_buf: "{\"true\":\"false\"}",
        in_val: &({boolean: boolean})::zero(),
        want: addr(({boolean: boolean})::new()),
        want_err: eu(nil).with_pos("{", "/true").with_type('"', bool_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/InvalidKey/NamedBool"),
        in_buf: "{\"true\":\"false\"}",
        in_val: &({NamedBool: boolean})::zero(),
        want: addr(({NamedBool: boolean})::new()),
        want_err: eu(nil).with_pos("{", "/true").with_type('"', t<NamedBool>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/InvalidKey/Array"),
        in_buf: "{\"key\":\"value\"}",
        in_val: &({[string; 1]: string})::zero(),
        want: addr(({[string; 1]: string})::new()),
        want_err: eu(nil).with_pos("{", "/key").with_type('"', t<[string; 1]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/InvalidKey/Channel"),
        in_buf: "{\"key\":\"value\"}",
        in_val: &({Channel<string>: string})::zero(),
        want: addr(({Channel<string>: string})::new()),
        want_err: eu(nil).with_pos("{", "").with_type(0, t<Channel<string>>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/ValidKey/Int"),
        in_buf: "{\"0\":0,\"-1\":1,\"2\":2,\"-3\":3}",
        in_val: &({integer: integer})::zero(),
        want: addr(({integer: integer}) { 0: 0, -1: 1, 2: 2, -3: 3 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/ValidKey/NamedInt"),
        in_buf: "{\"0\":0,\"-1\":1,\"2\":2,\"-3\":3}",
        in_val: &({NamedInt64: integer})::zero(),
        want: addr(({NamedInt64: integer}) { 0: 0, -1: 1, 2: 2, -3: 3 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/ValidKey/Uint"),
        in_buf: "{\"0\":0,\"1\":1,\"2\":2,\"3\":3}",
        in_val: &({uint: uint})::zero(),
        want: addr(({uint: uint}) { 0: 0, 1: 1, 2: 2, 3: 3 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/ValidKey/NamedUint"),
        in_buf: "{\"0\":0,\"1\":1,\"2\":2,\"3\":3}",
        in_val: &({NamedUint64: uint})::zero(),
        want: addr(({NamedUint64: uint}) { 0: 0, 1: 1, 2: 2, 3: 3 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/ValidKey/Float"),
        in_buf: "{\"1.234\":1.234,\"12.34\":12.34,\"123.4\":123.4}",
        in_val: &({float: float})::zero(),
        want: addr(({float: float}) { 1.234: 1.234, 12.34: 12.34, 123.4: 123.4 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/DuplicateName/Int"),
        in_buf: "{\"0\":1,\"-0\":-1}",
        in_val: &({integer: integer})::zero(),
        want: addr(({integer: integer}) { 0: 1 }),
        want_err: new_duplicate_name_error("", "\"-0\"" as [byte], len64("{\"0\":1,")),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/DuplicateName/Int/MergeWithLegacySemantics"),
        opts: [jsonflags::MERGE_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"0\":1,\"-0\":-1}",
        in_val: &({integer: integer})::zero(),
        want: addr(({integer: integer}) { 0: 1 }),
        want_err: new_duplicate_name_error("", "\"-0\"" as [byte], len64("{\"0\":1,")),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/DuplicateName/Int/AllowDuplicateNames"),
        opts: [jsontext::allow_duplicate_names(true)],
        in_buf: "{\"0\":1,\"-0\":-1}",
        in_val: &({integer: integer})::zero(),
        want: addr(({integer: integer}) { 0: -1 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/DuplicateName/Int/OverwriteExisting"),
        in_buf: "{\"-0\":-1}",
        in_val: addr(({integer: integer}) { 0: 1 }),
        want: addr(({integer: integer}) { 0: -1 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/DuplicateName/Float"),
        in_buf: "{\"1.0\":\"1.0\",\"1\":\"1\",\"1e0\":\"1e0\"}",
        in_val: &({float: string})::zero(),
        want: addr(({float: string}) { 1: "1.0" }),
        want_err: new_duplicate_name_error("", "\"1\"" as [byte], len64("{\"1.0\":\"1.0\",")),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/DuplicateName/Float/AllowDuplicateNames"),
        opts: [jsontext::allow_duplicate_names(true)],
        in_buf: "{\"1.0\":\"1.0\",\"1\":\"1\",\"1e0\":\"1e0\"}",
        in_val: &({float: string})::zero(),
        want: addr(({float: string}) { 1: "1e0" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/DuplicateName/Float/OverwriteExisting"),
        in_buf: "{\"1.0\":\"1.0\"}",
        in_val: addr(({float: string}) { 1: "1" }),
        want: addr(({float: string}) { 1: "1.0" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/DuplicateName/NoCaseString"),
        in_buf: "{\"hello\":\"hello\",\"HELLO\":\"HELLO\"}",
        in_val: &({NocaseString: string})::zero(),
        want: addr(({NocaseString: string}) { "hello": "hello" }),
        want_err: new_duplicate_name_error("", "\"HELLO\"" as [byte], len64("{\"hello\":\"hello\",")),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/DuplicateName/NoCaseString/AllowDuplicateNames"),
        opts: [jsontext::allow_duplicate_names(true)],
        in_buf: "{\"hello\":\"hello\",\"HELLO\":\"HELLO\"}",
        in_val: &({NocaseString: string})::zero(),
        want: addr(({NocaseString: string}) { "hello": "HELLO" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/DuplicateName/NoCaseString/OverwriteExisting"),
        opts: [jsontext::allow_duplicate_names(true)],
        in_buf: "{\"HELLO\":\"HELLO\"}",
        in_val: addr(({NocaseString: string}) { "hello": "hello" }),
        want: addr(({NocaseString: string}) { "hello": "HELLO" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/ValidKey/Interface"),
        in_buf: "{\"false\":\"false\",\"true\":\"true\",\"string\":\"string\",\"0\":\"0\",\"[]\":\"[]\",\"{}\":\"{}\"}",
        in_val: &({any: string})::zero(),
        want: addr(({any: string}) {
            "false": "false",
            "true": "true",
            "string": "string",
            "0": "0",
            "[]": "[]",
            "{}": "{}",
        }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/InvalidValue/Channel"),
        in_buf: "{\"key\":\"value\"}",
        in_val: &({string: Channel<string>})::zero(),
        want: addr(({string: Channel<string>}) { "key": nil }),
        want_err: eu(nil).with_pos("{\"key\":", "/key").with_type(0, t<Channel<string>>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/RecursiveMap"),
        in_buf: "{\"buzz\":{},\"fizz\":{\"bar\":{},\"foo\":{}}}",
        in_val: &RecursiveMap::zero(),
        want: addr(RecursiveMap { "fizz": { "foo": RecursiveMap::new(), "bar": RecursiveMap::new() }, "buzz": RecursiveMap::new() }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/Merge"),
        opts: [jsontext::allow_duplicate_names(true)],
        in_buf: "{\"k1\":{\"k2\":\"v2\"},\"k2\":{\"k1\":\"v1\"},\"k2\":{\"k2\":\"v2\"}}",
        in_val: addr(({string: {string: string}}) { "k1": { "k1": "v1" } }),
        want: addr(({string: {string: string}}) { "k1": { "k1": "v1", "k2": "v2" }, "k2": { "k1": "v1", "k2": "v2" } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/Invalid/Bool"),
        in_buf: "true",
        in_val: addr(({string: string}) { "key": "value" }),
        want: addr(({string: string}) { "key": "value" }),
        want_err: eu(nil).with_type('t', t<{string: string}>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/Invalid/String"),
        in_buf: "\"\"",
        in_val: addr(({string: string}) { "key": "value" }),
        want: addr(({string: string}) { "key": "value" }),
        want_err: eu(nil).with_type('"', t<{string: string}>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/Invalid/Number"),
        in_buf: "0",
        in_val: addr(({string: string}) { "key": "value" }),
        want: addr(({string: string}) { "key": "value" }),
        want_err: eu(nil).with_type('0', t<{string: string}>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/Invalid/Array"),
        in_buf: "[]",
        in_val: addr(({string: string}) { "key": "value" }),
        want: addr(({string: string}) { "key": "value" }),
        want_err: eu(nil).with_type('[', t<{string: string}>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Maps/IgnoreInvalidFormat"),
        opts: [invalid_format_option],
        in_buf: "{\"hello\":\"goodbye\"}",
        in_val: addr(({string: string})::new()),
        want: addr(({string: string}) { "hello": "goodbye" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Null"),
        in_buf: "null",
        in_val: addr(StructAll { string: "something" }),
        want: addr(StructAll {}),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Empty"),
        in_buf: "{}",
        in_val: addr(StructAll { string: "hello", map: ({string: string})::new(), slice: ([string])::with_length(0) }),
        want: addr(StructAll { string: "hello", map: ({string: string})::new(), slice: ([string])::with_length(0) }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Normal"),
        in_buf: "{\n\t\"Bool\": true,\n\t\"String\": \"hello\",\n\t\"Bytes\": \"AQID\",\n\t\"Int\": -64,\n\t\"Uint\": 64,\n\t\"Float\": 3.14159,\n\t\"Map\": {\"key\": \"value\"},\n\t\"StructScalars\": {\n\t\t\"Bool\": true,\n\t\t\"String\": \"hello\",\n\t\t\"Bytes\": \"AQID\",\n\t\t\"Int\": -64,\n\t\t\"Uint\": 64,\n\t\t\"Float\": 3.14159\n\t},\n\t\"StructMaps\": {\n\t\t\"MapBool\": {\"\": true},\n\t\t\"MapString\": {\"\": \"hello\"},\n\t\t\"MapBytes\": {\"\": \"AQID\"},\n\t\t\"MapInt\": {\"\": -64},\n\t\t\"MapUint\": {\"\": 64},\n\t\t\"MapFloat\": {\"\": 3.14159}\n\t},\n\t\"StructSlices\": {\n\t\t\"SliceBool\": [true],\n\t\t\"SliceString\": [\"hello\"],\n\t\t\"SliceBytes\": [\"AQID\"],\n\t\t\"SliceInt\": [-64],\n\t\t\"SliceUint\": [64],\n\t\t\"SliceFloat\": [3.14159]\n\t},\n\t\"Slice\": [\"fizz\",\"buzz\"],\n\t\"Array\": [\"goodbye\"],\n\t\"Pointer\": {},\n\t\"Interface\": null\n}",
        in_val: &StructAll {},
        want: addr(StructAll {
            bool: true,
            string: "hello",
            bytes: [1, 2, 3],
            int: -64,
            uint: +64,
            float: 3.14159,
            map: { "key": "value" },
            struct_scalars: StructScalars { bool: true, string: "hello", bytes: [1, 2, 3], int: -64, uint: +64, float: 3.14159 },
            struct_maps: StructMaps {
                map_bool: { "": true },
                map_string: { "": "hello" },
                map_bytes: { "": [1, 2, 3] },
                map_int: { "": -64 },
                map_uint: { "": +64 },
                map_float: { "": 3.14159 },
            },
            struct_slices: StructSlices {
                slice_bool: [true],
                slice_string: ["hello"],
                slice_bytes: [[1, 2, 3]],
                slice_int: [-64],
                slice_uint: [+64],
                slice_float: [3.14159],
            },
            slice: ["fizz", "buzz"],
            array: ([string; 1]) { "goodbye" },
            pointer: &StructAll {},
        }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Merge"),
        in_buf: "{\n\t\"Bool\": false,\n\t\"String\": \"goodbye\",\n\t\"Int\": -64,\n\t\"Float\": 3.14159,\n\t\"Map\": {\"k2\": \"v2\"},\n\t\"StructScalars\": {\n\t\t\"Bool\": true,\n\t\t\"String\": \"hello\",\n\t\t\"Bytes\": \"AQID\",\n\t\t\"Int\": -64\n\t},\n\t\"StructMaps\": {\n\t\t\"MapBool\": {\"\": true},\n\t\t\"MapString\": {\"\": \"hello\"},\n\t\t\"MapBytes\": {\"\": \"AQID\"},\n\t\t\"MapInt\": {\"\": -64},\n\t\t\"MapUint\": {\"\": 64},\n\t\t\"MapFloat\": {\"\": 3.14159}\n\t},\n\t\"StructSlices\": {\n\t\t\"SliceString\": [\"hello\"],\n\t\t\"SliceBytes\": [\"AQID\"],\n\t\t\"SliceInt\": [-64],\n\t\t\"SliceUint\": [64]\n\t},\n\t\"Slice\": [\"fizz\",\"buzz\"],\n\t\"Array\": [\"goodbye\"],\n\t\"Pointer\": {},\n\t\"Interface\": {\"k2\":\"v2\"}\n}",
        in_val: addr(StructAll {
            bool: true,
            string: "hello",
            bytes: [1, 2, 3],
            uint: +64,
            float: math::nan(),
            map: { "k1": "v1" },
            struct_scalars: StructScalars { string: "hello", bytes: ([byte])::with_length_and_capacity(2, 4), uint: +64, float: 3.14159 },
            struct_maps: StructMaps {
                map_bool: { "": false },
                map_bytes: { "": ([byte])::with_length(0) },
                map_int: { "": 123 },
                map_float: { "": math::inf(+1) },
            },
            struct_slices: StructSlices {
                slice_bool: [true],
                slice_bytes: [nil, nil],
                slice_int: [-123],
                slice_uint: [+123],
                slice_float: [3.14159],
            },
            slice: ["buzz", "fizz", "gizz"],
            array: ([string; 1]) { "hello" },
            pointer: &StructAll {},
            interface: ({string: string}) { "k1": "v1" },
        }),
        want: addr(StructAll {
            bool: false,
            string: "goodbye",
            bytes: [1, 2, 3],
            int: -64,
            uint: +64,
            float: 3.14159,
            map: { "k1": "v1", "k2": "v2" },
            struct_scalars: StructScalars { bool: true, string: "hello", bytes: [1, 2, 3], int: -64, uint: +64, float: 3.14159 },
            struct_maps: StructMaps {
                map_bool: { "": true },
                map_string: { "": "hello" },
                map_bytes: { "": [1, 2, 3] },
                map_int: { "": -64 },
                map_uint: { "": +64 },
                map_float: { "": 3.14159 },
            },
            struct_slices: StructSlices {
                slice_bool: [true],
                slice_string: ["hello"],
                slice_bytes: [[1, 2, 3]],
                slice_int: [-64],
                slice_uint: [+64],
                slice_float: [3.14159],
            },
            slice: ["fizz", "buzz"],
            array: ([string; 1]) { "goodbye" },
            pointer: &StructAll {},
            interface: ({string: string}) { "k1": "v1", "k2": "v2" },
        }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Stringified"),
        in_buf: "{\n\t\"Int\": \"-64\",\n\t\"Uint\": \"64\",\n\t\"Float\": \"3.14159\",\n\t\"PointerInt\": \"-64\",\n\t\"PointerUint\": \"64\",\n\t\"PointerFloat\": \"3.14159\"\n}",
        in_val: &StructStringified {},
        want: addr(StructStringified {
            int: -64,
            uint: +64,
            float: 3.14159,
            pointer_int: function(v: int64) -> &int64 {
                return &v
            }((-64) as int64),
            pointer_uint: function(v: uint64) -> &uint64 {
                return &v
            }((+64) as uint64),
            pointer_float: function(v: float) -> &float {
                return &v
            }(3.14159 as float),
        }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Stringified/Invalid/EmptyIntString"),
        in_buf: "{\"Int\":\"\"}",
        in_val: &StructStringified {},
        want: &StructStringified {},
        want_err: eu(strconv::err_syntax).with_val("\"\"").with_pos("{\"Int\":", "/Int").with_type('"', t<int64>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Stringified/Invalid/Bool"),
        in_buf: "{\"Bool\": \"true\"}",
        in_val: &StructStringifiedBool {},
        want: &StructStringifiedBool {},
        want_err: eu(err_invalid_string_tag).with_pos("{\"Bool\": ", "/Bool").with_type(0, t<boolean>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Stringified/Ignored/Bool"),
        opts: [jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"Bool\": true}",
        in_val: &StructStringifiedBool {},
        want: function(v: StructStringifiedBool) -> &StructStringifiedBool {
            return &v
        }(StructStringifiedBool { bool: true }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Stringified/Invalid/String"),
        in_buf: "{\"String\": \"\\\"hello\\\"\"}",
        in_val: &StructStringifiedString {},
        want: &StructStringifiedString {},
        want_err: eu(err_invalid_string_tag).with_pos("{\"String\": ", "/String").with_type(0, t<string>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Stringified/Ignored/String"),
        opts: [jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"String\": \"\\\"hello\\\"\"}",
        in_val: &StructStringifiedString {},
        want: function(v: StructStringifiedString) -> &StructStringifiedString {
            return &v
        }(StructStringifiedString { string: "\"hello\"" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Stringified/Invalid/Bytes"),
        in_buf: "{\"Bytes\": \"AQID\"}",
        in_val: &StructStringifiedBytes {},
        want: &StructStringifiedBytes {},
        want_err: eu(err_invalid_string_tag).with_pos("{\"Bytes\": ", "/Bytes").with_type(0, t<[byte]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Stringified/Ignored/Bytes"),
        opts: [jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"Bytes\": \"AQID\"}",
        in_val: &StructStringifiedBytes {},
        want: function(v: StructStringifiedBytes) -> &StructStringifiedBytes {
            return &v
        }(StructStringifiedBytes { bytes: [1, 2, 3] }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Stringified/Invalid/Map"),
        in_buf: "{\"Map\": {\"Key\": \"Value\"}}",
        in_val: &StructStringifiedMap {},
        want: &StructStringifiedMap {},
        want_err: eu(err_invalid_string_tag).with_pos("{\"Map\": ", "/Map").with_type(0, t<{string: string}>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Stringified/Ignored/Map"),
        opts: [jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"Map\": {\"Key\": \"Value\"}}",
        in_val: &StructStringifiedMap {},
        want: function(v: StructStringifiedMap) -> &StructStringifiedMap {
            return &v
        }(StructStringifiedMap { map: { "Key": "Value" } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Stringified/Invalid/Slice"),
        in_buf: "{\"Slice\": [\"hello\"]}",
        in_val: &StructStringifiedSlice {},
        want: &StructStringifiedSlice {},
        want_err: eu(err_invalid_string_tag).with_pos("{\"Slice\": ", "/Slice").with_type(0, t<[string]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Stringified/Ignored/Slice"),
        opts: [jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"Slice\": [\"hello\"]}",
        in_val: &StructStringifiedSlice {},
        want: function(v: StructStringifiedSlice) -> &StructStringifiedSlice {
            return &v
        }(StructStringifiedSlice { slice: ["hello"] }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Stringified/Invalid/Array"),
        in_buf: "{\"Array\": [\"hello\"]}",
        in_val: &StructStringifiedArray {},
        want: &StructStringifiedArray {},
        want_err: eu(err_invalid_string_tag).with_pos("{\"Array\": ", "/Array").with_type(0, t<[string; 1]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Stringified/Ignored/Array"),
        opts: [jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"Array\": [\"hello\"]}",
        in_val: &StructStringifiedArray {},
        want: function(v: StructStringifiedArray) -> &StructStringifiedArray {
            return &v
        }(StructStringifiedArray { array: ([string; 1]) { "hello" } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Stringified/Invalid/Struct"),
        in_buf: "{\"Struct\": {\"Bool\": true}}",
        in_val: &StructStringifiedStruct {},
        want: &StructStringifiedStruct {},
        want_err: eu(err_invalid_string_tag).with_pos("{\"Struct\": ", "/Struct").with_type(0, t<StructAll>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Stringified/Ignored/Struct"),
        opts: [jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"Struct\": {\"Bool\": true}}",
        in_val: &StructStringifiedStruct {},
        want: function(v: StructStringifiedStruct) -> &StructStringifiedStruct {
            return &v
        }(StructStringifiedStruct { struct: StructAll { bool: true } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Stringified/Invalid/Pointer"),
        in_buf: "{\"Pointer\": {\"Bool\": true}}",
        in_val: &StructStringifiedPointer {},
        want: function(v: StructStringifiedPointer) -> &StructStringifiedPointer {
            return &v
        }(StructStringifiedPointer { pointer: &StructAll {} }),
        want_err: eu(err_invalid_string_tag).with_pos("{\"Pointer\": ", "/Pointer").with_type(0, t<StructAll>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Stringified/Ignored/Pointer"),
        opts: [jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"Pointer\": {\"Bool\": true}}",
        in_val: &StructStringifiedPointer {},
        want: function(v: StructStringifiedPointer) -> &StructStringifiedPointer {
            return &v
        }(StructStringifiedPointer { pointer: function(v: StructAll) -> &StructAll {
            return &v
        }(StructAll { bool: true }) }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Stringified/PointerPointerInt"),
        in_buf: "{\"Pointer\": \"5\"}",
        in_val: &StructStringifiedPointerPointerInt {},
        want: function(v: StructStringifiedPointerPointerInt) -> &StructStringifiedPointerPointerInt {
            return &v
        }(StructStringifiedPointerPointerInt { pointer: function(v: &integer) -> &&integer {
            return &v
        }(function(v: integer) -> &integer {
            return &v
        }(5)) }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Stringified/Invalid/Interface"),
        in_buf: "{\"Interface\": null}",
        in_val: &StructStringifiedInterface {},
        want: &StructStringifiedInterface {},
        want_err: eu(err_invalid_string_tag).with_pos("{\"Interface\": ", "/Interface").with_type(0, t<any>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Stringified/Ignored/Interface"),
        opts: [jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"Interface\": null}",
        in_val: &StructStringifiedInterface {},
        want: &StructStringifiedInterface {},
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/LegacyStringified"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\n\t\"Bool\": \"true\",\n\t\"String\": \"\\\"hello\\\"\",\n\t\"Int\": \"-64\",\n\t\"Uint\": \"64\",\n\t\"Float\": \"3.14159\",\n\t\"PointerBool\": \"true\",\n\t\"PointerString\": \"\\\"hello\\\"\",\n\t\"PointerInt\": \"-64\",\n\t\"PointerUint\": \"64\",\n\t\"PointerFloat\": \"3.14159\"\n}",
        in_val: &StructStringifiedLegacy {},
        want: addr(StructStringifiedLegacy {
            bool: true,
            string: "hello",
            int: -64,
            uint: +64,
            float: 3.14159,
            pointer_bool: function(v: boolean) -> &boolean {
                return &v
            }(true),
            pointer_string: function(v: string) -> &string {
                return &v
            }("hello"),
            pointer_int: function(v: int64) -> &int64 {
                return &v
            }((-64) as int64),
            pointer_uint: function(v: uint64) -> &uint64 {
                return &v
            }((+64) as uint64),
            pointer_float: function(v: float) -> &float {
                return &v
            }(3.14159 as float),
        }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Invalid/EmptyIntString"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"Int\":\"\"}",
        in_val: &StructStringifiedLegacy {},
        want: &StructStringifiedLegacy {},
        want_err: eu(strconv::err_syntax).with_val("\"\"").with_pos("{\"Int\":", "/Int").with_type('"', t<int64>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Invalid/Bool"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"Bool\": true}",
        in_val: &StructStringifiedLegacy {},
        want_err: eu(nil).with_pos("{\"Bool\": ", "/Bool").with_type('t', t<boolean>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Invalid/String"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"String\": \"string\"}",
        in_val: &StructStringifiedLegacy {},
        want_err: eu(new_invalid_character_error("s", "at start of string (expecting '\"')", 0, "")).with_pos("{\"String\": ", "/String").with_type('"', t<string>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Invalid/Bytes"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"Bytes\": \"AQID\"}",
        in_val: &StructStringifiedBytes {},
        want: &StructStringifiedBytes {},
        want_err: eu(err_invalid_string_tag).with_pos("{\"Bytes\": ", "/Bytes").with_type(0, t<[byte]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Ignored/Bytes"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1, jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"Bytes\": \"AQID\"}",
        in_val: &StructStringifiedBytes {},
        want: function(v: StructStringifiedBytes) -> &StructStringifiedBytes {
            return &v
        }(StructStringifiedBytes { bytes: [1, 2, 3] }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Invalid/Map"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"Map\": {\"Key\": \"Value\"}}",
        in_val: &StructStringifiedMap {},
        want: &StructStringifiedMap {},
        want_err: eu(err_invalid_string_tag).with_pos("{\"Map\": ", "/Map").with_type(0, t<{string: string}>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Ignored/Map"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1, jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"Map\": {\"Key\": \"Value\"}}",
        in_val: &StructStringifiedMap {},
        want: function(v: StructStringifiedMap) -> &StructStringifiedMap {
            return &v
        }(StructStringifiedMap { map: { "Key": "Value" } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Invalid/Slice"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"Slice\": [\"hello\"]}",
        in_val: &StructStringifiedSlice {},
        want: &StructStringifiedSlice {},
        want_err: eu(err_invalid_string_tag).with_pos("{\"Slice\": ", "/Slice").with_type(0, t<[string]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Ignored/Slice"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1, jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"Slice\": [\"hello\"]}",
        in_val: &StructStringifiedSlice {},
        want: function(v: StructStringifiedSlice) -> &StructStringifiedSlice {
            return &v
        }(StructStringifiedSlice { slice: ["hello"] }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Invalid/Array"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"Array\": [\"hello\"]}",
        in_val: &StructStringifiedArray {},
        want: &StructStringifiedArray {},
        want_err: eu(err_invalid_string_tag).with_pos("{\"Array\": ", "/Array").with_type(0, t<[string; 1]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Ignored/Array"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1, jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"Array\": [\"hello\"]}",
        in_val: &StructStringifiedArray {},
        want: function(v: StructStringifiedArray) -> &StructStringifiedArray {
            return &v
        }(StructStringifiedArray { array: ([string; 1]) { "hello" } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Invalid/Struct"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"Struct\": {\"Bool\": true}}",
        in_val: &StructStringifiedStruct {},
        want: &StructStringifiedStruct {},
        want_err: eu(err_invalid_string_tag).with_pos("{\"Struct\": ", "/Struct").with_type(0, t<StructAll>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Ignored/Struct"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1, jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"Struct\": {\"Bool\": true}}",
        in_val: &StructStringifiedStruct {},
        want: function(v: StructStringifiedStruct) -> &StructStringifiedStruct {
            return &v
        }(StructStringifiedStruct { struct: StructAll { bool: true } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Invalid/Pointer"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"Pointer\": {\"Bool\": true}}",
        in_val: &StructStringifiedPointer {},
        want: function(v: StructStringifiedPointer) -> &StructStringifiedPointer {
            return &v
        }(StructStringifiedPointer { pointer: &StructAll {} }),
        want_err: eu(err_invalid_string_tag).with_pos("{\"Pointer\": ", "/Pointer").with_type(0, t<StructAll>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Ignored/Pointer"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1, jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"Pointer\": {\"Bool\": true}}",
        in_val: &StructStringifiedPointer {},
        want: function(v: StructStringifiedPointer) -> &StructStringifiedPointer {
            return &v
        }(StructStringifiedPointer { pointer: function(v: StructAll) -> &StructAll {
            return &v
        }(StructAll { bool: true }) }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Stringified/Invalid/PointerPointerInt"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"Pointer\": 5}",
        in_val: &StructStringifiedPointerPointerInt {},
        want: function(v: StructStringifiedPointerPointerInt) -> &StructStringifiedPointerPointerInt {
            return &v
        }(StructStringifiedPointerPointerInt {}),
        want_err: eu(err_invalid_string_tag).with_pos("{\"Pointer\": ", "/Pointer").with_type(0, t<&&integer>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Stringified/Ignored/PointerPointerInt"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"Pointer\": 5}",
        in_val: &StructStringifiedPointerPointerInt {},
        want: function(v: StructStringifiedPointerPointerInt) -> &StructStringifiedPointerPointerInt {
            return &v
        }(StructStringifiedPointerPointerInt { pointer: function(v: &integer) -> &&integer {
            return &v
        }(function(v: integer) -> &integer {
            return &v
        }(5)) }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Invalid/Interface"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"Interface\": null}",
        in_val: &StructStringifiedInterface {},
        want: &StructStringifiedInterface {},
        want_err: eu(err_invalid_string_tag).with_pos("{\"Interface\": ", "/Interface").with_type(0, t<any>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/LegacyStringified/Ignored/Interface"),
        opts: [jsonflags::STRINGIFY_WITH_LEGACY_SEMANTICS | 1, jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"Interface\": null}",
        in_val: &StructStringifiedInterface {},
        want: &StructStringifiedInterface {},
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Bytes/Unsupported"),
        in_buf: "{}",
        in_val: &StructFormatBytes {},
        want_err: eu(errors::new("Go struct field base16 has unsupported `format` tag option")).with_type('{', t<StructFormatBytes>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Bytes"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\n\t\"Base16\": \"0123456789abcdef\",\n\t\"Base32\": \"ABCDEFGHIJKLMNOPQRSTUVWXYZ234567\",\n\t\"Base32Hex\": \"0123456789ABCDEFGHIJKLMNOPQRSTUV\",\n\t\"Base64\": \"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/\",\n\t\"Base64URL\": \"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_\",\n\t\"Array\": [1, 2, 3, 4]\n}",
        in_val: &StructFormatBytes {},
        want: addr(StructFormatBytes {
            base16: "\x01\x23\x45\x67\x89\xab\xcd\xef" as [byte],
            base32: "\x00D2\x14\xc7BT\xb65τe:V\xd7\xc6u\xbew\xdf" as [byte],
            base32_hex: "\x00D2\x14\xc7BT\xb65τe:V\xd7\xc6u\xbew\xdf" as [byte],
            base64: "\x00\x10\x83\x10Q\x87 \x92\x8b0ӏA\x14\x93QU\x97a\x96\x9bqן\x82\x18\xa3\x92Y\xa7\xa2\x9a\xab\xb2ۯ\xc3\x1c\xb3\xd3]\xb7㞻\xf3߿" as [byte],
            base64_url: "\x00\x10\x83\x10Q\x87 \x92\x8b0ӏA\x14\x93QU\x97a\x96\x9bqן\x82\x18\xa3\x92Y\xa7\xa2\x9a\xab\xb2ۯ\xc3\x1c\xb3\xd3]\xb7㞻\xf3߿" as [byte],
            array: [1, 2, 3, 4],
        }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/ArrayBytes"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\n\t\"Base16\": \"01020304\",\n\t\"Base32\": \"AEBAGBA=\",\n\t\"Base32Hex\": \"0410610=\",\n\t\"Base64\": \"AQIDBA==\",\n\t\"Base64URL\": \"AQIDBA==\",\n\t\"Array\": [1, 2, 3, 4],\n\t\"Default\": \"AQIDBA==\"\n}",
        in_val: &StructFormatArrayBytes {},
        want: addr(StructFormatArrayBytes {
            base16: ([byte; 4]) { 1, 2, 3, 4 },
            base32: ([byte; 4]) { 1, 2, 3, 4 },
            base32_hex: ([byte; 4]) { 1, 2, 3, 4 },
            base64: ([byte; 4]) { 1, 2, 3, 4 },
            base64_url: ([byte; 4]) { 1, 2, 3, 4 },
            array: ([byte; 4]) { 1, 2, 3, 4 },
            default: ([byte; 4]) { 1, 2, 3, 4 },
        }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/ArrayBytes/Legacy"),
        opts: [jsonopts::experimental_support_format_tag(true), jsonflags::FORMAT_BYTES_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\n\t\"Base16\": \"01020304\",\n\t\"Base32\": \"AEBAGBA=\",\n\t\"Base32Hex\": \"0410610=\",\n\t\"Base64\": \"AQIDBA==\",\n\t\"Base64URL\": \"AQIDBA==\",\n\t\"Array\": [1, 2, 3, 4],\n\t\"Default\": [1, 2, 3, 4]\n}",
        in_val: &StructFormatArrayBytes {},
        want: addr(StructFormatArrayBytes {
            base16: ([byte; 4]) { 1, 2, 3, 4 },
            base32: ([byte; 4]) { 1, 2, 3, 4 },
            base32_hex: ([byte; 4]) { 1, 2, 3, 4 },
            base64: ([byte; 4]) { 1, 2, 3, 4 },
            base64_url: ([byte; 4]) { 1, 2, 3, 4 },
            array: ([byte; 4]) { 1, 2, 3, 4 },
            default: ([byte; 4]) { 1, 2, 3, 4 },
        }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Bytes/Array"),
        opts: [jsonopts::experimental_support_format_tag(true), with_unmarshalers(unmarshal_func(function(b: [byte], mutable v: &byte) -> Error {
            if b as string == "true" {
                *v = 1
            } else {
                *v = 0
            }
            return nil
        }))],
        in_buf: "{\"Array\":[false,true,false,true,false,true]}",
        in_val: &struct { export array: [byte] `json:"Array,format:array"` } {},
        want: addr(struct { export array: [byte] `json:"Array,format:array"` } { array: [0, 1, 0, 1, 0, 1] }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Bytes/Invalid/Base16/WrongKind"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"Base16\": [1,2,3,4]}",
        in_val: &StructFormatBytes {},
        want_err: eu(nil).with_pos("{\"Base16\": ", "/Base16").with_type('[', t<[byte]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Bytes/Invalid/Base16/AllPadding"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"Base16\": \"====\"}",
        in_val: &StructFormatBytes {},
        want_err: eu(function() -> Error {
            let (_, err) = hex::decode(([byte])::with_length(2), "=====" as [byte])
            return err
        }()).with_pos("{\"Base16\": ", "/Base16").with_type('"', t<[byte]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Bytes/Invalid/Base16/EvenPadding"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"Base16\": \"0123456789abcdef=\"}",
        in_val: &StructFormatBytes {},
        want_err: eu(function() -> Error {
            let (_, err) = hex::decode(([byte])::with_length(8), "0123456789abcdef=" as [byte])
            return err
        }()).with_pos("{\"Base16\": ", "/Base16").with_type('"', t<[byte]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Bytes/Invalid/Base16/OddPadding"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"Base16\": \"0123456789abcdef0=\"}",
        in_val: &StructFormatBytes {},
        want_err: eu(function() -> Error {
            let (_, err) = hex::decode(([byte])::with_length(9), "0123456789abcdef0=" as [byte])
            return err
        }()).with_pos("{\"Base16\": ", "/Base16").with_type('"', t<[byte]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Bytes/Invalid/Base16/NonAlphabet/LineFeed"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"Base16\": \"aa\\naa\"}",
        in_val: &StructFormatBytes {},
        want_err: eu(function() -> Error {
            let (_, err) = hex::decode(([byte])::with_length(9), "aa\naa" as [byte])
            return err
        }()).with_pos("{\"Base16\": ", "/Base16").with_type('"', t<[byte]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Bytes/Invalid/Base16/NonAlphabet/CarriageReturn"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"Base16\": \"aa\\raa\"}",
        in_val: &StructFormatBytes {},
        want_err: eu(function() -> Error {
            let (_, err) = hex::decode(([byte])::with_length(9), "aa\raa" as [byte])
            return err
        }()).with_pos("{\"Base16\": ", "/Base16").with_type('"', t<[byte]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Bytes/Invalid/Base16/NonAlphabet/Space"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"Base16\": \"aa aa\"}",
        in_val: &StructFormatBytes {},
        want_err: eu(function() -> Error {
            let (_, err) = hex::decode(([byte])::with_length(9), "aa aa" as [byte])
            return err
        }()).with_pos("{\"Base16\": ", "/Base16").with_type('"', t<[byte]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Bytes/Invalid/Base32/Padding"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "[\n\t\t\t{\"Base32\": \"NA======\"},\n\t\t\t{\"Base32\": \"NBSQ====\"},\n\t\t\t{\"Base32\": \"NBSWY===\"},\n\t\t\t{\"Base32\": \"NBSWY3A=\"},\n\t\t\t{\"Base32\": \"NBSWY3DP\"}\n\t\t]",
        in_val: &([StructFormatBytes])::zero(),
        want: addr(([StructFormatBytes]) { StructFormatBytes { base32: "h" as [byte] }, StructFormatBytes { base32: "he" as [byte] }, StructFormatBytes { base32: "hel" as [byte] }, StructFormatBytes { base32: "hell" as [byte] }, StructFormatBytes { base32: "hello" as [byte] } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Bytes/Invalid/Base32/Invalid/NoPadding"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "[\n\t\t\t\t{\"Base32\": \"NA\"},\n\t\t\t\t{\"Base32\": \"NBSQ\"},\n\t\t\t\t{\"Base32\": \"NBSWY\"},\n\t\t\t\t{\"Base32\": \"NBSWY3A\"},\n\t\t\t\t{\"Base32\": \"NBSWY3DP\"}\n\t\t\t]",
        in_val: &([StructFormatBytes])::zero(),
        want_err: eu(function() -> Error {
            let (_, err) = base32::std_encoding.decode(([byte])::with_length(1), "NA" as [byte])
            return err
        }()).with_pos("[" + "\n\t\t\t\t" + "{\"Base32\": ", "/0/Base32").with_type('"', t<[byte]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Bytes/Invalid/Base32/WrongAlphabet"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"Base32\": \"0123456789ABCDEFGHIJKLMNOPQRSTUV\"}",
        in_val: &StructFormatBytes {},
        want_err: eu(function() -> Error {
            let (_, err) = base32::std_encoding.decode(([byte])::with_length(20), "0123456789ABCDEFGHIJKLMNOPQRSTUV" as [byte])
            return err
        }()).with_pos("{\"Base32\": ", "/Base32").with_type('"', t<[byte]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Bytes/Invalid/Base32Hex/WrongAlphabet"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"Base32Hex\": \"ABCDEFGHIJKLMNOPQRSTUVWXYZ234567\"}",
        in_val: &StructFormatBytes {},
        want_err: eu(function() -> Error {
            let (_, err) = base32::hex_encoding.decode(([byte])::with_length(20), "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567" as [byte])
            return err
        }()).with_pos("{\"Base32Hex\": ", "/Base32Hex").with_type('"', t<[byte]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Bytes/Invalid/Base32/NonAlphabet/LineFeed"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"Base32\": \"AAAA\\nAAAA\"}",
        in_val: &StructFormatBytes {},
        want_err: eu(errors::new("illegal character '\\n' at offset 4")).with_pos("{\"Base32\": ", "/Base32").with_type('"', t<[byte]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Bytes/Invalid/Base32/NonAlphabet/CarriageReturn"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"Base32\": \"AAAA\\rAAAA\"}",
        in_val: &StructFormatBytes {},
        want_err: eu(errors::new("illegal character '\\r' at offset 4")).with_pos("{\"Base32\": ", "/Base32").with_type('"', t<[byte]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Bytes/Invalid/Base32/NonAlphabet/Space"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"Base32\": \"AAAA AAAA\"}",
        in_val: &StructFormatBytes {},
        want_err: eu(4 as base32::CorruptInputError).with_pos("{\"Base32\": ", "/Base32").with_type('"', t<[byte]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Bytes/Invalid/Base64/WrongAlphabet"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"Base64\": \"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_\"}",
        in_val: &StructFormatBytes {},
        want_err: eu(function() -> Error {
            let (_, err) = base64::std_encoding.decode(([byte])::with_length(48), "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_" as [byte])
            return err
        }()).with_pos("{\"Base64\": ", "/Base64").with_type('"', t<[byte]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Bytes/Invalid/Base64URL/WrongAlphabet"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"Base64URL\": \"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/\"}",
        in_val: &StructFormatBytes {},
        want_err: eu(function() -> Error {
            let (_, err) = base64::url_encoding.decode(([byte])::with_length(48), "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/" as [byte])
            return err
        }()).with_pos("{\"Base64URL\": ", "/Base64URL").with_type('"', t<[byte]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Bytes/Invalid/Base64/NonAlphabet/LineFeed"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"Base64\": \"aa=\\n=\"}",
        in_val: &StructFormatBytes {},
        want_err: eu(errors::new("illegal character '\\n' at offset 3")).with_pos("{\"Base64\": ", "/Base64").with_type('"', t<[byte]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Bytes/Invalid/Base64/NonAlphabet/CarriageReturn"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"Base64\": \"aa=\\r=\"}",
        in_val: &StructFormatBytes {},
        want_err: eu(errors::new("illegal character '\\r' at offset 3")).with_pos("{\"Base64\": ", "/Base64").with_type('"', t<[byte]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Bytes/Base64/NonAlphabet/Ignored"),
        opts: [jsonopts::experimental_support_format_tag(true), jsonflags::PARSE_BYTES_WITH_LOOSE_RFC4648 | 1],
        in_buf: "{\"Base64\": \"aa=\\r\\n=\"}",
        in_val: &StructFormatBytes {},
        want: &StructFormatBytes { base64: [105] },
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Bytes/Invalid/Base64/NonAlphabet/Space"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"Base64\": \"aa= =\"}",
        in_val: &StructFormatBytes {},
        want_err: eu(2 as base64::CorruptInputError).with_pos("{\"Base64\": ", "/Base64").with_type('"', t<[byte]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Floats"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "[\n\t{\"NonFinite\": 3.141592653589793, \"PointerNonFinite\": 3.141592653589793},\n\t{\"NonFinite\": \"-Infinity\", \"PointerNonFinite\": \"-Infinity\"},\n\t{\"NonFinite\": \"Infinity\", \"PointerNonFinite\": \"Infinity\"}\n]",
        in_val: &([StructFormatFloats])::zero(),
        want: addr(([StructFormatFloats]) { StructFormatFloats { non_finite: math::PI, pointer_non_finite: addr(math::PI) }, StructFormatFloats { non_finite: math::inf(-1), pointer_non_finite: addr(math::inf(-1)) }, StructFormatFloats { non_finite: math::inf(+1), pointer_non_finite: addr(math::inf(+1)) } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Floats/NaN"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"NonFinite\": \"NaN\"}",
        in_val: &StructFormatFloats {},
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Floats/Invalid/NaN"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"NonFinite\": \"nan\"}",
        in_val: &StructFormatFloats {},
        want_err: eu(nil).with_pos("{\"NonFinite\": ", "/NonFinite").with_type('"', t<float>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Floats/Invalid/PositiveInfinity"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"NonFinite\": \"+Infinity\"}",
        in_val: &StructFormatFloats {},
        want_err: eu(nil).with_pos("{\"NonFinite\": ", "/NonFinite").with_type('"', t<float>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Floats/Invalid/NegativeInfinitySpace"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"NonFinite\": \"-Infinity \"}",
        in_val: &StructFormatFloats {},
        want_err: eu(nil).with_pos("{\"NonFinite\": ", "/NonFinite").with_type('"', t<float>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Maps"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "[\n\t{\"EmitNull\": null, \"PointerEmitNull\": null, \"EmitEmpty\": null, \"PointerEmitEmpty\": null, \"EmitDefault\": null, \"PointerEmitDefault\": null},\n\t{\"EmitNull\": {}, \"PointerEmitNull\": {}, \"EmitEmpty\": {}, \"PointerEmitEmpty\": {}, \"EmitDefault\": {}, \"PointerEmitDefault\": {}},\n\t{\"EmitNull\": {\"k\": \"v\"}, \"PointerEmitNull\": {\"k\": \"v\"}, \"EmitEmpty\": {\"k\": \"v\"}, \"PointerEmitEmpty\": {\"k\": \"v\"}, \"EmitDefault\": {\"k\": \"v\"}, \"PointerEmitDefault\": {\"k\": \"v\"}}\n]",
        in_val: &([StructFormatMaps])::zero(),
        want: addr(([StructFormatMaps]) { StructFormatMaps {
            emit_null: nil as {string: string},
            pointer_emit_null: nil as &{string: string},
            emit_empty: nil as {string: string},
            pointer_emit_empty: nil as &{string: string},
            emit_default: nil as {string: string},
            pointer_emit_default: nil as &{string: string},
        }, StructFormatMaps {
            emit_null: ({string: string})::new(),
            pointer_emit_null: addr(({string: string})::new()),
            emit_empty: ({string: string})::new(),
            pointer_emit_empty: addr(({string: string})::new()),
            emit_default: ({string: string})::new(),
            pointer_emit_default: addr(({string: string})::new()),
        }, StructFormatMaps {
            emit_null: { "k": "v" },
            pointer_emit_null: addr(({string: string}) { "k": "v" }),
            emit_empty: { "k": "v" },
            pointer_emit_empty: addr(({string: string}) { "k": "v" }),
            emit_default: { "k": "v" },
            pointer_emit_default: addr(({string: string}) { "k": "v" }),
        } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Slices"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "[\n\t{\"EmitNull\": null, \"PointerEmitNull\": null, \"EmitEmpty\": null, \"PointerEmitEmpty\": null, \"EmitDefault\": null, \"PointerEmitDefault\": null},\n\t{\"EmitNull\": [], \"PointerEmitNull\": [], \"EmitEmpty\": [], \"PointerEmitEmpty\": [], \"EmitDefault\": [], \"PointerEmitDefault\": []},\n\t{\"EmitNull\": [\"v\"], \"PointerEmitNull\": [\"v\"], \"EmitEmpty\": [\"v\"], \"PointerEmitEmpty\": [\"v\"], \"EmitDefault\": [\"v\"], \"PointerEmitDefault\": [\"v\"]}\n]",
        in_val: &([StructFormatSlices])::zero(),
        want: addr(([StructFormatSlices]) { StructFormatSlices {
            emit_null: nil as [string],
            pointer_emit_null: nil as &[string],
            emit_empty: nil as [string],
            pointer_emit_empty: nil as &[string],
            emit_default: nil as [string],
            pointer_emit_default: nil as &[string],
        }, StructFormatSlices {
            emit_null: ([string])::with_length(0),
            pointer_emit_null: addr(([string])::with_length(0)),
            emit_empty: ([string])::with_length(0),
            pointer_emit_empty: addr(([string])::with_length(0)),
            emit_default: ([string])::with_length(0),
            pointer_emit_default: addr(([string])::with_length(0)),
        }, StructFormatSlices {
            emit_null: ["v"],
            pointer_emit_null: addr(([string]) { "v" }),
            emit_empty: ["v"],
            pointer_emit_empty: addr(([string]) { "v" }),
            emit_default: ["v"],
            pointer_emit_default: addr(([string]) { "v" }),
        } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Invalid/Bool"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"Bool\":true}",
        in_val: &StructFormatInvalid {},
        want_err: eu(err_invalid_format_flag).with_pos("{\"Bool\":", "/Bool").with_type(0, t<boolean>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Invalid/String"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"String\": \"string\"}",
        in_val: &StructFormatInvalid {},
        want_err: eu(err_invalid_format_flag).with_pos("{\"String\": ", "/String").with_type(0, t<string>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Invalid/Bytes"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"Bytes\": \"bytes\"}",
        in_val: &StructFormatInvalid {},
        want_err: eu(err_invalid_format_flag).with_pos("{\"Bytes\": ", "/Bytes").with_type(0, t<[byte]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Invalid/Int"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"Int\":   1}",
        in_val: &StructFormatInvalid {},
        want_err: eu(err_invalid_format_flag).with_pos("{\"Int\":   ", "/Int").with_type(0, t<int64>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Invalid/Uint"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"Uint\": 1}",
        in_val: &StructFormatInvalid {},
        want_err: eu(err_invalid_format_flag).with_pos("{\"Uint\": ", "/Uint").with_type(0, t<uint64>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Invalid/Float"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"Float\" : 1}",
        in_val: &StructFormatInvalid {},
        want_err: eu(err_invalid_format_flag).with_pos("{\"Float\" : ", "/Float").with_type(0, t<float>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Invalid/Map"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"Map\":{}}",
        in_val: &StructFormatInvalid {},
        want_err: eu(err_invalid_format_flag).with_pos("{\"Map\":", "/Map").with_type(0, t<{string: string}>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Invalid/Struct"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"Struct\": {}}",
        in_val: &StructFormatInvalid {},
        want_err: eu(err_invalid_format_flag).with_pos("{\"Struct\": ", "/Struct").with_type(0, t<StructAll>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Invalid/Slice"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"Slice\": {}}",
        in_val: &StructFormatInvalid {},
        want_err: eu(err_invalid_format_flag).with_pos("{\"Slice\": ", "/Slice").with_type(0, t<[string]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Invalid/Array"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"Array\": []}",
        in_val: &StructFormatInvalid {},
        want_err: eu(err_invalid_format_flag).with_pos("{\"Array\": ", "/Array").with_type(0, t<[string; 1]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Format/Invalid/Interface"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"Interface\": \"anything\"}",
        in_val: &StructFormatInvalid {},
        want_err: eu(err_invalid_format_flag).with_pos("{\"Interface\": ", "/Interface").with_type(0, t<any>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Embed/Zero"),
        in_buf: "{\"D\":\"\"}",
        in_val: &StructEmbedded {},
        want: &StructEmbedded {},
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Embed/Alloc"),
        in_buf: "{\"E\":\"\",\"F\":\"\",\"G\":\"\",\"A\":\"\",\"B\":\"\",\"D\":\"\"}",
        in_val: &StructEmbedded {},
        want: addr(StructEmbedded { x: StructEmbeddedL1 { x: &StructEmbeddedL2 {}, StructEmbed1: StructEmbed1 {} }, StructEmbed2: &StructEmbed2 {} }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Embed/NonZero"),
        in_buf: "{\"E\":\"E3\",\"F\":\"F3\",\"G\":\"G3\",\"A\":\"A1\",\"B\":\"B1\",\"D\":\"D2\"}",
        in_val: &StructEmbedded {},
        want: addr(StructEmbedded { x: StructEmbeddedL1 { x: &StructEmbeddedL2 { a: "A1", b: "B1" }, StructEmbed1: StructEmbed1 { d: "D2" } }, StructEmbed2: &StructEmbed2 { e: "E3", f: "F3", g: "G3" } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Embed/Merge"),
        in_buf: "{\"E\":\"E3\",\"F\":\"F3\",\"G\":\"G3\",\"A\":\"A1\",\"B\":\"B1\",\"D\":\"D2\"}",
        in_val: addr(StructEmbedded { x: StructEmbeddedL1 { x: &StructEmbeddedL2 { b: "##", c: "C1" }, StructEmbed1: StructEmbed1 { c: "C2", e: "E2" } }, StructEmbed2: &StructEmbed2 { e: "##", g: "G3" } }),
        want: addr(StructEmbedded { x: StructEmbeddedL1 { x: &StructEmbeddedL2 { a: "A1", b: "B1", c: "C1" }, StructEmbed1: StructEmbed1 { c: "C2", d: "D2", e: "E2" } }, StructEmbed2: &StructEmbed2 { e: "E3", f: "F3", g: "G3" } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/TextValue/Noop"),
        in_buf: "{\"A\":1,\"B\":2}",
        in_val: &StructEmbedTextValue {},
        want: addr(StructEmbedTextValue { a: 1, x: nil as jsontext::Value, b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/TextValue/MergeN1/Nil"),
        in_buf: "{\"A\":1,\"fizz\":\"buzz\",\"B\":2}",
        in_val: &StructEmbedTextValue {},
        want: addr(StructEmbedTextValue { a: 1, x: "{\"fizz\":\"buzz\"}" as jsontext::Value, b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/TextValue/MergeN1/Empty"),
        in_buf: "{\"A\":1,\"fizz\":\"buzz\",\"B\":2}",
        in_val: addr(StructEmbedTextValue { x: jsontext::Value::with_length(0) }),
        want: addr(StructEmbedTextValue { a: 1, x: "{\"fizz\":\"buzz\"}" as jsontext::Value, b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/TextValue/MergeN1/Whitespace"),
        in_buf: "{\"A\":1,\"fizz\":\"buzz\",\"B\":2}",
        in_val: addr(StructEmbedTextValue { x: "\n\r\t " as jsontext::Value }),
        want: addr(StructEmbedTextValue { a: 1, x: "" as jsontext::Value }),
        want_err: eu(err_raw_embed_not_object).with_pos("{\"A\":1,", "/fizz").with_type('"', t<jsontext::Value>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/TextValue/MergeN1/Null"),
        in_buf: "{\"A\":1,\"fizz\":\"buzz\",\"B\":2}",
        in_val: addr(StructEmbedTextValue { x: "null" as jsontext::Value }),
        want: addr(StructEmbedTextValue { a: 1, x: "null" as jsontext::Value }),
        want_err: eu(err_raw_embed_not_object).with_pos("{\"A\":1,", "/fizz").with_type('"', t<jsontext::Value>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/TextValue/MergeN1/ObjectN0"),
        in_buf: "{\"A\":1,\"fizz\":\"buzz\",\"B\":2}",
        in_val: addr(StructEmbedTextValue { x: " { } " as jsontext::Value }),
        want: addr(StructEmbedTextValue { a: 1, x: " {\"fizz\":\"buzz\"}" as jsontext::Value, b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/TextValue/MergeN2/ObjectN1"),
        in_buf: "{\"A\":1,\"fizz\":\"buzz\",\"B\":2,\"foo\": [ 1 , 2 , 3 ]}",
        in_val: addr(StructEmbedTextValue { x: " { \"fizz\" : \"buzz\" } " as jsontext::Value }),
        want: addr(StructEmbedTextValue { a: 1, x: " { \"fizz\" : \"buzz\",\"fizz\":\"buzz\",\"foo\":[ 1 , 2 , 3 ]}" as jsontext::Value, b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/TextValue/Merge/EndObject"),
        in_buf: "{\"A\":1,\"fizz\":\"buzz\",\"B\":2}",
        in_val: addr(StructEmbedTextValue { x: " } " as jsontext::Value }),
        want: addr(StructEmbedTextValue { a: 1, x: ",\"fizz\":\"buzz\"}" as jsontext::Value, b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/TextValue/MergeInvalidValue"),
        in_buf: "{\"A\":1,\"fizz\":nil,\"B\":2}",
        in_val: &StructEmbedTextValue {},
        want: addr(StructEmbedTextValue { a: 1, x: "{\"fizz\":" as jsontext::Value }),
        want_err: new_invalid_character_error("i", "in literal null (expecting 'u')", len64("{\"A\":1,\"fizz\":n"), "/fizz"),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/TextValue/CaseSensitive"),
        in_buf: "{\"A\":1,\"fizz\":\"buzz\",\"B\":2,\"a\":3}",
        in_val: &StructEmbedTextValue {},
        want: addr(StructEmbedTextValue { a: 1, x: "{\"fizz\":\"buzz\",\"a\":3}" as jsontext::Value, b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/TextValue/RejectDuplicateNames"),
        opts: [jsontext::allow_duplicate_names(false)],
        in_buf: "{\"A\":1,\"fizz\":\"buzz\",\"B\":2,\"fizz\":\"buzz\"}",
        in_val: &StructEmbedTextValue {},
        want: addr(StructEmbedTextValue { a: 1, x: "{\"fizz\":\"buzz\"}" as jsontext::Value, b: 2 }),
        want_err: new_duplicate_name_error("", "\"fizz\"" as [byte], len64("{\"A\":1,\"fizz\":\"buzz\",\"B\":2,")),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/TextValue/AllowDuplicateNames"),
        opts: [jsontext::allow_duplicate_names(true)],
        in_buf: "{\"A\":1,\"fizz\":\"buzz\",\"B\":2,\"fizz\":\"buzz\"}",
        in_val: &StructEmbedTextValue {},
        want: addr(StructEmbedTextValue { a: 1, x: "{\"fizz\":\"buzz\",\"fizz\":\"buzz\"}" as jsontext::Value, b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/TextValue/Nested/Noop"),
        in_buf: "{}",
        in_val: &StructEmbedPointerEmbedTextValue {},
        want: &StructEmbedPointerEmbedTextValue {},
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/TextValue/Nested/Alloc"),
        in_buf: "{\"A\":1,\"fizz\":\"buzz\"}",
        in_val: &StructEmbedPointerEmbedTextValue {},
        want: addr(StructEmbedPointerEmbedTextValue { x: &struct { export a: integer `json:"A"`, export x: jsontext::Value `json:",embed"` } { a: 1, x: "{\"fizz\":\"buzz\"}" as jsontext::Value } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/TextValue/Nested/Merge"),
        in_buf: "{\"fizz\":\"buzz\"}",
        in_val: addr(StructEmbedPointerEmbedTextValue { x: &struct { export a: integer `json:"A"`, export x: jsontext::Value `json:",embed"` } { a: 1 } }),
        want: addr(StructEmbedPointerEmbedTextValue { x: &struct { export a: integer `json:"A"`, export x: jsontext::Value `json:",embed"` } { a: 1, x: "{\"fizz\":\"buzz\"}" as jsontext::Value } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/PointerTextValue/Noop"),
        in_buf: "{\"A\":1,\"B\":2}",
        in_val: &StructEmbedPointerTextValue {},
        want: addr(StructEmbedPointerTextValue { a: 1, x: nil, b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/PointerTextValue/Alloc"),
        in_buf: "{\"A\":1,\"fizz\":\"buzz\",\"B\":2}",
        in_val: &StructEmbedPointerTextValue {},
        want: addr(StructEmbedPointerTextValue { a: 1, x: addr("{\"fizz\":\"buzz\"}" as jsontext::Value), b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/PointerTextValue/Merge"),
        in_buf: "{\"A\":1,\"fizz\":\"buzz\",\"B\":2}",
        in_val: addr(StructEmbedPointerTextValue { x: addr("{\"fizz\":\"buzz\"}" as jsontext::Value) }),
        want: addr(StructEmbedPointerTextValue { a: 1, x: addr("{\"fizz\":\"buzz\",\"fizz\":\"buzz\"}" as jsontext::Value), b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/PointerTextValue/Nested/Nil"),
        in_buf: "{\"fizz\":\"buzz\"}",
        in_val: &StructEmbedEmbedPointerTextValue {},
        want: addr(StructEmbedEmbedPointerTextValue { x: struct { export x: &jsontext::Value `json:",embed"` } { x: addr("{\"fizz\":\"buzz\"}" as jsontext::Value) } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringAny/Noop"),
        in_buf: "{\"A\":1,\"B\":2}",
        in_val: &StructEmbedMapStringAny {},
        want: addr(StructEmbedMapStringAny { a: 1, x: nil, b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringAny/MergeN1/Nil"),
        in_buf: "{\"A\":1,\"fizz\":\"buzz\",\"B\":2}",
        in_val: &StructEmbedMapStringAny {},
        want: addr(StructEmbedMapStringAny { a: 1, x: { "fizz": "buzz" }, b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringAny/MergeN1/Empty"),
        in_buf: "{\"A\":1,\"fizz\":\"buzz\",\"B\":2}",
        in_val: addr(StructEmbedMapStringAny { x: JsonObject::new() }),
        want: addr(StructEmbedMapStringAny { a: 1, x: { "fizz": "buzz" }, b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringAny/MergeN1/ObjectN1"),
        in_buf: "{\"A\":1,\"fizz\":{\"charlie\":\"DELTA\",\"echo\":\"foxtrot\"},\"B\":2}",
        in_val: addr(StructEmbedMapStringAny { x: { "fizz": JsonObject { "alpha": "bravo", "charlie": "delta" } } }),
        want: addr(StructEmbedMapStringAny { a: 1, x: { "fizz": JsonObject { "alpha": "bravo", "charlie": "DELTA", "echo": "foxtrot" } }, b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringAny/MergeN2/ObjectN1"),
        in_buf: "{\"A\":1,\"fizz\":\"buzz\",\"B\":2,\"foo\": [ 1 , 2 , 3 ]}",
        in_val: addr(StructEmbedMapStringAny { x: { "fizz": "wuzz" } }),
        want: addr(StructEmbedMapStringAny { a: 1, x: { "fizz": "buzz", "foo": JsonArray { 1.0, 2.0, 3.0 } }, b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringAny/MergeInvalidValue"),
        in_buf: "{\"A\":1,\"fizz\":nil,\"B\":2}",
        in_val: &StructEmbedMapStringAny {},
        want: addr(StructEmbedMapStringAny { a: 1, x: { "fizz": nil } }),
        want_err: new_invalid_character_error("i", "in literal null (expecting 'u')", len64("{\"A\":1,\"fizz\":n"), "/fizz"),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringAny/MergeInvalidValue/Existing"),
        in_buf: "{\"A\":1,\"fizz\":nil,\"B\":2}",
        in_val: addr(StructEmbedMapStringAny { a: 1, x: { "fizz": true } }),
        want: addr(StructEmbedMapStringAny { a: 1, x: { "fizz": true } }),
        want_err: new_invalid_character_error("i", "in literal null (expecting 'u')", len64("{\"A\":1,\"fizz\":n"), "/fizz"),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringAny/CaseSensitive"),
        in_buf: "{\"A\":1,\"fizz\":\"buzz\",\"B\":2,\"a\":3}",
        in_val: &StructEmbedMapStringAny {},
        want: addr(StructEmbedMapStringAny { a: 1, x: { "fizz": "buzz", "a": 3.0 }, b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringAny/RejectDuplicateNames"),
        opts: [jsontext::allow_duplicate_names(false)],
        in_buf: "{\"A\":1,\"fizz\":\"buzz\",\"B\":2,\"fizz\":\"buzz\"}",
        in_val: &StructEmbedMapStringAny {},
        want: addr(StructEmbedMapStringAny { a: 1, x: { "fizz": "buzz" }, b: 2 }),
        want_err: new_duplicate_name_error("", "\"fizz\"" as [byte], len64("{\"A\":1,\"fizz\":\"buzz\",\"B\":2,")),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringAny/AllowDuplicateNames"),
        opts: [jsontext::allow_duplicate_names(true)],
        in_buf: "{\"A\":1,\"fizz\":{\"one\":1,\"two\":-2},\"B\":2,\"fizz\":{\"two\":2,\"three\":3}}",
        in_val: &StructEmbedMapStringAny {},
        want: addr(StructEmbedMapStringAny { a: 1, x: { "fizz": JsonObject { "one": 1.0, "two": 2.0, "three": 3.0 } }, b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringAny/Nested/Noop"),
        in_buf: "{}",
        in_val: &StructEmbedPointerEmbedMapStringAny {},
        want: &StructEmbedPointerEmbedMapStringAny {},
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringAny/Nested/Alloc"),
        in_buf: "{\"A\":1,\"fizz\":\"buzz\"}",
        in_val: &StructEmbedPointerEmbedMapStringAny {},
        want: addr(StructEmbedPointerEmbedMapStringAny { x: &struct { export a: integer `json:"A"`, export x: JsonObject `json:",embed"` } { a: 1, x: { "fizz": "buzz" } } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringAny/Nested/Merge"),
        in_buf: "{\"fizz\":\"buzz\"}",
        in_val: addr(StructEmbedPointerEmbedMapStringAny { x: &struct { export a: integer `json:"A"`, export x: JsonObject `json:",embed"` } { a: 1 } }),
        want: addr(StructEmbedPointerEmbedMapStringAny { x: &struct { export a: integer `json:"A"`, export x: JsonObject `json:",embed"` } { a: 1, x: { "fizz": "buzz" } } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringInt/UnmarshalFunc"),
        opts: [with_unmarshalers(unmarshal_func(function(b: [byte], mutable v: &any) -> Error {
            let mutable err: Error = nil
            (*v, err) = strconv::parse_float(bytes::trim(b, "\"") as string, 64)
            return err
        }))],
        in_buf: "{\"D\":\"1.1\",\"E\":\"2.2\",\"F\":\"3.3\"}",
        in_val: &StructEmbedMapStringAny {},
        want: addr(StructEmbedMapStringAny { x: { "D": 1.1, "E": 2.2, "F": 3.3 } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/PointerMapStringAny/Noop"),
        in_buf: "{\"A\":1,\"B\":2}",
        in_val: &StructEmbedPointerMapStringAny {},
        want: addr(StructEmbedPointerMapStringAny { a: 1, x: nil, b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/PointerMapStringAny/Alloc"),
        in_buf: "{\"A\":1,\"fizz\":\"buzz\",\"B\":2}",
        in_val: &StructEmbedPointerMapStringAny {},
        want: addr(StructEmbedPointerMapStringAny { a: 1, x: addr(JsonObject { "fizz": "buzz" }), b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/PointerMapStringAny/Merge"),
        in_buf: "{\"A\":1,\"fizz\":\"wuzz\",\"B\":2}",
        in_val: addr(StructEmbedPointerMapStringAny { x: addr(JsonObject { "fizz": "buzz" }) }),
        want: addr(StructEmbedPointerMapStringAny { a: 1, x: addr(JsonObject { "fizz": "wuzz" }), b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/PointerMapStringAny/Nested/Nil"),
        in_buf: "{\"fizz\":\"buzz\"}",
        in_val: &StructEmbedEmbedPointerMapStringAny {},
        want: addr(StructEmbedEmbedPointerMapStringAny { x: struct { export x: &JsonObject `json:",embed"` } { x: addr(JsonObject { "fizz": "buzz" }) } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringInt"),
        in_buf: "{\"zero\": 0, \"one\": 1, \"two\": 2}",
        in_val: &StructEmbedMapStringInt {},
        want: addr(StructEmbedMapStringInt { x: { "zero": 0, "one": 1, "two": 2 } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringInt/Null"),
        in_buf: "{\"zero\": 0, \"one\": null, \"two\": 2}",
        in_val: &StructEmbedMapStringInt {},
        want: addr(StructEmbedMapStringInt { x: { "zero": 0, "one": 0, "two": 2 } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringInt/Invalid"),
        in_buf: "{\"zero\": 0, \"one\": {}, \"two\": 2}",
        in_val: &StructEmbedMapStringInt {},
        want: addr(StructEmbedMapStringInt { x: { "zero": 0, "one": 0 } }),
        want_err: eu(nil).with_pos("{\"zero\": 0, \"one\": ", "/one").with_type('{', t<integer>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringInt/StringifiedNumbers"),
        opts: [stringify_numbers(true)],
        in_buf: "{\"zero\": \"0\", \"one\": \"1\", \"two\": \"2\"}",
        in_val: &StructEmbedMapStringInt {},
        want: addr(StructEmbedMapStringInt { x: { "zero": 0, "one": 1, "two": 2 } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapStringInt/UnmarshalFunc"),
        opts: [with_unmarshalers(unmarshal_func(function(b: [byte], mutable v: &integer) -> Error {
            let (i, err) = strconv::parse_int(bytes::trim(b, "\"") as string, 10, 64)
            if err != nil {
                return err
            }
            *v = i as integer
            return nil
        }))],
        in_buf: "{\"zero\": \"0\", \"one\": \"1\", \"two\": \"2\"}",
        in_val: &StructEmbedMapStringInt {},
        want: addr(StructEmbedMapStringInt { x: { "zero": 0, "one": 1, "two": 2 } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapNamedStringInt"),
        in_buf: "{\"zero\": 0, \"one\": 1, \"two\": 2}",
        in_val: &StructEmbedMapNamedStringInt {},
        want: addr(StructEmbedMapNamedStringInt { x: { "zero": 0, "one": 1, "two": 2 } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapNamedStringInt/Null"),
        in_buf: "{\"zero\": 0, \"one\": null, \"two\": 2}",
        in_val: &StructEmbedMapNamedStringInt {},
        want: addr(StructEmbedMapNamedStringInt { x: { "zero": 0, "one": 0, "two": 2 } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapNamedStringInt/Invalid"),
        in_buf: "{\"zero\": 0, \"one\": {}, \"two\": 2}",
        in_val: &StructEmbedMapNamedStringInt {},
        want: addr(StructEmbedMapNamedStringInt { x: { "zero": 0, "one": 0 } }),
        want_err: eu(nil).with_pos("{\"zero\": 0, \"one\": ", "/one").with_type('{', t<integer>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapNamedStringInt/StringifiedNumbers"),
        opts: [stringify_numbers(true)],
        in_buf: "{\"zero\": \"0\", \"one\": 1, \"two\": \"2\"}",
        in_val: &StructEmbedMapNamedStringInt {},
        want: addr(StructEmbedMapNamedStringInt { x: { "zero": 0, "one": 0 } }),
        want_err: eu(nil).with_pos("{\"zero\": \"0\", \"one\": ", "/one").with_type('0', t<integer>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapNamedStringInt/UnmarshalFunc"),
        opts: [with_unmarshalers(unmarshal_func(function(b: [byte], mutable v: &integer) -> Error {
            let (i, err) = strconv::parse_int(bytes::trim(b, "\"") as string, 10, 64)
            if err != nil {
                return err
            }
            *v = i as integer
            return nil
        }))],
        in_buf: "{\"zero\": \"0\", \"one\": \"1\", \"two\": \"2\"}",
        in_val: &StructEmbedMapNamedStringInt {},
        want: addr(StructEmbedMapNamedStringInt { x: { "zero": 0, "one": 1, "two": 2 } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapNamedStringAny/Noop"),
        in_buf: "{\"A\":1,\"B\":2}",
        in_val: &StructEmbedMapNamedStringAny {},
        want: addr(StructEmbedMapNamedStringAny { a: 1, x: nil, b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapNamedStringAny/MergeN1/Nil"),
        in_buf: "{\"A\":1,\"fizz\":\"buzz\",\"B\":2}",
        in_val: &StructEmbedMapNamedStringAny {},
        want: addr(StructEmbedMapNamedStringAny { a: 1, x: { "fizz": "buzz" }, b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapNamedStringAny/MergeN1/Empty"),
        in_buf: "{\"A\":1,\"fizz\":\"buzz\",\"B\":2}",
        in_val: addr(StructEmbedMapNamedStringAny { x: ({NamedString_inner: any})::new() }),
        want: addr(StructEmbedMapNamedStringAny { a: 1, x: { "fizz": "buzz" }, b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapNamedStringAny/MergeN1/ObjectN1"),
        in_buf: "{\"A\":1,\"fizz\":{\"charlie\":\"DELTA\",\"echo\":\"foxtrot\"},\"B\":2}",
        in_val: addr(StructEmbedMapNamedStringAny { x: { "fizz": JsonObject { "alpha": "bravo", "charlie": "delta" } } }),
        want: addr(StructEmbedMapNamedStringAny { a: 1, x: { "fizz": JsonObject { "alpha": "bravo", "charlie": "DELTA", "echo": "foxtrot" } }, b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapNamedStringAny/MergeN2/ObjectN1"),
        in_buf: "{\"A\":1,\"fizz\":\"buzz\",\"B\":2,\"foo\": [ 1 , 2 , 3 ]}",
        in_val: addr(StructEmbedMapNamedStringAny { x: { "fizz": "wuzz" } }),
        want: addr(StructEmbedMapNamedStringAny { a: 1, x: { "fizz": "buzz", "foo": JsonArray { 1.0, 2.0, 3.0 } }, b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapNamedStringAny/MergeInvalidValue"),
        in_buf: "{\"A\":1,\"fizz\":nil,\"B\":2}",
        in_val: &StructEmbedMapNamedStringAny {},
        want: addr(StructEmbedMapNamedStringAny { a: 1, x: { "fizz": nil } }),
        want_err: new_invalid_character_error("i", "in literal null (expecting 'u')", len64("{\"A\":1,\"fizz\":n"), "/fizz"),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapNamedStringAny/MergeInvalidValue/Existing"),
        in_buf: "{\"A\":1,\"fizz\":nil,\"B\":2}",
        in_val: addr(StructEmbedMapNamedStringAny { a: 1, x: { "fizz": true } }),
        want: addr(StructEmbedMapNamedStringAny { a: 1, x: { "fizz": true } }),
        want_err: new_invalid_character_error("i", "in literal null (expecting 'u')", len64("{\"A\":1,\"fizz\":n"), "/fizz"),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapNamedStringAny/CaseSensitive"),
        in_buf: "{\"A\":1,\"fizz\":\"buzz\",\"B\":2,\"a\":3}",
        in_val: &StructEmbedMapNamedStringAny {},
        want: addr(StructEmbedMapNamedStringAny { a: 1, x: { "fizz": "buzz", "a": 3.0 }, b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapNamedStringAny/RejectDuplicateNames"),
        opts: [jsontext::allow_duplicate_names(false)],
        in_buf: "{\"A\":1,\"fizz\":\"buzz\",\"B\":2,\"fizz\":\"buzz\"}",
        in_val: &StructEmbedMapNamedStringAny {},
        want: addr(StructEmbedMapNamedStringAny { a: 1, x: { "fizz": "buzz" }, b: 2 }),
        want_err: new_duplicate_name_error("", "\"fizz\"" as [byte], len64("{\"A\":1,\"fizz\":\"buzz\",\"B\":2,")),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/MapNamedStringAny/AllowDuplicateNames"),
        opts: [jsontext::allow_duplicate_names(true)],
        in_buf: "{\"A\":1,\"fizz\":{\"one\":1,\"two\":-2},\"B\":2,\"fizz\":{\"two\":2,\"three\":3}}",
        in_val: &StructEmbedMapNamedStringAny {},
        want: addr(StructEmbedMapNamedStringAny { a: 1, x: { "fizz": ({string: any}) { "one": 1.0, "two": 2.0, "three": 3.0 } }, b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/EmbeddedFallback/RejectUnknownMembers"),
        opts: [reject_unknown_members(true)],
        in_buf: "{\"A\":1,\"fizz\":\"buzz\",\"B\":2}",
        in_val: &StructEmbedTextValue {},
        want: addr(StructEmbedTextValue { a: 1, x: "{\"fizz\":\"buzz\"}" as jsontext::Value, b: 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/UnknownIgnored"),
        opts: [reject_unknown_members(false)],
        in_buf: "{\"unknown\":\"fizzbuzz\"}",
        in_val: &StructAll {},
        want: &StructAll {},
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/RejectUnknownMembers"),
        opts: [reject_unknown_members(true)],
        in_buf: "{\"unknown\":\"fizzbuzz\"}",
        in_val: &StructAll {},
        want: &StructAll {},
        want_err: eu(err_unknown_name).with_pos("{", "/unknown").with_type('"', t<StructAll>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/UnexportedIgnored"),
        in_buf: "{\"ignored\":\"unused\"}",
        in_val: &StructUnexportedIgnored {},
        want: &StructUnexportedIgnored {},
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/IgnoredUnexportedEmbedded"),
        in_buf: "{\"namedString\":\"unused\"}",
        in_val: &StructIgnoredUnexportedEmbedded {},
        want: &StructIgnoredUnexportedEmbedded {},
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/NoCase/Exact"),
        in_buf: "{\"Aaa\":\"Aaa\",\"AA_A\":\"AA_A\",\"AaA\":\"AaA\",\"AAa\":\"AAa\",\"AAA\":\"AAA\"}",
        in_val: &StructNoCase {},
        want: addr(StructNoCase { aa_a_2: "AaA", a_aa: "AAa", aaa: "Aaa", aaa_2: "AAA", aa_a: "AA_A" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/NoCase/CaseInsensitiveDefault/Ambiguous"),
        opts: [jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"aa_a\":\"aa_a\"}",
        in_val: &StructNoCase {},
        want: addr(StructNoCase { aa_a_2: "aa_a" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/NoCase/CaseInsensitiveDefault/Ambiguous"),
        in_buf: "{\"aa_a\":\"aa_a\"}",
        in_val: &StructNoCase {},
        want: addr(StructNoCase {}),
        want_err: eu(err_ambiguous_name).with_pos("{", "/aa_a").with_type('"', t<StructNoCase>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/NoCase/MatchCaseSensitiveDelimiter"),
        opts: [jsonflags::MATCH_CASE_SENSITIVE_DELIMITER | 1],
        in_buf: "{\"aa_a\":\"aa_a\"}",
        in_val: &StructNoCase {},
        want: addr(StructNoCase {}),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/NoCase/MatchCaseInsensitiveNames+MatchCaseSensitiveDelimiter"),
        opts: [match_case_insensitive_names(true), jsonflags::MATCH_CASE_SENSITIVE_DELIMITER | 1],
        in_buf: "{\"aa_a\":\"aa_a\"}",
        in_val: &StructNoCase {},
        want: addr(StructNoCase { aa_a: "aa_a" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/NoCase/Merge/AllowDuplicateNames"),
        opts: [jsontext::allow_duplicate_names(true), jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"AaA\":\"AaA\",\"aaa\":\"aaa\",\"aAa\":\"aAa\"}",
        in_val: &StructNoCase {},
        want: addr(StructNoCase { aa_a_2: "aAa" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/NoCase/Merge/AllowDuplicateNames/Ambiguous"),
        opts: [jsontext::allow_duplicate_names(true)],
        in_buf: "{\"AaA\":\"AaA\",\"aaa\":\"aaa\",\"aAa\":\"aAa\"}",
        in_val: &StructNoCase {},
        want: addr(StructNoCase { aa_a_2: "AaA" }),
        want_err: eu(err_ambiguous_name).with_pos("{\"AaA\":\"AaA\",", "/aaa").with_type('"', t<StructNoCase>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/NoCase/Merge/RejectDuplicateNames/Ambiguous"),
        opts: [jsontext::allow_duplicate_names(false)],
        in_buf: "{\"AaA\":\"AaA\",\"aaa\":\"aaa\"}",
        in_val: &StructNoCase {},
        want: addr(StructNoCase { aa_a_2: "AaA" }),
        want_err: eu(err_ambiguous_name).with_pos("{\"AaA\":\"AaA\",", "/aaa").with_type('"', t<StructNoCase>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/CaseSensitive"),
        in_buf: "{\"BOOL\": true, \"STRING\": \"hello\", \"BYTES\": \"AQID\", \"INT\": -64, \"UINT\": 64, \"FLOAT\": 3.14159}",
        in_val: &StructScalars {},
        want: addr(StructScalars {}),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/DuplicateName/NoCase/ExactDifferent"),
        in_buf: "{\"AAA\":\"AAA\",\"AaA\":\"AaA\",\"AAa\":\"AAa\",\"Aaa\":\"Aaa\"}",
        in_val: addr(StructNoCaseEmbedTextValue {}),
        want: addr(StructNoCaseEmbedTextValue { aaa: "AAA", aa_a: "AaA", a_aa: "AAa", aaa_2: "Aaa" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/DuplicateName/NoCase/ExactConflict"),
        in_buf: "{\"AAA\":\"AAA\",\"AAA\":\"AAA\"}",
        in_val: addr(StructNoCaseEmbedTextValue {}),
        want: addr(StructNoCaseEmbedTextValue { aaa: "AAA" }),
        want_err: new_duplicate_name_error("", "\"AAA\"" as [byte], len64("{\"AAA\":\"AAA\",")),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/DuplicateName/NoCase/OverwriteExact"),
        in_buf: "{\"AAA\":\"after\"}",
        in_val: addr(StructNoCaseEmbedTextValue { aaa: "before" }),
        want: addr(StructNoCaseEmbedTextValue { aaa: "after" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/AmbiguousName/NoCase"),
        in_buf: "{\"aaa\":\"aaa\"}",
        in_val: addr(StructNoCaseEmbedTextValue {}),
        want: addr(StructNoCaseEmbedTextValue {}),
        want_err: eu(err_ambiguous_name).with_pos("{", "/aaa").with_type('"', t<StructNoCaseEmbedTextValue>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/DuplicateName/Embed/Unknown"),
        in_buf: "{\"unknown\":\"\"}",
        in_val: addr(StructNoCaseEmbedTextValue {}),
        want: addr(StructNoCaseEmbedTextValue { x: "{\"unknown\":\"\"}" as jsontext::Value }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/DuplicateName/Embed/UnknownMerge"),
        in_buf: "{\"unknown\":\"\"}",
        in_val: addr(StructNoCaseEmbedTextValue { x: "{\"unknown\":\"\"}" as jsontext::Value }),
        want: addr(StructNoCaseEmbedTextValue { x: "{\"unknown\":\"\",\"unknown\":\"\"}" as jsontext::Value }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/DuplicateName/Embed/NoCaseOkay"),
        in_buf: "{\"b\":\"\",\"B\":\"\"}",
        in_val: addr(StructNoCaseEmbedTextValue {}),
        want: addr(StructNoCaseEmbedTextValue { x: "{\"b\":\"\",\"B\":\"\"}" as jsontext::Value }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/DuplicateName/Embed/ExactConflict"),
        in_buf: "{\"b\":\"\",\"b\":\"\"}",
        in_val: addr(StructNoCaseEmbedTextValue {}),
        want: addr(StructNoCaseEmbedTextValue { x: "{\"b\":\"\"}" as jsontext::Value }),
        want_err: new_duplicate_name_error("", "\"b\"" as [byte], len64("{\"b\":\"\",")),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Invalid/ErrUnexpectedEOF"),
        in_buf: "",
        in_val: addr(StructAll {}),
        want: addr(StructAll {}),
        want_err: &jsontext::SyntacticError { err: io::err_unexpected_eof },
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Invalid/ErrUnexpectedEOF"),
        in_buf: " \n\r\t",
        in_val: addr(StructAll {}),
        want: addr(StructAll {}),
        want_err: &jsontext::SyntacticError { err: io::err_unexpected_eof, byte_offset: len64(" \n\r\t") },
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Invalid/NestedErrUnexpectedEOF"),
        in_buf: "{\"Pointer\":",
        in_val: addr(StructAll {}),
        want: addr(StructAll { pointer: &StructAll {} }),
        want_err: &jsontext::SyntacticError { byte_offset: len64("{\"Pointer\":"), json_pointer: "/Pointer", err: io::err_unexpected_eof },
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Invalid/Conflicting"),
        in_buf: "{}",
        in_val: addr(StructConflicting {}),
        want: addr(StructConflicting {}),
        want_err: eu(errors::new("Go struct fields a and b conflict over JSON object name \"conflict\"")).with_type('{', t<StructConflicting>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Invalid/NoneExported"),
        in_buf: " {}",
        in_val: addr(StructNoneExported {}),
        want: addr(StructNoneExported {}),
        want_err: eu(err_no_exported_fields).with_pos(" ", "").with_type('{', t<StructNoneExported>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Invalid/MalformedTag"),
        in_buf: "{}",
        in_val: addr(StructMalformedTag {}),
        want: addr(StructMalformedTag {}),
        want_err: eu(errors::new("Go struct field malformed has malformed `json` tag: invalid character '\"' at start of option (expecting Unicode letter)")).with_type('{', t<StructMalformedTag>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Invalid/UnexportedTag"),
        in_buf: "{}",
        in_val: addr(StructUnexportedTag {}),
        want: addr(StructUnexportedTag {}),
        want_err: eu(errors::new("unexported Go struct field unexported cannot have non-ignored `json:\"name\"` tag")).with_type('{', t<StructUnexportedTag>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Invalid/ExportedEmbedded"),
        in_buf: "{\"NamedString\":\"hello\"}",
        in_val: addr(StructExportedEmbedded {}),
        want: addr(StructExportedEmbedded {}),
        want_err: eu(errors::new("embedded Go struct field NamedString of non-struct type must be explicitly given a JSON name")).with_type('{', t<StructExportedEmbedded>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Valid/ExportedEmbedded"),
        opts: [jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"NamedString\":\"hello\"}",
        in_val: addr(StructExportedEmbedded {}),
        want: addr(StructExportedEmbedded { NamedString: "hello" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Valid/ExportedEmbeddedTag"),
        in_buf: "{\"name\":\"hello\"}",
        in_val: addr(StructExportedEmbeddedTag {}),
        want: addr(StructExportedEmbeddedTag { NamedString: "hello" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Invalid/UnexportedEmbedded"),
        in_buf: "{}",
        in_val: addr(StructUnexportedEmbedded {}),
        want: addr(StructUnexportedEmbedded {}),
        want_err: eu(errors::new("embedded Go struct field NamedString_inner of non-struct type must be explicitly given a JSON name")).with_type('{', t<StructUnexportedEmbedded>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/UnexportedEmbeddedStruct"),
        in_buf: "{\"Bool\":true,\"FizzBuzz\":5,\"Addr\":\"192.168.0.1\"}",
        in_val: addr(StructUnexportedEmbeddedStruct {}),
        want: addr(StructUnexportedEmbeddedStruct { StructOmitZeroAll: StructOmitZeroAll { bool: true }, fizz_buzz: 5, StructNestedAddr: StructNestedAddr { addr: netip::addr_from4(([byte; 4]) { 192, 168, 0, 1 }) } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/UnexportedEmbeddedStructPointer/Nil"),
        in_buf: "{\"Bool\":true,\"FizzBuzz\":5}",
        in_val: addr(StructUnexportedEmbeddedStructPointer {}),
        want_err: eu(err_nil_field).with_pos("{\"Bool\":", "/Bool").with_type(0, t<StructUnexportedEmbeddedStructPointer>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/UnexportedEmbeddedStructPointer/Nil"),
        in_buf: "{\"FizzBuzz\":5,\"Addr\":\"192.168.0.1\"}",
        in_val: addr(StructUnexportedEmbeddedStructPointer {}),
        want_err: eu(err_nil_field).with_pos("{\"FizzBuzz\":5,\"Addr\":", "/Addr").with_type(0, t<StructUnexportedEmbeddedStructPointer>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/UnexportedEmbeddedStructPointer/Nil"),
        in_buf: "{\"Bool\":true,\"FizzBuzz\":10,\"Addr\":\"192.168.0.1\"}",
        in_val: addr(StructUnexportedEmbeddedStructPointer { StructOmitZeroAll: &StructOmitZeroAll { int: 5 }, fizz_buzz: 5, StructNestedAddr: &StructNestedAddr { addr: netip::addr_from4(([byte; 4]) { 127, 0, 0, 1 }) } }),
        want: addr(StructUnexportedEmbeddedStructPointer { StructOmitZeroAll: &StructOmitZeroAll { bool: true, int: 5 }, fizz_buzz: 10, StructNestedAddr: &StructNestedAddr { addr: netip::addr_from4(([byte; 4]) { 192, 168, 0, 1 }) } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/Unknown"),
        in_buf: "{\n\t\"object0\": {},\n\t\"object1\": {\"key1\": \"value\"},\n\t\"object2\": {\"key1\": \"value\", \"key2\": \"value\"},\n\t\"objects\": {\"\":{\"\":{\"\":{}}}},\n\t\"array0\": [],\n\t\"array1\": [\"value1\"],\n\t\"array2\": [\"value1\", \"value2\"],\n\t\"array\": [[[]]],\n\t\"scalars\": [null, false, true, \"string\", 12.345]\n}",
        in_val: addr(struct {}),
        want: addr(struct {}),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Structs/IgnoreInvalidFormat"),
        opts: [invalid_format_option],
        in_buf: "{\"Field\":\"Value\"}",
        in_val: addr(struct { export field: string `json:"Field"` } {}),
        want: addr(struct { export field: string `json:"Field"` } { field: "Value" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Slices/Null"),
        in_buf: "null",
        in_val: addr(([string]) { "something" }),
        want: addr(nil as [string]),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Slices/Bool"),
        in_buf: "[true,false]",
        in_val: &([boolean])::zero(),
        want: addr(([boolean]) { true, false }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Slices/String"),
        in_buf: "[\"hello\",\"goodbye\"]",
        in_val: &([string])::zero(),
        want: addr(([string]) { "hello", "goodbye" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Slices/Bytes"),
        in_buf: "[\"aGVsbG8=\",\"Z29vZGJ5ZQ==\"]",
        in_val: &([[byte]])::zero(),
        want: addr(([[byte]]) { "hello" as [byte], "goodbye" as [byte] }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Slices/Int"),
        in_buf: "[-2,-1,0,1,2]",
        in_val: &([integer])::zero(),
        want: addr(([integer]) { -2, -1, 0, 1, 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Slices/Uint"),
        in_buf: "[0,1,2,3,4]",
        in_val: &([uint])::zero(),
        want: addr(([uint]) { 0, 1, 2, 3, 4 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Slices/Float"),
        in_buf: "[3.14159,12.34]",
        in_val: &([float])::zero(),
        want: addr(([float]) { 3.14159, 12.34 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Slices/Merge"),
        in_buf: "[{\"k3\":\"v3\"},{\"k4\":\"v4\"}]",
        in_val: addr(([{string: string}]) { { "k1": "v1" }, { "k2": "v2" } }[..<1]),
        want: addr(([{string: string}]) { { "k3": "v3" }, { "k4": "v4" } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Slices/Invalid/Channel"),
        in_buf: "[\"hello\"]",
        in_val: &([Channel<string>])::zero(),
        want: addr(([Channel<string>]) { nil }),
        want_err: eu(nil).with_pos("[", "/0").with_type(0, t<Channel<string>>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Slices/RecursiveSlice"),
        in_buf: "[[],[],[[]],[[],[]]]",
        in_val: &RecursiveSlice::zero(),
        want: addr(RecursiveSlice { RecursiveSlice::with_length(0), RecursiveSlice::with_length(0), RecursiveSlice { RecursiveSlice::with_length(0) }, RecursiveSlice { RecursiveSlice::with_length(0), RecursiveSlice::with_length(0) } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Slices/Invalid/Bool"),
        in_buf: "true",
        in_val: addr(([string]) { "nochange" }),
        want: addr(([string]) { "nochange" }),
        want_err: eu(nil).with_type('t', t<[string]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Slices/Invalid/String"),
        in_buf: "\"\"",
        in_val: addr(([string]) { "nochange" }),
        want: addr(([string]) { "nochange" }),
        want_err: eu(nil).with_type('"', t<[string]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Slices/Invalid/Number"),
        in_buf: "0",
        in_val: addr(([string]) { "nochange" }),
        want: addr(([string]) { "nochange" }),
        want_err: eu(nil).with_type('0', t<[string]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Slices/Invalid/Object"),
        in_buf: "{}",
        in_val: addr(([string]) { "nochange" }),
        want: addr(([string]) { "nochange" }),
        want_err: eu(nil).with_type('{', t<[string]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Slices/IgnoreInvalidFormat"),
        opts: [invalid_format_option],
        in_buf: "[false,true]",
        in_val: addr(([boolean]) { true, false }),
        want: addr(([boolean]) { false, true }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Arrays/Null"),
        in_buf: "null",
        in_val: addr(([string; 1]) { "something" }),
        want: addr(([string; 1])::zero()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Arrays/Bool"),
        in_buf: "[true,false]",
        in_val: &([boolean; 2])::zero(),
        want: addr(([boolean; 2]) { true, false }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Arrays/String"),
        in_buf: "[\"hello\",\"goodbye\"]",
        in_val: &([string; 2])::zero(),
        want: addr(([string; 2]) { "hello", "goodbye" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Arrays/Bytes"),
        in_buf: "[\"aGVsbG8=\",\"Z29vZGJ5ZQ==\"]",
        in_val: &([[byte]; 2])::zero(),
        want: addr(([[byte]; 2]) { "hello" as [byte], "goodbye" as [byte] }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Arrays/Int"),
        in_buf: "[-2,-1,0,1,2]",
        in_val: &([integer; 5])::zero(),
        want: addr(([integer; 5]) { -2, -1, 0, 1, 2 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Arrays/Uint"),
        in_buf: "[0,1,2,3,4]",
        in_val: &([uint; 5])::zero(),
        want: addr(([uint; 5]) { 0, 1, 2, 3, 4 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Arrays/Float"),
        in_buf: "[3.14159,12.34]",
        in_val: &([float; 2])::zero(),
        want: addr(([float; 2]) { 3.14159, 12.34 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Arrays/Merge"),
        in_buf: "[{\"k3\":\"v3\"},{\"k4\":\"v4\"}]",
        in_val: addr(([{string: string}; 2]) { { "k1": "v1" }, { "k2": "v2" } }),
        want: addr(([{string: string}; 2]) { { "k3": "v3" }, { "k4": "v4" } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Arrays/Invalid/Channel"),
        in_buf: "[\"hello\"]",
        in_val: &([Channel<string>; 1])::zero(),
        want: &([Channel<string>; 1])::zero(),
        want_err: eu(nil).with_pos("[", "/0").with_type(0, t<Channel<string>>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Arrays/Invalid/Underflow"),
        in_buf: "{\"F\":[   ]}",
        in_val: &struct { export f: [string; 1] `json:"F"` } {},
        want: addr(struct { export f: [string; 1] `json:"F"` } {}),
        want_err: eu(err_array_underflow).with_pos("{\"F\":[   ", "/F").with_type(']', t<[string; 1]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Arrays/Invalid/Underflow/UnmarshalArrayFromAnyLength"),
        opts: [jsonflags::UNMARSHAL_ARRAY_FROM_ANY_LENGTH | 1],
        in_buf: "[-1,-2]",
        in_val: addr(([integer; 4]) { 1, 2, 3, 4 }),
        want: addr(([integer; 4]) { -1, -2, 0, 0 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Arrays/Invalid/Overflow"),
        in_buf: "[\"1\",\"2\"]",
        in_val: &([string; 1])::zero(),
        want: addr(([string; 1]) { "1" }),
        want_err: eu(err_array_overflow).with_pos("[\"1\",\"2\"", "").with_type(']', t<[string; 1]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Arrays/Invalid/Overflow/UnmarshalArrayFromAnyLength"),
        opts: [jsonflags::UNMARSHAL_ARRAY_FROM_ANY_LENGTH | 1],
        in_buf: "[-1,-2,-3,-4,-5,-6]",
        in_val: addr(([integer; 4]) { 1, 2, 3, 4 }),
        want: addr(([integer; 4]) { -1, -2, -3, -4 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Arrays/Invalid/Bool"),
        in_buf: "true",
        in_val: addr(([string; 1]) { "nochange" }),
        want: addr(([string; 1]) { "nochange" }),
        want_err: eu(nil).with_type('t', t<[string; 1]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Arrays/Invalid/String"),
        in_buf: "\"\"",
        in_val: addr(([string; 1]) { "nochange" }),
        want: addr(([string; 1]) { "nochange" }),
        want_err: eu(nil).with_type('"', t<[string; 1]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Arrays/Invalid/Number"),
        in_buf: "0",
        in_val: addr(([string; 1]) { "nochange" }),
        want: addr(([string; 1]) { "nochange" }),
        want_err: eu(nil).with_type('0', t<[string; 1]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Arrays/Invalid/Object"),
        in_buf: "{}",
        in_val: addr(([string; 1]) { "nochange" }),
        want: addr(([string; 1]) { "nochange" }),
        want_err: eu(nil).with_type('{', t<[string; 1]>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Arrays/IgnoreInvalidFormat"),
        opts: [invalid_format_option],
        in_buf: "[false,true]",
        in_val: addr(([boolean; 2]) { true, false }),
        want: addr(([boolean; 2]) { false, true }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Pointers/NullL0"),
        in_buf: "null",
        in_val: &(&string)::zero(),
        want: addr(nil as &string),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Pointers/NullL1"),
        in_buf: "null",
        in_val: addr(&(&string)::zero()),
        want: addr(nil as &&string),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Pointers/Bool"),
        in_buf: "true",
        in_val: addr(&boolean::zero()),
        want: addr(addr(true)),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Pointers/String"),
        in_buf: "\"hello\"",
        in_val: addr(&string::zero()),
        want: addr(addr("hello")),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Pointers/Bytes"),
        in_buf: "\"aGVsbG8=\"",
        in_val: addr(&([byte])::zero()),
        want: addr(addr("hello" as [byte])),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Pointers/Int"),
        in_buf: "-123",
        in_val: addr(&integer::zero()),
        want: addr(addr((-123) as integer)),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Pointers/Uint"),
        in_buf: "123",
        in_val: addr(&integer::zero()),
        want: addr(addr(123 as integer)),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Pointers/Float"),
        in_buf: "123.456",
        in_val: addr(&float::zero()),
        want: addr(addr(123.456 as float)),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Pointers/Allocate"),
        in_buf: "\"hello\"",
        in_val: addr(nil as &string),
        want: addr(addr("hello")),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Points/IgnoreInvalidFormat"),
        opts: [invalid_format_option],
        in_buf: "true",
        in_val: addr(&boolean::zero()),
        want: addr(addr(true)),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Interfaces/Empty/Null"),
        in_buf: "null",
        in_val: &any::zero(),
        want: &any::zero(),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Interfaces/NonEmpty/Null"),
        in_buf: "null",
        in_val: &io::Reader::zero(),
        want: &io::Reader::zero(),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Interfaces/NonEmpty/Invalid"),
        in_buf: "\"hello\"",
        in_val: &io::Reader::zero(),
        want: &io::Reader::zero(),
        want_err: eu(internal::err_nil_interface).with_type(0, t<io::Reader>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Interfaces/Empty/False"),
        in_buf: "false",
        in_val: &any::zero(),
        want: function() -> any {
            let mutable vi: any = false
            return &vi
        }(),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Interfaces/Empty/True"),
        in_buf: "true",
        in_val: &any::zero(),
        want: function() -> any {
            let mutable vi: any = true
            return &vi
        }(),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Interfaces/Empty/String"),
        in_buf: "\"string\"",
        in_val: &any::zero(),
        want: function() -> any {
            let mutable vi: any = "string"
            return &vi
        }(),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Interfaces/Empty/Number"),
        in_buf: "3.14159",
        in_val: &any::zero(),
        want: function() -> any {
            let mutable vi: any = 3.14159
            return &vi
        }(),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Interfaces/Empty/Object"),
        in_buf: "{\"k\":\"v\"}",
        in_val: &any::zero(),
        want: function() -> any {
            let mutable vi: any = ({string: any}) { "k": "v" }
            return &vi
        }(),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Interfaces/Empty/Array"),
        in_buf: "[\"v\"]",
        in_val: &any::zero(),
        want: function() -> any {
            let mutable vi: any = ([any]) { "v" }
            return &vi
        }(),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Interfaces/NamedAny/String"),
        in_buf: "\"string\"",
        in_val: &NamedAny::zero(),
        want: function() -> NamedAny {
            let mutable vi: NamedAny = "string"
            return &vi
        }(),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Interfaces/Invalid"),
        in_buf: "]",
        in_val: &any::zero(),
        want: &any::zero(),
        want_err: new_invalid_character_error("]", "at start of value", 0, ""),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Interfaces/Merge/Map"),
        in_buf: "{\"k2\":\"v2\"}",
        in_val: function() -> any {
            let mutable vi: any = ({string: string}) { "k1": "v1" }
            return &vi
        }(),
        want: function() -> any {
            let mutable vi: any = ({string: string}) { "k1": "v1", "k2": "v2" }
            return &vi
        }(),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Interfaces/Merge/Struct"),
        in_buf: "{\"Array\":[\"goodbye\"]}",
        in_val: function() -> any {
            let mutable vi: any = StructAll { string: "hello" }
            return &vi
        }(),
        want: function() -> any {
            let mutable vi: any = StructAll { string: "hello", array: ([string; 1]) { "goodbye" } }
            return &vi
        }(),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Interfaces/Merge/NamedInt"),
        in_buf: "64",
        in_val: function() -> any {
            let mutable vi: any = (-64) as NamedInt64
            return &vi
        }(),
        want: function() -> any {
            let mutable vi: any = (+64) as NamedInt64
            return &vi
        }(),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Interfaces/IgnoreInvalidFormat"),
        opts: [invalid_format_option],
        in_buf: "true",
        in_val: &any::zero(),
        want: function() -> any {
            let mutable vi: any = true
            return &vi
        }(),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Interfaces/Any"),
        in_buf: "{\"X\":[null,false,true,\"\",0,{},[]]}",
        in_val: &struct { export x: any `json:"X"` } {},
        want: addr(struct { export x: any `json:"X"` } { x: ([any]) { nil, false, true, "", 0.0, ({string: any})::new(), ([any])::with_length(0) } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Interfaces/Any/Named"),
        in_buf: "{\"X\":[null,false,true,\"\",0,{},[]]}",
        in_val: &struct { export x: NamedAny `json:"X"` } {},
        want: addr(struct { export x: NamedAny `json:"X"` } { x: ([any]) { nil, false, true, "", 0.0, ({string: any})::new(), ([any])::with_length(0) } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Interfaces/Any/Stringified"),
        opts: [stringify_numbers(true)],
        in_buf: "{\"X\":\"0\"}",
        in_val: &struct { export x: any `json:"X"` } {},
        want: addr(struct { export x: any `json:"X"` } { x: "0" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Interfaces/Any/UnmarshalFunc/Any"),
        opts: [with_unmarshalers(unmarshal_func(function(b: [byte], mutable v: &any) -> Error {
            *v = "called"
            return nil
        }))],
        in_buf: "{\"X\":[null,false,true,\"\",0,{},[]]}",
        in_val: &struct { export x: any `json:"X"` } {},
        want: addr(struct { export x: any `json:"X"` } { x: "called" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Interfaces/Any/UnmarshalFunc/Bool"),
        opts: [with_unmarshalers(unmarshal_func(function(b: [byte], mutable v: &boolean) -> Error {
            *v = b as string != "true"
            return nil
        }))],
        in_buf: "{\"X\":[null,false,true,\"\",0,{},[]]}",
        in_val: &struct { export x: any `json:"X"` } {},
        want: addr(struct { export x: any `json:"X"` } { x: ([any]) { nil, true, false, "", 0.0, ({string: any})::new(), ([any])::with_length(0) } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Interfaces/Any/UnmarshalFunc/String"),
        opts: [with_unmarshalers(unmarshal_func(function(b: [byte], mutable v: &string) -> Error {
            *v = "called"
            return nil
        }))],
        in_buf: "{\"X\":[null,false,true,\"\",0,{},[]]}",
        in_val: &struct { export x: any `json:"X"` } {},
        want: addr(struct { export x: any `json:"X"` } { x: ([any]) { nil, false, true, "called", 0.0, ({string: any})::new(), ([any])::with_length(0) } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Interfaces/Any/UnmarshalFunc/Float64"),
        opts: [with_unmarshalers(unmarshal_func(function(b: [byte], mutable v: &float) -> Error {
            *v = 3.14159
            return nil
        }))],
        in_buf: "{\"X\":[null,false,true,\"\",0,{},[]]}",
        in_val: &struct { export x: any `json:"X"` } {},
        want: addr(struct { export x: any `json:"X"` } { x: ([any]) { nil, false, true, "", 3.14159, ({string: any})::new(), ([any])::with_length(0) } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Interfaces/Any/UnmarshalFunc/MapStringAny"),
        opts: [with_unmarshalers(unmarshal_func(function(b: [byte], mutable v: &{string: any}) -> Error {
            *v = { "called": nil }
            return nil
        }))],
        in_buf: "{\"X\":[null,false,true,\"\",0,{},[]]}",
        in_val: &struct { export x: any `json:"X"` } {},
        want: addr(struct { export x: any `json:"X"` } { x: ([any]) { nil, false, true, "", 0.0, ({string: any}) { "called": nil }, ([any])::with_length(0) } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Interfaces/Any/UnmarshalFunc/SliceAny"),
        opts: [with_unmarshalers(unmarshal_func(function(b: [byte], mutable v: &[any]) -> Error {
            *v = ["called"]
            return nil
        }))],
        in_buf: "{\"X\":[null,false,true,\"\",0,{},[]]}",
        in_val: &struct { export x: any `json:"X"` } {},
        want: addr(struct { export x: any `json:"X"` } { x: ([any]) { "called" } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Interfaces/Any/Maps/NonEmpty"),
        in_buf: "{\"X\":{\"fizz\":\"buzz\"}}",
        in_val: &struct { export x: any `json:"X"` } {},
        want: addr(struct { export x: any `json:"X"` } { x: ({string: any}) { "fizz": "buzz" } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Interfaces/Any/Maps/RejectDuplicateNames"),
        in_buf: "{\"X\":{\"fizz\":\"buzz\",\"fizz\":true}}",
        in_val: &struct { export x: any `json:"X"` } {},
        want: addr(struct { export x: any `json:"X"` } { x: ({string: any}) { "fizz": "buzz" } }),
        want_err: new_duplicate_name_error("/X", "\"fizz\"" as [byte], len64("{\"X\":{\"fizz\":\"buzz\",")),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Interfaces/Any/Maps/AllowDuplicateNames"),
        opts: [jsontext::allow_duplicate_names(true)],
        in_buf: "{\"X\":{\"fizz\":\"buzz\",\"fizz\":true}}",
        in_val: &struct { export x: any `json:"X"` } {},
        want: addr(struct { export x: any `json:"X"` } { x: ({string: any}) { "fizz": "buzz" } }),
        want_err: eu(nil).with_pos("{\"X\":{\"fizz\":\"buzz\",\"fizz\":", "/X/fizz").with_type('t', t<string>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Interfaces/Any/Slices/NonEmpty"),
        in_buf: "{\"X\":[\"fizz\",\"buzz\"]}",
        in_val: &struct { export x: any `json:"X"` } {},
        want: addr(struct { export x: any `json:"X"` } { x: ([any]) { "fizz", "buzz" } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Methods/NilPointer/Null"),
        in_buf: "{\"X\":null}",
        in_val: addr(struct { export x: &AllMethods `json:"X"` } { x: nil as &AllMethods }),
        want: addr(struct { export x: &AllMethods `json:"X"` } { x: nil as &AllMethods }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Methods/NilPointer/Value"),
        in_buf: "{\"X\":\"value\"}",
        in_val: addr(struct { export x: &AllMethods `json:"X"` } { x: nil as &AllMethods }),
        want: addr(struct { export x: &AllMethods `json:"X"` } { x: &AllMethods { method: "UnmarshalJSONFrom", value: "\"value\"" as [byte] } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Methods/NilInterface/Null"),
        in_buf: "{\"X\":null}",
        in_val: addr(struct { export x: MarshalerTo `json:"X"` } { x: nil as &AllMethods }),
        want: addr(struct { export x: MarshalerTo `json:"X"` } { x: nil }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Methods/NilInterface/Value"),
        in_buf: "{\"X\":\"value\"}",
        in_val: addr(struct { export x: MarshalerTo `json:"X"` } { x: nil as &AllMethods }),
        want: addr(struct { export x: MarshalerTo `json:"X"` } { x: &AllMethods { method: "UnmarshalJSONFrom", value: "\"value\"" as [byte] } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Methods/AllMethods"),
        in_buf: "{\"X\":\"hello\"}",
        in_val: &struct { export x: &AllMethods `json:"X"` } {},
        want: addr(struct { export x: &AllMethods `json:"X"` } { x: &AllMethods { method: "UnmarshalJSONFrom", value: "\"hello\"" as [byte] } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Methods/AllMethodsExceptJSONv2"),
        in_buf: "{\"X\":\"hello\"}",
        in_val: &struct { export x: &AllMethodsExceptJSONv2 `json:"X"` } {},
        want: addr(struct { export x: &AllMethodsExceptJSONv2 `json:"X"` } { x: &AllMethodsExceptJSONv2 { all_methods: AllMethods { method: "UnmarshalJSON", value: "\"hello\"" as [byte] } } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Methods/AllMethodsExceptJSONv1"),
        in_buf: "{\"X\":\"hello\"}",
        in_val: &struct { export x: &AllMethodsExceptJSONv1 `json:"X"` } {},
        want: addr(struct { export x: &AllMethodsExceptJSONv1 `json:"X"` } { x: &AllMethodsExceptJSONv1 { all_methods: AllMethods { method: "UnmarshalJSONFrom", value: "\"hello\"" as [byte] } } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Methods/AllMethodsExceptText"),
        in_buf: "{\"X\":\"hello\"}",
        in_val: &struct { export x: &AllMethodsExceptText `json:"X"` } {},
        want: addr(struct { export x: &AllMethodsExceptText `json:"X"` } { x: &AllMethodsExceptText { all_methods: AllMethods { method: "UnmarshalJSONFrom", value: "\"hello\"" as [byte] } } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Methods/OnlyMethodJSONv2"),
        in_buf: "{\"X\":\"hello\"}",
        in_val: &struct { export x: &OnlyMethodJSONv2 `json:"X"` } {},
        want: addr(struct { export x: &OnlyMethodJSONv2 `json:"X"` } { x: &OnlyMethodJSONv2 { all_methods: AllMethods { method: "UnmarshalJSONFrom", value: "\"hello\"" as [byte] } } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Methods/OnlyMethodJSONv1"),
        in_buf: "{\"X\":\"hello\"}",
        in_val: &struct { export x: &OnlyMethodJSONv1 `json:"X"` } {},
        want: addr(struct { export x: &OnlyMethodJSONv1 `json:"X"` } { x: &OnlyMethodJSONv1 { all_methods: AllMethods { method: "UnmarshalJSON", value: "\"hello\"" as [byte] } } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Methods/OnlyMethodText"),
        in_buf: "{\"X\":\"hello\"}",
        in_val: &struct { export x: &OnlyMethodText `json:"X"` } {},
        want: addr(struct { export x: &OnlyMethodText `json:"X"` } { x: &OnlyMethodText { all_methods: AllMethods { method: "UnmarshalText", value: "hello" as [byte] } } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Methods/Text/Null"),
        in_buf: "{\"X\":null}",
        in_val: addr(struct { export x: UnmarshalTextFunc `json:"X"` } { x: function(b: [byte]) -> Error {
            return err_must_not_call
        } as UnmarshalTextFunc }),
        want: addr(struct { export x: UnmarshalTextFunc `json:"X"` } { x: nil }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Methods/IP"),
        in_buf: "\"192.168.0.100\"",
        in_val: &net::IP::zero(),
        want: addr(net::i_pv4(192, 168, 0, 100)),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Methods/Anonymous"),
        in_buf: "{\"X\":\"hello\"}",
        in_val: &struct { export x: Anon_arshal_test_2 `json:"X"` } {},
        want: addr(struct { export x: Anon_arshal_test_2 `json:"X"` } { x: Anon_arshal_test_2 { all_methods: AllMethods { method: "UnmarshalJSONFrom", value: "\"hello\"" as [byte] } } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Methods/Addressable"),
        in_buf: "{\"V\":\"hello\",\"M\":{\"K\":\"hello\"},\"I\":\"hello\"}",
        in_val: addr(struct { export v: AllMethods `json:"V"`, export m: {string: AllMethods} `json:"M"`, export i: any `json:"I"` } { i: AllMethods {} }),
        want: addr(struct { export v: AllMethods `json:"V"`, export m: {string: AllMethods} `json:"M"`, export i: any `json:"I"` } { v: AllMethods { method: "UnmarshalJSONFrom", value: "\"hello\"" as [byte] }, m: { "K": AllMethods { method: "UnmarshalJSONFrom", value: "\"hello\"" as [byte] } }, i: AllMethods { method: "UnmarshalJSONFrom", value: "\"hello\"" as [byte] } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Methods/MapKey/JSONv2"),
        in_buf: "{\"k1\":\"v1b\",\"k2\":\"v2\"}",
        in_val: addr(({StructMethodJSONv2: string}) { StructMethodJSONv2 { value: "k1" }: "v1a", StructMethodJSONv2 { value: "k3" }: "v3" }),
        want: addr(({StructMethodJSONv2: string}) {
            StructMethodJSONv2 { value: "k1" }: "v1b",
            StructMethodJSONv2 { value: "k2" }: "v2",
            StructMethodJSONv2 { value: "k3" }: "v3",
        }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Methods/MapKey/JSONv1"),
        in_buf: "{\"k1\":\"v1b\",\"k2\":\"v2\"}",
        in_val: addr(({StructMethodJSONv1: string}) { StructMethodJSONv1 { value: "k1" }: "v1a", StructMethodJSONv1 { value: "k3" }: "v3" }),
        want: addr(({StructMethodJSONv1: string}) {
            StructMethodJSONv1 { value: "k1" }: "v1b",
            StructMethodJSONv1 { value: "k2" }: "v2",
            StructMethodJSONv1 { value: "k3" }: "v3",
        }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Methods/MapKey/Text"),
        in_buf: "{\"k1\":\"v1b\",\"k2\":\"v2\"}",
        in_val: addr(({StructMethodText: string}) { StructMethodText { value: "k1" }: "v1a", StructMethodText { value: "k3" }: "v3" }),
        want: addr(({StructMethodText: string}) {
            StructMethodText { value: "k1" }: "v1b",
            StructMethodText { value: "k2" }: "v2",
            StructMethodText { value: "k3" }: "v3",
        }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Methods/JSONv2/ErrUnsupported"),
        in_buf: "{\"fizz\":123}",
        in_val: addr(UnsupportedMethodJSONv2::new()),
        want: addr(UnsupportedMethodJSONv2 { "called": 1, "fizz": 123 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Methods/Invalid/JSONv2/Error"),
        in_buf: "{}",
        in_val: addr(function(_: &jsontext::Decoder) -> Error {
            return err_some_error
        } as UnmarshalJSONv2Func),
        want_err: eu(err_some_error).with_type(0, t<UnmarshalJSONv2Func>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Methods/Invalid/JSONv2/TooFew"),
        in_buf: "{}",
        in_val: addr(function(_: &jsontext::Decoder) -> Error {
            return nil
        } as UnmarshalJSONv2Func),
        want_err: eu(err_non_singular_value).with_type(0, t<UnmarshalJSONv2Func>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Methods/Invalid/JSONv2/TooMany"),
        in_buf: "{}{}",
        in_val: addr(function(mutable dec: &jsontext::Decoder) -> Error {
            dec.read_value()
            dec.read_value()
            return nil
        } as UnmarshalJSONv2Func),
        want_err: eu(err_non_singular_value).with_pos("{}", "").with_type(0, t<UnmarshalJSONv2Func>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Methods/Invalid/JSONv2/ErrUnsupported"),
        in_buf: "{}",
        in_val: addr(function(_: &jsontext::Decoder) -> Error {
            return errors::err_unsupported
        } as UnmarshalJSONv2Func),
        want_err: eu(nil).with_type(0, t<UnmarshalJSONv2Func>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Methods/Invalid/JSONv1/Error"),
        in_buf: "{}",
        in_val: addr(function(_: [byte]) -> Error {
            return err_some_error
        } as UnmarshalJSONv1Func),
        want_err: eu(err_some_error).with_type('{', t<UnmarshalJSONv1Func>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Methods/Invalid/JSONv1/ErrUnsupported"),
        in_buf: "{}",
        in_val: addr(function(_: [byte]) -> Error {
            return errors::err_unsupported
        } as UnmarshalJSONv1Func),
        want_err: eu(wrap_err_unsupported(errors::err_unsupported, "UnmarshalJSON method")).with_type('{', t<UnmarshalJSONv1Func>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Methods/Invalid/Text/Error"),
        in_buf: "\"value\"",
        in_val: addr(function(_: [byte]) -> Error {
            return err_some_error
        } as UnmarshalTextFunc),
        want_err: eu(err_some_error).with_type('"', t<UnmarshalTextFunc>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Methods/Invalid/Text/Syntax"),
        in_buf: "{}",
        in_val: addr(function(_: [byte]) -> Error {
            panic("should not be called")
        } as UnmarshalTextFunc),
        want_err: eu(err_non_string_value).with_type('{', t<UnmarshalTextFunc>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Methods/Invalid/Text/ErrUnsupported"),
        in_buf: "\"value\"",
        in_val: addr(function(_: [byte]) -> Error {
            return errors::err_unsupported
        } as UnmarshalTextFunc),
        want_err: eu(wrap_err_unsupported(errors::err_unsupported, "UnmarshalText method")).with_type('"', t<UnmarshalTextFunc>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/String/V1"),
        opts: [with_unmarshalers(unmarshal_func(function(b: [byte], mutable v: &string) -> Error {
            if b as string != "\"\"" {
                return fmt::errorf("got %s, want %s", b, "\"\"")
            }
            *v = "called"
            return nil
        }))],
        in_buf: "\"\"",
        in_val: addr(""),
        want: addr("called"),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/String/Empty"),
        opts: [with_unmarshalers(nil)],
        in_buf: "\"hello\"",
        in_val: addr(""),
        want: addr("hello"),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/NamedString/V1/NoMatch"),
        opts: [with_unmarshalers(unmarshal_func(function(b: [byte], v: &NamedString_inner) -> Error {
            panic("should not be called")
        }))],
        in_buf: "\"\"",
        in_val: addr(""),
        want: addr(""),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/NamedString/V1/Match"),
        opts: [with_unmarshalers(unmarshal_func(function(b: [byte], mutable v: &NamedString_inner) -> Error {
            if b as string != "\"\"" {
                return fmt::errorf("got %s, want %s", b, "\"\"")
            }
            *v = "called"
            return nil
        }))],
        in_buf: "\"\"",
        in_val: addr("" as NamedString_inner),
        want: addr("called" as NamedString_inner),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/String/V2"),
        opts: [with_unmarshalers(unmarshal_from_func(function(mutable dec: &jsontext::Decoder, mutable v: &string) -> Error {
            {
                let (b, err) = dec.read_value()
                when {
                    err != nil => {
                        return err
                    }
                    (b as string) != "\"\"" => {
                        return fmt::errorf("got %s, want %s", b, "\"\"")
                    }
                }
            }
            *v = "called"
            return nil
        }))],
        in_buf: "\"\"",
        in_val: addr(""),
        want: addr("called"),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/NamedString/V2/NoMatch"),
        opts: [with_unmarshalers(unmarshal_from_func(function(dec: &jsontext::Decoder, v: &NamedString_inner) -> Error {
            panic("should not be called")
        }))],
        in_buf: "\"\"",
        in_val: addr(""),
        want: addr(""),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/NamedString/V2/Match"),
        opts: [with_unmarshalers(unmarshal_from_func(function(mutable dec: &jsontext::Decoder, mutable v: &NamedString_inner) -> Error {
            {
                let (t_1, err) = dec.read_token()
                when {
                    err != nil => {
                        return err
                    }
                    t_1.string() != "" => {
                        return fmt::errorf("got %q, want %q", t_1, "")
                    }
                }
            }
            *v = "called"
            return nil
        }))],
        in_buf: "\"\"",
        in_val: addr("" as NamedString_inner),
        want: addr("called" as NamedString_inner),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/String/Empty1/NoMatch"),
        opts: [with_unmarshalers(&Unmarshalers {})],
        in_buf: "\"\"",
        in_val: addr(""),
        want: addr(""),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/String/Empty2/NoMatch"),
        opts: [with_unmarshalers(join_unmarshalers())],
        in_buf: "\"\"",
        in_val: addr(""),
        want: addr(""),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/String/V1/DirectError"),
        opts: [with_unmarshalers(unmarshal_func(function(_: [byte], _: &string) -> Error {
            return err_some_error
        }))],
        in_buf: "\"\"",
        in_val: addr(""),
        want: addr(""),
        want_err: eu(err_some_error).with_type('"', reflect::pointer_to(string_type)),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/String/V1/SkipError"),
        opts: [with_unmarshalers(unmarshal_func(function(_: [byte], _: &string) -> Error {
            return errors::err_unsupported
        }))],
        in_buf: "\"\"",
        in_val: addr(""),
        want: addr(""),
        want_err: eu(wrap_err_unsupported(errors::err_unsupported, "unmarshal function of type func([]byte, T) error")).with_type('"', reflect::pointer_to(string_type)),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/String/V2/DirectError"),
        opts: [with_unmarshalers(unmarshal_from_func(function(dec: &jsontext::Decoder, v: &string) -> Error {
            return err_some_error
        }))],
        in_buf: "\"\"",
        in_val: addr(""),
        want: addr(""),
        want_err: eu(err_some_error).with_type(0, reflect::pointer_to(string_type)),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/String/V2/TooFew"),
        opts: [with_unmarshalers(unmarshal_from_func(function(dec: &jsontext::Decoder, v: &string) -> Error {
            return nil
        }))],
        in_buf: "\"\"",
        in_val: addr(""),
        want: addr(""),
        want_err: eu(err_non_singular_value).with_type(0, reflect::pointer_to(string_type)),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/String/V2/TooMany"),
        opts: [with_unmarshalers(unmarshal_from_func(function(mutable dec: &jsontext::Decoder, v: &string) -> Error {
            {
                let (_, err) = dec.read_value()
                if err != nil {
                    return err
                }
            }
            {
                let (_, err) = dec.read_value()
                if err != nil {
                    return err
                }
            }
            return nil
        }))],
        in_buf: "{\"X\":[\"\",\"\"]}",
        in_val: addr(struct { export x: [string] `json:"X"` } {}),
        want: addr(struct { export x: [string] `json:"X"` } { x: [""] }),
        want_err: eu(err_non_singular_value).with_pos("{\"X\":[\"\",", "/X").with_type(0, reflect::pointer_to(string_type)),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/String/V2/Skipped"),
        opts: [with_unmarshalers(unmarshal_from_func(function(dec: &jsontext::Decoder, v: &string) -> Error {
            return errors::err_unsupported
        }))],
        in_buf: "\"\"",
        in_val: addr(""),
        want: addr(""),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/String/V2/ProcessBeforeSkip"),
        opts: [with_unmarshalers(unmarshal_from_func(function(mutable dec: &jsontext::Decoder, v: &string) -> Error {
            {
                let (_, err) = dec.read_value()
                if err != nil {
                    return err
                }
            }
            return errors::err_unsupported
        }))],
        in_buf: "\"\"",
        in_val: addr(""),
        want: addr(""),
        want_err: eu(err_unsupported_mutation).with_type(0, reflect::pointer_to(string_type)),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/String/V2/WrappedUnsupported"),
        opts: [with_unmarshalers(unmarshal_from_func(function(dec: &jsontext::Decoder, v: &string) -> Error {
            return fmt::errorf("wrap: %w", errors::err_unsupported)
        }))],
        in_buf: "\"\"",
        in_val: addr(""),
        want: addr(""),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/Map/Key/NoCaseString/V1"),
        opts: [with_unmarshalers(unmarshal_func(function(b: [byte], mutable v: &NocaseString) -> Error {
            if b as string != "\"hello\"" {
                return fmt::errorf("got %s, want %s", b, "\"hello\"")
            }
            *v = "called"
            return nil
        }))],
        in_buf: "{\"hello\":\"world\"}",
        in_val: addr(({NocaseString: string})::new()),
        want: addr(({NocaseString: string}) { "called": "world" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/Map/Key/TextMarshaler/V1"),
        opts: [with_unmarshalers(unmarshal_func(function(b: [byte], v: encoding::TextMarshaler) -> Error {
            if b as string != "\"hello\"" {
                return fmt::errorf("got %s, want %s", b, "\"hello\"")
            }
            *assert_as<&NocaseString>(v) = "called"
            return nil
        }))],
        in_buf: "{\"hello\":\"world\"}",
        in_val: addr(({NocaseString: string})::new()),
        want: addr(({NocaseString: string}) { "called": "world" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/Map/Key/NoCaseString/V2"),
        opts: [with_unmarshalers(unmarshal_from_func(function(mutable dec: &jsontext::Decoder, mutable v: &NocaseString) -> Error {
            {
                let (t_1, err) = dec.read_token()
                when {
                    err != nil => {
                        return err
                    }
                    t_1.string() != "hello" => {
                        return fmt::errorf("got %q, want %q", t_1, "hello")
                    }
                }
            }
            *v = "called"
            return nil
        }))],
        in_buf: "{\"hello\":\"world\"}",
        in_val: addr(({NocaseString: string})::new()),
        want: addr(({NocaseString: string}) { "called": "world" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/Map/Key/TextMarshaler/V2"),
        opts: [with_unmarshalers(unmarshal_from_func(function(mutable dec: &jsontext::Decoder, v: encoding::TextMarshaler) -> Error {
            {
                let (b, err) = dec.read_value()
                when {
                    err != nil => {
                        return err
                    }
                    (b as string) != "\"hello\"" => {
                        return fmt::errorf("got %s, want %s", b, "\"hello\"")
                    }
                }
            }
            *assert_as<&NocaseString>(v) = "called"
            return nil
        }))],
        in_buf: "{\"hello\":\"world\"}",
        in_val: addr(({NocaseString: string})::new()),
        want: addr(({NocaseString: string}) { "called": "world" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/Map/Key/String/V1/DuplicateName"),
        opts: [with_unmarshalers(unmarshal_from_func(function(mutable dec: &jsontext::Decoder, mutable v: &string) -> Error {
            {
                let (_, err) = dec.read_value()
                if err != nil {
                    return err
                }
            }
            let xd = export_item.decoder(dec)
            *v = fmt::sprintf("%d-%d", xd.state.tokens.stack.length(), xd.state.tokens.last.length())
            return nil
        }))],
        in_buf: "{\"name\":\"value\",\"name\":\"value\"}",
        in_val: addr(({string: string})::new()),
        want: addr(({string: string}) { "1-1": "1-2" }),
        want_err: new_duplicate_name_error("", "\"name\"" as [byte], len64("{\"name\":\"value\",")),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/Map/Value/NoCaseString/V1"),
        opts: [with_unmarshalers(unmarshal_func(function(b: [byte], mutable v: &NocaseString) -> Error {
            if b as string != "\"world\"" {
                return fmt::errorf("got %s, want %s", b, "\"world\"")
            }
            *v = "called"
            return nil
        }))],
        in_buf: "{\"hello\":\"world\"}",
        in_val: addr(({string: NocaseString})::new()),
        want: addr(({string: NocaseString}) { "hello": "called" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/Map/Value/TextMarshaler/V1"),
        opts: [with_unmarshalers(unmarshal_func(function(b: [byte], v: encoding::TextMarshaler) -> Error {
            if b as string != "\"world\"" {
                return fmt::errorf("got %s, want %s", b, "\"world\"")
            }
            *assert_as<&NocaseString>(v) = "called"
            return nil
        }))],
        in_buf: "{\"hello\":\"world\"}",
        in_val: addr(({string: NocaseString})::new()),
        want: addr(({string: NocaseString}) { "hello": "called" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/Map/Value/NoCaseString/V2"),
        opts: [with_unmarshalers(unmarshal_from_func(function(mutable dec: &jsontext::Decoder, mutable v: &NocaseString) -> Error {
            {
                let (t_1, err) = dec.read_token()
                when {
                    err != nil => {
                        return err
                    }
                    t_1.string() != "world" => {
                        return fmt::errorf("got %q, want %q", t_1, "world")
                    }
                }
            }
            *v = "called"
            return nil
        }))],
        in_buf: "{\"hello\":\"world\"}",
        in_val: addr(({string: NocaseString})::new()),
        want: addr(({string: NocaseString}) { "hello": "called" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/Map/Value/TextMarshaler/V2"),
        opts: [with_unmarshalers(unmarshal_from_func(function(mutable dec: &jsontext::Decoder, v: encoding::TextMarshaler) -> Error {
            {
                let (b, err) = dec.read_value()
                when {
                    err != nil => {
                        return err
                    }
                    (b as string) != "\"world\"" => {
                        return fmt::errorf("got %s, want %s", b, "\"world\"")
                    }
                }
            }
            *assert_as<&NocaseString>(v) = "called"
            return nil
        }))],
        in_buf: "{\"hello\":\"world\"}",
        in_val: addr(({string: NocaseString})::new()),
        want: addr(({string: NocaseString}) { "hello": "called" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Funtions/Struct/Fields"),
        opts: [with_unmarshalers(join_unmarshalers(unmarshal_func(function(b: [byte], mutable v: &boolean) -> Error {
            if b as string != "\"called1\"" {
                return fmt::errorf("got %s, want %s", b, "\"called1\"")
            }
            *v = true
            return nil
        }), unmarshal_func(function(b: [byte], mutable v: &string) -> Error {
            if b as string != "\"called2\"" {
                return fmt::errorf("got %s, want %s", b, "\"called2\"")
            }
            *v = "called2"
            return nil
        }), unmarshal_from_func(function(mutable dec: &jsontext::Decoder, mutable v: &[byte]) -> Error {
            {
                let (t_1, err) = dec.read_token()
                when {
                    err != nil => {
                        return err
                    }
                    t_1.string() != "called3" => {
                        return fmt::errorf("got %q, want %q", t_1, "called3")
                    }
                }
            }
            *v = "called3" as [byte]
            return nil
        }), unmarshal_from_func(function(mutable dec: &jsontext::Decoder, mutable v: &int64) -> Error {
            {
                let (b, err) = dec.read_value()
                when {
                    err != nil => {
                        return err
                    }
                    (b as string) != "\"called4\"" => {
                        return fmt::errorf("got %s, want %s", b, "\"called4\"")
                    }
                }
            }
            *v = 123
            return nil
        })))],
        in_buf: "{\"Bool\":\"called1\",\"String\":\"called2\",\"Bytes\":\"called3\",\"Int\":\"called4\",\"Uint\":456,\"Float\":789}",
        in_val: addr(StructScalars {}),
        want: addr(StructScalars { bool: true, string: "called2", bytes: "called3" as [byte], int: 123, uint: 456, float: 789 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/Struct/Embedded"),
        opts: [with_unmarshalers(join_unmarshalers(unmarshal_func(function(_: [byte], _: &StructEmbeddedL1) -> Error {
            panic("should not be called")
        }), unmarshal_from_func(function(dec: &jsontext::Decoder, v: &StructEmbed2) -> Error {
            panic("should not be called")
        })))],
        in_buf: "{\"E\":\"E3\",\"F\":\"F3\",\"G\":\"G3\",\"A\":\"A1\",\"B\":\"B1\",\"D\":\"D2\"}",
        in_val: &StructEmbedded {},
        want: addr(StructEmbedded { x: StructEmbeddedL1 { x: &StructEmbeddedL2 { a: "A1", b: "B1" }, StructEmbed1: StructEmbed1 { d: "D2" } }, StructEmbed2: &StructEmbed2 { e: "E3", f: "F3", g: "G3" } }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/Slice/Elem"),
        opts: [with_unmarshalers(unmarshal_func(function(b: [byte], mutable v: &string) -> Error {
            *v = strings::trim(strings::to_upper(b as string), "\"")
            return nil
        }))],
        in_buf: "[\"hello\",\"World\"]",
        in_val: addr(([string])::with_length(0)),
        want: addr(([string]) { "HELLO", "WORLD" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/Array/Elem"),
        opts: [with_unmarshalers(unmarshal_func(function(b: [byte], mutable v: &string) -> Error {
            *v = strings::trim(strings::to_upper(b as string), "\"")
            return nil
        }))],
        in_buf: "[\"hello\",\"World\"]",
        in_val: addr(([string; 2])::zero()),
        want: addr(([string; 2]) { "HELLO", "WORLD" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/Pointer/Nil"),
        opts: [with_unmarshalers(unmarshal_from_func(function(mutable dec: &jsontext::Decoder, mutable v: &string) -> Error {
            let (t_1, err) = dec.read_token()
            *v = strings::to_upper(t_1.string())
            return err
        }))],
        in_buf: "{\"X\":\"hello\"}",
        in_val: addr(struct { export x: &string `json:"X"` } { x: nil }),
        want: addr(struct { export x: &string `json:"X"` } { x: addr("HELLO") }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/Pointer/NonNil"),
        opts: [with_unmarshalers(unmarshal_from_func(function(mutable dec: &jsontext::Decoder, mutable v: &string) -> Error {
            let (t_1, err) = dec.read_token()
            *v = strings::to_upper(t_1.string())
            return err
        }))],
        in_buf: "{\"X\":\"hello\"}",
        in_val: addr(struct { export x: &string `json:"X"` } { x: addr("") }),
        want: addr(struct { export x: &string `json:"X"` } { x: addr("HELLO") }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/Interface/Nil"),
        opts: [with_unmarshalers(unmarshal_from_func(function(dec: &jsontext::Decoder, v: fmt::Stringer) -> Error {
            panic("should not be called")
        }))],
        in_buf: "{\"X\":\"hello\"}",
        in_val: addr(struct { export x: fmt::Stringer `json:"X"` } { x: nil }),
        want: addr(struct { export x: fmt::Stringer `json:"X"` } { x: nil }),
        want_err: eu(internal::err_nil_interface).with_pos("{\"X\":", "/X").with_type(0, t<fmt::Stringer>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/Interface/NetIP"),
        opts: [with_unmarshalers(unmarshal_from_func(function(dec: &jsontext::Decoder, mutable v: &fmt::Stringer) -> Error {
            *v = net::IP::with_length(0)
            return errors::err_unsupported
        }))],
        in_buf: "{\"X\":\"1.1.1.1\"}",
        in_val: addr(struct { export x: fmt::Stringer `json:"X"` } { x: nil }),
        want: addr(struct { export x: fmt::Stringer `json:"X"` } { x: net::i_pv4(1, 1, 1, 1) }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/Interface/NewPointerNetIP"),
        opts: [with_unmarshalers(unmarshal_from_func(function(dec: &jsontext::Decoder, mutable v: &fmt::Stringer) -> Error {
            *v = &net::IP::zero()
            return errors::err_unsupported
        }))],
        in_buf: "{\"X\":\"1.1.1.1\"}",
        in_val: addr(struct { export x: fmt::Stringer `json:"X"` } { x: nil }),
        want: addr(struct { export x: fmt::Stringer `json:"X"` } { x: addr(net::i_pv4(1, 1, 1, 1)) }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/Interface/NilPointerNetIP"),
        opts: [with_unmarshalers(unmarshal_from_func(function(dec: &jsontext::Decoder, mutable v: &fmt::Stringer) -> Error {
            *v = nil as &net::IP
            return errors::err_unsupported
        }))],
        in_buf: "{\"X\":\"1.1.1.1\"}",
        in_val: addr(struct { export x: fmt::Stringer `json:"X"` } { x: nil }),
        want: addr(struct { export x: fmt::Stringer `json:"X"` } { x: addr(net::i_pv4(1, 1, 1, 1)) }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/Interface/NilPointerNetIP/Override"),
        opts: [with_unmarshalers(join_unmarshalers(unmarshal_from_func(function(dec: &jsontext::Decoder, mutable v: &fmt::Stringer) -> Error {
            *v = nil as &net::IP
            return errors::err_unsupported
        }), unmarshal_func(function(mutable b: [byte], mutable v: &net::IP) -> Error {
            b = bytes::replace_all(b, "1" as [byte], "8" as [byte])
            return v.unmarshal_text(bytes::trim(b, "\""))
        })))],
        in_buf: "{\"X\":\"1.1.1.1\"}",
        in_val: addr(struct { export x: fmt::Stringer `json:"X"` } { x: nil }),
        want: addr(struct { export x: fmt::Stringer `json:"X"` } { x: addr(net::i_pv4(8, 8, 8, 8)) }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/Interface/Any"),
        opts: [with_unmarshalers(function() -> &Unmarshalers {
            struct P {
                export d: integer `json:"D"`,
                export n: int64 `json:"N"`,
            }
            struct PV {
                export p: P `json:"P"`,
                export v: any `json:"V"`,
            }
            let mutable last_checks: [() -> Error] = nil
            let check_last = function() -> Error {
                for fn in last_checks {
                    {
                        let err = fn()
                        if err != nil {
                            return err
                        }
                    }
                }
                return errors::err_unsupported
            }
            let make_value_checker = function(name: string, mutable want: [PV]) -> (&jsontext::Decoder, any) -> Error {
                let check_next = function(d: &jsontext::Decoder, v: any) -> Error {
                    let xd = export_item.decoder(d)
                    let p = P { d: xd.state.tokens.stack.length(), n: xd.state.tokens.last.length() }
                    let rv = reflect::value_of(v)
                    let pv = PV { p: p, v: v }
                    when {
                        want.length() == 0 => {
                            return fmt::errorf("%s: %v: got more values than expected", name, p)
                        }
                        not rv.is_valid() or rv.kind() != reflect::POINTER or rv.is_nil() => {
                            return fmt::errorf("%s: %v: got %#v, want non-nil pointer type", name, p, v)
                        }
                        not reflect::deep_equal(pv, want[0]) => {
                            return fmt::errorf("%s:\n\tgot  %#v\n\twant %#v", name, pv, want[0])
                        }
                        _ => {
                            want = want[1..]
                            return errors::err_unsupported
                        }
                    }
                }
                last_checks = last_checks.appending(function() -> Error {
                    if want.length() > 0 {
                        return fmt::errorf("%s: did not get enough values, want %d more", name, want.length())
                    }
                    return nil
                })
                return check_next
            }
            let make_position_checker = function(name: string, mutable want: [P]) -> (&jsontext::Decoder, any) -> Error {
                let check_next = function(d: &jsontext::Decoder, v: any) -> Error {
                    let xd = export_item.decoder(d)
                    let p = P { d: xd.state.tokens.stack.length(), n: xd.state.tokens.last.length() }
                    when {
                        want.length() == 0 => {
                            return fmt::errorf("%s: %v: got more values than wanted", name, p)
                        }
                        p != want[0] => {
                            return fmt::errorf("%s: got %v, want %v", name, p, want[0])
                        }
                        _ => {
                            want = want[1..]
                            return errors::err_unsupported
                        }
                    }
                }
                last_checks = last_checks.appending(function() -> Error {
                    if want.length() > 0 {
                        return fmt::errorf("%s: did not get enough values, want %d more", name, want.length())
                    }
                    return nil
                })
                return check_next
            }
            let want_any: [PV] = [
                PV { p: P { d: 1, n: 0 }, v: addr(nil as any) },
                PV { p: P { d: 1, n: 1 }, v: addr(ValueStringer {} as any) },
                PV { p: P { d: 1, n: 1 }, v: addr(ValueStringer {}) },
                PV { p: P { d: 1, n: 2 }, v: addr(nil as &ValueStringer as any) },
                PV { p: P { d: 1, n: 2 }, v: addr(nil as &ValueStringer) },
                PV { p: P { d: 1, n: 2 }, v: addr(ValueStringer {}) },
                PV { p: P { d: 1, n: 3 }, v: addr(addr(ValueStringer {}) as any) },
                PV { p: P { d: 1, n: 3 }, v: addr(addr(ValueStringer {})) },
                PV { p: P { d: 1, n: 3 }, v: addr(ValueStringer {}) },
                PV { p: P { d: 1, n: 4 }, v: addr(nil as &&ValueStringer as any) },
                PV { p: P { d: 1, n: 4 }, v: addr(nil as &&ValueStringer) },
                PV { p: P { d: 1, n: 4 }, v: addr(nil as &ValueStringer) },
                PV { p: P { d: 1, n: 4 }, v: addr(ValueStringer {}) },
                PV { p: P { d: 1, n: 5 }, v: addr(addr(nil as &ValueStringer) as any) },
                PV { p: P { d: 1, n: 5 }, v: addr(addr(nil as &ValueStringer)) },
                PV { p: P { d: 1, n: 5 }, v: addr(nil as &ValueStringer) },
                PV { p: P { d: 1, n: 5 }, v: addr(ValueStringer {}) },
                PV { p: P { d: 1, n: 6 }, v: addr(addr(addr(ValueStringer {})) as any) },
                PV { p: P { d: 1, n: 6 }, v: addr(addr(addr(ValueStringer {}))) },
                PV { p: P { d: 1, n: 6 }, v: addr(addr(ValueStringer {})) },
                PV { p: P { d: 1, n: 6 }, v: addr(ValueStringer {}) },
                PV { p: P { d: 1, n: 7 }, v: addr(PointerStringer {} as any) },
                PV { p: P { d: 1, n: 7 }, v: addr(PointerStringer {}) },
                PV { p: P { d: 1, n: 8 }, v: addr(nil as &PointerStringer as any) },
                PV { p: P { d: 1, n: 8 }, v: addr(nil as &PointerStringer) },
                PV { p: P { d: 1, n: 8 }, v: addr(PointerStringer {}) },
                PV { p: P { d: 1, n: 9 }, v: addr(addr(PointerStringer {}) as any) },
                PV { p: P { d: 1, n: 9 }, v: addr(addr(PointerStringer {})) },
                PV { p: P { d: 1, n: 9 }, v: addr(PointerStringer {}) },
                PV { p: P { d: 1, n: 10 }, v: addr(nil as &&PointerStringer as any) },
                PV { p: P { d: 1, n: 10 }, v: addr(nil as &&PointerStringer) },
                PV { p: P { d: 1, n: 10 }, v: addr(nil as &PointerStringer) },
                PV { p: P { d: 1, n: 10 }, v: addr(PointerStringer {}) },
                PV { p: P { d: 1, n: 11 }, v: addr(addr(nil as &PointerStringer) as any) },
                PV { p: P { d: 1, n: 11 }, v: addr(addr(nil as &PointerStringer)) },
                PV { p: P { d: 1, n: 11 }, v: addr(nil as &PointerStringer) },
                PV { p: P { d: 1, n: 11 }, v: addr(PointerStringer {}) },
                PV { p: P { d: 1, n: 12 }, v: addr(addr(addr(PointerStringer {})) as any) },
                PV { p: P { d: 1, n: 12 }, v: addr(addr(addr(PointerStringer {}))) },
                PV { p: P { d: 1, n: 12 }, v: addr(addr(PointerStringer {})) },
                PV { p: P { d: 1, n: 12 }, v: addr(PointerStringer {}) },
                PV { p: P { d: 1, n: 13 }, v: addr("LAST" as any) },
                PV { p: P { d: 1, n: 13 }, v: addr("LAST") }
            ]
            let check_any = make_value_checker("any", want_any)
            let any_unmarshaler = unmarshal_from_func(function(dec: &jsontext::Decoder, v: any) -> Error {
                return check_any(dec, v)
            })
            let mutable want_pointer_any: [PV] = nil
            for v in want_any {
                {
                    let (_, ok) = try_as<&any>(v.v)
                    if ok {
                        want_pointer_any = want_pointer_any.appending(v)
                    }
                }
            }
            let check_pointer_any = make_value_checker("*any", want_pointer_any)
            let pointer_any_unmarshaler = unmarshal_from_func(function(dec: &jsontext::Decoder, v: &any) -> Error {
                return check_pointer_any(dec, v)
            })
            let check_named_any = make_value_checker("namedAny", want_any)
            let named_any_unmarshaler = unmarshal_from_func(function(dec: &jsontext::Decoder, v: NamedAny) -> Error {
                return check_named_any(dec, v)
            })
            let check_pointer_named_any = make_value_checker("*namedAny", nil)
            let pointer_named_any_unmarshaler = unmarshal_from_func(function(dec: &jsontext::Decoder, v: &NamedAny) -> Error {
                return check_pointer_named_any(dec, v)
            })
            alias Stringer = fmt::Stringer
            let mutable want_stringer: [PV] = nil
            for v in want_any {
                {
                    let (_, ok) = try_as<Stringer>(v.v)
                    if ok {
                        want_stringer = want_stringer.appending(v)
                    }
                }
            }
            let check_stringer = make_value_checker("stringer", want_stringer)
            let stringer_unmarshaler = unmarshal_from_func(function(dec: &jsontext::Decoder, v: Stringer) -> Error {
                return check_stringer(dec, v)
            })
            let check_pointer_stringer = make_value_checker("*stringer", nil)
            let pointer_stringer_unmarshaler = unmarshal_from_func(function(dec: &jsontext::Decoder, v: &Stringer) -> Error {
                return check_pointer_stringer(dec, v)
            })
            let want_value_stringer: [P] = [
                P { d: 1, n: 1 }, P { d: 1, n: 2 }, P { d: 1, n: 3 }, P { d: 1, n: 4 }, P { d: 1, n: 5 },
                P { d: 1, n: 6 }
            ]
            let check_pointer_value_stringer = make_position_checker("*valueStringer", want_value_stringer)
            let pointer_value_stringer_unmarshaler = unmarshal_from_func(function(dec: &jsontext::Decoder, v: &ValueStringer) -> Error {
                return check_pointer_value_stringer(dec, v)
            })
            let want_pointer_stringer: [P] = [
                P { d: 1, n: 7 }, P { d: 1, n: 8 }, P { d: 1, n: 9 }, P { d: 1, n: 10 }, P { d: 1, n: 11 },
                P { d: 1, n: 12 }
            ]
            let check_pointer_pointer_stringer = make_position_checker("*pointerStringer", want_pointer_stringer)
            let pointer_pointer_stringer_unmarshaler = unmarshal_from_func(function(dec: &jsontext::Decoder, v: &PointerStringer) -> Error {
                return check_pointer_pointer_stringer(dec, v)
            })
            let last_unmarshaler = unmarshal_from_func(function(dec: &jsontext::Decoder, v: &string) -> Error {
                return check_last()
            })
            return join_unmarshalers(unmarshal_from_func(function(mutable dec: &jsontext::Decoder, mutable v: &[any; 14]) -> Error {
                {
                    let (_, err) = dec.read_token()
                    if err != nil {
                        return err
                    }
                }
                for i in 0..<(*v).length() {
                    {
                        let err = unmarshal_decode(dec, &(*v)[i])
                        if err != nil {
                            return err
                        }
                    }
                }
                {
                    let (_, err) = dec.read_token()
                    if err != nil {
                        return err
                    }
                }
                return nil
            }), any_unmarshaler, pointer_any_unmarshaler, named_any_unmarshaler, pointer_named_any_unmarshaler, stringer_unmarshaler, pointer_stringer_unmarshaler, pointer_value_stringer_unmarshaler, pointer_pointer_stringer_unmarshaler, last_unmarshaler)
        }())],
        in_buf: "[null,{},{},{},{},{},{},{},{},{},{},{},{},\"LAST\"]",
        in_val: addr(([any; 14]) { nil, ValueStringer {}, nil as &ValueStringer, addr(ValueStringer {}), nil as &&ValueStringer, addr(nil as &ValueStringer), addr(addr(ValueStringer {})), PointerStringer {}, nil as &PointerStringer, addr(PointerStringer {}), nil as &&PointerStringer, addr(nil as &PointerStringer), addr(addr(PointerStringer {})), "LAST" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/Precedence/V1First"),
        opts: [with_unmarshalers(join_unmarshalers(unmarshal_func(function(b: [byte], mutable v: &string) -> Error {
            if b as string != "\"called\"" {
                return fmt::errorf("got %s, want %s", b, "\"called\"")
            }
            *v = "called"
            return nil
        }), unmarshal_from_func(function(dec: &jsontext::Decoder, v: &string) -> Error {
            panic("should not be called")
        })))],
        in_buf: "\"called\"",
        in_val: addr(""),
        want: addr("called"),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/Precedence/V2First"),
        opts: [with_unmarshalers(join_unmarshalers(unmarshal_from_func(function(mutable dec: &jsontext::Decoder, mutable v: &string) -> Error {
            {
                let (t_1, err) = dec.read_token()
                when {
                    err != nil => {
                        return err
                    }
                    t_1.string() != "called" => {
                        return fmt::errorf("got %q, want %q", t_1, "called")
                    }
                }
            }
            *v = "called"
            return nil
        }), unmarshal_func(function(_: [byte], _: &string) -> Error {
            panic("should not be called")
        })))],
        in_buf: "\"called\"",
        in_val: addr(""),
        want: addr("called"),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/Precedence/V2Skipped"),
        opts: [with_unmarshalers(join_unmarshalers(unmarshal_from_func(function(dec: &jsontext::Decoder, v: &string) -> Error {
            return errors::err_unsupported
        }), unmarshal_func(function(b: [byte], mutable v: &string) -> Error {
            if b as string != "\"called\"" {
                return fmt::errorf("got %s, want %s", b, "\"called\"")
            }
            *v = "called"
            return nil
        })))],
        in_buf: "\"called\"",
        in_val: addr(""),
        want: addr("called"),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/Precedence/NestedFirst"),
        opts: [with_unmarshalers(join_unmarshalers(join_unmarshalers(unmarshal_func(function(b: [byte], mutable v: &string) -> Error {
            if b as string != "\"called\"" {
                return fmt::errorf("got %s, want %s", b, "\"called\"")
            }
            *v = "called"
            return nil
        })), unmarshal_func(function(_: [byte], _: &string) -> Error {
            panic("should not be called")
        })))],
        in_buf: "\"called\"",
        in_val: addr(""),
        want: addr("called"),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Functions/Precedence/NestedLast"),
        opts: [with_unmarshalers(join_unmarshalers(unmarshal_func(function(b: [byte], mutable v: &string) -> Error {
            if b as string != "\"called\"" {
                return fmt::errorf("got %s, want %s", b, "\"called\"")
            }
            *v = "called"
            return nil
        }), join_unmarshalers(unmarshal_func(function(_: [byte], _: &string) -> Error {
            panic("should not be called")
        }))))],
        in_buf: "\"called\"",
        in_val: addr(""),
        want: addr("called"),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Duration/Null"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"D1\":null,\"D2\":null}",
        in_val: addr(struct { export d1: time::Duration `json:"D1,format:units"`, export d2: time::Duration `json:"D2,format:nano"` } { d1: 1, d2: 1 }),
        want: addr(struct { export d1: time::Duration `json:"D1,format:units"`, export d2: time::Duration `json:"D2,format:nano"` } { d1: 0, d2: 0 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Duration/Zero"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"D1\":\"0s\",\"D2\":0}",
        in_val: addr(struct { export d1: time::Duration `json:"D1,format:units"`, export d2: time::Duration `json:"D2,format:nano"` } { d1: 1, d2: 1 }),
        want: addr(struct { export d1: time::Duration `json:"D1,format:units"`, export d2: time::Duration `json:"D2,format:nano"` } { d1: 0, d2: 0 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Duration/Positive"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"D1\":\"34293h33m9.123456789s\",\"D2\":123456789123456789}",
        in_val: &struct { export d1: time::Duration `json:"D1,format:units"`, export d2: time::Duration `json:"D2,format:nano"` } {},
        want: addr(struct { export d1: time::Duration `json:"D1,format:units"`, export d2: time::Duration `json:"D2,format:nano"` } { d1: 123456789123456789, d2: 123456789123456789 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Duration/Negative"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"D1\":\"-34293h33m9.123456789s\",\"D2\":-123456789123456789}",
        in_val: &struct { export d1: time::Duration `json:"D1,format:units"`, export d2: time::Duration `json:"D2,format:nano"` } {},
        want: addr(struct { export d1: time::Duration `json:"D1,format:units"`, export d2: time::Duration `json:"D2,format:nano"` } { d1: -123456789123456789, d2: -123456789123456789 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Duration/Nanos/String"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"D\":\"12345\"}",
        in_val: addr(struct { export d: time::Duration `json:"D,string,format:nano"` } { d: 1 }),
        want: addr(struct { export d: time::Duration `json:"D,string,format:nano"` } { d: 12345 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Duration/Nanos/String/Invalid"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"D\":\"+12345\"}",
        in_val: addr(struct { export d: time::Duration `json:"D,string,format:nano"` } { d: 1 }),
        want: addr(struct { export d: time::Duration `json:"D,string,format:nano"` } { d: 1 }),
        want_err: eu(fmt::errorf("invalid duration \"+12345\": %w", strconv::err_syntax)).with_pos("{\"D\":", "/D").with_type('"', time_duration_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Duration/Nanos/Mismatch"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"D\":\"34293h33m9.123456789s\"}",
        in_val: addr(struct { export d: time::Duration `json:"D,format:nano"` } { d: 1 }),
        want: addr(struct { export d: time::Duration `json:"D,format:nano"` } { d: 1 }),
        want_err: eu(nil).with_pos("{\"D\":", "/D").with_type('"', time_duration_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Duration/Nanos"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"D\":1.324}",
        in_val: addr(struct { export d: time::Duration `json:"D,format:nano"` } { d: -1 }),
        want: addr(struct { export d: time::Duration `json:"D,format:nano"` } { d: 1 }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Duration/String/Mismatch"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"D\":-123456789123456789}",
        in_val: addr(struct { export d: time::Duration `json:"D,format:units"` } { d: 1 }),
        want: addr(struct { export d: time::Duration `json:"D,format:units"` } { d: 1 }),
        want_err: eu(nil).with_pos("{\"D\":", "/D").with_type('0', time_duration_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Duration/String/Invalid"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"D\":\"5minkutes\"}",
        in_val: addr(struct { export d: time::Duration `json:"D,format:units"` } { d: 1 }),
        want: addr(struct { export d: time::Duration `json:"D,format:units"` } { d: 1 }),
        want_err: eu(function() -> Error {
            let (_, err) = time::parse_duration("5minkutes")
            return err
        }()).with_pos("{\"D\":", "/D").with_type('"', time_duration_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Duration/Syntax/Invalid"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"D\":x}",
        in_val: addr(struct { export d: time::Duration `json:"D,format:units"` } { d: 1 }),
        want: addr(struct { export d: time::Duration `json:"D,format:units"` } { d: 1 }),
        want_err: new_invalid_character_error("x", "at start of value", len64("{\"D\":"), "/D"),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Duration/Format"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\n\t\t\t\"D1\": \"12h34m56.078090012s\",\n\t\t\t\"D2\": \"12h34m56.078090012s\",\n\t\t\t\"D3\": 45296.078090012,\n\t\t\t\"D4\": \"45296.078090012\",\n\t\t\t\"D5\": 45296078.090012,\n\t\t\t\"D6\": \"45296078.090012\",\n\t\t\t\"D7\": 45296078090.012,\n\t\t\t\"D8\": \"45296078090.012\",\n\t\t\t\"D9\": 45296078090012,\n\t\t\t\"D10\": \"45296078090012\",\n\t\t\t\"D11\": \"PT12H34M56.078090012S\"\n        }",
        in_val: &StructDurationFormat {},
        want: addr(StructDurationFormat {
            d1: 12 * time::HOUR + 34 * time::MINUTE + 56 * time::SECOND + 78 * time::MILLISECOND + 90 * time::MICROSECOND + 12 * time::NANOSECOND,
            d2: 12 * time::HOUR + 34 * time::MINUTE + 56 * time::SECOND + 78 * time::MILLISECOND + 90 * time::MICROSECOND + 12 * time::NANOSECOND,
            d3: 12 * time::HOUR + 34 * time::MINUTE + 56 * time::SECOND + 78 * time::MILLISECOND + 90 * time::MICROSECOND + 12 * time::NANOSECOND,
            d4: 12 * time::HOUR + 34 * time::MINUTE + 56 * time::SECOND + 78 * time::MILLISECOND + 90 * time::MICROSECOND + 12 * time::NANOSECOND,
            d5: 12 * time::HOUR + 34 * time::MINUTE + 56 * time::SECOND + 78 * time::MILLISECOND + 90 * time::MICROSECOND + 12 * time::NANOSECOND,
            d6: 12 * time::HOUR + 34 * time::MINUTE + 56 * time::SECOND + 78 * time::MILLISECOND + 90 * time::MICROSECOND + 12 * time::NANOSECOND,
            d7: 12 * time::HOUR + 34 * time::MINUTE + 56 * time::SECOND + 78 * time::MILLISECOND + 90 * time::MICROSECOND + 12 * time::NANOSECOND,
            d8: 12 * time::HOUR + 34 * time::MINUTE + 56 * time::SECOND + 78 * time::MILLISECOND + 90 * time::MICROSECOND + 12 * time::NANOSECOND,
            d9: 12 * time::HOUR + 34 * time::MINUTE + 56 * time::SECOND + 78 * time::MILLISECOND + 90 * time::MICROSECOND + 12 * time::NANOSECOND,
            d10: 12 * time::HOUR + 34 * time::MINUTE + 56 * time::SECOND + 78 * time::MILLISECOND + 90 * time::MICROSECOND + 12 * time::NANOSECOND,
            d11: 12 * time::HOUR + 34 * time::MINUTE + 56 * time::SECOND + 78 * time::MILLISECOND + 90 * time::MICROSECOND + 12 * time::NANOSECOND,
        }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Duration/Format/Invalid"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"D\":\"0s\"}",
        in_val: addr(struct { export d: time::Duration `json:"D,format:invalid"` } { d: 1 }),
        want: addr(struct { export d: time::Duration `json:"D,format:invalid"` } { d: 1 }),
        want_err: eu(err_invalid_format_flag).with_pos("{\"D\":", "/D").with_type(0, time_duration_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Duration/MapKey/Legacy"),
        opts: [jsonflags::FORMAT_DURATION_AS_NANO | 1],
        in_buf: "{\"1000000000\":\"\"}",
        in_val: &({time::Duration: string})::zero(),
        want: addr(({time::Duration: string}) { time::SECOND: "" }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Time/Zero"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"T1\":\"0001-01-01T00:00:00Z\",\"T2\":\"01 Jan 01 00:00 UTC\",\"T3\":\"0001-01-01\",\"T4\":\"0001-01-01T00:00:00Z\",\"T5\":\"0001-01-01T00:00:00Z\"}",
        in_val: &struct { export t1: time::Time `json:"T1"`, export t2: time::Time `json:"T2,format:RFC822"`, export t3: time::Time `json:"T3,format:'2006-01-02'"`, export t4: time::Time `json:"T4,omitzero"`, export t5: time::Time `json:"T5,omitempty"` } {},
        want: addr(struct { export t1: time::Time `json:"T1"`, export t2: time::Time `json:"T2,format:RFC822"`, export t3: time::Time `json:"T3,format:'2006-01-02'"`, export t4: time::Time `json:"T4,omitzero"`, export t5: time::Time `json:"T5,omitempty"` } {
            t1: must_parse_time(time::RFC3339_NANO, "0001-01-01T00:00:00Z"),
            t2: must_parse_time(time::RFC822, "01 Jan 01 00:00 UTC"),
            t3: must_parse_time("2006-01-02", "0001-01-01"),
            t4: must_parse_time(time::RFC3339_NANO, "0001-01-01T00:00:00Z"),
            t5: must_parse_time(time::RFC3339_NANO, "0001-01-01T00:00:00Z"),
        }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Time/Format"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\n\t\t\t\"T1\": \"1234-01-02T03:04:05.000000006Z\",\n\t\t\t\"T2\": \"Mon Jan  2 03:04:05 1234\",\n\t\t\t\"T3\": \"Mon Jan  2 03:04:05 UTC 1234\",\n\t\t\t\"T4\": \"Mon Jan 02 03:04:05 +0000 1234\",\n\t\t\t\"T5\": \"02 Jan 34 03:04 UTC\",\n\t\t\t\"T6\": \"02 Jan 34 03:04 +0000\",\n\t\t\t\"T7\": \"Monday, 02-Jan-34 03:04:05 UTC\",\n\t\t\t\"T8\": \"Mon, 02 Jan 1234 03:04:05 UTC\",\n\t\t\t\"T9\": \"Mon, 02 Jan 1234 03:04:05 +0000\",\n\t\t\t\"T10\": \"1234-01-02T03:04:05Z\",\n\t\t\t\"T11\": \"1234-01-02T03:04:05.000000006Z\",\n\t\t\t\"T12\": \"3:04AM\",\n\t\t\t\"T13\": \"Jan  2 03:04:05\",\n\t\t\t\"T14\": \"Jan  2 03:04:05.000\",\n\t\t\t\"T15\": \"Jan  2 03:04:05.000000\",\n\t\t\t\"T16\": \"Jan  2 03:04:05.000000006\",\n\t\t\t\"T17\": \"1234-01-02 03:04:05\",\n\t\t\t\"T18\": \"1234-01-02\",\n\t\t\t\"T19\": \"03:04:05\",\n\t\t\t\"T20\": \"1234-01-02\",\n\t\t\t\"T21\": \"\\\"weird\\\"1234\",\n\t\t\t\"T22\": -23225777754.999999994,\n\t\t\t\"T23\": \"-23225777754.999999994\",\n\t\t\t\"T24\": -23225777754999.999994,\n\t\t\t\"T25\": \"-23225777754999.999994\",\n\t\t\t\"T26\": -23225777754999999.994,\n\t\t\t\"T27\": \"-23225777754999999.994\",\n\t\t\t\"T28\": -23225777754999999994,\n\t\t\t\"T29\": \"-23225777754999999994\"\n\t\t}",
        in_val: &StructTimeFormat {},
        want: addr(StructTimeFormat {
            t1: must_parse_time(time::RFC3339_NANO, "1234-01-02T03:04:05.000000006Z"),
            t2: must_parse_time(time::ANSIC, "Mon Jan  2 03:04:05 1234"),
            t3: must_parse_time(time::UNIX_DATE, "Mon Jan  2 03:04:05 UTC 1234"),
            t4: must_parse_time(time::RUBY_DATE, "Mon Jan 02 03:04:05 +0000 1234"),
            t5: must_parse_time(time::RFC822, "02 Jan 34 03:04 UTC"),
            t6: must_parse_time(time::RFC822_Z, "02 Jan 34 03:04 +0000"),
            t7: must_parse_time(time::RFC850, "Monday, 02-Jan-34 03:04:05 UTC"),
            t8: must_parse_time(time::RFC1123, "Mon, 02 Jan 1234 03:04:05 UTC"),
            t9: must_parse_time(time::RFC1123_Z, "Mon, 02 Jan 1234 03:04:05 +0000"),
            t10: must_parse_time(time::RFC3339, "1234-01-02T03:04:05Z"),
            t11: must_parse_time(time::RFC3339_NANO, "1234-01-02T03:04:05.000000006Z"),
            t12: must_parse_time(time::KITCHEN, "3:04AM"),
            t13: must_parse_time(time::STAMP, "Jan  2 03:04:05"),
            t14: must_parse_time(time::STAMP_MILLI, "Jan  2 03:04:05.000"),
            t15: must_parse_time(time::STAMP_MICRO, "Jan  2 03:04:05.000000"),
            t16: must_parse_time(time::STAMP_NANO, "Jan  2 03:04:05.000000006"),
            t17: must_parse_time(time::DATE_TIME, "1234-01-02 03:04:05"),
            t18: must_parse_time(time::DATE_ONLY, "1234-01-02"),
            t19: must_parse_time(time::TIME_ONLY, "03:04:05"),
            t20: must_parse_time("2006-01-02", "1234-01-02"),
            t21: must_parse_time("\\\"weird\\\"2006", "\\\"weird\\\"1234"),
            t22: time::unix(-23225777755, 6).utc(),
            t23: time::unix(-23225777755, 6).utc(),
            t24: time::unix(-23225777755, 6).utc(),
            t25: time::unix(-23225777755, 6).utc(),
            t26: time::unix(-23225777755, 6).utc(),
            t27: time::unix(-23225777755, 6).utc(),
            t28: time::unix(-23225777755, 6).utc(),
            t29: time::unix(-23225777755, 6).utc(),
        }),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Time/Format/String/Invalid"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"T\":\"2023-01-01T00:00:00Z\"}",
        in_val: &StructTimeFormatStringInvalid {},
        want: &StructTimeFormatStringInvalid {},
        want_err: eu(err_invalid_string_tag).with_pos("{\"T\":", "/T").with_type(0, time_time_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Time/Format/UnixString/InvalidNumber"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\n\t\t\t\"T23\": -23225777754.999999994,\n\t\t\t\"T25\": -23225777754999.999994,\n\t\t\t\"T27\": -23225777754999999.994,\n\t\t\t\"T29\": -23225777754999999994\n\t\t}",
        in_val: &StructTimeFormat {},
        want: &StructTimeFormat {},
        want_err: eu(nil).with_pos("{" + "\n\t\t\t" + "\"T23\": ", "/T23").with_type('0', time_time_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Time/Format/UnixString/InvalidString"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\n\t\t\t\"T22\": \"-23225777754.999999994\",\n\t\t\t\"T24\": \"-23225777754999.999994\",\n\t\t\t\"T26\": \"-23225777754999999.994\",\n\t\t\t\"T28\": \"-23225777754999999994\"\n\t\t}",
        in_val: &StructTimeFormat {},
        want: &StructTimeFormat {},
        want_err: eu(nil).with_pos("{" + "\n\t\t\t" + "\"T22\": ", "/T22").with_type('"', time_time_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Time/Format/Null"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"T1\":null,\"T2\":null,\"T3\":null,\"T4\":null,\"T5\":null,\"T6\":null,\"T7\":null,\"T8\":null,\"T9\":null,\"T10\":null,\"T11\":null,\"T12\":null,\"T13\":null,\"T14\":null,\"T15\":null,\"T16\":null,\"T17\":null,\"T18\":null,\"T19\":null,\"T20\":null,\"T21\":null,\"T22\":null,\"T23\":null,\"T24\":null,\"T25\":null,\"T26\":null,\"T27\":null,\"T28\":null,\"T29\":null}",
        in_val: addr(StructTimeFormat {
            t1: must_parse_time(time::RFC3339_NANO, "1234-01-02T03:04:05.000000006Z"),
            t2: must_parse_time(time::ANSIC, "Mon Jan  2 03:04:05 1234"),
            t3: must_parse_time(time::UNIX_DATE, "Mon Jan  2 03:04:05 UTC 1234"),
            t4: must_parse_time(time::RUBY_DATE, "Mon Jan 02 03:04:05 +0000 1234"),
            t5: must_parse_time(time::RFC822, "02 Jan 34 03:04 UTC"),
            t6: must_parse_time(time::RFC822_Z, "02 Jan 34 03:04 +0000"),
            t7: must_parse_time(time::RFC850, "Monday, 02-Jan-34 03:04:05 UTC"),
            t8: must_parse_time(time::RFC1123, "Mon, 02 Jan 1234 03:04:05 UTC"),
            t9: must_parse_time(time::RFC1123_Z, "Mon, 02 Jan 1234 03:04:05 +0000"),
            t10: must_parse_time(time::RFC3339, "1234-01-02T03:04:05Z"),
            t11: must_parse_time(time::RFC3339_NANO, "1234-01-02T03:04:05.000000006Z"),
            t12: must_parse_time(time::KITCHEN, "3:04AM"),
            t13: must_parse_time(time::STAMP, "Jan  2 03:04:05"),
            t14: must_parse_time(time::STAMP_MILLI, "Jan  2 03:04:05.000"),
            t15: must_parse_time(time::STAMP_MICRO, "Jan  2 03:04:05.000000"),
            t16: must_parse_time(time::STAMP_NANO, "Jan  2 03:04:05.000000006"),
            t17: must_parse_time(time::DATE_TIME, "1234-01-02 03:04:05"),
            t18: must_parse_time(time::DATE_ONLY, "1234-01-02"),
            t19: must_parse_time(time::TIME_ONLY, "03:04:05"),
            t20: must_parse_time("2006-01-02", "1234-01-02"),
            t21: must_parse_time("\\\"weird\\\"2006", "\\\"weird\\\"1234"),
            t22: time::unix(-23225777755, 6).utc(),
            t23: time::unix(-23225777755, 6).utc(),
            t24: time::unix(-23225777755, 6).utc(),
            t25: time::unix(-23225777755, 6).utc(),
            t26: time::unix(-23225777755, 6).utc(),
            t27: time::unix(-23225777755, 6).utc(),
            t28: time::unix(-23225777755, 6).utc(),
            t29: time::unix(-23225777755, 6).utc(),
        }),
        want: &StructTimeFormat {},
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Time/RFC3339/Mismatch"),
        in_buf: "{\"T\":1234}",
        in_val: &struct { export t: time::Time `json:"T"` } {},
        want_err: eu(nil).with_pos("{\"T\":", "/T").with_type('0', time_time_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Time/RFC3339/ParseError"),
        in_buf: "{\"T\":\"2021-09-29T12:44:52\"}",
        in_val: &struct { export t: time::Time `json:"T"` } {},
        want_err: eu(function() -> Error {
            let (_, err) = time::parse(time::RFC3339, "2021-09-29T12:44:52")
            return err
        }()).with_pos("{\"T\":", "/T").with_type('"', time_time_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Time/Format/Invalid"),
        opts: [jsonopts::experimental_support_format_tag(true)],
        in_buf: "{\"T\":\"\"}",
        in_val: &struct { export t: time::Time `json:"T,format:UndefinedConstant"` } {},
        want_err: eu(errors::new("invalid format flag \"UndefinedConstant\"")).with_pos("{\"T\":", "/T").with_type(0, time_time_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Time/Format/SingleDigitHour"),
        in_buf: "{\"T\":\"2000-01-01T1:12:34Z\"}",
        in_val: &struct { export t: time::Time `json:"T"` } {},
        want_err: eu(new_parse_time_error(time::RFC3339, "2000-01-01T1:12:34Z", "15", "1", "")).with_pos("{\"T\":", "/T").with_type('"', time_time_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Time/Format/SubsecondComma"),
        in_buf: "{\"T\":\"2000-01-01T00:00:00,000Z\"}",
        in_val: &struct { export t: time::Time `json:"T"` } {},
        want_err: eu(new_parse_time_error(time::RFC3339, "2000-01-01T00:00:00,000Z", ".", ",", "")).with_pos("{\"T\":", "/T").with_type('"', time_time_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Time/Format/TimezoneHourOverflow"),
        in_buf: "{\"T\":\"2000-01-01T00:00:00+24:00\"}",
        in_val: &struct { export t: time::Time `json:"T"` } {},
        want_err: eu(new_parse_time_error(time::RFC3339, "2000-01-01T00:00:00+24:00", "Z07:00", "+24:00", ": timezone hour out of range")).with_pos("{\"T\":", "/T").with_type('"', time_time_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Time/Format/TimezoneMinuteOverflow"),
        in_buf: "{\"T\":\"2000-01-01T00:00:00+00:60\"}",
        in_val: &struct { export t: time::Time `json:"T"` } {},
        want_err: eu(new_parse_time_error(time::RFC3339, "2000-01-01T00:00:00+00:60", "Z07:00", "+00:60", ": timezone minute out of range")).with_pos("{\"T\":", "/T").with_type('"', time_time_type),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Time/Syntax/Invalid"),
        in_buf: "{\"T\":x}",
        in_val: &struct { export t: time::Time `json:"T"` } {},
        want_err: new_invalid_character_error("x", "at start of value", len64("{\"T\":"), "/T"),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Time/IgnoreInvalidFormat"),
        opts: [invalid_format_option],
        in_buf: "\"2000-01-01T00:00:00Z\"",
        in_val: addr(time::Time {}),
        want: addr(time::date(2000, 1, 1, 0, 0, 0, 0, time::utc)),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Errors/New/Object/NoDuplicateNames"),
        in_buf: "{\"a\":1e999,\"b\":1e998}",
        in_val: &any::zero(),
        want_err: eu(strconv::err_range).with_val("1e999").with_pos("{\"a\":", "/a").with_type('0', t<float>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Errors/Legacy/Object/NoDuplicateNames"),
        opts: [jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "{\"a\":1e999,\"b\":1e998}",
        in_val: &any::zero(),
        want_err: internal::transform_unmarshal_error(&any::zero(), eu(strconv::err_range).with_val("1e999").with_pos("{\"a\":1e999", "/a").with_type('0', t<float>())),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Errors/New/Object/AllowDuplicateNames"),
        opts: [jsonflags::ALLOW_DUPLICATE_NAMES | 1],
        in_buf: "{\"a\":1e999,\"b\":1e998}",
        in_val: &any::zero(),
        want_err: eu(strconv::err_range).with_val("1e999").with_pos("{\"a\":", "/a").with_type('0', t<float>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Errors/Legacy/Object/AllowDuplicateNames"),
        opts: [jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1, jsonflags::ALLOW_DUPLICATE_NAMES | 1],
        in_buf: "{\"a\":1e999,\"b\":1e998}",
        in_val: &any::zero(),
        want_err: internal::transform_unmarshal_error(&any::zero(), eu(strconv::err_range).with_val("1e999").with_pos("{\"a\":1e999", "/a").with_type('0', t<float>())),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Errors/New/Array/Overflow"),
        in_buf: "[\"a\",1,\"b\"]",
        in_val: &([string; 2])::zero(),
        want_err: eu(nil).with_pos("[\"a\",", "/1").with_type('0', t<string>()),
    }, struct { name: jsontest::CaseName, opts: [Options], in_buf: string, in_val: any, want: any, want_err: Error, skip: boolean } {
        name: jsontest::name("Errors/Legacy/Array/Overflow"),
        opts: [jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | 1],
        in_buf: "[\"a\",1,\"b\"]",
        in_val: &([string; 2])::zero(),
        want_err: internal::transform_unmarshal_error(&([string; 2])::zero(), eu(err_array_overflow).with_pos("[\"a\",1,\"b\"]", "").with_type('[', t<[string; 2]>())),
    }]
    for tt in tests {
        if tt.skip {
            continue
        }
        t_1.run(tt.name.name, function(mutable t_1: &testing::T) {
            let got = tt.in_val
            let got_err = unmarshal(tt.in_buf as [byte], got, tt.opts...)
            if not reflect::deep_equal(got, tt.want) and tt.want != nil {
                t_1.errorf("%s: Unmarshal output mismatch:\ngot  %v\nwant %v", tt.name.where, got, tt.want)
            }
            if not reflect::deep_equal(got_err, tt.want_err) {
                t_1.errorf("%s: Unmarshal error mismatch:\ngot  %v\nwant %v", tt.name.where, got_err, tt.want_err)
            }
        })
    }
}

export function test_marshal_invalid_namespace(mutable t: &testing::T) {
    let tests: [struct { name: jsontest::CaseName, val: any }] = [struct { name: jsontest::CaseName, val: any } { name: jsontest::name("Map"), val: ({string: string}) { "X": "\xde\xad\xbe\xef" } }, struct { name: jsontest::CaseName, val: any } { name: jsontest::name("Struct"), val: struct { export x: string `json:"X"` } { x: "\xde\xad\xbe\xef" } }, struct { name: jsontest::CaseName, val: any } { name: jsontest::name("MapBadKey"), val: ({string: integer}) { "\xde\xad\xbe\xef": 0 } }]
    for tt in tests {
        t.run(tt.name.name, function(mutable t: &testing::T) {
            let mutable enc = jsontext::new_encoder(&bytes::Buffer {})
            {
                let err = marshal_encode(enc, tt.val)
                if err == nil {
                    t.fatalf("%s: MarshalEncode error is nil, want non-nil", tt.name.where)
                }
            }
            for tok in (([jsontext::Token]) { jsontext::null, jsontext::string_val(""), jsontext::int_val(0), jsontext::begin_object, jsontext::end_object, jsontext::begin_array, jsontext::end_array }) {
                {
                    let err = enc.write_token(tok)
                    if err == nil {
                        t.fatalf("%s: WriteToken error is nil, want non-nil", tt.name.where)
                    }
                }
            }
            for val in (([string]) { "null", "\"\"", "0", "{}", "[]" }) {
                {
                    let err = enc.write_value(val as [byte])
                    if err == nil {
                        t.fatalf("%s: WriteToken error is nil, want non-nil", tt.name.where)
                    }
                }
            }
        })
    }
}

// test_marshal_encode_invalid_namespace_at_name verifies that MarshalEncode at an
// object-name position with an invalidated namespace surfaces the underlying
// namespace error rather than wrapping nil.
export function test_marshal_encode_invalid_namespace_at_name(mutable t: &testing::T) {
    let enc = jsontext::new_encoder(&bytes::Buffer {})
    {
        let err = marshal_encode(enc, ({string: integer}) { "\xde\xad\xbe\xef": 0 })
        if err == nil {
            t.fatal("MarshalEncode error is nil, want non-nil")
        }
    }
    let mutable serr: &jsontext::SyntacticError = nil
    {
        let err = marshal_encode(enc, 0)
        if not errors::as(err, &serr) or serr.err == nil {
            t.fatalf("MarshalEncode error = %v, want *jsontext.SyntacticError wrapping a non-nil error", err)
        }
    }
}

export function test_unmarshal_invalid_namespace(mutable t: &testing::T) {
    let tests: [struct { name: jsontest::CaseName, val: any }] = [struct { name: jsontest::CaseName, val: any } { name: jsontest::name("Map"), val: addr(({string: integer})::new()) }, struct { name: jsontest::CaseName, val: any } { name: jsontest::name("Struct"), val: addr(struct { export x: integer `json:"X"` } {}) }]
    for tt in tests {
        t.run(tt.name.name, function(mutable t: &testing::T) {
            let mutable dec = jsontext::new_decoder(strings::new_reader("{\"X\":\"\"}"))
            {
                let err = unmarshal_decode(dec, tt.val)
                if err == nil {
                    t.fatalf("%s: UnmarshalDecode error is nil, want non-nil", tt.name.where)
                }
            }
            {
                let (_, err) = dec.read_token()
                if err == nil {
                    t.fatalf("%s: ReadToken error is nil, want non-nil", tt.name.where)
                }
            }
            {
                let (_, err) = dec.read_value()
                if err == nil {
                    t.fatalf("%s: ReadValue error is nil, want non-nil", tt.name.where)
                }
            }
        })
    }
}

export function test_unmarshal_reuse(mutable t: &testing::T) {
    t.run("Bytes", function(mutable t: &testing::T) {
        let mutable in = ([byte])::with_length(3)
        let want = &in[0]
        {
            let err = unmarshal("\"AQID\"" as [byte], &in)
            if err != nil {
                t.fatalf("Unmarshal error: %v", err)
            }
        }
        let got = &in[0]
        if got != want {
            t.errorf("input buffer was not reused")
        }
    })
    t.run("Slices", function(mutable t: &testing::T) {
        let mutable in = ([integer])::with_length(3)
        let want = &in[0]
        {
            let err = unmarshal("[0,1,2]" as [byte], &in)
            if err != nil {
                t.fatalf("Unmarshal error: %v", err)
            }
        }
        let got = &in[0]
        if got != want {
            t.errorf("input slice was not reused")
        }
    })
    t.run("Maps", function(mutable t: &testing::T) {
        let mutable in = ({string: string})::new()
        let want = reflect::value_of(in).pointer()
        {
            let err = unmarshal("{\"key\":\"value\"}" as [byte], &in)
            if err != nil {
                t.fatalf("Unmarshal error: %v", err)
            }
        }
        let got = reflect::value_of(in).pointer()
        if got != want {
            t.errorf("input map was not reused")
        }
    })
    t.run("Pointers", function(mutable t: &testing::T) {
        let mutable in = addr(addr(addr("hello")))
        let want = **in
        {
            let err = unmarshal("\"goodbye\"" as [byte], &in)
            if err != nil {
                t.fatalf("Unmarshal error: %v", err)
            }
        }
        let got = **in
        if got != want {
            t.errorf("input pointer was not reused")
        }
    })
}

struct UnmarshalerEOF {}

export function (UnmarshalerEOF).unmarshal_json_from(dec: &jsontext::Decoder) -> Error {
    return io::eof
}

// test_unmarshal_eof verifies that io.EOF is only ever returned by
// UnmarshalDecode for a top-level value.
export function test_unmarshal_eof(mutable t: &testing::T) {
    let opts = with_unmarshalers(unmarshal_from_func(function(dec: &jsontext::Decoder, _: &struct {}) -> Error {
        return io::eof
    }))
    for in in (([string]) { "", "[", "[null", "[null]" }) {
        for new_out in (([() -> any]) { function() -> any {
            return &UnmarshalerEOF {}
        }, function() -> any {
            return &([UnmarshalerEOF])::zero()
        }, function() -> any {
            return &struct {}
        }, function() -> any {
            return &([struct {}])::zero()
        } }) {
            let want_err = io::err_unexpected_eof
            {
                let got_err = unmarshal(in as [byte], new_out(), opts)
                if not errors::is(got_err, want_err) {
                    t.errorf("Unmarshal = %v, want %v", got_err, want_err)
                }
            }
            {
                let got_err = unmarshal_read(strings::new_reader(in), new_out(), opts)
                if not errors::is(got_err, want_err) {
                    t.errorf("Unmarshal = %v, want %v", got_err, want_err)
                }
            }
            {
                let got_err = unmarshal_decode(jsontext::new_decoder(strings::new_reader(in)), new_out(), opts)
                when {
                    in != "" and not errors::is(got_err, want_err) => {
                        t.errorf("Unmarshal = %v, want %v", got_err, want_err)
                    }
                    in == "" and got_err != io::eof => {
                        t.errorf("Unmarshal = %v, want %v", got_err, io::eof)
                    }
                }
            }
        }
    }
}

export type ReaderFunc = ([byte]) -> (integer, Error)

export function (f: ReaderFunc).read(b: [byte]) -> (integer, Error) {
    return f(b)
}

export type WriterFunc = ([byte]) -> (integer, Error)

export function (f: WriterFunc).write(b: [byte]) -> (integer, Error) {
    return f(b)
}

export function test_coder_buffer_growth(mutable t: &testing::T) {
    let check_growth = function(ns: [integer]) {
        t.helper()
        let mutable sum_bytes: float = 0.0
        let mutable sum_rates: float = 0.0
        let mutable num_grows: float = 0.0
        let mutable prev = ns[0]
        {
            let mutable i = 1
            while i < ns.length() - 1 {
                let n = ns[i]
                if n != prev {
                    sum_rates += (n as float) / (prev as float)
                    num_grows += 1
                    prev = n
                }
                if n > 1 << 20 {
                    t.fatalf("single Read/Write too large: %d", n)
                }
                sum_bytes += n as float
                i += 1
            }
        }
        {
            let mean = sum_bytes / (ns.length() as float)
            if mean < 1 << 10 {
                t.fatalf("average Read/Write too small: %0.1f", mean)
            }
        }
        {
            let mean = sum_rates / num_grows
            when {
                mean < 1.25 => {
                    t.fatalf("average growth rate too slow: %0.3f", mean)
                }
                mean > 2.00 => {
                    t.fatalf("average growth rate too fast: %0.3f", mean)
                }
            }
        }
    }
    let mutable bb = Anon_arshal_test_3 { buffer: &bytes::Buffer {} }
    let mutable write_sizes: [integer] = nil
    {
        let err = marshal_write(function(b: [byte]) -> (integer, Error) {
            let (n, err) = bb.buffer.write(b)
            write_sizes = write_sizes.appending(n)
            return (n, err)
        } as WriterFunc, ([struct {}])::with_length(1e6))
        if err != nil {
            t.fatalf("MarshalWrite error: %v", err)
        }
    }
    check_growth(write_sizes)
    let mutable read_sizes: [integer] = nil
    {
        let err = unmarshal_read(function(b: [byte]) -> (integer, Error) {
            let (n, err) = bb.buffer.read(b)
            read_sizes = read_sizes.appending(n)
            return (n, err)
        } as ReaderFunc, &([struct {}])::zero())
        if err != nil {
            t.fatalf("UnmarshalRead error: %v", err)
        }
    }
    check_growth(read_sizes)
}

export function test_uint_set(mutable t: &testing::T) {
    type Operation = any
    struct Has {
        in: uint,
        want: boolean,
    }
    struct Insert {
        in: uint,
        want: boolean,
    }
    let ops: [Operation] = [
        Has { in: 0, want: false }, Has { in: 63, want: false }, Has { in: 64, want: false },
        Has { in: 1234, want: false }, Insert { in: 3, want: true }, Has { in: 2, want: false },
        Has { in: 3, want: true }, Has { in: 4, want: false }, Has { in: 63, want: false },
        Insert { in: 3, want: false }, Insert { in: 63, want: true }, Has { in: 63, want: true },
        Insert { in: 64, want: true }, Insert { in: 64, want: false }, Has { in: 64, want: true },
        Insert { in: 3264, want: true }, Has { in: 3264, want: true },
        Insert { in: 3, want: false }, Has { in: 3, want: true }
    ]
    let mutable us = UintSet {}
    for (i, op) in ops {
        {
            let op = op
            when op is {
                Has as op => {
                    {
                        let got = us.has(op.in)
                        if got != op.want {
                            t.fatalf("%d: uintSet.has(%v) = %v, want %v", i, op.in, got, op.want)
                        }
                    }
                }
                Insert as op => {
                    {
                        let got = us.insert(op.in)
                        if got != op.want {
                            t.fatalf("%d: uintSet.insert(%v) = %v, want %v", i, op.in, got, op.want)
                        }
                    }
                }
                _ => {
                    panic(fmt::sprintf("unknown operation: %T", op))
                }
            }
        }
    }
}

export function test_unmarshal_decode_options(mutable t: &testing::T) {
    let mutable called_funcs: integer = 0
    let mutable called_options: Options = nil
    let in = strings::new_reader(strings::repeat("\"\xde\xad\xbe\xef\"\n", 5))
    let mutable dec = jsontext::new_decoder(in, jsontext::allow_invalid_utf8(true), with_unmarshalers(unmarshal_from_func(function(mutable dec: &jsontext::Decoder, _: any) -> Error {
        let opts = dec.options()
        {
            let (v, _) = get_option(opts, jsontext::allow_invalid_utf8)
            if not v {
                t.errorf("nested Options.AllowInvalidUTF8 = false, want true")
            }
        }
        called_funcs += 1
        called_options = opts
        return errors::err_unsupported
    })))
    {
        let err = unmarshal_decode(dec, &string::zero())
        if err != nil {
            t.fatalf("UnmarshalDecode: %v", err)
        }
    }
    if called_funcs != 1 {
        t.fatalf("calledFuncs = %d, want 1", called_funcs)
    }
    {
        let err = unmarshal_decode(dec, &string::zero(), called_options)
        if err != nil {
            t.fatalf("UnmarshalDecode: %v", err)
        }
    }
    if called_funcs != 2 {
        t.fatalf("calledFuncs = %d, want 2", called_funcs)
    }
    {
        let err = unmarshal_decode(dec, &string::zero(), jsontext::allow_invalid_utf8(false), with_unmarshalers(nil))
        if not errors::is(err, jsonwire::err_invalid_utf8) {
            t.fatalf("UnmarshalDecode = %v, want %v", err, jsonwire::err_invalid_utf8)
        }
    }
    {
        let err = unmarshal_decode(dec, &string::zero(), with_unmarshalers(nil))
        if err != nil {
            t.fatalf("UnmarshalDecode: %v", err)
        }
    }
    if called_funcs != 2 {
        t.fatalf("calledFuncs = %d, want 2", called_funcs)
    }
    {
        let err = unmarshal_decode(dec, &string::zero())
        if err != nil {
            t.fatalf("UnmarshalDecode: %v", err)
        }
    }
    if called_funcs != 3 {
        t.fatalf("calledFuncs = %d, want 3", called_funcs)
    }
    {
        let err = unmarshal_decode(dec, &string::zero(), join_options(with_unmarshalers(unmarshal_from_func(function(_: &jsontext::Decoder, _: any) -> Error {
            let opts = dec.options()
            {
                let (v, _) = get_option(opts, jsontext::allow_invalid_utf8)
                if not v {
                    t.errorf("nested Options.AllowInvalidUTF8 = false, want true")
                }
            }
            called_funcs = math::MAX_INT
            return errors::err_unsupported
        }))))
        if err != nil {
            t.fatalf("UnmarshalDecode: %v", err)
        }
    }
    if called_funcs != math::MAX_INT {
        t.fatalf("calledFuncs = %d, want %d", called_funcs, math::MAX_INT)
    }
    let opts = dec.options()
    dec.reset(in, jsontext::allow_invalid_utf8(false), opts)
    {
        let (v, _) = get_option(dec.options(), jsontext::allow_invalid_utf8)
        if v == false {
            t.errorf("Options.AllowInvalidUTF8 = false, want true")
        }
    }
    {
        let mutable dec2 = jsontext::new_decoder(strings::new_reader("{\"name\":{\"dupe\":\"value\",\"dupe\":\"value\"}}"))
        {
            let (tok, err) = dec2.read_token()
            if tok.kind() != '{' or err != nil {
                t.fatalf("ReadToken = (%v, %v), want ('{', nil)", tok.kind(), err)
            }
        }
        let mutable name: string = ""
        {
            let err = unmarshal_decode(dec2, &name, jsontext::allow_duplicate_names(true))
            if not errors::is(err, err_changing_duplicate_names) {
                t.errorf("UnmarshalDecode(name) = %v, want %v", err, err_changing_duplicate_names)
            }
        }
        {
            let err = unmarshal_decode(dec2, &name, jsontext::allow_invalid_utf8(true))
            if not errors::is(err, err_changing_invalid_utf8) {
                t.errorf("UnmarshalDecode(name) = %v, want %v", err, err_changing_invalid_utf8)
            }
        }
        {
            let err = unmarshal_decode(dec2, &name, jsontext::allow_duplicate_names(false))
            if err != nil {
                t.errorf("UnmarshalDecode(name) = %v, want nil", err)
            } else if name != "name" {
                t.errorf("UnmarshalDecode(name) = %q, want %q", name, "name")
            }
        }
        let mutable value: jsontext::Value = nil
        {
            let err = unmarshal_decode(dec2, &value, jsontext::allow_duplicate_names(true))
            if err != nil {
                t.errorf("UnmarshalDecode(value) = %v, want nil", err)
            }
        }
        const WANT = "{\"dupe\":\"value\",\"dupe\":\"value\"}"
        if value as string != WANT as string {
            t.errorf("UnmarshalDecode(value) = %s, want %s", value, WANT)
        }
    }
}

export function test_unmarshal_decode_stream(mutable t: &testing::T) {
    let tests: [struct { in: string, want: [any], err: Error }] = [
        struct { in: string, want: [any], err: Error } { in: "", err: io::eof },
        struct { in: string, want: [any], err: Error } { in: "{", err: &jsontext::SyntacticError { byte_offset: len64("{"), err: io::err_unexpected_eof } },
        struct { in: string, want: [any], err: Error } { in: "{\"", err: &jsontext::SyntacticError { byte_offset: len64("{\""), err: io::err_unexpected_eof } },
        struct { in: string, want: [any], err: Error } { in: "{\"k\"", err: &jsontext::SyntacticError { byte_offset: len64("{\"k\""), json_pointer: "/k", err: io::err_unexpected_eof } },
        struct { in: string, want: [any], err: Error } { in: "{\"k\":", err: &jsontext::SyntacticError { byte_offset: len64("{\"k\":"), json_pointer: "/k", err: io::err_unexpected_eof } },
        struct { in: string, want: [any], err: Error } { in: "{\"k\",", err: &jsontext::SyntacticError { byte_offset: len64("{\"k\""), json_pointer: "/k", err: jsonwire::new_invalid_character_error(",", "after object name (expecting ':')") } },
        struct { in: string, want: [any], err: Error } { in: "{\"k\"}", err: &jsontext::SyntacticError { byte_offset: len64("{\"k\""), json_pointer: "/k", err: jsonwire::new_invalid_character_error("}", "after object name (expecting ':')") } },
        struct { in: string, want: [any], err: Error } { in: "[", err: &jsontext::SyntacticError { byte_offset: len64("["), err: io::err_unexpected_eof } },
        struct { in: string, want: [any], err: Error } { in: "[0", err: &jsontext::SyntacticError { byte_offset: len64("[0"), err: io::err_unexpected_eof } },
        struct { in: string, want: [any], err: Error } { in: " [0", err: &jsontext::SyntacticError { byte_offset: len64(" [0"), err: io::err_unexpected_eof } },
        struct { in: string, want: [any], err: Error } { in: "[0.", err: &jsontext::SyntacticError { byte_offset: len64("["), json_pointer: "/0", err: io::err_unexpected_eof } },
        struct { in: string, want: [any], err: Error } { in: "[0. ", err: &jsontext::SyntacticError { byte_offset: len64("[0."), json_pointer: "/0", err: jsonwire::new_invalid_character_error(" ", "in number (expecting digit)") } },
        struct { in: string, want: [any], err: Error } { in: "[0,", err: &jsontext::SyntacticError { byte_offset: len64("[0,"), err: io::err_unexpected_eof } },
        struct { in: string, want: [any], err: Error } { in: "[0:", err: &jsontext::SyntacticError { byte_offset: len64("[0"), err: jsonwire::new_invalid_character_error(":", "after array element (expecting ',' or ']')") } },
        struct { in: string, want: [any], err: Error } { in: "n", err: &jsontext::SyntacticError { byte_offset: len64("n"), err: io::err_unexpected_eof } },
        struct { in: string, want: [any], err: Error } { in: "nul", err: &jsontext::SyntacticError { byte_offset: len64("nul"), err: io::err_unexpected_eof } },
        struct { in: string, want: [any], err: Error } { in: "fal ", err: &jsontext::SyntacticError { byte_offset: len64("fal"), err: jsonwire::new_invalid_character_error(" ", "in literal false (expecting 's')") } },
        struct { in: string, want: [any], err: Error } { in: "false", want: [false], err: io::eof },
        struct { in: string, want: [any], err: Error } { in: "false0.0[]null", want: [false, 0.0, ([any])::with_length(0), nil], err: io::eof }
    ]
    for tt in tests {
        let d = jsontext::new_decoder(strings::new_reader(tt.in))
        let mutable got: [any] = nil
        loop {
            let mutable v: any = nil
            {
                let err = unmarshal_decode(d, &v)
                if err != nil {
                    if not reflect::deep_equal(err, tt.err) {
                        t.errorf("`%s`: UnmarshalDecode error = %v, want %v", tt.in, err, tt.err)
                    }
                    break
                }
            }
            got = got.appending(v)
        }
        if not reflect::deep_equal(got, tt.want) {
            t.errorf("`%s`: UnmarshalDecode = %v, want %v", tt.in, got, tt.want)
        }
    }
}

// benchmark_unmarshal_decode_options is a minimal decode operation to measure
// the overhead options setup before the unmarshal operation.
export function benchmark_unmarshal_decode_options(mutable b: &testing::B) {
    let mutable i: integer = 0
    let mutable in = &bytes::Buffer {}
    let mutable dec = jsontext::new_decoder(in)
    let make_bench = function(opts: [Options]...) -> (&testing::B) -> unit {
        return function(mutable b: &testing::B) {
            for _ in 0..<b.n {
                in.write_string("0 ")
            }
            dec.reset(in)
            b.reset_timer()
            for _ in 0..<b.n {
                unmarshal_decode(dec, &i, opts...)
            }
        }
    }
    b.run("None", make_bench())
    b.run("Same", make_bench(&export_item.decoder(dec).struct))
    b.run("New", make_bench(default_options_v2()))
}

export function test_marshal_encode_options(mutable t: &testing::T) {
    let mutable called_funcs: integer = 0
    let mutable called_options: Options = nil
    let mutable out = &bytes::Buffer {}
    let mutable enc = jsontext::new_encoder(out, jsontext::allow_invalid_utf8(true), with_marshalers(marshal_to_func(function(mutable enc: &jsontext::Encoder, _: any) -> Error {
        let opts = enc.options()
        {
            let (v, _) = get_option(opts, jsontext::allow_invalid_utf8)
            if not v {
                t.errorf("nested Options.AllowInvalidUTF8 = false, want true")
            }
        }
        called_funcs += 1
        called_options = opts
        return errors::err_unsupported
    })))
    {
        let err = marshal_encode(enc, "\xde\xad\xbe\xef")
        if err != nil {
            t.fatalf("MarshalEncode: %v", err)
        }
    }
    if called_funcs != 1 {
        t.fatalf("calledFuncs = %d, want 1", called_funcs)
    }
    {
        let err = marshal_encode(enc, "\xde\xad\xbe\xef", called_options)
        if err != nil {
            t.fatalf("MarshalEncode: %v", err)
        }
    }
    if called_funcs != 2 {
        t.fatalf("calledFuncs = %d, want 2", called_funcs)
    }
    {
        let err = marshal_encode(enc, "\xde\xad\xbe\xef", jsontext::allow_invalid_utf8(false), with_marshalers(nil))
        if not errors::is(err, jsonwire::err_invalid_utf8) {
            t.fatalf("MarshalEncode = %v, want %v", err, jsonwire::err_invalid_utf8)
        }
    }
    {
        let err = marshal_encode(enc, "\xde\xad\xbe\xef", with_marshalers(nil))
        if err != nil {
            t.fatalf("MarshalEncode: %v", err)
        }
    }
    if called_funcs != 2 {
        t.fatalf("calledFuncs = %d, want 2", called_funcs)
    }
    {
        let err = marshal_encode(enc, "\xde\xad\xbe\xef")
        if err != nil {
            t.fatalf("MarshalEncode: %v", err)
        }
    }
    if called_funcs != 3 {
        t.fatalf("calledFuncs = %d, want 3", called_funcs)
    }
    {
        let err = marshal_encode(enc, "\xde\xad\xbe\xef", join_options(with_marshalers(marshal_to_func(function(mutable enc: &jsontext::Encoder, _: any) -> Error {
            let opts = enc.options()
            {
                let (v, _) = get_option(opts, jsontext::allow_invalid_utf8)
                if not v {
                    t.errorf("nested Options.AllowInvalidUTF8 = false, want true")
                }
            }
            called_funcs = math::MAX_INT
            return errors::err_unsupported
        }))))
        if err != nil {
            t.fatalf("MarshalEncode: %v", err)
        }
    }
    if called_funcs != math::MAX_INT {
        t.fatalf("calledFuncs = %d, want %d", called_funcs, math::MAX_INT)
    }
    if out.string() != strings::repeat("\"\xde\xad\ufffd\ufffd\"\n", 5) {
        t.fatalf("output mismatch:\n\tgot:  %s\n\twant: %s", out.string(), strings::repeat("\"\xde\xad\xbe\xef\"\n", 5))
    }
    let opts = enc.options()
    enc.reset(out, jsontext::allow_invalid_utf8(false), opts)
    {
        let (v, _) = get_option(enc.options(), jsontext::allow_invalid_utf8)
        if v == false {
            t.errorf("Options.AllowInvalidUTF8 = false, want true")
        }
    }
    {
        let mutable buf2 = bytes::Buffer {}
        let mutable enc2 = jsontext::new_encoder(&buf2)
        {
            let err = enc2.write_token(jsontext::begin_object)
            if err != nil {
                t.fatalf("WriteToken(BeginObject) = %v, want nil", err)
            }
        }
        {
            let err = marshal_encode(enc2, "name", jsontext::allow_duplicate_names(true))
            if not errors::is(err, err_changing_duplicate_names) {
                t.errorf("MarshalEncode(name) = %v, want %v", err, err_changing_duplicate_names)
            }
        }
        {
            let err = marshal_encode(enc2, "name", jsontext::allow_invalid_utf8(true))
            if not errors::is(err, err_changing_invalid_utf8) {
                t.errorf("MarshalEncode(name) = %v, want %v", err, err_changing_invalid_utf8)
            }
        }
        {
            let err = marshal_encode(enc2, "name", jsontext::allow_duplicate_names(false))
            if err != nil {
                t.errorf("MarshalEncode(name) = %v, want nil", err)
            }
        }
        {
            let err = marshal_encode(enc2, "{\"dupe\":\"value\",\"dupe\":\"value\"}" as jsontext::Value, jsontext::allow_duplicate_names(true))
            if err != nil {
                t.errorf("MarshalEncode(value) = %v, want nil", err)
            }
        }
        {
            let err = marshal_encode(enc2, "name2")
            if err != nil {
                t.errorf("MarshalEncode(name) = %v, want nil", err)
            }
        }
        {
            let err = marshal_encode(enc2, "value\xde\xad\xbe\xef")
            if not errors::is(err, jsonwire::err_invalid_utf8) {
                t.errorf("MarshalEncode(value) = %v, want %v", err, jsonwire::err_invalid_utf8)
            }
        }
        {
            let err = marshal_encode(enc2, "value\xde\xad\xbe\xef", jsontext::allow_invalid_utf8(true))
            if err != nil {
                t.errorf("MarshalEncode(value) = %v, want nil", err)
            }
        }
        {
            let err = enc2.write_token(jsontext::end_object)
            if err != nil {
                t.errorf("WriteToken(EndObject) = %v, want nil", err)
            }
        }
    }
    {
        let mutable buf3 = bytes::Buffer {}
        let mutable enc3 = jsontext::new_encoder(&buf3, jsontext::with_indent("\t"))
        {
            let err = marshal_encode(enc3, "value", jsontext::multiline(false))
            if not errors::is(err, err_changing_whitespace) {
                t.errorf("MarshalEncode = %v, want %v", err, err_changing_whitespace)
            }
        }
        {
            let err = marshal_encode(enc3, "value", jsontext::with_indent("  "))
            if not errors::is(err, err_changing_whitespace) {
                t.errorf("MarshalEncode = %v, want %v", err, err_changing_whitespace)
            }
        }
        {
            let err = marshal_encode(enc3, "value", enc3.options())
            if err != nil {
                t.errorf("MarshalEncode = %v, want nil", err)
            }
        }
    }
}

// benchmark_marshal_encode_options is a minimal encode operation to measure
// the overhead of options setup before the marshal operation.
export function benchmark_marshal_encode_options(mutable b: &testing::B) {
    let mutable i: integer = 0
    let mutable out = &bytes::Buffer {}
    let mutable enc = jsontext::new_encoder(out)
    let make_bench = function(opts: [Options]...) -> (&testing::B) -> unit {
        return function(mutable b: &testing::B) {
            out.reset()
            enc.reset(out)
            b.reset_timer()
            for _ in 0..<b.n {
                marshal_encode(enc, &i, opts...)
            }
        }
    }
    b.run("None", make_bench())
    b.run("Same", make_bench(&export_item.encoder(enc).struct))
    b.run("New", make_bench(default_options_v2()))
}

struct Anon_arshal_test_0 {
    all_methods: AllMethods,
}

export function (self_recv: &Anon_arshal_test_0).marshal_json() -> ([byte], Error) {
    return self_recv.all_methods.marshal_json()
}

export function (self_recv: &Anon_arshal_test_0).marshal_json_to(enc: &jsontext::Encoder) -> Error {
    return self_recv.all_methods.marshal_json_to(enc)
}

export function (self_recv: &Anon_arshal_test_0).marshal_text() -> ([byte], Error) {
    return self_recv.all_methods.marshal_text()
}

export function (self_recv: &Anon_arshal_test_0).unmarshal_json(val: [byte]) -> Error {
    return self_recv.all_methods.unmarshal_json(val)
}

export function (self_recv: &Anon_arshal_test_0).unmarshal_json_from(dec: &jsontext::Decoder) -> Error {
    return self_recv.all_methods.unmarshal_json_from(dec)
}

export function (self_recv: &Anon_arshal_test_0).unmarshal_text(val: [byte]) -> Error {
    return self_recv.all_methods.unmarshal_text(val)
}

struct Anon_arshal_test_1 {
    export buffer: bytes::Buffer `json:"Buffer"`,
}

export function (self_recv: &Anon_arshal_test_1).available() -> integer {
    return self_recv.buffer.available()
}

export function (self_recv: &Anon_arshal_test_1).available_buffer() -> [byte] {
    return self_recv.buffer.available_buffer()
}

export function (self_recv: &Anon_arshal_test_1).bytes() -> [byte] {
    return self_recv.buffer.bytes()
}

export function (self_recv: &Anon_arshal_test_1).cap() -> integer {
    return self_recv.buffer.cap()
}

export function (self_recv: &Anon_arshal_test_1).grow(n: integer) {
    self_recv.buffer.grow(n)
}

export function (self_recv: &Anon_arshal_test_1).len() -> integer {
    return self_recv.buffer.len()
}

export function (self_recv: &Anon_arshal_test_1).next(n: integer) -> [byte] {
    return self_recv.buffer.next(n)
}

export function (self_recv: &Anon_arshal_test_1).peek(n: integer) -> ([byte], Error) {
    return self_recv.buffer.peek(n)
}

export function (self_recv: &Anon_arshal_test_1).read(p: [byte]) -> (integer, Error) {
    return self_recv.buffer.read(p)
}

export function (self_recv: &Anon_arshal_test_1).read_byte() -> (byte, Error) {
    return self_recv.buffer.read_byte()
}

export function (self_recv: &Anon_arshal_test_1).read_bytes(delim: byte) -> ([byte], Error) {
    return self_recv.buffer.read_bytes(delim)
}

export function (self_recv: &Anon_arshal_test_1).read_from(r: io::Reader) -> (int64, Error) {
    return self_recv.buffer.read_from(r)
}

export function (self_recv: &Anon_arshal_test_1).read_rune() -> (int32, integer, Error) {
    return self_recv.buffer.read_rune()
}

export function (self_recv: &Anon_arshal_test_1).read_string(delim: byte) -> (string, Error) {
    return self_recv.buffer.read_string(delim)
}

export function (self_recv: &Anon_arshal_test_1).reset() {
    self_recv.buffer.reset()
}

export function (self_recv: &Anon_arshal_test_1).string() -> string {
    return self_recv.buffer.string()
}

export function (self_recv: &Anon_arshal_test_1).truncate(n: integer) {
    self_recv.buffer.truncate(n)
}

export function (self_recv: &Anon_arshal_test_1).unread_byte() -> Error {
    return self_recv.buffer.unread_byte()
}

export function (self_recv: &Anon_arshal_test_1).unread_rune() -> Error {
    return self_recv.buffer.unread_rune()
}

export function (self_recv: &Anon_arshal_test_1).write(p: [byte]) -> (integer, Error) {
    return self_recv.buffer.write(p)
}

export function (self_recv: &Anon_arshal_test_1).write_byte(c: byte) -> Error {
    return self_recv.buffer.write_byte(c)
}

export function (self_recv: &Anon_arshal_test_1).write_rune(r: int32) -> (integer, Error) {
    return self_recv.buffer.write_rune(r)
}

export function (self_recv: &Anon_arshal_test_1).write_string(s: string) -> (integer, Error) {
    return self_recv.buffer.write_string(s)
}

export function (self_recv: &Anon_arshal_test_1).write_to(w: io::Writer) -> (int64, Error) {
    return self_recv.buffer.write_to(w)
}

struct Anon_arshal_test_2 {
    all_methods: AllMethods,
}

export function (self_recv: &Anon_arshal_test_2).marshal_json() -> ([byte], Error) {
    return self_recv.all_methods.marshal_json()
}

export function (self_recv: &Anon_arshal_test_2).marshal_json_to(enc: &jsontext::Encoder) -> Error {
    return self_recv.all_methods.marshal_json_to(enc)
}

export function (self_recv: &Anon_arshal_test_2).marshal_text() -> ([byte], Error) {
    return self_recv.all_methods.marshal_text()
}

export function (self_recv: &Anon_arshal_test_2).unmarshal_json(val: [byte]) -> Error {
    return self_recv.all_methods.unmarshal_json(val)
}

export function (self_recv: &Anon_arshal_test_2).unmarshal_json_from(dec: &jsontext::Decoder) -> Error {
    return self_recv.all_methods.unmarshal_json_from(dec)
}

export function (self_recv: &Anon_arshal_test_2).unmarshal_text(val: [byte]) -> Error {
    return self_recv.all_methods.unmarshal_text(val)
}

struct Anon_arshal_test_3 {
    export buffer: &bytes::Buffer `json:"Buffer"`,
}

export function (self_recv: Anon_arshal_test_3).available() -> integer {
    return self_recv.buffer.available()
}

export function (self_recv: Anon_arshal_test_3).available_buffer() -> [byte] {
    return self_recv.buffer.available_buffer()
}

export function (self_recv: Anon_arshal_test_3).bytes() -> [byte] {
    return self_recv.buffer.bytes()
}

export function (self_recv: Anon_arshal_test_3).cap() -> integer {
    return self_recv.buffer.cap()
}

export function (self_recv: Anon_arshal_test_3).grow(n: integer) {
    self_recv.buffer.grow(n)
}

export function (self_recv: Anon_arshal_test_3).len() -> integer {
    return self_recv.buffer.len()
}

export function (self_recv: Anon_arshal_test_3).next(n: integer) -> [byte] {
    return self_recv.buffer.next(n)
}

export function (self_recv: Anon_arshal_test_3).peek(n: integer) -> ([byte], Error) {
    return self_recv.buffer.peek(n)
}

export function (self_recv: Anon_arshal_test_3).read(p: [byte]) -> (integer, Error) {
    return self_recv.buffer.read(p)
}

export function (self_recv: Anon_arshal_test_3).read_byte() -> (byte, Error) {
    return self_recv.buffer.read_byte()
}

export function (self_recv: Anon_arshal_test_3).read_bytes(delim: byte) -> ([byte], Error) {
    return self_recv.buffer.read_bytes(delim)
}

export function (self_recv: Anon_arshal_test_3).read_from(r: io::Reader) -> (int64, Error) {
    return self_recv.buffer.read_from(r)
}

export function (self_recv: Anon_arshal_test_3).read_rune() -> (int32, integer, Error) {
    return self_recv.buffer.read_rune()
}

export function (self_recv: Anon_arshal_test_3).read_string(delim: byte) -> (string, Error) {
    return self_recv.buffer.read_string(delim)
}

export function (self_recv: Anon_arshal_test_3).reset() {
    self_recv.buffer.reset()
}

export function (self_recv: Anon_arshal_test_3).string() -> string {
    return self_recv.buffer.string()
}

export function (self_recv: Anon_arshal_test_3).truncate(n: integer) {
    self_recv.buffer.truncate(n)
}

export function (self_recv: Anon_arshal_test_3).unread_byte() -> Error {
    return self_recv.buffer.unread_byte()
}

export function (self_recv: Anon_arshal_test_3).unread_rune() -> Error {
    return self_recv.buffer.unread_rune()
}

export function (self_recv: Anon_arshal_test_3).write(p: [byte]) -> (integer, Error) {
    return self_recv.buffer.write(p)
}

export function (self_recv: Anon_arshal_test_3).write_byte(c: byte) -> Error {
    return self_recv.buffer.write_byte(c)
}

export function (self_recv: Anon_arshal_test_3).write_rune(r: int32) -> (integer, Error) {
    return self_recv.buffer.write_rune(r)
}

export function (self_recv: Anon_arshal_test_3).write_string(s: string) -> (integer, Error) {
    return self_recv.buffer.write_string(s)
}

export function (self_recv: Anon_arshal_test_3).write_to(w: io::Writer) -> (int64, Error) {
    return self_recv.buffer.write_to(w)
}
