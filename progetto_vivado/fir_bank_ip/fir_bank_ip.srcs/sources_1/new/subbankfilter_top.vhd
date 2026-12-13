library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity subbank_filter_top is
    port (
        clk        : in  std_logic;
        btnC       : in  std_logic;
        RsRx       : in  std_logic;
        RsTx       : out std_logic;
        sw         : in  std_logic_vector(7 downto 0);
        sw_bypass  : in  std_logic;
        led        : out std_logic_vector(7 downto 0);
        led_bypass : out std_logic
    );
end entity;

architecture Behavioral of subbank_filter_top is
    constant FRAC_BITS : integer := 17;

    constant W_FIR : integer := 40;

    constant ACC_WIDTH : integer := W_FIR + 4;

    constant TXF_LOG2  : integer := 8;
    constant TXF_DEPTH : integer := 2**TXF_LOG2;

    component clk_wiz_0
        port (
            clk_out1 : out std_logic;
            reset    : in  std_logic;
            locked   : out std_logic;
            clk_in1  : in  std_logic
        );
    end component;

    component fir_band0
        port (
            aclk               : in  std_logic;
            aresetn            : in  std_logic;
            s_axis_data_tvalid : in  std_logic;
            s_axis_data_tready : out std_logic;
            s_axis_data_tdata  : in  std_logic_vector(15 downto 0);
            m_axis_data_tvalid : out std_logic;
            m_axis_data_tdata  : out std_logic_vector(W_FIR - 1 downto 0)
        );
    end component;

    component fir_band1
        port (
            aclk               : in  std_logic;
            aresetn            : in  std_logic;
            s_axis_data_tvalid : in  std_logic;
            s_axis_data_tready : out std_logic;
            s_axis_data_tdata  : in  std_logic_vector(15 downto 0);
            m_axis_data_tvalid : out std_logic;
            m_axis_data_tdata  : out std_logic_vector(W_FIR - 1 downto 0)
        );
    end component;

    component fir_band2
        port (
            aclk               : in  std_logic;
            aresetn            : in  std_logic;
            s_axis_data_tvalid : in  std_logic;
            s_axis_data_tready : out std_logic;
            s_axis_data_tdata  : in  std_logic_vector(15 downto 0);
            m_axis_data_tvalid : out std_logic;
            m_axis_data_tdata  : out std_logic_vector(W_FIR - 1 downto 0)
        );
    end component;

    component fir_band3
        port (
            aclk               : in  std_logic;
            aresetn            : in  std_logic;
            s_axis_data_tvalid : in  std_logic;
            s_axis_data_tready : out std_logic;
            s_axis_data_tdata  : in  std_logic_vector(15 downto 0);
            m_axis_data_tvalid : out std_logic;
            m_axis_data_tdata  : out std_logic_vector(W_FIR - 1 downto 0)
        );
    end component;

    component fir_band4
        port (
            aclk               : in  std_logic;
            aresetn            : in  std_logic;
            s_axis_data_tvalid : in  std_logic;
            s_axis_data_tready : out std_logic;
            s_axis_data_tdata  : in  std_logic_vector(15 downto 0);
            m_axis_data_tvalid : out std_logic;
            m_axis_data_tdata  : out std_logic_vector(W_FIR - 1 downto 0)
        );
    end component;

    component fir_band5
        port (
            aclk               : in  std_logic;
            aresetn            : in  std_logic;
            s_axis_data_tvalid : in  std_logic;
            s_axis_data_tready : out std_logic;
            s_axis_data_tdata  : in  std_logic_vector(15 downto 0);
            m_axis_data_tvalid : out std_logic;
            m_axis_data_tdata  : out std_logic_vector(W_FIR - 1 downto 0)
        );
    end component;

    component fir_band6
        port (
            aclk               : in  std_logic;
            aresetn            : in  std_logic;
            s_axis_data_tvalid : in  std_logic;
            s_axis_data_tready : out std_logic;
            s_axis_data_tdata  : in  std_logic_vector(15 downto 0);
            m_axis_data_tvalid : out std_logic;
            m_axis_data_tdata  : out std_logic_vector(W_FIR - 1 downto 0)
        );
    end component;

    signal clk_sys     : std_logic;
    signal clk_locked  : std_logic;

    signal rst_async   : std_logic;
    signal rst_s1, rst : std_logic := '1';
    signal aresetn     : std_logic;

    signal sw_s1,  sw_sync  : std_logic_vector(7 downto 0) := (others => '0');
    signal swb_s1, swb_sync : std_logic := '0';

    signal rx_byte     : std_logic_vector(7 downto 0);
    signal rx_valid    : std_logic;
    signal tx_byte     : std_logic_vector(7 downto 0) := (others => '0');
    signal tx_start    : std_logic := '0';
    signal tx_busy     : std_logic;

    signal rx_hi_flag  : std_logic := '0';
    signal rx_lsb      : std_logic_vector(7 downto 0) := (others => '0');
    signal sample_in   : std_logic_vector(15 downto 0) := (others => '0');
    signal sample_vld  : std_logic := '0';
    signal byp_hold    : std_logic_vector(15 downto 0) := (others => '0');

    signal fir_out_vld : std_logic_vector(6 downto 0);
    signal fir_out_0   : std_logic_vector(W_FIR - 1 downto 0);
    signal fir_out_1   : std_logic_vector(W_FIR - 1 downto 0);
    signal fir_out_2   : std_logic_vector(W_FIR - 1 downto 0);
    signal fir_out_3   : std_logic_vector(W_FIR - 1 downto 0);
    signal fir_out_4   : std_logic_vector(W_FIR - 1 downto 0);
    signal fir_out_5   : std_logic_vector(W_FIR - 1 downto 0);
    signal fir_out_6   : std_logic_vector(W_FIR - 1 downto 0);

    type txfifo_t is array (0 to TXF_DEPTH - 1) of std_logic_vector(15 downto 0);
    signal txf     : txfifo_t := (others => (others => '0'));
    signal txf_wr  : unsigned(TXF_LOG2 - 1 downto 0) := (others => '0');
    signal txf_rd  : unsigned(TXF_LOG2 - 1 downto 0) := (others => '0');
    signal txf_cnt : unsigned(TXF_LOG2 downto 0)     := (others => '0');

    type tx_fsm_t is (
        S_IDLE,
        S_LSB_REQ, S_LSB_WBUSY, S_LSB_WDONE,
        S_MSB_REQ, S_MSB_WBUSY, S_MSB_WDONE
    );
    signal tx_fsm  : tx_fsm_t := S_IDLE;
    signal tx_word : std_logic_vector(15 downto 0) := (others => '0');

