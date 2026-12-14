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

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/internal/driver/cli.go
module driver

import errors
import fmt
import os
import "github.com/google/pprof/internal/binutils"
import "github.com/google/pprof/internal/plugin"

struct Source {
    export sources: [string],
    export exec_name: string,
    export build_id: string,
    export base: [string],
    export diff_base: boolean,
    export normalize: boolean,
    export seconds: integer,
    export timeout: integer,
    export symbolize: string,
    export http_hostport: string,
    export http_disable_browser: boolean,
    export comment: string,
    export all_frames: boolean,
}

// parse_flags parses the command lines through the specified flags package
// and returns the source of the profile and optionally the command
// for the kind of report to generate (nil for interactive use).
function parse_flags(o: &plugin::Options) -> (&Source, [string], Error) {
    let flag = o.flagset
    let flag_diff_base = flag.string_list("diff_base", "", "Source of base profile for comparison")
    let flag_base = flag.string_list("base", "", "Source of base profile for profile subtraction")
    let flag_symbolize = flag.string("symbolize", "", "Options for profile symbolization")
    let flag_build_id = flag.string("buildid", "", "Override build id for first mapping")
    let flag_timeout = flag.int("timeout", -1, "Timeout in seconds for fetching a profile")
    let flag_add_comment = flag.string("add_comment", "", "Free-form annotation to add to the profile")
    let flag_all_frames = flag.bool("all_frames", false, "Ignore drop_frames and keep_frames regexps")
    let flag_seconds = flag.int("seconds", -1, "Length of time for dynamic profiles")
    let flag_in_use_space = flag.bool("inuse_space", false, "Display in-use memory size")
    let flag_in_use_objects = flag.bool("inuse_objects", false, "Display in-use object counts")
    let flag_alloc_space = flag.bool("alloc_space", false, "Display allocated memory size")
    let flag_alloc_objects = flag.bool("alloc_objects", false, "Display allocated object counts")
    let flag_total_delay = flag.bool("total_delay", false, "Display total delay at each region")
    let flag_contentions = flag.bool("contentions", false, "Display number of delays at each region")
    let flag_mean_delay = flag.bool("mean_delay", false, "Display mean delay at each region")
    let flag_tools = flag.string("tools", os::getenv("PPROF_TOOLS"), "Path for object tool pathnames")
    let flag_http = flag.string("http", "", "Present interactive web UI at the specified http host:port")
    let flag_no_browser = flag.bool("no_browser", false, "Skip opening a browser for the interactive web UI")
    let mutable cfg = current_config()
    let config_flag_setter = install_config_flags(flag, &cfg)
    let mutable flag_commands = ({string: &boolean})::new()
    let mutable flag_param_commands = ({string: &string})::new()
    for (name, cmd) in pprof_commands {
        if cmd.has_param {
            flag_param_commands[name] = flag.string(name, "", "Generate a report in " + name + " format, matching regexp")
        } else {
            flag_commands[name] = flag.bool(name, false, "Generate a report in " + name + " format")
        }
    }
    let mutable args = flag.parse(function() {
        o.ui.print(usage_msg_hdr + usage(true) + usage_msg_src + flag.extra_usage() + usage_msg_vars)
    })
    if args.length() == 0 {
        return (nil, nil, errors::new("no profile source specified"))
    }
    let mutable exec_name: string = ""
    if args.length() > 1 {
        let arg0 = args[0]
        {
            let (file, err) = o.obj.open(arg0, 0, ~(0 as uint64), 0, "")
            if err == nil {
                file.close()
                exec_name = arg0
                args = args[1..]
            }
        }
    }
    {
        let err = config_flag_setter()
        if err != nil {
            return (nil, nil, err)
        }
    }
    let (cmd, err) = output_format(flag_commands, flag_param_commands)
    if err != nil {
        return (nil, nil, err)
    }
    if cmd != nil and *flag_http != "" {
        return (nil, nil, errors::new("-http is not compatible with an output format on the command line"))
    }
    if *flag_no_browser and *flag_http == "" {
        return (nil, nil, errors::new("-no_browser only makes sense with -http"))
    }
    let mutable si = cfg.sample_index
    si = sample_index(flag_total_delay, si, "delay", "-total_delay", o.ui)
    si = sample_index(flag_mean_delay, si, "delay", "-mean_delay", o.ui)
    si = sample_index(flag_contentions, si, "contentions", "-contentions", o.ui)
    si = sample_index(flag_in_use_space, si, "inuse_space", "-inuse_space", o.ui)
    si = sample_index(flag_in_use_objects, si, "inuse_objects", "-inuse_objects", o.ui)
    si = sample_index(flag_alloc_space, si, "alloc_space", "-alloc_space", o.ui)
    si = sample_index(flag_alloc_objects, si, "alloc_objects", "-alloc_objects", o.ui)
    cfg.sample_index = si
    if *flag_mean_delay {
        cfg.mean = true
    }
    let mutable source = &Source {
        sources: args,
        exec_name: exec_name,
        build_id: *flag_build_id,
        seconds: *flag_seconds,
        timeout: *flag_timeout,
        symbolize: *flag_symbolize,
        http_hostport: *flag_http,
        http_disable_browser: *flag_no_browser,
        comment: *flag_add_comment,
        all_frames: *flag_all_frames,
    }
    {
        let err = source.add_base_profiles(*flag_base, *flag_diff_base)
        if err != nil {
            return (nil, nil, err)
        }
    }
    let normalize = cfg.normalize
    if normalize and source.base.length() == 0 {
        return (nil, nil, errors::new("must have base profile to normalize by"))
    }
    source.normalize = normalize
    {
        let (mutable bu, ok) = try_as<&binutils::Binutils>(o.obj)
        if ok {
            bu.set_tools(*flag_tools)
        }
    }
    set_current_config(cfg)
    return (source, cmd, nil)
}

