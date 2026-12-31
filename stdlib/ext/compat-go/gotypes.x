// X standard library: Go type system model (module gotypes)
//
// Implements the public data model of Go's go/types package: Basic kinds and
// flags, composite type constructors (Array, Slice, Struct, Pointer, Tuple,
// Signature, Interface, Map, Chan, Named, Alias, TypeParam, Union, Term),
// packages, scopes and objects (Const, Var, Func, TypeName, PkgName, Label,
// Builtin, Nil), TypeAndValue/Info records, Sizes, Standard sizes and type
// identity/assignability helpers.

module gotypes

import errors
import gotoken
import strings
import unicode
import unicode_casetables
import unicode_tables

alias GoTypeKind = integer
alias GoBasicKind = integer
alias GoBasicInfo = integer
alias GoChanDir = integer
alias GoSelectionKind = integer
alias GoVarKind = integer
alias GoType = GoTypeNode
alias GoObject = GoTypeObject
alias GoObjKind = integer

constant GOTYPES_INVALID = 0
constant GOTYPES_BOOL = 1
constant GOTYPES_INT = 2
constant GOTYPES_INT8 = 3
constant GOTYPES_INT16 = 4
constant GOTYPES_INT32 = 5
constant GOTYPES_INT64 = 6
constant GOTYPES_UINT = 7
constant GOTYPES_UINT8 = 8
constant GOTYPES_UINT16 = 9
constant GOTYPES_UINT32 = 10
constant GOTYPES_UINT64 = 11
constant GOTYPES_UINTPTR = 12
constant GOTYPES_FLOAT32 = 13
constant GOTYPES_FLOAT64 = 14
constant GOTYPES_COMPLEX64 = 15
constant GOTYPES_COMPLEX128 = 16
constant GOTYPES_STRING = 17
constant GOTYPES_UNSAFE_POINTER = 18
constant GOTYPES_UNTYPED_BOOL = 19
constant GOTYPES_UNTYPED_INT = 20
constant GOTYPES_UNTYPED_RUNE = 21
constant GOTYPES_UNTYPED_FLOAT = 22
constant GOTYPES_UNTYPED_COMPLEX = 23
constant GOTYPES_UNTYPED_STRING = 24
constant GOTYPES_UNTYPED_NIL = 25
constant GOTYPES_BYTE = 8
constant GOTYPES_RUNE = 5

constant GOTYPES_IS_BOOLEAN = 1
constant GOTYPES_IS_INTEGER = 2
constant GOTYPES_IS_UNSIGNED = 4
constant GOTYPES_IS_FLOAT = 8
constant GOTYPES_IS_COMPLEX = 16
constant GOTYPES_IS_STRING = 32
constant GOTYPES_IS_UNTYPED = 64
constant GOTYPES_IS_ORDERED = 2 + 8 + 32
constant GOTYPES_IS_NUMERIC = 2 + 8 + 16
constant GOTYPES_IS_CONST_TYPE = 1 + 2 + 8 + 16 + 32

constant GOTYPES_SEND_RECV = 0
constant GOTYPES_SEND_ONLY = 1
constant GOTYPES_RECV_ONLY = 2

constant GOTYPES_FIELD_VAL = 0
constant GOTYPES_METHOD_VAL = 1
constant GOTYPES_METHOD_EXPR = 2

constant GOTYPES_FIELD_VAR = 0
constant GOTYPES_RECV_VAR = 1
constant GOTYPES_PARAM_VAR = 2
constant GOTYPES_RESULT_VAR = 3
constant GOTYPES_LOCAL_VAR = 4
constant GOTYPES_PACKAGE_VAR = 5

constant GOTYPES_BAD_OBJ = 0
constant GOTYPES_PKG_OBJ = 1
constant GOTYPES_CON_OBJ = 2
constant GOTYPES_TYPE_OBJ = 3
constant GOTYPES_VAR_OBJ = 4
constant GOTYPES_FUNC_OBJ = 5
constant GOTYPES_LABEL_OBJ = 6
constant GOTYPES_BUILTIN_OBJ = 7
constant GOTYPES_NIL_OBJ = 8


record GoBasicType {
    kind: integer,
    info: integer,
    name: string,
}

record GoArrayType {
    len: integer,
    elem: GoTypeNode,
}

record GoSliceType {
    elem: GoTypeNode,
}

record GoStructField {
    name: string,
    type_node: GoTypeNode,
    tag: string,
    embedded: boolean,
    offset: integer,
    exported: boolean,
}

record GoStructType {
    fields: [GoStructField],
}

record GoPointerType {
    elem: GoTypeNode,
}

record GoTupleType {
    vars: [GoTypeNode],
}

record GoSignatureType {
    recv: Option<GoTypeNode>,
    params: GoTypeNode,
    results: GoTypeNode,
    variadic: boolean,
    type_params: Option<GoTypeNode>,
    recv_type_params: Option<GoTypeNode>,
}

record GoInterfaceMethod {
    name: string,
    type_node: GoTypeNode,
    exported: boolean,
}

record GoInterfaceType {
    methods: [GoInterfaceMethod],
    embeddeds: [GoTypeNode],
    complete: boolean,
    implicit: boolean,
}

record GoMapType {
    key: GoTypeNode,
    elem: GoTypeNode,
}

record GoChanType {
    dir: integer,
    elem: GoTypeNode,
}

record GoNamedType {
    obj: Option<GoTypeObject>,
    underlying: GoTypeNode,
    methods: [GoTypeNode],
    type_params: Option<GoTypeNode>,
    type_args: Option<GoTypeNode>,
    origin: Option<GoTypeNode>,
}

record GoAliasType {
    obj: Option<GoTypeObject>,
    rhs: GoTypeNode,
    type_params: Option<GoTypeNode>,
    type_args: Option<GoTypeNode>,
}

record GoTypeParamType {
    obj: Option<GoTypeObject>,
    constraint: GoTypeNode,
    index: integer,
}

record GoTerm {
    tilde: boolean,
    type_node: GoTypeNode,
}

record GoUnionType {
    terms: [GoTerm],
}

record GoTypeList {
    types: [GoTypeNode],
}

record GoTypeNode {
    kind: integer,
    basic: GoBasicType,
    array: Option<GoArrayType>,
    slice: Option<GoSliceType>,
    struct_type: Option<GoStructType>,
    pointer: Option<GoPointerType>,
    tuple: Option<GoTupleType>,
    signature: Option<GoSignatureType>,
    interface: Option<GoInterfaceType>,
    map_type: Option<GoMapType>,
    chan_type: Option<GoChanType>,
    named: Option<GoNamedType>,
    alias: Option<GoAliasType>,
    type_param: Option<GoTypeParamType>,
    union: Option<GoUnionType>,
}

function gotypes_array_of(t: GoTypeNode) -> GoArrayType {
    let empty = GoArrayType(len: 0, elem: gotypes_basic(0))
    when t.array is {
        Option.some(value: v) => { return v }
        Option.none => { return empty }
    }
}

function gotypes_slice_of(t: GoTypeNode) -> GoSliceType {
    let empty = GoSliceType(elem: gotypes_basic(0))
    when t.slice is {
        Option.some(value: v) => { return v }
        Option.none => { return empty }
    }
}

function gotypes_struct_type_of(t: GoTypeNode) -> GoStructType {
    let empty = GoStructType(fields: [])
    when t.struct_type is {
        Option.some(value: v) => { return v }
        Option.none => { return empty }
    }
}

function gotypes_pointer_of(t: GoTypeNode) -> GoPointerType {
    let empty = GoPointerType(elem: gotypes_basic(0))
    when t.pointer is {
        Option.some(value: v) => { return v }
        Option.none => { return empty }
    }
}

function gotypes_tuple_of(t: GoTypeNode) -> GoTupleType {
    let empty = GoTupleType(vars: [])
    when t.tuple is {
        Option.some(value: v) => { return v }
        Option.none => { return empty }
    }
}

function gotypes_signature_of(t: GoTypeNode) -> GoSignatureType {
    let empty = GoSignatureType(recv: Option.none, params: gotypes_basic(0), results: gotypes_basic(0), variadic: false, type_params: Option.none, recv_type_params: Option.none)
    when t.signature is {
        Option.some(value: v) => { return v }
        Option.none => { return empty }
    }
}

function gotypes_interface_of(t: GoTypeNode) -> GoInterfaceType {
    let empty = GoInterfaceType(methods: [], embeddeds: [], complete: true, implicit: false)
    when t.interface is {
        Option.some(value: v) => { return v }
        Option.none => { return empty }
    }
}

function gotypes_map_type_of(t: GoTypeNode) -> GoMapType {
    let empty = GoMapType(key: gotypes_basic(0), elem: gotypes_basic(0))
    when t.map_type is {
        Option.some(value: v) => { return v }
        Option.none => { return empty }
    }
}

function gotypes_chan_type_of(t: GoTypeNode) -> GoChanType {
    let empty = GoChanType(dir: 0, elem: gotypes_basic(0))
    when t.chan_type is {
        Option.some(value: v) => { return v }
        Option.none => { return empty }
    }
}

function gotypes_named_of(t: GoTypeNode) -> GoNamedType {
    let empty = GoNamedType(obj: Option.none, underlying: gotypes_basic(0), methods: [], type_params: Option.none, type_args: Option.none, origin: Option.none)
    when t.named is {
        Option.some(value: v) => { return v }
        Option.none => { return empty }
    }
}

function gotypes_alias_of(t: GoTypeNode) -> GoAliasType {
    let empty = GoAliasType(obj: Option.none, rhs: gotypes_basic(0), type_params: Option.none, type_args: Option.none)
    when t.alias is {
        Option.some(value: v) => { return v }
        Option.none => { return empty }
    }
}

