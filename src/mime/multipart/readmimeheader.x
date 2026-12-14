// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/mime/multipart/readmimeheader.go
module multipart

import net.textproto
import unsafe as _

// read_mime_header is defined in package [net/textproto].
//go:linkname read_mime_header net/textproto.readMIMEHeader
extern function read_mime_header(r: &textproto::Reader, max_memory: int64, max_headers: int64) -> (textproto::MIMEHeader, Error)
