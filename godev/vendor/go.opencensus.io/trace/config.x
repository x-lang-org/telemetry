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

module trace

import sync
import "go.opencensus.io/trace/internal"

// Config represents the global tracing configuration.
export struct Config {
    export default_sampler: Sampler `json:"DefaultSampler" xml:"DefaultSampler,xdefault"`,
    export id_generator: internal::IDGenerator `json:"IDGenerator" xml:"IDGenerator,xdefault"`,
    export max_annotation_events_per_span: integer `json:"MaxAnnotationEventsPerSpan" xml:"MaxAnnotationEventsPerSpan,xdefault"`,
    export max_message_events_per_span: integer `json:"MaxMessageEventsPerSpan" xml:"MaxMessageEventsPerSpan,xdefault"`,
    export max_attributes_per_span: integer `json:"MaxAttributesPerSpan" xml:"MaxAttributesPerSpan,xdefault"`,
    export max_links_per_span: integer `json:"MaxLinksPerSpan" xml:"MaxLinksPerSpan,xdefault"`,
}

let mutable config_write_mu: sync::Mutex

// DefaultMaxAnnotationEventsPerSpan is default max number of annotation events per span
export const DEFAULT_MAX_ANNOTATION_EVENTS_PER_SPAN = 32
// DefaultMaxMessageEventsPerSpan is default max number of message events per span
export const DEFAULT_MAX_MESSAGE_EVENTS_PER_SPAN = 128
// DefaultMaxAttributesPerSpan is default max number of attributes per span
export const DEFAULT_MAX_ATTRIBUTES_PER_SPAN = 32
// DefaultMaxLinksPerSpan is default max number of links per span
export const DEFAULT_MAX_LINKS_PER_SPAN = 32

// ApplyConfig applies changes to the global tracing configuration.
//
// Fields not provided in the given config are going to be preserved.
export function apply_config(cfg: Config) {
    config_write_mu.lock()
    defer config_write_mu.unlock()
    let mutable c = *assert_as<&Config>(config.load())
    if cfg.default_sampler != nil {
        c.default_sampler = cfg.default_sampler
    }
    if cfg.id_generator != nil {
        c.id_generator = cfg.id_generator
    }
    if cfg.max_annotation_events_per_span > 0 {
        c.max_annotation_events_per_span = cfg.max_annotation_events_per_span
    }
    if cfg.max_message_events_per_span > 0 {
        c.max_message_events_per_span = cfg.max_message_events_per_span
    }
    if cfg.max_attributes_per_span > 0 {
        c.max_attributes_per_span = cfg.max_attributes_per_span
    }
    if cfg.max_links_per_span > 0 {
        c.max_links_per_span = cfg.max_links_per_span
    }
    config.store(&c)
}
