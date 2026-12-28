import { useEffect, useRef, useState } from "preact/hooks"
import { isSafeReply, needsCare } from "./core/assistant.js"
import { cookMinutes, groceryList } from "./core/week.js"
import * as Day from "./day.js"
import { DIET_NAMES } from "./person.js"
import { and, applySwap, dollars, line, mealAt, mealMacros, mealNames, mealTitle, MISS_TEXT, questionFor, replaceWeek, sideText } from "./plan.js"
import { freshSeed, runJob } from "./planning.js"
import { back } from "./router.js"
import { Card, Icon, Note, Page, useApp } from "./ui.jsx"

const IDEAS = ["Swap today's dinner", "Make a cheaper week", "A week with more protein", "A week with less cooking"]
// Kinds of food that are part of the diet type now
const DINNERS = {
  non_vegetarian: ["meat or fish", "egg", "vegetarian", "vegan"], eggetarian: ["egg", "vegetarian", "vegan"], vegetarian: ["vegan"], vegan: [], jain: [],
}
const dietName = (diet) => DIET_NAMES[diet][0]

export function Assistant({ week }) {
  const { state } = useApp()
  return state.profile.assistantAllowed ? <Chat week={week} /> : <Consent />
}

function Consent() {
  const { change } = useApp()
  return (
    <Page title="Meet the assistant">
      <p>Ask for changes in your own words. You see each change first, and nothing happens until you tap Apply.</p>
      <Card title="What is sent"><p>What you type, your planned meals, and the names of recipes that fit your diet. They go over the internet to our server and to Claude, an AI made by Anthropic.</p></Card>
      <Card title="What stays on your device"><p>Your name, age, weight, health answers, allergies and photos. Please do not type them in the chat.</p></Card>
      <Note>AI can be wrong. It is not a doctor, and it can not change your calorie target or allergies.</Note>
      <button class="filled" onClick={() => change((s) => { s.profile.assistantAllowed = true })}>Agree and start</button>
      <button class="tonal" onClick={() => back()}>Not now</button>
    </Page>
  )
}

async function ask(question, signal) {
  const response = await fetch("/ask", { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(question),
    credentials: "omit", cache: "no-store", signal: AbortSignal.any([signal, AbortSignal.timeout(45000)]) })
  if (response.status === 429) return { message: "That was a lot of questions at once. Wait a minute and try again." }
  if (!response.ok) throw new Error("no answer")
  const reply = await response.json()
  if (typeof reply?.message !== "string") throw new Error("no answer")
  return reply
}

