module logger

import fmt
import os
import runtime
import sort
import strings
import sync
import time
import unicode.utf8

const DEFAULT_TERMINAL_WIDTH = 80

export struct Log {
    export add_msg: (Msg) -> unit `json:"AddMsg" xml:"AddMsg,xdefault"`,
    export has_errors: () -> boolean `json:"HasErrors" xml:"HasErrors,xdefault"`,
    export peek: () -> [Msg] `json:"Peek" xml:"Peek,xdefault"`,
    export done: () -> [Msg] `json:"Done" xml:"Done,xdefault"`,
    export level: LogLevel `json:"Level" xml:"Level,xdefault"`,
    export overrides: {MsgID: LogLevel} `json:"Overrides" xml:"Overrides,xdefault"`,
}

export type LogLevel = int8

export const LEVEL_NONE: LogLevel = 0
export const LEVEL_VERBOSE: LogLevel = 1
export const LEVEL_DEBUG: LogLevel = 2
export const LEVEL_INFO: LogLevel = 3
export const LEVEL_WARNING: LogLevel = 4
export const LEVEL_ERROR: LogLevel = 5
export const LEVEL_SILENT: LogLevel = 6

export type MsgKind = uint8

export const ERROR: MsgKind = 0
export const WARNING: MsgKind = 1
export const INFO: MsgKind = 2
export const NOTE: MsgKind = 3
export const DEBUG: MsgKind = 4
export const VERBOSE: MsgKind = 5

export function (kind: MsgKind).string() -> string {
    when kind is {
        ERROR => {
            return "ERROR"
        }
        WARNING => {
            return "WARNING"
        }
        INFO => {
            return "INFO"
        }
        NOTE => {
            return "NOTE"
        }
        DEBUG => {
            return "DEBUG"
        }
        VERBOSE => {
            return "VERBOSE"
        }
        _ => {
            panic("Internal error")
        }
    }
}

export function (kind: MsgKind).icon() -> string {
    if is_probably_windows_command_prompt() {
        when kind is {
            ERROR => {
                return "X"
            }
            WARNING => {
                return "▲"
            }
            INFO => {
                return "►"
            }
            NOTE => {
                return "→"
            }
            DEBUG => {
                return "●"
            }
            VERBOSE => {
                return "♦"
            }
            _ => {
                panic("Internal error")
            }
        }
    }
    when kind is {
        ERROR => {
            return "✘"
        }
        WARNING => {
            return "▲"
        }
        INFO => {
            return "▶"
        }
        NOTE => {
            return "→"
        }
        DEBUG => {
            return "●"
        }
        VERBOSE => {
            return "⬥"
        }
        _ => {
            panic("Internal error")
        }
    }
}

let mutable windows_command_prompt: struct { mutex: sync::Mutex, once: boolean, is_probably_cmd: boolean }

function is_probably_windows_command_prompt() -> boolean {
    windows_command_prompt.mutex.lock()
    defer windows_command_prompt.mutex.unlock()
    if not windows_command_prompt.once {
        windows_command_prompt.once = true
        if runtime::GOOS == "windows" {
            windows_command_prompt.is_probably_cmd = true
            {
                let (_, ok) = os::lookup_env("WT_SESSION")
                if ok {
                    windows_command_prompt.is_probably_cmd = false
                }
            }
        }
    }
    return windows_command_prompt.is_probably_cmd
}

export struct Msg {
    export notes: [MsgData] `json:"Notes" xml:"Notes,xdefault"`,
    export plugin_name: string `json:"PluginName" xml:"PluginName,xdefault"`,
    export data: MsgData `json:"Data" xml:"Data,xdefault"`,
    export kind: MsgKind `json:"Kind" xml:"Kind,xdefault"`,
    export id: MsgID `json:"ID" xml:"ID,xdefault"`,
}

export struct MsgData {
    export user_detail: any `json:"UserDetail" xml:"UserDetail,xdefault"`,
    export location: &MsgLocation `json:"Location" xml:"Location,xdefault"`,
    export text: string `json:"Text" xml:"Text,xdefault"`,
    export disable_maximum_width: boolean `json:"DisableMaximumWidth" xml:"DisableMaximumWidth,xdefault"`,
}

export struct MsgLocation {
    export file: string `json:"File" xml:"File,xdefault"`,
    export namespace: string `json:"Namespace" xml:"Namespace,xdefault"`,
    export line_text: string `json:"LineText" xml:"LineText,xdefault"`,
    export suggestion: string `json:"Suggestion" xml:"Suggestion,xdefault"`,
    export line: integer `json:"Line" xml:"Line,xdefault"`,
    export column: integer `json:"Column" xml:"Column,xdefault"`,
    export length: integer `json:"Length" xml:"Length,xdefault"`,
}

export struct Loc {
    export start: int32 `json:"Start" xml:"Start,xdefault"`,
}

export struct Range {
    export loc: Loc `json:"Loc" xml:"Loc,xdefault"`,
    export len: int32 `json:"Len" xml:"Len,xdefault"`,
}

export function (r: Range).end() -> int32 {
    return r.loc.start + r.len
}

export struct Span {
    export text: string `json:"Text" xml:"Text,xdefault"`,
    export range: Range `json:"Range" xml:"Range,xdefault"`,
}

// This type is just so we can use Go's native sort function
export type SortableMsgs = [Msg]

export function (a: SortableMsgs).len() -> integer {
    return a.length()
}

export function (mutable a: SortableMsgs).swap(i: integer, j: integer) {
    (a[i], a[j]) = (a[j], a[i])
}

export function (a: SortableMsgs).less(i: integer, j: integer) -> boolean {
    let ai = a[i]
    let aj = a[j]
    let ai_loc = ai.data.location
    let aj_loc = aj.data.location
    if (ai_loc == nil) or (aj_loc == nil) {
        return (ai_loc == nil) and (aj_loc != nil)
    }
    if ai_loc.file != aj_loc.file {
        return ai_loc.file < aj_loc.file
    }
    if ai_loc.line != aj_loc.line {
        return ai_loc.line < aj_loc.line
    }
    if ai_loc.column != aj_loc.column {
        return ai_loc.column < aj_loc.column
    }
    if ai.kind != aj.kind {
        return ai.kind < aj.kind
    }
    return ai.data.text < aj.data.text
}

// This is used to represent both file system paths (Namespace == "file") and
// abstract module paths (Namespace != "file"). Abstract module paths represent
// "virtual modules" when used for an input file and "package paths" when used
// to represent an external module.
export struct Path {
    export text: string `json:"Text" xml:"Text,xdefault"`,
    export namespace: string `json:"Namespace" xml:"Namespace,xdefault"`,
    export ignored_suffix: string `json:"IgnoredSuffix" xml:"IgnoredSuffix,xdefault"`,
    export flags: PathFlags `json:"Flags" xml:"Flags,xdefault"`,
}

export type PathFlags = uint8

// This corresponds to a value of "false' in the "browser" package.json field
export const PATH_DISABLED: PathFlags = 1 << 0

export function (p: Path).is_disabled() -> boolean {
    return (p.flags & PATH_DISABLED) != 0
}

