// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/poll/fd_windows_test.go
module poll_test

import errors
import internal.poll
import internal.syscall.windows
import io
import os
import path.filepath
import syscall
import testing
import unsafe

function init() {
    poll::init_wsa()
}

//go:linkname test_wsa_socket_conflict internal/poll.TestWSASocketConflict
export function test_wsa_socket_conflict(mutable t: &testing::T) {
    t.parallel()
    let (s, mutable err) = windows::wsa_socket(syscall::AF_INET, syscall::SOCK_STREAM, syscall::IPPROTO_TCP, nil, 0, windows::WSA_FLAG_OVERLAPPED)
    if err != nil {
        t.fatal(err)
    }
    let mutable fd = poll::FD { sysfd: s, is_stream: true, zero_read_is_eof: true }
    {
        err = fd.init("tcp", true)
        if err != nil {
            syscall::close_handle(s)
            t.fatal(err)
        }
    }
    defer fd.close()
    const SIO_TCP_INFO = syscall::IOC_INOUT | syscall::IOC_VENDOR | 39
    let mutable inbuf = 0 as uint32
    let mutable outbuf = TCP_INFO_v0 {}
    let mutable cbbr = 0 as uint32
    let mutable ov = syscall::Overlapped {}
    (ov.h_event, _) = windows::create_event(nil, 0, 0, nil)
    if ov.h_event == 0 {
        t.fatalf("could not create the event!")
    }
    defer syscall::close_handle(ov.h_event)
    {
        err = fd.wsa_ioctl(SIO_TCP_INFO, (&inbuf) as unsafe::Pointer as &byte, unsafe::sizeof(inbuf) as uint32, (&outbuf) as unsafe::Pointer as &byte, unsafe::sizeof(outbuf) as uint32, &cbbr, &ov, 0)
        if err != nil and not errors::is(err, syscall::ERROR_IO_PENDING) {
            t.fatalf("could not perform the WSAIoctl: %v", err)
        }
    }
    if err != nil and errors::is(err, syscall::ERROR_IO_PENDING) {
        {
            let (res, err) = syscall::wait_for_single_object(ov.h_event, syscall::INFINITE)
            if res != 0 {
                t.fatalf("waiting for the completion of the overlapped IO failed: %v", err)
            }
        }
    }
}

struct TCP_INFO_v0 {
    export state: uint32,
    export mss: uint32,
    export connection_time_ms: uint64,
    export timestamps_enabled: boolean,
    export rtt_us: uint32,
    export min_rtt_us: uint32,
    export bytes_in_flight: uint32,
    export cwnd: uint32,
    export snd_wnd: uint32,
    export rcv_wnd: uint32,
    export rcv_buf: uint32,
    export bytes_out: uint64,
    export bytes_in: uint64,
    export bytes_reordered: uint32,
    export bytes_retrans: uint32,
    export fast_retrans: uint32,
    export dup_acks_in: uint32,
    export timeout_episodes: uint32,
    export syn_retrans: uint8,
}

//go:linkname new_fd internal/poll.newFD
function new_fd(t: testing::TB, h: syscall::Handle, kind: string, overlapped: boolean) -> &poll::FD {
    let mutable fd = poll::FD { sysfd: h, is_stream: true, zero_read_is_eof: true }
    let err = fd.init(kind, overlapped)
    if overlapped and err != nil {
        fd.close()
        t.fatal(err)
    }
    t.cleanup(function() {
        fd.close()
    })
    return &fd
}

//go:linkname new_file internal/poll.newFile
function new_file(t: testing::TB, name: string, overlapped: boolean) -> &poll::FD {
    let (namep, mutable err) = syscall::utf16_ptr_from_string(name)
    if err != nil {
        t.fatal(err)
    }
    let mutable flags = syscall::FILE_ATTRIBUTE_NORMAL
    if overlapped {
        flags |= syscall::FILE_FLAG_OVERLAPPED
    }
    let mutable h: syscall::Handle = 0
    (h, err) = syscall::create_file(namep, syscall::GENERIC_READ | syscall::GENERIC_WRITE, syscall::FILE_SHARE_WRITE | syscall::FILE_SHARE_READ, nil, syscall::OPEN_ALWAYS, flags as uint32, 0)
    if err != nil {
        t.fatal(err)
    }
    let mutable typ: uint32 = 0
    (typ, err) = syscall::get_file_type(h)
    if err != nil {
        syscall::close_handle(h)
        t.fatal(err)
    }
    let mutable kind = "file"
    if typ == syscall::FILE_TYPE_PIPE {
        kind = "pipe"
    }
    return new_fd(t, h, kind, overlapped)
}

//go:linkname test_file_skips_completion_port_on_success internal/poll.TestFileSkipsCompletionPortOnSuccess
export function test_file_skips_completion_port_on_success(mutable t: &testing::T) {
    t.parallel()
    let fd = new_file(t, filepath::join(t.temp_dir(), "foo"), true)
    if not poll::skips_completion_port_on_success(fd) {
        t.fatal("expected file handles to skip completion port on success")
    }
}

//go:linkname test_socket_skips_completion_port_on_success internal/poll.TestSocketSkipsCompletionPortOnSuccess
export function test_socket_skips_completion_port_on_success(mutable t: &testing::T) {
    t.parallel()
    let (s, err) = windows::wsa_socket(syscall::AF_INET, syscall::SOCK_STREAM, syscall::IPPROTO_TCP, nil, 0, windows::WSA_FLAG_OVERLAPPED)
    if err != nil {
        t.fatal(err)
    }
    let fd = new_fd(t, s, "tcp", true)
    if not poll::skips_completion_port_on_success(fd) {
        t.fatal("expected socket handles to skip completion port on success")
    }
}

//go:linkname benchmark_read_overlapped internal/poll.BenchmarkReadOverlapped
export function benchmark_read_overlapped(b: &testing::B) {
    benchmark_read(b, true)
}

//go:linkname benchmark_read_sync internal/poll.BenchmarkReadSync
export function benchmark_read_sync(b: &testing::B) {
    benchmark_read(b, false)
}

//go:linkname benchmark_read internal/poll.benchmarkRead
function benchmark_read(mutable b: &testing::B, overlapped: boolean) {
    let name = filepath::join(b.temp_dir(), "foo")
    const CONTENT = "hello world"
    let err = os::write_file(name, CONTENT as [byte], 0o644)
    if err != nil {
        b.fatal(err)
    }
    let mutable file = new_file(b, name, overlapped)
    let buf: [byte; CONTENT.length()] = ([byte; 11])::zero()
    while b.loop() {
        let (_, err) = io::read_full(file, buf[..])
        if err != nil {
            b.fatal(err)
        }
        {
            let (_, err) = file.seek(0, io::SEEK_START)
            if err != nil {
                b.fatal(err)
            }
        }
    }
}
