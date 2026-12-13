library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_tx_fsm is
end entity tb_tx_fsm;

architecture sim of tb_tx_fsm is

    constant CLK_PERIOD : time := 20 ns;

    constant TXF_LOG2  : integer := 8;
    constant TXF_DEPTH : integer := 2**TXF_LOG2;

    type tx_fsm_t is (
        S_IDLE,
        S_LSB_REQ, S_LSB_WBUSY, S_LSB_WDONE,
        S_MSB_REQ, S_MSB_WBUSY, S_MSB_WDONE
    );

    signal clk_sys  : std_logic := '0';
    signal rst      : std_logic := '1';
    signal tx_fsm   : tx_fsm_t  := S_IDLE;
    signal tx_start : std_logic := '0';
    signal tx_byte  : std_logic_vector(7 downto 0)  := (others => '0');
    signal tx_busy  : std_logic := '0';
    signal tx_word  : std_logic_vector(15 downto 0) := (others => '0');

    type txfifo_t is array (0 to TXF_DEPTH - 1) of std_logic_vector(15 downto 0);
    signal txf     : txfifo_t := (others => (others => '0'));
    signal txf_wr  : unsigned(TXF_LOG2 - 1 downto 0) := (others => '0');
    signal txf_rd  : unsigned(TXF_LOG2 - 1 downto 0) := (others => '0');
    signal txf_cnt : unsigned(TXF_LOG2 downto 0)     := (others => '0');

    signal sample_in  : std_logic_vector(15 downto 0) := (others => '0');
    signal sample_vld : std_logic := '0';

    type byte_array_t is array (0 to 63) of std_logic_vector(7 downto 0);
    signal sent_bytes : byte_array_t := (others => (others => '0'));
    signal sent_count : integer := 0;

    signal uart_stall : std_logic := '0';

    signal sim_done   : boolean := false;

