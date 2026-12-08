# Fakemon Workshop

A standalone creature builder and reward wallet for iPad Safari and other modern browsers. Design an elemental creature, save it to the Dex and share its field card. The two evolutions cost 15 and 30 credits.

## Give credits

1. Open **Parent credits** in your own browser or separate browser profile. Create a pairing link and open it once in the learner’s browser.
2. Select an activity and a credit amount. A Math Steps **Share reward receipt** can be pasted here for approval after a practice or daily sum. A receipt is a request for a parent to review.
3. Send the reward link to the learner, who opens it and presses **Redeem credits**. A reward can be redeemed once in the paired browser.
4. The learner can use **My Dex → Share** to make an unlisted link to that version of his creature. The link contains the artwork selections and name. Opening it does not read or write the recipient's Dex.

The Dex, wallet, parent signing key and grant history live in their respective browsers. Use the same browser/profile on each device. Clearing site data clears local progress. The workshop has no server accounts or cross-device wallet sync.

## Run or deploy

Run `python3 -m http.server 8000` and open `http://localhost:8000/`. Cryptographic credit signing and redemption require localhost or HTTPS. GitHub Pages deploys the static files from the workflow on `main`. The configured public address is `https://fakemon.richmorgan.co.uk/`.

The creature parts were adapted from the original Fakemon Friends prototype.
