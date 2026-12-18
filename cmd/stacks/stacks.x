// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build linux || darwin

// The stacks command finds all gopls stack traces reported by
// telemetry in the past 7 days, and reports their associated GitHub
// issue, creating new issues as needed.
//
// The association of stacks with GitHub issues (labelled
// gopls/telemetry-wins) is represented in two different ways by the
// body (first comment) of the issue:
//
//  1. Each distinct stack is identified by an ID, 6-digit base64
//     string such as "TwtkSg". If a stack's ID appears anywhere
//     within the issue body, the stack is associated with the issue.
//
//     Some problems are highly deterministic, resulting in many
//     field reports of the exact same stack. For such problems, a
//     single ID in the issue body suffices to record the
//     association. But most problems are exhibited in a variety of
//     ways, leading to multiple field reports of similar but
//     distinct stacks. Hence the following way to associate stacks
//     with issues.
//
//  2. Each GitHub issue body may start with a code block of this form:
//
//     ```
//     #!stacks
//     "runtime.sigpanic" && "golang.hover:+170"
//     ```
//
//     The first line indicates the purpose of the block; the
//     remainder is a predicate that matches stacks.
//     It is an expression defined by this grammar:
//
//     >  expr = "string literal"
//     >       | ( expr )
//     >       | ! expr
//     >       | expr && expr
//     >       | expr || expr
//
//     Each string literal must match complete words in the text.
//     The predicate is evaluated separately for each configuration,
//     against text consisting of the stack followed by one line of the form
//
//     GOTOOLCHAIN=go1.23.0 GOOS=darwin GOARCH=arm64 golang.org/x/tools/gopls@v0.22.0
//
//     As an example of literal matching, "fu+12" matches "x:fu+12 "
//     but not "fu:123" or "snafu+12"; it is not a regular expression.
//     The other productions are boolean operations.
//
//     The stacks command gathers all such predicates out of the
//     labelled issues and evaluates each one against each new stack.
//     If the predicate for an issue matches, the issue is considered
//     to have "claimed" the stack: the stack command appends a
//     comment containing the new (variant) stack to the issue, and
//     appends the stack's ID to the last line of the issue body.
//
//     It is an error if two issues' predicates attempt to claim the
//     same stack.

module main

import bytes
import context
import encoding.base64
import encoding.json
import flag
import fmt
import x.ast
import x.parser
import x.token
import hash.fnv
import io
import log
import net.http
import net.url
import os
import os.exec
import path
import path.filepath
import regexp
import runtime
import slices
import sort
import strconv
import strings
import time
import unicode
import "golang.org/x/mod/semver"
import "golang.org/x/sys/unix"
import "golang.org/x/telemetry"
import "golang.org/x/telemetry/internal/browser"

// flags
let program_flag = flag::string_val("program", "golang.org/x/tools/gopls", "Package path of program to process")
let days_flag = flag::int_val("days", 7, "number of previous days of telemetry data to read")
let dry_run = flag::bool_val("n", false, "dry run, avoid updating issues")
let verbose = flag::bool_val("v", false, "verbose")

// ProgramConfig is the configuration for processing reports for a specific
// program.
export struct ProgramConfig {
    export program: string `json:"Program" xml:"Program,xdefault"`,
    export include_client: boolean `json:"IncludeClient" xml:"IncludeClient,xdefault"`,
    export search_label: string `json:"SearchLabel" xml:"SearchLabel,xdefault"`,
    export new_issue_prefix: string `json:"NewIssuePrefix" xml:"NewIssuePrefix,xdefault"`,
    export new_issue_labels: [string] `json:"NewIssueLabels" xml:"NewIssueLabels,xdefault"`,
    export match_symbol_prefix: string `json:"MatchSymbolPrefix" xml:"MatchSymbolPrefix,xdefault"`,
    export ignore_symbol_contains: [string] `json:"IgnoreSymbolContains" xml:"IgnoreSymbolContains,xdefault"`,
    export repository: string `json:"Repository" xml:"Repository,xdefault"`,
}

let programs = ({string: ProgramConfig}) { "golang.org/x/tools/gopls": ProgramConfig { program: "golang.org/x/tools/gopls", include_client: true, search_label: "gopls/telemetry-wins", new_issue_prefix: "x/tools/gopls", new_issue_labels: ([string]) { "gopls", "Tools", "gopls/telemetry-wins", "NeedsInvestigation" }, match_symbol_prefix: "golang.org/x/tools/gopls/", ignore_symbol_contains: ([string]) { "internal/util/bug.", "internal/bug." }, repository: "golang/go" }, "cmd/compile": ProgramConfig { program: "cmd/compile", search_label: "compiler/telemetry-wins", new_issue_prefix: "cmd/compile", new_issue_labels: ([string]) { "compiler/runtime", "compiler/telemetry-wins", "NeedsInvestigation" }, match_symbol_prefix: "cmd/compile", ignore_symbol_contains: ([string]) { "Fatal", "cmd/compile/internal/base.Assert", "cmd/compile/internal/noder.assert", "cmd/compile/internal/ssa.Compile.func1", "cmd/compile/internal/types2.(*Checker).handleBailout", "cmd/compile/internal/gc.handlePanic" }, repository: "golang/go" }, "github.com/go-delve/delve/cmd/dlv": ProgramConfig { program: "github.com/go-delve/delve/cmd/dlv", include_client: false, search_label: "delve/telemetry-wins", new_issue_prefix: "telemetry report", new_issue_labels: ([string]) { "delve/telemetry-wins" }, match_symbol_prefix: "github.com/go-delve/delve", ignore_symbol_contains: ([string]) { "service/dap.(*Session).recoverPanic", "rpccommon.newInternalError", "rpccommon.(*ServerImpl).serveJSONCodec" }, repository: "go-delve/delve" } }

