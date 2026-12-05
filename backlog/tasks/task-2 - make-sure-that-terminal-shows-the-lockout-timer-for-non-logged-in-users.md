---
id: task-2
title: make sure that terminal shows the lockout timer for non-logged-in users
status: Done
assignee: []
created_date: '2025-07-08'
updated_date: '2026-12-05T12:15:15Z'
labels:
  - ui
  - auth
dependencies: []
---

## Description

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Closed by audit 2026-12-05: the terminal's .TerminalLockoutTimer hook counts down the lockout for every visitor, signed in or not (lib/panic_web/live/network_live/terminal_component.ex), and anonymous visitors reach it through the QR code terminal (8c57d222, 88b774bc).
<!-- SECTION:NOTES:END -->
