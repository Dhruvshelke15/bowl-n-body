import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { test } from "node:test"
import { readData } from "../src/core/data.js"
import * as Day from "../src/day.js"
import { applySuggestion, averageKg, draftOf, logWeight, number, problemOn, readCopy, requestOf, resultOf, saveDraft, stepsOf, suggestionOf, switchUnits } from "../src/person.js"
import { planWeek } from "../src/core/planner.js"
import { applySwap, questionFor, replaceWeek, setEaten, weekOf } from "../src/plan.js"
import { swapsFor } from "../src/core/week.js"

const read = (name) => JSON.parse(readFileSync(new URL(`../../data/${name}`, import.meta.url)))
const data = readData(read("foods.json"), read("recipes.json"))
const today = 20261228
const blank = () => ({ version: 1, profile: null, weights: [], waists: [], days: [], checks: [], groceries: [], prices: [], units: { pounds: false, inches: false } })
const no = Object.fromEntries(["eating_disorder_history", "pregnant", "breastfeeding", "diabetes_medication", "kidney_disease", "heart_disease", "blood_thinner"].map((f) => [f, false]))
const typed = (more) => ({ ...draftOf(blank()), answers: no, day: "12", month: "5", year: "1990", sex: "male", height: "178", weight: "85", goal: "lose", goalWeight: "75", activity: "light", diet: "vegetarian", ...more })
const person = (more) => { const s = blank(); saveDraft(s, typed(more), today); return s }
function planned(more) {
  const s = person(more), request = requestOf(s.profile, resultOf(s, today).targets)
  replaceWeek(s, data, planWeek(data, request, 3n), request, today)
  return [s, request]
}

test("days", () => {
  assert.equal(Day.adding(1, 20261231), 20270101)
  assert.equal(Day.adding(-1, 20280301), 20280229)
  assert.equal(Day.monday(20261227), 20261221)
  assert.equal(Day.monday(20261228), 20261228)
  assert.equal(Day.count(20270101) - Day.count(20261225), 7)
  assert.equal(Day.age(20081229, today), 17)
  assert.equal(Day.age(20081228, today), 18)
  assert.ok(!Day.isReal(20260230) && !Day.isReal(NaN))
})

test("typed numbers and units", () => {
  assert.deepEqual(["70.5", "70,5", "1,200", " 80 ", "", "abc", "-5", "1e3", "7.5.1"].map(number), [70.5, 70.5, 1200, 80, null, null, null, null, null])
  const us = switchUnits(typed({ waist: "90" }), { pounds: true, inches: true })
  assert.deepEqual([us.weight, us.goalWeight, us.height, us.inches, us.waist], ["187.4", "165.3", "5", "10.1", "35.4"])
})

test("the form stops early for gates and finds mistakes", () => {
  assert.deepEqual(stepsOf(typed({ answers: { eating_disorder_history: true } }), today), ["welcome", "health", "food"])
  assert.deepEqual(stepsOf(typed({ year: "2010" }), today), ["welcome", "health", "birthDate"])
  for (const [part, step] of [[{ answers: {} }, "health"], [{ day: "31", month: "2" }, "birthDate"], [{ year: "90" }, "birthDate"], [{ weight: "8.5" }, "body"],
    [{ goalWeight: "90" }, "body"], [{ height: "" }, "body"], [{ activity: null }, "activity"], [{ diet: null }, "food"], [{ budget: "x" }, "food"]]) {
    assert.ok(problemOn(step, typed(part), today), JSON.stringify(part))
    assert.throws(() => saveDraft(blank(), typed(part), today))
  }
})

test("saving the same answers again keeps earlier changes, and new ones start fresh", () => {
  const s = person()
  Object.assign(s.profile, { adjustment: -100, pace: 300 })
  saveDraft(s, draftOf(s), today)
  assert.deepEqual([s.profile.adjustment, s.profile.pace, s.weights.length], [-100, 300, 1])
  saveDraft(s, { ...draftOf(s), goalWeight: "72" }, today)
  assert.deepEqual([s.profile.adjustment, s.profile.pace], [0, 300])
  saveDraft(s, { ...draftOf(s), goal: "maintain" }, today)
  assert.deepEqual([s.profile.pace, s.profile.dietStart], [null, null])
})