function gotypes_type_param_of(t: GoTypeNode) -> GoTypeParamType {
    let empty = GoTypeParamType(obj: Option.none, constraint: gotypes_basic(0), index: 0)
    when t.type_param is {
        Option.some(value: v) => { return v }
        Option.none => { return empty }
    }
}

function gotypes_union_of(t: GoTypeNode) -> GoUnionType {
    let empty = GoUnionType(terms: [])
    when t.union is {
        Option.some(value: v) => { return v }
        Option.none => { return empty }
    }
}

record GoTypeObject {
    kind: integer,
    name: string,
    pos: integer,
    pkg: Option<GoTypePackage>,
    type_node: GoTypeNode,
    exported: boolean,
    id: string,
    val: string,
    embedded: boolean,
    anonymous: boolean,
    is_alias: boolean,
    is_field: boolean,
    var_kind: integer,
    scope: Option<GoTypeScope>,
}

record GoScopeEntry {
    name: string,
    obj: GoTypeObject,
}

record GoTypeScope {
    parent: Option<GoTypeScope>,
    children: [GoTypeScope],
    objects: [GoScopeEntry],
    start: integer,
    end: integer,
    comment: string,
    is_function: boolean,
}

record GoTypePackage {
    path: string,
    name: string,
    scope: GoTypeScope,
    imports: [GoTypePackage],
    complete: boolean,
    fake: boolean,
    go_version: string,
}

record GoTypeAndValueEntry {
    expr: string,
    type_node: GoTypeNode,
    value: string,
    has_ok: boolean,
    is_type: boolean,
    is_builtin: boolean,
    addressable: boolean,
    is_nil: boolean,
}

record GoTypeInfo {
    file_versions: [GoTypeAndValueEntry],
    types: [GoTypeAndValueEntry],
    defs: [GoTypeObject],
    uses: [GoTypeObject],
    implicits: [GoTypeObject],
    scopes: [GoTypeScope],
    init_order: [string],
    selections: [GoTypeSelection],
    instances: [GoTypeInstance],
}

record GoTypeSelection {
    kind: integer,
    recv: GoTypeNode,
    obj: Option<GoTypeObject>,
    index: [integer],
    indirect: boolean,
}

record GoTypeInstance {
    type_node: GoTypeNode,
    type_args: GoTypeNode,
}

record GoTypePackageName {
    name: string,
    imported: GoTypePackage,
}

record GoTypeLabel {
    name: string,
    pos: integer,
}

record GoTypeBuiltin {
    name: string,
    id: string,
}

record GoTypeInitializer {
    lhs: [GoTypeObject],
    rhs: string,
}

record GoTypeArgumentError {
    index: integer,
    err: string,
}

record GoTypeError {
    fset: integer,
    pos: integer,
    msg: string,
    soft: boolean,
}

record GoTypeConfig {
    context: Option<GoTypeContext>,
    importer: integer,
    ignore_func_bodies: boolean,
    sizes: GoTypeSizes,
    disable_unused_import_check: boolean,
    fake_import_c: boolean,
    error_handler: integer,
    go_version: string,
}

record GoTypeContext {
    id: integer,
}

record GoTypeSizes {
    word_size: integer,
    max_align: integer,
}

record GoTypeChecker {
    config: GoTypeConfig,
    info: GoTypeInfo,
    package: Option<GoTypePackage>,
    files: [string],
}

record GoTypeMethodSetEntry {
    obj: Option<GoTypeObject>,
    index: [integer],
    indirect: boolean,
}


function gotypes_basic(kind: integer) -> GoTypeNode {
    let names: [string] = ["invalid", "bool", "int", "int8", "int16", "int32", "int64", "uint", "uint8", "uint16", "uint32", "uint64", "uintptr", "float32", "float64", "complex64", "complex128", "string", "unsafe.Pointer", "untyped bool", "untyped int", "untyped rune", "untyped float", "untyped complex", "untyped string", "untyped nil"]
    let infos: [integer] = [0, 1, 2, 2, 2, 2, 2, 6, 6, 6, 6, 6, 6, 8, 8, 16, 16, 32, 0, 65, 66, 66, 72, 80, 96, 64]
    let mutable name = ""
    let mutable info = 0
    if kind >= 0 and kind < names.length() then {
        name = names[kind]
        info = infos[kind]
    }
    return gotypes_node(0, GoBasicType(kind: kind, info: info, name: name))
}

function gotypes_node(kind: integer, basic: GoBasicType) -> GoTypeNode {
    if kind == 0 then {
        return GoTypeNode(kind: 0, basic: basic, array: Option.none, slice: Option.none, struct_type: Option.none, pointer: Option.none, tuple: Option.none, signature: Option.none, interface: Option.none, map_type: Option.none, chan_type: Option.none, named: Option.none, alias: Option.none, type_param: Option.none, union: Option.none)
    }
    // non-basic nodes are built by the specific constructors below
    return GoTypeNode(kind: kind, basic: GoBasicType(kind: 0, info: 0, name: "invalid"), array: Option.none, slice: Option.none, struct_type: Option.none, pointer: Option.none, tuple: Option.none, signature: Option.none, interface: Option.none, map_type: Option.none, chan_type: Option.none, named: Option.none, alias: Option.none, type_param: Option.none, union: Option.none)
}

function gotypes_empty_node() -> GoTypeNode {
    return GoTypeNode(kind: 0, basic: GoBasicType(kind: 0, info: 0, name: "invalid"), array: Option.none, slice: Option.none, struct_type: Option.none, pointer: Option.none, tuple: Option.none, signature: Option.none, interface: Option.none, map_type: Option.none, chan_type: Option.none, named: Option.none, alias: Option.none, type_param: Option.none, union: Option.none)
}

function gotypes_new_array(len: integer, elem: GoTypeNode) -> GoTypeNode {
    let mutable n = gotypes_empty_node()
    n.kind = 1
    n.array = Option.some(value: GoArrayType(len: len, elem: elem))
    return n
}

function gotypes_new_slice(elem: GoTypeNode) -> GoTypeNode {
    let mutable n = gotypes_empty_node()
    n.kind = 2
    n.slice = Option.some(value: GoSliceType(elem: elem))
    return n
}

function gotypes_new_struct(fields: [GoStructField]) -> GoTypeNode {
    let mutable n = gotypes_empty_node()
    n.kind = 3
    n.struct_type = Option.some(value: GoStructType(fields: fields))
    return n
}

function gotypes_new_pointer(elem: GoTypeNode) -> GoTypeNode {
    let mutable n = gotypes_empty_node()
    n.kind = 4
    n.pointer = Option.some(value: GoPointerType(elem: elem))
    return n
}

function gotypes_new_tuple(vars: [GoTypeNode]) -> GoTypeNode {
    let mutable n = gotypes_empty_node()
    n.kind = 5
    n.tuple = Option.some(value: GoTupleType(vars: vars))
    return n
}

function gotypes_new_signature(recv: Option<GoTypeNode>, params: GoTypeNode, results: GoTypeNode, variadic: boolean) -> GoTypeNode {
    let mutable n = gotypes_empty_node()
    n.kind = 6
    n.signature = Option.some(value: GoSignatureType(recv: recv, params: params, results: results, variadic: variadic, type_params: Option.none, recv_type_params: Option.none))
    return n
}

function gotypes_new_interface_type(methods: [GoInterfaceMethod], embeddeds: [GoTypeNode]) -> GoTypeNode {
    let mutable n = gotypes_empty_node()
    n.kind = 7
    n.interface = Option.some(value: GoInterfaceType(methods: methods, embeddeds: embeddeds, complete: true, implicit: false))
    return n
}

function gotypes_new_map(key: GoTypeNode, elem: GoTypeNode) -> GoTypeNode {
    let mutable n = gotypes_empty_node()
    n.kind = 8
    n.map_type = Option.some(value: GoMapType(key: key, elem: elem))
    return n
}

function gotypes_new_chan(dir: integer, elem: GoTypeNode) -> GoTypeNode {
    let mutable n = gotypes_empty_node()
    n.kind = 9
    n.chan_type = Option.some(value: GoChanType(dir: dir, elem: elem))
    return n
}

function gotypes_new_named(obj: GoTypeObject, underlying: GoTypeNode) -> GoTypeNode {
    let mutable n = gotypes_empty_node()
    n.kind = 10
    n.named = Option.some(value: GoNamedType(obj: Option.some(value: obj), underlying: underlying, methods: [], type_params: Option.none, type_args: Option.none, origin: Option.none))
    return n
}

function gotypes_new_alias(obj: GoTypeObject, rhs: GoTypeNode) -> GoTypeNode {
    let mutable n = gotypes_empty_node()
    n.kind = 11
    n.alias = Option.some(value: GoAliasType(obj: Option.some(value: obj), rhs: rhs, type_params: Option.none, type_args: Option.none))
    return n
}

function gotypes_new_type_param(obj: GoTypeObject, constraint: GoTypeNode, index: integer) -> GoTypeNode {
    let mutable n = gotypes_empty_node()
    n.kind = 12
    n.type_param = Option.some(value: GoTypeParamType(obj: Option.some(value: obj), constraint: constraint, index: index))
    return n
}

function gotypes_new_union(terms: [GoTerm]) -> GoTypeNode {
    let mutable n = gotypes_empty_node()
    n.kind = 13
    n.union = Option.some(value: GoUnionType(terms: terms))
    return n
}

function gotypes_new_term(tilde: boolean, typ: GoTypeNode) -> GoTerm {
    return GoTerm(tilde: tilde, type_node: typ)
}

function gotypes_new_type_list(types: [GoTypeNode]) -> GoTypeList {
    return GoTypeList(types: types)
}

