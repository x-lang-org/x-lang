// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build wasm

// Translated from go1.27.5 src/os/exec/lp_wasm.go
module exec

import errors

// err_not_found is the error resulting if a path search failed to find an executable file.
export let err_not_found = errors::new("executable file not found in $PATH")

// LookPath searches for an executable named file in the
// directories named by the PATH environment variable.
// If file contains a slash, it is tried directly and the PATH is not consulted.
// The result may be an absolute path or a path relative to the current directory.
function look_path_inner(file: string) -> (string, Error) {
    return ("", &ErrorValue { name: file, err: err_not_found })
}

// look_extensions is a no-op on non-Windows platforms, since
// they do not restrict executables to specific extensions.
function look_extensions(path: string, dir: string) -> (string, Error) {
    return (path, nil)
}
