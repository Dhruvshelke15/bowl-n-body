// Writes what DietCore answers for random people, so web/test can check the JavaScript against it
// cd tools/parity, then swift run -c release parity ../../data 12 200 ../../web/test/swift.json
import DietCore
import Foundation
struct Rng: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; return s ^ (s >> 29) } }
var g = Rng(s: 42)
let dir = CommandLine.arguments[1], weeks = Int(CommandLine.arguments[2])!, bodies = Int(CommandLine.arguments[3])!
let data = try FoodData(foods: Data(contentsOf: URL(filePath: dir + "/foods.json")), recipes: Data(contentsOf: URL(filePath: dir + "/recipes.json")))
let enc = JSONEncoder(); enc.outputFormatting = .sortedKeys
func j<T: Encodable>(_ x: T) -> Any { try! JSONSerialization.jsonObject(with: enc.encode(x), options: .fragmentsAllowed) }
func bodyJ(_ b: BodyInput) -> Any { var d = j(b) as! [String: Any]; d["flags"] = (d["flags"] as! [String]).sorted(); return d }
func res(_ r: TargetResult) -> [String: Any] { switch r { case .ok(let t): ["status": "ok", "targets": j(t)]; case .blocked(let b): ["status": "blocked", "reason": b.rawValue]; case .noNumbers: ["status": "no_numbers"]; case .needsClinician(let f): ["status": "needs_clinician", "flag": f.rawValue] } }
func mac(_ m: Macros) -> [Double] { [m.cal, m.protein, m.carbs, m.fiber, m.fat] }
func dayJ(_ d: PlannedDay) -> [String: Any] { ["meals": j(d.meals), "macros": mac(d.macros), "cost": d.cost] }
func reqJ(_ r: PlanRequest) -> Any { var d = j(r) as! [String: Any]; for k in ["allergies", "dislikes", "tools"] { d[k] = (d[k] as! [String]).sorted() }; return d }
func ref(_ r: MealRef) -> String { "\(r.day)-\(r.slot.rawValue)" }
func ch(_ c: [PlanChoice]) -> [String] { c.map { switch $0 { case .allowMoreProteinFoods: "protein_foods"; case .raiseBudget: "budget"; case .moreCookingTime: "time"; case .moreTools: "tools"; case .fewerDislikes: "dislikes" } } }
func sug(_ s: Suggestion?) -> Any { switch s { case nil: NSNull(); case .goalReached: ["type": "goal_reached"]; case .eatMore(let c): ["type": "eat_more", "calories": c]; case .newTargets: ["type": "new_targets"]; case .plateau(let c): ["type": "plateau", "cut": c as Any? ?? NSNull()]; case .dietBreak(let w): ["type": "diet_break", "weeks": w] } }
let flags: [HealthFlag] = [.eatingDisorderHistory, .pregnant, .breastfeeding, .bloodThinner, .diabetesMedication, .heartDisease, .kidneyDisease, .clinicianOk]
func body() -> BodyInput {
  let kg = (Double.random(in: 42...140, using: &g) * 10).rounded() / 10
  let goal = Goal.allCases.randomElement(using: &g)!
  let d = (Double.random(in: 1...25, using: &g) * 10).rounded() / 10
  let fs = Set(flags.filter { _ in Int.random(in: 0..<14, using: &g) == 0 })
  return BodyInput(sex: Sex.allCases.randomElement(using: &g)!, age: Int.random(in: 16...80, using: &g), heightCm: Double(Int.random(in: 145...200, using: &g)), weightKg: kg,
    goalWeightKg: goal == .lose ? max(40, kg - d) : goal == .gain ? kg + d : kg, goal: goal, activity: Activity.allCases.randomElement(using: &g)!, liftDays: Int.random(in: 0...6, using: &g), flags: fs,
    pace: Bool.random(using: &g) ? nil : Int.random(in: -50...600, using: &g), buffer: Int.random(in: 0..<3, using: &g) == 0 ? 150 : nil,
    watchCalories: Bool.random(using: &g) ? nil : Double(Int.random(in: 0...1800, using: &g)))
}
var out: [String: Any] = [:]
out["targets"] = (0..<bodies).map { _ -> [String: Any] in let b = body(); let a = [0, 0, -100, -200, 150].randomElement(using: &g)!
  return ["body": bodyJ(b), "adjustment": a, "result": res(calculateTargets(b, adjustment: a)), "left": weeksLeft(b, adjustment: a, fromKg: b.weightKg - 2) as Any? ?? NSNull(),
    "paces": paceOptions(b).map { [$0.pace, $0.weeks, $0.targets.calories] }] }
out["suggestions"] = (0..<bodies).map { _ -> [String: Any] in
  var b = body(); b.flags = []; let drift = Double.random(in: -0.22...0.08, using: &g) * Double(Int.random(in: 0...1, using: &g)), n = Int.random(in: 5...60, using: &g)
  let w = (0..<n).filter { _ in Int.random(in: 0..<4, using: &g) > 0 }.map { WeighIn(day: 1000 - n + 1 + $0, kg: ((b.weightKg + Double($0) * drift + Double.random(in: -0.15...0.15, using: &g)) * 10).rounded() / 10) }
  let last = 1000 - Int.random(in: 0...40, using: &g), start: Int? = Bool.random(using: &g) ? nil : 1000 - Int.random(in: 0...100, using: &g)
  return ["body": bodyJ(b), "weighIns": w.map { [Double($0.day), $0.kg] }, "lastChange": last, "dietStart": start as Any? ?? NSNull(),
    "result": sug(suggestion(ProgressInput(weighIns: w, today: 1000, body: b, adjustment: 0, lastChange: last, dietStart: start)))] }
