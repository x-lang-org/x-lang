// X standard library compatibility layer: Zig POSIX helpers (module zigposixapi)
//
// Thin wrappers over the runtime POSIX primitives (raw syscall, mmap handles,
// fd I/O, rlimits, terminal attributes, signals, poll, dl_iterate_phdr).  On
// Windows the fallible wrappers return the runtime unsupported error.

module zigposixapi

import bytes
import errors
import format

function zigposixapi_raw_syscall(nr: integer, a1: integer = 0, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0, a6: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_raw_syscall(nr, a1, a2, a3, a4, a5, a6)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_errno() -> integer {
    return _runtime_posix_errno()
}

function zigposixapi_unexpected_errno(code: integer) -> Result<unit, Error> {
    return Result.error(problem: errors.new(kind: ErrorKind.other, message: "unexpected errno " + format.integer(code), code: code))
}

function zigposixapi_dl_iterate_phdr() -> Result<[string], Error> {
    let (status, payload) = _runtime_posix_dl_iterate_phdr()
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_getSelfPhdrs() -> Result<[string], Error> {
    return zigposixapi_dl_iterate_phdr()
}

function zigposixapi_fanotify_init(flags: integer, event_flags: integer) -> Result<integer, Error> {
    return zigposixapi_raw_syscall(300, flags, event_flags, 0, 0, 0, 0)
}

function zigposixapi_fanotify_mark(fd: integer, flags: integer, mask: integer, dirfd: integer, path_name: string = "") -> Result<integer, Error> {
    if path_name.length() != 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "fanotify_mark pathname needs a C string buffer"))
    }
    return zigposixapi_raw_syscall(301, fd, flags, mask, dirfd, 0, 0)
}

function zigposixapi_fanotify_markZ(fd: integer, flags: integer, mask: integer, dirfd: integer, path_name: string = "") -> Result<integer, Error> {
    return zigposixapi_fanotify_mark(fd, flags, mask, dirfd, path_name)
}

