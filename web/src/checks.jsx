import { Card, Choice, useApp } from "./ui.jsx"

// Keys are saved, so they must not change
export const DAILY = [
  ["protein", "Hit your protein"], ["fiber", "At least 25 g of fiber"], ["calories", "Close to your calories"],
  ["weighed", "Weighed dry carbs and raw meat, measured oil"], ["water", "Drank enough water. More on hot or sweaty days"],
  ["veg", "2 or more cups of vegetables"], ["vitamin_c", "One food with vitamin C"], ["sleep", "Slept 7 to 8 hours"],
]
export const weekly = (p) => [
  ["week_weight", "Logged your weight on 3 or more days"],
  ["week_omega", p.diet === "non_vegetarian" && !p.allergies.includes("fish") ? "Ate fish or flax twice" : "Ate flax twice"],
  ["week_batch", "Cooked a batch"],
  ...(p.liftDays > 0 ? [["week_lift", "Lifted on 3 or more days"], ["week_strength", "Lifts stayed the same or went up"]] : []),
]

// Has no streaks and says nothing about missed days
export function CheckList({ title, items, date }) {
  const { state, change } = useApp()
  return (
    <Card title={title}>
      <div class="choices" role="group" aria-label={title}>
        {items.map(([key, text]) => {
          const id = `${date}:${key}`, done = state.checks.includes(id)
          return <Choice key={key} id={`check-${key}`} title={text} checked={done}
            onChange={() => change((s) => { s.checks = done ? s.checks.filter((c) => c !== id) : [...new Set([...s.checks, id])] })} />
        })}
      </div>
    </Card>
  )
}