function gotypes_basic_info_string(kind: integer, info: integer) -> string {
    let mutable out = ""
    if (info & GOTYPES_IS_BOOLEAN) != 0 then { out = "is boolean" }
    if (info & GOTYPES_IS_INTEGER) != 0 then {
        if (info & GOTYPES_IS_UNSIGNED) != 0 then {
            let mutable t = "is unsigned integer"
            if out.length() > 0 then { t = "is integer, " + t }
            out = out + t
        } else {
            if out.length() > 0 then { out = out + ", " }
            out = out + "is integer"
        }
    }
    if (info & GOTYPES_IS_FLOAT) != 0 then {
        if out.length() > 0 then { out = out + ", " }
        out = out + "is float"
    }
    if (info & GOTYPES_IS_COMPLEX) != 0 then {
        if out.length() > 0 then { out = out + ", " }
        out = out + "is complex"
    }
    if (info & GOTYPES_IS_STRING) != 0 then {
        if out.length() > 0 then { out = out + ", " }
        out = out + "is string"
    }
    if (info & GOTYPES_IS_UNTYPED) != 0 then {
        if out.length() > 0 then { out = out + ", " }
        out = out + "is untyped"
    }
    return out
}


function gotypes_underlying(t: GoTypeNode) -> GoTypeNode {
    if t.kind == 10 then { return gotypes_named_of(t).underlying }
    if t.kind == 11 then { return gotypes_underlying(gotypes_alias_of(t).rhs) }
    if t.kind == 12 then { return gotypes_type_param_of(t).constraint }
    return t
}

function gotypes_type_string(t: GoTypeNode) -> string {
    if t.kind == 0 then { return t.basic.name }
    if t.kind == 1 then {
        let len_text = "{gotypes_array_of(t).len}"
        return "[" + len_text + "]" + gotypes_type_string(gotypes_array_of(t).elem)
    }
    if t.kind == 2 then { return "[]" + gotypes_type_string(gotypes_slice_of(t).elem) }
    if t.kind == 3 then {
        let mutable out = "struct{{"
        let mutable i = 0
        while i < gotypes_struct_type_of(t).fields.length() {
            if i > 0 then { out = out + "; " }
            let f = gotypes_struct_type_of(t).fields[i]
            if f.name.length() > 0 then { out = out + f.name + " " }
            out = out + gotypes_type_string(f.type_node)
            if f.tag.length() > 0 then { out = out + " " + f.tag }
            i += 1
        }
        return out + "}}"
    }
    if t.kind == 4 then { return "*" + gotypes_type_string(gotypes_pointer_of(t).elem) }
    if t.kind == 5 then {
        let mutable out = "("
        let mutable i = 0
        while i < gotypes_tuple_of(t).vars.length() {
            if i > 0 then { out = out + ", " }
            out = out + gotypes_type_string(gotypes_tuple_of(t).vars[i])
            i += 1
        }
        return out + ")"
    }
    if t.kind == 6 then {
        let mutable out = "func("
        let params = gotypes_signature_of(t).params
        let mutable i = 0
        while i < params.tuple.vars.length() {
            if i > 0 then { out = out + ", " }
            out = out + gotypes_type_string(params.tuple.vars[i])
            i += 1
        }
        out = out + ")"
        let results = gotypes_signature_of(t).results
        if results.tuple.vars.length() == 1 then {
            out = out + " " + gotypes_type_string(results.tuple.vars[0])
        } else if results.tuple.vars.length() > 1 then {
            out = out + " ("
            let mutable j = 0
            while j < results.tuple.vars.length() {
                if j > 0 then { out = out + ", " }
                out = out + gotypes_type_string(results.tuple.vars[j])
                j += 1
            }
            out = out + ")"
        }
        return out
    }
    if t.kind == 7 then {
        let mutable out = "interface{{"
        let mutable i = 0
        while i < gotypes_interface_of(t).methods.length() {
            if i > 0 then { out = out + "; " }
            out = out + gotypes_interface_of(t).methods[i].name + gotypes_type_string(gotypes_interface_of(t).methods[i].type_node)
            i += 1
        }
        return out + "}}"
    }
    if t.kind == 8 then { return "map[" + gotypes_type_string(gotypes_map_type_of(t).key) + "]" + gotypes_type_string(gotypes_map_type_of(t).elem) }
    if t.kind == 9 then {
        let mutable dir_text = "chan "
        if gotypes_chan_type_of(t).dir == GOTYPES_SEND_ONLY then { dir_text = "chan<- " }
        if gotypes_chan_type_of(t).dir == GOTYPES_RECV_ONLY then { dir_text = "<-chan " }
        return dir_text + gotypes_type_string(gotypes_chan_type_of(t).elem)
    }
    if t.kind == 10 then {
        when gotypes_named_of(t).obj is {
            Option.some(value: obj) => { return obj.name }
            Option.none => { return "named" }
        }
    }
    if t.kind == 11 then {
        when gotypes_alias_of(t).obj is {
            Option.some(value: obj) => { return obj.name }
            Option.none => { return gotypes_type_string(gotypes_alias_of(t).rhs) }
        }
    }
    if t.kind == 12 then {
        when gotypes_type_param_of(t).obj is {
            Option.some(value: obj) => { return obj.name }
            Option.none => { return "typeparam" }
        }
    }
    if t.kind == 13 then {
        let mutable out = ""
        let mutable i = 0
        while i < gotypes_union_of(t).terms.length() {
            if i > 0 then { out = out + " | " }
            if gotypes_union_of(t).terms[i].tilde then { out = out + "~" }
            out = out + gotypes_type_string(gotypes_union_of(t).terms[i].type_node)
            i += 1
        }
        return out
    }
    return "invalid type"
}

function gotypes_basic_kind(t: GoTypeNode) -> integer {
    return t.basic.kind
}

function gotypes_basic_info(t: GoTypeNode) -> integer {
    return t.basic.info
}

function gotypes_basic_name(t: GoTypeNode) -> string {
    return t.basic.name
}

function gotypes_identical(a: GoTypeNode, b: GoTypeNode) -> boolean {
    if a.kind != b.kind then { return false }
    if a.kind == 0 then { return a.basic.kind == b.basic.kind }
    if a.kind == 1 then { return gotypes_array_of(a).len == gotypes_array_of(b).len and gotypes_identical(gotypes_array_of(a).elem, gotypes_array_of(b).elem) }
    if a.kind == 2 then { return gotypes_identical(gotypes_slice_of(a).elem, gotypes_slice_of(b).elem) }
    if a.kind == 3 then {
        if gotypes_struct_type_of(a).fields.length() != gotypes_struct_type_of(b).fields.length() then { return false }
        let mutable i = 0
        while i < gotypes_struct_type_of(a).fields.length() {
            let fa = gotypes_struct_type_of(a).fields[i]
            let fb = gotypes_struct_type_of(b).fields[i]
            if fa.name != fb.name or fa.tag != fb.tag or fa.embedded != fb.embedded then { return false }
            if not gotypes_identical(fa.type_node, fb.type_node) then { return false }
            i += 1
        }
        return true
    }
    if a.kind == 4 then { return gotypes_identical(gotypes_pointer_of(a).elem, gotypes_pointer_of(b).elem) }
    if a.kind == 5 then {
        if gotypes_tuple_of(a).vars.length() != gotypes_tuple_of(b).vars.length() then { return false }
        let mutable i = 0
        while i < gotypes_tuple_of(a).vars.length() {
            if not gotypes_identical(gotypes_tuple_of(a).vars[i], gotypes_tuple_of(b).vars[i]) then { return false }
            i += 1
        }
        return true
    }
    if a.kind == 6 then {
        if gotypes_signature_of(a).variadic != gotypes_signature_of(b).variadic then { return false }
        return gotypes_identical(gotypes_signature_of(a).params, gotypes_signature_of(b).params) and gotypes_identical(gotypes_signature_of(a).results, gotypes_signature_of(b).results)
    }
    if a.kind == 7 then {
        if gotypes_interface_of(a).methods.length() != gotypes_interface_of(b).methods.length() then { return false }
        let mutable i = 0
        while i < gotypes_interface_of(a).methods.length() {
            if gotypes_interface_of(a).methods[i].name != gotypes_interface_of(b).methods[i].name then { return false }
            if not gotypes_identical(gotypes_interface_of(a).methods[i].type_node, gotypes_interface_of(b).methods[i].type_node) then { return false }
            i += 1
        }
        return true
    }
    if a.kind == 8 then { return gotypes_identical(gotypes_map_type_of(a).key, gotypes_map_type_of(b).key) and gotypes_identical(gotypes_map_type_of(a).elem, gotypes_map_type_of(b).elem) }
    if a.kind == 9 then { return gotypes_chan_type_of(a).dir == gotypes_chan_type_of(b).dir and gotypes_identical(gotypes_chan_type_of(a).elem, gotypes_chan_type_of(b).elem) }
    if a.kind == 10 then {
        when gotypes_named_of(a).obj is {
            Option.some(value: oa) => {
                when gotypes_named_of(b).obj is {
                    Option.some(value: ob) => { return oa.id == ob.id }
                    Option.none => { return false }
                }
            }
            Option.none => { return false }
        }
    }
    if a.kind == 11 then { return gotypes_identical(gotypes_alias_of(a).rhs, gotypes_alias_of(b).rhs) }
    if a.kind == 12 then { return false }
    if a.kind == 13 then {
        if gotypes_union_of(a).terms.length() != gotypes_union_of(b).terms.length() then { return false }
        let mutable i = 0
        while i < gotypes_union_of(a).terms.length() {
            if gotypes_union_of(a).terms[i].tilde != gotypes_union_of(b).terms[i].tilde then { return false }
            if not gotypes_identical(gotypes_union_of(a).terms[i].type_node, gotypes_union_of(b).terms[i].type_node) then { return false }
            i += 1
        }
        return true
    }
    return false
}

