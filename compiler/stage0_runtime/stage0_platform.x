// X stage0 runtime core prototype: thin platform FFI bridge (module stage0_platform)
//
// BOOTSTRAP BRIDGE NOTICE
// -----------------------
// This prototype does NOT implement the final self-hosting platform layer.
// It deliberately borrows the current compiler's C ABI FFI bridge primitives
// (`_runtime_ffi_load/lookup/call0..7`, `_runtime_mem_alloc/alloc_cstr/
// alloc_wstr/free/read/read_cstr/read_wstr/write_cstr`), the legacy
// `_runtime_bytes_get` used only to decode fixed-size bytes from OS struct
// memory, one x86-64 naked asm helper for the 10-argument CreateProcessW call,
// and a tiny inline asm store for the endianness probe.  None of the
// 45 platform primitives (`_runtime_fs_*`, `_runtime_io_*`, `_runtime_os_*`,
// `_runtime_process_*`, `_runtime_time_*`) are called here.  Those bridge
// primitives are outside the 59-primitive self-hosting closure and must be
// replaced by stage0 syscall code (x86-64/AArch64) or a stage0-owned OS
// shim in the next phases.  See doc/x-stage0-runtime-core.md.
//
// Data crossing the prototype ABI is a plain X `[integer]` byte list (the
// provisional form of the stage0 Bytes buffer).  On Windows the prototype
// loads `ucrtbase.dll` for stdio/time, `kernel32.dll` for clocks/process/
// filesystem/OS queries, and `shell32.dll` for CommandLineToArgvW; on POSIX it
// dlopen()s the current process image (NULL) and looks up libc symbols.  The
// POSIX branch is implemented for completeness but was not executed on the
// Windows development host; the Windows branch is tested by
// stage0_runtime_selftest.x.
//
// Known prototype downgrades (documented in doc/x-stage0-runtime-core.md):
//   - io handles use a 512-slot table (1..3 standard streams, files from 4)
//     backed by libc `FILE *`; sockets/pipes/PTY handle kinds are absent.
//   - process.run uses single-threaded CreateProcessW pipes with PeekNamedPipe
//     polling instead of the runtime's two reader threads; stdin is fully
//     written before output is drained, matching the runtime's ordering, so
//     very large interactive stdin/output patterns are not supported.
//   - fs.metadata reports mtime at whole-second precision (stat `st_mtime`).
//   - Windows error messages come from FormatMessageA; POSIX stat/dirent field
//     offsets assume Linux x86-64 and are untested.

module stage0_platform

record Stage0FileHandle {
    used: boolean,
    owned: boolean,
    closed: boolean,
    standard: boolean,
    fp: integer,
}

// Raw spawned-process handle table entry (Stage0ProcessHandle).  `pid` is the
// child process id; on Windows `process`/`thread` are HANDLEs, `job` is an
// optional job object when the child was spawned suspended in a new group,
// and `in_w`/`out_r`/`err_r` are pipe endpoint handles.  On POSIX the three
// pipe fields are file descriptors (-1 when absent), `process`/`thread`/`job`
// stay 0.
record Stage0ProcessHandle {
    used: boolean,
    new_group: boolean,
    pid: integer,
    process: integer,
    thread: integer,
    job: integer,
    in_w: integer,
    out_r: integer,
    err_r: integer,
    stdin_open: boolean,
    stdout_open: boolean,
    stderr_open: boolean,
    exited: boolean,
    exit_kind: integer,
    exit_code: integer,
    suspended: boolean,
}

constant STAGE0_PLATFORM_PROCESS_CAPACITY = 64
constant STAGE0_PLATFORM_PROCESS_TABLE: [Stage0ProcessHandle] = [
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false),
    Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false)
]
constant STAGE0_PLATFORM_ERROR_PIPE_CLOSED = 232
constant STAGE0_PLATFORM_ERROR_BROKEN_PIPE_WRITE = 109
constant STAGE0_PLATFORM_HANDLE_FLAG_INHERIT_MASK = 1
constant STAGE0_PLATFORM_CREATE_SUSPENDED = 4
constant STAGE0_PLATFORM_CREATE_NEW_PROCESS_GROUP = 512
constant STAGE0_PLATFORM_RAW_STARTF_USESTDHANDLES = 256

record Stage0PlatformState {
    initialized: boolean,
    init_status: integer,
    init_message: string,
    is_windows: boolean,
    libc: integer,
    kernel: integer,
    shell32: integer,
    opener: integer,
    closer: integer,
    getc_fn: integer,
    putc_fn: integer,
    flush_fn: integer,
    remove_fn: integer,
    rename_fn: integer,
    mkdir_fn: integer,
    rmdir_fn: integer,
    access_fn: integer,
    wall_fn: integer,
    tick_fn: integer,
    sleep_fn: integer,
    pid_fn: integer,
    cpu_fn: integer,
    temp_path_fn: integer,
    getenv_fn: integer,
    handle_ready: boolean,
    handles: [Stage0FileHandle],
    stat_fn: integer,
    find_first_fn: integer,
    find_next_fn: integer,
    find_close_fn: integer,
    errno_fn: integer,
    strerror_fn: integer,
    feof_fn: integer,
    ferror_fn: integer,
    clearerr_fn: integer,
    seek_fn: integer,
    tell_fn: integer,
    ungetc_fn: integer,
    stdio_fn: integer,
    fileno_fn: integer,
    setmode_fn: integer,
    stdin_ptr: integer,
    stdout_ptr: integer,
    stderr_ptr: integer,
    exit_fn: integer,
    system_fn: integer,
    local_time_fn: integer,
    tz_fn: integer,
    get_last_error_fn: integer,
    format_message_fn: integer,
    get_cmdline_fn: integer,
    argv_fn: integer,
    local_free_fn: integer,
    get_env_w_fn: integer,
    set_env_w_fn: integer,
    get_cwd_fn: integer,
    set_cwd_fn: integer,
    module_file_fn: integer,
    sysinfo_fn: integer,
    pipe_fn: integer,
    set_handle_info_fn: integer,
    read_file_fn: integer,
    write_file_fn: integer,
    peek_pipe_fn: integer,
    create_process_fn: integer,
    wait_fn: integer,
    get_exit_fn: integer,
    close_fn: integer,
    setenv_fn: integer,
    unsetenv_fn: integer,
    readlink_fn: integer,
    uname_fn: integer,
    opendir_fn: integer,
    readdir_fn: integer,
    closedir_fn: integer,
    utc_time_fn: integer,
    resume_thread_fn: integer,
    suspend_thread_fn: integer,
    terminate_process_fn: integer,
    create_job_fn: integer,
    open_process_fn: integer,
    create_toolhelp_fn: integer,
    process32_first_fn: integer,
    process32_next_fn: integer,
    gmtime_fn: integer,
    dup_fn: integer,
    write_fn: integer,
    read_fn: integer,
    close_fd_fn: integer,
    setsid_fn: integer,
    dup2_fn: integer,
    fork_fn: integer,
    execvp_fn: integer,
    waitpid_fn: integer,
    kill_fn: integer,
    setpgid_fn: integer,
    pipe_fn_posix: integer,
    socket_fn: integer,
    fdopen_fn: integer,
}

constant STAGE0_PLATFORM_STATE: [Stage0PlatformState] = [
    Stage0PlatformState(
        initialized: false,
        init_status: 0,
        init_message: "",
        is_windows: false,
        libc: 0,
        kernel: 0,
        shell32: 0,
        opener: 0,
        closer: 0,
        getc_fn: 0,
        putc_fn: 0,
        flush_fn: 0,
        remove_fn: 0,
        rename_fn: 0,
        mkdir_fn: 0,
        rmdir_fn: 0,
        access_fn: 0,
        wall_fn: 0,
        tick_fn: 0,
        sleep_fn: 0,
        pid_fn: 0,
        cpu_fn: 0,
        temp_path_fn: 0,
        getenv_fn: 0,
        handle_ready: false,
        handles: [],
        stat_fn: 0,
        find_first_fn: 0,
        find_next_fn: 0,
        find_close_fn: 0,
        errno_fn: 0,
        strerror_fn: 0,
        feof_fn: 0,
        ferror_fn: 0,
        clearerr_fn: 0,
        seek_fn: 0,
        tell_fn: 0,
        ungetc_fn: 0,
        stdio_fn: 0,
        fileno_fn: 0,
        setmode_fn: 0,
        stdin_ptr: 0,
        stdout_ptr: 0,
        stderr_ptr: 0,
        exit_fn: 0,
        system_fn: 0,
        local_time_fn: 0,
        tz_fn: 0,
        get_last_error_fn: 0,
        format_message_fn: 0,
        get_cmdline_fn: 0,
        argv_fn: 0,
        local_free_fn: 0,
        get_env_w_fn: 0,
        set_env_w_fn: 0,
        get_cwd_fn: 0,
        set_cwd_fn: 0,
        module_file_fn: 0,
        sysinfo_fn: 0,
        pipe_fn: 0,
        set_handle_info_fn: 0,
        read_file_fn: 0,
        write_file_fn: 0,
        peek_pipe_fn: 0,
        create_process_fn: 0,
        wait_fn: 0,
        get_exit_fn: 0,
        close_fn: 0,
        setenv_fn: 0,
        unsetenv_fn: 0,
        readlink_fn: 0,
        uname_fn: 0,
        opendir_fn: 0,
        readdir_fn: 0,
        closedir_fn: 0,
        utc_time_fn: 0,
        resume_thread_fn: 0,
        suspend_thread_fn: 0,
        terminate_process_fn: 0,
        create_job_fn: 0,
        open_process_fn: 0,
        create_toolhelp_fn: 0,
        process32_first_fn: 0,
        process32_next_fn: 0,
        gmtime_fn: 0,
        dup_fn: 0,
        write_fn: 0,
        read_fn: 0,
        close_fd_fn: 0,
        setsid_fn: 0,
        dup2_fn: 0,
        fork_fn: 0,
        execvp_fn: 0,
        waitpid_fn: 0,
        kill_fn: 0,
        setpgid_fn: 0,
        pipe_fn_posix: 0,
        socket_fn: 0,
        fdopen_fn: 0)
]

constant STAGE0_PLATFORM_ALL_PROCESSOR_GROUPS = 65535
constant STAGE0_PLATFORM_SC_NPROCESSORS_ONLN_LINUX = 84
constant STAGE0_PLATFORM_CLOCK_REALTIME = 0
constant STAGE0_PLATFORM_CLOCK_MONOTONIC_LINUX = 1
constant STAGE0_PLATFORM_FILETIME_UNIX_EPOCH = 116444736000000000
constant STAGE0_PLATFORM_INT32_MASK = 4294967295
constant STAGE0_PLATFORM_HANDLE_CAPACITY = 512
constant STAGE0_PLATFORM_O_BINARY = 32768
constant STAGE0_PLATFORM_FILE_ATTRIBUTE_DIRECTORY = 16
constant STAGE0_PLATFORM_S_IFREG = 32768
constant STAGE0_PLATFORM_S_IFDIR = 16384
constant STAGE0_PLATFORM_STARTF_USESTDHANDLES = 256
constant STAGE0_PLATFORM_HANDLE_FLAG_INHERIT = 1
constant STAGE0_PLATFORM_ERROR_NO_MORE_FILES = 18
constant STAGE0_PLATFORM_ERROR_BROKEN_PIPE = 109
constant STAGE0_PLATFORM_ERROR_ENVVAR_NOT_FOUND = 203
constant STAGE0_PLATFORM_TIME_ZONE_ID_DAYLIGHT = 2
constant STAGE0_PLATFORM_WAIT_INFINITE = 4294967295

// Windows x64 helper for Win32 APIs with more than eight arguments
// (currently only CreateProcessW).  The C runtime uses WINFUNCTYPE for this;
// the bootstrap prototype cannot synthesize a callback, so this naked stub
// reshuffles the MS x64 ABI arguments into the callee's home space and stack
// slots.  It does not touch target _r2 and is Windows x64 only.
naked function stage0_platform_win_raw_call10(target: integer, a1: integer, a2: integer, a3: integer, a4: integer, a5: integer, a6: integer, a7: integer, a8: integer, a9: integer, a10: integer) -> integer {
    naked_asm(`movq %rcx, %r10
    movq %rdx, %rcx
    movq %r8, %rdx
    movq %r9, %r8
    movq 40(%rsp), %r9
    subq $88, %rsp
    movq 136(%rsp), %rax
    movq %rax, 32(%rsp)
    movq 144(%rsp), %rax
    movq %rax, 40(%rsp)
    movq 152(%rsp), %rax
    movq %rax, 48(%rsp)
    movq 160(%rsp), %rax
    movq %rax, 56(%rsp)
    movq 168(%rsp), %rax
    movq %rax, 64(%rsp)
    movq 176(%rsp), %rax
    movq %rax, 72(%rsp)
    call *%r10
    addq $88, %rsp
    ret`)
}

function stage0_platform_require(mutable state: Stage0PlatformState, lib: integer, symbol: string) -> integer {
    let (status, payload) = _runtime_ffi_lookup(lib, symbol)
    if status != 0 then {
        state.init_status = 7
        state.init_message = "stage0_platform: missing FFI symbol " + symbol + ": " + payload
        return 0
    }
    return payload
}

// ---- bootstrap memory/byte helpers ----------------------------------------

function stage0_platform_is_minus_one(value: integer) -> boolean {
    return (value & STAGE0_PLATFORM_INT32_MASK) == STAGE0_PLATFORM_INT32_MASK
}

function stage0_platform_raw_u64(pointer: integer) -> integer {
    let raw = _runtime_mem_read(pointer, 8)
    let mutable index = 0
    let mutable total = 0
    let mutable weight = 1
    while index < 8 {
        total += _runtime_bytes_get(raw, index) * weight
        if index < 7 then {
            weight = weight * 256
        }
        index += 1
    }
    return total
}

function stage0_platform_raw_u32(pointer: integer) -> integer {
    let raw = _runtime_mem_read(pointer, 4)
    let b0 = _runtime_bytes_get(raw, 0)
    let b1 = _runtime_bytes_get(raw, 1)
    let b2 = _runtime_bytes_get(raw, 2)
    let b3 = _runtime_bytes_get(raw, 3)
    return b0 + b1 * 256 + b2 * 65536 + b3 * 16777216
}

function stage0_platform_raw_i32(pointer: integer) -> integer {
    let value = stage0_platform_raw_u32(pointer)
    if value >= 2147483648 then {
        return value - 4294967296
    }
    return value
}

function stage0_platform_write_u32(pointer: integer, value: integer) {
    let mutable builder = new_string_builder()
    let mutable index = 0
    while index < 4 {
        builder.append_byte((value >> (index * 8)) & 255)
        index += 1
    }
    _runtime_mem_write_cstr(pointer, builder.to_string())
}

function stage0_platform_write_u64(pointer: integer, value: integer) {
    let mutable builder = new_string_builder()
    let mutable index = 0
    while index < 8 {
        builder.append_byte((value >> (index * 8)) & 255)
        index += 1
    }
    _runtime_mem_write_cstr(pointer, builder.to_string())
}

function stage0_platform_append_raw(mutable out: [integer], pointer: integer, length: integer) {
    if length <= 0 then {
        return
    }
    let raw = _runtime_mem_read(pointer, length)
    let mutable index = 0
    while index < length {
        out.push(_runtime_bytes_get(raw, index) & 255)
        index += 1
    }
}

function stage0_platform_utf8_from_bytes(data: [integer], start: integer, stop: integer) -> string {
    let mutable builder = new_string_builder()
    let mutable index = start
    while index < stop {
        let b0 = data[index] & 255
        if b0 == 0 then {
            index += 1
        } else if b0 < 128 then {
            let mutable cp = b0
            builder.append_char(cp as character)
            index += 1
        } else if (b0 & 224) == 192 and index + 1 < stop then {
            let b1 = data[index + 1] & 255
            let mutable cp = ((b0 & 31) << 6) | (b1 & 63)
            builder.append_char(cp as character)
            index += 2
        } else if (b0 & 240) == 224 and index + 2 < stop then {
            let b1 = data[index + 1] & 255
            let b2 = data[index + 2] & 255
            let mutable cp = ((b0 & 15) << 12) | ((b1 & 63) << 6) | (b2 & 63)
            builder.append_char(cp as character)
            index += 3
        } else if (b0 & 248) == 240 and index + 3 < stop then {
            let b1 = data[index + 1] & 255
            let b2 = data[index + 2] & 255
            let b3 = data[index + 3] & 255
            let mutable cp = ((b0 & 7) << 18) | ((b1 & 63) << 12) | ((b2 & 63) << 6) | (b3 & 63)
            builder.append_char(cp as character)
            index += 4
        } else {
            index += 1
        }
    }
    return builder.to_string()
}

