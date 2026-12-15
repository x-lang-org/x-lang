// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import errors
import net
import os
import syscall

function main() {
    {
        let mutable err = run()
        if err != nil {
            println(err)
            os::exit(1)
        }
    }
}

function run() -> Error {
    let (mutable l, mutable err) = find_listener()
    if err != nil {
        return err
    }
    if l == nil {
        return errors::new("no pre-opened sockets available")
    }
    defer l.close()
    let (mutable c, _tmp) = l.accept()
    err = _tmp
    if err != nil {
        return err
    }
    return handle_conn(c)
}

function handle_conn(mutable c: net::Conn) -> Error {
    defer c.close()
    let mutable buf: [byte; 128] = ([byte; 128])::zero()
    let (mutable n, mutable err) = c.read(buf[..])
    if err != nil {
        return err
    }
    {
        let (_, mutable err_1) = c.write(buf[..<n])
        if err_1 != nil {
            return err_1
        }
    }
    {
        let mutable err_2 = assert_as<&net::TCPConn>(c).close_write()
        if err_2 != nil {
            return err_2
        }
    }
    return c.close()
}

function find_listener() -> (net::Listener, Error) {
    {
        let mutable preopen_fd = (3 as uintptr)
        loop {
            let mutable f = os::new_file(preopen_fd, "")
            let (mutable l, mutable err) = net::file_listener(f)
            f.close()
            {
                let (mutable se, _) = errors::as_type[syscall::Errno](err)
                when se is {
                    syscall::ENOTSOCK => {
                        preopen_fd += 1
                        continue
                    }
                    syscall::EBADF => {
                        err = nil
                    }
                }
            }
            return (l, err)
            preopen_fd += 1
        }
    }
}
