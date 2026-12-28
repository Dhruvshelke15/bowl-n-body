# Diet Planner Spec

## 1. What it does

A person fills in a short form. The app works out daily calories and macros, builds a week of meals that fit their diet type, allergies, budget and tools, makes a grocery list, and tracks a checklist and weight trend.

**Users** are friends and students, many of them Indian and living in the US. They cook at home, watch their budget and want simple steps.

**Not in version 1** are accounts, social features, barcode scanning, photo food logging, Android and iPad layouts.

### Where each part comes from

| Part | Status |
|---|---|
| Calorie formula, macro ranges, calorie floors, food swaps, checklist, activity day rules | From the original guide |
| Foods and recipes | From months of real use, macros recomputed |
| Safety gates that lock the plan, 25 in 100 deficit cap, exact rounding, meal picker, screens, data model | New, proposed for the app. Change them if you disagree |

## 2. Form

| Group | Fields |
|---|---|
| Body | Name, birth date, sex for the formula, height, weight, goal weight, goal (lose, maintain, gain), waist (optional) |
| Activity | Activity level, lifting days a week, cardio days and type, average active calories from a watch (optional) |
| Food | Diet type, allergies, disliked foods, cooking time per day, kitchen tools, monthly budget, people eating |
| Health | Yes or no questions from section 3, lab values from section 7 (optional) |

Support kg and lb, cm and feet. Store metric only.

Ask the health questions first. If a gate already applies, stop before asking for weight or height. Lab values come after milestone 2.

Diet types are non vegetarian, eggetarian, vegetarian, vegan and Jain.

## 3. Safety gates

Check these in order, before any math. `test_vectors.json` covers them.

| Check | Result |
|---|---|
| Past or current eating disorder | `no_numbers`. Show no calories, weights, targets, streaks or weigh ins anywhere. Show a kind note that suggests a doctor or dietitian, and offer recipes without macros |
| Under 18 | `blocked`. Suggest a parent and a doctor |
| Pregnant or breastfeeding | `blocked`. Suggest their doctor |
| Goal is lose, and current or goal BMI is under 18.5 | `blocked`. Offer maintain instead |
| Diabetes medicine or insulin, kidney disease, heart disease, blood thinners | `needs_clinician`. Unlock only after the person confirms their clinician agreed to a diet change |

Ask these questions in a private, calm way. Say why each one is asked.

**Stop and see a doctor list**, shown in Help and with the checklist

- Dizziness or fainting
- Hair falling out in patches, or heavy shedding for months
- Missed periods
- Constant tiredness or feeling cold all the time
- Lifts dropping fast week after week
- Thinking about food all the time, or binge eating

If someone reports the last item, stop showing targets and treat them like the first gate.

## 4. Calorie and macro math

```
bmr_male   = 10*kg + 6.25*cm - 5*age + 5
bmr_female = 10*kg + 6.25*cm - 5*age - 161
tdee       = bmr * activity
```

| Activity key | Meaning | Factor |
|---|---|---|
| sedentary | Desk job, little exercise | 1.2 |
| light | Exercise 1 to 3 days | 1.375 |
| moderate | Exercise 4 to 5 days | 1.55 |
| hard | Hard exercise 6 to 7 days, or on your feet all day | 1.725 |

| Goal | Calories |
|---|---|
| lose | tdee minus the smaller of 500 or 25 in 100 of tdee, then apply the floor |
| maintain | tdee |
| gain | tdee + 250 |

```
floor     = 1500 male, 1200 female
if goal is lose and calories < floor then calories = min(floor, tdee)
protein_g = goal_kg * 1.8 if lift_days >= 2 else goal_kg * 1.4
fat_g     = goal_kg * 0.7        // never under 0.6
carbs_g   = (calories - 4*protein_g - 9*fat_g) / 4
fiber_g   = max(25, calories * 14 / 1000)
weeks     = ceil((kg - goal_kg) * 7700 / (daily_deficit * 7))
```

**Pace.** A slider on Targets sets the weeks to the goal. The fast end is the table above, 500 calories or 25 in 100, whichever is less, and 250 for a gain. It can only go slower, down to 100 calories a day or 2 years. The app stores the calories a day, not the weeks. A new pace uses the average weight now and clears earlier small changes. Weeks and dated checkpoints count from the average weight now.