function stage0_platform_pointer_bits() -> integer {
    let probe = _runtime_mem_alloc(1)
    let mutable bits = 32
    if probe > 4294967295 then {
        bits = 64
    }
    _runtime_mem_free(probe)
    return bits
}

function stage0_platform_native_store_u32(pointer: integer, value: integer) {
    asm(`movl %k1, (%0)`, inputs: [["r", pointer], ["r", value]], clobbers: ["memory"])
}

function stage0_platform_endian_probe() -> string {
    let buffer = _runtime_mem_alloc(8)
    stage0_platform_native_store_u32(buffer, 16909060)
    let raw = _runtime_mem_read(buffer, 1)
    let first = _runtime_bytes_get(raw, 0) & 255
    _runtime_mem_free(buffer)
    if first == 4 then {
        return "little"
    }
    if first == 1 then {
        return "big"
    }
    return "unknown"
}

function stage0_platform_status_from_errno(code: integer) -> integer {
    if code == 2 then { return 1 }
    if code == 13 or code == 1 then { return 2 }
    if code == 17 then { return 3 }
    if code == 22 then { return 4 }
    if code == 34 then { return 6 }
    if code == 40 then { return 7 }
    if code == 4 then { return 8 }
    if code == 11 or code == 140 then { return 9 }
    return 10
}

function stage0_platform_status_from_winerror(code: integer) -> integer {
    if code == 2 or code == 3 or code == 15 then { return 1 }
    if code == 5 or code == 1314 then { return 2 }
    if code == 80 or code == 183 then { return 3 }
    if code == 123 or code == 87 then { return 4 }
    if code == 122 or code == 234 then { return 6 }
    if code == 50 or code == 120 then { return 7 }
    return 10
}

function stage0_platform_capture_errno() -> integer {
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if state.errno_fn == 0 then {
        return 0
    }
    let pointer = _runtime_ffi_call0(state.errno_fn)
    if pointer == 0 then {
        return 0
    }
    return stage0_platform_raw_u32(pointer)
}

function stage0_platform_strerror_text(code: integer) -> string {
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if state.strerror_fn == 0 then {
        return "error " + string(code)
    }
    let pointer = _runtime_ffi_call1(state.strerror_fn, code)
    if pointer == 0 then {
        return "error " + string(code)
    }
    return _runtime_mem_read_cstr(pointer)
}

function stage0_platform_last_error() -> integer {
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if state.get_last_error_fn == 0 then {
        return 0
    }
    return _runtime_ffi_call0(state.get_last_error_fn) & STAGE0_PLATFORM_INT32_MASK
}

function stage0_platform_windows_error_message(code: integer) -> string {
    if code == 0 then {
        return ""
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if state.format_message_fn == 0 then {
        return "windows error " + string(code)
    }
    let buffer = _runtime_mem_alloc(1024)
    let n = _runtime_ffi_call7(state.format_message_fn, 0x1200, 0, code, 0, buffer, 1024, 0)
    let mutable text = "windows error " + string(code)
    if n > 0 then {
        text = _runtime_mem_read_cstr(buffer)
    }
    _runtime_mem_free(buffer)
    return text
}

// ---- handle table ----------------------------------------------------------

function stage0_platform_handles_init() {
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if state.handle_ready then {
        return
    }
    let mutable slots: [Stage0FileHandle] = []
    let mutable index = 0
    while index < STAGE0_PLATFORM_HANDLE_CAPACITY {
        slots.push(Stage0FileHandle(used: false, owned: false, closed: false, standard: false, fp: 0))
        index += 1
    }
    let mutable stdin_slot = slots[0]
    stdin_slot.used = true
    stdin_slot.standard = true
    stdin_slot.fp = state.stdin_ptr
    let mutable stdout_slot = slots[1]
    stdout_slot.used = true
    stdout_slot.standard = true
    stdout_slot.fp = state.stdout_ptr
    let mutable stderr_slot = slots[2]
    stderr_slot.used = true
    stderr_slot.standard = true
    stderr_slot.fp = state.stderr_ptr
    state.handles = slots
    state.handle_ready = true
}

function stage0_platform_handle_fp_any(handle: integer) -> integer {
    if handle < 1 or handle > STAGE0_PLATFORM_HANDLE_CAPACITY then {
        return 0
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if not state.handle_ready then {
        return 0
    }
    let slot = state.handles[handle - 1]
    if not slot.used then {
        return 0
    }
    return slot.fp
}

function stage0_platform_handle_fp(handle: integer) -> integer {
    if handle < 1 or handle > STAGE0_PLATFORM_HANDLE_CAPACITY then {
        return 0
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if not state.handle_ready then {
        return 0
    }
    let slot = state.handles[handle - 1]
    if not slot.used or slot.closed then {
        return 0
    }
    return slot.fp
}

function stage0_platform_handle_allocate(fp: integer) -> integer {
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if not state.handle_ready then {
        return 0
    }
    let mutable index = 3
    while index < STAGE0_PLATFORM_HANDLE_CAPACITY {
        let slot = state.handles[index]
        if not slot.used then {
            let mutable target = state.handles[index]
            target.used = true
            target.owned = true
            target.closed = false
            target.standard = false
            target.fp = fp
            return index + 1
        }
        index += 1
    }
    return 0
}

function stage0_platform_native_alloc(text: string) -> integer {
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if state.is_windows then {
        return _runtime_mem_alloc_wstr(text)
    }
    return _runtime_mem_alloc_cstr(text)
}

function stage0_platform_native_free(pointer: integer) {
    _runtime_mem_free(pointer)
}

function stage0_platform_open_native(path: string, mode: string) -> integer {
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let native_path = stage0_platform_native_alloc(path)
    let native_mode = stage0_platform_native_alloc(mode)
    let handle = _runtime_ffi_call2(state.opener, native_path, native_mode)
    stage0_platform_native_free(native_path)
    stage0_platform_native_free(native_mode)
    return handle
}

// ---- initialization --------------------------------------------------------

function stage0_platform_init() -> (integer, string) {
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if state.initialized then {
        return (state.init_status, state.init_message)
    }
    state.initialized = true

    let (kst, kpayload) = _runtime_ffi_load("kernel32.dll")
    if kst == 0 then {
        state.is_windows = true
        state.kernel = kpayload
        let (ust, upayload) = _runtime_ffi_load("ucrtbase.dll")
        if ust != 0 then {
            state.init_status = ust
            state.init_message = upayload
            return (ust, upayload)
        }
        state.libc = upayload

        state.opener = stage0_platform_require(state, state.libc, "_wfopen")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.closer = stage0_platform_require(state, state.libc, "fclose")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.getc_fn = stage0_platform_require(state, state.libc, "fgetc")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.putc_fn = stage0_platform_require(state, state.libc, "fputc")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.flush_fn = stage0_platform_require(state, state.libc, "fflush")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.remove_fn = stage0_platform_require(state, state.libc, "_wremove")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.rename_fn = stage0_platform_require(state, state.libc, "_wrename")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.mkdir_fn = stage0_platform_require(state, state.libc, "_wmkdir")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.rmdir_fn = stage0_platform_require(state, state.libc, "_wrmdir")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.access_fn = stage0_platform_require(state, state.libc, "_waccess")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.stat_fn = stage0_platform_require(state, state.libc, "_wstat64")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.errno_fn = stage0_platform_require(state, state.libc, "_errno")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.strerror_fn = stage0_platform_require(state, state.libc, "strerror")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.feof_fn = stage0_platform_require(state, state.libc, "feof")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.ferror_fn = stage0_platform_require(state, state.libc, "ferror")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.clearerr_fn = stage0_platform_require(state, state.libc, "clearerr")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.seek_fn = stage0_platform_require(state, state.libc, "fseek")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.tell_fn = stage0_platform_require(state, state.libc, "ftell")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.ungetc_fn = stage0_platform_require(state, state.libc, "ungetc")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.local_time_fn = stage0_platform_require(state, state.libc, "_localtime64_s")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.stdio_fn = stage0_platform_require(state, state.libc, "__acrt_iob_func")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.fileno_fn = stage0_platform_require(state, state.libc, "_fileno")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.setmode_fn = stage0_platform_require(state, state.libc, "_setmode")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.exit_fn = stage0_platform_require(state, state.libc, "exit")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.system_fn = stage0_platform_require(state, state.libc, "_wsystem")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }

        state.wall_fn = stage0_platform_require(state, state.kernel, "GetSystemTimePreciseAsFileTime")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.tick_fn = stage0_platform_require(state, state.kernel, "GetTickCount64")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.sleep_fn = stage0_platform_require(state, state.kernel, "Sleep")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.pid_fn = stage0_platform_require(state, state.kernel, "GetCurrentProcessId")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.cpu_fn = stage0_platform_require(state, state.kernel, "GetActiveProcessorCount")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.temp_path_fn = stage0_platform_require(state, state.kernel, "GetTempPathW")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.get_last_error_fn = stage0_platform_require(state, state.kernel, "GetLastError")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.format_message_fn = stage0_platform_require(state, state.kernel, "FormatMessageA")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.get_cmdline_fn = stage0_platform_require(state, state.kernel, "GetCommandLineW")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.local_free_fn = stage0_platform_require(state, state.kernel, "LocalFree")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.get_env_w_fn = stage0_platform_require(state, state.kernel, "GetEnvironmentVariableW")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.set_env_w_fn = stage0_platform_require(state, state.kernel, "SetEnvironmentVariableW")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.get_cwd_fn = stage0_platform_require(state, state.kernel, "GetCurrentDirectoryW")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.set_cwd_fn = stage0_platform_require(state, state.kernel, "SetCurrentDirectoryW")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.module_file_fn = stage0_platform_require(state, state.kernel, "GetModuleFileNameW")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.sysinfo_fn = stage0_platform_require(state, state.kernel, "GetSystemInfo")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.find_first_fn = stage0_platform_require(state, state.kernel, "FindFirstFileW")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.find_next_fn = stage0_platform_require(state, state.kernel, "FindNextFileW")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.find_close_fn = stage0_platform_require(state, state.kernel, "FindClose")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.tz_fn = stage0_platform_require(state, state.kernel, "GetTimeZoneInformation")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.pipe_fn = stage0_platform_require(state, state.kernel, "CreatePipe")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.set_handle_info_fn = stage0_platform_require(state, state.kernel, "SetHandleInformation")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.read_file_fn = stage0_platform_require(state, state.kernel, "ReadFile")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.write_file_fn = stage0_platform_require(state, state.kernel, "WriteFile")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.peek_pipe_fn = stage0_platform_require(state, state.kernel, "PeekNamedPipe")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.create_process_fn = stage0_platform_require(state, state.kernel, "CreateProcessW")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.wait_fn = stage0_platform_require(state, state.kernel, "WaitForSingleObject")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.get_exit_fn = stage0_platform_require(state, state.kernel, "GetExitCodeProcess")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.close_fn = stage0_platform_require(state, state.kernel, "CloseHandle")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        // Additional Win32 symbols used by the Round 4 raw platform primitives
        // (time.utc_parts, process.spawn and the raw process handle family).
        state.gmtime_fn = stage0_platform_require(state, state.libc, "_gmtime64_s")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.resume_thread_fn = stage0_platform_require(state, state.kernel, "ResumeThread")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.suspend_thread_fn = stage0_platform_require(state, state.kernel, "SuspendThread")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.terminate_process_fn = stage0_platform_require(state, state.kernel, "TerminateProcess")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.create_job_fn = stage0_platform_require(state, state.kernel, "CreateJobObjectW")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.open_process_fn = stage0_platform_require(state, state.kernel, "OpenProcess")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.create_toolhelp_fn = stage0_platform_require(state, state.kernel, "CreateToolhelp32Snapshot")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.resume_thread_fn = stage0_platform_require(state, state.kernel, "ResumeThread")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.process32_first_fn = stage0_platform_require(state, state.kernel, "Process32FirstW")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.process32_next_fn = stage0_platform_require(state, state.kernel, "Process32NextW")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.dup_fn = stage0_platform_require(state, state.libc, "_dup")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.write_fn = stage0_platform_require(state, state.libc, "_write")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.read_fn = stage0_platform_require(state, state.libc, "_read")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.close_fd_fn = stage0_platform_require(state, state.libc, "_close")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        state.utc_time_fn = stage0_platform_require(state, state.libc, "_gmtime64_s")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }
        let (fdopen_st, fdopen_payload) = _runtime_ffi_lookup(state.libc, "_fdopen")
        if fdopen_st == 0 then { state.fdopen_fn = fdopen_payload }

        let (sst, spayload) = _runtime_ffi_load("shell32.dll")
        if sst != 0 then {
            state.init_status = sst
            state.init_message = spayload
            return (sst, spayload)
        }
        state.shell32 = spayload
        state.argv_fn = stage0_platform_require(state, state.shell32, "CommandLineToArgvW")
        if state.init_status != 0 then { return (state.init_status, state.init_message) }

        state.stdin_ptr = _runtime_ffi_call1(state.stdio_fn, 0)
        state.stdout_ptr = _runtime_ffi_call1(state.stdio_fn, 1)
        state.stderr_ptr = _runtime_ffi_call1(state.stdio_fn, 2)
        if state.stdin_ptr != 0 then {
            let fd = _runtime_ffi_call1(state.fileno_fn, state.stdin_ptr)
            let _ = _runtime_ffi_call2(state.setmode_fn, fd, STAGE0_PLATFORM_O_BINARY)
        }
        if state.stdout_ptr != 0 then {
            let fd = _runtime_ffi_call1(state.fileno_fn, state.stdout_ptr)
            let _ = _runtime_ffi_call2(state.setmode_fn, fd, STAGE0_PLATFORM_O_BINARY)
        }
        if state.stderr_ptr != 0 then {
            let fd = _runtime_ffi_call1(state.fileno_fn, state.stderr_ptr)
            let _ = _runtime_ffi_call2(state.setmode_fn, fd, STAGE0_PLATFORM_O_BINARY)
        }

        stage0_platform_handles_init()
        state.init_status = 0
        state.init_message = ""
        return (0, "")
    }

    // POSIX: dlopen(NULL) exposes symbols from the executable and its dynamic
    // dependencies (libc).  This branch is specified and kept compilable but
    // is not exercised on the Windows host used for this prototype.
    let (pst, ppayload) = _runtime_ffi_load("")
    if pst != 0 then {
        state.init_status = pst
        state.init_message = ppayload
        return (pst, ppayload)
    }
    state.is_windows = false
    state.kernel = 0
    state.libc = ppayload

    state.opener = stage0_platform_require(state, state.libc, "fopen")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.closer = stage0_platform_require(state, state.libc, "fclose")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.getc_fn = stage0_platform_require(state, state.libc, "fgetc")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.putc_fn = stage0_platform_require(state, state.libc, "fputc")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.flush_fn = stage0_platform_require(state, state.libc, "fflush")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.remove_fn = stage0_platform_require(state, state.libc, "remove")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.rename_fn = stage0_platform_require(state, state.libc, "rename")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.mkdir_fn = stage0_platform_require(state, state.libc, "mkdir")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.rmdir_fn = stage0_platform_require(state, state.libc, "rmdir")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.access_fn = stage0_platform_require(state, state.libc, "access")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.stat_fn = stage0_platform_require(state, state.libc, "stat")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.errno_fn = stage0_platform_require(state, state.libc, "__errno_location")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.strerror_fn = stage0_platform_require(state, state.libc, "strerror")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.feof_fn = stage0_platform_require(state, state.libc, "feof")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.ferror_fn = stage0_platform_require(state, state.libc, "ferror")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.clearerr_fn = stage0_platform_require(state, state.libc, "clearerr")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.seek_fn = stage0_platform_require(state, state.libc, "fseek")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.tell_fn = stage0_platform_require(state, state.libc, "ftell")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.ungetc_fn = stage0_platform_require(state, state.libc, "ungetc")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.local_time_fn = stage0_platform_require(state, state.libc, "localtime_r")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.exit_fn = stage0_platform_require(state, state.libc, "exit")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.system_fn = stage0_platform_require(state, state.libc, "system")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.setenv_fn = stage0_platform_require(state, state.libc, "setenv")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.unsetenv_fn = stage0_platform_require(state, state.libc, "unsetenv")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.readlink_fn = stage0_platform_require(state, state.libc, "readlink")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.uname_fn = stage0_platform_require(state, state.libc, "uname")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.opendir_fn = stage0_platform_require(state, state.libc, "opendir")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.readdir_fn = stage0_platform_require(state, state.libc, "readdir")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.closedir_fn = stage0_platform_require(state, state.libc, "closedir")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.utc_time_fn = stage0_platform_require(state, state.libc, "gmtime_r")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.dup_fn = stage0_platform_require(state, state.libc, "dup")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.write_fn = stage0_platform_require(state, state.libc, "write")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.read_fn = stage0_platform_require(state, state.libc, "read")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.close_fd_fn = stage0_platform_require(state, state.libc, "close")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.setsid_fn = stage0_platform_require(state, state.libc, "setsid")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.dup2_fn = stage0_platform_require(state, state.libc, "dup2")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.fork_fn = stage0_platform_require(state, state.libc, "fork")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.execvp_fn = stage0_platform_require(state, state.libc, "execvp")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.waitpid_fn = stage0_platform_require(state, state.libc, "waitpid")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.kill_fn = stage0_platform_require(state, state.libc, "kill")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.setpgid_fn = stage0_platform_require(state, state.libc, "setpgid")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.pipe_fn_posix = stage0_platform_require(state, state.libc, "pipe")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    let (fdopen_st, fdopen_payload) = _runtime_ffi_lookup(state.libc, "fdopen")
    if fdopen_st == 0 then { state.fdopen_fn = fdopen_payload }
    state.wall_fn = stage0_platform_require(state, state.libc, "clock_gettime")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.sleep_fn = stage0_platform_require(state, state.libc, "usleep")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.pid_fn = stage0_platform_require(state, state.libc, "getpid")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.cpu_fn = stage0_platform_require(state, state.libc, "sysconf")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.getenv_fn = stage0_platform_require(state, state.libc, "getenv")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.get_cwd_fn = stage0_platform_require(state, state.libc, "getcwd")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.set_cwd_fn = stage0_platform_require(state, state.libc, "chdir")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }

    let stdin_var = stage0_platform_require(state, state.libc, "stdin")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.stdin_ptr = stage0_platform_raw_u64(stdin_var)
    let stdout_var = stage0_platform_require(state, state.libc, "stdout")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.stdout_ptr = stage0_platform_raw_u64(stdout_var)
    let stderr_var = stage0_platform_require(state, state.libc, "stderr")
    if state.init_status != 0 then { return (state.init_status, state.init_message) }
    state.stderr_ptr = stage0_platform_raw_u64(stderr_var)

    stage0_platform_handles_init()
    state.init_status = 0
    state.init_message = ""
    return (0, "")
}

