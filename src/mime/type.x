// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package mime implements parts of the MIME spec.

// Translated from go1.27.5 src/mime/type.go
module mime

import fmt
import slices
import strings
import sync

let mutable mime_types = sync::Map {}

let mutable mime_types_lower = sync::Map {}

// extensions maps from MIME type to list of lowercase file
// extensions: "image/jpeg" => [".jfif", ".jpg", ".jpeg", ".pjp", ".pjpeg"]
let mutable extensions_mu = sync::Mutex {}

let mutable extensions = sync::Map {}

// set_mime_types is used by initMime's non-test path, and by tests.
function set_mime_types(lower_ext: {string: string}, mix_ext: {string: string}) {
    mime_types.clear()
    mime_types_lower.clear()
    extensions.clear()
    for (k, v) in lower_ext {
        mime_types_lower.store(k, v)
    }
    for (k, v) in mix_ext {
        mime_types.store(k, v)
    }
    extensions_mu.lock()
    defer extensions_mu.unlock()
    for (k, v) in lower_ext {
        let (just_type, _, err) = parse_media_type(v)
        if err != nil {
            panic(err)
        }
        let mutable exts: [string] = nil
        {
            let (ei, ok) = extensions.load(just_type)
            if ok {
                exts = assert_as<[string]>(ei)
            }
        }
        extensions.store(just_type, exts.appending(k))
    }
}

// A type is listed here if both Firefox and Chrome included them in their own
// lists.  In the case where they contradict they are deconflicted using IANA's
// listed media types https://www.iana.org/assignments/media-types/media-types.xhtml
// Chrome's MIME mappings to file extensions are defined at
// https://chromium.googlesource.com/chromium/src.git/+/refs/heads/main/net/base/mime_util.cc
// Firefox's MIME types can be found at
// https://github.com/mozilla-firefox/firefox/blob/main/netwerk/mime/nsMimeTypes.h
// and the mappings to file extensions at
// https://github.com/mozilla-firefox/firefox/blob/main/uriloader/exthandler/nsExternalHelperAppService.cpp
let builtin_types_lower = {
    ".ai": "application/postscript",
    ".apk": "application/vnd.android.package-archive",
    ".apng": "image/apng",
    ".avif": "image/avif",
    ".bin": "application/octet-stream",
    ".bmp": "image/bmp",
    ".com": "application/octet-stream",
    ".css": "text/css; charset=utf-8",
    ".csv": "text/csv; charset=utf-8",
    ".doc": "application/msword",
    ".docx": "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
    ".ehtml": "text/html; charset=utf-8",
    ".eml": "message/rfc822",
    ".eps": "application/postscript",
    ".exe": "application/octet-stream",
    ".flac": "audio/flac",
    ".gif": "image/gif",
    ".gz": "application/gzip",
    ".htm": "text/html; charset=utf-8",
    ".html": "text/html; charset=utf-8",
    ".ico": "image/vnd.microsoft.icon",
    ".ics": "text/calendar; charset=utf-8",
    ".jfif": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".jpg": "image/jpeg",
    ".js": "text/javascript; charset=utf-8",
    ".json": "application/json",
    ".m4a": "audio/mp4",
    ".mjs": "text/javascript; charset=utf-8",
    ".mp3": "audio/mpeg",
    ".mp4": "video/mp4",
    ".oga": "audio/ogg",
    ".ogg": "audio/ogg",
    ".ogv": "video/ogg",
    ".opus": "audio/ogg",
    ".pdf": "application/pdf",
    ".pjp": "image/jpeg",
    ".pjpeg": "image/jpeg",
    ".png": "image/png",
    ".ppt": "application/vnd.ms-powerpoint",
    ".pptx": "application/vnd.openxmlformats-officedocument.presentationml.presentation",
    ".ps": "application/postscript",
    ".rdf": "application/rdf+xml",
    ".rtf": "application/rtf",
    ".shtml": "text/html; charset=utf-8",
    ".svg": "image/svg+xml",
    ".text": "text/plain; charset=utf-8",
    ".tif": "image/tiff",
    ".tiff": "image/tiff",
    ".txt": "text/plain; charset=utf-8",
    ".vtt": "text/vtt; charset=utf-8",
    ".wasm": "application/wasm",
    ".wav": "audio/wav",
    ".weba": "audio/webm",
    ".webm": "video/webm",
    ".webp": "image/webp",
    ".xbl": "text/xml; charset=utf-8",
    ".xbm": "image/x-xbitmap",
    ".xht": "application/xhtml+xml",
    ".xhtml": "application/xhtml+xml",
    ".xls": "application/vnd.ms-excel",
    ".xlsx": "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
    ".xml": "text/xml; charset=utf-8",
    ".xsl": "text/xml; charset=utf-8",
    ".zip": "application/zip",
}

