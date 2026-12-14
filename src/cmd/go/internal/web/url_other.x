// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !windows

// Translated from go1.27.5 src/cmd/go/internal/web/url_other.go
module web

import errors
import path.filepath

function convert_file_url_path(host: string, path: string) -> (string, Error) {
    when host is {
        "" | "localhost" => {
        }
        _ => {
            return ("", errors::new("file URL specifies non-local host"))
        }
    }
    return (filepath::from_slash(path), nil)
}
