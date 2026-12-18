// Copyright 2016 Google LLC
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

// Package iam supports the resource-specific operations of Google Cloud
// IAM (Identity and Access Management) for the Google Cloud Libraries.
// See https://cloud.google.com/iam for more about IAM.
//
// Users of the Google Cloud Libraries will typically not use this package
// directly. Instead they will begin with some resource that supports IAM, like
// a pubsub topic, and call its IAM method to get a Handle for that resource.

module iam

import context
import fmt
import time
import "cloud.google.com/go/iam/apiv1/iampb" as pb
import "github.com/googleapis/gax-go/v2" as gax
import "google.golang.org/grpc"
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/metadata"

// client abstracts the IAMPolicy API to allow multiple implementations.
interface Client {
    function get(ctx: context::Context, resource: string) -> (&pb::Policy, Error)
    function set(ctx: context::Context, resource: string, p: &pb::Policy) -> Error
    function test(ctx: context::Context, resource: string, perms: [string]) -> ([string], Error)
    function get_with_version(ctx: context::Context, resource: string, requested_policy_version: int32) -> (&pb::Policy, Error)
}

// grpcClient implements client for the standard gRPC-based IAMPolicy service.
struct GrpcClient {
    c: pb::IAMPolicyClient,
}

let with_retry = gax::with_retry(function() -> gax::Retryer {
    return gax::on_codes(([codes::Code]) { codes::DEADLINE_EXCEEDED, codes::UNAVAILABLE }, gax::Backoff { initial: 100 * time::MILLISECOND, max: 60 * time::SECOND, multiplier: 1.3 })
})

export function (g: &GrpcClient).get(ctx: context::Context, resource: string) -> (&pb::Policy, Error) {
    return g.get_with_version(ctx, resource, 1)
}

export function (g: &GrpcClient).get_with_version(mutable ctx: context::Context, resource: string, requested_policy_version: int32) -> (&pb::Policy, Error) {
    let mutable proto: &pb::Policy = nil
    let md = metadata::pairs("x-goog-request-params", fmt::sprintf("%s=%v", "resource", resource))
    ctx = insert_metadata(ctx, md)
    let mutable err_1 = gax::invoke(ctx, function(ctx_1: context::Context, _: gax::CallSettings) -> Error {
        let mutable err: Error = nil
        (proto, err) = g.c.get_iam_policy(ctx_1, &pb::GetIamPolicyRequest { resource: resource, options: &pb::GetPolicyOptions { requested_policy_version: requested_policy_version } })
        return err
    }, with_retry)
    if err_1 != nil {
        return (nil, err_1)
    }
    return (proto, nil)
}

export function (g: &GrpcClient).set(mutable ctx: context::Context, resource: string, p: &pb::Policy) -> Error {
    let md = metadata::pairs("x-goog-request-params", fmt::sprintf("%s=%v", "resource", resource))
    ctx = insert_metadata(ctx, md)
    return gax::invoke(ctx, function(ctx_1: context::Context, _: gax::CallSettings) -> Error {
        let (_, err) = g.c.set_iam_policy(ctx_1, &pb::SetIamPolicyRequest { resource: resource, policy: p })
        return err
    }, with_retry)
}

export function (g: &GrpcClient).test(mutable ctx: context::Context, resource: string, perms: [string]) -> ([string], Error) {
    let mutable res: &pb::TestIamPermissionsResponse = nil
    let md = metadata::pairs("x-goog-request-params", fmt::sprintf("%s=%v", "resource", resource))
    ctx = insert_metadata(ctx, md)
    let mutable err_1 = gax::invoke(ctx, function(ctx_1: context::Context, _: gax::CallSettings) -> Error {
        let mutable err: Error = nil
        (res, err) = g.c.test_iam_permissions(ctx_1, &pb::TestIamPermissionsRequest { resource: resource, permissions: perms })
        return err
    }, with_retry)
    if err_1 != nil {
        return (nil, err_1)
    }
    return (res.permissions, nil)
}