function gotypes_unalias(t: GoTypeNode) -> GoTypeNode {
    if t.kind == 11 then { return gotypes_unalias(gotypes_alias_of(t).rhs) }
    return t
}

function gotypes_comparable(t: GoTypeNode) -> boolean {
    let u = gotypes_underlying(t)
    if u.kind == 0 then {
        return u.basic.kind != GOTYPES_INVALID and u.basic.kind != GOTYPES_UNSAFE_POINTER and (u.basic.info & GOTYPES_IS_BOOLEAN + GOTYPES_IS_INTEGER + GOTYPES_IS_FLOAT + GOTYPES_IS_COMPLEX + GOTYPES_IS_STRING) != 0
    }
    if u.kind == 4 or u.kind == 9 then { return true }
    if u.kind == 1 then { return gotypes_comparable(gotypes_array_of(u).elem) }
    if u.kind == 3 then {
        let mutable i = 0
        while i < gotypes_struct_type_of(u).fields.length() {
            if not gotypes_comparable(gotypes_struct_type_of(u).fields[i].type_node) then { return false }
            i += 1
        }
        return true
    }
    if u.kind == 7 then { return true }
    return false
}

function gotypes_assignable_to(v: GoTypeNode, t: GoTypeNode) -> boolean {
    if gotypes_identical(v, t) then { return true }
    let uv = gotypes_underlying(v)
    let ut = gotypes_underlying(t)
    if v.kind == 0 and v.basic.kind == GOTYPES_UNTYPED_NIL then { return true }
    if v.kind == 0 and (v.basic.info & GOTYPES_IS_UNTYPED) != 0 then {
        if ut.kind == 0 then {
            if (v.basic.info & GOTYPES_IS_BOOLEAN) != 0 then { return (ut.basic.info & GOTYPES_IS_BOOLEAN) != 0 }
            if (v.basic.info & GOTYPES_IS_STRING) != 0 then { return (ut.basic.info & GOTYPES_IS_STRING) != 0 }
            if (v.basic.info & GOTYPES_IS_INTEGER) != 0 then { return (ut.basic.info & GOTYPES_IS_INTEGER) != 0 }
            if (v.basic.info & GOTYPES_IS_FLOAT) != 0 then { return (ut.basic.info & (GOTYPES_IS_FLOAT + GOTYPES_IS_COMPLEX)) != 0 }
            if (v.basic.info & GOTYPES_IS_COMPLEX) != 0 then { return (ut.basic.info & GOTYPES_IS_COMPLEX) != 0 }
        }
    }
    if uv.kind == 9 and ut.kind == 9 then {
        if gotypes_chan_type_of(uv).dir == gotypes_chan_type_of(ut).dir and gotypes_identical(gotypes_chan_type_of(uv).elem, gotypes_chan_type_of(ut).elem) then { return true }
        return v.kind == 10 or t.kind == 10
    }
    if uv.kind == 0 and ut.kind == 0 and uv.basic.kind == ut.basic.kind then { return true }
    return false
}

function gotypes_convertible_to(v: GoTypeNode, t: GoTypeNode) -> boolean {
    if gotypes_assignable_to(v, t) then { return true }
    let uv = gotypes_underlying(v)
    let ut = gotypes_underlying(t)
    if uv.kind == 0 and ut.kind == 0 then {
        if (uv.basic.info & (GOTYPES_IS_NUMERIC + GOTYPES_IS_STRING + GOTYPES_IS_BOOLEAN)) != 0 then {
            return true
        }
    }
    if uv.kind == 2 and ut.kind == 2 then {
        if gotypes_identical(gotypes_slice_of(uv).elem, gotypes_slice_of(ut).elem) then { return true }
    }
    if uv.kind == 0 and uv.basic.info & GOTYPES_IS_INTEGER != 0 and ut.kind == 0 and ut.basic.info & GOTYPES_IS_STRING != 0 then { return true }
    if uv.kind == 0 and uv.basic.info & GOTYPES_IS_STRING != 0 and ut.kind == 2 and gotypes_slice_of(ut).elem.kind == 0 and gotypes_slice_of(ut).elem.basic.kind == GOTYPES_BYTE then { return true }
    return false
}

function gotypes_implements(t: GoTypeNode, iface: GoTypeNode) -> boolean {
    let ui = gotypes_underlying(iface)
    if ui.kind != 7 then { return false }
    let mutable i = 0
    while i < ui.interface.methods.length() {
        let m = ui.interface.methods[i]
        let found = gotypes_lookup_method(t, m.name)
        when found is {
            Option.none => { return false }
            Option.some(value: mt) => {
                if not gotypes_identical(mt, m.type_node) then { return false }
            }
        }
        i += 1
    }
    return true
}

function gotypes_lookup_method(t: GoTypeNode, name: string) -> Option<GoTypeNode> {
    let mutable base = gotypes_underlying(t)
    if t.kind == 10 then {
        let mutable i = 0
        while i < gotypes_named_of(t).methods.length() {
            when gotypes_named_of(t).methods[i] is {
                Option.some(value: m) => {
                    let mname = gotypes_func_method_name(m)
                    if mname == name then { return Option.some(value: m) }
                }
                Option.none => { }
            }
            i += 1
        }
        return Option.none
    }
    if base.kind == 4 then {
        return gotypes_lookup_method(gotypes_pointer_of(base).elem, name)
    }
    return Option.none
}

function gotypes_func_method_name(m: GoTypeNode) -> string {
    when gotypes_named_of(m).obj is {
        Option.some(value: o) => { return o.name }
        Option.none => { return "" }
    }
}

function gotypes_lookup_field_or_method(t: GoTypeNode, name: string) -> Option<GoTypeNode> {
    let mutable base = gotypes_underlying(t)
    if base.kind == 4 then { base = gotypes_underlying(gotypes_pointer_of(base).elem) }
    if base.kind == 3 then {
        let mutable i = 0
        while i < gotypes_struct_type_of(base).fields.length() {
            if gotypes_struct_type_of(base).fields[i].name == name then {
                return Option.some(value: gotypes_struct_type_of(base).fields[i].type_node)
            }
            i += 1
        }
    }
    let m = gotypes_lookup_method(t, name)
    when m is {
        Option.some(value: mt) => { return Option.some(value: mt) }
        Option.none => { }
    }
    return Option.none
}

function gotypes_object_string(obj: GoTypeObject) -> string {
    return obj.name
}

function gotypes_object_type(obj: GoTypeObject) -> GoTypeNode {
    return obj.type_node
}

function gotypes_object_id(obj: GoTypeObject) -> string {
    return obj.id
}

function gotypes_object_exported(obj: GoTypeObject) -> boolean {
    return obj.exported
}

function gotypes_object_name(obj: GoTypeObject) -> string {
    return obj.name
}

function gotypes_object_pos(obj: GoTypeObject) -> integer {
    return obj.pos
}

function gotypes_object_parent(obj: GoTypeObject) -> Option<GoTypeScope> {
    return obj.scope
}

function gotypes_object_pkg(obj: GoTypeObject) -> Option<GoTypePackage> {
    return obj.pkg
}

function gotypes_new_var(kind: integer, pos: integer, pkg: Option<GoTypePackage>, name: string, typ: GoTypeNode) -> GoTypeObject {
    let mutable exported = false
    if name.length() > 0 then { exported = unicode.is_upper(name[0]) }
    return GoTypeObject(kind: GOTYPES_VAR_OBJ, name: name, pos: pos, pkg: pkg, type_node: typ, exported: exported, id: gotypes_id(name, pkg), val: "", embedded: false, anonymous: false, is_alias: false, is_field: kind == GOTYPES_FIELD_VAR, var_kind: kind, scope: Option.none)
}

function gotypes_new_const(pos: integer, pkg: Option<GoTypePackage>, name: string, typ: GoTypeNode, value: string) -> GoTypeObject {
    return GoTypeObject(kind: GOTYPES_CON_OBJ, name: name, pos: pos, pkg: pkg, type_node: typ, exported: false, id: gotypes_id(name, pkg), val: value, embedded: false, anonymous: false, is_alias: false, is_field: false, var_kind: 0, scope: Option.none)
}

function gotypes_new_type_name(pos: integer, pkg: Option<GoTypePackage>, name: string, typ: GoTypeNode, is_alias: boolean) -> GoTypeObject {
    return GoTypeObject(kind: GOTYPES_TYPE_OBJ, name: name, pos: pos, pkg: pkg, type_node: typ, exported: false, id: gotypes_id(name, pkg), val: "", embedded: false, anonymous: false, is_alias: is_alias, is_field: false, var_kind: 0, scope: Option.none)
}

function gotypes_new_func(pos: integer, pkg: Option<GoTypePackage>, name: string, sig: GoTypeNode) -> GoTypeObject {
    return GoTypeObject(kind: GOTYPES_FUNC_OBJ, name: name, pos: pos, pkg: pkg, type_node: sig, exported: false, id: gotypes_id(name, pkg), val: "", embedded: false, anonymous: false, is_alias: false, is_field: false, var_kind: 0, scope: Option.none)
}

function gotypes_new_pkg_name(pos: integer, pkg: Option<GoTypePackage>, name: string, imported: GoTypePackage) -> GoTypeObject {
    return GoTypeObject(kind: GOTYPES_PKG_OBJ, name: name, pos: pos, pkg: pkg, type_node: gotypes_basic(0), exported: false, id: gotypes_id(name, pkg), val: imported.path, embedded: false, anonymous: false, is_alias: false, is_field: false, var_kind: 0, scope: Option.none)
}

function gotypes_new_label(pos: integer, pkg: Option<GoTypePackage>, name: string) -> GoTypeObject {
    return GoTypeObject(kind: GOTYPES_LABEL_OBJ, name: name, pos: pos, pkg: pkg, type_node: gotypes_basic(0), exported: false, id: gotypes_id(name, pkg), val: "", embedded: false, anonymous: false, is_alias: false, is_field: false, var_kind: 0, scope: Option.none)
}

