#!/usr/bin/env node
// Makes the brand marks Jarvis Chat shows (src/logos/<id>.png, listed in src/logos.qrc) and the
// table that says which brand a connection, an MCP server or a tool is (src/Brands.js), from brands.json.
//
//   npm pack @iconify-json/logos simple-icons      (then unpack each .tgz; nothing in them is run)
//   node make-logos.js --logos <unpacked @iconify-json/logos> --si <unpacked simple-icons> --out ../src
//
// It needs Playwright with Chromium (npm i playwright) only to turn each SVG into a PNG.
// The drawings are data: this script reads the two sets' JSON and SVG files and runs none of their code.
// A brand neither set has can have a picture of its own in logos/own/ (`"icon": "own:<file>"`).
const fs = require("fs")
const path = require("path")

const SIZE = 96   // pixels: three times the largest size a mark is shown at
function arg(name, fallback) {
    const i = process.argv.indexOf("--" + name)
    return i > 0 && process.argv[i + 1] ? process.argv[i + 1] : fallback
}
const here = __dirname
const manifest = JSON.parse(fs.readFileSync(path.join(here, "brands.json"), "utf8"))
const logosDir = arg("logos", "")
const siDir = arg("si", "")
const out = path.resolve(arg("out", path.join(here, "..", "src")))
if (!logosDir || !siDir) {
    console.error("usage: node make-logos.js --logos <@iconify-json/logos> --si <simple-icons> [--out <src>]")
    process.exit(2)
}

const logos = JSON.parse(fs.readFileSync(path.join(logosDir, "icons.json"), "utf8"))
const siData = JSON.parse(fs.readFileSync(path.join(siDir, "data", "simple-icons.json"), "utf8"))
const siList = Array.isArray(siData) ? siData : siData.icons
function siSlug(e) {
    return e.slug || e.title.toLowerCase().replace(/\+/g, "plus").replace(/\./g, "dot").replace(/&/g, "and").replace(/[^a-z0-9]/g, "")
}

// One brand's drawing as a whole SVG document, with its width and height.
function svgOf(brand) {
    const [set, name] = brand.icon.split(":")
    if (set === "logos") {
        const icon = logos.icons[name]
        if (!icon) throw new Error(`${brand.id}: the logos set has no "${name}"`)
        const w = icon.width || logos.width || 256, h = icon.height || logos.height || 256
        return { w, h, svg: `<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" viewBox="0 0 ${w} ${h}">${icon.body}</svg>` }
    }
    if (set === "si") {
        const entry = siList.find((e) => siSlug(e) === name)
        if (!entry) throw new Error(`${brand.id}: Simple Icons has no "${name}"`)
        const file = fs.readFileSync(path.join(siDir, "icons", name + ".svg"), "utf8")
        const d = /<path d="([^"]+)"/.exec(file)
        if (!d) throw new Error(`${brand.id}: couldn't read the path of ${name}.svg`)
        return { w: 24, h: 24, svg: `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="#${entry.hex}" d="${d[1]}"/></svg>` }
    }
    throw new Error(`${brand.id}: icon "${brand.icon}" names no set (logos:, si: or own:)`)
}

// A picture of our own keeping (logos/own/<file>, a PNG or an SVG): the company's icon as its
// website publishes it, for a service neither set has. It is only read as bytes and drawn.
function ownPicture(brand) {
    const name = brand.icon.slice(4)
    if (!/^[a-z0-9-]+\.(png|svg)$/.test(name)) throw new Error(`${brand.id}: "${name}" isn't a .png or .svg in logos/own`)
    const file = path.join(here, "own", name)
    if (!fs.existsSync(file)) throw new Error(`${brand.id}: logos/own has no "${name}"`)
    const type = name.endsWith(".svg") ? "image/svg+xml" : "image/png"
    return `data:${type};base64,${fs.readFileSync(file).toString("base64")}`
}