Round calories to the nearest 10 and grams to the nearest 1, halves up. Use the rounded calories, protein and fat when working out carbs. `build_data.py` has the reference code.

Allowed protein range is 1.6 to 2.2 g per kg of goal weight when lifting, and 1.2 to 1.6 when not. Show weeks as a rough guess, since loss slows over time. Show no timeline when the daily deficit is under 100 calories.

**Watch data.** When the person enters active calories from a watch, they stand in for the activity level:

```
tdee = (bmr + 0.8 * watch) * 1.1, kept between 1.2 * bmr and 1.725 * bmr
```

Watches often read high, so 80 in 100 counts. The 1.1 is for digesting food. Never add watch calories on top of an activity level. Without a watch, or with 0, the table above is used.

**Buffer setting.** Some people eat more than they log. Targets has an optional buffer of 150 calories for losing weight, never going under the floor. It is off at first. It can go past 25 in 100, and the timeline ignores it, since that food is still eaten.

## 5. Meal planner

**Slots**

| Slot | Share of calories |
|---|---|
| Breakfast | 20 to 25 in 100 |
| Lunch | 30 in 100 |
| Snacks | 10 to 15 in 100 |
| Dinner | 30 to 35 in 100 |

**Steps**

1. Hard filter by diet type, allergies, dislikes, tools and cooking time.
2. Pick a protein food for every meal first.
3. Fill carbs, then vegetables. Fruit and seeds go in breakfast and snacks.
4. Scale rice, oats, bread, oil and protein portions to hit the targets. Keep recipe ratios the same.
5. Score weeks by protein, fiber, cost, variety and shared ingredients. Lower total error wins.
6. If no plan fits, say which target was missed and offer choices. Never quietly break a filter or the calorie floor.

| Target | Accepted range |
|---|---|
| Calories | Within 5 in 100 of target |
| Protein | At least 95 in 100 of target |
| Fiber | At least 25 g |
| Fat | At least 0.6 g per kg of goal weight |
| Cost | At or under budget, by food used and not by whole packs |

**Real meals.** Lunch and dinner get at least 100 g of vegetables on the side, and the snack gets fruit. Curries go with rice or roti before bread. Bread stays at 2 slices a meal. No recipe goes under three quarters of a serving.

**Kind of food.** Non vegetarian weeks favor meat and fish at lunch and dinner, and eggetarian weeks favor an egg dish each day. It is a nudge, not a rule, so targets, time and tools still come first.

**Store bill.** Weeks are also scored by what they cost in whole packs, so days share ingredients and less food is wasted.

**Floor.** The calorie floor beats every other target, including budget. A week that goes under it is never shown.

**Cooking time.** Breakfast, snack and one fresh main dish must fit in the daily cooking time. Sides cook next to the main dish, so a day takes as long as the slower of the two.

**Variety.** The same dinner appears at most 2 times a week by default. Breakfast may repeat daily.

**Batch cooking.** Cook for 2 to 3 days at a time. Mark cook days and leftover days. Leftovers last 3 to 4 days in the fridge.

**Swaps.** The person can swap any meal for one with similar calories and protein. The day total updates right away. A swap follows every filter, keeps the day over the floor and changes the leftovers of the same dish too. Eaten and past meals stay.

**Week.** It starts the day it is made. New answers make a new week from today and keep past days and eaten meals. `requestData` holds the answers a day was planned for, and a plan for other answers is never shown.

**Low protein diets.** Vegan and Jain weeks can miss the protein target. Offer soy chunks, tofu, legumes or protein powder first.

### Diet type rules

`foods.json` has the tags and `diet_blocks`.

| Diet | Blocks |
|---|---|
| Non vegetarian | nothing |
| Eggetarian | meat, fish |
| Vegetarian | meat, fish, egg |
| Vegan | meat, fish, egg, dairy, honey |
| Jain | meat, fish, egg, honey, root vegetables, onion, garlic |

