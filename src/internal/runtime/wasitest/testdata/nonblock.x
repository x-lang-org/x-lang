// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import os
import sync
import syscall

function main() {
    if os::args.length() < 2 {
        panic("usage: nonblock <MODE> [PATH...]")
    }
    let mutable mode = os::args[1]
    let mutable ready = Channel<struct {}>::new()
    let mutable wg: sync::WaitGroup = sync::WaitGroup {}
    for path in os::args[2..] {
        let (mutable f, mutable err) = os::open(path)
        if err != nil {
            panic(err)
        }
        when mode is {
            "os.OpenFile" => {
            }
            "os.NewFile" => {
                let mutable fd = f.fd()
                {
                    let mutable err_1 = syscall::set_nonblock((fd as integer), true)
                    if err_1 != nil {
                        panic(err_1)
                    }
                }
                f = os::new_file(fd, path)
            }
            _ => {
                panic("invalid test mode")
            }
        }
        let mutable spawn_wait = Channel<struct {}>::new()
        wg.add(1)
        concurrently { function(mutable f_1: &os::File) {
                defer f_1.close()
                defer wg.done()
                close(spawn_wait)
                ready.receive()
                let mutable buf: [byte; 256] = ([byte; 256])::zero()
                let (mutable n, mutable err_2) = f_1.read(buf[..])
                if err_2 != nil {
                    panic(err_2)
                }
                os::stderr.write(buf[..<n])
            }(f) }
        spawn_wait.receive()
    }
    println("waiting")
    close(ready)
    wg.wait()
}
