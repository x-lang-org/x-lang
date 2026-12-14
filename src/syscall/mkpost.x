// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore
// mkpost processes the output of cgo -godefs to
// modify the generated types. It is used to clean up
// the syscall API in an architecture specific manner.
//
// mkpost is run after cgo -godefs by mkall.sh.

// Translated from go1.27.5 src/syscall/mkpost.go
module main

import fmt
import go.format
import io
import log
import os
import regexp
import strings

function main() {
    let (mutable b, mutable err) = io::read_all(os::stdin)
    if err != nil {
        log::fatal(err)
    }
    let mutable s = b as string
    let goarch = os::getenv("GOARCH")
    let goos = os::getenv("GOOS")
    when {
        goarch == "s390x" and goos == "linux" => {
            let mutable re = regexp::must_compile("ptrace(Psw|Fpregs|Per)")
            s = re.replace_all_string(s, "Ptrace$1")
            re = regexp::must_compile("Pad_cgo[A-Za-z0-9_]*")
            s = re.replace_all_string(s, "_")
            s = strings::replace(s, "X__val", "MKPOSTFSIDVAL", 1)
            s = strings::replace(s, "X__ifi_pad", "MKPOSTIFIPAD", 1)
            s = strings::replace(s, "X_f", "MKPOSTSYSINFOTF", 1)
            re = regexp::must_compile("X_[A-Za-z0-9_]*")
            s = re.replace_all_string(s, "_")
            s = strings::replace(s, "MKPOSTFSIDVAL", "X__val", 1)
            s = strings::replace(s, "MKPOSTIFIPAD", "X__ifi_pad", 1)
            s = strings::replace(s, "MKPOSTSYSINFOTF", "X_f", 1)
            re = regexp::must_compile("(Data\\s+\\[14\\])uint8")
            s = re.replace_all_string(s, "${1}int8")
        }
        goos == "freebsd" => {
            let mutable re = regexp::must_compile("(A|M|C|Birth)tim\\s+Timespec")
            s = re.replace_all_string(s, "${1}timespec Timespec")
        }
    }
    (b, err) = format::source(s as [byte])
    if err != nil {
        log::fatal(err)
    }
    let mutable re = regexp::must_compile("(cgo -godefs [a-zA-Z0-9_]+\\.go.*)")
    s = re.replace_all_string(b as string, "$1 | go run mkpost.go")
    fmt::print(s)
}
