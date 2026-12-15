// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/net/rpc/jsonrpc/all_test.x
module jsonrpc

import encoding.json
import errors
import fmt
import io
import net
import net.rpc
import reflect
import strings
import testing

export struct Args {
    export a: integer,
    export b: integer,
}

export struct Reply {
    export c: integer,
}

export type Arith = integer

export struct ArithAddResp {
    export id: any `json:"id"`,
    export result: Reply `json:"result"`,
    export error: any `json:"error"`,
}

export function (t: &Arith).add(args: &Args, mutable reply: &Reply) -> Error {
    reply.c = args.a + args.b
    return nil
}

export function (t: &Arith).mul(args: &Args, mutable reply: &Reply) -> Error {
    reply.c = args.a * args.b
    return nil
}

export function (t: &Arith).div(args: &Args, mutable reply: &Reply) -> Error {
    if args.b == 0 {
        return errors::new("divide by zero")
    }
    reply.c = args.a / args.b
    return nil
}

export function (t: &Arith).error(args: &Args, reply: &Reply) -> Error {
    panic("ERROR")
}

export struct BuiltinTypes {}

export function (BuiltinTypes).map(i: integer, mutable reply: &{integer: integer}) -> Error {
    (*reply)[i] = i
    return nil
}

export function (BuiltinTypes).slice(i: integer, mutable reply: &[integer]) -> Error {
    *reply = (*reply).appending(i)
    return nil
}

export function (BuiltinTypes).array(i: integer, mutable reply: &[integer; 1]) -> Error {
    (*reply)[0] = i
    return nil
}

function init() {
    rpc::register(&Arith::zero())
    rpc::register(BuiltinTypes {})
}

export function test_server_no_params(mutable t: &testing::T) {
    let (cli, srv) = net::pipe()
    defer cli.close()
    concurrently { serve_conn(srv) }
    let mutable dec = json::new_decoder(cli)
    fmt::fprintf(cli, "{\"method\": \"Arith.add\", \"id\": \"123\"}")
    let mutable resp = ArithAddResp {}
    {
        let err = dec.decode(&resp)
        if err != nil {
            t.fatalf("Decode after no params: %s", err)
        }
    }
    if resp.error == nil {
        t.fatalf("Expected error, got nil")
    }
}

export function test_server_empty_message(mutable t: &testing::T) {
    let (cli, srv) = net::pipe()
    defer cli.close()
    concurrently { serve_conn(srv) }
    let mutable dec = json::new_decoder(cli)
    fmt::fprintf(cli, "{}")
    let mutable resp = ArithAddResp {}
    {
        let err = dec.decode(&resp)
        if err != nil {
            t.fatalf("Decode after empty: %s", err)
        }
    }
    if resp.error == nil {
        t.fatalf("Expected error, got nil")
    }
}

export function test_server(mutable t: &testing::T) {
    let (cli, srv) = net::pipe()
    defer cli.close()
    concurrently { serve_conn(srv) }
    let mutable dec = json::new_decoder(cli)
    {
        let mutable i = 0
        while i < 10 {
            fmt::fprintf(cli, "{\"method\": \"Arith.add\", \"id\": \"\\u%04d\", \"params\": [{\"A\": %d, \"B\": %d}]}", i, i, i + 1)
            let mutable resp = ArithAddResp {}
            let err = dec.decode(&resp)
            if err != nil {
                t.fatalf("Decode: %s", err)
            }
            if resp.error != nil {
                t.fatalf("resp.Error: %s", resp.error)
            }
            if assert_as<string>(resp.id) != i as character as string {
                t.fatalf("resp: bad id %q want %q", assert_as<string>(resp.id), i as character as string)
            }
            if resp.result.c != 2 * i + 1 {
                t.fatalf("resp: bad result: %d+%d=%d", i, i + 1, resp.result.c)
            }
            i += 1
        }
    }
}

export function test_client(mutable t: &testing::T) {
    let (cli, srv) = net::pipe()
    concurrently { serve_conn(srv) }
    let mutable client = new_client(cli)
    defer client.close()
    let mutable args = &Args { a: 7, b: 8 }
    let mutable reply = &Reply {}
    let mutable err = client.call("Arith.add", args, reply)
    if err != nil {
        t.errorf("Add: expected no error but got string %q", err.error())
    }
    if reply.c != args.a + args.b {
        t.errorf("Add: got %d expected %d", reply.c, args.a + args.b)
    }
    args = &Args { a: 7, b: 8 }
    reply = &Reply {}
    err = client.call("Arith.mul", args, reply)
    if err != nil {
        t.errorf("Mul: expected no error but got string %q", err.error())
    }
    if reply.c != args.a * args.b {
        t.errorf("Mul: got %d expected %d", reply.c, args.a * args.b)
    }
    args = &Args { a: 7, b: 8 }
    let mul_reply = &Reply {}
    let mutable mul_call = client.go("Arith.mul", args, mul_reply, nil)
    let add_reply = &Reply {}
    let mutable add_call = client.go("Arith.add", args, add_reply, nil)
    add_call = add_call.done.receive()
    if add_call.error != nil {
        t.errorf("Add: expected no error but got string %q", add_call.error.error())
    }
    if add_reply.c != args.a + args.b {
        t.errorf("Add: got %d expected %d", add_reply.c, args.a + args.b)
    }
    mul_call = mul_call.done.receive()
    if mul_call.error != nil {
        t.errorf("Mul: expected no error but got string %q", mul_call.error.error())
    }
    if mul_reply.c != args.a * args.b {
        t.errorf("Mul: got %d expected %d", mul_reply.c, args.a * args.b)
    }
    args = &Args { a: 7, b: 0 }
    reply = &Reply {}
    err = client.call("Arith.div", args, reply)
    if err == nil {
        t.error("Div: expected error")
    } else if err.error() != "divide by zero" {
        t.error("Div: expected divide by zero error; got", err)
    }
}

