// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

/*
Package trace implements tracing of requests and long-lived objects.
It exports HTTP interfaces on /debug/requests and /debug/events.

A trace.Trace provides tracing for short-lived objects, usually requests.
A request handler might be implemented like this:

	func fooHandler(w http.ResponseWriter, req *http.Request) {
		tr := trace.New("mypkg.Foo", req.URL.Path)
		defer tr.Finish()
		...
		tr.LazyPrintf("some event %q happened", str)
		...
		if err := somethingImportant(); err != nil {
			tr.LazyPrintf("somethingImportant failed: %v", err)
			tr.SetError()
		}
	}

The /debug/requests HTTP endpoint organizes the traces by family,
errors, and duration.  It also provides histogram of request duration
for each family.

A trace.EventLog provides tracing for long-lived objects, such as RPC
connections.

	// A Fetcher fetches URL paths for a single domain.
	type Fetcher struct {
		domain string
		events trace.EventLog
	}

	func NewFetcher(domain string) *Fetcher {
		return &Fetcher{
			domain,
			trace.NewEventLog("mypkg.Fetcher", domain),
		}
	}

	func (f *Fetcher) Fetch(path string) (string, error) {
		resp, err := http.Get("http://" + f.domain + "/" + path)
		if err != nil {
			f.events.Errorf("Get(%q) = %v", path, err)
			return "", err
		}
		f.events.Printf("Get(%q) = %s", path, resp.Status)
		...
	}

	func (f *Fetcher) Close() error {
		f.events.Finish()
		return nil
	}

The /debug/events HTTP endpoint organizes the event logs by family and
by time since the last error.  The expanded view displays recent log
entries and the log's call stack.
*/

module trace

import bytes
import context
import fmt
import html.template
import io
import log
import net
import net.http
import net.url
import runtime
import sort
import strconv
import sync
import sync.atomic
import time
import "golang.org/x/net/internal/timeseries"

// DebugUseAfterFinish controls whether to debug uses of Trace values after finishing.
// FOR DEBUGGING ONLY. This will slow down the program.
export let debug_use_after_finish = false

// HTTP ServeMux paths.
const DEBUG_REQUESTS_PATH = "/debug/requests"
const DEBUG_EVENTS_PATH = "/debug/events"

// AuthRequest determines whether a specific request is permitted to load the
// /debug/requests or /debug/events pages.
//
// It returns two bools; the first indicates whether the page may be viewed at all,
// and the second indicates whether sensitive events will be shown.
//
// AuthRequest may be replaced by a program to customize its authorization requirements.
//
// The default AuthRequest function returns (true, true) if and only if the request
// comes from localhost/127.0.0.1/[::1].
export let auth_request = function(req: &http::Request) -> (boolean, boolean) {
    let (mutable host, _, err) = net::split_host_port(req.remote_addr)
    if err != nil {
        host = req.remote_addr
    }
    when host is {
        "localhost" | "127.0.0.1" | "::1" => {
            return (true, true)
        }
        _ => {
            return (false, false)
        }
    }
}

function init() {
    let (_, pat) = http::default_serve_mux.handler(&http::Request { url: &url::URL { path: DEBUG_REQUESTS_PATH } })
    if pat == DEBUG_REQUESTS_PATH {
        panic("/debug/requests is already registered. You may have two independent copies of " + "golang.org/x/net/trace in your binary, trying to maintain separate state. This may " + "involve a vendored copy of golang.org/x/net/trace.")
    }
    http::handle_func(DEBUG_REQUESTS_PATH, traces)
    http::handle_func(DEBUG_EVENTS_PATH, events)
}

// NewContext returns a copy of the parent context
// and associates it with a Trace.
export function new_context(ctx: context::Context, tr: Trace) -> context::Context {
    return context::with_value(ctx, context_key, tr)
}

// FromContext returns the Trace bound to the context, if any.
export function from_context(ctx: context::Context) -> (Trace, boolean) {
    let mutable tr: Trace = nil
    _ = tr
    let mutable ok: boolean = false
    _ = ok
    (tr, ok) = assert_as<Trace>(ctx.value(context_key))
    return (tr, ok)
}

