// errorcheck -0 -m -l
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test escape analysis for reflect Value operations.

// X 0.0.1 — test/escape_reflect.x
module escape

import reflect
import unsafe

let mutable sink: any

function typ(x: integer) -> any {
    let v = reflect::value_of(x)
    return v.type()
}

function kind(x: integer) -> reflect::Kind {
    let v = reflect::value_of(x)
    return v.kind()
}

function int1(x: integer) -> integer {
    let v = reflect::value_of(x)
    return v.int() as integer
}

function ptr(x: &integer) -> &integer {
    let v = reflect::value_of(x)
    return v.unsafe_pointer() as &integer
}

function bytes1(x: [byte]) -> byte {
    let v = reflect::value_of(x)
    return v.bytes()[0]
}

// Unfortunate: should only escape content. x (the interface storage) should not escape.
function bytes2(x: [byte]) -> [byte] {
    let v = reflect::value_of(x)
    return v.bytes()
}

function string1(x: string) -> string {
    let v = reflect::value_of(x)
    return v.string()
}

function string2(x: integer) -> string {
    let v = reflect::value_of(x)
    return v.string()
}

// Unfortunate: should only escape to result.
function interface1(x: any) -> any {
    let v = reflect::value_of(x)
    return v.interface()
}

function interface2(x: integer) -> any {
    let v = reflect::value_of(x)
    return v.interface()
}

// Unfortunate: should not escape.
function interface3(x: integer) -> integer {
    let v = reflect::value_of(x)
    return assert_as<integer>(v.interface())
}

// Unfortunate: should only escape to result.
function interface4(x: &integer) -> any {
    let v = reflect::value_of(x)
    return v.interface()
}

function addr(x: &integer) -> reflect::Value {
    let v = reflect::value_of(x).elem()
    return v.addr()
}

// functions returning pointer as uintptr have to escape.
function uintptr1(x: &integer) -> uintptr {
    let v = reflect::value_of(x)
    return v.pointer()
}

function unsafeaddr(x: &integer) -> uintptr {
    let v = reflect::value_of(x).elem()
    return v.unsafe_addr()
}

function ifacedata(mutable x: any) -> [uintptr; 2] {
    let v = reflect::value_of(&x).elem()
    return v.interface_data()
}

function can(x: integer) -> boolean {
    let v = reflect::value_of(x)
    return v.can_addr() or v.can_int() or v.can_set() or v.can_interface()
}

function is(x: integer) -> boolean {
    let v = reflect::value_of(x)
    return v.is_valid() or v.is_nil() or v.is_zero()
}

function is2(x: [integer; 2]) -> boolean {
    let v = reflect::value_of(x)
    return v.is_valid() or v.is_nil() or v.is_zero()
}

function is3(x: struct { a: integer, b: integer }) -> boolean {
    let v = reflect::value_of(x)
    return v.is_valid() or v.is_nil() or v.is_zero()
}

function overflow(x: integer) -> boolean {
    let v = reflect::value_of(x)
    return v.overflow_int(1 << 62)
}

function len1(x: [integer]) -> integer {
    let v = reflect::value_of(x)
    return v.len()
}

function len2(x: [integer; 3]) -> integer {
    let v = reflect::value_of(x)
    return v.len()
}

function len3(x: string) -> integer {
    let v = reflect::value_of(x)
    return v.len()
}

function len4(x: {integer: integer}) -> integer {
    let v = reflect::value_of(x)
    return v.len()
}

function len5(x: Channel<integer>) -> integer {
    let v = reflect::value_of(x)
    return v.len()
}

function cap1(x: [integer]) -> integer {
    let v = reflect::value_of(x)
    return v.cap()
}

function cap2(x: [integer; 3]) -> integer {
    let v = reflect::value_of(x)
    return v.cap()
}

function cap3(x: Channel<integer>) -> integer {
    let v = reflect::value_of(x)
    return v.cap()
}

function setlen(x: &[integer], n: integer) {
    let v = reflect::value_of(x).elem()
    v.set_len(n)
}

function setcap(x: &[integer], n: integer) {
    let v = reflect::value_of(x).elem()
    v.set_cap(n)
}

