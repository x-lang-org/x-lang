// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || linux || solaris

// Translated from go1.27.5 src/cmd/internal/osinfo/os_uname.go
module osinfo

import bytes
import strings
import unsafe

// version returns the OS version name/number.
export function version() -> (string, Error) {
    let mutable uts = Utsname {}
    {
        let err = uname(&uts)
        if err != nil {
            return ("", err)
        }
    }
    let mutable sb = strings::Builder {}
    let write_c_str = function(mutable b: [byte]) {
        {
            let i = bytes::index_byte(b, '\000')
            if i >= 0 {
                b = b[..<i]
            }
        }
        sb.write(b)
    }
    let mutable s = uts.sysname[..]
    write_c_str(*((&s) as unsafe::Pointer as &[byte]))
    sb.write_byte(' ')
    s = uts.release[..]
    write_c_str(*((&s) as unsafe::Pointer as &[byte]))
    sb.write_byte(' ')
    s = uts.version[..]
    write_c_str(*((&s) as unsafe::Pointer as &[byte]))
    sb.write_byte(' ')
    s = uts.machine[..]
    write_c_str(*((&s) as unsafe::Pointer as &[byte]))
    return (sb.string(), nil)
}
