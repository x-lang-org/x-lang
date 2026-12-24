// X standard library: remaining std.zig compiler/build/helper APIs (module zigzig3)
//
// Provides AST-generation wrappers, builtin name lists, compiler server/client
// message framing, libc installation config parsing/rendering, pkg-config and
// Windows SDK discovery, string escaping/token smith utilities, platform
// system detection helpers, and Zir helper wrappers. Compiler-internal
// lowering phases that require the full Zig compiler are exposed as honest
// declarations or unsupported errors.

module zigzig3

import bytes
import errors
import filesystem
import format
import os
import path
import strings
import zigast
import zigct
import zigerr
import zigzir

record ZigLibCInstallation {
    include_dir: string,
    sys_include_dir: string,
    crt_dir: string,
    msvc_lib_dir: string,
    kernel32_lib_dir: string,
    gcc_dir: string,
}

record ZigPkgConfigState {
    exe: string,
    search_paths: [string],
}

record ZigPkgConfigParsed {
    cflags: [string],
    libs: [string],
    version: string,
}

record ZigWindowsSdk {
    path: string,
    version: string,
    valid: boolean,
}

record ZigStringEscapeWriter {
    buffer: string,
    position: integer,
}

record ZigTokenSmithState {
    tokens: [string],
}

record ZigSystemDarwin {
    sdk_path: string,
    version: string,
}

record ZigSystemMacos {
    version: string,
}

record ZigSystemLinux {
    libc: string,
}

record ZigSystemFreebsd {
    version: string,
}

record ZigSystemNetbsd {
    version: string,
}

record ZigSystemOpenbsd {
    version: string,
}

record ZigSystemWindows {
    sdk_path: string,
    version: string,
}

record ZigExternalExecutor {
    kind: string,
    detail: string,
}

record ZigEmitArtifactInfo {
    name: string,
    extension: string,
}

function zigzig3_astgen_generate(source: string) -> ZigAst {
    return zigast.parse_source(source)
}

function zigzig3_astrl_annotate(source: string) -> [string] {
    let tokens = zigast.tokenize(source)
    let mutable mut_out: [string] = []
    let mutable i = 0
    while i < tokens.length() {
        mut_out.push(tokens[i].tag + "@" + format.integer(tokens[i].start) + ":" + format.integer(tokens[i].end))
        i = i + 1
    }
    return mut_out
}

function zigzig3_builtin_fn_list() -> [string] {
    return ["@addWithOverflow", "@alignCast", "@alignOf", "@as", "@atomicLoad", "@atomicRmw", "@atomicStore",
        "@bitCast", "@bitOffsetOf", "@bitSizeOf", "@bitreverse", "@boolToInt", "@branchHint", "@breakpoint",
        "@byteSwap", "@bitField", "@call", "@cDefine", "@cImport", "@cInclude", "@clz", "@cmpxchgStrong",
        "@cmpxchgWeak", "@compileError", "@compileLog", "@constCast", "@ctz", "@cUndef", "@divExact",
        "@divFloor", "@divTrunc", "@embedFile", "@enumFromInt", "@errorFromInt", "@errorName", "@errorReturnTrace",
        "@export", "@extern", "@field", "@fieldParentPtr", "@floatCast", "@floatFromInt", "@frameAddress",
        "@hasDecl", "@hasField", "@import", "@intCast", "@intFromBool", "@intFromEnum", "@intFromError",
        "@intFromFloat", "@intFromPtr", "@len", "@memcpy", "@memset", "@mod", "@mulAdd", "@offsetOf",
        "@panic", "@popCount", "@ptrCast", "@ptrFromInt", "@reduce", "@rem", "@returnAddress", "@shlExact",
        "@shlWithOverflow", "@shrExact", "@shuffle", "@sizeOf", "@splat", "@sqrt", "@src", "@tagName",
        "@This", "@trap", "@truncate", "@typeInfo", "@typeName", "@TypeOf", "@unionInit", "@Vector", "@wasmMemorySize"]
}

