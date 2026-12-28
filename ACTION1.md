# Deploying with Action1

`tools/action1-deploy.ps1` is an example script-library entry for [Action1](https://www.action1.com/). It downloads the official HopToDesk installer and the reviewed `tools/install-client.ps1`, checks the script against a pinned hash, writes `api.json`, then installs and enrolls the client. It has been run successfully on one Windows PC through Action1. The version in this repo has placeholders and was not run as published.

## Set up

1. In the script, set `$DashboardHost` and fill in the `api.json` placeholders (`TURN-HOST`, `TURN-USER`, `TURN-PASSWORD`, `SIGNAL-HOST`) from a working `api.json`. The script stops if `$DashboardHost` is still the example value; the placeholders are caught by `install-client.ps1`.
2. Add the script to the Action1 script library with one parameter: name `InviteCode`, type `String`, default `REPLACE-ME`. Action1 sets `$InviteCode` before the script runs.
3. Create an invite code on the New devices page that skips quarantine, with a destination group, an expiry and a device limit.
4. Run the script on one PC that does not have HopToDesk installed, giving it the invite code.

## Pinned hash

`$ExpectedBlobSha` is the git blob SHA of the reviewed `tools/install-client.ps1`. If you change that file, get the new value (for example with `git hash-object tools/install-client.ps1`) and update the script. A mismatch makes the script refuse to run.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | Enrolled, or HopToDesk was already installed |
| 2 | Installed, but enrollment was not confirmed in time |
| 1 | Failed (no code supplied, bad download, hash mismatch, installer error) |

## Notes

- The invite code is visible on the installer's command line and in Action1's run history. Use an expiry and a device limit, and revoke the code afterwards.
- The installer is downloaded from `dl.hoptodesk.com` and is not signature-checked by this script.
- A PC that already has HopToDesk exits 0 and is left alone.
