#!/usr/bin/env node
// Makes Jarvis Chat's app icon, "Orbit": Jarvis as a lit core with an agent on a tilted orbit,
// passing in front. The drawing is ours (see README.md); this file is that drawing as numbers,
// so the icon can be made again at any size.
//
//   node make-icon.js            writes jarvis-chat.svg and jarvis-chat-small.svg here,
//                                ../pkgbuild/jarvis-chat.svg (Linux), ../macos/jarvis-chat.icns (Mac) and
//                                the phone's icon (modules/mac/.../jarvis/remote/icon.png)
//   node make-icon.js --check    writes nothing: says whether those files are what this would make
//
// It needs Playwright's Chromium to turn the drawing into the PNGs an .icns holds. Nothing else.
'use strict'
const fs = require('fs')
const path = require('path')

const MINT = '#22D98F'
const here = __dirname
const n = (x) => String(Math.round(x * 100) / 100)

// The app shape: a superellipse (n = 5) on a 100-unit grid, the continuous corners of a Mac icon.
const SQUIRCLE = (() => {
    let d = ''
    for (let i = 0; i <= 240; i++) {
        const t = i / 240 * 2 * Math.PI, c = Math.cos(t), s = Math.sin(t)
        const x = 50 + 50 * Math.sign(c) * Math.pow(Math.abs(c), 0.4)
        const y = 50 + 50 * Math.sign(s) * Math.pow(Math.abs(s), 0.4)
        d += (i ? 'L' : 'M') + x.toFixed(2) + ' ' + y.toFixed(2)
    }
    return d + 'Z'
})()

const stops = (list) => list.map(([at, colour, opacity]) =>
    `<stop offset="${at}" stop-color="${colour}"${opacity == null ? '' : ` stop-opacity="${opacity}"`}/>`).join('')
const linear = (id, x1, y1, x2, y2, list) =>
    `<linearGradient id="${id}" x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}">${stops(list)}</linearGradient>`
const radial = (id, cx, cy, r, list, fx, fy) =>
    `<radialGradient id="${id}" cx="${cx}" cy="${cy}" r="${r}" fx="${fx == null ? cx : fx}" fy="${fy == null ? cy : fy}">${stops(list)}</radialGradient>`

// The drawing. small: at 40 px and under the details drop away (the second orbit, two of the
// three moons, the highlight on the core) and what is left is drawn heavier.
function orbit(small, square) {
    const rx = 35, ry = small ? 12 : 12.5, tilt = -22
    const ring = small ? 3.6 : 1.8
    const core = small ? 16 : 14
    const moon = (degrees, r, fill) => {
        const t = degrees * Math.PI / 180
        return `<circle cx="${n(rx * Math.cos(t))}" cy="${n(ry * Math.sin(t))}" r="${r}" fill="${fill}"/>`
    }
    const defs = [
        `<clipPath id="jm-clip"><path d="${SQUIRCLE}"/></clipPath>`,
        radial('jm-bg', 0.5, 0.38, 0.75, [[0, '#173F33'], [0.6, '#08140F'], [1, '#030806']]),
        radial('jm-sheen', 0.5, 0, 0.75, [[0, '#FFFFFF', 0.12], [1, '#FFFFFF', 0]]),
        linear('jm-edge', 0, 0, 0, 1, [[0, '#FFFFFF', 0.42], [0.18, '#FFFFFF', 0.08], [0.8, '#000000', 0], [1, '#000000', 0.28]]),
        radial('jm-core', 0.5, 0.5, 0.5, [[0, '#D4FFEC'], [0.35, '#5BF0B4'], [0.75, MINT], [1, '#0A8656']], 0.36, 0.3),
        radial('jm-glow', 0.5, 0.5, 0.5, [[0, MINT, 0.5], [1, MINT, 0]]),
        linear('jm-ring', 0, 0, 1, 0, [[0, '#FFFFFF', 0.08], [0.5, '#FFFFFF', 0.75], [1, '#FFFFFF', 0.08]]),
    ]
    return [
        `<defs>${defs.join('')}</defs>`,
        // the ground, the sheen from above
        // square: the phone's home-screen icon, which the phone rounds itself, so the ground fills the square
        square ? `<rect width="100" height="100" fill="url(#jm-bg)"/>` : `<path d="${SQUIRCLE}" fill="url(#jm-bg)"/>`,
        `<ellipse cx="50" cy="4" rx="78" ry="46" fill="url(#jm-sheen)"${square ? '' : ' clip-path="url(#jm-clip)"'}/>`,
        // a second, fainter orbit
        small ? '' : `<g transform="translate(50 50) rotate(28)"><ellipse cx="0" cy="0" rx="42" ry="8" fill="none" stroke="#FFFFFF" stroke-opacity="0.1" stroke-width="1"/></g>`,
        // the far half of the orbit, behind the core
        `<g transform="translate(50 50) rotate(${tilt})">`
            + `<path d="M${-rx} 0 A${rx} ${ry} 0 0 1 ${rx} 0" fill="none" stroke="#FFFFFF" stroke-opacity="0.22" stroke-width="${ring}"/>`
            + (small ? '' : moon(215, 2.6, 'rgba(255,255,255,.55)')) + `</g>`,
        // the core, lit
        `<circle cx="50" cy="50" r="${core + 12}" fill="url(#jm-glow)"/>`,
        `<circle cx="50" cy="50" r="${core}" fill="url(#jm-core)"/>`,
        small ? '' : `<ellipse cx="45" cy="44" rx="5" ry="3.2" fill="#FFFFFF" opacity="0.45" transform="rotate(-30 45 44)"/>`,
        // the near half, in front of it, with the agent on it
        `<g transform="translate(50 50) rotate(${tilt})">`
            + `<path d="M${-rx} 0 A${rx} ${ry} 0 0 0 ${rx} 0" fill="none" stroke="url(#jm-ring)" stroke-width="${ring}" stroke-linecap="round"/>`
            + moon(28, small ? 5 : 4, '#FFFFFF') + (small ? '' : moon(128, 3, MINT)) + `</g>`,
        // the light along the edge
        square ? '' : `<path d="${SQUIRCLE}" fill="none" stroke="url(#jm-edge)" stroke-width="1.4" clip-path="url(#jm-clip)"/>`,
    ].join('')
}

