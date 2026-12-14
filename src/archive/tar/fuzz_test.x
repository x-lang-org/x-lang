// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/archive/tar/fuzz_test.go
module tar

import bytes
import io
import testing

export function fuzz_reader(mutable f: &testing::F) {
    let mutable b = bytes::new_buffer(nil)
    let mutable w = new_writer(b)
    let inp = "Lorem ipsum dolor sit amet, consectetur adipiscing elit, sed do eiusmod tempor incididunt ut labore et dolore magna aliqua. Ut enim ad minim veniam, quis nostrud exercitation ullamco laboris nisi ut aliquip ex ea commodo consequat. Duis aute irure dolor in reprehenderit in voluptate velit esse cillum dolore eu fugiat nulla pariatur. Excepteur sint occaecat cupidatat non proident, sunt in culpa qui officia deserunt mollit anim id est laborum." as [byte]
    let mutable err = w.write_header(&Header { name: "lorem.txt", mode: 0o600, size: inp.length() as int64 })
    if err != nil {
        f.common.fatalf("failed to create writer: %s", err)
    }
    (_, err) = w.write(inp)
    if err != nil {
        f.common.fatalf("failed to write file to archive: %s", err)
    }
    {
        let err = w.close()
        if err != nil {
            f.common.fatalf("failed to write archive: %s", err)
        }
    }
    f.add(b.bytes())
    f.fuzz(function(mutable t: &testing::T, b: [byte]) {
        let mutable r = new_reader(bytes::new_reader(b))
        struct File {
            header: &Header,
            content: [byte],
        }
        let mutable files = []
        loop {
            let (hdr, err) = r.next()
            if err == io::eof {
                break
            }
            if err != nil {
                return
            }
            let mutable buf = bytes::new_buffer(nil)
            {
                let (_, err) = io::copy(buf, r)
                if err != nil {
                    continue
                }
            }
            files = files.appending(File { header: hdr, content: buf.bytes() })
        }
        if files.length() == 0 {
            return
        }
        let out = bytes::new_buffer(nil)
        let mutable w = new_writer(out)
        for f in files {
            {
                let err = w.write_header(f.header)
                if err != nil {
                    t.common.fatalf("unable to write previously parsed header: %s", err)
                }
            }
            {
                let (_, err) = w.write(f.content)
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
