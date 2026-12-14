// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/mime/type_test.go
module mime

import internal.asan
import slices
import strings
import sync
import testing

function set_mime_init(fn: () -> unit) -> () -> unit {
    once = sync::Once {}
    test_init_mime = fn
    return function() {
        test_init_mime = nil
        once = sync::Once {}
    }
}

function clear_mime_types() {
    set_mime_types(({string: string})::new(), ({string: string})::new())
}

function set_type(ext: string, typ: string) {
    if not strings::has_prefix(ext, ".") {
        panic("missing leading dot")
    }
    {
        let err = set_extension_type(ext, typ)
        if err != nil {
            panic("bad test data: " + err.error())
        }
    }
}

export function test_type_by_extension(mutable t: &testing::T) {
    once = sync::Once {}
    let type_tests = init_mime_for_tests()
    for (ext, want) in type_tests {
        let val = type_by_extension(ext)
        if val != want {
            t.common.errorf("TypeByExtension(%q) = %q, want %q", ext, val, want)
        }
    }
}

export function test_type_by_extension_local_data(mutable t: &testing::T) {
    let cleanup = set_mime_init(function() {
        clear_mime_types()
        set_type(".foo", "x/foo")
        set_type(".bar", "x/bar")
        set_type(".Bar", "x/bar; capital=1")
    })
    defer cleanup()
    let tests = { ".foo": "x/foo", ".bar": "x/bar", ".Bar": "x/bar; capital=1", ".sdlkfjskdlfj": "", ".t1": "" }
    for (ext, want) in tests {
        let val = type_by_extension(ext)
        if val != want {
            t.common.errorf("TypeByExtension(%q) = %q, want %q", ext, val, want)
        }
    }
}

export function test_type_by_extension_case(mutable t: &testing::T) {
    const CUSTOM = "test/test; charset=iso-8859-1"
    const CAPS = "test/test; WAS=ALLCAPS"
    let cleanup = set_mime_init(function() {
        clear_mime_types()
        set_type(".TEST", CAPS)
        set_type(".tesT", CUSTOM)
    })
    defer cleanup()
    {
        let got = type_by_extension(".tesT")
        if got != CUSTOM {
            t.common.fatalf("for .tesT, got %q; want %q", got, CUSTOM)
        }
    }
    {
        let got = type_by_extension(".TEST")
        if got != CAPS {
            t.common.fatalf("for .TEST, got %q; want %s", got, CAPS)
        }
    }
    {
        let got = type_by_extension(".TesT")
        if got != CUSTOM {
            t.common.fatalf("for .TesT, got %q; want %q", got, CUSTOM)
        }
    }
}

