// The person's answers: the form, what they lead to, and changes after a suggestion.
// No screen code here, so it can be tested alone. The rules follow Draft.swift and Models.swift
import * as Day from "./day.js"
import { DIETS } from "./core/data.js"
import {
  calculateTargets, CLINICAL, cmFromFeet, earlyGate, feetAndInches, goalFits, kgFromPounds, LIMITS, poundsFromKg, suggestion, weekAverage, within,
} from "./core/targets.js"

export const HEALTH = [
  ["eating_disorder_history", "Have you ever had an eating disorder, or do you have one now?", "Numbers can make this harder. If yes, we hide all of them."],
  ["pregnant", "Are you pregnant?", "Pregnancy changes what your body needs."],
  ["breastfeeding", "Are you breastfeeding?", "Making milk takes extra energy."],
  ["diabetes_medication", "Do you take insulin or diabetes medicine?", "Eating differently can change your blood sugar."],
  ["kidney_disease", "Do you have kidney disease?", "The right amount of protein may be different for you."],
  ["heart_disease", "Do you have heart disease?", "Your doctor may want you to limit some foods."],
  ["blood_thinner", "Do you take blood thinners?", "Some foods, like leafy greens, can affect them."],
]
export const DIET_NAMES = {
  non_vegetarian: ["Non vegetarian", "Everything"],
  eggetarian: ["Eggetarian", "No meat or fish"],
  vegetarian: ["Vegetarian", "No meat, fish or eggs"],
  vegan: ["Vegan", "No meat, fish, eggs, dairy or honey"],
  jain: ["Jain", "No meat, fish, eggs, honey, roots, onion or garlic"],
}
export const ACTIVITY = {
  sedentary: ["Mostly sitting", "Desk job, little exercise"],
  light: ["Lightly active", "Exercise 1 to 3 days a week"],
  moderate: ["Active", "Exercise 4 to 5 days a week"],
  hard: ["Very active", "Hard exercise 6 to 7 days, or on your feet all day"],
}
export const ALLERGIES = { dairy: "Dairy", egg: "Egg", fish: "Fish", gluten: "Gluten", peanut: "Peanut", tree_nut: "Tree nuts", soy: "Soy", coconut: "Coconut" }
export const TOOLS = { stove: "Stove", oven: "Oven", microwave: "Microwave", air_fryer: "Air fryer", pressure_cooker: "Pressure cooker", blender: "Blender", fridge: "Fridge" }

// MARK: Units and typed numbers

export function defaultUnits(language = globalThis.navigator?.language ?? "") {
  const us = /-(US|LR|MM)\b/i.test(language)
  return { pounds: us, inches: us }
}
// Null when it is not a number. Takes 70.5, 70,5 and 1,200
export function number(text) {
  const t = String(text).trim()
  if (/^\d{1,3}(,\d{3})+(\.\d+)?$/.test(t)) return Number(t.replaceAll(",", ""))
  return /^(\d+([.,]\d*)?|[.,]\d+)$/.test(t) ? Number(t.replace(",", ".")) : null
}
const show = (x) => (x == null ? "" : String(Math.round(x * 10) / 10))
const map = (x, f) => (x == null ? null : f(x))
export const weightIn = (kg, units) => (units.pounds ? poundsFromKg(kg) : kg)
export const waistIn = (cm, units) => (units.inches ? cm / 2.54 : cm)
export const kgTyped = (text, units) => map(number(text), (x) => (units.pounds ? kgFromPounds(x) : x))
export const cmTyped = (text, units) => map(number(text), (x) => (units.inches ? x * 2.54 : x))

// MARK: Weights

export const byNewest = (list) => [...list].sort((a, b) => b.date - a.date)
export const latest = (weights) => byNewest(weights)[0]
const weighIns = (weights) => weights.map((w) => ({ day: Day.count(w.date), kg: w.kg }))
// The average of the 7 days up to the last weigh in
export const averageKg = (weights) => (weights.length ? weekAverage(weighIns(weights), Day.count(latest(weights).date)) : null)
export const averageOn = (weights, date) => weekAverage(weighIns(weights), Day.count(date))

