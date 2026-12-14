// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore
// detect attempts to autodetect the correct
// values of the environment variables
// used by go_ios_exec.
// detect shells out to ideviceinfo, a third party program that can
// be obtained by following the instructions at
// https://github.com/libimobiledevice/libimobiledevice.

// Translated from go1.27.5 misc/ios/detect.go
module main

import bytes
import crypto.x509
import fmt
import os
import os.exec
import strings

function main() {
    let udids = get_lines(exec::command("idevice_id", "-l"))
    if udids.length() == 0 {
        fail("no udid found; is a device connected?")
    }
    let mps = detect_mobile_provision_files(udids)
    if mps.length() == 0 {
        fail("did not find mobile provision matching device udids %q", udids)
    }
    fmt::println("# Available provisioning profiles below.")
    fmt::println("# NOTE: Any existing app on the device with the app id specified by GOIOS_APP_ID")
    fmt::println("# will be overwritten when running Go programs.")
    for mp in mps {
        fmt::println()
        let (mutable f, mutable err) = os::create_temp("", "go_ios_detect_")
        check(err)
        let fname = f.name()
        defer os::remove(fname)
        let out = output(parse_mobile_provision(mp))
        (_, err) = f.write(out)
        check(err)
        check(f.close())
        let mutable cert: [byte] = nil
        (cert, err) = plist_extract(fname, "DeveloperCertificates:0")
        check(err)
        let mutable pcert: &x509::Certificate = nil
        (pcert, err) = x509::parse_certificate(cert)
        check(err)
        fmt::printf("export GOIOS_DEV_ID=\"%s\"\n", pcert.subject.common_name)
        let mutable app_id: [byte] = nil
        (app_id, err) = plist_extract(fname, "Entitlements:application-identifier")
        check(err)
        fmt::printf("export GOIOS_APP_ID=%s\n", app_id)
        let mutable team_id: [byte] = nil
        (team_id, err) = plist_extract(fname, "Entitlements:com.apple.developer.team-identifier")
        check(err)
        fmt::printf("export GOIOS_TEAM_ID=%s\n", team_id)
    }
}

function detect_mobile_provision_files(udids: [[byte]]) -> [string] {
    let cmd = exec::command("mdfind", "-name", ".mobileprovision")
    let lines = get_lines(cmd)
    let mutable files: [string] = nil
    for line in lines {
        if line.length() == 0 {
            continue
        }
        let xml_lines = get_lines(parse_mobile_provision(line as string))
        let mutable matches = 0
        for udid in udids {
            for xml_line in xml_lines {
                if bytes::contains(xml_line, udid) {
                    matches += 1
                }
            }
        }
        if matches == udids.length() {
            files = files.appending(line as string)
        }
    }
    return files
}

function parse_mobile_provision(fname: string) -> &exec::Cmd {
    return exec::command("security", "cms", "-D", "-i", fname as string)
}

function plist_extract(fname: string, path: string) -> ([byte], Error) {
    let (out, err) = exec::command("/usr/libexec/PlistBuddy", "-c", "Print " + path, fname).combined_output()
    if err != nil {
        return (nil, err)
    }
    return (bytes::trim_space(out), nil)
}

function get_lines(cmd: &exec::Cmd) -> [[byte]] {
    let out = output(cmd)
    let mutable lines = bytes::split(out, "\n" as [byte])
    if lines[lines.length() - 1].length() == 0 {
        lines = lines[..<lines.length() - 1]
    }
    return lines
}

function output(mutable cmd: &exec::Cmd) -> [byte] {
    let (out, err) = cmd.output()
    if err != nil {
        fmt::println(strings::join(cmd.args, "\n"))
        fmt::fprintln(os::stderr, err)
        os::exit(1)
    }
    return out
}

function check(err: Error) {
    if err != nil {
        fail(err.error())
    }
}

function fail(msg: string, v: [any]...) {
    fmt::fprintf(os::stderr, msg, v...)
    fmt::fprintln(os::stderr)
    os::exit(1)
}
