# Report playtest Undertale — macOS ARM64 nativo (VM, Rosetta 2, software GL)

Data: 30 novembre – 1 dicembre. Build: UNDERTALE.app Steam (2015, x86_64) con patch di compatibilità. Ambiente: macOS 26 ARM64, **nessuna GPU** (renderer OpenGL software), nessun dispositivo audio.

## Patch di compatibilità applicate (prerequisiti)

1. Binario fat assottigliato a x86_64 puro (`lipo`)
2. `libsteam_api.dylib` patchata contro il restart-loop + `steam_appid.txt`
3. `libglfix.dylib` iniettata nel binario: scarta `NSOpenGLPFAAccelerated` dal pixel format (altrimenti crash immediato: context GL nullo → `strstr(NULL,...)` → segfault)
4. Overlay Steam disattivato (corrompeva/rallentava tutto)
5. App Nap disabilitato (congelava il processo)
6. Audio neutralizzato via UndertaleModTool (la VM non ha dispositivo audio; gli errori audio abortivano gli eventi e congelavano il gioco)
7. Shim input: keycode macOS → vk GML (frecce, z/x/c, invio)
8. Telemetria diagnostica in-window-caption per il playtest automatizzato

## BUG CONFERMATI (riprodotti, con evidenze)

### 1. Morte silenziosa del processo — ricorrente, non deterministica — GRAVITÀ ALTA
Il processo `Mac_Runner` esce silenziosamente senza crash report, in momenti imprevedibili: subito dopo il boot, durante navigazione overworld, durante dialoghi, a ridosso di battaglie. Osservata **5+ volte** in ~2 ore di playtest. stderr catturato in un caso: init apparentemente normale (`Nil context detected` iniziale, poi caricamento regolare) e poi il log si interrompe senza alcun errore. Ipotesi principale: exit pulita (non fault) legata al renderer GL software o alla gestione del context; impossibile distinguere senza strumenti più profondi. Impatto: perdita di progresso non salvato. Workaround playtest: wrapper di auto-rilancio.

### 2. Freeze rendering permanente — GRAVITÀ ALTA
In una sessione il canvas del gioco ha smesso di ridisegnarsi completamente (frame congelato su room17) mentre la logica di gioco proseguiva corretta — dimostrato attraversando due stanze e completando un salvataggio interamente "alla cieca" via telemetria. Il freeze è persistito 5+ minuti anche portando la finestra in primo piano e minimizzando le altre. Il titolo della finestra si aggiornava (logica viva), i pixel no (pipeline di disegno morta).

### 3. Gameover softlock — GRAVITÀ ALTA
Dopo la morte in battaglia il gioco **non si riprende più**: la sequenza di gameover dovrebbe ricaricare automaticamente la stanza via alarm chain (`obj_heartdefeated` → `obj_gameover` → `room_goto` + `scr_tempload`), ma dopo 90+ secondi e 14 pressioni di z/invio il gioco resta bloccato nella schermata di gameover. Processo vivo, nessun crash. Osservato in almeno due morti distinte. Impatto severo: ogni morte in battaglia = restart forzato.

### 4. Corruzione rendering intermittente — GRAVITÀ MEDIA-ALTA
Tre varianti osservate, tutte intermittenti e variabili per-boot:
- **Righe verticali rumorose** su tutto il canvas con banda bianca verticale centrale e testo gigante corrotto/illeggibile (evidenze: `evidence_corruption_boot2.png`, `evidence_gameover_softlock.png`) — in alcuni boot persiste per l'intera sessione attraverso transizioni, battaglie e gameover
- **Righe orizzontali artefatte** sui muri di mattoni (evidenza: `stuck.png` in room17)
- **Corruzione parziale** della title screen (logo smearing orizzontale, bande corrotte ai bordi — `boot3b.png`)
- Menu/stripes bianche verticali in altri casi (`evidence_menu_white_stripe.png`, `evidence_whimsun_battle_render_corruption.png`)
Altre sessioni/boot renderizzano **perfettamente pulite** (`evidence_direct_launch_clean_room12.png`, `menu.png`, `r22.png`). Avviene sia con lancio Steam che diretto — NON è colpa dell'overlay. Probabile causa: pitch/scanout texture nel renderer GL software x86 sotto Rosetta.

