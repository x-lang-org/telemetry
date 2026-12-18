// Copyright 2024 Google LLC
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//      http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

//x:build linux

module metadata

import os
import strings

// NOTE: systemInfoSuggestsGCE is assigned to a varible for test stubbing purposes.
let system_info_suggests_gce = function() -> boolean {
    let (b, _) = os::read_file("/sys/class/dmi/id/product_name")
    let name = strings::trim_space((b as string))
    return (name == "Google") or (name == "Google Compute Engine")
}
