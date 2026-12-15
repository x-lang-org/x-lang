// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Goroutine-related profiles.

// X 0.0.1 — src/cmd/trace/goroutines.x
module main

import cmp
import fmt
import html.template
import internal.trace
import internal.trace.traceviewer
import log
import net.http
import slices
import sort
import strings
import time

// goroutines_handler_func returns a HandlerFunc that serves list of task groups.
export function goroutines_handler_func(summaries: {trace::GoID: &trace::GoroutineSummary}) -> http::HandlerFunc {
    return function(w: http::ResponseWriter, r: &http::Request) {
        // GoroutineGroup describes a group of tasks grouped by name.
        struct GoroutineGroup {
            export name: string,
            export n: integer,
            export exec_time: time::Duration,
        }
        let mutable groups_by_name = ({string: GoroutineGroup})::new()
        for summary in summaries.values() {
            let mutable group = groups_by_name[summary.name]
            group.name = summary.name
            group.n += 1
            group.exec_time += summary.goroutine_exec_stats.exec_time
            groups_by_name[summary.name] = group
        }
        let mutable groups: [GoroutineGroup] = nil
        for group in groups_by_name.values() {
            groups = groups.appending(group)
        }
        slices::sort_func(groups, function(a: GoroutineGroup, b: GoroutineGroup) -> integer {
            return cmp::compare(b.exec_time, a.exec_time)
        })
        w.header().set("Content-Type", "text/html;charset=utf-8")
        {
            let err = templ_goroutines.execute(w, groups)
            if err != nil {
                log::printf("failed to execute template: %v", err)
                return
            }
        }
    }
}

let mutable templ_goroutines = template::must(template::new("").parse("\n<html>\n<style>" + traceviewer::COMMON_STYLE + "\ntable {\n  border-collapse: collapse;\n}\ntd,\nth {\n  border: 1px solid black;\n  padding-left: 8px;\n  padding-right: 8px;\n  padding-top: 4px;\n  padding-bottom: 4px;\n}\n</style>\n<body>\n<h1>Goroutines</h1>\nBelow is a table of all goroutines in the trace grouped by start location and sorted by the total execution time of the group.<br>\n<br>\nClick a start location to view more details about that group.<br>\n<br>\n<table>\n  <tr>\n    <th>Start location</th>\n\t<th>Count</th>\n\t<th>Total execution time</th>\n  </tr>\n{{range $}}\n  <tr>\n    <td><code><a href=\"/goroutine?name={{.Name}}\">{{or .Name \"(Inactive, no stack trace sampled)\"}}</a></code></td>\n\t<td>{{.N}}</td>\n\t<td>{{.ExecTime}}</td>\n  </tr>\n{{end}}\n</table>\n</body>\n</html>\n"))

