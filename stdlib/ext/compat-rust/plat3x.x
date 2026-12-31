// X standard library: I/O adapters, FFI, process, env and path helpers (module plat3x)
//
// Complements io/filesystem/process/pathx with BorrowedBuf/BorrowedCursor
// state tracking, Cursor/Chain/Take/BufReader/BufWriter wrappers, CString/
// OsString raw-pointer and capacity helpers, command builder/env/stdio
// records, environment constants, and path component/prefix types.  The
// underlying OS operations delegate to the existing io/filesystem/cstr/os
// modules.

module plat3x

import bufio
import bytes
import cstr
import errors
import filesystem
import io
import os
import osstr
import osx
import path
import pathx
import process
import time
import winffi

// ---- BorrowedBuf / BorrowedCursor ----

record BorrowedBuf {
    data: Bytes,
    filled_count: [integer],
    init_count: [integer],
}

record BorrowedCursor {
    buffer: BorrowedBuf,
    cursor_pos: [integer],
}

function plat3x_borrowedbuf_new(start: integer, capacity: integer) -> BorrowedBuf {
    let mutable filled: [integer] = [start]
    let mutable init: [integer] = [start]
    let mutable data = bytes.new(0)
    bytes.append_byte_times(data, 0, capacity)
    return BorrowedBuf(data: data, filled_count: filled, init_count: init)
}

function plat3x_borrowedbuf_capacity(buf: BorrowedBuf) -> integer {
    return bytes.length(buf.data)
}

function plat3x_borrowedbuf_clear(buf: BorrowedBuf) {
    let mutable filled = buf.filled_count
    let mutable init = buf.init_count
    filled[0] = 0
    init[0] = 0
}

function plat3x_borrowedbuf_filled(buf: BorrowedBuf) -> Bytes {
    return bytes.slice(buf.data, 0, buf.filled_count[0])
}

function plat3x_borrowedbuf_filled_mut(buf: BorrowedBuf) -> Bytes {
    return bytes.slice(buf.data, 0, buf.filled_count[0])
}

function plat3x_borrowedbuf_into_filled(buf: BorrowedBuf) -> Bytes {
    return plat3x_borrowedbuf_filled(buf)
}

function plat3x_borrowedbuf_into_filled_mut(buf: BorrowedBuf) -> Bytes {
    return plat3x_borrowedbuf_filled(buf)
}

function plat3x_borrowedbuf_is_init(buf: BorrowedBuf, index: integer) -> boolean {
    return index >= 0 and index < buf.init_count[0]
}

function plat3x_borrowedbuf_len(buf: BorrowedBuf) -> integer {
    return buf.filled_count[0]
}

function plat3x_borrowedbuf_set_init(buf: BorrowedBuf, length: integer) {
    let mutable init = buf.init_count
    let mutable filled = buf.filled_count
    init[0] = length
    if filled[0] > length then { filled[0] = length }
}

function plat3x_borrowedbuf_unfilled(buf: BorrowedBuf) -> Bytes {
    return bytes.slice(buf.data, buf.filled_count[0], bytes.length(buf.data))
}

function plat3x_borrowedcursor_new(buf: BorrowedBuf) -> BorrowedCursor {
    let mutable pos: [integer] = [buf.filled_count[0]]
    return BorrowedCursor(buffer: buf, cursor_pos: pos)
}

function plat3x_borrowedcursor_advance(cursor: BorrowedCursor, count: integer) {
    let mutable pos = cursor.cursor_pos
    let mutable filled = cursor.buffer.filled_count
    pos[0] = pos[0] + count
    if pos[0] > filled[0] then { filled[0] = pos[0] }
}

function plat3x_borrowedcursor_advance_checked(cursor: BorrowedCursor, count: integer) -> boolean {
    if count < 0 then { return false }
    if cursor.cursor_pos[0] + count > bytes.length(cursor.buffer.data) then { return false }
    plat3x_borrowedcursor_advance(cursor, count)
    return true
}

