function [hn, delay_sample, delay_time] = sub_band_filt_design(F, tf_ratio, astop, fs, graph)
%SUB_BAND_FILT_DESIGN provide sub-band filter design 
%sub-bands filters respecting complementary of frequency responses and
%impulse responses
%   
%Input Parameters:
%
%   F            = vector of sub-band edges es: [3000, 6000, 9000, 12000]
%   tf_ratio     = ratio of transition bandwidth with respect first filter bandpass (from 0 to 1)
%   astop        = stop-band attenuation of all filters
%   fs           = sampling frequency
%   graph        = graph visualization flag
%
%Output Parameters:
%   hn           = matrix containing the sub-band filter inpulse response (one column per filter)
%   delay_sample = delay of each filter of filter-bank (number of samples)
%   delay_time   = delay of each filter of filter-bank (time - s)
%   


% parameters

F
Fs = fs;
Deltaf = F(1) * tf_ratio;
n_sub_bands = length(F) + 1
filt_orders = zeros(1, n_sub_bands);

% find dstop
%
% please remember: Astop = -20log10(dstop)

dstop = 10^(-astop / 20)

% Frequency edges calculation

F_EDGE = zeros(4, n_sub_bands); % one column per filter

F_EDGE(1, 1) = F(1) - (Deltaf / 2);
F_EDGE(2, 1) = F(1) + (Deltaf / 2);

for c = 2: (n_sub_bands - 1)
    F_EDGE(1, c) = F(c-1) - (Deltaf / 2);
    F_EDGE(2, c) = F(c-1) + (Deltaf / 2);
    F_EDGE(3, c) = F(c) - (Deltaf / 2);
    F_EDGE(4, c) = F(c) + (Deltaf / 2);
end

F_EDGE(1, n_sub_bands) = F(n_sub_bands-1) - (Deltaf / 2);
F_EDGE(2, n_sub_bands) = F(n_sub_bands-1) + (Deltaf / 2);

F_EDGE

% Low Pass Filter Design

[n,Wn,bta,filtype] = kaiserord([F_EDGE(1, 1) F_EDGE(2, 1)], [1 0], [dstop dstop], Fs);
n_low = n;
n_low = 2 * ceil(n_low/2); % make Filter Order even
filt_orders(1) = n_low;

hn_low = fir1(n_low, Wn, filtype, kaiser(n_low+1,bta), 'noscale');

Nfft = 2^(ceil(log2(n_low+1)) + 4)

if graph == 1
    figure
    [Hf_Low,Faxe] = freqz(hn_low, 1, Nfft, Fs);
    plot(Faxe, 20*log10(abs(Hf_Low)))
    axis([0, Fs/2, -(astop + 30), +10])
    grid
    title('Low Pass Filter Frequency Response (Hz)')   
    ylabel('magnitude (dB)')
    xlabel('Frequency (Hz)')
end

hn = zeros(n_low + 1, n_sub_bands);
Hf = zeros(Nfft, n_sub_bands);
hn(:, 1) = hn_low;
Hf(:, 1) = Hf_Low;

% Pass-Band Filters Design
for c = 2: (n_sub_bands - 1)
    F_EDGE_ROW = F_EDGE(:, c)';
    [n,Wn,bta,filtype] = kaiserord(F_EDGE_ROW, [0 1 0], [dstop dstop dstop], Fs);
    n_mid = n;
    n_mid = 2 * ceil(n_mid/2); % make Filter Order even
    filt_orders(c) = n_mid;

    hn_mid = fir1(n_mid, Wn, filtype, kaiser(n_mid+1,bta), 'noscale');
    hn(:, c) = hn_mid;
    [Hf_Mid,Faxe] = freqz(hn_mid, 1, Nfft, Fs);
    Hf(:, c) = Hf_Mid;
    
    if graph == 1 
        figure
        plot(Faxe, 20*log10(abs(Hf_Mid)))
        axis([0, Fs/2, -(astop + 30), +10])
        grid
        title(['PassBand #', num2str(c-1),' Filter Frequency Response (Hz)'])   
        ylabel('magnitude (dB)')
        xlabel('Frequency (Hz)')
    end   
end

% High-Band Filter Design

[n,Wn,bta,filtype] = kaiserord([F_EDGE(1, n_sub_bands) F_EDGE(2, n_sub_bands)], [0 1], [dstop dstop], Fs);
n_high = n;
n_high = 2 * ceil(n_high/2); % make Filter Order even
filt_orders(n_sub_bands) = n_high;

hn_high = fir1(n_high, Wn, filtype, kaiser(n_high+1,bta), 'noscale');
hn(:, n_sub_bands) = hn_high;
[Hf_High,Faxe] = freqz(hn_high, 1, Nfft, Fs);
Hf(:, n_sub_bands) = Hf_High;

if graph == 1 
    figure
    plot(Faxe, 20*log10(abs(Hf_High)))
    axis([0, Fs/2, -(astop + 30), +10])
    grid
    title('HighPass Filter Frequency Response (Hz)')   
    ylabel('magnitude (dB)')
    xlabel('Frequency (Hz)')
end

if graph == 1 
    figure
    plot(Faxe, 20*log10(abs(Hf(:, 1))))
    axis([0, Fs/2, -(astop + 30), +10])
    hold on
    grid
    title('Filter Bank Overall Frequency Response (Hz)')   
    ylabel('magnitude (dB)')
    xlabel('Frequency (Hz)')
    for c = 2: n_sub_bands
        plot(Faxe, 20*log10(abs(Hf(:, c))))
    end

    % somma di tutte le bande: se le tre condizioni di complementarita' sono
    % rispettate questa curva e' piatta a 0 dB
    plot(Faxe, 20*log10(abs(sum(Hf, 2))), 'k--', 'LineWidth', 1.6)

    % soglia di banda d'arresto richiesta
    yline(-astop, ':r', 'HandleVisibility', 'off')

    % asse logaritmico: su scala lineare gli incroci sotto il kilohertz
    % finiscono schiacciati sul bordo sinistro e non si vedono
    set(gca, 'XScale', 'log')
    xlim([20, Fs/2])
    ylim([-(astop + 30), +10])
    xticks([20 50 100 F Fs/2])

    band_labels = cell(1, n_sub_bands);
    band_labels{1} = sprintf('B0: 0 - %g Hz', F(1));
    for c = 2: (n_sub_bands - 1)
        band_labels{c} = sprintf('B%d: %g - %g Hz', c-1, F(c-1), F(c));
    end
    band_labels{n_sub_bands} = sprintf('B%d: %g - %g Hz', n_sub_bands-1, F(end), Fs/2);
    legend([band_labels, {'Somma tutte le bande'}], 'Location', 'southwest')

    hold off
end

% The order has to be the same for all filters: It's OK!!!
filt_orders

delay_sample = filt_orders(1)/2;
delay_time = delay_sample * (1/Fs);


end

