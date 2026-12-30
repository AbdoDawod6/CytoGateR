---
layout: default
title: Security
nav_order: 16
---

<link rel="stylesheet" href="custom.css">

# Security
{: .no_toc }

## Table of contents
{: .no_toc .text-delta }

1. TOC
{:toc}

---

## For users

- **On your own computer** your files stay there. Open the app only on `localhost`: it has no login.
- **The public web app is open to everyone and has no login. Upload public data only**, never patient,
  unpublished or other sensitive data.
- Each visitor has a separate session. Uploaded files are deleted when the session ends.
- Use the current version. The review below fixed security problems in how uploaded files were handled.

To report a security problem, contact the Helmy Lab privately. Do not open a public issue.

## Review of 2026-12-30

A review by reading the code: the app (R, JavaScript, Python runner), the Docker image, the AWS setup, the
dependencies of the demo video, and the git history for secrets. It is not a penetration test, and R and
Python packages were not checked against a vulnerability database.

### Fixed

| Severity | Area | Now |
|---|---|---|
| Critical | Batch sample configuration, file reading | A configuration only sets the groups of samples uploaded in the same session. Uploaded text never decides which file the server reads, and paths are only ever used as file names |
| Medium | Population names in the gating hierarchy and quality-control table | Shown as text, never as HTML |
| Low | Downloads and reports | Each download uses its own temporary folder and deletes it. A session's reports are deleted when it ends |

`tests/testthat/test-security.R` checks these.

### Checked, no problem found

- No passwords, keys or tokens in the files or git history
- Bonsai is started with quoted arguments; its options are numbers, and its location comes only from server settings
- No R objects (`.rds`) are loaded from uploads
- The container does not run as root and contains no lab data
- AWS: only the load balancer reaches the app, HTTPS is forced, SSH is limited to campus, the disk is encrypted
  and IMDSv2 is required

### Still open

| Risk | What would reduce it |
|---|---|
| Anyone can use the public app, and heavy jobs can slow or stop it for everyone | A login or campus-only access (`app_cidrs` in `main.tf`), or limits on Bonsai cells and events on the public server |
| No security headers (HSTS, frame protection) | Set them on the load balancer |
| Rphenograph is installed from GitHub without a fixed version | Pin a commit in `dependencies.R` |
| Error messages from R are shown to visitors | Log the detail, show a general message |
| Every session runs in the same R process | One container per user, for example with ShinyProxy |

## For whoever runs a server

- Install security updates by rebuilding the image regularly (`docker build --pull --no-cache`) and releasing it
  ([runbook](release-runbook.html)).
- Turn the machine off when nobody needs it.
- Before allowing non-public data, add a login and ask the university's ICT security team.
