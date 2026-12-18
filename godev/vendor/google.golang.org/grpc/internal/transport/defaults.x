/*
 *
 * Copyright 2018 gRPC authors.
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

import math
import time

// The default value of flow control window size in HTTP2 spec.
const DEFAULT_WINDOW_SIZE = 65535
// The initial window size for flow control.
const INITIAL_WINDOW_SIZE = DEFAULT_WINDOW_SIZE
const INFINITY = (math::MAX_INT64 as time::Duration)
const DEFAULT_CLIENT_KEEPALIVE_TIME = INFINITY
const DEFAULT_CLIENT_KEEPALIVE_TIMEOUT = 20 * time::SECOND
const DEFAULT_MAX_STREAMS_CLIENT = 100
const DEFAULT_MAX_CONNECTION_IDLE = INFINITY
const DEFAULT_MAX_CONNECTION_AGE = INFINITY
const DEFAULT_MAX_CONNECTION_AGE_GRACE = INFINITY
const DEFAULT_SERVER_KEEPALIVE_TIME = 2 * time::HOUR
const DEFAULT_SERVER_KEEPALIVE_TIMEOUT = 20 * time::SECOND
const DEFAULT_KEEPALIVE_POLICY_MIN_TIME = 5 * time::MINUTE
// max window limit set by HTTP2 Specs.
const MAX_WINDOW_SIZE = math::MAX_INT32
// defaultWriteQuota is the default value for number of data
// bytes that each stream can schedule before some of it being
// flushed out.
const DEFAULT_WRITE_QUOTA = 64 * 1024
const DEFAULT_CLIENT_MAX_HEADER_LIST_SIZE = ((16 << 20) as uint32)
const DEFAULT_SERVER_MAX_HEADER_LIST_SIZE = ((16 << 20) as uint32)
const UPCOMING_DEFAULT_HEADER_LIST_SIZE = ((8 << 10) as uint32)

// MaxStreamID is the upper bound for the stream ID before the current
// transport gracefully closes and new transport is created for subsequent RPCs.
// This is set to 75% of 2^31-1. Streams are identified with an unsigned 31-bit
// integer. It's exported so that tests can override it.
export let max_stream_id = (((math::MAX_INT32 * 3) / 4) as uint32)
