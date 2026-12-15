// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/write_err_android.x
module runtime

import internal.byteorder
import unsafe

//x:linkname write_header runtime.writeHeader
let write_header: [byte] = [6, 'G', 'o', 0]

//x:linkname write_path runtime.writePath
let mutable write_path = "/dev/log/main\x00" as [byte]

//x:linkname write_logd runtime.writeLogd
let mutable write_logd = "/dev/socket/logdw\x00" as [byte]

//x:linkname write_fd runtime.writeFD
// guarded by printlock/printunlock.
let mutable write_fd: uintptr

//x:linkname write_buf runtime.writeBuf
let mutable write_buf: [byte; 1024]

//x:linkname write_pos runtime.writePos
let mutable write_pos: integer

// Prior to Android-L, logging was done through writes to /dev/log files implemented
// in kernel ring buffers. In Android-L, those /dev/log files are no longer
// accessible and logging is done through a centralized user-mode logger, logd.
// https://android.googlesource.com/platform/system/core/+/refs/tags/android-6.0.1_r78/liblog/logd_write.c
type LoggerType = int32

const UNKNOWN: LoggerType = 0

const LEGACY: LoggerType = 1

const LOGD: LoggerType = 2

let mutable logger: LoggerType

//x:linkname write_err runtime.writeErr
function write_err(mutable b: [byte]) {
    if b.length() == 0 {
        return
    }
    if logger == UNKNOWN {
        {
            let v = access(&write_logd[0], 0x02) as uintptr
            if v == 0 {
                logger = LOGD
                init_logd()
            } else {
                logger = LEGACY
                init_legacy()
            }
        }
    }
    write_err_data(&b[0], b.length() as int32)
    let mutable hlen: integer = 0
    when logger is {
        LOGD => {
            hlen = write_logd_header()
        }
        LEGACY => {
            hlen = write_header.length()
        }
    }
    let mutable dst = write_buf[hlen..]
    for v in b {
        if v == 0 {
            v = '0'
        }
        dst[write_pos] = v
        write_pos += 1
        if v == '\n' or write_pos == dst.length() - 1 {
            dst[write_pos] = 0
            write_inner(write_fd, (&write_buf[0]) as unsafe::Pointer, (hlen + write_pos) as int32)
            dst.clear()
            write_pos = 0
        }
    }
}

//x:linkname init_legacy runtime.initLegacy
function init_legacy() {
    write_fd = open_inner(&write_path[0], 0x1, 0) as uintptr
    if write_fd == 0 {
        let mutable msg = "runtime: cannot open /dev/log/main\x00" as [byte]
        write_inner(2, (&msg[0]) as unsafe::Pointer, msg.length() as int32)
        exit(2)
    }
    write_buf[..<write_header.length()].copy_from(write_header)
}

//x:linkname logd_addr runtime.logdAddr
// used in initLogdWrite but defined here to avoid heap allocation.
let mutable logd_addr: Sockaddr_un

//x:linkname init_logd runtime.initLogd
function init_logd() {
    logd_addr.family = AF_UNIX
    logd_addr.path[..].copy_from(write_logd)
    let fd = socket(AF_UNIX, SOCK_DGRAM | O_CLOEXEC, 0)
    if fd < 0 {
        let mutable msg = "runtime: cannot create a socket for logging\x00" as [byte]
        write_inner(2, (&msg[0]) as unsafe::Pointer, msg.length() as int32)
        exit(2)
    }
    let errno = connect(fd, (&logd_addr) as unsafe::Pointer, unsafe::sizeof(logd_addr) as int32)
    if errno < 0 {
        let mutable msg = "runtime: cannot connect to /dev/socket/logdw\x00" as [byte]
        write_inner(2, (&msg[0]) as unsafe::Pointer, msg.length() as int32)
        exit(2)
    }
    write_fd = fd as uintptr
    write_buf[11..<11 + write_header.length()].copy_from(write_header)
}

//x:linkname write_logd_header runtime.writeLogdHeader
// write_logd_header populates the header and returns the length of the payload.
function write_logd_header() -> integer {
    let mutable hdr = write_buf[..<11]
    hdr[0] = 0
    let (sec, nsec, _) = time_now()
    byteorder::le_put_uint32(hdr[3..<7], sec as uint32)
    byteorder::le_put_uint32(hdr[7..<11], nsec as uint32)
    return 11 + write_header.length()
}
