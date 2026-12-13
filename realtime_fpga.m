%% Elaborazione in tempo reale attraverso l'FPGA (Basys 3, 7 bande FIR)
% Lo script manda l'audio alla scheda a blocchi e riproduce SUBITO i campioni
% che tornano indietro, invece di aspettare la fine del file. Si possono quindi
% muovere gli switch SW0..SW6 mentre il suono scorre e sentire l'effetto dal vivo.
%
% RICHIEDE il bitstream con la FIFO di uscita da 256 campioni: con il buffer da
% un solo campione i blocchi grandi usati qui farebbero perdere campioni.
%
% PRIMA DI PARTIRE, sul lato Windows:
%   Gestione dispositivi -> Porte (COM e LPT) -> la propria COM -> Proprieta'
%   -> Impostazioni avanzate -> Latency Timer da 16 ms a 1 ms.
%   Senza questa modifica ogni blocco paga fino a 16 ms di attesa e il tempo
%   reale non sta in piedi.

clear; clc; close all;

% ===================== PARAMETRI UTENTE =====================
PORT       = 'COM8';      % Porta seriale della Basys 3
BAUD       = 2000000;     % 2 Mbaud, come il generic BAUD_RATE del top
FS         = 48000;       % Frequenza di campionamento fissa dell'FPGA [Hz]

SORGENTE   = 'file';      % 'file' = riproduce un WAV, 'microfono' = ingresso dal vivo
WAV_IN     = 'Hiromi, Anthony Jackson, Simon Phillips - Dreamer.wav';
MAX_SEC    = [];          % Durata da elaborare [s]; [] = tutto il file

BLOCCO     = 2048;        % Campioni per blocco: compromesso fra latenza e margine
SALVA_WAV  = true;        % Salva anche l'uscita su file
WAV_OUT    = 'realtime_out.wav';
% ============================================================

% Numero di tap preso da dove lo ha scritto coe_generator, come in test_fpga.m:
% e' lo stesso che finisce nei .coe e quindi dentro l'FPGA.
ref    = load(fullfile('coe_files', 'filter_bank_ref.mat'));
N_TAPS = ref.N_TAPS;
WARMUP = N_TAPS + 1;      % 1978 zeri: svuotano le linee di ritardo prima di ascoltare

% Un blocco di BLOCCO campioni dura BLOCCO/FS secondi di audio, mentre sulla
% seriale occupa BLOCCO*10 us (2 byte da 10 bit di linea a 2 Mbaud). Il rapporto
% fra i due e' il margine disponibile per l'overhead di sistema.
t_audio_blocco  = BLOCCO / FS;
t_seriale_blocco = BLOCCO * 20 / BAUD;      % 20 bit di linea per campione
margine          = t_audio_blocco / t_seriale_blocco;

fprintf('Blocco: %d campioni = %.1f ms di audio\n', BLOCCO, 1e3*t_audio_blocco);
fprintf('Tempo sulla seriale: %.1f ms  ->  margine %.2fx\n', 1e3*t_seriale_blocco, margine);
fprintf('Latenza attesa: %.0f ms (ritardo dei filtri) + %.0f ms (buffer)\n\n', ...
    1e3*(N_TAPS-1)/2/FS, 2e3*t_audio_blocco);

%% 1. Sorgente audio
usa_microfono = strcmpi(SORGENTE, 'microfono');

if usa_microfono
    if isempty(which('audioDeviceReader'))
        error(['Modalita'' microfono non disponibile: serve Audio Toolbox. ' ...
            'Impostare SORGENTE = ''file''.']);
    end
    ingresso = audioDeviceReader('SampleRate', FS, 'SamplesPerFrame', BLOCCO, ...
        'OutputDataType', 'double');
    n_blocchi = ceil(MAX_SEC * FS / BLOCCO);
    fprintf('Sorgente: microfono, %d s\n', MAX_SEC);
else
    if ~isfile(WAV_IN)
        error('File "%s" non trovato nella cartella corrente (%s).', WAV_IN, pwd);
    end
    [x_raw, fs_in] = audioread(WAV_IN);
    if size(x_raw, 2) > 1
        x = mean(x_raw, 2);               % Da stereo a mono
    else
        x = x_raw;
    end
    if fs_in ~= FS
        fprintf('Ricampionamento da %d Hz a %d Hz...\n', fs_in, FS);
        x = resample(x, FS, fs_in);
    end
    if ~isempty(MAX_SEC) && MAX_SEC > 0
        x = x(1 : min(numel(x), round(MAX_SEC * FS)));
    end
    picco = max(abs(x));
    if picco > 1, x = x / picco; end
    x_int16   = int16(round(x * 32767));
    n_blocchi = floor(numel(x_int16) / BLOCCO);
    fprintf('Sorgente: "%s", %.1f s (%d blocchi)\n', WAV_IN, numel(x_int16)/FS, n_blocchi);
