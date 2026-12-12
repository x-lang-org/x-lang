module std.platform.c

// Source: none (host ABI bridge).
// This package is the single place where the standard library declares
// `external "c"` symbols.  It follows Go's approach of implementing the
// portable packages on top of the host C library (os, syscall and runtime
// only ever talk to the platform through libc/libm).
// API map:
//   memory: malloc, calloc, realloc, free, memcpy, memmove, memset, memcmp, strlen
//   libm:   floor, ceil, round, trunc, fabs, sqrt, cbrt, pow, exp, exp2, expm1,
//           log, log10, log2, log1p, sin, cos, tan, asin, acos, atan, atan2,
//           sinh, cosh, tanh, asinh, acosh, atanh, hypot, copysign, fmod,
//           fmax, fmin, ldexp, modf, frexp, erf, erfc, lgamma, tgamma,
//           remainder, nextafter, logb, ilogb, fma
//   libc:   strtod, strtoll, strtoull, snprintf
//   files:  fopen, fdopen, fclose, fread, fwrite, fseek, ftell, fflush, ferror,
//           feof, clearerr, fgets, _stat64, _access, _chmod, _getcwd, _chdir,
//           _mkdir, _rmdir, _unlink, rename, FindFirstFileA, FindNextFileA,
//           FindClose, GetTempPathA, GetTempFileNameA
//   time:   time, localtime, gmtime, mktime, strftime, Sleep
//   process/environment: getenv, _putenv_s, GetCommandLineA, _getpid, _isatty,
//           _popen, _pclose, system, exit, GetEnvironmentStringsA,
//           FreeEnvironmentStringsA, GetComputerNameA, GetUserNameA,
//           GetModuleFileNameA, _spawnvp
//   console/clock: _setmode, GetTickCount64, QueryPerformanceCounter,
//           QueryPerformanceFrequency, GetCurrentThreadId
//   descriptors: _pipe, _dup, _dup2, _read, _write, _close
// Deviations:
//   * X identifiers cannot shadow C names and every package is flattened, so
//     the exported wrappers are spelled `c_<cname>` and are reached as
//     `c.malloc(...)` after `import std.platform.c`.
//   * The package must be listed in xllvm_manifest.txt to be loadable.

// ---- memory ---------------------------------------------------------------

external "c" function malloc(size: integer) -> *()
external "c" function calloc(count: integer, size: integer) -> *()
external "c" function realloc(data: *(), size: integer) -> *()
external "c" function free(pointer: *()) -> unit
external "c" function memcpy(dest: *(), source: *(), count: integer) -> *()
external "c" function memmove(dest: *(), source: *(), count: integer) -> *()
external "c" function memset(dest: *(), byte: c_int, count: integer) -> *()
external "c" function memcmp(a: *(), b: *(), count: integer) -> c_int
external "c" function strlen(text: string) -> c_int

export function c_malloc(size: integer) -> *() {
    return malloc(size)
}

export function c_calloc(count: integer, size: integer) -> *() {
    return calloc(count, size)
}

export function c_realloc(data: *(), size: integer) -> *() {
    return realloc(data, size)
}

export function c_free(pointer: *()) -> unit {
    free(pointer)
}

export function c_memcpy(dest: *(), source: *(), count: integer) -> *() {
    return memcpy(dest, source, count)
}

export function c_memmove(dest: *(), source: *(), count: integer) -> *() {
    return memmove(dest, source, count)
}

export function c_memset(dest: *(), byte: integer, count: integer) -> *() {
    return memset(dest, byte as c_int, count)
}

export function c_memcmp(a: *(), b: *(), count: integer) -> integer {
    return memcmp(a, b, count) as integer
}

export function c_strlen(text: string) -> integer {
    return strlen(text) as integer
}

// ---- environment -----------------------------------------------------------

// getenv returns the value of `name`, or a null pointer when it is unset.
// Go exposes this through os.Getenv; the stdlib packages that must know the
// host (std.path.filepath picks its separator from `OS`) reach it here so the
// `external "c"` declaration stays in the platform package.
external "c" function getenv(name: string) -> *()

