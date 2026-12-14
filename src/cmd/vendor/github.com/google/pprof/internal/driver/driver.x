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
// Package driver implements the core pprof functionality. It can be
// parameterized with a flag implementation, fetch and symbolize
// mechanisms.

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/internal/driver/driver.go
module driver

import bytes
import fmt
import io
import os
import path.filepath
import regexp
import strings
import "github.com/google/pprof/internal/plugin"
import "github.com/google/pprof/internal/report"
import "github.com/google/pprof/profile"

// p_prof acquires a profile, and symbolizes it using a profile
// manager. Then it generates a report formatted according to the
// options selected through the flags package.
export function p_prof(eo: &plugin::Options) -> Error {
    defer cleanup_temp_files()
    let o = set_defaults(eo)
    let (src, cmd, mutable err) = parse_flags(o)
    if err != nil {
        return err
    }
    let mutable p: &profile::Profile = nil
    (p, err) = fetch_profiles(src, o)
    if err != nil {
        return err
    }
    if cmd != nil {
        return generate_report(p, cmd, current_config(), o)
    }
    if src.http_hostport != "" {
        return serve_web_interface(src.http_hostport, p, o, src.http_disable_browser)
    }
    return interactive(p, o)
}

// generate_raw_report is allowed to modify p.
function generate_raw_report(p: &profile::Profile, cmd: [string], mutable cfg: Config, o: &plugin::Options) -> (&Command, &report::Report, Error) {
    let num_label_units = identify_num_label_units(p, o.ui)
    let c = pprof_commands[cmd[0]]
    if c == nil {
        panic("unexpected nil command")
    }
    cfg = apply_command_overrides(cmd[0], c.format, cfg)
    generate_tag_roots_leaves(p, cfg, o.ui)
    let relative = cfg.relative_percentages
    if relative {
        {
            let err = apply_focus(p, num_label_units, cfg, o.ui)
            if err != nil {
                return (nil, nil, err)
            }
        }
    }
    let (mutable ropt, err) = report_options(p, num_label_units, cfg)
    if err != nil {
        return (nil, nil, err)
    }
    ropt.output_format = c.format
    if cmd.length() == 2 {
        let (s, err) = regexp::compile(cmd[1])
        if err != nil {
            return (nil, nil, fmt::errorf("parsing argument regexp %s: %v", cmd[1], err))
        }
        ropt.symbol = s
    }
    let rpt = report::new(p, ropt)
    if not relative {
        {
            let err = apply_focus(p, num_label_units, cfg, o.ui)
            if err != nil {
                return (nil, nil, err)
            }
        }
    }
    {
        let err = aggregate(p, cfg)
        if err != nil {
            return (nil, nil, err)
        }
    }
    return (c, rpt, nil)
}

// generate_report is allowed to modify p.
function generate_report(p: &profile::Profile, cmd: [string], cfg: Config, o: &plugin::Options) -> Error {
    let (c, mutable rpt, mutable err) = generate_raw_report(p, cmd, cfg, o)
    if err != nil {
        return err
    }
    let mutable dst = &bytes::Buffer {}
    when rpt.output_format() is {
        report::WEB_LIST => {
            err = print_web_list(dst, rpt, o.obj)
        }
        _ => {
            err = report::generate(dst, rpt, o.obj)
        }
    }
    if err != nil {
        return err
    }
    let mutable src = dst
    if c.post_process != nil {
        dst = &bytes::Buffer {}
        {
            let err = c.post_process(src, dst, o.ui)
            if err != nil {
                return err
            }
        }
        src = dst
    }
    let output = cfg.output
    if output == "" {
        if c.visualizer != nil {
            return c.visualizer(src, os::stdout, o.ui)
        }
        let (_, err) = src.write_to(os::stdout)
        return err
    }
    o.ui.print_err("Generating report in ", output)
    let mutable out: io::WriteCloser = nil
    (out, err) = o.writer.open(output)
    if err != nil {
        return err
    }
    {
        let (_, err) = src.write_to(out)
        if err != nil {
            out.close()
            return err
        }
    }
    return out.close()
}