begin

    p_clk : process
    begin
        while not sim_done loop
            clk_sys <= '0';
            wait for CLK_PERIOD / 2;
            clk_sys <= '1';
            wait for CLK_PERIOD / 2;
        end loop;
        wait;
    end process;

    p_tx_fsm : process(clk_sys)
        variable push       : boolean;
        variable pop        : boolean;
        variable new_sample : std_logic_vector(15 downto 0);
    begin
        if rising_edge(clk_sys) then
            if rst = '1' then
                tx_fsm   <= S_IDLE;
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
                    new_sample := sample_in;
                    push       := true;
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

    p_uart_mock : process(clk_sys)
        variable busy_cnt : integer := 0;
    begin
        if rising_edge(clk_sys) then
            if rst = '1' then
                tx_busy  <= '0';
                busy_cnt := 0;
            elsif uart_stall = '1' then
                tx_busy <= '1';
            else
                if tx_busy = '0' then
                    if tx_start = '1' then
                        tx_busy  <= '1';
                        busy_cnt := 3;
                        if sent_count < 64 then
                            sent_bytes(sent_count) <= tx_byte;
                            sent_count <= sent_count + 1;
                        end if;
                    end if;
                else
                    if busy_cnt = 0 then
                        tx_busy <= '0';
                    else
                        busy_cnt := busy_cnt - 1;
                    end if;
                end if;
            end if;
        end if;
    end process;

    p_stim : process
        variable errori : integer := 0;
        variable atteso : std_logic_vector(15 downto 0);

        procedure push_sample (constant valore : in std_logic_vector(15 downto 0)) is
        begin
            sample_in  <= valore;
            sample_vld <= '1';
            wait until rising_edge(clk_sys);
            sample_vld <= '0';
        end procedure;

        procedure check_byte (
            constant indice  : in integer;
            constant atteso  : in std_logic_vector(7 downto 0);
            constant etichetta : in string
        ) is
        begin
            if sent_bytes(indice) /= atteso then
                report "ERRORE " & etichetta & ": byte " & integer'image(indice) &
                       " errato" severity error;
                errori := errori + 1;
            end if;
        end procedure;
    begin
        rst <= '1';
        wait for 3 * CLK_PERIOD;
        wait until rising_edge(clk_sys);
        rst <= '0';

        wait until rising_edge(clk_sys);
        push_sample(x"ABCD");

        wait until sent_count = 2;
        wait until tx_fsm = S_IDLE;
        wait until rising_edge(clk_sys);

        check_byte(0, x"CD", "Test 1 (LSB)");
        check_byte(1, x"AB", "Test 1 (MSB)");
        assert txf_cnt = 0
            report "ERRORE Test 1: la coda non si e' svuotata" severity error;
        report "Test 1 (invio singolo) completato" severity note;

        push_sample(x"1234");
        wait until tx_fsm = S_LSB_WDONE;
        push_sample(x"5678");

        wait until sent_count = 6;
        wait until tx_fsm = S_IDLE;
        wait until rising_edge(clk_sys);

        check_byte(2, x"34", "Test 2 (1o LSB)");
        check_byte(3, x"12", "Test 2 (1o MSB)");
        check_byte(4, x"78", "Test 2 (2o LSB)");
        check_byte(5, x"56", "Test 2 (2o MSB)");
        assert txf_cnt = 0
            report "ERRORE Test 2: la coda non si e' svuotata" severity error;
        report "Test 2 (due campioni consecutivi) completato" severity note;

        for k in 0 to 15 loop
            atteso := std_logic_vector(to_unsigned(16#1000# + k, 16));
            push_sample(atteso);
        end loop;

        wait until sent_count = 6 + 32;
        wait until tx_fsm = S_IDLE;
        wait until rising_edge(clk_sys);

        for k in 0 to 15 loop
            atteso := std_logic_vector(to_unsigned(16#1000# + k, 16));
            check_byte(6 + 2*k, atteso(7 downto 0),
                       "Test 3 (LSB " & integer'image(k) & ")");
            check_byte(7 + 2*k, atteso(15 downto 8),
                       "Test 3 (MSB " & integer'image(k) & ")");
        end loop;
        assert txf_cnt = 0
            report "ERRORE Test 3: la coda non si e' svuotata" severity error;
        report "Test 3 (raffica di 16 campioni) completato" severity note;

        uart_stall <= '1';
        wait until rising_edge(clk_sys);

        for k in 0 to TXF_DEPTH + 9 loop
            atteso := std_logic_vector(to_unsigned(k, 16));
            push_sample(atteso);
        end loop;

        wait until rising_edge(clk_sys);
        assert txf_cnt = TXF_DEPTH
            report "ERRORE Test 4: txf_cnt non e' saturato a " &
                   integer'image(TXF_DEPTH) severity error;
        assert txf_wr = txf_rd
            report "ERRORE Test 4: indici incoerenti a coda piena" severity error;
        report "Test 4 (coda piena) completato" severity note;

        uart_stall <= '0';

        wait until tx_fsm = S_LSB_WDONE;
        rst <= '1';
        wait until rising_edge(clk_sys);
        wait for 1 ns;

        assert tx_fsm  = S_IDLE report "ERRORE Test 5: FSM non tornata in S_IDLE" severity error;
        assert tx_start = '0'   report "ERRORE Test 5: tx_start non azzerato"     severity error;
        assert tx_byte = x"00"  report "ERRORE Test 5: tx_byte non azzerato"      severity error;
        assert txf_cnt = 0      report "ERRORE Test 5: coda non azzerata"         severity error;
        assert txf_wr  = 0      report "ERRORE Test 5: txf_wr non azzerato"       severity error;
        assert txf_rd  = 0      report "ERRORE Test 5: txf_rd non azzerato"       severity error;
        report "Test 5 (reset a meta' trasmissione) completato" severity note;

        wait until rising_edge(clk_sys);
        rst <= '0';
        wait for 3 * CLK_PERIOD;

        if errori = 0 then
            report "TUTTI I TEST SUPERATI!" severity note;
        else
            report "TEST FALLITI: " & integer'image(errori) & " byte errati"
                severity error;
        end if;

        sim_done <= true;
        wait;
    end process;

end architecture sim;
