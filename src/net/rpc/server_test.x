// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/rpc/server_test.go
module rpc

import errors
import fmt
import io
import log
import net
import net.http.httptest
import reflect
import runtime
import strings
import sync
import sync.atomic
import testing
import time

let mutable new_server_inner: &Server = nil

let mutable server_addr: string = ""

let mutable new_server_addr: string = ""

let mutable http_server_addr: string = ""

let mutable once = sync::Once {}

let mutable new_once = sync::Once {}

let mutable http_once = sync::Once {}

const NEW_HTTP_PATH = "/foo"

export struct Args {
    export a: integer,
    export b: integer,
}

export struct Reply {
    export c: integer,
}

export type Arith = integer

export function (t: &Arith).add(args: Args, mutable reply: &Reply) -> Error {
    reply.c = args.a + args.b
    return nil
}

export function (t: &Arith).mul(args: &Args, mutable reply: &Reply) -> Error {
    reply.c = args.a * args.b
    return nil
}

export function (t: &Arith).div(args: Args, mutable reply: &Reply) -> Error {
    if args.b == 0 {
        return errors::new("divide by zero")
    }
    reply.c = args.a / args.b
    return nil
}

export function (t: &Arith).string(args: &Args, mutable reply: &string) -> Error {
    *reply = fmt::sprintf("%d+%d=%d", args.a, args.b, args.a + args.b)
    return nil
}

export function (t: &Arith).scan(args: string, mutable reply: &Reply) -> Error {
    let mutable err: Error = nil
    (_, err) = fmt::sscan(args, &reply.c)
    return err
}

export function (t: &Arith).error(args: &Args, reply: &Reply) -> Error {
    panic("ERROR")
}

export function (t: &Arith).sleep_milli(args: &Args, reply: &Reply) -> Error {
    time::sleep((args.a as time::Duration) * time::MILLISECOND)
    return nil
}

type Hidden = integer

export function (t: &Hidden).exported(args: Args, mutable reply: &Reply) -> Error {
    reply.c = args.a + args.b
    return nil
}

export struct Embed {
    hidden: Hidden,
}

export function (self_recv: &Embed).exported(args: Args, reply: &Reply) -> Error {
    return self_recv.hidden.exported(args, reply)
}

export struct BuiltinTypes {}

export function (BuiltinTypes).map(args: &Args, mutable reply: &{integer: integer}) -> Error {
    (*reply)[args.a] = args.b
    return nil
}

export function (BuiltinTypes).slice(args: &Args, mutable reply: &[integer]) -> Error {
    *reply = (*reply).appending_all([args.a, args.b])
    return nil
}

export function (BuiltinTypes).array(args: &Args, mutable reply: &[integer; 2]) -> Error {
    (*reply)[0] = args.a
    (*reply)[1] = args.b
    return nil
}

function listen_tcp() -> (net::Listener, string) {
    let (l, err) = net::listen("tcp", "127.0.0.1:0")
    if err != nil {
        log::fatalf("net.Listen tcp :0: %v", err)
    }
    return (l, l.addr().string())
}

function start_server() {
    register(&Arith::zero())
    register(&Embed {})
    register_name("net.rpc.Arith", &Arith::zero())
    register(BuiltinTypes {})
    let mutable l: net::Listener = nil
    (l, server_addr) = listen_tcp()
    log::println("Test RPC server listening on", server_addr)
    concurrently { accept(l) }
    handle_http()
    http_once.do(start_http_server)
}

function start_new_server() {
    new_server_inner = new_server()
    new_server_inner.register(&Arith::zero())
    new_server_inner.register(&Embed {})
    new_server_inner.register_name("net.rpc.Arith", &Arith::zero())
    new_server_inner.register_name("newServer.Arith", &Arith::zero())
    let mutable l: net::Listener = nil
    (l, new_server_addr) = listen_tcp()
    log::println("NewServer test RPC server listening on", new_server_addr)
    concurrently { new_server_inner.accept(l) }
    new_server_inner.handle_http(NEW_HTTP_PATH, "/bar")
    http_once.do(start_http_server)
}

function start_http_server() {
    let server = httptest::new_server(nil)
    http_server_addr = server.listener.addr().string()
    log::println("Test HTTP RPC server listening on", http_server_addr)
}