- Jain practice varies. Let people turn single foods on or off.
- Frozen mixed veg has carrots, so it is blocked for Jain.
- Some paneer, cheese and whey use animal rennet. Show a note for strict vegetarians.
- Spices have tags in `build_data.py`, and the filters use them. Fresh ginger is a root. Hing is a gluten risk, since it is often mixed with wheat flour.
- Spice blends such as garam masala differ by brand. They are allowed, and `check_labels` tells the app to show a note.

### Weighing rule

Weigh rice, dal, beans, oats and pasta dry. Weigh meat raw. Measure oil with a spoon.

| Dry or raw | Cooked, about |
|---|---|
| 50 g rice | 150 g |
| 50 g lentils | 125 g |
| 50 g beans | 130 g |
| 100 g boneless chicken | 75 g |
| 650 g leg quarters with skin and bone | 250 g meat |

Offer a cooked to dry converter. Mark it as an estimate.

## 6. Activity days

| Day | Change |
|---|---|
| Rest or walk | Base calories, fewer carbs, more veg |
| Lift | Base + 100. Carbs 1.5 to 2 hours before, protein within 2 hours after |
| Run or short ride | Base + 100 to 150. A banana 1 hour before |
| Long ride or run over 2 hours | Eat back half of the active calories above their normal day, mostly carbs. Avoid beans right before |
| Day before a long event | About maintenance, with extra rice, bread and fruit |

On rides past 90 minutes, suggest 30 to 60 g carbs an hour.

## 7. Lab values

Typed in by hand and always optional. Labs differ, so use the range printed on the report when the person has it. The ranges below are common US ones. **Have a clinician review this whole section before release.**

| Value | Common range |
|---|---|
| Fasting glucose | 70 to 99 mg/dL |
| HbA1c | under 5.7 |
| Total cholesterol | under 200 mg/dL |
| LDL | under 100 mg/dL |
| HDL | 40 or more men, 50 or more women |
| Triglycerides | under 150 mg/dL |
| Blood pressure | under 120/80 |
| TSH | about 0.4 to 4.0 |
| Vitamin D | 30 ng/mL or more |
| Vitamin B12 | about 200 to 900 pg/mL |
| Hemoglobin | about 13.5 or more men, 12 or more women |
| Ferritin | about 30 or more |
| eGFR | 90 or more |
| Uric acid | under about 7 mg/dL |

| If outside the range | Food changes that often help |
|---|---|
| Glucose or HbA1c high | Fewer sweets and sugary drinks, smaller rice portions, carbs spread out with protein and fiber |
| LDL or total cholesterol high | More oats, beans, lentils and flax. Less fried food, butter and ghee |
| Triglycerides high | Less sugar, juice, sweets and alcohol |
| Blood pressure high | Sodium under 2300 mg. Less pickle, papad, chips and instant noodles |
| Vitamin D low | Eggs, fortified milk, fatty fish. Ask a doctor about supplements |
| B12 low | Eggs, dairy, meat or fish. Vegans need a B12 source |
| Hemoglobin or ferritin low | Beans, lentils and spinach with lemon or bell pepper. Tea and coffee an hour away from meals |
| Uric acid high | Less red meat, organ meat, shellfish and alcohol |
| Thyroid | No food change. Ask the doctor about timing of thyroid medicine and soy |
| eGFR low | Treat as kidney disease. Go to `needs_clinician` and do not raise protein |

**Wording.** Say "this is outside the common range, talk to your doctor". Never say "you have" a condition. For glucose of 126 or more, HbA1c of 6.5 or more, or any value far outside the range, put "see a doctor" above any food tip. For blood pressure over 180/120, say to get medical help now.

## 8. Budget and grocery list

- Add up ingredient grams for the week or month, then turn them into packs to buy.
- Carry leftovers of dry goods into the next list.
- Show cost by food used and cost at checkout. They differ in the first month.
- The list covers one planned week and everyone who eats. It assumes they eat the same amounts.
- Pantry and frozen foods carry over (`keeps` in `foods.json`). Fresh food only carries over when a week is remade before it ends.
- Every price can be edited. Local prices vary a lot, and a real user found apples at more than twice the first estimate.
- `price.source` says where a price came from. `walmart_listing` and `user_seen` are from late 2026, `sale_price` was a sale, and `estimate` is a guess.
- When over budget, swap in this order. Fresh berries and pears, bottled water, chicken breast to leg quarters, fresh veg to frozen, whey to eggs or legumes.

