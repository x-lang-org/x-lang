// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/internal/poll/splice_linux.x
module poll

import internal.syscall.unix
import runtime
import sync
import syscall
import unsafe as _

// SPLICE_NONBLOCK doesn't make the splice itself necessarily nonblocking
// (because the actual file descriptors that are spliced from/to may block
// unless they have the O_NONBLOCK flag set), but it makes the splice pipe
// operations nonblocking.
const SPLICE_NONBLOCK = 0x2

// MAX_SPLICE_SIZE is the maximum amount of data Splice asks
// the kernel to move in a single call to splice(2).
// We use 1MB as Splice writes data through a pipe, and 1MB is the default maximum pipe buffer size,
// which is determined by /proc/sys/fs/pipe-max-size.
const MAX_SPLICE_SIZE = 1 << 20

//x:linkname splice internal/poll.Splice
// splice transfers at most remain bytes of data from src to dst, using the
// splice system call to minimize copies of data from and to userspace.
// Splice gets a pipe buffer from the pool or creates a new one if needed, to serve as a buffer for the data transfer.
// src and dst must both be stream-oriented sockets.
export function splice(dst: &FD, src: &FD, mutable remain: int64) -> (int64, boolean, Error) {
    let mutable written: int64 = 0
    let mutable handled: boolean = false
    let mutable err: Error = nil
    let (mutable p, _re_0_1) = get_pipe_inner()
    err = _re_0_1
    if err != nil {
        return (0, false, err)
    }
    defer put_pipe_inner(p)
    let mutable in_pipe: integer = 0
    let mutable n: integer = 0
    while err == nil and remain > 0 {
        let mutable max = MAX_SPLICE_SIZE
        if max as int64 > remain {
            max = remain as integer
        }
        (in_pipe, err) = splice_drain(p.splice_pipe_fields.wfd, src, max)
        handled = handled or err != syscall::EINVAL
        if err != nil or in_pipe == 0 {
            break
        }
        p.splice_pipe_fields.data += in_pipe
        (n, err) = splice_pump(dst, p.splice_pipe_fields.rfd, in_pipe)
        if n > 0 {
            written += n as int64
            remain -= n as int64
            p.splice_pipe_fields.data -= n
        }
    }
    if err != nil {
        return (written, handled, err)
    }
    return (written, true, nil)
}

