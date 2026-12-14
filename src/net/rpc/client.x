// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/rpc/client.go
module rpc

import bufio
import encoding.gob
import errors
import io
import log
import net
import net.http
import sync

// ServerError represents an error that has been returned from
// the remote side of the RPC connection.
export type ServerError = string

export function (e: ServerError).error() -> string {
    return e as string
}

export let err_shutdown = errors::new("connection is shut down")

// Call represents an active RPC.
export struct Call {
    export service_method: string,
    export args: any,
    export reply: any,
    export error: Error,
    export done: Channel<&Call>,
}

// Client represents an RPC Client.
// There may be multiple outstanding Calls associated
// with a single Client, and a Client may be used by
// multiple tasks simultaneously.
export struct Client {
    codec: ClientCodec,
    req_mutex: sync::Mutex,
    request: Request,
    mutex: sync::Mutex,
    seq: uint64,
    pending: {uint64: &Call},
    closing: boolean,
    shutdown: boolean,
}

// A ClientCodec implements writing of RPC requests and
// reading of RPC responses for the client side of an RPC session.
// The client calls `ClientCodec.write_request` to write a request to the connection
// and calls `ClientCodec.read_response_header` and `ClientCodec.read_response_body` in pairs
// to read responses. The client calls `ClientCodec.close` when finished with the
// connection. ReadResponseBody may be called with a nil
// argument to force the body of the response to be read and then
// discarded.
// See `new_client`'s comment for information about concurrent access.
export interface ClientCodec {
    function write_request(_: &Request, _: any) -> Error
    function read_response_header(_: &Response) -> Error
    function read_response_body(_: any) -> Error
    function close() -> Error
}

function (mutable client: &Client).send(mutable call: &Call) {
    client.req_mutex.lock()
    defer client.req_mutex.unlock()
    client.mutex.lock()
    if client.shutdown or client.closing {
        client.mutex.unlock()
        call.error = err_shutdown
        call.done_inner()
        return
    }
    let seq = client.seq
    client.seq += 1
    client.pending[seq] = call
    client.mutex.unlock()
    client.request.seq = seq
    client.request.service_method = call.service_method
    let err = client.codec.write_request(&client.request, call.args)
    if err != nil {
        client.mutex.lock()
        call = client.pending[seq]
        client.pending.remove(seq)
        client.mutex.unlock()
        if call != nil {
            call.error = err
            call.done_inner()
        }
    }
}

function (mutable client: &Client).input() {
    let mutable err: Error = nil
    let mutable response = Response {}
    while err == nil {
        response = Response {}
        err = client.codec.read_response_header(&response)
        if err != nil {
            break
        }
        let seq = response.seq
        client.mutex.lock()
        let mutable call = client.pending[seq]
        client.pending.remove(seq)
        client.mutex.unlock()
        when {
            call == nil => {
                err = client.codec.read_response_body(nil)
                if err != nil {
                    err = errors::new("reading error body: " + err.error())
                }
            }
            response.error != "" => {
                call.error = response.error as ServerError
                err = client.codec.read_response_body(nil)
                if err != nil {
                    err = errors::new("reading error body: " + err.error())
                }
                call.done_inner()
            }
            _ => {
                err = client.codec.read_response_body(call.reply)
                if err != nil {
                    call.error = errors::new("reading body " + err.error())
                }
                call.done_inner()
            }
        }
    }
    client.req_mutex.lock()
    client.mutex.lock()
    client.shutdown = true
    let closing = client.closing
    if err == io::eof {
        if closing {
            err = err_shutdown
        } else {
            err = io::err_unexpected_eof
        }
    }
    for call in client.pending.values() {
        call.error = err
        call.done_inner()
    }
    client.mutex.unlock()
    client.req_mutex.unlock()
    if debug_log and err != io::eof and not closing {
        log::println("rpc: client protocol error:", err)
    }
}

function (call: &Call).done_inner() {
    wait race {
        call.done.send(call) => {
        }
        _ => {
            if debug_log {
                log::println("rpc: discarding Call reply due to insufficient Done chan capacity")
            }
        }
    }
}