function main() {
    log::set_flags(0)
    log::set_prefix("stacks: ")
    flag::parse()
    let mutable ghclient: &GithubClient = nil
    {
        let (home, mutable err) = os::user_home_dir()
        if err != nil {
            log::fatal(err)
        }
        let token_file = filepath::join(home, ".stacks.token")
        let (content, _tmp) = os::read_file(token_file)
        err = _tmp
        if err != nil {
            log::fatalf("cannot read GitHub authentication token: %v", err)
        }
        ghclient = &GithubClient { auth_token: (bytes::trim_space(content) as string) }
    }
    let (pcfg, ok) = programs[*program_flag]
    if not ok {
        log::fatalf("unknown -program %s", *program_flag)
    }
    let (stacks, distinct_stacks, stack_to_url, mutable err_1) = read_reports(pcfg, *days_flag)
    if err_1 != nil {
        log::fatalf("Error reading reports: %v", err_1)
    }
    let (issues, _tmp_1) = read_issues(ghclient, pcfg)
    err_1 = _tmp_1
    if err_1 != nil {
        log::fatalf("Error reading issues: %v", err_1)
    }
    let claimed_by = claim_stacks(issues, stacks)
    update_issues(ghclient, pcfg.repository, issues, stacks, stack_to_url)
    // Both vars map the summary line to the stack count.
    let mutable existing_issues = ({string: int64})::new()
    let mutable new_issues = ({string: int64})::new()
    let mutable all_stacks: int64 = 0
    let mutable corrupt_stacks: int64 = 0
    let mutable corrupt_issues = ({integer: boolean})::new()
    for (stack, counts) in stacks {
        let id = stack_id(stack)
        let mutable total: int64 = 0
        for (_, count) in counts {
            total += count
        }
        all_stacks += total
        {
            let (issue, ok_1) = claimed_by[id]
            if ok_1 {
                let mutable state = issue.state
                if (issue.state == "closed") and (issue.state_reason == "completed") {
                    state = "completed"
                }
                let mutable summary = fmt::sprintf("#%d: %s [%s]", issue.number, issue.title, state)
                if (state == "completed") and (issue.milestone != nil) {
                    summary += " milestone " + strings::trim_prefix(issue.milestone.title, "gopls/")
                }
                existing_issues[summary] += total
                if slices::contains_func(issue.labels, function(label_: Label) -> boolean {
                    return strings::has_suffix(label_.name, "/memory-corruption")
                }) {
                    corrupt_stacks += total
                    corrupt_issues[issue.number] = true
                }
            } else {
                let title = new_issue(pcfg, stack, id, stack_to_url[stack], counts)
                let mutable summary_1 = fmt::sprintf("%s: %s [%s]", id, title, "new")
                new_issues[summary_1] += total
            }
        }
    }
    fmt::printf("\nFound %d distinct stacks in last %v days:\n", distinct_stacks, *days_flag)
    let print_1 = function(caption: string, issues_1: {string: int64}) {
        let keys = key_slice(issues_1)
        sort::slice(keys, function(i: integer, j: integer) -> boolean {
            return issues_1[keys[i]] > issues_1[keys[j]]
        })
        fmt::printf("%s issues:\n", caption)
        for summary_2 in keys {
            let count_1 = issues_1[summary_2]
            if is_terminal(os::stdout) and (strings::contains(summary_2, "[closed]") or strings::contains(summary_2, "[completed]")) {
                summary_2 = "\x1B[37m" + summary_2 + "\x1B[0m"
            }
            fmt::printf("%s (n=%d)\n", summary_2, count_1)
        }
        if keys.length() == 0 {
            fmt::println(" (none)")
        }
    }
    print_1("\nExisting", existing_issues)
    print_1("\nNew", new_issues)
    let causes = existing_issues.length() + new_issues.length()
    fmt::printf("\nMemory corruption: %d/%d (%.2g%%) of reports, %d/%d (%.2g%%) of causes\n", corrupt_stacks, all_stacks, ((corrupt_stacks as float) * 100) / (all_stacks as float), corrupt_issues.length(), causes, ((corrupt_issues.length() as float) * 100) / (causes as float))
}

// Info is used as a key for de-duping and aggregating.
// Do not add detail about particular records (e.g. data, telemetry URL).
export struct Info {
    export program: string `json:"Program" xml:"Program,xdefault"`,
    export program_version: string `json:"ProgramVersion" xml:"ProgramVersion,xdefault"`,
    export go_version: string `json:"GoVersion" xml:"GoVersion,xdefault"`,
    export goos: string `json:"GOOS" xml:"GOOS,xdefault"`,
    export goarch: string `json:"GOARCH" xml:"GOARCH,xdefault"`,
    export gopls_client: string `json:"GoplsClient" xml:"GoplsClient,xdefault"`,
}

export function (info: Info).string() -> string {
    let mutable s = fmt::sprintf("%s@%s %s %s/%s", info.program, info.program_version, info.go_version, info.goos, info.goarch)
    if info.gopls_client != "" {
        s += " gopls.client=" + info.gopls_client
    }
    return s
}