export function (a: Path).comes_before_in_sorted_order(b: Path) -> boolean {
    return (a.namespace > b.namespace) or ((a.namespace == b.namespace) and ((a.text < b.text) or ((a.text == b.text) and ((a.flags < b.flags) or ((a.flags == b.flags) and (a.ignored_suffix < b.ignored_suffix))))))
}

let mutable no_color_result: boolean

let mutable no_color_once: sync::Once

function has_no_color_environment_variable() -> boolean {
    no_color_once.do(function() {
        {
            let (_, ok) = os::lookup_env("NO_COLOR")
            if ok {
                no_color_result = true
            }
        }
    })
    return no_color_result
}

// This has a custom implementation instead of using "filepath.Dir/Base/Ext"
// because it should work the same on Unix and Windows. These names end up in
// the generated output and the generated output should not depend on the OS.
export function platform_independent_path_dir_base_ext(mutable path: string) -> (string, string, string) {
    let mutable dir: string = ""
    _ = dir
    let mutable base: string = ""
    _ = base
    let mutable ext: string = ""
    _ = ext
    let mutable abs_root_slash = -1
    if (path.length() > 0) and ((path[0] == '/') or (path[0] == '\\')) {
        abs_root_slash = 0
    } else if (path.length() > 2) and (path[1] == ':') and ((path[2] == '/') or (path[2] == '\\')) {
        {
            let c = path[0]
            if ((c >= 'a') and (c < 'z')) or ((c >= 'A') and (c <= 'Z')) {
                abs_root_slash = 2
            }
        }
    }
    loop {
        let i = strings::last_index_any(path, "/\\")
        if i < 0 {
            base = path
            break
        }
        if i == abs_root_slash {
            (dir, base) = (path[..<i + 1], path[i + 1..])
            break
        }
        if (i + 1) != path.length() {
            (dir, base) = (path[..<i], path[i + 1..])
            break
        }
        path = path[..<i]
    }
    {
        let dot = strings::last_index_byte(base, '.')
        if dot >= 0 {
            (base, ext) = (base[..<dot], base[dot..])
        }
    }
    return (dir, base, ext)
}

export struct Source {
    export pretty_path: string `json:"PrettyPath" xml:"PrettyPath,xdefault"`,
    export identifier_name: string `json:"IdentifierName" xml:"IdentifierName,xdefault"`,
    export contents: string `json:"Contents" xml:"Contents,xdefault"`,
    export key_path: Path `json:"KeyPath" xml:"KeyPath,xdefault"`,
    export index: uint32 `json:"Index" xml:"Index,xdefault"`,
}

export function (s: &Source).text_for_range(r: Range) -> string {
    return s.contents[r.loc.start..<r.loc.start + r.len]
}

export function (s: &Source).loc_before_whitespace(mutable loc: Loc) -> Loc {
    while loc.start > 0 {
        let (c, width) = utf8::decode_last_rune_in_string(s.contents[..<loc.start])
        if (c != ' ') and (c != '\t') and (c != '\r') and (c != '\n') {
            break
        }
        loc.start -= (width as int32)
    }
    return loc
}

export function (s: &Source).range_of_operator_before(loc: Loc, op: string) -> Range {
    let text = s.contents[..<loc.start]
    let index = strings::last_index(text, op)
    if index >= 0 {
        return Range { loc: Loc { start: (index as int32) }, len: (op.length() as int32) }
    }
    return Range { loc: loc }
}

export function (s: &Source).range_of_operator_after(loc: Loc, op: string) -> Range {
    let text = s.contents[loc.start..]
    let index = strings::index(text, op)
    if index >= 0 {
        return Range { loc: Loc { start: loc.start + (index as int32) }, len: (op.length() as int32) }
    }
    return Range { loc: loc }
}

export function (s: &Source).range_of_string(loc: Loc) -> Range {
    let text = s.contents[loc.start..]
    if text.length() == 0 {
        return Range { loc: loc, len: 0 }
    }
    let quote = text[0]
    if (quote == '"') or (quote == '\'') {
        {
            let mutable i = 1
            while i < text.length() {
                let c = text[i]
                if c == quote {
                    return Range { loc: loc, len: ((i + 1) as int32) }
                } else if c == '\\' {
                    i += 1
                }
                i += 1
            }
        }
    }
    if quote == '`' {
        {
            let mutable i_1 = 1
            while i_1 < text.length() {
                let c_1 = text[i_1]
                if c_1 == quote {
                    return Range { loc: loc, len: ((i_1 + 1) as int32) }
                } else if c_1 == '\\' {
                    i_1 += 1
                } else if (c_1 == '$') and ((i_1 + 1) < text.length()) and (text[i_1 + 1] == '{') {
                    break
                }
                i_1 += 1
            }
        }
    }
    return Range { loc: loc, len: 0 }
}

export function (s: &Source).range_of_number(loc: Loc) -> Range {
    let mutable r: Range = Range {}
    _ = r
    let text = s.contents[loc.start..]
    r = Range { loc: loc, len: 0 }
    if text.length() > 0 {
        {
            let c = text[0]
            if (c >= '0') and (c <= '9') {
                r.len = 1
                while (r.len as integer) < text.length() {
                    let c_1 = text[r.len]
                    if ((c_1 < '0') or (c_1 > '9')) and ((c_1 < 'a') or (c_1 > 'z')) and ((c_1 < 'A') or (c_1 > 'Z')) and (c_1 != '.') and (c_1 != '_') {
                        break
                    }
                    r.len += 1
                }
            }
        }
    }
    return r
}

export function (s: &Source).range_of_legacy_octal_escape(loc: Loc) -> Range {
    let mutable r: Range = Range {}
    _ = r
    let text = s.contents[loc.start..]
    r = Range { loc: loc, len: 0 }
    if (text.length() >= 2) and (text[0] == '\\') {
        r.len = 2
        while (r.len < 4) and ((r.len as integer) < text.length()) {
            let c = text[r.len]
            if (c < '0') or (c > '9') {
                break
            }
            r.len += 1
        }
    }
    return r
}

export function (s: &Source).comment_text_without_indent(r: Range) -> string {
    let text = s.contents[r.loc.start..<r.end()]
    if (text.length() < 2) or not strings::has_prefix(text, "/*") {
        return text
    }
    let mutable prefix = s.contents[..<r.loc.start]
    let mutable indent = 0
    label 'seek_backward_to_newline:
    while prefix.length() > 0 {
        let (c, size) = utf8::decode_last_rune_in_string(prefix)
        when c is {
            '\r' | '\n' | '\u2028' | '\u2029' => {
                break 'seek_backward_to_newline
            }
        }
        prefix = prefix[..<prefix.length() - size]
        indent += 1
    }
    let mutable lines: [string] = nil
    let mutable start = 0
    for (i, c_1) in text {
        when c_1 is {
            '\r' | '\n' => {
                if start <= i {
                    lines = lines.appending(text[start..<i])
                }
                start = i + 1
                if (c_1 == '\r') and (start < text.length()) and (text[start] == '\n') {
                    start += 1
                }
            }
            '\u2028' | '\u2029' => {
                lines = lines.appending(text[start..<i])
                start = i + 3
            }
        }
    }
    lines = lines.appending(text[start..])
    for line in lines[1..] {
        let mutable line_indent = 0
        for c_2 in line {
            if (c_2 != ' ') and (c_2 != '\t') {
                break
            }
            line_indent += 1
        }
        if indent > line_indent {
            indent = line_indent
        }
    }
    for (i_1, line_1) in lines {
        if i_1 > 0 {
            lines[i_1] = line_1[indent..]
        }
    }
    return strings::join(lines, "\n")
}