// The chat is never saved. It is gone when this page closes
function Chat({ week }) {
  const { state, today, change, data } = useApp()
  const [lines, setLines] = useState([])
  const [offer, setOffer] = useState(null)
  const [care, setCare] = useState(false)
  const [busy, setBusy] = useState(false)
  const [text, setText] = useState("")
  const work = useRef(), lastQuestion = useRef()
  useEffect(() => () => work.current?.abort(), [])
  // Keep the last question at the top, so a long answer is read from its start
  useEffect(() => { lastQuestion.current?.scrollIntoView({ block: "start" }) }, [lines.length])
  const say = (words) => setLines((all) => [...all, { fromUser: false, text: words }])

  async function send(typed) {
    const words = typed.trim().slice(0, 500)
    if (!words || busy) return
    setText("")
    setOffer(null)
    setCare(false)
    const all = [...lines, { fromUser: true, text: words }]
    setLines(all)
    // Stays on the device
    if (needsCare(words)) return setCare(true)
    if (!week) return say("Your plan is not ready yet. Try again in a moment.")
    // Words that needed care are never sent later either
    const turns = all.filter((l) => !needsCare(l.text)).slice(-6).map((l) => ({ fromUser: l.fromUser, text: l.text.slice(0, 1000) }))
    const { signal } = (work.current = new AbortController())
    setBusy(true)
    try { await handle(await ask(questionFor(turns, week), signal), signal) } catch {
      if (!signal.aborted) say("The assistant could not answer. Check your internet and try again.")
    }
    if (!signal.aborted) setBusy(false)
  }

  async function handle({ message, action }, signal) {
    if (!action) return say(isSafeReply(message) ? message : "I can not help with numbers. Your Targets tab has yours.")
    if (action.type === "care") return setCare(true)
    const eatenToday = week.saved[week.todayIndex].meals.filter((m) => m.eaten).map((m) => m.meal)
    const { days, locked, request } = week
    const proposal = await runJob("propose", state.prices, { action, days, locked, eatenToday, request, seed: freshSeed() })
    if (signal.aborted) return
    const none = {
      locked: "That meal is already eaten or in the past, so it can not change.",
      outside_diet: `Your diet type is ${dietName(request.diet)}, so one meal can not be that. You can switch the whole week instead.`,
      nothing_fits: action.type === "week" ? "There are not enough recipes for that with your cooking time, tools and allergies."
        : "Nothing fits your calories, protein, diet and cooking time for that. Try asking another way.",
      not_understood: "I did not understand that. Try naming a meal, a food or a budget.",
    }[proposal.status]
    if (none) return say(none)
    say(isSafeReply(message) ? message : "Here is what I found.")
    setOffer({ ...proposal, week })
  }

  // The plan may have moved on since the offer was made, such as after midnight
  async function apply(edit) {
    setOffer(null)
    if (!week || JSON.stringify(week.saved) !== JSON.stringify(offer.week.saved) || week.today !== offer.week.today || JSON.stringify(week.request) !== JSON.stringify(offer.week.request)) {
      return say("Your plan changed, so please ask again.")
    }
    say(await change(edit) ? "Done. Your plan and grocery list are updated." : "That could not be saved. Try again.")
  }

  const idea = (words) => <button key={words} class="tonal" onClick={() => send(words)}>{words}</button>
  const lastMine = lines.findLastIndex((l) => l.fromUser)
  return (
    <>
      <Page title="Assistant">
        {!lines.length && <h2>What would you like to change?</h2>}
        <div class="chat" role="log">
          {lines.map((l, i) => <p key={i} ref={i === lastMine ? lastQuestion : null} class={`bubble${l.fromUser ? " mine" : ""}`} style="scroll-margin-top: 4.5rem"><span class="hidden">{l.fromUser ? "You: " : "Assistant: "}</span>{l.text}</p>)}
        </div>
        {care && (
          <Card title="That sounds hard">
            <p>You deserve support with this. Please talk to a doctor, or someone you trust. If you might hurt yourself, call your local emergency number now. In the US you can call or text 988.</p>
            <a class="tonal" href="#/help">We can also hide all the numbers</a>
          </Card>
        )}
        {offer?.status === "swap" && <SwapOffer offer={offer} onApply={(o) => apply((s) => { applySwap(s, week, o) })} />}
        {offer?.status === "week" && <WeekOffer offer={offer} onApply={() => apply((s) => {
          const { request, plan } = offer
          Object.assign(s.profile, { diet: request.diet, dislikes: request.dislikes, cookMinutes: request.cookMinutes, monthlyBudget: request.monthlyBudget })
          replaceWeek(s, data, plan, request, today)
        })} />}
        {offer && <button class="tonal" onClick={() => setOffer(null)}>No thanks</button>}
        {busy && <p role="status" class="center note">Thinking</p>}
        {/* Always there when nothing is waiting for an answer */}
        {!offer && !busy && !care && week && <>
          {IDEAS.map(idea)}
          {DINNERS[week.request.diet].map((kind) => idea(`Make today's dinner ${kind}`))}
          <h2>Switch the whole week</h2>
          {Object.keys(DIET_NAMES).filter((d) => d !== week.request.diet).map((d) => idea(`Switch my week to ${dietName(d).toLowerCase()}`))}
        </>}
      </Page>
      <form class="bottom" onSubmit={(e) => { e.preventDefault(); send(text) }}>
        <div class="ask">
          <textarea rows="1" maxLength="500" aria-label="Ask for a change" placeholder="Ask for a change" value={text} onInput={(e) => setText(e.currentTarget.value)}
            onKeyDown={(e) => { if (e.key === "Enter" && !e.shiftKey && !e.isComposing) { e.preventDefault(); send(text) } }} />
          <button class="round solid" aria-label="Send" disabled={busy || !text.trim()}><Icon name="up" /></button>
        </div>
      </form>
    </>
  )
}

