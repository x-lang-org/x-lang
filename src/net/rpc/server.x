// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// 
// Package rpc provides access to the exported methods of an object across a
// network or other I/O connection.
// 
// The net/rpc package is frozen and is not accepting new features.
// 
// A server registers an object, making it visible
// as a service with the name of the type of the object.  After registration, exported
// methods of the object will be accessible remotely.  A server may register multiple
// objects (services) of different types but it is an error to register multiple
// objects of the same type.
// 
// Only methods that satisfy these criteria will be made available for remote access;
// other methods will be ignored:
// 
// - the method's type is exported.
// - the method is exported.
// - the method has two arguments, both exported (or builtin) types.
// - the method's second argument is a pointer.
// - the method has return type error.
// 
// In effect, the method must look schematically like
// 
// func (t *T) MethodName(argType T1, replyType *T2) error
// 
// where T1 and T2 can be marshaled by encoding/gob.
// These requirements apply even if a different codec is used.
// (In the future, these requirements may soften for custom codecs.)
// 
// The method's first argument represents the arguments provided by the caller; the
// second argument represents the result parameters to be returned to the caller.
// The method's return value, if non-nil, is passed back as a string that the client
// sees as if created by [errors.New].  If an error is returned, the reply parameter
// will not be sent back to the client.
// 
// The server may handle requests on a single connection by calling [ServeConn].  More
// typically it will create a network listener and call [Accept] or, for an HTTP
// listener, [HandleHTTP] and [http.Serve].
// 
// A client wishing to use the service establishes a connection and then invokes
// [NewClient] on the connection.  The convenience function [Dial] ([DialHTTP]) performs
// both steps for a raw network connection (an HTTP connection).  The resulting
// [Client] object has two methods, [Call] and Go, that specify the service and method to
// call, a pointer containing the arguments, and a pointer to receive the result
// parameters.
// 
// The Call method waits for the remote call to complete while the Go method
// launches the call asynchronously and signals completion using the Call
// structure's Done channel.
// 
// Unless an explicit codec is set up, package [encoding/gob] is used to
// transport the data.
// 
// Here is a simple example.  A server wishes to export an object of type Arith:
// 
// package server
// 
// import "errors"
// 
// type Args struct {
// A, B int
// }
// 
// type Quotient struct {
// Quo, Rem int
// }
// 
// type Arith int
// 
// func (t *Arith) Multiply(args *Args, reply *int) error {
// *reply = args.A * args.B
// return nil
// }
// 
// func (t *Arith) Divide(args *Args, quo *Quotient) error {
// if args.B == 0 {
// return errors.New("divide by zero")
// }
// quo.Quo = args.A / args.B
// quo.Rem = args.A % args.B
// return nil
// }
// 
// The server calls (for HTTP service):
// 
// arith := new(Arith)
// rpc.Register(arith)
// rpc.HandleHTTP()
// l, err := net.Listen("tcp", ":1234")
// if err != nil {
// log.Fatal("listen error:", err)
// }
// go http.Serve(l, nil)
// 
// At this point, clients can see a service "Arith" with methods "Arith.Multiply" and
// "Arith.Divide".  To invoke one, a client first dials the server:
// 
// client, err := rpc.DialHTTP("tcp", serverAddress + ":1234")
// if err != nil {
// log.Fatal("dialing:", err)
// }
// 
// Then it can make a remote call:
// 
// // Synchronous call
// args := &server.Args{7,8}
// var reply int
// err = client.Call("Arith.Multiply", args, &reply)
// if err != nil {
// log.Fatal("arith error:", err)
// }
// fmt.Printf("Arith: %d*%d=%d", args.A, args.B, reply)
// 
// or
// 
// // Asynchronous call
// quotient := new(Quotient)
// divCall := client.Go("Arith.Divide", args, quotient, nil)
// replyCall := <-divCall.Done	// will be equal to divCall
// // check errors, print, etc.
// 
// A server implementation will often provide a simple, type-safe wrapper for the
// client.
// 

