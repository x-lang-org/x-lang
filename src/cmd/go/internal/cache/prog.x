// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/cache/prog.go
module cache

import bufio
import cmd.go.internal.base
import cmd.go.internal.cacheprog
import cmd.internal.quoted
import context
import crypto.sha256
import encoding.base64
import encoding.json
import errors
import fmt
import io
import log
import os
import os.exec
import sync
import sync.atomic
import time

// ProgCache implements Cache via JSON messages over stdin/stdout to a child
// helper process which can then implement whatever caching policy/mechanism it
// wants.
// See https://github.com/golang/go/issues/59719
export struct ProgCache {
    cmd: &exec::Cmd,
    stdout: io::ReadCloser,
    stdin: io::WriteCloser,
    bw: &bufio::Writer,
    jenc: &json::Encoder,
    can: {cacheprog::Cmd: boolean},
    fuzz_dir_cache: Cache,
    closing: atomic::Bool,
    ctx: context::Context,
    ctx_cancel: context::CancelFunc,
    read_loop_done: Channel<struct {}>,
    mu: sync::Mutex,
    next_id: int64,
    in_flight: {int64: Channel<&cacheprog::Response>},
    output_file_field: {OutputID: string},
    write_mu: sync::Mutex,
}

// start_cache_prog starts the prog binary (with optional space-separated flags)
// and returns a Cache implementation that talks to it.
// It blocks a few seconds to wait for the child process to successfully start
// and advertise its capabilities.
function start_cache_prog(prog_and_args: string, fuzz_dir_cache: Cache) -> Cache {
    if fuzz_dir_cache == nil {
        panic("missing fuzzDirCache")
    }
    let (mutable args, mutable err) = quoted::split(prog_and_args)
    if err != nil {
        base::fatalf("GOCACHEPROG args: %v", err)
    }
    let mutable prog: string = ""
    if args.length() > 0 {
        prog = args[0]
        args = args[1..]
    }
    let (ctx, ctx_cancel) = context::with_cancel(context::background())
    let mutable cmd = exec::command_context(ctx, prog, args...)
    let mutable out: io::ReadCloser = nil
    (out, err) = cmd.stdout_pipe()
    if err != nil {
        base::fatalf("StdoutPipe to GOCACHEPROG: %v", err)
    }
    let mutable in: io::WriteCloser = nil
    (in, err) = cmd.stdin_pipe()
    if err != nil {
        base::fatalf("StdinPipe to GOCACHEPROG: %v", err)
    }
    cmd.stderr = os::stderr
    cmd.cancel = in.close
    {
        let err = cmd.start()
        if err != nil {
            base::fatalf("error starting GOCACHEPROG program %q: %v", prog, err)
        }
    }
    let mutable pc = &ProgCache {
        ctx: ctx,
        ctx_cancel: ctx_cancel,
        fuzz_dir_cache: fuzz_dir_cache,
        cmd: cmd,
        stdout: out,
        stdin: in,
        bw: bufio::new_writer(in),
        in_flight: ({int64: Channel<&cacheprog::Response>})::new(),
        output_file_field: ({OutputID: string})::new(),
        read_loop_done: Channel<struct {}>::new(),
    }
    let cap_resc = Channel<&cacheprog::Response>::new(1)
    pc.in_flight[0] = cap_resc
    pc.jenc = json::new_encoder(pc.bw)
    concurrently { pc.read_loop(pc.read_loop_done) }
    let mutable timer = time::new_ticker(5 * time::SECOND)
    defer timer.stop()
    loop {
        wait race {
            timer.c.receive() => {
                log::printf("# still waiting for GOCACHEPROG %v ...", prog)
            }
            let cap_res = cap_resc.receive() => {
                let mutable can = ({cacheprog::Cmd: boolean})::new()
                for cmd in cap_res.known_commands {
                    can[cmd] = true
                }
                if can.length() == 0 {
                    base::fatalf("GOCACHEPROG %v declared no supported commands", prog)
                }
                pc.can = can
                return pc
            }
        }
    }
}

function (mutable c: &ProgCache).read_loop(read_loop_done: Channel<struct {}>) {
    defer read_loop_done.close()
    let mutable jd = json::new_decoder(c.stdout)
    loop {
        let res = &cacheprog::Response {}
        {
            let err = jd.decode(res)
            if err != nil {
                if c.closing.load() {
                    c.mu.lock()
                    for ch in c.in_flight.values() {
                        ch.close()
                    }
                    c.in_flight = nil
                    c.mu.unlock()
                    return
                }
                if err == io::eof {
                    c.mu.lock()
                    let in_flight = c.in_flight.length()
                    c.mu.unlock()
                    base::fatalf("GOCACHEPROG exited pre-Close with %v pending requests", in_flight)
                }
                base::fatalf("error reading JSON from GOCACHEPROG: %v", err)
            }
        }
        c.mu.lock()
        let (ch, ok) = c.in_flight[res.id]
        c.in_flight.remove(res.id)
        c.mu.unlock()
        if ok {
            ch.send(res)
        } else {
            base::fatalf("GOCACHEPROG sent response for unknown request ID %v", res.id)
        }
    }
}

let err_cacheprog_closed = errors::new("GOCACHEPROG program closed unexpectedly")

