// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/internal/runtime/cgroup/cgroup_linux.x
module cgroup

import internal.runtime.syscall.linux
import unsafe as _

const V2_MAX_FILE = "/cpu.max\x00"

const V1_QUOTA_FILE = "/cpu.cfs_quota_us\x00"

const V1_PERIOD_FILE = "/cpu.cfs_period_us\x00"

// CPU owns the FDs required to read the CPU limit from a cgroup.
export struct CPU {
    version: Version,
    quota_fd: integer,
    period_fd: integer,
}

export function (c: CPU).close() {
    when c.version is {
        V1 => {
            linux::close(c.quota_fd)
            linux::close(c.period_fd)
        }
        V2 => {
            linux::close(c.quota_fd)
        }
        _ => {
            throw("impossible cgroup version")
        }
    }
}

//x:linkname check_buffer_size internal/runtime/cgroup.checkBufferSize
function check_buffer_size(s: [byte], size: integer) {
    if s.length() != size {
        println("runtime: cgroup buffer length", s.length(), "want", size)
        throw("runtime: cgroup invalid buffer length")
    }
}

//x:linkname open_cpu internal/runtime/cgroup.OpenCPU
// open_cpu returns a CPU for the CPU cgroup containing the current process, or
// ErrNoCgroup if the process is not in a CPU cgroup.
// scratch must have length ScratchSize.
export function open_cpu(scratch: [byte]) -> (CPU, Error) {
    check_buffer_size(scratch, SCRATCH_SIZE)
    let base = scratch[..<PATH_SIZE]
    let scratch2 = scratch[PATH_SIZE..]
    let (n, version, err) = find_cpu(base, scratch2)
    if err != nil {
        return (CPU {}, err)
    }
    when version is {
        1 => {
            let mutable n2 = base[n..].copy_from(V1_QUOTA_FILE)
            let mutable path = base[..<n + n2]
            let (quota_fd, mutable errno) = linux::open(&path[0], linux::O_RDONLY | linux::O_CLOEXEC, 0)
            if errno != 0 {
                return (CPU {}, err_syscall_failed)
            }
            n2 = base[n..].copy_from(V1_PERIOD_FILE)
            path = base[..<n + n2]
            let (period_fd, _re_0_1) = linux::open(&path[0], linux::O_RDONLY | linux::O_CLOEXEC, 0)
            errno = _re_0_1
            if errno != 0 {
                return (CPU {}, err_syscall_failed)
            }
            let c = CPU { version: 1, quota_fd: quota_fd, period_fd: period_fd }
            return (c, nil)
        }
        2 => {
            let n2 = base[n..].copy_from(V2_MAX_FILE)
            let mutable path = base[..<n + n2]
            let (max_fd, errno) = linux::open(&path[0], linux::O_RDONLY | linux::O_CLOEXEC, 0)
            if errno != 0 {
                return (CPU {}, err_syscall_failed)
            }
            let c = CPU { version: 2, quota_fd: max_fd, period_fd: -1 }
            return (c, nil)
        }
        _ => {
            throw("impossible cgroup version")
            panic("unreachable")
        }
    }
}

//x:linkname read_cpu_limit internal/runtime/cgroup.ReadCPULimit
// Returns average CPU throughput limit from the cgroup, or ok false if there
// is no limit.
export function read_cpu_limit(c: CPU) -> (float, boolean, Error) {
    when c.version is {
        1 => {
            let (quota, mutable err) = read_v1_number(c.quota_fd)
            if err != nil {
                return (0, false, err_malformed_file_inner)
            }
            if quota < 0 {
                return (0, false, nil)
            }
            let (period, _re_1_1) = read_v1_number(c.period_fd)
            err = _re_1_1
            if err != nil {
                return (0, false, err_malformed_file_inner)
            }
            return ((quota as float) / (period as float), true, nil)
        }
        2 => {
            return read_v2_limit(c.quota_fd)
        }
        _ => {
            throw("impossible cgroup version")
            panic("unreachable")
        }
    }
}

