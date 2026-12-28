// Planning a week takes a moment, so it runs here and the screen stays smooth
import { proposalFor } from "./core/assistant.js"
import { withPrices } from "./core/data.js"
import { planWeek } from "./core/planner.js"
import { bundled } from "./food-data.js"

const jobs = {
  plan: (data, { request, seed }) => planWeek(data, request, seed),
  propose: (data, { action, ...rest }) => proposalFor(data, action, rest),
}
onmessage = ({ data: { id, job, prices, input } }) => {
  try { postMessage({ id, result: jobs[job](withPrices(bundled, prices), input) }) } catch { postMessage({ id, failed: true }) }
}
