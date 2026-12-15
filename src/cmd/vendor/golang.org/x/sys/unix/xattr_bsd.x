// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build freebsd || netbsd

// X 0.0.2 — src/cmd/vendor/golang.org/x/sys/unix/xattr_bsd.x
module unix

import strings
import unsafe

function xattrnamespace(fullattr: string) -> (integer, string, Error) {
    let mutable attr: string = ""
    let s = strings::index_byte(fullattr, '.')
    if s == -1 {
        return (-1, "", ENOATTR)
    }
    let namespace = fullattr[0..<s]
    attr = fullattr[s + 1..]
    when namespace is {
        "user" => {
            return (EXTATTR_NAMESPACE_USER, attr, nil)
        }
        "system" => {
            return (EXTATTR_NAMESPACE_SYSTEM, attr, nil)
        }
        _ => {
            return (-1, "", ENOATTR)
        }
    }
}

function initxattrdest(mutable dest: [byte], idx: integer) -> unsafe::Pointer {
    if dest.length() > idx {
        return (&dest[idx]) as unsafe::Pointer
    }
    if dest != nil {
        return (&zero) as unsafe::Pointer
    }
    return nil
}

//x:linkname getxattr cmd/vendor/golang.org/x/sys/unix.Getxattr
export function getxattr(file: string, attr: string, dest: [byte]) -> (integer, Error) {
    let mutable err: Error = nil
    let d = initxattrdest(dest, 0)
    let destsize = dest.length()
    let (nsid, a, _re_0_2) = xattrnamespace(attr)
    err = _re_0_2
    if err != nil {
        return (-1, err)
    }
    return extattr_get_file(file, nsid, a, d as uintptr, destsize)
}

//x:linkname fgetxattr cmd/vendor/golang.org/x/sys/unix.Fgetxattr
export function fgetxattr(fd: integer, attr: string, dest: [byte]) -> (integer, Error) {
    let mutable err: Error = nil
    let d = initxattrdest(dest, 0)
    let destsize = dest.length()
    let (nsid, a, _re_1_2) = xattrnamespace(attr)
    err = _re_1_2
    if err != nil {
        return (-1, err)
    }
    return extattr_get_fd(fd, nsid, a, d as uintptr, destsize)
}

//x:linkname lgetxattr cmd/vendor/golang.org/x/sys/unix.Lgetxattr
export function lgetxattr(link: string, attr: string, dest: [byte]) -> (integer, Error) {
    let mutable err: Error = nil
    let d = initxattrdest(dest, 0)
    let destsize = dest.length()
    let (nsid, a, _re_2_2) = xattrnamespace(attr)
    err = _re_2_2
    if err != nil {
        return (-1, err)
    }
    return extattr_get_link(link, nsid, a, d as uintptr, destsize)
}

//x:linkname fsetxattr cmd/vendor/golang.org/x/sys/unix.Fsetxattr
export function fsetxattr(fd: integer, attr: string, mutable data: [byte], flags: integer) -> Error {
    let mutable err: Error = nil
    let mutable d: unsafe::Pointer = nil
    if data.length() > 0 {
        d = (&data[0]) as unsafe::Pointer
    }
    let datasiz = data.length()
    let (nsid, a, _re_3_2) = xattrnamespace(attr)
    err = _re_3_2
    if err != nil {
        return err
    }
    (_, err) = extattr_set_fd(fd, nsid, a, d as uintptr, datasiz)
    return err
}

//x:linkname setxattr cmd/vendor/golang.org/x/sys/unix.Setxattr
export function setxattr(file: string, attr: string, mutable data: [byte], flags: integer) -> Error {
    let mutable err: Error = nil
    let mutable d: unsafe::Pointer = nil
    if data.length() > 0 {
        d = (&data[0]) as unsafe::Pointer
    }
    let datasiz = data.length()
    let (nsid, a, _re_4_2) = xattrnamespace(attr)
    err = _re_4_2
    if err != nil {
        return err
    }
    (_, err) = extattr_set_file(file, nsid, a, d as uintptr, datasiz)
    return err
}

//x:linkname lsetxattr cmd/vendor/golang.org/x/sys/unix.Lsetxattr
export function lsetxattr(link: string, attr: string, mutable data: [byte], flags: integer) -> Error {
    let mutable err: Error = nil
    let mutable d: unsafe::Pointer = nil
    if data.length() > 0 {
        d = (&data[0]) as unsafe::Pointer
    }
    let datasiz = data.length()
    let (nsid, a, _re_5_2) = xattrnamespace(attr)
    err = _re_5_2
    if err != nil {
        return err
    }
    (_, err) = extattr_set_link(link, nsid, a, d as uintptr, datasiz)
    return err
}

