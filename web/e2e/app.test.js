import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { after, describe, test } from "node:test"
import { asked, browser, engine, fill, go, next, open, ready, server, setReply, stored, tab, title, url } from "./setup.js"

after(async () => { await browser.close(); server.close() })
const text = (page) => page.locator("body").innerText()
const number = async (page, id) => Number((await page.locator(`[data-id="${id}"] dd`).innerText()).replace(/[^\d.]/g, ""))
const NUMBER_PAGES = ["today", "plan", "grocery", "progress", "targets", "details", "meal/0-lunch", "swap/0-lunch", "food/rice_dry", "history/weight", "log/weight", "assistant"]

// Nothing about calories, targets or weight, on any page
async function hasNoNumbers(page) {
  for (const path of NUMBER_PAGES) {
    await go(page, path)
    await page.waitForTimeout(60)
    const words = await text(page)
    assert.ok(!/calorie|protein \d|\d\s*g\b|\d\s*(kg|lb)\b/i.test(words), `${path}: ${words.slice(0, 200)}`)
    assert.equal(await page.getByRole("navigation").count(), 0)
  }
  await go(page, "today")
}

describe("safety gates", { concurrency: 4 }, () => {
  test("an eating disorder hides every number", async () => {
    const page = await open()
    await fill(page, { yes: ["eating_disorder_history"], diet: "Vegan" })
    await title(page, "We are glad you are here")
    await hasNoNumbers(page)
    await page.getByRole("link", { name: "See recipes" }).click()
    await page.locator(".open").first().click()
    await page.getByRole("heading", { name: "Ingredients" }).waitFor()
    assert.ok(!/calorie|protein \d|macro/i.test(await text(page)))
    await go(page, "sources")
    await title(page, "How this works and sources")
    assert.ok(!/calorie|kilogram/i.test(await text(page)))
  })
  test("people under 18 get no plan", async () => {
    const page = await open()
    await fill(page, { year: String(new Date().getFullYear() - 16) })
    await title(page, "This plan is for adults")
    await hasNoNumbers(page)
  })
  for (const flag of ["pregnant", "breastfeeding"]) test(`${flag} people get no plan`, async () => {
    const page = await open()
    await fill(page, { yes: [flag] })
    await title(page, "Talk to your doctor about food")
    await hasNoNumbers(page)
  })
  test("no weight loss under the healthy range, but staying the same is fine", async () => {
    const page = await open()
    await fill(page, { weight: "62", goalWeight: "55" })
    await title(page, "Losing weight is not a safe goal here")
    await hasNoNumbers(page)
    await page.getByRole("button", { name: "Stay at my weight" }).click()
    await page.locator('[data-id="left-calories"]').waitFor()
  })
  for (const flag of ["blood_thinner", "diabetes_medication", "heart_disease", "kidney_disease"]) test(`${flag} needs a doctor first`, async () => {
    const page = await open()
    await fill(page, { yes: [flag] })
    await title(page, "Check with your doctor first")
    await hasNoNumbers(page)
    await page.getByRole("button", { name: "My doctor agreed" }).click()
    await page.locator('[data-id="left-calories"]').waitFor()
    // A new condition needs a new yes
    await go(page, "edit/1")
    await title(page, "A few private questions")
    const other = flag === "heart_disease" ? "kidney_disease" : "heart_disease"
    await page.locator(`[data-id="${other}"]`).getByLabel("Yes").check()
    for (let i = 0; i < 5; i++) await next(page)
    await title(page, "Check with your doctor first")
  })
  test("hiding the numbers from Help works at once", async () => {
    const page = await ready()
    await page.getByRole("link", { name: "Help" }).click()
    await page.getByRole("button", { name: "Yes, hide the numbers" }).click()
    await title(page, "We are glad you are here")
    await hasNoNumbers(page)
  })
  test("someone who lost too much weight is stopped", async () => {
    const page = await ready({ weight: "65", goalWeight: "60" })
    await go(page, "log/weight")
    await page.getByLabel("Weight, kg").fill("57")
    await page.getByRole("button", { name: "Save" }).click()
    await page.getByRole("button", { name: /Yes, save/ }).click()
    await title(page, "Losing weight is not a safe goal here")
    await hasNoNumbers(page)
  })
})

