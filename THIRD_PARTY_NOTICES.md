# Third-party notices

`FinderSSH/CBcrypt` contains the Blowfish cipher and `bcrypt_pbkdf` from OpenBSD,
used to decrypt passphrase-protected OpenSSH private keys:

- `fssh_blf.c`, `fssh_blf.h` – Copyright 1997 Niels Provos (BSD license)
- `fssh_bcrypt_pbkdf.c` – Copyright 2013 Ted Unangst (ISC license)

The full license texts are reproduced at the top of each source file.

`Vendor/Citadel` contains Citadel 0.12.1 – Copyright (c) Joannis Orlandos (MIT license,
see `Vendor/Citadel/LICENSE`), with the small changes described in `Vendor/README.md`.

`Vendor/swift-nio-ssh` contains SwiftNIO SSH 0.3.8 (Wellz26 fork) – Copyright Apple Inc. and the
SwiftNIO project authors (Apache License 2.0, see `Vendor/swift-nio-ssh/LICENSE.txt`), with the changes
described in `Vendor/README.md`.

Swift Package dependencies (downloaded by Xcode, not included in this repository):
SwiftNIO, Swift Crypto, Swift Atomics (Apache 2.0), BigInt (MIT), swift-log (Apache 2.0).