function (mutable c: &ProgCache).send(ctx: context::Context, req: &cacheprog::Request) -> (&cacheprog::Response, Error) {
    let resc = Channel<&cacheprog::Response>::new(1)
    {
        let err = c.write_to_child(req, resc)
        if err != nil {
            return (nil, err)
        }
    }
    wait race {
        let res = resc.receive() => {
            if res == nil {
                return (nil, err_cacheprog_closed)
            }
            if res.err != "" {
                return (nil, errors::new(res.err))
            }
            return (res, nil)
        }
        ctx.done().receive() => {
            return (nil, ctx.err())
        }
    }
}

function (mutable c: &ProgCache).write_to_child(mutable req: &cacheprog::Request, resc: Channel<&cacheprog::Response>) -> Error {
    let err: Error = nil
    c.mu.lock()
    if c.in_flight == nil {
        c.mu.unlock()
        return err_cacheprog_closed
    }
    c.next_id += 1
    req.id = c.next_id
    c.in_flight[req.id] = resc
    c.mu.unlock()
    defer function() {
        if err != nil {
            c.mu.lock()
            if c.in_flight != nil {
                c.in_flight.remove(req.id)
            }
            c.mu.unlock()
        }
    }()
    c.write_mu.lock()
    defer c.write_mu.unlock()
    {
        let err = c.jenc.encode(req)
        if err != nil {
            return err
        }
    }
    {
        let err = c.bw.write_byte('\n')
        if err != nil {
            return err
        }
    }
    if req.body != nil and req.body_size > 0 {
        {
            let err = c.bw.write_byte('"')
            if err != nil {
                return err
            }
        }
        let e = base64::new_encoder(base64::std_encoding, c.bw)
        let (wrote, err) = io::copy(e, req.body)
        if err != nil {
            return err
        }
        {
            let err = e.close()
            if err != nil {
                return err
            }
        }
        if wrote != req.body_size {
            return fmt::errorf("short write writing body to GOCACHEPROG for action %x, output %x: wrote %v; expected %v", req.action_id, req.output_id, wrote, req.body_size)
        }
        {
            let (_, err) = c.bw.write_string("\"\n")
            if err != nil {
                return err
            }
        }
    }
    {
        let err = c.bw.flush()
        if err != nil {
            return err
        }
    }
    return nil
}

export function (mutable c: &ProgCache).get(a: ActionID) -> (Entry, Error) {
    if not c.can[cacheprog::CMD_GET] {
        return (Entry {}, &EntryNotFoundError {})
    }
    let (res, err) = c.send(c.ctx, &cacheprog::Request { command: cacheprog::CMD_GET, action_id: a[..] })
    if err != nil {
        return (Entry {}, err)
    }
    if res.miss {
        return (Entry {}, &EntryNotFoundError {})
    }
    let mutable e = Entry { size: res.size }
    if res.time != nil {
        e.time = *res.time
    } else {
        e.time = time::now()
    }
    if res.disk_path == "" {
        return (Entry {}, &EntryNotFoundError { err: errors::new("GOCACHEPROG didn't populate DiskPath on get hit") })
    }
    if e.output_id[..].copy_from(res.output_id) != res.output_id.length() {
        return (Entry {}, &EntryNotFoundError { err: errors::new("incomplete ProgResponse OutputID") })
    }
    c.note_output_file(e.output_id, res.disk_path)
    return (e, nil)
}

function (mutable c: &ProgCache).note_output_file(o: OutputID, disk_path: string) {
    c.mu.lock()
    defer c.mu.unlock()
    c.output_file_field[o] = disk_path
}

export function (mutable c: &ProgCache).output_file(o: OutputID) -> string {
    c.mu.lock()
    defer c.mu.unlock()
    return c.output_file_field[o]
}

export function (mutable c: &ProgCache).put(a: ActionID, file: io::ReadSeeker) -> (OutputID, int64, Error) {
    let mutable size: int64 = 0
    let h = sha256::new()
    {
        let (_, err) = file.seek(0, 0)
        if err != nil {
            return (OutputID::zero(), 0, err)
        }
    }
    let mutable err: Error = nil
    (size, err) = io::copy(h, file)
    if err != nil {
        return (OutputID::zero(), 0, err)
    }
    let out: OutputID = OutputID::zero()
    h.sum(out[..<0])
    {
        let (_, err) = file.seek(0, 0)
        if err != nil {
            return (OutputID::zero(), 0, err)
        }
    }
    if not c.can[cacheprog::CMD_PUT] {
        return (out, size, nil)
    }
    let mutable res: &cacheprog::Response = nil
    (res, err) = c.send(c.ctx, &cacheprog::Request { command: cacheprog::CMD_PUT, action_id: a[..], output_id: out[..], body: file, body_size: size })
    if err != nil {
        return (OutputID::zero(), 0, err)
    }
    if res.disk_path == "" {
        return (OutputID::zero(), 0, errors::new("GOCACHEPROG didn't return DiskPath in put response"))
    }
    c.note_output_file(out, res.disk_path)
    return (out, size, err)
}

export function (mutable c: &ProgCache).close() -> Error {
    c.closing.store(true)
    let mutable err: Error = nil
    if c.can[cacheprog::CMD_CLOSE] {
        (_, err) = c.send(c.ctx, &cacheprog::Request { command: cacheprog::CMD_CLOSE })
        if errors::is(err, err_cacheprog_closed) {
            err = nil
        }
    }
    c.ctx_cancel()
    c.read_loop_done.receive()
    return err
}

export function (c: &ProgCache).fuzz_dir() -> string {
    return c.fuzz_dir_cache.fuzz_dir()
}
