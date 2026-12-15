// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/net/rpc/jsonrpc/server.x
module jsonrpc

import encoding.json
import errors
import io
import net.rpc
import sync

let err_missing_params = errors::new("jsonrpc: request body missing params")

struct ServerCodec {
    dec: &json::Decoder,
    enc: &json::Encoder,
    c: io::Closer,
    req: ServerRequest,
    mutex: sync::Mutex,
    seq: uint64,
    pending: {uint64: &json::RawMessage},
}

// new_server_codec returns a new `rpc::ServerCodec` using JSON-RPC on conn.
export function new_server_codec(conn: io::ReadWriteCloser) -> rpc::ServerCodec {
    return &ServerCodec {
        dec: json::new_decoder(conn),
        enc: json::new_encoder(conn),
        c: conn,
        pending: ({uint64: &json::RawMessage})::new(),
    }
}

struct ServerRequest {
    export method: string `json:"method"`,
    export params: &json::RawMessage `json:"params"`,
    export id: &json::RawMessage `json:"id"`,
}

function (mutable r: &ServerRequest).reset() {
    r.method = ""
    r.params = nil
    r.id = nil
}

struct ServerResponse {
    export id: &json::RawMessage `json:"id"`,
    export result: any `json:"result"`,
    export error: any `json:"error"`,
}

export function (mutable c: &ServerCodec).read_request_header(mutable r: &rpc::Request) -> Error {
    c.req.reset()
    {
        let err = c.dec.decode(&c.req)
        if err != nil {
            return err
        }
    }
    r.service_method = c.req.method
    c.mutex.lock()
    c.seq += 1
    c.pending[c.seq] = c.req.id
    c.req.id = nil
    r.seq = c.seq
    c.mutex.unlock()
    return nil
}

export function (c: &ServerCodec).read_request_body(x: any) -> Error {
    if x == nil {
        return nil
    }
    if c.req.params == nil {
        return err_missing_params
    }
    let mutable params: [any; 1] = ([any; 1])::zero()
    params[0] = x
    return json::unmarshal(*c.req.params, &params)
}

let mutable null = "null" as [byte] as json::RawMessage

export function (mutable c: &ServerCodec).write_response(r: &rpc::Response, x: any) -> Error {
    c.mutex.lock()
    let (mutable b, ok) = c.pending[r.seq]
    if not ok {
        c.mutex.unlock()
        return errors::new("invalid sequence number in response")
    }
    c.pending.remove(r.seq)
    c.mutex.unlock()
    if b == nil {
        b = &null
    }
    let mutable resp = ServerResponse { id: b }
    if r.error == "" {
        resp.result = x
    } else {
        resp.error = r.error
    }
    return c.enc.encode(resp)
}

export function (c: &ServerCodec).close() -> Error {
    return c.c.close()
}

// serve_conn runs the JSON-RPC server on a single connection.
// ServeConn blocks, serving the connection until the client hangs up.
// The caller typically invokes ServeConn in a go statement.
export function serve_conn(conn: io::ReadWriteCloser) {
    rpc::serve_codec(new_server_codec(conn))
}
