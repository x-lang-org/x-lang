// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/trace/regions.x
module main

import cmp
import fmt
import html.template
import internal.trace
import internal.trace.traceviewer
import net.http
import net.url
import slices
import sort
import strconv
import strings
import time

// user_regions_handler_func returns a HandlerFunc that reports all regions found in the trace.
export function user_regions_handler_func(t: &ParsedTrace) -> http::HandlerFunc {
    return function(w: http::ResponseWriter, r: &http::Request) {
        let mutable summary = ({RegionFingerprint: RegionStats})::new()
        for g in t.summary.goroutines.values() {
            for r in g.regions {
                let id = fingerprint_region(r)
                let (mutable stats, ok) = summary[id]
                if not ok {
                    stats.region_fingerprint = id
                }
                stats.add(t, r)
                summary[id] = stats
            }
        }
        let mutable user_regions = ([RegionStats])::with_capacity(summary.length())
        for stats in summary.values() {
            user_regions = user_regions.appending(stats)
        }
        slices::sort_func(user_regions, function(a: RegionStats, b: RegionStats) -> integer {
            {
                let c = cmp::compare(a.region_fingerprint.type, b.region_fingerprint.type)
                if c != 0 {
                    return c
                }
            }
            return cmp::compare(a.region_fingerprint.frame.pc, b.region_fingerprint.frame.pc)
        })
        let err = templ_user_region_types.execute(w, user_regions)
        if err != nil {
            http::error_val(w, fmt::sprintf("failed to execute template: %v", err), http::STATUS_INTERNAL_SERVER_ERROR)
            return
        }
    }
}

// RegionFingerprint is a way to categorize regions that goes just one step beyond the region's Type
// by including the top stack frame.
struct RegionFingerprint {
    export frame: trace::StackFrame,
    export type: string,
}

function fingerprint_region(r: &trace::UserRegionSummary) -> RegionFingerprint {
    return RegionFingerprint { frame: region_top_stack_frame(r), type: r.name }
}

function region_top_stack_frame(r: &trace::UserRegionSummary) -> trace::StackFrame {
    let mutable frame = trace::StackFrame {}
    if r.start != nil and r.start.stack() != trace::no_stack {
        for f in r.start.stack().frames() {
            frame = f
        }
    }
    return frame
}

struct RegionStats {
    export region_fingerprint: RegionFingerprint,
    export histogram: traceviewer::TimeHistogram,
}

export function (s: &RegionStats).user_region_url() -> (time::Duration, time::Duration) -> string {
    return function(min: time::Duration, max: time::Duration) -> string {
        return fmt::sprintf("/userregion?type=%s&pc=%x&latmin=%v&latmax=%v", template::url_query_escaper(s.region_fingerprint.type), s.region_fingerprint.frame.pc, template::url_query_escaper(min), template::url_query_escaper(max))
    }
}

function (mutable s: &RegionStats).add(t: &ParsedTrace, region: &trace::UserRegionSummary) {
    s.histogram.add(region_interval(t, region).duration())
}

let mutable templ_user_region_types = template::must(template::new("").parse("\n<!DOCTYPE html>\n<title>Regions</title>\n<style>" + traceviewer::COMMON_STYLE + "\n.histoTime {\n  width: 20%;\n  white-space:nowrap;\n}\nth {\n  background-color: #050505;\n  color: #fff;\n}\ntable {\n  border-collapse: collapse;\n}\ntd,\nth {\n  padding-left: 8px;\n  padding-right: 8px;\n  padding-top: 4px;\n  padding-bottom: 4px;\n}\n</style>\n<body>\n<h1>Regions</h1>\n\nBelow is a table containing a summary of all the user-defined regions in the trace.\nRegions are grouped by the region type and the point at which the region started.\nThe rightmost column of the table contains a latency histogram for each region group.\nNote that this histogram only counts regions that began and ended within the traced\nperiod.\nHowever, the \"Count\" column includes all regions, including those that only started\nor ended during the traced period.\nRegions that were active through the trace period were not recorded, and so are not\naccounted for at all.\nClick on the links to explore a breakdown of time spent for each region by goroutine\nand user-defined task.\n<br>\n<br>\n\n<table border=\"1\" sortable=\"1\">\n<tr>\n<th>Region type</th>\n<th>Count</th>\n<th>Duration distribution (complete tasks)</th>\n</tr>\n{{range $}}\n  <tr>\n    <td><pre>{{printf \"%q\" .Type}}<br>{{.Frame.Func}} @ {{printf \"0x%x\" .Frame.PC}}<br>{{.Frame.File}}:{{.Frame.Line}}</pre></td>\n    <td><a href=\"/userregion?type={{.Type}}&pc={{.Frame.PC | printf \"%x\"}}\">{{.Histogram.Count}}</a></td>\n    <td>{{.Histogram.ToHTML (.UserRegionURL)}}</td>\n  </tr>\n{{end}}\n</table>\n</body>\n</html>\n"))