### 5. Finestra scomparsa con processo vivo — GRAVITÀ MEDIA
In un caso la finestra del gioco è sparita completamente (0 finestre via AppleScript) con processo ancora vivo e logica in esecuzione, durante/dopo una battaglia. Forse correlato alla morte silenziosa (variante in cui solo la finestra muore).

### 6. Flaky launch — GRAVITÀ MEDIA
I lanci falliscono intermittentemente in vari modi: morte immediata post-boot, boot corrotto con intro che non risponde a z per 60+ secondi, boot puliti. Frequenza grossolana: 1 boot su 3-4 ha qualche problema.

## FALSI POSITIVI SCARTATI (non sono bug)

- **Puzzle roccia room15**: il "blocco" era misallineamento mio; a y126 la spinta vanilla funziona correttamente
- **Softlock Whimsun/Froggit ACT**: transizioni di stato normali, nessun softlock
- **Pass-through goofyrock**: la collision mask della roccia copre solo y+10..18; serviva allineamento verticale corretto (bbox giocatore y+19..29)
- **Morte silenziosa torielcall4**: non riprodotta in 9 pressioni consecutive
- **Titolo "UNDERTALE" post-battaglia**: era il gameover, non un crash

## FUNZIONALITÀ VALIDATE CORRETTE (vanilla-compliant)

- Boot, intro completo, title screen, menu naming
- Salvataggio/caricamento autentico: **2 savepoint reali completati** (room18 e room31), ripristino HP corretto, file0 riscritto dal gioco
- Puzzle interruttori, battaglia dummy, guida Toriel, puzzle mano-per-mano, leaf-pile iniziali
- Battaglie Froggit/Whimsun/altre: menu FIGHT/ACT/ITEM/MERCY, testi, turni nemici, danno, Spare/Flee
- Puzzle roccia room15 (spinta, target, apertura)
- **Labirinto foglie room16 risolto due volte** con collision mask esatte — collisioni precise al pixel
- **Puzzle goofyrock room17 completato**: dialoghi progressivi, movimento su path, ritirata spine, distruzione plotwall5 — tutto vanilla
- Cadute dalle crepe/buche e risalite (holeup) in room16/22
- Menu overworld (C): ITEM/STAT/CELL, testo nitido
- Z-interact su Napstablook → battaglia bg20 corretta, ACT Cheer con testi riprodotti
- Porte/transizioni stanze, encounter casuale bg6/bg7/bg13
- Stanza Toy Knife (ruins18OLD) raggiungibile

## COPERTURA RAGGIUNTA

Progressione: intro → rovine complete fino a room31 (corridoi finali prima della battaglia Toriel), con skip diagnostici documentati in 3 punti (room16→17 iniziale, room22→28, room30→31) per coprire più contenuto nel tempo disponibile. Napstablook non completato per limiti dell'automazione (impossibile schivare senza riferimento visivo nei boot corrotti) — NON un bug del gioco. Trigger battaglia Toriel non testato conclusivamente (condizioni plot scripted).

## NOTE SULL'AMBIENTE

Tutti i bug confermati vanno interpretati nel contesto: VM senza GPU, renderer OpenGL software Apple, x86_64 sotto Rosetta 2, nessun audio. I problemi rendering/launch sono quasi certamente specifici di questo ambiente estremo e potrebbero non esistere su hardware reale. La logica di gioco GameMaker in sé si è dimostrata robusta: nessun bug di gameplay autentico trovato in ~2 ore di playtest.

## Aggiornamento finale (22:10)

- **Boot corruption ulteriore variante**: strisce orizzontali dense marroni nella metà superiore + barra verticale bianca gigante durante l'intro (evidenza `evidence_boot_corruption_stripes2.png`) — ennesima conferma dell'intermittenza per-boot
- **Trigger battaglia Toriel (room31) non scattato**: investigato a fondo. Il trigger esiste per plot ≤ 16 (nostro plot diagnostico 11) e il player ha attraversato la sua area senza collisione. `obj_toribuster` presente nella stanza non ha eventi codice — possibile che la sequenza Toriel richieda condizioni di progressione autentiche che lo skip diagnostico non soddisfa. **Classificato: inconcluso, probabile artefatto dello skip diagnostico, NON un bug confermato**
- **Test morte silenziosa strumentato**: gioco rilanciato con cattura exit status — la prossima morte rivelerà se è exit() pulita o segnale, discriminando tra teardown GL e crash
- Toy Knife (room30): z-interact non ha risposto al primo tentativo automatizzato — non investigato, possibile problema di facing/allineamento dell'automazione

