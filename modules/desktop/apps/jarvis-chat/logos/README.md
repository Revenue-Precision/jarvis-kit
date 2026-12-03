# The marks Jarvis Chat shows

Settings › Connections and the Agents page show each service's own mark: Gmail, Slack, GitHub, an MCP server,
a model. They are small pictures in `../src/logos/` (one 96 × 96 PNG a brand, on a clear ground) and a table,
`../src/Brands.js`, that says which brand a connection, a server or an agent's tool is. Both are made from
`brands.json` by `make-logos.js`: change the list, not the files it makes.

## Adding one

1. Add a line to `brands.json`: an `id` (lower-case letters and digits), the `name`, the `icon` to draw
   (`logos:<name>` from the SVG Logos set, or `si:<slug>` from Simple Icons, which is drawn in the brand's own
   colour), and `match`: the words that say a thing is this brand ("google drive", "gdrive"). `ids` are other
   ids the kit uses for it. Order matters: the first brand whose words match wins, so "Google Drive" comes
   before "Google".
2. Fetch the two sets and make the pictures (nothing in the packages is run; the script only reads their JSON
   and SVG files, and uses Playwright's Chromium to draw them):

       npm pack @iconify-json/logos simple-icons      # then unpack each .tgz into a folder of its own
       node make-logos.js --logos <unpacked @iconify-json/logos> --si <unpacked simple-icons> --out ../src

3. Build and run the tests: `everyBrandHasItsMark` checks that every brand in the table has its picture and
   that nothing else is in the folder.

A service with no mark is not an error: the app shows the first letter of its name on a tint of its own.

## Where they come from, and whose they are

- [SVG Logos](https://github.com/gilbarbara/logos) by Gil Barbara, through `@iconify-json/logos` 1.2.21 (CC0 1.0).
- [Simple Icons](https://simpleicons.org), `simple-icons` 16.39.0 (CC0 1.0), for HubSpot, Stripe, Make, SQLite,
  Calendly, Square, QuickBooks and LM Studio.

The licences above cover the drawings. The names and marks themselves belong to their owners and are their
trademarks; the app uses them only to say which service a connection or a tool is, the way those services ask
to be named. It claims no tie to, and no endorsement by, any of them. If an owner asks for its mark to be
drawn differently or left out, take its line out of `brands.json` and run the script again.