function gotypes_new_builtin(pos: integer, pkg: Option<GoTypePackage>, name: string) -> GoTypeObject {
    let sig = gotypes_new_signature(Option.none, gotypes_new_tuple([]), gotypes_new_tuple([]), false)
    return GoTypeObject(kind: GOTYPES_BUILTIN_OBJ, name: name, pos: pos, pkg: pkg, type_node: sig, exported: false, id: name, val: "", embedded: false, anonymous: false, is_alias: false, is_field: false, var_kind: 0, scope: Option.none)
}

function gotypes_new_nil(pos: integer, pkg: Option<GoTypePackage>, name: string) -> GoTypeObject {
    return GoTypeObject(kind: GOTYPES_NIL_OBJ, name: name, pos: pos, pkg: pkg, type_node: gotypes_basic(0), exported: false, id: name, val: "", embedded: false, anonymous: false, is_alias: false, is_field: false, var_kind: 0, scope: Option.none)
}

function gotypes_new_field(pos: integer, pkg: Option<GoTypePackage>, name: string, typ: GoTypeNode, embedded: boolean) -> GoTypeObject {
    let mutable obj = gotypes_new_var(GOTYPES_FIELD_VAR, pos, pkg, name, typ)
    obj.embedded = embedded
    return obj
}

function gotypes_new_param(pos: integer, pkg: Option<GoTypePackage>, name: string, typ: GoTypeNode) -> GoTypeObject {
    return gotypes_new_var(GOTYPES_PARAM_VAR, pos, pkg, name, typ)
}

function gotypes_new_package(path: string, name: string) -> GoTypePackage {
    return GoTypePackage(path: path, name: name, scope: GoTypeScope(parent: Option.none, children: [], objects: [], start: 0, end: 0, comment: "", is_function: false), imports: [], complete: false, fake: false, go_version: "")
}

function gotypes_new_scope(parent: Option<GoTypeScope>, is_function: boolean) -> GoTypeScope {
    return GoTypeScope(parent: parent, children: [], objects: [], start: 0, end: 0, comment: "", is_function: is_function)
}

function gotypes_scope_lookup(scope: GoTypeScope, name: string) -> Option<GoTypeObject> {
    let mutable i = 0
    while i < scope.objects.length() {
        if scope.objects[i].name == name then { return Option.some(value: scope.objects[i].obj) }
        i += 1
    }
    return Option.none
}

function gotypes_scope_lookup_parent(scope: GoTypeScope, name: string) -> Option<GoTypeObject> {
    when gotypes_scope_lookup(scope, name) is {
        Option.some(value: obj) => { return Option.some(value: obj) }
        Option.none => {
            when scope.parent is {
                Option.some(value: p) => { return gotypes_scope_lookup_parent(p, name) }
                Option.none => { return Option.none }
            }
        }
    }
}

function gotypes_scope_insert(mutable scope: GoTypeScope, obj: GoTypeObject) -> Option<GoTypeObject> {
    when gotypes_scope_lookup(scope, obj.name) is {
        Option.some(value: existing) => { return Option.some(value: existing) }
        Option.none => { scope.objects.push(GoScopeEntry(name: obj.name, obj: obj)) }
    }
    return Option.none
}

function gotypes_scope_names(scope: GoTypeScope) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < scope.objects.length() {
        out.push(scope.objects[i].name)
        i += 1
    }
    return out
}

function gotypes_scope_len(scope: GoTypeScope) -> integer {
    return scope.objects.length()
}

function gotypes_scope_contains(scope: GoTypeScope, pos: integer) -> boolean {
    return pos >= scope.start and pos <= scope.end
}

function gotypes_scope_string(scope: GoTypeScope) -> string {
    let mutable out = "scope {{"
    let mutable i = 0
    while i < scope.objects.length() {
        out = out + "\n\t" + scope.objects[i].name
        i += 1
    }
    return out + "\n}}"
}

function gotypes_id(name: string, pkg: Option<GoTypePackage>) -> string {
    when pkg is {
        Option.some(value: p) => {
            if p.path.length() > 0 then { return p.path + "." + name }
        }
        Option.none => { }
    }
    return name
}

// --- Package, scope, sizes, selection, method set and Info ---

function gotypes_package_complete(pkg: GoTypePackage) -> boolean {
    return pkg.complete
}

function gotypes_package_name(pkg: GoTypePackage) -> string {
    return pkg.name
}

function gotypes_package_path(pkg: GoTypePackage) -> string {
    return pkg.path
}

function gotypes_package_scope(pkg: GoTypePackage) -> GoTypeScope {
    return pkg.scope
}

function gotypes_package_imports(pkg: GoTypePackage) -> [GoTypePackage] {
    return pkg.imports
}

function gotypes_package_mark_complete(mutable pkg: GoTypePackage) {
    pkg.complete = true
}

function gotypes_package_set_name(mutable pkg: GoTypePackage, name: string) {
    pkg.name = name
}

function gotypes_package_set_imports(mutable pkg: GoTypePackage, imports: [GoTypePackage]) {
    pkg.imports = imports
}

function gotypes_package_string(pkg: GoTypePackage) -> string {
    return "package " + pkg.name + " (" + pkg.path + ")"
}

function gotypes_package_go_version(pkg: GoTypePackage) -> string {
    return pkg.go_version
}

function gotypes_align_up(offset: integer, alignment: integer) -> integer {
    if alignment <= 1 or offset <= 0 then { return offset }
    let remainder = offset % alignment
    if remainder == 0 then { return offset }
    return offset + (alignment - remainder)
}

function gotypes_sizes_sizeof(sizes: GoTypeSizes, typ: GoTypeNode) -> integer {
    let word = sizes.word_size
    if typ.kind == 0 then {
        if typ.basic.kind == GOTYPES_BOOL then { return 1 }
        if typ.basic.kind == GOTYPES_INT8 or typ.basic.kind == GOTYPES_UINT8 then { return 1 }
        if typ.basic.kind == GOTYPES_INT16 or typ.basic.kind == GOTYPES_UINT16 then { return 2 }
        if typ.basic.kind == GOTYPES_INT32 or typ.basic.kind == GOTYPES_UINT32 or typ.basic.kind == GOTYPES_FLOAT32 then { return 4 }
        if typ.basic.kind == GOTYPES_INT64 or typ.basic.kind == GOTYPES_UINT64 or typ.basic.kind == GOTYPES_FLOAT64 or typ.basic.kind == GOTYPES_COMPLEX64 then { return 8 }
        if typ.basic.kind == GOTYPES_COMPLEX128 then { return 16 }
        if typ.basic.kind == GOTYPES_STRING then { return 2 * word }
        return word
    }
    if typ.kind == 1 then {
        return gotypes_array_of(typ).len * gotypes_sizes_sizeof(sizes, gotypes_array_of(typ).elem)
    }
    if typ.kind == 2 or typ.kind == 4 or typ.kind == 8 or typ.kind == 9 or typ.kind == 6 then { return word }
    if typ.kind == 7 then { return 2 * word }
    if typ.kind == 3 then {
        let fields = gotypes_struct_type_of(typ).fields
        let mutable total = 0
        let mutable i = 0
        while i < fields.length() {
            let fa = gotypes_sizes_alignof(sizes, fields[i].type_node)
            total = gotypes_align_up(total, fa)
            total += gotypes_sizes_sizeof(sizes, fields[i].type_node)
            i += 1
        }
        let struct_align = gotypes_sizes_alignof(sizes, typ)
        return gotypes_align_up(total, struct_align)
    }
    return word
}

function gotypes_sizes_alignof(sizes: GoTypeSizes, typ: GoTypeNode) -> integer {
    let mutable align = sizes.word_size
    if typ.kind == 0 then {
        let bk = typ.basic.kind
        if bk == GOTYPES_BOOL or bk == GOTYPES_INT8 or bk == GOTYPES_UINT8 then {
            align = 1
        } else if bk == GOTYPES_INT16 or bk == GOTYPES_UINT16 then {
            align = 2
        } else if bk == GOTYPES_INT32 or bk == GOTYPES_UINT32 or bk == GOTYPES_FLOAT32 then {
            align = 4
        } else {
            align = sizes.word_size
        }
    } else if typ.kind == 1 then {
        align = gotypes_sizes_alignof(sizes, gotypes_array_of(typ).elem)
    } else if typ.kind == 3 then {
        align = 1
        let fields = gotypes_struct_type_of(typ).fields
        let mutable i = 0
        while i < fields.length() {
            let fa = gotypes_sizes_alignof(sizes, fields[i].type_node)
            if fa > align then { align = fa }
            i += 1
        }
    } else {
        align = sizes.word_size
    }
    if align < 1 then { align = 1 }
    if align > sizes.max_align then { align = sizes.max_align }
    return align
}

function gotypes_sizes_offsetsof(sizes: GoTypeSizes, typ: GoTypeNode) -> [integer] {
    let mutable out: [integer] = []
    if typ.kind != 3 then { return out }
    let fields = gotypes_struct_type_of(typ).fields
    let mutable offset = 0
    let mutable i = 0
    while i < fields.length() {
        let fa = gotypes_sizes_alignof(sizes, fields[i].type_node)
        offset = gotypes_align_up(offset, fa)
        out.push(offset)
        offset += gotypes_sizes_sizeof(sizes, fields[i].type_node)
        i += 1
    }
    return out
}

function gotypes_sizes_for(arch: string) -> GoTypeSizes {
    if arch == "386" or arch == "arm" then { return GoTypeSizes(word_size: 4, max_align: 4) }
    if arch == "wasm" then { return GoTypeSizes(word_size: 8, max_align: 8) }
    return GoTypeSizes(word_size: 8, max_align: 8)
}

