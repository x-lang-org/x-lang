import bytes
import testing
import zigmisc

function main() {
    testing.equal(zigmisc.linux_triple("x86_64", "gnu"), "x86_64-linux-gnu")
    testing.equal(zigmisc.musl_arch_name("x86"), "i386")
    testing.equal(zigmisc.os_arch_name("x86_64", "windows"), "x64")
    testing.is_true(zigmisc.can_build_libc("linux", "x86_64", "gnu"))
    testing.is_true(zigmisc.is_libc_lib_name("c"))
    testing.is_false(zigmisc.is_libcxx_lib_name("z"))
    testing.equal(zigmisc.int_byte_size(32), 4)
    testing.equal(zigmisc.bin_name_alloc("windows", "app"), "app.exe")
    testing.equal(zigmisc.serialize_cpu("x86_64", ["avx2"]), "x86_64+avx2")
    testing.is_true(zigmisc.loc_eql(ZigLoc(file: "a", line: 1, column: 2), ZigLoc(file: "a", line: 1, column: 2)))
    testing.is_true(zigmisc.clang_match_starts_with("abcdef", "abc"))
    let parsed = zigmisc.zon_gen_parse_str_lit("\"ok\"")
    when parsed is {
        Result.ok(value: v) => { testing.equal(v, "ok") }
        Result.error(problem: e) => { testing.fail("zon parse failed") }
    }
    let mutable mut_paths = zigmisc.native_paths_init()
    zig_add_path(mut_paths)
    testing.equal(mut_paths.include_dirs.length(), 1)
    let data = bytes.from_string("abcd")
    testing.equal(zigmisc.server_read_u32(data, 0), 1684234849)
    testing.equal(zigmisc.fmt_id(3), "fmt" + xlbrace() + "3" + xrbrace())
    print("zigmisc ok")
}

function zig_add_path(mutable p: ZigNativePaths) {
    zigmisc.native_paths_add_include_dir(p, "/usr/include")
}

function xlbrace() -> string {
    let mutable b = new_string_builder()
    b.append_char(123 as character)
    return b.to_string()
}
function xrbrace() -> string {
    let mutable b = new_string_builder()
    b.append_char(125 as character)
    return b.to_string()
}
