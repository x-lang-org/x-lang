// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || (linux && !android) || netbsd || openbsd

// Translated from go1.27.5 src/os/fifo_test.go
module os_test

import errors
import internal.syscall.unix
import internal.testenv
import io
import io.fs
import os
import path.filepath
import strconv
import sync
import syscall
import testing
import time
import unsafe as _

//go:linkname test_fifo_eof os.TestFifoEOF
export function test_fifo_eof(mutable t: &testing::T) {
    t.parallel()
    let dir = t.temp_dir()
    let fifo_name = filepath::join(dir, "fifo")
    {
        let err = syscall::mkfifo(fifo_name, 0o600)
        if err != nil {
            t.fatal(err)
        }
    }
    let rc = Channel<&os::File>::new(1)
    concurrently { function() {
        let (r, err) = os::open(fifo_name)
        if err != nil {
            t.error(err)
        }
        rc.send(r)
    }() }
    let (mutable w, err) = os::open_file(fifo_name, os::O_WRONLY, 0)
    if err != nil {
        t.error(err)
    }
    let mutable r = rc.receive()
    if t.failed() {
        if r != nil {
            r.close()
        }
        if w != nil {
            w.close()
        }
        return
    }
    test_pipe_eof_inner(t, r, w)
}

//go:linkname test_non_pollable os.TestNonPollable
// Issue #59545.
export function test_non_pollable(mutable t: &testing::T) {
    if testing::short() {
        t.skip("skipping test with tight loops in short mode")
    }
    // We need to open a non-pollable file.
    // This is almost certainly Linux-specific,
    // but if other systems have non-pollable files,
    // we can add them here.
    const NON_POLLABLE = "/dev/net/tun"
    let (mutable f, err) = os::open_file(NON_POLLABLE, os::O_RDWR, 0)
    if err != nil {
        if errors::is(err, fs::err_not_exist) or errors::is(err, fs::err_permission) or testenv::syscall_is_not_supported(err) {
            t.skipf("can't open %q: %v", NON_POLLABLE, err)
        }
        t.fatal(err)
    }
    f.close()
    // On a Linux laptop, before the problem was fixed,
    // this test failed about 50% of the time with this
    // number of iterations.
    // It takes about 1/2 second when it passes.
    const ATTEMPTS = 20000
    let start = Channel<boolean>::new()
    let mutable wg = sync::WaitGroup {}
    wg.add(1)
    defer wg.wait()
    concurrently { function() {
        defer wg.done()
        start.close()
        {
            let mutable i = 0
            while i < ATTEMPTS {
                let (mutable f, err) = os::open_file(NON_POLLABLE, os::O_RDWR, 0)
                if err != nil {
                    t.error(err)
                    return
                }
                {
                    let err = f.close()
                    if err != nil {
                        t.error(err)
                        return
                    }
                }
                i += 1
            }
        }
    }() }
    let dir = t.temp_dir()
    start.receive()
    {
        let mutable i = 0
        while i < ATTEMPTS {
            let name = filepath::join(dir, strconv::itoa(i))
            {
                let err = syscall::mkfifo(name, 0o600)
                if err != nil {
                    t.fatal(err)
                }
            }
            let (mutable rd, mutable err) = os::open_file(name, os::O_RDONLY | syscall::O_NONBLOCK, 0o600)
            if err != nil {
                t.fatal(err)
            }
            let mutable wr: &os::File = nil
            (wr, err) = os::open_file(name, os::O_WRONLY | syscall::O_NONBLOCK, 0o600)
            if err != nil {
                t.fatal(err)
            }
            const MSG = "message"
            {
                let (_, err) = wr.write(MSG as [byte])
                if err != nil {
                    if errors::is(err, syscall::EAGAIN) or errors::is(err, syscall::ENOBUFS) {
                        t.logf("ignoring write error %v", err)
                        rd.close()
                        wr.close()
                        i += 1
                        continue
                    }
                    t.fatalf("write to fifo %d failed: %v", i, err)
                }
            }
            {
                let (_, err) = rd.read(([byte])::with_length(MSG.length()))
                if err != nil {
                    if errors::is(err, syscall::EAGAIN) or errors::is(err, syscall::ENOBUFS) {
                        t.logf("ignoring read error %v", err)
                        rd.close()
                        wr.close()
                        i += 1
                        continue
                    }
                    t.fatalf("read from fifo %d failed; %v", i, err)
                }
            }
            {
                let err = rd.close()
                if err != nil {
                    t.fatal(err)
                }
            }
            {
                let err = wr.close()
                if err != nil {
                    t.fatal(err)
                }
            }
            i += 1
        }
    }
}

