// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/encoding/gob/type.x
module gob

import encoding
import errors
import fmt
import maps
import os
import reflect
import sync
import sync.atomic
import unicode
import unicode.utf8

// UserTypeInfo stores the information associated with a type the user has handed
// to the package. It's computed once and stored in a map keyed by reflection
// type.
struct UserTypeInfo {
    user: reflect::Type,
    base: reflect::Type,
    indir: integer,
    external_enc: integer,
    external_dec: integer,
    enc_indir: int8,
    dec_indir: int8,
}

const X_GOB = 1

const X_BINARY = 2

const X_TEXT = 3

let mutable user_type_cache: sync::Map

// valid_user_type returns, and saves, the information associated with user-provided type rt.
// If the user type is not valid, err will be non-nil. To be used when the error handler
// is not set up.
function valid_user_type(rt: reflect::Type) -> (&UserTypeInfo, Error) {
    {
        let (ui, ok) = user_type_cache.load(rt)
        if ok {
            return (assert_as<&UserTypeInfo>(ui), nil)
        }
    }
    let mutable ut = &UserTypeInfo {}
    ut.base = rt
    ut.user = rt
    let mutable slowpoke = ut.base
    loop {
        let pt = ut.base
        if pt.kind() != reflect::POINTER {
            break
        }
        ut.base = pt.elem()
        if ut.base == slowpoke {
            return (nil, errors::new("can't represent recursive pointer type " + ut.base.string()))
        }
        if ut.indir % 2 == 0 {
            slowpoke = slowpoke.elem()
        }
        ut.indir += 1
    }
    {
        let (ok, indir) = implements_interface(ut.user, gob_encoder_interface_type)
        if ok {
            (ut.external_enc, ut.enc_indir) = (X_GOB, indir)
        } else {
            {
                let (ok, indir) = implements_interface(ut.user, binary_marshaler_interface_type)
                if ok {
                    (ut.external_enc, ut.enc_indir) = (X_BINARY, indir)
                }
            }
        }
    }
    {
        let (ok, indir) = implements_interface(ut.user, gob_decoder_interface_type)
        if ok {
            (ut.external_dec, ut.dec_indir) = (X_GOB, indir)
        } else {
            {
                let (ok, indir) = implements_interface(ut.user, binary_unmarshaler_interface_type)
                if ok {
                    (ut.external_dec, ut.dec_indir) = (X_BINARY, indir)
                }
            }
        }
    }
    let (ui, _) = user_type_cache.load_or_store(rt, ut)
    return (assert_as<&UserTypeInfo>(ui), nil)
}

let gob_encoder_interface_type = reflect::type_for<GobEncoder>()

let gob_decoder_interface_type = reflect::type_for<GobDecoder>()

let binary_marshaler_interface_type = reflect::type_for<encoding::BinaryMarshaler>()

let binary_unmarshaler_interface_type = reflect::type_for<encoding::BinaryUnmarshaler>()

let text_marshaler_interface_type = reflect::type_for<encoding::TextMarshaler>()

let text_unmarshaler_interface_type = reflect::type_for<encoding::TextUnmarshaler>()

let wire_type_type = reflect::type_for<WireType>()

// implements_interface reports whether the type implements the
// gobEncoder/gobDecoder interface.
// It also returns the number of indirections required to get to the
// implementation.
function implements_interface(typ: reflect::Type, gob_enc_dec_type: reflect::Type) -> (boolean, int8) {
    let success: boolean = false
    let mutable indir: int8 = 0
    if typ == nil {
        return (success, indir)
    }
    let mutable rt = typ
    loop {
        if rt.implements(gob_enc_dec_type) {
            return (true, indir)
        }
        {
            let p = rt
            if p.kind() == reflect::POINTER {
                indir += 1
                if indir > 100 {
                    return (false, 0)
                }
                rt = p.elem()
                continue
            }
        }
        break
    }
    if typ.kind() != reflect::POINTER {
        if reflect::pointer_to(typ).implements(gob_enc_dec_type) {
            return (true, -1)
        }
    }
    return (false, 0)
}

// user_type returns, and saves, the information associated with user-provided type rt.
// If the user type is not valid, it calls error.
function user_type(rt: reflect::Type) -> &UserTypeInfo {
    let (ut, err) = valid_user_type(rt)
    if err != nil {
        error_(err)
    }
    return ut
}

