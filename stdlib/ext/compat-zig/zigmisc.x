// X standard library: std.zig utilities (module zigmisc)
//
// Pure-X implementations for target/libc naming helpers, build-id conversions,
// source hashing, target-query serialization, path/cache resolution, compiler
// server binary field readers, native-path collection, and small formatting
// and comparison helpers used by std.zig.

module zigmisc

import bytes
import crypto
import errors
import filesystem
import format
import path
import strings
import ziglit
import zigsrc
import zigtarget

record ZigArchOsAbi {
    arch: string,
    os: string,
    abi: string,
}

record ZigNativePaths {
    include_dirs: [string],
    lib_dirs: [string],
    framework_dirs: [string],
    rpaths: [string],
    warnings: [string],
}

record ZigLoc {
    file: string,
    line: integer,
    column: integer,
}

record ZigSimpleComptimeReason {
    message: string,
}

record ZigZonGen {
    options: string,
}

record ZigDirectories {
    global_cache_dir: string,
    local_cache_dir: string,
    zig_lib_dir: string,
    zig_exe_dir: string,
}

record ZigFormatId {
    id: integer,
    flags: integer,
}

function zigmisc_arch_os_abi(arch: string, os: string, abi: string) -> ZigArchOsAbi {
    return ZigArchOsAbi(arch: arch, os: os, abi: abi)
}

function zigmisc_linux_triple(arch: string, abi: string) -> string {
    return zigtarget.linux_triple(arch, abi)
}
function zigmisc_linux_triple_simple(arch: string, abi: string) -> string {
    return arch + "-linux-" + abi
}
function zigmisc_hurd_tuple(arch: string, abi: string) -> string {
    return zigtarget.hurd_triple(arch, abi)
}
function zigmisc_hurd_tuple_simple(arch: string, abi: string) -> string {
    return arch + "-hurd-" + abi
}
function zigmisc_musl_runtime_triple(arch: string) -> string {
    return zig_musl_arch(arch) + "-linux-musl"
}
function zigmisc_glibc_runtime_triple(arch: string, version: string) -> string {
    return zig_glibc_arch(arch) + "-linux-gnu." + version
}

function zig_musl_arch(arch: string) -> string {
    if arch == "x86" then { return "i386" }
    if arch == "x86_64" then { return "x86_64" }
    if arch == "arm" or arch == "thumb" or arch == "armeb" or arch == "thumbeb" then { return "arm" }
    if arch == "aarch64" or arch == "aarch64_be" then { return "aarch64" }
    if arch == "riscv32" or arch == "riscv64" then { return arch }
    if arch == "powerpc" or arch == "powerpcle" then { return "powerpc" }
    if arch == "powerpc64" or arch == "powerpc64le" then { return arch }
    if arch == "s390x" then { return "s390x" }
    if arch == "mips" or arch == "mipsel" or arch == "mips64" or arch == "mips64el" then { return arch }
    return arch
}

function zig_glibc_arch(arch: string) -> string {
    if arch == "x86" then { return "i686" }
    if arch == "arm" or arch == "thumb" then { return "arm" }
    if arch == "aarch64" then { return "aarch64" }
    return zig_musl_arch(arch)
}

function zigmisc_musl_arch_name(arch: string) -> string { return zig_musl_arch(arch) }
function zigmisc_musl_arch_name_headers(arch: string) -> string { return zig_musl_arch(arch) }
function zigmisc_musl_abi_name_headers(abi: string) -> string { return abi }
function zigmisc_glibc_arch_name_headers(arch: string) -> string { return zig_glibc_arch(arch) }
function zigmisc_glibc_abi_name_headers(abi: string) -> string { return abi }
function zigmisc_freebsd_arch_name_headers(arch: string) -> string { return zig_musl_arch(arch) }
function zigmisc_netbsd_arch_name_headers(arch: string) -> string { return arch }
function zigmisc_netbsd_abi_name_headers(abi: string) -> string { return abi }
function zigmisc_openbsd_arch_name_headers(arch: string) -> string { return arch }
function zigmisc_os_arch_name(arch: string, os: string) -> string {
    if os == "windows" then {
        if arch == "x86_64" then { return "x64" }
        if arch == "x86" then { return "x86" }
        if arch == "aarch64" then { return "arm64" }
    }
    if os == "macos" and arch == "aarch64" then { return "arm64" }
    return arch
}

