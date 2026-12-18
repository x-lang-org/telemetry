//x:build go1.21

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
import fmt
import log.slog

// FromContext returns a Logger from ctx or an error if no Logger is found.
export function from_context(ctx: context::Context) -> (Logger, Error) {
    let v = ctx.value(ContextKey {})
    if v == nil {
        return (Logger {}, NotFoundError {})
    }
    when v is {
        Logger as v_1 => {
            return (v_1, nil)
        }
        &slog::Logger as v_1 => {
            return (from_slog_handler(v_1.handler()), nil)
        }
        _ => {
            let v_1 = v
            panic(fmt::sprintf("unexpected value type for logr context key: %T", v_1))
        }
    }
}

// FromContextAsSlogLogger returns a slog.Logger from ctx or nil if no such Logger is found.
export function from_context_as_slog_logger(ctx: context::Context) -> &slog::Logger {
    let v = ctx.value(ContextKey {})
    if v == nil {
        return nil
    }
    when v is {
        Logger as v_1 => {
            return slog::new(to_slog_handler(v_1))
        }
        &slog::Logger as v_1 => {
            return v_1
        }
        _ => {
            let v_1 = v
            panic(fmt::sprintf("unexpected value type for logr context key: %T", v_1))
        }
    }
}

// FromContextOrDiscard returns a Logger from ctx.  If no Logger is found, this
// returns a Logger that discards all log messages.
export function from_context_or_discard(ctx: context::Context) -> Logger {
    {
        let (logger, err) = from_context(ctx)
        if err == nil {
            return logger
        }
    }
    return discard()
}

// NewContext returns a new Context, derived from ctx, which carries the
// provided Logger.
export function new_context(ctx: context::Context, logger: Logger) -> context::Context {
    return context::with_value(ctx, ContextKey {}, logger)
}

// NewContextWithSlogLogger returns a new Context, derived from ctx, which carries the
// provided slog.Logger.
export function new_context_with_slog_logger(ctx: context::Context, logger: &slog::Logger) -> context::Context {
    return context::with_value(ctx, ContextKey {}, logger)
}
