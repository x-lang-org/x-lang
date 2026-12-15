// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !windows

// X 0.0.3 — src/os/root_nonwindows.x
module os

import unsafe as _

//x:linkname root_clean_path os.rootCleanPath
function root_clean_path(s: string, prefix: [string], suffix: [string]) -> (string, Error) {
    return (s, nil)
}
