// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/internal/sniff.go
module internal

import bytes
import encoding.binary

// The algorithm uses at most SniffLen bytes to make its decision.
export const SNIFF_LEN = 512

// detect_content_type implements the algorithm described
// at https://mimesniff.spec.whatwg.org/ to determine the
// Content-Type of the given data. It considers at most the
// first 512 bytes of data. DetectContentType always returns
// a valid MIME type: if it cannot determine a more specific one, it
// returns "application/octet-stream".
export function detect_content_type(mutable data: [byte]) -> string {
    if data.length() > SNIFF_LEN {
        data = data[..<SNIFF_LEN]
    }
    let mutable first_non_ws = 0
    while first_non_ws < data.length() and is_ws(data[first_non_ws]) {
        first_non_ws += 1
    }
    for sig in sniff_signatures {
        {
            let ct = sig.match(data, first_non_ws)
            if ct != "" {
                return ct
            }
        }
    }
    return "application/octet-stream"
}

// is_ws reports whether the provided byte is a whitespace byte (0xWS)
// as defined in https://mimesniff.spec.whatwg.org/#terminology.
function is_ws(b: byte) -> boolean {
    when b is {
        '\t' | '\n' | '\x0c' | '\r' | ' ' => {
            return true
        }
    }
    return false
}

// is_tt reports whether the provided byte is a tag-terminating byte (0xTT)
// as defined in https://mimesniff.spec.whatwg.org/#terminology.
function is_tt(b: byte) -> boolean {
    when b is {
        ' ' | '>' => {
            return true
        }
    }
    return false
}

interface SniffSig {
    private function match(data: [byte], first_non_ws: integer) -> string
}

// Data matching the table in section 6.
let sniff_signatures: [SniffSig] = ["<!DOCTYPE HTML" as HtmlSig, "<HTML" as HtmlSig, "<HEAD" as HtmlSig, "<SCRIPT" as HtmlSig, "<IFRAME" as HtmlSig, "<H1" as HtmlSig, "<DIV" as HtmlSig, "<FONT" as HtmlSig, "<TABLE" as HtmlSig, "<A" as HtmlSig, "<STYLE" as HtmlSig, "<TITLE" as HtmlSig, "<B" as HtmlSig, "<BODY" as HtmlSig, "<BR" as HtmlSig, "<P" as HtmlSig, "<!--" as HtmlSig, &MaskedSig {
    mask: "\xFF\xFF\xFF\xFF\xFF" as [byte],
    pat: "<?xml" as [byte],
    skip_ws: true,
    ct: "text/xml; charset=utf-8",
}, &ExactSig { sig: "%PDF-" as [byte], ct: "application/pdf" }, &ExactSig { sig: "%!PS-Adobe-" as [byte], ct: "application/postscript" }, &MaskedSig { mask: "\xFF\xFF\x00\x00" as [byte], pat: "\xFE\xFF\x00\x00" as [byte], ct: "text/plain; charset=utf-16be" }, &MaskedSig { mask: "\xFF\xFF\x00\x00" as [byte], pat: "\xFF\xFE\x00\x00" as [byte], ct: "text/plain; charset=utf-16le" }, &MaskedSig { mask: "\xFF\xFF\xFF\x00" as [byte], pat: "\xEF\xBB\xBF\x00" as [byte], ct: "text/plain; charset=utf-8" }, &ExactSig { sig: "\x00\x00\x01\x00" as [byte], ct: "image/x-icon" }, &ExactSig { sig: "\x00\x00\x02\x00" as [byte], ct: "image/x-icon" }, &ExactSig { sig: "BM" as [byte], ct: "image/bmp" }, &ExactSig { sig: "GIF87a" as [byte], ct: "image/gif" }, &ExactSig { sig: "GIF89a" as [byte], ct: "image/gif" }, &MaskedSig { mask: "\xFF\xFF\xFF\xFF\x00\x00\x00\x00\xFF\xFF\xFF\xFF\xFF\xFF" as [byte], pat: "RIFF\x00\x00\x00\x00WEBPVP" as [byte], ct: "image/webp" }, &ExactSig { sig: "\x89PNG\x0D\x0A\x1A\x0A" as [byte], ct: "image/png" }, &ExactSig { sig: "\xFF\xD8\xFF" as [byte], ct: "image/jpeg" }, &MaskedSig { mask: "\xFF\xFF\xFF\xFF\x00\x00\x00\x00\xFF\xFF\xFF\xFF" as [byte], pat: "FORM\x00\x00\x00\x00AIFF" as [byte], ct: "audio/aiff" }, &MaskedSig { mask: "\xFF\xFF\xFF" as [byte], pat: "ID3" as [byte], ct: "audio/mpeg" }, &MaskedSig { mask: "\xFF\xFF\xFF\xFF\xFF" as [byte], pat: "OggS\x00" as [byte], ct: "application/ogg" }, &MaskedSig { mask: "\xFF\xFF\xFF\xFF\xFF\xFF\xFF\xFF" as [byte], pat: "MThd\x00\x00\x00\x06" as [byte], ct: "audio/midi" }, &MaskedSig { mask: "\xFF\xFF\xFF\xFF\x00\x00\x00\x00\xFF\xFF\xFF\xFF" as [byte], pat: "RIFF\x00\x00\x00\x00AVI " as [byte], ct: "video/avi" }, &MaskedSig { mask: "\xFF\xFF\xFF\xFF\x00\x00\x00\x00\xFF\xFF\xFF\xFF" as [byte], pat: "RIFF\x00\x00\x00\x00WAVE" as [byte], ct: "audio/wave" }, Mp4Sig {}, &ExactSig { sig: "\x1A\x45\xDF\xA3" as [byte], ct: "video/webm" }, &MaskedSig { pat: "\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00LP" as [byte], mask: "\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\xFF\xFF" as [byte], ct: "application/vnd.ms-fontobject" }, &ExactSig { sig: "\x00\x01\x00\x00" as [byte], ct: "font/ttf" }, &ExactSig { sig: "OTTO" as [byte], ct: "font/otf" }, &ExactSig { sig: "ttcf" as [byte], ct: "font/collection" }, &ExactSig { sig: "wOFF" as [byte], ct: "font/woff" }, &ExactSig { sig: "wOF2" as [byte], ct: "font/woff2" }, &ExactSig { sig: "\x1F\x8B\x08" as [byte], ct: "application/x-gzip" }, &ExactSig { sig: "PK\x03\x04" as [byte], ct: "application/zip" }, &ExactSig { sig: "Rar!\x1A\x07\x00" as [byte], ct: "application/x-rar-compressed" }, &ExactSig { sig: "Rar!\x1A\x07\x01\x00" as [byte], ct: "application/x-rar-compressed" }, &ExactSig { sig: "\x00\x61\x73\x6D" as [byte], ct: "application/wasm" }, TextSig {}]

