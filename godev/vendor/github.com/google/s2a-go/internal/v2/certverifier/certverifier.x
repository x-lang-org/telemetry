/*
 *
 * Copyright 2022 Google LLC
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

// Package certverifier offloads verifications to S2Av2.

module certverifier

import crypto.x509
import fmt
import "github.com/google/s2a-go/stream"
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/grpclog"
import "github.com/google/s2a-go/internal/proto/v2/s2a_go_proto" as s2av2pb

// VerifyClientCertificateChain builds a SessionReq, sends it to S2Av2 and
// receives a SessionResp.
export function verify_client_certificate_chain(verification_mode: s2av2pb::ValidatePeerCertificateChainReq_VerificationMode, s2_a_stream: stream::S2AStream) -> (raw_certs: [[byte]], verified_chains: [[&x509::Certificate]]) -> Error {
    return function(raw_certs: [[byte]], verified_chains: [[&x509::Certificate]]) -> Error {
        if grpclog::v(1) {
            grpclog::infof("Sending request to S2Av2 for client peer cert chain validation.")
        }
        {
            let err = s2_a_stream.send(&s2av2pb::SessionReq { req_oneof: &s2av2pb::SessionReq_ValidatePeerCertificateChainReq { validate_peer_certificate_chain_req: &s2av2pb::ValidatePeerCertificateChainReq { mode: verification_mode, peer_oneof: &s2av2pb::ValidatePeerCertificateChainReq_ClientPeer_ { client_peer: &s2av2pb::ValidatePeerCertificateChainReq_ClientPeer { certificate_chain: raw_certs } } } } })
            if err != nil {
                grpclog::infof("Failed to send request to S2Av2 for client peer cert chain validation.")
                return err
            }
        }
        let (resp, err_1) = s2_a_stream.recv()
        if err_1 != nil {
            grpclog::infof("Failed to receive client peer cert chain validation response from S2Av2.")
            return err_1
        }
        if (resp.get_status() != nil) and (resp.get_status().code != (codes::OK as uint32)) {
            return fmt::errorf("failed to offload client cert verification to S2A: %d, %v", resp.get_status().code, resp.get_status().details)
        }
        if resp.get_validate_peer_certificate_chain_resp().validation_result != s2av2pb::VALIDATE_PEER_CERTIFICATE_CHAIN_RESP_SUCCESS {
            return fmt::errorf("client cert verification failed: %v", resp.get_validate_peer_certificate_chain_resp().validation_details)
        }
        return nil
    }
}

// VerifyServerCertificateChain builds a SessionReq, sends it to S2Av2 and
// receives a SessionResp.
export function verify_server_certificate_chain(hostname: string, verification_mode: s2av2pb::ValidatePeerCertificateChainReq_VerificationMode, s2_a_stream: stream::S2AStream, server_authorization_policy: [byte]) -> (raw_certs: [[byte]], verified_chains: [[&x509::Certificate]]) -> Error {
    return function(raw_certs: [[byte]], verified_chains: [[&x509::Certificate]]) -> Error {
        if grpclog::v(1) {
            grpclog::infof("Sending request to S2Av2 for server peer cert chain validation.")
        }
        {
            let err = s2_a_stream.send(&s2av2pb::SessionReq { req_oneof: &s2av2pb::SessionReq_ValidatePeerCertificateChainReq { validate_peer_certificate_chain_req: &s2av2pb::ValidatePeerCertificateChainReq { mode: verification_mode, peer_oneof: &s2av2pb::ValidatePeerCertificateChainReq_ServerPeer_ { server_peer: &s2av2pb::ValidatePeerCertificateChainReq_ServerPeer { certificate_chain: raw_certs, server_hostname: hostname, serialized_unrestricted_client_policy: server_authorization_policy } } } } })
            if err != nil {
                grpclog::infof("Failed to send request to S2Av2 for server peer cert chain validation.")
                return err
            }
        }
        let (resp, err_1) = s2_a_stream.recv()
        if err_1 != nil {
            grpclog::infof("Failed to receive server peer cert chain validation response from S2Av2.")
            return err_1
        }
        if (resp.get_status() != nil) and (resp.get_status().code != (codes::OK as uint32)) {
            return fmt::errorf("failed to offload server cert verification to S2A: %d, %v", resp.get_status().code, resp.get_status().details)
        }
        if resp.get_validate_peer_certificate_chain_resp().validation_result != s2av2pb::VALIDATE_PEER_CERTIFICATE_CHAIN_RESP_SUCCESS {
            return fmt::errorf("server cert verification failed: %v", resp.get_validate_peer_certificate_chain_resp().validation_details)
        }
        return nil
    }
}
