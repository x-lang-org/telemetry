// Copyright 2014 Google LLC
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
import net.http
import reflect
import "cloud.google.com/go/internal/trace"
import "cloud.google.com/go/storage/internal/apiv2/stubs" as storagepb
import "google.golang.org/api/storage/v1" as raw

// ACLRole is the level of access to grant.
export type ACLRole = string

export const ROLE_OWNER: ACLRole = "OWNER"
export const ROLE_READER: ACLRole = "READER"
export const ROLE_WRITER: ACLRole = "WRITER"

// ACLEntity refers to a user or group.
// They are sometimes referred to as grantees.
//
// It could be in the form of:
// "user-<userId>", "user-<email>", "group-<groupId>", "group-<email>",
// "domain-<domain>" and "project-team-<projectId>".
//
// Or one of the predefined constants: AllUsers, AllAuthenticatedUsers.
export type ACLEntity = string

export const ALL_USERS: ACLEntity = "allUsers"
export const ALL_AUTHENTICATED_USERS: ACLEntity = "allAuthenticatedUsers"

// ACLRule represents a grant for a role to an entity (user, group or team) for a
// Google Cloud Storage object or bucket.
export struct ACLRule {
    export entity: ACLEntity `json:"Entity" xml:"Entity,xdefault"`,
    export entity_id: string `json:"EntityID" xml:"EntityID,xdefault"`,
    export role: ACLRole `json:"Role" xml:"Role,xdefault"`,
    export domain: string `json:"Domain" xml:"Domain,xdefault"`,
    export email: string `json:"Email" xml:"Email,xdefault"`,
    export project_team: &ProjectTeam `json:"ProjectTeam" xml:"ProjectTeam,xdefault"`,
}

// ProjectTeam is the project team associated with the entity, if any.
export struct ProjectTeam {
    export project_number: string `json:"ProjectNumber" xml:"ProjectNumber,xdefault"`,
    export team: string `json:"Team" xml:"Team,xdefault"`,
}

// ACLHandle provides operations on an access control list for a Google Cloud Storage bucket or object.
// ACLHandle on an object operates on the latest generation of that object by default.
// Selecting a specific generation of an object is not currently supported by the client.
export struct ACLHandle {
    c: &Client,
    bucket: string,
    object: string,
    is_default: boolean,
    user_project: string,
    retry: &RetryConfig,
}

// Delete permanently deletes the ACL entry for the given entity.
export function (a: &ACLHandle).delete(mutable ctx: context::Context, entity: ACLEntity) -> Error {
    let mutable err: Error = nil
    function() {
        ctx = trace::start_span(ctx, "cloud.google.com/go/storage.ACL.Delete")
        defer function() {
            trace::end_span(ctx, err)
        }()
        if a.object != "" {
            err = a.object_delete(ctx, entity)
            return
        }
        if a.is_default {
            err = a.bucket_default_delete(ctx, entity)
            return
        }
        err = a.bucket_delete(ctx, entity)
        return
    }()
    return err
}

// Set sets the role for the given entity.
export function (a: &ACLHandle).set(mutable ctx: context::Context, entity: ACLEntity, role: ACLRole) -> Error {
    let mutable err: Error = nil
    function() {
        ctx = trace::start_span(ctx, "cloud.google.com/go/storage.ACL.Set")
        defer function() {
            trace::end_span(ctx, err)
        }()
        if a.object != "" {
            err = a.object_set(ctx, entity, role, false)
            return
        }
        if a.is_default {
            err = a.object_set(ctx, entity, role, true)
            return
        }
        err = a.bucket_set(ctx, entity, role)
        return
    }()
    return err
}

// List retrieves ACL entries.
export function (a: &ACLHandle).list(mutable ctx: context::Context) -> ([ACLRule], Error) {
    let mutable rules: [ACLRule] = nil
    let mutable err: Error = nil
    function() {
        ctx = trace::start_span(ctx, "cloud.google.com/go/storage.ACL.List")
        defer function() {
            trace::end_span(ctx, err)
        }()
        if a.object != "" {
            (rules, err) = a.object_list(ctx)
            return
        }
        if a.is_default {
            (rules, err) = a.bucket_default_list(ctx)
            return
        }
        (rules, err) = a.bucket_list(ctx)
        return
    }()
    return (rules, err)
}