export function test_rpc(t: &testing::T) {
    once.do(start_server)
    test_rpc_inner(t, server_addr)
    new_once.do(start_new_server)
    test_rpc_inner(t, new_server_addr)
    test_new_server_rpc(t, new_server_addr)
}

function test_rpc_inner(mutable t: &testing::T, addr: string) {
    let (mutable client, mutable err) = dial("tcp", addr)
    if err != nil {
        t.common.fatal("dialing", err)
    }
    defer client.close()
    let mutable args = &Args { a: 7, b: 8 }
    let mutable reply = &Reply {}
    err = client.call("Arith.Add", args, reply)
    if err != nil {
        t.common.errorf("Add: expected no error but got string %q", err.error())
    }
    if reply.c != args.a + args.b {
        t.common.errorf("Add: expected %d got %d", reply.c, args.a + args.b)
    }
    args = &Args { a: 7, b: 0 }
    reply = &Reply {}
    err = client.call("Embed.Exported", args, reply)
    if err != nil {
        t.common.errorf("Add: expected no error but got string %q", err.error())
    }
    if reply.c != args.a + args.b {
        t.common.errorf("Add: expected %d got %d", reply.c, args.a + args.b)
    }
    args = &Args { a: 7, b: 0 }
    reply = &Reply {}
    err = client.call("Arith.BadOperation", args, reply)
    if err == nil {
        t.common.error("BadOperation: expected error")
    } else if not strings::has_prefix(err.error(), "rpc: can't find method ") {
        t.common.errorf("BadOperation: expected can't find method error; got %q", err)
    }
    args = &Args { a: 7, b: 8 }
    reply = &Reply {}
    err = client.call("Arith.Unknown", args, reply)
    if err == nil {
        t.common.error("expected error calling unknown service")
    } else if not strings::contains(err.error(), "method") {
        t.common.error("expected error about method; got", err)
    }
    args = &Args { a: 7, b: 8 }
    let mul_reply = &Reply {}
    let mutable mul_call = client.go("Arith.Mul", args, mul_reply, nil)
    let add_reply = &Reply {}
    let mutable add_call = client.go("Arith.Add", args, add_reply, nil)
    add_call = add_call.done.receive()
    if add_call.error != nil {
        t.common.errorf("Add: expected no error but got string %q", add_call.error.error())
    }
    if add_reply.c != args.a + args.b {
        t.common.errorf("Add: expected %d got %d", add_reply.c, args.a + args.b)
    }
    mul_call = mul_call.done.receive()
    if mul_call.error != nil {
        t.common.errorf("Mul: expected no error but got string %q", mul_call.error.error())
    }
    if mul_reply.c != args.a * args.b {
        t.common.errorf("Mul: expected %d got %d", mul_reply.c, args.a * args.b)
    }
    args = &Args { a: 7, b: 0 }
    reply = &Reply {}
    err = client.call("Arith.Div", args, reply)
    if err == nil {
        t.common.error("Div: expected error")
    } else if err.error() != "divide by zero" {
        t.common.error("Div: expected divide by zero error; got", err)
    }
    reply = &Reply {}
    err = client.call("Arith.Add", reply, reply)
    if err == nil {
        t.common.error("expected error calling Arith.Add with wrong arg type")
    } else if not strings::contains(err.error(), "type") {
        t.common.error("expected error about type; got", err)
    }
    // Non-struct argument
    const VAL = 12345
    let mutable str = fmt::sprint(VAL)
    reply = &Reply {}
    err = client.call("Arith.Scan", &str, reply)
    if err != nil {
        t.common.errorf("Scan: expected no error but got string %q", err.error())
    } else if reply.c != VAL {
        t.common.errorf("Scan: expected %d got %d", VAL, reply.c)
    }
    args = &Args { a: 27, b: 35 }
    str = ""
    err = client.call("Arith.String", args, &str)
    if err != nil {
        t.common.errorf("String: expected no error but got string %q", err.error())
    }
    let expect = fmt::sprintf("%d+%d=%d", args.a, args.b, args.a + args.b)
    if str != expect {
        t.common.errorf("String: expected %s got %s", expect, str)
    }
    args = &Args { a: 7, b: 8 }
    reply = &Reply {}
    err = client.call("Arith.Mul", args, reply)
    if err != nil {
        t.common.errorf("Mul: expected no error but got string %q", err.error())
    }
    if reply.c != args.a * args.b {
        t.common.errorf("Mul: expected %d got %d", reply.c, args.a * args.b)
    }
    args = &Args { a: 7, b: 8 }
    reply = &Reply {}
    err = client.call("net.rpc.Arith.Add", args, reply)
    if err != nil {
        t.common.errorf("Add: expected no error but got string %q", err.error())
    }
    if reply.c != args.a + args.b {
        t.common.errorf("Add: expected %d got %d", reply.c, args.a + args.b)
    }
}

