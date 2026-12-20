# Finder SSH

[🇬🇧 English](README.md) · 🇮🇹 Italiano

App macOS nativa (SwiftUI) per sfogliare file system remoti via SSH/SFTP con l'aspetto del Finder.

**📖 Guida utente: <https://zufolo441.github.io/FinderSSH/it/>** (anche nell'app: Aiuto › Guida di Finder SSH, ⌘?)

## In evidenza

- Finestra come quella del Finder: barra laterale, elenco con freccette e vista a icone, Anteprima rapida, Informazioni.
- Trascinamento da e verso il Finder; spostamenti sul server trascinando dentro la finestra.
- Server SSH della rete locale elencati da soli (Bonjour e scansione della porta 22), altre subnet a richiesta.
- Shell SSH nel Terminale con un clic, nella cartella corrente, con le credenziali salvate.
- Autenticazione con password o chiave (Ed25519, ECDSA, RSA, anche protette da passphrase); segreti nel Portachiavi.
- Verifica della chiave del server, registro connessioni, importazione da `~/.ssh/config`.
- Interfaccia in italiano e inglese.

## Installazione

Richiede macOS 14 Sonoma o successivo.

```sh
brew install --cask zufolo441/tap/finder-ssh
```

oppure scarica il DMG/PKG dalla pagina [Releases](https://github.com/zufolo441/FinderSSH/releases).

## Compilare dai sorgenti

1. Apri `FinderSSH.xcodeproj` con Xcode (al primo avvio scarica le dipendenze Swift Package).
2. Premi ▶︎ (Product › Run, ⌘R).

## Distribuzione

```
./scripts/crea-distribuzione.sh
```

Crea `dist/FinderSSH-<versione>.dmg` e `dist/FinderSSH-<versione>.pkg` (app Universal, Apple Silicon e Intel).
Per la firma Developer ID e la notarizzazione vedi le istruzioni in cima allo script.

## Guida utente

La guida è in `docs/` (un sito [Hugo](https://gohugo.io) con il tema [Hextra](https://imfing.github.io/hextra/),
in inglese e italiano) e viene pubblicata su GitHub Pages da `.github/workflows/docs.yaml` a ogni modifica di `docs/`.

- Anteprima: `cd docs && hugo server`, poi apri <http://localhost:1313/FinderSSH/> (servono Hugo e Go).
- Pagine: `docs/content/docs/<pagina>.md` (inglese) e `<pagina>.it.md` (italiano).
- Per attivare la pubblicazione su un fork: Settings › Pages › Source: **GitHub Actions**.

## Traduzioni

I testi sono nel String Catalog `FinderSSH/Localizable.xcstrings` (lingua di partenza: italiano).
Le nuove stringhe compaiono nel catalogo dopo una compilazione in Xcode, dove si possono tradurre.
Per aggiungere una lingua: in Xcode, progetto › Info › Localizations › **+**.

## Struttura

- `FinderSSH/App` – avvio dell'app, menu, `BrowserModel` (stato della finestra).
- `FinderSSH/Models` – connessioni salvate, Portachiavi, elementi remoti, trasferimenti, registro connessioni.
- `FinderSSH/Network` – ricerca dei server SSH nella rete locale.
- `FinderSSH/SSH` – sessione SFTP (Citadel), lettura chiavi OpenSSH, verifica chiave host, helper askpass per il Terminale.
- `FinderSSH/Views` – interfaccia SwiftUI.
- `FinderSSH/CBcrypt` – bcrypt_pbkdf (OpenBSD) per decifrare le chiavi protette da passphrase.
- `docs` – guida utente (Hugo + Hextra).
- `Vendor/Citadel` – la libreria SSH Citadel con una piccola aggiunta per i link simbolici (vedi `Vendor/README.md`).
- `Vendor/swift-nio-ssh` – l'implementazione SSH usata da Citadel, con la correzione della rinegoziazione delle chiavi.

## Limiti noti

- Non legge `~/.ssh/known_hosts` né usa `ssh-agent`: le chiavi vanno indicate come file.
- Solo autenticazione con password o chiave: i codici monouso (OTP/2FA) non sono supportati.
- I file aperti con doppio clic sono copie temporanee: le modifiche non vengono ricaricate sul server.
- SFTP non trasporta gli attributi estesi di macOS (etichette, commenti del Finder, resource fork): non vengono copiati.

## Licenza

MIT – vedi [LICENSE](LICENSE).
