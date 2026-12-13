library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity uart_transceiver is
    generic (
        CLK_FREQ  : integer := 50_000_000;
        BAUD_RATE : integer := 2_000_000
    );
    port (
        clk      : in  std_logic;
        rst      : in  std_logic;
        rx       : in  std_logic;
        tx       : out std_logic;
        rx_data  : out std_logic_vector(7 downto 0);
        rx_valid : out std_logic;
        tx_data  : in  std_logic_vector(7 downto 0);
        tx_start : in  std_logic;
        tx_busy  : out std_logic
    );
end entity;

architecture rtl of uart_transceiver is
    constant CLKS_PER_BIT : integer := CLK_FREQ / BAUD_RATE;

    type rx_state_t is (RX_IDLE, RX_START, RX_DATA_ST, RX_STOP);
    signal rx_state   : rx_state_t := RX_IDLE;
    signal rx_s1      : std_logic := '1';
    signal rx_s2      : std_logic := '1';
    signal rx_cnt     : integer range 0 to CLKS_PER_BIT - 1 := 0;
    signal rx_bit_idx : integer range 0 to 7 := 0;
    signal rx_shift   : std_logic_vector(7 downto 0) := (others => '0');

    type tx_state_t is (TX_IDLE, TX_START_ST, TX_DATA_ST, TX_STOP);
    signal tx_state   : tx_state_t := TX_IDLE;
    signal tx_cnt     : integer range 0 to CLKS_PER_BIT - 1 := 0;
    signal tx_bit_idx : integer range 0 to 7 := 0;
    signal tx_shift   : std_logic_vector(7 downto 0) := (others => '0');
begin

    tx_busy <= '0' when tx_state = TX_IDLE else '1';

    process(clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                rx_s1      <= '1';
                rx_s2      <= '1';
                rx_state   <= RX_IDLE;
                rx_cnt     <= 0;
                rx_bit_idx <= 0;
                rx_valid   <= '0';
                rx_data    <= (others => '0');
            else
                rx_s1    <= rx;
                rx_s2    <= rx_s1;
                rx_valid <= '0';

                case rx_state is
                    when RX_IDLE =>
                        if rx_s2 = '0' then
                            rx_cnt   <= 0;
                            rx_state <= RX_START;
                        end if;

                    when RX_START =>
                        if rx_cnt = (CLKS_PER_BIT - 1) / 2 then
                            if rx_s2 = '0' then
                                rx_cnt     <= 0;
                                rx_bit_idx <= 0;
                                rx_state   <= RX_DATA_ST;
                            else
                                rx_state   <= RX_IDLE;
                            end if;
                        else
                            rx_cnt <= rx_cnt + 1;
                        end if;

                    when RX_DATA_ST =>
                        if rx_cnt = CLKS_PER_BIT - 1 then
                            rx_cnt               <= 0;
                            rx_shift(rx_bit_idx) <= rx_s2;
                            if rx_bit_idx = 7 then
                                rx_state <= RX_STOP;
                            else
                                rx_bit_idx <= rx_bit_idx + 1;
                            end if;
                        else
                            rx_cnt <= rx_cnt + 1;
                        end if;

                    when RX_STOP =>
                        if rx_cnt = CLKS_PER_BIT - 1 then
                            rx_cnt   <= 0;
                            rx_data  <= rx_shift;
                            rx_valid <= '1';
                            rx_state <= RX_IDLE;
                        else
                            rx_cnt <= rx_cnt + 1;
                        end if;
                end case;
            end if;
        end if;
    end process;

    process(clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                tx_state   <= TX_IDLE;
                tx_cnt     <= 0;
                tx_bit_idx <= 0;
                tx         <= '1';
            else
                case tx_state is
                    when TX_IDLE =>
                        tx <= '1';
                        if tx_start = '1' then
                            tx_shift   <= tx_data;
                            tx_cnt     <= 0;
                            tx_bit_idx <= 0;
                            tx_state   <= TX_START_ST;
                        end if;

                    when TX_START_ST =>
                        tx <= '0';
                        if tx_cnt = CLKS_PER_BIT - 1 then
                            tx_cnt   <= 0;
                            tx_state <= TX_DATA_ST;
                        else
                            tx_cnt <= tx_cnt + 1;
                        end if;

                    when TX_DATA_ST =>
                        tx <= tx_shift(tx_bit_idx);
                        if tx_cnt = CLKS_PER_BIT - 1 then
                            tx_cnt <= 0;
                            if tx_bit_idx = 7 then
                                tx_state <= TX_STOP;
                            else
                                tx_bit_idx <= tx_bit_idx + 1;
                            end if;
                        else
                            tx_cnt <= tx_cnt + 1;
                        end if;

                    when TX_STOP =>
                        tx <= '1';
                        if tx_cnt = CLKS_PER_BIT - 1 then
                            tx_cnt   <= 0;
                            tx_state <= TX_IDLE;
                        else
                            tx_cnt <= tx_cnt + 1;
                        end if;
                end case;
            end if;
        end if;
    end process;

end architecture;
