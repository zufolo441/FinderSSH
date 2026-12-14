# Third-party notices

`FinderSSH/CBcrypt` contains the Blowfish cipher and `bcrypt_pbkdf` from OpenBSD,
used to decrypt passphrase-protected OpenSSH private keys:

- `fssh_blf.c`, `fssh_blf.h` – Copyright 1997 Niels Provos (BSD license)
- `fssh_bcrypt_pbkdf.c` – Copyright 2013 Ted Unangst (ISC license)

The full license texts are reproduced at the top of each source file.

Swift Package dependencies (downloaded by Xcode, not included in this repository):
Citadel (MIT), SwiftNIO, SwiftNIO SSH, Swift Crypto (Apache 2.0), BigInt (MIT).
