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

module grpclog

import fmt

// componentData records the settings for a component.
struct ComponentData {
    name: string,
}

let mutable cache = ({string: &ComponentData})::new()

export function (c: &ComponentData).info_depth(depth: integer, mutable args: [any]...) {
    args = ([any]) { "[" + (c.name as string) + "]" }.extend(args)
    info_depth(depth + 1, args...)
}

export function (c: &ComponentData).warning_depth(depth: integer, mutable args: [any]...) {
    args = ([any]) { "[" + (c.name as string) + "]" }.extend(args)
    warning_depth(depth + 1, args...)
}

export function (c: &ComponentData).error_depth(depth: integer, mutable args: [any]...) {
    args = ([any]) { "[" + (c.name as string) + "]" }.extend(args)
    error_depth(depth + 1, args...)
}

export function (c: &ComponentData).fatal_depth(depth: integer, mutable args: [any]...) {
    args = ([any]) { "[" + (c.name as string) + "]" }.extend(args)
    fatal_depth(depth + 1, args...)
}

export function (c: &ComponentData).info(args: [any]...) {
    c.info_depth(1, args...)
}

export function (c: &ComponentData).warning(args: [any]...) {
    c.warning_depth(1, args...)
}

export function (c: &ComponentData).error(args: [any]...) {
    c.error_depth(1, args...)
}

export function (c: &ComponentData).fatal(args: [any]...) {
    c.fatal_depth(1, args...)
}

export function (c: &ComponentData).infof(format: string, args: [any]...) {
    c.info_depth(1, fmt::sprintf(format, args...))
}

export function (c: &ComponentData).warningf(format: string, args: [any]...) {
    c.warning_depth(1, fmt::sprintf(format, args...))
}

export function (c: &ComponentData).errorf(format: string, args: [any]...) {
    c.error_depth(1, fmt::sprintf(format, args...))
}

export function (c: &ComponentData).fatalf(format: string, args: [any]...) {
    c.fatal_depth(1, fmt::sprintf(format, args...))
}

export function (c: &ComponentData).infoln(args: [any]...) {
    c.info_depth(1, args...)
}

export function (c: &ComponentData).warningln(args: [any]...) {
    c.warning_depth(1, args...)
}

export function (c: &ComponentData).errorln(args: [any]...) {
    c.error_depth(1, args...)
}

export function (c: &ComponentData).fatalln(args: [any]...) {
    c.fatal_depth(1, args...)
}

export function (c: &ComponentData).v(l: integer) -> boolean {
    return v(l)
}

// Component creates a new component and returns it for logging. If a component
// with the name already exists, nothing will be created and it will be
// returned. SetLoggerV2 will panic if it is called with a logger created by
// Component.
export function component(component_name: string) -> DepthLoggerV2 {
    {
        let (c_data, ok) = cache[component_name]
        if ok {
            return c_data
        }
    }
    let c = &ComponentData { name: component_name }
    cache[component_name] = c
    return c
}
