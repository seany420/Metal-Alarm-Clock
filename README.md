# Metal Alarm Clock

Two versions live here: a native iPhone app in `ios/` that rings with the phone locked, and the original web version (`index.html`).

A forged iron phone clock with sword and dagger hands. Blood pours off the top of the screen, drips and splashes off the blade tips, and pools along the bottom. Bats and crows cross the screen every hour on the hour. The alarm rotates through a metal setlist: every morning plays the next song down the list.

## Use it

1. Open `index.html` on your phone (see "Put it on your phone" below).
2. **The Summoning:** set the time, pick the days, tap **Arm it**.
3. **The Setlist:** tap **Load** on each song and pick the audio file from your phone. Default slots: For Whom the Bell Tolls, Raining Blood, Domination, (sic), Blackened, Blind, Epic, Master of Puppets, Iron Man. Add more with **Add more songs** (files named `Band - Title.mp3` get split automatically).
4. **Crow Omens:** reminders. Set a time and a note; a crow caws 3 times, crows fly across, and the note stays on screen until you dismiss it. **Hear the crow** and **Summon the flock** test them.
5. **The Backdrop:** optional picture behind the clock. Any slasher still or album art you've saved works.
6. **Daytime display** runs the full show with the screen kept awake. Before bed, plug in and tap **Nightstand mode**: dimmed, slower blood. Display modes never arm the alarm; arm it yourself.

When it goes off: **Snooze** gives 9 minutes. **Hold to kill it** takes a 2-second hold.

No songs loaded? It plays a built-in drop-tuned chug riff with a tolling church bell.

## Put it on your phone

Turn on GitHub Pages: repo **Settings → Pages → Deploy from a branch**, pick this branch and `/ (root)`. Open the URL it gives you on your phone, then:

- **iPhone (Safari):** Share → Add to Home Screen
- **Android (Chrome):** ⋮ → Add to Home screen / Install app

## Limits

- Best free setup: open the GitHub Pages link in Safari, Share → **Add to Home Screen**, and launch it from that icon. It runs full screen, works offline, and picks up every update on its own.
- It's a web app, so the page has to be **open and on screen** for alarms, omens and the hourly flock. Phones freeze background tabs. The display modes exist for this.
- Songs aren't included. Load files you own; they stay on your phone (browser storage) and never upload anywhere.
- No movie characters or props are drawn in. Use The Backdrop for stills you've saved.

## Files

- `index.html`: the whole app (clock, canvas blood effects, alarm, setlist, crow omens, synth riff and crow caw)
- `manifest.webmanifest`, `apple-touch-icon.png`, `icon-192.png`, `icon-512.png`, `sw.js`: home-screen install, icon and offline support (icons rendered by `ios/tools/render-icon.cjs`)

---

# iPhone app (`ios/`)

Same sword-handed clock, same rotating setlist, but it rings with the phone locked. Needs iOS 26 or later.

Same look as the web page: the spiked iron clock, blood pouring off the top of the screen and dripping and splashing off the blade tips, the pool along the bottom, and bats and crows on the hour. **Daytime display** and **Nightstand** keep it on screen as a clock.

**Crow Omens** are reminders. Each one is a real scheduled notification with the crow-caw sound, so it caws with the phone locked or the app closed (allow notifications for Metal Alarm). With the app open you get the crows and your note on screen instead.

## How it rings when locked

Two layers:

1. **Full song.** While the alarm is armed, the app quietly holds an audio session open in the background (other music still plays over it). iOS leaves it running, so at alarm time it blasts the whole song, locked or not. Pausing from the lock screen counts as snooze. Killing it takes a 2-second hold inside the app.
2. **Backup iPhone alarm.** In case iOS or you close the app, it also sets real iPhone alarms (Apple's AlarmKit) for the next 6 wake-ups. Those break through silent mode and Focus and play a 30-second clip of the song that's next in the rotation. Tap **Full song** on that alarm and the app opens and plays the whole thing.

When the app is alive it cancels the backup a few seconds early, so you only hear one alarm.

Set where each song's 30-second clip starts in **The Setlist → tap a song → Lock-screen clip**.

## Getting songs onto the phone

Save the MP3/M4A files into the Files app (AirDrop, iCloud Drive, a download), then tap a song in The Setlist and pick its file. Songs bought on iTunes work. Apple Music streaming downloads are DRM-locked and won't load.

## Installing without a Mac

Every push to `ios/` builds the app on GitHub's Mac servers (**Actions → iOS app**). Apple only lets you install apps that are signed to an Apple account, so pick one:

### Option A: TestFlight ($99/year Apple Developer account, no computer needed)

1. Join the Apple Developer Program at developer.apple.com.
2. In App Store Connect, create an app with bundle ID `com.seany420.metalalarm` (or your own; see step 4).
3. App Store Connect → Users and Access → Integrations → **App Store Connect API** → generate a key with **Admin** access (needed so GitHub can create the signing certificate for you). Download the `.p8` file once.
4. In this GitHub repo: **Settings → Secrets and variables → Actions**
   - Variables: `TEAM_ID` (10 characters, from developer.apple.com → Membership), optionally `BUNDLE_ID`
   - Secrets: `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8` (paste the whole `.p8` file)
5. Re-run the **iOS app** workflow. It signs the build and uploads it to TestFlight.
6. Install the TestFlight app on your iPhone and accept the build. Builds last 90 days; push again for a fresh one.

### Option B: Free Apple ID + a Windows or Linux PC (re-sign every 7 days)

1. Download `MetalAlarm-unsigned-ipa` from the latest **iOS app** run under Actions.
2. Install it with Sideloadly (Windows/Mac) or AltStore/SideStore using your Apple ID.
3. On the iPhone: Settings → General → VPN & Device Management → trust your Apple ID. Turn on Developer Mode if asked.
4. Free signing expires after 7 days. Re-sideload, or let SideStore refresh it.

## First night checklist

- Open the app, allow **Alarms** and **Notifications** when asked.
- Load at least one song, arm the alarm.
- Tap **Test alarm** (full song, app open), then **Test locked** and lock the phone (backup alarm in 1 minute).
- Volume up. The app warns you if it's under 50%.

## Rebuilding the artwork and sound

- `ios/tools/render-art.cjs` renders the web clock's SVG into the PNG layers in `ios/MetalAlarm/Resources/Art` (needs Playwright).
- `ios/tools/make-riff.py` synthesizes the built-in bell-and-chug alarm.
- `ios/tools/caw-synth.js` is the crow caw synthesizer shared by the web page and the app (see `make-caw.py` for the render command).
- Fonts are Metal Mania, UnifrakturMaguntia, and Barlow Condensed, all SIL Open Font License (licenses next to the fonts).