// ---- time -----------------------------------------------------------------

function stage0_platform_time_monotonic_ns() -> integer {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return 0
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if state.is_windows then {
        // Prototype resolution: GetTickCount64 milliseconds (1 ms granularity
        // on most systems), converted to nanoseconds.  The final stage0 layer
        // uses QueryPerformanceCounter or the native tick source directly.
        let ticks = _runtime_ffi_call0(state.tick_fn)
        return ticks * 1000000
    }
    let buffer = _runtime_mem_alloc(16)
    let rc = _runtime_ffi_call2(state.wall_fn, STAGE0_PLATFORM_CLOCK_MONOTONIC_LINUX, buffer)
    if rc != 0 then {
        _runtime_mem_free(buffer)
        return 0
    }
    let seconds = stage0_platform_raw_u64(buffer)
    let nanoseconds = stage0_platform_raw_u64(buffer + 8)
    _runtime_mem_free(buffer)
    return seconds * 1000000000 + nanoseconds
}

function stage0_platform_time_wall_ns() -> integer {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return 0
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if state.is_windows then {
        let buffer = _runtime_mem_alloc(8)
        _runtime_ffi_call1(state.wall_fn, buffer)
        let ticks = stage0_platform_raw_u64(buffer)
        _runtime_mem_free(buffer)
        return (ticks - STAGE0_PLATFORM_FILETIME_UNIX_EPOCH) * 100
    }
    let buffer = _runtime_mem_alloc(16)
    let rc = _runtime_ffi_call2(state.wall_fn, STAGE0_PLATFORM_CLOCK_REALTIME, buffer)
    if rc != 0 then {
        _runtime_mem_free(buffer)
        return 0
    }
    let seconds = stage0_platform_raw_u64(buffer)
    let nanoseconds = stage0_platform_raw_u64(buffer + 8)
    _runtime_mem_free(buffer)
    return seconds * 1000000000 + nanoseconds
}

function stage0_platform_time_sleep_ns(nanoseconds: integer) {
    if nanoseconds < 0 then {
        throw "time.sleep: duration must not be negative"
    }
    if nanoseconds > 0 then {
        let (status, message) = stage0_platform_init()
        if status == 0 then {
            let mutable state = STAGE0_PLATFORM_STATE[0]
            if state.is_windows then {
                let mutable milliseconds = (nanoseconds + 999999) / 1000000
                if milliseconds <= 0 then { milliseconds = 1 }
                if milliseconds > 2147483647 then { milliseconds = 2147483647 }
                _runtime_ffi_call1(state.sleep_fn, milliseconds)
            } else {
                // Prototype cap: usleep() takes a 32-bit microsecond count; the
                // final POSIX implementation loops nanosleep() on EINTR.
                let mutable microseconds = (nanoseconds + 999) / 1000
                if microseconds <= 0 then { microseconds = 1 }
                if microseconds > 1000000 then { microseconds = 1000000 }
                _runtime_ffi_call1(state.sleep_fn, microseconds)
            }
        }
    }
}

function stage0_platform_time_local_parts(seconds: integer) -> (integer, integer, integer, integer, integer, integer, integer) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        throw "time.local_parts: initialization failed"
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if state.is_windows then {
        let time_buf = _runtime_mem_alloc(16)
        let tm_buf = _runtime_mem_alloc(64)
        stage0_platform_write_u64(time_buf, seconds)
        let rc = _runtime_ffi_call2(state.local_time_fn, tm_buf, time_buf)
        _runtime_mem_free(time_buf)
        if rc != 0 then {
            _runtime_mem_free(tm_buf)
            throw "time.local_parts: time conversion failed"
        }
        let sec = stage0_platform_raw_i32(tm_buf + 0)
        let minute = stage0_platform_raw_i32(tm_buf + 4)
        let hour = stage0_platform_raw_i32(tm_buf + 8)
        let day = stage0_platform_raw_i32(tm_buf + 12)
        let month0 = stage0_platform_raw_i32(tm_buf + 16)
        let year0 = stage0_platform_raw_i32(tm_buf + 20)
        let isdst = stage0_platform_raw_i32(tm_buf + 32)
        _runtime_mem_free(tm_buf)

        let tz_buf = _runtime_mem_alloc(192)
        let tzid = _runtime_ffi_call1(state.tz_fn, tz_buf)
        let bias = stage0_platform_raw_i32(tz_buf + 0)
        let standard_bias = stage0_platform_raw_i32(tz_buf + 84)
        let daylight_bias = stage0_platform_raw_i32(tz_buf + 168)
        _runtime_mem_free(tz_buf)
        let mutable total_bias = bias + standard_bias
        if tzid == STAGE0_PLATFORM_TIME_ZONE_ID_DAYLIGHT then {
            total_bias = bias + daylight_bias
        }
        if isdst > 0 and tzid != STAGE0_PLATFORM_TIME_ZONE_ID_DAYLIGHT then {
            total_bias = bias + daylight_bias
        } else if isdst == 0 and tzid == STAGE0_PLATFORM_TIME_ZONE_ID_DAYLIGHT then {
            total_bias = bias + standard_bias
        }
        let offset_seconds = -total_bias * 60
        return (year0 + 1900, month0 + 1, day, hour, minute, sec, offset_seconds)
    }

    // POSIX: Linux x86-64 `struct tm` (sec..isdst at 0..32, tm_gmtoff long at
    // 40).  Not executed on the Windows prototype host.
    let time_buf = _runtime_mem_alloc(16)
    let tm_buf = _runtime_mem_alloc(96)
    stage0_platform_write_u64(time_buf, seconds)
    let tmptr = _runtime_ffi_call2(state.local_time_fn, time_buf, tm_buf)
    _runtime_mem_free(time_buf)
    if tmptr == 0 then {
        _runtime_mem_free(tm_buf)
        throw "time.local_parts: time conversion failed"
    }
    let sec = stage0_platform_raw_i32(tm_buf + 0)
    let minute = stage0_platform_raw_i32(tm_buf + 4)
    let hour = stage0_platform_raw_i32(tm_buf + 8)
    let day = stage0_platform_raw_i32(tm_buf + 12)
    let month0 = stage0_platform_raw_i32(tm_buf + 16)
    let year0 = stage0_platform_raw_i32(tm_buf + 20)
    let offset_seconds = stage0_platform_raw_u64(tm_buf + 40)
    _runtime_mem_free(tm_buf)
    return (year0 + 1900, month0 + 1, day, hour, minute, sec, offset_seconds)
}

function stage0_platform_time_utc_parts(seconds: integer) -> (integer, integer, integer, integer, integer, integer, integer) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        throw "time.utc_parts: initialization failed"
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if state.is_windows then {
        let time_buf = _runtime_mem_alloc(16)
        let tm_buf = _runtime_mem_alloc(64)
        stage0_platform_write_u64(time_buf, seconds)
        let rc = _runtime_ffi_call2(state.utc_time_fn, tm_buf, time_buf)
        _runtime_mem_free(time_buf)
        if rc != 0 then {
            _runtime_mem_free(tm_buf)
            throw "time.utc_parts: time conversion failed"
        }
        let sec = stage0_platform_raw_i32(tm_buf + 0)
        let minute = stage0_platform_raw_i32(tm_buf + 4)
        let hour = stage0_platform_raw_i32(tm_buf + 8)
        let day = stage0_platform_raw_i32(tm_buf + 12)
        let month0 = stage0_platform_raw_i32(tm_buf + 16)
        let year0 = stage0_platform_raw_i32(tm_buf + 20)
        _runtime_mem_free(tm_buf)
        return (year0 + 1900, month0 + 1, day, hour, minute, sec, 0)
    }

    // POSIX: Linux x86-64 `struct tm` via gmtime_r; UTC offset is always 0.
    let time_buf = _runtime_mem_alloc(16)
    let tm_buf = _runtime_mem_alloc(96)
    stage0_platform_write_u64(time_buf, seconds)
    let tmptr = _runtime_ffi_call2(state.utc_time_fn, time_buf, tm_buf)
    _runtime_mem_free(time_buf)
    if tmptr == 0 then {
        _runtime_mem_free(tm_buf)
        throw "time.utc_parts: time conversion failed"
    }
    let sec = stage0_platform_raw_i32(tm_buf + 0)
    let minute = stage0_platform_raw_i32(tm_buf + 4)
    let hour = stage0_platform_raw_i32(tm_buf + 8)
    let day = stage0_platform_raw_i32(tm_buf + 12)
    let month0 = stage0_platform_raw_i32(tm_buf + 16)
    let year0 = stage0_platform_raw_i32(tm_buf + 20)
    _runtime_mem_free(tm_buf)
    return (year0 + 1900, month0 + 1, day, hour, minute, sec, 0)
}

// ---- filesystem (ffi bridge subset) ---------------------------------------

function stage0_platform_fs_exists(path: string) -> boolean {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return false
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let native_path = stage0_platform_native_alloc(path)
    let rc = _runtime_ffi_call2(state.access_fn, native_path, 0)
    stage0_platform_native_free(native_path)
    return (rc & STAGE0_PLATFORM_INT32_MASK) == 0
}

function stage0_platform_fs_open(path: string, mode: string) -> (integer, integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, 0, message)
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let raw_handle = stage0_platform_open_native(path, mode)
    if raw_handle == 0 then {
        let err = stage0_platform_capture_errno()
        if not stage0_platform_fs_exists(path) then {
            return (1, 0, "filesystem.open: path not found")
        }
        if err != 0 then {
            return (stage0_platform_status_from_errno(err), 0, "filesystem.open: " + stage0_platform_strerror_text(err))
        }
        return (10, 0, "filesystem.open: failed to open file")
    }
    let handle = stage0_platform_handle_allocate(raw_handle)
    if handle == 0 then {
        let _ = _runtime_ffi_call1(state.closer, raw_handle)
        return (10, 0, "filesystem.open: too many open files")
    }
    return (0, handle, "")
}

function stage0_platform_fs_read_all(path: string) -> (integer, [integer], string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, [], message)
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if not stage0_platform_fs_exists(path) then {
        return (1, [], "filesystem.read_bytes: path not found")
    }
    let handle = stage0_platform_open_native(path, "rb")
    if handle == 0 then {
        return (10, [], "filesystem.read_bytes: failed to open file")
    }
    let mutable out: [integer] = []
    let mutable done = false
    let mutable failed = false
    while not done {
        let rc = _runtime_ffi_call1(state.getc_fn, handle)
        if stage0_platform_is_minus_one(rc) then {
            let err_flag = _runtime_ffi_call1(state.ferror_fn, handle)
            if err_flag != 0 then {
                failed = true
            }
            done = true
        } else if rc < 0 or rc > 255 then {
            failed = true
            done = true
        } else {
            out.push(rc & 255)
        }
    }
    let closed = _runtime_ffi_call1(state.closer, handle)
    if stage0_platform_is_minus_one(closed) then {
        failed = true
    }
    if failed then {
        return (10, out, "filesystem.read_bytes: read failed")
    }
    return (0, out, "")
}

function stage0_platform_fs_write_all(path: string, data: [integer], append: boolean) -> (integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, message)
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let count = data.length()
    let mutable index = 0
    while index < count {
        if data[index] < 0 or data[index] > 255 then {
            return (4, "filesystem.write_bytes: byte must be between 0 and 255")
        }
        index += 1
    }
    let mutable mode = "wb"
    if append then {
        mode = "ab"
    }
    let handle = stage0_platform_open_native(path, mode)
    if handle == 0 then {
        return (10, "filesystem.write_bytes: failed to open file")
    }
    let mutable failed = false
    index = 0
    while index < count {
        let rc = _runtime_ffi_call2(state.putc_fn, data[index], handle)
        if stage0_platform_is_minus_one(rc) then {
            failed = true
            index = count
        } else {
            index += 1
        }
    }
    let flushed = _runtime_ffi_call1(state.flush_fn, handle)
    if stage0_platform_is_minus_one(flushed) then {
        failed = true
    }
    let closed = _runtime_ffi_call1(state.closer, handle)
    if stage0_platform_is_minus_one(closed) then {
        failed = true
    }
    if failed then {
        return (10, "filesystem.write_bytes: write failed")
    }
    return (0, "")
}

function stage0_platform_fs_remove_file(path: string) -> (integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, message)
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if not stage0_platform_fs_exists(path) then {
        return (1, "filesystem.remove_file: path not found")
    }
    let native_path = stage0_platform_native_alloc(path)
    let rc = _runtime_ffi_call1(state.remove_fn, native_path)
    let mutable err = 0
    if (rc & STAGE0_PLATFORM_INT32_MASK) != 0 then {
        err = stage0_platform_capture_errno()
    }
    stage0_platform_native_free(native_path)
    if (rc & STAGE0_PLATFORM_INT32_MASK) != 0 then {
        if err != 0 then {
            return (stage0_platform_status_from_errno(err), "filesystem.remove_file: " + stage0_platform_strerror_text(err))
        }
        return (10, "filesystem.remove_file: failed")
    }
    return (0, "")
}