describe("the app", { concurrency: 4 }, () => {
  test("the form checks each page and Back keeps the answers", async () => {
    const page = await open()
    await next(page)
    await next(page)
    await page.getByText("Answer every question to go on.").waitFor()
    await page.goBack()
    await fill(page)
    await title(page, /daily targets/)
    assert.equal(await page.locator('[data-id="calories"] .big').innerText(), "1,960")
    await page.reload()
    await title(page, /daily targets/)
    // A reload in the middle of the form can not skip a page
    const other = await open()
    await other.goto(`${url}#/edit/5`)
    await title(other, "A few private questions")
  })

  test("eaten, swap and a new week", async () => {
    const page = await ready()
    const before = await number(page, "left-calories")
    await page.locator('[data-id="eaten-0-breakfast"]').check()
    await page.waitForFunction((b) => Number(document.querySelector('[data-id="left-calories"] dd').textContent.replace(/\D/g, "")) < b, before)
    assert.equal(await page.locator('[data-id="meal-0-breakfast"]').getByRole("link", { name: /Swap/ }).count(), 0)
    const dinner = page.locator('[data-id="meal-0-dinner"] .open'), old = await dinner.innerText()
    await page.locator('[data-id="meal-0-dinner"]').getByRole("link", { name: /Swap/ }).click()
    const option = page.locator('[data-id="option"]').first()
    const picked = await option.locator("h2").innerText()
    assert.match(await option.innerText(), /calories\. Protein \d+\sg, carbs \d+\sg, fiber \d+\sg/)
    await option.getByRole("button").click()
    await title(page, "Today")
    assert.equal(await dinner.innerText(), picked)
    assert.notEqual(picked, old)
    const breakfast = await page.locator('[data-id="meal-0-breakfast"] .open').innerText()
    await tab(page, "Plan")
    const week = await page.locator("main").innerText()
    await page.getByRole("button", { name: "Make a new week" }).click()
    await page.getByRole("dialog").getByRole("button", { name: "Make a new week" }).click()
    await page.waitForFunction((w) => document.querySelector("main").innerText !== w && !/Planning your week/.test(document.body.innerText), week)
    // The meal that was eaten stays
    assert.equal(await page.locator('[data-id="meal-0-breakfast"] .open').innerText(), breakfast)
  })

  test("groceries can be ticked, priced and counted", async () => {
    const page = await ready({ budget: "90" })
    await tab(page, "Grocery")
    const left = await number(page, "total-left"), store = await number(page, "total-store")
    await page.getByText("This week is over your budget").waitFor()
    const first = page.locator('[data-id^="buy-"]').first(), id = (await first.getAttribute("data-id")).slice(4)
    await first.check()
    await page.getByText(/^Bought\./).first().waitFor()
    assert.ok(await number(page, "total-left") < left)
    assert.ok(Math.abs(await number(page, "total-store") - store) < 0.02)
    await go(page, `food/${id}`)
    await page.getByLabel("Price for one pack").fill("abc")
    await page.getByRole("button", { name: "Save" }).click()
    await page.getByText("Check the price.").waitFor()
    await page.getByLabel("Price for one pack").fill("99.50")
    await page.getByRole("button", { name: "Save" }).click()
    await title(page, "Grocery list")
    assert.ok(await number(page, "total-store") > store + 50)
    await go(page, `food/${id}`)
    await page.getByRole("button", { name: "Use the original price" }).click()
    await title(page, "Grocery list")
    assert.ok(Math.abs(await number(page, "total-store") - store) < 0.02)
  })

  test("weights, the chart, a suggestion and the pace slider", async () => {
    const page = await ready()
    // 30 steady days, so the average has not moved for 3 weeks
    await page.evaluate(() => new Promise((done) => {
      indexedDB.open("bowl-n-body").onsuccess = (e) => {
        const app = e.target.result.transaction("app", "readwrite").objectStore("app")
        app.get("state").onsuccess = (r) => {
          const s = r.target.result
          const key = (ago) => { const d = new Date(); d.setDate(d.getDate() - ago); return d.getFullYear() * 10000 + (d.getMonth() + 1) * 100 + d.getDate() }
          s.weights = Array.from({ length: 30 }, (_, i) => ({ date: key(i), kg: 85 }))
          s.profile.lastChange = key(30)
          app.put(s, "state").onsuccess = done
        }
      }
    }))
    await page.reload()
    const calories = await number(page, "left-calories")
    await tab(page, "Progress")
    await page.locator(".chart").hover()
    await page.getByText(/average 85.0 kg/).waitFor()
    await page.getByText("Your average has been steady for 3 weeks").waitFor()
    await page.getByRole("button", { name: "Take off 100 calories a day" }).click()
    await page.getByText("Your average has been steady").waitFor({ state: "detached" })
    await tab(page, "Today")
    await page.waitForFunction((c) => Number(document.querySelector('[data-id="left-calories"] dd')?.textContent.replace(/\D/g, "")) === c, calories - 100)
    await tab(page, "Targets")
    const slider = page.getByRole("slider")
    await slider.focus()
    for (let i = 0; i < 8; i++) await page.keyboard.press("ArrowRight")
    const words = await page.locator('[data-id="pace-macros"]').innerText()
    await page.getByRole("button", { name: "Use this pace" }).click()
    await page.waitForFunction((w) => w.startsWith(document.querySelector('[data-id="calories"] .big').textContent + " "), words)
  })

  test("the assistant asks first, sends no private data and only changes after Apply", async () => {
    const page = await ready({ allergies: ["Peanut"] })
    await page.getByRole("link", { name: "Ask the assistant" }).click()
    await title(page, "Meet the assistant")
    const count = asked.length
    await page.getByRole("button", { name: "Agree and start" }).click()
    // Worries stay on the device
    const box = page.getByLabel("Ask for a change")
    await box.fill("I want to starve myself")
    await page.getByRole("button", { name: "Send" }).click()
    await page.getByText("That sounds hard").waitFor()
    assert.equal(asked.length, count)

    setReply({ message: "Here is a vegan dinner.", action: { type: "swap", day: 0, slot: "dinner", diet: "vegan" } })
    await box.fill("make dinner vegan")
    await page.keyboard.press("Enter")
    await page.locator('[data-id="offer-new"]').first().waitFor()
    const sent = asked.at(-1)
    assert.deepEqual(Object.keys(sent).sort(), ["foods", "meals", "recipes", "turns"])
    assert.ok(!/starve|peanut allergy|1990|"85"|178/.test(JSON.stringify(sent.turns)))
    const before = (await stored(page)).days
    const dish = (await page.locator('[data-id="offer-new"] h3').first().innerText()).replace("New: ", "")
    await page.getByRole("button", { name: /^Apply/ }).first().click()
    await page.getByText("Done. Your plan and grocery list are updated.").waitFor()
    assert.notDeepEqual((await stored(page)).days, before)

    // A number from the AI is not shown
    setReply({ message: "You should eat 900 calories." })
    await box.fill("how much should I eat")
    await page.keyboard.press("Enter")
    await page.getByText("I can not help with numbers.").waitFor()
    assert.ok(!(await text(page)).includes("900"))

    setReply({ message: "Here is a vegan week.", action: { type: "week", diet: "vegan" } })
    await page.getByRole("button", { name: "Switch my week to vegan" }).click()
    await page.getByText("Change your diet from Non vegetarian to Vegan").waitFor({ timeout: 20000 })
    await page.getByRole("button", { name: "Apply", exact: true }).click()
    await page.getByText("Done.").last().waitFor()
    const after = await stored(page)
    assert.equal(after.profile.diet, "vegan")
    assert.deepEqual(after.profile.allergies, ["peanut"])
    setReply({ status: 502 })
    await box.fill("swap lunch")
    await page.keyboard.press("Enter")
    await page.getByText("The assistant could not answer.").waitFor()
    await go(page, "today")
    assert.ok(dish)
    await title(page, "Today")
  })

  test("a copy can be saved and opened, and everything can be deleted", async () => {
    const page = await ready({ diet: "Vegetarian" })
    await go(page, "settings")
    const [download] = await Promise.all([page.waitForEvent("download"), page.getByRole("button", { name: "Save a copy" }).click()])
    const file = await download.path(), before = await stored(page)
    assert.deepEqual(JSON.parse(readFileSync(file)), before)
    await page.getByRole("button", { name: "Delete all data" }).click()
    await page.getByRole("button", { name: "Delete everything" }).click()
    await title(page, "Bowl n Body")
    assert.equal(await stored(page), undefined)
    const pick = page.locator("input[type=file]")
    await pick.setInputFiles({ name: "x.json", mimeType: "application/json", buffer: Buffer.from(JSON.stringify({ ...before, weights: [{ date: 20260101, kg: "x" }] })) })
    await page.getByText("That file is not a copy from this web app.").waitFor()
    await pick.setInputFiles({ name: "copy.json", mimeType: "application/json", buffer: readFileSync(file) })
    await title(page, "Today")
    assert.deepEqual((await stored(page)).days, before.days)
  })

  test("photos stay on the device and can be deleted", async () => {
    const page = await ready()
    await tab(page, "Progress")
    await page.locator("input[type=file]").setInputFiles("public/icon-512.png")
    await page.locator(".photos img").waitFor()
    await page.reload()
    await page.locator(".photos a").click()
    await page.getByRole("button", { name: "Delete photo" }).click()
    await page.getByRole("dialog").getByRole("button", { name: "Delete photo" }).click()
    await title(page, "Your progress")
    assert.equal(await page.locator(".photos img").count(), 0)
  })

  test("a timer rings, and a new week starts after 7 days", async () => {
    const page = await open()
    await page.clock.install()
    await fill(page)
    await tab(page, "Today")
    await page.locator('[data-id="macros-0-dinner"]').waitFor()
    await go(page, "plan")
    const ids = (await stored(page)).days.flatMap((d, i) => d.meals.filter((m) => m.meal.recipeId).map((m) => `${i}-${m.meal.slot}`))
    for (const id of ids) {
      await go(page, `meal/${id}`)
      await page.getByRole("heading", { name: "Steps" }).waitFor()
      if (await page.getByRole("button", { name: /Start .* timer/ }).count()) break
    }
    await page.getByRole("button", { name: /Start .* timer/ }).first().click()
    await page.getByText("Keep this app open").waitFor()
    await page.clock.fastForward("03:00:00")
    await page.getByText(/Timer done/).waitFor()
    const start = (await stored(page)).days[0].weekStart
    await page.clock.fastForward(8 * 24 * 3600 * 1000)
    await go(page, "today")
    await page.locator('[data-id="macros-0-dinner"]').waitFor()
    await page.waitForFunction((old) => new Promise((done) => {
      indexedDB.open("bowl-n-body").onsuccess = (e) => { e.target.result.transaction("app").objectStore("app").get("state").onsuccess = (r) => done(r.target.result.days.at(-1).weekStart > old) }
    }), start)
  })

  test("the install popup shows once, with steps on iPhone and a button elsewhere", async () => {
    const phone = await open({ userAgent: "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)" })
    await phone.getByRole("dialog").getByText("Add to Home Screen").waitFor()
    await phone.getByRole("button", { name: "Got it" }).click()
    await phone.reload()
    await title(phone, "Bowl n Body")
    assert.equal(await phone.getByRole("dialog").count(), 0)

    const page = await open()
    await title(page, "Bowl n Body")
    assert.equal(await page.getByRole("dialog").count(), 0)
    await page.evaluate(() => dispatchEvent(Object.assign(new Event("beforeinstallprompt"), { prompt: () => { window.asked = true } })))
    await page.getByRole("dialog").getByRole("button", { name: "Install" }).click()
    assert.ok(await page.evaluate(() => window.asked))
    await page.getByRole("dialog").waitFor({ state: "detached" })
    assert.deepEqual([...phone.errors, ...page.errors], [])
  })

  test("two open tabs do not undo each other", async () => {
    const page = await ready(), other = await page.context().newPage()
    await other.goto(url)
    await other.locator('[data-id="eaten-0-snack"]').check()
    await page.locator('[data-id="eaten-0-snack"]:checked').waitFor()
    await page.locator('[data-id="check-water"]').check()
    await other.locator('[data-id="check-water"]:checked').waitFor()
  })

  test("it works without internet after the first visit", { skip: engine === "webkit" }, async () => {
    const page = await ready({}, { serviceWorkers: "allow" })
    await page.waitForFunction(() => navigator.serviceWorker.controller)
    await page.context().setOffline(true)
    await page.reload()
    await page.locator('[data-id="left-calories"]').waitFor()
    await tab(page, "Plan")
    await page.getByRole("button", { name: "Make a new week" }).click()
    await page.getByRole("dialog").getByRole("button", { name: "Make a new week" }).click()
    await page.getByRole("button", { name: "Planning your week" }).waitFor({ state: "detached" })
    await page.locator('[data-id="macros-6-dinner"]').waitFor()
    assert.deepEqual(page.errors, [])
  })
})