end

%% 2. Uscita audio
riproduci_dal_vivo = ~isempty(which('audioDeviceWriter'));
if riproduci_dal_vivo
    uscita = audioDeviceWriter('SampleRate', FS, 'BufferSize', BLOCCO);
else
    warning(['audioDeviceWriter non disponibile (serve Audio Toolbox): ' ...
        'l''audio verra'' riprodotto alla fine invece che dal vivo.']);
end

%% 3. Apertura della seriale
s = serialport(PORT, BAUD, 'Timeout', 5);
pulizia = onCleanup(@() delete(s));
flush(s);

fprintf('\nPremi btnC sulla Basys 3 per il reset, poi INVIO per partire...\n');
pause;
flush(s);

%% 4. Warm-up: zeri in testa, come in test_fpga.m. Svuotano le linee di
% ritardo dalla coda del brano precedente; l'uscita di questa fase si butta.
fprintf('Warm-up dei filtri (%d campioni a zero)...\n', WARMUP);
warm = zeros(WARMUP, 1, 'int16');
write(s, warm, 'int16');
read(s, numel(warm), 'int16');   % Scartati: convoluzione ancora parziale

%% 5. Ciclo principale: scrivi un blocco, leggi un blocco, riproduci
y_tot    = zeros(n_blocchi * BLOCCO, 1, 'int16');
t_blocco = zeros(n_blocchi, 1);
ritardi    = 0; % Quante volte un blocco ha impiegato piu' del suo tempo audio
n_underrun = 0; % Campioni che la scheda audio non ha ricevuto in tempo

fprintf('In esecuzione: muovi pure gli switch SW0..SW6 e SW15 (bypass).\n\n');
t_inizio = tic;

for k = 1 : n_blocchi
    t0 = tic;

    % --- campioni da mandare ---
    if usa_microfono
        blocco_in = int16(round(ingresso() * 32767));
    else
        idx = (k-1)*BLOCCO + (1:BLOCCO);
        blocco_in = x_int16(idx);
    end

    % --- andata e ritorno attraverso l'FPGA ---
    write(s, blocco_in, 'int16');
    blocco_out = read(s, BLOCCO, 'int16');

    % --- riproduzione immediata ---
    if riproduci_dal_vivo
        n_underrun = n_underrun + uscita(double(blocco_out(:)) / 32768);    end
    y_tot((k-1)*BLOCCO + (1:BLOCCO)) = blocco_out;

    % --- diagnostica di tempo reale ---
    t_blocco(k) = toc(t0);
    if t_blocco(k) > t_audio_blocco
        ritardi = ritardi + 1;   % Il blocco e' costato piu' dell'audio che contiene
    end

    if mod(k, round(FS/BLOCCO)) == 0   % Circa una volta al secondo
        rms_out = sqrt(mean(double(blocco_out).^2)) / 32768;
        fprintf('  t = %5.1f s | blocco %5.1f ms (budget %.1f ms) | livello %5.3f\n', ...
            toc(t_inizio), 1e3*t_blocco(k), 1e3*t_audio_blocco, rms_out);
    end
end

t_totale = toc(t_inizio);

%% 6. Chiusura e statistiche
clear pulizia;
if riproduci_dal_vivo, release(uscita); end
if usa_microfono, release(ingresso); end

durata_audio = n_blocchi * BLOCCO / FS;
fprintf('\n--- Riepilogo ---\n');
fprintf('Audio elaborato:   %.1f s\n', durata_audio);
fprintf('Tempo impiegato:   %.1f s  (fattore %.2fx rispetto al tempo reale)\n', ...
    t_totale, durata_audio / t_totale);
fprintf('Blocco piu'' lento:  %.1f ms (budget %.1f ms)\n', ...
    1e3*max(t_blocco), 1e3*t_audio_blocco);
fprintf('Blocchi fuori budget: %d su %d (%.1f %%)\n', ...
    ritardi, n_blocchi, 100*ritardi/n_blocchi);
if riproduci_dal_vivo
    fprintf('Campioni persi dalla scheda audio: %d\n', n_underrun);
end

if ritardi > 0.05 * n_blocchi
    fprintf(['\nATTENZIONE: troppi blocchi fuori budget, l''ascolto sara'' scattoso.\n' ...
        'Controllare il Latency Timer dell''FTDI (deve essere 1 ms) oppure\n' ...
        'aumentare BLOCCO, che pero'' alza anche la latenza.\n']);
end

if SALVA_WAV
    audiowrite(WAV_OUT, double(y_tot)/32768, FS);
    fprintf('\nUscita salvata in "%s"\n', WAV_OUT);
end

if ~riproduci_dal_vivo
    fprintf('Riproduzione dell''uscita registrata...\n');
    sound(double(y_tot)/32768, FS);
end
