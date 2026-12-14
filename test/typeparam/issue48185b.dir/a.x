// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48185b.dir/a.x
module a

import reflect
import sync
import iter
import unsafe

struct AddressableValue {
    export value: reflect::Value,
}

export function (self_recv: AddressableValue).addr() -> reflect::Value {
    return self_recv.value.addr()
}

export function (self_recv: AddressableValue).bool() -> boolean {
    return self_recv.value.bool()
}

export function (self_recv: AddressableValue).bytes() -> [byte] {
    return self_recv.value.bytes()
}

export function (self_recv: AddressableValue).call(in: [reflect::Value]) -> [reflect::Value] {
    return self_recv.value.call(in)
}

export function (self_recv: AddressableValue).call_slice(in: [reflect::Value]) -> [reflect::Value] {
    return self_recv.value.call_slice(in)
}

export function (self_recv: AddressableValue).can_addr() -> boolean {
    return self_recv.value.can_addr()
}

export function (self_recv: AddressableValue).can_complex() -> boolean {
    return self_recv.value.can_complex()
}

export function (self_recv: AddressableValue).can_convert(t: reflect::Type) -> boolean {
    return self_recv.value.can_convert(t)
}

export function (self_recv: AddressableValue).can_float() -> boolean {
    return self_recv.value.can_float()
}

export function (self_recv: AddressableValue).can_int() -> boolean {
    return self_recv.value.can_int()
}

export function (self_recv: AddressableValue).can_interface() -> boolean {
    return self_recv.value.can_interface()
}

export function (self_recv: AddressableValue).can_set() -> boolean {
    return self_recv.value.can_set()
}

export function (self_recv: AddressableValue).can_uint() -> boolean {
    return self_recv.value.can_uint()
}

export function (self_recv: AddressableValue).cap() -> integer {
    return self_recv.value.cap()
}

export function (self_recv: AddressableValue).clear() {
    self_recv.value.clear()
}

export function (self_recv: AddressableValue).close() {
    self_recv.value.close()
}

export function (self_recv: AddressableValue).comparable() -> boolean {
    return self_recv.value.comparable()
}

export function (self_recv: AddressableValue).complex() -> complex64 {
    return self_recv.value.complex()
}

export function (self_recv: AddressableValue).convert(t: reflect::Type) -> reflect::Value {
    return self_recv.value.convert(t)
}

export function (self_recv: AddressableValue).elem() -> reflect::Value {
    return self_recv.value.elem()
}

export function (self_recv: AddressableValue).equal(u: reflect::Value) -> boolean {
    return self_recv.value.equal(u)
}

export function (self_recv: AddressableValue).field(i: integer) -> reflect::Value {
    return self_recv.value.field(i)
}

export function (self_recv: AddressableValue).field_by_index(index: [integer]) -> reflect::Value {
    return self_recv.value.field_by_index(index)
}

export function (self_recv: AddressableValue).field_by_index_err(index: [integer]) -> (reflect::Value, Error) {
    return self_recv.value.field_by_index_err(index)
}

export function (self_recv: AddressableValue).field_by_name(name: string) -> reflect::Value {
    return self_recv.value.field_by_name(name)
}

export function (self_recv: AddressableValue).field_by_name_func(match: (string) -> boolean) -> reflect::Value {
    return self_recv.value.field_by_name_func(match)
}

export function (self_recv: AddressableValue).fields() -> iter::Seq2<reflect::StructField, reflect::Value> {
    return self_recv.value.fields()
}

export function (self_recv: AddressableValue).float() -> float {
    return self_recv.value.float()
}

export function (self_recv: AddressableValue).grow(n: integer) {
    self_recv.value.grow(n)
}

export function (self_recv: AddressableValue).index(i: integer) -> reflect::Value {
    return self_recv.value.index(i)
}

export function (self_recv: AddressableValue).int() -> int64 {
    return self_recv.value.int()
}

export function (self_recv: AddressableValue).interface() -> any {
    return self_recv.value.interface()
}

export function (self_recv: AddressableValue).interface_data() -> [uintptr; 2] {
    return self_recv.value.interface_data()
}

export function (self_recv: AddressableValue).is_nil() -> boolean {
    return self_recv.value.is_nil()
}

export function (self_recv: AddressableValue).is_valid() -> boolean {
    return self_recv.value.is_valid()
}

export function (self_recv: AddressableValue).is_zero() -> boolean {
    return self_recv.value.is_zero()
}

export function (self_recv: AddressableValue).kind() -> reflect::Kind {
    return self_recv.value.kind()
}

export function (self_recv: AddressableValue).len() -> integer {
    return self_recv.value.len()
}

export function (self_recv: AddressableValue).map_index(key: reflect::Value) -> reflect::Value {
    return self_recv.value.map_index(key)
}

export function (self_recv: AddressableValue).map_keys() -> [reflect::Value] {
    return self_recv.value.map_keys()
}

export function (self_recv: AddressableValue).map_range() -> &reflect::MapIter {
    return self_recv.value.map_range()
}

export function (self_recv: AddressableValue).method(i: integer) -> reflect::Value {
    return self_recv.value.method(i)
}

export function (self_recv: AddressableValue).method_by_name(name: string) -> reflect::Value {
    return self_recv.value.method_by_name(name)
}