// One entry a day. A second one replaces the first
export function logWeight(state, date, kg) {
  // Lock the weight behind the targets before new weights arrive
  if (state.profile && state.profile.targetKg == null) state.profile.targetKg = latest(state.weights)?.kg ?? null
  state.weights = [...state.weights.filter((w) => w.date !== date), { date, kg }]
}
export function logWaist(state, date, cm) { state.waists = [...state.waists.filter((w) => w.date !== date), { date, cm }] }

// MARK: Results

export const onBreak = (p, today) => p.breakUntil != null && today < p.breakUntil

export function bodyOf(p, kg, today) {
  if ([p.birthDate, p.sex, p.heightCm, p.goalKg, p.goal, p.activity, p.diet].some((x) => x == null)) return null
  return { sex: p.sex, age: Day.age(p.birthDate, today), heightCm: p.heightCm, weightKg: kg, goalWeightKg: p.goalKg, goal: onBreak(p, today) ? "maintain" : p.goal,
    activity: p.activity, liftDays: p.liftDays, flags: p.flags, pace: p.pace, buffer: p.usesBuffer ? 150 : null, watchCalories: p.watchCalories }
}

// Null means the form is not finished
export function resultOf({ profile: p, weights }, today) {
  if (!p) return null
  const early = earlyGate(p.flags, p.birthDate == null ? null : Day.age(p.birthDate, today))
  if (early) return early
  const last = latest(weights), body = last && bodyOf(p, p.targetKg ?? last.kg, today)
  if (!body) return null
  // The gates also look at the real weight now, so someone who has lost too much is stopped
  const now = calculateTargets(bodyOf(p, averageKg(weights), today))
  if (now.status === "blocked") return now
  return calculateTargets(body, onBreak(p, today) ? 0 : p.adjustment)
}

export function suggestionOf({ profile: p, weights }, today) {
  const last = latest(weights)
  if (!last || onBreak(p, today) || today < (p.hideSuggestionsUntil ?? 0)) return null
  const body = bodyOf(p, p.targetKg ?? last.kg, today)
  return body && suggestion({ weighIns: weighIns(weights), today: Day.count(today), body, adjustment: p.adjustment,
    lastChange: p.lastChange == null ? 0 : Day.count(p.lastChange), dietStart: map(p.dietStart, Day.count) })
}

// Only runs after the person taps yes
export function applySuggestion(p, s, kg, today) {
  p.lastChange = today
  if (s.type === "eat_more") p.adjustment += s.calories
  if (s.type === "plateau") p.adjustment -= s.cut ?? 0
  if (s.type === "new_targets") Object.assign(p, { targetKg: kg, adjustment: 0 })
  if (s.type === "goal_reached") Object.assign(p, { goal: "maintain", pace: null, goalKg: kg, targetKg: kg, adjustment: 0, dietStart: null })
  if (s.type === "diet_break") p.breakUntil = p.dietStart = p.lastChange = Day.adding(7, today)
}

// A new pace starts fresh, without earlier small changes
export const setPace = (p, pace, kg, today) => Object.assign(p, { pace, targetKg: kg, adjustment: 0, lastChange: today })

export const requestOf = (p, targets) => ({ targets, sex: p.sex, goalKg: p.goalKg, diet: p.diet, allergies: p.allergies, dislikes: p.dislikes,
  tools: p.tools, cookMinutes: p.cookMinutes, monthlyBudget: p.monthlyBudget, people: p.people })

// MARK: The form. Nothing is stored until the last page

export function draftOf({ profile: p, weights, units }) {
  const draft = {
    name: "", answers: {}, day: "", month: "", year: "", sex: null, height: "", inches: "", weight: "", goal: null, goalWeight: "", waist: "",
    activity: null, liftDays: 0, cardioDays: 0, cardioType: "", watchCalories: "", diet: null, allergies: [], dislikes: [],
    // Most kitchens have these. Without any tools there are too few recipes
    tools: ["fridge", "microwave", "stove"], cookMinutes: 30, budget: "", people: 1, units: units ?? defaultUnits(),
  }
  if (!p) return draft
  for (const [flag] of HEALTH) draft.answers[flag] = p.flags.includes(flag)
  if (p.birthDate) Object.assign(draft, { day: String(p.birthDate % 100), month: String(Math.floor(p.birthDate / 100) % 100), year: String(Math.floor(p.birthDate / 10000)) })
  for (const k of ["name", "sex", "goal", "activity", "liftDays", "cardioDays", "cardioType", "diet", "allergies", "dislikes", "tools", "cookMinutes", "people"]) draft[k] = p[k]
  return { ...draft, ...heightText(p.heightCm, draft.units), weight: show(map(latest(weights)?.kg, (x) => weightIn(x, draft.units))),
    goalWeight: show(map(p.goalKg, (x) => weightIn(x, draft.units))), waist: show(map(p.waistCm, (x) => waistIn(x, draft.units))),
    watchCalories: show(p.watchCalories), budget: show(p.monthlyBudget) }
}

