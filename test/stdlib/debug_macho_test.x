import bytes
import errors
import macho
import testing

function pad_to(data: Bytes, offset: integer) {
    while bytes.length(data) < offset {
        bytes.append(data, 0)
    }
}

function put_u16(data: Bytes, offset: integer, value: integer) {
    bytes.set(data, offset, value & 255)
    bytes.set(data, offset + 1, (value >> 8) & 255)
}

function put_u32(data: Bytes, offset: integer, value: integer) {
    bytes.set(data, offset, value & 255)
    bytes.set(data, offset + 1, (value >> 8) & 255)
    bytes.set(data, offset + 2, (value >> 16) & 255)
    bytes.set(data, offset + 3, (value >> 24) & 255)
}

function put_u64(data: Bytes, offset: integer, value: integer) {
    put_u32(data, offset, value & 4294967295)
    put_u32(data, offset + 4, (value >> 32) & 4294967295)
}

function append_u32(data: Bytes, value: integer) {
    bytes.append(data, value & 255)
    bytes.append(data, (value >> 8) & 255)
    bytes.append(data, (value >> 16) & 255)
    bytes.append(data, (value >> 24) & 255)
}

function append_u64(data: Bytes, value: integer) {
    append_u32(data, value & 4294967295)
    append_u32(data, (value >> 32) & 4294967295)
}

function append_fixed16(data: Bytes, text: string) {
    let mutable i = 0
    while i < 16 {
        if i < text.length() then {
            bytes.append(data, text[i] as integer)
        } else {
            bytes.append(data, 0)
        }
        i += 1
    }
}

function build_macho() -> Bytes {
    let data = bytes.new(512)
    pad_to(data, 32)
    put_u32(data, 0, 0xfeedfacf)
    bytes.set(data, 1, 250)
    bytes.set(data, 2, 237)
    bytes.set(data, 3, 254)
    put_u32(data, 4, 16777223)
    put_u32(data, 8, 3)
    put_u32(data, 12, 2)
    put_u32(data, 16, 3)
    put_u32(data, 20, 224)
    put_u32(data, 24, 0)
    put_u32(data, 28, 0)
    pad_to(data, 32)
    append_u32(data, 25)
    append_u32(data, 152)
    append_fixed16(data, "__TEXT")
    append_u64(data, 0x100000000)
    append_u64(data, 0x1000)
    append_u64(data, 0)
    append_u64(data, 0x200)
    append_u32(data, 7)
    append_u32(data, 5)
    append_u32(data, 1)
    append_u32(data, 0)
    append_fixed16(data, "__text")
    append_fixed16(data, "__TEXT")
    append_u64(data, 0x100000f00)
    append_u64(data, 4)
    append_u32(data, 0x140)
    append_u32(data, 4)
    append_u32(data, 0)
    append_u32(data, 0)
    append_u32(data, 0x80000400)
    append_u32(data, 0)
    append_u32(data, 0)
    append_u32(data, 0)
    append_u32(data, 2)
    append_u32(data, 24)
    append_u32(data, 0x110)
    append_u32(data, 2)
    append_u32(data, 0x130)
    append_u32(data, 14)
    append_u32(data, 12)
    append_u32(data, 48)
    append_u32(data, 24)
    append_u32(data, 2)
    append_u32(data, 0x10000)
    append_u32(data, 0x10000)
    bytes.append_string(data, "libSystem.B.dylib")
    bytes.append(data, 0)
    pad_to(data, 0x110)
    append_u32(data, 1)
    bytes.append(data, 15)
    bytes.append(data, 1)
    bytes.append(data, 0)
    bytes.append(data, 0)
    append_u64(data, 0x100000f00)
    append_u32(data, 7)
    bytes.append(data, 15)
    bytes.append(data, 1)
    bytes.append(data, 0)
    bytes.append(data, 0)
    append_u64(data, 0x100000f40)
    pad_to(data, 0x130)
    bytes.append_string(data, "\0_main\0helper\0")
    pad_to(data, 0x140)
    bytes.append(data, 17)
    bytes.append(data, 34)
    bytes.append(data, 51)
    bytes.append(data, 68)
    pad_to(data, 0x200)
    return data
}

