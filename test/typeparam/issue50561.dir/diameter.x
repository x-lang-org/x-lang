// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue50561.dir/diameter.x
module diameter

export interface Runnable {
    function run()
}

// RunnableFunc is converter which converts function to Runnable interface
export type RunnableFunc = () -> unit

// RunnableFunc.run is Runnable.Run
export function (r: RunnableFunc).run() {
    r()
}

export interface Executor {
    function execute_unsafe(runnable: Runnable)
}

export interface Promise<T> {
    function future() -> Future<T>
    function success(value: T) -> boolean
    function failure(err: Error) -> boolean
    function is_completed() -> boolean
    function complete(result: Try<T>) -> boolean
}

export interface Future<T> {
    function on_failure(cb: (Error) -> unit, ctx: [Executor]...)
    function on_success(cb: (T) -> unit, ctx: [Executor]...)
    function foreach(f: (T) -> unit, ctx: [Executor]...)
    function on_complete(cb: (Try<T>) -> unit, ctx: [Executor]...)
    function is_completed() -> boolean
    function failed() -> Future<Error>
    function recover(f: (Error) -> T, ctx: [Executor]...) -> Future<T>
    function recover_with(f: (Error) -> Future<T>, ctx: [Executor]...) -> Future<T>
}

export struct Try<T> {
    v: &T,
    err: Error,
}

export function (r: Try<T>).is_success() -> boolean {
    return r.v != nil
}

export struct ByteBuffer {
    pos: integer,
    buf: [byte],
    underflow: Error,
}

// InboundHandler is extends of uclient.NetInboundHandler
export interface InboundHandler {
    function origin_host() -> string
    function origin_realm() -> string
}

struct TransactionID {
    hop_id: uint32,
    end_id: uint32,
}

struct RoundTripper {
    promise: {TransactionID: Promise<&ByteBuffer>},
    host: string,
    realm: string,
}

export function (r: &RoundTripper).origin_host() -> string {
    return r.host
}

export function (r: &RoundTripper).origin_realm() -> string {
    return r.realm
}

export function new_inbound_handler(host: string, realm: string, product_name: string) -> InboundHandler {
    let ret = &RoundTripper { promise: ({TransactionID: Promise<&ByteBuffer>})::new(), host: host, realm: realm }
    return ret
}
