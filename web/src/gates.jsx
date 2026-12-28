import { useState } from "preact/hooks"
import { CLINICAL } from "./core/targets.js"
import { latest } from "./person.js"
import { and } from "./plan.js"
import { go } from "./router.js"
import { Card, Note, Page, useApp } from "./ui.jsx"

const CONDITIONS = { diabetes_medication: "insulin or diabetes medicine", kidney_disease: "kidney disease", heart_disease: "heart disease", blood_thinner: "blood thinners" }

// Shows whatever the rules returned. There is no gate logic here.
// Never put a calorie, macro, weight or target on these pages
export function Gate({ result }) {
  const { state, change } = useApp()
  const { profile } = state
  if (result.status === "no_numbers") {
    return (
      <Page title="We are glad you are here">
        <Card><p>You deserve support that fits you. A doctor or dietitian can help you with food in a safe way. You can still use our recipes. They have no nutrition numbers.</p></Card>
        {/* The form can stop before the food page, and then nothing can be filtered yet */}
        {profile.diet ? <a class="filled" href="#/recipes">See recipes</a> : <a class="filled" href="#/edit/0">Choose your diet to see recipes</a>}
      </Page>
    )
  }
  if (result.status === "needs_clinician") {
    const told = and(CLINICAL.filter((f) => profile.flags.includes(f)).map((f) => CONDITIONS[f]))
    return (
      <Page title="Check with your doctor first">
        <Card><p>You told us about {told}. Changing how you eat can affect this. Ask your doctor or dietitian if a diet change is okay for you.</p></Card>
        <button class="filled" onClick={() => change((s) => { if (!s.profile.flags.includes("clinician_ok")) s.profile.flags.push("clinician_ok") })}>My doctor agreed to a diet change</button>
        <Note>Only tap this if you have talked to them about everything listed here.</Note>
      </Page>
    )
  }
  if (result.reason === "under_18") {
    return <Page title="This plan is for adults"><Card><p>Your body is still growing, so it needs a different kind of advice. Talk to a parent and a doctor about food and your goals.</p></Card></Page>
  }
  if (result.reason === "pregnant_or_breastfeeding") {
    return <Page title="Talk to your doctor about food"><Card><p>Your body needs more right now. Your doctor can tell you what is right for you and your baby.</p></Card></Page>
  }
  return (
    <Page title="Losing weight is not a safe goal here">
      <Card><p>Your weight now or your goal weight is under the healthy range for your height. You can stay at your weight now, or change your goal in your answers.</p></Card>
      <button class="filled" onClick={() => change((s) => {
        const { kg } = latest(s.weights)
        Object.assign(s.profile, { goal: "maintain", goalKg: kg, targetKg: kg, adjustment: 0, dietStart: null })
      })}>Stay at my weight</button>
    </Page>
  )
}

const SIGNS = ["Dizziness or fainting", "Hair falling out in patches, or heavy shedding for months", "Missed periods",
  "Constant tiredness, or feeling cold all the time", "Lifts dropping fast week after week", "Thinking about food all the time, or binge eating"]

export function Help({ canReport }) {
  const { change } = useApp()
  const [busy, setBusy] = useState(false)
  async function report() {
    setBusy(true)
    if (await change((s) => { if (!s.profile.flags.includes("eating_disorder_history")) s.profile.flags.push("eating_disorder_history") })) go("today")
    setBusy(false)
  }
  return (
    <Page title="Stop and see a doctor if you notice">
      <Card><ul class="signs">{SIGNS.map((s) => <li key={s}>{s}</li>)}</ul></Card>
      {canReport && (
        <Card title="Is food on your mind all the time, or are you binge eating?">
          <Note>It happens to many people, and help works. We can hide all the numbers for you.</Note>
          <button class="tonal" disabled={busy} onClick={report}>Yes, hide the numbers</button>
        </Card>
      )}
    </Page>
  )
}
