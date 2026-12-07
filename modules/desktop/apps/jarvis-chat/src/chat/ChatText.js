.pragma library
// The chat's text on a Mac (SPEC 4.2): a reply's Markdown as blocks (paragraphs,
// lists, headings, quotes) with inline formatting as rich text, code with muted
// syntax colours, a code block's language in Title Case, and a tool step's verb
// and object. Pure functions; colours and fonts come in from the caller.

function escape(text) {
    return text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
}

// Inline Markdown (code, bold, italic, links) as Qt rich text.
//   style: { mono, codeBackground, link, codeSize }
function inline(text, style) {
    const codes = []
    // code spans first, so nothing inside them is formatted
    let s = text.replace(/`([^`]+)`/g, (m, code) => {
        codes.push(code)
        return "\u0000" + (codes.length - 1) + "\u0000"
    })
    const links = []
    s = s.replace(/\[([^\]]+)\]\(([^)\s]+)\)/g, (m, label, url) => {
        links.push({ label: label, url: url })
        return "\u0001" + (links.length - 1) + "\u0001"
    })
    s = escape(s)
    s = s.replace(/\*\*([^*]+)\*\*/g, "<span style=\"font-weight:600\">$1</span>")
    s = s.replace(/__([^_]+)__/g, "<span style=\"font-weight:600\">$1</span>")
    s = s.replace(/(^|[^*\w])\*([^*\s][^*]*)\*(?!\*)/g, "$1<i>$2</i>")
    s = s.replace(/~~([^~]+)~~/g, "<s>$1</s>")
    s = s.replace(/\u0001(\d+)\u0001/g, (m, i) => {
        const l = links[Number(i)]
        return "<a href=\"" + escape(l.url).replace(/"/g, "&quot;") + "\" style=\"color:" + style.link
             + "; text-decoration:none\">" + escape(l.label) + "</a>"
    })
    s = s.replace(/\u0000(\d+)\u0000/g, (m, i) =>
        "<span style=\"font-family:'" + style.mono + "'; font-size:" + style.codeSize + "px; background-color:"
        + style.codeBackground + "\"> " + escape(codes[Number(i)]).replace(/ /g, " ") + " </span>")
    return s
}

// A table row's cells: split on "|" (not one escaped as \| or inside `code`), without the outer pipes.
function cells(line) {
    let s = line.trim()
    if (s.startsWith("|")) s = s.slice(1)
    if (s.endsWith("|") && !s.endsWith("\\|")) s = s.slice(0, -1)
    const out = []
    let cur = "", code = false
    for (let i = 0; i < s.length; ++i) {
        const c = s[i]
        if (c === "\\" && s[i + 1] === "|") { cur += "|"; ++i; continue }
        if (c === "`") code = !code
        if (c === "|" && !code) { out.push(cur.trim()); cur = ""; continue }
        cur += c
    }
    out.push(cur.trim())
    return out
}

// The line under a table's header: | --- | :---: | ---: |
function isTableRule(line) {
    const t = line.trim()
    return t.includes("-") && t.includes("|") || /^:?-{3,}:?$/.test(t)
        ? cells(t).every(c => /^:?-+:?$/.test(c)) : false
}

// A table as { head: [cells], align: ["left"|"center"|"right"], rows: [[cells]] } (JSON in a block's text)
function table(lines) {
    const head = cells(lines[0])
    const align = cells(lines[1]).map(c => c.startsWith(":") && c.endsWith(":") ? "center" : c.endsWith(":") ? "right" : "left")
    const rows = lines.slice(2).map(l => {
        const r = cells(l)
        while (r.length < head.length) r.push("")
        return r.slice(0, head.length)
    })
    while (align.length < head.length) align.push("left")
    return { head: head, align: align.slice(0, head.length), rows: rows }
}