function heightText(cm, units) {
  if (cm == null) return { height: "", inches: "" }
  if (!units.inches) return { height: show(cm), inches: "" }
  const [feet, inches] = feetAndInches(cm)
  return { height: String(feet), inches: show(inches) }
}

export const flagsOf = (d) => HEALTH.map(([flag]) => flag).filter((flag) => d.answers[flag])
export function bornOf(d) {
  if (![d.day, d.month, d.year].every((x) => /^\d+$/.test(String(x).trim()))) return null
  const key = Number(d.year) * 10000 + Number(d.month) * 100 + Number(d.day)
  return Number(d.month) <= 12 && Number(d.day) <= 31 && Day.isReal(key) ? key : null
}
function heightOf(d) {
  const first = number(d.height)
  if (first == null || !d.units.inches) return first
  const rest = d.inches.trim() === "" ? 0 : number(d.inches)
  return rest != null && rest < 12 ? cmFromFeet(first, rest) : null
}
const goalOf = (d) => (d.goal === "maintain" ? kgTyped(d.weight, d.units) : kgTyped(d.goalWeight, d.units))

export function switchUnits(d, change) {
  const units = { ...d.units, ...change }
  const kg = kgTyped(d.weight, d.units), goal = kgTyped(d.goalWeight, d.units), waist = cmTyped(d.waist, d.units)
  return { ...d, units, weight: show(map(kg, (x) => weightIn(x, units))), goalWeight: show(map(goal, (x) => weightIn(x, units))),
    waist: show(map(waist, (x) => waistIn(x, units))), ...heightText(heightOf(d), units) }
}

// Some gates end the form early, so nobody is asked for more than needed
export function stepsOf(d, today) {
  const flags = flagsOf(d), born = bornOf(d)
  if (earlyGate(flags, null)?.status === "no_numbers") return ["welcome", "health", "food"]
  if (born && earlyGate(flags, Day.age(born, today))) return ["welcome", "health", "birthDate"]
  return ["welcome", "health", "birthDate", "body", "activity", "food"]
}

// The first thing to fix on a page, or null when it is fine
export function problemOn(step, d, today) {
  if (step === "health") {
    // A yes to the first question ends the questions, so the rest are not needed
    if (earlyGate(flagsOf(d), null)?.status === "no_numbers") return null
    return HEALTH.every(([flag]) => d.answers[flag] != null) ? null : "Answer every question to go on."
  }
  if (step === "birthDate") {
    const born = bornOf(d)
    if (!born) return "Enter a real date, with a 4 digit year."
    return born <= today && Day.age(born, today) <= LIMITS.maxAge ? null : "Check the year."
  }
  if (step === "body") return bodyProblem(d)
  if (step === "activity") {
    if (!d.activity) return "Pick your activity level."
    return optional(d.watchCalories, [0, 3000]) ? null : "Check your watch calories. Use the active number, not the total."
  }
  if (step === "food") {
    if (!d.diet) return "Pick your diet type."
    return optional(d.budget, LIMITS.monthlyBudget) ? null : "Check your budget, or leave it empty."
  }
  return null
}
const optional = (text, range) => text.trim() === "" || within(number(text), range)

function bodyProblem(d) {
  const kg = kgTyped(d.weight, d.units), goalKg = goalOf(d)
  if (!d.sex) return "Pick which formula to use."
  if (!within(heightOf(d), LIMITS.heightCm)) return "Check your height."
  if (!within(kg, LIMITS.weightKg)) return "Check your weight."
  if (!d.goal) return "Pick a goal."
  if (!within(goalKg, LIMITS.weightKg)) return "Check your goal weight."
  if (!goalFits(d.goal, kg, goalKg)) {
    return d.goal === "lose" ? "To lose weight, the goal must be under your weight now." : "To gain weight, the goal must be over your weight now."
  }
  return d.waist.trim() === "" || within(cmTyped(d.waist, d.units), LIMITS.waistCm) ? null : "Check your waist, or leave it empty."
}