test("a week off gives maintenance and ends by itself", () => {
  const s = person()
  s.profile.dietStart = Day.adding(-70, today)
  s.profile.lastChange = Day.adding(-10, today)
  for (let i = 0; i < 5; i++) logWeight(s, Day.adding(-i, today), 84)
  const tip = suggestionOf(s, today)
  assert.equal(tip.type, "diet_break")
  applySuggestion(s.profile, tip, averageKg(s.weights), today)
  const now = resultOf(s, today).targets
  assert.ok(Math.abs(now.calories - now.tdee) <= 5)
  assert.ok(resultOf(s, Day.adding(7, today)).targets.calories < now.calories)
})

test("a plan is replaced when it does not fit the answers any more", () => {
  const [s, request] = planned()
  assert.ok(weekOf(s, request, today, data))
  assert.equal(weekOf(s, { ...request, diet: "vegan" }, today, data), null)
  assert.equal(weekOf(s, request, Day.adding(7, today), data), null)
  // A food that is blocked after an update is not shown, unless it was already eaten
  s.days[0].meals[3].meal = { slot: "dinner", recipeId: data.recipes.find((r) => r.contains.includes("meat") && r.slots.includes("dinner")).id, servings: 1, sides: [], batch: null }
  assert.equal(weekOf(s, request, today, data), null)
  setEaten(s, today, "dinner", true)
  assert.ok(weekOf(s, request, today, data))
})

test("a swap changes the plan only when the plan is still the same", () => {
  const [s, request] = planned(), week = weekOf(s, request, today, data)
  const option = swapsFor(data, week.days, { day: 0, slot: "dinner" }, request, week.locked)[0]
  const other = structuredClone(s)
  setEaten(other, today, "snack", true)
  assert.throws(() => applySwap(other, week, option))
  applySwap(s, week, option)
  assert.equal(s.days[0].meals[3].meal.recipeId, option.meal.recipeId)
})

test("the assistant only gets the listed fields", () => {
  const [s, request] = planned({ name: "Zed", allergies: ["peanut"], dislikes: ["paneer"] })
  const sent = questionFor([{ fromUser: true, text: "hi" }], weekOf(s, request, today, data))
  assert.deepEqual(Object.keys(sent), ["turns", "meals", "recipes", "foods"])
  assert.deepEqual(Object.keys(sent.meals[0]), ["day", "dayName", "slot", "title", "canChange"])
  assert.equal(sent.foods.length, Object.keys(data.foods).length)
  assert.ok(!/Zed|1990|dislikes|allerg/.test(JSON.stringify(sent)))
})

test("a copy opens the same, and a damaged one is refused", () => {
  const [s] = planned()
  s.checks = [`${today}:water`]
  const copy = readCopy(JSON.stringify(s), data, today)
  assert.deepEqual(copy, { ...s, profile: { ...s.profile, assistantAllowed: false } })
  const broken = [(x) => { x.version = 2 }, (x) => { x.profile.birthDate = 19900231 }, (x) => { x.profile.sex = "x" }, (x) => { x.profile.flags = ["x"] }, (x) => { delete x.profile.flags },
    (x) => { x.weights[0].kg = "85" }, (x) => { x.weights.push(x.weights[0]) }, (x) => { x.weights[0].date = 20270101 }, (x) => { x.days[0].meals.pop() }, (x) => { x.days[0].meals[0].meal.recipeId = "constructor" },
    (x) => { x.days[0].meals[0].meal.servings = 1e9 }, (x) => { x.prices = [{ foodId: "oil", packG: 0, usd: 1 }] }, (x) => { x.groceries = [{ foodId: "__proto__", weekStart: today, atHome: 1, bought: 0 }] }]
  for (const [i, change] of broken.entries()) {
    const x = structuredClone(s)
    change(x)
    assert.throws(() => readCopy(JSON.stringify(x), data, today), undefined, `case ${i}`)
  }
  for (const text of ["", "null", "[]", "{}"]) assert.throws(() => readCopy(text, data, today))
})

test("watch calories are used in place of the activity level", () => {
  const target = (more) => resultOf(person(more), today).targets
  // The same for every activity level, and more for a busier watch
  assert.equal(target({ activity: "moderate", watchCalories: "500" }).tdee, target({ activity: "light", watchCalories: "500" }).tdee)
  assert.ok(target({ watchCalories: "800" }).tdee > target({ watchCalories: "500" }).tdee)
  assert.equal(target({ watchCalories: "0" }).tdee, target().tdee)
  assert.ok(problemOn("activity", typed({ watchCalories: "4000" }), today))
})
