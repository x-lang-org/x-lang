// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/os/dir.x
module os

import internal.bytealg
import internal.filepathlite
import io
import io.fs
import slices
import unsafe as _

type ReaddirMode = integer

const READDIR_NAME: ReaddirMode = 0

const READDIR_DIR_ENTRY: ReaddirMode = 1

const READDIR_FILE_INFO: ReaddirMode = 2

// File.readdir reads the contents of the directory associated with file and
// returns a slice of up to n `FileInfo` values, as would be returned
// by `lstat`, in directory order. Subsequent calls on the same file will yield
// further FileInfos.
// If n > 0, Readdir returns at most n FileInfo structures. In this case, if
// Readdir returns an empty slice, it will return a non-nil error
// explaining why. At the end of a directory, the error is `io::eof`.
// If n <= 0, Readdir returns all the FileInfo from the directory in
// a single slice. In this case, if Readdir succeeds (reads all
// the way to the end of the directory), it returns the slice and a
// nil error. If it encounters an error before the end of the
// directory, Readdir returns the FileInfo read until that point
// and a non-nil error.
// Most clients are better served by the more efficient ReadDir method.
export function (mutable f: &File).readdir(n: integer) -> ([FileInfo], Error) {
    if f == nil {
        return (nil, err_invalid)
    }
    let (_, _, mutable infos, err) = f.readdir_inner(n, READDIR_FILE_INFO)
    if infos == nil {
        infos = ([FileInfo])::with_length(0)
    }
    return (infos, err)
}

// File.readdirnames reads the contents of the directory associated with file
// and returns a slice of up to n names of files in the directory,
// in directory order. Subsequent calls on the same file will yield
// further names.
// If n > 0, Readdirnames returns at most n names. In this case, if
// Readdirnames returns an empty slice, it will return a non-nil error
// explaining why. At the end of a directory, the error is `io::eof`.
// If n <= 0, Readdirnames returns all the names from the directory in
// a single slice. In this case, if Readdirnames succeeds (reads all
// the way to the end of the directory), it returns the slice and a
// nil error. If it encounters an error before the end of the
// directory, Readdirnames returns the names read until that point and
// a non-nil error.
export function (mutable f: &File).readdirnames(n: integer) -> ([string], Error) {
    let mutable names: [string] = nil
    let mutable err: Error = nil
    if f == nil {
        return (nil, err_invalid)
    }
    (names, _, _, err) = f.readdir_inner(n, READDIR_NAME)
    if names == nil {
        names = ([string])::with_length(0)
    }
    return (names, err)
}

// A DirEntry is an entry read from a directory
// (using the `read_dir` function or a `File.read_dir` method).
export alias DirEntry = fs::DirEntry

// File.read_dir reads the contents of the directory associated with the file f
// and returns a slice of `DirEntry` values in directory order.
// Subsequent calls on the same file will yield later DirEntry records in the directory.
// If n > 0, ReadDir returns at most n DirEntry records.
// In this case, if ReadDir returns an empty slice, it will return an error explaining why.
// At the end of a directory, the error is `io::eof`.
// If n <= 0, ReadDir returns all the DirEntry records remaining in the directory.
// When it succeeds, it returns a nil error (not io.EOF).
export function (mutable f: &File).read_dir(n: integer) -> ([DirEntry], Error) {
    if f == nil {
        return (nil, err_invalid)
    }
    let (_, mutable dirents, _, err) = f.readdir_inner(n, READDIR_DIR_ENTRY)
    if dirents == nil {
        dirents = ([DirEntry])::with_length(0)
    }
    return (dirents, err)
}

//x:linkname read_dir os.ReadDir
// read_dir reads the named directory,
// returning all its directory entries sorted by filename.
// If an error occurs reading the directory,
// ReadDir returns the entries it was able to read before the error,
// along with the error.
export function read_dir(name: string) -> ([DirEntry], Error) {
    let (mutable f, mutable err) = open_dir(name)
    if err != nil {
        return (nil, err)
    }
    defer f.close()
    let (dirs, _re_0_1) = f.read_dir(-1)
    err = _re_0_1
    slices::sort_func(dirs, function(a: DirEntry, b: DirEntry) -> integer {
        return bytealg::compare_string(a.name(), b.name())
    })
    return (dirs, err)
}

//x:linkname copy_fs os.CopyFS
// copy_fs copies the file system fsys into the directory dir,
// creating dir if necessary.
// Files are created with mode 0o666 plus any execute permissions
// from the source, and directories are created with mode 0o777
// (before umask).
// CopyFS will not overwrite existing files. If a file name in fsys
// already exists in the destination, CopyFS will return an error
// such that errors.Is(err, fs.ErrExist) will be true.
// Symbolic links in dir are followed.
// New files added to fsys (including if dir is a subdirectory of fsys)
// while CopyFS is running are not guaranteed to be copied.
// Copying stops at and returns the first error encountered.
export function copy_fs(dir: string, fsys: fs::FS) -> Error {
    return fs::walk_dir(fsys, ".", function(path: string, d: fs::DirEntry, mutable err: Error) -> Error {
        if err != nil {
            return err
        }
        let (fpath, _re_1_1) = filepathlite::localize(path)
        err = _re_1_1
        if err != nil {
            return err
        }
        let new_path = join_path(dir, fpath)
        when d.type() is {
            MODE_DIR => {
                return mkdir_all(new_path, 0o777)
            }
            MODE_SYMLINK => {
                let (target, err) = fs::read_link(fsys, path)
                if err != nil {
                    return err
                }
                return symlink(target, new_path)
            }
            0 => {
                let (r, mutable err) = fsys.open(path)
                if err != nil {
                    return err
                }
                defer r.close()
                let (info, _re_2_1) = r.stat()
                err = _re_2_1
                if err != nil {
                    return err
                }
                let (mutable w, _re_3_1) = open_file(new_path, O_CREATE | O_EXCL | O_WRONLY, 0o666 | (info.mode() & 0o777))
                err = _re_3_1
                if err != nil {
                    return err
                }
                {
                    let (_, err) = io::copy(w, r)
                    if err != nil {
                        w.close()
                        return &PathError { op: "Copy", path: new_path, err: err }
                    }
                }
                return w.close()
            }
            _ => {
                return &PathError { op: "CopyFS", path: path, err: err_invalid }
            }
        }
    })
}
