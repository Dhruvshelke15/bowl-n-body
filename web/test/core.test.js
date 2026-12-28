// The web app must give the same answers as DietCore. swift.json was made by the Swift code
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { test } from "node:test"
import { isSafeReply, needsCare, proposalFor } from "../src/core/assistant.js"
import { DIETS, dishHas, macrosPerServing, readData } from "../src/core/data.js"
import { floorOf, planWeek } from "../src/core/planner.js"
import { calculateTargets, calorieFloor, feetAndInches, paceOptions, suggestion, weeksLeft } from "../src/core/targets.js"
import { cookMinutes, groceryList, groceryNeeds, keepEaten, key, leftOver, savingTips, swapsFor, timersIn } from "../src/core/week.js"

const read = (path) => JSON.parse(readFileSync(new URL(path, import.meta.url)))
const recipeFile = read("../../data/recipes.json")
const data = readData(read("../../data/foods.json"), recipeFile)
const swift = process.env.SWIFT ? JSON.parse(readFileSync(process.env.SWIFT)) : read("./swift.json")

// Swift leaves out empty fields. Numbers may differ in the last digits
function same(mine, theirs, at = "") {
  if (typeof theirs === "number") return assert.ok(Math.abs(mine - theirs) < 1e-6, `${at}: ${mine} is not ${theirs}`)
  if (theirs === null || typeof theirs !== "object") return assert.equal(mine, theirs, at)
  if (Array.isArray(theirs)) assert.equal(mine.length, theirs.length, `${at} length`)
  else for (const k in mine) if (!(k in theirs)) assert.equal(mine[k], null, `${at}.${k}`)
  for (const k in theirs) same(mine[k], theirs[k], `${at}.${k}`)
}
const list = (m) => [m.cal, m.protein, m.carbs, m.fiber, m.fat]
const day = (d) => ({ meals: d.meals, macros: list(d.macros), cost: d.cost })

test("targets, paces and suggestions match Swift", () => {
  for (const [i, c] of swift.targets.entries()) {
    same(calculateTargets(c.body, c.adjustment), c.result, `targets ${i}`)
    same(weeksLeft(c.body, c.adjustment, c.body.weightKg - 2), c.left, `left ${i}`)
    same(paceOptions(c.body).map((p) => [p.pace, p.weeks, p.targets.calories]), c.paces, `paces ${i}`)
  }
  for (const [i, c] of swift.suggestions.entries()) {
    const weighIns = c.weighIns.map(([day, kg]) => ({ day, kg }))
    same(suggestion({ weighIns, today: 1000, body: c.body, adjustment: 0, lastChange: c.lastChange, dietStart: c.dietStart }), c.result, `suggestion ${i}`)
  }
})

test("weeks, swaps, groceries and assistant changes match Swift", () => {
  const locked = new Set(["0-breakfast", "0-lunch"])
  for (const [i, c] of swift.weeks.entries()) {
    const { request } = c
    const plan = planWeek(data, request, BigInt(c.seed))
    assert.equal(plan.status, c.status, `week ${i}`)
    if (c.choices) assert.deepEqual(plan.choices, c.choices)
    if (c.slots) assert.deepEqual(plan.slots, c.slots)
    if (plan.status !== "week") continue
    const { days } = plan
    same(days.map(day), c.days, `week ${i}`)
    assert.deepEqual(plan.misses, c.misses)
    const [d, slot] = c.swapRef.split("-")
    same(swapsFor(data, days, { day: Number(d), slot }, request, locked)
      .map((s) => ({ id: s.id, meal: s.meal, changed: s.changed.map(key), macros: list(s.macros) })), c.swaps, `swaps ${i}`)
    same(days.map((_, d) => cookMinutes(data, days, d)), c.cook, `cook ${i}`)
    same(day(keepEaten(data, [days[3].meals[1], days[5].meals[0]], days[0], request)), c.kept, `kept ${i}`)
    const stock = { rice_dry: { atHome: 300, bought: 0 }, banana: { atHome: 50, bought: 400 }, oil: { atHome: 100, bought: 0 } }
    same(groceryList(data, days, request.people, stock).map((l) => [l.id, l.needed, l.packs, l.costToBuy, l.costBought]), c.list, `list ${i}`)
    same(leftOver(data, stock, days.slice(0, 3), request.people, false), c.left, `left ${i}`)
    same(savingTips(data, groceryNeeds(data, days, 1), request).map((t) => [t.from, t.to]), c.tips, `tips ${i}`)
    const p = proposalFor(data, c.action, { days, locked, eatenToday: [days[0].meals[0]], request, seed: 7n })
    same(p.status === "swap" ? { status: "swap", ids: p.options.map((o) => o.id), exact: p.exact }
      : p.status === "week" ? { status: "week", days: p.plan.days.map(day), misses: p.plan.misses, request: p.request, missing: p.missing }
        : p, c.proposal, `proposal ${i}`)
  }
})

