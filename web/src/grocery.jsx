import { useState } from "preact/hooks"
import { weeklyBudget } from "./core/planner.js"
import { groceryList, groceryNeeds, savingTips } from "./core/week.js"
import { bundled } from "./food-data.js"
import { number } from "./person.js"
import { and, dollars, editGrocery, grams, plain } from "./plan.js"
import { back } from "./router.js"
import { Card, Choice, Field, Icon, Note, Page, Row, useApp } from "./ui.jsx"

const AISLES = ["Produce", "Meat", "Dairy, eggs and tofu", "Bakery", "Frozen", "Pantry"]
const listFor = (state, week) => groceryList(week.data, week.days, week.request.people,
  Object.fromEntries(state.groceries.filter((g) => g.weekStart === week.start).map((g) => [g.foodId, g])))

export function Grocery({ week }) {
  const { state } = useApp()
  const { people } = week.request, { foods, byId } = week.data
  const list = listFor(state, week)
  const sum = (f) => list.reduce((total, l) => total + f(l), 0)
  const used = week.days.reduce((total, d) => total + d.cost, 0) * people
  const weekly = weeklyBudget(week.request), budget = weekly == null ? null : weekly * people
  const isOver = budget != null && used > budget
  const tips = isOver ? savingTips(week.data, groceryNeeds(week.data, week.days, 1), week.request) : []
  const spices = [...new Set(week.days.flatMap((d) => d.meals.flatMap((m) => byId[m.recipeId]?.spices ?? [])))].sort()
  // Food nobody has to buy goes last, so the list stays about shopping
  const atHome = list.filter((l) => l.isDone && l.bought === 0)
  const shopping = list.filter((l) => !l.isDone || l.bought > 0)
  return (
    <Page title="Grocery list">
      <Note>{people === 1 ? "For your week, for 1 person." : `For your week, for ${people} people who eat the same amounts.`}</Note>
      <Card>
        <dl class="rows">
          <Row id="total-store" name="At the store">{dollars(sum((l) => l.costToBuy + l.costBought))}</Row>
          <Row id="total-left" name="Still to buy">{dollars(sum((l) => l.costToBuy))}</Row>
          <Row id="total-used" name="Food you use this week">{dollars(used)}</Row>
          {budget != null && <Row id="total-budget" name="Your budget for a week">{dollars(budget)}</Row>}
        </dl>
        <Note>The store total is higher because you buy whole packs. Dry and frozen food that is left goes into your next list.</Note>
      </Card>
      {isOver && (
        <Card title="This week is over your budget">
          {tips.length ? <>
            <p>These swaps usually cost less:</p>
            {tips.map((t) => <p key={t.from}>{foods[t.from].name} to {foods[t.to].name}</p>)}
            <Note>Skip foods in Edit answers, or make a new week in the Plan tab.</Note>
          </> : <p>Try a new week in the Plan tab, or change your budget.</p>}
        </Card>
      )}
      {AISLES.map((aisle) => <Section key={aisle} title={aisle} lines={shopping.filter((l) => l.food.aisle === aisle)} week={week} />)}
      <Section title="Already at home" lines={atHome} week={week} />
      {spices.length > 0 && <Card title="Spices to check at home"><p>{and(spices)}</p><Note>Spices are not in the total.</Note></Card>}
      <Note>Prices are rough and change by store. Tap the pencil to enter yours.</Note>
    </Page>
  )
}

function Section({ title, lines, week }) {
  const { change } = useApp()
  if (!lines.length) return null
  const detail = (l) => {
    if (l.isDone) return `Bought. ${dollars(l.costBought)}`
    const more = l.bought > 0 ? " more" : ""
    return `${l.packs}${more} ${l.packs === 1 ? "pack" : "packs"} of ${plain(l.price.packG)} g. ${dollars(l.costToBuy)}. Needs ${grams(Math.round(l.needed))}.`
  }
  const toggle = (l) => change((s) => {
    editGrocery(s, l.id, week.start, (item) => { item.bought = l.isDone ? 0 : l.bought + l.packs * l.price.packG })
  })
  return (
    <Card title={title}>
      {lines.map((l) => (
        <div class="row" key={l.id}>
          {l.isDone && l.bought === 0 ? <div><p>{l.food.name}</p><Note>You have enough. Needs {grams(Math.round(l.needed))}.</Note></div>
            : <Choice id={`buy-${l.id}`} title={l.food.name} detail={detail(l)} checked={l.isDone} onChange={() => toggle(l)} />}
          <a class="round" href={`#/food/${l.id}`} aria-label={`Edit ${l.food.name}`}><Icon name="edit" /></a>
        </div>
      ))}
    </Card>
  )
}

const SOURCES = { yours: "This is your price.", walmart_listing: "From a Walmart listing in late 2026.", user_seen: "Seen in a store in late 2026.", sale_price: "This was a sale price." }

// Edit the price, the pack size and what is already at home
export function EditFood({ week, id }) {
  const { state, change } = useApp()
  const l = listFor(state, week).find((x) => x.id === id)
  const [usd, setUsd] = useState(l?.price.usd.toFixed(2) ?? "")
  const [pack, setPack] = useState(String(l?.price.packG ?? ""))
  const [home, setHome] = useState(l?.atHome ? String(Math.round(l.atHome)) : "")
  const [problem, setProblem] = useState(null)
  if (!l) return <Page title="Not on your list"><p>This food is not in your week now.</p></Page>

  async function save(event) {
    event.preventDefault()
    const price = number(usd), size = number(pack), atHome = home.trim() === "" ? 0 : number(home)
    if (price == null || price < 0.01 || price > 1000) return setProblem("Check the price.")
    if (!Number.isInteger(size) || size < 1 || size > 50000) return setProblem("Check the pack size.")
    if (atHome == null || atHome > 100000) return setProblem("Check what you have at home.")
    const saved = await change((s) => {
      if (price !== l.price.usd || size !== l.price.packG) s.prices = [...s.prices.filter((p) => p.foodId !== id), { foodId: id, packG: size, usd: price }]
      // The field shows whole grams, so only a real change counts
      if (Math.abs(atHome - l.atHome) >= 1) editGrocery(s, id, week.start, (item) => { item.atHome = atHome })
    })
    if (saved) back("grocery")
  }
  return (
    <Page title={l.food.name}>
      <Note>{SOURCES[l.price.source] ?? "This price is a guess."}</Note>
      <form class="rows" onSubmit={save} noValidate>
        <Card>
          <Field label="Price for one pack" unit="USD" value={usd} onInput={setUsd} />
          <Field label="Pack size" unit="grams" mode="numeric" value={pack} onInput={setPack} />
          <Note>The weight in grams is on the label.</Note>
        </Card>
        <Card>
          <Field label="Already at home" unit="grams" value={home} onInput={setHome} />
          <Note>This week needs {grams(Math.round(l.needed))}.</Note>
        </Card>
        <p role="alert" class="problem">{problem}</p>
        <button class="filled">Save</button>
      </form>
      {l.price.source === "yours" && bundled.foods[id].price && <button class="tonal" onClick={async () => {
        if (await change((s) => { s.prices = s.prices.filter((p) => p.foodId !== id) })) back("grocery")
      }}>Use the original price</button>}
    </Page>
  )
}