struct ExactSig {
    sig: [byte],
    ct: string,
}

function (e: &ExactSig).match(data: [byte], first_non_ws: integer) -> string {
    if bytes::has_prefix(data, e.sig) {
        return e.ct
    }
    return ""
}

struct MaskedSig {
    mask: [byte],
    pat: [byte],
    skip_ws: boolean,
    ct: string,
}

function (m: &MaskedSig).match(mutable data: [byte], first_non_ws: integer) -> string {
    if m.skip_ws {
        data = data[first_non_ws..]
    }
    if m.pat.length() != m.mask.length() {
        return ""
    }
    if data.length() < m.pat.length() {
        return ""
    }
    for (i, pb) in m.pat {
        let masked_data = data[i] & m.mask[i]
        if masked_data != pb {
            return ""
        }
    }
    return m.ct
}

type HtmlSig = [byte]

function (h: HtmlSig).match(mutable data: [byte], first_non_ws: integer) -> string {
    data = data[first_non_ws..]
    if data.length() < h.length() + 1 {
        return ""
    }
    for (i, b) in h {
        let mutable db = data[i]
        if 'A' <= b and b <= 'Z' {
            db &= 0xDF
        }
        if b != db {
            return ""
        }
    }
    if not is_tt(data[h.length()]) {
        return ""
    }
    return "text/html; charset=utf-8"
}

let mp4ftype = "ftyp" as [byte]

let mp4 = "mp4" as [byte]

struct Mp4Sig {}

function (Mp4Sig).match(data: [byte], first_non_ws: integer) -> string {
    if data.length() < 12 {
        return ""
    }
    let box_size = binary::big_endian.uint32(data[..<4]) as integer
    if data.length() < box_size or box_size % 4 != 0 {
        return ""
    }
    if not bytes::equal(data[4..<8], mp4ftype) {
        return ""
    }
    {
        let mutable st = 8
        while st < box_size {
            if st == 12 {
                st += 4
                continue
            }
            if bytes::equal(data[st..<st + 3], mp4) {
                return "video/mp4"
            }
            st += 4
        }
    }
    return ""
}

struct TextSig {}

function (TextSig).match(data: [byte], first_non_ws: integer) -> string {
    for b in data[first_non_ws..] {
        when {
            b <= 0x08 | b == 0x0B | 0x0E <= b and b <= 0x1A | 0x1C <= b and b <= 0x1F => {
                return ""
            }
        }
    }
    return "text/plain; charset=utf-8"
}