// A typeId represents a gob Type as an integer that can be passed on the wire.
// Internally, typeIds are used as keys to a map to recover the underlying type info.
type TypeId = int32

let mutable type_lock: sync::Mutex

const FIRST_USER_ID = 64

interface GobType {
    private function id_inner() -> TypeId
    private function set_id(id: TypeId)
    private function name_inner() -> string
    private function string() -> string
    private function safe_string(seen: {TypeId: boolean}) -> string
}

let mutable types = ({reflect::Type: GobType})::with_capacity(32)

let mutable id_to_type_slice = ([GobType])::with_length_and_capacity(1, FIRST_USER_ID)

let mutable builtin_id_to_type_slice: [GobType; FIRST_USER_ID]

function id_to_type(id: TypeId) -> GobType {
    if id < 0 or id as integer >= id_to_type_slice.length() {
        return nil
    }
    return id_to_type_slice[id]
}

function builtin_id_to_type(id: TypeId) -> GobType {
    if id < 0 or id as integer >= builtin_id_to_type_slice.length() {
        return nil
    }
    return builtin_id_to_type_slice[id]
}

function set_type_id(typ: GobType) {
    if typ.id_inner() != 0 {
        return
    }
    let next_id = id_to_type_slice.length() as TypeId
    typ.set_id(next_id)
    id_to_type_slice = id_to_type_slice.appending(typ)
}

function (t: TypeId).gob_type() -> GobType {
    if t == 0 {
        return nil
    }
    return id_to_type(t)
}

// TypeId.string returns the string representation of the type associated with the typeId.
function (t: TypeId).string() -> string {
    if t.gob_type() == nil {
        return "<nil>"
    }
    return t.gob_type().string()
}

// Name returns the name of the type associated with the typeId.
function (t: TypeId).name_inner() -> string {
    if t.gob_type() == nil {
        return "<nil>"
    }
    return t.gob_type().name_inner()
}

// CommonType holds elements of all types.
// It is a historical artifact, kept for binary compatibility and exported
// only for the benefit of the package's encoding of type descriptors. It is
// not intended for direct use by clients.
export struct CommonType {
    export name: string,
    export id: TypeId,
}

function (t: &CommonType).id_inner() -> TypeId {
    return t.id
}

function (mutable t: &CommonType).set_id(id: TypeId) {
    t.id = id
}

function (t: &CommonType).string() -> string {
    return t.name
}

function (t: &CommonType).safe_string(seen: {TypeId: boolean}) -> string {
    return t.name
}

function (t: &CommonType).name_inner() -> string {
    return t.name
}

// Primordial types, needed during initialization.
// Always passed as pointers so the interface{} type
// goes through without losing its interfaceness.
let t_bool = bootstrap_type("bool", nil as &boolean)

let t_int = bootstrap_type("int", nil as &integer)

let t_uint = bootstrap_type("uint", nil as &uint)

let t_float = bootstrap_type("float", nil as &float)

let t_bytes = bootstrap_type("bytes", nil as &[byte])

let t_string = bootstrap_type("string", nil as &string)

let t_complex = bootstrap_type("complex", nil as &complex64)

let t_interface = bootstrap_type("interface", nil as &any)

// Reserve some Ids for compatible expansion
let t_reserved7 = bootstrap_type("_reserved7", nil as &struct { r7: integer })

let t_reserved6 = bootstrap_type("_reserved6", nil as &struct { r6: integer })

let t_reserved5 = bootstrap_type("_reserved5", nil as &struct { r5: integer })

let t_reserved4 = bootstrap_type("_reserved4", nil as &struct { r4: integer })

let t_reserved3 = bootstrap_type("_reserved3", nil as &struct { r3: integer })

let t_reserved2 = bootstrap_type("_reserved2", nil as &struct { r2: integer })

let t_reserved1 = bootstrap_type("_reserved1", nil as &struct { r1: integer })

// Predefined because it's needed by the Decoder
let t_wire_type = must_get_type_info(wire_type_type).id

let mutable wire_type_user_info: &UserTypeInfo