function brandsJs() {
    const rows = manifest.brands.map((b) => "    " + JSON.stringify([b.id, b.name, b.match || [], b.ids || []].concat(b.fill === true ? [true] : [])))
    return `.pragma library
// Made by logos/make-logos.js from logos/brands.json: change that file, not this one.
//
// Which brand a connection, an MCP server, a model or an agent's tool is, and where its
// mark is. find() takes whatever names the thing (an id like "gmail", "claude.ai Google
// Calendar", "npx -y github-mcp-server", "https://mcp.notion.com/mcp")
// and gives the brand's id, or "" when it is none of these.

const list = [
${rows.join(",\n")}
]

const byId = {}
const exact = {}
const patterns = []
for (const row of list) {
    byId[row[0]] = row
    exact[row[0]] = row[0]
    for (const id of row[3]) exact[id] = row[0]
    if (row[2].length > 0) patterns.push([new RegExp("(^| )(" + row[2].join("|") + ")( |$)"), row[0]])
}

function words(text) {
    return String(text || "").toLowerCase().replace(/[_\\-.\\/:@]+/g, " ").replace(/\\s+/g, " ").trim()
}

// By the words alone: "npx -y @notionhq/notion-mcp-server" is Notion's.
function byWords(text) {
    const w = words(text)
    if (w === "") return ""
    for (const p of patterns) if (p[0].test(w)) return p[1]
    return ""
}

function find(text) {
    const raw = String(text || "").toLowerCase().trim()
    return exact[raw] || byWords(raw)
}

// An MCP server's brand: by its name, else by what it runs or where it is (a web address's
// host, a command's words; never a file path, which only says where it sits on this computer).
// Words only: a server somebody named "calendar" or "drive" isn't Google's.
function server(name, target) {
    const byName = byWords(name)
    if (byName !== "") return byName
    return byWords(String(target || "").replace(/https?:\\/\\/([^\\/\\s]+)\\S*/g, "$1").replace(/(^|[\\s"'=])[~\\/.][^\\s]*/g, " "))
}

function has(id) { return byId[id] !== undefined }
function name(id) { return byId[id] ? byId[id][1] : "" }
function source(id) { return byId[id] ? "qrc:/logos/" + id + ".png" : "" }
// A mark that is a whole app icon, with a ground of its own: it fills its tile.
function fills(id) { return byId[id] !== undefined && byId[id][4] === true }
function ids() { return list.map(function (row) { return row[0] }) }
`
}

async function main() {
    const { chromium } = require("playwright")
    const dir = path.join(out, "logos")
    fs.mkdirSync(dir, { recursive: true })
    const browser = await chromium.launch()
    const page = await browser.newPage({ viewport: { width: SIZE, height: SIZE }, deviceScaleFactor: 1 })
    const seen = new Set()
    for (const brand of manifest.brands) {
        if (!/^[a-z0-9]+$/.test(brand.id) || seen.has(brand.id)) throw new Error(`"${brand.id}": an id is lower-case letters and digits, and used once`)
        seen.add(brand.id)
        let sized
        if (brand.icon.startsWith("own:")) {
            // whole in the square; one that fills its tile gets the tile's corners (a quarter of its side)
            const corners = brand.fill === true ? `;border-radius:${SIZE / 4}px` : ""
            sized = `<img id="own" src="${ownPicture(brand)}" style="display:block;width:${SIZE}px;height:${SIZE}px;object-fit:contain${corners}">`
        } else {
            const { w, h, svg } = svgOf(brand)
            const scale = SIZE / Math.max(w, h)
            sized = svg.replace("<svg ", `<svg width="${Math.round(w * scale * 100) / 100}" height="${Math.round(h * scale * 100) / 100}" `)
        }
        await page.setContent(`<!doctype html><html><body style="margin:0;background:transparent">
<div id="box" style="width:${SIZE}px;height:${SIZE}px;display:flex;align-items:center;justify-content:center">${sized}</div></body></html>`)
        if (brand.icon.startsWith("own:"))
            await page.waitForFunction(() => { const i = document.getElementById("own"); return i.complete && i.naturalWidth > 0 })
        await page.locator("#box").screenshot({ path: path.join(dir, brand.id + ".png"), omitBackground: true })
    }
    await browser.close()
    // marks whose brand has left the list
    for (const f of fs.readdirSync(dir))
        if (f.endsWith(".png") && !seen.has(f.slice(0, -4))) fs.unlinkSync(path.join(dir, f))
    fs.writeFileSync(path.join(out, "Brands.js"), brandsJs())
    const files = [...seen].sort().map((id) => `        <file>logos/${id}.png</file>`).join("\n")
    fs.writeFileSync(path.join(out, "logos.qrc"), `<RCC>\n    <!-- Made by logos/make-logos.js: the brand marks, at qrc:/logos/<id>.png -->\n    <qresource prefix="/">\n${files}\n    </qresource>\n</RCC>\n`)
    console.log(`${seen.size} marks in ${dir}, with ${path.join(out, "Brands.js")} and ${path.join(out, "logos.qrc")}`)
}

main().catch((e) => { console.error(String(e && e.message || e)); process.exit(1) })
