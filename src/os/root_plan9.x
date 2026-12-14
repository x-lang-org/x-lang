// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build plan9

// Translated from go1.27.5 src/os/root_plan9.go
module os

import internal.filepathlite
import unsafe as _

//go:linkname check_path_escapes os.checkPathEscapes
function check_path_escapes(mutable r: &Root, name: string) -> Error {
    if r.root.closed.load() {
        return err_closed
    }
    if not filepathlite::is_local(name) {
        return err_path_escapes
    }
    return nil
}

//go:linkname check_path_escapes_lstat os.checkPathEscapesLstat
function check_path_escapes_lstat(r: &Root, name: string) -> Error {
    return check_path_escapes(r, name)
}