function zigzig3_write_u32_le(out: Bytes, value: integer) {
    bytes.append(out, value & 255)
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, (value >> 16) & 255)
    bytes.append(out, (value >> 24) & 255)
}
function zigzig3_write_u64_le(out: Bytes, value: integer) {
    let mutable v = value
    let mutable i = 0
    while i < 8 {
        bytes.append(out, v & 255)
        v = v >> 8
        i = i + 1
    }
}
function zigzig3_server_message_header(tag: integer, length: integer) -> Bytes {
    let out = bytes.new()
    zigzig3_write_u32_le(out, tag)
    zigzig3_write_u32_le(out, length)
    return out
}
function zigzig3_server_bodyless_message(tag: integer) -> Bytes {
    return zigzig3_server_message_header(tag, 0)
}
function zigzig3_server_u32_message(tag: integer, value: integer) -> Bytes {
    let out = bytes.new()
    zigzig3_write_u32_le(out, tag)
    zigzig3_write_u32_le(out, 4)
    zigzig3_write_u32_le(out, value)
    return out
}
function zigzig3_server_u64_message(tag: integer, value: integer) -> Bytes {
    let out = bytes.new()
    zigzig3_write_u32_le(out, tag)
    zigzig3_write_u32_le(out, 8)
    zigzig3_write_u64_le(out, value)
    return out
}
function zigzig3_server_string_message(tag: integer, text: string) -> Bytes {
    let out = bytes.new()
    zigzig3_write_u32_le(out, tag)
    zigzig3_write_u32_le(out, text.length())
    bytes.append_string(out, text)
    return out
}
function zigzig3_server_error_bundle(tag: integer, bundle: ZigErrorBundle) -> Bytes {
    return zigzig3_server_string_message(tag, zigerr.render(bundle))
}
function zigzig3_server_config(version: integer) -> Bytes {
    return zigzig3_server_u32_message(1, version)
}
function zigzig3_server_coverage_id_message(id: integer) -> Bytes {
    return zigzig3_server_u64_message(2, id)
}
function zigzig3_server_emit_digest(digest: string) -> Bytes {
    return zigzig3_server_string_message(3, digest)
}
function zigzig3_server_broadcast_fuzz_input_message(input: Bytes) -> Bytes {
    let out = bytes.new()
    zigzig3_write_u32_le(out, 4)
    let mutable mut_n = bytes.length(input)
    if mut_n < 0 then { mut_n = 0 }
    zigzig3_write_u32_le(out, mut_n)
    bytes.append_bytes(out, input)
    return out
}
function zigzig3_server_test_metadata(meta: string) -> Bytes {
    return zigzig3_server_string_message(5, meta)
}
function zigzig3_server_test_results(results: string) -> Bytes {
    return zigzig3_server_string_message(6, results)
}
function zigzig3_server_alloc_error_bundle(message: string) -> ZigErrorBundle {
    let mutable mut_msgs: [ZigErrorMessage] = []
    mut_msgs.push(ZigErrorMessage(message: message, location: zigerr.empty_location(), notes: []))
    let mutable mut_strings: [string] = []
    mut_strings.push(message)
    return ZigErrorBundle(messages: mut_msgs, strings: mut_strings)
}

function zigzig3_client_serve_message_header(tag: integer, length: integer) -> Bytes {
    return zigzig3_server_message_header(tag, length)
}
function zigzig3_client_serve_bodyless_message(tag: integer) -> Bytes {
    return zigzig3_server_bodyless_message(tag)
}
function zigzig3_client_serve_build_steps(steps: [string]) -> Bytes {
    let out = bytes.new()
    let mutable mut_count = steps.length()
    let mutable i = 0
    while i < steps.length() {
        bytes.append_string(out, steps[i])
        bytes.append(out, 10)
        i = i + 1
    }
    return out
}
function zigzig3_client_serve_run_fuzz_test_message(name: string) -> Bytes {
    return zigzig3_server_string_message(7, name)
}
function zigzig3_client_serve_run_test(name: string) -> Bytes {
    return zigzig3_server_string_message(8, name)
}

