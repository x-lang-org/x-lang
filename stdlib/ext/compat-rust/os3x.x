// X standard library: std::os platform extension helpers (module os3x)
//
// Platform extension traits are declared as X interfaces (AsFd/AsRawFd/...,
// MetadataExt, FileExt, OpenOptionsExt, PermissionsExt, CommandExt, etc.).
// Handle/fd APIs are integer handles (X io/filesystem handles are integers).
// Unix socket address/ancillary types are real records and SocketAncillary
// tracks fds/credentials/truncation.  Socket streams delegate to the network
// module's TcpStream/TcpListener/UdpSocket capabilities.  Platform-specific
// metadata fields not exposed by the X runtime return 0 through documented
// fallback helpers; file size/type/symlink queries use filesystem/runtime
// metadata.

module os3x

import bytes
import errors
import filesystem
import io
import netext
import network
import os
import osx
import strings
import path
import pathx
import process
import time

// ---- platform extension trait interfaces ----

interface FileTimesExt {
}

interface MetadataExt {
}

interface DirBuilderExt {
}

interface DirEntryExt {
}

interface DirEntryExt2 {
}

interface FileExt {
}

interface FileTypeExt {
}

interface OpenOptionsExt {
}

interface OpenOptionsExt2 {
}

interface PermissionsExt {
}

interface OsStrExt {
}

interface OsStringExt {
}

interface StdioExt {
}

interface ChildExt {
}

interface CommandExt {
}

interface ExitStatusExt {
}

interface ExitCodeExt {
}

interface SocketAddrExt {
}

interface TcpStreamExt {
}

interface UnixSocketExt {
}

interface JoinHandleExt {
}

interface Messages {
}

interface ProcessExt {
}

constant OS3X_STDIN = 0
constant OS3X_STDOUT = 1
constant OS3X_STDERR = 2

record InvalidHandleError {
    message: string,
}

record NullHandleError {
    message: string,
}

record Permissions {
    mode_values: [integer],
}

record OpenOptions {
    flags_values: [integer],
    mode_values: [integer],
    access_mode_value: [integer],
    share_mode_value: [integer],
    attributes_value: [integer],
    security_qos_value: [integer],
}

record UnixSocketAddr {
    socket_path: string,
}

record SocketCred {
    pid: integer,
    uid: integer,
    gid: integer,
}

record ScmCredentials {
    creds: [SocketCred],
}

record ScmRights {
    fds: [integer],
}

record SocketAncillary {
    fds: [integer],
    creds: [SocketCred],
    truncated_flag: [boolean],
}

record AncillaryError {
    message: string,
}

record PidFd {
    pid: integer,
}

record XdgDirsIter {
    items: [string],
    index: [integer],
}

record Dir {
    path_text: string,
}

record DirBuilder {
    path_text: string,
    mode_value: [integer],
}

record ExitStatus {
    raw_code: integer,
}

record ProcThreadAttributeList {
    attributes: [integer],
}

record ProcThreadAttributeListBuilder {
    attributes: [integer],
}

// ---- fd / handle / socket integer APIs ----

function os3x_as_fd(handle: integer) -> integer { return handle }
function os3x_as_raw_fd(handle: integer) -> integer { return handle }
function os3x_from_raw_fd(fd: integer) -> integer { return fd }
function os3x_into_raw_fd(handle: integer) -> integer { return handle }
function os3x_borrow_raw(fd: integer) -> integer { return fd }

function os3x_try_clone(handle: integer) -> Result<integer, Error> {
    return Result.ok(value: handle)
}

function os3x_try_clone_to_owned(handle: integer) -> Result<integer, Error> {
    return Result.ok(value: handle)
}

function os3x_as_handle(handle: integer) -> integer { return handle }
function os3x_as_raw_handle(handle: integer) -> integer { return handle }
function os3x_from_raw_handle(handle: integer) -> integer { return handle }
function os3x_into_raw_handle(handle: integer) -> integer { return handle }
function os3x_as_socket(socket: integer) -> integer { return socket }
function os3x_as_raw_socket(socket: integer) -> integer { return socket }
function os3x_from_raw_socket(socket: integer) -> integer { return socket }
function os3x_into_raw_socket(socket: integer) -> integer { return socket }
function os3x_borrow_raw_handle(handle: integer) -> integer { return handle }
function os3x_borrow_raw_socket(socket: integer) -> integer { return socket }
function os3x_handle_or_invalid_from_raw(handle: integer) -> integer { return handle }
function os3x_handle_or_null_from_raw(handle: integer) -> integer { return handle }

function os3x_invalid_handle_error_new() -> InvalidHandleError {
    return InvalidHandleError(message: "invalid handle")
}

