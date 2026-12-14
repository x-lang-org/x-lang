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

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/profile/filter.go
module profile

import regexp

// Profile.filter_samples_by_name filters the samples in a profile and only keeps
// samples where at least one frame matches focus but none match ignore.
// Returns true is the corresponding regexp matched at least one sample.
export function (mutable p: &Profile).filter_samples_by_name(focus: &regexp::Regexp, ignore: &regexp::Regexp, hide: &regexp::Regexp, show: &regexp::Regexp) -> (boolean, boolean, boolean, boolean) {
    let mutable fm: boolean = false
    let mutable im: boolean = false
    let mutable hm: boolean = false
    let mutable hnm: boolean = false
    if focus == nil and ignore == nil and hide == nil and show == nil {
        fm = true
        return (fm, im, hm, hnm)
    }
    let mutable focus_or_ignore = ({uint64: boolean})::new()
    let mutable hidden = ({uint64: boolean})::new()
    for l in p.location {
        if ignore != nil and l.matches_name(ignore) {
            im = true
            focus_or_ignore[l.id] = false
        } else if focus == nil or l.matches_name(focus) {
            fm = true
            focus_or_ignore[l.id] = true
        }
        if hide != nil and l.matches_name(hide) {
            hm = true
            l.line = l.unmatched_lines(hide)
            if l.line.length() == 0 {
                hidden[l.id] = true
            }
        }
        if show != nil {
            l.line = l.matched_lines(show)
            if l.line.length() == 0 {
                hidden[l.id] = true
            } else {
                hnm = true
            }
        }
    }
    let mutable s = ([&Sample])::with_capacity(p.sample.length())
    for sample in p.sample {
        if focused_and_not_ignored(sample.location, focus_or_ignore) {
            if hidden.length() > 0 {
                let mutable locs: [&Location] = nil
                for loc in sample.location {
                    if not hidden[loc.id] {
                        locs = locs.appending(loc)
                    }
                }
                if locs.length() == 0 {
                    continue
                }
                sample.location = locs
            }
            s = s.appending(sample)
        }
    }
    p.sample = s
    return (fm, im, hm, hnm)
}

// Profile.show_from drops all stack frames above the highest matching frame and returns
// whether a match was found. If showFrom is nil it returns false and does not
// modify the profile.
// Example: consider a sample with frames [A, B, C, B], where A is the root.
// ShowFrom(nil) returns false and has frames [A, B, C, B].
// ShowFrom(A) returns true and has frames [A, B, C, B].
// ShowFrom(B) returns true and has frames [B, C, B].
// ShowFrom(C) returns true and has frames [C, B].
// ShowFrom(D) returns false and drops the sample because no frames remain.
export function (mutable p: &Profile).show_from(show_from: &regexp::Regexp) -> boolean {
    let mutable matched: boolean = false
    if show_from == nil {
        return false
    }
    let mutable show_from_locs = ({uint64: boolean})::new()
    for loc in p.location {
        if filter_show_from_location(loc, show_from) {
            show_from_locs[loc.id] = true
            matched = true
        }
    }
    let mutable s = ([&Sample])::with_capacity(p.sample.length())
    for sample in p.sample {
        {
            let mutable i = sample.location.length() - 1
            while i >= 0 {
                if show_from_locs[sample.location[i].id] {
                    sample.location = sample.location[..<i + 1]
                    s = s.appending(sample)
                    break
                }
                i -= 1
            }
        }
    }
    p.sample = s
    return matched
}

// filter_show_from_location tests a showFrom regex against a location, removes
// lines after the last match and returns whether a match was found. If the
// mapping is matched, then all lines are kept.
function filter_show_from_location(mutable loc: &Location, mutable show_from: &regexp::Regexp) -> boolean {
    {
        let m = loc.mapping
        if m != nil and show_from.match_string(m.file) {
            return true
        }
    }
    {
        let i = loc.last_matched_line_index(show_from)
        if i >= 0 {
            loc.line = loc.line[..<i + 1]
            return true
        }
    }
    return false
}