function (a: &ACLHandle).bucket_default_list(ctx: context::Context) -> ([ACLRule], Error) {
    let opts = make_storage_opts(true, a.retry, a.user_project)
    return a.c.tc.list_default_object_ac_ls(ctx, a.bucket, opts...)
}

function (a: &ACLHandle).bucket_default_delete(ctx: context::Context, entity: ACLEntity) -> Error {
    let opts = make_storage_opts(false, a.retry, a.user_project)
    return a.c.tc.delete_default_object_acl(ctx, a.bucket, entity, opts...)
}

function (a: &ACLHandle).bucket_list(ctx: context::Context) -> ([ACLRule], Error) {
    let opts = make_storage_opts(true, a.retry, a.user_project)
    return a.c.tc.list_bucket_ac_ls(ctx, a.bucket, opts...)
}

function (a: &ACLHandle).bucket_set(ctx: context::Context, entity: ACLEntity, role: ACLRole) -> Error {
    let opts = make_storage_opts(false, a.retry, a.user_project)
    return a.c.tc.update_bucket_acl(ctx, a.bucket, entity, role, opts...)
}

function (a: &ACLHandle).bucket_delete(ctx: context::Context, entity: ACLEntity) -> Error {
    let opts = make_storage_opts(false, a.retry, a.user_project)
    return a.c.tc.delete_bucket_acl(ctx, a.bucket, entity, opts...)
}

function (a: &ACLHandle).object_list(ctx: context::Context) -> ([ACLRule], Error) {
    let opts = make_storage_opts(true, a.retry, a.user_project)
    return a.c.tc.list_object_ac_ls(ctx, a.bucket, a.object, opts...)
}

function (a: &ACLHandle).object_set(ctx: context::Context, entity: ACLEntity, role: ACLRole, is_bucket_default: boolean) -> Error {
    let opts = make_storage_opts(false, a.retry, a.user_project)
    if is_bucket_default {
        return a.c.tc.update_default_object_acl(ctx, a.bucket, entity, role, opts...)
    }
    return a.c.tc.update_object_acl(ctx, a.bucket, a.object, entity, role, opts...)
}

function (a: &ACLHandle).object_delete(ctx: context::Context, entity: ACLEntity) -> Error {
    let opts = make_storage_opts(false, a.retry, a.user_project)
    return a.c.tc.delete_object_acl(ctx, a.bucket, a.object, entity, opts...)
}

function (a: &ACLHandle).configure_call(ctx: context::Context, call: interface { function header() -> http::Header }) {
    let vc = reflect::value_of(call)
    vc.method_by_name("context").call(([reflect::Value]) { reflect::value_of(ctx) })
    if a.user_project != "" {
        vc.method_by_name("user_project").call(([reflect::Value]) { reflect::value_of(a.user_project) })
    }
    set_client_header(call.header())
}

function to_object_acl_rules(items: [&raw::ObjectAccessControl]) -> [ACLRule] {
    let mutable rs: [ACLRule] = nil
    for item in items {
        rs = rs.appending(to_object_acl_rule(item))
    }
    return rs
}

function to_object_acl_rules_from_proto(items: [&storagepb::ObjectAccessControl]) -> [ACLRule] {
    let mutable rs: [ACLRule] = nil
    for item in items {
        rs = rs.appending(to_object_acl_rule_from_proto(item))
    }
    return rs
}

function to_bucket_acl_rules(items: [&raw::BucketAccessControl]) -> [ACLRule] {
    let mutable rs: [ACLRule] = nil
    for item in items {
        rs = rs.appending(to_bucket_acl_rule(item))
    }
    return rs
}

function to_bucket_acl_rules_from_proto(items: [&storagepb::BucketAccessControl]) -> [ACLRule] {
    let mutable rs: [ACLRule] = nil
    for item in items {
        rs = rs.appending(to_bucket_acl_rule_from_proto(item))
    }
    return rs
}

function to_object_acl_rule(a: &raw::ObjectAccessControl) -> ACLRule {
    return ACLRule { entity: (a.entity as ACLEntity), entity_id: a.entity_id, role: (a.role as ACLRole), domain: a.domain, email: a.email, project_team: to_object_project_team(a.project_team) }
}

