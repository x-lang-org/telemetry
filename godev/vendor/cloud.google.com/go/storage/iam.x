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
import "cloud.google.com/go/iam"
import "cloud.google.com/go/iam/apiv1/iampb"
import "cloud.google.com/go/internal/trace"
import "google.golang.org/api/storage/v1" as raw
import "google.golang.org/genproto/googleapis/type/expr"

// IAM provides access to IAM access control for the bucket.
export function (b: &BucketHandle).iam() -> &iam::Handle {
    return iam::internal_new_handle_client(&IamClient { user_project: b.user_project_field, retry: b.retry, client: b.c }, b.name)
}

// iamClient implements the iam.client interface.
struct IamClient {
    user_project: string,
    retry: &RetryConfig,
    client: &Client,
}

export function (c: &IamClient).get(ctx: context::Context, resource: string) -> (&iampb::Policy, Error) {
    return c.get_with_version(ctx, resource, 1)
}

export function (c: &IamClient).get_with_version(mutable ctx: context::Context, resource: string, requested_policy_version: int32) -> (&iampb::Policy, Error) {
    let mutable p: &iampb::Policy = nil
    let mutable err: Error = nil
    function() {
        ctx = trace::start_span(ctx, "cloud.google.com/go/storage.IAM.Get")
        defer function() {
            trace::end_span(ctx, err)
        }()
        let o = make_storage_opts(true, c.retry, c.user_project)
        (p, err) = c.client.tc.get_iam_policy(ctx, resource, requested_policy_version, o...)
        return
    }()
    return (p, err)
}

export function (c: &IamClient).set(mutable ctx: context::Context, resource: string, p: &iampb::Policy) -> Error {
    let mutable err: Error = nil
    function() {
        ctx = trace::start_span(ctx, "cloud.google.com/go/storage.IAM.Set")
        defer function() {
            trace::end_span(ctx, err)
        }()
        let is_idempotent = p.etag.length() > 0
        let o = make_storage_opts(is_idempotent, c.retry, c.user_project)
        err = c.client.tc.set_iam_policy(ctx, resource, p, o...)
        return
    }()
    return err
}

export function (c: &IamClient).test(mutable ctx: context::Context, resource: string, perms: [string]) -> ([string], Error) {
    let mutable permissions: [string] = nil
    let mutable err: Error = nil
    function() {
        ctx = trace::start_span(ctx, "cloud.google.com/go/storage.IAM.Test")
        defer function() {
            trace::end_span(ctx, err)
        }()
        let o = make_storage_opts(true, c.retry, c.user_project)
        (permissions, err) = c.client.tc.test_iam_permissions(ctx, resource, perms, o...)
        return
    }()
    return (permissions, err)
}

function iam_to_storage_policy(ip: &iampb::Policy) -> &raw::Policy {
    return &raw::Policy { bindings: iam_to_storage_bindings(ip.bindings), etag: (ip.etag as string), version: (ip.version as int64) }
}

function iam_to_storage_bindings(ibs: [&iampb::Binding]) -> [&raw::PolicyBindings] {
    let mutable rbs: [&raw::PolicyBindings] = nil
    for ib in ibs {
        rbs = rbs.appending(&raw::PolicyBindings { role: ib.role, members: ib.members, condition: iam_to_storage_condition(ib.condition) })
    }
    return rbs
}

function iam_to_storage_condition(exprpb: &expr::Expr) -> &raw::Expr {
    if exprpb == nil {
        return nil
    }
    return &raw::Expr { expression: exprpb.expression, description: exprpb.description, location: exprpb.location, title: exprpb.title }
}

function iam_from_storage_policy(rp: &raw::Policy) -> &iampb::Policy {
    return &iampb::Policy { bindings: iam_from_storage_bindings(rp.bindings), etag: (rp.etag as [byte]) }
}

function iam_from_storage_bindings(rbs: [&raw::PolicyBindings]) -> [&iampb::Binding] {
    let mutable ibs: [&iampb::Binding] = nil
    for rb in rbs {
        ibs = ibs.appending(&iampb::Binding { role: rb.role, members: rb.members, condition: iam_from_storage_condition(rb.condition) })
    }
    return ibs
}

function iam_from_storage_condition(rawexpr: &raw::Expr) -> &expr::Expr {
    if rawexpr == nil {
        return nil
    }
    return &expr::Expr { expression: rawexpr.expression, description: rawexpr.description, location: rawexpr.location, title: rawexpr.title }
}
