// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The runstress tool stresses the runtime.
//
// It runs forever and should never fail. It tries to stress the garbage collector,
// maps, channels, the network, and everything else provided by the runtime.

// X 0.0.1 — test/stress/runstress.x
module main

import flag
import fmt
import io
import log
import math.rand
import net
import net.http
import net.http.httptest
import os.exec
import strconv
import time

let v = flag::bool_val("v", false, "verbose")

let do_maps = flag::bool_val("maps", true, "stress maps")

let do_exec = flag::bool_val("exec", true, "stress exec")

let do_chan = flag::bool_val("chan", true, "stress channels")

let do_net = flag::bool_val("net", true, "stress networking")

let do_parse_go = flag::bool_val("parsego", true, "stress parsing Go (generates garbage)")

export function println(a: [any]...) {
    if *v {
        log::println(a...)
    }
}

function dial_stress(a: net::Addr) {
    loop {
        let mutable d = net::Dialer { timeout: rand::intn(1e9) as time::Duration }
        let (c, err) = d.dial("tcp", a.string())
        if err == nil {
            println("did dial")
            concurrently { function() {
                time::sleep((rand::intn(500) as time::Duration) * time::MILLISECOND)
                c.close()
                println("closed dial")
            }() }
        }
        time::sleep(250 * time::MILLISECOND)
    }
}

function stress_net() {
    let ts = httptest::new_server(function(w: http::ResponseWriter, mutable r: &http::Request) {
        let (size, _) = strconv::atoi(r.form_value("size"))
        w.write(([byte])::with_length(size))
    } as http::HandlerFunc)
    concurrently { dial_stress(ts.listener.addr()) }
    loop {
        let size = rand::intn(128 << 10)
        let (res, mutable err) = http::get(fmt::sprintf("%s/?size=%d", ts.url, size))
        if err != nil {
            log::fatalf("stressNet: http Get error: %v", err)
        }
        if res.status_code != 200 {
            log::fatalf("stressNet: Status code = %d", res.status_code)
        }
        let mutable n: int64 = 0
        (n, err) = io::copy(io::discard, res.body)
        if err != nil {
            log::fatalf("stressNet: io.Copy: %v", err)
        }
        if n != size as int64 {
            log::fatalf("stressNet: copied = %d; want %d", n, size)
        }
        res.body.close()
        println("did http", size)
    }
}

function do_an_exec() {
    let exit = rand::intn(2)
    let mutable want_output = fmt::sprintf("output-%d", rand::intn(1e9))
    let mutable cmd = exec::command("/bin/sh", "-c", fmt::sprintf("echo %s; exit %d", want_output, exit))
    let (out, err) = cmd.combined_output()
    if exit == 1 {
        if err == nil {
            log::fatal("stressExec: unexpected exec success")
        }
        return
    }
    if err != nil {
        log::fatalf("stressExec: exec failure: %v: %s", err, out)
    }
    want_output += "\n"
    if out as string != want_output {
        log::fatalf("stressExec: exec output = %q; want %q", out, want_output)
    }
    println("did exec")
}

function stress_exec() {
    let gate = Channel<boolean>::new(10)
    loop {
        gate.send(true)
        concurrently { function() {
            do_an_exec()
            gate.receive()
        }() }
    }
}

function ringf(in: Channel<integer>, out: Channel<integer>, donec: Channel<boolean>) {
    loop {
        let mutable n: integer = 0
        wait race {
            donec.receive() => {
                return
            }
            n = in.receive() => {
            }
        }
        if n == 0 {
            donec.close()
            return
        }
        out.send(n - 1)
    }
}

function thread_ring(bufsize: integer) {
    const N = 100
    let donec = Channel<boolean>::new()
    let one = Channel<integer>::new(bufsize)
    let mutable in: Channel<integer> = nil
    let mutable out: Channel<integer> = one
    {
        let mutable i = 1
        while i <= N - 1 {
            (in, out) = (out, Channel<integer>::new(bufsize))
            concurrently { ringf(in, out, donec) }
            i += 1
        }
    }
    concurrently { ringf(out, one, donec) }
    one.send(N)
    donec.receive()
    println("did threadring of", bufsize)
}

function stress_channels() {
    loop {
        thread_ring(0)
        thread_ring(1)
    }
}

function main() {
    flag::parse()
    for (want, f) in {
        do_maps: stress_maps,
        do_net: stress_net,
        do_exec: stress_exec,
        do_chan: stress_channels,
        do_parse_go: stress_parse_go,
    } {
        if *want {
            concurrently { f() }
        }
    }
    wait race {
    }
}
