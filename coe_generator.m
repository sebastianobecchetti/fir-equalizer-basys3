%% Generazione dei coefficienti del banco di sottobande (.coe per il FIR Compiler)
%
% Il progetto del banco e' quello visto a lezione: sub_band_filt_design.m,
% usato senza modifiche. Qui si quantizzano i coefficienti che restituisce e
% si scrivono i sette file .coe nel formato che vuole il FIR Compiler.
%
% Deltaf = F(1) * tf_ratio, come definito dentro sub_band_filt_design.
% La funzione va chiamata con graph = 1: con graph = 0 non calcola Hf_Low.

clear; clc; close all;

% ===================== PARAMETRI DI PROGETTO =====================
fs        = 48000;                               % frequenza di campionamento [Hz]
F         = [150, 400, 1000, 2500, 6000, 12000]; % bordi fra le sottobande [Hz]
astop     = 70;                                  % attenuazione fuori banda [dB]
tf_ratio  = 0.7;                                 % Deltaf = F(1)*tf_ratio = 105 Hz
COEF_BITS = 18;                                  % larghezza dei coefficienti [bit]
out_dir   = 'coe_files';
% =================================================================

[hn, delay_sample, delay_time] = sub_band_filt_design(F, tf_ratio, astop, fs, 1);

N_TAPS    = size(hn, 1);
n_bands   = size(hn, 2);
FRAC_BITS = COEF_BITS - 1;
scale     = 2^FRAC_BITS;
mid       = (N_TAPS + 1) / 2;

band_names = cell(1, n_bands);
band_names{1} = sprintf('B0: 0 - %d Hz', F(1));
for b = 2:(n_bands - 1)
    band_names{b} = sprintf('B%d: %d - %d Hz', b-1, F(b-1), F(b));
end
band_names{n_bands} = sprintf('B%d: %d - %d Hz', n_bands-1, F(end), fs/2);

[~, ~] = mkdir(out_dir);

% quantizzazione a COEF_BITS interi con segno
h_int = round(hn * scale);
h_q   = h_int / scale;

save(fullfile(out_dir, 'filter_bank_ref.mat'), ...
    'fs', 'F', 'astop', 'tf_ratio', 'N_TAPS', 'COEF_BITS', 'FRAC_BITS', ...
    'h_int', 'h_q', 'band_names', 'delay_sample', 'delay_time');

fprintf('\n%-10s %-18s %-12s %-14s\n', 'File', 'Banda [Hz]', 'Max |int|', 'Bit effettivi');
for b = 1:n_bands
    fname = fullfile(out_dir, sprintf('band%d.coe', b-1));
    fid = fopen(fname, 'w');
    fprintf(fid, '; Band %d (%s) | fs=%d Hz | N=%d | Signed %d-bit (Q1.%d)\n', ...
        b-1, band_names{b}, fs, N_TAPS, COEF_BITS, FRAC_BITS);
    fprintf(fid, 'radix=10;\n');
    fprintf(fid, 'coefdata=\n');
    fprintf(fid, '%d,\n', h_int(1:end-1, b));
    fprintf(fid, '%d;\n', h_int(end, b));
    fclose(fid);

    peak_int = max(abs(h_int(:, b)));
    fprintf('%-10s %-18s %-12d %.1f / %d bit\n', sprintf('band%d.coe', b-1), ...
        band_names{b}, peak_int, log2(peak_int) + 1, COEF_BITS);
end

fprintf('\nTap per filtro: %d\n', N_TAPS);
fprintf('Ritardo del banco: %d campioni (%.2f ms)\n', delay_sample, 1000 * delay_time);
