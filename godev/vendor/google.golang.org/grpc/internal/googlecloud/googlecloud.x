/*
 *
 * Copyright 2021 gRPC authors.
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

// Package googlecloud contains internal helpful functions for google cloud.

module googlecloud

import runtime
import strings
import sync
import "google.golang.org/grpc/grpclog"
import "google.golang.org/grpc/internal/grpclog" as internalgrpclog

const LOG_PREFIX = "[googlecloud]"

let mutable vm_on_gce_once: sync::Once
let mutable vm_on_gce: boolean
let logger = internalgrpclog::new_prefix_logger(grpclog::component("googlecloud"), LOG_PREFIX)

// OnGCE returns whether the client is running on GCE.
//
// It provides similar functionality as metadata.OnGCE from the cloud library
// package. We keep this to avoid depending on the cloud library module.
export function on_gce() -> boolean {
    vm_on_gce_once.do(function() {
        let (mf, err) = manufacturer()
        if err != nil {
            logger.infof("failed to read manufacturer, setting onGCE=false: %v")
            return
        }
        vm_on_gce = is_running_on_gce(mf, runtime::GOOS)
    })
    return vm_on_gce
}

// isRunningOnGCE checks whether the local system, without doing a network request, is
// running on GCP.
function is_running_on_gce(manufacturer_1: [byte], goos: string) -> boolean {
    let mutable name = (manufacturer_1 as string)
    when goos is {
        "linux" => {
            name = strings::trim_space(name)
            return (name == "Google") or (name == "Google Compute Engine")
        }
        "windows" => {
            name = strings::replace_all(name, " ", "")
            name = strings::replace_all(name, "\n", "")
            name = strings::replace_all(name, "\r", "")
            return name == "Google"
        }
        _ => {
            return false
        }
    }
}
