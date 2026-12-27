---
title: Domande e risposte
linkTitle: Domande frequenti
weight: 10
---

{{% details title="Devo installare qualcosa sul server?" closed="true" %}}
No. Finder SSH usa SFTP, che è incluso nel server SSH di Linux, macOS, FreeBSD e quasi tutti gli altri sistemi.
{{% /details %}}

{{% details title="Dove vengono salvate le password?" closed="true" %}}
Nel Portachiavi di macOS, mai in file in chiaro. Le connessioni salvate (senza password) sono in
`~/Library/Application Support/FinderSSH`.
{{% /details %}}

{{% details title="Finder SSH usa ~/.ssh/known_hosts o ssh-agent?" closed="true" %}}
No. Le chiavi dei server sono in un elenco di Finder SSH (`known_hosts.json` in `~/Library/Application Support/FinderSSH`),
e le chiavi private si scelgono come file. Puoi importare i tuoi host da `~/.ssh/config`.
{{% /details %}}

{{% details title="Ho modificato un file aperto con un doppio clic, ma sul server c'è ancora la versione vecchia." closed="true" %}}
I file aperti con un doppio clic sono copie temporanee sul Mac: le modifiche non vengono caricate da sole.
Salva il file da qualche parte e trascinalo di nuovo nella finestra per caricarlo.
{{% /details %}}

{{% details title="La password è giusta ma Finder SSH dice che il server non la accetta." closed="true" %}}
Il server non accetta il metodo di accesso `password`: vedi
[Metodo di accesso non accettato dal server](../connection-log#metodo-di-accesso-non-accettato-dal-server).
{{% /details %}}

{{% details title="È supportata l'autenticazione a due fattori (codici monouso)?" closed="true" %}}
Per ora no: solo password e chiavi SSH.
{{% /details %}}

{{% details title="Posso eliminare i file nel Cestino?" closed="true" %}}
No: sui server non c'è il Cestino, quindi l'eliminazione è definitiva. Finder SSH chiede prima conferma.
{{% /details %}}

## Hai trovato un errore o hai un'idea?

Apri una segnalazione su [GitHub](https://github.com/zufolo441/FinderSSH/issues). Se riguarda la connessione,
allega il [registro connessioni](../connection-log): non contiene mai password.