export function test_builtin_types(mutable t: &testing::T) {
    let (cli, srv) = net::pipe()
    concurrently { serve_conn(srv) }
    let mutable client = new_client(cli)
    defer client.close()
    let arg = 7
    let mutable reply_map = ({integer: integer})::new()
    let mutable err = client.call("BuiltinTypes.map", arg, &reply_map)
    if err != nil {
        t.errorf("Map: expected no error but got string %q", err.error())
    }
    if reply_map[arg] != arg {
        t.errorf("Map: expected %d got %d", arg, reply_map[arg])
    }
    let mutable reply_slice = ([integer])::with_length(0)
    err = client.call("BuiltinTypes.slice", arg, &reply_slice)
    if err != nil {
        t.errorf("Slice: expected no error but got string %q", err.error())
    }
    {
        let e = [arg]
        if not reflect::deep_equal(reply_slice, e) {
            t.errorf("Slice: expected %v got %v", e, reply_slice)
        }
    }
    let mutable reply_array = ([integer; 1])::zero()
    err = client.call("BuiltinTypes.array", arg, &reply_array)
    if err != nil {
        t.errorf("Array: expected no error but got string %q", err.error())
    }
    {
        let e = ([integer; 1]) { arg }
        if not reflect::deep_equal(reply_array, e) {
            t.errorf("Array: expected %v got %v", e, reply_array)
        }
    }
}

export function test_malformed_input(t: &testing::T) {
    let (cli, srv) = net::pipe()
    concurrently { cli.write("{id:1}" as [byte]) }
    serve_conn(srv)
}

export function test_malformed_output(mutable t: &testing::T) {
    let (cli, srv) = net::pipe()
    concurrently { srv.write("{\"id\":0,\"result\":null,\"error\":null}" as [byte]) }
    concurrently { io::read_all(srv) }
    let mutable client = new_client(cli)
    defer client.close()
    let args = &Args { a: 7, b: 8 }
    let reply = &Reply {}
    let err = client.call("Arith.add", args, reply)
    if err == nil {
        t.error("expected error")
    }
}

export function test_server_error_has_null_result(mutable t: &testing::T) {
    let mutable out = strings::Builder {}
    let sc = new_server_codec(Anon_all_test_0 { reader: strings::new_reader("{\"method\": \"Arith.add\", \"id\": \"123\", \"params\": []}"), writer: &out, closer: io::nop_closer(nil) })
    let r = &rpc::Request {}
    {
        let err = sc.read_request_header(r)
        if err != nil {
            t.fatal(err)
        }
    }
    const VALUE_TEXT = "the value we don't want to see"
    const ERROR_TEXT = "some error"
    let err = sc.write_response(&rpc::Response { service_method: "Method", seq: 1, error: ERROR_TEXT }, VALUE_TEXT)
    if err != nil {
        t.fatal(err)
    }
    if not strings::contains(out.string(), ERROR_TEXT) {
        t.fatalf("Response didn't contain expected error %q: %s", ERROR_TEXT, &out)
    }
    if strings::contains(out.string(), VALUE_TEXT) {
        t.errorf("Response contains both an error and value: %s", &out)
    }
}

export function test_unexpected_error(t: &testing::T) {
    let (mutable cli, srv) = my_pipe()
    concurrently { cli.pipe_writer.close_with_error(errors::new("unexpected error!")) }
    serve_conn(srv)
}

// Copied from package net.
function my_pipe() -> (&Pipe, &Pipe) {
    let (r1, w1) = io::pipe()
    let (r2, w2) = io::pipe()
    return (&Pipe { pipe_reader: r1, pipe_writer: w2 }, &Pipe { pipe_reader: r2, pipe_writer: w1 })
}

struct Pipe {
    export pipe_reader: &io::PipeReader,
    export pipe_writer: &io::PipeWriter,
}

export function (self_recv: Pipe).read(data: [byte]) -> (integer, Error) {
    return self_recv.pipe_reader.read(data)
}

export function (self_recv: Pipe).write(data: [byte]) -> (integer, Error) {
    return self_recv.pipe_writer.write(data)
}

type PipeAddr = integer

export function (PipeAddr).network() -> string {
    return "pipe"
}

export function (PipeAddr).string() -> string {
    return "pipe"
}

export function (mutable p: &Pipe).close() -> Error {
    let mutable err = p.pipe_reader.close()
    let err1 = p.pipe_writer.close()
    if err == nil {
        err = err1
    }
    return err
}

export function (p: &Pipe).local_addr() -> net::Addr {
    return 0 as PipeAddr
}

export function (p: &Pipe).remote_addr() -> net::Addr {
    return 0 as PipeAddr
}

export function (p: &Pipe).set_timeout(nsec: int64) -> Error {
    return errors::new("net.Pipe does not support timeouts")
}

export function (p: &Pipe).set_read_timeout(nsec: int64) -> Error {
    return errors::new("net.Pipe does not support timeouts")
}

export function (p: &Pipe).set_write_timeout(nsec: int64) -> Error {
    return errors::new("net.Pipe does not support timeouts")
}

struct Anon_all_test_0 {
    export reader: io::Reader,
    export writer: io::Writer,
    export closer: io::Closer,
}

export function (self_recv: Anon_all_test_0).close() -> Error {
    return self_recv.closer.close()
}

export function (self_recv: Anon_all_test_0).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}

export function (self_recv: Anon_all_test_0).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}
