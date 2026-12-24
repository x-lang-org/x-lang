import buildinfo
import bytes
import dwarf
import elf
import errors
import gosym
import macho
import plan9obj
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

function put_u16le(data: Bytes, offset: integer, value: integer) {
    bytes.set(data, offset, value & 255)
    bytes.set(data, offset + 1, (value >> 8) & 255)
}

function put_u32le(data: Bytes, offset: integer, value: integer) {
    bytes.set(data, offset, value & 255)
    bytes.set(data, offset + 1, (value >> 8) & 255)
    bytes.set(data, offset + 2, (value >> 16) & 255)
    bytes.set(data, offset + 3, (value >> 24) & 255)
}

function append_varstring(data: Bytes, text: string) {
    let mutable n = text.length()
    while n >= 128 {
        bytes.append(data, (n & 127) | 128)
        n = n >> 7
    }
    bytes.append(data, n & 127)
    let mutable i = 0
    while i < text.length() {
        bytes.append(data, text[i] as integer)
        i += 1
    }
}

function append_varbytes(data: Bytes, raw: Bytes) {
    let mutable n = bytes.length(raw)
    while n >= 128 {
        bytes.append(data, (n & 127) | 128)
        n = n >> 7
    }
    bytes.append(data, n & 127)
    let mutable i = 0
    while i < bytes.length(raw) {
        bytes.append(data, _runtime_bytes_get(raw, i) & 255)
        i += 1
    }
}

function build_buildinfo_payload() -> Bytes {
    let data = bytes.new()
    let magic = [255, 32, 71, 111, 32, 98, 117, 105, 108, 100, 105, 110, 102, 58]
    let mutable m = 0
    while m < 14 {
        bytes.append(data, magic[m])
        m += 1
    }
    bytes.append(data, 8)
    bytes.append(data, 2)
    let mutable z = 0
    while z < 16 {
        bytes.append(data, 0)
        z += 1
    }
    append_varstring(data, "go1.27.5")
    let start_sentinel = [48, 119, 175, 12, 146, 116, 8, 2, 65, 225, 193, 7, 230, 214, 24, 230]
    let end_sentinel = [249, 50, 67, 49, 134, 24, 32, 114, 0, 130, 66, 16, 65, 22, 216, 242]
    let inner_text = "path\texample.com/app\nmod\texample.com/app\tv1.0.0\th1:abc\ndep\texample.com/lib\tv1.2.3\th1:def\n=>\texample.com/lib\tv1.2.4\th1:ghi\nbuild\t-ldflags=-s\n"
    let framed = bytes.new()
    m = 0
    while m < 16 {
        bytes.append(framed, start_sentinel[m])
        m += 1
    }
    m = 0
    while m < inner_text.length() {
        bytes.append(framed, inner_text[m] as integer)
        m += 1
    }
    m = 0
    while m < 16 {
        bytes.append(framed, end_sentinel[m])
        m += 1
    }
    append_varbytes(data, framed)
    return data
}

