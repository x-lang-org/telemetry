module renamer

import fmt
import sort
import strconv
import sync
import sync.atomic
import "github.com/evanw/esbuild/internal/ast"
import "github.com/evanw/esbuild/internal/js_ast"
import "github.com/evanw/esbuild/internal/js_lexer"

export function compute_reserved_names(module_scopes: [&js_ast::Scope], symbols: js_ast::SymbolMap) -> {string: uint32} {
    let mutable names = ({string: uint32})::new()
    for (k, _) in js_lexer::keywords {
        names[k] = 1
    }
    for (k_1, _) in js_lexer::strict_mode_reserved_words {
        names[k_1] = 1
    }
    for scope in module_scopes {
        compute_reserved_names_for_scope(scope, symbols, names)
    }
    return names
}

function compute_reserved_names_for_scope(scope: &js_ast::Scope, symbols: js_ast::SymbolMap, mutable names: {string: uint32}) {
    for (_, member) in scope.members {
        let symbol = symbols.get(member.ref)
        if (symbol.kind == js_ast::SYMBOL_UNBOUND) or symbol.flags.has(js_ast::MUST_NOT_BE_RENAMED) {
            names[symbol.original_name] = 1
        }
    }
    for ref in scope.generated {
        let symbol_1 = symbols.get(ref)
        if (symbol_1.kind == js_ast::SYMBOL_UNBOUND) or symbol_1.flags.has(js_ast::MUST_NOT_BE_RENAMED) {
            names[symbol_1.original_name] = 1
        }
    }
    if scope.contains_direct_eval {
        for child in scope.children {
            if child.contains_direct_eval {
                compute_reserved_names_for_scope(child, symbols, names)
            }
        }
    }
}

export interface Renamer {
    function name_for_symbol(ref: js_ast::Ref) -> string
}

struct NoOpRenamer {
    symbols: js_ast::SymbolMap,
}

export function new_no_op_renamer(symbols: js_ast::SymbolMap) -> Renamer {
    return &NoOpRenamer { symbols: symbols }
}

export function (r: &NoOpRenamer).name_for_symbol(mutable ref: js_ast::Ref) -> string {
    ref = js_ast::follow_symbols(r.symbols, ref)
    return r.symbols.get(ref).original_name
}

struct SymbolSlot {
    name: string,
    count: uint32,
    needs_capital_for_jsx: uint32,
}

export struct MinifyRenamer {
    reserved_names: {string: uint32},
    slots: [[SymbolSlot]; 4],
    top_level_symbol_to_slot: {js_ast::Ref: uint32},
    symbols: js_ast::SymbolMap,
}

export function new_minify_renamer(symbols: js_ast::SymbolMap, first_top_level_slots: js_ast::SlotCounts, reserved_names: {string: uint32}) -> &MinifyRenamer {
    return &MinifyRenamer { symbols: symbols, reserved_names: reserved_names, slots: ([[SymbolSlot]; 4]) { ([SymbolSlot])::with_length(first_top_level_slots[0]), ([SymbolSlot])::with_length(first_top_level_slots[1]), ([SymbolSlot])::with_length(first_top_level_slots[2]), ([SymbolSlot])::with_length(first_top_level_slots[3]) }, top_level_symbol_to_slot: ({js_ast::Ref: uint32})::new() }
}

export function (r: &MinifyRenamer).name_for_symbol(mutable ref: js_ast::Ref) -> string {
    ref = js_ast::follow_symbols(r.symbols, ref)
    let symbol = r.symbols.get(ref)
    let ns = symbol.slot_namespace()
    if ns == js_ast::SLOT_MUST_NOT_BE_RENAMED {
        return symbol.original_name
    }
    let mutable i = symbol.nested_scope_slot
    if not i.is_valid() {
        let (index, ok) = r.top_level_symbol_to_slot[ref]
        if not ok {
            return symbol.original_name
        }
        i = ast::make_index32(index)
    }
    return r.slots[ns][i.get_index()].name
}

