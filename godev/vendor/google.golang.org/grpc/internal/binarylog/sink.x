/*
 *
 * Copyright 2018 gRPC authors.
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

module binarylog

import bufio
import encoding.binary
import io
import sync
import time
import "google.golang.org/grpc/binarylog/grpc_binarylog_v1" as binlogpb
import "google.golang.org/protobuf/proto"

// DefaultSink is the sink where the logs will be written to. It's exported
// for the binarylog package to update.
export let default_sink: Sink = &NoopSink {}

// Sink writes log entry into the binary log sink.
//
// sink is a copy of the exported binarylog.Sink, to avoid circular dependency.
export interface Sink {
    function write(&binlogpb::GrpcLogEntry) -> Error
    function close() -> Error
}

struct NoopSink {
}

export function (ns: &NoopSink).write(_: &binlogpb::GrpcLogEntry) -> Error {
    return nil
}

export function (ns: &NoopSink).close() -> Error {
    return nil
}

// newWriterSink creates a binary log sink with the given writer.
//
// Write() marshals the proto message and writes it to the given writer. Each
// message is prefixed with a 4 byte big endian unsigned integer as the length.
//
// No buffer is done, Close() doesn't try to close the writer.
function new_writer_sink(w: io::Writer) -> Sink {
    return &WriterSink { out: w }
}

struct WriterSink {
    out: io::Writer,
}

export function (ws: &WriterSink).write(e: &binlogpb::GrpcLogEntry) -> Error {
    let (b, err) = proto::marshal(e)
    if err != nil {
        grpclog_logger.errorf("binary logging: failed to marshal proto message: %v", err)
        return err
    }
    let hdr = ([byte])::with_length(4)
    binary::big_endian.put_uint32(hdr, (b.length() as uint32))
    {
        let (_, err_1) = ws.out.write(hdr)
        if err_1 != nil {
            return err_1
        }
    }
    {
        let (_, err_2) = ws.out.write(b)
        if err_2 != nil {
            return err_2
        }
    }
    return nil
}

export function (ws: &WriterSink).close() -> Error {
    return nil
}

struct BufferedSink {
    mu: sync::Mutex,
    closer: io::Closer,
    out: Sink,
    buf: &bufio::Writer,
    flusher_started: boolean,
    write_ticker: &time::Ticker,
    done: Channel<struct {}>,
}

export function (mutable fs: &BufferedSink).write(e: &binlogpb::GrpcLogEntry) -> Error {
    fs.mu.lock()
    defer fs.mu.unlock()
    if not fs.flusher_started {
        fs.start_flush_goroutine()
        fs.flusher_started = true
    }
    {
        let err = fs.out.write(e)
        if err != nil {
            return err
        }
    }
    return nil
}

const BUF_FLUSH_DURATION = 60 * time::SECOND

function (mutable fs: &BufferedSink).start_flush_goroutine() {
    fs.write_ticker = time::new_ticker(BUF_FLUSH_DURATION)
    concurrently { function() {
        loop {
            wait race {
                fs.done.receive() => {
                    return
                }
                fs.write_ticker.c.receive() => {
                }
            }
            fs.mu.lock()
            {
                let err = fs.buf.flush()
                if err != nil {
                    grpclog_logger.warningf("failed to flush to Sink: %v", err)
                }
            }
            fs.mu.unlock()
        }
    }() }
}

export function (fs: &BufferedSink).close() -> Error {
    fs.mu.lock()
    defer fs.mu.unlock()
    if fs.write_ticker != nil {
        fs.write_ticker.stop()
    }
    close(fs.done)
    {
        let err = fs.buf.flush()
        if err != nil {
            grpclog_logger.warningf("failed to flush to Sink: %v", err)
        }
    }
    {
        let err_1 = fs.closer.close()
        if err_1 != nil {
            grpclog_logger.warningf("failed to close the underlying WriterCloser: %v", err_1)
        }
    }
    {
        let err_2 = fs.out.close()
        if err_2 != nil {
            grpclog_logger.warningf("failed to close the Sink: %v", err_2)
        }
    }
    return nil
}

// NewBufferedSink creates a binary log sink with the given WriteCloser.
//
// Write() marshals the proto message and writes it to the given writer. Each
// message is prefixed with a 4 byte big endian unsigned integer as the length.
//
// Content is kept in a buffer, and is flushed every 60 seconds.
//
// Close closes the WriteCloser.
export function new_buffered_sink(o: io::WriteCloser) -> Sink {
    let buf_w = bufio::new_writer(o)
    return &BufferedSink { closer: o, out: new_writer_sink(buf_w), buf: buf_w, done: Channel<struct {}>::new() }
}