function init() {
    check_id(16, t_wire_type)
    check_id(17, must_get_type_info(reflect::type_for<ArrayType>()).id)
    check_id(18, must_get_type_info(reflect::type_for<CommonType>()).id)
    check_id(19, must_get_type_info(reflect::type_for<SliceType>()).id)
    check_id(20, must_get_type_info(reflect::type_for<StructType>()).id)
    check_id(21, must_get_type_info(reflect::type_for<FieldType>()).id)
    check_id(23, must_get_type_info(reflect::type_for<MapType>()).id)
    builtin_id_to_type_slice[..].copy_from(id_to_type_slice)
    {
        let next_id = id_to_type_slice.length()
        if next_id > FIRST_USER_ID {
            panic(fmt::sprintln("nextId too large:", next_id))
        }
    }
    id_to_type_slice = id_to_type_slice[..<FIRST_USER_ID]
    register_basics()
    wire_type_user_info = user_type(wire_type_type)
}

// Array type
struct ArrayType {
    export common_type: CommonType,
    export elem: TypeId,
    export len: integer,
}

function (self_recv: &ArrayType).id_inner() -> TypeId {
    return self_recv.common_type.id_inner()
}

function (self_recv: &ArrayType).name_inner() -> string {
    return self_recv.common_type.name_inner()
}

function (self_recv: &ArrayType).set_id(id: TypeId) {
    self_recv.common_type.set_id(id)
}

function new_array_type(name: string) -> &ArrayType {
    let a = &ArrayType { common_type: CommonType { name: name }, elem: 0, len: 0 }
    return a
}

function (mutable a: &ArrayType).init(elem: GobType, len: integer) {
    set_type_id(a)
    a.elem = elem.id_inner()
    a.len = len
}

function (a: &ArrayType).safe_string(mutable seen: {TypeId: boolean}) -> string {
    if seen[a.common_type.id] {
        return a.common_type.name
    }
    seen[a.common_type.id] = true
    return fmt::sprintf("[%d]%s", a.len, a.elem.gob_type().safe_string(seen))
}

function (mutable a: &ArrayType).string() -> string {
    return a.safe_string(({TypeId: boolean})::new())
}

// GobEncoder type (something that implements the GobEncoder interface)
struct GobEncoderType {
    export common_type: CommonType,
}

function (self_recv: &GobEncoderType).id_inner() -> TypeId {
    return self_recv.common_type.id_inner()
}

function (self_recv: &GobEncoderType).name_inner() -> string {
    return self_recv.common_type.name_inner()
}

function (self_recv: &GobEncoderType).set_id(id: TypeId) {
    self_recv.common_type.set_id(id)
}

function new_gob_encoder_type(name: string) -> &GobEncoderType {
    let g = &GobEncoderType { common_type: CommonType { name: name } }
    set_type_id(g)
    return g
}

function (g: &GobEncoderType).safe_string(seen: {TypeId: boolean}) -> string {
    return g.common_type.name
}

function (g: &GobEncoderType).string() -> string {
    return g.common_type.name
}

// Map type
struct MapType {
    export common_type: CommonType,
    export key: TypeId,
    export elem: TypeId,
}

function (self_recv: &MapType).id_inner() -> TypeId {
    return self_recv.common_type.id_inner()
}

function (self_recv: &MapType).name_inner() -> string {
    return self_recv.common_type.name_inner()
}

function (self_recv: &MapType).set_id(id: TypeId) {
    self_recv.common_type.set_id(id)
}

function new_map_type(name: string) -> &MapType {
    let m = &MapType { common_type: CommonType { name: name }, key: 0, elem: 0 }
    return m
}

function (mutable m: &MapType).init(key: GobType, elem: GobType) {
    set_type_id(m)
    m.key = key.id_inner()
    m.elem = elem.id_inner()
}

function (m: &MapType).safe_string(mutable seen: {TypeId: boolean}) -> string {
    if seen[m.common_type.id] {
        return m.common_type.name
    }
    seen[m.common_type.id] = true
    let key = m.key.gob_type().safe_string(seen)
    let elem = m.elem.gob_type().safe_string(seen)
    return fmt::sprintf("map[%s]%s", key, elem)
}

function (mutable m: &MapType).string() -> string {
    return m.safe_string(({TypeId: boolean})::new())
}