export function c_getenv(name: string) -> *() {
    return getenv(name)
}

// c_getenv_string returns the value of `name`, or `fallback` when unset.
export function c_getenv_string(name: string, fallback: string) -> string {
    let p = getenv(name)
    if p == null {
        return fallback
    }
    return p as string
}

// ---- libc string/number conversions ---------------------------------------

external "c" function strtod(text: string, end: *()) -> float
external "c" function strtoll(text: string, end: *(), base: c_int) -> integer
external "c" function strtoull(text: string, end: *(), base: c_int) -> integer
external "c" function snprintf(buffer: *(), size: integer, format: string) -> c_int

export function c_strtod(text: string, end: *()) -> float {
    return strtod(text, end)
}

export function c_strtoll(text: string, end: *(), base: integer) -> integer {
    return strtoll(text, end, base as c_int)
}

export function c_strtoull(text: string, end: *(), base: integer) -> integer {
    return strtoull(text, end, base as c_int)
}

// printf-style formatting into a caller-provided buffer.  The compiler types
// `snprintf` as returning int and does not check the trailing arguments, so
// callers pass the conversion arguments directly.
export function c_snprintf(buffer: *(), size: integer, format: string) -> integer {
    return snprintf(buffer, size, format) as integer
}

// ---- libm -----------------------------------------------------------------

external "c" function floor(x: float) -> float
external "c" function ceil(x: float) -> float
external "c" function round(x: float) -> float
external "c" function trunc(x: float) -> float
external "c" function fabs(x: float) -> float
external "c" function sqrt(x: float) -> float
external "c" function cbrt(x: float) -> float
external "c" function pow(x: float, y: float) -> float
external "c" function exp(x: float) -> float
external "c" function exp2(x: float) -> float
external "c" function expm1(x: float) -> float
external "c" function log(x: float) -> float
external "c" function log10(x: float) -> float
external "c" function log2(x: float) -> float
external "c" function log1p(x: float) -> float
external "c" function sin(x: float) -> float
external "c" function cos(x: float) -> float
external "c" function tan(x: float) -> float
external "c" function asin(x: float) -> float
external "c" function acos(x: float) -> float
external "c" function atan(x: float) -> float
external "c" function atan2(y: float, x: float) -> float
external "c" function sinh(x: float) -> float
external "c" function cosh(x: float) -> float
external "c" function tanh(x: float) -> float
external "c" function asinh(x: float) -> float
external "c" function acosh(x: float) -> float
external "c" function atanh(x: float) -> float
external "c" function hypot(x: float, y: float) -> float
external "c" function copysign(x: float, y: float) -> float
external "c" function fmod(x: float, y: float) -> float
external "c" function fmax(x: float, y: float) -> float
external "c" function fmin(x: float, y: float) -> float
external "c" function ldexp(frac: float, exp: c_int) -> float
external "c" function modf(x: float, intpart: *()) -> float
external "c" function frexp(x: float, exponent: *()) -> float
external "c" function erf(x: float) -> float
external "c" function erfc(x: float) -> float
external "c" function lgamma(x: float) -> float
external "c" function tgamma(x: float) -> float
external "c" function remainder(x: float, y: float) -> float
external "c" function nextafter(x: float, y: float) -> float
external "c" function logb(x: float) -> float
external "c" function ilogb(x: float) -> c_int
external "c" function fma(x: float, y: float, z: float) -> float