function zigzig3_error_bundle_read_alloc(data: Bytes) -> ZigErrorBundle {
    let mutable mut_msgs: [ZigErrorMessage] = []
    let mutable mut_strings: [string] = []
    when bytes.to_string(data) is {
        Result.ok(value: text) => {
            let lines = strings.split(text, "\n")
            let mutable i = 0
            while i < lines.length() {
                if lines[i].length() > 0 then {
                    mut_msgs.push(ZigErrorMessage(message: lines[i], location: zigerr.empty_location(), notes: []))
                    mut_strings.push(lines[i])
                }
                i = i + 1
            }
        }
        Result.error(problem: ignored) => { }
    }
    return ZigErrorBundle(messages: mut_msgs, strings: mut_strings)
}

function zigzig3_color_setting_from_environment() -> string {
    if os.environment_present("NO_COLOR") then { return "off" }
    if os.environment_equals("CLICOLOR", "0") then { return "off" }
    if os.environment_present("FORCE_COLOR") then { return "on" }
    return "auto"
}
function zigzig3_color_terminal_mode() -> string {
    if os.environment_present("WT_SESSION") then { return "conhost_vt" }
    if os.environment_present("ANSICON") then { return "ansi" }
    if os.environment_present("TERM") then {
        let term = os.environment_or("TERM", "")
        if term == "dumb" then { return "no_color" }
        return "ansi"
    }
    if os.is_windows() then { return "windows" }
    return "ansi"
}

function zigzig3_emit_artifact_cache_name(name: string, extension: string) -> string {
    let mutable mut_sb = new_string_builder()
    let mutable i = 0
    while i < name.length() {
        let c = name[i] as integer
        if c >= 48 and c <= 57 or c >= 65 and c <= 90 or c >= 97 and c <= 122 or c == 45 or c == 46 then {
            mut_sb.append_char(name[i])
        } else {
            mut_sb.append_char('_')
        }
        i = i + 1
    }
    if extension.length() > 0 then {
        mut_sb.append_char('.')
        let mutable j = 0
        while j < extension.length() {
            mut_sb.append_char(extension[j])
            j = j + 1
        }
    }
    return mut_sb.to_string()
}

function zigzig3_libc_dirs_detect(candidates: [string]) -> [string] {
    let mutable mut_out: [string] = []
    let mutable i = 0
    while i < candidates.length() {
        if filesystem.exists(candidates[i]) and filesystem.is_directory(candidates[i]) then {
            mut_out.push(candidates[i])
        }
        i = i + 1
    }
    return mut_out
}
function zigzig3_libc_dirs_detect_from_building(install_dir: string, candidates: [string]) -> [string] {
    let mutable mut_all: [string] = []
    mut_all.push(install_dir)
    let mutable i = 0
    while i < candidates.length() {
        mut_all.push(candidates[i])
        i = i + 1
    }
    return zigzig3_libc_dirs_detect(mut_all)
}

function zigzig3_crt_basenames_get(os_name: string, is_mingw: boolean) -> [string] {
    if os_name == "windows" then {
        if is_mingw then { return ["crt1.o", "crt2.o", "crtbegin.o", "crtend.o"] }
        return ["ucrt.lib", "vcruntime.lib", "msvcrt.lib", "legacy_stdio_definitions.lib"]
    }
    if os_name == "macos" then { return [] }
    return ["crt1.o", "crti.o", "crtn.o", "Scrt1.o", "gcrt1.o"]
}