// user_region_handler_func returns a HandlerFunc that presents the details of the selected regions.
export function user_region_handler_func(t: &ParsedTrace) -> http::HandlerFunc {
    return function(w: http::ResponseWriter, mutable r: &http::Request) {
        let (mutable filter, mutable err) = new_region_filter(r)
        if err != nil {
            http::error_val(w, err.error(), http::STATUS_BAD_REQUEST)
            return
        }
        let mutable regions: [Region_regions_0] = nil
        let mutable max_total: time::Duration = 0
        let mutable valid_non_overlapping_stats = ({string: struct {}})::new()
        let mutable valid_range_stats = ({string: struct {}})::new()
        for g in t.summary.goroutines.values() {
            for r in g.regions {
                if not filter.match(t, r) {
                    continue
                }
                let non_overlapping_stats = r.goroutine_exec_stats.non_overlapping_stats()
                for name in non_overlapping_stats.keys() {
                    valid_non_overlapping_stats[name] = struct {}
                }
                let mutable total_range_time: time::Duration = 0
                for (name, dt) in r.goroutine_exec_stats.range_time {
                    valid_range_stats[name] = struct {}
                    total_range_time += dt
                }
                regions = regions.appending(Region_regions_0 {
                    user_region_summary: r,
                    goroutine: g.id,
                    non_overlapping_stats: non_overlapping_stats,
                    has_range_time: total_range_time != 0,
                })
                if max_total < r.goroutine_exec_stats.total_time {
                    max_total = r.goroutine_exec_stats.total_time
                }
            }
        }
        let sort_by = r.form_value("sortby")
        {
            let (_, ok) = valid_non_overlapping_stats[sort_by]
            if ok {
                slices::sort_func(regions, function(a: Region_regions_0, b: Region_regions_0) -> integer {
                    return cmp::compare(b.non_overlapping_stats[sort_by], a.non_overlapping_stats[sort_by])
                })
            } else {
                slices::sort_func(regions, function(a: Region_regions_0, b: Region_regions_0) -> integer {
                    return cmp::compare(b.user_region_summary.goroutine_exec_stats.total_time, a.user_region_summary.goroutine_exec_stats.total_time)
                })
            }
        }
        let mutable all_non_overlapping_stats = ([string])::with_capacity(valid_non_overlapping_stats.length())
        for name in valid_non_overlapping_stats.keys() {
            all_non_overlapping_stats = all_non_overlapping_stats.appending(name)
        }
        slices::sort_func(all_non_overlapping_stats, function(a: string, b: string) -> integer {
            if a == b {
                return 0
            }
            if a == "Execution time" {
                return -1
            }
            if b == "Execution time" {
                return 1
            }
            return cmp::compare(a, b)
        })
        let mutable all_range_stats = ([string])::with_capacity(valid_range_stats.length())
        for name in valid_range_stats.keys() {
            all_range_stats = all_range_stats.appending(name)
        }
        sort::strings(all_range_stats)
        err = templ_user_region_type.execute(w, struct { export max_total: time::Duration, export regions: [Region_regions_0], export name: string, export filter: &RegionFilter, export non_overlapping_stats: [string], export range_stats: [string] } {
            max_total: max_total,
            regions: regions,
            name: filter.name,
            filter: filter,
            non_overlapping_stats: all_non_overlapping_stats,
            range_stats: all_range_stats,
        })
        if err != nil {
            http::error_val(w, fmt::sprintf("failed to execute template: %v", err), http::STATUS_INTERNAL_SERVER_ERROR)
            return
        }
    }
}

