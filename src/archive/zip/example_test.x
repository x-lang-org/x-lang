// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/archive/zip/example_test.go
module zip_test

import archive.zip
import bytes
import compress.flate
import fmt
import io
import log
import os

export function example_writer() {
    let buf = &bytes::Buffer {}
    let mutable w = zip::new_writer(buf)
    let files: [struct { export name: string, export body: string }] = [struct { export name: string, export body: string } { name: "readme.txt", body: "This archive contains some text files." }, struct { export name: string, export body: string } { name: "gopher.txt", body: "Gopher names:\nGeorge\nGeoffrey\nGonzo" }, struct { export name: string, export body: string } { name: "todo.txt", body: "Get animal handling licence.\nWrite more examples." }]
    for file in files {
        let (f, mutable err) = w.create(file.name)
        if err != nil {
            log::fatal(err)
        }
        (_, err) = f.write(file.body as [byte])
        if err != nil {
            log::fatal(err)
        }
    }
    let err = w.close()
    if err != nil {
        log::fatal(err)
    }
}

export function example_reader() {
    let (mutable r, err) = zip::open_reader("testdata/readme.zip")
    if err != nil {
        log::fatal(err)
    }
    defer r.close()
    for f in r.reader.file {
        fmt::printf("Contents of %s:\n", f.file_header.name)
        let (rc, mutable err) = f.open()
        if err != nil {
            log::fatal(err)
        }
        (_, err) = io::copy_n(os::stdout, rc, 68)
        if err != nil {
            log::fatal(err)
        }
        rc.close()
        fmt::println()
    }
}

export function example_writer_register_compressor() {
    let buf = &bytes::Buffer {}
    let mutable w = zip::new_writer(buf)
    w.register_compressor(zip::DEFLATE, function(out: io::Writer) -> (io::WriteCloser, Error) {
        return flate::new_writer(out, flate::BEST_COMPRESSION)
    })
}
