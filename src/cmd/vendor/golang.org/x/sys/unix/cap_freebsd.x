// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build freebsd

// X 0.0.2 — src/cmd/vendor/golang.org/x/sys/unix/cap_freebsd.x
module unix

import errors
import fmt
import unsafe as _

// This is the version of CapRights this package understands. See C implementation for parallels.
const CAP_RIGHTS_GO_VERSION = CAP_RIGHTS_VERSION_00

const CAP_AR_SIZE_MIN = CAP_RIGHTS_VERSION_00 + 2

const CAP_AR_SIZE_MAX = CAP_RIGHTS_GO_VERSION + 2

let bit2idx = [
    -1, 0, 1, -1, 2, -1, -1, -1, 3, -1, -1, -1, -1, -1, -1, -1, 4, -1, -1, -1, -1, -1, -1, -1,
    -1, -1, -1, -1, -1, -1, -1, -1
]

function capidxbit(right: uint64) -> integer {
    return ((right >> 57) & 0x1f) as integer
}

//x:linkname right_to_index cmd/vendor/golang.org/x/sys/unix.rightToIndex
function right_to_index(right: uint64) -> (integer, Error) {
    let idx = capidxbit(right)
    if idx < 0 or idx >= bit2idx.length() {
        return (-2, fmt::errorf("index for right 0x%x out of range", right))
    }
    return (bit2idx[idx], nil)
}

function caprver(right: uint64) -> integer {
    return (right >> 62) as integer
}

function capver(rights: &CapRights) -> integer {
    return caprver(rights.rights[0])
}

function caparsize(rights: &CapRights) -> integer {
    return capver(rights) + 2
}

//x:linkname cap_rights_set cmd/vendor/golang.org/x/sys/unix.CapRightsSet
// cap_rights_set sets the permissions in setrights in rights.
export function cap_rights_set(mutable rights: &CapRights, setrights: [uint64]) -> Error {
    if capver(rights) != CAP_RIGHTS_VERSION_00 {
        return fmt::errorf("bad rights version %d", capver(rights))
    }
    let n = caparsize(rights)
    if n < CAP_AR_SIZE_MIN or n > CAP_AR_SIZE_MAX {
        return errors::new("bad rights size")
    }
    for right in setrights {
        if caprver(right) != CAP_RIGHTS_VERSION_00 {
            return errors::new("bad right version")
        }
        let (i, err) = right_to_index(right)
        if err != nil {
            return err
        }
        if i >= n {
            return errors::new("index overflow")
        }
        if capidxbit(rights.rights[i]) != capidxbit(right) {
            return errors::new("index mismatch")
        }
        rights.rights[i] |= right
        if capidxbit(rights.rights[i]) != capidxbit(right) {
            return errors::new("index mismatch (after assign)")
        }
    }
    return nil
}

//x:linkname cap_rights_clear cmd/vendor/golang.org/x/sys/unix.CapRightsClear
// cap_rights_clear clears the permissions in clearrights from rights.
export function cap_rights_clear(mutable rights: &CapRights, clearrights: [uint64]) -> Error {
    if capver(rights) != CAP_RIGHTS_VERSION_00 {
        return fmt::errorf("bad rights version %d", capver(rights))
    }
    let n = caparsize(rights)
    if n < CAP_AR_SIZE_MIN or n > CAP_AR_SIZE_MAX {
        return errors::new("bad rights size")
    }
    for right in clearrights {
        if caprver(right) != CAP_RIGHTS_VERSION_00 {
            return errors::new("bad right version")
        }
        let (i, err) = right_to_index(right)
        if err != nil {
            return err
        }
        if i >= n {
            return errors::new("index overflow")
        }
        if capidxbit(rights.rights[i]) != capidxbit(right) {
            return errors::new("index mismatch")
        }
        rights.rights[i] &= ~(right & 0x01FFFFFFFFFFFFFF)
        if capidxbit(rights.rights[i]) != capidxbit(right) {
            return errors::new("index mismatch (after assign)")
        }
    }
    return nil
}

//x:linkname cap_rights_is_set cmd/vendor/golang.org/x/sys/unix.CapRightsIsSet
// cap_rights_is_set checks whether all the permissions in setrights are present in rights.
export function cap_rights_is_set(rights: &CapRights, setrights: [uint64]) -> (boolean, Error) {
    if capver(rights) != CAP_RIGHTS_VERSION_00 {
        return (false, fmt::errorf("bad rights version %d", capver(rights)))
    }
    let n = caparsize(rights)
    if n < CAP_AR_SIZE_MIN or n > CAP_AR_SIZE_MAX {
        return (false, errors::new("bad rights size"))
    }
    for right in setrights {
        if caprver(right) != CAP_RIGHTS_VERSION_00 {
            return (false, errors::new("bad right version"))
        }
        let (i, err) = right_to_index(right)
        if err != nil {
            return (false, err)
        }
        if i >= n {
            return (false, errors::new("index overflow"))
        }
        if capidxbit(rights.rights[i]) != capidxbit(right) {
            return (false, errors::new("index mismatch"))
        }
        if rights.rights[i] & right != right {
            return (false, nil)
        }
    }
    return (true, nil)
}

function capright(idx: uint64, bit: uint64) -> uint64 {
    return (1 << (57 + idx)) | bit
}

//x:linkname cap_rights_init cmd/vendor/golang.org/x/sys/unix.CapRightsInit
// cap_rights_init returns a pointer to an initialised CapRights structure filled with rights.
// See man cap_rights_init(3) and rights(4).
export function cap_rights_init(rights: [uint64]) -> (&CapRights, Error) {
    let mutable r = CapRights {}
    r.rights[0] = (CAP_RIGHTS_GO_VERSION << 62) | capright(0, 0)
    r.rights[1] = capright(1, 0)
    let err = cap_rights_set(&r, rights)
    if err != nil {
        return (nil, err)
    }
    return (&r, nil)
}

//x:linkname cap_rights_limit cmd/vendor/golang.org/x/sys/unix.CapRightsLimit
// cap_rights_limit reduces the operations permitted on fd to at most those contained in rights.
// The capability rights on fd can never be increased by CapRightsLimit.
// See man cap_rights_limit(2) and rights(4).
export function cap_rights_limit(fd: uintptr, rights: &CapRights) -> Error {
    return cap_rights_limit_inner(fd as integer, rights)
}

//x:linkname cap_rights_get cmd/vendor/golang.org/x/sys/unix.CapRightsGet
// cap_rights_get returns a CapRights structure containing the operations permitted on fd.
// See man cap_rights_get(3) and rights(4).
export function cap_rights_get(fd: uintptr) -> (&CapRights, Error) {
    let (r, mutable err) = cap_rights_init(nil)
    if err != nil {
        return (nil, err)
    }
    err = cap_rights_get_inner(CAP_RIGHTS_GO_VERSION, fd as integer, r)
    if err != nil {
        return (nil, err)
    }
    return (r, nil)
}
