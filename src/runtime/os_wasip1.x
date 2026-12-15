// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build wasip1

// X 0.0.1 — src/runtime/os_wasip1.x
module runtime

import structs
import unsafe

// GOARCH=wasm currently has 64 bits pointers, but the WebAssembly host expects
// pointers to be 32 bits so we use this type alias to represent pointers in
// structs and arrays passed as arguments to WASI functions.
// Note that the use of an integer type prevents the compiler from tracking
// pointers passed to WASI functions, so we must use KeepAlive to explicitly
// retain the objects that could otherwise be reclaimed by the GC.
alias Uintptr32 = uint32

// https://github.com/WebAssembly/WASI/blob/a2b96e81c0586125cc4dc79a5be0b78d9a059925/legacy/preview1/docs.md#-size-u32
alias Size = uint32

// https://github.com/WebAssembly/WASI/blob/a2b96e81c0586125cc4dc79a5be0b78d9a059925/legacy/preview1/docs.md#-errno-variant
alias Errno = uint32

// https://github.com/WebAssembly/WASI/blob/a2b96e81c0586125cc4dc79a5be0b78d9a059925/legacy/preview1/docs.md#-filesize-u64
alias Filesize = uint64

// https://github.com/WebAssembly/WASI/blob/a2b96e81c0586125cc4dc79a5be0b78d9a059925/legacy/preview1/docs.md#-timestamp-u64
alias Timestamp = uint64

// https://github.com/WebAssembly/WASI/blob/a2b96e81c0586125cc4dc79a5be0b78d9a059925/legacy/preview1/docs.md#-clockid-variant
alias Clockid = uint32

const CLOCK_REALTIME: Clockid = 0

const CLOCK_MONOTONIC: Clockid = 1

// https://github.com/WebAssembly/WASI/blob/a2b96e81c0586125cc4dc79a5be0b78d9a059925/legacy/preview1/docs.md#-iovec-record
struct Iovec {
    buf: Uintptr32,
    buf_len: Size,
}

//x:wasmimport wasi_snapshot_preview1 proc_exit
extern function exit(code: int32)

//x:wasmimport wasi_snapshot_preview1 args_get
//x:noescape
extern function args_get(argv: &Uintptr32, argv_buf: &byte) -> Errno

//x:wasmimport wasi_snapshot_preview1 args_sizes_get
//x:noescape
extern function args_sizes_get(argc: &Size, argv_buf_len: &Size) -> Errno

//x:wasmimport wasi_snapshot_preview1 clock_time_get
//x:noescape
extern function clock_time_get(clock_id: Clockid, precision: Timestamp, time: &Timestamp) -> Errno

//x:wasmimport wasi_snapshot_preview1 environ_get
//x:noescape
extern function environ_get(environ: &Uintptr32, environ_buf: &byte) -> Errno

//x:wasmimport wasi_snapshot_preview1 environ_sizes_get
//x:noescape
extern function environ_sizes_get(environ_count: &Size, environ_buf_len: &Size) -> Errno

//x:wasmimport wasi_snapshot_preview1 fd_write
//x:noescape
extern function fd_write(fd: int32, iovs: unsafe::Pointer, iovs_len: Size, nwritten: &Size) -> Errno

//x:wasmimport wasi_snapshot_preview1 random_get
//x:noescape
extern function random_get(buf: &byte, buf_len: Size) -> Errno

alias Eventtype = uint8

const EVENTTYPE_CLOCK: Eventtype = 0

const EVENTTYPE_FD_READ: Eventtype = 1

const EVENTTYPE_FD_WRITE: Eventtype = 2

alias Eventrwflags = uint16

const FD_READWRITE_HANGUP: Eventrwflags = 1

alias Userdata = uint64

// The go:wasmimport directive currently does not accept values of type uint16
// in arguments or returns of the function signature. Most WASI imports return
// an errno value, which we have to define as uint32 because of that limitation.
// However, the WASI errno type is intended to be a 16 bits integer, and in the
// event struct the error field should be of type errno. If we used the errno
// type for the error field it would result in a mismatching field alignment and
// struct size because errno is declared as a 32 bits type, so we declare the
// error field as a plain uint16.
struct Event {
    _: structs::HostLayout,
    userdata: Userdata,
    error: uint16,
    typ: Eventtype,
    fd_readwrite: EventFdReadwrite,
}

struct EventFdReadwrite {
    _: structs::HostLayout,
    nbytes: Filesize,
    flags: Eventrwflags,
}

alias Subclockflags = uint16

const SUBSCRIPTION_CLOCK_ABSTIME: Subclockflags = 1

struct SubscriptionClock {
    _: structs::HostLayout,
    id: Clockid,
    timeout: Timestamp,
    precision: Timestamp,
    flags: Subclockflags,
}