function plural(prefix: string, count: integer, shown: integer, some_are_missing: boolean) -> string {
    let mutable text: string = ""
    if count == 1 {
        text = fmt::sprintf("%d %s", count, prefix)
    } else {
        text = fmt::sprintf("%d %ss", count, prefix)
    }
    if shown < count {
        text = fmt::sprintf("%d of %s", shown, text)
    } else if some_are_missing and (count > 1) {
        text = "all " + text
    }
    return text
}

function error_and_warning_summary(errors: integer, warnings: integer, shown_errors: integer, shown_warnings: integer) -> string {
    let some_are_missing = (shown_warnings < warnings) or (shown_errors < errors)
    when {
        (errors == 0) => {
            return plural("warning", warnings, shown_warnings, some_are_missing)
        }
        (warnings == 0) => {
            return plural("error", errors, shown_errors, some_are_missing)
        }
        _ => {
            return fmt::sprintf("%s and %s", plural("warning", warnings, shown_warnings, some_are_missing), plural("error", errors, shown_errors, some_are_missing))
        }
    }
}

export type APIKind = uint8

export const GO_API: APIKind = 0
export const CLIAPI: APIKind = 1
export const JSAPI: APIKind = 2

// This can be used to customize error messages for the current API kind
export let mutable api: APIKind

export struct TerminalInfo {
    export is_tty: boolean `json:"IsTTY" xml:"IsTTY,xdefault"`,
    export use_color_escapes: boolean `json:"UseColorEscapes" xml:"UseColorEscapes,xdefault"`,
    export width: integer `json:"Width" xml:"Width,xdefault"`,
    export height: integer `json:"Height" xml:"Height,xdefault"`,
}

export function new_stderr_log(options: OutputOptions) -> Log {
    let mutex: sync::Mutex = sync::Mutex {}
    let mutable msgs: SortableMsgs = nil
    let mutable terminal_info = get_terminal_info(os::stderr)
    let mutable errors = 0
    let mutable warnings = 0
    let mutable shown_errors = 0
    let mutable shown_warnings = 0
    let mutable has_errors = false
    let mutable remaining_messages_before_limit = options.message_limit
    if remaining_messages_before_limit == 0 {
        remaining_messages_before_limit = 0x7FFFFFFF
    }
    let mutable deferred_warnings: [Msg] = nil
    let finalize_log = function() {
        while (remaining_messages_before_limit > 0) and (deferred_warnings.length() > 0) {
            shown_warnings += 1
            write_string_with_color(os::stderr, deferred_warnings[0].string(options, terminal_info))
            deferred_warnings = deferred_warnings[1..]
            remaining_messages_before_limit -= 1
        }
        if (options.message_limit > 0) and ((errors + warnings) > options.message_limit) {
            write_string_with_color(os::stderr, fmt::sprintf("%s shown (disable the message limit with --log-limit=0)\n", error_and_warning_summary(errors, warnings, shown_errors, shown_warnings)))
        } else if (options.log_level <= LEVEL_INFO) and ((warnings != 0) or (errors != 0)) {
            write_string_with_color(os::stderr, fmt::sprintf("%s\n", error_and_warning_summary(errors, warnings, shown_errors, shown_warnings)))
        }
    }
    when options.color is {
        COLOR_NEVER => {
            terminal_info.use_color_escapes = false
        }
        COLOR_ALWAYS => {
            terminal_info.use_color_escapes = SUPPORTS_COLOR_ESCAPES
        }
    }
    return Log { level: options.log_level, overrides: options.overrides, add_msg: function(msg: Msg) {
        mutex.lock()
        defer mutex.unlock()
        msgs = msgs.appending(msg)
        when msg.kind is {
            VERBOSE => {
                if options.log_level <= LEVEL_VERBOSE {
                    write_string_with_color(os::stderr, msg.string(options, terminal_info))
                }
            }
            DEBUG => {
                if options.log_level <= LEVEL_DEBUG {
                    write_string_with_color(os::stderr, msg.string(options, terminal_info))
                }
            }
            INFO => {
                if options.log_level <= LEVEL_INFO {
                    write_string_with_color(os::stderr, msg.string(options, terminal_info))
                }
            }
            ERROR => {
                has_errors = true
                if options.log_level <= LEVEL_ERROR {
                    errors += 1
                }
            }
            WARNING => {
                if options.log_level <= LEVEL_WARNING {
                    warnings += 1
                }
            }
        }
        if remaining_messages_before_limit == 0 {
            return
        }
        when msg.kind is {
            ERROR => {
                if options.log_level <= LEVEL_ERROR {
                    shown_errors += 1
                    write_string_with_color(os::stderr, msg.string(options, terminal_info))
                    remaining_messages_before_limit -= 1
                }
            }
            WARNING => {
                if options.log_level <= LEVEL_WARNING {
                    if remaining_messages_before_limit > ((options.message_limit + 1) / 2) {
                        shown_warnings += 1
                        write_string_with_color(os::stderr, msg.string(options, terminal_info))
                        remaining_messages_before_limit -= 1
                    } else {
                        deferred_warnings = deferred_warnings.appending(msg)
                    }
                }
            }
        }
    }, has_errors: function() -> boolean {
        mutex.lock()
        defer mutex.unlock()
        return has_errors
    }, peek: function() -> [Msg] {
        mutex.lock()
        defer mutex.unlock()
        sort::stable(msgs)
        return ([Msg])::with_length(0).extend(msgs)
    }, done: function() -> [Msg] {
        mutex.lock()
        defer mutex.unlock()
        finalize_log()
        sort::stable(msgs)
        return msgs
    } }
}

export function print_error_to_stderr(os_args: [string], text: string) {
    print_message_to_stderr(os_args, Msg { kind: ERROR, data: MsgData { text: text } })
}

export function print_error_with_note_to_stderr(os_args: [string], text: string, note: string) {
    let mutable msg = Msg { kind: ERROR, data: MsgData { text: text } }
    if note != "" {
        msg.notes = ([MsgData]) { MsgData { text: note } }
    }
    print_message_to_stderr(os_args, msg)
}

export function output_options_for_args(os_args: [string]) -> OutputOptions {
    let mutable options = OutputOptions { include_source: true }
    for arg in os_args {
        when arg is {
            "--color=false" => {
                options.color = COLOR_NEVER
            }
            "--color=true" | "--color" => {
                options.color = COLOR_ALWAYS
            }
            "--log-level=info" => {
                options.log_level = LEVEL_INFO
            }
            "--log-level=warning" => {
                options.log_level = LEVEL_WARNING
            }
            "--log-level=error" => {
                options.log_level = LEVEL_ERROR
            }
            "--log-level=silent" => {
                options.log_level = LEVEL_SILENT
            }
        }
    }
    return options
}