// readReports downloads telemetry stack reports for a program from the
// specified number of most recent days.
//
// stacks is a map of stack text to program metadata to stack+metadata report
// count.
// distinctStacks is the number of distinct stacks across all reports.
// stackToURL maps the stack text to the oldest telemetry JSON report it was
// included in.
function read_reports(pcfg: ProgramConfig, days: integer) -> ({string: {Info: int64}}, integer, {string: string}, Error) {
    let mutable stacks: {string: {Info: int64}} = nil
    let mutable distinct_stacks: integer = 0
    let mutable stack_to_url: {string: string} = nil
    let mutable err: Error = nil
    function() {
        log::println("Reading reports...")
        stacks = ({string: {Info: int64}})::new()
        stack_to_url = ({string: string})::new()
        let t = time::now()
        for i in 0..<days {
            let date = t.add(-((i + 1) as time::Duration) * 24 * time::HOUR).format(time::DATE_ONLY)
            let url_1 = fmt::sprintf("https://telemetry.go.dev/data/%s", date)
            let (resp, err_1) = http::get(url_1)
            if err_1 != nil {
                (stacks, distinct_stacks, stack_to_url, err) = (nil, 0, nil, fmt::errorf("error on GET %s: %v", url_1, err_1))
                return
            }
            defer resp.body.close()
            if resp.status_code != 200 {
                (stacks, distinct_stacks, stack_to_url, err) = (nil, 0, nil, fmt::errorf("GET %s returned %d %s", url_1, resp.status_code, resp.status))
                return
            }
            let dec = json::new_decoder(resp.body)
            loop {
                let report: telemetry::Report = telemetry::Report {}
                {
                    let err_2 = dec.decode(&report)
                    if err_2 != nil {
                        if err_2 == io::eof {
                            break
                        }
                        (stacks, distinct_stacks, stack_to_url, err) = (nil, 0, nil, fmt::errorf("error decoding report: %v", err_2))
                        return
                    }
                }
                for prog in report.programs {
                    if prog.program != pcfg.program {
                        continue
                    }
                    if prog.stacks.length() == 0 {
                        continue
                    }
                    if prog.version == "devel" {
                        continue
                    }
                    let mutable client_suffix: string = ""
                    if pcfg.include_client {
                        let mutable clients: [string] = nil
                        for (key, _) in prog.counters {
                            {
                                let (client, ok) = strings::cut_prefix(key, "gopls/client:")
                                if ok {
                                    clients = clients.appending(client)
                                }
                            }
                        }
                        sort::strings(clients)
                        if clients.length() > 0 {
                            client_suffix = strings::join(clients, ",")
                        }
                    }
                    let info = Info { program: prog.program, program_version: prog.version, go_version: prog.go_version, goos: prog.goos, goarch: prog.goarch, gopls_client: client_suffix }
                    for (stack, count) in prog.stacks {
                        let mutable counts = stacks[stack]
                        if counts == nil {
                            counts = ({Info: int64})::new()
                            stacks[stack] = counts
                        }
                        counts[info] += count
                        stack_to_url[stack] = url_1
                    }
                    distinct_stacks += prog.stacks.length()
                }
            }
        }
        (stacks, distinct_stacks, stack_to_url, err) = (stacks, distinct_stacks, stack_to_url, nil)
        return
    }()
    return (stacks, distinct_stacks, stack_to_url, err)
}

// readIssues returns all existing issues for the given program and parses any
// predicates.
function read_issues(cli: &GithubClient, pcfg: ProgramConfig) -> ([&Issue], Error) {
    log::println("Reading issues...")
    let (issues, err) = cli.search_issues(pcfg.repository, pcfg.search_label)
    if err != nil {
        log::fatalf("GitHub issues label %q search failed: %v", pcfg.search_label, err)
    }
    for issue in issues {
        let block = find_predicate_block(issue.body)
        if block != "" {
            let (pred, err_1) = parse_predicate(block)
            if err_1 != nil {
                log::printf("invalid predicate in issue #%d: %v\n<<%s>>", issue.number, err_1, block)
                continue
            }
            issue.predicate = block
            issue.matches = pred
        }
    }
    return (issues, nil)
}

// parsePredicate parses a predicate expression, returning a function that evaluates
// the predicate on a stack.
// The expression must match this grammar:
//
//	expr = "string literal"
//	     | ( expr )
//	     | ! expr
//	     | expr && expr
//	     | expr || expr
//
// The value of a string literal is whether it is a substring of the stack, respecting word boundaries.
// That is, a literal L behaves like the regular expression \bL'\b, where L' is L with
// regexp metacharacters quoted.
function parse_predicate(s: string) -> ((string) -> boolean, Error) {
    let (expr, err) = parser::parse_expr(s)
    if err != nil {
        return (nil, fmt::errorf("parse error: %w", err))
    }
    let mutable literal_regexps = ({&ast::BasicLit: &regexp::Regexp})::new()
    let mutable validate: (ast::Expr) -> Error = nil
    validate = function(e: ast::Expr) -> Error {
        when e is {
            &ast::UnaryExpr as e_1 => {
                if e_1.op != token::NOT {
                    return fmt::errorf("invalid op: %s", e_1.op)
                }
                return validate(e_1.x)
            }
            &ast::BinaryExpr as e_1 => {
                if (e_1.op != token::LAND) and (e_1.op != token::LOR) {
                    return fmt::errorf("invalid op: %s", e_1.op)
                }
                {
                    let err_1 = validate(e_1.x)
                    if err_1 != nil {
                        return err_1
                    }
                }
                return validate(e_1.y)
            }
            &ast::ParenExpr as e_1 => {
                return validate(e_1.x)
            }
            &ast::BasicLit as e_1 => {
                if e_1.kind != token::STRING {
                    return fmt::errorf("invalid literal (%s)", e_1.kind)
                }
                let (lit, err_2) = strconv::unquote(e_1.value)
                if err_2 != nil {
                    return err_2
                }
                literal_regexps[e_1] = regexp::must_compile(regexp::quote_meta(lit) + "\\b")
            }
            _ => {
                let e_1 = e
                return fmt::errorf("syntax error (%T)", e_1)
            }
        }
        return nil
    }
    {
        let err_3 = validate(expr)
        if err_3 != nil {
            return (nil, err_3)
        }
    }
    return (function(stack: string) -> boolean {
        let mutable eval: (ast::Expr) -> boolean = nil
        eval = function(e_2: ast::Expr) -> boolean {
            when e_2 is {
                &ast::UnaryExpr as e_3 => {
                    return not eval(e_3.x)
                }
                &ast::BinaryExpr as e_3 => {
                    if e_3.op == token::LAND {
                        return eval(e_3.x) and eval(e_3.y)
                    } else {
                        return eval(e_3.x) or eval(e_3.y)
                    }
                }
                &ast::ParenExpr as e_3 => {
                    return eval(e_3.x)
                }
                &ast::BasicLit as e_3 => {
                    return literal_regexps[e_3].match_string(stack)
                }
            }
            panic("unreachable")
        }
        return eval(expr)
    }, nil)
}

