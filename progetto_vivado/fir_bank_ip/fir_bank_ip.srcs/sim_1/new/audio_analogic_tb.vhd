library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use IEEE.MATH_REAL.ALL;

entity audio_analogic_tb is
end entity;

architecture sim of audio_analogic_tb is
    constant CLK_PERIOD : time := 10 ns;
    constant BIT_PERIOD : time := 500 ns;
    constant FS_HZ      : real := 48000.0;

    constant BYPASS_SAMPLES   : integer := 40;
    constant WARMUP_SAMPLES   : integer := 1978;
    constant SAMPLES_PER_STEP : integer := 120;

    signal clk        : std_logic := '0';
    signal btnC       : std_logic := '1';
    signal RsRx       : std_logic := '1';
    signal RsTx       : std_logic;
    signal sw         : std_logic_vector(7 downto 0) := (others => '0');
    signal sw_bypass  : std_logic := '0';
    signal led        : std_logic_vector(7 downto 0);
    signal led_bypass : std_logic;

    signal wave_input  : signed(15 downto 0) := (others => '0');
    signal wave_output : signed(15 downto 0) := (others => '0');
    signal step_idx    : integer := -2;

    signal sim_done : boolean := false;

    function gen_multitone_sample (n : integer) return signed is
        variable t    : real;
        variable acc  : real;
        variable ival : integer;
    begin
        t := real(n) / FS_HZ;
        acc := 3500.0
             + 3500.0 * sin(MATH_2_PI *   250.0 * t)
             + 3500.0 * sin(MATH_2_PI *   700.0 * t)
             + 3500.0 * sin(MATH_2_PI *  1600.0 * t)
             + 3500.0 * sin(MATH_2_PI *  4000.0 * t)
             + 3500.0 * sin(MATH_2_PI *  9000.0 * t)
             + 3500.0 * sin(MATH_2_PI * 18000.0 * t);

        ival := integer(round(acc));
        if ival > 32767 then
            ival := 32767;
        elsif ival < -32768 then
            ival := -32768;
        end if;
        return to_signed(ival, 16);
    end function;

    procedure send_uart_byte (
        signal rx_line : out std_logic;
        constant data  : in  std_logic_vector(7 downto 0)
    ) is
    begin
        rx_line <= '0';
        wait for BIT_PERIOD;
        for i in 0 to 7 loop
            rx_line <= data(i);
            wait for BIT_PERIOD;
        end loop;
        rx_line <= '1';
        wait for BIT_PERIOD;
    end procedure;

    procedure send_sample_16 (
        signal rx_line : out std_logic;
        signal in_wave : out signed(15 downto 0);
        constant samp  : in  signed(15 downto 0)
    ) is
        variable slv : std_logic_vector(15 downto 0);
    begin
        slv     := std_logic_vector(samp);
        in_wave <= samp;
        send_uart_byte(rx_line, slv(7 downto 0));
        send_uart_byte(rx_line, slv(15 downto 8));
    end procedure;

    procedure run_step (
        signal rx_line    : out std_logic;
        signal in_wave    : out signed(15 downto 0);
        signal idx_sig    : out integer;
        variable n_sample : inout integer;
        constant idx      : in integer;
        constant n_samples : in integer := SAMPLES_PER_STEP
    ) is
        variable x_val : signed(15 downto 0);
    begin
        idx_sig <= idx;
        for s in 0 to n_samples - 1 loop
            x_val := gen_multitone_sample(n_sample);
            send_sample_16(rx_line, in_wave, x_val);
            n_sample := n_sample + 1;
        end loop;
    end procedure;

begin

    p_clk : process
    begin
        while not sim_done loop
            clk <= '0';
            wait for CLK_PERIOD / 2;
            clk <= '1';
            wait for CLK_PERIOD / 2;
        end loop;
        wait;
    end process;

    uut : entity work.subbank_filter_top
        port map (
            clk        => clk,
            btnC       => btnC,
            RsRx       => RsRx,
            RsTx       => RsTx,
            sw         => sw,
            sw_bypass  => sw_bypass,
            led        => led,
            led_bypass => led_bypass
        );

    uart_rx_monitor : process
        variable byte_buf : std_logic_vector(7 downto 0);
        variable lsb_hold : std_logic_vector(7 downto 0) := (others => '0');
        variable high_flg : boolean := false;
    begin
        if btnC = '1' then
            high_flg := false;
            wait until btnC = '0';
        end if;

        wait until RsTx = '0';
        wait for BIT_PERIOD / 2;

        if RsTx = '0' then
            for i in 0 to 7 loop
                wait for BIT_PERIOD;
                byte_buf(i) := RsTx;
            end loop;
            wait for BIT_PERIOD;

            if not high_flg then
                lsb_hold := byte_buf;
                high_flg := true;
            else
                wave_output <= signed(byte_buf & lsb_hold);
                high_flg    := false;
            end if;
        end if;
    end process;

    stim_proc : process
        variable n_sample : integer := 0;
        variable x_val    : signed(15 downto 0);

        type maschere_t is array (1 to 7) of std_logic_vector(7 downto 0);
        constant MASCHERE : maschere_t := (
            "00111111",
            "00011111",
            "00001111",
            "00000111",
            "00000011",
            "00000001",
            "00000000");
    begin
        step_idx  <= -2;
        btnC      <= '1';
        sw        <= (others => '0');
        sw_bypass <= '0';
        wait for 200 ns;
        btnC      <= '0';
        wait for 20 us;

        sw_bypass <= '1';
        run_step(RsRx, wave_input, step_idx, n_sample, 0, BYPASS_SAMPLES);
        sw_bypass <= '0';
        wait for 5 us;

        step_idx <= -1;
        sw       <= "01111111";
        for w in 0 to WARMUP_SAMPLES - 1 loop
            x_val := gen_multitone_sample(n_sample);
            send_sample_16(RsRx, wave_input, x_val);
            n_sample := n_sample + 1;
        end loop;

        for k in 1 to 7 loop
            sw <= MASCHERE(k);
            run_step(RsRx, wave_input, step_idx, n_sample, k);
        end loop;

        wait for 50 us;
        report "Sequenza completata: bypass, warm-up a bande accese e 7 spegnimenti."
            severity note;
        sim_done <= true;
        wait;
    end process;

end architecture;
