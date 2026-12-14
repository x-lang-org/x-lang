// Copyright 2014 Google Inc. All Rights Reserved.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/internal/driver/fetch.go
module driver

import bytes
import fmt
import io
import net.http
import net.url
import os
import os.exec
import path.filepath
import runtime
import strconv
import strings
import sync
import time
import "github.com/google/pprof/internal/measurement"
import "github.com/google/pprof/internal/plugin"
import "github.com/google/pprof/profile"

// fetch_profiles fetches and symbolizes the profiles specified by s.
// It will merge all the profiles it is able to retrieve, even if
// there are some failures. It will return an error if it is unable to
// fetch any profiles.
function fetch_profiles(s: &Source, o: &plugin::Options) -> (&profile::Profile, Error) {
    let mutable sources = ([ProfileSource])::with_capacity(s.sources.length())
    for src in s.sources {
        sources = sources.appending(ProfileSource { addr: src, source: s })
    }
    let mutable bases = ([ProfileSource])::with_capacity(s.base.length())
    for src in s.base {
        bases = bases.appending(ProfileSource { addr: src, source: s })
    }
    let (mutable p, mutable pbase, mutable m, mbase, save, mutable err) = grab_sources_and_bases(sources, bases, o.fetch, o.obj, o.ui, o.http_transport)
    if err != nil {
        return (nil, err)
    }
    if pbase != nil {
        if s.diff_base {
            pbase.set_label("pprof::base", ["true"])
        }
        if s.normalize {
            let err = p.normalize(pbase)
            if err != nil {
                return (nil, err)
            }
        }
        pbase.scale(-1)
        (p, m, err) = combine_profiles([p, pbase], [m, mbase])
        if err != nil {
            return (nil, err)
        }
    }
    if s.all_frames {
        p.drop_frames = ""
        p.keep_frames = ""
    }
    {
        let err = o.sym.symbolize(s.symbolize, m, p)
        if err != nil {
            return (nil, err)
        }
    }
    p.remove_uninteresting()
    unsource_mappings(p)
    if s.comment != "" {
        p.comments = p.comments.appending(s.comment)
    }
    if save {
        let (dir, mutable err) = set_tmp_dir(o.ui)
        if err != nil {
            return (nil, err)
        }
        let mutable prefix = "pprof."
        if p.mapping.length() > 0 and p.mapping[0].file != "" {
            prefix += filepath::base(p.mapping[0].file) + "."
        }
        for s in p.sample_type {
            prefix += s.type + "."
        }
        let mutable temp_file: &os::File = nil
        (temp_file, err) = new_temp_file(dir, prefix, ".pb.gz")
        if err == nil {
            {
                err = p.write(temp_file)
                if err == nil {
                    o.ui.print_err("Saved profile in ", temp_file.name())
                }
            }
        }
        if err != nil {
            o.ui.print_err("Could not save profile: ", err)
        }
    }
    {
        let err = p.check_valid()
        if err != nil {
            return (nil, err)
        }
    }
    return (p, nil)
}

function grab_sources_and_bases(sources: [ProfileSource], bases: [ProfileSource], fetch: plugin::Fetcher, obj: plugin::ObjTool, ui: plugin::UI, tr: http::RoundTripper) -> (&profile::Profile, &profile::Profile, plugin::MappingSources, plugin::MappingSources, boolean, Error) {
    let mutable wg = sync::WaitGroup {}
    wg.add(2)
    let mutable psrc: &profile::Profile = nil
    let mutable pbase: &profile::Profile = nil
    let mutable msrc: plugin::MappingSources = nil
    let mutable mbase: plugin::MappingSources = nil
    let mutable savesrc: boolean = false
    let mutable savebase: boolean = false
    let mutable errsrc: Error = nil
    let mutable errbase: Error = nil
    let mutable countsrc: integer = 0
    let mutable countbase: integer = 0
    concurrently { function() {
        defer wg.done()
        (psrc, msrc, savesrc, countsrc, errsrc) = chunked_grab(sources, fetch, obj, ui, tr)
    }() }
    concurrently { function() {
        defer wg.done()
        (pbase, mbase, savebase, countbase, errbase) = chunked_grab(bases, fetch, obj, ui, tr)
    }() }
    wg.wait()
    let save = savesrc or savebase
    if errsrc != nil {
        return (nil, nil, nil, nil, false, fmt::errorf("problem fetching source profiles: %v", errsrc))
    }
    if errbase != nil {
        return (nil, nil, nil, nil, false, fmt::errorf("problem fetching base profiles: %v,", errbase))
    }
    if countsrc == 0 {
        return (nil, nil, nil, nil, false, fmt::errorf("failed to fetch any source profiles"))
    }
    if countbase == 0 and bases.length() > 0 {
        return (nil, nil, nil, nil, false, fmt::errorf("failed to fetch any base profiles"))
    }
    {
        let want = sources.length()
        let got = countsrc
        if want != got {
            ui.print_err(fmt::sprintf("Fetched %d source profiles out of %d", got, want))
        }
    }
    {
        let want = bases.length()
        let got = countbase
        if want != got {
            ui.print_err(fmt::sprintf("Fetched %d base profiles out of %d", got, want))
        }
    }
    return (psrc, pbase, msrc, mbase, save, nil)
}

