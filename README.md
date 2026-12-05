# Inkwell

A native SwiftUI manga reader for iPhone and iPad, powered by the public [MangaDex API](https://api.mangadex.org/docs/). Requires iOS 17.

## Features

- **Browse**: popular, latest updates, top rated and recently added, with infinite scroll and search
- **Manga details**: cover, creators, status, tags and description, plus the full chapter list with scanlation groups. Swipe a chapter to mark it read, or long-press it to mark everything before it.
- **Reader**: vertical (webtoon) scroll, or paged left-to-right or right-to-left. Pinch to zoom in paged mode, tap the edges to turn pages, tap the middle to show controls. Includes a page slider, previous/next chapter buttons, data-saver images and preloading of upcoming pages.
- **Library**: saved titles, sortable and filterable. Stored on the device with SwiftData.
- **Updates**: the newest chapters across your library, with unread dots
- **History**: resume where you left off, down to the page
- **Settings**: chapter language, content-rating filters, default reader mode, data saver, clear cache

## Building on a Mac

```bash
brew install xcodegen
xcodegen generate
open Inkwell.xcodeproj
```

In Xcode, select the **Inkwell** target and go to **Signing & Capabilities**. Choose your team (a free Apple ID works) and change the bundle ID to something unique. Then run it on your device.

## Building without a Mac (from Windows)

1. Push this folder to a GitHub repository. Use a private one if you like.
2. The **Build unsigned IPA** workflow (`.github/workflows/build-ipa.yml`) runs on GitHub's free macOS runners. Open the **Actions** tab, pick the run, and download the `Inkwell-ipa` artifact.
3. Install it on your iPhone with [Sideloadly](https://sideloadly.io) or [AltStore](https://altstore.io) on Windows. They sign the app with your Apple ID. With a free Apple ID, apps expire after 7 days and need re-signing. A paid developer account lasts a year.

## Project layout

```
Inkwell/
  App/InkwellApp.swift         entry point + tab bar
  Models/APIModels.swift       Decodable MangaDex types (manga, chapter, at-home)
  Models/SavedManga.swift      SwiftData model for library + reading progress
  Services/MangaDexAPI.swift   API client (rate-limited to ~4 req/s)
  Services/ImagePipeline.swift image download, memory + disk cache, prefetch
  Services/Prefs.swift         settings keys, reader modes
  Views/                       Browse, Detail, Reader, Library, Updates, History, Settings
```

## Notes

- MangaDex asks clients to send an honest User-Agent and stay around 5 requests per second. The client handles both.
- Chapters hosted on external sites (official publishers) are filtered out, because MangaDex doesn't serve their pages.
- Not affiliated with MangaDex.
