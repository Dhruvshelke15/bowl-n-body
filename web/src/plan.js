// The saved week and what the screens say about meals. No screen code here
import * as Day from "./day.js"
import { mealMacros, recipesFor, fits, SLOTS } from "./core/data.js"
import { batchOf, isLeftover, keepEaten, key, leftOver, mealAt, plannedDay } from "./core/week.js"

// The saved week around today, ready for the screens. Null when a new one has to be made.
// A plan made for other answers is never shown, and neither is one with a food that is blocked now
export function weekOf(state, request, today, data) {
  const now = state.days.find((d) => d.date === today)
  if (!now || JSON.stringify(now.request) !== JSON.stringify(request)) return null
  const saved = state.days.filter((d) => d.weekStart === now.weekStart).sort((a, b) => a.date - b.date)
  const open = new Set(recipesFor(data, request).map((r) => r.id))
  const allowed = (m) => (m.recipeId === null || open.has(m.recipeId)) && m.sides.every((s) => fits(data.foods[s.foodId], request))
  if (!saved.every((d) => d.meals.length === 4 && d.meals.every(({ meal, eaten }) => (eaten && d.date <= today) || allowed(meal)))) return null
  let days
  try { days = saved.map((d) => plannedDay(data, d.meals.map((m) => m.meal))) } catch { return null }
  const todayIndex = saved.indexOf(now)
  const isEaten = (ref) => savedMeal(saved[ref.day], ref.slot).eaten
  // Past and eaten meals can not be swapped
  const locked = new Set(days.flatMap((_, day) => SLOTS.map((slot) => ({ day, slot })).filter((r) => r.day < todayIndex || isEaten(r)).map(key)))
  return { saved, days, today, todayIndex, data, isEaten, locked, start: now.weekStart, request }
}
const savedMeal = (saved, slot) => saved.meals.find((m) => m.meal.slot === slot)

// Reads the saved day again, so it works on what is stored now and not on what a screen last saw
export function setEaten(state, date, slot, eaten) {
  const day = state.days.find((d) => d.date === date)
  savedMeal(day, slot).eaten = eaten
}

const samePlan = (state, week) => week.saved.every((d) => JSON.stringify(state.days.find((x) => x.date === d.date)) === JSON.stringify(d))

export function applySwap(state, week, option) {
  if (!samePlan(state, week)) throw new Error("the plan changed")
  for (const day of new Set(option.changed.map((r) => r.day))) {
    const saved = state.days.find((d) => d.date === week.saved[day].date)
    saved.meals = saved.meals.map(({ meal, eaten }) => ({ meal: mealAt(option.days, { day, slot: meal.slot }), eaten }))
  }
}

// Puts in a new week from today. Past days and meals eaten today stay
export function replaceWeek(state, data, plan, request, today) {
  carryGroceries(state, data, today)
  const eaten = state.days.find((d) => d.date === today)?.meals.filter((m) => m.eaten).map((m) => m.meal) ?? []
  state.days = state.days.filter((d) => d.date < today)
  plan?.days.forEach((day, i) => {
    const kept = i === 0 ? eaten : []
    const { meals } = keepEaten(data, kept, day, request)
    state.days.push({ date: Day.adding(i, today), weekStart: today, request, meals: meals.map((meal) => ({ meal, eaten: kept.some((k) => k.slot === meal.slot) })) })
  })
}

// Moves food that is still at home to the new week. Meals eaten today are in the new week too,
// so only the days before today count as used
function carryGroceries(state, data, today) {
  if (!state.groceries.length) return
  const start = Math.max(...state.groceries.map((g) => g.weekStart))
  const days = state.days.filter((d) => d.weekStart === start)
  const stock = Object.fromEntries(state.groceries.filter((g) => g.weekStart === start).map((g) => [g.foodId, g]))
  const used = days.filter((d) => d.date < today).map((d) => ({ meals: d.meals.map((m) => m.meal) }))
  const left = leftOver(data, stock, used, days[0]?.request.people ?? 1, today < Day.adding(7, start))
  state.groceries = Object.entries(left).map(([foodId, atHome]) => ({ foodId, weekStart: today, atHome, bought: 0 }))
}

