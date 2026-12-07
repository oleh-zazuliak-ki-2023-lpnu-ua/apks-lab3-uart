-- =============================================================================
-- uart_rx.vhd — приймач UART, формат 8N1, 16-кратна передискретизація
-- Лабораторна робота №3 (АПКС), варіант 7: UART, VHDL
-- Автор: Зазуляк Олег, група КІ-404
--
-- Логіка роботи:
--   * вхід rx синхронізується двома тригерами (захист від метастабільності);
--   * спадаючий фронт (1 -> 0) у стані IDLE запускає перевірку старт-біта: через 8 стробів
--     (середина біта) лінія має досі бути '0', інакше це завада -> повернення в IDLE;
--   * кожен біт даних вибирається в середині біта (кожні 16 стробів), LSB першим;
--   * у середині стоп-біта лінія має бути '1': тоді видається rx_valid,
--     інакше — rx_frame_err (помилка кадру). Оскільки старт фіксується саме за фронтом,
--     після помилки кадру (лінія лишається в '0') фантомний байт не приймається.
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity uart_rx is
    port (
        clk          : in  std_logic;                     -- системний такт
        rst          : in  std_logic;                     -- синхронне скидання, активний '1'
        os_tick      : in  std_logic;                     -- строб 16 x BAUD
        rx           : in  std_logic;                     -- послідовна лінія RxD (асинхронна)
        rx_data      : out std_logic_vector(7 downto 0);  -- прийнятий байт
        rx_valid     : out std_logic;                     -- імпульс 1 такт: байт прийнято коректно
        rx_frame_err : out std_logic                      -- імпульс 1 такт: стоп-біт = '0'
    );
end entity uart_rx;

architecture rtl of uart_rx is
    type state_t is (IDLE, START, DATA, STOP);
    signal state   : state_t := IDLE;                 -- поточний стан автомата
    signal rx_s1   : std_logic := '1';                -- перший тригер синхронізатора
    signal rx_s2   : std_logic := '1';                -- другий тригер синхронізатора
    signal rx_s3   : std_logic := '1';                -- попереднє значення (для виявлення фронту)
    signal os_cnt  : natural range 0 to 15 := 0;      -- лічильник стробів усередині біта
    signal bit_idx : natural range 0 to 7 := 0;       -- номер біта даних
    signal shreg   : std_logic_vector(7 downto 0) := (others => '0');  -- зсувний регістр прийому
    signal data_r  : std_logic_vector(7 downto 0) := (others => '0');  -- вихідний регістр байта
begin
    rx_data <= data_r;   -- оновлюється лише після коректного кадру

    -- Синхронізатор вхідної лінії
    process (clk)
    begin
        if rising_edge(clk) then
            rx_s1 <= rx;
            rx_s2 <= rx_s1;
            rx_s3 <= rx_s2;
        end if;
    end process;

    -- Автомат приймача
    process (clk)
    begin
        if rising_edge(clk) then
            rx_valid     <= '0';
            rx_frame_err <= '0';
            if rst = '1' then
                state   <= IDLE;
                os_cnt  <= 0;
                bit_idx <= 0;
            else
                case state is
                    when IDLE =>
                        os_cnt <= 0;
                        if rx_s3 = '1' and rx_s2 = '0' then  -- спадаючий фронт: можливий старт-біт
                            state <= START;
                        end if;
                    when START =>
                        if os_tick = '1' then
                            if os_cnt = 7 then        -- середина старт-біта
                                if rx_s2 = '0' then
                                    os_cnt  <= 0;
                                    bit_idx <= 0;
                                    state   <= DATA;
                                else
                                    state <= IDLE;    -- короткий імпульс-завада
                                end if;
                            else
                                os_cnt <= os_cnt + 1;
                            end if;
                        end if;
                    when DATA =>
                        if os_tick = '1' then
                            if os_cnt = 15 then       -- середина чергового біта даних
                                os_cnt <= 0;
                                shreg  <= rx_s2 & shreg(7 downto 1);  -- LSB першим
                                if bit_idx = 7 then
                                    state <= STOP;
                                else
                                    bit_idx <= bit_idx + 1;
                                end if;
                            else
                                os_cnt <= os_cnt + 1;
                            end if;
                        end if;
                    when STOP =>
                        if os_tick = '1' then
                            if os_cnt = 15 then       -- середина стоп-біта
                                if rx_s2 = '1' then
                                    data_r   <= shreg;
                                    rx_valid <= '1';
                                else
                                    rx_frame_err <= '1';
                                end if;
                                os_cnt <= 0;
                                state  <= IDLE;
                            else
                                os_cnt <= os_cnt + 1;
                            end if;
                        end if;
                end case;
            end if;
        end if;
    end process;
end architecture rtl;
