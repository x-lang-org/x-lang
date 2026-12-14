// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/web/url.go
module web

import errors
import net.url
import path.filepath
import strings

let err_not_absolute = errors::new("path is not absolute")

function url_to_file_path(u: &url::URL) -> (string, Error) {
    if u.scheme != "file" {
        return ("", errors::new("non-file URL"))
    }
    let check_abs = function(path: string) -> (string, Error) {
        if not filepath::is_abs(path) {
            return ("", err_not_absolute)
        }
        return (path, nil)
    }
    if u.path == "" {
        if u.host != "" or u.opaque == "" {
            return ("", errors::new("file URL missing path"))
        }
        return check_abs(filepath::from_slash(u.opaque))
    }
    let (path, err) = convert_file_url_path(u.host, u.path)
    if err != nil {
        return (path, err)
    }
    return check_abs(path)
}

function url_from_file_path(mutable path: string) -> (&url::URL, Error) {
    if not filepath::is_abs(path) {
        return (nil, err_not_absolute)
    }
    {
        let vol = filepath::volume_name(path)
        if vol != "" {
            if strings::has_prefix(vol, "\\\\") {
                path = filepath::to_slash(path[2..])
                let i = strings::index_byte(path, '/')
                if i < 0 {
                    return (&url::URL { scheme: "file", host: path, path: "/" }, nil)
                }
                return (&url::URL { scheme: "file", host: path[..<i], path: filepath::to_slash(path[i..]) }, nil)
            }
            return (&url::URL { scheme: "file", path: "/" + filepath::to_slash(path) }, nil)
        }
    }
    return (&url::URL { scheme: "file", path: filepath::to_slash(path) }, nil)
}
