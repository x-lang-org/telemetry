module httpsnoop

import io
import net.http
import time

// Metrics holds metrics captured from CaptureMetrics.
export struct Metrics {
    export code: integer `json:"Code" xml:"Code,xdefault"`,
    export duration: time::Duration `json:"Duration" xml:"Duration,xdefault"`,
    export written: int64 `json:"Written" xml:"Written,xdefault"`,
}

// CaptureMetrics wraps the given hnd, executes it with the given w and r, and
// returns the metrics it captured from it.
export function capture_metrics(hnd: http::Handler, w: http::ResponseWriter, r: &http::Request) -> Metrics {
    return capture_metrics_fn(w, function(ww: http::ResponseWriter) {
        hnd.serve_http(ww, r)
    })
}

// CaptureMetricsFn wraps w and calls fn with the wrapped w and returns the
// resulting metrics. This is very similar to CaptureMetrics (which is just
// sugar on top of this func), but is a more usable interface if your
// application doesn't use the Go http.Handler interface.
export function capture_metrics_fn(w: http::ResponseWriter, fn: (http::ResponseWriter) -> unit) -> Metrics {
    let m = Metrics { code: http::STATUS_OK }
    m.capture_metrics(w, fn)
    return m
}

// CaptureMetrics wraps w and calls fn with the wrapped w and updates
// Metrics m with the resulting metrics. This is similar to CaptureMetricsFn,
// but allows one to customize starting Metrics object.
export function (mutable m: &Metrics).capture_metrics(w: http::ResponseWriter, fn: (http::ResponseWriter) -> unit) {
    let start = time::now()
    let mutable header_written: boolean = false
    let hooks = Hooks { write_header: function(next: WriteHeaderFunc) -> WriteHeaderFunc {
        return function(code: integer) {
            next(code)
            if not ((code >= 100) and (code <= 199)) and not header_written {
                m.code = code
                header_written = true
            }
        }
    }, write: function(next_1: WriteFunc) -> WriteFunc {
        return function(p: [byte]) -> (integer, Error) {
            let (n, err) = next_1(p)
            m.written += (n as int64)
            header_written = true
            return (n, err)
        }
    }, read_from: function(next_2: ReadFromFunc) -> ReadFromFunc {
        return function(src: io::Reader) -> (int64, Error) {
            let (n_1, err_1) = next_2(src)
            header_written = true
            m.written += n_1
            return (n_1, err_1)
        }
    } }
    fn(wrap(w, hooks))
    m.duration += time::since(start)
}