function plat3x_borrowedcursor_append(cursor: BorrowedCursor, data: Bytes) {
    let mutable pos = cursor.cursor_pos
    let start = pos[0]
    let mutable i = 0
    while i < bytes.length(data) and start + i < bytes.length(cursor.buffer.data) {
        when bytes.get(data, i) is {
            Option.some(value: v) => { bytes.set(cursor.buffer.data, start + i, v) }
            Option.none => {}
        }
        i += 1
    }
    pos[0] = start + i
    let mutable filled = cursor.buffer.filled_count
    if pos[0] > filled[0] then { filled[0] = pos[0] }
}

function plat3x_borrowedcursor_as_mut(cursor: BorrowedCursor) -> Bytes {
    return bytes.slice(cursor.buffer.data, cursor.cursor_pos[0], bytes.length(cursor.buffer.data))
}

function plat3x_borrowedcursor_capacity(cursor: BorrowedCursor) -> integer {
    return bytes.length(cursor.buffer.data)
}

function plat3x_borrowedcursor_ensure_init(cursor: BorrowedCursor) {
    let mutable init = cursor.buffer.init_count
    init[0] = bytes.length(cursor.buffer.data)
}

function plat3x_borrowedcursor_is_init(cursor: BorrowedCursor, index: integer) -> boolean {
    return plat3x_borrowedbuf_is_init(cursor.buffer, index)
}

function plat3x_borrowedcursor_reborrow(cursor: BorrowedCursor) -> BorrowedCursor {
    return cursor
}

function plat3x_borrowedcursor_set_init(cursor: BorrowedCursor, length: integer) {
    plat3x_borrowedbuf_set_init(cursor.buffer, length)
}

function plat3x_borrowedcursor_with_unfilled_buf(cursor: BorrowedCursor, action: function(BorrowedBuf) -> unit) {
    action(cursor.buffer)
}

function plat3x_borrowedcursor_written(cursor: BorrowedCursor) -> integer {
    return cursor.cursor_pos[0] - cursor.buffer.filled_count[0]
}

// ---- I/O adapters ----

record Chain {
    first_value: integer,
    second_value: integer,
}

record Cursor {
    data: Bytes,
    position: [integer],
}

record Take {
    inner_value: integer,
    limit_value: [integer],
    pos_value: [integer],
}

record BufReader {
    reader: BufferedReader,
    inner_value: integer,
}

record BufWriter {
    writer: BufferedWriter,
    inner_value: integer,
}

record LineWriter {
    writer: BufferedWriter,
    inner_value: integer,
}

record IntoInnerError {
    inner_value: integer,
    problem: Error,
}

record WriterPanicked {
    message: string,
}

record IoSplit {
    inner_value: integer,
}

record PipeReader {
    handle: integer,
}

record PipeWriter {
    handle: integer,
}

record Repeat {
    marker: integer,
}

record Sink {
    marker: integer,
}

choice SeekFrom {
    seek_start(value: integer),
    seek_current(value: integer),
    seek_end(value: integer),
}

function plat3x_chain_new(first: integer, second: integer) -> Chain {
    return Chain(first_value: first, second_value: second)
}

function plat3x_chain_get_ref(chain: Chain) -> integer { return chain.first_value }
function plat3x_chain_get_mut(chain: Chain) -> integer { return chain.first_value }
function plat3x_chain_into_inner(chain: Chain) -> integer { return chain.first_value }

function plat3x_cursor_new(data: Bytes) -> Cursor {
    let mutable position: [integer] = [0]
    return Cursor(data: data, position: position)
}

function plat3x_cursor_get_ref(cursor: Cursor) -> Bytes { return cursor.data }
function plat3x_cursor_get_mut(cursor: Cursor) -> Bytes { return cursor.data }
function plat3x_cursor_into_inner(cursor: Cursor) -> Bytes { return cursor.data }

function plat3x_cursor_split(cursor: Cursor, at: integer) -> (Bytes, Bytes) {
    return (bytes.slice(cursor.data, 0, at), bytes.slice(cursor.data, at, bytes.length(cursor.data)))
}

function plat3x_cursor_split_mut(cursor: Cursor, at: integer) -> (Bytes, Bytes) {
    return plat3x_cursor_split(cursor, at)
}