function zigmisc_available_libcs() -> [string] {
    return ["glibc", "musl", "mingw", "msvcrt", "wasi", "freebsd", "netbsd", "openbsd", "darwin"]
}
function zigmisc_can_build_libc(os: string, arch: string, abi: string) -> boolean {
    if os == "linux" or os == "freebsd" or os == "netbsd" or os == "openbsd" or os == "windows" or os == "wasi" or os == "macos" then { return true }
    return false
}
function zigmisc_is_libc_lib_name(name: string) -> boolean {
    if name == "c" or name == "m" or name == "dl" or name == "pthread" or name == "rt" or name == "util" or name == "resolv" then { return true }
    return false
}
function zigmisc_is_libcxx_lib_name(name: string) -> boolean {
    return name == "c++" or name == "stdc++" or strings.starts_with(name, "c++")
}
function zigmisc_compiler_rt_float_abi(abi: string) -> string {
    return zigtarget.abi_float(abi)
}
function zigmisc_int_alignment(bits: integer) -> integer {
    if bits <= 8 then { return 1 }
    if bits <= 16 then { return 2 }
    if bits <= 32 then { return 4 }
    return 8
}
function zigmisc_int_byte_size(bits: integer) -> integer {
    return (bits + 7) / 8
}

function zigmisc_build_id_hex_to_slice(text: string) -> Result<Bytes, Error> {
    return zigsrc.build_id_init_hex_string(text)
}

function zigmisc_hash_src(text: string) -> Bytes {
    return crypto.sha256(bytes.from_string(text))
}
function zigmisc_hash_name(text: string) -> Bytes {
    return crypto.sha256(bytes.from_string(text))
}
function zigmisc_src_hash_eql(a: Bytes, b: Bytes) -> boolean {
    return crypto.constant_time_equal(a, b)
}

function zigmisc_serialize_cpu(arch: string, features: [string]) -> string {
    let mutable out = new_string_builder()
    out.append_string(arch)
    let mutable i = 0
    while i < features.length() {
        let feature = features[i]
        if feature.length() > 0 and (feature[0] as integer) == 45 then {
            out.append_string(feature)
        } else {
            out.append_string("+" + feature)
        }
        i = i + 1
    }
    return out.to_string()
}
function zigmisc_serialize_cpu_alloc(arch: string, features: [string]) -> string {
    return zigmisc_serialize_cpu(arch, features)
}

function zigmisc_parse_target_query(triple: string) -> ZigTargetQuery {
    return zigtarget.query_parse(triple)
}
function zigmisc_resolve_target_query(triple: string) -> string {
    return zigtarget.query_zig_triple(zigtarget.query_parse(triple))
}

function zigmisc_primitives() -> [string] {
    return zigsrc.primitives_names()
}

function zigmisc_bin_name_alloc(os: string, name: string) -> string {
    if os == "windows" then {
        if strings.ends_with(name, ".exe") then { return name }
        return name + ".exe"
    }
    return name
}

function zigmisc_build_zig_basename() -> string { return "build.zig" }
function zigmisc_default_local_zig_cache_basename() -> string { return "zig-cache" }

function zigmisc_resolve_path(base: string, sub_path: string) -> string {
    if path.is_absolute(sub_path) then { return path.clean(sub_path) }
    if base == "" then { return path.clean(sub_path) }
    return path.clean(path.join([base, sub_path]))
}

