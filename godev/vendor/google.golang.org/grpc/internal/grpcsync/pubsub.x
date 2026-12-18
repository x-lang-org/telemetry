/*
 *
 * Copyright 2023 gRPC authors.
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

module grpcsync

import context
import sync

// Subscriber represents an entity that is subscribed to messages published on
// a PubSub. It wraps the callback to be invoked by the PubSub when a new
// message is published.
export interface Subscriber {
    function on_message(msg: any)
}

// PubSub is a simple one-to-many publish-subscribe system that supports
// messages of arbitrary type. It guarantees that messages are delivered in
// the same order in which they were published.
//
// Publisher invokes the Publish() method to publish new messages, while
// subscribers interested in receiving these messages register a callback
// via the Subscribe() method.
//
// Once a PubSub is stopped, no more messages can be published, but any pending
// published messages will be delivered to the subscribers.  Done may be used
// to determine when all published messages have been delivered.
export struct PubSub {
    cs: &CallbackSerializer,
    mu: sync::Mutex,
    msg: any,
    subscribers: {Subscriber: boolean},
}

// NewPubSub returns a new PubSub instance.  Users should cancel the
// provided context to shutdown the PubSub.
export function new_pub_sub(ctx: context::Context) -> &PubSub {
    return &PubSub { cs: new_callback_serializer(ctx), subscribers: ({Subscriber: boolean})::new() }
}

// Subscribe registers the provided Subscriber to the PubSub.
//
// If the PubSub contains a previously published message, the Subscriber's
// OnMessage() callback will be invoked asynchronously with the existing
// message to begin with, and subsequently for every newly published message.
//
// The caller is responsible for invoking the returned cancel function to
// unsubscribe itself from the PubSub.
export function (mutable ps: &PubSub).subscribe(sub: Subscriber) -> () -> unit {
    ps.mu.lock()
    defer ps.mu.unlock()
    ps.subscribers[sub] = true
    if ps.msg != nil {
        let msg = ps.msg
        ps.cs.try_schedule(function(_: context::Context) {
            ps.mu.lock()
            defer ps.mu.unlock()
            if not ps.subscribers[sub] {
                return
            }
            sub.on_message(msg)
        })
    }
    return function() {
        ps.mu.lock()
        defer ps.mu.unlock()
        ps.subscribers.remove(sub)
    }
}

// Publish publishes the provided message to the PubSub, and invokes
// callbacks registered by subscribers asynchronously.
export function (mutable ps: &PubSub).publish(msg: any) {
    ps.mu.lock()
    defer ps.mu.unlock()
    ps.msg = msg
    for (sub, _) in ps.subscribers {
        let s = sub
        ps.cs.try_schedule(function(_: context::Context) {
            ps.mu.lock()
            defer ps.mu.unlock()
            if not ps.subscribers[s] {
                return
            }
            s.on_message(msg)
        })
    }
}

// Done returns a channel that is closed after the context passed to NewPubSub
// is canceled and all updates have been sent to subscribers.
export function (ps: &PubSub).done() -> Channel<struct {}> {
    return ps.cs.done()
}
