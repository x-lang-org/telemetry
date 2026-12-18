//x:build !go1.21

/*
Copyright 2019 The logr Authors.

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
*/

module logr

import context

// FromContext returns a Logger from ctx or an error if no Logger is found.
export function from_context(ctx: context::Context) -> (Logger, Error) {
    {
        let (v, ok) = try_as<Logger>(ctx.value(ContextKey {}))
        if ok {
            return (v, nil)
        }
    }
    return (Logger {}, NotFoundError {})
}

// FromContextOrDiscard returns a Logger from ctx.  If no Logger is found, this
// returns a Logger that discards all log messages.
export function from_context_or_discard(ctx: context::Context) -> Logger {
    {
        let (v, ok) = try_as<Logger>(ctx.value(ContextKey {}))
        if ok {
            return v
        }
    }
    return discard()
}

// NewContext returns a new Context, derived from ctx, which carries the
// provided Logger.
export function new_context(ctx: context::Context, logger: Logger) -> context::Context {
    return context::with_value(ctx, ContextKey {}, logger)
}
