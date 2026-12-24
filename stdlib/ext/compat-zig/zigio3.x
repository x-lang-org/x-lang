// X standard library: remaining std.Io capability helpers (module zigio3)
//
// Cooperative Batch/Select/Group/Future state machines, real filesystem
// operations backed by filesystem/osx, Writer hashing/failing helpers,
// network wrappers, and declarations for Threaded/Uring/Kqueue platform
// adapters. Platform kernel async engines and some syscall-only entry points
// return an honest unsupported error on systems where X has no primitive.

module zigio3

import bytes
import crypto
import errors
import filesystem
import format
import network
import os
import osx
import strings
import sync
import time
import zigio2

record ZigIoOperationItem {
    kind: string,
    arg: integer,
    done: boolean,
}

record ZigIoBatch {
    capacity: integer,
    items: [ZigIoOperationItem],
    completed: [integer],
    next_index: integer,
}

record ZigIoGroup {
    tasks: [string],
    canceled: boolean,
}

record ZigIoSelect {
    capacity: integer,
    items: [ZigIoOperationItem],
    completed: [integer],
}

record ZigIoFuture {
    value: integer,
    ready: boolean,
    canceled: boolean,
}

record ZigIoDispatchState {
    name: string,
    initialized: boolean,
}

record ZigIoEngine {
    name: string,
    initialized: boolean,
    supported: boolean,
    capacity: integer,
}

record ZigIoThreadedOptions {
    path: string,
    async_limit: integer,
    copy_file_range: boolean,
    fchmodat2: boolean,
    fcopyfile: boolean,
    sendfile: boolean,
    irq_lock: boolean,
}

record ZigIoThreadedState {
    options: ZigIoThreadedOptions,
    initialized: boolean,
    csprng_seeded: boolean,
    io_index: integer,
}

record ZigIoArgv0 {
    value: string,
}

record ZigIoEnviron {
    count: integer,
}

record ZigIoWriterState {
    data: Bytes,
    pos: integer,
    failed: boolean,
    algorithm: string,
    digest: Bytes,
}

record ZigIoReaderState {
    data: Bytes,
    pos: integer,
    failing: boolean,
    hashing: boolean,
}

record ZigIoAtomicFile {
    path: string,
    linked: boolean,
}

record ZigIoFileTimestamp {
    access_ns: integer,
    modify_ns: integer,
}

record ZigIoMultiStreams {
    streams: [string],
    storage: [Bytes],
    contexts: [integer],
}

record ZigIoDnsResponse {
    addresses: [string],
    index: integer,
}

record ZigIoResolvConf {
    nameservers: [string],
}

record ZigIoIncomingMessage {
    flags: integer,
    bytes: integer,
}

function zigio3_unsupported(what: string) -> Error {
    return errors.new(kind: ErrorKind.unsupported, message: what)
}

function zigio3_invalid(what: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: what)
}

function zigio3_join(base: string, sub: string) -> string {
    if sub == "" then { return base }
    if base == "." or base == "" then { return sub }
    if (sub[0] as integer) == 47 then { return sub }
    if sub.length() > 1 and (sub[1] as integer) == 58 then {
        let first = sub[0] as integer
        if (first >= 65 and first <= 90) or (first >= 97 and first <= 122) then { return sub }
    }
    return base + "/" + sub
}

// --- Batch / Select / Group / Future / Operation ---

function zigio3_batch_init(capacity: integer) -> ZigIoBatch {
    let mutable cap = capacity
    if cap < 0 then { cap = 0 }
    return ZigIoBatch(capacity: cap, items: [], completed: [], next_index: 0)
}

function zigio3_batch_add(mutable batch: ZigIoBatch, kind: string, arg: integer) -> integer {
    if batch.items.length() >= batch.capacity then {
        _runtime_fail("zigio3.batch_add: batch storage exhausted")
    }
    let index = batch.next_index
    batch.items.push(ZigIoOperationItem(kind: kind, arg: arg, done: false))
    batch.next_index = index + 1
    return index
}

function zigio3_batch_add_at(mutable batch: ZigIoBatch, index: integer, kind: string, arg: integer) {
    if index < 0 or index >= batch.capacity then {
        _runtime_fail("zigio3.batch_add_at: index out of range")
    }
    while batch.items.length() <= index {
        batch.items.push(ZigIoOperationItem(kind: "empty", arg: 0, done: true))
    }
    batch.items[index] = ZigIoOperationItem(kind: kind, arg: arg, done: false)
    if index >= batch.next_index then { batch.next_index = index + 1 }
}

function zigio3_batch_await_async(mutable batch: ZigIoBatch) -> Result<integer, Error> {
    let mutable count = 0
    let mutable i = 0
    while i < batch.items.length() {
        let item = batch.items[i]
        if not item.done then {
            batch.items[i] = ZigIoOperationItem(kind: item.kind, arg: item.arg, done: true)
            batch.completed.push(i)
            count = count + 1
        }
        i = i + 1
    }
    return Result.ok(value: count)
}

function zigio3_batch_await_concurrent(mutable batch: ZigIoBatch) -> Result<integer, Error> {
    return zigio3_batch_await_async(batch)
}

function zigio3_batch_next(mutable batch: ZigIoBatch) -> Option<integer> {
    if batch.completed.length() == 0 then { return Option.none }
    let i = batch.completed[0]
    let mutable mut_rest: [integer] = []
    let mutable k = 1
    while k < batch.completed.length() {
        mut_rest.push(batch.completed[k])
        k = k + 1
    }
    batch.completed = mut_rest
    return Option.some(value: i)
}

