import { useState } from "preact/hooks"
import { CheckList, weekly } from "./checks.jsx"
import { LIMITS, within } from "./core/targets.js"
import * as Day from "./day.js"
import { applySuggestion, averageKg, averageOn, byNewest, cmTyped, defaultUnits, kgTyped, logWaist, logWeight, onBreak, suggestionOf, waistIn, weightIn } from "./person.js"
import { PhotosCard } from "./photos.jsx"
import { back } from "./router.js"
import { Card, Confirm, Field, Icon, Note, Page, useApp } from "./ui.jsx"

const one = (x) => new Intl.NumberFormat(undefined, { minimumFractionDigits: 1, maximumFractionDigits: 1 }).format(x)
export const weightText = (kg, units) => `${one(weightIn(kg, units))} ${units.pounds ? "lb" : "kg"}`
const waistText = (cm, units) => `${one(waistIn(cm, units))} ${units.inches ? "inches" : "cm"}`

export function Progress() {
  const { state, today, change } = useApp()
  const { profile, weights } = state, units = state.units ?? defaultUnits()
  const waists = byNewest(state.waists)
  const tip = suggestionOf(state, today)
  return (
    <Page title="Your progress">
      {tip && <Suggestion tip={tip}
        onYes={() => change((s) => { applySuggestion(s.profile, tip, averageKg(s.weights), today) })}
        onLater={() => change((s) => { s.profile.hideSuggestionsUntil = Day.adding(7, today) })} />}
      {onBreak(profile, today) && <Card title="Your week off from dieting"><p>Your usual targets come back on {Day.format(profile.breakUntil)}.</p></Card>}
      <Card title="Weight">
        <div data-id="average"><p class="big">{weightText(averageKg(weights), units)}</p><Note>7 day average</Note></div>
        {weights.length > 1 ? <Chart weights={weights} goalKg={profile.goal === "maintain" ? null : profile.goalKg} units={units} />
          : <p>Log your weight on a few mornings to see a trend.</p>}
        <a class="filled" href="#/log/weight">Log weight</a>
        <a class="tonal" href="#/history/weight">All weights</a>
        <Note>Salt, carbs and creatine move water weight, so single days jump around. Only the average counts.</Note>
      </Card>
      <Card title="Waist">
        {waists[0] && <p class="big">{waistText(waists[0].cm, units)}</p>}
        {waists[1] && <Note>Before: {waistText(waists[1].cm, units)} on {Day.format(waists[1].date)}</Note>}
        <Note>Measure every 2 to 4 weeks, at the same spot.</Note>
        <a class="tonal" href="#/log/waist">Log waist</a>
        {waists[0] && <a class="plain" href="#/history/waist">All waist entries</a>}
      </Card>
      <CheckList title="This week" items={weekly(profile)} date={Day.monday(today)} />
      <PhotosCard />
    </Page>
  )
}

const WORDS = {
  goal_reached: () => ["You reached your goal", "You can now eat to stay at this weight.", "Stay at this weight"],
  eat_more: ({ calories }) => ["You are losing weight fast", "It has been over 1 kg (2.2 lb) a week for 2 weeks. A bit more food keeps your energy and muscle. If you feel unwell, talk to your doctor.",
    `Add ${calories} calories a day`],
  new_targets: () => ["Your weight has changed a lot", "Your targets were made for a different weight. New ones will fit you better.", "Update my targets"],
  plateau: ({ cut }) => ["Your average has been steady for 3 weeks", `First check your oil, nuts and portions, since they are easy to miss. ${cut == null
    ? "Your calories are already as low as they should go, so add 1 cardio day instead." : "If those are right, take off a little or add 1 cardio day."}`,
    cut && `Take off ${cut} calories a day`],
  diet_break: ({ weeks }) => [`You have been dieting for ${weeks} weeks`, "A week of eating to stay the same can help you rest. Your usual targets come back after 7 days.", "Start a week off"],
}
function Suggestion({ tip, onYes, onLater }) {
  const [title, text, yes] = WORDS[tip.type](tip)
  return (
    <section class="soft">
      <h2>{title}</h2>
      <p>{text}</p>
      {yes && <button class="filled" onClick={onYes}>{yes}</button>}
      {yes && <Note>This makes new targets and a new week from today.</Note>}
      <button class="plain" style="color: inherit; justify-content: center" onClick={onLater}>Not now</button>
    </section>
  )
}

