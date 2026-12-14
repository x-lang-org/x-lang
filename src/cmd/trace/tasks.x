// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/trace/tasks.go
module main

import bytes
import cmp
import fmt
import html.template
import internal.trace
import internal.trace.traceviewer
import log
import net.http
import slices
import strings
import time

// user_tasks_handler_func returns a HandlerFunc that reports all tasks found in the trace.
export function user_tasks_handler_func(t: &ParsedTrace) -> http::HandlerFunc {
    return function(w: http::ResponseWriter, r: &http::Request) {
        let tasks = t.summary.tasks
        let mutable summary = ({string: TaskStats})::new()
        for task in tasks.values() {
            let (mutable stats, ok) = summary[task.name]
            if not ok {
                stats.type = task.name
            }
            stats.add(task)
            summary[task.name] = stats
        }
        let mutable user_tasks = ([TaskStats])::with_capacity(summary.length())
        for stats in summary.values() {
            user_tasks = user_tasks.appending(stats)
        }
        slices::sort_func(user_tasks, function(a: TaskStats, b: TaskStats) -> integer {
            return cmp::compare(a.type, b.type)
        })
        let err = templ_user_task_types.execute(w, user_tasks)
        if err != nil {
            http::error_val(w, fmt::sprintf("failed to execute template: %v", err), http::STATUS_INTERNAL_SERVER_ERROR)
            return
        }
    }
}

struct TaskStats {
    export type: string,
    export count: integer,
    export histogram: traceviewer::TimeHistogram,
}

export function (s: &TaskStats).user_task_url(complete: boolean) -> (time::Duration, time::Duration) -> string {
    return function(min: time::Duration, max: time::Duration) -> string {
        return fmt::sprintf("/usertask?type=%s&complete=%v&latmin=%v&latmax=%v", template::url_query_escaper(s.type), template::url_query_escaper(complete), template::url_query_escaper(min), template::url_query_escaper(max))
    }
}

function (mutable s: &TaskStats).add(mutable task: &trace::UserTaskSummary) {
    s.count += 1
    if task.complete() {
        s.histogram.add(task.end.time().sub(task.start.time()))
    }
}

let mutable templ_user_task_types = template::must(template::new("").parse("\n<!DOCTYPE html>\n<title>Tasks</title>\n<style>" + traceviewer::COMMON_STYLE + "\n.histoTime {\n  width: 20%;\n  white-space:nowrap;\n}\nth {\n  background-color: #050505;\n  color: #fff;\n}\ntable {\n  border-collapse: collapse;\n}\ntd,\nth {\n  padding-left: 8px;\n  padding-right: 8px;\n  padding-top: 4px;\n  padding-bottom: 4px;\n}\n</style>\n<body>\nSearch log text: <form action=\"/usertask\"><input name=\"logtext\" type=\"text\"><input type=\"submit\"></form><br>\n<table border=\"1\" sortable=\"1\">\n<tr>\n<th>Task type</th>\n<th>Count</th>\n<th>Duration distribution (complete tasks)</th>\n</tr>\n{{range $}}\n  <tr>\n    <td>{{.Type}}</td>\n    <td><a href=\"/usertask?type={{.Type}}\">{{.Count}}</a></td>\n    <td>{{.Histogram.ToHTML (.UserTaskURL true)}}</td>\n  </tr>\n{{end}}\n</table>\n</body>\n</html>\n"))

// user_task_handler_func returns a HandlerFunc that presents the details of the selected tasks.
export function user_task_handler_func(mutable t: &ParsedTrace) -> http::HandlerFunc {
    return function(w: http::ResponseWriter, r: &http::Request) {
        let (mutable filter, mutable err) = new_task_filter(r)
        if err != nil {
            http::error_val(w, err.error(), http::STATUS_BAD_REQUEST)
            return
        }
        struct Event {
            export when_string: string,
            export elapsed: time::Duration,
            export goroutine: trace::GoID,
            export what: string,
        }
        struct Task {
            export when_string: string,
            export id: trace::TaskID,
            export duration: time::Duration,
            export complete: boolean,
            export events: [Event],
            export start: time::Duration,
            export end: time::Duration,
            export gc_time: time::Duration,
        }
        let mutable tasks: [Task] = nil
        for summary in t.summary.tasks.values() {
            if not filter.match(t, summary) {
                continue
            }
            let mutable raw_events: [&trace::Event] = nil
            if summary.start != nil {
                raw_events = raw_events.appending(summary.start)
            }
            if summary.end != nil {
                raw_events = raw_events.appending(summary.end)
            }
            raw_events = raw_events.extend(summary.logs)
            for r in summary.regions {
                if r.start != nil {
                    raw_events = raw_events.appending(r.start)
                }
                if r.end != nil {
                    raw_events = raw_events.appending(r.end)
                }
            }
            slices::sort_stable_func(raw_events, function(a: &trace::Event, b: &trace::Event) -> integer {
                return cmp::compare(a.time(), b.time())
            })
            let mutable events: [Event] = nil
            let mutable last = t.start_time()
            for ev in raw_events {
                let what = describe_event(ev)
                if what == "" {
                    continue
                }
                let since_start = ev.time().sub(t.start_time())
                events = events.appending(Event {
                    when_string: fmt::sprintf("%2.9f", since_start.seconds()),
                    elapsed: ev.time().sub(last),
                    what: what,
                    goroutine: primary_goroutine(ev),
                })
                last = ev.time()
            }
            let task_span = task_interval(t, summary)
            let task_start = task_span.start.sub(t.start_time())
            tasks = tasks.appending(Task {
                when_string: fmt::sprintf("%2.9fs", task_start.seconds()),
                duration: task_span.duration(),
                id: summary.id,
                complete: summary.complete(),
                events: events,
                start: task_start,
                end: task_start + task_span.duration(),
            })
        }
        slices::sort_func(tasks, function(a: Task, b: Task) -> integer {
            return cmp::compare(a.duration, b.duration)
        })
        err = templ_user_task_type.execute(w, struct { export name: string, export tasks: [Task] } { name: filter.name, tasks: tasks })
        if err != nil {
            log::printf("failed to execute template: %v", err)
            http::error_val(w, fmt::sprintf("failed to execute template: %v", err), http::STATUS_INTERNAL_SERVER_ERROR)
            return
        }
    }
}

