# Release checklist

## Needs a person

- [ ] A clinician or dietitian fills in `docs/CLINICIAN_REVIEW.md`, and changes are made
- [ ] Cook the 22 Jain and vegan recipes that nobody has cooked yet
- [ ] Try the app on a real iPhone: camera, a timer alert on the lock screen, and VoiceOver
- [ ] Check these against the packs you buy, since brands differ: frozen chicken with broth, bone in chicken leg, paneer, extra firm tofu, soy chunks, whey, pea protein, multigrain bread, roti, protein pasta, panko, soy milk, ginger garlic paste
- [ ] Join the paid Apple Developer Program
- [ ] Add a contact email to `docs/PRIVACY.md`, put it on a public web page, and add that link to the Privacy page in the app. App Store rule 5.1.1 asks for it in both places
- [ ] Pick the final app icon. The one in the app is a placeholder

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
