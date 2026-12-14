// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/gzip/example_test.go
module gzip_test

import bytes
import compress.gzip
import fmt
import io
import log
import net.http
import net.http.httptest
import os
import strings
import time

export function example_writer_reader() {
    let mutable buf = bytes::Buffer {}
    let mutable zw = gzip::new_writer(&buf)
    zw.header.name = "a-new-hope.txt"
    zw.header.comment = "an epic space opera by George Lucas"
    zw.header.mod_time = time::date(1977, time::MAY, 25, 0, 0, 0, 0, time::utc)
    let (_, mutable err) = zw.write("A long time ago in a galaxy far, far away..." as [byte])
    if err != nil {
        log::fatal(err)
    }
    {
        let err = zw.close()
        if err != nil {
            log::fatal(err)
        }
    }
    let mutable zr: &gzip::Reader = nil
    (zr, err) = gzip::new_reader(&buf)
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("Name: %s\nComment: %s\nModTime: %s\n\n", zr.header.name, zr.header.comment, zr.header.mod_time.utc())
    {
        let (_, err) = io::copy(os::stdout, zr)
        if err != nil {
            log::fatal(err)
        }
    }
    {
        let err = zr.close()
        if err != nil {
            log::fatal(err)
        }
    }
}

export function example_reader_multistream() {
    let mutable buf = bytes::Buffer {}
    let mutable zw = gzip::new_writer(&buf)
    let files: [struct { name: string, comment: string, mod_time: time::Time, data: string }] = [struct { name: string, comment: string, mod_time: time::Time, data: string } {
        name: "file-1.txt",
        comment: "file-header-1",
        mod_time: time::date(2006, time::FEBRUARY, 1, 3, 4, 5, 0, time::utc),
        data: "Hello Gophers - 1",
    }, struct { name: string, comment: string, mod_time: time::Time, data: string } {
        name: "file-2.txt",
        comment: "file-header-2",
        mod_time: time::date(2007, time::MARCH, 2, 4, 5, 6, 1, time::utc),
        data: "Hello Gophers - 2",
    }]
    for file in files {
        zw.header.name = file.name
        zw.header.comment = file.comment
        zw.header.mod_time = file.mod_time
        {
            let (_, err) = zw.write(file.data as [byte])
            if err != nil {
                log::fatal(err)
            }
        }
        {
            let err = zw.close()
            if err != nil {
                log::fatal(err)
            }
        }
        zw.reset(&buf)
    }
    let (mutable zr, mutable err) = gzip::new_reader(&buf)
    if err != nil {
        log::fatal(err)
    }
    loop {
        zr.multistream(false)
        fmt::printf("Name: %s\nComment: %s\nModTime: %s\n\n", zr.header.name, zr.header.comment, zr.header.mod_time.utc())
        {
            let (_, err) = io::copy(os::stdout, zr)
            if err != nil {
                log::fatal(err)
            }
        }
        fmt::print("\n\n")
        err = zr.reset(&buf)
        if err == io::eof {
            break
        }
        if err != nil {
            log::fatal(err)
        }
    }
    {
        let err = zr.close()
        if err != nil {
            log::fatal(err)
        }
    }
}

export function example_compressing_reader() {
    const TESTDATA = "the data to be compressed"
    let handler = function(rw: http::ResponseWriter, req: &http::Request) {
        let (zr, err) = gzip::new_reader(req.body)
        if err != nil {
            log::fatal(err)
        }
        {
            let (_, err) = io::copy(os::stdout, zr)
            if err != nil {
                log::fatal(err)
            }
        }
    } as http::HandlerFunc
    let mutable ts = httptest::new_server(handler)
    defer ts.close()
    let data_reader = strings::new_reader(TESTDATA)
    let (mutable body_reader, mutable http_writer) = io::pipe()
    defer body_reader.close()
    let mutable gzip_writer = gzip::new_writer(http_writer)
    let errch = Channel<Error>::new(1)
    concurrently { function() {
        defer errch.close()
        let mutable sent_err = false
        let send_err = function(err: Error) {
            if not sent_err {
                errch.send(err)
                sent_err = true
            }
        }
        {
            let (_, err) = io::copy(gzip_writer, data_reader)
            if err != nil and err != io::err_closed_pipe {
                send_err(err)
            }
        }
        {
            let err = gzip_writer.close()
            if err != nil and err != io::err_closed_pipe {
                send_err(err)
            }
        }
        {
            let err = http_writer.close()
            if err != nil and err != io::err_closed_pipe {
                send_err(err)
            }
        }
    }() }
    let (req, mutable err) = http::new_request("PUT", ts.url, body_reader)
    if err != nil {
        log::fatal(err)
    }
    let mutable resp: &http::Response = nil
    (resp, err) = ts.client().do(req)
    if err != nil {
        log::fatal(err)
    }
    {
        let err = errch.receive()
        if err != nil {
            log::fatal(err)
        }
    }
    resp.body.close()
}
