module storage

import context
import "golang.org/x/telemetry/godev/internal/config"

export struct API {
    export upload: BucketHandle `json:"Upload" xml:"Upload,xdefault"`,
    export merge: BucketHandle `json:"Merge" xml:"Merge,xdefault"`,
    export chart: BucketHandle `json:"Chart" xml:"Chart,xdefault"`,
}

export function new_api(ctx: context::Context, cfg: &config::Config) -> (&API, Error) {
    let (upload, mutable err) = new_bucket(ctx, cfg, cfg.upload_bucket)
    if err != nil {
        return (nil, err)
    }
    let (merge, _tmp) = new_bucket(ctx, cfg, cfg.merged_bucket)
    err = _tmp
    if err != nil {
        return (nil, err)
    }
    let (chart, _tmp_1) = new_bucket(ctx, cfg, cfg.chart_data_bucket)
    err = _tmp_1
    if err != nil {
        return (nil, err)
    }
    return (&API { upload: upload, merge: merge, chart: chart }, nil)
}

export function new_bucket(ctx: context::Context, cfg: &config::Config, name: string) -> (BucketHandle, Error) {
    if cfg.use_gcs {
        return new_gcs_bucket(ctx, cfg.project_id, name)
    }
    return new_fs_bucket(ctx, cfg.local_storage, name)
}
