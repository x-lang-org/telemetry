/*
 *
 * Copyright 2017 gRPC authors.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 *
 */

module transport

import sync
import time

// bdpLimit is the maximum value the flow control windows will be increased
// to.  TCP typically limits this to 4MB, but some systems go up to 16MB.
// Since this is only a limit, it is safe to make it optimistic.
const BDP_LIMIT = (1 << 20) * 16
// alpha is a constant factor used to keep a moving average
// of RTTs.
const ALPHA = 0.9
// If the current bdp sample is greater than or equal to
// our beta * our estimated bdp and the current bandwidth
// sample is the maximum bandwidth observed so far, we
// increase our bbp estimate by a factor of gamma.
const BETA = 0.66
// To put our bdp to be smaller than or equal to twice the real BDP,
// we should multiply our current sample with 4/3, however to round things out
// we use 2 as the multiplication factor.
const GAMMA = 2

// Adding arbitrary data to ping so that its ack can be identified.
// Easter-egg: what does the ping message say?
let bdp_ping = &Ping { data: ([byte; 8]) { 2, 4, 16, 16, 9, 14, 7, 7 } }

struct BdpEstimator {
    mu: sync::Mutex,
    sent_at: time::Time,
    bdp: uint32,
    sample: uint32,
    bw_max: float,
    is_sent: boolean,
    update_flow_control: (n: uint32) -> unit,
    sample_count: uint64,
    rtt: float,
}

// timesnap registers the time bdp ping was sent out so that
// network rtt can be calculated when its ack is received.
// It is called (by controller) when the bdpPing is
// being written on the wire.
function (mutable b: &BdpEstimator).timesnap(d: [byte; 8]) {
    if bdp_ping.data != d {
        return
    }
    b.mu.lock()
    b.sent_at = time::now()
    b.mu.unlock()
}

// add adds bytes to the current sample for calculating bdp.
// It returns true only if a ping must be sent. This can be used
// by the caller (handleData) to make decision about batching
// a window update with it.
function (mutable b: &BdpEstimator).add(n: uint32) -> boolean {
    b.mu.lock()
    defer b.mu.unlock()
    if b.bdp == BDP_LIMIT {
        return false
    }
    if not b.is_sent {
        b.is_sent = true
        b.sample = n
        b.sent_at = time::Time {}
        b.sample_count += 1
        return true
    }
    b.sample += n
    return false
}

// calculate is called when an ack for a bdp ping is received.
// Here we calculate the current bdp and bandwidth sample and
// decide if the flow control windows should go up.
function (mutable b: &BdpEstimator).calculate(d: [byte; 8]) {
    if bdp_ping.data != d {
        return
    }
    b.mu.lock()
    let rtt_sample = time::since(b.sent_at).seconds()
    if b.sample_count < 10 {
        b.rtt += (rtt_sample - b.rtt) / (b.sample_count as float)
    } else {
        b.rtt += (rtt_sample - b.rtt) * (ALPHA as float)
    }
    b.is_sent = false
    let bw_current = (b.sample as float) / (b.rtt * (1.5 as float))
    if bw_current > b.bw_max {
        b.bw_max = bw_current
    }
    if ((b.sample as float) >= (BETA * (b.bdp as float))) and (bw_current == b.bw_max) and (b.bdp != BDP_LIMIT) {
        let sample_float = (b.sample as float)
        b.bdp = ((GAMMA * sample_float) as uint32)
        if b.bdp > BDP_LIMIT {
            b.bdp = BDP_LIMIT
        }
        let bdp = b.bdp
        b.mu.unlock()
        b.update_flow_control(bdp)
        return
    }
    b.mu.unlock()
}