// A Handle provides IAM operations for a resource.
export struct Handle {
    c: Client,
    resource: string,
}

// A Handle3 provides IAM operations for a resource. It is similar to a Handle, but provides access to newer IAM features (e.g., conditions).
export struct Handle3 {
    c: Client,
    resource: string,
    version: int32,
}

// InternalNewHandle is for use by the Google Cloud Libraries only.
//
// InternalNewHandle returns a Handle for resource.
// The conn parameter refers to a server that must support the IAMPolicy service.
export function internal_new_handle(conn: grpc::ClientConnInterface, resource: string) -> &Handle {
    return internal_new_handle_grpc_client(pb::new_iam_policy_client(conn), resource)
}

// InternalNewHandleGRPCClient is for use by the Google Cloud Libraries only.
//
// InternalNewHandleClient returns a Handle for resource using the given
// grpc service that implements IAM as a mixin
export function internal_new_handle_grpc_client(c: pb::IAMPolicyClient, resource: string) -> &Handle {
    return internal_new_handle_client(&GrpcClient { c: c }, resource)
}

// InternalNewHandleClient is for use by the Google Cloud Libraries only.
//
// InternalNewHandleClient returns a Handle for resource using the given
// client implementation.
export function internal_new_handle_client(c: Client, resource: string) -> &Handle {
    return &Handle { c: c, resource: resource }
}

// V3 returns a Handle3, which is like Handle except it sets
// requestedPolicyVersion to 3 when retrieving a policy and policy.version to 3
// when storing a policy.
export function (h: &Handle).v3() -> &Handle3 {
    return &Handle3 { c: h.c, resource: h.resource, version: 3 }
}

// Policy retrieves the IAM policy for the resource.
export function (h: &Handle).policy(ctx: context::Context) -> (&Policy, Error) {
    let (proto, err) = h.c.get(ctx, h.resource)
    if err != nil {
        return (nil, err)
    }
    return (&Policy { internal_proto: proto }, nil)
}

// SetPolicy replaces the resource's current policy with the supplied Policy.
//
// If policy was created from a prior call to Get, then the modification will
// only succeed if the policy has not changed since the Get.
export function (h: &Handle).set_policy(ctx: context::Context, policy: &Policy) -> Error {
    return h.c.set(ctx, h.resource, policy.internal_proto)
}

// TestPermissions returns the subset of permissions that the caller has on the resource.
export function (h: &Handle).test_permissions(ctx: context::Context, permissions: [string]) -> ([string], Error) {
    return h.c.test(ctx, h.resource, permissions)
}

// A RoleName is a name representing a collection of permissions.
export type RoleName = string

// Common role names.
export const OWNER: RoleName = "roles/owner"
export const EDITOR: RoleName = "roles/editor"
export const VIEWER: RoleName = "roles/viewer"

// AllUsers is a special member that denotes all users, even unauthenticated ones.
export const ALL_USERS = "allUsers"
// AllAuthenticatedUsers is a special member that denotes all authenticated users.
export const ALL_AUTHENTICATED_USERS = "allAuthenticatedUsers"

// A Policy is a list of Bindings representing roles
// granted to members.
//
// The zero Policy is a valid policy with no bindings.
export struct Policy {
    export internal_proto: &pb::Policy `json:"InternalProto" xml:"InternalProto,xdefault"`,
}

// Members returns the list of members with the supplied role.
// The return value should not be modified. Use Add and Remove
// to modify the members of a role.
export function (p: &Policy).members(r: RoleName) -> [string] {
    let b = p.binding(r)
    if b == nil {
        return nil
    }
    return b.members
}

// HasRole reports whether member has role r.
export function (p: &Policy).has_role(member: string, r: RoleName) -> boolean {
    return member_index(member, p.binding(r)) >= 0
}

// Add adds member member to role r if it is not already present.
// A new binding is created if there is no binding for the role.
export function (mutable p: &Policy).add(member: string, r: RoleName) {
    let mutable b = p.binding(r)
    if b == nil {
        if p.internal_proto == nil {
            p.internal_proto = &pb::Policy {}
        }
        p.internal_proto.bindings = p.internal_proto.bindings.appending(&pb::Binding { role: (r as string), members: ([string]) { member } })
        return
    }
    if member_index(member, b) < 0 {
        b.members = b.members.appending(member)
        return
    }
}

