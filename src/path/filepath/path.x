// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package filepath implements utility routines for manipulating filename paths
// in a way compatible with the target operating system-defined file paths.
//
// The filepath package uses either forward slashes or backslashes,
// depending on the operating system. To process paths such as URLs
// that always use forward slashes regardless of the operating
// system, see the [path] package.

// Translated from go1.27.5 src/path/filepath/path.go
module filepath

import errors
import internal.bytealg
import internal.filepathlite
import io.fs
import os
import slices

export const SEPARATOR = os::PATH_SEPARATOR

export const LIST_SEPARATOR = os::PATH_LIST_SEPARATOR

// clean returns the shortest path name equivalent to path
// by purely lexical processing. It applies the following rules
// iteratively until no further processing can be done:
// 1. Replace multiple `SEPARATOR` elements with a single one.
// 2. Eliminate each . path name element (the current directory).
// 3. Eliminate each inner .. path name element (the parent directory)
// along with the non-.. element that precedes it.
// 4. Eliminate .. elements that begin a rooted path:
// that is, replace "/.." by "/" at the beginning of a path,
// assuming Separator is '/'.
// The returned path ends in a slash only if it represents a root directory,
// such as "/" on Unix or `C:\` on Windows.
// Finally, any occurrences of slash are replaced by Separator.
// If the result of this process is an empty string, Clean
// returns the string ".".
// On Windows, Clean does not modify the volume name other than to replace
// occurrences of "/" with `\`.
// For example, Clean("//host/share/../x") returns `\\host\share\x`.
// See also Rob Pike, “Lexical File Names in Plan 9 or
// Getting Dot-Dot Right,”
// https://9p.io/sys/doc/lexnames.html
export function clean(path: string) -> string {
    return filepathlite::clean(path)
}

// is_local reports whether path, using lexical analysis only, has all of these properties:
// - is within the subtree rooted at the directory in which path is evaluated
// - is not an absolute path
// - is not empty
// - on Windows, is not a reserved name such as "NUL"
// If IsLocal(path) returns true, then
// Join(base, path) will always produce a path contained within base and
// Clean(path) will always produce an unrooted path with no ".." path elements.
// IsLocal is a purely lexical operation.
// In particular, it does not account for the effect of any symbolic links
// that may exist in the filesystem.
export function is_local(path: string) -> boolean {
    return filepathlite::is_local(path)
}

// localize converts a slash-separated path into an operating system path.
// The input path must be a valid path as reported by [io/fs.ValidPath].
// Localize returns an error if the path cannot be represented by the operating system.
// For example, the path a\b is rejected on Windows, on which \ is a separator
// character and cannot be part of a filename.
// The path returned by Localize will always be local, as reported by IsLocal.
export function localize(path: string) -> (string, Error) {
    return filepathlite::localize(path)
}

// to_slash returns the result of replacing each separator character
// in path with a slash ('/') character. Multiple separators are
// replaced by multiple slashes.
export function to_slash(path: string) -> string {
    return filepathlite::to_slash(path)
}

// from_slash returns the result of replacing each slash ('/') character
// in path with a separator character. Multiple slashes are replaced
// by multiple separators.
// See also the Localize function, which converts a slash-separated path
// as used by the io/fs package to an operating system path.
export function from_slash(path: string) -> string {
    return filepathlite::from_slash(path)
}

// split_list splits a list of paths joined by the OS-specific `LIST_SEPARATOR`,
// usually found in PATH or GOPATH environment variables.
// Unlike strings.Split, SplitList returns an empty slice when passed an empty
// string.
export function split_list(path: string) -> [string] {
    return split_list_inner(path)
}

// split splits path immediately following the final `SEPARATOR`,
// separating it into a directory and file name component.
// If there is no Separator in path, Split returns an empty dir
// and file set to path.
// The returned values have the property that path = dir+file.
export function split(path: string) -> (string, string) {
    return filepathlite::split(path)
}

// join joins any number of path elements into a single path,
// separating them with an OS specific `SEPARATOR`. Empty elements
// are ignored. The result is Cleaned. However, if the argument
// list is empty or all its elements are empty, Join returns
// an empty string.
// On Windows, the result will only be a UNC path if the first
// non-empty element is a UNC path.
export function join(elem: [string]...) -> string {
    return join_inner(elem)
}

// ext returns the file name extension used by path.
// The extension is the suffix beginning at the final dot
// in the final element of path; it is empty if there is
// no dot.
export function ext(path: string) -> string {
    return filepathlite::ext(path)
}

// eval_symlinks returns the path name after the evaluation of any symbolic
// links.
// If path is relative the result will be relative to the current directory,
// unless one of the components is an absolute symbolic link.
// EvalSymlinks calls `clean` on the result.
export function eval_symlinks(path: string) -> (string, Error) {
    return eval_symlinks_inner(path)
}

// is_abs reports whether the path is absolute.
export function is_abs(path: string) -> boolean {
    return filepathlite::is_abs(path)
}

