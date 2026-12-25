# Performance

The Performance tool's checks, beside its figures. All work in QA builds.

- [Weak device](#weak-device)
- [Closed pages still in memory](#closed-pages-still-in-memory)
- [Images on the open pages](#images-on-the-open-pages)

## Weak device

Runs the app as an old phone would, to see where it stutters. Performance,
**Weak device**, choose, close the panel and use the app; then look at the slow
frames and the slow screens.

| Setting | What it does |
| --- | --- |
| Speed: 2x, 4x, 6x slower | Each frame takes that many times as long to prepare. One that no longer fits is dropped, as on such a phone. |
| Little memory for images | An image cache of 25 MB instead of Flutter's 100 MB. |
| Low memory warning | What the system sends when memory runs out: Flutter clears its images, and the app's `didHaveMemoryPressure` runs. |

- Choose it in a QA build: a debug build is several times slower already.
- Only the work inside a frame is slowed (animations, build, layout, paint):
  not the GPU's drawing, nor code between two frames, such as parsing a large
  reply, nor other isolates. For a slow network, use
  [Network chaos](networking.md).
- It adds at most a second to a frame, and nothing while the panel is open.
- The Performance tile says **On** meanwhile, and so does a bug report. A
  slow frame seen meanwhile keeps the mark `4x slower` in the list, apart from
  the device's own.
- It is off once the app is closed and opened again, not after a restart in
  place from the panel.
- Where Flutter runs on the platform's own thread (iOS and Android, by
  default), native views and plugins, such as a map, can slow down with it.

## Closed pages still in memory

A page that is closed should leave the memory. It stays when something still
holds its state or its `BuildContext`: a listener, a timer or a stream
subscription that `dispose()` does not cancel.

1. Add `DevScope.navigatorObserver()` to each navigator whose pages to
   follow (a `ShellRoute` has its own).
2. Open and close a page three times.
3. Performance, **Closed pages still in memory**, **Check the memory**.

- Still there after two closings or more is a leak. After a single one it may
  be Flutter, which can keep the last page a while.
- One card is one page, with the route it was on. A kept `BuildContext` keeps
  the whole page, so the card also names the stateful widgets that stayed with
  it: any of them can be the cause.
- When only a part of the page stayed, the card is named by the outermost
  widget of that part.
- Pages without state are followed too, and dialogs and sheets. A route that
  builds a `Scaffold` itself is known by its name: give it one.
- What is around a page (`GestureDetector`, `MultiBlocProvider`, `Consumer`…)
  is passed over for the page's own widget. A package's is told by its name,
  so not in an obfuscated build.
- Private widgets (`_OrderRow`) and Flutter's own are left out. An obfuscated
  build shows obfuscated names, and may list some of a package's.
- A page inside a tab or a `PageView` closes with the route it is on.
- The check fills memory for a moment, so that Dart frees what nothing uses:
  the app can stutter for a few seconds. Only weak references are kept, so
  the tool keeps no page alive itself.
- Not on the web, where nothing tells when memory was freed.

## Images on the open pages

Lists the images of the app's open pages by their size in memory, which
depends on their pixels, not on the size of their file. One much larger than
shown comes with the width to decode it at:

| Shown with | Give it |
| --- | --- |
| `Image.network`, `Image.asset`… | `cacheWidth` |
| `CachedNetworkImage` | `memCacheWidth` |
| a `DecorationImage` | `ResizeImage(provider, width: …)` |

SVGs are left out: they are drawn, not decoded.
