// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Implements methods to filter samples from profiles.

// Translated from go1.27.5 src/internal/profile/filter.go
module profile

// TagMatch selects tags for filtering
export type TagMatch = (string, string, int64) -> boolean

// Profile.filter_samples_by_tag removes all samples from the profile, except
// those that match focus and do not match the ignore regular
// expression.
export function (mutable p: &Profile).filter_samples_by_tag(focus: TagMatch, ignore: TagMatch) -> (boolean, boolean) {
    let mutable fm: boolean = false
    let mutable im: boolean = false
    let mutable samples = ([&Sample])::with_capacity(p.sample.length())
    for s in p.sample {
        let (focused, ignored) = focused_sample(s, focus, ignore)
        fm = fm or focused
        im = im or ignored
        if focused and not ignored {
            samples = samples.appending(s)
        }
    }
    p.sample = samples
    return (fm, im)
}

// focused_sample checks a sample against focus and ignore regexps.
// Returns whether the focus/ignore regexps match any tags.
function focused_sample(s: &Sample, focus: TagMatch, ignore: TagMatch) -> (boolean, boolean) {
    let mutable fm: boolean = false
    let mutable im: boolean = false
    fm = focus == nil
    for (key, vals) in s.label {
        for val in vals {
            if ignore != nil and ignore(key, val, 0) {
                im = true
            }
            if not fm and focus(key, val, 0) {
                fm = true
            }
        }
    }
    for (key, vals) in s.num_label {
        for val in vals {
            if ignore != nil and ignore(key, "", val) {
                im = true
            }
            if not fm and focus(key, "", val) {
                fm = true
            }
        }
    }
    return (fm, im)
}
