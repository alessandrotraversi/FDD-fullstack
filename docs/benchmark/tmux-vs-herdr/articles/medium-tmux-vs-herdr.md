# Come scegliere il runtime per agenti di coding paralleli (senza farsi ingannare dalle feature list)

*tmux contro herdr, messi alla prova su una pipeline reale di Feature-Driven Development con Claude Code. Il punto è il metodo, più del vincitore.*

---

## Il problema: tre agenti, tre worktree, nessuno sa cosa sta succedendo

Da qualche mese uso un harness che porta una feature dal PRD alla pull request senza che io scriva codice:

```
prd-writer → spec-writer → implement-feature → evaluator → fix-runner → evaluator … → PR
```

Quando una "wave" del PRD contiene feature indipendenti, le lancio in parallelo: un git worktree per feature, una finestra tmux per worktree, e in ognuna un'istanza di Claude Code che implementa, si fa valutare contro un contratto, si corregge e apre la PR.

Funziona. Ma ogni volta che apro la sessione tmux mi faccio la stessa domanda: **cosa sta facendo davvero ognuno di questi agenti?** Sta lavorando? È fermo su una domanda? Ha finito dieci minuti fa e sta occupando uno slot per niente?

tmux non lo sa. Non è un suo difetto: tmux gestisce terminali, non agenti. Così è nato un mucchio di glue code: file di stato, una coda su disco, una dashboard che legge i journal in markdown, un polling ogni cinque minuti.

Poi è arrivato **herdr**, che si presenta come "the runtime your coding agents live on": un multiplexer da terminale, scritto in Rust, che riconosce gli agenti nei pane e sa dire se sono `working`, `blocked` o `idle`.

La tentazione era di confrontare le due feature list e chiudere lì. Ho fatto un'altra cosa, e il metodo è la parte di questo articolo che vale la pena portarsi a casa.

## Il metodo in 4 passi

### 1. Parti dal lavoro, non dal tool

Prima di guardare herdr ho elencato le **responsabilità** che il runtime ha nella mia pipeline, e chi le svolge oggi:

| # | Responsabilità | Oggi |
|---|---|---|
| R1 | Isolare ogni team (worktree, branch, porte, DB) | git worktree + script |
| R2 | Avviare N agenti con un tetto di parallelismo | tmux new-window |
| R3 | Sapere in che stato è ogni agente | file di stato scritto **solo all'uscita** |
| R4 | Svegliare l'orchestratore quando qualcosa cambia | polling ogni 300 s |
| R5 | Coinvolgere un umano quando serve | `tmux attach` manuale |
| R6 | Sopravvivere a crash e chiusure | sessione detached |
| R7 | Raccogliere evidenze | pipe-pane, dashboard, report |

La regola: **una caratteristica che non corrisponde a una responsabilità non entra nel punteggio.** Temi grafici, plugin, scorciatoie da tastiera: belli, irrilevanti.

### 2. Pesa le dimensioni prima di guardare i candidati

Dalle responsabilità ho ricavato sette dimensioni e ho fissato i pesi **prima** di leggere la documentazione di herdr, per non adattarli al risultato:

- D1 · Osservabilità dello stato agente — 25%
- D2 · Orchestrabilità programmatica — 20%
- D3 · Human-in-the-loop — 15%
- D4 · Resilienza e persistenza — 10%
- D5 · Isolamento e worktree — 10%
- D6 · Costo di integrazione (glue code) — 10%
- D7 · Portabilità e rischio — 10%

Scala 1–5, e una regola non negoziabile: **ogni voto ha un'evidenza**. Un file, una sezione di documentazione, una misura. Niente evidenza, niente voto.

### 3. Due livelli: capacità e risultato

- **Livello qualitativo**: leggi codice e documentazione, assegna i voti. È economico e veloce, ma misura cosa un tool *può* fare.
- **Livello quantitativo**: stessa wave, stesse feature, stesso modello, eseguita con entrambi i runtime, almeno tre volte ciascuno, in ordine alternato. Misura cosa *succede* davvero.

Si conclude solo dove i due livelli concordano. Dove divergono, vince il quantitativo.

### 4. Scegli metriche che smascherano i falsi miglioramenti

Le metriche del livello quantitativo:

- **M1** wall-clock della wave
- **M2** latenza di rilevazione: quanto passa tra "l'agente ha finito o si è bloccato" e "l'orchestratore lo sa"
- **M3** minuti bloccati non visti
- **M4** interventi umani, con il motivo
- **M5** fallimenti dovuti al runtime (non al codice)
- **M6** token consumati dall'orchestratore
- **M7** righe di glue code
- **M8** esito funzionale (feature completate, cicli di fix): **metrica di controllo**

M8 è la più importante e la meno ovvia: il runtime non dovrebbe cambiare la qualità del codice prodotto. Se M8 cambia molto tra le due varianti, stai misurando la variabilità degli agenti, non il runtime, e il confronto va ripetuto.

E sempre: mediana e min–max, mai la sola media. "Più veloce" con più fallimenti non è un miglioramento.

## Cosa è emerso applicandolo

### Il primo risultato riguardava il mio codice, non herdr

Per dare i voti a tmux ho dovuto rileggere la mia skill con occhi da valutatore. Ho trovato due bug che erano lì da mesi:

1. Le istruzioni dicono di **non** passare l'output di Claude Code attraverso `| tee`, perché rompe il TTY e l'agente non stampa nulla. Ma il passaggio che fa ripartire i team dalla coda usa proprio `| tee`. I team avviati per primi funzionano; quelli in coda no.
2. Il calcolo del tempo trascorso usa `date -j -f`, sintassi BSD/macOS. Su Linux il comando fallisce, il fallback restituisce "adesso", il tempo trascorso vale sempre zero e **il timeout per team non scatta mai**.

