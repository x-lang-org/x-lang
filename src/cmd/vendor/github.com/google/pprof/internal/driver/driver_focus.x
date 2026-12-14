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

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/internal/driver/driver_focus.go
module driver

import fmt
import regexp
import slices
import strconv
import strings
import "github.com/google/pprof/internal/measurement"
import "github.com/google/pprof/internal/plugin"
import "github.com/google/pprof/profile"

let mutable tag_filter_range_rx = regexp::must_compile("([+-]?[[:digit:]]+)([[:alpha:]]+)?")

// apply_focus filters samples based on the focus/ignore options
function apply_focus(mutable prof: &profile::Profile, num_label_units: {string: string}, cfg: Config, ui: plugin::UI) -> Error {
    let (focus, mutable err) = compile_regex_option("focus", cfg.focus, nil)
    let mutable ignore: &regexp::Regexp = nil
    (ignore, err) = compile_regex_option("ignore", cfg.ignore, err)
    let mutable hide: &regexp::Regexp = nil
    (hide, err) = compile_regex_option("hide", cfg.hide, err)
    let mutable show: &regexp::Regexp = nil
    (show, err) = compile_regex_option("show", cfg.show, err)
    let mutable showfrom: &regexp::Regexp = nil
    (showfrom, err) = compile_regex_option("show_from", cfg.show_from, err)
    let mutable tagfocus: (&profile::Sample) -> boolean = nil
    (tagfocus, err) = compile_tag_filter("tagfocus", cfg.tag_focus, num_label_units, ui, err)
    let mutable tagignore: (&profile::Sample) -> boolean = nil
    (tagignore, err) = compile_tag_filter("tagignore", cfg.tag_ignore, num_label_units, ui, err)
    let mutable prunefrom: &regexp::Regexp = nil
    (prunefrom, err) = compile_regex_option("prune_from", cfg.prune_from, err)
    if err != nil {
        return err
    }
    let (fm, im, hm, hnm) = prof.filter_samples_by_name(focus, ignore, hide, show)
    warn_no_matches(focus == nil or fm, "Focus", ui)
    warn_no_matches(ignore == nil or im, "Ignore", ui)
    warn_no_matches(hide == nil or hm, "Hide", ui)
    warn_no_matches(show == nil or hnm, "Show", ui)
    let sfm = prof.show_from(showfrom)
    warn_no_matches(showfrom == nil or sfm, "ShowFrom", ui)
    let (tfm, tim) = prof.filter_samples_by_tag(tagfocus, tagignore)
    warn_no_matches(tagfocus == nil or tfm, "TagFocus", ui)
    warn_no_matches(tagignore == nil or tim, "TagIgnore", ui)
    let mutable tagshow: &regexp::Regexp = nil
    (tagshow, err) = compile_regex_option("tagshow", cfg.tag_show, err)
    let mutable taghide: &regexp::Regexp = nil
    (taghide, err) = compile_regex_option("taghide", cfg.tag_hide, err)
    let (tns, tnh) = prof.filter_tags_by_name(tagshow, taghide)
    warn_no_matches(tagshow == nil or tns, "TagShow", ui)
    warn_no_matches(taghide == nil or tnh, "TagHide", ui)
    if prunefrom != nil {
        prof.prune_from(prunefrom)
    }
    return err
}

function compile_regex_option(name: string, value: string, mutable err: Error) -> (&regexp::Regexp, Error) {
    if value == "" or err != nil {
        return (nil, err)
    }
    let mutable rx: &regexp::Regexp = nil
    (rx, err) = regexp::compile(value)
    if err != nil {
        return (nil, fmt::errorf("parsing %s regexp: %v", name, err))
    }
    return (rx, nil)
}

