// Copyright 2017, OpenCensus Authors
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
//

module view

import errors
import fmt
import strings
import time
import "go.opencensus.io/stats"
import "go.opencensus.io/stats/internal"
import "go.opencensus.io/tag"

interface Command {
    private function handle_command(w: &Worker)
}

// getViewByNameReq is the command to get a view given its name.
struct GetViewByNameReq {
    name: string,
    c: Channel<&GetViewByNameResp>,
}

struct GetViewByNameResp {
    v: &View,
}

function (mutable cmd: &GetViewByNameReq).handle_command(w: &Worker) {
    let v = w.views[cmd.name]
    if v == nil {
        cmd.c.send(&GetViewByNameResp { v: nil })
        return
    }
    cmd.c.send(&GetViewByNameResp { v: v.view })
}

// registerViewReq is the command to register a view.
struct RegisterViewReq {
    views: [&View],
    err: Channel<Error>,
}

function (mutable cmd: &RegisterViewReq).handle_command(w: &Worker) {
    for v in cmd.views {
        {
            let err = v.canonicalize()
            if err != nil {
                cmd.err.send(err)
                return
            }
        }
    }
    let mutable errstr: [string] = nil
    for view in cmd.views {
        let (vi, err_1) = w.try_register_view(view)
        if err_1 != nil {
            errstr = errstr.appending(fmt::sprintf("%s: %v", view.name, err_1))
            continue
        }
        internal::subscription_reporter(view.measure.name())
        vi.subscribe()
    }
    if errstr.length() > 0 {
        cmd.err.send(errors::new(strings::join(errstr, "\n")))
    } else {
        cmd.err.send(nil)
    }
}

// unregisterFromViewReq is the command to unregister to a view. Has no
// impact on the data collection for client that are pulling data from the
// library.
struct UnregisterFromViewReq {
    views: [string],
    done: Channel<struct {}>,
}

function (mutable cmd: &UnregisterFromViewReq).handle_command(w: &Worker) {
    for name in cmd.views {
        let (vi, ok) = w.views[name]
        if not ok {
            continue
        }
        w.report_view(vi)
        vi.unsubscribe()
        if not vi.is_subscribed() {
            vi.clear_rows()
        }
        w.unregister_view(vi)
    }
    cmd.done.send(struct {} {})
}

// retrieveDataReq is the command to retrieve data for a view.
struct RetrieveDataReq {
    now: time::Time,
    v: string,
    c: Channel<&RetrieveDataResp>,
}

struct RetrieveDataResp {
    rows: [&Row],
    err: Error,
}

function (mutable cmd: &RetrieveDataReq).handle_command(w: &Worker) {
    w.mu.lock()
    defer w.mu.unlock()
    let (vi, ok) = w.views[cmd.v]
    if not ok {
        cmd.c.send(&RetrieveDataResp { rows: nil, err: fmt::errorf("cannot retrieve data; view %q is not registered", cmd.v) })
        return
    }
    if not vi.is_subscribed() {
        cmd.c.send(&RetrieveDataResp { rows: nil, err: fmt::errorf("cannot retrieve data; view %q has no subscriptions or collection is not forcibly started", cmd.v) })
        return
    }
    cmd.c.send(&RetrieveDataResp { rows: vi.collected_rows(), err: nil })
}

// recordReq is the command to record data related to multiple measures
// at once.
struct RecordReq {
    tm: &tag::Map,
    ms: [stats::Measurement],
    attachments: {string: any},
    t: time::Time,
}

function (cmd: &RecordReq).handle_command(w: &Worker) {
    w.mu.lock()
    defer w.mu.unlock()
    for m in cmd.ms {
        if (m == stats::Measurement {}) {
            continue
        }
        let ref = w.get_measure_ref(m.measure().name())
        for (v, _) in ref.views {
            v.add_sample(cmd.tm, m.value(), cmd.attachments, cmd.t)
        }
    }
}

// setReportingPeriodReq is the command to modify the duration between
// reporting the collected data to the registered clients.
struct SetReportingPeriodReq {
    d: time::Duration,
    c: Channel<boolean>,
}

function (mutable cmd: &SetReportingPeriodReq).handle_command(mutable w: &Worker) {
    w.timer.stop()
    if cmd.d <= 0 {
        w.timer = time::new_ticker(default_reporting_duration)
    } else {
        w.timer = time::new_ticker(cmd.d)
    }
    cmd.c.send(true)
}