// Translated from go1.27.5 src/net/rpc/server.go
module rpc

import bufio
import encoding.gob
import errors
import go.token
import io
import log
import net
import net.http
import reflect
import strings
import sync

// Defaults used by HandleHTTP
export const DEFAULT_RPC_PATH = "/_goRPC_"

export const DEFAULT_DEBUG_PATH = "/debug/rpc"

// Precompute the reflect type for error.
let type_of_error = reflect::type_for<Error>()

struct MethodType {
    export mutex: sync::Mutex,
    method: reflect::Method,
    export arg_type: reflect::Type,
    export reply_type: reflect::Type,
    num_calls_field: uint,
}

export function (self_recv: &MethodType).lock() {
    self_recv.mutex.lock()
}

export function (self_recv: &MethodType).try_lock() -> boolean {
    return self_recv.mutex.try_lock()
}

export function (self_recv: &MethodType).unlock() {
    self_recv.mutex.unlock()
}

struct Service {
    name: string,
    rcvr: reflect::Value,
    typ: reflect::Type,
    method: {string: &MethodType},
}

// Request is a header written before every RPC call. It is used internally
// but documented here as an aid to debugging, such as when analyzing
// network traffic.
export struct Request {
    export service_method: string,
    export seq: uint64,
    next: &Request,
}

// Response is a header written before every RPC return. It is used internally
// but documented here as an aid to debugging, such as when analyzing
// network traffic.
export struct Response {
    export service_method: string,
    export seq: uint64,
    export error: string,
    next: &Response,
}

// Server represents an RPC Server.
export struct Server {
    service_map: sync::Map,
    req_lock: sync::Mutex,
    free_req: &Request,
    resp_lock: sync::Mutex,
    free_resp: &Response,
}

// new_server returns a new `Server`.
export function new_server() -> &Server {
    return &Server {}
}

// default_server is the default instance of `&Server`.
export let mutable default_server = new_server()

// is_exported_or_builtin_type reports whether t is an exported or builtin type
function is_exported_or_builtin_type(mutable t: reflect::Type) -> boolean {
    while t.kind() == reflect::POINTER {
        t = t.elem()
    }
    return token::is_exported(t.name()) or t.pkg_path() == ""
}

// Server.register publishes in the server the set of methods of the
// receiver value that satisfy the following conditions:
// - exported method of exported type
// - two arguments, both of exported type
// - the second argument is a pointer
// - one return value, of type error
// It returns an error if the receiver is not an exported type or has
// no suitable methods. It also logs the error using package log.
// The client accesses each method using a string of the form "Type.Method",
// where Type is the receiver's concrete type.
export function (mutable server: &Server).register(rcvr: any) -> Error {
    return server.register_inner(rcvr, "", false)
}

// Server.register_name is like `register` but uses the provided name for the type
// instead of the receiver's concrete type.
export function (mutable server: &Server).register_name(name: string, rcvr: any) -> Error {
    return server.register_inner(rcvr, name, true)
}

// LOG_REGISTER_ERROR specifies whether to log problems during method registration.
// To debug registration, recompile the package with this set to true.
const LOG_REGISTER_ERROR = false

function (mutable server: &Server).register_inner(rcvr: any, name: string, use_name: boolean) -> Error {
    let mutable s = &Service {}
    s.typ = reflect::type_of(rcvr)
    s.rcvr = reflect::value_of(rcvr)
    let mutable sname = name
    if not use_name {
        sname = reflect::indirect(s.rcvr).type().name()
    }
    if sname == "" {
        let s = "rpc.Register: no service name for type " + s.typ.string()
        log::print(s)
        return errors::new(s)
    }
    if not use_name and not token::is_exported(sname) {
        let s = "rpc.Register: type " + sname + " is not exported"
        log::print(s)
        return errors::new(s)
    }
    s.name = sname
    s.method = suitable_methods(s.typ, LOG_REGISTER_ERROR)
    if s.method.length() == 0 {
        let mutable str = ""
        let method = suitable_methods(reflect::pointer_to(s.typ), false)
        if method.length() != 0 {
            str = "rpc.Register: type " + sname + " has no exported methods of suitable type (hint: pass a pointer to value of that type)"
        } else {
            str = "rpc.Register: type " + sname + " has no exported methods of suitable type"
        }
        log::print(str)
        return errors::new(str)
    }
    {
        let (_, dup) = server.service_map.load_or_store(sname, s)
        if dup {
            return errors::new("rpc: service already defined: " + sname)
        }
    }
    return nil
}