function compile_tag_filter(name: string, mutable value: string, num_label_units: {string: string}, ui: plugin::UI, err: Error) -> ((&profile::Sample) -> boolean, Error) {
    if value == "" or err != nil {
        return (nil, err)
    }
    let tag_value_pair = strings::split_n(value, "=", 2)
    let mutable want_key: string = ""
    if tag_value_pair.length() == 2 {
        want_key = tag_value_pair[0]
        value = tag_value_pair[1]
    }
    {
        let num_filter = parse_tag_filter_range(value)
        if num_filter != nil {
            ui.print_err(name, ":Interpreted '", value, "' as range, not regexp")
            let label_filter = function(vals: [int64], unit_val: string) -> boolean {
                for val in vals {
                    if num_filter(val, unit_val) {
                        return true
                    }
                }
                return false
            }
            let num_label_unit = function(key: string) -> string {
                return num_label_units[key]
            }
            if want_key == "" {
                return (function(s: &profile::Sample) -> boolean {
                    for (key, vals) in s.num_label {
                        if label_filter(vals, num_label_unit(key)) {
                            return true
                        }
                    }
                    return false
                }, nil)
            }
            return (function(s: &profile::Sample) -> boolean {
                {
                    let (vals, ok) = s.num_label[want_key]
                    if ok {
                        return label_filter(vals, num_label_unit(want_key))
                    }
                }
                return false
            }, nil)
        }
    }
    let mutable rfx: [&regexp::Regexp] = nil
    for tagf in strings::split(value, ",") {
        let (fx, err) = regexp::compile(tagf)
        if err != nil {
            return (nil, fmt::errorf("parsing %s regexp: %v", name, err))
        }
        rfx = rfx.appending(fx)
    }
    if want_key == "" {
        return (function(s: &profile::Sample) -> boolean {
            label 'matchedrx:
            for rx in rfx {
                for (key, vals) in s.label {
                    for val in vals {
                        if rx.match_string(key + ":" + val) {
                            continue 'matchedrx
                        }
                    }
                }
                return false
            }
            return true
        }, nil)
    }
    return (function(s: &profile::Sample) -> boolean {
        {
            let (vals, ok) = s.label[want_key]
            if ok {
                for rx in rfx {
                    if slices::contains_func(vals, rx.match_string) {
                        return true
                    }
                }
            }
        }
        return false
    }, nil)
}

// parse_tag_filter_range returns a function to checks if a value is
// contained on the range described by a string. It can recognize
// strings of the form:
// "32kb" -- matches values == 32kb
// ":64kb" -- matches values <= 64kb
// "4mb:" -- matches values >= 4mb
// "12kb:64mb" -- matches values between 12kb and 64mb (both included).
function parse_tag_filter_range(filter: string) -> (int64, string) -> boolean {
    let ranges = tag_filter_range_rx.find_all_string_submatch(filter, 2)
    if ranges.length() == 0 {
        return nil
    }
    let (mutable v, mutable err) = strconv::parse_int(ranges[0][1], 10, 64)
    if err != nil {
        panic(fmt::errorf("failed to parse int %s: %v", ranges[0][1], err))
    }
    let (scaled_value, unit_val) = measurement::scale(v, ranges[0][2], ranges[0][2])
    if ranges.length() == 1 {
        {
            let match = ranges[0][0]
            when filter is {
                match => {
                    return function(v: int64, u: string) -> boolean {
                        let (sv, su) = measurement::scale(v, u, unit_val)
                        return su == unit_val and sv == scaled_value
                    }
                }
                match + ":" => {
                    return function(v: int64, u: string) -> boolean {
                        let (sv, su) = measurement::scale(v, u, unit_val)
                        return su == unit_val and sv >= scaled_value
                    }
                }
                ":" + match => {
                    return function(v: int64, u: string) -> boolean {
                        let (sv, su) = measurement::scale(v, u, unit_val)
                        return su == unit_val and sv <= scaled_value
                    }
                }
            }
        }
        return nil
    }
    if filter != ranges[0][0] + ":" + ranges[1][0] {
        return nil
    }
    {
        (v, err) = strconv::parse_int(ranges[1][1], 10, 64)
        if err != nil {
            panic(fmt::errorf("failed to parse int %s: %v", ranges[1][1], err))
        }
    }
    let (scaled_value2, unit2) = measurement::scale(v, ranges[1][2], unit_val)
    if unit_val != unit2 {
        return nil
    }
    return function(v: int64, u: string) -> boolean {
        let (sv, su) = measurement::scale(v, u, unit_val)
        return su == unit_val and sv >= scaled_value and sv <= scaled_value2
    }
}

function warn_no_matches(match: boolean, option: string, ui: plugin::UI) {
    if not match {
        ui.print_err(option + " expression matched no samples")
    }
}
