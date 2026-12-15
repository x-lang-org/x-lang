// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/vendor/golang.org/x/sys/unix/pledge_openbsd.x
module unix

import errors
import fmt
import strconv
import unsafe as _

//x:linkname pledge cmd/vendor/golang.org/x/sys/unix.Pledge
// pledge implements the pledge syscall.
// This changes both the promises and execpromises; use PledgePromises or
// PledgeExecpromises to only change the promises or execpromises
// respectively.
// For more information see pledge(2).
export function pledge(promises: string, execpromises: string) -> Error {
    {
        let err = pledge_available()
        if err != nil {
            return err
        }
    }
    let (pptr, mutable err) = byte_ptr_from_string(promises)
    if err != nil {
        return err
    }
    let (exptr, _re_0_1) = byte_ptr_from_string(execpromises)
    err = _re_0_1
    if err != nil {
        return err
    }
    return pledge_inner(pptr, exptr)
}

//x:linkname pledge_promises cmd/vendor/golang.org/x/sys/unix.PledgePromises
// pledge_promises implements the pledge syscall.
// This changes the promises and leaves the execpromises untouched.
// For more information see pledge(2).
export function pledge_promises(promises: string) -> Error {
    {
        let err = pledge_available()
        if err != nil {
            return err
        }
    }
    let (pptr, err) = byte_ptr_from_string(promises)
    if err != nil {
        return err
    }
    return pledge_inner(pptr, nil)
}

//x:linkname pledge_execpromises cmd/vendor/golang.org/x/sys/unix.PledgeExecpromises
// pledge_execpromises implements the pledge syscall.
// This changes the execpromises and leaves the promises untouched.
// For more information see pledge(2).
export function pledge_execpromises(execpromises: string) -> Error {
    {
        let err = pledge_available()
        if err != nil {
            return err
        }
    }
    let (exptr, err) = byte_ptr_from_string(execpromises)
    if err != nil {
        return err
    }
    return pledge_inner(nil, exptr)
}

// majmin returns major and minor version number for an OpenBSD system.
function majmin() -> (integer, integer, Error) {
    let mutable major: integer = 0
    let mutable minor: integer = 0
    let mutable err: Error = nil
    let mutable v = Utsname {}
    err = uname(&v)
    if err != nil {
        return (major, minor, err)
    }
    (major, err) = strconv::atoi(v.release[0] as string)
    if err != nil {
        err = errors::new("cannot parse major version number returned by uname")
        return (major, minor, err)
    }
    (minor, err) = strconv::atoi(v.release[2] as string)
    if err != nil {
        err = errors::new("cannot parse minor version number returned by uname")
        return (major, minor, err)
    }
    return (major, minor, err)
}

//x:linkname pledge_available cmd/vendor/golang.org/x/sys/unix.pledgeAvailable
// pledge_available checks for availability of the pledge(2) syscall
// based on the running OpenBSD version.
function pledge_available() -> Error {
    let (maj, min, err) = majmin()
    if err != nil {
        return err
    }
    if maj < 6 or (maj == 6 and min <= 3) {
        return fmt::errorf("cannot call Pledge on OpenBSD %d.%d", maj, min)
    }
    return nil
}
