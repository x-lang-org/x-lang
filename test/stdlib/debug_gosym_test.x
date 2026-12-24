import bytes
import gosym
import testing

function pad_to(data: Bytes, offset: integer) {
    while bytes.length(data) < offset {
        bytes.append(data, 0)
    }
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

function build_pclntab() -> Bytes {
    let data = bytes.new(256)
    pad_to(data, 72)
    bytes.append_string(data, "main.main")
    bytes.append(data, 0)
    append_u32(data, 0)
    bytes.append_string(data, "main.go")
    bytes.append(data, 0)
    bytes.append(data, 2)
    bytes.append(data, 16)
    bytes.append(data, 86)
    bytes.append(data, 16)
    pad_to(data, 0x80)
    append_u32(data, 0)
    append_u32(data, 0x10)
    append_u32(data, 0x20)
    pad_to(data, 0x90)
    append_u32(data, 0)
    append_u32(data, 0)
    append_u32(data, 0)
    append_u32(data, 0x20)
    append_u32(data, 0)
    append_u32(data, 0)
    append_u32(data, 2)
    append_u32(data, 0)
    append_u32(data, 0)
    append_u32(data, 1)
    pad_to(data, 0xB0)
    put_u32(data, 0, 0xfffffff1)
    bytes.set(data, 4, 0)
    bytes.set(data, 5, 0)
    bytes.set(data, 6, 1)
    bytes.set(data, 7, 8)
    put_u64(data, 8, 1)
    put_u64(data, 16, 1)
    put_u64(data, 24, 0x401000)
    put_u64(data, 32, 72)
    put_u64(data, 40, 82)
    put_u64(data, 48, 86)
    put_u64(data, 56, 94)
    put_u64(data, 64, 128)
    return data
}

function main() {
    let data = build_pclntab()
    let table = gosym.new_line_table(data, 0x401000)
    testing.equal(table.version, 120)
    testing.equal(table.nfunc, 1)
    testing.equal(table.nfile, 1)
    testing.equal(table.quantum, 1)
    testing.equal(table.ptr_size, 8)
    testing.equal(table.text_start, 0x401000)
    let lookup = gosym.line_table_lookup(table, 0x401004)
    testing.equal(lookup.ok, true)
    testing.equal(lookup.func_name, "main.main")
    testing.equal(lookup.line, 42)
    testing.equal(lookup.file, "main.go")
    testing.equal(gosym.line_table_pc_to_line(table, 0x401004), 42)
    testing.equal(gosym.line_table_pc_to_file(table, 0x401004), "main.go")
    let outside = gosym.line_table_lookup(table, 0x400000)
    testing.equal(outside.ok, false)
    testing.equal(outside.line, -1)
    let funcs = gosym.line_table_funcs(table)
    testing.equal(funcs.length(), 1)
    testing.equal(funcs[0].name, "main.main")
    testing.equal(funcs[0].entry, 0x401000)
    testing.equal(funcs[0].end, 0x401020)
    testing.equal(funcs[0].frame_size, 0x20)
    let built = gosym.table_with_funcs(table)
    testing.equal(built.funcs.length(), 1)
    testing.equal(built.syms.length(), 1)
    testing.equal(built.syms[0].name, "main.main")
    testing.equal(gosym.sym_base_name("example.com/pkg.(*T).Method"), "Method")
    testing.equal(gosym.sym_package_name("example.com/pkg.(*T).Method"), "example.com/pkg")
    testing.equal(gosym.sym_receiver_name("example.com/pkg.(*T).Method"), "(*T)")
    testing.equal(gosym.sym_base_name("main.main"), "main")
    testing.equal(gosym.sym_package_name("main.main"), "main")
    testing.equal(gosym.sym_receiver_name("main.main"), "")
    testing.equal(gosym.sym_package_name("go:buildid"), "")
    testing.equal(gosym.sym_static(84), false)
    testing.equal(gosym.sym_static(116), true)
    let sym = gosym.sym_of(0x401000, 84, "main.main")
    testing.equal(sym.value, 0x401000)
    testing.equal(sym.type_value, 84)
    testing.equal(sym.name, "main.main")
    write_string("debug_gosym_test ok\n")
}
