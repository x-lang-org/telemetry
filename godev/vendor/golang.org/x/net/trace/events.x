// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module trace

import bytes
import fmt
import html.template
import io
import log
import net.http
import runtime
import sort
import strconv
import strings
import sync
import sync.atomic
import text.tabwriter
import time

const MAX_EVENTS_PER_LOG = 100

struct Bucket {
    export max_err_age: time::Duration `json:"MaxErrAge" xml:"MaxErrAge,xdefault"`,
    export string: string `json:"String" xml:"String,xdefault"`,
}

let mutable buckets = ([Bucket]) { Bucket { max_err_age: 0, string: "total" }, Bucket { max_err_age: 10 * time::SECOND, string: "errs<10s" }, Bucket { max_err_age: 1 * time::MINUTE, string: "errs<1m" }, Bucket { max_err_age: 10 * time::MINUTE, string: "errs<10m" }, Bucket { max_err_age: 1 * time::HOUR, string: "errs<1h" }, Bucket { max_err_age: 10 * time::HOUR, string: "errs<10h" }, Bucket { max_err_age: 24000 * time::HOUR, string: "errors" } }

// RenderEvents renders the HTML page typically served at /debug/events.
// It does not do any auth checking. The request may be nil.
//
// Most users will use the Events handler.
export function render_events(w: http::ResponseWriter, req: &http::Request, sensitive: boolean) {
    let now = time::now()
    let mutable data = &struct { export families: [string] `json:"Families" xml:"Families,xdefault"`, export buckets: [Bucket] `json:"Buckets" xml:"Buckets,xdefault"`, export counts: [[integer]] `json:"Counts" xml:"Counts,xdefault"`, export family: string `json:"Family" xml:"Family,xdefault"`, export bucket: integer `json:"Bucket" xml:"Bucket,xdefault"`, export event_logs: EventLogs `json:"EventLogs" xml:"EventLogs,xdefault"`, export expanded: boolean `json:"Expanded" xml:"Expanded,xdefault"` } { buckets: buckets }
    fam_mu.r_lock()
    data.families = ([string])::with_capacity(families.length())
    for (name, _) in families {
        data.families = data.families.appending(name)
    }
    fam_mu.r_unlock()
    sort::strings(data.families)
    data.counts = ([[integer]])::with_length(data.families.length())
    for (i, name_1) in data.families {
        let f = get_event_family(name_1)
        data.counts[i] = ([integer])::with_length(data.buckets.length())
        for (j, b) in data.buckets {
            data.counts[i][j] = f.count(now, b.max_err_age)
        }
    }
    if req != nil {
        let mutable ok: boolean = false
        (data.family, data.bucket, ok) = parse_events_args(req)
        if not ok {
        } else {
            data.event_logs = get_event_family(data.family).copy(now, buckets[data.bucket].max_err_age)
        }
        if data.event_logs != nil {
            defer data.event_logs.free()
            sort::sort(data.event_logs)
        }
        {
            let (exp, err) = strconv::parse_bool(req.form_value("exp"))
            if err == nil {
                data.expanded = exp
            }
        }
    }
    fam_mu.r_lock()
    defer fam_mu.r_unlock()
    {
        let err_1 = events_tmpl().execute(w, data)
        if err_1 != nil {
            log::printf("net/trace: Failed executing template: %v", err_1)
        }
    }
}

function parse_events_args(req: &http::Request) -> (string, integer, boolean) {
    let mutable fam: string = ""
    _ = fam
    let mutable b: integer = 0
    _ = b
    let (_tmp, b_str) = (req.form_value("fam"), req.form_value("b"))
    fam = _tmp
    if (fam == "") or (b_str == "") {
        return ("", 0, false)
    }
    let (_tmp_1, err) = strconv::atoi(b_str)
    b = _tmp_1
    if (err != nil) or (b < 0) or (b >= buckets.length()) {
        return ("", 0, false)
    }
    return (fam, b, true)
}

// An EventLog provides a log of events associated with a specific object.
export interface EventLog {
    function printf(format: string, a: [any]...)
    function errorf(format: string, a: [any]...)
    function finish()
}