// chunked_grab fetches the profiles described in source and merges them into
// a single profile. It fetches a chunk of profiles concurrently, with a maximum
// chunk size to limit its memory usage.
function chunked_grab(sources: [ProfileSource], fetch: plugin::Fetcher, obj: plugin::ObjTool, ui: plugin::UI, tr: http::RoundTripper) -> (&profile::Profile, plugin::MappingSources, boolean, integer, Error) {
    const CHUNK_SIZE = 128
    let mutable p: &profile::Profile = nil
    let mutable msrc: plugin::MappingSources = nil
    let mutable save: boolean = false
    let mutable count: integer = 0
    {
        let mutable start = 0
        while start < sources.length() {
            let end = min(start + CHUNK_SIZE, sources.length())
            let (chunk_p, chunk_msrc, chunk_save, chunk_count, mutable chunk_err) = concurrent_grab(sources[start..<end], fetch, obj, ui, tr)
            when {
                chunk_err != nil => {
                    return (nil, nil, false, 0, chunk_err)
                }
                chunk_p == nil => {
                    start += CHUNK_SIZE
                    continue
                }
                p == nil => {
                    (p, msrc, save, count) = (chunk_p, chunk_msrc, chunk_save, chunk_count)
                }
                _ => {
                    (p, msrc, chunk_err) = combine_profiles([p, chunk_p], [msrc, chunk_msrc])
                    if chunk_err != nil {
                        return (nil, nil, false, 0, chunk_err)
                    }
                    if chunk_save {
                        save = true
                    }
                    count += chunk_count
                }
            }
            start += CHUNK_SIZE
        }
    }
    return (p, msrc, save, count, nil)
}

// concurrent_grab fetches multiple profiles concurrently
function concurrent_grab(mutable sources: [ProfileSource], fetch: plugin::Fetcher, obj: plugin::ObjTool, ui: plugin::UI, tr: http::RoundTripper) -> (&profile::Profile, plugin::MappingSources, boolean, integer, Error) {
    let mutable wg = sync::WaitGroup {}
    wg.add(sources.length())
    for i in 0..<sources.length() {
        concurrently { function(mutable s: &ProfileSource) {
            defer wg.done()
            (s.p, s.msrc, s.remote, s.err) = grab_profile(s.source, s.addr, fetch, obj, ui, tr)
        }(&sources[i]) }
    }
    wg.wait()
    let mutable save: boolean = false
    let mutable profiles = ([&profile::Profile])::with_capacity(sources.length())
    let mutable msrcs = ([plugin::MappingSources])::with_capacity(sources.length())
    for i in 0..<sources.length() {
        let mutable s = &sources[i]
        {
            let err = s.err
            if err != nil {
                ui.print_err(s.addr + ": " + err.error())
                continue
            }
        }
        save = save or s.remote
        profiles = profiles.appending(s.p)
        msrcs = msrcs.appending(s.msrc)
        *s = ProfileSource {}
    }
    if profiles.length() == 0 {
        return (nil, nil, false, 0, nil)
    }
    let (p, msrc, err) = combine_profiles(profiles, msrcs)
    if err != nil {
        return (nil, nil, false, 0, err)
    }
    return (p, msrc, save, profiles.length(), nil)
}