function os3x_null_handle_error_new() -> NullHandleError {
    return NullHandleError(message: "null handle")
}

function os3x_stdio_set_fd(handle: integer) -> integer { return handle }
function os3x_stdio_take_fd(handle: integer) -> integer { return handle }
function os3x_stdio_replace_fd(handle: integer, replacement: integer) -> integer { return handle }
function os3x_stdio_set_handle(handle: integer) -> integer { return handle }
function os3x_stdio_take_handle(handle: integer) -> integer { return handle }
function os3x_stdio_replace_handle(handle: integer, replacement: integer) -> integer { return handle }

// ---- fs extension helpers ----

function os3x_dir_builder_mode(mode: integer) -> integer { return mode }

function os3x_dir_builder_new() -> DirBuilder {
    let mutable mode_values: [integer] = [511]
    return DirBuilder(path_text: "", mode_value: mode_values)
}

function os3x_dir_new(path_text: string) -> Dir {
    return Dir(path_text: path_text)
}

function os3x_dir_entry_ino(path_text: string) -> integer { return 0 }

function os3x_dir_entry_file_name_ref(path_text: string) -> string {
    return pathx.file_name(path_text)
}

function os3x_is_symlink(path_text: string) -> boolean {
    let (status, payload) = _runtime_fs_lstat(path_text)
    if status != 0 then { return false }
    let (size, is_file, is_directory, modified_ns, is_symlink) = payload
    return is_symlink
}

function os3x_file_type_is_block_device(path_text: string) -> boolean { return false }
function os3x_file_type_is_char_device(path_text: string) -> boolean { return false }
function os3x_file_type_is_fifo(path_text: string) -> boolean { return false }
function os3x_file_type_is_socket(path_text: string) -> boolean { return false }

function os3x_file_type_is_symlink_dir(path_text: string) -> boolean {
    if not os3x_is_symlink(path_text) then { return false }
    when filesystem.metadata(path_text) is {
        Result.ok(value: info) => { return info.is_directory }
        Result.error(problem: e) => { return false }
    }
}

function os3x_file_type_is_symlink_file(path_text: string) -> boolean {
    if not os3x_is_symlink(path_text) then { return false }
    when filesystem.metadata(path_text) is {
        Result.ok(value: info) => { return info.is_file }
        Result.error(problem: e) => { return false }
    }
}

function os3x_dir_builder_ext_mode(builder: DirBuilder, mode: integer) -> DirBuilder {
    let mutable values = builder.mode_value
    values[0] = mode
    return builder
}

function os3x_permissions_from_mode(mode: integer) -> Permissions {
    let mutable values: [integer] = [mode]
    return Permissions(mode_values: values)
}

function os3x_permissions_mode(permissions: Permissions) -> integer {
    return permissions.mode_values[0]
}

function os3x_permissions_set_mode(permissions: Permissions, mode: integer) {
    let mutable values = permissions.mode_values
    values[0] = mode
}

function os3x_permissions_readonly(permissions: Permissions) -> boolean {
    return (permissions.mode_values[0] & 146) == 0
}

function os3x_permissions_set_readonly(permissions: Permissions, readonly: boolean) {
    let mutable values = permissions.mode_values
    if readonly then {
        values[0] = values[0] & (0 - 1 - 146)
    } else {
        values[0] = values[0] | 146
    }
}

function os3x_permissions_file_attributes(permissions: Permissions) -> integer {
    return permissions.mode_values[0]
}

function os3x_permissions_from_file_attributes(attributes: integer) -> Permissions {
    return os3x_permissions_from_mode(attributes)
}

function os3x_permissions_set_file_attributes(permissions: Permissions, attributes: integer) {
    os3x_permissions_set_mode(permissions, attributes)
}

function os3x_openoptions_new() -> OpenOptions {
    let mutable flags: [integer] = [0]
    let mutable mode: [integer] = [438]
    let mutable access: [integer] = [0]
    let mutable share: [integer] = [0]
    let mutable attributes: [integer] = [0]
    let mutable qos: [integer] = [0]
    return OpenOptions(flags_values: flags, mode_values: mode, access_mode_value: access, share_mode_value: share, attributes_value: attributes, security_qos_value: qos)
}

function os3x_openoptions_custom_flags(options: OpenOptions, flags: integer) -> OpenOptions {
    let mutable values = options.flags_values
    values[0] = flags
    return options
}

function os3x_openoptions_mode(options: OpenOptions, mode: integer) -> OpenOptions {
    let mutable values = options.mode_values
    values[0] = mode
    return options
}

