# DEVICE_ACCEPTANCE_SD2A — physical device V2058

**Status: NOT RUN — device not connected. SD2A therefore cannot claim the
device-acceptance point.** `adb devices` returned an empty list on both
2026-07-18 and 2026-07-19 sessions; no emulator substitution was attempted
(the checkpoint requires the physical device).

## What stands ready for the run
- Backend: Docker stack healthy; all SD2A behavior verified over HTTP
  (26/26 SD1 smoke + 13/13 SD2A functional checks — surfaces, signed cursors,
  isolation, events, trending, redis fallback).
- Build command (verify the laptop's current Wi-Fi IPv4 first — it was
  `192.168.1.137` at AG4):
  `flutter run -d V2058 --dart-define=API_BASE=http://<CURRENT_IP>:8080/api/v1`

## The 28-step scenario to execute (record each result here)
| # | Step | Result |
|---|---|---|
| 1 | P1 opens For You feed | ⬜ |
| 2 | First meaningful card loads | ⬜ |
| 3 | No image layout shifts | ⬜ |
| 4 | Visible video plays | ⬜ |
| 5 | Off-screen video pauses | ⬜ |
| 6 | Pagination loads multiple pages | ⬜ |
| 7 | No duplicate items | ⬜ |
| 8 | Diversity visually observable | ⬜ |
| 9 | Following surface works | ⬜ |
| 10 | Explore surface works | ⬜ |
| 11 | Events reach backend (`FeedInteractionEvents` grows) | ⬜ |
| 12 | Hide/not-interested removes content | ⬜ |
| 13 | Switch P1 → P2 | ⬜ |
| 14 | No P1 feed flash | ⬜ |
| 15 | P2 independent personalization | ⬜ |
| 16 | Pending P1 events not attributed to P2 | ⬜ |
| 17 | Switch P2 → Business B | ⬜ |
| 18 | Business feed per documented policy | ⬜ |
| 19 | Switch back to P1 | ⬜ |
| 20 | P1 reload/restore per docs | ⬜ |
| 21 | Force-close and reopen | ⬜ |
| 22 | Correct account feed loads | ⬜ |
| 23 | Simulate expired cursor (set `Feed:CursorTtlSeconds=30`, wait, page) | ⬜ |
| 24 | Flutter refreshes safely (single refresh, no mix) | ⬜ |
| 25 | Network loss + retry | ⬜ |
| 26 | No crash / infinite loader | ⬜ |
| 27 | Cart/messages/notifications isolated | ⬜ |
| 28 | RTL + accessibility intact | ⬜ |

## Device-measurable instrumentation (report values when run)
`app_launch_to_feed_request`, `feed_request_latency` (client-side — server side
already measured), `feed_response_to_first_card`, `time_to_first_meaningful_card`,
`image_first_thumbnail`, `image_full_render`, `video_first_frame` (wired —
perf_metric), `navigation_to_product`, `navigation_to_comments` (no comments UI
yet), `scroll_frame_drops`, `feed_load_failure`, `interaction_logging_failure`.
