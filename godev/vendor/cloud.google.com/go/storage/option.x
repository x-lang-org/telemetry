// Copyright 2023 Google LLC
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

module storage

import "google.golang.org/api/option"
import "google.golang.org/api/option/internaloption"

// storageConfig contains the Storage client option configuration that can be
// set through storageClientOptions.
struct StorageConfig {
    use_jso_nfor_reads: boolean,
    read_api_was_set: boolean,
}

// newStorageConfig generates a new storageConfig with all the given
// storageClientOptions applied.
function new_storage_config(opts: [option::ClientOption]...) -> StorageConfig {
    let conf: StorageConfig = StorageConfig {}
    for opt in opts {
        {
            let (storage_opt, ok) = try_as<StorageClientOption>(opt)
            if ok {
                storage_opt.apply_storage_opt(&conf)
            }
        }
    }
    return conf
}

// A storageClientOption is an option for a Google Storage client.
interface StorageClientOption extends option::ClientOption {
    function apply_storage_opt(&StorageConfig)
}

// WithJSONReads is an option that may be passed to a Storage Client on creation.
// It sets the client to use the JSON API for object reads. Currently, the
// default API used for reads is XML.
// Setting this option is required to use the GenerationNotMatch condition.
//
// Note that when this option is set, reads will return a zero date for
// [ReaderObjectAttrs].LastModified and may return a different value for
// [ReaderObjectAttrs].CacheControl.
export function with_json_reads() -> option::ClientOption {
    return &WithReadAPI { use_json: true }
}

// WithXMLReads is an option that may be passed to a Storage Client on creation.
// It sets the client to use the JSON API for object reads.
//
// This is the current default.
export function with_xml_reads() -> option::ClientOption {
    return &WithReadAPI { use_json: false }
}

struct WithReadAPI {
    export internaloption::EmbeddableAdapter,
    use_json: boolean,
}

export function (w: &WithReadAPI).apply_storage_opt(mutable c: &StorageConfig) {
    c.use_jso_nfor_reads = w.use_json
    c.read_api_was_set = true
}
