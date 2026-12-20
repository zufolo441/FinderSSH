# ChangeLog

[🇬🇧 English](CHANGELOG.md) · 🇮🇹 Italiano

### 0.44.10 (20/12/2026) - Guida utente
- Nuova guida utente, in italiano e inglese, pubblicata su <https://zufolo441.github.io/FinderSSH/it/>
  (sito Hugo + Hextra in `docs/`, pubblicato su GitHub Pages da una GitHub Action)
- Aiuto › Guida di Finder SSH (⌘?) e un link nella finestra Informazioni aprono la guida nella lingua dell'interfaccia
- Il README ora descrive il progetto; le istruzioni d'uso sono passate nella guida

### 0.43.9 (20/12/2026) - Registro connessioni e errori di accesso più chiari
- Nuova finestra "Registro connessioni" (menu Server, ⌥⌘L, e pulsante "Mostra registro" negli errori di connessione):
  fasi della connessione, chiave del server, metodo di autenticazione, errori e messaggi della libreria SSH,
  con ricerca, copia, salvataggio e svuotamento; password e passphrase non vengono mai registrate
- Quando l'accesso viene rifiutato, Finder SSH chiede al server (con `ssh` di sistema, senza inviare credenziali)
  quali metodi accetta: se non accetta le password (come FreeBSD di default) il messaggio lo dice e spiega come
  abilitarle sul server, invece di segnalare una password errata e richiederla
- Messaggi più chiari per le chiavi SSH rifiutate o non accettate dal server

### 0.42.8 (19/12/2026) - Terminale senza aprire il file manager
- "Apri nel Terminale" nel menu contestuale delle connessioni salvate, nella barra laterale e nelle icone delle
  connessioni mostrate quando non si è connessi: apre direttamente una shell SSH con le credenziali salvate,
  senza connettere il file manager; la shell parte dalla cartella iniziale della connessione, se indicata,
  altrimenti dalla cartella Inizio
- "Modifica…" in questi menu apre il gestore connessioni su quella connessione

### 0.41.7 (19/12/2026) - Terminale con le credenziali salvate
- Il Terminale si apre senza chiedere la password: password o passphrase salvate nel Portachiavi
  vengono fornite a `ssh` da Finder SSH stessa (SSH_ASKPASS), con un codice monouso che scade dopo due minuti;
  la password non viene mai scritta su disco
- La chiave del server già verificata da Finder SSH viene passata a `ssh`, che non chiede più di confermarla
- Se il segreto non è salvato (o la connessione è estemporanea) le domande di `ssh` compaiono nel Terminale come prima

### 0.40.6 (19/12/2026) - Server in rete e Terminale
- Nuova sezione "Rete" nella barra laterale con i server SSH trovati nella rete locale: Bonjour (`_ssh._tcp`,
  `_sftp-ssh._tcp`) e ricerca sulla porta 22 nelle subnet del Mac, con nome DNS e software del server
- Ricerca anche in altre subnet (indirizzo/maschera o intervallo, al massimo 4096 indirizzi), ricordate tra un avvio e l'altro
- Clic su un server trovato: connessione estemporanea (non salvata, password non memorizzata) oppure creazione
  di una connessione stabile; "Salva come connessione…" rende stabile quella in corso
- Pulsante "Terminale" nella barra strumenti: apre una shell SSH nel Terminale già nella cartella aperta;
  "Apri nel Terminale" anche nei menu contestuali
- Richiesta del permesso "Rete locale" di macOS alla prima ricerca

### 0.30.5 (18/12/2026) - Trascinamento da e verso il Finder
- Anche le cartelle (non solo i file) si possono trascinare sul Finder: vengono scaricate complete al rilascio,
  con avanzamento e annullamento nei trasferimenti
- Dal Finder si possono rilasciare file e cartelle su una cartella della finestra (anche aperta con la freccetta,
  o su un'icona di cartella) per caricarli direttamente lì, con l'avviso se qualcosa verrebbe sostituito
- Trascinare elementi da una cartella a un'altra nella finestra li sposta sul server, senza scaricarli
- I file temporanei dei trascinamenti vengono eliminati dopo un giorno

### 0.20.4 (18/12/2026) - Vista ramificata
- Nella vista a elenco le cartelle hanno la freccetta, come nel Finder: il contenuto si apre sotto la cartella
  senza entrarci, anche su più livelli; il contenuto viene letto dal server solo quando si apre la cartella
- ⌥-clic sulla freccetta apre anche le sottocartelle (fino a tre livelli); → e ← aprono e chiudono la cartella selezionata
- Ordinamento, file nascosti, apertura, download, rinomina, eliminazione e Anteprima rapida funzionano anche
  sugli elementi delle cartelle aperte; Aggiorna e le modifiche mantengono aperte le cartelle
- Durante la ricerca e nella vista a icone l'elenco resta piatto

### 0.10.3 (14/12/2026)
- Finestra informazioni

### 0.10.2 (14/12/2026)
- Nuova icona dell'app (stile Finder con prompt SSH)
- Cask Homebrew: sintassi aggiornata di depends_on

### 0.10.1 (14/12/2026)
- Interfaccia in inglese oltre che in italiano (String Catalog), README in inglese
- Identificativo dell'app: eu.zacware.FinderSSH
- Script di pubblicazione su GitHub e Homebrew (scripts/pubblica.sh)
- Lo script di distribuzione trova Xcode anche se xcode-select punta ai Command Line Tools
- Licenza MIT

### 0.10.0 (14/12/2026) - Versione iniziale