export function print_message_to_stderr(os_args: [string], msg: Msg) {
    let log = new_stderr_log(output_options_for_args(os_args))
    log.add_msg(msg)
    log.done()
}

export struct Colors {
    export reset: string `json:"Reset" xml:"Reset,xdefault"`,
    export bold: string `json:"Bold" xml:"Bold,xdefault"`,
    export dim: string `json:"Dim" xml:"Dim,xdefault"`,
    export underline: string `json:"Underline" xml:"Underline,xdefault"`,
    export red: string `json:"Red" xml:"Red,xdefault"`,
    export green: string `json:"Green" xml:"Green,xdefault"`,
    export blue: string `json:"Blue" xml:"Blue,xdefault"`,
    export cyan: string `json:"Cyan" xml:"Cyan,xdefault"`,
    export magenta: string `json:"Magenta" xml:"Magenta,xdefault"`,
    export yellow: string `json:"Yellow" xml:"Yellow,xdefault"`,
    export red_bg_red: string `json:"RedBgRed" xml:"RedBgRed,xdefault"`,
    export red_bg_white: string `json:"RedBgWhite" xml:"RedBgWhite,xdefault"`,
    export green_bg_green: string `json:"GreenBgGreen" xml:"GreenBgGreen,xdefault"`,
    export green_bg_white: string `json:"GreenBgWhite" xml:"GreenBgWhite,xdefault"`,
    export blue_bg_blue: string `json:"BlueBgBlue" xml:"BlueBgBlue,xdefault"`,
    export blue_bg_white: string `json:"BlueBgWhite" xml:"BlueBgWhite,xdefault"`,
    export cyan_bg_cyan: string `json:"CyanBgCyan" xml:"CyanBgCyan,xdefault"`,
    export cyan_bg_black: string `json:"CyanBgBlack" xml:"CyanBgBlack,xdefault"`,
    export magenta_bg_magenta: string `json:"MagentaBgMagenta" xml:"MagentaBgMagenta,xdefault"`,
    export magenta_bg_black: string `json:"MagentaBgBlack" xml:"MagentaBgBlack,xdefault"`,
    export yellow_bg_yellow: string `json:"YellowBgYellow" xml:"YellowBgYellow,xdefault"`,
    export yellow_bg_black: string `json:"YellowBgBlack" xml:"YellowBgBlack,xdefault"`,
}

export let terminal_colors = Colors { reset: "\033[0m", bold: "\033[1m", dim: "\033[37m", underline: "\033[4m", red: "\033[31m", green: "\033[32m", blue: "\033[34m", cyan: "\033[36m", magenta: "\033[35m", yellow: "\033[33m", red_bg_red: "\033[41;31m", red_bg_white: "\033[41;97m", green_bg_green: "\033[42;32m", green_bg_white: "\033[42;97m", blue_bg_blue: "\033[44;34m", blue_bg_white: "\033[44;97m", cyan_bg_cyan: "\033[46;36m", cyan_bg_black: "\033[46;30m", magenta_bg_magenta: "\033[45;35m", magenta_bg_black: "\033[45;30m", yellow_bg_yellow: "\033[43;33m", yellow_bg_black: "\033[43;30m" }

export function print_text(file: &os::File, level: LogLevel, os_args: [string], callback: (Colors) -> string) {
    let options = output_options_for_args(os_args)
    if options.log_level > level {
        return
    }
    print_text_with_color(file, options.color, callback)
}

export function print_text_with_color(file: &os::File, use_color: UseColor, callback: (Colors) -> string) {
    let mutable use_color_escapes: boolean = false
    when use_color is {
        COLOR_NEVER => {
            use_color_escapes = false
        }
        COLOR_ALWAYS => {
            use_color_escapes = SUPPORTS_COLOR_ESCAPES
        }
        COLOR_IF_TERMINAL => {
            use_color_escapes = get_terminal_info(file).use_color_escapes
        }
    }
    let mutable colors: Colors = Colors {}
    if use_color_escapes {
        colors = terminal_colors
    }
    write_string_with_color(file, callback(colors))
}

export struct SummaryTableEntry {
    export dir: string `json:"Dir" xml:"Dir,xdefault"`,
    export base: string `json:"Base" xml:"Base,xdefault"`,
    export size: string `json:"Size" xml:"Size,xdefault"`,
    export bytes: integer `json:"Bytes" xml:"Bytes,xdefault"`,
    export is_source_map: boolean `json:"IsSourceMap" xml:"IsSourceMap,xdefault"`,
}

// This type is just so we can use Go's native sort function
export type SummaryTable = [SummaryTableEntry]

export function (t: SummaryTable).len() -> integer {
    return t.length()
}

export function (mutable t: SummaryTable).swap(i: integer, j: integer) {
    (t[i], t[j]) = (t[j], t[i])
}

export function (t: SummaryTable).less(i: integer, j: integer) -> boolean {
    let ti = t[i]
    let tj = t[j]
    if not ti.is_source_map and tj.is_source_map {
        return true
    }
    if ti.is_source_map and not tj.is_source_map {
        return false
    }
    if ti.bytes > tj.bytes {
        return true
    }
    if ti.bytes < tj.bytes {
        return false
    }
    if ti.dir < tj.dir {
        return true
    }
    if ti.dir > tj.dir {
        return false
    }
    return ti.base < tj.base
}

// Show a warning icon next to output files that are 1mb or larger
const SIZE_WARNING_THRESHOLD = 1024 * 1024

export function print_summary(use_color: UseColor, mutable table: SummaryTable, start: &time::Time) {
    print_text_with_color(os::stderr, use_color, function(colors: Colors) -> string {
        let is_probably_windows_command_prompt_1 = is_probably_windows_command_prompt()
        let sb = strings::Builder {}
        if table.length() > 0 {
            let info = get_terminal_info(os::stderr)
            let mutable max_length = info.height / 2
            if info.height == 0 {
                max_length = 20
            } else if max_length < 5 {
                max_length = 5
            }
            let length = table.length()
            sort::sort(table)
            if length > max_length {
                table = table[..<max_length]
            }
            let spacing_between_columns = 2
            let mutable has_size_warning = false
            let mutable max_path = 0
            let mutable max_size = 0
            for entry in table {
                let path = entry.dir.length() + entry.base.length()
                let size = entry.size.length() + spacing_between_columns
                if path > max_path {
                    max_path = path
                }
                if size > max_size {
                    max_size = size
                }
                if not entry.is_source_map and (entry.bytes >= SIZE_WARNING_THRESHOLD) {
                    has_size_warning = true
                }
            }
            let margin = "  "
            let mutable layout_width = info.width
            if layout_width < 1 {
                layout_width = DEFAULT_TERMINAL_WIDTH
            }
            layout_width -= 2 * margin.length()
            if has_size_warning {
                layout_width -= 2
            }
            if layout_width > (max_path + max_size) {
                layout_width = max_path + max_size
            }
            sb.write_byte('\n')
            for entry_1 in table {
                let (mutable dir, mutable base) = (entry_1.dir, entry_1.base)
                let path_width = layout_width - max_size
                if (dir.length() + base.length()) > path_width {
                    if dir.length() > 0 {
                        let mutable n = path_width - base.length() - 3
                        if n < 1 {
                            n = 1
                        }
                        dir = "..." + dir[dir.length() - n..]
                    }
                    if (dir.length() + base.length()) > path_width {
                        let mutable n_1 = path_width - dir.length() - 3
                        if n_1 < 0 {
                            n_1 = 0
                        }
                        base = base[..<n_1] + "..."
                    }
                }
                let mutable spacer = layout_width - entry_1.size.length() - dir.length() - base.length()
                if spacer < 0 {
                    spacer = 0
                }
                let mutable size_color = colors.cyan
                let mutable size_warning = ""
                if not entry_1.is_source_map and (entry_1.bytes >= SIZE_WARNING_THRESHOLD) {
                    size_color = colors.yellow
                    if not is_probably_windows_command_prompt_1 {
                        size_warning = " ⚠️"
                    }
                }
                sb.write_string(fmt::sprintf("%s%s%s%s%s%s%s%s%s%s%s%s\n", margin, colors.dim, dir, colors.reset, colors.bold, base, colors.reset, strings::repeat(" ", spacer), size_color, entry_1.size, size_warning, colors.reset))
            }
            if length > max_length {
                let mutable plural_1 = "s"
                if length == (max_length + 1) {
                    plural_1 = ""
                }
                sb.write_string(fmt::sprintf("%s%s...and %d more output file%s...%s\n", margin, colors.dim, length - max_length, plural_1, colors.reset))
            }
        }
        sb.write_byte('\n')
        let mutable lightning_symbol = "⚡ "
        if is_probably_windows_command_prompt_1 {
            lightning_symbol = ""
        }
        if start != nil {
            sb.write_string(fmt::sprintf("%s%sDone in %dms%s\n", lightning_symbol, colors.green, time::since(*start).milliseconds(), colors.reset))
        }
        return sb.string()
    })
}

