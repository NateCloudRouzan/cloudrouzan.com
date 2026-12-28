# Posting to Personal

Run `npm run dev` in a feature branch and open the localhost URL with
`/Personal/` appended. Choose a section and expand **Add a goal** or
**Add a trip**. Trips take a date, notes and one optional cover photo.
The browser resizes the photo to at most 1440 pixels on its longest side
and re-encodes it as JPEG. Keep the original separately.

**Save locally** updates `src/personal/entries.json`. Use **Mark complete**
or **Reopen** to update goals. To correct or remove an entry, edit its
object in that file. Only include information and images suitable for public
Git history and previews. Review the changes, run the build and type check,
then follow [the deployment workflow](DEPLOYMENT.md) to publish.
The deployed site has no editing endpoint.

In Travel, expand **Add a trip** and click the map to place a pin.
Click again to move it before saving. Use an approximate location if
you want to avoid publishing an exact address. World and US reset the
map view. A pin links to every trip saved at those coordinates.