//x:linkname removexattr cmd/vendor/golang.org/x/sys/unix.Removexattr
export function removexattr(file: string, attr: string) -> Error {
    let mutable err: Error = nil
    let (nsid, a, _re_6_2) = xattrnamespace(attr)
    err = _re_6_2
    if err != nil {
        return err
    }
    err = extattr_delete_file(file, nsid, a)
    return err
}

//x:linkname fremovexattr cmd/vendor/golang.org/x/sys/unix.Fremovexattr
export function fremovexattr(fd: integer, attr: string) -> Error {
    let mutable err: Error = nil
    let (nsid, a, _re_7_2) = xattrnamespace(attr)
    err = _re_7_2
    if err != nil {
        return err
    }
    err = extattr_delete_fd(fd, nsid, a)
    return err
}

//x:linkname lremovexattr cmd/vendor/golang.org/x/sys/unix.Lremovexattr
export function lremovexattr(link: string, attr: string) -> Error {
    let mutable err: Error = nil
    let (nsid, a, _re_8_2) = xattrnamespace(attr)
    err = _re_8_2
    if err != nil {
        return err
    }
    err = extattr_delete_link(link, nsid, a)
    return err
}

//x:linkname listxattr cmd/vendor/golang.org/x/sys/unix.Listxattr
export function listxattr(file: string, dest: [byte]) -> (integer, Error) {
    let destsiz = dest.length()
    let mutable s = 0
    let mutable pos = 0
    for nsid in (([integer; 2]) { EXTATTR_NAMESPACE_USER, EXTATTR_NAMESPACE_SYSTEM }) {
        let (stmp, e) = listxattr_ns(file, nsid, dest[pos..])
        if e != nil {
            if e == EPERM and nsid != EXTATTR_NAMESPACE_USER {
                continue
            }
            return (s, e)
        }
        s += stmp
        pos = s
        if pos > destsiz {
            pos = destsiz
        }
    }
    return (s, nil)
}

//x:linkname listxattr_ns cmd/vendor/golang.org/x/sys/unix.ListxattrNS
export function listxattr_ns(file: string, nsid: integer, dest: [byte]) -> (integer, Error) {
    let err: Error = nil
    let d = initxattrdest(dest, 0)
    let destsiz = dest.length()
    let (s, e) = extattr_list_file(file, nsid, d as uintptr, destsiz)
    if e != nil {
        return (0, err)
    }
    return (s, nil)
}

//x:linkname flistxattr cmd/vendor/golang.org/x/sys/unix.Flistxattr
export function flistxattr(fd: integer, dest: [byte]) -> (integer, Error) {
    let destsiz = dest.length()
    let mutable s = 0
    let mutable pos = 0
    for nsid in (([integer; 2]) { EXTATTR_NAMESPACE_USER, EXTATTR_NAMESPACE_SYSTEM }) {
        let (stmp, e) = flistxattr_ns(fd, nsid, dest[pos..])
        if e != nil {
            if e == EPERM and nsid != EXTATTR_NAMESPACE_USER {
                continue
            }
            return (s, e)
        }
        s += stmp
        pos = s
        if pos > destsiz {
            pos = destsiz
        }
    }
    return (s, nil)
}

//x:linkname flistxattr_ns cmd/vendor/golang.org/x/sys/unix.FlistxattrNS
export function flistxattr_ns(fd: integer, nsid: integer, dest: [byte]) -> (integer, Error) {
    let err: Error = nil
    let d = initxattrdest(dest, 0)
    let destsiz = dest.length()
    let (s, e) = extattr_list_fd(fd, nsid, d as uintptr, destsiz)
    if e != nil {
        return (0, err)
    }
    return (s, nil)
}

//x:linkname llistxattr cmd/vendor/golang.org/x/sys/unix.Llistxattr
export function llistxattr(link: string, dest: [byte]) -> (integer, Error) {
    let destsiz = dest.length()
    let mutable s = 0
    let mutable pos = 0
    for nsid in (([integer; 2]) { EXTATTR_NAMESPACE_USER, EXTATTR_NAMESPACE_SYSTEM }) {
        let (stmp, e) = llistxattr_ns(link, nsid, dest[pos..])
        if e != nil {
            if e == EPERM and nsid != EXTATTR_NAMESPACE_USER {
                continue
            }
            return (s, e)
        }
        s += stmp
        pos = s
        if pos > destsiz {
            pos = destsiz
        }
    }
    return (s, nil)
}

//x:linkname llistxattr_ns cmd/vendor/golang.org/x/sys/unix.LlistxattrNS
export function llistxattr_ns(link: string, nsid: integer, dest: [byte]) -> (integer, Error) {
    let err: Error = nil
    let d = initxattrdest(dest, 0)
    let destsiz = dest.length()
    let (s, e) = extattr_list_link(link, nsid, d as uintptr, destsiz)
    if e != nil {
        return (0, err)
    }
    return (s, nil)
}