// MARK: Chart

const W = 340, H = 220, LEFT = 38, RIGHT = 8, TOP = 14, BOTTOM = 24
function ticks(low, high) {
  const rough = (high - low) / 4, base = 10 ** Math.floor(Math.log10(rough))
  const step = [1, 2, 5, 10].map((x) => x * base).find((x) => x >= rough)
  const all = []
  for (let v = Math.ceil(low / step) * step; v <= high + 1e-9; v += step) all.push(v)
  return all
}

// Single days are dots, and the line is the 7 day average. Shows the last 90 days that have a weigh in
function Chart({ weights, goalKg, units }) {
  const [picked, setPicked] = useState(null)
  const last = Day.count(byNewest(weights)[0].date)
  const points = weights.filter((w) => last - Day.count(w.date) <= 90).sort((a, b) => a.date - b.date)
    .map((w) => ({ date: w.date, day: Day.count(w.date), value: weightIn(w.kg, units), average: weightIn(averageOn(weights, w.date), units) }))
  const goal = goalKg == null ? null : weightIn(goalKg, units)
  const values = [...points.map((p) => p.value), ...(goal == null ? [] : [goal])]
  const low = Math.min(...values) - 1, high = Math.max(...values) + 1
  const first = points[0].day, span = Math.max(1, last - first)
  const x = (day) => LEFT + ((day - first) / span) * (W - LEFT - RIGHT - 8) + 4
  const y = (v) => TOP + ((high - v) / (high - low)) * (H - TOP - BOTTOM)
  const unit = units.pounds ? "lb" : "kg"
  const shown = points.find((p) => p.date === picked)
  const short = (key) => Day.format(key, { day: "numeric", month: "short" })
  const labels = [0, 0.5, 1].map((part) => Math.round(first + part * span)).filter((d, i, all) => all.indexOf(d) === i)
  const today = Day.today(), todayCount = Day.count(today)
  function pick(event) {
    const box = event.currentTarget.getBoundingClientRect(), at = ((event.clientX - box.left) / box.width) * W
    setPicked(points.reduce((a, b) => (Math.abs(x(b.day) - at) < Math.abs(x(a.day) - at) ? b : a)).date)
  }
  const end = points.at(-1)
  return (
    <div>
      <Note>{shown ? `${short(shown.date)}: ${one(shown.value)} ${unit}, average ${one(shown.average)} ${unit}` : "Dots are single days. The line is the 7 day average."}</Note>
      <svg class="chart" viewBox={`0 0 ${W} ${H}`} role="img" onPointerMove={pick} onPointerDown={pick} onPointerLeave={() => setPicked(null)}
        aria-label={`Weight from ${short(points[0].date)} to ${short(end.date)}. The average went from ${one(points[0].average)} to ${one(end.average)} ${unit}. All weights has every entry.`}>
        {ticks(low, high).map((v) => <g key={v}><line class="grid" x1={LEFT} x2={W - RIGHT} y1={y(v)} y2={y(v)} /><text x={LEFT - 6} y={y(v) + 4} text-anchor="end">{Math.round(v * 10) / 10}</text></g>)}
        {labels.map((d, i) => <text key={d} x={x(d)} y={H - 6} text-anchor={i === 0 ? "start" : i === labels.length - 1 ? "end" : "middle"}>{short(Day.adding(d - todayCount, today))}</text>)}
        {points.map((p) => <circle key={p.date} class="dot" cx={x(p.day)} cy={y(p.value)} r="2.5" />)}
        <polyline class="average" points={points.map((p) => `${x(p.day)},${y(p.average)}`).join(" ")} />
        {goal != null && <><line class="goal" x1={LEFT} x2={W - RIGHT} y1={y(goal)} y2={y(goal)} /><text x={LEFT + 4} y={y(goal) - 5}>Goal {one(goal)} {unit}</text></>}
        {shown && <><line class="now" x1={x(shown.day)} x2={x(shown.day)} y1={TOP} y2={H - BOTTOM} /><circle class="mark" cx={x(shown.day)} cy={y(shown.average)} r="5" /></>}
      </svg>
    </div>
  )
}

