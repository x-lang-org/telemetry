module extension

import unicode
import "github.com/yuin/goldmark"
import "github.com/yuin/goldmark/ast" as gast
import "github.com/yuin/goldmark/parser"
import "github.com/yuin/goldmark/text"
import "github.com/yuin/goldmark/util"

let unclose_counter_key = parser::new_context_key()

struct UnclosedCounter {
    export single: integer `json:"Single" xml:"Single,xdefault"`,
    export double: integer `json:"Double" xml:"Double,xdefault"`,
}

export function (mutable u: &UnclosedCounter).reset() {
    u.single = 0
    u.double = 0
}

function get_unclosed_counter(pc: parser::Context) -> &UnclosedCounter {
    let mutable v = pc.get(unclose_counter_key)
    if v == nil {
        v = &UnclosedCounter {}
        pc.set(unclose_counter_key, v)
    }
    return assert_as<&UnclosedCounter>(v)
}

// TypographicPunctuation is a key of the punctuations that can be replaced with
// typographic entities.
export type TypographicPunctuation = integer

// LeftSingleQuote is '
export const LEFT_SINGLE_QUOTE: TypographicPunctuation = 0 + 1
// RightSingleQuote is '
export const RIGHT_SINGLE_QUOTE: TypographicPunctuation = 1 + 1
// LeftDoubleQuote is "
export const LEFT_DOUBLE_QUOTE: TypographicPunctuation = 2 + 1
// RightDoubleQuote is "
export const RIGHT_DOUBLE_QUOTE: TypographicPunctuation = 3 + 1
// EnDash is --
export const EN_DASH: TypographicPunctuation = 4 + 1
// EmDash is ---
export const EM_DASH: TypographicPunctuation = 5 + 1
// Ellipsis is ...
export const ELLIPSIS: TypographicPunctuation = 6 + 1
// LeftAngleQuote is <<
export const LEFT_ANGLE_QUOTE: TypographicPunctuation = 7 + 1
// RightAngleQuote is >>
export const RIGHT_ANGLE_QUOTE: TypographicPunctuation = 8 + 1
// Apostrophe is '
export const APOSTROPHE: TypographicPunctuation = 9 + 1
const TYPOGRAPHIC_PUNCTUATION_MAX: TypographicPunctuation = 10 + 1

// An TypographerConfig struct is a data structure that holds configuration of the
// Typographer extension.
export struct TypographerConfig {
    export substitutions: [[byte]] `json:"Substitutions" xml:"Substitutions,xdefault"`,
}

function new_default_substitutions() -> [[byte]] {
    let mutable replacements = ([[byte]])::with_length(TYPOGRAPHIC_PUNCTUATION_MAX)
    replacements[LEFT_SINGLE_QUOTE] = ("&lsquo;" as [byte])
    replacements[RIGHT_SINGLE_QUOTE] = ("&rsquo;" as [byte])
    replacements[LEFT_DOUBLE_QUOTE] = ("&ldquo;" as [byte])
    replacements[RIGHT_DOUBLE_QUOTE] = ("&rdquo;" as [byte])
    replacements[EN_DASH] = ("&ndash;" as [byte])
    replacements[EM_DASH] = ("&mdash;" as [byte])
    replacements[ELLIPSIS] = ("&hellip;" as [byte])
    replacements[LEFT_ANGLE_QUOTE] = ("&laquo;" as [byte])
    replacements[RIGHT_ANGLE_QUOTE] = ("&raquo;" as [byte])
    replacements[APOSTROPHE] = ("&rsquo;" as [byte])
    return replacements
}

// SetOption implements SetOptioner.
export function (mutable b: &TypographerConfig).set_option(name: parser::OptionName, value: any) {
    when name is {
        OPT_TYPOGRAPHIC_SUBSTITUTIONS => {
            b.substitutions = assert_as<[[byte]]>(value)
        }
    }
}

// A TypographerOption interface sets options for the TypographerParser.
export interface TypographerOption extends parser::Option {
    function set_typographer_option(&TypographerConfig)
}

const OPT_TYPOGRAPHIC_SUBSTITUTIONS: parser::OptionName = "TypographicSubstitutions"

// TypographicSubstitutions is a list of the substitutions for the Typographer extension.
export type TypographicSubstitutions = {TypographicPunctuation: [byte]}

struct WithTypographicSubstitutions {
    value: [[byte]],
}

export function (o: &WithTypographicSubstitutions).set_parser_option(mutable c: &parser::Config) {
    c.options[OPT_TYPOGRAPHIC_SUBSTITUTIONS] = o.value
}

