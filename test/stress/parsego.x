// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/stress/parsego.x
module main

import go.ast
import go.parser
import go.token
import os
import path
import runtime
import strings

function is_go_file(dir: os::FileInfo) -> boolean {
    return not dir.is_dir() and not strings::has_prefix(dir.name(), ".") and path::ext(dir.name()) == ".go"
}

function is_pkg_file(dir: os::FileInfo) -> boolean {
    return is_go_file(dir) and not strings::has_suffix(dir.name(), "_test.go")
}

function pkg_name(filename: string) -> string {
    let (file, err) = parser::parse_file(token::new_file_set(), filename, nil, parser::PACKAGE_CLAUSE_ONLY)
    if err != nil or file == nil {
        return ""
    }
    return file.name.name
}

function parse_dir(dirpath: string) -> {string: &ast::Package} {
    let (_, pkgname) = path::split(dirpath)
    let filter = function(d: os::FileInfo) -> boolean {
        if is_pkg_file(d) {
            let name = pkg_name(dirpath + "/" + d.name())
            return name == pkgname
        }
        return false
    }
    let (pkgs, err) = parser::parse_dir(token::new_file_set(), dirpath, filter, parser::PARSE_COMMENTS)
    if err != nil {
        println("parse", dirpath, err.error())
        panic("go ParseDir fail: " + err.error())
    }
    return pkgs
}

function stress_parse_go() {
    let pkgroot = runtime::goroot() + "/src/"
    loop {
        let mutable m = ({string: {string: &ast::Package}})::new()
        for pkg in packages {
            m[pkg] = parse_dir(pkgroot + pkg)
            println("parsed go package", pkg)
        }
    }
}

// find . -type d -not -path "./exp" -not -path "./exp/*" -printf "\t\"%p\",\n" | sort | sed "s/\.\///" | grep -v testdata
let packages = [
    "archive", "archive/tar", "archive/zip", "bufio", "builtin", "bytes", "compress",
    "compress/bzip2", "compress/flate", "compress/gzip", "compress/lzw", "compress/zlib",
    "container", "container/heap", "container/list", "container/ring", "crypto", "crypto/aes",
    "crypto/cipher", "crypto/des", "crypto/dsa", "crypto/ecdsa", "crypto/elliptic",
    "crypto/hmac", "crypto/md5", "crypto/rand", "crypto/rc4", "crypto/rsa", "crypto/sha1",
    "crypto/sha256", "crypto/sha512", "crypto/subtle", "crypto/tls", "crypto/x509",
    "crypto/x509/pkix", "database", "database/sql", "database/sql/driver", "debug",
    "debug/dwarf", "debug/elf", "debug/gosym", "debug/macho", "debug/pe", "encoding",
    "encoding/ascii85", "encoding/asn1", "encoding/base32", "encoding/base64",
    "encoding/binary", "encoding/csv", "encoding/gob", "encoding/hex", "encoding/json",
    "encoding/pem", "encoding/xml", "errors", "expvar", "flag", "fmt", "go", "go/ast",
    "go/build", "go/doc", "go/format", "go/parser", "go/printer", "go/scanner", "go/token",
    "hash", "hash/adler32", "hash/crc32", "hash/crc64", "hash/fnv", "html", "html/template",
    "image", "image/color", "image/draw", "image/gif", "image/jpeg", "image/png", "index",
    "index/suffixarray", "io", "io/ioutil", "log", "log/syslog", "math", "math/big",
    "math/cmplx", "math/rand", "mime", "mime/multipart", "net", "net/http", "net/http/cgi",
    "net/http/cookiejar", "net/http/fcgi", "net/http/httptest", "net/http/httputil",
    "net/http/pprof", "net/mail", "net/rpc", "net/rpc/jsonrpc", "net/smtp", "net/textproto",
    "net/url", "os", "os/exec", "os/signal", "os/user", "path", "path/filepath", "reflect",
    "regexp", "regexp/syntax", "runtime", "runtime/cgo", "runtime/debug", "runtime/pprof",
    "runtime/race", "sort", "strconv", "strings", "sync", "sync/atomic", "syscall", "testing",
    "testing/iotest", "testing/quick", "text", "text/scanner", "text/tabwriter",
    "text/template", "text/template/parse", "time", "unicode", "unicode/utf16", "unicode/utf8",
    "unsafe"
]
