// Safety gates and calorie math. Must match calc in tools/build_data.py
const FACTORS = { sedentary: 1.2, light: 1.375, moderate: 1.55, hard: 1.725 }
// These need a clinician to agree first
export const CLINICAL = ["blood_thinner", "diabetes_medication", "heart_disease", "kidney_disease"]

const round = (x) => Math.floor(x + 0.5)
const bmi = (kg, cm) => kg / ((cm / 100) * (cm / 100))
const resting = (i) => 10 * i.weightKg + 6.25 * i.heightCm - 5 * i.age + (i.sex === "male" ? 5 : -161)
// Active calories from a watch stand in for the activity level. Watches read high, so 80 in 100 counts,
// then 10 in 100 more for digesting food. It stays between the lowest and highest activity level,
// so a typing mistake can not give a wild number
function maintenance(i) {
  const rest = resting(i)
  if (!(i.watchCalories > 0)) return rest * FACTORS[i.activity]
  return Math.min(Math.max((rest + 0.8 * i.watchCalories) * 1.1, 1.2 * rest), 1.725 * rest)
}

// Nobody gets a target under this, unless their own maintenance is lower
export const calorieFloor = (sex) => (sex === "male" ? 1500 : 1200)

// The gates that need no weight or height, so the form can stop before asking for them.
// Pass a null age only when it has not been asked yet
export function earlyGate(flags, age) {
  if (flags.includes("eating_disorder_history")) return { status: "no_numbers" }
  if (age != null && age < 18) return { status: "blocked", reason: "under_18" }
  if (flags.includes("pregnant") || flags.includes("breastfeeding")) return { status: "blocked", reason: "pregnant_or_breastfeeding" }
  return null
}

// Order matters. See section 3 of the spec
function gate(i) {
  const early = earlyGate(i.flags, i.age)
  if (early) return early
  if (i.goal === "lose" && Math.min(bmi(i.weightKg, i.heightCm), bmi(i.goalWeightKg, i.heightCm)) < 18.5) {
    return { status: "blocked", reason: "bmi_too_low_for_loss" }
  }
  const flag = CLINICAL.find((f) => i.flags.includes(f))
  if (flag && !i.flags.includes("clinician_ok")) return { status: "needs_clinician", flag }
  return null
}

// Only ok carries numbers, so a gated person can never be shown a target.
// The adjustment is a small change the person agreed to after looking at their progress
export function calculateTargets(input, adjustment = 0) {
  const numbers = [input.age, input.heightCm, input.weightKg, input.goalWeightKg, input.liftDays, adjustment]
  if (!numbers.every(Number.isFinite) || !FACTORS[input.activity] || !["male", "female"].includes(input.sex)
    || !["lose", "maintain", "gain"].includes(input.goal)) throw new Error("bad body data")
  return gate(input) ?? { status: "ok", targets: targets(input, adjustment) }
}

function targets(i, adjustment) {
  const bmr = resting(i), tdee = maintenance(i), floor = calorieFloor(i.sex)
  // Null is the fastest pace, and nothing goes past that
  const pace = i.pace == null ? Infinity : Math.max(0, i.pace)
  let raw = tdee, floorApplied = false
  if (i.goal === "lose") {
    raw = tdee - Math.min(500, 0.25 * tdee, pace)
    if (raw < floor) {
      raw = Math.min(floor, tdee)
      floorApplied = true
    }
  } else if (i.goal === "gain") raw = tdee + Math.min(250, pace)

  if (adjustment !== 0) {
    raw += adjustment
    // A cut never goes under the floor or takes more than a quarter of what the body uses
    const lowest = Math.max(Math.min(floor, tdee), 0.75 * tdee)
    if (adjustment < 0 && raw < lowest) raw = Math.min(lowest, raw - adjustment)
  }

  // The timeline leaves the buffer out, since that food is still eaten
  const planned = round(raw / 10) * 10
  if (i.goal === "lose" && i.buffer != null) raw = Math.max(raw - Math.min(Math.max(0, i.buffer), 150), Math.min(floor, tdee))
  const calories = round(raw / 10) * 10
  const proteinG = round(i.goalWeightKg * (i.liftDays >= 2 ? 1.8 : 1.4))
  const fatG = round(i.goalWeightKg * 0.7)
  return {
    bmr: round(bmr), tdee: round(tdee), calories, proteinG, fatG,
    carbsG: Math.max(0, round((calories - 4 * proteinG - 9 * fatG) / 4)),
    fiberG: Math.max(25, round((calories * 14) / 1000)),
    // Without a chosen pace a gain shows no timeline
    weeksToGoal: i.goal === "gain" && i.pace == null ? null : timeline(i, i.weightKg, tdee - planned),
    floorApplied,
  }
}