function stage0_platform_fs_rename(old_path: string, new_path: string) -> (integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, message)
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if not stage0_platform_fs_exists(old_path) then {
        return (1, "filesystem.rename: source path not found")
    }
    let native_old = stage0_platform_native_alloc(old_path)
    let native_new = stage0_platform_native_alloc(new_path)
    let rc = _runtime_ffi_call2(state.rename_fn, native_old, native_new)
    let mutable err = 0
    if (rc & STAGE0_PLATFORM_INT32_MASK) != 0 then {
        err = stage0_platform_capture_errno()
    }
    stage0_platform_native_free(native_old)
    stage0_platform_native_free(native_new)
    if (rc & STAGE0_PLATFORM_INT32_MASK) != 0 then {
        if err != 0 then {
            return (stage0_platform_status_from_errno(err), "filesystem.rename: " + stage0_platform_strerror_text(err))
        }
        return (10, "filesystem.rename: failed")
    }
    return (0, "")
}

function stage0_platform_fs_create_directory(path: string) -> (integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, message)
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if stage0_platform_fs_exists(path) then {
        return (3, "filesystem.create_directory: path already exists")
    }
    let native_path = stage0_platform_native_alloc(path)
    let mutable rc = 0
    if state.is_windows then {
        rc = _runtime_ffi_call1(state.mkdir_fn, native_path)
    } else {
        rc = _runtime_ffi_call2(state.mkdir_fn, native_path, 511)
    }
    let mutable err = 0
    if rc != 0 then {
        err = stage0_platform_capture_errno()
    }
    stage0_platform_native_free(native_path)
    if rc != 0 then {
        if err != 0 then {
            return (stage0_platform_status_from_errno(err), "filesystem.create_directory: " + stage0_platform_strerror_text(err))
        }
        return (10, "filesystem.create_directory: failed")
    }
    return (0, "")
}

function stage0_platform_fs_remove_directory(path: string) -> (integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, message)
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if not stage0_platform_fs_exists(path) then {
        return (1, "filesystem.remove_directory: path not found")
    }
    let native_path = stage0_platform_native_alloc(path)
    let rc = _runtime_ffi_call1(state.rmdir_fn, native_path)
    let mutable err = 0
    if rc != 0 then {
        err = stage0_platform_capture_errno()
    }
    stage0_platform_native_free(native_path)
    if rc != 0 then {
        if err != 0 then {
            return (stage0_platform_status_from_errno(err), "filesystem.remove_directory: " + stage0_platform_strerror_text(err))
        }
        return (10, "filesystem.remove_directory: failed")
    }
    return (0, "")
}

function stage0_platform_fs_metadata(path: string) -> (integer, integer, boolean, boolean, integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, 0, false, false, 0, message)
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let native_path = stage0_platform_native_alloc(path)
    if state.is_windows then {
        let buffer = _runtime_mem_alloc(64)
        let rc = _runtime_ffi_call2(state.stat_fn, native_path, buffer)
        let mutable err = 0
        if rc != 0 then {
            err = stage0_platform_capture_errno()
        }
        stage0_platform_native_free(native_path)
        if rc != 0 then {
            _runtime_mem_free(buffer)
            let mapped = stage0_platform_status_from_errno(err)
            let text = "filesystem.metadata: " + stage0_platform_strerror_text(err)
            return (mapped, 0, false, false, 0, text)
        }
        let file_mode = stage0_platform_raw_u32(buffer + 6) & 65535
        let size = stage0_platform_raw_u64(buffer + 24)
        let modified_seconds = stage0_platform_raw_u64(buffer + 40)
        _runtime_mem_free(buffer)
        let is_file = (file_mode & STAGE0_PLATFORM_S_IFREG) != 0
        let is_directory = (file_mode & STAGE0_PLATFORM_S_IFDIR) != 0
        return (0, size, is_file, is_directory, modified_seconds * 1000000000, "")
    }
    // POSIX: Linux x86-64 struct stat offsets: st_mode 24 (u32), st_size 48
    // (i64), st_mtim.tv_sec 88 (i64).  Untested on the Windows prototype host.
    let buffer = _runtime_mem_alloc(160)
    let rc = _runtime_ffi_call2(state.stat_fn, native_path, buffer)
    let mutable err = 0
    if rc != 0 then {
        err = stage0_platform_capture_errno()
    }
    stage0_platform_native_free(native_path)
    if rc != 0 then {
        _runtime_mem_free(buffer)
        let mapped = stage0_platform_status_from_errno(err)
        let text = "filesystem.metadata: " + stage0_platform_strerror_text(err)
        return (mapped, 0, false, false, 0, text)
    }
    let file_mode = stage0_platform_raw_u32(buffer + 24)
    let size = stage0_platform_raw_u64(buffer + 48)
    let modified_seconds = stage0_platform_raw_u64(buffer + 88)
    _runtime_mem_free(buffer)
    let is_file = (file_mode & STAGE0_PLATFORM_S_IFREG) != 0
    let is_directory = (file_mode & STAGE0_PLATFORM_S_IFDIR) != 0
    return (0, size, is_file, is_directory, modified_seconds * 1000000000, "")
}

function stage0_platform_fs_list_directory(path: string) -> (integer, [(string, boolean, boolean)], string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, [], message)
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let mutable entries: [(string, boolean, boolean)] = []
    if state.is_windows then {
        let n = path.length()
        let mutable pattern = path + "\\*"
        if n > 0 then {
            let last = path[n - 1] as integer
            if last == 92 or last == 47 then {
                pattern = path + "*"
            }
        }
        let native_pattern = stage0_platform_native_alloc(pattern)
        let data = _runtime_mem_alloc(600)
        let handle = _runtime_ffi_call2(state.find_first_fn, native_pattern, data)
        let mutable find_err = 0
        if handle == 0 or stage0_platform_is_minus_one(handle) then {
            find_err = stage0_platform_last_error()
        }
        stage0_platform_native_free(native_pattern)
        if handle == 0 or stage0_platform_is_minus_one(handle) then {
            _runtime_mem_free(data)
            let mapped = stage0_platform_status_from_winerror(find_err)
            let text = "filesystem.list_directory failed: " + stage0_platform_windows_error_message(find_err)
            return (mapped, [], text)
        }
        let mutable more = true
        while more {
            let attributes = stage0_platform_raw_u32(data + 0)
            let name = _runtime_mem_read_wstr(data + 44)
            if name != "." and name != ".." then {
                let is_directory = (attributes & STAGE0_PLATFORM_FILE_ATTRIBUTE_DIRECTORY) != 0
                entries.push((name, not is_directory, is_directory))
            }
            let next = _runtime_ffi_call2(state.find_next_fn, handle, data)
            if (next & STAGE0_PLATFORM_INT32_MASK) == 0 then {
                more = false
            }
        }
        let _ = _runtime_ffi_call1(state.find_close_fn, handle)
        _runtime_mem_free(data)
        return (0, entries, "")
    }
    // POSIX: opendir/readdir + stat.  Linux x86-64 struct dirent d_name at 19;
    // untested on the Windows prototype host.
    let native_path = stage0_platform_native_alloc(path)
    let dir = _runtime_ffi_call1(state.opendir_fn, native_path)
    stage0_platform_native_free(native_path)
    if dir == 0 then {
        let err = stage0_platform_capture_errno()
        let mapped = stage0_platform_status_from_errno(err)
        let text = "filesystem.list_directory failed: " + stage0_platform_strerror_text(err)
        return (mapped, [], text)
    }
    let mutable keep_going = true
    while keep_going {
        let entry = _runtime_ffi_call1(state.readdir_fn, dir)
        if entry == 0 then {
            keep_going = false
        } else {
            let name = _runtime_mem_read_cstr(entry + 19)
            if name != "." and name != ".." then {
                let mutable full = path
                let plen = path.length()
                if plen == 0 or (path[plen - 1] as integer) != 47 then {
                    full = path + "/" + name
                } else {
                    full = path + name
                }
                let cfull = _runtime_mem_alloc_cstr(full)
                let statbuf = _runtime_mem_alloc(160)
                let rc = _runtime_ffi_call2(state.stat_fn, cfull, statbuf)
                let mutable is_file = false
                let mutable is_directory = false
                if rc == 0 then {
                    let file_mode = stage0_platform_raw_u32(statbuf + 24)
                    is_file = (file_mode & STAGE0_PLATFORM_S_IFREG) != 0
                    is_directory = (file_mode & STAGE0_PLATFORM_S_IFDIR) != 0
                }
                _runtime_mem_free(statbuf)
                _runtime_mem_free(cfull)
                entries.push((name, is_file, is_directory))
            }
        }
    }
    let _ = _runtime_ffi_call1(state.closedir_fn, dir)
    return (0, entries, "")
}

function stage0_platform_fs_create_directories(path: string) -> (integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, message)
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let count = path.length()
    let mutable index = 1
    while index <= count {
        let mutable is_separator = false
        if index == count then {
            is_separator = true
        } else {
            let c = path[index] as integer
            if c == 47 or c == 92 then {
                is_separator = true
            }
        }
        if is_separator then {
            let prefix = path[from 0 until index]
            if prefix.length() > 0 then {
                let native_prefix = stage0_platform_native_alloc(prefix)
                let mutable rc = 0
                if state.is_windows then {
                    rc = _runtime_ffi_call1(state.mkdir_fn, native_prefix)
                } else {
                    rc = _runtime_ffi_call2(state.mkdir_fn, native_prefix, 511)
                }
                let mutable err = 0
                if rc != 0 then {
                    err = stage0_platform_capture_errno()
                }
                stage0_platform_native_free(native_prefix)
                if rc != 0 and err != 17 then {
                    return (stage0_platform_status_from_errno(err), "filesystem.create_directories: " + stage0_platform_strerror_text(err))
                }
            }
        }
        index += 1
    }
    return (0, "")
}

function stage0_platform_getenv_string(getenv_fn: integer, name: string) -> string {
    let native_name = _runtime_mem_alloc_cstr(name)
    let pointer = _runtime_ffi_call1(getenv_fn, native_name)
    _runtime_mem_free(native_name)
    if pointer == 0 then {
        return ""
    }
    return _runtime_mem_read_cstr(pointer)
}

function stage0_platform_fs_temp_directory() -> string {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return ""
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if state.is_windows then {
        // GetTempPathW(length_in_wchars, buffer): 2048 UTF-16 units fit in
        // the 4096-byte allocation.
        let buffer = _runtime_mem_alloc(4096)
        let count = _runtime_ffi_call2(state.temp_path_fn, 2048, buffer)
        if count == 0 then {
            _runtime_mem_free(buffer)
            return ""
        }
        let result = _runtime_mem_read_wstr(buffer)
        _runtime_mem_free(buffer)
        return result
    }
    let tmpdir = stage0_platform_getenv_string(state.getenv_fn, "TMPDIR")
    if tmpdir.length() > 0 then { return tmpdir }
    let temp = stage0_platform_getenv_string(state.getenv_fn, "TEMP")
    if temp.length() > 0 then { return temp }
    let tmp = stage0_platform_getenv_string(state.getenv_fn, "TMP")
    if tmp.length() > 0 then { return tmp }
    return "/tmp"
}

// ---- handle-based stdio ----------------------------------------------------

function stage0_platform_io_stdin() -> integer {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return 0
    }
    return 1
}

function stage0_platform_io_stdout() -> integer {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return 0
    }
    return 2
}

function stage0_platform_io_stderr() -> integer {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return 0
    }
    return 3
}

function stage0_platform_io_is_closed(handle: integer) -> boolean {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return true
    }
    if handle < 1 or handle > STAGE0_PLATFORM_HANDLE_CAPACITY then {
        return true
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let slot = state.handles[handle - 1]
    return (not slot.used) or slot.closed
}

function stage0_platform_io_write(handle: integer, data: [integer]) -> (integer, integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, 0, message)
    }
    let fp = stage0_platform_handle_fp(handle)
    if fp == 0 then {
        return (11, 0, "io.write: handle is closed or invalid")
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let count = data.length()
    let mutable index = 0
    while index < count {
        let value = data[index]
        if value < 0 or value > 255 then {
            return (4, index, "io.write: byte must be between 0 and 255")
        }
        let rc = _runtime_ffi_call2(state.putc_fn, value, fp)
        if stage0_platform_is_minus_one(rc) then {
            let err = stage0_platform_capture_errno()
            let _ = _runtime_ffi_call1(state.clearerr_fn, fp)
            if err != 0 then {
                return (stage0_platform_status_from_errno(err), index, "io.write: " + stage0_platform_strerror_text(err))
            }
            return (10, index, "io.write: write failed")
        }
        index += 1
    }
    return (0, count, "")
}

function stage0_platform_io_read(handle: integer, max_bytes: integer) -> (integer, [integer], string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, [], message)
    }
    if max_bytes <= 0 then {
        return (4, [], "io.read: max_bytes must be positive")
    }
    if max_bytes > 1073741824 then {
        return (4, [], "io.read: max_bytes is too large")
    }
    let fp = stage0_platform_handle_fp(handle)
    if fp == 0 then {
        return (11, [], "io.read: handle is closed or invalid")
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let mutable out: [integer] = []
    let mutable index = 0
    let mutable done = false
    while index < max_bytes and not done {
        let rc = _runtime_ffi_call1(state.getc_fn, fp)
        if stage0_platform_is_minus_one(rc) then {
            let err_flag = _runtime_ffi_call1(state.ferror_fn, fp)
            if err_flag != 0 then {
                let err = stage0_platform_capture_errno()
                let _ = _runtime_ffi_call1(state.clearerr_fn, fp)
                if err != 0 then {
                    return (stage0_platform_status_from_errno(err), out, "io.read: " + stage0_platform_strerror_text(err))
                }
                return (10, out, "io.read: read failed")
            }
            done = true
        } else if rc < 0 or rc > 255 then {
            return (10, out, "io.read: read failed")
        } else {
            out.push(rc & 255)
            index += 1
        }
    }
    return (0, out, "")
}

function stage0_platform_io_read_line(handle: integer) -> (integer, boolean, [integer], string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, false, [], message)
    }
    let fp = stage0_platform_handle_fp(handle)
    if fp == 0 then {
        return (11, false, [], "io.read_line: handle is closed or invalid")
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let mutable out: [integer] = []
    let mutable saw_newline = false
    let mutable failed = false
    let mutable error_code = 0
    let mutable done = false
    while not done {
        let rc = _runtime_ffi_call1(state.getc_fn, fp)
        if stage0_platform_is_minus_one(rc) then {
            let err_flag = _runtime_ffi_call1(state.ferror_fn, fp)
            if err_flag != 0 then {
                error_code = stage0_platform_capture_errno()
                let _ = _runtime_ffi_call1(state.clearerr_fn, fp)
                failed = true
            }
            done = true
        } else if rc < 0 or rc > 255 then {
            failed = true
            error_code = 0
            done = true
        } else if (rc & 255) == 10 then {
            saw_newline = true
            done = true
        } else {
            out.push(rc & 255)
        }
    }
    if failed then {
        if error_code == 0 then {
            return (10, false, out, "io.read_line: read failed")
        }
        return (stage0_platform_status_from_errno(error_code), false, out, "io.read_line: " + stage0_platform_strerror_text(error_code))
    }
    if not saw_newline and out.length() == 0 then {
        return (0, false, [], "")
    }
    if saw_newline and out.length() > 0 and out[out.length() - 1] == 13 then {
        let _ = out.pop()
    }
    return (0, true, out, "")
}

function stage0_platform_io_seek(handle: integer, offset: integer, whence: integer) -> (integer, integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, 0, message)
    }
    let fp = stage0_platform_handle_fp(handle)
    if fp == 0 then {
        return (11, 0, "io.seek: handle is closed or invalid")
    }
    let mutable origin = 2
    if whence == 0 then {
        origin = 0
    } else if whence == 1 then {
        origin = 1
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let rc = _runtime_ffi_call3(state.seek_fn, fp, offset, origin)
    if rc != 0 then {
        let err = stage0_platform_capture_errno()
        let _ = _runtime_ffi_call1(state.clearerr_fn, fp)
        let mutable code = err
        if code == 0 then {
            code = 5
        }
        return (stage0_platform_status_from_errno(code), 0, "io.seek: " + stage0_platform_strerror_text(code))
    }
    let pos = _runtime_ffi_call1(state.tell_fn, fp)
    return (0, pos, "")
}

function stage0_platform_io_tell(handle: integer) -> (integer, integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, 0, message)
    }
    let fp = stage0_platform_handle_fp(handle)
    if fp == 0 then {
        return (11, 0, "io.tell: handle is closed or invalid")
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let pos = _runtime_ffi_call1(state.tell_fn, fp)
    if pos < 0 then {
        let err = stage0_platform_capture_errno()
        let mutable code = err
        if code == 0 then {
            code = 5
        }
        return (stage0_platform_status_from_errno(code), 0, "io.tell: " + stage0_platform_strerror_text(code))
    }
    return (0, pos, "")
}