// Remove removes member from role r if it is present.
export function (mutable p: &Policy).remove(member: string, r: RoleName) {
    let bi = p.binding_index(r)
    if bi < 0 {
        return
    }
    let mutable bindings = p.internal_proto.bindings
    let mutable b = bindings[bi]
    let mi = member_index(member, b)
    if mi < 0 {
        return
    }
    if b.members.length() == 1 {
        let last = bindings.length() - 1
        bindings[bi] = bindings[last]
        bindings[last] = nil
        p.internal_proto.bindings = bindings[..<last]
        return
    }
    let last_1 = b.members.length() - 1
    b.members[mi] = b.members[last_1]
    b.members[last_1] = ""
    b.members = b.members[..<last_1]
}

// Roles returns the names of all the roles that appear in the Policy.
export function (p: &Policy).roles() -> [RoleName] {
    if p.internal_proto == nil {
        return nil
    }
    let mutable rns: [RoleName] = nil
    for b in p.internal_proto.bindings {
        rns = rns.appending((b.role as RoleName))
    }
    return rns
}

// binding returns the Binding for the suppied role, or nil if there isn't one.
function (p: &Policy).binding(r: RoleName) -> &pb::Binding {
    let i = p.binding_index(r)
    if i < 0 {
        return nil
    }
    return p.internal_proto.bindings[i]
}

function (p: &Policy).binding_index(r: RoleName) -> integer {
    if p.internal_proto == nil {
        return -1
    }
    for (i, b) in p.internal_proto.bindings {
        if b.role == (r as string) {
            return i
        }
    }
    return -1
}

// memberIndex returns the index of m in b's Members, or -1 if not found.
function member_index(m: string, b: &pb::Binding) -> integer {
    if b == nil {
        return -1
    }
    for (i, mm) in b.members {
        if mm == m {
            return i
        }
    }
    return -1
}

// insertMetadata inserts metadata into the given context
function insert_metadata(ctx: context::Context, mds: [metadata::MD]...) -> context::Context {
    let (mutable out, _) = metadata::from_outgoing_context(ctx)
    out = out.copy()
    for md in mds {
        for (k, v) in md {
            out[k] = out[k].extend(v)
        }
    }
    return metadata::new_outgoing_context(ctx, out)
}

// A Policy3 is a list of Bindings representing roles granted to members.
//
// The zero Policy3 is a valid policy with no bindings.
//
// It is similar to a Policy, except a Policy3 provides direct access to the
// list of Bindings.
//
// The policy version is always set to 3.
export struct Policy3 {
    etag: [byte],
    export bindings: [&pb::Binding] `json:"Bindings" xml:"Bindings,xdefault"`,
}

// Policy retrieves the IAM policy for the resource.
//
// requestedPolicyVersion is always set to 3.
export function (h: &Handle3).policy(ctx: context::Context) -> (&Policy3, Error) {
    let (proto, err) = h.c.get_with_version(ctx, h.resource, h.version)
    if err != nil {
        return (nil, err)
    }
    return (&Policy3 { bindings: proto.bindings, etag: proto.etag }, nil)
}

// SetPolicy replaces the resource's current policy with the supplied Policy.
//
// If policy was created from a prior call to Get, then the modification will
// only succeed if the policy has not changed since the Get.
export function (h: &Handle3).set_policy(ctx: context::Context, policy: &Policy3) -> Error {
    return h.c.set(ctx, h.resource, &pb::Policy { bindings: policy.bindings, etag: policy.etag, version: h.version })
}

// TestPermissions returns the subset of permissions that the caller has on the resource.
export function (h: &Handle3).test_permissions(ctx: context::Context, permissions: [string]) -> ([string], Error) {
    return h.c.test(ctx, h.resource, permissions)
}
