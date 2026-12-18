/*
 *
 * Copyright 2016 gRPC authors.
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

module stats

import context
import net

// ConnTagInfo defines the relevant information needed by connection context tagger.
export struct ConnTagInfo {
    export remote_addr: net::Addr `json:"RemoteAddr" xml:"RemoteAddr,xdefault"`,
    export local_addr: net::Addr `json:"LocalAddr" xml:"LocalAddr,xdefault"`,
}

// RPCTagInfo defines the relevant information needed by RPC context tagger.
export struct RPCTagInfo {
    export full_method_name: string `json:"FullMethodName" xml:"FullMethodName,xdefault"`,
    export fail_fast: boolean `json:"FailFast" xml:"FailFast,xdefault"`,
    export name_resolution_delay: boolean `json:"NameResolutionDelay" xml:"NameResolutionDelay,xdefault"`,
}

// Handler defines the interface for the related stats handling (e.g., RPCs, connections).
export interface Handler {
    function tag_rpc(context::Context, &RPCTagInfo) -> context::Context
    function handle_rpc(context::Context, RPCStats)
    function tag_conn(context::Context, &ConnTagInfo) -> context::Context
    function handle_conn(context::Context, ConnStats)
}