//x:linkname splice_drain internal/poll.spliceDrain
// splice_drain moves data from a socket to a pipe.
// Invariant: when entering spliceDrain, the pipe is empty. It is either in its
// initial state, or splicePump has emptied it previously.
// Given this, spliceDrain can reasonably assume that the pipe is ready for
// writing, so if splice returns EAGAIN, it must be because the socket is not
// ready for reading.
// If spliceDrain returns (0, nil), src is at EOF.
function splice_drain(pipefd: integer, mutable sock: &FD, max: integer) -> (integer, Error) {
    {
        let err = sock.read_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer sock.read_unlock()
    {
        let err = sock.pd.prepare_read(sock.is_file)
        if err != nil {
            return (0, err)
        }
    }
    loop {
        let (n, err) = splice_inner(pipefd, sock.sysfd, max, SPLICE_NONBLOCK)
        if err == syscall::EINTR {
            continue
        }
        if err != syscall::EAGAIN {
            return (n, err)
        }
        if sock.pd.pollable() {
            {
                let err = sock.pd.wait_read(sock.is_file)
                if err != nil {
                    return (n, err)
                }
            }
        }
    }
}

//x:linkname splice_pump internal/poll.splicePump
// splice_pump moves all the buffered data from a pipe to a socket.
// Invariant: when entering splicePump, there are exactly inPipe
// bytes of data in the pipe, from a previous call to spliceDrain.
// By analogy to the condition from spliceDrain, splicePump
// only needs to poll the socket for readiness, if splice returns
// EAGAIN.
// If splicePump cannot move all the data in a single call to
// splice(2), it loops over the buffered data until it has written
// all of it to the socket. This behavior is similar to the Write
// step of an io.Copy in userspace.
function splice_pump(mutable sock: &FD, pipefd: integer, mutable in_pipe: integer) -> (integer, Error) {
    {
        let err = sock.write_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer sock.write_unlock()
    {
        let err = sock.pd.prepare_write(sock.is_file)
        if err != nil {
            return (0, err)
        }
    }
    let mutable written = 0
    while in_pipe > 0 {
        let (n, err) = splice_inner(sock.sysfd, pipefd, in_pipe, SPLICE_NONBLOCK)
        if err == syscall::EINTR {
            continue
        }
        if n > 0 {
            in_pipe -= n
            written += n
            continue
        }
        if err != syscall::EAGAIN {
            return (written, err)
        }
        if sock.pd.pollable() {
            {
                let err = sock.pd.wait_write(sock.is_file)
                if err != nil {
                    return (written, err)
                }
            }
        }
    }
    return (written, nil)
}

//x:linkname splice_inner internal/poll.splice
// splice_inner wraps the splice system call. Since the current implementation
// only uses splice on sockets and pipes, the offset arguments are unused.
// splice returns int instead of int64, because callers never ask it to
// move more data in a single call than can fit in an int32.
function splice_inner(out: integer, in: integer, max: integer, flags: integer) -> (integer, Error) {
    let (n, err) = syscall::splice(in, nil, out, nil, max, flags)
    return (n as integer, err)
}

struct SplicePipeFields {
    rfd: integer,
    wfd: integer,
    data: integer,
}

struct SplicePipe_inner {
    splice_pipe_fields: SplicePipeFields,
    cleanup: runtime::Cleanup,
}

//x:linkname splice_pipe_pool internal/poll.splicePipePool
// splice_pipe_pool caches pipes to avoid high-frequency construction and destruction of pipe buffers.
// The garbage collector will free all pipes in the sync.Pool periodically, thus we need to set up
// a finalizer for each pipe to close its file descriptors before the actual GC.
let mutable splice_pipe_pool = sync::Pool { new: new_pool_pipe }

//x:linkname new_pool_pipe internal/poll.newPoolPipe
function new_pool_pipe() -> any {
    let mutable p = new_pipe_inner()
    if p == nil {
        return nil
    }
    p.cleanup = runtime::add_cleanup(p, function(spf: SplicePipeFields) {
        destroy_pipe_inner(&SplicePipe_inner { splice_pipe_fields: spf })
    }, p.splice_pipe_fields)
    return p
}

//x:linkname get_pipe_inner internal/poll.getPipe
// get_pipe_inner tries to acquire a pipe buffer from the pool or create a new one with newPipe() if it gets nil from the cache.
function get_pipe_inner() -> (&SplicePipe_inner, Error) {
    let v = splice_pipe_pool.get()
    if v == nil {
        return (nil, syscall::EINVAL)
    }
    return (assert_as<&SplicePipe_inner>(v), nil)
}

//x:linkname put_pipe_inner internal/poll.putPipe
function put_pipe_inner(p: &SplicePipe_inner) {
    if p.splice_pipe_fields.data != 0 {
        p.cleanup.stop()
        destroy_pipe_inner(p)
        return
    }
    splice_pipe_pool.put(p)
}

//x:linkname new_pipe_inner internal/poll.newPipe
// new_pipe_inner sets up a pipe for a splice operation.
function new_pipe_inner() -> &SplicePipe_inner {
    let fds: [integer; 2] = ([integer; 2])::zero()
    {
        let err = syscall::pipe2(fds[..], syscall::O_CLOEXEC | syscall::O_NONBLOCK)
        if err != nil {
            return nil
        }
    }
    unix::fcntl(fds[0], syscall::F_SETPIPE_SZ, MAX_SPLICE_SIZE)
    return &SplicePipe_inner { splice_pipe_fields: SplicePipeFields { rfd: fds[0], wfd: fds[1] } }
}

//x:linkname destroy_pipe_inner internal/poll.destroyPipe
// destroy_pipe_inner destroys a pipe.
function destroy_pipe_inner(p: &SplicePipe_inner) {
    close_func(p.splice_pipe_fields.rfd)
    close_func(p.splice_pipe_fields.wfd)
}
