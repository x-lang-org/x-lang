// X standard library: runtime type metadata descriptors (module typeinfox)
//
// Models core/std::mem::type_info descriptors.  X values are dynamically
// tagged; the descriptors here provide named kinds, ABI tags, field ids,
// type ids and small constructors that client code can use to represent
// type-information queries without compiler intrinsics.

module typeinfox

choice TypeKind {
    array,
    bool_kind,
    char_kind,
    dyn_trait,
    enum_kind,
    float_kind,
    fn_ptr,
    int_kind,
    other,
    pointer,
    reference,
    slice,
    str_kind,
    struct_kind,
    tuple,
    union_kind,
}

choice Abi {
    extern_c,
    extern_rust,
    named(value: string),
}

choice Generic {
    const_param(value: integer),
    lifetime_param(value: string),
    type_param(value: string),
}

interface ArrayDescriptor {
}

interface BoolDescriptor {
}

interface CharDescriptor {
}

interface ConstDescriptor {
}

interface DynTraitDescriptor {
}

interface DynTraitPredicateDescriptor {
}

interface EnumDescriptor {
}

interface FieldDescriptor {
}

interface FloatDescriptor {
}

interface IntDescriptor {
}

interface LifetimeDescriptor {
}

interface PointerDescriptor {
}

interface ReferenceDescriptor {
}

interface SliceDescriptor {
}

interface StrDescriptor {
}

interface StructDescriptor {
}

interface TraitDescriptor {
}

interface TupleDescriptor {
}

interface UnionDescriptor {
}

interface VariantDescriptor {
}

interface GenericTypeDescriptor {
}

record FieldId {
    field_name: string,
    field_offset: integer,
    field_type_id: integer,
}

record FnPtrInfo {
    is_splatted: boolean,
}

record TraitImpl {
    vtable: integer,
}

record Type {
    type_name: string,
    kind: TypeKind,
    size: integer,
}

function typeinfox_typekind_array() -> TypeKind { return TypeKind.array }
function typeinfox_typekind_bool() -> TypeKind { return TypeKind.bool_kind }
function typeinfox_typekind_char() -> TypeKind { return TypeKind.char_kind }
function typeinfox_typekind_dyn_trait() -> TypeKind { return TypeKind.dyn_trait }
function typeinfox_typekind_enum() -> TypeKind { return TypeKind.enum_kind }
function typeinfox_typekind_float() -> TypeKind { return TypeKind.float_kind }
function typeinfox_typekind_fn_ptr() -> TypeKind { return TypeKind.fn_ptr }
function typeinfox_typekind_int() -> TypeKind { return TypeKind.int_kind }
function typeinfox_typekind_other() -> TypeKind { return TypeKind.other }
function typeinfox_typekind_pointer() -> TypeKind { return TypeKind.pointer }
function typeinfox_typekind_reference() -> TypeKind { return TypeKind.reference }
function typeinfox_typekind_slice() -> TypeKind { return TypeKind.slice }
function typeinfox_typekind_str() -> TypeKind { return TypeKind.str_kind }
function typeinfox_typekind_struct() -> TypeKind { return TypeKind.struct_kind }
function typeinfox_typekind_tuple() -> TypeKind { return TypeKind.tuple }
function typeinfox_typekind_union() -> TypeKind { return TypeKind.union_kind }

function typeinfox_abi_extern_c() -> Abi { return Abi.extern_c }
function typeinfox_abi_extern_rust() -> Abi { return Abi.extern_rust }
function typeinfox_abi_named(name: string) -> Abi { return Abi.named(value: name) }

function typeinfox_generic_const(value: integer) -> Generic {
    return Generic.const_param(value: value)
}

function typeinfox_generic_lifetime(name: string) -> Generic {
    return Generic.lifetime_param(value: name)
}

function typeinfox_generic_type(name: string) -> Generic {
    return Generic.type_param(value: name)
}

function typeinfox_fieldid_new(field_name: string, field_offset: integer, field_type_id: integer) -> FieldId {
    return FieldId(field_name: field_name, field_offset: field_offset, field_type_id: field_type_id)
}

function typeinfox_fieldid_name(id: FieldId) -> string { return id.field_name }
function typeinfox_fieldid_offset(id: FieldId) -> integer { return id.field_offset }
function typeinfox_fieldid_type_id(id: FieldId) -> integer { return id.field_type_id }

function typeinfox_fnptr_new(is_splatted: boolean) -> FnPtrInfo {
    return FnPtrInfo(is_splatted: is_splatted)
}

function typeinfox_fnptr_splatted(value: FnPtrInfo) -> boolean {
    return value.is_splatted
}

function typeinfox_traitimpl_new(vtable: integer) -> TraitImpl {
    return TraitImpl(vtable: vtable)
}

function typeinfox_traitimpl_get_vtable(value: TraitImpl) -> integer {
    return value.vtable
}

function typeinfox_type_of(type_name: string, kind: TypeKind, size: integer) -> Type {
    return Type(type_name: type_name, kind: kind, size: size)
}

function typeinfox_type_name(value: Type) -> string { return value.type_name }
function typeinfox_type_kind(value: Type) -> TypeKind { return value.kind }
function typeinfox_type_size(value: Type) -> integer { return value.size }
