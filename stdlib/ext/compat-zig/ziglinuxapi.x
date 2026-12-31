// X standard library compatibility layer: Zig Linux helpers (module ziglinuxapi)
//
// Generates per-operation wrappers over the runtime raw-syscall/memory/io_uring
// primitives.  Syscall numbers follow the Linux x86_64 ABI exposed by Zig
// std.os.linux.syscalls.X86; non-Linux targets report unsupported errors from
// the runtime primitives.

module ziglinuxapi

import zigposixapi
import bytes
import errors
import thread

function ziglinuxapi_cvt(status: integer, payload: any) -> Result<integer, Error> {
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function ziglinuxapi_errno(rc: integer) -> integer {
    if rc == -1 then { return _runtime_posix_errno() }
    return 0
}

function ziglinuxapi_byte(data: Bytes, index: integer) -> integer {
    let item = bytes.get(data, index)
    when item is {
        Option.some(value: v) => { return v }
        Option.none => { return 0 }
    }
    return 0
}

function ziglinuxapi_ser_iso7816_t(value: integer = 0) -> integer {
    return value & 65535
}

function ziglinuxapi_inotify_event_get_name(data: Bytes, offset: integer = 16) -> string {
    let mutable out = new_string_builder()
    let mutable i = offset
    while i < bytes.length(data) {
        let b = ziglinuxapi_byte(data, i)
        if b == 0 then { break }
        out.append_char(b as character)
        i = i + 1
    }
    return out.to_string()
}

function ziglinuxapi_io_uring_cqe_err(value: integer) -> integer { return value & 4294967295 }
function ziglinuxapi_io_uring_cqe_buffer_id(value: integer) -> integer { return (value >> 32) & 65535 }
function ziglinuxapi_io_uring_probe_op_is_supported(flags: integer) -> boolean { return (flags & 1) != 0 }
function ziglinuxapi_io_uring_probe_is_supported(probe: Bytes, op: integer) -> boolean {
    if op < 0 or op >= 256 then { return false }
    let flags = ziglinuxapi_byte(probe, 16 + op * 8 + 2) | (ziglinuxapi_byte(probe, 16 + op * 8 + 3) << 8)
    return (flags & 1) != 0
}

function ziglinuxapi_io_uring_setup(entries: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_setup(entries)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_io_uring_enter(handle: integer = 0, to_submit: integer = 0, min_complete: integer = 0, flags: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(handle, to_submit, min_complete, flags)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_io_uring_register(handle: integer = 0, opcode: integer = 0, arg: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_register(handle, opcode, arg)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_sqe_store64(data: Bytes, offset: integer, value: integer) {
    let mutable v = value
    let mutable i = 0
    while i < 8 {
        bytes.set(data, offset + i, v & 255)
        v = v >> 8
        i = i + 1
    }
}

function ziglinuxapi_sqe_prep(opcode: integer, sqe: Bytes, a1: integer, a2: integer, a3: integer, a4: integer) -> Result<Bytes, Error> {
    let out = bytes.new(64)
    bytes.append_byte_times(out, 0, 64)
    let mutable i = 0
    while i < bytes.length(sqe) and i < 64 {
        bytes.set(out, i, ziglinuxapi_byte(sqe, i))
        i = i + 1
    }
    bytes.set(out, 0, opcode & 255)
    bytes.set(out, 4, a1 & 255)
    bytes.set(out, 5, (a1 >> 8) & 255)
    bytes.set(out, 6, (a1 >> 16) & 255)
    bytes.set(out, 7, (a1 >> 24) & 255)
    ziglinuxapi_sqe_store64(out, 8, a2)
    ziglinuxapi_sqe_store64(out, 16, a3)
    bytes.set(out, 24, a4 & 255)
    bytes.set(out, 25, (a4 >> 8) & 255)
    bytes.set(out, 26, (a4 >> 16) & 255)
    bytes.set(out, 27, (a4 >> 24) & 255)
    return Result.ok(value: out)
}

function ziglinuxapi_sqe_set_flags(sqe: Bytes, flags: integer) -> Bytes {
    let mutable out = sqe
    if bytes.length(out) < 64 then {
        let grown = bytes.new(64)
        bytes.append_byte_times(grown, 0, 64)
        let mutable i = 0
        while i < bytes.length(out) {
            bytes.set(grown, i, ziglinuxapi_byte(out, i))
            i = i + 1
        }
        out = grown
    }
    bytes.set(out, 1, flags & 255)
    return out
}

function ziglinuxapi_sqe_link_next(sqe: Bytes) -> Bytes {
    let flags = ziglinuxapi_byte(sqe, 1) | 4
    return ziglinuxapi_sqe_set_flags(sqe, flags)
}

function ziglinuxapi_bpf(cmd: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(321, cmd, a1, a2, a3, a4, 0)
}

function ziglinuxapi_bpf_map_create(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<integer, Error> {
    return ziglinuxapi_bpf(0, a1, a2, a3, a4)
}

function ziglinuxapi_bpf_map_lookup_elem(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<integer, Error> {
    return ziglinuxapi_bpf(1, a1, a2, a3, a4)
}

function ziglinuxapi_bpf_map_update_elem(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<integer, Error> {
    return ziglinuxapi_bpf(2, a1, a2, a3, a4)
}

function ziglinuxapi_bpf_map_delete_elem(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<integer, Error> {
    return ziglinuxapi_bpf(3, a1, a2, a3, a4)
}

function ziglinuxapi_bpf_map_get_next_key(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<integer, Error> {
    return ziglinuxapi_bpf(4, a1, a2, a3, a4)
}

function ziglinuxapi_bpf_prog_load(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<integer, Error> {
    return ziglinuxapi_bpf(5, a1, a2, a3, a4)
}

function ziglinuxapi_tls_get_thread_pointer() -> integer { return thread.current_id() }
function ziglinuxapi_tls_init_static() -> integer { return 0 }
function ziglinuxapi_tls_prepare_area(size: integer = 0) -> integer {
    if size < 0 then { return 0 }
    return size
}
function ziglinuxapi_tls_set_thread_pointer(value: integer = 0) -> integer { return value }

function ziglinuxapi_iouring_buffergroup_deinit(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_buffergroup_get(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_buffergroup_get_by_id(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_buffergroup_init(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_buffergroup_put(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_buffergroup_recv(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_buffergroup_recv_multishot(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_completionqueue_deinit(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_completionqueue_init(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_submissionqueue_deinit(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_submissionqueue_init(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_accept(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_accept_direct(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_accept_multishot(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_accept_multishot_direct(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_bind(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_buf_ring_add(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_buf_ring_advance(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_buf_ring_init(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_buf_ring_mask(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_cancel(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_close(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_close_direct(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_cmd_sock(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_connect(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_copy_cqe(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_copy_cqes(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_cq_advance(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_cq_ready(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_cq_ring_needs_flush(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_cqe_seen(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_deinit(ring: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_close(ring)
    if status == 0 then { return Result.ok(value: 0) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function ziglinuxapi_iouring_enter(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_epoll_ctl(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_fallocate(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_flush_sq(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_free_buf_ring(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_fsync(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_get_probe(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_get_sqe(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_getsockopt(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_init(entries: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_setup(entries)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_init_params(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_link_timeout(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_linkat(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_listen(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_mkdirat(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_nop(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_openat(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_openat_direct(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_poll_add(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_poll_remove(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_poll_update(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_provide_buffers(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_read(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_read_fixed(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_recv(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_recvmsg(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_register_buffers(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_register(ring, a1, a2)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_register_eventfd(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_register(ring, a1, a2)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_register_eventfd_async(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_register(ring, a1, a2)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_register_file_alloc_range(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_register(ring, a1, a2)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_register_files(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_register(ring, a1, a2)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_register_files_sparse(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_register(ring, a1, a2)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_register_files_update(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_register(ring, a1, a2)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_register_napi(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_register(ring, a1, a2)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_remove_buffers(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_renameat(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_send(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_send_zc(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_send_zc_fixed(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_sendmsg(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_sendmsg_zc(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_setsockopt(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_setup_buf_ring(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_shutdown(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_socket(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_socket_direct(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_socket_direct_alloc(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_splice(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_sq_ready(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_sq_ring_needs_enter(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_statx(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_submit(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_submit_and_wait(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_symlinkat(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_timeout(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_timeout_remove(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_unlinkat(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_unregister_buffers(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_register(ring, a1, a2)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_unregister_eventfd(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_register(ring, a1, a2)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_unregister_files(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_register(ring, a1, a2)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_unregister_napi(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_register(ring, a1, a2)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_waitid(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_write(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_write_fixed(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_iouring_writev(ring: integer = 0, a1: integer = 0, a2: integer = 0, a3: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_linux_iouring_enter(ring, a1, a2, a3)
    return ziglinuxapi_cvt(status, payload)
}

function ziglinuxapi_accept(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(43, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_accept4(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(364, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_acct(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(51, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_bind(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(361, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_brk(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(45, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_cachestat(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(451, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_capget(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(184, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_capset(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(185, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_chroot(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(61, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_clock_settime(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(264, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_clone(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(120, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_clone2(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(120, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_clone5(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(120, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_close_range(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(436, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_connect(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(362, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_copy_file_range(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(377, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_create(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(8, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_dup(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(41, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_dup2(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(63, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_dup3(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(330, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_epoll_create(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(254, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_epoll_create1(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(329, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_epoll_ctl(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(255, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_epoll_pwait(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(319, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_epoll_wait(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(256, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_eventfd(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(323, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_execve(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(11, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_execveat(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(358, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_fadvise(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(272, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_fallocate(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(324, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_fchdir(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(133, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_fchmod(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(94, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_fchown(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(95, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_fcntl(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(55, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_fgetxattr(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(231, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_flistxattr(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(234, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_flock(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(143, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_fork(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(2, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_fremovexattr(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(237, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_fsconfig(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(431, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_fsetxattr(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(228, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_fsmount(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(432, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_fsopen(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(430, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_fspick(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(433, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_ftruncate(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(93, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_futex(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(240, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_futex2_requeue(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(456, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_futex2_wait(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(455, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_futex2_waitv(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(449, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_futex2_wake(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(454, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_futex_3arg(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(202, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_futex_4arg(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(202, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_futimens(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(280, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_getcpu(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(318, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_getdents(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(141, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_getdents64(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(220, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_getitimer(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(105, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_getpgid(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(132, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_getresgid(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(171, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_getresuid(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(165, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_getsid(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(147, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_getsockname(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(367, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_getxattr(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(229, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_inotify_add_watch(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(292, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_inotify_init1(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(332, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_inotify_rm_watch(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(293, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_sqe_prep_accept(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(13, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_accept_direct(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(14, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_bind(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(15, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_cancel(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(16, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_cancel_fd(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(17, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_close(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(19, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_close_direct(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(20, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_cmd_sock(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(21, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_connect(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(22, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_epoll_ctl(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(23, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_fallocate(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(24, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_files_update(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(25, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_files_update_alloc(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(26, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_fsync(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(27, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_link_timeout(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(28, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_linkat(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(29, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_listen(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(30, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_mkdirat(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(31, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_multishot_accept(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(32, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_multishot_accept_direct(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(33, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_nop(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(34, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_openat(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(35, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_openat_direct(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(36, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_poll_add(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(37, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_poll_remove(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(38, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_poll_update(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(39, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_provide_buffers(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(40, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_read(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(41, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_read_fixed(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(42, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_readv(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(43, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_recv(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(44, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_recv_multishot(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(45, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_recvmsg(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(46, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_recvmsg_multishot(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(47, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_remove_buffers(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(48, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_renameat(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(49, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_rw(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(50, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_send(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(51, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_send_zc(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(52, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_send_zc_fixed(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(53, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_sendmsg(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(54, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_sendmsg_zc(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(55, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_shutdown(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(56, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_socket(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(57, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_socket_direct(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(58, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_socket_direct_alloc(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(59, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_splice(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(60, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_statx(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(61, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_symlinkat(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(62, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_timeout(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(63, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_timeout_remove(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(64, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_unlinkat(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(65, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_waitid(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(66, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_write(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(67, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_write_fixed(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(68, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_sqe_prep_writev(sqe: Bytes = bytes.new(), a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0) -> Result<Bytes, Error> {
    return ziglinuxapi_sqe_prep(69, sqe, a1, a2, a3, a4)
}

function ziglinuxapi_ioctl(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(54, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_lgetxattr(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(230, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_listen(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(363, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_listxattr(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(232, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_llistxattr(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(233, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_llseek(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(140, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_lremovexattr(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(236, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_lseek(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(19, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_lsetxattr(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(227, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_map_shadow_stack(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(453, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_mknod(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(14, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_mknodat(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(297, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_mlock(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(150, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_mlock2(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(376, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_mlockall(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(152, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_mount(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(21, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_mount_setattr(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(442, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_move_mount(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(429, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_mseal(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(462, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_munlock(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(151, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_munlockall(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(153, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_open(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(5, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_pause(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(29, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_pidfd_getfd(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(438, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_pidfd_open(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(434, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_pidfd_send_signal(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(424, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_pipe(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(42, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_pipe2(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(331, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_pivot_root(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(217, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_preadv(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(333, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_preadv2(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(378, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_prlimit(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(340, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_process_vm_readv(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(347, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_process_vm_writev(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(348, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_pwritev(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(334, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_pwritev2(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(379, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_readv(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(145, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_recvfrom(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(371, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_recvmmsg(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(337, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_recvmsg(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(372, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_removexattr(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(235, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_sched_getattr(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(352, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_sched_getparam(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(155, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_sched_getscheduler(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(157, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_sched_rr_get_interval(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(161, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_sched_setaffinity(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(241, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_sched_setattr(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(351, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_sched_setparam(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(154, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_sched_setscheduler(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(156, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_seccomp(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(354, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_sendfile(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(187, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_sendmmsg(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(345, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_sendmsg(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(370, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_sendto(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(369, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_set_tid_address(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(258, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_setegid(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(119, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_seteuid(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(117, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_setgid(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(46, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_setgroups(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(81, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_setitimer(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(104, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_setns(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(346, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_setpgid(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(57, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_setregid(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(71, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_setresgid(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(170, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_setresuid(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(164, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_setreuid(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(70, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_setsid(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(66, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_settimeofday(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(79, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_setuid(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(23, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_setxattr(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(226, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_shutdown(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(373, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_socket(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(359, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_socketpair(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(360, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_statx(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(383, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_sys_riscv_hwprobe(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "Linux syscall unavailable on this architecture"))
}

function ziglinuxapi_sysinfo(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(116, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_tcdrain(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(54, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_tee(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(315, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_tgkill(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(270, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_timerfd_create(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(322, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_timerfd_gettime(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(326, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_timerfd_settime(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(325, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_tkill(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(238, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_umount(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(22, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_umount2(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(52, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_unshare(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(310, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_utimensat(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(320, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_wait4(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(114, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_waitid(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(284, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_waitpid(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(7, a1, a2, a3, a4, a5, a6)
}

function ziglinuxapi_writev(a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    return zigposixapi.raw_syscall(146, a1, a2, a3, a4, a5, a6)
}

