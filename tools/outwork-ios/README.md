# Export workouts from iPhone

## Install the test app

1. Open `OutworkExport.xcodeproj` in Xcode. The target supports iPhone on
   iOS 17 or later and already includes HealthKit and Background Delivery.
2. Select **Outwork Export → Signing & Capabilities** and choose your signing
   team. Xcode uses automatic signing.
3. Connect and unlock your iPhone. Approve any trust, pairing, or Developer
   Mode prompts on your phone.
4. Select your iPhone as the run destination and click **Run**.
5. In the app choose a private folder in iCloud Drive and tap **Allow Health
   access and export now**. Grant workout, heart rate, and active energy access.
   The app writes `outwork-workouts.json` to the chosen folder. Verify the
   first export against known Apple Watch, Nike Run Club, and Peloton workouts.

The first export queries all accessible workouts since August 10, 2026. The app
requests background delivery for workout updates, which iOS schedules and can
delay. Reopening the app and running Export now is the manual fallback.

## Check on the Mac

In the repository, run the importer with the absolute path to the synced file.
Omit `--write` for the first pass. This validates the export and prints its
day count.

```sh
node scripts/import-outwork-workouts.mjs "/path/to/outwork-workouts.json"
node scripts/import-outwork-workouts.mjs "/path/to/outwork-workouts.json" --write
```

The second command updates the website’s local daily data file. Anyone who can
access the deployed site can read the daily values included in a public build.
Review the first import before committing or deploying it. The importer only writes
the local feed. On Nate’s Mac, the Outwork LaunchAgent runs
`scripts/publish-outwork-workouts.sh` from a dedicated `automation/outwork-workouts`
checkout. It checks for a changed export every 15 minutes, including after a successful
publication that day. If iCloud cannot download the export, the next run retries.
The publisher opens a pull request containing only the public summary and merges
it after the Cloudflare preview passes. Logs are in
`~/Library/Logs/OutworkImport.log` and `~/Library/Logs/OutworkImport-error.log`.

The export lists the distinct HealthKit workout types for each day.
Days use Pacific time. Calories and duration are workout totals. Daily heart
rate weights each available workout average by duration. Missing workout heart
rate is excluded from that average, and missing calories for any session make
that day’s calorie total unavailable. Sessions with the same activity type
and near-matching start and end times are treated as possible duplicates.

## Private Everest import

The exporter also writes `everest-sessions.json` to the same private iCloud Drive
folder. Grant Flights Climbed read access when prompted. The file includes Stair
Climbing and Stairs workout sessions from the same history window as Outwork.
It uses the exporter's existing duplicate groups. Flight counts come from
workout statistics when HealthKit provides a positive count.

The shape is `{ "sessions": [{ "id": "<HealthKit UUID>", "start": "<ISO 8601 UTC>", "end": "<ISO 8601 UTC>", "flights": 20 }] }`.
The `flights` field can be absent. Import this file locally in Everest. Keep it
outside the repository and the public site bundle.

## Calorie Challenge

In the Challenge tab, select the last day of a seven-day window and tap
**Compare this week**. The app only requests Workouts and Active Energy for
this view. It groups duplicate workouts using the same rules as the exporter,
adds available active calories on-device, and flags missing calorie data.

Nate's score comes from the site's date-to-calories JSON feed at
`/OutworkNate/active-calories.json`. The Vite build derives that feed from the
public daily summaries. The app shows the latest published workout date so
people can tell if a recently completed Nate workout is still pending release.

The app’s Everest tab refreshes on open and via pull to refresh. HealthKit workout
background delivery also refreshes the export when iOS wakes the app. The tab shows
workout duration, active calories, average heart rate and available HealthKit flights.
Console floors entered in the tab are saved on the device and exported separately
from HealthKit flights. They are never written back to HealthKit.

The export adds `durationSeconds`, optional `activeCalories` and `averageHeartRate`,
and optional `consoleFloors`. Older exports still import. On browsers that support
the directory picker, use **Connect export folder** on Everest and select the
synced iCloud folder. The open page checks for changes every 15 seconds and on
focus. Reconnect after a reload. Use file import where the picker is unavailable.

