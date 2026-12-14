// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && (386 || arm || mips || mipsle || (gccgo && (ppc || s390)))

// Translated from go1.27.5 src/runtime/os_linux32.go
module runtime

import unsafe

//go:linkname configure64bits_time_on32_bits_architectures runtime.configure64bitsTimeOn32BitsArchitectures
// configure64bits_time_on32_bits_architectures decides whether to use the
// 64-bit time variants of futex and timer_settime on 32-bit Linux.
// The choice is normally made by parsing the kernel release string
// from uname, because probing with -ENOSYS misbehaves on some
// kernels: Android 8.0-10 (API 26-29) has a seccomp filter that kills
// the process on unknown syscalls instead of returning -ENOSYS, and
// some older Synology kernels reuse the new syscall numbers for
// unrelated vendor syscalls, which silently runs the wrong thing.
// If the kernel release string can't be parsed, fall back to probing
// futex_time64 with a no-op FUTEX_WAKE: the kernels that motivated
// the version check above all report parseable uname strings, so
// reaching the probing fallback generally means we are on neither,
// and probing is the safest available signal.
function configure64bits_time_on32_bits_architectures() {
    {
        let (kv, ok) = get_kernel_version()
        if ok {
            use64bits_time_on32bits = kv.ge(5, 1)
            return
        }
    }
    use64bits_time_on32bits = probe_futex_time64()
}

//go:linkname probe_futex_time64 runtime.probeFutexTime64
// probe_futex_time64 reports whether the futex_time64 syscall is
// available on the running kernel. It issues a FUTEX_WAKE_PRIVATE
// with a wake count of 0, which is a no-op if the syscall exists and
// returns -ENOSYS otherwise. timer_settime64 was added to the kernel
// in the same release (Linux 5.1), so a single probe covers both.
function probe_futex_time64() -> boolean {
    let mutable word: uint32 = 0
    let ret = futex_time64((&word) as unsafe::Pointer, FUTEX_WAKE_PRIVATE, 0, nil, nil, 0)
    return ret != -ENOSYS
}

//go:noescape
extern function futex_time32(addr: unsafe::Pointer, op: int32, val: uint32, ts: &Timespec32, addr2: unsafe::Pointer, val3: uint32) -> int32

//go:noescape
extern function futex_time64(addr: unsafe::Pointer, op: int32, val: uint32, ts: &Timespec, addr2: unsafe::Pointer, val3: uint32) -> int32

//go:linkname use64bits_time_on32bits runtime.use64bitsTimeOn32bits
let mutable use64bits_time_on32bits: boolean

//go:nosplit
function futex(addr: unsafe::Pointer, op: int32, val: uint32, ts: &Timespec, addr2: unsafe::Pointer, val3: uint32) -> int32 {
    if use64bits_time_on32bits {
        return futex_time64(addr, op, val, ts, addr2, val3)
    }
    let mutable ts32 = Timespec32 {}
    let mutable pts32: &Timespec32 = nil
    if ts != nil {
        ts32 = ts.must_downcast_to_timespec32()
        pts32 = &ts32
    }
    return futex_time32(addr, op, val, pts32, addr2, val3)
}

//go:noescape
extern function timer_settime32(timerid: int32, flags: int32, new: &Itimerspec32, old: &Itimerspec32) -> int32

//go:noescape
extern function timer_settime64(timerid: int32, flags: int32, new: &Itimerspec, old: &Itimerspec) -> int32

//go:nosplit
function timer_settime(timerid: int32, flags: int32, new: &Itimerspec, old: &Itimerspec) -> int32 {
    if use64bits_time_on32bits {
        return timer_settime64(timerid, flags, new, old)
    }
    let mutable newts = Itimerspec32 {}
    let mutable oldts = Itimerspec32 {}
    let mutable new32: &Itimerspec32 = nil
    let mutable old32: &Itimerspec32 = nil
    if new != nil {
        newts.it_interval = new.it_interval.must_downcast_to_timespec32()
        newts.it_value = new.it_value.must_downcast_to_timespec32()
        new32 = &newts
    }
    if old != nil {
        oldts.it_interval = old.it_interval.must_downcast_to_timespec32()
        oldts.it_value = old.it_value.must_downcast_to_timespec32()
        old32 = &oldts
    }
    return timer_settime32(timerid, flags, new32, old32)
}

// Timespec.must_downcast_to_timespec32 converts a 64-bit timespec to a 32-bit
// timespec and throws if the value cannot be represented in 32 bits.
//go:nosplit
function (ts: Timespec).must_downcast_to_timespec32() -> Timespec32 {
    let mutable r = Timespec32 {}
    r.tv_sec = ts.tv_sec as int32
    if ts.tv_sec != r.tv_sec as int64 {
        throw("timespec64 value cannot be represented in timespec32")
    }
    r.tv_nsec = ts.tv_nsec as int32
    return r
}
