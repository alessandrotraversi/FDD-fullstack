# Post LinkedIn — serie "tmux vs herdr"

Tre post pubblicabili separatamente (consigliato: a 2–3 giorni di distanza) o singolarmente. Ognuno rimanda all'articolo Medium: sostituire `[link Medium]` con l'URL dopo la pubblicazione.

---

## Post 1 — Il metodo (lancio dell'articolo)

Faccio girare 3 agenti di coding in parallelo, ognuno nel suo git worktree, ognuno nella sua finestra tmux.

Il problema? Non so mai cosa stanno facendo.

Lavorano? Sono fermi su una domanda? Hanno finito 10 minuti fa e stanno occupando uno slot per niente?

Così ho messo a confronto tmux con herdr, un runtime nato apposta per gli agenti di coding.

Ma invece di confrontare feature list, ho usato un metodo che vale per qualsiasi scelta di tool:

1️⃣ Elenca le responsabilità che lo strumento ha nel tuo flusso reale
2️⃣ Fissa dimensioni e pesi PRIMA di guardare i candidati
3️⃣ Ogni voto ha un'evidenza: niente evidenza, niente voto
4️⃣ Separa capacità (cosa dice la documentazione) e risultato (cosa succede su un caso reale)
5️⃣ Aggiungi una metrica di controllo che non dovrebbe cambiare, così ti accorgi quando misuri il rumore

Risultato qualitativo: herdr 4,35/5, tmux 2,60/5.
Ma la decisione non è "sostituisci tmux". È più interessante di così.

Metodo completo, tabelle e limiti dell'analisi nell'articolo 👇
[link Medium]

#AIAgents #ClaudeCode #DeveloperTools #SoftwareEngineering

---

## Post 2 — I bug trovati nel proprio codice

Il risultato più utile del mio benchmark tmux vs herdr non riguardava herdr.

Riguardava il mio codice.

Per dare un voto a tmux ho dovuto rileggere la mia skill di orchestrazione come se fossi un valutatore esterno. Ho trovato due bug che erano lì da mesi:

🐛 Le istruzioni dicono di non passare l'output dell'agente in `| tee`, perché rompe il terminale. Il passaggio che fa ripartire i team dalla coda usa proprio `| tee`.

🐛 Il calcolo del tempo usa la sintassi di `date` di macOS. Su Linux fallisce in silenzio, il tempo trascorso vale sempre zero e il timeout per team non scatta mai.

Nessuno dei due è colpa di tmux. Sono il prezzo del glue code: 986 righe tra istruzioni e bash per ricostruire un'informazione, lo stato dell'agente, che il terminale non conosce.

Lezione: quando fai un benchmark, valuta anche quello che usi già. Spesso i problemi più costosi sono lì.

Articolo completo 👇
[link Medium]

#SoftwareEngineering #AIAgents #DevTools #LessonsLearned

---

## Post 3 — La decisione: astrarre, non sostituire

tmux o herdr per orchestrare agenti di coding in parallelo?

Dopo il benchmark, la mia risposta è: entrambi, dietro un'interfaccia.

✅ herdr vince dove la mia pipeline era più debole: sa se un agente è working, blocked o idle, e offre comandi di attesa e notifiche. Niente più polling ogni 5 minuti, niente più agenti bloccati che risultano "running" per 90 minuti.

✅ tmux vince su portabilità e rischio: è ovunque, è stabile da 15 anni, non aggiunge dipendenze. herdr è ancora alla 0.x.

La scelta:
→ un'interfaccia di runtime: spawn, wait, status, attach
→ backend tmux come default, anche in CI
→ backend herdr per lo sviluppo locale, con un umano presente

E un verdetto dichiaratamente provvisorio, con un'ipotesi che si può smentire: con herdr la latenza di rilevazione e il tempo "bloccato non visto" calano di oltre 10 volte, mentre la qualità delle feature resta invariata.

Prossimo passo: misurarlo su una wave reale. Vi aggiorno.

[link Medium]

#AIAgents #ClaudeCode #Architecture #DeveloperProductivity

---

## Note per la pubblicazione

- I numeri (2,60 / 4,35; 986 righe; 5 e 90 minuti) vengono da `docs/benchmark/tmux-vs-herdr/README.md`. Se il protocollo quantitativo cambia il verdetto, aggiornare post 1 e 3 prima di pubblicarli.
- Post 3 promette un aggiornamento: pubblicarlo solo se si intende davvero eseguire la wave di misura.
- Immagine consigliata per il post 1: la tabella dei punteggi pesati. Per il post 2: lo snippet di codice con i due bug.
