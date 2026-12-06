-- =============================================================================
-- uart_top.vhd — верхній рівень: генератори бод, передавач і приймач UART
-- Лабораторна робота №3 (АПКС), варіант 7: UART, VHDL
-- Автор: Зазуляк Олег, група КІ-404
--
-- loop_en = '1' — внутрішня петля: вихід передавача подається на вхід приймача
-- (зручно для самоперевірки на платі без зовнішнього пристрою).
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;

entity uart_top is
    generic (
        CLK_FREQ : positive := 100_000_000;   -- частота системного такту, Гц
        BAUD     : positive := 115_200        -- бодова швидкість, біт/с
    );
    port (
        clk          : in  std_logic;
        rst          : in  std_logic;
        -- інтерфейс передавача
        tx_start     : in  std_logic;
        tx_data      : in  std_logic_vector(7 downto 0);
        tx_busy      : out std_logic;
        tx_done      : out std_logic;
        txd          : out std_logic;         -- вихід лінії TxD
        -- інтерфейс приймача
        rxd          : in  std_logic;         -- вхід лінії RxD
        loop_en      : in  std_logic;         -- '1' — петля TxD -> RxD
        rx_data      : out std_logic_vector(7 downto 0);
        rx_valid     : out std_logic;
        rx_frame_err : out std_logic
    );
end entity uart_top;

architecture rtl of uart_top is
    signal tx_tick  : std_logic;              -- строб 1 x BAUD для передавача
    signal os_tick  : std_logic;              -- строб 16 x BAUD для приймача
    signal tx_line  : std_logic;              -- внутрішня лінія передавача
    signal rx_line  : std_logic;              -- лінія, що подається на приймач
    signal busy_i   : std_logic;
    signal tx_en    : std_logic;
begin
    -- дільник передавача працює лише під час передачі або запиту на неї,
    -- тому перший біт починається рівно через один період біта після tx_start
    tx_en <= busy_i or tx_start;

    u_tx_baud : entity work.baud_gen
        generic map (CLK_FREQ => CLK_FREQ, BAUD => BAUD, OVERSAMPLE => 1)
        port map (clk => clk, rst => rst, en => tx_en, tick => tx_tick);

    u_rx_baud : entity work.baud_gen
        generic map (CLK_FREQ => CLK_FREQ, BAUD => BAUD, OVERSAMPLE => 16)
        port map (clk => clk, rst => rst, en => '1', tick => os_tick);

    u_tx : entity work.uart_tx
        port map (clk => clk, rst => rst, bit_tick => tx_tick, tx_start => tx_start,
                  tx_data => tx_data, tx => tx_line, tx_busy => busy_i, tx_done => tx_done);

    rx_line <= tx_line when loop_en = '1' else rxd;

    u_rx : entity work.uart_rx
        port map (clk => clk, rst => rst, os_tick => os_tick, rx => rx_line,
                  rx_data => rx_data, rx_valid => rx_valid, rx_frame_err => rx_frame_err);

    txd     <= tx_line;
    tx_busy <= busy_i;
end architecture rtl;