//go:linkname test_open_file_non_blocking os.TestOpenFileNonBlocking
// Issue 60211.
export function test_open_file_non_blocking(mutable t: &testing::T) {
    let exe = testenv::executable(t)
    let (mutable f, mutable err) = os::open_file(exe, os::O_RDONLY | syscall::O_NONBLOCK, 0o666)
    if err != nil {
        t.fatal(err)
    }
    defer f.close()
    let mutable nonblock: boolean = false
    (nonblock, err) = unix::is_nonblock(f.fd() as integer)
    if err != nil {
        t.fatal(err)
    }
    if not nonblock {
        t.errorf("file opened with O_NONBLOCK but in blocking mode")
    }
}

//go:linkname test_new_file_non_blocking os.TestNewFileNonBlocking
export function test_new_file_non_blocking(mutable t: &testing::T) {
    let p: [integer; 2] = ([integer; 2])::zero()
    {
        let err = syscall::pipe(p[..])
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let err = syscall::set_nonblock(p[0], true)
        if err != nil {
            t.fatal(err)
        }
    }
    let mutable f = os::new_file(p[0] as uintptr, "pipe")
    let (mutable nonblock, mutable err) = unix::is_nonblock(p[0])
    if err != nil {
        t.fatal(err)
    }
    defer f.close()
    if not nonblock {
        t.error("pipe blocking after NewFile")
    }
    let fd = f.fd()
    if fd != p[0] as uintptr {
        t.errorf("Fd returned %d, want %d", fd, p[0])
    }
    (nonblock, err) = unix::is_nonblock(p[0])
    if err != nil {
        t.fatal(err)
    }
    if not nonblock {
        t.error("pipe blocking after Fd")
    }
}

//go:linkname test_fifo_non_blocking_eof os.TestFIFONonBlockingEOF
export function test_fifo_non_blocking_eof(mutable t: &testing::T) {
    let fifo_name = filepath::join(t.temp_dir(), "issue-66239-fifo")
    {
        let err = syscall::mkfifo(fifo_name, 0o600)
        if err != nil {
            t.fatalf("Error creating fifo: %v", err)
        }
    }
    let (mutable r, mutable err) = os::open_file(fifo_name, os::O_RDONLY | syscall::O_NONBLOCK, os::MODE_NAMED_PIPE)
    if err != nil {
        t.fatalf("Error opening fifo for read: %v", err)
    }
    defer r.close()
    let mutable w: &os::File = nil
    (w, err) = os::open_file(fifo_name, os::O_WRONLY, os::MODE_NAMED_PIPE)
    if err != nil {
        t.fatalf("Error opening fifo for write: %v", err)
    }
    defer w.close()
    let data = "Hello Gophers!"
    {
        let (_, err) = w.write_string(data)
        if err != nil {
            t.fatalf("Error writing to fifo: %v", err)
        }
    }
    time::after_func(200 * time::MILLISECOND, function() {
        {
            let err = w.close()
            if err != nil {
                t.errorf("Error closing writer: %v", err)
            }
        }
    })
    let buf = ([byte])::with_length(data.length())
    let mutable n: integer = 0
    (n, err) = io::read_at_least(r, buf, data.length())
    if n != data.length() or buf as string != data or err != nil {
        t.errorf("ReadAtLeast: %v; got %q, want %q", err, buf, data)
        return
    }
    loop {
        (_, err) = r.read(buf)
        if errors::is(err, io::eof) {
            break
        }
        if err != nil and not errors::is(err, syscall::EAGAIN) {
            t.errorf("Error reading bytes from fifo: %v", err)
            return
        }
    }
}
