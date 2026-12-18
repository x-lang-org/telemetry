// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module trace

import bytes
import fmt
import html.template
import log
import math
import sync
import "golang.org/x/net/internal/timeseries"

const BUCKET_COUNT = 38

// histogram keeps counts of values in buckets that are spaced
// out in powers of 2: 0-1, 2-3, 4-7...
// histogram implements timeseries.Observable
struct Histogram {
    sum: int64,
    sum_of_squares: float,
    buckets: [int64],
    value: integer,
    value_count: int64,
}

// addMeasurement records a value measurement observation to the histogram.
function (mutable h: &Histogram).add_measurement(value: int64) {
    h.sum += value
    h.sum_of_squares += (value as float) * (value as float)
    let bucket_index = get_bucket(value)
    if (h.value_count == 0) or ((h.value_count > 0) and (h.value == bucket_index)) {
        h.value = bucket_index
        h.value_count += 1
    } else {
        h.allocate_buckets()
        h.buckets[bucket_index] += 1
    }
}

function (mutable h: &Histogram).allocate_buckets() {
    if h.buckets == nil {
        h.buckets = ([int64])::with_length(BUCKET_COUNT)
        h.buckets[h.value] = h.value_count
        h.value = 0
        h.value_count = -1
    }
}

function log2(mutable i: int64) -> integer {
    let mutable n = 0
    while i >= 0x100 {
        n += 8
        i >>= 8
    }
    while i > 0 {
        n += 1
        i >>= 1
    }
    return n
}

function get_bucket(i: int64) -> integer {
    let mutable index: integer = 0
    _ = index
    index = max(log2(i) - 1, 0)
    if index >= BUCKET_COUNT {
        index = BUCKET_COUNT - 1
    }
    return index
}

// Total returns the number of recorded observations.
function (h: &Histogram).total() -> int64 {
    let mutable total: int64 = 0
    _ = total
    if h.value_count >= 0 {
        total = h.value_count
    }
    for val in h.buckets {
        total += (val as int64)
    }
    return total
}

// Average returns the average value of recorded observations.
function (h: &Histogram).average() -> float {
    let t = h.total()
    if t == 0 {
        return 0
    }
    return (h.sum as float) / (t as float)
}

// Variance returns the variance of recorded observations.
function (h: &Histogram).variance() -> float {
    let t = (h.total() as float)
    if t == 0 {
        return 0
    }
    let s = (h.sum as float) / t
    return (h.sum_of_squares / t) - (s * s)
}

// StandardDeviation returns the standard deviation of recorded observations.
function (h: &Histogram).standard_deviation() -> float {
    return math::sqrt(h.variance())
}

// PercentileBoundary estimates the value that the given fraction of recorded
// observations are less than.
function (h: &Histogram).percentile_boundary(percentile: float) -> int64 {
    let total = h.total()
    if total == 0 {
        return 0
    } else if total == 1 {
        return (h.average() as int64)
    }
    let percent_of_total = round((total as float) * percentile)
    let mutable running_total: int64 = 0
    for i in 0..<h.buckets.length() {
        let value = h.buckets[i]
        running_total += value
        if running_total == percent_of_total {
            let mutable j = ((i + 1) as uint8)
            let min_1 = bucket_boundary(j)
            if running_total < total {
                while h.buckets[j] == 0 {
                    j += 1
                }
            }
            let max_1 = bucket_boundary(j)
            return min_1 + round(((max_1 - min_1) as float) / 2)
        } else if running_total > percent_of_total {
            let delta = running_total - percent_of_total
            let percent_bucket = ((value - delta) as float) / (value as float)
            let bucket_min = bucket_boundary((i as uint8))
            let next_bucket_min = bucket_boundary(((i + 1) as uint8))
            let bucket_size = next_bucket_min - bucket_min
            return bucket_min + round(percent_bucket * (bucket_size as float))
        }
    }
    return bucket_boundary(BUCKET_COUNT - 1)
}

// Median returns the estimated median of the observed values.
function (h: &Histogram).median() -> int64 {
    return h.percentile_boundary(0.5)
}

// Add adds other to h.
export function (mutable h: &Histogram).add(other: timeseries::Observable) {
    let o = assert_as<&Histogram>(other)
    if o.value_count == 0 {
    } else if (h.value_count >= 0) and (o.value_count > 0) and (h.value == o.value) {
        h.value_count += o.value_count
    } else {
        h.allocate_buckets()
        if o.value_count >= 0 {
            h.buckets[o.value] += o.value_count
        } else {
            for i in 0..<h.buckets.length() {
                h.buckets[i] += o.buckets[i]
            }
        }
    }
    h.sum_of_squares += o.sum_of_squares
    h.sum += o.sum
}

// Clear resets the histogram to an empty state, removing all observed values.
export function (mutable h: &Histogram).clear() {
    h.buckets = nil
    h.value = 0
    h.value_count = 0
    h.sum = 0
    h.sum_of_squares = 0
}

// CopyFrom copies from other, which must be a *histogram, into h.
export function (mutable h: &Histogram).copy_from(other: timeseries::Observable) {
    let o = assert_as<&Histogram>(other)
    if o.value_count == -1 {
        h.allocate_buckets()
        h.buckets.copy_from(o.buckets)
    }
    h.sum = o.sum
    h.sum_of_squares = o.sum_of_squares
    h.value = o.value
    h.value_count = o.value_count
}

