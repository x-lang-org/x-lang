// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/clone.go
module http

import mime.multipart
import net.textproto
import net.url
import unsafe as _

// clone_url_values should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/searKing/golang
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname clone_url_values net/http.cloneURLValues
function clone_url_values(v: url::Values) -> url::Values {
    if v == nil {
        return nil
    }
    return (v as Header).clone() as url::Values
}

// clone_url should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/searKing/golang
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname clone_url net/http.cloneURL
function clone_url(mutable u: &url::URL) -> &url::URL {
    return u.clone()
}

// clone_multipart_form should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/searKing/golang
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname clone_multipart_form net/http.cloneMultipartForm
function clone_multipart_form(f: &multipart::Form) -> &multipart::Form {
    if f == nil {
        return nil
    }
    let mutable f2 = &multipart::Form { value: (f.value as Header).clone() as {string: [string]} }
    if f.file != nil {
        let mutable m = ({string: [&multipart::FileHeader]})::with_capacity(f.file.length())
        for (k, vv) in f.file {
            let mutable vv2 = ([&multipart::FileHeader])::with_length(vv.length())
            for (i, v) in vv {
                vv2[i] = clone_multipart_file_header(v)
            }
            m[k] = vv2
        }
        f2.file = m
    }
    return f2
}

// clone_multipart_file_header should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/searKing/golang
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname clone_multipart_file_header net/http.cloneMultipartFileHeader
function clone_multipart_file_header(fh: &multipart::FileHeader) -> &multipart::FileHeader {
    if fh == nil {
        return nil
    }
    let mutable fh2 = &multipart::FileHeader {}
    *fh2 = *fh
    fh2.header = (fh.header as Header).clone() as textproto::MIMEHeader
    return fh2
}

// clone_or_make_header invokes Header.Clone but if the
// result is nil, it'll instead make and return a non-nil Header.
// cloneOrMakeHeader should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/searKing/golang
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname clone_or_make_header net/http.cloneOrMakeHeader
function clone_or_make_header(hdr: Header) -> Header {
    let mutable clone = hdr.clone()
    if clone == nil {
        clone = Header::new()
    }
    return clone
}