function zigmisc_resolve_global_cache_dir(env_value: string) -> Result<string, Error> {
    if env_value.length() > 0 then { return Result.ok(value: path.clean(env_value)) }
    return filesystem.absolute_path("zig-cache")
}

function zigmisc_resolve_suitable_local_cache_dir(project_dir: string) -> Result<string, Error> {
    return filesystem.absolute_path(path.join([project_dir, "zig-cache"]))
}

function zigmisc_find_zig_lib_dir(exe_dir: string) -> Result<string, Error> {
    return Result.ok(value: path.join([exe_dir, "lib"]))
}
function zigmisc_find_zig_lib_dir_from_self_exe(exe_dir: string) -> Result<string, Error> {
    return zigmisc_find_zig_lib_dir(exe_dir)
}

function zigmisc_read_source_file_to_end_alloc(file_path: string) -> Result<string, Error> {
    return filesystem.read_text(file_path)
}

function zigmisc_max_src_size() -> integer { return 2147483647 }

function zigmisc_lbrace() -> string {
    let mutable b = new_string_builder()
    b.append_char(123 as character)
    return b.to_string()
}
function zigmisc_rbrace() -> string {
    let mutable b = new_string_builder()
    b.append_char(125 as character)
    return b.to_string()
}

function zigmisc_fmt_id(id: integer) -> string {
    let mutable out = new_string_builder()
    out.append_string("fmt" + zigmisc_lbrace())
    out.append_string(format.integer(id))
    out.append_string(zigmisc_rbrace())
    return out.to_string()
}
function zigmisc_fmt_id_flags(flags: integer) -> string {
    return format.integer(flags, 16)
}
function zigmisc_fmt_id_p(id: integer) -> string {
    let mutable out = new_string_builder()
    out.append_string(zigmisc_lbrace())
    out.append_string(format.integer(id))
    out.append_string(zigmisc_rbrace())
    return out.to_string()
}
function zigmisc_fmt_id_pu(id: integer) -> string {
    let mutable out = new_string_builder()
    out.append_string(zigmisc_lbrace())
    out.append_string(format.integer(id))
    out.append_string(":u" + zigmisc_rbrace())
    return out.to_string()
}
function zigmisc_fmt_string(id: integer, args: string) -> string {
    return zigmisc_fmt_id(id) + "(" + args + ")"
}

function zigmisc_loc_eql(a: ZigLoc, b: ZigLoc) -> boolean {
    return a.file == b.file and a.line == b.line and a.column == b.column
}
function zigmisc_simple_comptime_reason(message: string) -> ZigSimpleComptimeReason {
    return ZigSimpleComptimeReason(message: message)
}
function zigmisc_simple_comptime_reason_message(reason: ZigSimpleComptimeReason) -> string {
    return reason.message
}

function zigmisc_clang_match_eql(a: string, b: string) -> boolean { return a == b }
function zigmisc_clang_match_starts_with(a: string, b: string) -> boolean { return strings.starts_with(a, b) }

function zigmisc_zon_gen_parse_str_lit(text: string) -> Result<string, Error> {
    let parsed = ziglit.parse_write(text)
    if parsed.success then { return Result.ok(value: parsed.value) }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: parsed.error.message))
}
function zigmisc_zon_gen_str_lit_size_hint(text: string) -> integer {
    return text.length() + 2
}

function zigmisc_directories_init(global_cache: string, local_cache: string, lib_dir: string, exe_dir: string) -> ZigDirectories {
    return ZigDirectories(global_cache_dir: global_cache, local_cache_dir: local_cache, zig_lib_dir: lib_dir, zig_exe_dir: exe_dir)
}
function zigmisc_directories_without_local_cache(dirs: ZigDirectories) -> ZigDirectories {
    return ZigDirectories(global_cache_dir: dirs.global_cache_dir, local_cache_dir: "", zig_lib_dir: dirs.zig_lib_dir, zig_exe_dir: dirs.zig_exe_dir)
}
function zigmisc_directories_open_unresolved(dirs: ZigDirectories) -> ZigDirectories { return dirs }
function zigmisc_directories_deinit(mutable dirs: ZigDirectories) {
    dirs.global_cache_dir = ""
    dirs.local_cache_dir = ""
    dirs.zig_lib_dir = ""
    dirs.zig_exe_dir = ""
}