// goroutine_handler creates a handler that serves information about
// tasks in a particular group.
export function goroutine_handler(summaries: {trace::GoID: &trace::GoroutineSummary}) -> http::HandlerFunc {
    return function(w: http::ResponseWriter, mutable r: &http::Request) {
        let goroutine_name = r.form_value("name")
        let mutable goroutines: [Goroutine_goroutines_0] = nil
        let mutable name: string = ""
        let mutable total_exec_time: time::Duration = 0
        let mutable exec_time: time::Duration = 0
        let mutable max_total_time: time::Duration = 0
        let mutable valid_non_overlapping_stats = ({string: struct {}})::new()
        let mutable valid_range_stats = ({string: struct {}})::new()
        for summary in summaries.values() {
            total_exec_time += summary.goroutine_exec_stats.exec_time
            if summary.name != goroutine_name {
                continue
            }
            let non_overlapping_stats = summary.goroutine_exec_stats.non_overlapping_stats()
            for name in non_overlapping_stats.keys() {
                valid_non_overlapping_stats[name] = struct {}
            }
            let mutable total_range_time: time::Duration = 0
            for (name, dt) in summary.goroutine_exec_stats.range_time {
                valid_range_stats[name] = struct {}
                total_range_time += dt
            }
            goroutines = goroutines.appending(Goroutine_goroutines_0 { goroutine_summary: summary, non_overlapping_stats: non_overlapping_stats, has_range_time: total_range_time != 0 })
            name = summary.name
            exec_time += summary.goroutine_exec_stats.exec_time
            if max_total_time < summary.goroutine_exec_stats.total_time {
                max_total_time = summary.goroutine_exec_stats.total_time
            }
        }
        let mutable exec_time_percent = ""
        if total_exec_time > 0 {
            exec_time_percent = fmt::sprintf("%.2f%%", (exec_time as float) / (total_exec_time as float) * 100)
        }
        let sort_by = r.form_value("sortby")
        {
            let (_, ok) = valid_non_overlapping_stats[sort_by]
            if ok {
                slices::sort_func(goroutines, function(a: Goroutine_goroutines_0, b: Goroutine_goroutines_0) -> integer {
                    return cmp::compare(b.non_overlapping_stats[sort_by], a.non_overlapping_stats[sort_by])
                })
            } else {
                slices::sort_func(goroutines, function(a: Goroutine_goroutines_0, b: Goroutine_goroutines_0) -> integer {
                    return cmp::compare(b.goroutine_summary.goroutine_exec_stats.total_time, a.goroutine_summary.goroutine_exec_stats.total_time)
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
        let err = templ_goroutine.execute(w, struct { export name: string, export n: integer, export exec_time_percent: string, export max_total: time::Duration, export goroutines: [Goroutine_goroutines_0], export non_overlapping_stats: [string], export range_stats: [string] } {
            name: name,
            n: goroutines.length(),
            exec_time_percent: exec_time_percent,
            max_total: max_total_time,
            goroutines: goroutines,
            non_overlapping_stats: all_non_overlapping_stats,
            range_stats: all_range_stats,
        })
        if err != nil {
            http::error_val(w, fmt::sprintf("failed to execute template: %v", err), http::STATUS_INTERNAL_SERVER_ERROR)
            return
        }
    }
}

function stat2_color(stat_name: string) -> string {
    let mutable color = "#636363"
    if strings::has_prefix(stat_name, "Block time") {
        color = "#d01c8b"
    }
    when stat_name is {
        "Sched wait time" => {
            color = "#2c7bb6"
        }
        "Syscall execution time" => {
            color = "#7b3294"
        }
        "Execution time" => {
            color = "#d7191c"
        }
    }
    return color
}

let mutable templ_goroutine = template::must(template::new("").funcs({
    "percent": function(dividend: time::Duration, divisor: time::Duration) -> template::HTML {
        if divisor == 0 {
            return ""
        }
        return fmt::sprintf("(%.1f%%)", (dividend as float) / (divisor as float) * 100) as template::HTML
    },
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
}).parse("\n<!DOCTYPE html>\n<title>Goroutines: {{.Name}}</title>\n<style>" + traceviewer::COMMON_STYLE + "\nth {\n  background-color: #050505;\n  color: #fff;\n}\nth.link {\n  cursor: pointer;\n}\ntable {\n  border-collapse: collapse;\n}\ntd,\nth {\n  padding-left: 8px;\n  padding-right: 8px;\n  padding-top: 4px;\n  padding-bottom: 4px;\n}\n.details tr:hover {\n  background-color: #f2f2f2;\n}\n.details td {\n  text-align: right;\n  border: 1px solid black;\n}\n.details td.id {\n  text-align: left;\n}\n.stacked-bar-graph {\n  width: 300px;\n  height: 10px;\n  color: #414042;\n  white-space: nowrap;\n  font-size: 5px;\n}\n.stacked-bar-graph span {\n  display: inline-block;\n  width: 100%;\n  height: 100%;\n  box-sizing: border-box;\n  float: left;\n  padding: 0;\n}\n</style>\n\n<script>\nfunction reloadTable(key, value) {\n  let params = new URLSearchParams(window.location.search);\n  params.set(key, value);\n  window.location.search = params.toString();\n}\n</script>\n\n<h1>Goroutines</h1>\n\nTable of contents\n<ul>\n\t<li><a href=\"#summary\">Summary</a></li>\n\t<li><a href=\"#breakdown\">Breakdown</a></li>\n\t<li><a href=\"#ranges\">Special ranges</a></li>\n</ul>\n\n<h3 id=\"summary\">Summary</h3>\n\n<table class=\"summary\">\n\t<tr>\n\t\t<td>Goroutine start location:</td>\n\t\t<td><code>{{.Name}}</code></td>\n\t</tr>\n\t<tr>\n\t\t<td>Count:</td>\n\t\t<td>{{.N}}</td>\n\t</tr>\n\t<tr>\n\t\t<td>Execution Time:</td>\n\t\t<td>{{.ExecTimePercent}} of total program execution time </td>\n\t</tr>\n\t<tr>\n\t\t<td>Network wait profile:</td>\n\t\t<td> <a href=\"/io?name={{.Name}}\">graph</a> <a href=\"/io?name={{.Name}}&raw=1\" download=\"io.profile\">(download)</a></td>\n\t</tr>\n\t<tr>\n\t\t<td>Sync block profile:</td>\n\t\t<td> <a href=\"/block?name={{.Name}}\">graph</a> <a href=\"/block?name={{.Name}}&raw=1\" download=\"block.profile\">(download)</a></td>\n\t</tr>\n\t<tr>\n\t\t<td>Syscall profile:</td>\n\t\t<td> <a href=\"/syscall?name={{.Name}}\">graph</a> <a href=\"/syscall?name={{.Name}}&raw=1\" download=\"syscall.profile\">(download)</a></td>\n\t\t</tr>\n\t<tr>\n\t\t<td>Scheduler wait profile:</td>\n\t\t<td> <a href=\"/sched?name={{.Name}}\">graph</a> <a href=\"/sched?name={{.Name}}&raw=1\" download=\"sched.profile\">(download)</a></td>\n\t</tr>\n</table>\n\n<h3 id=\"breakdown\">Breakdown</h3>\n\nThe table below breaks down where each goroutine is spent its time during the\ntraced period.\nAll of the columns except total time are non-overlapping.\n<br>\n<br>\n\n<table class=\"details\">\n<tr>\n<th> Goroutine</th>\n<th class=\"link\" onclick=\"reloadTable('sortby', 'Total time')\"> Total</th>\n<th></th>\n{{range $.NonOverlappingStats}}\n<th class=\"link\" onclick=\"reloadTable('sortby', '{{.}}')\" {{headerStyle .}}> {{.}}</th>\n{{end}}\n</tr>\n{{range .Goroutines}}\n\t<tr>\n\t\t<td> <a href=\"/trace?goid={{.ID}}\">{{.ID}}</a> </td>\n\t\t<td> {{ .TotalTime.String }} </td>\n\t\t<td>\n\t\t\t<div class=\"stacked-bar-graph\">\n\t\t\t{{$Goroutine := .}}\n\t\t\t{{range $.NonOverlappingStats}}\n\t\t\t\t{{$Time := index $Goroutine.NonOverlappingStats .}}\n\t\t\t\t{{if $Time}}\n\t\t\t\t\t<span {{barStyle . $Time $.MaxTotal}}>&nbsp;</span>\n\t\t\t\t{{end}}\n\t\t\t{{end}}\n\t\t\t</div>\n\t\t</td>\n\t\t{{$Goroutine := .}}\n\t\t{{range $.NonOverlappingStats}}\n\t\t\t{{$Time := index $Goroutine.NonOverlappingStats .}}\n\t\t\t<td> {{$Time.String}}</td>\n\t\t{{end}}\n\t</tr>\n{{end}}\n</table>\n\n<h3 id=\"ranges\">Special ranges</h3>\n\nThe table below describes how much of the traced period each goroutine spent in\ncertain special time ranges.\nIf a goroutine has spent no time in any special time ranges, it is excluded from\nthe table.\nFor example, how much time it spent helping the GC. Note that these times do\noverlap with the times from the first table.\nIn general the goroutine may not be executing in these special time ranges.\nFor example, it may have blocked while trying to help the GC.\nThis must be taken into account when interpreting the data.\n<br>\n<br>\n\n<table class=\"details\">\n<tr>\n<th> Goroutine</th>\n<th> Total</th>\n{{range $.RangeStats}}\n<th {{headerStyle .}}> {{.}}</th>\n{{end}}\n</tr>\n{{range .Goroutines}}\n\t{{if .HasRangeTime}}\n\t\t<tr>\n\t\t\t<td> <a href=\"/trace?goid={{.ID}}\">{{.ID}}</a> </td>\n\t\t\t<td> {{ .TotalTime.String }} </td>\n\t\t\t{{$Goroutine := .}}\n\t\t\t{{range $.RangeStats}}\n\t\t\t\t{{$Time := index $Goroutine.RangeTime .}}\n\t\t\t\t<td> {{$Time.String}}</td>\n\t\t\t{{end}}\n\t\t</tr>\n\t{{end}}\n{{end}}\n</table>\n"))

struct Goroutine_goroutines_0 {
    export goroutine_summary: &trace::GoroutineSummary,
    export non_overlapping_stats: {string: time::Duration},
    export has_range_time: boolean,
}

export function (self_recv: Goroutine_goroutines_0).unknown_time() -> time::Duration {
    return self_recv.goroutine_summary.goroutine_exec_stats.unknown_time()
}
