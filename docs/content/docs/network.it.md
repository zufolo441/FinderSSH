---
title: Server della rete
linkTitle: Rete
weight: 5
---

La sezione **Rete** della barra laterale elenca i server SSH della rete locale, così non devi
ricordarne l'indirizzo. Finder SSH li trova in due modi:

- i server che si annunciano con **Bonjour** (per esempio i Mac con Login remoto attivo);
- un rapido controllo della **porta 22** sugli indirizzi delle reti a cui è collegato il Mac.

Per ogni server vedi il nome (quando disponibile) e il software SSH che usa.

{{< callout type="warning" >}}
Nelle reti aziendali o universitarie, la scansione degli indirizzi può essere notata dai sistemi di sicurezza.
Nel dubbio, chiedi all'amministratore di rete prima di cercare in altre subnet.
{{< /callout >}}

## Connettersi a un server trovato

Fai clic su un server: Finder SSH chiede l'utente e la password o la chiave.

- **Connetti** apre una **connessione estemporanea**, che non viene salvata. Mentre sei connesso puoi comunque
  salvarla: clic destro sulla sua riga nella barra laterale e scegli **Salva come connessione…**.
- **Crea connessione…** la aggiunge alle connessioni salvate, con nome e opzioni.

## Cercare in altre subnet

Per trovare server su reti a cui il Mac non è collegato direttamente (per esempio una sala server raggiunta via VPN),
fai clic sul pulsante **⋯** accanto a **Rete**, scegli **Cerca in un'altra subnet…** e inserisci:

- un indirizzo con maschera, es. `10.0.5.0/24`;
- oppure un intervallo, es. `10.0.5.10-50`.

Al massimo 4096 indirizzi per subnet. Le subnet aggiunte vengono ricordate e cercate ogni volta.

## Se non compare nessun server

- macOS deve permettere a Finder SSH di usare la **rete locale**: Impostazioni di Sistema › Privacy e sicurezza › Rete locale.
- Il server deve accettare connessioni sulla porta 22. I server su altre porte non vengono trovati dalla ricerca:
  aggiungili come [connessione](../connections).
- Fai clic su **⋯ › Cerca di nuovo** per ripetere la ricerca.