// The InnerIndex should be stable because the parser for a single file is
// single-threaded and deterministically assigns out InnerIndex values
// sequentially. But the SourceIndex should be unstable because the main thread
// assigns out source index values sequentially to newly-discovered dependencies
// in a multi-threaded producer/consumer relationship. So instead we use the
// index of the source in the DFS order over all entry points for stability.
export struct StableSymbolCount {
    export stable_source_index: uint32 `json:"StableSourceIndex" xml:"StableSourceIndex,xdefault"`,
    export ref: js_ast::Ref `json:"Ref" xml:"Ref,xdefault"`,
    export count: uint32 `json:"Count" xml:"Count,xdefault"`,
}

// This type is just so we can use Go's native sort function
export type StableSymbolCountArray = [StableSymbolCount]

export function (a: StableSymbolCountArray).len() -> integer {
    return a.length()
}

export function (mutable a: StableSymbolCountArray).swap(i: integer, j: integer) {
    (a[i], a[j]) = (a[j], a[i])
}

export function (a: StableSymbolCountArray).less(i: integer, j: integer) -> boolean {
    let (ai, aj) = (a[i], a[j])
    if ai.count > aj.count {
        return true
    }
    if ai.count < aj.count {
        return false
    }
    if ai.stable_source_index < aj.stable_source_index {
        return true
    }
    if ai.stable_source_index > aj.stable_source_index {
        return false
    }
    return ai.ref.inner_index < aj.ref.inner_index
}

export function (r: &MinifyRenamer).accumulate_symbol_use_counts(top_level_symbols: &StableSymbolCountArray, symbol_uses: {js_ast::Ref: js_ast::SymbolUse}, stable_source_indices: [uint32]) {
    for (ref, use) in symbol_uses {
        r.accumulate_symbol_count(top_level_symbols, ref, use.count_estimate, stable_source_indices)
    }
}

export function (r: &MinifyRenamer).accumulate_symbol_count(top_level_symbols: &StableSymbolCountArray, mutable ref: js_ast::Ref, count: uint32, stable_source_indices: [uint32]) {
    ref = js_ast::follow_symbols(r.symbols, ref)
    let mutable symbol = r.symbols.get(ref)
    while symbol.namespace_alias != nil {
        ref = js_ast::follow_symbols(r.symbols, symbol.namespace_alias.namespace_ref)
        symbol = r.symbols.get(ref)
    }
    let ns = symbol.slot_namespace()
    if ns == js_ast::SLOT_MUST_NOT_BE_RENAMED {
        return
    }
    {
        let i = symbol.nested_scope_slot
        if i.is_valid() {
            let slot = &r.slots[ns][i.get_index()]
            atomic::add_uint32(&slot.count, count)
            if symbol.flags.has(js_ast::MUST_START_WITH_CAPITAL_LETTER_FOR_JSX) {
                atomic::store_uint32(&slot.needs_capital_for_jsx, 1)
            }
            return
        }
    }
    *top_level_symbols = (*top_level_symbols).appending(StableSymbolCount { stable_source_index: stable_source_indices[ref.source_index], ref: ref, count: count })
}

// The parallel part of the symbol count accumulation algorithm above processes
// nested symbols and generates an array of top-level symbols to process later.
// After the parallel part has finished, that array of top-level symbols is passed
// to this function which processes them in serial.
export function (mutable r: &MinifyRenamer).allocate_top_level_symbol_slots(top_level_symbols: StableSymbolCountArray) {
    for stable in top_level_symbols {
        let symbol = r.symbols.get(stable.ref)
        let slots = &r.slots[symbol.slot_namespace()]
        {
            let (mutable i, ok) = r.top_level_symbol_to_slot[stable.ref]
            if ok {
                let mutable slot = &(*slots)[i]
                slot.count += stable.count
                if symbol.flags.has(js_ast::MUST_START_WITH_CAPITAL_LETTER_FOR_JSX) {
                    slot.needs_capital_for_jsx = 1
                }
            } else {
                let mutable needs_capital_for_jsx = (0 as uint32)
                if symbol.flags.has(js_ast::MUST_START_WITH_CAPITAL_LETTER_FOR_JSX) {
                    needs_capital_for_jsx = 1
                }
                i = ((*slots).length() as uint32)
                *slots = (*slots).appending(SymbolSlot { count: stable.count, needs_capital_for_jsx: needs_capital_for_jsx })
                r.top_level_symbol_to_slot[stable.ref] = i
            }
        }
    }
}

