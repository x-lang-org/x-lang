// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/go/internal/modfetch/codehost/svn.x
module codehost

import archive.zip
import context
import encoding.xml
import fmt
import io
import os
import path
import path.filepath
import strconv
import time
import cmd.go.internal.base

function svn_parse_stat(rev: string, out: string) -> (&RevInfo, Error) {
    let mutable log: struct { export logentry: struct { export revision: int64 `xml:"revision,attr"`, export date: string `xml:"date"` } `xml:"logentry"` } = struct { export logentry: struct { export revision: int64 "xml:\"revision,attr\"", export date: string "xml:\"date\"" } "xml:\"logentry\"" } {}
    {
        let err = xml::unmarshal(out as [byte], &log)
        if err != nil {
            return (nil, vcs_errorf("unexpected response from svn log --xml: %v\n%s", err, out))
        }
    }
    let (t, err) = time::parse(time::RFC3339, log.logentry.date)
    if err != nil {
        return (nil, vcs_errorf("unexpected response from svn log --xml: %v\n%s", err, out))
    }
    let info = &RevInfo {
        name: strconv::format_int(log.logentry.revision, 10),
        short: fmt::sprintf("%012d", log.logentry.revision),
        time: t.utc(),
        version: rev,
    }
    return (info, nil)
}

function svn_read_zip(ctx: context::Context, dst: io::Writer, work_dir: string, rev: string, subdir: string, remote: string) -> Error {
    let mutable err: Error = nil
    let mutable remote_path = remote
    if subdir != "" {
        remote_path += "/" + subdir
    }
    let (mutable release, _re_0_1) = base::acquire_net()
    err = _re_0_1
    if err != nil {
        return err
    }
    let (out, _re_1_1) = run(ctx, work_dir, ([string]) { "svn", "list", "--non-interactive", "--xml", "--incremental", "--recursive", "--revision", rev, "--", remote_path })
    err = _re_1_1
    release()
    if err != nil {
        return err
    }
    struct ListEntry {
        export kind: string `xml:"kind,attr"`,
        export name: string `xml:"name"`,
        export size: int64 `xml:"size"`,
    }
    let mutable list: struct { export entries: [ListEntry] `xml:"entry"` } = struct { export entries: [ListEntry] "xml:\"entry\"" } {}
    {
        let err = xml::unmarshal(out, &list)
        if err != nil {
            return vcs_errorf("unexpected response from svn list --xml: %v\n%s", err, out)
        }
    }
    let export_dir = filepath::join(work_dir, "export")
    {
        let err = os::remove_all(export_dir)
        if err != nil {
            return err
        }
    }
    defer os::remove_all(export_dir)
    (release, err) = base::acquire_net()
    if err != nil {
        return err
    }
    (_, err) = run(ctx, work_dir, ([string]) { "svn", "export", "--non-interactive", "--quiet", "--native-eol", "LF", "--ignore-externals", "--ignore-keywords", "--revision", rev, "--", remote_path, export_dir })
    release()
    if err != nil {
        return err
    }
    let base_path = path::join(path::base(remote), subdir)
    let mutable zw = zip::new_writer(dst)
    for e in list.entries {
        if e.kind != "file" {
            continue
        }
        let (zf, mutable err) = zw.create(path::join(base_path, e.name))
        if err != nil {
            return err
        }
        let (mutable f, _re_2_1) = os::open(filepath::join(export_dir, e.name))
        err = _re_2_1
        if err != nil {
            if os::is_not_exist(err) {
                return vcs_errorf("file reported by 'svn list', but not written by 'svn export': %s", e.name)
            }
            return fmt::errorf("error opening file created by 'svn export': %v", err)
        }
        let (n, _re_3_1) = io::copy(zf, f)
        err = _re_3_1
        f.close()
        if err != nil {
            return err
        }
        if n != e.size {
            return vcs_errorf("file size differs between 'svn list' and 'svn export': file %s listed as %v bytes, but exported as %v bytes", e.name, e.size, n)
        }
    }
    return zw.close()
}
