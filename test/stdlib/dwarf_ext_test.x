import bytes
import dwarf
import testing

function au16(data: Bytes, v: integer) {
    bytes.append(data, v & 255)
    bytes.append(data, (v >> 8) & 255)
}

function au32(data: Bytes, v: integer) {
    au16(data, v & 65535)
    au16(data, (v >> 16) & 65535)
}

function au64(data: Bytes, v: integer) {
    au32(data, v & 4294967295)
    au32(data, (v >> 32) & 4294967295)
}

function build_abbrev() -> Bytes {
    let a = bytes.new()
    bytes.append(a, 1)        // code 1
    bytes.append(a, 0x11)     // compile_unit
    bytes.append(a, 1)        // has children
    bytes.append(a, 0x03); bytes.append(a, 0x08)
    bytes.append(a, 0x11); bytes.append(a, 0x01)
    bytes.append(a, 0x12); bytes.append(a, 0x07)
    bytes.append(a, 0x10); bytes.append(a, 0x06)
    bytes.append(a, 0); bytes.append(a, 0)
    bytes.append(a, 2)        // code 2
    bytes.append(a, 0x2e)     // subprogram
    bytes.append(a, 0)        // no children
    bytes.append(a, 0x03); bytes.append(a, 0x08)
    bytes.append(a, 0x11); bytes.append(a, 0x01)
    bytes.append(a, 0x12); bytes.append(a, 0x06)
    bytes.append(a, 0); bytes.append(a, 0)
    bytes.append(a, 0)
    return a
}

function build_info() -> Bytes {
    let body = bytes.new()
    bytes.append(body, 1)
    bytes.append_string(body, "test.c")
    bytes.append(body, 0)
    au64(body, 0x1000)
    au64(body, 0x1000)
    au32(body, 0)
    bytes.append(body, 2)
    bytes.append_string(body, "func")
    bytes.append(body, 0)
    au64(body, 0x1000)
    au32(body, 0x100)
    bytes.append(body, 0)
    bytes.append(body, 0)
    let info = bytes.new()
    au32(info, 7 + bytes.length(body))
    au16(info, 4)
    au32(info, 0)
    bytes.append(info, 8)
    bytes.append_bytes(info, body)
    return info
}

function build_line() -> Bytes {
    let header = bytes.new()
    bytes.append(header, 1)     // min_instruction_length
    bytes.append(header, 1)     // max_ops_per_instruction
    bytes.append(header, 1)     // default_is_stmt
    bytes.append(header, 251)   // line_base = -5
    bytes.append(header, 14)    // line_range
    bytes.append(header, 13)    // opcode_base
    let lengths: [integer] = [0, 1, 1, 1, 1, 0, 0, 0, 1, 0, 0, 1]
    let mutable li = 0
    while li < lengths.length() {
        bytes.append(header, lengths[li])
        li += 1
    }
    bytes.append(header, 0)     // include_directories terminator
    bytes.append_string(header, "test.c")
    bytes.append(header, 0)
    bytes.append(header, 0)     // dir index
    bytes.append(header, 0)     // mtime
    bytes.append(header, 0)     // length
    bytes.append(header, 0)     // file names terminator
    let prog = bytes.new()
    bytes.append(prog, 0)       // extended
    bytes.append(prog, 9)       // sublen = 1 + 8
    bytes.append(prog, 2)       // set_address
    au64(prog, 0x1000)
    bytes.append(prog, 1)       // copy -> row 1
    bytes.append(prog, 2); bytes.append(prog, 16)  // advance_pc 16
    bytes.append(prog, 3); bytes.append(prog, 9)   // advance_line +9 -> line 10
    bytes.append(prog, 1)       // copy -> row 2
    bytes.append(prog, 2); bytes.append(prog, 16)  // advance_pc 16 -> 0x1020
    bytes.append(prog, 0); bytes.append(prog, 1); bytes.append(prog, 1) // end_sequence
    let unit = bytes.new()
    au16(unit, 4)
    au32(unit, bytes.length(header))
    bytes.append_bytes(unit, header)
    bytes.append_bytes(unit, prog)
    let line = bytes.new()
    au32(line, bytes.length(unit))
    bytes.append_bytes(line, unit)
    return line
}

