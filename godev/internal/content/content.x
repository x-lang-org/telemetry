// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package content implements a basic web serving framework.
//
// # Content Server
//
// A content server is an http.Handler that serves requests from a file system.
// Use Server(fsys) to create a new content server.
//
// The server is defined primarily by the content of its file system fsys,
// which holds files to be served. It renders markdown files and golang
// templates into HTML.
//
// # Page Rendering
//
// A request for a path like "/page" will search the file system for
// "page.md", "page.html", "page/index.md", and "page/index.html" and
// render HTML output for the first file found.
//
// Partial templates with the extension ".tmpl" at the root of the file system
// and in the same directory as the requested page are included in the
// html/template execution step to allow for sharing and composing logic from
// multiple templates.
//
// Markdown templates must have an html layout template set in the frontmatter
// section. The markdown content is available to the layout template as the
// field `{{.Content}}`.

module content

import bytes
import encoding.json as json_pkg
import errors
import fmt
import html.template as template_pkg
import io.fs
import log.slog
import net.http
import path
import strconv
import strings
import "github.com/yuin/goldmark"
import "github.com/yuin/goldmark-meta" as meta
import "github.com/yuin/goldmark/extension"
import "github.com/yuin/goldmark/parser"
import "github.com/yuin/goldmark/renderer/html"

// contentServer serves requests for a given file system and renders html
// templates.
struct ContentServer {
    fsys: fs::FS,
    fserv: http::Handler,
    handlers: {string: HandlerFunc},
}

export type HandlerFunc = (http::ResponseWriter, &http::Request) -> Error

export function (f: HandlerFunc).serve_http(w: http::ResponseWriter, r: &http::Request) {
    {
        let err = f(w, r)
        if err != nil {
            handle_err(w, r, err, http::STATUS_INTERNAL_SERVER_ERROR)
        }
    }
}

// Server returns a handler that serves HTTP requests with the contents
// of the file system rooted at fsys. For requests to a path without an
// extension, the server will search fsys for markdown or html templates
// first by appending .md, .html, /index.md, and /index.html to the
// requested url path.
//
// The default behavior of looking for templates within fsys can be overridden
// by using an optional set of content handlers.
//
// For example, a server can be constructed for a file system with a single
// template, “index.html“, in a directory, “content“, and a handler:
//
//	  fsys := os.DirFS("content")
//		 s := content.Server(fsys,
//			 content.Handler("/", func(w http.ReponseWriter, _ *http.Request) error {
//			 	 return content.Template(w, fsys, "index.html", nil, http.StatusOK)
//			 }))
//
// or without a handler:
//
//	content.Server(os.DirFS("content"))
//
// Both examples will render the template index.html for requests to "/".
export function server(fsys: fs::FS, handlers: [&Handler]...) -> http::Handler {
    let fserv = http::file_server(http::fs(fsys))
    let mutable hs = ({string: HandlerFunc})::new()
    for h in handlers {
        {
            let (_, ok) = hs[h.path]
            if ok {
                panic("multiple registrations for " + h.path)
            }
        }
        hs[h.path] = h.fn
    }
    return &ContentServer { fsys: fsys, fserv: fserv, handlers: hs }
}

struct Handler {
    path: string,
    fn: HandlerFunc,
}

export function handler(path_1: string, h: HandlerFunc) -> &Handler {
    return &Handler { path: path_1, fn: h }
}

