// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/readfrom_linux_test.go
module os_test

import bytes
import errors
import internal.poll
import internal.testpty
import io
import math.rand
import net
import os as .
import path.filepath
import strconv
import sync
import syscall
import testing
import time
import unsafe as _

//go:linkname test_splice_file os.TestSpliceFile
export function test_splice_file(mutable t: &testing::T) {
    let sizes = [1, 42, 1025, syscall::getpagesize() + 1, 32769]
    t.run("Basic-TCP", function(mutable t: &testing::T) {
        for size in sizes {
            t.run(strconv::itoa(size), function(t: &testing::T) {
                test_splice_file_inner(t, "tcp", size as int64, -1)
            })
        }
    })
    t.run("Basic-Unix", function(mutable t: &testing::T) {
        for size in sizes {
            t.run(strconv::itoa(size), function(t: &testing::T) {
                test_splice_file_inner(t, "unix", size as int64, -1)
            })
        }
    })
    t.run("TCP-To-TTY", function(t: &testing::T) {
        test_splice_to_tty(t, "tcp", 32768)
    })
    t.run("Unix-To-TTY", function(t: &testing::T) {
        test_splice_to_tty(t, "unix", 32768)
    })
    t.run("Limited", function(mutable t: &testing::T) {
        t.run("OneLess-TCP", function(mutable t: &testing::T) {
            for size in sizes {
                t.run(strconv::itoa(size), function(t: &testing::T) {
                    test_splice_file_inner(t, "tcp", size as int64, (size as int64) - 1)
                })
            }
        })
        t.run("OneLess-Unix", function(mutable t: &testing::T) {
            for size in sizes {
                t.run(strconv::itoa(size), function(t: &testing::T) {
                    test_splice_file_inner(t, "unix", size as int64, (size as int64) - 1)
                })
            }
        })
        t.run("Half-TCP", function(mutable t: &testing::T) {
            for size in sizes {
                t.run(strconv::itoa(size), function(t: &testing::T) {
                    test_splice_file_inner(t, "tcp", size as int64, (size as int64) / 2)
                })
            }
        })
        t.run("Half-Unix", function(mutable t: &testing::T) {
            for size in sizes {
                t.run(strconv::itoa(size), function(t: &testing::T) {
                    test_splice_file_inner(t, "unix", size as int64, (size as int64) / 2)
                })
            }
        })
        t.run("More-TCP", function(mutable t: &testing::T) {
            for size in sizes {
                t.run(strconv::itoa(size), function(t: &testing::T) {
                    test_splice_file_inner(t, "tcp", size as int64, (size as int64) + 1)
                })
            }
        })
        t.run("More-Unix", function(mutable t: &testing::T) {
            for size in sizes {
                t.run(strconv::itoa(size), function(t: &testing::T) {
                    test_splice_file_inner(t, "unix", size as int64, (size as int64) + 1)
                })
            }
        })
    })
}

//go:linkname test_splice_file_inner os.testSpliceFile
function test_splice_file_inner(mutable t: &testing::T, proto: string, size: int64, limit: int64) {
    let (mutable dst, src, mutable data, hook, cleanup) = new_splice_file_test(t, proto, size)
    defer cleanup()
    let mutable r: io::Reader = nil
    let mutable lr: &io::LimitedReader = nil
    if limit >= 0 {
        lr = &io::LimitedReader { n: limit, r: src }
        r = lr
        if limit < data.length() as int64 {
            data = data[..<limit]
        }
    } else {
        r = src
    }
    let (n, mutable err) = io::copy(dst, r)
    if err != nil {
        t.fatal(err)
    }
    if n > 0 and not hook.called {
        t.fatal("expected to called poll.Splice")
    }
    if hook.called and hook.dstfd != dst.fd() as integer {
        t.fatalf("wrong destination file descriptor: got %d, want %d", hook.dstfd, dst.fd())
    }
    let (sc, ok) = try_as<syscall::Conn>(src)
    if not ok {
        t.fatalf("server Conn is not a syscall.Conn")
    }
    let mutable rc: syscall::RawConn = nil
    (rc, err) = sc.syscall_conn()
    if err != nil {
        t.fatalf("server Conn SyscallConn error: %v", err)
    }
    {
        err = rc.control(function(fd: uintptr) {
            if hook.called and hook.srcfd != fd as integer {
                t.fatalf("wrong source file descriptor: got %d, want %d", hook.srcfd, fd as integer)
            }
        })
        if err != nil {
            t.fatalf("server Conn Control error: %v", err)
        }
    }
    let mutable dstoff: int64 = 0
    (dstoff, err) = dst.seek(0, io::SEEK_CURRENT)
    if err != nil {
        t.fatal(err)
    }
    if dstoff != data.length() as int64 {
        t.errorf("dstoff = %d, want %d", dstoff, data.length())
    }
    if n != data.length() as int64 {
        t.errorf("short ReadFrom: wrote %d bytes, want %d", n, data.length())
    }
    must_seek_start(t, dst)
    must_contain_data(t, dst, data)
    if lr != nil {
        {
            let want = limit - n
            if lr.n != want {
                t.fatalf("didn't update limit correctly: got %d, want %d", lr.n, want)
            }
        }
    }
}