// Slice type
struct SliceType {
    export common_type: CommonType,
    export elem: TypeId,
}

function (self_recv: &SliceType).id_inner() -> TypeId {
    return self_recv.common_type.id_inner()
}

function (self_recv: &SliceType).name_inner() -> string {
    return self_recv.common_type.name_inner()
}

function (self_recv: &SliceType).set_id(id: TypeId) {
    self_recv.common_type.set_id(id)
}

function new_slice_type(name: string) -> &SliceType {
    let s = &SliceType { common_type: CommonType { name: name }, elem: 0 }
    return s
}

function (mutable s: &SliceType).init(elem: GobType) {
    set_type_id(s)
    if elem.id_inner() == 0 {
        set_type_id(elem)
    }
    s.elem = elem.id_inner()
}

function (s: &SliceType).safe_string(mutable seen: {TypeId: boolean}) -> string {
    if seen[s.common_type.id] {
        return s.common_type.name
    }
    seen[s.common_type.id] = true
    return fmt::sprintf("[]%s", s.elem.gob_type().safe_string(seen))
}

function (mutable s: &SliceType).string() -> string {
    return s.safe_string(({TypeId: boolean})::new())
}

// Struct type
struct FieldType {
    export name: string,
    export id: TypeId,
}

struct StructType {
    export common_type: CommonType,
    export field: [FieldType],
}

function (self_recv: &StructType).id_inner() -> TypeId {
    return self_recv.common_type.id_inner()
}

function (self_recv: &StructType).name_inner() -> string {
    return self_recv.common_type.name_inner()
}

function (self_recv: &StructType).set_id(id: TypeId) {
    self_recv.common_type.set_id(id)
}

function (s: &StructType).safe_string(mutable seen: {TypeId: boolean}) -> string {
    if s == nil {
        return "<nil>"
    }
    {
        let (_, ok) = seen[s.common_type.id]
        if ok {
            return s.common_type.name
        }
    }
    seen[s.common_type.id] = true
    let mutable str = s.common_type.name + " = struct { "
    for f in s.field {
        str += fmt::sprintf("%s %s; ", f.name, f.id.gob_type().safe_string(seen))
    }
    str += "}"
    return str
}

function (mutable s: &StructType).string() -> string {
    return s.safe_string(({TypeId: boolean})::new())
}

function new_struct_type(name: string) -> &StructType {
    let s = &StructType { common_type: CommonType { name: name }, field: nil }
    set_type_id(s)
    return s
}

// new_type_object allocates a gobType for the reflection type rt.
// Unless ut represents a GobEncoder, rt should be the base type
// of ut.
// This is only called from the encoding side. The decoding side
// works through typeIds and userTypeInfos alone.
function new_type_object(name: string, ut: &UserTypeInfo, rt: reflect::Type) -> (GobType, Error) {
    if ut.external_enc != 0 {
        return (new_gob_encoder_type(name), nil)
    }
    let mutable err: Error = nil
    let mutable type0: GobType = nil
    let mutable type1: GobType = nil
    defer function() {
        if err != nil {
            types.remove(rt)
        }
    }()
    {
        let t = rt
        when t.kind() is {
            reflect::BOOL => {
                return (t_bool.gob_type(), nil)
            }
            reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
                return (t_int.gob_type(), nil)
            }
            reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
                return (t_uint.gob_type(), nil)
            }
            reflect::FLOAT32 | reflect::FLOAT64 => {
                return (t_float.gob_type(), nil)
            }
            reflect::COMPLEX64 | reflect::COMPLEX128 => {
                return (t_complex.gob_type(), nil)
            }
            reflect::STRING => {
                return (t_string.gob_type(), nil)
            }
            reflect::INTERFACE => {
                return (t_interface.gob_type(), nil)
            }
            reflect::ARRAY => {
                let mutable at = new_array_type(name)
                types[rt] = at
                (type0, err) = get_base_type("", t.elem())
                if err != nil {
                    return (nil, err)
                }
                at.init(type0, t.len())
                return (at, nil)
            }
            reflect::MAP => {
                let mutable mt = new_map_type(name)
                types[rt] = mt
                (type0, err) = get_base_type("", t.key())
                if err != nil {
                    return (nil, err)
                }
                (type1, err) = get_base_type("", t.elem())
                if err != nil {
                    return (nil, err)
                }
                mt.init(type0, type1)
                return (mt, nil)
            }
            reflect::SLICE => {
                if t.elem().kind() == reflect::UINT8 {
                    return (t_bytes.gob_type(), nil)
                }
                let mutable st = new_slice_type(name)
                types[rt] = st
                (type0, err) = get_base_type(t.elem().name(), t.elem())
                if err != nil {
                    return (nil, err)
                }
                st.init(type0)
                return (st, nil)
            }
            reflect::STRUCT => {
                let mutable st = new_struct_type(name)
                types[rt] = st
                id_to_type_slice[st.common_type.id_inner()] = st
                {
                    let mutable i = 0
                    while i < t.num_field() {
                        let mutable f = t.field(i)
                        if not is_sent(&f) {
                            i += 1
                            continue
                        }
                        let typ = user_type(f.type).base
                        let mutable tname = typ.name()
                        if tname == "" {
                            let t = user_type(f.type).base
                            tname = t.string()
                        }
                        let (gt, err) = get_base_type(tname, f.type)
                        if err != nil {
                            return (nil, err)
                        }
                        if gt.id_inner() == 0 {
                            set_type_id(gt)
                        }
                        st.field = st.field.appending(FieldType { name: f.name, id: gt.id_inner() })
                        i += 1
                    }
                }
                return (st, nil)
            }
            _ => {
                return (nil, errors::new("gob NewTypeObject can't handle type: " + rt.string()))
            }
        }
    }
}