function combine_profiles(profiles: [&profile::Profile], msrcs: [plugin::MappingSources]) -> (&profile::Profile, plugin::MappingSources, Error) {
    {
        let err = profile::compatibilize_sample_types(profiles)
        if err != nil {
            return (nil, nil, err)
        }
    }
    {
        let err = measurement::scale_profiles(profiles)
        if err != nil {
            return (nil, nil, err)
        }
    }
    if profiles.length() == 1 and msrcs.length() == 1 {
        return (profiles[0], msrcs[0], nil)
    }
    let (p, err) = profile::merge(profiles)
    if err != nil {
        return (nil, nil, err)
    }
    let mutable msrc = plugin::MappingSources::new()
    for ms in msrcs {
        for (m, s) in ms {
            msrc[m] = msrc[m].extend(s)
        }
    }
    return (p, msrc, nil)
}

struct ProfileSource {
    addr: string,
    source: &Source,
    p: &profile::Profile,
    msrc: plugin::MappingSources,
    remote: boolean,
    err: Error,
}

function home_env() -> string {
    when runtime::GOOS is {
        "windows" => {
            return "USERPROFILE"
        }
        "plan9" => {
            return "home"
        }
        _ => {
            return "HOME"
        }
    }
}

// set_tmp_dir prepares the directory to use to save profiles retrieved
// remotely. It is selected from PPROF_TMPDIR, defaults to $HOME/pprof, and, if
// $HOME is not set, falls back to os.TempDir().
function set_tmp_dir(ui: plugin::UI) -> (string, Error) {
    let mutable dirs: [string] = nil
    {
        let profile_dir = os::getenv("PPROF_TMPDIR")
        if profile_dir != "" {
            dirs = dirs.appending(profile_dir)
        }
    }
    {
        let home_dir = os::getenv(home_env())
        if home_dir != "" {
            dirs = dirs.appending(filepath::join(home_dir, "pprof"))
        }
    }
    dirs = dirs.appending(os::temp_dir())
    for tmp_dir in dirs {
        {
            let err = os::mkdir_all(tmp_dir, 0o755)
            if err != nil {
                ui.print_err("Could not use temp dir ", tmp_dir, ": ", err.error())
                continue
            }
        }
        return (tmp_dir, nil)
    }
    return ("", fmt::errorf("failed to identify temp dir"))
}

const TEST_SOURCE_ADDRESS = "pproftest.local"

// grab_profile fetches a profile. Returns the profile, sources for the
// profile mappings, a bool indicating if the profile was fetched
// remotely, and an error.
function grab_profile(s: &Source, source: string, fetcher: plugin::Fetcher, obj: plugin::ObjTool, ui: plugin::UI, tr: http::RoundTripper) -> (&profile::Profile, plugin::MappingSources, boolean, Error) {
    let mutable p: &profile::Profile = nil
    let mutable msrc: plugin::MappingSources = nil
    let mutable remote: boolean = false
    let mutable err: Error = nil
    let mutable src: string = ""
    let duration = (s.seconds as time::Duration) * time::SECOND
    let timeout = (s.timeout as time::Duration) * time::SECOND
    if fetcher != nil {
        (p, src, err) = fetcher.fetch(source, duration, timeout)
        if err != nil {
            return (p, msrc, remote, err)
        }
    }
    if err != nil or p == nil {
        (p, src, err) = fetch(source, duration, timeout, ui, tr)
        if err != nil {
            return (p, msrc, remote, err)
        }
    }
    {
        err = p.check_valid()
        if err != nil {
            return (p, msrc, remote, err)
        }
    }
    locate_binaries(p, s, obj, ui)
    if src != "" {
        msrc = collect_mapping_sources(p, src)
        remote = true
        if strings::has_prefix(src, "http://" + TEST_SOURCE_ADDRESS) {
            remote = false
        }
    }
    return (p, msrc, remote, err)
}

// collect_mapping_sources saves the mapping sources of a profile.
function collect_mapping_sources(p: &profile::Profile, source: string) -> plugin::MappingSources {
    let mutable ms = plugin::MappingSources::new()
    for m in p.mapping {
        let src = struct { export source: string, export start: uint64 } { source: source, start: m.start }
        let mutable key = m.build_id
        if key == "" {
            key = m.file
        }
        if key == "" {
            m.file = source
            key = source
        }
        ms[key] = ms[key].appending(src)
    }
    return ms
}