function to_object_acl_rule_from_proto(a: &storagepb::ObjectAccessControl) -> ACLRule {
    return ACLRule { entity: (a.get_entity() as ACLEntity), entity_id: a.get_entity_id(), role: (a.get_role() as ACLRole), domain: a.get_domain(), email: a.get_email(), project_team: to_project_team_from_proto(a.get_project_team()) }
}

function to_bucket_acl_rule(a: &raw::BucketAccessControl) -> ACLRule {
    return ACLRule { entity: (a.entity as ACLEntity), entity_id: a.entity_id, role: (a.role as ACLRole), domain: a.domain, email: a.email, project_team: to_bucket_project_team(a.project_team) }
}

function to_bucket_acl_rule_from_proto(a: &storagepb::BucketAccessControl) -> ACLRule {
    return ACLRule { entity: (a.get_entity() as ACLEntity), entity_id: a.get_entity_id(), role: (a.get_role() as ACLRole), domain: a.get_domain(), email: a.get_email(), project_team: to_project_team_from_proto(a.get_project_team()) }
}

function to_raw_object_acl(rules: [ACLRule]) -> [&raw::ObjectAccessControl] {
    if rules.length() == 0 {
        return nil
    }
    let mutable r = ([&raw::ObjectAccessControl])::with_capacity(rules.length())
    for rule in rules {
        r = r.appending(rule.to_raw_object_access_control(""))
    }
    return r
}

function to_proto_object_acl(rules: [ACLRule]) -> [&storagepb::ObjectAccessControl] {
    if rules.length() == 0 {
        return nil
    }
    let mutable r = ([&storagepb::ObjectAccessControl])::with_capacity(rules.length())
    for rule in rules {
        r = r.appending(rule.to_proto_object_access_control(""))
    }
    return r
}

function to_raw_bucket_acl(rules: [ACLRule]) -> [&raw::BucketAccessControl] {
    if rules.length() == 0 {
        return nil
    }
    let mutable r = ([&raw::BucketAccessControl])::with_capacity(rules.length())
    for rule in rules {
        r = r.appending(rule.to_raw_bucket_access_control(""))
    }
    return r
}

function to_proto_bucket_acl(rules: [ACLRule]) -> [&storagepb::BucketAccessControl] {
    if rules.length() == 0 {
        return nil
    }
    let mutable r = ([&storagepb::BucketAccessControl])::with_capacity(rules.length())
    for rule in rules {
        r = r.appending(rule.to_proto_bucket_access_control())
    }
    return r
}

function (r: ACLRule).to_raw_bucket_access_control(bucket: string) -> &raw::BucketAccessControl {
    return &raw::BucketAccessControl { bucket: bucket, entity: (r.entity as string), role: (r.role as string) }
}

function (r: ACLRule).to_raw_object_access_control(bucket: string) -> &raw::ObjectAccessControl {
    return &raw::ObjectAccessControl { bucket: bucket, entity: (r.entity as string), role: (r.role as string) }
}

function (r: ACLRule).to_proto_object_access_control(bucket: string) -> &storagepb::ObjectAccessControl {
    return &storagepb::ObjectAccessControl { entity: (r.entity as string), role: (r.role as string) }
}

function (r: ACLRule).to_proto_bucket_access_control() -> &storagepb::BucketAccessControl {
    return &storagepb::BucketAccessControl { entity: (r.entity as string), role: (r.role as string) }
}

function to_bucket_project_team(p: &raw::BucketAccessControlProjectTeam) -> &ProjectTeam {
    if p == nil {
        return nil
    }
    return &ProjectTeam { project_number: p.project_number, team: p.team }
}

function to_project_team_from_proto(p: &storagepb::ProjectTeam) -> &ProjectTeam {
    if p == nil {
        return nil
    }
    return &ProjectTeam { project_number: p.get_project_number(), team: p.get_team() }
}

function to_object_project_team(p: &raw::ObjectAccessControlProjectTeam) -> &ProjectTeam {
    if p == nil {
        return nil
    }
    return &ProjectTeam { project_number: p.project_number, team: p.team }
}
