module std.os

import std.platform.c
import std.errors
import std.strings
import std.strconv
import std.io
import std.sort
import std.path.filepath

// Package os provides a platform-independent interface to operating system
// functionality.  The design is Unix-like and follows Go's os package: failing
// calls return an error value rather than an error code.
//
// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c
//         src/os/file.go, file_windows.go, stat.go, stat_windows.go,
//         types_windows.go, dir.go, dir_windows.go, path.go, error.go,
//         env.go, getwd.go, removeall_at.go, removeall_noat.go,
//         src/io/fs/fs.go, src/internal/filepathlite/path_windows.go,
//         rust std src/sys/args/windows.rs (parse_lp_cmd_line)
// API map:
//   File                     -> class os_File; methods name, read, read_at,
//                               write, write_at, write_string, seek,
//                               read_from, write_to, fd, chmod, sync, close
//   NewFile                  -> os.new_file (see deviations)
//   Stdin/Stdout/Stderr      -> os.stdin / os.stdout / os.stderr (functions)
//   File.Stat                -> deferred: the class has no path-free handle
//   File.Truncate            -> deferred: needs _chsize_s on the live FILE*
//   File.Chown               -> deferred: no ownership model on Windows
//   File deadlines           -> deferred: no poller
//   FileInfo (fs.FileInfo)   -> class os_FileInfo; name, size, mode,
//                               mod_time_sec, mod_time_nsec, is_dir,
//                               mode_string, mod_time
//   FileMode (fs.FileMode)   -> class os_FileMode (bits: integer); is_dir,
//                               is_regular, is_symlink, perm, string
//   fs.FileMode bits         -> os.ModeDir ... os.ModeIrregular, os.ModeType,
//                               os.ModePerm
//   DirEntry (fs.DirEntry)   -> class os_DirEntry; name, is_dir, info
//   PathError                -> class os_PathError (op, path, err)
//   LinkError                -> folded into errors_Error text (see below)
//   ErrInvalid/ErrPermission/ErrExist/ErrNotExist/ErrClosed
//                            -> os.ErrInvalid ... os.ErrClosed
//   O_RDONLY..O_TRUNC        -> os.O_RDONLY ... os.O_TRUNC
//   SEEK_SET/CUR/END         -> os.SEEK_SET / SEEK_CUR / SEEK_END
//   Getenv, LookupEnv        -> os.getenv, os.lookup_env (os_LookupResult)
//   Setenv, Unsetenv         -> os.setenv, os.unsetenv
//   Clearenv                 -> deferred: see below
//   Environ                  -> os.environ
//   Expand, ExpandEnv        -> deferred: needs func(string) string
//   Args                     -> os.args
//   Getpid                   -> os.getpid
//   Getppid                  -> deferred: _getppid does not link (DEFERRED.md)
//   Exit                     -> os.exit
//   Open, Create, OpenFile   -> os.open, os.create, os.open_file
//   ReadFile, WriteFile      -> os.read_file, os.write_file
//   Mkdir, MkdirAll          -> os.mkdir, os.mkdir_all
//   Remove, RemoveAll        -> os.remove, os.remove_all
//   Rename                   -> os.rename
//   Chmod                    -> os.chmod (Windows readonly attribute)
//   Chdir, Getwd             -> os.chdir, os.getwd (os_StringResult)
//   TempDir                  -> os.temp_dir
//   UserHomeDir              -> os.user_home_dir
//   UserCacheDir             -> os.user_cache_dir
//   UserConfigDir            -> os.user_config_dir
//   Stat, Lstat              -> os.stat, os.lstat
//   ReadDir                  -> os.read_dir (os_DirEntryListResult)
//   IsExist/IsNotExist/IsPermission
//                            -> os.is_exist / os.is_not_exist /
//                               os.is_permission
//   IsTimeout                -> deferred: no deadlines
//   SameFile                 -> deferred: needs volume serial + file index
//   Link                     -> deferred: no hard-link primitive in platform.c
//   Symlink                  -> deferred: creation exists in platform.c, but
//                               readback and Go's link semantics do not
//   Readlink                 -> deferred: no c.readlink
//   Truncate                 -> deferred: no c.truncate(path)
//   Hostname                 -> deferred: no c.hostname
//   Executable               -> deferred: no c.executable (module_file_name is
//                               private to os.args)
//   Pipe, Process, StartProcess, FindProcess, Wait, Signals
//                            -> deferred: no process handles or scheduling
//   Getuid/Geteuid/Getgroups/Getpagesize
//                            -> deferred: no POSIX identity on Windows
//
// Additions without a Go counterpart:
//   os.parse_command_line(s string) -> [string]
//       Pure port of Rust's parse_lp_cmd_line, exported so the Windows argv
//       rules are testable.  os.args() is
//       parse_command_line(c.command_line()).  An empty input returns []
//       where Rust returns [exe_name]; os.args() supplies the module path in
//       that case.
//   os.reader/os.writer/os.closer/os.seeker/os.reader_at/os.writer_at
//       Build std.io interface objects over an os_File (Go's File satisfies
//       the interfaces directly; X has no implicit conformance).
//
// Deviations:
//   * Go's FileInfo is an interface; os_FileInfo is the concrete class that
//     Stat and Lstat return inside os_StatResult.
//   * ModTime returns the os_ModTime pair (sec, nsec since the Unix epoch):
//     std.time has no Go-compatible Time value yet (it exports Instant only),
//     and os_FileInfo carries mod_time_sec / mod_time_nsec directly.
//   * Read/Write take (buf, off, n) like the rest of this standard library
//     instead of a subslice.
//   * O_SYNC (0x1000) is masked before the CRT open and is therefore a
//     no-op; _open has no synchronous-handle flag.  O_BINARY is always added,
//     so files are never newline-translated.
//   * Each File keeps the CRT descriptor next to the FILE* so fd() returns
//     the descriptor (_fileno is unavailable).  Go returns the Win32 HANDLE.
//   * A File remembers whether it was opened readable/writable: write on an
//     O_RDONLY handle and read on an O_WRONLY one fail with ErrPermission.
//     Go's Win32 handles fail the same way; the CRT only reports a bare I/O
//     error, so the access bits are checked first.
//   * os.rename passes MOVEFILE_REPLACE_EXISTING (0x1).  platform.c's comment
//     says 8, but 0x8 is MOVEFILE_WRITE_THROUGH and a probe shows it does not
//     replace an existing target on this host.
//   * os.exit calls c.exit; Go's deferred flushing/testlog work does not
//     exist here.
//   * Errors from host calls are classified from file attributes (no errno
//     or FormatMessage in platform.c).  os.new_path_error produces Go's
//     "op path: err" text and stores the sentinel in wrap_err, so
//     errors.is_error and os.is_not_exist/is_exist/is_permission work.
//     LinkError text ("rename old new: err") is produced by os.rename.
//   * ReadDir sorts with sort.string_less (byte order), like Go's
//     bytealg.CompareString; "." and ".." are skipped.
//   * MkdirAll and RemoveAll follow Go's algorithms; RemoveAll accepts a
//     missing path and rejects paths ending in a separator followed by ".".
//   * os.stdin/os.stdout/os.stderr are functions because X cannot build
//     global mutable objects eagerly.
//   * os.new_file takes a CRT descriptor (what fd() returns), not a Win32
//     handle; reopening an arbitrary HANDLE is not possible without
//     _open_osfhandle in platform.c.

// ---- FileMode bits (io/fs) -------------------------------------------------