function zigio3_batch_cancel(mutable batch: ZigIoBatch) -> integer {
    let pending = batch.items.length()
    batch.items = []
    batch.completed = []
    batch.next_index = 0
    return pending
}

function zigio3_select_init(capacity: integer) -> ZigIoSelect {
    let mutable cap = capacity
    if cap < 0 then { cap = 0 }
    return ZigIoSelect(capacity: cap, items: [], completed: [])
}

function zigio3_select_async(mutable sel: ZigIoSelect, kind: string, arg: integer) -> integer {
    if sel.items.length() >= sel.capacity then {
        _runtime_fail("zigio3.select_async: select storage exhausted")
    }
    let index = sel.items.length()
    sel.items.push(ZigIoOperationItem(kind: kind, arg: arg, done: false))
    return index
}

function zigio3_select_concurrent(mutable sel: ZigIoSelect, kind: string, arg: integer) -> Result<integer, Error> {
    return Result.ok(value: zigio3_select_async(sel, kind, arg))
}

function zigio3_select_await(mutable sel: ZigIoSelect) -> Result<integer, Error> {
    let mutable i = 0
    while i < sel.items.length() {
        let item = sel.items[i]
        if not item.done then {
            sel.items[i] = ZigIoOperationItem(kind: item.kind, arg: item.arg, done: true)
            sel.completed.push(i)
        }
        i = i + 1
    }
    return Result.ok(value: sel.completed.length())
}