// is_exported reports whether this is an exported - upper case - name.
function is_exported(name: string) -> boolean {
    let (rune_val, _) = utf8::decode_rune_in_string(name)
    return unicode::is_upper(rune_val)
}

// is_sent reports whether this struct field is to be transmitted.
// It will be transmitted only if it is exported and not a chan or func field
// or pointer to chan or func.
function is_sent(field: &reflect::StructField) -> boolean {
    if not field.is_exported() {
        return false
    }
    let mutable typ = field.type
    while typ.kind() == reflect::POINTER {
        typ = typ.elem()
    }
    if typ.kind() == reflect::CHAN or typ.kind() == reflect::FUNC {
        return false
    }
    return true
}

// get_base_type returns the Gob type describing the given reflect.Type's base type.
// typeLock must be held.
function get_base_type(name: string, rt: reflect::Type) -> (GobType, Error) {
    let ut = user_type(rt)
    return get_type(name, ut, ut.base)
}

// get_type returns the Gob type describing the given reflect.Type.
// Should be called only when handling GobEncoders/Decoders,
// which may be pointers. All other types are handled through the
// base type, never a pointer.
// typeLock must be held.
function get_type(name: string, ut: &UserTypeInfo, rt: reflect::Type) -> (GobType, Error) {
    let (mutable typ, present) = types[rt]
    if present {
        return (typ, nil)
    }
    let (_re_0_0, err) = new_type_object(name, ut, rt)
    typ = _re_0_0
    if err == nil {
        types[rt] = typ
    }
    return (typ, err)
}

function check_id(want: TypeId, got: TypeId) {
    if want != got {
        fmt::fprintf(os::stderr, "checkId: %d should be %d\n", got as integer, want as integer)
        panic("bootstrap type wrong id: " + got.name_inner() + " " + got.string() + " not " + want.string())
    }
}

// used for building the basic types; called only from init().  the incoming
// interface always refers to a pointer.
function bootstrap_type(name: string, e: any) -> TypeId {
    let rt = reflect::type_of(e).elem()
    let (_, present) = types[rt]
    if present {
        panic("bootstrap type already present: " + name + ", " + rt.string())
    }
    let mutable typ = &CommonType { name: name }
    types[rt] = typ
    set_type_id(typ)
    return typ.id_inner()
}

