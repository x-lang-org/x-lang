// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/web/url_windows_test.go
module web

let url_tests: [struct { url: string, file_path: string, canonical_url: string, want_err: string }] = [
    struct { url: string, file_path: string, canonical_url: string, want_err: string } { url: "file://laptop/My%20Documents/FileSchemeURIs.doc", file_path: "\\\\laptop\\My Documents\\FileSchemeURIs.doc" },
    struct { url: string, file_path: string, canonical_url: string, want_err: string } { url: "file:///C:/Documents%20and%20Settings/davris/FileSchemeURIs.doc", file_path: "C:\\Documents and Settings\\davris\\FileSchemeURIs.doc" },
    struct { url: string, file_path: string, canonical_url: string, want_err: string } { url: "file:///D:/Program%20Files/Viewer/startup.htm", file_path: "D:\\Program Files\\Viewer\\startup.htm" },
    struct { url: string, file_path: string, canonical_url: string, want_err: string } { url: "file:///C:/Program%20Files/Music/Web%20Sys/main.html?REQUEST=RADIO", file_path: "C:\\Program Files\\Music\\Web Sys\\main.html", canonical_url: "file:///C:/Program%20Files/Music/Web%20Sys/main.html" },
    struct { url: string, file_path: string, canonical_url: string, want_err: string } { url: "file://applib/products/a-b/abc_9/4148.920a/media/start.swf", file_path: "\\\\applib\\products\\a-b\\abc_9\\4148.920a\\media\\start.swf" },
    struct { url: string, file_path: string, canonical_url: string, want_err: string } { url: "file:////applib/products/a%2Db/abc%5F9/4148.920a/media/start.swf", want_err: "file URL missing drive letter" },
    struct { url: string, file_path: string, canonical_url: string, want_err: string } { url: "C:\\Program Files\\Music\\Web Sys\\main.html?REQUEST=RADIO", want_err: "non-file URL" },
    struct { url: string, file_path: string, canonical_url: string, want_err: string } { url: "file://D:/Program Files/Viewer/startup.htm", want_err: "file URL encodes volume in host field: too few slashes?" },
    struct { url: string, file_path: string, canonical_url: string, want_err: string } { url: "file:///C:/exampleㄓ.txt", file_path: "C:\\exampleㄓ.txt", canonical_url: "file:///C:/example%E3%84%93.txt" },
    struct { url: string, file_path: string, canonical_url: string, want_err: string } { url: "file:///C:/example%E3%84%93.txt", file_path: "C:\\exampleㄓ.txt" },
    struct { url: string, file_path: string, canonical_url: string, want_err: string } { url: "file:c:/path/to/file", file_path: "c:\\path\\to\\file", canonical_url: "file:///c:/path/to/file" },
    struct { url: string, file_path: string, canonical_url: string, want_err: string } { url: "file://host.example.com/Share/path/to/file.txt", file_path: "\\\\host.example.com\\Share\\path\\to\\file.txt" },
    struct { url: string, file_path: string, canonical_url: string, want_err: string } { url: "file:////host.example.com/path/to/file", want_err: "file URL missing drive letter" },
    struct { url: string, file_path: string, canonical_url: string, want_err: string } { url: "file://///host.example.com/path/to/file", want_err: "file URL missing drive letter" }
]
