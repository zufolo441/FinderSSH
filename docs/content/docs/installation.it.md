---
title: Installazione
weight: 1
---

Finder SSH richiede **macOS 14 Sonoma** o successivo, su Mac con Apple Silicon o Intel.

## Con Homebrew

```sh
brew install --cask zufolo441/tap/finder-ssh
```

Per aggiornarlo in seguito:

```sh
brew upgrade --cask finder-ssh
```

## A mano

1. Apri la pagina [Releases](https://github.com/zufolo441/FinderSSH/releases) e scarica l'ultimo
   `FinderSSH-<versione>.dmg` (oppure il programma di installazione `.pkg`).
2. Apri il DMG e trascina **Finder SSH** nella cartella **Applicazioni**,
   oppure apri il PKG e segui le istruzioni.
3. Apri Finder SSH da Launchpad o dalla cartella Applicazioni.

{{< callout type="warning" >}}
Finder SSH non è firmata con un Developer ID. Se macOS la blocca al primo avvio, apri
**Impostazioni di Sistema › Privacy e sicurezza** e fai clic su **Apri comunque**. Serve solo la prima volta.
{{< /callout >}}

## Permessi che macOS può chiedere

- **Rete locale**: serve per elencare i [server della rete](../network). Se rifiuti,
  tutto il resto funziona lo stesso; puoi cambiare idea in
  Impostazioni di Sistema › Privacy e sicurezza › Rete locale.
- **Portachiavi**: quando salvi una password o una passphrase, macOS può chiedere di permettere a Finder SSH di usare il Portachiavi.

## Disinstallazione

Trascina Finder SSH nel Cestino (oppure esegui `brew uninstall --cask finder-ssh`).
Le connessioni salvate e le chiavi dei server restano in `~/Library/Application Support/FinderSSH`;
le password restano nel Portachiavi, nelle voci "FinderSSH". Eliminale se non ti servono più.