// Traces responds with traces from the program.
// The package initialization registers it in http.DefaultServeMux
// at /debug/requests.
//
// It performs authorization by running AuthRequest.
export function traces(w: http::ResponseWriter, req: &http::Request) {
    let (any_1, sensitive) = auth_request(req)
    if not any_1 {
        http::error_val(w, "not allowed", http::STATUS_UNAUTHORIZED)
        return
    }
    w.header().set("Content-Type", "text/html; charset=utf-8")
    render(w, req, sensitive)
}

// Events responds with a page of events collected by EventLogs.
// The package initialization registers it in http.DefaultServeMux
// at /debug/events.
//
// It performs authorization by running AuthRequest.
export function events(w: http::ResponseWriter, req: &http::Request) {
    let (any_1, sensitive) = auth_request(req)
    if not any_1 {
        http::error_val(w, "not allowed", http::STATUS_UNAUTHORIZED)
        return
    }
    w.header().set("Content-Type", "text/html; charset=utf-8")
    render_events(w, req, sensitive)
}

// Render renders the HTML page typically served at /debug/requests.
// It does not do any auth checking. The request may be nil.
//
// Most users will use the Traces handler.
export function render(w: io::Writer, req: &http::Request, sensitive: boolean) {
    let mutable data = &struct { export families: [string] `json:"Families" xml:"Families,xdefault"`, export active_trace_count: {string: integer} `json:"ActiveTraceCount" xml:"ActiveTraceCount,xdefault"`, export completed_traces: {string: &Family} `json:"CompletedTraces" xml:"CompletedTraces,xdefault"`, export traces: TraceList `json:"Traces" xml:"Traces,xdefault"`, export family: string `json:"Family" xml:"Family,xdefault"`, export bucket: integer `json:"Bucket" xml:"Bucket,xdefault"`, export expanded: boolean `json:"Expanded" xml:"Expanded,xdefault"`, export traced: boolean `json:"Traced" xml:"Traced,xdefault"`, export active: boolean `json:"Active" xml:"Active,xdefault"`, export show_sensitive: boolean `json:"ShowSensitive" xml:"ShowSensitive,xdefault"`, export histogram: template::HTML `json:"Histogram" xml:"Histogram,xdefault"`, export histogram_window: string `json:"HistogramWindow" xml:"HistogramWindow,xdefault"`, export total: integer `json:"Total" xml:"Total,xdefault"` } { completed_traces: completed_traces }
    data.show_sensitive = sensitive
    if req != nil {
        if req.form_value("show_sensitive") == "0" {
            data.show_sensitive = false
        }
        {
            let (exp, err) = strconv::parse_bool(req.form_value("exp"))
            if err == nil {
                data.expanded = exp
            }
        }
        {
            let (exp_1, err_1) = strconv::parse_bool(req.form_value("rtraced"))
            if err_1 == nil {
                data.traced = exp_1
            }
        }
    }
    completed_mu.r_lock()
    data.families = ([string])::with_capacity(completed_traces.length())
    for (fam, _) in completed_traces {
        data.families = data.families.appending(fam)
    }
    completed_mu.r_unlock()
    sort::strings(data.families)
    data.active_trace_count = ({string: integer})::with_capacity(data.families.length())
    active_mu.r_lock()
    for (fam_1, s) in active_traces {
        data.active_trace_count[fam_1] = s.len()
    }
    active_mu.r_unlock()
    let mutable ok: boolean = false
    (data.family, data.bucket, ok) = parse_args(req)
    when {
        not ok => {
        }
        (data.bucket == -1) => {
            data.active = true
            let n = data.active_trace_count[data.family]
            data.traces = get_active_traces(data.family)
            if data.traces.length() < n {
                data.total = n
            }
        }
        (data.bucket < BUCKETS_PER_FAMILY) => {
            {
                let b = lookup_bucket(data.family, data.bucket)
                if b != nil {
                    data.traces = b.copy(data.traced)
                }
            }
        }
        _ => {
            {
                let f = get_family(data.family, false)
                if f != nil {
                    let mutable obs: timeseries::Observable = nil
                    f.latency_mu.r_lock()
                    {
                        let o = data.bucket - BUCKETS_PER_FAMILY
                        when o is {
                            0 => {
                                obs = f.latency.minute()
                                data.histogram_window = "last minute"
                            }
                            1 => {
                                obs = f.latency.hour()
                                data.histogram_window = "last hour"
                            }
                            2 => {
                                obs = f.latency.total()
                                data.histogram_window = "all time"
                            }
                        }
                    }
                    f.latency_mu.r_unlock()
                    if obs != nil {
                        data.histogram = assert_as<&Histogram>(obs).html()
                    }
                }
            }
        }
    }
    if data.traces != nil {
        defer data.traces.free()
        sort::sort(data.traces)
    }
    completed_mu.r_lock()
    defer completed_mu.r_unlock()
    {
        let err_2 = page_tmpl().execute_template(w, "Page", data)
        if err_2 != nil {
            log::printf("net/trace: Failed executing template: %v", err_2)
        }
    }
}

