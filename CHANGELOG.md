# Changelog

## [2.3.1](https://github.com/oscnord/FramePeek/compare/v2.3.0...v2.3.1) (2026-12-30)


### Bug Fixes

* let the app install its own updates ([#76](https://github.com/oscnord/FramePeek/issues/76)) ([5e3d4dc](https://github.com/oscnord/FramePeek/commit/5e3d4dc9aa2f5976f2a72a54343b3f82296dc852))

## [2.3.0](https://github.com/oscnord/FramePeek/compare/v2.2.1...v2.3.0) (2026-12-30)


### Features

* open files from Finder and the Dock ([#75](https://github.com/oscnord/FramePeek/issues/75)) ([618bf20](https://github.com/oscnord/FramePeek/commit/618bf206c00be28c750b58a66ead1588ee1eb80f))


### Bug Fixes

* write decimals the same way everywhere ([#73](https://github.com/oscnord/FramePeek/issues/73)) ([9dd10c6](https://github.com/oscnord/FramePeek/commit/9dd10c6b8176a937e528066f954c36fb30731ee0))

## [2.2.1](https://github.com/oscnord/FramePeek/compare/v2.2.0...v2.2.1) (2026-12-30)


### Bug Fixes

* **cli:** report the released version ([#67](https://github.com/oscnord/FramePeek/issues/67)) ([461a5de](https://github.com/oscnord/FramePeek/commit/461a5de854ba947049026d4133d161f47fb944c3))

## [2.2.0](https://github.com/oscnord/FramePeek/compare/v2.1.0...v2.2.0) (2026-12-28)


### Features

* **cli:** add --channels, --atmos, --audio-track and --atmos-time ([bf38655](https://github.com/oscnord/FramePeek/commit/bf3865512398a19ce88b26ba0d7e9eb88cf5afaa))
* give the MCP server, CLI and HTTP server channel levels, Dolby Atmos and a spectrogram ([#65](https://github.com/oscnord/FramePeek/issues/65)) ([bf38655](https://github.com/oscnord/FramePeek/commit/bf3865512398a19ce88b26ba0d7e9eb88cf5afaa))
* **mcp:** return a spectrogram of an audio track as a picture ([bf38655](https://github.com/oscnord/FramePeek/commit/bf3865512398a19ce88b26ba0d7e9eb88cf5afaa))


### Bug Fixes

* **cli:** give a result for WAV files with an infinite sample ([bf38655](https://github.com/oscnord/FramePeek/commit/bf3865512398a19ce88b26ba0d7e9eb88cf5afaa))
* leave gaps in the audio blank in the spectrogram ([bf38655](https://github.com/oscnord/FramePeek/commit/bf3865512398a19ce88b26ba0d7e9eb88cf5afaa))

## [2.1.0](https://github.com/oscnord/FramePeek/compare/v2.0.0...v2.1.0) (2026-12-28)


### Features

* add a page for audio files, Dolby Atmos in 3D, and CMAF and AVI support ([#63](https://github.com/oscnord/FramePeek/issues/63)) ([ab4c93e](https://github.com/oscnord/FramePeek/commit/ab4c93ece93669204a6a06ce0dcf0d0316958003))
* analyze H.264 in AVI files in the CLI and server ([ab4c93e](https://github.com/oscnord/FramePeek/commit/ab4c93ece93669204a6a06ce0dcf0d0316958003))
* open CMAF files (.cmfa, .cmfv and .m4s) ([ab4c93e](https://github.com/oscnord/FramePeek/commit/ab4c93ece93669204a6a06ce0dcf0d0316958003))
* show where the objects of a Dolby Atmos track are in a 3D room ([ab4c93e](https://github.com/oscnord/FramePeek/commit/ab4c93ece93669204a6a06ce0dcf0d0316958003))


### Bug Fixes

* clear the playback position in the charts when the player closes ([ab4c93e](https://github.com/oscnord/FramePeek/commit/ab4c93ece93669204a6a06ce0dcf0d0316958003))
* let the open dialog choose audio files ([ab4c93e](https://github.com/oscnord/FramePeek/commit/ab4c93ece93669204a6a06ce0dcf0d0316958003))
* show the measured bitrate and exact frame rate of MPEG streams ([ab4c93e](https://github.com/oscnord/FramePeek/commit/ab4c93ece93669204a6a06ce0dcf0d0316958003))
* show the right length, bitrate and frame rate for fragmented files ([ab4c93e](https://github.com/oscnord/FramePeek/commit/ab4c93ece93669204a6a06ce0dcf0d0316958003))

## [2.0.0](https://github.com/oscnord/FramePeek/compare/v1.5.0...v2.0.0) (2026-12-28)


### ⚠ BREAKING CHANGES

* the CLI exits with an error when a file fails, and the CLI and server leave out metadata when only loudness is asked for. The server answers 429 when 100 jobs are waiting and turns away web pages from other sites.

### Features

* **cli:** measure color and write thumbnails ([ed94131](https://github.com/oscnord/FramePeek/commit/ed941319aa614e23593683d250b0b751075b30bb))
* open files without the page jumping ([ed94131](https://github.com/oscnord/FramePeek/commit/ed941319aa614e23593683d250b0b751075b30bb))
* **player:** show and hide the safe area guides with G ([ed94131](https://github.com/oscnord/FramePeek/commit/ed941319aa614e23593683d250b0b751075b30bb))
* **player:** show the real frame types of the current group ([ed94131](https://github.com/oscnord/FramePeek/commit/ed941319aa614e23593683d250b0b751075b30bb))
* say when a file is damaged or cut short, in the app, CLI and server ([ed94131](https://github.com/oscnord/FramePeek/commit/ed941319aa614e23593683d250b0b751075b30bb))
* **sync:** show where the picture freezes ([ed94131](https://github.com/oscnord/FramePeek/commit/ed941319aa614e23593683d250b0b751075b30bb))


### Bug Fixes

* **analysis:** stop files with several audio tracks from freezing the app ([ed94131](https://github.com/oscnord/FramePeek/commit/ed941319aa614e23593683d250b0b751075b30bb))
* **bitrate:** cover the whole file and match ffprobe ([ed94131](https://github.com/oscnord/FramePeek/commit/ed941319aa614e23593683d250b0b751075b30bb))
* **charts:** show the same timecodes as the player ([ed94131](https://github.com/oscnord/FramePeek/commit/ed941319aa614e23593683d250b0b751075b30bb))
* **cli:** start the released command line tool again ([ed94131](https://github.com/oscnord/FramePeek/commit/ed941319aa614e23593683d250b0b751075b30bb))
* **color:** measure frames in their own color space ([ed94131](https://github.com/oscnord/FramePeek/commit/ed941319aa614e23593683d250b0b751075b30bb))
* **files:** open recent files after a restart ([ed94131](https://github.com/oscnord/FramePeek/commit/ed941319aa614e23593683d250b0b751075b30bb))
* **gop:** read the right groups, keyframes and frame types ([ed94131](https://github.com/oscnord/FramePeek/commit/ed941319aa614e23593683d250b0b751075b30bb))
* **loudness:** measure 5.1 audio by the standard, also in WAV, FLAC and Opus ([ed94131](https://github.com/oscnord/FramePeek/commit/ed941319aa614e23593683d250b0b751075b30bb))
* **metadata:** report the right resolution, aspect ratio, chroma format and bit depth ([ed94131](https://github.com/oscnord/FramePeek/commit/ed941319aa614e23593683d250b0b751075b30bb))
* **player:** keep the info panel inside the window and step exactly one frame ([ed94131](https://github.com/oscnord/FramePeek/commit/ed941319aa614e23593683d250b0b751075b30bb))
* **server:** send complete webhooks and fail a job whose result cannot be saved ([ed94131](https://github.com/oscnord/FramePeek/commit/ed941319aa614e23593683d250b0b751075b30bb))
* **sync:** measure offsets and frame intervals on the playback clock ([ed94131](https://github.com/oscnord/FramePeek/commit/ed941319aa614e23593683d250b0b751075b30bb))


### Performance

* analyse a two-hour MP4 in 4.8 s instead of 12.9 s ([ed94131](https://github.com/oscnord/FramePeek/commit/ed941319aa614e23593683d250b0b751075b30bb))
* **color:** analyse a two-minute clip in 1.7 s instead of 7.4 s ([ed94131](https://github.com/oscnord/FramePeek/commit/ed941319aa614e23593683d250b0b751075b30bb))
* **player:** use 9% of the main thread for 4K playback instead of 27 to 45% ([ed94131](https://github.com/oscnord/FramePeek/commit/ed941319aa614e23593683d250b0b751075b30bb))


### Refactoring

* overhaul analysis, player, window and server ([#61](https://github.com/oscnord/FramePeek/issues/61)) ([ed94131](https://github.com/oscnord/FramePeek/commit/ed941319aa614e23593683d250b0b751075b30bb))

## [1.5.0](https://github.com/oscnord/FramePeek/compare/v1.4.0...v1.5.0) (2026-09-17)


### Features

* remember inspector and sidebar layout, fix macOS 27 launch crash ([#58](https://github.com/oscnord/FramePeek/issues/58)) ([4064d26](https://github.com/oscnord/FramePeek/commit/4064d265e88adff8f738f26a9a6a2d57d6f38b5d))


### Bug Fixes

* app icon on macos27 ([7bf792f](https://github.com/oscnord/FramePeek/commit/7bf792fcbc3a5827f1ff5c37778121759c024dac))

## [1.4.0](https://github.com/oscnord/FramePeek/compare/v1.3.0...v1.4.0) (2026-07-29)


### Features

* **docs:** GitHub Pages landing page ([#55](https://github.com/oscnord/FramePeek/issues/55)) ([b043db6](https://github.com/oscnord/FramePeek/commit/b043db6bb4cc0e814863a8d29565fbe18551af6b))
* **icon:** new app icon, generated from a single source ([#56](https://github.com/oscnord/FramePeek/issues/56)) ([17aa3ed](https://github.com/oscnord/FramePeek/commit/17aa3edf1096e917450a486b01455bf011d25236))

## [1.3.0](https://github.com/oscnord/FramePeek/compare/v1.2.0...v1.3.0) (2026-07-24)


### Features

* EBU R128 loudness measurement (BS.1770-4) ([#47](https://github.com/oscnord/FramePeek/issues/47)) ([33a53d2](https://github.com/oscnord/FramePeek/commit/33a53d241f27e6413b3407d6feaece1f94ef7980))
* HLS ladder inspection (RFC 8216 parsing, measured vs declared bitrates, keyframe alignment) ([#48](https://github.com/oscnord/FramePeek/issues/48)) ([8e6c339](https://github.com/oscnord/FramePeek/commit/8e6c339a179351220d9abc0256c14c4afe3de55f))
* inspect_hls_ladder MCP tool and compact analyze_media default ([a85828d](https://github.com/oscnord/FramePeek/commit/a85828db43a78d3bb44c1d45879aa7ca8fa4bc13))
* MCP over HTTP - /mcp endpoint on the embedded server ([7144301](https://github.com/oscnord/FramePeek/commit/714430145c75719be5c7efd3ab6e16b0b5fdc74d))
* MCP server via framepeek-cli mcp ([#45](https://github.com/oscnord/FramePeek/issues/45)) ([7084f72](https://github.com/oscnord/FramePeek/commit/7084f7261937b55793a89d10f5f76a683eeadcb5))
* MCP server via framepeek-cli mcp (stdio, JSON-RPC 2.0) ([22997d7](https://github.com/oscnord/FramePeek/commit/22997d7de877fb987326c20c4d2672eaf601e3dc)), closes [#45](https://github.com/oscnord/FramePeek/issues/45)


### Bug Fixes

* dedupe repeated variant URIs and reject DASH manifests cleanly ([bfbc773](https://github.com/oscnord/FramePeek/commit/bfbc77344ee2d55a3599369a5d7a569918f2b95f))
* match loudness card horizontal margins to sibling cards ([e2f5503](https://github.com/oscnord/FramePeek/commit/e2f550370992ca1b28856ea403fba7675a4a265e))

## [1.2.0](https://github.com/oscnord/FramePeek/compare/v1.1.0...v1.2.0) (2026-07-24)


### Features

* two-channel updates - Sparkle for GitHub, App Store target split ([#42](https://github.com/oscnord/FramePeek/issues/42)) ([9f38101](https://github.com/oscnord/FramePeek/commit/9f381019596ecc8ecfa9ac9aa2e1dd5fa2135074))

## [1.1.0](https://github.com/oscnord/FramePeek/compare/v1.0.0...v1.1.0) (2026-07-24)


### Features

* report real per-phase job progress over the REST API ([#35](https://github.com/oscnord/FramePeek/issues/35)) ([22767fd](https://github.com/oscnord/FramePeek/commit/22767fdd2fd107a2e4b7d570ef34412c893f0892))


### Bug Fixes

* correct Planckian locus math behind CCT confidence, color analysis perf ([#24](https://github.com/oscnord/FramePeek/issues/24)) ([15fe619](https://github.com/oscnord/FramePeek/commit/15fe619e4e12561ee4b12f1feacda89478747e91))
* harden media parsers against malformed files ([#20](https://github.com/oscnord/FramePeek/issues/20)) ([a6ac94f](https://github.com/oscnord/FramePeek/commit/a6ac94f3bebecde8d9c1524aad3f44f6ce24c0fc))
* harden the embedded REST server ([#25](https://github.com/oscnord/FramePeek/issues/25)) ([d911605](https://github.com/oscnord/FramePeek/commit/d911605ccaf6140710f4a12f9476f629682ed2dc))
* player seek clamping, duplicate setup, per-tick task, timeline guards ([#38](https://github.com/oscnord/FramePeek/issues/38)) ([f7c685e](https://github.com/oscnord/FramePeek/commit/f7c685efc4e1b3b563976d4fea46172c954d55a2))
* stale-task races on file switch, reader teardown, CacheManager off main thread ([#21](https://github.com/oscnord/FramePeek/issues/21)) ([58d12c1](https://github.com/oscnord/FramePeek/commit/58d12c14b51ccfc9951579423ba81edec9ac15ee))
* waveform envelope keeps true peaks from skipped buffers ([#33](https://github.com/oscnord/FramePeek/issues/33)) ([5abdcec](https://github.com/oscnord/FramePeek/commit/5abdcecc96afc3f68688bd1c0b6039a1a010b5c1))


### Performance

* batch AVAsset property loads, stop re-fetching format descriptions ([#22](https://github.com/oscnord/FramePeek/issues/22)) ([fc542ff](https://github.com/oscnord/FramePeek/commit/fc542ff4de02b7ad88f83e504b7f9614f2ec1c9a))
* cache derived chart data instead of recomputing per render ([#23](https://github.com/oscnord/FramePeek/issues/23)) ([69e27e2](https://github.com/oscnord/FramePeek/commit/69e27e22cbaf2ed0d692e9757cb17d91930f26f3))
* isolate hover and playback state from heavy chart redraws ([#37](https://github.com/oscnord/FramePeek/issues/37)) ([be8878b](https://github.com/oscnord/FramePeek/commit/be8878b3d5edc84ace80c51fd8926f200ce7875e))
* parallelize per-frame color analysis and GOP preload ([#28](https://github.com/oscnord/FramePeek/issues/28)) ([9f911d1](https://github.com/oscnord/FramePeek/commit/9f911d1ba44a52782f7154844e8de48877bc6ed7))
* sync analysis reads the video stream once instead of twice ([#32](https://github.com/oscnord/FramePeek/issues/32)) ([762df76](https://github.com/oscnord/FramePeek/commit/762df76661224ff8c329894520e3c9e909dec3fd))
* vectorize color analysis pixel loops with Accelerate ([#30](https://github.com/oscnord/FramePeek/issues/30)) ([31da30b](https://github.com/oscnord/FramePeek/commit/31da30b6e51de64a7b088e0befaa6e5b371efe13))
* zero-copy frame type detection, one shared BitReader ([#34](https://github.com/oscnord/FramePeek/issues/34)) ([c17b51d](https://github.com/oscnord/FramePeek/commit/c17b51dbdf84aad71160ac153d53c028bcbe91f2))


### Refactoring

* Clean up logging, error handling, and AVFoundation helpers ([#11](https://github.com/oscnord/FramePeek/issues/11)) ([1066048](https://github.com/oscnord/FramePeek/commit/1066048c9827782b8e2ccfeb60f322a8aa282ca6))
* consolidate LTTB downsampling into one generic implementation ([#31](https://github.com/oscnord/FramePeek/issues/31)) ([8fe3067](https://github.com/oscnord/FramePeek/commit/8fe3067560e8cd2dc5c230e568d7668e65955735))
* drop 'professional' from color analysis naming ([#26](https://github.com/oscnord/FramePeek/issues/26)) ([0d68199](https://github.com/oscnord/FramePeek/commit/0d681991442c94cb67a7e35ad859621f6ce174fa))
* one shared collect/bucket/emit engine for bitrate extraction ([#36](https://github.com/oscnord/FramePeek/issues/36)) ([0caebd6](https://github.com/oscnord/FramePeek/commit/0caebd6530fad5d65315b1e22d990ddd6a0f0eed))
