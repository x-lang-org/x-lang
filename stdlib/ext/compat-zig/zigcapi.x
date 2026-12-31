// X standard library compatibility layer: Zig std.c helpers (module zigcapi)
//
// Error conversion, libc version probing and WASI-to-Stat conversion helpers
// used by the std.c declaration surface.

module zigcapi

import cerrno
import errors
import os
import winffi

record ZigCStat {
    dev: integer,
    ino: integer,
    mode: integer,
    nlink: integer,
    size: integer,
    atim: integer,
    mtim: integer,
    ctim: integer,
    birthtim: integer,
    uid: integer,
    gid: integer,
    rdev: integer,
    blksize: integer,
    blocks: integer,
}

function zigcapi_errno(rc: integer) -> integer {
    if rc == -1 then { return cerrno.errno() }
    return 0
}

function zigcapi_version_check(major: integer, minor: integer) -> boolean {
    if os.is_windows() then { return false }
    if not os.is_linux() then { return false }
    let mutable lib = 0
    when winffi.load("libc.so.6") is {
        Result.ok(value: handle) => { lib = handle }
        Result.error(problem: _) => { return false }
    }
    let mutable version = ""
    when winffi.lookup(lib, "gnu_get_libc_version") is {
        Result.ok(value: address) => {
            let pointer = winffi.call0(address)
            if pointer != 0 then {
                version = winffi.mem_read_cstr(pointer)
            }
        }
        Result.error(problem: _) => { }
    }
    let _ = winffi.close(lib)
    if version.length() == 0 then { return false }
    let mutable index = 0
    let mutable value = 0
    let mutable digits = 0
    while index < version.length() and version[index] != '.' {
        let code = version[index] as integer
        if code < 48 or code > 57 then { return false }
        value = value * 10 + (code - 48)
        digits += 1
        index += 1
    }
    if digits == 0 or index >= version.length() then { return false }
    let actual_major = value
    index += 1
    value = 0
    digits = 0
    while index < version.length() {
        let code = version[index] as integer
        if code < 48 or code > 57 then { break }
        value = value * 10 + (code - 48)
        digits += 1
        index += 1
    }
    if digits == 0 then { return false }
    let actual_minor = value
    return actual_major > major or (actual_major == major and actual_minor >= minor)
}

function zigcapi_stat_from_filestat(dev: integer, ino: integer, filetype: integer, nlink: integer, size: integer, atim: integer, mtim: integer, ctim: integer) -> ZigCStat {
    let mutable mode = 0
    if filetype == 1 then { mode = 24576 }
    if filetype == 2 then { mode = 8192 }
    if filetype == 3 then { mode = 16384 }
    if filetype == 4 then { mode = 32768 }
    if filetype == 5 then { mode = 49152 }
    if filetype == 6 then { mode = 4096 }
    if filetype == 7 then { mode = 40960 }
    return ZigCStat(dev: dev, ino: ino, mode: mode, nlink: nlink, size: size, atim: atim, mtim: mtim, ctim: ctim, birthtim: 0, uid: 0, gid: 0, rdev: 0, blksize: 0, blocks: 0)
}

function zigcapi_stat_birthtime(st: ZigCStat) -> integer {
    if st.birthtim != 0 then { return st.birthtim }
    return st.ctim
}

function zigcapi_requires_libc() -> boolean {
    return os.is_windows() or os.is_macos()
}

function zigcapi_target_requires_libc() -> boolean {
    return zigcapi_requires_libc()
}