### Public Everest workout log

The site includes an approved public summary with date, active duration, active
calories, average heart rate and confirmed console floors. The Mac publisher
uses `scripts/import-everest-workouts.mjs` to derive that summary from
`everest-sessions.json`. The raw file and photo evidence stay private.
A session without a confirmed console count can appear with floors pending.

The optional Mac LaunchAgent runs `bash scripts/publish-everest-workouts.sh
/path/to/everest-sessions.json` in a dedicated clean Git checkout on the branch
`automation/everest-workouts`. It needs local access to the selected iCloud
folder and working GitHub CLI authentication. It opens a data-only pull request
when the summary changes and merges it on a later run after checks pass.

## All-Time Records

Tap **Sync Health Data** in Me vs Diesel, then open **Records**. Grant read access to Workouts
and Walking + Running Distance. The tab finds Farthest Run, Longest Run, and fastest 1K, mile, 5K, 10K, half marathon, and marathon
across the running history Apple Health makes accessible. It uses elapsed time,
interpolates splits from workout-associated distance samples, and can fall back
to the whole workout when its recorded distance is within five meters of the
target. Long gaps and overlapping samples break a split. Records are calculated
on-device and are private in this version.

Run **Sync Health Data**, then open **Calories Burned** to find the
highest active workout calories in an hour, day, week, or month. Calendar
records credit each workout to its start date in Pacific time, with weeks
starting Monday. The hour score uses the end timestamps of short,
workout-associated energy samples. Workouts without those samples can still
contribute their recorded calorie total to a calendar record.

When workout distance samples cannot provide an eligible split, Records can
try timestamped GPS points from the workout route. Allow Workout Routes in
Apple Health when prompted. These results are labeled **GPS estimated split**.
GPS gaps, poor accuracy, and implausible jumps break a split. Route coordinates
are used on-device and are excluded from both exports.

Longest Run uses the duration recorded by Apple Health. For a timed distance,
if a split is unavailable and the workout covers up to 2% more than the target,
Records can credit the whole elapsed time with a label explaining the result.

## Private group leaderboard

The Leaderboard tab supports a private invite code, one display name per group,
and twelve all-time categories plus the current week and month calorie boards.
Tap **Sync & Share All Results** to refresh Apple Health and submit up to 25 ranked dates per all-time
category at once, or **Share this category** to send just the selected result.
The service keeps the best all-time entry per person per Pacific date and the
latest score in the current calendar period. It shows the top 25 entries and
your best rank if all of your entries are outside the top 25. Leaving removes your server-side membership and scores.

Only the display name, result, date, and source are shared with group members.
Screenshot-backed entries require a photo on-device. A source label describes
provenance and does not mean that the server reviewed the screenshot or verified
the workout. Use the board with people you trust.

The Worker routes `/api/outwork/*` to tables in the existing D1 database.
Apply migration `0002_outwork_leaderboard.sql` before enabling the service.
To seed a group, generate 16 random bytes as 32 lowercase hexadecimal characters,
then insert a group name, unique ID and the SHA-256 hex digest of that invite
code into `outwork_groups`. Share the original code privately. Store only its
digest in the database. Avoid adding real codes to migrations or Git.

Run `node --test tests/outwork-leaderboard.test.mjs` to validate standings,
private group isolation, updates, and removal with an in-memory database.

## Outwrk appearance and automatic comparison

The Home Screen name is **Outwrk**. Signing into a group or launching with a saved
membership refreshes Health data. In **Me vs Diesel**, tap **Sync Health Data**
to refresh the current comparison, personal running and calorie records, and
current week and month totals. Changing the comparison date after authorizing
Health refreshes that comparison. Sharing a score remains a separate action,
and Diesel's score reflects the latest published site snapshot.