// A tiny deficit gives a silly timeline, so show none under 100 a day
function timeline(i, fromKg, deficit) {
  const [left, daily] = i.goal === "lose" ? [fromKg - i.goalWeightKg, deficit]
    : i.goal === "gain" ? [i.goalWeightKg - fromKg, -deficit] : [0, 0]
  return left > 0 && daily >= 100 ? Math.ceil((left * 7700) / (daily * 7)) : null
}

// Every number of weeks the person can pick, fastest first. Slower than 2 years is left out
export function paceOptions(input) {
  const found = []
  for (let pace = input.goal === "gain" ? 250 : 500; pace >= 100; pace -= 10) {
    const result = calculateTargets({ ...input, pace })
    const weeks = result.targets?.weeksToGoal
    if (weeks == null || found.at(-1)?.weeks === weeks || (found.length && weeks > 104)) continue
    found.push({ pace, weeks, targets: result.targets })
  }
  return found
}

// Weeks from the weight now, for targets that may have been made at another weight
export function weeksLeft(input, adjustment, fromKg) {
  const plain = { ...input, buffer: null }
  const result = calculateTargets(plain, adjustment)
  return result.status === "ok" ? timeline(plain, fromKg, maintenance(plain) - result.targets.calories) : null
}

// MARK: Form

export const LIMITS = { weightKg: [25, 350], heightCm: [100, 250], waistCm: [40, 250], maxAge: 110, cookMinutes: [10, 180], monthlyBudget: [1, 100000] }
export const within = (x, [low, high]) => Number.isFinite(x) && x >= low && x <= high
export const kgFromPounds = (lb) => lb * 0.45359237
export const poundsFromKg = (kg) => kg / 0.45359237
export const cmFromFeet = (feet, inches) => (feet * 12 + inches) * 2.54
export function feetAndInches(cm) {
  // Round first so 182.8 cm gives 6 ft 0 in and not 5 ft 12 in
  const all = Math.round((cm / 2.54) * 10) / 10
  const feet = Math.floor(all / 12)
  return [feet, Math.round((all - feet * 12) * 10) / 10]
}
export const goalFits = (goal, weightKg, goalKg) => goal === "maintain" || (goal === "lose" ? goalKg < weightKg : goalKg > weightKg)

// MARK: Progress. See section 9 of the spec

// The mean of the 7 days that end on this day. Null when there are too few weigh ins to trust it
export function weekAverage(all, day, atLeast = 1) {
  const week = all.filter((w) => w.day >= day - 6 && w.day <= day)
  return week.length && week.length >= atLeast ? week.reduce((sum, w) => sum + w.kg, 0) / week.length : null
}

// One at a time, most important first. Suggestions only look at days after the last change, so each change gets time to work
export function suggestion({ weighIns, today, body, adjustment, lastChange, dietStart }) {
  // Three weigh ins a week is the least that gives a steady average
  const average = (daysAgo) => weekAverage(weighIns, today - daysAgo, 3)
  const now = average(0)
  if (calculateTargets(body, adjustment).status !== "ok" || now == null) return null
  const since = today - lastChange, { goal } = body

  if ((goal === "lose" && now <= body.goalWeightKg) || (goal === "gain" && now >= body.goalWeightKg)) return { type: "goal_reached" }
  const one = average(7), two = average(14), three = average(21)
  // Losing over 1 kg a week for 2 weeks
  if (since >= 14 && one != null && two != null && one - now > 1 && two - one > 1) return { type: "eat_more", calories: 150 }
  if (goal !== "maintain" && Math.abs(body.weightKg - now) >= 5) return { type: "new_targets" }
  if (goal !== "lose") return null
  // Every average in the 3 weeks has to stay within 300 g
  if (since >= 21 && one != null && two != null && three != null) {
    const all = [now, one, two, three]
    if (Math.max(...all) - Math.min(...all) < 0.3) return { type: "plateau", cut: safeCut(body, adjustment) }
  }
  if (dietStart != null && today - dietStart >= 56) return { type: "diet_break", weeks: Math.floor((today - dietStart) / 7) }
  return null
}

function safeCut(body, adjustment) {
  const now = calculateTargets(body, adjustment), next = calculateTargets(body, adjustment - 100)
  return next.status === "ok" && now.targets.calories - next.targets.calories >= 90 ? 100 : null
}