export let os_ModeDir: integer = 1 << 31
export let os_ModeAppend: integer = 1 << 30
export let os_ModeExclusive: integer = 1 << 29
export let os_ModeTemporary: integer = 1 << 28
export let os_ModeSymlink: integer = 1 << 27
export let os_ModeDevice: integer = 1 << 26
export let os_ModeNamedPipe: integer = 1 << 25
export let os_ModeSocket: integer = 1 << 24
export let os_ModeSetuid: integer = 1 << 23
export let os_ModeSetgid: integer = 1 << 22
export let os_ModeCharDevice: integer = 1 << 21
export let os_ModeSticky: integer = 1 << 20
export let os_ModeIrregular: integer = 1 << 19
export let os_ModeType: integer = os_ModeDir | os_ModeSymlink | os_ModeNamedPipe | os_ModeSocket | os_ModeDevice | os_ModeCharDevice | os_ModeIrregular
export let os_ModePerm: integer = 511

// ---- open flags (os/file.go; Windows syscall values) -----------------------

export let os_O_RDONLY: integer = 0
export let os_O_WRONLY: integer = 1
export let os_O_RDWR: integer = 2
export let os_O_APPEND: integer = 8
export let os_O_CREATE: integer = 0x100
export let os_O_TRUNC: integer = 0x200
export let os_O_EXCL: integer = 0x400
export let os_O_SYNC: integer = 0x1000

// ---- seek whence (os/file.go) ---------------------------------------------

export let os_SEEK_SET: integer = 0
export let os_SEEK_CUR: integer = 1
export let os_SEEK_END: integer = 2

// ---- sentinel errors (os/error.go, io/fs) ---------------------------------

export let os_ErrInvalid: errors_Error = errors_Error("invalid argument")
export let os_ErrPermission: errors_Error = errors_Error("permission denied")
export let os_ErrExist: errors_Error = errors_Error("file already exists")
export let os_ErrNotExist: errors_Error = errors_Error("file does not exist")
export let os_ErrClosed: errors_Error = errors_Error("file already closed")

// ---- result classes --------------------------------------------------------

/// os_FileResult is Go's (*File, error).
export class os_FileResult {
    public let mutable value: os_File
    public let mutable err: errors_Error
    public new(value: os_File, err: errors_Error) {
        this.value = value
        this.err = err
    }
}

/// os_BytesResult is Go's ([]byte, error).
export class os_BytesResult {
    public let mutable value: [integer]
    public let mutable err: errors_Error
    public new(value: [integer], err: errors_Error) {
        this.value = value
        this.err = err
    }
}

/// os_StringResult is Go's (string, error).
export class os_StringResult {
    public let mutable value: string
    public let mutable err: errors_Error
    public new(value: string, err: errors_Error) {
        this.value = value
        this.err = err
    }
}

/// os_StatResult is Go's (FileInfo, error).
export class os_StatResult {
    public let mutable value: os_FileInfo
    public let mutable err: errors_Error
    public new(value: os_FileInfo, err: errors_Error) {
        this.value = value
        this.err = err
    }
}

/// os_LookupResult is Go's LookupEnv (string, bool).
export class os_LookupResult {
    public let mutable value: string
    public let mutable found: boolean
    public new(value: string, found: boolean) {
        this.value = value
        this.found = found
    }
}

/// os_DirEntryListResult is Go's ([]DirEntry, error).
export class os_DirEntryListResult {
    public let mutable value: [os_DirEntry]
    public let mutable err: errors_Error
    public new(value: [os_DirEntry], err: errors_Error) {
        this.value = value
        this.err = err
    }
}

/// os_ModTime is the stand-in for FileInfo.ModTime: seconds and nanoseconds
/// since the Unix epoch.
export class os_ModTime {
    public let mutable sec: integer
    public let mutable nsec: integer
    public new(sec: integer, nsec: integer) {
        this.sec = sec
        this.nsec = nsec
    }
}

// ---- errors ----------------------------------------------------------------

/// os_PathError records an error and the operation and file path that
/// caused it (io/fs.PathError).
export class os_PathError {
    public let mutable op: string
    public let mutable path: string
    public let mutable err: errors_Error
    public new(op: string, path: string, err: errors_Error) {
        this.op = op
        this.path = path
        this.err = err
    }
    public function error() -> string {
        return this.op + " " + this.path + ": " + this.err.error()
    }
    public function unwrap() -> errors_Error {
        return this.err
    }
}

/// os.new_path_error builds Go's PathError text and wraps `inner` so
/// errors.is_error(err, inner), os.is_not_exist(err) and friends work.
export function os_new_path_error(op: string, path: string, inner: errors_Error) -> errors_Error {
    let e = errors_Error(op + " " + path + ": " + inner.error())
    e.wrap_err = inner
    return e
}

function os_is_path_sep(b: integer) -> boolean {
    if b == 92 {
        return true
    }
    return b == 47
}

function os_byte(s: string, i: integer) -> integer {
    return (s[i] as integer) & 0xFF
}

function os_ends_with_dot(path: string) -> boolean {
    if path == "." {
        return true
    }
    let n = string_length(path)
    if n >= 2 && os_byte(path, n - 1) == 46 && os_is_path_sep(os_byte(path, n - 2)) {
        return true
    }
    return false
}

function os_byte_to_string(b: integer) -> string {
    let buffer = c.calloc(2, 1)
    c.memset(buffer, b & 0xFF, 1)
    return buffer as string
}

function os_repeat_char(b: integer, count: integer) -> string {
    let mut out = ""
    let mut i = 0
    while i < count {
        out = out + os_byte_to_string(b)
        i = i + 1
    }
    return out
}

/// os_buffer_to_string copies n bytes of a calloc buffer into a fresh string;
/// the caller keeps ownership of buffer.
function os_buffer_to_string(buffer: *(), n: integer) -> string {
    let out = c.calloc(n + 1, 1)
    if n > 0 {
        c.memcpy(out, buffer, n)
    }
    return out as string
}

// ---- FileMode --------------------------------------------------------------

/// os_FileMode is Go's fs.FileMode: the low 9 bits are Unix permission bits,
/// bit 31 is the directory bit, and the remaining bits carry type and special
/// flags.
export class os_FileMode {
    public let mutable bits: integer
    public new(bits: integer) {
        this.bits = bits
    }

    public function is_dir() -> boolean {
        return (this.bits & os_ModeDir) != 0
    }

    public function is_regular() -> boolean {
        return (this.bits & os_ModeType) == 0
    }

    public function is_symlink() -> boolean {
        return (this.bits & os_ModeSymlink) != 0
    }

    /// perm returns the Unix permission bits (Go's Mode.Perm).
    public function perm() -> os_FileMode {
        return os_FileMode(this.bits & os_ModePerm)
    }

    /// string renders the mode in Go's ls-style form, e.g. "-rw-rw-rw-" or
    /// "drwxrwxrwx" (io/fs.FileMode.String).
    public function string() -> string {
        let mut out = ""
        let mut i = 0
        while i < 13 {
            let bit = 1 << (31 - i)
            if (this.bits & bit) != 0 {
                out = out + os_mode_type_char(i)
            }
            i = i + 1
        }
        if string_length(out) == 0 {
            out = "-"
        }
        i = 0
        while i < 9 {
            if (this.bits & (1 << (8 - i))) != 0 {
                out = out + os_mode_perm_char(i)
            } else {
                out = out + "-"
            }
            i = i + 1
        }
        return out
    }
}

