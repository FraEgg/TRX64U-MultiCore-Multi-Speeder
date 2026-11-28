-- SPDX-License-Identifier: GPL-3.0-or-later
--------------------------------------------------------------------------------
-- The Multi-Speeder V3 in drive A (ms1541.vhd): drive_unit as the bitstream
-- has it (Gideon's 1541, drive_mem), a DDR2 port that answers from an array,
-- the app's registers written as the app does, the C64's end of the parallel
-- cable. After Frank Eggen's 1541FPGA sim/tb_ms1541.vhd.
--
-- MODE "boot": start the DOS of BANK from the 512 K image ROM_FILE and compare
--              the power-on message in the error buffer ($02D5) with EXPECT.
-- MODE "self": run the self-test ROM (selftest.s, the same 64 K in every
--              bank; $0000 = $AA when all is well), then its "n@RNROM": the
--              bank, the blinks, the reset, and that it starts only after the
--              end of the command.
-- MODE "off":  the Multi-Speeder off: the stock 16 K ROM of ROM_FILE (64 K
--              image as the app writes it, ROM at +$C000) boots as before.
--
-- The clock is 16 MHz here (every clock a 16 MHz tick): the drive only counts
-- ticks, and the run is six times shorter than at 100 MHz.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library work;
use work.io_bus_pkg.all;
use work.mem_bus_pkg.all;

entity tb_ms1541 is
generic (
    MODE         : string  := "self";
    ROM_FILE     : string  := "selftest.img";
    BANK         : natural := 7;
    EXPECT       : string  := "73,CBM DOS V2.6 1541";
    RUN_MS       : natural := 1500;
    PA_VALUE     : natural := 16#C3#;       -- $C3: n@RNROM forward, $C4: as the ATmega, $C5: forward, buffer not cleared
    EXPECT_BANK  : natural := 1;
    MIN_START_US : natural := 0;
    CYCLES_PER_MS : natural := 20 );        -- the Multi-Speeder's millisecond: 20 CPU cycles, so its times run 50 times faster
end entity;

architecture sim of tb_ms1541 is
    constant TCLK       : time := 62500 ps;
    -- the model holds two megabytes: 0x0E00000 (drive A's 64 K image in it) at MEM_BASE, the Multi-Speeder's 0x3B00000 behind it
    constant MEM_BASE   : natural := 16#0E00000#;
    constant MEM_SIZE   : natural := 16#0200000#;
    constant MS_BLOCK   : natural := 16#3B00000#;
    constant IMAGE      : natural := 16#0EE0000#;                   -- drive A's 64 K
    constant MS_ROM     : natural := MEM_BASE + 16#0180000#;        -- 0x3B80000 in the model

    type t_mem is array(0 to MEM_SIZE - 1) of integer range 0 to 255;
    shared variable mem : t_mem := (others => 0);

    signal clock        : std_logic := '0';
    signal reset        : std_logic := '1';
    signal tick_4MHz    : std_logic := '0';
    signal tick_1kHz    : std_logic := '0';
    signal io_req       : t_io_req := c_io_req_init;
    signal io_resp      : t_io_resp;
    signal dp_req_tgl   : std_logic;
    signal dp_addr      : std_logic_vector(25 downto 0);
    signal dp_we        : std_logic;
    signal dp_wdata     : std_logic_vector(31 downto 0);
    signal dp_be        : std_logic_vector(3 downto 0);
    signal dp_done_tgl  : std_logic := '0';
    signal dp_rdata     : std_logic_vector(127 downto 0) := (others => '0');
    signal act_led_n    : std_logic;
    signal par_data_i   : std_logic_vector(7 downto 0) := X"FF";
    signal par_stb_i    : std_logic := '1';
    signal par_data_o   : std_logic_vector(7 downto 0);
    signal par_stb_o    : std_logic;
    signal trace        : std_logic_vector(31 downto 0);
    signal trace_valid  : std_logic;

    signal status       : std_logic_vector(7 downto 0) := X"00";
    signal blink_cnt    : natural := 0;
    signal reset_cnt    : natural := 0;
    signal busy_d       : std_logic := '0';
    signal saw_pa5a     : boolean := false;
    signal saw_flag_lo  : boolean := false;
    signal saw_flag_hi  : boolean := false;
    signal t_mark       : time := 0 ns;
    signal t_blink      : time := 0 ns;
    signal mark         : boolean := false;
    signal poll         : boolean := false;
    signal stop         : boolean := false;
begin
    clock <= not clock after TCLK / 2 when not stop else '0';
    reset <= '0' after 20 * TCLK;

    process(clock)
        variable c4 : natural range 0 to 3 := 0;
        variable ck : natural range 0 to 15999 := 0;
    begin
        if rising_edge(clock) then
            tick_4MHz <= '0';
            tick_1kHz <= '0';
            if c4 = 3 then c4 := 0; tick_4MHz <= '1'; else c4 := c4 + 1; end if;
            if ck = 15999 then ck := 0; tick_1kHz <= '1'; else ck := ck + 1; end if;
        end if;
    end process;

    dut: entity work.drive_unit
    generic map (
        g_audio         => false,
        g_ms_cycles_per_ms => CYCLES_PER_MS )
    port map (
        clock           => clock,
        reset           => reset,
        tick_16MHz      => '1',
        tick_4MHz       => tick_4MHz,
        tick_1kHz       => tick_1kHz,
        io_req          => io_req,
        io_resp         => io_resp,
        dp_req_tgl      => dp_req_tgl,
        dp_addr         => dp_addr,
        dp_we           => dp_we,
        dp_wdata        => dp_wdata,
        dp_be           => dp_be,
        dp_done_tgl     => dp_done_tgl,
        dp_rdata        => dp_rdata,
        snoop_req       => c_mem_req_32_init,
        snoop_resp      => c_mem_resp_32_init,
        drive_stop      => '0',
        halt            => '0',
        c64_reset_n     => '1',
        iec_reset_n     => '1',
        iec_atn_i       => '1',
        iec_clk_i       => '1',
        iec_data_i      => '1',
        iec_clk_o       => open,
        iec_data_o      => open,
        par_data_i      => par_data_i,
        par_stb_i       => par_stb_i,
        par_data_o      => par_data_o,
        par_stb_o       => par_stb_o,
        act_led_n       => act_led_n,
        motor_led_n     => open,
        dirty_led_n     => open,
        audio_sample    => open,
        dbg             => open,
        cpu_trace       => trace,
        cpu_trace_valid => trace_valid );

    -- the DDR2 port (mig_arb's side of drive_mem): a 16-bit word address, a write of the enabled bytes of the 32-bit word,
    -- a read of the 16-byte line; done two clocks after the request
    process(clock)
        variable seen : std_logic := '0';
        variable wait_n : natural := 0;
        variable a    : natural;
    begin
        if rising_edge(clock) then
            if wait_n > 0 then
                wait_n := wait_n - 1;
                if wait_n = 0 then
                    dp_done_tgl <= seen;
                end if;
            elsif dp_req_tgl /= seen then
                seen := dp_req_tgl;
                a := to_integer(unsigned(dp_addr)) * 2;
                if a >= MS_BLOCK and a < MS_BLOCK + 16#0100000# then
                    a := a - MS_BLOCK + MEM_BASE + 16#0100000#;
                elsif a >= MEM_BASE + 16#0100000# then
                    a := 0;
                end if;
                if a < MEM_BASE or a >= MEM_BASE + MEM_SIZE then
                    dp_rdata <= (others => '0');        -- the head without a disk: fetches from wherever its parameters point
                elsif dp_we = '1' then
                    a := a - (a mod 4) - MEM_BASE;
                    for i in 0 to 3 loop
                        if dp_be(i) = '1' then
                            mem(a + i) := to_integer(unsigned(dp_wdata(8 * i + 7 downto 8 * i)));
                        end if;
                    end loop;
                else
                    a := a - (a mod 16) - MEM_BASE;
                    for i in 0 to 15 loop
                        dp_rdata(8 * i + 7 downto 8 * i) <= std_logic_vector(to_unsigned(mem(a + i), 8));
                    end loop;
                end if;
                wait_n := 2;
            end if;
        end if;
    end process;

    -- the C64's end of the cable: its port B as PA_VALUE, a PC2 pulse now and then
    par_data_i <= std_logic_vector(to_unsigned(PA_VALUE, 8));
    process
    begin
        wait for 395 us;  par_stb_i <= '0';
        wait for 5 us;    par_stb_i <= '1';
    end process;

    process(clock)
    begin
        if rising_edge(clock) then
            if par_data_o = X"5A" then saw_pa5a <= true; end if;
            if par_stb_o = '0' then saw_flag_lo <= true; end if;
            if par_stb_o = '1' and saw_flag_lo then saw_flag_hi <= true; end if;
            mark <= mem(IMAGE - MEM_BASE + 1) = 16#55#;
            if mark and t_mark = 0 ns then
                t_mark <= now;
            end if;
        end if;
    end process;

    -- the LED: one blink is one time on
    process(act_led_n)
    begin
        if falling_edge(act_led_n) then
            blink_cnt <= blink_cnt + 1;
            if t_mark > 0 ns and t_blink = 0 ns then
                t_blink <= now;
            end if;
        end if;
    end process;

    process
        type t_bin is file of character;
        file f : t_bin;
        variable c   : character;
        variable n   : natural;
        variable msg : string(1 to EXPECT'length);
        variable t0  : time;
        variable b0  : natural;
        variable rd  : std_logic_vector(7 downto 0);

        procedure io_write(a : natural; d : natural) is
        begin
            wait until rising_edge(clock);
            io_req.address <= to_unsigned(a, 24);
            io_req.data    <= std_logic_vector(to_unsigned(d, 8));
            io_req.write   <= '1';
            wait until rising_edge(clock);
            io_req.write   <= '0';
            while io_resp.ack = '0' loop
                wait until rising_edge(clock);
            end loop;
        end procedure;

        procedure io_read(a : natural) is
        begin
            wait until rising_edge(clock);
            io_req.address <= to_unsigned(a, 24);
            io_req.read    <= '1';
            wait until rising_edge(clock);
            io_req.read    <= '0';
            while io_resp.ack = '0' loop
                wait until rising_edge(clock);
            end loop;
            rd := io_resp.data;
        end procedure;

        procedure read_status is
        begin
            io_read(16#1801#);
            status <= rd;
            wait until rising_edge(clock);
        end procedure;

        function hex(v : natural) return string is
            constant d : string := "0123456789ABCDEF";
        begin
            return d(v / 16 + 1) & d(v mod 16 + 1);
        end function;
    begin
        -- the image: the app writes the ROM file to DDR2
        file_open(f, ROM_FILE, read_mode);
        n := 0;
        while not endfile(f) loop
            read(f, c);
            if MODE = "off" then
                mem(IMAGE - MEM_BASE + n) := character'pos(c);
            else
                mem(MS_ROM - MEM_BASE + n) := character'pos(c);
            end if;
            n := n + 1;
        end loop;
        file_close(f);
        report "ROM file: " & integer'image(n) & " bytes";
        if MODE = "off" then
            assert n = 65536 report "a 64 K image is expected" severity failure;
        else
            assert n = 524288 report "a 512 K image is expected" severity failure;
        end if;

        wait until reset = '0';
        wait for 10 * TCLK;
        io_read(16#1802#);
        assert rd = X"4D" report "FAIL: the Multi-Speeder's id register reads $" & hex(to_integer(unsigned(rd))) severity failure;
        if MODE /= "off" then
            io_write(16#1800#, 3);                 -- Multi-Speeder on, cable plugged in
            io_write(16#1801#, BANK);
        end if;
        io_write(16#0002#, 0);                     -- device 8
        io_write(16#0000#, 1);                     -- power
        io_write(16#0001#, 0);                     -- release the reset

        if MODE = "boot" or MODE = "off" then
            wait for RUN_MS * 1 ms;
            for i in msg'range loop
                msg(i) := character'val(mem(IMAGE - MEM_BASE + 16#2D5# + i - 1));
            end loop;
            read_status;
            report "bank " & integer'image(to_integer(unsigned(rd(2 downto 0))) + 1) & ", message in the error buffer: """ & msg &
                   """, CPU at $" & hex(to_integer(unsigned(trace(15 downto 8)))) & hex(to_integer(unsigned(trace(7 downto 0))));
            assert msg = EXPECT report "FAIL: expected """ & EXPECT & """" severity failure;
            report "PASS " & MODE;
        else
            t0 := now;
            while mem(IMAGE - MEM_BASE) = 0 and now - t0 < RUN_MS * 1 ms loop
                wait for 1 ms;
            end loop;
            report "self-test: result $" & hex(mem(IMAGE - MEM_BASE)) & ", port A read $" & hex(mem(IMAGE - MEM_BASE + 16#10#)) &
                   " after " & time'image(now);
            assert mem(IMAGE - MEM_BASE) = 16#AA# report "FAIL: self-test" severity failure;
            assert mem(IMAGE - MEM_BASE + 16#10#) = PA_VALUE report "FAIL: port A read" severity failure;
            assert saw_pa5a report "FAIL: port A output $5A not seen on the cable" severity failure;
            assert saw_flag_lo and saw_flag_hi report "FAIL: CA2 on FLAG2" severity failure;

            -- n@RNROM: the bank changes, after the end of the command
            b0 := blink_cnt;
            t0 := now;
            loop
                read_status;
                if rd(4) = '1' and busy_d = '0' then
                    null;
                end if;
                exit when (to_integer(unsigned(rd(2 downto 0))) = EXPECT_BANK and rd(4) = '0') or now - t0 > 400 ms;
                wait for 1 ms;
            end loop;
            report "n@RNROM: starts " & time'image(t_blink - t_mark) & " after the mark; bank " &
                   integer'image(to_integer(unsigned(rd(2 downto 0))) + 1) & ", blinks " & integer'image(blink_cnt - b0) &
                   ", switches " & integer'image(to_integer(unsigned(rd(7 downto 5)))) & ", status $" & hex(to_integer(unsigned(rd)));
            assert t_mark > 0 ns and t_blink > t_mark report "FAIL: no mark or no blink" severity failure;
            assert t_blink - t_mark >= MIN_START_US * 1 us report "FAIL: the switch starts before the command is done" severity failure;
            assert to_integer(unsigned(rd(2 downto 0))) = EXPECT_BANK report "FAIL: bank not changed" severity failure;
            assert blink_cnt - b0 = EXPECT_BANK + 1 report "FAIL: blinks" severity failure;
            assert rd(7 downto 5) = "001" report "FAIL: switch counter" severity failure;
            -- the drive was reset and runs the self-test again in the new bank: banks 1-4 have no PIA, so there the
            -- test of the 64 RAM banks (2) must fail
            mem(IMAGE - MEM_BASE) := 0;
            t0 := now;
            while mem(IMAGE - MEM_BASE) = 0 and now - t0 < RUN_MS * 1 ms loop
                wait for 1 ms;
            end loop;
            report "self-test in the new bank: result $" & hex(mem(IMAGE - MEM_BASE));
            if EXPECT_BANK >= 4 then
                assert mem(IMAGE - MEM_BASE) = 16#AA# report "FAIL: no self-test after the reset" severity failure;
            else
                assert mem(IMAGE - MEM_BASE) = 2 report "FAIL: a bank without PIA must fail test 2 after the reset" severity failure;
            end if;
            report "PASS self";
        end if;
        stop <= true;
        std.env.finish;
    end process;
end architecture;