Members can change or remove their **Profile photo** from the Leaderboard tab.
Only the selected, resized photo is stored and displayed to authenticated group
members. Apply D1 migration `0003_outwork_profile_photos.sql` before deployment.

The Me vs Diesel card shows total active calories, deduplicated workout count,
and duration-weighted workout heart rate for the selected seven days, plus
one calorie row per day. Days with incomplete calorie data display a dash
and are excluded from both sides' calorie totals. The published
`/OutworkNate/comparison-days.json` uses the same daily source as the classic
page. Exports from older app builds have no workout count. A fresh export
backfills counts and duration with recorded heart rate for older workouts
still available in HealthKit.

### Sisyphus Challenge

Join an Outwrk private group in Leaderboard, then choose **Join Sisyphus Challenge**
in the Sisyphus tab. Each person opts in before sharing daily active workout
calories. Open Outwrk on a weekday to sync completed days and check the result.
The app can catch up on the preceding 13 calendar days.

The challenge uses Pacific weekdays. Each weekday is scored independently.
A strictly higher total from an opted-in group member resets your climb for the
next challenge day, including Friday to Monday. Ties keep your progress.
Both participants need to sync a complete daily total before the app can detect
a loss. Only weekday console floors since enrollment and after the last loss
move the boulder, at an estimated 10 feet per floor.

Running and calorie record results are saved in the app's local data after
**Sync Health Data**. Updates use the same bundle
identifier and restore those results and manually saved entries. A refresh
with no visible Health results leaves existing scores available. Deleting the
app removes local records and evidence.

## Pounds lost

In Me vs Diesel, turn on **Use Apple Health weight for comparisons** and allow body
mass access. The app needs two weigh-ins at distinct times within the selected
seven days. It subtracts the last reading from the first and displays zero when
weight stayed the same or increased. The Records tab uses calendar weeks
(starting Monday), months, and quarters in Pacific time, including the current
period. Raw weigh-ins stay in Apple Health.

Anyone can explicitly share one of their all-time pounds-lost records in the
private leaderboard. For the head-to-head row, join the same invite-only group
on Outwrk Admin with the display name **Diesel**, select the week ending date,
and choose **Share this week’s pounds lost with my group**. Friends in that
group will see the shared pounds lost for that date after syncing. These
comparison scores and leaderboard records share only the delta and a period
date. In Outwrk Admin, turn on **Automatically share pounds lost** to share the
latest seven-day total when the app opens or syncs. The toggle starts off.
Changing group memberships clears the opt-in. Leaving the group removes
the previously shared scores.

## Friends TestFlight build

The **Outwrk** shared Xcode scheme archives the separate friends target with
bundle ID `com.cloudrouzan.outwrk`. Its source excludes the admin export,
iCloud Drive writer and Health background delivery at compile time. The
Sisyphus tab reads stair workouts on-device and can sync weekday calorie scores
to the private group after the member joins. The **Outwork Export** target keeps bundle ID
`com.cloudrouzan.outworkexport` for the existing admin install and local data.

After the Apple Developer Program membership activates, select the paid team
in **Outwrk → Signing & Capabilities**. Create the matching Outwrk record in
App Store Connect. Archive the **Outwrk** scheme for a generic iOS device and
upload it for external TestFlight distribution. Use
`https://cloudrouzan.com/OutworkNate/privacy/` as the privacy and support URL.
Complete App Store Connect's privacy questionnaire for the display name,
membership identifier, optional group photo, and intentionally shared fitness
results. Set up an external tester group and provide review instructions with a
separate invite for Apple’s reviewer. Share the real crew code only with the crew.

### Grouped records and Home Screen names

The Records tab groups running, calorie, and biking results. Open a row to
see the source, method, and any manually saved evidence. To record a result
from a third-party app, race, or device, open a running metric and choose
**Add manual result**. Enter its source and attach evidence. Existing Nike
entries load from the same file. Biking records come from Apple Health
cycling workouts and remain personal records.

The admin build appears as **Outwrk Admin** on the Home Screen. The friends
build appears as **Outwrk**.