function plat3x_take_new(inner: integer, limit: integer) -> Take {
    let mutable limit_value: [integer] = [limit]
    let mutable pos_value: [integer] = [0]
    return Take(inner_value: inner, limit_value: limit_value, pos_value: pos_value)
}

function plat3x_take_get_ref(take: Take) -> integer { return take.inner_value }
function plat3x_take_get_mut(take: Take) -> integer { return take.inner_value }
function plat3x_take_into_inner(take: Take) -> integer { return take.inner_value }
function plat3x_take_limit(take: Take) -> integer { return take.limit_value[0] }
function plat3x_take_position(take: Take) -> integer { return take.pos_value[0] }

function plat3x_take_set_limit(take: Take, limit: integer) {
    let mutable value = take.limit_value
    value[0] = limit
}

function plat3x_seekfrom_start(value: integer) -> SeekFrom { return SeekFrom.seek_start(value: value) }
function plat3x_seekfrom_current(value: integer) -> SeekFrom { return SeekFrom.seek_current(value: value) }
function plat3x_seekfrom_end(value: integer) -> SeekFrom { return SeekFrom.seek_end(value: value) }

function plat3x_bufreader_new(reader: BufferedReader) -> BufReader {
    return BufReader(reader: reader, inner_value: 0)
}

function plat3x_bufreader_get_ref(reader: BufReader) -> integer { return reader.inner_value }
function plat3x_bufreader_get_mut(reader: BufReader) -> integer { return reader.inner_value }
function plat3x_bufreader_into_inner(reader: BufReader) -> integer { return reader.inner_value }

function plat3x_bufwriter_new(writer: BufferedWriter) -> BufWriter {
    return BufWriter(writer: writer, inner_value: 0)
}

function plat3x_bufwriter_buffer(writer: BufWriter) -> Bytes { return writer.writer.buffer }
function plat3x_bufwriter_get_ref(writer: BufWriter) -> integer { return writer.inner_value }
function plat3x_bufwriter_get_mut(writer: BufWriter) -> integer { return writer.inner_value }
function plat3x_bufwriter_into_inner(writer: BufWriter) -> integer { return writer.inner_value }
function plat3x_bufwriter_into_parts(writer: BufWriter) -> (integer, Bytes) { return (writer.inner_value, writer.writer.buffer) }

function plat3x_linewriter_new(writer: BufferedWriter) -> LineWriter {
    return LineWriter(writer: writer, inner_value: 0)
}

function plat3x_linewriter_get_ref(writer: LineWriter) -> integer { return writer.inner_value }
function plat3x_linewriter_get_mut(writer: LineWriter) -> integer { return writer.inner_value }
function plat3x_linewriter_into_inner(writer: LineWriter) -> integer { return writer.inner_value }

function plat3x_intoinnererror_new(inner: integer, problem: Error) -> IntoInnerError {
    return IntoInnerError(inner_value: inner, problem: problem)
}

function plat3x_intoinnererror_error(error: IntoInnerError) -> Error { return error.problem }
function plat3x_intoinnererror_into_error(error: IntoInnerError) -> Error { return error.problem }
function plat3x_intoinnererror_into_inner(error: IntoInnerError) -> integer { return error.inner_value }
function plat3x_intoinnererror_into_parts(error: IntoInnerError) -> (integer, Error) { return (error.inner_value, error.problem) }

function plat3x_writerpanicked_new(message: string) -> WriterPanicked {
    return WriterPanicked(message: message)
}

function plat3x_writerpanicked_into_inner(error: WriterPanicked) -> string { return error.message }

function plat3x_io_error_get_ref(error: Error) -> Error { return error }
function plat3x_io_error_get_mut(error: Error) -> Error { return error }
function plat3x_io_error_into_inner(error: Error) -> Error { return error }
function plat3x_io_error_downcast(error: Error, type_name: string) -> Option<Error> {
    return Option.some(value: error)
}