export function (o: &WithTypographicSubstitutions).set_typographer_option(mutable p: &TypographerConfig) {
    p.substitutions = o.value
}

// WithTypographicSubstitutions is a functional otpion that specify replacement text
// for punctuations.
export function with_typographic_substitutions(values: {TypographicPunctuation: [byte]}) -> TypographerOption {
    let mutable replacements = new_default_substitutions()
    for (k, v) in values {
        replacements[k] = v
    }
    return &WithTypographicSubstitutions { value: replacements }
}

struct TypographerDelimiterProcessor {
}

export function (p: &TypographerDelimiterProcessor).is_delimiter(b: byte) -> boolean {
    return (b == '\'') or (b == '"')
}

export function (p: &TypographerDelimiterProcessor).can_open_closer(opener: &parser::Delimiter, closer: &parser::Delimiter) -> boolean {
    return opener.char == closer.char
}

export function (p: &TypographerDelimiterProcessor).on_match(consumes: integer) -> gast::Node {
    return nil
}

let default_typographer_delimiter_processor = &TypographerDelimiterProcessor {}

struct TypographerParser {
    export TypographerConfig,
}

// NewTypographerParser return a new InlineParser that parses
// typographer expressions.
export function new_typographer_parser(opts: [TypographerOption]...) -> parser::InlineParser {
    let p = &TypographerParser { TypographerConfig: TypographerConfig { substitutions: new_default_substitutions() } }
    for o in opts {
        o.set_typographer_option(&p.TypographerConfig)
    }
    return p
}

export function (s: &TypographerParser).trigger() -> [byte] {
    return ([byte]) { '\'', '"', '-', '.', ',', '<', '>', '*', '[' }
}