function svg(small, size, square) {
    return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" width="${size}" height="${size}" role="img" aria-label="Jarvis">`
        + orbit(small, square) + `</svg>\n`
}

// The phone's icon (Jarvis Remote on the home screen): the same drawing, square and opaque, 512 px.
async function phone() {
    const { chromium } = require('playwright')
    const browser = await chromium.launch()
    try {
        const page = await browser.newPage({ viewport: { width: 512, height: 512 }, deviceScaleFactor: 1 })
        await page.setContent(`<!doctype html><html><body style="margin:0;background:#030806">${svg(false, 512, true)}</body></html>`)
        return await page.screenshot({ clip: { x: 0, y: 0, width: 512, height: 512 } })
    } finally {
        await browser.close()
    }
}

// A Mac app icon sits on its canvas with room around it (824 of 1024), which is where its shadow falls.
const BODY = 824 / 1024
// The sizes an .icns holds, as the type each is filed under (a 2x entry is the same picture as the 1x of its pixels).
const ICNS = [['icp4', 16], ['icp5', 32], ['icp6', 64], ['ic07', 128], ['ic08', 256], ['ic09', 512], ['ic10', 1024],
              ['ic11', 32], ['ic12', 64], ['ic13', 256], ['ic14', 512]]

async function pictures() {
    const { chromium } = require('playwright')
    const browser = await chromium.launch()
    const out = {}
    try {
        for (const size of [...new Set(ICNS.map((e) => e[1]))]) {
            const body = Math.round(size * BODY)
            const shadow = `drop-shadow(0 ${n(body * 0.03)}px ${n(body * 0.05)}px rgba(2,12,9,.28)) drop-shadow(0 ${n(body * 0.01)}px ${n(body * 0.012)}px rgba(2,12,9,.18))`
            const page = await browser.newPage({ viewport: { width: size, height: size }, deviceScaleFactor: 1 })
            await page.setContent(`<!doctype html><html><body style="margin:0;background:transparent">`
                + `<div style="width:${size}px;height:${size}px;display:flex;align-items:center;justify-content:center">`
                + `<div style="width:${body}px;height:${body}px;filter:${shadow}">${svg(body <= 40, body)}</div></div></body></html>`)
            out[size] = await page.screenshot({ omitBackground: true, clip: { x: 0, y: 0, width: size, height: size } })
            await page.close()
        }
    } finally {
        await browser.close()
    }
    return out
}

function icns(png) {
    const parts = ICNS.map(([type, size]) => {
        const head = Buffer.alloc(8)
        head.write(type, 0, 'latin1')
        head.writeUInt32BE(8 + png[size].length, 4)
        return Buffer.concat([head, png[size]])
    })
    const head = Buffer.alloc(8)
    head.write('icns', 0, 'latin1')
    head.writeUInt32BE(8 + parts.reduce((sum, p) => sum + p.length, 0), 4)
    return Buffer.concat([head, ...parts])
}

async function main() {
    const check = process.argv.includes('--check')
    const files = [
        [path.join(here, 'jarvis-chat.svg'), Buffer.from(svg(false, 1024))],
        [path.join(here, 'jarvis-chat-small.svg'), Buffer.from(svg(true, 32))],
        [path.join(here, '..', 'pkgbuild', 'jarvis-chat.svg'), Buffer.from(svg(false, 64))],
        [path.join(here, '..', 'macos', 'jarvis-chat.icns'), icns(await pictures())],
        [path.join(here, '..', '..', '..', '..', 'mac', 'home', '.local', 'share', 'jarvis', 'remote', 'icon.png'), await phone()],
    ]
    let different = 0
    for (const [file, bytes] of files) {
        const same = fs.existsSync(file) && fs.readFileSync(file).equals(bytes)
        if (check) {
            console.log((same ? 'same      ' : 'different ') + path.relative(here, file))
            different += same ? 0 : 1
        } else {
            fs.writeFileSync(file, bytes)
            console.log((same ? 'unchanged ' : 'wrote     ') + path.relative(here, file) + ` (${bytes.length} bytes)`)
        }
    }
    process.exit(different ? 1 : 0)
}

main().catch((e) => { console.error(e.message || e); process.exit(1) })
