// Foods, recipes and the hard filters. See section 3 of the spec
export const DIETS = ["non_vegetarian", "eggetarian", "vegetarian", "vegan", "jain"]
export const SLOTS = ["breakfast", "lunch", "snack", "dinner"]

export const noMacros = () => ({ cal: 0, protein: 0, carbs: 0, fiber: 0, fat: 0 })
export function addMacros(sum, m, times) {
  sum.cal += m.cal * times
  sum.protein += m.protein * times
  sum.carbs += m.carbs * times
  sum.fiber += m.fiber * times
  sum.fat += m.fat * times
}

// Takes the contents of foods.json and recipes.json. Macros in the recipe file are ignored, so they always come from ingredients
export function readData(foodFile, recipeFile) {
  const foods = Object.fromEntries(foodFile.foods.map((f) => {
    const m = f.per_100g
    return [f.id, {
      id: f.id, name: f.name, category: f.category, tags: f.tags, aisle: f.aisle, keeps: f.keeps, allowedDiets: f.allowed_diets,
      per100g: { cal: m.cal, protein: m.protein_g, carbs: m.carbs_g, fiber: m.fiber_g, fat: m.fat_g },
      price: f.price ? { packG: f.price.pack_g, usd: f.price.usd, source: f.price.source } : null,
    }]
  }))
  const recipes = recipeFile.recipes.map((r) => ({
    id: r.id, name: r.name, slots: r.slots, servings: r.servings, totalMinutes: r.total_minutes, tools: r.tools,
    ingredients: r.ingredients.map((i) => ({ foodId: i.food_id, grams: i.grams })), spices: r.spices, checkLabels: r.check_labels,
    steps: r.steps, safety: r.safety, contains: r.contains, allowedDiets: r.allowed_diets,
  }))
  for (const r of recipes) for (const i of r.ingredients) if (!foods[i.foodId]) throw new Error(`unknown food ${i.foodId}`)
  return { foods, recipes, byId: Object.fromEntries(recipes.map((r) => [r.id, r])) }
}

// The same data with prices the person typed in
export function withPrices(data, prices) {
  const foods = { ...data.foods }
  for (const p of prices) if (foods[p.foodId]) foods[p.foodId] = { ...foods[p.foodId], price: { packG: p.packG, usd: p.usd, source: "yours" } }
  return { ...data, foods }
}

// Oats and similar foods can carry gluten, so a gluten allergy blocks them too
const blocked = (allergies) => (allergies.includes("gluten") ? [...allergies, "gluten_risk"] : allergies)

// who has diet, allergies and dislikes
export const fits = (food, who) => !!food && food.allowedDiets.includes(who.diet)
  && !blocked(who.allergies).some((a) => food.tags.includes(a)) && !who.dislikes.includes(food.id)

// A recipe is out if any ingredient or spice is blocked
export const recipesFor = (data, who) => data.recipes.filter((r) => r.allowedDiets.includes(who.diet)
  && !blocked(who.allergies).some((a) => r.contains.includes(a)) && r.ingredients.every((i) => fits(data.foods[i.foodId], who)))

// True when the dish is what people mean by this kind of food: meat or fish, eggs, or one that is allowed
export function dishHas(recipe, diet) {
  const meat = recipe.contains.includes("meat") || recipe.contains.includes("fish")
  if (diet === "non_vegetarian") return meat
  if (diet === "eggetarian") return recipe.contains.includes("egg") && !meat
  return recipe.allowedDiets.includes(diet)
}

export function macrosPerServing(data, recipe) {
  const sum = noMacros()
  for (const i of recipe.ingredients) addMacros(sum, data.foods[i.foodId].per100g, i.grams / 100 / recipe.servings)
  return sum
}

export function mealMacros(data, meal) {
  const sum = noMacros()
  if (meal.recipeId) addMacros(sum, macrosPerServing(data, data.byId[meal.recipeId]), meal.servings)
  for (const s of meal.sides) addMacros(sum, data.foods[s.foodId].per100g, s.grams / 100)
  return sum
}