export type DeferLogKind = uint8

export const DEFER_LOG_ALL: DeferLogKind = 0
export const DEFER_LOG_NO_VERBOSE_OR_DEBUG: DeferLogKind = 1

export function new_defer_log(kind: DeferLogKind, overrides: {MsgID: LogLevel}) -> Log {
    let mutable msgs: SortableMsgs = nil
    let mutex: sync::Mutex = sync::Mutex {}
    let mutable has_errors: boolean = false
    return Log { level: LEVEL_INFO, overrides: overrides, add_msg: function(msg: Msg) {
        if (kind == DEFER_LOG_NO_VERBOSE_OR_DEBUG) and ((msg.kind == VERBOSE) or (msg.kind == DEBUG)) {
            return
        }
        mutex.lock()
        defer mutex.unlock()
        if msg.kind == ERROR {
            has_errors = true
        }
        msgs = msgs.appending(msg)
    }, has_errors: function() -> boolean {
        mutex.lock()
        defer mutex.unlock()
        return has_errors
    }, peek: function() -> [Msg] {
        mutex.lock()
        defer mutex.unlock()
        return ([Msg])::with_length(0).extend(msgs)
    }, done: function() -> [Msg] {
        mutex.lock()
        defer mutex.unlock()
        sort::stable(msgs)
        return msgs
    } }
}

export type UseColor = uint8

export const COLOR_IF_TERMINAL: UseColor = 0
export const COLOR_NEVER: UseColor = 1
export const COLOR_ALWAYS: UseColor = 2

export struct OutputOptions {
    export message_limit: integer `json:"MessageLimit" xml:"MessageLimit,xdefault"`,
    export include_source: boolean `json:"IncludeSource" xml:"IncludeSource,xdefault"`,
    export color: UseColor `json:"Color" xml:"Color,xdefault"`,
    export log_level: LogLevel `json:"LogLevel" xml:"LogLevel,xdefault"`,
    export overrides: {MsgID: LogLevel} `json:"Overrides" xml:"Overrides,xdefault"`,
}

export function (msg: Msg).string(options: OutputOptions, terminal_info: TerminalInfo) -> string {
    let mutable text = msg_string(options.include_source, terminal_info, msg.id, msg.kind, msg.data, msg.plugin_name)
    let mutable old_data: MsgData = MsgData {}
    for (i, note) in msg.notes {
        if options.include_source and ((i == 0) or (strings::index_byte(old_data.text, '\n') >= 0) or (old_data.location != nil)) {
            text += "\n"
        }
        text += msg_string(options.include_source, terminal_info, MSG_ID_NONE, NOTE, note, "")
        old_data = note
    }
    if options.include_source {
        text += "\n"
    }
    return text
}

// The number of margin characters in addition to the line number
const EXTRA_MARGIN_CHARS = 9

function margin_with_line_text(max_margin: integer, line: integer) -> string {
    let number = fmt::sprintf("%d", line)
    return fmt::sprintf("      %s%s │ ", strings::repeat(" ", max_margin - number.length()), number)
}

function empty_margin_text(max_margin: integer, is_last: boolean) -> string {
    let space = strings::repeat(" ", max_margin)
    if is_last {
        return fmt::sprintf("      %s ╵ ", space)
    }
    return fmt::sprintf("      %s │ ", space)
}

function msg_string(include_source: boolean, terminal_info: TerminalInfo, id: MsgID, kind: MsgKind, data: MsgData, mutable plugin_name: string) -> string {
    if not include_source {
        {
            let loc = data.location
            if loc != nil {
                return fmt::sprintf("%s: %s: %s\n", loc.file, kind.string(), data.text)
            }
        }
        return fmt::sprintf("%s: %s\n", kind.string(), data.text)
    }
    let mutable colors: Colors = Colors {}
    if terminal_info.use_color_escapes {
        colors = terminal_colors
    }
    let mutable icon_color: string = ""
    let mutable kind_color_brackets: string = ""
    let mutable kind_color_text: string = ""
    let mutable location = ""
    if data.location != nil {
        let max_margin = fmt::sprintf("%d", data.location.line).length()
        let d = detail_struct(data, terminal_info, max_margin)
        if d.suggestion != "" {
            location = fmt::sprintf("\n    %s:%d:%d:\n%s%s%s%s%s%s\n%s%s%s%s%s\n%s%s%s%s%s\n%s", d.path, d.line, d.column, colors.dim, d.source_before, colors.green, d.source_marked, colors.dim, d.source_after, empty_margin_text(max_margin, false), d.indent, colors.green, d.marker, colors.dim, empty_margin_text(max_margin, true), d.indent, colors.green, d.suggestion, colors.reset, d.content_after)
        } else {
            location = fmt::sprintf("\n    %s:%d:%d:\n%s%s%s%s%s%s\n%s%s%s%s%s\n%s", d.path, d.line, d.column, colors.dim, d.source_before, colors.green, d.source_marked, colors.dim, d.source_after, empty_margin_text(max_margin, true), d.indent, colors.green, d.marker, colors.reset, d.content_after)
        }
    }
    when kind is {
        VERBOSE => {
            icon_color = colors.cyan
            kind_color_brackets = colors.cyan_bg_cyan
            kind_color_text = colors.cyan_bg_black
        }
        DEBUG => {
            icon_color = colors.green
            kind_color_brackets = colors.green_bg_green
            kind_color_text = colors.green_bg_white
        }
        INFO => {
            icon_color = colors.blue
            kind_color_brackets = colors.blue_bg_blue
            kind_color_text = colors.blue_bg_white
        }
        ERROR => {
            icon_color = colors.red
            kind_color_brackets = colors.red_bg_red
            kind_color_text = colors.red_bg_white
        }
        WARNING => {
            icon_color = colors.yellow
            kind_color_brackets = colors.yellow_bg_yellow
            kind_color_text = colors.yellow_bg_black
        }
        NOTE => {
            let sb = strings::Builder {}
            for line in strings::split(data.text, "\n") {
                {
                    let mutable wrap_width = terminal_info.width
                    if wrap_width > 2 {
                        if not data.disable_maximum_width and (wrap_width > 100) {
                            wrap_width = 100
                        }
                        for run in wrap_words_in_string(line, wrap_width - 2) {
                            sb.write_string("  ")
                            sb.write_string(linkify_text(run, colors.underline, colors.reset))
                            sb.write_byte('\n')
                        }
                        continue
                    }
                }
                sb.write_string("  ")
                sb.write_string(linkify_text(line, colors.underline, colors.reset))
                sb.write_byte('\n')
            }
            sb.write_string(location)
            return sb.string()
        }
    }
    if plugin_name != "" {
        plugin_name = fmt::sprintf(" %s%s[plugin %s]%s", colors.bold, colors.magenta, plugin_name, colors.reset)
    }
    let mutable msg_id = msg_id_to_string(id)
    if msg_id != "" {
        msg_id = fmt::sprintf(" [%s]", msg_id)
    }
    return fmt::sprintf("%s%s %s[%s%s%s]%s %s%s%s%s%s\n%s", icon_color, kind.icon(), kind_color_brackets, kind_color_text, kind.string(), kind_color_brackets, colors.reset, colors.bold, data.text, colors.reset, plugin_name, msg_id, location)
}

