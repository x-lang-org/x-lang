// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build zos

// X 0.0.3 — src/cmd/vendor/golang.org/x/sys/unix/bpxsvc_zos.x
module unix

import bytes
import fmt
import unsafe

//x:noescape
extern function bpxcall(plist: [unsafe::Pointer], bpx_offset: int64)

//x:linkname a2e cmd/vendor/golang.org/x/sys/unix.A2e
//x:noescape
export extern function a2e(_: [byte])

//x:linkname e2a cmd/vendor/golang.org/x/sys/unix.E2a
//x:noescape
export extern function e2a(_: [byte])

export const BPX4_STA = 192

export const BPX4_FST = 104

export const BPX4_LST = 132

export const BPX4_OPN = 156

export const BPX4_CLO = 72

export const BPX4_CHR = 500

export const BPX4_FCR = 504

export const BPX4_LCR = 1180

export const BPX4_CTW = 492

export const BPX4_GTH = 1056

export const BPX4_PTQ = 412

export const BPX4_PTR = 320

// options
// byte1
export const BPX_OPNFHIGH = 0x80

// byte2
export const BPX_OPNFEXEC = 0x80

// byte3
export const BPX_O_NOLARGEFILE = 0x08

export const BPX_O_LARGEFILE = 0x04

export const BPX_O_ASYNCSIG = 0x02

export const BPX_O_SYNC = 0x01

// byte4
export const BPX_O_CREXCL = 0xc0

export const BPX_O_CREAT = 0x80

export const BPX_O_EXCL = 0x40

export const BPX_O_NOCTTY = 0x20

export const BPX_O_TRUNC = 0x10

export const BPX_O_APPEND = 0x08

export const BPX_O_NONBLOCK = 0x04

export const BPX_FNDELAY = 0x04

export const BPX_O_RDWR = 0x03

export const BPX_O_RDONLY = 0x02

export const BPX_O_WRONLY = 0x01

export const BPX_O_ACCMODE = 0x03

export const BPX_O_GETFL = 0x0f

// mode
// byte1 (file type)
export const BPX_FT_DIR = 1

export const BPX_FT_CHARSPEC = 2

export const BPX_FT_REGFILE = 3

export const BPX_FT_FIFO = 4

export const BPX_FT_SYMLINK = 5

export const BPX_FT_SOCKET = 6

// byte3
export const BPX_S_ISUID = 0x08

export const BPX_S_ISGID = 0x04

export const BPX_S_ISVTX = 0x02

export const BPX_S_IRWXU1 = 0x01

export const BPX_S_IRUSR = 0x01

// byte4
export const BPX_S_IRWXU2 = 0xc0

export const BPX_S_IWUSR = 0x80

export const BPX_S_IXUSR = 0x40

export const BPX_S_IRWXG = 0x38

export const BPX_S_IRGRP = 0x20

export const BPX_S_IWGRP = 0x10

export const BPX_S_IXGRP = 0x08

export const BPX_S_IRWXOX = 0x07

export const BPX_S_IROTH = 0x04

export const BPX_S_IWOTH = 0x02

export const BPX_S_IXOTH = 0x01

export const CW_INTRPT = 1

export const CW_CONDVAR = 32

export const CW_TIMEOUT = 64

export const PGTHA_NEXT = 2

export const PGTHA_CURRENT = 1

export const PGTHA_FIRST = 0

export const PGTHA_LAST = 3

export const PGTHA_PROCESS = 0x80

export const PGTHA_CONTTY = 0x40

export const PGTHA_PATH = 0x20

export const PGTHA_COMMAND = 0x10

export const PGTHA_FILEDATA = 0x08

export const PGTHA_THREAD = 0x04

export const PGTHA_PTAG = 0x02

export const PGTHA_COMMANDLONG = 0x01

export const PGTHA_THREADFAST = 0x80

export const PGTHA_FILEPATH = 0x40

export const PGTHA_THDSIGMASK = 0x20

// thread quiece mode
export const QUIESCE_TERM: int32 = 1

export const QUIESCE_FORCE: int32 = 2

export const QUIESCE_QUERY: int32 = 3

export const QUIESCE_FREEZE: int32 = 4

export const QUIESCE_UNFREEZE: int32 = 5

