# ChangeLog

[🇬🇧 English](CHANGELOG.md) · 🇮🇹 Italiano

### 0.60.20 (29/12/2026) - Rilascio nella parte vuota dell'elenco
- Nella vista a elenco i file si possono rilasciare nella parte vuota sotto le righe e tra una riga e l'altra:
  vanno nella cartella aperta (prima il rilascio veniva accettato solo su una riga o sulla sottile cornice della finestra)

### 0.60.19 (27/12/2026) - Servizi dei server nella schermata iniziale
- Le schede dei server nella schermata iniziale mostrano nome e indirizzo, poi una riga di icone, una per servizio:
  file (SFTP), Terminale, e Condivisione schermo e SMB quando il server li offre; ognuna si apre con un clic
  e ha il suo suggerimento
- Viene riconosciuta la condivisione file SMB (porta 445): si apre nel Finder dalla scheda, dal menu contestuale e dal menu Server

### 0.51.18 (27/12/2026) - Condivisione schermo
- Quando su un server è attiva la Condivisione schermo di macOS (porta 5900), un pulsante accanto al server nella
  barra laterale (connessioni salvate e Rete), sulla sua icona nella schermata iniziale, nel menu contestuale e nel
  menu Server apre l'app Condivisione schermo collegata al server

### 0.50.17 (26/12/2026) - Mac via Thunderbolt, correzione per macOS 14 Sonoma
- Un Mac collegato con un cavo Thunderbolt (e con Login remoto attivo) compare in Rete come voce "Thunderbolt" a parte:
  collegandoti da lì i file passano sul cavo; la voce sparisce quando stacchi il cavo
- Quando il Mac perde la rete usata da una connessione (cavo staccato, Wi-Fi spento), la connessione si chiude
  entro pochi secondi con un messaggio, invece di restare aperta con un elenco di file che non risponde più
- Su macOS 14 l'app si chiudeva appena aperta la connessione, al momento di mostrare i file:
  l'apertura del canale SFTP usava una verifica dei tipi a esecuzione in corso che il runtime Swift di macOS 14 non sa fare
- Nuova voce "Offrimi un caffè" nel menu Aiuto, per sostenere lo sviluppo

### 0.47.14 (25/12/2026) - Terminale con un clic
- Un pulsante Terminale accanto a ogni server nella barra laterale e sulle icone dei server nella schermata iniziale
  apre una shell SSH con un clic, senza menu contestuale; per il server connesso si apre nella cartella che stai guardando

### 0.46.13 (20/12/2026) - Supporto per macOS 14 Sonoma
- Ora funziona su macOS 14 Sonoma o successivo (prima richiedeva macOS 15 Sequoia)
- Corretti i trasferimenti grandi che si bloccavano facendo poi fallire tutti i successivi: quando il server
  rinegoziava le chiavi di cifratura (OpenSSH lo fa dopo una certa quantità di dati o di tempo) una richiesta
  andava persa e la connessione restava appesa. L'implementazione SSH (swift-nio-ssh) è ora inclusa nel progetto
  (`Vendor/swift-nio-ssh`) con la correzione
- Trasferimenti più veloci per le cartelle con molti file (app, progetti): si copiano fino a 8 file alla volta,
  e anche l'esplorazione e l'eliminazione delle cartelle avvengono in parallelo
- Le cartelle scaricate restano sempre scrivibili da te, anche se sul server sono in sola lettura:
  altrimenti il Finder non riuscirebbe a copiarle e tu a eliminarle

### 0.45.12 (20/12/2026) - App di macOS e copie fedeli
- Le app (`.app`) e gli altri pacchetti vengono riconosciuti: tipo ("Applicazione"…) e niente freccetta
- Corretto il trascinamento verso il Finder: riceveva un file di pochi byte (il riferimento interno di Finder SSH)
  al posto dell'app, della cartella o del file. Ora il trascinamento porta solo l'elemento; gli spostamenti
  dentro Finder SSH vengono riconosciuti al rilascio sulle sue finestre e restano sul server, senza scaricare
- Download e upload copiano ora le cartelle fedelmente: i link simbolici restano link, permessi
  (es. il bit di esecuzione) e date di modifica vengono conservati; le app copiate mantengono una firma valida
- Caricare un pacchetto già presente lo sostituisce per intero invece di unirlo
- Download più sicuri: non si scrive mai attraverso un link simbolico, e i nomi non validi inviati dal server vengono ignorati
- La libreria SSH Citadel è ora inclusa nel progetto (`Vendor/Citadel`) con una piccola aggiunta per i link
  simbolici via SFTP e la correzione della loro lettura

### 0.44.11 (20/12/2026) - Niente più errori silenziosi nel salvataggio dei dati
- Se la password salvata non può essere passata al Terminale, Finder SSH ora spiega perché (avviso con
  "Mostra registro" e voce nel Registro connessioni) invece di lasciare in silenzio che `ssh` la chieda
- I problemi della cartella dei dati `~/Library/Application Support/FinderSSH` vengono spiegati con precisione,
  compreso un collegamento simbolico che punta a una cartella inesistente
- Le chiavi dei server che non possono essere salvate vengono segnalate nel Registro connessioni
- Nel Terminale, quando la password salvata non si può usare (codice già usato o scaduto, password non più
  nel Portachiavi), un messaggio spiega il motivo prima che `ssh` la chieda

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
