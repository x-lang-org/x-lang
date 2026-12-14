// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js && wasm

// Translated from go1.27.5 src/syscall/tables_js.go
module syscall

import runtime

const SYS_NULL = 1

const SYS_NAMESERVICE = 2

const SYS_DUP = 8

const SYS_DUP2 = 9

const SYS_OPEN = 10

const SYS_CLOSE = 11

const SYS_READ = 12

const SYS_WRITE = 13

const SYS_LSEEK = 14

const SYS_STAT = 16

const SYS_FSTAT = 17

const SYS_CHMOD = 18

const SYS_ISATTY = 19

const SYS_BRK = 20

const SYS_MMAP = 21

const SYS_MUNMAP = 22

const SYS_GETDENTS = 23

const SYS_MPROTECT = 24

const SYS_LIST_MAPPINGS = 25

const SYS_EXIT = 30

const SYS_GETPID = 31

const SYS_SCHED_YIELD = 32

const SYS_SYSCONF = 33

const SYS_GETTIMEOFDAY = 40

const SYS_CLOCK = 41

const SYS_NANOSLEEP = 42

const SYS_CLOCK_GETRES = 43

const SYS_CLOCK_GETTIME = 44

const SYS_MKDIR = 45

const SYS_RMDIR = 46

const SYS_CHDIR = 47

const SYS_GETCWD = 48

const SYS_UNLINK = 49

const SYS_IMC_MAKEBOUNDSOCK = 60

const SYS_IMC_ACCEPT = 61

const SYS_IMC_CONNECT = 62

const SYS_IMC_SENDMSG = 63

const SYS_IMC_RECVMSG = 64

const SYS_IMC_MEM_OBJ_CREATE = 65

const SYS_IMC_SOCKETPAIR = 66

const SYS_MUTEX_CREATE = 70

const SYS_MUTEX_LOCK = 71

const SYS_MUTEX_TRYLOCK = 72

const SYS_MUTEX_UNLOCK = 73

const SYS_COND_CREATE = 74

const SYS_COND_WAIT = 75

const SYS_COND_SIGNAL = 76

const SYS_COND_BROADCAST = 77

const SYS_COND_TIMED_WAIT_ABS = 79

const SYS_THREAD_CREATE = 80

const SYS_THREAD_EXIT = 81

const SYS_TLS_INIT = 82

const SYS_THREAD_NICE = 83

const SYS_TLS_GET = 84

const SYS_SECOND_TLS_SET = 85

const SYS_SECOND_TLS_GET = 86

const SYS_EXCEPTION_HANDLER = 87

const SYS_EXCEPTION_STACK = 88

const SYS_EXCEPTION_CLEAR_FLAG = 89

const SYS_SEM_CREATE = 100

const SYS_SEM_WAIT = 101

const SYS_SEM_POST = 102

const SYS_SEM_GET_VALUE = 103

const SYS_DYNCODE_CREATE = 104

const SYS_DYNCODE_MODIFY = 105

const SYS_DYNCODE_DELETE = 106

const SYS_TEST_INFOLEAK = 109

const SYS_TEST_CRASH = 110

const SYS_TEST_SYSCALL_1 = 111

const SYS_TEST_SYSCALL_2 = 112

const SYS_FUTEX_WAIT_ABS = 120

const SYS_FUTEX_WAKE = 121

const SYS_PREAD = 130

const SYS_PWRITE = 131

const SYS_TRUNCATE = 140

const SYS_LSTAT = 141

const SYS_LINK = 142

const SYS_RENAME = 143

const SYS_SYMLINK = 144

const SYS_ACCESS = 145

const SYS_READLINK = 146

const SYS_UTIMES = 147

const SYS_GET_RANDOM_BYTES = 150

// native_client/src/trusted/service_runtime/include/sys/errno.h
// The errors are mainly copied from Linux.
export const EPERM: Errno = 1

export const ENOENT: Errno = 2

export const ESRCH: Errno = 3

export const EINTR: Errno = 4

export const EIO: Errno = 5

export const ENXIO: Errno = 6

export const E2_BIG: Errno = 7

export const ENOEXEC: Errno = 8

export const EBADF: Errno = 9

export const ECHILD: Errno = 10

export const EAGAIN: Errno = 11

export const ENOMEM: Errno = 12

export const EACCES: Errno = 13

export const EFAULT: Errno = 14

export const EBUSY: Errno = 16

