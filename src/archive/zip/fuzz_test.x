// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/archive/zip/fuzz_test.go
module zip

import bytes
import io
import os
import path.filepath
import testing

export function fuzz_reader(mutable f: &testing::F) {
    let (testdata, err) = os::read_dir("testdata")
    if err != nil {
        f.common.fatalf("failed to read testdata directory: %s", err)
    }
    for de in testdata {
        if de.is_dir() {
            continue
        }
        let (b, err) = os::read_file(filepath::join("testdata", de.name()))
        if err != nil {
            f.common.fatalf("failed to read testdata: %s", err)
        }
        f.add(b)
    }
    f.fuzz(function(mutable t: &testing::T, b: [byte]) {
        let (mutable r, err) = new_reader(bytes::new_reader(b), b.length() as int64)
        if err != nil {
            return
        }
        struct File {
            header: &FileHeader,
            content: [byte],
        }
        let mutable files = []
        for f in r.file {
            let (fr, mutable err) = f.open()
            if err != nil {
                continue
            }
            let mutable content: [byte] = nil
            (content, err) = io::read_all(fr)
            if err != nil {
                continue
            }
            files = files.appending(File { header: &f.file_header, content: content })
            {
                let (_, err) = r.open(f.file_header.name)
                if err != nil {
                    continue
                }
            }
        }
        if files.length() == 0 {
            return
        }
        let mutable w = new_writer(io::discard)
        for f in files {
            let (ww, err) = w.create_header(f.header)
            if err != nil {
                t.common.fatalf("unable to write previously parsed header: %s", err)
            }
            {
                let (_, err) = ww.write(f.content)
                if err != nil {
                    t.common.fatalf("unable to write previously parsed content: %s", err)
                }
            }
        }
        {
            let err = w.close()
            if err != nil {
                t.common.fatalf("Unable to write archive: %s", err)
            }
        }
    })
}
