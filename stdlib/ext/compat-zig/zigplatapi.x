// X standard library compatibility layer: Zig platform helpers (module zigplatapi)
//
// Genuine operating-system helpers used by the Zig declarations surface:
// POSIX file-mode tests, wait-status decoding, signal-set bitmasks, Linux
// capability/IP-TOS math, eBPF instruction encoding, and thin wrappers over
// X's existing OS/thread/time/filesystem capabilities.

module zigplatapi

import os
import osx
import thread
import errors
import strings
import hex
import bytes
import zigostypes

// ---------------------------------------------------------------------------
// POSIX file mode predicates (S_IFMT family)
// ---------------------------------------------------------------------------

function zigplatapi_mode_type(mode: integer) -> integer {
    return mode & 61440
}

function zigplatapi_s_isblk(mode: integer) -> boolean { return zigplatapi_mode_type(mode) == 24576 }
function zigplatapi_s_ischr(mode: integer) -> boolean { return zigplatapi_mode_type(mode) == 8192 }
function zigplatapi_s_isdir(mode: integer) -> boolean { return zigplatapi_mode_type(mode) == 16384 }
function zigplatapi_s_isfifo(mode: integer) -> boolean { return zigplatapi_mode_type(mode) == 4096 }
function zigplatapi_s_islnk(mode: integer) -> boolean { return zigplatapi_mode_type(mode) == 40960 }
function zigplatapi_s_isreg(mode: integer) -> boolean { return zigplatapi_mode_type(mode) == 32768 }
function zigplatapi_s_issock(mode: integer) -> boolean { return zigplatapi_mode_type(mode) == 49152 }

// ---------------------------------------------------------------------------
// POSIX wait status decoding (WIF* / WEXITSTATUS / WTERMSIG family)
// ---------------------------------------------------------------------------

function zigplatapi_w_ifexited(status: integer) -> boolean { return (status & 127) == 0 }
function zigplatapi_w_exitstatus(status: integer) -> integer { return (status >> 8) & 255 }
function zigplatapi_w_ifsignaled(status: integer) -> boolean {
    let low = status & 127
    return low != 0 and low != 127
}
function zigplatapi_w_termsig(status: integer) -> integer { return status & 127 }
function zigplatapi_w_ifstopped(status: integer) -> boolean { return (status & 255) == 127 }
function zigplatapi_w_stopsig(status: integer) -> integer { return (status >> 8) & 255 }
function zigplatapi_w_ifcontinued(status: integer) -> boolean { return status == 65535 }

// ---------------------------------------------------------------------------
// Linux capability masks and IP TOS fields
// ---------------------------------------------------------------------------

function zigplatapi_cap_to_index(cap: integer) -> integer {
    if cap <= 0 then { return 0 }
    return (cap - 1) / 64
}

function zigplatapi_cap_to_mask(cap: integer) -> integer {
    if cap <= 0 then { return 0 }
    let bit = (cap - 1) % 64
    return 1 << bit
}

function zigplatapi_cap_valid(cap: integer) -> boolean {
    return cap >= 1 and cap <= 64
}

function zigplatapi_iptos_tos(value: integer) -> integer {
    return value & 255
}

function zigplatapi_iptos_prec(value: integer) -> integer {
    return (value >> 5) & 7
}

// ---------------------------------------------------------------------------
// Signal-set bitmask helpers (signals 1..64; bit 0 is signal 1)
// ---------------------------------------------------------------------------

function zigplatapi_sigemptyset() -> integer { return 0 }
function zigplatapi_sigfillset() -> integer { return -1 }

function zigplatapi_sigaddset(set: integer, sig: integer) -> integer {
    if sig < 1 or sig > 64 then { return set }
    return set | (1 << (sig - 1))
}

function zigplatapi_sigdelset(set: integer, sig: integer) -> integer {
    if sig < 1 or sig > 64 then { return set }
    return set & ~(1 << (sig - 1))
}

function zigplatapi_sigismember(set: integer, sig: integer) -> boolean {
    if sig < 1 or sig > 64 then { return false }
    return (set & (1 << (sig - 1))) != 0
}

// ---------------------------------------------------------------------------
// Linux eBPF instruction encoding.  The returned integer packs the 8-byte
// Linux bpf_insn layout: code(8) | regs(8) | off(16) | imm(32).
// ---------------------------------------------------------------------------

