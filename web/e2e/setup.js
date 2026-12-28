// A small server with the same headers as the real one and a pretend assistant, so tests cost nothing and send nothing
import { existsSync, readFileSync } from "node:fs"
import { createServer } from "node:http"
import { extname } from "node:path"
import * as playwright from "playwright-core"

const dist = new URL("../dist", import.meta.url).pathname
const types = { ".html": "text/html", ".js": "text/javascript", ".css": "text/css", ".png": "image/png", ".webmanifest": "application/manifest+json" }
const headers = Object.fromEntries(readFileSync(`${dist}/_headers`, "utf8").split("/assets/*")[0].split("\n").filter((l) => l.startsWith("  "))
  .map((l) => [l.slice(2, l.indexOf(":", 2)), l.slice(l.indexOf(":", 2) + 2)]))

export const asked = []
let reply = {}
export const setReply = (r) => { reply = r }
export const server = createServer((request, response) => {
  if (request.url === "/ask") {
    let body = ""
    request.on("data", (d) => { body += d }).on("end", () => {
      asked.push(JSON.parse(body))
      response.writeHead(reply.status ?? 200, { "content-type": "application/json" }).end(JSON.stringify(reply))
    })
    return
  }
  const file = dist + (request.url === "/" ? "/index.html" : request.url.split("?")[0])
  if (!existsSync(file)) return response.writeHead(404).end()
  response.writeHead(200, { ...headers, "content-type": types[extname(file)] ?? "text/plain" }).end(readFileSync(file))
})
await new Promise((done) => server.listen(0, done))
export const url = `http://localhost:${server.address().port}/`
export const engine = process.env.BROWSER ?? "chromium"
export const browser = await playwright[engine].launch(engine === "chromium" ? { channel: "chrome" } : {})

export async function open(options = {}) {
  const context = await browser.newContext({ viewport: { width: 390, height: 844 }, locale: "en-GB", serviceWorkers: "block", ...options })
  const page = await context.newPage()
  page.errors = []
  page.on("pageerror", (e) => page.errors.push(String(e)))
  page.on("console", (m) => { if (m.type() === "error" && !/Failed to load resource/.test(m.text())) page.errors.push(m.text()) })
  page.setDefaultTimeout(10000)
  await page.goto(url)
  return page
}
export const next = (page) => page.getByRole("button", { name: /^(Next|Finish)$/ }).click()
export const title = (page, name) => page.getByRole("heading", { level: 1, name }).waitFor().catch(async (e) => {
  throw new Error(`no page called ${name}. Now at ${page.url()}: ${(await page.locator("body").innerText()).slice(0, 300)} ${page.errors}`, { cause: e.name })
})

// Fills the form. yes is a list of health questions answered with yes
export async function fill(page, { yes = [], year = "1990", sex = "Male", height = "178", weight = "85", goal = "Lose weight", goalWeight = "75", activity = "Lightly active", diet = "Non vegetarian", allergies = [], budget = "" } = {}) {
  await title(page, "Bowl n Body")
  await next(page)
  await title(page, "A few private questions")
  for (const card of await page.locator("[data-id]").all()) {
    const flag = await card.getAttribute("data-id")
    await card.getByLabel(yes.includes(flag) ? "Yes" : "No", { exact: true }).check()
  }
  await next(page)
  if (!yes.includes("eating_disorder_history")) {
    await title(page, "When were you born?")
    await page.getByLabel("Day").fill("12")
    await page.getByLabel("Month").selectOption("5")
    await page.getByLabel("Year").fill(year)
    await next(page)
    if (Number(year) > 2008 || yes.includes("pregnant") || yes.includes("breastfeeding")) return
    await title(page, "Your body and goal")
    await page.getByLabel(sex, { exact: true }).check()
    await page.getByLabel("Height, cm").fill(height)
    await page.getByLabel("Weight now").fill(weight)
    await page.getByLabel(goal).check()
    if (goal !== "Stay the same") await page.getByLabel("Goal weight").fill(goalWeight)
    await next(page)
    await title(page, "How active are you?")
    await page.getByLabel(activity).check()
    await next(page)
  }
  await title(page, "How do you eat?")
  await page.locator(`[data-id="${diet.toLowerCase().replace(" ", "_")}"]`).check()
  for (const a of allergies) await page.getByLabel(a, { exact: true }).check()
  if (budget) await page.getByLabel(/Food budget/).fill(budget)
  await next(page)
}
export const tab = (page, name) => page.getByRole("navigation").getByRole("link", { name }).click()
export const go = (page, path) => page.evaluate((p) => { location.hash = p }, `#/${path}`)
// Opens the app with a finished form and a plan
export async function ready(answers, options) {
  const page = await open(options)
  await fill(page, answers)
  await title(page, /daily targets/)
  await tab(page, "Today")
  await page.locator('[data-id="macros-0-dinner"]').waitFor()
  return page
}
export const stored = (page) => page.evaluate(() => new Promise((done) => {
  indexedDB.open("bowl-n-body").onsuccess = (e) => { e.target.result.transaction("app").objectStore("app").get("state").onsuccess = (r) => done(r.target.result) }
}))