function test_new_server_rpc(mutable t: &testing::T, addr: string) {
    let (mutable client, mutable err) = dial("tcp", addr)
    if err != nil {
        t.common.fatal("dialing", err)
    }
    defer client.close()
    let args = &Args { a: 7, b: 8 }
    let reply = &Reply {}
    err = client.call("newServer.Arith.Add", args, reply)
    if err != nil {
        t.common.errorf("Add: expected no error but got string %q", err.error())
    }
    if reply.c != args.a + args.b {
        t.common.errorf("Add: expected %d got %d", reply.c, args.a + args.b)
    }
}

export function test_http(t: &testing::T) {
    once.do(start_server)
    test_httprpc(t, "")
    new_once.do(start_new_server)
    test_httprpc(t, NEW_HTTP_PATH)
}

function test_httprpc(mutable t: &testing::T, path: string) {
    let mutable client: &Client = nil
    let mutable err: Error = nil
    if path == "" {
        (client, err) = dial_http("tcp", http_server_addr)
    } else {
        (client, err) = dial_http_path("tcp", http_server_addr, path)
    }
    if err != nil {
        t.common.fatal("dialing", err)
    }
    defer client.close()
    let args = &Args { a: 7, b: 8 }
    let reply = &Reply {}
    err = client.call("Arith.Add", args, reply)
    if err != nil {
        t.common.errorf("Add: expected no error but got string %q", err.error())
    }
    if reply.c != args.a + args.b {
        t.common.errorf("Add: expected %d got %d", reply.c, args.a + args.b)
    }
}

export function test_builtin_types(mutable t: &testing::T) {
    once.do(start_server)
    let (mutable client, mutable err) = dial_http("tcp", http_server_addr)
    if err != nil {
        t.common.fatal("dialing", err)
    }
    defer client.close()
    let mutable args = &Args { a: 7, b: 8 }
    let mutable reply_map = ({integer: integer})::new()
    err = client.call("BuiltinTypes.Map", args, &reply_map)
    if err != nil {
        t.common.errorf("Map: expected no error but got string %q", err.error())
    }
    if reply_map[args.a] != args.b {
        t.common.errorf("Map: expected %d got %d", args.b, reply_map[args.a])
    }
    args = &Args { a: 7, b: 8 }
    let mutable reply_slice = []
    err = client.call("BuiltinTypes.Slice", args, &reply_slice)
    if err != nil {
        t.common.errorf("Slice: expected no error but got string %q", err.error())
    }
    {
        let e = [args.a, args.b]
        if not reflect::deep_equal(reply_slice, e) {
            t.common.errorf("Slice: expected %v got %v", e, reply_slice)
        }
    }
    args = &Args { a: 7, b: 8 }
    let mutable reply_array = ([integer; 2])::zero()
    err = client.call("BuiltinTypes.Array", args, &reply_array)
    if err != nil {
        t.common.errorf("Array: expected no error but got string %q", err.error())
    }
    {
        let e: [integer; 2] = [args.a, args.b]
        if not reflect::deep_equal(reply_array, e) {
            t.common.errorf("Array: expected %v got %v", e, reply_array)
        }
    }
}

// CodecEmulator provides a client-like api and a ServerCodec interface.
// Can be used to test ServeRequest.
export struct CodecEmulator {
    server: &Server,
    service_method: string,
    args: &Args,
    reply: &Reply,
    err: Error,
}

