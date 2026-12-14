// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/sysinfo/cpuinfo_linux.go
module sysinfo

import bufio
import bytes
import io
import os
import strings

function read_linux_proc_cpu_info(buf: [byte]) -> Error {
    let (mutable f, mutable err) = os::open("/proc/cpuinfo")
    if err != nil {
        return err
    }
    defer f.close()
    (_, err) = io::read_full(f, buf)
    if err != nil and err != io::err_unexpected_eof {
        return err
    }
    return nil
}

function os_cpu_info_name() -> string {
    let mutable model_name = ""
    let mutable cpu_m_hz = ""
    let buf = ([byte])::with_length(512)
    let err = read_linux_proc_cpu_info(buf)
    if err != nil {
        return ""
    }
    let mutable scanner = bufio::new_scanner(bytes::new_reader(buf))
    while scanner.scan() {
        let (key, value, found) = strings::cut(scanner.text(), ": ")
        if not found {
            continue
        }
        when strings::trim_space(key) is {
            "Model Name" | "model name" => {
                model_name = value
            }
            "CPU MHz" | "cpu MHz" => {
                cpu_m_hz = value
            }
        }
    }
    if model_name == "" {
        return ""
    }
    if cpu_m_hz == "" {
        return model_name
    }
    let f = ([string; 2]) { "GHz", "MHz" }
    for v in f {
        if strings::contains(model_name, v) {
            return model_name
        }
    }
    return model_name + " @ " + cpu_m_hz + "MHz"
}
