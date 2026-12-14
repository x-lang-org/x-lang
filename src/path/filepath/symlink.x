// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/path/filepath/symlink.go
module filepath

import errors
import internal.filepathlite
import io.fs
import os
import runtime
import syscall

function walk_symlinks(mutable path: string) -> (string, Error) {
    let mutable vol_len = filepathlite::volume_name_len(path)
    let path_separator = os::PATH_SEPARATOR as string
    if vol_len < path.length() and os::is_path_separator(path[vol_len]) {
        vol_len += 1
    }
    let mutable vol = path[..<vol_len]
    let mutable dest = vol
    let mutable links_walked = 0
    {
        let mutable start = vol_len
        let mutable end = vol_len
        while start < path.length() {
            while start < path.length() and os::is_path_separator(path[start]) {
                start += 1
            }
            end = start
            while end < path.length() and not os::is_path_separator(path[end]) {
                end += 1
            }
            let is_windows_dot = runtime::GOOS == "windows" and path[filepathlite::volume_name_len(path)..] == "."
            if end == start {
                break
            } else if path[start..<end] == "." and not is_windows_dot {
                start = end
                continue
            } else if path[start..<end] == ".." {
                let mutable r: integer = 0
                {
                    r = dest.length() - 1
                    while r >= vol_len {
                        if os::is_path_separator(dest[r]) {
                            break
                        }
                        r -= 1
                    }
                }
                if r < vol_len or dest[r + 1..] == ".." {
                    if dest.length() > vol_len {
                        dest += path_separator
                    }
                    dest += ".."
                } else {
                    dest = dest[..<r]
                }
                start = end
                continue
            }
            if dest.length() > filepathlite::volume_name_len(dest) and not os::is_path_separator(dest[dest.length() - 1]) {
                dest += path_separator
            }
            dest += path[start..<end]
            let (fi, mutable err) = os::lstat(dest)
            if err != nil {
                return ("", err)
            }
            if fi.mode() & fs::MODE_SYMLINK == 0 {
                if not fi.mode().is_dir() and end < path.length() {
                    return ("", syscall::ENOTDIR)
                }
                start = end
                continue
            }
            links_walked += 1
            if links_walked > 255 {
                return ("", errors::new("EvalSymlinks: too many links"))
            }
            let mutable link: string = ""
            (link, err) = os::readlink(dest)
            if err != nil {
                return ("", err)
            }
            if is_windows_dot and not is_abs(link) {
                break
            }
            path = link + path[end..]
            let mutable v = filepathlite::volume_name_len(link)
            if v > 0 {
                if v < link.length() and os::is_path_separator(link[v]) {
                    v += 1
                }
                vol = link[..<v]
                dest = vol
                end = vol.length()
            } else if link.length() > 0 and os::is_path_separator(link[0]) {
                dest = link[..<1]
                end = 1
                vol = link[..<1]
                vol_len = 1
            } else {
                let mutable r: integer = 0
                {
                    r = dest.length() - 1
                    while r >= vol_len {
                        if os::is_path_separator(dest[r]) {
                            break
                        }
                        r -= 1
                    }
                }
                if r < vol_len {
                    dest = vol
                } else {
                    dest = dest[..<r]
                }
                end = 0
            }
            start = end
        }
    }
    return (clean(dest), nil)
}