// os_mode_type_char maps a type-bit index to Go's "dalTLDpSugct?".
function os_mode_type_char(i: integer) -> string {
    if i == 0 {
        return "d"
    }
    if i == 1 {
        return "a"
    }
    if i == 2 {
        return "l"
    }
    if i == 3 {
        return "T"
    }
    if i == 4 {
        return "L"
    }
    if i == 5 {
        return "D"
    }
    if i == 6 {
        return "p"
    }
    if i == 7 {
        return "S"
    }
    if i == 8 {
        return "u"
    }
    if i == 9 {
        return "g"
    }
    if i == 10 {
        return "c"
    }
    if i == 11 {
        return "t"
    }
    return "?"
}

function os_mode_perm_char(i: integer) -> string {
    if (i % 3) == 0 {
        return "r"
    }
    if (i % 3) == 1 {
        return "w"
    }
    return "x"
}

// ---- FileInfo --------------------------------------------------------------

/// os_FileInfo describes a file and is returned by Stat and Lstat.
export class os_FileInfo {
    public let mutable name: string
    public let mutable size: integer
    public let mutable mode: os_FileMode
    public let mutable mod_time_sec: integer
    public let mutable mod_time_nsec: integer

    public new(name: string, size: integer, mode: os_FileMode, sec: integer, nsec: integer) {
        this.name = name
        this.size = size
        this.mode = mode
        this.mod_time_sec = sec
        this.mod_time_nsec = nsec
    }

    public function is_dir() -> boolean {
        return this.mode.is_dir()
    }

    /// mode_string is Go's FileInfo.Mode().String().
    public function mode_string() -> string {
        return this.mode.string()
    }

    /// mod_time returns the modification time as an os_ModTime pair; see the
    /// header for why this is not time.Time.
    public function mod_time() -> os_ModTime {
        return os_ModTime(this.mod_time_sec, this.mod_time_nsec)
    }
}

// deferred: FileInfo.Sys needs a dynamic type (no `any` in X)
// deferred: FileInfo.ModTime cannot be time.Time until std.time ports Time

// ---- DirEntry --------------------------------------------------------------

/// os_DirEntry is one entry from ReadDir (io/fs.DirEntry).
export class os_DirEntry {
    public let mutable dir_name: string
    public let mutable file_name: string
    public let mutable file_is_dir: boolean

    public new(dir_name: string, file_name: string, file_is_dir: boolean) {
        this.dir_name = dir_name
        this.file_name = file_name
        this.file_is_dir = file_is_dir
    }

    public function name() -> string {
        return this.file_name
    }

    public function is_dir() -> boolean {
        return this.file_is_dir
    }

    /// info returns the FileInfo for the entry (an Lstat of its full path).
    public function info() -> os_StatResult {
        return os_lstat(os_join_path(this.dir_name, this.file_name))
    }
}

function os_join_path(dir: string, name: string) -> string {
    let elems: [string] = [dir, name]
    return filepath.join(elems)
}

// ---- host stat scratch -----------------------------------------------------

// os_find_data is WIN32_FIND_DATAA: 320 bytes = 40 integers.
class os_find_data {
    public let mutable f0: integer
    public let mutable f1: integer
    public let mutable f2: integer
    public let mutable f3: integer
    public let mutable f4: integer
    public let mutable f5: integer
    public let mutable f6: integer
    public let mutable f7: integer
    public let mutable f8: integer
    public let mutable f9: integer
    public let mutable f10: integer
    public let mutable f11: integer
    public let mutable f12: integer
    public let mutable f13: integer
    public let mutable f14: integer
    public let mutable f15: integer
    public let mutable f16: integer
    public let mutable f17: integer
    public let mutable f18: integer
    public let mutable f19: integer
    public let mutable f20: integer
    public let mutable f21: integer
    public let mutable f22: integer
    public let mutable f23: integer
    public let mutable f24: integer
    public let mutable f25: integer
    public let mutable f26: integer
    public let mutable f27: integer
    public let mutable f28: integer
    public let mutable f29: integer
    public let mutable f30: integer
    public let mutable f31: integer
    public let mutable f32: integer
    public let mutable f33: integer
    public let mutable f34: integer
    public let mutable f35: integer
    public let mutable f36: integer
    public let mutable f37: integer
    public let mutable f38: integer
    public let mutable f39: integer
    public new() {
        this.f0 = 0; this.f1 = 0; this.f2 = 0; this.f3 = 0; this.f4 = 0
        this.f5 = 0; this.f6 = 0; this.f7 = 0; this.f8 = 0; this.f9 = 0
        this.f10 = 0; this.f11 = 0; this.f12 = 0; this.f13 = 0; this.f14 = 0
        this.f15 = 0; this.f16 = 0; this.f17 = 0; this.f18 = 0; this.f19 = 0
        this.f20 = 0; this.f21 = 0; this.f22 = 0; this.f23 = 0; this.f24 = 0
        this.f25 = 0; this.f26 = 0; this.f27 = 0; this.f28 = 0; this.f29 = 0
        this.f30 = 0; this.f31 = 0; this.f32 = 0; this.f33 = 0; this.f34 = 0
        this.f35 = 0; this.f36 = 0; this.f37 = 0; this.f38 = 0; this.f39 = 0
    }
}

// os_statbuf is struct _stat64 for the fallback path (7 integers).
class os_statbuf {
    public let mutable f0: integer
    public let mutable f1: integer
    public let mutable f2: integer
    public let mutable f3: integer
    public let mutable f4: integer
    public let mutable f5: integer
    public let mutable f6: integer
    public new() {
        this.f0 = 0; this.f1 = 0; this.f2 = 0; this.f3 = 0
        this.f4 = 0; this.f5 = 0; this.f6 = 0
    }
}

// ---- stat plumbing ---------------------------------------------------------

function os_find_cstr(base: *(), off: integer) -> string {
    return (((base as integer) + off) as *()) as string
}

// os_stat_find fills d from FindFirstFile; the path must not end in a
// separator (the caller trims it).
function os_stat_find(path: string, d: os_find_data) -> boolean {
    let h = c.find_first_file(path, d as *())
    if (h as integer) == -1 {
        return false
    }
    c.find_close(h)
    return true
}

// os_fileinfo_from_find converts a WIN32_FIND_DATAA into a FileInfo
// (stat_windows.go statHandle and types_windows.go).
function os_fileinfo_from_find(path: string, d: os_find_data) -> os_FileInfo {
    let attrs = d.f0 & 0xFFFFFFFF
    let tag = (d.f4 >> 32) & 0xFFFFFFFF
    let size = ((d.f3 >> 32) & 0xFFFFFFFF) * 4294967296 + (d.f4 & 0xFFFFFFFF)
    let ftlo = (d.f2 >> 32) & 0xFFFFFFFF
    let fthi = d.f3 & 0xFFFFFFFF
    let ft = fthi * 4294967296 + ftlo
    // 100-ns ticks since 1601 -> Unix ns; subtract first to stay in int64.
    let unix_ns = (ft - 116444736000000000) * 100
    let sec = unix_ns / 1000000000
    let nsec = unix_ns % 1000000000
    let mode = os_mode_of_attributes(attrs, tag)
    return os_FileInfo(filepath.base(path), size, os_FileMode(mode), sec, nsec)
}