## 9. Progress and checklist

**Weight.** Use the 7 day average, never single days. Show a line chart and the goal line.

| Pattern | Suggest |
|---|---|
| No change in the average for 3 weeks | First check oil, nuts and portions. Then cut 100 calories if above the floor, or add 1 cardio session |
| Losing over 1 kg a week for 2 weeks | Add 150 to 200 calories |
| Every 5 kg lost | Work out the targets again |
| Every 8 to 12 weeks of dieting | Offer 1 week at maintenance |

- Targets stay on the weight they were made for. Weigh ins never change them or the plan by themselves.
- A suggestion only changes something after a tap on yes. One shows at a time, and Not now hides them for 7 days.
- An average needs 3 or more weigh ins in 7 days before it can lead to a suggestion. The clock restarts after each change.
- A cut never goes under the floor or past 25% of maintenance. With no room left, suggest cardio only.
- The safety gates also check the current 7 day average, so someone who gets too light is stopped.

Creatine, salt and carbs move water weight. Home scale body fat readings are rough, so show only the trend.

**Daily list**

- Hit protein
- At least 25 g fiber
- Close to the calorie target
- Weighed dry carbs and raw meat, measured oil
- Drank enough water. More on hot or sweaty days
- 2 or more cups of vegetables
- One vitamin C food
- Slept 7 to 8 hours

**Weekly list**

- Weight average logged
- 3 or more lifting days, if lifting
- Fish or flax twice
- Batch cooked
- Lifts holding or going up

**Every 2 to 4 weeks**, measure waist and take a photo. Photos stay on the device.

Do not shame missed days. No red warnings for eating over target.

## 9b. Assistant

The person asks for a change in their own words. The AI only picks a change. The app checks it, does all the math and shows it, and nothing is saved until a tap on Apply.

| Change | Rules |
|---|---|
| Swap a meal | Only meals the Swap button would offer. If the wish does not fit, show the 3 closest |
| New week | Tries 12 weeks. Keeps the one that misses the fewest targets, then fits the wish best |
| Diet type | Only for a whole week, and the offer says the answers change too. One meal can be stricter than the diet type, never looser |
| Skipped foods, cooking time, budget | Same limits as the form. Needs a new week |

- The AI can not change calories, macros, allergies or health answers. There is no such change to ask for.
- A reply with a calorie, gram or medicine number is not shown.
- Worries about eating or self harm are caught on the phone first. They are not sent, and a support note is shown.
- Behind a safety gate there is no assistant.
- Sent to the server, after the person agrees: words typed, planned meals, recipes that fit, and the full food list. Never sent by the app: name, age, weight, health answers, allergies, skipped foods, photos.
- The chat is not saved.

The server is in `server/`, a Cloudflare Worker that asks Claude Haiku 5.5. It holds the API key, refuses any field not listed above, drops ids the app did not send, allows 10 requests a minute for each network address, and never logs words.

Status: online for testing. Debug builds use the server. UI tests use a practice version that knows a few words and sends nothing. App Store builds hide the assistant until the list in `docs/RELEASE.md` is done.

## 9c. Web app

The same app for the browser, in `web/`. It can be installed from the browser and works offline after the first visit.

- Same rules, screens and food data as the iPhone app. `web/src/core/` is `DietCore` in JavaScript, and tests compare it with answers made by the Swift code, down to the same week for the same seed.
- A person behind a gate can not open a page with numbers, not even by typing its address.
- All data stays in the browser. The person can save a copy, open it on another device, or delete everything.
- An opened copy is checked field by field. Safety gates run on it like on any other answers.
- Timers only ring while the app is open, since a web page can not ring on a locked phone. The screen is kept on until they end.
- On an iPhone the home screen app has its own data, so the first page says to install it before filling in the form.
- The assistant works as in section 9b. The server only takes questions from its own site, and allows 40 a minute for everyone together.

## 10. Screens