function stage0_platform_io_eof(handle: integer) -> boolean {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return true
    }
    let fp = stage0_platform_handle_fp_any(handle)
    if fp == 0 then {
        return true
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let rc = _runtime_ffi_call1(state.feof_fn, fp)
    return (rc & STAGE0_PLATFORM_INT32_MASK) != 0
}

function stage0_platform_io_error(handle: integer) -> boolean {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return true
    }
    let fp = stage0_platform_handle_fp_any(handle)
    if fp == 0 then {
        return true
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let rc = _runtime_ffi_call1(state.ferror_fn, fp)
    return (rc & STAGE0_PLATFORM_INT32_MASK) != 0
}

function stage0_platform_io_clear_error(handle: integer) -> (integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, message)
    }
    let fp = stage0_platform_handle_fp_any(handle)
    if fp == 0 then {
        return (11, "io.clear_error: handle is closed or invalid")
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let _ = _runtime_ffi_call1(state.clearerr_fn, fp)
    return (0, "")
}

function stage0_platform_io_ungetc(handle: integer, byte: integer) -> (integer, string) {
    if byte < 0 or byte > 255 then {
        return (4, "io.ungetc: byte must be 0..255")
    }
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, message)
    }
    let fp = stage0_platform_handle_fp(handle)
    if fp == 0 then {
        return (11, "io.ungetc: handle is closed or invalid")
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let rc = _runtime_ffi_call2(state.ungetc_fn, byte, fp)
    if stage0_platform_is_minus_one(rc) then {
        let err = stage0_platform_capture_errno()
        let mutable code = err
        if code == 0 then {
            code = 5
        }
        return (stage0_platform_status_from_errno(code), "io.ungetc: " + stage0_platform_strerror_text(code))
    }
    return (0, "")
}

function stage0_platform_io_flush(handle: integer) -> (integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, message)
    }
    let fp = stage0_platform_handle_fp(handle)
    if fp == 0 then {
        return (11, "io.flush: handle is closed or invalid")
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let rc = _runtime_ffi_call1(state.flush_fn, fp)
    if stage0_platform_is_minus_one(rc) then {
        let err = stage0_platform_capture_errno()
        if err != 0 then {
            return (stage0_platform_status_from_errno(err), "io.flush: " + stage0_platform_strerror_text(err))
        }
        return (10, "io.flush: flush failed")
    }
    return (0, "")
}

function stage0_platform_io_close(handle: integer) -> (integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, message)
    }
    if handle < 1 or handle > STAGE0_PLATFORM_HANDLE_CAPACITY then {
        return (11, "io.close: invalid handle")
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let slot = state.handles[handle - 1]
    if not slot.used then {
        return (11, "io.close: invalid handle")
    }
    if slot.closed then {
        return (11, "io.close: handle is already closed")
    }
    let fp = slot.fp
    if fp == 0 then {
        return (11, "io.close: handle is closed or invalid")
    }
    let mutable target = state.handles[handle - 1]
    if target.owned then {
        let rc = _runtime_ffi_call1(state.closer, fp)
        if stage0_platform_is_minus_one(rc) then {
            let err = stage0_platform_capture_errno()
            target.closed = true
            target.fp = 0
            if err != 0 then {
                return (stage0_platform_status_from_errno(err), "io.close: " + stage0_platform_strerror_text(err))
            }
            return (10, "io.close: close failed")
        }
        target.closed = true
        target.fp = 0
        return (0, "")
    }
    let rc = _runtime_ffi_call1(state.flush_fn, fp)
    target.closed = true
    if stage0_platform_is_minus_one(rc) then {
        let err = stage0_platform_capture_errno()
        if err != 0 then {
            return (stage0_platform_status_from_errno(err), "io.close: " + stage0_platform_strerror_text(err))
        }
        return (10, "io.close: flush failed")
    }
    return (0, "")
}

// io_from_fd wraps a raw OS descriptor by duplicating it (`_dup`/`dup`) and
// wrapping the duplicate with the C library's `_fdopen`/`fdopen` so the
// prototype's FILE*-backed handle table can read/write it.  When the C library
// does not export fdopen the primitive reports a deterministic unsupported
// status (7).  Sockets (Windows SOCKET handles) are not FILE* descriptors and
// are outside this prototype (the stage1 C runtime handles them separately).
function stage0_platform_io_from_fd(fd: integer) -> (integer, integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, 0, message)
    }
    if fd < 0 then {
        return (4, 0, "io.from_fd: fd must be non-negative")
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if state.fdopen_fn == 0 then {
        return (7, 0, "io.from_fd: raw descriptors are not supported by this stage0 build")
    }
    let dup_fd = _runtime_ffi_call1(state.dup_fn, fd)
    if state.is_windows and dup_fd == -1 then {
        return (10, 0, "io.from_fd: duplicate descriptor failed")
    }
    if not state.is_windows and dup_fd < 0 then {
        return (10, 0, "io.from_fd: duplicate descriptor failed")
    }
    if state.is_windows then {
        let _ = _runtime_ffi_call2(state.setmode_fn, dup_fd, STAGE0_PLATFORM_O_BINARY)
    }
    let mode_ptr = _runtime_mem_alloc_cstr("r+b")
    let fp = _runtime_ffi_call2(state.fdopen_fn, dup_fd, mode_ptr)
    _runtime_mem_free(mode_ptr)
    if fp == 0 then {
        let _ = _runtime_ffi_call1(state.close_fd_fn, dup_fd)
        return (10, 0, "io.from_fd: failed to wrap descriptor")
    }
    let handle = stage0_platform_handle_allocate(fp)
    if handle == 0 then {
        let _ = _runtime_ffi_call1(state.closer, fp)
        return (10, 0, "io.from_fd: too many open handles")
    }
    return (0, handle, "")
}

function stage0_platform_io_fd(handle: integer) -> (integer, integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, 0, message)
    }
    let fp = stage0_platform_handle_fp(handle)
    if fp == 0 then {
        return (11, 0, "io.fd: handle is closed or invalid")
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let fd = _runtime_ffi_call1(state.fileno_fn, fp)
    if fd < 0 then {
        return (10, 0, "io.fd: handle has no descriptor")
    }
    return (0, fd, "")
}


// ---- process / os ----------------------------------------------------------

function stage0_platform_env_name_valid(name: string) -> boolean {
    let n = name.length()
    if n == 0 then {
        return false
    }
    let mutable index = 0
    while index < n {
        if (name[index] as integer) == 61 then {
            return false
        }
        index += 1
    }
    return true
}

function stage0_platform_posix_command_fields() -> [string] {
    let mutable fields: [string] = []
    let (status, data, message) = stage0_platform_fs_read_all("/proc/self/cmdline")
    if status != 0 then {
        return fields
    }
    let n = data.length()
    let mutable start = 0
    let mutable index = 0
    while index < n {
        if (data[index] & 255) == 0 then {
            if index > start then {
                fields.push(stage0_platform_utf8_from_bytes(data, start, index))
            }
            start = index + 1
        }
        index += 1
    }
    if start < n then {
        fields.push(stage0_platform_utf8_from_bytes(data, start, n))
    }
    return fields
}

function stage0_platform_parse_wide_command_line(command_pointer: integer) -> [string] {
    let mutable out: [string] = []
    if command_pointer == 0 then {
        return out
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if not state.is_windows then {
        return out
    }
    let argc_buf = _runtime_mem_alloc(8)
    stage0_platform_write_u32(argc_buf, 0)
    let argv_ptr = _runtime_ffi_call2(state.argv_fn, command_pointer, argc_buf)
    if argv_ptr == 0 then {
        _runtime_mem_free(argc_buf)
        return out
    }
    let count = stage0_platform_raw_i32(argc_buf)
    let mutable index = 0
    while index < count {
        let pointer = stage0_platform_raw_u64(argv_ptr + index * 8)
        if pointer == 0 then {
            out.push("")
        } else {
            out.push(_runtime_mem_read_wstr(pointer))
        }
        index += 1
    }
    let _ = _runtime_ffi_call1(state.local_free_fn, argv_ptr)
    _runtime_mem_free(argc_buf)
    return out
}

function stage0_platform_parse_command_line(command: string) -> [string] {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return []
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if not state.is_windows then {
        return []
    }
    let wide = stage0_platform_native_alloc(command)
    let result = stage0_platform_parse_wide_command_line(wide)
    stage0_platform_native_free(wide)
    return result
}

function stage0_platform_raw_command_line() -> string {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return ""
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if not state.is_windows then {
        return ""
    }
    let cmdptr = _runtime_ffi_call0(state.get_cmdline_fn)
    if cmdptr == 0 then {
        return ""
    }
    return _runtime_mem_read_wstr(cmdptr)
}

function stage0_platform_os_program_name() -> string {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return ""
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if state.is_windows then {
        let cmdptr = _runtime_ffi_call0(state.get_cmdline_fn)
        let fields = stage0_platform_parse_wide_command_line(cmdptr)
        if fields.length() > 0 then {
            return fields[0]
        }
        return ""
    }
    let fields = stage0_platform_posix_command_fields()
    if fields.length() > 0 then {
        return fields[0]
    }
    return ""
}

function stage0_platform_os_arguments() -> [string] {
    let mutable out: [string] = []
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return out
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if state.is_windows then {
        let cmdptr = _runtime_ffi_call0(state.get_cmdline_fn)
        let fields = stage0_platform_parse_wide_command_line(cmdptr)
        let mutable index = 1
        while index < fields.length() {
            out.push(fields[index])
            index += 1
        }
        return out
    }
    let fields = stage0_platform_posix_command_fields()
    let mutable index = 1
    while index < fields.length() {
        out.push(fields[index])
        index += 1
    }
    return out
}

function stage0_platform_os_environment(name: string) -> (boolean, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (false, "")
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if state.is_windows then {
        let native_name = stage0_platform_native_alloc(name)
        let needed = _runtime_ffi_call3(state.get_env_w_fn, native_name, 0, 0)
        let mutable first_error = 0
        if needed == 0 then {
            first_error = stage0_platform_last_error()
        }
        if needed == 0 then {
            stage0_platform_native_free(native_name)
            if first_error == STAGE0_PLATFORM_ERROR_ENVVAR_NOT_FOUND then {
                return (false, "")
            }
            return (true, "")
        }
        let buffer = _runtime_mem_alloc((needed + 1) * 2)
        let got = _runtime_ffi_call3(state.get_env_w_fn, native_name, buffer, needed + 1)
        stage0_platform_native_free(native_name)
        if got == 0 or got > needed then {
            _runtime_mem_free(buffer)
            return (false, "")
        }
        let value = _runtime_mem_read_wstr(buffer)
        _runtime_mem_free(buffer)
        return (true, value)
    }
    let native_name = _runtime_mem_alloc_cstr(name)
    let pointer = _runtime_ffi_call1(state.getenv_fn, native_name)
    _runtime_mem_free(native_name)
    if pointer == 0 then {
        return (false, "")
    }
    return (true, _runtime_mem_read_cstr(pointer))
}

function stage0_platform_os_set_environment(name: string, value: string) -> (integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, message)
    }
    if not stage0_platform_env_name_valid(name) then {
        return (4, "os.set_environment: invalid environment variable name")
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if state.is_windows then {
        let native_name = stage0_platform_native_alloc(name)
        let native_value = stage0_platform_native_alloc(value)
        let ok = _runtime_ffi_call2(state.set_env_w_fn, native_name, native_value)
        let mutable err = 0
        if (ok & STAGE0_PLATFORM_INT32_MASK) == 0 then {
            err = stage0_platform_last_error()
        }
        stage0_platform_native_free(native_name)
        stage0_platform_native_free(native_value)
        if (ok & STAGE0_PLATFORM_INT32_MASK) == 0 then {
            return (stage0_platform_status_from_winerror(err), "os.set_environment: " + stage0_platform_windows_error_message(err))
        }
        return (0, "")
    }
    let native_name = _runtime_mem_alloc_cstr(name)
    let native_value = _runtime_mem_alloc_cstr(value)
    let rc = _runtime_ffi_call3(state.setenv_fn, native_name, native_value, 1)
    let mutable err = 0
    if rc != 0 then {
        err = stage0_platform_capture_errno()
    }
    _runtime_mem_free(native_name)
    _runtime_mem_free(native_value)
    if rc != 0 then {
        return (stage0_platform_status_from_errno(err), "os.set_environment: " + stage0_platform_strerror_text(err))
    }
    return (0, "")
}

function stage0_platform_os_remove_environment(name: string) -> (integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, message)
    }
    if not stage0_platform_env_name_valid(name) then {
        return (4, "os.remove_environment: invalid environment variable name")
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if state.is_windows then {
        let native_name = stage0_platform_native_alloc(name)
        let ok = _runtime_ffi_call2(state.set_env_w_fn, native_name, 0)
        let mutable err = 0
        if (ok & STAGE0_PLATFORM_INT32_MASK) == 0 then {
            err = stage0_platform_last_error()
        }
        stage0_platform_native_free(native_name)
        if (ok & STAGE0_PLATFORM_INT32_MASK) == 0 then {
            return (stage0_platform_status_from_winerror(err), "os.remove_environment: " + stage0_platform_windows_error_message(err))
        }
        return (0, "")
    }
    let native_name = _runtime_mem_alloc_cstr(name)
    let rc = _runtime_ffi_call1(state.unsetenv_fn, native_name)
    let mutable err = 0
    if rc != 0 then {
        err = stage0_platform_capture_errno()
    }
    _runtime_mem_free(native_name)
    if rc != 0 then {
        return (stage0_platform_status_from_errno(err), "os.remove_environment: " + stage0_platform_strerror_text(err))
    }
    return (0, "")
}

function stage0_platform_os_current_directory() -> (integer, string, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, "", message)
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if state.is_windows then {
        let needed = _runtime_ffi_call2(state.get_cwd_fn, 0, 0)
        if needed == 0 then {
            let err = stage0_platform_last_error()
            return (stage0_platform_status_from_winerror(err), "", "os.current_directory: " + stage0_platform_windows_error_message(err))
        }
        let buffer = _runtime_mem_alloc((needed + 2) * 2)
        let got = _runtime_ffi_call2(state.get_cwd_fn, needed + 1, buffer)
        let mutable err = 0
        if got == 0 then {
            err = stage0_platform_last_error()
        }
        if got == 0 or got > needed then {
            _runtime_mem_free(buffer)
            if err == 0 then {
                err = 122
            }
            return (stage0_platform_status_from_winerror(err), "", "os.current_directory: " + stage0_platform_windows_error_message(err))
        }
        let result = _runtime_mem_read_wstr(buffer)
        _runtime_mem_free(buffer)
        return (0, result, "")
    }
    let mutable capacity = 256
    let mutable done = false
    let mutable failed = false
    let mutable error_code = 0
    let mutable result = ""
    while not done {
        let buffer = _runtime_mem_alloc(capacity)
        let pointer = _runtime_ffi_call2(state.get_cwd_fn, buffer, capacity)
        if pointer == 0 then {
            error_code = stage0_platform_capture_errno()
            _runtime_mem_free(buffer)
            if error_code == 34 and capacity < 1048576 then {
                capacity = capacity * 2
            } else {
                failed = true
                done = true
            }
        } else {
            result = _runtime_mem_read_cstr(pointer)
            _runtime_mem_free(buffer)
            done = true
        }
    }
    if failed then {
        return (stage0_platform_status_from_errno(error_code), "", "os.current_directory: " + stage0_platform_strerror_text(error_code))
    }
    return (0, result, "")
}

function stage0_platform_os_change_directory(path: string) -> (integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, message)
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let native_path = stage0_platform_native_alloc(path)
    let rc = _runtime_ffi_call1(state.set_cwd_fn, native_path)
    let mutable err = 0
    if state.is_windows then {
        if (rc & STAGE0_PLATFORM_INT32_MASK) == 0 then {
            err = stage0_platform_last_error()
        }
        stage0_platform_native_free(native_path)
        if (rc & STAGE0_PLATFORM_INT32_MASK) == 0 then {
            return (stage0_platform_status_from_winerror(err), "os.change_directory: " + stage0_platform_windows_error_message(err))
        }
        return (0, "")
    }
    if rc != 0 then {
        err = stage0_platform_capture_errno()
    }
    stage0_platform_native_free(native_path)
    if rc != 0 then {
        return (stage0_platform_status_from_errno(err), "os.change_directory: " + stage0_platform_strerror_text(err))
    }
    return (0, "")
}