// abs returns an absolute representation of path.
// If the path is not absolute it will be joined with the current
// working directory to turn it into an absolute path. The absolute
// path name for a given file is not guaranteed to be unique.
// Abs calls `clean` on the result.
export function abs(path: string) -> (string, Error) {
    return abs_inner(path)
}

function unix_abs(path: string) -> (string, Error) {
    if is_abs(path) {
        return (clean(path), nil)
    }
    let (wd, err) = os::getwd()
    if err != nil {
        return ("", err)
    }
    return (join(wd, path), nil)
}

// rel returns a relative path that is lexically equivalent to targPath when
// joined to basePath with an intervening separator. That is,
// [Join](basePath, Rel(basePath, targPath)) is equivalent to targPath itself.
// The returned path will always be relative to basePath, even if basePath and
// targPath share no elements. Rel calls `clean` on the result.
// An error is returned if targPath can't be made relative to basePath
// or if knowing the current working directory would be necessary to compute it.
export function rel(base_path: string, targ_path: string) -> (string, Error) {
    let base_vol = volume_name(base_path)
    let targ_vol = volume_name(targ_path)
    let mutable base = clean(base_path)
    let mutable targ = clean(targ_path)
    if same_word(targ, base) {
        return (".", nil)
    }
    base = base[base_vol.length()..]
    targ = targ[targ_vol.length()..]
    if base == "." {
        base = ""
    } else if base == "" and filepathlite::volume_name_len(base_vol) > 2 {
        base = SEPARATOR as string
    }
    let base_slashed = base.length() > 0 and base[0] == SEPARATOR
    let targ_slashed = targ.length() > 0 and targ[0] == SEPARATOR
    if base_slashed != targ_slashed or not same_word(base_vol, targ_vol) {
        return ("", errors::new("Rel: can't make " + targ_path + " relative to " + base_path))
    }
    let bl = base.length()
    let tl = targ.length()
    let mutable b0: integer = 0
    let mutable bi: integer = 0
    let mutable t0: integer = 0
    let mutable ti: integer = 0
    loop {
        while bi < bl and base[bi] != SEPARATOR {
            bi += 1
        }
        while ti < tl and targ[ti] != SEPARATOR {
            ti += 1
        }
        if not same_word(targ[t0..<ti], base[b0..<bi]) {
            break
        }
        if bi < bl {
            bi += 1
        }
        if ti < tl {
            ti += 1
        }
        b0 = bi
        t0 = ti
    }
    if base[b0..<bi] == ".." {
        return ("", errors::new("Rel: can't make " + targ_path + " relative to " + base_path))
    }
    if b0 != bl {
        let seps = bytealg::count_string(base[b0..<bl], SEPARATOR)
        let mutable size = 2 + seps * 3
        if tl != t0 {
            size += 1 + tl - t0
        }
        let mutable buf = ([byte])::with_length(size)
        let mutable n = buf.copy_from("..")
        {
            let mutable i = 0
            while i < seps {
                buf[n] = SEPARATOR
                buf[n + 1..].copy_from("..")
                n += 3
                i += 1
            }
        }
        if t0 != tl {
            buf[n] = SEPARATOR
            buf[n + 1..].copy_from(targ[t0..])
        }
        return (clean(buf as string), nil)
    }
    return (targ[t0..], nil)
}

// skip_dir is used as a return value from `WalkFunc` to indicate that
// the directory named in the call is to be skipped. It is not returned
// as an error by any function.
export let skip_dir: Error = fs::skip_dir

// skip_all is used as a return value from `WalkFunc` to indicate that
// all remaining files and directories are to be skipped. It is not returned
// as an error by any function.
export let skip_all: Error = fs::skip_all

// WalkFunc is the type of the function called by `walk` to visit each
// file or directory.
// The path argument contains the argument to Walk as a prefix.
// That is, if Walk is called with root argument "dir" and finds a file
// named "a" in that directory, the walk function will be called with
// argument "dir/a".
// The directory and file are joined with Join, which may clean the
// directory name: if Walk is called with the root argument "x/../dir"
// and finds a file named "a" in that directory, the walk function will
// be called with argument "dir/a", not "x/../dir/a".
// The info argument is the fs.FileInfo for the named path.
// The error result returned by the function controls how Walk continues.
// If the function returns the special value `skip_dir`, Walk skips the
// current directory (path if info.IsDir() is true, otherwise path's
// parent directory). If the function returns the special value `skip_all`,
// Walk skips all remaining files and directories. Otherwise, if the function
// returns a non-nil error, Walk stops entirely and returns that error.
// The err argument reports an error related to path, signaling that Walk
// will not walk into that directory. The function can decide how to
// handle that error; as described earlier, returning the error will
// cause Walk to stop walking the entire tree.
// Walk calls the function with a non-nil err argument in two cases.
// First, if an `os::lstat` on the root directory or any directory or file
// in the tree fails, Walk calls the function with path set to that
// directory or file's path, info set to nil, and err set to the error
// from os.Lstat.
// Second, if a directory's Readdirnames method fails, Walk calls the
// function with path set to the directory's path, info, set to an
// `fs::FileInfo` describing the directory, and err set to the error from
// Readdirnames.
export type WalkFunc = (string, fs::FileInfo, Error) -> Error

