-- SPDX-License-Identifier: GPL-3.0-or-later
--------------------------------------------------------------------------------
-- ms1541: Frank Eggen's "Switchless 8x Multi-Floppy-Speeder V3 (512 KB)" for
-- the 1541, as a block beside the CPU of drive A (cpu_part_1541, patch 0007).
-- After his 1541FPGA core (rtl/ms1541_core.vhd, b5822a5) and the board:
--
--   U3  29F040, 8 banks of 64 KB      DDR2 at g_rom_base (the app writes the image there with io.ddr_write)
--   U4  PIA 6821                      pia6821.vhd: port A = parallel cable, PB0-PB5 = RAM bank
--   U5/U6 74AHCT273 + ATmega328P      "n@RNROM", below
--   U7  GAL ATF16V8 "V3PIA"           the address decoder, equations from its JED file
--   U8  512 KB SRAM                   DDR2 at g_ram_base (64 banks of 8 KB)
-- Both lie in the megabyte 0x3B00000-0x3BFFFFF: the end of the area where the host stages a core before it starts
-- (0x3000000-0x3BFFFFF), idle while the machine runs, above the REU's and the CRT image's block and the Temp disk,
-- below the ring's 0x3C00000, and not in the RISC-V's data cache (32 MiB).
--
-- The decoder (A18 = bank(2), the upper four banks are the ones with the PIA):
--   $0000-$1FFF  the 1541 board (RAM, VIA 1, VIA 2), MBA15 = A13 + A14 + A15
--   $2000-$3FFF  ROM of the bank
--   $4000-$4FFF  RAM
--   $5000-$5FFF  RAM (banks 1-4), PIA (banks 5-8)
--   $6000-$7FFF  RAM
--   $8000-$9FFF  RAM (banks 1-4), ROM (banks 5-8)
--   $A000-$FFFF  ROM of the bank
-- The SRAM gets A0-A12 from the CPU and A13-A18 from PB0-PB5, so every RAM
-- range shows the same 8 KB of the chosen bank; a PB bit that is an input reads
-- 1 through the pull-ups RN1 (bank 63 after a reset).
--
-- "n@RNROM" (n = 1-8 chooses the bank, 0 switches the detection off until the
-- drive is powered off) is found in two ways, as in 1541FPGA:
--   forward   the seven characters are written one after the other into the
--             command buffer $0200-$0229. That only arms the switch; it starts
--             when the DOS clears the buffer at the end of the command (0 to
--             $0200), or after g_t_fallback.
--   reverse   as the ATmega firmware: its latch takes the data bus when R/W
--             falls, the byte of the read cycle before a write. When the DOS
--             clears the buffer from its end (STA cmdbuf,Y) that is the old
--             content: M O R N R @ n. Starts at once.
-- Then the LED blinks n times, the bank changes and the drive's CPU is reset
-- for g_t_reset, the times of the ATmega firmware.
--
-- cycle_end is the drive CPU's clock enable: in that clock cpu_addr, cpu_write
-- and cpu_wdata are still the ending cycle's, cpu_rdata is what the CPU takes.
-- Times are in ms, counted in CPU cycles (g_cycles_per_ms), so they stand
-- still with the drive.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity ms1541 is
generic (
    g_rom_base      : unsigned(27 downto 0) := X"3B80000";  -- 512 KB: bank * 64 KB + CPU address
    g_ram_base      : unsigned(27 downto 0) := X"3B00000";  -- 512 KB: RAM bank * 8 KB + A0-A12
    g_cycles_per_ms : natural := 1000;
    g_t_blink_off   : natural := 30;
    g_t_blink_on    : natural := 250;
    g_t_pause       : natural := 200;
    g_t_reset       : natural := 50;
    g_t_fallback    : natural := 5000 );