export function (r: &MinifyRenamer).assign_names_by_frequency(minifier: &js_ast::NameMinifier) {
    for (ns, slots) in r.slots {
        let mutable sorted = make(SlotAndCountArray, slots.length())
        for (i, item) in slots {
            sorted[i] = SlotAndCount { slot: (i as uint32), count: item.count }
        }
        sort::sort(sorted)
        let mutable next_name = 0
        for data in sorted {
            let mutable slot = &slots[data.slot]
            let mutable name = minifier.number_to_minified_name(next_name)
            next_name += 1
            when (ns as js_ast::SlotNamespace) is {
                js_ast::SLOT_DEFAULT => {
                    while r.reserved_names[name] != 0 {
                        name = minifier.number_to_minified_name(next_name)
                        next_name += 1
                    }
                    if slot.needs_capital_for_jsx != 0 {
                        while (name[0] >= 'a') and (name[0] <= 'z') {
                            name = minifier.number_to_minified_name(next_name)
                            next_name += 1
                        }
                    }
                }
                js_ast::SLOT_LABEL => {
                    while js_lexer::keywords[name] != 0 {
                        name = minifier.number_to_minified_name(next_name)
                        next_name += 1
                    }
                }
            }
            if (ns as js_ast::SlotNamespace) == js_ast::SLOT_PRIVATE_NAME {
                name = "#" + name
            }
            slot.name = name
        }
    }
}

// Returns the number of nested slots
export function assign_nested_scope_slots(module_scope: &js_ast::Scope, mutable symbols: [js_ast::Symbol]) -> js_ast::SlotCounts {
    let mutable slot_counts: js_ast::SlotCounts = js_ast::SlotCounts::zero()
    _ = slot_counts
    let valid_slot = ast::make_index32(1)
    for (_, member) in module_scope.members {
        symbols[member.ref.inner_index].nested_scope_slot = valid_slot
    }
    for ref in module_scope.generated {
        symbols[ref.inner_index].nested_scope_slot = valid_slot
    }
    for child in module_scope.children {
        slot_counts.union_max(assign_nested_scope_slots_helper(child, symbols, js_ast::SlotCounts {}))
    }
    for (_, member_1) in module_scope.members {
        symbols[member_1.ref.inner_index].nested_scope_slot = ast::Index32 {}
    }
    for ref_1 in module_scope.generated {
        symbols[ref_1.inner_index].nested_scope_slot = ast::Index32 {}
    }
    return slot_counts
}