export const EEXIST: Errno = 17

export const EXDEV: Errno = 18

export const ENODEV: Errno = 19

export const ENOTDIR: Errno = 20

export const EISDIR: Errno = 21

export const EINVAL: Errno = 22

export const ENFILE: Errno = 23

export const EMFILE: Errno = 24

export const ENOTTY: Errno = 25

export const EFBIG: Errno = 27

export const ENOSPC: Errno = 28

export const ESPIPE: Errno = 29

export const EROFS: Errno = 30

export const EMLINK: Errno = 31

export const EPIPE: Errno = 32

export const ENAMETOOLONG: Errno = 36

export const ENOSYS: Errno = 38

export const EDQUOT: Errno = 122

export const EDOM: Errno = 33

export const ERANGE: Errno = 34

export const EDEADLK: Errno = 35

export const ENOLCK: Errno = 37

export const ENOTEMPTY: Errno = 39

export const ELOOP: Errno = 40

export const ENOMSG: Errno = 42

export const EIDRM: Errno = 43

export const ECHRNG: Errno = 44

export const EL2_NSYNC: Errno = 45

export const EL3_HLT: Errno = 46

export const EL3_RST: Errno = 47

export const ELNRNG: Errno = 48

export const EUNATCH: Errno = 49

export const ENOCSI: Errno = 50

export const EL2_HLT: Errno = 51

export const EBADE: Errno = 52

export const EBADR: Errno = 53

export const EXFULL: Errno = 54

export const ENOANO: Errno = 55

export const EBADRQC: Errno = 56

export const EBADSLT: Errno = 57

export const EDEADLOCK: Errno = EDEADLK

export const EBFONT: Errno = 59

export const ENOSTR: Errno = 60

export const ENODATA: Errno = 61

export const ETIME: Errno = 62

export const ENOSR: Errno = 63

export const ENONET: Errno = 64

export const ENOPKG: Errno = 65

export const EREMOTE: Errno = 66

export const ENOLINK: Errno = 67

export const EADV: Errno = 68

export const ESRMNT: Errno = 69

export const ECOMM: Errno = 70

export const EPROTO: Errno = 71

export const EMULTIHOP: Errno = 72

export const EDOTDOT: Errno = 73

export const EBADMSG: Errno = 74

export const EOVERFLOW: Errno = 75

export const ENOTUNIQ: Errno = 76

export const EBADFD: Errno = 77

export const EREMCHG: Errno = 78

export const ELIBACC: Errno = 79

export const ELIBBAD: Errno = 80

export const ELIBSCN: Errno = 81

export const ELIBMAX: Errno = 82

export const ELIBEXEC: Errno = 83

export const EILSEQ: Errno = 84

export const EUSERS: Errno = 87

export const ENOTSOCK: Errno = 88

export const EDESTADDRREQ: Errno = 89

export const EMSGSIZE: Errno = 90

export const EPROTOTYPE: Errno = 91

export const ENOPROTOOPT: Errno = 92

export const EPROTONOSUPPORT: Errno = 93

export const ESOCKTNOSUPPORT: Errno = 94

export const EOPNOTSUPP: Errno = 95

export const EPFNOSUPPORT: Errno = 96

export const EAFNOSUPPORT: Errno = 97

export const EADDRINUSE: Errno = 98

export const EADDRNOTAVAIL: Errno = 99

export const ENETDOWN: Errno = 100

export const ENETUNREACH: Errno = 101

export const ENETRESET: Errno = 102

export const ECONNABORTED: Errno = 103

export const ECONNRESET: Errno = 104

export const ENOBUFS: Errno = 105

export const EISCONN: Errno = 106

export const ENOTCONN: Errno = 107

export const ESHUTDOWN: Errno = 108

export const ETOOMANYREFS: Errno = 109

export const ETIMEDOUT: Errno = 110

export const ECONNREFUSED: Errno = 111

export const EHOSTDOWN: Errno = 112

export const EHOSTUNREACH: Errno = 113

export const EALREADY: Errno = 114

export const EINPROGRESS: Errno = 115

export const ESTALE: Errno = 116

export const ENOTSUP: Errno = EOPNOTSUPP

export const ENOMEDIUM: Errno = 123

export const ECANCELED: Errno = 125

export const ELBIN: Errno = 2048

export const EFTYPE: Errno = 2049

export const ENMFILE: Errno = 2050

export const EPROCLIM: Errno = 2051

