module extension

import bytes
import regexp
import "github.com/yuin/goldmark"
import "github.com/yuin/goldmark/ast"
import "github.com/yuin/goldmark/parser"
import "github.com/yuin/goldmark/text"
import "github.com/yuin/goldmark/util"

let www_url_regxp = regexp::must_compile("^www\\.[-a-zA-Z0-9@:%._\\+~#=]{1,256}\\.[a-z]+(?:[/#?][-a-zA-Z0-9@:%_\\+.~#!?&/=\\(\\);,'\">\\^{}\\[\\]" + "`" + "]*)?")

let url_regexp = regexp::must_compile("^(?:http|https|ftp)://[-a-zA-Z0-9@:%._\\+~#=]{1,256}\\.[a-z]+(?::\\d+)?(?:[/#?][-a-zA-Z0-9@:%_+.~#$!?&/=\\(\\);,'\">\\^{}\\[\\]" + "`" + "]*)?")

// An LinkifyConfig struct is a data structure that holds configuration of the
// Linkify extension.
export struct LinkifyConfig {
    export allowed_protocols: [[byte]] `json:"AllowedProtocols" xml:"AllowedProtocols,xdefault"`,
    export url_regexp: &regexp::Regexp `json:"URLRegexp" xml:"URLRegexp,xdefault"`,
    export www_regexp: &regexp::Regexp `json:"WWWRegexp" xml:"WWWRegexp,xdefault"`,
    export email_regexp: &regexp::Regexp `json:"EmailRegexp" xml:"EmailRegexp,xdefault"`,
}

const OPT_LINKIFY_ALLOWED_PROTOCOLS: parser::OptionName = "LinkifyAllowedProtocols"
const OPT_LINKIFY_URL_REGEXP: parser::OptionName = "LinkifyURLRegexp"
const OPT_LINKIFY_WWW_REGEXP: parser::OptionName = "LinkifyWWWRegexp"
const OPT_LINKIFY_EMAIL_REGEXP: parser::OptionName = "LinkifyEmailRegexp"

// SetOption implements SetOptioner.
export function (mutable c: &LinkifyConfig).set_option(name: parser::OptionName, value: any) {
    when name is {
        OPT_LINKIFY_ALLOWED_PROTOCOLS => {
            c.allowed_protocols = assert_as<[[byte]]>(value)
        }
        OPT_LINKIFY_URL_REGEXP => {
            c.url_regexp = assert_as<&regexp::Regexp>(value)
        }
        OPT_LINKIFY_WWW_REGEXP => {
            c.www_regexp = assert_as<&regexp::Regexp>(value)
        }
        OPT_LINKIFY_EMAIL_REGEXP => {
            c.email_regexp = assert_as<&regexp::Regexp>(value)
        }
    }
}

// A LinkifyOption interface sets options for the LinkifyOption.
export interface LinkifyOption extends parser::Option {
    function set_linkify_option(&LinkifyConfig)
}

struct WithLinkifyAllowedProtocols {
    value: [[byte]],
}

export function (o: &WithLinkifyAllowedProtocols).set_parser_option(mutable c: &parser::Config) {
    c.options[OPT_LINKIFY_ALLOWED_PROTOCOLS] = o.value
}

export function (o: &WithLinkifyAllowedProtocols).set_linkify_option(mutable p: &LinkifyConfig) {
    p.allowed_protocols = o.value
}

// WithLinkifyAllowedProtocols is a functional option that specify allowed
// protocols in autolinks. Each protocol must end with ':' like
// 'http:' .
export function with_linkify_allowed_protocols(value: [[byte]]) -> LinkifyOption {
    return &WithLinkifyAllowedProtocols { value: value }
}

struct WithLinkifyURLRegexp {
    value: &regexp::Regexp,
}

export function (o: &WithLinkifyURLRegexp).set_parser_option(mutable c: &parser::Config) {
    c.options[OPT_LINKIFY_URL_REGEXP] = o.value
}

export function (o: &WithLinkifyURLRegexp).set_linkify_option(mutable p: &LinkifyConfig) {
    p.url_regexp = o.value
}

// WithLinkifyURLRegexp is a functional option that specify
// a pattern of the URL including a protocol.
export function with_linkify_url_regexp(value: &regexp::Regexp) -> LinkifyOption {
    return &WithLinkifyURLRegexp { value: value }
}

// WithLinkifyWWWRegexp is a functional option that specify
// a pattern of the URL without a protocol.
// This pattern must start with 'www.' .
struct WithLinkifyWWWRegexp {
    value: &regexp::Regexp,
}

export function (o: &WithLinkifyWWWRegexp).set_parser_option(mutable c: &parser::Config) {
    c.options[OPT_LINKIFY_WWW_REGEXP] = o.value
}

export function (o: &WithLinkifyWWWRegexp).set_linkify_option(mutable p: &LinkifyConfig) {
    p.www_regexp = o.value
}

export function with_linkify_www_regexp(value: &regexp::Regexp) -> LinkifyOption {
    return &WithLinkifyWWWRegexp { value: value }
}

// WithLinkifyWWWRegexp is a functional otpion that specify
// a pattern of the email address.
struct WithLinkifyEmailRegexp {
    value: &regexp::Regexp,
}

export function (o: &WithLinkifyEmailRegexp).set_parser_option(mutable c: &parser::Config) {
    c.options[OPT_LINKIFY_EMAIL_REGEXP] = o.value
}

export function (o: &WithLinkifyEmailRegexp).set_linkify_option(mutable p: &LinkifyConfig) {
    p.email_regexp = o.value
}

export function with_linkify_email_regexp(value: &regexp::Regexp) -> LinkifyOption {
    return &WithLinkifyEmailRegexp { value: value }
}