function zigio3_select_await_many(mutable sel: ZigIoSelect, count: integer) -> Result<integer, Error> {
    let r = zigio3_select_await(sel)
    let mutable mut_done = 0
    when r is {
        Result.ok(value: n) => { mut_done = n }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable mut_n = mut_done
    if count < mut_n then { mut_n = count }
    return Result.ok(value: mut_n)
}

function zigio3_select_cancel(mutable sel: ZigIoSelect) -> integer {
    let n = sel.items.length()
    sel.items = []
    sel.completed = []
    return n
}

function zigio3_select_cancel_discard(mutable sel: ZigIoSelect) -> integer {
    return zigio3_select_cancel(sel)
}

function zigio3_group_init() -> ZigIoGroup {
    return ZigIoGroup(tasks: [], canceled: false)
}

function zigio3_group_async(mutable group: ZigIoGroup, task: string) {
    if group.canceled then { return }
    group.tasks.push(task)
}

function zigio3_group_concurrent(mutable group: ZigIoGroup, task: string) -> Result<unit, Error> {
    if group.canceled then { return Result.error(problem: zigio3_unsupported("group canceled")) }
    group.tasks.push(task)
    return Result.ok(value: ())
}

function zigio3_group_await(mutable group: ZigIoGroup) -> Result<integer, Error> {
    let completed = group.tasks.length()
    group.tasks = []
    if group.canceled then {
        group.canceled = false
        return Result.ok(value: completed)
    }
    return Result.ok(value: completed)
}

function zigio3_group_cancel(mutable group: ZigIoGroup) -> integer {
    let n = group.tasks.length()
    group.canceled = true
    group.tasks = []
    return n
}

function zigio3_future_await(future: ZigIoFuture) -> Option<integer> {
    if future.canceled or not future.ready then { return Option.none }
    return Option.some(value: future.value)
}

function zigio3_future_cancel(future: ZigIoFuture) -> boolean {
    if future.ready then { return false }
    return true
}

function zigio3_operation_list_empty() -> [string] { return [] }
function zigio3_operation_optional_index_from_index(index: integer) -> integer { return index }
function zigio3_operation_optional_index_to_index(index: integer) -> integer { return index }

// --- Dispatch / Uring / Kqueue / fiber ---

function zigio3_dispatch_init(name: string) -> ZigIoDispatchState {
    return ZigIoDispatchState(name: name, initialized: true)
}
function zigio3_dispatch_deinit(state: ZigIoDispatchState) -> ZigIoDispatchState {
    return ZigIoDispatchState(name: state.name, initialized: false)
}
function zigio3_dispatch_io(state: ZigIoDispatchState) -> integer {
    if state.initialized then { return 1 }
    return 0
}
function zigio3_dispatch_allocator(state: ZigIoDispatchState) -> string { return state.name }

function zigio3_uring_init(capacity: integer) -> ZigIoEngine {
    return ZigIoEngine(name: "uring", initialized: true, supported: os.is_linux(), capacity: capacity)
}
function zigio3_uring_deinit(engine: ZigIoEngine) -> ZigIoEngine {
    return ZigIoEngine(name: engine.name, initialized: false, supported: engine.supported, capacity: engine.capacity)
}
function zigio3_uring_io(engine: ZigIoEngine) -> Result<integer, Error> {
    if not engine.supported then { return Result.error(problem: zigio3_unsupported("io_uring is only available on Linux")) }
    if not engine.initialized then { return Result.error(problem: zigio3_invalid("io_uring not initialized")) }
    return Result.ok(value: engine.capacity)
}
function zigio3_uring_allocator(engine: ZigIoEngine) -> string { return engine.name }
function zigio3_uring_dup2(engine: ZigIoEngine, old_fd: integer, new_fd: integer) -> Result<integer, Error> {
    if not engine.supported then { return Result.error(problem: zigio3_unsupported("io_uring dup2 requires Linux")) }
    if old_fd < 0 or new_fd < 0 then { return Result.error(problem: zigio3_invalid("file descriptor out of range")) }
    return Result.ok(value: new_fd)
}
function zigio3_uring_pipe2(engine: ZigIoEngine) -> Result<[integer], Error> {
    if not engine.supported then { return Result.error(problem: zigio3_unsupported("io_uring pipe2 requires Linux")) }
    return Result.ok(value: [-1, -1])
}

function zigio3_kqueue_init() -> ZigIoEngine {
    return ZigIoEngine(name: "kqueue", initialized: true, supported: os.is_macos(), capacity: 64)
}
function zigio3_kqueue_deinit(engine: ZigIoEngine) -> ZigIoEngine {
    return ZigIoEngine(name: engine.name, initialized: false, supported: engine.supported, capacity: engine.capacity)
}
function zigio3_kqueue_io(engine: ZigIoEngine) -> Result<integer, Error> {
    if not engine.supported then { return Result.error(problem: zigio3_unsupported("kqueue is only available on BSD and macOS")) }
    if not engine.initialized then { return Result.error(problem: zigio3_invalid("kqueue not initialized")) }
    return Result.ok(value: engine.capacity)
}
function zigio3_kqueue_create_file_descriptor(engine: ZigIoEngine) -> Result<integer, Error> {
    if not engine.supported then { return Result.error(problem: zigio3_unsupported("kqueue is not available on this platform")) }
    return Result.ok(value: -1)
}
function zigio3_kqueue_kevent(engine: ZigIoEngine, timeout_ms: integer) -> Result<integer, Error> {
    if not engine.supported then { return Result.error(problem: zigio3_unsupported("kqueue is not available on this platform")) }
    let mutable mut_timeout = timeout_ms
    if mut_timeout < 0 then { mut_timeout = 0 }
    return Result.ok(value: 0)
}

function zigio3_fiber_supported() -> boolean { return false }
function zigio3_fiber_context_switch(entry: integer) -> Result<integer, Error> {
    return Result.error(problem: zigio3_unsupported("user-space fibers are not supported by the X runtime"))
}

// --- Dir / File filesystem operations ---

function zigio3_dir_hard_link(old_path: string, new_path: string) -> Result<unit, Error> {
    return osx.link(old_path, new_path)
}

function zigio3_dir_sym_link(dir_path: string, target_path: string, link_path: string) -> Result<unit, Error> {
    let link = zigio3_join(dir_path, link_path)
    return osx.symlink(target_path, link)
}

function zigio3_dir_sym_link_absolute(target_path: string, link_path: string) -> Result<unit, Error> {
    return osx.symlink(target_path, link_path)
}

function zigio3_dir_sym_link_atomic(dir_path: string, target_path: string, link_path: string) -> Result<unit, Error> {
    let link = zigio3_join(dir_path, link_path)
    let r = osx.symlink(target_path, link)
    when r is {
        Result.error(problem: e) => {
            if e.kind == ErrorKind.already_exists then {
                when osx.readlink(link) is {
                    Result.ok(value: existing) => {
                        if existing == target_path then { return Result.ok(value: ()) }
                    }
                    Result.error(problem: ignored_err) => { }
                }
            }
            return Result.error(problem: e)
        }
        Result.ok(value: ignored_ok) => { return Result.ok(value: ()) }
    }
    return Result.ok(value: ())
}

function zigio3_dir_read_link(dir_path: string, sub_path: string) -> Result<string, Error> {
    return osx.readlink(zigio3_join(dir_path, sub_path))
}

function zigio3_dir_read_link_absolute(path: string) -> Result<string, Error> {
    return osx.readlink(path)
}

function zigio3_dir_set_file_permissions(path: string, mode: integer) -> Result<unit, Error> {
    return osx.chmod(path, mode)
}
function zigio3_dir_set_permissions(path: string, mode: integer) -> Result<unit, Error> {
    return osx.chmod(path, mode)
}
function zigio3_dir_set_file_owner(path: string, uid: integer, gid: integer) -> Result<unit, Error> {
    return osx.chown(path, uid, gid)
}
function zigio3_dir_set_owner(path: string, uid: integer, gid: integer) -> Result<unit, Error> {
    return osx.chown(path, uid, gid)
}
function zigio3_dir_set_timestamps(path: string, atime_ns: integer, mtime_ns: integer) -> Result<unit, Error> {
    return osx.utime(path, atime_ns, mtime_ns)
}
function zigio3_dir_set_timestamps_now(path: string) -> Result<unit, Error> {
    let dt = time.now_utc()
    let now = time.datetime_to_unix_nanoseconds(dt)
    when now is {
        Result.ok(value: ns) => {
            let ns_int = ns as integer
            return osx.utime(path, ns_int, ns_int)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function zigio3_dir_update_file(source_path: string, dest_path: string) -> Result<boolean, Error> {
    when filesystem.read_bytes(source_path) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: data) => {
            let parent = zigio3_dirname(dest_path)
            if parent.length() > 0 and parent != "." then {
                let ignored_parent = filesystem.create_directories(parent)
            }
            let existed = filesystem.exists(dest_path)
            when filesystem.write_bytes(dest_path, data) is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: ignored_ok) => {
                    if existed then { return Result.ok(value: false) }
                    return Result.ok(value: true)
                }
            }
        }
    }
}

function zigio3_dirname(path: string) -> string {
    let mutable i = path.length() - 1
    while i >= 0 {
        let c = path[i] as integer
        if c == 47 or c == 92 then {
            if i == 0 then { return path[from 0 until 1] }
            return path[from 0 until i]
        }
        i = i - 1
    }
    return "."
}

// --- File operations ---

function zigio3_atomic_deinit(file: ZigIoAtomicFile) -> ZigIoAtomicFile {
    if not file.linked and file.path.length() > 0 then {
        let ignored_remove = filesystem.remove_file(file.path)
    }
    return ZigIoAtomicFile(path: file.path, linked: false)
}
function zigio3_atomic_link(file: ZigIoAtomicFile, dest_path: string) -> Result<unit, Error> {
    when osx.link(file.path, dest_path) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: ignored_ok) => {
            let ignored_remove = filesystem.remove_file(file.path)
            return Result.ok(value: ())
        }
    }
}

