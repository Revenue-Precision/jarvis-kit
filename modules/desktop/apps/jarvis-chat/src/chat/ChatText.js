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

// Prose as blocks: {type: "p"|"h"|"li"|"quote"|"rule", text, level, marker, indent}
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
    const n = code.length
    while (i < n) {
        const rest = code.slice(i)
        let m
        if ((m = rest.match(/^\/\*[\s\S]*?(\*\/|$)/)) || (!css && (m = rest.match(/^\/\/[^\n]*/)))
                || (hashComments && (m = rest.match(/^#[^\n]*/))) || (m = rest.match(/^<!--[\s\S]*?(-->|$)/))) {
            out += span(syn.comment, m[0]); i += m[0].length; continue
        }
        if ((m = rest.match(/^("(?:[^"\\\n]|\\.)*"|'(?:[^'\\\n]|\\.)*'|`(?:[^`\\]|\\.)*`)/))) {
            out += span(syn.string, m[0]); i += m[0].length; continue
        }
        if (css) {
            if ((m = rest.match(/^@[\w-]+/))) { out += span(syn.keyword, m[0]); i += m[0].length; continue }
            if (rest[0] === "{") { depth++; out += "{"; i++; continue }
            if (rest[0] === "}") { depth = Math.max(0, depth - 1); out += "}"; i++; continue }
            if ((m = rest.match(/^[\w-]+(?=\s*:)/)) && (depth > 0 || /^\s*\(/.test(code.slice(Math.max(0, i - 1), i)) || code[i - 1] === "(")) {
                out += span(syn.property, m[0]); i += m[0].length; continue
            }
            if (depth === 0 && (m = rest.match(/^[.#]?[A-Za-z_][\w-]*/)) && !/^\s*:/.test(code.slice(i + m[0].length))) {
                const before = code.slice(0, i)
                const inParens = (before.match(/\(/g) || []).length > (before.match(/\)/g) || []).length
                out += inParens ? escape(m[0]) : span(syn.selector, m[0]); i += m[0].length; continue
            }
            if (depth > 0 && (m = rest.match(/^[.#][A-Za-z_][\w-]*(?=[^;{}]*\{)/))) {
                out += span(syn.selector, m[0]); i += m[0].length; continue
            }
        }
        if ((m = rest.match(/^-?\d+(\.\d+)?(px|em|rem|%|fr|vh|vw|ms|s|pt|deg)?\b/)) && !/[\w$]/.test(code[i - 1] || "")) {
            out += span(syn.number, m[0]); i += m[0].length; continue
        }
        if ((m = rest.match(/^[A-Za-z_$][\w$]*/))) {
            const word = m[0]
            out += !css && KEYWORDS.indexOf(word) >= 0 ? span(syn.keyword, word) : escape(word)
            i += word.length; continue
        }
        out += escape(rest[0]); i++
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
