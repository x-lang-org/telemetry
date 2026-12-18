// Copyright 2017, OpenCensus Authors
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
import sync.atomic
import time

// Exporter is a type for functions that receive sampled trace spans.
//
// The ExportSpan method should be safe for concurrent use and should return
// quickly; if an Exporter takes a significant amount of time to process a
// SpanData, that work should be done on another goroutine.
//
// The SpanData should not be modified, but a pointer to it can be kept.
export interface Exporter {
    function export_span(s: &SpanData)
}

type ExportersMap = {Exporter: struct {}}

let mutable exporter_mu: sync::Mutex
let mutable exporters: atomic::Value

// RegisterExporter adds to the list of Exporters that will receive sampled
// trace spans.
//
// Binaries can register exporters, libraries shouldn't register exporters.
export function register_exporter(e: Exporter) {
    exporter_mu.lock()
    let mutable new_1 = make(ExportersMap)
    {
        let (old, ok) = try_as<ExportersMap>(exporters.load())
        if ok {
            for (k, v) in old {
                new_1[k] = v
            }
        }
    }
    new_1[e] = struct {} {}
    exporters.store(new_1)
    exporter_mu.unlock()
}

// UnregisterExporter removes from the list of Exporters the Exporter that was
// registered with the given name.
export function unregister_exporter(e: Exporter) {
    exporter_mu.lock()
    let mutable new_1 = make(ExportersMap)
    {
        let (old, ok) = try_as<ExportersMap>(exporters.load())
        if ok {
            for (k, v) in old {
                new_1[k] = v
            }
        }
    }
    new_1.remove(e)
    exporters.store(new_1)
    exporter_mu.unlock()
}

// SpanData contains all the information collected by a Span.
export struct SpanData {
    export SpanContext,
    export parent_span_id: SpanID `json:"ParentSpanID" xml:"ParentSpanID,xdefault"`,
    export span_kind: integer `json:"SpanKind" xml:"SpanKind,xdefault"`,
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export start_time: time::Time `json:"StartTime" xml:"StartTime,xdefault"`,
    export end_time: time::Time `json:"EndTime" xml:"EndTime,xdefault"`,
    export attributes: {string: any} `json:"Attributes" xml:"Attributes,xdefault"`,
    export annotations: [Annotation] `json:"Annotations" xml:"Annotations,xdefault"`,
    export message_events: [MessageEvent] `json:"MessageEvents" xml:"MessageEvents,xdefault"`,
    export Status,
    export links: [Link] `json:"Links" xml:"Links,xdefault"`,
    export has_remote_parent: boolean `json:"HasRemoteParent" xml:"HasRemoteParent,xdefault"`,
    export dropped_attribute_count: integer `json:"DroppedAttributeCount" xml:"DroppedAttributeCount,xdefault"`,
    export dropped_annotation_count: integer `json:"DroppedAnnotationCount" xml:"DroppedAnnotationCount,xdefault"`,
    export dropped_message_event_count: integer `json:"DroppedMessageEventCount" xml:"DroppedMessageEventCount,xdefault"`,
    export dropped_link_count: integer `json:"DroppedLinkCount" xml:"DroppedLinkCount,xdefault"`,
    export child_span_count: integer `json:"ChildSpanCount" xml:"ChildSpanCount,xdefault"`,
}