export const FREEZE_THIS_THREAD: int32 = 6

export const FREEZE_EXIT: int32 = 8

export const QUIESCE_SRB: int32 = 9

export struct Pgtha {
    export pid: uint32,
    export tid0: uint32,
    export tid1: uint32,
    export accesspid: byte,
    export accesstid: byte,
    export accessasid: uint16,
    export loginname: [byte; 8],
    export flag1: byte,
    export flag1b2: byte,
}

export struct Bpxystat_t {
    export st_id: [uint8; 4],
    export st_length: uint16,
    export st_version: uint16,
    export st_mode: uint32,
    export st_ino: uint32,
    export st_dev: uint32,
    export st_nlink: uint32,
    export st_uid: uint32,
    export st_gid: uint32,
    export st_size: uint64,
    export st_atime: uint32,
    export st_mtime: uint32,
    export st_ctime: uint32,
    export st_rdev: uint32,
    export st_auditoraudit: uint32,
    export st_useraudit: uint32,
    export st_blksize: uint32,
    export st_createtime: uint32,
    export st_auditid: [uint32; 4],
    export st_res01: uint32,
    export ft_ccsid: uint16,
    export ft_flags: uint16,
    export st_res01a: [uint32; 2],
    export st_res02: uint32,
    export st_blocks: uint32,
    export st_opaque: [uint8; 3],
    export st_visible: uint8,
    export st_reftime: uint32,
    export st_fid: uint64,
    export st_filefmt: uint8,
    export st_fspflag2: uint8,
    export st_res03: [uint8; 2],
    export st_ctimemsec: uint32,
    export st_seclabel: [uint8; 8],
    export st_res04: [uint8; 4],
    _: uint32,
    export st_atime64: uint64,
    export st_mtime64: uint64,
    export st_ctime64: uint64,
    export st_createtime64: uint64,
    export st_reftime64: uint64,
    _: uint64,
    export st_res05: [uint8; 16],
}

export struct BpxFilestatus {
    export oflag1: byte,
    export oflag2: byte,
    export oflag3: byte,
    export oflag4: byte,
}

export struct BpxMode {
    export ftype: byte,
    export mode1: byte,
    export mode2: byte,
    export mode3: byte,
}

// Thr attribute structure for extended attributes
export struct Bpxyatt_t {
    export att_id: [uint8; 4],
    export att_version: uint16,
    export att_res01: [uint8; 2],
    export att_setflags1: uint8,
    export att_setflags2: uint8,
    export att_setflags3: uint8,
    export att_setflags4: uint8,
    export att_mode: uint32,
    export att_uid: uint32,
    export att_gid: uint32,
    export att_opaquemask: [uint8; 3],
    export att_visblmaskres: uint8,
    export att_opaque: [uint8; 3],
    export att_visibleres: uint8,
    export att_size_h: uint32,
    export att_size_l: uint32,
    export att_atime: uint32,
    export att_mtime: uint32,
    export att_auditoraudit: uint32,
    export att_useraudit: uint32,
    export att_ctime: uint32,
    export att_reftime: uint32,
    export att_filefmt: uint8,
    export att_res02: [uint8; 3],
    export att_filetag: uint32,
    export att_res03: [uint8; 8],
    export att_atime64: uint64,
    export att_mtime64: uint64,
    export att_ctime64: uint64,
    export att_reftime64: uint64,
    export att_seclabel: [uint8; 8],
    export att_ver3res02: [uint8; 8],
}

//x:linkname bpx_open cmd/vendor/golang.org/x/sys/unix.BpxOpen
export function bpx_open(name: string, options: &BpxFilestatus, mode: &BpxMode) -> (int32, int32, int32) {
    let mutable rv: int32 = 0
    let mutable rc: int32 = 0
    let mutable rn: int32 = 0
    if name.length() < 1024 {
        let mutable namebuf: [byte; 1024] = ([byte; 1024])::zero()
        let mutable sz = namebuf[..].copy_from(name) as int32
        a2e(namebuf[..<sz])
        let mutable parms: [unsafe::Pointer; 7] = ([unsafe::Pointer; 7])::zero()
        parms[0] = (&sz) as unsafe::Pointer
        parms[1] = (&namebuf[0]) as unsafe::Pointer
        parms[2] = options as unsafe::Pointer
        parms[3] = mode as unsafe::Pointer
        parms[4] = (&rv) as unsafe::Pointer
        parms[5] = (&rc) as unsafe::Pointer
        parms[6] = (&rn) as unsafe::Pointer
        bpxcall(parms[..], BPX4_OPN)
        return (rv, rc, rn)
    }
    return (-1, -1, -1)
}