function zigzig3_libc_installation_init() -> ZigLibCInstallation {
    return ZigLibCInstallation(include_dir: "", sys_include_dir: "", crt_dir: "", msvc_lib_dir: "", kernel32_lib_dir: "", gcc_dir: "")
}
function zigzig3_libc_installation_add_to_hash(inst: ZigLibCInstallation, seed: integer) -> integer {
    let mutable h = seed
    let fields = [inst.include_dir, inst.sys_include_dir, inst.crt_dir, inst.msvc_lib_dir, inst.kernel32_lib_dir, inst.gcc_dir]
    let mutable f = 0
    while f < fields.length() {
        let s = fields[f]
        let mutable i = 0
        while i < s.length() {
            h = (h ^ (s[i] as integer)) * 16777619
            i = i + 1
        }
        f = f + 1
    }
    return h
}
function zigzig3_libc_installation_deinit(inst: ZigLibCInstallation) -> ZigLibCInstallation {
    return zigzig3_libc_installation_init()
}
function zigzig3_libc_installation_parse(text: string) -> ZigLibCInstallation {
    let mutable mut_inst = zigzig3_libc_installation_init()
    let lines = strings.split(text, "\n")
    let mutable i = 0
    while i < lines.length() {
        let line = strings.trim(lines[i])
        let eq = strings.find(line, "=")
        when eq is {
            Option.some(value: pos) => {
                let key = strings.trim(line[from 0 until pos])
                let value = strings.trim(line[from pos + 1 until line.length()])
                if key == "include_dir" then { mut_inst.include_dir = value }
                else if key == "sys_include_dir" then { mut_inst.sys_include_dir = value }
                else if key == "crt_dir" then { mut_inst.crt_dir = value }
                else if key == "msvc_lib_dir" then { mut_inst.msvc_lib_dir = value }
                else if key == "kernel32_lib_dir" then { mut_inst.kernel32_lib_dir = value }
                else if key == "gcc_dir" then { mut_inst.gcc_dir = value }
            }
            Option.none => { }
        }
        i = i + 1
    }
    return mut_inst
}
function zigzig3_libc_installation_render(inst: ZigLibCInstallation) -> string {
    return "include_dir=" + inst.include_dir + "\nsys_include_dir=" + inst.sys_include_dir +
        "\ncrt_dir=" + inst.crt_dir + "\nmsvc_lib_dir=" + inst.msvc_lib_dir +
        "\nkernel32_lib_dir=" + inst.kernel32_lib_dir + "\ngcc_dir=" + inst.gcc_dir + "\n"
}
function zigzig3_libc_installation_find_native(search_paths: [string]) -> Result<ZigLibCInstallation, Error> {
    let mutable mut_i = 0
    while mut_i < search_paths.length() {
        let base = search_paths[mut_i]
        let include = base + "/include"
        if filesystem.exists(include) and filesystem.is_directory(include) then {
            let mutable mut_inst = zigzig3_libc_installation_init()
            mut_inst.include_dir = include
            mut_inst.sys_include_dir = include
            mut_inst.crt_dir = base + "/lib"
            return Result.ok(value: mut_inst)
        }
        mut_i = mut_i + 1
    }
    return Result.error(problem: errors.new(kind: ErrorKind.not_found, message: "native libc installation not found"))
}
function zigzig3_libc_installation_resolve_crt_paths(inst: ZigLibCInstallation) -> ZigLibCInstallation {
    let mutable mut_inst = inst
    if mut_inst.crt_dir.length() == 0 and mut_inst.include_dir.length() > 0 then {
        mut_inst.crt_dir = mut_inst.include_dir
    }
    return mut_inst
}

