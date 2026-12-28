import { useState } from "preact/hooks"
import { InstallCard } from "./install.jsx"
import { defaultUnits, readCopy } from "./person.js"
import { go } from "./router.js"
import { stopAll } from "./timers.js"
import { Card, Confirm, giveFile, Note, Page, Pair, useApp } from "./ui.jsx"

// showsNumbers is false for people who asked for no numbers. Nothing here may show them one
export function Settings({ showsNumbers }) {
  const { state, change, erase } = useApp()
  const [asking, setAsking] = useState(false)
  const units = state.units ?? defaultUnits()
  const set = (part) => change((s) => { s.units = { ...units, ...part } })
  return (
    <Page title="Settings">
      <InstallCard />
      {showsNumbers && (
        <Card title="Units">
          <Pair legend="Weight" options={[[false, "Kilograms"], [true, "Pounds"]]} value={units.pounds} onPick={(pounds) => set({ pounds })} />
          <Pair legend="Height and waist" options={[[false, "Centimeters"], [true, "Feet and inches"]]} value={units.inches} onPick={(inches) => set({ inches })} />
        </Card>
      )}
      <Card title="Your data">
        <button class="tonal" onClick={() => giveFile(new Blob([JSON.stringify(state, null, 2)], { type: "application/json" }), "bowl-n-body-data.json")}>Save a copy</button>
        <Note>The copy holds your health answers, so only send it to people you trust. Photos are not in it. You can save each one from its own page.</Note>
        <OpenCopy />
        <button class="plain danger" onClick={() => setAsking(true)}>Delete all data</button>
      </Card>
      <Card>
        <a class="plain" href="#/privacy">Privacy</a>
        <a class="plain" href="#/sources">How this works and sources</a>
      </Card>
      <Note>Bowl n Body gives general food information. It does not replace a doctor. Check with your doctor before you change how you eat.</Note>
      {asking && <Confirm title="Delete all your data?" text="This removes your answers, plans, weights and photos from this device. It cannot be undone." yes="Delete everything" danger
        onClose={() => setAsking(false)} onYes={async () => { if (await erase()) { stopAll(); go("edit/0") } }} />}
    </Page>
  )
}

// Also on the first page, so a copy can be moved to a new device or to the home screen app
export function OpenCopy() {
  const { state, today, change, data } = useApp()
  const [copy, setCopy] = useState(null)
  const [failed, setFailed] = useState(false)
  async function read(event) {
    const input = event.currentTarget, file = input.files[0]
    if (!file) return
    setFailed(false)
    try {
      if (file.size > 20_000_000) throw new Error("too big")
      const next = readCopy(await file.text(), data, today)
      if (state.profile) setCopy(next)
      else use(next)
    } catch { setFailed(true) }
    input.value = ""
  }
  const use = async (next) => { if (await change((s) => { Object.assign(s, next) })) go("today") }
  return (
    <>
      <label class="tonal" style="position: relative">Open a saved copy<input type="file" accept="application/json,.json" onChange={read} style="position: absolute; inset: 0; width: 100%; opacity: 0" /></label>
      {failed && <p role="alert" class="problem">That file is not a copy from this web app.</p>}
      {copy && <Confirm title="Use this copy?" text="It replaces your answers, plans and weights on this device. Photos stay." yes="Use the copy" onClose={() => setCopy(null)} onYes={() => use(copy)} />}
    </>
  )
}

// Keep this the same as docs/PRIVACY.md
export const Privacy = () => (
  <Page title="Privacy">
    <Card>
      <p>Your answers, plans, weights and photos stay in this browser on this device. We never get them.</p>
      <p>There is no account, no ads and no tracking.</p>
      <p>If you clear your browser data or lose the device, your data is gone. Save a copy in Settings to keep it safe.</p>
      <p>A copy only leaves the device when you save or share it yourself.</p>
      <p>You can delete everything at any time in Settings.</p>
    </Card>
    <Card title="The assistant">
      <p>The assistant is the only part that sends something, and only after you agree. It sends what you type, your planned meals, the recipes that fit your diet and the list of foods in the app.</p>
      <p>It goes to our server at Cloudflare and then to Claude, an AI made by Anthropic. Our server does not store it. Anthropic may keep it for a limited time under its own rules.</p>
      <p>The app does not add your name, age, weight, health answers, allergies or photos. Please do not type them in the chat.</p>
    </Card>
    <Card title="The web address">
      <p>Cloudflare delivers this web app, so like any website it sees your network address when the app loads. Our server uses the address for a moment to stop too many questions, and does not store it.</p>
    </Card>
  </Page>
)

const NUMBERS = [
  ["Calories your body uses", "We use the Mifflin St Jeor formula with your age, sex, height and weight, then multiply by how active you are. If you enter active calories from a watch, we add 80 in 100 of them instead, plus 10 in 100 for digesting food. It is an estimate. Your real number can be higher or lower.", "Mifflin and others, 1990", "https://pubmed.ncbi.nlm.nih.gov/2305711/"],
  ["Lowest calories we show", "We stay at or above 1200 calories for women and 1500 for men, unless your body uses less than that.", "Adult weight guideline, 2013", "https://pmc.ncbi.nlm.nih.gov/articles/PMC5819889"],
  ["Slow weight loss", "Losing about 1 to 2 pounds a week is easier to keep off.", "CDC, steps for losing weight", "https://www.cdc.gov/healthy-weight-growth/losing-weight/index.html"],
  ["Healthy weight range", "We do not plan weight loss under a body mass index of 18.5.", "CDC, adult BMI categories", "https://www.cdc.gov/bmi/adult-calculator/bmi-categories.html"],
  ["Protein", "We use 1.4 to 1.8 grams for each kilogram of your goal weight.", "Sports nutrition society, 2017", "https://pubmed.ncbi.nlm.nih.gov/28642676/"],
  ["Fiber", "We aim for 14 grams for every 1000 calories, and at least 25 grams.", "Dietary Guidelines for Americans", "https://www.dietaryguidelines.gov/"],
  ["Food values", "Most values match the USDA food database. Brands differ, so check your labels.", "USDA FoodData Central", "https://fdc.nal.usda.gov/"],
]
const SAFETY = [
  ["Cooking meat safely", "Cook poultry to 165 F and check it with a thermometer.", "USDA safe temperature chart", "https://www.fsis.usda.gov/food-safety/safe-food-handling-and-preparation/food-safety-basics/safe-temperature-chart"],
  ["Cooking beans safely", "Raw or undercooked kidney beans can make you sick.", "FDA, natural toxins in food", "https://www.fda.gov/food/chemical-contaminants-pesticides/natural-toxins-food"],
]
export const Sources = ({ showsNumbers }) => (
  <Page title="How this works and sources">
    <p>These are general guides, not medical advice. Check with your doctor before you make health choices.</p>
    {[...(showsNumbers ? NUMBERS : []), ...SAFETY].map(([title, text, link, url]) => (
      <Card key={title} title={title}><p>{text}</p><a class="plain" href={url} target="_blank" rel="noreferrer">{link}</a></Card>
    ))}
  </Page>
)
