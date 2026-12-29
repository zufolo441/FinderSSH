---
title: Download, upload e trascinamento
linkTitle: Trasferimenti
weight: 4
---

## Scaricare

- **Trascina** file o cartelle dalla finestra al Finder o alla Scrivania.
- Oppure selezionali e scegli **Scarica** (⌥⌘S): finiscono nella cartella **Download**.
- **Scarica in…** ti fa scegliere la cartella di destinazione.

Le cartelle vengono scaricate con tutto il contenuto.

## Caricare

- **Trascina** file o cartelle dal Finder nella finestra: rilasciali su una cartella per caricarli lì,
  oppure su uno spazio vuoto per caricarli nella cartella corrente (nella vista a elenco, dalla versione 0.60.20,
  anche sotto l'ultima riga e tra una riga e l'altra).
- Oppure scegli **Carica file…** (⌘U).

Se esistono già elementi con lo stesso nome, Finder SSH chiede se **Sostituirli**,
**Saltare quelli esistenti** o annullare.

## Spostare sul server

Trascinare elementi su un'altra cartella **nella stessa finestra** li sposta sul server, come nel Finder.
Non viene scaricato niente: lo spostamento avviene sul server ed è immediato.

## App e altri pacchetti

Finder SSH riconosce le app di macOS (`.app`) e gli altri pacchetti (bundle, documenti Pages o Keynote…):
mostrano il tipo, non hanno la freccetta e si possono trascinare nel Finder come un file.
Il doppio clic ne mostra il contenuto, come **Mostra contenuto pacchetto** nel Finder.

## Cosa viene conservato

Download e upload copiano le cartelle come farebbe il Finder: i link simbolici restano link, e permessi
(per esempio il bit di esecuzione di script e programmi) e date di modifica vengono conservati.
Per questo un'app copiata mantiene una firma valida e si apre.
Le cartelle scaricate restano sempre scrivibili da te, anche se sul server sono in sola lettura.

Le cartelle con molti file vengono trasferite più file alla volta, così anche le app grandi si copiano in fretta.

Gli attributi estesi di macOS (etichette, commenti del Finder, resource fork) non sono trasportati da SFTP e non vengono copiati.
Caricare un'app o un pacchetto già presente lo sostituisce per intero.

## Pannello Trasferimenti

Fai clic su **Trasferimenti** nella barra strumenti per vedere l'avanzamento di download e upload.
Ogni trasferimento ha i pulsanti per **annullarlo** e **mostrarlo nel Finder**; **Rimuovi completati** fa pulizia nell'elenco.