const newProfile = () => ({
  name: "", flags: [], birthDate: null, sex: null, heightCm: null, goalKg: null, goal: null, waistCm: null, activity: null, liftDays: 0, cardioDays: 0,
  cardioType: "", watchCalories: null, diet: null, allergies: [], dislikes: [], tools: [], cookMinutes: 30, monthlyBudget: null, people: 1,
  // The weight the targets were made for. Weigh ins do not change it, so the plan stays put
  targetKg: null, adjustment: 0, pace: null, usesBuffer: false, dietStart: null, lastChange: null, breakUntil: null, hideSuggestionsUntil: null,
  assistantAllowed: false,
})

export function saveDraft(state, d, today) {
  const steps = stepsOf(d, today)
  if (steps.some((s) => problemOn(s, d, today))) throw new Error("the form has a problem")
  const p = (state.profile ??= newProfile())
  const last = latest(state.weights)
  state.units = d.units
  p.name = d.name.trim()

  // A clinician yes only counts for the conditions it was given for
  const flags = flagsOf(d), clinical = (list) => CLINICAL.filter((f) => list.includes(f)).join()
  const keepOk = p.flags.includes("clinician_ok") && clinical(p.flags) === clinical(flags)
  p.flags = keepOk ? [...flags, "clinician_ok"] : flags

  if (steps.includes("birthDate")) p.birthDate = bornOf(d)
  if (steps.includes("body")) {
    const kg = kgTyped(d.weight, d.units), goalKg = goalOf(d), waistCm = cmTyped(d.waist, d.units)
    // New numbers start fresh. The same numbers keep earlier changes.
    // The form was filled with the last weigh in, so that is what a typed weight is compared to
    const moved = (a, b) => a == null || b == null || Math.abs(a - b) >= 0.1
    if (p.targetKg == null || moved(last?.kg, kg) || p.goal !== d.goal || (d.goal !== "maintain" && moved(p.goalKg, goalKg))) {
      if (p.goal !== d.goal) p.pace = null
      Object.assign(p, { targetKg: kg, goalKg, adjustment: 0, lastChange: today, breakUntil: null })
    }
    if (d.goal !== "lose") p.dietStart = null
    else if (p.goal !== "lose" || p.dietStart == null) p.dietStart = today
    if (waistCm != null && moved(p.waistCm, waistCm)) logWaist(state, today, waistCm)
    Object.assign(p, { sex: d.sex, heightCm: heightOf(d), goal: d.goal, waistCm })
    if (last?.date === today || !last || Math.abs(last.kg - kg) > 0.05) logWeight(state, today, kg)
  }
  if (steps.includes("activity")) {
    Object.assign(p, { activity: d.activity, liftDays: d.liftDays, cardioDays: d.cardioDays, cardioType: d.cardioDays ? d.cardioType : "", watchCalories: number(d.watchCalories) })
  }
  if (steps.includes("food")) {
    Object.assign(p, { diet: d.diet, allergies: [...d.allergies].sort(), dislikes: [...d.dislikes].sort(), tools: [...d.tools].sort(),
      cookMinutes: d.cookMinutes, monthlyBudget: number(d.budget), people: d.people })
  }
}

// MARK: Opening a saved copy. The file may be damaged or changed, so every field is checked

