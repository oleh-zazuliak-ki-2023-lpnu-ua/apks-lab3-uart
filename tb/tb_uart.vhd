-- =============================================================================
-- tb_uart.vhd — самоперевірний тестбенч UART (VHDL-2008)
-- Лабораторна робота №3 (АПКС), варіант 7: UART, VHDL
-- Автор: Зазуляк Олег, група КІ-404
--
-- Сценарії:
--   1) передавач: байти 0x55, 0xA3, 0x00, 0xFF, 'Z', 'O' — побітова перевірка лінії TxD;
--   2) приймач: зовнішній пристрій (процедура uart_send) передає байти
--      на номінальній швидкості, а також з відхиленням швидкості +2 % і -2 %;
--   3) навмисна помилка кадру (стоп-біт = '0') -> очікується rx_frame_err;
--   4) коротка завада 1 мкс на лінії -> приймач має її проігнорувати;
--   5) внутрішня петля TxD -> RxD (loop_en = '1'): передача й прийом "ZO".
-- Результат: "TEST PASSED" або "TEST FAILED" з кількістю помилок.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_uart is
end entity tb_uart;

architecture sim of tb_uart is
    constant CLK_FREQ : positive := 100_000_000;
    constant BAUD     : positive := 115_200;
    constant T_CLK    : time := 10 ns;                        -- 100 МГц
    constant DIV_TX   : positive := (CLK_FREQ + BAUD / 2) / BAUD;  -- 868
    constant T_BIT    : time := DIV_TX * T_CLK;               -- реальна тривалість біта передавача, 8.68 мкс
    constant T_BIT_NOM: time := 1 sec / BAUD;                 -- номінальна тривалість біта, 8.6806 мкс

    signal clk          : std_logic := '0';
    signal rst          : std_logic := '1';
    signal tx_start     : std_logic := '0';
    signal tx_data      : std_logic_vector(7 downto 0) := (others => '0');
    signal tx_busy      : std_logic;
    signal tx_done      : std_logic;
    signal txd          : std_logic;
    signal rxd          : std_logic := '1';
    signal loop_en      : std_logic := '0';
    signal rx_data      : std_logic_vector(7 downto 0);
    signal rx_valid     : std_logic;
    signal rx_frame_err : std_logic;

    signal errors       : natural := 0;
    signal rx_count     : natural := 0;
    signal fe_count     : natural := 0;
    signal sim_done     : boolean := false;
    signal last_rx      : std_logic_vector(7 downto 0) := (others => '0');

    type byte_arr is array (natural range <>) of std_logic_vector(7 downto 0);
    constant TX_BYTES : byte_arr := (x"55", x"A3", x"00", x"FF", x"5A", x"4F");
    constant RX_BYTES : byte_arr := (x"3C", x"81", x"E7", x"18", x"C5");

    function hex(v : std_logic_vector(7 downto 0)) return string is
    begin
        return to_hstring(v);
    end function;

    -- емуляція зовнішнього передавача UART з довільною тривалістю біта
    procedure uart_send(signal line : out std_logic; b : std_logic_vector(7 downto 0);
                        tb : time; stop_val : std_logic := '1') is
    begin
        line <= '0'; wait for tb;                             -- старт-біт
        for i in 0 to 7 loop
            line <= b(i); wait for tb;                        -- дані, LSB першим
        end loop;
        line <= stop_val; wait for tb;                        -- стоп-біт
        line <= '1';
    end procedure;
