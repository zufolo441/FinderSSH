---
title: Condivisione schermo
weight: 7
---

Dalla versione 0.51.18, se su un server è attiva la **Condivisione schermo** di macOS (o un altro server VNC
sulla porta 5900), Finder SSH ti permette di vederne e controllarne lo schermo con un clic, con l'app
**Condivisione schermo** del Mac.

## Dove trovarla

Quando la Condivisione schermo risponde, compare il pulsante {{< icon "desktop-computer" >}}:

- accanto al server nella barra laterale, sia tra le connessioni salvate sia nella sezione **Rete**;
- sull'icona del server nella schermata iniziale, accanto al pulsante del Terminale;
- nel menu contestuale del server (clic destro): **Apri in Condivisione schermo**;
- nel menu **Server › Apri in Condivisione schermo**, per il server a cui sei connesso.

Il pulsante apre Condivisione schermo già collegata al server, con il tuo nome utente: lì inserisci la password
dell'account del Mac remoto (Condivisione schermo può ricordarla nel Portachiavi).

## Come fa Finder SSH a saperlo

Per ogni server mostrato prova a collegarsi alla porta **5900** e controlla che risponda un server di
condivisione dello schermo. Il controllo si ripete ogni due minuti al massimo. Se hai appena attivato la
Condivisione schermo sul server, il pulsante compare al controllo successivo.

Per attivarla su un Mac: Impostazioni di Sistema › Generali › Condivisione › **Condivisione schermo**.