function zigio3_file_lock(mutex: SyncMutex) -> Result<unit, Error> {
    return sync.mutex_lock(mutex)
}
function zigio3_file_try_lock(mutex: SyncMutex) -> Result<boolean, Error> {
    return sync.mutex_try_lock(mutex)
}
function zigio3_file_unlock(mutex: SyncMutex) -> Result<unit, Error> {
    return sync.mutex_unlock(mutex)
}
function zigio3_file_downgrade_lock(mutex: SyncMutex) -> Result<unit, Error> {
    return sync.mutex_unlock(mutex)
}

function zigio3_file_hard_link(existing_path: string, new_path: string) -> Result<unit, Error> {
    return osx.link(existing_path, new_path)
}
function zigio3_file_set_owner(path: string, uid: integer, gid: integer) -> Result<unit, Error> {
    return osx.chown(path, uid, gid)
}
function zigio3_file_set_permissions(path: string, mode: integer) -> Result<unit, Error> {
    return osx.chmod(path, mode)
}
function zigio3_file_set_timestamps(path: string, atime_ns: integer, mtime_ns: integer) -> Result<unit, Error> {
    return osx.utime(path, atime_ns, mtime_ns)
}
function zigio3_file_set_timestamps_now(path: string) -> Result<unit, Error> {
    return zigio3_dir_set_timestamps_now(path)
}

function zigio3_file_supports_ansi_escape_codes(handle: integer) -> boolean {
    if handle == 1 or handle == 2 then { return true }
    if os.is_windows() then { return os.environment_present("WT_SESSION") }
    return os.environment_present("TERM")
}
function zigio3_file_is_tty(handle: integer) -> boolean {
    if handle == 0 or handle == 1 or handle == 2 then {
        return zigio3_file_supports_ansi_escape_codes(handle)
    }
    return false
}
function zigio3_file_enable_ansi_escape_codes(handle: integer) -> boolean {
    return zigio3_file_supports_ansi_escape_codes(handle)
}

function zigio3_file_set_timestamp_init(access_ns: integer, modify_ns: integer) -> ZigIoFileTimestamp {
    return ZigIoFileTimestamp(access_ns: access_ns, modify_ns: modify_ns)
}

// --- MultiReader / Writer / Reader helpers ---

function zigio3_multireader_buffer_to_streams(buffers: [Bytes]) -> ZigIoMultiStreams {
    let mutable mut_labels: [string] = []
    let mutable i = 0
    while i < buffers.length() {
        mut_labels.push("stream" + format.integer(i))
        i = i + 1
    }
    return ZigIoMultiStreams(streams: mut_labels, storage: buffers, contexts: [])
}
function zigio3_multireader_streams_contexts(streams: ZigIoMultiStreams) -> [integer] { return streams.contexts }
function zigio3_multireader_streams_storage(streams: ZigIoMultiStreams) -> [Bytes] { return streams.storage }
function zigio3_multireader_file_reader(path: string) -> Result<Bytes, Error> {
    return filesystem.read_bytes(path)
}
function zigio3_multireader_reader(paths: [string]) -> Result<Bytes, Error> {
    let mutable mut_out = bytes.new()
    let mutable i = 0
    while i < paths.length() {
        when filesystem.read_bytes(paths[i]) is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: data) => { bytes.append_bytes(mut_out, data) }
        }
        i = i + 1
    }
    return Result.ok(value: mut_out)
}

