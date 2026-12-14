# Finder SSH

App macOS nativa (SwiftUI) per sfogliare file system remoti via SSH/SFTP con l'aspetto del Finder.

## Avvio

1. Apri `FinderSSH.xcodeproj` con Xcode (al primo avvio scarica le dipendenze Swift Package).
2. Premi ▶︎ (Product › Run, ⌘R).

## Funzioni

- Barra laterale con server salvati, Inizio, Radice e Preferiti per ogni server.
- Vista a elenco (colonne ordinabili: nome, data, dimensione, tipo, permessi, proprietario) e a icone.
- Barra strumenti: Indietro/Avanti, vista, Azioni, Carica, Scarica, Trasferimenti, **Connessioni**, Informazioni, ricerca.
  - Clic su **Connessioni**: apre il gestore delle connessioni. Il menu a freccia elenca i server per connettersi al volo.
- Download (anche di cartelle) in ~/Download o in una cartella a scelta, upload con il trascinamento dal Finder.
- Nuova cartella, rinomina, eliminazione (anche ricorsiva), copia percorso.
- Doppio clic su un file: lo apre con l'app predefinita. Spazio: Anteprima rapida.
- Pannello Informazioni (⌘I) con permessi, proprietario e date.
- Autenticazione con password o chiave (Ed25519, ECDSA, RSA con `rsa-sha2-512`, anche protette da passphrase).
  Password e passphrase sono salvate nel Portachiavi.
- Verifica della chiave del server alla prima connessione e avviso se cambia
  (archivio in `~/Library/Application Support/FinderSSH/known_hosts.json`).
- Importazione degli host da `~/.ssh/config`.
- "Apri shell SSH nel Terminale" (menu Server).

## Scorciatoie

| Azione | Tasti |
|---|---|
| Connessioni | ⌘K |
| Nuova cartella | ⇧⌘N |
| Apri / Cartella superiore | ⌘↓ / ⌘↑ |
| Indietro / Avanti | ⌘[ / ⌘] |
| Vai alla cartella | ⇧⌘G |
| Elimina | ⌘⌫ |
| Icone / Elenco | ⌘1 / ⌘2 |
| File nascosti | ⇧⌘. |
| Aggiorna | ⌘R |

## Struttura

- `FinderSSH/App` – avvio dell'app, menu, `BrowserModel` (stato della finestra).
- `FinderSSH/Models` – connessioni salvate, Portachiavi, elementi remoti, trasferimenti.
- `FinderSSH/SSH` – sessione SFTP (Citadel), lettura chiavi OpenSSH, verifica chiave host.
- `FinderSSH/Views` – interfaccia SwiftUI.
- `FinderSSH/CBcrypt` – bcrypt_pbkdf (OpenBSD) per decifrare le chiavi protette da passphrase.

## Limiti noti

- Non legge `~/.ssh/known_hosts` né usa `ssh-agent`: le chiavi vanno indicate come file.
- L'autenticazione "keyboard-interactive" (es. OTP/2FA) non è supportata, solo password e chiavi.
- I file aperti con doppio clic sono copie temporanee: le modifiche non vengono ricaricate sul server.
