# Changelog

## Unreleased

* On Windows, start `curl.exe` by its full path, in the `System32` folder
  of the Windows folder that `SystemRoot` names. Before, Windows looked for
  `curl` in the program's own folder and the current folder first. If
  `SystemRoot` is missing or is not a local path such as `C:\Windows` (a
  drive letter, then ASCII folder names), no curl is started and the check
  is `unavailable` (`provider_unreachable`). Linux and macOS are unchanged.

## 1.0.0

* Add `--version` and `-V`. Given as the only argument, either prints the
  program's name, its version and the Lean version, and exits 0. The
  version is written in one place, `SRC/LEAN/CODE/Shell/Native.lean`.
  The help text is unchanged.
* Add downloads for macOS on Apple silicon and Windows x86-64, built by
  `SRC/packaging/macos/build.sh` and `SRC/packaging/windows/build.ps1` from
  the same staged sources and guard as the Linux download. The checker's
  code, specifications and proofs are unchanged.

## 0.1.0

Released at ed6fb4f. Changes since [1809b98](https://github.com/Beneficial-AI-Foundation/baif-verify-lean/commit/1809b98166c520f5b7122a5401d8d2cb83f144ec).

* After reading the evidence JSON, reject a selected fingerprint that
  does not decode to exactly 32 bytes. This gives exit 2 before reading
  signer history or contacting a provider. Previously malformed text
  gave exit 1, and a short or long byte string could reach the provider.
  When the checker produces a report, a valid fingerprint that differs
  from the evidence still gives a mismatch.
* Use the decoded package kind and block number consistently, including
  early evidence that mixes camelCase and snake_case field names. This
  can restore a report in place of a refusal and adds previously missing
  provisional, move or replacement messages.
* Explain invalid JSON roots, incompatible package contents and failed
  file reads. Update help and refusal messages. Clarify what a missing
  receipt means during a search and in the final check.
* Separate executable code, specifications and proofs. Add primary claims
  for planned exit codes, report delivery and fingerprint comparisons.
  Keep the eight earlier formulas and group all eleven by topic. Evidence
  no longer stores two flags for key spelling. Reports now cover mixed
  aliases and exclude wrong-length fingerprints.
* Lean users must update imports to the new module paths. The executable
  root is `CODE.Shell.Main`. The command name and report format are unchanged.
  Both transaction and chain proofs now import one shared proof of
  `Checker.Transaction.itemOfTx_depth`.
* Keep provider history in the command session and pass input and output
  operations into the driver.
* Pin Lean and Mathlib 4.36.0, check explicit overrides and unsafe
  declarations during packaging, and add local proof and CLI regression
  checks. See the [build instructions](../../README.md#review-and-build).