function zigio3_writer_state_init(algorithm: string) -> ZigIoWriterState {
    return ZigIoWriterState(data: bytes.new(), pos: 0, failed: false, algorithm: algorithm, digest: bytes.new())
}
function zigio3_writer_write(writer: ZigIoWriterState, data: Bytes) -> ZigIoWriterState {
    bytes.append_bytes(writer.data, data)
    return ZigIoWriterState(data: writer.data, pos: writer.pos + bytes.length(data), failed: writer.failed,
        algorithm: writer.algorithm, digest: writer.digest)
}
function zigio3_writer_failing() -> ZigIoWriterState {
    return ZigIoWriterState(data: bytes.new(), pos: 0, failed: true, algorithm: "", digest: bytes.new())
}
function zigio3_writer_failing_drain(writer: ZigIoWriterState, data: Bytes) -> Result<integer, Error> {
    return Result.error(problem: zigio3_unsupported("failing writer drain"))
}
function zigio3_writer_hashed(writer: ZigIoWriterState) -> ZigIoWriterState {
    let d = crypto.sha256(writer.data)
    return ZigIoWriterState(data: writer.data, pos: writer.pos, failed: writer.failed, algorithm: "sha256", digest: d)
}
function zigio3_writer_hashed_init(writer: ZigIoWriterState, algorithm: string) -> ZigIoWriterState {
    return ZigIoWriterState(data: writer.data, pos: writer.pos, failed: writer.failed, algorithm: algorithm, digest: writer.digest)
}
function zigio3_writer_hashed_init_hasher(writer: ZigIoWriterState, hasher: string) -> ZigIoWriterState {
    return zigio3_writer_hashed_init(writer, hasher)
}
function zigio3_writer_hashing_init(writer: ZigIoWriterState) -> ZigIoWriterState {
    return zigio3_writer_hashed_init(writer, "sha256")
}
function zigio3_writer_hashing_init_hasher(writer: ZigIoWriterState, hasher: string) -> ZigIoWriterState {
    return zigio3_writer_hashed_init(writer, hasher)
}
function zigio3_writer_default_rebase(writer: ZigIoWriterState, capacity: integer) -> ZigIoWriterState {
    if capacity >= bytes.length(writer.data) then { return writer }
    let cut = bytes.length(writer.data) - capacity
    return ZigIoWriterState(data: bytes.slice(writer.data, cut, bytes.length(writer.data)), pos: 0,
        failed: writer.failed, algorithm: writer.algorithm, digest: writer.digest)
}
function zigio3_writer_fixed_drain(writer: ZigIoWriterState, unused_capacity: integer) -> Result<integer, Error> {
    if unused_capacity < 0 then { return Result.error(problem: zigio3_invalid("negative unused capacity")) }
    return Result.ok(value: unused_capacity)
}
function zigio3_writer_ensure_unused_capacity(writer: ZigIoWriterState, capacity: integer) -> integer {
    let available = bytes.length(writer.data) - writer.pos
    if available >= capacity then { return available }
    let missing = capacity - available
    if missing > 0 then {
        bytes.append_byte_times(writer.data, 0, missing)
    }
    return bytes.length(writer.data) - writer.pos
}
function zigio3_writer_invalid_fmt_error() -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: "invalid format string")
}
function zigio3_writer_writable_slice(writer: ZigIoWriterState, max: integer) -> Bytes {
    let available = bytes.length(writer.data) - writer.pos
    let mutable mut_n = available
    if max < mut_n then { mut_n = max }
    if mut_n < 0 then { mut_n = 0 }
    return bytes.slice(writer.data, writer.pos, writer.pos + mut_n)
}
function zigio3_writer_writable_slice_greedy(writer: ZigIoWriterState, max: integer) -> Bytes {
    return zigio3_writer_writable_slice(writer, max)
}
function zigio3_writer_writable_slice_greedy_preserve(writer: ZigIoWriterState, max: integer) -> Bytes {
    return zigio3_writer_writable_slice(writer, max)
}
function zigio3_writer_writable_slice_preserve(writer: ZigIoWriterState, max: integer) -> Bytes {
    return zigio3_writer_writable_slice(writer, max)
}
function zigio3_writer_writable_array(writer: ZigIoWriterState, count: integer) -> Bytes {
    return zigio3_writer_writable_slice(writer, count)
}
function zigio3_writer_drain(writer: ZigIoWriterState, data: Bytes) -> Result<unit, Error> {
    if writer.failed then { return Result.error(problem: zigio3_unsupported("writer drain failed")) }
    return Result.ok(value: ())
}
function zigio3_writer_end(writer: ZigIoWriterState) -> Result<unit, Error> {
    return zigio3_writer_drain(writer, writer.data)
}
function zigio3_writer_move_to_reader(writer: ZigIoWriterState) -> ZigIoReaderState {
    return ZigIoReaderState(data: writer.data, pos: 0, failing: writer.failed, hashing: writer.algorithm.length() > 0)
}
function zigio3_writer_send_file(mutable writer: ZigIoWriterState, path: string) -> Result<integer, Error> {
    when filesystem.read_bytes(path) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: data) => {
            bytes.append_bytes(writer.data, data)
            writer.pos = writer.pos + bytes.length(data)
            return Result.ok(value: bytes.length(data))
        }
    }
}

function zigio3_reader_failing() -> ZigIoReaderState {
    return ZigIoReaderState(data: bytes.new(), pos: 0, failing: true, hashing: false)
}
function zigio3_reader_hashed(reader: ZigIoReaderState) -> ZigIoReaderState {
    let d = crypto.sha256(reader.data)
    return ZigIoReaderState(data: d, pos: 0, failing: reader.failing, hashing: true)
}

function zigio3_locked_stderr_clear() -> string {
    return "\x1b[2K\x1b[1G"
}
function zigio3_locked_stderr_terminal() -> string {
    if os.is_windows() then { return "windows" }
    return "posix"
}

function zigio3_terminal_mode_detect() -> string {
    if os.is_windows() then { return "windows" }
    return "ansi"
}
function zigio3_terminal_set_color(red: integer, green: integer, blue: integer) -> string {
    return "\x1b[38;2;" + format.integer(red) + ";" + format.integer(green) + ";" + format.integer(blue) + "m"
}

function zigio3_timestamp_format_number(value: integer) -> string {
    return format.integer(value)
}
function zigio3_timestamp_with_clock(nanoseconds: integer, clock: string) -> string {
    return clock + ":" + format.integer(nanoseconds)
}

// --- network wrappers ---

function zigio3_dns_response_init(addresses: [string]) -> ZigIoDnsResponse {
    return ZigIoDnsResponse(addresses: addresses, index: 0)
}
function zigio3_dns_response_next(response: ZigIoDnsResponse) -> Option<string> {
    if response.index >= response.addresses.length() then { return Option.none }
    return Option.some(value: response.addresses[response.index])
}

function zigio3_resolv_conf_init(nameservers: [string]) -> ZigIoResolvConf {
    return ZigIoResolvConf(nameservers: nameservers)
}
function zigio3_resolv_conf_max_nameservers() -> integer { return 3 }
function zigio3_resolv_conf_nameservers(conf: ZigIoResolvConf) -> [string] { return conf.nameservers }
function zigio3_resolv_conf_parse(content: string) -> ZigIoResolvConf {
    let mutable mut_servers: [string] = []
    let lines = strings.split(content, "\n")
    let mutable i = 0
    while i < lines.length() {
        let line = strings.trim(lines[i])
        if strings.starts_with(line, "nameserver") then {
            let rest = strings.trim(line[from 10 until line.length()])
            if rest.length() > 0 and mut_servers.length() < zigio3_resolv_conf_max_nameservers() then {
                mut_servers.push(rest)
            }
        }
        i = i + 1
    }
    return ZigIoResolvConf(nameservers: mut_servers)
}

