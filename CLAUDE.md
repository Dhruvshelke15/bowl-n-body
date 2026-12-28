# Diet Planner iOS

An iPhone app that builds a personal diet from body data, activity, diet type, budget and optional lab values. It started as a Markdown guide that worked well with friends. This repo turns it into an app.

Read `docs/SPEC.md` before writing code. It has the rules, screens, data model and build order.

## Stack

- Swift and SwiftUI, SwiftData for storage, Swift Charts for trends, XCTest or Swift Testing for tests
- Core logic lives in a local Swift package named `DietCore` with no UI imports, so it can be tested alone
- Works offline, except the assistant. No account and no analytics
- Builds on a MacBook Air M4 with 16 GB RAM

## Files here

| File | What it is |
|---|---|
| `BowlNBody/` | The app. SwiftUI screens and SwiftData storage |
| `BowlNBodyUITests/` | UI tests. One for each safety gate, plus accessibility |
| `DietCore/` | Safety gates, math, food data, form checks, the meal planner and the grocery list |
| `web/` | The web app, which can be installed from the browser. Preact and Vite. `npm run dev` to try it, `npm test` for the logic, `npm run test:ui` for the browser tests (add `BROWSER=webkit` for the Safari engine) |
| `web/src/core/` | `DietCore` in JavaScript. Both must give the same answers, so change them together |
| `tools/parity/` | Writes `web/test/swift.json` from `DietCore`. Run it after any change to the rules or the food data |
| `server/` | The assistant server, which also hosts the web app. `npm run deploy` builds and publishes both. Run `npm test` there. The API key goes in `.dev.vars` on the Mac, never in git |
| `data/foods.json` | 66 foods, macros per 100 g, tags, allowed diets, US prices |
| `data/recipes.json` | 62 recipes with grams, steps, safety notes and computed macros |
| `data/test_vectors.json` | 19 cases the Swift math must match exactly |
| `tools/build_data.py` | Source of truth. It writes all three JSON files |
| `tools/check_foods.py` | Compares food values with a USDA download |
| `docs/SPEC.md` | Full product and logic spec |
| `docs/CLINICIAN_REVIEW.md` | Every health rule on one sheet, for a clinician to check |
| `docs/PRIVACY.md` | Privacy policy. Keep it the same as the Privacy page in the app |
| `docs/RELEASE.md` | What is left before TestFlight and the App Store |

Never edit the JSON by hand. Change `tools/build_data.py` and run `python3 tools/build_data.py`.

## Rules that must not break

1. Never show a calorie target under 1500 for men or 1200 for women, unless their own maintenance is lower.
2. Safety gates run before any math. See section 3 of the spec.
3. Every macro view shows calories, protein, carbs and fiber together. Fat goes on detail screens.
4. Diet type and allergies are hard filters. A plan with a blocked food is a bug, not a low score.
5. The app never diagnoses, never names a disease from a lab value and never suggests a medicine or dose.
6. Health data stays on the device. Do not log it. The assistant may only send what section 9b of the spec lists.
7. Macros are always computed from ingredients. Never type a total by hand.
8. The assistant only suggests changes. The app checks them, and the person taps Apply.

## Code style

- Simple names and small functions
- Short comments with no special characters
- No em dashes in code comments or in app text
- App text uses short, plain sentences

## First task

Read the spec, then write a short plan for milestone 1 and wait for approval before coding.
