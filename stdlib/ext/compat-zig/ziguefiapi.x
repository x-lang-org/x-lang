// X standard library compatibility layer: Zig UEFI helpers (module ziguefiapi)
//
// Pure X implementations of UEFI timestamp conversion, MemoryType OEM/vendor
// ranges, MemoryMapSlice access/iteration, OpenProtocolAttributes bit casts,
// HII narrow-glyph parsing, EDID override extraction and status reporting.

module ziguefiapi

import bytes
import errors
import format

record ZigUefiNarrowGlyph {
    unicode_weight: integer,
    attributes: integer,
    glyph_col_1: Bytes,
}

record ZigUefiMemoryDescriptorIterator {
    items: [integer],
    index: integer,
}

function ziguefiapi_leap_year(year: integer) -> boolean {
    if year % 4 != 0 then { return false }
    if year % 100 != 0 then { return true }
    return year % 400 == 0
}

function ziguefiapi_days_in_month(year: integer, month: integer) -> integer {
    if month == 2 then {
        if ziguefiapi_leap_year(year) then { return 29 }
        return 28
    }
    if month == 4 or month == 6 or month == 9 or month == 11 then { return 30 }
    return 31
}

function ziguefiapi_time_to_epoch(year: integer, month: integer, day: integer, hour: integer, minute: integer, second: integer, nanosecond: integer = 0) -> integer {
    let mutable days = 0
    let mutable y = 1970
    while y < year {
        days = days + 365
        if ziguefiapi_leap_year(y) then { days = days + 1 }
        y = y + 1
    }
    let mutable m = 1
    while m < month {
        days = days + ziguefiapi_days_in_month(year, m)
        m = m + 1
    }
    days = days + day - 1
    let seconds = days * 86400 + hour * 3600 + minute * 60 + second
    return seconds * 1000000000 + nanosecond
}

function ziguefiapi_memory_type_from_oem(value: integer) -> integer {
    return 1879048192 + value
}

function ziguefiapi_memory_type_to_oem(memory_type: integer) -> Option<integer> {
    if memory_type < 1879048192 or memory_type > 2147483647 then { return Option.none }
    return Option.some(value: memory_type - 1879048192)
}

function ziguefiapi_memory_type_from_vendor(value: integer) -> integer {
    return 2147483648 + value
}

function ziguefiapi_memory_type_to_vendor(memory_type: integer) -> Option<integer> {
    if memory_type < 2147483648 or memory_type > 4294967295 then { return Option.none }
    return Option.some(value: memory_type - 2147483648)
}

function ziguefiapi_memory_type_format(memory_type: integer) -> string {
    let oem = ziguefiapi_memory_type_to_oem(memory_type)
    when oem is {
        Option.some(value: value) => { return "OEM(" + format.integer(value, 16) + ")" }
        Option.none => { }
    }
    let vendor = ziguefiapi_memory_type_to_vendor(memory_type)
    when vendor is {
        Option.some(value: value) => { return "Vendor(" + format.integer(value, 16) + ")" }
        Option.none => { }
    }
    let names = ["reserved_memory_type", "loader_code", "loader_data", "boot_services_code", "boot_services_data", "runtime_services_code", "runtime_services_data", "conventional_memory", "unusable_memory", "acpi_reclaim_memory", "acpi_memory_nvs", "memory_mapped_io", "memory_mapped_io_port_space", "pal_code", "persistent_memory", "unaccepted_memory", "max_memory_type"]
    if memory_type >= 0 and memory_type < names.length() then {
        return names[memory_type]
    }
    return "INVALID(" + format.integer(memory_type, 16) + ")"
}

function ziguefiapi_memory_map_slice_get(items: [integer], index: integer) -> Option<integer> {
    if index < 0 or index >= items.length() then { return Option.none }
    return Option.some(value: items[index])
}

function ziguefiapi_memory_map_slice_get_unchecked(items: [integer], index: integer) -> integer {
    return items[index]
}

function ziguefiapi_memory_map_slice_iterator(items: [integer]) -> [integer] {
    return items
}

function ziguefiapi_memory_descriptor_iterator_init(items: [integer]) -> ZigUefiMemoryDescriptorIterator {
    return ZigUefiMemoryDescriptorIterator(items: items, index: 0)
}

function ziguefiapi_memory_descriptor_iterator_next(mutable iterator: ZigUefiMemoryDescriptorIterator) -> Option<integer> {
    if iterator.index >= iterator.items.length() then { return Option.none }
    let value = iterator.items[iterator.index]
    iterator.index = iterator.index + 1
    return Option.some(value: value)
}

function ziguefiapi_open_protocol_attributes_from_bits(bits: integer) -> integer {
    return bits & 63
}

function ziguefiapi_open_protocol_attributes_to_bits(attributes: integer) -> integer {
    return attributes & 4294967295
}

function ziguefiapi_byte(data: Bytes, index: integer) -> integer {
    let item = bytes.get(data, index)
    when item is {
        Option.some(value: value) => { return value }
        Option.none => { return 0 }
    }
    return 0
}

function ziguefiapi_hii_get_narrow_glyphs(data: Bytes, offset: integer = 0, count: integer = -1) -> [ZigUefiNarrowGlyph] {
    let available = (bytes.length(data) - offset) / 22
    let mutable total = available
    if count >= 0 and count < total then { total = count }
    let mutable out: [ZigUefiNarrowGlyph] = []
    let mutable i = 0
    while i < total {
        let base = offset + i * 22
        let weight = ziguefiapi_byte(data, base) | (ziguefiapi_byte(data, base + 1) << 8)
        let attributes = ziguefiapi_byte(data, base + 2)
        let columns = bytes.new(19)
        let mutable j = 0
        while j < 19 {
            bytes.append(columns, ziguefiapi_byte(data, base + 3 + j))
            j = j + 1
        }
        out.push(ZigUefiNarrowGlyph(unicode_weight: weight, attributes: attributes, glyph_col_1: columns))
        i = i + 1
    }
    return out
}

function ziguefiapi_edid_get_edid(data: Bytes, offset: integer = 0, length: integer = 128) -> Result<Bytes, Error> {
    if offset < 0 or length < 0 or offset + length > bytes.length(data) then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "EDID override buffer too small"))
    }
    if length < 128 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "EDID block must be at least 128 bytes"))
    }
    return Result.ok(value: bytes.slice(data, offset, offset + length))
}

function ziguefiapi_unexpected_status(status: integer) -> Result<unit, Error> {
    return Result.error(problem: errors.new(kind: ErrorKind.other, message: "unexpected UEFI status 0x" + format.integer(status, 16), code: status))
}
