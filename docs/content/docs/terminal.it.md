---
title: Terminale
weight: 6
---

A volte una shell è più rapida di un file manager. Finder SSH te ne apre una nell'app **Terminale**,
con l'accesso già fatto.

## Dalla cartella corrente

Mentre sei connesso, fai clic su **Terminale** nella barra strumenti, oppure scegli **Server › Apri shell SSH nel Terminale** (⌥⌘T):
la shell parte **nella cartella che stai guardando**. Fai clic destro su una cartella e scegli **Apri nel Terminale**
per partire invece da quella.

## Senza connettere il file manager

Fai clic destro su una connessione salvata — nella barra laterale o tra le icone mostrate quando non sei connesso —
e scegli **Apri nel Terminale**. La shell parte dalla cartella iniziale della connessione, oppure dalla cartella Inizio.

## Credenziali e chiave del server

- Se la password o la passphrase è **salvata nel Portachiavi**, non devi digitarla:
  Finder SSH la passa direttamente a `ssh`, tramite un codice monouso che scade dopo due minuti.
  La password non viene mai scritta su disco.
- La chiave del server già verificata da Finder SSH viene passata a `ssh`, che quindi non chiede di confermarla di nuovo.
- Per le connessioni estemporanee, o quando non c'è niente di salvato, `ssh` fa le sue domande nel Terminale come sempre.