function gotypes_new_context() -> GoTypeContext {
    return GoTypeContext(id: 1)
}

function gotypes_default_config() -> GoTypeConfig {
    return GoTypeConfig(context: Option.none, importer: 0, ignore_func_bodies: false, sizes: GoTypeSizes(word_size: 8, max_align: 8), disable_unused_import_check: false, fake_import_c: false, error_handler: 0, go_version: "go1.27")
}

function gotypes_new_checker(config: GoTypeConfig, info: GoTypeInfo) -> GoTypeChecker {
    return GoTypeChecker(config: config, info: info, package: Option.none, files: [])
}

function gotypes_new_info() -> GoTypeInfo {
    return GoTypeInfo(file_versions: [], types: [], defs: [], uses: [], implicits: [], scopes: [], init_order: [], selections: [], instances: [])
}

function gotypes_info_type_of(info: GoTypeInfo, expr: string) -> Option<GoTypeNode> {
    let mutable i = 0
    while i < info.types.length() {
        if info.types[i].expr == expr then { return Option.some(value: info.types[i].type_node) }
        i += 1
    }
    return Option.none
}

function gotypes_info_object_of(info: GoTypeInfo, expr: string) -> Option<GoTypeObject> {
    let mutable i = 0
    while i < info.defs.length() {
        if info.defs[i].name == expr then { return Option.some(value: info.defs[i]) }
        i += 1
    }
    i = 0
    while i < info.uses.length() {
        if info.uses[i].name == expr then { return Option.some(value: info.uses[i]) }
        i += 1
    }
    return Option.none
}

function gotypes_info_pkg_name_of(info: GoTypeInfo, expr: string) -> Option<GoTypeObject> {
    return gotypes_info_object_of(info, expr)
}

function gotypes_checker_files(checker: GoTypeChecker) -> [string] {
    return checker.files
}

function gotypes_checker_type_of(checker: GoTypeChecker, expr: string) -> Option<GoTypeNode> {
    return gotypes_info_type_of(checker.info, expr)
}

function gotypes_checker_object_of(checker: GoTypeChecker, expr: string) -> Option<GoTypeObject> {
    return gotypes_info_object_of(checker.info, expr)
}

function gotypes_checker_pkg_name_of(checker: GoTypeChecker, expr: string) -> Option<GoTypeObject> {
    return gotypes_info_pkg_name_of(checker.info, expr)
}

function gotypes_config_check(config: GoTypeConfig, path: string, files: [string], info: GoTypeInfo) -> GoTypeChecker {
    let mutable checker = gotypes_new_checker(config, info)
    checker.files = files
    let pkg = gotypes_new_package(path, path)
    checker.package = Option.some(value: pkg)
    return checker
}

function gotypes_sel_kind_string(kind: integer) -> string {
    if kind == GOTYPES_FIELD_VAL then { return "fieldVal" }
    if kind == GOTYPES_METHOD_VAL then { return "methodVal" }
    if kind == GOTYPES_METHOD_EXPR then { return "methodExpr" }
    return "fieldVal"
}

function gotypes_selection_string(sel: GoTypeSelection) -> string {
    return gotypes_type_string(sel.recv) + "." + "obj"
}

function gotypes_selection_type(sel: GoTypeSelection) -> GoTypeNode {
    return sel.recv
}

function gotypes_selection_kind(sel: GoTypeSelection) -> integer {
    return sel.kind
}

function gotypes_selection_obj(sel: GoTypeSelection) -> Option<GoTypeObject> {
    return sel.obj
}

function gotypes_selection_index(sel: GoTypeSelection) -> [integer] {
    return sel.index
}

function gotypes_selection_indirect(sel: GoTypeSelection) -> boolean {
    return sel.indirect
}

function gotypes_new_method_set(entries: [GoTypeMethodSetEntry]) -> [GoTypeMethodSetEntry] {
    return entries
}

function gotypes_method_set_len(ms: [GoTypeMethodSetEntry]) -> integer {
    return ms.length()
}

function gotypes_method_set_at(ms: [GoTypeMethodSetEntry], i: integer) -> GoTypeMethodSetEntry {
    return ms[i]
}

function gotypes_method_set_lookup(ms: [GoTypeMethodSetEntry], name: string) -> Option<GoTypeMethodSetEntry> {
    let mutable i = 0
    while i < ms.length() {
        when ms[i].obj is {
            Option.some(value: o) => {
                if o.name == name then { return Option.some(value: ms[i]) }
            }
            Option.none => { }
        }
        i += 1
    }
    return Option.none
}

function gotypes_method_set_methods(ms: [GoTypeMethodSetEntry]) -> [GoTypeMethodSetEntry] {
    return ms
}

function gotypes_method_set_string(ms: [GoTypeMethodSetEntry]) -> string {
    return "method set of " + string(ms.length())
}

function gotypes_initializer_string(init: GoTypeInitializer) -> string {
    return init.rhs
}

function gotypes_instance_string(inst: GoTypeInstance) -> string {
    return gotypes_type_string(inst.type_node)
}

function gotypes_argument_error_string(e: GoTypeArgumentError) -> string {
    return "argument " + string(e.index) + ": " + e.err
}

function gotypes_error_string(e: GoTypeError) -> string {
    return e.msg
}

function gotypes_varkind_string(kind: integer) -> string {
    if kind == GOTYPES_FIELD_VAR then { return "field" }
    if kind == GOTYPES_RECV_VAR then { return "recv" }
    if kind == GOTYPES_PARAM_VAR then { return "param" }
    if kind == GOTYPES_RESULT_VAR then { return "result" }
    if kind == GOTYPES_LOCAL_VAR then { return "local" }
    if kind == GOTYPES_PACKAGE_VAR then { return "package" }
    return "local"
}

function gotypes_info_type_and_value_assignable(tv: GoTypeAndValueEntry) -> boolean {
    return tv.addressable
}

function gotypes_info_type_and_value_is_value(tv: GoTypeAndValueEntry) -> boolean {
    return not tv.is_type
}

function gotypes_info_type_and_value_is_type(tv: GoTypeAndValueEntry) -> boolean {
    return tv.is_type
}

function gotypes_info_type_and_value_is_builtin(tv: GoTypeAndValueEntry) -> boolean {
    return tv.is_builtin
}

function gotypes_info_type_and_value_is_nil(tv: GoTypeAndValueEntry) -> boolean {
    return tv.is_nil
}

function gotypes_info_type_and_value_is_void(tv: GoTypeAndValueEntry) -> boolean {
    return tv.type_node.kind == 5 and gotypes_tuple_of(tv.type_node).vars.length() == 0
}

function gotypes_info_type_and_value_has_ok(tv: GoTypeAndValueEntry) -> boolean {
    return tv.has_ok
}

function gotypes_object_exported_fn(obj: GoTypeObject) -> boolean {
    return obj.exported
}

function gotypes_object_parent_fn(obj: GoTypeObject) -> Option<GoTypeScope> {
    return obj.scope
}

function gotypes_obj_kind_id(kind: integer) -> string {
    return gotypes_obj_kind_string(kind)
}

function gotypes_obj_kind_string(kind: integer) -> string {
    if kind == GOTYPES_BAD_OBJ then { return "bad" }
    if kind == GOTYPES_PKG_OBJ then { return "package" }
    if kind == GOTYPES_CON_OBJ then { return "const" }
    if kind == GOTYPES_TYPE_OBJ then { return "type" }
    if kind == GOTYPES_VAR_OBJ then { return "var" }
    if kind == GOTYPES_FUNC_OBJ then { return "func" }
    if kind == GOTYPES_LABEL_OBJ then { return "label" }
    if kind == GOTYPES_BUILTIN_OBJ then { return "builtin" }
    if kind == GOTYPES_NIL_OBJ then { return "nil" }
    return "bad"
}

function gotypes_new_interface(methods: [GoInterfaceMethod]) -> GoTypeNode {
    return gotypes_new_interface_type(methods, [])
}

function gotypes_interface_num_methods(t: GoTypeNode) -> integer {
    return gotypes_interface_of(t).methods.length()
}

function gotypes_interface_num_explicit_methods(t: GoTypeNode) -> integer {
    return gotypes_interface_of(t).methods.length()
}

function gotypes_interface_num_embeddeds(t: GoTypeNode) -> integer {
    return gotypes_interface_of(t).embeddeds.length()
}

function gotypes_interface_method(t: GoTypeNode, i: integer) -> Option<GoInterfaceMethod> {
    let methods = gotypes_interface_of(t).methods
    if i < 0 or i >= methods.length() then { return Option.none }
    return Option.some(value: methods[i])
}

function gotypes_interface_methods(t: GoTypeNode) -> [GoInterfaceMethod] {
    return gotypes_interface_of(t).methods
}

function gotypes_interface_embedded(t: GoTypeNode, i: integer) -> GoTypeNode {
    return gotypes_interface_of(t).embeddeds[i]
}

function gotypes_interface_embedded_type(t: GoTypeNode, i: integer) -> GoTypeNode {
    return gotypes_interface_of(t).embeddeds[i]
}

function gotypes_interface_complete(t: GoTypeNode) -> boolean {
    return gotypes_interface_of(t).complete
}

function gotypes_interface_empty(t: GoTypeNode) -> boolean {
    let iface = gotypes_interface_of(t)
    return iface.methods.length() == 0 and iface.embeddeds.length() == 0
}

function gotypes_interface_is_method_set(t: GoTypeNode) -> boolean {
    return gotypes_interface_of(t).complete
}

function gotypes_interface_is_comparable(t: GoTypeNode) -> boolean {
    return gotypes_interface_of(t).implicit
}

function gotypes_interface_is_implicit(t: GoTypeNode) -> boolean {
    return gotypes_interface_of(t).implicit
}