function zigposixapi_fdatasync(fd: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_posix_fdatasync(fd)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_getpeername(fd: integer) -> Result<Bytes, Error> {
    let (status, payload) = _runtime_posix_getpeername(fd)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_getrlimit(resource: integer) -> Result<Bytes, Error> {
    let (status, payload) = _runtime_posix_getrlimit(resource)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_setrlimit(resource: integer, limit: Bytes) -> Result<unit, Error> {
    let (status, payload) = _runtime_posix_setrlimit(resource, limit)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_getrusage(who: integer) -> Result<Bytes, Error> {
    let (status, payload) = _runtime_posix_getrusage(who)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_kill(pid: integer, sig: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_posix_kill(pid, sig)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_madvise(handle: integer, offset: integer, length: integer, advice: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_posix_madvise(handle, offset, length, advice)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_memfd_create(name: string, flags: integer) -> Result<integer, Error> {
    let (status, payload) = _runtime_posix_memfd_create(name, flags)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_memfd_createZ(name: string, flags: integer) -> Result<integer, Error> {
    return zigposixapi_memfd_create(name, flags)
}

function zigposixapi_mincore(handle: integer, offset: integer, length: integer) -> Result<Bytes, Error> {
    let (status, payload) = _runtime_posix_mincore(handle, offset, length)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_mmap(length: integer, prot: integer, flags: integer) -> Result<integer, Error> {
    let (status, payload) = _runtime_posix_mmap(length, prot, flags)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_mprotect(handle: integer, offset: integer, length: integer, prot: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_posix_mprotect(handle, offset, length, prot)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_mremap(handle: integer, new_size: integer) -> Result<integer, Error> {
    let (status, payload) = _runtime_posix_mremap(handle, new_size)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_msync(handle: integer, offset: integer, length: integer, flags: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_posix_msync(handle, offset, length, flags)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_munmap(handle: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_posix_munmap(handle)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_name_to_handle_at(dfd: integer, path_name: string, handle_bytes: integer, mount_id: integer) -> Result<integer, Error> {
    if path_name.length() != 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "name_to_handle_at pathname needs a C string buffer"))
    }
    return zigposixapi_raw_syscall(303, dfd, 0, handle_bytes, mount_id, 0, 0)
}

function zigposixapi_name_to_handle_atZ(dfd: integer, path_name: string, handle_bytes: integer, mount_id: integer) -> Result<integer, Error> {
    return zigposixapi_name_to_handle_at(dfd, path_name, handle_bytes, mount_id)
}

function zigposixapi_openat(dirfd: integer, path_name: string, flags: integer, mode: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_posix_openat(dirfd, path_name, flags, mode)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_openatZ(dirfd: integer, path_name: string, flags: integer, mode: integer = 0) -> Result<integer, Error> {
    return zigposixapi_openat(dirfd, path_name, flags, mode)
}

function zigposixapi_perf_event_open(attributes: Bytes, pid: integer, cpu: integer, group_fd: integer, flags: integer) -> Result<integer, Error> {
    let (status, payload) = _runtime_posix_perf_event_open(attributes, pid, cpu, group_fd, flags)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_poll(fds: Bytes, nfds: integer, timeout: integer) -> Result<Bytes, Error> {
    let (status, payload) = _runtime_posix_poll(fds, nfds, timeout)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_ppoll(fds: Bytes, nfds: integer, timeout: integer) -> Result<Bytes, Error> {
    return zigposixapi_poll(fds, nfds, timeout)
}

function zigposixapi_prctl(option: integer, a2: integer = 0, a3: integer = 0, a4: integer = 0, a5: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_posix_prctl(option, a2, a3, a4, a5)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_ptrace(request: integer, pid: integer, addr: integer = 0, data: integer = 0) -> Result<integer, Error> {
    let (status, payload) = _runtime_posix_ptrace(request, pid, addr, data)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_read(fd: integer, length: integer) -> Result<Bytes, Error> {
    let (status, payload) = _runtime_posix_read(fd, length)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_reboot(command: integer, arg: integer) -> Result<unit, Error> {
    return Result.error(problem: errors.new(kind: ErrorKind.permission_denied, message: "reboot requires privileged system administration"))
}

function zigposixapi_sched_getaffinity(pid: integer, length: integer) -> Result<Bytes, Error> {
    let (status, payload) = _runtime_posix_sched_getaffinity(pid, length)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_setsockopt(fd: integer, level: integer, option: integer, value: Bytes) -> Result<unit, Error> {
    let (status, payload) = _runtime_posix_setsockopt(fd, level, option, value)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_getsockopt(fd: integer, level: integer, option: integer, length: integer) -> Result<Bytes, Error> {
    let (status, payload) = _runtime_posix_getsockopt(fd, level, option, length)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_sigaction(signum: integer, mode: integer, flags: integer) -> Result<Bytes, Error> {
    let (status, payload) = _runtime_posix_sigaction(signum, mode, flags)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_sigaltstack(enable: integer, size: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_posix_sigaltstack(enable, size)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_signalfd(fd: integer, low: integer, high: integer, flags: integer) -> Result<integer, Error> {
    let (status, payload) = _runtime_posix_signalfd(fd, low, high, flags)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_sigprocmask(how: integer, low: integer, high: integer) -> Result<Bytes, Error> {
    let (status, payload) = _runtime_posix_sigprocmask(how, low, high)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_sync() -> Result<unit, Error> {
    let (status, payload) = _runtime_posix_sync()
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_syncfs(fd: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_posix_syncfs(fd)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_sysctl(name: string) -> Result<string, Error> {
    return Result.error(problem: errors.new(kind: ErrorKind.unsupported, message: "sysctl is not available in this X runtime"))
}

function zigposixapi_tcgetattr(fd: integer) -> Result<Bytes, Error> {
    let (status, payload) = _runtime_posix_tcgetattr(fd)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_tcsetattr(fd: integer, actions: integer, attributes: Bytes) -> Result<unit, Error> {
    let (status, payload) = _runtime_posix_tcsetattr(fd, actions, attributes)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_tcgetpgrp(fd: integer) -> Result<integer, Error> {
    let (status, payload) = _runtime_posix_tcgetpgrp(fd)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_tcsetpgrp(fd: integer, pgrp: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_posix_tcsetpgrp(fd, pgrp)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_uname() -> Result<Bytes, Error> {
    let (status, payload) = _runtime_posix_uname()
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_close(fd: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_posix_close(fd)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_fsync(fd: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_posix_fsync(fd)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_pread(fd: integer, length: integer, offset: integer) -> Result<Bytes, Error> {
    let (status, payload) = _runtime_posix_pread(fd, length, offset)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_pwrite(fd: integer, data: Bytes, offset: integer) -> Result<integer, Error> {
    let (status, payload) = _runtime_posix_pwrite(fd, data, offset)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_write(fd: integer, data: Bytes) -> Result<integer, Error> {
    let (status, payload) = _runtime_posix_write(fd, data)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_mem_read(handle: integer, offset: integer, length: integer) -> Result<Bytes, Error> {
    let (status, payload) = _runtime_posix_mem_read(handle, offset, length)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}

function zigposixapi_mem_write(handle: integer, offset: integer, data: Bytes) -> Result<integer, Error> {
    let (status, payload) = _runtime_posix_mem_write(handle, offset, data)
    if status == 0 then { return Result.ok(value: payload) }
    return Result.error(problem: errors.from_runtime(status, payload))
}