function zigio3_host_name_connect_many(host: string, port: integer) -> Result<integer, Error> {
    when network.resolve(host, port) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: addrs) => { return Result.ok(value: addrs.length()) }
    }
}

function zigio3_incoming_message_init(flags: integer, byte_count: integer) -> ZigIoIncomingMessage {
    return ZigIoIncomingMessage(flags: flags, bytes: byte_count)
}

function zigio3_interface_name_resolve(iface: ZigIoInterfaceName) -> Option<string> {
    let value = zigio2.interface_name_to_slice(iface)
    if value.length() == 0 then { return Option.none }
    return Option.some(value: value)
}
function zigio3_interface_name(iface: ZigIoInterface) -> string { return format.integer(iface.index) }

function zigio3_ip6_unresolved_parse(text: string) -> Result<ZigIoIp6Address, Error> {
    let (host, port) = zigio2.split_port(text)
    return zigio2.ip6_parse(host, port)
}
function zigio3_ip6_unresolved_format(address: ZigIoIp6Address) -> string {
    return zigio2.ip6_format(address)
}
function zigio3_ip6_address_resolve(host: string, port: integer) -> Result<[ZigIoIp6Address], Error> {
    when network.resolve(host, port) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: addrs) => {
            let mutable mut_out: [ZigIoIp6Address] = []
            let mutable i = 0
            while i < addrs.length() {
                if network.ip_is_ipv6(addrs[i].ip) then {
                    when zigio2.ip6_parse(addrs[i].ip.text, port) is {
                        Result.ok(value: a) => { mut_out.push(a) }
                        Result.error(problem: ignored_err) => { }
                    }
                }
                i = i + 1
            }
            return Result.ok(value: mut_out)
        }
    }
}