export function c_floor(x: float) -> float { return floor(x) }
export function c_ceil(x: float) -> float { return ceil(x) }
export function c_round(x: float) -> float { return round(x) }
export function c_trunc(x: float) -> float { return trunc(x) }
export function c_fabs(x: float) -> float { return fabs(x) }
export function c_sqrt(x: float) -> float { return sqrt(x) }
export function c_cbrt(x: float) -> float { return cbrt(x) }
export function c_pow(x: float, y: float) -> float { return pow(x, y) }
export function c_exp(x: float) -> float { return exp(x) }
export function c_exp2(x: float) -> float { return exp2(x) }
export function c_expm1(x: float) -> float { return expm1(x) }
export function c_log(x: float) -> float { return log(x) }
export function c_log10(x: float) -> float { return log10(x) }
export function c_log2(x: float) -> float { return log2(x) }
export function c_log1p(x: float) -> float { return log1p(x) }
export function c_sin(x: float) -> float { return sin(x) }
export function c_cos(x: float) -> float { return cos(x) }
export function c_tan(x: float) -> float { return tan(x) }
export function c_asin(x: float) -> float { return asin(x) }
export function c_acos(x: float) -> float { return acos(x) }
export function c_atan(x: float) -> float { return atan(x) }
export function c_atan2(y: float, x: float) -> float { return atan2(y, x) }
export function c_sinh(x: float) -> float { return sinh(x) }
export function c_cosh(x: float) -> float { return cosh(x) }
export function c_tanh(x: float) -> float { return tanh(x) }
export function c_asinh(x: float) -> float { return asinh(x) }
export function c_acosh(x: float) -> float { return acosh(x) }
export function c_atanh(x: float) -> float { return atanh(x) }
export function c_hypot(x: float, y: float) -> float { return hypot(x, y) }
export function c_copysign(x: float, y: float) -> float { return copysign(x, y) }
export function c_fmod(x: float, y: float) -> float { return fmod(x, y) }
export function c_fmax(x: float, y: float) -> float { return fmax(x, y) }
export function c_fmin(x: float, y: float) -> float { return fmin(x, y) }
export function c_ldexp(frac: float, exponent: integer) -> float { return ldexp(frac, exponent as c_int) }
export function c_modf(x: float, intpart: *()) -> float { return modf(x, intpart) }
export function c_frexp(x: float, exponent: *()) -> float { return frexp(x, exponent) }
export function c_erf(x: float) -> float { return erf(x) }
export function c_erfc(x: float) -> float { return erfc(x) }
export function c_lgamma(x: float) -> float { return lgamma(x) }
export function c_tgamma(x: float) -> float { return tgamma(x) }
export function c_remainder(x: float, y: float) -> float { return remainder(x, y) }
export function c_nextafter(x: float, y: float) -> float { return nextafter(x, y) }
export function c_logb(x: float) -> float { return logb(x) }
export function c_ilogb(x: float) -> integer { return ilogb(x) as integer }
export function c_fma(x: float, y: float, z: float) -> float { return fma(x, y, z) }

// ---- files -----------------------------------------------------------------
//
// Go implements os on top of the host's syscall layer (os/file_unix.go and
// os/file_windows.go call open/read/write/CloseHandle).  X follows the same
// shape through the C library: the portable `std.os` package owns policy
// (errors, names, modes) and this section owns the raw calls.
//
// Symbols verified linkable on the host toolchain: fopen/fdopen/fclose/fread/
// fwrite/fseek/ftell/fflush/ferror/feof/fgets/clearerr, _stat64, _access,
// _getcwd, _chdir, _mkdir, _rmdir, _unlink, _chmod, rename, FindFirstFileA,
// FindNextFileA, FindClose, GetTempPathA.

external "c" function fopen(path: string, mode: string) -> *()
external "c" function fdopen(fd: c_int, mode: string) -> *()
external "c" function fclose(stream: *()) -> c_int
external "c" function fread(buffer: *(), size: integer, count: integer, stream: *()) -> c_int
external "c" function fwrite(buffer: *(), size: integer, count: integer, stream: *()) -> c_int
external "c" function _fseeki64(stream: *(), offset: integer, whence: integer) -> c_int
external "c" function _ftelli64(stream: *()) -> integer
external "c" function fflush(stream: *()) -> c_int
external "c" function ferror(stream: *()) -> c_int
external "c" function feof(stream: *()) -> c_int
external "c" function clearerr(stream: *()) -> unit
external "c" function fgets(buffer: *(), size: integer, stream: *()) -> *()
external "c" function _stat64(path: string, buffer: *()) -> c_int
external "c" function _access(path: string, mode: integer) -> c_int
external "c" function _chmod(path: string, mode: integer) -> c_int
external "c" function _getcwd(buffer: *(), size: integer) -> *()
external "c" function _chdir(path: string) -> c_int
external "c" function _mkdir(path: string) -> c_int
external "c" function _rmdir(path: string) -> c_int
external "c" function _unlink(path: string) -> c_int
external "c" function rename(old_path: string, new_path: string) -> c_int
external "c" function FindFirstFileA(pattern: string, data: *()) -> *()
external "c" function FindNextFileA(handle: *(), data: *()) -> c_int
external "c" function FindClose(handle: *()) -> c_int
external "c" function GetTempPathA(size: integer, buffer: *()) -> c_int
external "c" function GetTempFileNameA(path: string, prefix: string, unique: integer, buffer: *()) -> c_int

