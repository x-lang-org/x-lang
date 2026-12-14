// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/internal/http3/qpack_static.go
module http3

import sync

struct TableEntry {
    name: string,
    value: string,
}

// static_table_entry returns the static table entry with the given index.
function static_table_entry(index: int64) -> (TableEntry, Error) {
    if index >= static_table_entries.length() as int64 {
        return (TableEntry {}, ERR_QPACK_DECOMPRESSION_FAILED)
    }
    return (static_table_entries[index], nil)
}

function init_static_table_maps() {
    static_table_by_name = ({string: integer})::new()
    static_table_by_name_value = ({TableEntry: integer})::new()
    for (i, ent) in static_table_entries {
        {
            let (_, ok) = static_table_by_name[ent.name]
            if not ok {
                static_table_by_name[ent.name] = i
            }
        }
        static_table_by_name_value[ent] = i
    }
}

let mutable static_table_once = sync::Once {}

let mutable static_table_by_name: {string: integer} = nil

let mutable static_table_by_name_value: {TableEntry: integer} = nil

// https://www.rfc-editor.org/rfc/rfc9204.html#appendix-A
// Note that this is different from the HTTP/2 static table.
let static_table_entries: [TableEntry; 99] = [
    TableEntry { name: ":authority", value: "" }, TableEntry { name: ":path", value: "/" },
    TableEntry { name: "age", value: "0" },
    TableEntry { name: "content-disposition", value: "" },
    TableEntry { name: "content-length", value: "0" },
    TableEntry { name: "cookie", value: "" }, TableEntry { name: "date", value: "" },
    TableEntry { name: "etag", value: "" },
    TableEntry { name: "if-modified-since", value: "" },
    TableEntry { name: "if-none-match", value: "" },
    TableEntry { name: "last-modified", value: "" }, TableEntry { name: "link", value: "" },
    TableEntry { name: "location", value: "" }, TableEntry { name: "referer", value: "" },
    TableEntry { name: "set-cookie", value: "" },
    TableEntry { name: ":method", value: "CONNECT" },
    TableEntry { name: ":method", value: "DELETE" },
    TableEntry { name: ":method", value: "GET" },
    TableEntry { name: ":method", value: "HEAD" },
    TableEntry { name: ":method", value: "OPTIONS" },
    TableEntry { name: ":method", value: "POST" },
    TableEntry { name: ":method", value: "PUT" },
    TableEntry { name: ":scheme", value: "http" },
    TableEntry { name: ":scheme", value: "https" },
    TableEntry { name: ":status", value: "103" }, TableEntry { name: ":status", value: "200" },
    TableEntry { name: ":status", value: "304" }, TableEntry { name: ":status", value: "404" },
    TableEntry { name: ":status", value: "503" }, TableEntry { name: "accept", value: "*/*" },
    TableEntry { name: "accept", value: "application/dns-message" },
    TableEntry { name: "accept-encoding", value: "gzip, deflate, br" },
    TableEntry { name: "accept-ranges", value: "bytes" },
    TableEntry { name: "access-control-allow-headers", value: "cache-control" },
    TableEntry { name: "access-control-allow-headers", value: "content-type" },
    TableEntry { name: "access-control-allow-origin", value: "*" },
    TableEntry { name: "cache-control", value: "max-age=0" },
    TableEntry { name: "cache-control", value: "max-age=2592000" },
    TableEntry { name: "cache-control", value: "max-age=604800" },
    TableEntry { name: "cache-control", value: "no-cache" },
    TableEntry { name: "cache-control", value: "no-store" },
    TableEntry { name: "cache-control", value: "public, max-age=31536000" },
    TableEntry { name: "content-encoding", value: "br" },
    TableEntry { name: "content-encoding", value: "gzip" },
    TableEntry { name: "content-type", value: "application/dns-message" },
    TableEntry { name: "content-type", value: "application/javascript" },
    TableEntry { name: "content-type", value: "application/json" },
    TableEntry { name: "content-type", value: "application/x-www-form-urlencoded" },
    TableEntry { name: "content-type", value: "image/gif" },
    TableEntry { name: "content-type", value: "image/jpeg" },
    TableEntry { name: "content-type", value: "image/png" },
    TableEntry { name: "content-type", value: "text/css" },
    TableEntry { name: "content-type", value: "text/html; charset=utf-8" },
    TableEntry { name: "content-type", value: "text/plain" },
    TableEntry { name: "content-type", value: "text/plain;charset=utf-8" },
    TableEntry { name: "range", value: "bytes=0-" },
    TableEntry { name: "strict-transport-security", value: "max-age=31536000" },
    TableEntry { name: "strict-transport-security", value: "max-age=31536000; includesubdomains" },
    TableEntry { name: "strict-transport-security", value: "max-age=31536000; includesubdomains; preload" },
    TableEntry { name: "vary", value: "accept-encoding" },
    TableEntry { name: "vary", value: "origin" },
    TableEntry { name: "x-content-type-options", value: "nosniff" },
    TableEntry { name: "x-xss-protection", value: "1; mode=block" },
    TableEntry { name: ":status", value: "100" }, TableEntry { name: ":status", value: "204" },
    TableEntry { name: ":status", value: "206" }, TableEntry { name: ":status", value: "302" },
    TableEntry { name: ":status", value: "400" }, TableEntry { name: ":status", value: "403" },
    TableEntry { name: ":status", value: "421" }, TableEntry { name: ":status", value: "425" },
    TableEntry { name: ":status", value: "500" },
    TableEntry { name: "accept-language", value: "" },
    TableEntry { name: "access-control-allow-credentials", value: "FALSE" },
    TableEntry { name: "access-control-allow-credentials", value: "TRUE" },
    TableEntry { name: "access-control-allow-headers", value: "*" },
    TableEntry { name: "access-control-allow-methods", value: "get" },
    TableEntry { name: "access-control-allow-methods", value: "get, post, options" },
    TableEntry { name: "access-control-allow-methods", value: "options" },
    TableEntry { name: "access-control-expose-headers", value: "content-length" },
    TableEntry { name: "access-control-request-headers", value: "content-type" },
    TableEntry { name: "access-control-request-method", value: "get" },
    TableEntry { name: "access-control-request-method", value: "post" },
    TableEntry { name: "alt-svc", value: "clear" },
    TableEntry { name: "authorization", value: "" },
    TableEntry { name: "content-security-policy", value: "script-src 'none'; object-src 'none'; base-uri 'none'" },
    TableEntry { name: "early-data", value: "1" }, TableEntry { name: "expect-ct", value: "" },
    TableEntry { name: "forwarded", value: "" }, TableEntry { name: "if-range", value: "" },
    TableEntry { name: "origin", value: "" },
    TableEntry { name: "purpose", value: "prefetch" },
    TableEntry { name: "server", value: "" },
    TableEntry { name: "timing-allow-origin", value: "*" },
    TableEntry { name: "upgrade-insecure-requests", value: "1" },
    TableEntry { name: "user-agent", value: "" },
    TableEntry { name: "x-forwarded-for", value: "" },
    TableEntry { name: "x-frame-options", value: "deny" },
    TableEntry { name: "x-frame-options", value: "sameorigin" }
]
