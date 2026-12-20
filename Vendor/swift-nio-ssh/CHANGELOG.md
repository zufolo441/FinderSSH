# Changelog

This is a fork of [apple/swift-nio-ssh](https://github.com/apple/swift-nio-ssh) maintained for
[Citadel](https://github.com/orlandos-nl/Citadel), which depends on it through
`.package(url: "https://github.com/Wellz26/swift-nio-ssh.git", "0.3.4" ..< "0.4.0")`.
Version numbers are this fork's own and do not match Apple's.

## Choosing this engine

- **Fits:** any Swift SSH client or server built on Citadel 0.12.x, on Apple platforms
  (including Mac Catalyst) and Linux.
- **Does not do:** post-quantum key exchange (`mlkem768x25519-sha256`). That is proposed upstream
  in apple/swift-nio-ssh#235 and is not in this fork.
- **Needs to run:** Swift 5.10 or newer (`swift-tools-version:5.10`), swift-nio 2.81+, swift-crypto 1.x-3.x.
- **In use:** Citadel 0.12.x; NetShell (iOS) through Citadel 0.12.2, on 0.3.6 until it updates
  to 0.3.8.

## 0.3.8 (2026-12-05)

**What it is:** a security release. It backports Apple's fix for GHSA-998x-vgvp-xwpc, an
unauthenticated out-of-bounds stack write through an oversized ECDSA signature. Every user of
0.3.7 or earlier should update.

**Who it is for:** everyone on the 0.3.x line, which is every Citadel 0.12.x user.

### Fixed
- **Out-of-bounds stack write from an oversized ECDSA signature (critical).** The `r` and `s`
  integers of an ECDSA signature were copied into fixed-size stack storage without a length check.
  A value wider than the curve's point size wrote attacker-chosen bytes past the buffer. The
  signature is decoded while the message is parsed, before any key or signature is verified, so a
  client was exposed to a malicious or man-in-the-middle server (key-exchange reply, before
  host-key verification) and a server to any unauthenticated peer (publickey userauth request).
  Restricting the accepted algorithms does not help. `ECDSASignatureHelper` now throws
  `invalidSSHMessage` when either integer is wider than the point size. Backport of
  apple/swift-nio-ssh `31cdc3c` (fixed upstream in 0.14.1); author credit kept.

### Accounted for
- `Sources/NIOSSH/Keys And Signatures/NIOSSHSignature.swift`: updated (the only place that builds
  an ECDSA signature from wire `r`/`s` values; all three curves go through the same helper).
- `Tests/NIOSSHTests/NIOSSHSignatureTests.swift`: added (oversized `r`, oversized `s`).
- The 0.4.0 line (certificate authentication, a separate branch of history) carries the same
  vulnerable code and is NOT fixed by this release: not applicable to Citadel 0.12.x, which cannot
  resolve 0.4.0.
- README: not applicable, no usage or configuration change.

### Verified
- Full suite: 358 tests, 0 failures (macOS, Swift 6.4.2).
- With the new guard removed, both new tests crash with `Index out of range`, so they fail on the
  bug rather than passing either way.

### Database
None.

### Upgrading a client
`swift package update swift-nio-ssh` (or File > Packages > Update to Latest Package Versions in
Xcode), then confirm `Package.resolved` shows `0.3.8`. No code changes are needed.

### Compared with 0.3.7
New: the ECDSA length check and its tests. Nothing removed. No API change.

## Earlier versions

| Version | Date | What changed |
|---|---|---|
| 0.3.7 | 2026-09-12 | No window adjust after a locally-initiated close (fixed a fatal error when a read was satisfied after close). |
| 0.3.6 | 2026-04-02 | NIOSSH target depends on the NIO product, for Mac Catalyst. |
| 0.3.5 | 2025-09-15 | Import CDispatch where required. |
| 0.3.4 | 2025-07-14 | Citadel line base. |
| 0.4.0 | 2025-09-16 | Separate line: SSH certificate authentication method. |
