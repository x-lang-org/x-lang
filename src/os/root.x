// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/root.go
module os

import errors
import internal.bytealg
import internal.stringslite
import internal.testlog
import io.fs
import runtime
import slices
import time
import unsafe as _

//go:linkname open_in_root os.OpenInRoot
// open_in_root opens the file name in the directory dir.
// It is equivalent to OpenRoot(dir) followed by opening the file in the root.
// OpenInRoot returns an error if any component of the name
// references a location outside of dir.
// See `Root` for details and limitations.
export function open_in_root(dir: string, name: string) -> (&File, Error) {
    let (mutable r, err) = open_root(dir)
    if err != nil {
        return (nil, err)
    }
    defer r.close()
    return r.open(name)
}

// Root may be used to only access files within a single directory tree.
// Methods on Root can only access files and directories beneath a root directory.
// If any component of a file name passed to a method of Root references a location
// outside the root, the method returns an error.
// File names may reference the directory itself (.).
// Methods on Root will follow symbolic links, but symbolic links may not
// reference a location outside the root.
// Symbolic links must not be absolute.
// Methods on Root do not prohibit traversal of filesystem boundaries,
// Linux bind mounts, /proc special files, or access to Unix device files.
// Methods on Root are safe to be used from multiple tasks simultaneously.
// On most platforms, creating a Root opens a file descriptor or handle referencing
// the directory. If the directory is moved, methods on Root reference the original
// directory in its new location.
// Root's behavior differs on some platforms:
// - When GOOS=windows, file names may not reference Windows reserved device names
// such as NUL and COM1.
// - On Unix, `Root.chmod`, `Root.chown`, and `Root.chtimes` are vulnerable to a race condition.
// If the target of the operation is changed from a regular file to a symlink
// while the operation is in progress, the operation may be performed on the link
// rather than the link target.
// - When GOOS=js, Root is vulnerable to TOCTOU (time-of-check-time-of-use)
// attacks in symlink validation, and cannot ensure that operations will not
// escape the root.
// - When GOOS=plan9 or GOOS=js, Root does not track directories across renames.
// On these platforms, a Root references a directory name, not a file descriptor.
// - WASI preview 1 (GOOS=wasip1) does not support `Root.chmod`.
export struct Root {
    root: &Root_inner,
}

// Maximum number of symbolic links we will follow when resolving a file in a root.
// 8 is __POSIX_SYMLOOP_MAX (the minimum allowed value for SYMLOOP_MAX),
// and a common limit.
const ROOT_MAX_SYMLINKS = 8

//go:linkname open_root os.OpenRoot
// open_root opens the named directory.
// It follows symbolic links in the directory name.
// If there is an error, it will be of type `&PathError`.
export function open_root(name: string) -> (&Root, Error) {
    testlog::open(name)
    return open_root_nolog(name)
}

// Root.name returns the name of the directory presented to OpenRoot.
// It is safe to call Name after [Close].
export function (mutable r: &Root).name() -> string {
    return r.root.name()
}

// Root.close closes the Root.
// After Close is called, methods on Root return errors.
export function (mutable r: &Root).close() -> Error {
    return r.root.close()
}

// Root.open opens the named file in the root for reading.
// See `open` for more details.
export function (mutable r: &Root).open(name: string) -> (&File, Error) {
    return r.open_file(name, O_RDONLY, 0)
}

// Root.create creates or truncates the named file in the root.
// See `create` for more details.
export function (mutable r: &Root).create(name: string) -> (&File, Error) {
    return r.open_file(name, O_RDWR | O_CREATE | O_TRUNC, 0o666)
}

// Root.open_file opens the named file in the root.
// See `open_file` for more details.
// If perm contains bits other than the nine least-significant bits (0o777),
// OpenFile returns an error.
export function (mutable r: &Root).open_file(name: string, flag: integer, perm: FileMode) -> (&File, Error) {
    if perm & 0o777 != perm {
        return (nil, &PathError { op: "openat", path: name, err: errors::new("unsupported file mode") })
    }
    r.log_open(name)
    let (mutable rf, err) = root_open_file_nolog(r, name, flag, perm)
    if err != nil {
        return (nil, err)
    }
    rf.file.append_mode = flag & O_APPEND != 0
    return (rf, nil)
}

// Root.open_root opens the named directory in the root.
// If there is an error, it will be of type `&PathError`.
export function (mutable r: &Root).open_root(name: string) -> (&Root, Error) {
    r.log_open(name)
    return open_root_in_root(r, name)
}

// Root.chmod changes the mode of the named file in the root to mode.
// See `chmod` for more details.
export function (r: &Root).chmod(name: string, mode: FileMode) -> Error {
    return root_chmod(r, name, mode)
}

