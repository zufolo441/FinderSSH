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

Fai clic sul pulsante {{< icon "terminal" >}} (dalla versione 0.47.14) accanto a una connessione salvata, nella barra laterale
o sulla sua scheda nella schermata iniziale quando non sei connesso (oppure fai clic destro e scegli **Apri nel Terminale**).
La shell parte dalla cartella iniziale della connessione, oppure dalla cartella Inizio.
Sul server a cui sei connesso, il pulsante nella barra laterale apre la shell nella cartella che stai guardando.

## Credenziali e chiave del server

- Se la password o la passphrase è **salvata nel Portachiavi**, non devi digitarla:
  Finder SSH la passa direttamente a `ssh`, tramite un codice monouso che scade dopo due minuti.
  La password non viene mai scritta su disco.
- La chiave del server già verificata da Finder SSH viene passata a `ssh`, che quindi non chiede di confermarla di nuovo.
- Per le connessioni estemporanee, o quando non c'è niente di salvato, `ssh` fa le sue domande nel Terminale come sempre.

## Se il Terminale chiede comunque la password

Se Finder SSH non riesce a passare la password salvata, te ne spiega il motivo in un avviso e nel
[Registro connessioni](../connection-log). La causa più comune è che la sua cartella dei dati,
`~/Library/Application Support/FinderSSH`, non è scrivibile (per esempio un collegamento simbolico a una cartella
che non esiste): sistema la cartella e riapri il Terminale.

Nel Terminale, una riga che inizia con "Finder SSH:" spiega perché la password va scritta a mano
(per esempio dopo una password sbagliata, perché il codice monouso è già stato usato).
