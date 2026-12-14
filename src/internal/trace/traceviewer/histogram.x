// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/traceviewer/histogram.go
module traceviewer

import fmt
import html.template
import math
import strings
import time

// TimeHistogram is an high-dynamic-range histogram for durations.
export struct TimeHistogram {
    export count: integer,
    export buckets: [integer],
    export min_bucket: integer,
    export max_bucket: integer,
}

// Five buckets for every power of 10.
let log_div = math::log(math::pow(10, 1.0 / 5))

// TimeHistogram.add adds a single sample to the histogram.
export function (mutable h: &TimeHistogram).add(d: time::Duration) {
    let mutable bucket: integer = 0
    if d > 0 {
        bucket = (math::log(d as float) / log_div) as integer
    }
    if h.buckets.length() <= bucket {
        h.buckets = h.buckets.extend(([integer])::with_length(bucket - h.buckets.length() + 1))
        h.buckets = h.buckets[..<h.buckets.capacity()]
    }
    h.buckets[bucket] += 1
    if bucket < h.min_bucket or h.max_bucket == 0 {
        h.min_bucket = bucket
    }
    if bucket > h.max_bucket {
        h.max_bucket = bucket
    }
    h.count += 1
}

// TimeHistogram.bucket_min returns the minimum duration value for a provided bucket.
export function (h: &TimeHistogram).bucket_min(bucket: integer) -> time::Duration {
    return math::exp((bucket as float) * log_div) as time::Duration
}

// TimeHistogram.to_html renders the histogram as HTML.
export function (mutable h: &TimeHistogram).to_html(urlmaker: (time::Duration, time::Duration) -> string) -> template::HTML {
    if h == nil or h.count == 0 {
        return "" as template::HTML
    }
    const BAR_WIDTH = 400
    let mutable max_count = 0
    for count in h.buckets {
        if count > max_count {
            max_count = count
        }
    }
    let mutable w = &strings::Builder {}
    fmt::fprintf(w, "<table>")
    {
        let mutable i = h.min_bucket
        while i <= h.max_bucket {
            if h.buckets[i] > 0 {
                fmt::fprintf(w, "<tr><td class=\"histoTime\" align=\"right\"><a href=%s>%s</a></td>", urlmaker(h.bucket_min(i), h.bucket_min(i + 1)), h.bucket_min(i))
            } else {
                fmt::fprintf(w, "<tr><td class=\"histoTime\" align=\"right\">%s</td>", h.bucket_min(i))
            }
            let width = h.buckets[i] * BAR_WIDTH / max_count
            fmt::fprintf(w, "<td><div style=\"width:%dpx;background:blue;position:relative\">&nbsp;</div></td>", width)
            fmt::fprintf(w, "<td align=\"right\"><div style=\"position:relative\">%d</div></td>", h.buckets[i])
            fmt::fprintf(w, "</tr>\n")
            i += 1
        }
    }
    fmt::fprintf(w, "<tr><td align=\"right\">%s</td></tr>", h.bucket_min(h.max_bucket + 1))
    fmt::fprintf(w, "</table>")
    return w.string() as template::HTML
}
