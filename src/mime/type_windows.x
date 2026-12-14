// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/mime/type_windows.go
module mime

import internal.syscall.windows.registry

function init() {
    os_init_mime = init_mime_windows
}

function init_mime_windows() {
    let (names, err) = registry::CLASSES_ROOT.read_sub_key_names()
    if err != nil {
        return
    }
    for name in names {
        if name.length() < 2 or name[0] != '.' {
            continue
        }
        let (k, mutable err) = registry::open_key(registry::CLASSES_ROOT, name, registry::READ)
        if err != nil {
            continue
        }
        let mutable v: string = ""
        (v, _, err) = k.get_string_value("Content Type")
        k.close()
        if err != nil {
            continue
        }
        if name == ".js" and (v == "text/plain" or v == "text/plain; charset=utf-8") {
            continue
        }
        set_extension_type(name, v)
    }
}

function init_mime_for_tests() -> {string: string} {
    return { ".PnG": "image/png" }
}
