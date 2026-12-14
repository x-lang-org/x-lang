// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/archive/tar/example_test.go
module tar_test

import archive.tar
import bytes
import fmt
import io
import log
import os

export function example_minimal() {
    let mutable buf = bytes::Buffer {}
    let mutable tw = tar::new_writer(&buf)
    let files: [struct { export name: string, export body: string }] = [struct { export name: string, export body: string } { name: "readme.txt", body: "This archive contains some text files." }, struct { export name: string, export body: string } { name: "gopher.txt", body: "Gopher names:\nGeorge\nGeoffrey\nGonzo" }, struct { export name: string, export body: string } { name: "todo.txt", body: "Get animal handling license." }]
    for file in files {
        let hdr = &tar::Header { name: file.name, mode: 0o600, size: file.body.length() as int64 }
        {
            let err = tw.write_header(hdr)
            if err != nil {
                log::fatal(err)
            }
        }
        {
            let (_, err) = tw.write(file.body as [byte])
            if err != nil {
                log::fatal(err)
            }
        }
    }
    {
        let err = tw.close()
        if err != nil {
            log::fatal(err)
        }
    }
    let mutable tr = tar::new_reader(&buf)
    loop {
        let (hdr, err) = tr.next()
        if err == io::eof {
            break
        }
        if err != nil {
            log::fatal(err)
        }
        fmt::printf("Contents of %s:\n", hdr.name)
        {
            let (_, err) = io::copy(os::stdout, tr)
            if err != nil {
                log::fatal(err)
            }
        }
        fmt::println()
    }
}