export function editGrocery(state, foodId, weekStart, change) {
  let item = state.groceries.find((g) => g.foodId === foodId && g.weekStart === weekStart)
  if (!item) state.groceries.push(item = { foodId, weekStart, atHome: 0, bought: 0 })
  change(item)
}

// MARK: Words

export const SLOT_NAMES = { breakfast: "Breakfast", lunch: "Lunch", snack: "Snack", dinner: "Dinner" }
export const and = (list) => (list.length < 3 ? list.join(" and ") : `${list.slice(0, -1).join(", ")} and ${list.at(-1)}`)
export const plain = (x, digits = 0) => new Intl.NumberFormat(undefined, { maximumFractionDigits: digits }).format(x)
// The space does not break, so a number never loses its unit at the end of a line
export const grams = (x, digits = 1) => `${plain(x, digits)}\u00a0g`
export const dollars = (x) => new Intl.NumberFormat(undefined, { style: "currency", currency: "USD", currencyDisplay: "narrowSymbol" }).format(x)
export const servings = (x) => `${plain(x, 2)} ${x === 1 ? "serving" : "servings"}`

export const mealTitle = (data, meal) => (meal.recipeId ? data.byId[meal.recipeId].name
  // Short names, so "Banana and Peanut butter" and not the full label
  : and(meal.sides.map((s) => data.foods[s.foodId].name.split(",")[0])))
export const sideText = (data, meal) => (!meal.recipeId || !meal.sides.length ? ""
  : `With ${meal.sides.map((s) => `${data.foods[s.foodId].name} ${grams(s.grams)}`).join(". ")}`)
// Always these four together
export const line = (m) => `${plain(m.cal)} calories. Protein ${grams(m.protein, 0)}, carbs ${grams(m.carbs, 0)}, fiber ${grams(m.fiber, 0)}`

// Such as "today's lunch and dinner on Tuesday"
export const mealNames = (week, refs) => and(refs.map(({ day, slot }) => {
  const name = Day.name(week.saved[day].date, week.today)
  return ["Today", "Tomorrow"].includes(name) ? `${name.toLowerCase()}'s ${slot}` : `${slot} on ${name}`
}))
// The main dishes cooked fresh that day
export const cookedOn = (week, day) => ["lunch", "dinner"].map((slot) => ({ day, slot }))
  .filter((r) => mealAt(week.days, r).recipeId && !isLeftover(week.days, r)).map((r) => mealTitle(week.data, mealAt(week.days, r)))

export const MISS_TEXT = {
  calories: "Some days are a little off your calorie target.", protein: "Some days are low on protein.", fiber: "Some days are low on fiber.",
  fat: "Some days are low on fat.", cost: "This week costs more than your budget.",
}
export const CHOICE_TEXT = {
  protein_foods: "Allow more protein foods, such as soy chunks, tofu or protein powder", budget: "Raise your food budget",
  time: "Allow more cooking time", tools: "Add more kitchen tools", dislikes: "Take some foods off your skip list",
}

// MARK: The assistant

// What leaves the device. Keep this to the words typed, the planned meals and the recipes that fit.
// Never add the name, age, weight, health answers, allergies or skipped foods
export function questionFor(turns, week) {
  const { data, request } = week
  return {
    turns,
    meals: week.days.flatMap((d, day) => (day < week.todayIndex ? [] : d.meals.map((m) => ({ day, dayName: Day.name(week.saved[day].date, week.today),
      slot: m.slot, title: mealTitle(data, m).slice(0, 120), canChange: !week.locked.has(key({ day, slot: m.slot })) })))),
    recipes: recipesFor(data, request).map((r) => ({ id: r.id, name: r.name, slots: r.slots, minutes: r.totalMinutes, foods: r.ingredients.map((i) => i.foodId) })),
    // Every food in the app, so it says nothing about the person
    foods: Object.values(data.foods).map((f) => ({ id: f.id, name: f.name })).sort((a, b) => (a.id < b.id ? -1 : 1)),
  }
}

export { batchOf, isLeftover, key, mealAt, mealMacros, SLOTS }
