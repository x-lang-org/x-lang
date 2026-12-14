// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/wasitest/tcpecho_test.go
module wasi_test

import bytes
import fmt
import internal.testenv
import math.rand
import net
import os
import os.exec
import testing
import time
import unsafe as _

//go:linkname test_tcp_echo internal/runtime/wasitest.TestTCPEcho
export function test_tcp_echo(mutable t: &testing::T) {
    if target != "wasip1/wasm" {
        t.skip()
    }
    testenv::must_have_go_run(t)
    if os::getenv("GOWASIENABLERACYTEST") != "1" {
        t.skip("skipping WASI test with unavoidable race condition")
    }
    let mutable host: string = ""
    let mutable port = rand::intn(10000) + 40000
    {
        let mutable attempts = 0
        while attempts < 10 {
            host = fmt::sprintf("127.0.0.1:%d", port)
            let (l, err) = net::listen("tcp", host)
            if err == nil {
                l.close()
                break
            }
            port += 1
            attempts += 1
        }
    }
    let mutable sub_process = exec::command(testenv::go_tool_path(t), "run", "./testdata/tcpecho.go")
    sub_process.env = os::environ().appending_all(["GOOS=wasip1", "GOARCH=wasm"])
    when os::getenv("GOWASIRUNTIME") is {
        "wazero" => {
            sub_process.env = sub_process.env.appending("GOWASIRUNTIMEARGS=--listen=" + host)
        }
        "wasmtime" | "" => {
            sub_process.env = sub_process.env.appending("GOWASIRUNTIMEARGS=--tcplisten=" + host)
        }
        _ => {
            t.skip("WASI runtime does not support sockets")
        }
    }
    let mutable b = bytes::Buffer {}
    sub_process.stdout = &b
    sub_process.stderr = &b
    {
        let err = sub_process.start()
        if err != nil {
            t.log(b.string())
            t.fatal(err)
        }
    }
    defer sub_process.process.kill()
    let mutable conn: net::Conn = nil
    loop {
        let mutable err: Error = nil
        (conn, err) = net::dial("tcp", host)
        if err == nil {
            break
        }
        time::sleep(500 * time::MILLISECOND)
    }
    defer conn.close()
    let payload = "foobar" as [byte]
    {
        let (_, err) = conn.write(payload)
        if err != nil {
            t.fatal(err)
        }
    }
    let buf: [byte; 256] = ([byte; 256])::zero()
    let (n, err) = conn.read(buf[..])
    if err != nil {
        t.fatal(err)
    }
    if buf[..<n] as string != payload as string {
        t.error("unexpected payload")
        t.logf("expect: %d bytes (%v)", payload.length(), payload)
        t.logf("actual: %d bytes (%v)", n, buf[..<n])
    }
}