export function (mutable codec: &CodecEmulator).call(service_method: string, args: &Args, reply: &Reply) -> Error {
    codec.service_method = service_method
    codec.args = args
    codec.reply = reply
    codec.err = nil
    let mutable server_error: Error = nil
    if codec.server == nil {
        server_error = serve_request(codec)
    } else {
        server_error = codec.server.serve_request(codec)
    }
    if codec.err == nil and server_error != nil {
        codec.err = server_error
    }
    return codec.err
}

export function (codec: &CodecEmulator).read_request_header(mutable req: &Request) -> Error {
    req.service_method = codec.service_method
    req.seq = 0
    return nil
}

export function (codec: &CodecEmulator).read_request_body(argv: any) -> Error {
    if codec.args == nil {
        return io::err_unexpected_eof
    }
    *assert_as<&Args>(argv) = *codec.args
    return nil
}

export function (mutable codec: &CodecEmulator).write_response(resp: &Response, reply: any) -> Error {
    if resp.error != "" {
        codec.err = errors::new(resp.error)
    } else {
        *codec.reply = *assert_as<&Reply>(reply)
    }
    return nil
}

export function (codec: &CodecEmulator).close() -> Error {
    return nil
}

export function test_serve_request(t: &testing::T) {
    once.do(start_server)
    test_serve_request_inner(t, nil)
    new_once.do(start_new_server)
    test_serve_request_inner(t, new_server_inner)
}

function test_serve_request_inner(mutable t: &testing::T, server: &Server) {
    let mutable client = CodecEmulator { server: server }
    defer client.close()
    let args = &Args { a: 7, b: 8 }
    let reply = &Reply {}
    let mutable err = client.call("Arith.Add", args, reply)
    if err != nil {
        t.common.errorf("Add: expected no error but got string %q", err.error())
    }
    if reply.c != args.a + args.b {
        t.common.errorf("Add: expected %d got %d", reply.c, args.a + args.b)
    }
    err = client.call("Arith.Add", nil, reply)
    if err == nil {
        t.common.errorf("expected error calling Arith.Add with nil arg")
    }
}

export type ReplyNotPointer = integer

export type ArgNotPublic = integer

export type ReplyNotPublic = integer

export type NeedsPtrType = integer

struct Local {}

export function (t: &ReplyNotPointer).reply_not_pointer(args: &Args, reply: Reply) -> Error {
    return nil
}

export function (t: &ArgNotPublic).arg_not_public(args: &Local, reply: &Reply) -> Error {
    return nil
}

export function (t: &ReplyNotPublic).reply_not_public(args: &Args, reply: &Local) -> Error {
    return nil
}

export function (t: &NeedsPtrType).needs_ptr_type(args: &Args, reply: &Reply) -> Error {
    return nil
}

// Check that registration handles lots of bad methods and a type with no suitable methods.
export function test_registration_error(mutable t: &testing::T) {
    let mutable err = register(&ReplyNotPointer::zero())
    if err == nil {
        t.common.error("expected error registering ReplyNotPointer")
    }
    err = register(&ArgNotPublic::zero())
    if err == nil {
        t.common.error("expected error registering ArgNotPublic")
    }
    err = register(&ReplyNotPublic::zero())
    if err == nil {
        t.common.error("expected error registering ReplyNotPublic")
    }
    err = register(0 as NeedsPtrType)
    if err == nil {
        t.common.error("expected error registering NeedsPtrType")
    } else if not strings::contains(err.error(), "pointer") {
        t.common.error("expected hint when registering NeedsPtrType")
    }
}

export type WriteFailCodec = integer

export function (WriteFailCodec).write_request(_: &Request, _: any) -> Error {
    return errors::new("fail")
}

export function (WriteFailCodec).read_response_header(_: &Response) -> Error {
    wait race {
    }
}

export function (WriteFailCodec).read_response_body(_: any) -> Error {
    wait race {
    }
}

export function (WriteFailCodec).close() -> Error {
    return nil
}

export function test_send_deadlock(mutable t: &testing::T) {
    let mutable client = new_client_with_codec(0 as WriteFailCodec)
    defer client.close()
    let done = Channel<boolean>::new()
    concurrently { function() {
        test_send_deadlock_inner(client)
        test_send_deadlock_inner(client)
        done.send(true)
    }() }
    wait race {
        done.receive() => {
            return
        }
        time::after(5 * time::SECOND).receive() => {
            t.common.fatal("deadlock")
        }
    }
}

