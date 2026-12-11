# Security Policy

## Reporting a Vulnerability

LanGuard runs un-sandboxed and toggles network interfaces, so security reports are taken
seriously. Please **do not** open a public issue for security problems.

Instead, use GitHub's private vulnerability reporting
(**Security → Report a vulnerability**) or open an issue asking for a private channel (no details).

You'll get an acknowledgement within a few days. Once a fix is available it will be released
and the report disclosed, with credit unless you prefer otherwise.

## Scope

LanGuard needs no special privileges for its core feature (the optional Connection Protection installs a root helper), runs on-device, and makes network connections only for the update feed on GitHub and, in release builds, the feedback/usage relay (see README, Privacy). Relevant areas: Wi-Fi power control (CoreWLAN), login-item
registration (SMAppService), and removal of the legacy LaunchAgent.
