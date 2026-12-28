// Changes to a week after it was planned: swaps, meals already eaten, and the shopping list
import { addMacros, fits, mealMacros, noMacros, recipesFor, SLOTS } from "./data.js"
import { floorOf, rangesOf, sideMinutes, SIDES } from "./planner.js"

export const key = (ref) => `${ref.day}-${ref.slot}`
export const mealAt = (days, ref) => days[ref.day].meals.find((m) => m.slot === ref.slot)

// Every meal cooked together with this one, first to last
export function batchOf(days, ref) {
  const { batch } = mealAt(days, ref)
  if (batch == null) return [ref]
  return days.flatMap((d, day) => d.meals.filter((m) => m.batch === batch).map((m) => ({ day, slot: m.slot })))
}
export const isLeftover = (days, ref) => key(batchOf(days, ref)[0]) !== key(ref)

export function plannedDay(data, meals) {
  const macros = noMacros()
  let cost = 0
  const pay = (id, grams) => {
    const { price } = data.foods[id]
    if (price) cost += (price.usd / price.packG) * grams
  }
  for (const meal of meals) {
    addMacros(macros, mealMacros(data, meal), 1)
    for (const s of meal.sides) pay(s.foodId, s.grams)
    const recipe = data.byId[meal.recipeId]
    if (recipe) for (const i of recipe.ingredients) pay(i.foodId, (i.grams * meal.servings) / recipe.servings)
  }
  return { meals, macros, cost }
}

// Cooking time for one day. Leftovers take none, and sides cook next to the main dish
export function cookMinutes(data, days, day) {
  let light = 0, main = 0, sides = 0
  for (const meal of days[day].meals) {
    const minutes = data.byId[meal.recipeId]?.totalMinutes ?? 0
    if (meal.slot === "breakfast" || meal.slot === "snack") light += minutes
    else {
      if (!isLeftover(days, { day, slot: meal.slot })) main += minutes
      sides = Math.max(sides, 0, ...meal.sides.map((s) => sideMinutes(s.foodId)))
    }
  }
  return light + Math.max(main, sides)
}

// MARK: Swaps

const distance = (a, b) => Math.abs(a.cal - b.cal) / Math.max(b.cal, 1) + (0.5 * Math.abs(a.protein - b.protein)) / Math.max(b.protein, 10)
const similar = (a, b) => Math.abs(a.cal - b.cal) <= Math.max(60, 0.2 * b.cal) && Math.abs(a.protein - b.protein) <= Math.max(8, 0.3 * b.protein)
const snackId = (meal) => meal.recipeId ?? meal.sides.map((s) => s.foodId).sort().join("+")
const byText = (a, b) => (a < b ? -1 : a > b ? 1 : 0)

// Meals with similar calories and protein, closest first. Leftovers of the same dish change too.
// Locked meals were eaten or are in the past, so they stay
export function swapsFor(data, days, ref, request, locked = new Set()) {
  const old = mealAt(days, ref)
  const linked = batchOf(days, ref).filter((r) => !locked.has(key(r)))
  if (!linked.some((r) => key(r) === key(ref))) return []
  const newBatch = old.batch == null ? null : Math.max(0, ...days.flatMap((d) => d.meals.map((m) => m.batch ?? 0))) + 1
  const was = mealMacros(data, old)
  const found = []

  const add = (id, make) => {
    const next = [...days]
    for (const link of linked) {
      const meal = make(mealAt(days, link))
      if (!meal) return
      next[link.day] = plannedDay(data, next[link.day].meals.map((m) => (m.slot === link.slot ? meal : m)))
    }
    if (!keepsRules(data, next, days, new Set(linked.map((l) => l.day)), request)) return
    const meal = mealAt(next, ref), macros = mealMacros(data, meal)
    found.push({ id, meal, macros, days: next, changed: linked, distance: distance(macros, was) })
  }

  for (const recipe of recipesFor(data, request)) {
    if (recipe.id !== old.recipeId && recipe.tools.every((t) => t === "none" || request.tools.includes(t))
      && linked.every((l) => recipe.slots.includes(l.slot))) add(recipe.id, (meal) => closest(data, recipe, meal, newBatch))
  }
  if (ref.slot === "snack") for (const snack of plainSnacks(data, old, request)) add(snackId(snack), () => snack)
  return found.sort((a, b) => a.distance - b.distance || byText(a.id, b.id))
}

// Finds the serving size that comes closest. Rice or bread may be dropped, veg and fruit stay
function closest(data, recipe, old, batch) {
  const target = mealMacros(data, old)
  const light = old.sides.filter((s) => ["veg", "fruit"].includes(data.foods[s.foodId].category))
  let best = null, least = Infinity
  for (const sides of [old.sides, light]) {
    for (let servings = 0.75; servings <= 2; servings += 0.25) {
      const meal = { slot: old.slot, recipeId: recipe.id, servings, sides, batch }
      const m = mealMacros(data, meal)
      if (similar(m, target) && distance(m, target) < least) [best, least] = [meal, distance(m, target)]
    }
  }
  return best
}