let allergy = ["dairy", "egg", "fish", "gluten", "peanut", "tree_nut", "soy", "coconut"], tools = ["stove", "oven", "microwave", "air_fryer", "pressure_cooker", "blender", "fridge"]
var done: [[String: Any]] = []
while done.count < weeks {
  var b = body(); b.flags = []; b.age = max(18, b.age)
  guard case .ok(let t) = calculateTargets(b) else { continue }
  let ids = data.foods.keys.sorted()
  let r = PlanRequest(targets: t, sex: b.sex, goalKg: b.goalWeightKg, diet: DietType.allCases.randomElement(using: &g)!, allergies: Set(allergy.filter { _ in Int.random(in: 0..<10, using: &g) == 0 }),
    dislikes: Set(ids.filter { _ in Int.random(in: 0..<40, using: &g) == 0 }), tools: Set(tools.filter { $0 == "stove" || Int.random(in: 0..<4, using: &g) > 0 }), cookMinutes: Int.random(in: 2...8, using: &g) * 10,
    monthlyBudget: Bool.random(using: &g) ? nil : Double(Int.random(in: 60...500, using: &g)), people: Int.random(in: 1...4, using: &g))
  let seed = UInt64.random(in: 1 ... .max, using: &g)
  var c: [String: Any] = ["request": reqJ(r), "seed": String(seed)]
  switch data.planWeek(r, seed: seed) {
  case .tooFewRecipes(let s, let k): c["status"] = "too_few"; c["slots"] = s.map(\.rawValue); c["choices"] = ch(k)
  case .underFloor(let k): c["status"] = "under_floor"; c["choices"] = ch(k)
  case .week(let w):
    c["status"] = "week"; c["days"] = w.days.map(dayJ); c["misses"] = w.misses.map(\.rawValue)
    let target = MealRef(day: Int.random(in: 0..<7, using: &g), slot: Slot.allCases.randomElement(using: &g)!)
    let locked = Set([MealRef(day: 0, slot: .breakfast), MealRef(day: 0, slot: .lunch)])
    c["swapRef"] = ref(target)
    c["swaps"] = data.swaps(for: target, in: w.days, request: r, locked: locked).map { ["id": $0.id, "meal": j($0.meal), "changed": $0.changed.map(ref), "macros": mac($0.macros)] }
    c["cook"] = (0..<7).map { data.cookMinutes($0, in: w.days) }
    c["kept"] = dayJ(try data.keepEaten([w.days[3].meal(.lunch), w.days[5].meal(.breakfast)], in: w.days[0], request: r))
    let stock = ["rice_dry": Stock(atHome: 300), "banana": Stock(atHome: 50, bought: 400), "oil": Stock(atHome: 100)]
    c["list"] = data.groceryList(w.days, people: r.people, stock: stock).map { [$0.id, $0.needed, $0.packs, $0.costToBuy, $0.costBought] as [Any] }
    c["left"] = data.leftOver(stock, used: Array(w.days.prefix(3)), people: r.people, sameWeek: false)
    c["tips"] = data.savingTips(data.groceryNeeds(w.days, people: 1), request: r).map { [$0.from, $0.to] }
    let acts = [AssistantAction(type: .swap, day: 2, slot: .dinner, diet: .vegan), AssistantAction(type: .swap, day: 0, slot: .lunch), AssistantAction(type: .swap, day: 1, slot: .lunch, recipeIds: ["dal_tadka", "soy_chunk_curry"]),
      AssistantAction(type: .swap, day: 4, slot: .dinner, diet: .nonVegetarian), AssistantAction(type: .week, recipeIds: ["dal_tadka"], diet: .vegetarian, skipFoods: ["tofu_firm"], aim: [.cheaper, .moreProtein, .moreFiber, .lessCooking].randomElement(using: &g)!), AssistantAction(type: .week, cookMinutes: 5)]
    let act = acts[done.count % acts.count]
    c["action"] = j(act)
    switch data.proposal(for: act, days: w.days, locked: locked, eatenToday: [w.days[0].meal(.breakfast)], request: r, seed: 7) {
    case .swap(_, let o, let e): c["proposal"] = ["status": "swap", "ids": o.map(\.id), "exact": e]
    case .week(let p, let q, let m): c["proposal"] = ["status": "week", "days": p.days.map(dayJ), "misses": p.misses.map(\.rawValue), "request": reqJ(q), "missing": m]
    case .locked: c["proposal"] = ["status": "locked"]; case .outsideDiet: c["proposal"] = ["status": "outside_diet"]
    case .nothingFits: c["proposal"] = ["status": "nothing_fits"]; case .notUnderstood: c["proposal"] = ["status": "not_understood"] }
  }
  done.append(c)
}
out["weeks"] = done
try JSONSerialization.data(withJSONObject: out, options: .sortedKeys).write(to: URL(filePath: CommandLine.arguments[4]))