export function (self_recv: AddressableValue).methods() -> iter::Seq2<reflect::Method, reflect::Value> {
    return self_recv.value.methods()
}

export function (self_recv: AddressableValue).num_field() -> integer {
    return self_recv.value.num_field()
}

export function (self_recv: AddressableValue).num_method() -> integer {
    return self_recv.value.num_method()
}

export function (self_recv: AddressableValue).overflow_complex(x: complex64) -> boolean {
    return self_recv.value.overflow_complex(x)
}

export function (self_recv: AddressableValue).overflow_float(x: float) -> boolean {
    return self_recv.value.overflow_float(x)
}

export function (self_recv: AddressableValue).overflow_int(x: int64) -> boolean {
    return self_recv.value.overflow_int(x)
}

export function (self_recv: AddressableValue).overflow_uint(x: uint64) -> boolean {
    return self_recv.value.overflow_uint(x)
}

export function (self_recv: AddressableValue).pointer() -> uintptr {
    return self_recv.value.pointer()
}

export function (self_recv: AddressableValue).recv() -> (reflect::Value, boolean) {
    return self_recv.value.recv()
}

export function (self_recv: AddressableValue).send(x: reflect::Value) {
    self_recv.value.send(x)
}

export function (self_recv: AddressableValue).seq() -> iter::Seq<reflect::Value> {
    return self_recv.value.seq()
}

export function (self_recv: AddressableValue).seq2() -> iter::Seq2<reflect::Value, reflect::Value> {
    return self_recv.value.seq2()
}

export function (self_recv: AddressableValue).set(x: reflect::Value) {
    self_recv.value.set(x)
}

export function (self_recv: AddressableValue).set_bool(x: boolean) {
    self_recv.value.set_bool(x)
}

export function (self_recv: AddressableValue).set_bytes(x: [byte]) {
    self_recv.value.set_bytes(x)
}

export function (self_recv: AddressableValue).set_cap(n: integer) {
    self_recv.value.set_cap(n)
}

export function (self_recv: AddressableValue).set_complex(x: complex64) {
    self_recv.value.set_complex(x)
}

export function (self_recv: AddressableValue).set_float(x: float) {
    self_recv.value.set_float(x)
}

export function (self_recv: AddressableValue).set_int(x: int64) {
    self_recv.value.set_int(x)
}

export function (self_recv: AddressableValue).set_iter_key(iter: &reflect::MapIter) {
    self_recv.value.set_iter_key(iter)
}

export function (self_recv: AddressableValue).set_iter_value(iter: &reflect::MapIter) {
    self_recv.value.set_iter_value(iter)
}

export function (self_recv: AddressableValue).set_len(n: integer) {
    self_recv.value.set_len(n)
}

export function (self_recv: AddressableValue).set_map_index(key: reflect::Value, elem: reflect::Value) {
    self_recv.value.set_map_index(key, elem)
}

export function (self_recv: AddressableValue).set_pointer(x: unsafe::Pointer) {
    self_recv.value.set_pointer(x)
}

export function (self_recv: AddressableValue).set_string(x: string) {
    self_recv.value.set_string(x)
}

export function (self_recv: AddressableValue).set_uint(x: uint64) {
    self_recv.value.set_uint(x)
}

export function (self_recv: AddressableValue).set_zero() {
    self_recv.value.set_zero()
}

export function (self_recv: AddressableValue).slice(i: integer, j: integer) -> reflect::Value {
    return self_recv.value.slice(i, j)
}

export function (self_recv: AddressableValue).slice3(i: integer, j: integer, k: integer) -> reflect::Value {
    return self_recv.value.slice3(i, j, k)
}

export function (self_recv: AddressableValue).string() -> string {
    return self_recv.value.string()
}

export function (self_recv: AddressableValue).try_recv() -> (reflect::Value, boolean) {
    return self_recv.value.try_recv()
}

export function (self_recv: AddressableValue).try_send(x: reflect::Value) -> boolean {
    return self_recv.value.try_send(x)
}

export function (self_recv: AddressableValue).type() -> reflect::Type {
    return self_recv.value.type()
}

export function (self_recv: AddressableValue).uint() -> uint64 {
    return self_recv.value.uint()
}

export function (self_recv: AddressableValue).unsafe_addr() -> uintptr {
    return self_recv.value.unsafe_addr()
}

export function (self_recv: AddressableValue).unsafe_pointer() -> unsafe::Pointer {
    return self_recv.value.unsafe_pointer()
}

struct Arshalers<Options, Coder> {
    fnc_vals: [TypedArshaler<Options, Coder>],
    fnc_cache: sync::Map,
}

struct TypedArshaler<Options, Coder> {
    typ: reflect::Type,
    fnc: (Options, &Coder, AddressableValue) -> Error,
}

export struct UnmarshalOptions1 {
    export unmarshalers: &Arshalers<UnmarshalOptions1, Decoder1>,
}

export struct Decoder1 {}

function (a: &Arshalers<Options, Coder>).lookup(fnc: (Options, &Coder, AddressableValue) -> Error, t: reflect::Type) -> (Options, &Coder, AddressableValue) -> Error {
    return fnc
}

export function unmarshal_func_v2<T>(fn: (UnmarshalOptions1, &Decoder1, T) -> Error) -> &Arshalers<UnmarshalOptions1, Decoder1> {
    return &Arshalers<UnmarshalOptions1, Decoder1> {}
}