function main() {
    let payload = build_buildinfo_payload()
    let info_result = buildinfo.read(payload)
    when info_result is {
        Result.ok(value: info) => {
            testing.equal(info.go_version, "go1.27.5")
            testing.equal(info.path, "example.com/app")
            testing.equal(info.main.path, "example.com/app")
            testing.equal(info.main.version, "v1.0.0")
            testing.equal(info.main.sum, "h1:abc")
            testing.equal(info.deps.length(), 1)
            testing.equal(info.deps[0].path, "example.com/lib")
            testing.equal(info.deps[0].version, "v1.2.3")
            testing.equal(info.deps[0].replace_version, "v1.2.4")
            testing.equal(info.deps[0].replace_sum, "h1:ghi")
            testing.equal(info.settings.length(), 1)
            testing.equal(info.settings[0].key, "-ldflags")
            testing.equal(info.settings[0].value, "-s")
        }
        Result.error(problem: e) => { testing.fail("buildinfo failed: " + e.message) }
    }
    let bad = bytes.new()
    bytes.append_string(bad, "not a go binary")
    testing.is_true(errors.is_kind(buildinfo.read(bad), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(buildinfo.read_file("missing-buildinfo-file"), ErrorKind.not_found))

    let h64 = bytes.new()
    let mutable i = 0
    while i < 64 {
        bytes.append(h64, 0)
        i += 1
    }
    bytes.set(h64, 0, 127)
    bytes.set(h64, 1, 69)
    bytes.set(h64, 2, 76)
    bytes.set(h64, 3, 70)
    bytes.set(h64, 4, 2)
    bytes.set(h64, 5, 1)
    bytes.set(h64, 6, 1)
    put_u16le(h64, 16, 2)
    put_u16le(h64, 18, 62)
    put_u32le(h64, 20, 1)
    bytes.set(h64, 24, 0)
    let eh = elf.parse_header64(h64)
    when eh is {
        Result.ok(value: h) => {
            testing.equal(h.type_value, 2)
            testing.equal(h.machine, 62)
            testing.equal(h.ehsize, 0)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(elf.compression_type_string(1), "COMPRESS_ZLIB")
    testing.equal(elf.dyn_flag1_string(8192), "DF_1_CONFALT")
    testing.equal(elf.note_type_string(3), "NT_GNU_BUILD_ID")
    testing.equal(elf.ELFMAG, "\x7fELF")
    let no_sym = elf.err_no_symbols()
    testing.equal(no_sym.message, "no symbol section")
    testing.is_true(errors.is_kind(Result.error(problem: macho.err_not_fat()), ErrorKind.invalid_data))
    testing.equal(plan9obj.err_no_symbols().message, "no symbol section")

    let sec_bytes = bytes.new()
    bytes.append(sec_bytes, 10)
    bytes.append(sec_bytes, 20)
    bytes.append(sec_bytes, 30)
    bytes.append(sec_bytes, 40)
    let elf_sec = ElfSection(section_header: ElfSectionHeader(name: "x", type_value: 1, flags: 0, addr: 0, offset: 0, size: 4, link: 0, info: 0, addralign: 1, entsize: 0, file_size: 4), reader_at: sec_bytes, raw_name: "x")
    let opened = elf.section_open(elf_sec)
    when opened is {
        Result.ok(value: raw) => { testing.equal(bytes.length(raw), 4) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let part = elf.section_read_at(elf_sec, 1, 2)
    when part is {
        Result.ok(value: raw) => {
            testing.equal(bytes.length(raw), 2)
            testing.equal(_runtime_bytes_get(raw, 0), 20)
            testing.equal(_runtime_bytes_get(raw, 1), 30)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let plan_sec = Plan9Section(section_header: Plan9SectionHeader(name: "x", size: 4, offset: 0), reader_at: sec_bytes)
    let plan_part = plan9obj.section_read_at(plan_sec, 2, 2)
    when plan_part is {
        Result.ok(value: raw) => { testing.equal(_runtime_bytes_get(raw, 0), 30) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    let common = DwarfCommonType(byte_size: 8, name: "int64")
    let basic = DwarfBasicType(common_type: common, bit_offset: 0, bit_size: 64, data_bit_offset: 0)
    let int_t = DwarfIntType(basic_type: basic)
    testing.equal(dwarf.int_type_size(int_t), 8)
    testing.equal(dwarf.int_type_string(int_t), "int64")
    testing.equal(dwarf.int_type_basic(int_t).bit_size, 64)
    testing.equal(dwarf.common_type_size(common), 8)
    testing.equal(dwarf.common_type_common(common).name, "int64")
    let ptr_t = DwarfPtrType(common_type: DwarfCommonType(byte_size: 8, name: ""), type_ref: 1)
    testing.equal(dwarf.ptr_type_string(ptr_t), "*")
    testing.equal(dwarf.ptr_type_size(ptr_t), 8)
    let arr_t = DwarfArrayType(common_type: DwarfCommonType(byte_size: 0, name: ""), type_ref: 1, count: 4, stride_bit_size: 32)
    testing.equal(dwarf.array_type_string(arr_t), "[4]1")
    let st = DwarfStructField(name: "a", type_ref: 1, byte_offset: 0, byte_size: 8, bit_offset: 0, bit_size: 64, data_bit_offset: 0)
    let struct_t = DwarfStructType(common_type: DwarfCommonType(byte_size: 8, name: "S"), struct_name: "S", kind: 1, incomplete: false, field: [st])
    testing.equal(dwarf.struct_type_defn(struct_t).length(), 1)
    testing.equal(dwarf.struct_type_string(struct_t), "S")
    testing.equal(dwarf.attr_string(3), "AttrName")
    testing.equal(dwarf.tag_string(17), "TagCompileUnit")
    testing.equal(dwarf.class_string(2), "ClassBlock")
    testing.equal(dwarf.decode_error_message(DwarfDecodeError(err: "bad", name: "x", offset: 5)), "bad (x at offset 5)")

    let syms = gosym.table_with_funcs(gosym.new_line_table(bytes.new(), 0))
    testing.is_none(gosym.table_pc_to_func(syms, 10))
    testing.is_none(gosym.table_lookup_sym(syms, 10))
    testing.equal(gosym.decoding_error_message(GosymDecodingError(message: "oops")), "oops")
    testing.equal(gosym.unknown_line_error_message(GosymUnknownLineError(file: "a.go", line: 3)), "a.go:3: unknown line number")
    let load_item = MachoLoad(cmd: 1, len: 4, raw: sec_bytes)
    testing.equal(bytes.length(macho.load_bytes_raw(load_item)), 4)
    testing.equal(bytes.length(macho.load_raw(load_item)), 4)
    write_string("debug_extra_test ok\n")
}
