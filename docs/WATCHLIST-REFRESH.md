# Daily Watchlist refresh

[Refresh movie release catalog](../.github/workflows/watchlist-refresh.yml) is scheduled for
16:23 UTC daily (8:23 a.m. PST or 9:23 a.m. PDT) and can also be run from the
Actions tab. It checks the Universal
Pictures U.S. calendar and, when configured, JustWatch's U.S. upcoming movie feed.
It writes a source-linked snapshot, runs the Vite build and TypeScript check,
and commits only the changed release snapshot to main for the existing
Cloudflare build to publish. If main advances during validation, the push fails
safely. Rerun the workflow to refresh from the latest main commit.

## Activate JustWatch

1. Obtain a [JustWatch Content Partner token](https://apis.justwatch.com/docs/api/)
   with access to the upcoming titles endpoint. Confirm that the agreement covers
   publishing release metadata and synopses in this public repository and on the site.
2. In GitHub repository settings, under **Secrets and variables → Actions**, add
   the repository secret `JUSTWATCH_PARTNER_TOKEN`. The workflow passes it only
   to the refresh script. Keep the token out of source, logs, and browser code.
3. Run **Refresh movie release catalog** from the Actions tab and check the
   run log and Cloudflare deployment.

The streaming importer looks 90 days ahead and records exact announced U.S.
dates for supported services. JustWatch caps the upcoming endpoint at 25
results per provider query, so the resulting list can be partial. Provider
names are checked against the U.S. provider list. Entries link back to their
JustWatch title pages. Universal is the first official studio feed. The
curated catalog covers other companies and manually verified releases.

The snapshot retains prior entries when a source fails or omits them. A source
can correct dates when it returns the title again. A previous omission alone
does not establish cancellation. The release schedule keeps elapsed dates under Past releases and preserves
browser-saved picks. Review unresolved cancellations against
the source when needed.

For a local Universal refresh, run `node scripts/refresh-watchlist.mjs` from
the repository root. Without a token, existing JustWatch entries are preserved.
