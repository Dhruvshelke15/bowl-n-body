// Days are numbers such as 20261225, so changing time zone does not move a day.
// The math runs in UTC, where every day has 24 hours
const utc = (key) => Date.UTC(Math.floor(key / 10000), (Math.floor(key / 100) % 100) - 1, key % 100)
const fromUtc = (ms) => {
  const d = new Date(ms)
  return d.getUTCFullYear() * 10000 + (d.getUTCMonth() + 1) * 100 + d.getUTCDate()
}
export function today(now = new Date()) { return now.getFullYear() * 10000 + (now.getMonth() + 1) * 100 + now.getDate() }
export const adding = (days, key) => fromUtc(utc(key) + days * 86400000)
// Goes up by one each day
export const count = (key) => utc(key) / 86400000
export const monday = (key) => adding(-((new Date(utc(key)).getUTCDay() + 6) % 7), key)
export const isReal = (key) => Number.isInteger(key) && key > 18000101 && key < 30000101 && fromUtc(utc(key)) === key
export const age = (born, now) => Math.floor((now - born) / 10000)

export const format = (key, options = { day: "numeric", month: "short", year: "numeric" }) =>
  new Intl.DateTimeFormat(undefined, { timeZone: "UTC", ...options }).format(utc(key))
export function name(key, now) {
  if (key === now) return "Today"
  if (key === adding(1, now)) return "Tomorrow"
  return format(key, { weekday: "long", day: "numeric", month: "short" })
}
// For date inputs
export const toInput = (key) => new Date(utc(key)).toISOString().slice(0, 10)
export const fromInput = (text) => Number(text.replaceAll("-", ""))