// claimStacks maps each stack ID to its issue (if any).
//
// It returns a map of stack text to the issue that claimed it.
//
// An issue can claim a stack two ways:
//
//  1. if the issue body contains the ID of the stack. Matching
//     is a little loose but base64 will rarely produce words
//     that appear in the body by chance.
//
//  2. if the issue body contains a ```#!stacks``` predicate that
//     matches the stack together with at least one of its configurations.
//
// We log an error if two different issues attempt to claim
// the same stack.
function claim_stacks(issues: [&Issue], stacks: {string: {Info: int64}}) -> {string: &Issue} {
    log::println("Processing claims...")
    let mutable claimed_by = ({string: &Issue})::new()
    let mutable claim_type = ({string: boolean})::new()
    for (stack, counts) in stacks {
        let id = stack_id(stack)
        for issue in issues {
            let mutable by_predicate = false
            if strings::contains(issue.body, id) {
            } else if (issue.matches != nil) and matches_any_config(issue.matches, stack, counts) {
                by_predicate = true
                if false {
                    log::printf("predicate %s matches stack %s", issue.predicate, id)
                }
            } else {
                continue
            }
            {
                let prev = claimed_by[id]
                if (prev != nil) and (prev != issue) {
                    fmt::printf("stack %s is claimed by issues #%d (%s) and #%d (%s):%s\n\n", id, prev.number, cond(claim_type[id], "predicate", "hash"), issue.number, cond(by_predicate, "predicate", "hash"), strings::replace_all("\n" + stack, "\n", "\n- "))
                    continue
                }
            }
            if false {
                log::printf("stack %s claimed by issue #%d", id, issue.number)
            }
            claimed_by[id] = issue
            claim_type[id] = by_predicate
            if by_predicate {
                issue.new_stacks = issue.new_stacks.appending(stack)
            }
        }
    }
    return claimed_by
}

// matchesAnyConfig reports whether match accepts the stack in at least one of
// the configurations in counts.
function matches_any_config(match: (string) -> boolean, stack: string, counts: {Info: int64}) -> boolean {
    for (info, _) in counts {
        let text = fmt::sprintf("%s\nGOTOOLCHAIN=%s GOOS=%s GOARCH=%s %s@%s", stack, info.go_version, info.goos, info.goarch, info.program, info.program_version)
        if match(text) {
            return true
        }
    }
    return false
}

// updateIssues updates existing issues that claimed new stacks by predicate.
function update_issues(cli: &GithubClient, repo: string, issues: [&Issue], stacks: {string: {Info: int64}}, stack_to_url: {string: string}) {
    log::println("Updating issues...")
    for issue in issues {
        if issue.new_stacks.length() == 0 {
            continue
        }
        let comment = &bytes::Buffer {}
        if issue.predicate != "" {
            fmt::fprintf(comment, "\n\nFound new stacks for predicate:\n")
            fmt::fprintf(comment, "```\n#!stacks\n%s\n```\n\n", strings::trim_space(issue.predicate))
        }
        let mutable new_stack_i_ds: [string] = nil
        for stack in issue.new_stacks {
            let id = stack_id(stack)
            new_stack_i_ds = new_stack_i_ds.appending(id)
            write_stack_comment(comment, stack, id, stack_to_url[stack], stacks[stack])
        }
        {
            let err = cli.add_issue_comment(repo, issue.number, comment.string())
            if err != nil {
                log::println(err)
                continue
            }
        }
        let mutable body = strings::trim_space(issue.body)
        let last_line_start = strings::last_index_byte(body, '\n') + 1
        let last_line = body[last_line_start..]
        if not strings::has_prefix(last_line, "Dups:") {
            body += "\nDups:"
        }
        body += " " + strings::join(new_stack_i_ds, " ")
        let mutable update = UpdateIssue { number: issue.number, body: body }
        if should_reopen(issue, stacks) {
            update.state = "open"
            update.state_reason = "reopened"
        }
        {
            let err_1 = cli.update_issue(repo, update)
            if err_1 != nil {
                log::printf("added comment to issue #%d but failed to update: %v", issue.number, err_1)
                continue
            }
        }
        log::printf("added stacks %s to issue #%d (%s)", new_stack_i_ds, issue.number, issue.title)
    }
}

// An issue should be re-opened if it was closed as fixed, and at least one of the
// new stacks happened since the version containing the fix.
function should_reopen(issue: &Issue, stacks: {string: {Info: int64}}) -> boolean {
    if not issue.is_fixed() {
        return false
    }
    if *verbose {
        log::printf("shouldReopen %q", issue.title)
    }
    let (issue_program, issue_version, ok) = parse_milestone(issue.milestone)
    if not ok {
        if *verbose {
            log::printf("unparsable milestone %#v", issue.milestone)
        }
        return false
    }
    let match_program = function(info_prog: string) -> boolean {
        when issue_program is {
            "gopls" | "dlv" => {
                return path::base(info_prog) == issue_program
            }
            "go" => {
                return info_prog == "cmd/compile"
            }
            _ => {
                return false
            }
        }
    }
    for stack in issue.new_stacks {
        for (info, _) in stacks[stack] {
            if *verbose {
                log::printf("\tmatchProgram %v (%q %q) semver.Compare %v", match_program(info.program), issue_program, info.program, semver::compare(sem_ver(info.program_version), issue_version))
            }
            if match_program(info.program) and (semver::compare(sem_ver(info.program_version), issue_version) >= 0) {
                log::printf("reopening issue #%d: purportedly fixed in %s@%s, but found a new stack from version %s", issue.number, issue_program, issue_version, info.program_version)
                return true
            }
        }
    }
    return false
}

// An issue is fixed if it was closed because it was completed.
function (i: &Issue).is_fixed() -> boolean {
    return (i.state == "closed") and (i.state_reason == "completed")
}

