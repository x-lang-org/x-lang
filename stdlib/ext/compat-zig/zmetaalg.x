// X standard library: runtime type-descriptor helpers equivalent in spirit to
// std.meta reflection queries (module zmetaalg).  X performs reflection at
// runtime through explicit descriptors rather than Zig comptime type values.

module zmetaalg

import errors

record ZigMetaFieldInfo {
    name: string,
    type_name: string,
    offset: integer,
}

record ZigMetaTypeInfo {
    name: string,
    kind: string,
    alignment: integer,
    size: integer,
    has_unique_rep: boolean,
    is_error_type: boolean,
    sentinel_value: Option<integer>,
    fields: [ZigMetaFieldInfo],
    declarations: [string],
    functions: [string],
    tags: [string],
}

record ZigMetaUnionValue {
    tag: string,
    payload: integer,
}

function zmetaalg_type_info_new(name: string, kind: string, alignment: integer, size: integer) -> ZigMetaTypeInfo {
    let empty_fields: [ZigMetaFieldInfo] = []
    let empty_names: [string] = []
    let empty_tags: [string] = []
    return ZigMetaTypeInfo(name: name, kind: kind, alignment: alignment, size: size, has_unique_rep: true, is_error_type: false, sentinel_value: Option.none, fields: empty_fields, declarations: empty_names, functions: empty_names, tags: empty_tags)
}
function zmetaalg_active_tag(value: ZigMetaUnionValue) -> string {
    return value.tag
}
function zmetaalg_alignment(info: ZigMetaTypeInfo) -> integer {
    return info.alignment
}
function zmetaalg_container_layout(info: ZigMetaTypeInfo) -> string {
    return info.kind
}
function zmetaalg_declarations(info: ZigMetaTypeInfo) -> [string] {
    return info.declarations
}
function zmetaalg_field_index(info: ZigMetaTypeInfo, name: string) -> Option<integer> {
    let mutable i = 0
    while i < info.fields.length() {
        if info.fields[i].name == name then { return Option.some(value: i) }
        i = i + 1
    }
    return Option.none
}
function zmetaalg_field_info(info: ZigMetaTypeInfo, name: string) -> Option<ZigMetaFieldInfo> {
    let mutable i = 0
    while i < info.fields.length() {
        if info.fields[i].name == name then { return Option.some(value: info.fields[i]) }
        i = i + 1
    }
    return Option.none
}
function zmetaalg_field_names(info: ZigMetaTypeInfo) -> [string] {
    let mutable mut_out: [string] = []
    let mutable i = 0
    while i < info.fields.length() {
        mut_out.push(info.fields[i].name)
        i = i + 1
    }
    return mut_out
}
function zmetaalg_field_types(info: ZigMetaTypeInfo) -> [string] {
    let mutable mut_out: [string] = []
    let mutable i = 0
    while i < info.fields.length() {
        mut_out.push(info.fields[i].type_name)
        i = i + 1
    }
    return mut_out
}
function zmetaalg_has_fn(info: ZigMetaTypeInfo, name: string) -> boolean {
    let mutable i = 0
    while i < info.functions.length() {
        if info.functions[i] == name then { return true }
        i = i + 1
    }
    return false
}
function zmetaalg_has_method(info: ZigMetaTypeInfo, name: string) -> boolean {
    return zmetaalg_has_fn(info, name)
}
function zmetaalg_has_unique_representation(info: ZigMetaTypeInfo) -> boolean {
    return info.has_unique_rep
}
function zmetaalg_is_error(info: ZigMetaTypeInfo) -> boolean {
    return info.is_error_type
}
function zmetaalg_sentinel(info: ZigMetaTypeInfo) -> Option<integer> {
    return info.sentinel_value
}
function zmetaalg_string_to_enum(info: ZigMetaTypeInfo, name: string) -> Option<integer> {
    let mutable i = 0
    while i < info.tags.length() {
        if info.tags[i] == name then { return Option.some(value: i) }
        i = i + 1
    }
    return Option.none
}
function zmetaalg_tags(info: ZigMetaTypeInfo) -> [string] {
    return info.tags
}
function zmetaalg_type_size(type_name: string) -> integer {
    if type_name == "u8" or type_name == "i8" or type_name == "bool" or type_name == "boolean" or type_name == "byte" then {
        return 1
    }
    if type_name == "u16" or type_name == "i16" then {
        return 2
    }
    if type_name == "u32" or type_name == "i32" or type_name == "f32" or type_name == "character" then {
        return 4
    }
    if type_name == "u64" or type_name == "i64" or type_name == "f64" or type_name == "float" or type_name == "integer" or type_name == "usize" or type_name == "isize" then {
        return 8
    }
    return 8
}
function zmetaalg_align_up(size: integer, alignment: integer) -> integer {
    if alignment <= 1 or size <= 0 then { return size }
    let remainder = size % alignment
    if remainder == 0 then { return size }
    return size + (alignment - remainder)
}
function zmetaalg_make_struct_info(name: string, alignment: integer, fields: [ZigMetaFieldInfo], declarations: [string], functions: [string]) -> ZigMetaTypeInfo {
    let empty_tags: [string] = []
    let mutable mut_size = 0
    let mutable i = 0
    while i < fields.length() {
        let end = fields[i].offset + zmetaalg_type_size(fields[i].type_name)
        if end > mut_size then { mut_size = end }
        i = i + 1
    }
    let padded_size = zmetaalg_align_up(mut_size, alignment)
    return ZigMetaTypeInfo(name: name, kind: "struct", alignment: alignment, size: padded_size, has_unique_rep: true, is_error_type: false, sentinel_value: Option.none, fields: fields, declarations: declarations, functions: functions, tags: empty_tags)
}
function zmetaalg_make_enum_info(name: string, tag_names: [string]) -> ZigMetaTypeInfo {
    let empty_fields: [ZigMetaFieldInfo] = []
    let empty_names: [string] = []
    return ZigMetaTypeInfo(name: name, kind: "enum", alignment: 1, size: 1, has_unique_rep: true, is_error_type: false, sentinel_value: Option.none, fields: empty_fields, declarations: empty_names, functions: empty_names, tags: tag_names)
}
function zmetaalg_make_error_info(name: string) -> ZigMetaTypeInfo {
    let empty_fields: [ZigMetaFieldInfo] = []
    let empty_names: [string] = []
    let empty_tags: [string] = []
    return ZigMetaTypeInfo(name: name, kind: "error", alignment: 2, size: 2, has_unique_rep: true, is_error_type: true, sentinel_value: Option.none, fields: empty_fields, declarations: empty_names, functions: empty_names, tags: empty_tags)
}