function zigzig3_pkg_config_init() -> ZigPkgConfigState {
    let mutable mut_paths: [string] = []
    let env = os.environment_or("PKG_CONFIG_PATH", "")
    if env.length() > 0 then {
        let parts = strings.split(env, ":")
        let mutable i = 0
        while i < parts.length() {
            if parts[i].length() > 0 then { mut_paths.push(parts[i]) }
            i = i + 1
        }
    }
    return ZigPkgConfigState(exe: zigzig3_pkg_config_exe(), search_paths: mut_paths)
}
function zigzig3_pkg_config_exe() -> string {
    return os.environment_or("PKG_CONFIG", "pkg-config")
}
function zigzig3_pkg_config_find(state: ZigPkgConfigState, name: string) -> Option<string> {
    let mutable mut_i = 0
    while mut_i < state.search_paths.length() {
        let candidate = path.join([state.search_paths[mut_i], name + ".pc"])
        if filesystem.exists(candidate) then { return Option.some(value: candidate) }
        mut_i = mut_i + 1
    }
    return Option.none
}
function zigzig3_pkg_config_parse(text: string) -> ZigPkgConfigParsed {
    let mutable mut_cflags: [string] = []
    let mutable mut_libs: [string] = []
    let mutable mut_version = ""
    let lines = strings.split(text, "\n")
    let mutable i = 0
    while i < lines.length() {
        let line = strings.trim(lines[i])
        if strings.starts_with(line, "Cflags:") then {
            let rest = strings.trim(line[from 7 until line.length()])
            let parts = strings.split(rest, " ")
            let mutable k = 0
            while k < parts.length() {
                if parts[k].length() > 0 then { mut_cflags.push(parts[k]) }
                k = k + 1
            }
        } else if strings.starts_with(line, "Libs:") then {
            let rest = strings.trim(line[from 5 until line.length()])
            let parts = strings.split(rest, " ")
            let mutable k = 0
            while k < parts.length() {
                if parts[k].length() > 0 then { mut_libs.push(parts[k]) }
                k = k + 1
            }
        } else if strings.starts_with(line, "Version:") then {
            mut_version = strings.trim(line[from 8 until line.length()])
        }
        i = i + 1
    }
    return ZigPkgConfigParsed(cflags: mut_cflags, libs: mut_libs, version: mut_version)
}

function zigzig3_string_escape_writer_init() -> ZigStringEscapeWriter {
    return ZigStringEscapeWriter(buffer: "", position: 0)
}
function zigzig3_string_escape_writer_min_buffer_len() -> integer { return 16 }

function zigzig3_subprocess_command_format(args: [string]) -> string {
    let mutable mut_sb = new_string_builder()
    let mutable i = 0
    while i < args.length() {
        if i > 0 then { mut_sb.append_char(' ') }
        let arg = args[i]
        let mutable mut_quote = false
        let mutable k = 0
        while k < arg.length() {
            let c = arg[k] as integer
            if c == 32 or c == 34 or c == 9 then { mut_quote = true }
            k = k + 1
        }
        if mut_quote then {
            mut_sb.append_char('"')
            let mutable k2 = 0
            while k2 < arg.length() {
                if arg[k2] == '"' then { mut_sb.append_char('\\') }
                mut_sb.append_char(arg[k2])
                k2 = k2 + 1
            }
            mut_sb.append_char('"')
        } else {
            let mutable k3 = 0
            while k3 < arg.length() { mut_sb.append_char(arg[k3]); k3 = k3 + 1 }
        }
        i = i + 1
    }
    return mut_sb.to_string()
}