/// os_mode_of_attributes is Go's fileStat.mode (types_windows.go).
function os_mode_of_attributes(attrs: integer, tag: integer) -> integer {
    let mut m = 438
    if (attrs & 1) != 0 {
        m = 292
    }
    // A symbolic link reports only the type; Go returns early.
    if (attrs & 0x400) != 0 && tag == 0xA000000C {
        return m | os_ModeSymlink
    }
    // isReparseTagNameSurrogate: reparse point with the name-surrogate bit.
    let surrogate = ((attrs & 0x400) != 0) && ((tag & 0x20000000) != 0)
    if !surrogate {
        if (attrs & 0x10) != 0 {
            m = m | os_ModeDir | 73
        }
    }
    if (attrs & 0x400) != 0 {
        if tag == 0x80000017 {
            m = m | os_ModeSocket
        } else {
            if tag != 0x80000013 {
                m = m | os_ModeIrregular
            }
        }
    }
    return m
}

/// os_stat_raw stats a path using FindFirstFile, with a _stat64 fallback for
/// names FindFirstFile rejects (volume roots such as "C:\").
function os_stat_raw(path: string, op: string) -> os_StatResult {
    if string_length(path) == 0 {
        return os_StatResult(null, os_new_path_error(op, path, os_ErrNotExist))
    }
    let d = os_find_data()
    let mut probe = path
    while string_length(probe) > 3 && os_is_path_sep(os_byte(probe, string_length(probe) - 1)) {
        probe = probe.substring(0, string_length(probe) - 1)
    }
    if os_stat_find(probe, d) {
        let fi = os_fileinfo_from_find(probe, d)
        if probe != path {
            let fixed = os_FileInfo(filepath.base(path), fi.size, fi.mode, fi.mod_time_sec, fi.mod_time_nsec)
            return os_StatResult(fixed, null)
        }
        return os_StatResult(fi, null)
    }
    let sc = os_statbuf()
    let r = c.stat64(path, sc as *())
    if r != 0 {
        return os_StatResult(null, os_new_path_error(op, path, os_ErrNotExist))
    }
    let raw_mode = (sc.f0 >> 48) & 0xFFFF
    let mut mode = 438
    if (raw_mode & 0x4000) != 0 {
        mode = 292 | os_ModeDir | 73
    }
    let sec = sc.f5
    let fi = os_FileInfo(filepath.base(path), sc.f3, os_FileMode(mode), sec, 0)
    return os_StatResult(fi, null)
}

/// os.stat returns a FileInfo describing the named file.
export function os_stat(name: string) -> os_StatResult {
    return os_stat_raw(name, "stat")
}

/// os.lstat is like Stat but does not follow a symbolic link in the last path
/// element (Windows reports the link itself for both).
export function os_lstat(name: string) -> os_StatResult {
    return os_stat_raw(name, "lstat")
}

// ---- existence predicates --------------------------------------------------

export function os_is_exist(err: errors_Error) -> boolean {
    return errors.is_error(err, os_ErrExist)
}

export function os_is_not_exist(err: errors_Error) -> boolean {
    return errors.is_error(err, os_ErrNotExist)
}

export function os_is_permission(err: errors_Error) -> boolean {
    return errors.is_error(err, os_ErrPermission)
}

// ---- File ------------------------------------------------------------------

/// os_File is Go's os.File.  `stream` is the C FILE*, `fd_value` the CRT
/// descriptor it was opened from, and `append_mode` mirrors Go's appendMode.
export class os_File {
    public let mutable stream: *()
    public let mutable file_name: string
    public let mutable closed: boolean
    public let mutable fd_value: integer
    public let mutable append_mode: boolean
    public let mutable writable: boolean
    public let mutable readable: boolean

    public new(stream: *(), file_name: string, fd_value: integer, append_mode: boolean, writable: boolean, readable: boolean) {
        this.stream = stream
        this.file_name = file_name
        this.closed = false
        this.fd_value = fd_value
        this.append_mode = append_mode
        this.writable = writable
        this.readable = readable
    }

    /// name returns the name of the file as presented to Open.
    public function name() -> string {
        return this.file_name
    }

    /// wrap_err prefixes a PathError and passes io.EOF through untouched
    /// (file.go wrapErr).
    public function wrap_err(op: string, e: errors_Error) -> errors_Error {
        if e == null || e == io_EOF {
            return e
        }
        return os_new_path_error(op, this.file_name, e)
    }

    public function check_valid(op: string) -> errors_Error {
        if this.closed {
            return os_new_path_error(op, this.file_name, os_ErrClosed)
        }
        if this.stream == null {
            return os_new_path_error(op, this.file_name, os_ErrInvalid)
        }
        return null
    }

    /// check_writable rejects writes on a handle opened read-only.  Go's
    /// read-only Win32 handle fails the write with a permission error; the
    /// CRT would report a bare failure, so classify it here.
    public function check_writable(op: string) -> errors_Error {
        if !this.writable {
            return os_new_path_error(op, this.file_name, os_ErrPermission)
        }
        return null
    }

    /// check_readable rejects reads on a write-only handle (same reasoning).
    public function check_readable(op: string) -> errors_Error {
        if !this.readable {
            return os_new_path_error(op, this.file_name, os_ErrPermission)
        }
        return null
    }

    /// read reads up to n bytes into buf[off:off+n].
    public function read(buf: [integer], off: integer, n: integer) -> io_Result {
        let bad = this.check_valid("read")
        if bad != null {
            return io_Result(0, bad)
        }
        let nored = this.check_readable("read")
        if nored != null {
            return io_Result(0, nored)
        }
        return os_file_read_stream(this, buf, off, n)
    }

    /// read_at reads n bytes at absolute offset `at` without moving the stream
    /// position; it returns io.EOF when fewer than n bytes are available.
    public function read_at(buf: [integer], off: integer, n: integer, at: integer) -> io_Result {
        let bad = this.check_valid("read")
        if bad != null {
            return io_Result(0, bad)
        }
        let nored = this.check_readable("read")
        if nored != null {
            return io_Result(0, nored)
        }
        if at < 0 {
            return io_Result(0, os_new_path_error("readat", this.file_name, errors_Error("negative offset")))
        }
        let saved = c.ftell(this.stream)
        if c.fseek(this.stream, at, os_SEEK_SET) != 0 {
            return io_Result(0, this.wrap_err("read", errors_Error("seek failed")))
        }
        let r = os_file_read_stream(this, buf, off, n)
        if saved >= 0 {
            c.fseek(this.stream, saved, os_SEEK_SET)
        }
        if r.err == null && r.n < n {
            return io_Result(r.n, io_EOF)
        }
        return r
    }

    /// write writes n bytes from buf[off:off+n].
    public function write(buf: [integer], off: integer, n: integer) -> io_Result {
        let bad = this.check_valid("write")
        if bad != null {
            return io_Result(0, bad)
        }
        let nowrite = this.check_writable("write")
        if nowrite != null {
            return io_Result(0, nowrite)
        }
        return os_file_write_stream(this, buf, off, n)
    }

    /// write_at writes n bytes at absolute offset `at`.  Append-mode files
    /// reject WriteAt, like Go's errWriteAtInAppendMode.
    public function write_at(buf: [integer], off: integer, n: integer, at: integer) -> io_Result {
        let bad = this.check_valid("write")
        if bad != null {
            return io_Result(0, bad)
        }
        let nowrite = this.check_writable("write")
        if nowrite != null {
            return io_Result(0, nowrite)
        }
        if this.append_mode {
            return io_Result(0, errors_Error("os: invalid use of WriteAt on file opened with O_APPEND"))
        }
        if at < 0 {
            return io_Result(0, os_new_path_error("writeat", this.file_name, errors_Error("negative offset")))
        }
        let saved = c.ftell(this.stream)
        if c.fseek(this.stream, at, os_SEEK_SET) != 0 {
            return io_Result(0, this.wrap_err("write", errors_Error("seek failed")))
        }
        let r = os_file_write_stream(this, buf, off, n)
        if saved >= 0 {
            c.fseek(this.stream, saved, os_SEEK_SET)
        }
        return r
    }