function assign_nested_scope_slots_helper(scope: &js_ast::Scope, symbols: [js_ast::Symbol], mutable slot: js_ast::SlotCounts) -> js_ast::SlotCounts {
    let mutable sorted_members = ([integer])::with_capacity(scope.members.length())
    for (_, member) in scope.members {
        sorted_members = sorted_members.appending((member.ref.inner_index as integer))
    }
    sort::ints(sorted_members)
    for inner_index in sorted_members {
        let mutable symbol = &symbols[inner_index]
        {
            let ns = symbol.slot_namespace()
            if (ns != js_ast::SLOT_MUST_NOT_BE_RENAMED) and not symbol.nested_scope_slot.is_valid() {
                symbol.nested_scope_slot = ast::make_index32(slot[ns])
                slot[ns] += 1
            }
        }
    }
    for ref in scope.generated {
        let mutable symbol_1 = &symbols[ref.inner_index]
        {
            let ns_1 = symbol_1.slot_namespace()
            if (ns_1 != js_ast::SLOT_MUST_NOT_BE_RENAMED) and not symbol_1.nested_scope_slot.is_valid() {
                symbol_1.nested_scope_slot = ast::make_index32(slot[ns_1])
                slot[ns_1] += 1
            }
        }
    }
    if scope.label.ref != js_ast::invalid_ref {
        let mutable symbol_2 = &symbols[scope.label.ref.inner_index]
        symbol_2.nested_scope_slot = ast::make_index32(slot[js_ast::SLOT_LABEL])
        slot[js_ast::SLOT_LABEL] += 1
    }
    let slot_counts = slot
    for child in scope.children {
        slot_counts.union_max(assign_nested_scope_slots_helper(child, symbols, slot))
    }
    return slot_counts
}

struct SlotAndCount {
    slot: uint32,
    count: uint32,
}

// This type is just so we can use Go's native sort function
type SlotAndCountArray = [SlotAndCount]

export function (a: SlotAndCountArray).len() -> integer {
    return a.length()
}

export function (mutable a: SlotAndCountArray).swap(i: integer, j: integer) {
    (a[i], a[j]) = (a[j], a[i])
}

export function (a: SlotAndCountArray).less(i: integer, j: integer) -> boolean {
    let (ai, aj) = (a[i], a[j])
    return (ai.count > aj.count) or ((ai.count == aj.count) and (ai.slot < aj.slot))
}

export struct NumberRenamer {
    symbols: js_ast::SymbolMap,
    root: NumberScope,
    names: [[string]],
}

export function new_number_renamer(symbols: js_ast::SymbolMap, reserved_names: {string: uint32}) -> &NumberRenamer {
    return &NumberRenamer { symbols: symbols, names: ([[string]])::with_length(symbols.symbols_for_source.length()), root: NumberScope { name_counts: reserved_names } }
}

export function (r: &NumberRenamer).name_for_symbol(mutable ref: js_ast::Ref) -> string {
    ref = js_ast::follow_symbols(r.symbols, ref)
    {
        let inner = r.names[ref.source_index]
        if inner != nil {
            {
                let name = inner[ref.inner_index]
                if name != "" {
                    return name
                }
            }
        }
    }
    return r.symbols.get(ref).original_name
}

export function (r: &NumberRenamer).add_top_level_symbol(ref: js_ast::Ref) {
    r.assign_name(&r.root, ref)
}

function (mutable r: &NumberRenamer).assign_name(scope: &NumberScope, mutable ref: js_ast::Ref) {
    ref = js_ast::follow_symbols(r.symbols, ref)
    let mutable inner = r.names[ref.source_index]
    if (inner != nil) and (inner[ref.inner_index] != "") {
        return
    }
    let symbol = r.symbols.get(ref)
    if symbol.slot_namespace() != js_ast::SLOT_DEFAULT {
        return
    }
    let mutable original_name = symbol.original_name
    if symbol.flags.has(js_ast::MUST_START_WITH_CAPITAL_LETTER_FOR_JSX) {
        {
            let first = (original_name[0] as character)
            if (first >= 'a') and (first <= 'z') {
                original_name = fmt::sprintf("%c%s", first + ('A' - 'a'), original_name[1..])
            }
        }
    }
    let name = scope.find_unused_name(original_name)
    if inner == nil {
        inner = ([string])::with_length(r.symbols.symbols_for_source[ref.source_index].length())
        r.names[ref.source_index] = inner
    }
    inner[ref.inner_index] = name
}