//x:linkname bpx_close cmd/vendor/golang.org/x/sys/unix.BpxClose
export function bpx_close(mutable fd: int32) -> (int32, int32, int32) {
    let mutable rv: int32 = 0
    let mutable rc: int32 = 0
    let mutable rn: int32 = 0
    let mutable parms: [unsafe::Pointer; 4] = ([unsafe::Pointer; 4])::zero()
    parms[0] = (&fd) as unsafe::Pointer
    parms[1] = (&rv) as unsafe::Pointer
    parms[2] = (&rc) as unsafe::Pointer
    parms[3] = (&rn) as unsafe::Pointer
    bpxcall(parms[..], BPX4_CLO)
    return (rv, rc, rn)
}

//x:linkname bpx_file_f_stat cmd/vendor/golang.org/x/sys/unix.BpxFileFStat
export function bpx_file_f_stat(mutable fd: int32, mutable st: &Bpxystat_t) -> (int32, int32, int32) {
    let mutable rv: int32 = 0
    let mutable rc: int32 = 0
    let mutable rn: int32 = 0
    st.st_id = ([uint8; 4]) { 0xe2, 0xe3, 0xc1, 0xe3 }
    st.st_version = 2
    let mutable stat_sz = unsafe::sizeof(*st) as uint32
    let mutable parms: [unsafe::Pointer; 6] = ([unsafe::Pointer; 6])::zero()
    parms[0] = (&fd) as unsafe::Pointer
    parms[1] = (&stat_sz) as unsafe::Pointer
    parms[2] = st as unsafe::Pointer
    parms[3] = (&rv) as unsafe::Pointer
    parms[4] = (&rc) as unsafe::Pointer
    parms[5] = (&rn) as unsafe::Pointer
    bpxcall(parms[..], BPX4_FST)
    return (rv, rc, rn)
}

//x:linkname bpx_file_stat cmd/vendor/golang.org/x/sys/unix.BpxFileStat
export function bpx_file_stat(name: string, mutable st: &Bpxystat_t) -> (int32, int32, int32) {
    let mutable rv: int32 = 0
    let mutable rc: int32 = 0
    let mutable rn: int32 = 0
    if name.length() < 1024 {
        let mutable namebuf: [byte; 1024] = ([byte; 1024])::zero()
        let mutable sz = namebuf[..].copy_from(name) as int32
        a2e(namebuf[..<sz])
        st.st_id = ([uint8; 4]) { 0xe2, 0xe3, 0xc1, 0xe3 }
        st.st_version = 2
        let mutable stat_sz = unsafe::sizeof(*st) as uint32
        let mutable parms: [unsafe::Pointer; 7] = ([unsafe::Pointer; 7])::zero()
        parms[0] = (&sz) as unsafe::Pointer
        parms[1] = (&namebuf[0]) as unsafe::Pointer
        parms[2] = (&stat_sz) as unsafe::Pointer
        parms[3] = st as unsafe::Pointer
        parms[4] = (&rv) as unsafe::Pointer
        parms[5] = (&rc) as unsafe::Pointer
        parms[6] = (&rn) as unsafe::Pointer
        bpxcall(parms[..], BPX4_STA)
        return (rv, rc, rn)
    }
    return (-1, -1, -1)
}

