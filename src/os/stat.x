// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/stat.go
module os

import internal.testlog
import unsafe as _

//go:linkname stat os.Stat
// stat returns a `FileInfo` describing the named file.
// If there is an error, it will be of type `&PathError`.
export function stat(name: string) -> (FileInfo, Error) {
    testlog::stat(name)
    return stat_nolog(name)
}

//go:linkname lstat os.Lstat
// lstat returns a `FileInfo` describing the named file.
// If the file is a symbolic link, the returned FileInfo
// describes the symbolic link. Lstat makes no attempt to follow the link.
// If there is an error, it will be of type `&PathError`.
// On Windows, if the file is a reparse point that is a surrogate for another
// named entity (such as a symbolic link or mounted folder), the returned
// FileInfo describes the reparse point, and makes no attempt to resolve it.
export function lstat(name: string) -> (FileInfo, Error) {
    testlog::stat(name)
    return lstat_nolog(name)
}

// stathook is set in tests
let mutable stathook: (&File, string) -> (FileInfo, Error)