let lstat = os::lstat

// walk_dir_inner recursively descends path, calling walkDirFn.
function walk_dir_inner(path: string, d: fs::DirEntry, walk_dir_fn: fs::WalkDirFunc) -> Error {
    {
        let mutable err = walk_dir_fn(path, d, nil)
        if err != nil or not d.is_dir() {
            if err == skip_dir and d.is_dir() {
                err = nil
            }
            return err
        }
    }
    let (dirs, mutable err) = os::read_dir(path)
    if err != nil {
        err = walk_dir_fn(path, d, err)
        if err != nil {
            if err == skip_dir and d.is_dir() {
                err = nil
            }
            return err
        }
    }
    for d1 in dirs {
        let path1 = join(path, d1.name())
        {
            let err = walk_dir_inner(path1, d1, walk_dir_fn)
            if err != nil {
                if err == skip_dir {
                    break
                }
                return err
            }
        }
    }
    return nil
}

// walk_inner recursively descends path, calling walkFn.
function walk_inner(path: string, info: fs::FileInfo, walk_fn: WalkFunc) -> Error {
    if not info.is_dir() {
        return walk_fn(path, info, nil)
    }
    let (names, err) = read_dir_names(path)
    let err1 = walk_fn(path, info, err)
    if err != nil or err1 != nil {
        return err1
    }
    for name in names {
        let filename = join(path, name)
        let (file_info, mutable err) = lstat(filename)
        if err != nil {
            {
                let err = walk_fn(filename, file_info, err)
                if err != nil and err != skip_dir {
                    return err
                }
            }
        } else {
            err = walk_inner(filename, file_info, walk_fn)
            if err != nil {
                if not file_info.is_dir() or err != skip_dir {
                    return err
                }
            }
        }
    }
    return nil
}

// walk_dir walks the file tree rooted at root, calling fn for each file or
// directory in the tree, including root.
// All errors that arise visiting files and directories are filtered by fn:
// see the `fs::WalkDirFunc` documentation for details.
// The files are walked in lexical order, which makes the output deterministic
// but requires WalkDir to read an entire directory into memory before proceeding
// to walk that directory.
// WalkDir does not follow symbolic links.
// WalkDir calls fn with paths that use the separator character appropriate
// for the operating system. This is unlike [io/fs.WalkDir], which always
// uses slash separated paths.
export function walk_dir(root: string, fn: fs::WalkDirFunc) -> Error {
    let (info, mutable err) = os::lstat(root)
    if err != nil {
        err = fn(root, nil, err)
    } else {
        err = walk_dir_inner(root, fs::file_info_to_dir_entry(info), fn)
    }
    if err == skip_dir or err == skip_all {
        return nil
    }
    return err
}

// walk walks the file tree rooted at root, calling fn for each file or
// directory in the tree, including root.
// All errors that arise visiting files and directories are filtered by fn:
// see the `WalkFunc` documentation for details.
// The files are walked in lexical order, which makes the output deterministic
// but requires Walk to read an entire directory into memory before proceeding
// to walk that directory.
// Walk does not follow symbolic links.
// Walk is less efficient than `walk_dir`, introduced in Go 1.16,
// which avoids calling os.Lstat on every visited file or directory.
export function walk(root: string, fn: WalkFunc) -> Error {
    let (info, mutable err) = os::lstat(root)
    if err != nil {
        err = fn(root, nil, err)
    } else {
        err = walk_inner(root, info, fn)
    }
    if err == skip_dir or err == skip_all {
        return nil
    }
    return err
}

// read_dir_names reads the directory named by dirname and returns
// a sorted list of directory entry names.
function read_dir_names(dirname: string) -> ([string], Error) {
    let (mutable f, mutable err) = os::open(dirname)
    if err != nil {
        return (nil, err)
    }
    let mutable names: [string] = nil
    (names, err) = f.readdirnames(-1)
    f.close()
    if err != nil {
        return (nil, err)
    }
    slices::sort(names)
    return (names, nil)
}

// base returns the last element of path.
// Trailing path separators are removed before extracting the last element.
// If the path is empty, Base returns ".".
// If the path consists entirely of separators, Base returns a single separator.
export function base(path: string) -> string {
    return filepathlite::base(path)
}

// dir returns all but the last element of path, typically the path's directory.
// After dropping the final element, Dir calls `clean` on the path and trailing
// slashes are removed.
// If the path is empty, Dir returns ".".
// If the path consists entirely of separators, Dir returns a single separator.
// The returned path does not end in a separator unless it is the root directory.
// On Windows, given a volume-only name such as "C:", Dir returns "C:.",
// the current directory on drive C. To obtain the drive's root "C:\",
// use `volume_name` combined with a separator.
export function dir(path: string) -> string {
    return filepathlite::dir(path)
}

// volume_name returns leading volume name.
// Given "C:\foo\bar" it returns "C:" on Windows.
// Given "\\host\share\foo" it returns "\\host\share".
// On other platforms it returns "".
export function volume_name(path: string) -> string {
    return filepathlite::volume_name(path)
}