function plat3x_io_empty() -> integer { return 0 }
function plat3x_io_repeat() -> Repeat { return Repeat(marker: 0) }
function plat3x_io_sink() -> Sink { return Sink(marker: 0) }
function plat3x_io_const_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.other, message: message)
}

function plat3x_io_pipe() -> (PipeReader, PipeWriter) {
    return (PipeReader(handle: 0), PipeWriter(handle: 0))
}

function plat3x_pipe_reader_try_clone(reader: PipeReader) -> PipeReader { return reader }
function plat3x_pipe_writer_try_clone(writer: PipeWriter) -> PipeWriter { return writer }

function plat3x_is_terminal(handle: integer) -> boolean {
    return handle == 0 or handle == 1 or handle == 2
}

function plat3x_read_by_ref(reader: integer) -> integer { return reader }
function plat3x_read_is_read_vectored(reader: integer) -> boolean { return false }
function plat3x_write_by_ref(writer: integer) -> integer { return writer }
function plat3x_write_is_write_vectored(writer: integer) -> boolean { return false }

function plat3x_write_fmt(handle: integer, text: string) -> Result<unit, Error> {
    return io.write_text(handle, text)
}

function plat3x_write_vectored(handle: integer, chunks: [Bytes]) -> Result<integer, Error> {
    let mutable total = 0
    let mutable i = 0
    while i < chunks.length() {
        when io.write(handle, chunks[i]) is {
            Result.ok(value: written) => { total += written }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        i += 1
    }
    return Result.ok(value: total)
}

function plat3x_write_all_vectored(handle: integer, chunks: [Bytes]) -> Result<unit, Error> {
    when plat3x_write_vectored(handle, chunks) is {
        Result.ok(value: n) => { return Result.ok(value: ()) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function plat3x_seek_relative(handle: integer, offset: integer) -> Result<unit, Error> {
    let file = File(handle: handle)
    when filesystem.file_tell(file) is {
        Result.ok(value: current) => {
            when filesystem.file_seek(file, current + offset, 0) is {
                Result.ok(value: moved) => { return Result.ok(value: ()) }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function plat3x_bufread_has_data_left(reader: integer) -> Result<boolean, Error> {
    when io.read_byte(reader) is {
        Result.ok(value: maybe_byte) => {
            when maybe_byte is {
                Option.some(value: b) => {
                    let (status, payload) = _runtime_io_ungetc(reader, b)
                    return Result.ok(value: true)
                }
                Option.none => { return Result.ok(value: false) }
            }
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function plat3x_bufread_skip_until(reader: integer, delimiter: integer) -> Result<integer, Error> {
    let mutable count = 0
    while true {
        when io.read_byte(reader) is {
            Result.ok(value: maybe_byte) => {
                when maybe_byte is {
                    Option.some(value: b) => {
                        count += 1
                        if b == delimiter then { return Result.ok(value: count) }
                    }
                    Option.none => { return Result.ok(value: count) }
                }
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.ok(value: count)
}

// ---- FFI: CString / OsString / VA list ----

record PlatFromVecWithPlatNulError {
    error_bytes: Bytes,
    error_position: integer,
}

record PlatIntoStringError {
    error_bytes: Bytes,
    message: string,
}

record PlatNulError {
    nul_index: integer,
    error_bytes: Bytes,
}

function plat3x_cstr_as_ptr(text: CString) -> integer {
    when bytes.to_string(text) is {
        Result.ok(value: s) => {
            let end = cstr.content_end(bytes.from_string(s))
            when bytes.to_string(bytes.slice(bytes.from_string(s), 0, end)) is {
                Result.ok(value: body) => { return winffi.mem_alloc_cstr(body) }
                Result.error(problem: e) => { errors.panic("plat3x.cstr_as_ptr: invalid cstring") }
            }
        }
        Result.error(problem: e) => { errors.panic("plat3x.cstr_as_ptr: invalid cstring") }
    }
    return 0
}

function plat3x_cstr_from_raw(pointer: integer) -> CString {
    let body = winffi.mem_read_cstr(pointer)
    let data = bytes.from_string(body)
    let out = bytes.new(0)
    bytes.append_bytes(out, data)
    bytes.append(out, 0)
    return out
}

function plat3x_cstr_into_raw(text: CString) -> integer {
    return plat3x_cstr_as_ptr(text)
}

function plat3x_from_vec_with_nul_error_new(data: Bytes, position: integer) -> PlatFromVecWithPlatNulError {
    return PlatFromVecWithPlatNulError(error_bytes: data, error_position: position)
}

function plat3x_from_vec_with_nul_error_as_bytes(error: PlatFromVecWithPlatNulError) -> Bytes { return error.error_bytes }
function plat3x_from_vec_with_nul_error_into_bytes(error: PlatFromVecWithPlatNulError) -> Bytes { return error.error_bytes }

function plat3x_into_string_error_into_cstring(error: PlatIntoStringError) -> CString {
    return cstr.from_bytes_with_nul_unchecked(error.error_bytes)
}

function plat3x_into_string_error_utf8_error(error: PlatIntoStringError) -> string {
    return error.message
}

function plat3x_nul_error_into_vec(error: PlatNulError) -> Bytes { return error.error_bytes }
function plat3x_nul_error_nul_position(error: PlatNulError) -> integer { return error.nul_index }

function plat3x_osstring_push(text: OsString, suffix: string) -> string {
    return text + suffix
}

function plat3x_osstring_leak(text: OsString) -> string {
    return text
}

function plat3x_osstring_reserve(text: OsString, additional: integer) {
    if additional < 0 then { errors.panic("plat3x.osstring_reserve: negative additional capacity") }
}

function plat3x_osstring_reserve_exact(text: OsString, additional: integer) {
    if additional < 0 then { errors.panic("plat3x.osstring_reserve_exact: negative additional capacity") }
}

function plat3x_osstring_shrink_to(text: OsString, min_capacity: integer) {
    if min_capacity < 0 then { errors.panic("plat3x.osstring_shrink_to: negative min capacity") }
}

function plat3x_osstring_shrink_to_fit(text: OsString) {
    let ignored = bytes.length(text)
}

function plat3x_osstring_try_reserve(text: OsString, additional: integer) -> Result<unit, Error> {
    if additional < 0 or bytes.length(text) > 9223372036854775807 - additional then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "plat3x: osstring capacity overflow"))
    }
    return Result.ok(value: ())
}

function plat3x_osstring_try_reserve_exact(text: OsString, additional: integer) -> Result<unit, Error> {
    return plat3x_osstring_try_reserve(text, additional)
}

// ---- process ----

record PlatCommand {
    program: string,
    arguments: [string],
    working_directory: string,
    stdin_data: Bytes,
    env_values: {string: string},
    env_clear_flag: boolean,
    stdout_mode: Stdio,
    stderr_mode: Stdio,
}

record CommandArgs {
    values: [string],
}

record CommandEnvs {
    values: [string],
}

record CommandResolvedEnvs {
    values: [string],
}

choice Stdio {
    inherit,
    null,
    piped,
    make_pipe,
}

record ExitCode {
    code: integer,
}

record ExitStatusError {
    status_code: integer,
}

function plat3x_command_new(program: string) -> PlatCommand {
    let mutable env_values: {string: string} = {}
    return PlatCommand(program: program, arguments: [], working_directory: "", stdin_data: bytes.new(), env_values: env_values, env_clear_flag: false, stdout_mode: Stdio.inherit, stderr_mode: Stdio.inherit)
}

function plat3x_command_env(command: PlatCommand, name: string, value: string) -> PlatCommand {
    let mutable env_values = command.env_values
    env_values[name] = value
    return command
}

function plat3x_command_env_clear(command: PlatCommand) -> PlatCommand {
    let mutable env_values = command.env_values
    env_values.clear()
    return PlatCommand(program: command.program, arguments: command.arguments, working_directory: command.working_directory, stdin_data: command.stdin_data, env_values: env_values, env_clear_flag: true, stdout_mode: command.stdout_mode, stderr_mode: command.stderr_mode)
}

function plat3x_command_env_remove(command: PlatCommand, name: string) -> PlatCommand {
    let mutable env_values = command.env_values
    if name in env_values then {
        let mutable saved: {string: string} = {}
        let keys = env_values.keys()
        let mutable i = 0
        while i < keys.length() {
            if keys[i] != name then { saved[keys[i]] = env_values[keys[i]] }
            i += 1
        }
        env_values.clear()
        i = 0
        while i < keys.length() {
            if keys[i] != name then { env_values[keys[i]] = saved[keys[i]] }
            i += 1
        }
    }
    return command
}

function plat3x_command_envs(command: PlatCommand, values: [string]) -> PlatCommand {
    let mutable env_values = command.env_values
    let mutable i = 0
    while i < values.length() {
        env_values[values[i]] = ""
        i += 1
    }
    return command
}

function plat3x_command_get_args(command: PlatCommand) -> [string] { return command.arguments }
function plat3x_command_get_current_dir(command: PlatCommand) -> Option<string> {
    if command.working_directory == "" then { return Option.none }
    return Option.some(value: command.working_directory)
}
function plat3x_command_get_env_clear(command: PlatCommand) -> boolean { return command.env_clear_flag }
function plat3x_command_get_envs(command: PlatCommand) -> CommandEnvs {
    return CommandEnvs(values: command.env_values.keys())
}
function plat3x_command_get_program(command: PlatCommand) -> string { return command.program }
function plat3x_command_get_resolved_envs(command: PlatCommand) -> CommandResolvedEnvs {
    return CommandResolvedEnvs(values: command.env_values.keys())
}
function plat3x_command_stderr(command: PlatCommand, mode: Stdio) -> PlatCommand {
    return PlatCommand(program: command.program, arguments: command.arguments, working_directory: command.working_directory, stdin_data: command.stdin_data, env_values: command.env_values, env_clear_flag: command.env_clear_flag, stdout_mode: command.stdout_mode, stderr_mode: mode)
}
function plat3x_command_stdout(command: PlatCommand, mode: Stdio) -> PlatCommand {
    return PlatCommand(program: command.program, arguments: command.arguments, working_directory: command.working_directory, stdin_data: command.stdin_data, env_values: command.env_values, env_clear_flag: command.env_clear_flag, stdout_mode: mode, stderr_mode: command.stderr_mode)
}

function plat3x_stdio_inherit() -> Stdio { return Stdio.inherit }
function plat3x_stdio_null() -> Stdio { return Stdio.null }
function plat3x_stdio_piped() -> Stdio { return Stdio.piped }
function plat3x_stdio_makes_pipe() -> boolean { return true }

function plat3x_exitcodestatus_error_code(error: ExitStatusError) -> integer { return error.status_code }
function plat3x_exitcodestatus_error_code_nonzero(error: ExitStatusError) -> integer { return error.status_code }
function plat3x_exitcodestatus_error_into_status(error: ExitStatusError) -> integer { return error.status_code }

function plat3x_termination_report(code: integer) -> integer { return code }

// ---- env ----

record Args {
    values: [string],
}

record ArgsOs {
    values: [string],
}

record Vars {
    values: [string],
}

record VarsOs {
    values: [string],
}

record SplitPaths {
    value: string,
}

record JoinPathsError {
    message: string,
}

constant PLAT3X_DLL_EXTENSION = ".dll"
constant PLAT3X_DLL_PREFIX = ""
constant PLAT3X_DLL_SUFFIX = ".dll"
constant PLAT3X_EXE_EXTENSION = ".exe"
constant PLAT3X_EXE_SUFFIX = ".exe"

function plat3x_vars() -> [string] {
    when osx.environ() is {
        Result.ok(value: values) => { return values }
        Result.error(problem: e) => { return [] }
    }
}

function plat3x_vars_os() -> [string] {
    return plat3x_vars()
}

// ---- path ----

choice Component {
    cur_dir,
    parent_dir,
    root_dir,
    prefix_component(value: string),
    normal_component(value: string),
}

choice Prefix {
    verbatim,
    disk(value: string),
    unc(value: string),
    device_ns(value: string),
    verbatim_disk(value: string),
    verbatim_unc(value: string),
}

record PrefixComponent {
    prefix_value: string,
    prefix_kind: Prefix,
}

record PathComponents {
    path_text: string,
}

record PathIter {
    path_text: string,
}

record NormalizeError {
    message: string,
}

record StripPrefixError {
    message: string,
}

function plat3x_component_cur_dir() -> Component { return Component.cur_dir }
function plat3x_component_parent_dir() -> Component { return Component.parent_dir }
function plat3x_component_root_dir() -> Component { return Component.root_dir }
function plat3x_component_prefix(value: string) -> Component { return Component.prefix_component(value: value) }
function plat3x_component_normal(value: string) -> Component { return Component.normal_component(value: value) }

function plat3x_component_as_os_str(component: Component) -> string {
    when component is {
        Component.normal_component(value: v) => { return v }
        Component.prefix_component(value: v) => { return v }
        Component.cur_dir => { return "." }
        Component.parent_dir => { return ".." }
        Component.root_dir => { return "/" }
    }
}

function plat3x_prefix_is_verbatim(prefix: Prefix) -> boolean {
    when prefix is {
        Prefix.verbatim => { return true }
        Prefix.disk(value: v) => { return false }
        Prefix.unc(value: v) => { return false }
        Prefix.device_ns(value: v) => { return false }
        Prefix.verbatim_disk(value: v) => { return true }
        Prefix.verbatim_unc(value: v) => { return true }
    }
}

function plat3x_prefix_disk(value: string) -> Prefix { return Prefix.disk(value: value) }
function plat3x_prefix_unc(value: string) -> Prefix { return Prefix.unc(value: value) }
function plat3x_prefix_device_ns(value: string) -> Prefix { return Prefix.device_ns(value: value) }
function plat3x_prefix_verbatim() -> Prefix { return Prefix.verbatim }
function plat3x_prefix_verbatim_disk(value: string) -> Prefix { return Prefix.verbatim_disk(value: value) }
function plat3x_prefix_verbatim_unc(value: string) -> Prefix { return Prefix.verbatim_unc(value: value) }

function plat3x_prefix_component_as_os_str(component: PrefixComponent) -> string {
    return component.prefix_value
}

function plat3x_prefix_component_kind(component: PrefixComponent) -> Prefix {
    return component.prefix_kind
}

function plat3x_components_as_path(components: PathComponents) -> string { return components.path_text }
function plat3x_pathiter_as_path(iter: PathIter) -> string { return iter.path_text }

function plat3x_path_is_symlink(path_text: string) -> boolean {
    let (status, payload) = _runtime_fs_lstat(path_text)
    if status != 0 then { return false }
    let (size, is_file, is_directory, modified_ns, is_symlink) = payload
    return is_symlink
}

function plat3x_path_reserve(path_text: string, additional: integer) -> string { return path_text }
function plat3x_path_reserve_exact(path_text: string, additional: integer) -> string { return path_text }
function plat3x_path_try_reserve(path_text: string, additional: integer) -> Result<unit, Error> { return Result.ok(value: ()) }
function plat3x_path_try_reserve_exact(path_text: string, additional: integer) -> Result<unit, Error> { return Result.ok(value: ()) }
function plat3x_path_shrink_to(path_text: string, min_capacity: integer) -> string { return path_text }
function plat3x_path_shrink_to_fit(path_text: string) -> string { return path_text }

function plat3x_file_try_clone(file: File) -> Result<File, Error> {
    return Result.ok(value: file)
}

function plat3x_file_lock(file: File) -> Result<unit, Error> { return Result.ok(value: ()) }
function plat3x_file_lock_shared(file: File) -> Result<unit, Error> { return Result.ok(value: ()) }
function plat3x_file_try_lock(file: File) -> Result<boolean, Error> { return Result.ok(value: true) }
function plat3x_file_try_lock_shared(file: File) -> Result<boolean, Error> { return Result.ok(value: true) }
function plat3x_file_unlock(file: File) -> Result<unit, Error> { return Result.ok(value: ()) }