export function (c: &ContentServer).serve_http(w: http::ResponseWriter, r: &http::Request) {
    if r.url.path.length() > 255 {
        handle_err(w, r, errors::new("url too long"), http::STATUS_BAD_REQUEST)
        return
    }
    {
        let (h, ok) = c.handlers[r.url.path]
        if ok {
            h.serve_http(w, r)
            return
        }
    }
    let ext = path::ext(r.url.path)
    if (ext == ".md") or (ext == ".html") {
        http::redirect(w, r, strings::trim_suffix(r.url.path, ext), http::STATUS_MOVED_PERMANENTLY)
        return
    }
    let (filepath, mutable err) = stat(c.fsys, r.url.path)
    if errors::is(err, fs::err_not_exist) {
        handle_err(w, r, errors::new(http::status_text(http::STATUS_NOT_FOUND)), http::STATUS_NOT_FOUND)
        return
    }
    if err == nil {
        if strings::has_suffix(r.url.path, "/index") {
            http::redirect(w, r, strings::trim_suffix(r.url.path, "/index"), http::STATUS_MOVED_PERMANENTLY)
            return
        }
        when path::ext(filepath) is {
            ".html" => {
                err = template(w, c.fsys, filepath, nil, http::STATUS_OK)
            }
            ".md" => {
                err = markdown(w, c.fsys, filepath, http::STATUS_OK)
            }
            _ => {
                c.fserv.serve_http(w, r)
            }
        }
    }
    if err != nil {
        handle_err(w, r, err, http::STATUS_INTERNAL_SERVER_ERROR)
    }
}

// Template executes a template response.
// TODO(rfindley): this abstraction no longer holds its weight. Refactor.
export function template(w: http::ResponseWriter, fsys: fs::FS, tmpl_path: string, data: any, code: integer) -> Error {
    let (mutable patterns, mutable err) = tmpl_patterns(fsys, tmpl_path)
    if err != nil {
        return err
    }
    patterns = patterns.appending(tmpl_path)
    let (tmpl, _tmp) = template_pkg::new("").funcs(chart_funcs()).parse_fs(fsys, patterns...)
    err = _tmp
    if err != nil {
        return err
    }
    let name = path::base(tmpl_path)
    let buf: bytes::Buffer = bytes::Buffer {}
    {
        let mutable err_1 = tmpl.execute_template(&buf, name, data)
        if err_1 != nil {
            return err_1
        }
    }
    if code != 0 {
        w.write_header(code)
    }
    w.header().set("Content-Type", "text/html")
    w.header().set("Content-Length", strconv::itoa(buf.len()))
    {
        let (_, mutable err_2) = w.write(buf.bytes())
        if err_2 != nil {
            return err_2
        }
    }
    return nil
}

// TODO(rfindley): refactor so that these funcs are only required by templates
// that use them.
function chart_funcs() -> template_pkg::FuncMap {
    return template_pkg::FuncMap { "chartName": function(mutable name: string) -> string {
        (name, _, _) = strings::cut(name, ":")
        return name
    }, "programName": function(mutable name_1: string) -> string {
        name_1 = strings::trim_prefix(name_1, "golang.org/")
        name_1 = strings::trim_prefix(name_1, "github.com/")
        return name_1
    } }
}

// JSON encodes data as JSON response with a status code.
export function json(w: http::ResponseWriter, data: any, code: integer) -> Error {
    let buf: bytes::Buffer = bytes::Buffer {}
    {
        let err = json_pkg::new_encoder(&buf).encode(data)
        if err != nil {
            return err
        }
    }
    if code != 0 {
        w.write_header(code)
    }
    w.header().set("Content-Type", "application/json")
    w.header().set("Content-Length", strconv::itoa(buf.len()))
    {
        let (_, err_1) = w.write(buf.bytes())
        if err_1 != nil {
            return err_1
        }
    }
    return nil
}

// Text formats data as a text response with a status code.
export function text(w: http::ResponseWriter, data: any, code: integer) -> Error {
    let buf: bytes::Buffer = bytes::Buffer {}
    {
        let (_, err) = fmt::fprint(&buf, data)
        if err != nil {
            return err
        }
    }
    if code != 0 {
        w.write_header(code)
    }
    w.header().set("Content-Type", "text/plain")
    w.header().set("Content-Length", strconv::itoa(buf.len()))
    {
        let (_, err_1) = w.write(buf.bytes())
        if err_1 != nil {
            return err_1
        }
    }
    return nil
}