begin
    clk <= not clk after T_CLK / 2 when not sim_done else '0';

    dut : entity work.uart_top
        generic map (CLK_FREQ => CLK_FREQ, BAUD => BAUD)
        port map (clk => clk, rst => rst, tx_start => tx_start, tx_data => tx_data,
                  tx_busy => tx_busy, tx_done => tx_done, txd => txd,
                  rxd => rxd, loop_en => loop_en, rx_data => rx_data,
                  rx_valid => rx_valid, rx_frame_err => rx_frame_err);

    -- лічильники подій приймача (для підсумку)
    count_p : process (clk)
    begin
        if rising_edge(clk) then
            if rx_valid = '1' then
                rx_count <= rx_count + 1;
                last_rx  <= rx_data;
                report "RX  <- 0x" & hex(rx_data) & "  (rx_valid)";
            end if;
            if rx_frame_err = '1' then
                fe_count <= fe_count + 1;
                report "RX  framing error (rx_frame_err)";
            end if;
        end if;
    end process;

    main : process
        variable got : std_logic_vector(7 downto 0);

        -- запуск передачі одного байта передавачем DUT
        procedure dut_send(b : std_logic_vector(7 downto 0)) is
        begin
            wait until rising_edge(clk);
            tx_data  <= b;
            tx_start <= '1';
            wait until rising_edge(clk);
            tx_start <= '0';
        end procedure;

        -- перевірка прийому: лічильник rx_count має зрости відносно знімка n0
        -- (rx_valid з'являється в середині стоп-біта, тобто ще під час відправки)
        procedure check_rx(n0 : natural; expect : std_logic_vector(7 downto 0); tag : string) is
        begin
            if rx_count <= n0 then
                wait until rx_count > n0 for 15 * T_BIT;
            end if;
            if rx_count /= n0 + 1 then
                report tag & ": FAIL, no rx_valid for 0x" & hex(expect) severity error;
                errors <= errors + 1;
            elsif last_rx /= expect then
                report tag & ": FAIL, expected 0x" & hex(expect) & " got 0x" & hex(last_rx) severity error;
                errors <= errors + 1;
            else
                report tag & ": 0x" & hex(expect) & "  OK";
            end if;
        end procedure;
        variable n0, f0 : natural;
    begin
        -- ---------------- скидання ----------------
        rst <= '1';
        wait for 200 ns;
        wait until rising_edge(clk);
        rst <= '0';
        wait for 1 us;

        -- ---------------- 1) передавач ----------------
        report "=== Test 1: TX, bit-by-bit check of TxD ===";
        for k in TX_BYTES'range loop
            dut_send(TX_BYTES(k));
            wait until txd = '0' for 3 * T_BIT;               -- фронт старт-біта
            if txd /= '0' then
                report "TX: FAIL, no start bit" severity error; errors <= errors + 1;
            end if;
            wait for T_BIT / 2;                               -- середина старт-біта
            if txd /= '0' then
                report "TX: FAIL, start bit not 0" severity error; errors <= errors + 1;
            end if;
            for i in 0 to 7 loop
                wait for T_BIT;
                got(i) := txd;
            end loop;
            wait for T_BIT;                                   -- середина стоп-біта
            if txd /= '1' then
                report "TX: FAIL, stop bit not 1" severity error; errors <= errors + 1;
            end if;
            if got /= TX_BYTES(k) then
                report "TX: FAIL, sent 0x" & hex(TX_BYTES(k)) & " line shows 0x" & hex(got) severity error;
                errors <= errors + 1;
            else
                report "TX  -> 0x" & hex(TX_BYTES(k)) & "  bits on line OK";
            end if;
            wait until tx_busy = '0';
            wait for 2 * T_BIT;
        end loop;

        -- ---------------- 2) приймач ----------------
        report "=== Test 2: RX at nominal baud ===";
        for k in RX_BYTES'range loop
            n0 := rx_count;
            uart_send(rxd, RX_BYTES(k), T_BIT_NOM);
            check_rx(n0, RX_BYTES(k), "RX nominal");
            wait for T_BIT;
        end loop;

        report "=== Test 2b: RX with +2 % and -2 % baud deviation ===";
        for k in RX_BYTES'range loop
            n0 := rx_count;
            uart_send(rxd, RX_BYTES(k), T_BIT_NOM * 100 / 102);  -- швидше на 2 %
            check_rx(n0, RX_BYTES(k), "RX +2%");
            wait for T_BIT;
            n0 := rx_count;
            uart_send(rxd, RX_BYTES(k), T_BIT_NOM * 102 / 100);  -- повільніше на 2 %
            check_rx(n0, RX_BYTES(k), "RX -2%");
            wait for T_BIT;
        end loop;

        -- ---------------- 3) помилка кадру ----------------
        report "=== Test 3: framing error (stop bit = 0) ===";
        n0 := rx_count; f0 := fe_count;
        uart_send(rxd, x"A5", T_BIT_NOM, '0');
        if fe_count = f0 then
            wait until fe_count > f0 for 5 * T_BIT;
        end if;
        if fe_count /= f0 + 1 or rx_count /= n0 then
            report "FE: FAIL, rx_frame_err not asserted" severity error; errors <= errors + 1;
        else
            report "FE: framing error detected  OK";
        end if;
        wait for 3 * T_BIT;

        -- ---------------- 4) завада ----------------
        report "=== Test 4: 1 us glitch must be ignored ===";
        n0 := rx_count; f0 := fe_count;
        rxd <= '0'; wait for 1 us; rxd <= '1';
        wait for 12 * T_BIT;
        if rx_count /= n0 or fe_count /= f0 then
            report "GLITCH: FAIL, receiver reacted" severity error; errors <= errors + 1;
        else
            report "GLITCH: ignored  OK";
        end if;

        -- ---------------- 5) петля TxD -> RxD ----------------
        report "=== Test 5: internal loopback TX -> RX ===";
        loop_en <= '1';
        wait for 2 * T_BIT;
        for k in 4 to 5 loop
            n0 := rx_count;
            dut_send(TX_BYTES(k));
            check_rx(n0, TX_BYTES(k), "LOOP");
            wait until tx_busy = '0';
            wait for T_BIT;
        end loop;
        loop_en <= '0';

        -- ---------------- підсумок ----------------
        wait for 2 * T_BIT;
        report "=== Summary: TX frames = " & integer'image(TX_BYTES'length + 2) &
               ", RX valid = " & integer'image(rx_count) &
               ", RX framing errors = " & integer'image(fe_count) &
               ", check errors = " & integer'image(errors);
        if errors = 0 and rx_count = 17 and fe_count = 1 then
            report "TEST PASSED";
        else
            report "TEST FAILED" severity failure;
        end if;
        sim_done <= true;
        wait;
    end process;
end architecture sim;