export const ENOSHARE: Errno = 2052

export const ECASECLASH: Errno = 2053

export const EWOULDBLOCK: Errno = EAGAIN

// TODO: Auto-generate some day. (Hard-coded in binaries so not likely to change.)
let errorstr: [string; 2054] = [
    "", "Operation not permitted", "No such file or directory", "No such process",
    "Interrupted system call", "I/O error", "No such device or address",
    "Argument list too long", "Exec format error", "Bad file number", "No child processes",
    "Try again", "Out of memory", "Permission denied", "Bad address", "",
    "Device or resource busy", "File exists", "Cross-device link", "No such device",
    "Not a directory", "Is a directory", "Invalid argument", "File table overflow",
    "Too many open files", "Not a typewriter", "", "File too large", "No space left on device",
    "Illegal seek", "Read-only file system", "Too many links", "Broken pipe",
    "Math arg out of domain of func", "Math result not representable", "Deadlock condition",
    "File name too long", "No record locks available", "not implemented on " + runtime::GOOS,
    "Directory not empty", "Too many symbolic links", "", "No message of desired type",
    "Identifier removed", "Channel number out of range", "Level 2 not synchronized",
    "Level 3 halted", "Level 3 reset", "Link number out of range",
    "Protocol driver not attached", "No CSI structure available", "Level 2 halted",
    "Invalid exchange", "Invalid request descriptor", "Exchange full", "No anode",
    "Invalid request code", "Invalid slot", "", "Bad font file fmt", "Device not a stream",
    "No data (for no delay io)", "Timer expired", "Out of streams resources",
    "Machine is not on the network", "Package not installed", "The object is remote",
    "The link has been severed", "Advertise error", "Srmount error",
    "Communication error on send", "Protocol error", "Multihop attempted",
    "Cross mount point (not really error)", "Trying to read unreadable message",
    "Value too large for defined data type", "Given log. name not unique",
    "f.d. invalid for this operation", "Remote address changed",
    "Can't access a needed shared lib", "Accessing a corrupted shared lib",
    ".lib section in a.out corrupted", "Attempting to link in too many libs",
    "Attempting to exec a shared library", "", "", "", "", "Socket operation on non-socket",
    "Destination address required", "Message too long", "Protocol wrong type for socket",
    "Protocol not available", "Unknown protocol", "Socket type not supported",
    "Operation not supported on transport endpoint", "Protocol family not supported",
    "Address family not supported by protocol family", "Address already in use",
    "Address not available", "Network interface is not configured", "Network is unreachable",
    "", "Connection aborted", "Connection reset by peer", "No buffer space available",
    "Socket is already connected", "Socket is not connected",
    "Can't send after socket shutdown", "", "Connection timed out", "Connection refused",
    "Host is down", "Host is unreachable", "Socket already connected",
    "Connection already in progress", "", "", "", "", "", "", "Quota exceeded",
    "No medium (in tape drive)", "", "Operation canceled.", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "Inode is remote (not really error)", "Inappropriate file type or format",
    "No more files", "", "No such host or network path", "Filename exists with different case"
]

let err_eagain: Error = EAGAIN

let err_einval: Error = EINVAL

let err_enoent: Error = ENOENT

// errno_err returns common boxed Errno values, to prevent
// allocations at runtime.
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