    /// write_string writes the contents of s.
    public function write_string(s: string) -> io_Result {
        let b = io_string_bytes(s)
        return this.write(b, 0, b.length())
    }

    /// seek sets the offset for the next Read or Write.
    public function seek(offset: integer, whence: integer) -> io_SeekResult {
        let bad = this.check_valid("seek")
        if bad != null {
            return io_SeekResult(0, bad)
        }
        if c.fseek(this.stream, offset, whence) != 0 {
            return io_SeekResult(0, this.wrap_err("seek", errors_Error("seek failed")))
        }
        let pos = c.ftell(this.stream)
        return io_SeekResult(pos, null)
    }

    /// read_from reads from r until EOF or error (io.ReaderFrom).
    public function read_from(r: io_Reader) -> io_CopyResult {
        let bad = this.check_valid("write")
        if bad != null {
            return io_CopyResult(0, bad)
        }
        return io_copy(os_file_as_writer_noreadfrom(this), r)
    }

    /// write_to writes the file to w until EOF or error (io.WriterTo).
    public function write_to(w: io_Writer) -> io_CopyResult {
        let bad = this.check_valid("read")
        if bad != null {
            return io_CopyResult(0, bad)
        }
        return io_copy(w, os_file_as_reader_nowriteto(this))
    }

    /// fd returns the CRT descriptor for the file.
    public function fd() -> integer {
        return this.fd_value
    }

    /// chmod changes the file mode; on Windows only the readonly attribute
    /// (the 0444 bits) is meaningful.
    public function chmod(mode: os_FileMode) -> errors_Error {
        let bad = this.check_valid("chmod")
        if bad != null {
            return bad
        }
        return os_chmod(this.file_name, mode)
    }

    /// sync flushes and commits the file's contents to disk.
    public function sync() -> errors_Error {
        let bad = this.check_valid("sync")
        if bad != null {
            return bad
        }
        if c.fflush(this.stream) != 0 {
            return os_new_path_error("sync", this.file_name, errors_Error("fflush failed"))
        }
        if c.commit_fd(this.fd_value) != 0 {
            return os_new_path_error("sync", this.file_name, errors_Error("commit failed"))
        }
        return null
    }

    /// close closes the file.
    public function close() -> errors_Error {
        if this.closed {
            return os_new_path_error("close", this.file_name, os_ErrClosed)
        }
        if this.stream == null {
            this.closed = true
            return null
        }
        if this.fd_value < 3 {
            // Own the stream but never close descriptors 0/1/2 under the rest
            // of the runtime; flushing is enough for a std stream wrapper.
            c.fflush(this.stream)
            this.closed = true
            return null
        }
        let r = c.fclose(this.stream)
        this.closed = true
        if r != 0 {
            return os_new_path_error("close", this.file_name, errors_Error("close failed"))
        }
        return null
    }
}

// os_stream_to_buffer copies n bytes from buf[off:off+n] into a fresh calloc
// buffer.
function os_stream_to_buffer(buf: [integer], off: integer, n: integer) -> *() {
    let buffer = c.calloc(n + 1, 1)
    let mut i = 0
    while i < n {
        c.memset(((buffer as integer) + i) as *(), buf[off + i] & 0xFF, 1)
        i = i + 1
    }
    return buffer
}

// os_peek_byte returns the byte at offset i of a C buffer.
function os_peek_byte(base: *(), i: integer) -> integer {
    let view = (((base as integer) + i) as *()) as string
    return (view[0] as integer) & 0xFF
}

// os_file_read_stream is File.read's body without validity checks.
function os_file_read_stream(f: os_File, buf: [integer], off: integer, n: integer) -> io_Result {
    if n <= 0 {
        return io_Result(0, null)
    }
    let buffer = c.calloc(n + 1, 1)
    let got = c.fread(buffer, 1, n, f.stream)
    if got < 0 {
        c.free(buffer)
        return io_Result(0, f.wrap_err("read", errors_Error("read failed")))
    }
    let mut i = 0
    while i < got {
        buf[off + i] = os_peek_byte(buffer, i)
        i = i + 1
    }
    c.free(buffer)
    if got < n {
        if c.feof(f.stream) != 0 {
            if got == 0 {
                return io_Result(0, io_EOF)
            }
            return io_Result(got, null)
        }
        if c.ferror(f.stream) != 0 {
            return io_Result(got, f.wrap_err("read", errors_Error("read failed")))
        }
        return io_Result(got, null)
    }
    return io_Result(got, null)
}

// os_file_write_stream is File.write's body without validity checks.
function os_file_write_stream(f: os_File, buf: [integer], off: integer, n: integer) -> io_Result {
    if n <= 0 {
        return io_Result(0, null)
    }
    let buffer = os_stream_to_buffer(buf, off, n)
    let wrote = c.fwrite(buffer, 1, n, f.stream)
    c.free(buffer)
    if wrote < 0 {
        return io_Result(0, f.wrap_err("write", errors_Error("write failed")))
    }
    if wrote != n {
        return io_Result(wrote, f.wrap_err("write", errors_Error("write failed")))
    }
    return io_Result(wrote, null)
}

// ---- File interface adapters ----------------------------------------------

function os_file_reader_fn(ctx: *(), buf: [integer], off: integer, n: integer) -> io_Result {
    let f = ctx as os_File
    return f.read(buf, off, n)
}

function os_file_reader_at_fn(ctx: *(), buf: [integer], off: integer, n: integer, at: integer) -> io_Result {
    let f = ctx as os_File
    return f.read_at(buf, off, n, at)
}

function os_file_writer_fn(ctx: *(), buf: [integer], off: integer, n: integer) -> io_Result {
    let f = ctx as os_File
    return f.write(buf, off, n)
}

function os_file_writer_at_fn(ctx: *(), buf: [integer], off: integer, n: integer, at: integer) -> io_Result {
    let f = ctx as os_File
    return f.write_at(buf, off, n, at)
}

function os_file_string_writer_fn(ctx: *(), s: string) -> io_Result {
    let f = ctx as os_File
    return f.write_string(s)
}

function os_file_seeker_fn(ctx: *(), offset: integer, whence: integer) -> io_SeekResult {
    let f = ctx as os_File
    return f.seek(offset, whence)
}

function os_file_closer_fn(ctx: *()) -> errors_Error {
    let f = ctx as os_File
    return f.close()
}

function os_file_read_from_fn(ctx: *(), r: io_Reader) -> io_CopyResult {
    // Route through io_copy so the source's WriteTo is honoured; calling
    // File.read_from here would pick this same adapter and recurse forever.
    let f = ctx as os_File
    return io_copy(os_file_as_writer_noreadfrom(f), r)
}

function os_file_write_to_fn(ctx: *(), w: io_Writer) -> io_CopyResult {
    // Route through io_copy so the destination's ReadFrom is honoured; calling
    // File.write_to here would pick this same adapter and recurse forever.
    let f = ctx as os_File
    return io_copy(w, os_file_as_reader_nowriteto(f))
}

// os_file_as_writer_noreadfrom presents f as a Writer without ReadFrom so
// File.read_from falls back to io_copy without recursing.
function os_file_as_writer_noreadfrom(f: os_File) -> io_Writer {
    return io_Writer(f as *(), os_file_writer_fn)
}

// os_file_as_reader_nowriteto presents f as a Reader without WriteTo so
// File.write_to falls back to io_copy without recursing.
function os_file_as_reader_nowriteto(f: os_File) -> io_Reader {
    return io_Reader(f as *(), os_file_reader_fn)
}

