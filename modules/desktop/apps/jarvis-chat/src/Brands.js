.pragma library
// Made by logos/make-logos.js from logos/brands.json: change that file, not this one.
//
// Which brand a connection, an MCP server, a model or an agent's tool is, and where its
// mark is. find() takes whatever names the thing (an id like "gmail", "claude.ai Google
// Calendar", "npx -y github-mcp-server", "https://mcp.notion.com/mcp")
// and gives the brand's id, or "" when it is none of these.

const list = [
    ["gmail","Gmail",["gmail","google mail","googlemail"],[]],
    ["calendar","Google Calendar",["google calendar","googlecalendar","gcal"],[]],
    ["drive","Google Drive",["google drive","googledrive","gdrive"],[]],
    ["gdocs","Google Docs",["google docs","googledocs"],[]],
    ["gsheets","Google Sheets",["google sheets","googlesheets"],[]],
    ["meet","Google Meet",["google meet","googlemeet"],[]],
    ["analytics","Google Analytics",["google analytics","ga4"],[]],
    ["gcloud","Google Cloud",["google cloud","gcloud","gcp","bigquery"],[]],
    ["gemini","Gemini",["gemini"],[]],
    ["antigravity","Antigravity",["antigravity","agy"],[]],
    ["slack","Slack",["slack"],[]],
    ["github","GitHub",["github","gh"],[]],
    ["gitlab","GitLab",["gitlab"],[]],
    ["bitbucket","Bitbucket",["bitbucket"],[]],
    ["vercel","Vercel",["vercel"],["vercel-mcp"]],
    ["supabase","Supabase",["supabase"],[]],
    ["notion","Notion",["notion"],[]],
    ["hubspot","HubSpot",["hubspot"],[]],
    ["apolloio","Apollo.io",["apollo io","apolloio"],[],true],
    ["instantly","Instantly",["instantly"],[]],
    ["heyreach","HeyReach",["heyreach","hey reach"],[],true],
    ["clay","Clay",["clay"],[]],
    ["stripe","Stripe",["stripe"],[]],
    ["discord","Discord",["discord"],[]],
    ["linear","Linear",["linear"],[]],
    ["asana","Asana",["asana"],[]],
    ["jira","Jira",["jira"],[]],
    ["confluence","Confluence",["confluence"],[]],
    ["atlassian","Atlassian",["atlassian"],[]],
    ["figma","Figma",["figma"],[]],
    ["zapier","Zapier",["zapier"],[]],
    ["make","Make",["make com","integromat"],[]],
    ["n8n","n8n",["n8n"],[]],
    ["intercom","Intercom",["intercom"],[]],
    ["zendesk","Zendesk",["zendesk"],[]],
    ["sentry","Sentry",["sentry"],[]],
    ["posthog","PostHog",["posthog"],[]],
    ["cloudflare","Cloudflare",["cloudflare"],[]],
    ["airtable","Airtable",["airtable"],[]],
    ["postgres","PostgreSQL",["postgres","postgresql","psql"],[]],
    ["mysql","MySQL",["mysql"],[]],
    ["sqlite","SQLite",["sqlite"],[]],
    ["mongodb","MongoDB",["mongodb","mongo"],[]],
    ["redis","Redis",["redis"],[]],
    ["firebase","Firebase",["firebase"],[]],
    ["docker","Docker",["docker"],[]],
    ["aws","AWS",["aws","amazon web services"],[]],
    ["azure","Azure",["azure"],[]],
    ["onedrive","OneDrive",["onedrive"],[]],
    ["teams","Microsoft Teams",["microsoft teams","msteams","teams"],[]],
    ["microsoft","Microsoft",["microsoft","outlook","office 365","ms365","sharepoint"],[]],
    ["playwright","Playwright",["playwright"],[]],
    ["puppeteer","Puppeteer",["puppeteer"],[]],
    ["chrome","Chrome",["chrome","chromium"],[]],
    ["brave","Brave",["brave"],[]],
    ["dropbox","Dropbox",["dropbox"],[]],
    ["trello","Trello",["trello"],[]],
    ["clickup","ClickUp",["clickup"],[]],
    ["monday","monday.com",["monday com","monday"],[]],
    ["typeform","Typeform",["typeform"],[]],
    ["calendly","Calendly",["calendly"],[]],
    ["shopify","Shopify",["shopify"],[]],
    ["paypal","PayPal",["paypal"],[]],
    ["square","Square",["squareup","square"],[]],
    ["xero","Xero",["xero"],[]],
    ["quickbooks","QuickBooks",["quickbooks"],[]],
    ["salesforce","Salesforce",["salesforce"],[]],
    ["mailchimp","Mailchimp",["mailchimp"],[]],
    ["sendgrid","SendGrid",["sendgrid"],[]],
    ["resend","Resend",["resend"],[]],
    ["twilio","Twilio",["twilio"],[]],
    ["telegram","Telegram",["telegram"],[]],
    ["whatsapp","WhatsApp",["whatsapp"],[]],
    ["zoom","Zoom",["zoom"],[]],
    ["youtube","YouTube",["youtube"],[]],
    ["linkedin","LinkedIn",["linkedin"],[]],
    ["x","X",["twitter","x com"],[]],
    ["meta","Meta",["meta","facebook","instagram"],[]],
    ["openai","ChatGPT",["openai","chatgpt","codex","gpt"],["codex"]],
    ["claude","Claude",["claude","anthropic"],["meetings"]],
    ["ollama","Ollama",["ollama"],[]],
    ["lmstudio","LM Studio",["lm studio","lmstudio"],[]],
    ["openrouter","OpenRouter",["openrouter"],[]],
    ["grok","Grok",["grok","xai","x ai"],["xai"]],
    ["groq","Groq",["groq"],[]],
    ["mistral","Mistral",["mistral"],[]],
    ["deepseek","DeepSeek",["deepseek"],[]],
    ["perplexity","Perplexity",["perplexity"],[]],
    ["huggingface","Hugging Face",["hugging face","huggingface"],[]],
    ["elevenlabs","ElevenLabs",["elevenlabs"],[]],
    ["cursor","Cursor",["cursor"],[]],
    ["google","Google",["google"],[]]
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
    return String(text || "").toLowerCase().replace(/[_\-.\/:@]+/g, " ").replace(/\s+/g, " ").trim()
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
    return byWords(String(target || "").replace(/https?:\/\/([^\/\s]+)\S*/g, "$1").replace(/(^|[\s"'=])[~\/.][^\s]*/g, " "))
}

function has(id) { return byId[id] !== undefined }
function name(id) { return byId[id] ? byId[id][1] : "" }
function source(id) { return byId[id] ? "qrc:/logos/" + id + ".png" : "" }
// A mark that is a whole app icon, with a ground of its own: it fills its tile.
function fills(id) { return byId[id] !== undefined && byId[id][4] === true }
function ids() { return list.map(function (row) { return row[0] }) }