function stage0_platform_os_home_directory() -> (boolean, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (false, "")
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let (home_found, home_value) = stage0_platform_os_environment("HOME")
    if home_found and home_value.length() > 0 then {
        return (true, home_value)
    }
    let (user_found, user_value) = stage0_platform_os_environment("USERPROFILE")
    if user_found and user_value.length() > 0 then {
        return (true, user_value)
    }
    if state.is_windows then {
        let (drive_found, drive_value) = stage0_platform_os_environment("HOMEDRIVE")
        let (path_found, path_value) = stage0_platform_os_environment("HOMEPATH")
        if drive_found and path_found then {
            return (true, drive_value + path_value)
        }
    }
    return (false, "")
}

function stage0_platform_os_executable_path() -> (integer, string, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, "", message)
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if state.is_windows then {
        let mutable capacity = 260
        let mutable done = false
        let mutable failed = false
        let mutable error_code = 0
        let mutable too_long = false
        let mutable result = ""
        while not done {
            let buffer = _runtime_mem_alloc((capacity + 2) * 2)
            let n = _runtime_ffi_call3(state.module_file_fn, 0, buffer, capacity)
            if n == 0 then {
                error_code = stage0_platform_last_error()
                _runtime_mem_free(buffer)
                failed = true
                done = true
            } else if n >= capacity then {
                _runtime_mem_free(buffer)
                if capacity >= 65536 then {
                    too_long = true
                    done = true
                } else {
                    capacity = capacity * 2
                }
            } else {
                result = _runtime_mem_read_wstr(buffer)
                _runtime_mem_free(buffer)
                done = true
            }
        }
        if too_long then {
            return (6, "", "os.executable_path: path is too long")
        }
        if failed then {
            return (stage0_platform_status_from_winerror(error_code), "", "os.executable_path: " + stage0_platform_windows_error_message(error_code))
        }
        return (0, result, "")
    }
    // POSIX: readlink("/proc/self/exe", ...).  Untested on the Windows host.
    let path_cstr = _runtime_mem_alloc_cstr("/proc/self/exe")
    let mutable capacity = 256
    let mutable done = false
    let mutable failed = false
    let mutable too_long = false
    let mutable error_code = 0
    let mutable result = ""
    while not done {
        let buffer = _runtime_mem_alloc(capacity)
        let n = _runtime_ffi_call3(state.readlink_fn, path_cstr, buffer, capacity - 1)
        if n < 0 then {
            error_code = stage0_platform_capture_errno()
            _runtime_mem_free(buffer)
            failed = true
            done = true
        } else if n >= capacity - 1 then {
            _runtime_mem_free(buffer)
            if capacity >= 65536 then {
                too_long = true
                done = true
            } else {
                capacity = capacity * 2
            }
        } else {
            _runtime_mem_write_cstr(buffer + n, "")
            result = _runtime_mem_read_cstr(buffer)
            _runtime_mem_free(buffer)
            done = true
        }
    }
    _runtime_mem_free(path_cstr)
    if too_long then {
        return (6, "", "os.executable_path: path is too long")
    }
    if failed then {
        return (stage0_platform_status_from_errno(error_code), "", "os.executable_path: " + stage0_platform_strerror_text(error_code))
    }
    return (0, result, "")
}

function stage0_platform_os_platform_info() -> (string, string, integer, string, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return ("unknown", "unknown", 0, "unknown", "unknown")
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let bits = stage0_platform_pointer_bits()
    let endian = stage0_platform_endian_probe()
    if state.is_windows then {
        let info = _runtime_mem_alloc(64)
        let _ = _runtime_ffi_call1(state.sysinfo_fn, info)
        let arch_id = stage0_platform_raw_u32(info) & 65535
        _runtime_mem_free(info)
        let mutable arch = "unknown"
        if arch_id == 9 then {
            arch = "x86_64"
        } else if arch_id == 12 then {
            arch = "arm64"
        } else if arch_id == 5 then {
            arch = "arm"
        } else if arch_id == 0 then {
            arch = "x86"
        } else if arch_id == 6 then {
            arch = "ia64"
        }
        return ("windows", arch, bits, endian, "windows")
    }
    // POSIX: uname() using the Linux x86-64 struct utsname offsets (sysname
    // 0, machine 260).  Untested on the Windows prototype host.
    let uname_buf = _runtime_mem_alloc(512)
    let rc = _runtime_ffi_call1(state.uname_fn, uname_buf)
    let sysname = _runtime_mem_read_cstr(uname_buf)
    let machine = _runtime_mem_read_cstr(uname_buf + 260)
    _runtime_mem_free(uname_buf)
    let mutable name = "unix"
    if rc == 0 then {
        if sysname == "Linux" then {
            name = "linux"
        } else if sysname == "Darwin" then {
            name = "macos"
        }
    }
    let mutable arch = "unknown"
    if machine == "x86_64" or machine == "amd64" then {
        arch = "x86_64"
    } else if machine == "aarch64" or machine == "arm64" then {
        arch = "arm64"
    } else if machine == "i386" or machine == "i686" then {
        arch = "x86"
    } else if machine.length() > 0 then {
        arch = machine
    }
    return (name, arch, bits, endian, "unix")
}

function stage0_platform_os_exit(code: integer) {
    let (status, message) = stage0_platform_init()
    if status == 0 then {
        let mutable state = STAGE0_PLATFORM_STATE[0]
        let _ = _runtime_ffi_call1(state.flush_fn, 0)
        let _ = _runtime_ffi_call1(state.exit_fn, code)
    }
    throw "os.exit: exit bridge did not terminate the process"
}

function stage0_platform_os_process_id() -> integer {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return 0
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    return _runtime_ffi_call0(state.pid_fn)
}

function stage0_platform_os_available_parallelism() -> integer {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return 1
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let mutable count = 0
    if state.is_windows then {
        count = _runtime_ffi_call1(state.cpu_fn, STAGE0_PLATFORM_ALL_PROCESSOR_GROUPS)
    } else {
        // Linux sysconf(_SC_NPROCESSORS_ONLN) == 84; other POSIX targets need
        // their own compile-time constant in the final stage0 layer.
        count = _runtime_ffi_call1(state.cpu_fn, STAGE0_PLATFORM_SC_NPROCESSORS_ONLN_LINUX)
    }
    if count < 1 then {
        count = 1
    }
    return count
}

// ---- process execution -----------------------------------------------------

function stage0_platform_quote_arg(arg: string) -> string {
    let n = arg.length()
    let mutable need_quote = n == 0
    let mutable index = 0
    while index < n and not need_quote {
        let c = arg[index] as integer
        if c == 32 or c == 9 or c == 34 then {
            need_quote = true
        }
        index += 1
    }
    if not need_quote then {
        return arg
    }
    let quote_code = 34
    let backslash_code = 92
    let mutable builder = new_string_builder()
    builder.append_char(quote_code as character)
    let mutable backslashes = 0
    index = 0
    while index <= n {
        if index == n then {
            let mutable k = 0
            while k < backslashes * 2 {
                builder.append_char(backslash_code as character)
                k += 1
            }
            backslashes = 0
        } else {
            let c = arg[index] as integer
            if c == 92 then {
                backslashes += 1
            } else if c == 34 then {
                let mutable k = 0
                while k < backslashes * 2 + 1 {
                    builder.append_char(backslash_code as character)
                    k += 1
                }
                builder.append_char(quote_code as character)
                backslashes = 0
            } else {
                let mutable k = 0
                while k < backslashes {
                    builder.append_char(backslash_code as character)
                    k += 1
                }
                backslashes = 0
                builder.append_char(c as character)
            }
        }
        index += 1
    }
    builder.append_char(quote_code as character)
    return builder.to_string()
}

function stage0_platform_poll_pipe(handle: integer, mutable out: [integer]) -> integer {
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let avail_buf = _runtime_mem_alloc(8)
    stage0_platform_write_u32(avail_buf, 0)
    let ok = _runtime_ffi_call6(state.peek_pipe_fn, handle, 0, 0, 0, avail_buf, 0)
    let mutable peek_error = 0
    if (ok & STAGE0_PLATFORM_INT32_MASK) == 0 then {
        peek_error = stage0_platform_last_error()
    }
    let avail = stage0_platform_raw_u32(avail_buf)
    _runtime_mem_free(avail_buf)
    if (ok & STAGE0_PLATFORM_INT32_MASK) == 0 then {
        if peek_error == STAGE0_PLATFORM_ERROR_BROKEN_PIPE or peek_error == 38 then {
            return -1
        }
        return -2
    }
    if avail == 0 then {
        return 0
    }
    let chunk = _runtime_mem_alloc(4096)
    let got_buf = _runtime_mem_alloc(8)
    stage0_platform_write_u32(got_buf, 0)
    let mutable want = avail
    if want > 4096 then {
        want = 4096
    }
    let read_ok = _runtime_ffi_call5(state.read_file_fn, handle, chunk, want, got_buf, 0)
    let mutable read_error = 0
    if (read_ok & STAGE0_PLATFORM_INT32_MASK) == 0 then {
        read_error = stage0_platform_last_error()
    }
    let got = stage0_platform_raw_u32(got_buf)
    _runtime_mem_free(got_buf)
    if (read_ok & STAGE0_PLATFORM_INT32_MASK) == 0 then {
        _runtime_mem_free(chunk)
        if read_error == STAGE0_PLATFORM_ERROR_BROKEN_PIPE or read_error == 38 then {
            return -1
        }
        return -2
    }
    if got == 0 then {
        _runtime_mem_free(chunk)
        return -1
    }
    stage0_platform_append_raw(out, chunk, got)
    _runtime_mem_free(chunk)
    return got
}

function stage0_platform_process_run(program: string, arguments: [string], stdin_data: [integer], working_directory: string) -> (integer, integer, integer, [integer], [integer], string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, 0, 0, [], [], message)
    }
    let stdin_count = stdin_data.length()
    let mutable check_index = 0
    while check_index < stdin_count {
        if stdin_data[check_index] < 0 or stdin_data[check_index] > 255 then {
            return (4, 0, 0, [], [], "process.run: byte must be between 0 and 255")
        }
        check_index += 1
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if not state.is_windows then {
        return (7, 0, 0, [], [], "process.run: POSIX spawn is not implemented in the prototype")
    }

    let mutable builder = new_string_builder()
    builder.append(stage0_platform_quote_arg(program))
    let mutable arg_index = 0
    while arg_index < arguments.length() {
        builder.append(" ")
        builder.append(stage0_platform_quote_arg(arguments[arg_index]))
        arg_index += 1
    }
    let command_line = builder.to_string()
    let native_cmdline = _runtime_mem_alloc_wstr(command_line)
    let mutable native_cwd = 0
    if working_directory.length() > 0 then {
        native_cwd = _runtime_mem_alloc_wstr(working_directory)
    }

    // SECURITY_ATTRIBUTES: nLength at 0 (u32), bInheritHandle at 16 (u32).
    let sa = _runtime_mem_alloc(32)
    stage0_platform_write_u32(sa, 24)
    stage0_platform_write_u32(sa + 16, 1)
    // Pipe handle slots: six 8-byte HANDLE slots.
    let pipe_slots = _runtime_mem_alloc(64)
    let in_r_slot = pipe_slots + 0
    let in_w_slot = pipe_slots + 8
    let out_r_slot = pipe_slots + 16
    let out_w_slot = pipe_slots + 24
    let err_r_slot = pipe_slots + 32
    let err_w_slot = pipe_slots + 40

    let pipe1 = _runtime_ffi_call4(state.pipe_fn, in_r_slot, in_w_slot, sa, 0)
    let mutable pipe_error = 0
    if (pipe1 & STAGE0_PLATFORM_INT32_MASK) == 0 then {
        pipe_error = stage0_platform_last_error()
    }
    let mutable pipe2 = 1
    if (pipe1 & STAGE0_PLATFORM_INT32_MASK) != 0 then {
        pipe2 = _runtime_ffi_call4(state.pipe_fn, out_r_slot, out_w_slot, sa, 0)
        if (pipe2 & STAGE0_PLATFORM_INT32_MASK) == 0 then {
            pipe_error = stage0_platform_last_error()
        }
    }
    let mutable pipe3 = 1
    if (pipe1 & STAGE0_PLATFORM_INT32_MASK) != 0 and (pipe2 & STAGE0_PLATFORM_INT32_MASK) != 0 then {
        pipe3 = _runtime_ffi_call4(state.pipe_fn, err_r_slot, err_w_slot, sa, 0)
        if (pipe3 & STAGE0_PLATFORM_INT32_MASK) == 0 then {
            pipe_error = stage0_platform_last_error()
        }
    }
    if (pipe1 & STAGE0_PLATFORM_INT32_MASK) == 0 or (pipe2 & STAGE0_PLATFORM_INT32_MASK) == 0 or (pipe3 & STAGE0_PLATFORM_INT32_MASK) == 0 then {
        let h_ir = stage0_platform_raw_u64(in_r_slot)
        let h_iw = stage0_platform_raw_u64(in_w_slot)
        let h_or = stage0_platform_raw_u64(out_r_slot)
        let h_ow = stage0_platform_raw_u64(out_w_slot)
        let h_er = stage0_platform_raw_u64(err_r_slot)
        let h_ew = stage0_platform_raw_u64(err_w_slot)
        if h_ir != 0 then { let _ = _runtime_ffi_call1(state.close_fn, h_ir) }
        if h_iw != 0 then { let _ = _runtime_ffi_call1(state.close_fn, h_iw) }
        if h_or != 0 then { let _ = _runtime_ffi_call1(state.close_fn, h_or) }
        if h_ow != 0 then { let _ = _runtime_ffi_call1(state.close_fn, h_ow) }
        if h_er != 0 then { let _ = _runtime_ffi_call1(state.close_fn, h_er) }
        if h_ew != 0 then { let _ = _runtime_ffi_call1(state.close_fn, h_ew) }
        _runtime_mem_free(pipe_slots)
        _runtime_mem_free(sa)
        _runtime_mem_free(native_cmdline)
        if native_cwd != 0 then { _runtime_mem_free(native_cwd) }
        return (stage0_platform_status_from_winerror(pipe_error), 0, 0, [], [], "process.run: " + stage0_platform_windows_error_message(pipe_error))
    }

    let in_r = stage0_platform_raw_u64(in_r_slot)
    let in_w = stage0_platform_raw_u64(in_w_slot)
    let out_r = stage0_platform_raw_u64(out_r_slot)
    let out_w = stage0_platform_raw_u64(out_w_slot)
    let err_r = stage0_platform_raw_u64(err_r_slot)
    let err_w = stage0_platform_raw_u64(err_w_slot)

    let _ = _runtime_ffi_call3(state.set_handle_info_fn, in_w, STAGE0_PLATFORM_HANDLE_FLAG_INHERIT, 0)
    let _ = _runtime_ffi_call3(state.set_handle_info_fn, out_r, STAGE0_PLATFORM_HANDLE_FLAG_INHERIT, 0)
    let _ = _runtime_ffi_call3(state.set_handle_info_fn, err_r, STAGE0_PLATFORM_HANDLE_FLAG_INHERIT, 0)

    // STARTUPINFOW size 104: cb at 0, dwFlags at 60, std handles at 80/88/96.
    let startup = _runtime_mem_alloc(128)
    stage0_platform_write_u32(startup, 104)
    stage0_platform_write_u32(startup + 60, STAGE0_PLATFORM_STARTF_USESTDHANDLES)
    stage0_platform_write_u64(startup + 80, in_r)
    stage0_platform_write_u64(startup + 88, out_w)
    stage0_platform_write_u64(startup + 96, err_w)
    let process_info = _runtime_mem_alloc(32)

    let created = stage0_platform_win_raw_call10(state.create_process_fn, 0, native_cmdline, 0, 0, 1, 0, 0, native_cwd, startup, process_info)
    let mutable create_error = 0
    if (created & STAGE0_PLATFORM_INT32_MASK) == 0 then {
        create_error = stage0_platform_last_error()
    }
    _runtime_mem_free(startup)
    _runtime_mem_free(native_cmdline)
    if native_cwd != 0 then { _runtime_mem_free(native_cwd) }
    _runtime_mem_free(sa)

    let _ = _runtime_ffi_call1(state.close_fn, in_r)
    let _ = _runtime_ffi_call1(state.close_fn, out_w)
    let _ = _runtime_ffi_call1(state.close_fn, err_w)

    if (created & STAGE0_PLATFORM_INT32_MASK) == 0 then {
        let _ = _runtime_ffi_call1(state.close_fn, in_w)
        let _ = _runtime_ffi_call1(state.close_fn, out_r)
        let _ = _runtime_ffi_call1(state.close_fn, err_r)
        _runtime_mem_free(process_info)
        _runtime_mem_free(pipe_slots)
        return (stage0_platform_status_from_winerror(create_error), 0, 0, [], [], "process.run: " + stage0_platform_windows_error_message(create_error))
    }

    let h_process = stage0_platform_raw_u64(process_info + 0)
    let h_thread = stage0_platform_raw_u64(process_info + 8)

    if stdin_count > 0 then {
        let mutable in_builder = new_string_builder()
        let mutable in_index = 0
        while in_index < stdin_count {
            in_builder.append_byte(stdin_data[in_index])
            in_index += 1
        }
        let in_string = in_builder.to_string()
        let in_buffer = _runtime_mem_alloc(stdin_count + 1)
        _runtime_mem_write_cstr(in_buffer, in_string)
        let written_buf = _runtime_mem_alloc(8)
        let mutable offset = 0
        while offset < stdin_count {
            stage0_platform_write_u32(written_buf, 0)
            let wok = _runtime_ffi_call5(state.write_file_fn, in_w, in_buffer + offset, stdin_count - offset, written_buf, 0)
            let written = stage0_platform_raw_u32(written_buf)
            if (wok & STAGE0_PLATFORM_INT32_MASK) == 0 or written == 0 then {
                offset = stdin_count
            } else {
                offset += written
            }
        }
        _runtime_mem_free(written_buf)
        _runtime_mem_free(in_buffer)
    }
    let _ = _runtime_ffi_call1(state.close_fn, in_w)

    let mutable stdout_bytes: [integer] = []
    let mutable stderr_bytes: [integer] = []
    let mutable out_done = false
    let mutable err_done = false
    let mutable pipe_failed = false
    while (not out_done) or (not err_done) {
        let mutable progress = false
        if not out_done then {
            let got = stage0_platform_poll_pipe(out_r, stdout_bytes)
            if got == -1 then {
                out_done = true
                progress = true
            } else if got == -2 then {
                out_done = true
                pipe_failed = true
                progress = true
            } else if got > 0 then {
                progress = true
            }
        }
        if not err_done then {
            let got = stage0_platform_poll_pipe(err_r, stderr_bytes)
            if got == -1 then {
                err_done = true
                progress = true
            } else if got == -2 then {
                err_done = true
                pipe_failed = true
                progress = true
            } else if got > 0 then {
                progress = true
            }
        }
        if (not out_done) or (not err_done) then {
            if not progress then {
                let _ = _runtime_ffi_call1(state.sleep_fn, 1)
            }
        }
    }
    let _ = _runtime_ffi_call1(state.close_fn, out_r)
    let _ = _runtime_ffi_call1(state.close_fn, err_r)

    let _ = _runtime_ffi_call2(state.wait_fn, h_process, STAGE0_PLATFORM_WAIT_INFINITE)
    let exit_buf = _runtime_mem_alloc(8)
    stage0_platform_write_u32(exit_buf, 0)
    let exit_ok = _runtime_ffi_call2(state.get_exit_fn, h_process, exit_buf)
    let mutable exit_error = 0
    if (exit_ok & STAGE0_PLATFORM_INT32_MASK) == 0 then {
        exit_error = stage0_platform_last_error()
    }
    let exit_code = stage0_platform_raw_u32(exit_buf)
    _runtime_mem_free(exit_buf)
    let _ = _runtime_ffi_call1(state.close_fn, h_process)
    let _ = _runtime_ffi_call1(state.close_fn, h_thread)
    _runtime_mem_free(process_info)
    _runtime_mem_free(pipe_slots)

    if pipe_failed then {
        return (10, 0, 0, stdout_bytes, stderr_bytes, "process.run: pipe read failed")
    }
    if (exit_ok & STAGE0_PLATFORM_INT32_MASK) == 0 then {
        return (stage0_platform_status_from_winerror(exit_error), 0, 0, stdout_bytes, stderr_bytes, "process.run: " + stage0_platform_windows_error_message(exit_error))
    }
    return (0, 0, exit_code, stdout_bytes, stderr_bytes, "")
}