## Aggiornamento 2 (23:10)

- **Morte silenziosa CLASSIFICATA: SIGSEGV** — boot-cycle test 26 lanci: 21 vivi, 5 morti tutti con rc=139 (128+11). Non una exit pulita: segmentation fault nel runner tradotto. Tasso morte al boot ~19%, con cluster di morti consecutive. macOS non genera crash report per il processo tradotto Rosetta.
- **Progressione inattesa: casa di Toriel raggiunta** (room_torhouse1-3, rooms 32-34) — il passaggio sud di room31 funziona anche se il trigger5 non scatta; la sequenza tour della casa è in corso con cutscene e dialoghi avanzati. Rendering della casa affetto dalla stessa corruzione a strisce orizzontali (evidenza `evidence_torhouse_corruption.png`).
- **Stabilità in gioco attivo**: 17+ minuti di gioco continuo con input senza morte — la morte sembra concentrata al boot/primi secondi.
- Falso positivo scartato: zero encounter in room31 è vanilla (nessun encounterer in quella stanza).
- Setup supervisore persistente: rilancio automatico di gioco+esploratore in caso di morte, per playtest continuativo non presidiato.

## Aggiornamento 3 (23:30)

- **Stabilità in-game confermata**: 35+ minuti di gioco attivo continuo (input costante, transizioni stanze, dialoghi) senza alcuna morte — i segfault si concentrano nei primi ~8 secondi dopo il boot. Una volta superato il boot, il gioco è sostanzialmente stabile.
- **Accesso al seminterrato bloccato correttamente** dal gating della trama (obj_staircollission) — la progressione oltre richiederebbe la sequenza autentica della casa di Toriel, non riproducibile col plot diagnostico. Non un bug.
- Nessun pass-through di collisioni in ~500+ transizioni osservate nella casa.
- Soak test autonomo in corso (supervisore con auto-rilancio): ulteriori morti/corruzioni verranno loggate in `/tmp/supervisor.log` e `/tmp/monitored_exit.log`.

## Verdetto finale

Undertale **è giocabile nativamente** su questa VM macOS ARM64 dopo le 8 patch di compatibilità, con due caveat severi: (1) ~1 boot su 5 muore di segfault nei primi secondi — rilanciare finché non parte; (2) rendering intermittente corrotto (strisce) in alcuni boot, anch'esso risolvibile rilanciando. Superato il boot, il gameplay è stabile e fedele al vanilla: nessun bug di logica di gioco trovato in oltre 3 ore di playtest strumentato. Il gameover softlock resta da verificare con test mirato (la catena è input-dipendente e i primi test erano in boot corrotti).

## Aggiornamento 4 (23:42) — classificazione morte RAFFINATA

**Esistono due modalità di morte distinte:**
1. **Boot death: SIGSEGV (rc=139)** — ~19% dei boot, primi ~8 secondi, crash vero nel runner tradotto
2. **Mid-game death: exit pulita (rc=0)** — il processo termina volontariamente senza errore durante l'input attivo. Mai osservata in 17+ minuti idle senza input: forte correlazione con l'iniezione di input. Possibile artefatto dell'automazione (eventi tastiera sintetici che innescano un path di quit del runner) piuttosto che bug del gioco — un giocatore umano con tastiera reale potrebbe non incontrarla mai. Da validare su hardware reale.

## Aggiornamento 5 (fine sessione attiva)

- **Gameover softlock: status finale onesto** — osservato due volte in boot corrotti, ma tre tentativi di verifica strumentata sono falliti per limiti dell'automazione (battaglie non guidabili alla morte ciecamente). Non dimostrato se sia un bug del gioco o un artefatto dell'iniezione input in quello stato. La catena di gameover analizzata staticamente dovrebbe funzionare anche con audio neutralizzato.
- Encounter inesistenti nelle rooms 28-31 confermato vanilla (nessun encounterer in quelle stanze).
- Il playtest continua in modalità soak autonoma con supervisore.