//x:linkname bpx_file_l_stat cmd/vendor/golang.org/x/sys/unix.BpxFileLStat
export function bpx_file_l_stat(name: string, mutable st: &Bpxystat_t) -> (int32, int32, int32) {
    let mutable rv: int32 = 0
    let mutable rc: int32 = 0
    let mutable rn: int32 = 0
    if name.length() < 1024 {
        let mutable namebuf: [byte; 1024] = ([byte; 1024])::zero()
        let mutable sz = namebuf[..].copy_from(name) as int32
        a2e(namebuf[..<sz])
        st.st_id = ([uint8; 4]) { 0xe2, 0xe3, 0xc1, 0xe3 }
        st.st_version = 2
        let mutable stat_sz = unsafe::sizeof(*st) as uint32
        let mutable parms: [unsafe::Pointer; 7] = ([unsafe::Pointer; 7])::zero()
        parms[0] = (&sz) as unsafe::Pointer
        parms[1] = (&namebuf[0]) as unsafe::Pointer
        parms[2] = (&stat_sz) as unsafe::Pointer
        parms[3] = st as unsafe::Pointer
        parms[4] = (&rv) as unsafe::Pointer
        parms[5] = (&rc) as unsafe::Pointer
        parms[6] = (&rn) as unsafe::Pointer
        bpxcall(parms[..], BPX4_LST)
        return (rv, rc, rn)
    }
    return (-1, -1, -1)
}

//x:linkname bpx_chattr cmd/vendor/golang.org/x/sys/unix.BpxChattr
export function bpx_chattr(path: string, attr: &Bpxyatt_t) -> (int32, int32, int32) {
    let mutable rv: int32 = 0
    let mutable rc: int32 = 0
    let mutable rn: int32 = 0
    if path.length() >= 1024 {
        return (-1, -1, -1)
    }
    let mutable namebuf: [byte; 1024] = ([byte; 1024])::zero()
    let mutable sz = namebuf[..].copy_from(path) as int32
    a2e(namebuf[..<sz])
    let mutable attr_sz = unsafe::sizeof(*attr) as uint32
    let mutable parms: [unsafe::Pointer; 7] = ([unsafe::Pointer; 7])::zero()
    parms[0] = (&sz) as unsafe::Pointer
    parms[1] = (&namebuf[0]) as unsafe::Pointer
    parms[2] = (&attr_sz) as unsafe::Pointer
    parms[3] = attr as unsafe::Pointer
    parms[4] = (&rv) as unsafe::Pointer
    parms[5] = (&rc) as unsafe::Pointer
    parms[6] = (&rn) as unsafe::Pointer
    bpxcall(parms[..], BPX4_CHR)
    return (rv, rc, rn)
}

//x:linkname bpx_lchattr cmd/vendor/golang.org/x/sys/unix.BpxLchattr
export function bpx_lchattr(path: string, attr: &Bpxyatt_t) -> (int32, int32, int32) {
    let mutable rv: int32 = 0
    let mutable rc: int32 = 0
    let mutable rn: int32 = 0
    if path.length() >= 1024 {
        return (-1, -1, -1)
    }
    let mutable namebuf: [byte; 1024] = ([byte; 1024])::zero()
    let mutable sz = namebuf[..].copy_from(path) as int32
    a2e(namebuf[..<sz])
    let mutable attr_sz = unsafe::sizeof(*attr) as uint32
    let mutable parms: [unsafe::Pointer; 7] = ([unsafe::Pointer; 7])::zero()
    parms[0] = (&sz) as unsafe::Pointer
    parms[1] = (&namebuf[0]) as unsafe::Pointer
    parms[2] = (&attr_sz) as unsafe::Pointer
    parms[3] = attr as unsafe::Pointer
    parms[4] = (&rv) as unsafe::Pointer
    parms[5] = (&rc) as unsafe::Pointer
    parms[6] = (&rn) as unsafe::Pointer
    bpxcall(parms[..], BPX4_LCR)
    return (rv, rc, rn)
}

//x:linkname bpx_fchattr cmd/vendor/golang.org/x/sys/unix.BpxFchattr
export function bpx_fchattr(mutable fd: int32, attr: &Bpxyatt_t) -> (int32, int32, int32) {
    let mutable rv: int32 = 0
    let mutable rc: int32 = 0
    let mutable rn: int32 = 0
    let mutable attr_sz = unsafe::sizeof(*attr) as uint32
    let mutable parms: [unsafe::Pointer; 6] = ([unsafe::Pointer; 6])::zero()
    parms[0] = (&fd) as unsafe::Pointer
    parms[1] = (&attr_sz) as unsafe::Pointer
    parms[2] = attr as unsafe::Pointer
    parms[3] = (&rv) as unsafe::Pointer
    parms[4] = (&rc) as unsafe::Pointer
    parms[5] = (&rn) as unsafe::Pointer
    bpxcall(parms[..], BPX4_FCR)
    return (rv, rc, rn)
}

