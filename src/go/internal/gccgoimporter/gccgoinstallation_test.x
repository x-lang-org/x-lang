// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/internal/gccgoimporter/gccgoinstallation_test.go
module gccgoimporter

import go.types
import testing

// importable_packages is a list of packages that we verify that we can
// import. This should be all standard library packages in all relevant
// versions of gccgo. Note that since gccgo follows a different release
// cycle, and since different systems have different versions installed,
// we can't use the last-two-versions rule of the gc toolchain.
let importable_packages: [string; 126] = [
    "archive/tar", "archive/zip", "bufio", "bytes", "compress/bzip2", "compress/flate",
    "compress/gzip", "compress/lzw", "compress/zlib", "container/heap", "container/list",
    "container/ring", "crypto/aes", "crypto/cipher", "crypto/des", "crypto/dsa",
    "crypto/ecdsa", "crypto/elliptic", "crypto", "crypto/hmac", "crypto/md5", "crypto/rand",
    "crypto/rc4", "crypto/rsa", "crypto/sha1", "crypto/sha256", "crypto/sha512",
    "crypto/subtle", "crypto/tls", "crypto/x509", "crypto/x509/pkix", "database/sql/driver",
    "database/sql", "debug/dwarf", "debug/elf", "debug/gosym", "debug/macho", "debug/pe",
    "encoding/ascii85", "encoding/asn1", "encoding/base32", "encoding/base64",
    "encoding/binary", "encoding/csv", "encoding/gob", "encoding/hex", "encoding/json",
    "encoding/pem", "encoding/xml", "errors", "expvar", "flag", "fmt", "go/ast", "go/build",
    "go/doc", "go/parser", "go/printer", "go/scanner", "go/token", "hash/adler32",
    "hash/crc32", "hash/crc64", "hash/fnv", "hash", "html", "html/template", "image/color",
    "image/draw", "image/gif", "image", "image/jpeg", "image/png", "index/suffixarray", "io",
    "io/ioutil", "log", "log/syslog", "math/big", "math/cmplx", "math", "math/rand", "mime",
    "mime/multipart", "net", "net/http/cgi", "net/http/fcgi", "net/http", "net/http/httptest",
    "net/http/httputil", "net/http/pprof", "net/mail", "net/rpc", "net/rpc/jsonrpc",
    "net/smtp", "net/textproto", "net/url", "os/exec", "os", "os/signal", "os/user",
    "path/filepath", "path", "reflect", "regexp", "regexp/syntax", "runtime/debug", "runtime",
    "runtime/pprof", "sort", "strconv", "strings", "sync/atomic", "sync", "syscall", "testing",
    "testing/iotest", "testing/quick", "text/scanner", "text/tabwriter", "text/template",
    "text/template/parse", "time", "unicode", "unicode/utf16", "unicode/utf8"
]

export function test_installation_importer(mutable t: &testing::T) {
    let gpath = gccgo_path()
    if gpath == "" {
        t.common.skip("This test needs gccgo")
    }
    let mutable inst = GccgoInstallation {}
    let mutable err = inst.init_from_driver(gpath)
    if err != nil {
        t.common.fatal(err)
    }
    let imp = inst.get_importer(nil, nil)
    let pkg_map = ({string: &types::Package})::new()
    for pkg in importable_packages {
        (_, err) = imp(pkg_map, pkg, ".", nil)
        if err != nil {
            t.common.error(err)
        }
    }
    for pkg in importable_packages {
        (_, err) = imp(({string: &types::Package})::new(), pkg, ".", nil)
        if err != nil {
            t.common.error(err)
        }
    }
    for test in [
        ImporterTest { pkgpath: "io", name: "Reader", want: "type Reader interface{Read(p []byte) (n int, err error)}" },
        ImporterTest { pkgpath: "io", name: "ReadWriter", want: "type ReadWriter interface{Reader; Writer}" },
        ImporterTest { pkgpath: "math", name: "Pi", want: "const Pi untyped float" },
        ImporterTest { pkgpath: "math", name: "Sin", want: "func Sin(x float64) float64" },
        ImporterTest { pkgpath: "sort", name: "Search", want: "func Search(n int, f func(int) bool) int" },
        ImporterTest { pkgpath: "unsafe", name: "Pointer", want: "type Pointer" }
    ] {
        run_importer_test(t, imp, nil, &test)
    }
}