function parse_args(req: &http::Request) -> (string, integer, boolean) {
    let mutable fam: string = ""
    _ = fam
    let mutable b: integer = 0
    _ = b
    if req == nil {
        return ("", 0, false)
    }
    let (_tmp, b_str) = (req.form_value("fam"), req.form_value("b"))
    fam = _tmp
    if (fam == "") or (b_str == "") {
        return ("", 0, false)
    }
    let (_tmp_1, err) = strconv::atoi(b_str)
    b = _tmp_1
    if (err != nil) or (b < -1) {
        return ("", 0, false)
    }
    return (fam, b, true)
}

function lookup_bucket(fam: string, b: integer) -> &TraceBucket {
    let f = get_family(fam, false)
    if (f == nil) or (b < 0) or (b >= f.buckets.length()) {
        return nil
    }
    return f.buckets[b]
}

type ContextKeyT = string

let context_key = ("golang.org/x/net/trace.Trace" as ContextKeyT)

// Trace represents an active request.
export interface Trace {
    function lazy_log(x: fmt::Stringer, sensitive: boolean)
    function lazy_printf(format: string, a: [any]...)
    function set_error()
    function set_recycler(f: (any) -> unit)
    function set_trace_info(trace_id: uint64, span_id: uint64)
    function set_max_events(m: integer)
    function finish()
}

struct LazySprintf {
    format: string,
    a: [any],
}

export function (l: &LazySprintf).string() -> string {
    return fmt::sprintf(l.format, l.a...)
}

// New returns a new Trace with the specified family and title.
export function new(family: string, title: string) -> Trace {
    let mutable tr = new_trace()
    tr.ref()
    (tr.family, tr.title) = (family, title)
    tr.start = time::now()
    tr.max_events = MAX_EVENTS_PER_TRACE
    tr.events_field = tr.events_buf[..<0]
    active_mu.r_lock()
    let mutable s = active_traces[tr.family]
    active_mu.r_unlock()
    if s == nil {
        active_mu.lock()
        s = active_traces[tr.family]
        if s == nil {
            s = &TraceSet {}
            active_traces[tr.family] = s
        }
        active_mu.unlock()
    }
    s.add(tr)
    completed_mu.r_lock()
    {
        let (_, ok) = completed_traces[tr.family]
        if not ok {
            concurrently { alloc_family(tr.family) }
        }
    }
    completed_mu.r_unlock()
    return tr
}

export function (mutable tr: &Trace_1).finish() {
    let elapsed_1 = time::since(tr.start)
    tr.mu.lock()
    tr.elapsed = elapsed_1
    tr.mu.unlock()
    if debug_use_after_finish {
        let buf = ([byte])::with_length(4 << 10)
        let n = runtime::stack(buf, false)
        tr.finish_stack = buf[..<n]
    }
    active_mu.r_lock()
    let m = active_traces[tr.family]
    active_mu.r_unlock()
    m.remove(tr)
    let f = get_family(tr.family, true)
    tr.mu.r_lock()
    for b in f.buckets {
        if b.cond.match(tr) {
            b.add(tr)
        }
    }
    tr.mu.r_unlock()
    let h = &Histogram {}
    h.add_measurement(elapsed_1.nanoseconds() / 1e3)
    f.latency_mu.lock()
    f.latency.add(h)
    f.latency_mu.unlock()
    tr.unref()
}

const BUCKETS_PER_FAMILY = 9
const TRACES_PER_BUCKET = 10
const MAX_ACTIVE_TRACES = 20
const MAX_EVENTS_PER_TRACE = 10
const NUM_HISTOGRAM_BUCKETS = 38

// The active traces.
let mutable active_mu: sync::RWMutex
let mutable active_traces = ({string: &TraceSet})::new()
// Families of completed traces.
let mutable completed_mu: sync::RWMutex
let mutable completed_traces = ({string: &Family})::new()