//x:linkname bpx_cond_timed_wait cmd/vendor/golang.org/x/sys/unix.BpxCondTimedWait
export function bpx_cond_timed_wait(mutable sec: uint32, mutable nsec: uint32, mutable events: uint32, secrem: &uint32, nsecrem: &uint32) -> (int32, int32, int32) {
    let mutable rv: int32 = 0
    let mutable rc: int32 = 0
    let mutable rn: int32 = 0
    let mutable parms: [unsafe::Pointer; 8] = ([unsafe::Pointer; 8])::zero()
    parms[0] = (&sec) as unsafe::Pointer
    parms[1] = (&nsec) as unsafe::Pointer
    parms[2] = (&events) as unsafe::Pointer
    parms[3] = secrem as unsafe::Pointer
    parms[4] = nsecrem as unsafe::Pointer
    parms[5] = (&rv) as unsafe::Pointer
    parms[6] = (&rc) as unsafe::Pointer
    parms[7] = (&rn) as unsafe::Pointer
    bpxcall(parms[..], BPX4_CTW)
    return (rv, rc, rn)
}

//x:linkname bpx_getthent cmd/vendor/golang.org/x/sys/unix.BpxGetthent
export function bpx_getthent(mutable in: &Pgtha, outlen: &uint32, mutable out: unsafe::Pointer) -> (int32, int32, int32) {
    let mutable rv: int32 = 0
    let mutable rc: int32 = 0
    let mutable rn: int32 = 0
    let mutable parms: [unsafe::Pointer; 7] = ([unsafe::Pointer; 7])::zero()
    let mutable inlen = 26 as uint32
    parms[0] = (&inlen) as unsafe::Pointer
    parms[1] = (&in) as unsafe::Pointer
    parms[2] = outlen as unsafe::Pointer
    parms[3] = (&out) as unsafe::Pointer
    parms[4] = (&rv) as unsafe::Pointer
    parms[5] = (&rc) as unsafe::Pointer
    parms[6] = (&rn) as unsafe::Pointer
    bpxcall(parms[..], BPX4_GTH)
    return (rv, rc, rn)
}

//x:linkname zos_jobname cmd/vendor/golang.org/x/sys/unix.ZosJobname
export function zos_jobname() -> (string, Error) {
    let mutable jobname: string = ""
    let mutable err: Error = nil
    let mutable pgtha = Pgtha {}
    pgtha.pid = getpid() as uint32
    pgtha.accesspid = PGTHA_CURRENT
    pgtha.flag1 = PGTHA_PROCESS
    let mutable out: [byte; 256] = ([byte; 256])::zero()
    let mutable outlen: uint32 = 0
    outlen = 256
    let (rv, rc, rn) = bpx_getthent(&pgtha, &outlen, (&out[0]) as unsafe::Pointer)
    if rv == 0 {
        let gthc: [byte] = [0x87, 0xa3, 0x88, 0x83]
        let ix = bytes::index(out[..], gthc)
        if ix == -1 {
            err = fmt::errorf("BPX4GTH: gthc return data not found")
            return (jobname, err)
        }
        let jn = out[ix + 80..<ix + 88]
        e2a(jn)
        jobname = bytes::trim_right(jn, " ") as string
    } else {
        err = fmt::errorf("BPX4GTH: rc=%d errno=%d reason=code=0x%x", rv, rc, rn)
    }
    return (jobname, err)
}

//x:linkname bpx4ptq cmd/vendor/golang.org/x/sys/unix.Bpx4ptq
export function bpx4ptq(mutable code: int32, data: string) -> (int32, int32, int32) {
    let mutable rv: int32 = 0
    let mutable rc: int32 = 0
    let mutable rn: int32 = 0
    let mutable userdata: [byte; 8] = ([byte; 8])::zero()
    let mutable parms: [unsafe::Pointer; 5] = ([unsafe::Pointer; 5])::zero()
    userdata[..].copy_from(data + "        ")
    a2e(userdata[..])
    parms[0] = (&code) as unsafe::Pointer
    parms[1] = (&userdata[0]) as unsafe::Pointer
    parms[2] = (&rv) as unsafe::Pointer
    parms[3] = (&rc) as unsafe::Pointer
    parms[4] = (&rn) as unsafe::Pointer
    bpxcall(parms[..], BPX4_PTQ)
    return (rv, rc, rn)
}