//go:linkname test_splice_to_tty os.testSpliceToTTY
// Issue #59041.
function test_splice_to_tty(mutable t: &testing::T, proto: string, size: int64) {
    let mutable wg = sync::WaitGroup {}
    defer wg.wait()
    let (mutable pty, tty_name, mutable err) = testpty::open()
    if err != nil {
        t.skipf("skipping test because pty open failed: %v", err)
    }
    defer pty.close()
    let mutable tty_fd: integer = 0
    (tty_fd, err) = syscall::open(tty_name, syscall::O_RDWR, 0)
    if err != nil {
        t.skipf("skipping test because failed to open tty: %v", err)
    }
    defer syscall::close(tty_fd)
    let mutable tty = new_file(tty_fd as uintptr, "tty")
    defer tty.close()
    let (client, server) = create_socket_pair(t, proto)
    let data = bytes::repeat(['a'], size as integer)
    wg.add(1)
    concurrently { function() {
        defer wg.done()
        {
            let mutable i = 0
            while i < data.length() {
                {
                    let (_, err) = client.write(data[i..<i + 1024])
                    if err != nil {
                        if not errors::is(err, net::err_closed) {
                            t.errorf("error writing to socket: %v", err)
                        }
                        return
                    }
                }
                i += 1024
            }
        }
        client.close()
    }() }
    wg.add(1)
    concurrently { function() {
        defer wg.done()
        let buf = ([byte])::with_length(32)
        loop {
            {
                let (_, err) = pty.read(buf)
                if err != nil {
                    if err != io::eof and not errors::is(err, err_closed) {
                        t.logf("error reading from pty: %v", err)
                    }
                    return
                }
            }
        }
    }() }
    defer client.close()
    (_, err) = io::copy(tty, server)
    if err != nil {
        t.fatal(err)
    }
}

//go:linkname copy_file_tests os.copyFileTests
let copy_file_tests: [CopyFileTestFunc] = [new_copy_file_range_test]

//go:linkname copy_file_hooks os.copyFileHooks
let copy_file_hooks: [CopyFileTestHook] = [hook_copy_file_range]

//go:linkname test_copy_files os.testCopyFiles
function test_copy_files(t: &testing::T, size: int64, limit: int64) {
    test_copy_file_range(t, size, limit)
}

//go:linkname test_copy_file_range os.testCopyFileRange
function test_copy_file_range(t: &testing::T, size: int64, limit: int64) {
    let (dst, src, data, hook, name) = new_copy_file_range_test(t, size)
    test_copy_file_inner(t, dst, src, data, hook, limit, name)
}

//go:linkname new_copy_file_range_test os.newCopyFileRangeTest
// new_copy_file_range_test initializes a new test for copy_file_range.
// It hooks package os' call to poll.CopyFileRange and returns the hook,
// so it can be inspected.
function new_copy_file_range_test(mutable t: &testing::T, size: int64) -> (&File, &File, [byte], &CopyFileHook, string) {
    let mutable dst: &File = nil
    let mutable src: &File = nil
    let mutable data: [byte] = nil
    let mutable hook: &CopyFileHook = nil
    let mutable name: string = ""
    t.helper()
    name = "newCopyFileRangeTest"
    (dst, src, data) = new_copy_file_test(t, size)
    (hook, _) = hook_copy_file_range(t)
    return (dst, src, data, hook, name)
}

//go:linkname new_splice_file_test os.newSpliceFileTest
// new_splice_file_test initializes a new test for splice.
// It creates source sockets and destination file, and populates the source sockets
// with random data of the specified size. It also hooks package os' call
// to poll.Splice and returns the hook so it can be inspected.
function new_splice_file_test(mutable t: &testing::T, proto: string, size: int64) -> (&File, net::Conn, [byte], &SpliceFileHook, () -> unit) {
    t.helper()
    let hook = hook_splice_file(t)
    let (client, server) = create_socket_pair(t, proto)
    let (mutable dst, err) = create_temp(t.temp_dir(), "dst-splice-file-test")
    if err != nil {
        t.fatal(err)
    }
    t.cleanup(function() {
        dst.close()
    })
    let rand_seed = time::now().unix()
    t.logf("random data seed: %d\n", rand_seed)
    let mutable prng = rand::new(rand::new_source(rand_seed))
    let data = ([byte])::with_length(size)
    prng.read(data)
    let done = Channel<struct {}>::new()
    concurrently { function() {
        client.write(data)
        client.close()
        done.close()
    }() }
    return (dst, server, data, hook, function() {
        done.receive()
    })
}

