# Developing iytm

What it takes to build iytm, how it works, where things are, and how it is tested and released. What
it does for those who listen is in the [README](../README.md).

## Build and run

Building needs iyi 0.22.0 and the Visual C++ build tools.

```powershell
iyi build --release iytm.iyi -o iytm.exe
```

The exe runs on Windows 10 or later, x64, with nothing installed beside it. `iyi run iytm.iyi`
builds and starts a debug build. In a debug build kilim reports its own errors to its authors, unless
`KILIM_TELEMETRY=0` is set; a release build has none of that code.

On its first start, and whenever the exe has moved, iytm puts a shortcut to itself in the Start
menu. Windows names an app's media card after that shortcut and says "Unknown app" without one. An
exe under `%TEMP%`, where `iyi run` builds, writes none.

| Variable | |
|---|---|
| `IYTM_DATA` | The library file, instead of `%APPDATA%\iytm\library.json` |
| `IYTM_MUSIC` | The folder of exported playlists, instead of `Music\iytm` |
| `IYTM_DNS=system` | Host names from the machine's own name servers only |
| `IYTM_FPS=1` | Prints each second how many frames were drawn and how long they took |
| `IYTM_MEM=1` | Prints every five seconds how much memory is held and how much of the heap is in use |

### macOS

On an Apple silicon Mac with iyi 0.22.0 and Xcode's command line tools:

```sh
dev/macos/bundle.sh
```

makes `build/iytm.app`, signed ad hoc, for macOS 13 or later. The library is in
`~/Library/Application Support/iytm`, covers in `~/Library/Caches/iytm`. Each file that talks to
Windows has its macOS half beside it: CoreAudio for WASAPI, Now Playing for the media card and the
media keys, NSSavePanel and NSOpenPanel for the file dialogs, an NSPanel for the island.

## How it works

### Threads

The window and the engine have a thread each. Everything else (the loader, searches, covers, writing
the library) is a task on one of three more. The window sends commands over a channel and reads the
engine's status from another. Windows' multimedia scheduler runs the engine's thread ahead of
ordinary programs, so a build that takes every processor does not make the music stutter.

### Requests

