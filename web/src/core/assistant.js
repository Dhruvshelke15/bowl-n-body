// The assistant turns words into one change. It never picks grams, calories or prices.
// Everything it asks for goes through the same rules as the rest of the app
import { DIETS, dishHas, SLOTS } from "./data.js"
import { missesOf, planWeek } from "./planner.js"
import { LIMITS, within } from "./targets.js"
import { cookMinutes, groceryList, keepEaten, key, swapsFor } from "./week.js"

// A person may ask for a stricter meal, never a looser one
const ALLOWED = {
  non_vegetarian: DIETS, eggetarian: DIETS.slice(1), vegetarian: DIETS.slice(2), vegan: ["vegan"], jain: ["jain"],
}
const list = (x) => (Array.isArray(x) ? x.filter((i) => typeof i === "string") : [])

export function proposalFor(data, action, { days, locked, eatenToday, request, seed }) {
  if (action?.diet != null && !DIETS.includes(action.diet)) return { status: "not_understood" }
  if (action?.type === "swap") return swapProposal(data, action, days, locked, request)
  if (action?.type === "week") return weekProposal(data, action, eatenToday, request, seed)
  return { status: "not_understood" }
}

function swapProposal(data, action, days, locked, request) {
  const ref = { day: action.day, slot: action.slot }
  if (!Number.isInteger(ref.day) || !days[ref.day] || !SLOTS.includes(ref.slot)) return { status: "not_understood" }
  if (locked.has(key(ref))) return { status: "locked" }
  let options = swapsFor(data, days, ref, request, locked)
  if (action.diet) {
    if (!ALLOWED[request.diet].includes(action.diet)) return { status: "outside_diet" }
    options = options.filter((o) => isKind(data, o.meal, action.diet))
  }
  const wanted = list(action.recipeIds)
  const match = wanted.map((id) => options.find((o) => o.id === id)).find(Boolean)
  if (match) return { status: "swap", ref, options: [match], exact: true }
  return options.length ? { status: "swap", ref, options: options.slice(0, 3), exact: !wanted.length } : { status: "nothing_fits" }
}

function isKind(data, meal, diet) {
  const dish = data.byId[meal.recipeId]
  if (diet === "non_vegetarian" || diet === "eggetarian") return !!dish && dishHas(dish, diet)
  return (!dish || dishHas(dish, diet)) && meal.sides.every((s) => data.foods[s.foodId].allowedDiets.includes(diet))
}

function weekProposal(data, action, eatenToday, old, seed) {
  const skip = list(action.skipFoods), allow = list(action.allowFoods)
  if (![...skip, ...allow].every((id) => data.foods[id])) return { status: "not_understood" }
  const request = { ...old, diet: action.diet ?? old.diet,
    dislikes: [...new Set([...old.dislikes, ...skip])].filter((id) => !allow.includes(id)).sort() }
  if (action.cookMinutes != null) {
    if (!Number.isInteger(action.cookMinutes) || !within(action.cookMinutes, LIMITS.cookMinutes)) return { status: "not_understood" }
    request.cookMinutes = action.cookMinutes
  }
  if (action.monthlyBudget != null) {
    if (!within(action.monthlyBudget, LIMITS.monthlyBudget)) return { status: "not_understood" }
    request.monthlyBudget = action.monthlyBudget
  }

  // Plan a few weeks and keep the one that misses the fewest targets, then fits the wish best
  const wanted = [...new Set(list(action.recipeIds))]
  const usedBy = (plan) => new Set(plan.days.flatMap((d) => d.meals.map((m) => m.recipeId)).filter(Boolean))
  let best = null
  for (let step = 0n; step < 12n; step++) {
    const plan = planWeek(data, request, BigInt(seed) + step)
    if (plan.status !== "week") {
      // Which recipes fit does not depend on the seed
      if (plan.status === "too_few") break
      continue
    }
    const used = usedBy(plan)
    const score = [plan.misses.length, -wanted.filter((id) => used.has(id)).length, costOf(data, plan, action.aim, request.people)]
    if (!best || less(score, best.score)) best = { plan, score }
  }
  if (!best) return { status: "nothing_fits" }
  let { plan } = best
  // Show the same first day that will be saved
  if (eatenToday.length) {
    const days = [keepEaten(data, eatenToday, plan.days[0], request), ...plan.days.slice(1)]
    plan = { ...plan, days, misses: missesOf(request, days) }
  }
  const used = usedBy(plan)
  return { status: "week", plan, request, missing: wanted.filter((id) => !used.has(id) && data.byId[id]).sort() }
}

function less(a, b) {
  const i = a.findIndex((x, k) => x !== b[k])
  return i >= 0 && a[i] < b[i]
}

// Lower is better
function costOf(data, { days }, aim, people) {
  if (aim === "cheaper") return groceryList(data, days, people, {}).reduce((sum, l) => sum + l.costToBuy, 0)
  if (aim === "more_protein") return -days.reduce((sum, d) => sum + d.macros.protein, 0)
  if (aim === "more_fiber") return -days.reduce((sum, d) => sum + d.macros.fiber, 0)
  if (aim === "less_cooking") return days.reduce((sum, _, day) => sum + cookMinutes(data, days, day), 0)
  return 0
}

// Checked on the device before anything is sent.
// ponytail: a short word list, so it misses things. The assistant can also answer with care
const WORRY = ["binge", "binging", "purge", "purging", "throw up", "throwing up", "vomit", "laxative", "starve", "starving",
  "stop eating", "not eat for", "eating disorder", "anorexi", "bulimi", "hate my body", "kill myself", "hurt myself", "suicid"]
export const needsCare = (text) => WORRY.some((w) => text.toLowerCase().includes(w))

// Numbers for food or medicine must come from the app, so a reply with one, or with any big number, is not shown
export const isSafeReply = (text) => !/\d[\d,.]*\s*(k?cal|calorie|mg\b|mcg|iu\b|g\b|gram)|\d{3,}|\d,\d{3}/i.test(text)
