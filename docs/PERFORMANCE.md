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

Fresh single-preparation process peak reached 591 MiB, within the 600 MiB synthetic target. Cumulative warm high-water marks reached 752.8 MiB, compared with 875.9 MiB earlier, but the harness includes a separate encoded-thumbnail diagnostic before the repeat; those cumulative peaks cannot isolate repeat-preparation memory. This is not a total-memory cap for many documents. Each open document retains its original pixels; one closed source remains for Reopen Closed Screenshot. Native idle CPU is recorded separately after final GUI validation.

Run the current pipeline with `python3 scripts/checks/benchmark-pipeline.py --mode prepared`. A historical baseline must use the corresponding earlier core source; `--mode baseline` alone does not restore the old algorithm. The table above is a recorded historical result, rather than a measurement of every later editor change. Hosted CI and actual OS capture are separate validation axes.

## Native idle sample

The preview binary built from `9751d62`, with a 1280×800 synthetic source open, had no measurable CPU delta over 20.012 seconds at 0.01-second counter resolution. RSS moved from about 89.1 to 72.6 MiB during that interval. This is one finite sample on one Mac, rather than a zero-CPU guarantee or a memory bound for large or multiple documents.
