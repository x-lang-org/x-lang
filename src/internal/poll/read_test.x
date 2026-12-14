// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/poll/read_test.go
module poll_test

import os
import runtime
import sync
import testing
import time
import unsafe as _

//go:linkname test_read internal/poll.TestRead
export function test_read(mutable t: &testing::T) {
    t.run("SpecialFile", function(mutable t: &testing::T) {
        let mutable wg = sync::WaitGroup {}
        for p in special_files() {
            {
                let mutable i = 0
                while i < 4 {
                    wg.add(1)
                    concurrently { function(p: string) {
                        defer wg.done()
                        {
                            let mutable i = 0
                            while i < 100 {
                                {
                                    let (_, err) = os::read_file(p)
                                    if err != nil {
                                        t.error(err)
                                        return
                                    }
                                }
                                time::sleep(time::NANOSECOND)
                                i += 1
                            }
                        }
                    }(p) }
                    i += 1
                }
            }
        }
        wg.wait()
    })
}

//go:linkname special_files internal/poll.specialFiles
function special_files() -> [string] {
    let mutable ps: [string] = nil
    when runtime::GOOS is {
        "darwin" | "ios" | "dragonfly" | "freebsd" | "netbsd" | "openbsd" => {
            ps = ["/dev/null"]
        }
        "linux" => {
            ps = ["/dev/null", "/proc/stat", "/sys/devices/system/cpu/online"]
        }
    }
    let mutable nps = ps[..<0]
    for p in ps {
        let (mutable f, err) = os::open(p)
        if err != nil {
            continue
        }
        f.close()
        nps = nps.appending(p)
    }
    return nps
}