// Location.last_matched_line_index returns the index of the last line that matches a regex,
// or -1 if no match is found.
function (loc: &Location).last_matched_line_index(mutable re: &regexp::Regexp) -> integer {
    {
        let mutable i = loc.line.length() - 1
        while i >= 0 {
            {
                let fn = loc.line[i].function
                if fn != nil {
                    if re.match_string(fn.name) or re.match_string(fn.filename) {
                        return i
                    }
                }
            }
            i -= 1
        }
    }
    return -1
}

// Profile.filter_tags_by_name filters the tags in a profile and only keeps
// tags that match show and not hide.
export function (p: &Profile).filter_tags_by_name(mutable show: &regexp::Regexp, mutable hide: &regexp::Regexp) -> (boolean, boolean) {
    let mutable sm: boolean = false
    let mutable hm: boolean = false
    let match_remove = function(name: string) -> boolean {
        let match_show = show == nil or show.match_string(name)
        let match_hide = hide != nil and hide.match_string(name)
        if match_show {
            sm = true
        }
        if match_hide {
            hm = true
        }
        return not match_show or match_hide
    }
    for s in p.sample {
        for lab in s.label.keys() {
            if match_remove(lab) {
                s.label.remove(lab)
            }
        }
        for lab in s.num_label.keys() {
            if match_remove(lab) {
                s.num_label.remove(lab)
            }
        }
    }
    return (sm, hm)
}

// Location.matches_name returns whether the location matches the regular
// expression. It checks any available function names, file names, and
// mapping object filename.
function (loc: &Location).matches_name(mutable re: &regexp::Regexp) -> boolean {
    for ln in loc.line {
        {
            let fn = ln.function
            if fn != nil {
                if re.match_string(fn.name) or re.match_string(fn.filename) {
                    return true
                }
            }
        }
    }
    {
        let m = loc.mapping
        if m != nil and re.match_string(m.file) {
            return true
        }
    }
    return false
}

// Location.unmatched_lines returns the lines in the location that do not match
// the regular expression.
function (loc: &Location).unmatched_lines(mutable re: &regexp::Regexp) -> [Line] {
    {
        let m = loc.mapping
        if m != nil and re.match_string(m.file) {
            return nil
        }
    }
    let mutable lines: [Line] = nil
    for ln in loc.line {
        {
            let fn = ln.function
            if fn != nil {
                if re.match_string(fn.name) or re.match_string(fn.filename) {
                    continue
                }
            }
        }
        lines = lines.appending(ln)
    }
    return lines
}

// Location.matched_lines returns the lines in the location that match
// the regular expression.
function (loc: &Location).matched_lines(mutable re: &regexp::Regexp) -> [Line] {
    {
        let m = loc.mapping
        if m != nil and re.match_string(m.file) {
            return loc.line
        }
    }
    let mutable lines: [Line] = nil
    for ln in loc.line {
        {
            let fn = ln.function
            if fn != nil {
                if not re.match_string(fn.name) and not re.match_string(fn.filename) {
                    continue
                }
            }
        }
        lines = lines.appending(ln)
    }
    return lines
}

// focused_and_not_ignored looks up a slice of ids against a map of
// focused/ignored locations. The map only contains locations that are
// explicitly focused or ignored. Returns whether there is at least
// one focused location but no ignored locations.
function focused_and_not_ignored(locs: [&Location], m: {uint64: boolean}) -> boolean {
    let mutable f: boolean = false
    for loc in locs {
        {
            let (focus, focus_or_ignore) = m[loc.id]
            if focus_or_ignore {
                if focus {
                    f = true
                } else {
                    return false
                }
            }
        }
    }
    return f
}

// TagMatch selects tags for filtering
export type TagMatch = (&Sample) -> boolean

// Profile.filter_samples_by_tag removes all samples from the profile, except
// those that match focus and do not match the ignore regular
// expression.
export function (mutable p: &Profile).filter_samples_by_tag(focus: TagMatch, ignore: TagMatch) -> (boolean, boolean) {
    let mutable fm: boolean = false
    let mutable im: boolean = false
    let mutable samples = ([&Sample])::with_capacity(p.sample.length())
    for s in p.sample {
        let mutable focused = true
        let mutable ignored = false
        if focus != nil {
            focused = focus(s)
        }
        if ignore != nil {
            ignored = ignore(s)
        }
        fm = fm or focused
        im = im or ignored
        if focused and not ignored {
            samples = samples.appending(s)
        }
    }
    p.sample = samples
    return (fm, im)
}