// One fruit with one protein food, nut or seed
function plainSnacks(data, old, request) {
  const target = mealMacros(data, old)
  const open = (sides) => sides.filter((s) => fits(data.foods[s.id], request))
  return open(SIDES.fruit).flatMap((fruit) => open([...SIDES.lightProtein, ...SIDES.seedsAndNuts]).flatMap((extra) => {
    let best = null, least = Infinity
    for (let a = 1; a <= fruit.maxSteps; a++) for (let b = 1; b <= extra.maxSteps; b++) {
      const meal = { slot: "snack", recipeId: null, servings: 0, batch: null,
        sides: [{ foodId: fruit.id, grams: a * fruit.step }, { foodId: extra.id, grams: b * extra.step }] }
      const m = mealMacros(data, meal)
      if (similar(m, target) && distance(m, target) < least) [best, least] = [meal, distance(m, target)]
    }
    return best && snackId(best) !== snackId(old) ? [best] : []
  }))
}

function keepsRules(data, next, before, changed, request) {
  const range = rangesOf(request)
  const inside = (cal) => cal >= range.low && cal <= range.high
  for (const day of changed) {
    const now = next[day].macros.cal, was = before[day].macros.cal
    if (now < Math.min(floorOf(request), was)) return false
    if (inside(was) && !inside(now)) return false
    if (cookMinutes(data, next, day) > Math.max(request.cookMinutes, cookMinutes(data, before, day))) return false
  }
  const dinners = next.map((_, day) => mealAt(next, { day, slot: "dinner" }).recipeId).filter(Boolean)
  return dinners.every((id) => dinners.filter((d) => d === id).length <= 2)
}

// Puts meals that were already eaten back into a new plan for today
export function keepEaten(data, eaten, day, request) {
  const meals = day.meals.map((m) => {
    const kept = eaten.find((e) => e.slot === m.slot)
    return kept ? { ...kept, batch: null } : m
  })
  let result = plannedDay(data, meals)
  // Make the meals that are left bigger if the day would now go under the floor
  while (result.macros.cal < floorOf(request)) {
    let small = -1
    meals.forEach((m, i) => {
      if (!eaten.some((e) => e.slot === m.slot) && m.recipeId && m.servings < 2 && (small < 0 || m.servings < meals[small].servings)) small = i
    })
    if (small < 0) break
    meals[small] = { ...meals[small], servings: meals[small].servings + 0.25 }
    result = plannedDay(data, [...meals])
  }
  return result
}

// MARK: Groceries. See section 8 of the spec

// Grams of each food. The plan is for one person, so everyone who eats gets the same amount
export function groceryNeeds(data, days, people) {
  const grams = {}
  const add = (id, g) => { grams[id] = (grams[id] ?? 0) + g }
  for (const meal of days.flatMap((d) => d.meals)) {
    for (const s of meal.sides) add(s.foodId, s.grams * people)
    const recipe = data.byId[meal.recipeId]
    if (recipe) for (const i of recipe.ingredients) add(i.foodId, i.grams * ((meal.servings / recipe.servings) * people))
  }
  return grams
}

// Stock is grams at home and bought, by food id
export function groceryList(data, days, people, stock) {
  return Object.entries(groceryNeeds(data, days, people)).filter(([id]) => data.foods[id].price).map(([id, needed]) => {
    const food = data.foods[id], { price } = food
    const { atHome = 0, bought = 0 } = stock[id] ?? {}
    const missing = needed - atHome - bought
    // Whole packs still missing. A gram or so of rounding does not need a new pack
    const packs = missing > 1 ? Math.ceil(missing / price.packG) : 0
    return { id, food, price, needed, atHome, bought, packs, isDone: packs === 0, costToBuy: packs * price.usd, costBought: (bought / price.packG) * price.usd }
  }).sort((a, b) => byText(a.food.name, b.food.name) || byText(a.id, b.id))
}

// What is still at home when a new week starts. Fresh food only counts while the old week is running
// ponytail: fresh food keeps its place each time the week is remade, add buy dates if that goes wrong
export function leftOver(data, stock, used, people, sameWeek) {
  const gone = groceryNeeds(data, used, people)
  const left = {}
  for (const [id, have] of Object.entries(stock)) {
    const grams = have.atHome + have.bought - (gone[id] ?? 0)
    if ((sameWeek || data.foods[id]?.keeps) && grams > 1) left[id] = grams
  }
  return left
}

// Cheaper foods for a week over budget, in the order the spec gives. Only names foods the person can eat
export function savingTips(data, needs, request) {
  const order = [
    [["berries_frozen", "pear"], ["banana", "apple"]],
    [["chicken_breast_raw"], ["chicken_leg_bone_in"]],
    [["broccoli", "spinach", "bell_pepper"], ["mixed_veg_frozen", "peas_frozen"]],
    [["whey"], ["egg", "black_beans_dry"]],
  ]
  return order.flatMap(([from, to]) => {
    const cheaper = to.find((id) => fits(data.foods[id], request))
    return cheaper ? from.filter((id) => needs[id] > 0).map((id) => ({ from: id, to: cheaper })) : []
  })
}

// Times named in a recipe step, in seconds. A range such as 10 to 12 minutes uses the low end, so food is checked early
export const timersIn = (step) => [...step.matchAll(/(\d+)(?: to \d+)? (minutes|seconds)/g)].map((m) => Number(m[1]) * (m[2] === "minutes" ? 60 : 1))
export { SLOTS }