// suitable_methods returns suitable Rpc methods of typ. It will log
// errors if logErr is true.
function suitable_methods(typ: reflect::Type, log_err: boolean) -> {string: &MethodType} {
    let mutable methods = ({string: &MethodType})::new()
    {
        let mutable m = 0
        while m < typ.num_method() {
            let method = typ.method(m)
            let mtype = method.type
            let mname = method.name
            if not method.is_exported() {
                m += 1
                continue
            }
            if mtype.num_in() != 3 {
                if log_err {
                    log::printf("rpc.Register: method %q has %d input parameters; needs exactly three\n", mname, mtype.num_in())
                }
                m += 1
                continue
            }
            let arg_type = mtype.in(1)
            if not is_exported_or_builtin_type(arg_type) {
                if log_err {
                    log::printf("rpc.Register: argument type of method %q is not exported: %q\n", mname, arg_type)
                }
                m += 1
                continue
            }
            let reply_type = mtype.in(2)
            if reply_type.kind() != reflect::POINTER {
                if log_err {
                    log::printf("rpc.Register: reply type of method %q is not a pointer: %q\n", mname, reply_type)
                }
                m += 1
                continue
            }
            if not is_exported_or_builtin_type(reply_type) {
                if log_err {
                    log::printf("rpc.Register: reply type of method %q is not exported: %q\n", mname, reply_type)
                }
                m += 1
                continue
            }
            if mtype.num_out() != 1 {
                if log_err {
                    log::printf("rpc.Register: method %q has %d output parameters; needs exactly one\n", mname, mtype.num_out())
                }
                m += 1
                continue
            }
            {
                let return_type = mtype.out(0)
                if return_type != type_of_error {
                    if log_err {
                        log::printf("rpc.Register: return type of method %q is %q, must be error\n", mname, return_type)
                    }
                    m += 1
                    continue
                }
            }
            methods[mname] = &MethodType { method: method, arg_type: arg_type, reply_type: reply_type }
            m += 1
        }
    }
    return methods
}

// A value sent as a placeholder for the server's response value when the server
// receives an invalid request. It is never decoded by the client since the Response
// contains an error when it is used.
let invalid_request = struct {}

function (mutable server: &Server).send_response(mutable sending: &sync::Mutex, req: &Request, mutable reply: any, codec: ServerCodec, errmsg: string) {
    let mutable resp = server.get_response()
    resp.service_method = req.service_method
    if errmsg != "" {
        resp.error = errmsg
        reply = invalid_request
    }
    resp.seq = req.seq
    sending.lock()
    let err = codec.write_response(resp, reply)
    if debug_log and err != nil {
        log::println("rpc: writing response:", err)
    }
    sending.unlock()
    server.free_response(resp)
}

export function (mutable m: &MethodType).num_calls() -> uint {
    let mutable n: uint = 0
    m.mutex.lock()
    n = m.num_calls_field
    m.mutex.unlock()
    return n
}

function (s: &Service).call(mutable server: &Server, sending: &sync::Mutex, mutable wg: &sync::WaitGroup, mutable mtype: &MethodType, req: &Request, argv: reflect::Value, replyv: reflect::Value, codec: ServerCodec) {
    if wg != nil {
        defer wg.done()
    }
    mtype.mutex.lock()
    mtype.num_calls_field += 1
    mtype.mutex.unlock()
    let func_val = mtype.method.func
    let return_values = func_val.call([s.rcvr, argv, replyv])
    let err_inter = return_values[0].interface()
    let mutable errmsg = ""
    if err_inter != nil {
        errmsg = (assert_as<Error>(err_inter)).error()
    }
    server.send_response(sending, req, replyv.interface(), codec, errmsg)
    server.free_request(req)
}

