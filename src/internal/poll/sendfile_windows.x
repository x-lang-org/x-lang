// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/poll/sendfile_windows.go
module poll

import io
import syscall
import unsafe as _

//go:linkname send_file internal/poll.SendFile
// send_file wraps the TransmitFile call.
export function send_file(mutable fd: &FD, src: uintptr, mutable size: int64) -> (int64, Error, boolean) {
    let mutable written: int64 = 0
    let mutable err: Error = nil
    defer function() {
        test_hook_did_send_file(fd, 0, written, err, written > 0)
    }()
    if fd.kind == KIND_PIPE {
        return (0, syscall::ESPIPE, false)
    }
    let hsrc = src as syscall::Handle
    {
        let (ft, _) = syscall::get_file_type(hsrc)
        if ft == syscall::FILE_TYPE_PIPE {
            return (0, syscall::ESPIPE, false)
        }
    }
    {
        let err = fd.write_lock()
        if err != nil {
            return (0, err, false)
        }
    }
    defer fd.write_unlock()
    let mutable fi = syscall::ByHandleFileInformation {}
    {
        let err = syscall::get_file_information_by_handle(hsrc, &fi)
        if err != nil {
            return (0, err, false)
        }
    }
    let file_size = ((fi.file_size_high as int64) << 32) + (fi.file_size_low as int64)
    let mutable startpos: int64 = 0
    (startpos, err) = syscall::seek(hsrc, 0, io::SEEK_CURRENT)
    if err != nil {
        return (0, err, false)
    }
    let max_size = file_size - startpos
    if size <= 0 {
        size = max_size
    } else {
        size = min(size, max_size)
    }
    defer function() {
        if written > 0 {
            let (_, serr) = syscall::seek(hsrc, startpos + written, io::SEEK_START)
            if err != nil {
                err = serr
            }
        }
    }()
    // TransmitFile can be invoked in one call with at most
    // 2,147,483,646 bytes: the maximum value for a 32-bit integer minus 1.
    // See https://docs.microsoft.com/en-us/windows/win32/api/mswsock/nf-mswsock-transmitfile
    const MAX_CHUNK_SIZE_PER_CALL = (0x7fffffff - 1) as int64
    while size > 0 {
        let mutable chunk_size = MAX_CHUNK_SIZE_PER_CALL
        if chunk_size > size {
            chunk_size = size
        }
        let (n, err) = fd.exec_io('w', function(mutable o: &Operation) -> (uint32, Error) {
            o.set_offset(startpos + written)
            let err = syscall::transmit_file(fd.sysfd, hsrc, chunk_size as uint32, 0, &o.o, nil, syscall::TF_WRITE_BEHIND)
            if err != nil {
                return (0, err)
            }
            return (chunk_size as uint32, nil)
        })
        if err != nil {
            return (written, err, written > 0)
        }
        size -= n as int64
        written += n as int64
    }
    return (written, nil, written > 0)
}