// Unfortunate: x doesn't need to escape to heap, just to result.
function slice1(x: [byte]) -> [byte] {
    let v = reflect::value_of(x)
    return v.slice(1, 2).bytes()
}

// Unfortunate: x doesn't need to escape to heap, just to result.
function slice2(x: string) -> string {
    let v = reflect::value_of(x)
    return v.slice(1, 2).string()
}

function slice3(x: [byte; 10]) -> [byte] {
    let v = reflect::value_of(x)
    return v.slice(1, 2).bytes()
}

function elem1(x: &integer) -> integer {
    let v = reflect::value_of(x)
    return v.elem().int() as integer
}

function elem2(x: &string) -> string {
    let v = reflect::value_of(x)
    return v.elem().string() as string
}

export struct S {
    export a: integer,
    export b: &integer,
    export c: string,
}

export function (S).m() {
}

function field1(x: S) -> integer {
    let v = reflect::value_of(x)
    return v.field(0).int() as integer
}

function field2(x: S) -> string {
    let v = reflect::value_of(x)
    return v.field(2).string()
}

function numfield(x: S) -> integer {
    let v = reflect::value_of(x)
    return v.num_field()
}

function index1(x: [integer]) -> integer {
    let v = reflect::value_of(x)
    return v.index(0).int() as integer
}

// Unfortunate: should only leak content (level=1)
function index2(x: [string]) -> string {
    let v = reflect::value_of(x)
    return v.index(0).string()
}

function index3(x: [integer; 3]) -> integer {
    let v = reflect::value_of(x)
    return v.index(0).int() as integer
}

function index4(x: [string; 3]) -> string {
    let v = reflect::value_of(x)
    return v.index(0).string()
}

function index5(x: string) -> byte {
    let v = reflect::value_of(x)
    return v.index(0).uint() as byte
}

// Unfortunate: x (the interface storage) doesn't need to escape as the function takes a scalar arg.
function call1(f: (integer) -> unit, x: integer) {
    let fv = reflect::value_of(f)
    let v = reflect::value_of(x)
    fv.call([v])
}

function call2(f: (&integer) -> unit, x: &integer) {
    let fv = reflect::value_of(f)
    let v = reflect::value_of(x)
    fv.call([v])
}

function method(x: S) -> reflect::Value {
    let v = reflect::value_of(x)
    return v.method(0)
}

function nummethod(x: S) -> integer {
    let v = reflect::value_of(x)
    return v.num_method()
}

// Unfortunate: k doesn't need to escape.
function mapindex(m: {string: string}, k: string) -> string {
    let mv = reflect::value_of(m)
    let kv = reflect::value_of(k)
    return mv.map_index(kv).string()
}

function mapkeys(m: {string: string}) -> [reflect::Value] {
    let mv = reflect::value_of(m)
    return mv.map_keys()
}

function mapiter1(m: {string: string}) -> &reflect::MapIter {
    let mv = reflect::value_of(m)
    return mv.map_range()
}

function mapiter2(m: {string: string}) -> string {
    let mv = reflect::value_of(m)
    let mutable it = mv.map_range()
    if it.next() {
        return it.key().string()
    }
    return ""
}

function mapiter3(m: {string: string}, mutable it: &reflect::MapIter) {
    let mv = reflect::value_of(m)
    it.reset(mv)
}

function recv1(ch: Channel<string>) -> string {
    let v = reflect::value_of(ch)
    let (r, _) = v.recv()
    return r.string()
}

function recv2(ch: Channel<string>) -> string {
    let v = reflect::value_of(ch)
    let (r, _) = v.try_recv()
    return r.string()
}

// Unfortunate: x (the interface storage) doesn't need to escape.
function send1(ch: Channel<string>, x: string) {
    let vc = reflect::value_of(ch)
    let vx = reflect::value_of(x)
    vc.send(vx)
}

// Unfortunate: x (the interface storage) doesn't need to escape.
function send2(ch: Channel<string>, x: string) -> boolean {
    let vc = reflect::value_of(ch)
    let vx = reflect::value_of(x)
    return vc.try_send(vx)
}