struct GobServerCodec {
    rwc: io::ReadWriteCloser,
    dec: &gob::Decoder,
    enc: &gob::Encoder,
    enc_buf: &bufio::Writer,
    closed: boolean,
}

export function (mutable c: &GobServerCodec).read_request_header(r: &Request) -> Error {
    return c.dec.decode(r)
}

export function (mutable c: &GobServerCodec).read_request_body(body: any) -> Error {
    return c.dec.decode(body)
}

export function (mutable c: &GobServerCodec).write_response(r: &Response, body: any) -> Error {
    let mutable err: Error = nil
    {
        err = c.enc.encode(r)
        if err != nil {
            if c.enc_buf.flush() == nil {
                log::println("rpc: gob error encoding response:", err)
                c.close()
            }
            return err
        }
    }
    {
        err = c.enc.encode(body)
        if err != nil {
            if c.enc_buf.flush() == nil {
                log::println("rpc: gob error encoding body:", err)
                c.close()
            }
            return err
        }
    }
    return c.enc_buf.flush()
}

export function (mutable c: &GobServerCodec).close() -> Error {
    if c.closed {
        return nil
    }
    c.closed = true
    return c.rwc.close()
}

// Server.serve_conn runs the server on a single connection.
// ServeConn blocks, serving the connection until the client hangs up.
// The caller typically invokes ServeConn in a go statement.
// ServeConn uses the gob wire format (see package gob) on the
// connection. To use an alternate codec, use `serve_codec`.
// See `new_client`'s comment for information about concurrent access.
export function (mutable server: &Server).serve_conn(conn: io::ReadWriteCloser) {
    let buf = bufio::new_writer(conn)
    let srv = &GobServerCodec { rwc: conn, dec: gob::new_decoder(conn), enc: gob::new_encoder(buf), enc_buf: buf }
    server.serve_codec(srv)
}

// Server.serve_codec is like `serve_conn` but uses the specified codec to
// decode requests and encode responses.
export function (mutable server: &Server).serve_codec(codec: ServerCodec) {
    let sending = &sync::Mutex {}
    let mutable wg = &sync::WaitGroup {}
    loop {
        let (mutable service, mtype, req, argv, replyv, keep_reading, err) = server.read_request(codec)
        if err != nil {
            if debug_log and err != io::eof {
                log::println("rpc:", err)
            }
            if not keep_reading {
                break
            }
            if req != nil {
                server.send_response(sending, req, invalid_request, codec, err.error())
                server.free_request(req)
            }
            continue
        }
        wg.add(1)
        concurrently { service.call(server, sending, wg, mtype, req, argv, replyv, codec) }
    }
    wg.wait()
    codec.close()
}

// Server.serve_request is like `serve_codec` but synchronously serves a single request.
// It does not close the codec upon completion.
export function (mutable server: &Server).serve_request(codec: ServerCodec) -> Error {
    let sending = &sync::Mutex {}
    let (mutable service, mtype, req, argv, replyv, keep_reading, err) = server.read_request(codec)
    if err != nil {
        if not keep_reading {
            return err
        }
        if req != nil {
            server.send_response(sending, req, invalid_request, codec, err.error())
            server.free_request(req)
        }
        return err
    }
    service.call(server, sending, nil, mtype, req, argv, replyv, codec)
    return nil
}

function (mutable server: &Server).get_request() -> &Request {
    server.req_lock.lock()
    let mutable req = server.free_req
    if req == nil {
        req = &Request {}
    } else {
        server.free_req = req.next
        *req = Request {}
    }
    server.req_lock.unlock()
    return req
}

