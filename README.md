# Mallard, for Lyrion Music Server

<p align="center"><img width="640" alt="Mallard, for Lyrion Music Server" src="docs/mallard-banner.png" /></p>

**A new interface for Lyrion Music Server — on your phone, in your browser and on your wall.**

[Website & docs](https://meltface-80.github.io/MusicD-LMS-Remote/) ·
[Install](https://meltface-80.github.io/MusicD-LMS-Remote/install.html) ·
[Downloads](https://meltface-80.github.io/MusicD-LMS-Remote/downloads.html) ·
[What's new](https://meltface-80.github.io/MusicD-LMS-Remote/whats-new.html)

[![Mallard plugin](https://img.shields.io/github/v/release/meltface-80/MusicD-LMS-Remote?label=Mallard%20plugin&color=b08d57)](https://github.com/meltface-80/MusicD-LMS-Remote/releases/latest)
[![Mallard App](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fgithub.com%2Fmeltface-80%2FMusicD-LMS-Remote%2Freleases%2Fdownload%2Fmallard-latest%2Fmallard.json&query=%24.version&prefix=v&label=Mallard%20App&color=b08d57)](https://github.com/meltface-80/MusicD-LMS-Remote/releases/tag/mallard-latest)

<a href="https://buymeacoffee.com/musicd_projects"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me a Coffee" height="48"></a>

| | |
|---|---|
| **Lyrion's plugin repository** | `https://meltface-80.github.io/MusicD-LMS-Remote/helper/repo.xml` |
| **Mallard App (Android)** | [mallard.apk](https://github.com/meltface-80/MusicD-LMS-Remote/releases/download/mallard-latest/mallard.apk) |

Mallard is a new interface for [Lyrion Music Server](https://lyrion.org). It adds what Lyrion doesn't have: Album of
the Day, Label of the Week, Smart Picks, a record-shop Shelf, tags, merged box sets, Dynamic Playlists made from Focus
views, and your phone as a Lyrion player at home and away. It is a Lyrion plugin: Lyrion installs it, runs it and
keeps it up to date. You use it in four places:

- **Mallard App** — every screen, lock-screen and notification controls, a widget, your phone as a
  Lyrion player of its own, music on the phone itself, and Android Auto.
- **The Mallard skin**, in any browser, at `http://<your Lyrion>:9000/mallard`: a copy of Lyrion's Material skin
  (version 6.5.2) built into the plugin, in Mallard's look, dark or light. It is in Lyrion's own skin list too
  (Settings → Interface → Web skin → Mallard), and runs beside Material — stock or your own — without touching it or
  its settings. On an iPhone, add it to the Home Screen. What it is and isn't: [below](#what-it-doesnt-do).
- **The web app**, with Mallard's own screens (Smart Picks, the Shelf, Tags, Dynamic Playlists and the rest), at
  `http://<your Lyrion>:9000/mallard-app`. The skin doesn't have these screens.
- **The wall display**, a TV or tablet as a now-playing screen, at `http://<your Lyrion>:9000/display` (switched on in
  Settings).

Away from home, the Android app plays on the phone itself — Opus at 24-bit/48 kHz (256, 128 or 96 kbps) or bit-perfect, with a USB DAC
if you like — over Tailscale, which Mallard fetches for Lyrion's own system when you switch it on. Your music files are
never written to.

> **Something not working?** Switch on Settings → System → Diagnostic logging, let it happen again, then download the
> log and attach it to an [issue](https://github.com/meltface-80/MusicD-LMS-Remote/issues)
> ([how](https://meltface-80.github.io/MusicD-LMS-Remote/logs.html)).

## Install

Lyrion 9 or later, on any system it runs on: Linux (PC, Raspberry Pi and other ARM boards), Windows or macOS.

1. In Lyrion's web page, **Settings → Plugins → Additional repositories**: paste
   `https://meltface-80.github.io/MusicD-LMS-Remote/helper/repo.xml` and press Apply.
2. Tick **Mallard** (by MusicD Projects) in the plugin list, press Apply, and let Lyrion restart.
3. Open `http://<your Lyrion>:9000/mallard` (or choose Mallard as Lyrion's web skin), or install
   [the Mallard App](https://github.com/meltface-80/MusicD-LMS-Remote/releases/download/mallard-latest/mallard.apk)
   (Android 8.0 or later, or a Fire TV on Fire OS 7 or later), which finds Lyrion on your Wi-Fi by itself.

Lyrion offers each new version in its plugin list, and Settings → System → Mallard Plugin updates it in one tap.
The Mallard App offers its own updates.

### Moving from the Mallard server (Docker)

Until v1.0.90 Mallard ran in its own Docker container. Add the repository and install Mallard in Lyrion as above (the
server's Settings → System → Move to Lyrion → **Add to Lyrion** adds the repository for you), then update the server to
v1.0.90, its last version: once Lyrion runs Mallard it **moves** you — settings, favourites, edits and merges, Dynamic Playlists, play
history, covers and your Tailscale connection — and retires. The apps follow to Lyrion by themselves, and Home shows the
command to remove the old container. The [install page](https://meltface-80.github.io/MusicD-LMS-Remote/install.html#move)
has every step.

## What it does

- **Discovery** — a Home that changes every day: Random Album, Album of the Day, recently played, albums you played
  before but not in the last six months (hidden until there are some — Lyrion's own play counts count), Label of the
  Week and Smart Picks (both off until you switch them on), rows from the Listen Later, ListenBrainz Fresh Releases and
  Audio Time-Machine plugins while Lyrion has them, and any plugin's page (Qobuz's New Releases, say) as a row of its
  own. Smart Picks: six albums a day by artists you don't own, each with its reason — or, with the separate Smart Picks
  plugin in Lyrion, that plugin's picks. Random album radio: whole albums when a queue runs out (hidden while Lyrion's
  Don't Stop The Music is on).
- **The Library** — the whole collection, sorted by release date, year, date added, plays and more (by several at
  once: artist, then release date), and narrowed by
  Lyrion's own library views, genre (every genre an album has, Qobuz and TIDAL albums too), style, your own tags,
  source, decade, year, label, release type, format, sample rate, bit depth, channels or listening history. Save a view
  as a bookmark, or as a Dynamic Playlist that keeps itself up to date; Lyrion's Random Mix and the Dynamic Playlists
  plugin's lists start from the same screen.
- **The Shelf** — the library as a record shop's racks, in both apps and on the wall (off until you switch it on).
- **Albums and artists** — large artwork, full credits, reviews and biographies from Lyrion's Music & Artist Information
  plugin, Pitchfork scores, an album's other versions and an artist's albums on Qobuz and TIDAL; a Discs tab for a set of
  discs, and sets Lyrion lists one disc at a time merged by themselves; a classical album's works grouped; edit an
  album or rescue its artwork, kept by Mallard, never in your files.
- **One search for everything** — your library and every app in Lyrion, Qobuz and TIDAL included.
- **Now playing** — the track's own quality in every room ("FLAC 24/96", "Opus 256 kbps · 24/48 · from FLAC 16/44.1" on the phone away),
  and the volume levelling applied when it is on.
- **This phone** — each phone a Lyrion player of its own: Mallard fetches each track (your file, or Qobuz's or TIDAL's),
  makes it Opus or keeps it bit-perfect, sends it to the phone and keeps the next ones ready; a track already in the
  phone's cache plays from it. The phone is one zone, at home and away: if it is playing when you leave, it plays on;
  otherwise it takes the queue of the zone that played last (switch that off if you like). Coming home, if This phone
  was your room it stays your room; otherwise the Default Home Zone (the zone that played last, unless you choose one)
  gets the phone's queue — or, if that zone is playing, the queue stays on the phone. A queue that moves waits for Play.
- **Downloads** (Android) — a library album's files, as they are or as Opus, kept on the phone with your own music
  folder.
- **Audio Devices** — every Lyrion player, its power, name, maximum volume and Lyrion's settings for it (and random
  album radio, hidden while Lyrion's Don't Stop The Music is on), and the queue's handover between home and away.
- **Split Screen Mode** — on a tablet held sideways, an opened fold or a computer, browsing on the left and Now playing
  with its Queue on the right.
- **Plugins** — every Lyrion plugin's menus in the app (the side menu's Apps), Listen Later,
  Listening History, Pitchfork Reviews and ListenBrainz Fresh Releases as the app's own screens, Audio Time-Machine on
  Home, and installing, updating and removing plugins. Listen Later is built into the Mallard Plugin (it stands aside
  while the original plugin is enabled), with a cover for every saved album.
- **Your Qobuz and TIDAL albums** beside your own files, through Lyrion's Online Music Library, and added to or removed
  from each service's library on the album page.
- **Tags**, as Roon has them — on albums, artists and tracks, read from your files' Roon tags too, shown as pills on
  album and artist pages, and in Lyrion as its own library views.
- **Artists** — every artist in your library from the bottom bar, sorted, found, tagged and chosen.
- **Favourites, both ways** — a heart in Mallard is in Lyrion's Favorites, and an album favourited in Lyrion (Material,
  its own pages, a Squeezebox) is a Mallard favourite. **Bookmarks**, both ways too: Lyrion's library views you made are
  bookmarks, and a bookmark with Focus is a library view in Lyrion.
- **The queue** — drag to reorder, play next, move to the end, remove, or clear what's coming; one track or several.
- **Playlists** — Lyrion's saved playlists: play, create, rename, delete, add albums or tracks to one, and share one as
  text, or import one shared with you. **Share cards** for albums.
- **Mallard's look** — graphite and brass, in the web app and the Android app; the skin dark or light.
- **Backup and restore** of everything Mallard keeps, by hand or on a schedule.
- **A diagnostic log**, off unless you switch it on: Mallard's, the Android app's and Lyrion's own logs in one file,
  without your passwords, keys or addresses.

The [features page](https://meltface-80.github.io/MusicD-LMS-Remote/features.html) has the detail, and
[This phone and away from home](https://meltface-80.github.io/MusicD-LMS-Remote/this-phone.html) how the phone plays.

## What it doesn't do

Mallard is not a one-for-one replacement for Material (or Lyrion's own web pages). Where it stops, from the code:

- **The Mallard skin is Material 6.5.2, copied and renamed.** It moves to a newer Material only when a new Mallard
  plugin ships one; it never follows Material's own releases.
- **The skin keeps its own settings.** Its preferences, themes, custom files and browser storage are its own, so
  Material's settings don't carry over. It only reads Material's shared custom actions when Material is installed.
- **Other plugins' Material add-ons** (Home rows, custom actions, CSS and scripts) appear in the skin only while
  Material itself is installed. A plugin that looks for Material by name doesn't see the skin.
- **The skin doesn't have Mallard's own screens** (Smart Picks, the Shelf, Tags, Dynamic Playlists, This phone). Tags
  and bookmarks reach it only as Lyrion library views.
- **The web app and the Android app aren't complete Lyrion front ends.** They have:
  - no alarms and no sleep timer;
  - only a fixed list of player settings — Lyrion's other settings, server and player, are Lyrion's own pages shown as
    they are;
  - no editing of a saved playlist track by track (no removing or reordering inside it, no saving the queue as one);
  - radio, podcasts and other services only through their plugins' own menus (Apps).
- **Some things are left to Lyrion:** a Dynamic Playlists plugin's list that asks for parameters.
- **Away from home is the Android app only.** The web app has no away settings, and the iPhone has no app (it uses the
  skin or the web app).

Keep Material, or Lyrion's own pages, for those.

## For developers

```
lms-plugin/         Mallard, the Lyrion plugin (Perl): the API, the library index, the phones' players, Tailscale
lms-plugin/test/    its tests (Perl, run by npm test)
public/             the web app, the Shelf and the wall display — no build step; the plugin serves it as web/
android/            Mallard App: :core (pure Kotlin, tested on the JVM) and :app (Compose)
musicdnet/          the Tailscale engine (Go, tsnet), built per platform by musicdnet-lyrion.yml
lms-plugin/MallardHelper/Skin, HTML/   the Mallard skin, GENERATED from Material by tools/skin (npm run skin:build)
lms-plugin/MallardHelper/ListenLater/  the built-in copy of Listen Later (MIT)
index.js, lib/      the Mallard server (Node): the plugin's reference, and the Docker server until v1.0.90
tools/              quality gates, the skin build, the plugin's packing, icon generation
docs/               the website (GitHub Pages), with the plugin's repository in docs/helper/
```

`npm install && npm run tools`, then `npm run check` runs the quality gates (file length, `@ts-check` + `tsc`, ESLint)
and every test. [CLAUDE.md](CLAUDE.md) has the working rules, and [CHANGELOG.md](CHANGELOG.md) what each version
changed.

## Licence

MIT. The Mallard Plugin carries a copy of [Listen Later](https://github.com/SimonArnold002/LMS-Listen-to-Later)
(MIT, Copyright (c) 2026 CrystalGipsy), with its licence in `lms-plugin/MallardHelper/ListenLater/LICENSE`.
Lyrion Music Server is a separate project; Qobuz, TIDAL and Tailscale are trademarks of their owners. This is an
independent project, affiliated with none of them.
