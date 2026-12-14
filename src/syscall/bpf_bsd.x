// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || netbsd || openbsd
// Berkeley packet filter for BSD variants

// Translated from go1.27.5 src/syscall/bpf_bsd.go
module syscall

import unsafe

// Deprecated: Use golang.org/x/net/bpf instead.
export function bpf_stmt(code: integer, k: integer) -> &BpfInsn {
    return &BpfInsn { code: code as uint16, k: k as uint32 }
}

// Deprecated: Use golang.org/x/net/bpf instead.
export function bpf_jump(code: integer, k: integer, jt: integer, jf: integer) -> &BpfInsn {
    return &BpfInsn { code: code as uint16, jt: jt as uint8, jf: jf as uint8, k: k as uint32 }
}

// Deprecated: Use golang.org/x/net/bpf instead.
export function bpf_buflen(fd: integer) -> (integer, Error) {
    let mutable l: integer = 0
    let err = ioctl_ptr(fd, BIOCGBLEN, (&l) as unsafe::Pointer)
    if err != nil {
        return (0, err)
    }
    return (l, nil)
}

// Deprecated: Use golang.org/x/net/bpf instead.
export function set_bpf_buflen(fd: integer, mutable l: integer) -> (integer, Error) {
    let err = ioctl_ptr(fd, BIOCSBLEN, (&l) as unsafe::Pointer)
    if err != nil {
        return (0, err)
    }
    return (l, nil)
}

// Deprecated: Use golang.org/x/net/bpf instead.
export function bpf_datalink(fd: integer) -> (integer, Error) {
    let mutable t: integer = 0
    let err = ioctl_ptr(fd, BIOCGDLT, (&t) as unsafe::Pointer)
    if err != nil {
        return (0, err)
    }
    return (t, nil)
}

// Deprecated: Use golang.org/x/net/bpf instead.
export function set_bpf_datalink(fd: integer, mutable t: integer) -> (integer, Error) {
    let err = ioctl_ptr(fd, BIOCSDLT, (&t) as unsafe::Pointer)
    if err != nil {
        return (0, err)
    }
    return (t, nil)
}

// Deprecated: Use golang.org/x/net/bpf instead.
export function set_bpf_promisc(fd: integer, mutable m: integer) -> Error {
    let err = ioctl_ptr(fd, BIOCPROMISC, (&m) as unsafe::Pointer)
    if err != nil {
        return err
    }
    return nil
}

// Deprecated: Use golang.org/x/net/bpf instead.
export function flush_bpf(fd: integer) -> Error {
    let err = ioctl_ptr(fd, BIOCFLUSH, nil)
    if err != nil {
        return err
    }
    return nil
}

struct Ivalue {
    name: [byte; 16],
    value: int16,
}

// Deprecated: Use golang.org/x/net/bpf instead.
export function bpf_interface(fd: integer, name: string) -> (string, Error) {
    let mutable iv = Ivalue {}
    let err = ioctl_ptr(fd, BIOCGETIF, (&iv) as unsafe::Pointer)
    if err != nil {
        return ("", err)
    }
    return (name, nil)
}

// Deprecated: Use golang.org/x/net/bpf instead.
export function set_bpf_interface(fd: integer, name: string) -> Error {
    let mutable iv = Ivalue {}
    iv.name[..].copy_from(name as [byte])
    let err = ioctl_ptr(fd, BIOCSETIF, (&iv) as unsafe::Pointer)
    if err != nil {
        return err
    }
    return nil
}

// Deprecated: Use golang.org/x/net/bpf instead.
export function bpf_timeout(fd: integer) -> (&Timeval, Error) {
    let mutable tv = Timeval {}
    let err = ioctl_ptr(fd, BIOCGRTIMEOUT, (&tv) as unsafe::Pointer)
    if err != nil {
        return (nil, err)
    }
    return (&tv, nil)
}

// Deprecated: Use golang.org/x/net/bpf instead.
export function set_bpf_timeout(fd: integer, tv: &Timeval) -> Error {
    let err = ioctl_ptr(fd, BIOCSRTIMEOUT, tv as unsafe::Pointer)
    if err != nil {
        return err
    }
    return nil
}

// Deprecated: Use golang.org/x/net/bpf instead.
export function bpf_stats(fd: integer) -> (&BpfStat, Error) {
    let mutable s = BpfStat {}
    let err = ioctl_ptr(fd, BIOCGSTATS, (&s) as unsafe::Pointer)
    if err != nil {
        return (nil, err)
    }
    return (&s, nil)
}

// Deprecated: Use golang.org/x/net/bpf instead.
export function set_bpf_immediate(fd: integer, mutable m: integer) -> Error {
    let err = ioctl_ptr(fd, BIOCIMMEDIATE, (&m) as unsafe::Pointer)
    if err != nil {
        return err
    }
    return nil
}

// Deprecated: Use golang.org/x/net/bpf instead.
export function set_bpf(fd: integer, mutable i: [BpfInsn]) -> Error {
    let mutable p = BpfProgram {}
    p.len = i.length() as uint32
    p.insns = (&i[0]) as unsafe::Pointer as &BpfInsn
    let err = ioctl_ptr(fd, BIOCSETF, (&p) as unsafe::Pointer)
    if err != nil {
        return err
    }
    return nil
}

// Deprecated: Use golang.org/x/net/bpf instead.
export function check_bpf_version(fd: integer) -> Error {
    let mutable v = BpfVersion {}
    let err = ioctl_ptr(fd, BIOCVERSION, (&v) as unsafe::Pointer)
    if err != nil {
        return err
    }
    if v.major != BPF_MAJOR_VERSION or v.minor != BPF_MINOR_VERSION {
        return EINVAL
    }
    return nil
}

// Deprecated: Use golang.org/x/net/bpf instead.
export function bpf_headercmpl(fd: integer) -> (integer, Error) {
    let mutable f: integer = 0
    let err = ioctl_ptr(fd, BIOCGHDRCMPLT, (&f) as unsafe::Pointer)
    if err != nil {
        return (0, err)
    }
    return (f, nil)
}

// Deprecated: Use golang.org/x/net/bpf instead.
export function set_bpf_headercmpl(fd: integer, mutable f: integer) -> Error {
    let err = ioctl_ptr(fd, BIOCSHDRCMPLT, (&f) as unsafe::Pointer)
    if err != nil {
        return err
    }
    return nil
}