// new_client returns a new `Client` to handle requests to the
// set of services at the other end of the connection.
// It adds a buffer to the write side of the connection so
// the header and payload are sent as a unit.
// The read and write halves of the connection are serialized independently,
// so no interlocking is required. However each half may be accessed
// concurrently so the implementation of conn should protect against
// concurrent reads or concurrent writes.
export function new_client(conn: io::ReadWriteCloser) -> &Client {
    let enc_buf = bufio::new_writer(conn)
    let client = &GobClientCodec { rwc: conn, dec: gob::new_decoder(conn), enc: gob::new_encoder(enc_buf), enc_buf: enc_buf }
    return new_client_with_codec(client)
}

// new_client_with_codec is like `new_client` but uses the specified
// codec to encode requests and decode responses.
export function new_client_with_codec(codec: ClientCodec) -> &Client {
    let mutable client = &Client { codec: codec, pending: ({uint64: &Call})::new() }
    concurrently { client.input() }
    return client
}

struct GobClientCodec {
    rwc: io::ReadWriteCloser,
    dec: &gob::Decoder,
    enc: &gob::Encoder,
    enc_buf: &bufio::Writer,
}

export function (mutable c: &GobClientCodec).write_request(r: &Request, body: any) -> Error {
    let mutable err: Error = nil
    {
        err = c.enc.encode(r)
        if err != nil {
            return err
        }
    }
    {
        err = c.enc.encode(body)
        if err != nil {
            return err
        }
    }
    return c.enc_buf.flush()
}

export function (mutable c: &GobClientCodec).read_response_header(r: &Response) -> Error {
    return c.dec.decode(r)
}

export function (mutable c: &GobClientCodec).read_response_body(body: any) -> Error {
    return c.dec.decode(body)
}

export function (c: &GobClientCodec).close() -> Error {
    return c.rwc.close()
}

// dial_http connects to an HTTP RPC server at the specified network address
// listening on the default HTTP RPC path.
export function dial_http(network: string, address: string) -> (&Client, Error) {
    return dial_http_path(network, address, DEFAULT_RPC_PATH)
}

// dial_http_path connects to an HTTP RPC server
// at the specified network address and path.
export function dial_http_path(network: string, address: string, path: string) -> (&Client, Error) {
    let (conn, mutable err) = net::dial(network, address)
    if err != nil {
        return (nil, err)
    }
    io::write_string(conn, "CONNECT " + path + " HTTP/1.0\n\n")
    let mutable resp: &http::Response = nil
    (resp, err) = http::read_response(bufio::new_reader(conn), &http::Request { method: "CONNECT" })
    if err == nil and resp.status == connected {
        return (new_client(conn), nil)
    }
    if err == nil {
        err = errors::new("unexpected HTTP response: " + resp.status)
    }
    conn.close()
    return (nil, &net::OpError { op: "dial-http", net: network + " " + address, addr: nil, err: err })
}

// dial connects to an RPC server at the specified network address.
export function dial(network: string, address: string) -> (&Client, Error) {
    let (conn, err) = net::dial(network, address)
    if err != nil {
        return (nil, err)
    }
    return (new_client(conn), nil)
}

// Client.close calls the underlying codec's Close method. If the connection is already
// shutting down, `err_shutdown` is returned.
export function (mutable client: &Client).close() -> Error {
    client.mutex.lock()
    if client.closing {
        client.mutex.unlock()
        return err_shutdown
    }
    client.closing = true
    client.mutex.unlock()
    return client.codec.close()
}

// Client.go invokes the function asynchronously. It returns the `Call` structure representing
// the invocation. The done channel will signal when the call is complete by returning
// the same Call object. If done is nil, Go will allocate a new channel.
// If non-nil, done must be buffered or Go will deliberately crash.
export function (mutable client: &Client).go(service_method: string, args: any, reply: any, mutable done: Channel<&Call>) -> &Call {
    let mutable call = &Call {}
    call.service_method = service_method
    call.args = args
    call.reply = reply
    if done == nil {
        done = Channel<&Call>::new(10)
    } else {
        if done.capacity() == 0 {
            log::panic("rpc: done channel is unbuffered")
        }
    }
    call.done = done
    client.send(call)
    return call
}

// Client.call invokes the named function, waits for it to complete, and returns its error status.
export function (mutable client: &Client).call(service_method: string, args: any, reply: any) -> Error {
    let call = client.go(service_method, args, reply, Channel<&Call>::new(1)).done.receive()
    return call.error
}
