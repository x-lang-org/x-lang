// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/mime/type_openbsd.go
module mime

function init() {
    type_files = type_files.appending("/usr/share/misc/mime.types")
}
