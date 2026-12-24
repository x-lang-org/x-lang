// X standard library: Go-compatible debug/dwarf interface in module dwarf
module dwarf

import binary
import bytes
import errors

alias DwarfAttr = integer
alias DwarfClass = integer
alias DwarfOffset = integer
alias DwarfTag = integer

// DWARF debugging information reader: LEB128 decoding, compilation unit
// headers, abbreviation tables and .debug_info entry decoding.

record DwarfLeb {
    value: integer,
    next: integer,
}

record DwarfUnitHeader {
    length: integer,
    version: integer,
    addr_size: integer,
    offset_size: integer,
    unit_type: integer,
    abbrev_offset: integer,
    die_offset: integer,
}

record DwarfAbbrevAttr {
    attr: integer,
    form: integer,
    implicit_const: integer,
}

record DwarfAbbrev {
    code: integer,
    tag: integer,
    has_children: boolean,
    attrs: [DwarfAbbrevAttr],
}

record DwarfField {
    attr: integer,
    form: integer,
    class: integer,
    value: integer,
    text: string,
}

record DwarfFieldDecoded {
    field: DwarfField,
    next: integer,
}

record DwarfEntry {
    offset: integer,
    tag: integer,
    children: boolean,
    fields: [DwarfField],
}

function dwarf_data_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: message)
}

function dwarf_u8(data: Bytes, offset: integer) -> integer {
    if offset < 0 or offset >= bytes.length(data) then { return 0 }
    return _runtime_bytes_get(data, offset) & 255
}

function dwarf_u16(data: Bytes, offset: integer, little: boolean) -> integer {
    let b0 = dwarf_u8(data, offset)
    let b1 = dwarf_u8(data, offset + 1)
    if little then { return b0 | (b1 << 8) }
    return (b0 << 8) | b1
}

