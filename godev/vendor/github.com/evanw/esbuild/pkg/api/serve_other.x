//x:build !js || !wasm

module api

import errors
import fmt
import net
import net.http
import os
import path
import sort
import strconv
import strings
import sync
import sync.atomic
import syscall
import time
import "github.com/evanw/esbuild/internal/fs"
import "github.com/evanw/esbuild/internal/helpers"
import "github.com/evanw/esbuild/internal/logger"

struct ApiHandler {
    on_request: (ServeOnRequestArgs) -> unit,
    rebuild: () -> BuildResult,
    stop: () -> unit,
    fs: fs::FS,
    abs_output_dir: string,
    outdir_path_prefix: string,
    public_path: string,
    servedir: string,
    keyfile_to_lower: string,
    certfile_to_lower: string,
    serve_wait_group: sync::WaitGroup,
    active_streams: [Channel<ServerSentEvent>],
    build_summary: BuildSummary,
    mutex: sync::Mutex,
}

struct ServerSentEvent {
    event: string,
    data: string,
}

function escape_for_html(mutable text: string) -> string {
    text = strings::replace_all(text, "&", "&amp;")
    text = strings::replace_all(text, "<", "&lt;")
    text = strings::replace_all(text, ">", "&gt;")
    return text
}

function escape_for_attribute(mutable text: string) -> string {
    text = escape_for_html(text)
    text = strings::replace_all(text, "\"", "&quot;")
    text = strings::replace_all(text, "'", "&apos;")
    return text
}

function (h: &ApiHandler).notify_request(duration: time::Duration, req: &http::Request, status: integer) {
    if h.on_request != nil {
        h.on_request(ServeOnRequestArgs { remote_address: req.remote_addr, method: req.method, path: req.url.path, status: status, time_in_ms: (duration.milliseconds() as integer) })
    }
}

function errors_to_string(errors_1: [Message]) -> string {
    let stderr_options = logger::OutputOptions { include_source: true }
    let terminal_options = logger::TerminalInfo {}
    let sb = strings::Builder {}
    let limit = 5
    for (i, msg) in convert_messages_to_internal(nil, logger::ERROR, errors_1) {
        if i == limit {
            sb.write_string(fmt::sprintf("%d out of %d errors shown\n", limit, errors_1.length()))
            break
        }
        sb.write_string(msg.string(stderr_options, terminal_options))
    }
    return sb.string()
}

