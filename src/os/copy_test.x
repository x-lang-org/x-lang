// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/copy_test.go
module os_test

import bytes
import errors
import fmt
import io
import math.rand.v2 as rand
import net
import os
import runtime
import sync
import testing
import "golang.org/x/net/nettest"
import unsafe as _

//go:linkname test_large_copy_via_network os.TestLargeCopyViaNetwork
export function test_large_copy_via_network(mutable t: &testing::T) {
    const SIZE = 10 * 1024 * 1024
    let dir = t.temp_dir()
    let (mutable src, mutable err) = os::create(dir + "/src")
    if err != nil {
        t.fatal(err)
    }
    defer src.close()
    {
        let (_, err) = io::copy_n(src, new_rand_reader(), SIZE)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let (_, err) = src.seek(0, 0)
        if err != nil {
            t.fatal(err)
        }
    }
    let mutable dst: &os::File = nil
    (dst, err) = os::create(dir + "/dst")
    if err != nil {
        t.fatal(err)
    }
    defer dst.close()
    let (client, server) = create_socket_pair(t, "tcp")
    let mutable wg = sync::WaitGroup {}
    wg.add(2)
    concurrently { function() {
        defer wg.done()
        {
            let (n, err) = io::copy(dst, server)
            if n != SIZE or err != nil {
                t.errorf("copy to destination = %v, %v; want %v, nil", n, err, SIZE)
            }
        }
    }() }
    concurrently { function() {
        defer wg.done()
        defer client.close()
        {
            let (n, err) = io::copy(client, src)
            if n != SIZE or err != nil {
                t.errorf("copy from source = %v, %v; want %v, nil", n, err, SIZE)
            }
        }
    }() }
    wg.wait()
    {
        let (_, err) = dst.seek(0, 0)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let err = compare_readers(dst, io::limit_reader(new_rand_reader(), SIZE))
        if err != nil {
            t.fatal(err)
        }
    }
}

//go:linkname test_copy_file_to_file os.TestCopyFileToFile
export function test_copy_file_to_file(mutable t: &testing::T) {
    const SIZE = 1 * 1024 * 1024
    let dir = t.temp_dir()
    let (mutable src, err) = os::create(dir + "/src")
    if err != nil {
        t.fatal(err)
    }
    defer src.close()
    {
        let (_, err) = io::copy_n(src, new_rand_reader(), SIZE)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let (_, err) = src.seek(0, 0)
        if err != nil {
            t.fatal(err)
        }
    }
    let must_seek = function(mutable f: &os::File, offset: int64, whence: integer) -> int64 {
        let (ret, err) = f.seek(offset, whence)
        if err != nil {
            t.fatal(err)
        }
        return ret
    }
    for src_start in [0, 100, SIZE] {
        let remaining = SIZE - src_start
        for dst_start in [0, 200] {
            for limit in [remaining, remaining - 100, SIZE * 2, 0] {
                if limit < 0 {
                    continue
                }
                let name = fmt::sprintf("srcStart=%v/dstStart=%v/limit=%v", src_start, dst_start, limit)
                t.run(name, function(mutable t: &testing::T) {
                    let (mutable dst, mutable err) = os::create_temp(dir, "dst")
                    if err != nil {
                        t.fatal(err)
                    }
                    defer dst.close()
                    defer os::remove(dst.name())
                    must_seek(src, src_start, io::SEEK_START)
                    {
                        let (_, err) = io::copy_n(dst, ZeroReader {}, dst_start)
                        if err != nil {
                            t.fatal(err)
                        }
                    }
                    let mutable copied: int64 = 0
                    if limit == 0 {
                        (copied, err) = io::copy(dst, src)
                    } else {
                        (copied, err) = io::copy_n(dst, src, limit)
                    }
                    if limit > remaining {
                        if err != io::eof {
                            t.errorf("Copy: %v; want io.EOF", err)
                        }
                    } else {
                        if err != nil {
                            t.errorf("Copy: %v; want nil", err)
                        }
                    }
                    let mutable want_copied = remaining
                    if limit != 0 {
                        want_copied = min(limit, want_copied)
                    }
                    if copied != want_copied {
                        t.errorf("copied %v bytes, want %v", copied, want_copied)
                    }
                    let src_pos = must_seek(src, 0, io::SEEK_CURRENT)
                    let want_src_pos = src_start + want_copied
                    if src_pos != want_src_pos {
                        t.errorf("source position = %v, want %v", src_pos, want_src_pos)
                    }
                    let dst_pos = must_seek(dst, 0, io::SEEK_CURRENT)
                    let want_dst_pos = dst_start + want_copied
                    if dst_pos != want_dst_pos {
                        t.errorf("destination position = %v, want %v", dst_pos, want_dst_pos)
                    }
                    must_seek(dst, 0, io::SEEK_START)
                    let rr = new_rand_reader()
                    io::copy_n(io::discard, rr, src_start)
                    let want_reader = io::multi_reader(io::limit_reader(ZeroReader {}, dst_start), io::limit_reader(rr, want_copied))
                    {
                        let err = compare_readers(dst, want_reader)
                        if err != nil {
                            t.fatal(err)
                        }
                    }
                })
            }
        }
    }
}