// Representation of the information we send and receive about this type.
// Each value we send is preceded by its type definition: an encoded int.
// However, the very first time we send the value, we first send the pair
// (-id, wireType).
// For bootstrapping purposes, we assume that the recipient knows how
// to decode a wireType; it is exactly the wireType struct here, interpreted
// using the gob rules for sending a structure, except that we assume the
// ids for wireType and structType etc. are known. The relevant pieces
// are built in encode.go's init() function.
// To maintain binary compatibility, if you extend this type, always put
// the new fields last.
struct WireType {
    export array_t: &ArrayType,
    export slice_t: &SliceType,
    export struct_t: &StructType,
    export map_t: &MapType,
    export gob_encoder_t: &GobEncoderType,
    export binary_marshaler_t: &GobEncoderType,
    export text_marshaler_t: &GobEncoderType,
}

function (w: &WireType).string() -> string {
    const UNKNOWN = "unknown type"
    if w == nil {
        return UNKNOWN
    }
    when {
        w.array_t != nil => {
            return w.array_t.common_type.name
        }
        w.slice_t != nil => {
            return w.slice_t.common_type.name
        }
        w.struct_t != nil => {
            return w.struct_t.common_type.name
        }
        w.map_t != nil => {
            return w.map_t.common_type.name
        }
        w.gob_encoder_t != nil => {
            return w.gob_encoder_t.common_type.name
        }
        w.binary_marshaler_t != nil => {
            return w.binary_marshaler_t.common_type.name
        }
        w.text_marshaler_t != nil => {
            return w.text_marshaler_t.common_type.name
        }
    }
    return UNKNOWN
}

struct TypeInfo {
    id: TypeId,
    enc_init: sync::Mutex,
    encoder: atomic::Pointer<EncEngine>,
    wire: WireType,
}

// type_info_map is an atomic pointer to map`reflect::Type`*typeInfo.
// It's updated copy-on-write. Readers just do an atomic load
// to get the current version of the map. Writers make a full copy of
// the map and atomically update the pointer to point to the new map.
// Under heavy read contention, this is significantly faster than a map
// protected by a mutex.
let mutable type_info_map: atomic::Value

// type_info_map_init is used instead of typeInfoMap during init time,
// as types are registered sequentially during init and we can save
// the overhead of making map copies.
// It is saved to typeInfoMap and set to nil before init finishes.
let mutable type_info_map_init = ({reflect::Type: &TypeInfo})::with_capacity(16)

function lookup_type_info(rt: reflect::Type) -> &TypeInfo {
    {
        let m = type_info_map_init
        if m != nil {
            return m[rt]
        }
    }
    let (m, _) = try_as<{reflect::Type: &TypeInfo}>(type_info_map.load())
    return m[rt]
}

function get_type_info(ut: &UserTypeInfo) -> (&TypeInfo, Error) {
    let mutable rt = ut.base
    if ut.external_enc != 0 {
        rt = ut.user
    }
    {
        let info = lookup_type_info(rt)
        if info != nil {
            return (info, nil)
        }
    }
    return build_type_info(ut, rt)
}

// build_type_info constructs the type information for the type
// and stores it in the type info map.
function build_type_info(ut: &UserTypeInfo, mutable rt: reflect::Type) -> (&TypeInfo, Error) {
    type_lock.lock()
    defer type_lock.unlock()
    {
        let info = lookup_type_info(rt)
        if info != nil {
            return (info, nil)
        }
    }
    let (gt, err) = get_base_type(rt.name(), rt)
    if err != nil {
        return (nil, err)
    }
    let mutable info = &TypeInfo { id: gt.id_inner() }
    if ut.external_enc != 0 {
        let (user_type, err) = get_type(rt.name(), ut, rt)
        if err != nil {
            return (nil, err)
        }
        let gt = assert_as<&GobEncoderType>(user_type.id_inner().gob_type())
        when ut.external_enc is {
            X_GOB => {
                info.wire.gob_encoder_t = gt
            }
            X_BINARY => {
                info.wire.binary_marshaler_t = gt
            }
            X_TEXT => {
                info.wire.text_marshaler_t = gt
            }
        }
        rt = ut.user
    } else {
        let t = info.id.gob_type()
        {
            let typ = rt
            when typ.kind() is {
                reflect::ARRAY => {
                    info.wire.array_t = assert_as<&ArrayType>(t)
                }
                reflect::MAP => {
                    info.wire.map_t = assert_as<&MapType>(t)
                }
                reflect::SLICE => {
                    if typ.elem().kind() != reflect::UINT8 {
                        info.wire.slice_t = assert_as<&SliceType>(t)
                    }
                }
                reflect::STRUCT => {
                    info.wire.struct_t = assert_as<&StructType>(t)
                }
            }
        }
    }
    {
        let mutable m = type_info_map_init
        if m != nil {
            m[rt] = info
            return (info, nil)
        }
    }
    let (m, _) = try_as<{reflect::Type: &TypeInfo}>(type_info_map.load())
    let mutable newm = maps::clone(m)
    newm[rt] = info
    type_info_map.store(newm)
    return (info, nil)
}