| Screen | Shows |
|---|---|
| Onboarding | One question group per page, with progress and a back button |
| Result | Calories, protein, carbs, fiber, rough timeline, and why |
| Today | Meals, what is left for the day, checklist |
| Plan | The week, cook days, tap to swap |
| Recipe | Serving stepper, grams, steps, timers, safety notes |
| Grocery | List by aisle, checkboxes, prices, total |
| Assistant | Chat, before and after, Apply. Opened from Today and Plan |
| Progress | Weight average, waist, photos |
| Settings | Units, export, delete all data, privacy, sources. Opened with the gear on every main screen |

Support Dynamic Type, VoiceOver and dark mode from the start.

## 11. Data model

```swift
@Model Profile      { name, healthFlags, birthDate, sex, heightCm, goalKg, goal, waistCm, activity,
                      liftDays, cardioDays, cardioType, watchCalories, dietType, allergies,
                      dislikes, tools, cookMinutes, monthlyBudget, people, targetKg, adjustment, pace, usesBuffer,
                      dietStart, lastChange, breakUntil, hideSuggestionsUntil }
@Model LabValue     { kind, value, unit, date, rangeLow, rangeHigh }
@Model WeightEntry  { date, kg }
@Model WaistEntry   { date, cm }
@Model PlanDay      { date, weekStart, mealsData, requestData }
struct SavedMeal    { meal, eaten }
struct PlannedMeal  { slot, recipeId, servings, sides, batch }
@Model GroceryItem  { foodId, weekStart, atHome, bought }
@Model PriceOverride { foodId, packG, usd }
@Model CheckEntry   { date, itemKey }
@Model PhotoEntry   { date, fileName }
struct Macros       { cal, protein, carbs, fiber, fat }
```

Foods and recipes ship as read only JSON in the app bundle. User data points to them by id, so ids must never change.

## 12. Food safety text

- Cook poultry to 165F at the thickest part. Color alone is not a safe check. Some of the first recipes said to look for no pink. This replaces that.
- Boil red kidney beans hard for at least 10 minutes. Never slow cook them from raw.
- Chill cooked rice within 1 hour. Reheat until steaming.
- Raw marinated chicken keeps 2 days in the fridge, then freeze it.
- Thaw in the fridge overnight.

## 13. Apple and privacy

Check the current App Store Review Guidelines before release, since they change. Points to plan for

- Health apps should show sources for medical claims and tell people to check with a doctor
- HealthKit needs a clear reason text and is optional in this app
- Do not store personal health data in iCloud. Mark the SwiftData store as local only
- Fill in the privacy labels honestly
- Sharing with friends through TestFlight needs a paid Apple Developer account

## 14. Build order

| Milestone | Done when |
|---|---|
| 1. DietCore | All 15 test vectors pass. JSON loads. Recipe macros recomputed in Swift match within 1 calorie |
| 2. Onboarding and result | Every gate in section 3 has a screen and a UI test |
| 3. Meal planner | 500 random profiles give no blocked food and no target under the floor |
| 4. Today, Plan, Recipe | A full week can be used offline |
| 5. Grocery and budget | Edited prices change the total |
| 6. Progress and checklist | 7 day average and suggestions work with test data |
| 7. Release prep | Clinician review, food data check, accessibility pass, TestFlight |

## 15. Known gaps

1. The 22 Jain and vegan recipes added in milestone 3 have not been cooked yet. Cook and adjust them before release. People with 20 minutes or few tools can still get too few recipes, mostly on vegan and Jain diets.
2. Food values were compared with USDA SR Legacy in December 2026 using `tools/check_foods.py`. 52 of 66 match, after canned tuna and boiled chicken were corrected. Split moong dal has less fiber than the whole beans USDA lists. The other 13 are brand or prepared foods, listed in `docs/RELEASE.md`.
3. Bone in chicken values are estimates, since bone weight varies.
4. Recipe steps assume a small 2.2 quart air fryer, so batches may be smaller than needed for others.
5. There are no micronutrients in the data yet. Vitamin C, calcium and vitamin K were often low in the original plan, so they are a good version 2 feature.
6. Serving sizes suit one person at about 1500 to 1800 calories.