// unsource_mappings iterates over the mappings in a profile and replaces file
// set to the remote source URL by collectMappingSources back to empty string.
function unsource_mappings(p: &profile::Profile) {
    for m in p.mapping {
        if m.build_id == "" and filepath::volume_name(m.file) == "" {
            {
                let (mutable u, err) = url::parse(m.file)
                if err == nil and u.is_abs() {
                    m.file = ""
                }
            }
        }
    }
}

// locate_binaries searches for binary files listed in the profile and, if found,
// updates the profile accordingly.
function locate_binaries(mutable p: &profile::Profile, s: &Source, obj: plugin::ObjTool, ui: plugin::UI) {
    let mutable search_path = os::getenv("PPROF_BINARY_PATH")
    if search_path == "" {
        search_path = filepath::join(os::getenv(home_env()), "pprof", "binaries")
    }
    label 'mapping:
    for m in p.mapping {
        let mutable no_volume_file: string = ""
        let mutable base_name: string = ""
        let mutable dir_name: string = ""
        if m.file != "" {
            no_volume_file = strings::trim_prefix(m.file, filepath::volume_name(m.file))
            base_name = filepath::base(m.file)
            dir_name = filepath::dir(no_volume_file)
        }
        for path in filepath::split_list(search_path) {
            let mutable file_names: [string] = nil
            if m.build_id != "" {
                file_names = [filepath::join(path, m.build_id, base_name)]
                {
                    let (matches, err) = filepath::glob(filepath::join(path, m.build_id, "*"))
                    if err == nil {
                        file_names = file_names.extend(matches)
                    }
                }
                file_names = file_names.appending(filepath::join(path, no_volume_file, m.build_id))
                if m.build_id.length() >= 2 {
                    file_names = file_names.appending(filepath::join(path, m.build_id[..<2], m.build_id[2..] + ".debug"))
                }
            }
            if m.file != "" {
                file_names = file_names.appending(filepath::join(path, base_name))
                file_names = file_names.appending(filepath::join(path, no_volume_file))
                file_names = file_names.appending(filepath::join(path, no_volume_file + ".debug"))
                file_names = file_names.appending(filepath::join(path, dir_name, ".debug", base_name + ".debug"))
                file_names = file_names.appending(filepath::join(path, "usr", "lib", "debug", dir_name, base_name + ".debug"))
            }
            for name in file_names {
                {
                    let (f, err) = obj.open(name, m.start, m.limit, m.offset, m.kernel_relocation_symbol)
                    if err == nil {
                        defer f.close()
                        let file_build_id = f.build_id()
                        if m.build_id != "" and m.build_id != file_build_id {
                            ui.print_err("Ignoring local file " + name + ": build-id mismatch (" + m.build_id + " != " + file_build_id + ")")
                        } else {
                            m.file = name
                            continue 'mapping
                        }
                    }
                }
            }
        }
    }
    if p.mapping.length() == 0 {
        let m = &profile::Mapping { id: 1 }
        p.mapping = [m]
        for l in p.location {
            l.mapping = m
        }
    }
    {
        let exec_name = s.exec_name
        let build_id = s.build_id
        if exec_name != "" or build_id != "" {
            let mutable m = p.mapping[0]
            if exec_name != "" {
                m.file = exec_name
            }
            if build_id != "" and m.build_id == "" {
                m.build_id = build_id
            }
        }
    }
}

// fetch fetches a profile from source, within the timeout specified,
// producing messages through the ui. It returns the profile and the
// url of the actual source of the profile for remote profiles.
function fetch(source: string, duration: time::Duration, timeout: time::Duration, ui: plugin::UI, tr: http::RoundTripper) -> (&profile::Profile, string, Error) {
    let mutable p: &profile::Profile = nil
    let mutable src: string = ""
    let mutable err: Error = nil
    let mutable f: io::ReadCloser = nil
    {
        (_, err) = os::stat(source)
        if err == nil {
            if is_perf_file(source) {
                (f, err) = convert_perf_data(source, ui)
            } else {
                (f, err) = os::open(source)
            }
        } else {
            let (source_url, timeout) = adjust_url(source, duration, timeout)
            if source_url != "" {
                ui.print("Fetching profile over HTTP from " + source_url)
                if duration > 0 {
                    ui.print(fmt::sprintf("Please wait... (%v)", duration))
                }
                (f, err) = fetch_url(source_url, timeout, tr)
                src = source_url
            }
        }
    }
    if err == nil {
        defer f.close()
        (p, err) = profile::parse(f)
    }
    return (p, src, err)
}