// Source.add_base_profiles adds the list of base profiles or diff base profiles to
// the source. This function will return an error if both base and diff base
// profiles are specified.
function (mutable source: &Source).add_base_profiles(flag_base: [&string], flag_diff_base: [&string]) -> Error {
    let base = drop_empty(flag_base)
    let diff_base = drop_empty(flag_diff_base)
    if base.length() > 0 and diff_base.length() > 0 {
        return errors::new("-base and -diff_base flags cannot both be specified")
    }
    source.base = base
    if diff_base.length() > 0 {
        (source.base, source.diff_base) = (diff_base, true)
    }
    return nil
}

// drop_empty list takes a slice of string pointers, and outputs a slice of
// non-empty strings associated with the flag.
function drop_empty(list: [&string]) -> [string] {
    let mutable l: [string] = nil
    for s in list {
        if *s != "" {
            l = l.appending(*s)
        }
    }
    return l
}

// install_config_flags creates command line flags for configuration
// fields and returns a function which can be called after flags have
// been parsed to copy any flags specified on the command line to
// *cfg.
function install_config_flags(flag: plugin::FlagSet, mutable cfg: &Config) -> () -> Error {
    let mutable setters: [() -> unit] = nil
    let mutable err: Error = nil
    for field in config_fields {
        let n = field.name
        let help = config_help[n]
        let mutable setter: () -> unit = nil
        when cfg.field_ptr(field) is {
            &boolean as ptr => {
                let f = flag.bool(n, *ptr, help)
                setter = function() {
                    *ptr = *f
                }
            }
            &integer as ptr => {
                let f = flag.int(n, *ptr, help)
                setter = function() {
                    *ptr = *f
                }
            }
            &float as ptr => {
                let f = flag.float64(n, *ptr, help)
                setter = function() {
                    *ptr = *f
                }
            }
            &string as ptr => {
                if field.choices.length() == 0 {
                    let f = flag.string(n, *ptr, help)
                    setter = function() {
                        *ptr = *f
                    }
                } else {
                    let mutable bools = ({string: &boolean})::new()
                    for choice in field.choices {
                        bools[choice] = flag.bool(choice, false, config_help[choice])
                    }
                    setter = function() {
                        let mutable set: [string] = nil
                        for (k, v) in bools {
                            if *v {
                                set = set.appending(k)
                            }
                        }
                        when set.length() is {
                            0 => {
                            }
                            1 => {
                                *ptr = set[0]
                            }
                            _ => {
                                err = fmt::errorf("conflicting options set: %v", set)
                            }
                        }
                    }
                }
            }
        }
        setters = setters.appending(setter)
    }
    return function() -> Error {
        for setter in setters {
            setter()
            if err != nil {
                return err
            }
        }
        return nil
    }
}

