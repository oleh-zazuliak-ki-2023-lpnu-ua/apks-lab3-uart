-- =============================================================================
-- baud_gen.vhd — генератор тактових імпульсів (дільник частоти) для UART
-- Лабораторна робота №3 (АПКС), варіант 7: UART, VHDL
-- Автор: Зазуляк Олег, група КІ-404
--
-- Формує одноцикловий строб tick з частотою BAUD * OVERSAMPLE.
--   OVERSAMPLE = 1  -> строб раз на біт (для передавача)
--   OVERSAMPLE = 16 -> строб 16 разів на біт (передискретизація для приймача)
-- Коефіцієнт ділення: DIV = round(CLK_FREQ / (BAUD * OVERSAMPLE)).
-- =============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity baud_gen is
    generic (
        CLK_FREQ   : positive := 100_000_000;  -- частота системного такту, Гц
        BAUD       : positive := 115_200;      -- бодова швидкість, біт/с
        OVERSAMPLE : positive := 1             -- кратність передискретизації
    );
    port (
        clk  : in  std_logic;                  -- системний такт
        rst  : in  std_logic;                  -- синхронне скидання, активний '1'
        en   : in  std_logic;                  -- дозвіл рахунку ('0' — лічильник тримається в 0)
        tick : out std_logic                   -- строб тривалістю 1 такт
    );
end entity baud_gen;

architecture rtl of baud_gen is
    -- коефіцієнт ділення з округленням до найближчого цілого
    constant DIV : positive := (CLK_FREQ + (BAUD * OVERSAMPLE) / 2) / (BAUD * OVERSAMPLE);
    -- лічильник тактів у межах одного періоду строба
    signal cnt   : natural range 0 to DIV - 1 := 0;
begin
    -- Блок лічильника-дільника: при досягненні DIV-1 видає строб і обнуляється
    process (clk)
    begin
        if rising_edge(clk) then
            tick <= '0';
            if rst = '1' or en = '0' then
                cnt <= 0;
            elsif cnt = DIV - 1 then
                cnt  <= 0;
                tick <= '1';
            else
                cnt <= cnt + 1;
            end if;
        end if;
    end process;
end architecture rtl;
