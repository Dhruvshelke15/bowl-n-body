import { useRef, useState } from "preact/hooks"
import { LIMITS } from "./core/targets.js"
import { InstallCard } from "./install.jsx"
import { ACTIVITY, ALLERGIES, DIET_NAMES, draftOf, HEALTH, problemOn, saveDraft, stepsOf, switchUnits, TOOLS } from "./person.js"
import { back, go } from "./router.js"
import { OpenCopy } from "./settings.jsx"
import { Card, Checks, Choice, Field, Icon, Note, Page, Pair, Radios, Stepper, useApp } from "./ui.jsx"

// The step is part of the address, so the Back button goes one step back and not out of the app
export function Form({ step }) {
  const { state, today, change } = useApp()
  const [draft, setDraft] = useState(() => draftOf(state))
  const [problem, setProblem] = useState(null)
  const steps = stepsOf(draft, today)
  // After a reload the typed answers are gone, so start at the first page that still needs something
  const open = steps.findIndex((s) => problemOn(s, draft, today))
  const index = Math.min(Number(step) || 0, open < 0 ? steps.length - 1 : open)
  const page = steps[index], isLast = index === steps.length - 1
  // Kept outside the screen too, so a very fast tap never works with old answers
  const newest = useRef(draft)
  const set = (part) => {
    setProblem(null)
    newest.current = { ...newest.current, ...(typeof part === "function" ? part(newest.current) : part) }
    setDraft(newest.current)
  }

  async function next(event) {
    event.preventDefault()
    const found = problemOn(page, newest.current, today)
    setProblem(found)
    if (found) return
    if (index < stepsOf(newest.current, today).length - 1) return go(`edit/${index + 1}`)
    if (await change((s) => saveDraft(s, newest.current, today))) {
      // Asks the browser not to clear the data when space runs low
      navigator.storage?.persist?.().catch(() => {})
      go("targets")
    }
  }

  const Body = PAGES[page]
  return (
    <form onSubmit={next} noValidate>
      <header class="top"><div class="bar">
        {index > 0 ? <button type="button" class="plain" onClick={() => back(`edit/${index - 1}`)}><Icon name="back" />Back</button>
          : state.profile ? <button type="button" class="plain" onClick={() => back()}>Cancel</button> : <span />}
        <span class="note">Step {index + 1} of {steps.length}</span>
        <progress value={index + 1} max={steps.length} aria-hidden="true" />
      </div></header>
      <Body key={page} d={draft} set={set} />
      <div class="bottom">
        <p role="alert" class="problem small">{problem}</p>
        <button class="filled">{isLast ? "Finish" : "Next"}</button>
      </div>
    </form>
  )
}

const Welcome = ({ d, set }) => {
  const { state } = useApp()
  return (
    <Page title="Bowl n Body">
      <p>Meals that fit you.</p>
      {!state.profile && <InstallCard />}
      <Card><Field label="Your name (optional)" mode="text" value={d.name} maxLength="60" onInput={(name) => set({ name })} /></Card>
      <Card>
        <p>Your answers stay on this device.</p>
        <p>This app does not replace a doctor.</p>
        <a class="plain" href="#/privacy">Privacy</a>
      </Card>
      {!state.profile && <Card title="Used it before?"><OpenCopy /></Card>}
    </Page>
  )
}

const Health = ({ d, set }) => (
  <Page title="A few private questions">
    <Note>These keep the plan safe for you. Your answers stay on this device.</Note>
    {HEALTH.map(([flag, text, why]) => (
      <Card key={flag} data-id={flag}>
        <Pair legend={text} options={[[true, "Yes"], [false, "No"]]} value={d.answers[flag]} onPick={(v) => set((now) => ({ answers: { ...now.answers, [flag]: v } }))}><Note>{why}</Note></Pair>
      </Card>
    ))}
  </Page>
)

const months = Array.from({ length: 12 }, (_, i) => new Intl.DateTimeFormat(undefined, { month: "long", timeZone: "UTC" }).format(Date.UTC(2020, i)))
const BirthDate = ({ d, set }) => (
  <Page title="When were you born?">
    <Note>Age changes how much energy your body uses. The plan is for adults only.</Note>
    <Card>
      <Field label="Day" mode="numeric" value={d.day} maxLength="2" onInput={(day) => set({ day })} />
      <label class="field"><span>Month</span><span class="box">
        <select value={d.month} onChange={(e) => set({ month: e.currentTarget.value })}>
          <option value="">Choose</option>
          {months.map((name, i) => <option key={i} value={String(i + 1)}>{name}</option>)}
        </select>
      </span></label>
      <Field label="Year" mode="numeric" value={d.year} maxLength="4" onInput={(year) => set({ year })} />
    </Card>
  </Page>
)

