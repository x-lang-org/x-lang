import bytes
import errors
import plan9obj
import testing

function append_u32be(data: Bytes, value: integer) {
    bytes.append(data, (value >> 24) & 255)
    bytes.append(data, (value >> 16) & 255)
    bytes.append(data, (value >> 8) & 255)
    bytes.append(data, value & 255)
}

function append_sym(data: Bytes, value: integer, type_code: integer, name: string) {
    append_u32be(data, value)
    bytes.append(data, type_code)
    let mutable i = 0
    while i < name.length() {
        bytes.append(data, name[i] as integer)
        i += 1
    }
    bytes.append(data, 0)
}

function build_plan9() -> Bytes {
    let syms = bytes.new()
    append_sym(syms, 1, 102, "main.go")
    append_sym(syms, 0x1020, 84, "main.main")
    let data = bytes.new()
    append_u32be(data, 491)
    append_u32be(data, 4)
    append_u32be(data, 4)
    append_u32be(data, 8)
    append_u32be(data, bytes.length(syms))
    append_u32be(data, 0x1000)
    append_u32be(data, 0)
    append_u32be(data, 0)
    bytes.append(data, 0xDE)
    bytes.append(data, 0xAD)
    bytes.append(data, 0xBE)
    bytes.append(data, 0xEF)
    bytes.append(data, 1)
    bytes.append(data, 2)
    bytes.append(data, 3)
    bytes.append(data, 4)
    bytes.append_bytes(data, syms)
    return data
}

function main() {
    let data = build_plan9()
    let parsed = plan9obj.new_file(data)
    let mutable file = Plan9File(file_header: Plan9FileHeader(magic: 0, bss: 0, entry: 0, ptr_size: 0, load_address: 0, hdr_size: 0), sections: [], data: data)
    when parsed is {
        Result.ok(value: f) => { file = f }
        Result.error(problem: e) => { testing.fail("plan9obj parse failed: " + e.message) }
    }
    testing.equal(file.file_header.magic, 491)
    testing.equal(file.file_header.ptr_size, 4)
    testing.equal(file.file_header.entry, 0x1000)
    testing.equal(file.file_header.bss, 8)
    testing.equal(file.file_header.load_address, 0x1000)
    testing.equal(file.file_header.hdr_size, 32)
    testing.equal(file.sections.length(), 5)
    testing.equal(file.sections[0].section_header.name, "text")
    testing.equal(file.sections[0].section_header.offset, 32)
    testing.equal(file.sections[0].section_header.size, 4)
    testing.equal(file.sections[1].section_header.name, "data")
    testing.equal(file.sections[1].section_header.offset, 36)
    testing.equal(file.sections[2].section_header.name, "syms")
    testing.equal(file.sections[2].section_header.offset, 40)
    let text = plan9obj.section_data(file.sections[0])
    when text is {
        Result.ok(value: raw) => {
            testing.equal(bytes.length(raw), 4)
            testing.equal(_runtime_bytes_get(raw, 0), 222)
            testing.equal(_runtime_bytes_get(raw, 3), 239)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let found = plan9obj.file_section(file, "syms")
    when found is {
        Option.some(value: s) => { testing.equal(s.section_header.size, bytes.length(data) - 40) }
        Option.none => { testing.fail("expected syms section") }
    }
    let symbols = plan9obj.file_symbols(file)
    when symbols is {
        Result.ok(value: syms) => {
            testing.equal(syms.length(), 2)
            testing.equal(syms[0].name, "main.go")
            testing.equal(syms[0].type_value, 102)
            testing.equal(syms[0].value, 1)
            testing.equal(syms[1].name, "main.main")
            testing.equal(syms[1].type_value, 84)
            testing.equal(syms[1].value, 0x1020)
        }
        Result.error(problem: e) => { testing.fail("symbols failed: " + e.message) }
    }
    let bad = bytes.new()
    append_u32be(bad, 12345)
    append_u32be(bad, 0)
    append_u32be(bad, 0)
    append_u32be(bad, 0)
    append_u32be(bad, 0)
    append_u32be(bad, 0)
    append_u32be(bad, 0)
    append_u32be(bad, 0)
    testing.is_true(errors.is_kind(plan9obj.new_file(bad), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(plan9obj.open("missing-plan9-file"), ErrorKind.not_found))
    write_string("debug_plan9obj_test ok\n")
}