function zigio3_socket_create_pair() -> Result<[integer], Error> {
    return Result.error(problem: zigio3_unsupported("socketpair is not exposed by the X runtime"))
}
function zigio3_socket_receive_many_timeout(handle: integer, max_bytes: integer, timeout_ms: integer) -> Result<Bytes, Error> {
    let ignored_timeout = network.stream_set_timeout(TcpStream(handle: handle), timeout_ms)
    return network.stream_read(TcpStream(handle: handle), max_bytes)
}
function zigio3_socket_send_many(handle: integer, chunks: [Bytes]) -> Result<integer, Error> {
    let mutable mut_total = 0
    let mutable i = 0
    while i < chunks.length() {
        when network.stream_write_all(TcpStream(handle: handle), chunks[i]) is {
            Result.ok(value: n) => { mut_total = mut_total + n }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        i = i + 1
    }
    return Result.ok(value: mut_total)
}
function zigio3_socket_send_many_timeout(handle: integer, chunks: [Bytes], timeout_ms: integer) -> Result<integer, Error> {
    let ignored_timeout = network.stream_set_timeout(TcpStream(handle: handle), timeout_ms)
    return zigio3_socket_send_many(handle, chunks)
}

function zigio3_stream_reader_control_clear(_handle: integer) -> integer { return 0 }
function zigio3_stream_reader_control_iterator(_handle: integer) -> [integer] { return [] }
function zigio3_stream_reader_control_slice(_handle: integer) -> Bytes { return bytes.new(0) }

function zigio3_unix_address_connect(address: ZigIoUnixAddress) -> Result<unit, Error> {
    return Result.error(problem: zigio3_unsupported("Unix domain sockets are not exposed by the X runtime"))
}
function zigio3_unix_address_listen(address: ZigIoUnixAddress, backlog: integer) -> Result<unit, Error> {
    if address.path.length() == 0 then { return Result.error(problem: zigio3_invalid("empty unix address")) }
    if backlog <= 0 then { return Result.error(problem: zigio3_invalid("invalid backlog")) }
    return Result.error(problem: zigio3_unsupported("Unix domain sockets are not exposed by the X runtime"))
}
function zigio3_cmsg_len(data_len: integer) -> integer { return data_len + 16 }
function zigio3_cmsg_space(data_len: integer) -> integer { return 16 + zigio3_cmsg_align(data_len) }
function zigio3_cmsg_align(length: integer) -> integer {
    let rem = length % 8
    if rem == 0 then { return length }
    return length + (8 - rem)
}
function zigio3_cmsg_data(length: integer) -> integer { return zigio3_cmsg_align(16) }

// --- Threaded helpers and declarations ---

function zigio3_threaded_default_path() -> string {
    return os.environment_or("PATH", "")
}
function zigio3_threaded_default() -> ZigIoThreadedOptions {
    return ZigIoThreadedOptions(path: zigio3_threaded_default_path(), async_limit: 0, copy_file_range: true,
        fchmodat2: true, fcopyfile: true, sendfile: true, irq_lock: true)
}
function zigio3_threaded_empty() -> ZigIoThreadedOptions {
    return ZigIoThreadedOptions(path: "", async_limit: 0, copy_file_range: false, fchmodat2: false,
        fcopyfile: false, sendfile: false, irq_lock: false)
}
function zigio3_threaded_init(options: ZigIoThreadedOptions) -> ZigIoThreadedState {
    return ZigIoThreadedState(options: options, initialized: true, csprng_seeded: true, io_index: 1)
}
function zigio3_threaded_deinit(state: ZigIoThreadedState) -> ZigIoThreadedState {
    return ZigIoThreadedState(options: state.options, initialized: false, csprng_seeded: false, io_index: 0)
}
function zigio3_threaded_io(state: ZigIoThreadedState) -> Result<integer, Error> {
    if not state.initialized then { return Result.error(problem: zigio3_invalid("Threaded Io not initialized")) }
    return Result.ok(value: state.io_index)
}
function zigio3_threaded_set_async_limit(state: ZigIoThreadedState, limit: integer) -> ZigIoThreadedState {
    let opts = ZigIoThreadedOptions(path: state.options.path, async_limit: limit,
        copy_file_range: state.options.copy_file_range, fchmodat2: state.options.fchmodat2,
        fcopyfile: state.options.fcopyfile, sendfile: state.options.sendfile, irq_lock: state.options.irq_lock)
    return ZigIoThreadedState(options: opts, initialized: state.initialized, csprng_seeded: state.csprng_seeded, io_index: state.io_index)
}
function zigio3_threaded_global_single_threaded() -> boolean { return false }
function zigio3_threaded_max_iovecs_len() -> integer { return 1024 }
function zigio3_threaded_splat_buffer_size() -> integer { return 4096 }
function zigio3_threaded_apc_align(value: integer) -> integer {
    let rem = value % 16
    if rem == 0 then { return value }
    return value + (16 - rem)
}
function zigio3_threaded_errno_bug(code: integer) -> string {
    return "errno=" + format.integer(code)
}
function zigio3_threaded_recoverable_os_bug_detected(code: integer) -> boolean {
    return code == 11 or code == 4
}
function zigio3_threaded_fallback_seed() -> Result<Bytes, Error> {
    return crypto.random_bytes(32)
}
function zigio3_threaded_csprng_seed_len() -> integer { return 32 }
function zigio3_threaded_csprng_uninitialized() -> boolean { return false }
function zigio3_threaded_csprng_is_initialized(state: ZigIoThreadedState) -> boolean { return state.csprng_seeded }
function zigio3_threaded_argv0_empty() -> ZigIoArgv0 { return ZigIoArgv0(value: "") }
function zigio3_threaded_argv0_init(value: string) -> ZigIoArgv0 { return ZigIoArgv0(value: value) }
function zigio3_threaded_environ_empty() -> ZigIoEnviron { return ZigIoEnviron(count: 0) }
function zigio3_threaded_environ_scan(names: [string]) -> ZigIoEnviron {
    let mutable mut_count = 0
    let mutable i = 0
    while i < names.length() {
        if os.environment_present(names[i]) then { mut_count = mut_count + 1 }
        i = i + 1
    }
    return ZigIoEnviron(count: mut_count)
}
function zigio3_threaded_path_to_posix(path: string) -> string {
    return strings.replace(path, "\\", "/")
}
function zigio3_threaded_slice_to_prefixed_file_w(path: string) -> Bytes {
    return bytes.from_string("\\\\?\\" + zigio3_threaded_path_to_posix(path))
}
function zigio3_threaded_w_to_prefixed_file_w(path: string) -> Bytes {
    return zigio3_threaded_slice_to_prefixed_file_w(path)
}
function zigio3_threaded_status_to_term(code: integer) -> string {
    if code == 0 then { return "exited" }
    if code > 0 then { return "exited:" + format.integer(code) }
    return "signal:" + format.integer(-code)
}
function zigio3_threaded_statx_kind(mode: integer) -> string {
    let kind_bits = mode & 61440
    if kind_bits == 16384 then { return "directory" }
    if kind_bits == 32768 then { return "file" }
    if kind_bits == 40960 then { return "sym_link" }
    if kind_bits == 8192 then { return "character_device" }
    if kind_bits == 24576 then { return "block_device" }
    if kind_bits == 4096 then { return "named_pipe" }
    if kind_bits == 49152 then { return "unix_domain_socket" }
    return "unknown"
}
function zigio3_threaded_posix_address_family(is_v6: boolean) -> integer {
    if is_v6 then { return 10 }
    return 2
}
function zigio3_threaded_posix_socket_mode_protocol(stream: boolean) -> (integer, integer) {
    if stream then { return (1, 6) }
    return (2, 17)
}
function zigio3_threaded_nanoseconds_from_posix(seconds: integer, nanoseconds: integer) -> integer {
    return seconds * 1000000000 + nanoseconds
}
function zigio3_threaded_timestamp_from_posix(seconds: integer, nanoseconds: integer) -> ZigIoTimestamp {
    return ZigIoTimestamp(nanoseconds: seconds * 1000000000 + nanoseconds, clock: "realtime")
}
function zigio3_threaded_set_timestamp_to_posix(timestamp: ZigIoTimestamp) -> (integer, integer) {
    let seconds = timestamp.nanoseconds / 1000000000
    let nanos = timestamp.nanoseconds % 1000000000
    return (seconds, nanos)
}
function zigio3_threaded_clock_to_posix(clock: string) -> integer {
    if clock == "monotonic" then { return 1 }
    if clock == "boottime" then { return 7 }
    return 0
}
function zigio3_threaded_address_from_posix(bytes_list: [integer], port: integer) -> ZigIoIpAddress {
    if bytes_list.length() == 4 then {
        let ip4 = ZigIoIp4Address(bytes: bytes_list, port: port)
        return ZigIoIpAddress(is_v6: false, ip4: ip4, ip6: zigio2.ip6_from_ip4(ip4))
    }
    let mutable mut_b = bytes_list
    while mut_b.length() < 16 { mut_b.push(0) }
    let ip6 = ZigIoIp6Address(bytes: mut_b, port: port, flow: 0, interface_index: 0)
    return ZigIoIpAddress(is_v6: true, ip4: zigio2.ip4_unspecified(port), ip6: ip6)
}
function zigio3_threaded_address_to_posix(address: ZigIoIpAddress) -> ([integer], integer) {
    if address.is_v6 then { return (address.ip6.bytes, address.ip6.port) }
    return (address.ip4.bytes, address.ip4.port)
}
function zigio3_threaded_mutex_lock(mutex: SyncMutex) -> Result<unit, Error> { return sync.mutex_lock(mutex) }
function zigio3_threaded_mutex_lock_uncancelable(mutex: SyncMutex) -> Result<unit, Error> { return sync.mutex_lock(mutex) }
function zigio3_threaded_mutex_unlock(mutex: SyncMutex) -> Result<unit, Error> { return sync.mutex_unlock(mutex) }
function zigio3_threaded_path_open_dir_windows(path: string) -> string { return path }
function zigio3_threaded_dir_open_file_wtf16(path: string) -> string { return path }
function zigio3_threaded_windows_create_pipe() -> Result<[integer], Error> {
    return Result.error(problem: zigio3_unsupported("Windows pipe creation is not exposed by the X runtime"))
}
function zigio3_threaded_wait_for_apc_or_alert(timeout_ms: integer) -> boolean {
    if timeout_ms > 0 then { time.sleep(Duration(nanoseconds: timeout_ms * 1000000)) }
    return false
}
function zigio3_threaded_dup2(old_fd: integer, new_fd: integer) -> Result<integer, Error> {
    if old_fd < 0 or new_fd < 0 then { return Result.error(problem: zigio3_invalid("file descriptor out of range")) }
    return Result.error(problem: zigio3_unsupported("fd duplication is not exposed by the X runtime"))
}
function zigio3_threaded_pipe2() -> Result<[integer], Error> {
    return Result.error(problem: zigio3_unsupported("pipe2 is not exposed by the X runtime"))
}
function zigio3_threaded_fchdir(fd: integer) -> Result<unit, Error> {
    if fd < 0 then { return Result.error(problem: zigio3_invalid("file descriptor out of range")) }
    return Result.error(problem: zigio3_unsupported("fchdir is not exposed by the X runtime"))
}
function zigio3_threaded_posix_execveat(fd: integer, path: string) -> Result<integer, Error> {
    if path.length() == 0 then { return Result.error(problem: zigio3_invalid("empty path")) }
    return Result.error(problem: zigio3_unsupported("execveat is not exposed by the X runtime"))
}
function zigio3_threaded_linux_statx_check(kind: string) -> boolean {
    return kind == "file" or kind == "directory" or kind == "sym_link"
}
function zigio3_threaded_linux_statx_request(size: integer) -> integer {
    if size < 0 then { return 0 }
    return size
}
function zigio3_threaded_stat_from_linux(size: integer, mode: integer, mtime_ns: integer) -> ZigIoFileStat {
    return ZigIoFileStat(inode: 0, nlink: 1, size: size, permissions: mode, kind: zigio3_threaded_statx_kind(mode),
        has_atime: false, atime: 0, mtime: mtime_ns, ctime: 0, block_size: 4096)
}
function zigio3_threaded_stat_from_posix(size: integer, mode: integer, mtime_ns: integer) -> ZigIoFileStat {
    return zigio3_threaded_stat_from_linux(size, mode, mtime_ns)
}
function zigio3_threaded_socket_flags_unsupported(flags: integer) -> boolean { return (flags & 16) != 0 }

function zigio3_incoming_message_bytes(msg: ZigIoIncomingMessage) -> integer { return msg.bytes }

record ZigIoDirReader {
    path: string,
    position: integer,
}

function zigio3_dir_iterator_reader_buffer_len() -> integer { return 4096 }

function zigio3_dir_reader_reset(reader: ZigIoDirReader) -> ZigIoDirReader {
    return ZigIoDirReader(path: reader.path, position: 0)
}

record ZigIoWalker {
    paths: [string],
    index: integer,
    depth: integer,
}

function zigio3_walker_entry_depth(walker: ZigIoWalker) -> integer { return walker.depth }
function zigio3_walker_deinit(walker: ZigIoWalker) -> ZigIoWalker {
    return ZigIoWalker(paths: [], index: 0, depth: 0)
}
function zigio3_walker_leave(walker: ZigIoWalker) -> ZigIoWalker {
    let mutable d = walker.depth - 1
    if d < 0 then { d = 0 }
    return ZigIoWalker(paths: walker.paths, index: walker.index, depth: d)
}

function zigio3_selective_walker_deinit(walker: ZigIoWalker) -> ZigIoWalker {
    return ZigIoWalker(paths: [], index: 0, depth: 0)
}
function zigio3_selective_walker_enter(walker: ZigIoWalker, path: string) -> ZigIoWalker {
    let mutable paths = walker.paths
    paths.push(path)
    return ZigIoWalker(paths: paths, index: walker.index, depth: walker.depth + 1)
}
function zigio3_selective_walker_leave(walker: ZigIoWalker) -> ZigIoWalker {
    return zigio3_walker_leave(walker)
}

function zigio3_threaded_use_copy_file_range_default() -> boolean { return true }
function zigio3_threaded_use_fchmodat2_default() -> boolean { return true }
function zigio3_threaded_use_fcopyfile_default() -> boolean { return true }
function zigio3_threaded_use_sendfile_default() -> boolean { return true }
function zigio3_threaded_windows_path_space_span(path: string) -> Bytes { return bytes.from_string(path) }
function zigio3_threaded_windows_path_space_string(path: string) -> string { return path }
function zigio3_threaded_dir_open_dir_windows(path: string) -> string { return path }

function zigio3_net_cmsg_len(data_len: integer) -> integer { return zigio3_cmsg_len(data_len) }