//go:linkname hook_copy_file_range os.hookCopyFileRange
function hook_copy_file_range(mutable t: &testing::T) -> (&CopyFileHook, string) {
    let mutable hook: &CopyFileHook = nil
    let mutable name: string = ""
    name = "hookCopyFileRange"
    hook = &CopyFileHook {}
    let orig = *poll_copy_file_range_p
    t.cleanup(function() {
        *poll_copy_file_range_p = orig
    })
    *poll_copy_file_range_p = function(dst: &poll::FD, src: &poll::FD, remain: int64) -> (int64, boolean, Error) {
        hook.called = true
        hook.dstfd = dst.sysfd
        hook.srcfd = src.sysfd
        (hook.written, hook.handled, hook.err) = orig(dst, src, remain)
        return (hook.written, hook.handled, hook.err)
    }
    return (hook, name)
}

//go:linkname hook_splice_file os.hookSpliceFile
function hook_splice_file(mutable t: &testing::T) -> &SpliceFileHook {
    let mutable h = &SpliceFileHook {}
    h.install()
    t.cleanup(h.uninstall)
    return h
}

struct SpliceFileHook {
    called: boolean,
    dstfd: integer,
    srcfd: integer,
    remain: int64,
    written: int64,
    handled: boolean,
    err: Error,
    original: (&poll::FD, &poll::FD, int64) -> (int64, boolean, Error),
}

function (mutable h: &SpliceFileHook).install() {
    h.original = *poll_splice_file
    *poll_splice_file = function(dst: &poll::FD, src: &poll::FD, remain: int64) -> (int64, boolean, Error) {
        h.called = true
        h.dstfd = dst.sysfd
        h.srcfd = src.sysfd
        h.remain = remain
        (h.written, h.handled, h.err) = h.original(dst, src, remain)
        return (h.written, h.handled, h.err)
    }
}

function (h: &SpliceFileHook).uninstall() {
    *poll_splice_file = h.original
}

//go:linkname test_proc_copy os.TestProcCopy
// On some kernels copy_file_range fails on files in /proc.
export function test_proc_copy(mutable t: &testing::T) {
    t.parallel()
    const CMDLINE_FILE = "/proc/self/cmdline"
    let (cmdline, mutable err) = read_file(CMDLINE_FILE)
    if err != nil {
        t.skipf("can't read /proc file: %v", err)
    }
    let mutable in: &os::File = nil
    (in, err) = open(CMDLINE_FILE)
    if err != nil {
        t.fatal(err)
    }
    defer in.close()
    let out_file = filepath::join(t.temp_dir(), "cmdline")
    let mutable out: &os::File = nil
    (out, err) = create(out_file)
    if err != nil {
        t.fatal(err)
    }
    {
        let (_, err) = io::copy(out, in)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let err = out.close()
        if err != nil {
            t.fatal(err)
        }
    }
    let mutable copy: [byte] = nil
    (copy, err) = read_file(out_file)
    if err != nil {
        t.fatal(err)
    }
    if not bytes::equal(cmdline, copy) {
        t.errorf("copy of %q got %q want %q\n", CMDLINE_FILE, copy, cmdline)
    }
}

//go:linkname test_get_poll_fd_and_network os.TestGetPollFDAndNetwork
export function test_get_poll_fd_and_network(mutable t: &testing::T) {
    t.run("tcp4", function(t: &testing::T) {
        test_get_poll_fd_and_network_inner(t, "tcp4")
    })
    t.run("unix", function(t: &testing::T) {
        test_get_poll_fd_and_network_inner(t, "unix")
    })
}

//go:linkname test_get_poll_fd_and_network_inner os.testGetPollFDAndNetwork
function test_get_poll_fd_and_network_inner(mutable t: &testing::T, proto: string) {
    let (_, server) = create_socket_pair(t, proto)
    let (sc, ok) = try_as<syscall::Conn>(server)
    if not ok {
        t.fatalf("server Conn is not a syscall.Conn")
    }
    let (rc, mutable err) = sc.syscall_conn()
    if err != nil {
        t.fatalf("server SyscallConn error: %v", err)
    }
    {
        err = rc.control(function(fd: uintptr) {
            let (pfd, network) = get_poll_fd_and_network(server)
            if pfd == nil {
                t.fatalf("GetPollFDAndNetwork didn't return poll.FD")
            }
            if network as string != proto {
                t.fatalf("GetPollFDAndNetwork returned wrong network, got: %s, want: %s", network, proto)
            }
            if pfd.sysfd != fd as integer {
                t.fatalf("GetPollFDAndNetwork returned wrong poll.FD, got: %d, want: %d", pfd.sysfd, fd as integer)
            }
            if not pfd.is_stream {
                t.fatalf("expected IsStream to be true")
            }
            {
                err = pfd.init(proto, true)
                if err == nil {
                    t.fatalf("Init should have failed with the initialized poll.FD and return EEXIST error")
                }
            }
        })
        if err != nil {
            t.fatalf("server Control error: %v", err)
        }
    }
}