/// os.reader presents f as an io.Reader that also advertises WriterTo.
export function os_reader(f: os_File) -> io_Reader {
    let r = io_Reader(f as *(), os_file_reader_fn)
    r.has_write_to = true
    r.write_to_fn = os_file_write_to_fn
    return r
}

/// os.writer presents f as an io.Writer that also advertises ReaderFrom and
/// StringWriter.
export function os_writer(f: os_File) -> io_Writer {
    let w = io_Writer(f as *(), os_file_writer_fn)
    w.has_read_from = true
    w.read_from_fn = os_file_read_from_fn
    w.has_string_writer = true
    w.string_write_fn = os_file_string_writer_fn
    return w
}

/// os.closer presents f as an io.Closer.
export function os_closer(f: os_File) -> io_Closer {
    return io_Closer(f as *(), os_file_closer_fn)
}

/// os.seeker presents f as an io.Seeker.
export function os_seeker(f: os_File) -> io_Seeker {
    return io_Seeker(f as *(), os_file_seeker_fn)
}

/// os.reader_at presents f as an io.ReaderAt.
export function os_reader_at(f: os_File) -> io_ReaderAt {
    return io_ReaderAt(f as *(), os_file_reader_at_fn)
}

/// os.writer_at presents f as an io.WriterAt.
export function os_writer_at(f: os_File) -> io_WriterAt {
    return io_WriterAt(f as *(), os_file_writer_at_fn)
}

// ---- standard streams ------------------------------------------------------

function os_std_stream(descriptor: integer, stream_name: string) -> os_File {
    let mut mode = "rb"
    let mut readable = true
    let mut writable = false
    if descriptor != 0 {
        mode = "wb"
        readable = false
        writable = true
    }
    let fp = c.fdopen(descriptor, mode)
    return os_File(fp, stream_name, descriptor, false, writable, readable)
}

/// os.stdin returns a File for standard input.
export function os_stdin() -> os_File {
    return os_std_stream(0, "/dev/stdin")
}

/// os.stdout returns a File for standard output.
export function os_stdout() -> os_File {
    return os_std_stream(1, "/dev/stdout")
}

/// os.stderr returns a File for standard error.
export function os_stderr() -> os_File {
    return os_std_stream(2, "/dev/stderr")
}

// ---- Open / Create / OpenFile ---------------------------------------------

function os_fdopen_mode(flag: integer) -> string {
    let access = flag & 3
    if (flag & os_O_APPEND) != 0 {
        if access == 2 {
            return "a+b"
        }
        return "ab"
    }
    if access == 1 {
        return "wb"
    }
    if access == 2 {
        return "r+b"
    }
    return "rb"
}

/// os.open_file is Go's OpenFile.
///
/// O_SYNC is masked (no synchronous-handle flag in _open) and O_BINARY is
/// always set so the CRT never translates newlines.
export function os_open_file(name: string, flag: integer, perm: os_FileMode) -> os_FileResult {
    if string_length(name) == 0 {
        return os_FileResult(null, os_new_path_error("open", name, os_ErrNotExist))
    }
    let crt_flags = (flag & (os_O_RDWR | os_O_WRONLY | os_O_APPEND | os_O_CREATE | os_O_TRUNC | os_O_EXCL)) | 0x8000
    let permissions = perm.perm().bits & 511
    let fd = c.open_fd(name, crt_flags, permissions)
    if fd < 0 {
        return os_FileResult(null, os_open_error(name, crt_flags))
    }
    let stream = c.fdopen(fd, os_fdopen_mode(flag))
    if stream == null {
        c.close_fd(fd)
        return os_FileResult(null, os_new_path_error("open", name, os_ErrPermission))
    }
    let access = flag & (os_O_RDWR | os_O_WRONLY)
    let f = os_File(stream, name, fd, (flag & os_O_APPEND) != 0, access != os_O_RDONLY, access != os_O_WRONLY)
    return os_FileResult(f, null)
}

// os_open_error classifies a failed open from the file attributes, since
// platform.c exposes no errno.
function os_open_error(name: string, crt_flags: integer) -> errors_Error {
    let attrs = c.file_attributes(name)
    if attrs == -1 {
        return os_new_path_error("open", name, os_ErrNotExist)
    }
    if (crt_flags & os_O_EXCL) != 0 && (crt_flags & os_O_CREATE) != 0 {
        return os_new_path_error("open", name, os_ErrExist)
    }
    if (attrs & 0x10) != 0 {
        return os_new_path_error("open", name, errors_Error("is a directory"))
    }
    if (attrs & 1) != 0 && (crt_flags & 3) != 0 {
        return os_new_path_error("open", name, os_ErrPermission)
    }
    return os_new_path_error("open", name, os_ErrPermission)
}

/// os.open opens the named file for reading (Go's Open).
export function os_open(name: string) -> os_FileResult {
    return os_open_file(name, os_O_RDONLY, os_FileMode(0))
}

/// os.create creates or truncates the named file (0666, O_RDWR).
export function os_create(name: string) -> os_FileResult {
    return os_open_file(name, os_O_RDWR | os_O_CREATE | os_O_TRUNC, os_FileMode(438))
}

/// os.new_file wraps an existing CRT descriptor in a File.  Go's NewFile takes
/// a Win32 handle; here the argument is the descriptor os_File.fd returns.
export function os_new_file(fd: integer, name: string) -> os_FileResult {
    if fd < 0 {
        return os_FileResult(null, os_ErrInvalid)
    }
    let stream = c.fdopen(fd, "r+b")
    if stream == null {
        return os_FileResult(null, os_ErrInvalid)
    }
    return os_FileResult(os_File(stream, name, fd, false, true, true), null)
}

// ---- whole-file helpers ----------------------------------------------------

/// os.read_file reads the named file and returns its contents.
export function os_read_file(name: string) -> os_BytesResult {
    let none: [integer] = []
    let opened = os_open(name)
    if opened.err != null {
        return os_BytesResult(none, opened.err)
    }
    let f = opened.value
    let all = io_read_all(os_file_as_reader_nowriteto(f))
    let close_err = f.close()
    if all.err != null {
        return os_BytesResult(all.value, all.err)
    }
    if close_err != null {
        return os_BytesResult(all.value, close_err)
    }
    return os_BytesResult(all.value, null)
}

/// os.write_file writes data to the named file, creating or truncating it.
export function os_write_file(name: string, data: [integer], perm: os_FileMode) -> errors_Error {
    let opened = os_open_file(name, os_O_WRONLY | os_O_CREATE | os_O_TRUNC, perm)
    if opened.err != null {
        return opened.err
    }
    let f = opened.value
    let r = f.write(data, 0, data.length())
    let close_err = f.close()
    if r.err != null {
        return r.err
    }
    if close_err != null {
        return close_err
    }
    return null
}

// ---- directories -----------------------------------------------------------

/// os.mkdir creates a new directory.
export function os_mkdir(name: string, perm: os_FileMode) -> errors_Error {
    if c.create_directory(name) != 0 {
        return os_mkdir_error(name, perm)
    }
    return null
}

function os_mkdir_error(name: string, perm: os_FileMode) -> errors_Error {
    let attrs = c.file_attributes(name)
    if attrs == -1 {
        return os_new_path_error("mkdir", name, os_ErrNotExist)
    }
    if (attrs & 0x10) != 0 {
        return os_new_path_error("mkdir", name, os_ErrExist)
    }
    return os_new_path_error("mkdir", name, os_ErrPermission)
}

