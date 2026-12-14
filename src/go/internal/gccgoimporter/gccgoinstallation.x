// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/internal/gccgoimporter/gccgoinstallation.go
module gccgoimporter

import bufio
import go.types
import os
import os.exec
import path.filepath
import strings
import io

// Information about a specific installation of gccgo.
export struct GccgoInstallation {
    export gcc_version: string,
    export target_triple: string,
    export lib_paths: [string],
}

// Ask the driver at the given path for information for this GccgoInstallation.
// The given arguments are passed directly to the call of the driver.
export function (mutable inst: &GccgoInstallation).init_from_driver(gccgo_path: string, args: [string]...) -> Error {
    let mutable err: Error = nil
    let mutable argv = ["-###", "-S", "-x", "go", "-"].extend(args)
    let mutable cmd = exec::command(gccgo_path, argv...)
    let mutable stderr: io::ReadCloser = nil
    (stderr, err) = cmd.stderr_pipe()
    if err != nil {
        return err
    }
    err = cmd.start()
    if err != nil {
        return err
    }
    let mutable scanner = bufio::new_scanner(stderr)
    while scanner.scan() {
        let line = scanner.text()
        when {
            strings::has_prefix(line, "Target: ") => {
                inst.target_triple = line[8..]
            }
            line[0] == ' ' => {
                let args = strings::fields(line)
                for arg in args[1..] {
                    if strings::has_prefix(arg, "-L") {
                        inst.lib_paths = inst.lib_paths.appending(arg[2..])
                    }
                }
            }
        }
    }
    argv = ["-dumpversion"].extend(args)
    let mutable stdout: [byte] = nil
    (stdout, err) = exec::command(gccgo_path, argv...).output()
    if err != nil {
        return err
    }
    inst.gcc_version = strings::trim_space(stdout as string)
    return err
}

// Return the list of export search paths for this GccgoInstallation.
export function (inst: &GccgoInstallation).search_paths() -> [string] {
    let mutable paths: [string] = nil
    for lpath in inst.lib_paths {
        let mutable spath = filepath::join(lpath, "go", inst.gcc_version)
        let (mutable fi, mutable err) = os::stat(spath)
        if err != nil or not fi.is_dir() {
            continue
        }
        paths = paths.appending(spath)
        spath = filepath::join(spath, inst.target_triple)
        (fi, err) = os::stat(spath)
        if err != nil or not fi.is_dir() {
            continue
        }
        paths = paths.appending(spath)
    }
    paths = paths.extend(inst.lib_paths)
    return paths
}

// Return an importer that searches incpaths followed by the gcc installation's
// built-in search paths and the current directory.
export function (mutable inst: &GccgoInstallation).get_importer(incpaths: [string], initmap: {&types::Package: InitData}) -> Importer {
    return get_importer(incpaths.extend(inst.search_paths()).appending("."), initmap)
}
