# Watchlist backups

The Watchlist Backup dialog exports a JSON file containing saved titles and movie
decisions. Import adds missing titles and decisions. Existing browser entries
win when the same title or decision is already present. Keep the original export
until you verify the new copy.

## Private household backup

Provision a D1 database on the existing Cloudflare account and use the
[Cloudflare Access setup guide](https://developers.cloudflare.com/cloudflare-one/access-controls/applications/http-apps/self-hosted-public-app/)
to create a self-hosted application for `cloudrouzan.com/api/watchlist/*`.
Configure an Allow policy for the household email addresses. Anyone allowed into
this Access application can read and save the same household backup.

Add the database in `wrangler.jsonc` under `d1_databases` with binding
`WATCHLIST_DB` and its actual database name and ID. Apply the migration with
`wrangler d1 migrations apply WATCHLIST_DB --remote`. Configure
`WATCHLIST_ACCESS_ISSUER` as the team domain including `https://` and
`WATCHLIST_ACCESS_AUD` as this application's audience tag on the Worker.
Use the same settings in the deployment configuration that owns the binding.

After deployment, confirm anonymous requests cannot read or write the API.
Sign in from the Backup dialog, check the cloud backup, then merge and save.
On another browser, sign in and choose **Import from cloud**. Browser storage
and the JSON file remain available as backups.

Cloud saves are explicit, and the browser's current values win when merging.
A stale save is rejected if another browser wrote since the cloud check.
This feature keeps a household backup snapshot. Deletions on one device
are not propagated to existing copies on another device.