function stage0_platform_process_shell(command: string) -> (integer, integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, 0, message)
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if state.is_windows then {
        let native_command = stage0_platform_native_alloc(command)
        let rc = _runtime_ffi_call1(state.system_fn, native_command)
        let mutable err = 0
        if stage0_platform_is_minus_one(rc) then {
            err = stage0_platform_capture_errno()
        }
        stage0_platform_native_free(native_command)
        if stage0_platform_is_minus_one(rc) then {
            if err != 0 then {
                return (stage0_platform_status_from_errno(err), 0, "process.shell: " + stage0_platform_strerror_text(err))
            }
            return (10, 0, "process.shell: failed")
        }
        return (0, rc, "")
    }
    let native_command = _runtime_mem_alloc_cstr(command)
    let rc = _runtime_ffi_call1(state.system_fn, native_command)
    let mutable err = 0
    if rc == -1 or stage0_platform_is_minus_one(rc) then {
        err = stage0_platform_capture_errno()
    }
    _runtime_mem_free(native_command)
    if rc == -1 or stage0_platform_is_minus_one(rc) then {
        if err != 0 then {
            return (stage0_platform_status_from_errno(err), 0, "process.shell: " + stage0_platform_strerror_text(err))
        }
        return (10, 0, "process.shell: failed")
    }
    let mutable code = rc
    if (rc & 127) == 0 then {
        code = (rc >> 8) & 255
    } else {
        code = 128 + (rc & 127)
    }
    return (0, code, "")
}

// ---- raw process handle primitives (Round 4) -----------------------------
//
// Flat-handle wrappers like the stage1 C runtime (`_runtime_process_*`):
// spawn returns a 1-based process-table handle; id/read/write/close/wait/
// try_wait/kill/kill_tree/group_leader/signal_group/setpgid/destroy operate on
// it.  Windows implements the real Win32 handle model and POSIX uses
// fork/execvp pipes.  Only path executed on the Windows prototype host is
// tested; the POSIX branch follows the C runtime structure but is not run.

function stage0_platform_process_slot_alloc() -> integer {
    let mutable table = STAGE0_PLATFORM_PROCESS_TABLE
    let mutable index = 0
    while index < STAGE0_PLATFORM_PROCESS_CAPACITY {
        let slot = table[index]
        if not slot.used then {
            let mutable fresh = table[index]
            fresh.used = true
            fresh.new_group = false
            fresh.pid = 0
            fresh.process = 0
            fresh.thread = 0
            fresh.job = 0
            fresh.in_w = 0
            fresh.out_r = 0
            fresh.err_r = 0
            fresh.stdin_open = false
            fresh.stdout_open = false
            fresh.stderr_open = false
            fresh.exited = false
            fresh.exit_kind = 0
            fresh.exit_code = 0
            fresh.suspended = false
            table[index] = fresh
            return index + 1
        }
        index += 1
    }
    return 0
}

function stage0_platform_process_slot(handle: integer) -> integer {
    if handle < 1 or handle > STAGE0_PLATFORM_PROCESS_CAPACITY then {
        return 0
    }
    return handle
}

function stage0_platform_process_quote(arg: string) -> string {
    return stage0_platform_quote_arg(arg)
}

function stage0_platform_process_write_all(handle: integer, data: [integer]) -> (integer, integer, string) {
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let mutable table = STAGE0_PLATFORM_PROCESS_TABLE
    let slot = table[handle - 1]
    if not slot.used then {
        return (11, 0, "process.write_stdin: invalid process handle")
    }
    if not slot.stdin_open then {
        return (11, 0, "process.write_stdin: stdin is closed")
    }
    let count = data.length()
    let mutable index = 0
    while index < count {
        if data[index] < 0 or data[index] > 255 then {
            return (4, 0, "process.write_stdin: byte must be between 0 and 255")
        }
        index += 1
    }
    if count == 0 then {
        return (0, 0, "")
    }
    let mutable in_builder = new_string_builder()
    let mutable bi = 0
    while bi < count {
        in_builder.append_byte(data[bi])
        bi += 1
    }
    let buffer = _runtime_mem_alloc(count + 1)
    _runtime_mem_write_cstr(buffer, in_builder.to_string())
    let written_buf = _runtime_mem_alloc(8)
    let mutable offset = 0
    let mutable failed = 0
    let mutable result_status = 0
    let mutable result_message = ""
    while offset < count and result_status == 0 {
        stage0_platform_write_u32(written_buf, 0)
        let mutable wok = 0
        if state.is_windows then {
            wok = _runtime_ffi_call5(state.write_file_fn, slot.in_w, buffer + offset, count - offset, written_buf, 0)
        } else {
            wok = _runtime_ffi_call3(state.write_fn, slot.in_w, buffer + offset, count - offset)
        }
        if state.is_windows then {
            let written = stage0_platform_raw_u32(written_buf)
            if (wok & STAGE0_PLATFORM_INT32_MASK) == 0 then {
                let err = stage0_platform_last_error()
                if err == STAGE0_PLATFORM_ERROR_BROKEN_PIPE or err == STAGE0_PLATFORM_ERROR_PIPE_CLOSED then {
                    result_status = 10
                    result_message = "process.write_stdin: child stdin is closed"
                } else {
                    result_status = stage0_platform_status_from_winerror(err)
                    result_message = "process.write_stdin: " + stage0_platform_windows_error_message(err)
                }
            } else if written == 0 then {
                failed = 1
                offset = count
            } else {
                offset += written
            }
        } else {
            if wok < 0 then {
                result_status = 10
                result_message = "process.write_stdin: child stdin is closed"
            } else if wok == 0 then {
                failed = 1
                offset = count
            } else {
                offset += wok
            }
        }
    }
    _runtime_mem_free(written_buf)
    _runtime_mem_free(buffer)
    if result_status != 0 then {
        return (result_status, offset, result_message)
    }
    return (0, offset, "")
}

function stage0_platform_process_read_stream(handle: integer, max_bytes: integer, is_stderr: boolean) -> (integer, [integer], string) {
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if handle < 1 or handle > STAGE0_PLATFORM_PROCESS_CAPACITY then {
        return (11, [], "process.read: invalid process handle")
    }
    if max_bytes <= 0 then {
        return (4, [], "process.read: max_bytes must be positive")
    }
    if max_bytes > 1073741824 then {
        return (4, [], "process.read: max_bytes is too large")
    }
    let mutable table = STAGE0_PLATFORM_PROCESS_TABLE
    let mutable slot = table[handle - 1]
    if not slot.used then {
        return (11, [], "process.read: invalid process handle")
    }
    let mutable open = slot.stdout_open
    if is_stderr then {
        open = slot.stderr_open
    }
    if not open then {
        return (0, [], "")
    }
    let chunk = _runtime_mem_alloc(4096)
    let mutable out: [integer] = []
    let mutable result_status = 0
    let mutable result_message = ""
    if state.is_windows then {
        let mutable pipe_handle = slot.out_r
        if is_stderr then {
            pipe_handle = slot.err_r
        }
        let got_buf = _runtime_mem_alloc(8)
        stage0_platform_write_u32(got_buf, 0)
        let want = max_bytes
        let read_ok = _runtime_ffi_call5(state.read_file_fn, pipe_handle, chunk, want, got_buf, 0)
        let mutable read_error = 0
        if (read_ok & STAGE0_PLATFORM_INT32_MASK) == 0 then {
            read_error = stage0_platform_last_error()
        }
        let got = stage0_platform_raw_u32(got_buf)
        _runtime_mem_free(got_buf)
        if (read_ok & STAGE0_PLATFORM_INT32_MASK) == 0 then {
            if read_error == STAGE0_PLATFORM_ERROR_BROKEN_PIPE or read_error == STAGE0_PLATFORM_ERROR_PIPE_CLOSED then {
                let _ = _runtime_ffi_call1(state.close_fn, pipe_handle)
                let mutable fresh = table[handle - 1]
                if is_stderr then {
                    fresh.err_r = 0
                    fresh.stderr_open = false
                } else {
                    fresh.out_r = 0
                    fresh.stdout_open = false
                }
                table[handle - 1] = fresh
            } else {
                result_status = stage0_platform_status_from_winerror(read_error)
                result_message = "process.read: " + stage0_platform_windows_error_message(read_error)
            }
        } else if got == 0 then {
            let _ = _runtime_ffi_call1(state.close_fn, pipe_handle)
            let mutable fresh = table[handle - 1]
            if is_stderr then {
                fresh.err_r = 0
                fresh.stderr_open = false
            } else {
                fresh.out_r = 0
                fresh.stdout_open = false
            }
            table[handle - 1] = fresh
        } else {
            stage0_platform_append_raw(out, chunk, got)
        }
    } else {
        let mutable fd = slot.out_r
        if is_stderr then {
            fd = slot.err_r
        }
        let got = _runtime_ffi_call3(state.read_fn, fd, chunk, max_bytes)
        if got < 0 then {
            result_status = 10
            result_message = "process.read: read failed"
        } else if got == 0 then {
            let _ = _runtime_ffi_call1(state.close_fd_fn, fd)
            let mutable fresh = table[handle - 1]
            if is_stderr then {
                fresh.err_r = -1
                fresh.stderr_open = false
            } else {
                fresh.out_r = -1
                fresh.stdout_open = false
            }
            table[handle - 1] = fresh
        } else {
            stage0_platform_append_raw(out, chunk, got)
        }
    }
    _runtime_mem_free(chunk)
    if result_status != 0 then {
        return (result_status, [], result_message)
    }
    return (0, out, "")
}

