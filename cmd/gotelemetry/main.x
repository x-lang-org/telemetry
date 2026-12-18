// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:generate go test -run=TestDocHelp -update

module main

import encoding.json
import flag
import fmt
import log
import os
import path.filepath
import strings
import "golang.org/x/telemetry/cmd/gotelemetry/internal/csv"
import "golang.org/x/telemetry/cmd/gotelemetry/internal/view"
import "golang.org/x/telemetry/internal/counter"
import "golang.org/x/telemetry/internal/telemetry"
import "golang.org/x/telemetry/internal/upload"

struct Command {
    usage: string,
    short: string,
    long: string,
    flags: &flag::FlagSet,
    has_args: boolean,
    run: ([string]) -> unit,
}

function (c: Command).name() -> string {
    let (name, _, _) = strings::cut(c.usage, " ")
    return name
}

let view_flags = flag::new_flag_set("view", flag::EXIT_ON_ERROR)
let mutable view_server: view::Server
let normal_commands = ([&Command]) { &Command { usage: "on", short: "enable telemetry collection and uploading", long: "Gotelemetry on enables telemetry collection and uploading.\n\nWhen telemetry is enabled, telemetry data is written to the local file system and periodically sent to https://telemetry.go.dev/. Uploaded data is used to help improve the Go toolchain and related tools, and it will be published as part of a public dataset.\n\nFor more details, see https://telemetry.go.dev/privacy.\nThis data is collected in accordance with the Google Privacy Policy (https://policies.google.com/privacy).\n\nTo disable telemetry uploading, but keep local data collection, run “gotelemetry local”.\nTo disable both collection and uploading, run “gotelemetry off“.\n", run: run_on }, &Command { usage: "local", short: "enable telemetry collection but disable uploading", long: "Gotelemetry local enables telemetry collection but not uploading.\n\nWhen telemetry is in local mode, counter data is written to the local file system, but will not be uploaded to remote servers.\n\nTo enable telemetry uploading, run “gotelemetry on”.\nTo disable both collection and uploading, run “gotelemetry off”", run: run_local }, &Command { usage: "off", short: "disable telemetry collection and uploading", long: "Gotelemetry off disables telemetry collection and uploading.\n\nWhen telemetry is disabled, local counter data is neither collected nor uploaded.\n\nTo enable local collection (but not uploading) of telemetry data, run “gotelemetry local“.\nTo enable both collection and uploading, run “gotelemetry on”.", run: run_off }, &Command { usage: "view [flags]", short: "run a web viewer for local telemetry data", long: "Gotelemetry view runs a web viewer for local telemetry data.\n\nThis viewer displays charts for locally collected data, as well as information about the current upload configuration.", flags: view_flags, run: run_view }, &Command { usage: "env", short: "print the current telemetry environment", run: run_env }, &Command { usage: "clean", short: "remove all local telemetry data", long: "Gotelemetry clean removes locally collected counters and reports.\n\nRemoving counter files that are currently in use may fail on some operating\nsystems.\n\nGotelemetry clean does not affect the current telemetry mode.", run: run_clean } }
let experimental_commands = ([&Command]) { &Command { usage: "csv", short: "print all known counters", run: run_csv }, &Command { usage: "dump [files]", short: "view counter file data", run: run_dump, has_args: true }, &Command { usage: "upload", short: "run upload with logging enabled", run: run_upload } }

function init() {
    view_flags.string_var(&view_server.addr, "addr", "localhost:4040", "server listens on the given TCP network address")
    view_flags.bool_var(&view_server.dev, "dev", false, "rebuild static assets on save")
    view_flags.string_var(&view_server.fs_config, "config", "", "load a config from the filesystem")
    view_flags.bool_var(&view_server.open, "open", true, "open the browser to the server address")
    for cmd in normal_commands.extend(experimental_commands) {
        let name = cmd.name()
        if cmd.flags == nil {
            cmd.flags = flag::new_flag_set(name, flag::EXIT_ON_ERROR)
        }
        cmd.flags.usage = function() {
            help(name)
        }
    }
}

function output(msgs: [any]...) {
    fmt::fprintln(flag::command_line.output(), msgs...)
}

function usage() {
    let print_command = function(cmd: &Command) {
        output(fmt::sprintf("\t%s\t%s", cmd.name(), cmd.short))
    }
    output("Gotelemetry is a tool for managing Go telemetry data and settings.")
    output()
    output("Usage:")
    output()
    output("\tgotelemetry <command> [arguments]")
    output()
    output("The commands are:")
    output()
    for cmd_1 in normal_commands {
        print_command(cmd_1)
    }
    output()
    output("Use \"gotelemetry help <command>\" for details about any command.")
    output()
    output("The following additional commands are available for diagnostic")
    output("purposes, and may change or be removed in the future:")
    output()
    for cmd_2 in experimental_commands {
        print_command(cmd_2)
    }
}

function failf(format: string, args: [any]...) {
    fmt::fprintf(os::stderr, format, args...)
    os::exit(1)
}

function warnf(format: string, args: [any]...) {
    fmt::fprintf(os::stderr, "Warning: " + format + "\n", args...)
}

function find_command(name: string) -> &Command {
    for cmd in normal_commands.extend(experimental_commands) {
        if cmd.name() == name {
            return cmd
        }
    }
    return nil
}