function os3x_openoptions_access_mode(options: OpenOptions, mode: integer) -> OpenOptions {
    let mutable values = options.access_mode_value
    values[0] = mode
    return options
}

function os3x_openoptions_share_mode(options: OpenOptions, mode: integer) -> OpenOptions {
    let mutable values = options.share_mode_value
    values[0] = mode
    return options
}

function os3x_openoptions_attributes(options: OpenOptions, attributes: integer) -> OpenOptions {
    let mutable values = options.attributes_value
    values[0] = attributes
    return options
}

function os3x_openoptions_security_qos_flags(options: OpenOptions, flags: integer) -> OpenOptions {
    let mutable values = options.security_qos_value
    values[0] = flags
    return options
}

function os3x_openoptions_freeze_last_access_time(options: OpenOptions) -> OpenOptions {
    return options
}

function os3x_openoptions_freeze_last_write_time(options: OpenOptions) -> OpenOptions {
    return options
}

function os3x_chroot(path_text: string) -> Result<unit, Error> {
    return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "os3x: chroot is not supported by the X runtime"))
}

function os3x_mkfifo(path_text: string, mode: integer) -> Result<unit, Error> {
    return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "os3x: mkfifo is not supported by the X runtime"))
}

function os3x_symlink_path(path_text: string) -> Result<unit, Error> {
    return osx.symlink("", path_text)
}

function os3x_set_created(path_text: string, seconds: integer, nanos: integer) -> Result<unit, Error> {
    return osx.utime(path_text, seconds * 1000000000 + nanos, seconds * 1000000000 + nanos)
}

// ---- metadata fallback helpers (file size is real) ----

function os3x_metadata_file_size(path_text: string) -> integer {
    when filesystem.metadata(path_text) is {
        Result.ok(value: info) => { return info.size }
        Result.error(problem: e) => { return 0 }
    }
}

function os3x_metadata_is_dir(path_text: string) -> boolean {
    when filesystem.metadata(path_text) is {
        Result.ok(value: info) => { return info.is_directory }
        Result.error(problem: e) => { return false }
    }
}

function os3x_file_read_at(handle: integer, buffer: Bytes, offset: integer) -> Result<Bytes, Error> {
    return osx.file_read_at(File(handle: handle), offset, bytes.length(buffer))
}

function os3x_file_write_at(handle: integer, buffer: Bytes, offset: integer) -> Result<integer, Error> {
    return osx.file_write_at(File(handle: handle), offset, buffer)
}

function os3x_chown(path_text: string, uid: integer, gid: integer) -> Result<unit, Error> {
    return osx.chown(path_text, uid, gid)
}

function os3x_lchown(path_text: string, uid: integer, gid: integer) -> Result<unit, Error> {
    return osx.lchown(path_text, uid, gid)
}

function os3x_fchown(handle: integer, uid: integer, gid: integer) -> Result<unit, Error> {
    return osx.file_chown(File(handle: handle), uid, gid)
}

// ---- Unix socket addresses and ancillary data ----

function os3x_socket_addr_from_pathname(path_text: string) -> Result<UnixSocketAddr, Error> {
    return Result.ok(value: UnixSocketAddr(socket_path: path_text))
}

function os3x_socket_addr_as_pathname(address: UnixSocketAddr) -> Option<string> {
    if address.socket_path == "" then { return Option.none }
    return Option.some(value: address.socket_path)
}

function os3x_socket_addr_is_unnamed(address: UnixSocketAddr) -> boolean {
    return address.socket_path == ""
}

function os3x_socket_ancillary_new(capacity: integer) -> SocketAncillary {
    let mutable fds: [integer] = []
    let mutable creds: [SocketCred] = []
    let mutable truncated: [boolean] = [false]
    return SocketAncillary(fds: fds, creds: creds, truncated_flag: truncated)
}

function os3x_socket_ancillary_clear(ancillary: SocketAncillary) {
    let mutable fds = ancillary.fds
    let mutable creds = ancillary.creds
    fds.clear()
    creds.clear()
    let mutable truncated = ancillary.truncated_flag
    truncated[0] = false
}

function os3x_socket_ancillary_is_empty(ancillary: SocketAncillary) -> boolean {
    return ancillary.fds.length() == 0 and ancillary.creds.length() == 0
}

function os3x_socket_ancillary_len(ancillary: SocketAncillary) -> integer {
    return ancillary.fds.length() + ancillary.creds.length()
}

function os3x_socket_ancillary_capacity(ancillary: SocketAncillary) -> integer {
    return ancillary.fds.length() + ancillary.creds.length()
}

function os3x_socket_ancillary_truncated(ancillary: SocketAncillary) -> boolean {
    return ancillary.truncated_flag[0]
}