struct TraceSet {
    mu: sync::RWMutex,
    m: {&Trace_1: boolean},
}

export function (ts: &TraceSet).len() -> integer {
    ts.mu.r_lock()
    defer ts.mu.r_unlock()
    return ts.m.length()
}

export function (mutable ts: &TraceSet).add(tr: &Trace_1) {
    ts.mu.lock()
    if ts.m == nil {
        ts.m = ({&Trace_1: boolean})::new()
    }
    ts.m[tr] = true
    ts.mu.unlock()
}

export function (ts: &TraceSet).remove(tr: &Trace_1) {
    ts.mu.lock()
    ts.m.remove(tr)
    ts.mu.unlock()
}

// FirstN returns the first n traces ordered by time.
export function (ts: &TraceSet).first_n(mutable n: integer) -> TraceList {
    ts.mu.r_lock()
    defer ts.mu.r_unlock()
    if n > ts.m.length() {
        n = ts.m.length()
    }
    let mutable trl = make(TraceList, 0, n)
    if n == ts.m.length() {
        for (tr, _) in ts.m {
            tr.ref()
            trl = trl.appending(tr)
        }
        sort::sort(trl)
        return trl
    }
    for (tr_1, _) in ts.m {
        if trl.length() < n {
            tr_1.ref()
            trl = trl.appending(tr_1)
            if trl.length() == n {
                sort::sort(trl)
            }
            continue
        }
        if tr_1.start.after(trl[n - 1].start) {
            continue
        }
        tr_1.ref()
        let i_1 = sort::search(n, function(i: integer) -> boolean {
            return trl[i].start.after(tr_1.start)
        })
        trl[n - 1].unref()
        trl[i_1 + 1..].copy_from(trl[i_1..])
        trl[i_1] = tr_1
    }
    return trl
}

function get_active_traces(fam: string) -> TraceList {
    active_mu.r_lock()
    let s = active_traces[fam]
    active_mu.r_unlock()
    if s == nil {
        return nil
    }
    return s.first_n(MAX_ACTIVE_TRACES)
}

function get_family(fam: string, alloc_new: boolean) -> &Family {
    completed_mu.r_lock()
    let mutable f = completed_traces[fam]
    completed_mu.r_unlock()
    if (f == nil) and alloc_new {
        f = alloc_family(fam)
    }
    return f
}

function alloc_family(fam: string) -> &Family {
    completed_mu.lock()
    defer completed_mu.unlock()
    let mutable f = completed_traces[fam]
    if f == nil {
        f = new_family()
        completed_traces[fam] = f
    }
    return f
}

// family represents a set of trace buckets and associated latency information.
struct Family {
    export buckets: [&TraceBucket; BUCKETS_PER_FAMILY] `json:"Buckets" xml:"Buckets,xdefault"`,
    export latency_mu: sync::RWMutex `json:"LatencyMu" xml:"LatencyMu,xdefault"`,
    export latency: &timeseries::MinuteHourSeries `json:"Latency" xml:"Latency,xdefault"`,
}

function new_family() -> &Family {
    return &Family { buckets: ([&TraceBucket; BUCKETS_PER_FAMILY]) { &TraceBucket { cond: (0 as MinCond) }, &TraceBucket { cond: ((50 * time::MILLISECOND) as MinCond) }, &TraceBucket { cond: ((100 * time::MILLISECOND) as MinCond) }, &TraceBucket { cond: ((200 * time::MILLISECOND) as MinCond) }, &TraceBucket { cond: ((500 * time::MILLISECOND) as MinCond) }, &TraceBucket { cond: ((1 * time::SECOND) as MinCond) }, &TraceBucket { cond: ((10 * time::SECOND) as MinCond) }, &TraceBucket { cond: ((100 * time::SECOND) as MinCond) }, &TraceBucket { cond: ErrorCond {} } }, latency: timeseries::new_minute_hour_series(function() -> timeseries::Observable {
        return &Histogram {}
    }) }
}

// traceBucket represents a size-capped bucket of historic traces,
// along with a condition for a trace to belong to the bucket.
struct TraceBucket {
    export cond: Cond `json:"Cond" xml:"Cond,xdefault"`,
    mu: sync::RWMutex,
    buf: [&Trace_1; TRACES_PER_BUCKET],
    start: integer,
    length: integer,
}