struct SubscriptionFdReadwrite {
    _: structs::HostLayout,
    fd: int32,
}

struct Subscription {
    _: structs::HostLayout,
    userdata: Userdata,
    u: SubscriptionUnion,
}

type SubscriptionUnion = [uint64; 5]

function (mutable u: &SubscriptionUnion).eventtype() -> &Eventtype {
    return (&u[0]) as unsafe::Pointer as &Eventtype
}

function (mutable u: &SubscriptionUnion).subscription_clock() -> &SubscriptionClock {
    return (&u[1]) as unsafe::Pointer as &SubscriptionClock
}

function (mutable u: &SubscriptionUnion).subscription_fd_readwrite() -> &SubscriptionFdReadwrite {
    return (&u[1]) as unsafe::Pointer as &SubscriptionFdReadwrite
}

//x:wasmimport wasi_snapshot_preview1 poll_oneoff
//x:noescape
extern function poll_oneoff(in: &Subscription, out: &Event, nsubscriptions: Size, nevents: &Size) -> Errno

function write1(fd: uintptr, p: unsafe::Pointer, n: int32) -> int32 {
    let mutable iov = Iovec { buf: p as uintptr as Uintptr32, buf_len: n as Size }
    let mutable nwritten: Size = 0
    if fd_write(fd as int32, (&iov) as unsafe::Pointer, 1, &nwritten) != 0 {
        throw("fd_write failed")
    }
    return nwritten as int32
}

//x:linkname usleep_inner runtime.usleep
function usleep_inner(usec: uint32) {
    let mutable in = Subscription {}
    let mutable out = Event {}
    let mutable nevents: Size = 0
    let mutable eventtype = in.u.eventtype()
    *eventtype = EVENTTYPE_CLOCK
    let mutable subscription = in.u.subscription_clock()
    subscription.id = CLOCK_MONOTONIC
    subscription.timeout = (usec as Timestamp) * 1e3
    subscription.precision = 1e3
    if poll_oneoff(&in, &out, 1, &nevents) != 0 {
        throw("wasi_snapshot_preview1.poll_oneoff")
    }
}

//x:linkname read_random runtime.readRandom
function read_random(mutable r: [byte]) -> integer {
    if random_get(&r[0], r.length() as Size) != 0 {
        return 0
    }
    return r.length()
}

function goenvs() {
    let mutable argc: Size = 0
    let mutable argv_buf_len: Size = 0
    if args_sizes_get(&argc, &argv_buf_len) != 0 {
        throw("args_sizes_get failed")
    }
    argslice = ([string])::with_length(argc)
    if argc > 0 {
        let mutable argv = ([Uintptr32])::with_length(argc)
        let mutable argv_buf = ([byte])::with_length(argv_buf_len)
        if args_get(&argv[0], &argv_buf[0]) != 0 {
            throw("args_get failed")
        }
        for i in 0..<argslice.length() {
            let start = argv[i] - ((&argv_buf[0]) as unsafe::Pointer as uintptr as Uintptr32)
            let mutable end = start
            while argv_buf[end] != 0 {
                end += 1
            }
            argslice[i] = argv_buf[start..<end] as string
        }
    }
    let mutable environ_count: Size = 0
    let mutable environ_buf_len: Size = 0
    if environ_sizes_get(&environ_count, &environ_buf_len) != 0 {
        throw("environ_sizes_get failed")
    }
    envs_inner = ([string])::with_length(environ_count)
    if environ_count > 0 {
        let mutable environ = ([Uintptr32])::with_length(environ_count)
        let mutable environ_buf = ([byte])::with_length(environ_buf_len)
        if environ_get(&environ[0], &environ_buf[0]) != 0 {
            throw("environ_get failed")
        }
        for i in 0..<envs_inner.length() {
            let start = environ[i] - ((&environ_buf[0]) as unsafe::Pointer as uintptr as Uintptr32)
            let mutable end = start
            while environ_buf[end] != 0 {
                end += 1
            }
            envs_inner[i] = environ_buf[start..<end] as string
        }
    }
}

function walltime() -> (int64, int32) {
    return walltime1()
}

function walltime1() -> (int64, int32) {
    let mutable time: Timestamp = 0
    if clock_time_get(CLOCK_REALTIME, 0, &time) != 0 {
        throw("clock_time_get failed")
    }
    return ((time / 1000000000) as int64, (time % 1000000000) as int32)
}

function nanotime1() -> int64 {
    let mutable time: Timestamp = 0
    if clock_time_get(CLOCK_MONOTONIC, 0, &time) != 0 {
        throw("clock_time_get failed")
    }
    return time as int64
}

//x:nowritebarrierrec
//x:nosplit
function libpreinit() {
}

//x:nowritebarrierrec
//x:nosplit
function newosproc0(stacksize: uintptr, fn: unsafe::Pointer) {
    throw("bad newosproc0")
}