/// os.mkdir_all creates a directory and any necessary parents (Go's
/// MkdirAll).  It is a no-op when path is already a directory.
export function os_mkdir_all(path: string, perm: os_FileMode) -> errors_Error {
    let st = os_stat(path)
    if st.err == null {
        if st.value.is_dir() {
            return null
        }
        return os_new_path_error("mkdir", path, errors_Error("not a directory"))
    }
    let mut i = string_length(path) - 1
    while i >= 0 && os_is_path_sep(os_byte(path, i)) {
        i = i - 1
    }
    while i >= 0 && !os_is_path_sep(os_byte(path, i)) {
        i = i - 1
    }
    if i < 0 {
        i = 0
    }
    let parent = path.substring(0, i)
    if string_length(parent) > string_length(filepath.volume_name(path)) {
        let pe = os_mkdir_all(parent, perm)
        if pe != null {
            return pe
        }
    }
    let e = os_mkdir(path, perm)
    if e != null {
        // Handle arguments like "foo/.": the directory may already exist.
        let again = os_lstat(path)
        if again.err == null && again.value.is_dir() {
            return null
        }
        return e
    }
    return null
}

/// os.remove removes the named file or (empty) directory.
export function os_remove(name: string) -> errors_Error {
    if c.delete_file(name) == 0 {
        return null
    }
    if c.remove_directory(name) == 0 {
        return null
    }
    let attrs = c.file_attributes(name)
    if attrs == -1 {
        return os_new_path_error("remove", name, os_ErrNotExist)
    }
    if (attrs & 0x10) != 0 {
        return os_new_path_error("remove", name, errors_Error("directory not empty"))
    }
    if (attrs & 1) != 0 {
        if c.set_file_attributes(name, attrs & 0xFFFFFFFE) == 0 {
            if c.delete_file(name) == 0 {
                return null
            }
        }
    }
    return os_new_path_error("remove", name, os_ErrPermission)
}

/// os.remove_all removes path and any children it contains (Go's RemoveAll).
/// A missing path is not an error.
export function os_remove_all(path: string) -> errors_Error {
    if string_length(path) == 0 {
        return null
    }
    if os_ends_with_dot(path) {
        return os_new_path_error("RemoveAll", path, os_ErrInvalid)
    }
    let first = os_remove(path)
    if first == null {
        return null
    }
    if os_is_not_exist(first) {
        return null
    }
    let listing = os_read_dir(path)
    if listing.err != null {
        if os_is_not_exist(listing.err) {
            return null
        }
        return listing.err
    }
    let entries = listing.value
    let mut recurse_err: errors_Error = null
    let mut i = 0
    while i < entries.length() {
        let child = os_join_path(path, entries[i].name())
        let ce = os_remove_all(child)
        if ce != null && recurse_err == null {
            recurse_err = ce
        }
        i = i + 1
    }
    if recurse_err != null {
        return recurse_err
    }
    if c.remove_directory(path) == 0 {
        return null
    }
    let attrs = c.file_attributes(path)
    if attrs == -1 {
        return os_new_path_error("RemoveAll", path, os_ErrNotExist)
    }
    if (attrs & 1) != 0 {
        c.set_file_attributes(path, attrs & 0xFFFFFFFE)
        if c.remove_directory(path) == 0 {
            return null
        }
    }
    return os_new_path_error("RemoveAll", path, os_ErrPermission)
}

/// os.rename renames (moves) oldpath to newpath.  MOVEFILE_REPLACE_EXISTING is
/// 0x1; platform.c documents 8 (which is MOVEFILE_WRITE_THROUGH) in its
/// comment, so pass the correct Win32 value here.
export function os_rename(oldpath: string, newpath: string) -> errors_Error {
    if c.move_file(oldpath, newpath, 1) != 0 {
        return os_new_link_error("rename", oldpath, newpath)
    }
    return null
}

function os_new_link_error(op: string, old_name: string, new_name: string) -> errors_Error {
    let mut inner = os_ErrNotExist
    if c.file_attributes(old_name) != -1 {
        inner = os_ErrPermission
    }
    let e = errors_Error(op + " " + old_name + " " + new_name + ": " + inner.error())
    e.wrap_err = inner
    return e
}

/// os.chmod changes the mode of the named file.  On Windows only the readonly
/// attribute (0444 vs 0666) is meaningful.
export function os_chmod(name: string, mode: os_FileMode) -> errors_Error {
    if c.chmod(name, mode.perm().bits & 511) != 0 {
        if c.file_attributes(name) == -1 {
            return os_new_path_error("chmod", name, os_ErrNotExist)
        }
        return os_new_path_error("chmod", name, os_ErrPermission)
    }
    return null
}

/// os.chdir changes the current working directory.
export function os_chdir(dir: string) -> errors_Error {
    if c.set_current_directory(dir) != 0 {
        if c.file_attributes(dir) == -1 {
            return os_new_path_error("chdir", dir, os_ErrNotExist)
        }
        return os_new_path_error("chdir", dir, os_ErrPermission)
    }
    return null
}

/// os.getwd returns an absolute path name for the current directory.
export function os_getwd() -> os_StringResult {
    let buffer = c.calloc(4097, 1)
    let n = c.current_directory(buffer, 4096)
    if n == 0 {
        c.free(buffer)
        return os_StringResult("", os_new_path_error("getwd", "", os_ErrNotExist))
    }
    let text = os_buffer_to_string(buffer, n)
    c.free(buffer)
    return os_StringResult(text, null)
}

/// os.temp_dir returns the default directory for temporary files, without a
/// trailing separator (except for a volume root such as "C:\").
export function os_temp_dir() -> string {
    let buffer = c.calloc(4097, 1)
    let n = c.get_temp_path(4096, buffer)
    if n <= 0 || n > 4096 {
        c.free(buffer)
        return ""
    }
    let text = os_buffer_to_string(buffer, n)
    c.free(buffer)
    if n == 3 && os_byte(text, 1) == 58 && os_byte(text, 2) == 92 {
        return text
    }
    if os_is_path_sep(os_byte(text, n - 1)) {
        return text.substring(0, n - 1)
    }
    return text
}

/// os.user_home_dir returns the current user's home directory.
export function os_user_home_dir() -> os_StringResult {
    let dir = os_getenv("USERPROFILE")
    if string_length(dir) == 0 {
        return os_StringResult("", errors_Error("%userprofile% is not defined"))
    }
    return os_StringResult(dir, null)
}

/// os.user_cache_dir returns the default root for user-specific cached data.
export function os_user_cache_dir() -> os_StringResult {
    let dir = os_getenv("LocalAppData")
    if string_length(dir) == 0 {
        return os_StringResult("", errors_Error("%LocalAppData% is not defined"))
    }
    return os_StringResult(dir, null)
}

/// os.user_config_dir returns the default root for user-specific
/// configuration data.
export function os_user_config_dir() -> os_StringResult {
    let dir = os_getenv("AppData")
    if string_length(dir) == 0 {
        return os_StringResult("", errors_Error("%AppData% is not defined"))
    }
    return os_StringResult(dir, null)
}

// ---- ReadDir ---------------------------------------------------------------