function help(name: string) {
    let cmd = find_command(name)
    if cmd == nil {
        failf("unknown command %q", name)
    }
    output(fmt::sprintf("Usage: gotelemetry %s", cmd.usage))
    output()
    if cmd.long != "" {
        output(cmd.long)
    } else {
        output(fmt::sprintf("Gotelemetry %s is used to %s.", cmd.name(), cmd.short))
    }
    let mutable anyflags = false
    cmd.flags.visit_all(function(_: &flag::Flag) {
        anyflags = true
    })
    if anyflags {
        output()
        output("Flags:")
        output()
        cmd.flags.print_defaults()
    }
}

function run_on(_: [string]) {
    {
        let (old, _) = telemetry::default.mode()
        if old == "on" {
            return
        }
    }
    {
        let err = telemetry::default.set_mode("on")
        if err != nil {
            failf("Failed to enable telemetry: %v", err)
        }
    }
    fmt::fprintln(os::stderr, telemetry_on_message())
}

function telemetry_on_message() -> string {
    return "Telemetry uploading is now enabled.\nData will be sent periodically to https://telemetry.go.dev/.\nUploaded data is used to help improve the Go toolchain and related tools,\nand it will be published as part of a public dataset.\n\nFor more details, see https://telemetry.go.dev/privacy.\nThis data is collected in accordance with the Google Privacy Policy\n(https://policies.google.com/privacy).\n\nTo disable telemetry uploading, but keep local data collection,\nrun “gotelemetry local”.\nTo disable both collection and uploading, run “gotelemetry off“."
}

function run_local(_: [string]) {
    {
        let (old, _) = telemetry::default.mode()
        if old == "local" {
            return
        }
    }
    {
        let err = telemetry::default.set_mode("local")
        if err != nil {
            failf("Failed to set the telemetry mode to local: %v", err)
        }
    }
}

function run_off(_: [string]) {
    {
        let (old, _) = telemetry::default.mode()
        if old == "off" {
            return
        }
    }
    {
        let err = telemetry::default.set_mode("off")
        if err != nil {
            failf("Failed to disable telemetry: %v", err)
        }
    }
}

function run_view(_: [string]) {
    view_server.serve()
}

function run_env(_: [string]) {
    let (m, t) = telemetry::default.mode()
    fmt::printf("mode: %s %s\n", m, t)
    fmt::println()
    fmt::println("modefile:", telemetry::default.mode_file())
    fmt::println("localdir:", telemetry::default.local_dir())
    fmt::println("uploaddir:", telemetry::default.upload_dir())
}

function run_clean(_: [string]) {
    for (dir, suffixes) in ({string: [string]}) { telemetry::default.local_dir(): ([string]) { "." + counter::FILE_VERSION + ".count", ".json" }, telemetry::default.upload_dir(): ([string]) { ".json" } } {
        let (entries, err) = os::read_dir(dir)
        if err != nil {
            if not os::is_not_exist(err) {
                warnf("failed to read telemetry dir: %v", err)
            }
            continue
        }
        for entry in entries {
            let mutable remove = false
            for suffix in suffixes {
                if strings::has_suffix(entry.name(), suffix) {
                    remove = true
                    break
                }
            }
            if remove {
                let path = filepath::join(dir, entry.name())
                {
                    let err_1 = os::remove(path)
                    if err_1 != nil {
                        warnf("failed to remove %s: %v", path, err_1)
                    }
                }
            }
        }
    }
}

function run_csv(_: [string]) {
    csv::csv()
}

function run_dump(mutable args: [string]) {
    if args.length() == 0 {
        let localdir = telemetry::default.local_dir()
        let (fi, mutable err) = os::read_dir(localdir)
        if (err != nil) and (args.length() == 0) {
            log::fatal(err)
        }
        for f in fi {
            args = args.appending(filepath::join(localdir, f.name()))
        }
    }
    for file in args {
        if not strings::has_suffix(file, ".count") {
            log::printf("%s: not a counter file, skipping", file)
            continue
        }
        let (data, mutable err_1) = os::read_file(file)
        if err_1 != nil {
            log::printf("%v, skipping", err_1)
            continue
        }
        let (f_1, _tmp) = counter::parse(file, data)
        err_1 = _tmp
        if err_1 != nil {
            log::printf("%v, skipping", err_1)
            continue
        }
        let (js, _tmp_1) = json::marshal_indent(f_1, "", "\t")
        err_1 = _tmp_1
        if err_1 != nil {
            log::printf("%s: failed to print - %v", file, err_1)
        }
        fmt::printf("-- %v --\n%s\n", file, js)
    }
}

function run_upload(_: [string]) {
    {
        let err = upload::run(upload::RunConfig { log_writer: os::stderr })
        if err != nil {
            fmt::printf("Upload failed: %v\n", err)
        } else {
            fmt::println("Upload completed.")
        }
    }
}

function main() {
    log::set_flags(0)
    flag::usage = usage
    flag::parse()
    let mutable args = flag::args()
    if flag::n_arg() == 0 {
        flag::usage()
        os::exit(2)
    }
    if args[0] == "help" {
        flag::command_line.set_output(os::stdout)
        when args.length() is {
            1 => {
                flag::usage()
            }
            2 => {
                help(args[1])
            }
            _ => {
                flag::usage()
                failf("too many arguments to \"help\"")
            }
        }
        os::exit(0)
    }
    let cmd = find_command(args[0])
    if cmd == nil {
        flag::usage()
        os::exit(2)
    }
    cmd.flags.parse(args[1..])
    args = cmd.flags.args()
    if not cmd.has_args and (args.length() > 0) {
        help(cmd.name())
        failf("command %s does not accept any arguments", cmd.name())
    }
    cmd.run(args)
}