// TODO(rfindley): this docstring is stale, and Status should be a pure
// function.
// Text renders an http status code as a text response.
export function status(w: http::ResponseWriter, code: integer) -> Error {
    if code < http::STATUS_BAD_REQUEST {
        return text(w, http::status_text(code), code)
    }
    return error_val(errors::new(http::status_text(code)), code)
}

// Error annotates an error with http status information.
export function error_val(err: Error, code: integer) -> Error {
    return &ContentError { err: err, code: code }
}

struct ContentError {
    err: Error,
    export code: integer `json:"Code" xml:"Code,xdefault"`,
}

export function (e: &ContentError).error() -> string {
    return e.err.error()
}

// handleErr writes an error as an HTTP response with a status code.
//
// err must be non-nil when calling this function.
function handle_err(w: http::ResponseWriter, req: &http::Request, err: Error, mutable code: integer) {
    {
        let (cerr, ok) = try_as<&ContentError>(err)
        if ok {
            code = cerr.code
        }
    }
    let mutable errs = (err.error() as [character])
    if errs.length() > 80 {
        errs = errs[..<79].appending('…')
    }
    slog::warn_context(req.context(), fmt::sprintf("request for %q failed with status %d: %s", req.url.path, code, (errs as string)))
    if code == http::STATUS_INTERNAL_SERVER_ERROR {
        http::error_val(w, http::status_text(http::STATUS_INTERNAL_SERVER_ERROR), code)
    } else {
        http::error_val(w, err.error(), code)
    }
}

// markdown renders a markdown template as html.
function markdown(w: http::ResponseWriter, fsys: fs::FS, tmpl_path: string, code: integer) -> Error {
    let (markdown_1, err) = fs::read_file(fsys, tmpl_path)
    if err != nil {
        return err
    }
    let md = goldmark::new(goldmark::with_parser_options(parser::with_heading_attribute(), parser::with_auto_heading_id()), goldmark::with_renderer_options(html::with_unsafe(), html::with_xhtml()), goldmark::with_extensions(extension::gfm, extension::new_typographer(), meta::meta))
    let content: bytes::Buffer = bytes::Buffer {}
    let ctx = parser::new_context()
    {
        let err_1 = md.convert(markdown_1, &content, parser::with_context(ctx))
        if err_1 != nil {
            return err_1
        }
    }
    let mutable data = meta::get(ctx)
    if data == nil {
        data = ({string: any})::new()
    }
    data["Content"] = (content.string() as template_pkg::HTML)
    let (layout, ok) = data["Layout"]
    if not ok {
        return errors::new("missing layout for template " + tmpl_path)
    }
    return template(w, fsys, assert_as<string>(layout), data, code)
}

// stat trys to coerce a urlPath into an openable file then returns the
// file path.
function stat(fsys: fs::FS, url_path: string) -> (string, Error) {
    let clean_path = path::clean(strings::trim_prefix(url_path, "/"))
    let ext = path::ext(clean_path)
    let mutable file_paths = ([string]) { clean_path }
    if (ext == "") or (ext == ".") {
        let md = clean_path + ".md"
        let html_1 = clean_path + ".html"
        let index_md = path::join(clean_path, "index.md")
        let index_html = path::join(clean_path, "index.html")
        file_paths = ([string]) { md, html_1, index_md, index_html, clean_path }
    }
    let mutable p: string = ""
    let mutable err: Error = nil
    for p_1 in file_paths {
        p = p_1
        {
            (_, err) = fs::stat(fsys, p)
            if err == nil {
                break
            }
        }
    }
    return (p, err)
}

// tmplPatterns generates a slice of file patterns to use in template.ParseFS.
function tmpl_patterns(fsys: fs::FS, tmpl_path: string) -> ([string], Error) {
    let mutable patterns: [string] = nil
    let globs = ([string]) { "*.tmpl", path::join(path::dir(tmpl_path), "*.tmpl") }
    for g in globs {
        let (matches, err) = fs::glob(fsys, g)
        if err != nil {
            return (nil, err)
        }
        patterns = patterns.extend(matches)
    }
    return (patterns, nil)
}
