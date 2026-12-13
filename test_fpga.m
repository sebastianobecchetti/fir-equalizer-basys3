%% Elaborazione file WAV su FPGA Basys 3 (7 bande FIR, 48 kHz @ 2 Mbaud)
clear; clc; close all;

% ===================== PARAMETRI UTENTE =====================
FPGA_SW      = [1, 1, 1, 1, 1, 1, 1];   % switch impostati sulla Basys 3
PORT         = 'COM8';                  % porta seriale della scheda
BAUD         = 2000000;                 % coincide con BAUD_RATE in top_audio_fpga.vhd
CHUNK_SIZE   = 4126;                    % campioni per blocco
WAV_IN       = 'Hiromi, Anthony Jackson, Simon Phillips - Dreamer.wav';
MAX_SEC      = [25, 35];                % intervallo del file da inviare [s]
FS_FPGA      = 48000;                   % frequenza di campionamento della scheda [Hz]
OUT_DIR      = 'sweep';
SHOW_FIGURES = true;
PLAY_AUDIO   = true;                    % true = riproduce l'uscita della scheda a fine trasferimento
% ============================================================

BASE_NAME = sprintf('%d', FPGA_SW);
WAV_OUT   = fullfile(OUT_DIR, [BASE_NAME '.wav']);
FIG_OUT   = fullfile(OUT_DIR, [BASE_NAME '.png']);

% Coefficienti e parametri del banco presi da dove li ha scritti coe_generator:
% sono gli stessi che finiscono nei .coe e quindi dentro l'FPGA.
ref     = load(fullfile('coe_files', 'filter_bank_ref.mat'));
N_TAPS  = ref.N_TAPS;
cut_khz = ref.F / 1000;

% 1. Lettura del file WAV
[x_raw, fs_in] = audioread(WAV_IN);
x_mono = mean(x_raw, 2);
if fs_in ~= FS_FPGA
    x_mono = resample(x_mono, FS_FPGA, fs_in);
end
x_mono  = x_mono(round(MAX_SEC(1) * FS_FPGA) + 1 : round(MAX_SEC(2) * FS_FPGA));
x_int16 = int16(round(x_mono * 32767));
x_padded = [zeros(N_TAPS, 1, 'int16'); x_int16];  % 2. N zeri in testa al segnale

fprintf('File pronto: "%s" | %.2f s (%d campioni @ %d Hz)\n', ...
        WAV_IN, numel(x_padded) / FS_FPGA, numel(x_padded), FS_FPGA);
fprintf('Switch: SW0-SW6 = [%s]\n', num2str(FPGA_SW));
fprintf('Premi btnC sulla Basys 3, poi premi INVIO su MATLAB...\n');
pause;

% 2. Trasferimento sulla seriale, con chiusura automatica della porta
s = serialport(PORT, BAUD, 'Timeout', 15);
cleanupObj = onCleanup(@() delete(s));
flush(s);
fprintf('Invio e ricezione via UART @ %d baud...\n', BAUD);
tic;
y_int16 = stream_fpga(s, x_padded, CHUNK_SIZE);
fprintf('Trasferimento completato in %.2f s.\n', toc);
clear cleanupObj;

% 3. Ingresso con gli zeri in testa e uscita dalla scheda
x_in = double(x_padded) / 32768;
y    = double(y_int16)  / 32768;

% 4. Azzeramento dei primi N campioni dell'uscita
y(1:N_TAPS) = 0;

t = (0 : numel(x_in) - 1).' / FS_FPGA;

[~, ~] = mkdir(OUT_DIR);
audiowrite(WAV_OUT, y, FS_FPGA);
fprintf('Audio filtrato salvato in: "%s"\n', WAV_OUT);
if PLAY_AUDIO
    sound(y, FS_FPGA);
end

% 5. Uscita attesa: convoluzione con la somma delle bande abilitate dagli switch
h_sel = sum(ref.h_q(:, FPGA_SW == 1), 2);
y_th  = conv(x_in, h_sel);
y_th  = y_th(1 : numel(x_in));

% 6. Ricerca dell'indice del picco nei due segnali e differenza delle ascisse,
%    che da' il ritardo in campioni
[~, idx_x] = max(abs(x_in));
[~, idx_y] = max(abs(y));
ritardo = idx_y - idx_x;

fprintf('Indice del picco in x_in: %d\n', idx_x);
fprintf('Indice del picco in y:    %d\n', idx_y);
fprintf('Ritardo teorico: %d campioni = %.2f ms\n', ...
        (N_TAPS - 1)/2, 1000 * ((N_TAPS - 1)/2) / FS_FPGA);
fprintf('Ritardo pratico: %d campioni = %.2f ms\n', ...
        ritardo, 1000 * (t(idx_y) - t(idx_x)));

% 7. Figure: la prima con l'uscita attesa, la seconda con quella misurata.
%    Restano nella stessa finestra come schede selezionabili col mouse.
if SHOW_FIGURES
    plot_analysis('Atteso', x_in, y_th, t, FS_FPGA, cut_khz, FPGA_SW, ...
                  WAV_IN, 'Uscita attesa dalla convoluzione');
    fig = plot_analysis('Misurato', x_in, y, t, FS_FPGA, cut_khz, FPGA_SW, ...
                  WAV_IN, sprintf('Uscita FPGA — "%s"', WAV_OUT));
    saveas(fig, FIG_OUT);
    fprintf('Figura salvata in: "%s"\n', FIG_OUT);
end

% ---------------------------------------------------------------------------

function fig = plot_analysis(name, x, y, t, fs, cut_khz, sw, ttl_in, ttl_out)
    fig = figure('Name', name, 'Color', 'w', 'WindowStyle', 'docked');

    ax_in = subplot(4, 1, 1);
    plot(t, x, 'Color', [0.45 0.45 0.45]);
    grid on; xlim([0, t(end)]); ylim([-1.05, 1.05]);
    ylabel('Ampiezza');
    title(sprintf('Ingresso WAV — "%s"', ttl_in), 'Interpreter', 'none');

    ax_out = subplot(4, 1, 2);
    plot(t, y, 'Color', [0.00 0.45 0.74]);
    grid on; xlim([0, t(end)]); ylim([-1.05, 1.05]);
    xlabel('Tempo [s]'); ylabel('Ampiezza');
    title(sprintf('%s (SW: %s)', ttl_out, num2str(sw)), 'Interpreter', 'none');
    linkaxes([ax_in, ax_out], 'xy');

    win_len = 1024;
    nover   = 768;
    nfft    = 2048;
    sigs    = {x, y};
    titles  = {'Spettrogramma ingresso', ['Spettrogramma ' lower(name)]};
    for p = 1:2
        subplot(4, 1, 2 + p);
        spectrogram(sigs{p}, hann(win_len), nover, nfft, fs, 'yaxis');
        colormap jet;
        hold on;
        for c = cut_khz
            yline(c, '--w', 'LineWidth', 0.8);
        end
        hold off;
        title(titles{p});
    end
    xlabel('Tempo [s]');
end

function y = stream_fpga(s, x, chunk)
    N = numel(x);
    y = zeros(N, 1, 'int16');
    next_pct = 10;
    for k = 1:chunk:N
        idx = k : min(k + chunk - 1, N);
        write(s, x(idx), 'int16');
        y(idx) = read(s, numel(idx), 'int16');

        pct = floor(100 * idx(end) / N);
        if pct >= next_pct
            fprintf('  Avanzamento: %d%%\n', next_pct);
            next_pct = next_pct + 10;
        end
    end
end