export const PT_TRACE_ME = 0

export const PT_READ_I = 1

export const PT_READ_D = 2

export const PT_READ_U = 3

export const PT_WRITE_I = 4

export const PT_WRITE_D = 5

export const PT_CONTINUE = 7

export const PT_KILL = 8

export const PT_READ_GPR = 11

export const PT_READ_FPR = 12

export const PT_READ_VR = 13

export const PT_WRITE_GPR = 14

export const PT_WRITE_FPR = 15

export const PT_WRITE_VR = 16

export const PT_READ_BLOCK = 17

export const PT_WRITE_BLOCK = 19

export const PT_READ_GPRH = 20

export const PT_WRITE_GPRH = 21

export const PT_REGHSET = 22

export const PT_ATTACH = 30

export const PT_DETACH = 31

export const PT_REGSET = 32

export const PT_REATTACH = 33

export const PT_LDINFO = 34

export const PT_MULTI = 35

export const PT_LD64_INFO = 36

export const PT_BLOCKREQ = 40

export const PT_THREAD_INFO = 60

export const PT_THREAD_MODIFY = 61

export const PT_THREAD_READ_FOCUS = 62

export const PT_THREAD_WRITE_FOCUS = 63

export const PT_THREAD_HOLD = 64

export const PT_THREAD_SIGNAL = 65

export const PT_EXPLAIN = 66

export const PT_EVENTS = 67

export const PT_THREAD_INFO_EXTENDED = 68

export const PT_REATTACH2 = 71

export const PT_CAPTURE = 72

export const PT_UNCAPTURE = 73

export const PT_GET_THREAD_TCB = 74

export const PT_GET_ALET = 75

export const PT_SWAPIN = 76

export const PT_EXTENDED_EVENT = 98

export const PT_RECOVER = 99

export const PT_GPR0 = 0

export const PT_GPR1 = 1

export const PT_GPR2 = 2

export const PT_GPR3 = 3

export const PT_GPR4 = 4

export const PT_GPR5 = 5

export const PT_GPR6 = 6

export const PT_GPR7 = 7

export const PT_GPR8 = 8

export const PT_GPR9 = 9

export const PT_GPR10 = 10

export const PT_GPR11 = 11

export const PT_GPR12 = 12

export const PT_GPR13 = 13

export const PT_GPR14 = 14

export const PT_GPR15 = 15

export const PT_FPR0 = 16

export const PT_FPR1 = 17

export const PT_FPR2 = 18

export const PT_FPR3 = 19

export const PT_FPR4 = 20

export const PT_FPR5 = 21

export const PT_FPR6 = 22

export const PT_FPR7 = 23

export const PT_FPR8 = 24

export const PT_FPR9 = 25

export const PT_FPR10 = 26

export const PT_FPR11 = 27

export const PT_FPR12 = 28

export const PT_FPR13 = 29

export const PT_FPR14 = 30

export const PT_FPR15 = 31

export const PT_FPC = 32

export const PT_PSW = 40

export const PT_PSW0 = 40

export const PT_PSW1 = 41

export const PT_CR0 = 42

export const PT_CR1 = 43

export const PT_CR2 = 44

export const PT_CR3 = 45

export const PT_CR4 = 46

export const PT_CR5 = 47

export const PT_CR6 = 48

export const PT_CR7 = 49

export const PT_CR8 = 50

export const PT_CR9 = 51

export const PT_CR10 = 52

export const PT_CR11 = 53

export const PT_CR12 = 54

export const PT_CR13 = 55

export const PT_CR14 = 56

export const PT_CR15 = 57

export const PT_GPRH0 = 58

export const PT_GPRH1 = 59

export const PT_GPRH2 = 60

export const PT_GPRH3 = 61

export const PT_GPRH4 = 62

export const PT_GPRH5 = 63

export const PT_GPRH6 = 64

export const PT_GPRH7 = 65

export const PT_GPRH8 = 66

export const PT_GPRH9 = 67

export const PT_GPRH10 = 68