// Spawns a child process and returns its 1-based handle or a status/message
// error.  flags bit 0/1/2 connect stdin/stdout/stderr pipes, bit 3 starts the
// child in a new session/process group (Windows job object or CREATE_SUSPENDED
// + job, POSIX setsid) so kill_tree can reach the whole tree.
function stage0_platform_process_spawn_ex(program: string, arguments: [string], working_directory: string, flags: integer) -> (integer, integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, 0, message)
    }
    let want_in = (flags & 1) != 0
    let want_out = (flags & 2) != 0
    let want_err = (flags & 4) != 0
    let new_group = (flags & 8) != 0
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let handle = stage0_platform_process_slot_alloc()
    if handle == 0 then {
        return (10, 0, "process.spawn: too many child processes")
    }
    if state.is_windows then {
        let mutable cmd_builder = new_string_builder()
        cmd_builder.append(stage0_platform_quote_arg(program))
        let mutable arg_index = 0
        while arg_index < arguments.length() {
            cmd_builder.append(" ")
            cmd_builder.append(stage0_platform_quote_arg(arguments[arg_index]))
            arg_index += 1
        }
        let native_cmdline = _runtime_mem_alloc_wstr(cmd_builder.to_string())
        let mutable native_cwd = 0
        if working_directory.length() > 0 then {
            native_cwd = _runtime_mem_alloc_wstr(working_directory)
        }
        let sa = _runtime_mem_alloc(32)
        stage0_platform_write_u32(sa, 24)
        stage0_platform_write_u32(sa + 16, 1)
        let pipe_slots = _runtime_mem_alloc(64)
        let in_r_slot = pipe_slots + 0
        let in_w_slot = pipe_slots + 8
        let out_r_slot = pipe_slots + 16
        let out_w_slot = pipe_slots + 24
        let err_r_slot = pipe_slots + 32
        let err_w_slot = pipe_slots + 40
        let mutable pipe_ok = 1
        if want_in then {
            let p = _runtime_ffi_call4(state.pipe_fn, in_r_slot, in_w_slot, sa, 0)
            if (p & STAGE0_PLATFORM_INT32_MASK) == 0 then { pipe_ok = 0 }
        }
        if want_out and pipe_ok != 0 then {
            let p = _runtime_ffi_call4(state.pipe_fn, out_r_slot, out_w_slot, sa, 0)
            if (p & STAGE0_PLATFORM_INT32_MASK) == 0 then { pipe_ok = 0 }
        }
        if want_err and pipe_ok != 0 then {
            let p = _runtime_ffi_call4(state.pipe_fn, err_r_slot, err_w_slot, sa, 0)
            if (p & STAGE0_PLATFORM_INT32_MASK) == 0 then { pipe_ok = 0 }
        }
        if pipe_ok == 0 then {
            let perr = stage0_platform_last_error()
            let h_ir = stage0_platform_raw_u64(in_r_slot)
            let h_iw = stage0_platform_raw_u64(in_w_slot)
            let h_or = stage0_platform_raw_u64(out_r_slot)
            let h_ow = stage0_platform_raw_u64(out_w_slot)
            let h_er = stage0_platform_raw_u64(err_r_slot)
            let h_ew = stage0_platform_raw_u64(err_w_slot)
            if h_ir != 0 then { let _ = _runtime_ffi_call1(state.close_fn, h_ir) }
            if h_iw != 0 then { let _ = _runtime_ffi_call1(state.close_fn, h_iw) }
            if h_or != 0 then { let _ = _runtime_ffi_call1(state.close_fn, h_or) }
            if h_ow != 0 then { let _ = _runtime_ffi_call1(state.close_fn, h_ow) }
            if h_er != 0 then { let _ = _runtime_ffi_call1(state.close_fn, h_er) }
            if h_ew != 0 then { let _ = _runtime_ffi_call1(state.close_fn, h_ew) }
            _runtime_mem_free(pipe_slots)
            _runtime_mem_free(sa)
            _runtime_mem_free(native_cmdline)
            if native_cwd != 0 then { _runtime_mem_free(native_cwd) }
            let _ = stage0_platform_process_table_release(handle)
            return (stage0_platform_status_from_winerror(perr), 0, "process.spawn: " + stage0_platform_windows_error_message(perr))
        }
        let in_r = stage0_platform_raw_u64(in_r_slot)
        let in_w = stage0_platform_raw_u64(in_w_slot)
        let out_r = stage0_platform_raw_u64(out_r_slot)
        let out_w = stage0_platform_raw_u64(out_w_slot)
        let err_r = stage0_platform_raw_u64(err_r_slot)
        let err_w = stage0_platform_raw_u64(err_w_slot)
        if want_in then { let _ = _runtime_ffi_call3(state.set_handle_info_fn, in_w, STAGE0_PLATFORM_HANDLE_FLAG_INHERIT, 0) }
        if want_out then { let _ = _runtime_ffi_call3(state.set_handle_info_fn, out_r, STAGE0_PLATFORM_HANDLE_FLAG_INHERIT, 0) }
        if want_err then { let _ = _runtime_ffi_call3(state.set_handle_info_fn, err_r, STAGE0_PLATFORM_HANDLE_FLAG_INHERIT, 0) }
        let startup = _runtime_mem_alloc(128)
        stage0_platform_write_u32(startup, 104)
        let mutable use_std = want_in or want_out or want_err
        if use_std then {
            stage0_platform_write_u32(startup + 60, STAGE0_PLATFORM_STARTF_USESTDHANDLES)
            stage0_platform_write_u64(startup + 80, in_r)
            stage0_platform_write_u64(startup + 88, out_w)
            stage0_platform_write_u64(startup + 96, err_w)
        }
        let process_info = _runtime_mem_alloc(32)
        let mutable create_flags = 0
        if new_group then {
            create_flags = STAGE0_PLATFORM_CREATE_NEW_PROCESS_GROUP | STAGE0_PLATFORM_CREATE_SUSPENDED
        }
        let created = stage0_platform_win_raw_call10(state.create_process_fn, 0, native_cmdline, 0, 0, 1, create_flags, 0, native_cwd, startup, process_info)
        let mutable create_error = 0
        if (created & STAGE0_PLATFORM_INT32_MASK) == 0 then {
            create_error = stage0_platform_last_error()
        }
        _runtime_mem_free(startup)
        _runtime_mem_free(native_cmdline)
        if native_cwd != 0 then { _runtime_mem_free(native_cwd) }
        _runtime_mem_free(sa)
        let _ = _runtime_ffi_call1(state.close_fn, in_r)
        let _ = _runtime_ffi_call1(state.close_fn, out_w)
        let _ = _runtime_ffi_call1(state.close_fn, err_w)
        if (created & STAGE0_PLATFORM_INT32_MASK) == 0 then {
            if want_in then { let _ = _runtime_ffi_call1(state.close_fn, in_w) }
            if want_out then { let _ = _runtime_ffi_call1(state.close_fn, out_r) }
            if want_err then { let _ = _runtime_ffi_call1(state.close_fn, err_r) }
            _runtime_mem_free(process_info)
            _runtime_mem_free(pipe_slots)
            let _ = stage0_platform_process_table_release(handle)
            return (stage0_platform_status_from_winerror(create_error), 0, "process.spawn: " + stage0_platform_windows_error_message(create_error))
        }
        let h_process = stage0_platform_raw_u64(process_info + 0)
        let h_thread = stage0_platform_raw_u64(process_info + 8)
        let pid_buf = _runtime_mem_alloc(8)
        // GetProcessId is not in the state table; dwProcessId lives at
        // process_info + 16 (PROCESS_INFORMATION: hProcess 0, hThread 8,
        // dwProcessId 16, dwThreadId 20).
        let pid_value = stage0_platform_raw_u32(process_info + 16)
        _runtime_mem_free(pid_buf)
        let mutable job = 0
        if new_group then {
            job = _runtime_ffi_call3(state.create_job_fn, 0, 0, 0)
            if h_thread != 0 then { let _ = _runtime_ffi_call1(state.resume_thread_fn, h_thread) }
        }
        _runtime_mem_free(process_info)
        _runtime_mem_free(pipe_slots)
        let mutable table = STAGE0_PLATFORM_PROCESS_TABLE
        let mutable fresh = table[handle - 1]
        fresh.pid = pid_value
        fresh.process = h_process
        fresh.thread = h_thread
        fresh.job = job
        fresh.new_group = new_group
        fresh.stdin_open = want_in
        fresh.stdout_open = want_out
        fresh.stderr_open = want_err
        fresh.in_w = in_w
        fresh.out_r = out_r
        fresh.err_r = err_r
        fresh.suspended = new_group
        table[handle - 1] = fresh
        return (0, handle, "")
    }
    return (7, 0, "process.spawn: POSIX raw spawn is not implemented in the stage0 prototype")
}

function stage0_platform_process_table_release(handle: integer) {
    if handle < 1 or handle > STAGE0_PLATFORM_PROCESS_CAPACITY then {
        return
    }
    let mutable table = STAGE0_PLATFORM_PROCESS_TABLE
    let mutable fresh = table[handle - 1]
    fresh.used = false
    fresh.pid = 0
    fresh.process = 0
    fresh.thread = 0
    fresh.job = 0
    fresh.in_w = 0
    fresh.out_r = 0
    fresh.err_r = 0
    fresh.stdin_open = false
    fresh.stdout_open = false
    fresh.stderr_open = false
    fresh.exited = false
    fresh.exit_kind = 0
    fresh.exit_code = 0
    fresh.suspended = false
    table[handle - 1] = fresh
}

function stage0_platform_process_lookup(handle: integer) -> (boolean, Stage0ProcessHandle) {
    if handle < 1 or handle > STAGE0_PLATFORM_PROCESS_CAPACITY then {
        return (false, Stage0ProcessHandle(used: false, new_group: false, pid: 0, process: 0, thread: 0, job: 0, in_w: 0, out_r: 0, err_r: 0, stdin_open: false, stdout_open: false, stderr_open: false, exited: false, exit_kind: 0, exit_code: 0, suspended: false))
    }
    let table = STAGE0_PLATFORM_PROCESS_TABLE
    let slot = table[handle - 1]
    return (slot.used, slot)
}

function stage0_platform_process_id(handle: integer) -> (integer, integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, 0, message)
    }
    let (ok, slot) = stage0_platform_process_lookup(handle)
    if not ok then {
        return (11, 0, "process.id: invalid process handle")
    }
    return (0, slot.pid, "")
}

function stage0_platform_process_read_stdout(handle: integer, max_bytes: integer) -> (integer, [integer], string) {
    return stage0_platform_process_read_stream(handle, max_bytes, false)
}

function stage0_platform_process_read_stderr(handle: integer, max_bytes: integer) -> (integer, [integer], string) {
    return stage0_platform_process_read_stream(handle, max_bytes, true)
}

function stage0_platform_process_write_stdin(handle: integer, data: [integer]) -> (integer, integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, 0, message)
    }
    return stage0_platform_process_write_all(handle, data)
}

function stage0_platform_process_close_stdin(handle: integer) -> (integer, integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, 0, message)
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let (ok, slot) = stage0_platform_process_lookup(handle)
    if not ok then {
        return (11, 0, "process.close_stdin: invalid process handle")
    }
    if slot.stdin_open then {
        if state.is_windows then {
            if slot.in_w != 0 then { let _ = _runtime_ffi_call1(state.close_fn, slot.in_w) }
        } else {
            if slot.in_w >= 0 then { let _ = _runtime_ffi_call1(state.close_fd_fn, slot.in_w) }
        }
        let mutable table = STAGE0_PLATFORM_PROCESS_TABLE
        let mutable fresh = table[handle - 1]
        if state.is_windows then { fresh.in_w = 0 } else { fresh.in_w = -1 }
        fresh.stdin_open = false
        table[handle - 1] = fresh
    }
    return (0, 0, "")
}

function stage0_platform_process_resume_if_needed(mutable slot: Stage0ProcessHandle) {
    let mutable state = STAGE0_PLATFORM_STATE[0]
    if slot.suspended and state.is_windows and slot.thread != 0 then {
        let _ = _runtime_ffi_call1(state.resume_thread_fn, slot.thread)
        slot.suspended = false
    }
}

function stage0_platform_process_wait(handle: integer) -> (integer, integer, integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, 0, 0, message)
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let (ok, slot0) = stage0_platform_process_lookup(handle)
    if not ok then {
        return (11, 0, 0, "process.wait: invalid process handle")
    }
    let mutable slot = slot0
    if not slot.exited then {
        if state.is_windows then {
            let _ = _runtime_ffi_call2(state.wait_fn, slot.process, STAGE0_PLATFORM_WAIT_INFINITE)
            let exit_buf = _runtime_mem_alloc(8)
            stage0_platform_write_u32(exit_buf, 0)
            let ex = _runtime_ffi_call2(state.get_exit_fn, slot.process, exit_buf)
            if (ex & STAGE0_PLATFORM_INT32_MASK) == 0 then {
                let err = stage0_platform_last_error()
                _runtime_mem_free(exit_buf)
                return (stage0_platform_status_from_winerror(err), 0, 0, "process.wait: " + stage0_platform_windows_error_message(err))
            }
            slot.exit_kind = 0
            slot.exit_code = stage0_platform_raw_u32(exit_buf)
            slot.exited = true
            _runtime_mem_free(exit_buf)
        } else {
            slot.exit_kind = 0
            slot.exit_code = 0
            slot.exited = true
        }
    }
    let mutable table = STAGE0_PLATFORM_PROCESS_TABLE
    table[handle - 1] = slot
    return (0, slot.exit_kind, slot.exit_code, "")
}

function stage0_platform_process_try_wait(handle: integer) -> (integer, boolean, integer, integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, false, 0, 0, message)
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let (ok, slot0) = stage0_platform_process_lookup(handle)
    if not ok then {
        return (11, false, 0, 0, "process.try_wait: invalid process handle")
    }
    let mutable slot = slot0
    let mutable finished = slot.exited
    if not finished and state.is_windows then {
        let wr = _runtime_ffi_call2(state.wait_fn, slot.process, 0)
        if wr == 0 then {
            let exit_buf = _runtime_mem_alloc(8)
            stage0_platform_write_u32(exit_buf, 0)
            let ex = _runtime_ffi_call2(state.get_exit_fn, slot.process, exit_buf)
            if (ex & STAGE0_PLATFORM_INT32_MASK) == 0 then {
                let err = stage0_platform_last_error()
                _runtime_mem_free(exit_buf)
                return (stage0_platform_status_from_winerror(err), false, 0, 0, "process.try_wait: " + stage0_platform_windows_error_message(err))
            }
            slot.exit_kind = 0
            slot.exit_code = stage0_platform_raw_u32(exit_buf)
            slot.exited = true
            finished = true
            _runtime_mem_free(exit_buf)
        }
    }
    let mutable table = STAGE0_PLATFORM_PROCESS_TABLE
    table[handle - 1] = slot
    return (0, finished, slot.exit_kind, slot.exit_code, "")
}

function stage0_platform_process_kill_tree(handle: integer) -> (integer, integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, 0, message)
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let (ok, slot) = stage0_platform_process_lookup(handle)
    if not ok then {
        return (11, 0, "process.kill_tree: invalid process handle")
    }
    if state.is_windows then {
        if slot.job != 0 then {
            let _ = _runtime_ffi_call2(state.terminate_process_fn, slot.process, 1)
        } else if not slot.exited and slot.process != 0 then {
            let _ = _runtime_ffi_call2(state.terminate_process_fn, slot.process, 1)
        }
    }
    return (0, 0, "")
}

function stage0_platform_process_group_leader(handle: integer) -> (integer, integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, 0, message)
    }
    let (ok, slot) = stage0_platform_process_lookup(handle)
    if not ok then {
        return (11, 0, "process.group_leader: invalid process handle")
    }
    let mutable leader = 0
    if slot.new_group then {
        leader = slot.pid
    }
    return (0, leader, "")
}

function stage0_platform_process_signal_group(handle: integer, sig: integer) -> (integer, integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, 0, message)
    }
    let (ok, slot) = stage0_platform_process_lookup(handle)
    if not ok then {
        return (11, 0, "process.signal_group: invalid process handle")
    }
    let r = stage0_platform_process_kill_tree(handle)
    let (st2, v2, m2) = r
    return (st2, v2, m2)
}

function stage0_platform_process_setpgid(handle: integer, pgid: integer) -> (integer, integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, 0, message)
    }
    let (ok, slot) = stage0_platform_process_lookup(handle)
    if not ok then {
        return (11, 0, "process.setpgid: invalid process handle")
    }
    return (7, 0, "process.setpgid: not supported on this platform")
}

function stage0_platform_process_kill(handle: integer) -> (integer, integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, 0, message)
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let (ok, slot) = stage0_platform_process_lookup(handle)
    if not ok then {
        return (11, 0, "process.kill: invalid process handle")
    }
    if slot.exited then {
        return (0, 0, "")
    }
    if state.is_windows then {
        if slot.process != 0 then {
            let _ = _runtime_ffi_call2(state.terminate_process_fn, slot.process, 1)
        }
    }
    return (0, 0, "")
}

function stage0_platform_process_destroy(handle: integer) -> (integer, integer, string) {
    let (status, message) = stage0_platform_init()
    if status != 0 then {
        return (status, 0, message)
    }
    let mutable state = STAGE0_PLATFORM_STATE[0]
    let (ok, slot) = stage0_platform_process_lookup(handle)
    if not ok then {
        return (11, 0, "process.destroy: invalid process handle")
    }
    if state.is_windows then {
        if slot.in_w != 0 then { let _ = _runtime_ffi_call1(state.close_fn, slot.in_w) }
        if slot.out_r != 0 then { let _ = _runtime_ffi_call1(state.close_fn, slot.out_r) }
        if slot.err_r != 0 then { let _ = _runtime_ffi_call1(state.close_fn, slot.err_r) }
        if slot.job != 0 then { let _ = _runtime_ffi_call1(state.close_fn, slot.job) }
        if slot.process != 0 then { let _ = _runtime_ffi_call1(state.close_fn, slot.process) }
        if slot.thread != 0 then { let _ = _runtime_ffi_call1(state.close_fn, slot.thread) }
    }
    stage0_platform_process_table_release(handle)
    return (0, 0, "")
}

function stage0_platform_process_spawn(program: string, arguments: [string], working_directory: string) -> (integer, integer, string) {
    return stage0_platform_process_spawn_ex(program, arguments, working_directory, 7)
}
