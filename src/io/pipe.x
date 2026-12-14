// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Pipe adapter to connect code expecting an io.Reader
// with code expecting an io.Writer.

// Translated from go1.27.5 src/io/pipe.go
module io

import errors
import sync

// OnceError is an object that will only store an error once.
struct OnceError {
    export mutex: sync::Mutex,
    err: Error,
}

export function (self_recv: &OnceError).lock() {
    self_recv.mutex.lock()
}

export function (self_recv: &OnceError).try_lock() -> boolean {
    return self_recv.mutex.try_lock()
}

export function (self_recv: &OnceError).unlock() {
    self_recv.mutex.unlock()
}

export function (mutable a: &OnceError).store(err: Error) {
    a.mutex.lock()
    defer a.mutex.unlock()
    if a.err != nil {
        return
    }
    a.err = err
}

export function (mutable a: &OnceError).load() -> Error {
    a.mutex.lock()
    defer a.mutex.unlock()
    return a.err
}

// err_closed_pipe is the error used for read or write operations on a closed pipe.
export let err_closed_pipe = errors::new("io: read/write on closed pipe")

// A pipe is the shared pipe structure underlying PipeReader and PipeWriter.
struct Pipe {
    wr_mu: sync::Mutex,
    wr_ch: Channel<[byte]>,
    rd_ch: Channel<integer>,
    once: sync::Once,
    done: Channel<struct {}>,
    rerr: OnceError,
    werr: OnceError,
}

function (mutable p: &Pipe).read(b: [byte]) -> (integer, Error) {
    wait race {
        p.done.receive() => {
            return (0, p.read_close_error())
        }
        _ => {
        }
    }
    wait race {
        let bw = p.wr_ch.receive() => {
            let nr = b.copy_from(bw)
            p.rd_ch.send(nr)
            return (nr, nil)
        }
        p.done.receive() => {
            return (0, p.read_close_error())
        }
    }
}

function (mutable p: &Pipe).close_read(mutable err: Error) -> Error {
    if err == nil {
        err = err_closed_pipe
    }
    p.rerr.store(err)
    p.once.do(function() {
        p.done.close()
    })
    return nil
}

function (mutable p: &Pipe).write(mutable b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    wait race {
        p.done.receive() => {
            return (0, p.write_close_error())
        }
        _ => {
            p.wr_mu.lock()
            defer p.wr_mu.unlock()
        }
    }
    {
        let mutable once = true
        while once or b.length() > 0 {
            wait race {
                p.wr_ch.send(b) => {
                    let nw = p.rd_ch.receive()
                    b = b[nw..]
                    n += nw
                }
                p.done.receive() => {
                    return (n, p.write_close_error())
                }
            }
            once = false
        }
    }
    return (n, nil)
}

function (mutable p: &Pipe).close_write(mutable err: Error) -> Error {
    if err == nil {
        err = eof
    }
    p.werr.store(err)
    p.once.do(function() {
        p.done.close()
    })
    return nil
}

// Pipe.read_close_error is considered internal to the pipe type.
function (mutable p: &Pipe).read_close_error() -> Error {
    let rerr = p.rerr.load()
    {
        let werr = p.werr.load()
        if rerr == nil and werr != nil {
            return werr
        }
    }
    return err_closed_pipe
}

// Pipe.write_close_error is considered internal to the pipe type.
function (mutable p: &Pipe).write_close_error() -> Error {
    let werr = p.werr.load()
    {
        let rerr = p.rerr.load()
        if werr == nil and rerr != nil {
            return rerr
        }
    }
    return err_closed_pipe
}

// A PipeReader is the read half of a pipe.
export struct PipeReader {
    pipe: Pipe,
}

function (self_recv: &PipeReader).close_read(err: Error) -> Error {
    return self_recv.pipe.close_read(err)
}

function (self_recv: &PipeReader).close_write(err: Error) -> Error {
    return self_recv.pipe.close_write(err)
}

function (self_recv: &PipeReader).read_close_error() -> Error {
    return self_recv.pipe.read_close_error()
}

function (self_recv: &PipeReader).write(b: [byte]) -> (integer, Error) {
    return self_recv.pipe.write(b)
}

function (self_recv: &PipeReader).write_close_error() -> Error {
    return self_recv.pipe.write_close_error()
}

// PipeReader.read implements the standard Read interface:
// it reads data from the pipe, blocking until a writer
// arrives or the write end is closed.
// If the write end is closed with an error, that error is
// returned as err; otherwise err is EOF.
export function (mutable r: &PipeReader).read(data: [byte]) -> (integer, Error) {
    return r.pipe.read(data)
}

// PipeReader.close closes the reader; subsequent writes to the
// write half of the pipe will return the error `err_closed_pipe`.
export function (mutable r: &PipeReader).close() -> Error {
    return r.close_with_error(nil)
}

// PipeReader.close_with_error closes the reader; subsequent writes
// to the write half of the pipe will return the error err.
// CloseWithError never overwrites the previous error if it exists
// and always returns nil.
export function (mutable r: &PipeReader).close_with_error(err: Error) -> Error {
    return r.pipe.close_read(err)
}

// A PipeWriter is the write half of a pipe.
export struct PipeWriter {
    r: PipeReader,
}

// PipeWriter.write implements the standard Write interface:
// it writes data to the pipe, blocking until one or more readers
// have consumed all the data or the read end is closed.
// If the read end is closed with an error, that err is
// returned as err; otherwise err is `err_closed_pipe`.
export function (mutable w: &PipeWriter).write(data: [byte]) -> (integer, Error) {
    return w.r.pipe.write(data)
}

// PipeWriter.close closes the writer; subsequent reads from the
// read half of the pipe will return no bytes and EOF.
export function (mutable w: &PipeWriter).close() -> Error {
    return w.close_with_error(nil)
}

// PipeWriter.close_with_error closes the writer; subsequent reads from the
// read half of the pipe will return no bytes and the error err,
// or EOF if err is nil.
// CloseWithError never overwrites the previous error if it exists
// and always returns nil.
export function (mutable w: &PipeWriter).close_with_error(err: Error) -> Error {
    return w.r.pipe.close_write(err)
}

// pipe creates a synchronous in-memory pipe.
// It can be used to connect code expecting an [io.Reader]
// with code expecting an [io.Writer].
// Reads and Writes on the pipe are matched one to one
// except when multiple Reads are needed to consume a single Write.
// That is, each Write to the `PipeWriter` blocks until it has satisfied
// one or more Reads from the `PipeReader` that fully consume
// the written data.
// The data is copied directly from the Write to the corresponding
// Read (or Reads); there is no internal buffering.
// It is safe to call Read and Write in parallel with each other or with Close.
// Parallel calls to Read and parallel calls to Write are also safe:
// the individual calls will be gated sequentially.
export function pipe() -> (&PipeReader, &PipeWriter) {
    let mutable pw = &PipeWriter { r: PipeReader { pipe: Pipe { wr_ch: Channel<[byte]>::new(), rd_ch: Channel<integer>::new(), done: Channel<struct {}>::new() } } }
    return (&pw.r, pw)
}