function zigplatapi_bpf_pack(code: integer, dst: integer, src: integer, off: integer, imm: integer) -> integer {
    let regs = (dst & 15) | ((src & 15) << 4)
    let uoff = off & 65535
    let uimm = imm & 4294967295
    return (code & 255) | (regs << 8) | (uoff << 16) | (uimm << 32)
}

function zigplatapi_bpf_code(code: integer, dst: integer, src: integer) -> integer {
    return zigplatapi_bpf_pack(code, dst, src, 0, 0)
}

function zigplatapi_bpf_add(dst: integer, src: integer) -> integer { return zigplatapi_bpf_alu(0, dst, src) }
function zigplatapi_bpf_sub(dst: integer, src: integer) -> integer { return zigplatapi_bpf_alu(16, dst, src) }
function zigplatapi_bpf_mul(dst: integer, src: integer) -> integer { return zigplatapi_bpf_alu(32, dst, src) }
function zigplatapi_bpf_div(dst: integer, src: integer) -> integer { return zigplatapi_bpf_alu(48, dst, src) }
function zigplatapi_bpf_alu_or(dst: integer, src: integer) -> integer { return zigplatapi_bpf_alu(64, dst, src) }
function zigplatapi_bpf_alu_and(dst: integer, src: integer) -> integer { return zigplatapi_bpf_alu(80, dst, src) }
function zigplatapi_bpf_lsh(dst: integer, src: integer) -> integer { return zigplatapi_bpf_alu(96, dst, src) }
function zigplatapi_bpf_rsh(dst: integer, src: integer) -> integer { return zigplatapi_bpf_alu(112, dst, src) }
function zigplatapi_bpf_neg(dst: integer) -> integer { return zigplatapi_bpf_pack(135, dst, 0, 0, 0) }
function zigplatapi_bpf_mod(dst: integer, src: integer) -> integer { return zigplatapi_bpf_alu(144, dst, src) }
function zigplatapi_bpf_xor(dst: integer, src: integer) -> integer { return zigplatapi_bpf_alu(160, dst, src) }
function zigplatapi_bpf_mov(dst: integer, src: integer) -> integer { return zigplatapi_bpf_alu(176, dst, src) }
function zigplatapi_bpf_arsh(dst: integer, src: integer) -> integer { return zigplatapi_bpf_alu(192, dst, src) }
function zigplatapi_bpf_be(dst: integer) -> integer { return zigplatapi_bpf_pack(216, dst, 0, 0, 0) }
function zigplatapi_bpf_le(dst: integer) -> integer { return zigplatapi_bpf_pack(212, dst, 0, 0, 0) }
function zigplatapi_bpf_alu(op: integer, dst: integer, src: integer) -> integer {
    return zigplatapi_bpf_pack(7 | (op & 240), dst, src, 0, 0)
}

function zigplatapi_bpf_exit() -> integer { return zigplatapi_bpf_pack(149, 0, 0, 0, 0) }

function zigplatapi_bpf_jmp(op: integer, dst: integer, src: integer, off: integer = 0, imm: integer = 0) -> integer {
    return zigplatapi_bpf_pack(5 | (op & 240), dst, src, off, imm)
}

