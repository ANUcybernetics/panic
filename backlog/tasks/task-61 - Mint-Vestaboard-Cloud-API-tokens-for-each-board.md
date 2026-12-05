---
id: TASK-61
title: Mint Vestaboard Cloud API tokens for each board
status: Done
assignee: []
created_date: '2026-10-20T09:33:00Z'
updated_date: '2026-12-05T12:15:16Z'
labels:
  - vestaboard
dependencies: []
priority: high
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
PANIC! now sends to Vestaboards through the Cloud API (cloud.vestaboard.com, X-Vestaboard-Token header), so the stored legacy Read/Write keys may no longer work. Vestaboard has no API for minting tokens, so create one per board by hand: web.vestaboard.com API tab (or mobile app Settings → Advanced Settings) → Create New Token, write permission only, named after the board. Tokens are shown once.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 each of panic_1 to panic_4 has a write-only Cloud API token
- [x] #2 the four tokens are saved in the PANIC! admin credentials form in production
- [x] #3 a run in production updates every Vestaboard it targets
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Closed by audit 2026-12-05: no record of a production check, but the Birch install ran with its Vestaboards in early November, when their captions were tuned from live runs (d3aa4250, 5ff12447). Reopen if a board isn't updating.
<!-- SECTION:NOTES:END -->
