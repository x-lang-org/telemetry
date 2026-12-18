/*
 *
 * Copyright 2021 Google LLC
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     https://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 *
 */

module record

import context
import fmt
import sync
import time
import "github.com/google/s2a-go/internal/handshaker/service"
import "github.com/google/s2a-go/internal/proto/common_go_proto" as commonpb
import "github.com/google/s2a-go/internal/proto/s2a_go_proto" as s2apb
import "github.com/google/s2a-go/internal/tokenmanager"
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/grpclog"

// sessionTimeout is the timeout for creating a session with the S2A handshaker
// service.
const SESSION_TIMEOUT = time::SECOND * 5

// s2aTicketSender sends session tickets to the S2A handshaker service.
interface S2aTicketSender {
    private function send_tickets_to_s2_a(session_tickets: [[byte]], call_complete: Channel<boolean>)
}

// ticketStream is the stream used to send and receive session information.
interface TicketStream {
    function send(&s2apb::SessionReq) -> Error
    function recv() -> (&s2apb::SessionResp, Error)
}

struct TicketSender {
    hs_addr: string,
    connection_id: uint64,
    local_identity: &commonpb::Identity,
    token_manager: tokenmanager::AccessTokenManager,
    ensure_process_session_tickets: &sync::WaitGroup,
}

// sendTicketsToS2A sends the given sessionTickets to the S2A handshaker
// service. This is done asynchronously and writes to the error logs if an error
// occurs.
function (t: &TicketSender).send_tickets_to_s2_a(session_tickets: [[byte]], mutable call_complete: Channel<boolean>) {
    if t.ensure_process_session_tickets != nil {
        t.ensure_process_session_tickets.add(1)
    }
    concurrently { function() {
        {
            let mutable err_2 = function() -> Error {
                defer function() {
                    if t.ensure_process_session_tickets != nil {
                        t.ensure_process_session_tickets.done()
                    }
                }()
                let (ctx, cancel) = context::with_timeout(context::background(), SESSION_TIMEOUT)
                defer cancel()
                let (hs_conn, mutable err) = service::dial(ctx, t.hs_addr, nil)
                if err != nil {
                    return err
                }
                let client = s2apb::new_s2_a_service_client(hs_conn)
                let (session, _tmp) = client.set_up_session(ctx)
                err = _tmp
                if err != nil {
                    return err
                }
                defer function() {
                    {
                        let err_1 = session.close_send()
                        if err_1 != nil {
                            grpclog::error_val(err_1)
                        }
                    }
                }()
                return t.write_tickets_to_stream(session, session_tickets)
            }()
            if err_2 != nil {
                grpclog::errorf("failed to send resumption tickets to S2A with identity: %v, %v", t.local_identity, err_2)
            }
        }
        call_complete.send(true)
        close(call_complete)
    }() }
}

// writeTicketsToStream writes the given session tickets to the given stream.
function (t: &TicketSender).write_tickets_to_stream(stream: TicketStream, session_tickets: [[byte]]) -> Error {
    {
        let err = stream.send(&s2apb::SessionReq { req_oneof: &s2apb::SessionReq_ResumptionTicket { resumption_ticket: &s2apb::ResumptionTicketReq { in_bytes: session_tickets, connection_id: t.connection_id, local_identity: t.local_identity } }, auth_mechanisms: t.get_auth_mechanisms() })
        if err != nil {
            return err
        }
    }
    let (session_resp, err_1) = stream.recv()
    if err_1 != nil {
        return err_1
    }
    if session_resp.get_status().get_code() != (codes::OK as uint32) {
        return fmt::errorf("s2a session ticket response had error status: %v, %v", session_resp.get_status().get_code(), session_resp.get_status().get_details())
    }
    return nil
}

function (t: &TicketSender).get_auth_mechanisms() -> [&s2apb::AuthenticationMechanism] {
    if t.token_manager == nil {
        return nil
    }
    if t.local_identity == nil {
        let (token, err) = t.token_manager.default_token()
        if err != nil {
            grpclog::infof("unable to get token for empty local identity: %v", err)
            return nil
        }
        return ([&s2apb::AuthenticationMechanism]) { &s2apb::AuthenticationMechanism { mechanism_oneof: &s2apb::AuthenticationMechanism_Token { token: token } } }
    }
    let (token_1, err_1) = t.token_manager.token(t.local_identity)
    if err_1 != nil {
        grpclog::infof("unable to get token for local identity %v: %v", t.local_identity, err_1)
        return nil
    }
    return ([&s2apb::AuthenticationMechanism]) { &s2apb::AuthenticationMechanism { identity: t.local_identity, mechanism_oneof: &s2apb::AuthenticationMechanism_Token { token: token_1 } } }
}
