// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/mime/type_dragonfly.x
module mime

function init() {
    type_files = type_files.appending("/usr/local/etc/mime.types")
}