function (mutable server: &Server).free_request(mutable req: &Request) {
    server.req_lock.lock()
    req.next = server.free_req
    server.free_req = req
    server.req_lock.unlock()
}

function (mutable server: &Server).get_response() -> &Response {
    server.resp_lock.lock()
    let mutable resp = server.free_resp
    if resp == nil {
        resp = &Response {}
    } else {
        server.free_resp = resp.next
        *resp = Response {}
    }
    server.resp_lock.unlock()
    return resp
}

function (mutable server: &Server).free_response(mutable resp: &Response) {
    server.resp_lock.lock()
    resp.next = server.free_resp
    server.free_resp = resp
    server.resp_lock.unlock()
}

function (mutable server: &Server).read_request(codec: ServerCodec) -> (&Service, &MethodType, &Request, reflect::Value, reflect::Value, boolean, Error) {
    let mutable service: &Service = nil
    let mutable mtype: &MethodType = nil
    let mutable req: &Request = nil
    let mutable argv = reflect::Value {}
    let mutable replyv = reflect::Value {}
    let mutable keep_reading: boolean = false
    let mutable err: Error = nil
    (service, mtype, req, keep_reading, err) = server.read_request_header(codec)
    if err != nil {
        if not keep_reading {
            return (service, mtype, req, argv, replyv, keep_reading, err)
        }
        codec.read_request_body(nil)
        return (service, mtype, req, argv, replyv, keep_reading, err)
    }
    let mutable arg_is_value = false
    if mtype.arg_type.kind() == reflect::POINTER {
        argv = reflect::new(mtype.arg_type.elem())
    } else {
        argv = reflect::new(mtype.arg_type)
        arg_is_value = true
    }
    {
        err = codec.read_request_body(argv.interface())
        if err != nil {
            return (service, mtype, req, argv, replyv, keep_reading, err)
        }
    }
    if arg_is_value {
        argv = argv.elem()
    }
    replyv = reflect::new(mtype.reply_type.elem())
    when mtype.reply_type.elem().kind() is {
        reflect::MAP => {
            replyv.elem().set(reflect::make_map(mtype.reply_type.elem()))
        }
        reflect::SLICE => {
            replyv.elem().set(reflect::make_slice(mtype.reply_type.elem(), 0, 0))
        }
    }
    return (service, mtype, req, argv, replyv, keep_reading, err)
}

function (mutable server: &Server).read_request_header(codec: ServerCodec) -> (&Service, &MethodType, &Request, boolean, Error) {
    let mutable svc: &Service = nil
    let mutable mtype: &MethodType = nil
    let mutable req: &Request = nil
    let mutable keep_reading: boolean = false
    let mutable err: Error = nil
    req = server.get_request()
    err = codec.read_request_header(req)
    if err != nil {
        req = nil
        if err == io::eof or err == io::err_unexpected_eof {
            return (svc, mtype, req, keep_reading, err)
        }
        err = errors::new("rpc: server cannot decode request: " + err.error())
        return (svc, mtype, req, keep_reading, err)
    }
    keep_reading = true
    let dot = strings::last_index(req.service_method, ".")
    if dot < 0 {
        err = errors::new("rpc: service/method request ill-formed: " + req.service_method)
        return (svc, mtype, req, keep_reading, err)
    }
    let service_name = req.service_method[..<dot]
    let method_name = req.service_method[dot + 1..]
    let (svci, ok) = server.service_map.load(service_name)
    if not ok {
        err = errors::new("rpc: can't find service " + req.service_method)
        return (svc, mtype, req, keep_reading, err)
    }
    svc = assert_as<&Service>(svci)
    mtype = svc.method[method_name]
    if mtype == nil {
        err = errors::new("rpc: can't find method " + req.service_method)
    }
    return (svc, mtype, req, keep_reading, err)
}