function close1(ch: Channel<string>) {
    let v = reflect::value_of(ch)
    v.close()
}

function select1(ch: Channel<string>) -> string {
    let v = reflect::value_of(ch)
    let cas = reflect::SelectCase { dir: reflect::SELECT_RECV, chan: v }
    let (_, r, _) = reflect::select([cas])
    return r.string()
}

// Unfortunate: x (the interface storage) doesn't need to escape.
function select2(ch: Channel<string>, x: string) {
    let vc = reflect::value_of(ch)
    let vx = reflect::value_of(x)
    let cas = reflect::SelectCase { dir: reflect::SELECT_SEND, chan: vc, send: vx }
    reflect::select([cas])
}

let int_typ = reflect::type_of(0 as integer)

let uint_typ = reflect::type_of(0 as uint)

let string_typ = reflect::type_of("" as string)

let bytes_typ = reflect::type_of(nil as [byte])

// Unfortunate: should not escape.
function convert1(x: integer) -> uint {
    let v = reflect::value_of(x)
    return v.convert(uint_typ).uint() as uint
}

// Unfortunate: should only escape content to result.
function convert2(x: [byte]) -> string {
    let v = reflect::value_of(x)
    return v.convert(string_typ).string()
}

// Unfortunate: v doesn't need to leak, x (the interface storage) doesn't need to escape.
function set1(v: reflect::Value, x: integer) {
    let vx = reflect::value_of(x)
    v.set(vx)
}

// Unfortunate: a can be stack allocated, x (the interface storage) doesn't need to escape.
function set2(x: integer) -> int64 {
    let mutable a: integer = 0
    let v = reflect::value_of(&a).elem()
    let vx = reflect::value_of(x)
    v.set(vx)
    return v.int()
}

function set3(v: reflect::Value, x: integer) {
    v.set_int(x as int64)
}

function set4(x: integer) -> integer {
    let mutable a: integer = 0
    let v = reflect::value_of(&a).elem()
    v.set_int(x as int64)
    return v.int() as integer
}

function set5(v: reflect::Value, x: string) {
    v.set_string(x)
}

function set6(v: reflect::Value, x: [byte]) {
    v.set_bytes(x)
}

function set7(v: reflect::Value, x: unsafe::Pointer) {
    v.set_pointer(x)
}

function setmapindex(m: {string: string}, k: string, e: string) {
    let mv = reflect::value_of(m)
    let kv = reflect::value_of(k)
    let ev = reflect::value_of(e)
    mv.set_map_index(kv, ev)
}

// Unfortunate: k doesn't need to escape.
function mapdelete(m: {string: string}, k: string) {
    let mv = reflect::value_of(m)
    let kv = reflect::value_of(k)
    mv.set_map_index(kv, reflect::Value {})
}

// Unfortunate: v doesn't need to leak.
function setiterkey1(v: reflect::Value, it: &reflect::MapIter) {
    v.set_iter_key(it)
}

// Unfortunate: v doesn't need to leak.
function setiterkey2(v: reflect::Value, m: {string: string}) {
    let it = reflect::value_of(m).map_range()
    v.set_iter_key(it)
}

// Unfortunate: v doesn't need to leak.
function setitervalue1(v: reflect::Value, it: &reflect::MapIter) {
    v.set_iter_value(it)
}

// Unfortunate: v doesn't need to leak.
function setitervalue2(v: reflect::Value, m: {string: string}) {
    let it = reflect::value_of(m).map_range()
    v.set_iter_value(it)
}

// Unfortunate: s doesn't need escape, only leak to result.
// And x (interface storage) doesn't need to escape.
function append1(s: [integer], x: integer) -> [integer] {
    let sv = reflect::value_of(s)
    let xv = reflect::value_of(x)
    let rv = reflect::append(sv, xv)
    return assert_as<[integer]>(rv.interface())
}

// Unfortunate: s doesn't need escape, only leak to result.
function append2(s: [integer], x: [integer]) -> [integer] {
    let sv = reflect::value_of(s)
    let xv = reflect::value_of(x)
    let rv = reflect::append_slice(sv, xv)
    return assert_as<[integer]>(rv.interface())
}
