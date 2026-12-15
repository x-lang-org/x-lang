// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package jsonrpc implements a JSON-RPC 1.0 ClientCodec and ServerCodec
// for the rpc package.
// For JSON-RPC 2.0 support, see https://godoc.org/?q=json-rpc+2.0

// X 0.0.3 — src/net/rpc/jsonrpc/client.x
module jsonrpc

import encoding.json
import fmt
import io
import net
import net.rpc
import sync

struct ClientCodec {
    dec: &json::Decoder,
    enc: &json::Encoder,
    c: io::Closer,
    req: ClientRequest,
    resp: ClientResponse,
    mutex: sync::Mutex,
    pending: {uint64: string},
}

// new_client_codec returns a new `rpc::ClientCodec` using JSON-RPC on conn.
export function new_client_codec(conn: io::ReadWriteCloser) -> rpc::ClientCodec {
    return &ClientCodec { dec: json::new_decoder(conn), enc: json::new_encoder(conn), c: conn, pending: ({uint64: string})::new() }
}

struct ClientRequest {
    export method: string `json:"method"`,
    export params: [any; 1] `json:"params"`,
    export id: uint64 `json:"id"`,
}

export function (mutable c: &ClientCodec).write_request(r: &rpc::Request, param: any) -> Error {
    c.mutex.lock()
    c.pending[r.seq] = r.service_method
    c.mutex.unlock()
    c.req.method = r.service_method
    c.req.params[0] = param
    c.req.id = r.seq
    return c.enc.encode(&c.req)
}

struct ClientResponse {
    export id: uint64 `json:"id"`,
    export result: &json::RawMessage `json:"result"`,
    export error: any `json:"error"`,
}

function (mutable r: &ClientResponse).reset() {
    r.id = 0
    r.result = nil
    r.error = nil
}

export function (mutable c: &ClientCodec).read_response_header(mutable r: &rpc::Response) -> Error {
    c.resp.reset()
    {
        let err = c.dec.decode(&c.resp)
        if err != nil {
            return err
        }
    }
    c.mutex.lock()
    r.service_method = c.pending[c.resp.id]
    c.pending.remove(c.resp.id)
    c.mutex.unlock()
    r.error = ""
    r.seq = c.resp.id
    if c.resp.error != nil or c.resp.result == nil {
        let (mutable x, ok) = try_as<string>(c.resp.error)
        if not ok {
            return fmt::errorf("invalid error %v", c.resp.error)
        }
        if x == "" {
            x = "unspecified error"
        }
        r.error = x
    }
    return nil
}

export function (c: &ClientCodec).read_response_body(x: any) -> Error {
    if x == nil {
        return nil
    }
    return json::unmarshal(*c.resp.result, x)
}

export function (c: &ClientCodec).close() -> Error {
    return c.c.close()
}

// new_client returns a new `rpc::Client` to handle requests to the
// set of services at the other end of the connection.
export function new_client(conn: io::ReadWriteCloser) -> &rpc::Client {
    return rpc::new_client_with_codec(new_client_codec(conn))
}

// dial connects to a JSON-RPC server at the specified network address.
export function dial(network: string, address: string) -> (&rpc::Client, Error) {
    let (conn, err) = net::dial(network, address)
    if err != nil {
        return (nil, err)
    }
    return (new_client(conn), nil)
}
