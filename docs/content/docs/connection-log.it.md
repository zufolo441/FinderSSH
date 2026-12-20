---
title: Registro connessioni e problemi di accesso
linkTitle: Registro connessioni
weight: 7
---

## La finestra Registro connessioni

Scegli **Server › Registro connessioni** (⌥⌘L), oppure fai clic su **Mostra registro** in un errore di connessione.
Il registro mostra, per ogni connessione:

- server, porta e utente;
- il metodo di accesso (e il file della chiave, per le chiavi);
- la chiave del server, e se era già nota, nuova o cambiata;
- l'esito dell'accesso, l'apertura del canale dei file, le disconnessioni e gli errori.

Fai clic su **Dettagli** per vedere anche i messaggi tecnici della libreria SSH. Puoi **cercare** nel registro,
**copiare** i messaggi mostrati, **salvarli** in un file di testo e **svuotare** il registro.

{{< callout type="info" >}}
Password e passphrase **non** vengono mai scritte nel registro: puoi mandarlo tranquillamente a chi ti aiuta.
{{< /callout >}}

## "Metodo di accesso non accettato dal server"

I server SSH possono accettare diversi metodi di accesso: password, chiavi e altri.
Quando un accesso viene rifiutato, Finder SSH chiede al server quali metodi accetta (senza inviare credenziali)
e ti dice qual è il problema:

- **Il server non accetta le password.** La password non è stata nemmeno verificata, quindi riscriverla non serve.
  Alcuni sistemi, come **FreeBSD**, di base non accettano il metodo `password`.
  Per abilitarlo, sul server imposta

  ```text
  PasswordAuthentication yes
  ```

  in `/etc/ssh/sshd_config` e riavvia il servizio SSH (su FreeBSD: `service sshd restart`;
  sulla maggior parte dei Linux: `sudo systemctl restart ssh` oppure `sshd`). In alternativa, usa una chiave SSH.

- **Il server non accetta le chiavi SSH.** Usa una password, oppure abilita `PubkeyAuthentication yes` sul server.

- **Il server accetta le password ma ha rifiutato la tua.** Controlla utente e password; Finder SSH te la richiede.

- **Il server ha rifiutato la chiave.** Probabilmente la chiave non è tra quelle autorizzate per quell'utente.
  Aggiungi la chiave **pubblica** (il file `.pub`) a `~/.ssh/authorized_keys` sul server, per esempio con
  `ssh-copy-id -i ~/.ssh/id_ed25519.pub utente@server` dal Terminale.

## Altri errori frequenti

| Messaggio | Cosa controllare |
|---|---|
| Tempo scaduto / server non raggiungibile | Indirizzo e porta; che il server sia acceso; firewall o VPN |
| La chiave del server è cambiata | Vedi [La chiave del server](../connections#la-chiave-del-server) |
| SFTP non disponibile | Il server deve offrire il sottosistema SFTP (`Subsystem sftp …` in `sshd_config`) |
| Passphrase errata | La passphrase del file della chiave, non la password del server |
