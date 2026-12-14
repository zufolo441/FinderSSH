// bcrypt_pbkdf (OpenBSD), usato per decifrare le chiavi private OpenSSH protette da passphrase.
#ifndef FSSH_BCRYPT_PBKDF_H
#define FSSH_BCRYPT_PBKDF_H

#include <stddef.h>
#include <stdint.h>

int fssh_bcrypt_pbkdf(const unsigned char *pass, size_t passlen,
                      const uint8_t *salt, size_t saltlen,
                      uint8_t *key, size_t keylen, unsigned int rounds);

#endif