function test_send_deadlock_inner(mutable client: &Client) {
    defer function() {
        recover()
    }()
    let args = &Args { a: 7, b: 8 }
    let reply = &Reply {}
    client.call("Arith.Add", args, reply)
}

function dial_direct() -> (&Client, Error) {
    return dial("tcp", server_addr)
}

function dial_http_inner() -> (&Client, Error) {
    return dial_http("tcp", http_server_addr)
}

function count_mallocs(dial: () -> (&Client, Error), mutable t: &testing::T) -> float {
    once.do(start_server)
    let (mutable client, err) = dial()
    if err != nil {
        t.common.fatal("error dialing", err)
    }
    defer client.close()
    let args = &Args { a: 7, b: 8 }
    let reply = &Reply {}
    return testing::allocs_per_run(100, function() {
        let err = client.call("Arith.Add", args, reply)
        if err != nil {
            t.common.errorf("Add: expected no error but got string %q", err.error())
        }
        if reply.c != args.a + args.b {
            t.common.errorf("Add: expected %d got %d", reply.c, args.a + args.b)
        }
    })
}

export function test_count_mallocs(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping malloc count in short mode")
    }
    if runtime::gomaxprocs(0) > 1 {
        t.common.skip("skipping; GOMAXPROCS>1")
    }
    fmt::printf("mallocs per rpc round trip: %v\n", count_mallocs(dial_direct, t))
}

export function test_count_mallocs_over_http(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping malloc count in short mode")
    }
    if runtime::gomaxprocs(0) > 1 {
        t.common.skip("skipping; GOMAXPROCS>1")
    }
    fmt::printf("mallocs per HTTP rpc round trip: %v\n", count_mallocs(dial_http_inner, t))
}

struct WriteCrasher {
    done: Channel<boolean>,
}

export function (WriteCrasher).close() -> Error {
    return nil
}

export function (w: &WriteCrasher).read(p: [byte]) -> (integer, Error) {
    w.done.receive()
    return (0, io::eof)
}

export function (WriteCrasher).write(p: [byte]) -> (integer, Error) {
    return (0, errors::new("fake write failure"))
}

export function test_client_write_error(mutable t: &testing::T) {
    let w = &WriteCrasher { done: Channel<boolean>::new() }
    let mutable c = new_client(w)
    defer c.close()
    let mutable res = false
    let err = c.call("foo", 1, &res)
    if err == nil {
        t.common.fatal("expected error")
    }
    if err.error() != "fake write failure" {
        t.common.error("unexpected value of error:", err)
    }
    w.done.send(true)
}

export function test_tcp_close(mutable t: &testing::T) {
    once.do(start_server)
    let (mutable client, mutable err) = dial_http_inner()
    if err != nil {
        t.common.fatalf("dialing: %v", err)
    }
    defer client.close()
    let args = Args { a: 17, b: 8 }
    let mutable reply = Reply {}
    err = client.call("Arith.Mul", args, &reply)
    if err != nil {
        t.common.fatal("arith error:", err)
    }
    t.common.logf("Arith: %d*%d=%d\n", args.a, args.b, reply)
    if reply.c != args.a * args.b {
        t.common.errorf("Add: expected %d got %d", reply.c, args.a * args.b)
    }
}

export function test_error_after_client_close(mutable t: &testing::T) {
    once.do(start_server)
    let (mutable client, mutable err) = dial_http_inner()
    if err != nil {
        t.common.fatalf("dialing: %v", err)
    }
    err = client.close()
    if err != nil {
        t.common.fatal("close error:", err)
    }
    err = client.call("Arith.Add", &Args { a: 7, b: 9 }, &Reply {})
    if err != err_shutdown {
        t.common.errorf("Forever: expected ErrShutdown got %v", err)
    }
}

// Tests the fix to issue 11221. Without the fix, this loops forever or crashes.
export function test_accept_exit_after_listener_close(t: &testing::T) {
    let mutable new_server = new_server()
    new_server.register(&Arith::zero())
    new_server.register_name("net.rpc.Arith", &Arith::zero())
    new_server.register_name("newServer.Arith", &Arith::zero())
    let mutable l: net::Listener = nil
    (l, _) = listen_tcp()
    l.close()
    new_server.accept(l)
}

