import bytes
import dwarf
import errors
import testing

function append_u16le(data: Bytes, value: integer) {
    bytes.append(data, value & 255)
    bytes.append(data, (value >> 8) & 255)
}

function append_u32le(data: Bytes, value: integer) {
    bytes.append(data, value & 255)
    bytes.append(data, (value >> 8) & 255)
    bytes.append(data, (value >> 16) & 255)
    bytes.append(data, (value >> 24) & 255)
}

function append_u64le(data: Bytes, value: integer) {
    append_u32le(data, value & 4294967295)
    append_u32le(data, (value >> 32) & 4294967295)
}

function build_abbrev() -> Bytes {
    let data = bytes.new()
    bytes.append(data, 1)
    bytes.append(data, 0x11)
    bytes.append(data, 1)
    bytes.append(data, 0x03)
    bytes.append(data, 0x08)
    bytes.append(data, 0x11)
    bytes.append(data, 0x01)
    bytes.append(data, 0x10)
    bytes.append(data, 0x0b)
    bytes.append(data, 0)
    bytes.append(data, 0)
    bytes.append(data, 2)
    bytes.append(data, 0x2e)
    bytes.append(data, 0)
    bytes.append(data, 0x03)
    bytes.append(data, 0x08)
    bytes.append(data, 0x11)
    bytes.append(data, 0x01)
    bytes.append(data, 0)
    bytes.append(data, 0)
    bytes.append(data, 0)
    return data
}

function build_info() -> Bytes {
    let body = bytes.new()
    bytes.append(body, 1)
    bytes.append_string(body, "hello.c")
    bytes.append(body, 0)
    append_u64le(body, 0x401000)
    bytes.append(body, 7)
    bytes.append(body, 2)
    bytes.append_string(body, "main")
    bytes.append(body, 0)
    append_u64le(body, 0x401010)
    bytes.append(body, 0)
    let info = bytes.new()
    append_u32le(info, 7 + bytes.length(body))
    append_u16le(info, 4)
    append_u32le(info, 0)
    bytes.append(info, 8)
    bytes.append_bytes(info, body)
    return info
}

function main() {
    let uleb_bytes = bytes.new()
    bytes.append(uleb_bytes, 172)
    bytes.append(uleb_bytes, 2)
    let uleb = dwarf.read_uleb128(uleb_bytes, 0)
    when uleb is {
        Result.ok(value: leb) => {
            testing.equal(leb.value, 300)
            testing.equal(leb.next, 2)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let sleb_bytes = bytes.new()
    bytes.append(sleb_bytes, 127)
    let sleb = dwarf.read_sleb128(sleb_bytes, 0)
    when sleb is {
        Result.ok(value: leb) => { testing.equal(leb.value, -1) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let abbrev_data = build_abbrev()
    let abbrevs_result = dwarf.parse_abbrevs(abbrev_data)
    let mutable abbrevs: [DwarfAbbrev] = []
    when abbrevs_result is {
        Result.ok(value: items) => { abbrevs = items }
        Result.error(problem: e) => { testing.fail("abbrev parse failed: " + e.message) }
    }
    testing.equal(abbrevs.length(), 2)
    testing.equal(abbrevs[0].code, 1)
    testing.equal(abbrevs[0].tag, 0x11)
    testing.equal(abbrevs[0].has_children, true)
    testing.equal(abbrevs[0].attrs.length(), 3)
    testing.equal(abbrevs[0].attrs[0].attr, 0x03)
    testing.equal(abbrevs[0].attrs[0].form, 0x08)
    testing.equal(abbrevs[0].attrs[1].form, 0x01)
    testing.equal(abbrevs[1].code, 2)
    testing.equal(abbrevs[1].tag, 0x2e)
    testing.equal(abbrevs[1].has_children, false)
    testing.equal(abbrevs[1].attrs.length(), 2)

    let info = build_info()
    let header_result = dwarf.parse_unit_header(info, 0)
    let mutable header = DwarfUnitHeader(length: 0, version: 0, addr_size: 0, offset_size: 0, unit_type: 0, abbrev_offset: 0, die_offset: 0)
    when header_result is {
        Result.ok(value: h) => { header = h }
        Result.error(problem: e) => { testing.fail("unit header failed: " + e.message) }
    }
    testing.equal(header.version, 4)
    testing.equal(header.addr_size, 8)
    testing.equal(header.offset_size, 4)
    testing.equal(header.abbrev_offset, 0)
    testing.equal(header.die_offset, 11)
    testing.equal(header.length, bytes.length(info) - 4)

    let entries_result = dwarf.parse_entries(info, abbrevs, header.die_offset, header.addr_size, header.offset_size)
    when entries_result is {
        Result.ok(value: entries) => {
            testing.equal(entries.length(), 2)
            testing.equal(entries[0].tag, 0x11)
            testing.equal(entries[0].children, true)
            testing.equal(entries[0].fields.length(), 3)
            testing.equal(entries[0].fields[0].attr, 0x03)
            testing.equal(entries[0].fields[0].text, "hello.c")
            testing.equal(entries[0].fields[0].class, 12)
            testing.equal(entries[0].fields[1].attr, 0x11)
            testing.equal(entries[0].fields[1].value, 0x401000)
            testing.equal(entries[0].fields[1].class, 1)
            testing.equal(entries[0].fields[2].attr, 0x10)
            testing.equal(entries[0].fields[2].value, 7)
            testing.equal(entries[1].tag, 0x2e)
            testing.equal(entries[1].fields[0].text, "main")
            testing.equal(entries[1].fields[1].value, 0x401010)
            when dwarf.entry_attr_field(entries[0], 0x11) is {
                Option.some(value: field) => { testing.equal(field.value, 0x401000) }
                Option.none => { testing.fail("expected AttrLowpc") }
            }
            when dwarf.entry_attr_field(entries[0], 0x99) is {
                Option.some(value: field) => { testing.fail("unexpected attribute") }
                Option.none => { }
            }
        }
        Result.error(problem: e) => { testing.fail("entry parse failed: " + e.message) }
    }
    let bad = bytes.new()
    append_u32le(bad, 10)
    testing.is_true(errors.is_kind(dwarf.parse_unit_header(bad, 0), ErrorKind.invalid_data))
    testing.equal(dwarf.ATTRNAME, 3)
    testing.equal(dwarf.TAGSUBPROGRAM, 0x2e)
    write_string("debug_dwarf_test ok\n")
}