//go:linkname compare_readers os.compareReaders
function compare_readers(a: io::Reader, b: io::Reader) -> Error {
    let bufa = ([byte])::with_length(4096)
    let bufb = ([byte])::with_length(4096)
    let mutable off = 0
    loop {
        let (na, erra) = io::read_full(a, bufa)
        if erra != nil and erra != io::eof and erra != io::err_unexpected_eof {
            return erra
        }
        let (nb, errb) = io::read_full(b, bufb)
        if errb != nil and errb != io::eof and errb != io::err_unexpected_eof {
            return errb
        }
        if not bytes::equal(bufa[..<na], bufb[..<nb]) {
            return errors::new("contents mismatch")
        }
        if erra != nil and errb != nil {
            break
        }
        off += bufa.length()
    }
    return nil
}

struct ZeroReader {}

export function (r: ZeroReader).read(p: [byte]) -> (integer, Error) {
    p.clear()
    return (p.length(), nil)
}

struct RandReader {
    rand: &rand::Rand,
}

//go:linkname new_rand_reader os.newRandReader
function new_rand_reader() -> &RandReader {
    return &RandReader { rand: rand::new(rand::new_pcg(0, 0)) }
}

export function (mutable r: &RandReader).read(mutable p: [byte]) -> (integer, Error) {
    for i in 0..<p.length() {
        p[i] = (r.rand.uint32() & 0xff) as byte
    }
    return (p.length(), nil)
}

//go:linkname create_socket_pair os.createSocketPair
function create_socket_pair(mutable t: &testing::T, proto: string) -> (net::Conn, net::Conn) {
    let mutable client: net::Conn = nil
    let mutable server: net::Conn = nil
    t.helper()
    if not nettest::testable_network(proto) {
        t.skipf("%s does not support %q", runtime::GOOS, proto)
    }
    let (ln, mutable err) = nettest::new_local_listener(proto)
    if err != nil {
        t.fatalf("NewLocalListener error: %v", err)
    }
    t.cleanup(function() {
        if ln != nil {
            ln.close()
        }
        if client != nil {
            client.close()
        }
        if server != nil {
            server.close()
        }
    })
    let ch = Channel<struct {}>::new()
    concurrently { function() {
        let mutable err: Error = nil
        (server, err) = ln.accept()
        if err != nil {
            t.errorf("Accept new connection error: %v", err)
        }
        ch.send(struct {})
    }() }
    (client, err) = net::dial(proto, ln.addr().string())
    ch.receive()
    if err != nil {
        t.fatalf("Dial new connection error: %v", err)
    }
    return (client, server)
}