// parseMilestone parses a the title of a GitHub milestone.
// If  it is in the format PROGRAM/VERSION (for example, "gopls/v0.17.0"),
// then it returns PROGRAM and VERSION.
// If it is in the format Go1.X, then it returns "go" as the program and
// "v1.X" or "v1.X.0" as the version.
// Otherwise, the last return value is false.
function parse_milestone(m: &Milestone) -> (string, string, boolean) {
    let mutable program: string = ""
    _ = program
    let mutable version: string = ""
    _ = version
    let mutable ok: boolean = false
    _ = ok
    if m == nil {
        return ("", "", false)
    }
    if strings::has_prefix(m.title, "Go") {
        let v = sem_ver(m.title)
        if not semver::is_valid(v) {
            return ("", "", false)
        }
        return ("go", v, true)
    }
    (program, version, ok) = cut_last(m.title, "/")
    if not ok or (program == "") or (version == "") or (version[0] != 'v') {
        return ("", "", false)
    }
    return (program, version, true)
}

// semVer returns a semantic version for its argument, which may already be
// a semantic version, or may be a Go version.
//
//	 v1.2.3 => v1.2.3
//		go1.24 => v1.24
//		Go1.23.5 => v1.23.5
//	 goHome => vHome
//
// It returns "", false if the go version is in the wrong format.
function sem_ver(v: string) -> string {
    if strings::has_prefix(v, "go") or strings::has_prefix(v, "Go") {
        return "v" + v[2..]
    }
    return v
}

// stackID returns a 32-bit identifier for a stack
// suitable for use in GitHub issue titles.
function stack_id(stack: string) -> string {
    let h = fnv::new32()
    io::write_string(h, stack)
    return base64::url_encoding.encode_to_string(h.sum(nil))[..<6]
}

// newIssue creates a browser tab with a populated GitHub "New issue"
// form for the specified stack. (The triage person is expected to
// manually de-dup the issue before deciding whether to submit the form.)
//
// It returns the title.
function new_issue(pcfg: ProgramConfig, stack: string, id: string, json_url: string, counts: {Info: int64}) -> string {
    let mutable symbol: string = ""
    label 'outer:
    for line in strings::split(stack, "\n") {
        for s in pcfg.ignore_symbol_contains {
            if strings::contains(line, s) {
                continue 'outer
            }
        }
        {
            let (_, mutable rest, ok) = strings::cut(line, pcfg.match_symbol_prefix)
            if ok {
                {
                    let i = strings::index_byte(rest, '.')
                    if i >= 0 {
                        rest = rest[i + 1..]
                        rest = strings::trim_prefix(rest, "(*")
                        if (rest != "") and ('A' <= rest[0]) and (rest[0] <= 'Z') {
                            (rest, _, _) = strings::cut(rest, ":")
                            symbol = " " + rest
                            break
                        }
                    }
                }
            }
        }
    }
    let title = fmt::sprintf("%s: bug in %s", pcfg.new_issue_prefix, symbol)
    let body = &bytes::Buffer {}
    body.write_string("```" + "\n#!stacks\n\"<insert predicate here>\"\n" + "```\n")
    fmt::fprintf(body, "Issue created by [stacks](https://pkg.go.dev/golang.org/x/telemetry/cmd/stacks).\n\n")
    write_stack_comment(body, stack, id, json_url, counts)
    let labels = strings::join(pcfg.new_issue_labels, ",")
    if not browser::open("https://github.com/" + pcfg.repository + "/issues/new?labels=" + labels + "&title=" + url::query_escape(title) + "&body=" + url::query_escape(body.string())) {
        log::print("Please file a new issue at golang.org/issue/new using this template:\n\n")
        log::printf("Title: %s\n", title)
        log::printf("Labels: %s\n", labels)
        log::printf("Body: %s\n", body)
    }
    return title
}

// writeStackComment writes a stack in Markdown form, for a new GitHub
// issue or new comment on an existing one.
function write_stack_comment(body: &bytes::Buffer, stack: string, id: string, json_url: string, counts: {Info: int64}) {
    if counts.length() == 0 {
        panic("no counts")
    }
    let mutable info: Info = Info {}
    for (info_1, _) in counts {
        info = info_1
        break
    }
    fmt::fprintf(body, "This stack `%s` was [reported by telemetry](%s):\n\n", id, json_url)
    let (pclntab, err) = read_pc_line_table(info, DEFAULT_STACKS_DIR)
    if err != nil {
        log::fatal(err)
    }
    for frame in strings::split_seq(stack, "\n") {
        {
            let url_1 = frame_url(pclntab, info, frame)
            if url_1 != "" {
                fmt::fprintf(body, "- [`%s`](%s)\n", frame, url_1)
            } else {
                fmt::fprintf(body, "- `%s`\n", frame)
            }
        }
    }
    fmt::fprintf(body, "```\n")
    for (info_2, count) in counts {
        fmt::fprintf(body, "%s (%d)\n", info_2, count)
    }
    fmt::fprintf(body, "```\n\n")
    fmt::fprintf(body, "Use this command to reproduce the executable:\n")
    fmt::fprintf(body, "`(HOME=$(mktemp -d); GOOS=%s GOARCH=%s GOTOOLCHAIN=%s go install %s@%s && find $HOME/go/bin -type f)`\n", info.goos, info.goarch, info.go_version, info.program, info.program_version)
    fmt::fprintf(body, "To disassemble: `go tool objdump exe | less`\n\n")
}