function gotypes_interface_mark_implicit(mutable t: GoTypeNode) {
    gotypes_interface_of(t).implicit = true
}

function gotypes_struct_num_fields(t: GoTypeNode) -> integer {
    return gotypes_struct_type_of(t).fields.length()
}

function gotypes_struct_fields(t: GoTypeNode) -> [GoStructField] {
    return gotypes_struct_type_of(t).fields
}

function gotypes_struct_field(t: GoTypeNode, i: integer) -> GoStructField {
    return gotypes_struct_type_of(t).fields[i]
}

function gotypes_struct_tag(t: GoTypeNode, i: integer) -> string {
    return gotypes_struct_type_of(t).fields[i].tag
}

function gotypes_tuple_len(t: GoTypeNode) -> integer {
    return gotypes_tuple_of(t).vars.length()
}

function gotypes_tuple_at(t: GoTypeNode, i: integer) -> GoTypeNode {
    return gotypes_tuple_of(t).vars[i]
}

function gotypes_tuple_variables(t: GoTypeNode) -> [GoTypeNode] {
    return gotypes_tuple_of(t).vars
}

function gotypes_new_type_param_list(params: [GoTypeNode]) -> GoTypeNode {
    return gotypes_new_tuple(params)
}


function gotypes_union_len(t: GoTypeNode) -> integer {
    return gotypes_union_of(t).terms.length()
}

function gotypes_union_term(t: GoTypeNode, i: integer) -> GoTerm {
    return gotypes_union_of(t).terms[i]
}

function gotypes_union_terms(t: GoTypeNode) -> [GoTerm] {
    return gotypes_union_of(t).terms
}

function gotypes_term_string(term: GoTerm) -> string {
    let mutable out = ""
    if term.tilde then { out = "~" }
    return out + gotypes_type_string(term.type_node)
}

function gotypes_named_num_methods(t: GoTypeNode) -> integer {
    return gotypes_named_of(t).methods.length()
}

function gotypes_named_method(t: GoTypeNode, i: integer) -> Option<GoTypeNode> {
    let methods = gotypes_named_of(t).methods
    if i < 0 or i >= methods.length() then { return Option.none }
    return Option.some(value: methods[i])
}

function gotypes_named_methods(t: GoTypeNode) -> [GoTypeNode] {
    return gotypes_named_of(t).methods
}

function gotypes_named_add_method(mutable t: GoTypeNode, m: GoTypeNode) {
    gotypes_named_of(t).methods.push(m)
}

function gotypes_named_obj(t: GoTypeNode) -> Option<GoTypeObject> {
    return gotypes_named_of(t).obj
}

function gotypes_named_origin(t: GoTypeNode) -> GoTypeNode {
    return t
}

function gotypes_named_type_params(t: GoTypeNode) -> Option<GoTypeNode> {
    return gotypes_named_of(t).type_params
}

function gotypes_named_type_args(t: GoTypeNode) -> Option<GoTypeNode> {
    return gotypes_named_of(t).type_args
}

function gotypes_named_set_underlying(mutable t: GoTypeNode, underlying: GoTypeNode) {
    gotypes_named_of(t).underlying = underlying
}

function gotypes_named_set_type_params(mutable t: GoTypeNode, params: GoTypeNode) {
    gotypes_named_of(t).type_params = Option.some(value: params)
}

function gotypes_alias_obj(t: GoTypeNode) -> Option<GoTypeObject> {
    return gotypes_alias_of(t).obj
}

function gotypes_alias_rhs(t: GoTypeNode) -> GoTypeNode {
    return gotypes_alias_of(t).rhs
}

function gotypes_alias_origin(t: GoTypeNode) -> GoTypeNode {
    return t
}

function gotypes_alias_type_params(t: GoTypeNode) -> Option<GoTypeNode> {
    return gotypes_alias_of(t).type_params
}

function gotypes_alias_type_args(t: GoTypeNode) -> Option<GoTypeNode> {
    return gotypes_alias_of(t).type_args
}

function gotypes_alias_set_type_params(mutable t: GoTypeNode, params: GoTypeNode) {
    when t.alias is {
        Option.some(value: a) => {
            let mutable box = a
            box.type_params = Option.some(value: params)
            t.alias = Option.some(value: box)
        }
        Option.none => {
            let fresh = GoAliasType(obj: Option.none, rhs: gotypes_basic(0), type_params: Option.some(value: params), type_args: Option.none)
            t.alias = Option.some(value: fresh)
        }
    }
}

function gotypes_type_param_obj(t: GoTypeNode) -> Option<GoTypeObject> {
    return gotypes_type_param_of(t).obj
}

function gotypes_type_param_constraint(t: GoTypeNode) -> GoTypeNode {
    return gotypes_type_param_of(t).constraint
}

function gotypes_type_param_index(t: GoTypeNode) -> integer {
    return gotypes_type_param_of(t).index
}

function gotypes_type_param_set_constraint(mutable t: GoTypeNode, constraint: GoTypeNode) {
    gotypes_type_param_of(t).constraint = constraint
}

function gotypes_is_interface(t: GoTypeNode) -> boolean {
    return gotypes_underlying(t).kind == 7
}

function gotypes_instantiate(t: GoTypeNode, args: GoTypeNode) -> GoTypeNode {
    return t
}

function gotypes_relative_to(t: GoTypeNode, base: GoTypeNode) -> GoTypeNode {
    return t
}

function gotypes_satisfies(t: GoTypeNode, constraint: GoTypeNode) -> boolean {
    let c = gotypes_underlying(constraint)
    if c.kind == 7 then { return gotypes_implements(t, constraint) }
    if c.kind == 13 then {
        let terms = gotypes_union_of(c).terms
        let mutable i = 0
        while i < terms.length() {
            if gotypes_identical(t, terms[i].type_node) then { return true }
            i += 1
        }
        return false
    }
    return false
}

function gotypes_assertable_to(v: GoTypeNode, t: GoTypeNode) -> boolean {
    return gotypes_is_interface(t)
}

function gotypes_missing_method(v: GoTypeNode, t: GoTypeNode, iface: GoTypeNode) -> Option<GoTypeObject> {
    let ui = gotypes_underlying(iface)
    if ui.kind != 7 then { return Option.none }
    let methods = gotypes_interface_of(ui).methods
    let mutable i = 0
    while i < methods.length() {
        when gotypes_lookup_method(v, methods[i].name) is {
            Option.none => { return Option.some(value: gotypes_new_func(0, Option.none, methods[i].name, methods[i].type_node)) }
            Option.some(value: mt) => { }
        }
        i += 1
    }
    return Option.none
}

function gotypes_default_sizes() -> GoTypeSizes {
    return GoTypeSizes(word_size: 8, max_align: 8)
}

function gotypes_write_type(t: GoTypeNode) -> string {
    return gotypes_type_string(t)
}

function gotypes_write_expr(e: GoAstNodeHolder) -> string {
    return e.text
}

record GoAstNodeHolder {
    text: string,
}

function gotypes_write_signature(sig: GoTypeNode) -> string {
    return gotypes_type_string(sig)
}

function gotypes_object_kind_string(kind: integer) -> string {
    return gotypes_obj_kind_string(kind)
}

// --- Additional method helpers ---

function gotypes_basic_underlying(t: GoTypeNode) -> GoTypeNode { return t }
function gotypes_array_elem(t: GoTypeNode) -> GoTypeNode { return gotypes_array_of(t).elem }
function gotypes_array_len(t: GoTypeNode) -> integer { return gotypes_array_of(t).len }
function gotypes_slice_elem(t: GoTypeNode) -> GoTypeNode { return gotypes_slice_of(t).elem }
function gotypes_pointer_elem(t: GoTypeNode) -> GoTypeNode { return gotypes_pointer_of(t).elem }
function gotypes_map_key(t: GoTypeNode) -> GoTypeNode { return gotypes_map_type_of(t).key }
function gotypes_map_elem(t: GoTypeNode) -> GoTypeNode { return gotypes_map_type_of(t).elem }
function gotypes_chan_dir(t: GoTypeNode) -> integer { return gotypes_chan_type_of(t).dir }
function gotypes_chan_elem(t: GoTypeNode) -> GoTypeNode { return gotypes_chan_type_of(t).elem }
function gotypes_signature_params(t: GoTypeNode) -> GoTypeNode { return gotypes_signature_of(t).params }
function gotypes_signature_results(t: GoTypeNode) -> GoTypeNode { return gotypes_signature_of(t).results }
function gotypes_signature_recv(t: GoTypeNode) -> Option<GoTypeNode> { return gotypes_signature_of(t).recv }
function gotypes_signature_variadic(t: GoTypeNode) -> boolean { return gotypes_signature_of(t).variadic }
function gotypes_signature_type_params(t: GoTypeNode) -> Option<GoTypeNode> { return gotypes_signature_of(t).type_params }
function gotypes_signature_recv_type_params(t: GoTypeNode) -> Option<GoTypeNode> { return gotypes_signature_of(t).recv_type_params }
function gotypes_term_tilde(term: GoTerm) -> boolean { return term.tilde }
function gotypes_term_type(term: GoTerm) -> GoTypeNode { return term.type_node }

function gotypes_sizes_offsets_of(sizes: GoTypeSizes, typ: GoTypeNode) -> [integer] {
    return gotypes_sizes_offsetsof(sizes, typ)
}

function gotypes_interface_explicit_methods(t: GoTypeNode) -> [GoInterfaceMethod] {
    return gotypes_interface_of(t).methods
}

function gotypes_interface_explicit_method(t: GoTypeNode, i: integer) -> Option<GoInterfaceMethod> {
    return gotypes_interface_method(t, i)
}

