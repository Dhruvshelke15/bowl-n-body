import { useMemo, useState } from "preact/hooks"
import { addMacros, noMacros } from "./core/data.js"
import { missesOf, CHOICES } from "./core/planner.js"
import { swapsFor } from "./core/week.js"
import { DAILY, CheckList } from "./checks.jsx"
import * as Day from "./day.js"
import {
  and, applySwap, batchOf, CHOICE_TEXT, cookedOn, grams, isLeftover, key, line, mealAt, mealMacros, mealNames, mealTitle, MISS_TEXT, plain, servings, setEaten, sideText, SLOT_NAMES, SLOTS,
} from "./plan.js"
import { Recipe } from "./recipe.jsx"
import { back } from "./router.js"
import { Card, Choice, Confirm, Icon, Note, Page, Row, useApp } from "./ui.jsx"

const AskButton = () => <a class="tonal" href="#/assistant"><Icon name="ask" />Ask the assistant</a>

export function Today({ week }) {
  const { targets } = week.request
  const eaten = noMacros()
  for (const m of week.days[week.todayIndex].meals) if (week.isEaten({ day: week.todayIndex, slot: m.slot })) addMacros(eaten, mealMacros(week.data, m), 1)
  // Stops at zero. Eating over is never shown as a problem
  const left = (target, used) => plain(Math.max(0, target - Math.round(used)))
  return (
    <Page title="Today">
      <AskButton />
      <section class="soft">
        <h2>Left for today</h2>
        <dl class="rows">
          <Row id="left-calories" name="Calories">{left(targets.calories, eaten.cal)}</Row>
          <Row id="left-protein" name="Protein">{left(targets.proteinG, eaten.protein)} g</Row>
          <Row id="left-carbs" name="Carbs">{left(targets.carbsG, eaten.carbs)} g</Row>
          <Row id="left-fiber" name="Fiber">{left(targets.fiberG, eaten.fiber)} g</Row>
        </dl>
      </section>
      {SLOTS.map((slot) => <MealCard key={slot} week={week} at={{ day: week.todayIndex, slot }} />)}
      <CheckList title="Daily checklist" items={DAILY} date={week.today} />
      <Note>Dizzy, always tired or worried about food? Tap Help to see when to stop and call a doctor.</Note>
    </Page>
  )
}

export function Plan({ week, onNewWeek }) {
  const [asking, setAsking] = useState(false)
  const [busy, setBusy] = useState(false)
  const misses = missesOf(week.request, week.days)
  return (
    <Page title="Your week">
      <AskButton />
      {misses.length > 0 && <Card title="Good to know">{misses.map((m) => <p key={m}>{MISS_TEXT[m]}</p>)}</Card>}
      {misses.length > 0 && <Card title="What can help">{CHOICES[misses[0]].map((c) => <p key={c}>{CHOICE_TEXT[c]}</p>)}</Card>}
      {week.days.map((d, day) => {
        const cooked = cookedOn(week, day)
        return (
          <section key={day} class="rows">
            <h2>{Day.name(week.saved[day].date, week.today)}</h2>
            <Note>{line(d.macros)}</Note>
            {cooked.length > 0 && <p class="small">Cook day: {and(cooked)}</p>}
            {SLOTS.map((slot) => <MealCard key={slot} week={week} at={{ day, slot }} />)}
          </section>
        )
      })}
      <button class="tonal" disabled={busy} onClick={() => setAsking(true)}>{busy ? "Planning your week" : "Make a new week"}</button>
      {asking && <Confirm title="Make a new week from today?" text="Your swaps will be replaced. Meals you already ate stay." yes="Make a new week"
        onYes={async () => { setBusy(true); await onNewWeek(); setBusy(false); scrollTo(0, 0) }} onClose={() => setAsking(false)} />}
    </Page>
  )
}

function MealCard({ week, at }) {
  const { change } = useApp()
  const meal = mealAt(week.days, at), id = key(at), eaten = week.isEaten(at), name = SLOT_NAMES[at.slot]
  return (
    <section class="card" data-id={`meal-${id}`} aria-label={name}>
      <div class="row note"><span>{name}</span>{isLeftover(week.days, at) && <span>Leftovers</span>}</div>
      <a class="open" href={`#/meal/${id}`}>{mealTitle(week.data, meal)}<Icon name="next" /></a>
      {meal.recipeId && meal.sides.length > 0 && <Note>{sideText(week.data, meal)}</Note>}
      <p class="small" data-id={`macros-${id}`}>{line(mealMacros(week.data, meal))}</p>
      {at.day === week.todayIndex && <Choice id={`eaten-${id}`} title="Eaten" checked={eaten} onChange={() => change((s) => { setEaten(s, week.today, at.slot, !eaten) })} />}
      {!week.locked.has(id) && <a class="tonal" href={`#/swap/${id}`}>Swap<span class="hidden"> {name.toLowerCase()}</span></a>}
    </section>
  )
}

export function Meal({ week, at }) {
  const meal = mealAt(week.days, at), macros = mealMacros(week.data, meal), batch = batchOf(week.days, at)
  const leftover = isLeftover(week.days, at)
  const cookNow = batch.reduce((sum, r) => sum + mealAt(week.days, r).servings, 0)
  if (!meal.recipeId) {
    return (
      <Page title={mealTitle(week.data, meal)}>
        <Card>{meal.sides.map((s) => <p key={s.foodId}>{week.data.foods[s.foodId].name}: {grams(s.grams)}</p>)}</Card>
        <Card><p>{line(macros)}</p><p>Fat {plain(macros.fat)} g</p></Card>
      </Page>
    )
  }
  return (
    <Recipe id={meal.recipeId} amount={leftover ? meal.servings : cookNow}>
      <Card title={`Your ${at.slot}`}>
        <p>{line(macros)}</p>
        <p>Fat {plain(macros.fat)} g</p>
        <p>Your part: {servings(meal.servings)}</p>
        {meal.sides.length > 0 && <p>{sideText(week.data, meal)}</p>}
        {leftover ? <Note>Already cooked. Keep it in the fridge and heat it until steaming.</Note>
          : batch.length > 1 && <Note>Cook {servings(cookNow)} now. It covers {batch.length} meals.</Note>}
      </Card>
    </Recipe>
  )
}

export function Swap({ week, at }) {
  const { change } = useApp()
  const options = useMemo(() => swapsFor(week.data, week.days, at, week.request, week.locked), [week.saved])
  const meal = mealAt(week.days, at)
  const others = options[0]?.changed.filter((r) => key(r) !== key(at)) ?? []
  return (
    <Page title={`Swap ${mealTitle(week.data, meal)}`}>
      <Note>Now: {line(mealMacros(week.data, meal))}</Note>
      {others.length > 0 && <p>This dish is cooked once for more than one meal. Swapping it also changes {mealNames(week, others)}.</p>}
      {!options.length && <p>Nothing else is close enough in calories and protein and fits your cooking time.</p>}
      {options.map((o) => (
        <Card key={o.id} data-id="option">
          <h2>{mealTitle(week.data, o.meal)}</h2>
          {o.meal.recipeId && o.meal.sides.length > 0 && <Note>{sideText(week.data, o.meal)}</Note>}
          <p class="small">{line(o.macros)}</p>
          <button class="tonal" onClick={async () => { if (await change((s) => { applySwap(s, week, o) })) back() }}>Pick<span class="hidden"> {mealTitle(week.data, o.meal)}</span></button>
        </Card>
      ))}
    </Page>
  )
}
