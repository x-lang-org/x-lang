import bytes
import dwarf
import elf
import errors
import macho
import pe
import testing
import zigdebug2

function pad_to(data: Bytes, offset: integer) {
    while bytes.length(data) < offset {
        bytes.append(data, 0)
    }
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

function put_u64le(data: Bytes, offset: integer, value: integer) {
    put_u32le(data, offset, value & 4294967295)
    put_u32le(data, offset + 4, (value >> 32) & 4294967295)
}

function put_u32be(data: Bytes, offset: integer, value: integer) {
    bytes.set(data, offset, (value >> 24) & 255)
    bytes.set(data, offset + 1, (value >> 16) & 255)
    bytes.set(data, offset + 2, (value >> 8) & 255)
    bytes.set(data, offset + 3, value & 255)
}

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

function append_u32be(data: Bytes, value: integer) {
    bytes.append(data, (value >> 24) & 255)
    bytes.append(data, (value >> 16) & 255)
    bytes.append(data, (value >> 8) & 255)
    bytes.append(data, value & 255)
}

function expect_invalid(result: any) {
    testing.is_true(errors.is_kind(result, ErrorKind.invalid_data))
}

// ---- ELF builders ----

function build_notes_le() -> Bytes {
    let data = bytes.new()
    append_u32le(data, 4)
    append_u32le(data, 4)
    append_u32le(data, 1)
    bytes.append_string(data, "GNU\0")
    append_u32le(data, 0x01020304)
    append_u32le(data, 3)
    append_u32le(data, 5)
    append_u32le(data, 3)
    bytes.append_string(data, "abc")
    bytes.append(data, 0)
    bytes.append(data, 1)
    bytes.append(data, 2)
    bytes.append(data, 3)
    bytes.append(data, 4)
    bytes.append(data, 5)
    bytes.append(data, 0)
    bytes.append(data, 0)
    bytes.append(data, 0)
    return data
}

function build_note_be() -> Bytes {
    let data = bytes.new()
    append_u32be(data, 2)
    append_u32be(data, 0)
    append_u32be(data, 7)
    bytes.append_string(data, "x\0")
    bytes.append(data, 0)
    bytes.append(data, 0)
    return data
}

function build_sysv_hash() -> Bytes {
    let data = bytes.new()
    append_u32le(data, 2)
    append_u32le(data, 4)
    append_u32le(data, 2)
    append_u32le(data, 1)
    append_u32le(data, 0)
    append_u32le(data, 0)
    append_u32le(data, 0)
    append_u32le(data, 0)
    return data
}

function build_gnu_hash32() -> Bytes {
    let data = bytes.new()
    append_u32le(data, 2)
    append_u32le(data, 1)
    append_u32le(data, 1)
    append_u32le(data, 5)
    append_u32le(data, 0x14000264)
    append_u32le(data, 2)
    append_u32le(data, 1)
    append_u32le(data, 0x0b887389)
    append_u32le(data, 0x0b8860bb)
    return data
}

function build_gnu_hash64() -> Bytes {
    let data = bytes.new()
    append_u32le(data, 2)
    append_u32le(data, 1)
    append_u32le(data, 1)
    append_u32le(data, 6)
    append_u64le(data, 288230376151728644)
    append_u32le(data, 2)
    append_u32le(data, 1)
    append_u32le(data, 0x0b887389)
    append_u32le(data, 0x0b8860bb)
    return data
}

function make_section_header(name: string, type_value: integer, offset: integer, size: integer, info: integer, entsize: integer) -> ElfSectionHeader {
    return ElfSectionHeader(
        name: name, type_value: type_value, flags: 0, addr: 0,
        offset: offset, size: size, link: 0, info: info,
        addralign: 1, entsize: entsize, file_size: size)
}

function build_reloc_data64_rela() -> Bytes {
    let data = bytes.new()
    append_u64le(data, 0x1000)
    append_u64le(data, (3 << 32) | 7)
    append_u64le(data, 0x1234)
    return data
}

function build_reloc_data64_rel() -> Bytes {
    let data = bytes.new()
    append_u64le(data, 0x2000)
    append_u64le(data, (2 << 32) | 1)
    return data
}

function build_reloc_data32_rela() -> Bytes {
    let data = bytes.new()
    append_u32le(data, 0x1000)
    append_u32le(data, (5 << 8) | 2)
    append_u32le(data, 0xfffffffc)
    return data
}

function build_elf_header64(version: integer, phentsize: integer, phoff: integer, phnum: integer, shoff: integer, shnum: integer, shstrndx: integer) -> Bytes {
    let data = bytes.new()
    pad_to(data, 64)
    bytes.set(data, 0, 127)
    bytes.set(data, 1, 69)
    bytes.set(data, 2, 76)
    bytes.set(data, 3, 70)
    bytes.set(data, 4, 2)
    bytes.set(data, 5, 1)
    bytes.set(data, 6, version)
    bytes.set(data, 7, 0)
    put_u16le(data, 16, 2)
    put_u16le(data, 18, 62)
    put_u32le(data, 20, 1)
    put_u64le(data, 24, 0x401000)
    put_u64le(data, 32, phoff)
    put_u64le(data, 40, shoff)
    put_u16le(data, 52, 64)
    put_u16le(data, 54, phentsize)
    put_u16le(data, 56, phnum)
    put_u16le(data, 58, 64)
    put_u16le(data, 60, shnum)
    put_u16le(data, 62, shstrndx)
    return data
}

// ---- PE builder ----

function build_pe64() -> Bytes {
    let data = bytes.new()
    pad_to(data, 0x700)
    bytes.set(data, 0, 77)
    bytes.set(data, 1, 90)
    put_u32le(data, 0x3c, 0x40)
    bytes.set(data, 0x40, 80)
    bytes.set(data, 0x41, 69)
    bytes.set(data, 0x42, 0)
    bytes.set(data, 0x43, 0)
    put_u16le(data, 0x44, 34404)
    put_u16le(data, 0x46, 1)
    put_u32le(data, 0x48, 0)
    put_u32le(data, 0x4c, 0x180)
    put_u32le(data, 0x50, 3)
    put_u16le(data, 0x54, 240)
    put_u16le(data, 0x56, 0x22)
    let opt = 0x58
    put_u16le(data, opt, 0x20b)
    put_u32le(data, opt + 16, 0x1000)
    put_u64le(data, opt + 24, 0x140000000)
    put_u32le(data, opt + 32, 0x1000)
    put_u32le(data, opt + 36, 0x200)
    put_u32le(data, opt + 56, 0x2000)
    put_u32le(data, opt + 60, 0x200)
    put_u16le(data, opt + 68, 3)
    put_u32le(data, opt + 108, 16)
    let dirs = opt + 112
    put_u32le(data, dirs + 8, 0x1100)
    put_u32le(data, dirs + 12, 40)
    put_u32le(data, dirs + 40, 0x1400)
    put_u32le(data, dirs + 44, 12)
    let sec = 0x148
    bytes.set(data, sec, 46)
    bytes.set(data, sec + 1, 116)
    bytes.set(data, sec + 2, 101)
    bytes.set(data, sec + 3, 120)
    bytes.set(data, sec + 4, 116)
    put_u32le(data, sec + 8, 0x800)
    put_u32le(data, sec + 12, 0x1000)
    put_u32le(data, sec + 16, 0x400)
    put_u32le(data, sec + 20, 0x200)
    put_u16le(data, sec + 32, 0)
    put_u16le(data, sec + 34, 0)
    put_u32le(data, sec + 36, 0x60000020)
    // Import descriptor at RVA 0x1100 (file 0x300).
    put_u32le(data, 0x300, 0x1200)
    put_u32le(data, 0x30c, 0x1180)
    put_u32le(data, 0x310, 0x1200)
    let dll = "KERNEL32.dll"
    let mutable i = 0
    while i < dll.length() {
        bytes.set(data, 0x380 + i, dll[i] as integer)
        i += 1
    }
    bytes.set(data, 0x380 + dll.length(), 0)
    put_u64le(data, 0x400, 0x1300)
    put_u32le(data, 0x408, 5)
    put_u32le(data, 0x40c, 0x80000000)
    let sym = "ExitProcess"
    i = 0
    while i < sym.length() {
        bytes.set(data, 0x502 + i, sym[i] as integer)
        i += 1
    }
    bytes.set(data, 0x502 + sym.length(), 0)
    put_u32le(data, 0x600, 0x1000)
    put_u32le(data, 0x604, 12)
    put_u16le(data, 0x608, 0xa020)
    put_u16le(data, 0x60a, 0x3010)
    // COFF symbols at 0x180: func + 1 aux, then long-name hello.
    bytes.set(data, 0x180, 102)
    bytes.set(data, 0x181, 117)
    bytes.set(data, 0x182, 110)
    bytes.set(data, 0x183, 99)
    put_u32le(data, 0x188, 0x1000)
    put_u16le(data, 0x18c, 1)
    put_u16le(data, 0x18e, 0x20)
    bytes.set(data, 0x190, 3)
    bytes.set(data, 0x191, 1)
    put_u32le(data, 0x192, 0x100)
    put_u16le(data, 0x196, 2)
    put_u16le(data, 0x198, 0)
    put_u32le(data, 0x19a, 0xdeadbeef)
    put_u16le(data, 0x19e, 2)
    bytes.set(data, 0x1a0, 1)
    put_u32le(data, 0x1a8, 1)
    put_u32le(data, 0x1ac, 0x2000)
    put_u16le(data, 0x1b0, 1)
    put_u16le(data, 0x1b2, 0)
    bytes.set(data, 0x1b4, 2)
    bytes.set(data, 0x1b5, 0)
    put_u32le(data, 0x1b6, 12)
    bytes.set(data, 0x1ba, 0)
    let hello = "hello"
    i = 0
    while i < hello.length() {
        bytes.set(data, 0x1bb + i, hello[i] as integer)
        i += 1
    }
    return data
}

// ---- Mach-O builders ----

function build_min_macho64() -> Bytes {
    let data = bytes.new()
    append_u32le(data, 0xfeedfacf)
    append_u32le(data, 16777223)
    append_u32le(data, 3)
    append_u32le(data, 2)
    append_u32le(data, 0)
    append_u32le(data, 0)
    append_u32le(data, 0)
    append_u32le(data, 0)
    return data
}

function build_fat32_wrap(payload: Bytes) -> Bytes {
    let fat = bytes.new()
    append_u32be(fat, 0xcafebabe)
    append_u32be(fat, 1)
    append_u32be(fat, 16777223)
    append_u32be(fat, 3)
    append_u32be(fat, 32)
    append_u32be(fat, bytes.length(payload))
    append_u32be(fat, 0)
    pad_to(fat, 32)
    bytes.append_bytes(fat, payload)
    return fat
}

function build_macho_header(ncmd: integer, cmdsz: integer) -> Bytes {
    let data = bytes.new()
    append_u32le(data, 0xfeedfacf)
    append_u32le(data, 16777223)
    append_u32le(data, 3)
    append_u32le(data, 2)
    append_u32le(data, ncmd)
    append_u32le(data, cmdsz)
    append_u32le(data, 0)
    return data
}

// ---- DWARF frame builders ----

function build_debug_frame64() -> Bytes {
    let data = bytes.new()
    append_u32le(data, 15)
    append_u32le(data, 0xffffffff)
    bytes.append(data, 1)
    bytes.append_string(data, "zR\0")
    bytes.append(data, 1)
    bytes.append(data, 0x78)
    bytes.append(data, 16)
    bytes.append(data, 1)
    bytes.append(data, 0)
    bytes.append(data, 0x0c)
    bytes.append(data, 0x07)
    append_u32le(data, 23)
    append_u32le(data, 0)
    append_u64le(data, 0x401000)
    append_u64le(data, 0x100)
    bytes.append(data, 0)
    bytes.append(data, 0x07)
    bytes.append(data, 0x08)
    return data
}

function build_debug_frame_v4_32() -> Bytes {
    let data = bytes.new()
    append_u32le(data, 12)
    append_u32le(data, 0xffffffff)
    bytes.append(data, 4)
    bytes.append(data, 0)
    bytes.append(data, 4)
    bytes.append(data, 0)
    bytes.append(data, 1)
    bytes.append(data, 0x78)
    bytes.append(data, 8)
    bytes.append(data, 0x0c)
    append_u32le(data, 13)
    append_u32le(data, 0)
    append_u32le(data, 0x401000)
    append_u32le(data, 0x40)
    bytes.append(data, 0x0e)
    return data
}

function build_eh_frame() -> Bytes {
    let data = bytes.new()
    append_u32le(data, 15)
    append_u32le(data, 0)
    bytes.append(data, 1)
    bytes.append_string(data, "zR\0")
    bytes.append(data, 1)
    bytes.append(data, 0x78)
    bytes.append(data, 16)
    bytes.append(data, 1)
    bytes.append(data, 3)
    bytes.append(data, 0x0c)
    bytes.append(data, 0x07)
    append_u32le(data, 15)
    append_u32le(data, 23)
    append_u32le(data, 0x402000)
    append_u32le(data, 0x80)
    bytes.append(data, 0)
    bytes.append(data, 0x0c)
    bytes.append(data, 0x0e)
    return data
}

// ---- PDB builders ----

function build_msf() -> Bytes {
    let data = bytes.new()
    pad_to(data, 4096)
    let sig = "Microsoft C/C++ MSF 7.00\r\n\u001aDS"
    let mutable i = 0
    while i < sig.length() {
        bytes.set(data, i, sig[i] as integer)
        i += 1
    }
    put_u32le(data, 32, 512)
    put_u32le(data, 36, 1)
    put_u32le(data, 40, 8)
    put_u32le(data, 44, 40)
    put_u32le(data, 48, 0)
    put_u32le(data, 52, 2)
    put_u32le(data, 1024, 3)
    let dir = 1536
    put_u32le(data, dir, 3)
    put_u32le(data, dir + 8, 5)
    put_u32le(data, dir + 12, 600)
    put_u32le(data, dir + 16, 0)
    put_u32le(data, dir + 20, 4)
    put_u32le(data, dir + 24, 5)
    put_u32le(data, dir + 28, 6)
    bytes.set(data, 2048, 104)
    bytes.set(data, 2049, 101)
    bytes.set(data, 2050, 108)
    bytes.set(data, 2051, 108)
    bytes.set(data, 2052, 111)
    let mutable k = 0
    while k < 512 {
        bytes.set(data, 2560 + k, 65)
        bytes.set(data, 3072 + k, 66)
        k += 1
    }
    return data
}

function build_dbi_header() -> Bytes {
    let data = bytes.new()
    append_u32le(data, 0xffffffff)
    append_u32le(data, 19990903)
    append_u32le(data, 7)
    append_u16le(data, 1)
    append_u16le(data, 14)
    append_u16le(data, 2)
    append_u16le(data, 0)
    append_u16le(data, 3)
    append_u16le(data, 0)
    append_u32le(data, 100)
    append_u32le(data, 200)
    append_u32le(data, 300)
    append_u32le(data, 400)
    append_u32le(data, 500)
    append_u32le(data, 1)
    append_u32le(data, 600)
    append_u32le(data, 700)
    append_u16le(data, 1)
    append_u16le(data, 0x8664)
    append_u32le(data, 0)
    return data
}

function test_elf() {
    let notes = build_notes_le()
    when elf.parse_notes(notes, true) is {
        Result.ok(value: items) => {
            testing.equal(items.length(), 2)
            testing.equal(items[0].name, "GNU")
            testing.equal(items[0].note_type, 1)
            testing.equal(bytes.length(items[0].desc), 4)
            testing.equal(_runtime_bytes_get(items[0].desc, 0), 4)
            testing.equal(_runtime_bytes_get(items[0].desc, 3), 1)
            testing.equal(items[1].name, "abc")
            testing.equal(items[1].note_type, 3)
            testing.equal(bytes.length(items[1].desc), 5)
            testing.equal(_runtime_bytes_get(items[1].desc, 4), 5)
        }
        Result.error(problem: e) => { testing.fail("ELF note parse failed: " + e.message) }
    }
    when elf.parse_notes(build_note_be(), false) is {
        Result.ok(value: items) => {
            testing.equal(items.length(), 1)
            testing.equal(items[0].name, "x")
            testing.equal(items[0].note_type, 7)
            testing.equal(bytes.length(items[0].desc), 0)
        }
        Result.error(problem: e) => { testing.fail("ELF BE note parse failed: " + e.message) }
    }
    let truncated_header = bytes.new()
    append_u32le(truncated_header, 1)
    expect_invalid(elf.parse_notes(truncated_header, true))
    let truncated_name = bytes.new()
    append_u32le(truncated_name, 10)
    append_u32le(truncated_name, 0)
    append_u32le(truncated_name, 1)
    expect_invalid(elf.parse_notes(truncated_name, true))
    let truncated_desc = bytes.new()
    append_u32le(truncated_desc, 0)
    append_u32le(truncated_desc, 5)
    append_u32le(truncated_desc, 1)
    expect_invalid(elf.parse_notes(truncated_desc, true))
    let missing_padding = bytes.new()
    append_u32le(missing_padding, 0)
    append_u32le(missing_padding, 1)
    append_u32le(missing_padding, 1)
    bytes.append(missing_padding, 9)
    expect_invalid(elf.parse_notes(missing_padding, true))
    let bad_utf8 = bytes.new()
    append_u32le(bad_utf8, 1)
    append_u32le(bad_utf8, 0)
    append_u32le(bad_utf8, 1)
    bytes.append(bad_utf8, 255)
    bytes.append(bad_utf8, 0)
    bytes.append(bad_utf8, 0)
    bytes.append(bad_utf8, 0)
    expect_invalid(elf.parse_notes(bad_utf8, true))

    let note_file = ElfFile(
        file_header: ElfFileHeader(class: 2, data: 1, version: 1, os_abi: 0, abi_version: 0, byte_order: 1, type_value: 2, machine: 62, entry: 0),
        progs: [],
        sections: [ElfSection(section_header: make_section_header(".note", 7, 0, bytes.length(notes), 0, 0), reader_at: notes, raw_name: ".note")],
        data: notes, is_64: true, little_endian: true)
    when elf.file_notes(note_file) is {
        Result.ok(value: items) => { testing.equal(items.length(), 2) }
        Result.error(problem: e) => { testing.fail("ELF file notes failed: " + e.message) }
    }

    testing.equal(elf.hash("foo"), 27999)
    testing.equal(elf.gnu_hash("foo"), 193491849)
    let sysv_data = build_sysv_hash()
    let names: [string] = ["", "foo", "bar", "baz"]
    when elf.parse_sysv_hash(sysv_data, true) is {
        Result.ok(value: table) => {
            testing.equal(table.nbucket, 2)
            testing.equal(table.nchain, 4)
            testing.equal(table.buckets.length(), 2)
            testing.equal(table.chains.length(), 4)
            when elf.sysv_hash_lookup(table, "foo", names) is {
                Option.some(value: index) => { testing.equal(index, 1) }
                Option.none => { testing.fail("sysv lookup foo missing") }
            }
            when elf.sysv_hash_lookup(table, "bar", names) is {
                Option.some(value: index) => { testing.equal(index, 2) }
                Option.none => { testing.fail("sysv lookup bar missing") }
            }
            testing.is_none(elf.sysv_hash_lookup(table, "baz", names))
        }
        Result.error(problem: e) => { testing.fail("sysv parse failed: " + e.message) }
    }
    expect_invalid(elf.parse_sysv_hash(bytes.from_string("abc"), true))
    let empty_sysv = bytes.new()
    append_u32le(empty_sysv, 0)
    append_u32le(empty_sysv, 0)
    expect_invalid(elf.parse_sysv_hash(empty_sysv, true))
    let short_sysv = bytes.new()
    append_u32le(short_sysv, 10)
    append_u32le(short_sysv, 1)
    expect_invalid(elf.parse_sysv_hash(short_sysv, true))

    when elf.parse_gnu_hash(build_gnu_hash32(), false, true) is {
        Result.ok(value: table) => {
            testing.equal(table.nbucket, 2)
            testing.equal(table.symoffset, 1)
            testing.equal(table.bloom_size, 1)
            testing.equal(table.chains.length(), 2)
            when elf.gnu_hash_lookup(table, "foo", names) is {
                Option.some(value: index) => { testing.equal(index, 1) }
                Option.none => { testing.fail("gnu hash foo missing") }
            }
            when elf.gnu_hash_lookup(table, "bar", names) is {
                Option.some(value: index) => { testing.equal(index, 2) }
                Option.none => { testing.fail("gnu hash bar missing") }
            }
            testing.is_none(elf.gnu_hash_lookup(table, "baz", names))
        }
        Result.error(problem: e) => { testing.fail("gnu hash32 parse failed: " + e.message) }
    }
    when elf.parse_gnu_hash(build_gnu_hash64(), true, true) is {
        Result.ok(value: table) => {
            when elf.gnu_hash_lookup(table, "bar", names) is {
                Option.some(value: index) => { testing.equal(index, 2) }
                Option.none => { testing.fail("gnu hash64 bar missing") }
            }
        }
        Result.error(problem: e) => { testing.fail("gnu hash64 parse failed: " + e.message) }
    }
    expect_invalid(elf.parse_gnu_hash(bytes.from_string("short"), false, true))
    let bad_gnu = build_gnu_hash32()
    put_u32le(bad_gnu, 12, 64)
    expect_invalid(elf.parse_gnu_hash(bad_gnu, false, true))
    let bad_gnu2 = build_gnu_hash32()
    put_u32le(bad_gnu2, 8, 1000)
    expect_invalid(elf.parse_gnu_hash(bad_gnu2, false, true))
    let bad_gnu3 = build_gnu_hash32()
    bytes.append(bad_gnu3, 1)
    expect_invalid(elf.parse_gnu_hash(bad_gnu3, false, true))

    let rela64 = build_reloc_data64_rela()
    let sh_rela64 = make_section_header(".rela.text", 4, 0, bytes.length(rela64), 1, 24)
    when elf.parse_relocations(rela64, true, true, sh_rela64) is {
        Result.ok(value: entries) => {
            testing.equal(entries.length(), 1)
            testing.equal(entries[0].offset, 0x1000)
            testing.equal(entries[0].symbol, 3)
            testing.equal(entries[0].type_value, 7)
            testing.equal(entries[0].addend, 0x1234)
            testing.is_true(entries[0].has_addend)
        }
        Result.error(problem: e) => { testing.fail("rela64 parse failed: " + e.message) }
    }
    let rel64 = build_reloc_data64_rel()
    let sh_rel64 = make_section_header(".rela.text", 9, 0, bytes.length(rel64), 1, 0)
    when elf.parse_relocations(rel64, true, true, sh_rel64) is {
        Result.ok(value: entries) => {
            testing.equal(entries.length(), 1)
            testing.equal(entries[0].symbol, 2)
            testing.equal(entries[0].type_value, 1)
            testing.equal(entries[0].addend, 0)
            testing.is_true(not entries[0].has_addend)
        }
        Result.error(problem: e) => { testing.fail("rel64 parse failed: " + e.message) }
    }
    let rela32 = build_reloc_data32_rela()
    let sh_rela32 = make_section_header(".rela.text", 4, 0, bytes.length(rela32), 1, 0)
    when elf.parse_relocations(rela32, false, true, sh_rela32) is {
        Result.ok(value: entries) => {
            testing.equal(entries.length(), 1)
            testing.equal(entries[0].symbol, 5)
            testing.equal(entries[0].type_value, 2)
            testing.equal(entries[0].addend, -4)
            testing.is_true(entries[0].has_addend)
        }
        Result.error(problem: e) => { testing.fail("rela32 parse failed: " + e.message) }
    }
    expect_invalid(elf.parse_relocations(rela64, true, true, make_section_header(".x", 3, 0, 24, 0, 24)))
    expect_invalid(elf.parse_relocations(rela64, true, true, make_section_header(".rela", 4, 0, 24, 0, 8)))
    expect_invalid(elf.parse_relocations(rela64, true, true, make_section_header(".rela", 4, 0, 12, 0, 24)))
    expect_invalid(elf.parse_relocations(rela64, true, true, make_section_header(".rela", 4, 20, 8, 0, 8)))
    let reloc_file = ElfFile(
        file_header: ElfFileHeader(class: 2, data: 1, version: 1, os_abi: 0, abi_version: 0, byte_order: 1, type_value: 2, machine: 62, entry: 0),
        progs: [],
        sections: [ElfSection(section_header: sh_rela64, reader_at: rela64, raw_name: ".rela.text")],
        data: rela64, is_64: true, little_endian: true)
    when elf.file_relocations(reloc_file) is {
        Result.ok(value: entries) => { testing.equal(entries.length(), 1) }
        Result.error(problem: e) => { testing.fail("file relocations failed: " + e.message) }
    }
    when elf.file_relocations_for_section(reloc_file, 1) is {
        Result.ok(value: entries) => { testing.equal(entries.length(), 1) }
        Result.error(problem: e) => { testing.fail("section relocations failed: " + e.message) }
    }
    when elf.file_relocations_for_section(reloc_file, 2) is {
        Result.ok(value: entries) => { testing.equal(entries.length(), 0) }
        Result.error(problem: e) => { testing.fail("section relocations filter failed: " + e.message) }
    }

    let dyn32 = bytes.new()
    append_u32le(dyn32, 1)
    append_u32le(dyn32, 42)
    append_u32le(dyn32, 0)
    append_u32le(dyn32, 0)
    let dyn_file = ElfFile(
        file_header: ElfFileHeader(class: 1, data: 1, version: 1, os_abi: 0, abi_version: 0, byte_order: 1, type_value: 2, machine: 3, entry: 0),
        progs: [],
        sections: [ElfSection(section_header: make_section_header(".dynamic", 6, 0, bytes.length(dyn32), 0, 8), reader_at: dyn32, raw_name: ".dynamic")],
        data: dyn32, is_64: false, little_endian: true)
    when elf.dynamic_entries(dyn_file) is {
        Result.ok(value: entries) => {
            testing.equal(entries.length(), 2)
            let (tag, value) = entries[0]
            testing.equal(tag, 1)
            testing.equal(value, 42)
        }
        Result.error(problem: e) => { testing.fail("dynamic32 failed: " + e.message) }
    }
    let bad_dyn_file = ElfFile(
        file_header: ElfFileHeader(class: 1, data: 1, version: 1, os_abi: 0, abi_version: 0, byte_order: 1, type_value: 2, machine: 3, entry: 0),
        progs: [],
        sections: [ElfSection(section_header: make_section_header(".dynamic", 6, 0, 10, 0, 8), reader_at: dyn32, raw_name: ".dynamic")],
        data: dyn32, is_64: false, little_endian: true)
    expect_invalid(elf.dynamic_entries(bad_dyn_file))

    when elf.new_file(build_elf_header64(1, 0, 0, 0, 0, 0, 0)) is {
        Result.ok(value: file) => { testing.equal(file.file_header.machine, 62) }
        Result.error(problem: e) => { testing.fail("minimal ELF header failed: " + e.message) }
    }
    expect_invalid(elf.new_file(build_elf_header64(2, 0, 0, 0, 0, 0, 0)))
    expect_invalid(elf.new_file(build_elf_header64(1, 4, 64, 1, 0, 0, 0)))
    expect_invalid(elf.new_file(build_elf_header64(1, 56, 64, 2, 0, 0, 0)))
    expect_invalid(elf.new_file(build_elf_header64(1, 0, 0, 0, 64, 2, 0)))
    expect_invalid(elf.new_file(build_elf_header64(1, 0, 0, 0, 0, 1, 0)))
    expect_invalid(elf.new_file(build_elf_header64(1, 0, 0, 0, 0, 0, 1)))
}

function test_pe() {
    let data = build_pe64()
    let mutable file = PeFile(
        file_header: PeFileHeader(machine: 0, number_of_sections: 0, time_date_stamp: 0, pointer_to_symbol_table: 0, number_of_symbols: 0, size_of_optional_header: 0, characteristics: 0),
        optional_header32: Option.none, optional_header64: Option.none,
        sections: [], symbols: [], coff_symbols: [],
        string_table: PeStringTable(base: 0, size: 0, data: data),
        data: data, is_64: true, optional_header_raw: bytes.new())
    when pe.new_file(data) is {
        Result.ok(value: parsed) => { file = parsed }
        Result.error(problem: e) => { testing.fail("pe new_file failed: " + e.message) }
    }
    testing.equal(file.sections.length(), 1)
    testing.equal(file.symbols.length(), 2)
    testing.equal(file.symbols[0].name, "func")
    testing.equal(file.symbols[1].name, "hello")
    testing.equal(file.coff_symbols.length(), 2)
    when pe.file_base_relocations(file) is {
        Result.ok(value: entries) => {
            testing.equal(entries.length(), 2)
            testing.equal(entries[0].page_rva, 0x1000)
            testing.equal(entries[0].type_value, 10)
            testing.equal(entries[0].offset, 0x20)
            testing.equal(entries[0].rva, 0x1020)
            testing.equal(entries[1].type_value, 3)
            testing.equal(entries[1].rva, 0x1010)
        }
        Result.error(problem: e) => { testing.fail("base relocs failed: " + e.message) }
    }
    when pe.file_import_records(file) is {
        Result.ok(value: imports) => {
            testing.equal(imports.length(), 2)
            testing.equal(imports[0].library, "KERNEL32.dll")
            testing.equal(imports[0].name, "ExitProcess")
            testing.is_true(not imports[0].by_ordinal)
            testing.equal(imports[0].thunk_rva, 0x1200)
            testing.equal(imports[1].library, "KERNEL32.dll")
            testing.equal(imports[1].name, "#5")
            testing.equal(imports[1].ordinal, 5)
            testing.is_true(imports[1].by_ordinal)
            testing.equal(imports[1].thunk_rva, 0x1208)
        }
        Result.error(problem: e) => { testing.fail("import records failed: " + e.message) }
    }
    when pe.file_coff_symbol_aux_data(file, 0) is {
        Result.ok(value: raw) => { testing.equal(bytes.length(raw), 18) }
        Result.error(problem: e) => { testing.fail("coff aux data failed: " + e.message) }
    }
    expect_invalid(pe.file_coff_symbol_aux_data(file, 1))
    when pe.file_coff_symbol_read_section_def_aux(file, 0) is {
        Result.ok(value: aux) => {
            testing.equal(aux.size, 0x100)
            testing.equal(aux.num_relocs, 2)
            testing.equal(aux.checksum, 0xdeadbeef)
            testing.equal(aux.sec_num, 2)
            testing.equal(aux.selection, 1)
            testing.equal(aux.number_of_aux_symbols, 1)
        }
        Result.error(problem: e) => { testing.fail("coff aux format5 failed: " + e.message) }
    }
    when pe.section_relocations_strict(file.sections[0]) is {
        Result.ok(value: relocs) => { testing.equal(relocs.length(), 0) }
        Result.error(problem: e) => { testing.fail("strict section relocs failed: " + e.message) }
    }
    let rel_data = bytes.new()
    append_u32le(rel_data, 0)
    append_u32le(rel_data, 0x1500)
    append_u32le(rel_data, 77)
    append_u16le(rel_data, 3)
    let rel_sec = PeSection(
        section_header: PeSectionHeader(name: ".rel", virtual_size: 0, virtual_address: 0, size: 14, offset: 0, pointer_to_relocations: 4, pointer_to_line_numbers: 0, number_of_relocations: 1, number_of_line_numbers: 0, characteristics: 0),
        reader_at: rel_data, relocs: [])
    when pe.section_relocations_strict(rel_sec) is {
        Result.ok(value: relocs) => {
            testing.equal(relocs.length(), 1)
            testing.equal(relocs[0].virtual_address, 0x1500)
            testing.equal(relocs[0].symbol_table_index, 77)
            testing.equal(relocs[0].type_value, 3)
        }
        Result.error(problem: e) => { testing.fail("strict reloc parse failed: " + e.message) }
    }
    let bad_rel_sec = PeSection(
        section_header: PeSectionHeader(name: ".rel", virtual_size: 0, virtual_address: 0, size: 5, offset: 0, pointer_to_relocations: 1, pointer_to_line_numbers: 0, number_of_relocations: 1, number_of_line_numbers: 0, characteristics: 0),
        reader_at: bytes.from_string("abcde"), relocs: [])
    expect_invalid(pe.section_relocations_strict(bad_rel_sec))
    let missing_ptr_sec = PeSection(
        section_header: PeSectionHeader(name: ".rel", virtual_size: 0, virtual_address: 0, size: 14, offset: 0, pointer_to_relocations: 0, pointer_to_line_numbers: 0, number_of_relocations: 1, number_of_line_numbers: 0, characteristics: 0),
        reader_at: rel_data, relocs: [])
    expect_invalid(pe.section_relocations_strict(missing_ptr_sec))

    let bad_sections = bytes.copy(data)
    put_u16le(bad_sections, 0x46, 100)
    expect_invalid(pe.new_file(bad_sections))
    let bad_syms = bytes.copy(data)
    put_u32le(bad_syms, 0x4c, 0x6f0)
    expect_invalid(pe.new_file(bad_syms))
    let bad_reloc_dir = bytes.copy(data)
    put_u32le(bad_reloc_dir, 0x58 + 112 + 44, 11)
    when pe.new_file(bad_reloc_dir) is {
        Result.ok(value: parsed) => { expect_invalid(pe.file_base_relocations(parsed)) }
        Result.error(problem: e) => { testing.fail("mutated PE should still parse headers: " + e.message) }
    }
    let bad_reloc_block = bytes.copy(data)
    put_u32le(bad_reloc_block, 0x604, 10)
    when pe.new_file(bad_reloc_block) is {
        Result.ok(value: parsed) => { expect_invalid(pe.file_base_relocations(parsed)) }
        Result.error(problem: e) => { testing.fail("mutated PE should still parse headers: " + e.message) }
    }
    let bad_imports = bytes.copy(data)
    put_u32le(bad_imports, 0x58 + 112 + 12, 20)
    when pe.new_file(bad_imports) is {
        Result.ok(value: parsed) => { expect_invalid(pe.file_import_records(parsed)) }
        Result.error(problem: e) => { testing.fail("mutated PE should still parse headers: " + e.message) }
    }
    let bad_import_name = bytes.copy(data)
    put_u32le(bad_import_name, 0x30c, 0x9999)
    when pe.new_file(bad_import_name) is {
        Result.ok(value: parsed) => { expect_invalid(pe.file_import_records(parsed)) }
        Result.error(problem: e) => { testing.fail("mutated PE should still parse headers: " + e.message) }
    }
}

function test_macho() {
    let thin = build_min_macho64()
    when macho.new_file(thin) is {
        Result.ok(value: file) => {
            testing.equal(file.is_64, true)
            testing.equal(file.loads.length(), 0)
        }
        Result.error(problem: e) => { testing.fail("minimal macho failed: " + e.message) }
    }
    let inner = build_fat32_wrap(thin)
    let outer = build_fat32_wrap(inner)
    expect_invalid(macho.new_fat_file(outer))
    when macho.new_fat_file_deep(outer) is {
        Result.ok(value: fat) => {
            testing.equal(fat.magic, 0xcafebabe)
            testing.equal(fat.depth, 2)
            testing.equal(fat.arches.length(), 1)
            testing.equal(macho.fat_deep_thin_count(fat), 1)
            when fat.arches[0].entry is {
                MachoFatEntry.macho_nested(fat: nested) => {
                    testing.equal(nested.arches.length(), 1)
                    when nested.arches[0].entry is {
                        MachoFatEntry.macho_thin(file: leaf) => {
                            testing.equal(leaf.is_64, true)
                            testing.equal(leaf.file_header.cpu, 16777223)
                        }
                        MachoFatEntry.macho_nested(fat: ignored) => {
                            testing.fail("expected thin leaf")
                        }
                    }
                }
                MachoFatEntry.macho_thin(file: ignored) => {
                    testing.fail("expected nested fat entry")
                }
            }
        }
        Result.error(problem: e) => { testing.fail("recursive fat failed: " + e.message) }
    }
    expect_invalid(macho.new_fat_file_recursive(outer, 0))
    let bad_offset = bytes.copy(outer)
    put_u32be(bad_offset, 16, 1000)
    expect_invalid(macho.new_fat_file(bad_offset))
    expect_invalid(macho.new_fat_file_recursive(bad_offset, 8))
    let empty_fat = bytes.copy(outer)
    put_u32be(empty_fat, 4, 0)
    expect_invalid(macho.new_fat_file(empty_fat))
    let short_fat = bytes.new()
    append_u32be(short_fat, 0xcafebabe)
    append_u32be(short_fat, 1)
    append_u32be(short_fat, 7)
    expect_invalid(macho.new_fat_file(short_fat))

    let bad_cmd = build_macho_header(1, 8)
    append_u32le(bad_cmd, 0x99)
    append_u32le(bad_cmd, 4)
    expect_invalid(macho.new_file(bad_cmd))
    let bad_cmdsz = build_macho_header(1, 100)
    append_u32le(bad_cmdsz, 0x99)
    append_u32le(bad_cmdsz, 8)
    expect_invalid(macho.new_file(bad_cmdsz))
    let no_cmd_space = build_macho_header(1, 0)
    append_u32le(no_cmd_space, 0x99)
    append_u32le(no_cmd_space, 8)
    expect_invalid(macho.new_file(no_cmd_space))
    let bad_seg = build_macho_header(1, 72)
    append_u32le(bad_seg, 0x19)
    append_u32le(bad_seg, 72)
    append_u32le(bad_seg, 0)
    append_u32le(bad_seg, 0)
    append_u32le(bad_seg, 0)
    append_u32le(bad_seg, 0)
    append_u32le(bad_seg, 0)
    append_u32le(bad_seg, 0)
    append_u32le(bad_seg, 0)
    append_u32le(bad_seg, 0)
    append_u32le(bad_seg, 1)
    append_u32le(bad_seg, 0)
    expect_invalid(macho.new_file(bad_seg))
    let bad_symtab = build_macho_header(1, 24)
    append_u32le(bad_symtab, 2)
    append_u32le(bad_symtab, 24)
    append_u32le(bad_symtab, 32)
    append_u32le(bad_symtab, 100)
    append_u32le(bad_symtab, 40)
    append_u32le(bad_symtab, 10)
    expect_invalid(macho.new_file(bad_symtab))

    let relbuf = bytes.new()
    append_u32le(relbuf, 0x62000010)
    append_u32le(relbuf, 0x20)
    append_u32le(relbuf, 0x83000005)
    append_u32le(relbuf, 0x40)
    append_u32le(relbuf, 0x09000022)
    append_u32le(relbuf, 7)
    let rel_sh = MachoSectionHeader(name: "__text", seg: "__TEXT", addr: 0, size: 0, offset: 0, align: 0, reloff: 0, nreloc: 2, flags: 0)
    let rel_sec = MachoSection(section_header: rel_sh, reader_at: relbuf, relocs: [])
    let dcmd = MachoDysymtabCmd(
        cmd: 0xb, len: 80, ilocalsym: 0, nlocalsym: 0, iextdefsym: 0, nextdefsym: 0,
        iundefsym: 0, nundefsym: 0, tocoffset: 0, ntoc: 0, modtaboff: 0, nmodtab: 0,
        extrefsymoff: 0, nextrefsyms: 0, indirectsymoff: 0, nindirectsyms: 0,
        extreloff: 0, nextrel: 0, locreloff: 16, nlocrel: 1)
    let dysym = MachoDysymtab(dysymtab_cmd: dcmd, indirect_syms: [], raw: relbuf)
    let sym_cmd = MachoSymtabCmd(cmd: 2, len: 24, symoff: 0, nsyms: 1, stroff: 0, strsize: 0)
    let sym_list: [MachoNlist] = [
        MachoNlist(name: "_main", type_value: 15, sect: 1, desc: 0, value: 0x1000),
    ]
    let symtab = MachoSymtab(symtab_cmd: sym_cmd, syms: sym_list, raw: relbuf)
    let fh = MachoFileHeader(magic: 0xfeedfacf, cpu: 16777223, sub_cpu: 3, type_value: 2, ncmd: 0, cmdsz: 0, flags: 0)
    let file = MachoFile(
        file_header: fh, loads: [], segments: [], sections: [rel_sec],
        symtab: Option.some(value: symtab), dysymtab: Option.some(value: dysym),
        dylibs: [], rpaths: [], threads: [], byte_order: 1, data: relbuf, is_64: true)
    when macho.file_symbols(file) is {
        Result.ok(value: syms) => {
            testing.equal(syms.length(), 1)
            testing.equal(syms[0].name, "_main")
        }
        Result.error(problem: e) => { testing.fail("macho file symbols failed: " + e.message) }
    }
    when macho.file_relocations(file) is {
        Result.ok(value: relocs) => {
            testing.equal(relocs.length(), 2)
            testing.equal(relocs[0].addr, 0x10)
            testing.equal(relocs[0].type_value, 2)
            testing.equal(relocs[0].len, 3)
            testing.is_true(relocs[0].pcrel)
            testing.is_true(not relocs[0].extern)
            testing.is_true(not relocs[0].scattered)
            testing.equal(relocs[0].value, 0x20)
            testing.equal(relocs[1].addr, 5)
            testing.equal(relocs[1].type_value, 3)
            testing.is_true(relocs[1].scattered)
            testing.equal(relocs[1].value, 0x40)
        }
        Result.error(problem: e) => { testing.fail("macho file relocations failed: " + e.message) }
    }
    when macho.file_dysymtab_relocations(file) is {
        Result.ok(value: relocs) => {
            testing.equal(relocs.length(), 1)
            testing.equal(relocs[0].addr, 0x22)
            testing.equal(relocs[0].type_value, 9)
            testing.is_true(relocs[0].extern)
            testing.equal(relocs[0].len, 1)
            testing.equal(relocs[0].value, 7)
        }
        Result.error(problem: e) => { testing.fail("macho dysymtab relocations failed: " + e.message) }
    }
    let bad_rel_sh = MachoSectionHeader(name: "__text", seg: "__TEXT", addr: 0, size: 0, offset: 0, align: 0, reloff: 0, nreloc: 4, flags: 0)
    let bad_rel_sec = MachoSection(section_header: bad_rel_sh, reader_at: relbuf, relocs: [])
    let bad_file = MachoFile(
        file_header: fh, loads: [], segments: [], sections: [bad_rel_sec],
        symtab: Option.some(value: symtab), dysymtab: Option.none,
        dylibs: [], rpaths: [], threads: [], byte_order: 1, data: relbuf, is_64: true)
    expect_invalid(macho.file_relocations(bad_file))
    let bad_dcmd = MachoDysymtabCmd(
        cmd: 0xb, len: 80, ilocalsym: 0, nlocalsym: 0, iextdefsym: 0, nextdefsym: 0,
        iundefsym: 0, nundefsym: 0, tocoffset: 0, ntoc: 0, modtaboff: 0, nmodtab: 0,
        extrefsymoff: 0, nextrefsyms: 0, indirectsymoff: 0, nindirectsyms: 0,
        extreloff: 24, nextrel: 2, locreloff: 0, nlocrel: 0)
    let bad_dysym = MachoDysymtab(dysymtab_cmd: bad_dcmd, indirect_syms: [], raw: relbuf)
    let bad_dysym_file = MachoFile(
        file_header: fh, loads: [], segments: [], sections: [],
        symtab: Option.some(value: symtab), dysymtab: Option.some(value: bad_dysym),
        dylibs: [], rpaths: [], threads: [], byte_order: 1, data: relbuf, is_64: true)
    expect_invalid(macho.file_dysymtab_relocations(bad_dysym_file))
}

function test_dwarf() {
    let frame = build_debug_frame64()
    when dwarf.parse_debug_frame(frame, true, 8) is {
        Result.ok(value: parsed) => {
            testing.equal(parsed.cies.length(), 1)
            testing.equal(parsed.fdes.length(), 1)
            let cie = parsed.cies[0]
            testing.equal(cie.version, 1)
            testing.equal(cie.augmentation, "zR")
            testing.equal(cie.code_alignment_factor, 1)
            testing.equal(cie.data_alignment_factor, -8)
            testing.equal(cie.return_address_register, 16)
            testing.is_true(cie.has_z)
            testing.is_true(cie.has_fde_encoding)
            testing.equal(cie.fde_encoding, 0)
            testing.equal(bytes.length(cie.initial_instructions), 2)
            let fde = parsed.fdes[0]
            testing.equal(fde.cie_offset, 0)
            testing.equal(fde.initial_location, 0x401000)
            testing.equal(fde.address_range, 0x100)
            testing.equal(bytes.length(fde.instructions), 2)
            when dwarf.frame_fde_for_pc(parsed, 0x401050) is {
                Option.some(value: found) => { testing.equal(found.initial_location, 0x401000) }
                Option.none => { testing.fail("expected FDE for PC") }
            }
            testing.is_none(dwarf.frame_fde_for_pc(parsed, 0x401200))
        }
        Result.error(problem: e) => { testing.fail("debug_frame parse failed: " + e.message) }
    }
    when dwarf.parse_debug_frame(build_debug_frame_v4_32(), true, 4) is {
        Result.ok(value: parsed) => {
            testing.equal(parsed.cies.length(), 1)
            testing.equal(parsed.cies[0].version, 4)
            testing.equal(parsed.cies[0].address_size, 4)
            testing.equal(parsed.cies[0].segment_size, 0)
            testing.equal(parsed.fdes.length(), 1)
            testing.equal(parsed.fdes[0].initial_location, 0x401000)
            testing.equal(parsed.fdes[0].address_range, 0x40)
        }
        Result.error(problem: e) => { testing.fail("debug_frame v4 parse failed: " + e.message) }
    }
    when dwarf.parse_eh_frame(build_eh_frame(), true) is {
        Result.ok(value: parsed) => {
            testing.equal(parsed.cies.length(), 1)
            testing.equal(parsed.cies[0].fde_encoding, 3)
            testing.equal(parsed.fdes.length(), 1)
            testing.equal(parsed.fdes[0].cie_offset, 0)
            testing.equal(parsed.fdes[0].initial_location, 0x402000)
            testing.equal(parsed.fdes[0].address_range, 0x80)
        }
        Result.error(problem: e) => { testing.fail("eh_frame parse failed: " + e.message) }
    }

    let enc_u16 = bytes.new()
    bytes.append(enc_u16, 0x34)
    bytes.append(enc_u16, 0x12)
    when dwarf.decode_encoded_pointer(enc_u16, 0, 2, 4, true, 2) is {
        Result.ok(value: v) => {
            testing.equal(v.value, 0x1234)
            testing.equal(v.next, 2)
        }
        Result.error(problem: e) => { testing.fail("encoded u16 failed: " + e.message) }
    }
    let enc_s16 = bytes.new()
    bytes.append(enc_s16, 0xfe)
    bytes.append(enc_s16, 0xff)
    when dwarf.decode_encoded_pointer(enc_s16, 0, 0x0a, 4, true, 2) is {
        Result.ok(value: v) => { testing.equal(v.value, -2) }
        Result.error(problem: e) => { testing.fail("encoded s16 failed: " + e.message) }
    }
    let enc_uleb = bytes.new()
    bytes.append(enc_uleb, 0xac)
    bytes.append(enc_uleb, 0x02)
    when dwarf.decode_encoded_pointer(enc_uleb, 0, 1, 4, true, 2) is {
        Result.ok(value: v) => { testing.equal(v.value, 300) }
        Result.error(problem: e) => { testing.fail("encoded uleb failed: " + e.message) }
    }
    let enc_sleb = bytes.new()
    bytes.append(enc_sleb, 0x7f)
    when dwarf.decode_encoded_pointer(enc_sleb, 0, 9, 4, true, 1) is {
        Result.ok(value: v) => { testing.equal(v.value, -1) }
        Result.error(problem: e) => { testing.fail("encoded sleb failed: " + e.message) }
    }
    let enc_abs = bytes.new()
    append_u32le(enc_abs, 0x01020304)
    when dwarf.decode_encoded_pointer(enc_abs, 0, 0, 4, true, 4) is {
        Result.ok(value: v) => { testing.equal(v.value, 0x01020304) }
        Result.error(problem: e) => { testing.fail("encoded absptr failed: " + e.message) }
    }
    expect_invalid(dwarf.decode_encoded_pointer(enc_abs, 0, 0x0d, 4, true, 4))
    expect_invalid(dwarf.decode_encoded_pointer(enc_abs, 0, 3, 4, true, 3))

    expect_invalid(dwarf.parse_debug_frame(bytes.from_string("abc"), true, 8))
    let trunc_len = bytes.new()
    append_u32le(trunc_len, 5)
    expect_invalid(dwarf.parse_debug_frame(trunc_len, true, 8))
    let bad_aug = bytes.new()
    append_u32le(bad_aug, 5)
    append_u32le(bad_aug, 0xffffffff)
    bytes.append(bad_aug, 1)
    bytes.append(bad_aug, 122)
    bytes.append(bad_aug, 82)
    bytes.append(bad_aug, 120)
    bytes.append(bad_aug, 120)
    expect_invalid(dwarf.parse_debug_frame(bad_aug, true, 8))
    let bad_version = bytes.new()
    append_u32le(bad_version, 5)
    append_u32le(bad_version, 0xffffffff)
    bytes.append(bad_version, 5)
    expect_invalid(dwarf.parse_debug_frame(bad_version, true, 8))
    let unknown_cie = bytes.new()
    append_u32le(unknown_cie, 4)
    append_u32le(unknown_cie, 7)
    expect_invalid(dwarf.parse_debug_frame(unknown_cie, true, 8))
    let trailing = bytes.copy(frame)
    append_u32le(trailing, 0)
    bytes.append(trailing, 1)
    expect_invalid(dwarf.parse_debug_frame(trailing, true, 8))
    let terminated = bytes.copy(frame)
    append_u32le(terminated, 0)
    when dwarf.parse_debug_frame(terminated, true, 8) is {
        Result.ok(value: parsed) => { testing.equal(parsed.fdes.length(), 1) }
        Result.error(problem: e) => { testing.fail("terminated frame failed: " + e.message) }
    }
    let bad_field = bytes.new()
    bytes.append(bad_field, 5)
    expect_invalid(dwarf.decode_field(bad_field, 0, 1, 5, 8, 4))
    let bad_entries = bytes.new()
    bytes.append(bad_entries, 9)
    let empty_abbrevs: [DwarfAbbrev] = []
    expect_invalid(dwarf.parse_entries(bad_entries, empty_abbrevs, 0, 8, 4))
}

function test_pdb() {
    let msf_data = build_msf()
    testing.is_true(zigdebug2.pdb_msf_signature_ok(msf_data))
    testing.is_true(not zigdebug2.pdb_msf_signature_ok(bytes.from_string("not a pdb file")))
    testing.is_true(not zigdebug2.pdb_msf_signature_ok(build_min_macho64()))
    when zigdebug2.pdb_parse_msf(msf_data) is {
        Result.ok(value: msf) => {
            testing.equal(msf.block_size, 512)
            testing.equal(msf.free_block_map, 1)
            testing.equal(msf.num_blocks, 8)
            testing.equal(msf.directory_bytes, 40)
            testing.equal(msf.block_map_addr, 2)
            testing.equal(msf.directory_blocks.length(), 1)
            testing.equal(msf.directory_blocks[0], 3)
            testing.equal(msf.stream_sizes.length(), 3)
            testing.equal(msf.stream_sizes[0], 5)
            testing.equal(msf.stream_sizes[1], 600)
            testing.equal(msf.stream_sizes[2], 0)
            testing.equal(msf.stream_blocks.length(), 3)
            testing.equal(msf.stream_blocks[0].length(), 1)
            testing.equal(msf.stream_blocks[1].length(), 2)
            testing.equal(msf.stream_blocks[2].length(), 0)
            when zigdebug2.pdb_msf_extract_stream(msf_data, msf, 0) is {
                Result.ok(value: stream) => {
                    testing.equal(bytes.length(stream), 5)
                    when bytes.to_string(stream) is {
                        Result.ok(value: text) => { testing.equal(text, "hello") }
                        Result.error(problem: e) => { testing.fail("stream decode failed: " + e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail("stream 0 failed: " + e.message) }
            }
            when zigdebug2.pdb_msf_extract_stream(msf_data, msf, 1) is {
                Result.ok(value: stream) => {
                    testing.equal(bytes.length(stream), 600)
                    testing.equal(_runtime_bytes_get(stream, 0), 65)
                    testing.equal(_runtime_bytes_get(stream, 511), 65)
                    testing.equal(_runtime_bytes_get(stream, 512), 66)
                    testing.equal(_runtime_bytes_get(stream, 599), 66)
                }
                Result.error(problem: e) => { testing.fail("stream 1 failed: " + e.message) }
            }
            when zigdebug2.pdb_msf_extract_stream(msf_data, msf, 2) is {
                Result.ok(value: stream) => { testing.equal(bytes.length(stream), 0) }
                Result.error(problem: e) => { testing.fail("stream 2 failed: " + e.message) }
            }
            testing.is_true(errors.is_kind(zigdebug2.pdb_msf_extract_stream(msf_data, msf, 3), ErrorKind.invalid_input))
        }
        Result.error(problem: e) => { testing.fail("MSF parse failed: " + e.message) }
    }
    when zigdebug2.pdb_msf_stream(msf_data, 0) is {
        Result.ok(value: stream) => { testing.equal(bytes.length(stream), 5) }
        Result.error(problem: e) => { testing.fail("MSF stream wrapper failed: " + e.message) }
    }

    let bad_sig = bytes.copy(msf_data)
    bytes.set(bad_sig, 0, 88)
    expect_invalid(zigdebug2.pdb_parse_msf(bad_sig))
    let bad_block_size = bytes.copy(msf_data)
    put_u32le(bad_block_size, 32, 500)
    expect_invalid(zigdebug2.pdb_parse_msf(bad_block_size))
    let bad_num_blocks = bytes.copy(msf_data)
    put_u32le(bad_num_blocks, 40, 100)
    expect_invalid(zigdebug2.pdb_parse_msf(bad_num_blocks))
    let bad_free_map = bytes.copy(msf_data)
    put_u32le(bad_free_map, 36, 0)
    expect_invalid(zigdebug2.pdb_parse_msf(bad_free_map))
    let bad_block_map = bytes.copy(msf_data)
    put_u32le(bad_block_map, 52, 0)
    expect_invalid(zigdebug2.pdb_parse_msf(bad_block_map))
    let bad_dir_size = bytes.copy(msf_data)
    put_u32le(bad_dir_size, 44, 0)
    expect_invalid(zigdebug2.pdb_parse_msf(bad_dir_size))
    let bad_dir_block = bytes.copy(msf_data)
    put_u32le(bad_dir_block, 1024, 99)
    expect_invalid(zigdebug2.pdb_parse_msf(bad_dir_block))
    let bad_stream_count = bytes.copy(msf_data)
    put_u32le(bad_stream_count, 1536, 1000)
    expect_invalid(zigdebug2.pdb_parse_msf(bad_stream_count))
    let bad_stream_block = bytes.copy(msf_data)
    put_u32le(bad_stream_block, 1536 + 20, 99)
    expect_invalid(zigdebug2.pdb_parse_msf(bad_stream_block))
    let bad_stream_table = bytes.copy(msf_data)
    put_u32le(bad_stream_table, 1536 + 12, 2000)
    expect_invalid(zigdebug2.pdb_parse_msf(bad_stream_table))

    when zigdebug2.pdb_parse_dbi_header(build_dbi_header()) is {
        Result.ok(value: h) => {
            testing.equal(h.version_signature, 0xffffffff)
            testing.equal(h.version_header, 19990903)
            testing.equal(h.age, 7)
            testing.equal(h.global_stream_index, 1)
            testing.equal(h.build_number, 14)
            testing.equal(h.public_stream_index, 2)
            testing.equal(h.symbol_record_stream, 3)
            testing.equal(h.mod_info_size, 100)
            testing.equal(h.section_contribution_size, 200)
            testing.equal(h.section_map_size, 300)
            testing.equal(h.source_info_size, 400)
            testing.equal(h.type_server_map_size, 500)
            testing.equal(h.mfc_type_server_index, 1)
            testing.equal(h.optional_dbg_header_size, 600)
            testing.equal(h.ec_substream_size, 700)
            testing.equal(h.flags, 1)
            testing.equal(h.machine, 0x8664)
        }
        Result.error(problem: e) => { testing.fail("DBI header failed: " + e.message) }
    }
    expect_invalid(zigdebug2.pdb_parse_dbi_header(bytes.from_string("short")))
    let bad_dbi_sig = build_dbi_header()
    put_u32le(bad_dbi_sig, 0, 0)
    expect_invalid(zigdebug2.pdb_parse_dbi_header(bad_dbi_sig))
    let bad_dbi_ver = build_dbi_header()
    put_u32le(bad_dbi_ver, 4, 1)
    expect_invalid(zigdebug2.pdb_parse_dbi_header(bad_dbi_ver))

    let cv = bytes.new()
    append_u16le(cv, 5)
    append_u16le(cv, 0x1101)
    bytes.append_string(cv, "abc")
    append_u16le(cv, 2)
    append_u16le(cv, 0x0006)
    when zigdebug2.pdb_parse_cv_records(cv) is {
        Result.ok(value: records) => {
            testing.equal(records.length(), 2)
            testing.equal(records[0].kind, 0x1101)
            testing.equal(records[0].length, 5)
            testing.equal(bytes.length(records[0].data), 3)
            when bytes.to_string(records[0].data) is {
                Result.ok(value: text) => { testing.equal(text, "abc") }
                Result.error(problem: e) => { testing.fail("record payload failed: " + e.message) }
            }
            testing.equal(records[1].kind, 6)
            testing.equal(records[1].length, 2)
            testing.equal(bytes.length(records[1].data), 0)
        }
        Result.error(problem: e) => { testing.fail("CV record parse failed: " + e.message) }
    }
    let bad_cv_short = bytes.new()
    append_u16le(bad_cv_short, 2)
    bytes.append(bad_cv_short, 1)
    expect_invalid(zigdebug2.pdb_parse_cv_records(bad_cv_short))
    let bad_cv_len = bytes.new()
    append_u16le(bad_cv_len, 1)
    append_u16le(bad_cv_len, 6)
    expect_invalid(zigdebug2.pdb_parse_cv_records(bad_cv_len))
    let bad_cv_over = bytes.new()
    append_u16le(bad_cv_over, 20)
    append_u16le(bad_cv_over, 6)
    bytes.append(bad_cv_over, 0)
    expect_invalid(zigdebug2.pdb_parse_cv_records(bad_cv_over))
}

function main() {
    test_elf()
    test_pe()
    test_macho()
    test_dwarf()
    test_pdb()
    write_string("debug_format_full_test ok\n")
}
