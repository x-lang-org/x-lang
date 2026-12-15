// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/vendor/golang.org/x/sys/unix/unveil_openbsd.x
module unix

import fmt
import unsafe as _

//x:linkname unveil cmd/vendor/golang.org/x/sys/unix.Unveil
// unveil implements the unveil syscall.
// For more information see unveil(2).
// Note that the special case of blocking further
// unveil calls is handled by UnveilBlock.
export function unveil(path: string, flags: string) -> Error {
    {
        let err = supports_unveil()
        if err != nil {
            return err
        }
    }
    let (path_ptr, mutable err) = byte_ptr_from_string(path)
    if err != nil {
        return err
    }
    let (flags_ptr, _re_0_1) = byte_ptr_from_string(flags)
    err = _re_0_1
    if err != nil {
        return err
    }
    return unveil_inner(path_ptr, flags_ptr)
}

//x:linkname unveil_block cmd/vendor/golang.org/x/sys/unix.UnveilBlock
// unveil_block blocks future unveil calls.
// For more information see unveil(2).
export function unveil_block() -> Error {
    {
        let err = supports_unveil()
        if err != nil {
            return err
        }
    }
    return unveil_inner(nil, nil)
}

//x:linkname supports_unveil cmd/vendor/golang.org/x/sys/unix.supportsUnveil
// supports_unveil checks for availability of the unveil(2) system call based
// on the running OpenBSD version.
function supports_unveil() -> Error {
    let (maj, min, err) = majmin()
    if err != nil {
        return err
    }
    if maj < 6 or (maj == 6 and min <= 3) {
        return fmt::errorf("cannot call Unveil on OpenBSD %d.%d", maj, min)
    }
    return nil
}
