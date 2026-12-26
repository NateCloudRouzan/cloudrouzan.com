# Clarke family cookbook

The public reader at `/Cookbook/` links to `#recipes` and `#recipe/shrimp-mold`.
The numbers in src/cookbook/recipes.ts are vertical positions in the 1800px scans.
Keep published IDs stable when correcting titles. Recipes use the scan for the
actual quantities and method. Search covers titles only.

## Discussion

The existing Worker handles /api/cookbook/ with the dedicated clarke-cookbook D1
binding. Initialize a new local database with
`wrangler d1 execute clarke-cookbook --local --file=src/cookbook/schema.sql`,
then run `npm run build` and `wrangler dev --local`. Vite alone cannot serve the API.

Posts are immediately public. Display names are unverified. Images and videos
retain metadata. Each browser stores a random delete key per post. Clearing site
data loses those keys. The API allows 12 posts per hour per salted network
address hash and 150 globally. Rate records expire on later submissions.
Each attachment is limited to 8 MiB. At 300 MB of attachments only text posts
can be added. The total limit is 20,000 posts. Monitor D1 usage as the collection
grows. File signatures are checked but content is not reviewed automatically.

## Owner moderation

In Cloudflare D1, open clarke-cookbook and its Console. Locate the specific
post using its recipe slug and compare the date and text before deleting.

```sql
SELECT id, author, note, datetime(created/1000,'unixepoch'), size
FROM cookbook_posts WHERE recipe='shrimp-mold' ORDER BY created DESC;
```

To remove a confirmed unwanted post, substitute its exact ID below. The
foreign key also removes its attachment.

```sql
DELETE FROM cookbook_posts WHERE id='replace-with-confirmed-post-id';
```
