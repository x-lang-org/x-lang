// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/responsecontroller.go
module http

import bufio
import fmt
import net
import time

// A ResponseController is used by an HTTP handler to control the response.
// A ResponseController may not be used after the `Handler.serve_http` method has returned.
export struct ResponseController {
    rw: ResponseWriter,
}

// new_response_controller creates a `ResponseController` for a request.
// The ResponseWriter should be the original value passed to the `Handler.serve_http` method,
// or have an Unwrap method returning the original ResponseWriter.
// If the ResponseWriter implements any of the following methods, the ResponseController
// will call them as appropriate:
// Flush()
// FlushError() error // alternative Flush returning an error
// Hijack() (net.Conn, *bufio.ReadWriter, error)
// SetReadDeadline(deadline time.Time) error
// SetWriteDeadline(deadline time.Time) error
// EnableFullDuplex() error
// If the ResponseWriter does not support a method, ResponseController returns
// an error matching `err_not_supported`.
export function new_response_controller(rw: ResponseWriter) -> &ResponseController {
    return &ResponseController { rw: rw }
}

interface RwUnwrapper {
    function unwrap() -> ResponseWriter
}

// ResponseController.flush flushes buffered data to the client.
export function (c: &ResponseController).flush() -> Error {
    let mutable rw = c.rw
    loop {
        when rw is {
            interface { function flush_error() -> Error } as t => {
                return t.flush_error()
            }
            Flusher as t => {
                t.flush()
                return nil
            }
            RwUnwrapper as t => {
                rw = t.unwrap()
            }
            _ => {
                return err_not_supported_inner()
            }
        }
    }
}

// ResponseController.hijack lets the caller take over the connection.
// See the `Hijacker` interface for details.
export function (c: &ResponseController).hijack() -> (net::Conn, &bufio::ReadWriter, Error) {
    let mutable rw = c.rw
    loop {
        when rw is {
            Hijacker as t => {
                return t.hijack()
            }
            RwUnwrapper as t => {
                rw = t.unwrap()
            }
            _ => {
                return (nil, nil, err_not_supported_inner())
            }
        }
    }
}

// ResponseController.set_read_deadline sets the deadline for reading the entire request, including the body.
// Reads from the request body after the deadline has been exceeded will return an error.
// A zero value means no deadline.
// Setting the read deadline after it has been exceeded will not extend it.
export function (c: &ResponseController).set_read_deadline(deadline: time::Time) -> Error {
    let mutable rw = c.rw
    loop {
        when rw is {
            interface { function set_read_deadline(_: time::Time) -> Error } as t => {
                return t.set_read_deadline(deadline)
            }
            RwUnwrapper as t => {
                rw = t.unwrap()
            }
            _ => {
                return err_not_supported_inner()
            }
        }
    }
}

// ResponseController.set_write_deadline sets the deadline for writing the response.
// Writes to the response body after the deadline has been exceeded will not block,
// but may succeed if the data has been buffered.
// A zero value means no deadline.
// Setting the write deadline after it has been exceeded will not extend it.
export function (c: &ResponseController).set_write_deadline(deadline: time::Time) -> Error {
    let mutable rw = c.rw
    loop {
        when rw is {
            interface { function set_write_deadline(_: time::Time) -> Error } as t => {
                return t.set_write_deadline(deadline)
            }
            RwUnwrapper as t => {
                rw = t.unwrap()
            }
            _ => {
                return err_not_supported_inner()
            }
        }
    }
}

// ResponseController.enable_full_duplex indicates that the request handler will interleave reads from `Request.body`
// with writes to the `ResponseWriter`.
// For HTTP/1 requests, the Go HTTP server by default consumes any unread portion of
// the request body before beginning to write the response, preventing handlers from
// concurrently reading from the request and writing the response.
// Calling EnableFullDuplex disables this behavior and permits handlers to continue to read
// from the request while concurrently writing the response.
// For HTTP/2 requests, the Go HTTP server always permits concurrent reads and responses.
export function (c: &ResponseController).enable_full_duplex() -> Error {
    let mutable rw = c.rw
    loop {
        when rw is {
            interface { function enable_full_duplex() -> Error } as t => {
                return t.enable_full_duplex()
            }
            RwUnwrapper as t => {
                rw = t.unwrap()
            }
            _ => {
                return err_not_supported_inner()
            }
        }
    }
}

// err_not_supported_inner returns an error that Is ErrNotSupported,
// but is not == to it.
function err_not_supported_inner() -> Error {
    return fmt::errorf("%w", err_not_supported)
}
