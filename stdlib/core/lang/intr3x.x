// X standard library: compiler-intrinsic helpers and fallback interfaces (module intr3x)
//
// Runtime helpers for the remaining core/std::intrinsics names: type ids,
// constant-evaluation selection, contract checks, va_list access, volatile
// pointer access, GPU/offload no-op wrappers, fallback trait interfaces and
// scalable-tuple helpers.  Arithmetic/simd/pointer intrinsics map to the
// real int128/intops/simd/ptrx functions instead.

module intr3x

import bytes
import errors
import typeinfox

record TypeId {
    type_name: string,
    type_size: integer,
    signed_type: boolean,
    field_names: [string],
    variant_names: [string],
}

record VaList {
    values: [integer],
    index: [integer],
}

record SseTuple2 {
    first: integer,
    second: integer,
}

record SseTuple3 {
    first: integer,
    second: integer,
    third: integer,
}

record SseTuple4 {
    first: integer,
    second: integer,
    third: integer,
    fourth: integer,
}

interface CarryingMulAdd {
    function carrying_mul_add(self) -> Self,
}

interface CarrylessMul {
    function carryless_mul(self) -> Self,
}

interface DisjointBitOr {
    function disjoint_bitor(self) -> Self,
}

interface FunnelShift {
    function unchecked_funnel_shl(self) -> Self,
}

interface SimdAlign {
}

interface StdFloat {
}

// Rust's assert_* intrinsics are compile-time validity checks on T.  X erases
// generic type arguments and has no uninhabited types or uninitialized raw
// value representation, so there is no runtime type property to inspect here.
// The optional condition lets a caller supply the already-checked validity
// fact; when it is false the check traps through the normal runtime failure
// path, while the default keeps the zero-argument Rust-compatible call valid.
function intr3x_assert_inhabited<T>(condition: boolean = true) {
    if not condition then {
        errors.panic("intr3x.assert_inhabited: type is not inhabited")
    }
}

function intr3x_assert_mem_uninitialized_valid<T>(condition: boolean = true) {
    if not condition then {
        errors.panic("intr3x.assert_mem_uninitialized_valid: type does not permit uninitialized memory")
    }
}

function intr3x_assert_zero_valid<T>(condition: boolean = true) {
    if not condition then {
        errors.panic("intr3x.assert_zero_valid: all-zero bit pattern is invalid for type")
    }
}

// Rust const_allocate allocates `size` zeroed bytes (a const block of memory).
// bytes.new(size) only reserves capacity, so fill the visible length as well.
function intr3x_const_allocate<T>(size: integer) -> Bytes {
    if size < 0 then { errors.panic("intr3x.const_allocate: size must not be negative") }
    let data = bytes.new(size)
    if size > 0 then {
        bytes.append_byte_times(data, 0, size)
    }
    return data
}

// const_allocate returns a GC-managed zeroed Bytes allocation.  Releasing the
// allocation clears the handle so its observable length becomes zero and no
// contents remain reachable; actual memory reclamation is handled by the GC.
function intr3x_const_deallocate<T>(data: Bytes) {
    bytes.clear(data)
}

function intr3x_const_eval_select<T>(condition: boolean, constant_path: function() -> T, runtime_path: function() -> T) -> T {
    if condition then { return constant_path() }
    return runtime_path()
}

function intr3x_const_make_global<T>(value: T) -> T {
    return value
}

function intr3x_contract_check_requires(condition: boolean) {
    if not condition then { errors.panic("contract requires failed") }
}

function intr3x_contract_check_ensures(condition: boolean) {
    if not condition then { errors.panic("contract ensures failed") }
}

function intr3x_non_exhaustive() -> boolean {
    return false
}

function intr3x_offload<T>(action: function() -> T) -> T {
    return action()
}

function intr3x_return_address() -> string {
    let (status, payload) = _runtime_backtrace_capture(0)
    if status == 0 and payload.length() > 0 then {
        return payload[0]
    }
    return "<return address unavailable>"
}

function intr3x_size_of_type_id<T>() -> integer {
    return 8
}