struct LinkifyParser {
    export LinkifyConfig,
}

// NewLinkifyParser return a new InlineParser can parse
// text that seems like a URL.
export function new_linkify_parser(opts: [LinkifyOption]...) -> parser::InlineParser {
    let p = &LinkifyParser { LinkifyConfig: LinkifyConfig { allowed_protocols: nil, url_regexp: url_regexp, www_regexp: www_url_regxp } }
    for o in opts {
        o.set_linkify_option(&p.LinkifyConfig)
    }
    return p
}

export function (s: &LinkifyParser).trigger() -> [byte] {
    return ([byte]) { ' ', '*', '_', '~', '(' }
}

let proto_http = ("http:" as [byte])
let proto_https = ("https:" as [byte])
let proto_ftp = ("ftp:" as [byte])
let domain_www = ("www." as [byte])

export function (s: &LinkifyParser).parse(parent: ast::Node, block: text::Reader, pc: parser::Context) -> ast::Node {
    if pc.is_in_link_label() {
        return nil
    }
    let (mutable line, segment) = block.peek_line()
    let mutable consumes = 0
    let mutable start = segment.start
    let c = line[0]
    if (c == ' ') or (c == '*') or (c == '_') or (c == '~') or (c == '(') {
        consumes += 1
        start += 1
        line = line[1..]
    }
    let mutable m: [integer] = nil
    let mutable protocol: [byte] = nil
    let mutable typ: ast::AutoLinkType = ast::AUTO_LINK_URL
    if s.LinkifyConfig.allowed_protocols == nil {
        if bytes::has_prefix(line, proto_http) or bytes::has_prefix(line, proto_https) or bytes::has_prefix(line, proto_ftp) {
            m = s.LinkifyConfig.url_regexp.find_submatch_index(line)
        }
    } else {
        for prefix in s.LinkifyConfig.allowed_protocols {
            if bytes::has_prefix(line, prefix) {
                m = s.LinkifyConfig.url_regexp.find_submatch_index(line)
                break
            }
        }
    }
    if (m == nil) and bytes::has_prefix(line, domain_www) {
        m = s.LinkifyConfig.www_regexp.find_submatch_index(line)
        protocol = ("http" as [byte])
    }
    if (m != nil) and (m[0] != 0) {
        m = nil
    }
    if (m != nil) and (m[0] == 0) {
        let last_char = line[m[1] - 1]
        if last_char == '.' {
            m[1] -= 1
        } else if last_char == ')' {
            let mutable closing = 0
            {
                let mutable i = m[1] - 1
                while i >= m[0] {
                    if line[i] == ')' {
                        closing += 1
                    } else if line[i] == '(' {
                        closing -= 1
                    }
                    i -= 1
                }
            }
            if closing > 0 {
                m[1] -= closing
            }
        } else if last_char == ';' {
            let mutable i_1 = m[1] - 2
            while i_1 >= m[0] {
                if util::is_alpha_numeric(line[i_1]) {
                    i_1 -= 1
                    continue
                }
                break
                i_1 -= 1
            }
            if i_1 != (m[1] - 2) {
                if line[i_1] == '&' {
                    m[1] -= m[1] - i_1
                }
            }
        }
    }
    if m == nil {
        if (line.length() > 0) and util::is_punct(line[0]) {
            return nil
        }
        typ = ast::AUTO_LINK_EMAIL
        let mutable stop = -1
        if s.LinkifyConfig.email_regexp == nil {
            stop = util::find_email_index(line)
        } else {
            let mutable m_1 = s.LinkifyConfig.email_regexp.find_submatch_index(line)
            if (m_1 != nil) and (m_1[0] == 0) {
                stop = m_1[1]
            }
        }
        if stop < 0 {
            return nil
        }
        let at = bytes::index_byte(line, '@')
        m = ([integer]) { 0, stop, at, stop - 1 }
        if (m == nil) or (bytes::index_byte(line[m[2]..<m[3]], '.') < 0) {
            return nil
        }
        let last_char_1 = line[m[1] - 1]
        if last_char_1 == '.' {
            m[1] -= 1
        }
        if m[1] < line.length() {
            let next_char = line[m[1]]
            if (next_char == '-') or (next_char == '_') {
                return nil
            }
        }
    }
    if m == nil {
        return nil
    }
    if consumes != 0 {
        let s_1 = segment.with_stop(segment.start + 1)
        ast::merge_or_append_text_segment(parent, s_1)
    }
    let mutable i_2 = m[1] - 1
    while i_2 > 0 {
        let c_1 = line[i_2]
        when c_1 is {
            '?' | '!' | '.' | ',' | ':' | '*' | '_' | '~' => {
            }
            _ => {
                jump 'endfor
            }
        }
        i_2 -= 1
    }
    label 'endfor:
    i_2 += 1
    consumes += i_2
    block.advance(consumes)
    let n = ast::new_text_segment(text::new_segment(start, start + i_2))
    let mutable link = ast::new_auto_link(typ, n)
    link.protocol = protocol
    return link
}

export function (s: &LinkifyParser).close_block(parent: ast::Node, pc: parser::Context) {
}

struct Linkify {
    options: [LinkifyOption],
}

// Linkify is an extension that allow you to parse text that seems like a URL.
export let linkify = &Linkify {}

export function new_linkify(opts: [LinkifyOption]...) -> goldmark::Extender {
    return &Linkify { options: opts }
}

export function (e: &Linkify).extend(m: goldmark::Markdown) {
    m.parser().add_options(parser::with_inline_parsers(util::prioritized(new_linkify_parser(e.options...), 999)))
}