export function c_fopen(path: string, mode: string) -> *() {
    return fopen(path, mode)
}

export function c_fdopen(fd: integer, mode: string) -> *() {
    return fdopen(fd as c_int, mode)
}

export function c_fclose(stream: *()) -> integer {
    return fclose(stream) as integer
}

export function c_fread(buffer: *(), size: integer, count: integer, stream: *()) -> integer {
    return fread(buffer, size, count, stream) as integer
}

export function c_fwrite(buffer: *(), size: integer, count: integer, stream: *()) -> integer {
    return fwrite(buffer, size, count, stream) as integer
}

export function c_fseek(stream: *(), offset: integer, whence: integer) -> integer {
    return _fseeki64(stream, offset, whence) as integer
}

export function c_ftell(stream: *()) -> integer {
    return _ftelli64(stream)
}

export function c_fflush(stream: *()) -> integer {
    return fflush(stream) as integer
}

export function c_ferror(stream: *()) -> integer {
    return ferror(stream) as integer
}

export function c_feof(stream: *()) -> integer {
    return feof(stream) as integer
}

export function c_clearerr(stream: *()) -> unit {
    clearerr(stream)
}

export function c_fgets(buffer: *(), size: integer, stream: *()) -> *() {
    return fgets(buffer, size, stream)
}

export function c_stat64(path: string, buffer: *()) -> integer {
    return _stat64(path, buffer) as integer
}

export function c_access(path: string, mode: integer) -> integer {
    return _access(path, mode) as integer
}

export function c_chmod(path: string, mode: integer) -> integer {
    return _chmod(path, mode) as integer
}

export function c_getcwd(buffer: *(), size: integer) -> *() {
    return _getcwd(buffer, size)
}

export function c_chdir(path: string) -> integer {
    return _chdir(path) as integer
}

export function c_mkdir(path: string) -> integer {
    return _mkdir(path) as integer
}

export function c_rmdir(path: string) -> integer {
    return _rmdir(path) as integer
}

export function c_unlink(path: string) -> integer {
    return _unlink(path) as integer
}

export function c_rename(old_path: string, new_path: string) -> integer {
    return rename(old_path, new_path) as integer
}

export function c_find_first_file(pattern: string, data: *()) -> *() {
    return FindFirstFileA(pattern, data)
}

export function c_find_next_file(handle: *(), data: *()) -> integer {
    return FindNextFileA(handle, data) as integer
}

export function c_find_close(handle: *()) -> integer {
    return FindClose(handle) as integer
}

export function c_get_temp_path(size: integer, buffer: *()) -> integer {
    return GetTempPathA(size, buffer) as integer
}

export function c_get_temp_file_name(path: string, prefix: string, unique: integer, buffer: *()) -> integer {
    return GetTempFileNameA(path, prefix, unique, buffer) as integer
}

// ---- time ------------------------------------------------------------------

external "c" function time(t: *()) -> integer
external "c" function localtime(t: *()) -> *()
external "c" function gmtime(t: *()) -> *()
external "c" function mktime(t: *()) -> integer
external "c" function strftime(buffer: *(), size: integer, format: string, tm: *()) -> c_int
external "c" function Sleep(milliseconds: integer) -> unit

export function c_time(seconds: *()) -> integer {
    return time(seconds) as integer
}

export function c_localtime(seconds: *()) -> *() {
    return localtime(seconds)
}

export function c_gmtime(seconds: *()) -> *() {
    return gmtime(seconds)
}

