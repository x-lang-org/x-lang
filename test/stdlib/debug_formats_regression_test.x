import bytes
import dwarf
import errors
import macho
import testing

function make_leb(prefix: integer, prefix_count: integer, last: integer) -> Bytes {
    let data = bytes.new()
    let mutable i = 0
    while i < prefix_count {
        bytes.append(data, prefix)
        i += 1
    }
    bytes.append(data, last)
    return data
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

function expect_uleb(data: Bytes, expected_value: integer, expected_next: integer) {
    when dwarf.read_uleb128(data, 0) is {
        Result.ok(value: leb) => {
            testing.equal(leb.value, expected_value)
            testing.equal(leb.next, expected_next)
        }
        Result.error(problem: e) => { testing.fail("unexpected ULEB error: " + e.message) }
    }
}

function expect_sleb(data: Bytes, expected_value: integer, expected_next: integer) {
    when dwarf.read_sleb128(data, 0) is {
        Result.ok(value: leb) => {
            testing.equal(leb.value, expected_value)
            testing.equal(leb.next, expected_next)
        }
        Result.error(problem: e) => { testing.fail("unexpected SLEB error: " + e.message) }
    }
}

function build_rpath_macho() -> Bytes {
    let data = bytes.new()
    append_u32le(data, 0xfeedfacf)
    append_u32le(data, 16777223)
    append_u32le(data, 3)
    append_u32le(data, 2)
    append_u32le(data, 1)
    append_u32le(data, 32)
    append_u32le(data, 0)
    append_u32le(data, 0)
    append_u32le(data, 0x8000001c)
    append_u32le(data, 32)
    append_u32le(data, 12)
    bytes.append_string(data, "@rpath")
    bytes.append(data, 0)
    while bytes.length(data) < 64 {
        bytes.append(data, 0)
    }
    return data
}

function build_minimal_macho_header() -> Bytes {
    let data = bytes.new()
    append_u32le(data, 0xfeedfacf)
    let mutable i = 4
    while i < 32 {
        bytes.append(data, 0)
        i += 1
    }
    return data
}

function build_fat64_le() -> Bytes {
    let sibling = build_minimal_macho_header()
    let data = bytes.new()
    bytes.append(data, 191)
    bytes.append(data, 186)
    bytes.append(data, 254)
    bytes.append(data, 202)
    append_u32le(data, 1)
    append_u32le(data, 16777223)
    append_u32le(data, 3)
    append_u64le(data, 40)
    append_u64le(data, 32)
    append_u32le(data, 0)
    append_u32le(data, 0)
    bytes.append_bytes(data, sibling)
    return data
}

function main() {
    // ULEB128: 10th payload byte may only contribute bit 63 (0 or 1).
    expect_uleb(make_leb(128, 9, 0), 0, 10)
    expect_uleb(make_leb(128, 9, 1), -9223372036854775807 - 1, 10)
    expect_uleb(make_leb(255, 9, 0), 9223372036854775807, 10)
    expect_uleb(make_leb(255, 9, 1), -1, 10)
    testing.is_true(errors.is_kind(dwarf.read_uleb128(make_leb(128, 9, 2), 0), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(dwarf.read_uleb128(make_leb(128, 9, 127), 0), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(dwarf.read_uleb128(make_leb(128, 9, 128), 0), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(dwarf.read_uleb128(make_leb(255, 9, 2), 0), ErrorKind.invalid_data))

    // SLEB128: 10th byte is restricted to 0x00 (positive) or 0x7f (negative),
    // and negative 10-byte values are sign-extended into signed 64 bits.
    expect_sleb(make_leb(128, 9, 127), -9223372036854775807 - 1, 10)
    expect_sleb(make_leb(255, 9, 0), 9223372036854775807, 10)
    expect_sleb(make_leb(255, 9, 127), -1, 10)
    expect_sleb(make_leb(128, 9, 0), 0, 10)
    expect_sleb(make_leb(255, 8, 127), -1, 9)
    expect_sleb(make_leb(128, 8, 127), 0 - 72057594037927936, 9)
    testing.is_true(errors.is_kind(dwarf.read_sleb128(make_leb(128, 9, 2), 0), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(dwarf.read_sleb128(make_leb(128, 9, 126), 0), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(dwarf.read_sleb128(make_leb(128, 9, 64), 0), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(dwarf.read_sleb128(make_leb(128, 9, 128), 0), ErrorKind.invalid_data))

    // DW_FORM_strp (form 14) is a string-class attribute, not a constant.
    testing.equal(dwarf.form_class(14), 12)
    testing.equal(dwarf.form_class(13), 3)
    testing.equal(dwarf.form_class(8), 12)
    testing.equal(dwarf.form_class(31), 12)

    // LC_RPATH with cmdsize >= 24 must be collected in rpaths, not dylibs.
    when macho.new_file(build_rpath_macho()) is {
        Result.ok(value: file) => {
            testing.equal(file.loads.length(), 1)
            testing.equal(file.dylibs.length(), 0)
            testing.equal(file.rpaths.length(), 1)
            testing.equal(file.rpaths[0].path, "@rpath")
        }
        Result.error(problem: e) => { testing.fail("rpath macho parse failed: " + e.message) }
    }

    // Little-endian fat64 magic BF BA FE CA is accepted and its fields are
    // decoded little-endian with 32-byte fat_arch entries.
    when macho.new_fat_file(build_fat64_le()) is {
        Result.ok(value: fat) => {
            testing.equal(fat.magic, 0xcafebabf)
            testing.equal(fat.arches.length(), 1)
            testing.equal(fat.arches[0].fat_arch_header.cpu, 16777223)
            testing.equal(fat.arches[0].fat_arch_header.offset, 40)
            testing.equal(fat.arches[0].fat_arch_header.size, 32)
            testing.equal(fat.arches[0].file.is_64, true)
        }
        Result.error(problem: e) => { testing.fail("fat64 LE parse failed: " + e.message) }
    }

    write_string("debug_formats_regression_test ok\n")
}
