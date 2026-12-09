# Broid

Paste a SoundCloud DJ set link, get its tracklist.

Open **Broid**, paste a link and press Find tracks. Your API key can be added
in Settings (⌘,). The same engine also runs from the command line:

```
./broid <soundcloud link> [--refresh] [--all]
```

## How it works

1. **Fetch** the set's details and timestamped comments with `yt-dlp`.
2. **Comments first:** Claude Sonnet 5.5 pulls out the tracks listeners name.
   A name that isn't in the comments it cites is thrown away.
3. **Shazam fills in:** ShazamKit checks a 12 s clip from every 30 s the
   comments don't cover, one request every half second, then retries the misses at
   other speeds. The copy in Downloads is used if there is one.
4. **Double-check:** a track Shazam heard once is checked again 45 s later.
5. **Merge:** comments win. A Shazam track is listed only if it is heard at
   two points at least 30 s apart, or a comment names it too. `--all` shows the
   one-off matches.

The from and to times are estimates. The change between two tracks comes from
where in the new track Shazam matched, when that is plausible, and is otherwise
halfway between the last sign of one and the first sign of the next.

Results are saved in `~/Library/Application Support/Broid/sets`, so a rerun or
an interrupted scan repeats nothing. `--refresh` reads the comments again.

## Setup

- `brew install yt-dlp ffmpeg`
- Xcode, signed in to the developer team, with ShazamKit enabled on the app ID
  `com.michaelpopov.broid`
- An Anthropic API key in the Keychain:
  `security add-generic-password -a "$USER" -s broid-anthropic -w`

## Tests

```
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test
```
