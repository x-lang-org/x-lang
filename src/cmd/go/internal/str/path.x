// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/str/path.go
module str

import os
import path.filepath
import runtime
import strings

// has_path_prefix reports whether the slash-separated path s
// begins with the elements in prefix.
export function has_path_prefix(s: string, prefix: string) -> boolean {
    if s.length() == prefix.length() {
        return s == prefix
    }
    if prefix == "" {
        return true
    }
    if s.length() > prefix.length() {
        if prefix[prefix.length() - 1] == '/' or s[prefix.length()] == '/' {
            return s[..<prefix.length()] == prefix
        }
    }
    return false
}

// has_file_path_prefix reports whether the filesystem path s
// begins with the elements in prefix.
// HasFilePathPrefix is case-sensitive (except for volume names) even if the
// filesystem is not, does not apply Unicode normalization even if the
// filesystem does, and assumes that all path separators are canonicalized to
// filepath.Separator (as returned by filepath.Clean).
export function has_file_path_prefix(mutable s: string, mutable prefix: string) -> boolean {
    let mutable sv = filepath::volume_name(s)
    let mutable pv = filepath::volume_name(prefix)
    s = s[sv.length()..]
    prefix = prefix[pv.length()..]
    if sv != pv {
        sv = strings::to_upper(sv)
        pv = strings::to_upper(pv)
    }
    when {
        sv != pv => {
            return false
        }
        s.length() == prefix.length() => {
            return s == prefix
        }
        prefix == "" => {
            return true
        }
        s.length() > prefix.length() => {
            if prefix[prefix.length() - 1] == filepath::SEPARATOR {
                return strings::has_prefix(s, prefix)
            }
            return s[prefix.length()] == filepath::SEPARATOR and s[..<prefix.length()] == prefix
        }
        _ => {
            return false
        }
    }
}

// trim_file_path_prefix returns s without the leading path elements in prefix,
// such that joining the string to prefix produces s.
// If s does not start with prefix (HasFilePathPrefix with the same arguments
// returns false), TrimFilePathPrefix returns s. If s equals prefix,
// TrimFilePathPrefix returns "".
export function trim_file_path_prefix(s: string, prefix: string) -> string {
    if prefix == "" {
        return s
    }
    if not has_file_path_prefix(s, prefix) {
        return s
    }
    let mutable trimmed = s[prefix.length()..]
    if trimmed.length() > 0 and os::is_path_separator(trimmed[0]) {
        if runtime::GOOS == "windows" and prefix == filepath::volume_name(prefix) and prefix.length() == 2 and prefix[1] == ':' {
        } else {
            trimmed = trimmed[1..]
        }
    }
    return trimmed
}

// with_file_path_separator returns s with a trailing path separator, or the empty
// string if s is empty.
export function with_file_path_separator(s: string) -> string {
    if s == "" or os::is_path_separator(s[s.length() - 1]) {
        return s
    }
    return s + (filepath::SEPARATOR as string)
}

// quote_glob returns s with all Glob metacharacters quoted.
// We don't try to handle backslash here, as that can appear in a
// file path on Windows.
export function quote_glob(s: string) -> string {
    if not strings::contains_any(s, "*?[]") {
        return s
    }
    let mutable sb = strings::Builder {}
    for c in s {
        when c is {
            '*' | '?' | '[' | ']' => {
                sb.write_byte('\\')
            }
        }
        sb.write_rune(c)
    }
    return sb.string()
}