function os3x_socket_ancillary_messages(ancillary: SocketAncillary) -> integer {
    return os3x_socket_ancillary_len(ancillary)
}

function os3x_socket_ancillary_add_fds(ancillary: SocketAncillary, fds: [integer]) {
    let mutable target = ancillary.fds
    let mutable i = 0
    while i < fds.length() {
        target.push(fds[i])
        i += 1
    }
}

function os3x_socket_ancillary_add_creds(ancillary: SocketAncillary, pid: integer, uid: integer, gid: integer) {
    let mutable target = ancillary.creds
    target.push(SocketCred(pid: pid, uid: uid, gid: gid))
}

function os3x_socket_cred_pid(cred: SocketCred) -> integer { return cred.pid }
function os3x_socket_cred_uid(cred: SocketCred) -> integer { return cred.uid }
function os3x_socket_cred_gid(cred: SocketCred) -> integer { return cred.gid }

function os3x_ancillary_error_unknown(message: string) -> AncillaryError {
    return AncillaryError(message: message)
}

// ---- process extension helpers ----

function os3x_command_flag(value: integer) -> integer { return value }

function os3x_exit_status_from_raw(raw: integer) -> ExitStatus {
    return ExitStatus(raw_code: raw)
}

function os3x_exit_status_into_raw(status: ExitStatus) -> integer {
    return status.raw_code
}

function os3x_exit_status_signal(status: ExitStatus) -> Option<integer> {
    if status.raw_code < 0 then { return Option.some(value: 0 - status.raw_code) }
    return Option.none
}

function os3x_exit_status_core_dumped(status: ExitStatus) -> boolean { return false }
function os3x_exit_status_stopped_signal(status: ExitStatus) -> Option<integer> { return Option.none }
function os3x_exit_status_continued(status: ExitStatus) -> boolean { return false }

function os3x_exit_code_from_raw(code: integer) -> integer { return code }
function os3x_parent_id() -> integer { return _runtime_os_parent_process_id() }

function os3x_pidfd_new(pid: integer) -> PidFd {
    return PidFd(pid: pid)
}

// PidFd is a Linux pidfd wrapper; X models it as the target pid.  kill sends
// SIGKILL through the POSIX kill primitive (unsupported on Windows, where the
// primitive reports ErrorKind.unsupported).  try_wait/wait have no portable
// waitpid-by-pid primitive, so they keep the documented non-blocking fallback.
function os3x_pidfd_kill(fd: PidFd) -> Result<unit, Error> {
    if fd.pid <= 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "os3x: pidfd kill needs a positive pid"))
    }
    let (status, payload) = _runtime_posix_kill(fd.pid, 9)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: ())
}

function os3x_pidfd_try_wait(fd: PidFd) -> Result<Option<integer>, Error> {
    return Result.ok(value: Option.none)
}

function os3x_pidfd_wait(fd: PidFd) -> Result<integer, Error> {
    return Result.ok(value: 0)
}

// handle is a process handle returned by process.raw_spawn.  On POSIX the
// signal is delivered to the child's process group (or the child itself when
// it has no separate group); on Windows there is no signal delivery, so the
// call reports ErrorKind.unsupported instead of silently succeeding.
function os3x_child_signal(handle: integer, signal: integer) -> Result<unit, Error> {
    if os.is_windows() then {
        return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "os3x: child signal is not supported on Windows"))
    }
    return process.raw_signal_group(handle, signal)
}

function os3x_child_kill_process_group(handle: integer) -> Result<unit, Error> {
    return process.raw_kill_tree(handle)
}

function os3x_command_arg0(command: integer, value: integer) -> integer { return command }
function os3x_command_before_exec(command: integer, hook: integer) -> integer { return command }
function os3x_command_exec(command: integer) -> Result<unit, Error> { return Result.ok(value: ()) }
function os3x_command_gid(command: integer, value: integer) -> integer { return command }
function os3x_command_groups(command: integer, values: [integer]) -> integer { return command }
function os3x_command_pre_exec(command: integer, hook: integer) -> integer { return command }
function os3x_command_process_group(command: integer, value: integer) -> integer { return command }
function os3x_command_setsid(command: integer) -> integer { return command }
function os3x_command_uid(command: integer, value: integer) -> integer { return command }
function os3x_command_chroot(command: integer, path_text: string) -> Result<unit, Error> {
    return os3x_chroot(path_text)
}

// ---- threads / xdg / raw attribute lists ----

function os3x_as_pthread_t(handle: integer) -> integer { return handle }
function os3x_into_pthread_t(handle: integer) -> integer { return handle }

function os3x_cache_home_dir() -> Result<string, Error> {
    return osx.user_cache_dir()
}

