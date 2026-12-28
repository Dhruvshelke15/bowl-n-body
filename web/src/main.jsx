import { render } from "preact"
import { useCallback, useEffect, useState } from "preact/hooks"
import { Assistant } from "./assistant.jsx"
import { withPrices } from "./core/data.js"
import * as Day from "./day.js"
import { bundled } from "./food-data.js"
import { Form } from "./form.jsx"
import { Gate, Help } from "./gates.jsx"
import { EditFood, Grocery } from "./grocery.jsx"
import { InstallPopup } from "./install.jsx"
import { requestOf, resultOf } from "./person.js"
import { CHOICE_TEXT, SLOT_NAMES, and, replaceWeek, weekOf } from "./plan.js"
import { freshSeed, runJob } from "./planning.js"
import { History, Log, Progress } from "./progress.jsx"
import { Photo } from "./photos.jsx"
import { Recipe, RecipeList } from "./recipe.jsx"
import { useRoute } from "./router.js"
import { Privacy, Settings, Sources } from "./settings.jsx"
import * as store from "./store.js"
import { Details, Targets } from "./targets.jsx"
import { stopTimer, useTimers } from "./timers.js"
import { Meal, Plan, Swap, Today } from "./today.jsx"
import { App, Card, Icon, Page, SubBar, useApp } from "./ui.jsx"
import "./style.css"

function Root() {
  const [state, setState] = useState()
  const [broken, setBroken] = useState(false)
  const [unsaved, setUnsaved] = useState(false)
  const [today, setToday] = useState(() => Day.today())
  const [update, setUpdate] = useState(null)
  const route = useRoute()

  useEffect(() => {
    const read = () => store.load().then(setState, () => setBroken(true))
    read()
    const newDay = () => { if (document.visibilityState === "visible") setToday(Day.today()) }
    const clock = setInterval(newDay, 60000)
    document.addEventListener("visibilitychange", newDay)
    const stop = store.onOtherTab(read)
    watchUpdates(setUpdate)
    return () => { clearInterval(clock); document.removeEventListener("visibilitychange", newDay); stop() }
  }, [])

  // True when it was saved. A failure keeps what was there before
  const change = useCallback(async (edit) => {
    setUnsaved(false)
    try { setState(await store.change(edit)); return true } catch { setUnsaved(true); return false }
  }, [])
  const erase = useCallback(async () => {
    setUnsaved(false)
    try { await store.eraseAll(); setState(store.empty()); return true } catch { setUnsaved(true); return false }
  }, [])

  if (broken) return <Page title="Your data could not be opened"><p>Close the app and open it again. Your data has not been deleted. A private window may block saving.</p></Page>
  if (!state) return null
  const data = withPrices(bundled, state.prices)
  return (
    <App.Provider value={{ state, today, change, erase, data }}>
      {unsaved && <div class="banner"><p role="alert" class="problem">That could not be saved. Try again.</p></div>}
      {update && <div class="banner"><Card><p>A new version is ready.</p><button class="tonal" onClick={update}>Update now</button></Card></div>}
      <TimerBanner />
      <InstallPopup />
      {screenFor(route[0], route.slice(1), { state, today, data })}
    </App.Provider>
  )
}

function TimerBanner() {
  const done = [...useTimers()].filter(([, t]) => t.done)
  return (
    <div role="status">
      {done.map(([id, t]) => <div key={id} class="banner"><div class="soft row"><span>Timer done: {t.dish}</span><button class="plain" onClick={() => stopTimer(id)}>Clear</button></div></div>)}
    </div>
  )
}

// The gates come first. A person behind one can not reach a page with numbers, not even by typing its address
function screenFor(page, rest, { state, today, data }) {
  const key = [page, ...rest].join("/")
  if (page === "privacy") return <Sub key={key}><Privacy /></Sub>
  const result = resultOf(state, today)
  if (!result || page === "edit") return <Form key="form" step={rest[0]} />
  const isOk = result.status === "ok"
  if (page === "settings") return <Sub key={key}><Settings showsNumbers={result.status !== "no_numbers"} /></Sub>
  if (page === "help") return <Sub key={key}><Help canReport={result.status !== "no_numbers"} /></Sub>
  if (page === "sources") return <Sub key={key}><Sources showsNumbers={result.status !== "no_numbers"} /></Sub>
  if (!isOk) {
    if (result.status === "no_numbers" && state.profile.diet) {
      if (page === "recipes") return <Sub key={key}><RecipeList /></Sub>
      if (page === "recipe" && data.byId[rest[0]]) return <Sub key={key}><Recipe id={rest[0]} /></Sub>
    }
    return <><MainBar /><Gate result={result} /></>
  }
  return <Main key="main" page={page} rest={rest} targets={result.targets} />
}

const Sub = ({ children }) => <><SubBar />{children}</>
const MainBar = () => (
  <header class="top"><div class="bar">
    <a class="plain" href="#/edit/0">Edit answers</a>
    <div><a class="plain" href="#/settings">Settings</a><a class="plain" href="#/help">Help</a></div>
  </div></header>
)