function main() {
    let data = build_macho()
    let parsed = macho.new_file(data)
    let mutable file = MachoFile(file_header: MachoFileHeader(magic: 0, cpu: 0, sub_cpu: 0, type_value: 0, ncmd: 0, cmdsz: 0, flags: 0), loads: [], segments: [], sections: [], symtab: Option.none, dysymtab: Option.none, dylibs: [], rpaths: [], threads: [], byte_order: 0, data: data, is_64: true)
    when parsed is {
        Result.ok(value: f) => { file = f }
        Result.error(problem: e) => { testing.fail("macho parse failed: " + e.message) }
    }
    testing.equal(file.file_header.magic, 0xfeedfacf)
    testing.equal(file.file_header.cpu, 16777223)
    testing.equal(file.file_header.type_value, 2)
    testing.equal(file.file_header.ncmd, 3)
    testing.equal(file.is_64, true)
    testing.equal(file.byte_order, 1)
    testing.equal(file.loads.length(), 3)
    testing.equal(file.segments.length(), 1)
    testing.equal(file.segments[0].segment_header.name, "__TEXT")
    testing.equal(file.segments[0].segment_header.addr, 0x100000000)
    testing.equal(file.segments[0].segment_header.filesz, 0x200)
    testing.equal(file.segments[0].segment_header.nsect, 1)
    testing.equal(bytes.length(macho.segment_data(file.segments[0])), 0x200)
    testing.equal(file.sections.length(), 1)
    testing.equal(file.sections[0].section_header.name, "__text")
    testing.equal(file.sections[0].section_header.seg, "__TEXT")
    testing.equal(file.sections[0].section_header.addr, 0x100000f00)
    testing.equal(file.sections[0].section_header.offset, 0x140)
    testing.equal(file.sections[0].section_header.size, 4)
    let section_data = macho.section_data(file.sections[0])
    when section_data is {
        Result.ok(value: raw) => {
            testing.equal(bytes.length(raw), 4)
            testing.equal(_runtime_bytes_get(raw, 0), 17)
            testing.equal(_runtime_bytes_get(raw, 3), 68)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let found = macho.file_section(file, "__text")
    when found is {
        Option.some(value: s) => { testing.equal(s.section_header.name, "__text") }
        Option.none => { testing.fail("expected __text section") }
    }
    when file.symtab is {
        Option.some(value: st) => {
            testing.equal(st.syms.length(), 2)
            testing.equal(st.syms[0].name, "_main")
            testing.equal(st.syms[0].value, 0x100000f00)
            testing.equal(st.syms[0].type_value, 15)
            testing.equal(st.syms[1].name, "helper")
            testing.equal(st.syms[1].value, 0x100000f40)
        }
        Option.none => { testing.fail("expected symtab") }
    }
    testing.equal(file.dylibs.length(), 1)
    testing.equal(file.dylibs[0].name, "libSystem.B.dylib")
    testing.equal(file.dylibs[0].current_version, 0x10000)

    testing.equal(macho.cpu_string(16777223), "CpuAmd64")
    testing.equal(macho.type_string(2), "TypeExec")
    testing.equal(macho.load_cmd_string(25), "LoadCmdSegment64")

    let fat = bytes.new()
    append_u32(fat, 0xcafebabe)
    append_u32(fat, 1)
    append_u32(fat, 16777223)
    append_u32(fat, 3)
    append_u32(fat, 64)
    append_u32(fat, bytes.length(data))
    append_u32(fat, 12)
    pad_to(fat, 64)
    bytes.append_bytes(fat, data)
    let fat_result = macho.new_fat_file(fat)
    when fat_result is {
        Result.ok(value: ff) => {
            testing.equal(ff.magic, 0xcafebabe)
            testing.equal(ff.arches.length(), 1)
            testing.equal(ff.arches[0].file.file_header.cpu, 16777223)
            testing.equal(ff.arches[0].file.sections[0].section_header.name, "__text")
        }
        Result.error(problem: e) => { testing.fail("fat parse failed: " + e.message) }
    }
    let bad = bytes.new()
    bytes.append_string(bad, "not macho")
    testing.is_true(errors.is_kind(macho.new_file(bad), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(macho.new_fat_file(bad), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(macho.open("missing-macho-file"), ErrorKind.not_found))
    write_string("debug_macho_test ok\n")
}
