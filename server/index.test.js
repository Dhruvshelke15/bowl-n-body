import assert from "node:assert/strict"
import { test } from "node:test"
import { handle } from "./index.js"

const question = {
  turns: [{ fromUser: true, text: "make dinner vegan" }],
  meals: [{ day: 0, dayName: "Today", slot: "dinner", title: "Chilli chicken", canChange: true }],
  recipes: [{ id: "dal_tadka", name: "Dal tadka", slots: ["dinner"], minutes: 30, foods: ["lentils"] }],
  foods: [{ id: "lentils", name: "Lentils" }],
}
const empty = { day: null, slot: null, recipeIds: [], diet: null, skipFoods: [], allowFoods: [], cookMinutes: null, monthlyBudget: null, aim: null }

// Runs the server with a fake Claude. Gives the answer and what would have been sent
async function ask({ body = question, reply, stop = "end_turn", status = 200, allowed = true, allowedAll = true, origin, path = "/ask", method = "POST" }) {
  const sent = []
  const fake = async (url, init) => {
    sent.push(JSON.parse(init.body))
    if (status !== 200) return Response.json({ type: "error", error: { type: "api_error", message: "make dinner vegan" } }, { status })
    return Response.json({ id: "msg", type: "message", role: "assistant", model: "claude-haiku-5-5", stop_reason: stop, stop_sequence: null,
      usage: { input_tokens: 1, output_tokens: 1 },
      content: [{ type: "thinking", thinking: "", signature: "x" }, ...(reply ? [{ type: "text", text: typeof reply === "string" ? reply : JSON.stringify(reply) }] : [])] })
  }
  const request = new Request("https://x" + path, { method, headers: origin ? { origin } : {}, body: method === "POST" ? (typeof body === "string" ? body : JSON.stringify(body)) : undefined })
  const response = await handle(request, { ANTHROPIC_API_KEY: "test", LIMIT: { limit: async () => ({ success: allowed }) }, LIMIT_ALL: { limit: async () => ({ success: allowedAll }) } }, fake)
  return { status: response.status, body: await response.json(), sent }
}

test("gives one clean action and drops ids the app did not send", async () => {
  const { status, body, sent } = await ask({ reply: { message: "Here.", action: { ...empty, type: "swap", day: 0, slot: "dinner", recipeIds: ["made_up", "dal_tadka", "dal_tadka"], diet: "vegan", aim: "cheaper" } } })
  assert.equal(status, 200)
  assert.deepEqual(body, { message: "Here.", action: { type: "swap", day: 0, slot: "dinner", recipeIds: ["dal_tadka"], diet: "vegan" } })
  assert.equal(sent[0].model, "claude-haiku-5-5")
  assert.equal(sent[0].output_config.format.type, "json_schema")
})

test("care, no action and refusals change nothing", async () => {
  assert.deepEqual((await ask({ reply: { message: "Hi", action: { ...empty, type: "care", day: 0 } } })).body.action, { type: "care" })
  assert.deepEqual((await ask({ reply: { message: "Hi", action: null } })).body, { message: "Hi" })
  const refused = await ask({ stop: "refusal" })
  assert.equal(refused.status, 200)
  assert.equal(refused.body.action, undefined)
})

test("bad requests never reach Claude", async () => {
  const cases = [
    [{ body: "nope" }, 400], [{ body: { ...question, weight: 80 } }, 400], [{ body: { ...question, turns: [] } }, 400],
    [{ body: { ...question, turns: [{ fromUser: false, text: "hi" }] } }, 400],
    [{ body: "x".repeat(100_001) }, 413], [{ allowed: false }, 429], [{ path: "/" }, 404], [{ method: "GET" }, 405],
  ]
  for (const [input, status] of cases) {
    const result = await ask(input)
    assert.equal(result.status, status)
    assert.equal(result.sent.length, 0)
  }
})

test("failures give a plain error and log no words", async (t) => {
  const log = t.mock.method(console, "log", () => {})
  for (const input of [{ status: 401 }, { status: 400 }, { reply: '{"message": "cut', stop: "max_tokens" }, { reply: { message: 1 } }]) {
    const { status, body } = await ask(input)
    assert.equal(status, 502)
    assert.deepEqual(body, { error: "no answer" })
  }
  assert.ok(!JSON.stringify(log.mock.calls.map((c) => c.arguments)).includes("vegan"))
})

test("other web sites and too many people at once are stopped before Claude is asked", async () => {
  for (const [options, status] of [[{ origin: "https://other.example" }, 403], [{ origin: "null" }, 403], [{ allowedAll: false }, 429]]) {
    const result = await ask({ ...options, reply: { message: "Hi", action: null } })
    assert.equal(result.status, status)
    assert.equal(result.sent.length, 0)
  }
  assert.equal((await ask({ origin: "https://x", reply: { message: "Hi", action: null } })).status, 200)
})
