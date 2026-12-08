# Fakemon Workshop for iPad

A standalone iPadOS 27 app for designing and growing original elemental creatures. The website is a read-only gallery of portraits explicitly published from the app.

## Install and set up

Open `ios/FakemonWorkshop.xcodeproj` in Xcode 27, select your development team, and run the **FakemonWorkshop** scheme on an iPad. On the learner’s iPad, open the private workshop setup link. The parent can create another link in **Rewards → Parent credits** using the private setup key.

## Build, reward and share

- In the design bench, choose an element, body, crest, eyes, face, tail, markings and colours. **Ask AI** uses Apple Intelligence on a supported device and a hosted design helper when the local model is unavailable.
- **Generate portrait** sends the current creature drawing as a reference to OpenAI GPT Image 2 through the server-side image gateway. Generator calls use the parent’s AI account and do not spend workshop credits.
- Parent credits can come from tutor work, maths, chores, gifts or other activities. Paste a receipt shared from a completed Math Steps practice or daily challenge to approve maths credits. Send the reward link to the iPad. Evolutions cost 15 and 30 credits.
- Save creatures to the local Dex. After generating a portrait, use **Publish to the field guide** to confirm publication and make a shareable link at [Fakemon Field Guide](https://fakemon.richmorgan.co.uk/).

## Deployment

`ios/` contains the Xcode project. `worker/` contains the Cloudflare API and D1 schema. `showcase/` is the only directory published to GitHub Pages. Cloudflare terminates HTTPS for the custom hostname and serves the GitHub Pages gallery through `worker/gallery.wrangler.jsonc`. The Worker stores generated art privately until a creator publishes it. Parent credentials and signed device credentials belong outside the repo. The parent setup key is a deployment secret named `PORTRAIT_ADMIN_KEY`.