export function c_mktime(tm: *()) -> integer {
    return mktime(tm) as integer
}

export function c_strftime(buffer: *(), size: integer, format: string, tm: *()) -> integer {
    return strftime(buffer, size, format, tm) as integer
}

export function c_sleep(milliseconds: integer) -> unit {
    Sleep(milliseconds)
}

// ---- process and environment -----------------------------------------------

external "c" function _putenv_s(name: string, value: string) -> c_int
external "c" function GetCommandLineA() -> string
external "c" function _getpid() -> c_int
external "c" function _isatty(fd: c_int) -> c_int
external "c" function _popen(command: string, mode: string) -> *()
external "c" function _pclose(stream: *()) -> c_int
external "c" function system(command: string) -> c_int
external "c" function exit(code: integer) -> unit

export function c_putenv(name: string, value: string) -> integer {
    return _putenv_s(name, value) as integer
}

export function c_command_line() -> string {
    return GetCommandLineA()
}

export function c_getpid() -> integer {
    return _getpid() as integer
}

export function c_isatty(fd: integer) -> integer {
    return _isatty(fd as c_int) as integer
}

// c_popen starts a shell command and returns a FILE* for its output.
export function c_popen(command: string, mode: string) -> *() {
    return _popen(command, mode)
}

export function c_pclose(stream: *()) -> integer {
    return _pclose(stream) as integer
}

export function c_system(command: string) -> integer {
    return system(command) as integer
}

export function c_exit(code: integer) -> unit {
    exit(code)
}

// ---- console, environment enumeration and clocks ---------------------------

external "c" function _setmode(fd: c_int, mode: c_int) -> c_int
external "c" function GetEnvironmentStringsA() -> *()
external "c" function FreeEnvironmentStringsA(block: *()) -> c_int
external "c" function GetComputerNameA(buffer: *(), size: *()) -> c_int
external "c" function GetUserNameA(buffer: *(), size: *()) -> c_int
external "c" function GetModuleFileNameA(hmod: *(), buffer: *(), size: integer) -> c_int
external "c" function GetTickCount64() -> integer
external "c" function QueryPerformanceCounter(counter: *()) -> c_int
external "c" function QueryPerformanceFrequency(frequency: *()) -> c_int
external "c" function GetCurrentThreadId() -> c_int
external "c" function _spawnvp(mode: c_int, program: string, arguments: *()) -> integer

// c_setmode switches a CRT file descriptor between text (default) and binary.
// 0x8000 is _O_BINARY; fd 1 is stdout.  Without this, println's putchar writes
// CRLF on Windows.
export function c_setmode(fd: integer, mode: integer) -> integer {
    return _setmode(fd as c_int, mode as c_int) as integer
}

// c_environment_block returns the environment as a double-NUL-terminated block
// of "NAME=VALUE" C strings, terminated by an empty string.  The caller must
// pass it back to c_free_environment_block.
export function c_environment_block() -> *() {
    return GetEnvironmentStringsA()
}

export function c_free_environment_block(block: *()) -> integer {
    return FreeEnvironmentStringsA(block) as integer
}

// c_computer_name / c_user_name write a NUL-terminated name into `buffer`
// and return 1 on success, 0 on failure.  `size` points at a 4-byte DWORD
// holding the buffer capacity (in chars); a class with one `integer` field is
// the portable way to pass it.
export function c_computer_name(buffer: *(), size: *()) -> integer {
    return GetComputerNameA(buffer, size) as integer
}

export function c_user_name(buffer: *(), size: *()) -> integer {
    return GetUserNameA(buffer, size) as integer
}

// c_module_file_name fills `buffer` with the running executable's path and
// returns its length in bytes (0 on failure).
export function c_module_file_name(buffer: *(), size: integer) -> integer {
    return GetModuleFileNameA(null, buffer, size) as integer
}

export function c_tick_count() -> integer {
    return GetTickCount64()
}

// c_performance_counter / c_performance_frequency write an 8-byte counter and
// return 1 on success.  counter * 1000 / frequency is milliseconds; it is a
// far finer clock than c_tick_count.
export function c_performance_counter(counter: *()) -> integer {
    return QueryPerformanceCounter(counter) as integer
}

