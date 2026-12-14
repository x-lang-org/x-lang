// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/textproto/header.go
module textproto

// A MIMEHeader represents a MIME-style header mapping
// keys to sets of values.
export type MIMEHeader = {string: [string]}

// MIMEHeader.add adds the key, value pair to the header.
// It appends to any existing values associated with key.
export function (mutable h: MIMEHeader).add(mutable key: string, value: string) {
    key = canonical_mime_header_key(key)
    h[key] = h[key].appending(value)
}

// MIMEHeader.set sets the header entries associated with key to
// the single element value. It replaces any existing
// values associated with key.
export function (mutable h: MIMEHeader).set(key: string, value: string) {
    h[canonical_mime_header_key(key)] = [value]
}

// MIMEHeader.get gets the first value associated with the given key.
// It is case insensitive; `canonical_mime_header_key` is used
// to canonicalize the provided key.
// If there are no values associated with the key, Get returns "".
// To use non-canonical keys, access the map directly.
export function (h: MIMEHeader).get(key: string) -> string {
    if h == nil {
        return ""
    }
    let v = h[canonical_mime_header_key(key)]
    if v.length() == 0 {
        return ""
    }
    return v[0]
}

// MIMEHeader.values returns all values associated with the given key.
// It is case insensitive; `canonical_mime_header_key` is
// used to canonicalize the provided key. To use non-canonical
// keys, access the map directly.
// The returned slice is not a copy.
export function (h: MIMEHeader).values(key: string) -> [string] {
    if h == nil {
        return nil
    }
    return h[canonical_mime_header_key(key)]
}

// MIMEHeader.del deletes the values associated with key.
export function (h: MIMEHeader).del(key: string) {
    h.remove(canonical_mime_header_key(key))
}