Nessuno dei due è un problema di tmux. Sono il prezzo del glue code. Ed è il primo argomento a favore del metodo: anche se alla fine non cambi tool, la valutazione strutturata ti fa vedere quello che usi ogni giorno.

### I voti

| Dimensione | Peso | tmux | herdr |
|---|---|---|---|
| D1 Osservabilità stato | 25% | 2 | 5 |
| D2 Orchestrabilità | 20% | 3 | 5 |
| D3 Human-in-the-loop | 15% | 2 | 4 |
| D4 Resilienza | 10% | 3 | 4 |
| D5 Worktree | 10% | 2 | 4 |
| D6 Costo integrazione | 10% | 2 | 4 |
| D7 Portabilità/rischio | 10% | 5 | 3 |
| **Totale** | | **2,60** | **4,35** |

Le motivazioni in breve:

- **Stato degli agenti (D1).** Nella mia skill, un agente fermo su una domanda di permesso risulta `running` fino al timeout di 90 minuti. Per evitarlo lancio Claude Code con `--dangerously-skip-permissions`, che risolve il sintomo spegnendo un controllo di sicurezza. herdr classifica ogni pane in `idle`, `working`, `blocked`, `done`, `unknown`, leggendo lo schermo con regole per agente o tramite integrazioni. Con uno stato `blocked` affidabile posso tornare a far girare gli agenti con i permessi attivi.
- **Orchestrazione (D2).** tmux ha una CLI eccellente ma niente output strutturato e nessuna primitiva di attesa su un agente. herdr ha una CLI con output JSON e comandi come `agent prompt --wait` e `agent wait --until blocked`, più una socket API a eventi. Il polling diventa attesa.
- **Umano nel loop (D3).** Oggi la mia skill *vieta* le pause in parallelo, perché con tre pannelli in attesa l'ordine di risposta è indefinito. Con notifiche e stato `blocked` per pane il problema cambia natura.
- **Portabilità e rischio (D7).** Qui tmux stravince: è ovunque, è stabile da quindici anni, non introduce dipendenze. herdr è Apache-2.0 e multipiattaforma ma è alla 0.x, con breaking change documentati nelle ultime release.

Ho fatto anche un test di sensibilità: anche portando il peso di D7 al 30% e quello di D1 al 5%, herdr resta avanti (circa 3,95 contro 3,20). Il risultato qualitativo non dipende dai pesi che ho scelto.

### Il glue code, in numeri

La parte di orchestrazione basata su tmux oggi conta 509 righe di istruzioni più 477 righe di bash in quattro script. Una bozza equivalente su herdr (worktree, avvio dell'agente, attesa sullo stato, throttling) sta in circa 65 righe, senza file di stato, code su disco o parsing di date.

È una bozza **non ancora eseguita**, quindi è una stima. Ma la direzione è chiara: buona parte del mio codice serviva a ricostruire un'informazione, lo stato dell'agente, che herdr fornisce direttamente.

## Il verdetto (provvisorio, e perché)

1. **herdr è più adatto proprio là dove la mia pipeline era più debole**: sapere cosa sta facendo ogni agente e reagire subito. Il guadagno atteso più grande non è la velocità pura, ma l'eliminazione del tempo morto: oggi un team finito o bloccato viene scoperto al tick successivo (fino a 5 minuti) o al timeout (90 minuti), e intanto occupa uno slot.
2. **tmux resta la scelta prudente** per CI, container effimeri e team che non vogliono un'altra dipendenza.
3. **La mia decisione è non sostituire ma astrarre**: un'interfaccia di runtime (spawn, wait, status, attach) con due backend, tmux come default e herdr per lo sviluppo locale con un umano presente.

Perché "provvisorio"? Perché finora ho eseguito solo il livello qualitativo. La mia ipotesi per il livello quantitativo è falsificabile: **con herdr M2 e M3 calano di oltre un ordine di grandezza, mentre M8 resta invariato.** Se non succede, il verdetto cambia.

## Cosa portarsi a casa

Il confronto tra tmux e herdr è specifico. Il metodo no, e vale per qualsiasi coppia di strumenti:

1. **Elenca le responsabilità** che lo strumento ha nel tuo flusso reale, e chi le svolge oggi.
2. **Fissa dimensioni e pesi prima** di guardare i candidati.
3. **Ogni voto ha un'evidenza.** Niente evidenza, niente voto.
4. **Separa capacità e risultato**: leggere la documentazione dice cosa è possibile, eseguire su un caso reale dice cosa succede.
5. **Aggiungi una metrica di controllo** che non dovrebbe cambiare, per accorgerti di quando stai misurando il rumore.
6. **Valuta anche quello che usi già.** Spesso è lì che trovi i problemi più costosi.

---

*Trasparenza: l'harness è mio ed è stato costruito attorno a tmux. Ho valutato il mio codice, bug compresi. herdr è stato valutato sul suo repository e sulla documentazione della versione 0.9.5. Il protocollo quantitativo completo e il template dei risultati sono nel repository FDD-fullstack, in `docs/benchmark/tmux-vs-herdr/`.*

**Link**

- herdr: https://github.com/herdrdev/herdr
- tmux: https://github.com/tmux/tmux
- Metodo e dati: `docs/benchmark/tmux-vs-herdr/README.md` nel repository FDD-fullstack

*Tag suggeriti: AI Agents · Claude Code · Developer Tools · Software Engineering · Productivity*
