// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import os
import os.exec
import plugin as _
import sync

function main() {
    if os::args[1] != "1" {
        return
    }
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < 8 {
            wg.add(1)
            concurrently { function() {
                    defer wg.done()
                    let mutable cmd = exec::command("./forkexec.exe", "0")
                    cmd.run()
                }() }
            i += 1
        }
    }
    wg.wait()
}