export function (mutable b: &TraceBucket).add(tr: &Trace_1) {
    b.mu.lock()
    defer b.mu.unlock()
    let mutable i = b.start + b.length
    if i >= TRACES_PER_BUCKET {
        i -= TRACES_PER_BUCKET
    }
    if b.length == TRACES_PER_BUCKET {
        b.buf[i].unref()
        b.start += 1
        if b.start == TRACES_PER_BUCKET {
            b.start = 0
        }
    }
    b.buf[i] = tr
    if b.length < TRACES_PER_BUCKET {
        b.length += 1
    }
    tr.ref()
}

// Copy returns a copy of the traces in the bucket.
// If tracedOnly is true, only the traces with trace information will be returned.
// The logs will be ref'd before returning; the caller should call
// the Free method when it is done with them.
// TODO(dsymonds): keep track of traced requests in separate buckets.
export function (b: &TraceBucket).copy(traced_only: boolean) -> TraceList {
    b.mu.r_lock()
    defer b.mu.r_unlock()
    let mutable trl = make(TraceList, 0, b.length)
    {
        let (mutable i, mutable x) = (0, b.start)
        while i < b.length {
            let tr = b.buf[x]
            if not traced_only or (tr.span_id != 0) {
                tr.ref()
                trl = trl.appending(tr)
            }
            x += 1
            if x == b.length {
                x = 0
            }
            i += 1
        }
    }
    return trl
}

export function (b: &TraceBucket).empty() -> boolean {
    b.mu.r_lock()
    defer b.mu.r_unlock()
    return b.length == 0
}

// cond represents a condition on a trace.
interface Cond {
    private function match(t: &Trace_1) -> boolean
    function string() -> string
}

type MinCond = time::Duration

function (m: MinCond).match(t: &Trace_1) -> boolean {
    return t.elapsed >= (m as time::Duration)
}

export function (m: MinCond).string() -> string {
    return fmt::sprintf("≥%gs", (m as time::Duration).seconds())
}

struct ErrorCond {
}

function (e: ErrorCond).match(t: &Trace_1) -> boolean {
    return t.is_error
}

export function (e: ErrorCond).string() -> string {
    return "errors"
}

type TraceList = [&Trace_1]

// Free calls unref on each element of the list.
export function (trl: TraceList).free() {
    for t in trl {
        t.unref()
    }
}

// traceList may be sorted in reverse chronological order.
export function (trl: TraceList).len() -> integer {
    return trl.length()
}

export function (trl: TraceList).less(i: integer, j: integer) -> boolean {
    return trl[i].start.after(trl[j].start)
}

export function (mutable trl: TraceList).swap(i: integer, j: integer) {
    (trl[i], trl[j]) = (trl[j], trl[i])
}

// An event is a timestamped log entry in a trace.
struct Event {
    export when: time::Time `json:"When" xml:"When,xdefault"`,
    export elapsed: time::Duration `json:"Elapsed" xml:"Elapsed,xdefault"`,
    export new_day: boolean `json:"NewDay" xml:"NewDay,xdefault"`,
    export recyclable: boolean `json:"Recyclable" xml:"Recyclable,xdefault"`,
    export sensitive: boolean `json:"Sensitive" xml:"Sensitive,xdefault"`,
    export what: any `json:"What" xml:"What,xdefault"`,
}

// WhenString returns a string representation of the elapsed time of the event.
// It will include the date if midnight was crossed.
export function (e: Event).when_string() -> string {
    if e.new_day {
        return e.when.format("2006/01/02 15:04:05.000000")
    }
    return e.when.format("15:04:05.000000")
}

// discarded represents a number of discarded events.
// It is stored as *discarded to make it easier to update in-place.
type Discarded = integer

export function (d: &Discarded).string() -> string {
    return fmt::sprintf("(%d events discarded)", ((*d) as integer))
}

// trace represents an active or complete request,
// either sent or received by this program.
struct Trace_1 {
    export family: string `json:"Family" xml:"Family,xdefault"`,
    export title: string `json:"Title" xml:"Title,xdefault"`,
    export start: time::Time `json:"Start" xml:"Start,xdefault"`,
    mu: sync::RWMutex,
    events_field: [Event],
    max_events: integer,
    recycler: (any) -> unit,
    export is_error: boolean `json:"IsError" xml:"IsError,xdefault"`,
    export elapsed: time::Duration `json:"Elapsed" xml:"Elapsed,xdefault"`,
    trace_id: uint64,
    span_id: uint64,
    refs: int32,
    disc: Discarded,
    finish_stack: [byte],
    events_buf: [Event; 4],
}

