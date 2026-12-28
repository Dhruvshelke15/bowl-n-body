import { useEffect, useState } from "preact/hooks"
import { recipesFor } from "./core/data.js"
import { timersIn } from "./core/week.js"
import { and, grams, servings as servingText } from "./plan.js"
import { startTimer, stopTimer, useTimers } from "./timers.js"
import { Card, Icon, Note, Page, Stepper, useApp } from "./ui.jsx"

export function RecipeList() {
  const { state, data } = useApp()
  const recipes = recipesFor(data, state.profile)
  return (
    <Page title="Recipes">
      <Note>Spice blends differ by brand. Check the label if you have an allergy or follow a Jain diet.</Note>
      {!recipes.length && <p>No recipes fit your food choices yet.</p>}
      {recipes.map((r) => <Card key={r.id}><a class="open" href={`#/recipe/${r.id}`}>{r.name}<Icon name="next" /></a></Card>)}
    </Page>
  )
}

// Has no nutrition numbers of its own, so people with numbers hidden can use it
export function Recipe({ id, amount, children }) {
  const { data } = useApp()
  const recipe = data.byId[id]
  const [servings, setServings] = useState(amount ?? recipe.servings)
  // Whole grams, except for small amounts such as oil
  const text = (x) => grams(x < 10 ? x : Math.round(x))
  return (
    <Page title={recipe.name}>
      <Note>Takes about {recipe.totalMinutes} minutes.</Note>
      {children}
      <Card title="Ingredients">
        <Stepper name="servings" label={`Makes ${servingText(servings)}`} value={servings} min={0.5} max={12} step={0.25} onChange={setServings} />
        {recipe.ingredients.map((i) => <p key={i.foodId}>{data.foods[i.foodId].name}: {text((i.grams * servings) / recipe.servings)}</p>)}
        {recipe.spices.length > 0 && <p>Spices: {and(recipe.spices)}</p>}
        {recipe.checkLabels.length > 0 && <Note>Check the label on {and(recipe.checkLabels)}. Some brands add onion, garlic or wheat.</Note>}
      </Card>
      <Card title="Steps">
        {servings !== recipe.servings && <Note>Amounts and times in the steps are for {servingText(recipe.servings)}.</Note>}
        <ol class="steps">{recipe.steps.map((step, i) => (
          <li key={i}>{step}{timersIn(step).map((seconds, part) => <Timer key={part} id={`${id}-${i}-${part}`} dish={recipe.name} seconds={seconds} />)}</li>
        ))}</ol>
      </Card>
      {recipe.safety.length > 0 && <Card title="Food safety">{recipe.safety.map((s) => <p key={s}>{s}</p>)}</Card>}
    </Page>
  )
}

function Timer({ id, dish, seconds }) {
  const timer = useTimers().get(id)
  const [, tick] = useState(0)
  const isRunning = timer && !timer.done
  useEffect(() => {
    if (!isRunning) return
    const wait = setInterval(() => tick((x) => x + 1), 500)
    return () => clearInterval(wait)
  }, [isRunning])
  if (!timer) {
    const length = seconds % 60 ? `${seconds} second` : `${seconds / 60} minute`
    return <div><button class="plain" onClick={() => startTimer(id, dish, seconds)}><Icon name="timer" />Start {length} timer</button></div>
  }
  const left = Math.max(0, Math.ceil((timer.end - Date.now()) / 1000))
  return (
    <div>
      <div class="row">
        <b role="timer">{timer.done ? "Time is up" : `${Math.floor(left / 60)}:${String(left % 60).padStart(2, "0")}`}</b>
        <button class="plain" onClick={() => stopTimer(id)}>{timer.done ? "Clear" : "Stop timer"}</button>
      </div>
      {isRunning && <Note>Keep this app open and the phone unlocked, or the timer can not ring.</Note>}
    </div>
  )
}
