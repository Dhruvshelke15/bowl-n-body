// Builds a week of meals. See section 5 of the spec.
// Blocked foods never enter the pools, so no later step can pick one.
// It follows DietCore/Planner.swift step by step, so the same seed gives the same week in both apps
import { dishHas, fits, recipesFor, SLOTS } from "./data.js"
import { calorieFloor } from "./targets.js"

// The budget covers everyone who eats. The plan is for one person
export const weeklyBudget = (r) => (r.monthlyBudget == null ? null : ((r.monthlyBudget / Math.max(1, r.people)) * 7) / 30.4)
// No planned day may go under this
export const floorOf = (r) => Math.min(calorieFloor(r.sex), r.targets.calories)
export function rangesOf(r) {
  const target = r.targets.calories
  // 5 in 100 under the target must not slip below the floor
  return { low: Math.max(0.95 * target, floorOf(r)), high: 1.05 * target, protein: 0.95 * r.targets.proteinG, fiber: 25, fat: 0.6 * r.goalKg }
}

// Which targets these days miss. The budget is for 7 days, so it scales with the number of days
export function missesOf(r, days) {
  const range = rangesOf(r)
  const found = []
  if (days.some((d) => !(d.macros.cal >= range.low && d.macros.cal <= range.high))) found.push("calories")
  if (days.some((d) => d.macros.protein < range.protein)) found.push("protein")
  if (days.some((d) => d.macros.fiber < range.fiber)) found.push("fiber")
  if (days.some((d) => d.macros.fat < range.fat)) found.push("fat")
  if (days.reduce((sum, d) => sum + d.cost, 0) > ((weeklyBudget(r) ?? Infinity) * days.length) / 7) found.push("cost")
  return found
}

// Things the person can change, best first
export const CHOICES = {
  protein: ["protein_foods", "budget", "time"], cost: ["budget", "dislikes", "time"],
  calories: ["dislikes", "time", "tools"], fiber: ["dislikes", "time", "tools"], fat: ["dislikes", "time", "tools"],
}

// MARK: Sides

// Plain foods added next to a recipe. Any one of the tools is enough. Empty means no tool is needed.
// Sides cook while the main dish cooks, so a day takes as long as the slower of the two
const side = (id, step, maxSteps, tools = [], minutes = 0) => ({ id, step, maxSteps, tools, minutes })
const heat = ["stove", "microwave"]
export const SIDES = {
  mainCarbs: [side("rice_dry", 25, 5, ["stove", "microwave", "pressure_cooker"], 20), side("roti_whole_wheat", 40, 4, heat, 3)],
  // Sliced bread with a curry is a last resort
  backupCarbs: [side("bread_multigrain", 45, 2)],
  mainVeg: [side("mixed_veg_frozen", 50, 4, heat, 5), side("broccoli", 50, 4, heat, 5), side("green_beans", 50, 4, heat, 8),
    side("peas_frozen", 50, 3, heat, 5), side("cabbage", 50, 4), side("cucumber", 50, 4), side("carrot", 50, 3)],
  mainProtein: [side("greek_yogurt_nonfat", 50, 4), side("soy_chunks_dry", 10, 4, heat, 10), side("tofu_extra_firm", 50, 4),
    side("black_beans_canned", 60, 3), side("tuna_light_drained", 56.5, 2)],
  mainFat: [side("oil", 4.5, 3)],
  fruit: [side("banana", 50, 4), side("apple", 90, 2), side("pear", 90, 2), side("berries_frozen", 50, 3)],
  lightProtein: [side("greek_yogurt_nonfat", 50, 5), side("milk_skim", 120, 3), side("soy_milk", 120, 3), side("whey", 15, 2), side("pea_protein", 15, 2)],
  seedsAndNuts: [side("flax_ground", 7, 2), side("chia", 6, 2), side("almonds", 10, 4), side("peanut_butter", 8, 5), side("peanuts", 10, 4)],
  breakfastCarbs: [side("bread_multigrain", 45, 2)],
}
const sideMinuteMap = Object.fromEntries([...SIDES.mainCarbs, ...SIDES.mainVeg, ...SIDES.mainProtein].map((s) => [s.id, s.minutes]))
export const sideMinutes = (id) => sideMinuteMap[id] ?? 0