function (mutable tr: &Trace_1).reset() {
    tr.family = ""
    tr.title = ""
    tr.start = time::Time {}
    tr.mu.lock()
    tr.elapsed = 0
    tr.trace_id = 0
    tr.span_id = 0
    tr.is_error = false
    tr.max_events = 0
    tr.events_field = nil
    tr.recycler = nil
    tr.mu.unlock()
    tr.refs = 0
    tr.disc = 0
    tr.finish_stack = nil
    for i in 0..<tr.events_buf.length() {
        tr.events_buf[i] = Event {}
    }
}

// delta returns the elapsed time since the last event or the trace start,
// and whether it spans midnight.
// L >= tr.mu
function (tr: &Trace_1).delta(t: time::Time) -> (time::Duration, boolean) {
    if tr.events_field.length() == 0 {
        return (t.sub(tr.start), false)
    }
    let prev = tr.events_field[tr.events_field.length() - 1].when
    return (t.sub(prev), prev.day() != t.day())
}

function (mutable tr: &Trace_1).add_event(x: any, recyclable: boolean, sensitive: boolean) {
    if debug_use_after_finish and (tr.finish_stack != nil) {
        let buf = ([byte])::with_length(4 << 10)
        let n = runtime::stack(buf, false)
        log::printf("net/trace: trace used after finish:\nFinished at:\n%s\nUsed at:\n%s", tr.finish_stack, buf[..<n])
    }
    let mutable e = Event { when: time::now(), what: x, recyclable: recyclable, sensitive: sensitive }
    tr.mu.lock()
    (e.elapsed, e.new_day) = tr.delta(e.when)
    if tr.events_field.length() < tr.max_events {
        tr.events_field = tr.events_field.appending(e)
    } else {
        let di = (((tr.max_events - 1) / 2) as integer)
        {
            let (d, ok) = try_as<&Discarded>(tr.events_field[di].what)
            if ok {
                (*d) += 1
            } else {
                tr.disc = 2
                if (tr.recycler != nil) and tr.events_field[di].recyclable {
                    concurrently { tr.recycler(tr.events_field[di].what) }
                }
                tr.events_field[di].what = &tr.disc
            }
        }
        tr.events_field[di].when = tr.events_field[di + 1].when
        if (tr.recycler != nil) and tr.events_field[di + 1].recyclable {
            concurrently { tr.recycler(tr.events_field[di + 1].what) }
        }
        tr.events_field[di + 1..].copy_from(tr.events_field[di + 2..])
        tr.events_field[tr.max_events - 1] = e
    }
    tr.mu.unlock()
}

export function (tr: &Trace_1).lazy_log(x: fmt::Stringer, sensitive: boolean) {
    tr.add_event(x, true, sensitive)
}

export function (tr: &Trace_1).lazy_printf(format: string, a: [any]...) {
    tr.add_event(&LazySprintf { format: format, a: a }, false, false)
}

export function (mutable tr: &Trace_1).set_error() {
    tr.mu.lock()
    tr.is_error = true
    tr.mu.unlock()
}

export function (mutable tr: &Trace_1).set_recycler(f: (any) -> unit) {
    tr.mu.lock()
    tr.recycler = f
    tr.mu.unlock()
}

export function (mutable tr: &Trace_1).set_trace_info(trace_id: uint64, span_id: uint64) {
    tr.mu.lock()
    (tr.trace_id, tr.span_id) = (trace_id, span_id)
    tr.mu.unlock()
}

export function (mutable tr: &Trace_1).set_max_events(m: integer) {
    tr.mu.lock()
    if (tr.events_field.length() == 0) and (m > 3) {
        tr.max_events = m
    }
    tr.mu.unlock()
}

function (tr: &Trace_1).ref() {
    atomic::add_int32(&tr.refs, 1)
}

function (tr: &Trace_1).unref() {
    if atomic::add_int32(&tr.refs, -1) == 0 {
        tr.mu.r_lock()
        if tr.recycler != nil {
            concurrently { function(f: (any) -> unit, es: [Event]) {
                    for e in es {
                        if e.recyclable {
                            f(e.what)
                        }
                    }
                }(tr.recycler, tr.events_field) }
        }
        tr.mu.r_unlock()
        free_trace(tr)
    }
}

