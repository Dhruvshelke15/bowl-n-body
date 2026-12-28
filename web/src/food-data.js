import foods from "../../data/foods.json"
import recipes from "../../data/recipes.json"
import { readData } from "./core/data.js"

export const bundled = readData(foods, recipes)
