// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/rpc/debug.go
module rpc

import fmt
import html.template
import net.http
import slices
import strings
import io
import net
import reflect
import sync

const DEBUG_TEXT = "<html>\n\t<body>\n\t<title>Services</title>\n\t{{range .}}\n\t<hr>\n\tService {{.Name}}\n\t<hr>\n\t\t<table>\n\t\t<th align=center>Method</th><th align=center>Calls</th>\n\t\t{{range .Method}}\n\t\t\t<tr>\n\t\t\t<td align=left font=fixed>{{.Name}}({{.Type.ArgType}}, {{.Type.ReplyType}}) error</td>\n\t\t\t<td align=center>{{.Type.NumCalls}}</td>\n\t\t\t</tr>\n\t\t{{end}}\n\t\t</table>\n\t{{end}}\n\t</body>\n\t</html>"

let mutable debug = template::must(template::new("RPC debug").parse(DEBUG_TEXT))

// If set, print log statements for internal and I/O errors.
let debug_log = false

struct DebugMethod {
    export type: &MethodType,
    export name: string,
}

type MethodArray = [DebugMethod]

struct DebugService {
    export service: &Service,
    export name: string,
    export method: [DebugMethod],
}

type ServiceArray = [DebugService]

export function (s: ServiceArray).len() -> integer {
    return s.length()
}

export function (s: ServiceArray).less(i: integer, j: integer) -> boolean {
    return s[i].name < s[j].name
}

export function (mutable s: ServiceArray).swap(i: integer, j: integer) {
    (s[i], s[j]) = (s[j], s[i])
}

export function (m: MethodArray).len() -> integer {
    return m.length()
}

export function (m: MethodArray).less(i: integer, j: integer) -> boolean {
    return m[i].name < m[j].name
}

export function (mutable m: MethodArray).swap(i: integer, j: integer) {
    (m[i], m[j]) = (m[j], m[i])
}

struct DebugHTTP {
    export server: &Server,
}

export function (self_recv: DebugHTTP).accept(lis: net::Listener) {
    self_recv.server.accept(lis)
}

export function (self_recv: DebugHTTP).handle_http(rpc_path: string, debug_path: string) {
    self_recv.server.handle_http(rpc_path, debug_path)
}

export function (self_recv: DebugHTTP).register(rcvr: any) -> Error {
    return self_recv.server.register(rcvr)
}

export function (self_recv: DebugHTTP).register_name(name: string, rcvr: any) -> Error {
    return self_recv.server.register_name(name, rcvr)
}

export function (self_recv: DebugHTTP).serve_codec(codec: ServerCodec) {
    self_recv.server.serve_codec(codec)
}

export function (self_recv: DebugHTTP).serve_conn(conn: io::ReadWriteCloser) {
    self_recv.server.serve_conn(conn)
}

export function (self_recv: DebugHTTP).serve_request(codec: ServerCodec) -> Error {
    return self_recv.server.serve_request(codec)
}

function (self_recv: DebugHTTP).free_request(req: &Request) {
    self_recv.server.free_request(req)
}

function (self_recv: DebugHTTP).free_response(resp: &Response) {
    self_recv.server.free_response(resp)
}

function (self_recv: DebugHTTP).get_request() -> &Request {
    return self_recv.server.get_request()
}

function (self_recv: DebugHTTP).get_response() -> &Response {
    return self_recv.server.get_response()
}

function (self_recv: DebugHTTP).read_request(codec: ServerCodec) -> (&Service, &MethodType, &Request, reflect::Value, reflect::Value, boolean, Error) {
    return self_recv.server.read_request(codec)
}

function (self_recv: DebugHTTP).read_request_header(codec: ServerCodec) -> (&Service, &MethodType, &Request, boolean, Error) {
    return self_recv.server.read_request_header(codec)
}

function (self_recv: DebugHTTP).register_inner(rcvr: any, name: string, use_name: boolean) -> Error {
    return self_recv.server.register_inner(rcvr, name, use_name)
}

function (self_recv: DebugHTTP).send_response(sending: &sync::Mutex, req: &Request, reply: any, codec: ServerCodec, errmsg: string) {
    self_recv.server.send_response(sending, req, reply, codec, errmsg)
}

// Runs at /debug/rpc
export function (mutable server: DebugHTTP).serve_http(w: http::ResponseWriter, req: &http::Request) {
    let mutable services: ServiceArray = nil
    server.server.service_map.range(function(snamei: any, svci: any) -> boolean {
        let svc = assert_as<&Service>(svci)
        let mutable ds = DebugService { service: svc, name: assert_as<string>(snamei), method: ([DebugMethod])::with_capacity(svc.method.length()) }
        for (mname, method) in svc.method {
            ds.method = ds.method.appending(DebugMethod { type: method, name: mname })
        }
        slices::sort_func(ds.method, function(a: DebugMethod, b: DebugMethod) -> integer {
            return strings::compare(a.name, b.name)
        })
        services = services.appending(ds)
        return true
    })
    slices::sort_func(services, function(a: DebugService, b: DebugService) -> integer {
        return strings::compare(a.name, b.name)
    })
    let err = debug.execute(w, services)
    if err != nil {
        fmt::fprintln(w, "rpc: error executing template:", err.error())
    }
}
