// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/filetransport.go
module http

import fmt
import io
import io.fs as fs_pkg

// FileTransport implements RoundTripper for the 'file' protocol.
struct FileTransport {
    fh: FileHandler,
}

// new_file_transport returns a new `RoundTripper`, serving the provided
// `FileSystem`. The returned RoundTripper ignores the URL host in its
// incoming requests, as well as most other properties of the
// request.
// The typical use case for NewFileTransport is to register the "file"
// protocol with a `Transport`, as in:
// t := &http.Transport{}
// t.RegisterProtocol("file", http.NewFileTransport(http.Dir("/")))
// c := &http.Client{Transport: t}
// res, err := c.Get("file:///etc/passwd")
// ...
export function new_file_transport(fs: FileSystem) -> RoundTripper {
    return FileTransport { fh: FileHandler { root: fs } }
}

// new_file_transport_fs returns a new `RoundTripper`, serving the provided
// file system fsys. The returned RoundTripper ignores the URL host in its
// incoming requests, as well as most other properties of the
// request. The files provided by fsys must implement `io::Seeker`.
// The typical use case for NewFileTransportFS is to register the "file"
// protocol with a `Transport`, as in:
// fsys := os.DirFS("/")
// t := &http.Transport{}
// t.RegisterProtocol("file", http.NewFileTransportFS(fsys))
// c := &http.Client{Transport: t}
// res, err := c.Get("file:///etc/passwd")
// ...
export function new_file_transport_fs(fsys: fs_pkg::FS) -> RoundTripper {
    return new_file_transport(fs(fsys))
}

export function (mutable t: FileTransport).round_trip(req: &Request) -> (&Response, Error) {
    let (mutable rw, resc) = new_populate_response_writer(req)
    concurrently { function() {
        t.fh.serve_http(rw, req)
        rw.finish()
    }() }
    return (resc.receive(), nil)
}

function new_populate_response_writer(req: &Request) -> (&PopulateResponse, Channel<&Response>) {
    let (pr, pw) = io::pipe()
    let rw = &PopulateResponse { ch: Channel<&Response>::new(), pw: pw, res: &Response { proto: "HTTP/1.0", proto_major: 1, header: Header::new(), close: true, body: pr, request: req } }
    return (rw, rw.ch)
}

// PopulateResponse is a ResponseWriter that populates the *Response
// in res, and writes its body to a pipe connected to the response
// body. Once writes begin or finish() is called, the response is sent
// on ch.
struct PopulateResponse {
    res: &Response,
    ch: Channel<&Response>,
    wrote_header: boolean,
    has_content: boolean,
    sent_response: boolean,
    pw: &io::PipeWriter,
}

function (mutable pr: &PopulateResponse).finish() {
    if not pr.wrote_header {
        pr.write_header(500)
    }
    if not pr.sent_response {
        pr.send_response()
    }
    pr.pw.close()
}

function (mutable pr: &PopulateResponse).send_response() {
    if pr.sent_response {
        return
    }
    pr.sent_response = true
    if pr.has_content {
        pr.res.content_length = -1
    }
    pr.ch.send(pr.res)
}

export function (pr: &PopulateResponse).header() -> Header {
    return pr.res.header
}

export function (mutable pr: &PopulateResponse).write_header(code: integer) {
    if pr.wrote_header {
        return
    }
    pr.wrote_header = true
    pr.res.status_code = code
    pr.res.status = fmt::sprintf("%d %s", code, status_text(code))
}

export function (mutable pr: &PopulateResponse).write(p: [byte]) -> (integer, Error) {
    if not pr.wrote_header {
        pr.write_header(STATUS_OK)
    }
    pr.has_content = true
    if not pr.sent_response {
        pr.send_response()
    }
    return pr.pw.write(p)
}
