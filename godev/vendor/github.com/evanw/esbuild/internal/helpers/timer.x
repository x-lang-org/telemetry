module helpers

import fmt
import strings
import sync
import time
import "github.com/evanw/esbuild/internal/logger"

export struct Timer {
    data: [TimerData],
    mutex: sync::Mutex,
}

struct TimerData {
    time: time::Time,
    name: string,
    is_end: boolean,
}

export function (mutable t: &Timer).begin(name: string) {
    if t != nil {
        t.data = t.data.appending(TimerData { name: name, time: time::now() })
    }
}

export function (mutable t: &Timer).end(name: string) {
    if t != nil {
        t.data = t.data.appending(TimerData { name: name, time: time::now(), is_end: true })
    }
}

export function (t: &Timer).fork() -> &Timer {
    if t != nil {
        return &Timer {}
    }
    return nil
}

export function (mutable t: &Timer).join(other: &Timer) {
    if (t != nil) and (other != nil) {
        t.mutex.lock()
        defer t.mutex.unlock()
        t.data = t.data.extend(other.data)
    }
}

export function (t: &Timer).log(log: logger::Log) {
    if t == nil {
        return
    }
    struct Pair {
        private TimerData,
        index: uint32,
    }
    let mutable notes: [logger::MsgData] = nil
    let mutable stack: [Pair] = nil
    let mutable indent = 0
    for item in t.data {
        if not item.is_end {
            let top = Pair { TimerData: item, index: (notes.length() as uint32) }
            notes = notes.appending(logger::MsgData { disable_maximum_width: true })
            stack = stack.appending(top)
            indent += 1
        } else {
            indent -= 1
            let last = stack.length() - 1
            let top_1 = stack[last]
            stack = stack[..<last]
            if item.name != top_1.name {
                panic("Internal error")
            }
            notes[top_1.index].text = fmt::sprintf("%s%s: %dms", strings::repeat("  ", indent), top_1.name, item.time.sub(top_1.time).milliseconds())
        }
    }
    log.add_id_with_notes(logger::MSG_ID_NONE, logger::INFO, nil, logger::Range {}, "Timing information (times may not nest hierarchically due to parallelism)", notes)
}