function linkify_text(mutable text: string, underline: string, reset: string) -> string {
    if underline == "" {
        return text
    }
    let https = strings::index(text, "https://")
    if https == -1 {
        return text
    }
    let sb = strings::Builder {}
    loop {
        let https_1 = strings::index(text, "https://")
        if https_1 == -1 {
            break
        }
        let mutable end = strings::index_byte(text[https_1..], ' ')
        if end == -1 {
            end = text.length()
        } else {
            end += https_1
        }
        if end > https_1 {
            when text[end - 1] is {
                '.' | ',' | '?' | '!' | ')' | ']' | '}' => {
                    end -= 1
                }
            }
        }
        sb.write_string(text[..<https_1])
        sb.write_string(underline)
        sb.write_string(text[https_1..<end])
        sb.write_string(reset)
        text = text[end..]
    }
    sb.write_string(text)
    return sb.string()
}

function wrap_words_in_string(mutable text: string, width: integer) -> [string] {
    let mutable runs = ([string])::with_length(0)
    label 'outer:
    while text != "" {
        let mutable i = 0
        let mutable x = 0
        let mutable word_end_i = 0
        while (i < text.length()) and (text[i] == ' ') {
            i += 1
            x += 1
        }
        while i < text.length() {
            let old_word_end_i = word_end_i
            let word_start_i = i
            while i < text.length() {
                let (c, width_1) = utf8::decode_rune_in_string(text[i..])
                if c == ' ' {
                    break
                }
                i += width_1
                x += 1
            }
            word_end_i = i
            if (word_start_i > 0) and (x > width) {
                runs = runs.appending(text[..<old_word_end_i])
                text = text[word_start_i..]
                continue 'outer
            }
            while (i < text.length()) and (text[i] == ' ') {
                i += 1
                x += 1
            }
        }
        break
    }
    while (text.length() > 0) and (text[text.length() - 1] == ' ') {
        text = text[..<text.length() - 1]
    }
    runs = runs.appending(text)
    return runs
}

export struct MsgDetail {
    export source_before: string `json:"SourceBefore" xml:"SourceBefore,xdefault"`,
    export source_marked: string `json:"SourceMarked" xml:"SourceMarked,xdefault"`,
    export source_after: string `json:"SourceAfter" xml:"SourceAfter,xdefault"`,
    export indent: string `json:"Indent" xml:"Indent,xdefault"`,
    export marker: string `json:"Marker" xml:"Marker,xdefault"`,
    export suggestion: string `json:"Suggestion" xml:"Suggestion,xdefault"`,
    export content_after: string `json:"ContentAfter" xml:"ContentAfter,xdefault"`,
    export path: string `json:"Path" xml:"Path,xdefault"`,
    export line: integer `json:"Line" xml:"Line,xdefault"`,
    export column: integer `json:"Column" xml:"Column,xdefault"`,
}

// It's not common for large files to have many warnings. But when it happens,
// we want to make sure that it's not too slow. Source code locations are
// represented as byte offsets for compactness but transforming these to
// line/column locations for warning messages requires scanning through the
// file. A naive approach for this would cause O(n^2) scanning time for n
// warnings distributed throughout the file.
//
// Warnings are typically generated sequentially as the file is scanned. So
// one way of optimizing this is to just start scanning from where we left
// off last time instead of always starting from the beginning of the file.
// That's what this object does.
//
// Another option could be to eagerly populate an array of line/column offsets
// and then use binary search for each query. This might slow down the common
// case of a file with only at most a few warnings though, so think before
// optimizing too much. Performance in the zero or one warning case is by far
// the most important.
export struct LineColumnTracker {
    contents: string,
    pretty_path: string,
    offset: int32,
    line: int32,
    line_start: int32,
    line_end: int32,
    has_line_start: boolean,
    has_line_end: boolean,
    has_source: boolean,
}

export function make_line_column_tracker(source: &Source) -> LineColumnTracker {
    if source == nil {
        return LineColumnTracker { has_source: false }
    }
    return LineColumnTracker { contents: source.contents, pretty_path: source.pretty_path, has_line_start: true, has_source: true }
}

export function (tracker: &LineColumnTracker).msg_data(r: Range, text: string) -> MsgData {
    return MsgData { text: text, location: tracker.msg_location_or_nil(r) }
}

function (mutable t: &LineColumnTracker).scan_to(offset: int32) {
    let contents = t.contents
    let mutable i = t.offset
    if i < offset {
        loop {
            let (r, size) = utf8::decode_rune_in_string(contents[i..])
            i += (size as int32)
            when r is {
                '\n' => {
                    t.has_line_start = true
                    t.has_line_end = false
                    t.line_start = i
                    if (i == (size as int32)) or (contents[i - (size as int32) - 1] != '\r') {
                        t.line += 1
                    }
                }
                '\r' | '\u2028' | '\u2029' => {
                    t.has_line_start = true
                    t.has_line_end = false
                    t.line_start = i
                    t.line += 1
                }
            }
            if i >= offset {
                t.offset = i
                return
            }
        }
    }
    if i > offset {
        loop {
            let (r_1, size_1) = utf8::decode_last_rune_in_string(contents[..<i])
            i -= (size_1 as int32)
            when r_1 is {
                '\n' => {
                    t.has_line_start = false
                    t.has_line_end = true
                    t.line_end = i
                    if (i == 0) or (contents[i - 1] != '\r') {
                        t.line -= 1
                    }
                }
                '\r' | '\u2028' | '\u2029' => {
                    t.has_line_start = false
                    t.has_line_end = true
                    t.line_end = i
                    t.line -= 1
                }
            }
            if i <= offset {
                t.offset = i
                return
            }
        }
    }
}