let mutable templ_user_task_type = template::must(template::new("userTask").funcs({ "elapsed": elapsed, "asMillisecond": as_millisecond, "trimSpace": strings::trim_space }).parse("\n<!DOCTYPE html>\n<title>Tasks: {{.Name}}</title>\n<style>" + traceviewer::COMMON_STYLE + "\nbody {\n  font-family: sans-serif;\n}\ntable#req-status td.family {\n  padding-right: 2em;\n}\ntable#req-status td.active {\n  padding-right: 1em;\n}\ntable#req-status td.empty {\n  color: #aaa;\n}\ntable#reqs {\n  margin-top: 1em;\n  border-collapse: collapse;\n}\ntable#reqs tr.first {\n  font-weight: bold;\n}\ntable#reqs td {\n  font-family: monospace;\n}\ntable#reqs td.when {\n  text-align: right;\n  white-space: nowrap;\n}\ntable#reqs td.elapsed {\n  padding: 0 0.5em;\n  text-align: right;\n  white-space: pre;\n  width: 10em;\n}\naddress {\n  font-size: smaller;\n  margin-top: 5em;\n}\n</style>\n<body>\n\n<h2>User Task: {{.Name}}</h2>\n\nSearch log text: <form onsubmit=\"window.location.search+='&logtext='+window.logtextinput.value; return false\">\n<input name=\"logtext\" id=\"logtextinput\" type=\"text\"><input type=\"submit\">\n</form><br>\n\n<table id=\"reqs\">\n\t<tr>\n\t\t<th>When</th>\n\t\t<th>Elapsed</th>\n\t\t<th>Goroutine</th>\n\t\t<th>Events</th>\n\t</tr>\n\t{{range $el := $.Tasks}}\n\t<tr class=\"first\">\n\t\t<td class=\"when\">{{$el.WhenString}}</td>\n\t\t<td class=\"elapsed\">{{$el.Duration}}</td>\n\t\t<td></td>\n\t\t<td>\n\t\t\t<a href=\"/trace?focustask={{$el.ID}}#{{asMillisecond $el.Start}}:{{asMillisecond $el.End}}\">Task {{$el.ID}}</a>\n\t\t\t<a href=\"/trace?taskid={{$el.ID}}#{{asMillisecond $el.Start}}:{{asMillisecond $el.End}}\">(goroutine view)</a>\n\t\t\t({{if .Complete}}complete{{else}}incomplete{{end}})\n\t\t</td>\n\t</tr>\n\t{{range $el.Events}}\n\t<tr>\n\t\t<td class=\"when\">{{.WhenString}}</td>\n\t\t<td class=\"elapsed\">{{elapsed .Elapsed}}</td>\n\t\t<td class=\"goid\">{{.Goroutine}}</td>\n\t\t<td>{{.What}}</td>\n\t</tr>\n\t{{end}}\n    {{end}}\n</body>\n</html>\n"))

// TaskFilter represents a task filter specified by a user of cmd/trace.
struct TaskFilter {
    name: string,
    cond: [(&ParsedTrace, &trace::UserTaskSummary) -> boolean],
}

// TaskFilter.match returns true if a task, described by its ID and summary, matches
// the filter.
function (f: &TaskFilter).match(t: &ParsedTrace, task: &trace::UserTaskSummary) -> boolean {
    if t == nil {
        return false
    }
    for c in f.cond {
        if not c(t, task) {
            return false
        }
    }
    return true
}

