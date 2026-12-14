// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/runtime/fds_unix.go
module runtime

function checkfds() {
    if islibrary or isarchive {
        return
    }
    // F_GETFD, EBADF, O_RDWR are standard across all unixes we support, so
    // we define them here rather than in each of the OS specific files.
    const F_GETFD = 0x01
    const EBADF = 0x09
    const O_RDWR = 0x02
    let mutable dev_null = "/dev/null\x00" as [byte]
    {
        let mutable i = 0
        while i < 3 {
            let (ret, errno) = fcntl(i as int32, F_GETFD, 0)
            if ret >= 0 {
                i += 1
                continue
            }
            if errno != EBADF {
                print("runtime: unexpected error while checking standard file descriptor ", i, ", errno=", errno, "\n")
                throw("cannot open standard fds")
            }
            {
                let ret = open(&dev_null[0], O_RDWR, 0)
                if ret < 0 {
                    print("runtime: standard file descriptor ", i, " closed, unable to open /dev/null, errno=", errno, "\n")
                    throw("cannot open standard fds")
                } else if ret != i as int32 {
                    print("runtime: opened unexpected file descriptor ", ret, " when attempting to open ", i, "\n")
                    throw("cannot open standard fds")
                }
            }
            i += 1
        }
    }
}