/// os.read_dir reads the named directory and returns its entries sorted by
/// filename, excluding "." and "..".
export function os_read_dir(name: string) -> os_DirEntryListResult {
    let entries: [os_DirEntry] = []
    let d = os_find_data()
    let h = c.find_first_file(os_dir_pattern(name), d as *())
    if (h as integer) == -1 {
        return os_DirEntryListResult(entries, os_read_dir_error(name))
    }
    let mut more = true
    while more {
        let fname = strings.clone(os_find_cstr(d as *(), 44))
        let attrs = d.f0 & 0xFFFFFFFF
        if fname != "." && fname != ".." {
            entries.push(os_DirEntry(name, fname, (attrs & 0x10) != 0))
        }
        if c.find_next_file(h, d as *()) == 0 {
            more = false
        }
    }
    c.find_close(h)
    os_sort_entries(entries)
    return os_DirEntryListResult(entries, null)
}

function os_dir_pattern(dir: string) -> string {
    let n = string_length(dir)
    if n > 0 && os_is_path_sep(os_byte(dir, n - 1)) {
        return dir + "*"
    }
    // platform.c is Win32-only, so the host separator is always a backslash.
    return dir + os_byte_to_string(92) + "*"
}

function os_read_dir_error(name: string) -> errors_Error {
    let attrs = c.file_attributes(name)
    if attrs == -1 {
        return os_new_path_error("open", name, os_ErrNotExist)
    }
    if (attrs & 0x10) == 0 {
        return os_new_path_error("readdirent", name, errors_Error("not a directory"))
    }
    return os_new_path_error("open", name, os_ErrPermission)
}

// os_sort_entries sorts by byte-wise filename order (Go uses
// bytealg.CompareString).  The lists are small, so insertion sort is used.
function os_sort_entries(entries: [os_DirEntry]) {
    let mut i = 1
    while i < entries.length() {
        let cur = entries[i]
        let mut j = i - 1
        let mut stop = false
        while j >= 0 && !stop {
            if sort.string_less(cur.name(), entries[j].name()) {
                entries[j + 1] = entries[j]
                j = j - 1
            } else {
                stop = true
            }
        }
        entries[j + 1] = cur
        i = i + 1
    }
}

// ---- environment -----------------------------------------------------------

/// os.getenv retrieves the value of the environment variable named by key;
/// unset and empty are indistinguishable (use lookup_env to tell them apart).
export function os_getenv(key: string) -> string {
    let value = c.getenv(key)
    if value == null {
        return ""
    }
    return strings.clone(value as string)
}

/// os.lookup_env retrieves the value of key and reports whether it was set.
export function os_lookup_env(key: string) -> os_LookupResult {
    let value = c.getenv(key)
    if value == null {
        return os_LookupResult("", false)
    }
    return os_LookupResult(strings.clone(value as string), true)
}

/// os.setenv sets the value of the environment variable named by key.
/// _putenv_s keeps the CRT environment (which _spawnvp reads) in sync.
export function os_setenv(key: string, value: string) -> errors_Error {
    if string_length(key) == 0 || strings.index_byte(key, 61) >= 0 {
        return errors_Error("setenv: invalid argument")
    }
    if c.putenv(key, value) != 0 {
        return errors_Error("setenv: invalid argument")
    }
    return null
}

/// os.unsetenv unsets a single environment variable.
export function os_unsetenv(key: string) -> errors_Error {
    if string_length(key) == 0 || strings.index_byte(key, 61) >= 0 {
        return errors_Error("unsetenv: invalid argument")
    }
    if c.putenv(key, "") != 0 {
        return errors_Error("unsetenv: invalid argument")
    }
    return null
}

/// os.environ returns a copy of the environment as "key=value" strings.
export function os_environ() -> [string] {
    let out: [string] = []
    let block = c.environment_block()
    if block == null {
        return out
    }
    let mut off = 0
    let mut stop = false
    while !stop {
        let chunk = (((block as integer) + off) as *()) as string
        let n = c.strlen(chunk)
        if n == 0 {
            stop = true
        } else {
            let buffer = c.calloc(n + 1, 1)
            c.memcpy(buffer, chunk as *(), n)
            out.push(buffer as string)
            off = off + n + 1
        }
    }
    c.free_environment_block(block)
    return out
}

// deferred: Clearenv needs to enumerate and unset every CRT variable without
// disturbing internal ones (no _wenviron walk in platform.c)

// ---- process ---------------------------------------------------------------

/// os.getpid returns the process id.
export function os_getpid() -> integer {
    return c.getpid()
}

/// os.exit terminates the program with the given status code.
export function os_exit(code: integer) -> unit {
    c.exit(code)
}

/// os.args returns the command-line arguments, starting with the program
/// name, parsed with the Windows C runtime rules (Rust's
/// parse_lp_cmd_line over GetCommandLineA).
export function os_args() -> [string] {
    let cmd = c.command_line()
    let parsed = os_parse_command_line(cmd)
    if parsed.length() == 0 {
        let out: [string] = []
        out.push(os_executable_path())
        return out
    }
    return parsed
}

// os_executable_path returns the running module's file name.
function os_executable_path() -> string {
    let buffer = c.calloc(4097, 1)
    let n = c.module_file_name(buffer, 4096)
    if n <= 0 {
        c.free(buffer)
        return ""
    }
    let text = os_buffer_to_string(buffer, n)
    c.free(buffer)
    return text
}

/// os.parse_command_line is a pure port of Rust's parse_lp_cmd_line: the
/// Windows command line splitting rule.  It returns the argument list
/// including argv[0]; an empty command line returns [].
export function os_parse_command_line(s: string) -> [string] {
    let out: [string] = []
    let n = string_length(s)
    if n == 0 {
        return out
    }
    // argv[0]: a quote toggles in_quotes; space/tab outside quotes ends it.
    let mut in_quotes = false
    let mut cur = ""
    let mut i = 0
    let mut done = false
    while i < n && !done {
        let b = os_byte(s, i)
        if b == 34 {
            in_quotes = !in_quotes
        } else {
            if (b == 32 || b == 9) && !in_quotes {
                done = true
            } else {
                cur = cur + s.substring(i, i + 1)
            }
        }
        if !done {
            i = i + 1
        }
    }
    out.push(cur)
    // Skip whitespace after argv[0].
    while i < n && (os_byte(s, i) == 32 || os_byte(s, i) == 9) {
        i = i + 1
    }
    // Parse the arguments.
    cur = ""
    in_quotes = false
    while i < n {
        let b = os_byte(s, i)
        if (b == 32 || b == 9) && !in_quotes {
            out.push(cur)
            cur = ""
            while i < n && (os_byte(s, i) == 32 || os_byte(s, i) == 9) {
                i = i + 1
            }
        } else {
            if b == 92 {
                let start = i
                while i < n && os_byte(s, i) == 92 {
                    i = i + 1
                }
                let count = i - start
                if i < n && os_byte(s, i) == 34 {
                    cur = cur + os_repeat_char(92, count / 2)
                    if (count % 2) == 1 {
                        i = i + 1
                        cur = cur + "\""
                    }
                } else {
                    cur = cur + os_repeat_char(92, count)
                }
            } else {
                if b == 34 && in_quotes {
                    if i + 1 < n && os_byte(s, i + 1) == 34 {
                        cur = cur + "\""
                        i = i + 2
                    } else {
                        if i + 1 < n {
                            in_quotes = false
                            i = i + 1
                        } else {
                            // End of the command line: stop with in_quotes
                            // still set so the final (possibly empty)
                            // argument is pushed.
                            i = n
                        }
                    }
                } else {
                    if b == 34 {
                        in_quotes = true
                        i = i + 1
                    } else {
                        cur = cur + s.substring(i, i + 1)
                        i = i + 1
                    }
                }
            }
        }
    }
    if string_length(cur) > 0 || in_quotes {
        out.push(cur)
    }
    return out
}