// A table as Qt rich text: a header row in semibold on a faint fill, a hairline under each row, cells wrapping.
//   style: inline()'s, plus { line, headFill }
function tableHtml(json, style) {
    const t = JSON.parse(json)
    const cell = (text, a, head) => "<td align=\"" + a + "\" style=\"padding:6px 10px; border-bottom:1px solid " + style.line
        + (head ? "; background-color:" + style.headFill + "; font-weight:600" : "") + "\">" + inline(text, style) + "</td>"
    let s = "<table width=\"100%\" cellspacing=\"0\" cellpadding=\"0\" style=\"border-collapse:collapse; line-height:20px\">"
    s += "<tr>" + t.head.map((c, i) => cell(c, t.align[i], true)).join("") + "</tr>"
    for (const r of t.rows) s += "<tr>" + r.map((c, i) => cell(c, t.align[i], false)).join("") + "</tr>"
    return s + "</table>"
}

// Prose as blocks: {type: "p"|"h"|"li"|"quote"|"rule"|"table", text, level, marker, indent}
function blocks(markdown) {
    const out = []
    const lines = markdown.replace(/\r/g, "").split("\n")
    let para = []
    const flush = () => {
        if (para.length) out.push({ type: "p", text: para.join(" ") })
        para = []
    }
    for (let i = 0; i < lines.length; ++i) {
        const line = lines[i]
        const trimmed = line.trim()
        let m
        if (trimmed.length === 0) { flush(); continue }
        // a table: a row of cells, the rule under its header, then the rows (the text is the table as JSON)
        if (trimmed.includes("|") && i + 1 < lines.length && isTableRule(lines[i + 1])
            && cells(trimmed).length === cells(lines[i + 1]).length) {
            flush()
            const rows = [trimmed, lines[i + 1].trim()]
            i += 2
            while (i < lines.length && lines[i].trim().length && lines[i].includes("|")) rows.push(lines[i++].trim())
            --i
            out.push({ type: "table", text: JSON.stringify(table(rows)) })
            continue
        }
        if ((m = trimmed.match(/^(#{1,6})\s+(.*)$/))) {
            flush(); out.push({ type: "h", level: m[1].length, text: m[2].replace(/\s+#+$/, "") }); continue
        }
        if (/^(-{3,}|\*{3,}|_{3,})$/.test(trimmed)) { flush(); out.push({ type: "rule" }); continue }
        if ((m = line.match(/^(\s*)([-*+]|\d+[.)])\s+(.*)$/))) {
            flush()
            let marker = m[2]
            let text = m[3]
            let task = ""
            const t = text.match(/^\[([ xX])\]\s+(.*)$/)
            if (t) { task = t[1] === " " ? "open" : "done"; text = t[2] }
            out.push({ type: "li", marker: /^\d/.test(marker) ? marker.replace(")", ".") : "•", text: text,
                       indent: Math.min(3, Math.floor(m[1].replace(/\t/g, "    ").length / 2)), task: task })
            continue
        }
        if ((m = trimmed.match(/^>\s?(.*)$/))) {
            flush()
            const prev = out.length ? out[out.length - 1] : null
            if (prev && prev.type === "quote" && i > 0 && lines[i - 1].trim().startsWith(">"))
                prev.text += " " + m[1]
            else
                out.push({ type: "quote", text: m[1] })
            continue
        }
        // a list item's wrapped continuation line
        const prev = out.length ? out[out.length - 1] : null
        if (para.length === 0 && prev && prev.type === "li" && /^\s+/.test(line) && i > 0 && lines[i - 1].trim().length) {
            prev.text += " " + trimmed
            continue
        }
        para.push(trimmed)
    }
    flush()
    return out
}

// A code block's language, the way a Mac app labels it ("css" → "CSS").
function languageName(language, fallback) {
    const l = (language || "").trim().toLowerCase()
    if (!l) return fallback
    const names = {
        js: "JavaScript", javascript: "JavaScript", jsx: "JSX", ts: "TypeScript", typescript: "TypeScript", tsx: "TSX",
        py: "Python", python: "Python", sh: "Shell", bash: "Shell", zsh: "Shell", shell: "Shell", console: "Shell",
        cpp: "C++", "c++": "C++", cc: "C++", hpp: "C++", c: "C", h: "C", cs: "C#", csharp: "C#", objc: "Objective-C",
        md: "Markdown", markdown: "Markdown", rb: "Ruby", ruby: "Ruby", go: "Go", rs: "Rust", rust: "Rust",
        swift: "Swift", kt: "Kotlin", kotlin: "Kotlin", java: "Java", lua: "Lua", qml: "QML", diff: "Diff",
        dockerfile: "Dockerfile", make: "Makefile", makefile: "Makefile", text: "Text", txt: "Text", plaintext: "Text"
    }
    if (names[l]) return names[l]
    if (l.length <= 4) return l.toUpperCase()          // CSS, HTML, JSON, YAML, SQL, TOML, XML
    return l.charAt(0).toUpperCase() + l.slice(1)
}

const KEYWORDS = ("if else elif for while do return function const let var class def import from export default "
    + "new delete try catch finally throw async await yield switch case break continue in of not and or is "
    + "true false null undefined None True False nil self this super extends implements interface type enum "
    + "struct public private protected static void int float double bool char auto fn pub use mod match impl "
    + "lambda pass with as echo then fi done esac local readonly property signal import package func go defer").split(" ")

const KEYWORD = Object.create(null)
for (const word of KEYWORDS) KEYWORD[word] = true

// What highlight() looks for, each tried at one place in the code (sticky: `y`), so a
// block of n characters is read once, not copied once per word.
const AT = {
    blockComment: /\/\*[\s\S]*?(\*\/|$)/y, lineComment: /\/\/[^\n]*/y, hashComment: /#[^\n]*/y,
    markupComment: /<!--[\s\S]*?(-->|$)/y,
    string: /("(?:[^"\\\n]|\\.)*"|'(?:[^'\\\n]|\\.)*'|`(?:[^`\\]|\\.)*`)/y,
    atRule: /@[\w-]+/y, property: /[\w-]+(?=\s*:)/y, selector: /[.#]?[A-Za-z_][\w-]*/y, colon: /\s*:/y,
    nested: /[.#][A-Za-z_][\w-]*(?=[^;{}]*\{)/y,
    number: /-?\d+(\.\d+)?(px|em|rem|%|fr|vh|vw|ms|s|pt|deg)?\b/y, word: /[A-Za-z_$][\w$]*/y
}
function at(pattern, code, i) {
    pattern.lastIndex = i
    const m = pattern.exec(code)
    return m ? m[0] : ""
}

// Code as rich text with muted syntax colours.
//   syn: { keyword, property, number, string, selector, comment }
function highlight(code, language, syn) {
    const l = (language || "").toLowerCase()
    const css = l === "css" || l === "scss" || l === "less"
    const hashComments = /^(py|python|sh|bash|zsh|shell|rb|ruby|yaml|yml|toml|make|makefile|dockerfile|conf|ini)$/.test(l)
    const span = (color, text) => "<span style=\"color:" + color + "\">" + escape(text) + "</span>"
    let out = ""
    let i = 0
    let depth = 0   // CSS: inside a { } block
    let open = 0    // CSS: the ( and ) so far (a name inside parentheses is not a selector)
    let closed = 0
    const n = code.length
    // moves past what was just read, counting its parentheses
    const past = (text) => {
        if (css)
            for (let k = 0; k < text.length; ++k) {
                const c = text.charCodeAt(k)
                if (c === 40) ++open
                else if (c === 41) ++closed
            }
        i += text.length
    }
    while (i < n) {
        let m
        if ((m = at(AT.blockComment, code, i)) || (!css && (m = at(AT.lineComment, code, i)))
                || (hashComments && (m = at(AT.hashComment, code, i))) || (m = at(AT.markupComment, code, i))) {
            out += span(syn.comment, m); past(m); continue
        }
        if ((m = at(AT.string, code, i))) {
            out += span(syn.string, m); past(m); continue
        }
        if (css) {
            if ((m = at(AT.atRule, code, i))) { out += span(syn.keyword, m); past(m); continue }
            if (code[i] === "{") { depth++; out += "{"; i++; continue }
            if (code[i] === "}") { depth = Math.max(0, depth - 1); out += "}"; i++; continue }
            if ((m = at(AT.property, code, i)) && (depth > 0 || code[i - 1] === "(")) {
                out += span(syn.property, m); past(m); continue
            }
            if (depth === 0 && (m = at(AT.selector, code, i)) && !at(AT.colon, code, i + m.length)) {
                out += open > closed ? escape(m) : span(syn.selector, m); past(m); continue
            }
            if (depth > 0 && (m = at(AT.nested, code, i))) {
                out += span(syn.selector, m); past(m); continue
            }
        }
        if ((m = at(AT.number, code, i)) && !/[\w$]/.test(code[i - 1] || "")) {
            out += span(syn.number, m); past(m); continue
        }
        if ((m = at(AT.word, code, i))) {
            out += !css && KEYWORD[m] === true ? span(syn.keyword, m) : escape(m)
            past(m); continue
        }
        const c = code[i]
        out += escape(c); past(c)
    }
    return out
}

// A tool step's label as a verb in text2 and its object in Medium:
// "Reading src/Pricing.css" → ["Reading", "src/Pricing.css"],
// "Searching the web for “plans”" → ["Searching the web for", "“plans”"].
// `object` (from Backend, in whatever language the label is) is the part to
// emphasise: "A ler src/x.css" with "src/x.css" → ["A ler", "src/x.css"].
// Without it (a chat saved before steps had it), the English words decide, and
// only for a label in English: one in another language ("A ler src/x.css") stays
// whole and plain, as splitting it on English rules cuts it in the wrong place.
var ENGLISH_STEP = /^(Reading|Writing|Editing|Running|Searching|Asking|Updating|Using|Looking|Viewing|Fetching|Listing|Creating|Read|Wrote|Edited|Ran|Searched|Found|Created)\b/
function splitStep(label, object) {
    const text = (label || "").trim()
    if (typeof object === "string") {
        const found = object.length > 0 ? text.indexOf(object) : -1
        if (found > 0) return [text.slice(0, found).trim(), text.slice(found)]
        return [text, ""]
    }
    if (!ENGLISH_STEP.test(text)) return [text, ""]
    let at = text.indexOf("“")
    if (at > 0) return [text.slice(0, at).trim(), text.slice(at)]
    at = text.indexOf(": ")
    if (at > 0) return [text.slice(0, at + 1), text.slice(at + 2)]
    if (/…$/.test(text) || text.indexOf(" ") < 0) return [text, ""]
    at = text.indexOf(" ")
    return [text.slice(0, at), text.slice(at + 1)]
}

// The symbol for a step: from its tool (Read, Grep, WebSearch, …, and the
// Antigravity CLI's), else from what an English label says it did.
var TOOL_ICONS = {
    Read: "doc", read_file: "doc", view_file: "doc",
    Write: "pencil", Edit: "pencil", MultiEdit: "pencil", NotebookEdit: "pencil", write_to_file: "pencil",
    replace_file_content: "pencil", multi_replace_file_content: "pencil", sed_file: "pencil",
    Bash: "terminal", run_command: "terminal",
    Glob: "search", Grep: "search", grep_search: "search", find_by_name: "search", list_dir: "search",
    ToolSearch: "search",
    WebSearch: "globe", WebFetch: "globe", search_web: "globe", read_url_content: "globe",
    Task: "agents", Agent: "agents",
    Skill: "sparkle",
    TodoWrite: "list"
}
function stepIcon(label, tool) {
    if (tool && tool.length > 0)
        return Object.prototype.hasOwnProperty.call(TOOL_ICONS, tool) ? TOOL_ICONS[tool] : "bolt"
    const t = (label || "").toLowerCase()
    if (/web page|web for|the web/.test(t)) return "globe"
    if (/^(read|reading|view)/.test(t)) return "doc"
    if (/^(search|searched|looking|find|found)/.test(t)) return "search"
    if (/^(writ|edit|edited|wrote|creat)/.test(t)) return "pencil"
    if (/^(run|ran)/.test(t)) return "terminal"
    if (/helper|agent/.test(t)) return "agents"
    if (/skill/.test(t)) return "sparkle"
    if (/plan/.test(t)) return "list"
    return "bolt"
}