let mutable templ_user_region_type = template::must(template::new("").funcs({
    "headerStyle": function(stat_name: string) -> template::HTMLAttr {
        return fmt::sprintf("style=\"background-color: %s;\"", stat2_color(stat_name)) as template::HTMLAttr
    },
    "barStyle": function(stat_name: string, dividend: time::Duration, divisor: time::Duration) -> template::HTMLAttr {
        let mutable width = "0"
        if divisor != 0 {
            width = fmt::sprintf("%.2f%%", (dividend as float) / (divisor as float) * 100)
        }
        return fmt::sprintf("style=\"width: %s; background-color: %s;\"", width, stat2_color(stat_name)) as template::HTMLAttr
    },
    "filterParams": function(f: &RegionFilter) -> template::URL {
        return f.params.encode() as template::URL
    },
}).parse("\n<!DOCTYPE html>\n<title>Regions: {{.Name}}</title>\n<style>" + traceviewer::COMMON_STYLE + "\nth {\n  background-color: #050505;\n  color: #fff;\n}\nth.link {\n  cursor: pointer;\n}\ntable {\n  border-collapse: collapse;\n}\ntd,\nth {\n  padding-left: 8px;\n  padding-right: 8px;\n  padding-top: 4px;\n  padding-bottom: 4px;\n}\n.details tr:hover {\n  background-color: #f2f2f2;\n}\n.details td {\n  text-align: right;\n  border: 1px solid #000;\n}\n.details td.id {\n  text-align: left;\n}\n.stacked-bar-graph {\n  width: 300px;\n  height: 10px;\n  color: #414042;\n  white-space: nowrap;\n  font-size: 5px;\n}\n.stacked-bar-graph span {\n  display: inline-block;\n  width: 100%;\n  height: 100%;\n  box-sizing: border-box;\n  float: left;\n  padding: 0;\n}\n</style>\n\n<script>\nfunction reloadTable(key, value) {\n  let params = new URLSearchParams(window.location.search);\n  params.set(key, value);\n  window.location.search = params.toString();\n}\n</script>\n\n<h1>Regions: {{.Name}}</h1>\n\nTable of contents\n<ul>\n\t<li><a href=\"#summary\">Summary</a></li>\n\t<li><a href=\"#breakdown\">Breakdown</a></li>\n\t<li><a href=\"#ranges\">Special ranges</a></li>\n</ul>\n\n<h3 id=\"summary\">Summary</h3>\n\n{{ with $p := filterParams .Filter}}\n<table class=\"summary\">\n\t<tr>\n\t\t<td>Network wait profile:</td>\n\t\t<td> <a href=\"/regionio?{{$p}}\">graph</a> <a href=\"/regionio?{{$p}}&raw=1\" download=\"io.profile\">(download)</a></td>\n\t</tr>\n\t<tr>\n\t\t<td>Sync block profile:</td>\n\t\t<td> <a href=\"/regionblock?{{$p}}\">graph</a> <a href=\"/regionblock?{{$p}}&raw=1\" download=\"block.profile\">(download)</a></td>\n\t</tr>\n\t<tr>\n\t\t<td>Syscall profile:</td>\n\t\t<td> <a href=\"/regionsyscall?{{$p}}\">graph</a> <a href=\"/regionsyscall?{{$p}}&raw=1\" download=\"syscall.profile\">(download)</a></td>\n\t</tr>\n\t<tr>\n\t\t<td>Scheduler wait profile:</td>\n\t\t<td> <a href=\"/regionsched?{{$p}}\">graph</a> <a href=\"/regionsched?{{$p}}&raw=1\" download=\"sched.profile\">(download)</a></td>\n\t</tr>\n</table>\n{{ end }}\n\n<h3 id=\"breakdown\">Breakdown</h3>\n\nThe table below breaks down where each goroutine is spent its time during the\ntraced period.\nAll of the columns except total time are non-overlapping.\n<br>\n<br>\n\n<table class=\"details\">\n<tr>\n<th> Goroutine </th>\n<th> Task </th>\n<th class=\"link\" onclick=\"reloadTable('sortby', 'Total time')\"> Total</th>\n<th></th>\n{{range $.NonOverlappingStats}}\n<th class=\"link\" onclick=\"reloadTable('sortby', '{{.}}')\" {{headerStyle .}}> {{.}}</th>\n{{end}}\n</tr>\n{{range .Regions}}\n\t<tr>\n\t\t<td> <a href=\"/trace?goid={{.Goroutine}}\">{{.Goroutine}}</a> </td>\n\t\t<td> {{if .TaskID}}<a href=\"/trace?focustask={{.TaskID}}\">{{.TaskID}}</a>{{end}} </td>\n\t\t<td> {{ .TotalTime.String }} </td>\n\t\t<td>\n\t\t\t<div class=\"stacked-bar-graph\">\n\t\t\t{{$Region := .}}\n\t\t\t{{range $.NonOverlappingStats}}\n\t\t\t\t{{$Time := index $Region.NonOverlappingStats .}}\n\t\t\t\t{{if $Time}}\n\t\t\t\t\t<span {{barStyle . $Time $.MaxTotal}}>&nbsp;</span>\n\t\t\t\t{{end}}\n\t\t\t{{end}}\n\t\t\t</div>\n\t\t</td>\n\t\t{{$Region := .}}\n\t\t{{range $.NonOverlappingStats}}\n\t\t\t{{$Time := index $Region.NonOverlappingStats .}}\n\t\t\t<td> {{$Time.String}}</td>\n\t\t{{end}}\n\t</tr>\n{{end}}\n</table>\n\n<h3 id=\"ranges\">Special ranges</h3>\n\nThe table below describes how much of the traced period each goroutine spent in\ncertain special time ranges.\nIf a goroutine has spent no time in any special time ranges, it is excluded from\nthe table.\nFor example, how much time it spent helping the GC. Note that these times do\noverlap with the times from the first table.\nIn general the goroutine may not be executing in these special time ranges.\nFor example, it may have blocked while trying to help the GC.\nThis must be taken into account when interpreting the data.\n<br>\n<br>\n\n<table class=\"details\">\n<tr>\n<th> Goroutine</th>\n<th> Task </th>\n<th> Total</th>\n{{range $.RangeStats}}\n<th {{headerStyle .}}> {{.}}</th>\n{{end}}\n</tr>\n{{range .Regions}}\n\t{{if .HasRangeTime}}\n\t\t<tr>\n\t\t\t<td> <a href=\"/trace?goid={{.Goroutine}}\">{{.Goroutine}}</a> </td>\n\t\t\t<td> {{if .TaskID}}<a href=\"/trace?focustask={{.TaskID}}\">{{.TaskID}}</a>{{end}} </td>\n\t\t\t<td> {{ .TotalTime.String }} </td>\n\t\t\t{{$Region := .}}\n\t\t\t{{range $.RangeStats}}\n\t\t\t\t{{$Time := index $Region.RangeTime .}}\n\t\t\t\t<td> {{$Time.String}}</td>\n\t\t\t{{end}}\n\t\t</tr>\n\t{{end}}\n{{end}}\n</table>\n"))