function (mutable t: &LineColumnTracker).compute_line_and_column(offset: integer) -> (integer, integer, integer, integer) {
    t.scan_to((offset as int32))
    if not t.has_line_start {
        let contents = t.contents
        let mutable i = t.offset
        while i > 0 {
            let (r, size) = utf8::decode_last_rune_in_string(contents[..<i])
            if (r == '\n') or (r == '\r') or (r == '\u2028') or (r == '\u2029') {
                break
            }
            i -= (size as int32)
        }
        t.has_line_start = true
        t.line_start = i
    }
    if not t.has_line_end {
        let contents_1 = t.contents
        let mutable i_1 = t.offset
        let n = (contents_1.length() as int32)
        while i_1 < n {
            let (r_1, size_1) = utf8::decode_rune_in_string(contents_1[i_1..])
            if (r_1 == '\n') or (r_1 == '\r') or (r_1 == '\u2028') or (r_1 == '\u2029') {
                break
            }
            i_1 += (size_1 as int32)
        }
        t.has_line_end = true
        t.line_end = i_1
    }
    return ((t.line as integer), offset - (t.line_start as integer), (t.line_start as integer), (t.line_end as integer))
}

export function (tracker: &LineColumnTracker).msg_location_or_nil(r: Range) -> &MsgLocation {
    if (tracker == nil) or not tracker.has_source {
        return nil
    }
    let (line_count, column_count, line_start, line_end) = tracker.compute_line_and_column((r.loc.start as integer))
    return &MsgLocation { file: tracker.pretty_path, line: line_count + 1, column: column_count, length: (r.len as integer), line_text: tracker.contents[line_start..<line_end] }
}

function detail_struct(data: MsgData, terminal_info: TerminalInfo, max_margin: integer) -> MsgDetail {
    let mutable loc = *data.location
    let mutable end_of_first_line = loc.line_text.length()
    for (i, c) in loc.line_text {
        if (c == '\r') or (c == '\n') or (c == '\u2028') or (c == '\u2029') {
            end_of_first_line = i
            break
        }
    }
    let first_line = loc.line_text[..<end_of_first_line]
    let mutable after_first_line = loc.line_text[end_of_first_line..]
    if (after_first_line != "") and not strings::has_suffix(after_first_line, "\n") {
        after_first_line += "\n"
    }
    if loc.line < 0 {
        loc.line = 0
    }
    if loc.column < 0 {
        loc.column = 0
    }
    if loc.length < 0 {
        loc.length = 0
    }
    if loc.column > end_of_first_line {
        loc.column = end_of_first_line
    }
    if loc.length > (end_of_first_line - loc.column) {
        loc.length = end_of_first_line - loc.column
    }
    let spaces_per_tab = 2
    let mutable line_text = render_tab_stops(first_line, spaces_per_tab)
    let text_up_to_loc = render_tab_stops(first_line[..<loc.column], spaces_per_tab)
    let mutable marker_start = text_up_to_loc.length()
    let mutable marker_end = marker_start
    let mutable indent = strings::repeat(" ", estimate_width_in_terminal(text_up_to_loc))
    let mutable marker = "^"
    if loc.length > 0 {
        marker_end = render_tab_stops(first_line[..<loc.column + loc.length], spaces_per_tab).length()
    }
    if marker_start > line_text.length() {
        marker_start = line_text.length()
    }
    if marker_end > line_text.length() {
        marker_end = line_text.length()
    }
    if marker_end < marker_start {
        marker_end = marker_start
    }
    let mutable width = terminal_info.width
    if width < 1 {
        width = DEFAULT_TERMINAL_WIDTH
    }
    width -= max_margin + EXTRA_MARGIN_CHARS
    if width < 1 {
        width = 1
    }
    if loc.column == end_of_first_line {
        width -= 1
    }
    if line_text.length() > width {
        let mutable slice_start = ((marker_start + marker_end) - width) / 2
        if slice_start > (marker_start - (width / 5)) {
            slice_start = marker_start - (width / 5)
        }
        if slice_start < 0 {
            slice_start = 0
        }
        if slice_start > (line_text.length() - width) {
            slice_start = line_text.length() - width
        }
        let slice_end = slice_start + width
        let mutable sliced_line = line_text[slice_start..<slice_end]
        marker_start -= slice_start
        marker_end -= slice_start
        if marker_start < 0 {
            marker_start = 0
        }
        if marker_end > sliced_line.length() {
            marker_end = sliced_line.length()
        }
        if (sliced_line.length() > 3) and (slice_start > 0) {
            sliced_line = "..." + sliced_line[3..]
            if marker_start < 3 {
                marker_start = 3
            }
        }
        if (sliced_line.length() > 3) and (slice_end < line_text.length()) {
            sliced_line = sliced_line[..<sliced_line.length() - 3] + "..."
            if marker_end > (sliced_line.length() - 3) {
                marker_end = sliced_line.length() - 3
            }
            if marker_end < marker_start {
                marker_end = marker_start
            }
        }
        line_text = sliced_line
        indent = strings::repeat(" ", estimate_width_in_terminal(line_text[..<marker_start]))
    }
    if (marker_end - marker_start) > 1 {
        marker = strings::repeat("~", estimate_width_in_terminal(line_text[marker_start..<marker_end]))
    }
    let margin = margin_with_line_text(max_margin, loc.line)
    return MsgDetail { path: loc.file, line: loc.line, column: loc.column, source_before: margin + line_text[..<marker_start], source_marked: line_text[marker_start..<marker_end], source_after: line_text[marker_end..], indent: indent, marker: marker, suggestion: loc.suggestion, content_after: after_first_line }
}

// Estimate the number of columns this string will take when printed
function estimate_width_in_terminal(mutable text: string) -> integer {
    let mutable width = 0
    while text != "" {
        let (c, size) = utf8::decode_rune_in_string(text)
        text = text[size..]
        if c != 0xFEFF {
            width += 1
        }
    }
    return width
}

function render_tab_stops(with_tabs: string, spaces_per_tab: integer) -> string {
    if not strings::contains_rune(with_tabs, '\t') {
        return with_tabs
    }
    let without_tabs = strings::Builder {}
    let mutable count = 0
    for c in with_tabs {
        if c == '\t' {
            let spaces = spaces_per_tab - (count % spaces_per_tab)
            {
                let mutable i = 0
                while i < spaces {
                    without_tabs.write_rune(' ')
                    count += 1
                    i += 1
                }
            }
        } else {
            without_tabs.write_rune(c)
            count += 1
        }
    }
    return without_tabs.string()
}

export function (log: Log).add_error(tracker: &LineColumnTracker, r: Range, text: string) {
    log.add_msg(Msg { kind: ERROR, data: tracker.msg_data(r, text) })
}

export function (log: Log).add_id(id: MsgID, kind: MsgKind, tracker: &LineColumnTracker, r: Range, text: string) {
    {
        let (override, ok) = allow_override(log.overrides, id, kind)
        if ok {
            log.add_msg(Msg { id: id, kind: override, data: tracker.msg_data(r, text) })
        }
    }
}