export function c_performance_frequency(frequency: *()) -> integer {
    return QueryPerformanceFrequency(frequency) as integer
}

export function c_thread_id() -> integer {
    return GetCurrentThreadId() as integer
}

// c_spawn runs `program` with a NULL-terminated array of C-string pointers in
// `arguments` (element 0 is conventionally the program name).  mode 0 is
// _P_WAIT: it waits and returns the exit status.
export function c_spawn(program: string, arguments: *()) -> integer {
    return _spawnvp(0 as c_int, program, arguments)
}

// ---- raw file descriptors ---------------------------------------------------
//
// The CRT descriptor layer is the only way to redirect a child's standard
// handles: `_pipe` makes a pipe, `_dup` saves a handle, `_dup2` makes one
// descriptor alias another (so a child spawned next inherits the redirect),
// and `_read`/`_write` move bytes without a FILE*.

external "c" function _pipe(fds: *(), size: integer, mode: c_int) -> c_int
external "c" function _dup(fd: c_int) -> c_int
external "c" function _dup2(src: c_int, dst: c_int) -> c_int
external "c" function _read(fd: c_int, buffer: *(), count: c_int) -> c_int
external "c" function _write(fd: c_int, buffer: *(), count: c_int) -> c_int
external "c" function _close(fd: c_int) -> c_int

// c_pipe writes the read and write descriptors into `holder` (an 8-byte
// out-parameter, e.g. a class with one `integer` field) and returns 0 on
// success.  Read them back as `holder & 0xFFFFFFFF` and
// `(holder >> 32) & 0xFFFFFFFF`.
export function c_pipe(holder: *(), size: integer) -> integer {
    return _pipe(holder, size, 0 as c_int) as integer
}

export function c_dup(fd: integer) -> integer {
    return _dup(fd as c_int) as integer
}

export function c_dup2(src: integer, dst: integer) -> integer {
    return _dup2(src as c_int, dst as c_int) as integer
}

export function c_read_fd(fd: integer, buffer: *(), count: integer) -> integer {
    return _read(fd as c_int, buffer, count as c_int) as integer
}

export function c_write_fd(fd: integer, buffer: *(), count: integer) -> integer {
    return _write(fd as c_int, buffer, count as c_int) as integer
}

export function c_close_fd(fd: integer) -> integer {
    return _close(fd as c_int) as integer
}

// ---- richer file and directory control --------------------------------------
//
// The `stat`/`access` group above is enough for reads and existence checks.
// These add the operations Go's `os` package exposes that libc does not:
// attribute inspection, atomic rename, copy, directory creation, working
// directory sets and descriptor-level truncation/commit.

external "c" function GetFileAttributesA(path: string) -> c_int
external "c" function SetFileAttributesA(path: string, attributes: integer) -> c_int
external "c" function MoveFileExA(from_path: string, to_path: string, flags: integer) -> c_int
external "c" function CopyFileA(from_path: string, to_path: string, fail_if_exists: c_int) -> c_int
external "c" function CreateDirectoryA(path: string, security: *()) -> c_int
external "c" function RemoveDirectoryA(path: string) -> c_int
external "c" function DeleteFileA(path: string) -> c_int
external "c" function GetCurrentDirectoryA(size: integer, buffer: *()) -> integer
external "c" function SetCurrentDirectoryA(path: string) -> c_int
external "c" function GetDriveTypeA(root: string) -> c_int
external "c" function _fullpath(buffer: *(), path: string, size: integer) -> *()
external "c" function _chsize_s(fd: c_int, size: integer) -> c_int
external "c" function _commit(fd: c_int) -> c_int
external "c" function _open(path: string, flags: c_int, mode: c_int) -> c_int
external "c" function _lseeki64(fd: c_int, offset: integer, whence: c_int) -> integer
external "c" function _get_osfhandle(fd: c_int) -> integer
external "c" function GetFileTime(handle: *(), creation: *(), access: *(), write: *()) -> c_int
external "c" function _utime64(path: string, times: *()) -> c_int
external "c" function CreateSymbolicLinkA(link: string, target: string, flags: integer) -> c_int