export function test_shutdown(mutable t: &testing::T) {
    let mutable l: net::Listener = nil
    (l, _) = listen_tcp()
    let ch = Channel<net::Conn>::new(1)
    concurrently { function() {
        defer l.close()
        let (c, err) = l.accept()
        if err != nil {
            t.common.error(err)
        }
        ch.send(c)
    }() }
    let (c, mutable err) = net::dial("tcp", l.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    let c1 = ch.receive()
    if c1 == nil {
        t.common.fatal(err)
    }
    let mutable new_server = new_server()
    new_server.register(&Arith::zero())
    concurrently { new_server.serve_conn(c1) }
    let mutable args = &Args { a: 7, b: 8 }
    let reply = &Reply {}
    let mutable client = new_client(c)
    err = client.call("Arith.Add", args, reply)
    if err != nil {
        t.common.fatal(err)
    }
    args.a = 10
    let done = Channel<&Call>::new(1)
    let call = client.go("Arith.SleepMilli", args, reply, done)
    (assert_as<&net::TCPConn>(c)).close_write()
    done.receive()
    if call.error != nil {
        t.common.fatal(err)
    }
}

function benchmark_end_to_end_inner(dial: () -> (&Client, Error), mutable b: &testing::B) {
    once.do(start_server)
    let (mutable client, err) = dial()
    if err != nil {
        b.common.fatal("error dialing:", err)
    }
    defer client.close()
    let args = &Args { a: 7, b: 8 }
    b.reset_timer()
    b.run_parallel(function(mutable pb: &testing::PB) {
        let reply = &Reply {}
        while pb.next() {
            let err = client.call("Arith.Add", args, reply)
            if err != nil {
                b.common.fatalf("rpc error: Add: expected no error but got string %q", err.error())
            }
            if reply.c != args.a + args.b {
                b.common.fatalf("rpc error: Add: expected %d got %d", reply.c, args.a + args.b)
            }
        }
    })
}

function benchmark_end_to_end_async_inner(dial: () -> (&Client, Error), mutable b: &testing::B) {
    if b.n == 0 {
        return
    }
    const MAX_CONCURRENT_CALLS = 100
    once.do(start_server)
    let (mutable client, err) = dial()
    if err != nil {
        b.common.fatal("error dialing:", err)
    }
    defer client.close()
    let args = &Args { a: 7, b: 8 }
    let procs = 4 * runtime::gomaxprocs(-1)
    let mutable send = b.n as int32
    let mutable recv = b.n as int32
    let mutable wg = sync::WaitGroup {}
    wg.add(procs)
    let gate = Channel<boolean>::new(MAX_CONCURRENT_CALLS)
    let res = Channel<&Call>::new(MAX_CONCURRENT_CALLS)
    b.reset_timer()
    {
        let mutable p = 0
        while p < procs {
            concurrently { function() {
                while atomic::add_int32(&send, -1) >= 0 {
                    gate.send(true)
                    let reply = &Reply {}
                    client.go("Arith.Add", args, reply, res)
                }
            }() }
            concurrently { function() {
                for call in res {
                    let a = (assert_as<&Args>(call.args)).a
                    let b_1 = (assert_as<&Args>(call.args)).b
                    let c = (assert_as<&Reply>(call.reply)).c
                    if a + b_1 != c {
                        b.common.errorf("incorrect reply: Add: expected %d got %d", a + b_1, c)
                        return
                    }
                    gate.receive()
                    if atomic::add_int32(&recv, -1) == 0 {
                        res.close()
                    }
                }
                wg.done()
            }() }
            p += 1
        }
    }
    wg.wait()
}

export function benchmark_end_to_end(b: &testing::B) {
    benchmark_end_to_end_inner(dial_direct, b)
}

export function benchmark_end_to_end_http(b: &testing::B) {
    benchmark_end_to_end_inner(dial_http_inner, b)
}

export function benchmark_end_to_end_async(b: &testing::B) {
    benchmark_end_to_end_async_inner(dial_direct, b)
}

export function benchmark_end_to_end_async_http(b: &testing::B) {
    benchmark_end_to_end_async_inner(dial_http_inner, b)
}
