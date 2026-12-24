// X standard library compatibility layer: Zig std.c helpers (module zigcapi)
//
// Error conversion, libc version probing and WASI-to-Stat conversion helpers
// used by the std.c declaration surface.

module zigcapi

import cerrno
import errors
import os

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
    return _runtime_c_version_check(major, minor)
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
