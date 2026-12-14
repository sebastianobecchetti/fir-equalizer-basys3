# Equalizzatore audio FIR a 7 bande su FPGA (Basys 3)

Banco di sette filtri FIR a fase lineare che divide un segnale audio in sette sottobande contigue, le fa passare o le spegne con gli switch della scheda e le risomma. Con tutte le bande accese l'uscita è l'ingresso ritardato (ricostruzione perfetta). Gira su una **Digilent Basys 3** (Xilinx Artix-7 XC7A35T). L'audio arriva da MATLAB sulla seriale USB e torna indietro filtrato sulla stessa seriale.

È il *digital crossover* di un sistema di altoparlanti a più vie (subwoofer, woofer, midrange, tweeter, super-tweeter): ogni driver riceve solo la sua banda e la somma di tutte restituisce il segnale originale.

![Schema a blocchi](slide_img/schema_blocchi.png)

---

## Indice

1. [Specifiche](#1-specifiche)
2. [Contenuto della cartella](#2-contenuto-della-cartella)
3. [Cosa serve](#3-cosa-serve)
4. [Ricostruire il progetto passo per passo](#4-ricostruire-il-progetto-passo-per-passo)
5. [Come funziona](#5-come-funziona) (rimando alla presentazione)
6. [Risultati](#6-risultati)
7. [Problemi noti e soluzioni](#7-problemi-noti-e-soluzioni)
8. [Uso dell'intelligenza artificiale e verifica](#8-uso-dellintelligenza-artificiale-e-verifica)
9. [Riferimenti](#9-riferimenti)

---

## 1. Specifiche

| Parametro | Valore |
|---|---|
| Frequenza di campionamento | 48 kHz |
| Sottobande | 7, tagli a 150 Hz · 400 Hz · 1 kHz · 2.5 kHz · 6 kHz · 12 kHz |
| Attenuazione fuori banda richiesta | 70 dB |
| Banda di transizione | Δf = 0.7 × F(1) = 105 Hz, da fc − Δf/2 a fc + Δf/2 |
| Incrocio fra bande adiacenti | −6 dB (metà ampiezza) sul taglio |
| Dinamica | almeno 90 dB → campioni da 16 bit |
| Ordine dei filtri | 1976 su tutte le bande (N = 1977 tap) |
| Ritardo del banco | M = (N−1)/2 = 988 campioni = 20.6 ms |

Le motivazioni di queste specifiche sono nella presentazione.

---

## 2. Contenuto della cartella

```
.
├── README.md                       questo file
├── sub_band_filt_design.m          progetto del banco (funzione del corso, usata senza modifiche
│                                   salvo la figura finale)
├── coe_generator.m                 chiama il progetto, quantizza, scrive i .coe e il .mat di riferimento
├── test_fpga.m                     manda un WAV alla scheda, riceve l'uscita, disegna atteso vs misurato
├── realtime_fpga.m                 elaborazione in tempo reale: si ascolta l'uscita della scheda mentre si muovono gli switch
├── coe_files/
│   ├── band0.coe … band6.coe       coefficienti dei 7 filtri, interi a 18 bit
│   └── filter_bank_ref.mat         N_TAPS, tagli, ritardo: letti da test_fpga.m
├── progetto_vivado/fir_bank_ip/
│   ├── fir_bank_ip.xpr             progetto Vivado
│   └── fir_bank_ip.srcs/
│       ├── sources_1/new/
│       │   ├── subbankfilter_top.vhd   top level: assembler, somma mascherata, FIFO, macchina a stati TX
│       │   └── uart_tx.vhd             entity uart_transceiver: RX e TX, 8N1 a 2 Mbaud
│       ├── sources_1/ip/           7 × FIR Compiler (fir_band0…6) + Clocking Wizard (clk_wiz_0)
│       ├── constrs_1/new/basys3_audio.xdc   pin della Basys 3
│       └── sim_1/new/
│           ├── audio_analogic_tb.vhd   testbench di sistema: istanzia tutta la catena
│           └── fsm_tb.vhd              modello di riferimento della FIFO e della macchina a stati
├── presentazione_equalizzatore.pdf   presentazione (spiegazione del funzionamento)
├── slide_img/                      figure della presentazione (sorgenti LaTeX/Python in slide_img/sorgenti)
├── sweep/                          WAV e grafici misurati sulla scheda, un file per configurazione di switch
├── bitstream/subbank_filter_top.bit  bitstream già pronto da caricare sulla Basys 3
├── input.wav                       segnale di prova (toni a frequenza crescente)
├── wav_prova/                      segnali di prova a 48 kHz, mono (vedi §4.7)
└── Hiromi, Anthony Jackson, Simon Phillips - Dreamer.wav   brano usato per le misure (nella consegna sì, nel repository GitHub no: è protetto da diritto d'autore)
```

---

> **Nel repository GitHub** (non nella consegna, che è completa) il progetto Vivado contiene solo i sorgenti: `.xpr`, VHDL, vincoli, configurazioni degli IP (`.xci`) e i `.coe`. Cache, output generati degli IP, run e simulazioni si rigenerano all'apertura (*Generate Output Products* sugli IP, poi sintesi). Il bitstream già pronto è in `bitstream/`. Il brano usato per le misure e i WAV in uscita ricavati da esso non sono inclusi per motivi di diritto d'autore: al loro posto si può usare qualsiasi WAV o quelli in `wav_prova/`.

## 3. Cosa serve

**Hardware**
- Digilent Basys 3 e cavo micro-USB (porta PROG/UART: lo stesso cavo programma la scheda e fa da seriale).

**Software**
- **Vivado 2026.1** (il progetto è stato creato con questa versione; con altre versioni Vivado chiede di aggiornare gli IP).
- **MATLAB** con **Signal Processing Toolbox** (`kaiserord`, `fir1`, `resample`, `spectrogram`). La seriale usa `serialport`, che è nel MATLAB base. Per `realtime_fpga.m` con il microfono come sorgente serve anche **Audio Toolbox** (`audioDeviceReader`).
- Driver FTDI, per vedere la porta COM della scheda.

---

## 4. Ricostruire il progetto passo per passo

### 4.1 Generare i coefficienti (MATLAB)

Aprire la cartella del progetto in MATLAB ed eseguire:

```matlab
coe_generator
```

Lo script:
1. chiama `sub_band_filt_design(F, tf_ratio, astop, fs, 1)`, che calcola l'ordine con `kaiserord` e costruisce con `fir1` (finestra di Kaiser) un passa-basso, cinque passa-banda e un passa-alto;
2. quantizza: `h_int = round(hn * 2^17)`, cioè interi con segno a 18 bit. Non fa nessun'altra manipolazione;
3. scrive `coe_files/band0.coe … band6.coe` e `coe_files/filter_bank_ref.mat`;
4. stampa una tabella con attenuazione e incroci misurati sui coefficienti quantizzati, e mostra la risposta del banco.

> La funzione va chiamata con l'ultimo argomento a `1` (grafici attivi): con `0` va in errore perché non calcola `Hf_Low`.

I `.coe` forniti sono già quelli generati: questo passo serve solo se si cambiano i parametri.

### 4.2 Aprire il progetto Vivado

Aprire `progetto_vivado/fir_bank_ip/fir_bank_ip.xpr`.

**Importante, percorso dei `.coe`.** Gli IP FIR puntano ai coefficienti con un percorso relativo, `coe_files/bandN.coe` due livelli sopra il progetto Vivado: va quindi mantenuta la struttura della cartella (non spostare `progetto_vivado/` da solo). Se Vivado segnala comunque file mancanti, per esempio voci rimaste nella lista *Coefficient Files* con un vecchio percorso `Z:/...`, si rimuovono quelle voci oppure si ripunta l'IP:

1. *Sources → IP Sources* → doppio clic su `fir_band0`;
2. scheda *Filter Options* → *Coefficient File* → selezionare `coe_files/band0.coe` di questa cartella;
3. ripetere per `fir_band1 … fir_band6` con il file corrispondente;
4. *Generate Output Products* quando richiesto.

Le impostazioni dei sette FIR Compiler sono identiche a parte il file dei coefficienti:

| Opzione | Valore |
|---|---|
| Filter Type | Single Rate |
| Coefficient File | `bandN.coe` |
| Coefficient: Sign / Quantization / Width / Fractional bits | Signed / Integer Coefficients / 18 / 0 |
| Coefficient Structure | Inferred (Vivado riconosce la simmetria) |
| Input Data: Width / Fractional bits | 16 / 0 |
| Output Rounding Mode | Full Precision (uscita 34 bit su B0-B1, 35 su B2-B6; la porta AXI la allinea a 40) |
| Input Sampling Frequency / Clock Frequency | 0.25 MHz / 50 MHz |
| Architecture | Systolic Multiply Accumulate |
| Interfacce | ARESETn sì, FIFO sull'ingresso sì, TREADY sull'uscita no |

Cosa riporta l'IP nella scheda *Implementation Details* (esempio `fir_band0`):

| Voce | Valore |
|---|---|
| DSP slice count (stima) | 6 per banda → 42 in tutto |
| BRAM count (stima) | 8 (dopo l'implementazione il design completo ne usa 35.5) |
| Coefficienti per set | 1977 (calcolati 1979, con 1 di padding in testa) |
| Processing cycles per output | 198 |
| Start-up latency | 213 cicli |
| S_AXIS_DATA / M_AXIS_DATA | `fix16_0` / `fix34_0` (B0-B1; `fix35_0` su B2-B6), porta di uscita da 40 bit |

Clocking Wizard (`clk_wiz_0`): PLL, ingresso 100 MHz, uscita 50 MHz, reset attivo alto, uscita `locked`. Nel design implementato il PLL usa D = 2, M = 17, O = 17 (VCO a 850 MHz).

### 4.3 Simulare (facoltativo ma consigliato)

1. In *Sources → Simulation Sources*, tasto destro su `audio_analogic_tb` → **Set as Top**. Se il top resta `tb_tx_fsm` (`fsm_tb.vhd`), Vivado prova a compilare anche i testbench demo degli IP e fallisce (vedi [§7](#7-problemi-noti-e-soluzioni)).
2. *Run Simulation → Run Behavioral Simulation*.
3. Nella Tcl Console, per registrare solo i segnali del testbench (non gli interni dei 7 IP) e far girare tutta la sequenza:
   ```tcl
   restart
   log_wave [get_objects /audio_analogic_tb/*]
   run all
   ```
4. `wave_input` e `wave_output` → tasto destro → *Waveform Style → Analog*.

Il testbench pilota la seriale come farebbe il PC e decodifica `RsTx`. Sequenza: bypass (uscita = ingresso), riempimento delle linee di ritardo con tutte le bande accese (1978 campioni), poi spegne una banda alla volta dalla più alta alla più bassa. L'ingresso ha un tono per banda, quindi a ogni passo ne sparisce uno. Sono circa 29 ms simulati con sette filtri da 1977 tap: ci vuole un po'.

`fsm_tb.vhd` non istanzia il design: riscrive dentro il testbench la FIFO e la macchina a stati di trasmissione e ne verifica il comportamento con una UART semplificata.

### 4.4 Sintesi, implementazione, bitstream

*Generate Bitstream*, poi *Open Hardware Manager → Open Target → Auto Connect → Program Device*.

### 4.5 Provare sulla scheda (MATLAB)

Comandi sulla scheda:

| Comando | Funzione |
|---|---|
| SW0 … SW6 | accende la banda B0 … B6 (LED LD0 … LD6 accesi = banda attiva) |
| SW15 | bypass: rimanda indietro il campione senza filtrarlo (LED LD15) |
| btnC | reset |

In `test_fpga.m` impostare i parametri in cima:

```matlab
FPGA_SW    = [1, 1, 1, 1, 1, 1, 1];  % devono coincidere con gli switch fisici: servono a calcolare l'uscita attesa
PORT       = 'COM8';                 % porta seriale della scheda (su macOS/Linux /dev/tty.usbserial-...)
BAUD       = 2000000;
CHUNK_SIZE = 4126;                   % campioni per blocco
WAV_IN     = 'Hiromi, Anthony Jackson, Simon Phillips - Dreamer.wav';
MAX_SEC    = [25, 35];               % tratto del file da inviare [s]
```

Poi eseguire `test_fpga`, premere **btnC** sulla scheda quando richiesto e **INVIO** in MATLAB. Lo script:

1. legge il WAV, lo porta a mono e a 48 kHz, ne prende il tratto `MAX_SEC` e lo converte in `int16`;
2. mette in testa **N_TAPS zeri**: la scheda non viene resettata fra un invio e l'altro, e quegli zeri svuotano le linee di ritardo dalla coda del trasferimento precedente;
3. manda i campioni a blocchi (`write`) e legge lo stesso numero di campioni indietro (`read`). Il **block size** (`CHUNK_SIZE`) è quanti campioni MATLAB scrive in una volta prima di rileggerli;
4. azzera i primi N campioni dell'uscita (prodotti mentre la finestra si riempiva);
5. calcola l'uscita attesa per convoluzione con i coefficienti delle bande attive;
6. stima il ritardo come differenza fra la posizione del picco di |y| e quella del picco di |x|. Ha senso con tutte le bande accese; con bande spente il picco dell'uscita può cadere altrove;
7. apre due figure, *Atteso* e *Misurato*, ognuna con forme d'onda e spettrogrammi, e salva `sweep/<switch>.wav` e `.png`.

Il confronto fra atteso e misurato si fa a occhio: lo script non calcola errori né correlazioni.

### 4.6 Tempo reale (MATLAB)

`realtime_fpga.m` manda l'audio alla scheda a blocchi e riproduce subito i campioni che tornano, invece di aspettare la fine del file. Mentre il brano scorre si possono muovere SW0…SW6 e sentire l'effetto dal vivo.

1. **Su Windows, una volta sola:** *Gestione dispositivi → Porte (COM e LPT) →* porta della scheda *→ Proprietà → Impostazioni avanzate → Latency Timer* da 16 ms a **1 ms**. Senza questa modifica ogni blocco aspetta fino a 16 ms e il tempo reale non regge.
2. Impostare i parametri in cima allo script:
   ```matlab
   PORT     = 'COM8';
   SORGENTE = 'file';        % 'file' = riproduce un WAV, 'microfono' = ingresso dal vivo
   WAV_IN   = 'Hiromi, Anthony Jackson, Simon Phillips - Dreamer.wav';
   MAX_SEC  = [];            % [] = tutto il file
   BLOCCO   = 2048;          % campioni per blocco: compromesso fra latenza e margine
   ```
3. Premere btnC sulla scheda, eseguire `realtime_fpga` e muovere gli switch durante l'ascolto. Con `SALVA_WAV = true` l'uscita viene salvata anche in `realtime_out.wav`.

Richiede il bitstream con la FIFO di uscita da 256 campioni: con blocchi da 2048 campioni un buffer da un solo campione perderebbe dati.

### 4.7 File audio da provare

Oltre al brano (`Hiromi, Anthony Jackson, Simon Phillips - Dreamer.wav`) e a `input.wav` (toni a frequenza crescente), in `wav_prova/` ci sono segnali sintetici a 48 kHz, mono, 16 bit:

| File | Contenuto | Cosa si vede o si sente |
|---|---|---|
| `sette_toni_uno_per_banda_80Hz-18kHz.wav` | 80, 250, 700, 1600, 4000, 9000, 18000 Hz insieme, uno al centro di ogni banda | ogni switch accende o spegne esattamente un tono |
| `toni_in_sequenza_una_banda_alla_volta_1.5s_ciascuno.wav` | gli stessi sette toni, uno dopo l'altro | con una sola banda accesa si sente solo il suo tono |
| `toni_sulle_frequenze_di_taglio_150Hz-12kHz.wav` | un tono su ciascun taglio | ogni tono cade fra due bande: con una sola delle due accesa esce a metà ampiezza (−6 dB) |
| `basso_100Hz_piu_acuto_8kHz.wav` | 100 Hz + 8 kHz | separazione netta fra B0 e B5 |
| `sweep_logaritmico_20Hz-20kHz_10s.wav` | sinusoide da 20 Hz a 20 kHz in 10 s | sullo spettrogramma si vede dove inizia e finisce ogni banda |
| `rumore_bianco_10s.wav` | rumore bianco | sullo spettrogramma restano solo le bande accese |
| `impulso_singolo_dopo_1s.wav` | un impulso a t = 1 s | con una banda accesa l'uscita è la risposta impulsiva di quel filtro; con tutte, l'impulso ritardato di 988 campioni |
| `treno_di_impulsi_ogni_0.5s.wav` | un impulso ogni 0.5 s | come sopra, ripetuto: comodo in tempo reale mentre si muovono gli switch |

Per usarli si cambia a mano `WAV_IN` nello script, per esempio `WAV_IN = fullfile('wav_prova', 'rumore_bianco_10s.wav');`. In `test_fpga.m` va adattato anche `MAX_SEC`: questi file durano 5-10 s, quindi per esempio `MAX_SEC = [0, 10]` (o `[0, 5]` per l'impulso singolo). In `realtime_fpga.m` con `MAX_SEC = []` il file viene riprodotto per intero.

---

## 5. Come funziona

La spiegazione del funzionamento (progetto dei filtri, virgola fissa, ritardo, UART, FIFO, macchina a stati, PLL) è nella presentazione, `presentazione_equalizzatore.pdf`.

---

## 6. Risultati

### Filtri

![Risposta del banco](slide_img/banco_7_filtri.png)

- Incroci a −6.0 dB, entro 0.1 Hz dal taglio nominale.
- Attenuazione fuori banda (misurata da fc ± Δf/2): progetto ideale 69.4–70.4 dB; dopo la quantizzazione a 18 bit 64.4–69.5 dB.
- Somma delle sette risposte impulsive quantizzate: un delta di esattamente 2^17 al campione 988, piatta entro 0.01 dB da 20 Hz a 24 kHz.

### Risorse e timing (XC7A35T)

| Risorsa | Usate | Disponibili | % |
|---|---|---|---|
| DSP48E1 | 42 | 90 | 47 % |
| Block RAM (tile) | 35.5 | 50 | 71 % |
| LUT | — | — | 3.6 % |

Clock a 50 MHz (20 ns): WNS +3.3 ns. Il cammino critico è la somma mascherata.

Il FIR Compiler è dichiarato a 250 kHz invece che 48 kHz: ha 200 cicli per campione invece di 1041 e usa 6 DSP per banda. Il limite reale è la seriale, che porta un campione ogni 500 cicli.

### Sulla scheda

Le misure in `sweep/` riportano configurazioni diverse degli switch: `1111111` (tutte le bande), `0011100` (midrange), `0000111` (tweeter), `custom` (switch mossi a mano durante lo streaming).

> Le figure attuali in `sweep/` sono state misurate con una versione precedente dei filtri (2049 tap): nei titoli compare un ritardo di 1024 campioni invece di 988.

---

## 7. Problemi noti e soluzioni

| Sintomo | Causa | Soluzione |
|---|---|---|
| `expression has 40 elements; expected 16` in simulazione | modelli di simulazione degli IP rimasti a una configurazione vecchia | rigenerare gli IP (*Reset Output Products* → *Generate Output Products*) e controllare che `fir_bandN/sim/fir_bandN.vhd` abbia `m_axis_data_tdata` a 40 bit |
| `'fir_band1' is not compiled in library 'xil_defaultlib'` (da `demo_tb/tb_fir_band1.vhd`) | il top di simulazione non è `audio_analogic_tb`, e Vivado compila i testbench demo degli IP | *Set as Top* su `audio_analogic_tb`; se serve, nella Tcl Console: `set_property used_in_simulation false [get_files -all */demo_tb/*.vhd]` |
| Vivado non trova i `.coe` | progetto spostato fuori dalla sua cartella, o voci con il vecchio percorso `Z:/...` | mantenere la struttura delle cartelle; ripuntare gli IP ai file in `coe_files/` (§4.2) |
| `sub_band_filt_design(..., 0)` va in errore | con i grafici disattivi non viene calcolato `Hf_Low` | chiamarla con l'ultimo argomento a `1` |
| All'inizio dell'uscita c'è un pezzo del brano precedente | la scheda tiene in memoria le linee di ritardo | gli N zeri in testa di `test_fpga.m` le svuotano; in alternativa premere btnC |
| Uscita troncata o campioni mancanti | FIFO piena | ridurre `CHUNK_SIZE` |

---

## 8. Uso dell'intelligenza artificiale e verifica

I file MATLAB derivano dai codici usati a lezione nel corso di Digital Signal Processing: `sub_band_filt_design.m` è la funzione del corso, `coe_generator.m`, `test_fpga.m` e `realtime_fpga.m` sono costruiti a partire da quegli esempi.

L'intelligenza artificiale è stata usata:

- per scrivere questo README;
- per scrivere il codice della coda FIFO di uscita, che ha sostituito la prima versione scritta dall'autore: un segnale che memorizzava al massimo un campione.
- per correggere il bypass (SW15): prima il campione in bypass partiva all'arrivo, quello filtrato all'uscita del FIR, e cambiando lo switch durante lo streaming un campione poteva perdersi e bloccare il trasferimento. Ora entrambe le strade spediscono quando il FIR consegna.

Tutto il resto del codice e la configurazione degli IP sono stati modificati e corretti a mano dall'autore fino al 12 dicembre. Fanno eccezione i testbench, adattati per generare immagini più adatte alle slide.

Prima della prova sul dispositivo era stato preparato un testbench molto lungo che verificava il funzionamento dei filtri: si mandava un impulso per vedere la risposta impulsiva di ogni filtro e si controllava che il segnale di ingresso venisse filtrato. I risultati venivano verificati con un file MATLAB molto simile a quello attuale. In seguito è stato più pratico provare direttamente sull'FPGA: con la possibilità di farlo girare in tempo reale, il progetto è praticamente valutabile a orecchio.

---

## 9. Riferimenti

- Appunti del corso di Elaborazione Numerica dei Segnali (ENSS 2020-21): banchi di filtri, teorema di complementarità, progetto di FIR con finestra, causalità e ritardo di gruppo.
- Embedded Electronic Systems: flusso di progetto FPGA sulla Basys 3.
- AMD/Xilinx PG149, *FIR Compiler v7.2 Product Guide*.
- fpga4student.com, *A low pass FIR filter in VHDL* (2017): implementazione scritta a mano da cui era partito il progetto, poi sostituita dagli IP perché Vivado non la mappava su DSP e block RAM.