// Called only when a panic is acceptable and unexpected.
function must_get_type_info(rt: reflect::Type) -> &TypeInfo {
    let (t, err) = get_type_info(user_type(rt))
    if err != nil {
        panic("getTypeInfo: " + err.error())
    }
    return t
}

// GobEncoder is the interface describing data that provides its own
// representation for encoding values for transmission to a GobDecoder.
// A type that implements GobEncoder and GobDecoder has complete
// control over the representation of its data and may therefore
// contain things such as private fields, channels, and functions,
// which are not usually transmissible in gob streams.
// Note: Since gobs can be stored permanently, it is good design
// to guarantee the encoding used by a GobEncoder is stable as the
// software evolves. For instance, it might make sense for GobEncode
// to include a version number in the encoding.
export interface GobEncoder {
    function gob_encode() -> ([byte], Error)
}

// GobDecoder is the interface describing data that provides its own
// routine for decoding transmitted values sent by a GobEncoder.
export interface GobDecoder {
    function gob_decode(_: [byte]) -> Error
}

let mutable name_to_concrete_type: sync::Map

let mutable concrete_type_to_name: sync::Map

// register_name is like `register` but uses the provided name rather than the
// type's default.
export function register_name(name: string, value: any) {
    if name == "" {
        panic("attempt to register empty name")
    }
    let ut = user_type(reflect::type_of(value))
    {
        let (t, dup) = name_to_concrete_type.load_or_store(name, reflect::type_of(value))
        if dup and t != ut.user {
            panic(fmt::sprintf("gob: registering duplicate types for %q: %s != %s", name, t, ut.user))
        }
    }
    {
        let (n, dup) = concrete_type_to_name.load_or_store(ut.base, name)
        if dup and n != name {
            name_to_concrete_type.delete(name)
            panic(fmt::sprintf("gob: registering duplicate names for %s: %q != %q", ut.user, n, name))
        }
    }
}

// register records a type, identified by a value for that type, under its
// internal type name. That name will identify the concrete type of a value
// sent or received as an interface variable. Only types that will be
// transferred as implementations of interface values need to be registered.
// Expecting to be used only during initialization, it panics if the mapping
// between types and names is not a bijection.
export function register(value: any) {
    let mutable rt = reflect::type_of(value)
    let mutable name = rt.string()
    let mutable star = ""
    if rt.name() == "" {
        {
            let pt = rt
            if pt.kind() == reflect::POINTER {
                star = "*"
                rt = pt
            }
        }
    }
    if rt.name() != "" {
        if rt.pkg_path() == "" {
            name = star + rt.name()
        } else {
            name = star + rt.pkg_path() + "." + rt.name()
        }
    }
    register_name(name, value)
}

function register_basics() {
    register(0 as integer)
    register(0 as int8)
    register(0 as int16)
    register(0 as int32)
    register(0 as int64)
    register(0 as uint)
    register(0 as uint8)
    register(0 as uint16)
    register(0 as uint32)
    register(0 as uint64)
    register(0 as float32)
    register(0 as float)
    register(0i as complex32)
    register(0i as complex64)
    register(0 as uintptr)
    register(false)
    register("")
    register(nil as [byte])
    register(nil as [integer])
    register(nil as [int8])
    register(nil as [int16])
    register(nil as [int32])
    register(nil as [int64])
    register(nil as [uint])
    register(nil as [uint8])
    register(nil as [uint16])
    register(nil as [uint32])
    register(nil as [uint64])
    register(nil as [float32])
    register(nil as [float])
    register(nil as [complex32])
    register(nil as [complex64])
    register(nil as [uintptr])
    register(nil as [boolean])
    register(nil as [string])
}

function init() {
    type_info_map.store(type_info_map_init)
    type_info_map_init = nil
}