// Root.mkdir creates a new directory in the root
// with the specified name and permission bits (before umask).
// See `mkdir` for more details.
// If perm contains bits other than the nine least-significant bits (0o777),
// Mkdir returns an error.
export function (r: &Root).mkdir(name: string, perm: FileMode) -> Error {
    if perm & 0o777 != perm {
        return &PathError { op: "mkdirat", path: name, err: errors::new("unsupported file mode") }
    }
    return root_mkdir(r, name, perm)
}

// Root.mkdir_all creates a new directory in the root, along with any necessary parents.
// See `mkdir_all` for more details.
// If perm contains bits other than the nine least-significant bits (0o777),
// MkdirAll returns an error.
export function (r: &Root).mkdir_all(name: string, perm: FileMode) -> Error {
    if perm & 0o777 != perm {
        return &PathError { op: "mkdirat", path: name, err: errors::new("unsupported file mode") }
    }
    return root_mkdir_all(r, name, perm)
}

// Root.chown changes the numeric uid and gid of the named file in the root.
// See `chown` for more details.
export function (r: &Root).chown(name: string, uid: integer, gid: integer) -> Error {
    return root_chown(r, name, uid, gid)
}

// Root.lchown changes the numeric uid and gid of the named file in the root.
// See `lchown` for more details.
export function (r: &Root).lchown(name: string, uid: integer, gid: integer) -> Error {
    return root_lchown(r, name, uid, gid)
}

// Root.chtimes changes the access and modification times of the named file in the root.
// See `chtimes` for more details.
export function (r: &Root).chtimes(name: string, atime: time::Time, mtime: time::Time) -> Error {
    return root_chtimes(r, name, atime, mtime)
}

// Root.remove removes the named file or (empty) directory in the root.
// See `remove` for more details.
export function (r: &Root).remove(name: string) -> Error {
    return root_remove(r, name)
}

// Root.remove_all removes the named file or directory and any children that it contains.
// See `remove_all` for more details.
export function (r: &Root).remove_all(name: string) -> Error {
    return root_remove_all(r, name)
}

// Root.stat returns a `FileInfo` describing the named file in the root.
// See `stat` for more details.
export function (mutable r: &Root).stat(name: string) -> (FileInfo, Error) {
    r.log_stat(name)
    return root_stat(r, name, false)
}

// Root.lstat returns a `FileInfo` describing the named file in the root.
// If the file is a symbolic link, the returned FileInfo
// describes the symbolic link.
// See `lstat` for more details.
export function (mutable r: &Root).lstat(name: string) -> (FileInfo, Error) {
    r.log_stat(name)
    return root_stat(r, name, true)
}

// Root.readlink returns the destination of the named symbolic link in the root.
// See `readlink` for more details.
export function (r: &Root).readlink(name: string) -> (string, Error) {
    return root_readlink(r, name)
}

// Root.rename renames (moves) oldname to newname.
// Both paths are relative to the root.
// See `rename` for more details.
export function (r: &Root).rename(oldname: string, newname: string) -> Error {
    return root_rename(r, oldname, newname)
}

// Root.link creates newname as a hard link to the oldname file.
// Both paths are relative to the root.
// See `link` for more details.
// If oldname is a symbolic link, Link creates new link to oldname and not its target.
// This behavior may differ from that of `link` on some platforms.
// When GOOS=js, Link returns an error if oldname is a symbolic link.
export function (r: &Root).link(oldname: string, newname: string) -> Error {
    return root_link(r, oldname, newname)
}

// Root.symlink creates newname as a symbolic link to oldname.
// See `symlink` for more details.
// Symlink does not validate oldname,
// which may reference a location outside the root.
// On Windows, a directory link is created if oldname references
// a directory within the root. Otherwise a file link is created.
export function (r: &Root).symlink(oldname: string, newname: string) -> Error {
    return root_symlink(r, oldname, newname)
}

// Root.read_file reads the named file in the root and returns its contents.
// See `read_file` for more details.
export function (mutable r: &Root).read_file(name: string) -> ([byte], Error) {
    let (mutable f, err) = r.open(name)
    if err != nil {
        return (nil, err)
    }
    defer f.close()
    return read_file_contents(stat_or_zero(f), f.read)
}

// Root.write_file writes data to the named file in the root, creating it if necessary.
// See `write_file` for more details.
export function (mutable r: &Root).write_file(name: string, data: [byte], perm: FileMode) -> Error {
    let (mutable f, mutable err) = r.open_file(name, O_WRONLY | O_CREATE | O_TRUNC, perm)
    if err != nil {
        return err
    }
    (_, err) = f.write(data)
    {
        let err1 = f.close()
        if err == nil {
            err = err1
        }
    }
    return err
}

function (mutable r: &Root).log_open(name: string) {
    {
        let log = testlog::logger()
        if log != nil {
            log.open(join_path(r.name(), name))
        }
    }
}

function (mutable r: &Root).log_stat(name: string) {
    {
        let log = testlog::logger()
        if log != nil {
            log.stat(join_path(r.name(), name))
        }
    }
}