// fetch_url fetches a profile from a URL using HTTP.
function fetch_url(source: string, timeout: time::Duration, tr: http::RoundTripper) -> (io::ReadCloser, Error) {
    let mutable client = &http::Client { transport: tr, timeout: timeout + 5 * time::SECOND }
    let (resp, err) = client.get(source)
    if err != nil {
        return (nil, fmt::errorf("http fetch: %v", err))
    }
    if resp.status_code != http::STATUS_OK {
        defer resp.body.close()
        return (nil, status_code_error(resp))
    }
    return (resp.body, nil)
}

function status_code_error(resp: &http::Response) -> Error {
    if resp.header.get("X-Go-Pprof") != "" and strings::contains(resp.header.get("Content-Type"), "text/plain") {
        {
            let (body, err) = io::read_all(resp.body)
            if err == nil {
                return fmt::errorf("server response: %s - %s", resp.status, body)
            }
        }
    }
    return fmt::errorf("server response: %s", resp.status)
}

// is_perf_file checks if a file is in perf.data format. It also returns false
// if it encounters an error during the check.
function is_perf_file(path: string) -> boolean {
    let (mutable source_file, open_err) = os::open(path)
    if open_err != nil {
        return false
    }
    defer source_file.close()
    let perf_header = "PERFILE2" as [byte]
    let actual_header = ([byte])::with_length(perf_header.length())
    {
        let (_, read_err) = source_file.read(actual_header)
        if read_err != nil {
            return false
        }
    }
    return bytes::equal(actual_header, perf_header)
}

// convert_perf_data converts the file at path which should be in perf.data format
// using the perf_to_profile tool and returns the file containing the
// profile.proto formatted data.
function convert_perf_data(perf_path: string, ui: plugin::UI) -> (&os::File, Error) {
    ui.print(fmt::sprintf("Converting %s to a profile.proto... (May take a few minutes)", perf_path))
    let (mutable profile, err) = new_temp_file(os::temp_dir(), "pprof_", ".pb.gz")
    if err != nil {
        return (nil, err)
    }
    defer_delete_temp_file(profile.name())
    let mutable cmd = exec::command("perf_to_profile", "-i", perf_path, "-o", profile.name(), "-f")
    (cmd.stdout, cmd.stderr) = (os::stdout, os::stderr)
    {
        let err = cmd.run()
        if err != nil {
            profile.close()
            return (nil, fmt::errorf("failed to convert perf.data file. Try github.com/google/perf_data_converter: %v", err))
        }
    }
    return (profile, nil)
}

// adjust_url validates if a profile source is a URL and returns an
// cleaned up URL and the timeout to use for retrieval over HTTP.
// If the source cannot be recognized as a URL it returns an empty string.
function adjust_url(source: string, mutable duration: time::Duration, mutable timeout: time::Duration) -> (string, time::Duration) {
    let (mutable u, mutable err) = url::parse(source)
    if err != nil or (u.host == "" and u.scheme != "" and u.scheme != "file") {
        (u, err) = url::parse("http://" + source)
    }
    if err != nil or u.host == "" {
        return ("", 0)
    }
    let values = u.query()
    if duration > 0 {
        values.set("seconds", fmt::sprint(duration.seconds() as integer))
    } else {
        {
            let url_seconds = values.get("seconds")
            if url_seconds != "" {
                {
                    let (us, err) = strconv::parse_int(url_seconds, 10, 32)
                    if err == nil {
                        duration = (us as time::Duration) * time::SECOND
                    }
                }
            }
        }
    }
    if timeout <= 0 {
        if duration > 0 {
            timeout = duration + duration / 2
        } else {
            timeout = 60 * time::SECOND
        }
    }
    u.raw_query = values.encode()
    return (u.string(), timeout)
}
