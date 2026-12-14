// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || (js && wasm) || wasip1

// Translated from go1.27.5 src/mime/type_unix.go
module mime

import bufio
import os
import strings

function init() {
    os_init_mime = init_mime_unix
}

// See https://specifications.freedesktop.org/shared-mime-info-spec/shared-mime-info-spec-0.21.html
// for the FreeDesktop Shared MIME-info Database specification.
let mutable mime_globs = ["/usr/local/share/mime/globs2", "/usr/share/mime/globs2"]

// Common locations for mime.types files on unix.
let mutable type_files = ["/etc/mime.types", "/etc/apache2/mime.types", "/etc/apache/mime.types", "/etc/httpd/conf/mime.types"]

function load_mime_globs_file(filename: string) -> Error {
    let (mutable f, err) = os::open(filename)
    if err != nil {
        return err
    }
    defer f.close()
    let mutable scanner = bufio::new_scanner(f)
    while scanner.scan() {
        let fields = strings::split(scanner.text(), ":")
        if fields.length() < 3 or fields[0].length() < 1 or fields[2].length() < 3 {
            continue
        } else if fields[0][0] == '#' or fields[2][0] != '*' or fields[2][1] != '.' {
            continue
        }
        let extension = fields[2][1..]
        if strings::contains_any(extension, "?*[") {
            continue
        }
        {
            let (_, ok) = mime_types.load(extension)
            if ok {
                continue
            }
        }
        set_extension_type(extension, fields[1])
    }
    {
        let err = scanner.err()
        if err != nil {
            panic(err)
        }
    }
    return nil
}

function load_mime_file(filename: string) {
    let (mutable f, err) = os::open(filename)
    if err != nil {
        return
    }
    defer f.close()
    let mutable scanner = bufio::new_scanner(f)
    while scanner.scan() {
        let fields = strings::fields(scanner.text())
        if fields.length() <= 1 or fields[0][0] == '#' {
            continue
        }
        let mime_type = fields[0]
        for ext in fields[1..] {
            if ext[0] == '#' {
                break
            }
            set_extension_type("." + ext, mime_type)
        }
    }
    {
        let err = scanner.err()
        if err != nil {
            panic(err)
        }
    }
}

function init_mime_unix() {
    for filename in mime_globs {
        {
            let err = load_mime_globs_file(filename)
            if err == nil {
                return
            }
        }
    }
    for filename in type_files {
        load_mime_file(filename)
    }
}

function init_mime_for_tests() -> {string: string} {
    mime_globs = [""]
    type_files = ["testdata/test.types"]
    return { ".T1": "application/test", ".t2": "text/test; charset=utf-8", ".png": "image/png" }
}