let errno_by_code = {
    "EPERM": EPERM,
    "ENOENT": ENOENT,
    "ESRCH": ESRCH,
    "EINTR": EINTR,
    "EIO": EIO,
    "ENXIO": ENXIO,
    "E2BIG": E2_BIG,
    "ENOEXEC": ENOEXEC,
    "EBADF": EBADF,
    "ECHILD": ECHILD,
    "EAGAIN": EAGAIN,
    "ENOMEM": ENOMEM,
    "EACCES": EACCES,
    "EFAULT": EFAULT,
    "EBUSY": EBUSY,
    "EEXIST": EEXIST,
    "EXDEV": EXDEV,
    "ENODEV": ENODEV,
    "ENOTDIR": ENOTDIR,
    "EISDIR": EISDIR,
    "EINVAL": EINVAL,
    "ENFILE": ENFILE,
    "EMFILE": EMFILE,
    "ENOTTY": ENOTTY,
    "EFBIG": EFBIG,
    "ENOSPC": ENOSPC,
    "ESPIPE": ESPIPE,
    "EROFS": EROFS,
    "EMLINK": EMLINK,
    "EPIPE": EPIPE,
    "ENAMETOOLONG": ENAMETOOLONG,
    "ENOSYS": ENOSYS,
    "EDQUOT": EDQUOT,
    "EDOM": EDOM,
    "ERANGE": ERANGE,
    "EDEADLK": EDEADLK,
    "ENOLCK": ENOLCK,
    "ENOTEMPTY": ENOTEMPTY,
    "ELOOP": ELOOP,
    "ENOMSG": ENOMSG,
    "EIDRM": EIDRM,
    "ECHRNG": ECHRNG,
    "EL2NSYNC": EL2_NSYNC,
    "EL3HLT": EL3_HLT,
    "EL3RST": EL3_RST,
    "ELNRNG": ELNRNG,
    "EUNATCH": EUNATCH,
    "ENOCSI": ENOCSI,
    "EL2HLT": EL2_HLT,
    "EBADE": EBADE,
    "EBADR": EBADR,
    "EXFULL": EXFULL,
    "ENOANO": ENOANO,
    "EBADRQC": EBADRQC,
    "EBADSLT": EBADSLT,
    "EDEADLOCK": EDEADLOCK,
    "EBFONT": EBFONT,
    "ENOSTR": ENOSTR,
    "ENODATA": ENODATA,
    "ETIME": ETIME,
    "ENOSR": ENOSR,
    "ENONET": ENONET,
    "ENOPKG": ENOPKG,
    "EREMOTE": EREMOTE,
    "ENOLINK": ENOLINK,
    "EADV": EADV,
    "ESRMNT": ESRMNT,
    "ECOMM": ECOMM,
    "EPROTO": EPROTO,
    "EMULTIHOP": EMULTIHOP,
    "EDOTDOT": EDOTDOT,
    "EBADMSG": EBADMSG,
    "EOVERFLOW": EOVERFLOW,
    "ENOTUNIQ": ENOTUNIQ,
    "EBADFD": EBADFD,
    "EREMCHG": EREMCHG,
    "ELIBACC": ELIBACC,
    "ELIBBAD": ELIBBAD,
    "ELIBSCN": ELIBSCN,
    "ELIBMAX": ELIBMAX,
    "ELIBEXEC": ELIBEXEC,
    "EILSEQ": EILSEQ,
    "EUSERS": EUSERS,
    "ENOTSOCK": ENOTSOCK,
    "EDESTADDRREQ": EDESTADDRREQ,
    "EMSGSIZE": EMSGSIZE,
    "EPROTOTYPE": EPROTOTYPE,
    "ENOPROTOOPT": ENOPROTOOPT,
    "EPROTONOSUPPORT": EPROTONOSUPPORT,
    "ESOCKTNOSUPPORT": ESOCKTNOSUPPORT,
    "EOPNOTSUPP": EOPNOTSUPP,
    "EPFNOSUPPORT": EPFNOSUPPORT,
    "EAFNOSUPPORT": EAFNOSUPPORT,
    "EADDRINUSE": EADDRINUSE,
    "EADDRNOTAVAIL": EADDRNOTAVAIL,
    "ENETDOWN": ENETDOWN,
    "ENETUNREACH": ENETUNREACH,
    "ENETRESET": ENETRESET,
    "ECONNABORTED": ECONNABORTED,
    "ECONNRESET": ECONNRESET,
    "ENOBUFS": ENOBUFS,
    "EISCONN": EISCONN,
    "ENOTCONN": ENOTCONN,
    "ESHUTDOWN": ESHUTDOWN,
    "ETOOMANYREFS": ETOOMANYREFS,
    "ETIMEDOUT": ETIMEDOUT,
    "ECONNREFUSED": ECONNREFUSED,
    "EHOSTDOWN": EHOSTDOWN,
    "EHOSTUNREACH": EHOSTUNREACH,
    "EALREADY": EALREADY,
    "EINPROGRESS": EINPROGRESS,
    "ESTALE": ESTALE,
    "ENOTSUP": ENOTSUP,
    "ENOMEDIUM": ENOMEDIUM,
    "ECANCELED": ECANCELED,
    "ELBIN": ELBIN,
    "EFTYPE": EFTYPE,
    "ENMFILE": ENMFILE,
    "EPROCLIM": EPROCLIM,
    "ENOSHARE": ENOSHARE,
    "ECASECLASH": ECASECLASH,
    "EWOULDBLOCK": EWOULDBLOCK,
}
