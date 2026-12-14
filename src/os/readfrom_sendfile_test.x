// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build solaris

// Translated from go1.27.5 src/os/readfrom_sendfile_test.go
module os_test

import io
import os as .
import testing
import unsafe as _

//go:linkname benchmark_send_file os.BenchmarkSendFile
export function benchmark_send_file(mutable b: &testing::B) {
    let hook = hook_send_file_tb(b)
    // 1 GiB file size for copy.
    const FILE_SIZE = 1 << 30
    let (mutable src, _) = create_temp_file(b, "benchmark-sendfile-src", FILE_SIZE as int64)
    let (mutable dst, err) = create_temp(b.temp_dir(), "benchmark-sendfile-dst")
    if err != nil {
        b.fatalf("failed to create temporary file of destination: %v", err)
    }
    b.cleanup(function() {
        dst.close()
    })
    b.report_allocs()
    b.set_bytes(FILE_SIZE as int64)
    b.reset_timer()
    {
        let mutable i = 0
        while i <= b.n {
            let (sent, err) = io::copy(dst, src)
            if err != nil {
                b.fatalf("failed to copy data: %v", err)
            }
            if not hook.called {
                b.fatalf("should have called the sendfile(2)")
            }
            if sent != FILE_SIZE as int64 {
                b.fatalf("sent %d bytes, want %d", sent, FILE_SIZE)
            }
            {
                let (_, err) = src.seek(0, io::SEEK_START)
                if err != nil {
                    b.fatalf("failed to rewind the source file: %v", err)
                }
            }
            {
                let (_, err) = dst.seek(0, io::SEEK_START)
                if err != nil {
                    b.fatalf("failed to rewind the destination file: %v", err)
                }
            }
            i += 1
        }
    }
}
