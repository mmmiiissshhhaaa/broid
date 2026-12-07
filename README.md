# Broid

A Mac app: paste a SoundCloud DJ set link, get its tracklist.

## Plan

1. **Fetch** – comments and metadata with `yt-dlp`; audio with DownCloud's
   download script, or the copy already in Downloads.
2. **Comments (primary)** – Claude Sonnet 5.5 pulls track names out of the
   timestamped comments, pairs replies with questions and merges repeats.
   Every name must cite the comment it came from.
3. **Shazam (gaps only)** – comments win. Skip any 30 s segment with a
   confident comment name, and the segments between two mentions of the same
   track. Check the rest with a 12 s clip each, one request about every 3 s,
   backing off on errors. Results are saved per set.
4. **Merge** – each row is a listener ID or a Shazam ID; gaps stay "ID".

## Build order

Comment parsing test, ShazamKit test, window mock, engine, app.

API keys live in the macOS Keychain, never in this repo.
