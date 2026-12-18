/*
 *
 * Copyright 2020 gRPC authors.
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

module grpcutil

import context
import "google.golang.org/grpc/metadata"

struct MdExtraKey {
}

// WithExtraMetadata creates a new context with incoming md attached.
export function with_extra_metadata(ctx: context::Context, md: metadata::MD) -> context::Context {
    return context::with_value(ctx, MdExtraKey {}, md)
}

// ExtraMetadata returns the incoming metadata in ctx if it exists.  The
// returned MD should not be modified. Writing to it may cause races.
// Modification should be made to copies of the returned MD.
export function extra_metadata(ctx: context::Context) -> (metadata::MD, boolean) {
    let mutable md: metadata::MD = nil
    _ = md
    let mutable ok: boolean = false
    _ = ok
    (md, ok) = assert_as<metadata::MD>(ctx.value(MdExtraKey {}))
    return (md, ok)
}
