-- =============================================================================
-- uart_tx.vhd — передавач UART, формат 8N1, молодший біт першим
-- Лабораторна робота №3 (АПКС), варіант 7: UART, VHDL
-- Автор: Зазуляк Олег, група КІ-404
--
-- Кадр: старт-біт '0', 8 біт даних (D0..D7), стоп-біт '1'. Лінія в спокої = '1'.
-- Скінченний автомат: IDLE -> START -> DATA (x8) -> STOP -> IDLE.
-- Тривалість кожного біта задається стробом bit_tick (1 строб = 1 біт).
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity uart_tx is
    port (
        clk      : in  std_logic;                     -- системний такт
        rst      : in  std_logic;                     -- синхронне скидання, активний '1'
        bit_tick : in  std_logic;                     -- строб бодової частоти (1 на біт)
        tx_start : in  std_logic;                     -- запит передачі (імпульс, враховується в IDLE)
        tx_data  : in  std_logic_vector(7 downto 0);  -- байт для передачі
        tx       : out std_logic;                     -- послідовна лінія TxD
        tx_busy  : out std_logic;                     -- '1' — триває передача кадру
        tx_done  : out std_logic                      -- імпульс 1 такт по завершенню стоп-біта
    );
end entity uart_tx;

architecture rtl of uart_tx is
    type state_t is (IDLE, START, DATA, STOP);
    signal state   : state_t := IDLE;                 -- поточний стан автомата
    signal shreg   : std_logic_vector(7 downto 0) := (others => '0');  -- зсувний регістр даних
    signal bit_idx : natural range 0 to 7 := 0;       -- номер біта даних, що передається
    signal tx_r    : std_logic := '1';                -- регістр вихідної лінії (без гонок)
    signal stop_on : std_logic := '0';                -- '1' — стоп-біт уже виставлено на лінію
begin
    tx      <= tx_r;
    tx_busy <= '0' when state = IDLE else '1';

    -- Автомат передавача: переходи відбуваються лише по стробу bit_tick,
    -- окрім захоплення байта в IDLE, яке відбувається одразу по tx_start.
    process (clk)
    begin
        if rising_edge(clk) then
            tx_done <= '0';
            if rst = '1' then
                state   <= IDLE;
                tx_r    <= '1';
                bit_idx <= 0;
                stop_on <= '0';
            else
                case state is
                    when IDLE =>
                        tx_r <= '1';                  -- лінія в спокої
                        if tx_start = '1' then
                            shreg <= tx_data;         -- захоплення байта
                            state <= START;
                        end if;
                    when START =>
                        if bit_tick = '1' then        -- початок старт-біта на межі біта
                            tx_r    <= '0';
                            bit_idx <= 0;
                            state   <= DATA;
                        end if;
                    when DATA =>
                        if bit_tick = '1' then
                            tx_r  <= shreg(0);        -- молодший біт першим
                            shreg <= '0' & shreg(7 downto 1);
                            if bit_idx = 7 then
                                state <= STOP;
                            else
                                bit_idx <= bit_idx + 1;
                            end if;
                        end if;
                    when STOP =>
                        if bit_tick = '1' then
                            if stop_on = '1' then     -- стоп-біт відпрацював повний біт
                                stop_on <= '0';
                                tx_done <= '1';
                                state   <= IDLE;
                            else
                                tx_r    <= '1';       -- виставити стоп-біт
                                stop_on <= '1';
                            end if;
                        end if;
                end case;
            end if;
        end if;
    end process;
end architecture rtl;