// new_task_filter creates a new task filter from URL query variables.
function new_task_filter(mutable r: &http::Request) -> (&TaskFilter, Error) {
    {
        let err = r.parse_form()
        if err != nil {
            return (nil, err)
        }
    }
    let mutable name: [string] = nil
    let mutable conditions: [(&ParsedTrace, &trace::UserTaskSummary) -> boolean] = nil
    let param = r.form
    {
        let (typ, ok) = param["type"]
        if ok and typ.length() > 0 {
            name = name.appending(fmt::sprintf("%q", typ[0]))
            conditions = conditions.appending(function(_: &ParsedTrace, task: &trace::UserTaskSummary) -> boolean {
                return task.name == typ[0]
            })
        }
    }
    {
        let complete = r.form_value("complete")
        if complete == "1" {
            name = name.appending("complete")
            conditions = conditions.appending(function(_: &ParsedTrace, mutable task: &trace::UserTaskSummary) -> boolean {
                return task.complete()
            })
        } else if complete == "0" {
            name = name.appending("incomplete")
            conditions = conditions.appending(function(_: &ParsedTrace, mutable task: &trace::UserTaskSummary) -> boolean {
                return not task.complete()
            })
        }
    }
    {
        let (lat, err) = time::parse_duration(r.form_value("latmin"))
        if err == nil {
            name = name.appending(fmt::sprintf("latency >= %s", lat))
            conditions = conditions.appending(function(t: &ParsedTrace, mutable task: &trace::UserTaskSummary) -> boolean {
                return task.complete() and task_interval(t, task).duration() >= lat
            })
        }
    }
    {
        let (lat, err) = time::parse_duration(r.form_value("latmax"))
        if err == nil {
            name = name.appending(fmt::sprintf("latency <= %s", lat))
            conditions = conditions.appending(function(t: &ParsedTrace, mutable task: &trace::UserTaskSummary) -> boolean {
                return task.complete() and task_interval(t, task).duration() <= lat
            })
        }
    }
    {
        let text = r.form_value("logtext")
        if text != "" {
            name = name.appending(fmt::sprintf("log contains %q", text))
            conditions = conditions.appending(function(_: &ParsedTrace, task: &trace::UserTaskSummary) -> boolean {
                return task_matches(task, text)
            })
        }
    }
    return (&TaskFilter { name: strings::join(name, ","), cond: conditions }, nil)
}

function task_interval(mutable t: &ParsedTrace, s: &trace::UserTaskSummary) -> Interval {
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

function task_matches(t: &trace::UserTaskSummary, text: string) -> boolean {
    let matches = function(s: string) -> boolean {
        return strings::contains(s, text)
    }
    if matches(t.name) {
        return true
    }
    for r in t.regions {
        if matches(r.name) {
            return true
        }
    }
    for ev in t.logs {
        let log = ev.log()
        if matches(log.category) {
            return true
        }
        if matches(log.message) {
            return true
        }
    }
    return false
}

function describe_event(ev: &trace::Event) -> string {
    when ev.kind() is {
        trace::EVENT_STATE_TRANSITION => {
            let st = ev.state_transition()
            if st.resource.kind != trace::RESOURCE_GOROUTINE {
                return ""
            }
            let (old, new) = st.goroutine()
            return fmt::sprintf("%s -> %s", old, new)
        }
        trace::EVENT_REGION_BEGIN => {
            return fmt::sprintf("region %q begin", ev.region().type)
        }
        trace::EVENT_REGION_END => {
            return fmt::sprintf("region %q end", ev.region().type)
        }
        trace::EVENT_TASK_BEGIN => {
            let t = ev.task()
            return fmt::sprintf("task %q (ID %d, parent %d) begin", t.type, t.id, t.parent)
        }
        trace::EVENT_TASK_END => {
            return "task end"
        }
        trace::EVENT_LOG => {
            let log = ev.log()
            if log.category == "" {
                return fmt::sprintf("log %q", log.message)
            }
            return fmt::sprintf("log (category: %s): %q", log.category, log.message)
        }
    }
    return ""
}

function primary_goroutine(ev: &trace::Event) -> trace::GoID {
    if ev.kind() != trace::EVENT_STATE_TRANSITION {
        return ev.goroutine()
    }
    let st = ev.state_transition()
    if st.resource.kind != trace::RESOURCE_GOROUTINE {
        return trace::NO_GOROUTINE
    }
    return st.resource.goroutine()
}

function elapsed(d: time::Duration) -> string {
    let mutable b = fmt::appendf(nil, "%.9f", d.seconds())
    if d < time::SECOND {
        let dot = bytes::index_byte(b, '.')
        {
            let mutable i = 0
            while i < dot {
                b[i] = ' '
                i += 1
            }
        }
        {
            let mutable i = dot + 1
            while i < b.length() {
                if b[i] == '0' {
                    b[i] = ' '
                } else {
                    break
                }
                i += 1
            }
        }
    }
    return b as string
}

function as_millisecond(d: time::Duration) -> float {
    return (d.nanoseconds() as float) / (time::MILLISECOND as float)
}
