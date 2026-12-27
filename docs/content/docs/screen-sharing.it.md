---
title: Condivisione schermo e SMB
weight: 7
---

Oltre a SSH, un server può offrire altri servizi. Finder SSH riconosce:

- la **Condivisione schermo** di macOS, o un altro server VNC sulla porta 5900 (dalla versione 0.51.18):
  si apre con l'app **Condivisione schermo** del Mac, per vedere e controllare lo schermo del server;
- la **condivisione file SMB** sulla porta 445 (dalla versione 0.60.19), quella dei Mac con Condivisione
  file attiva, di Windows e di molti NAS: si apre nel **Finder**.

## Le schede della schermata iniziale

Dalla versione 0.60.19, quando non sei connesso, ogni connessione salvata è una scheda con il nome, l'indirizzo
e una riga di icone, una per ogni servizio del server:

| Icona | Servizio | Cosa fa |
|---|---|---|
| {{< icon "server" >}} | File (SFTP) | apre il server in Finder SSH |
| {{< icon "terminal" >}} | Terminale | apre una shell SSH ([Terminale](../terminal)) |
| {{< icon "desktop-computer" >}} | Condivisione schermo | apre Condivisione schermo collegata al server |
| {{< icon "folder" >}} | SMB | apre la condivisione file nel Finder |

File e Terminale ci sono sempre; Condivisione schermo e SMB compaiono solo se il server risponde.
Passando il mouse su un'icona compare cosa fa.

## Altri punti da cui aprirli

- **Barra laterale**: accanto al server compare il pulsante {{< icon "desktop-computer" >}} della Condivisione schermo,
  sia tra le connessioni salvate sia nella sezione **Rete**.
- **Menu contestuale** del server (clic destro): **Apri in Condivisione schermo** e **Apri condivisione SMB nel Finder**.
- **Menu Server**, per il server a cui sei connesso: le stesse due voci.

Condivisione schermo e Finder si aprono con il tuo nome utente già inserito: lì inserisci la password
dell'account sul server (entrambi possono ricordarla nel Portachiavi).

## Come fa Finder SSH a saperlo

Per ogni server mostrato prova a collegarsi alla porta **5900**, controllando che risponda un server di
condivisione dello schermo, e alla porta **445**. Il controllo si ripete ogni due minuti al massimo: se hai appena
attivato un servizio sul server, l'icona compare al controllo successivo.

Per attivarli su un Mac: Impostazioni di Sistema › Generali › Condivisione › **Condivisione schermo** e
**Condivisione file**.