port (
    clock       : in  std_logic;
    reset       : in  std_logic;                        -- of the system: the bank and the lock outlive a drive reset
    cpu_reset   : in  std_logic;                        -- the drive's CPU is held in reset (ours included)
    cycle_end   : in  std_logic;
    power       : in  std_logic;

    enable      : in  std_logic;
    bank_wr     : in  std_logic;                        -- the app chooses the bank (it resets the drive itself)
    bank_in     : in  std_logic_vector(2 downto 0);
    status      : out std_logic_vector(7 downto 0);     -- {switches by n@RNROM (3, wraps), busy, locked, bank (3)}

    cpu_addr    : in  std_logic_vector(15 downto 0);
    cpu_write   : in  std_logic;
    cpu_wdata   : in  std_logic_vector(7 downto 0);
    cpu_rdata   : in  std_logic_vector(7 downto 0);

    sel_board   : out std_logic;                        -- the 1541 board answers ($0000-$1FFF)
    sel_rom     : out std_logic;
    sel_ram     : out std_logic;
    sel_pia     : out std_logic;
    mem_addr    : out unsigned(25 downto 0);            -- of a ROM or RAM access, in DDR2
    pia_rdata   : out std_logic_vector(7 downto 0);

    pa_o        : out std_logic_vector(7 downto 0);     -- the parallel cable: port A, CA1 in, CA2 out
    pa_t        : out std_logic_vector(7 downto 0);     -- 1 = the bit is an output
    pa_i        : in  std_logic_vector(7 downto 0);
    ca1_i       : in  std_logic;
    ca2_o       : out std_logic;
    ca2_t       : out std_logic;

    drive_reset : out std_logic;                        -- RESET of the drive pulled low
    led_on      : out std_logic;                        -- the blinking while a bank is being changed
    led_off     : out std_logic );
end entity;

architecture rtl of ms1541 is
    signal a18          : std_logic;
    signal board_i      : std_logic;
    signal rom_i        : std_logic;
    signal ram_i        : std_logic;
    signal pia_i        : std_logic;

    signal pia_cs       : std_logic;
    signal pia_ce       : std_logic;
    signal pia_rw       : std_logic;
    signal pia_reset    : std_logic;
    signal pb_out       : std_logic_vector(7 downto 0);
    signal pb_ddr       : std_logic_vector(7 downto 0);
    signal ram_bank     : std_logic_vector(5 downto 0);

    type t_state is (s_run, s_blink_off, s_blink_on, s_pause, s_reset);
    signal state        : t_state := s_run;
    signal bank         : unsigned(2 downto 0) := "000";
    signal target       : unsigned(2 downto 0) := "000";
    signal blinks       : unsigned(2 downto 0) := "000";
    signal lock_next    : std_logic := '0';
    signal locked       : std_logic := '0';
    signal switches     : unsigned(2 downto 0) := "000";
    signal timer        : natural range 0 to 8191 := 0;
    signal cyc_cnt      : natural range 0 to 65535 := 0;
    signal ms_tick      : std_logic := '0';

    type t_sr is array(0 to 6) of std_logic_vector(7 downto 0);
    signal sr_fwd       : t_sr := (others => X"00");
    signal sr_rev       : t_sr := (others => X"00");
    signal chk          : std_logic := '0';
    signal armed        : std_logic := '0';
    signal fb_cnt       : natural range 0 to 8191 := 0;
    signal last_rdata   : std_logic_vector(7 downto 0) := X"00";
    signal last_read    : std_logic := '0';
    signal sw_req       : std_logic := '0';
    signal sw_digit     : unsigned(3 downto 0) := X"0";
    signal sw_bank      : unsigned(3 downto 0) := X"0";
    signal busy         : std_logic;

    function is_digit08(b : std_logic_vector(7 downto 0)) return boolean is
    begin
        return b(7 downto 4) = X"3" and unsigned(b(3 downto 0)) <= 8;
    end function;
