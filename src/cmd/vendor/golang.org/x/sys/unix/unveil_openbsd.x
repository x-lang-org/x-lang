// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/unveil_openbsd.go
module unix

import fmt
import unsafe as _

//go:linkname unveil golang.org/x/sys/unix.Unveil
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
    let mutable flags_ptr: &byte = nil
    (flags_ptr, err) = byte_ptr_from_string(flags)
    if err != nil {
        return err
    }
    return unveil_inner(path_ptr, flags_ptr)
}

//go:linkname unveil_block golang.org/x/sys/unix.UnveilBlock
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

//go:linkname supports_unveil golang.org/x/sys/unix.supportsUnveil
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
