// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (js && wasm) || plan9

// Translated from go1.27.5 src/os/statat_other.go
module os

function (f: &File).lstatat_nolog(name: string) -> (FileInfo, Error) {
    return lstat(f.file.name + "/" + name)
}