//go:linkname split_path_in_root os.splitPathInRoot
// split_path_in_root splits a path into components
// and joins it with the given prefix and suffix.
// The path is relative to a Root, and must not be
// absolute, volume-relative, or "".
// "." components are removed, except in the last component.
// endsInSlash reports whether the path ends in one or more slashes.
function split_path_in_root(mutable s: string, mutable prefix: [string], mutable suffix: [string]) -> ([string], boolean, Error) {
    let mutable ends_in_slash: boolean = false
    let mutable err: Error = nil
    if s.length() == 0 {
        return (nil, false, errors::new("empty path"))
    }
    if is_path_separator(s[0]) {
        return (nil, false, err_path_escapes)
    }
    if runtime::GOOS == "windows" {
        (s, err) = root_clean_path(s, prefix, suffix)
        if err != nil {
            return (nil, false, err)
        }
        prefix = nil
        suffix = nil
    }
    let mutable parts = slices::clone(prefix)
    let mutable i = 0
    let mutable j = 1
    loop {
        if j < s.length() and not is_path_separator(s[j]) {
            j += 1
            continue
        }
        parts = parts.appending(s[i..<j])
        let part_end = j
        while j < s.length() and is_path_separator(s[j]) {
            j += 1
        }
        if j == s.length() {
            if s[part_end..].length() > 0 {
                ends_in_slash = true
            }
            break
        }
        if parts[parts.length() - 1] == "." {
            parts = parts[..<parts.length() - 1]
        }
        i = j
    }
    if suffix.length() > 0 and parts.length() > 0 and parts[parts.length() - 1] == "." {
        parts = parts[..<parts.length() - 1]
    }
    parts = parts.extend(suffix)
    return (parts, ends_in_slash, nil)
}

// Root.fs returns a file system (an fs.FS) for the tree of files in the root.
// The result implements [io/fs.StatFS], [io/fs.ReadFileFS],
// [io/fs.ReadDirFS], and [io/fs.ReadLinkFS].
export function (r: &Root).fs() -> fs::FS {
    return r as &RootFS
}

type RootFS = Root

export function (rfs: &RootFS).open(name: string) -> (fs::File, Error) {
    let mutable r = rfs as &Root
    if not is_valid_root_fs_path(name) {
        return (nil, &PathError { op: "open", path: name, err: err_invalid })
    }
    let (f, err) = r.open(name)
    if err != nil {
        return (nil, err)
    }
    return (f, nil)
}

export function (rfs: &RootFS).read_dir(name: string) -> ([DirEntry], Error) {
    let mutable r = rfs as &Root
    if not is_valid_root_fs_path(name) {
        return (nil, &PathError { op: "readdir", path: name, err: err_invalid })
    }
    let (mutable f, mutable err) = r.open(name)
    if err != nil {
        return (nil, err)
    }
    defer f.close()
    let mutable dirs: [DirEntry] = nil
    (dirs, err) = f.read_dir(-1)
    slices::sort_func(dirs, function(a: DirEntry, b: DirEntry) -> integer {
        return bytealg::compare_string(a.name(), b.name())
    })
    return (dirs, err)
}

export function (rfs: &RootFS).read_file(name: string) -> ([byte], Error) {
    let mutable r = rfs as &Root
    if not is_valid_root_fs_path(name) {
        return (nil, &PathError { op: "readfile", path: name, err: err_invalid })
    }
    let (mutable f, err) = r.open(name)
    if err != nil {
        return (nil, err)
    }
    defer f.close()
    return read_file_contents(stat_or_zero(f), f.read)
}

export function (rfs: &RootFS).read_link(name: string) -> (string, Error) {
    let mutable r = rfs as &Root
    if not is_valid_root_fs_path(name) {
        return ("", &PathError { op: "readlink", path: name, err: err_invalid })
    }
    return r.readlink(name)
}

export function (rfs: &RootFS).stat(name: string) -> (FileInfo, Error) {
    let mutable r = rfs as &Root
    if not is_valid_root_fs_path(name) {
        return (nil, &PathError { op: "stat", path: name, err: err_invalid })
    }
    return r.stat(name)
}

export function (rfs: &RootFS).lstat(name: string) -> (FileInfo, Error) {
    let mutable r = rfs as &Root
    if not is_valid_root_fs_path(name) {
        return (nil, &PathError { op: "lstat", path: name, err: err_invalid })
    }
    return r.lstat(name)
}

//go:linkname is_valid_root_fs_path os.isValidRootFSPath
// is_valid_root_fs_path reports whether name is a valid filename to pass a Root.FS method.
function is_valid_root_fs_path(name: string) -> boolean {
    if not fs::valid_path(name) {
        return false
    }
    if runtime::GOOS == "windows" {
        if stringslite::index_byte(name, '\\') >= 0 {
            return false
        }
    }
    return true
}