const Side = ({ label, title, rows }) => <div data-id={`offer-${label.toLowerCase()}`}><h3 class="small">{label}: {title}</h3>{rows.filter(Boolean).map((r) => <p key={r} class="small">{r}</p>)}</div>

function SwapOffer({ offer: { ref, options, exact, week }, onApply }) {
  const { data } = week, old = mealAt(week.days, ref)
  return (
    <>
      {!exact && <p>That does not fit your day. These do.</p>}
      {options.map((o) => (
        <Card key={o.id}>
          <Note>Change {mealNames(week, o.changed)}</Note>
          <Side label="Now" title={mealTitle(data, old)} rows={[line(mealMacros(data, old))]} />
          <Side label="New" title={mealTitle(data, o.meal)} rows={[sideText(data, o.meal), line(o.macros)]} />
          <button class="filled" onClick={() => onApply(o)}>Apply<span class="hidden"> {mealTitle(data, o.meal)}</span></button>
        </Card>
      ))}
    </>
  )
}

function WeekOffer({ offer: { plan, request: next, missing, week }, onApply }) {
  const { data, request: old } = week
  const names = (ids) => and(ids.map((id) => data.foods[id].name).sort())
  const skipped = next.dislikes.filter((id) => !old.dislikes.includes(id)), allowed = old.dislikes.filter((id) => !next.dislikes.includes(id))
  const changes = [
    next.diet !== old.diet && `Change your diet from ${dietName(old.diet)} to ${dietName(next.diet)}`,
    skipped.length > 0 && `Skip ${names(skipped)}`,
    allowed.length > 0 && `Allow ${names(allowed)}`,
    next.cookMinutes !== old.cookMinutes && `Cook up to ${next.cookMinutes} minutes a day`,
    next.monthlyBudget !== old.monthlyBudget && `Food budget ${dollars(next.monthlyBudget)} a month`,
  ].filter(Boolean)
  const summary = (days) => {
    const mean = (f) => days.reduce((sum, d, i) => sum + f(d, i), 0) / days.length
    const macros = Object.fromEntries(["cal", "protein", "carbs", "fiber"].map((k) => [k, mean((d) => d.macros[k])]))
    const bill = groceryList(data, days, old.people, {}).reduce((sum, l) => sum + l.costToBuy, 0)
    return [line(macros), `Cooking ${Math.floor(mean((_, i) => cookMinutes(data, days, i)))} minutes`, `Groceries for the week ${dollars(bill)}`]
  }
  return (
    <Card>
      {changes.map((c) => <h2 key={c}>{c}</h2>)}
      {next.diet !== old.diet && <Note>This also changes your diet type in your answers. Allergies stay the same.</Note>}
      <Side label="Now" title="average day" rows={summary(week.days)} />
      <Side label="New" title="average day" rows={summary(plan.days)} />
      {missing.length > 0 && <Note>These did not fit: {and(missing.map((id) => data.byId[id].name))}.</Note>}
      {plan.misses.map((m) => <Note key={m}>{MISS_TEXT[m]}</Note>)}
      <hr class="rule" />
      {plan.days.map((d, i) => <div key={i}><h3 class="small">{Day.name(Day.adding(i, week.today), week.today)}</h3><Note>{d.meals.map((m) => mealTitle(data, m)).join(". ")}</Note></div>)}
      <Note>Your swaps will be replaced. Meals you already ate stay.</Note>
      <button class="filled" onClick={onApply}>Apply</button>
    </Card>
  )
}