function main() {
    let empty = bytes.new()
    let abbrev = build_abbrev()
    let info = build_info()
    let line = build_line()
    let data_result = dwarf.new(abbrev, empty, empty, info, line, empty, empty, empty)
    let mutable data = DwarfData(abbrev: empty, aranges: empty, frame: empty, info: empty, line: empty, pubnames: empty, ranges: empty, str: empty, line_str: empty, addr: empty, str_offsets: empty, rnglists: empty, types: empty, has_types: false, byte_order: 1)
    when data_result is {
        Result.ok(value: d) => { data = d }
        Result.error(problem: e) => { testing.fail("dwarf.new: " + e.message) }
    }
    let reader_result = dwarf.data_reader(data)
    let mutable reader = DwarfReader(data: data, entries: [], subtree_next: [], depths: [], addr_sizes: [], index: 0, last_children: false)
    when reader_result is {
        Result.ok(value: r) => { reader = r }
        Result.error(problem: e) => { testing.fail("data_reader: " + e.message) }
    }
    let mutable cu = DwarfEntry(offset: 0, tag: 0, children: false, fields: [])
    when dwarf.reader_next(reader) is {
        Result.ok(value: maybe_cu) => {
            when maybe_cu is {
                Option.some(value: e) => { cu = e }
                Option.none => { testing.fail("no CU entry") }
            }
        }
        Result.error(problem: e) => { testing.fail("reader_next: " + e.message) }
    }
    testing.equal(cu.tag, 0x11)
    testing.equal(dwarf.entry_val(cu, 0x03), "test.c")
    testing.equal(dwarf.reader_address_size(reader), 8)
    when dwarf.data_ranges(data, cu) is {
        Result.ok(value: ranges) => {
            testing.equal(ranges.length(), 1)
            let (lo, hi) = ranges[0]
            testing.equal(lo, 0x1000)
            testing.equal(hi, 0x2000)
        }
        Result.error(problem: e) => { testing.fail("ranges: " + e.message) }
    }
    let mutable child = DwarfEntry(offset: 0, tag: 0, children: false, fields: [])
    when dwarf.reader_next(reader) is {
        Result.ok(value: maybe_child) => {
            when maybe_child is {
                Option.some(value: e) => { child = e }
                Option.none => { testing.fail("no child entry") }
            }
        }
        Result.error(problem: e) => { testing.fail("reader_next child: " + e.message) }
    }
    testing.equal(dwarf.entry_val(child, 0x03), "func")
    when dwarf.data_type(data, child.offset) is {
        Result.ok(value: t) => {
            testing.equal(t.name, "func")
            testing.equal(dwarf.type_string(t), "func")
            testing.equal(dwarf.type_common(t).name, "func")
        }
        Result.error(problem: e) => { testing.fail("data_type: " + e.message) }
    }
    when dwarf.data_line_reader(data, cu) is {
        Result.ok(value: lr) => {
            testing.equal(lr.files.length(), 1)
            testing.equal(lr.files[0].name, "test.c")
            testing.equal(lr.entries.length(), 3)
            when dwarf.line_reader_next(lr) is {
                Result.ok(value: maybe_row) => {
                    when maybe_row is {
                        Option.some(value: row) => {
                            testing.equal(row.address, 0x1000)
                            testing.equal(row.line, 1)
                        }
                        Option.none => { testing.fail("no first line row") }
                    }
                }
                Result.error(problem: e) => { testing.fail("line next: " + e.message) }
            }
            when dwarf.line_reader_seek_pc(lr, 0x1015) is {
                Result.ok(value: row2) => {
                    testing.equal(row2.address, 0x1010)
                    testing.equal(row2.line, 10)
                }
                Result.error(problem: e) => { testing.fail("seek_pc: " + e.message) }
            }
            dwarf.line_reader_reset(lr)
            let pos = dwarf.line_reader_tell(lr)
            testing.equal(pos.index, 0)
            testing.equal(dwarf.line_reader_files(lr).length(), 1)
        }
        Result.error(problem: e) => { testing.fail("line_reader: " + e.message) }
    }
    when dwarf.reader_seek_pc(reader, 0x1005) is {
        Result.ok(value: got) => { testing.equal(got.tag, 0x11) }
        Result.error(problem: e) => { testing.fail("reader seek_pc: " + e.message) }
    }
    print("dwarf ext ok")
}