// frameURL returns the CodeSearch URL for the stack frame, if known.
function frame_url(pclntab: {string: FileLine}, info: Info, frame: string) -> string {
    let (mutable symbol, mutable offset, mutable ok) = strings::cut(frame, ":")
    if not ok {
        return ""
    }
    label 'again:
    let (fileline, _tmp) = pclntab[symbol]
    ok = _tmp
    if not ok {
        if symbol != "runtime.goexit" {
            log::printf("no pclntab info for symbol: %s", symbol)
            {
                let (before, after, mutable ok_1) = cut_last(symbol, ".")
                if ok_1 and strings::contains(offset, "=") {
                    {
                        let (_, err) = strconv::atoi(after)
                        if err == nil {
                            symbol = before
                            log::printf("trying without numeric suffix: %s", symbol)
                            jump 'again
                        }
                    }
                }
            }
        }
        return ""
    }
    if offset == "" {
        log::fatalf("missing line offset: %s", frame)
    }
    if unicode::is_digit((offset[0] as character)) {
        offset = "+" + offset
    }
    {
        let (before_1, _, mutable ok_2) = strings::cut(offset, ",+")
        if ok_2 {
            offset = before_1
        }
    }
    let (offset_num, err_1) = strconv::atoi(offset[1..])
    if err_1 != nil {
        log::fatalf("invalid line offset: %s", frame)
    }
    let mutable linenum = fileline.line
    when offset[0] is {
        '-' => {
            linenum -= offset_num
        }
        '+' => {
            linenum += offset_num
        }
        '=' => {
            linenum = offset_num
        }
    }
    let (first_segment, _, _) = strings::cut(fileline.file, "/")
    if not strings::contains(first_segment, ".") {
        return fmt::sprintf("https://cs.opensource.google/go/go/+/%s:src/%s;l=%d", info.go_version, fileline.file, linenum)
    }
    {
        let (mutable rest, mutable ok_3) = strings::cut_prefix(fileline.file, "golang.org/x/tools")
        if ok_3 {
            when rest[0] is {
                '/' => {
                    rest = rest[1..]
                }
                '@' => {
                    rest = rest[strings::index(rest, "/") + 1..]
                }
            }
            return fmt::sprintf("https://cs.opensource.google/go/x/tools/+/%s:%s;l=%d", "gopls/" + info.program_version, rest, linenum)
        }
    }
    {
        let (mutable rest_1, mutable ok_4) = strings::cut_prefix(fileline.file, "golang.org/x/")
        if ok_4 {
            {
                let (mod_ver, filename, mutable ok_5) = strings::cut(rest_1, "/")
                if ok_5 {
                    {
                        let (mod, version, mutable ok_6) = strings::cut(mod_ver, "@")
                        if ok_6 {
                            return fmt::sprintf("https://cs.opensource.google/go/x/%s/+/%s:%s;l=%d", mod, version, filename, linenum)
                        }
                    }
                }
            }
        }
    }
    const DELVE_REPO = "github.com/go-delve/delve/"
    if strings::has_prefix(fileline.file, DELVE_REPO) {
        let filename_1 = fileline.file[DELVE_REPO.length()..]
        return fmt::sprintf("https://%sblob/%s/%s#L%d", DELVE_REPO, info.program_version, filename_1, linenum)
    }
    log::printf("no CodeSearch URL for %q (%s:%d)", symbol, fileline.file, linenum)
    return ""
}

// A githubClient interacts with GitHub.
// During testing, updates to GitHub are saved in changes instead of being applied.
// Reads from GitHub occur normally.
struct GithubClient {
    auth_token: string,
    divert_changes: boolean,
    changes: [any],
}

function (mutable cli: &GithubClient).take_changes() -> [any] {
    let r = cli.changes
    cli.changes = nil
    return r
}

// addIssueComment is a change for creating a comment on an issue.
struct AddIssueComment {
    number: integer,
    comment: string,
}

// updateIssue is a change for modifying an existing issue.
// It includes the issue number and the fields that can be updated on a GitHub issue.
// A JSON-marshaled updateIssue can be used as the body of the update request sent to GitHub.
// See https://docs.github.com/en/rest/issues/issues?apiVersion=2022-11-28#update-an-issue.
struct UpdateIssue {
    number: integer,
    export body: string `json:"body,omitempty" xml:"Body,xdefault"`,
    export state: string `json:"state,omitempty" xml:"State,xdefault"`,
    export state_reason: string `json:"state_reason,omitempty" xml:"StateReason,xdefault"`,
}

// searchIssues queries the GitHub issue tracker.
function (cli: &GithubClient).search_issues(repo: string, mutable label_: string) -> ([&Issue], Error) {
    label_ = url::query_escape(label_)
    let get_page = function(page: integer) -> ([&Issue], Error) {
        let url_1 = fmt::sprintf("https://api.github.com/repos/%s/issues?state=all&labels=%s&per_page=100&page=%d", repo, label_, page)
        let (req, mutable err) = http::new_request("GET", url_1, nil)
        if err != nil {
            return (nil, err)
        }
        req.header.add("Authorization", "Bearer " + cli.auth_token)
        let (resp, _tmp) = http::default_client.do(req)
        err = _tmp
        if err != nil {
            return (nil, err)
        }
        defer resp.body.close()
        if resp.status_code != http::STATUS_OK {
            let (body, _) = io::read_all(resp.body)
            return (nil, fmt::errorf("search query %s failed: %s (body: %s)", url_1, resp.status, body))
        }
        let r: [&Issue] = nil
        {
            let mutable err_1 = json::new_decoder(resp.body).decode(&r)
            if err_1 != nil {
                return (nil, err_1)
            }
        }
        return (r, nil)
    }
    let mutable results: [&Issue] = nil
    {
        let mutable page_1 = 1
        loop {
            let (r_1, mutable err_2) = get_page(page_1)
            if err_2 != nil {
                return (nil, err_2)
            }
            if r_1.length() == 0 {
                break
            }
            results = results.extend(r_1)
            page_1 += 1
        }
    }
    return (results, nil)
}

// updateIssue updates the numbered issue.
function (mutable cli: &GithubClient).update_issue(repo: string, update: UpdateIssue) -> Error {
    if cli.divert_changes {
        cli.changes = cli.changes.appending(update)
        return nil
    }
    let (data, err) = json::marshal(update)
    if err != nil {
        return err
    }
    let url_1 = fmt::sprintf("https://api.github.com/repos/%s/issues/%d", repo, update.number)
    {
        let err_1 = cli.request_change("PATCH", url_1, data, http::STATUS_OK)
        if err_1 != nil {
            return fmt::errorf("updating issue: %v", err_1)
        }
    }
    return nil
}