// NewEventLog returns a new EventLog with the specified family name
// and title.
export function new_event_log(family: string, title: string) -> EventLog {
    let mutable el = new_event_log_1()
    el.ref()
    (el.family, el.title) = (family, title)
    el.start = time::now()
    el.events_field = ([LogEntry])::with_capacity(MAX_EVENTS_PER_LOG)
    el.stack_field = ([uintptr])::with_length(32)
    let n = runtime::callers(2, el.stack_field)
    el.stack_field = el.stack_field[..<n]
    get_event_family(family).add_1(el)
    return el
}

export function (el: &EventLog_1).finish() {
    get_event_family(el.family).remove_1(el)
    el.unref()
}

let mutable fam_mu: sync::RWMutex
let mutable families = ({string: &EventFamily})::new()

function get_event_family(fam: string) -> &EventFamily {
    fam_mu.lock()
    defer fam_mu.unlock()
    let mutable f = families[fam]
    if f == nil {
        f = &EventFamily {}
        families[fam] = f
    }
    return f
}

struct EventFamily {
    mu: sync::RWMutex,
    event_logs: EventLogs,
}

function (mutable f: &EventFamily).add_1(el: &EventLog_1) {
    f.mu.lock()
    f.event_logs = f.event_logs.appending(el)
    f.mu.unlock()
}

function (mutable f: &EventFamily).remove_1(el: &EventLog_1) {
    f.mu.lock()
    defer f.mu.unlock()
    for (i, el0) in f.event_logs {
        if el == el0 {
            f.event_logs[i..].copy_from(f.event_logs[i + 1..])
            f.event_logs = f.event_logs[..<f.event_logs.length() - 1]
            return
        }
    }
}

export function (f: &EventFamily).count(now: time::Time, max_err_age: time::Duration) -> integer {
    let mutable n: integer = 0
    function() {
        f.mu.r_lock()
        defer f.mu.r_unlock()
        for el in f.event_logs {
            if el.has_recent_error(now, max_err_age) {
                n += 1
            }
        }
        return
    }()
    return n
}

export function (f: &EventFamily).copy(now: time::Time, max_err_age: time::Duration) -> EventLogs {
    let mutable els: EventLogs = nil
    function() {
        f.mu.r_lock()
        defer f.mu.r_unlock()
        els = make(EventLogs, 0, f.event_logs.length())
        for el in f.event_logs {
            if el.has_recent_error(now, max_err_age) {
                el.ref()
                els = els.appending(el)
            }
        }
        return
    }()
    return els
}

type EventLogs = [&EventLog_1]

// Free calls unref on each element of the list.
export function (els: EventLogs).free() {
    for el in els {
        el.unref()
    }
}

// eventLogs may be sorted in reverse chronological order.
export function (els: EventLogs).len() -> integer {
    return els.length()
}

export function (els: EventLogs).less(i: integer, j: integer) -> boolean {
    return els[i].start.after(els[j].start)
}

export function (mutable els: EventLogs).swap(i: integer, j: integer) {
    (els[i], els[j]) = (els[j], els[i])
}

// A logEntry is a timestamped log entry in an event log.
struct LogEntry {
    export when: time::Time `json:"When" xml:"When,xdefault"`,
    export elapsed: time::Duration `json:"Elapsed" xml:"Elapsed,xdefault"`,
    export new_day: boolean `json:"NewDay" xml:"NewDay,xdefault"`,
    export what: string `json:"What" xml:"What,xdefault"`,
    export is_err: boolean `json:"IsErr" xml:"IsErr,xdefault"`,
}

// WhenString returns a string representation of the elapsed time of the event.
// It will include the date if midnight was crossed.
export function (e: LogEntry).when_string() -> string {
    if e.new_day {
        return e.when.format("2006/01/02 15:04:05.000000")
    }
    return e.when.format("15:04:05.000000")
}

// An eventLog represents an active event log.
struct EventLog_1 {
    export family: string `json:"Family" xml:"Family,xdefault"`,
    export title: string `json:"Title" xml:"Title,xdefault"`,
    export start: time::Time `json:"Start" xml:"Start,xdefault"`,
    stack_field: [uintptr],
    mu: sync::RWMutex,
    events_field: [LogEntry],
    export last_error_time: time::Time `json:"LastErrorTime" xml:"LastErrorTime,xdefault"`,
    discarded: integer,
    refs: int32,
}