function print_web_list(dst: io::Writer, rpt: &report::Report, obj: plugin::ObjTool) -> Error {
    let (listing, err) = report::make_web_list(rpt, obj, -1)
    if err != nil {
        return err
    }
    let legend = report::profile_labels(rpt)
    return render_html(dst, "sourcelisting", rpt, nil, legend, WebArgs { standalone: true, listing: listing })
}

function apply_command_overrides(cmd: string, output_format: integer, mutable cfg: Config) -> Config {
    let mutable trim = cfg.trim
    when cmd is {
        "disasm" => {
            trim = false
            cfg.granularity = "addresses"
            cfg.no_inlines = true
        }
        "weblist" => {
            trim = false
            cfg.granularity = "addresses"
            cfg.no_inlines = false
        }
        "peek" => {
            trim = false
        }
        "list" => {
            trim = false
            cfg.granularity = "lines"
        }
        "text" | "top" | "topproto" => {
            if cfg.node_count == -1 {
                cfg.node_count = 0
            }
        }
        _ => {
            if cfg.node_count == -1 {
                cfg.node_count = 80
            }
        }
    }
    when output_format is {
        report::PROTO | report::RAW | report::CALLGRIND => {
            trim = false
            cfg.granularity = "addresses"
        }
    }
    if not trim {
        cfg.node_count = 0
        cfg.node_fraction = 0
        cfg.edge_fraction = 0
    }
    return cfg
}

// generate_tag_roots_leaves generates extra nodes from the tagroot and tagleaf options.
function generate_tag_roots_leaves(prof: &profile::Profile, cfg: Config, ui: plugin::UI) {
    let tag_root_label_keys = drop_empty_strings(strings::split(cfg.tag_root, ","))
    let tag_leaf_label_keys = drop_empty_strings(strings::split(cfg.tag_leaf, ","))
    let (rootm, leafm) = add_label_nodes(prof, tag_root_label_keys, tag_leaf_label_keys, cfg.unit)
    warn_no_matches(cfg.tag_root == "" or rootm, "TagRoot", ui)
    warn_no_matches(cfg.tag_leaf == "" or leafm, "TagLeaf", ui)
}

// drop_empty_strings filters a slice to only non-empty strings
function drop_empty_strings(in: [string]) -> [string] {
    let mutable out: [string] = nil
    for s in in {
        if s != "" {
            out = out.appending(s)
        }
    }
    return out
}

function aggregate(mutable prof: &profile::Profile, cfg: Config) -> Error {
    let mutable func_val: boolean = false
    let mutable filename: boolean = false
    let mutable linenumber: boolean = false
    let mutable address: boolean = false
    let inlines = not cfg.no_inlines
    when cfg.granularity is {
        "" => {
            func_val = true
        }
        "addresses" => {
            if inlines {
                return nil
            }
            func_val = true
            filename = true
            linenumber = true
            address = true
        }
        "lines" => {
            func_val = true
            filename = true
            linenumber = true
        }
        "files" => {
            filename = true
        }
        "functions" => {
            func_val = true
        }
        "filefunctions" => {
            func_val = true
            filename = true
        }
        _ => {
            return fmt::errorf("unexpected granularity")
        }
    }
    return prof.aggregate(inlines, func_val, filename, linenumber, cfg.show_columns, address)
}