// Regression: setExtensionType must pass the parsed type (justType) to FormatMediaType
// when defaulting charset for text/*. Passing the full MIME string breaks formatting
// when the string already contains parameters (e.g. "text/foo; bar=baz"), and
// FormatMediaType returns "".
export function test_add_extension_type_text_mime_with_params_default_charset(mutable t: &testing::T) {
    let cleanup = set_mime_init(function() {
        clear_mime_types()
    })
    defer cleanup()
    const EXT = ".regtxt"
    const IN = "text/x-reg; myparam=myvalue"
    {
        let err = add_extension_type(EXT, IN)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let got = type_by_extension(EXT)
    if got == "" {
        t.common.fatal("TypeByExtension: got empty string; want non-empty formatted text/* with default charset")
    }
    const WANT_SUBSTR = "charset=utf-8"
    if not strings::contains(got, WANT_SUBSTR) {
        t.common.fatalf("TypeByExtension(%q) = %q; want substring %q", EXT, got, WANT_SUBSTR)
    }
    if not strings::has_prefix(got, "text/x-reg") {
        t.common.fatalf("TypeByExtension(%q) = %q; want prefix text/x-reg", EXT, got)
    }
}

export function test_extensions_by_type(mutable t: &testing::T) {
    let cleanup = set_mime_init(function() {
        clear_mime_types()
        set_type(".gif", "image/gif")
        set_type(".a", "foo/letter")
        set_type(".b", "foo/letter")
        set_type(".B", "foo/letter")
        set_type(".PNG", "image/png")
    })
    defer cleanup()
    let tests: [struct { typ: string, want: [string], want_err: string }] = [struct { typ: string, want: [string], want_err: string } { typ: "image/gif", want: [".gif"] }, struct { typ: string, want: [string], want_err: string } { typ: "image/png", want: [".png"] }, struct { typ: string, want: [string], want_err: string } { typ: "foo/letter", want: [".a", ".b"] }, struct { typ: string, want: [string], want_err: string } { typ: "x/unknown", want: nil }]
    for tt in tests {
        let (got, err) = extensions_by_type(tt.typ)
        if err != nil and tt.want_err != "" and strings::contains(err.error(), tt.want_err) {
            continue
        }
        if err != nil {
            t.common.errorf("ExtensionsByType(%q) error: %v", tt.typ, err)
            continue
        }
        if tt.want_err != "" {
            t.common.errorf("ExtensionsByType(%q) = %q, %v; want error substring %q", tt.typ, got, err, tt.want_err)
            continue
        }
        if not slices::equal(got, tt.want) {
            t.common.errorf("ExtensionsByType(%q) = %q; want %q", tt.typ, got, tt.want)
        }
    }
}

export function test_lookup_mallocs(mutable t: &testing::T) {
    if asan::ENABLED {
        t.common.skip("test allocates more with -asan; see #70079")
    }
    let n = testing::allocs_per_run(10000, function() {
        type_by_extension(".html")
        type_by_extension(".HtML")
    })
    if n > 0 {
        t.common.errorf("allocs = %v; want 0", n)
    }
}

export function benchmark_type_by_extension(mutable b: &testing::B) {
    init_mime()
    b.reset_timer()
    for ext in [".html", ".HTML", ".unused"] {
        b.run(ext, function(mutable b: &testing::B) {
            b.run_parallel(function(mutable pb: &testing::PB) {
                while pb.next() {
                    type_by_extension(ext)
                }
            })
        })
    }
}

export function benchmark_extensions_by_type(mutable b: &testing::B) {
    init_mime()
    b.reset_timer()
    for typ in ["text/html", "text/html; charset=utf-8", "application/octet-stream"] {
        b.run(typ, function(mutable b: &testing::B) {
            b.run_parallel(function(mutable pb: &testing::PB) {
                while pb.next() {
                    {
                        let (_, err) = extensions_by_type(typ)
                        if err != nil {
                            b.common.fatal(err)
                        }
                    }
                }
            })
        })
    }
}

export function test_extensions_by_type2(mutable t: &testing::T) {
    let cleanup = set_mime_init(function() {
        clear_mime_types()
        set_mime_types(builtin_types_lower, builtin_types_lower)
    })
    defer cleanup()
    let tests: [struct { typ: string, want: [string] }] = [
        struct { typ: string, want: [string] } { typ: "application/postscript", want: [".ai", ".eps", ".ps"] },
        struct { typ: string, want: [string] } { typ: "application/vnd.android.package-archive", want: [".apk"] },
        struct { typ: string, want: [string] } { typ: "image/apng", want: [".apng"] },
        struct { typ: string, want: [string] } { typ: "image/avif", want: [".avif"] },
        struct { typ: string, want: [string] } { typ: "application/octet-stream", want: [".bin", ".com", ".exe"] },
        struct { typ: string, want: [string] } { typ: "image/bmp", want: [".bmp"] },
        struct { typ: string, want: [string] } { typ: "text/css; charset=utf-8", want: [".css"] },
        struct { typ: string, want: [string] } { typ: "text/csv; charset=utf-8", want: [".csv"] },
        struct { typ: string, want: [string] } { typ: "application/msword", want: [".doc"] },
        struct { typ: string, want: [string] } { typ: "application/vnd.openxmlformats-officedocument.wordprocessingml.document", want: [".docx"] },
        struct { typ: string, want: [string] } { typ: "text/html; charset=utf-8", want: [".ehtml", ".htm", ".html", ".shtml"] },
        struct { typ: string, want: [string] } { typ: "message/rfc822", want: [".eml"] },
        struct { typ: string, want: [string] } { typ: "audio/flac", want: [".flac"] },
        struct { typ: string, want: [string] } { typ: "image/gif", want: [".gif"] },
        struct { typ: string, want: [string] } { typ: "application/gzip", want: [".gz"] },
        struct { typ: string, want: [string] } { typ: "image/vnd.microsoft.icon", want: [".ico"] },
        struct { typ: string, want: [string] } { typ: "text/calendar; charset=utf-8", want: [".ics"] },
        struct { typ: string, want: [string] } { typ: "image/jpeg", want: [".jfif", ".jpeg", ".jpg", ".pjp", ".pjpeg"] },
        struct { typ: string, want: [string] } { typ: "text/javascript; charset=utf-8", want: [".js", ".mjs"] },
        struct { typ: string, want: [string] } { typ: "application/json", want: [".json"] },
        struct { typ: string, want: [string] } { typ: "audio/mp4", want: [".m4a"] },
        struct { typ: string, want: [string] } { typ: "audio/mpeg", want: [".mp3"] },
        struct { typ: string, want: [string] } { typ: "video/mp4", want: [".mp4"] },
        struct { typ: string, want: [string] } { typ: "audio/ogg", want: [".oga", ".ogg", ".opus"] },
        struct { typ: string, want: [string] } { typ: "video/ogg", want: [".ogv"] },
        struct { typ: string, want: [string] } { typ: "application/pdf", want: [".pdf"] },
        struct { typ: string, want: [string] } { typ: "image/png", want: [".png"] },
        struct { typ: string, want: [string] } { typ: "application/vnd.ms-powerpoint", want: [".ppt"] },
        struct { typ: string, want: [string] } { typ: "application/vnd.openxmlformats-officedocument.presentationml.presentation", want: [".pptx"] },
        struct { typ: string, want: [string] } { typ: "application/rdf+xml", want: [".rdf"] },
        struct { typ: string, want: [string] } { typ: "application/rtf", want: [".rtf"] },
        struct { typ: string, want: [string] } { typ: "image/svg+xml", want: [".svg"] },
        struct { typ: string, want: [string] } { typ: "text/plain; charset=utf-8", want: [".text", ".txt"] },
        struct { typ: string, want: [string] } { typ: "image/tiff", want: [".tif", ".tiff"] },
        struct { typ: string, want: [string] } { typ: "text/vtt; charset=utf-8", want: [".vtt"] },
        struct { typ: string, want: [string] } { typ: "application/wasm", want: [".wasm"] },
        struct { typ: string, want: [string] } { typ: "audio/wav", want: [".wav"] },
        struct { typ: string, want: [string] } { typ: "audio/webm", want: [".weba"] },
        struct { typ: string, want: [string] } { typ: "video/webm", want: [".webm"] },
        struct { typ: string, want: [string] } { typ: "image/webp", want: [".webp"] },
        struct { typ: string, want: [string] } { typ: "text/xml; charset=utf-8", want: [".xbl", ".xml", ".xsl"] },
        struct { typ: string, want: [string] } { typ: "image/x-xbitmap", want: [".xbm"] },
        struct { typ: string, want: [string] } { typ: "application/xhtml+xml", want: [".xht", ".xhtml"] },
        struct { typ: string, want: [string] } { typ: "application/vnd.ms-excel", want: [".xls"] },
        struct { typ: string, want: [string] } { typ: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", want: [".xlsx"] },
        struct { typ: string, want: [string] } { typ: "application/zip", want: [".zip"] }
    ]
    for tt in tests {
        let (got, err) = extensions_by_type(tt.typ)
        if err != nil {
            t.common.errorf("ExtensionsByType(%q): %v", tt.typ, err)
            continue
        }
        if not slices::equal(got, tt.want) {
            t.common.errorf("ExtensionsByType(%q) = %q; want %q", tt.typ, got, tt.want)
        }
    }
}