function zigplatapi_bpf_ja(off: integer) -> integer { return zigplatapi_bpf_pack(5, 0, 0, off, 0) }
function zigplatapi_bpf_call(imm: integer) -> integer { return zigplatapi_bpf_pack(133, 0, 0, 0, imm) }
function zigplatapi_bpf_jeq(dst: integer, src: integer = 0, off: integer = 0, imm: integer = 0) -> integer { return zigplatapi_bpf_jmp(16, dst, src, off, imm) }
function zigplatapi_bpf_jgt(dst: integer, src: integer = 0, off: integer = 0, imm: integer = 0) -> integer { return zigplatapi_bpf_jmp(32, dst, src, off, imm) }
function zigplatapi_bpf_jge(dst: integer, src: integer = 0, off: integer = 0, imm: integer = 0) -> integer { return zigplatapi_bpf_jmp(48, dst, src, off, imm) }
function zigplatapi_bpf_jset(dst: integer, src: integer = 0, off: integer = 0, imm: integer = 0) -> integer { return zigplatapi_bpf_jmp(64, dst, src, off, imm) }
function zigplatapi_bpf_jne(dst: integer, src: integer = 0, off: integer = 0, imm: integer = 0) -> integer { return zigplatapi_bpf_jmp(80, dst, src, off, imm) }
function zigplatapi_bpf_jsgt(dst: integer, src: integer = 0, off: integer = 0, imm: integer = 0) -> integer { return zigplatapi_bpf_jmp(96, dst, src, off, imm) }
function zigplatapi_bpf_jsge(dst: integer, src: integer = 0, off: integer = 0, imm: integer = 0) -> integer { return zigplatapi_bpf_jmp(112, dst, src, off, imm) }
function zigplatapi_bpf_jlt(dst: integer, src: integer = 0, off: integer = 0, imm: integer = 0) -> integer { return zigplatapi_bpf_jmp(160, dst, src, off, imm) }
function zigplatapi_bpf_jle(dst: integer, src: integer = 0, off: integer = 0, imm: integer = 0) -> integer { return zigplatapi_bpf_jmp(176, dst, src, off, imm) }
function zigplatapi_bpf_jslt(dst: integer, src: integer = 0, off: integer = 0, imm: integer = 0) -> integer { return zigplatapi_bpf_jmp(192, dst, src, off, imm) }
function zigplatapi_bpf_jsle(dst: integer, src: integer = 0, off: integer = 0, imm: integer = 0) -> integer { return zigplatapi_bpf_jmp(208, dst, src, off, imm) }

function zigplatapi_bpf_ld_abs(imm: integer) -> integer { return zigplatapi_bpf_pack(32, 0, 0, 0, imm) }
function zigplatapi_bpf_ld_ind(imm: integer) -> integer { return zigplatapi_bpf_pack(64, 0, 0, 0, imm) }
function zigplatapi_bpf_ld_dw1(dst: integer, imm: integer) -> integer { return zigplatapi_bpf_pack(24, dst, 0, 0, imm) }
function zigplatapi_bpf_ld_dw2(imm: integer) -> integer { return zigplatapi_bpf_pack(0, 0, 0, 0, imm) }
function zigplatapi_bpf_ld_map_fd1(dst: integer, imm: integer) -> integer { return zigplatapi_bpf_pack(24, dst, 1, 0, imm) }
function zigplatapi_bpf_ld_map_fd2(src: integer, imm: integer) -> integer { return zigplatapi_bpf_pack(24, 0, src, 0, imm) }
function zigplatapi_bpf_ldx(dst: integer, src: integer, off: integer = 0) -> integer { return zigplatapi_bpf_pack(97, dst, src, off, 0) }
function zigplatapi_bpf_st(dst: integer, off: integer = 0, imm: integer = 0) -> integer { return zigplatapi_bpf_pack(98, dst, 0, off, imm) }
function zigplatapi_bpf_stx(dst: integer, src: integer, off: integer = 0) -> integer { return zigplatapi_bpf_pack(99, dst, src, off, 0) }
function zigplatapi_bpf_xadd(dst: integer, src: integer, off: integer = 0) -> integer { return zigplatapi_bpf_pack(195, dst, src, off, 0) }

// ---------------------------------------------------------------------------
// Thin wrappers over X runtime/platform capabilities
// ---------------------------------------------------------------------------

function zigplatapi_cpu_count() -> integer {
    return os_available_parallelism()
}

function zigplatapi_getpid() -> integer {
    return os_process_id()
}

function zigplatapi_getppid() -> integer {
    return osx_parent_process_id()
}

function zigplatapi_gettid() -> integer {
    return thread_current_id()
}

function zigplatapi_getcwd() -> Result<string, Error> {
    return os_current_directory()
}

function zigplatapi_chdir(path: string) -> Result<unit, Error> {
    return os_change_directory(path)
}

function zigplatapi_gethostname() -> Result<string, Error> {
    return osx_hostname()
}

function zigplatapi_getenv(name: string) -> Option<string> {
    return os_environment(name)
}

function zigplatapi_setenv(name: string, value: string) -> Result<unit, Error> {
    return os_set_environment(name, value)
}

function zigplatapi_unsetenv(name: string) -> Result<unit, Error> {
    return os_remove_environment(name)
}

function zigplatapi_clock_monotonic_ns() -> integer {
    return _runtime_time_monotonic_ns()
}

