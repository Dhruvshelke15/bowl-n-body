# Release checklist

## Web app

The web app needs no paid account. The iPhone list below is parked until the App Store is worth the cost.

- [ ] Set a monthly spending limit in the Claude Console, since anyone with the link can use the assistant
- [ ] `cd server && npm run deploy`
- [ ] Open the link on an iPhone, add it to the home screen, and try it with the internet off
- [ ] Add a contact email to `docs/PRIVACY.md` and the Privacy page before sharing the link widely
- [ ] The clinician review and the 22 recipes below count for the web app too

## Needs a person

- [ ] A clinician or dietitian fills in `docs/CLINICIAN_REVIEW.md`, and changes are made
- [ ] Cook the 22 Jain and vegan recipes that nobody has cooked yet
- [ ] Try the app on a real iPhone: camera, a timer alert on the lock screen, and VoiceOver
- [ ] Check these against the packs you buy, since brands differ: frozen chicken with broth, bone in chicken leg, paneer, extra firm tofu, soy chunks, whey, pea protein, multigrain bread, roti, protein pasta, panko, soy milk, ginger garlic paste
- [ ] Join the paid Apple Developer Program
- [ ] Add a contact email to `docs/PRIVACY.md`, put it on a public web page, and add that link to the Privacy page in the app. App Store rule 5.1.1 asks for it in both places
- [ ] Pick the final app icon. The one in the app is a placeholder

## Before the online assistant ships

- [ ] Server is live, with a daily limit per person and a monthly spending cap
- [ ] App Attest on the server, so only the real app can use it. Today it has 10 requests a minute for each network address
- [ ] `docs/PRIVACY.md`, the Privacy page and `PrivacyInfo.xcprivacy` say what is sent, and to whom
- [ ] The privacy label below is changed. It will no longer be Data Not Collected
- [ ] The clinician also checks section 9b of the spec

## App Store Connect answers

- Privacy label: Data Not Collected. True as long as nothing leaves the phone
- Encryption: none of its own. Already set in the project
- Category: Health and Fitness
- Review note: rule 1.4.1 wants methods shown and a reminder to see a doctor. Both are in Settings, under How this works and sources

## Upload to TestFlight

1. In Xcode, open the BowlNBody target, then Signing and Capabilities, and pick your team
2. Pick Any iOS Device at the top
3. Product, Archive, then Distribute App, then TestFlight
4. Raise the build number (CURRENT_PROJECT_VERSION) before every new upload