export const PT_GPRH11 = 69

export const PT_GPRH12 = 70

export const PT_GPRH13 = 71

export const PT_GPRH14 = 72

export const PT_GPRH15 = 73

export const PT_VR0 = 74

export const PT_VR1 = 75

export const PT_VR2 = 76

export const PT_VR3 = 77

export const PT_VR4 = 78

export const PT_VR5 = 79

export const PT_VR6 = 80

export const PT_VR7 = 81

export const PT_VR8 = 82

export const PT_VR9 = 83

export const PT_VR10 = 84

export const PT_VR11 = 85

export const PT_VR12 = 86

export const PT_VR13 = 87

export const PT_VR14 = 88

export const PT_VR15 = 89

export const PT_VR16 = 90

export const PT_VR17 = 91

export const PT_VR18 = 92

export const PT_VR19 = 93

export const PT_VR20 = 94

export const PT_VR21 = 95

export const PT_VR22 = 96

export const PT_VR23 = 97

export const PT_VR24 = 98

export const PT_VR25 = 99

export const PT_VR26 = 100

export const PT_VR27 = 101

export const PT_VR28 = 102

export const PT_VR29 = 103

export const PT_VR30 = 104

export const PT_VR31 = 105

export const PT_PSWG = 106

export const PT_PSWG0 = 106

export const PT_PSWG1 = 107

export const PT_PSWG2 = 108

export const PT_PSWG3 = 109

//x:linkname bpx4ptr cmd/vendor/golang.org/x/sys/unix.Bpx4ptr
export function bpx4ptr(mutable request: int32, mutable pid: int32, mutable addr: unsafe::Pointer, mutable data: unsafe::Pointer, mutable buffer: unsafe::Pointer) -> (int32, int32, int32) {
    let mutable rv: int32 = 0
    let mutable rc: int32 = 0
    let mutable rn: int32 = 0
    let mutable parms: [unsafe::Pointer; 8] = ([unsafe::Pointer; 8])::zero()
    parms[0] = (&request) as unsafe::Pointer
    parms[1] = (&pid) as unsafe::Pointer
    parms[2] = (&addr) as unsafe::Pointer
    parms[3] = (&data) as unsafe::Pointer
    parms[4] = (&buffer) as unsafe::Pointer
    parms[5] = (&rv) as unsafe::Pointer
    parms[6] = (&rc) as unsafe::Pointer
    parms[7] = (&rn) as unsafe::Pointer
    bpxcall(parms[..], BPX4_PTR)
    return (rv, rc, rn)
}

//x:linkname copy_u8 cmd/vendor/golang.org/x/sys/unix.copyU8
function copy_u8(val: uint8, mutable dest: [uint8]) -> integer {
    if dest.length() < 1 {
        return 0
    }
    dest[0] = val
    return 1
}

//x:linkname copy_u8_arr cmd/vendor/golang.org/x/sys/unix.copyU8Arr
function copy_u8_arr(src: [uint8], mutable dest: [uint8]) -> integer {
    if dest.length() < src.length() {
        return 0
    }
    for (i, v) in src {
        dest[i] = v
    }
    return src.length()
}

//x:linkname copy_u16 cmd/vendor/golang.org/x/sys/unix.copyU16
function copy_u16(val: uint16, mutable dest: [uint16]) -> integer {
    if dest.length() < 1 {
        return 0
    }
    dest[0] = val
    return 1
}

//x:linkname copy_u32 cmd/vendor/golang.org/x/sys/unix.copyU32
function copy_u32(val: uint32, mutable dest: [uint32]) -> integer {
    if dest.length() < 1 {
        return 0
    }
    dest[0] = val
    return 1
}

//x:linkname copy_u32_arr cmd/vendor/golang.org/x/sys/unix.copyU32Arr
function copy_u32_arr(src: [uint32], mutable dest: [uint32]) -> integer {
    if dest.length() < src.length() {
        return 0
    }
    for (i, v) in src {
        dest[i] = v
    }
    return src.length()
}

//x:linkname copy_u64 cmd/vendor/golang.org/x/sys/unix.copyU64
function copy_u64(val: uint64, mutable dest: [uint64]) -> integer {
    if dest.length() < 1 {
        return 0
    }
    dest[0] = val
    return 1
}