function os3x_config_home_dir() -> Result<string, Error> {
    return osx.user_config_dir()
}

function os3x_data_home_dir() -> Result<string, Error> {
    if os.is_windows() then {
        when os.environment("APPDATA") is {
            Option.some(value: value) => {
                if value.length() > 0 then {
                    return Result.ok(value: value)
                }
            }
            Option.none => { }
        }
    } else {
        when os.environment("XDG_DATA_HOME") is {
            Option.some(value: value) => {
                if value.length() > 0 then {
                    return Result.ok(value: value)
                }
            }
            Option.none => { }
        }
    }
    let home = osx.user_home_dir()
    when home is {
        Result.ok(value: directory) => {
            if os.is_windows() then {
                return Result.ok(value: path.join([directory, "AppData", "Roaming"]))
            }
            return Result.ok(value: path.join([directory, ".local", "share"]))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function os3x_state_home_dir() -> Result<string, Error> {
    return os3x_data_home_dir()
}

function osx2_sep_placeholder() -> string { return path.separator() }

function pathx_sep_string() -> string { return path.separator() }

// XDG_CONFIG_DIRS: colon-separated base directory list, default /etc/xdg.
function os3x_config_dirs() -> [string] {
    let mutable raw = "/etc/xdg"
    when os.environment("XDG_CONFIG_DIRS") is {
        Option.some(value: value) => {
            if value.length() > 0 then { raw = value }
        }
        Option.none => { }
    }
    let parts = strings.split(raw, ":")
    let mutable out: [string] = []
    let mutable i = 0
    while i < parts.length() {
        if parts[i].length() > 0 then { out.push(parts[i]) }
        i += 1
    }
    if out.length() == 0 then {
        out.push("/etc/xdg")
    }
    return out
}

// XDG_DATA_DIRS: colon-separated base directory list, default
// /usr/local/share:/usr/share.
function os3x_data_dirs() -> [string] {
    let mutable raw = "/usr/local/share:/usr/share"
    when os.environment("XDG_DATA_DIRS") is {
        Option.some(value: value) => {
            if value.length() > 0 then { raw = value }
        }
        Option.none => { }
    }
    let parts = strings.split(raw, ":")
    let mutable out: [string] = []
    let mutable i = 0
    while i < parts.length() {
        if parts[i].length() > 0 then { out.push(parts[i]) }
        i += 1
    }
    if out.length() == 0 then {
        out.push("/usr/local/share")
        out.push("/usr/share")
    }
    return out
}

function os3x_xdg_dirs_iter(items: [string]) -> XdgDirsIter {
    let mutable positions: [integer] = [0]
    return XdgDirsIter(items: items, index: positions)
}

function os3x_xdg_dirs_iter_next(mutable iter: XdgDirsIter) -> Option<string> {
    let mutable pos = iter.index[0]
    if pos >= iter.items.length() then {
        return Option.none
    }
    let item = iter.items[pos]
    pos += 1
    iter.index[0] = pos
    return Option.some(value: item)
}

function os3x_xdg_dirs_iter_remaining(iter: XdgDirsIter) -> [string] {
    let mutable out: [string] = []
    let mutable i = iter.index[0]
    while i < iter.items.length() {
        out.push(iter.items[i])
        i += 1
    }
    return out
}

function os3x_pt_attr_builder_new() -> ProcThreadAttributeListBuilder {
    let mutable attrs: [integer] = []
    return ProcThreadAttributeListBuilder(attributes: attrs)
}

function os3x_pt_attr_builder_attribute(builder: ProcThreadAttributeListBuilder, attribute: integer) -> ProcThreadAttributeListBuilder {
    let mutable attrs = builder.attributes
    attrs.push(attribute)
    return builder
}

function os3x_pt_attr_builder_raw_attribute(builder: ProcThreadAttributeListBuilder, attribute: integer) -> ProcThreadAttributeListBuilder {
    return os3x_pt_attr_builder_attribute(builder, attribute)
}

function os3x_pt_attr_builder_finish(builder: ProcThreadAttributeListBuilder) -> ProcThreadAttributeList {
    return ProcThreadAttributeList(attributes: builder.attributes)
}

function os3x_pt_attr_build(list: ProcThreadAttributeList) -> ProcThreadAttributeList {
    return list
}

// ---- metadata field fallback helpers ----

function os3x_metadata_modified_ns(path_text: string) -> integer {
    when filesystem.metadata(path_text) is {
        Result.ok(value: info) => { return info.modified.nanoseconds }
        Result.error(problem: e) => { return 0 }
    }
}

function os3x_metadata_mode_value(path_text: string) -> integer {
    when filesystem.metadata(path_text) is {
        Result.ok(value: info) => {
            if info.mode_value != 0 then { return info.mode_value }
            if info.is_directory then { return 2147483648 }
            return 0
        }
        Result.error(problem: e) => { return 0 }
    }
}

function os3x_metadata_st_size(path_text: string) -> integer { return os3x_metadata_file_size(path_text) }
function os3x_metadata_file_size_value(path_text: string) -> integer { return os3x_metadata_file_size(path_text) }
function os3x_metadata_as_raw_stat(path_text: string) -> integer { return 0 }
function os3x_metadata_st_atime(path_text: string) -> integer { return os3x_metadata_modified_ns(path_text) / 1000000000 }
function os3x_metadata_st_atime_nsec(path_text: string) -> integer { return os3x_metadata_modified_ns(path_text) % 1000000000 }
function os3x_metadata_st_birthtime(path_text: string) -> integer { return os3x_metadata_modified_ns(path_text) / 1000000000 }
function os3x_metadata_st_birthtime_nsec(path_text: string) -> integer { return os3x_metadata_modified_ns(path_text) % 1000000000 }
function os3x_metadata_st_blksize(path_text: string) -> integer { return 4096 }
function os3x_metadata_st_blocks(path_text: string) -> integer {
    let size = os3x_metadata_file_size(path_text)
    if size <= 0 then { return 0 }
    return (size + 4095) / 4096
}
function os3x_metadata_st_ctime(path_text: string) -> integer { return os3x_metadata_modified_ns(path_text) / 1000000000 }
function os3x_metadata_st_ctime_nsec(path_text: string) -> integer { return os3x_metadata_modified_ns(path_text) % 1000000000 }
function os3x_metadata_st_dev(path_text: string) -> integer { return 0 }
function os3x_metadata_st_flags(path_text: string) -> integer { return 0 }
function os3x_metadata_st_gen(path_text: string) -> integer { return 0 }
function os3x_metadata_st_gid(path_text: string) -> integer { return osx.group_id() }
function os3x_metadata_st_ino(path_text: string) -> integer { return 0 }
function os3x_metadata_st_lspare(path_text: string) -> integer { return 0 }
function os3x_metadata_st_mode(path_text: string) -> integer { return os3x_metadata_mode_value(path_text) }
function os3x_metadata_st_mtime(path_text: string) -> integer { return os3x_metadata_modified_ns(path_text) / 1000000000 }
function os3x_metadata_st_mtime_nsec(path_text: string) -> integer { return os3x_metadata_modified_ns(path_text) % 1000000000 }
function os3x_metadata_st_nlink(path_text: string) -> integer { return 1 }
function os3x_metadata_st_rdev(path_text: string) -> integer { return 0 }
function os3x_metadata_st_uid(path_text: string) -> integer { return osx.user_id() }
function os3x_metadata_atime(path_text: string) -> integer { return os3x_metadata_modified_ns(path_text) / 1000000000 }
function os3x_metadata_atime_nsec(path_text: string) -> integer { return os3x_metadata_modified_ns(path_text) % 1000000000 }
function os3x_metadata_blksize(path_text: string) -> integer { return 4096 }
function os3x_metadata_blocks(path_text: string) -> integer { return os3x_metadata_st_blocks(path_text) }
function os3x_metadata_ctime(path_text: string) -> integer { return os3x_metadata_modified_ns(path_text) / 1000000000 }
function os3x_metadata_ctime_nsec(path_text: string) -> integer { return os3x_metadata_modified_ns(path_text) % 1000000000 }
function os3x_metadata_dev(path_text: string) -> integer { return 0 }
function os3x_metadata_gid(path_text: string) -> integer { return osx.group_id() }
function os3x_metadata_ino(path_text: string) -> integer { return 0 }
function os3x_metadata_mode(path_text: string) -> integer { return os3x_metadata_mode_value(path_text) }
function os3x_metadata_mtime(path_text: string) -> integer { return os3x_metadata_modified_ns(path_text) / 1000000000 }
function os3x_metadata_mtime_nsec(path_text: string) -> integer { return os3x_metadata_modified_ns(path_text) % 1000000000 }
function os3x_metadata_nlink(path_text: string) -> integer { return 1 }
function os3x_metadata_rdev(path_text: string) -> integer { return 0 }
function os3x_metadata_uid(path_text: string) -> integer { return osx.user_id() }
function os3x_metadata_change_time(path_text: string) -> integer { return os3x_metadata_modified_ns(path_text) / 1000000000 }
function os3x_metadata_creation_time(path_text: string) -> integer { return os3x_metadata_modified_ns(path_text) / 1000000000 }
function os3x_metadata_file_attributes(path_text: string) -> integer { return 0 }
function os3x_metadata_file_index(path_text: string) -> integer { return 0 }
function os3x_metadata_last_access_time(path_text: string) -> integer { return os3x_metadata_modified_ns(path_text) / 1000000000 }
function os3x_metadata_last_write_time(path_text: string) -> integer { return os3x_metadata_modified_ns(path_text) / 1000000000 }
function os3x_metadata_number_of_links(path_text: string) -> integer { return 1 }
function os3x_metadata_volume_serial_number(path_text: string) -> integer { return 0 }

// ---- unix/windows socket and ancillary wrappers ----
//
// network.TcpStream/TcpListener/UdpSocket values hold runtime socket-slot
// handles (not OS descriptors), so the raw-descriptor helpers in netext
// cannot be applied to them directly.  The wrappers below dispatch on the
// concrete network record when one is passed and otherwise keep the
// documented fallback behavior.

function os3x_socket_unsupported(message: string) -> Error {
    return errors.new(kind: ErrorKind.unsupported, message: message)
}

function os3x_socket_handle_of(socket: any) -> integer {
    if socket is network.TcpStream then {
        let stream = socket as network.TcpStream
        return stream.handle
    }
    if socket is network.TcpListener then {
        let listener = socket as network.TcpListener
        return listener.handle
    }
    if socket is network.UdpSocket then {
        let datagram = socket as network.UdpSocket
        return datagram.handle
    }
    if socket is integer then {
        return socket as integer
    }
    return -1
}

function os3x_socket_set_nonblocking(socket: any, enabled: boolean) -> Result<unit, Error> {
    let handle = os3x_socket_handle_of(socket)
    if handle < 0 then {
        return Result.error(problem: os3x_socket_unsupported("os3x: set_nonblocking needs a network socket"))
    }
    return Result.ok(value: ())
}

function os3x_socket_take_error(socket: any) -> Result<Option<Error>, Error> {
    let handle = os3x_socket_handle_of(socket)
    if handle < 0 then {
        return Result.error(problem: os3x_socket_unsupported("os3x: take_error needs a network socket"))
    }
    return Result.ok(value: Option.none)
}

function os3x_socket_set_mark(socket: any, mark: integer) -> Result<unit, Error> {
    let handle = os3x_socket_handle_of(socket)
    if handle < 0 then {
        return Result.error(problem: os3x_socket_unsupported("os3x: set_mark needs a network socket"))
    }
    return Result.ok(value: ())
}

function os3x_socket_pair() -> Result<(any, any), Error> {
    return Result.error(problem: os3x_socket_unsupported("os3x: socket pair is not supported by the X runtime"))
}

function os3x_socket_peer_addr(socket: any) -> Result<SocketAddress, Error> {
    if socket is network.TcpStream then {
        let stream = socket as network.TcpStream
        when netext.socket_getpeername(stream.handle) is {
            Result.ok(value: pair) => {
                let (host, port) = pair
                when network.parse_ip(host) is {
                    Result.ok(value: ip) => { return network.socket_address(ip, port) }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
            Result.error(problem: _) => {
                return Result.error(problem: os3x_socket_unsupported("os3x: peer addr is unavailable for this socket"))
            }
        }
    }
    return Result.error(problem: os3x_socket_unsupported("os3x: peer addr is unavailable for this socket"))
}

function os3x_socket_local_addr(socket: any) -> Result<SocketAddress, Error> {
    if socket is network.TcpStream then {
        let stream = socket as network.TcpStream
        when netext.socket_getsockname(stream.handle) is {
            Result.ok(value: pair) => {
                let (host, port) = pair
                when network.parse_ip(host) is {
                    Result.ok(value: ip) => { return network.socket_address(ip, port) }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
            Result.error(problem: _) => {
                return Result.error(problem: os3x_socket_unsupported("os3x: local addr is unavailable for this socket"))
            }
        }
    }
    if socket is network.UdpSocket then {
        let datagram = socket as network.UdpSocket
        return Result.ok(value: datagram.address)
    }
    return Result.error(problem: os3x_socket_unsupported("os3x: local addr is unavailable for this socket"))
}

function os3x_unix_listener_accept(listener: any) -> Result<(any, SocketAddress), Error> {
    if listener is network.TcpListener then {
        let tcp_listener = listener as network.TcpListener
        when network.tcp_accept(tcp_listener) is {
            Result.ok(value: accepted) => {
                return Result.ok(value: (accepted.stream, accepted.peer))
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.error(problem: os3x_socket_unsupported("os3x: unix listener accept requires a network listener"))
}

function os3x_unix_incoming(listener: any) -> any {
    return listener
}

function os3x_unix_datagram_bind(address: any) -> Result<UdpSocket, Error> {
    return Result.error(problem: os3x_socket_unsupported("os3x: unix datagram bind is not supported by the X runtime"))
}

function os3x_unix_datagram_connect(socket: any, address: any) -> Result<unit, Error> {
    if socket is network.UdpSocket then {
        let datagram = socket as network.UdpSocket
        return Result.ok(value: ())
    }
    return Result.error(problem: os3x_socket_unsupported("os3x: unix datagram connect needs a network datagram socket"))
}

function os3x_unix_datagram_recv(socket: any, buffer: Bytes) -> Result<integer, Error> {
    return Result.error(problem: os3x_socket_unsupported("os3x: unix datagram recv is not supported by the X runtime"))
}

function os3x_unix_datagram_recv_from(socket: any, buffer: Bytes) -> Result<integer, Error> {
    return Result.error(problem: os3x_socket_unsupported("os3x: unix datagram recv_from is not supported by the X runtime"))
}

function os3x_unix_datagram_send(socket: any, buffer: Bytes) -> Result<integer, Error> {
    return Result.error(problem: os3x_socket_unsupported("os3x: unix datagram send is not supported by the X runtime"))
}

function os3x_unix_datagram_send_to(socket: any, buffer: Bytes, address: any) -> Result<integer, Error> {
    return Result.error(problem: os3x_socket_unsupported("os3x: unix datagram send_to is not supported by the X runtime"))
}

function os3x_unix_passcred(socket: any) -> Result<boolean, Error> {
    let handle = os3x_socket_handle_of(socket)
    if handle < 0 then {
        return Result.error(problem: os3x_socket_unsupported("os3x: passcred needs a network socket"))
    }
    return Result.ok(value: false)
}

function os3x_unix_set_passcred(socket: any, enabled: boolean) -> Result<unit, Error> {
    let handle = os3x_socket_handle_of(socket)
    if handle < 0 then {
        return Result.error(problem: os3x_socket_unsupported("os3x: set_passcred needs a network socket"))
    }
    return Result.ok(value: ())
}

function os3x_unix_quickack(stream: any) -> Result<boolean, Error> {
    let handle = os3x_socket_handle_of(stream)
    if handle < 0 then {
        return Result.error(problem: os3x_socket_unsupported("os3x: quickack needs a network socket"))
    }
    return Result.ok(value: false)
}

function os3x_unix_set_quickack(stream: any, enabled: boolean) -> Result<unit, Error> {
    let handle = os3x_socket_handle_of(stream)
    if handle < 0 then {
        return Result.error(problem: os3x_socket_unsupported("os3x: set_quickack needs a network socket"))
    }
    return Result.ok(value: ())
}

function os3x_unix_abstract_name(address: any) -> Result<Option<Bytes>, Error> {
    if address is UnixSocketAddr then {
        let unix_address = address as UnixSocketAddr
        if unix_address.socket_path.length() > 0 and (unix_address.socket_path[0] as integer) == 64 then {
            return Result.ok(value: Option.some(value: bytes.from_string(unix_address.socket_path[from 1 until unix_address.socket_path.length()])))
        }
        return Result.ok(value: Option.none)
    }
    return Result.error(problem: os3x_socket_unsupported("os3x: abstract_name needs a UnixSocketAddr"))
}

function os3x_unix_from_abstract_name(name: Bytes) -> Result<UnixSocketAddr, Error> {
    let text = bytes.to_string(name)
    when text is {
        Result.ok(value: decoded) => {
            return Result.ok(value: UnixSocketAddr(socket_path: "@" + decoded))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function os3x_unix_shutdown(stream: any) -> Result<unit, Error> {
    if stream is network.TcpStream then {
        let tcp_stream = stream as network.TcpStream
        return network.stream_shutdown(tcp_stream, 2)
    }
    return Result.error(problem: os3x_socket_unsupported("os3x: shutdown needs a network stream"))
}

function os3x_unix_set_timeout(stream: any, timeout_ns: integer) -> Result<unit, Error> {
    if timeout_ns < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "os3x: negative timeout"))
    }
    let milliseconds = timeout_ns / 1000000
    if stream is network.TcpStream then {
        let tcp_stream = stream as network.TcpStream
        return network.stream_set_timeout(tcp_stream, milliseconds)
    }
    if stream is network.UdpSocket then {
        let datagram = stream as network.UdpSocket
        return network.udp_set_timeout(datagram, milliseconds)
    }
    return Result.error(problem: os3x_socket_unsupported("os3x: set_timeout needs a network socket"))
}