begin

    u_clk_wiz : clk_wiz_0
        port map (
            clk_out1 => clk_sys,
            reset    => btnC,
            locked   => clk_locked,
            clk_in1  => clk
        );

    rst_async <= btnC or (not clk_locked);

    process(clk_sys)
    begin
        if rising_edge(clk_sys) then
            rst_s1 <= rst_async;
            rst    <= rst_s1;
        end if;
    end process;

    aresetn <= not rst;

    process(clk_sys)
    begin
        if rising_edge(clk_sys) then
            sw_s1    <= sw;
            sw_sync  <= sw_s1;
            swb_s1   <= sw_bypass;
            swb_sync <= swb_s1;
        end if;
    end process;

    led        <= sw_sync;
    led_bypass <= swb_sync;

    u_uart : entity work.uart_transceiver
        generic map (
            CLK_FREQ  => 50_000_000,
            BAUD_RATE => 2_000_000
        )
        port map (
            clk      => clk_sys,
            rst      => rst,
            rx       => RsRx,
            tx       => RsTx,
            rx_data  => rx_byte,
            rx_valid => rx_valid,
            tx_data  => tx_byte,
            tx_start => tx_start,
            tx_busy  => tx_busy
        );

    u_fir0 : fir_band0 port map (aclk => clk_sys, aresetn => aresetn, s_axis_data_tvalid => sample_vld, s_axis_data_tready => open, s_axis_data_tdata => sample_in, m_axis_data_tvalid => fir_out_vld(0), m_axis_data_tdata => fir_out_0);
    u_fir1 : fir_band1 port map (aclk => clk_sys, aresetn => aresetn, s_axis_data_tvalid => sample_vld, s_axis_data_tready => open, s_axis_data_tdata => sample_in, m_axis_data_tvalid => fir_out_vld(1), m_axis_data_tdata => fir_out_1);
    u_fir2 : fir_band2 port map (aclk => clk_sys, aresetn => aresetn, s_axis_data_tvalid => sample_vld, s_axis_data_tready => open, s_axis_data_tdata => sample_in, m_axis_data_tvalid => fir_out_vld(2), m_axis_data_tdata => fir_out_2);
    u_fir3 : fir_band3 port map (aclk => clk_sys, aresetn => aresetn, s_axis_data_tvalid => sample_vld, s_axis_data_tready => open, s_axis_data_tdata => sample_in, m_axis_data_tvalid => fir_out_vld(3), m_axis_data_tdata => fir_out_3);
    u_fir4 : fir_band4 port map (aclk => clk_sys, aresetn => aresetn, s_axis_data_tvalid => sample_vld, s_axis_data_tready => open, s_axis_data_tdata => sample_in, m_axis_data_tvalid => fir_out_vld(4), m_axis_data_tdata => fir_out_4);
    u_fir5 : fir_band5 port map (aclk => clk_sys, aresetn => aresetn, s_axis_data_tvalid => sample_vld, s_axis_data_tready => open, s_axis_data_tdata => sample_in, m_axis_data_tvalid => fir_out_vld(5), m_axis_data_tdata => fir_out_5);
    u_fir6 : fir_band6 port map (aclk => clk_sys, aresetn => aresetn, s_axis_data_tvalid => sample_vld, s_axis_data_tready => open, s_axis_data_tdata => sample_in, m_axis_data_tvalid => fir_out_vld(6), m_axis_data_tdata => fir_out_6);

    process(clk_sys)
    begin
        if rising_edge(clk_sys) then
            if rst = '1' then
                rx_hi_flag <= '0';
                rx_lsb     <= (others => '0');
                sample_in  <= (others => '0');
                sample_vld <= '0';
            else
                sample_vld <= '0';
                if rx_valid = '1' then
                    if rx_hi_flag = '0' then
                        rx_lsb     <= rx_byte;
                        rx_hi_flag <= '1';
                    else
                        sample_in  <= rx_byte & rx_lsb;
                        sample_vld <= '1';
                        rx_hi_flag <= '0';
                    end if;
                end if;
            end if;
        end if;
    end process;

    process(clk_sys)
        variable acc        : signed(ACC_WIDTH - 1 downto 0);
        variable y_round    : signed(ACC_WIDTH - 1 downto 0);
        variable y_shifted  : signed(ACC_WIDTH - 1 - FRAC_BITS downto 0);
        variable y_sat      : signed(15 downto 0);
        variable push       : boolean;
        variable pop        : boolean;
        variable new_sample : std_logic_vector(15 downto 0);
    begin
        if rising_edge(clk_sys) then

            if fir_out_vld(0) = '1' then
                assert fir_out_vld = "1111111"
                    report "Le uscite dei 7 filtri NON sono allineate sullo stesso ciclo di clock: "
                         & "fir_out_vld(0) non e' piu' un trigger valido per la somma. "
                         & "Verificare che le 7 IP siano generate con gli stessi parametri, "
                         & "in particolare la stessa inferenza di simmetria dei coefficienti."
                    severity warning;
            end if;

            if rst = '1' then
                tx_fsm  <= S_IDLE;
                tx_start <= '0';
                tx_byte  <= (others => '0');
                tx_word  <= (others => '0');
                txf_wr   <= (others => '0');
                txf_rd   <= (others => '0');
                txf_cnt  <= (others => '0');
            else
                push       := false;
                pop        := false;
                new_sample := (others => '0');

                case tx_fsm is
                    when S_IDLE =>
                        tx_start <= '0';
                        if txf_cnt /= 0 then
                            tx_word <= txf(to_integer(txf_rd));
                            txf_rd  <= txf_rd + 1;
                            pop     := true;
                            tx_fsm  <= S_LSB_REQ;
                        end if;

                    when S_LSB_REQ =>
                        tx_byte  <= tx_word(7 downto 0);
                        tx_start <= '1';
                        tx_fsm   <= S_LSB_WBUSY;

                    when S_LSB_WBUSY =>
                        tx_start <= '0';
                        if tx_busy = '1' then
                            tx_fsm <= S_LSB_WDONE;
                        end if;

                    when S_LSB_WDONE =>
                        if tx_busy = '0' then
                            tx_fsm <= S_MSB_REQ;
                        end if;

                    when S_MSB_REQ =>
                        tx_byte  <= tx_word(15 downto 8);
                        tx_start <= '1';
                        tx_fsm   <= S_MSB_WBUSY;

                    when S_MSB_WBUSY =>
                        tx_start <= '0';
                        if tx_busy = '1' then
                            tx_fsm <= S_MSB_WDONE;
                        end if;

                    when S_MSB_WDONE =>
                        if tx_busy = '0' then
                            tx_fsm <= S_IDLE;
                        end if;
                end case;

                if sample_vld = '1' then
                    byp_hold <= sample_in;
                end if;

                if fir_out_vld(0) = '1' then
                    if swb_sync = '1' then
                        new_sample := byp_hold;
                    else
                        acc := (others => '0');
                        if sw_sync(0) = '1' then acc := acc + resize(signed(fir_out_0), acc'length); end if;
                        if sw_sync(1) = '1' then acc := acc + resize(signed(fir_out_1), acc'length); end if;
                        if sw_sync(2) = '1' then acc := acc + resize(signed(fir_out_2), acc'length); end if;
                        if sw_sync(3) = '1' then acc := acc + resize(signed(fir_out_3), acc'length); end if;
                        if sw_sync(4) = '1' then acc := acc + resize(signed(fir_out_4), acc'length); end if;
                        if sw_sync(5) = '1' then acc := acc + resize(signed(fir_out_5), acc'length); end if;
                        if sw_sync(6) = '1' then acc := acc + resize(signed(fir_out_6), acc'length); end if;

                        y_round   := acc + to_signed(2**(FRAC_BITS - 1), acc'length);
                        y_shifted := y_round(acc'left downto FRAC_BITS);

                        if y_shifted > 32767 then
                            y_sat := to_signed(32767, 16);
                        elsif y_shifted < -32768 then
                            y_sat := to_signed(-32768, 16);
                        else
                            y_sat := resize(y_shifted, 16);
                        end if;

                        new_sample := std_logic_vector(y_sat);
                    end if;
                    push := true;
                end if;

                if push and txf_cnt < TXF_DEPTH then
                    txf(to_integer(txf_wr)) <= new_sample;
                    txf_wr <= txf_wr + 1;
                elsif push then
                    push := false;
                end if;

                if push and not pop then
                    txf_cnt <= txf_cnt + 1;
                elsif pop and not push then
                    txf_cnt <= txf_cnt - 1;
                end if;
            end if;
        end if;
    end process;

end architecture;