export function (s: &TypographerParser).parse(parent: gast::Node, block: text::Reader, pc: parser::Context) -> gast::Node {
    let (line, _) = block.peek_line()
    let c = line[0]
    if line.length() > 2 {
        if c == '-' {
            if (s.substitutions[EM_DASH] != nil) and (line[1] == '-') and (line[2] == '-') {
                let node = gast::new_string(s.substitutions[EM_DASH])
                node.set_code(true)
                block.advance(3)
                return node
            }
        } else if c == '.' {
            if (s.substitutions[ELLIPSIS] != nil) and (line[1] == '.') and (line[2] == '.') {
                let node_1 = gast::new_string(s.substitutions[ELLIPSIS])
                node_1.set_code(true)
                block.advance(3)
                return node_1
            }
            return nil
        }
    }
    if line.length() > 1 {
        if c == '<' {
            if (s.substitutions[LEFT_ANGLE_QUOTE] != nil) and (line[1] == '<') {
                let node_2 = gast::new_string(s.substitutions[LEFT_ANGLE_QUOTE])
                node_2.set_code(true)
                block.advance(2)
                return node_2
            }
            return nil
        } else if c == '>' {
            if (s.substitutions[RIGHT_ANGLE_QUOTE] != nil) and (line[1] == '>') {
                let node_3 = gast::new_string(s.substitutions[RIGHT_ANGLE_QUOTE])
                node_3.set_code(true)
                block.advance(2)
                return node_3
            }
            return nil
        } else if (s.substitutions[EN_DASH] != nil) and (c == '-') and (line[1] == '-') {
            let node_4 = gast::new_string(s.substitutions[EN_DASH])
            node_4.set_code(true)
            block.advance(2)
            return node_4
        }
    }
    if (c == '\'') or (c == '"') {
        let before = block.precending_character()
        let d = parser::scan_delimiter(line, before, 1, default_typographer_delimiter_processor)
        if d == nil {
            return nil
        }
        let mutable counter = get_unclosed_counter(pc)
        if c == '\'' {
            if s.substitutions[APOSTROPHE] != nil {
                if d.can_open and not d.can_close and (line.length() > 3) and util::is_numeric(line[1]) and util::is_numeric(line[2]) and (line[3] == 's') {
                    let mutable after = (' ' as character)
                    if line.length() > 4 {
                        after = util::to_rune(line, 4)
                    }
                    if (line.length() == 3) or util::is_space_rune(after) or util::is_punct_rune(after) {
                        let node_5 = gast::new_string(s.substitutions[APOSTROPHE])
                        node_5.set_code(true)
                        block.advance(1)
                        return node_5
                    }
                }
                if (line.length() > 1) and (unicode::is_punct(before) or unicode::is_space(before)) and ((line[1] == 't') or (line[1] == 'e') or (line[1] == 'n') or (line[1] == 'l')) {
                    let node_6 = gast::new_string(s.substitutions[APOSTROPHE])
                    node_6.set_code(true)
                    block.advance(1)
                    return node_6
                }
                if (line.length() > 1) and (unicode::is_digit(before) or unicode::is_letter(before)) and (unicode::is_letter(util::to_rune(line, 1))) {
                    let node_7 = gast::new_string(s.substitutions[APOSTROPHE])
                    node_7.set_code(true)
                    block.advance(1)
                    return node_7
                }
            }
            if (s.substitutions[LEFT_SINGLE_QUOTE] != nil) and d.can_open and not d.can_close {
                let mutable nt = LEFT_SINGLE_QUOTE
                if (line.length() > 1) and ((line[1] == 's') or (line[1] == 'm') or (line[1] == 't') or (line[1] == 'd')) and ((line.length() < 3) or util::is_punct(line[2]) or util::is_space(line[2])) {
                    nt = RIGHT_SINGLE_QUOTE
                }
                if (line.length() > 2) and (((line[1] == 'v') and (line[2] == 'e')) or ((line[1] == 'l') and (line[2] == 'l')) or ((line[1] == 'r') and (line[2] == 'e'))) and ((line.length() < 4) or util::is_punct(line[3]) or util::is_space(line[3])) {
                    nt = RIGHT_SINGLE_QUOTE
                }
                if nt == LEFT_SINGLE_QUOTE {
                    counter.single += 1
                }
                let node_8 = gast::new_string(s.substitutions[nt])
                node_8.set_code(true)
                block.advance(1)
                return node_8
            }
            if s.substitutions[RIGHT_SINGLE_QUOTE] != nil {
                if ((line.length() > 1) and unicode::is_space(util::to_rune(line, 0))) or (unicode::is_punct(util::to_rune(line, 0)) and ((line.length() > 2) and not unicode::is_digit(util::to_rune(line, 1)))) {
                    let node_9 = gast::new_string(s.substitutions[RIGHT_SINGLE_QUOTE])
                    node_9.set_code(true)
                    block.advance(1)
                    return node_9
                }
            }
            if (s.substitutions[RIGHT_SINGLE_QUOTE] != nil) and (counter.single > 0) {
                let is_close = d.can_close and not d.can_open
                let maybe_close = d.can_close and d.can_open and (line.length() > 1) and unicode::is_punct(util::to_rune(line, 1)) and ((line.length() == 2) or (((line.length() > 2) and util::is_punct(line[2])) or util::is_space(line[2])))
                if is_close or maybe_close {
                    let node_10 = gast::new_string(s.substitutions[RIGHT_SINGLE_QUOTE])
                    node_10.set_code(true)
                    block.advance(1)
                    counter.single -= 1
                    return node_10
                }
            }
        }
        if c == '"' {
            if (s.substitutions[LEFT_DOUBLE_QUOTE] != nil) and d.can_open and not d.can_close {
                let node_11 = gast::new_string(s.substitutions[LEFT_DOUBLE_QUOTE])
                node_11.set_code(true)
                block.advance(1)
                counter.double += 1
                return node_11
            }
            if (s.substitutions[RIGHT_DOUBLE_QUOTE] != nil) and (counter.double > 0) {
                let is_close_1 = d.can_close and not d.can_open
                let maybe_close_1 = d.can_close and d.can_open and (line.length() > 1) and (unicode::is_punct(util::to_rune(line, 1))) and ((line.length() == 2) or (((line.length() > 2) and util::is_punct(line[2])) or util::is_space(line[2])))
                if is_close_1 or maybe_close_1 {
                    if (line.length() > 1) and (line[1] == '"') and unicode::is_digit(before) {
                        return nil
                    }
                    let node_12 = gast::new_string(s.substitutions[RIGHT_DOUBLE_QUOTE])
                    node_12.set_code(true)
                    block.advance(1)
                    counter.double -= 1
                    return node_12
                }
            }
        }
    }
    return nil
}

export function (s: &TypographerParser).close_block(parent: gast::Node, pc: parser::Context) {
    get_unclosed_counter(pc).reset()
}

struct Typographer {
    options: [TypographerOption],
}

// Typographer is an extension that replaces punctuations with typographic entities.
export let typographer = &Typographer {}

// NewTypographer returns a new Extender that replaces punctuations with typographic entities.
export function new_typographer(opts: [TypographerOption]...) -> goldmark::Extender {
    return &Typographer { options: opts }
}

export function (e: &Typographer).extend(m: goldmark::Markdown) {
    m.parser().add_options(parser::with_inline_parsers(util::prioritized(new_typographer_parser(e.options...), 9999)))
}
