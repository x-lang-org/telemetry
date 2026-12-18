// Copyright 2017 Google LLC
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

import context
import errors
import fmt
import regexp
import "cloud.google.com/go/internal/trace"
import "cloud.google.com/go/storage/internal/apiv2/stubs" as storagepb
import "google.golang.org/api/storage/v1" as raw

// A Notification describes how to send Cloud PubSub messages when certain
// events occur in a bucket.
export struct Notification {
    export id: string `json:"ID" xml:"ID,xdefault"`,
    export topic_id: string `json:"TopicID" xml:"TopicID,xdefault"`,
    export topic_project_id: string `json:"TopicProjectID" xml:"TopicProjectID,xdefault"`,
    export event_types: [string] `json:"EventTypes" xml:"EventTypes,xdefault"`,
    export object_name_prefix: string `json:"ObjectNamePrefix" xml:"ObjectNamePrefix,xdefault"`,
    export custom_attributes: {string: string} `json:"CustomAttributes" xml:"CustomAttributes,xdefault"`,
    export payload_format: string `json:"PayloadFormat" xml:"PayloadFormat,xdefault"`,
}

// Values for Notification.PayloadFormat.
// Send no payload with notification messages.
export const NO_PAYLOAD = "NONE"
// Send object metadata as JSON with notification messages.
export const JSON_PAYLOAD = "JSON_API_V1"

// Values for Notification.EventTypes.
// Event that occurs when an object is successfully created.
export const OBJECT_FINALIZE_EVENT = "OBJECT_FINALIZE"
// Event that occurs when the metadata of an existing object changes.
export const OBJECT_METADATA_UPDATE_EVENT = "OBJECT_METADATA_UPDATE"
// Event that occurs when an object is permanently deleted.
export const OBJECT_DELETE_EVENT = "OBJECT_DELETE"
// Event that occurs when the live version of an object becomes an
// archived version.
export const OBJECT_ARCHIVE_EVENT = "OBJECT_ARCHIVE"

function to_notification(rn: &raw::Notification) -> &Notification {
    let mutable n = &Notification { id: rn.id, event_types: rn.event_types, object_name_prefix: rn.object_name_prefix, custom_attributes: rn.custom_attributes, payload_format: rn.payload_format }
    (n.topic_project_id, n.topic_id) = parse_notification_topic(rn.topic)
    return n
}

function to_notification_from_proto(pbn: &storagepb::NotificationConfig) -> &Notification {
    let mutable n = &Notification { id: pbn.get_name(), event_types: pbn.get_event_types(), object_name_prefix: pbn.get_object_name_prefix(), custom_attributes: pbn.get_custom_attributes(), payload_format: pbn.get_payload_format() }
    (n.topic_project_id, n.topic_id) = parse_notification_topic(pbn.topic)
    return n
}

function to_proto_notification(n: &Notification) -> &storagepb::NotificationConfig {
    return &storagepb::NotificationConfig { name: n.id, topic: fmt::sprintf("//pubsub.googleapis.com/projects/%s/topics/%s", n.topic_project_id, n.topic_id), event_types: n.event_types, object_name_prefix: n.object_name_prefix, custom_attributes: n.custom_attributes, payload_format: n.payload_format }
}

let topic_re = regexp::must_compile("^//pubsub.googleapis.com/projects/([^/]+)/topics/([^/]+)")

// parseNotificationTopic extracts the project and topic IDs from from the full
// resource name returned by the service. If the name is malformed, it returns
// "?" for both IDs.
function parse_notification_topic(nt: string) -> (string, string) {
    let matches = topic_re.find_string_submatch(nt)
    if matches == nil {
        return ("?", "?")
    }
    return (matches[1], matches[2])
}

function to_raw_notification(n: &Notification) -> &raw::Notification {
    return &raw::Notification { id: n.id, topic: fmt::sprintf("//pubsub.googleapis.com/projects/%s/topics/%s", n.topic_project_id, n.topic_id), event_types: n.event_types, object_name_prefix: n.object_name_prefix, custom_attributes: n.custom_attributes, payload_format: (n.payload_format as string) }
}

// AddNotification adds a notification to b. You must set n's TopicProjectID, TopicID
// and PayloadFormat, and must not set its ID. The other fields are all optional. The
// returned Notification's ID can be used to refer to it.
export function (b: &BucketHandle).add_notification(mutable ctx: context::Context, n: &Notification) -> (&Notification, Error) {
    let mutable ret: &Notification = nil
    let mutable err: Error = nil
    function() {
        ctx = trace::start_span(ctx, "cloud.google.com/go/storage.Bucket.AddNotification")
        defer function() {
            trace::end_span(ctx, err)
        }()
        if n.id != "" {
            (ret, err) = (nil, errors::new("storage: AddNotification: ID must not be set"))
            return
        }
        if n.topic_project_id == "" {
            (ret, err) = (nil, errors::new("storage: AddNotification: missing TopicProjectID"))
            return
        }
        if n.topic_id == "" {
            (ret, err) = (nil, errors::new("storage: AddNotification: missing TopicID"))
            return
        }
        let opts = make_storage_opts(false, b.retry, b.user_project_field)
        (ret, err) = b.c.tc.create_notification(ctx, b.name, n, opts...)
        (ret, err) = (ret, err)
        return
    }()
    return (ret, err)
}

// Notifications returns all the Notifications configured for this bucket, as a map
// indexed by notification ID.
export function (b: &BucketHandle).notifications(mutable ctx: context::Context) -> ({string: &Notification}, Error) {
    let mutable n: {string: &Notification} = nil
    let mutable err: Error = nil
    function() {
        ctx = trace::start_span(ctx, "cloud.google.com/go/storage.Bucket.Notifications")
        defer function() {
            trace::end_span(ctx, err)
        }()
        let opts = make_storage_opts(true, b.retry, b.user_project_field)
        (n, err) = b.c.tc.list_notifications(ctx, b.name, opts...)
        (n, err) = (n, err)
        return
    }()
    return (n, err)
}

function notifications_to_map(rns: [&raw::Notification]) -> {string: &Notification} {
    let mutable m = ({string: &Notification})::new()
    for rn in rns {
        m[rn.id] = to_notification(rn)
    }
    return m
}

function notifications_to_map_from_proto(ns: [&storagepb::NotificationConfig]) -> {string: &Notification} {
    let mutable m = ({string: &Notification})::new()
    for n in ns {
        m[n.name] = to_notification_from_proto(n)
    }
    return m
}

// DeleteNotification deletes the notification with the given ID.
export function (b: &BucketHandle).delete_notification(mutable ctx: context::Context, id: string) -> Error {
    let mutable err: Error = nil
    function() {
        ctx = trace::start_span(ctx, "cloud.google.com/go/storage.Bucket.DeleteNotification")
        defer function() {
            trace::end_span(ctx, err)
        }()
        let opts = make_storage_opts(true, b.retry, b.user_project_field)
        err = b.c.tc.delete_notification(ctx, b.name, id, opts...)
        return
    }()
    return err
}