// c_file_attributes returns the WIN32 file attribute bits, or -1 when the path
// does not exist.  FILE_ATTRIBUTE_DIRECTORY is 0x10, REPARSE_POINT 0x400.
export function c_file_attributes(path: string) -> integer {
    return GetFileAttributesA(path) as integer
}

export function c_set_file_attributes(path: string, attributes: integer) -> integer {
    if (SetFileAttributesA(path, attributes) as integer) != 0 { return 0 }
    return -1
}

// c_move_file renames/relocates.  flags 0x8 is MOVEFILE_REPLACE_EXISTING, the
// combination Go's os.Rename uses to get rename(2) semantics.
export function c_move_file(from_path: string, to_path: string, flags: integer) -> integer {
    if (MoveFileExA(from_path, to_path, flags) as integer) != 0 { return 0 }
    return -1
}

export function c_copy_file(from_path: string, to_path: string, fail_if_exists: integer) -> integer {
    if (CopyFileA(from_path, to_path, fail_if_exists as c_int) as integer) != 0 { return 0 }
    return -1
}

export function c_create_directory(path: string) -> integer {
    if (CreateDirectoryA(path, null) as integer) != 0 { return 0 }
    return -1
}

export function c_remove_directory(path: string) -> integer {
    if (RemoveDirectoryA(path) as integer) != 0 { return 0 }
    return -1
}

export function c_delete_file(path: string) -> integer {
    if (DeleteFileA(path) as integer) != 0 { return 0 }
    return -1
}

export function c_current_directory(buffer: *(), size: integer) -> integer {
    return GetCurrentDirectoryA(size, buffer) as integer
}

export function c_set_current_directory(path: string) -> integer {
    if (SetCurrentDirectoryA(path) as integer) != 0 { return 0 }
    return -1
}

// c_drive_type: 2 removable, 3 fixed, 4 remote, 5 CD-ROM, 6 RAM disk.
export function c_drive_type(root: string) -> integer {
    return GetDriveTypeA(root) as integer
}

export function c_absolute_path(buffer: *(), path: string, size: integer) -> *() {
    return _fullpath(buffer, path, size)
}

export function c_truncate_fd(fd: integer, size: integer) -> integer {
    return _chsize_s(fd as c_int, size) as integer
}

export function c_commit_fd(fd: integer) -> integer {
    return _commit(fd as c_int) as integer
}

// c_open_fd opens a descriptor with CRT flags: _O_RDONLY 0, _O_WRONLY 1,
// _O_RDWR 2, _O_APPEND 8, _O_CREAT 0x100, _O_TRUNC 0x200, _O_EXCL 0x400,
// _O_BINARY 0x8000.  mode supplies permission bits when creating.
export function c_open_fd(path: string, flags: integer, mode: integer) -> integer {
    return _open(path, flags as c_int, mode as c_int) as integer
}

// c_seek_fd moves a descriptor's position; whence 0 = set, 1 = current,
// 2 = end.  It returns the new offset or -1.
export function c_seek_fd(fd: integer, offset: integer, whence: integer) -> integer {
    return _lseeki64(fd as c_int, offset, whence as c_int)
}

export function c_os_handle(fd: integer) -> integer {
    return _get_osfhandle(fd as c_int)
}

// c_file_time writes the three 8-byte FILETIME values (100 ns since 1601-01-01)
// through `holder` (three consecutive integers) and returns nonzero on success.
export function c_file_time(handle: integer, holder: *()) -> integer {
    return GetFileTime(handle as *(), holder, ((holder as integer) + 8) as *(), ((holder as integer) + 16) as *()) as integer
}

// c_set_file_time writes access and write times from a two-integer holder
// (second, usec since the Unix epoch) and returns 0 on success.
export function c_set_file_time(path: string, holder: *()) -> integer {
    return _utime64(path, holder) as integer
}

export function c_create_symlink(link: string, target: string, directory: integer) -> integer {
    if (CreateSymbolicLinkA(link, target, directory) as integer) != 0 { return 0 }
    return -1
}