export function readCopy(text, data, today) {
  const bad = () => { throw new Error("not a copy from this app") }
  const need = (ok) => { if (!ok) bad() }
  const list = (x, read) => (Array.isArray(x) ? x.map(read) : bad())
  const oneOf = (x, all) => (x === null || all.includes(x) ? x : bad())
  const num = (x, range) => (within(x, range) ? x : bad())
  const maybe = (x, range) => (x === null ? null : num(x, range))
  const whole = (x, range) => (Number.isInteger(x) ? num(x, range) : bad())
  const day = (x) => (Day.isReal(x) ? x : bad())
  const maybeDay = (x) => (x === null ? null : day(x))
  const words = (x) => (typeof x === "string" ? x.slice(0, 200) : bad())
  const known = (x, all) => list(x, (v) => (all.includes(v) ? v : bad())).sort()
  const food = (id) => (Object.hasOwn(data.foods, id) ? id : bad())

  const s = JSON.parse(text)
  need(s?.version === 1)
  const p = s.profile
  const flags = [...HEALTH.map(([f]) => f), "clinician_ok"]
  const profile = p === null ? null : {
    name: words(p.name), flags: list(p.flags, (f) => (flags.includes(f) ? f : bad())), birthDate: maybeDay(p.birthDate),
    sex: oneOf(p.sex, ["male", "female"]), heightCm: maybe(p.heightCm, LIMITS.heightCm), goalKg: maybe(p.goalKg, LIMITS.weightKg),
    goal: oneOf(p.goal, ["lose", "maintain", "gain"]), waistCm: maybe(p.waistCm, LIMITS.waistCm), activity: oneOf(p.activity, Object.keys(ACTIVITY)),
    liftDays: whole(p.liftDays, [0, 7]), cardioDays: whole(p.cardioDays, [0, 7]), cardioType: words(p.cardioType), watchCalories: maybe(p.watchCalories, [0, 10000]),
    diet: oneOf(p.diet, DIETS), allergies: known(p.allergies, Object.keys(ALLERGIES)), dislikes: known(p.dislikes, Object.keys(data.foods)),
    tools: known(p.tools, Object.keys(TOOLS)), cookMinutes: whole(p.cookMinutes, LIMITS.cookMinutes), monthlyBudget: maybe(p.monthlyBudget, LIMITS.monthlyBudget),
    people: whole(p.people, [1, 12]), targetKg: maybe(p.targetKg, LIMITS.weightKg), adjustment: whole(p.adjustment, [-2000, 2000]),
    pace: p.pace === null ? null : whole(p.pace, [100, 500]), usesBuffer: p.usesBuffer === true, dietStart: maybeDay(p.dietStart), lastChange: maybeDay(p.lastChange),
    breakUntil: maybeDay(p.breakUntil), hideSuggestionsUntil: maybeDay(p.hideSuggestionsUntil), assistantAllowed: false,
  }
  const past = (x) => (day(x) <= today ? x : bad())
  const once = (rows) => (new Set(rows.map((r) => r.date)).size === rows.length ? rows : bad())
  const slots = ["breakfast", "lunch", "snack", "dinner"]
  return {
    version: 1, profile,
    weights: once(list(s.weights, (w) => ({ date: past(w.date), kg: num(w.kg, LIMITS.weightKg) }))),
    waists: once(list(s.waists, (w) => ({ date: past(w.date), cm: num(w.cm, LIMITS.waistCm) }))),
    days: once(list(s.days, (d) => {
      need(Array.isArray(d.meals) && d.meals.length === 4 && d.request && typeof d.request === "object")
      return { date: day(d.date), weekStart: day(d.weekStart), request: d.request, meals: d.meals.map(({ meal: m, eaten }, i) => {
        need(m.slot === slots[i] && (m.recipeId === null || Object.hasOwn(data.byId, m.recipeId)) && typeof eaten === "boolean")
        return { eaten, meal: { slot: m.slot, recipeId: m.recipeId, servings: num(m.servings, [0, 12]), batch: m.batch === null ? null : whole(m.batch, [0, 1e9]),
          sides: list(m.sides, (x) => ({ foodId: food(x.foodId), grams: num(x.grams, [0, 5000]) })) } }
      }) }
    })),
    checks: list(s.checks, (c) => (/^\d{8}:[a-z_]{1,30}$/.test(c) ? c : bad())),
    groceries: list(s.groceries, (g) => ({ foodId: food(g.foodId), weekStart: day(g.weekStart), atHome: num(g.atHome, [0, 1e6]), bought: num(g.bought, [0, 1e6]) })),
    prices: list(s.prices, (x) => ({ foodId: food(x.foodId), packG: whole(x.packG, [1, 50000]), usd: num(x.usd, [0.01, 1000]) })),
    units: s.units === null ? null : { pounds: s.units.pounds === true, inches: s.units.inches === true },
  }
}
