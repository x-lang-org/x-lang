// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package godebugs provides a table of known GODEBUG settings,
// for use by a variety of other packages, including internal/godebug,
// runtime, runtime/metrics, and cmd/go/internal/load.

// Translated from go1.27.5 src/internal/godebugs/table.go
module godebugs

// An Info describes a single known GODEBUG setting.
export struct Info {
    export name: string,
    export package: string,
    export changed: integer,
    export old: string,
    export opaque: boolean,
    export immutable: boolean,
}

// all is the table of known settings, sorted by Name.
// Note: After adding entries to this table, run 'go generate runtime/metrics'
// to update the runtime/metrics doc comment.
// (Otherwise the runtime/metrics test will fail.)
// Note: After adding entries to this table, update the list in doc/godebug.md as well.
// (Otherwise the test in this package will fail.)
export let mutable all: [Info] = [
    Info { name: "allowmultiplevcs", package: "cmd/go" },
    Info { name: "containermaxprocs", package: "runtime", changed: 25, old: "0" },
    Info { name: "cryptocustomrand", package: "crypto", changed: 26, old: "1" },
    Info { name: "dataindependenttiming", package: "crypto/subtle", opaque: true },
    Info { name: "decoratemappings", package: "runtime", opaque: true, changed: 25, old: "0" },
    Info { name: "embedfollowsymlinks", package: "cmd/go" },
    Info { name: "execerrdot", package: "os/exec" },
    Info { name: "fips140", package: "crypto/fips140", opaque: true, immutable: true },
    Info { name: "fips140ems", package: "crypto/tls" },
    Info { name: "gocachehash", package: "cmd/go" },
    Info { name: "gocachetest", package: "cmd/go" },
    Info { name: "gocacheverify", package: "cmd/go" },
    Info { name: "gotestjsonbuildtext", package: "cmd/go", changed: 24, old: "1" },
    Info { name: "htmlmetacontenturlescape", package: "html/template" },
    Info { name: "http2client", package: "net/http" },
    Info { name: "http2debug", package: "net/http", opaque: true },
    Info { name: "http2server", package: "net/http" },
    Info { name: "httpcookiemaxnum", package: "net/http", changed: 24, old: "0" },
    Info { name: "httplaxcontentlength", package: "net/http", changed: 22, old: "1" },
    Info { name: "httpmuxgo121", package: "net/http", changed: 22, old: "1" },
    Info { name: "httpservecontentkeepheaders", package: "net/http", changed: 23, old: "1" },
    Info { name: "httpservecontentmaxranges", package: "net/http", changed: 26, old: "1" },
    Info { name: "installgoroot", package: "go/build" },
    Info { name: "jstmpllitinterp", package: "html/template", opaque: true },
    Info { name: "multipartmaxheaders", package: "mime/multipart" },
    Info { name: "multipartmaxparts", package: "mime/multipart" },
    Info { name: "multipathtcp", package: "net", changed: 24, old: "0" },
    Info { name: "netdns", package: "net", opaque: true },
    Info { name: "netedns0", package: "net", changed: 19, old: "0" },
    Info { name: "panicnil", package: "runtime", changed: 21, old: "1" },
    Info { name: "randautoseed", package: "math/rand" },
    Info { name: "randseednop", package: "math/rand", changed: 24, old: "0" },
    Info { name: "rsa1024min", package: "crypto/rsa", changed: 24, old: "0" },
    Info { name: "tarinsecurepath", package: "archive/tar" },
    Info { name: "tlsauth", package: "crypto/tls", opaque: true, immutable: true },
    Info { name: "tlsdemote256ecc", package: "crypto/tls", opaque: true },
    Info { name: "tlskex", package: "crypto/tls", opaque: true, immutable: true },
    Info { name: "tlsmaxrsasize", package: "crypto/tls" },
    Info { name: "tlsmlkem", package: "crypto/tls", changed: 24, old: "0", opaque: true },
    Info { name: "tlssecpmlkem", package: "crypto/tls", changed: 26, old: "0", opaque: true },
    Info { name: "tlssha1", package: "crypto/tls", changed: 25, old: "1" },
    Info { name: "tracebacklabels", package: "runtime", changed: 27, old: "0", opaque: true },
    Info { name: "updatemaxprocs", package: "runtime", changed: 25, old: "0" },
    Info { name: "urlmaxqueryparams", package: "net/url", changed: 24, old: "0" },
    Info { name: "urlstrictcolons", package: "net/url", changed: 26, old: "0" },
    Info { name: "winreadlinkvolume", package: "os", changed: 23, old: "0" },
    Info { name: "winsymlink", package: "os", changed: 23, old: "0" },
    Info { name: "x509negativeserial", package: "crypto/x509", changed: 23, old: "1" },
    Info { name: "x509rsacrt", package: "crypto/x509", changed: 24, old: "0" },
    Info { name: "x509sha256skid", package: "crypto/x509", changed: 25, old: "0" },
    Info { name: "x509sslcertoverrideplatform", package: "crypto/x509", changed: 27, old: "0" },
    Info { name: "x509usefallbackroots", package: "crypto/x509" },
    Info { name: "x509usepolicies", package: "crypto/x509", changed: 24, old: "0" },
    Info { name: "zipinsecurepath", package: "archive/zip" }
]

// A RemovedInfo describes a GODEBUG setting that has been removed.
// Per the policy for removing GODEBUG settings (go.dev/issue/76163), using any non-"old"
// value for the removed setting is permissible. Using an old value, indicating a non-final
// default value for that setting, leads to a build or vet error.
// To support multiple "old" values (see asynctimerchan), the Old field is a predicate.
export struct RemovedInfo {
    export name: string,
    export removed: integer,
    export old: (string) -> boolean,
}

// removed contains all GODEBUGs that we have removed.
// Every removed GODEBUG must have a corresponding section in doc/godebug.md,
// since cmd/go links to that document when a removed GODEBUG is used.
export let removed: [RemovedInfo] = [RemovedInfo { name: "x509sha1", removed: 24, old: one }, RemovedInfo { name: "tlskyber", removed: 24, old: zero }, RemovedInfo { name: "gotypesalias", removed: 27, old: zero }, RemovedInfo { name: "tlsunsafeekm", removed: 27, old: one }, RemovedInfo { name: "tlsrsakex", removed: 27, old: one }, RemovedInfo { name: "tls3des", removed: 27, old: one }, RemovedInfo { name: "tls10server", removed: 27, old: one }, RemovedInfo { name: "x509keypairleaf", removed: 27, old: zero }, RemovedInfo { name: "asynctimerchan", removed: 27, old: function(s: string) -> boolean {
    return s == "1" or s == "2"
} }]

function zero(s: string) -> boolean {
    return s == "0"
}

function one(s: string) -> boolean {
    return s == "1"
}

// lookup returns the Info with the given name.
export function lookup(name: string) -> &Info {
    let mutable lo = 0
    let mutable hi = all.length()
    while lo < hi {
        let m = (((lo + hi) as uint) >> 1) as integer
        let mid = all[m].name
        if name == mid {
            return &all[m]
        }
        if name < mid {
            hi = m
        } else {
            lo = m + 1
        }
    }
    return nil
}