function zigplatapi_clock_realtime_ns() -> integer {
    return _runtime_time_wall_ns()
}

function zigplatapi_getrandom(count: integer) -> Result<Bytes, Error> {
    if count < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "zigplatapi.getrandom: negative length"))
    }
    let (status, payload) = _runtime_crypto_random_bytes(count)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function zigplatapi_to_posix_path(path: string) -> string {
    return strings_replace(path, "\\", "/")
}

// ---------------------------------------------------------------------------
// Pure text helpers used by Windows/OS declaration wrappers
// ---------------------------------------------------------------------------

function zigplatapi_eql_ignore_case(a: string, b: string) -> boolean {
    return strings_equal_ignore_ascii_case(a, b)
}

function zigplatapi_to_upper_ascii(text: string) -> string {
    return strings_to_ascii_upper(text)
}

function zigplatapi_to_lower_ascii(text: string) -> string {
    return strings_to_ascii_lower(text)
}

function zigplatapi_remove_dot_dirs(path: string) -> string {
    let parts = strings_split(path, "/")
    let mutable out: [string] = []
    for part in parts {
        if strings_is_empty(part) or part == "." then { continue }
        if part == ".." then {
            if out.length() > 0 then { let _ = out.pop() }
            continue
        }
        out.push(part)
    }
    let joined = strings_join(out, "/")
    if strings_starts_with(path, "/") then { return "/" + joined }
    return joined
}

function zigplatapi_guid_format(payload: Bytes) -> string {
    if bytes.length(payload) != 16 then { return "" }
    let hexed = hex_encode(payload)
    let text = strings_to_ascii_lower(hexed)
    return text[from 0 until 8] + "-" + text[from 8 until 12] + "-" + text[from 12 until 16] + "-" + text[from 16 until 20] + "-" + text[from 20 until 32]
}

function zigplatapi_guid_parse(text: string) -> Result<Bytes, Error> {
    let trimmed = strings_trim_set(text, "{{" + "}}")
    let cleaned = strings_replace(trimmed, "-", "")
    if strings_length(cleaned) != 32 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "zigplatapi.guid_parse: invalid GUID length"))
    }
    let decoded = hex_decode(cleaned)
    return decoded
}

function zigplatapi_timespec_to_ns(sec: integer, nsec: integer) -> integer {
    return sec * 1000000000 + nsec
}

function zigplatapi_timespec_from_ns(ns: integer) -> (integer, integer) {
    let sec = ns / 1000000000
    let rem = ns % 1000000000
    if rem < 0 then { return (sec - 1, rem + 1000000000) }
    return (sec, rem)
}

function zigplatapi_align_to_bytes(alignment: integer) -> integer {
    if alignment <= 0 then { return 1 }
    return 1 << alignment
}

function zigplatapi_align_from_bytes(byte_count: integer) -> integer {
    if byte_count <= 1 then { return 0 }
    let mutable n = byte_count
    let mutable bits = 0
    while n > 1 and (n % 2) == 0 {
        n = n / 2
        bits = bits + 1
    }
    return bits
}

function zigplatapi_getuid() -> integer { return osx_user_id() }
function zigplatapi_geteuid() -> integer { return osx_effective_user_id() }
function zigplatapi_getgid() -> integer { return osx_group_id() }
function zigplatapi_getegid() -> integer { return osx_effective_group_id() }
function zigplatapi_getgroups() -> [integer] { return osx_groups() }

function zigplatapi_sched_yield() {
    thread_yield()
}

function zigplatapi_nanosleep(ns: integer) -> Result<unit, Error> {
    if ns < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "zigplatapi.nanosleep: negative duration"))
    }
    _runtime_time_sleep_ns(ns)
    return Result.ok(value: ())
}

function zigplatapi_ioctl_io(kind: integer, nr: integer) -> integer {
    return ((kind & 255) << 8) | (nr & 255)
}

function zigplatapi_ioctl_iow(kind: integer, nr: integer, size: integer) -> integer {
    return (1 << 30) | (zigplatapi_ioctl_io(kind, nr)) | ((size & 16383) << 16)
}

function zigplatapi_ioctl_ior(kind: integer, nr: integer, size: integer) -> integer {
    return (2 << 30) | (zigplatapi_ioctl_io(kind, nr)) | ((size & 16383) << 16)
}

