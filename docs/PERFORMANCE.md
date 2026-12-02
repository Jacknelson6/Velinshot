# Performance evidence

The app retains full-resolution source pixels for export while reusing one reduced display proxy for editing. Decode, exact balance and source preparation run on a serial worker. A newer request cancels queued work and suppresses stale delivery. Batch imports wait for main-thread presentation before preparing the next document. There are no recurring idle render timers or polling services.

Exact balance classifies whole rows and columns at original resolution, stopping each edge at its first non-flat line, and is checked against a brute-force oracle that classifies every line. It reads the retained bitmap directly without downsampling thin marks. On a synthetic 8.85 MP frame it measured about 26 ms in release against about 54 ms for the earlier scan (33.18 MP: about 115 ms against 205 ms). A retained normalization bitmap avoids a second owned full-size byte-array copy. Frozen encoded input uses a bounded bulk read plus a bounded short-read/growth continuation.

## Measurement scope

Release synthetic benchmarks cover PNG, JPEG and HEIC at tiny, 1.6 MP, 8.85 MP and 33.18 MP, plus high-entropy and alpha fixtures. Reports separate encoded read/metadata, native decode, exact balance, first render, proxy creation and three style redraws. Fresh-process means app-cache cold, with OS cache uncontrolled; warm is a same-process repeat. No global cache purge is used. These timings exclude actual OS capture, clipboard transfer and GUI compositor paint.

## Historical pipeline comparison

This comparison predates preview 1 and measures image preparation rather than complete capture or GUI latency. Four alternating AB/BA pairs used core source from 85c74a9 and the optimized core, identical fixture bytes, 40 fresh child processes and 80 cold/warm records. All source dimensions and crop bounds matched; source and fixture hashes were unchanged during the comparison.

| Fresh-process preparation | Earlier median | Optimized median | Optimized range |
|---|---:|---:|---:|
|8.85 MP UI PNG|210.5 ms|95.5 ms|90.6-101.1 ms|
|33.18 MP UI PNG|725.1 ms|282.4 ms|262.1-342.9 ms|
|33.18 MP UI JPEG|821.9 ms|385.6 ms|366.5-408.1 ms|
|33.18 MP UI HEIC|857.4 ms|470.0 ms|417.2-627.9 ms|
|33.18 MP high-entropy PNG|632.5 ms|761.2 ms|Variable|

Fresh-process preparation CPU medians for the first four rows changed 207.4→96.7, 710.2→271.2, 730.2→292.8 and 696.4→296.3 ms. Three cached style redraws on the 33 MP UI PNG changed 149.7→39.7 ms elapsed and 154.5→45.2 ms CPU. These are finite synthetic measurements on one M2 Mac, not universal promises.

The high-entropy PNG is a real tradeoff: fresh median was slower, while its warm median changed 653.8→612.1 ms with broad ranges. Retaining a frozen encoded input and creating a reusable proxy add work to an image dominated by decompression. No universal instant-load claim is made.

Fresh single-preparation process peak reached 591 MiB, within the 600 MiB synthetic target. Cumulative warm high-water marks reached 752.8 MiB, compared with 875.9 MiB earlier, but the harness includes a separate encoded-thumbnail diagnostic before the repeat; those cumulative peaks cannot isolate repeat-preparation memory. This is not a total-memory cap for many documents. Each open document retains its original pixels; the last closed source is kept on disk for Reopen Closed Screenshot, not in memory. Native idle CPU is recorded separately after final GUI validation.

Run the current pipeline with `python3 scripts/checks/benchmark-pipeline.py --mode prepared`. A historical baseline must use the corresponding earlier core source; `--mode baseline` alone does not restore the old algorithm. The table above is a recorded historical result, rather than a measurement of every later editor change. Hosted CI and actual OS capture are separate validation axes.

## Native idle sample

The preview binary built from `9751d62`, with a 1280×800 synthetic source open, had no measurable CPU delta over 20.012 seconds at 0.01-second counter resolution. RSS moved from about 89.1 to 72.6 MiB during that interval. This is one finite sample on one Mac, rather than a zero-CPU guarantee or a memory bound for large or multiple documents.

## Memory after the last window closes (2026-12-01)

`scripts/measure-idle.sh path/to/Velinshot.app [runs] [results.tsv]` measures one build in four states: (1) fresh launch to Home, (2) after opening and closing three Editors with Home still open, (3) after closing Home, (4) after a further 60 s idle. The hidden `--measure-script` launch argument (`Sources/Velinshot/MeasureScript.swift`) opens the demo image in three Editors and closes them, then closes every window, at fixed times; the shell waits fixed times and samples, with no polling. Each sample records RSS (`ps`), physical footprint (`footprint`, the figure Activity Monitor shows as Memory) and CPU as the change in cumulative CPU time over a 10 s window. The app runs as a copy with a throwaway bundle identifier and `CFFIXED_USER_HOME` pointing at a temporary folder, so the owner's settings, history and support files are never read or written; the script stops with an error if they change.

"Before" is main at `0266afd` plus only the measurement driver (the earlier build has no `--measure-script`, so the driver was added to a copy of that source; its Home is the earlier welcome window). "After" is this branch. Two runs each; the table shows the median (with two runs, the mean of both).

| State | Before footprint | After footprint | Before RSS | After RSS | CPU before / after |
|---|---:|---:|---:|---:|---:|
|1 Home after launch|25.3 MiB|26.3 MiB|65.0 MiB|79.9 MiB|0.05% / 0%|
|2 Three Editors closed, Home open|74.9 MiB|97.6 MiB|109.4 MiB|152.3 MiB|0% / 0.05%|
|3 Home closed|72.4 MiB|65.3 MiB|73.6 MiB|84.2 MiB|0% / 0.1%|
|4 After 60 s idle|72.4 MiB|65.3 MiB|58.6 MiB|60.6 MiB|0% / 0%|

What changed: a closed Editor now frees its source, preview, canvas, background proxy and undo stack (checked in-app with weak references), the last closed screenshot lives in one file in Application Support instead of in memory, and once the last window has closed the app returns freed malloc pages to macOS. Idle footprint with nothing open fell by about 7 MiB. CPU stayed at or near zero in every state; Sparkle's scheduled check is off by default and there are no idle timers.

What did not change: footprint with nothing open is still about 40 MiB above a fresh launch. A heap inspection of state 4 found no Velinshot image buffers; the remainder is framework state created by drawing windows at all, chiefly about 17 MiB of ColorSync and CoreGraphics colour-conversion caches, Core Animation and AppKit caches, and malloc pages that stay fragmented. Removing that would need the menu bar presence to live in a separate small process (the full app quitting when its last window closes) or a lighter drawing path; both are larger changes left as recommendations. With Home open, this branch uses more than the old welcome window, as Home holds a grid and more controls. RSS moves by tens of MiB between samples as macOS compresses and reclaims pages, so footprint is the steadier figure.

These are two runs on one Mac (Apple M4, 16 GB, macOS 26.6.2) with the demo image, not a bound for large or many screenshots.