const TABS = { today: "Today", plan: "Plan", grocery: "Grocery", progress: "Progress", targets: "Targets" }

// Only opened when every safety gate has passed
function Main({ page, rest, targets }) {
  const { week, noPlan, newWeek } = useWeek(targets)
  const key = [page, ...rest].join("/")
  const [day, slot] = (rest[0] ?? "").split("-")
  const ref = { day: Number(day), slot }
  const isMeal = week && week.days[ref.day] && SLOT_NAMES[slot]
  const sub = {
    details: () => <Details targets={targets} />,
    meal: () => isMeal && <Meal week={week} at={ref} />,
    swap: () => isMeal && !week.locked.has(rest[0]) && <Swap week={week} at={ref} />,
    food: () => week && <EditFood week={week} id={rest[0]} />,
    log: () => <Log kind={rest[0] === "waist" ? "waist" : "weight"} />,
    history: () => <History kind={rest[0] === "waist" ? "waist" : "weight"} />,
    photo: () => <Photo id={Number(rest[0])} />,
    assistant: () => <Assistant week={week} />,
  }[page]?.()
  if (sub) return <Sub key={key}>{sub}</Sub>
  const tab = TABS[page] ? page : "today"
  return (
    <div class="has-tabs">
      <MainBar />
      <div key={tab}>
        {tab === "targets" ? <Targets targets={targets} /> : tab === "progress" ? <Progress />
          : !week ? noPlan : tab === "plan" ? <Plan week={week} onNewWeek={newWeek} /> : tab === "grocery" ? <Grocery week={week} /> : <Today week={week} />}
      </div>
      <nav class="tabs" aria-label="Main"><ul>
        {Object.entries(TABS).map(([id, name]) => <li key={id}><a href={`#/${id}`} aria-current={id === tab ? "page" : undefined}><Icon name={id} />{name}</a></li>)}
      </ul></nav>
    </div>
  )
}

// The week for the answers now. Makes one when it is missing
function useWeek(targets) {
  const { state, today, change, data } = useApp()
  const request = requestOf(state.profile, targets)
  const week = weekOf(state, request, today, data)
  const id = JSON.stringify([request, today])
  const [trouble, setTrouble] = useState(null)
  const [again, setAgain] = useState(0)

  async function make(seed, isLive) {
    setTrouble(null)
    let result
    try { result = await runJob("plan", state.prices, { request, seed }) } catch { result = { status: "failed" } }
    // The answers may have changed while this ran
    if (!isLive()) return
    const plan = result.status === "week" ? result : null
    if (!plan) setTrouble({ id, ...result })
    const saved = result.status === "failed" || await change((s) => { replaceWeek(s, data, plan, request, today) })
    if (!saved) setTrouble({ id, status: "failed" })
  }
  useEffect(() => {
    if (week) return
    let live = true
    make(BigInt(today), () => live)
    return () => { live = false }
  }, [id, !week, again])

  return { week, newWeek: () => make(freshSeed(), () => true), noPlan: <NoPlan trouble={trouble?.id === id ? trouble : null} onRetry={() => setAgain(again + 1)} /> }
}

function NoPlan({ trouble, onRetry }) {
  if (!trouble) return <main class="page"><p role="status" class="center">Planning your week</p></main>
  if (trouble.status === "failed") return <Page title="Your plan is not saved"><button class="filled" onClick={onRetry}>Try again</button></Page>
  const few = trouble.status === "too_few"
  return (
    <Page title={few ? "Not enough recipes yet" : "We could not find enough food"}>
      <p>{few ? `We could not fill ${and(trouble.slots)} with the foods and tools you picked.` : "Every week we tried had too little food in it, so we did not use it."}</p>
      <Card title="What can help">{trouble.choices.map((c) => <p key={c}>{CHOICE_TEXT[c]}</p>)}</Card>
      <a class="filled" href="#/edit/0">Edit answers</a>
    </Page>
  )
}

// Gives a function that switches to a new version, once one has been downloaded
function watchUpdates(onReady) {
  if (!import.meta.env.PROD || !navigator.serviceWorker) return
  let asked = false
  navigator.serviceWorker.addEventListener("controllerchange", () => { if (asked) location.reload() })
  navigator.serviceWorker.register("/sw.js").then((reg) => {
    const ready = (worker) => { if (worker && navigator.serviceWorker.controller) onReady(() => () => { asked = true; worker.postMessage("update") }) }
    ready(reg.waiting)
    reg.addEventListener("updatefound", () => {
      const worker = reg.installing
      worker.addEventListener("statechange", () => { if (worker.state === "installed") ready(worker) })
    })
    document.addEventListener("visibilitychange", () => { if (document.visibilityState === "visible") reg.update().catch(() => {}) })
  }).catch(() => {})
}

render(<Root />, document.getElementById("app"))