function (mutable el: &EventLog_1).reset() {
    el.family = ""
    el.title = ""
    el.start = time::Time {}
    el.stack_field = nil
    el.events_field = nil
    el.last_error_time = time::Time {}
    el.discarded = 0
    el.refs = 0
}

function (el: &EventLog_1).has_recent_error(now: time::Time, max_err_age: time::Duration) -> boolean {
    if max_err_age == 0 {
        return true
    }
    el.mu.r_lock()
    defer el.mu.r_unlock()
    return now.sub(el.last_error_time) < max_err_age
}

// delta returns the elapsed time since the last event or the log start,
// and whether it spans midnight.
// L >= el.mu
function (el: &EventLog_1).delta(t: time::Time) -> (time::Duration, boolean) {
    if el.events_field.length() == 0 {
        return (t.sub(el.start), false)
    }
    let prev = el.events_field[el.events_field.length() - 1].when
    return (t.sub(prev), prev.day() != t.day())
}

export function (el: &EventLog_1).printf(format: string, a: [any]...) {
    el.printf_1(false, format, a...)
}

export function (el: &EventLog_1).errorf(format: string, a: [any]...) {
    el.printf_1(true, format, a...)
}

function (mutable el: &EventLog_1).printf_1(is_err: boolean, format: string, a: [any]...) {
    let mutable e = LogEntry { when: time::now(), is_err: is_err, what: fmt::sprintf(format, a...) }
    el.mu.lock()
    (e.elapsed, e.new_day) = el.delta(e.when)
    if el.events_field.length() < MAX_EVENTS_PER_LOG {
        el.events_field = el.events_field.appending(e)
    } else {
        if el.discarded == 0 {
            el.discarded = 2
        } else {
            el.discarded += 1
        }
        el.events_field[0].what = fmt::sprintf("(%d events discarded)", el.discarded)
        el.events_field[0].when = el.events_field[1].when
        el.events_field[1..].copy_from(el.events_field[2..])
        el.events_field[MAX_EVENTS_PER_LOG - 1] = e
    }
    if e.is_err {
        el.last_error_time = e.when
    }
    el.mu.unlock()
}

function (el: &EventLog_1).ref() {
    atomic::add_int32(&el.refs, 1)
}

function (el: &EventLog_1).unref() {
    if atomic::add_int32(&el.refs, -1) == 0 {
        free_event_log(el)
    }
}

export function (el: &EventLog_1).when() -> string {
    return el.start.format("2006/01/02 15:04:05.000000")
}

export function (el: &EventLog_1).elapsed_time() -> string {
    let elapsed_1 = time::since(el.start)
    return fmt::sprintf("%.6f", elapsed_1.seconds())
}

export function (el: &EventLog_1).stack() -> string {
    let buf = &bytes::Buffer {}
    let tw = tabwriter::new_writer(buf, 1, 8, 1, '\t', 0)
    print_stack_record(tw, el.stack_field)
    tw.flush()
    return buf.string()
}

// printStackRecord prints the function + source line information
// for a single stack trace.
// Adapted from runtime/pprof/pprof.go.
function print_stack_record(w: io::Writer, stk: [uintptr]) {
    for pc in stk {
        let f = runtime::func_for_pc(pc)
        if f == nil {
            continue
        }
        let (file, line) = f.file_line(pc)
        let name = f.name()
        if strings::has_prefix(name, "runtime.") {
            continue
        }
        fmt::fprintf(w, "#   %s\t%s:%d\n", name, file, line)
    }
}

export function (el: &EventLog_1).events() -> [LogEntry] {
    el.mu.r_lock()
    defer el.mu.r_unlock()
    return el.events_field
}

// freeEventLogs is a freelist of *eventLog
let mutable free_event_logs = Channel<&EventLog_1>::new(1000)

// newEventLog returns a event log ready to use.
function new_event_log_1() -> &EventLog_1 {
    wait race {
        let el = free_event_logs.receive() => {
            return el
        }
        _ => {
            return &EventLog_1 {}
        }
    }
}

// freeEventLog adds el to freeEventLogs if there's room.
// This is non-blocking.
function free_event_log(el: &EventLog_1) {
    el.reset()
    wait race {
        free_event_logs.send(el) => {
        }
        _ => {
        }
    }
}

let mutable events_tmpl_cache: &template::Template

