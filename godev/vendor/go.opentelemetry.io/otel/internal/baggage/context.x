// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module baggage

import context

type BaggageContextKeyType = integer

const BAGGAGE_KEY: BaggageContextKeyType = 0

// SetHookFunc is a callback called when storing baggage in the context.
export type SetHookFunc = (context::Context, List) -> context::Context

// GetHookFunc is a callback called when getting baggage from the context.
export type GetHookFunc = (context::Context, List) -> List

struct BaggageState {
    list: List,
    set_hook: SetHookFunc,
    get_hook: GetHookFunc,
}

// ContextWithSetHook returns a copy of parent with hook configured to be
// invoked every time ContextWithBaggage is called.
//
// Passing nil SetHookFunc creates a context with no set hook to call.
export function context_with_set_hook(parent: context::Context, hook: SetHookFunc) -> context::Context {
    let mutable s: BaggageState = BaggageState {}
    {
        let (v, ok) = try_as<BaggageState>(parent.value(BAGGAGE_KEY))
        if ok {
            s = v
        }
    }
    s.set_hook = hook
    return context::with_value(parent, BAGGAGE_KEY, s)
}

// ContextWithGetHook returns a copy of parent with hook configured to be
// invoked every time FromContext is called.
//
// Passing nil GetHookFunc creates a context with no get hook to call.
export function context_with_get_hook(parent: context::Context, hook: GetHookFunc) -> context::Context {
    let mutable s: BaggageState = BaggageState {}
    {
        let (v, ok) = try_as<BaggageState>(parent.value(BAGGAGE_KEY))
        if ok {
            s = v
        }
    }
    s.get_hook = hook
    return context::with_value(parent, BAGGAGE_KEY, s)
}

// ContextWithList returns a copy of parent with baggage. Passing nil list
// returns a context without any baggage.
export function context_with_list(parent: context::Context, list: List) -> context::Context {
    let mutable s: BaggageState = BaggageState {}
    {
        let (v, ok) = try_as<BaggageState>(parent.value(BAGGAGE_KEY))
        if ok {
            s = v
        }
    }
    s.list = list
    let mutable ctx = context::with_value(parent, BAGGAGE_KEY, s)
    if s.set_hook != nil {
        ctx = s.set_hook(ctx, list)
    }
    return ctx
}

// ListFromContext returns the baggage contained in ctx.
export function list_from_context(ctx: context::Context) -> List {
    when ctx.value(BAGGAGE_KEY) is {
        BaggageState as v => {
            if v.get_hook != nil {
                return v.get_hook(ctx, v.list)
            }
            return v.list
        }
        _ => {
            return nil
        }
    }
}