export function (tr: &Trace_1).when() -> string {
    return tr.start.format("2006/01/02 15:04:05.000000")
}

export function (tr: &Trace_1).elapsed_time() -> string {
    tr.mu.r_lock()
    let mutable t = tr.elapsed
    tr.mu.r_unlock()
    if t == 0 {
        t = time::since(tr.start)
    }
    return fmt::sprintf("%.6f", t.seconds())
}

export function (tr: &Trace_1).events() -> [Event] {
    tr.mu.r_lock()
    defer tr.mu.r_unlock()
    return tr.events_field
}

let mutable trace_free_list = Channel<&Trace_1>::new(1000)

// newTrace returns a trace ready to use.
function new_trace() -> &Trace_1 {
    wait race {
        let tr = trace_free_list.receive() => {
            return tr
        }
        _ => {
            return &Trace_1 {}
        }
    }
}

// freeTrace adds tr to traceFreeList if there's room.
// This is non-blocking.
function free_trace(tr: &Trace_1) {
    if debug_use_after_finish {
        return
    }
    tr.reset()
    wait race {
        trace_free_list.send(tr) => {
        }
        _ => {
        }
    }
}

function elapsed(d: time::Duration) -> string {
    let mutable b = (fmt::sprintf("%.6f", d.seconds()) as [byte])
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
            let mutable i_1 = dot + 1
            while i_1 < b.length() {
                if b[i_1] == '0' {
                    b[i_1] = ' '
                } else {
                    break
                }
                i_1 += 1
            }
        }
    }
    return (b as string)
}

let mutable page_tmpl_cache: &template::Template

let mutable page_tmpl_once: sync::Once

function page_tmpl() -> &template::Template {
    page_tmpl_once.do(function() {
        page_tmpl_cache = template::must(template::new("Page").funcs(template::FuncMap { "elapsed": elapsed, "add": function(a: integer, b: integer) -> integer {
            return a + b
        } }).parse(PAGE_HTML))
    })
    return page_tmpl_cache
}