// addIssueComment adds a markdown comment to the numbered issue.
function (mutable cli: &GithubClient).add_issue_comment(repo: string, number: integer, comment: string) -> Error {
    if cli.divert_changes {
        cli.changes = cli.changes.appending(AddIssueComment { number: number, comment: comment })
        return nil
    }
    let mutable payload: struct { export body: string `json:"body" xml:"Body,xdefault"` } = struct { export body: string `json:"body" xml:"Body,xdefault"` } {}
    payload.body = comment
    let (data, err) = json::marshal(payload)
    if err != nil {
        return err
    }
    let url_1 = fmt::sprintf("https://api.github.com/repos/%s/issues/%d/comments", repo, number)
    {
        let err_1 = cli.request_change("POST", url_1, data, http::STATUS_CREATED)
        if err_1 != nil {
            return fmt::errorf("creating issue comment: %v", err_1)
        }
    }
    return nil
}

// requestChange sends a request to url using method, which may change the state at the server.
// The data is sent as the request body, and wantStatus is the expected response status code.
function (cli: &GithubClient).request_change(method: string, url_1: string, data: [byte], want_status: integer) -> Error {
    if *dry_run {
        log::printf("DRY RUN: %s %s", method, url_1)
        return nil
    }
    let (req, mutable err) = http::new_request(method, url_1, bytes::new_reader(data))
    if err != nil {
        return err
    }
    req.header.add("Authorization", "Bearer " + cli.auth_token)
    let (resp, _tmp) = http::default_client.do(req)
    err = _tmp
    if err != nil {
        return err
    }
    defer resp.body.close()
    if resp.status_code != want_status {
        let (body, _) = io::read_all(resp.body)
        return fmt::errorf("request failed: %s (body: %s)", resp.status, body)
    }
    return nil
}

export struct Issue {
    export number: integer `json:"Number" xml:"Number,xdefault"`,
    export htmlurl: string `json:"html_url" xml:"HTMLURL,xdefault"`,
    export title: string `json:"Title" xml:"Title,xdefault"`,
    export state: string `json:"State" xml:"State,xdefault"`,
    export state_reason: string `json:"state_reason" xml:"StateReason,xdefault"`,
    export user: &User `json:"User" xml:"User,xdefault"`,
    export created_at: time::Time `json:"created_at" xml:"CreatedAt,xdefault"`,
    export body: string `json:"Body" xml:"Body,xdefault"`,
    export labels: [Label] `json:"labels" xml:"Labels,xdefault"`,
    export milestone: &Milestone `json:"Milestone" xml:"Milestone,xdefault"`,
    predicate: string,
    matches: (string) -> boolean,
    new_stacks: [string],
}

export struct Label {
    export name: string `json:"Name" xml:"Name,xdefault"`,
}

export function (issue: &Issue).string() -> string {
    return fmt::sprintf("#%d", issue.number)
}

export struct User {
    export login: string `json:"Login" xml:"Login,xdefault"`,
    export htmlurl: string `json:"html_url" xml:"HTMLURL,xdefault"`,
}

export struct Milestone {
    export title: string `json:"Title" xml:"Title,xdefault"`,
}

export struct FileLine {
    file: string,
    line: integer,
}

const DEFAULT_STACKS_DIR = "/tmp/stacks-cache"

// readPCLineTable builds the gopls executable specified by info,
// reads its PC-to-line-number table, and returns the file/line of
// each TEXT symbol.
//
// stacksDir is a semi-durable temp directory (i.e. lasts for at least a few
// hours) to hold recent sources and executables.
function read_pc_line_table(info: Info, stacks_dir: string) -> ({string: FileLine}, Error) {
    if info.go_version == "" {
        panic("readPCLineTable: missing GoVersion")
    }
    {
        let err = os::mkdir_all(stacks_dir, 0777)
        if err != nil {
            return (nil, fmt::errorf("can't create stacks dir: %v", err))
        }
    }
    let mutable build_dir: string = ""
    when info.program is {
        "golang.org/x/tools/gopls" => {
            let rev_dir = filepath::join(stacks_dir, info.program_version)
            if not file_exists(filepath::join(rev_dir, "go.mod")) {
                _ = os::remove_all(rev_dir)
                log::printf("cloning tools@gopls/%s", info.program_version)
                {
                    let err_1 = shallow_clone(rev_dir, "https://go.googlesource.com/tools", "gopls/" + info.program_version)
                    if err_1 != nil {
                        _ = os::remove_all(rev_dir)
                        return (nil, fmt::errorf("clone: %v", err_1))
                    }
                }
            }
            build_dir = filepath::join(rev_dir, "gopls")
        }
        "cmd/compile" => {
            build_dir = stacks_dir
        }
        "github.com/go-delve/delve/cmd/dlv" => {
            let rev_dir_1 = filepath::join(stacks_dir, "delve@" + info.program_version)
            if not file_exists(filepath::join(rev_dir_1, "go.mod")) {
                _ = os::remove_all(rev_dir_1)
                log::printf("cloning github.com/go-delve/delve@%s", info.program_version)
                {
                    let err_2 = shallow_clone(rev_dir_1, "https://github.com/go-delve/delve", info.program_version)
                    if err_2 != nil {
                        _ = os::remove_all(rev_dir_1)
                        return (nil, fmt::errorf("clone: %v", err_2))
                    }
                }
            }
            build_dir = rev_dir_1
        }
        _ => {
            return (nil, fmt::errorf("don't know how to build unknown program %s", info.program))
        }
    }
    if not strings::has_prefix(build_dir, stacks_dir) {
        log::fatalf("buildDir %q is not within stack temp dir %q", build_dir, stacks_dir)
    }
    let exe = filepath::join(build_dir, fmt::sprintf("exe-%s-%s.%s-%s", strings::replace_all(info.program, "/", "_"), info.go_version, info.goos, info.goarch))
    if not file_exists(exe) {
        log::printf("building %s@%s with %s for %s/%s", info.program, info.program_version, info.go_version, info.goos, info.goarch)
        let mutable cmd = exec::command("go", "build", "-trimpath", "-o", exe, info.program)
        cmd.stderr = os::stderr
        cmd.dir = build_dir
        cmd.env = os::environ().appending_all(["GOTOOLCHAIN=" + info.go_version, "GOEXPERIMENT=", "GOOS=" + info.goos, "GOARCH=" + info.goarch])
        {
            let err_3 = cmd.run()
            if err_3 != nil {
                return (nil, fmt::errorf("building: %v (rm -fr %s?)", err_3, stacks_dir))
            }
        }
    }
    let mutable cmd_1 = exec::command("go", "tool", "objdump", exe)
    cmd_1.stdout = &strings::Builder {}
    cmd_1.stderr = os::stderr
    cmd_1.env = os::environ().appending_all(["GOTOOLCHAIN=" + info.go_version, "GOEXPERIMENT=", "GOOS=" + info.goos, "GOARCH=" + info.goarch])
    {
        let err_4 = cmd_1.run()
        if err_4 != nil {
            return (nil, fmt::errorf("reading pclntab %v", err_4))
        }
    }
    let mutable pclntab = ({string: FileLine})::new()
    let lines = strings::split(fmt::sprint(cmd_1.stdout), "\n")
    for (i, line) in lines {
        if not strings::has_prefix(line, "TEXT ") {
            continue
        }
        let fields = strings::fields(line)
        if fields.length() != 3 {
            continue
        }
        let symbol = strings::trim_suffix(fields[1], "(SB)")
        let filename = fields[2]
        let (_, line_1, ok) = strings::cut(strings::fields(lines[i + 1])[0], ":")
        if not ok {
            return (nil, fmt::errorf("can't parse 'basename.go:line' from first instruction of %s:\n%s", symbol, line_1))
        }
        let (linenum, err_5) = strconv::atoi(line_1)
        if err_5 != nil {
            return (nil, fmt::errorf("can't parse line number of %s: %s", symbol, line_1))
        }
        pclntab[symbol] = FileLine { file: filename, line: linenum }
    }
    return (pclntab, nil)
}