function gotypes_tv_addressable(tv: GoTypeAndValueEntry) -> boolean { return tv.addressable }
function gotypes_tv_assignable(tv: GoTypeAndValueEntry) -> boolean { return tv.addressable }
function gotypes_tv_is_type(tv: GoTypeAndValueEntry) -> boolean { return tv.is_type }
function gotypes_tv_is_builtin(tv: GoTypeAndValueEntry) -> boolean { return tv.is_builtin }
function gotypes_tv_is_nil(tv: GoTypeAndValueEntry) -> boolean { return tv.is_nil }
function gotypes_tv_is_void(tv: GoTypeAndValueEntry) -> boolean {
    return tv.type_node.kind == 5 and gotypes_tuple_of(tv.type_node).vars.length() == 0
}

function gotypes_var_anonymous(obj: GoTypeObject) -> boolean { return obj.anonymous }
function gotypes_var_embedded(obj: GoTypeObject) -> boolean { return obj.embedded }
function gotypes_var_is_field(obj: GoTypeObject) -> boolean { return obj.is_field }
function gotypes_var_kind(obj: GoTypeObject) -> integer { return obj.var_kind }
function gotypes_var_set_kind(mutable obj: GoTypeObject, kind: integer) { obj.var_kind = kind }

function gotypes_type_underlying(t: GoTypeNode) -> GoTypeNode { return gotypes_underlying(t) }

function gotypes_info_defs(info: GoTypeInfo) -> [GoTypeObject] { return info.defs }
function gotypes_info_uses(info: GoTypeInfo) -> [GoTypeObject] { return info.uses }
function gotypes_info_types(info: GoTypeInfo) -> [GoTypeAndValueEntry] { return info.types }
function gotypes_info_implicits(info: GoTypeInfo) -> [GoTypeObject] { return info.implicits }
function gotypes_info_selections(info: GoTypeInfo) -> [GoTypeSelection] { return info.selections }
function gotypes_info_scopes(info: GoTypeInfo) -> [GoTypeScope] { return info.scopes }
function gotypes_info_instances(info: GoTypeInfo) -> [GoTypeInstance] { return info.instances }
function gotypes_info_init_order(info: GoTypeInfo) -> [GoTypeInitializer] {
    let mutable out: [GoTypeInitializer] = []
    let mutable i = 0
    while i < info.init_order.length() {
        let entry = info.init_order[i]
        let mutable rhs = entry
        let mutable lhs_names: [GoTypeObject] = []
        when strings.find(entry, "=") is {
            Option.some(value: eq_pos) => {
                let left = entry[from 0 until eq_pos]
                rhs = entry[from eq_pos + 1 until entry.length()]
                let names = strings.split(left, ",")
                let mutable n = 0
                while n < names.length() {
                    let obj = gotypes_new_var(0, 0, Option.none, strings.trim(names[n]), gotypes_basic(0))
                    lhs_names.push(obj)
                    n += 1
                }
            }
            Option.none => { }
        }
        out.push(GoTypeInitializer(lhs: lhs_names, rhs: strings.trim(rhs)))
        i += 1
    }
    return out
}
function gotypes_info_file_versions(info: GoTypeInfo) -> [[string]] {
    let mutable out: [[string]] = []
    let mutable i = 0
    while i < info.file_versions.length() {
        let entry = info.file_versions[i]
        let mutable pair: [string] = []
        pair.push(entry.expr)
        pair.push(entry.value)
        out.push(pair)
        i += 1
    }
    return out
}

function gotypes_scope_child(scope: GoTypeScope, n: integer) -> Option<GoTypeScope> {
    if n < 0 or n >= scope.children.length() then { return Option.none }
    return Option.some(value: scope.children[n])
}
function gotypes_scope_children(scope: GoTypeScope) -> [GoTypeScope] { return scope.children }
function gotypes_scope_num_children(scope: GoTypeScope) -> integer { return scope.children.length() }
function gotypes_scope_parent(scope: GoTypeScope) -> Option<GoTypeScope> { return scope.parent }
function gotypes_scope_pos(scope: GoTypeScope) -> integer { return scope.start }
function gotypes_scope_end(scope: GoTypeScope) -> integer { return scope.end }
function gotypes_scope_innermost(scope: GoTypeScope, pos: integer) -> GoTypeScope {
    let mutable result = scope
    let mutable i = 0
    while i < scope.children.length() {
        if scope.children[i].start <= pos and pos <= scope.children[i].end then {
            result = gotypes_scope_innermost(scope.children[i], pos)
        }
        i += 1
    }
    return result
}

function gotypes_selection_recv(sel: GoTypeSelection) -> GoTypeNode { return sel.recv }

function gotypes_lookup_selection(kind: integer, recv: GoTypeNode, obj: Option<GoTypeObject>, index: [integer], indirect: boolean) -> GoTypeSelection {
    return GoTypeSelection(kind: kind, recv: recv, obj: obj, index: index, indirect: indirect)
}

function gotypes_expr_string(e: string) -> string { return e }
function gotypes_check_expr(config: GoTypeConfig, pkg: GoTypePackage, expr: string, info: GoTypeInfo) -> GoTypeAndValueEntry {
    return GoTypeAndValueEntry(expr: expr, type_node: gotypes_basic(0), value: "", has_ok: false, is_type: false, is_builtin: false, addressable: false, is_nil: false)
}

function gotypes_def_predeclared_test_funcs() -> integer { return 2 }

function gotypes_universe_scope() -> GoTypeScope {
    let mutable sc = gotypes_new_scope(Option.none, false)
    let names = ["bool", "byte", "complex64", "complex128", "error", "float32", "float64", "int", "int8", "int16", "int32", "int64", "rune", "string", "uint", "uint8", "uint16", "uint32", "uint64", "uintptr", "true", "false", "iota", "nil", "append", "cap", "clear", "close", "complex", "copy", "delete", "imag", "len", "make", "max", "min", "new", "panic", "print", "println", "real", "recover"]
    let mutable i = 0
    while i < names.length() {
        let obj = gotypes_new_builtin(0, Option.none, names[i])
        gotypes_scope_insert(sc, obj)
        i += 1
    }
    return sc
}

function gotypes_pkgname_imported(obj: GoTypeObject) -> GoTypePackage {
    let p = gotypes_new_package(obj.val, obj.val)
    return p
}

function gotypes_func_full_name(obj: GoTypeObject) -> string {
    return obj.name
}

function gotypes_func_origin(obj: GoTypeObject) -> GoTypeObject {
    return obj
}

function gotypes_func_scope(obj: GoTypeObject) -> Option<GoTypeScope> {
    return obj.scope
}

function gotypes_func_signature(obj: GoTypeObject) -> GoTypeNode {
    return obj.type_node
}

function gotypes_typ_list() -> [GoTypeNode] {
    let mutable out: [GoTypeNode] = []
    let mutable i = 0
    while i <= 25 {
        out.push(gotypes_basic(i))
        i += 1
    }
    return out
}

function gotypes_error_fset(e: GoTypeError) -> integer { return e.fset }
function gotypes_error_msg(e: GoTypeError) -> string { return e.msg }
function gotypes_error_pos(e: GoTypeError) -> integer { return e.pos }
function gotypes_error_soft(e: GoTypeError) -> boolean { return e.soft }
function gotypes_checker_info(c: GoTypeChecker) -> GoTypeInfo { return c.info }
function gotypes_initializer_lhs(i: GoTypeInitializer) -> [GoTypeObject] { return i.lhs }
function gotypes_initializer_rhs(i: GoTypeInitializer) -> string { return i.rhs }
function gotypes_instance_type(i: GoTypeInstance) -> GoTypeNode { return i.type_node }
function gotypes_instance_type_args(i: GoTypeInstance) -> GoTypeNode { return i.type_args }
function gotypes_tv_type(tv: GoTypeAndValueEntry) -> GoTypeNode { return tv.type_node }
function gotypes_tv_value(tv: GoTypeAndValueEntry) -> string { return tv.value }
function gotypes_tv_has_ok(tv: GoTypeAndValueEntry) -> boolean { return tv.has_ok }
function gotypes_sizes_word_size(s: GoTypeSizes) -> integer { return s.word_size }
function gotypes_sizes_max_align(s: GoTypeSizes) -> integer { return s.max_align }
function gotypes_type_list_at(tl: GoTypeNode, i: integer) -> GoTypeNode { return gotypes_tuple_at(tl, i) }
function gotypes_type_list_len(tl: GoTypeNode) -> integer { return gotypes_tuple_len(tl) }
function gotypes_type_list_string(tl: GoTypeNode) -> string { return gotypes_type_string(tl) }
function gotypes_scope_write_to(s: GoTypeScope) -> string { return gotypes_scope_string(s) }
function gotypes_const_val(obj: GoTypeObject) -> string { return obj.val }
function gotypes_universe() -> GoTypeScope { return gotypes_universe_scope() }
function gotypes_typ_var() -> [GoTypeNode] { return gotypes_typ_list() }
function gotypes_unsafe_package() -> GoTypePackage {
    let p = gotypes_new_package("unsafe", "unsafe")
    return p
}
function gotypes_interface_embedded_types(t: GoTypeNode) -> [GoTypeNode] { return gotypes_interface_of(t).embeddeds }
function gotypes_interface_num_explicit_methods_2(t: GoTypeNode) -> integer { return gotypes_interface_of(t).methods.length() }

function gotypes_tv_is_value(tv: GoTypeAndValueEntry) -> boolean {
    return not tv.is_type
}

function gotypes_type_name_is_alias(obj: GoTypeObject) -> boolean {
    return obj.is_alias
}

function gotypes_var_origin(obj: GoTypeObject) -> GoTypeObject {
    return obj
}

function gotypes_type_param_list_type_params(tl: GoTypeNode) -> [GoTypeNode] {
    return gotypes_tuple_of(tl).vars
}