//x:linkname read_v1_number internal/runtime/cgroup.readV1Number
// Returns the value from the quota/period file.
function read_v1_number(fd: integer) -> (int64, Error) {
    let b: [byte; 64] = ([byte; 64])::zero()
    let (n, errno) = linux::pread(fd, b[..], 0)
    if errno != 0 {
        return (0, err_syscall_failed)
    }
    if n == b.length() {
        return (0, err_malformed_file_inner)
    }
    let buf = b[..<n]
    return parse_v1_number_inner(buf)
}

//x:linkname read_v2_limit internal/runtime/cgroup.readV2Limit
// Returns CPU throughput limit, or ok false if there is no limit.
function read_v2_limit(fd: integer) -> (float, boolean, Error) {
    let b: [byte; 64] = ([byte; 64])::zero()
    let (n, errno) = linux::pread(fd, b[..], 0)
    if errno != 0 {
        return (0, false, err_syscall_failed)
    }
    if n == b.length() {
        return (0, false, err_malformed_file_inner)
    }
    let buf = b[..<n]
    return parse_v2_limit_inner(buf)
}

//x:linkname find_cpu internal/runtime/cgroup.FindCPU
// find_cpu finds the path to the CPU cgroup that this process is a member of
// and places it in out. scratch is a scratch buffer for internal use.
// out must have length PathSize. scratch must have length ParseSize.
// Returns the number of bytes written to out and the cgroup version (1 or 2).
// Returns ErrNoCgroup if the process is not in a CPU cgroup.
export function find_cpu(out: [byte], scratch: [byte]) -> (integer, Version, Error) {
    check_buffer_size(out, PATH_SIZE)
    check_buffer_size(scratch, PARSE_SIZE)
    let (mutable n, version, mutable err) = find_cpu_cgroup(out, scratch)
    if err != nil {
        return (0, 0, err)
    }
    (n, err) = find_cpu_mount_point(out, out[..<n], version, scratch)
    return (n, version, err)
}

//x:linkname find_cpu_cgroup internal/runtime/cgroup.FindCPUCgroup
// find_cpu_cgroup finds the path to the CPU cgroup that this process is a member of
// and places it in out. scratch is a scratch buffer for internal use.
// out must have length PathSize. scratch must have length ParseSize.
// Returns the number of bytes written to out and the cgroup version (1 or 2).
// Returns ErrNoCgroup if the process is not in a CPU cgroup.
export function find_cpu_cgroup(out: [byte], scratch: [byte]) -> (integer, Version, Error) {
    let mutable path = "/proc/self/cgroup\x00" as [byte]
    let (fd, errno) = linux::open(&path[0], linux::O_RDONLY | linux::O_CLOEXEC, 0)
    if errno == linux::ENOENT {
        return (0, 0, err_no_cgroup)
    } else if errno != 0 {
        return (0, 0, err_syscall_failed)
    }
    let (n, version, err) = parse_cpu_cgroup_inner(fd, linux::read, out[..], scratch)
    if err != nil {
        linux::close(fd)
        return (0, 0, err)
    }
    linux::close(fd)
    return (n, version, nil)
}

//x:linkname find_cpu_mount_point internal/runtime/cgroup.FindCPUMountPoint
// find_cpu_mount_point finds the mount point containing the specified cgroup and
// version with cpu controller, and compose the full path to the cgroup in out.
// scratch is a scratch buffer for internal use.
// out must have length PathSize, may overlap with cgroup.
// scratch must have length ParseSize.
// Returns the number of bytes written to out.
// Returns ErrNoCgroup if no matching mount point is found.
export function find_cpu_mount_point(out: [byte], cgroup: [byte], version: Version, scratch: [byte]) -> (integer, Error) {
    check_buffer_size(out, PATH_SIZE)
    check_buffer_size(scratch, PARSE_SIZE)
    let mutable path = "/proc/self/mountinfo\x00" as [byte]
    let (fd, errno) = linux::open(&path[0], linux::O_RDONLY | linux::O_CLOEXEC, 0)
    if errno == linux::ENOENT {
        return (0, err_no_cgroup)
    } else if errno != 0 {
        return (0, err_syscall_failed)
    }
    let (n, err) = parse_cpu_mount_inner(fd, linux::read, out, cgroup, version, scratch)
    if err != nil {
        linux::close(fd)
        return (0, err)
    }
    linux::close(fd)
    return (n, nil)
}