test("the shared test vectors pass", () => {
  const camel = (o) => Object.fromEntries(Object.entries(o).map(([k, v]) => [k.replace(/_(\w)/g, (_, c) => c.toUpperCase()), v]))
  for (const { input, expected } of read("../../data/test_vectors.json").cases) {
    const got = calculateTargets(camel(input))
    assert.equal(got.status, expected.status)
    if (expected.status !== "ok") continue
    const { status, note, ...numbers } = camel(expected)
    same(Object.fromEntries(Object.keys(numbers).map((k) => [k, got.targets[k]])), numbers)
  }
})

test("recipe macros match the ones in the data file", () => {
  for (const r of recipeFile.recipes) assert.ok(Math.abs(macrosPerServing(data, data.byId[r.id]).cal - r.per_serving.cal) <= 1, r.id)
})

test("no plan ever has a blocked food or goes under the floor", () => {
  const targets = { calories: 1800, proteinG: 110, fatG: 50, carbsG: 220, fiberG: 25 }
  const base = { targets, sex: "male", goalKg: 70, dislikes: ["paneer"], tools: ["stove", "microwave", "fridge", "blender"], cookMinutes: 60, monthlyBudget: null, people: 1 }
  let weeks = 0
  for (const diet of DIETS) for (const allergies of [[], ["gluten"], ["dairy"], ["soy"], ["egg", "peanut", "tree_nut"]]) {
    const request = { ...base, diet, allergies }
    const plan = planWeek(data, request, 5n)
    if (plan.status !== "week") continue
    weeks++
    const blocked = allergies.includes("gluten") ? ["gluten", "gluten_risk"] : allergies
    for (const d of plan.days) {
      assert.ok(d.macros.cal >= floorOf(request))
      for (const m of d.meals) {
        const dish = data.byId[m.recipeId]
        if (dish) assert.ok(dish.allowedDiets.includes(diet) && !dish.contains.some((t) => blocked.includes(t)))
        for (const id of [...m.sides, ...(dish?.ingredients ?? [])].map((x) => x.foodId)) {
          assert.ok(data.foods[id].allowedDiets.includes(diet) && !data.foods[id].tags.some((t) => blocked.includes(t)) && id !== "paneer", `${diet} ${id}`)
        }
      }
    }
    if (diet === "non_vegetarian" && !allergies.length) assert.ok(plan.days.some((d) => d.meals.some((m) => m.recipeId && dishHas(data.byId[m.recipeId], diet))))
  }
  assert.ok(weeks > 15)
})

test("small helpers", () => {
  assert.deepEqual(feetAndInches(182.8), [6, 0])
  assert.deepEqual(timersIn("Cook 10 to 12 minutes, then rest 30 seconds."), [600, 30])
  assert.equal(calorieFloor("female"), 1200)
  assert.throws(() => calculateTargets({ sex: "male", age: NaN, heightCm: 170, weightKg: 70, goalWeightKg: 70, goal: "maintain", activity: "light", liftDays: 0, flags: [] }))
  assert.ok(needsCare("I want to STARVE myself") && !needsCare("make dinner vegan"))
  assert.ok(!isSafeReply("Eat 900 calories") && !isSafeReply("about 1,200") && isSafeReply("Here are 3 ideas"))
})