// MARK: Random numbers

const M64 = (1n << 64n) - 1n
class Random {
  constructor(seed) { this.state = BigInt(seed) & M64 }
  next() {
    this.state = (this.state + 0x9e3779b97f4a7c15n) & M64
    let z = this.state
    z = ((z ^ (z >> 30n)) * 0xbf58476d1ce4e5b9n) & M64
    z = ((z ^ (z >> 27n)) * 0x94d049bb133111ebn) & M64
    return z ^ (z >> 31n)
  }
  // The same method the Swift library uses
  below(count) {
    const n = BigInt(count)
    let m = this.next() * n
    if ((m & M64) < n) {
      const t = ((1n << 64n) - n) % n
      while ((m & M64) < t) m = this.next() * n
    }
    return Number(m >> 64n)
  }
  pick(list) { return list.length ? list[this.below(list.length)] : undefined }
  flip() { return ((this.next() >> 17n) & 1n) === 0n }
  shuffled(list) {
    const out = [...list]
    for (let at = 0, amount = out.length; amount > 1; at++, amount--) {
      const other = at + this.below(amount)
      ;[out[at], out[other]] = [out[other], out[at]]
    }
    return out
  }
}

// MARK: Planner

// calories, protein, carbs, fiber, fat, cost
const SIZE = 6
const times = (a, by) => a.map((x) => x * by)
function totalsOf(food, grams) {
  const m = food.per100g
  const price = food.price ? (food.price.usd / food.price.packG) * 100 : 0
  return times([m.cal, m.protein, m.carbs, m.fiber, m.fat, price], grams / 100)
}

// Which recipes the week uses. Each day cooks at most one main dish and the next day eats the rest:
// day      1   2   3   4   5   6   7
// lunch    D0  L0  L0  L1  L1  L2  L2
// dinner   D0  D0  D1  D1  D2  D2  D3
// The first dinner is cooked at lunch on day 1. No dinner shows up more than twice
const lunchOf = (menu, day) => (day === 0 ? menu.dinners[0] : menu.lunches[Math.floor((day - 1) / 2)])
const dinnerOf = (menu, day) => menu.dinners[Math.floor(day / 2)]
const cookedOn = (menu, day) => (day % 2 === 0 ? dinnerOf(menu, day) : lunchOf(menu, day))
const WEEK = [0, 1, 2, 3, 4, 5, 6]
const everyOther = (from) => WEEK.filter((d) => d >= from && (d - from) % 2 === 0)

