// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module config

import flag
import log
import os
import strconv
import time

export struct Config {
    export server_port: string `json:"ServerPort" xml:"ServerPort,xdefault"`,
    export worker_port: string `json:"WorkerPort" xml:"WorkerPort,xdefault"`,
    export worker_url: string `json:"WorkerURL" xml:"WorkerURL,xdefault"`,
    export project_id: string `json:"ProjectID" xml:"ProjectID,xdefault"`,
    export location_id: string `json:"LocationID" xml:"LocationID,xdefault"`,
    export queue_id: string `json:"QueueID" xml:"QueueID,xdefault"`,
    export iap_service_account: string `json:"IAPServiceAccount" xml:"IAPServiceAccount,xdefault"`,
    export client_id: string `json:"ClientID" xml:"ClientID,xdefault"`,
    export local_storage: string `json:"LocalStorage" xml:"LocalStorage,xdefault"`,
    export env: string `json:"Env" xml:"Env,xdefault"`,
    export merged_bucket: string `json:"MergedBucket" xml:"MergedBucket,xdefault"`,
    export upload_bucket: string `json:"UploadBucket" xml:"UploadBucket,xdefault"`,
    export chart_data_bucket: string `json:"ChartDataBucket" xml:"ChartDataBucket,xdefault"`,
    export upload_config: string `json:"UploadConfig" xml:"UploadConfig,xdefault"`,
    export max_request_bytes: int64 `json:"MaxRequestBytes" xml:"MaxRequestBytes,xdefault"`,
    export request_timeout: time::Duration `json:"RequestTimeout" xml:"RequestTimeout,xdefault"`,
    export use_gcs: boolean `json:"UseGCS" xml:"UseGCS,xdefault"`,
    export dev_mode: boolean `json:"DevMode" xml:"DevMode,xdefault"`,
}

let dev_mode = flag::bool_val("dev", false, "load static content and templates from the filesystem")
let use_gcs = flag::bool_val("gcs", false, "use Cloud Storage for reading and writing storage objects")

// NewConfig returns a new config. Getting the config should follow a call to flag.Parse.
export function new_config() -> &Config {
    let environment = env("GO_TELEMETRY_ENV", "local")
    return &Config { server_port: env("PORT", "8080"), worker_port: env("PORT", "8082"), worker_url: env("GO_TELEMETRY_WORKER_URL", "http://localhost:8082"), project_id: env("GO_TELEMETRY_PROJECT_ID", "go-telemetry"), location_id: env("GO_TELEMETRY_LOCATION_ID", ""), queue_id: environment + "-worker-tasks", iap_service_account: env("GO_TELEMETRY_IAP_SERVICE_ACCOUNT", ""), client_id: env("GO_TELEMETRY_CLIENT_ID", ""), local_storage: env("GO_TELEMETRY_LOCAL_STORAGE", ".localstorage"), chart_data_bucket: environment + "-telemetry-charted", env: environment, merged_bucket: environment + "-telemetry-merged", upload_bucket: environment + "-telemetry-uploaded", upload_config: env("GO_TELEMETRY_UPLOAD_CONFIG", "./config/config.json"), max_request_bytes: env("GO_TELEMETRY_MAX_REQUEST_BYTES", ((100 * 1024) as int64)), request_timeout: 10 * (time::MINUTE as time::Duration), use_gcs: *use_gcs, dev_mode: *dev_mode }
}

// env reads a value from the os environment and returns a fallback
// when it is unset.
function env<T: string | int64>(key: string, fallback: T) -> T {
    {
        let (s, ok) = os::lookup_env(key)
        if ok {
            when (fallback as any) is {
                string => {
                    return assert_as<T>((s as any))
                }
                int64 => {
                    let (v, err) = strconv::atoi(s)
                    if err != nil {
                        log::fatalf("bad value %q for %s: %v", s, key, err)
                    }
                    return assert_as<T>((v as any))
                }
            }
        }
    }
    return fallback
}