let mutable once = sync::Once {}

let mutable test_init_mime: () -> unit = nil

let mutable os_init_mime: () -> unit = nil

function init_mime() {
    {
        let fn = test_init_mime
        if fn != nil {
            fn()
        } else {
            set_mime_types(builtin_types_lower, builtin_types_lower)
            os_init_mime()
        }
    }
}

// type_by_extension returns the MIME type associated with the file extension ext.
// The extension ext should begin with a leading dot, as in ".html".
// When ext has no associated type, TypeByExtension returns "".
// Extensions are looked up first case-sensitively, then case-insensitively.
// The built-in table is small but on unix it is augmented by the local
// system's MIME-info database or mime.types file(s) if available under one or
// more of these names:
// /usr/local/share/mime/globs2
// /usr/share/mime/globs2
// /etc/mime.types
// /etc/apache2/mime.types
// /etc/apache/mime.types
// /etc/httpd/conf/mime.types
// On Windows, MIME types are extracted from the registry.
// Text types have the charset parameter set to "utf-8" by default.
export function type_by_extension(ext: string) -> string {
    once.do(init_mime)
    {
        let (v, ok) = mime_types.load(ext)
        if ok {
            return assert_as<string>(v)
        }
    }
    let buf: [byte; 10] = ([byte; 10])::zero()
    let mutable lower = buf[..<0]
    const UTF8_RUNE_SELF = 0x80
    {
        let mutable i = 0
        while i < ext.length() {
            let c = ext[i]
            if c >= UTF8_RUNE_SELF {
                let (si, _) = mime_types_lower.load(strings::to_lower(ext))
                let (s, _) = try_as<string>(si)
                return s
            }
            if 'A' <= c and c <= 'Z' {
                lower = lower.appending(c + 'a' - 'A')
            } else {
                lower = lower.appending(c)
            }
            i += 1
        }
    }
    let (si, _) = mime_types_lower.load(lower as string)
    let (s, _) = try_as<string>(si)
    return s
}

// extensions_by_type returns the extensions known to be associated with the MIME
// type typ. The returned extensions will each begin with a leading dot, as in
// ".html". When typ has no associated extensions, ExtensionsByType returns an
// nil slice.
// The built-in table is small but on unix it is augmented by the local
// system's MIME-info database or mime.types file(s) if available under one or
// more of these names:
// /usr/local/share/mime/globs2
// /usr/share/mime/globs2
// /etc/mime.types
// /etc/apache2/mime.types
// /etc/apache/mime.types
// /etc/httpd/conf/mime.types
// On Windows, extensions are extracted from the registry.
export function extensions_by_type(typ: string) -> ([string], Error) {
    let (just_type, _, err) = parse_media_type(typ)
    if err != nil {
        return (nil, err)
    }
    once.do(init_mime)
    let (s, ok) = extensions.load(just_type)
    if not ok {
        return (nil, nil)
    }
    let ret = (nil as [string]).extend(assert_as<[string]>(s))
    slices::sort(ret)
    return (ret, nil)
}

// add_extension_type sets the MIME type associated with
// the extension ext to typ. The extension should begin with
// a leading dot, as in ".html".
export function add_extension_type(ext: string, typ: string) -> Error {
    if not strings::has_prefix(ext, ".") {
        return fmt::errorf("mime: extension %q missing leading dot", ext)
    }
    once.do(init_mime)
    return set_extension_type(ext, typ)
}

function set_extension_type(extension: string, mutable mime_type: string) -> Error {
    let (just_type, mutable param, err) = parse_media_type(mime_type)
    if err != nil {
        return err
    }
    if strings::has_prefix(mime_type, "text/") and param["charset"] == "" {
        param["charset"] = "utf-8"
        mime_type = format_media_type(just_type, param)
    }
    let ext_lower = strings::to_lower(extension)
    mime_types.store(extension, mime_type)
    mime_types_lower.store(ext_lower, mime_type)
    extensions_mu.lock()
    defer extensions_mu.unlock()
    let mutable exts: [string] = nil
    {
        let (ei, ok) = extensions.load(just_type)
        if ok {
            exts = assert_as<[string]>(ei)
        }
    }
    for v in exts {
        if v == ext_lower {
            return nil
        }
    }
    extensions.store(just_type, exts.appending(ext_lower))
    return nil
}