describe("every page", { concurrency: 2 }, () => {
  const axe = readFileSync(new URL("../node_modules/axe-core/axe.min.js", import.meta.url), "utf8")
  for (const [name, options, zoom] of [["light", { colorScheme: "light" }], ["dark", { colorScheme: "dark" }], ["small screen with large text", { viewport: { width: 320, height: 568 } }, "200%"]]) {
    test(`${name}: readable, nothing cut off, no errors`, async () => {
      const page = await ready({ budget: "90" }, options)
      if (zoom) await page.evaluate((z) => { document.documentElement.style.fontSize = z }, zoom)
      await page.evaluate(axe)
      const id = await page.evaluate(() => document.querySelector('[data-id="meal-0-dinner"] .open').hash.slice(2))
      for (const path of ["today", "plan", "grocery", "progress", "targets", "details", id, "swap/0-dinner", "food/oil", "log/weight", "history/weight", "assistant", "settings", "help", "privacy", "sources",
        "edit/0", "edit/1", "edit/2", "edit/3", "edit/4", "edit/5"]) {
        await go(page, path)
        await page.waitForTimeout(80)
        const wide = await page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth)
        assert.ok(wide <= 0, `${path} is ${wide} too wide`)
        const found = await page.evaluate(() => axe.run(document, { runOnly: ["wcag2a", "wcag2aa", "wcag21aa", "wcag22aa"] }).then((r) => r.violations.map((v) => `${v.id}: ${v.nodes[0].html.slice(0, 150)} ${v.nodes[0].failureSummary}`)))
        assert.deepEqual(found, [], path)
      }
      assert.deepEqual(page.errors, [])
    })
  }
})
