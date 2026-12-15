# Benchmark: tmux vs herdr come runtime per agenti di coding paralleli

> Contesto: harness FDD-fullstack, skill `implement-and-evaluate-tmux` (una wave del PRD = N feature in parallelo, una per worktree + finestra tmux, ognuna con il proprio `claude /implement-and-evaluate`).
> Domanda: **sostituire tmux con [herdr](https://github.com/herdrdev/herdr) migliora l'esecuzione delle wave?**
> Data dell'analisi: 2026-12-14 · herdr considerato: v0.9.5 (2026-10-14, Apache-2.0) · tmux considerato: 3.4.

Questo documento contiene:

1. [Il metodo di valutazione](#1-metodo-di-valutazione) (riusabile per qualsiasi coppia di tool)
2. [La valutazione qualitativa, con evidenze](#2-valutazione-qualitativa-evidenze)
3. [Il protocollo quantitativo](#3-protocollo-quantitativo-da-eseguire) da eseguire su una wave reale
4. [Risultati e verdetto provvisorio](#4-verdetto-provvisorio)
5. [Limiti di questa analisi](#5-limiti-e-cosa-non-è-stato-misurato)

File collegati:

- [`herdr-dispatcher.sketch.sh`](herdr-dispatcher.sketch.sh) — come sarebbe il dispatcher della wave scritto su herdr (bozza **non eseguita**).
- [`results-template.csv`](results-template.csv) — tabella da compilare durante le esecuzioni.
- [`articles/`](articles/) — articolo Medium e post LinkedIn generati da questo benchmark.

---

## 1. Metodo di valutazione

Il confronto tra "runtime per agenti" ha una trappola: si finisce a confrontare feature list. Il metodo qui sotto parte invece dal **lavoro che il runtime deve fare dentro una pipeline reale** e misura solo quello.

### 1.1 Definire il job-to-be-done

Nella skill `implement-and-evaluate-tmux` il runtime deve:

| # | Responsabilità | Chi la svolge oggi |
|---|---|---|
| R1 | Isolare ogni team (worktree, branch, porte, DB) | `git worktree` + `scripts/resolve-env.sh` (non tmux) |
| R2 | Avviare N agenti in parallelo con throttling (`max-parallel`) | Main Claude + `tmux new-window` |
| R3 | Sapere **in che stato** è ogni agente (lavora / bloccato / finito) | `team-driver.sh` scrive un file `.status` **solo all'uscita** di `claude` |
| R4 | Svegliare l'orchestratore quando qualcosa cambia | `ScheduleWakeup` ogni 300 s o `Monitor` sulla cartella di stato |
| R5 | Far intervenire un umano quando serve | `tmux attach` manuale; gli agenti girano con `--dangerously-skip-permissions` |
| R6 | Sopravvivere a crash / chiusura del Main o della macchina | sessione tmux detached (sopravvive al Main, non al reboot) |
| R7 | Raccogliere evidenze (log, report consolidato) | `tmux pipe-pane`, `dashboard.sh`, `wave-status.md` |

Regola: **una dimensione che non corrisponde a una responsabilità reale non entra nel punteggio.** (Esempio: i temi grafici di herdr o i plugin di tmux non contano.)

### 1.2 Dimensioni e pesi

| Dimensione | Responsabilità | Peso | Cosa si guarda |
|---|---|---|---|
| D1 · Osservabilità dello stato agente | R3 | 25% | Granularità degli stati, latenza di rilevazione, affidabilità |
| D2 · Orchestrabilità programmatica | R2, R4 | 20% | API/CLI con output strutturato, primitive di attesa, eventi |
| D3 · Human-in-the-loop | R5 | 15% | Rilevazione di richieste di approvazione, notifiche, salto al pane |
| D4 · Resilienza e persistenza | R6 | 10% | Detach, riattacco, ripristino dopo restart |
| D5 · Isolamento e worktree | R1 | 10% | Supporto nativo ai worktree, raggruppamento |
| D6 · Costo di integrazione (glue code) | tutte | 10% | Righe di script/istruzioni necessarie, punti di rottura |
| D7 · Portabilità e rischio | — | 10% | OS, remoto/SSH, maturità, licenza, lock-in, ubiquità |

Scala per ogni dimensione: **1** = non supportato / va costruito da zero · **3** = supportato con glue code significativo · **5** = nativo, affidabile, documentato.
Ogni voto **deve** avere un'evidenza (file del repo, sezione di documentazione, misura). Un voto senza evidenza non vale.

### 1.3 Due livelli di misura

1. **Qualitativo con evidenze** (sezione 2): si legge codice e documentazione, si assegnano i voti 1–5. È economico e rapido, ma misura la *capacità*, non il *risultato*.
2. **Quantitativo su wave reale** (sezione 3): stessa wave, stesse feature, stesso modello, eseguita con entrambi i runtime. Misura il *risultato* (tempo, interventi, fallimenti, token).

Le conclusioni si traggono solo dove i due livelli concordano. Dove divergono, vince il quantitativo.

---

## 2. Valutazione qualitativa (evidenze)

### D1 · Osservabilità dello stato agente — tmux **2** · herdr **5**

- **tmux** non sa nulla degli agenti: vede processi in un pane. Nella skill, lo stato arriva da `team-driver.sh`, che scrive `status=running` all'avvio e lo stato terminale **solo quando `claude` termina** (`.claude/skills/implement-and-evaluate-tmux/scripts/team-driver.sh`). Uno stato "bloccato su una domanda" non esiste: per evitarlo la skill lancia gli agenti con `--dangerously-skip-permissions`. Un agente fermo su un prompt appare `running` fino al `team-timeout` (default 90 min).
- **herdr** classifica ogni pane come `idle`, `working`, `blocked`, `done`, `unknown`, leggendo lo schermo con manifest di rilevazione per agente o tramite integrazioni che riportano lo stato (`docs/next/website/src/content/docs/agents.mdx`). `blocked` = riconosciuta una UI di approvazione o domanda. Limite dichiarato: la rilevazione da schermo è euristica (`unknown` "does not prove completion"), e il changelog mostra correzioni frequenti alla rilevazione.

### D2 · Orchestrabilità programmatica — tmux **3** · herdr **5**

- **tmux**: CLI potentissima e stabile (`new-window`, `split-window`, `pipe-pane`, `kill-window`), ma senza output strutturato né primitive di attesa sullo stato di un agente. La skill ricostruisce il ciclo di polling con file di stato, `queue.txt`, `awk` e `ScheduleWakeup` (SKILL.md, Step 6).
- **herdr**: CLI e socket API con output JSON (`workspace create`, `pane split`, `agent start --kind claude`, `agent prompt --wait`, `agent wait --until blocked`, sottoscrizioni a eventi). `herdr api schema` stampa lo schema. Le attese bloccanti sostituiscono il polling (`agent-automation.mdx`).

### D3 · Human-in-the-loop — tmux **2** · herdr **4**

- **tmux**: l'umano deve fare `tmux attach` e scorrere le finestre. Nessuna notifica. La skill **vieta** esplicitamente `pause between cycles` / `pause between phases` in parallelo perché "three panels can't all pause for human input — order is undefined" (SKILL.md, Family 4).
- **herdr**: stato `blocked` per pane, notifiche desktop (macOS/Linux/Windows), vista "Go To" con tutti gli agenti raggruppati per workspace, `agent wait --until blocked` per reagire da script. Non è 5 perché la risposta resta manuale (la documentazione chiede di non rispondere automaticamente ai dialog) e la rilevazione di dialog non noti non è garantita.

### D4 · Resilienza e persistenza — tmux **3** · herdr **4**

- **tmux**: la sessione detached sopravvive alla morte del Main Claude (scelta di design della skill). Non sopravvive al reboot senza plugin esterni (es. resurrect), e anche allora non riprende la conversazione dell'agente.
- **herdr**: server in background che sopravvive alla chiusura del client e alla perdita di SSH; dopo restart ripristina layout e **riprende le sessioni** degli agenti supportati (Claude Code incluso), ma "the original processes do not survive" (README). Un agente a metà ciclo FDD riprende la conversazione, non il processo: il ciclo impl → eval → fix va comunque verificato.

### D5 · Isolamento e worktree — tmux **2** · herdr **4**

- **tmux**: nessun concetto di worktree; la skill gestisce `git worktree add/remove`, collisioni di branch e pulizia (Step 2.3, 4.1, 7.2).
- **herdr**: `herdr worktree create --branch … --base …` crea il worktree e lo apre come workspace raggruppato con il repo; `worktree remove` non cancella mai il branch (`cli-reference.mdx`). Le porte/DB per team restano compito di `resolve-env.sh` in entrambi i casi.

### D6 · Costo di integrazione — tmux **2** · herdr **4**

- **tmux** (misurato su questo repo): `SKILL.md` 509 righe + 4 script bash 477 righe (`team-driver.sh` 182, `dashboard.sh` 138, `ports-tail.sh` 117, `services-tail.sh` 40). Fragilità trovate leggendo il codice:
  - lo Step 5.2 dice di **non** usare `| tee` (rompe il TTY di claude), ma lo Step 6 respawna dalla coda proprio con `… 2>&1 | tee -a …` (SKILL.md riga ~331): i team avviati dalla coda rischiano di non produrre output;
  - `dashboard.sh` e il tick dello Step 6 usano `date -u -j -f` (sintassi BSD): su Linux i tempi trascorsi valgono 0 e **il `team-timeout` non scatta mai** (il fallback è `echo "$NOW"`);
  - nessuno stato intermedio affidabile: la dashboard deduce fase/ciclo dal journal markdown.
- **herdr**: la bozza [`herdr-dispatcher.sketch.sh`](herdr-dispatcher.sketch.sh) copre R1–R4 in ~65 righe, senza status file, coda su disco o parsing di date. Non è 5 perché la bozza non è stata eseguita e introduce una nuova dipendenza da imparare.

### D7 · Portabilità e rischio — tmux **5** · herdr **3**

- **tmux**: presente ovunque (anche in questo container), stabile da 15+ anni, nessun lock-in, ISC.
- **herdr**: Apache-2.0, binario Rust unico, Linux/macOS/Windows, macchine SSH. Ma progetto giovane (versione 0.x, breaking change documentati in 0.6.0, 0.7.5, 0.9.2), API ancora in evoluzione (`agent send` → `agent send-keys`, wait top-level rimossi in 0.7.5). Va installato su ogni macchina di sviluppo/CI.

### Punteggio pesato

| Dimensione | Peso | tmux | herdr |
|---|---|---|---|
| D1 Osservabilità stato | 25% | 2 | 5 |
| D2 Orchestrabilità | 20% | 3 | 5 |
| D3 Human-in-the-loop | 15% | 2 | 4 |
| D4 Resilienza | 10% | 3 | 4 |
| D5 Worktree | 10% | 2 | 4 |
| D6 Costo integrazione | 10% | 2 | 4 |
| D7 Portabilità/rischio | 10% | 5 | 3 |
| **Totale (su 5)** | | **2,60** | **4,35** |

Sensibilità: anche dando a D7 peso 30% (e riducendo D1 a 5%), herdr resta avanti (≈3,95 vs ≈3,20). Il risultato qualitativo è robusto ai pesi; **non** dice però quanto tempo o quanti fallimenti si risparmiano. Per quello serve la sezione 3.

---

## 3. Protocollo quantitativo (da eseguire)

### 3.1 Setup controllato

- Stesso commit di partenza, stessa wave (consigliato: 3–5 feature indipendenti, almeno una con UI).
- Stesso modello e stessa versione di Claude Code, stesso `max-parallel`, stesso `max <N> retries`.
- Due varianti del dispatcher: `implement-and-evaluate-tmux` (com'è) e la variante herdr (dalla bozza).
- **Ripetere ogni variante 3 volte** (gli agenti non sono deterministici); alternare l'ordine (tmux, herdr, herdr, tmux, …) per neutralizzare rate limit e cache.
- Prima dei run, correggere i due bug di D6 nella variante tmux, altrimenti si misura il bug e non il runtime (registrare anche un run "as-is" come baseline).

### 3.2 Metriche

| ID | Metrica | Come si misura | Perché conta |
|---|---|---|---|
| M1 | Wall-clock della wave | primo spawn → ultimo team terminale | Throughput |
| M2 | Latenza di rilevazione | ora in cui il team termina (o si blocca) → ora in cui l'orchestratore lo sa | Tempo morto, slot di parallelismo sprecati |
| M3 | Tempo bloccato non visto | somma dei minuti in cui un agente attendeva input senza che nessuno lo sapesse | Costo nascosto del "running" opaco |
| M4 | Interventi umani | numero di `attach`/risposte manuali, con motivo | Carico cognitivo |
| M5 | Fallimenti di orchestrazione | team persi per cause del runtime (output perso, timeout non scattato, finestra morta) — **non** fallimenti del contratto | Affidabilità del runtime |
| M6 | Token dell'orchestratore | token consumati dalla sessione Main (polling incluso) | Costo |
| M7 | Righe di glue code | `wc -l` di skill + script del dispatcher | Manutenzione |
| M8 | Esito funzionale | feature `done` / totale, cicli fix medi | Controllo: il runtime non deve cambiare la qualità |

M8 è una metrica di **controllo**: se cambia molto tra le varianti, la differenza viene dagli agenti, non dal runtime, e il confronto va ripetuto.

### 3.3 Fonti dei dati

- **tmux**: `.claude/worktrees/.wave-<run-id>/status/*.status` (`started_at`, `finished_at`), `wave-status.md`, journal `orchestration-*.md` per il momento reale di fine; M2 = differenza tra la fine nel journal e il tick che l'ha rilevata.
- **herdr**: output JSON di `herdr agent wait` / sottoscrizione agli eventi (timestamp di transizione), `herdr agent list`; stessi journal per M8.
- **Token**: `/cost` o il riepilogo d'uso della sessione Main a fine wave.
- Registrare tutto in [`results-template.csv`](results-template.csv).

### 3.4 Regole di lettura

- Riportare **mediana e min–max** sui 3 run, non la media.
- Una differenza su M1 minore della variabilità tra run della stessa variante non è una differenza.
- Esporre sempre M5 e M8 accanto a M1: "più veloce" con più fallimenti non è un miglioramento.

---

## 4. Verdetto provvisorio

Basato solo sul livello qualitativo (il quantitativo non è ancora stato eseguito):

1. **herdr è il runtime più adatto alla responsabilità che oggi è più debole nella skill: sapere cosa sta facendo ogni agente (D1) e reagire subito (D2, D3).** Il guadagno atteso più grande non è la velocità pura ma l'eliminazione del tempo morto: con tmux un team bloccato o finito viene scoperto al tick successivo (fino a 5 minuti) o al timeout (90 minuti), e il suo slot di parallelismo resta occupato.
2. **tmux vince su ubiquità e rischio (D7).** Per CI, container effimeri o team che non vogliono un'altra dipendenza 0.x, tmux resta la scelta prudente.
3. **Raccomandazione per l'harness**: non sostituire, ma introdurre un'**astrazione di runtime** (spawn / wait / status / attach) con due backend, `tmux` (default, CI) e `herdr` (sviluppo locale con un umano presente). Nel frattempo correggere i due bug della variante tmux trovati in D6, che valgono indipendentemente dal benchmark.
4. Il verdetto diventa definitivo solo dopo la sezione 3: ipotesi da confermare/smentire → **M2 e M3 calano di oltre un ordine di grandezza con herdr; M8 resta invariato.**

## 5. Limiti e cosa non è stato misurato

- herdr **non è stato eseguito** in questa analisi: la compilazione da sorgente non è stata autorizzata nell'ambiente di lavoro e i binari di release non erano raggiungibili. Le evidenze su herdr vengono dal suo repository (README, CHANGELOG, documentazione in `docs/next/website`, `skills/herdr/SKILL.md`) alla versione 0.9.5.
- Nessuna wave FDD reale è stata eseguita: richiede un PRD, feature specificate e credenziali; per questo tutti i numeri della sezione 3 sono **da raccogliere**.
- Le righe di codice della bozza herdr sono una stima su codice non testato.
- Possibile conflitto di interessi da dichiarare nell'articolo: l'harness è stato progettato attorno a tmux; i voti tmux sono stati dati leggendo il proprio codice, inclusi i suoi bug.

### Fonti

- Skill tmux: `.claude/skills/implement-and-evaluate-tmux/` (questo repository)
- herdr: https://github.com/herdrdev/herdr — README, `CHANGELOG.md`, `docs/next/website/src/content/docs/{agent-automation,agents,cli-reference,install}.mdx`, `skills/herdr/SKILL.md`
- tmux: https://github.com/tmux/tmux