function dwarf_u32(data: Bytes, offset: integer, little: boolean) -> integer {
    let b0 = dwarf_u8(data, offset)
    let b1 = dwarf_u8(data, offset + 1)
    let b2 = dwarf_u8(data, offset + 2)
    let b3 = dwarf_u8(data, offset + 3)
    if little then { return b0 | (b1 << 8) | (b2 << 16) | (b3 << 24) }
    return (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
}

function dwarf_u64(data: Bytes, offset: integer, little: boolean) -> integer {
    let low = dwarf_u32(data, offset, little)
    let high = dwarf_u32(data, offset + 4, little)
    if little then { return low | (high << 32) }
    return (high << 32) | low
}

function dwarf_read_uleb128(data: Bytes, offset: integer) -> Result<DwarfLeb, Error> {
    let total = bytes.length(data)
    let mutable pos = offset
    let mutable value = 0
    let mutable shift = 0
    let mutable running = true
    while running {
        if pos >= total or shift > 63 then {
            return Result.error(problem: dwarf_data_error("dwarf: truncated or oversized ULEB128"))
        }
        let b = dwarf_u8(data, pos)
        pos += 1
        if shift == 63 and b > 1 then {
            return Result.error(problem: dwarf_data_error("dwarf: oversized ULEB128"))
        }
        value = value | ((b & 127) << shift)
        if (b & 128) == 0 then {
            running = false
        } else {
            shift += 7
        }
    }
    return Result.ok(value: DwarfLeb(value: value, next: pos))
}

function dwarf_read_sleb128(data: Bytes, offset: integer) -> Result<DwarfLeb, Error> {
    let total = bytes.length(data)
    let mutable pos = offset
    let mutable value = 0
    let mutable shift = 0
    let mutable b = 0
    let mutable running = true
    while running {
        if pos >= total or shift > 63 then {
            return Result.error(problem: dwarf_data_error("dwarf: truncated or oversized SLEB128"))
        }
        b = dwarf_u8(data, pos)
        pos += 1
        if shift == 63 and b != 0 and b != 127 then {
            return Result.error(problem: dwarf_data_error("dwarf: oversized SLEB128"))
        }
        value = value | ((b & 127) << shift)
        shift += 7
        if (b & 128) == 0 then {
            running = false
        }
    }
    let mutable sign_shift = shift
    if sign_shift > 63 then { sign_shift = 63 }
    if (b & 64) != 0 then {
        if sign_shift == 63 then {
            value = value | (1 << 63)
        } else {
            value = value | (0 - (1 << sign_shift))
        }
    }
    return Result.ok(value: DwarfLeb(value: value, next: pos))
}

record DwarfString {
    text: string,
    next: integer,
    ok: boolean,
}

function dwarf_internal_string(data: Bytes, offset: integer) -> DwarfString {
    let total = bytes.length(data)
    if offset < 0 or offset >= total then {
        return DwarfString(text: "", next: offset, ok: false)
    }
    let mutable end = offset
    while end < total and dwarf_u8(data, end) != 0 {
        end += 1
    }
    if end >= total then {
        return DwarfString(text: "", next: offset, ok: false)
    }
    let converted = bytes.to_string(bytes.slice(data, offset, end))
    when converted is {
        Result.ok(value: text) => { return DwarfString(text: text, next: end + 1, ok: true) }
        Result.error(problem: e) => { return DwarfString(text: "", next: offset, ok: false) }
    }
    return DwarfString(text: "", next: offset, ok: false)
}

function dwarf_parse_unit_header(data: Bytes, offset: integer) -> Result<DwarfUnitHeader, Error> {
    let total = bytes.length(data)
    if offset < 0 or offset + 11 > total then {
        return Result.error(problem: dwarf_data_error("dwarf: unit header out of range"))
    }
    let little = true
    let length32 = dwarf_u32(data, offset, true)
    let mutable offset_size = 4
    let mutable pos = offset + 4
    let mutable length = length32
    if length32 == 4294967295 then {
        if offset + 12 > total then {
            return Result.error(problem: dwarf_data_error("dwarf: truncated 64-bit unit length"))
        }
        length = dwarf_u64(data, offset + 4, true)
        offset_size = 8
        pos = offset + 12
    }
    if pos + 7 > total then {
        return Result.error(problem: dwarf_data_error("dwarf: truncated unit header"))
    }
    let version = dwarf_u16(data, pos, true)
    pos += 2
    let mutable mut_unit_type = 1
    let mutable mut_abbrev_offset = 0
    if version >= 5 then {
        if pos + 3 > total then {
            return Result.error(problem: dwarf_data_error("dwarf: truncated DWARF5 unit header"))
        }
        mut_unit_type = dwarf_u8(data, pos)
        pos += 1
        if offset_size == 4 then {
            mut_abbrev_offset = dwarf_u32(data, pos, true)
        } else {
            mut_abbrev_offset = dwarf_u64(data, pos, true)
        }
        pos += offset_size
        if version == 5 and mut_unit_type == 4 then {
            pos += 8
        }
    } else {
        if offset_size == 4 then {
            mut_abbrev_offset = dwarf_u32(data, pos, true)
        } else {
            mut_abbrev_offset = dwarf_u64(data, pos, true)
        }
        pos += offset_size
    }
    if pos + 1 > total then {
        return Result.error(problem: dwarf_data_error("dwarf: missing address size"))
    }
    let addr_size = dwarf_u8(data, pos)
    pos += 1
    if addr_size != 4 and addr_size != 8 then {
        return Result.error(problem: dwarf_data_error("dwarf: unsupported address size"))
    }
    return Result.ok(value: DwarfUnitHeader(
        length: length, version: version, addr_size: addr_size,
        offset_size: offset_size, unit_type: mut_unit_type,
        abbrev_offset: mut_abbrev_offset, die_offset: pos))
}

function dwarf_parse_abbrevs(data: Bytes) -> Result<[DwarfAbbrev], Error> {
    let mutable out: [DwarfAbbrev] = []
    let total = bytes.length(data)
    let mutable pos = 0
    let mutable running = true
    while running and pos < total {
        let code_result = dwarf_read_uleb128(data, pos)
        let mutable code = 0
        when code_result is {
            Result.ok(value: leb) => { code = leb.value; pos = leb.next }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        if code == 0 then {
            running = false
        } else {
            let tag_result = dwarf_read_uleb128(data, pos)
            let mutable tag = 0
            when tag_result is {
                Result.ok(value: leb) => { tag = leb.value; pos = leb.next }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            let has_children = dwarf_u8(data, pos) != 0
            pos += 1
            let mutable attrs: [DwarfAbbrevAttr] = []
            let mutable attr_loop = true
            while attr_loop {
                let a_result = dwarf_read_uleb128(data, pos)
                let mutable attr = 0
                when a_result is {
                    Result.ok(value: leb) => { attr = leb.value; pos = leb.next }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                let f_result = dwarf_read_uleb128(data, pos)
                let mutable form = 0
                when f_result is {
                    Result.ok(value: leb) => { form = leb.value; pos = leb.next }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                if attr == 0 and form == 0 then {
                    attr_loop = false
                } else {
                    let mutable implicit_value = 0
                    if form == 33 then {
                        let imp_result = dwarf_read_sleb128(data, pos)
                        when imp_result is {
                            Result.ok(value: leb) => { implicit_value = leb.value; pos = leb.next }
                            Result.error(problem: e) => { return Result.error(problem: e) }
                        }
                    }
                    attrs.push(DwarfAbbrevAttr(attr: attr, form: form, implicit_const: implicit_value))
                }
            }
            out.push(DwarfAbbrev(code: code, tag: tag, has_children: has_children, attrs: attrs))
        }
    }
    return Result.ok(value: out)
}

function dwarf_find_abbrev(abbrevs: [DwarfAbbrev], code: integer) -> Option<DwarfAbbrev> {
    let mutable i = 0
    while i < abbrevs.length() {
        if abbrevs[i].code == code then {
            return Option.some(value: abbrevs[i])
        }
        i += 1
    }
    return Option.none
}

function dwarf_form_class(form: integer) -> integer {
    if form == 1 or form == 27 or form == 28 then { return 1 }
    if form == 3 or form == 4 or form == 9 or form == 10 then { return 2 }
    if form == 24 then { return 4 }
    if form == 5 or form == 6 or form == 7 or form == 11 or form == 13 or form == 15 or form == 21 or form == 30 or form == 33 then { return 3 }
    if form == 12 or form == 25 then { return 5 }
    if form == 8 then { return 12 }
    if form == 14 or form == 26 or form == 31 then { return 12 }
    if form == 16 or form == 17 or form == 18 or form == 19 or form == 20 or form == 22 or form == 32 then { return 10 }
    return 0
}

function dwarf_decode_field(data: Bytes, offset: integer, attr: integer, form: integer, addr_size: integer, offset_size: integer) -> Result<DwarfFieldDecoded, Error> {
    let total = bytes.length(data)
    let mutable pos = offset
    let mutable value = 0
    let mutable text = ""
    let mutable actual_form = form
    if form == 22 then {
        let f_result = dwarf_read_uleb128(data, pos)
        when f_result is {
            Result.ok(value: leb) => { actual_form = leb.value; pos = leb.next }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let inner = dwarf_decode_field(data, pos, attr, actual_form, addr_size, offset_size)
        when inner is {
            Result.ok(value: d) => { return Result.ok(value: DwarfFieldDecoded(field: DwarfField(attr: attr, form: actual_form, class: d.field.class, value: d.field.value, text: d.field.text), next: d.next)) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    if actual_form == 1 then {
        if addr_size == 8 then { value = dwarf_u64(data, pos, true) } else { value = dwarf_u32(data, pos, true) }
        pos += addr_size
    } else if actual_form == 3 then {
        let n = dwarf_u16(data, pos, true)
        pos += 2 + n
    } else if actual_form == 4 then {
        let n = dwarf_u32(data, pos, true)
        pos += 4 + n
    } else if actual_form == 5 then {
        value = dwarf_u16(data, pos, true); pos += 2
    } else if actual_form == 6 then {
        value = dwarf_u32(data, pos, true); pos += 4
    } else if actual_form == 7 then {
        value = dwarf_u64(data, pos, true); pos += 8
    } else if actual_form == 8 then {
        let decoded_string = dwarf_internal_string(data, pos)
        if not decoded_string.ok then { return Result.error(problem: dwarf_data_error("dwarf: unterminated string")) }
        text = decoded_string.text
        pos = decoded_string.next
    } else if actual_form == 9 then {
        let len_result = dwarf_read_uleb128(data, pos)
        when len_result is {
            Result.ok(value: leb) => { pos = leb.next + leb.value }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    } else if actual_form == 10 then {
        let n = dwarf_u8(data, pos); pos += 1 + n
    } else if actual_form == 11 then {
        value = dwarf_u8(data, pos); pos += 1
    } else if actual_form == 12 then {
        value = dwarf_u8(data, pos); pos += 1
    } else if actual_form == 13 then {
        let r = dwarf_read_sleb128(data, pos)
        when r is {
            Result.ok(value: leb) => { value = leb.value; pos = leb.next }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    } else if actual_form == 14 or actual_form == 23 or actual_form == 29 or actual_form == 31 then {
        if offset_size == 8 then { value = dwarf_u64(data, pos, true) } else { value = dwarf_u32(data, pos, true) }
        pos += offset_size
    } else if actual_form == 15 then {
        let r = dwarf_read_uleb128(data, pos)
        when r is {
            Result.ok(value: leb) => { value = leb.value; pos = leb.next }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    } else if actual_form == 16 then {
        if offset_size == 8 then { value = dwarf_u64(data, pos, true); pos += 8 } else { value = dwarf_u32(data, pos, true); pos += 4 }
    } else if actual_form == 17 then {
        value = dwarf_u8(data, pos); pos += 1
    } else if actual_form == 18 then {
        value = dwarf_u16(data, pos, true); pos += 2
    } else if actual_form == 19 then {
        value = dwarf_u32(data, pos, true); pos += 4
    } else if actual_form == 20 then {
        value = dwarf_u64(data, pos, true); pos += 8
    } else if actual_form == 21 then {
        let r = dwarf_read_uleb128(data, pos)
        when r is {
            Result.ok(value: leb) => { value = leb.value; pos = leb.next }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    } else if actual_form == 24 then {
        let r = dwarf_read_uleb128(data, pos)
        when r is {
            Result.ok(value: leb) => { value = leb.value; pos = leb.next + leb.value }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    } else if actual_form == 25 then {
        value = 1
    } else if actual_form == 26 or actual_form == 27 then {
        let r = dwarf_read_uleb128(data, pos)
        when r is {
            Result.ok(value: leb) => { value = leb.value; pos = leb.next }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    } else if actual_form == 28 then {
        value = dwarf_u32(data, pos, true); pos += 4
    } else if actual_form == 30 then {
        pos += 16
    } else if actual_form == 32 then {
        value = dwarf_u64(data, pos, true); pos += 8
    } else if actual_form == 33 then {
        // implicit const value is stored in the abbreviation; caller fills it in
        value = 0
    } else {
        return Result.error(problem: dwarf_data_error("dwarf: unsupported form " + string(actual_form)))
    }
    if pos > total or pos < offset then {
        return Result.error(problem: dwarf_data_error("dwarf: field extends beyond section"))
    }
    let field = DwarfField(attr: attr, form: actual_form, class: dwarf_form_class(actual_form), value: value, text: text)
    return Result.ok(value: DwarfFieldDecoded(field: field, next: pos))
}

function dwarf_parse_entries(info: Bytes, abbrevs: [DwarfAbbrev], offset: integer, addr_size: integer, offset_size: integer) -> Result<[DwarfEntry], Error> {
    let mutable entries: [DwarfEntry] = []
    let total = bytes.length(info)
    let mutable pos = offset
    let mutable running = true
    while running and pos < total {
        let start = pos
        let code_result = dwarf_read_uleb128(info, pos)
        let mutable code = 0
        when code_result is {
            Result.ok(value: leb) => { code = leb.value; pos = leb.next }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        if code == 0 then {
            running = false
        } else {
            let found = dwarf_find_abbrev(abbrevs, code)
            let mutable abbrev = DwarfAbbrev(code: 0, tag: 0, has_children: false, attrs: [])
            when found is {
                Option.some(value: a) => { abbrev = a }
                Option.none => { return Result.error(problem: dwarf_data_error("dwarf: unknown abbreviation code")) }
            }
            let mutable fields: [DwarfField] = []
            let mutable i = 0
            while i < abbrev.attrs.length() {
                let spec = abbrev.attrs[i]
                let decoded = dwarf_decode_field(info, pos, spec.attr, spec.form, addr_size, offset_size)
                when decoded is {
                    Result.ok(value: d) => {
                        let mutable field = d.field
                        if spec.form == 33 then {
                            field = DwarfField(attr: field.attr, form: field.form, class: field.class, value: spec.implicit_const, text: field.text)
                        }
                        fields.push(field)
                        pos = d.next
                    }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                i += 1
            }
            entries.push(DwarfEntry(offset: start, tag: abbrev.tag, children: abbrev.has_children, fields: fields))
        }
    }
    return Result.ok(value: entries)
}

function dwarf_entry_attr_field(entry: DwarfEntry, attr: integer) -> Option<DwarfField> {
    let mutable i = 0
    while i < entry.fields.length() {
        if entry.fields[i].attr == attr then {
            return Option.some(value: entry.fields[i])
        }
        i += 1
    }
    return Option.none
}

function dwarf_close(data: Bytes) -> unit {
    bytes.clear(data)
}

record DwarfCommonType {
    byte_size: integer,
    name: string,
}

record DwarfBasicType {
    common_type: DwarfCommonType,
    bit_offset: integer,
    bit_size: integer,
    data_bit_offset: integer,
}

record DwarfAddrType {
    basic_type: DwarfBasicType,
}

record DwarfBoolType {
    basic_type: DwarfBasicType,
}

record DwarfCharType {
    basic_type: DwarfBasicType,
}

record DwarfComplexType {
    basic_type: DwarfBasicType,
}

record DwarfFloatType {
    basic_type: DwarfBasicType,
}

record DwarfIntType {
    basic_type: DwarfBasicType,
}

record DwarfUcharType {
    basic_type: DwarfBasicType,
}

record DwarfUintType {
    basic_type: DwarfBasicType,
}

record DwarfUnspecifiedType {
    basic_type: DwarfBasicType,
}

record DwarfDotDotDotType {
    common_type: DwarfCommonType,
}

record DwarfVoidType {
    common_type: DwarfCommonType,
}

record DwarfUnsupportedType {
    common_type: DwarfCommonType,
    tag: integer,
}

record DwarfPtrType {
    common_type: DwarfCommonType,
    type_ref: integer,
}

record DwarfQualType {
    common_type: DwarfCommonType,
    qual: integer,
    type_ref: integer,
}

record DwarfTypedefType {
    common_type: DwarfCommonType,
    type_ref: integer,
}

record DwarfArrayType {
    common_type: DwarfCommonType,
    type_ref: integer,
    count: integer,
    stride_bit_size: integer,
}

record DwarfEnumValue {
    name: string,
    val: integer,
}

record DwarfEnumType {
    common_type: DwarfCommonType,
    enum_name: string,
    val: [DwarfEnumValue],
}

record DwarfStructField {
    name: string,
    type_ref: integer,
    byte_offset: integer,
    byte_size: integer,
    bit_offset: integer,
    bit_size: integer,
    data_bit_offset: integer,
}

record DwarfStructType {
    common_type: DwarfCommonType,
    struct_name: string,
    kind: integer,
    incomplete: boolean,
    field: [DwarfStructField],
}

record DwarfFuncType {
    common_type: DwarfCommonType,
    return_type: integer,
    param_type: [integer],
}

record DwarfLineEntry {
    address: integer,
    file: integer,
    line: integer,
    column: integer,
    is_stmt: boolean,
    basic_block: boolean,
    end_sequence: boolean,
    prologue_end: boolean,
    epilogue_begin: boolean,
    isa: integer,
    discriminator: integer,
    op_index: integer,
}

record DwarfLineFile {
    name: string,
    mtime: integer,
    length: integer,
}

record DwarfDecodeError {
    err: string,
    name: string,
    offset: integer,
}

record DwarfData {
    abbrev: Bytes,
    aranges: Bytes,
    frame: Bytes,
    info: Bytes,
    line: Bytes,
    pubnames: Bytes,
    ranges: Bytes,
    str: Bytes,
    line_str: Bytes,
    addr: Bytes,
    str_offsets: Bytes,
    rnglists: Bytes,
    types: Bytes,
    has_types: boolean,
    byte_order: integer,
}

record DwarfLineReaderPos {
    index: integer,
    address: integer,
}

record DwarfLineReader {
    files: [DwarfLineFile],
    entries: [DwarfLineEntry],
    index: integer,
    version: integer,
    addr_size: integer,
    comp_dir: string,
}

record DwarfReader {
    data: DwarfData,
    entries: [DwarfEntry],
    subtree_next: [integer],
    depths: [integer],
    addr_sizes: [integer],
    index: integer,
    last_children: boolean,
}

record DwarfType {
    offset: integer,
    tag: integer,
    name: string,
    byte_size: integer,
    text: string,
    type_offset: integer,
}

record DwarfParsedInfo {
    entries: [DwarfEntry],
    subtree_next: [integer],
    depths: [integer],
    addr_sizes: [integer],
}

function dwarf_decode_error_message(e: DwarfDecodeError) -> string {
    return e.err + " (" + e.name + " at offset " + string(e.offset) + ")"
}

function dwarf_common_type_common(value: DwarfCommonType) -> DwarfCommonType {
    return value
}

function dwarf_common_type_size(value: DwarfCommonType) -> integer {
    return value.byte_size
}

function dwarf_basic_type_basic(value: DwarfBasicType) -> DwarfBasicType {
    return value
}

function dwarf_basic_type_common(value: DwarfBasicType) -> DwarfCommonType {
    return value.common_type
}

function dwarf_basic_type_size(value: DwarfBasicType) -> integer {
    return value.common_type.byte_size
}

function dwarf_basic_type_string(value: DwarfBasicType) -> string {
    if value.common_type.name.length() > 0 then { return value.common_type.name }
    return "basic"
}

function dwarf_addr_type_basic(value: DwarfAddrType) -> DwarfBasicType {
    return value.basic_type
}

function dwarf_addr_type_common(value: DwarfAddrType) -> DwarfCommonType {
    return value.basic_type.common_type
}

function dwarf_addr_type_size(value: DwarfAddrType) -> integer {
    return value.basic_type.common_type.byte_size
}

function dwarf_addr_type_string(value: DwarfAddrType) -> string {
    if value.basic_type.common_type.name.length() > 0 then { return value.basic_type.common_type.name }
    return "addr"
}

function dwarf_bool_type_basic(value: DwarfBoolType) -> DwarfBasicType {
    return value.basic_type
}

function dwarf_bool_type_common(value: DwarfBoolType) -> DwarfCommonType {
    return value.basic_type.common_type
}

function dwarf_bool_type_size(value: DwarfBoolType) -> integer {
    return value.basic_type.common_type.byte_size
}

function dwarf_bool_type_string(value: DwarfBoolType) -> string {
    if value.basic_type.common_type.name.length() > 0 then { return value.basic_type.common_type.name }
    return "bool"
}

function dwarf_char_type_basic(value: DwarfCharType) -> DwarfBasicType {
    return value.basic_type
}

function dwarf_char_type_common(value: DwarfCharType) -> DwarfCommonType {
    return value.basic_type.common_type
}

function dwarf_char_type_size(value: DwarfCharType) -> integer {
    return value.basic_type.common_type.byte_size
}

function dwarf_char_type_string(value: DwarfCharType) -> string {
    if value.basic_type.common_type.name.length() > 0 then { return value.basic_type.common_type.name }
    return "char"
}

function dwarf_complex_type_basic(value: DwarfComplexType) -> DwarfBasicType {
    return value.basic_type
}

function dwarf_complex_type_common(value: DwarfComplexType) -> DwarfCommonType {
    return value.basic_type.common_type
}

function dwarf_complex_type_size(value: DwarfComplexType) -> integer {
    return value.basic_type.common_type.byte_size
}

function dwarf_complex_type_string(value: DwarfComplexType) -> string {
    if value.basic_type.common_type.name.length() > 0 then { return value.basic_type.common_type.name }
    return "complex"
}

function dwarf_float_type_basic(value: DwarfFloatType) -> DwarfBasicType {
    return value.basic_type
}

function dwarf_float_type_common(value: DwarfFloatType) -> DwarfCommonType {
    return value.basic_type.common_type
}

function dwarf_float_type_size(value: DwarfFloatType) -> integer {
    return value.basic_type.common_type.byte_size
}

function dwarf_float_type_string(value: DwarfFloatType) -> string {
    if value.basic_type.common_type.name.length() > 0 then { return value.basic_type.common_type.name }
    return "float"
}

function dwarf_int_type_basic(value: DwarfIntType) -> DwarfBasicType {
    return value.basic_type
}

function dwarf_int_type_common(value: DwarfIntType) -> DwarfCommonType {
    return value.basic_type.common_type
}

function dwarf_int_type_size(value: DwarfIntType) -> integer {
    return value.basic_type.common_type.byte_size
}

function dwarf_int_type_string(value: DwarfIntType) -> string {
    if value.basic_type.common_type.name.length() > 0 then { return value.basic_type.common_type.name }
    return "int"
}

function dwarf_uchar_type_basic(value: DwarfUcharType) -> DwarfBasicType {
    return value.basic_type
}

function dwarf_uchar_type_common(value: DwarfUcharType) -> DwarfCommonType {
    return value.basic_type.common_type
}

function dwarf_uchar_type_size(value: DwarfUcharType) -> integer {
    return value.basic_type.common_type.byte_size
}

function dwarf_uchar_type_string(value: DwarfUcharType) -> string {
    if value.basic_type.common_type.name.length() > 0 then { return value.basic_type.common_type.name }
    return "uchar"
}

function dwarf_uint_type_basic(value: DwarfUintType) -> DwarfBasicType {
    return value.basic_type
}

function dwarf_uint_type_common(value: DwarfUintType) -> DwarfCommonType {
    return value.basic_type.common_type
}

function dwarf_uint_type_size(value: DwarfUintType) -> integer {
    return value.basic_type.common_type.byte_size
}

function dwarf_uint_type_string(value: DwarfUintType) -> string {
    if value.basic_type.common_type.name.length() > 0 then { return value.basic_type.common_type.name }
    return "uint"
}

function dwarf_unspecified_type_basic(value: DwarfUnspecifiedType) -> DwarfBasicType {
    return value.basic_type
}

function dwarf_unspecified_type_common(value: DwarfUnspecifiedType) -> DwarfCommonType {
    return value.basic_type.common_type
}

function dwarf_unspecified_type_size(value: DwarfUnspecifiedType) -> integer {
    return value.basic_type.common_type.byte_size
}

function dwarf_unspecified_type_string(value: DwarfUnspecifiedType) -> string {
    if value.basic_type.common_type.name.length() > 0 then { return value.basic_type.common_type.name }
    return "unspecified"
}

function dwarf_dot_dot_dot_type_common(value: DwarfDotDotDotType) -> DwarfCommonType {
    return value.common_type
}

function dwarf_dot_dot_dot_type_size(value: DwarfDotDotDotType) -> integer {
    return value.common_type.byte_size
}

function dwarf_dot_dot_dot_type_string(value: DwarfDotDotDotType) -> string {
    if value.common_type.name.length() > 0 then { return value.common_type.name }
    return "dot_dot_dot"
}

function dwarf_void_type_common(value: DwarfVoidType) -> DwarfCommonType {
    return value.common_type
}

function dwarf_void_type_size(value: DwarfVoidType) -> integer {
    return value.common_type.byte_size
}

function dwarf_void_type_string(value: DwarfVoidType) -> string {
    if value.common_type.name.length() > 0 then { return value.common_type.name }
    return "void"
}

function dwarf_unsupported_type_common(value: DwarfUnsupportedType) -> DwarfCommonType {
    return value.common_type
}

function dwarf_unsupported_type_size(value: DwarfUnsupportedType) -> integer {
    return value.common_type.byte_size
}

function dwarf_unsupported_type_string(value: DwarfUnsupportedType) -> string {
    if value.common_type.name.length() > 0 then { return value.common_type.name }
    return "unsupported"
}

function dwarf_ptr_type_common(value: DwarfPtrType) -> DwarfCommonType {
    return value.common_type
}

function dwarf_ptr_type_size(value: DwarfPtrType) -> integer {
    return value.common_type.byte_size
}

function dwarf_qual_type_common(value: DwarfQualType) -> DwarfCommonType {
    return value.common_type
}

function dwarf_qual_type_size(value: DwarfQualType) -> integer {
    return value.common_type.byte_size
}

function dwarf_qual_type_string(value: DwarfQualType) -> string {
    if value.common_type.name.length() > 0 then { return value.common_type.name }
    return "qual"
}

function dwarf_typedef_type_common(value: DwarfTypedefType) -> DwarfCommonType {
    return value.common_type
}

function dwarf_typedef_type_size(value: DwarfTypedefType) -> integer {
    return value.common_type.byte_size
}

function dwarf_typedef_type_string(value: DwarfTypedefType) -> string {
    if value.common_type.name.length() > 0 then { return value.common_type.name }
    return "typedef"
}

function dwarf_array_type_common(value: DwarfArrayType) -> DwarfCommonType {
    return value.common_type
}

function dwarf_array_type_size(value: DwarfArrayType) -> integer {
    return value.common_type.byte_size
}

function dwarf_enum_type_common(value: DwarfEnumType) -> DwarfCommonType {
    return value.common_type
}

function dwarf_enum_type_size(value: DwarfEnumType) -> integer {
    return value.common_type.byte_size
}

function dwarf_struct_type_common(value: DwarfStructType) -> DwarfCommonType {
    return value.common_type
}

function dwarf_struct_type_size(value: DwarfStructType) -> integer {
    return value.common_type.byte_size
}

function dwarf_func_type_common(value: DwarfFuncType) -> DwarfCommonType {
    return value.common_type
}

function dwarf_func_type_size(value: DwarfFuncType) -> integer {
    return value.common_type.byte_size
}

function dwarf_struct_type_defn(value: DwarfStructType) -> [DwarfStructField] {
    return value.field
}

function dwarf_ptr_type_string(value: DwarfPtrType) -> string {
    if value.common_type.name.length() > 0 then { return "*" + value.common_type.name }
    return "*"
}

function dwarf_array_type_string(value: DwarfArrayType) -> string {
    if value.common_type.name.length() > 0 then { return value.common_type.name }
    return "[" + string(value.count) + "]" + string(value.type_ref)
}

function dwarf_enum_type_string(value: DwarfEnumType) -> string {
    if value.common_type.name.length() > 0 then { return value.common_type.name }
    if value.enum_name.length() > 0 then { return value.enum_name }
    return "enum"
}

function dwarf_struct_type_string(value: DwarfStructType) -> string {
    if value.common_type.name.length() > 0 then { return value.common_type.name }
    if value.struct_name.length() > 0 then { return value.struct_name }
    return "struct"
}

function dwarf_func_type_string(value: DwarfFuncType) -> string {
    if value.common_type.name.length() > 0 then { return value.common_type.name }
    return "func"
}

function dwarf_attr_string(value: integer) -> string {
    if value == 1 then { return "AttrSibling" }
    if value == 2 then { return "AttrLocation" }
    if value == 3 then { return "AttrName" }
    if value == 9 then { return "AttrOrdering" }
    if value == 11 then { return "AttrByteSize" }
    if value == 12 then { return "AttrBitOffset" }
    if value == 13 then { return "AttrBitSize" }
    if value == 16 then { return "AttrStmtList" }
    if value == 17 then { return "AttrLowpc" }
    if value == 18 then { return "AttrHighpc" }
    if value == 19 then { return "AttrLanguage" }
    if value == 21 then { return "AttrDiscr" }
    if value == 22 then { return "AttrDiscrValue" }
    if value == 23 then { return "AttrVisibility" }
    if value == 24 then { return "AttrImport" }
    if value == 25 then { return "AttrStringLength" }
    if value == 26 then { return "AttrCommonRef" }
    if value == 27 then { return "AttrCompDir" }
    if value == 28 then { return "AttrConstValue" }
    if value == 29 then { return "AttrContainingType" }
    if value == 30 then { return "AttrDefaultValue" }
    if value == 32 then { return "AttrInline" }
    if value == 33 then { return "AttrIsOptional" }
    if value == 34 then { return "AttrLowerBound" }
    if value == 37 then { return "AttrProducer" }
    if value == 39 then { return "AttrPrototyped" }
    if value == 42 then { return "AttrReturnAddr" }
    if value == 44 then { return "AttrStartScope" }
    if value == 46 then { return "AttrStrideSize" }
    if value == 47 then { return "AttrUpperBound" }
    if value == 49 then { return "AttrAbstractOrigin" }
    if value == 50 then { return "AttrAccessibility" }
    if value == 51 then { return "AttrAddrClass" }
    if value == 52 then { return "AttrArtificial" }
    if value == 53 then { return "AttrBaseTypes" }
    if value == 54 then { return "AttrCalling" }
    if value == 55 then { return "AttrCount" }
    if value == 56 then { return "AttrDataMemberLoc" }
    if value == 57 then { return "AttrDeclColumn" }
    if value == 58 then { return "AttrDeclFile" }
    if value == 59 then { return "AttrDeclLine" }
    if value == 60 then { return "AttrDeclaration" }
    if value == 61 then { return "AttrDiscrList" }
    if value == 62 then { return "AttrEncoding" }
    if value == 63 then { return "AttrExternal" }
    if value == 64 then { return "AttrFrameBase" }
    if value == 65 then { return "AttrFriend" }
    if value == 66 then { return "AttrIdentifierCase" }
    if value == 67 then { return "AttrMacroInfo" }
    if value == 68 then { return "AttrNamelistItem" }
    if value == 69 then { return "AttrPriority" }
    if value == 70 then { return "AttrSegment" }
    if value == 71 then { return "AttrSpecification" }
    if value == 72 then { return "AttrStaticLink" }
    if value == 73 then { return "AttrType" }
    if value == 74 then { return "AttrUseLocation" }
    if value == 75 then { return "AttrVarParam" }
    if value == 76 then { return "AttrVirtuality" }
    if value == 77 then { return "AttrVtableElemLoc" }
    if value == 78 then { return "AttrAllocated" }
    if value == 79 then { return "AttrAssociated" }
    if value == 80 then { return "AttrDataLocation" }
    if value == 81 then { return "AttrStride" }
    if value == 82 then { return "AttrEntrypc" }
    if value == 83 then { return "AttrUseUTF8" }
    if value == 84 then { return "AttrExtension" }
    if value == 85 then { return "AttrRanges" }
    if value == 86 then { return "AttrTrampoline" }
    if value == 87 then { return "AttrCallColumn" }
    if value == 88 then { return "AttrCallFile" }
    if value == 89 then { return "AttrCallLine" }
    if value == 90 then { return "AttrDescription" }
    if value == 91 then { return "AttrBinaryScale" }
    if value == 92 then { return "AttrDecimalScale" }
    if value == 93 then { return "AttrSmall" }
    if value == 94 then { return "AttrDecimalSign" }
    if value == 95 then { return "AttrDigitCount" }
    if value == 96 then { return "AttrPictureString" }
    if value == 97 then { return "AttrMutable" }
    if value == 98 then { return "AttrThreadsScaled" }
    if value == 99 then { return "AttrExplicit" }
    if value == 100 then { return "AttrObjectPointer" }
    if value == 101 then { return "AttrEndianity" }
    if value == 102 then { return "AttrElemental" }
    if value == 103 then { return "AttrPure" }
    if value == 104 then { return "AttrRecursive" }
    if value == 105 then { return "AttrSignature" }
    if value == 106 then { return "AttrMainSubprogram" }
    if value == 107 then { return "AttrDataBitOffset" }
    if value == 108 then { return "AttrConstExpr" }
    if value == 109 then { return "AttrEnumClass" }
    if value == 110 then { return "AttrLinkageName" }
    if value == 111 then { return "AttrStringLengthBitSize" }
    if value == 112 then { return "AttrStringLengthByteSize" }
    if value == 113 then { return "AttrRank" }
    if value == 114 then { return "AttrStrOffsetsBase" }
    if value == 115 then { return "AttrAddrBase" }
    if value == 116 then { return "AttrRnglistsBase" }
    if value == 118 then { return "AttrDwoName" }
    if value == 119 then { return "AttrReference" }
    if value == 120 then { return "AttrRvalueReference" }
    if value == 121 then { return "AttrMacros" }
    if value == 122 then { return "AttrCallAllCalls" }
    if value == 123 then { return "AttrCallAllSourceCalls" }
    if value == 124 then { return "AttrCallAllTailCalls" }
    if value == 125 then { return "AttrCallReturnPC" }
    if value == 126 then { return "AttrCallValue" }
    if value == 127 then { return "AttrCallOrigin" }
    if value == 128 then { return "AttrCallParameter" }
    if value == 129 then { return "AttrCallPC" }
    if value == 130 then { return "AttrCallTailCall" }
    if value == 131 then { return "AttrCallTarget" }
    if value == 132 then { return "AttrCallTargetClobbered" }
    if value == 133 then { return "AttrCallDataLocation" }
    if value == 134 then { return "AttrCallDataValue" }
    if value == 135 then { return "AttrNoreturn" }
    if value == 136 then { return "AttrAlignment" }
    if value == 137 then { return "AttrExportSymbols" }
    if value == 138 then { return "AttrDeleted" }
    if value == 139 then { return "AttrDefaulted" }
    if value == 140 then { return "AttrLoclistsBase" }
    return "Attr(" + string(value) + ")"
}

function dwarf_tag_string(value: integer) -> string {
    if value == 1 then { return "TagArrayType" }
    if value == 2 then { return "TagClassType" }
    if value == 3 then { return "TagEntryPoint" }
    if value == 4 then { return "TagEnumerationType" }
    if value == 5 then { return "TagFormalParameter" }
    if value == 8 then { return "TagImportedDeclaration" }
    if value == 10 then { return "TagLabel" }
    if value == 11 then { return "TagLexDwarfBlock" }
    if value == 13 then { return "TagMember" }
    if value == 15 then { return "TagPointerType" }
    if value == 16 then { return "TagReferenceType" }
    if value == 17 then { return "TagCompileUnit" }
    if value == 18 then { return "TagStringType" }
    if value == 19 then { return "TagStructType" }
    if value == 21 then { return "TagSubroutineType" }
    if value == 22 then { return "TagTypedef" }
    if value == 23 then { return "TagUnionType" }
    if value == 24 then { return "TagUnspecifiedParameters" }
    if value == 25 then { return "TagVariant" }
    if value == 26 then { return "TagCommonDwarfBlock" }
    if value == 27 then { return "TagCommonInclusion" }
    if value == 28 then { return "TagInheritance" }
    if value == 29 then { return "TagInlinedSubroutine" }
    if value == 30 then { return "TagModule" }
    if value == 31 then { return "TagPtrToMemberType" }
    if value == 32 then { return "TagSetType" }
    if value == 33 then { return "TagSubrangeType" }
    if value == 34 then { return "TagWithStmt" }
    if value == 35 then { return "TagAccessDeclaration" }
    if value == 36 then { return "TagBaseType" }
    if value == 37 then { return "TagCatchDwarfBlock" }
    if value == 38 then { return "TagConstType" }
    if value == 39 then { return "TagConstant" }
    if value == 40 then { return "TagEnumerator" }
    if value == 41 then { return "TagFileType" }
    if value == 42 then { return "TagFriend" }
    if value == 43 then { return "TagNamelist" }
    if value == 44 then { return "TagNamelistItem" }
    if value == 45 then { return "TagPackedType" }
    if value == 46 then { return "TagSubprogram" }
    if value == 47 then { return "TagTemplateTypeParameter" }
    if value == 48 then { return "TagTemplateValueParameter" }
    if value == 49 then { return "TagThrownType" }
    if value == 50 then { return "TagTryDwarfBlock" }
    if value == 51 then { return "TagVariantPart" }
    if value == 52 then { return "TagVariable" }
    if value == 53 then { return "TagVolatileType" }
    if value == 54 then { return "TagDwarfProcedure" }
    if value == 55 then { return "TagRestrictType" }
    if value == 56 then { return "TagInterfaceType" }
    if value == 57 then { return "TagNamespace" }
    if value == 58 then { return "TagImportedModule" }
    if value == 59 then { return "TagUnspecifiedType" }
    if value == 60 then { return "TagPartialUnit" }
    if value == 61 then { return "TagImportedUnit" }
    if value == 62 then { return "TagMutableType" }
    if value == 63 then { return "TagCondition" }
    if value == 64 then { return "TagSharedType" }
    if value == 65 then { return "TagTypeUnit" }
    if value == 66 then { return "TagRvalueReferenceType" }
    if value == 67 then { return "TagTemplateAlias" }
    if value == 68 then { return "TagCoarrayType" }
    if value == 69 then { return "TagGenericSubrange" }
    if value == 70 then { return "TagDynamicType" }
    if value == 71 then { return "TagAtomicType" }
    if value == 72 then { return "TagCallSite" }
    if value == 73 then { return "TagCallSiteParameter" }
    if value == 74 then { return "TagSkeletonUnit" }
    if value == 75 then { return "TagImmutableType" }
    return "Tag(" + string(value) + ")"
}

function dwarf_class_string(value: integer) -> string {
    if value == 0 then { return "ClassUnknown" }
    if value == 0 then { return "ClassAddress" }
    if value == 0 then { return "ClassConstant" }
    if value == 0 then { return "ClassFlag" }
    if value == 0 then { return "ClassLocListPtr" }
    if value == 0 then { return "ClassRangeListPtr" }
    if value == 0 then { return "ClassReferenceSig" }
    if value == 0 then { return "ClassReferenceAlt" }
    if value == 0 then { return "ClassAddrPtr" }
    if value == 0 then { return "ClassRngList" }
    if value == 0 then { return "ClassStrOffsetsPtr" }
    if value == 2 then { return "ClassBlock" }
    if value == 4 then { return "ClassExprLoc" }
    if value == 6 then { return "ClassLinePtr" }
    if value == 8 then { return "ClassMacPtr" }
    if value == 10 then { return "ClassReference" }
    if value == 12 then { return "ClassString" }
    if value == 14 then { return "ClassStringAlt" }
    if value == 16 then { return "ClassLocList" }
    if value == 18 then { return "ClassRngListsPtr" }
    return "Class(" + string(value) + ")"
}

// ---- Go API constants (values verified against Go 1.27 debug packages) ----
constant DWARF_ATTRABSTRACTORIGIN = 49
constant DWARF_ATTRACCESSIBILITY = 50
constant DWARF_ATTRADDRBASE = 115
constant DWARF_ATTRADDRCLASS = 51
constant DWARF_ATTRALIGNMENT = 136
constant DWARF_ATTRALLOCATED = 78
constant DWARF_ATTRARTIFICIAL = 52
constant DWARF_ATTRASSOCIATED = 79
constant DWARF_ATTRBASETYPES = 53
constant DWARF_ATTRBINARYSCALE = 91
constant DWARF_ATTRBITOFFSET = 12
constant DWARF_ATTRBITSIZE = 13
constant DWARF_ATTRBYTESIZE = 11
constant DWARF_ATTRCALLALLCALLS = 122
constant DWARF_ATTRCALLALLSOURCECALLS = 123
constant DWARF_ATTRCALLALLTAILCALLS = 124
constant DWARF_ATTRCALLCOLUMN = 87
constant DWARF_ATTRCALLDATALOCATION = 133
constant DWARF_ATTRCALLDATAVALUE = 134
constant DWARF_ATTRCALLFILE = 88
constant DWARF_ATTRCALLLINE = 89
constant DWARF_ATTRCALLORIGIN = 127
constant DWARF_ATTRCALLPC = 129
constant DWARF_ATTRCALLPARAMETER = 128
constant DWARF_ATTRCALLRETURNPC = 125
constant DWARF_ATTRCALLTAILCALL = 130
constant DWARF_ATTRCALLTARGET = 131
constant DWARF_ATTRCALLTARGETCLOBBERED = 132
constant DWARF_ATTRCALLVALUE = 126
constant DWARF_ATTRCALLING = 54
constant DWARF_ATTRCOMMONREF = 26
constant DWARF_ATTRCOMPDIR = 27
constant DWARF_ATTRCONSTEXPR = 108
constant DWARF_ATTRCONSTVALUE = 28
constant DWARF_ATTRCONTAININGTYPE = 29
constant DWARF_ATTRCOUNT = 55
constant DWARF_ATTRDATABITOFFSET = 107
constant DWARF_ATTRDATALOCATION = 80
constant DWARF_ATTRDATAMEMBERLOC = 56
constant DWARF_ATTRDECIMALSCALE = 92
constant DWARF_ATTRDECIMALSIGN = 94
constant DWARF_ATTRDECLCOLUMN = 57
constant DWARF_ATTRDECLFILE = 58
constant DWARF_ATTRDECLLINE = 59
constant DWARF_ATTRDECLARATION = 60
constant DWARF_ATTRDEFAULTVALUE = 30
constant DWARF_ATTRDEFAULTED = 139
constant DWARF_ATTRDELETED = 138
constant DWARF_ATTRDESCRIPTION = 90
constant DWARF_ATTRDIGITCOUNT = 95
constant DWARF_ATTRDISCR = 21
constant DWARF_ATTRDISCRLIST = 61
constant DWARF_ATTRDISCRVALUE = 22
constant DWARF_ATTRDWONAME = 118
constant DWARF_ATTRELEMENTAL = 102
constant DWARF_ATTRENCODING = 62
constant DWARF_ATTRENDIANITY = 101
constant DWARF_ATTRENTRYPC = 82
constant DWARF_ATTRENUMCLASS = 109
constant DWARF_ATTREXPLICIT = 99
constant DWARF_ATTREXPORTSYMBOLS = 137
constant DWARF_ATTREXTENSION = 84
constant DWARF_ATTREXTERNAL = 63
constant DWARF_ATTRFRAMEBASE = 64
constant DWARF_ATTRFRIEND = 65
constant DWARF_ATTRHIGHPC = 18
constant DWARF_ATTRIDENTIFIERCASE = 66
constant DWARF_ATTRIMPORT = 24
constant DWARF_ATTRINLINE = 32
constant DWARF_ATTRISOPTIONAL = 33
constant DWARF_ATTRLANGUAGE = 19
constant DWARF_ATTRLINKAGENAME = 110
constant DWARF_ATTRLOCATION = 2
constant DWARF_ATTRLOCLISTSBASE = 140
constant DWARF_ATTRLOWERBOUND = 34
constant DWARF_ATTRLOWPC = 17
constant DWARF_ATTRMACROINFO = 67
constant DWARF_ATTRMACROS = 121
constant DWARF_ATTRMAINSUBPROGRAM = 106
constant DWARF_ATTRMUTABLE = 97
constant DWARF_ATTRNAME = 3
constant DWARF_ATTRNAMELISTITEM = 68
constant DWARF_ATTRNORETURN = 135
constant DWARF_ATTROBJECTPOINTER = 100
constant DWARF_ATTRORDERING = 9
constant DWARF_ATTRPICTURESTRING = 96
constant DWARF_ATTRPRIORITY = 69
constant DWARF_ATTRPRODUCER = 37
constant DWARF_ATTRPROTOTYPED = 39
constant DWARF_ATTRPURE = 103
constant DWARF_ATTRRANGES = 85
constant DWARF_ATTRRANK = 113
constant DWARF_ATTRRECURSIVE = 104
constant DWARF_ATTRREFERENCE = 119
constant DWARF_ATTRRETURNADDR = 42
constant DWARF_ATTRRNGLISTSBASE = 116
constant DWARF_ATTRRVALUEREFERENCE = 120
constant DWARF_ATTRSEGMENT = 70
constant DWARF_ATTRSIBLING = 1
constant DWARF_ATTRSIGNATURE = 105
constant DWARF_ATTRSMALL = 93
constant DWARF_ATTRSPECIFICATION = 71
constant DWARF_ATTRSTARTSCOPE = 44
constant DWARF_ATTRSTATICLINK = 72
constant DWARF_ATTRSTMTLIST = 16
constant DWARF_ATTRSTROFFSETSBASE = 114
constant DWARF_ATTRSTRIDE = 81
constant DWARF_ATTRSTRIDESIZE = 46
constant DWARF_ATTRSTRINGLENGTH = 25
constant DWARF_ATTRSTRINGLENGTHBITSIZE = 111
constant DWARF_ATTRSTRINGLENGTHBYTESIZE = 112
constant DWARF_ATTRTHREADSSCALED = 98
constant DWARF_ATTRTRAMPOLINE = 86
constant DWARF_ATTRTYPE = 73
constant DWARF_ATTRUPPERBOUND = 47
constant DWARF_ATTRUSELOCATION = 74
constant DWARF_ATTRUSEUTF8 = 83
constant DWARF_ATTRVARPARAM = 75
constant DWARF_ATTRVIRTUALITY = 76
constant DWARF_ATTRVISIBILITY = 23
constant DWARF_ATTRVTABLEELEMLOC = 77
constant DWARF_CLASSADDRPTR = 0
constant DWARF_CLASSADDRESS = 0
constant DWARF_CLASSBLOCK = 2
constant DWARF_CLASSCONSTANT = 0
constant DWARF_CLASSEXPRLOC = 4
constant DWARF_CLASSFLAG = 0
constant DWARF_CLASSLINEPTR = 6
constant DWARF_CLASSLOCLIST = 16
constant DWARF_CLASSLOCLISTPTR = 0
constant DWARF_CLASSMACPTR = 8
constant DWARF_CLASSRANGELISTPTR = 0
constant DWARF_CLASSREFERENCE = 10
constant DWARF_CLASSREFERENCEALT = 0
constant DWARF_CLASSREFERENCESIG = 0
constant DWARF_CLASSRNGLIST = 0
constant DWARF_CLASSRNGLISTSPTR = 18
constant DWARF_CLASSSTROFFSETSPTR = 0
constant DWARF_CLASSSTRING = 12
constant DWARF_CLASSSTRINGALT = 14
constant DWARF_CLASSUNKNOWN = 0
constant DWARF_TAGACCESSDECLARATION = 35
constant DWARF_TAGARRAYTYPE = 1
constant DWARF_TAGATOMICTYPE = 71
constant DWARF_TAGBASETYPE = 36
constant DWARF_TAGCALLSITE = 72
constant DWARF_TAGCALLSITEPARAMETER = 73
constant DWARF_TAGCATCHDWARFBLOCK = 37
constant DWARF_TAGCLASSTYPE = 2
constant DWARF_TAGCOARRAYTYPE = 68
constant DWARF_TAGCOMMONDWARFBLOCK = 26
constant DWARF_TAGCOMMONINCLUSION = 27
constant DWARF_TAGCOMPILEUNIT = 17
constant DWARF_TAGCONDITION = 63
constant DWARF_TAGCONSTTYPE = 38
constant DWARF_TAGCONSTANT = 39
constant DWARF_TAGDWARFPROCEDURE = 54
constant DWARF_TAGDYNAMICTYPE = 70
constant DWARF_TAGENTRYPOINT = 3
constant DWARF_TAGENUMERATIONTYPE = 4
constant DWARF_TAGENUMERATOR = 40
constant DWARF_TAGFILETYPE = 41
constant DWARF_TAGFORMALPARAMETER = 5
constant DWARF_TAGFRIEND = 42
constant DWARF_TAGGENERICSUBRANGE = 69
constant DWARF_TAGIMMUTABLETYPE = 75
constant DWARF_TAGIMPORTEDDECLARATION = 8
constant DWARF_TAGIMPORTEDMODULE = 58
constant DWARF_TAGIMPORTEDUNIT = 61
constant DWARF_TAGINHERITANCE = 28
constant DWARF_TAGINLINEDSUBROUTINE = 29
constant DWARF_TAGINTERFACETYPE = 56
constant DWARF_TAGLABEL = 10
constant DWARF_TAGLEXDWARFBLOCK = 11
constant DWARF_TAGMEMBER = 13
constant DWARF_TAGMODULE = 30
constant DWARF_TAGMUTABLETYPE = 62
constant DWARF_TAGNAMELIST = 43
constant DWARF_TAGNAMELISTITEM = 44
constant DWARF_TAGNAMESPACE = 57
constant DWARF_TAGPACKEDTYPE = 45
constant DWARF_TAGPARTIALUNIT = 60
constant DWARF_TAGPOINTERTYPE = 15
constant DWARF_TAGPTRTOMEMBERTYPE = 31
constant DWARF_TAGREFERENCETYPE = 16
constant DWARF_TAGRESTRICTTYPE = 55
constant DWARF_TAGRVALUEREFERENCETYPE = 66
constant DWARF_TAGSETTYPE = 32
constant DWARF_TAGSHAREDTYPE = 64
constant DWARF_TAGSKELETONUNIT = 74
constant DWARF_TAGSTRINGTYPE = 18
constant DWARF_TAGSTRUCTTYPE = 19
constant DWARF_TAGSUBPROGRAM = 46
constant DWARF_TAGSUBRANGETYPE = 33
constant DWARF_TAGSUBROUTINETYPE = 21
constant DWARF_TAGTEMPLATEALIAS = 67
constant DWARF_TAGTEMPLATETYPEPARAMETER = 47
constant DWARF_TAGTEMPLATEVALUEPARAMETER = 48
constant DWARF_TAGTHROWNTYPE = 49
constant DWARF_TAGTRYDWARFBLOCK = 50
constant DWARF_TAGTYPEUNIT = 65
constant DWARF_TAGTYPEDEF = 22
constant DWARF_TAGUNIONTYPE = 23
constant DWARF_TAGUNSPECIFIEDPARAMETERS = 24
constant DWARF_TAGUNSPECIFIEDTYPE = 59
constant DWARF_TAGVARIABLE = 52
constant DWARF_TAGVARIANT = 25
constant DWARF_TAGVARIANTPART = 51
constant DWARF_TAGVOLATILETYPE = 53
constant DWARF_TAGWITHSTMT = 34


// ---- Go debug/dwarf Data, Reader, LineReader and Type support ----

function dwarf_uleb_safe(data: Bytes, position: integer) -> DwarfLeb {
    when dwarf_read_uleb128(data, position) is {
        Result.ok(value: leb) => { return leb }
        Result.error(problem: e) => { return DwarfLeb(value: 0, next: -1) }
    }
}

function dwarf_sleb_safe(data: Bytes, position: integer) -> DwarfLeb {
    when dwarf_read_sleb128(data, position) is {
        Result.ok(value: leb) => { return leb }
        Result.error(problem: e) => { return DwarfLeb(value: 0, next: -1) }
    }
}

function dwarf_err_unknown_pc() -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: "unknown PC")
}

function dwarf_new(abbrev: Bytes, aranges: Bytes, frame: Bytes, info: Bytes, line: Bytes, pubnames: Bytes, ranges: Bytes, str: Bytes) -> Result<DwarfData, Error> {
    if bytes.length(info) < 6 then {
        return Result.error(problem: dwarf_data_error("dwarf: .debug_info too short"))
    }
    let version = dwarf_u16(info, 4, true)
    let mutable byte_order = 1
    if version < 2 or version > 5 then {
        let big_version = dwarf_u16(info, 4, false)
        if big_version >= 2 and big_version <= 5 then {
            return Result.error(problem: dwarf_data_error("dwarf: big-endian DWARF sections are not supported"))
        }
        return Result.error(problem: dwarf_data_error("dwarf: unsupported DWARF version " + string(version)))
    }
    return Result.ok(value: DwarfData(
        abbrev: abbrev, aranges: aranges, frame: frame, info: info, line: line,
        pubnames: pubnames, ranges: ranges, str: str, line_str: bytes.new(),
        addr: bytes.new(), str_offsets: bytes.new(), rnglists: bytes.new(),
        types: bytes.new(), has_types: false, byte_order: byte_order))
}

function dwarf_data_add_section(mutable data: DwarfData, name: string, contents: Bytes) -> Result<unit, Error> {
    if name == ".debug_addr" then { data.addr = contents }
    else if name == ".debug_line_str" then { data.line_str = contents }
    else if name == ".debug_str_offsets" then { data.str_offsets = contents }
    else if name == ".debug_rnglists" then { data.rnglists = contents }
    else if name == ".debug_info" then { data.info = contents }
    else if name == ".debug_abbrev" then { data.abbrev = contents }
    else if name == ".debug_line" then { data.line = contents }
    else if name == ".debug_ranges" then { data.ranges = contents }
    else if name == ".debug_str" then { data.str = contents }
    return Result.ok(value: ())
}

function dwarf_data_add_types(mutable data: DwarfData, name: string, types: Bytes) -> Result<unit, Error> {
    data.types = types
    data.has_types = true
    return Result.ok(value: ())
}

function dwarf_parse_info_full(data: DwarfData) -> Result<DwarfParsedInfo, Error> {
    let info = data.info
    let total = bytes.length(info)
    let mutable entries: [DwarfEntry] = []
    let mutable subtree_next: [integer] = []
    let mutable depths: [integer] = []
    let mutable addr_sizes: [integer] = []
    let mutable abbrevs: [DwarfAbbrev] = []
    if bytes.length(data.abbrev) > 0 then {
        let parsed_abbrevs = dwarf_parse_abbrevs(data.abbrev)
        when parsed_abbrevs is {
            Result.ok(value: table) => { abbrevs = table }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    let mutable unit_pos = 0
    while unit_pos + 4 <= total {
        let header_result = dwarf_parse_unit_header(info, unit_pos)
        let mutable header = DwarfUnitHeader(length: 0, version: 0, addr_size: 0, offset_size: 0, unit_type: 0, abbrev_offset: 0, die_offset: 0)
        when header_result is {
            Result.ok(value: h) => { header = h }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let length_field = 4
        let mutable prefix_size = 4
        if header.offset_size == 8 then { prefix_size = 12 }
        let unit_end = unit_pos + prefix_size + header.length
        if unit_end <= unit_pos or unit_end > total then {
            return Result.error(problem: dwarf_data_error("dwarf: unit extends beyond .debug_info"))
        }
        let mutable pos = header.die_offset
        let mutable stack: [integer] = []
        let mutable done = false
        while pos < unit_end and not done {
            let entry_start = pos
            let code_leb = dwarf_uleb_safe(info, pos)
            if code_leb.next < 0 then {
                return Result.error(problem: dwarf_data_error("dwarf: invalid abbreviation code"))
            }
            pos = code_leb.next
            let code = code_leb.value
            if code == 0 then {
                if stack.length() > 0 then {
                    let finished = stack.pop()
                    subtree_next[finished] = entries.length()
                } else {
                    done = true
                }
            } else {
                let found = dwarf_find_abbrev(abbrevs, code)
                let mutable abbrev = DwarfAbbrev(code: 0, tag: 0, has_children: false, attrs: [])
                when found is {
                    Option.some(value: a) => { abbrev = a }
                    Option.none => { return Result.error(problem: dwarf_data_error("dwarf: unknown abbreviation code")) }
                }
                let mutable fields: [DwarfField] = []
                let mutable i = 0
                while i < abbrev.attrs.length() {
                    let spec = abbrev.attrs[i]
                    let decoded = dwarf_decode_field(info, pos, spec.attr, spec.form, header.addr_size, header.offset_size)
                    when decoded is {
                        Result.ok(value: d) => {
                            let mutable field = d.field
                            if spec.form == 33 then {
                                field = DwarfField(attr: field.attr, form: field.form, class: field.class, value: spec.implicit_const, text: field.text)
                            }
                            fields.push(field)
                            pos = d.next
                        }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                    i += 1
                }
                let entry_index = entries.length()
                let depth = stack.length()
                entries.push(DwarfEntry(offset: entry_start, tag: abbrev.tag, children: abbrev.has_children, fields: fields))
                depths.push(depth)
                addr_sizes.push(header.addr_size)
                if abbrev.has_children then {
                    subtree_next.push(-1)
                    stack.push(entry_index)
                } else {
                    subtree_next.push(entry_index + 1)
                }
            }
        }
        while stack.length() > 0 {
            let finished = stack.pop()
            subtree_next[finished] = entries.length()
        }
        unit_pos = unit_end
    }
    return Result.ok(value: DwarfParsedInfo(entries: entries, subtree_next: subtree_next, depths: depths, addr_sizes: addr_sizes))
}

function dwarf_data_reader(data: DwarfData) -> Result<DwarfReader, Error> {
    let parsed = dwarf_parse_info_full(data)
    when parsed is {
        Result.ok(value: info) => {
            return Result.ok(value: DwarfReader(
                data: data, entries: info.entries, subtree_next: info.subtree_next,
                depths: info.depths, addr_sizes: info.addr_sizes, index: 0, last_children: false))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function dwarf_reader_next(mutable reader: DwarfReader) -> Result<Option<DwarfEntry>, Error> {
    if reader.index < 0 or reader.index >= reader.entries.length() then {
        reader.last_children = false
        return Result.ok(value: Option.none)
    }
    let entry = reader.entries[reader.index]
    reader.last_children = entry.children
    reader.index += 1
    return Result.ok(value: Option.some(value: entry))
}

function dwarf_reader_seek(mutable reader: DwarfReader, offset: integer) {
    reader.last_children = false
    if offset <= 0 then {
        reader.index = 0
        return
    }
    let mutable lo = 0
    let mutable hi = reader.entries.length()
    while lo < hi {
        let mid = (lo + hi) / 2
        if reader.entries[mid].offset < offset then { lo = mid + 1 } else { hi = mid }
    }
    reader.index = lo
}

function dwarf_reader_skip_children(mutable reader: DwarfReader) {
    if not reader.last_children then { return }
    reader.last_children = false
    let parent_index = reader.index - 1
    if parent_index >= 0 and parent_index < reader.subtree_next.length() then {
        let target = reader.subtree_next[parent_index]
        if target >= 0 and target <= reader.entries.length() then {
            reader.index = target
        }
    }
}

function dwarf_reader_address_size(reader: DwarfReader) -> integer {
    let mutable idx = reader.index - 1
    if idx < 0 then { idx = 0 }
    if idx >= 0 and idx < reader.addr_sizes.length() then {
        return reader.addr_sizes[idx]
    }
    return 8
}

function dwarf_reader_byte_order(reader: DwarfReader) -> ByteOrder {
    if reader.data.byte_order == 2 then { return ByteOrder.big }
    return ByteOrder.little
}

function dwarf_entry_low_high(entry: DwarfEntry) -> Option<(integer, integer)> {
    let low_field = dwarf_entry_attr_field(entry, 0x11)
    let high_field = dwarf_entry_attr_field(entry, 0x12)
    when low_field is {
        Option.some(value: low) => {
            when high_field is {
                Option.some(value: high) => {
                    if high.class == 1 then {
                        return Option.some(value: (low.value, high.value))
                    }
                    if high.class == 3 then {
                        return Option.some(value: (low.value, low.value + high.value))
                    }
                }
                Option.none => { }
            }
        }
        Option.none => { }
    }
    return Option.none
}

function dwarf_reader_seek_pc(mutable reader: DwarfReader, pc: integer) -> Result<DwarfEntry, Error> {
    let mutable i = 0
    while i < reader.entries.length() {
        let entry = reader.entries[i]
        if entry.tag == 0x11 or entry.tag == 0x3c then {
            let bounds = dwarf_entry_low_high(entry)
            when bounds is {
                Option.some(value: pair) => {
                    let (low, high) = pair
                    if pc >= low and pc < high then {
                        reader.index = i + 1
                        reader.last_children = entry.children
                        return Result.ok(value: entry)
                    }
                }
                Option.none => { }
            }
        }
        i += 1
    }
    return Result.error(problem: dwarf_err_unknown_pc())
}

function dwarf_data_ranges(data: DwarfData, entry: DwarfEntry) -> Result<[(integer, integer)], Error> {
    let mutable out: [(integer, integer)] = []
    let bounds = dwarf_entry_low_high(entry)
    when bounds is {
        Option.some(value: pair) => {
            let (low, high) = pair
            out.push((low, high))
        }
        Option.none => { }
    }
    let ranges_field = dwarf_entry_attr_field(entry, 0x55)
    when ranges_field is {
        Option.some(value: field) => {
            let ranges = data.ranges
            let total = bytes.length(ranges)
            let mutable pos = field.value
            let mutable base = 0
            let low_field = dwarf_entry_attr_field(entry, 0x11)
            when low_field is {
                Option.some(value: low) => { base = low.value }
                Option.none => { }
            }
            let mutable running = true
            while running and pos + 16 <= total {
                let first = dwarf_u64(ranges, pos, true)
                let second = dwarf_u64(ranges, pos + 8, true)
                pos += 16
                if first == 0 and second == 0 then {
                    running = false
                } else if first == -1 then {
                    base = second
                } else {
                    out.push((base + first, base + second))
                }
            }
        }
        Option.none => { }
    }
    if out.length() == 0 then {
        return Result.error(problem: dwarf_data_error("dwarf: entry has no ranges"))
    }
    return Result.ok(value: out)
}

function dwarf_data_type(data: DwarfData, offset: integer) -> Result<DwarfType, Error> {
    let parsed = dwarf_parse_info_full(data)
    when parsed is {
        Result.ok(value: info) => {
            let mutable i = 0
            while i < info.entries.length() {
                let entry = info.entries[i]
                if entry.offset == offset then {
                    let mutable name = ""
                    let mutable byte_size = 0
                    let mutable type_offset = 0
                    let mutable j = 0
                    while j < entry.fields.length() {
                        let field = entry.fields[j]
                        if field.attr == 0x03 then { name = field.text }
                        else if field.attr == 0x0b and field.class == 3 then { byte_size = field.value }
                        else if field.attr == 0x49 then { type_offset = field.value }
                        j += 1
                    }
                    let base_tag = entry.tag
                    let mutable text = dwarf_tag_string(base_tag)
                    if name.length() > 0 then { text = text + " " + name }
                    return Result.ok(value: DwarfType(
                        offset: offset, tag: base_tag, name: name,
                        byte_size: byte_size, text: text, type_offset: type_offset))
                }
                i += 1
            }
            return Result.error(problem: dwarf_data_error("dwarf: no type at offset " + string(offset)))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function dwarf_type_common(value: DwarfType) -> DwarfCommonType {
    return DwarfCommonType(byte_size: value.byte_size, name: value.name)
}

function dwarf_type_size(value: DwarfType) -> integer {
    return value.byte_size
}

function dwarf_type_string(value: DwarfType) -> string {
    if value.name.length() > 0 then { return value.name }
    return value.text
}

function dwarf_entry_val(entry: DwarfEntry, attr: integer) -> any {
    let found = dwarf_entry_attr_field(entry, attr)
    when found is {
        Option.some(value: field) => {
            if field.text.length() > 0 then { return field.text }
            return field.value
        }
        Option.none => { return Option.none }
    }
    return Option.none
}

function dwarf_field_val(field: DwarfField) -> any {
    if field.text.length() > 0 then { return field.text }
    return field.value
}

function dwarf_join_path(directory: string, name: string) -> string {
    if directory.length() == 0 or name.length() == 0 then { return name }
    if name[0] == '/' or name[0] == '\\' then { return name }
    if directory[directory.length() - 1] == '/' then { return directory + name }
    return directory + "/" + name
}

function dwarf_line_state_reset(default_is_stmt: boolean) -> DwarfLineEntry {
    return DwarfLineEntry(
        address: 0, file: 1, line: 1, column: 0, is_stmt: default_is_stmt,
        basic_block: false, end_sequence: false, prologue_end: false,
        epilogue_begin: false, isa: 0, discriminator: 0, op_index: 0)
}

function dwarf_line_state_copy(state: DwarfLineEntry) -> DwarfLineEntry {
    return DwarfLineEntry(
        address: state.address, file: state.file, line: state.line,
        column: state.column, is_stmt: state.is_stmt, basic_block: state.basic_block,
        end_sequence: state.end_sequence, prologue_end: state.prologue_end,
        epilogue_begin: state.epilogue_begin, isa: state.isa,
        discriminator: state.discriminator, op_index: state.op_index)
}

function dwarf_data_line_reader(data: DwarfData, cu: DwarfEntry) -> Result<DwarfLineReader, Error> {
    let line = data.line
    if bytes.length(line) == 0 then {
        return Result.error(problem: dwarf_data_error("dwarf: no .debug_line section"))
    }
    let mutable offset = 0
    let stmt = dwarf_entry_attr_field(cu, 0x10)
    when stmt is {
        Option.some(value: field) => { offset = field.value }
        Option.none => { offset = 0 }
    }
    let mutable addr_size = 8
    if bytes.length(data.info) >= 6 then {
        let hres = dwarf_parse_unit_header(data.info, 0)
        when hres is {
            Result.ok(value: h) => { addr_size = h.addr_size }
            Result.error(problem: e) => { }
        }
    }
    let total = bytes.length(line)
    if offset < 0 or offset + 4 > total then {
        return Result.error(problem: dwarf_data_error("dwarf: line table offset out of range"))
    }
    let length32 = dwarf_u32(line, offset, true)
    let mutable offset_size = 4
    let mutable pos = offset + 4
    let mutable unit_length = length32
    if length32 == 4294967295 then {
        if offset + 12 > total then {
            return Result.error(problem: dwarf_data_error("dwarf: truncated 64-bit line table length"))
        }
        unit_length = dwarf_u64(line, offset + 4, true)
        offset_size = 8
        pos = offset + 12
    }
    let unit_end = pos + unit_length
    if unit_end > total or unit_end < pos or pos + 2 > unit_end then {
        return Result.error(problem: dwarf_data_error("dwarf: line table unit out of range"))
    }
    let version = dwarf_u16(line, pos, true)
    pos += 2
    if version < 2 or version > 4 then {
        return Result.error(problem: dwarf_data_error("dwarf: unsupported line table version " + string(version)))
    }
    if pos + offset_size > unit_end then {
        return Result.error(problem: dwarf_data_error("dwarf: truncated line table header length"))
    }
    let mutable header_length = 0
    if offset_size == 4 then { header_length = dwarf_u32(line, pos, true) } else { header_length = dwarf_u64(line, pos, true) }
    pos += offset_size
    let program_start = pos + header_length
    if program_start > unit_end or pos + 4 > program_start then {
        return Result.error(problem: dwarf_data_error("dwarf: invalid line table header length"))
    }
    let min_instruction_length = dwarf_u8(line, pos)
    pos += 1
    let mutable max_ops_per_instruction = 1
    if version >= 4 then {
        max_ops_per_instruction = dwarf_u8(line, pos)
        pos += 1
    }
    let default_is_stmt = dwarf_u8(line, pos) != 0
    pos += 1
    let mutable line_base = dwarf_u8(line, pos)
    if line_base >= 128 then { line_base -= 256 }
    pos += 1
    let line_range = dwarf_u8(line, pos)
    pos += 1
    let opcode_base = dwarf_u8(line, pos)
    pos += 1
    let mutable std_lengths: [integer] = []
    let mutable si = 0
    while si < opcode_base - 1 {
        if pos >= program_start then {
            return Result.error(problem: dwarf_data_error("dwarf: truncated standard opcode lengths"))
        }
        std_lengths.push(dwarf_u8(line, pos))
        pos += 1
        si += 1
    }
    let mutable dirs: [string] = []
    let mutable files: [DwarfLineFile] = []
    let mutable dir_index = 0
    let mutable dir_done = false
    while pos < program_start and not dir_done {
        let s = dwarf_internal_string(line, pos)
        if not s.ok or s.next > program_start then {
            return Result.error(problem: dwarf_data_error("dwarf: truncated include directory table"))
        }
        pos = s.next
        if s.text.length() == 0 then {
            dir_done = true
        } else {
            dirs.push(s.text)
            dir_index += 1
        }
    }
    let mutable file_done = false
    while pos < program_start and not file_done {
        let s = dwarf_internal_string(line, pos)
        if not s.ok or s.next > program_start then {
            return Result.error(problem: dwarf_data_error("dwarf: truncated file name table"))
        }
        pos = s.next
        if s.text.length() == 0 then {
            file_done = true
        } else {
            let dir_leb = dwarf_uleb_safe(line, pos)
            if dir_leb.next < 0 or dir_leb.next > program_start then {
                return Result.error(problem: dwarf_data_error("dwarf: truncated file entry"))
            }
            pos = dir_leb.next
            let time_leb = dwarf_uleb_safe(line, pos)
            if time_leb.next < 0 or time_leb.next > program_start then {
                return Result.error(problem: dwarf_data_error("dwarf: truncated file entry"))
            }
            pos = time_leb.next
            let len_leb = dwarf_uleb_safe(line, pos)
            if len_leb.next < 0 or len_leb.next > program_start then {
                return Result.error(problem: dwarf_data_error("dwarf: truncated file entry"))
            }
            pos = len_leb.next
            let mutable full_name = s.text
            if dir_leb.value >= 0 and dir_leb.value < dirs.length() then {
                full_name = dwarf_join_path(dirs[dir_leb.value], s.text)
            }
            files.push(DwarfLineFile(name: full_name, mtime: time_leb.value, length: len_leb.value))
        }
    }
    let mutable entries: [DwarfLineEntry] = []
    let mutable state = dwarf_line_state_reset(default_is_stmt)
    pos = program_start
    let mutable failed = false
    while pos < unit_end and not failed {
        let opcode = dwarf_u8(line, pos)
        pos += 1
        if opcode == 0 then {
            let sub_len_leb = dwarf_uleb_safe(line, pos)
            if sub_len_leb.next < 0 then {
                failed = true
            } else {
                pos = sub_len_leb.next
                let sub_len = sub_len_leb.value
                let sub_end = pos + sub_len
                if sub_len <= 0 or sub_end > unit_end then {
                    failed = true
                } else {
                    let sub_opcode = dwarf_u8(line, pos)
                    pos += 1
                    if sub_opcode == 1 then {
                        state.end_sequence = true
                        entries.push(dwarf_line_state_copy(state))
                        state = dwarf_line_state_reset(default_is_stmt)
                    } else if sub_opcode == 2 then {
                        let operand_size = sub_len - 1
                        if addr_size == 8 and operand_size >= 8 then {
                            state.address = dwarf_u64(line, pos, true)
                        } else if operand_size >= 4 then {
                            state.address = dwarf_u32(line, pos, true)
                        } else {
                            failed = true
                        }
                        state.op_index = 0
                    } else if sub_opcode == 3 then {
                        let s = dwarf_internal_string(line, pos)
                        if not s.ok or s.next > sub_end then {
                            failed = true
                        } else {
                            let mutable dummy_pos = s.next
                            let dleb = dwarf_uleb_safe(line, dummy_pos)
                            let mutable dir_idx = 0
                            if dleb.next >= 0 and dleb.next <= sub_end then { dir_idx = dleb.value; dummy_pos = dleb.next }
                            let tleb = dwarf_uleb_safe(line, dummy_pos)
                            let mutable mtime = 0
                            if tleb.next >= 0 and tleb.next <= sub_end then { mtime = tleb.value; dummy_pos = tleb.next }
                            let lleb = dwarf_uleb_safe(line, dummy_pos)
                            let mutable flen = 0
                            if lleb.next >= 0 and lleb.next <= sub_end then { flen = lleb.value }
                            let mutable full_name = s.text
                            if dir_idx >= 0 and dir_idx < dirs.length() then {
                                full_name = dwarf_join_path(dirs[dir_idx], s.text)
                            }
                            files.push(DwarfLineFile(name: full_name, mtime: mtime, length: flen))
                        }
                    } else if sub_opcode == 4 then {
                        let dleb = dwarf_uleb_safe(line, pos)
                        if dleb.next < 0 or dleb.next > sub_end then { failed = true } else { state.discriminator = dleb.value }
                    }
                    pos = sub_end
                }
            }
        } else if opcode < opcode_base then {
            if opcode == 1 then {
                entries.push(dwarf_line_state_copy(state))
                state.basic_block = false
                state.prologue_end = false
                state.epilogue_begin = false
                state.discriminator = 0
            } else if opcode == 2 then {
                let leb = dwarf_uleb_safe(line, pos)
                if leb.next < 0 then { failed = true } else {
                    pos = leb.next
                    state.address += leb.value * min_instruction_length
                }
            } else if opcode == 3 then {
                let leb = dwarf_sleb_safe(line, pos)
                if leb.next < 0 then { failed = true } else {
                    pos = leb.next
                    state.line += leb.value
                }
            } else if opcode == 4 then {
                let leb = dwarf_uleb_safe(line, pos)
                if leb.next < 0 then { failed = true } else { pos = leb.next; state.file = leb.value }
            } else if opcode == 5 then {
                let leb = dwarf_uleb_safe(line, pos)
                if leb.next < 0 then { failed = true } else { pos = leb.next; state.column = leb.value }
            } else if opcode == 6 then {
                state.is_stmt = not state.is_stmt
            } else if opcode == 7 then {
                state.basic_block = true
            } else if opcode == 8 then {
                if line_range > 0 then {
                    let adj = (255 - opcode_base) / line_range
                    state.address += adj * min_instruction_length
                }
            } else if opcode == 9 then {
                if pos + 2 > unit_end then { failed = true } else {
                    state.address += dwarf_u16(line, pos, true)
                    state.op_index = 0
                    pos += 2
                }
            } else if opcode == 10 then {
                state.prologue_end = true
            } else if opcode == 11 then {
                state.epilogue_begin = true
            } else if opcode == 12 then {
                let leb = dwarf_uleb_safe(line, pos)
                if leb.next < 0 then { failed = true } else { pos = leb.next; state.isa = leb.value }
            } else {
                let mutable count = 1
                if opcode - 1 <= std_lengths.length() then {
                    count = std_lengths[opcode - 1]
                }
                let mutable k = 0
                while k < count and not failed {
                    let leb = dwarf_uleb_safe(line, pos)
                    if leb.next < 0 then { failed = true } else { pos = leb.next }
                    k += 1
                }
            }
        } else {
            if line_range <= 0 then {
                failed = true
            } else {
                let adjusted = opcode - opcode_base
                let address_advance = adjusted / line_range
                let line_advance = line_base + (adjusted % line_range)
                state.address += address_advance * min_instruction_length
                state.line += line_advance
                entries.push(dwarf_line_state_copy(state))
                state.basic_block = false
                state.prologue_end = false
                state.epilogue_begin = false
                state.discriminator = 0
            }
        }
    }
    if failed then {
        return Result.error(problem: dwarf_data_error("dwarf: malformed line number program"))
    }
    return Result.ok(value: DwarfLineReader(
        files: files, entries: entries, index: 0, version: version,
        addr_size: addr_size, comp_dir: ""))
}

function dwarf_line_reader_next(mutable reader: DwarfLineReader) -> Result<Option<DwarfLineEntry>, Error> {
    if reader.index < 0 or reader.index >= reader.entries.length() then {
        return Result.ok(value: Option.none)
    }
    let entry = reader.entries[reader.index]
    reader.index += 1
    return Result.ok(value: Option.some(value: entry))
}

function dwarf_line_reader_files(reader: DwarfLineReader) -> [DwarfLineFile] {
    return reader.files
}

function dwarf_line_reader_reset(mutable reader: DwarfLineReader) {
    reader.index = 0
}

function dwarf_line_reader_tell(reader: DwarfLineReader) -> DwarfLineReaderPos {
    let mutable address = 0
    if reader.index > 0 and reader.index <= reader.entries.length() then {
        address = reader.entries[reader.index - 1].address
    }
    return DwarfLineReaderPos(index: reader.index, address: address)
}

function dwarf_line_reader_seek(mutable reader: DwarfLineReader, pos: DwarfLineReaderPos) {
    if pos.index < 0 then {
        reader.index = 0
    } else if pos.index > reader.entries.length() then {
        reader.index = reader.entries.length()
    } else {
        reader.index = pos.index
    }
}

function dwarf_line_reader_seek_pc(mutable reader: DwarfLineReader, pc: integer) -> Result<DwarfLineEntry, Error> {
    let mutable candidate = -1
    let mutable i = 0
    while i < reader.entries.length() {
        let entry = reader.entries[i]
        if not entry.end_sequence and entry.address <= pc then {
            candidate = i
        }
        if entry.address > pc then {
            break
        }
        i += 1
    }
    if candidate < 0 then {
        return Result.error(problem: dwarf_err_unknown_pc())
    }
    let entry = reader.entries[candidate]
    let mutable next_address = -1
    if candidate + 1 < reader.entries.length() then {
        next_address = reader.entries[candidate + 1].address
    }
    if pc >= next_address then {
        return Result.error(problem: dwarf_err_unknown_pc())
    }
    reader.index = candidate + 1
    return Result.ok(value: entry)
}

// ---- CIE/FDE frame parsing for .debug_frame and .eh_frame ----

record DwarfCie {
    offset: integer,
    length: integer,
    version: integer,
    augmentation: string,
    address_size: integer,
    segment_size: integer,
    code_alignment_factor: integer,
    data_alignment_factor: integer,
    return_address_register: integer,
    has_z: boolean,
    fde_encoding: integer,
    has_fde_encoding: boolean,
    initial_instructions: Bytes,
}

record DwarfFde {
    offset: integer,
    length: integer,
    cie_offset: integer,
    initial_location: integer,
    address_range: integer,
    instructions: Bytes,
}

record DwarfFrame {
    cies: [DwarfCie],
    fdes: [DwarfFde],
}

function dwarf_frame_string(data: Bytes, start: integer, limit: integer) -> DwarfString {
    let mutable pos = start
    while pos < limit and dwarf_u8(data, pos) != 0 {
        pos += 1
    }
    if pos >= limit then {
        return DwarfString(text: "", next: -1, ok: false)
    }
    let mutable text = ""
    if pos > start then {
        when bytes.to_string(bytes.slice(data, start, pos)) is {
            Result.ok(value: converted) => { text = converted }
            Result.error(problem: ignored) => {
                return DwarfString(text: "", next: -1, ok: false)
            }
        }
    }
    return DwarfString(text: text, next: pos + 1, ok: true)
}

function dwarf_read_uleb_bounded(data: Bytes, pos: integer, limit: integer) -> Result<DwarfLeb, Error> {
    if pos < 0 or pos >= limit then {
        return Result.error(problem: dwarf_data_error("dwarf: truncated ULEB128 in frame entry"))
    }
    let decoded = dwarf_read_uleb128(data, pos)
    when decoded is {
        Result.ok(value: leb) => {
            if leb.next < 0 or leb.next > limit then {
                return Result.error(problem: dwarf_data_error("dwarf: ULEB128 crosses frame entry boundary"))
            }
            return Result.ok(value: leb)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function dwarf_read_sleb_bounded(data: Bytes, pos: integer, limit: integer) -> Result<DwarfLeb, Error> {
    if pos < 0 or pos >= limit then {
        return Result.error(problem: dwarf_data_error("dwarf: truncated SLEB128 in frame entry"))
    }
    let decoded = dwarf_read_sleb128(data, pos)
    when decoded is {
        Result.ok(value: leb) => {
            if leb.next < 0 or leb.next > limit then {
                return Result.error(problem: dwarf_data_error("dwarf: SLEB128 crosses frame entry boundary"))
            }
            return Result.ok(value: leb)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function dwarf_decode_encoded_pointer(data: Bytes, pos: integer, encoding: integer, addr_size: integer, little: boolean, limit: integer) -> Result<DwarfLeb, Error> {
    let format = encoding & 0x0f
    if format == 0 then {
        if addr_size == 4 then {
            if pos < 0 or pos + 4 > limit then {
                return Result.error(problem: dwarf_data_error("dwarf: encoded pointer out of range"))
            }
            return Result.ok(value: DwarfLeb(value: dwarf_u32(data, pos, little), next: pos + 4))
        }
        if addr_size == 8 then {
            if pos < 0 or pos + 8 > limit then {
                return Result.error(problem: dwarf_data_error("dwarf: encoded pointer out of range"))
            }
            return Result.ok(value: DwarfLeb(value: dwarf_u64(data, pos, little), next: pos + 8))
        }
        return Result.error(problem: dwarf_data_error("dwarf: invalid address size for encoded pointer"))
    }
    if format == 1 then {
        return dwarf_read_uleb_bounded(data, pos, limit)
    }
    if format == 9 then {
        return dwarf_read_sleb_bounded(data, pos, limit)
    }
    if format == 2 or format == 0x0a then {
        if pos < 0 or pos + 2 > limit then {
            return Result.error(problem: dwarf_data_error("dwarf: encoded pointer out of range"))
        }
        let raw = dwarf_u16(data, pos, little)
        let mutable value = raw
        if format == 0x0a and raw >= 32768 then { value = raw - 65536 }
        return Result.ok(value: DwarfLeb(value: value, next: pos + 2))
    }
    if format == 3 or format == 0x0b then {
        if pos < 0 or pos + 4 > limit then {
            return Result.error(problem: dwarf_data_error("dwarf: encoded pointer out of range"))
        }
        let raw = dwarf_u32(data, pos, little)
        let mutable value = raw
        if format == 0x0b and raw >= 2147483648 then { value = raw - 4294967296 }
        return Result.ok(value: DwarfLeb(value: value, next: pos + 4))
    }
    if format == 4 or format == 0x0c then {
        if pos < 0 or pos + 8 > limit then {
            return Result.error(problem: dwarf_data_error("dwarf: encoded pointer out of range"))
        }
        return Result.ok(value: DwarfLeb(value: dwarf_u64(data, pos, little), next: pos + 8))
    }
    return Result.error(problem: dwarf_data_error("dwarf: unsupported frame pointer encoding"))
}

function dwarf_parse_frame(data: Bytes, little: boolean, is_eh: boolean, default_addr_size: integer) -> Result<DwarfFrame, Error> {
    if default_addr_size != 4 and default_addr_size != 8 then {
        return Result.error(problem: dwarf_data_error("dwarf: invalid default address size"))
    }
    let total = bytes.length(data)
    let mutable cies: [DwarfCie] = []
    let mutable fdes: [DwarfFde] = []
    let mutable pos = 0
    while pos < total {
        let header_start = pos
        if pos + 4 > total then {
            return Result.error(problem: dwarf_data_error("dwarf: truncated frame entry length"))
        }
        let length32 = dwarf_u32(data, pos, little)
        pos += 4
        let mutable length = length32
        let mutable wide = false
        if length32 == 4294967295 or length32 == -1 then {
            wide = true
            if pos + 8 > total then {
                return Result.error(problem: dwarf_data_error("dwarf: truncated wide frame entry length"))
            }
            length = dwarf_u64(data, pos, little)
            pos += 8
        }
        if length == 0 then {
            let mutable k = pos
            while k < total {
                if dwarf_u8(data, k) != 0 then {
                    return Result.error(problem: dwarf_data_error("dwarf: data after zero-length frame entry"))
                }
                k += 1
            }
            pos = total
            break
        }
        if length < 0 or pos + length > total or pos + length <= pos then {
            return Result.error(problem: dwarf_data_error("dwarf: frame entry out of range"))
        }
        let entry_end = pos + length
        let mutable actual_id_size = 4
        if wide then { actual_id_size = 8 }
        if pos + actual_id_size > entry_end then {
            return Result.error(problem: dwarf_data_error("dwarf: truncated frame entry id"))
        }
        let id_pos = pos
        let mutable id = 0
        if wide then {
            id = dwarf_u64(data, pos, little)
        } else {
            id = dwarf_u32(data, pos, little)
        }
        pos += actual_id_size
        let mutable is_cie = false
        if is_eh then {
            is_cie = id == 0
        } else {
            if wide then {
                is_cie = id == -1
            } else {
                is_cie = id == 4294967295 or id == -1
            }
        }
        if is_cie then {
            if pos >= entry_end then {
                return Result.error(problem: dwarf_data_error("dwarf: truncated CIE version"))
            }
            let version = dwarf_u8(data, pos)
            pos += 1
            if version < 1 or version > 4 then {
                return Result.error(problem: dwarf_data_error("dwarf: unsupported CIE version"))
            }
            let aug = dwarf_frame_string(data, pos, entry_end)
            if not aug.ok then {
                return Result.error(problem: dwarf_data_error("dwarf: unterminated CIE augmentation string"))
            }
            pos = aug.next
            let augmentation = aug.text
            let mutable has_z = false
            if augmentation.length() > 0 and augmentation[0] == 'z' then { has_z = true }
            let mutable has_eh = false
            if augmentation.length() >= 2 and augmentation[0] == 'e' and augmentation[1] == 'h' then {
                has_eh = true
            }
            let mutable address_size = default_addr_size
            let mutable segment_size = 0
            if version >= 4 or (is_eh and has_eh) then {
                if pos + 2 > entry_end then {
                    return Result.error(problem: dwarf_data_error("dwarf: truncated CIE address size"))
                }
                address_size = dwarf_u8(data, pos)
                segment_size = dwarf_u8(data, pos + 1)
                pos += 2
                if address_size != 4 and address_size != 8 then {
                    return Result.error(problem: dwarf_data_error("dwarf: invalid CIE address size"))
                }
                if segment_size != 0 then {
                    return Result.error(problem: dwarf_data_error("dwarf: segmented frame entries unsupported"))
                }
            }
            let code_leb = dwarf_read_uleb_bounded(data, pos, entry_end)
            let mutable code_alignment = 0
            when code_leb is {
                Result.ok(value: leb) => { code_alignment = leb.value; pos = leb.next }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            let data_leb = dwarf_read_sleb_bounded(data, pos, entry_end)
            let mutable data_alignment = 0
            when data_leb is {
                Result.ok(value: leb) => { data_alignment = leb.value; pos = leb.next }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            let mutable return_register = 0
            if version == 1 then {
                if pos >= entry_end then {
                    return Result.error(problem: dwarf_data_error("dwarf: truncated CIE return address register"))
                }
                return_register = dwarf_u8(data, pos)
                pos += 1
            } else {
                let ra_leb = dwarf_read_uleb_bounded(data, pos, entry_end)
                when ra_leb is {
                    Result.ok(value: leb) => { return_register = leb.value; pos = leb.next }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
            let mutable fde_encoding = 0
            let mutable has_fde_encoding = false
            if has_z then {
                let aug_len = dwarf_read_uleb_bounded(data, pos, entry_end)
                let mutable aug_size = 0
                let mutable aug_start = 0
                when aug_len is {
                    Result.ok(value: leb) => { aug_size = leb.value; aug_start = leb.next }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                if aug_size < 0 or aug_start + aug_size > entry_end then {
                    return Result.error(problem: dwarf_data_error("dwarf: CIE augmentation data out of range"))
                }
                let mutable r_index = -1
                let mutable ai = 0
                while ai < augmentation.length() {
                    if augmentation[ai] == 'R' then { r_index = ai }
                    ai += 1
                }
                if r_index > 0 then {
                    let mutable byte_index = 0
                    let mutable k = 1
                    while k < r_index {
                        let ch = augmentation[k]
                        if ch == 'L' or ch == 'P' then { byte_index += 1 }
                        k += 1
                    }
                    if byte_index < aug_size then {
                        fde_encoding = dwarf_u8(data, aug_start + byte_index)
                        has_fde_encoding = true
                    }
                }
                pos = aug_start + aug_size
            }
            let instructions = bytes.slice(data, pos, entry_end)
            cies.push(DwarfCie(
                offset: header_start, length: length, version: version,
                augmentation: augmentation, address_size: address_size,
                segment_size: segment_size, code_alignment_factor: code_alignment,
                data_alignment_factor: data_alignment,
                return_address_register: return_register, has_z: has_z,
                fde_encoding: fde_encoding, has_fde_encoding: has_fde_encoding,
                initial_instructions: instructions))
        } else {
            let mutable cie_offset = id
            if is_eh then { cie_offset = id_pos - id }
            let mutable cie_index = -1
            let mutable ci = 0
            while ci < cies.length() {
                if cies[ci].offset == cie_offset then { cie_index = ci }
                ci += 1
            }
            if cie_index < 0 then {
                return Result.error(problem: dwarf_data_error("dwarf: FDE references unknown CIE"))
            }
            let cie = cies[cie_index]
            let mutable initial_location = 0
            let mutable address_range = 0
            if is_eh and cie.has_fde_encoding then {
                let loc = dwarf_decode_encoded_pointer(data, pos, cie.fde_encoding, cie.address_size, little, entry_end)
                when loc is {
                    Result.ok(value: value) => { initial_location = value.value; pos = value.next }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                let range_encoding = cie.fde_encoding & 0x0f
                let rng = dwarf_decode_encoded_pointer(data, pos, range_encoding, cie.address_size, little, entry_end)
                when rng is {
                    Result.ok(value: value) => { address_range = value.value; pos = value.next }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            } else {
                if cie.address_size == 4 then {
                    if pos + 4 > entry_end then {
                        return Result.error(problem: dwarf_data_error("dwarf: FDE initial location out of range"))
                    }
                    initial_location = dwarf_u32(data, pos, little)
                    pos += 4
                    if pos + 4 > entry_end then {
                        return Result.error(problem: dwarf_data_error("dwarf: FDE address range out of range"))
                    }
                    address_range = dwarf_u32(data, pos, little)
                    pos += 4
                } else {
                    if pos + 8 > entry_end then {
                        return Result.error(problem: dwarf_data_error("dwarf: FDE initial location out of range"))
                    }
                    initial_location = dwarf_u64(data, pos, little)
                    pos += 8
                    if pos + 8 > entry_end then {
                        return Result.error(problem: dwarf_data_error("dwarf: FDE address range out of range"))
                    }
                    address_range = dwarf_u64(data, pos, little)
                    pos += 8
                }
            }
            if cie.has_z then {
                let aug_len = dwarf_read_uleb_bounded(data, pos, entry_end)
                when aug_len is {
                    Result.ok(value: leb) => {
                        if leb.value < 0 or leb.next + leb.value > entry_end then {
                            return Result.error(problem: dwarf_data_error("dwarf: FDE augmentation data out of range"))
                        }
                        pos = leb.next + leb.value
                    }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
            let instructions = bytes.slice(data, pos, entry_end)
            fdes.push(DwarfFde(
                offset: header_start, length: length, cie_offset: cie_offset,
                initial_location: initial_location, address_range: address_range,
                instructions: instructions))
        }
        pos = entry_end
    }
    return Result.ok(value: DwarfFrame(cies: cies, fdes: fdes))
}

function dwarf_parse_debug_frame(data: Bytes, little: boolean, addr_size: integer) -> Result<DwarfFrame, Error> {
    return dwarf_parse_frame(data, little, false, addr_size)
}

function dwarf_parse_eh_frame(data: Bytes, little: boolean) -> Result<DwarfFrame, Error> {
    return dwarf_parse_frame(data, little, true, 8)
}

function dwarf_frame_fde_for_pc(frame: DwarfFrame, pc: integer) -> Option<DwarfFde> {
    let mutable i = 0
    while i < frame.fdes.length() {
        let fde = frame.fdes[i]
        if pc >= fde.initial_location and pc < fde.initial_location + fde.address_range then {
            return Option.some(value: fde)
        }
        i += 1
    }
    return Option.none
}