let mutable events_tmpl_once: sync::Once

function events_tmpl() -> &template::Template {
    events_tmpl_once.do(function() {
        events_tmpl_cache = template::must(template::new("events").funcs(template::FuncMap { "elapsed": elapsed, "trimSpace": strings::trim_space }).parse(EVENTS_HTML))
    })
    return events_tmpl_cache
}

const EVENTS_HTML = "\n<html>\n\t<head>\n\t\t<title>events</title>\n\t</head>\n\t<style type=\"text/css\">\n\t\tbody {\n\t\t\tfont-family: sans-serif;\n\t\t}\n\t\ttable#req-status td.family {\n\t\t\tpadding-right: 2em;\n\t\t}\n\t\ttable#req-status td.active {\n\t\t\tpadding-right: 1em;\n\t\t}\n\t\ttable#req-status td.empty {\n\t\t\tcolor: #aaa;\n\t\t}\n\t\ttable#reqs {\n\t\t\tmargin-top: 1em;\n\t\t}\n\t\ttable#reqs tr.first {\n\t\t\t{{if $.Expanded}}font-weight: bold;{{end}}\n\t\t}\n\t\ttable#reqs td {\n\t\t\tfont-family: monospace;\n\t\t}\n\t\ttable#reqs td.when {\n\t\t\ttext-align: right;\n\t\t\twhite-space: nowrap;\n\t\t}\n\t\ttable#reqs td.elapsed {\n\t\t\tpadding: 0 0.5em;\n\t\t\ttext-align: right;\n\t\t\twhite-space: pre;\n\t\t\twidth: 10em;\n\t\t}\n\t\taddress {\n\t\t\tfont-size: smaller;\n\t\t\tmargin-top: 5em;\n\t\t}\n\t</style>\n\t<body>\n\n<h1>/debug/events</h1>\n\n<table id=\"req-status\">\n\t{{range $i, $fam := .Families}}\n\t<tr>\n\t\t<td class=\"family\">{{$fam}}</td>\n\n\t        {{range $j, $bucket := $.Buckets}}\n\t        {{$n := index $.Counts $i $j}}\n\t\t<td class=\"{{if not $bucket.MaxErrAge}}active{{end}}{{if not $n}}empty{{end}}\">\n\t                {{if $n}}<a href=\"?fam={{$fam}}&b={{$j}}{{if $.Expanded}}&exp=1{{end}}\">{{end}}\n\t\t        [{{$n}} {{$bucket.String}}]\n\t\t\t{{if $n}}</a>{{end}}\n\t\t</td>\n                {{end}}\n\n\t</tr>{{end}}\n</table>\n\n{{if $.EventLogs}}\n<hr />\n<h3>Family: {{$.Family}}</h3>\n\n{{if $.Expanded}}<a href=\"?fam={{$.Family}}&b={{$.Bucket}}\">{{end}}\n[Summary]{{if $.Expanded}}</a>{{end}}\n\n{{if not $.Expanded}}<a href=\"?fam={{$.Family}}&b={{$.Bucket}}&exp=1\">{{end}}\n[Expanded]{{if not $.Expanded}}</a>{{end}}\n\n<table id=\"reqs\">\n\t<tr><th>When</th><th>Elapsed</th></tr>\n\t{{range $el := $.EventLogs}}\n\t<tr class=\"first\">\n\t\t<td class=\"when\">{{$el.When}}</td>\n\t\t<td class=\"elapsed\">{{$el.ElapsedTime}}</td>\n\t\t<td>{{$el.Title}}</td>\n\t</tr>\n\t{{if $.Expanded}}\n\t<tr>\n\t\t<td class=\"when\"></td>\n\t\t<td class=\"elapsed\"></td>\n\t\t<td><pre>{{$el.Stack|trimSpace}}</pre></td>\n\t</tr>\n\t{{range $el.Events}}\n\t<tr>\n\t\t<td class=\"when\">{{.WhenString}}</td>\n\t\t<td class=\"elapsed\">{{elapsed .Elapsed}}</td>\n\t\t<td>.{{if .IsErr}}E{{else}}.{{end}}. {{.What}}</td>\n\t</tr>\n\t{{end}}\n\t{{end}}\n\t{{end}}\n</table>\n{{end}}\n\t</body>\n</html>\n"
