// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/internal/poll/sendfile_solaris.x
module poll

import unsafe as _

//x:cx_ldflag "-lsendfile"
//x:cx_import_dynamic _ _ "libsendfile.so"
//x:cx_import_dynamic _ _ "libsocket.so"
