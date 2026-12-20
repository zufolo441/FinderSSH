---
title: Sfogliare i file
weight: 3
---

Una volta connesso, la finestra funziona come una finestra del Finder.

## Barra laterale

- **Inizio** e **Radice** (`/`) del server a cui sei connesso.
- **Preferiti**: le cartelle che hai segnato su questo server. Per aggiungere la cartella corrente scegli
  **Aggiungi ai preferiti** dal menu **Azioni** (⋯) nella barra strumenti; per toglierne una, clic destro nella barra laterale.
- **Server**: le connessioni salvate.
- **Rete**: i [server SSH trovati nella rete locale](../network).

## Viste

- **Come elenco** (⌘2): colonne ordinabili per nome, data, dimensione, tipo, permessi e proprietario.
  Fai clic sull'intestazione di una colonna per ordinare.
- **Come icone** (⌘1).

Nell'elenco, la **freccetta** accanto a una cartella ne mostra il contenuto senza aprirla,
come nel Finder. Da tastiera: → apre, ← chiude. ⌥-clic sulla freccetta apre anche le sottocartelle
(fino a tre livelli).

## Spostarsi

| Per | Fai |
|---|---|
| Aprire una cartella | Doppio clic, oppure ⌘↓ |
| Andare alla cartella superiore | ⌘↑ |
| Indietro / avanti | ⌘[ / ⌘] |
| Andare alla cartella Inizio | ⇧⌘H |
| Andare a un percorso | **Vai › Vai alla cartella…** (⇧⌘G), es. `/var/log` o `~/progetti` |
| Mostrare i file nascosti | ⇧⌘. |
| Ricaricare la cartella | ⌘R |

Il campo di ricerca nella barra strumenti filtra per nome gli elementi della cartella corrente.

## Guardare i file

- **Doppio clic su un file**: lo apre con l'app predefinita del Mac.
  Il file viene scaricato in una copia temporanea: le modifiche che fai **non** vengono rimandate al server.
- **Spazio** (o ⌘Y) apre l'**Anteprima rapida**.
- **Ottieni informazioni** (⌘I) mostra il pannello con dimensione, permessi, proprietario e date.

## Organizzare

- **Nuova cartella**: ⇧⌘N.
- **Rinomina**: seleziona un elemento e scegli **Rinomina…** dal menu Archivio o dal menu contestuale.
- **Elimina**: ⌘⌫. L'eliminazione è definitiva: sul server non c'è il Cestino. Le cartelle vengono eliminate con tutto il contenuto.
- **Copia percorso**: ⌥⌘C copia il percorso completo degli elementi selezionati (o della cartella corrente).
- **Spostare**: trascina gli elementi su una cartella nella stessa finestra (vedi [Trasferimenti](../transfers)).