function zigplatapi_ioctl_iowr(kind: integer, nr: integer, size: integer) -> integer {
    return (3 << 30) | (zigplatapi_ioctl_io(kind, nr)) | ((size & 16383) << 16)
}

function zigplatapi_raise(sig: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_signal_raise(sig)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function zigplatapi_stat_atime(stat: ZigOsStat) -> integer { return stat.atime }
function zigplatapi_stat_mtime(stat: ZigOsStat) -> integer { return stat.mtime }
function zigplatapi_stat_ctime(stat: ZigOsStat) -> integer { return stat.ctime }
function zigplatapi_dirent_reclen(entry: ZigOsDirent) -> integer { return entry.reclen }

function zigplatapi_macho_section_is_zerofill(flags: integer) -> boolean {
    let t = flags & 255
    return t == 1 or t == 12 or t == 18
}
function zigplatapi_macho_section_is_code(flags: integer) -> boolean {
    let attr = flags & 4294967040
    return (attr & 2147483648) != 0 or (attr & 1024) != 0
}
function zigplatapi_macho_section_is_debug(flags: integer) -> boolean { return ((flags & 4294967040) & 33554432) != 0 }
function zigplatapi_macho_section_is_symbol_stubs(flags: integer) -> boolean { return (flags & 255) == 8 }
function zigplatapi_macho_section_is_dont_dead_strip(flags: integer) -> boolean { return ((flags & 4294967040) & 268435456) != 0 }
function zigplatapi_macho_section_is_dont_dead_strip_if_refs_live(flags: integer) -> boolean { return ((flags & 4294967040) & 134217728) != 0 }
function zigplatapi_macho_type(flags: integer) -> integer { return flags & 255 }
function zigplatapi_macho_attrs(flags: integer) -> integer { return flags & 4294967040 }

function zigplatapi_coff_align_to_bytes(align_code: integer) -> integer {
    if align_code <= 0 then { return 0 }
    return 1 << (align_code - 1)
}

function zigplatapi_coff_align_from_bytes(n: integer) -> integer {
    if n <= 1 then { return 1 }
    let mutable value = n
    let mutable bits = 0
    while (value % 2) == 0 {
        value = value / 2
        bits = bits + 1
    }
    return bits + 1
}

function zigplatapi_coff_align_alignment(align_code: integer) -> integer {
    return zigplatapi_coff_align_to_bytes(align_code)
}

function zigplatapi_ar_is_strtab(name: string) -> boolean {
    return name == "//" or name == "/ "
}

function zigplatapi_ar_is_symdef(name: string) -> boolean {
    return name == "/" or name == "__.SYMDEF" or name == "__.SYMDEF SORTED" or name == "__.SYMDEF_64" or name == "__.SYMDEF_64 SORTED"
}

function zigplatapi_ar_is_symdef_sorted(name: string) -> boolean {
    return name == "__.SYMDEF SORTED" or name == "__.SYMDEF_64 SORTED"
}

function zigplatapi_ar_is_symtab(name: string) -> boolean {
    return name == "/" or name == "__.SYMDEF"
}

function zigplatapi_ar_is_symtab64(name: string) -> boolean {
    return name == "__.SYMDEF_64" or name == "__.SYMDEF_64 SORTED"
}

function zigplatapi_coff_is_code(characteristics: integer) -> boolean {
    let count_code = (characteristics & 32) != 0
    let execute = (characteristics & 536870912) != 0
    return count_code or execute
}

function zigplatapi_coff_is_comdat(characteristics: integer) -> boolean {
    return (characteristics & 4096) != 0
}

function zigplatapi_coff_size_line_number() -> integer { return 6 }
function zigplatapi_coff_size_relocation() -> integer { return 10 }
function zigplatapi_coff_size_symbol() -> integer { return 18 }
function zigplatapi_coff_size_weak_external() -> integer { return 8 }

function zigplatapi_macho_segment_is_writeable(initprot: integer) -> boolean {
    return (initprot & 2) != 0
}

function zigplatapi_macho_nlist_tentative(n_type: integer) -> boolean {
    let kind = n_type & 14
    return (n_type & 224) == 0 and kind == 0 and (n_type & 1) == 0
}

function zigplatapi_from_sys_time(filetime: integer) -> integer {
    let unix_100ns = filetime - 116444736000000000
    return unix_100ns * 100
}

function zigplatapi_to_sys_time(unix_ns: integer) -> integer {
    return unix_ns / 100 + 116444736000000000
}

function zigplatapi_get_current_process() -> integer {
    return -1
}

function zigplatapi_get_current_thread() -> integer {
    return -2
}

function zigplatapi_has_common_nt_prefix(path: string) -> boolean {
    return strings_starts_with(path, "\\??\\") or strings_starts_with(path, "\\Device\\") or strings_starts_with(path, "\\SystemRoot\\")
}

function zigplatapi_nt_to_win32_namespace(path: string) -> string {
    if strings_starts_with(path, "\\??\\UNC\\") then {
        let rest = path[from 8 until path.length()]
        return "\\\\" + rest
    }
    if strings_starts_with(path, "\\??\\") then {
        return path[from 4 until path.length()]
    }
    return path
}

function zigplatapi_clock_gettime_ns(clock_id: integer) -> integer {
    if clock_id == 1 or clock_id == 4 or clock_id == 6 or clock_id == 7 then {
        return _runtime_time_monotonic_ns()
    }
    return _runtime_time_wall_ns()
}

function zigplatapi_clock_getres_ns() -> integer {
    return 1
}

function zigplatapi_sigrtmin() -> integer {
    return 32
}

function zigplatapi_sigrtmax() -> integer {
    return 64
}

function zigplatapi_sched_priority_max(policy: integer) -> integer {
    if policy == 1 or policy == 2 then { return 99 }
    return 0
}

function zigplatapi_sched_priority_min(policy: integer) -> integer {
    if policy == 1 or policy == 2 then { return 1 }
    return 0
}

function zigplatapi_elf_class_elfn(class: integer) -> integer {
    if class == 1 then { return 32 }
    if class == 2 then { return 64 }
    return 0
}

function zigplatapi_elf_class_size(class: integer) -> integer {
    if class == 1 then { return 4 }
    if class == 2 then { return 8 }
    return 0
}

function zigplatapi_elf_data_endian(data: integer) -> string {
    if data == 1 then { return "little" }
    if data == 2 then { return "big" }
    return "unknown"
}

function zigplatapi_elf_hash(name: string) -> integer {
    let mutable h = 0
    let mutable i = 0
    while i < name.length() {
        let code = name[i] as integer
        h = ((h << 4) + code) & 4294967295
        let g = h & 4026531840
        h = ((h ^ (g >> 24)) & (~g)) & 4294967295
        i = i + 1
    }
    return h
}

function zigplatapi_elf_gnu_hash(name: string) -> integer {
    let mutable h = 5381
    let mutable i = 0
    while i < name.length() {
        h = (h * 33 + (name[i] as integer)) & 4294967295
        i = i + 1
    }
    return h
}

function zigplatapi_coff_strtab_required(name: string) -> boolean {
    return name.length() > 8
}

function zigplatapi_c_sig_idx(sig: integer) -> integer {
    return sig - 1
}

function zigplatapi_c_sig_word(sig: integer) -> integer {
    return (sig - 1) >> 5
}

function zigplatapi_c_sig_bit(sig: integer) -> integer {
    return 1 << ((sig - 1) & 31)
}

function zigplatapi_c_sig_valid(sig: integer) -> boolean {
    return sig > 0 and sig <= 128
}

function zigplatapi_c_is_door(mode: integer) -> boolean {
    return (mode & 61440) == 53248
}

function zigplatapi_c_is_port(mode: integer) -> boolean {
    // Solaris/illumos event port type (IFPORT = 0o160000).
    return zigplatapi_mode_type(mode) == 57344
}

function zigplatapi_c_is_wht(mode: integer) -> boolean {
    // BSD/macOS whiteout type (IFWHT = 0o160000); platform-exclusive with
    // IFPORT, sharing the same numeric type bits.
    return zigplatapi_c_is_port(mode)
}

function zigplatapi_c_is_index(mode: integer) -> boolean {
    return (mode & 536870912) == 536870912
}

function zigplatapi_coff_set_alignment(characteristics: integer, alignment_code: integer) -> integer {
    let cleared = characteristics & (~15728640)
    return cleared | ((alignment_code & 15) << 20)
}