// Multiply scales the histogram by the specified ratio.
export function (mutable h: &Histogram).multiply(ratio: float) {
    if h.value_count == -1 {
        for i in 0..<h.buckets.length() {
            h.buckets[i] = (((h.buckets[i] as float) * ratio) as int64)
        }
    } else {
        h.value_count = (((h.value_count as float) * ratio) as int64)
    }
    h.sum = (((h.sum as float) * ratio) as int64)
    h.sum_of_squares = h.sum_of_squares * ratio
}

// New creates a new histogram.
export function (h: &Histogram).new() -> timeseries::Observable {
    let r = &Histogram {}
    r.clear()
    return r
}

export function (h: &Histogram).string() -> string {
    return fmt::sprintf("%d, %f, %d, %d, %v", h.sum, h.sum_of_squares, h.value, h.value_count, h.buckets)
}

// round returns the closest int64 to the argument
function round(in: float) -> int64 {
    return (math::floor(in + 0.5) as int64)
}

// bucketBoundary returns the first value in the bucket.
function bucket_boundary(bucket: uint8) -> int64 {
    if bucket == 0 {
        return 0
    }
    return 1 << bucket
}

// bucketData holds data about a specific bucket for use in distTmpl.
struct BucketData {
    export lower: int64 `json:"Lower" xml:"Lower,xdefault"`,
    export upper: int64 `json:"Upper" xml:"Upper,xdefault"`,
    export n: int64 `json:"N" xml:"N,xdefault"`,
    export pct: float `json:"Pct" xml:"Pct,xdefault"`,
    export cumulative_pct: float `json:"CumulativePct" xml:"CumulativePct,xdefault"`,
    export graph_width: integer `json:"GraphWidth" xml:"GraphWidth,xdefault"`,
}

// data holds data about a Distribution for use in distTmpl.
struct Data {
    export buckets: [&BucketData] `json:"Buckets" xml:"Buckets,xdefault"`,
    export count: int64 `json:"Count" xml:"Count,xdefault"`,
    export median: int64 `json:"Median" xml:"Median,xdefault"`,
    export mean: float `json:"Mean" xml:"Mean,xdefault"`,
    export standard_deviation: float `json:"StandardDeviation" xml:"StandardDeviation,xdefault"`,
}

// maxHTMLBarWidth is the maximum width of the HTML bar for visualizing buckets.
const MAX_HTML_BAR_WIDTH = 350.0

// newData returns data representing h for use in distTmpl.
function (h: &Histogram).new_data() -> &Data {
    h.allocate_buckets()
    let mutable max_bucket = (0 as int64)
    for n in h.buckets {
        if n > max_bucket {
            max_bucket = n
        }
    }
    let total = h.total()
    let barsize_mult = MAX_HTML_BAR_WIDTH / (max_bucket as float)
    let mutable pct_mult: float = 0.0
    if total == 0 {
        pct_mult = 1.0
    } else {
        pct_mult = 100.0 / (total as float)
    }
    let mutable buckets_1 = ([&BucketData])::with_length(h.buckets.length())
    let mutable running_total = (0 as int64)
    for (i, n_1) in h.buckets {
        if n_1 == 0 {
            continue
        }
        running_total += n_1
        let mutable upper_bound: int64 = 0
        if i < (BUCKET_COUNT - 1) {
            upper_bound = bucket_boundary(((i + 1) as uint8))
        } else {
            upper_bound = math::MAX_INT64
        }
        buckets_1[i] = &BucketData { lower: bucket_boundary((i as uint8)), upper: upper_bound, n: n_1, pct: (n_1 as float) * pct_mult, cumulative_pct: (running_total as float) * pct_mult, graph_width: (((n_1 as float) * barsize_mult) as integer) }
    }
    return &Data { buckets: buckets_1, count: total, median: h.median(), mean: h.average(), standard_deviation: h.standard_deviation() }
}

function (h: &Histogram).html() -> template::HTML {
    let buf = &bytes::Buffer {}
    {
        let err = dist_tmpl().execute(buf, h.new_data())
        if err != nil {
            buf.reset()
            log::printf("net/trace: couldn't execute template: %v", err)
        }
    }
    return (buf.string() as template::HTML)
}

let mutable dist_tmpl_cache: &template::Template

let mutable dist_tmpl_once: sync::Once

function dist_tmpl() -> &template::Template {
    dist_tmpl_once.do(function() {
        dist_tmpl_cache = template::must(template::new("distTmpl").parse("\n<table>\n<tr>\n    <td style=\"padding:0.25em\">Count: {{.Count}}</td>\n    <td style=\"padding:0.25em\">Mean: {{printf \"%.0f\" .Mean}}</td>\n    <td style=\"padding:0.25em\">StdDev: {{printf \"%.0f\" .StandardDeviation}}</td>\n    <td style=\"padding:0.25em\">Median: {{.Median}}</td>\n</tr>\n</table>\n<hr>\n<table>\n{{range $b := .Buckets}}\n{{if $b}}\n  <tr>\n    <td style=\"padding:0 0 0 0.25em\">[</td>\n    <td style=\"text-align:right;padding:0 0.25em\">{{.Lower}},</td>\n    <td style=\"text-align:right;padding:0 0.25em\">{{.Upper}})</td>\n    <td style=\"text-align:right;padding:0 0.25em\">{{.N}}</td>\n    <td style=\"text-align:right;padding:0 0.25em\">{{printf \"%#.3f\" .Pct}}%</td>\n    <td style=\"text-align:right;padding:0 0.25em\">{{printf \"%#.3f\" .CumulativePct}}%</td>\n    <td><div style=\"background-color: blue; height: 1em; width: {{.GraphWidth}};\"></div></td>\n  </tr>\n{{end}}\n{{end}}\n</table>\n"))
    })
    return dist_tmpl_cache
}