const PAGE_HTML = "\n{{template \"Prolog\" .}}\n{{template \"StatusTable\" .}}\n{{template \"Epilog\" .}}\n\n{{define \"Prolog\"}}\n<html>\n\t<head>\n\t<title>/debug/requests</title>\n\t<style type=\"text/css\">\n\t\tbody {\n\t\t\tfont-family: sans-serif;\n\t\t}\n\t\ttable#tr-status td.family {\n\t\t\tpadding-right: 2em;\n\t\t}\n\t\ttable#tr-status td.active {\n\t\t\tpadding-right: 1em;\n\t\t}\n\t\ttable#tr-status td.latency-first {\n\t\t\tpadding-left: 1em;\n\t\t}\n\t\ttable#tr-status td.empty {\n\t\t\tcolor: #aaa;\n\t\t}\n\t\ttable#reqs {\n\t\t\tmargin-top: 1em;\n\t\t}\n\t\ttable#reqs tr.first {\n\t\t\t{{if $.Expanded}}font-weight: bold;{{end}}\n\t\t}\n\t\ttable#reqs td {\n\t\t\tfont-family: monospace;\n\t\t}\n\t\ttable#reqs td.when {\n\t\t\ttext-align: right;\n\t\t\twhite-space: nowrap;\n\t\t}\n\t\ttable#reqs td.elapsed {\n\t\t\tpadding: 0 0.5em;\n\t\t\ttext-align: right;\n\t\t\twhite-space: pre;\n\t\t\twidth: 10em;\n\t\t}\n\t\taddress {\n\t\t\tfont-size: smaller;\n\t\t\tmargin-top: 5em;\n\t\t}\n\t</style>\n\t</head>\n\t<body>\n\n<h1>/debug/requests</h1>\n{{end}} {{/* end of Prolog */}}\n\n{{define \"StatusTable\"}}\n<table id=\"tr-status\">\n\t{{range $fam := .Families}}\n\t<tr>\n\t\t<td class=\"family\">{{$fam}}</td>\n\n\t\t{{$n := index $.ActiveTraceCount $fam}}\n\t\t<td class=\"active {{if not $n}}empty{{end}}\">\n\t\t\t{{if $n}}<a href=\"?fam={{$fam}}&b=-1{{if $.Expanded}}&exp=1{{end}}\">{{end}}\n\t\t\t[{{$n}} active]\n\t\t\t{{if $n}}</a>{{end}}\n\t\t</td>\n\n\t\t{{$f := index $.CompletedTraces $fam}}\n\t\t{{range $i, $b := $f.Buckets}}\n\t\t{{$empty := $b.Empty}}\n\t\t<td {{if $empty}}class=\"empty\"{{end}}>\n\t\t{{if not $empty}}<a href=\"?fam={{$fam}}&b={{$i}}{{if $.Expanded}}&exp=1{{end}}\">{{end}}\n\t\t[{{.Cond}}]\n\t\t{{if not $empty}}</a>{{end}}\n\t\t</td>\n\t\t{{end}}\n\n\t\t{{$nb := len $f.Buckets}}\n\t\t<td class=\"latency-first\">\n\t\t<a href=\"?fam={{$fam}}&b={{$nb}}\">[minute]</a>\n\t\t</td>\n\t\t<td>\n\t\t<a href=\"?fam={{$fam}}&b={{add $nb 1}}\">[hour]</a>\n\t\t</td>\n\t\t<td>\n\t\t<a href=\"?fam={{$fam}}&b={{add $nb 2}}\">[total]</a>\n\t\t</td>\n\n\t</tr>\n\t{{end}}\n</table>\n{{end}} {{/* end of StatusTable */}}\n\n{{define \"Epilog\"}}\n{{if $.Traces}}\n<hr />\n<h3>Family: {{$.Family}}</h3>\n\n{{if or $.Expanded $.Traced}}\n  <a href=\"?fam={{$.Family}}&b={{$.Bucket}}\">[Normal/Summary]</a>\n{{else}}\n  [Normal/Summary]\n{{end}}\n\n{{if or (not $.Expanded) $.Traced}}\n  <a href=\"?fam={{$.Family}}&b={{$.Bucket}}&exp=1\">[Normal/Expanded]</a>\n{{else}}\n  [Normal/Expanded]\n{{end}}\n\n{{if not $.Active}}\n\t{{if or $.Expanded (not $.Traced)}}\n\t<a href=\"?fam={{$.Family}}&b={{$.Bucket}}&rtraced=1\">[Traced/Summary]</a>\n\t{{else}}\n\t[Traced/Summary]\n\t{{end}}\n\t{{if or (not $.Expanded) (not $.Traced)}}\n\t<a href=\"?fam={{$.Family}}&b={{$.Bucket}}&exp=1&rtraced=1\">[Traced/Expanded]</a>\n        {{else}}\n\t[Traced/Expanded]\n\t{{end}}\n{{end}}\n\n{{if $.Total}}\n<p><em>Showing <b>{{len $.Traces}}</b> of <b>{{$.Total}}</b> traces.</em></p>\n{{end}}\n\n<table id=\"reqs\">\n\t<caption>\n\t\t{{if $.Active}}Active{{else}}Completed{{end}} Requests\n\t</caption>\n\t<tr><th>When</th><th>Elapsed&nbsp;(s)</th></tr>\n\t{{range $tr := $.Traces}}\n\t<tr class=\"first\">\n\t\t<td class=\"when\">{{$tr.When}}</td>\n\t\t<td class=\"elapsed\">{{$tr.ElapsedTime}}</td>\n\t\t<td>{{$tr.Title}}</td>\n\t\t{{/* TODO: include traceID/spanID */}}\n\t</tr>\n\t{{if $.Expanded}}\n\t{{range $tr.Events}}\n\t<tr>\n\t\t<td class=\"when\">{{.WhenString}}</td>\n\t\t<td class=\"elapsed\">{{elapsed .Elapsed}}</td>\n\t\t<td>{{if or $.ShowSensitive (not .Sensitive)}}... {{.What}}{{else}}<em>[redacted]</em>{{end}}</td>\n\t</tr>\n\t{{end}}\n\t{{end}}\n\t{{end}}\n</table>\n{{end}} {{/* if $.Traces */}}\n\n{{if $.Histogram}}\n<h4>Latency (&micro;s) of {{$.Family}} over {{$.HistogramWindow}}</h4>\n{{$.Histogram}}\n{{end}} {{/* if $.Histogram */}}\n\n\t</body>\n</html>\n{{end}} {{/* end of Epilog */}}\n"
