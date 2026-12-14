// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build wasip1

// Translated from go1.27.5 src/syscall/tables_wasip1.go
module syscall

import runtime
import unsafe as _

export const E2_BIG: Errno = 1

export const EACCES: Errno = 2

export const EADDRINUSE: Errno = 3

export const EADDRNOTAVAIL: Errno = 4

export const EAFNOSUPPORT: Errno = 5

export const EAGAIN: Errno = 6

export const EALREADY: Errno = 7

export const EBADF: Errno = 8

export const EBADMSG: Errno = 9

export const EBUSY: Errno = 10

export const ECANCELED: Errno = 11

export const ECHILD: Errno = 12

export const ECONNABORTED: Errno = 13

export const ECONNREFUSED: Errno = 14

export const ECONNRESET: Errno = 15

export const EDEADLK: Errno = 16

export const EDESTADDRREQ: Errno = 17

export const EDOM: Errno = 18

export const EDQUOT: Errno = 19

export const EEXIST: Errno = 20

export const EFAULT: Errno = 21

export const EFBIG: Errno = 22

export const EHOSTUNREACH: Errno = 23

export const EIDRM: Errno = 24

export const EILSEQ: Errno = 25

export const EINPROGRESS: Errno = 26

export const EINTR: Errno = 27

export const EINVAL: Errno = 28

export const EIO: Errno = 29

export const EISCONN: Errno = 30

export const EISDIR: Errno = 31

export const ELOOP: Errno = 32

export const EMFILE: Errno = 33

export const EMLINK: Errno = 34

export const EMSGSIZE: Errno = 35

export const EMULTIHOP: Errno = 36

export const ENAMETOOLONG: Errno = 37

export const ENETDOWN: Errno = 38

export const ENETRESET: Errno = 39

export const ENETUNREACH: Errno = 40

export const ENFILE: Errno = 41

export const ENOBUFS: Errno = 42

export const ENODEV: Errno = 43

export const ENOENT: Errno = 44

export const ENOEXEC: Errno = 45

export const ENOLCK: Errno = 46

export const ENOLINK: Errno = 47

export const ENOMEM: Errno = 48

export const ENOMSG: Errno = 49

export const ENOPROTOOPT: Errno = 50

export const ENOSPC: Errno = 51

export const ENOSYS: Errno = 52

export const ENOTCONN: Errno = 53

export const ENOTDIR: Errno = 54

export const ENOTEMPTY: Errno = 55

export const ENOTRECOVERABLE: Errno = 56

export const ENOTSOCK: Errno = 57

export const ENOTSUP: Errno = 58

export const ENOTTY: Errno = 59

export const ENXIO: Errno = 60

export const EOVERFLOW: Errno = 61

export const EOWNERDEAD: Errno = 62

export const EPERM: Errno = 63

export const EPIPE: Errno = 64

export const EPROTO: Errno = 65

export const EPROTONOSUPPORT: Errno = 66

export const EPROTOTYPE: Errno = 67

export const ERANGE: Errno = 68

export const EROFS: Errno = 69

export const ESPIPE: Errno = 70

export const ESRCH: Errno = 71

export const ESTALE: Errno = 72

export const ETIMEDOUT: Errno = 73

export const ETXTBSY: Errno = 74

export const EXDEV: Errno = 75

export const ENOTCAPABLE: Errno = 76

export const EBADFD: Errno = 77

// needed by src/net/error_unix_test.go
export const EOPNOTSUPP = ENOTSUP

// TODO: Auto-generate some day. (Hard-coded in binaries so not likely to change.)
let errorstr = ([string; 78]) { "", "Argument list too long", "Permission denied", "Address already in use", "Address not available", "Address family not supported by protocol family", "Try again", "Socket already connected", "Bad file number", "Trying to read unreadable message", "Device or resource busy", "Operation canceled.", "No child processes", "Connection aborted", "Connection refused", "Connection reset by peer", "Deadlock condition", "Destination address required", "Math arg out of domain of func", "Quota exceeded", "File exists", "Bad address", "File too large", "Host is unreachable", "Identifier removed", "EILSEQ", "Connection already in progress", "Interrupted system call", "Invalid argument", "I/O error", "Socket is already connected", "Is a directory", "Too many symbolic links", "Too many open files", "Too many links", "Message too long", "Multihop attempted", "File name too long", "Network interface is not configured", "Network dropped connection on reset", "Network is unreachable", "File table overflow", "No buffer space available", "No such device", "No such file or directory", "Exec format error", "No record locks available", "The link has been severed", "Out of memory", "No message of desired type", "Protocol not available", "No space left on device", "Not implemented on " + runtime::GOOS, "Socket is not connected", "Not a directory", "Directory not empty", "State not recoverable", "Socket operation on non-socket", "Not supported", "Not a typewriter", "No such device or address", "Value too large for defined data type", "Owner died", "Operation not permitted", "Broken pipe", "Protocol error", "Unknown protocol", "Protocol wrong type for socket", "Math result not representable", "Read-only file system", "Illegal seek", "No such process", "Stale file handle", "Connection timed out", "Text file busy", "Cross-device link", "Capabilities insufficient", "file descriptor in bad state" }

//go:linkname err_eagain syscall.errEAGAIN
let err_eagain: Error = EAGAIN

//go:linkname err_einval syscall.errEINVAL
let err_einval: Error = EINVAL

//go:linkname err_enoent syscall.errENOENT
let err_enoent: Error = ENOENT

//go:linkname errno_err syscall.errnoErr
// errno_err returns common boxed Errno values, to prevent
// allocations at runtime.
// We set both noinline and nosplit to reduce code size, this function has many
// call sites in the syscall package, inlining it causes a significant increase
// of the compiled code; the function call ultimately does not make a difference
// in the performance of syscall functions since the time is dominated by calls
// to the imports and path resolution.
//go:noinline
//go:nosplit
function errno_err(e: Errno) -> Error {
    when e is {
        0 => {
            return nil
        }
        EAGAIN => {
            return err_eagain
        }
        EINVAL => {
            return err_einval
        }
        ENOENT => {
            return err_enoent
        }
    }
    return e
}