function zigmisc_native_paths_init() -> ZigNativePaths {
    return ZigNativePaths(include_dirs: [], lib_dirs: [], framework_dirs: [], rpaths: [], warnings: [])
}
function zigmisc_native_paths_add_include_dir(mutable paths: ZigNativePaths, value: string) {
    paths.include_dirs.push(value)
}
function zigmisc_native_paths_add_include_dir_fmt(mutable paths: ZigNativePaths, value: string) {
    paths.include_dirs.push(value)
}
function zigmisc_native_paths_add_lib_dir(mutable paths: ZigNativePaths, value: string) {
    paths.lib_dirs.push(value)
}
function zigmisc_native_paths_add_lib_dir_fmt(mutable paths: ZigNativePaths, value: string) {
    paths.lib_dirs.push(value)
}
function zigmisc_native_paths_add_framework_dir(mutable paths: ZigNativePaths, value: string) {
    paths.framework_dirs.push(value)
}
function zigmisc_native_paths_add_framework_dir_fmt(mutable paths: ZigNativePaths, value: string) {
    paths.framework_dirs.push(value)
}
function zigmisc_native_paths_add_r_path(mutable paths: ZigNativePaths, value: string) {
    paths.rpaths.push(value)
}
function zigmisc_native_paths_add_warning(mutable paths: ZigNativePaths, value: string) {
    paths.warnings.push(value)
}
function zigmisc_native_paths_add_warning_fmt(mutable paths: ZigNativePaths, value: string) {
    paths.warnings.push(value)
}
function zigmisc_native_paths_detect() -> ZigNativePaths {
    return zigmisc_native_paths_init()
}

function zigmisc_detect_native_cpu(arch: string) -> string {
    return zigtarget.cpu_baseline(arch)
}
function zigmisc_detect_native_cpu_features(arch: string) -> [string] {
    return zigtarget.features_x86()
}

function zigmisc_server_read_u8(data: Bytes, offset: integer) -> integer {
    let v = bytes.get(data, offset)
    when v is {
        Option.some(value: b) => { return b }
        Option.none => { return 0 }
    }
}
function zigmisc_server_read_u32(data: Bytes, offset: integer) -> integer {
    return zigmisc_server_read_u8(data, offset) + zigmisc_server_read_u8(data, offset + 1) * 256 +
        zigmisc_server_read_u8(data, offset + 2) * 65536 + zigmisc_server_read_u8(data, offset + 3) * 16777216
}
function zigmisc_server_read_u64(data: Bytes, offset: integer) -> integer {
    let low = zigmisc_server_read_u32(data, offset)
    let high = zigmisc_server_read_u32(data, offset + 4)
    return low + high * 4294967296
}
function zigmisc_server_build_system_version() -> integer { return 1 }
function zigmisc_server_receive_body_u8(data: Bytes, offset: integer) -> Result<integer, Error> {
    if offset >= bytes.length(data) then { return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "server body truncated")) }
    return Result.ok(value: zigmisc_server_read_u8(data, offset))
}
function zigmisc_server_receive_body_u32(data: Bytes, offset: integer) -> Result<integer, Error> {
    if offset + 4 > bytes.length(data) then { return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "server body truncated")) }
    return Result.ok(value: zigmisc_server_read_u32(data, offset))
}
function zigmisc_server_receive_body_u64(data: Bytes, offset: integer) -> Result<integer, Error> {
    if offset + 8 > bytes.length(data) then { return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "server body truncated")) }
    return Result.ok(value: zigmisc_server_read_u64(data, offset))
}