// Server.accept accepts connections on the listener and serves requests
// for each incoming connection. Accept blocks until the listener
// returns a non-nil error. The caller typically invokes Accept in a
// go statement.
export function (mutable server: &Server).accept(lis: net::Listener) {
    loop {
        let (conn, err) = lis.accept()
        if err != nil {
            log::print("rpc.Serve: accept:", err.error())
            return
        }
        concurrently { server.serve_conn(conn) }
    }
}

// register publishes the receiver's methods in the `default_server`.
export function register(rcvr: any) -> Error {
    return default_server.register(rcvr)
}

// register_name is like `register` but uses the provided name for the type
// instead of the receiver's concrete type.
export function register_name(name: string, rcvr: any) -> Error {
    return default_server.register_name(name, rcvr)
}

// A ServerCodec implements reading of RPC requests and writing of
// RPC responses for the server side of an RPC session.
// The server calls `ServerCodec.read_request_header` and `ServerCodec.read_request_body` in pairs
// to read requests from the connection, and it calls `ServerCodec.write_response` to
// write a response back. The server calls `ServerCodec.close` when finished with the
// connection. ReadRequestBody may be called with a nil
// argument to force the body of the request to be read and discarded.
// See `new_client`'s comment for information about concurrent access.
export interface ServerCodec {
    function read_request_header(_: &Request) -> Error
    function read_request_body(_: any) -> Error
    function write_response(_: &Response, _: any) -> Error
    function close() -> Error
}

// serve_conn runs the `default_server` on a single connection.
// ServeConn blocks, serving the connection until the client hangs up.
// The caller typically invokes ServeConn in a go statement.
// ServeConn uses the gob wire format (see package gob) on the
// connection. To use an alternate codec, use `serve_codec`.
// See `new_client`'s comment for information about concurrent access.
export function serve_conn(conn: io::ReadWriteCloser) {
    default_server.serve_conn(conn)
}

// serve_codec is like `serve_conn` but uses the specified codec to
// decode requests and encode responses.
export function serve_codec(codec: ServerCodec) {
    default_server.serve_codec(codec)
}

// serve_request is like `serve_codec` but synchronously serves a single request.
// It does not close the codec upon completion.
export function serve_request(codec: ServerCodec) -> Error {
    return default_server.serve_request(codec)
}

// accept accepts connections on the listener and serves requests
// to `default_server` for each incoming connection.
// Accept blocks; the caller typically invokes it in a go statement.
export function accept(lis: net::Listener) {
    default_server.accept(lis)
}

// Can connect to RPC service using HTTP CONNECT to rpcPath.
let connected = "200 Connected to Go RPC"

// Server.serve_http implements an `http::Handler` that answers RPC requests.
export function (mutable server: &Server).serve_http(w: http::ResponseWriter, req: &http::Request) {
    if req.method != "CONNECT" {
        w.header().set("Content-Type", "text/plain; charset=utf-8")
        w.write_header(http::STATUS_METHOD_NOT_ALLOWED)
        io::write_string(w, "405 must CONNECT\n")
        return
    }
    let (conn, _, err) = (assert_as<http::Hijacker>(w)).hijack()
    if err != nil {
        log::print("rpc hijacking ", req.remote_addr, ": ", err.error())
        return
    }
    io::write_string(conn, "HTTP/1.0 " + connected + "\n\n")
    server.serve_conn(conn)
}

// Server.handle_http registers an HTTP handler for RPC messages on rpcPath,
// and a debugging handler on debugPath.
// It is still necessary to invoke [http.Serve](), typically in a go statement.
export function (server: &Server).handle_http(rpc_path: string, debug_path: string) {
    http::handle(rpc_path, server)
    http::handle(debug_path, DebugHTTP { server: server })
}

// handle_http registers an HTTP handler for RPC messages to `default_server`
// on `DEFAULT_RPC_PATH` and a debugging handler on `DEFAULT_DEBUG_PATH`.
// It is still necessary to invoke [http.Serve](), typically in a go statement.
export function handle_http() {
    default_server.handle_http(DEFAULT_RPC_PATH, DEFAULT_DEBUG_PATH)
}