begin
    ----------------------------------------------------------------------------
    -- the address decoder
    ----------------------------------------------------------------------------
    a18     <= bank(2);
    board_i <= not (cpu_addr(15) or cpu_addr(14) or cpu_addr(13));
    pia_i   <= '1' when cpu_addr(15 downto 12) = X"5" and a18 = '1' else '0';
    rom_i   <= '1' when cpu_addr(15 downto 13) = "001" or cpu_addr(15 downto 13) = "101" or cpu_addr(15 downto 14) = "11" or
                        (cpu_addr(15 downto 13) = "100" and a18 = '1') else '0';
    ram_i   <= '1' when (cpu_addr(15 downto 14) = "01" and pia_i = '0') or
                        (cpu_addr(15 downto 13) = "100" and a18 = '0') else '0';

    sel_board <= board_i;
    sel_rom   <= rom_i;
    sel_ram   <= ram_i;
    sel_pia   <= pia_i;

    ram_bank  <= (pb_out(5 downto 0) and pb_ddr(5 downto 0)) or not pb_ddr(5 downto 0);
    mem_addr  <= g_rom_base(25 downto 19) & bank & unsigned(cpu_addr) when rom_i = '1' else
                 g_ram_base(25 downto 19) & unsigned(ram_bank) & unsigned(cpu_addr(12 downto 0));

    ----------------------------------------------------------------------------
    -- the PIA
    ----------------------------------------------------------------------------
    pia_cs    <= pia_i and enable;
    pia_ce    <= cycle_end and not cpu_reset;
    pia_rw    <= not cpu_write;
    pia_reset <= cpu_reset or not enable;

    i_pia: entity work.pia6821
    port map (
        clk     => clock,
        reset   => pia_reset,
        ce      => pia_ce,
        cs      => pia_cs,
        rw      => pia_rw,
        rs      => cpu_addr(1 downto 0),
        din     => cpu_wdata,
        dout    => pia_rdata,
        pa_in   => pa_i,
        pa_out  => pa_o,
        pa_ddr  => pa_t,
        pb_out  => pb_out,
        pb_ddr  => pb_ddr,
        ca1     => ca1_i,
        ca2_out => ca2_o,
        ca2_oe  => ca2_t );

    ----------------------------------------------------------------------------
    -- "n@RNROM"
    ----------------------------------------------------------------------------
    process(clock)
    begin
        if rising_edge(clock) then
            sw_req <= '0';
            chk    <= '0';

            if cycle_end = '1' and cpu_reset = '0' then
                last_rdata <= cpu_rdata;
                last_read  <= not cpu_write;
                if cpu_write = '1' then
                    if cpu_addr(15 downto 8) = X"02" and unsigned(cpu_addr(7 downto 0)) < 16#2A# then
                        sr_fwd <= sr_fwd(1 to 6) & cpu_wdata;
                        chk    <= '1';
                        if armed = '1' and cpu_addr(7 downto 0) = X"00" and cpu_wdata = X"00" then
                            sw_req <= '1';              -- the command buffer is cleared: the command is done
                            sw_bank <= sw_digit;
                            armed  <= '0';
                        end if;
                    end if;
                    if last_read = '1' then
                        sr_rev <= sr_rev(1 to 6) & last_rdata;
                        chk    <= '1';
                    end if;
                end if;
            end if;

            if armed = '1' and ms_tick = '1' then       -- for a DOS that does not clear the buffer
                if fb_cnt = 0 then
                    sw_req  <= '1';
                    sw_bank <= sw_digit;
                    armed   <= '0';
                else
                    fb_cnt <= fb_cnt - 1;
                end if;
            end if;

            if chk = '1' then
                if is_digit08(sr_fwd(0)) and sr_fwd(1) = X"40" and sr_fwd(2) = X"52" and sr_fwd(3) = X"4E" and
                   sr_fwd(4) = X"52" and sr_fwd(5) = X"4F" and sr_fwd(6) = X"4D" then
                    armed    <= '1';
                    fb_cnt   <= g_t_fallback;
                    sw_digit <= unsigned(sr_fwd(0)(3 downto 0));
                    sr_fwd   <= (others => X"00");
                elsif is_digit08(sr_rev(6)) and sr_rev(5) = X"40" and sr_rev(4) = X"52" and sr_rev(3) = X"4E" and
                      sr_rev(2) = X"52" and sr_rev(1) = X"4F" and sr_rev(0) = X"4D" then
                    sw_req   <= '1';
                    sw_bank  <= unsigned(sr_rev(6)(3 downto 0));
                    armed    <= '0';
                    sr_rev   <= (others => X"00");
                end if;
            end if;

            if cpu_reset = '1' or enable = '0' or locked = '1' or reset = '1' then
                sr_fwd    <= (others => X"00");
                sr_rev    <= (others => X"00");
                armed     <= '0';
                sw_req    <= '0';
                last_read <= '0';
            end if;
        end if;
    end process;

    ----------------------------------------------------------------------------
    -- the change of the bank: the LED blinks (n times for bank n), then the
    -- bank changes and the drive is reset. "0@RNROM": no blinking, the bank
    -- stays, the detection is off until the drive is powered off.
    ----------------------------------------------------------------------------
    process(clock)
    begin
        if rising_edge(clock) then
            ms_tick <= '0';
            if cycle_end = '1' then
                if cyc_cnt >= g_cycles_per_ms - 1 then
                    cyc_cnt <= 0;
                    ms_tick <= '1';
                else
                    cyc_cnt <= cyc_cnt + 1;
                end if;
            end if;

            case state is
            when s_run =>
                if sw_req = '1' then
                    if sw_bank = 0 then
                        target    <= bank;
                        lock_next <= '1';
                        timer     <= g_t_pause;
                        state     <= s_pause;
                    else
                        target    <= resize(sw_bank - 1, 3);
                        blinks    <= resize(sw_bank - 1, 3);
                        lock_next <= '0';
                        timer     <= g_t_blink_off;
                        state     <= s_blink_off;
                    end if;
                    switches <= switches + 1;
                end if;

            when s_blink_off =>
                if ms_tick = '1' then
                    if timer = 0 then
                        timer <= g_t_blink_on;
                        state <= s_blink_on;
                    else
                        timer <= timer - 1;
                    end if;
                end if;

            when s_blink_on =>
                if ms_tick = '1' then
                    if timer = 0 then
                        if blinks = 0 then
                            timer <= g_t_pause;
                            state <= s_pause;
                        else
                            blinks <= blinks - 1;
                            timer  <= g_t_blink_off;
                            state  <= s_blink_off;
                        end if;
                    else
                        timer <= timer - 1;
                    end if;
                end if;

            when s_pause =>
                if ms_tick = '1' then
                    if timer = 0 then
                        bank   <= target;
                        locked <= locked or lock_next;
                        timer  <= g_t_reset;
                        state  <= s_reset;
                    else
                        timer <= timer - 1;
                    end if;
                end if;

            when s_reset =>
                if ms_tick = '1' then
                    if timer = 0 then
                        state <= s_run;
                    else
                        timer <= timer - 1;
                    end if;
                end if;
            end case;

            if bank_wr = '1' then
                bank <= unsigned(bank_in);
            end if;
            if power = '0' or enable = '0' then
                locked <= '0';
            end if;
            if enable = '0' then
                state <= s_run;
            end if;
            if reset = '1' then
                state    <= s_run;
                bank     <= "000";
                locked   <= '0';
                switches <= "000";
                cyc_cnt  <= 0;
            end if;
        end if;
    end process;

    drive_reset <= '1' when state = s_reset else '0';
    led_off     <= '1' when state = s_blink_off else '0';
    led_on      <= '1' when state = s_blink_on or state = s_pause else '0';
    busy        <= '0' when state = s_run else '1';
    status      <= std_logic_vector(switches) & busy & locked & std_logic_vector(bank);
end architecture;
