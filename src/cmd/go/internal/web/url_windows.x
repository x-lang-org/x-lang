// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/web/url_windows.go
module web

import errors
import path.filepath
import strings

function convert_file_url_path(host: string, mutable path: string) -> (string, Error) {
    if path.length() == 0 or path[0] != '/' {
        return ("", err_not_absolute)
    }
    path = filepath::from_slash(path)
    if host != "" and host != "localhost" {
        if filepath::volume_name(host) != "" {
            return ("", errors::new("file URL encodes volume in host field: too few slashes?"))
        }
        return ("\\\\" + host + path, nil)
    }
    {
        let vol = filepath::volume_name(path[1..])
        if vol == "" or strings::has_prefix(vol, "\\\\") {
            return ("", errors::new("file URL missing drive letter"))
        }
    }
    return (path[1..], nil)
}
