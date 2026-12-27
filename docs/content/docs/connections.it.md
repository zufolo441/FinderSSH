---
title: Connessioni
weight: 2
---

Una **connessione** ricorda come raggiungere un server: indirizzo, porta, utente, metodo di accesso e cartella iniziale.
Le connessioni salvate compaiono sotto **Server** nella barra laterale e, quando non sei connesso,
come icone al centro della finestra.

## Creare una connessione

{{% steps %}}

### Apri il gestore delle connessioni

Fai clic su **Connessioni** nella barra strumenti, oppure scegli **Server › Connessioni…** (⌘K)
o **Server › Nuova connessione…** (⇧⌘K).

### Inserisci i dati del server

- **Nome**: come la connessione appare nella barra laterale (facoltativo: altrimenti si usa l'indirizzo).
- **Indirizzo**: nome o indirizzo IP, es. `esempio.it` o `192.168.1.10`.
- **Porta**: di solito `22`.
- **Utente**: il nome dell'account sul server.

### Scegli come accedere

- **Password**: scrivila per salvarla nel Portachiavi di macOS, oppure lasciala vuota per inserirla a ogni connessione.
- **Chiave privata**: fai clic su **Scegli…** e seleziona il file della chiave (di solito in `~/.ssh`, es. `id_ed25519`).
  Se la chiave è protetta da passphrase, scrivila per salvarla nel Portachiavi, oppure lasciala vuota per inserirla ogni volta.

Sono supportate chiavi Ed25519, ECDSA e RSA in formato OpenSSH.

### Connettiti

Se vuoi, imposta una **Cartella iniziale** (altrimenti parti dalla cartella Inizio dell'utente), poi fai clic su **Connetti**.

{{% /steps %}}

## Importare da `~/.ssh/config`

Se usi già `ssh` nel Terminale, fai clic su **Importa da ~/.ssh/config** nel gestore delle connessioni:
ogni `Host` della configurazione SSH diventa una connessione, con indirizzo, porta, utente e chiave.

## La chiave del server

Ogni server SSH ha una sua chiave, che dimostra che stai parlando col computer giusto.

- **Prima connessione**: Finder SSH mostra l'impronta della chiave e ti chiede di confermarla.
  Se vuoi esserne certo, confrontala con quella fornita dall'amministratore del server
  (sul server: `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`).
- **Connessioni successive**: la chiave viene controllata senza chiederti nulla.
- **Se la chiave cambia**, Finder SSH ti avvisa prima di connettersi. Succede quando il server è stato
  reinstallato o le sue chiavi rigenerate, ma può anche voler dire che qualcuno sta intercettando la connessione:
  accetta la nuova chiave solo se sai perché è cambiata.

Per dimenticare una chiave (per esempio dopo aver reinstallato un server di proposito), seleziona la connessione
nel gestore e fai clic su **Dimentica la chiave del server** nella sezione **Sicurezza**.

## Modificare, connettersi, disconnettersi

- **Connettersi**: fai clic su una connessione nella barra laterale; oppure, nella schermata iniziale, sull'icona
  {{< icon "server" >}} della sua scheda (dalla versione 0.60.19 ogni scheda mostra un'icona per ciascun servizio
  del server, vedi [Condivisione schermo e SMB](../screen-sharing)); oppure usa il menu a freccia accanto a
  **Connessioni** nella barra strumenti per un elenco veloce.
- **Modificare**: clic destro su una connessione e scegli **Modifica…**.
- **Disconnettersi**: **Server › Disconnetti** (⌘E).

Se la password è sbagliata, Finder SSH te la richiede. Se il server non accetta proprio il metodo di accesso,
vedi [Registro connessioni e problemi di accesso](../connection-log).
