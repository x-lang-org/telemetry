// Copyright 2018, OpenCensus Authors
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

// Package resource provides functionality for resource, which capture
// identifying information about the entities for which signals are exported.

module resource

import context
import fmt
import os
import regexp
import sort
import strconv
import strings

// Environment variables used by FromEnv to decode a resource.
export const ENV_VAR_TYPE = "OC_RESOURCE_TYPE"
export const ENV_VAR_LABELS = "OC_RESOURCE_LABELS"

// Resource describes an entity about which identifying information and metadata is exposed.
// For example, a type "k8s.io/container" may hold labels describing the pod name and namespace.
export struct Resource {
    export type: string `json:"Type" xml:"Type,xdefault"`,
    export labels: {string: string} `json:"Labels" xml:"Labels,xdefault"`,
}

// EncodeLabels encodes a labels map to a string as provided via the OC_RESOURCE_LABELS environment variable.
export function encode_labels(labels: {string: string}) -> string {
    let mutable sorted_keys = ([string])::with_capacity(labels.length())
    for (k, _) in labels {
        sorted_keys = sorted_keys.appending(k)
    }
    sort::strings(sorted_keys)
    let mutable s = ""
    for (i, k_1) in sorted_keys {
        if i > 0 {
            s += ","
        }
        s += k_1 + "=" + strconv::quote(labels[k_1])
    }
    return s
}

let label_regex = regexp::must_compile("^\\s*([[:ascii:]]{1,256}?)=(\"[[:ascii:]]{0,256}?\")\\s*,")

// DecodeLabels decodes a serialized label map as used in the OC_RESOURCE_LABELS variable.
// A list of labels of the form `<key1>="<value1>",<key2>="<value2>",...` is accepted.
// Domain names and paths are accepted as label keys.
// Most users will want to use FromEnv instead.
export function decode_labels(mutable s: string) -> ({string: string}, Error) {
    let mutable m = ({string: string})::new()
    s = strings::trim_right(strings::trim_space(s), ",") + ","
    while s.length() > 0 {
        let match = label_regex.find_string_submatch(s)
        if match.length() == 0 {
            return (nil, fmt::errorf("invalid label formatting, remainder: %s", s))
        }
        let mutable v = match[2]
        if v == "" {
            v = match[3]
        } else {
            let mutable err: Error = nil
            {
                (v, err) = strconv::unquote(v)
                if err != nil {
                    return (nil, fmt::errorf("invalid label formatting, remainder: %s, err: %s", s, err))
                }
            }
        }
        m[match[1]] = v
        s = s[match[0].length()..]
    }
    return (m, nil)
}

// FromEnv is a detector that loads resource information from the OC_RESOURCE_TYPE
// and OC_RESOURCE_labelS environment variables.
export function from_env(_: context::Context) -> (&Resource, Error) {
    let mutable res = &Resource { type: strings::trim_space(os::getenv(ENV_VAR_TYPE)) }
    let labels = strings::trim_space(os::getenv(ENV_VAR_LABELS))
    if labels == "" {
        return (res, nil)
    }
    let mutable err: Error = nil
    {
        (res.labels, err) = decode_labels(labels)
        if err != nil {
            return (nil, err)
        }
    }
    return (res, nil)
}

let _: Detector = from_env

// merge resource information from b into a. In case of a collision, a takes precedence.
function merge(a: &Resource, b: &Resource) -> &Resource {
    if a == nil {
        return b
    }
    if b == nil {
        return a
    }
    let mutable res = &Resource { type: a.type, labels: ({string: string})::new() }
    if res.type == "" {
        res.type = b.type
    }
    for (k, v) in b.labels {
        res.labels[k] = v
    }
    for (k_1, v_1) in a.labels {
        res.labels[k_1] = v_1
    }
    return res
}

// Detector attempts to detect resource information.
// If the detector cannot find resource information, the returned resource is nil but no
// error is returned.
// An error is only returned on unexpected failures.
export type Detector = (context::Context) -> (&Resource, Error)

// MultiDetector returns a Detector that calls all input detectors in order and
// merges each result with the previous one. In case a type of label key is already set,
// the first set value is takes precedence.
// It returns on the first error that a sub-detector encounters.
export function multi_detector(detectors: [Detector]...) -> Detector {
    return function(ctx: context::Context) -> (&Resource, Error) {
        return detect_all(ctx, detectors...)
    }
}

// detectall calls all input detectors sequentially an merges each result with the previous one.
// It returns on the first error that a sub-detector encounters.
function detect_all(ctx: context::Context, detectors: [Detector]...) -> (&Resource, Error) {
    let mutable res: &Resource = nil
    for d in detectors {
        let (r, err) = d(ctx)
        if err != nil {
            return (nil, err)
        }
        res = merge(res, r)
    }
    return (res, nil)
}