iyi's own resolver asks the servers in the Windows registry, in plaintext over UDP, and does not
read Windows' DNS over HTTPS setting. Where plaintext DNS is dropped, every request fails
([iyilang/iyi#384](https://github.com/iyilang/iyi/issues/384)). So `iytm/net.iyi` asks Cloudflare
over HTTPS, then Google, both at their addresses, then the machine's servers, and starts with the
one that answered last. Connections are kept open for the next request.

### Streams

The player API is asked the way YouTube's visionOS app asks, which gives plain addresses that need
no JavaScript. The loader fetches the first 256 KiB (about 16 s of audio), then the rest of the
first MiB and ranges of at least 1 MiB after it, all at once. The engine reads on as each part
comes, so a song starts from its first part, about 1.5 s after the click. The parts are never put
together, so a song is in memory once.

### Sound

The engine demuxes WebM, decodes Opus and writes to WASAPI, just ahead of the device's buffer. When
a song is all written it hands over to the next without emptying the buffer; during a crossfade it
decodes both. Once a second it asks which device Windows plays to, and moves there when that is
another one.

### The decoder

`iytm/opus` is written in iyi after libopus: range decoder, bit allocation, energies, PVQ, stereo,
folding, anti-collapse, inverse MDCT, pitch postfilter, de-emphasis. It covers CELT, which is all
YouTube's Opus streams (format 251) checked so far use; SILK, hybrid frames and packet loss
concealment are left out. Compared with libopus sample by sample, the largest difference over a 235
s song was 4e-7 (137.8 dB SNR).

### The library

`library.json` is written when something changes and every 5 seconds while a song plays: whole into
another file, which then takes its place in one step, so a crash or a power cut does not leave half
a library. `library.json.bak` beside it is the library as it was when iytm last started. If
`library.json` is damaged or gone, iytm goes back to that copy, says so, and keeps the damaged file
as `library.json.bad`. Restoring a backup first copies the library to `library-<date>-<time>.json`.

One iytm is open at a time for a library. Started again, it brings the open window to the front.

Covers are kept in `%LOCALAPPDATA%\iytm\covers`, up to 50 MB; those used least lately go first.

### When something fails

A song that cannot be had is passed over, with the reason under the list. When YouTube itself cannot
be reached, which would be so for every song, none is: the engine keeps its place and what has come
of the file, and asks again, after a second at first and every ten at most. A panic in a task costs
what it was working on and nothing more (`iytm/attempt.iyi`).

## Source

| File | |
|---|---|
| `iytm.iyi` | The entry: makes the window, starts the engine and the tasks beside it |
| `iytm/main_window.iyi` | The window: its views, the queue, the player bar, menus and keys |
| `iytm/home.iyi` | The user's own Home and the songs to make mixes of |
| `iytm/ui.iyi`, `shelf.iyi`, `sidebar.iyi` | iytm's own widgets |
| `iytm/style.iyi`, `icons.iyi` | The palettes and the stylesheet; the line icons and the logo |
| `iytm/covers.iyi`, `jpeg.iyi` | Covers fetched, decoded and cut to size, on disk and in memory |
| `iytm/fit.iyi`, `stretch.iyi`, `tidy.iyi` | Text cut to a width, backdrops, and a small heap |
| `iytm/lang.iyi` | The texts, in English and Turkish |
| `iytm/store.iyi`, `song_json.iyi` | The library file |
| `iytm/backup.iyi`, `file_dialog.iyi` | Backups, and Windows' own dialogs to choose their file |
| `iytm/listening.iyi` | Seconds listened per hour, for the sidebar's week |
| `iytm/net.iyi` | Every request: host names, connections |
| `iytm/search.iyi`, `slim.iyi` | Search, Home, playlists, radios, artists and albums over InnerTube |
| `iytm/lyrics.iyi` | Lyrics, timed or plain |
| `iytm/stream.iyi` | A song's address and its file |
| `iytm/engine.iyi` | Playback: queue, decoding, output, seeking, volume, repeat, crossfade |
| `iytm/audio/` | WASAPI output, the WebM demuxer, the engine thread's priority |
| `iytm/opus/` | The Opus (CELT) decoder |
| `iytm/island.iyi` | The island, a second window |
| `iytm/smtc.iyi`, `media_keys.iyi` | Windows' media card and the media keys |
| `iytm/identity.iyi`, `window_app.iyi`, `one_copy.iyi` | The app id and shortcut, the exe's kind and icon, one open copy |
| `iytm/disk.iyi`, `attempt.iyi` | File calls and work whose failure is an answer and not a panic |
| `iytm/selftest.iyi`, `steps.iyi`, `shots.iyi` | The self-test and the screenshots |

`assets/iytm.res` holds the exe's icon and version information. It is checked in, so a build needs
no resource compiler. After changing `assets/iytm.rc` or `assets/iytm.ico`, compile it again:

```powershell
rc /nologo /fo assets\iytm.res assets\iytm.rc
```

## Testing

Each `dev/*_check.iyi` runs on its own, for example `iyi run dev/engine_check.iyi`, and ends with
code 0 when all is well. Their first lines say what they check and which variables they read.

These need no network and no sound card, and CI runs them:

| Check | |
|---|---|
| `library_check`, `backup_check` | The library saved, loaded, damaged, gone; backed up and restored |
| `disk_check` | Every file call, refused by Windows once |
| `net_check` | Host names while some of the ways to ask never answer |
| `outage_check` | The queue while YouTube cannot be reached |
| `webm_check`, `celt_check` | The demuxer and the decoder on `dev/fixtures/tone.webm` |
| `jpeg_check` | `dev/fixtures/*.jpg` against libjpeg's pixels |
| `cover_check` | The limits of the covers on disk and in memory |
| `look_check` | The stylesheet, the sidebar's numbers, the shelves' keys, the island's spring |

These need an audio device: `tone_check`, `fade_check`, `device_check` (CI runs its one part that
does not) and `opus_play`. `pcm_check` compares the decoder's output with another decoder's. These
need YouTube: `search_check`, `page_check`, `list_check`, `radio_check`, `lyrics_check`,
`stream_check`, `engine_check`, and `resolve_survey`, which counts how often the player API fails a
song.

The self-test drives the window as a person would: it searches, plays, uses the media keys and the
media card, makes and imports playlists, opens artists, albums and lyrics, restores a backup, and
takes screenshots on the way. It needs YouTube and a sound card, and refuses to run on your own
library:

```powershell
$env:IYTM_DATA="$env:TEMP\iytm\library.json"; $env:IYTM_MUSIC="$env:TEMP\iytm\music"; $env:IYTM_SELFTEST="$env:TEMP\iytm\shot.bmp"; iyi run iytm.iyi
```

Then, on the same library, the restore check starts the app again and waits for the queue to come
back where it stopped:

```powershell
Remove-Item Env:IYTM_SELFTEST; $env:IYTM_SELFTEST_RESTORE="1"; iyi run iytm.iyi
```

`IYTM_SOAK=<minutes>` plays a radio for that long, going from page to page, for measuring memory.
`IYTM_SHOTS=<folder>` takes the screenshots of a made-up library, with no network. The README's
pictures are these at 200%, with a title bar drawn around the window.

CI (`.github/workflows/ci.yml`) also type-checks everything, builds the release exe, checks its icon
and version and that it needs no Visual C++ runtime, starts it for 15 s, and keeps the screenshots
and the exe as artifacts.

## Releasing

1. Put the version in `iytm/version.iyi` and `assets/iytm.rc` (two numbers, two strings), and
   compile `assets/iytm.res`.
2. Tag the commit and push the tag: `git tag -a vX.Y.Z -m "iytm X.Y.Z"`, `git push origin vX.Y.Z`.

CI refuses an exe whose version is not the tag's, and makes the GitHub release with the exe, its
SHA-256, `LICENSE` and `THIRD-PARTY.txt`. The release notes are `docs/releases/vX.Y.Z.md` when it is
there, else the tag's message.

## What YouTube can break

- YouTube can turn off the client the player API is asked as at any time. Songs then do not play
  until iytm asks another way.
- Now and then the player API gives addresses that serve only the first MiB of a file, about a
  minute of audio. In 450 asks with `resolve_survey` that came once, as a burst of 18. The loader
  asks again as a new visitor, for up to five addresses in all, while that minute plays; when none
  is whole, the queue goes on.
- It may also take a visitor for a bot. The loader then asks once more as a new one, and if that is
  turned away too, the queue waits, up to a minute between tries.
- Songs that are music videos have a video still for a cover. Progressive JPEGs are not read.