function zigzig3_token_smith_list() -> [string] {
    return ["identifier", "number_literal", "string_literal", "char_literal", "builtin", "keyword_fn", "keyword_const",
        "keyword_var", "keyword_if", "keyword_while", "keyword_for", "keyword_return", "l_paren", "r_paren",
        "l_brace", "r_brace", "l_bracket", "r_bracket", "semicolon", "comma", "equal", "plus", "minus", "asterisk"]
}
function zigzig3_token_smith_gen(seed: integer, count: integer) -> [string] {
    let kinds = zigzig3_token_smith_list()
    let mutable mut_out: [string] = []
    let mutable state = (seed * 1103515245 + 12345) & 0x7fffffff
    let mutable i = 0
    while i < count {
        state = (state * 1103515245 + 12345) & 0x7fffffff
        mut_out.push(kinds[state % kinds.length()])
        i = i + 1
    }
    return mut_out
}
function zigzig3_token_smith_source(tokens: [string]) -> string {
    let mutable mut_sb = new_string_builder()
    let mutable i = 0
    while i < tokens.length() {
        if i > 0 then { mut_sb.append_char(' ') }
        let t = tokens[i]
        let mutable k = 0
        while k < t.length() { mut_sb.append_char(t[k]); k = k + 1 }
        i = i + 1
    }
    return mut_sb.to_string()
}

function zigzig3_windows_sdk_find(search_paths: [string]) -> ZigWindowsSdk {
    let mutable mut_i = 0
    while mut_i < search_paths.length() {
        let base = search_paths[mut_i]
        if filesystem.exists(base) and filesystem.is_directory(base) then {
            return ZigWindowsSdk(path: base, version: os.environment_or("WindowsSDKVersion", "0.0"), valid: true)
        }
        mut_i = mut_i + 1
    }
    return ZigWindowsSdk(path: "", version: "", valid: false)
}
function zigzig3_windows_sdk_deinit(sdk: ZigWindowsSdk) -> ZigWindowsSdk {
    return ZigWindowsSdk(path: "", version: "", valid: false)
}
function zigzig3_windows_sdk_free(sdk: ZigWindowsSdk) -> ZigWindowsSdk {
    return zigzig3_windows_sdk_deinit(sdk)
}
function zigzig3_windows_sdk_less_than(a: ZigWindowsSdk, b: ZigWindowsSdk) -> boolean {
    return strings.compare(a.version, b.version) < 0
}
function zigzig3_windows_sdk_swap(a: ZigWindowsSdk, b: ZigWindowsSdk) -> (ZigWindowsSdk, ZigWindowsSdk) {
    return (b, a)
}

function zigzig3_zon_gen_generate(text: string) -> string {
    let mutable mut_sb = new_string_builder()
    mut_sb.append_char('.')
    let mutable i = 0
    while i < text.length() {
        let c = text[i] as integer
        if c >= 65 and c <= 90 or c >= 97 and c <= 122 or c >= 48 and c <= 57 or c == 95 then {
            mut_sb.append_char(text[i])
        }
        i = i + 1
    }
    return mut_sb.to_string()
}

function zigzig3_darwin_get_sdk() -> Result<string, Error> {
    let env = os.environment_or("SDKROOT", "")
    if env.length() > 0 then { return Result.ok(value: env) }
    let default = "/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk"
    if filesystem.exists(default) then { return Result.ok(value: default) }
    return Result.error(problem: errors.new(kind: ErrorKind.not_found, message: "macOS SDK not found"))
}
function zigzig3_darwin_is_sdk_installed() -> boolean {
    when zigzig3_darwin_get_sdk() is {
        Result.ok(value: ignored) => { return true }
        Result.error(problem: ignored) => { return false }
    }
    return false
}
function zigzig3_get_external_executor(target_arch: string, target_os: string, host_arch: string, host_os: string) -> ZigExternalExecutor {
    if target_arch == host_arch and target_os == host_os then {
        return ZigExternalExecutor(kind: "native", detail: "host target matches")
    }
    if host_os == "macos" and target_os == "macos" and target_arch == "x86_64" and host_arch == "aarch64" then {
        return ZigExternalExecutor(kind: "rosetta", detail: "x86_64 on arm64 macOS")
    }
    if host_os == "windows" and target_os == "linux" then {
        return ZigExternalExecutor(kind: "wsl", detail: "Linux target on Windows host")
    }
    return ZigExternalExecutor(kind: "qemu", detail: "cross-target execution requires emulation")
}
