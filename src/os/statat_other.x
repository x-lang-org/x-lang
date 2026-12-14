// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (js && wasm) || plan9

// X 0.0.1 — src/os/statat_other.x
module os

function (f: &File).lstatat_nolog(name: string) -> (FileInfo, Error) {
    return lstat(f.file.name + "/" + name)
}