const Body = ({ d, set }) => {
  const weight = d.units.pounds ? "lb" : "kg"
  return (
    <Page title="Your body and goal">
      <Card>
        <Radios legend="Sex for the formula" note="The calorie formula has two versions. Pick the one that fits your body best."
          options={[["male", "Male"], ["female", "Female"]]} value={d.sex} onPick={(sex) => set({ sex })} />
      </Card>
      <Card>
        <Pair legend="Height unit" hideLegend options={[[false, "cm"], [true, "ft and in"]]} value={d.units.inches} onPick={(inches) => set(switchUnits(d, { inches }))} />
        <Field label="Height" unit={d.units.inches ? "feet" : "cm"} value={d.height} onInput={(height) => set({ height })} />
        {d.units.inches && <Field label="Height" unit="inches" value={d.inches} onInput={(inches) => set({ inches })} />}
        <Field label="Waist (optional)" unit={d.units.inches ? "inches" : "cm"} value={d.waist} onInput={(waist) => set({ waist })} />
      </Card>
      <Card>
        <Pair legend="Weight unit" hideLegend options={[[false, "kg"], [true, "lb"]]} value={d.units.pounds} onPick={(pounds) => set(switchUnits(d, { pounds }))} />
        <Field label="Weight now" unit={weight} value={d.weight} onInput={(x) => set({ weight: x })} />
      </Card>
      <Card>
        <Radios legend="Your goal" options={[["lose", "Lose weight"], ["maintain", "Stay the same"], ["gain", "Gain weight"]]} value={d.goal} onPick={(goal) => set({ goal })} />
        {d.goal && d.goal !== "maintain" && <Field label="Goal weight" unit={weight} value={d.goalWeight} onInput={(goalWeight) => set({ goalWeight })} />}
      </Card>
    </Page>
  )
}

const list = (names) => Object.entries(names).map(([v, [title, detail]]) => [v, title, detail])
const Activity = ({ d, set }) => (
  <Page title="How active are you?">
    <Note>Not sure? Pick the lower one. A level that is too high gives you too many calories.</Note>
    <Card><Radios legend="Activity level" hideLegend options={list(ACTIVITY)} value={d.activity} onPick={(activity) => set({ activity })} /></Card>
    <Card>
      <Stepper name="lifting days" label={`Lifting days a week: ${d.liftDays}`} value={d.liftDays} min={0} max={7} onChange={(liftDays) => set({ liftDays })} />
      <Stepper name="cardio days" label={`Cardio days a week: ${d.cardioDays}`} value={d.cardioDays} min={0} max={7} onChange={(cardioDays) => set({ cardioDays })} />
      {d.cardioDays > 0 && <Field label="Type of cardio (optional)" mode="text" maxLength="60" value={d.cardioType} onInput={(cardioType) => set({ cardioType })} />}
    </Card>
    <Card>
      <Field label="Active calories from a watch (optional)" unit="a day" value={d.watchCalories} onInput={(watchCalories) => set({ watchCalories })} />
      <Note>If you fill this in, we use it in place of your activity level. Use your usual day, and the active number, not the total. Watches often read high, so we count 80 in 100 of it.</Note>
    </Card>
  </Page>
)

const Food = ({ d, set }) => (
  <Page title="How do you eat?">
    <Card><Radios legend="Diet type" options={list(DIET_NAMES)} value={d.diet} onPick={(diet) => set({ diet })} /></Card>
    <Card>
      <Checks legend="Allergies" note="We leave out foods with these. If yours is not listed, check every ingredient yourself."
        options={ALLERGIES} value={d.allergies} onChange={(allergies) => set({ allergies })} />
    </Card>
    <Card><Dislikes chosen={d.dislikes} onChange={(dislikes) => set({ dislikes })} /></Card>
    <Card>
      <Checks legend="Your kitchen" options={TOOLS} value={d.tools} onChange={(tools) => set({ tools })} />
      <Stepper name="cooking time" label={`Cooking time: ${d.cookMinutes} minutes a day`} value={d.cookMinutes} min={LIMITS.cookMinutes[0]} max={LIMITS.cookMinutes[1]} step={10}
        onChange={(cookMinutes) => set({ cookMinutes })} />
    </Card>
    <Card>
      <Field label="Food budget (optional)" unit="USD a month" value={d.budget} onInput={(budget) => set({ budget })} />
      <Stepper name="people eating" label={`People eating: ${d.people}`} value={d.people} min={1} max={12} onChange={(people) => set({ people })} />
    </Card>
  </Page>
)

function Dislikes({ chosen, onChange }) {
  const { data } = useApp()
  const [open, setOpen] = useState(false)
  const [search, setSearch] = useState("")
  const foods = Object.values(data.foods).filter((f) => f.name.toLowerCase().includes(search.trim().toLowerCase())).sort((a, b) => a.name.localeCompare(b.name))
  return (
    <>
      <h2>Foods you do not like</h2>
      <button type="button" class="tonal" aria-expanded={open} onClick={() => setOpen(!open)}>
        {open ? "Close the list" : chosen.length ? `${chosen.length} chosen` : "Choose foods"}
      </button>
      {open && <>
        <Field label="Search foods" type="search" mode="search" value={search} onInput={setSearch} onKeyDown={(e) => e.key === "Enter" && e.preventDefault()} />
        <div class="choices" role="group" aria-label="Foods to skip">
          {foods.map((f) => <Choice key={f.id} id={f.id} title={f.name} checked={chosen.includes(f.id)}
            onChange={() => onChange(chosen.includes(f.id) ? chosen.filter((x) => x !== f.id) : [...chosen, f.id])} />)}
        </div>
      </>}
    </>
  )
}

const PAGES = { welcome: Welcome, health: Health, birthDate: BirthDate, body: Body, activity: Activity, food: Food }