// shallowClone performs a shallow clone of repo into dir at the given
// 'commitish' ref (any commit reference understood by git).
//
// The directory dir must not already exist.
function shallow_clone(dir: string, repo: string, commitish: string) -> Error {
    {
        let err = os::mkdir(dir, 0750)
        if err != nil {
            return fmt::errorf("creating dir for %s: %v", repo, err)
        }
    }
    let (ctx, cancel) = context::with_timeout(context::background(), 1 * time::MINUTE)
    defer cancel()
    let sh_init = fmt::sprintf("git init && git fetch --depth=1 %q %q && git checkout FETCH_HEAD", repo, commitish)
    let mutable init_cmd = exec::command_context(ctx, "/bin/sh", "-c", sh_init)
    init_cmd.dir = dir
    {
        let (output, err_1) = init_cmd.combined_output()
        if err_1 != nil {
            return fmt::errorf("checking out %s: %v\n%s", repo, err_1, output)
        }
    }
    return nil
}

function file_exists(filename: string) -> boolean {
    let (_, err) = os::stat(filename)
    return err == nil
}

// findPredicateBlock returns the content (sans "#!stacks") of the
// code block at the start of the issue body.
// Logic plundered from x/build/cmd/watchflakes/github.go.
function find_predicate_block(mutable body: string) -> string {
    body = strings::replace_all(body, "\r\n", "\n")
    let mutable lines = strings::split_after(body, "\n")
    while (lines.length() > 0) and (strings::trim_space(lines[0]) == "") {
        lines = lines[1..]
    }
    let mutable text = ""
    if (lines.length() > 0) and strings::has_prefix(lines[0], "```") {
        let mutable marker = lines[0]
        let mutable n = 0
        while (n < marker.length()) and (marker[n] == '`') {
            n += 1
        }
        marker = marker[..<n]
        let mutable i = 1
        {
            let mutable i_1 = 1
            while i_1 < lines.length() {
                if strings::has_prefix(lines[i_1], marker) and (strings::trim_space(strings::trim_left(lines[i_1], "`")) == "") {
                    text = strings::join(lines[1..<i_1], "")
                    break
                }
                i_1 += 1
            }
        }
        if i < lines.length() {
        }
    } else if strings::has_prefix(lines[0], "\t") or strings::has_prefix(lines[0], "    ") {
        let mutable i_2 = 1
        while (i_2 < lines.length()) and (strings::has_prefix(lines[i_2], "\t") or strings::has_prefix(lines[i_2], "    ")) {
            i_2 += 1
        }
        text = strings::join(lines[..<i_2], "")
    }
    let (mutable hdr, rest, _) = strings::cut(text, "\n")
    hdr = strings::trim_space(hdr)
    if hdr != "#!stacks" {
        return ""
    }
    return rest
}

// isTerminal reports whether file is a terminal,
// avoiding a dependency on golang.org/x/term.
function is_terminal(file: &os::File) -> boolean {
    when runtime::GOOS is {
        "darwin" => {
            const TIOCGETA = 0x40487413
            let (_, err) = unix::ioctl_get_termios((file.fd() as integer), TIOCGETA)
            return err == nil
        }
        "linux" => {
            const TCGETS = 0x5401
            let (_, err_1) = unix::ioctl_get_termios((file.fd() as integer), TCGETS)
            return err_1 == nil
        }
    }
    panic("unreachable")
}

// keySlice returns the keys of the map M, like slices.Collect(maps.Keys(m)).
// (Copied from x/tools/gopls/internal/moremaps.)
function key_slice<M: {K: V}, K: Comparable, V>(m: M) -> [K] {
    let mutable r = ([K])::with_capacity(m.length())
    for (k, _) in m {
        r = r.appending(k)
    }
    return r
}

// cutLast is the "last" analogue of [strings.Cut].
// (Copied from x/tools/gopls/internal.morestrings.)
function cut_last(s: string, sep: string) -> (string, string, boolean) {
    {
        let i = strings::last_index(s, sep)
        if i >= 0 {
            return (s[..<i], s[i + sep.length()..], true)
        }
    }
    return (s, "", false)
}

function cond<T>(cond_1: boolean, t: T, f: T) -> T {
    if cond_1 {
        return t
    } else {
        return f
    }
}