// MARK: Lists and logging

export function History({ kind }) {
  const { state, change } = useApp()
  const [deleting, setDeleting] = useState(null)
  const units = state.units ?? defaultUnits(), isWeight = kind === "weight", field = isWeight ? "weights" : "waists"
  const rows = byNewest(state[field]).map((e) => ({ date: e.date, text: isWeight ? weightText(e.kg, units) : waistText(e.cm, units) }))
  return (
    <Page title={isWeight ? "All weights" : "All waist entries"}>
      {!rows.length && <p>Nothing here yet.</p>}
      {rows.map((r) => (
        <Card key={r.date}><div class="row">
          <div><h2>{r.text}</h2><Note>{Day.format(r.date)}</Note></div>
          {/* Targets need at least one weight */}
          {(!isWeight || rows.length > 1) && <button class="round" aria-label={`Delete ${r.text} from ${Day.format(r.date)}`} onClick={() => setDeleting(r)}><Icon name="trash" /></button>}
        </div></Card>
      ))}
      {deleting && <Confirm title="Delete this entry?" text={`${deleting.text}, ${Day.format(deleting.date)}`} yes="Delete" danger onClose={() => setDeleting(null)}
        onYes={() => change((s) => { if (!isWeight || s.weights.length > 1) s[field] = s[field].filter((e) => e.date !== deleting.date) })} />}
    </Page>
  )
}

export function Log({ kind }) {
  const { state, today, change } = useApp()
  const units = state.units ?? defaultUnits(), isWeight = kind === "weight"
  const [text, setText] = useState("")
  const [date, setDate] = useState(Day.toInput(today))
  const [problem, setProblem] = useState(null)
  const [checking, setChecking] = useState(null)

  function check(event) {
    event.preventDefault()
    const day = Day.fromInput(date)
    if (!Day.isReal(day) || day > today || day < Day.adding(-3650, today)) return setProblem("Check the day.")
    if (isWeight) {
      const kg = kgTyped(text, units), average = averageKg(state.weights)
      if (!within(kg, LIMITS.weightKg)) return setProblem("Check your weight.")
      // A typing mistake here could change what the app says is safe
      if (Math.abs(kg - average) > 0.07 * average) return setChecking({ day, kg })
      return save(day, kg)
    }
    const cm = cmTyped(text, units)
    if (!within(cm, LIMITS.waistCm)) return setProblem("Check your waist.")
    save(day, cm)
  }
  const save = async (day, value) => { if (await change((s) => { (isWeight ? logWeight : logWaist)(s, day, value) })) back("progress") }
  return (
    <Page title={isWeight ? "Log your weight" : "Log your waist"}>
      <form class="rows" onSubmit={check} noValidate>
        <Card>
          <Field label={isWeight ? "Weight" : "Waist"} unit={isWeight ? (units.pounds ? "lb" : "kg") : units.inches ? "inches" : "cm"} value={text} onInput={(x) => { setProblem(null); setText(x) }} />
          <Field label="Day" type="date" value={date} max={Day.toInput(today)} onInput={setDate} />
          {isWeight && <Note>Mornings before breakfast work best.</Note>}
        </Card>
        <p role="alert" class="problem">{problem}</p>
        <button class="filled">Save</button>
      </form>
      {checking && <Confirm title="This is far from your average. Is it right?" yes={`Yes, save ${weightText(checking.kg, units)}`} onYes={() => save(checking.day, checking.kg)} onClose={() => setChecking(null)} />}
    </Page>
  )
}