function report_options(p: &profile::Profile, num_label_units: {string: string}, cfg: Config) -> (&report::Options, Error) {
    let si = cfg.sample_index
    let mean = cfg.mean
    let (value, mean_div, sample, err) = sample_format(p, si, mean)
    if err != nil {
        return (nil, err)
    }
    let mutable stype = sample.type
    if mean {
        stype = "mean_" + stype
    }
    if cfg.divide_by == 0 {
        return (nil, fmt::errorf("zero divisor specified"))
    }
    let mutable filters: [string] = nil
    let add_filter = function(k: string, v: string) {
        if v != "" {
            filters = filters.appending(k + "=" + v)
        }
    }
    add_filter("focus", cfg.focus)
    add_filter("ignore", cfg.ignore)
    add_filter("hide", cfg.hide)
    add_filter("show", cfg.show)
    add_filter("show_from", cfg.show_from)
    add_filter("tagfocus", cfg.tag_focus)
    add_filter("tagignore", cfg.tag_ignore)
    add_filter("tagshow", cfg.tag_show)
    add_filter("taghide", cfg.tag_hide)
    let mutable ropt = &report::Options {
        cum_sort: cfg.sort == "cum",
        call_tree: cfg.call_tree,
        drop_negative: cfg.drop_negative,
        compact_labels: cfg.compact_labels,
        ratio: 1 / cfg.divide_by,
        node_count: cfg.node_count,
        node_fraction: cfg.node_fraction,
        edge_fraction: cfg.edge_fraction,
        active_filters: filters,
        num_label_units: num_label_units,
        sample_value: value,
        sample_mean_divisor: mean_div,
        sample_type: stype,
        sample_unit: sample.unit,
        output_unit: cfg.unit,
        source_path: cfg.source_path,
        trim_path: cfg.trim_path,
        intel_syntax: cfg.intel_syntax,
    }
    if p.mapping.length() > 0 and p.mapping[0].file != "" {
        ropt.title = filepath::base(p.mapping[0].file)
    }
    return (ropt, nil)
}

// identify_num_label_units returns a map of numeric label keys to the units
// associated with those keys.
function identify_num_label_units(mutable p: &profile::Profile, ui: plugin::UI) -> {string: string} {
    let (num_label_units, ignored_units) = p.num_label_units()
    for (k, units) in ignored_units {
        ui.print_err(fmt::sprintf("For tag %s used unit %s, also encountered unit(s) %s", k, num_label_units[k], strings::join(units, ", ")))
    }
    return num_label_units
}

type SampleValueFunc = ([int64]) -> int64

// sample_format returns a function to extract values out of a profile.Sample,
// and the type/units of those values.
function sample_format(mutable p: &profile::Profile, sample_index: string, mean: boolean) -> (SampleValueFunc, SampleValueFunc, &profile::ValueType, Error) {
    let mutable value: SampleValueFunc = nil
    let mutable mean_div: SampleValueFunc = nil
    let mutable v: &profile::ValueType = nil
    let mutable err: Error = nil
    if p.sample_type.length() == 0 {
        return (nil, nil, nil, fmt::errorf("profile has no samples"))
    }
    let mutable index: integer = 0
    (index, err) = p.sample_index_by_name(sample_index)
    if err != nil {
        return (nil, nil, nil, err)
    }
    value = value_extractor(index)
    if mean {
        mean_div = value_extractor(0)
    }
    v = p.sample_type[index]
    return (value, mean_div, v, err)
}

function value_extractor(ix: integer) -> SampleValueFunc {
    return function(v: [int64]) -> int64 {
        return v[ix]
    }
}

// ProfileCopier can be used to obtain a fresh copy of a profile.
// It is useful since reporting code may mutate the profile handed to it.
type ProfileCopier = [byte]

function make_profile_copier(mutable src: &profile::Profile) -> ProfileCopier {
    let mutable buf = bytes::Buffer {}
    src.write_uncompressed(&buf)
    return buf.bytes() as ProfileCopier
}

// ProfileCopier.new_copy returns a new copy of the profile.
function (c: ProfileCopier).new_copy() -> &profile::Profile {
    let (p, err) = profile::parse_uncompressed(c as [byte])
    if err != nil {
        panic(err)
    }
    return p
}