function (r: &NumberRenamer).assign_names_in_scope(scope: &js_ast::Scope, source_index: uint32, parent: &NumberScope, sorted: &[integer]) -> &NumberScope {
    let s = &NumberScope { parent: parent, name_counts: ({string: uint32})::new() }
    if scope.members.length() > 0 {
        *sorted = (*sorted)[..<0]
        for (_, member) in scope.members {
            *sorted = (*sorted).appending((member.ref.inner_index as integer))
        }
        sort::ints(*sorted)
        for inner_index in *sorted {
            r.assign_name(s, js_ast::Ref { source_index: source_index, inner_index: (inner_index as uint32) })
        }
    }
    for ref in scope.generated {
        r.assign_name(s, ref)
    }
    return s
}

function (r: &NumberRenamer).assign_names_recursive(mutable scope: &js_ast::Scope, source_index: uint32, mutable parent: &NumberScope, sorted: &[integer]) {
    loop {
        if (scope.members.length() > 0) or (scope.generated.length() > 0) {
            parent = r.assign_names_in_scope(scope, source_index, parent, sorted)
        }
        {
            let children = scope.children
            if children.length() == 1 {
                scope = children[0]
            } else {
                break
            }
        }
    }
    for child in scope.children {
        r.assign_names_recursive(child, source_index, parent, sorted)
    }
}

export function (r: &NumberRenamer).assign_names_by_scope(nested_scopes: {uint32: [&js_ast::Scope]}) {
    let wait_group = sync::WaitGroup {}
    wait_group.add(nested_scopes.length())
    for (source_index, scopes) in nested_scopes {
        concurrently { function(source_index_1: uint32, scopes_1: [&js_ast::Scope]) {
                let sorted: [integer] = nil
                for scope in scopes_1 {
                    r.assign_names_recursive(scope, source_index_1, &r.root, &sorted)
                }
                wait_group.done()
            }(source_index, scopes) }
    }
    wait_group.wait()
}

struct NumberScope {
    parent: &NumberScope,
    name_counts: {string: uint32},
}

type NameUse = uint8

const NAME_UNUSED: NameUse = 0
const NAME_USED: NameUse = 1
const NAME_USED_IN_SAME_SCOPE: NameUse = 2

function (mutable s: &NumberScope).find_name_use(name: string) -> NameUse {
    let original = s
    loop {
        {
            let (_, ok) = s.name_counts[name]
            if ok {
                if s == original {
                    return NAME_USED_IN_SAME_SCOPE
                }
                return NAME_USED
            }
        }
        s = s.parent
        if s == nil {
            return NAME_UNUSED
        }
    }
}

function (mutable s: &NumberScope).find_unused_name(mutable name: string) -> string {
    name = js_ast::force_valid_identifier(name)
    {
        let use = s.find_name_use(name)
        if use != NAME_UNUSED {
            let mutable tries = (1 as uint32)
            if use == NAME_USED_IN_SAME_SCOPE {
                tries = s.name_counts[name]
            }
            let prefix = name
            loop {
                tries += 1
                name = prefix + strconv::itoa((tries as integer))
                if s.find_name_use(name) == NAME_UNUSED {
                    if use == NAME_USED_IN_SAME_SCOPE {
                        s.name_counts[prefix] = tries
                    }
                    break
                }
            }
        }
    }
    s.name_counts[name] = 1
    return name
}

export struct ExportRenamer {
    used: {string: uint32},
    count: integer,
}

export function (mutable r: &ExportRenamer).next_renamed_name(mutable name: string) -> string {
    if r.used == nil {
        r.used = ({string: uint32})::new()
    }
    {
        let (mutable tries, ok) = r.used[name]
        if ok {
            let prefix = name
            loop {
                tries += 1
                name = prefix + strconv::itoa((tries as integer))
                {
                    let (_, ok_1) = r.used[name]
                    if not ok_1 {
                        break
                    }
                }
            }
            r.used[name] = tries
        } else {
            r.used[name] = 1
        }
    }
    return name
}

export function (mutable r: &ExportRenamer).next_minified_name() -> string {
    let name = js_ast::default_name_minifier.number_to_minified_name(r.count)
    r.count += 1
    return name
}