function sample_index(flag: &boolean, si: string, sample_type: string, option: string, ui: plugin::UI) -> string {
    if *flag {
        if si == "" {
            return sample_type
        }
        ui.print_err("Multiple value selections, ignoring ", option)
    }
    return si
}

function output_format(bcmd: {string: &boolean}, acmd: {string: &string}) -> ([string], Error) {
    let mutable cmd: [string] = nil
    for (n, b) in bcmd {
        if *b {
            if cmd != nil {
                return (nil, errors::new("must set at most one output format"))
            }
            cmd = [n]
        }
    }
    for (n, s) in acmd {
        if *s != "" {
            if cmd != nil {
                return (nil, errors::new("must set at most one output format"))
            }
            cmd = [n, *s]
        }
    }
    return (cmd, nil)
}

let usage_msg_hdr = "usage:\n\nProduce output in the specified format.\n\n   pprof <format> [options] [binary] <source> ...\n\nOmit the format to get an interactive shell whose commands can be used\nto generate various views of a profile\n\n   pprof [options] [binary] <source> ...\n\nOmit the format and provide the \"-http\" flag to get an interactive web\ninterface at the specified host:port that can be used to navigate through\nvarious views of a profile.\n\n   pprof -http [host]:[port] [options] [binary] <source> ...\n\nDetails:\n"

let usage_msg_src = "\n\n" + "  Source options:\n" + "    -seconds              Duration for time-based profile collection\n" + "    -timeout              Timeout in seconds for profile collection\n" + "    -buildid              Override build id for main binary\n" + "    -add_comment          Free-form annotation to add to the profile\n" + "                          Displayed on some reports or with pprof -comments\n" + "    -diff_base source     Source of base profile for comparison\n" + "    -base source          Source of base profile for profile subtraction\n" + "    profile.pb.gz         Profile in compressed protobuf format\n" + "    legacy_profile        Profile in legacy pprof format\n" + "    http://host/profile   URL for profile handler to retrieve\n" + "    -symbolize=           Controls source of symbol information\n" + "      none                  Do not attempt symbolization\n" + "      local                 Examine only local binaries\n" + "      fastlocal             Only get function names from local binaries\n" + "      remote                Do not examine local binaries\n" + "      force                 Force re-symbolization\n" + "    Binary                  Local path or build id of binary for symbolization\n"

let usage_msg_vars = "\n\n" + "  Misc options:\n" + "   -http              Provide web interface at host:port.\n" + "                      Host is optional and 'localhost' by default.\n" + "                      Port is optional and a randomly available port by default.\n" + "   -no_browser        Skip opening a browser for the interactive web UI.\n" + "   -tools             Search path for object tools\n" + "   -all_frames        Ignore drop_frames and keep_frames regexps in the profile\n" + "                      Rarely needed, mainly used for debugging pprof itself\n" + "\n" + "  Legacy convenience options:\n" + "   -inuse_space           Same as -sample_index=inuse_space\n" + "   -inuse_objects         Same as -sample_index=inuse_objects\n" + "   -alloc_space           Same as -sample_index=alloc_space\n" + "   -alloc_objects         Same as -sample_index=alloc_objects\n" + "   -total_delay           Same as -sample_index=delay\n" + "   -contentions           Same as -sample_index=contentions\n" + "   -mean_delay            Same as -mean -sample_index=delay\n" + "\n" + "  Environment Variables:\n" + "   PPROF_TMPDIR       Location for saved profiles (default $HOME/pprof)\n" + "   PPROF_TOOLS        Search path for object-level tools\n" + "   PPROF_BINARY_PATH  Search path for local binary files\n" + "                      default: $HOME/pprof/binaries\n" + "                      searches $buildid/$name, $buildid/*, $path/$buildid,\n" + "                      ${buildid:0:2}/${buildid:2}.debug, $name, $path,\n" + "                      ${name}.debug, $dir/.debug/${name}.debug,\n" + "                      usr/lib/debug/$dir/${name}.debug\n" + "   * On Windows, %USERPROFILE% is used instead of $HOME"
