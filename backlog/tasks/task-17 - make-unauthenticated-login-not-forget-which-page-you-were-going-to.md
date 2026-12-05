---
id: task-17
title: make unauthenticated login not forget which page you were going to
status: Done
assignee: []
created_date: '2025-07-08'
updated_date: '2026-12-05T12:46:30Z'
labels:
  - bug
  - auth
dependencies: []
---

## Description

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
Fixed 2026-12-05: a :store_return_to plug in the browser pipeline (lib/panic_web/router.ex) records the page a signed-out visitor asked for, and AuthController.success/4 already redirects a new sign-in to the session's :return_to. Covered by 'signing in returns a visitor to the page that sent them to sign in' in auth_controller_test.exs; full suite passes. Committed locally, not yet pushed or deployed.
<!-- SECTION:FINAL_SUMMARY:END -->
