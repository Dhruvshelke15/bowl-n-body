import { useId, useState } from "preact/hooks"
import { calculateTargets, paceOptions, weeksLeft } from "./core/targets.js"
import * as Day from "./day.js"
import { averageKg, bodyOf, defaultUnits, onBreak, setPace } from "./person.js"
import { plain } from "./plan.js"
import { weightText } from "./progress.jsx"
import { Card, Confirm, Note, Page, Row, useApp } from "./ui.jsx"

export function Targets({ targets: t }) {
  const { state: { profile: p }, today } = useApp()
  return (
    <Page title={p.name ? `${p.name}, your daily targets` : "Your daily targets"}>
      <section class="soft" data-id="calories"><h2>Calories</h2><p class="big">{plain(t.calories)}</p></section>
      <Card><dl class="rows">
        <Row id="protein" name="Protein">{t.proteinG} g</Row>
        <Row id="carbs" name="Carbs">{t.carbsG} g</Row>
        <Row id="fiber" name="Fiber">{t.fiberG} g</Row>
      </dl></Card>
      {!onBreak(p, today) && <Pace />}
      <Card title="Why these numbers">
        <p>{calorieReason(p, t, today)}</p>
        <p>{p.liftDays >= 2 ? "Protein is set for your goal weight, with extra because you lift." : "Protein is set for your goal weight. It helps you keep muscle."}</p>
      </Card>
      <a class="tonal" href="#/details">Details and sources</a>
      <Note>These are estimates, not medical advice. Check with your doctor before a big change.</Note>
    </Page>
  )
}

function calorieReason(p, t, today) {
  const use = `Your body uses about ${plain(t.tdee)} calories a day, ${p.watchCalories > 0 ? "counted from your watch" : "going by the activity level you picked"}.`, cut = t.tdee - t.calories
  if (onBreak(p, today)) return `${use} This is your week at that level, so nothing is taken off.`
  const pace = (p.pace == null ? "" : " That matches the weeks you picked.") + (p.usesBuffer && p.goal === "lose" ? " It includes a bit for food that is not logged." : "")
  if (p.goal === "gain") return `${use} We added about ${plain(-cut)} so you gain slowly.${pace}`
  if (p.goal === "maintain") return `${use} Eating about that much keeps your weight steady.`
  if (cut < 10) return `${use} That is already low, so we did not take any off.`
  if (t.floorApplied) return `${use} We took off about ${plain(cut)} and stopped there, so you do not eat too little.`
  return `${use} We took off about ${plain(cut)} so you lose weight slowly.${pace}`
}

// How many weeks to the goal, counted from the average weight now.
// The fast end is the pace the app calls safe, so the slider can only slow it down
function Pace() {
  const { state, today, change } = useApp()
  const { profile: p, weights } = state, units = state.units ?? defaultUnits()
  const [picked, setPicked] = useState(null)
  const slider = useId()
  const kg = averageKg(weights), input = bodyOf(p, kg, today)
  const options = paceOptions(input)
  // The option closest to the pace in use now
  const now = p.pace == null ? 0 : options.reduce((best, o, i) => (Math.abs(o.pace - p.pace) < Math.abs(options[best].pace - p.pace) ? i : best), 0)
  const index = Math.min(picked ?? now, Math.max(0, options.length - 1))
  const weeks = index === now ? weeksLeft(bodyOf(p, p.targetKg ?? kg, today), p.adjustment, kg) : options[index].weeks
  const next = options[index]?.targets
  // Every 4 weeks, at most 3, then the goal
  const stops = weeks == null ? [] : [...[4, 8, 12].filter((w) => w < weeks), weeks]
  return (
    <>
      {weeks != null && (
        <Card>
          <h2 id={slider} data-id="weeks">About {weeks} {weeks === 1 ? "week" : "weeks"} to your goal</h2>
          {options.length > 1 && <>
            <input type="range" min="0" max={options.length - 1} step="1" value={index} aria-label="Weeks to your goal" aria-valuetext={`About ${weeks} weeks`}
              onInput={(e) => setPicked(Number(e.currentTarget.value))} />
            <div class="row note" aria-hidden="true"><span>Faster</span><span>Slower</span></div>
            {index !== now && <>
              <p data-id="pace-macros">{plain(next.calories)} calories. Protein {next.proteinG} g, carbs {next.carbsG} g, fiber {next.fiberG} g</p>
              <button class="filled" onClick={async () => { if (await change((s) => { setPace(s.profile, options[index].pace, kg, today) })) setPicked(null) }}>Use this pace</button>
              <Note>This makes new targets and a new week from today. Meals you already ate stay.</Note>
            </>}
            <Note>The fast end is the quickest pace we call safe. Slower leaves more food each day.</Note>
          </>}
          <dl class="rows">{stops.map((w) => <Row key={w} name={Day.format(Day.adding(w * 7, today))}>{weightText(kg + ((input.goalWeightKg - kg) * w) / weeks, units)}</Row>)}</dl>
          <Note>{p.goal === "gain" ? "This is a rough guess." : "This is a rough guess. Weight loss slows down over time."}</Note>
        </Card>
      )}
      {p.goal === "lose" && <Buffer input={input} />}
    </>
  )
}

// Hidden when the calories are already as low as they may go
function Buffer({ input }) {
  const { state: { profile: p }, today, change } = useApp()
  const [asking, setAsking] = useState(false)
  const calories = (buffer) => calculateTargets({ ...input, buffer }, p.adjustment).targets?.calories
  if (!p.usesBuffer && !(calories(null) > calories(150))) return null
  const label = p.usesBuffer ? "Stop taking off calories" : "Take off up to 150 calories a day"
  return (
    <Card title="Food that is not logged">
      <p>{p.usesBuffer ? "We take off up to 150 calories a day for food that is easy to miss." : "Many people eat a bit more than they log. Turn this on if your weight drops slower than planned."}</p>
      <Note>Never goes under the lowest safe number.</Note>
      <button class="tonal" onClick={() => setAsking(true)}>{label}</button>
      {asking && <Confirm title={`${label}?`} text="This also makes a new week from today. Meals you already ate stay." yes="Make new targets" onClose={() => setAsking(false)}
        onYes={() => change((s) => { Object.assign(s.profile, { usesBuffer: !p.usesBuffer, lastChange: today }) })} />}
    </Card>
  )
}

export const Details = ({ targets: t }) => (
  <Page title="All daily numbers">
    <Card><dl class="rows">
      <Row name="Calories">{plain(t.calories)}</Row><Row name="Protein">{t.proteinG} g</Row><Row name="Carbs">{t.carbsG} g</Row>
      <Row name="Fiber">{t.fiberG} g</Row><Row name="Fat">{t.fatG} g</Row>
    </dl></Card>
    <Card title="Energy your body uses">
      <p>At rest: about {plain(t.bmr)} calories a day</p>
      <p>With your activity: about {plain(t.tdee)} calories a day</p>
    </Card>
    <a class="tonal" href="#/sources">How this works and sources</a>
    <Note>Check with your doctor before you change how you eat.</Note>
  </Page>
)