export function (h: &ApiHandler).serve_http(res: http::ResponseWriter, req: &http::Request) {
    let start = time::now()
    if (req.method == "GET") and (req.url.path == "/esbuild") and (req.header.get("Accept") == "text/event-stream") {
        h.serve_event_stream(start, req, res)
        return
    }
    let mutable maybe_write_response_body = function(bytes: [byte]) {
        res.write(bytes)
    }
    let is_head = req.method == "HEAD"
    if is_head {
        maybe_write_response_body = function(bytes_1: [byte]) {
            res.write(nil)
        }
    }
    if (is_head or (req.method == "GET")) and strings::has_prefix(req.url.path, "/") {
        res.header().set("Access-Control-Allow-Origin", "*")
        let mutable query_path = path::clean(req.url.path)[1..]
        let result = h.rebuild()
        if result.errors.length() > 0 {
            res.header().set("Content-Type", "text/plain; charset=utf-8")
            concurrently { h.notify_request(time::since(start), req, http::STATUS_SERVICE_UNAVAILABLE) }
            res.write_header(http::STATUS_SERVICE_UNAVAILABLE)
            maybe_write_response_body((errors_to_string(result.errors) as [byte]))
            return
        }
        let mutable kind: fs::EntryKind = 0
        let mutable file_contents: fs::OpenedFile = nil
        let mutable dir_entries = ({string: boolean})::new()
        let mutable file_entries = ({string: boolean})::new()
        {
            let (outdir_query_path, ok) = strip_dir_prefix(query_path, h.outdir_path_prefix, "/")
            if ok {
                let (result_kind, in_memory_bytes, is_implicit_index_html) = h.match_query_path_to_result(outdir_query_path, &result, dir_entries, file_entries)
                kind = result_kind
                file_contents = &fs::InMemoryOpenedFile { contents: in_memory_bytes }
                if is_implicit_index_html {
                    query_path = path::join(query_path, "index.html")
                }
            } else {
                let mutable p = h.outdir_path_prefix
                while p != "" {
                    let mutable dir: string = ""
                    let mutable base: string = ""
                    {
                        let slash = strings::index_byte(p, '/')
                        if slash == -1 {
                            base = p
                        } else {
                            dir = p[..<slash]
                            base = p[slash + 1..]
                        }
                    }
                    if dir == query_path {
                        kind = fs::DIR_ENTRY
                        dir_entries[base] = true
                        break
                    }
                    p = dir
                }
            }
        }
        if (h.servedir != "") and (kind != fs::FILE_ENTRY) {
            let abs_path = h.fs.join(h.servedir, query_path)
            {
                let abs_dir = h.fs.dir(abs_path)
                if abs_dir != abs_path {
                    {
                        let (entries, err, _) = h.fs.read_directory(abs_dir)
                        if err == nil {
                            {
                                let (entry, _) = entries.get(h.fs.base(abs_path))
                                if (entry != nil) and (entry.kind(h.fs) == fs::FILE_ENTRY) {
                                    if (h.keyfile_to_lower != "") or (h.certfile_to_lower != "") {
                                        {
                                            let to_lower = strings::to_lower(abs_path)
                                            if (to_lower == h.keyfile_to_lower) or (to_lower == h.certfile_to_lower) {
                                                concurrently { h.notify_request(time::since(start), req, http::STATUS_FORBIDDEN) }
                                                res.write_header(http::STATUS_FORBIDDEN)
                                                maybe_write_response_body(("403 - Forbidden" as [byte]))
                                                return
                                            }
                                        }
                                    }
                                    {
                                        let (contents, err_1, _) = h.fs.open_file(abs_path)
                                        if err_1 == nil {
                                            defer contents.close()
                                            file_contents = contents
                                            kind = fs::FILE_ENTRY
                                        } else if err_1 != syscall::ENOENT {
                                            concurrently { h.notify_request(time::since(start), req, http::STATUS_INTERNAL_SERVER_ERROR) }
                                            res.write_header(http::STATUS_INTERNAL_SERVER_ERROR)
                                            maybe_write_response_body((fmt::sprintf("500 - Internal server error: %s", err_1.error()) as [byte]))
                                            return
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        let mutable fallback_index_name: string = ""
        if (h.servedir != "") and (kind != fs::FILE_ENTRY) {
            {
                let (entries_1, err_2, _) = h.fs.read_directory(h.fs.join(h.servedir, query_path))
                if err_2 == nil {
                    kind = fs::DIR_ENTRY
                    for name in entries_1.sorted_keys() {
                        let (entry_1, _) = entries_1.get(name)
                        when entry_1.kind(h.fs) is {
                            fs::DIR_ENTRY => {
                                dir_entries[name] = true
                            }
                            fs::FILE_ENTRY => {
                                file_entries[name] = true
                                if name == "index.html" {
                                    fallback_index_name = name
                                }
                            }
                        }
                    }
                } else if err_2 != syscall::ENOENT {
                    concurrently { h.notify_request(time::since(start), req, http::STATUS_INTERNAL_SERVER_ERROR) }
                    res.write_header(http::STATUS_INTERNAL_SERVER_ERROR)
                    maybe_write_response_body((fmt::sprintf("500 - Internal server error: %s", err_2.error()) as [byte]))
                    return
                }
            }
        }
        if (kind == fs::DIR_ENTRY) and not strings::has_suffix(req.url.path, "/") {
            res.header().set("Location", req.url.path + "/")
            concurrently { h.notify_request(time::since(start), req, http::STATUS_FOUND) }
            res.write_header(http::STATUS_FOUND)
            maybe_write_response_body(nil)
            return
        }
        if (kind == fs::DIR_ENTRY) and (fallback_index_name != "") {
            query_path += "/" + fallback_index_name
            {
                let (contents_1, err_3, _) = h.fs.open_file(h.fs.join(h.servedir, query_path))
                if err_3 == nil {
                    defer contents_1.close()
                    file_contents = contents_1
                    kind = fs::FILE_ENTRY
                } else if err_3 != syscall::ENOENT {
                    concurrently { h.notify_request(time::since(start), req, http::STATUS_INTERNAL_SERVER_ERROR) }
                    res.write_header(http::STATUS_INTERNAL_SERVER_ERROR)
                    maybe_write_response_body((fmt::sprintf("500 - Internal server error: %s", err_3.error()) as [byte]))
                    return
                }
            }
        }
        if kind == fs::FILE_ENTRY {
            let mutable status = http::STATUS_OK
            let file_contents_len = file_contents.len()
            let mutable begin = 0
            let mutable end = file_contents_len
            let mutable is_range = false
            {
                let (range_begin, range_end, ok_1) = parse_range_header(req.header.get("Range"), file_contents_len)
                if ok_1 and (range_begin < range_end) {
                    is_range = true
                    begin = range_begin
                    end = range_end
                    status = http::STATUS_PARTIAL_CONTENT
                }
            }
            let (file_bytes, err_4) = file_contents.read(begin, end)
            if err_4 != nil {
                concurrently { h.notify_request(time::since(start), req, http::STATUS_INTERNAL_SERVER_ERROR) }
                res.write_header(http::STATUS_INTERNAL_SERVER_ERROR)
                maybe_write_response_body((fmt::sprintf("500 - Internal server error: %s", err_4.error()) as [byte]))
                return
            }
            {
                let content_type = helpers::mime_type_by_extension(path::ext(query_path))
                if content_type != "" {
                    res.header().set("Content-Type", content_type)
                } else {
                    res.header().set("Content-Type", "application/octet-stream")
                }
            }
            if is_range {
                res.header().set("Content-Range", fmt::sprintf("bytes %d-%d/%d", begin, end - 1, file_contents_len))
            }
            res.header().set("Content-Length", fmt::sprintf("%d", file_bytes.length()))
            concurrently { h.notify_request(time::since(start), req, status) }
            res.write_header(status)
            maybe_write_response_body(file_bytes)
            return
        }
        if kind == fs::DIR_ENTRY {
            let html = respond_with_dir_list(query_path, dir_entries, file_entries)
            res.header().set("Content-Type", "text/html; charset=utf-8")
            res.header().set("Content-Length", fmt::sprintf("%d", html.length()))
            concurrently { h.notify_request(time::since(start), req, http::STATUS_OK) }
            maybe_write_response_body(html)
            return
        }
    }
    res.header().set("Content-Type", "text/plain; charset=utf-8")
    concurrently { h.notify_request(time::since(start), req, http::STATUS_NOT_FOUND) }
    res.write_header(http::STATUS_NOT_FOUND)
    maybe_write_response_body(("404 - Not Found" as [byte]))
}

// This exposes an event stream to clients using server-sent events:
// https://developer.mozilla.org/en-US/docs/Web/API/Server-sent_events
function (mutable h: &ApiHandler).serve_event_stream(start: time::Time, req: &http::Request, res: http::ResponseWriter) {
    {
        let (flusher, ok) = try_as<http::Flusher>(res)
        if ok {
            {
                let (closer, ok_1) = try_as<http::CloseNotifier>(res)
                if ok_1 {
                    let stream = Channel<ServerSentEvent>::new()
                    h.mutex.lock()
                    h.active_streams = h.active_streams.appending(stream)
                    h.mutex.unlock()
                    res.header().set("Content-Type", "text/event-stream")
                    res.header().set("Connection", "keep-alive")
                    res.header().set("Cache-Control", "no-cache")
                    res.header().set("Access-Control-Allow-Origin", "*")
                    concurrently { h.notify_request(time::since(start), req, http::STATUS_OK) }
                    res.write_header(http::STATUS_OK)
                    res.write(("retry: 500\n" as [byte]))
                    flusher.flush()
                    let mutable stream_was_closed = Channel<struct {}>::new(1)
                    concurrently { function() {
                        loop {
                            let mutable msg: [byte] = nil
                            wait race {
                                let (next, ok_2) = stream.receive() => {
                                    if not ok_2 {
                                        stream_was_closed.send(struct {} {})
                                        return
                                    }
                                    msg = (fmt::sprintf("event: %s\ndata: %s\n\n", next.event, next.data) as [byte])
                                }
                                time::after(30 * time::SECOND).receive() => {
                                    msg = (":\n\n" as [byte])
                                }
                            }
                            {
                                let (_, err) = res.write(msg)
                                if err != nil {
                                    return
                                }
                            }
                            flusher.flush()
                        }
                    }() }
                    wait race {
                        closer.close_notify().receive() => {
                        }
                        stream_was_closed.receive() => {
                        }
                    }
                    h.mutex.lock()
                    for i in 0..<h.active_streams.length() {
                        if h.active_streams[i] == stream {
                            let end = h.active_streams.length() - 1
                            h.active_streams[i] = h.active_streams[end]
                            h.active_streams = h.active_streams[..<end]
                            close(stream)
                            break
                        }
                    }
                    h.mutex.unlock()
                    return
                }
            }
        }
    }
    concurrently { h.notify_request(time::since(start), req, http::STATUS_INTERNAL_SERVER_ERROR) }
    res.write_header(http::STATUS_INTERNAL_SERVER_ERROR)
    res.write(("500 - Event stream error" as [byte]))
}

function (mutable h: &ApiHandler).broadcast_build_result(result: BuildResult, new_summary: BuildSummary) {
    h.mutex.lock()
    let mutable added: [string] = nil
    let mutable removed: [string] = nil
    let mutable updated: [string] = nil
    let url_for_path = function(abs_path: string) -> (string, boolean) {
        {
            let (mutable rel_path, ok) = strip_dir_prefix(abs_path, h.abs_output_dir, "\\/")
            if ok {
                rel_path = strings::replace_all(rel_path, "\\", "/")
                rel_path = path::join(h.outdir_path_prefix, rel_path)
                let public_path = h.public_path
                let mutable slash = "/"
                if (public_path != "") and strings::has_suffix(h.public_path, "/") {
                    slash = ""
                }
                return (fmt::sprintf("%s%s%s", public_path, slash, rel_path), true)
            }
        }
        return ("", false)
    }
    if result.errors.length() == 0 {
        let old_summary = h.build_summary
        h.build_summary = new_summary
        for (abs_path_1, new_hash) in new_summary {
            {
                let (old_hash, ok_1) = old_summary[abs_path_1]
                if not ok_1 {
                    {
                        let (url, ok_2) = url_for_path(abs_path_1)
                        if ok_2 {
                            added = added.appending(url)
                        }
                    }
                } else if new_hash != old_hash {
                    {
                        let (url_1, ok_3) = url_for_path(abs_path_1)
                        if ok_3 {
                            updated = updated.appending(url_1)
                        }
                    }
                }
            }
        }
        for (abs_path_2, _) in old_summary {
            {
                let (_, ok_4) = new_summary[abs_path_2]
                if not ok_4 {
                    {
                        let (url_2, ok_5) = url_for_path(abs_path_2)
                        if ok_5 {
                            removed = removed.appending(url_2)
                        }
                    }
                }
            }
        }
    }
    if (added.length() > 0) or (removed.length() > 0) or (updated.length() > 0) {
        sort::strings(added)
        sort::strings(removed)
        sort::strings(updated)
        let sb: strings::Builder = strings::Builder {}
        sb.write_string("{\"added\":[")
        for (i, path_1) in added {
            if i > 0 {
                sb.write_rune(',')
            }
            sb.write(helpers::quote_for_json(path_1, false))
        }
        sb.write_string("],\"removed\":[")
        for (i_1, path_2) in removed {
            if i_1 > 0 {
                sb.write_rune(',')
            }
            sb.write(helpers::quote_for_json(path_2, false))
        }
        sb.write_string("],\"updated\":[")
        for (i_2, path_3) in updated {
            if i_2 > 0 {
                sb.write_rune(',')
            }
            sb.write(helpers::quote_for_json(path_3, false))
        }
        sb.write_string("]}")
        let json = sb.string()
        for stream in h.active_streams {
            stream.send(ServerSentEvent { event: "change", data: json })
        }
    }
    h.mutex.unlock()
}

// Handle enough of the range specification so that video playback works in Safari
function parse_range_header(mutable r: string, content_length: integer) -> (integer, integer, boolean) {
    if strings::has_prefix(r, "bytes=") {
        r = r["bytes=".length()..]
        {
            let dash = strings::index_byte(r, '-')
            if dash != -1 {
                {
                    let (begin, ok) = parse_range_int(r[..<dash], content_length - 1)
                    if ok {
                        {
                            let (end, ok_1) = parse_range_int(r[dash + 1..], content_length - 1)
                            if ok_1 {
                                return (begin, end + 1, true)
                            }
                        }
                    }
                }
            }
        }
    }
    return (0, 0, false)
}

function parse_range_int(text: string, max_value: integer) -> (integer, boolean) {
    if text == "" {
        return (0, false)
    }
    let mutable value = 0
    for c in text {
        if (c < '0') or (c > '9') {
            return (0, false)
        }
        value = (value * 10) + ((c - '0') as integer)
        if value > max_value {
            return (0, false)
        }
    }
    return (value, true)
}

function (h: &ApiHandler).match_query_path_to_result(query_path: string, result: &BuildResult, mutable dir_entries: {string: boolean}, mutable file_entries: {string: boolean}) -> (fs::EntryKind, [byte], boolean) {
    let mutable query_is_dir = false
    let mutable query_dir = query_path
    if query_dir != "" {
        query_dir += "/"
    }
    for file in result.output_files {
        {
            let (mutable rel_path, ok) = h.fs.rel(h.abs_output_dir, file.path)
            if ok {
                rel_path = strings::replace_all(rel_path, "\\", "/")
                if rel_path == query_path {
                    return (fs::FILE_ENTRY, file.contents, false)
                }
                {
                    let (dir, base) = path::split(rel_path)
                    if (base == "index.html") and (query_dir == dir) {
                        return (fs::FILE_ENTRY, file.contents, true)
                    }
                }
                if strings::has_prefix(rel_path, query_dir) {
                    let entry = rel_path[query_dir.length()..]
                    query_is_dir = true
                    {
                        let slash = strings::index_byte(entry, '/')
                        if slash == -1 {
                            file_entries[entry] = true
                        } else {
                            {
                                let dir_1 = entry[..<slash]
                                if not dir_entries[dir_1] {
                                    dir_entries[dir_1] = true
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    if query_is_dir {
        return (fs::DIR_ENTRY, nil, false)
    }
    return (0, nil, false)
}

function respond_with_dir_list(mutable query_path: string, dir_entries: {string: boolean}, file_entries: {string: boolean}) -> [byte] {
    query_path = "/" + query_path
    let mutable query_dir = query_path
    if query_dir != "/" {
        query_dir += "/"
    }
    let html = strings::Builder {}
    html.write_string("<!doctype html>\n")
    html.write_string("<meta charset=\"utf8\">\n")
    html.write_string("<style>\n")
    html.write_string("body { margin: 30px; color: #222; background: #fff; font: 16px/22px sans-serif; }\n")
    html.write_string("a { color: inherit; text-decoration: none; }\n")
    html.write_string("a:hover { text-decoration: underline; }\n")
    html.write_string("a:visited { color: #777; }\n")
    html.write_string("@media (prefers-color-scheme: dark) {\n")
    html.write_string("  body { color: #fff; background: #222; }\n")
    html.write_string("  a:visited { color: #aaa; }\n")
    html.write_string("}\n")
    html.write_string("</style>\n")
    html.write_string("<title>Directory: ")
    html.write_string(escape_for_html(query_dir))
    html.write_string("</title>\n")
    html.write_string("<h1>Directory: ")
    let mutable parts: [string] = nil
    if query_path == "/" {
        parts = ([string]) { "" }
    } else {
        parts = strings::split(query_path, "/")
    }
    for (i, part) in parts {
        if (i + 1) < parts.length() {
            html.write_string("<a href=\"")
            html.write_string(escape_for_html(strings::join(parts[..<i + 1], "/")))
            html.write_string("/\">")
        }
        html.write_string(escape_for_html(part))
        html.write_string("/")
        if (i + 1) < parts.length() {
            html.write_string("</a>")
        }
    }
    html.write_string("</h1>\n")
    if query_path != "/" {
        let mutable parent_dir = path::dir(query_path)
        if parent_dir != "/" {
            parent_dir += "/"
        }
        html.write_string(fmt::sprintf("<div>📁 <a href=\"%s\">../</a></div>\n", escape_for_attribute(parent_dir)))
    }
    let mutable strings_1 = ([string])::with_capacity(dir_entries.length() + file_entries.length())
    for (entry, _) in dir_entries {
        strings_1 = strings_1.appending(entry)
    }
    sort::strings(strings_1)
    for entry_1 in strings_1 {
        html.write_string(fmt::sprintf("<div>📁 <a href=\"%s/\">%s/</a></div>\n", escape_for_attribute(path::join(query_path, entry_1)), escape_for_html(entry_1)))
    }
    strings_1 = strings_1[..<0]
    for (entry_2, _) in file_entries {
        strings_1 = strings_1.appending(entry_2)
    }
    sort::strings(strings_1)
    for entry_3 in strings_1 {
        html.write_string(fmt::sprintf("<div>📄 <a href=\"%s\">%s</a></div>\n", escape_for_attribute(path::join(query_path, entry_3)), escape_for_html(entry_3)))
    }
    return (html.string() as [byte])
}

// This is used to make error messages platform-independent
function pretty_print_path(fs_1: fs::FS, path_1: string) -> string {
    {
        let (rel_path, ok) = fs_1.rel(fs_1.cwd(), path_1)
        if ok {
            return strings::replace_all(rel_path, "\\", "/")
        }
    }
    return path_1
}

export function (mutable ctx: &InternalContext).serve(mutable serve_options: ServeOptions) -> (ServeResult, Error) {
    ctx.mutex.lock()
    defer ctx.mutex.unlock()
    if ctx.did_dispose {
        return (ServeResult {}, errors::new("Cannot serve a disposed context"))
    }
    if ctx.handler != nil {
        return (ServeResult {}, errors::new("Serve mode has already been enabled"))
    }
    if (serve_options.keyfile != "") != (serve_options.certfile != "") {
        return (ServeResult {}, errors::new("Must specify both key and certificate for HTTPS"))
    }
    if serve_options.servedir != "" {
        {
            let (abs_path, ok) = ctx.real_fs.abs(serve_options.servedir)
            if ok {
                serve_options.servedir = abs_path
            } else {
                return (ServeResult {}, fmt::errorf("Invalid serve path: %s", serve_options.servedir))
            }
        }
    }
    let mutable outdir_path_prefix = ""
    if ctx.args.entry_points.length() > 0 {
        if ctx.args.options.write_to_stdout {
            let mutable what = "entry points"
            if ctx.args.entry_points.length() == 1 {
                what = "an entry point"
            }
            return (ServeResult {}, fmt::errorf("Cannot serve %s without an output path", what))
        }
        if (serve_options.servedir != "") and (ctx.args.options.abs_output_dir != "") {
            let (mutable rel_path, ok_1) = ctx.real_fs.rel(serve_options.servedir, ctx.args.options.abs_output_dir)
            if not ok_1 {
                return (ServeResult {}, fmt::errorf("Cannot compute relative path from %q to %q\n", serve_options.servedir, ctx.args.options.abs_output_dir))
            }
            rel_path = strings::replace_all(rel_path, "\\", "/")
            if (rel_path == "..") or strings::has_prefix(rel_path, "../") {
                return (ServeResult {}, fmt::errorf("Output directory %q must be contained in serve directory %q", pretty_print_path(ctx.real_fs, ctx.args.options.abs_output_dir), pretty_print_path(ctx.real_fs, serve_options.servedir)))
            }
            if rel_path != "." {
                outdir_path_prefix = rel_path
            }
        }
    }
    let mutable listener: net::Listener = nil
    let mutable network = "tcp4"
    let mutable host = "0.0.0.0"
    if serve_options.host != "" {
        host = serve_options.host
        {
            let ip = net::parse_ip(host)
            if (ip == nil) or (ip.to4() == nil) {
                network = "tcp"
            }
        }
    }
    if serve_options.port == 0 {
        {
            let mutable port = 8000
            while port <= 8009 {
                {
                    let (mutable result, mutable err) = net::listen(network, net::join_host_port(host, fmt::sprintf("%d", port)))
                    if err == nil {
                        listener = result
                        break
                    }
                }
                port += 1
            }
        }
    }
    if listener == nil {
        {
            let (mutable result_1, mutable err_1) = net::listen(network, net::join_host_port(host, fmt::sprintf("%d", serve_options.port)))
            if err_1 != nil {
                return (ServeResult {}, err_1)
            } else {
                listener = result_1
            }
        }
    }
    let addr = listener.addr().string()
    let mutable result_2: ServeResult = ServeResult {}
    {
        let (mutable host_1, text, mutable err_2) = net::split_host_port(addr)
        if err_2 == nil {
            {
                let (mutable port_1, mutable err_3) = strconv::parse_int(text, 10, 32)
                if err_3 == nil {
                    result_2.port = (port_1 as uint16)
                    result_2.host = host_1
                }
            }
        }
    }
    let is_https = (serve_options.keyfile != "") and (serve_options.certfile != "")
    if is_https {
        (serve_options.keyfile, _) = ctx.real_fs.abs(serve_options.keyfile)
        (serve_options.certfile, _) = ctx.real_fs.abs(serve_options.certfile)
    }
    let should_stop: int32 = 0
    let mutable handler = &ApiHandler { on_request: serve_options.on_request, outdir_path_prefix: outdir_path_prefix, abs_output_dir: ctx.args.options.abs_output_dir, public_path: ctx.args.options.public_path, servedir: serve_options.servedir, keyfile_to_lower: strings::to_lower(serve_options.keyfile), certfile_to_lower: strings::to_lower(serve_options.certfile), rebuild: function() -> BuildResult {
        if atomic::load_int32(&should_stop) != 0 {
            return BuildResult {}
        } else {
            return ctx.active_build_or_recent_build_or_rebuild()
        }
    }, fs: ctx.real_fs }
    let server = &http::Server { addr: addr, handler: handler }
    handler.stop = function() {
        atomic::store_int32(&should_stop, 1)
        server.close()
        handler.mutex.lock()
        for stream in handler.active_streams {
            close(stream)
        }
        handler.active_streams = nil
        handler.mutex.unlock()
        handler.serve_wait_group.wait()
    }
    let mutable hack = &HackListener { Listener: listener }
    hack.wait_group.add(1)
    handler.serve_wait_group.add(1)
    concurrently { function() {
        let mutable err_4: Error = nil
        if is_https {
            err_4 = server.serve_tls(hack, serve_options.certfile, serve_options.keyfile)
        } else {
            err_4 = server.serve(hack)
        }
        if err_4 != http::err_server_closed {
            hack.mutex.lock()
            if not hack.done {
                hack.done = true
                hack.err = err_4
                hack.wait_group.done()
            }
            hack.mutex.unlock()
        }
        handler.serve_wait_group.done()
    }() }
    hack.wait_group.wait()
    if hack.err != nil {
        return (ServeResult {}, hack.err)
    }
    time::sleep(50 * time::MILLISECOND)
    ctx.handler = handler
    if ctx.args.log_options.log_level <= logger::LEVEL_INFO {
        print_ur_ls(result_2.host, result_2.port, is_https, ctx.args.log_options.color)
    }
    concurrently { function() {
        time::sleep(10 * time::MILLISECOND)
        handler.rebuild()
    }() }
    return (result_2, nil)
}

struct HackListener {
    export Listener: net::Listener,
    mutex: sync::Mutex,
    wait_group: sync::WaitGroup,
    err: Error,
    done: boolean,
}

export function (recv_target: HackListener).addr() -> net::Addr {
    return recv_target.Listener.addr()
}

export function (recv_target: HackListener).close() -> Error {
    return recv_target.Listener.close()
}

export function (mutable hack: &HackListener).accept() -> (net::Conn, Error) {
    hack.mutex.lock()
    if not hack.done {
        hack.done = true
        hack.wait_group.done()
    }
    hack.mutex.unlock()
    return hack.Listener.accept()
}

function print_ur_ls(host: string, port: uint16, https: boolean, use_color: logger::UseColor) {
    logger::print_text_with_color(os::stderr, use_color, function(colors: logger::Colors) -> string {
        let mutable hosts: [string] = nil
        let sb = strings::Builder {}
        sb.write_string(colors.reset)
        {
            let ip = net::parse_ip(host)
            if (ip != nil) and ip.is_unspecified() {
                {
                    let (addrs, err) = net::interface_addrs()
                    if err == nil {
                        for addr in addrs {
                            {
                                let (addr_1, ok) = try_as<&net::IPNet>(addr)
                                if ok and ((addr_1.ip.to4() != nil) == (ip.to4() != nil)) and not addr_1.ip.is_link_local_unicast() {
                                    hosts = hosts.appending(addr_1.ip.string())
                                }
                            }
                        }
                    }
                }
            }
        }
        if hosts.length() == 0 {
            hosts = hosts.appending(host)
        }
        let mutable kinds = ([string])::with_length(hosts.length())
        let mutable max_len = 0
        for (i, host_1) in hosts {
            let mutable kind = "Network"
            {
                let ip_1 = net::parse_ip(host_1)
                if (ip_1 != nil) and ip_1.is_loopback() {
                    kind = "Local"
                }
            }
            kinds[i] = kind
            if kind.length() > max_len {
                max_len = kind.length()
            }
        }
        let mutable protocol = "http"
        if https {
            protocol = "https"
        }
        for (i_1, kind_1) in kinds {
            sb.write_string(fmt::sprintf("\n > %s:%s %s%s://%s/%s", kind_1, strings::repeat(" ", max_len - kind_1.length()), colors.underline, protocol, net::join_host_port(hosts[i_1], fmt::sprintf("%d", port)), colors.reset))
        }
        sb.write_string("\n\n")
        return sb.string()
    })
}
