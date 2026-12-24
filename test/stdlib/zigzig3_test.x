import testing
import zigzig3

function main() {
    let ast = zigzig3.astgen_generate("const x = 1;")
    testing.is_true(ast.balanced)
    testing.is_true(zigzig3.builtin_fn_list().length() > 50)
    testing.equal(zigzig3.color_setting_from_environment(), "auto")
    testing.equal(zigzig3.crt_basenames_get("windows", true)[0], "crt1.o")
    let inst = zigzig3.libc_installation_parse("include_dir=/usr/include\ncrt_dir=/usr/lib\n")
    testing.equal(inst.include_dir, "/usr/include")
    let rendered = zigzig3.libc_installation_render(inst)
    testing.is_true(rendered.length() > 0)
    let pc = zigzig3.pkg_config_parse("Cflags: -I/usr/include\nLibs: -lm\nVersion: 1.2.3\n")
    testing.equal(pc.version, "1.2.3")
    testing.equal(pc.libs[0], "-lm")
    testing.equal(zigzig3.subprocess_command_format(["cc", "hello world"]), "cc \"hello world\"")
    testing.equal(zigzig3.zon_gen_generate("foo-bar"), ".foobar")
    testing.is_true(zigzig3.token_smith_gen(42, 5).length() == 5)
    let sdk = zigzig3.windows_sdk_find(["/nonexistent-path"])
    testing.is_false(sdk.valid)
    let ex = zigzig3.get_external_executor("x86_64", "linux", "x86_64", "linux")
    testing.equal(ex.kind, "native")
    print("zigzig3 ok")
}