function intr3x_type_id_of<T>(type_name: string, type_size: integer, signed_type: boolean) -> TypeId {
    let mutable fields: [string] = []
    let mutable variants: [string] = []
    return TypeId(type_name: type_name, type_size: type_size, signed_type: signed_type, field_names: fields, variant_names: variants)
}

function intr3x_type_id<T>(type_name: string) -> TypeId {
    return intr3x_type_id_of(type_name, 8, false)
}

function intr3x_type_name(id: TypeId) -> string {
    return id.type_name
}

function intr3x_runtime_type_name<T>(value: T) -> string {
    if value is integer then { return "integer" }
    if value is float then { return "float" }
    if value is boolean then { return "boolean" }
    if value is string then { return "string" }
    if value is character then { return "character" }
    return "x-value"
}

function intr3x_type_name_of_val<T>(value: T) -> string {
    return intr3x_runtime_type_name(value)
}

function intr3x_type_of<T>(value: T) -> TypeId {
    let name = intr3x_runtime_type_name(value)
    if name == "integer" then {
        return intr3x_type_id_of(name, 8, true)
    }
    if name == "float" then {
        return intr3x_type_id_of(name, 8, false)
    }
    if name == "boolean" then {
        return intr3x_type_id_of(name, 1, false)
    }
    if name == "character" then {
        return intr3x_type_id_of(name, 4, false)
    }
    if name == "string" then {
        return intr3x_type_id_of(name, 16, false)
    }
    return intr3x_type_id_of(name, 8, false)
}

function intr3x_type_id_eq(first: TypeId, second: TypeId) -> boolean {
    return first.type_name == second.type_name and first.type_size == second.type_size
}

function intr3x_type_id_is_signed(id: TypeId) -> boolean { return id.signed_type }
function intr3x_type_id_fields(id: TypeId) -> [string] { return id.field_names }
function intr3x_type_id_variants(id: TypeId) -> [string] { return id.variant_names }
function intr3x_type_id_generics(id: TypeId) -> integer { return 0 }
function intr3x_type_id_field(id: TypeId, index: integer) -> string {
    if index < 0 or index >= id.field_names.length() then { return "" }
    return id.field_names[index]
}
function intr3x_type_id_info(id: TypeId) -> TypeId { return id }
function intr3x_type_id_vtable(id: TypeId) -> integer { return 0 }
function intr3x_type_id_is_signed_type(id: TypeId) -> boolean { return id.signed_type }
function intr3x_type_id_fields_count(id: TypeId) -> integer { return id.field_names.length() }

function intr3x_va_new(values: [integer]) -> VaList {
    let mutable index: [integer] = [0]
    return VaList(values: values, index: index)
}

function intr3x_va_arg(list: VaList) -> Option<integer> {
    let mutable idx = list.index
    let current = idx[0]
    if current >= list.values.length() then { return Option.none }
    idx[0] = current + 1
    return Option.some(value: list.values[current])
}

function intr3x_va_copy(list: VaList) -> VaList {
    let mutable index: [integer] = [list.index[0]]
    return VaList(values: list.values, index: index)
}

// Ends a va_list traversal: marks the list exhausted so further va_arg calls
// return none.  The values array is shared and remains readable for va_copy.
function intr3x_va_end(list: VaList) {
    let mutable index = list.index
    index[0] = list.values.length()
}

function intr3x_sve_tuple_create2(first: integer, second: integer) -> SseTuple2 {
    return SseTuple2(first: first, second: second)
}

function intr3x_sve_tuple_create3(first: integer, second: integer, third: integer) -> SseTuple3 {
    return SseTuple3(first: first, second: second, third: third)
}

function intr3x_sve_tuple_create4(first: integer, second: integer, third: integer, fourth: integer) -> SseTuple4 {
    return SseTuple4(first: first, second: second, third: third, fourth: fourth)
}

function intr3x_sve_tuple_get(tuple: SseTuple2, index: integer) -> integer {
    if index == 0 then { return tuple.first }
    return tuple.second
}

function intr3x_sve_tuple_set(tuple: SseTuple2, index: integer, value: integer) -> SseTuple2 {
    if index == 0 then { return SseTuple2(first: value, second: tuple.second) }
    return SseTuple2(first: tuple.first, second: value)
}

function intr3x_simd_align_vector() -> integer { return 0 }