// RegionFilter represents a region filter specified by a user of cmd/trace.
struct RegionFilter {
    name: string,
    params: url::Values,
    cond: [(&ParsedTrace, &trace::UserRegionSummary) -> boolean],
}

// RegionFilter.match returns true if a region, described by its ID and summary, matches
// the filter.
function (f: &RegionFilter).match(t: &ParsedTrace, s: &trace::UserRegionSummary) -> boolean {
    for c in f.cond {
        if not c(t, s) {
            return false
        }
    }
    return true
}

// new_region_filter creates a new region filter from URL query variables.
function new_region_filter(mutable r: &http::Request) -> (&RegionFilter, Error) {
    {
        let err = r.parse_form()
        if err != nil {
            return (nil, err)
        }
    }
    let mutable name: [string] = nil
    let mutable conditions: [(&ParsedTrace, &trace::UserRegionSummary) -> boolean] = nil
    let filter_params = url::Values::new()
    let param = r.form
    {
        let (typ, ok) = param["type"]
        if ok and typ.length() > 0 {
            name = name.appending(fmt::sprintf("%q", typ[0]))
            conditions = conditions.appending(function(_: &ParsedTrace, r: &trace::UserRegionSummary) -> boolean {
                return r.name == typ[0]
            })
            filter_params.add("type", typ[0])
        }
    }
    {
        let (pc, err) = strconv::parse_uint(r.form_value("pc"), 16, 64)
        if err == nil {
            let enc_pc = fmt::sprintf("0x%x", pc)
            name = name.appending("@ " + enc_pc)
            conditions = conditions.appending(function(_: &ParsedTrace, r: &trace::UserRegionSummary) -> boolean {
                return region_top_stack_frame(r).pc == pc
            })
            filter_params.add("pc", enc_pc)
        }
    }
    {
        let (lat, err) = time::parse_duration(r.form_value("latmin"))
        if err == nil {
            name = name.appending(fmt::sprintf("(latency >= %s)", lat))
            conditions = conditions.appending(function(t: &ParsedTrace, r: &trace::UserRegionSummary) -> boolean {
                return region_interval(t, r).duration() >= lat
            })
            filter_params.add("latmin", lat.string())
        }
    }
    {
        let (lat, err) = time::parse_duration(r.form_value("latmax"))
        if err == nil {
            name = name.appending(fmt::sprintf("(latency <= %s)", lat))
            conditions = conditions.appending(function(t: &ParsedTrace, r: &trace::UserRegionSummary) -> boolean {
                return region_interval(t, r).duration() <= lat
            })
            filter_params.add("latmax", lat.string())
        }
    }
    return (&RegionFilter { name: strings::join(name, " "), cond: conditions, params: filter_params }, nil)
}

function region_interval(mutable t: &ParsedTrace, s: &trace::UserRegionSummary) -> Interval {
    let mutable i = Interval {}
    if s.start != nil {
        i.start = s.start.time()
    } else {
        i.start = t.start_time()
    }
    if s.end != nil {
        i.end = s.end.time()
    } else {
        i.end = t.end_time()
    }
    return i
}

// Collect all the regions with their tasks.
struct Region_regions_0 {
    export user_region_summary: &trace::UserRegionSummary,
    export goroutine: trace::GoID,
    export non_overlapping_stats: {string: time::Duration},
    export has_range_time: boolean,
}

export function (self_recv: Region_regions_0).unknown_time() -> time::Duration {
    return self_recv.user_region_summary.goroutine_exec_stats.unknown_time()
}