export function (log: Log).add_error_with_notes(tracker: &LineColumnTracker, r: Range, text: string, notes: [MsgData]) {
    log.add_msg(Msg { kind: ERROR, data: tracker.msg_data(r, text), notes: notes })
}

export function (log: Log).add_id_with_notes(id: MsgID, kind: MsgKind, tracker: &LineColumnTracker, r: Range, text: string, notes: [MsgData]) {
    {
        let (override, ok) = allow_override(log.overrides, id, kind)
        if ok {
            log.add_msg(Msg { id: id, kind: override, data: tracker.msg_data(r, text), notes: notes })
        }
    }
}

export function (log: Log).add_msg_id(id: MsgID, mutable msg: Msg) {
    {
        let (override, ok) = allow_override(log.overrides, id, msg.kind)
        if ok {
            msg.id = id
            msg.kind = override
            log.add_msg(msg)
        }
    }
}

function allow_override(overrides: {MsgID: LogLevel}, id: MsgID, kind: MsgKind) -> (MsgKind, boolean) {
    {
        let (log_level, ok) = overrides[id]
        if ok {
            when log_level is {
                LEVEL_VERBOSE => {
                    return (VERBOSE, true)
                }
                LEVEL_DEBUG => {
                    return (DEBUG, true)
                }
                LEVEL_INFO => {
                    return (INFO, true)
                }
                LEVEL_WARNING => {
                    return (WARNING, true)
                }
                LEVEL_ERROR => {
                    return (ERROR, true)
                }
                _ => {
                    return ((0 as MsgKind), false)
                }
            }
        }
    }
    return (kind, true)
}

export struct StringInJSTableEntry {
    inner_line: int32,
    inner_column: int32,
    inner_loc: Loc,
    outer_loc: Loc,
}

// For Yarn PnP we sometimes parse JSON embedded in a JS string. This generates
// a table that remaps locations inside the embedded JSON string literal into
// locations in the actual JS file, which makes them easier to understand.
export function generate_string_in_js_table(outer_contents: string, outer_string_literal_loc: Loc, inner_contents: string) -> [StringInJSTableEntry] {
    let mutable table: [StringInJSTableEntry] = nil
    _ = table
    let mutable i = (0 as int32)
    let n = (inner_contents.length() as int32)
    let mutable line = (1 as int32)
    let mutable column = (0 as int32)
    let mutable loc = Loc { start: outer_string_literal_loc.start + 1 }
    while i < n {
        loop {
            {
                let (mutable c, _) = utf8::decode_rune_in_string(outer_contents[loc.start..])
                if c != '\\' {
                    break
                }
            }
            let (mutable c_1, mutable width) = utf8::decode_rune_in_string(outer_contents[loc.start + 1..])
            when c_1 is {
                '\n' | '\r' | '\u2028' | '\u2029' => {
                    loc.start += 1 + (width as int32)
                    if (c_1 == '\r') and (outer_contents[loc.start] == '\n') {
                        loc.start += 1
                    }
                    continue
                }
            }
            break
        }
        let (mutable c_2, mutable width_1) = utf8::decode_rune_in_string(inner_contents[i..])
        table = table.appending(StringInJSTableEntry { inner_line: line, inner_column: column, inner_loc: Loc { start: i }, outer_loc: loc })
        if table.length() > 1 {
            {
                let last = table[table.length() - 2]
                if (line == last.inner_line) and ((loc.start - column) == (last.outer_loc.start - last.inner_column)) {
                    table = table[..<table.length() - 1]
                }
            }
        }
        when c_2 is {
            '\n' | '\r' | '\u2028' | '\u2029' => {
                line += 1
                column = 0
                if (c_2 == '\r') and ((i + 1) < n) and (inner_contents[i + 1] == '\n') {
                    i += 1
                }
            }
            _ => {
                column += (width_1 as int32)
            }
        }
        i += (width_1 as int32)
        (c_2, width_1) = utf8::decode_rune_in_string(outer_contents[loc.start..])
        if (c_2 == '\r') and (outer_contents[loc.start + 1] == '\n') {
            loc.start += 2
        } else if c_2 != '\\' {
            loc.start += (width_1 as int32)
        } else {
            (c_2, width_1) = utf8::decode_rune_in_string(outer_contents[loc.start + 1..])
            when c_2 is {
                'x' => {
                    loc.start += 1 + 2
                }
                'u' => {
                    loc.start += 1
                    if outer_contents[loc.start] == '{' {
                        while outer_contents[loc.start] != '}' {
                            loc.start += 1
                        }
                        loc.start += 1
                    } else {
                        loc.start += 4
                    }
                }
                '\n' | '\r' | '\u2028' | '\u2029' => {
                    break
                }
                _ => {
                    loc.start += 1 + (width_1 as int32)
                }
            }
        }
    }
    return table
}

export function remap_string_in_js_loc(table: [StringInJSTableEntry], inner_loc: Loc) -> Loc {
    let mutable count = table.length()
    let mutable index = 0
    while count > 0 {
        let step = count / 2
        let i = index + step
        if (i + 1) < table.length() {
            {
                let mutable entry = table[i + 1]
                if entry.inner_loc.start < inner_loc.start {
                    index = i + 1
                    count -= step + 1
                    continue
                }
            }
        }
        count = step
    }
    let mutable entry_1 = table[index]
    entry_1.outer_loc.start += inner_loc.start - entry_1.inner_loc.start
    return entry_1.outer_loc
}

export function new_string_in_js_log(mutable log: Log, outer_tracker: &LineColumnTracker, table: [StringInJSTableEntry]) -> Log {
    let old_add_msg = log.add_msg
    let remap_line_and_column_to_loc = function(line: int32, column: int32) -> Loc {
        let mutable count = table.length()
        let mutable index = 0
        while count > 0 {
            let step = count / 2
            let i = index + step
            if (i + 1) < table.length() {
                {
                    let mutable entry = table[i + 1]
                    if (entry.inner_line < line) or ((entry.inner_line == line) and (entry.inner_column < column)) {
                        index = i + 1
                        count -= step + 1
                        continue
                    }
                }
            }
            count = step
        }
        let mutable entry_1 = table[index]
        entry_1.outer_loc.start += column - entry_1.inner_column
        return entry_1.outer_loc
    }
    let remap_data = function(mutable data: MsgData) -> MsgData {
        if data.location == nil {
            return data
        }
        let mutable r = Range { loc: remap_line_and_column_to_loc((data.location.line as int32), (data.location.column as int32)) }
        if data.location.length != 0 {
            r.len = remap_line_and_column_to_loc((data.location.line as int32), ((data.location.column + data.location.length) as int32)).start - r.loc.start
        }
        let mutable location = outer_tracker.msg_data(r, data.text).location
        location.suggestion = data.location.suggestion
        data.location = location
        return data
    }
    log.add_msg = function(mutable msg: Msg) {
        msg.data = remap_data(msg.data)
        for (i_1, note) in msg.notes {
            msg.notes[i_1] = remap_data(note)
        }
        old_add_msg(msg)
    }
    return log
}