// The same seed gives the same week. Use a new seed for a fresh one
export function planWeek(data, request, seed = 1n) {
  const rng = new Random(seed)
  const { foods } = data
  const floor = floorOf(request), ranges = rangesOf(request)
  const weekly = weeklyBudget(request), dailyBudget = weekly == null ? null : weekly / 7
  const people = Math.max(1, request.people)
  const dishes = recipesFor(data, request)
    .filter((r) => r.tools.every((t) => t === "none" || request.tools.includes(t)) && r.totalMinutes <= request.cookMinutes)
    .map((recipe) => {
      const sum = new Array(SIZE).fill(0)
      for (const i of recipe.ingredients) totalsOf(foods[i.foodId], i.grams).forEach((x, k) => { sum[k] += x })
      return { recipe, perServing: sum.map((x) => x / recipe.servings) }
    })
  const dishById = Object.fromEntries(dishes.map((d) => [d.recipe.id, d.recipe]))
  const minutes = (dish) => (dish == null ? 0 : dishes[dish].recipe.totalMinutes)
  const pool = (slot) => dishes.map((_, i) => i).filter((i) => dishes[i].recipe.slots.includes(slot))
  const breakfasts = pool("breakfast"), snacks = pool("snack")
  // The quickest breakfast has to fit on the same day as the main dish
  const left = request.cookMinutes - (breakfasts.length ? Math.min(...breakfasts.map(minutes)) : 0)
  const lunches = pool("lunch").filter((i) => minutes(i) <= left)
  const dinners = pool("dinner").filter((i) => minutes(i) <= left)

  const short = []
  if (!breakfasts.length) short.push("breakfast")
  if (!lunches.length) short.push("lunch")
  if (dinners.length < 4 || !dinners.some((d) => lunches.includes(d))) short.push("dinner")
  if (short.length) return { status: "too_few", slots: short, choices: ["time", "tools", "dislikes"] }

  // MARK: Menu

  function firstMenu() {
    const quick = breakfasts.reduce((a, b) => (minutes(b) < minutes(a) ? b : a))
    const first = rng.pick(dinners.filter((d) => lunches.includes(d)))
    const rest = rng.shuffled(dinners.filter((d) => d !== first)).slice(0, 3)
    return { breakfasts: [quick, quick], snacks: [null, null], lunches: [0, 1, 2].map(() => rng.pick(lunches)),
      dinners: [first, ...rest], sideSeeds: WEEK.map(() => rng.next()) }
  }

  const fitsTime = (menu) => WEEK.every((day) => minutes(menu.breakfasts[day % 2]) + minutes(menu.snacks[day % 2])
    + minutes(cookedOn(menu, day)) <= request.cookMinutes)

  // Returns the new menu and the days it touches, or null when the change is not allowed
  function mutate(old) {
    const menu = { breakfasts: [...old.breakfasts], snacks: [...old.snacks], lunches: [...old.lunches], dinners: [...old.dinners], sideSeeds: [...old.sideSeeds] }
    let changed
    const kind = rng.below(10)
    if (kind === 0) {
      const i = rng.below(2)
      menu.breakfasts[i] = rng.pick(breakfasts)
      changed = everyOther(i)
    } else if (kind === 1) {
      const i = rng.below(2)
      menu.snacks[i] = rng.pick([...snacks, null])
      changed = everyOther(i)
    } else if (kind <= 4) {
      const i = rng.below(3)
      menu.lunches[i] = rng.pick(lunches)
      changed = [i * 2 + 1, i * 2 + 2]
    } else if (kind <= 7) {
      const i = rng.below(4)
      menu.dinners[i] = rng.pick(dinners)
      if (new Set(menu.dinners).size !== 4 || !lunches.includes(menu.dinners[0])) return null
      changed = i === 3 ? [6] : [i * 2, i * 2 + 1]
    } else {
      const day = rng.below(7)
      // Often copy the sides of another day, so fewer foods have to be bought
      menu.sideSeeds[day] = rng.flip() ? rng.pick(menu.sideSeeds) : rng.next()
      changed = [day]
    }
    return fitsTime(menu) ? [menu, changed] : null
  }

  // Lower is better
  function score(menu, days) {
    const mains = [...menu.lunches, ...menu.dinners]
    const repeats = mains.length - new Set(mains).size
    // What the week costs at the store in whole packs. This keeps the list short and wastes less
    const grams = {}
    for (const { day } of days) for (const meal of day.meals) {
      for (const s of meal.sides) grams[s.foodId] = (grams[s.foodId] ?? 0) + s.grams
      const dish = meal.recipeId && dishById[meal.recipeId]
      if (dish) for (const i of dish.ingredients) grams[i.foodId] = (grams[i.foodId] ?? 0) + (i.grams * meal.servings) / dish.servings
    }
    let store = 0
    for (const id of Object.keys(grams).sort()) {
      const price = foods[id]?.price
      if (price) store += (Math.ceil((grams[id] * people) / price.packG) * price.usd) / people
    }
    return days.reduce((sum, d) => sum + d.error, 0) + 0.5 * repeats + 0.1 * store + offStyle(menu)
  }

  // Cheap bean dishes would win every time, so people who eat meat or eggs get a nudge towards them
  function offStyle(menu) {
    const has = (dish) => dishHas(dishes[dish].recipe, request.diet)
    if (request.diet === "non_vegetarian") return 2 * [...menu.lunches, ...menu.dinners].filter((d) => !has(d)).length
    if (request.diet === "eggetarian") {
      return 2 * WEEK.filter((d) => !has(menu.breakfasts[d % 2]) && !has(lunchOf(menu, d)) && !has(dinnerOf(menu, d))).length
    }
    return 0
  }

  // MARK: One day

  const allowed = (s, limit) => s.minutes <= limit && !!foods[s.id]?.price && fits(foods[s.id], request)
    && (!s.tools.length || s.tools.some((t) => request.tools.includes(t)))

  function knobsFor(menu, day) {
    const rng = new Random(menu.sideSeeds[day])
    const result = []
    const left = request.cookMinutes - minutes(menu.breakfasts[day % 2]) - minutes(menu.snacks[day % 2])
    // No soy chunks next to a soy chunk curry
    const inDish = [[], [], [], []]
    const dish = (index, slot) => {
      if (index == null) return
      inDish[slot] = dishes[index].recipe.ingredients.map((i) => i.foodId).filter((id) => id !== "oil")
      result.push({ slot, food: null, step: 0.25, per: times(dishes[index].perServing, 0.25), min: 3, max: 8, count: 4 })
    }
    // atLeast keeps the food on the plate even when the numbers do not need it
    const add = (options, slot, atLeast = 0) => {
      const pick = rng.pick(options.filter((s) => allowed(s, left) && !inDish[slot].includes(s.id)))
      if (pick) result.push({ slot, food: pick.id, step: pick.step, per: totalsOf(foods[pick.id], pick.step), min: atLeast, max: pick.maxSteps, count: atLeast })
    }
    dish(menu.breakfasts[day % 2], 0)
    add(SIDES.breakfastCarbs, 0)
    add(SIDES.fruit, 0)
    add(SIDES.lightProtein, 0)
    add(SIDES.seedsAndNuts, 0)
    for (const [slot, main] of [[1, lunchOf(menu, day)], [3, dinnerOf(menu, day)]]) {
      dish(main, slot)
      add(SIDES.mainCarbs.some((s) => allowed(s, left)) ? SIDES.mainCarbs : SIDES.backupCarbs, slot)
      add(SIDES.mainVeg, slot, 2)
      add(SIDES.mainProtein, slot)
      add(SIDES.mainFat, slot)
    }
    dish(menu.snacks[day % 2], 2)
    add(SIDES.fruit, 2, 1)
    add(SIDES.lightProtein, 2)
    add(SIDES.seedsAndNuts, 2)
    return result
  }

  const target = request.targets.calories, protein = request.targets.proteinG, fiber = request.targets.fiberG
  const under = (value, limit) => Math.max(0, limit - value) / limit
  const over = (value, limit) => Math.max(0, value - limit) / limit
  const outside = (miss) => (miss > 0 ? 5 + 100 * miss : 0)
  // Rough share of the day for breakfast, lunch, snack and dinner
  const LOW = [0.2, 0.27, 0.08, 0.27], HIGH = [0.28, 0.35, 0.17, 0.37]

  // How far a day is from the targets. Leaving an accepted range costs far more than anything else
  function errorOf(t, slots) {
    let e = (8 * Math.abs(t[0] - target)) / target
    // The floor beats everything, even a budget that is far too small
    if (t[0] < floor) e += 1000 + 10000 * under(t[0], floor)
    e += outside(under(t[0], ranges.low)) + outside(over(t[0], ranges.high))
    e += 6 * under(t[1], protein) + 5 * over(t[1], 1.15 * protein) + outside(under(t[1], ranges.protein))
    e += 2 * under(t[3], fiber) + 2 * over(t[3], 60) + outside(under(t[3], ranges.fiber))
    e += 3 * over(t[4] * 9, 0.35 * target) + outside(under(t[4], ranges.fat))
    if (dailyBudget != null) e += (0.5 * t[5]) / dailyBudget + outside(over(t[5], dailyBudget))
    const cal = Math.max(1, t[0])
    for (let i = 0; i < 4; i++) {
      const share = slots[i] / cal
      e += 4 * (Math.max(0, LOW[i] - share) + Math.max(0, share - HIGH[i]))
    }
    return e
  }

  // Scratch space, so the inner loops make no garbage
  const t1 = new Float64Array(SIZE), t2 = new Float64Array(SIZE), s1 = new Float64Array(4), s2 = new Float64Array(4)
  function shift(knob, by, t, s, tOut, sOut) {
    if (knob.count + by < knob.min || knob.count + by > knob.max) return false
    for (let k = 0; k < SIZE; k++) tOut[k] = t[k] + knob.per[k] * by
    for (let k = 0; k < 4; k++) sOut[k] = s[k]
    sOut[knob.slot] += knob.per[0] * by
    return true
  }

  function solve(menu, day) {
    const knobs = knobsFor(menu, day)
    const total = new Float64Array(SIZE), slots = new Float64Array(4)
    for (const k of knobs) {
      for (let i = 0; i < SIZE; i++) total[i] += k.per[i] * k.count
      slots[k.slot] += k.per[0] * k.count
    }
    let best = errorOf(total, slots)
    // Turn one knob, then try trading one against another. Stop when nothing helps
    for (let round = 0; round < 80; round++) {
      let move = null
      for (let i = 0; i < knobs.length; i++) {
        for (const by of [-2, -1, 1, 2]) {
          if (!shift(knobs[i], by, total, slots, t2, s2)) continue
          const e = errorOf(t2, s2)
          if (e < best - 1e-9) { best = e; move = [i, by] }
        }
      }
      if (!move) {
        for (let i = 0; i < knobs.length; i++) for (const a of [-1, 1]) {
          if (!shift(knobs[i], a, total, slots, t1, s1)) continue
          for (let j = i + 1; j < knobs.length; j++) for (const b of [-1, 1]) {
            if (!shift(knobs[j], b, t1, s1, t2, s2)) continue
            const e = errorOf(t2, s2)
            if (e < best - 1e-9) { best = e; move = [i, a, j, b] }
          }
        }
      }
      if (!move) break
      for (let m = 0; m < move.length; m += 2) {
        const knob = knobs[move[m]], by = move[m + 1]
        shift(knob, by, total, slots, total, slots)
        knob.count += by
      }
    }

    const mains = [menu.breakfasts[day % 2], lunchOf(menu, day), menu.snacks[day % 2], dinnerOf(menu, day)]
    const batches = [null, day === 0 ? 0 : 4 + Math.floor((day - 1) / 2), null, Math.floor(day / 2)]
    const meals = SLOTS.map((slot, index) => {
      const mine = knobs.filter((k) => k.slot === index)
      const dish = mine.find((k) => k.food == null)
      return { slot, recipeId: mains[index] == null ? null : dishes[mains[index]].recipe.id, servings: dish ? dish.count * dish.step : 0,
        sides: mine.filter((k) => k.food != null && k.count > 0).map((k) => ({ foodId: k.food, grams: k.count * k.step })), batch: batches[index] }
    })
    const macros = { cal: total[0], protein: total[1], carbs: total[2], fiber: total[3], fat: total[4] }
    return { day: { meals, macros, cost: total[5] }, error: best }
  }

  // MARK: Search

  let menu = firstMenu()
  let days = WEEK.map((d) => solve(menu, d))
  let best = score(menu, days)
  // Change one thing at a time and keep it when the week gets better
  for (let i = 0; i < 300; i++) {
    const change = mutate(menu)
    if (!change) continue
    const [next, changed] = change
    const nextDays = [...days]
    for (const d of changed) nextDays[d] = solve(next, d)
    const nextScore = score(next, nextDays)
    if (nextScore < best) [menu, days, best] = [next, nextDays, nextScore]
  }
  const week = days.map((d) => d.day)
  if (week.some((d) => d.macros.cal < floor)) return { status: "under_floor", choices: CHOICES.calories }
  return { status: "week", days: week, misses: missesOf(request, week) }
}
